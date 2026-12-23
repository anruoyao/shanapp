import 'dart:async';

import 'package:book/common/local_store.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/entity/book.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_club.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_request_id.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/community/community_composer_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });
  setUp(
    () => PlatformSession.save(
      token: _account.token,
      user: PlatformUser(ucode: _account.id),
    ),
  );
  tearDown(PlatformSession.clear);

  testWidgets(
    'validates required fields and Unicode limits before publishing',
    (tester) async {
      final fixture = _Fixture();
      await fixture.open(tester);
      await _tap(tester, find.text('发布'));
      expect(find.text('请输入标题'), findsOneWidget);
      expect(find.text('请输入正文'), findsOneWidget);
      expect(fixture.api.posts, isEmpty);

      await _fill(tester, title: '📖' * 81, body: '文' * 5001);
      await _tap(tester, find.text('发布'));
      expect(find.text('标题不能超过 80 字'), findsOneWidget);
      expect(find.text('正文不能超过 5000 字'), findsOneWidget);
      expect(fixture.api.posts, isEmpty);

      final title = '📖' * 80;
      final body = '文' * 5000;
      await _fill(tester, title: ' $title ', body: '\n$body\n');
      await tester.tap(find.text('发布'));
      await tester.pump();
      final post = fixture.api.posts.single;
      expect(post.type, 'discussion');
      expect(post.account, _account);
      expect(post.title, title);
      expect(post.body, body);
      expect(isPlatformRequestId(post.requestKey), isTrue);
      final published = PlatformClubTopic(id: 91, title: title);
      fixture.api.responses.single.complete(published);
      await tester.pumpAndSettle();
      expect(await fixture.result.future, same(published));
    },
  );

  testWidgets(
    'inline search merges channels and pages, limits selections and publishes in order',
    (tester) async {
      final fixture = _Fixture(initialType: 'recommendation');
      fixture.api.onSearch = (_, page, channel) async => PlatformBookPage(
        list: switch ((channel, page)) {
          ('boy', 1) => [
            PlatformBook(id: 11, title: '第一部'),
            PlatformBook(id: 12, title: '第二部'),
            PlatformBook(title: '没有有效 ID 的作品'),
          ],
          ('girl', 1) => [
            PlatformBook(id: 12, title: '第二部'),
            PlatformBook(id: 13, title: '第三部'),
          ],
          ('boy', 2) => [
            PlatformBook(id: 12, title: '第二部'),
            PlatformBook(id: 14, title: '第四部'),
          ],
          _ => throw StateError('unexpected search: $channel/$page'),
        },
        page: page,
        pages: channel == 'boy' ? 2 : 1,
      );
      await fixture.open(tester);
      expect(fixture.api.shelfRequests, [_account]);
      await _fill(tester);
      await _tap(tester, find.text('发布'));
      expect(find.text('请为荐书关联至少 1 部作品。'), findsOneWidget);
      expect(fixture.api.posts, isEmpty);

      await _search(tester, '  小说  ');
      expect(find.text('发帖'), findsOneWidget);
      expect(_fieldText(tester, '正文'), '一起聊聊。');
      expect(
        fixture.api.searches,
        unorderedEquals([('小说', 1, 'boy'), ('小说', 1, 'girl')]),
      );
      await _tap(tester, find.text('加载更多'));
      expect(fixture.api.searches.skip(2), [('小说', 2, 'boy')]);
      expect(find.text('加载更多'), findsNothing);
      expect(find.text('第二部'), findsOneWidget);
      expect(find.text('没有有效 ID 的作品'), findsNothing);

      await _tap(tester, _resultAdd(11));
      expect(tester.widget<InkWell>(_resultAdd(11)).onTap, isNull);
      expect(find.text('请为荐书关联至少 1 部作品。'), findsNothing);
      await _tap(tester, _resultAdd(12));
      await _tap(tester, _resultAdd(13));
      expect(find.text('已选 3 / 3 本'), findsOneWidget);
      expect(tester.widget<InkWell>(_resultAdd(14)).onTap, isNull);
      expect(find.text('第 3 部'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('composer-selected-cover-13')),
        findsOneWidget,
      );

      await _tap(tester, find.byTooltip('上移《第三部》'));
      await _tap(tester, find.byTooltip('下移《第一部》'));
      await _tap(tester, find.byTooltip('移除《第二部》'));
      expect(find.text('已选 2 / 3 本'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('composer-selected-cover-12')),
        findsNothing,
      );
      expect(
        tester
            .getTopLeft(
              find.byKey(const ValueKey('composer-selected-cover-13')),
            )
            .dy,
        lessThan(
          tester
              .getTopLeft(
                find.byKey(const ValueKey('composer-selected-cover-11')),
              )
              .dy,
        ),
      );
      await _tap(tester, _resultAdd(14));

      await tester.tap(find.text('发布'));
      await tester.pump();
      expect(fixture.api.posts.single.type, 'recommendation');
      expect(fixture.api.posts.single.bookIds, [13, 11, 14]);
      fixture.api.responses.single.complete(PlatformClubTopic(id: 91));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'shows the first eight shelf works in order and shares selection with search',
    (tester) async {
      final fixture = _Fixture();
      const recentIds = [32, 14, 69, 2, 47, 19, 51, 13, 35, 3];
      const cover = 'https://shbook.top/covers/placeholder-32.jpg';
      fixture.api.onCloudShelf = (_) async => [
        for (final id in recentIds)
          PlatformBook(
            id: id,
            title: '收藏作品$id',
            author: '书架作者',
            cover: id == 32 ? cover : '',
          ).toBook(),
      ];
      fixture.api.onSearch = (_, _, channel) async => PlatformBookPage(
        list: channel == 'girl'
            ? [
                PlatformBook(id: 32, title: '相同 ID 的搜索作品'),
                PlatformBook(id: 41, title: '新的搜索作品'),
              ]
            : [],
      );
      await fixture.open(tester);
      expect(fixture.api.shelfRequests, [_account]);
      expect(find.text('关联作品'), findsOneWidget);
      expect(find.text('我的书架'), findsOneWidget);
      expect(find.text('站内搜索'), findsOneWidget);
      final shelfButtons = find.byWidgetPredicate(
        (widget) => switch (widget.key) {
          ValueKey<String>(:final value) => value.startsWith(
            'composer-shelf-add-',
          ),
          _ => false,
        },
      );
      expect(shelfButtons.evaluate().map((element) => element.widget.key), [
        for (final id in recentIds.take(8)) ValueKey('composer-shelf-add-$id'),
      ]);
      final first = tester.getCenter(_shelfAdd(32));
      final second = tester.getCenter(_shelfAdd(14));
      expect(first.dy, closeTo(second.dy, 1));
      expect(first.dx, lessThan(second.dx));

      await _fill(tester);
      await _tap(tester, _shelfAdd(32));
      final selectedCover = find.byKey(
        const ValueKey('composer-selected-cover-32'),
      );
      expect(tester.widget<PicWidget>(selectedCover).url, cover);
      expect(tester.getSize(selectedCover), const Size(44, 60));
      expect(find.text('收藏作品32'), findsNWidgets(2));
      expect(find.text('第 1 部 · 书架作者'), findsOneWidget);
      await _search(tester, '作者');
      expect(tester.widget<InkWell>(_resultAdd(32)).onTap, isNull);
      await _tap(tester, _resultAdd(41));
      expect(find.text('已选 2 / 3 本'), findsOneWidget);

      await tester.tap(find.text('发布'));
      await tester.pump();
      expect(fixture.api.posts.single.bookIds, [32, 41]);
      fixture.api.responses.single.complete(PlatformClubTopic(id: 91));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('a narrow screen stacks shelf works without overflow', (
    tester,
  ) async {
    final fixture = _Fixture();
    fixture.api.onCloudShelf = (_) async => [
      PlatformBook(id: 11, title: '很长的书名' * 12, author: '很长的作者名' * 8).toBook(),
      PlatformBook(id: 12, title: '第二部作品').toBook(),
    ];
    await fixture.open(tester, size: const Size(320, 800));
    final first = tester.getCenter(_shelfAdd(11));
    final second = tester.getCenter(_shelfAdd(12));
    expect(first.dx, closeTo(second.dx, 1));
    expect(first.dy, lessThan(second.dy));
    await _tap(tester, _shelfAdd(11));
    expect(find.text('已选 1 / 3 本'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed shelf read does not block search or publishing', (
    tester,
  ) async {
    final fixture = _Fixture();
    fixture.api.onCloudShelf = (_) async {
      throw PlatformApiException(503, '书架暂不可用');
    };
    fixture.api.onSearch = (_, _, channel) async => PlatformBookPage(
      list: [if (channel == 'boy') PlatformBook(id: 21, title: '搜索到的作品')],
    );
    await fixture.open(tester);
    expect(fixture.api.shelfRequests, [_account]);
    await _fill(tester);
    await _search(tester, '小说');
    expect(find.text('搜索到的作品'), findsOneWidget);

    await tester.tap(find.text('发布'));
    await tester.pump();
    expect(fixture.api.posts.single.bookIds, isEmpty);
    fixture.api.responses.single.complete(PlatformClubTopic(id: 91));
    await tester.pumpAndSettle();
  });

  testWidgets('ignores a stale book search response', (tester) async {
    final fixture = _Fixture();
    final stale = [
      Completer<PlatformBookPage>(),
      Completer<PlatformBookPage>(),
    ];
    fixture.api.onSearch = (keyword, _, channel) async => keyword == '旧'
        ? stale[channel == 'boy' ? 0 : 1].future
        : PlatformBookPage(
            list: [if (channel == 'girl') PlatformBook(id: 2, title: '新结果')],
          );
    await fixture.open(tester);
    await _search(tester, '旧', settle: false);
    expect(
      fixture.api.searches,
      unorderedEquals([('旧', 1, 'boy'), ('旧', 1, 'girl')]),
    );
    await _search(tester, '新');
    expect(find.text('新结果'), findsOneWidget);
    for (final (index, response) in stale.indexed) {
      response.complete(
        PlatformBookPage(
          list: [PlatformBook(id: 80 + index, title: '过期结果$index')],
          pages: 2,
        ),
      );
    }
    await tester.pumpAndSettle();
    expect(find.text('新结果'), findsOneWidget);
    expect(find.textContaining('过期结果'), findsNothing);
    expect(find.text('加载更多'), findsNothing);
  });

  testWidgets(
    'gallery enforces per-image, total, and count limits and supports preview and removal',
    (tester) async {
      const limit = PlatformClubUploadLimits.maxImageBytes;
      final original = List.generate(6, (_) => _SizedImage(limit));
      final more = List.generate(6, (_) => _SizedImage(1));
      final remaining = <int>[];
      final batches = [
        [...original, _SizedImage(limit + 1), _SizedImage(1)],
        more,
      ];
      final fixture = _Fixture(
        pickImages: (slots) async {
          remaining.add(slots);
          return batches.removeAt(0);
        },
      );
      await fixture.open(tester);
      await _fill(tester);
      await _tap(tester, find.text('添加图片'));
      expect(find.text('图片（6/9）'), findsOneWidget);
      expect(find.textContaining('单张 5 MiB'), findsOneWidget);
      expect(find.textContaining('合计 30 MiB 限制'), findsOneWidget);
      await _tap(tester, find.byTooltip('预览图片 1'));
      expect(find.text('图片预览'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('移除图片 1'));
      await _tap(tester, find.text('添加图片'));
      expect(remaining, [9, 4]);
      expect(find.text('图片（9/9）'), findsOneWidget);
      expect(find.textContaining('最多添加 9 张图片'), findsOneWidget);
      expect(find.text('添加图片'), findsNothing);

      await tester.tap(find.text('发布'));
      await tester.pump();
      expect(fixture.api.posts.single.images, [
        ...original.skip(1),
        ...more.take(4),
      ]);
      fixture.api.responses.single.complete(PlatformClubTopic(id: 91));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'shows upload progress, preserves draft, and retries the same payload with the same key',
    (tester) async {
      final image = _SizedImage(16);
      final fixture = _Fixture(pickImages: (_) async => [image]);
      await fixture.open(tester);
      await _fill(tester);
      await _tap(tester, find.text('添加图片'));
      await tester.tap(find.text('发布'));
      await tester.pump();
      final first = fixture.api.posts.single;
      expect(find.text('正在发布…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '发布'))
            .onPressed,
        isNull,
      );
      first.progress!(1, 4);
      await tester.pump();
      expect(find.text('正在上传 25%'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.25,
      );
      fixture.api.responses.single.completeError(
        PlatformApiException(503, '网络暂时不可用'),
      );
      await tester.pumpAndSettle();
      expect(find.text('网络暂时不可用'), findsOneWidget);
      expect(_fieldText(tester, '标题'), '一本好书');
      expect(_fieldText(tester, '正文'), '一起聊聊。');
      expect(find.text('图片（1/9）'), findsOneWidget);

      await tester.tap(find.text('重试发布'));
      await tester.pump();
      expect(fixture.api.posts[1].requestKey, first.requestKey);
      expect(fixture.api.posts[1].images, [image]);
      first.progress!(9, 10);
      await tester.pump();
      expect(find.text('正在发布…'), findsOneWidget);
      fixture.api.responses[1].completeError(
        PlatformApiException(409, '请修改内容后重试'),
      );
      await tester.pumpAndSettle();
      await _fill(tester, title: '另一本好书');
      await tester.tap(find.text('重试发布'));
      await tester.pump();
      expect(fixture.api.posts[2].requestKey, isNot(first.requestKey));
      fixture.api.responses[2].complete(PlatformClubTopic(id: 91));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('401 shows a login prompt without clearing the draft', (
    tester,
  ) async {
    final fixture = _Fixture();
    await fixture.open(tester);
    await _fill(tester);
    await tester.tap(find.text('发布'));
    await tester.pump();
    fixture.api.responses.single.completeError(
      PlatformApiException(401, 'unauthorized'),
    );
    await tester.pumpAndSettle();
    expect(find.text('登录已失效，请重新登录后再发帖。'), findsOneWidget);
    expect(_fieldText(tester, '标题'), '一本好书');
    expect(_fieldText(tester, '正文'), '一起聊聊。');
  });

  testWidgets(
    'account switch hides pending shelf and post results but preserves the draft',
    (tester) async {
      final fixture = _Fixture();
      final shelf = Completer<List<Book>>();
      fixture.api.onCloudShelf = (_) => shelf.future;
      await fixture.open(tester);
      expect(fixture.api.shelfRequests, [_account]);
      expect(find.text('我的书架'), findsOneWidget);
      await _fill(tester);
      await tester.tap(find.text('发布'));
      await tester.pump();
      await PlatformSession.save(token: 'other', user: PlatformUser(ucode: 8));
      await tester.pumpAndSettle();
      expect(find.text('关联作品'), findsNothing);
      expect(find.text('站内搜索'), findsNothing);
      shelf.complete([PlatformBook(id: 33, title: '迟到的旧书架作品').toBook()]);
      fixture.api.posts.single.progress!(1, 2);
      fixture.api.responses.single.complete(PlatformClubTopic(id: 91));
      await tester.pumpAndSettle();
      expect(fixture.result.isCompleted, isFalse);
      expect(find.textContaining('登录状态已变化'), findsOneWidget);
      expect(find.text('我的书架'), findsNothing);
      expect(find.text('迟到的旧书架作品'), findsNothing);
      expect(fixture.api.shelfRequests, [_account]);
      expect(_fieldText(tester, '标题'), '一本好书');
      expect(_fieldText(tester, '正文'), '一起聊聊。');
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '发布'))
            .onPressed,
        isNull,
      );
      expect(fixture.api.posts.single.account, _account);
    },
  );

  testWidgets('gallery completion after closing the editor is harmless', (
    tester,
  ) async {
    final gallery = Completer<List<XFile>>();
    final fixture = _Fixture(pickImages: (_) => gallery.future);
    await fixture.open(tester);
    await _tap(tester, find.text('添加图片'));
    expect(find.text('正在选择…'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    gallery.complete([_SizedImage(16)]);
    await tester.pumpAndSettle();
    expect(await fixture.result.future, isNull);
    expect(tester.takeException(), isNull);
  });
}

const PlatformAccount _account = (id: 7, token: 'fixture');

Future<void> _tap(
  WidgetTester tester,
  Finder finder, {
  bool settle = true,
}) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> _fill(
  WidgetTester tester, {
  String title = '一本好书',
  String body = '一起聊聊。',
}) async {
  await tester.ensureVisible(_field('标题'));
  await tester.enterText(_field('标题'), title);
  await tester.ensureVisible(_field('正文'));
  await tester.enterText(_field('正文'), body);
  await tester.pumpAndSettle();
}

Future<void> _search(
  WidgetTester tester,
  String keyword, {
  bool settle = true,
}) async {
  final field = find.byKey(const ValueKey('composer-book-search'));
  await tester.ensureVisible(field);
  await tester.enterText(field, keyword);
  await tester.pump();
  await _tap(
    tester,
    find.byKey(const ValueKey('composer-book-search-submit')),
    settle: settle,
  );
}

Finder _shelfAdd(int id) => find.byKey(ValueKey('composer-shelf-add-$id'));

Finder _resultAdd(int id) => find.byKey(ValueKey('composer-result-add-$id'));

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

String _fieldText(WidgetTester tester, String label) =>
    tester.widget<TextField>(_field(label)).controller!.text;

class _Fixture {
  _Fixture({this.initialType, this.pickImages});

  final String? initialType;
  final Future<List<XFile>> Function(int remaining)? pickImages;
  final api = _PostApi();
  final result = Completer<PlatformClubTopic?>();

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(450, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result.complete(
                  await Navigator.of(context).push<PlatformClubTopic>(
                    MaterialPageRoute<PlatformClubTopic>(
                      builder: (_) => CommunityComposerPage(
                        api: api,
                        account: _account,
                        initialType: initialType,
                        pickImages: pickImages,
                      ),
                    ),
                  ),
                );
              },
              child: const Text('打开编辑器'),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, find.text('打开编辑器'));
  }
}

class _PostApi extends PlatformApi {
  final posts =
      <
        ({
          PlatformAccount account,
          String type,
          String title,
          String body,
          String requestKey,
          List<XFile> images,
          List<int> bookIds,
          ProgressCallback? progress,
        })
      >[];
  final responses = <Completer<PlatformClubTopic>>[];
  final shelfRequests = <PlatformAccount>[];
  final searches = <(String, int, String?)>[];
  Future<List<Book>> Function(PlatformAccount)? onCloudShelf;
  Future<PlatformBookPage> Function(String, int, String?)? onSearch;

  @override
  Future<List<Book>> cloudShelf(PlatformAccount account) {
    shelfRequests.add(account);
    return onCloudShelf?.call(account) ?? Future.value([]);
  }

  @override
  Future<PlatformBookPage> search(
    String keyword, {
    int page = 1,
    String? channel,
  }) {
    searches.add((keyword, page, channel));
    return onSearch?.call(keyword, page, channel) ??
        Future.value(PlatformBookPage());
  }

  @override
  Future<PlatformClubTopic> createClubTopic(
    PlatformAccount account, {
    required String type,
    required String title,
    required String body,
    required String requestKey,
    List<XFile> images = const [],
    List<int> bookIds = const [],
    ProgressCallback? onSendProgress,
  }) {
    posts.add((
      account: account,
      type: type,
      title: title,
      body: body,
      requestKey: requestKey,
      images: images,
      bookIds: bookIds,
      progress: onSendProgress,
    ));
    final response = Completer<PlatformClubTopic>();
    responses.add(response);
    return response.future;
  }
}

class _SizedImage extends XFile {
  _SizedImage(this.bytes) : super('images/nocover.jpg');

  final int bytes;

  @override
  Future<int> length() async => bytes;
}
