import 'dart:async';

import 'package:book/common/app_log.dart';
import 'package:book/common/local_store.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/event/event.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/reader/novel_content_repository.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final readerBookRepositoryProvider = Provider<BookRepository>(
  (ref) => BookRepository.instance,
);

/// Stores device history separately from each signed-in account's anchors.
class PlatformReaderProgressStore extends ReaderProgressStore {
  PlatformReaderProgressStore({
    required this.source,
    BookRepository? books,
    PlatformApi? api,
    this.onSaved,
    this.canSave,
  }) : _books = books ?? BookRepository.instance,
       _api = api ?? PlatformApi.instance;

  final PlatformBookSource source;
  final BookRepository _books;
  final PlatformApi _api;
  final void Function(UpdateBookProcess progress)? onSaved;
  final bool Function()? canSave;
  Future<void> _pending = Future<void>.value();
  Object? _saveError;
  bool _loaded = false;
  bool _hasEnteredBody = false;
  bool _unmappedCloudChapter = false;
  PlatformAccount? _owner;
  _AccountProgress? _cloud;
  ({int chapterId, int offset})? _lastPosition;
  bool enabled = true;

  static int? _platformId(String key) {
    if (!key.startsWith(PlatformConfig.bookIdPrefix)) return null;
    final id = PlatformConfig.bookIdOf(key);
    return id != null && id > 0 && PlatformConfig.bookKey(id) == key
        ? id
        : null;
  }

  static String keyFor(Object bookId) =>
      'reader_v2:progress:${Uri.encodeComponent(bookId.toString())}';
  static String accountKeyFor(Object bookId, int owner) =>
      'reader_v2:account:$owner:${Uri.encodeComponent(bookId.toString())}';
  static String pendingKeyFor(Object bookId, int owner) =>
      'reader_v2:account-pending:$owner:${Uri.encodeComponent(bookId.toString())}';
  static String importDecisionKeyFor(Object bookId, int owner) =>
      'reader_v2:account-imported:$owner:${Uri.encodeComponent(bookId.toString())}';
  static String tombstoneKeyFor(Object bookId, int owner) =>
      'reader_v2:account-deleted:$owner:${Uri.encodeComponent(bookId.toString())}';
  static String cachedTitleKeyFor(Object bookId, int owner) =>
      '${accountKeyFor(bookId, owner)}:title';

  static Map<String, dynamic>? _read(String key) {
    try {
      return SpUtil.getObject(key);
    } on Object catch (error) {
      AppLog.w('Reader', 'invalid local progress anchor', error: error);
      return null;
    }
  }

  static PlatformReadingProgress? cachedAccountProgress(
    String bookId,
    int owner,
  ) {
    final id = _platformId(bookId);
    if (id == null) return null;
    final progress = PlatformReadingProgress.tryParse(
      _read(accountKeyFor(bookId, owner)),
      id,
    );
    final queued = PlatformReadingProgress.tryParse(
      _read(pendingKeyFor(bookId, owner)),
      id,
    );
    final newest =
        queued != null && queued.updatedAt > (progress?.updatedAt ?? -1)
        ? queued
        : progress;
    final deletedAt = SpUtil.getInt(
      tombstoneKeyFor(bookId, owner),
      defValue: -1,
    );
    return newest != null && newest.updatedAt > deletedAt ? newest : null;
  }

  static String cachedAccountChapter(String bookId, int owner) =>
      SpUtil.getString(cachedTitleKeyFor(bookId, owner));

  static Future<PlatformReadingProgress?> refreshAccountProgress(
    String bookId, {
    PlatformApi? api,
  }) async {
    final owner = PlatformSession.account;
    final id = _platformId(bookId);
    if (owner == null || id == null) return null;
    return _AccountProgress(
      bookId,
      id,
      owner,
      api ?? PlatformApi.instance,
    ).refresh();
  }

  static bool hasCachedProgress(String bookId, {Book? book}) {
    final owner = PlatformSession.account;
    if (owner != null && _platformId(bookId) != null) {
      final saved = cachedAccountProgress(bookId, owner.id);
      return saved != null && saved.chapterId > 0;
    }
    final guest = _read(keyFor(bookId));
    if (guest?['isTitlePage'] == true) return false;
    return guest?['chapterId'] is String ||
        guest?['chapterIndex'] is int ||
        (book?.hasReadingProgress ?? false);
  }

  static Future<bool> hasProgress(
    String bookId, {
    PlatformApi? api,
    BookRepository? books,
  }) async {
    if (PlatformSession.account != null && _platformId(bookId) != null) {
      final saved = await refreshAccountProgress(bookId, api: api);
      return saved != null && saved.chapterId > 0;
    }
    try {
      final book = await books?.getById(bookId);
      return hasCachedProgress(bookId, book: book);
    } on Object catch (error) {
      AppLog.w('Reader', 'local progress lookup unavailable', error: error);
      return hasCachedProgress(bookId);
    }
  }

  @override
  Future<ReadingPosition?> load(Object bookId) async {
    if (bookId.toString() != source.book.id || source.chapters.isEmpty) {
      return null;
    }
    final id = _platformId(source.book.id);
    _owner = id == null ? null : PlatformSession.account;
    _hasEnteredBody = false;
    _unmappedCloudChapter = false;
    _lastPosition = null;
    if (_owner case final owner? when id != null) {
      final cloud = _cloud = _AccountProgress(
        source.book.id,
        id,
        owner,
        _api,
        titleFor: _chapterTitle,
      );
      final saved = await cloud.refresh();
      _loaded = true;
      if (saved == null || !cloud.isCurrent) return null;
      _lastPosition = (chapterId: saved.chapterId, offset: saved.offset);
      if (saved.chapterId == 0) {
        return const ReadingPosition(chapterIndex: 0, isTitlePage: true);
      }
      final index = source.chapters.indexWhere(
        (chapter) =>
            chapter.id ==
            PlatformConfig.chapterKey(source.book.id, saved.chapterId),
      );
      if (index < 0) {
        _unmappedCloudChapter = true;
        return const ReadingPosition(chapterIndex: 0, isTitlePage: true);
      }
      _hasEnteredBody = true;
      onSaved?.call(
        UpdateBookProcess(
          source.book.id,
          index,
          0,
          chapterName: source.chapters[index].title,
        ),
      );
      return ReadingPosition(chapterIndex: index, charOffset: saved.offset);
    }
    _cloud = null;
    // On upgrade, reuse the old SQLite progress if it has a meaningful chapter;
    // page number was never a character offset. New guest saves are more exact.
    Book local = source.book;
    try {
      local = await _books.getById(local.id) ?? local;
    } on Object catch (error) {
      AppLog.w('Reader', 'local progress lookup unavailable', error: error);
    }
    var chapterIndex = local.chapterIndex;
    var charOffset = 0;
    var hasProgress = local.hasReadingProgress;
    var legacy = true;
    try {
      final data = SpUtil.getObject(keyFor(bookId));
      if (data?['isTitlePage'] == true) {
        _loaded = true;
        return const ReadingPosition(chapterIndex: 0, isTitlePage: true);
      }
      if (data != null) {
        final savedId = data['chapterId'];
        final savedIndex = (data['chapterIndex'] as num?)?.toInt();
        hasProgress |= savedId is String || savedIndex != null;
        final mapped = source.chapters.indexWhere((c) => c.id == savedId);
        chapterIndex = mapped >= 0 ? mapped : savedIndex ?? chapterIndex;
        if (mapped >= 0) {
          charOffset = (data['charOffset'] as num?)?.toInt() ?? 0;
          legacy = data['canonical'] != true;
        }
      }
    } on Object catch (error) {
      AppLog.w(
        'Reader',
        'invalid progress anchor; using shelf chapter',
        error: error,
      );
    }
    _loaded = true;
    if (!hasProgress) return null;
    _hasEnteredBody = true;
    return ReadingPosition(
      chapterIndex: chapterIndex.clamp(0, source.chapters.length - 1),
      charOffset: charOffset < 0 ? 0 : charOffset,
      isLegacyOffset: legacy,
    );
  }

  String? _chapterTitle(int chapterId) {
    if (chapterId == 0) return '扉页';
    final key = PlatformConfig.chapterKey(source.book.id, chapterId);
    return source.chapters
        .where((chapter) => chapter.id == key)
        .firstOrNull
        ?.title;
  }

  @override
  Future<void> save(Object bookId, ReadingPosition position) {
    if (!enabled ||
        !_loaded ||
        canSave?.call() == false ||
        bookId.toString() != source.book.id ||
        position.isLegacyOffset) {
      return Future<void>.value();
    }
    final index = position.chapterIndex;
    if (index < 0 || index >= source.chapters.length) {
      return Future<void>.value();
    }
    final chapter = source.chapters[index];
    final titlePage = position.isTitlePage;
    final offset = titlePage || position.charOffset < 0
        ? 0
        : position.charOffset;
    final book = source.book;
    final cloud = _cloud;
    final write = _pending.then((_) async {
      if (!enabled || (cloud != null && !cloud.isCurrent)) return;
      if (titlePage && (!_hasEnteredBody || _unmappedCloudChapter)) return;
      if (!titlePage) {
        _hasEnteredBody = true;
        _unmappedCloudChapter = false;
      }
      final title = titlePage ? '扉页' : chapter.title;
      if (cloud != null) {
        final chapterId = titlePage ? 0 : int.tryParse(chapter.url);
        if (chapterId == null || (!titlePage && chapterId <= 0)) return;
        final anchor = (chapterId: chapterId, offset: offset);
        if (anchor == _lastPosition) return;
        await cloud.saveLocal(chapterId, offset, title);
        _lastPosition = anchor;
      } else {
        if (!titlePage) await _books.ensureExists(book);
        await _checkWrite(
          SpUtil.putObject(
            keyFor(bookId),
            titlePage
                ? {'isTitlePage': true, 'canonical': true}
                : {
                    'chapterId': chapter.id,
                    'chapterIndex': index,
                    'charOffset': offset,
                    'canonical': true,
                  },
          ),
        );
        if (!titlePage) {
          await _books.saveProgress(
            bookId: book.id,
            chapterIndex: index,
            pageIndex: 0,
            readingChapter: title,
          );
          book
            ..chapterIndex = index
            ..pageIndex = 0
            ..scrollOffset = 0
            ..readingChapter = title;
        }
      }
      _saveError = null;
      if (PlatformSession.account == _owner) {
        onSaved?.call(
          UpdateBookProcess(
            book.id,
            index,
            0,
            chapterName: titlePage ? '' : title,
          ),
        );
      }
    });
    _pending = write.catchError((Object error, StackTrace stack) {
      _saveError = error;
      AppLog.e(
        'Reader',
        'progress save failed',
        error: error,
        stackTrace: stack,
      );
    });
    return _pending;
  }

  Future<void> flush() async {
    await _pending;
    final error = _saveError;
    if (error != null) throw StateError('阅读位置保存失败：$error');
  }

  /// Give the latest position a chance to reach another device before closing.
  /// The durable queue remains available when the network is slow or offline.
  Future<void> syncBeforeClosing() async {
    final cloud = _cloud;
    if (cloud == null) return;
    try {
      await cloud._upload().timeout(const Duration(seconds: 1));
    } on TimeoutException {
      // An upload can continue after the reader closes.
    }
  }
}

Future<void> _checkWrite(Future<bool> write) async {
  if (!await write) throw StateError('无法保存阅读位置');
}

/// The same account/book can be open in detail, shelf and reader at once.
/// Network I/O runs outside the shared queue; only local mutations serialize.
class _AccountProgress {
  _AccountProgress(this.key, this.id, this.account, this.api, {this.titleFor});

  final String key;
  final int id;
  final PlatformAccount account;
  final PlatformApi api;
  final String? Function(int)? titleFor;
  static const _networkBudget = Duration(seconds: 3);
  static final _localQueues = <String, Future<void>>{};
  static final _uploads = <String, Future<void>>{};
  static final _retries = <String, Timer>{};

  String get _cacheKey =>
      PlatformReaderProgressStore.accountKeyFor(key, account.id);
  String get _pendingKey =>
      PlatformReaderProgressStore.pendingKeyFor(key, account.id);
  String get _titleKey =>
      PlatformReaderProgressStore.cachedTitleKeyFor(key, account.id);
  String get _deleteKey =>
      PlatformReaderProgressStore.tombstoneKeyFor(key, account.id);
  int get _deletedAt => SpUtil.getInt(_deleteKey, defValue: -1);
  bool get isCurrent => PlatformSession.account == account;

  PlatformReadingProgress? _read(String key) =>
      PlatformReadingProgress.tryParse(
        PlatformReaderProgressStore._read(key),
        id,
      );

  PlatformReadingProgress? get _cached =>
      PlatformReaderProgressStore.cachedAccountProgress(key, account.id);

  Future<void> _local(Future<void> Function() action) {
    final previous = _localQueues[_cacheKey] ?? Future<void>.value();
    final task = previous.then((_) => action());
    final tail = task.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _localQueues[_cacheKey] = tail;
    unawaited(
      tail.then((_) {
        if (identical(_localQueues[_cacheKey], tail)) {
          _localQueues.remove(_cacheKey);
        }
      }),
    );
    return task;
  }

  Future<PlatformReadingProgress?> refresh() async {
    try {
      await _fetch();
      if (isCurrent) await _upload().timeout(_networkBudget);
    } on Object catch (error) {
      AppLog.w(
        'Reader',
        'cloud progress unavailable; using local',
        error: error,
      );
      _scheduleRetry();
    }
    if (!isCurrent) return null;
    final cached = _cached;
    final title = cached == null ? null : titleFor?.call(cached.chapterId);
    if (cached != null &&
        title != null &&
        SpUtil.getString(_titleKey) != title) {
      try {
        await _local(() async {
          if (isCurrent && _cached?.chapterId == cached.chapterId) {
            await _checkWrite(SpUtil.putString(_titleKey, title));
          }
        });
      } on Object catch (error) {
        AppLog.w('Reader', 'cached chapter title unavailable', error: error);
      }
    }
    return isCurrent ? _cached : null;
  }

  Future<void> _fetch() async {
    final result = await api
        .readingProgress(id, account: account)
        .timeout(_networkBudget);
    await _reconcile(result);
  }

  Future<void> saveLocal(int chapterId, int offset, String title) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _local(() async {
      if (!isCurrent) return;
      final previous = _cached?.updatedAt ?? -1;
      final newest = previous > _deletedAt ? previous : _deletedAt;
      final progress = PlatformReadingProgress(
        bookId: id,
        chapterId: chapterId,
        offset: offset,
        updatedAt: now > newest ? now : newest + 1,
      );
      await _checkWrite(SpUtil.putObject(_pendingKey, progress.toJson()));
      await _checkWrite(SpUtil.putObject(_cacheKey, progress.toJson()));
      await _checkWrite(SpUtil.putString(_titleKey, title));
    });
    if (isCurrent) unawaited(_upload());
  }

  Future<void> _reconcile(PlatformReadingProgressResult result) =>
      _local(() async {
        if (!isCurrent) return;
        final deletedAt = result.deletedAt;
        if (deletedAt != null && deletedAt > _deletedAt) {
          await _checkWrite(SpUtil.putInt(_deleteKey, deletedAt));
          await _checkWrite(
            SpUtil.putInt(
              PlatformReaderProgressStore.importDecisionKeyFor(key, account.id),
              1,
            ),
          );
        }
        final cutoff = _deletedAt;
        final cached = _read(_cacheKey);
        final pending = _read(_pendingKey);
        final remote = result.progress;
        final queuedIsNewer =
            pending != null &&
            pending.updatedAt > cutoff &&
            pending.updatedAt > (remote?.updatedAt ?? -1);
        final candidate = queuedIsNewer ? pending : remote;
        if (candidate != null &&
            candidate.updatedAt > cutoff &&
            candidate.updatedAt >= (cached?.updatedAt ?? -1)) {
          final title =
              titleFor?.call(candidate.chapterId) ??
              (candidate.chapterId == 0 ? '扉页' : null);
          await _checkWrite(SpUtil.putObject(_cacheKey, candidate.toJson()));
          if (title != null) {
            await _checkWrite(SpUtil.putString(_titleKey, title));
          } else if (cached?.chapterId != candidate.chapterId) {
            await SpUtil.remove(_titleKey);
          }
        } else if (cached != null && cached.updatedAt <= cutoff) {
          await SpUtil.remove(_cacheKey);
          await SpUtil.remove(_titleKey);
        }
        if (pending != null &&
            (pending.updatedAt <= cutoff ||
                (remote != null && pending.updatedAt <= remote.updatedAt))) {
          await SpUtil.remove(_pendingKey);
        }
      });

  Future<void> _upload() {
    if (!isCurrent) return Future<void>.value();
    final running = _uploads[_cacheKey];
    if (running != null) return running;
    _retries.remove(_cacheKey)?.cancel();
    final task = _drain().whenComplete(() {
      _uploads.remove(_cacheKey);
    });
    _uploads[_cacheKey] = task;
    return task;
  }

  Future<void> _drain() async {
    while (isCurrent) {
      final pending = _read(_pendingKey);
      if (pending == null) return;
      if (pending.updatedAt <= _deletedAt) {
        await _reconcile(const PlatformReadingProgressResult());
        return;
      }
      try {
        final result = await api
            .saveReadingProgress(pending, account: account)
            .timeout(_networkBudget);
        await _reconcile(result);
        if (_read(_pendingKey)?.updatedAt == pending.updatedAt) {
          _scheduleRetry();
          return;
        }
      } on Object catch (error) {
        AppLog.w('Reader', 'progress upload failed', error: error);
        if (!isCurrent) return;
        if (error is PlatformApiException &&
            (error.code == 400 ||
                (error.code == 404 && error.message != '接口不存在'))) {
          try {
            await _local(() async {
              if (!isCurrent ||
                  _read(_pendingKey)?.updatedAt != pending.updatedAt) {
                return;
              }
              await SpUtil.remove(_pendingKey);
              if (_read(_cacheKey)?.updatedAt == pending.updatedAt) {
                await SpUtil.remove(_cacheKey);
                await SpUtil.remove(_titleKey);
              }
            });
            if (isCurrent) await _fetch();
            continue;
          } on Object catch (refreshError) {
            AppLog.w('Reader', 'progress refresh failed', error: refreshError);
          }
        }
        if (error is! PlatformApiException || !error.unauthorized) {
          _scheduleRetry();
        }
        return;
      }
    }
  }

  void _scheduleRetry() {
    if (!isCurrent ||
        _read(_pendingKey) == null ||
        _retries.containsKey(_cacheKey)) {
      return;
    }
    final retry = _AccountProgress(key, id, account, api);
    final cacheKey = _cacheKey;
    _retries[cacheKey] = Timer(const Duration(seconds: 30), () {
      _retries.remove(cacheKey);
      if (retry.isCurrent) unawaited(retry.refresh());
    });
  }
}
