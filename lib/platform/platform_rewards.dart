import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_request_id.dart';

enum PlatformTicketCurrency {
  score('积分'),
  coins('金币');

  const PlatformTicketCurrency(this.label);

  final String label;
}

enum PlatformTicket {
  recommend('推荐票', 10),
  urge('催更票', 100),
  monthly('月票', 500, PlatformTicketCurrency.coins);

  const PlatformTicket(
    this.label,
    this.cost, [
    this.currency = PlatformTicketCurrency.score,
  ]);

  final String label;
  final int cost;
  final PlatformTicketCurrency currency;
}

class PlatformRewards {
  PlatformRewards._(this.score, this.coins, this.checkedIn, this.tickets);

  static const dailyCheckinScore = 50;

  final int score;
  final int? coins;
  final bool checkedIn;
  final Map<PlatformTicket, int> tickets;

  static PlatformRewards? tryParse(Object? data) {
    final wallet = platformMap(platformMap(data)['wallet']);
    final score = wallet['score'];
    final coins = wallet['coins'];
    final checkedIn = wallet['checked_in'];
    if (score is! int || checkedIn is! bool) return null;

    final counts = platformMap(wallet['tickets']);
    final tickets = <PlatformTicket, int>{};
    for (final type in PlatformTicket.values) {
      final count = counts[type.name];
      if (count is! int || count < 0) return null;
      tickets[type] = count;
    }
    return PlatformRewards._(
      score,
      coins is int && coins >= 0 ? coins : null,
      checkedIn,
      Map.unmodifiable(tickets),
    );
  }
}

class PlatformTicketExchange {
  const PlatformTicketExchange._(this.type, this.requestId, this.currency);

  factory PlatformTicketExchange.create(PlatformTicket type) =>
      PlatformTicketExchange._(type, newPlatformRequestId(), type.currency);

  final PlatformTicket type;
  final String requestId;

  // A legacy pending request may be replayed but must not opt in to coin spending.
  final PlatformTicketCurrency? currency;

  Map<String, String> toJson() => {
    'type': type.name,
    'request_id': requestId,
    if (currency case final value?) 'currency': value.name,
  };

  static PlatformTicketExchange? tryParse(Object? data) {
    final json = platformMap(data);
    final requestId = json['request_id'];
    if (requestId is! String || !isPlatformRequestId(requestId)) {
      return null;
    }
    for (final type in PlatformTicket.values) {
      if (type.name == json['type']) {
        final rawCurrency = json['currency'];
        if (rawCurrency != null && rawCurrency != type.currency.name) {
          return null;
        }
        return PlatformTicketExchange._(
          type,
          requestId,
          rawCurrency == null ? null : type.currency,
        );
      }
    }
    return null;
  }
}
