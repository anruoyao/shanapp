import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

const _account = (id: 8, token: 'author-token');
const _book = {
  'id': 42,
  'title': '测试作品',
  'description': '简介',
  'scode': 3,
  'status': 2,
  'subtitle': 1,
  'ico': '/cover.png',
  'editor_name': '责编',
  'chapter_count': 1,
  'word_count': 120,
};
const _chapter = {
  'id': 7,
  'book_id': 42,
  'title': '第一章',
  'status': 3,
  'words': 120,
  'content': '正文\n第二段',
  'author_say': '作者的话',
  'scheduled_at': '2027-01-01 10:00:00',
};

void main() {
  test('new chapter submission carries the cloud draft revision', () {
    final payload = const PlatformAuthorChapterEdit(
      bookId: 42,
      title: '新章节',
      content: '正文',
      draftCreateKey: '0123456789abcdef0123456789abcdef',
      draftRevision: 7,
    ).toJson();
    expect(payload['draft_create_key'], '0123456789abcdef0123456789abcdef');
    expect(payload['draft_revision'], 7);
  });

  test(
    'author API sends captured bearer and agreed management payloads',
    () async {
      final requests = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (opts, handler) {
              requests.add(opts);
              final route = opts.queryParameters['r'];
              final Object data = switch (route) {
                'author/overview' => {
                  'books': [_book],
                  'categories': [
                    {'id': 3, 'name': '玄幻', 'parent_id': 0},
                  ],
                  'stats': {
                    'book_count': 1,
                    'chapter_count': 1,
                    'word_count': 120,
                  },
                },
                'author/book' when opts.method == 'GET' => {
                  ..._book,
                  'chapters': [_chapter],
                },
                'author/book' => _book,
                'author/chapter' => _chapter,
                'author/chapter/delete' => {'deleted': 1, 'book_id': 42},
                _ => throw StateError('Unexpected route $route'),
              };
              handler.resolve(
                Response(requestOptions: opts, data: {'code': 0, 'data': data}),
              );
            },
          ),
        );
      final api = PlatformApi(dio: dio);
      final overview = await api.authorOverview(_account);
      expect(overview.wordCount, 120);
      expect(overview.books.single.completed, isTrue);
      expect(overview.books.single.editorName, '责编');
      expect(overview.books.single.cover, 'https://shbook.top/cover.png');
      expect(overview.books.single.statusLabel, '待审核');

      final detail = await api.authorWork(_account, 42);
      expect(detail.chapters.single.statusLabel, '定时发布');
      await api.saveAuthorBook(
        _account,
        const PlatformAuthorBookEdit(
          bookId: 42,
          title: '测试作品',
          categoryId: 3,
          description: '简介',
          completed: true,
        ),
      );
      final chapter = await api.authorChapter(_account, 42, 7);
      expect(chapter.content, '正文\n第二段');
      expect(chapter.authorNote, '作者的话');
      await api.saveAuthorChapter(
        _account,
        const PlatformAuthorChapterEdit(
          bookId: 42,
          chapterId: 7,
          title: '第一章',
          content: '正文\n第二段',
          authorNote: '作者的话',
          scheduledAt: '2027-01-01 10:00:00',
        ),
      );
      await api.deleteAuthorChapters(_account, 42, {7});

      expect(
        requests.map((r) => r.headers['Authorization']),
        everyElement('Bearer author-token'),
      );
      expect(requests.map((r) => r.method), [
        'GET',
        'GET',
        'POST',
        'GET',
        'POST',
        'POST',
      ]);
      expect(requests[1].queryParameters, {'r': 'author/book', 'book_id': 42});
      expect(requests[2].data, {
        'book_id': 42,
        'title': '测试作品',
        'scode': 3,
        'description': '简介',
        'subtitle': 1,
        'tags': '',
      });
      expect(requests[3].queryParameters, {
        'r': 'author/chapter',
        'book_id': 42,
        'chapter_id': 7,
      });
      expect(requests[4].data, {
        'book_id': 42,
        'chapter_id': 7,
        'title': '第一章',
        'content': '正文\n第二段',
        'author_say': '作者的话',
        'scheduled_at': '2027-01-01 10:00:00',
      });
      expect(requests[5].data, {
        'book_id': 42,
        'chapter_ids': [7],
      });
    },
  );

  test(
    'author work opts into pages or metadata without requiring rollout',
    () async {
      final requests = <Map<String, dynamic>>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (opts, handler) {
              requests.add(opts.queryParameters);
              final data = switch (requests.length) {
                1 => {
                  ..._book,
                  'chapters': [_chapter],
                  'chapter_next_before': 7,
                },
                2 => {..._book, 'chapters': [], 'chapter_next_before': 0},
                _ => {
                  ..._book,
                  'chapters': [_chapter],
                }, // Old server.
              };
              handler.resolve(
                Response(requestOptions: opts, data: {'code': 0, 'data': data}),
              );
            },
          ),
        );
      final api = PlatformApi(dio: dio);

      final first = await api.authorWork(_account, 42, chapterLimit: 50);
      expect(first.chapters.single.id, 7);
      expect(first.chapterNextBefore, 7);

      final end = await api.authorWork(
        _account,
        42,
        chapterLimit: 50,
        chapterBefore: first.chapterNextBefore,
      );
      expect(end.chapters, isEmpty);
      expect(end.chapterNextBefore, isNull);

      final legacy = await api.authorWork(_account, 42, chapterLimit: 50);
      expect(legacy.chapters.single.id, 7);
      expect(legacy.chapterNextBefore, isNull);

      final metadata = await api.authorWork(
        _account,
        42,
        includeChapters: false,
      );
      expect(metadata.book.editorName, '责编');
      expect(metadata.chapters, isEmpty);
      expect(metadata.chapterNextBefore, isNull);
      expect(requests, [
        {'r': 'author/book', 'book_id': 42, 'chapter_limit': 50},
        {
          'r': 'author/book',
          'book_id': 42,
          'chapter_limit': 50,
          'chapter_before': 7,
        },
        {'r': 'author/book', 'book_id': 42, 'chapter_limit': 50},
        {'r': 'author/book', 'book_id': 42, 'include_chapters': 0},
      ]);
    },
  );

  test('reject wrong work identities and missing editable content', () async {
    final api = PlatformApi(
      dio: Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (opts, handler) {
              handler.resolve(
                Response(
                  requestOptions: opts,
                  data: {
                    'code': 0,
                    'data': switch (opts.queryParameters['r']) {
                      'author/book' => {..._book, 'id': 43, 'chapters': []},
                      'author/chapter' => {'id': 7, 'book_id': 42, 'status': 1},
                      _ => {'deleted': 0, 'book_id': 42},
                    },
                  },
                ),
              );
            },
          ),
        ),
    );
    await expectLater(
      api.authorWork(_account, 42),
      throwsA(isA<PlatformApiException>()),
    );
    await expectLater(
      api.authorChapter(_account, 42, 7),
      throwsA(isA<PlatformApiException>()),
    );
    await expectLater(
      api.deleteAuthorChapters(_account, 42, {7}),
      throwsA(isA<PlatformApiException>()),
    );
  });
}
