import 'dart:async';

import 'package:book/common/app_colors.dart';
import 'package:book/entity/app_release.dart';
import 'package:book/service/app_update_service.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';

/// 更新弹窗：书法字标 + 版本信息 + 更新日志 + 整条「立即更新」。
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
  String _statusText = '准备下载…';
  StreamSubscription<OtaEvent>? _otaSubscription;

  /// 深色模式下把黑色墨迹反相为白色，保留透明通道。
  static const List<double> _invertMatrix = <double>[
    -1, 0, 0, 0, 255,
    0, -1, 0, 0, 255,
    0, 0, -1, 0, 255,
    0, 0, 0, 1, 0,
  ];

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
      _statusText = '正在下载更新包 (0%)…';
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
                      _downloadProgress = p;
                      _statusText = '正在下载更新包 ($p%)…';
                    });
                  }
                  break;
                case OtaStatus.INSTALLING:
                  if (mounted) {
                    setState(() {
                      _downloadProgress = 100;
                      _statusText = '下载完成，正在打开安装程序…';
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

  Widget _brandLogo(bool isDark) {
    final logo = Image.asset(
      'images/logo_shsm.png',
      width: 200,
      fit: BoxFit.contain,
    );
    if (!isDark) return logo;
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(_invertMatrix),
      child: logo,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final surfaceColor = isDark ? AppColors.surfaceDark : Colors.white;
    final textColor = isDark ? Colors.white : AppColors.textPrimary;
    final subTextColor = isDark
        ? const Color(0xFFA7ADB8)
        : AppColors.textSecondary;
    final lineColor = isDark ? AppColors.dividerDark : AppColors.divider;
    final cardColor = isDark ? const Color(0xFF20242C) : AppColors.fill;
    final versionColor = isDark ? const Color(0xFF8AB4FF) : AppColors.brand;
    final changelog = widget.release.changelog.isNotEmpty
        ? widget.release.changelog
        : '本次更新包含性能提升与体验优化。';

    return PopScope(
      canPop: !widget.release.forceUpdate,
      child: Dialog(
        backgroundColor: surfaceColor,
        insetPadding: const EdgeInsets.symmetric(horizontal: 30, vertical: 24),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 品牌头部
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isDark
                      ? const [Color(0xFF232A38), Color(0xFF1A1D24)]
                      : const [Color(0xFFEEF4FF), Colors.white],
                ),
              ),
              child: Column(
                children: [
                  _brandLogo(isDark),
                  const SizedBox(height: 14),
                  Text(
                    '发现新版本',
                    style: TextStyle(
                      fontSize: 19,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.brand.withValues(
                        alpha: isDark ? 0.22 : 0.08,
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${widget.currentVersion}  →  v${widget.release.versionName}',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                        color: versionColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // 更新日志 + 操作
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 2, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 3,
                        height: 12,
                        decoration: BoxDecoration(
                          color: AppColors.brand,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '更新日志',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: lineColor, width: 0.5),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 176),
                      child: SingleChildScrollView(
                        child: Text(
                          changelog,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.65,
                            color: subTextColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_isDownloading)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: _downloadProgress / 100.0,
                            minHeight: 8,
                            backgroundColor: AppColors.brand.withValues(
                              alpha: isDark ? 0.2 : 0.1,
                            ),
                            valueColor:
                                const AlwaysStoppedAnimation<Color>(
                                  AppColors.brand,
                                ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _statusText,
                              style: TextStyle(
                                fontSize: 12,
                                color: subTextColor,
                              ),
                            ),
                            Text(
                              '$_downloadProgress%',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: versionColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    )
                  else
                    Container(
                      height: 48,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF3B82F6), AppColors.brand],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.brand.withValues(alpha: 0.26),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: _startOtaDownload,
                          child: const Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.system_update_alt_rounded,
                                  size: 18,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 7),
                                Text(
                                  '立即更新',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.3,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (!widget.release.forceUpdate && !_isDownloading) ...[
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(
                          foregroundColor: subTextColor,
                          minimumSize: const Size(64, 32),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 4,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          '稍后再说',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.2,
                            color: subTextColor,
                            decoration: TextDecoration.underline,
                            decorationColor: subTextColor.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
