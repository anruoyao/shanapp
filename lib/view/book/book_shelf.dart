import 'package:book/common/screen.dart';
import 'package:book/common/app_colors.dart';
import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/route/routes.dart';
import 'package:book/store/providers.dart';
import 'package:book/widgets/books_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 书架（微信读书风格）
class BookShelf extends ConsumerStatefulWidget {
  const BookShelf({super.key});

  @override
  ConsumerState<BookShelf> createState() => _BookShelfState();
}

class _BookShelfState extends ConsumerState<BookShelf> {
  @override
  void initState() {
    super.initState();
    if (!SpUtil.containsKey(PrefsKeys.topSafeHeight)) {
      SpUtil.putDouble(PrefsKeys.topSafeHeight, Screen.topSafeHeight);
    }
    if (!SpUtil.containsKey(PrefsKeys.shimmerNums)) {
      SpUtil.putInt(
        PrefsKeys.shimmerNums,
        (Screen.height -
                Screen.topSafeHeight -
                Screen.bottomSafeHeight -
                60) ~/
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
                onSearch: () {
                  Routes.navigateTo(context, Routes.search, params: {
                    'type': 'book',
                    'name': '',
                  });
                },
                onToggleMode: shelfModel.toggleModel,
                onManage: () =>
                    Routes.navigateTo(context, Routes.sortShelf),
              ),
              Expanded(child: BooksWidget('')),
            ],
          ),
        ),
      ),
    );
  }
}

/// 顶栏：标题 + 数量 + 视图 / 整理 + 搜索条。
class _ShelfHeader extends StatelessWidget {
  final int count;
  final bool coverMode;
  final AppPalette palette;
  final VoidCallback onSearch;
  final VoidCallback onToggleMode;
  final VoidCallback onManage;

  const _ShelfHeader({
    required this.count,
    required this.coverMode,
    required this.palette,
    required this.onSearch,
    required this.onToggleMode,
    required this.onManage,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.sheet,
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                style: TextStyle(
                  fontSize: 11.5,
                  color: p.inkTertiary,
                ),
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
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: p.fill,
              borderRadius: BorderRadius.circular(17),
              child: InkWell(
                onTap: onSearch,
                borderRadius: BorderRadius.circular(17),
                child: SizedBox(
                  height: 34,
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      Icon(
                        Icons.search,
                        size: 17,
                        color: p.inkTertiary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '搜索书架或全网书籍',
                        style: TextStyle(
                          fontSize: 13,
                          color: p.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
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
