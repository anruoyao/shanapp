import 'dart:convert';
import 'dart:typed_data';

import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_club.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

const _account = (id: 7001, token: 'app-account');
const _key = '0123456789abcdef0123456789abcdef';

void main() {
  test(
    'submit native topic as PHP multipart fields and file streams',
    () async {
      final files = [
        XFile.fromData(Uint8List.fromList([1, 2, 3]), name: 'a.jpg'),
        XFile.fromData(Uint8List.fromList([4, 5]), name: 'b.png'),
      ];
      var uploads = 0;
      final api = PlatformApi(
        dio: _dio((options, handler) async {
          _expectWrite(options, 'club/create');
          final form = options.data as FormData;
          expect(form.fields.map((e) => (e.key, e.value)), [
            ('type', 'recommendation'),
            ('title', '新书推荐'),
            ('body', '带图书单'),
            ('request_key', _key),
            ('book_ids[]', '11'),
            ('book_ids[]', '12'),
          ]);
          expect(form.files.map((e) => (e.key, e.value.length)), [
            ('images[]', 3),
            ('images[]', 2),
          ]);
          final wire = latin1.decode(await form.readAsBytes());
          expect('name="images[]"'.allMatches(wire), hasLength(2));
          expect(wire, contains(String.fromCharCodes([1, 2, 3])));
          expect(wire, contains(String.fromCharCodes([4, 5])));
          uploads++;
          _ok(options, handler, {
            'topic': {
              'id': 17,
              'title': '新书推荐',
              'images': [
                {'position': 1, 'url': '/club/media/202612/a.jpg'},
              ],
            },
          });
        }),
      );
      Future<int> publish() async {
        final topic = await api.createClubTopic(
          _account,
          type: 'recommendation',
          title: '新书推荐',
          body: '带图书单',
          requestKey: _key,
          images: files,
          bookIds: const [11, 12],
        );
        expect(
          topic.images.single.url,
          'https://shbook.top/club/media/202612/a.jpg',
        );
        return topic.id;
      }

      expect(await publish(), 17);
      expect(await publish(), 17);
      expect(uploads, 2, reason: 'retry rebuilds the form with the same key');
    },
  );

  test('reject oversized local images before sending a request', () async {
    final api = PlatformApi(dio: _dio((_, _) => fail('must not upload')));
    await expectLater(
      api.createClubTopic(
        _account,
        type: 'discussion',
        title: '标题',
        body: '正文',
        requestKey: _key,
        images: [
          XFile.fromData(Uint8List(PlatformClubUploadLimits.maxImageBytes + 1)),
        ],
      ),
      throwsA(
        isA<PlatformApiException>().having((error) => error.code, 'code', 422),
      ),
    );
  });

  test(
    'topic replies, reposts, and desired like state use JSON and bearer',
    () async {
      final api = PlatformApi(
        dio: _dio((options, handler) {
          final route = options.queryParameters['r'] as String;
          _expectWrite(options, route);
          expect(options.contentType, Headers.jsonContentType);
          if (route == 'club/like') {
            expect(options.data, {
              'target_type': 'topic',
              'target_id': 17,
              'liked': false,
              'request_key': _key,
            });
            _ok(options, handler, {'liked': false, 'like_count': 2});
          } else {
            final action = route.split('/').last;
            expect(options.data, {
              'topic_id': 17,
              'body': '讨论一下',
              'request_key': _key,
            });
            _ok(options, handler, {
              action: {'id': 29, 'topic_id': 17, 'body': '讨论一下'},
            });
          }
        }),
      );
      expect(
        (await api.replyToClubTopic(
          _account,
          topicId: 17,
          body: '讨论一下',
          requestKey: _key,
        )).id,
        29,
      );
      expect(
        (await api.repostClubTopic(
          _account,
          topicId: 17,
          body: '讨论一下',
          requestKey: _key,
        )).topicId,
        17,
      );
      final result = await api.setClubLike(
        _account,
        targetType: 'topic',
        targetId: 17,
        liked: false,
        requestKey: _key,
      );
      expect(result.liked, isFalse);
      expect(result.count, 2);
    },
  );

  test(
    'deletes the reviewed topic using the captured account and version',
    () async {
      var requests = 0;
      var replyId = 17;
      final api = PlatformApi(
        dio: _dio((options, handler) {
          requests++;
          _expectWrite(options, 'club/delete');
          expect(options.contentType, Headers.jsonContentType);
          expect(options.data, {'topic_id': 17, 'version': 4});
          _ok(options, handler, {'topic_id': replyId, 'deleted': true});
        }),
      );

      await api.deleteClubTopic(_account, topicId: 17, version: 4);
      replyId = 18;
      await expectLater(
        api.deleteClubTopic(_account, topicId: 17, version: 4),
        throwsA(isA<PlatformApiException>()),
      );
      await expectLater(
        api.deleteClubTopic(_account, topicId: 17, version: 0),
        throwsA(isA<PlatformApiException>().having((e) => e.code, 'code', 422)),
      );
      expect(requests, 2);
    },
  );

  test(
    'distinguishes missing delete capability from missing content',
    () async {
      var message = '接口不存在';
      final api = PlatformApi(
        dio: _dio((options, handler) {
          _expectWrite(options, 'club/delete');
          handler.resolve(
            Response(
              requestOptions: options,
              data: {'code': 404, 'msg': message},
            ),
          );
        }),
      );

      Future<void> remove() =>
          api.deleteClubTopic(_account, topicId: 17, version: 4);
      await expectLater(
        remove(),
        throwsA(isA<PlatformApiException>().having((e) => e.code, 'code', 501)),
      );
      message = '帖子不存在';
      await expectLater(
        remove(),
        throwsA(isA<PlatformApiException>().having((e) => e.code, 'code', 404)),
      );
    },
  );

  test(
    'reports upload gateway limits and expired HTTP authorization',
    () async {
      var status = 413;
      final api = PlatformApi(
        dio: _dio((options, handler) {
          handler.reject(
            DioException.badResponse(
              statusCode: status,
              requestOptions: options,
              response: Response<void>(
                requestOptions: options,
                statusCode: status,
              ),
            ),
          );
        }),
      );
      Future<PlatformClubTopic> publish() => api.createClubTopic(
        _account,
        type: 'discussion',
        title: '标题',
        body: '正文',
        requestKey: _key,
      );
      await expectLater(
        publish(),
        throwsA(isA<PlatformApiException>().having((e) => e.code, 'code', 413)),
      );
      status = 401;
      await expectLater(
        publish(),
        throwsA(
          isA<PlatformApiException>().having(
            (e) => e.unauthorized,
            'unauthorized',
            true,
          ),
        ),
      );
    },
  );
}

Dio _dio(InterceptorSendCallback callback) => Dio(
  BaseOptions(
    headers: {'Authorization': 'old', 'X-Token': 'old', 'Cookie': 'old'},
    queryParameters: {'token': 'old'},
  ),
)..interceptors.add(InterceptorsWrapper(onRequest: callback));

void _expectWrite(RequestOptions options, String route) {
  expect(options.uri.path, '/api/v1/index.php');
  expect(options.method, 'POST');
  expect(options.queryParameters, {'token': '', 'r': route});
  expect(options.headers['Authorization'], 'Bearer ${_account.token}');
  expect(options.headers['X-Token'], isNull);
  expect(options.headers['Cookie'], isNull);
}

void _ok(
  RequestOptions options,
  RequestInterceptorHandler handler,
  Map<String, Object> data,
) => handler.resolve(
  Response(requestOptions: options, data: {'code': 0, 'data': data}),
);
