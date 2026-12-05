import 'dart:async';

import 'package:book/common/app_log.dart';
import 'package:book/entity/app_release.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/widgets/app_update_dialog.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// 检查后台「app管理 - app版本」中发布的新版本，并执行 APK 更新。
class AppUpdateService {
  AppUpdateService._();
  static final AppUpdateService instance = AppUpdateService._();

  PackageInfo? _cachedPackageInfo;

  /// Get current local package info via package_info_plus.
  Future<PackageInfo> getPackageInfo() async {
    final cached = _cachedPackageInfo;
    if (cached != null) return cached;
    try {
      final info = await PackageInfo.fromPlatform();
      _cachedPackageInfo = info;
      return info;
    } catch (e) {
      AppLog.w('Update', 'PackageInfo.fromPlatform failed: $e');
      return PackageInfo(
        appName: '山海书盟',
        packageName: 'com.shbook.top',
        version: '1.0.0',
        buildNumber: '1',
      );
    }
  }

  /// 后台版本序号大于本地构建号时视为有新版本。
  static bool hasNewVersion({
    required int localBuildNumber,
    required PlatformAppVersion latest,
  }) => latest.versionCode > localBuildNumber;

  /// Start OTA APK download & installation stream.
  Stream<OtaEvent> startOtaDownload(String downloadUrl) {
    return OtaUpdate().execute(
      downloadUrl,
      destinationFilename: 'aikanshu_update.apk',
    );
  }

  /// Open external browser / direct APK download page.
  Future<bool> openInBrowser(String url) async {
    try {
      final uri = Uri.parse(url);
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      AppLog.e('Update', 'openInBrowser failed url=$url', error: e);
      return false;
    }
  }

  AppRelease _toRelease(PlatformAppVersion version) => AppRelease(
    versionName: version.versionName,
    changelog: version.changelog,
    downloadUrl: version.downloadUrl,
    forceUpdate: version.forceUpdate,
  );

  /// Check update with UI feedback (dialog / toast).
  Future<void> checkUpdate(
    BuildContext context, {
    bool showToastIfLatest = true,
    bool background = false,
  }) async {
    CancelFunc? cancelLoading;
    if (!background) {
      cancelLoading = BotToast.showLoading();
    }

    try {
      final packageInfo = await getPackageInfo();
      final localVer = packageInfo.version;
      final localBuild = int.tryParse(packageInfo.buildNumber) ?? 1;

      final latest = await PlatformApi.instance.appVersion(
        versionCode: localBuild,
      );
      cancelLoading?.call();

      if (latest == null ||
          latest.downloadUrl.isEmpty ||
          !hasNewVersion(localBuildNumber: localBuild, latest: latest)) {
        if (showToastIfLatest && !background) {
          BotToast.showText(text: '当前已是最新版本 (v$localVer)');
        }
        return;
      }

      if (context.mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogCtx) => AppUpdateDialog(
            release: _toRelease(latest),
            currentVersion: '$localVer+$localBuild',
          ),
        );
      }
    } catch (e, st) {
      cancelLoading?.call();
      AppLog.e('Update', 'checkUpdate error', error: e, stackTrace: st);
      if (!background) {
        BotToast.showText(text: '检查更新异常，请稍后重试');
      }
    }
  }
}
