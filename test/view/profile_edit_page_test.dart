import 'dart:async';
import 'dart:typed_data';

import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_profile.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/profile_edit_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _profileOwner = (id: 66001, token: 'token-first');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });

  setUp(() async {
    await PlatformSession.save(
      token: _profileOwner.token,
      user: PlatformUser(
        ucode: _profileOwner.id,
        username: 'private-login',
        nickname: '旧缓存昵称',
        avatar: '/cached.jpg',
        jinbi: 318,
        score: 73,
      ),
    );
  });

  tearDown(PlatformSession.clear);

  testWidgets(
    'loads only the public nickname and merges confirmed changes safely',
    (tester) async {
      final requests = <RequestOptions>[];
      final fixture = _Fixture(
        onRequest: (request) {
          requests.add(request);
          if (request.method == 'GET') {
            return _success({
              'ucode': _profileOwner.id,
              'nickname': '旧公开昵称',
              'avatar': '/public-avatar.png',
            });
          }
          final form = request.data as FormData;
          expect(
            form.fields.map((entry) => (entry.key, entry.value)).toList(),
            [('nickname', '海边读者')],
          );
          expect(form.files, isEmpty);
          return _success({
            'ucode': _profileOwner.id,
            'nickname': '海边读者',
            'avatar': '/public-avatar.png',
          });
        },
      );
      await _open(tester, fixture.api);
      expect(requests, hasLength(1));
      expect(requests.single.headers['Authorization'], 'Bearer token-first');

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('profile-edit-nickname')),
      );
      expect(field.controller!.text, '旧公开昵称');
      await tester.enterText(
        find.byKey(const ValueKey('profile-edit-nickname')),
        '海边读者',
      );
      await tester.tap(find.text('保存修改'));
      await tester.pumpAndSettle();

      expect(requests, hasLength(2));
      expect(requests.last.headers['Authorization'], 'Bearer token-first');
      expect(PlatformSession.revision, 1);
      expect(PlatformSession.user!.nickname, '海边读者');
      expect(
        PlatformSession.user!.avatar,
        'https://shbook.top/public-avatar.png',
      );
      expect(PlatformSession.user!.username, 'private-login');
      expect(PlatformSession.user!.jinbi, 318);
      expect(PlatformSession.user!.score, 73);
      expect(find.text('打开编辑'), findsOneWidget);
    },
  );

  testWidgets('empty legacy public name is not seeded from private login', (
    tester,
  ) async {
    final fixture = _Fixture(
      onRequest: (_) =>
          _success({'ucode': _profileOwner.id, 'nickname': '', 'avatar': ''}),
    );
    await _open(tester, fixture.api);
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('profile-edit-nickname')),
    );
    expect(field.controller!.text, isEmpty);
    expect(PlatformSession.user!.nickname, isEmpty);
    expect(PlatformSession.user!.username, 'private-login');
  });

  testWidgets('upload failure keeps the typed nickname and selected image', (
    tester,
  ) async {
    var accept = false;
    final forms = <FormData>[];
    final fixture = _Fixture(
      onRequest: (request) {
        if (request.method == 'GET') {
          return _success({
            'ucode': _profileOwner.id,
            'nickname': '原公开名',
            'avatar': '',
          });
        }
        forms.add(request.data as FormData);
        if (!accept) return {'code': 422, 'msg': '昵称暂不可用'};
        return _success({
          'ucode': _profileOwner.id,
          'nickname': '更新后的名字',
          'avatar': '/avatar/confirmed.png',
        });
      },
    );
    final png = XFile.fromData(
      Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
      name: 'picked.png',
    );
    await _open(tester, fixture.api, pickAvatar: () async => png);
    await tester.enterText(
      find.byKey(const ValueKey('profile-edit-nickname')),
      '更新后的名字',
    );
    await tester.tap(find.byKey(const ValueKey('profile-edit-avatar')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();

    expect(find.text('昵称暂不可用'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('profile-edit-nickname')),
          )
          .controller!
          .text,
      '更新后的名字',
    );
    expect(forms, hasLength(1));
    expect(
      forms.single.fields.map((entry) => (entry.key, entry.value)).toList(),
      [('nickname', '更新后的名字')],
    );
    expect(forms.single.files.single.key, 'avatar');

    accept = true;
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();
    expect(forms, hasLength(2));
    expect(forms.last.files.single.key, 'avatar');
    expect(
      PlatformSession.user!.avatar,
      'https://shbook.top/avatar/confirmed.png',
    );
    expect(find.text('打开编辑'), findsOneWidget);
  });

  testWidgets('ignores an in-flight snapshot after account switch', (
    tester,
  ) async {
    final response = Completer<PlatformUserProfile>();
    final api = _DelayedProfileApi(response.future);
    await _open(tester, api, settle: false);
    expect(api.requestedAccount, _profileOwner);

    await PlatformSession.save(
      token: 'token-second',
      user: PlatformUser(
        ucode: 66002,
        username: 'other-private-login',
        nickname: '其他账号',
        jinbi: 919,
      ),
    );
    await tester.pump();
    response.complete(
      const PlatformUserProfile(
        ucode: 66001,
        nickname: '过期响应',
        avatar: 'https://shbook.top/old.png',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('登录状态已变化，请返回后重新打开个人资料'), findsOneWidget);
    expect(PlatformSession.account, (id: 66002, token: 'token-second'));
    expect(PlatformSession.user!.nickname, '其他账号');
    expect(PlatformSession.user!.jinbi, 919);
  });
}

Future<void> _open(
  WidgetTester tester,
  PlatformApi api, {
  ProfileAvatarPicker? pickAvatar,
  bool settle = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ProfileEditPage(api: api, pickAvatar: pickAvatar),
                ),
              ),
              child: const Text('打开编辑'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开编辑'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

class _Fixture {
  _Fixture({required this.onRequest}) {
    api = PlatformApi(
      dio: Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) => handler.resolve(
              Response(requestOptions: request, data: onRequest(request)),
            ),
          ),
        ),
    );
  }

  final Object? Function(RequestOptions) onRequest;
  late final PlatformApi api;
}

class _DelayedProfileApi extends PlatformApi {
  _DelayedProfileApi(this.response) : super(dio: Dio());

  final Future<PlatformUserProfile> response;
  PlatformAccount? requestedAccount;

  @override
  Future<PlatformUserProfile> fetchProfile(
    PlatformAccount account, {
    CancelToken? cancelToken,
  }) {
    requestedAccount = account;
    return response;
  }
}

Map<String, Object?> _success(Map<String, Object?> profile) => {
  'code': 0,
  'data': profile,
};
