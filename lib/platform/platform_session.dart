import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_profile.dart';
import 'package:flutter/foundation.dart';

typedef PlatformAccount = ({int id, String token});

/// 平台登录态：Token 与最近一次用户信息，持久化在 SharedPreferences。
class PlatformSession {
  PlatformSession._();

  static final _changes = ValueNotifier<int>(0);
  static final _profileChanges = ValueNotifier<PlatformUserProfile?>(null);

  static ValueListenable<int> get changes => _changes;
  static int get revision => _changes.value;

  /// Confirmed profile changes are independent of the authentication revision.
  /// The snapshot contains only public fields and is cleared on account switch.
  static ValueListenable<PlatformUserProfile?> get profileChanges =>
      _profileChanges;

  static String get token => SpUtil.getString(PrefsKeys.platformToken);

  static bool get isLoggedIn => token.isNotEmpty;

  static PlatformUser? get user {
    final raw = SpUtil.getObject(PrefsKeys.platformUser);
    if (raw == null) return null;
    return PlatformUser.fromJson(raw);
  }

  static PlatformAccount? get account {
    final currentToken = token;
    if (currentToken.isEmpty) return null;
    final id = user?.ucode ?? 0;
    return id > 0 ? (id: id, token: currentToken) : null;
  }

  static Future<void> save({
    required String token,
    required PlatformUser user,
  }) async {
    final previous = account;
    final previousToken = PlatformSession.token;
    final writes = Future.wait([
      SpUtil.putObject(PrefsKeys.platformUser, user.toJson()),
      SpUtil.putString(PrefsKeys.platformToken, token),
    ]);
    // SharedPreferences changes its in-memory values before writing to disk.
    if (account != previous || token != previousToken) {
      _profileChanges.value = null;
      _changes.value++;
    }
    await writes;
  }

  static bool isCurrent(PlatformAccount owner, int sessionRevision) =>
      revision == sessionRevision && account == owner;

  /// Merge only the confirmed public fields into the latest cached account.
  /// There is no asynchronous gap between checking ownership and this write.
  static Future<void> applyProfile(
    PlatformAccount owner,
    int sessionRevision,
    PlatformUserProfile profile,
  ) async {
    if (profile.ucode != owner.id || !isCurrent(owner, sessionRevision)) return;
    final cached = SpUtil.getObject(PrefsKeys.platformUser);
    if (cached == null ||
        (cached['nickname'] == profile.nickname &&
            cached['avatar'] == profile.avatar)) {
      return;
    }
    final write = SpUtil.putObject(PrefsKeys.platformUser, {
      ...cached,
      'nickname': profile.nickname,
      'avatar': profile.avatar,
    });
    _profileChanges.value = profile;
    await write;
  }

  static Future<void> updateWallet(
    PlatformAccount owner, {
    int? coins,
    required int score,
  }) async {
    if (account != owner) return;
    final profile = user;
    if (profile == null) return;
    await SpUtil.putObject(PrefsKeys.platformUser, {
      ...profile.toJson(),
      'jinbi': ?coins,
      'score': score,
    });
  }

  static Future<void> clear() async {
    final hadToken = token.isNotEmpty;
    final writes = Future.wait([
      SpUtil.remove(PrefsKeys.platformToken),
      SpUtil.remove(PrefsKeys.platformUser),
    ]);
    _profileChanges.value = null;
    if (hadToken) _changes.value++;
    await writes;
  }
}
