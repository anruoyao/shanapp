import 'dart:async';

import 'package:book/common/local_store.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/chapter_toc_entry.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/reader/novel_content_repository.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });
  setUp(() async {
    for (final key in SpUtil.getKeys().toList()) {
      await SpUtil.remove(key);
    }
  });

  Future<PlatformBookSource> source() async {
    final value = PlatformBookSource(
      book: Book(id: 'book', name: '示例'),
      repository: _Content(),
    );
    await value.loadManifest();
    return value;
  }

  test(
    'restores shelf chapter without interpreting old pages as characters',
    () async {
      final content = await source();
      final books = _Books(Book(id: 'book', chapterIndex: 1, pageIndex: 18));
      final store = PlatformReaderProgressStore(source: content, books: books);
      final result = await store.load('book');
      expect(result?.chapterIndex, 1);
      expect(result?.charOffset, 0);
    },
  );

  test('restores a stable chapter id after catalog order changes', () async {
    await SpUtil.putObject(PlatformReaderProgressStore.keyFor('book'), {
      'chapterId': 'second',
      'chapterIndex': 0,
      'charOffset': 321,
    });
    final store = PlatformReaderProgressStore(
      source: await source(),
      books: _Books(Book(id: 'book')),
    );
    final result = await store.load('book');
    expect(result?.chapterIndex, 1);
    expect(result?.charOffset, 321);
  });

  test('ignores early writes before manifest/progress hydration', () async {
    final books = _Books(Book(id: 'book', chapterIndex: 1));
    final store = PlatformReaderProgressStore(
      source: await source(),
      books: books,
    );
    await store.save('book', const ReadingPosition(chapterIndex: 0));
    await store.flush();
    expect(books.saved, isEmpty);
    expect(SpUtil.haveKey(PlatformReaderProgressStore.keyFor('book')), isFalse);
  });

  test('new books have no saved reading position', () async {
    final store = PlatformReaderProgressStore(
      source: await source(),
      books: _Books(Book(id: 'book')),
    );
    expect(await store.load('book'), isNull);
  });

  test('title-page progress does not mark the first chapter as read', () async {
    final books = _Books(Book(id: 'book'));
    final store = PlatformReaderProgressStore(
      source: await source(),
      books: books,
    );
    await store.load('book');
    await store.save(
      'book',
      const ReadingPosition(chapterIndex: 0, isTitlePage: true),
    );
    await store.flush();
    expect(SpUtil.haveKey(PlatformReaderProgressStore.keyFor('book')), isFalse);
    expect(books.saved, isEmpty);
    expect(books.ensureCount, 0);
    expect(await store.load('book'), isNull);

    await store.save('book', const ReadingPosition(chapterIndex: 1));
    await store.save(
      'book',
      const ReadingPosition(chapterIndex: 0, isTitlePage: true),
    );
    await store.flush();
    expect(SpUtil.getObject(PlatformReaderProgressStore.keyFor('book')), {
      'isTitlePage': true,
      'canonical': true,
    });
    expect(books.saved, [1]);
    expect(books.ensureCount, 1);
    expect((await store.load('book'))?.isTitlePage, isTrue);
    expect(
      PlatformReaderProgressStore.hasCachedProgress('book', book: books.book),
      isFalse,
    );
    expect(
      await PlatformReaderProgressStore.hasProgress('book', books: books),
      isFalse,
    );
  });

  test(
    'serializes writes and persists the most recent exact position',
    () async {
      final books = _Books(Book(id: 'book'));
      final store = PlatformReaderProgressStore(
        source: await source(),
        books: books,
      );
      await store.load('book');
      final first = store.save(
        'book',
        const ReadingPosition(chapterIndex: 0, charOffset: 45),
      );
      final last = store.save(
        'book',
        const ReadingPosition(chapterIndex: 1, charOffset: 600),
      );
      await Future.wait([first, last]);
      await store.flush();
      expect(books.saved, [0, 1]);
      final saved = SpUtil.getObject(
        PlatformReaderProgressStore.keyFor('book'),
      )!;
      expect(saved['chapterId'], 'second');
      expect(saved['charOffset'], 600);
      expect(books.book.readingChapter, '第二章');
    },
  );

  test(
    'disabled store cannot recreate a discarded book on reader disposal',
    () async {
      final books = _Books(Book(id: 'book'));
      final store = PlatformReaderProgressStore(
        source: await source(),
        books: books,
      );
      await store.load('book');
      store.enabled = false;
      await store.save(
        'book',
        const ReadingPosition(chapterIndex: 1, charOffset: 50),
      );
      expect(books.saved, isEmpty);
      expect(books.ensureCount, 0);
    },
  );

  test(
    'a loading or failed chapter cannot overwrite an exact saved anchor',
    () async {
      final key = PlatformReaderProgressStore.keyFor('book');
      await SpUtil.putObject(key, {
        'chapterId': 'second',
        'chapterIndex': 1,
        'charOffset': 600,
      });
      final books = _Books(Book(id: 'book'));
      var ready = false;
      final store = PlatformReaderProgressStore(
        source: await source(),
        books: books,
        canSave: () => ready,
      );
      await store.load('book');
      await store.save('book', const ReadingPosition(chapterIndex: 1));
      expect(SpUtil.getObject(key)!['charOffset'], 600);
      expect(books.saved, isEmpty);
      ready = true;
      await store.save(
        'book',
        const ReadingPosition(chapterIndex: 1, charOffset: 700),
      );
      expect(SpUtil.getObject(key)!['charOffset'], 700);
    },
  );

  test('invalid saved JSON falls back to the persisted chapter', () async {
    await SpUtil.putString(
      PlatformReaderProgressStore.keyFor('book'),
      '{broken',
    );
    final store = PlatformReaderProgressStore(
      source: await source(),
      books: _Books(Book(id: 'book', chapterIndex: 1)),
    );
    expect((await store.load('book'))?.chapterIndex, 1);
  });

  group('account progress', () {
    late String bookId;
    late Book shelfBook;
    late _Books books;
    late PlatformBookSource content;
    late String guestKey;
    late String accountKey;
    late String pendingKey;
    late String titleKey;
    late String tombstoneKey;
    late String otherAccountKey;
    const owner = 7;
    const otherOwner = 8;
    const reader = PlatformReaderProgressStore.new;
    const titlePosition = ReadingPosition(chapterIndex: 0, isTitlePage: true);
    const guestAnchor = {
      'chapterId': 'shbook:42:c31',
      'chapterIndex': 0,
      'charOffset': 600,
      'canonical': true,
    };

    setUp(() async {
      bookId = PlatformConfig.bookKey(42);
      shelfBook = Book(id: bookId, chapterIndex: 1, readingChapter: '旧书架章节');
      books = _Books(shelfBook);
      content = PlatformBookSource(
        book: Book(
          id: bookId,
          bookUrl: '42',
          sourceUrl: PlatformConfig.sourceUrl,
          name: '平台书籍',
        ),
        repository: _Content(),
      );
      await content.loadManifest();
      guestKey = PlatformReaderProgressStore.keyFor(bookId);
      accountKey = PlatformReaderProgressStore.accountKeyFor(bookId, owner);
      pendingKey = PlatformReaderProgressStore.pendingKeyFor(bookId, owner);
      titleKey = PlatformReaderProgressStore.cachedTitleKeyFor(bookId, owner);
      tombstoneKey = PlatformReaderProgressStore.tombstoneKeyFor(bookId, owner);
      otherAccountKey = PlatformReaderProgressStore.accountKeyFor(
        bookId,
        otherOwner,
      );
      await _signIn(owner);
    });

    test(
      'loads a remote chapter by ID and saves only for its account',
      () async {
        final remote = _progress(chapterId: 31, offset: 17, updatedAt: 100);
        final other = _progress(chapterId: 32, offset: 850, updatedAt: 500);
        await SpUtil.putObject(guestKey, guestAnchor);
        await SpUtil.putObject(otherAccountKey, other);
        final fake = _ProgressApi(
          (request) => {
            'progress': request.method == 'GET'
                ? remote
                : _postedProgress(request),
          },
        );
        final store = reader(source: content, books: books, api: fake.api);

        final position = await store.load(bookId);
        expect(position?.chapterIndex, 1);
        expect(position?.charOffset, 17);
        expect(position?.isLegacyOffset, isFalse);
        expect(SpUtil.getObject(accountKey), remote);
        expect(SpUtil.getString(titleKey), '第二章');

        await store.save(
          bookId,
          const ReadingPosition(chapterIndex: 0, charOffset: 95),
        );
        await store.flush();
        await _waitFor(() => !SpUtil.haveKey(pendingKey));
        expect(fake.requests.map((request) => request.method), ['GET', 'POST']);
        expect(fake.requests.first.queryParameters['owner'], owner);
        expect(
          fake.requests.every(
            (r) => r.headers['Authorization'] == 'Bearer token-$owner',
          ),
          isTrue,
        );
        final posted = _postedProgress(fake.requests.last);
        expect(posted, {
          'book_id': 42,
          'chapter_id': 32,
          'offset': 95,
          'updated_at': isA<int>(),
        });
        expect((fake.requests.last.data as Map)['owner'], owner);
        expect(SpUtil.getObject(accountKey), posted);
        expect(SpUtil.getString(titleKey), '第一章');
        expect(SpUtil.haveKey(pendingKey), isFalse);
        expect(SpUtil.getObject(otherAccountKey), other);
        expect(SpUtil.getObject(guestKey), guestAnchor);
        expect(books.saved, isEmpty);
        expect(books.ensureCount, 0);
      },
    );

    test('an empty account ignores guest and other account progress', () async {
      final other = _progress(chapterId: 32, offset: 850, updatedAt: 500);
      await SpUtil.putObject(guestKey, guestAnchor);
      await SpUtil.putObject(otherAccountKey, other);
      final fake = _ProgressApi((_) => {'progress': null});
      final store = reader(source: content, books: books, api: fake.api);

      expect(await store.load(bookId), isNull);
      expect(
        PlatformReaderProgressStore.hasCachedProgress(bookId, book: shelfBook),
        isFalse,
      );
      expect(
        await PlatformReaderProgressStore.hasProgress(
          bookId,
          api: fake.api,
          books: books,
        ),
        isFalse,
      );
      expect(fake.requests.map((request) => request.method), ['GET', 'GET']);
      expect(SpUtil.haveKey(accountKey), isFalse);
      expect(SpUtil.haveKey(pendingKey), isFalse);

      await _signIn(otherOwner);
      final otherReader = reader(source: content, books: books, api: fake.api);
      expect((await otherReader.load(bookId))?.charOffset, 850);
      expect(fake.requests.last.queryParameters['owner'], otherOwner);
      expect(
        fake.requests.last.headers['Authorization'],
        'Bearer token-$otherOwner',
      );
    });

    test(
      'guest ignores account progress and restores its own canonical anchor',
      () async {
        await SpUtil.putObject(
          accountKey,
          _progress(chapterId: 32, offset: 99, updatedAt: 100),
        );
        await PlatformSession.clear();
        final fake = _ProgressApi((_) => {'progress': null});
        final guestBook = Book(id: bookId);
        final store = reader(
          source: content,
          books: _Books(guestBook),
          api: fake.api,
        );
        expect(await store.load(bookId), isNull);
        expect(
          await PlatformReaderProgressStore.hasProgress(bookId, api: fake.api),
          isFalse,
        );

        await SpUtil.putObject(guestKey, guestAnchor);
        final position = await store.load(bookId);
        expect(position?.chapterIndex, 1);
        expect(position?.charOffset, 600);
        expect(position?.isLegacyOffset, isFalse);
        expect(
          await PlatformReaderProgressStore.hasProgress(bookId, api: fake.api),
          isTrue,
        );
        expect(fake.requests, isEmpty);
      },
    );

    test(
      'GET tombstone clears an equally old anchor, title and pending write',
      () async {
        final stale = _progress(chapterId: 31, offset: 17, updatedAt: 100);
        await SpUtil.putObject(guestKey, guestAnchor);
        await SpUtil.putObject(otherAccountKey, stale);
        await SpUtil.putObject(accountKey, stale);
        await SpUtil.putString(titleKey, '第二章');
        await SpUtil.putObject(pendingKey, stale);
        final fake = _ProgressApi(
          (_) => {'progress': stale, 'deleted_at': 100},
        );
        final store = reader(source: content, books: books, api: fake.api);

        expect(await store.load(bookId), isNull);
        expect(SpUtil.getInt(tombstoneKey), 100);
        expect(SpUtil.haveKey(accountKey), isFalse);
        expect(SpUtil.haveKey(titleKey), isFalse);
        expect(SpUtil.haveKey(pendingKey), isFalse);
        expect(SpUtil.getObject(guestKey), guestAnchor);
        expect(SpUtil.getObject(otherAccountKey), stale);
        expect(fake.requests.map((request) => request.method), ['GET']);
      },
    );

    test(
      'CTA refresh clears a deleted account anchor without guest fallback',
      () async {
        final stale = _progress(chapterId: 31, offset: 17, updatedAt: 100);
        await SpUtil.putObject(guestKey, guestAnchor);
        await SpUtil.putObject(accountKey, stale);
        await SpUtil.putString(titleKey, '第二章');
        await SpUtil.putObject(pendingKey, stale);
        final fake = _ProgressApi((_) => {'progress': null, 'deleted_at': 100});

        expect(PlatformReaderProgressStore.hasCachedProgress(bookId), isTrue);
        expect(
          await PlatformReaderProgressStore.hasProgress(
            bookId,
            api: fake.api,
            books: books,
          ),
          isFalse,
        );
        expect(PlatformReaderProgressStore.hasCachedProgress(bookId), isFalse);
        expect(SpUtil.getInt(tombstoneKey), 100);
        expect(SpUtil.haveKey(accountKey), isFalse);
        expect(SpUtil.haveKey(titleKey), isFalse);
        expect(SpUtil.haveKey(pendingKey), isFalse);
        expect(SpUtil.getObject(guestKey), guestAnchor);
        expect(fake.requests.single.method, 'GET');
      },
    );

    test('retries a newer pending write after a GET tombstone', () async {
      final stale = _progress(chapterId: 31, offset: 17, updatedAt: 100);
      final pending = _progress(chapterId: 32, offset: 57, updatedAt: 101);
      await SpUtil.putObject(accountKey, stale);
      await SpUtil.putObject(pendingKey, pending);
      final fake = _ProgressApi(
        (request) => request.method == 'GET'
            ? {'progress': null, 'deleted_at': 100}
            : {'progress': _postedProgress(request)},
      );
      final store = reader(source: content, books: books, api: fake.api);

      final position = await store.load(bookId);
      expect(position?.chapterIndex, 0);
      expect(position?.charOffset, 57);
      expect(fake.requests.map((request) => request.method), ['GET', 'POST']);
      expect(_postedProgress(fake.requests.last), pending);
      expect(SpUtil.getInt(tombstoneKey), 100);
      expect(SpUtil.getObject(accountKey), pending);
      expect(SpUtil.haveKey(pendingKey), isFalse);
    });

    test(
      'a tombstone returned by a queued POST suppresses the loaded position',
      () async {
        final pending = _progress(chapterId: 31, offset: 17, updatedAt: 100);
        await SpUtil.putObject(accountKey, pending);
        await SpUtil.putObject(pendingKey, pending);
        await SpUtil.putString(titleKey, '第二章');
        final fake = _ProgressApi(
          (request) => request.method == 'GET'
              ? {'progress': null}
              : {'progress': null, 'deleted_at': 100},
        );
        final store = reader(source: content, books: books, api: fake.api);

        expect(await store.load(bookId), isNull);
        expect(fake.requests.map((request) => request.method), ['GET', 'POST']);
        expect(SpUtil.getInt(tombstoneKey), 100);
        expect(SpUtil.haveKey(accountKey), isFalse);
        expect(SpUtil.haveKey(titleKey), isFalse);
        expect(SpUtil.haveKey(pendingKey), isFalse);
      },
    );

    test(
      'local flush completes during a slow POST and newer progress survives its reply',
      () async {
        final first = Completer<Map<String, Object?>>();
        final started = Completer<Map<String, Object?>>();
        int? deletedAt;
        final fake = _ProgressApi((request) {
          if (request.method == 'GET') {
            return {'progress': null, 'deleted_at': ?deletedAt};
          }
          final posted = _postedProgress(request);
          if (!started.isCompleted) {
            started.complete(posted);
            return first.future;
          }
          return {'progress': posted};
        });
        final store = reader(source: content, books: books, api: fake.api);
        await store.load(bookId);
        await store.save(
          bookId,
          const ReadingPosition(chapterIndex: 0, charOffset: 12),
        );
        final original = await started.future;
        await store.flush().timeout(const Duration(seconds: 1));
        await store.syncBeforeClosing().timeout(const Duration(seconds: 2));
        expect(SpUtil.getObject(pendingKey), original);
        deletedAt = original['updated_at']! as int;
        final refresh = PlatformReaderProgressStore.refreshAccountProgress(
          bookId,
          api: fake.api,
        );
        await _waitFor(() => SpUtil.getInt(tombstoneKey) == deletedAt);
        expect(
          PlatformReaderProgressStore.cachedAccountProgress(bookId, owner),
          isNull,
        );

        await store.save(
          bookId,
          const ReadingPosition(chapterIndex: 1, charOffset: 21),
        );
        await store.flush().timeout(const Duration(seconds: 1));
        final newer = SpUtil.getObject(pendingKey)!;
        expect(newer['updated_at'], greaterThan(deletedAt));
        final closing = store.syncBeforeClosing();
        first.complete({'progress': original});
        await closing;
        await refresh;
        expect(SpUtil.getObject(accountKey), newer);
        expect(SpUtil.getString(titleKey), '第二章');
        expect(SpUtil.haveKey(pendingKey), isFalse);
      },
    );

    testWidgets('a failed save stays local and retries with the same anchor', (
      tester,
    ) async {
      var failPost = true;
      final fake = _ProgressApi((request) {
        if (request.method == 'GET') return {'progress': null};
        if (failPost) {
          throw DioException.connectionError(
            requestOptions: request,
            reason: 'offline',
          );
        }
        return {'progress': _postedProgress(request)};
      });
      final store = reader(source: content, books: books, api: fake.api);
      addTearDown(() => store.enabled = false);
      final load = store.load(bookId);
      await tester.pump(Duration.zero);
      await load;
      final save = store.save(
        bookId,
        const ReadingPosition(chapterIndex: 1, charOffset: 29),
      );
      await tester.pump(Duration.zero);
      await save;
      await store.flush();
      final pending = SpUtil.getObject(pendingKey);
      expect(pending, _postedProgress(fake.requests.last));
      expect(SpUtil.getObject(accountKey), pending);
      expect(PlatformReaderProgressStore.hasCachedProgress(bookId), isTrue);

      failPost = false;
      await tester.pump(const Duration(seconds: 30));
      expect(fake.requests.map((request) => request.method), [
        'GET',
        'POST',
        'GET',
        'POST',
      ]);
      expect(_postedProgress(fake.requests.last), pending);
      expect(SpUtil.getObject(accountKey), pending);
      expect(SpUtil.haveKey(pendingKey), isFalse);
    });

    test(
      'CTA refresh does not return an old account cache after logout',
      () async {
        final cached = _progress(chapterId: 31, offset: 17, updatedAt: 100);
        await SpUtil.putObject(accountKey, cached);
        final started = Completer<RequestOptions>();
        final response = Completer<Map<String, Object?>>();
        final fake = _ProgressApi((request) {
          started.complete(request);
          return response.future;
        });

        final lookup = PlatformReaderProgressStore.hasProgress(
          bookId,
          api: fake.api,
        );
        final request = await started.future;
        await PlatformSession.clear();
        response.completeError(
          DioException.connectionError(
            requestOptions: request,
            reason: 'offline',
          ),
        );
        expect(await lookup, isFalse);
        expect(SpUtil.getObject(accountKey), cached);
      },
    );

    test('account switch discards an in-flight GET tombstone', () async {
      final cached = _progress(chapterId: 31, offset: 17, updatedAt: 100);
      final other = _progress(chapterId: 32, offset: 77, updatedAt: 200);
      await SpUtil.putObject(accountKey, cached);
      await SpUtil.putObject(pendingKey, cached);
      await SpUtil.putString(titleKey, '第二章');
      await SpUtil.putObject(otherAccountKey, other);
      final started = Completer<void>();
      final response = Completer<Map<String, Object?>>();
      final fake = _ProgressApi((request) {
        if (request.queryParameters['owner'] == owner) {
          started.complete();
          return response.future;
        }
        return {'progress': null};
      });
      final store = reader(source: content, books: books, api: fake.api);

      final loading = store.load(bookId);
      await started.future;
      await _signIn(otherOwner);
      response.complete({'progress': null, 'deleted_at': 300});
      expect(await loading, isNull);
      expect(SpUtil.getObject(accountKey), cached);
      expect(SpUtil.getObject(pendingKey), cached);
      expect(SpUtil.getString(titleKey), '第二章');
      expect(SpUtil.haveKey(tombstoneKey), isFalse);
      expect(SpUtil.getObject(otherAccountKey), other);
      expect(fake.requests, hasLength(1));

      final otherReader = reader(source: content, books: books, api: fake.api);
      expect((await otherReader.load(bookId))?.charOffset, 77);
    });

    test(
      'logout discards an in-flight retry tombstone and keeps the guest position',
      () async {
        final pending = _progress(chapterId: 32, offset: 17, updatedAt: 100);
        await SpUtil.putObject(accountKey, pending);
        await SpUtil.putObject(pendingKey, pending);
        await SpUtil.putObject(guestKey, guestAnchor);
        final started = Completer<void>();
        final response = Completer<Map<String, Object?>>();
        final fake = _ProgressApi((request) {
          if (request.method == 'GET') return {'progress': null};
          started.complete();
          return response.future;
        });
        final store = reader(source: content, books: books, api: fake.api);

        final loading = store.load(bookId);
        await started.future;
        await PlatformSession.clear();
        response.complete({'progress': null, 'deleted_at': 200});
        expect(await loading, isNull);
        expect(SpUtil.getObject(accountKey), pending);
        expect(SpUtil.getObject(pendingKey), pending);
        expect(SpUtil.haveKey(tombstoneKey), isFalse);
        await store.save(
          bookId,
          const ReadingPosition(chapterIndex: 0, charOffset: 99),
        );
        await store.flush();
        expect(SpUtil.getObject(guestKey), guestAnchor);
        expect(books.saved, isEmpty);
        final guest = reader(source: content, books: books, api: fake.api);
        expect((await guest.load(bookId))?.charOffset, 600);
        expect(fake.requests.map((request) => request.method), ['GET', 'POST']);
      },
    );

    test(
      'title sentinel restores an account title while the CTA remains unread',
      () async {
        var remote = _progress(chapterId: 0, offset: 0, updatedAt: 100);
        await SpUtil.putObject(guestKey, guestAnchor);
        final fake = _ProgressApi((request) {
          if (request.method == 'POST') remote = _postedProgress(request);
          return {'progress': remote};
        });
        final store = reader(source: content, books: books, api: fake.api);

        final position = await store.load(bookId);
        expect(position?.isTitlePage, isTrue);
        expect(position?.chapterIndex, 0);
        expect(position?.charOffset, 0);
        expect(SpUtil.getString(titleKey), '扉页');
        expect(
          PlatformReaderProgressStore.hasCachedProgress(
            bookId,
            book: shelfBook,
          ),
          isFalse,
        );
        expect(
          await PlatformReaderProgressStore.hasProgress(
            bookId,
            api: fake.api,
            books: books,
          ),
          isFalse,
        );
        await store.save(bookId, titlePosition);
        expect(fake.requests.map((request) => request.method), ['GET', 'GET']);

        await store.save(bookId, const ReadingPosition(chapterIndex: 0));
        await _waitFor(() => !SpUtil.haveKey(pendingKey));
        expect(remote['chapter_id'], 32);
        expect(remote['offset'], 0);
        expect(PlatformReaderProgressStore.hasCachedProgress(bookId), isTrue);
        expect(
          await PlatformReaderProgressStore.hasProgress(bookId, api: fake.api),
          isTrue,
        );

        await store.save(bookId, titlePosition);
        await _waitFor(() => !SpUtil.haveKey(pendingKey));
        expect(remote['chapter_id'], 0);
        expect(remote['offset'], 0);
        expect(SpUtil.getObject(accountKey), remote);
        expect(SpUtil.getString(titleKey), '扉页');
        expect(
          PlatformReaderProgressStore.hasCachedProgress(
            bookId,
            book: shelfBook,
          ),
          isFalse,
        );
        expect(
          await PlatformReaderProgressStore.hasProgress(
            bookId,
            api: fake.api,
            books: books,
          ),
          isFalse,
        );
        expect(SpUtil.getObject(guestKey), guestAnchor);
        expect(books.saved, isEmpty);
      },
    );
  });
}

Future<void> _waitFor(bool Function() condition) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(condition(), isTrue, reason: 'Waiting for background progress upload');
}

Future<void> _signIn(int owner) => PlatformSession.save(
  token: 'token-$owner',
  user: PlatformUser(ucode: owner),
);

Map<String, Object?> _progress({
  required int chapterId,
  required int offset,
  required int updatedAt,
}) => {
  'book_id': 42,
  'chapter_id': chapterId,
  'offset': offset,
  'updated_at': updatedAt,
};

Map<String, Object?> _postedProgress(RequestOptions request) =>
    Map<String, Object?>.from(request.data as Map)..remove('owner');

class _ProgressApi {
  _ProgressApi(FutureOr<Map<String, Object?>> Function(RequestOptions) reply) {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) async {
            requests.add(request);
            try {
              final data = await reply(request);
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: {'code': 0, 'msg': 'ok', 'data': data},
                ),
              );
            } on DioException catch (error) {
              handler.reject(error);
            }
          },
        ),
      );
    api = PlatformApi(dio: dio);
    addTearDown(dio.close);
  }

  late final PlatformApi api;
  final requests = <RequestOptions>[];
}

class _Content implements NovelContentRepository {
  @override
  Future<List<ChapterTocEntry>> loadCatalog(Book book) async {
    if (PlatformConfig.bookIdOf(book.id) != null) {
      return [
        ChapterTocEntry(
          id: PlatformConfig.chapterKey(book.id, 32),
          url: '32',
          title: '第一章',
        ),
        ChapterTocEntry(
          id: PlatformConfig.chapterKey(book.id, 31),
          url: '31',
          title: '第二章',
        ),
      ];
    }
    return [
      ChapterTocEntry(id: 'first', title: '第一章'),
      ChapterTocEntry(id: 'second', title: '第二章'),
    ];
  }

  @override
  Future<String> loadChapter(Book book, ChapterTocEntry chapter) async => '正文';
}

class _Books extends BookRepository {
  _Books(this.book);
  final Book book;
  final saved = <int>[];
  int ensureCount = 0;
  @override
  Future<Book?> getById(String id) async => book;
  @override
  Future<void> ensureExists(Book book) async {
    ensureCount++;
  }

  @override
  Future<int> saveProgress({
    required String bookId,
    required int chapterIndex,
    required int pageIndex,
    double scrollOffset = 0,
    String? readingChapter,
  }) async {
    await Future<void>.delayed(Duration.zero);
    saved.add(chapterIndex);
    book.chapterIndex = chapterIndex;
    book.readingChapter = readingChapter ?? '';
    return 1;
  }
}
