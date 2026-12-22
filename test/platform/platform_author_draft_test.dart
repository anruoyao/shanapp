import 'package:book/platform/platform_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

const _account = (id: 8, token: 'owner-token');
const _createKey = '00112233445566778899aabbccddeeff';

Map<String, Object?> _draft({
  int id = 4294967296,
  String createKey = _createKey,
  int revision = 1,
  bool muted = false,
  String title = '第一章',
}) => {
  'id': id,
  'account_id': 8,
  'book_id': 42,
  'create_key': createKey,
  'title': title,
  'content': '云端正文',
  'author_say': '作者的话',
  'picker_muted': muted,
  'revision': revision,
  'updated_at': '2026-12-22 10:00:00',
  'updated_at_ms': 1797904800000,
};

void main() {
  test(
    'cloud draft API scopes every operation to the captured bearer account',
    () async {
      final requests = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests.add(options);
              final action = (options.data as Map?)?['action'];
              final Object responseData = switch (options.method) {
                'GET' => {
                  'account_id': 8,
                  'book_id': 42,
                  'drafts': [_draft()],
                },
                'POST' when action == 'save' => {
                  'account_id': 8,
                  'book_id': 42,
                  'draft': _draft(revision: 2, title: '改名后的章节'),
                },
                'POST' when action == 'mute' => {
                  'account_id': 8,
                  'book_id': 42,
                  'draft': _draft(muted: true),
                },
                'POST' when action == 'delete' => {
                  'account_id': 8,
                  'book_id': 42,
                  'create_key': _createKey,
                  'deleted': true,
                },
                _ => throw StateError('Unexpected request $action'),
              };
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {'code': 0, 'data': responseData},
                ),
              );
            },
          ),
        );
      final api = PlatformApi(dio: dio);

      final initial = await api.authorChapterDrafts(_account, 42);
      expect(initial.single.revision, 1);
      expect(initial.single.content, '云端正文');

      final saved = await api.saveAuthorChapterDraft(
        _account,
        bookId: 42,
        createKey: _createKey,
        title: '改名后的章节',
        content: '云端正文',
        authorNote: '作者的话',
        expectedRevision: 1,
      );
      expect(saved.title, '改名后的章节');
      expect(saved.revision, 2);

      final muted = await api.setAuthorChapterDraftMuted(
        _account,
        bookId: 42,
        createKey: _createKey,
        muted: true,
      );
      expect(muted.muted, isTrue);
      await api.deleteAuthorChapterDraft(
        _account,
        bookId: 42,
        createKey: _createKey,
      );

      expect(
        requests.map((request) => request.headers['Authorization']),
        everyElement('Bearer owner-token'),
      );
      expect(requests.map((request) => request.method), [
        'GET',
        'POST',
        'POST',
        'POST',
      ]);
      expect(requests.first.queryParameters, {
        'r': 'author/drafts',
        'book_id': 42,
        'include_muted': 1,
        'after_id': 0,
      });
      expect(requests[1].data, {
        'action': 'save',
        'book_id': 42,
        'create_key': _createKey,
        'title': '改名后的章节',
        'content': '云端正文',
        'author_say': '作者的话',
        'muted': 0,
        'expected_revision': 1,
      });
      expect(requests[2].data, {
        'action': 'mute',
        'book_id': 42,
        'create_key': _createKey,
        'muted': 1,
      });
    },
  );

  test(
    'cloud draft API rejects a response belonging to another account',
    () async {
      final api = PlatformApi(
        dio: Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                handler.resolve(
                  Response(
                    requestOptions: options,
                    data: {
                      'code': 0,
                      'data': {'account_id': 9, 'book_id': 42, 'drafts': []},
                    },
                  ),
                );
              },
            ),
          ),
      );
      await expectLater(
        api.authorChapterDrafts(_account, 42),
        throwsA(isA<PlatformApiException>()),
      );
    },
  );

  test('cloud draft API follows every cursor page', () async {
    final requests = <RequestOptions>[];
    final api = PlatformApi(
      dio: Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests.add(options);
              final afterId = options.queryParameters['after_id'];
              final Object data = afterId == 0
                  ? {
                      'account_id': 8,
                      'book_id': 42,
                      'drafts': [_draft(id: 4294967296, createKey: _createKey)],
                      'has_more': true,
                      'next_after_id': 4294967296,
                    }
                  : {
                      'account_id': 8,
                      'book_id': 42,
                      'drafts': [
                        _draft(
                          id: 4294967297,
                          createKey: 'fedcba98765432100123456789abcdef',
                        ),
                      ],
                      'has_more': false,
                      'next_after_id': 0,
                    };
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {'code': 0, 'data': data},
                ),
              );
            },
          ),
        ),
    );

    final drafts = await api.authorChapterDrafts(_account, 42);
    expect(drafts, hasLength(2));
    expect(requests, hasLength(2));
    expect(requests[1].queryParameters['after_id'], 4294967296);
  });
}
