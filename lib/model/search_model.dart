import 'package:book/common/local_store.dart';
import 'package:book/entity/book_info.dart';
import 'package:book/entity/search_item.dart';
import 'package:book/platform/platform_api.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';

/// 平台书城搜索（书名 / 作者），支持分页加载。
class SearchModel with ChangeNotifier {
  SearchModel({PlatformApi? api}) : _api = api ?? PlatformApi.instance;

  final PlatformApi _api;

  List<String> searchHistory = [];
  BuildContext? context;
  bool showResult = false;
  List<SearchItem> bks = [];
  bool loading = false;

  /// True after a page returns empty results — stops further load-more.
  bool noMore = false;

  String historyKey = "";
  int page = 1;
  var word = "";
  TextEditingController? controller;

  /// Bumps on each new search so stale responses are discarded.
  int _searchGen = 0;

  void clear() {
    searchHistory = [];
    showResult = false;
    bks = [];
    historyKey = "";
    page = 1;
    word = "";
    noMore = false;
    loading = false;
    _searchGen++;
  }

  /// Open book detail via platform API.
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

  Future<void> loadMore() async {
    if (loading || noMore || word.isEmpty) return;
    page += 1;
    final gen = ++_searchGen;
    loading = true;
    notifyListeners();
    try {
      final result = await _api.search(word, page: page);
      if (gen != _searchGen) return;
      bks.addAll(result.list.map((book) => book.toSearchItem()));
      noMore = result.list.isEmpty || result.page >= result.pages;
    } on PlatformApiException catch (e) {
      if (gen != _searchGen) return;
      noMore = true;
      BotToast.showText(text: '搜索失败：${e.message}');
    } catch (e) {
      if (gen != _searchGen) return;
      noMore = true;
      BotToast.showText(text: '搜索失败：$e');
    } finally {
      if (gen == _searchGen) {
        loading = false;
        notifyListeners();
      }
    }
  }

  List<Widget> getHistory() {
    List<Widget> wds = [];
    for (var value in searchHistory) {
      wds.add(GestureDetector(
        onTap: () {
          word = value;
          controller?.text = value;
          search(value);
          notifyListeners();
        },
        child: Chip(
          label: Text(value),
          padding: EdgeInsets.all(2),
        ),
      ));
    }

    return wds;
  }

  void setHistory(String value) {
    if (value.isEmpty) {
      return;
    }
    for (var ii = 0; ii < searchHistory.length; ii++) {
      if (searchHistory[ii] == value) {
        searchHistory.removeAt(ii);
      }
    }
    searchHistory.insert(0, value);
    if (SpUtil.haveKey(historyKey)) {
      SpUtil.remove(historyKey);
    }
    SpUtil.putStringList(historyKey, searchHistory);
  }

  void initHistory() {
    if (SpUtil.haveKey(historyKey)) {
      searchHistory = SpUtil.getStringList(historyKey);
    }
    notifyListeners();
  }

  void clearHistory() {
    SpUtil.remove(historyKey);
    searchHistory = [];
    notifyListeners();
  }

  void reset() {
    if (word.isEmpty) {
      return;
    }
    word = "";
    page = 1;
    showResult = false;
    noMore = false;
    loading = false;
    _searchGen++;
    notifyListeners();
  }

  Future search(String w) async {
    final keyword = w.trim();
    word = keyword;
    if (keyword.isEmpty) return;
    setHistory(keyword);
    showResult = true;
    bks = [];
    page = 1;
    noMore = false;
    if (context != null) {
      FocusScope.of(context!).requestFocus(FocusNode());
    }
    final gen = ++_searchGen;
    loading = true;
    notifyListeners();
    try {
      final result = await _api.search(keyword, page: 1);
      if (gen != _searchGen) return;
      bks = result.list.map((book) => book.toSearchItem()).toList();
      noMore = bks.isEmpty || result.page >= result.pages;
    } on PlatformApiException catch (e) {
      if (gen != _searchGen) return;
      noMore = true;
      BotToast.showText(text: '搜索失败：${e.message}');
    } catch (e) {
      if (gen != _searchGen) return;
      noMore = true;
      BotToast.showText(text: '搜索失败：$e');
    } finally {
      if (gen == _searchGen) {
        loading = false;
        notifyListeners();
      }
    }
  }
}
