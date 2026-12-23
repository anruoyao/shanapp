import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_book_reviews.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/book_review_fixtures.dart';

PlatformApi _api(Object? Function(RequestOptions) respond) => PlatformApi(
  dio:
      Dio(
          BaseOptions(
            headers: {
              'authorization': 'Bearer inherited',
              'X-Token': 'inherited-token',
              'Cookie': 'php=inherited',
            },
          ),
        )
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.resolve(
              Response<Object?>(
                requestOptions: options,
                data: respond(options),
              ),
            ),
          ),
        ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
  });
  tearDown(PlatformSession.clear);

  test(
    'JSON parses public totals, own private rows, media and scoped paging',
    () {
      final fixture = bookReviewPage(
        nextPage: 2,
        total: 32,
        publicCount: 31,
        captchaRequired: true,
        list: [
          bookReviewRow(
            avatar: '/avatars/a.png',
            replyCount: 3,
            latestReply: '这段也很精彩',
          ),
          bookReviewRow(id: 90, isPublic: false),
        ],
      );
      final page = PlatformBookReviewPage.fromJson(
        fixture,
        bookId: 72,
        page: 1,
      );
      expect(page.reviews.map((row) => row.id), [91, 90]);
      expect(page.nextPage, 2);
      expect(page.publicCount, 31);
      expect(page.captchaRequired, isTrue);
      expect(
        page.reviews.first.avatar,
        '${PlatformConfig.webBase}/avatars/a.png',
      );
      expect(page.reviews.first.authorCode, 701);
      expect(page.reviews.first.replyCount, 3);
      expect(page.reviews.first.latestReply, '这段也很精彩');
      expect(page.reviews.last.isPublic, isFalse);
      expect(
        () => PlatformBookReviewPage.fromJson(fixture, bookId: 73, page: 1),
        throwsFormatException,
      );
      expect(
        () => PlatformBookReviewPage.fromJson(fixture, bookId: 72, page: 2),
        throwsFormatException,
      );
    },
  );

  test(
    'uses JSON GET without inherited credentials, then current member bearer',
    () async {
      final requests = <RequestOptions>[];
      final api = _api((request) {
        requests.add(request);
        return {
          'code': 0,
          'data': bookReviewPage(
            page: request.queryParameters['page'] as int,
            list: [
              bookReviewRow(
                id: 22,
                text: '感谢阅读',
                quote: {'author': '甲书友', 'text': '<海港>'},
              ),
            ],
            review: request.queryParameters['r'] == 'book/reviews/detail'
                ? bookReviewRow()
                : null,
          ),
        };
      });
      await api.bookReviews(72, page: 2);
      await PlatformSession.save(
        token: 'actual',
        user: PlatformUser(ucode: 701),
      );
      final detail = await api.bookReviewReplies(91);
      expect(detail.review.id, 91);
      expect(detail.page.reviews.single.quote?.text, '<海港>');
      expect(requests, hasLength(2));
      expect(requests[0].queryParameters, {
        'r': 'book/reviews',
        'book_id': 72,
        'page': 2,
      });
      expect(requests[1].queryParameters, {
        'r': 'book/reviews/detail',
        'review_id': 91,
        'page': 1,
      });
      expect(requests[0].headers['Authorization'], isNull);
      expect(requests[1].headers['Authorization'], 'Bearer actual');
      for (final request in requests) {
        expect(request.uri.path, '/api/v1/index.php');
        expect(request.method, 'GET');
        expect(request.responseType, ResponseType.json);
        expect(request.headers['Cookie'], isNull);
        expect(request.headers['X-Token'], isNull);
      }
    },
  );

  test(
    'publishes book review and optional scoped quote with JSON POST only',
    () async {
      final requests = <RequestOptions>[];
      final api = _api((request) {
        requests.add(request);
        final review = request.queryParameters['r'] == 'book/reviews';
        return {
          'code': 0,
          'data': {
            'id': review ? 95 : 30,
            if (review) 'book_id': 72 else 'review_id': 91,
            'is_public': !review,
          },
        };
      });
      await expectLater(
        api.publishBookReview(72, '无权发表'),
        throwsA(isA<PlatformApiException>().having((e) => e.code, 'code', 401)),
      );
      await PlatformSession.save(
        token: 'writer',
        user: PlatformUser(ucode: 701),
      );
      await expectLater(
        api.publishBookReview(72, '😀' * 361),
        throwsA(isA<PlatformApiException>().having((e) => e.code, 'code', 422)),
      );
      final created = await api.publishBookReview(72, '  写了想法😀  ');
      final reply = await api.publishBookReviewReply(91, '感谢回复', replyId: 22);
      expect(created.id, 95);
      expect(created.isPublic, isFalse);
      expect(reply.id, 30);
      expect(reply.isPublic, isTrue);
      expect(requests, hasLength(2));
      expect(requests[0].queryParameters, {'r': 'book/reviews'});
      expect(requests[0].data, {'book_id': 72, 'text': '写了想法😀'});
      expect(requests[1].queryParameters, {'r': 'book/reviews/detail'});
      expect(requests[1].data, {
        'review_id': 91,
        'reply_id': 22,
        'text': '感谢回复',
      });
      for (final request in requests) {
        expect(request.method, 'POST');
        expect(request.contentType, Headers.jsonContentType);
        expect(request.headers['Authorization'], 'Bearer writer');
        expect(request.headers['X-Token'], isNull);
        expect(request.headers['Cookie'], isNull);
      }
    },
  );

  test(
    'fetches authenticated PNG and only sends entered captcha with publication',
    () async {
      final requests = <RequestOptions>[];
      final api = _api((request) {
        requests.add(request);
        if (request.queryParameters['r'] == 'book/reviews/captcha') {
          return {'code': 0, 'data': bookReviewCaptcha()};
        }
        return {
          'code': 0,
          'data': {'id': 92, 'review_id': 91, 'is_public': true},
        };
      });
      await expectLater(
        api.bookReviewCaptcha(bookId: 72),
        throwsA(isA<PlatformApiException>().having((e) => e.code, 'code', 401)),
      );
      await PlatformSession.save(
        token: 'writer',
        user: PlatformUser(ucode: 701),
      );
      final challenge = await api.bookReviewCaptcha(reviewId: 91);
      expect(challenge?.id, bookReviewCaptchaId);
      expect(challenge?.image, isNotEmpty);
      expect(challenge?.codeLength, 5);
      await api.publishBookReviewReply(
        91,
        '有验证码的回复',
        captcha: (id: challenge!.id, code: ' AXP21 '),
      );
      expect(requests[0].queryParameters, {'r': 'book/reviews/captcha'});
      expect(requests[0].data, {'review_id': 91});
      expect(requests[1].data, {
        'review_id': 91,
        'text': '有验证码的回复',
        'captcha_id': bookReviewCaptchaId,
        'captcha_code': 'AXP21',
      });
      for (final request in requests) {
        expect(request.method, 'POST');
        expect(request.contentType, Headers.jsonContentType);
        expect(request.headers['Authorization'], 'Bearer writer');
      }
      final malformed = bookReviewCaptcha()..['image_png'] = 'ZmFrZQ==';
      expect(
        () => PlatformBookReviewCaptcha.fromJson(malformed),
        throwsFormatException,
      );
    },
  );

  test(
    'no WAP fallback or false success when API is missing or malformed',
    () async {
      var requestCount = 0;
      final api = _api((request) {
        requestCount++;
        expect(request.uri.path, '/api/v1/index.php');
        if (request.method == 'GET') return {'code': 404, 'msg': '接口不存在'};
        return {
          'code': 0,
          'data': {'id': 95, 'book_id': 99, 'is_public': true},
        };
      });
      await expectLater(
        api.bookReviews(72),
        throwsA(
          isA<PlatformApiException>().having(
            (e) => e.message,
            'message',
            '服务器暂未开放原生书评',
          ),
        ),
      );
      await PlatformSession.save(
        token: 'writer',
        user: PlatformUser(ucode: 701),
      );
      await expectLater(
        api.publishBookReview(72, '正文'),
        throwsA(
          isA<PlatformApiException>().having(
            (e) => e.message,
            'message',
            contains('未能确认'),
          ),
        ),
      );
      expect(requestCount, 2);
    },
  );
}
