import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });

  test(
    'allChapters filters malformed/duplicate IDs and stops on a clamp',
    () async {
      final requests = <int>[];
      final api = _api((requested) {
        requests.add(requested);
        return switch (requested) {
          1 => _page(1, 4, [101, '102', 0, -1, 'bad', 10.5, 101]),
          2 => _page(2, 4, [102, 103]),
          // Authors deleted chapters between requests. Page 3 clamps to 2.
          3 => _page(2, 2, [103, 104]),
          _ => throw StateError('Unexpected catalog page $requested'),
        };
      });

      final chapters = await api.allChapters(42);
      expect(chapters.map((chapter) => chapter.id), [101, 102, 103, 104]);
      expect(requests, [1, 2, 3]);
    },
  );

  test(
    'allChapters honors a smaller page count before sending another request',
    () async {
      final requests = <int>[];
      final api = _api((requested) {
        requests.add(requested);
        return switch (requested) {
          1 => _page(1, 4, [101, 102]),
          2 => _page(2, 2, [103]),
          _ => throw StateError('Unexpected catalog page $requested'),
        };
      });

      final chapters = await api.allChapters(42);
      expect(chapters.map((chapter) => chapter.id), [101, 102, 103]);
      expect(requests, [1, 2]);
    },
  );

  test(
    'allChapters rejects invalid request and mismatched response book IDs',
    () async {
      var requests = 0;
      final api = _api((requested) {
        requests++;
        return _page(requested, 2, [
          100 + requested,
        ], bookId: requested == 1 ? 42 : 43);
      });

      await expectLater(
        api.allChapters(0),
        throwsA(isA<PlatformApiException>()),
      );
      expect(requests, 0);
      await expectLater(
        api.allChapters(42),
        throwsA(isA<PlatformApiException>()),
      );
      expect(requests, 2);
    },
  );
}

PlatformApi _api(Map<String, Object> Function(int) page) => PlatformApi(
  dio: Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.queryParameters['r'], 'catalog');
          expect(options.queryParameters['id'], 42);
          expect(options.queryParameters['page_size'], 500);
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'code': 0,
                'data': page(options.queryParameters['page'] as int),
              },
            ),
          );
        },
      ),
    ),
);

Map<String, Object> _page(
  int page,
  int pages,
  List<Object> ids, {
  int bookId = 42,
}) => {
  'book_id': bookId,
  'page': page,
  'pages': pages,
  'list': [
    for (final id in ids) {'id': id},
  ],
};
