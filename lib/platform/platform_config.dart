import 'package:book/common/local_store.dart';
import 'package:flutter/foundation.dart';

/// 小说平台（山海书盟）App API 配置。
///
/// 平台接口入口：`https://shbook.top/api/v1/index.php?r=<route>`。
class PlatformConfig {
  PlatformConfig._();

  static const String _appChannelKey = 'platform_app_channel';
  static String _appChannel = 'boy';
  static bool _appChannelLoaded = false;
  static final ValueNotifier<String> appChannelNotifier = ValueNotifier('boy');

  /// Current persisted catalogue channel. Defaults to the male channel for
  /// installations that predate channel selection.
  static String get appChannel => _appChannel;

  static Future<void> loadAppChannel() async {
    if (_appChannelLoaded) return;
    final saved = SpUtil.getString(_appChannelKey, defValue: 'boy');
    _appChannel = saved == 'girl' ? 'girl' : 'boy';
    appChannelNotifier.value = _appChannel;
    _appChannelLoaded = true;
  }

  static Future<void> setAppChannel(String channel) async {
    if (channel != 'boy' && channel != 'girl') return;
    _appChannel = channel;
    _appChannelLoaded = true;
    appChannelNotifier.value = channel;
    try {
      await SpUtil.putString(_appChannelKey, channel);
    } catch (_) {
      // Widget/API callers in isolated contexts may not have run AppInit.
    }
  }

  /// 生产环境 App API 入口。
  static const String apiBase = 'https://shbook.top/api/v1/index.php';

  /// 生产环境 WAP 入口，供尚未部署 App 书友圈接口的旧版本兼容读取。
  static const String webBase = 'https://shbook.top';

  /// Resolve an image URL returned by the App API or embedded WAP markup.
  ///
  /// Book and avatar media may be absolute, protocol-relative, or relative to
  /// the platform site root. Unsupported schemes and malformed hosts are
  /// treated as missing media so image widgets can show their placeholder.
  static String resolveMediaUrl(String raw) {
    final value = raw.trim().replaceAll('&amp;', '&');
    if (value.isEmpty) return '';

    final uri = Uri.tryParse(value);
    if (uri == null) return '';
    final resolved = uri.hasScheme
        ? uri
        : Uri.parse('$webBase/').resolveUri(uri);
    if ((resolved.scheme != 'http' && resolved.scheme != 'https') ||
        resolved.host.isEmpty) {
      return '';
    }
    return resolved.toString();
  }

  /// 平台书籍在本地使用的来源标识。
  static const String sourceUrl = 'platform://shbook';

  /// 平台展示名称。
  static const String sourceName = '山海书盟';

  /// 本地书籍 ID 前缀，避免与历史书籍 ID 冲突。
  static const String bookIdPrefix = 'shbook:';

  /// 登录设备标识。
  static const String device = 'flutter-app';

  /// 平台书籍 ID → 本地书籍主键。
  static String bookKey(int id) => '$bookIdPrefix$id';

  /// 本地主键 / bookUrl → 平台书籍 ID。
  static int? bookIdOf(String idOrKey) {
    final value = idOrKey.trim();
    if (value.isEmpty) return null;
    final raw = value.startsWith(bookIdPrefix)
        ? value.substring(bookIdPrefix.length)
        : value;
    return int.tryParse(raw);
  }

  /// 章节目录主键（chapters 表主键需全局唯一）。
  static String chapterKey(String bookKey, int chapterId) =>
      '$bookKey:c$chapterId';
}
