import 'dart:convert';

import 'package:book/common/app_colors.dart';
import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/common/read_setting.dart';
import 'package:book/entity/book.dart';
import 'package:book/event/event.dart';
import 'package:book/main.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/route/routes.dart';
import 'package:book/service/app_update_service.dart';
import 'package:book/service/tel_and_sms_service.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/book/category_page.dart';
import 'package:book/view/person/info_page.dart';
import 'package:book/view/person/profile_page.dart';
import 'package:book/widgets/pressable.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 「个人中心」：对齐 WAP `ru-center` 的身份栏、彩色服务宫格与浏览记录。
class Me extends ConsumerWidget {
  /// Hosted inside MainShell bottom tab.
  final bool embedded;

  const Me({this.embedded = false, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = AppPalette.of(context);
    final topPad = embedded
        ? MediaQuery.of(context).padding.top + 8
        : MediaQuery.of(context).padding.top;
    final shelf = ref.watch(shelfModelProvider).shelf;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: p.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: p.sheet,
        body: ListView(
          padding: EdgeInsets.fromLTRB(12, topPad, 12, 24),
          children: [
            _IdentityRow(palette: p),
            _MenuGrid(
              palette: p,
              children: [
                _MenuEntry(
                  icon: CupertinoIcons.person_2,
                  label: '关注/粉丝',
                  tint: const Color(0xFF4BBB7D),
                  onTap: () => _notice('关注与粉丝功能暂未开放，敬请期待'),
                ),
                _MenuEntry(
                  icon: CupertinoIcons.profile_circled,
                  label: '个人资料',
                  tint: const Color(0xFFFFA135),
                  onTap: () => _openProfile(context),
                ),
                _MenuEntry(
                  icon: CupertinoIcons.doc_text,
                  label: '作品管理',
                  tint: const Color(0xFF91A36A),
                  onTap: () => _notice('作品管理暂未开放，敬请期待'),
                ),
                _MenuEntry(
                  icon: CupertinoIcons.book,
                  label: '关注专栏',
                  tint: const Color(0xFFA9C95B),
                  onTap: () => _notice('关注专栏暂未开放，敬请期待'),
                ),
                _MenuEntry(
                  icon: CupertinoIcons.star,
                  label: '收藏',
                  tint: const Color(0xFF65C9E8),
                  onTap: () => _goShelf(),
                ),
                _MenuEntry(
                  icon: CupertinoIcons.chat_bubble_text,
                  label: '我发布的',
                  tint: const Color(0xFFF498A6),
                  onTap: () => _notice('我发布的内容暂未开放，敬请期待'),
                ),
              ],
            ),
            _MenuGrid(
              palette: p,
              children: [
                _MenuEntry(
                  icon: CupertinoIcons.creditcard,
                  label: '钱包',
                  tint: const Color(0xFFFFA135),
                  onTap: () => _openWallet(context, ref, p),
                ),
                _MenuEntry(
                  icon: CupertinoIcons.money_yen,
                  label: '充值中心',
                  tint: const Color(0xFFF88B72),
                  onTap: () => _notice('书币充值暂未开放，当前不会发起支付'),
                ),
                _MenuEntry(
                  icon: CupertinoIcons.star_circle,
                  label: '会员',
                  tint: const Color(0xFFFFA135),
                  onTap: () => _notice('会员服务暂未开放，敬请期待'),
                ),
                _MenuEntry(
                  icon: CupertinoIcons.calendar_today,
                  label: '任务',
                  tint: const Color(0xFFF7CA4C),
                  onTap: () => _openCheckin(context, p),
                ),
                _MenuEntry(
                  icon: CupertinoIcons.bell,
                  label: '消息',
                  tint: const Color(0xFF65C9E8),
                  onTap: () => _notice('消息功能暂未开放，敬请期待'),
                ),
                _MenuEntry(
                  icon: CupertinoIcons.settings,
                  label: '设置',
                  tint: const Color(0xFF9E83E4),
                  onTap: () => _openSettings(context, ref, p),
                ),
              ],
            ),
            _RecentSection(palette: p, books: shelf),
          ],
        ),
      ),
    );
  }

  void _notice(String text) => BotToast.showText(text: text);

  void _goShelf() => eventBus.fire(NavEvent(1));

  void _openProfile(BuildContext context) {
    if (!PlatformSession.isLoggedIn) {
      Routes.navigateTo(context, Routes.login);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ProfilePage()),
    );
  }

  // ---------------------------------------------------------------------------
  // 钱包 / 签到 / 设置弹层（对应 WAP reader-panels）
  // ---------------------------------------------------------------------------

  void _openWallet(BuildContext context, WidgetRef ref, AppPalette p) {
    final user = PlatformSession.user;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.sheet,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '钱包',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 18),
                decoration: BoxDecoration(
                  color: p.fill,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      '我的书币',
                      style: TextStyle(fontSize: 12, color: p.inkSecondary),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '—',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '书币服务暂未开放',
                      style: TextStyle(fontSize: 10.5, color: p.inkTertiary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '${user?.score ?? 0}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '现有积分',
                          style: TextStyle(
                            fontSize: 11,
                            color: p.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 0.5, height: 26, color: p.hairline),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '${user?.jinbi ?? 0}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '现有金币',
                          style: TextStyle(
                            fontSize: 11,
                            color: p.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: p.fill,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _ticketLabel(p, '月票'),
                    _ticketLabel(p, '推荐票'),
                    _ticketLabel(p, '催更票'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _primaryButton(
                p,
                text: '充值书币 · 暂未开放',
                onTap: () => _notice('书币充值暂未开放，当前不会发起支付'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ticketLabel(AppPalette p, String label) {
    return Row(
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: p.inkSecondary)),
        const SizedBox(width: 4),
        Text('—', style: TextStyle(fontSize: 12, color: p.ink)),
      ],
    );
  }

  void _openCheckin(BuildContext context, AppPalette p) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.sheet,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '任务',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 20),
              Icon(
                CupertinoIcons.calendar_today,
                size: 34,
                color: p.gold,
              ),
              const SizedBox(height: 12),
              Text(
                '每天签到，积攒阅读好礼',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '每日签到可得 50 积分',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: p.inkSecondary),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final day in const ['一', '二', '三', '四', '五', '六', '日'])
                    Column(
                      children: [
                        Text(
                          '周$day',
                          style: TextStyle(
                            fontSize: 10,
                            color: p.inkTertiary,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Icon(
                          CupertinoIcons.gift,
                          size: 17,
                          color: p.gold,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '+50',
                          style: TextStyle(
                            fontSize: 10,
                            color: p.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 20),
              _primaryButton(
                p,
                text: '签到领积分 · 敬请期待',
                onTap: () => _notice('签到暂未开放，开放后每日签到可得 50 积分'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openSettings(BuildContext context, WidgetRef ref, AppPalette p) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.sheet,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.78;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    '设置',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _settingRow(
                          p,
                          '个人资料',
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            _openProfile(context);
                          },
                        ),
                        _settingRow(
                          p,
                          '我的公开主页',
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            if (PlatformSession.isLoggedIn) {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const ProfilePage(),
                                ),
                              );
                            } else {
                              Routes.navigateTo(context, Routes.login);
                            }
                          },
                        ),
                        _settingRow(
                          p,
                          '公告中心',
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => InfoPage(),
                              ),
                            );
                          },
                        ),
                        _settingRow(
                          p,
                          '意见反馈',
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            locator<TelAndSmsService>()
                                .sendEmail('leetomlee123@gmail.com');
                          },
                        ),
                        _settingRow(
                          p,
                          '应用更新',
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            AppUpdateService.instance.checkUpdate(context);
                          },
                        ),
                        _settingRow(
                          p,
                          '运行日志',
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            Routes.navigateTo(context, Routes.logs);
                          },
                        ),
                        _settingRow(
                          p,
                          '关于',
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            _showAbout(context);
                          },
                        ),
                        if (PlatformSession.isLoggedIn)
                          _settingRow(
                            p,
                            '退出登录',
                            danger: true,
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              _confirmLogout(context, ref);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _settingRow(
    AppPalette p,
    String text, {
    required VoidCallback onTap,
    bool danger = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SafeArea(
          top: false,
          bottom: false,
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(
                        fontSize: 14,
                        color: danger ? p.sectionAccent : p.ink,
                      ),
                    ),
                  ),
                  Icon(
                    CupertinoIcons.chevron_right,
                    size: 13,
                    color: p.inkTertiary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _primaryButton(
    AppPalette p, {
    required String text,
    required VoidCallback onTap,
  }) {
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      haptic: false,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.cta,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: p.onCta,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Dialogs
  // ---------------------------------------------------------------------------

  void _confirmLogout(BuildContext context, WidgetRef ref) {
    showCupertinoDialog(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text('退出登录'),
        content: const Text('退出后需要重新登录才能同步账户数据'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              final shelf = ref.read(shelfModelProvider);
              final revoke = PlatformApi.instance.logout();
              await PlatformSession.clear();
              await shelf.dropAccountOut();
              await revoke;
            },
            child: const Text('退出'),
          ),
        ],
      ),
    );
  }

  void _showAbout(BuildContext context) {
    showCupertinoDialog(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text('山海书盟 V${SpUtil.getString(PrefsKeys.version)}'),
        content: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(ReadSetting.poet, textAlign: TextAlign.justify),
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Identity
// ---------------------------------------------------------------------------

class _IdentityRow extends StatelessWidget {
  const _IdentityRow({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final user = PlatformSession.user;
    final login = PlatformSession.isLoggedIn;
    final group = (user?.group ?? '').trim();
    return Pressable(
      scale: 0.99,
      haptic: false,
      onTap: () {
        if (!login) {
          Routes.navigateTo(context, Routes.login);
          return;
        }
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ProfilePage()),
        );
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 112),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 20),
        child: Row(
          children: [
            _avatar(user?.avatar ?? '', size: 54),
            const SizedBox(width: 16),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      login ? (user?.displayName ?? '书友') : '登录 / 注册',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        color: p.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: p.dark ? p.fillStrong : const Color(0xFF596177),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      login
                          ? (group.isEmpty ? '普通书友' : group)
                          : '未登录',
                      style: TextStyle(
                        fontSize: 10,
                        color: p.dark ? p.inkSecondary : Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              CupertinoIcons.chevron_right,
              size: 16,
              color: p.dark ? p.inkTertiary : const Color(0xFFC1C2C8),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatar(String url, {required double size}) {
    final p = palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: p.fill,
      ),
      clipBehavior: Clip.antiAlias,
      child: url.isNotEmpty
          ? Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _avatarFallback(size),
            )
          : _avatarFallback(size),
    );
  }

  Widget _avatarFallback(double size) {
    return Image.asset(
      'images/fu.png',
      width: size,
      height: size,
      fit: BoxFit.cover,
    );
  }
}

// ---------------------------------------------------------------------------
// Menu grid
// ---------------------------------------------------------------------------

class _MenuEntry {
  const _MenuEntry({
    required this.icon,
    required this.label,
    required this.tint,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color tint;
  final VoidCallback onTap;
}

class _MenuGrid extends StatelessWidget {
  const _MenuGrid({required this.palette, required this.children});

  final AppPalette palette;
  final List<_MenuEntry> children;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 3) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 6));
      rows.add(
        Row(
          children: [
            for (var j = 0; j < 3; j++)
              Expanded(
                child: i + j < children.length
                    ? _MenuCell(entry: children[i + j], palette: p)
                    : const SizedBox.shrink(),
              ),
          ],
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      decoration: BoxDecoration(
        color: p.dark ? p.fill : const Color(0xFFF6F6F7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: rows),
    );
  }
}

class _MenuCell extends StatelessWidget {
  const _MenuCell({required this.entry, required this.palette});

  final _MenuEntry entry;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: entry.onTap,
      scale: 0.94,
      haptic: false,
      child: SizedBox(
        height: 77,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 35,
              height: 35,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: entry.tint.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(entry.icon, size: 20, color: entry.tint),
            ),
            const SizedBox(height: 7),
            Text(
              entry.label,
              style: TextStyle(
                fontSize: 13,
                color: palette.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Recent books
// ---------------------------------------------------------------------------

class _RecentSection extends StatelessWidget {
  const _RecentSection({required this.palette, required this.books});

  final AppPalette palette;
  final List<Book> books;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final recent = books
        .where((book) => book.readingChapter.isNotEmpty)
        .take(10)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Pressable(
          haptic: false,
          scale: 0.99,
          onTap: () => eventBus.fire(NavEvent(1)),
          child: SizedBox(
            height: 46,
            child: Row(
              children: [
                Icon(
                  CupertinoIcons.time,
                  size: 17,
                  color: p.gold,
                ),
                const SizedBox(width: 7),
                Text(
                  '浏览记录',
                  style: TextStyle(
                    fontSize: 13,
                    color: p.ink,
                  ),
                ),
                const Spacer(),
                Icon(
                  CupertinoIcons.chevron_right,
                  size: 15,
                  color: p.dark ? p.inkTertiary : const Color(0xFFB8BAC1),
                ),
              ],
            ),
          ),
        ),
        if (recent.isEmpty)
          _empty(context, p)
        else
          SizedBox(
            height: 136,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: recent.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final book = recent[index];
                return Pressable(
                  scale: 0.96,
                  haptic: false,
                  onTap: () => Routes.navigateTo(
                    context,
                    Routes.read,
                    params: {'read': jsonEncode(book)},
                  ),
                  child: SizedBox(
                    width: 74,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: PicWidget(
                            book.coverUrl,
                            width: 74,
                            height: 100,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          book.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.4,
                            color: p.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _empty(BuildContext context, AppPalette p) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 26),
      alignment: Alignment.center,
      child: Column(
        children: [
          Icon(
            CupertinoIcons.time,
            size: 30,
            color: p.inkTertiary,
          ),
          const SizedBox(height: 8),
          Text(
            '还没有浏览记录',
            style: TextStyle(fontSize: 12, color: p.inkSecondary),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CategoryPage()),
            ),
            child: Text(
              '去发现喜欢的故事',
              style: TextStyle(fontSize: 12, color: p.accent),
            ),
          ),
        ],
      ),
    );
  }
}
