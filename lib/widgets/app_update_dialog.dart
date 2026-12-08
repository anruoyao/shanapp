import 'dart:async';

import 'package:book/common/app_colors.dart';
import 'package:book/entity/app_release.dart';
import 'package:book/service/app_update_service.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';

/// 展示可用版本、更新说明与下载进度。
class AppUpdateDialog extends StatefulWidget {
  final AppRelease release;
  final String currentVersion;

  const AppUpdateDialog({
    super.key,
    required this.release,
    required this.currentVersion,
  });

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  bool _isDownloading = false;
  int _downloadProgress = 0;
  bool _isInstalling = false;
  StreamSubscription<OtaEvent>? _otaSubscription;

  @override
  void dispose() {
    _otaSubscription?.cancel();
    super.dispose();
  }

  void _startOtaDownload() {
    final apkUrl = widget.release.downloadUrl;
    if (!apkUrl.toLowerCase().endsWith('.apk')) {
      // Direct asset not an APK — fallback to browser
      AppUpdateService.instance.openInBrowser(apkUrl);
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _isDownloading = true;
      _downloadProgress = 0;
      _isInstalling = false;
    });

    try {
      _otaSubscription = AppUpdateService.instance
          .startOtaDownload(apkUrl)
          .listen(
            (OtaEvent event) {
              switch (event.status) {
                case OtaStatus.DOWNLOADING:
                  final p =
                      int.tryParse(event.value ?? '0') ?? _downloadProgress;
                  if (mounted) {
                    setState(() {
                      _downloadProgress = p.clamp(0, 100);
                    });
                  }
                  break;
                case OtaStatus.INSTALLING:
                  if (mounted) {
                    setState(() {
                      _downloadProgress = 100;
                      _isInstalling = true;
                    });
                  }
                  break;
                case OtaStatus.ALREADY_RUNNING_ERROR:
                case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
                case OtaStatus.INTERNAL_ERROR:
                case OtaStatus.DOWNLOAD_ERROR:
                case OtaStatus.CHECKSUM_ERROR:
                  BotToast.showText(text: '应用内下载受限，已为您打开浏览器下载');
                  AppUpdateService.instance.openInBrowser(apkUrl);
                  if (mounted) {
                    Navigator.of(context).pop();
                  }
                  break;
                default:
                  break;
              }
            },
            onError: (dynamic error) {
              BotToast.showText(text: '下载失败，正在切换浏览器下载');
              AppUpdateService.instance.openInBrowser(apkUrl);
              if (mounted) {
                Navigator.of(context).pop();
              }
            },
          );
    } catch (e) {
      BotToast.showText(text: '启动更新失败，正在切换浏览器下载');
      AppUpdateService.instance.openInBrowser(apkUrl);
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = AppPalette.of(context);
    final accent = theme.bottomNavigationBarTheme.selectedItemColor ?? p.ink;
    final text = theme.textTheme;
    final changelog = widget.release.changelog.trim();

    return PopScope(
      canPop: !widget.release.forceUpdate,
      child: AlertDialog(
        backgroundColor: p.sheet,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        constraints: const BoxConstraints(maxWidth: 360),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        scrollable: true,
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        actionsPadding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
        title: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: p.fill,
                borderRadius: BorderRadius.circular(10),
              ),
              child: SizedBox.square(
                dimension: 40,
                child: Icon(Icons.system_update_alt, size: 20, color: accent),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    '发现新版本',
                    style: text.titleLarge?.copyWith(
                      color: p.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    widget.release.versionName,
                    style: text.labelLarge?.copyWith(color: accent),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '当前版本 ${widget.currentVersion}',
              style: text.bodySmall?.copyWith(color: p.inkSecondary),
            ),
            Divider(height: 22, color: p.hairline),
            Semantics(
              header: true,
              child: Text(
                '更新说明',
                style: text.titleSmall?.copyWith(
                  color: p.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              changelog.isEmpty ? '暂无更新说明。' : changelog,
              style: text.bodyMedium?.copyWith(
                color: p.inkSecondary,
                height: 1.55,
              ),
            ),
          ],
        ),
        actions: _isDownloading
            ? [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    LinearProgressIndicator(
                      value: _downloadProgress / 100,
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(2),
                      backgroundColor: p.fillStrong,
                      color: accent,
                      semanticsLabel: '更新下载进度',
                    ),
                    Semantics(
                      liveRegion: _isInstalling,
                      child: Text(
                        _isInstalling
                            ? '下载完成，正在打开安装程序…'
                            : '正在下载更新包… $_downloadProgress%',
                        style: text.bodySmall?.copyWith(color: p.inkSecondary),
                      ),
                    ),
                  ],
                ),
              ]
            : [
                if (!widget.release.forceUpdate)
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: p.inkSecondary,
                      minimumSize: const Size(44, 44),
                    ),
                    child: const Text('稍后再说'),
                  ),
                FilledButton(
                  onPressed: _startOtaDownload,
                  style: FilledButton.styleFrom(
                    backgroundColor: p.cta,
                    foregroundColor: p.onCta,
                    minimumSize: const Size(44, 44),
                  ),
                  child: const Text('立即更新'),
                ),
              ],
      ),
    );
  }
}
