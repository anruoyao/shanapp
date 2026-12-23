import 'package:book/platform/platform_public_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses each public activity page and safe media independently', () {
    final profile = PlatformPublicProfile.fromJson({
      'ucode': 66001,
      'nickname': ' 山海读者 ',
      'avatar': '/uploads/avatar.png',
      'badges': ['阅读者', '阅读者', '荣誉', null],
      'author': {'bio': '写故事的人', 'title': '笔锋'},
      'works': {
        'page': 2,
        'pageSize': 12,
        'total': 13,
        'hasMore': false,
        'items': [
          {
            'id': 5,
            'title': '晨光',
            'words': 24000,
            'finished': true,
            'cover': 'https://example.test/cover.png',
          },
          {'id': 0, 'title': '不可打开'},
        ],
      },
      'posts': {
        'page': 1,
        'pageSize': 10,
        'total': 11,
        'hasMore': true,
        'items': [
          {
            'id': 4,
            'title': '读书讨论 <书名> &lt;',
            'text': ' 第一行 &amp;\n第二行 <b>仍是文字</b> ',
            'is_pinned': true,
            'is_featured': true,
            'images': [
              '/club/media/p.png',
              'javascript:bad',
              'https://name:secret@example.test/img.png',
            ],
          },
        ],
      },
      'reviews': {
        'items': [
          {'id': 20, 'book_id': 5, 'book_title': '晨光', 'text': '读完了'},
        ],
      },
      'paragraphs': {
        'items': [
          {
            'chapter_id': 75,
            'paragraph': 2,
            'chapter_title': '第一章',
            'book_id': 5,
            'book_title': '晨光',
            'text': '期待后续',
          },
          {'chapter_id': 75, 'paragraph': 0, 'book_id': 5, 'text': '非段落'},
        ],
      },
    });

    expect(profile.userCode, 66001);
    expect(profile.nickname, '山海读者');
    expect(profile.avatar, 'https://shbook.top/uploads/avatar.png');
    expect(profile.badges, ['阅读者', '荣誉']);
    expect(profile.author?.bio, '写故事的人');
    expect(profile.works.page, 2);
    expect(profile.works.pageSize, 12);
    expect(profile.works.total, 13);
    expect(profile.works.hasMore, isFalse);
    expect(profile.works.items.single.finished, isTrue);
    expect(profile.posts.hasMore, isTrue);
    expect(profile.posts.items.single.pinned, isTrue);
    expect(profile.posts.items.single.featured, isTrue);
    expect(profile.posts.items.single.title, '读书讨论 <书名> &lt;');
    expect(profile.posts.items.single.text, ' 第一行 &amp;\n第二行 <b>仍是文字</b> ');
    expect(profile.posts.items.single.images, [
      'https://shbook.top/club/media/p.png',
    ]);
    expect(profile.reviews.items.single.id, 20);
    expect(profile.paragraphs.items.single.chapterId, 75);
    expect(profile.paragraphs.items.single.paragraph, 2);
  });

  test('never reads a private nickname fallback or internal member ID', () {
    final profile = PlatformPublicProfile.fromJson({
      'ucode': 66001,
      'nickname': ' ',
      'username': 'private-login',
      'avatar': 'data:image/png;base64,xxx',
      'author': null,
    });
    expect(profile.nickname, '书友');
    expect(profile.avatar, isEmpty);
    expect(profile.author, isNull);
    expect(profile.posts.items, isEmpty);
    expect(profile.posts.hasMore, isFalse);
    expect(
      () => PlatformPublicProfile.fromJson({'id': 16}),
      throwsFormatException,
    );
  });
}
