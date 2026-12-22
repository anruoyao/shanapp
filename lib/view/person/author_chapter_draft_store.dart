import 'dart:convert';
import 'dart:math';

import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_session.dart';
import 'package:crypto/crypto.dart';

/// A private on-device copy of an unfinished author chapter.
///
/// New chapters are identified by a stable editor-session key, not their
/// mutable title. Changing a title therefore updates the same draft instead of
/// creating a second record.
class AuthorChapterDraft {
  const AuthorChapterDraft({
    required this.accountId,
    required this.bookId,
    required this.chapterId,
    required this.draftKey,
    required this.title,
    required this.content,
    required this.authorNote,
    required this.updatedAtMs,
    this.muted = false,
    this.serverId = 0,
    this.serverRevision = 0,
    this.syncedFingerprint = '',
  });

  final int accountId;
  final int bookId;
  final int chapterId;
  final String draftKey;
  final String title;
  final String content;
  final String authorNote;
  final int updatedAtMs;
  final bool muted;
  final int serverId;
  final int serverRevision;
  final String syncedFingerprint;

  static String newDraftKey() {
    final random = Random.secure();
    return List<String>.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      growable: false,
    ).join();
  }

  static String fingerprintFor(
    String title,
    String content,
    String note,
    bool muted,
  ) => sha256
      .convert(utf8.encode(jsonEncode([title, content, note, muted])))
      .toString();

  String get storageKey =>
      'author_chapter_draft_v1_${accountId}_${bookId}_${Uri.encodeComponent(draftKey)}';

  String get preview {
    final plain = content
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (plain.length <= 96) return plain;
    return '${plain.substring(0, 96)}…';
  }

  String get savedAtLabel {
    final date = DateTime.fromMillisecondsSinceEpoch(updatedAtMs).toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.month)}-${two(date.day)} ${two(date.hour)}:${two(date.minute)}';
  }

  AuthorChapterDraft copyWith({
    String? draftKey,
    String? title,
    String? content,
    String? authorNote,
    int? updatedAtMs,
    bool? muted,
    int? serverId,
    int? serverRevision,
    String? syncedFingerprint,
  }) => AuthorChapterDraft(
    accountId: accountId,
    bookId: bookId,
    chapterId: chapterId,
    draftKey: draftKey ?? this.draftKey,
    title: title ?? this.title,
    content: content ?? this.content,
    authorNote: authorNote ?? this.authorNote,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    muted: muted ?? this.muted,
    serverId: serverId ?? this.serverId,
    serverRevision: serverRevision ?? this.serverRevision,
    syncedFingerprint: syncedFingerprint ?? this.syncedFingerprint,
  );

  Map<String, Object?> toJson() => {
    'account_id': accountId,
    'book_id': bookId,
    'chapter_id': chapterId,
    'draft_key': draftKey,
    'title': title,
    'content': content,
    'author_note': authorNote,
    'updated_at_ms': updatedAtMs,
    'muted': muted,
    'server_id': serverId,
    'server_revision': serverRevision,
    'synced_fingerprint': syncedFingerprint,
  };

  static AuthorChapterDraft? tryParse(Map<String, dynamic> json) {
    final accountId = _int(json['account_id']);
    final bookId = _int(json['book_id']);
    final chapterId = _int(json['chapter_id']);
    final draftKey = json['draft_key'];
    final title = json['title'];
    final content = json['content'];
    final authorNote = json['author_note'];
    final updatedAtMs = _int(json['updated_at_ms']);
    if (accountId <= 0 ||
        bookId <= 0 ||
        chapterId < 0 ||
        draftKey is! String ||
        draftKey.isEmpty ||
        title is! String ||
        content is! String ||
        authorNote is! String ||
        updatedAtMs <= 0) {
      return null;
    }
    return AuthorChapterDraft(
      accountId: accountId,
      bookId: bookId,
      chapterId: chapterId,
      draftKey: draftKey,
      title: title,
      content: content,
      authorNote: authorNote,
      updatedAtMs: updatedAtMs,
      muted: json['muted'] == true,
      serverId: _int(json['server_id']),
      serverRevision: _int(json['server_revision']),
      syncedFingerprint: json['synced_fingerprint'] is String
          ? json['synced_fingerprint'] as String
          : '',
    );
  }

  static int _int(Object? value) =>
      value is int ? value : int.tryParse(value?.toString() ?? '') ?? 0;
}

class AuthorChapterDraftStore {
  const AuthorChapterDraftStore();

  /// Merge local recovery copies with account-owned cloud drafts. A concurrent
  /// edit is forked instead of silently replacing either device's content.
  Future<List<AuthorChapterDraft>> syncFor({
    required PlatformApi api,
    required PlatformAccount account,
    required int bookId,
    bool includeMuted = true,
  }) async {
    final localDrafts = await listFor(
      accountId: account.id,
      bookId: bookId,
      chapterId: 0,
    );
    final remoteDrafts = await api.authorChapterDrafts(account, bookId);
    final pending = <String, AuthorChapterDraft>{
      for (final draft in localDrafts) draft.draftKey: draft,
    };
    final merged = <AuthorChapterDraft>[];

    for (final remote in remoteDrafts) {
      final local = pending.remove(remote.createKey);
      if (local == null) {
        final cached = _fromRemote(remote);
        await save(cached);
        merged.add(cached);
        continue;
      }
      if (_sameContent(local, remote)) {
        final cached = _fromRemote(remote);
        await save(cached);
        merged.add(cached);
        continue;
      }

      final localWasSyncedAtThisRevision =
          local.serverRevision == remote.revision;
      final localIsDirty = _localIsDirty(local);
      if (localWasSyncedAtThisRevision) {
        if (!localIsDirty) {
          final cached = _fromRemote(remote);
          await save(cached);
          merged.add(cached);
          continue;
        }
        try {
          final uploaded = await _upload(api, account, local, remote.revision);
          await save(uploaded);
          merged.add(uploaded);
        } on PlatformApiException catch (error) {
          if (error.code != 409) {
            merged.add(local);
            continue;
          }
          merged.add(_fromRemote(remote));
          merged.add(await _forkAndUpload(api, account, local));
        }
        continue;
      }

      if (!localIsDirty) {
        final cached = _fromRemote(remote);
        await save(cached);
        merged.add(cached);
        continue;
      }
      // Revision mismatch means the cloud changed since this local copy was
      // last observed. Clock skew is irrelevant: retain both bodies.
      merged.add(_fromRemote(remote));
      merged.add(await _forkAndUpload(api, account, local));
    }

    for (var local in pending.values) {
      final original = local;
      if (local.serverRevision > 0 && !_localIsDirty(local)) {
        // This was only the local mirror of a cloud draft that was intentionally
        // deleted or cleared after successful chapter submission.
        await delete(local);
        continue;
      }
      if (!_validKey(local.draftKey)) {
        local = await _rekeyLocal(local);
      }
      if (local.serverRevision > 0) {
        // A changed copy whose cloud row was deleted is retained as a new draft.
        local = local.copyWith(
          draftKey: AuthorChapterDraft.newDraftKey(),
          serverId: 0,
          serverRevision: 0,
        );
      }
      try {
        local = await _upload(api, account, local, 0);
      } on PlatformApiException catch (error) {
        if (error.code == 409) {
          local = await _forkAndUpload(api, account, local);
        }
      }
      await save(local);
      if (original.storageKey != local.storageKey) await delete(original);
      merged.add(local);
    }

    merged.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return includeMuted
        ? merged
        : merged.where((draft) => !draft.muted).toList(growable: false);
  }

  Future<AuthorChapterDraft> _forkAndUpload(
    PlatformApi api,
    PlatformAccount account,
    AuthorChapterDraft draft,
  ) async {
    var fork = draft.copyWith(
      draftKey: AuthorChapterDraft.newDraftKey(),
      serverId: 0,
      serverRevision: 0,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    try {
      fork = await _upload(api, account, fork, 0);
    } on Object {
      // Preserve both local content and its new identity for a later retry.
    }
    await save(fork);
    if (draft.storageKey != fork.storageKey) await delete(draft);
    return fork;
  }

  Future<AuthorChapterDraft> _upload(
    PlatformApi api,
    PlatformAccount account,
    AuthorChapterDraft draft,
    int expectedRevision,
  ) async {
    final remote = await api.saveAuthorChapterDraft(
      account,
      bookId: draft.bookId,
      createKey: draft.draftKey,
      title: draft.title,
      content: draft.content,
      authorNote: draft.authorNote,
      muted: draft.muted,
      expectedRevision: expectedRevision,
    );
    return _fromRemote(remote);
  }

  Future<AuthorChapterDraft> _rekeyLocal(AuthorChapterDraft draft) async {
    final rekeyed = draft.copyWith(
      draftKey: AuthorChapterDraft.newDraftKey(),
      serverId: 0,
      serverRevision: 0,
    );
    await save(rekeyed);
    await delete(draft);
    return rekeyed;
  }

  AuthorChapterDraft _fromRemote(PlatformAuthorChapterDraft remote) =>
      AuthorChapterDraft(
        accountId: remote.accountId,
        bookId: remote.bookId,
        chapterId: 0,
        draftKey: remote.createKey,
        title: remote.title,
        content: remote.content,
        authorNote: remote.authorNote,
        updatedAtMs: remote.updatedAtMs,
        muted: remote.muted,
        serverId: remote.id,
        serverRevision: remote.revision,
        syncedFingerprint: _fingerprint(
          remote.title,
          remote.content,
          remote.authorNote,
          remote.muted,
        ),
      );

  bool _sameContent(
    AuthorChapterDraft local,
    PlatformAuthorChapterDraft remote,
  ) =>
      local.title == remote.title &&
      local.content == remote.content &&
      local.authorNote == remote.authorNote &&
      local.muted == remote.muted;

  bool _validKey(String value) => RegExp(r'^[a-f0-9]{32}$').hasMatch(value);

  bool _localIsDirty(AuthorChapterDraft draft) =>
      draft.syncedFingerprint.isEmpty ||
      draft.syncedFingerprint !=
          _fingerprint(
            draft.title,
            draft.content,
            draft.authorNote,
            draft.muted,
          );

  String _fingerprint(String title, String content, String note, bool muted) =>
      AuthorChapterDraft.fingerprintFor(title, content, note, muted);

  Future<List<AuthorChapterDraft>> listFor({
    required int accountId,
    required int bookId,
    required int chapterId,
    bool includeMuted = true,
  }) async {
    if (accountId <= 0 || bookId <= 0 || chapterId < 0) {
      return const <AuthorChapterDraft>[];
    }
    final prefix = 'author_chapter_draft_v1_${accountId}_${bookId}_';
    final drafts = <AuthorChapterDraft>[];
    for (final key in SpUtil.getKeys()) {
      if (!key.startsWith(prefix)) continue;
      try {
        final raw = SpUtil.getObject(key);
        if (raw == null) continue;
        final draft = AuthorChapterDraft.tryParse(raw);
        if (draft == null ||
            draft.accountId != accountId ||
            draft.bookId != bookId ||
            draft.chapterId != chapterId ||
            (!includeMuted && draft.muted)) {
          continue;
        }
        drafts.add(draft);
      } on FormatException {
        // Ignore a single malformed preference without hiding other drafts.
      }
    }
    drafts.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return drafts;
  }

  Future<void> save(AuthorChapterDraft draft) async {
    if (draft.accountId <= 0 ||
        draft.bookId <= 0 ||
        draft.draftKey.isEmpty ||
        draft.title.trim().isEmpty ||
        draft.content.trim().isEmpty) {
      throw ArgumentError('标题和正文均有内容后才能保存草稿');
    }
    final saved = await SpUtil.putObject(draft.storageKey, draft.toJson());
    if (!saved) throw StateError('本机草稿保存失败');
  }

  Future<void> delete(AuthorChapterDraft draft) async {
    final removed = await SpUtil.remove(draft.storageKey);
    if (!removed && SpUtil.haveKey(draft.storageKey)) {
      throw StateError('本机草稿清理失败');
    }
  }

  Future<void> setMuted(AuthorChapterDraft draft, bool muted) =>
      save(draft.copyWith(muted: muted, updatedAtMs: draft.updatedAtMs));
}
