import 'package:book/common/local_store.dart';
import 'package:book/data/db/reader_database.dart';
import 'package:book/entity/book.dart';
import 'package:book/platform/platform_config.dart';
import 'package:sqflite/sqflite.dart';

typedef PendingShelfChange = ({String bookId, bool present});

/// Shelf + reading progress persistence.
class BookRepository {
  BookRepository({ReaderDatabase? db, Future<Database>? database})
    : _openDatabase = database == null
          ? (() => (db ?? ReaderDatabase.instance).database)
          : (() => database);

  final Future<Database> Function() _openDatabase;

  static final BookRepository instance = BookRepository();

  Future<Database> get _database => _openDatabase();

  /// Owner zero is the guest shelf. Local titles are visible on this device.
  static const _deviceOnly = -1;

  Future<List<Book>> getShelf(int owner) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
SELECT b.*, s.sort_time AS shelf_sort_time FROM shelf_entries s
JOIN books b ON b.id = s.book_id
WHERE s.owner IN (?, ?) AND s.present = 1
ORDER BY s.sort_time DESC, b.id
''',
      [owner, _deviceOnly],
    );
    return rows
        .map((row) => _fromRow(row)..sortTime = row['shelf_sort_time'] as int)
        .toList();
  }

  Future<void> moveGuestShelfTo(int owner) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.rawInsert(
        '''
INSERT OR REPLACE INTO shelf_entries (owner, book_id, sort_time, pending)
SELECT ?, book_id, sort_time, 1 FROM shelf_entries WHERE owner = 0 AND present = 1
''',
        [owner],
      );
      await txn.delete('shelf_entries', where: 'owner = 0');
    });
  }

  Future<void> addToShelf(int owner, Book book) async {
    final db = await _database;
    final scope = _shelfOwner(owner, book);
    await db.transaction((txn) async {
      await txn.insert(
        'books',
        _toRow(book),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      await txn.insert('shelf_entries', {
        'owner': scope,
        'book_id': book.id,
        'sort_time': DateUtil.getNowDateMs(),
        'pending': scope > 0 ? 1 : 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> removeFromShelf(int owner, Iterable<Book> books) async {
    final db = await _database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final book in books) {
        final scope = _shelfOwner(owner, book);
        if (scope > 0) {
          batch.rawInsert(
            '''
INSERT OR REPLACE INTO shelf_entries (owner, book_id, sort_time, present, pending)
SELECT ?, id, ?, 0, 1 FROM books WHERE id = ?
''',
            [scope, book.sortTime, book.id],
          );
        } else {
          batch.delete(
            'shelf_entries',
            where: 'owner = ? AND book_id = ?',
            whereArgs: [scope, book.id],
          );
        }
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> touchShelfBook(int owner, Book book) async {
    final db = await _database;
    await db.update(
      'shelf_entries',
      {'sort_time': DateUtil.getNowDateMs()},
      where: 'owner = ? AND book_id = ? AND present = 1',
      whereArgs: [_shelfOwner(owner, book), book.id],
    );
  }

  Future<List<PendingShelfChange>> pendingShelfChanges(int owner) async {
    final db = await _database;
    final rows = await db.query(
      'shelf_entries',
      columns: ['book_id', 'present'],
      where: 'owner = ? AND pending = 1',
      whereArgs: [owner],
    );
    return [
      for (final row in rows)
        (bookId: row['book_id'] as String, present: row['present'] == 1),
    ];
  }

  Future<void> acknowledgeShelfChanges(
    int owner,
    List<PendingShelfChange> sent,
  ) async {
    final db = await _database;
    final batch = db.batch();
    for (final change in sent) {
      // Leave a different on-device action pending if it arrived during the request.
      batch.update(
        'shelf_entries',
        {'pending': 0},
        where: 'owner = ? AND book_id = ? AND present = ?',
        whereArgs: [owner, change.bookId, change.present ? 1 : 0],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> applyCloudShelf(int owner, List<Book> remote) async {
    final db = await _database;
    final incoming = {for (final book in remote) book.id};
    await db.transaction((txn) async {
      final saved = await txn.query(
        'shelf_entries',
        columns: ['book_id'],
        where: 'owner = ? AND pending = 0',
        whereArgs: [owner],
      );
      final batch = txn.batch();
      for (final row in saved) {
        final id = row['book_id'] as String;
        if (!incoming.contains(id)) {
          batch.delete(
            'shelf_entries',
            where: 'owner = ? AND book_id = ?',
            whereArgs: [owner, id],
          );
        }
      }
      batch.delete(
        'shelf_entries',
        where: 'owner = ? AND pending = 0 AND present = 0',
        whereArgs: [owner],
      );
      for (final book in remote) {
        // The books row can hold local reading position and chapter cache.
        batch.insert(
          'books',
          _toRow(book),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        batch.update(
          'books',
          {
            'name': book.name,
            'author': book.author,
            'cover_url': book.coverUrl,
            'category': book.category,
            'status': book.status,
            'description': book.description,
            'latest_chapter': book.latestChapter,
            'updated_at': book.updatedAt,
          },
          where: 'id = ?',
          whereArgs: [book.id],
        );
        batch.insert('shelf_entries', {
          'owner': owner,
          'book_id': book.id,
          'sort_time': book.sortTime,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await batch.commit(noResult: true);
    });
  }

  int _shelfOwner(int owner, Book book) {
    final id = PlatformConfig.bookIdOf(book.id) ?? 0;
    return book.sourceUrl == PlatformConfig.sourceUrl &&
            id > 0 &&
            id <= 4294967295 &&
            book.id == PlatformConfig.bookKey(id)
        ? owner
        : _deviceOnly;
  }

  Future<List<Book>> getAll() async {
    final db = await _database;
    final rows = await db.query('books', orderBy: 'sort_time DESC');
    return rows.map(_fromRow).toList();
  }

  Future<Book?> getById(String id) async {
    final db = await _database;
    final rows = await db.query('books', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  Future<bool> exists(String id) async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT 1 AS ok FROM books WHERE id = ? LIMIT 1',
      [id],
    );
    return rows.isNotEmpty;
  }

  Future<void> upsert(Book book) async {
    final db = await _database;
    await db.transaction((txn) async {
      final row = _toRow(book);
      final updated = await txn.update(
        'books',
        row,
        where: 'id = ?',
        whereArgs: [book.id],
      );
      if (updated == 0) await txn.insert('books', row);
    });
  }

  Future<void> upsertAll(List<Book> books) async {
    if (books.isEmpty) return;
    final db = await _database;
    final batch = db.batch();
    for (final b in books) {
      batch.insert(
        'books',
        _toRow(b),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Insert only if missing (first open / race).
  Future<void> ensureExists(Book book) async {
    if (await exists(book.id)) return;
    final db = await _database;
    await db.insert(
      'books',
      _toRow(book),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<int> saveProgress({
    required String bookId,
    required int chapterIndex,
    required int pageIndex,
    double scrollOffset = 0,
    String? readingChapter,
  }) async {
    final db = await _database;
    final values = <String, Object?>{
      'chapter_index': chapterIndex,
      'page_index': pageIndex,
      'scroll_offset': scrollOffset,
    };
    if (readingChapter != null) {
      values['reading_chapter'] = readingChapter;
    }
    return db.update('books', values, where: 'id = ?', whereArgs: [bookId]);
  }

  Future<void> updateSource({
    required String bookId,
    required String sourceUrl,
    required String bookUrl,
    required String originName,
    required String tocUrl,
  }) async {
    final db = await _database;
    await db.update(
      'books',
      {
        'source_url': sourceUrl,
        'book_url': bookUrl,
        'origin_name': originName,
        'toc_url': tocUrl,
      },
      where: 'id = ?',
      whereArgs: [bookId],
    );
  }

  Future<void> updateLatestChapter({
    required String bookId,
    String? latestChapter,
    int? hasUpdate,
    String? updatedAt,
    String? coverUrl,
  }) async {
    final db = await _database;
    final values = <String, Object?>{};
    if (latestChapter != null) values['latest_chapter'] = latestChapter;
    if (hasUpdate != null) values['has_update'] = hasUpdate;
    if (updatedAt != null) values['updated_at'] = updatedAt;
    if (coverUrl != null) values['cover_url'] = coverUrl;
    if (values.isEmpty) return;
    await db.update('books', values, where: 'id = ?', whereArgs: [bookId]);
  }

  Future<void> setHasUpdate(String bookId, int hasUpdate) async {
    final db = await _database;
    await db.update(
      'books',
      {'has_update': hasUpdate},
      where: 'id = ?',
      whereArgs: [bookId],
    );
  }

  Future<void> touchSortTime(String bookId) async {
    final db = await _database;
    await db.update(
      'books',
      {'sort_time': DateUtil.getNowDateMs(), 'has_update': 0},
      where: 'id = ?',
      whereArgs: [bookId],
    );
  }

  Future<void> delete(String bookId) async {
    final db = await _database;
    // chapters cascade via FK if enabled; also explicit for safety.
    await db.delete('chapters', where: 'book_id = ?', whereArgs: [bookId]);
    await db.delete('books', where: 'id = ?', whereArgs: [bookId]);
  }

  Book _fromRow(Map<String, Object?> row) {
    String s(Object? v) {
      if (v == null) return '';
      final t = v.toString();
      return t == 'null' ? '' : t;
    }

    final latest = s(row['latest_chapter']);
    return Book(
      id: s(row['id']),
      name: s(row['name']),
      author: s(row['author']),
      coverUrl: s(row['cover_url']),
      category: s(row['category']),
      status: s(row['status']),
      description: s(row['description']),
      readingChapter: s(row['reading_chapter']),
      latestChapter: latest,
      chapterIndex: row['chapter_index'] as int? ?? 0,
      pageIndex: row['page_index'] as int? ?? 0,
      scrollOffset: (row['scroll_offset'] as num?)?.toDouble() ?? 0,
      sortTime: row['sort_time'] as int? ?? 0,
      hasUpdate: row['has_update'] as int? ?? 0,
      updatedAt: s(row['updated_at']),
      sourceUrl: s(row['source_url']),
      bookUrl: s(row['book_url']),
      originName: s(row['origin_name']),
      tocUrl: s(row['toc_url']),
    );
  }

  Map<String, Object?> _toRow(Book book) {
    return {
      'id': book.id,
      'name': book.name,
      'author': book.author,
      'cover_url': book.coverUrl,
      'category': book.category,
      'status': book.status,
      'description': book.description,
      'source_url': book.sourceUrl,
      'book_url': book.bookUrl,
      'origin_name': book.originName,
      'toc_url': book.tocUrl,
      'chapter_index': book.chapterIndex,
      'page_index': book.pageIndex,
      'scroll_offset': book.scrollOffset,
      'reading_chapter': book.readingChapter,
      'latest_chapter': book.latestChapter.isNotEmpty
          ? book.latestChapter
          : book.readingChapter,
      'sort_time': book.sortTime == 0 ? DateUtil.getNowDateMs() : book.sortTime,
      'has_update': book.hasUpdate,
      'updated_at': book.updatedAt,
    };
  }
}
