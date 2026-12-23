import 'dart:typed_data';

import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_profile.dart';
import 'package:book/platform/platform_session.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _account = (id: 66001, token: 'captured-token');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });

  setUp(() async {
    await PlatformSession.save(
      token: _account.token,
      user: PlatformUser(ucode: _account.id, username: 'private-account'),
    );
  });

  tearDown(PlatformSession.clear);

  test(
    'GET profile uses captured bearer and rejects another account',
    () async {
      var responseCode = _account.id;
      final api = _api((request) {
        expect(request.method, 'GET');
        expect(request.queryParameters['r'], 'user/profile');
        expect(request.headers['Authorization'], 'Bearer captured-token');
        expect(request.headers['X-Token'], isNull);
        return _ok({
          'ucode': responseCode,
          'nickname': '',
          'avatar': '/uploads/current.webp',
        });
      });

      final profile = await api.fetchProfile(_account);
      expect(profile.ucode, 66001);
      expect(profile.nickname, isEmpty);
      expect(profile.avatar, 'https://shbook.top/uploads/current.webp');

      responseCode = 66002;
      await expectLater(
        api.fetchProfile(_account),
        throwsA(isA<PlatformApiException>()),
      );
    },
  );

  test(
    'nickname-only update sends just nickname and the captured bearer',
    () async {
      final api = _api((request) {
        expect(request.method, 'POST');
        expect(request.queryParameters['r'], 'user/profile');
        expect(request.headers['Authorization'], 'Bearer captured-token');
        final form = request.data as FormData;
        expect(form.fields.map((entry) => (entry.key, entry.value)).toList(), [
          ('nickname', '新昵称'),
        ]);
        expect(form.files, isEmpty);
        return _ok({
          'ucode': _account.id,
          'nickname': '新昵称',
          'avatar': '/avatar/existing.png',
        });
      });

      final result = await api.updateProfile(_account, nickname: ' 新昵称 ');
      expect(result.nickname, '新昵称');
      expect(result.avatar, 'https://shbook.top/avatar/existing.png');
    },
  );

  test(
    'avatar-only update infers safe file type and sends multipart avatar',
    () async {
      final api = _api((request) {
        expect(request.method, 'POST');
        expect(request.headers['Authorization'], 'Bearer captured-token');
        final form = request.data as FormData;
        expect(form.fields, isEmpty);
        expect(form.files, hasLength(1));
        expect(form.files.single.key, 'avatar');
        expect(form.files.single.value.filename, 'avatar.jpg');
        expect(form.files.single.value.contentType.toString(), 'image/jpeg');
        return _ok({
          'ucode': _account.id,
          'nickname': '旧公开名',
          'avatar': '/avatar/new.jpg',
        });
      });

      final result = await api.updateProfile(
        _account,
        avatar: XFile.fromData(
          Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
          name: 'untrusted-name.txt',
        ),
      );
      expect(result.avatar, 'https://shbook.top/avatar/new.jpg');
    },
  );

  test(
    'both fields update together and response must confirm sent fields',
    () async {
      final api = _api((request) {
        final form = request.data as FormData;
        expect(form.fields.map((entry) => (entry.key, entry.value)).toList(), [
          ('nickname', '并改名'),
        ]);
        expect(form.files.single.key, 'avatar');
        return _ok({
          'ucode': _account.id,
          'nickname': '并改名',
          'avatar': '/avatar/confirmed.png',
        });
      });
      final result = await api.updateProfile(
        _account,
        nickname: '并改名',
        avatar: XFile.fromData(
          Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
          name: 'picture.png',
        ),
      );
      expect(result.nickname, '并改名');
      expect(result.avatar, 'https://shbook.top/avatar/confirmed.png');
    },
  );

  test(
    'validates public nickname and image signature before sending',
    () async {
      var requests = 0;
      final api = _api((_) {
        requests++;
        return _ok({
          'ucode': _account.id,
          'nickname': 'private-account',
          'avatar': '',
        });
      });

      await expectLater(
        api.updateProfile(_account),
        throwsA(isA<PlatformApiException>()),
      );
      await expectLater(
        api.updateProfile(_account, nickname: 'private-account'),
        throwsA(isA<PlatformApiException>()),
      );
      await expectLater(
        api.updateProfile(_account, nickname: '公开昵称📖'),
        throwsA(
          isA<PlatformApiException>().having(
            (error) => error.message,
            'message',
            contains('不支持 Emoji'),
          ),
        ),
      );
      await expectLater(
        api.updateProfile(_account, nickname: 'reader@example.com'),
        throwsA(isA<PlatformApiException>()),
      );
      await expectLater(
        api.updateProfile(_account, nickname: '138 0013 8000'),
        throwsA(isA<PlatformApiException>()),
      );
      await expectLater(
        api.updateProfile(
          _account,
          avatar: XFile.fromData(
            Uint8List.fromList([1, 2, 3]),
            name: 'bad.jpg',
          ),
        ),
        throwsA(isA<PlatformApiException>()),
      );
      await expectLater(
        api.updateProfile(
          _account,
          avatar: XFile.fromData(
            Uint8List(platformProfileAvatarMaxBytes + 1),
            name: 'too-large.png',
          ),
        ),
        throwsA(isA<PlatformApiException>()),
      );
      expect(requests, 0);
    },
  );

  test(
    'returns HTTP-200 envelope validation messages without hiding them',
    () async {
      final api = _api((request) {
        expect(request.method, 'POST');
        return {'code': 422, 'msg': '旧账号暂不支持这个字符', 'data': null};
      });

      await expectLater(
        api.updateProfile(_account, nickname: '不支持字'),
        throwsA(
          isA<PlatformApiException>().having(
            (error) => error.message,
            'message',
            '旧账号暂不支持这个字符',
          ),
        ),
      );
    },
  );
}

PlatformApi _api(Map<String, Object?> Function(RequestOptions) handler) =>
    PlatformApi(
      dio: Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, interceptor) => interceptor.resolve(
              Response(requestOptions: request, data: handler(request)),
            ),
          ),
        ),
    );

Map<String, Object?> _ok(Map<String, Object?> data) => {
  'code': 0,
  'data': data,
};
