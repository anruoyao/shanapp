import 'dart:math' as math;

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_book_reviews.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/login_page.dart';
import 'package:book/view/person/public_user_profile_page.dart';
import 'package:flutter/material.dart';

const _unpublished = '未公开 · 仅自己可见';

/// Horizontal preview on the book landing page; discussion opens natively.
class BookReviewSection extends StatefulWidget {
  const BookReviewSection({
    super.key,
    required this.api,
    required this.bookId,
    required this.bookTitle,
  });

  final PlatformApi api;
  final int bookId;
  final String bookTitle;

  @override
  State<BookReviewSection> createState() => _BookReviewSectionState();
}

class _BookReviewSectionState extends State<BookReviewSection> {
  PlatformBookReviewPage? _page;
  String? _error;
  int _requestId = 0;
  bool _composing = false;

  @override
  void initState() {
    super.initState();
    PlatformSession.changes.addListener(_reload);
    _reload();
  }

  @override
  void didUpdateWidget(covariant BookReviewSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookId != widget.bookId || oldWidget.api != widget.api) {
      _reload();
    }
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final requestId = ++_requestId;
    setState(() {
      _page = null;
      _error = null;
    });
    try {
      final page = await widget.api.bookReviews(widget.bookId);
      if (!mounted || _requestId != requestId) return;
      setState(() => _page = page);
    } catch (error) {
      if (!mounted || _requestId != requestId) return;
      setState(() => _error = _message(error, '书评暂时无法加载'));
    }
  }

  Future<void> _write() async {
    final page = _page;
    if (_composing || page == null || page.writeBlockReason.isNotEmpty) return;
    _composing = true;
    final bookId = widget.bookId;
    final api = widget.api;
    try {
      final saved = await _composeReview(
        context,
        title: '写书评',
        limit: platformBookReviewLimit,
        captchaRequired: page.captchaRequired,
        requestCaptcha: () => api.bookReviewCaptcha(bookId: bookId),
        submit: (text, captcha) =>
            api.publishBookReview(bookId, text, captcha: captcha),
      );
      if (!mounted || saved == null || widget.bookId != bookId) return;
      _notifyPublished(context, saved);
      _reload();
    } finally {
      _composing = false;
    }
  }

  void _openList() => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => _BookReviewsScreen(
        api: widget.api,
        bookId: widget.bookId,
        bookTitle: widget.bookTitle,
        onChanged: () {
          if (mounted) _reload();
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final page = _page;
    return ColoredBox(
      color: palette.sheet,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    page == null ? '书评' : '书评（${page.publicCount}）',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _openList,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('查看全部'),
                      Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                ),
              ],
            ),
            if (_error case final error?)
              _ReviewNotice(error, onRetry: _reload)
            else if (page == null)
              const _ReviewSpinner()
            else ...[
              if (page.reviews.isEmpty)
                const _ReviewNotice('还没有书评，来分享你的阅读感受吧')
              else
                _ReviewCarousel(
                  api: widget.api,
                  reviews: page.reviews.take(5).toList(),
                  onChanged: () {
                    if (mounted) _reload();
                  },
                ),
              Align(
                alignment: Alignment.centerRight,
                child: page.writeBlockReason.isEmpty
                    ? TextButton.icon(
                        onPressed: _write,
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('写书评'),
                      )
                    : _ReviewNotice(page.writeBlockReason),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReviewCarousel extends StatelessWidget {
  const _ReviewCarousel({
    required this.api,
    required this.reviews,
    required this.onChanged,
  });

  final PlatformApi api;
  final List<PlatformBookReview> reviews;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final width = math.min(
          300.0,
          constraints.maxWidth * (reviews.length > 1 ? .82 : 1),
        );
        return SizedBox(
          height: 58 + 130 * math.max(1, textScale),
          child: ListView.separated(
            primary: false,
            scrollDirection: Axis.horizontal,
            itemCount: reviews.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final review = reviews[index];
              return SizedBox(
                width: width,
                child: _ReviewCard(
                  api: api,
                  review: review,
                  preview: true,
                  onTap: () =>
                      _openReview(context, api, review, onChanged: onChanged),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

void _openReview(
  BuildContext context,
  PlatformApi api,
  PlatformBookReview review, {
  VoidCallback? onChanged,
}) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) =>
          BookReviewDetailPage(api: api, review: review, onChanged: onChanged),
    ),
  );
}

class BookReviewDetailPage extends StatelessWidget {
  const BookReviewDetailPage({
    super.key,
    required this.api,
    required this.review,
    this.onChanged,
  });

  final PlatformApi api;
  final PlatformBookReview review;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) =>
      _BookReviewsScreen(api: api, reviewId: review.id, onChanged: onChanged);
}

/// Shared list mechanics for the full book review list and a review thread.
class _BookReviewsScreen extends StatefulWidget {
  const _BookReviewsScreen({
    required this.api,
    this.bookId,
    this.reviewId,
    this.bookTitle = '',
    this.onChanged,
  }) : assert((bookId == null) != (reviewId == null));

  final PlatformApi api;
  final int? bookId;
  final int? reviewId;
  final String bookTitle;
  final VoidCallback? onChanged;

  @override
  State<_BookReviewsScreen> createState() => _BookReviewsScreenState();
}

class _BookReviewsScreenState extends State<_BookReviewsScreen> {
  final _rows = <PlatformBookReview>[];
  PlatformBookReviewPage? _page;
  PlatformBookReview? _review;
  String? _error;
  int _generation = 0;
  bool _loading = false;
  bool _composing = false;

  bool get _isThread => widget.reviewId != null;

  @override
  void initState() {
    super.initState();
    PlatformSession.changes.addListener(_reset);
    _load(1);
  }

  @override
  void didUpdateWidget(covariant _BookReviewsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.api != oldWidget.api ||
        widget.bookId != oldWidget.bookId ||
        widget.reviewId != oldWidget.reviewId) {
      _reset();
    }
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_reset);
    super.dispose();
  }

  void _reset() {
    _generation++;
    _page = null;
    _review = null;
    _rows.clear();
    _loading = false;
    _load(1);
  }

  Future<void> _load(int page) async {
    if (_loading) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = _isThread
          ? await widget.api.bookReviewReplies(widget.reviewId!, page: page)
          : null;
      final result =
          detail?.page ??
          await widget.api.bookReviews(widget.bookId!, page: page);
      if (!mounted || generation != _generation) return;
      final existing = _rows.map((row) => row.id).toSet();
      setState(() {
        _page = result;
        _review = detail?.review;
        if (_review?.isPublic == false) {
          _rows.clear();
        } else {
          _rows.addAll(result.reviews.where((row) => existing.add(row.id)));
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        if (error is PlatformApiException &&
            (error.code == 404 || error.code == 403)) {
          _page = null;
          _review = null;
          _rows.clear();
        }
        _loading = false;
        _error = _message(error, '暂时无法加载，请稍后再试');
      });
    }
  }

  void _threadChanged() {
    if (!mounted) return;
    widget.onChanged?.call();
    _reset();
  }

  Future<void> _write([PlatformBookReview? parent]) async {
    final page = _page;
    if (_composing ||
        page == null ||
        page.writeBlockReason.isNotEmpty ||
        (_isThread && _review?.isPublic != true)) {
      return;
    }
    _composing = true;
    final api = widget.api;
    final bookId = widget.bookId;
    final reviewId = widget.reviewId;
    try {
      final saved = await _composeReview(
        context,
        title: reviewId == null
            ? '写书评'
            : (parent == null ? '写回复' : '回复 ${parent.author}'),
        limit: reviewId == null
            ? platformBookReviewLimit
            : platformBookReplyLimit,
        captchaRequired: page.captchaRequired,
        requestCaptcha: () =>
            api.bookReviewCaptcha(bookId: bookId, reviewId: reviewId),
        submit: (text, captcha) => reviewId == null
            ? api.publishBookReview(bookId!, text, captcha: captcha)
            : api.publishBookReviewReply(
                reviewId,
                text,
                replyId: parent?.id,
                captcha: captcha,
              ),
      );
      if (!mounted ||
          saved == null ||
          widget.bookId != bookId ||
          widget.reviewId != reviewId) {
        return;
      }
      _notifyPublished(context, saved, isReply: _isThread);
      _threadChanged();
    } finally {
      _composing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final page = _page;
    final review = _review;
    final canWrite = page != null && page.writeBlockReason.isEmpty;
    final showCount = _isThread ? '全部回复' : '全部书评';
    final header = <Widget>[
      if (review != null) _ReviewCard(api: widget.api, review: review),
      if (widget.bookTitle.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 6),
          child: Text(
            widget.bookTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      if (page != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 14),
          child: Text(
            '$showCount（${page.publicCount}）',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      if (page != null && _rows.isEmpty)
        _ReviewNotice(_isThread ? '暂无回复' : '还没有书评'),
    ];
    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        title: Text(_isThread ? '书评详情' : '全部书评'),
        backgroundColor: palette.sheet,
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        itemCount: header.length + _rows.length + 1,
        itemBuilder: (context, index) {
          if (index < header.length) return header[index];
          final offset = index - header.length;
          if (offset < _rows.length) {
            final row = _rows[offset];
            return Padding(
              key: ValueKey(row.id),
              padding: const EdgeInsets.only(bottom: 8),
              child: _ReviewCard(
                api: widget.api,
                review: row,
                showReplyCount: !_isThread,
                onTap: _isThread
                    ? null
                    : () => _openReview(
                        context,
                        widget.api,
                        row,
                        onChanged: _threadChanged,
                      ),
                onReply: _isThread && canWrite && row.isPublic
                    ? () => _write(row)
                    : null,
              ),
            );
          }
          if (_loading) return const _ReviewSpinner();
          if (_error case final message?) {
            return _ReviewNotice(
              message,
              onRetry: () => _load(page?.nextPage ?? 1),
            );
          }
          if (page?.nextPage case final next?) {
            return Center(
              child: TextButton(
                onPressed: () => _load(next),
                child: const Text('加载更多'),
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),
      bottomNavigationBar: page == null
          ? null
          : ColoredBox(
              color: palette.sheet,
              child: SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: canWrite
                    ? FilledButton.icon(
                        onPressed: _write,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: Text(_isThread ? '写回复' : '写书评'),
                      )
                    : _ReviewNotice(page.writeBlockReason),
              ),
            ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({
    required this.api,
    required this.review,
    this.preview = false,
    this.showReplyCount = false,
    this.onTap,
    this.onReply,
  });

  final PlatformApi api;
  final PlatformBookReview review;
  final bool preview;
  final bool showReplyCount;
  final VoidCallback? onTap;
  final VoidCallback? onReply;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final border = BorderRadius.circular(12);
    final meta = TextStyle(fontSize: 12, color: palette.inkSecondary);
    final profile = review.authorCode > 0
        ? () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) =>
                  PublicUserProfilePage(userCode: review.authorCode, api: api),
            ),
          )
        : null;
    return Material(
      color: preview ? palette.fill : palette.sheet,
      borderRadius: border,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: preview ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Semantics(
                    button: profile != null,
                    label: profile == null ? null : '查看${review.author}的主页',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: profile,
                      child: SizedBox.square(
                        dimension: 42,
                        child: Center(
                          child: review.avatar.isEmpty
                              ? CircleAvatar(
                                  radius: 17,
                                  backgroundColor: palette.accentSoft,
                                  foregroundColor: palette.accent,
                                  child: const Icon(
                                    Icons.person_outline_rounded,
                                    size: 18,
                                  ),
                                )
                              : PicWidget(
                                  review.avatar,
                                  width: 34,
                                  height: 34,
                                  radius: 17,
                                ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          review.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (review.createdAt.isNotEmpty)
                          Text(
                            review.createdAt.split(' ').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: meta,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (review.quote case final quote?)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: palette.fill,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '@${quote.author}：${quote.text}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: meta,
                  ),
                ),
              Text(
                review.text,
                maxLines: preview ? 3 : (onTap == null ? null : 6),
                overflow: preview || onTap != null
                    ? TextOverflow.ellipsis
                    : null,
                style: TextStyle(
                  color: palette.ink,
                  height: 1.45,
                  fontSize: 14,
                ),
              ),
              if (preview) const Spacer() else const SizedBox(height: 6),
              if (!review.isPublic)
                Text(
                  _unpublished,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: meta.copyWith(color: palette.accent),
                )
              else if (preview || showReplyCount) ...[
                if (preview && review.latestReply.isNotEmpty)
                  Text(
                    '回复：${review.latestReply}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: meta,
                  ),
                Row(
                  children: [
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 14,
                      color: palette.inkSecondary,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        '${review.replyCount} 条回复',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: meta,
                      ),
                    ),
                  ],
                ),
              ],
              if (onReply != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onReply,
                    child: const Text('回复'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewNotice extends StatelessWidget {
  const _ReviewNotice(this.text, {this.onRetry});
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: AppPalette.of(context).inkSecondary),
        ),
        if (onRetry != null)
          TextButton(onPressed: onRetry, child: const Text('重试')),
      ],
    ),
  );
}

class _ReviewSpinner extends StatelessWidget {
  const _ReviewSpinner();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(18),
    child: Center(
      child: SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );
}

String _message(Object? error, String fallback) =>
    error is PlatformApiException ? error.message : fallback;

typedef _SubmitReview =
    Future<PlatformBookReviewPublication> Function(
      String,
      PlatformBookReviewCaptchaAnswer?,
    );
typedef _RequestCaptcha = Future<PlatformBookReviewCaptcha?> Function();

Future<bool?> _openReviewLogin(BuildContext context) =>
    Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const Login(returnToCaller: true)),
    );

Future<PlatformBookReviewPublication?> _composeReview(
  BuildContext context, {
  required String title,
  required int limit,
  required bool captchaRequired,
  required _RequestCaptcha requestCaptcha,
  required _SubmitReview submit,
}) async {
  if (PlatformSession.account == null) await _openReviewLogin(context);
  final account = PlatformSession.account;
  if (!context.mounted || account == null) return null;
  return showModalBottomSheet<PlatformBookReviewPublication>(
    context: context,
    isScrollControlled: true,
    enableDrag: false,
    isDismissible: false,
    useSafeArea: true,
    builder: (_) => _ReviewComposer(
      account: account,
      title: title,
      limit: limit,
      captchaRequired: captchaRequired,
      requestCaptcha: requestCaptcha,
      submit: submit,
    ),
  );
}

void _notifyPublished(
  BuildContext context,
  PlatformBookReviewPublication saved, {
  bool isReply = false,
}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        saved.isPublic ? (isReply ? '回复已发布' : '书评已发布') : '已提交，审核通过后公开',
      ),
    ),
  );
}

class _ReviewComposer extends StatefulWidget {
  const _ReviewComposer({
    required this.account,
    required this.title,
    required this.limit,
    required this.captchaRequired,
    required this.requestCaptcha,
    required this.submit,
  });

  final PlatformAccount account;
  final String title;
  final int limit;
  final bool captchaRequired;
  final _RequestCaptcha requestCaptcha;
  final _SubmitReview submit;

  @override
  State<_ReviewComposer> createState() => _ReviewComposerState();
}

class _ReviewComposerState extends State<_ReviewComposer> {
  final _text = TextEditingController();
  final _answer = TextEditingController();
  late PlatformAccount _account = widget.account;
  late bool _captchaRequired = widget.captchaRequired;
  PlatformBookReviewCaptcha? _captcha;
  String? _error;
  String? _captchaError;
  bool _loadingCaptcha = false;
  int _captchaRequest = 0;
  bool _saving = false;
  bool _needsLogin = false;
  bool _signingIn = false;

  @override
  void initState() {
    super.initState();
    PlatformSession.changes.addListener(_accountChanged);
    if (_captchaRequired) _loadCaptcha();
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_accountChanged);
    _text.dispose();
    _answer.dispose();
    super.dispose();
  }

  bool get _sameAccount => PlatformSession.account == _account;

  void _accountChanged() {
    if (PlatformSession.account?.id != widget.account.id) _text.clear();
    setState(() {
      _captchaRequest++;
      _loadingCaptcha = false;
      _captcha = null;
      _answer.clear();
    });
  }

  Future<void> _loginAgain() async {
    if (_signingIn) return;
    setState(() => _signingIn = true);
    final signedIn = await _openReviewLogin(context);
    if (!mounted) return;
    setState(() {
      _signingIn = false;
      final account = PlatformSession.account;
      if (signedIn == true &&
          account != null &&
          account.id == widget.account.id) {
        _account = account;
        _needsLogin = false;
        _error = null;
      }
    });
    if (_sameAccount && !_needsLogin && _captchaRequired) _loadCaptcha();
  }

  Future<void> _loadCaptcha() async {
    if (_loadingCaptcha || _saving || !_sameAccount || _needsLogin) return;
    final request = ++_captchaRequest;
    setState(() {
      _loadingCaptcha = true;
      _captchaError = null;
    });
    try {
      final challenge = await widget.requestCaptcha();
      if (!mounted || request != _captchaRequest) return;
      setState(() {
        _loadingCaptcha = false;
        _captchaRequired = challenge != null;
        _captcha = challenge;
        _answer.clear();
      });
    } catch (error) {
      if (!mounted || request != _captchaRequest) return;
      setState(() {
        _loadingCaptcha = false;
        _needsLogin = error is PlatformApiException && error.unauthorized;
        _captchaError = _message(error, '验证码暂不可用，请稍后重试');
        // A rate-limited refresh did not replace a still-valid image.
        if (error is! PlatformApiException || error.code != 429) {
          _captcha = null;
          _answer.clear();
        }
      });
    }
  }

  bool get _hasAnswer {
    final challenge = _captcha;
    final answer = _answer.text.trim();
    return challenge != null &&
        answer.length == challenge.codeLength &&
        RegExp(r'^[a-zA-Z0-9]+$').hasMatch(answer);
  }

  Future<void> _publish() async {
    if (_saving || _loadingCaptcha || !_sameAccount || _needsLogin) return;
    final captcha = _captcha;
    if (_captchaRequired && !_hasAnswer) return;
    if (captcha != null && !DateTime.now().isBefore(captcha.expiresAt)) {
      setState(() {
        _captchaError = '验证码已过期，请更换图片';
        _captcha = null;
        _answer.clear();
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final receipt = await widget.submit(
        _text.text,
        captcha == null ? null : (id: captcha.id, code: _answer.text.trim()),
      );
      if (mounted) Navigator.of(context).pop(_sameAccount ? receipt : null);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _needsLogin = error is PlatformApiException && error.unauthorized;
        if (error is PlatformApiException &&
            error.code == platformBookReviewCaptchaRequired) {
          _captchaRequired = true;
          _captchaError = _message(error, '请重新获取验证码');
          _captcha = null;
          _answer.clear();
        } else {
          _error = _needsLogin ? '登录已失效，请重新登录' : _message(error, '发表失败，请稍后再试');
        }
      });
    }
  }

  Widget _captchaInput() {
    final challenge = _captcha;
    final enabled =
        !_saving && !_loadingCaptcha && _sameAccount && !_needsLogin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (_loadingCaptcha)
              const Expanded(child: _ReviewSpinner())
            else if (challenge != null)
              Flexible(
                child: Image.memory(
                  challenge.image,
                  width: 160,
                  height: 45,
                  fit: BoxFit.contain,
                  semanticLabel: '图片验证码',
                  errorBuilder: (_, _, _) => const Text('验证码图片无法显示'),
                ),
              ),
            TextButton(
              onPressed: enabled ? _loadCaptcha : null,
              child: Text(challenge == null ? '获取验证码' : '换一张'),
            ),
          ],
        ),
        TextField(
          controller: _answer,
          enabled: enabled && challenge != null,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          maxLength: challenge?.codeLength,
          onChanged: (_) => setState(() => _captchaError = null),
          decoration: InputDecoration(
            labelText: '图片验证码',
            hintText: '输入图片中的字符',
            errorText: _captchaError,
            errorMaxLines: 3,
            counterText: '',
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = _text.text.trim().runes.length;
    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(18, 12, 18, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                TextField(
                  controller: _text,
                  enabled: !_saving && _sameAccount,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 6,
                  onChanged: (_) => setState(() {
                    if (!_needsLogin) _error = null;
                  }),
                  decoration: InputDecoration(
                    labelText: '内容',
                    hintText: '分享你的想法',
                    counterText: '$count/${widget.limit}',
                    errorText: !_sameAccount
                        ? '账号已切换，请关闭后重新编辑'
                        : (count > widget.limit ? '字数超过上限' : _error),
                    errorMaxLines: 3,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                if (_captchaRequired) ...[
                  _captchaInput(),
                  const SizedBox(height: 10),
                ],
                if (_needsLogin && _sameAccount)
                  TextButton(
                    onPressed: _signingIn ? null : _loginAgain,
                    child: const Text('重新登录'),
                  ),
                FilledButton(
                  onPressed:
                      _saving ||
                          _loadingCaptcha ||
                          !_sameAccount ||
                          _needsLogin ||
                          (_captchaRequired && !_hasAnswer) ||
                          count == 0 ||
                          count > widget.limit
                      ? null
                      : _publish,
                  child: Text(_saving ? '发表中…' : '发表'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
