import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_request_id.dart';
import 'package:book/platform/platform_rewards.dart';

class PlatformBookSupport {
  PlatformBookSupport._(this.tickets, this.tipCoins, this.fans);

  final Map<PlatformTicket, int> tickets;
  final int? tipCoins;
  final List<({String nickname, int coins})> fans;

  static PlatformBookSupport? tryParse(Object? value) {
    final json = platformMap(value);
    final tickets = <PlatformTicket, int>{};
    for (final ticket in PlatformTicket.values) {
      final count = json[ticket.name];
      if (count is int && count >= 0) tickets[ticket] = count;
    }
    final tips = platformMap(json['tips']);
    final coins = tips['coins'];
    final tipCoins = coins is int && coins >= 0 ? coins : null;
    if (tickets.isEmpty && tipCoins == null) return null;

    final fans = <({String nickname, int coins})>[];
    if (tipCoins != null) {
      for (final fan in platformMapList(tips['fans'])) {
        final nickname = platformStr(fan['nickname']).trim();
        final amount = int.tryParse(platformStr(fan['coins']));
        if (amount == null || amount <= 0) continue;
        fans.add((nickname: nickname.isEmpty ? '书友' : nickname, coins: amount));
      }
    }
    return PlatformBookSupport._(
      Map.unmodifiable(tickets),
      tipCoins,
      List.unmodifiable(fans),
    );
  }

  Map<String, Object> toJson() => {
    for (final entry in tickets.entries) entry.key.name: entry.value,
    if (tipCoins case final coins?)
      'tips': {
        'coins': coins,
        'fans': [
          for (final fan in fans)
            {'nickname': fan.nickname, 'coins': fan.coins},
        ],
      },
  };
}

class PlatformSupportRequest {
  const PlatformSupportRequest._(
    this.bookId,
    this.requestId, {
    this.ticket,
    this.coins,
  });

  factory PlatformSupportRequest.vote(int bookId, PlatformTicket ticket) =>
      PlatformSupportRequest._(bookId, newPlatformRequestId(), ticket: ticket);

  factory PlatformSupportRequest.tip(int bookId, int coins) {
    RangeError.checkValueInInterval(coins, 1, maxTipCoins, 'coins');
    return PlatformSupportRequest._(
      bookId,
      newPlatformRequestId(),
      coins: coins,
    );
  }

  static const maxTipCoins = 1000000;

  final int bookId;
  final String requestId;
  final PlatformTicket? ticket;
  final int? coins;

  String get description =>
      ticket == null ? '打赏 $coins 金币' : '投 1 张${ticket!.label}';

  Map<String, Object> toJson() => {
    'book_id': bookId,
    'request_id': requestId,
    if (ticket case final ticket?) 'type': ticket.name,
    'coins': ?coins,
  };

  static PlatformSupportRequest? tryParse(Object? value, int bookId) {
    final json = platformMap(value);
    final requestId = json['request_id'];
    if (json['book_id'] != bookId ||
        requestId is! String ||
        !isPlatformRequestId(requestId)) {
      return null;
    }
    final coins = json['coins'];
    if (coins is int &&
        coins >= 1 &&
        coins <= maxTipCoins &&
        !json.containsKey('type')) {
      return PlatformSupportRequest._(bookId, requestId, coins: coins);
    }
    if (!json.containsKey('coins')) {
      for (final ticket in PlatformTicket.values) {
        if (json['type'] == ticket.name) {
          return PlatformSupportRequest._(bookId, requestId, ticket: ticket);
        }
      }
    }
    return null;
  }
}

class PlatformSupportResult {
  const PlatformSupportResult(this.wallet, this.support);

  final PlatformRewards? wallet;
  final PlatformBookSupport? support;

  factory PlatformSupportResult.fromJson(Object? value) =>
      PlatformSupportResult(
        PlatformRewards.tryParse(value),
        PlatformBookSupport.tryParse(platformMap(value)['book']),
      );
}
