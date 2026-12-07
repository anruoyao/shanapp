import 'dart:convert';

import 'package:book/common/local_store.dart';
import 'package:book/platform/html_text.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_paragraph_comments.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'distinguishes an unpublished comment API from a missing chapter',
    () async {
      SharedPreferences.setMockInitialValues({});
      await SpUtil.getInstance();
      var message = '接口不存在';
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {'code': 404, 'msg': message, 'data': null},
                ),
              );
            },
          ),
        );
      final api = PlatformApi(dio: dio);

      await expectLater(
        api.paragraphCommentSummary(123),
        throwsA(
          isA<PlatformApiException>().having(
            (error) => error.message,
            'message',
            '服务器暂未开放段落评论',
          ),
        ),
      );
      message = '章节不存在';
      await expectLater(
        api.paragraphCommentSummary(123),
        throwsA(
          isA<PlatformApiException>().having(
            (error) => error.message,
            'message',
            '章节不存在',
          ),
        ),
      );
    },
  );

  test(
    'parses comment avatars and ownership while preserving old payloads',
    () {
      final comment = PlatformParagraphComment.fromJson({
        'id': 7,
        'author': '读者甲',
        'avatar': 'https://shbook.top/avatar.jpg',
        'is_mine': true,
        'text': '这段写得很好',
        'created_at': '2026-05-17 18:24:46',
      });

      expect(comment.avatar, 'https://shbook.top/avatar.jpg');
      expect(comment.isMine, isTrue);
      expect(comment.author, '读者甲');

      final oldPayload = PlatformParagraphComment.fromJson({
        'id': 8,
        'author': '旧接口读者',
        'text': '兼容旧接口',
        'created_at': '2026-05-17 18:24:46',
      });
      expect(oldPayload.avatar, isEmpty);
      expect(oldPayload.isMine, isFalse);
    },
  );

  PlatformParagraph paragraph(int number, String text) => PlatformParagraph(
    number,
    sha256.convert(utf8.encode(text)).toString(),
    0,
  );

  test(
    'matches reader text to web paragraph numbers across image-only gaps',
    () {
      final body = htmlToPlainText(
        '<div id="bodybox"><p>　第一段&nbsp;&amp;引号</p>'
        '<p><img src="cover.png"></p><p>第二段</p></div>',
      );
      final published = [paragraph(1, '第一段&引号'), paragraph(3, '第二段')];

      expect(PlatformParagraph.match(body, published), published);
    },
  );

  test('rejects reordered, inserted, or edited paragraphs', () {
    final published = [paragraph(1, '第一段'), paragraph(2, '第二段')];

    expect(PlatformParagraph.match('第二段\n第一段', published), isEmpty);
    expect(PlatformParagraph.match('新的一段\n第一段\n第二段', published), isEmpty);
    expect(PlatformParagraph.match('第一段\n第二段。', published), isEmpty);
  });
}
