import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_rewards.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

const _account = (id: 7, token: 'test-token');

Map<String, Object> _wallet(
  int score, {
  bool checkedIn = true,
  int recommend = 0,
  int? coins,
}) => {
  'wallet': {
    'score': score,
    'coins': ?coins,
    'checked_in': checkedIn,
    'tickets': {'recommend': recommend, 'urge': 2, 'monthly': 3},
  },
};

void main() {
  test('reads wallet balances and the server check-in state', () {
    final rewards = PlatformRewards.tryParse(
      _wallet(90, checkedIn: false, coins: 502),
    );
    expect(rewards?.coins, 502);
    expect(PlatformRewards.tryParse(_wallet(90))?.coins, isNull);
    expect(rewards?.score, 90);
    expect(rewards?.checkedIn, false);
    expect(rewards?.tickets, {
      PlatformTicket.recommend: 0,
      PlatformTicket.urge: 2,
      PlatformTicket.monthly: 3,
    });
    expect(PlatformRewards.tryParse(_wallet(90, recommend: -1)), isNull);
    expect(
      PlatformRewards.tryParse({
        'wallet': {'score': 90},
      }),
      isNull,
    );
    expect(PlatformTicket.values.map((ticket) => ticket.cost), [10, 100, 500]);
  });

  test(
    'uses the App wallet routes and preserves the exchange ID on retry',
    () async {
      final requests = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests.add(options);
              final route = options.queryParameters['r'];
              final data = switch (route) {
                'wallet' => _wallet(0, checkedIn: false),
                'wallet/checkin' => _wallet(50),
                _ => _wallet(40, recommend: 1),
              };
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {'code': 0, 'data': data},
                ),
              );
            },
          ),
        );
      final api = PlatformApi(dio: dio);
      final exchange = PlatformTicketExchange.create(PlatformTicket.recommend);
      final restored = PlatformTicketExchange.tryParse(exchange.toJson())!;

      expect((await api.rewards(_account)).checkedIn, false);
      expect((await api.checkIn(_account)).score, 50);
      expect((await api.exchangeTicket(_account, exchange)).score, 40);
      expect(
        (await api.exchangeTicket(_account, restored)).tickets[exchange.type],
        1,
      );
      expect(requests.map((request) => request.queryParameters['r']), [
        'wallet',
        'wallet/checkin',
        'wallet/exchange',
        'wallet/exchange',
      ]);
      expect(requests.map((request) => request.method), [
        'GET',
        'POST',
        'POST',
        'POST',
      ]);
      expect(
        requests.map((request) => request.headers['Authorization']),
        everyElement('Bearer test-token'),
      );
      expect(requests[1].data, isEmpty);
      expect(requests[2].data, {
        'type': 'recommend',
        'currency': 'score',
        'request_id': matches(r'^[0-9a-f]{32}$'),
      });
      expect(requests[3].data, requests[2].data);
    },
  );

  test('new monthly exchanges opt into coins, legacy retries do not', () async {
    final requests = <RequestOptions>[];
    final api = PlatformApi(
      dio: Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests.add(options);
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {'code': 0, 'data': _wallet(90, coins: 2)},
                ),
              );
            },
          ),
        ),
    );
    final exchange = PlatformTicketExchange.create(PlatformTicket.monthly);
    final payload = exchange.toJson();
    expect(payload['currency'], 'coins');
    final restored = PlatformTicketExchange.tryParse(payload)!;
    expect((await api.exchangeTicket(_account, restored)).coins, 2);
    expect(requests.single.data, payload);

    final legacyPayload = {...payload}..remove('currency');
    final legacy = PlatformTicketExchange.tryParse(legacyPayload)!;
    await api.exchangeTicket(_account, legacy);
    expect(requests.last.data, legacyPayload);
  });

  test('wallet conflicts preserve the authoritative balances', () async {
    var attempts = 0;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final message = attempts++ == 0 ? '今日已签到' : '积分不足';
            handler.resolve(
              Response(
                requestOptions: options,
                data: {'code': 409, 'msg': message, 'data': _wallet(9)},
              ),
            );
          },
        ),
      );
    final api = PlatformApi(dio: dio);
    await expectLater(
      api.checkIn(_account),
      throwsA(
        isA<PlatformApiException>()
            .having((error) => error.message, 'message', '今日已签到')
            .having(
              (error) => PlatformRewards.tryParse(error.data)?.checkedIn,
              'checkedIn',
              true,
            ),
      ),
    );
    await expectLater(
      api.exchangeTicket(
        _account,
        PlatformTicketExchange.create(PlatformTicket.recommend),
      ),
      throwsA(
        isA<PlatformApiException>()
            .having((error) => error.message, 'message', '积分不足')
            .having(
              (error) => PlatformRewards.tryParse(error.data)?.score,
              'score',
              9,
            ),
      ),
    );
  });
}
