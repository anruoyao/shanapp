import 'package:book/common/pic_widget.dart';
import 'package:book/entity/book.dart';
import 'package:book/platform/platform_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart' show ReaderTheme;
import 'package:readmore/readmore.dart';

class ReaderTitlePage extends StatelessWidget {
  const ReaderTitlePage({
    super.key,
    required this.book,
    required this.theme,
    required this.chapterCount,
    required this.onCatalog,
    this.detail,
  });

  final Book book;
  final ReaderTheme theme;
  final int chapterCount;
  final VoidCallback onCatalog;
  final PlatformBookDetail? detail;

  @override
  Widget build(BuildContext context) {
    final remote = detail?.book;
    final title = _text(remote?.title, book.name, '未知书名');
    final author = _text(remote?.author, book.author, '佚名');
    final status = switch (_text(remote?.state, book.status)) {
      '完结' => '已完结',
      '连载' => '连载中',
      final value => value,
    };
    final description = _text(remote?.description, book.description, '暂无作品简介。');
    final tags = {
      _text(remote?.category, book.category),
      for (final tag in detail?.tags ?? const <String>[]) tag.trim(),
    }..remove('');
    final linkStyle = TextStyle(
      color: theme.textColor,
      fontWeight: FontWeight.w600,
    );

    return ColoredBox(
      color: theme.paperColor,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final coverWidth = (constraints.maxWidth * 0.39).clamp(
                    0.0,
                    156.0,
                  );
                  return SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(4, 28, 4, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Stack(
                            children: [
                              PicWidget(
                                _text(remote?.cover, book.coverUrl),
                                width: coverWidth,
                                height: coverWidth / 0.75,
                                radius: 8,
                              ),
                              if (status.isNotEmpty)
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                      color: Color(0xDD272727),
                                      borderRadius: BorderRadius.only(
                                        topLeft: Radius.circular(8),
                                        bottomRight: Radius.circular(8),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      child: Text(
                                        status,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: theme.textColor,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          author,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: theme.subTextColor,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 14),
                        _BookStats(
                          theme: theme,
                          words: remote?.words ?? 0,
                          chapterCount: chapterCount,
                          onCatalog: onCatalog,
                        ),
                        Divider(height: 24, color: theme.dividerColor),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '简介',
                              style: TextStyle(
                                color: theme.textColor,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            for (final tag in tags)
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: theme.dividerColor,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    tag,
                                    style: TextStyle(
                                      color: theme.textColor,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ReadMoreText(
                          description,
                          trimMode: TrimMode.Line,
                          trimLines: 3,
                          trimCollapsedText: ' 展开',
                          trimExpandedText: ' 收起',
                          style: TextStyle(
                            color: theme.textColor,
                            fontSize: 15,
                            height: 1.65,
                          ),
                          moreStyle: linkStyle,
                          lessStyle: linkStyle,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _text(String? preferred, String fallback, [String empty = '']) {
    final value = preferred?.trim();
    if (value != null && value.isNotEmpty) return value;
    final backup = fallback.trim();
    return backup.isEmpty ? empty : backup;
  }
}

class _BookStats extends StatelessWidget {
  const _BookStats({
    required this.theme,
    required this.words,
    required this.chapterCount,
    required this.onCatalog,
  });

  final ReaderTheme theme;
  final int words;
  final int chapterCount;
  final VoidCallback onCatalog;

  @override
  Widget build(BuildContext context) {
    final label = TextStyle(
      color: theme.textColor,
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );
    return Row(
      children: [
        if (words > 0) ...[
          Expanded(
            child: Text(
              words >= 10000
                  ? '${(words / 10000).toStringAsFixed(1)} 万字'
                  : '$words 字',
              textAlign: TextAlign.center,
              style: label,
            ),
          ),
          SizedBox(
            height: 28,
            child: VerticalDivider(width: 1, color: theme.borderColor),
          ),
        ],
        Expanded(
          child: Center(
            child: TextButton.icon(
              onPressed: onCatalog,
              label: Text('共 $chapterCount 章', textAlign: TextAlign.center),
              icon: const Icon(Icons.chevron_right, size: 18),
              iconAlignment: IconAlignment.end,
              style: TextButton.styleFrom(
                foregroundColor: theme.textColor,
                textStyle: label,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
