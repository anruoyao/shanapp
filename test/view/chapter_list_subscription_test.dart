import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_payment.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/book/chapter_list_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });

  setUp(() async {
    await PlatformSession.save(
      token: 'catalog-fixture',
      user: PlatformUser(ucode: 7, jinbi: 100),
    );
  });
  tearDown(PlatformSession.clear);

  testWidgets('paid chapter catalog offers range and full-book subscriptions', (
    tester,
  ) async {
    final api = _SubscriptionApi();
    final info = PlatformBookDetail(
      book: PlatformBook(id: 42, title: '测试付费书'),
      paidBook: true,
      chapterPrice: 5,
      fullPrice: 20,
    ).toBookInfo();
    await tester.pumpWidget(MaterialApp(home: ChapterListPage(info, api: api)));
    await tester.pumpAndSettle();

    expect(find.text('全书订阅 / 补订新增章节'), findsOneWidget);
    expect(find.text('选择章节范围'), findsOneWidget);
    await tester.tap(find.text('选择章节范围'));
    await tester.pumpAndSettle();
    expect(find.text('选择订阅章节范围'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(
      (sheet.shape! as RoundedRectangleBorder).borderRadius,
      const BorderRadius.vertical(top: Radius.circular(24)),
    );
    expect(find.text('后 20 章'), findsOneWidget);
    expect(find.text('后续章节'), findsOneWidget);
    expect(find.text('自定义'), findsOneWidget);
    expect(find.text('当前余额'), findsOneWidget);
    expect(find.text('100 金币'), findsOneWidget);
    expect(find.text('预计金币'), findsOneWidget);
    expect(find.text('10 金币'), findsOneWidget);
    expect(find.text('充值'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find
                .descendant(
                  of: find.byType(BottomSheet),
                  matching: find.byType(TextField),
                )
                .at(0),
          )
          .controller!
          .text,
      '1',
    );
    expect(
      tester
          .widget<TextField>(
            find
                .descendant(
                  of: find.byType(BottomSheet),
                  matching: find.byType(TextField),
                )
                .at(1),
          )
          .controller!
          .text,
      '2',
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('全书订阅 / 补订新增章节'));
    await tester.pumpAndSettle();
    expect(find.text('订阅本书'), findsOneWidget);
    await tester.tap(find.text('确认订阅'));
    await tester.pumpAndSettle();
    expect(api.purchases, [(bookId: 42, chapterId: 0)]);
  });
}

class _SubscriptionApi extends PlatformApi {
  final purchases = <({int bookId, int chapterId})>[];

  @override
  Future<PlatformBookDetail> book(int bookId) async => PlatformBookDetail(
    book: PlatformBook(id: bookId, title: '测试付费书'),
    paidBook: true,
    chapterPrice: 5,
    fullPrice: 20,
  );

  @override
  Future<List<PlatformChapter>> allChapters(int bookId) async => [
    PlatformChapter(id: 421, title: '第一章', isFree: false),
    PlatformChapter(id: 422, title: '第二章', isFree: false),
  ];

  @override
  Future<PlatformReadingProgressResult> readingProgress(
    int bookId, {
    PlatformAccount? account,
  }) async => const PlatformReadingProgressResult();

  @override
  Future<PlatformSubscriptionResult> subscribe(
    PlatformAccount account, {
    required int bookId,
    int chapterId = 0,
  }) async {
    purchases.add((bookId: bookId, chapterId: chapterId));
    return const PlatformSubscriptionResult(
      already: false,
      free: false,
      balance: 95,
    );
  }
}
