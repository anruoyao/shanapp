import 'dart:math';

import 'package:book/platform/platform_models.dart';

enum PlatformTicket {
  recommend('推荐票', 10),
  urge('催更票', 100),
  monthly('月票', 500);

  const PlatformTicket(this.label, this.cost);

  final String label;
  final int cost;
}

class PlatformRewards {
  PlatformRewards._(this.score, this.checkedIn, this.tickets);

  static const dailyCheckinScore = 50;

  final int score;
  final bool checkedIn;
  final Map<PlatformTicket, int> tickets;

  static PlatformRewards? tryParse(Object? data) {
    final wallet = platformMap(platformMap(data)['wallet']);
    final score = wallet['score'];
    final checkedIn = wallet['checked_in'];
    if (score is! int || checkedIn is! bool) return null;

    final counts = platformMap(wallet['tickets']);
    final tickets = <PlatformTicket, int>{};
    for (final type in PlatformTicket.values) {
      final count = counts[type.name];
      if (count is! int || count < 0) return null;
      tickets[type] = count;
    }
    return PlatformRewards._(score, checkedIn, Map.unmodifiable(tickets));
  }
}

class PlatformTicketExchange {
  const PlatformTicketExchange._(this.type, this.requestId);

  factory PlatformTicketExchange.create(PlatformTicket type) {
    final random = Random.secure();
    final requestId = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return PlatformTicketExchange._(type, requestId);
  }

  final PlatformTicket type;
  final String requestId;

  Map<String, String> toJson() => {'type': type.name, 'request_id': requestId};

  static PlatformTicketExchange? tryParse(Object? data) {
    final json = platformMap(data);
    final requestId = json['request_id'];
    if (requestId is! String ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(requestId)) {
      return null;
    }
    for (final type in PlatformTicket.values) {
      if (type.name == json['type']) {
        return PlatformTicketExchange._(type, requestId);
      }
    }
    return null;
  }
}
