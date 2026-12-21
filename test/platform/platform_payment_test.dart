import 'package:book/platform/platform_payment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('payment options keep only supported positive tiers and channels', () {
    final options = PlatformPaymentOptions.fromJson({
      'balance': 321,
      'score': 654,
      'methods': [
        {'code': 'alipay'},
        {'code': 'unknown'},
        {'code': 'wechat'},
      ],
      'tiers': [
        {'amount': '1.01', 'jinbi': 101},
        {'amount': '0', 'jinbi': 0},
        {'amount': '1.001', 'jinbi': 100},
      ],
    });

    expect(options.methods, {
      PlatformPaymentMethod.alipay,
      PlatformPaymentMethod.wechat,
    });
    expect(options.tiers, {101: 101});
    expect(options.balance, 321);
    expect(options.score, 654);
  });

  test('recharge order requires a safe HTTPS checkout URL', () {
    final order = PlatformRechargeOrder.tryParse({
      'ding': '20261209120100000001',
      'amount': '10.25',
      'jinbi': 1025,
      'method': 'alipay',
      'pay_url': 'https://zpayz.cn/submit.php?sign=abc',
    });

    expect(order, isNotNull);
    expect(order!.cents, 1025);
    expect(order.method, PlatformPaymentMethod.alipay);
    expect(
      PlatformRechargeOrder.tryParse({
        ...order.toJson(),
        'pay_url': 'javascript:alert(1)',
      }),
      isNull,
    );
  });

  test('subscription result requires account-owned product identifiers', () {
    final result = PlatformSubscriptionResult.tryParse(
      {
        'already': false,
        'book_id': 42,
        'chapter_id': 7,
        'balance': 95,
        'score_balance': 3,
      },
      bookId: 42,
      chapterId: 7,
    );
    expect(result?.balance, 95);
    expect(result?.scoreBalance, 3);
    expect(
      PlatformSubscriptionResult.tryParse(
        {'book_id': 43, 'balance': 95},
        bookId: 42,
        chapterId: 0,
      ),
      isNull,
    );
  });

  test('payment status requires matching order and paid flag', () {
    final status = PlatformRechargeStatus.tryParse({
      'ding': '123',
      'status': 'paid',
      'paid': true,
      'balance': 200,
      'score': 3,
    }, '123');
    expect(status?.state, PlatformPaymentState.paid);
    expect(
      PlatformRechargeStatus.tryParse({
        'ding': '123',
        'status': 'paid',
        'paid': false,
        'balance': 200,
        'score': 3,
      }, '123'),
      isNull,
    );
  });
}
