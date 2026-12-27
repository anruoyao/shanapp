import 'package:book/common/local_store.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/chapter_toc_entry.dart';
import 'package:book/model/shelf_model.dart';
import 'package:book/platform/platform_activity.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/reader/novel_content_repository.dart';
import 'package:book/reader/platform_reader_progress_store.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/book/read_book.dart';
import 'package:book/view/system/activity_choice.dart';
import 'package:book/view/system/activity_surface.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart' as reader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _first = (kind: 'chapter', id: 101);
const _second = (kind: 'chapter', id: 102);
const _guestKey = 'shbook.activity.v1.guest';
String _opaque(String prefix) => prefix.padRight(96, 'v');

// Dio dispatches interceptors using zero-delay events in the widget-test clock.
Future<void> _dispatch(WidgetTester t, Future<void> request) async {
  await t.pump(Duration.zero);
  await t.pump(Duration.zero);
  await request;
}

// Both Dio clients terminate locally. No network, real sign-in or remote books.
class _Fixture {
  _Fixture(WidgetTester tester) {
    final epoch = tester.binding.clock.now();
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: _respond));
    activity = PlatformActivity(
      transport: dio,
      clock: () => tester.binding.clock.now().difference(epoch),
    )..initialize();
    api = PlatformApi(dio: dio, activity: activity);
    addTearDown(activity.dispose);
  }

  late final PlatformActivity activity;
  late final PlatformApi api;
  final requests = <RequestOptions>[];
  final posts = <RequestOptions>[];
  bool offline = false;
  bool supported = true;
  List<int> get seconds => [
    for (final post in posts) post.data['seconds'] as int,
  ];
  List<String> get views => [
    for (final post in posts) post.data['view'] as String,
  ];

  void _respond(RequestOptions request, RequestInterceptorHandler handler) {
    requests.add(request);
    final query = request.queryParameters;
    final route = query['r'];
    final chapter = query['chapter_id'];
    if (route == 'activity') posts.add(request);
    if (offline) {
      handler.reject(
        DioException(
          requestOptions: request,
          type: DioExceptionType.connectionError,
        ),
      );
      return;
    }
    final permitted =
        supported &&
        request.headers['X-Shan-Activity'] == '1' &&
        request.method == 'GET' &&
        chapter != 401;
    handler.resolve(
      Response<Object?>(
        requestOptions: request,
        statusCode: 200,
        headers: Headers.fromMap({
          if (permitted) 'x-shan-view': [_opaque('${chapter ?? route}')],
          if (permitted &&
              !request.headers.containsKey('Authorization') &&
              !request.headers.containsKey('X-Shan-Visitor'))
            'x-shan-visitor': [_opaque('guest')],
        }),
        data: {
          'code': chapter == 401 ? 403 : 0,
          'data': {
            'name': 'shbook-app-api',
            'id': query['id'],
            'locked': true,
            'paragraphs': <Object>[],
          },
        },
      ),
    );
  }
}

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

  testWidgets(
    'opt in is explicit, revoking removes the visitor and ignores late receipts',
    (t) async {
      final lab = _Fixture(t);
      final service = lab.activity;
      service.show(lab, _first);
      await _dispatch(t, lab.api.paragraphCommentSummary(101));
      expect(lab.requests.single.headers, isNot(contains('X-Shan-Activity')));
      expect(lab.posts, isEmpty);
      t.view.physicalSize = const Size(320, 650);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ActivityNotice(activity: service)),
        ),
      );
      await t.tap(find.textContaining('了解与选择'));
      await t.pumpAndSettle();
      expect(find.text('不参加'), findsOneWidget);
      expect(service.consent.value, isNull);
      await t.tap(find.text('同意参加'));
      await t.pumpAndSettle();
      expect(service.consent.value, isTrue);
      expect(find.byTooltip('不参加阅读统计'), findsNothing);
      await _dispatch(t, lab.api.paragraphCommentSummary(101));
      expect(SpUtil.getString(_guestKey), _opaque('guest'));
      final lateRequest = service.prepare('book', {'id': 4}, '')!;
      expect(await service.choose(false), isTrue);
      lateRequest.accept(
        Headers.fromMap({
          'x-shan-view': [_opaque('late')],
        }),
        {'id': 4},
      );
      await t.pump(const Duration(minutes: 2));
      expect(lab.seconds, [0]);
      expect(SpUtil.haveKey(_guestKey), isFalse);
      expect(service.prepare('book', {'id': 4}, ''), isNull);
      service.hide(lab);
    },
  );

  testWidgets(
    'preload, explicit guest checks, locks and covered pages never count as reading',
    (t) async {
      final l = _Fixture(t);
      await l.activity.choose(true);
      await _dispatch(t, l.api.chapter(101, authToken: ''));
      await _dispatch(t, l.api.chapter(101));
      expect(
        l.requests.every((r) => !r.headers.containsKey('X-Shan-Activity')),
        isTrue,
      );
      await _dispatch(t, l.api.book(12));
      await _dispatch(t, l.api.paragraphCommentSummary(101));
      await _dispatch(
        t,
        expectLater(
          l.api.paragraphCommentSummary(401),
          throwsA(isA<PlatformApiException>()),
        ),
      );
      l.activity.show(l, (kind: 'chapter', id: 401));
      await t.pump(const Duration(seconds: 31));
      expect(l.posts, isEmpty);
      l.activity.show(l, (kind: 'book', id: 12));
      await t.pump(const Duration(seconds: 30));
      expect(l.seconds, [0, 0]);
      l.activity.show(l, _first);
      await t.pump(const Duration(seconds: 8));
      l.activity.show(l, null);
      await t.pump(const Duration(minutes: 1));
      expect(l.seconds, [0, 0, 0, 8]);
      for (final post in l.posts) {
        expect(post.queryParameters, {'r': 'activity'});
        expect(post.followRedirects, isFalse);
        expect(post.data.keys, unorderedEquals(['view', 'seq', 'seconds']));
        expect(post.contentType, Headers.jsonContentType);
        expect(post.headers['X-Shan-Visitor'], _opaque('guest'));
      }
    },
  );

  testWidgets(
    'foreground reader caps idle time, auto-turn is not interaction, no offline backlog',
    (t) async {
      final l = _Fixture(t);
      await l.activity.choose(true);
      await _dispatch(t, l.api.paragraphCommentSummary(101));
      await _dispatch(t, l.api.paragraphCommentSummary(102));
      l.activity.show(l, _first);
      await t.pump(const Duration(seconds: 120));
      expect(l.seconds, [0, 30, 30, 30, 30]);
      l.activity.show(l, null);
      l.activity.show(l, _second);
      await t.pump(const Duration(seconds: 40));
      expect(l.posts, hasLength(5));
      l.activity.touch();
      await t.pump(Duration.zero);
      expect(l.views.last, _opaque('102'));
      expect(l.seconds.last, 0);
      l.offline = true;
      await t.pump(const Duration(seconds: 30));
      l.offline = false;
      await t.pump(const Duration(seconds: 30));
      expect(l.posts.last.data, {
        'view': _opaque('102'),
        'seq': 3,
        'seconds': 30,
      });
      expect(l.posts, hasLength(8));
      l.activity.foreground(false);
      await t.pump(const Duration(hours: 5));
      l.activity.foreground(true);
      await t.pump(const Duration(seconds: 40));
      expect(l.posts, hasLength(8));
      l.activity.hide(l);
    },
  );

  testWidgets(
    'session changes discard guest, previous user and delayed responses',
    (t) async {
      final l = _Fixture(t);
      await l.activity.choose(true);
      l.activity.show(l, _first);
      await _dispatch(t, l.api.paragraphCommentSummary(101));
      expect(l.posts.single.headers.containsKey('Authorization'), isFalse);
      await PlatformSession.save(
        token: 'local-one',
        user: PlatformUser(ucode: 17),
      );
      final first = l.activity.prepare('chapter/paragraph-comments', {
        'chapter_id': 101,
      }, 'local-one')!;
      expect(SpUtil.haveKey(_guestKey), isFalse);
      expect(first.headers.containsKey('X-Shan-Visitor'), isFalse);
      await PlatformSession.save(
        token: 'local-two',
        user: PlatformUser(ucode: 19),
      );
      first.accept(
        Headers.fromMap({
          'x-shan-view': [_opaque('late')],
        }),
        {'paragraphs': []},
      );
      await t.pump(const Duration(seconds: 60));
      expect(l.posts, hasLength(1));
      await _dispatch(t, l.api.paragraphCommentSummary(101));
      expect(l.posts.last.headers['Authorization'], 'Bearer local-two');
      expect(l.posts.last.headers, isNot(contains('X-Shan-Visitor')));
      await PlatformSession.clear();
      await t.pump(const Duration(seconds: 30));
      expect(l.posts, hasLength(2));
      l.activity.hide(l);
    },
  );

  testWidgets('only the active part of the final idle interval is credited', (
    t,
  ) async {
    final l = _Fixture(t);
    await l.activity.choose(true);
    await _dispatch(t, l.api.paragraphCommentSummary(101));
    l.activity.show(l, _first);
    await t.pump(const Duration(seconds: 17));
    l.activity.touch();
    await t.pump(const Duration(seconds: 150));
    expect(l.seconds, [0, 30, 30, 30, 30, 17]);
    await t.pump(const Duration(minutes: 1));
    expect(l.posts, hasLength(6));
    l.activity.hide(l);
  });

  testWidgets('old screen response is ignored; choice survives a new runtime', (
    t,
  ) async {
    const search = (kind: 'search', id: 0);
    final first = _Fixture(t);
    await first.activity.choose(true);
    first.activity.show(first, search);
    final previous = first.activity.prepare('search', {'page': 1}, '')!;
    first.activity.hide(first);
    final replacement = Object();
    first.activity.show(replacement, search);
    previous.accept(
      Headers.fromMap({
        'x-shan-view': [_opaque('expired-screen')],
        'x-shan-visitor': [_opaque('stale-guest')],
      }),
      {'list': []},
    );
    await t.pump(Duration.zero);
    expect(first.posts, isEmpty);
    expect(SpUtil.haveKey(_guestKey), isFalse);
    await _dispatch(t, first.api.search('站内书名'));
    expect(first.requests.first.followRedirects, isFalse);
    first.activity.hide(replacement);
    final next = _Fixture(t);
    expect(next.activity.consent.value, isTrue);
    await _dispatch(t, next.api.paragraphCommentSummary(101));
    expect(next.requests.single.headers['X-Shan-Visitor'], _opaque('guest'));
    await next.activity.choose(false);
    final disabled = _Fixture(t);
    expect(disabled.activity.consent.value, isFalse);
    expect(SpUtil.haveKey(_guestKey), isFalse);
    disabled.activity.show(disabled, search);
    await t.pump(const Duration(seconds: 32));
    expect(disabled.requests, isEmpty);
    disabled.activity.hide(disabled);
  });

  testWidgets(
    'local shelf ping is optional; no keyword or active time on browse events',
    (t) async {
      final l = _Fixture(t);
      await l.activity.choose(true);
      l.supported = false;
      l.activity.show(l, (kind: 'shelf/list', id: 0));
      await t.pump(const Duration(seconds: 1));
      expect(l.requests.single.queryParameters, {'r': 'ping'});
      expect(l.posts, isEmpty);
      l.supported = true;
      l.activity.show(l, (kind: 'search', id: 0));
      await _dispatch(t, l.api.search('不写入统计的关键词'));
      await t.pump(const Duration(seconds: 31));
      expect(l.seconds, [0, 0]);
      expect(
        l.requests.where((r) => r.queryParameters['r'] == 'ping'),
        hasLength(1),
      );
      expect(l.posts.every((r) => !r.data.toString().contains('关键词')), isTrue);
      l.activity.hide(l);
    },
  );

  testWidgets('route changes, re-builds and lifecycle stop the old surface', (
    t,
  ) async {
    final l = _Fixture(t);
    await l.activity.choose(true);
    await _dispatch(t, l.api.paragraphCommentSummary(101));
    final page = ValueNotifier<ActivityPage?>(_first);
    addTearDown(page.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: ActivitySurface(
          page: () => page.value,
          changes: page,
          activity: l.activity,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const AlertDialog(title: Text('其他页面')),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 9));
    await t.tap(find.text('打开'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 90));
    expect(l.seconds, [0, 9]);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(l.seconds.last, 0);
    await t.pump(const Duration(seconds: 12));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump(const Duration(minutes: 3));
    expect(l.seconds, [0, 9, 0, 12]);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(l.seconds.last, 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'real reader: title and prefetched body stay silent, cached visible chapters heartbeat',
    (t) async {
      final l = _Fixture(t);
      await l.activity.choose(true);
      final book = Book(
        id: 'shbook:42',
        name: '合成作品',
        sourceUrl: PlatformConfig.sourceUrl,
      );
      final content = _CachedContent();
      t.view.physicalSize = const Size(400, 850);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            shelfModelProvider.overrideWith(
              (_) => ShelfModel()..shelf = [book],
            ),
            readerBookRepositoryProvider.overrideWithValue(_Books(book)),
            novelContentRepositoryProvider.overrideWithValue(content),
          ],
          child: MaterialApp(home: ReadBook(book, api: l.api)),
        ),
      );
      await t.pumpAndSettle();
      final controller = t
          .widget<reader.BookReader>(find.byType(reader.BookReader))
          .controller!;
      expect(controller.position!.isTitlePage, isTrue);
      expect(l.posts, isEmpty);
      await t.tapAt(const Offset(350, 420));
      await t.pumpAndSettle();
      await t.pump(Duration.zero); // Dispatch queued post-frame Dio requests.
      expect(controller.position!.isTitlePage, isFalse);
      expect(controller.chapterBody(0), '缓存中的正文。');
      expect(l.views, [
        _opaque('101'),
      ], reason: '${l.requests.map((r) => r.queryParameters)}');
      await t.pump(const Duration(seconds: 30));
      expect(l.seconds, [0, 30]);
      controller.goToChapter(1);
      await t.pumpAndSettle();
      await t.pump(Duration.zero);
      expect(l.views.last, _opaque('102'));
      await t.tapAt(const Offset(200, 410));
      await t.pumpAndSettle();
      expect(controller.isMenuVisible, isTrue);
      final count = l.posts.length;
      await t.pump(const Duration(seconds: 70));
      expect(l.posts, hasLength(count));
      expect(
        l.requests.where((r) => r.queryParameters['r'] == 'chapter'),
        isEmpty,
      );
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
    },
  );
}

class _CachedContent implements NovelContentRepository {
  @override
  Future<List<ChapterTocEntry>> loadCatalog(Book book) async => [
    for (final id in [101, 102])
      ChapterTocEntry(
        id: PlatformConfig.chapterKey(book.id, id),
        title: '第$id章',
        url: '$id',
      ),
  ];
  @override
  Future<String> loadChapter(Book book, ChapterTocEntry chapter) async =>
      '缓存中的正文。';
}

class _Books extends BookRepository {
  _Books(this.book);
  final Book book;
  @override
  Future<Book?> getById(String id) async => book;
  @override
  Future<void> ensureExists(Book book) async {}
  @override
  Future<int> saveProgress({
    required String bookId,
    required int chapterIndex,
    required int pageIndex,
    double scrollOffset = 0,
    String? readingChapter,
  }) async => 1;
}
