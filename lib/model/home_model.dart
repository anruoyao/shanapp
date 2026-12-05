import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:flutter/foundation.dart';

/// 首页数据：轮播、畅销、分类精选、榜单、新书与最近更新。
class HomeModel with ChangeNotifier {
  HomeModel({PlatformApi? api}) : _api = api ?? PlatformApi.instance;

  final PlatformApi _api;

  String channel = 'boy';
  bool loading = false;
  bool bootstrapped = false;
  String? error;

  List<PlatformBook> banners = [];
  List<PlatformBook> bestsellers = [];
  List<PlatformBook> latest = [];
  List<PlatformCategoryShelf> categoryShelves = [];
  List<PlatformBook> hotRank = [];
  List<PlatformBook> newBooks = [];

  Future<void> ensureLoaded() async {
    if (bootstrapped) return;
    await load();
  }

  Future<void> switchChannel(String value) async {
    if (value == channel || loading) return;
    channel = value;
    bootstrapped = false;
    await load();
  }

  Future<void> load() async {
    if (loading) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final home = await _api.home(channel: channel);
      banners = home.banners;
      bestsellers = home.bestsellers;
      latest = home.latest;
      categoryShelves =
          home.categoryBooks.where((shelf) => shelf.books.isNotEmpty).toList();

      // 榜单失败不影响首页主体展示。
      final ranks = await Future.wait([
        _api
            .rank(type: 'sale', period: 'week', channel: channel)
            .catchError((Object _) => <PlatformBook>[]),
        _api
            .rank(type: 'new', period: 'month', channel: channel)
            .catchError((Object _) => <PlatformBook>[]),
      ]);
      hotRank = ranks[0];
      newBooks = ranks[1];
      bootstrapped = true;
    } on PlatformApiException catch (e) {
      error = e.message;
    } catch (e) {
      error = '加载首页失败：$e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }
}
