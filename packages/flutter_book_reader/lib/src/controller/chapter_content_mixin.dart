import '../chapter_lock.dart';
import '../paginator.dart';
import '../reader_config.dart';
import 'chapter_offset_map.dart';
import 'reader_controller_base.dart';

/// 章节正文的按需加载、缓存与错误处理能力。
///
/// 正文通过 [ReaderControllerBase.source] 异步拉取并缓存；分页结果按
/// 「区域+章节」缓存。缓存有上限，会淘汰离当前章最远的章节以控制内存。
mixin ChapterContentMixin on ReaderControllerBase {
  /// 正文 / 分页缓存保留的最大章节数（超出后按距当前章的远近淘汰）。
  static const int maxCachedChapters = 12;

  final Map<int, String> _bodies = <int, String>{};
  final Map<int, ChapterOffsetMap> _offsetMaps = <int, ChapterOffsetMap>{};
  final Set<int> _loading = <int>{};
  final Map<int, Object> _errors = <int, Object>{};
  bool _disposed = false;
  int _loadGeneration = 0;
  final Map<String, List<ReaderPage>> _pageCache = <String, List<ReaderPage>>{};

  /// 已加载的正文（未加载返回 null）。
  String? bodyOf(int index) => _bodies[index];

  ChapterOffsetMap? offsetsOf(int index) {
    final String? body = bodyOf(index);
    if (body == null) return null;
    final String indent = config.indent;
    final ChapterOffsetMap? cached = _offsetMaps[index];
    if (cached != null && cached.indentLength == indent.length) return cached;
    return _offsetMaps[index] = ChapterOffsetMap(body, indent);
  }

  /// 构造付费章解锁块所需的章节信息（字数取已加载正文长度，未加载则 0）。
  ReaderLockInfo lockInfoFor(int index) => ReaderLockInfo(
        chapterIndex: index,
        chapterTitle: chapterTitleAt(index),
        wordCount: bodyOf(index)?.length ?? 0,
        isScrollMode: config.flipType == FlipType.scrollVertical,
      );

  bool isLoaded(int index) => _bodies.containsKey(index);
  bool isLoading(int index) => _loading.contains(index);

  /// 该章上次加载是否失败（可据此显示错误态并提供重试）。
  bool hasError(int index) => _errors.containsKey(index);

  Object? errorOf(int index) => _errors[index];

  Map<String, List<ReaderPage>> get pageCache => _pageCache;

  void clearPageCache() => _pageCache.clear();

  /// 确保某章正文已加载；完成或失败后通知刷新。
  ///
  /// 已失败的章不会自动重试——[pagesFor] 在每次 build 都会调用本方法，若不拦住
  /// 错误态就会形成「build → 加载 → 失败 → 通知 → build」的无限重试循环（既刷爆
  /// 请求，也让界面永远无法稳定）。重试必须由用户经 [retry] 显式触发。
  Future<void> ensureLoaded(int index) async {
    if (index < 0 ||
        index >= chapterCount ||
        _bodies.containsKey(index) ||
        _loading.contains(index) ||
        _errors.containsKey(index)) {
      return;
    }
    final int generation = _loadGeneration;
    _loading.add(index);
    _errors.remove(index);
    try {
      final String body = await source.loadChapterBody(index);
      if (_disposed || generation != _loadGeneration) return;
      _bodies[index] = body;
      _evictIfNeeded();
    } catch (error) {
      if (_disposed || generation != _loadGeneration) return;
      _errors[index] = error;
    } finally {
      if (generation == _loadGeneration) _loading.remove(index);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void replaceChapterBody(int index, String body) {
    _bodies[index] = body;
    _offsetMaps.remove(index);
    _errors.remove(index);
    _pageCache.removeWhere((String key, _) => key.endsWith('|$index'));
    signature = '';
    _evictIfNeeded();
    notifyListeners();
  }

  /// 重试加载失败的章节。
  Future<void> retry(int index) {
    _errors.remove(index);
    return ensureLoaded(index);
  }

  /// Called after access changes (e.g. purchase). Old lock failures must not
  /// prevent reopening adjacent chapters. Stop accepting pending results from
  /// before the access change; other load failures remain explicitly retryable.
  void invalidateChapterErrors(bool Function(Object error) matches) {
    if (_disposed) return;
    _loadGeneration++;
    _loading.clear();
    _errors.removeWhere((_, Object error) => matches(error));
    prefetchAround(chapterIndex);
    notifyListeners();
  }

  /// Called when the source's account changes. Never retain a previous
  /// account's bodies or their derived pagination, including late responses.
  void invalidateChapterContent() {
    if (_disposed) return;
    _loadGeneration++;
    _loading.clear();
    _errors.clear();
    _bodies.clear();
    _offsetMaps.clear();
    _pageCache.clear();
    pages = <ReaderPage>[];
    signature = '';
    prefetchAround(chapterIndex);
    notifyListeners();
  }

  /// 预取当前章及其相邻章，保证翻页/边界页顺滑。
  void prefetchAround(int index) {
    ensureLoaded(index);
    ensureLoaded(index - 1);
    ensureLoaded(index + 1);
  }

  /// 淘汰离当前章最远、且不在保护集内的缓存。
  void _evictIfNeeded() {
    if (_bodies.length <= maxCachedChapters) return;
    final Set<int> protectedIdx = <int>{
      chapterIndex - 1,
      chapterIndex,
      chapterIndex + 1,
      ...flowChapters,
    };
    final List<int> candidates =
        _bodies.keys.where((int k) => !protectedIdx.contains(k)).toList()
          ..sort(
            (int a, int b) =>
                (b - chapterIndex).abs().compareTo((a - chapterIndex).abs()),
          );
    for (final int k in candidates) {
      if (_bodies.length <= maxCachedChapters) break;
      _bodies.remove(k);
      _offsetMaps.remove(k);
      _pageCache.removeWhere((String key, _) => key.endsWith('|$k'));
    }
  }
}
