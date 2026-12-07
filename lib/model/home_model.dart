import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:flutter/foundation.dart';

/// 首页频道和 WAP 推荐位。
class HomeModel with ChangeNotifier {
  HomeModel({PlatformApi? api}) : _api = api ?? PlatformApi.instance;

  final PlatformApi _api;
  bool _disposed = false;

  String channel = 'boy';
  bool loading = false;
  String? error;
  PlatformHome? home;

  Future<void> ensureLoaded() async {
    if (home == null) await load();
  }

  Future<void> switchChannel(String value) async {
    if (value == channel || loading) return;
    channel = value;
    home = null;
    await load();
  }

  Future<void> load() async {
    if (loading || _disposed) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      home = await _api.home(channel: channel);
    } on PlatformApiException catch (e) {
      error = e.message;
    } catch (e) {
      error = '加载首页失败：$e';
    } finally {
      loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
