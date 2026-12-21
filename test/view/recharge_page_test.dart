import 'dart:async';

import 'package:book/common/local_store.dart';
import 'package:book/platform/pending_recharges.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_payment.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/recharge_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PaymentApi extends PlatformApi {
  final creation = Completer<PlatformRechargeOrder>();
  PlatformAccount? createdBy;
  final checks = <(PlatformAccount, String)>[];
  final statuses = <String, Completer<PlatformRechargeStatus>>{};
  bool optionsFail = false;

  @override
  Future<PlatformPaymentOptions> paymentOptions(PlatformAccount account) async {
    if (optionsFail) throw PlatformApiException(503, '充值配置读取失败');
    return PlatformPaymentOptions.fromJson({
      'methods': [
        {'code': 'alipay'},
      ],
      'tiers': [
        {'amount': '1.00', 'jinbi': 100},
      ],
      'balance': account.id * 10,
      'score': account.id * 20,
    });
  }

  @override
  Future<PlatformRechargeOrder> createRecharge(
    PlatformAccount account, {
    required int cents,
    required PlatformPaymentMethod method,
  }) {
    createdBy = account;
    return creation.future;
  }

  @override
  Future<PlatformRechargeStatus> rechargeStatus(
    PlatformAccount account,
    String orderNumber,
  ) {
    checks.add((account, orderNumber));
    return statuses.putIfAbsent(orderNumber, Completer.new).future;
  }
}

PlatformRechargeOrder _order(String number) => PlatformRechargeOrder.tryParse({
  'ding': number,
  'amount': '1.00',
  'jinbi': 100,
  'method': 'alipay',
  'pay_url': 'https://example.com/pay/$number',
})!;

PlatformRechargeStatus _paid(String number) => PlatformRechargeStatus.tryParse({
  'ding': number,
  'status': 'paid',
  'paid': true,
  'balance': 1111,
  'score': 2222,
}, number)!;

Future<void> _login(int id) => PlatformSession.save(
  token: 'user-$id',
  user: PlatformUser(ucode: id),
);

Future<void> _open(WidgetTester tester, _PaymentApi api, List<Uri> launched) =>
    tester.pumpWidget(
      MaterialApp(
        home: RechargePage(
          api: api,
          launchCheckout: (uri) async {
            launched.add(uri);
            return true;
          },
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });
  setUp(PlatformSession.clear);

  testWidgets('successful refresh clears the error and uses fresh wallet', (
    tester,
  ) async {
    await _login(11);
    final api = _PaymentApi()..optionsFail = true;
    await _open(tester, api, []);
    await tester.pumpAndSettle();
    expect(find.text('充值配置读取失败'), findsOneWidget);

    api.optionsFail = false;
    unawaited(
      tester.state<RefreshIndicatorState>(find.byType(RefreshIndicator)).show(),
    );
    await tester.pumpAndSettle();
    expect(find.text('充值配置读取失败'), findsNothing);
    expect(find.text('立即支付'), findsOneWidget);
    expect(find.text('110'), findsOneWidget);
    expect(find.text('220'), findsOneWidget);
  });

  testWidgets('late creation survives account switch and page disposal', (
    tester,
  ) async {
    await _login(21);
    final api = _PaymentApi();
    final launched = <Uri>[];
    await _open(tester, api, launched);
    await tester.pumpAndSettle();
    await tester.tap(find.text('立即支付'));
    expect(api.createdBy?.id, 21);

    await _login(22);
    await tester.pumpAndSettle();
    expect(find.text('220'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.creation.complete(_order('201'));
    await tester.pumpAndSettle();

    expect(PendingRecharges(21).load().map((item) => item.number), ['201']);
    expect(PendingRecharges(22).load(), isEmpty);
    expect(launched, isEmpty);
    expect(api.checks, isEmpty);
    expect(PlatformSession.user?.jinbi, 220);
  });

  testWidgets('older paid result cannot clear a newer order', (tester) async {
    await _login(31);
    final api = _PaymentApi();
    final launched = <Uri>[];
    final store = PendingRecharges(31);
    await store.add(_order('301'));
    await _open(tester, api, launched);
    await tester.pumpAndSettle();
    expect(api.checks.single.$2, '301');

    await tester.tap(find.text('立即支付'));
    api.creation.complete(_order('302'));
    await tester.pumpAndSettle();
    expect(launched.single.path, '/pay/302');
    expect(api.checks.last.$2, '302');
    api.statuses['301']!.complete(_paid('301'));
    await tester.pumpAndSettle();
    expect(find.text('待支付订单'), findsOneWidget);
    expect(store.load().map((item) => item.number), ['302']);

    await tester.pumpWidget(const SizedBox());
    api.statuses['302']!.complete(_paid('302'));
    await tester.pumpAndSettle();
    expect(store.load(), isEmpty);
    expect(PlatformSession.user?.jinbi, 1111);
  });
}
