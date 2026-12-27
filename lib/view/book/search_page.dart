import 'package:book/common/app_colors.dart';
import 'package:book/common/common.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/model/search_model.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_navigation.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/system/activity_surface.dart';
import 'package:book/widgets/pressable.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 搜索页：对齐 WAP 的搜索头部、热门搜索、历史搜索与结果列表。
class Search extends ConsumerStatefulWidget {
  final String type;
  final String name;

  /// When true, hosted inside [MainShell] — no back button, keep state.
  final bool embedded;

  const Search(this.type, this.name, {super.key, this.embedded = false});

  @override
  ConsumerState<Search> createState() {
    return _SearchState();
  }
}

class _SearchState extends ConsumerState<Search> {
  late SearchModel searchModel;
  final TextEditingController controller = TextEditingController();

  List<String> _hotWords = const [];
  int _hotOffset = 0;
  bool _loadingHot = true;

  static const _fallbackHot = [
    '穿越',
    '赘婿',
    '系统流',
    '都市',
    '历史',
    '玄幻',
    '悬疑',
    '科幻',
    '仙侠',
    '游戏',
  ];

  @override
  void initState() {
    super.initState();
    searchModel = ref.read(searchModelProvider);
    if (widget.type == 'book' && widget.name != '') {
      controller.text = widget.name;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      initModel();
      _loadHotWords();
    });
  }

  @override
  void dispose() {
    if (!widget.embedded) {
      try {
        searchModel.clear();
      } catch (_) {}
    }
    if (!widget.embedded) {
      controller.dispose();
    }
    super.dispose();
  }

  void initModel() {
    searchModel.context = context;
    searchModel.controller = controller;
    searchModel.historyKey = PrefsKeys.bookSearchHistory;
    searchModel.initHistory();
  }

  Future<void> _loadHotWords() async {
    try {
      final list = await PlatformApi.instance.rank(
        type: 'sale',
        period: 'week',
      );
      final words = list
          .map((book) => book.title.trim())
          .where((title) => title.isNotEmpty)
          .take(12)
          .toList();
      if (!mounted) return;
      setState(() {
        _hotWords = words;
        _loadingHot = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingHot = false);
    }
  }

  List<String> get _visibleHot {
    final source = _hotWords.isEmpty ? _fallbackHot : _hotWords;
    if (source.length <= 10) return source;
    return [
      for (var i = 0; i < 10; i++) source[(_hotOffset + i) % source.length],
    ];
  }

  void _useKeyword(String value) {
    controller.text = value;
    controller.selection = TextSelection.fromPosition(
      TextPosition(offset: value.length),
    );
    searchModel.search(value);
    setState(() {});
  }

  void _cancel() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).maybePop();
    } else {
      searchModel.reset();
      controller.clear();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) =>
      ActivitySurface.browse('search', _searchScreen(context));

  Widget _searchScreen(BuildContext context) {
    final d = ref.watch(searchModelProvider);
    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _SearchHeader(
              palette: p,
              controller: controller,
              onChanged: (_) => setState(() {}),
              onSubmitted: (word) => searchModel.search(word),
              onClear: () {
                controller.text = '';
                searchModel.reset();
                setState(() {});
              },
              onCancel: _cancel,
            ),
            Expanded(
              child: d.showResult
                  ? _resultBody(d, p)
                  : _suggestionBody(d, p),
            ),
          ],
        ),
      ),
    );
  }

  Widget _suggestionBody(SearchModel model, AppPalette p) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '热门搜索',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
              ),
              const Spacer(),
              Pressable(
                onTap: () => setState(() => _hotOffset += 1),
                haptic: false,
                child: Row(
                  children: [
                    Icon(
                      CupertinoIcons.arrow_2_circlepath,
                      size: 13,
                      color: p.inkTertiary,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '换一换',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: p.inkTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loadingHot && _hotWords.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: CupertinoActivityIndicator(
                  radius: 11,
                  color: p.inkTertiary,
                ),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final word in _visibleHot)
                  _KeywordChip(
                    text: word,
                    palette: p,
                    onTap: () => _useKeyword(word),
                  ),
              ],
            ),
          const SizedBox(height: 26),
          Row(
            children: [
              Text(
                '历史搜索',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
              ),
              const Spacer(),
              if (model.searchHistory.isNotEmpty)
                Pressable(
                  onTap: () => model.clearHistory(),
                  haptic: false,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      CupertinoIcons.trash,
                      size: 16,
                      color: p.inkTertiary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (model.searchHistory.isEmpty)
            Text(
              '暂无搜索历史',
              style: TextStyle(fontSize: 12, color: p.inkTertiary),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final word in model.searchHistory)
                  _KeywordChip(
                    text: word,
                    palette: p,
                    onTap: () => _useKeyword(word),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _resultBody(SearchModel model, AppPalette p) {
    if (model.loading && model.bks.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 140),
          Center(
            child: CupertinoActivityIndicator(radius: 14, color: p.accent),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              '正在搜索…',
              style: TextStyle(fontSize: 13, color: p.inkSecondary),
            ),
          ),
        ],
      );
    }
    if (model.bks.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Icon(
            CupertinoIcons.search,
            size: 34,
            color: p.inkTertiary,
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              '暂无搜索结果',
              style: TextStyle(fontSize: 14, color: p.inkSecondary),
            ),
          ),
        ],
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
          model.loadMore();
        }
        return false;
      },
      child: Container(
        color: p.sheet,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: model.bks.length + (model.loading || model.noMore ? 1 : 0),
          itemBuilder: (c, i) {
            if (i >= model.bks.length) {
              return SizedBox(
                height: 56,
                child: Center(
                  child: model.loading
                      ? const CupertinoActivityIndicator()
                      : Text(
                          '到底了',
                          style: TextStyle(
                            fontSize: 11,
                            color: p.inkTertiary,
                          ),
                        ),
                ),
              );
            }
            final item = model.bks[i];
            return Container(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: p.hairline, width: 0.5),
                ),
              ),
              child: Pressable(
                haptic: false,
                scale: 0.99,
                onTap: () => openSearchItemDetail(context, item.bookUrl),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: PicWidget(
                          item.coverUrl,
                          width: 56,
                          height: 74,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: p.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [item.author, item.category]
                                  .where((value) => value.trim().isNotEmpty)
                                  .join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: p.inkSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.description.isEmpty
                                  ? '暂无简介'
                                  : item.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: p.inkTertiary,
                              ),
                            ),
                            if (item.latestChapter.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                '最新：${item.latestChapter}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: p.inkTertiary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SearchHeader extends StatelessWidget {
  const _SearchHeader({
    required this.palette,
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onCancel,
  });

  final AppPalette palette;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 34,
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(
                color: p.fill,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.search,
                    size: 16,
                    color: p.inkTertiary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      onSubmitted: onSubmitted,
                      onChanged: onChanged,
                      textInputAction: TextInputAction.search,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.2,
                        color: p.ink,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 8),
                        hintText: '请输入您想搜索的任何内容',
                        hintStyle: TextStyle(
                          fontSize: 13,
                          color: p.inkTertiary,
                        ),
                      ),
                    ),
                  ),
                  if (controller.text.isNotEmpty)
                    GestureDetector(
                      onTap: onClear,
                      child: SizedBox(
                        width: 30,
                        height: 34,
                        child: Icon(
                          CupertinoIcons.clear_circled_solid,
                          size: 16,
                          color: p.inkTertiary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Pressable(
            onTap: onCancel,
            haptic: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                '取消',
                style: TextStyle(
                  fontSize: 13,
                  color: p.inkSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeywordChip extends StatelessWidget {
  const _KeywordChip({
    required this.text,
    required this.palette,
    required this.onTap,
  });

  final String text;
  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: palette.fill,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            color: palette.inkSecondary,
          ),
        ),
      ),
    );
  }
}
