import 'dart:async';

import 'package:book/common/screen.dart';
import 'package:book/common/app_colors.dart';
import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/model/shelf_model.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/route/routes.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/person/login_page.dart';
import 'package:book/widgets/books_widget.dart';
import 'package:book/widgets/daily_reading_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 书架（微信读书风格）
class BookShelf extends ConsumerStatefulWidget {
  const BookShelf({super.key, this.active = true, this.api});

  final bool active;
  final PlatformApi? api;

  @override
  ConsumerState<BookShelf> createState() => _BookShelfState();
}

class _BookShelfState extends ConsumerState<BookShelf>
    with WidgetsBindingObserver {
  void _refreshAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(shelfModelProvider).refreshShelf());
    });
  }

  @override
  void didUpdateWidget(covariant BookShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _refreshAfterFrame();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(ref.read(shelfModelProvider).refreshShelf());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshAfterFrame();
    if (!SpUtil.containsKey(PrefsKeys.topSafeHeight)) {
      SpUtil.putDouble(PrefsKeys.topSafeHeight, Screen.topSafeHeight);
    }
    if (!SpUtil.containsKey(PrefsKeys.shimmerNums)) {
      SpUtil.putInt(
        PrefsKeys.shimmerNums,
        (Screen.height - Screen.topSafeHeight - Screen.bottomSafeHeight - 60) ~/
            25,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final shelfModel = ref.watch(shelfModelProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final p = AppPalette.of(context);
    final count = shelfModel.shelf.length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: p.canvas,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _ShelfHeader(
                count: count,
                coverMode: shelfModel.cover,
                palette: p,
                onToggleMode: shelfModel.toggleModel,
                onManage: () => Routes.navigateTo(context, Routes.sortShelf),
              ),
              if (shelfModel.shelfLoaded)
                DailyReadingStrip(shelf: shelfModel.shelf, api: widget.api),
              _ShelfSearchBar(
                palette: p,
                onTap: () {
                  Routes.navigateTo(
                    context,
                    Routes.search,
                    params: {'type': 'book', 'name': ''},
                  );
                },
              ),
              _ShelfSyncStatus(
                model: shelfModel,
                palette: p,
                onSignIn: () => Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => const Login(returnToCaller: true),
                  ),
                ),
              ),
              const Expanded(child: BooksWidget('')),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShelfSyncStatus extends StatelessWidget {
  const _ShelfSyncStatus({
    required this.model,
    required this.palette,
    required this.onSignIn,
  });

  final ShelfModel model;
  final AppPalette palette;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final signedIn = PlatformSession.account != null;
    final issue = model.syncIssue;
    final String status;
    final String action;
    final VoidCallback? onAction;
    if (model.needsSignIn || !signedIn) {
      status = model.needsSignIn ? '登录已过期' : '本机书架';
      action = model.needsSignIn ? '重新登录' : '登录并同步';
      onAction = onSignIn;
    } else if (model.syncing) {
      status = '正在同步云书架…';
      action = '同步';
      onAction = null;
    } else {
      status = issue ?? (model.synced ? '云书架已同步' : '账号云书架');
      action = issue == null ? '同步' : '重试';
      onAction = () => unawaited(model.refreshShelf());
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Icon(
            signedIn ? Icons.cloud_outlined : Icons.phone_android_outlined,
            size: 17,
            color: palette.inkSecondary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                status,
                style: TextStyle(fontSize: 12, color: palette.inkSecondary),
              ),
            ),
          ),
          TextButton(onPressed: onAction, child: Text(action)),
        ],
      ),
    );
  }
}

/// 顶栏：标题、数量和书架管理。
class _ShelfHeader extends StatelessWidget {
  final int count;
  final bool coverMode;
  final AppPalette palette;
  final VoidCallback onToggleMode;
  final VoidCallback onManage;

  const _ShelfHeader({
    required this.count,
    required this.coverMode,
    required this.palette,
    required this.onToggleMode,
    required this.onManage,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 0),
      child: Row(
        children: [
          Text(
            '书架',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: p.ink,
              height: 1.2,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            count == 0 ? '暂无藏书' : '共 $count 本',
            style: TextStyle(fontSize: 11.5, color: p.inkTertiary),
          ),
          const Spacer(),
          _HeaderIcon(
            icon: coverMode
                ? Icons.view_list_outlined
                : Icons.grid_view_outlined,
            tooltip: coverMode ? '列表模式' : '封面模式',
            color: p.inkSecondary,
            onTap: onToggleMode,
          ),
          _HeaderIcon(
            icon: Icons.checklist_rtl,
            tooltip: '书架整理',
            color: p.inkSecondary,
            onTap: onManage,
          ),
        ],
      ),
    );
  }
}

class _ShelfSearchBar extends StatelessWidget {
  const _ShelfSearchBar({required this.palette, required this.onTap});

  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: Material(
        color: p.fill,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: SizedBox(
            height: 34,
            child: Row(
              children: [
                const SizedBox(width: 12),
                Icon(Icons.search, size: 17, color: p.inkTertiary),
                const SizedBox(width: 6),
                Text(
                  '搜索书架或全网书籍',
                  style: TextStyle(fontSize: 13, color: p.inkTertiary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _HeaderIcon({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 21, color: color),
    );
  }
}
