import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../chapter_end.dart';
import '../controller/chapter_offset_map.dart';
import '../paginator.dart';
import '../reader_labels.dart';
import '../widgets/loading_page.dart';
import '../widgets/page_frame.dart';
import 'reader_mode_view.dart';

/// 上下滚动模式：多章连续流式滚动。
///
/// 临近底部自动接上下一章、向上滚动临近顶部时接上上一章，无需按钮；
/// 顶部标题 / 进度依据视口所处章节实时更新。
class VerticalReader extends ReaderModeView {
  const VerticalReader({
    super.key,
    required super.controller,
    required this.onTapToggleMenu,
  });

  final VoidCallback onTapToggleMenu;

  @override
  State<VerticalReader> createState() => _VerticalReaderState();
}

class _VerticalReaderState extends ReaderModeViewState<VerticalReader>
    with SingleTickerProviderStateMixin {
  ScrollController? _scroll;
  double _titleExtent = 0;

  bool get _hasTitle =>
      controller.hasTitlePage && controller.flowChapters.first == 0;
  final GlobalKey _listKey = GlobalKey();
  final GlobalKey _titleKey = GlobalKey();
  final Key _centerKey = UniqueKey();
  late final List<int> _flow = controller.flowChapters;
  late final int _origin = _flow.first;
  final Map<int, GlobalKey> _sectionKeys = <int, GlobalKey>{};
  final Map<int, GlobalKey<ReaderProseState>> _proseKeys = {};
  Object? _layout;
  bool _restoreAfterLoad = false;
  bool _restoring = true;
  bool _captureScheduled = false;
  bool _flowUpdateScheduled = false;
  bool _lookingForPrevious = false;

  // 在到达接缝前接入正文，并让视口提前布局临近的章节。
  static const double _chapterLeadViewports = 2;
  static const double _chapterLayoutCache = 600;

  /// 自动阅读：按速度平滑向下滚（约「一屏 / autoTurnInterval」）。
  late final Ticker _autoTicker = createTicker(_onAutoTick);
  Duration _lastTick = Duration.zero;

  /// 「当前章」判定的节流：上次判定时的滚动位置，及触发重算的最小位移。
  double _lastChapterCheckPx = 0;
  static const double _chapterCheckStride = 60;

  @override
  void initState() {
    super.initState();
    controller.addListener(_syncAutoScroll);
    _syncAutoScroll();
  }

  /// 依据自动阅读开关启停滚动 ticker。
  void _syncAutoScroll() {
    if (controller.autoTurning) {
      if (!_autoTicker.isActive) {
        _lastTick = Duration.zero;
        _autoTicker.start();
      }
    } else if (_autoTicker.isActive) {
      _autoTicker.stop();
    }
  }

  void _onAutoTick(Duration elapsed) {
    final ScrollController? scroll = _scroll;
    if (_restoring || scroll == null || !scroll.hasClients) return;
    final double dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (dt <= 0) return;
    final ScrollPosition pos = scroll.position;
    final double secs = controller.autoTurnInterval.inMilliseconds / 1000.0;
    // 速度：约「一屏 / 间隔」像素每秒。
    final double speed =
        secs > 0 ? pos.viewportDimension / secs : pos.viewportDimension;
    final double next = pos.pixels + speed * dt;
    if (next >= pos.maxScrollExtent) {
      scroll.jumpTo(pos.maxScrollExtent);
      // 到底且已是最后一章：停止自动阅读；否则 _onScroll 会自动接入下一章继续。
      if (controller.flowChapters.last >= controller.chapterCount - 1) {
        controller.setAutoTurning(false);
      }
    } else {
      scroll.jumpTo(next);
    }
  }

  @override
  void dispose() {
    _autoTicker.dispose();
    controller.removeListener(_syncAutoScroll);
    _scroll?.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (_restoring) return false;
    final ScrollMetrics m = n.metrics;
    final double delta = switch (n) {
      ScrollUpdateNotification(:final scrollDelta) => scrollDelta ?? 0,
      OverscrollNotification(:final overscroll) => overscroll,
      _ => 0,
    };
    if (delta != 0) _lookingForPrevious = delta < 0;
    _scheduleFlowUpdate();
    if (n is ScrollEndNotification ||
        _titleAtViewportTop != controller.onTitlePage ||
        (m.pixels - _lastChapterCheckPx).abs() >= _chapterCheckStride) {
      _scheduleCapture();
    }
    return false;
  }

  void _scheduleFlowUpdate() {
    if (_flowUpdateScheduled) return;
    _flowUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _flowUpdateScheduled = false;
      if (!mounted || !identical(_flow, controller.flowChapters)) return;
      final ScrollController? scroll = _scroll;
      if (_restoring || scroll == null || !scroll.hasClients) return;
      final ScrollPosition position = scroll.position;
      final double lead = position.viewportDimension * _chapterLeadViewports;
      if (position.extentAfter <= lead) _prepareNextChapter();
      final int previous = _flow.first - 1;
      if (_lookingForPrevious && position.extentBefore <= lead) {
        if (controller.isLoaded(previous) || controller.hasError(previous)) {
          controller.prependPrevFlowChapter();
        } else {
          controller.ensureLoaded(previous);
        }
      }
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  // 返回 true 表示右侧仍可延伸，恢复位置时应等接章完成再裁剪偏移。
  bool _prepareNextChapter() {
    final int last = _flow.last;
    final int next = last + 1;
    if (next >= controller.chapterCount ||
        !controller.isLoaded(last) ||
        controller.chapterLocked(last)) {
      return false;
    }
    if (controller.isLoaded(next) || controller.hasError(next)) {
      controller.appendNextFlowChapter();
    } else {
      controller.ensureLoaded(next);
    }
    return true;
  }

  bool get _titleAtViewportTop {
    if (!_hasTitle) return false;
    final double? top = _viewportTop;
    final RenderObject? box = _titleKey.currentContext?.findRenderObject();
    return top != null &&
        box is RenderBox &&
        box.hasSize &&
        box.localToGlobal(Offset(0, box.size.height)).dy > top + 0.5 &&
        box.localToGlobal(Offset.zero).dy <= top + 0.5;
  }

  RenderBox? _sectionBox(int index) {
    final RenderObject? box =
        _sectionKeys[index]?.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  double? get _viewportTop {
    final RenderObject? box = _listKey.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero).dy
        : null;
  }

  void _scheduleCapture() {
    if (_captureScheduled) return;
    _captureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _captureScheduled = false;
      if (mounted) _capturePosition();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  void _capturePosition() {
    final ScrollController? scroll = _scroll;
    final double? top = _viewportTop;
    if (_restoring ||
        !identical(_flow, controller.flowChapters) ||
        scroll == null ||
        !scroll.hasClients ||
        top == null) {
      return;
    }
    final double pixels = scroll.position.pixels;
    _lastChapterCheckPx = pixels;
    if (_titleAtViewportTop) {
      controller.setCurrentChapter(0, atTitle: true);
      return;
    }

    int? current;
    for (final int idx in controller.flowChapters) {
      final RenderBox? box = _sectionBox(idx);
      if (box == null) continue;
      final double sectionTop = box.localToGlobal(Offset.zero).dy;
      if (sectionTop > top + 1) break;
      if (sectionTop + box.size.height > top + 1) {
        current = idx;
        break;
      }
    }
    if (current == null) return;
    final ReaderProseState? prose = _proseKeys[current]?.currentState;
    final ChapterOffsetMap? offsets = controller.offsetsOf(current);
    final (ReaderBlock, int)? character = prose?.bodyCharacterAt(top + 1);
    final double? bodyTop = prose?.bodyCharacterTop(0, 0);
    final int offset = character != null &&
            offsets != null &&
            bodyTop != null &&
            top + 1 >= bodyTop
        ? offsets.bodyOffsetForBlock(character.$1, bodyTextOffset: character.$2)
        : 0;
    _restoreAfterLoad = false;
    controller.setCurrentChapter(current, bodyOffset: offset);
  }

  void _restorePosition() {
    if (!mounted || !_restoring) return;
    final ScrollController? scroll = _scroll;
    final double? top = _viewportTop;
    if (scroll == null || !scroll.hasClients || top == null) return;
    final position = controller.position;
    final int idx = position.chapterIndex;
    double delta;
    if (position.isTitlePage) {
      delta = -_titleExtent - scroll.position.pixels;
    } else {
      final RenderBox? section = _sectionBox(idx);
      if (section == null) return;
      double target = section.localToGlobal(Offset.zero).dy;
      if (position.charOffset > 0 && !controller.currentChapterLocked) {
        final ChapterOffsetMap? offsets = controller.offsetsOf(idx);
        if (offsets == null && !controller.hasError(idx)) return;
        final (int, int)? character =
            offsets?.visibleCharacterAt(position.charOffset);
        if (character != null) {
          final double? line = _proseKeys[idx]?.currentState?.bodyCharacterTop(
                character.$1,
                character.$2,
              );
          if (line == null) return;
          target = line;
        }
      }
      delta = target - top;
    }
    final ScrollPosition metrics = scroll.position;
    final double targetPixels = metrics.pixels + delta;
    if (targetPixels > metrics.maxScrollExtent && _prepareNextChapter()) {
      return;
    }
    final double destination = targetPixels.clamp(
      metrics.minScrollExtent,
      metrics.maxScrollExtent,
    );
    if ((destination - metrics.pixels).abs() >= 1) scroll.jumpTo(destination);
    _lastChapterCheckPx = destination;
    _restoreAfterLoad =
        controller.bodyOf(idx) == null && position.charOffset > 0;
    _restoring = false;
  }

  @override
  Widget build(BuildContext context) {
    final ReaderLabels labels = ReaderLabels.of(context);
    final int count = controller.flowChapters.length;
    final bool showTitle = _hasTitle;
    final int beforeOrigin = _origin - controller.flowChapters.first;
    final int afterOrigin = count - beforeOrigin;
    // 连续滚动模式：顶部当前章节信息、底部章节进度为固定信息栏（中间列表滚动）。
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTapToggleMenu,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.only(
              left: pagePadding.left,
              right: pagePadding.right,
              top: pagePadding.top,
            ),
            child: ReaderHeaderBar(
              title: controller.currentChapterTitle,
              theme: theme,
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                _titleExtent = constraints.maxHeight;
                final Object layout = (
                  constraints.biggest,
                  config.textStyle,
                  config.strut,
                  config.indent,
                  config.paragraphSpacing,
                  config.textAlign,
                  MediaQuery.textScalerOf(context),
                  Localizations.maybeLocaleOf(context),
                );
                if (_layout != layout) {
                  _layout = layout;
                  _restoring = true;
                }
                final String? body = controller.bodyOf(controller.chapterIndex);
                if (_restoreAfterLoad && body != null) {
                  _restoring = true;
                }
                if (_restoring) {
                  WidgetsBinding.instance
                      .addPostFrameCallback((_) => _restorePosition());
                }
                // 正文加载完成或视口变化，即使手指已经停下也重新检查接缝。
                _scheduleFlowUpdate();
                final ScrollController scroll = _scroll ??= ScrollController(
                  initialScrollOffset:
                      controller.onTitlePage ? -_titleExtent : 0,
                  keepScrollOffset: false,
                );
                final EdgeInsets padding = EdgeInsets.only(
                  left: pagePadding.left,
                  right: pagePadding.right,
                );
                return NotificationListener<ScrollNotification>(
                  onNotification: _onScroll,
                  child: CustomScrollView(
                    key: _listKey,
                    center: _centerKey,
                    controller: scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    // 兼容阅读器包支持的旧版 Flutter。
                    // ignore: deprecated_member_use
                    cacheExtent: _chapterLayoutCache,
                    slivers: <Widget>[
                      SliverPadding(
                        padding: padding,
                        sliver: SliverList.builder(
                          itemCount: beforeOrigin + (showTitle ? 1 : 0),
                          itemBuilder: (BuildContext context, int i) =>
                              i < beforeOrigin
                                  ? _section(context, _origin - i - 1, labels)
                                  : SizedBox(
                                      key: _titleKey,
                                      height: _titleExtent,
                                      child: controller.titlePageBuilder!(
                                        context,
                                        theme,
                                      ),
                                    ),
                        ),
                      ),
                      SliverPadding(
                        key: _centerKey,
                        padding: padding,
                        sliver: SliverList.builder(
                          itemCount: afterOrigin,
                          itemBuilder: (BuildContext context, int i) =>
                              _section(context, _origin + i, labels),
                        ),
                      ),
                      SliverPadding(
                        padding: padding,
                        sliver: SliverToBoxAdapter(child: _footer(labels)),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.only(
              left: pagePadding.left,
              right: pagePadding.right,
              bottom: pagePadding.bottom,
            ),
            child: ReaderFooterBar(
              theme: theme,
              chapterIndex: controller.chapterIndex,
              chapterCount: controller.chapterCount,
              pageIndex: 0,
              pageCount: 0, // 连续滚动无页码，仅显示章号与进度
              progress: controller.globalProgress,
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, int idx, ReaderLabels labels) {
    final ReaderPage? body = controller.offsetsOf(idx)?.blocks;
    final Widget section = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (idx != 0 && idx != _origin) ...<Widget>[
          const SizedBox(height: 8),
          Divider(color: theme.subTextColor.withValues(alpha: 0.3)),
          const SizedBox(height: 8),
        ],
        Text(
          controller.chapterTitleAt(idx),
          style: TextStyle(
            fontSize: config.fontSize + 4,
            fontWeight: FontWeight.w700,
            color: theme.textColor,
          ),
        ),
        const SizedBox(height: 16),
        _sectionBody(context, idx, body, labels),
        // 章末组件：连续滚动模式下紧随该章正文之后（付费章不显示）。
        if (controller.chapterEndBuilder != null &&
            !controller.chapterLocked(idx)) ...<Widget>[
          const SizedBox(height: 12),
          controller.chapterEndBuilder!(
            context,
            theme,
            ReaderChapterEndInfo(
              chapterIndex: idx,
              chapterTitle: controller.chapterTitleAt(idx),
              isLastChapter: idx >= controller.chapterCount - 1,
            ),
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
    return ConstrainedBox(
      key: _sectionKeys.putIfAbsent(idx, () => GlobalKey()),
      // 第一章较短时也能将扉页完全滚出视口。
      constraints:
          BoxConstraints(minHeight: idx == 0 && _hasTitle ? _titleExtent : 0),
      child: section,
    );
  }

  /// 付费章预览取多少字（连续滚动无分页，用定长预览近似「第一页」）。
  static const int _lockPreviewChars = 500;

  /// 取章节开头约 [_lockPreviewChars] 字作为付费章预览内容。
  ReaderPage _lockedPreview(ReaderPage page) {
    final List<ReaderBlock> out = <ReaderBlock>[];
    int chars = 0;
    for (final ReaderBlock b in page) {
      out.add(b);
      chars += b.length;
      if (chars >= _lockPreviewChars) break;
    }
    return out;
  }

  Widget _sectionBody(
      BuildContext context, int idx, ReaderPage? body, ReaderLabels labels) {
    // 未解锁付费章：显示开头一段预览 + 解锁块（连续滚动无“页”，取定长预览作“部分内容”）。
    if (controller.chapterLocked(idx) &&
        controller.chapterLockBuilder != null) {
      final Widget lockBlock = controller.chapterLockBuilder!(
        context,
        theme,
        controller.lockInfoFor(idx),
      );
      if (body == null) return lockBlock; // 正文未加载：仅显示解锁块
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ReaderProse(
            page: _lockedPreview(body),
            config: config,
            chapterIndex: idx,
            chapterTitle: controller.chapterTitleAt(idx),
          ),
          lockBlock,
        ],
      );
    }
    if (body != null) {
      return ReaderProse(
        key: _proseKeys.putIfAbsent(idx, () => GlobalKey<ReaderProseState>()),
        page: body,
        config: config,
        chapterIndex: idx,
        chapterTitle: controller.chapterTitleAt(idx),
      );
    }
    if (controller.hasError(idx)) {
      final error = buildChapterError(context, controller, idx);
      if (error != null) return error;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: <Widget>[
            Text(
              labels.loadFailed,
              style: TextStyle(fontSize: 13, color: theme.subTextColor),
            ),
            const SizedBox(width: 12),
            TextButton(
              onPressed: () => controller.retry(idx),
              style: TextButton.styleFrom(foregroundColor: theme.accentColor),
              child: Text(labels.retry),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Text(
        labels.loading,
        style: TextStyle(fontSize: 13, color: theme.subTextColor),
      ),
    );
  }

  Widget _footer(ReaderLabels labels) {
    final bool isLast =
        controller.flowChapters.last >= controller.chapterCount - 1;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          isLast ? labels.bookEnd : labels.loadingNext,
          style: TextStyle(fontSize: 13, color: theme.subTextColor),
        ),
      ),
    );
  }
}
