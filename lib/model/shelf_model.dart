import 'dart:async';

import 'package:book/common/app_log.dart';
import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/event/event.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/foundation.dart';

class ShelfModel with ChangeNotifier {
  ShelfModel({BookRepository? books, PlatformApi? api})
    : _books = books ?? BookRepository.instance,
      _api = api ?? PlatformApi.instance;

  final BookRepository _books;
  final PlatformApi _api;
  final _picks = <String>{};
  Future<void> _localQueue = Future.value();
  Future<void>? _syncing;
  bool _syncAgain = false;
  bool _disposed = false;
  Timer? _retry;
  int? _loadedOwner;
  PlatformAccount? _cloudAccount;
  String? _syncIssue;

  List<Book> shelf = [];
  bool cover = SpUtil.getBool(PrefsKeys.coverGrid, defValue: true);
  bool syncing = false;
  bool synced = false;
  bool needsSignIn = false;

  bool get shelfLoaded => _loadedOwner == _owner;
  String? get syncIssue => _syncIssue;
  int get _owner => PlatformSession.account?.id ?? 0;

  bool inShelf(Object? id) => shelf.any((book) => book.id == id);
  bool isOnShelf(String id) => inShelf(id);

  Future<T> _local<T>(Future<T> Function() action) {
    final result = _localQueue.then((_) => action());
    _localQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _readShelf(int owner) async {
    if (_disposed || owner != _owner) return;
    if (_loadedOwner != owner) {
      shelf = [];
      _picks.clear();
      _notify();
      if (owner > 0) await _books.moveGuestShelfTo(owner);
    }
    final books = await _books.getShelf(owner);
    if (_disposed || owner != _owner) return;
    for (final book in books) {
      if (_usesAccountProgress(book, owner)) _applyAccountProgress(book, owner);
    }
    _loadedOwner = owner;
    shelf = books;
    final ids = books.map((book) => book.id).toSet();
    _picks.retainAll(ids);
    _notify();
  }

  Future<void> refreshShelf() async {
    final owner = _owner;
    try {
      await _local(() => _readShelf(owner));
    } on Object catch (error) {
      AppLog.w('Shelf', 'local shelf read failed', error: error);
      _syncIssue = '无法读取本机书架，请重试';
      _notify();
      return;
    }
    if (!_disposed && owner == _owner) unawaited(syncShelf());
  }

  /// Upload local changes, then replace the synced portion with a full snapshot.
  Future<void> syncShelf() {
    _retry?.cancel();
    _retry = null;
    final account = PlatformSession.account;
    if (_cloudAccount != account) {
      _cloudAccount = account;
      syncing = false;
      synced = false;
      needsSignIn = false;
      _syncIssue = null;
      _notify();
    }
    if (account == null || _disposed) return Future.value();
    final existing = _syncing;
    if (existing != null) {
      _syncAgain = true;
      return existing;
    }
    return _syncing = _runSync().whenComplete(() => _syncing = null);
  }

  bool _isCurrent(PlatformAccount account) =>
      !_disposed && PlatformSession.account == account;

  Future<void> _runSync() async {
    // Yield so _syncing is assigned before any sync listeners are notified.
    await Future<void>.value();
    do {
      _syncAgain = false;
      final account = PlatformSession.account;
      if (account == null || _disposed) return;
      syncing = true;
      _syncIssue = null;
      needsSignIn = false;
      _notify();
      try {
        final pending = await _books.pendingShelfChanges(account.id);
        var hasUnavailable = false;
        for (var start = 0; start < pending.length; start += 100) {
          if (!_isCurrent(account)) break;
          final batch = pending.skip(start).take(100).toList();
          final unavailable = await _api.pushShelfChanges(account, [
            for (final change in batch)
              (
                bookId: PlatformConfig.bookIdOf(change.bookId)!,
                present: change.present,
              ),
          ]);
          await _books.acknowledgeShelfChanges(account.id, [
            for (final change in batch)
              if (!unavailable.contains(PlatformConfig.bookIdOf(change.bookId)))
                change,
          ]);
          hasUnavailable |= unavailable.isNotEmpty;
        }
        if (!_isCurrent(account)) continue;
        final remote = await _api.cloudShelf(account);
        await _local(() async {
          if (!_isCurrent(account)) return;
          await _books.applyCloudShelf(account.id, remote);
          await _readShelf(account.id);
        });
        if (_isCurrent(account)) {
          synced = !hasUnavailable;
          if (hasUnavailable) _syncIssue = '部分作品暂无法同步，已保存在本机';
          _retry?.cancel();
          _retry = null;
        }
      } on PlatformApiException catch (error) {
        if (_isCurrent(account)) {
          needsSignIn = error.unauthorized;
          _syncIssue = needsSignIn ? '登录已过期，请重新登录' : error.message;
          synced = false;
          if (error.code == -1) {
            _retry?.cancel();
            _retry = Timer(const Duration(seconds: 30), () {
              if (_isCurrent(account)) unawaited(syncShelf());
            });
          }
        }
      } on Object catch (error) {
        AppLog.w('Shelf', 'cloud sync failed', error: error);
        if (_isCurrent(account)) {
          _syncIssue = '云书架同步失败，请重试';
          synced = false;
        }
      } finally {
        if (_isCurrent(account)) {
          syncing = false;
          _notify();
        }
      }
    } while (_syncAgain);
  }

  bool _usesAccountProgress(Book book, int owner) =>
      owner > 0 && book.sourceUrl == PlatformConfig.sourceUrl;

  void _applyAccountProgress(Book book, int owner) {
    final position = PlatformReaderProgressStore.cachedAccountProgress(
      book.id,
      owner,
    );
    book
      ..chapterIndex = 0
      ..pageIndex = 0
      ..scrollOffset = 0
      ..readingChapter = position != null && position.chapterId > 0
          ? PlatformReaderProgressStore.cachedAccountChapter(book.id, owner)
          : '';
  }

  /// Reading history is stored separately from shelf membership.
  void updReadBookProcess(UpdateBookProcess progress) {
    final owner = _owner;
    if (_loadedOwner != null && !shelfLoaded) return;
    for (final book in shelf) {
      if (book.id != progress.bookId) continue;
      if (_usesAccountProgress(book, owner)) {
        _applyAccountProgress(book, owner);
      } else {
        book.chapterIndex = progress.cur;
        book.pageIndex = progress.index;
        if (progress.chapterName.isNotEmpty) {
          book.readingChapter = progress.chapterName;
        }
      }
      _notify();
      break;
    }
  }

  void initPicks() => _picks.clear();

  bool get pickAllFlag => shelf.isNotEmpty && _picks.length == shelf.length;
  bool picks(int i) => _picks.contains(shelf[i].id);
  bool hasPick() => _picks.isNotEmpty;

  void pickAll() {
    if (pickAllFlag) {
      _picks.clear();
    } else {
      _picks.addAll(shelf.map((book) => book.id));
    }
    _notify();
  }

  void changePick(String id) {
    if (!isOnShelf(id)) return;
    if (!_picks.remove(id)) _picks.add(id);
    _notify();
  }

  Future<void> removePicks() async {
    final selected = shelf.where((book) => _picks.contains(book.id)).toList();
    if (selected.isNotEmpty) await _saveShelfChange(selected, present: false);
  }

  void toggleModel() {
    cover = !cover;
    SpUtil.putBool(PrefsKeys.coverGrid, cover);
    _notify();
  }

  Future<void> sort(String id) async {
    final owner = _owner;
    try {
      await _local(() async {
        if (owner != _owner || _disposed) return;
        final book = shelf.where((book) => book.id == id).firstOrNull;
        if (book == null) return;
        await _books.touchShelfBook(owner, book);
        await _books.setHasUpdate(id, 0);
        await _readShelf(owner);
      });
    } on Object catch (error) {
      AppLog.w('Shelf', 'shelf sort failed', error: error);
    }
  }

  Future<void> dropAccountOut() async {
    await Future.wait([
      SpUtil.remove(PrefsKeys.username),
      SpUtil.remove(PrefsKeys.auth),
      SpUtil.remove(PrefsKeys.email),
    ]);
    await refreshShelf();
    if (!_disposed) BotToast.showText(text: '已退出登录');
  }

  Future<void> modifyShelf(Book book) =>
      _saveShelfChange([book], present: !isOnShelf(book.id));

  Future<void> addBook(Book book) => _saveShelfChange([book], present: true);

  Future<void> removeBook(Book book) =>
      _saveShelfChange([book], present: false);

  Future<void> _saveShelfChange(
    List<Book> books, {
    required bool present,
  }) async {
    final owner = _owner;
    try {
      await _local(() async {
        if (owner != _owner || _disposed) return;
        if (_loadedOwner != owner) await _readShelf(owner);
        if (owner != _owner || _disposed) return;
        if (present) {
          await _books.addToShelf(owner, books.single);
        } else {
          await _books.removeFromShelf(owner, books);
        }
        await _readShelf(owner);
      });
      if (owner != _owner || _disposed) return;
      BotToast.showText(text: present ? '已添加到书架' : '已移出书架');
      unawaited(syncShelf());
    } on Object catch (error) {
      AppLog.w('Shelf', 'local shelf update failed', error: error);
      if (!_disposed) BotToast.showText(text: '书架修改失败，请重试');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    super.dispose();
  }
}
