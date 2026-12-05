import 'dart:convert';

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/entity/book.dart';
import 'package:book/event/event.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/route/routes.dart';
import 'package:book/store/providers.dart';
import 'package:book/widgets/pressable.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 个人主页（对外展示）：对齐 WAP 的居中身份区 + 白色作品卡片。
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(shelfModelProvider).refreshShelf();
    });
  }

  void _backToShelf() {
    Navigator.of(context).pop();
    eventBus.fire(NavEvent(1));
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final shelf = ref.watch(shelfModelProvider).shelf;
    final user = PlatformSession.user;
    final login = PlatformSession.isLoggedIn;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: p.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: p.canvas,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Container(
                height: 44,
                color: p.sheet,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    Pressable(
                      onTap: () => Navigator.of(context).pop(),
                      haptic: false,
                      child: SizedBox(
                        width: 40,
                        height: 44,
                        child: Icon(
                          CupertinoIcons.chevron_back,
                          size: 21,
                          color: p.ink,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '个人主页',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: p.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 40),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    _buildIdentityHeader(p, user, login),
                    _buildStats(p, user, shelf.length),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: _buildActionPill(p, login),
                    ),
                    const SizedBox(height: 14),
                    _buildShelfFeed(p, shelf),
                    const SizedBox(height: 8),
                    _buildJourneyRow(p, shelf.length),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Identity header：居中头像 + 昵称 + 徽章 + 简介
  // ---------------------------------------------------------------------------

  Widget _buildIdentityHeader(AppPalette p, PlatformUser? user, bool login) {
    final group = (user?.group ?? '').trim();
    final vip = (user?.vipCard ?? 0) > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 14),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: p.sheet, width: 3),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.dark ? 0.4 : 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: CircleAvatar(
              radius: 38,
              backgroundColor: p.fill,
              backgroundImage: (user?.avatar ?? '').isNotEmpty
                  ? NetworkImage(user!.avatar)
                  : const AssetImage('images/fu.png'),
              onBackgroundImageError: (user?.avatar ?? '').isNotEmpty
                  ? (_, _) {}
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            login ? (user?.displayName ?? '书友') : '未登录',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              if (login)
                _chip(
                  p,
                  icon: CupertinoIcons.person_fill,
                  text: group.isEmpty ? '普通书友' : group,
                ),
              if (vip)
                _chip(
                  p,
                  icon: CupertinoIcons.star_fill,
                  text: '会员',
                  tint: p.gold,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            login ? '读书、收藏、写书评，留下你的阅读足迹' : '登录后展示你的阅读足迹',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: p.inkSecondary),
          ),
        ],
      ),
    );
  }

  Widget _chip(
    AppPalette p, {
    required IconData icon,
    required String text,
    Color? tint,
  }) {
    final color = tint ?? p.inkSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: p.sheet,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: p.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 9, color: color),
          const SizedBox(width: 3),
          Text(
            text,
            style: TextStyle(
              fontSize: 10,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Stats：金币 / 积分 / 已购 / 书架
  // ---------------------------------------------------------------------------

  Widget _buildStats(AppPalette p, PlatformUser? user, int shelfCount) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Row(
        children: [
          _stat(p, '${user?.jinbi ?? 0}', '金币'),
          _statDivider(p),
          _stat(p, '${user?.score ?? 0}', '积分'),
          _statDivider(p),
          _stat(p, '${user?.buyCount ?? 0}', '已购'),
          _statDivider(p),
          _stat(p, '$shelfCount', '书架'),
        ],
      ),
    );
  }

  Widget _statDivider(AppPalette p) =>
      Container(width: 0.5, height: 20, color: p.hairline);

  Widget _stat(AppPalette p, String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(fontSize: 11, color: p.inkSecondary),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Action pill：修改密码 / 登录注册
  // ---------------------------------------------------------------------------

  Widget _buildActionPill(AppPalette p, bool login) {
    return Pressable(
      scale: 0.98,
      haptic: false,
      onTap: () => Routes.navigateTo(
        context,
        login ? Routes.modifyPassword : Routes.login,
      ),
      child: Container(
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: login ? p.sheet : p.cta,
          borderRadius: BorderRadius.circular(21),
          border: login ? Border.all(color: p.hairline) : null,
        ),
        child: Text(
          login ? '修改密码' : '登录 / 注册',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: login ? p.ink : p.onCta,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Shelf feed：书架作品
  // ---------------------------------------------------------------------------

  Widget _buildShelfFeed(AppPalette p, List<Book> shelf) {
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '我的书架',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
              ),
              const Spacer(),
              Text(
                '${shelf.length} 本',
                style: TextStyle(fontSize: 11, color: p.inkTertiary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (shelf.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 32),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(
                    CupertinoIcons.book,
                    size: 30,
                    color: p.inkTertiary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '书架还空着，快去书城淘几本好书吧',
                    style: TextStyle(fontSize: 12, color: p.inkSecondary),
                  ),
                ],
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: shelf.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 12,
                mainAxisSpacing: 14,
                childAspectRatio: 0.58,
              ),
              itemBuilder: (context, index) =>
                  _ShelfTile(book: shelf[index], palette: p),
            ),
        ],
      ),
    );
  }

  Widget _buildJourneyRow(AppPalette p, int shelfCount) {
    return Container(
      color: p.sheet,
      child: Pressable(
        scale: 0.99,
        haptic: false,
        onTap: _backToShelf,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Icon(
                CupertinoIcons.time,
                size: 17,
                color: p.accent,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '我的阅读足迹',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      shelfCount > 0
                          ? '书架已收藏 $shelfCount 本好书，继续阅读吧'
                          : '从第一本书开始，记录你的阅读旅途',
                      style: TextStyle(
                        fontSize: 11,
                        color: p.inkTertiary,
                      ),
                    ),
                  ],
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
    );
  }
}

// ---------------------------------------------------------------------------
// Shelf tile
// ---------------------------------------------------------------------------

class _ShelfTile extends StatelessWidget {
  const _ShelfTile({required this.book, required this.palette});

  final Book book;
  final AppPalette palette;

  void _open(BuildContext context) {
    Routes.navigateTo(
      context,
      Routes.read,
      params: {'read': jsonEncode(book)},
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Pressable(
      scale: 0.95,
      haptic: false,
      onTap: () => _open(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: PicWidget(
                  book.coverUrl,
                  width: w,
                  height: w / 0.75,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                book.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: p.ink,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
