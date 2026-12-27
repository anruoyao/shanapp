import 'dart:convert';

import 'package:book/common/app_log.dart';
import 'package:book/entity/book.dart';
import 'package:book/platform/platform_activity.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_book_reviews.dart';
import 'package:book/platform/platform_book_support.dart';
import 'package:book/platform/platform_club.dart';
import 'package:book/platform/platform_club_wap.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_paragraph_comments.dart';
import 'package:book/platform/platform_payment.dart';
import 'package:book/platform/platform_profile.dart';
import 'package:book/platform/platform_public_profile.dart';
import 'package:book/platform/platform_rewards.dart';
import 'package:book/platform/platform_session.dart';
import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart' show XFile;

/// 平台接口业务错误（`code != 0`）或网络错误。
class PlatformApiException implements Exception {
  PlatformApiException(this.code, this.message, [this.data]);

  final int code;
  final String message;
  final Object? data;

  bool get unauthorized => code == 401;

  @override
  String toString() => message.isEmpty ? '请求失败（$code）' : message;
}

const _paragraphCommentsRoute = 'chapter/paragraph-comments';
const _shelfSyncRoute = 'shelf/sync';
const _readingProgressRoute = 'reading-progress';
const _bookReviewsRoute = 'book/reviews';
const _bookReviewDetailRoute = 'book/reviews/detail';
const _bookReviewCaptchaRoute = 'book/reviews/captcha';
const _userProfileRoute = 'user/profile';

/// 小说平台 App API 客户端。
///
/// 统一返回 `{code, msg, data}`，`code == 0` 表示成功；
/// 登录后自动携带 `Authorization: Bearer <token>`。
class PlatformApi {
  PlatformApi({Dio? dio, PlatformActivity? activity})
    : _dio = dio ?? _buildDio(),
      activity = activity ?? PlatformActivity.instance;

  static final PlatformApi instance = PlatformApi();

  final Dio _dio;
  final PlatformActivity activity;

  static Dio _buildDio() => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      responseType: ResponseType.json,
    ),
  );

  // ---- 书城 / 内容 ----------------------------------------------------------

  Future<PlatformHome> home({String? channel}) async => PlatformHome.fromJson(
    platformMap(
      await _get('home', {'channel': channel ?? PlatformConfig.appChannel}),
    ),
  );

  Future<List<PlatformCategory>> categories({String? channel}) async {
    final data = platformMap(
      await _get('categories', {
        'channel': channel ?? PlatformConfig.appChannel,
      }),
    );
    return [
      for (final item in platformMapList(data['list']))
        PlatformCategory.fromJson(item),
    ];
  }

  Future<PlatformCategoryStore> categoryStore(
    int categoryId, {
    String? channel,
  }) async => PlatformCategoryStore.fromJson(
    platformMap(
      await _get('category/store', {
        'category_id': categoryId,
        'channel': channel ?? PlatformConfig.appChannel,
      }),
    ),
  );

  Future<PlatformBookPage> books({
    int categoryId = 0,
    String sort = 'update',
    String state = 'all',
    int page = 1,
    String? channel,
  }) async => PlatformBookPage.fromJson(
    platformMap(
      await _get('books', {
        'category_id': categoryId,
        'sort': sort,
        'state': state,
        'page': page,
        'channel': channel ?? PlatformConfig.appChannel,
      }),
    ),
  );

  Future<List<PlatformBook>> rank({
    String type = 'sale',
    String period = 'week',
    String? channel,
    int categoryId = 0,
    bool signedOnly = false,
  }) async {
    final data = platformMap(
      await _get('rank', {
        'type': type,
        'period': period,
        'channel': channel == null || channel.isEmpty
            ? PlatformConfig.appChannel
            : channel,
        if (signedOnly) 'signed': 1,
        'category_id': categoryId,
      }),
    );
    return [
      for (final item in platformMapList(data['list']))
        PlatformBook.fromJson(item),
    ];
  }

  Future<PlatformBookPage> search(
    String keyword, {
    int page = 1,
    String? channel,
  }) async => PlatformBookPage.fromJson(
    platformMap(
      await _get('search', {
        'q': keyword,
        'page': page,
        'channel': channel ?? PlatformConfig.appChannel,
      }),
    ),
  );

  Future<PlatformBookDetail> book(int bookId) async =>
      PlatformBookDetail.fromJson(
        platformMap(await _get('book', {'id': bookId})),
      );

  Future<PlatformBookReviewPage> bookReviews(int bookId, {int page = 1}) async {
    if (bookId <= 0) throw PlatformApiException(-1, '平台书籍缺少有效 ID');
    if (page <= 0) throw PlatformApiException(-1, '书评页码无效');
    try {
      return PlatformBookReviewPage.fromJson(
        await _send(
          _bookReviewsRoute,
          query: {'book_id': bookId, 'page': page},
          authToken: PlatformSession.token,
        ),
        bookId: bookId,
        page: page,
      );
    } on FormatException {
      throw PlatformApiException(-1, '书评列表返回格式异常');
    }
  }

  Future<PlatformBookReviewDetail> bookReviewReplies(
    int reviewId, {
    int page = 1,
  }) async {
    if (reviewId <= 0) throw PlatformApiException(-1, '书评 ID 无效');
    if (page <= 0) throw PlatformApiException(-1, '回复页码无效');
    try {
      return PlatformBookReviewDetail.fromJson(
        await _send(
          _bookReviewDetailRoute,
          query: {'review_id': reviewId, 'page': page},
          authToken: PlatformSession.token,
        ),
        reviewId: reviewId,
        page: page,
      );
    } on FormatException {
      throw PlatformApiException(-1, '书评详情返回格式异常');
    }
  }

  Future<PlatformBookReviewPublication> publishBookReview(
    int bookId,
    String text, {
    PlatformBookReviewCaptchaAnswer? captcha,
  }) => _publishBookReview(
    route: _bookReviewsRoute,
    key: 'book_id',
    id: bookId,
    text: text,
    limit: platformBookReviewLimit,
    captcha: captcha,
  );

  Future<PlatformBookReviewPublication> publishBookReviewReply(
    int reviewId,
    String text, {
    int? replyId,
    PlatformBookReviewCaptchaAnswer? captcha,
  }) => _publishBookReview(
    route: _bookReviewDetailRoute,
    key: 'review_id',
    id: reviewId,
    text: text,
    limit: platformBookReplyLimit,
    replyId: replyId,
    captcha: captcha,
  );

  Future<PlatformBookReviewCaptcha?> bookReviewCaptcha({
    int? bookId,
    int? reviewId,
  }) async {
    final id = bookId ?? reviewId ?? 0;
    if ((bookId == null) == (reviewId == null) || id < 1) {
      throw PlatformApiException(400, '请输入有效的作品或书评');
    }
    final token = PlatformSession.token;
    if (token.isEmpty) throw PlatformApiException(401, '请先登录');
    try {
      return PlatformBookReviewCaptcha.fromJson(
        await _send(
          _bookReviewCaptchaRoute,
          post: true,
          body: {if (bookId != null) 'book_id': id else 'review_id': id},
          authToken: token,
        ),
      );
    } on PlatformApiException catch (error) {
      // An administrator can switch verification off while composing.
      if (error.code == 409) return null;
      rethrow;
    } on FormatException {
      throw PlatformApiException(-1, '验证码返回格式异常');
    }
  }

  Future<PlatformBookReviewPublication> _publishBookReview({
    required String route,
    required String key,
    required int id,
    required String text,
    required int limit,
    int? replyId,
    PlatformBookReviewCaptchaAnswer? captcha,
  }) async {
    final token = PlatformSession.token;
    if (token.isEmpty) throw PlatformApiException(401, '请先登录');
    if (id <= 0 || (replyId != null && replyId <= 0)) {
      throw PlatformApiException(400, '书评或回复 ID 无效');
    }
    final value = text.trim();
    if (value.isEmpty || value.runes.length > limit) {
      throw PlatformApiException(422, '请输入 1 至 $limit 字');
    }
    final result = await _send(
      route,
      post: true,
      authToken: token,
      body: {
        key: id,
        'text': value,
        'reply_id': ?replyId,
        if (captcha != null) ...{
          'captcha_id': captcha.id,
          'captcha_code': captcha.code.trim(),
        },
      },
    );
    try {
      return PlatformBookReviewPublication.fromJson(
        result,
        targetKey: key,
        targetId: id,
      );
    } on FormatException {
      throw PlatformApiException(-1, '未能确认是否已发表，请刷新页面查看');
    }
  }

  Future<PlatformCatalogPage> catalog(
    int bookId, {
    int page = 1,
    int pageSize = 200,
  }) async {
    if (bookId <= 0) throw PlatformApiException(-1, '平台书籍缺少有效 ID');
    final data = platformMap(
      await _get('catalog', {
        'id': bookId,
        'page': page,
        'page_size': pageSize,
      }),
    );
    if (int.tryParse(platformStr(data['book_id'])) != bookId) {
      throw PlatformApiException(-1, '目录不属于当前作品');
    }
    return PlatformCatalogPage.fromJson(data);
  }

  /// 拉取完整目录（按接口上限 500 条/页逐页合并）。
  Future<List<PlatformChapter>> allChapters(int bookId) async {
    final first = await catalog(bookId, page: 1, pageSize: 500);
    if (first.page != 1) throw PlatformApiException(-1, '目录分页格式异常');
    final chapters = <PlatformChapter>[];
    final ids = <int>{};
    void append(PlatformCatalogPage result) {
      chapters.addAll(
        result.list.where((chapter) => chapter.id > 0 && ids.add(chapter.id)),
      );
    }

    append(first);
    var lastPage = first.pages;
    for (var page = 2; page <= lastPage; page++) {
      final next = await catalog(bookId, page: page, pageSize: 500);
      if (next.page > page || next.list.isEmpty) break;
      append(next);
      // A clamped final page may contain valid chapters shifted by deletion.
      if (next.page < page) break;
      if (next.pages < lastPage) lastPage = next.pages;
    }
    return chapters;
  }

  /// An explicit empty [authToken] requests the guest view even while signed in.
  Future<PlatformChapterContent> chapter(
    int chapterId, {
    String? authToken,
  }) async {
    final data = platformMap(
      await _send('chapter', query: {'id': chapterId}, authToken: authToken),
    );
    // Missing/malformed authorization metadata is not an unlocked response.
    final locked = data['locked'];
    if (locked != true &&
        locked != false &&
        locked != 0 &&
        locked != 1 &&
        locked != '0' &&
        locked != '1' &&
        locked != 'false' &&
        locked != 'true') {
      throw PlatformApiException(-1, '章节权限返回格式异常');
    }
    return PlatformChapterContent.fromJson(data);
  }

  // ---- 书友圈 ---------------------------------------------------------------

  /// 获取书友圈主题列表。游客也可以浏览，登录后接口会附带点赞状态。
  Future<PlatformClubFeedPage> clubFeed({String? type, String? cursor}) async {
    try {
      return PlatformClubFeedPage.fromJson(
        platformMap(
          await _get('club/feed', {
            if (type != null && type.isNotEmpty) 'type': type,
            if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
          }),
        ),
      );
    } on PlatformApiException catch (error) {
      if (!_isMissingClubRoute(error)) rethrow;
      return _clubFeedFromWap(type: type, cursor: cursor);
    }
  }

  /// 获取主题详情、回复和转发列表。
  Future<PlatformClubTopicPage> clubTopic(
    int topicId, {
    int? after,
    int? reply,
    int? repostAfter,
  }) async {
    try {
      return PlatformClubTopicPage.fromJson(
        platformMap(
          await _get('club/topic', {
            'id': topicId,
            'after': ?after,
            'reply': ?reply,
            'repost_after': ?repostAfter,
          }),
        ),
      );
    } on PlatformApiException catch (error) {
      if (!_isMissingClubRoute(error)) rethrow;
      final html = await _clubWapGet('/club/t/$topicId/', {
        'after': ?after,
        'reply': ?reply,
        'repost_after': ?repostAfter,
      });
      return PlatformClubWapParser().parseTopic(html, topicId: topicId);
    }
  }

  Future<PlatformClubTopic> createClubTopic(
    PlatformAccount account, {
    required String type,
    required String title,
    required String body,
    required String requestKey,
    List<XFile> images = const [],
    List<int> bookIds = const [],
    ProgressCallback? onSendProgress,
  }) async {
    if (images.length > PlatformClubUploadLimits.maxImages) {
      throw PlatformApiException(422, '每条帖子最多上传 9 张图片');
    }
    final form = FormData();
    form.fields.addAll([
      MapEntry('type', type),
      MapEntry('title', title),
      MapEntry('body', body),
      MapEntry('request_key', requestKey),
      for (final id in bookIds) MapEntry('book_ids[]', '$id'),
    ]);
    var totalBytes = 0;
    for (final image in images) {
      final length = await image.length();
      if (length <= 0 || length > PlatformClubUploadLimits.maxImageBytes) {
        throw PlatformApiException(422, '图片不能为空，单张不超过 5 MiB');
      }
      totalBytes += length;
      if (totalBytes > PlatformClubUploadLimits.maxTotalBytes) {
        throw PlatformApiException(422, '图片合计不能超过 30 MiB');
      }
      form.files.add(
        MapEntry(
          'images[]',
          MultipartFile.fromStream(
            image.openRead,
            length,
            filename: image.name,
          ),
        ),
      );
    }
    final data = platformMap(
      await _send(
        'club/create',
        post: true,
        body: form,
        authToken: account.token,
        onSendProgress: onSendProgress,
      ),
    );
    final topic = PlatformClubTopic.fromJson(platformMap(data['topic']));
    if (topic.id <= 0) throw PlatformApiException(-1, '发帖返回格式异常');
    return topic;
  }

  /// Soft-delete a topic at the version the author reviewed and confirmed.
  Future<void> deleteClubTopic(
    PlatformAccount account, {
    required int topicId,
    required int version,
  }) async {
    if (account.id < 1 || account.token.isEmpty) {
      throw PlatformApiException(401, '请先登录');
    }
    if (topicId < 1 || version < 1) {
      throw PlatformApiException(422, '帖子信息已失效，请刷新后再试');
    }
    final data = platformMap(
      await _send(
        'club/delete',
        post: true,
        authToken: account.token,
        body: {'topic_id': topicId, 'version': version},
      ),
    );
    final deletedId = data['topic_id'];
    if (deletedId is! int || deletedId != topicId || data['deleted'] != true) {
      throw PlatformApiException(-1, '未能确认删帖结果，请刷新后查看');
    }
  }

  Future<PlatformClubReply> replyToClubTopic(
    PlatformAccount account, {
    required int topicId,
    required String body,
    required String requestKey,
  }) => _writeClubResponse(
    account,
    topicId: topicId,
    body: body,
    requestKey: requestKey,
    action: 'reply',
  );

  Future<PlatformClubReply> repostClubTopic(
    PlatformAccount account, {
    required int topicId,
    required String body,
    required String requestKey,
  }) => _writeClubResponse(
    account,
    topicId: topicId,
    body: body,
    requestKey: requestKey,
    action: 'repost',
  );

  Future<PlatformClubReply> _writeClubResponse(
    PlatformAccount account, {
    required int topicId,
    required String body,
    required String requestKey,
    required String action,
  }) async {
    final data = platformMap(
      await _send(
        'club/$action',
        post: true,
        body: {'topic_id': topicId, 'body': body, 'request_key': requestKey},
        authToken: account.token,
      ),
    );
    final reply = PlatformClubReply.fromJson(platformMap(data[action]));
    if (reply.id <= 0 || reply.topicId != topicId) {
      throw PlatformApiException(-1, '帖子互动返回格式异常');
    }
    return reply;
  }

  Future<PlatformClubLikeState> setClubLike(
    PlatformAccount account, {
    required String targetType,
    required int targetId,
    required bool liked,
    required String requestKey,
  }) async {
    final data = platformMap(
      await _send(
        'club/like',
        post: true,
        body: {
          'target_type': targetType,
          'target_id': targetId,
          'liked': liked,
          'request_key': requestKey,
        },
        authToken: account.token,
      ),
    );
    final responseLiked = data['liked'];
    final responseCount = data['like_count'];
    if (responseLiked is! bool || responseCount is! int || responseCount < 0) {
      throw PlatformApiException(-1, '点赞状态返回格式异常');
    }
    return PlatformClubLikeState(liked: responseLiked, count: responseCount);
  }

  Future<PlatformPublicProfile> publicProfile(
    int userCode, {
    int worksPage = 1,
    int postsPage = 1,
    int reviewsPage = 1,
    int paragraphsPage = 1,
  }) async {
    if (userCode <= 0) throw PlatformApiException(422, '用户编号无效');
    final data = platformMap(
      await _send(
        'user/public-profile',
        query: {
          'ucode': userCode,
          if (worksPage != 1) 'works_page': worksPage,
          if (postsPage != 1) 'posts_page': postsPage,
          if (reviewsPage != 1) 'reviews_page': reviewsPage,
          if (paragraphsPage != 1) 'paragraphs_page': paragraphsPage,
        },
        authToken: '',
      ),
    );
    if (platformInt(data['ucode']) != userCode) {
      throw PlatformApiException(-1, '公开主页返回格式异常');
    }
    return PlatformPublicProfile.fromJson(data);
  }

  Future<List<PlatformParagraph>> paragraphCommentSummary(int chapterId) async {
    final data = platformMap(
      await _get(_paragraphCommentsRoute, {'chapter_id': chapterId}),
    );
    return platformMapList(
      data['paragraphs'],
    ).map(PlatformParagraph.fromJson).toList(growable: false);
  }

  Future<PlatformParagraphCommentPage> paragraphComments(
    int chapterId,
    PlatformParagraph paragraph, {
    int? before,
  }) async => PlatformParagraphCommentPage.fromJson(
    platformMap(
      await _get(_paragraphCommentsRoute, {
        'chapter_id': chapterId,
        'paragraph': paragraph.number,
        'hash': paragraph.hash,
        'before': ?before,
      }),
    ),
  );

  Future<PlatformParagraphComment> postParagraphComment(
    int chapterId,
    PlatformParagraph paragraph,
    String text,
  ) async => PlatformParagraphComment.fromJson(
    platformMap(
      await _post(_paragraphCommentsRoute, {
        'chapter_id': chapterId,
        'paragraph': paragraph.number,
        'hash': paragraph.hash,
        'text': text,
      }),
    ),
  );

  Future<PlatformReadingProgressResult> readingProgress(
    int bookId, {
    PlatformAccount? account,
  }) async => _readingProgressResult(
    await _send(
      _readingProgressRoute,
      query: {'book_id': bookId, if (account != null) 'owner': account.id},
      authToken: account?.token ?? '',
    ),
    bookId,
  );

  Future<PlatformReadingProgressResult> saveReadingProgress(
    PlatformReadingProgress progress, {
    PlatformAccount? account,
  }) async {
    final result = _readingProgressResult(
      await _send(
        _readingProgressRoute,
        post: true,
        authToken: account?.token ?? '',
        body: {...progress.toJson(), if (account != null) 'owner': account.id},
      ),
      progress.bookId,
    );
    if ((result.progress?.updatedAt ?? -1) < progress.updatedAt &&
        (result.deletedAt ?? -1) < progress.updatedAt) {
      throw PlatformApiException(-1, '服务器未确认阅读进度');
    }
    return result;
  }

  PlatformReadingProgressResult _readingProgressResult(
    Object? data,
    int bookId,
  ) {
    if (data is! Map || !data.containsKey('progress')) {
      throw PlatformApiException(-1, '阅读进度返回格式异常');
    }
    final raw = data['progress'];
    final progress = raw == null
        ? null
        : PlatformReadingProgress.tryParse(raw, bookId);
    if (raw != null && progress == null) {
      throw PlatformApiException(-1, '阅读进度返回格式异常');
    }
    final deletedAt = data['deleted_at'];
    if (deletedAt != null && (deletedAt is! int || deletedAt < 0)) {
      throw PlatformApiException(-1, '阅读进度删除标记格式异常');
    }
    return PlatformReadingProgressResult(
      progress: progress,
      deletedAt: deletedAt as int?,
    );
  }

  Future<void> deleteParagraphComment(
    int chapterId,
    PlatformParagraph paragraph,
    int commentId,
  ) async {
    await _post(_paragraphCommentsRoute, {
      'chapter_id': chapterId,
      'paragraph': paragraph.number,
      'hash': paragraph.hash,
      'action': 'delete',
      'comment_id': commentId,
    });
  }

  Future<bool> reportParagraphComment(
    int chapterId,
    PlatformParagraph paragraph, {
    required int commentId,
    required String reason,
  }) async {
    try {
      final data = platformMap(
        await _post(_paragraphCommentsRoute, {
          'chapter_id': chapterId,
          'paragraph': paragraph.number,
          'hash': paragraph.hash,
          'action': 'report',
          'comment_id': commentId,
          'reason': reason,
        }),
      );
      return platformBool(data['already_reported']);
    } on PlatformApiException catch (error) {
      if (error.code == 422 && error.message == '请输入评论内容') {
        throw PlatformApiException(503, '服务器暂未开放段评举报');
      }
      rethrow;
    }
  }

  /// 检查后台发布的最新 App 版本，无发布记录时返回 null。
  Future<PlatformAppVersion?> appVersion({required int versionCode}) async {
    final data = platformMap(
      await _get('app/version', {'version_code': versionCode}),
    );
    final latest = data['latest'];
    if (latest is! Map) return null;
    return PlatformAppVersion.fromJson(platformMap(latest));
  }

  /// Use the same account and token throughout a sync, including retries.
  Future<Set<int>> pushShelfChanges(
    PlatformAccount account,
    List<({int bookId, bool present})> changes,
  ) async {
    final data = platformMap(
      await _send(
        _shelfSyncRoute,
        post: true,
        authToken: account.token,
        body: {
          'account_id': account.id,
          'changes': [
            for (final change in changes)
              {'book_id': change.bookId, 'present': change.present},
          ],
        },
      ),
    );
    _checkShelfAccount(data, account);
    final unavailable = data['unavailable_ids'];
    if (unavailable is! List ||
        unavailable.any((id) => id is! int || id <= 0)) {
      throw PlatformApiException(-1, '云书架返回格式异常');
    }
    return unavailable.cast<int>().toSet();
  }

  Future<List<Book>> cloudShelf(PlatformAccount account) async {
    final data = platformMap(
      await _send(
        _shelfSyncRoute,
        authToken: account.token,
        query: {'account_id': account.id},
      ),
    );
    _checkShelfAccount(data, account);
    final rows = data['list'];
    if (rows is! List) throw PlatformApiException(-1, '云书架返回格式异常');
    return [for (final row in rows) _shelfBook(platformMap(row))];
  }

  Book _shelfBook(Map<String, dynamic> json) {
    final card = PlatformBook.fromJson(json);
    if (card.id <= 0 || card.id > 4294967295 || json['title'] is! String) {
      throw PlatformApiException(-1, '云书架返回书籍数据不完整');
    }
    return card.toBook(latestChapter: platformStr(json['latest_chapter']))
      ..sortTime = platformInt(json['shelved_at_ms']);
  }

  void _checkShelfAccount(Map<String, dynamic> data, PlatformAccount account) {
    if (platformInt(data['account_id']) != account.id) {
      throw PlatformApiException(-1, '云书架返回账号异常');
    }
  }

  // ---- 作者中心 -------------------------------------------------------------

  // Use the captured account token, not the current session token: a request
  // made from an outdated form must never mutate the newly logged-in account.
  Future<PlatformAuthorOverview> authorOverview(
    PlatformAccount account,
  ) async =>
      PlatformAuthorOverview.tryParse(
        await _send('author/overview', authToken: account.token),
      ) ??
      (throw PlatformApiException(-1, '作者中心返回格式异常'));

  Future<PlatformAuthorWork> authorWork(
    PlatformAccount account,
    int bookId, {
    int? chapterLimit,
    int? chapterBefore,
    bool includeChapters = true,
  }) async =>
      PlatformAuthorWork.tryParse(
        await _send(
          'author/book',
          authToken: account.token,
          query: {
            'book_id': bookId,
            if (!includeChapters) 'include_chapters': 0,
            if (includeChapters && chapterLimit != null)
              'chapter_limit': chapterLimit,
            if (includeChapters && chapterBefore != null)
              'chapter_before': chapterBefore,
          },
        ),
        bookId,
        includeChapters: includeChapters,
      ) ??
      (throw PlatformApiException(-1, '作品详情返回格式异常'));

  Future<PlatformAuthorBook> saveAuthorBook(
    PlatformAccount account,
    PlatformAuthorBookEdit edit, {
    String? coverPath,
  }) async {
    final multipartFields = edit.toJson();
    final characters = multipartFields.remove('characters');
    if (characters is List) {
      multipartFields['characters_json'] = jsonEncode(characters);
    }
    final book = PlatformAuthorBook.fromJson(
      platformMap(
        await _send(
          'author/book',
          post: true,
          authToken: account.token,
          body: coverPath == null || coverPath.trim().isEmpty
              ? edit.toJson()
              : FormData.fromMap({
                  ...multipartFields,
                  'cover': await MultipartFile.fromFile(coverPath),
                }),
        ),
      ),
    );
    if (book.id <= 0 ||
        book.title.isEmpty ||
        (edit.bookId > 0 && book.id != edit.bookId)) {
      throw PlatformApiException(-1, '作品保存结果异常，请刷新作品列表确认');
    }
    return book;
  }

  Future<PlatformAuthorChapter> authorChapter(
    PlatformAccount account,
    int bookId,
    int chapterId,
  ) async => _authorChapterResult(
    await _send(
      'author/chapter',
      query: {'book_id': bookId, 'chapter_id': chapterId},
      authToken: account.token,
    ),
    bookId: bookId,
    chapterId: chapterId,
  );

  Future<PlatformAuthorChapter> saveAuthorChapter(
    PlatformAccount account,
    PlatformAuthorChapterEdit edit,
  ) async => _authorChapterResult(
    await _send(
      'author/chapter',
      post: true,
      authToken: account.token,
      body: edit.toJson(),
    ),
    bookId: edit.bookId,
    chapterId: edit.chapterId,
  );

  PlatformAuthorChapter _authorChapterResult(
    Object? value, {
    required int bookId,
    required int chapterId,
  }) {
    final json = platformMap(value);
    final chapter = PlatformAuthorChapter.fromJson(json);
    if (platformInt(json['book_id']) != bookId ||
        chapter.id <= 0 ||
        (chapterId > 0 && chapter.id != chapterId) ||
        chapter.content == null ||
        chapter.status < 0) {
      throw PlatformApiException(-1, '章节返回格式异常，请刷新章节列表确认');
    }
    return chapter;
  }

  Future<void> deleteAuthorChapters(
    PlatformAccount account,
    int bookId,
    Set<int> chapterIds,
  ) async {
    final data = platformMap(
      await _send(
        'author/chapter/delete',
        post: true,
        authToken: account.token,
        body: {'book_id': bookId, 'chapter_ids': chapterIds.toList()},
      ),
    );
    if (platformInt(data['book_id']) != bookId ||
        platformInt(data['deleted']) != chapterIds.length) {
      throw PlatformApiException(-1, '章节删除结果异常，请刷新章节列表确认');
    }
  }

  /// Reads private chapter drafts for one owned work from the account cloud.
  Future<List<PlatformAuthorChapterDraft>> authorChapterDrafts(
    PlatformAccount account,
    int bookId, {
    bool includeMuted = true,
  }) async {
    final drafts = <PlatformAuthorChapterDraft>[];
    final seenKeys = <String>{};
    var afterId = 0;
    while (true) {
      final data = platformMap(
        await _send(
          'author/drafts',
          authToken: account.token,
          query: {
            'book_id': bookId,
            'include_muted': includeMuted ? 1 : 0,
            'after_id': afterId,
          },
        ),
      );
      if (platformInt(data['account_id']) != account.id ||
          platformInt(data['book_id']) != bookId ||
          data['drafts'] is! List) {
        throw PlatformApiException(-1, '云端草稿返回账号或作品异常');
      }
      for (final value in data['drafts'] as List) {
        final draft = PlatformAuthorChapterDraft.tryParse(value);
        if (draft == null ||
            draft.accountId != account.id ||
            draft.bookId != bookId ||
            draft.id <= afterId ||
            !seenKeys.add(draft.createKey)) {
          throw PlatformApiException(-1, '云端草稿数据格式异常');
        }
        drafts.add(draft);
      }
      final hasMore = platformBool(data['has_more']);
      if (!hasMore) break;
      final nextAfterId = platformInt(data['next_after_id']);
      if (data['drafts'] is! List ||
          (data['drafts'] as List).isEmpty ||
          nextAfterId <= afterId ||
          nextAfterId != drafts.last.id) {
        throw PlatformApiException(-1, '云端草稿分页游标异常');
      }
      afterId = nextAfterId;
    }
    return drafts;
  }

  Future<PlatformAuthorChapterDraft> saveAuthorChapterDraft(
    PlatformAccount account, {
    required int bookId,
    required String createKey,
    required String title,
    required String content,
    required String authorNote,
    bool muted = false,
    required int expectedRevision,
  }) async {
    if (bookId <= 0 ||
        !RegExp(r'^[a-f0-9]{32}$').hasMatch(createKey) ||
        expectedRevision < 0) {
      throw PlatformApiException(-1, '草稿保存参数有误');
    }
    return _authorDraftResult(
      account,
      bookId,
      await _send(
        'author/drafts',
        post: true,
        authToken: account.token,
        body: {
          'action': 'save',
          'book_id': bookId,
          'create_key': createKey,
          'title': title,
          'content': content,
          'author_say': authorNote,
          'muted': muted ? 1 : 0,
          'expected_revision': expectedRevision,
        },
      ),
    );
  }

  Future<PlatformAuthorChapterDraft> setAuthorChapterDraftMuted(
    PlatformAccount account, {
    required int bookId,
    required String createKey,
    required bool muted,
  }) async {
    if (bookId <= 0 || !RegExp(r'^[a-f0-9]{32}$').hasMatch(createKey)) {
      throw PlatformApiException(-1, '草稿提醒设置参数有误');
    }
    return _authorDraftResult(
      account,
      bookId,
      await _send(
        'author/drafts',
        post: true,
        authToken: account.token,
        body: {
          'action': 'mute',
          'book_id': bookId,
          'create_key': createKey,
          'muted': muted ? 1 : 0,
        },
      ),
    );
  }

  Future<void> deleteAuthorChapterDraft(
    PlatformAccount account, {
    required int bookId,
    required String createKey,
  }) async {
    if (bookId <= 0 || !RegExp(r'^[a-f0-9]{32}$').hasMatch(createKey)) {
      throw PlatformApiException(-1, '草稿删除参数有误');
    }
    final data = platformMap(
      await _send(
        'author/drafts',
        post: true,
        authToken: account.token,
        body: {'action': 'delete', 'book_id': bookId, 'create_key': createKey},
      ),
    );
    if (platformInt(data['account_id']) != account.id ||
        platformInt(data['book_id']) != bookId ||
        platformStr(data['create_key']) != createKey ||
        !platformBool(data['deleted'])) {
      throw PlatformApiException(-1, '云端草稿删除结果异常');
    }
  }

  PlatformAuthorChapterDraft _authorDraftResult(
    PlatformAccount account,
    int bookId,
    Object? value,
  ) {
    final data = platformMap(value);
    final draft = PlatformAuthorChapterDraft.tryParse(data['draft']);
    if (platformInt(data['account_id']) != account.id ||
        platformInt(data['book_id']) != bookId ||
        draft == null ||
        draft.accountId != account.id ||
        draft.bookId != bookId) {
      throw PlatformApiException(-1, '云端草稿保存结果异常');
    }
    return draft;
  }

  /// Writing calendar for the captured author account. The account token is
  /// passed explicitly so an old screen can never read a newly logged-in
  /// account's calendar.
  Future<PlatformAuthorCalendar> authorCalendar(
    PlatformAccount account, {
    String? month,
  }) async =>
      PlatformAuthorCalendar.tryParse(
        await _send(
          'author/calendar',
          authToken: account.token,
          query: {if (month != null && month.isNotEmpty) 'month': month},
        ),
      ) ??
      (throw PlatformApiException(-1, '创作日历返回格式异常'));

  Future<PlatformAuthorMetrics> authorMetrics(
    PlatformAccount account,
    int bookId, {
    String range = '7d',
  }) async =>
      PlatformAuthorMetrics.tryParse(
        await _send(
          'author/metrics',
          authToken: account.token,
          query: {'book_id': bookId, 'range': range},
        ),
        bookId,
      ) ??
      (throw PlatformApiException(-1, '作品数据返回格式异常'));

  Future<PlatformAuthorEarnings> authorEarnings(
    PlatformAccount account,
    int bookId, {
    required String month,
  }) async =>
      PlatformAuthorEarnings.tryParse(
        await _send(
          'author/earnings',
          authToken: account.token,
          query: {'book_id': bookId, 'month': month},
        ),
        bookId,
      ) ??
      (throw PlatformApiException(-1, '稿费数据返回格式异常'));

  Future<void> deleteAuthorBook(PlatformAccount account, int bookId) async {
    final data = platformMap(
      await _send(
        'author/book/delete',
        post: true,
        authToken: account.token,
        body: {'book_id': bookId},
      ),
    );
    if (platformInt(data['book_id']) != bookId ||
        (data.containsKey('deleted') && !platformBool(data['deleted']))) {
      throw PlatformApiException(-1, '作品删除结果异常，请刷新作品列表确认');
    }
  }

  Future<PlatformMessagePage> messages(
    PlatformAccount account, {
    String? cursor,
    String type = 'all',
  }) async =>
      PlatformMessagePage.tryParse(
        await _send(
          'messages/inbox',
          authToken: account.token,
          query: {
            if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
            'type': type,
          },
        ),
      ) ??
      (throw PlatformApiException(-1, '消息列表返回格式异常'));

  Future<void> markMessageRead(PlatformAccount account, Object id) async {
    await _send(
      'messages/read',
      post: true,
      authToken: account.token,
      body: {'id': id},
    );
  }

  // ---- 账号 -----------------------------------------------------------------

  Future<PlatformAuthResult> login({
    required String account,
    required String password,
  }) async => _authResult(
    await _post('auth/login', {
      'username': account,
      'password': password,
      'device': PlatformConfig.device,
    }),
  );

  Future<PlatformAuthResult> register({
    required String account,
    required String nickname,
    required String password,
    String confirmPassword = '',
  }) async => _authResult(
    await _post('auth/register', {
      'username': account,
      'nickname': nickname,
      'password': password,
      if (confirmPassword.isNotEmpty) 'rpassword': confirmPassword,
      'device': PlatformConfig.device,
    }),
  );

  Future<void> logout() async {
    if (PlatformSession.token.isEmpty) return;
    try {
      await _post('auth/logout', const {});
    } on Object {
      // 退出登录以本地清理为准，网络失败不阻塞用户操作。
    }
  }

  PlatformAuthResult _authResult(Object? data) {
    final map = platformMap(data);
    return PlatformAuthResult(
      user: map.isEmpty ? null : PlatformUser.fromJson(map),
      token: platformStr(map['token']),
      needVerify: platformBool(map['need_verify']),
    );
  }

  Future<PlatformUser> accountProfile(PlatformAccount account) async {
    final user = PlatformUser.fromJson(
      platformMap(await _send('me', authToken: account.token)),
    );
    if (user.ucode != account.id) {
      throw PlatformApiException(-1, '服务器返回的账户信息异常');
    }
    return user;
  }

  Future<PlatformUserProfile> fetchProfile(
    PlatformAccount account, {
    CancelToken? cancelToken,
  }) async {
    _requireProfileAccount(account);
    return _parseUserProfile(
      await _send(
        _userProfileRoute,
        authToken: account.token,
        cancelToken: cancelToken,
      ),
      account,
    );
  }

  /// Update only the provided fields, always using the caller's captured bearer.
  Future<PlatformUserProfile> updateProfile(
    PlatformAccount account, {
    String? nickname,
    XFile? avatar,
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) async {
    _requireProfileAccount(account);
    final name = nickname?.trim();
    if (name == null && avatar == null) {
      throw PlatformApiException(422, '请修改昵称或选择头像');
    }
    if (name != null) {
      final loginName = PlatformSession.account == account
          ? PlatformSession.user?.username ?? ''
          : '';
      final error = platformProfileNicknameError(name, loginName: loginName);
      if (error != null) throw PlatformApiException(422, error);
    }
    final form = FormData();
    if (name != null) form.fields.add(MapEntry('nickname', name));
    if (avatar != null) {
      try {
        final image = await PlatformProfileAvatar.read(avatar);
        form.files.add(
          MapEntry(
            'avatar',
            MultipartFile.fromBytes(
              image.bytes,
              filename: 'avatar.${image.extension}',
              contentType: DioMediaType.parse(image.mimeType),
            ),
          ),
        );
      } on FormatException catch (error) {
        throw PlatformApiException(422, error.message);
      }
    }
    final result = _parseUserProfile(
      await _send(
        _userProfileRoute,
        post: true,
        body: form,
        authToken: account.token,
        onSendProgress: onSendProgress,
        cancelToken: cancelToken,
      ),
      account,
    );
    if ((name != null && result.nickname != name) ||
        (avatar != null && result.avatar.isEmpty)) {
      throw PlatformApiException(-1, '未能确认资料是否已更新，请返回后重新打开核对');
    }
    return result;
  }

  void _requireProfileAccount(PlatformAccount account) {
    if (account.id < 1 || account.token.trim().isEmpty) {
      throw PlatformApiException(401, '请先登录');
    }
  }

  PlatformUserProfile _parseUserProfile(Object? data, PlatformAccount account) {
    try {
      return PlatformUserProfile.fromJson(data, userCode: account.id);
    } on FormatException catch (error) {
      throw PlatformApiException(-1, error.message);
    }
  }

  Future<PlatformSupportResult> supportBook(
    PlatformAccount account,
    PlatformSupportRequest request,
  ) async {
    final data = await _send(
      request.ticket == null ? 'book/tip' : 'book/ticket-redeem',
      post: true,
      authToken: account.token,
      body: request.toJson(),
    );
    final result = PlatformSupportResult.fromJson(data);
    if (result.wallet == null || result.support == null) {
      throw PlatformApiException(-1, '作品支持结果格式异常，请重试确认');
    }
    return result;
  }

  Future<PlatformRewards> rewards(PlatformAccount account) async =>
      _parseRewards(await _send('wallet', authToken: account.token));

  Future<PlatformRewards> checkIn(PlatformAccount account) async =>
      _parseRewards(
        await _send(
          'wallet/checkin',
          post: true,
          body: const {},
          authToken: account.token,
        ),
      );

  Future<PlatformRewards> exchangeTicket(
    PlatformAccount account,
    PlatformTicketExchange exchange,
  ) async => _parseRewards(
    await _send(
      'wallet/exchange',
      post: true,
      body: exchange.toJson(),
      authToken: account.token,
    ),
  );

  PlatformRewards _parseRewards(Object? data) =>
      PlatformRewards.tryParse(data) ??
      (throw PlatformApiException(-1, '积分钱包返回格式异常，请稍后重试'));

  Future<PlatformPaymentOptions> paymentOptions(
    PlatformAccount account,
  ) async => PlatformPaymentOptions.fromJson(
    platformMap(await _send('pay/options', authToken: account.token)),
  );

  Future<PlatformRechargeOrder> createRecharge(
    PlatformAccount account, {
    required int cents,
    required PlatformPaymentMethod method,
  }) async {
    final order = PlatformRechargeOrder.tryParse(
      platformMap(
        await _send(
          'pay/recharge',
          post: true,
          body: {'amount': paymentAmount(cents), 'method': method.name},
          authToken: account.token,
        ),
      ),
    );
    if (order == null || order.cents != cents || order.method != method) {
      throw PlatformApiException(-1, '充值订单返回异常，请核对充值记录');
    }
    return order;
  }

  Future<PlatformSubscriptionResult> subscribe(
    PlatformAccount account, {
    required int bookId,
    int chapterId = 0,
  }) async {
    final result = PlatformSubscriptionResult.tryParse(
      platformMap(
        await _send(
          'pay/subscribe',
          post: true,
          body: {'book_id': bookId, if (chapterId > 0) 'chapter_id': chapterId},
          authToken: account.token,
        ),
      ),
      bookId: bookId,
      chapterId: chapterId,
    );
    if (result == null) {
      throw PlatformApiException(-1, '订阅结果返回异常，请稍后再试');
    }
    return result;
  }

  Future<PlatformRechargeStatus> rechargeStatus(
    PlatformAccount account,
    String orderNumber,
  ) async {
    final status = PlatformRechargeStatus.tryParse(
      platformMap(
        await _send(
          'pay/status',
          query: {'ding': orderNumber},
          authToken: account.token,
        ),
      ),
      orderNumber,
    );
    if (status == null) {
      throw PlatformApiException(-1, '充值订单状态返回异常，请稍后再试');
    }
    return status;
  }

  // ---- 请求核心 -------------------------------------------------------------

  Future<Object?> _get(String route, [Map<String, dynamic>? query]) =>
      _send(route, query: query);

  Future<PlatformClubFeedPage> _clubFeedFromWap({
    String? type,
    String? cursor,
  }) async {
    final html = await _clubWapGet('/club/', {
      if (type != null && type.isNotEmpty) 'type': type,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return PlatformClubWapParser().parseFeed(html);
  }

  Future<String> _clubWapGet(String path, Map<String, dynamic> query) async {
    try {
      final response = await _dio.get<String>(
        '${PlatformConfig.webBase}$path',
        queryParameters: query,
        options: Options(
          responseType: ResponseType.plain,
          headers: const {'Accept': 'text/html,application/xhtml+xml'},
        ),
      );
      final html = response.data;
      if (html == null || html.trim().isEmpty) {
        throw PlatformApiException(-1, '书友圈页面为空');
      }
      return html;
    } on DioException catch (error) {
      AppLog.w('Platform', 'club wap', error: error.message);
      throw PlatformApiException(-1, _dioErrorMessage(error));
    }
  }

  bool _isMissingClubRoute(PlatformApiException error) =>
      error.code == 404 && error.message == '接口不存在';

  Future<Object?> _post(String route, Map<String, dynamic> body) =>
      _send(route, body: body, post: true);

  Future<Object?> _send(
    String route, {
    Map<String, dynamic>? query,
    Object? body,
    bool post = false,
    String? authToken,
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) async {
    final token = authToken ?? PlatformSession.token;
    final explicitAuth = authToken != null;
    final reviewRoute =
        route == _bookReviewsRoute ||
        route == _bookReviewDetailRoute ||
        route == _bookReviewCaptchaRoute;
    final clubWrite = post && route.startsWith('club/');
    final profileRoute = route == _userProfileRoute;
    final maskQueryToken =
        explicitAuth &&
        (route == 'chapter' ||
            _dio.options.queryParameters.containsKey('token'));
    final pulse =
        post || explicitAuth || _dio.options.queryParameters.containsKey('token')
        ? null
        : activity.prepare(route, query, token);
    try {
      final response = await _dio.request<Object?>(
        PlatformConfig.apiBase,
        data: body,
        onSendProgress: onSendProgress,
        cancelToken: cancelToken,
        queryParameters: {
          'r': route,
          ...?query,
          if (maskQueryToken) 'token': '',
        },
        options: Options(
          method: post ? 'POST' : 'GET',
          // A first-party visitor header must not follow redirects to another host.
          followRedirects: pulse == null ? null : false,
          // Let Dio derive multipart Content-Type with the FormData boundary.
          contentType: post && (reviewRoute || route == 'club/delete')
              ? Headers.jsonContentType
              : null,
          sendTimeout: body is FormData ? const Duration(minutes: 3) : null,
          // Dio merges BaseOptions headers into each request. An explicit
          // bearer (including an empty guest token) must take precedence.
          headers: {
            ...?pulse?.headers,
            if (explicitAuth) ...{'X-Token': null, 'Cookie': null},
            if (explicitAuth || token.isNotEmpty)
              'Authorization': token.isEmpty ? null : 'Bearer $token',
          },
        ),
      );
      final payload = response.data;
      if (payload is! Map) {
        throw PlatformApiException(-1, '接口返回格式异常');
      }
      final map = Map<String, dynamic>.from(payload);
      final code = platformInt(map['code']);
      final message = platformStr(map['msg']);
      if (code == 404 &&
          route == _paragraphCommentsRoute &&
          message == '接口不存在') {
        throw PlatformApiException(code, '服务器暂未开放段落评论');
      }
      if (code == 404 && route == _shelfSyncRoute && message == '接口不存在') {
        throw PlatformApiException(code, '服务器暂未开放书架同步');
      }
      if (code == 404 && reviewRoute && message == '接口不存在') {
        throw PlatformApiException(code, '服务器暂未开放原生书评');
      }
      if (code == 404 && route == 'club/delete' && message == '接口不存在') {
        throw PlatformApiException(501, '服务器暂未开放 App 删帖');
      }
      if (code == 404 && clubWrite && message == '接口不存在') {
        throw PlatformApiException(code, '服务器暂未开放书友圈发布和互动');
      }
      if (code == 404 && profileRoute && message == '接口不存在') {
        throw PlatformApiException(code, '服务器暂未开放个人资料编辑');
      }
      if (code != 0) {
        throw PlatformApiException(
          code,
          message.isEmpty ? '请求失败（$code）' : message,
          map['data'],
        );
      }
      if (pulse != null && map['code'] == 0 && response.statusCode == 200) {
        pulse.accept(response.headers, map['data']);
      }
      return map['data'];
    } on DioException catch (error) {
      if ((profileRoute || clubWrite || (reviewRoute && post)) &&
          error.response?.statusCode == 401) {
        throw PlatformApiException(401, '登录已失效，请重新登录');
      }
      if (profileRoute) {
        final status = error.response?.statusCode;
        final fallback = switch (status) {
          403 => '仅注册账号可编辑个人资料',
          404 => '服务器暂未开放个人资料编辑',
          413 => '头像超过服务器上传限制',
          422 => '昵称或头像不符合要求',
          _ => null,
        };
        if (fallback != null) {
          final data = error.response?.data;
          final message = data is Map ? data['msg'] : null;
          throw PlatformApiException(
            status!,
            message is String && message.isNotEmpty ? message : fallback,
          );
        }
      }
      if (route == 'club/create' && error.response?.statusCode == 413) {
        throw PlatformApiException(413, '图片合计超过服务器上传限制');
      }
      AppLog.w('Platform', '${error.type.name} $route', error: error.message);
      throw PlatformApiException(-1, _dioErrorMessage(error));
    }
  }

  String _dioErrorMessage(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return '网络连接超时，请稍后重试';
      case DioExceptionType.connectionError:
        return '无法连接服务器，请检查网络';
      case DioExceptionType.badResponse:
        return '服务器响应异常（${error.response?.statusCode ?? 0}）';
      case DioExceptionType.cancel:
        return '请求已取消';
      case DioExceptionType.badCertificate:
        return '服务器证书校验失败';
      case DioExceptionType.unknown:
        return '网络请求失败';
    }
  }
}
