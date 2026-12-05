import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_models.dart';

/// 平台登录态：Token 与最近一次用户信息，持久化在 SharedPreferences。
class PlatformSession {
  PlatformSession._();

  static String get token => SpUtil.getString(PrefsKeys.platformToken);

  static bool get isLoggedIn => token.isNotEmpty;

  static PlatformUser? get user {
    final raw = SpUtil.getObject(PrefsKeys.platformUser);
    if (raw == null) return null;
    return PlatformUser.fromJson(raw);
  }

  static Future<void> save({
    required String token,
    required PlatformUser user,
  }) async {
    await SpUtil.putString(PrefsKeys.platformToken, token);
    await SpUtil.putObject(PrefsKeys.platformUser, user.toJson());
  }

  static Future<void> clear() async {
    await SpUtil.remove(PrefsKeys.platformToken);
    await SpUtil.remove(PrefsKeys.platformUser);
  }
}
