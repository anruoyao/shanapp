import 'package:book/platform/platform_models.dart';

int? paymentCents(Object? value) {
  if (value is! num && value is! String) return null;
  final text = value.toString();
  final match = RegExp(r'^([0-9]{0,8})(?:\.([0-9]{1,2}))?$').firstMatch(text);
  if (match == null || match.end != text.length || text.isEmpty) return null;
  final yuan = int.tryParse(match[1]!) ?? 0;
  final fraction = int.parse((match[2] ?? '').padRight(2, '0'));
  final cents = yuan * 100 + fraction;
  return cents >= 1 && cents <= 1000000 ? cents : null;
}

String paymentAmount(int cents) =>
    '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';

enum PlatformPaymentMethod {
  wechat('微信支付'),
  alipay('支付宝');

  const PlatformPaymentMethod(this.label);
  final String label;

  static PlatformPaymentMethod? fromCode(Object? value) => switch (value) {
    'wechat' => wechat,
    'alipay' => alipay,
    _ => null,
  };
}

class PlatformPaymentOptions {
  PlatformPaymentOptions.fromJson(Map<String, dynamic> json)
    : methods = {
        for (final method in platformMapList(json['methods']))
          ?PlatformPaymentMethod.fromCode(method['code']),
      },
      tiers = {
        for (final tier in platformMapList(json['tiers']))
          if (paymentCents(tier['amount']) case final cents?)
            if (platformInt(tier['jinbi']) > 0)
              cents: platformInt(tier['jinbi']),
      },
      coinsPerYuan = double.tryParse(platformStr(json['rmb_to_jinbi'])) ?? 0,
      balance = _optionalWalletInt(
        json['balance'] ??
            json['jinbi'] ??
            platformMap(json['wallet'])['balance'],
      ),
      score = _optionalWalletInt(
        json['score'] ?? platformMap(json['wallet'])['score'],
      );

  static int? _optionalWalletInt(Object? value) {
    if (value == null) return null;
    final parsed = switch (value) {
      int value => value,
      num value when value.isFinite && value == value.round() => value.toInt(),
      String value => int.tryParse(value),
      _ => null,
    };
    return parsed != null && parsed >= 0 ? parsed : null;
  }

  final Set<PlatformPaymentMethod> methods;
  final Map<int, int> tiers;
  final double coinsPerYuan;
  final int? balance;
  final int? score;
}

class PlatformRechargeOrder {
  const PlatformRechargeOrder._({
    required this.number,
    required this.cents,
    required this.coins,
    required this.method,
    required this.checkout,
  });

  static PlatformRechargeOrder? tryParse(Map<String, dynamic> json) {
    final number = json['ding'];
    final cents = paymentCents(json['amount']);
    final coins = platformInt(json['jinbi']);
    final method = PlatformPaymentMethod.fromCode(json['method']);
    final checkout = Uri.tryParse(platformStr(json['pay_url']));
    if (number is! String ||
        !RegExp(r'^[0-9]{1,20}$').hasMatch(number) ||
        cents == null ||
        coins <= 0 ||
        method == null ||
        checkout == null ||
        checkout.scheme != 'https' ||
        checkout.host.isEmpty ||
        checkout.userInfo.isNotEmpty) {
      return null;
    }
    return PlatformRechargeOrder._(
      number: number,
      cents: cents,
      coins: coins,
      method: method,
      checkout: checkout,
    );
  }

  final String number;
  final int cents;
  final int coins;
  final PlatformPaymentMethod method;
  final Uri checkout;

  Map<String, Object> toJson() => {
    'ding': number,
    'amount': paymentAmount(cents),
    'jinbi': coins,
    'method': method.name,
    'pay_url': checkout.toString(),
  };
}

enum PlatformPaymentState { pending, paid, cancelled, review, unavailable }

class PlatformSubscriptionResult {
  const PlatformSubscriptionResult({
    required this.already,
    required this.free,
    required this.balance,
    this.scoreBalance,
  });

  static PlatformSubscriptionResult? tryParse(
    Map<String, dynamic> json, {
    required int bookId,
    required int chapterId,
  }) {
    final balance = json['balance'];
    final scoreBalance = json['score_balance'];
    final responseBookId = json['book_id'];
    final responseChapterId = json['chapter_id'];
    if (balance is! int ||
        balance < 0 ||
        (scoreBalance != null && scoreBalance is! int) ||
        (responseBookId != null &&
            (responseBookId is! int || responseBookId != bookId)) ||
        (responseChapterId != null &&
            (responseChapterId is! int || responseChapterId != chapterId))) {
      return null;
    }
    return PlatformSubscriptionResult(
      already: platformBool(json['already']),
      free: platformBool(json['free']),
      balance: balance,
      scoreBalance: scoreBalance as int?,
    );
  }

  final bool already;
  final bool free;
  final int balance;
  final int? scoreBalance;
}

class PlatformRechargeStatus {
  const PlatformRechargeStatus._(this.state, this.balance, this.score);

  static PlatformRechargeStatus? tryParse(
    Map<String, dynamic> json,
    String orderNumber,
  ) {
    final state = switch (json['status']) {
      'pending' => PlatformPaymentState.pending,
      'paid' => PlatformPaymentState.paid,
      'cancelled' => PlatformPaymentState.cancelled,
      'review' => PlatformPaymentState.review,
      'unavailable' => PlatformPaymentState.unavailable,
      _ => null,
    };
    final balance = json['balance'];
    final score = json['score'];
    if (json['ding'] != orderNumber ||
        state == null ||
        json['paid'] != (state == PlatformPaymentState.paid) ||
        balance is! int ||
        score is! int) {
      return null;
    }
    return PlatformRechargeStatus._(state, balance, score);
  }

  final PlatformPaymentState state;
  final int balance;
  final int score;
}
