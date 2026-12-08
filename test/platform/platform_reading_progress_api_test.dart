import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });

  test(
    'reading progress GET/POST use isolated contract and account owner',
    () async {
      final requests = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests.add(options);
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {
                    'code': 0,
                    'msg': 'ok',
                    'data': {
                      'progress': {
                        'book_id': 42,
                        'chapter_id': 0,
                        'offset': 0,
                        'updated_at': options.method == 'GET' ? 0 : 99,
                      },
                    },
                  },
                ),
              );
            },
          ),
        );
      await SpUtil.putString(PrefsKeys.platformToken, 'secret');
      await SpUtil.putObject(PrefsKeys.platformUser, {'ucode': 7});
      final api = PlatformApi(dio: dio);

      final loaded = await api.readingProgress(
        42,
        account: PlatformSession.account,
      );
      expect(loaded.progress?.chapterId, 0);
      expect(loaded.progress?.updatedAt, 0);
      await api.saveReadingProgress(
        const PlatformReadingProgress(
          bookId: 42,
          chapterId: 3,
          offset: 17,
          updatedAt: 99,
        ),
        account: PlatformSession.account,
      );

      expect(requests, hasLength(2));
      expect(requests[0].queryParameters, {
        'r': 'reading-progress',
        'book_id': 42,
        'owner': 7,
      });
      expect(requests[0].headers['Authorization'], 'Bearer secret');
      expect(requests[1].method, 'POST');
      expect(requests[1].data, {
        'book_id': 42,
        'chapter_id': 3,
        'offset': 17,
        'updated_at': 99,
        'owner': 7,
      });
      expect(requests[1].headers['Authorization'], 'Bearer secret');
    },
  );

  test('parses tombstone and rejects malformed progress', () async {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'code': 0,
                'msg': 'ok',
                'data': {'progress': null, 'deleted_at': 123},
              },
            ),
          ),
        ),
      );
    final result = await PlatformApi(dio: dio).readingProgress(42);
    expect(result.progress, isNull);
    expect(result.deletedAt, 123);

    expect(
      PlatformReadingProgress.tryParse({
        'book_id': 42,
        'chapter_id': 2,
        'offset': 5,
        'updated_at': 0,
      }, 42)?.updatedAt,
      0,
    );
    expect(
      PlatformReadingProgress.tryParse({
        'book_id': 42,
        'chapter_id': 0,
        'offset': 1,
        'updated_at': 1,
      }, 42),
      isNull,
    );
  });
}
