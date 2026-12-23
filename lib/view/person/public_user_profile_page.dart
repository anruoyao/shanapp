import 'dart:async';

import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/event/event.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_book_reviews.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_navigation.dart';
import 'package:book/platform/platform_public_profile.dart';
import 'package:book/view/book/book_review_section.dart';
import 'package:book/view/book/read_book.dart';
import 'package:book/view/community/community_page.dart';
import 'package:flutter/material.dart';

/// Public reader profile, independent of the signed-in user's personal center.
class PublicUserProfilePage extends StatefulWidget {
  const PublicUserProfilePage({
    required this.userCode,
    required this.api,
    super.key,
  });

  final int userCode;
  final PlatformApi api;

  @override
  State<PublicUserProfilePage> createState() => _PublicUserProfilePageState();
}

enum _Activity {
  posts('帖子', '还没有公开发表的帖子'),
  reviews('书评', '还没有公开发表的书评'),
  paragraphs('段评', '还没有公开发表的段评'),
  works('作品', '暂无公开作品');

  const _Activity(this.label, this.empty);

  final String label;
  final String empty;

  PlatformPublicProfilePage<Object> of(PlatformPublicProfile profile) =>
      switch (this) {
        posts => profile.posts,
        reviews => profile.reviews,
        paragraphs => profile.paragraphs,
        works => profile.works,
      };
}

class _PublicUserProfilePageState extends State<PublicUserProfilePage> {
  final _scroll = ScrollController();
  PlatformPublicProfile? _profile;
  _Activity _activity = _Activity.posts;
  String? _error;
  bool _loading = true;
  int _request = 0;
  final Set<int> _handledDeletedTopics = {};
  StreamSubscription<ClubTopicDeleted>? _topicDeletedSubscription;

  @override
  void initState() {
    super.initState();
    _topicDeletedSubscription = eventBus.on<ClubTopicDeleted>().listen(
      _onTopicDeleted,
    );
    _load();
  }

  @override
  void didUpdateWidget(covariant PublicUserProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userCode == widget.userCode && oldWidget.api == widget.api) {
      return;
    }
    _request++;
    _handledDeletedTopics.clear();
    _profile = null;
    _activity = _Activity.posts;
    _load();
  }

  @override
  void dispose() {
    unawaited(_topicDeletedSubscription?.cancel());
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({int? page, Map<_Activity, int>? requestedPages}) async {
    final request = ++_request;
    final profile = _profile;
    final activity = _activity;
    final userCode = widget.userCode;
    int pageFor(_Activity section) {
      if (requestedPages != null) return requestedPages[section] ?? 1;
      if (page == null || profile == null) return 1;
      return section == activity ? page : section.of(profile).page;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (userCode < 1) throw PlatformApiException(404, '没有找到该书友的公开主页');
      final result = await widget.api.publicProfile(
        userCode,
        worksPage: pageFor(_Activity.works),
        postsPage: pageFor(_Activity.posts),
        reviewsPage: pageFor(_Activity.reviews),
        paragraphsPage: pageFor(_Activity.paragraphs),
      );
      if (!mounted || request != _request) return;
      if (result.userCode != userCode) {
        throw const FormatException('公开主页与用户不一致');
      }
      setState(() {
        _profile = result;
        _loading = false;
      });
      if (page != null && activity == _activity && _scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        if (error is PlatformApiException && error.code == 404) {
          _profile = null;
          _error = '没有找到该书友的公开主页';
        } else {
          _error = page == null ? '公开主页暂时无法加载' : '加载这一页失败，请重试';
        }
        _loading = false;
      });
    }
  }

  void _onTopicDeleted(ClubTopicDeleted event) {
    if (!mounted ||
        event.authorUserCode != widget.userCode ||
        !_handledDeletedTopics.add(event.topicId)) {
      return;
    }

    final profile = _profile;
    if (profile == null) {
      // Invalidate any response started before the successful deletion.
      ++_request;
      unawaited(_load());
      return;
    }

    final currentPosts = profile.posts;
    final remaining = currentPosts.total > 0 ? currentPosts.total - 1 : 0;
    final updatedPosts = PlatformPublicProfilePage<PlatformPublicPost>(
      page: currentPosts.page,
      pageSize: currentPosts.pageSize,
      total: remaining,
      hasMore:
          currentPosts.hasMore &&
          (currentPosts.pageSize == 0 ||
              remaining > currentPosts.page * currentPosts.pageSize),
      items: List.unmodifiable(
        currentPosts.items.where((post) => post.id != event.topicId),
      ),
    );
    setState(() {
      _profile = PlatformPublicProfile(
        userCode: profile.userCode,
        nickname: profile.nickname,
        avatar: profile.avatar,
        badges: profile.badges,
        author: profile.author,
        posts: updatedPosts,
        reviews: profile.reviews,
        paragraphs: profile.paragraphs,
        works: profile.works,
      );
    });

    // A delete can shift the last page, so reconcile posts from page one.
    // Keep the readers' other activity sections on the pages they were viewing.
    unawaited(
      _load(
        requestedPages: {
          _Activity.posts: 1,
          _Activity.reviews: profile.reviews.page,
          _Activity.paragraphs: profile.paragraphs.page,
          _Activity.works: profile.works.page,
        },
      ),
    );
  }

  Future<void> _openBook(int id) =>
      openPlatformBookDetail(context, id, api: widget.api);

  Future<void> _openPost(PlatformPublicPost post) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => CommunityTopicPage(topicId: post.id, api: widget.api),
        ),
      );

  Future<void> _openReview(
    PlatformPublicProfile profile,
    PlatformPublicReview review,
  ) => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => BookReviewDetailPage(
        api: widget.api,
        review: PlatformBookReview(
          id: review.id,
          author: profile.nickname,
          text: review.text,
          avatar: profile.avatar,
          createdAt: review.createdAt,
        ),
      ),
    ),
  );

  Future<void> _openChapter(PlatformPublicParagraph comment) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ReadBook(
            PlatformBook(id: comment.bookId, title: comment.bookTitle).toBook(),
            chapterId: comment.chapterId,
            api: widget.api,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final profile = _profile;
    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        title: const Text('书友主页'),
        backgroundColor: palette.sheet,
        surfaceTintColor: Colors.transparent,
      ),
      body: profile == null
          ? Center(
              child: _loading
                  ? const CircularProgressIndicator(semanticsLabel: '正在加载书友主页')
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.menu_book_outlined,
                          size: 32,
                          color: palette.inkTertiary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: palette.inkSecondary),
                        ),
                        const SizedBox(height: 4),
                        TextButton(onPressed: _load, child: const Text('重试')),
                      ],
                    ),
            )
          : _buildProfile(profile, palette),
    );
  }

  Widget _buildProfile(PlatformPublicProfile profile, AppPalette palette) {
    final page = _activity.of(profile);
    return RefreshIndicator(
      onRefresh: _load,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
            children: [
              _ProfileHeader(profile: profile),
              const SizedBox(height: 22),
              _ActivityNavigation(
                profile: profile,
                selected: _activity,
                onSelected: (activity) => setState(() {
                  _activity = activity;
                  _error = null;
                }),
              ),
              const SizedBox(height: 18),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              if (_error != null)
                _InlineLoadError(message: _error!, onRetry: _load),
              if (page.items.isEmpty)
                _EmptyActivity(message: _activity.empty)
              else
                for (var index = 0; index < page.items.length; index++)
                  _TimelineEntry(
                    isLast: index == page.items.length - 1,
                    child: _activityCard(profile, page.items[index]),
                  ),
              if (page.page > 1 || page.hasMore)
                _PageNavigation(
                  page: page.page,
                  canGoBack: !_loading && page.page > 1,
                  canGoForward: !_loading && page.hasMore,
                  onBack: () => _load(page: page.page - 1),
                  onForward: () => _load(page: page.page + 1),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _activityCard(PlatformPublicProfile profile, Object item) =>
      switch (item) {
        PlatformPublicPost() => _ActivityCard(
          title: item.title.isEmpty ? '书友动态' : item.title,
          body: item.text,
          tags: [if (item.pinned) '置顶', if (item.featured) '精华'],
          date: _formatTimestamp(item.createdAt),
          images: item.images,
          onTap: () => _openPost(item),
        ),
        PlatformPublicReview() => _ActivityCard(
          title: '《${item.bookTitle}》',
          body: item.text,
          date: _formatTimestamp(item.createdAt),
          metadata: const ['查看书评'],
          onTap: () => _openReview(profile, item),
        ),
        PlatformPublicParagraph() => _ActivityCard(
          title: '《${item.bookTitle}》',
          body: item.text,
          metadata: [item.chapterTitle, '第 ${item.paragraph} 段', '查看章节'],
          date: _formatTimestamp(item.createdAt),
          onTap: () => _openChapter(item),
        ),
        PlatformPublicWork() => _ActivityCard(
          title: item.title,
          body: item.description,
          metadata: [
            item.category,
            item.finished ? '完结' : '连载',
            '${item.words} 字',
          ],
          cover: item.cover,
          onTap: () => _openBook(item.id),
        ),
        _ => const SizedBox.shrink(),
      };
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.profile});

  final PlatformPublicProfile profile;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final bio = profile.author?.bio ?? '';
    final title = profile.author?.title ?? '';
    final badges = {...profile.badges, if (title.isNotEmpty) title};
    final inkStart = palette.dark
        ? const Color(0xFF28313E)
        : const Color(0xFF354355);
    final inkEnd = palette.dark
        ? const Color(0xFF1D242E)
        : const Color(0xFF25303E);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [inkStart, inkEnd],
          ),
          boxShadow: palette.cardShadow,
        ),
        child: Stack(
          children: [
            Positioned(
              top: -54,
              right: -30,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: Container(
                    width: 166,
                    height: 166,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.055),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(width: 15, height: 2, color: palette.gold),
                      const SizedBox(width: 8),
                      Text(
                        '书友档案',
                        style: TextStyle(
                          color: palette.gold,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: palette.gold.withValues(alpha: 0.8),
                          ),
                        ),
                        child: PicWidget(
                          profile.avatar,
                          width: 68,
                          height: 68,
                          radius: 34,
                          placeholder: const CircleAvatar(
                            radius: 34,
                            backgroundColor: Color(0xFF49566A),
                            foregroundColor: Color(0xFFF2D7A0),
                            child: Icon(Icons.person_outline_rounded, size: 35),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.nickname,
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      height: 1.2,
                                    ),
                              ),
                              if (badges.isNotEmpty) ...[
                                const SizedBox(height: 11),
                                _Badges(labels: badges, inverted: true),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (bio.isNotEmpty) ...[
                    const SizedBox(height: 17),
                    Container(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                    const SizedBox(height: 13),
                    Text(
                      bio,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.83),
                        fontSize: 14,
                        height: 1.55,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityNavigation extends StatelessWidget {
  const _ActivityNavigation({
    required this.profile,
    required this.selected,
    required this.onSelected,
  });

  final PlatformPublicProfile profile;
  final _Activity selected;
  final ValueChanged<_Activity> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.hairline)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final activity in _Activity.values)
                  _ActivityTab(
                    key: ValueKey('profile-tab-${activity.name}'),
                    label: '${activity.label} ${activity.of(profile).total}',
                    selected: selected == activity,
                    onTap: () => onSelected(activity),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActivityTab extends StatelessWidget {
  const _ActivityTab({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 68, minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: selected ? palette.accent : palette.inkSecondary,
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 9),
                    AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      width: selected ? 26 : 8,
                      height: 3,
                      decoration: BoxDecoration(
                        color: selected ? palette.accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(1.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({required this.child, required this.isLast});

  final Widget child;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: palette.accent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: palette.accent.withValues(alpha: 0.24),
                      width: 3,
                    ),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(top: 5),
                      width: 1,
                      color: palette.hairline,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 6 : 22),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    required this.title,
    required this.body,
    required this.onTap,
    this.date = '',
    this.cover,
    this.tags = const [],
    this.metadata = const [],
    this.images = const [],
  });

  final String title;
  final String body;
  final VoidCallback onTap;
  final String date;
  final String? cover;
  final List<String> tags;
  final List<String> metadata;
  final List<String> images;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final details = metadata.where((detail) => detail.isNotEmpty).join(' · ');
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (cover != null) ...[
                PicWidget(
                  cover!,
                  width: 46,
                  height: 66,
                  radius: AppDimens.coverRadius,
                ),
                const SizedBox(width: 11),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (date.isNotEmpty) ...[
                      Text(
                        date,
                        style: TextStyle(
                          color: palette.dark
                              ? palette.gold
                              : const Color(0xFF856128),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.1,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (tags.isNotEmpty) ...[
                      _Badges(labels: tags),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    if (body.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        body,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: palette.inkSecondary,
                          height: 1.52,
                        ),
                      ),
                    ],
                    if (images.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final url in images.take(3))
                            PicWidget(url, width: 54, height: 50, radius: 4),
                        ],
                      ),
                    ],
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        details,
                        style: TextStyle(
                          color: palette.inkSecondary,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.arrow_outward_rounded,
                  color: palette.inkTertiary,
                  size: 17,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badges extends StatelessWidget {
  const _Badges({required this.labels, this.inverted = false});

  final Iterable<String> labels;
  final bool inverted;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final label in labels)
          DecoratedBox(
            decoration: BoxDecoration(
              color: inverted
                  ? Colors.white.withValues(alpha: 0.08)
                  : palette.accentSoft,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(
                color: inverted
                    ? Colors.white.withValues(alpha: 0.13)
                    : palette.accent.withValues(alpha: 0.12),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              child: Text(
                label,
                style: TextStyle(
                  color: inverted ? const Color(0xFFF2D7A0) : palette.accent,
                  fontSize: 12,
                  height: 1.2,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _EmptyActivity extends StatelessWidget {
  const _EmptyActivity({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 18),
      child: Column(
        children: [
          Icon(
            Icons.auto_stories_outlined,
            size: 32,
            color: palette.inkTertiary,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineLoadError extends StatelessWidget {
  const _InlineLoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: palette.inkSecondary,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: palette.inkSecondary, height: 1.35),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

class _PageNavigation extends StatelessWidget {
  const _PageNavigation({
    required this.page,
    required this.canGoBack,
    required this.canGoForward,
    required this.onBack,
    required this.onForward,
  });

  final int page;
  final bool canGoBack;
  final bool canGoForward;
  final VoidCallback onBack;
  final VoidCallback onForward;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton(
            onPressed: canGoBack ? onBack : null,
            child: const Text('上一页'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '第 $page 页',
              style: TextStyle(color: palette.inkSecondary),
            ),
          ),
          TextButton(
            onPressed: canGoForward ? onForward : null,
            child: const Text('下一页'),
          ),
        ],
      ),
    );
  }
}

String _formatTimestamp(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '';
  final normalized = value.contains(' ') && !value.contains('T')
      ? value.replaceFirst(' ', 'T')
      : value;
  final date = DateTime.tryParse(normalized);
  if (date == null) return value;

  final local = date.toLocal();
  final day = '${local.year}年${local.month}月${local.day}日';
  final hasTime = value.contains(':') || value.contains('T');
  if (!hasTime) return day;
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day  $hour:$minute';
}
