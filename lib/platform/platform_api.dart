import 'package:book/common/app_log.dart';
import 'package:book/entity/book.dart';
import 'package:book/platform/platform_book_support.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_paragraph_comments.dart';
import 'package:book/platform/platform_rewards.dart';
import 'package:book/platform/platform_session.dart';
import 'package:dio/dio.dart';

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

/// 小说平台 App API 客户端。
///
/// 统一返回 `{code, msg, data}`，`code == 0` 表示成功；
/// 登录后自动携带 `Authorization: Bearer <token>`。
class PlatformApi {
  PlatformApi({Dio? dio}) : _dio = dio ?? _buildDio();

  static final PlatformApi instance = PlatformApi();

  final Dio _dio;

  static Dio _buildDio() => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      responseType: ResponseType.json,
    ),
  );

  // ---- 书城 / 内容 ----------------------------------------------------------

  Future<PlatformHome> home({String channel = 'boy'}) async =>
      PlatformHome.fromJson(
        platformMap(await _get('home', {'channel': channel})),
      );

  Future<List<PlatformCategory>> categories() async {
    final data = platformMap(await _get('categories'));
    return [
      for (final item in platformMapList(data['list']))
        PlatformCategory.fromJson(item),
    ];
  }

  Future<PlatformCategoryStore> categoryStore(int categoryId) async =>
      PlatformCategoryStore.fromJson(
        platformMap(await _get('category/store', {'category_id': categoryId})),
      );

  Future<PlatformBookPage> books({
    int categoryId = 0,
    String sort = 'update',
    String state = 'all',
    int page = 1,
  }) async => PlatformBookPage.fromJson(
    platformMap(
      await _get('books', {
        'category_id': categoryId,
        'sort': sort,
        'state': state,
        'page': page,
      }),
    ),
  );

  Future<List<PlatformBook>> rank({
    String type = 'sale',
    String period = 'week',
    String channel = '',
    int categoryId = 0,
    bool signedOnly = false,
  }) async {
    final data = platformMap(
      await _get('rank', {
        'type': type,
        'period': period,
        if (channel.isNotEmpty) 'channel': channel,
        if (signedOnly) 'signed': 1,
        'category_id': categoryId,
      }),
    );
    return [
      for (final item in platformMapList(data['list']))
        PlatformBook.fromJson(item),
    ];
  }

  Future<PlatformBookPage> search(String keyword, {int page = 1}) async =>
      PlatformBookPage.fromJson(
        platformMap(await _get('search', {'q': keyword, 'page': page})),
      );

  Future<PlatformBookDetail> book(int bookId) async =>
      PlatformBookDetail.fromJson(
        platformMap(await _get('book', {'id': bookId})),
      );

  Future<PlatformCatalogPage> catalog(
    int bookId, {
    int page = 1,
    int pageSize = 200,
  }) async => PlatformCatalogPage.fromJson(
    platformMap(
      await _get('catalog', {
        'id': bookId,
        'page': page,
        'page_size': pageSize,
      }),
    ),
  );

  /// 拉取完整目录（按接口上限 500 条/页逐页合并）。
  Future<List<PlatformChapter>> allChapters(int bookId) async {
    final first = await catalog(bookId, page: 1, pageSize: 500);
    final chapters = <PlatformChapter>[...first.list];
    for (var page = 2; page <= first.pages; page++) {
      final next = await catalog(bookId, page: page, pageSize: 500);
      if (next.list.isEmpty) break;
      chapters.addAll(next.list);
    }
    return chapters;
  }

  Future<PlatformChapterContent> chapter(int chapterId) async =>
      PlatformChapterContent.fromJson(
        platformMap(await _get('chapter', {'id': chapterId})),
      );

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

  // ---- 请求核心 -------------------------------------------------------------

  Future<Object?> _get(String route, [Map<String, dynamic>? query]) =>
      _send(route, query: query);

  Future<Object?> _post(String route, Map<String, dynamic> body) =>
      _send(route, body: body, post: true);

  Future<Object?> _send(
    String route, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    bool post = false,
    String? authToken,
  }) async {
    final token = authToken ?? PlatformSession.token;
    try {
      final response = await _dio.request<Object?>(
        PlatformConfig.apiBase,
        data: body,
        queryParameters: {'r': route, ...?query},
        options: Options(
          method: post ? 'POST' : 'GET',
          headers: token.isEmpty ? null : {'Authorization': 'Bearer $token'},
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
      if (code != 0) {
        throw PlatformApiException(
          code,
          message.isEmpty ? '请求失败（$code）' : message,
          map['data'],
        );
      }
      return map['data'];
    } on DioException catch (error) {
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
