import 'dart:io';

import 'package:book/platform/platform_config.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Single SQLite database for 爱看书.
///
/// Stores book metadata, chapter cache, and local/account shelf membership.
class ReaderDatabase {
  ReaderDatabase._();
  static final ReaderDatabase instance = ReaderDatabase._();

  static const int version = 5;
  static const String fileName = 'reader.db';

  Future<Database>? _opening;

  Future<Database> get database => _opening ??= _open();

  Future<Database> _open() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      return await openAt(p.join(dir.path, fileName));
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  static Future<Database> openAt(String path, {DatabaseFactory? factory}) =>
      (factory ?? databaseFactory).openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: version,
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );

  static Future<void> _onCreate(Database db, int version) async {
    await _createBooks(db);
    await _createChapters(db);
    await _createShelf(db);
  }

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 3) {
      await _createShelf(db);
      // Every v2 books row was displayed on the local shelf. Keep them all.
      await db.execute(
        '''
INSERT INTO shelf_entries (owner, book_id, sort_time)
SELECT CASE
  WHEN source_url = ? AND id = ? || CAST(substr(id, ?) AS INTEGER)
    AND CAST(substr(id, ?) AS INTEGER) BETWEEN 1 AND 4294967295
  THEN 0 ELSE -1 END, id, sort_time
FROM books
''',
        [
          PlatformConfig.sourceUrl,
          PlatformConfig.bookIdPrefix,
          PlatformConfig.bookIdPrefix.length + 1,
          PlatformConfig.bookIdPrefix.length + 1,
        ],
      );
    }
    if (oldVersion < 4) {
      await db.execute(
        "ALTER TABLE books ADD COLUMN status TEXT NOT NULL DEFAULT ''",
      );
    }
    if (oldVersion < 5) {
      // Old platform caches contain bodies/layouts without access provenance.
      // Retain the catalog and reading position, but discard those bodies.
      await db.rawUpdate(
        '''
UPDATE chapters SET body='', has_body=0, content_len=0,
  pages_json=NULL, layout_fp=NULL, pages_cached_at=0
WHERE source_url=? OR book_id IN (SELECT id FROM books WHERE source_url=?)
  OR substr(book_id, 1, ?) = ?
''',
        [
          PlatformConfig.sourceUrl,
          PlatformConfig.sourceUrl,
          PlatformConfig.bookIdPrefix.length,
          PlatformConfig.bookIdPrefix,
        ],
      );
    }
  }

  static Future<void> _createShelf(Database db) async {
    await db.execute('''
CREATE TABLE shelf_entries (
  owner INTEGER NOT NULL,
  book_id TEXT NOT NULL,
  sort_time INTEGER NOT NULL,
  present INTEGER NOT NULL DEFAULT 1,
  pending INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (owner, book_id),
  FOREIGN KEY (book_id) REFERENCES books (id) ON DELETE CASCADE
)
''');
  }

  static Future<void> _createBooks(Database db) async {
    await db.execute('''
CREATE TABLE books (
  id TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL DEFAULT '',
  author TEXT NOT NULL DEFAULT '',
  cover_url TEXT NOT NULL DEFAULT '',
  category TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT '',
  description TEXT NOT NULL DEFAULT '',
  source_url TEXT NOT NULL DEFAULT '',
  book_url TEXT NOT NULL DEFAULT '',
  origin_name TEXT NOT NULL DEFAULT '',
  toc_url TEXT NOT NULL DEFAULT '',
  chapter_index INTEGER NOT NULL DEFAULT 0,
  page_index INTEGER NOT NULL DEFAULT 0,
  scroll_offset REAL NOT NULL DEFAULT 0,
  reading_chapter TEXT NOT NULL DEFAULT '',
  latest_chapter TEXT NOT NULL DEFAULT '',
  sort_time INTEGER NOT NULL DEFAULT 0,
  has_update INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL DEFAULT ''
)''');
    await db.execute('CREATE INDEX idx_books_sort ON books (sort_time DESC)');
  }

  static Future<void> _createChapters(Database db) async {
    await db.execute('''
CREATE TABLE chapters (
  id TEXT PRIMARY KEY NOT NULL,
  book_id TEXT NOT NULL,
  title TEXT NOT NULL DEFAULT '',
  url TEXT NOT NULL DEFAULT '',
  source_url TEXT NOT NULL DEFAULT '',
  ord INTEGER NOT NULL DEFAULT 0,
  body TEXT NOT NULL DEFAULT '',
  has_body INTEGER NOT NULL DEFAULT 0,
  content_len INTEGER NOT NULL DEFAULT 0,
  pages_json TEXT,
  layout_fp TEXT,
  pages_cached_at INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (book_id) REFERENCES books (id) ON DELETE CASCADE
)''');
    await db.execute('CREATE INDEX idx_chapters_book ON chapters (book_id)');
    await db.execute(
      'CREATE UNIQUE INDEX idx_chapters_book_ord ON chapters (book_id, ord)',
    );
    await db.execute('CREATE INDEX idx_chapters_url ON chapters (url)');
  }

  Future<void> close() async {
    final db = await _opening;
    await db?.close();
    _opening = null;
  }

  /// Delete legacy multi-file DBs (no data migration).
  ///
  /// Also drops standalone `sources.db` — sources now live in [fileName].
  static Future<void> wipeLegacyDatabases() async {
    final dir = await getApplicationDocumentsDirectory();
    for (final name in [
      'books.db',
      'chapters.db',
      'sources.db',
      'movies.db',
      'cord.db',
      'voice.db',
      'books.db-journal',
      'chapters.db-journal',
      'sources.db-journal',
      'books.db-wal',
      'chapters.db-wal',
      'sources.db-wal',
      'books.db-shm',
      'chapters.db-shm',
      'sources.db-shm',
    ]) {
      final f = File(p.join(dir.path, name));
      if (await f.exists()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
  }
}
