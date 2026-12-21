import 'dart:async';
import 'dart:io';

import 'package:book/common/local_store.dart';
import 'package:book/data/db/reader_database.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/model/shelf_model.dart';
import 'package:book/platform/platform_api.dart';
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

  test(
    'upgrades a v2 shelf in place and imports its platform titles once',
    () async {
      final dir = await Directory.systemTemp.createTemp('shelf-migration-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/reader.db';
      final old = await ReaderDatabase.openAt(
        path,
        factory: databaseFactoryFfi,
      );
      final legacy = BookRepository(database: Future.value(old));
      await legacy.ensureExists(_book(5));
      await legacy.ensureExists(Book(id: 'sample', name: '本地读物'));
      await legacy.ensureExists(
        Book(id: 'shbook:invalid', sourceUrl: 'platform://shbook'),
      );
      await legacy.saveProgress(
        bookId: 'shbook:5',
        chapterIndex: 7,
        pageIndex: 3,
      );
      await old.insert('chapters', {
        'id': 'cached',
        'book_id': 'shbook:5',
        'body': '缓存正文',
        'has_body': 1,
        'pages_json': 'private pages',
      });
      await old.insert('chapters', {
        'id': 'local-cached',
        'book_id': 'sample',
        'body': '本地正文',
        'has_body': 1,
      });
      await old.execute('DROP TABLE shelf_entries');
      await old.execute('ALTER TABLE books DROP COLUMN status');
      await old.setVersion(2);
      await old.close();

      final db = await ReaderDatabase.openAt(path, factory: databaseFactoryFfi);
      addTearDown(db.close);
      final books = BookRepository(database: Future.value(db));
      expect(await db.getVersion(), 5);
      expect(
        (await books.getShelf(0)).map((book) => book.id),
        unorderedEquals(['shbook:5', 'sample', 'shbook:invalid']),
      );
      await books.moveGuestShelfTo(100);
      expect(await books.pendingShelfChanges(100), [
        (bookId: 'shbook:5', present: true),
      ]);
      await books.moveGuestShelfTo(200);
      expect(await books.pendingShelfChanges(200), isEmpty);
      expect(
        (await books.getShelf(200)).map((book) => book.id),
        unorderedEquals(['sample', 'shbook:invalid']),
      );
      expect((await books.getById('shbook:5'))!.chapterIndex, 7);
      expect((await books.getById('shbook:5'))!.pageIndex, 3);
      final chapters = await db.query('chapters');
      final platform = chapters.singleWhere((row) => row['id'] == 'cached');
      expect(platform['body'], isEmpty);
      expect(platform['has_body'], 0);
      expect(platform['pages_json'], isNull);
      expect(
        chapters.singleWhere((row) => row['id'] == 'local-cached')['body'],
        '本地正文',
      );
      expect((await books.getById('shbook:5'))!.status, isEmpty);
      await books.applyCloudShelf(100, [_book(5)..status = '完结']);
      expect(
        (await books.getShelf(
          100,
        )).firstWhere((book) => book.id == 'shbook:5').status,
        '完结',
      );
    },
  );

  test(
    'a snapshot preserves newer local changes and account isolation',
    () async {
      final db = await ReaderDatabase.openAt(
        inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      addTearDown(db.close);
      final books = BookRepository(database: Future.value(db));
      final first = _book(1);
      final second = _book(2);
      await books.addToShelf(100, first);
      final sent = await books.pendingShelfChanges(100);
      await books.removeFromShelf(100, [first]);
      await books.addToShelf(100, second);
      await books.acknowledgeShelfChanges(100, sent);
      await books.applyCloudShelf(100, [first]);
      expect((await books.getShelf(100)).map((book) => book.id), ['shbook:2']);
      expect(
        await books.pendingShelfChanges(100),
        unorderedEquals([
          (bookId: 'shbook:1', present: false),
          (bookId: 'shbook:2', present: true),
        ]),
      );
      await books.applyCloudShelf(200, [first]);
      expect((await books.getShelf(200)).map((book) => book.id), ['shbook:1']);
      expect(await books.pendingShelfChanges(200), isEmpty);

      final remaining = await books.pendingShelfChanges(100);
      await books.acknowledgeShelfChanges(100, remaining);
      await books.applyCloudShelf(100, [second]);
      await books.applyCloudShelf(100, []); // Removed on another device.
      expect(await books.getShelf(100), isEmpty);
      expect(await books.getById('shbook:1'), isNotNull);
      expect((await books.getShelf(200)).map((book) => book.id), ['shbook:1']);
    },
  );

  test(
    'offline changes survive a restart and merge with an existing account shelf',
    () async {
      final dir = await Directory.systemTemp.createTemp('shelf-offline-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/reader.db';
      var db = await ReaderDatabase.openAt(path, factory: databaseFactoryFfi);
      var books = BookRepository(database: Future.value(db));
      await books.addToShelf(0, _book(3));
      await books.applyCloudShelf(100, [_book(1)]);
      await books.removeFromShelf(100, [_book(1)]);
      await PlatformSession.save(
        token: 'account-a',
        user: PlatformUser(ucode: 100),
      );

      var offline = true;
      final cloud = <int>{1, 2};
      final requests = <RequestOptions>[];
      final api = _api((request) {
        requests.add(request);
        expect(request.headers['Authorization'], 'Bearer account-a');
        if (offline) return {'code': -1, 'msg': '无法连接服务器'};
        if (request.method == 'POST') {
          final data = request.data as Map<String, dynamic>;
          expect(data['account_id'], 100);
          for (final change in data['changes'] as List) {
            final id = change['book_id'] as int;
            if (change['present'] == true) {
              cloud.add(id);
            } else {
              cloud.remove(id);
            }
          }
          return _ok({'account_id': 100, 'unavailable_ids': []});
        }
        return _snapshot(100, cloud);
      });

      final first = ShelfModel(books: books, api: api);
      await first.refreshShelf();
      await first.syncShelf();
      expect(first.syncIssue, '无法连接服务器');
      expect(first.shelf.map((book) => book.id), ['shbook:3']);
      first.dispose();
      await db.close();

      offline = false;
      db = await ReaderDatabase.openAt(path, factory: databaseFactoryFfi);
      addTearDown(db.close);
      books = BookRepository(database: Future.value(db));
      final reopened = ShelfModel(books: books, api: api);
      addTearDown(reopened.dispose);
      await reopened.refreshShelf();
      await reopened.syncShelf();
      expect(reopened.syncIssue, isNull);
      expect(reopened.synced, isTrue);
      expect(cloud, {2, 3});
      expect(
        reopened.shelf.map((book) => book.id),
        unorderedEquals(['shbook:2', 'shbook:3']),
      );
      expect(await books.pendingShelfChanges(100), isEmpty);
      expect(requests.where((r) => r.method == 'POST'), isNotEmpty);
    },
  );

  test('signed-in shelf excludes guest chapter history', () async {
    final db = await ReaderDatabase.openAt(
      inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    addTearDown(db.close);
    final books = BookRepository(database: Future.value(db));
    final book = _book(7);
    await books.addToShelf(0, book);
    await books.saveProgress(
      bookId: book.id,
      chapterIndex: 3,
      pageIndex: 1,
      readingChapter: '访客阅读位置',
    );
    final api = _api((request) {
      if (request.method == 'POST') {
        return _ok({'account_id': 100, 'unavailable_ids': []});
      }
      return _snapshot(100, [7]);
    });
    final model = ShelfModel(books: books, api: api);
    addTearDown(model.dispose);
    await model.refreshShelf();
    expect(model.shelf.single.readingChapter, '访客阅读位置');

    await PlatformSession.save(
      token: 'account-a',
      user: PlatformUser(ucode: 100),
    );
    await model.refreshShelf();
    await model.syncShelf();
    final accountBook = model.shelf.single;
    expect(accountBook.id, book.id);
    expect(accountBook.hasReadingProgress, isFalse);
    expect((await books.getById(book.id))?.readingChapter, '访客阅读位置');
  });

  test(
    'an in-flight snapshot cannot be shown after switching accounts',
    () async {
      final db = await ReaderDatabase.openAt(
        inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      addTearDown(db.close);
      final books = BookRepository(database: Future.value(db));
      final started = Completer<void>();
      final unblock = Completer<Map<String, Object?>>();
      final api = _api((request) async {
        final account = request.queryParameters['account_id'];
        if (account == 100) {
          expect(request.headers['Authorization'], 'Bearer account-a');
          started.complete();
          return unblock.future;
        }
        expect(request.headers['Authorization'], 'Bearer account-b');
        return _snapshot(200, [2]);
      });
      final model = ShelfModel(books: books, api: api);
      addTearDown(model.dispose);
      await PlatformSession.save(
        token: 'account-a',
        user: PlatformUser(ucode: 100),
      );
      await model.refreshShelf();
      await started.future;
      await PlatformSession.clear();
      await model.refreshShelf();
      expect(model.shelf, isEmpty);
      await PlatformSession.save(
        token: 'account-b',
        user: PlatformUser(ucode: 200),
      );
      await model.refreshShelf();
      unblock.complete(_snapshot(100, [1]));
      await model.syncShelf();
      expect(model.shelf.map((book) => book.id), ['shbook:2']);
      expect(await books.getShelf(100), isEmpty);
    },
  );
}

Book _book(int id) => PlatformBook(id: id, title: '作品 $id').toBook();
Map<String, Object?> _ok(Object? data) => {'code': 0, 'data': data};
Map<String, Object?> _snapshot(int account, Iterable<int> bookIds) => _ok({
  'account_id': account,
  'list': [
    for (final id in bookIds) {'id': id, 'title': '作品 $id'},
  ],
});

PlatformApi _api(
  FutureOr<Map<String, Object?>> Function(RequestOptions) handle,
) => PlatformApi(
  dio: Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async => handler.resolve(
          Response(requestOptions: request, data: await handle(request)),
        ),
      ),
    ),
);
