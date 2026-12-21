import 'dart:async';

import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:flutter/foundation.dart';

/// 首页频道和 WAP 推荐位。
class HomeModel with ChangeNotifier {
  HomeModel({PlatformApi? api})
    : _api = api ?? PlatformApi.instance,
      channel = PlatformConfig.appChannel {
    PlatformConfig.appChannelNotifier.addListener(_onChannelChanged);
  }

  final PlatformApi _api;
  bool _disposed = false;

  String channel = 'boy';
  bool loading = false;
  String? error;
  PlatformHome? home;
  int _requestGeneration = 0;

  void _onChannelChanged() {
    final next = PlatformConfig.appChannelNotifier.value;
    if (next == channel || (next != 'boy' && next != 'girl')) return;
    channel = next;
    home = null;
    error = null;
    loading = false;
    _requestGeneration++;
    if (!_disposed) {
      notifyListeners();
    }
    unawaited(load());
  }

  Future<void> ensureLoaded() async {
    if (home == null) await load();
  }

  Future<void> switchChannel(String value) async {
    if ((value != 'boy' && value != 'girl') || value == channel) return;
    await PlatformConfig.setAppChannel(value);
  }

  Future<void> load() async {
    if (loading || _disposed) return;
    final generation = ++_requestGeneration;
    final requestedChannel = channel;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await _api.home(channel: requestedChannel);
      if (generation != _requestGeneration || requestedChannel != channel) {
        return;
      }
      home = result;
    } on PlatformApiException catch (e) {
      if (generation == _requestGeneration) error = e.message;
    } catch (e) {
      if (generation == _requestGeneration) error = '加载首页失败：$e';
    } finally {
      if (generation == _requestGeneration) {
        loading = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    PlatformConfig.appChannelNotifier.removeListener(_onChannelChanged);
    super.dispose();
  }
}
