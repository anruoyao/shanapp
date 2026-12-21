import 'dart:convert';

import 'package:book/common/screen.dart';
import 'package:book/common/app_colors.dart';
import 'package:book/entity/book.dart';
import 'package:book/model/shelf_model.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:book/route/routes.dart';
import 'package:book/store/providers.dart';
import 'package:book/widgets/has_update_icon_img.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class BooksWidget extends ConsumerStatefulWidget {
  final String type;

  const BooksWidget(this.type, {super.key});

  @override
  ConsumerState<BooksWidget> createState() => _BooksWidgetState();
}

class _BooksWidgetState extends ConsumerState<BooksWidget> {
  late ShelfModel _shelfModel;
  bool get isShelf => widget.type == '';

  final double aspectRatioList = 0.69;
  final double aspectRatioCover = AppDimens.coverAspect;

  double get _coverWidth {
    final pad = AppDimens.pagePadding * 2;
    final gaps = AppDimens.shelfSpacing * (AppDimens.shelfColumns - 1);
    return (Screen.width - pad - gaps) / AppDimens.shelfColumns;
  }

  double get _coverHeight => _coverWidth / aspectRatioCover;

  bool get _dark => Theme.of(context).brightness == Brightness.dark;

  Color get _primary => _dark ? AppColors.textOnDark : AppColors.textPrimary;

  @override
  Widget build(BuildContext context) {
    _shelfModel = ref.watch(shelfModelProvider);
    if (_shelfModel.shelf.isEmpty) return _emptyShelf();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.pagePadding),
      child: _shelfModel.cover ? coverModel() : listModel(),
    );
  }

  Widget _emptyShelf() {
    final p = AppPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: p.fill, shape: BoxShape.circle),
              child: Icon(
                Icons.menu_book_outlined,
                size: 34,
                color: p.inkTertiary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '书架空空如也',
              style: TextStyle(
                color: p.ink,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '去书城或搜索添加喜欢的书吧',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.inkSecondary, fontSize: 13),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                Routes.navigateTo(
                  context,
                  Routes.search,
                  params: {'type': 'book', 'name': ''},
                );
              },
              style: FilledButton.styleFrom(
                foregroundColor: p.onCta,
                backgroundColor: p.cta,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
              child: const Text('去搜索'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Cover grid
  // ---------------------------------------------------------------------------

  Widget coverModel() {
    final w = _coverWidth;
    final h = _coverHeight;
    return GridView.builder(
      padding: const EdgeInsets.only(top: 14, bottom: 28),
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: AppDimens.shelfColumns,
        crossAxisSpacing: AppDimens.shelfSpacing,
        mainAxisSpacing: AppDimens.shelfRunSpacing,
        // cover + title + progress
        childAspectRatio: w / (h + 52),
      ),
      itemCount: _shelfModel.shelf.length,
      itemBuilder: (context, i) {
        final book = _shelfModel.shelf[i];
        return bookAction(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppDimens.coverRadius),
                  boxShadow: AppShadows.cover,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppDimens.coverRadius),
                  child: HasUpdateIconImg(w, h, widget.type, i),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _titleLabel(book),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: _primary,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _progressLabel(book),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          i,
        );
      },
    );
  }

  String _progressLabel(Book book) {
    final account = PlatformSession.account;
    if (account != null && book.sourceUrl == PlatformConfig.sourceUrl) {
      final saved = PlatformReaderProgressStore.cachedAccountProgress(
        book.id,
        account.id,
      );
      if (saved == null || saved.chapterId == 0) return '未开始阅读';
      final chapter = PlatformReaderProgressStore.cachedAccountChapter(
        book.id,
        account.id,
      ).trim();
      return chapter.isEmpty ? '继续阅读' : '读到 · $chapter';
    }
    if (!PlatformReaderProgressStore.hasCachedProgress(book.id, book: book)) {
      return '未开始阅读';
    }
    final chapter = book.readingChapter.trim();
    return chapter.isEmpty ? '继续阅读' : '读到 · $chapter';
  }

  String _authorLabel(Book book) {
    final a = book.author.trim();
    if (a.isEmpty || a == 'null') return '佚名';
    return a;
  }

  String _titleLabel(Book book) {
    final n = book.name.trim();
    if (n.isEmpty || n == 'null') return '未知书名';
    return n;
  }

  Widget bookAction(Widget child, int i) {
    final book = _shelfModel.shelf[i];
    return GestureDetector(
      key: ValueKey(book.id),
      behavior: HitTestBehavior.opaque,
      onTap: () async {
        if (isShelf) {
          await readBook(book);
        } else {
          _shelfModel.changePick(book.id);
        }
      },
      onLongPress: isShelf
          ? () => Routes.navigateTo(context, Routes.sortShelf)
          : null,
      child: child,
    );
  }

  // ---------------------------------------------------------------------------
  // List mode
  // ---------------------------------------------------------------------------

  Widget listModel() {
    final w = _coverWidth * 0.9;
    final h = w / aspectRatioList;
    return ListView.separated(
      padding: const EdgeInsets.only(top: 8, bottom: 28),
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      itemCount: _shelfModel.shelf.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        indent: w + 16,
        color: _dark ? AppColors.dividerDark : AppColors.divider,
      ),
      itemBuilder: (c, i) => bookAction(getBookItemView(i, w, h), i),
    );
  }

  Future<void> readBook(Book book) async {
    final reader = Routes.navigateTo(
      context,
      Routes.read,
      params: {'read': jsonEncode(book)},
    );
    await _shelfModel.sort(book.id);
    await reader;
  }

  Widget getBookItemView(int i, double coverW, double coverH) {
    final item = _shelfModel.shelf[i];
    return Dismissible(
      key: Key(item.id.toString()),
      direction: isShelf ? DismissDirection.endToStart : DismissDirection.none,
      confirmDismiss: (_) async {
        await _shelfModel.removeBook(item);
        return false;
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: AppColors.danger,
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      child: Container(
        height: coverH + 20,
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: <Widget>[
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppDimens.coverRadius),
                boxShadow: AppShadows.cover,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppDimens.coverRadius),
                child: HasUpdateIconImg(coverW, coverH, widget.type, i),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 12, right: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _titleLabel(item),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: _primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _authorLabel(item),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _progressLabel(item),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    if (item.updatedAt.isNotEmpty &&
                        item.updatedAt != 'null') ...[
                      const SizedBox(height: 4),
                      Text(
                        item.updatedAt,
                        style: const TextStyle(
                          color: AppColors.textTertiary,
                          fontSize: 11,
                        ),
                        maxLines: 1,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
