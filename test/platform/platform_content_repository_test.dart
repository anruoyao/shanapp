import 'dart:async';

import 'package:book/common/local_store.dart';
import 'package:book/data/db/reader_database.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/data/repositories/chapter_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_content_repository.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    sqfliteFfiInit();
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });
  setUp(PlatformSession.clear);

  test('purchased content is never written to shared cache', () async {
    final fixture = await _Fixture.create();
    final chapter = (await fixture.repository.loadCatalog(fixture.book))[1];
    await _login('owner', 1);
    expect(await fixture.repository.loadChapter(fixture.book, chapter), '付费正文');
    expect(await fixture.chapters.getBody(chapter.id), isEmpty);

    await PlatformSession.clear();
    await expectLater(
      fixture.repository.loadChapter(fixture.book, chapter),
      throwsA(isA<PlatformChapterLockedException>()),
    );
    await _login('other', 2);
    await expectLater(
      fixture.repository.loadChapter(fixture.book, chapter),
      throwsA(isA<PlatformChapterLockedException>()),
    );
    expect(await fixture.chapters.getBody(chapter.id), isEmpty);
    expect(fixture.chapterAuth, ['', 'Bearer owner', '', '', 'Bearer other']);
  });

  test(
    'guest-verified free body remains readable offline across accounts',
    () async {
      final fixture = await _Fixture.create();
      final free = (await fixture.repository.loadCatalog(fixture.book)).first;
      await _login('owner', 1);
      expect(await fixture.repository.loadChapter(fixture.book, free), '免费正文');
      expect(await fixture.chapters.getBody(free.id), '免费正文');
      fixture.offline = true;
      await _login('other', 2);
      expect(await fixture.repository.loadChapter(fixture.book, free), '免费正文');
      await PlatformSession.clear();
      expect(await fixture.repository.loadChapter(fixture.book, free), '免费正文');
      expect(fixture.chapterAuth, ['']);
    },
  );

  test('an old-account in-flight response is not returned or cached', () async {
    final fixture = await _Fixture.create();
    final chapter = (await fixture.repository.loadCatalog(fixture.book))[1];
    await _login('owner', 1);
    fixture.gatedAuth = 'Bearer owner';
    final load = fixture.repository.loadChapter(fixture.book, chapter);
    final checked = expectLater(
      load,
      throwsA(isA<PlatformApiException>().having((e) => e.code, 'code', 409)),
    );
    await fixture.requestStarted.future;
    await _login('other', 2);
    await _login('owner', 1); // Even A → B → A must reject old results.
    fixture.requestGate.complete();
    await checked;
    expect(await fixture.chapters.getBody(chapter.id), isEmpty);
  });

  test(
    'a late guest response cannot seed cache after account change',
    () async {
      final fixture = await _Fixture.create();
      final free = (await fixture.repository.loadCatalog(fixture.book)).first;
      fixture.gatedAuth = '';
      final checked = expectLater(
        fixture.repository.loadChapter(fixture.book, free),
        throwsA(isA<PlatformApiException>().having((e) => e.code, 'code', 409)),
      );
      await fixture.requestStarted.future;
      await _login('owner', 1);
      fixture.requestGate.complete();
      await checked;
      expect(await fixture.chapters.getBody(free.id), isEmpty);
    },
  );

  test('catalog refresh revokes the cache of a newly paid chapter', () async {
    final fixture = await _Fixture.create();
    final free = (await fixture.repository.loadCatalog(fixture.book)).first;
    await fixture.repository.loadChapter(fixture.book, free);
    expect(await fixture.chapters.getBody(free.id), '免费正文');
    fixture.freeIsPaid = true;
    final newCatalog = await fixture.repository.loadCatalog(fixture.book);
    expect(newCatalog.first.hasBody, isFalse);
    await expectLater(
      fixture.repository.loadChapter(fixture.book, newCatalog.first),
      throwsA(isA<PlatformChapterLockedException>()),
    );
  });

  test('a response without explicit lock status is never cached', () async {
    final fixture = await _Fixture.create();
    final free = (await fixture.repository.loadCatalog(fixture.book)).first;
    fixture.omitLock = true;
    await expectLater(
      fixture.repository.loadChapter(fixture.book, free),
      throwsA(isA<PlatformApiException>()),
    );
    expect(await fixture.chapters.getBody(free.id), isEmpty);
  });
}

Future<void> _login(String token, int account) => PlatformSession.save(
  token: token,
  user: PlatformUser(ucode: account),
);

class _Fixture {
  _Fixture(Database database)
    : chapters = ChapterRepository(database: Future.value(database)),
      books = BookRepository(database: Future.value(database));

  static Future<_Fixture> create() async {
    final db = await ReaderDatabase.openAt(
      inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    addTearDown(db.close);
    return _Fixture(db);
  }

  final ChapterRepository chapters;
  final BookRepository books;
  final Book book = PlatformBook(id: 42, title: '作品').toBook();
  final List<String> chapterAuth = [];
  bool offline = false;
  bool freeIsPaid = false;
  bool omitLock = false;
  String? gatedAuth;
  final requestStarted = Completer<void>();
  final requestGate = Completer<void>();

  late final repository = PlatformContentRepository(
    api: PlatformApi(
      dio:
          Dio(
              BaseOptions(
                headers: {
                  'authorization': 'Bearer should-not-leak',
                  'x-token': 'should-not-leak',
                  'cookie': 'should-not-leak',
                },
                queryParameters: {'token': 'should-not-leak'},
              ),
            )
            ..interceptors.add(
              InterceptorsWrapper(
                onRequest: (request, handler) async {
                  final route = request.queryParameters['r'];
                  Object data;
                  if (route == 'catalog') {
                    data = {
                      'book_id': 42,
                      'list': [
                        {'id': 8, 'title': '免费章', 'is_free': !freeIsPaid},
                        {'id': 9, 'title': '付费章', 'is_free': false},
                      ],
                    };
                  } else {
                    expect(route, 'chapter');
                    expect(
                      offline,
                      isFalse,
                      reason: 'offline cache must not fetch',
                    );
                    expect(request.headers['X-Token'], isNull);
                    expect(request.headers['Cookie'], isNull);
                    expect(request.queryParameters['token'], isEmpty);
                    final auth =
                        request.headers['Authorization'] as String? ?? '';
                    chapterAuth.add(auth);
                    final chapter = request.queryParameters['id'];
                    final free = chapter == 8 && !freeIsPaid;
                    final owner = auth == 'Bearer owner';
                    if (auth == gatedAuth) {
                      requestStarted.complete();
                      await requestGate.future;
                    }
                    data = {
                      'book_id': 42,
                      'chapter_id': chapter,
                      if (!omitLock) 'locked': !free && !owner,
                      'reason': auth.isEmpty ? 'login' : 'pay',
                      'content': free
                          ? '免费正文'
                          : owner
                          ? '付费正文'
                          : '',
                    };
                  }
                  handler.resolve(
                    Response(
                      requestOptions: request,
                      data: {'code': 0, 'data': data},
                    ),
                  );
                },
              ),
            ),
    ),
    books: books,
    chapters: chapters,
  );
}
