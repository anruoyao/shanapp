import 'package:book/common/app_colors.dart';
import 'package:book/platform/platform_activity.dart';
import 'package:flutter/material.dart';

Future<void> showActivityChoice(
  BuildContext context, {
  PlatformActivity? activity,
}) async {
  final service = activity ?? PlatformActivity.instance;
  final choice = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('站内阅读统计'),
      scrollable: true,
      content: const Text(
        '开启后，山海书盟会统计前台访问、打开的作品和章节、有效阅读时长，用于活跃人数和作品排行。不会为统计上传正文、搜索词或设备标识。\n\n登录时由本站核验账号并用代号汇总；游客使用最长 30 天的随机凭条。后台可见脱敏排行。切到后台或长时间未操作会暂停。\n\n选择仅保存在本机。不参加也可以正常阅读和同步进度，随时可在“个人中心 → 设置”调整。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('不参加'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('同意参加'),
        ),
      ],
    ),
  );
  if (choice == null) return;
  final saved = await service.choose(choice);
  if (!saved && context.mounted) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(const SnackBar(content: Text('设置未能保存到本机，请稍后再试。')));
  }
}

/// A non-blocking invitation; dismissal never opts the device in.
class ActivityNotice extends StatelessWidget {
  const ActivityNotice({super.key, this.activity});
  final PlatformActivity? activity;
  @override
  Widget build(BuildContext context) {
    if (!PlatformActivity.supported) return const SizedBox.shrink();
    final service = activity ?? PlatformActivity.instance;
    final palette = AppPalette.of(context);
    return ValueListenableBuilder<bool?>(
      valueListenable: service.consent,
      builder: (context, value, _) => value != null
          ? const SizedBox.shrink()
          : Material(
              color: palette.sheet,
              child: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      onPressed: () =>
                          showActivityChoice(context, activity: service),
                      child: Text(
                        '站内阅读统计未开启 · 了解与选择',
                        style: TextStyle(color: palette.accent, fontSize: 13),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '不参加阅读统计',
                    onPressed: () => service.choose(false),
                    icon: Icon(
                      Icons.close,
                      size: 18,
                      color: palette.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
