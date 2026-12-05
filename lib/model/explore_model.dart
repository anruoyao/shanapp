import 'package:book/entity/book_info.dart';
import 'package:book/entity/search_item.dart';
import 'package:book/platform/platform_api.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';

/// 发现页顶部栏目。
class ExploreKind {
  const ExploreKind({required this.title, required this.url});

  final String title;
  final String url;
}

/// 发现页：平台书城推荐、分类与榜单。
class ExploreModel with ChangeNotifier {
  ExploreModel({PlatformApi? api}) : _api = api ?? PlatformApi.instance;

  static const String _homeUrl = 'home';
  static const String _rankSaleUrl = 'rank:sale';
  static const String _rankNewUrl = 'rank:new';

  final PlatformApi _api;

  List<ExploreKind> kinds = [];
  ExploreKind? activeKind;

  List<SearchItem> books = [];
  bool loading = false;
  bool bootstrapped = false;

  /// True after a page returns empty results — stops further load-more.
  bool noMore = false;
  int page = 1;
  String? error;

  Future<void> ensureLoaded() async {
    if (bootstrapped) return;
    await reloadSources();
  }

  /// 加载平台分类并刷新当前栏目（页面刷新按钮复用此入口）。
  Future<void> reloadSources() async {
    loading = true;
    error = null;
    noMore = false;
    notifyListeners();
    try {
      final categories = await _api.categories();
      final previous = activeKind?.url;
      kinds = [
        const ExploreKind(title: '推荐', url: _homeUrl),
        for (final category in categories)
          ExploreKind(title: category.name, url: 'cat:${category.id}'),
        const ExploreKind(title: '畅销榜', url: _rankSaleUrl),
        const ExploreKind(title: '新书榜', url: _rankNewUrl),
      ];
      activeKind = kinds.firstWhere(
        (kind) => kind.url == previous,
        orElse: () => kinds.first,
      );
      bootstrapped = true;
      await loadBooks(refresh: true);
    } catch (e) {
      error = '加载书城失败：$e';
      loading = false;
      notifyListeners();
    }
  }

  Future<void> selectKind(ExploreKind kind) async {
    if (activeKind?.url == kind.url) return;
    activeKind = kind;
    await loadBooks(refresh: true);
  }

  Future<void> loadBooks({bool refresh = false}) async {
    final kind = activeKind;
    if (kind == null) return;
    if (refresh) {
      page = 1;
      books = [];
      noMore = false;
    }

    loading = true;
    error = null;
    notifyListeners();
    try {
      if (kind.url == _homeUrl) {
        final home = await _api.home();
        final seen = <int>{};
        books = [
          for (final book in [
            ...home.banners,
            ...home.bestsellers,
            ...home.latest,
          ])
            if (seen.add(book.id)) book.toSearchItem(),
        ];
        noMore = true;
      } else if (kind.url.startsWith('rank:')) {
        final list = await _api.rank(type: kind.url.substring(5));
        books = [for (final book in list) book.toSearchItem()];
        noMore = true;
      } else {
        final categoryId = int.tryParse(kind.url.replaceFirst('cat:', '')) ?? 0;
        final result = await _api.books(categoryId: categoryId, page: page);
        books.addAll(result.list.map((book) => book.toSearchItem()));
        noMore = result.page >= result.pages || result.list.isEmpty;
        if (page == 1 && books.isEmpty) error = '该分类暂无内容';
      }
    } catch (e) {
      error = '加载失败：$e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> loadMore() async {
    if (loading || noMore) return;
    page += 1;
    await loadBooks();
  }

  Future<BookInfo?> openDetail(SearchItem item) async {
    final bookId = int.tryParse(item.bookUrl.trim());
    if (bookId == null) {
      BotToast.showText(text: '该书籍缺少平台 ID，请重新搜索');
      return null;
    }
    try {
      final detail = await _api.book(bookId);
      return detail.toBookInfo();
    } on PlatformApiException catch (e) {
      BotToast.showText(text: '获取详情失败：${e.message}');
      return null;
    } catch (e) {
      BotToast.showText(text: '获取详情失败：$e');
      return null;
    }
  }
}
