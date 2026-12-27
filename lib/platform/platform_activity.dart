import 'dart:async';

import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_session.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Local routing keys, never part of the POST. Chapter IDs are globally unique.
typedef ActivityPage = ({String kind, int id});

class _Receipt {
  _Receipt(this.view, this.issued);
  final String view;
  final Duration issued;
  int sequence = 0;
  Duration? sent;
}

/// A successful GET can supply a receipt, but cannot by itself create a visit.
/// Only the rendered foreground surface can spend a receipt. No offline queue.
class PlatformActivity {
  PlatformActivity({Dio? transport, Duration Function()? clock})
    : _transport =
          transport ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 4),
              receiveTimeout: const Duration(seconds: 4),
              sendTimeout: const Duration(seconds: 4),
              followRedirects: false,
            ),
          ),
      _clock = clock ?? _monotonic();

  static final instance = PlatformActivity();
  static const supported = !kIsWeb;
  static Duration Function() _monotonic() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  static const _choice = 'shbook.activity.v1.consent';
  static const _guest = 'shbook.activity.v1.guest';
  static const _idle = Duration(minutes: 2);
  static const _life = Duration(hours: 4);
  static const _browseRoutes = {
    'home',
    'categories',
    'category/store',
    'books',
    'rank',
    'search',
    'catalog',
    'club/feed',
    'club/topic',
    'shelf/list',
  };
  static final _opaque = RegExp(r'^[a-zA-Z0-9_-]{55,512}$');
  final Dio _transport;
  final Duration Function() _clock;
  final _consent = ValueNotifier<bool?>(null);
  ValueListenable<bool?> get consent => _consent;
  final _receipts = <ActivityPage, _Receipt>{};
  bool _initialized = false;
  bool _foreground = true;
  int _generation = 0;
  String _visitor = '';
  CancelToken _cancel = CancelToken();
  Object? _owner;
  ActivityPage? _page;
  _Receipt? _current;
  Timer? _timer;
  Duration _lastTouch = Duration.zero;
  Duration _from = Duration.zero;

  bool get _enabled => _initialized && _consent.value == true && supported;

  // Called only after local preferences and the launch screen are ready.
  void initialize() {
    if (_initialized || !supported) return;
    _initialized = true;
    PlatformSession.changes.addListener(_newIdentity);
    try {
      final agreed = SpUtil.haveKey(_choice) ? SpUtil.getBool(_choice) : null;
      if (agreed == true && !PlatformSession.isLoggedIn) {
        final stored = SpUtil.getString(_guest);
        if (_opaque.hasMatch(stored)) _visitor = stored;
      } else {
        unawaited(_saveGuest(''));
      }
      _consent.value = agreed;
      _activate();
    } catch (_) {
      // A damaged preference is not consent.
      _consent.value = null;
    }
  }

  Future<bool> choose(bool enabled) async {
    if (!_initialized) return false;
    if (!enabled) {
      _consent.value = false;
      _newIdentity();
    }
    final revision = _generation;
    try {
      if (!await SpUtil.putBool(_choice, enabled)) return false;
      if (enabled && revision == _generation && _initialized) {
        _consent.value = true;
        _activate();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _saveGuest(String value) async {
    try {
      if (value.isEmpty) {
        await SpUtil.remove(_guest);
      } else {
        await SpUtil.putString(_guest, value);
      }
    } catch (_) {
      // In-memory visitor only. Never log headers or credentials.
    }
  }

  void _newIdentity() {
    _generation++;
    _cancel.cancel();
    _cancel = CancelToken();
    _stop(flush: false);
    _receipts.clear();
    _visitor = '';
    unawaited(_saveGuest(''));
    _activate();
  }

  /// Never use the reader's speculative chapter downloads or shared cache
  /// checks. Only the normal summary for the visible chapter can supply time.
  ({Map<String, String> headers, void Function(Headers, dynamic) accept})?
  prepare(String route, Map<String, dynamic>? query, String token) {
    if (!_enabled || !_foreground || token != PlatformSession.token) {
      return null;
    }
    final summary = route == 'chapter/paragraph-comments' && query?.length == 1;
    final browse = _browseRoutes.contains(route);
    if (!summary && route != 'book' && !browse) return null;
    if (browse &&
        ((query?['page'] ?? 1) != 1 ||
            query?['cursor'] != null ||
            query?['after'] != null ||
            query?['repost_after'] != null)) {
      return null;
    }
    final id = query?[summary ? 'chapter_id' : 'id'];
    if (!browse && (id is! int || id <= 0)) return null;
    final ActivityPage page = browse
        ? (kind: route, id: 0)
        : (kind: summary ? 'chapter' : 'book', id: id as int);
    // Tabs and preloaded catalog pages may perform simultaneous GETs. Let only
    // the visible tab request a browse ID, and reject late replies after leaving.
    if (browse && _page != page) return null;
    final revision = _generation;
    final visitor = _visitor;
    final owner = _owner;
    return (
      headers: _headers(),
      accept: (Headers headers, dynamic data) {
        if ((browse && (_page != page || _owner != owner || !_foreground)) ||
            data is! Map ||
            (summary && data['paragraphs'] is! List) ||
            (route == 'book' && '${data['id']}' != '$id')) {
          return;
        }
        _receive(page, revision, visitor, headers);
      },
    );
  }

  Map<String, String> _headers() => {
    'X-Shan-Activity': '1',
    if (_visitor.isNotEmpty && !PlatformSession.isLoggedIn)
      'X-Shan-Visitor': _visitor,
  };

  static String? _header(Headers headers, String name) {
    final values = headers[name];
    if (values == null ||
        values.length != 1 ||
        !_opaque.hasMatch(values.single)) {
      return null;
    }
    return values.single;
  }

  void _receive(
    ActivityPage target,
    int revision,
    String visitor,
    Headers headers,
  ) {
    if (!_enabled || revision != _generation || visitor != _visitor) return;
    final proof = _header(headers, 'X-Shan-View');
    if (proof == null) return;
    if (!PlatformSession.isLoggedIn) {
      final next = _header(headers, 'X-Shan-Visitor');
      if (next != null && next != _visitor) {
        _stop(flush: false);
        _receipts.clear();
        _visitor = next;
        unawaited(_saveGuest(next));
      }
      if (_visitor.isEmpty) return;
    }
    // A refresh of the same visible screen must not reset its sequence.
    if (_current != null && _page == target && _alive(_current!)) return;
    _receipts.remove(target);
    _receipts[target] = _Receipt(proof, _clock());
    while (_receipts.length > 32) {
      _receipts.remove(_receipts.keys.firstWhere((key) => key != _page));
    }
    if (_page == target && _foreground && _clock() - _lastTouch < _idle) {
      _begin();
    }
  }

  /// A non-content screen can be backed only by a local shelf. The lightweight
  /// server ping yields a zero-duration receipt, never a book/chapter hit.
  Future<void> _browse(ActivityPage page) async {
    final revision = _generation;
    final visitor = _visitor;
    final owner = _owner;
    try {
      final response = await _transport.get<Object?>(
        PlatformConfig.apiBase,
        queryParameters: const {'r': 'ping'},
        options: _options(),
        cancelToken: _cancel,
      );
      final json = response.data;
      if (owner != _owner ||
          page != _page ||
          !_foreground ||
          json is! Map ||
          json['code'] != 0 ||
          json['data'] is! Map ||
          json['data']['name'] != 'shbook-app-api') {
        return;
      }
      _receive(page, revision, visitor, response.headers);
    } catch (_) {
      /* Optional; no retries, logging or user-facing errors. */
    }
  }

  Options _options() => Options(
    followRedirects: false,
    contentType: Headers.jsonContentType,
    headers: {
      ..._headers(),
      if (PlatformSession.isLoggedIn)
        'Authorization': 'Bearer ${PlatformSession.token}',
    },
  );

  bool _alive(_Receipt proof) =>
      _clock() - proof.issued < _life && proof.sequence < 10000;

  void show(Object owner, ActivityPage? target) {
    if (_owner == owner && _page == target) return;
    // Automatic chapter transitions aren't user input. Do not keep a reader
    // alive indefinitely when unattended, even if the next page has loaded.
    final newScreen =
        _owner != owner ||
        (target != null && target.id == 0 && _page != target);
    _stop();
    _owner = owner;
    _page = target;
    _activate(resetIdle: newScreen);
  }

  void hide(Object owner) {
    if (owner != _owner) return;
    _stop();
    _owner = null;
    _page = null;
  }

  void foreground(bool visible) {
    if (visible == _foreground) return;
    if (!visible) _stop();
    _foreground = visible;
    if (visible) _activate();
  }

  void touch() {
    if (!_enabled || !_foreground) return;
    final now = _clock();
    final wasIdle = now - _lastTouch >= _idle;
    _lastTouch = now;
    if (wasIdle || (_current == null && _receipts[_page] != null)) {
      _stop(flush: false);
      _activate();
    }
  }

  void _activate({bool resetIdle = true}) {
    final page = _page;
    if (!_enabled || !_foreground) return;
    if (resetIdle) _lastTouch = _clock();
    if (page == null || _clock() - _lastTouch >= _idle) return;
    final receipt = _receipts[page];
    if (receipt != null && _alive(receipt)) {
      _begin();
    } else if (page.id == 0) {
      _timer?.cancel();
      _timer = Timer(
        const Duration(milliseconds: 600),
        () => unawaited(_browse(page)),
      );
    }
  }

  void _begin() {
    final receipt = _receipts[_page];
    if (receipt == null || receipt == _current) return;
    _current = receipt;
    _from = _clock();
    if (receipt.sent == null || (_from - receipt.sent!).inSeconds >= 5) {
      _send(receipt, 0);
    }
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _beat(receipt));
  }

  // Real timers commonly fire a few milliseconds after their deadline. End
  // the final interval at the idle boundary rather than losing a whole beat.
  int _visibleSeconds(Duration now) {
    final deadline = _lastTouch + _idle;
    final end = now < deadline ? now : deadline;
    return (end - _from).inSeconds.clamp(0, 30);
  }

  void _beat(_Receipt receipt) {
    final now = _clock();
    if (receipt != _current) return;
    if (!_alive(receipt) || now - _from > const Duration(seconds: 45)) {
      _stop(flush: false);
      return;
    }
    final elapsed = _visibleSeconds(now);
    _from = now;
    if (elapsed >= 5) _send(receipt, _page?.kind == 'chapter' ? elapsed : 0);
    if (now - _lastTouch >= _idle) _stop(flush: false);
  }

  void _stop({bool flush = true}) {
    _timer?.cancel();
    final receipt = _current;
    _current = null;
    if (flush &&
        receipt != null &&
        _page?.kind == 'chapter' &&
        _alive(receipt)) {
      final now = _clock();
      final elapsed = _visibleSeconds(now);
      if (elapsed >= 5 && now - _from <= const Duration(seconds: 45)) {
        _send(receipt, elapsed);
      }
    }
  }

  void _send(_Receipt receipt, int seconds) {
    if (!_enabled || !_foreground) return;
    receipt.sent = _clock();
    final sequence = ++receipt.sequence;
    unawaited(_post(receipt, sequence, seconds));
  }

  Future<void> _post(_Receipt receipt, int seq, int seconds) async {
    try {
      await _transport.post<Object?>(
        PlatformConfig.apiBase,
        queryParameters: const {'r': 'activity'},
        data: {'view': receipt.view, 'seq': seq, 'seconds': seconds},
        options: _options(),
        cancelToken: _cancel,
      );
    } catch (_) {
      // Do not credit a gap after an unreachable server.
      if (_current == receipt && seq == receipt.sequence) _from = _clock();
    }
  }

  void dispose() {
    PlatformSession.changes.removeListener(_newIdentity);
    _initialized = false;
    _stop(flush: false);
    _cancel.cancel();
    _transport.close(force: true);
    _consent.dispose();
  }
}
