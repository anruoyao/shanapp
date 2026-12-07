import 'dart:async';

import 'package:book/common/app_colors.dart';
import 'package:book/event/event.dart';
import 'package:book/service/app_update_service.dart';
import 'package:book/view/book/book_shelf.dart';
import 'package:book/view/book/home_page.dart';
import 'package:book/view/person/me_page.dart';
import 'package:book/widgets/pressable.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// App root shell: 精选 / 书架 / 发现（暂未开放） / 个人中心.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const int _forumIndex = 2;

  int _index = 0;
  StreamSubscription<NavEvent>? _navSub;

  void _showForumComingSoon() {
    BotToast.showText(text: '发现频道暂未开放，敬请期待');
  }

  void _switchTo(int index) {
    if (index == _forumIndex) {
      _showForumComingSoon();
      return;
    }
    if (mounted && index != _index) {
      setState(() => _index = index);
    }
  }

  @override
  void initState() {
    super.initState();
    _navSub = eventBus.on<NavEvent>().listen((e) {
      _switchTo(e.idx.clamp(0, 3));
    });
    // 启动后静默检查后台发布的 App 版本，有更新时弹窗提示。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (!mounted) return;
        AppUpdateService.instance.checkUpdate(
          context,
          showToastIfLatest: false,
          background: true,
        );
      });
    });
  }

  @override
  void dispose() {
    _navSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomePage(active: _index == 0),
          BookShelf(active: _index == 1),
          // 发现页保留给后续广场论坛，本次不渲染。
          const SizedBox.shrink(),
          Me(embedded: true),
        ],
      ),
      bottomNavigationBar: _TabBar(index: _index, onTap: _switchTo),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final items = const [
      // WAP 底部导航：精选 / 书架 / 发现 / 个人中心。
      _TabItem(CupertinoIcons.house, '精选'),
      _TabItem(CupertinoIcons.book, '书架'),
      _TabItem(CupertinoIcons.square_grid_2x2, '发现'),
      _TabItem(CupertinoIcons.person, '个人中心'),
    ];
    final active = p.dark ? const Color(0xFFAEB6C8) : const Color(0xFF555D78);
    final inactive = p.dark ? const Color(0xFF6B7280) : const Color(0xFFBEBFC4);
    return Container(
      decoration: BoxDecoration(
        color: p.sheet,
        border: Border(top: BorderSide(color: p.hairline, width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 55,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: Pressable(
                    onTap: () => onTap(i),
                    scale: 0.92,
                    haptic: false,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          items[i].icon,
                          size: 21,
                          color: i == index ? active : inactive,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          items[i].label,
                          style: TextStyle(
                            fontSize: 10,
                            height: 1.1,
                            fontWeight: i == index
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: i == index ? active : inactive,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabItem {
  const _TabItem(this.icon, this.label);

  final IconData icon;
  final String label;
}
