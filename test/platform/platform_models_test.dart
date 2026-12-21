import 'dart:convert';

import 'package:book/entity/book_info.dart';
import 'package:book/platform/platform_config.dart';
import 'package:book/platform/platform_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('platform book maps to search item and local book id', () {
    final book = PlatformBook.fromJson(const {
      'id': 8948,
      'title': '穿成七零毒妇，我靠超市暴富',
      'author': '青禾',
      'cover': 'https://sh.mariawk.cn/uploads/thumb/1.jpg',
      'description': '简介',
      'category_id': 11,
      'category': '历史·军事',
      'state': '连载',
      'words': 83433,
      'update_time': '2026-11-16 23:24:26',
      'tags': ['穿越'],
      'visits': 15,
      'subscribe_count': 1,
    });

    final item = book.toSearchItem();
    expect(item.id, 'shbook:8948');
    expect(item.bookUrl, '8948');
    expect(item.sourceUrl, PlatformConfig.sourceUrl);
    expect(item.name, '穿成七零毒妇，我靠超市暴富');
    expect(item.category, '历史·军事');

    final local = book.toBook(latestChapter: '第29章');
    expect(local.id, 'shbook:8948');
    expect(local.latestChapter, '第29章');
  });

  test('book detail maps latest chapter and paid fields', () {
    final detail = PlatformBookDetail.fromJson(const {
      'id': 9659,
      'title': '穿成子婴杀赵高，建万世大秦',
      'author': 'wszgr43447747',
      'cover': 'https://sh.mariawk.cn/cover.jpg',
      'description': '简介',
      'category_id': 11,
      'category': '历史·军事',
      'state': '连载',
      'words': 83433,
      'update_time': '2026-11-16 23:24:26',
      'visits': 15,
      'chapter_count': 29,
      'first_chapter': {'chapter_id': 28343, 'title': '第1章： 朕，子婴'},
      'latest_chapter': {'chapter_id': 29689, 'title': '第29章：蟜字'},
      'paid_book': false,
      'free_chapters': 10,
      'chapter_price': 5,
      'full_price': 0,
      'shelved': false,
      'bought_full': false,
      'read_chapter_id': 0,
    });

    expect(detail.chapterCount, 29);
    expect(detail.firstChapter?.chapterId, 28343);
    expect(detail.latestChapter?.title, '第29章：蟜字');

    final info = detail.toBookInfo();
    expect(info.id, 'shbook:9659');
    expect(info.status, '连载');
    expect(info.latestChapter, '第29章：蟜字');
    expect(info.ratingCount, 15);
    expect(info.originName, PlatformConfig.sourceName);
  });

  test('book characters keep their order through detail and route JSON', () {
    final detail = PlatformBookDetail.fromJson(const {
      'characters': [
        {
          'name': '林遥',
          'avatar': 'https://shbook.top/uploads/characters/a.png',
          'role': '主角',
          'description': '云游剑客。\n师从青崖真人。',
        },
        {'name': '沈枝', 'role': '同门'},
        null,
        {'name': ' '},
      ],
    });

    final json = jsonDecode(jsonEncode(detail.toBookInfo()));
    final characters = BookInfo.fromJson(
      json as Map<String, dynamic>,
    ).characters;
    expect(characters.map((item) => item.name), ['林遥', '沈枝']);
    expect(characters.first.role, '主角');
    expect(characters.first.description, '云游剑客。\n师从青崖真人。');
    expect(
      characters.first.avatar,
      'https://shbook.top/uploads/characters/a.png',
    );
    expect(characters.last.avatar, isEmpty);
    expect(BookInfo.fromJson(const {}).characters, isEmpty);
    expect(PlatformBookDetail.fromJson(const {}).characters, isEmpty);
  });

  test('catalog and chapter payloads parse', () {
    final catalog = PlatformCatalogPage.fromJson(const {
      'book_id': 9659,
      'title': '测试',
      'list': [
        {
          'id': 28343,
          'title': '第1章',
          'index': 1,
          'is_free': true,
          'bought': false,
          'words': '2386',
          'update_time': '2026-11-16 23:24:26',
        },
        {
          'id': 28344,
          'title': '第2章',
          'index': 2,
          'is_free': 0,
          'bought': 1,
          'reason': 'pay',
        },
      ],
      'total': 2,
      'page': 1,
      'pages': 1,
      'page_size': 200,
      'chapter_price': 5,
    });

    expect(catalog.list, hasLength(2));
    expect(catalog.list.first.isFree, isTrue);
    expect(catalog.list.first.words, 2386);
    expect(catalog.list.first.updateTime, '2026-11-16 23:24:26');
    expect(catalog.list.last.isFree, isFalse);
    expect(catalog.list.last.bought, isTrue);
    expect(catalog.list.last.reason, 'pay');
    expect(catalog.list.last.words, 0);
    expect(PlatformChapter.fromJson(const {'word_count': 3188}).words, 3188);

    final chapter = PlatformChapterContent.fromJson(const {
      'book_id': 9659,
      'book_title': '测试',
      'chapter_id': 28343,
      'chapter_title': '第1章',
      'content': '<p>正文</p>',
      'locked': 0,
      'reason': '',
      'tip': '',
      'bought': false,
      'price': 5,
      'balance': 0,
      'prev_chapter_id': 0,
      'next_chapter_id': 28344,
      'update_time': '2026-11-16 23:24:26',
    });

    expect(chapter.locked, isFalse);
    expect(chapter.nextChapterId, 28344);
    expect(chapter.content, '<p>正文</p>');
  });

  test('local book ids round-trip through bookIdOf', () {
    expect(PlatformConfig.bookIdOf('shbook:9659'), 9659);
    expect(PlatformConfig.bookIdOf('9659'), 9659);
    expect(PlatformConfig.bookIdOf(''), isNull);
    expect(PlatformConfig.bookIdOf('invalid'), isNull);
    expect(
      PlatformConfig.chapterKey('shbook:9659', 28343),
      'shbook:9659:c28343',
    );
  });
}
