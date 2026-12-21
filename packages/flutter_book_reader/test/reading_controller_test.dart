import 'dart:async';

import 'package:flutter_book_reader/flutter_book_reader.dart';
import 'package:flutter_book_reader/src/controller/chapter_content_mixin.dart';
import 'package:flutter_book_reader/src/controller/reading_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_book_source.dart';

void main() {
  const Size viewport = Size(300, 500);

  test('分页 / 翻页 / 切章 全流程（无 Widget，仅控制器）', () async {
    final FakeBookSource source = FakeBookSource(chapters: 5);
    final BookManifest manifest = await source.loadManifest();
    final ReadingController c = ReadingController(
      source: source,
      manifest: manifest,
    );
    addTearDown(c.dispose);

    await c.ensureLoaded(0);
    c.updateViewport(viewport, TextScaler.noScaling);
    expect(c.pages.length, greaterThan(1), reason: '整章应分成多页');

    c.goToPage(1);
    expect(c.pageIndex, 1);

    // 本章末页再 nextPage 应切到下一章
    c.goToPage(c.pages.length - 1);
    c.nextPage();
    expect(c.chapterIndex, 1);

    await c.ensureLoaded(1);
    c.updateViewport(viewport, TextScaler.noScaling);
    expect(c.globalProgress, greaterThan(0));
  });

  test('向前翻入上一章定位到最后一页', () async {
    final FakeBookSource source = FakeBookSource(chapters: 3);
    final BookManifest manifest = await source.loadManifest();
    final ReadingController c = ReadingController(
      source: source,
      manifest: manifest,
      startChapter: 2,
    );
    addTearDown(c.dispose);

    await c.ensureLoaded(1);
    await c.ensureLoaded(2);
    c.updateViewport(viewport, TextScaler.noScaling);

    c.loadChapter(1, atEnd: true);
    c.updateViewport(viewport, TextScaler.noScaling);
    expect(c.chapterIndex, 1);
    expect(c.pageIndex, c.pages.length - 1, reason: '应定位到上一章末页');
  });

  test('章节加载失败进入错误态，重试后恢复', () async {
    final FakeBookSource source = FakeBookSource(chapters: 5)..failing.add(0);
    final BookManifest manifest = await source.loadManifest();
    final ReadingController c = ReadingController(
      source: source,
      manifest: manifest,
    );
    addTearDown(c.dispose);

    await c.ensureLoaded(0);
    expect(c.hasError(0), isTrue);
    expect(c.bodyOf(0), isNull);

    source.failing.remove(0);
    await c.retry(0);
    expect(c.hasError(0), isFalse);
    expect(c.isLoaded(0), isTrue);
  });

  test('access change refreshes active and adjacent failed chapters', () async {
    final FakeBookSource source = FakeBookSource(chapters: 4)
      ..failing.addAll(<int>{0, 1, 2, 3});
    final ReadingController c = ReadingController(
      source: source,
      manifest: await source.loadManifest(),
      startChapter: 1,
    );
    addTearDown(c.dispose);
    await Future<void>.delayed(Duration.zero);
    await c.ensureLoaded(3);
    expect(<int>[0, 1, 2, 3].every(c.hasError), isTrue);

    source.failing.clear();
    c.invalidateChapterErrors((Object error) => error is Exception);
    await Future<void>.delayed(Duration.zero);
    expect(<int>[0, 1, 2].every(c.isLoaded), isTrue);
    expect(c.hasError(3), isFalse);
    expect(c.isLoaded(3), isFalse, reason: 'far chapters load on demand');
    await c.ensureLoaded(3);
    expect(c.isLoaded(3), isTrue);
  });

  test('account invalidation clears content and discards old pending reads',
      () async {
    final _PendingAccountSource source = _PendingAccountSource();
    final ReadingController c = ReadingController(
      source: source,
      manifest: await source.loadManifest(),
    );
    addTearDown(c.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(c.bodyOf(0), 'old account');
    c.updateViewport(viewport, TextScaler.noScaling);
    expect(c.pages, isNotEmpty);
    expect(c.isLoading(1), isTrue);

    source.newAccount = true;
    c.invalidateChapterContent();
    expect(c.bodyOf(0), isNull);
    expect(c.pages, isEmpty);
    await Future<void>.delayed(Duration.zero);
    expect(c.bodyOf(0), 'new account');
    expect(c.bodyOf(1), 'new account');
    source.oldBody.complete('late private body');
    await Future<void>.delayed(Duration.zero);
    expect(c.bodyOf(1), 'new account');
  });

  test('缓存有上限，远处章节被淘汰', () async {
    final FakeBookSource source = FakeBookSource(chapters: 40);
    final BookManifest manifest = await source.loadManifest();
    final ReadingController c = ReadingController(
      source: source,
      manifest: manifest,
    );
    addTearDown(c.dispose);

    for (int i = 0; i < 30; i++) {
      await c.ensureLoaded(i);
    }
    final int loaded = List<int>.generate(
      30,
      (int i) => i,
    ).where(c.isLoaded).length;
    expect(loaded, lessThanOrEqualTo(ChapterContentMixin.maxCachedChapters));
  });

  test('系统字体缩放变化会触发重新分页', () async {
    final FakeBookSource source = FakeBookSource(chapters: 2);
    final BookManifest manifest = await source.loadManifest();
    final ReadingController c = ReadingController(
      source: source,
      manifest: manifest,
    );
    addTearDown(c.dispose);

    await c.ensureLoaded(0);
    c.updateViewport(viewport, TextScaler.noScaling);
    final int base = c.pages.length;

    c.updateViewport(viewport, const TextScaler.linear(1.6));
    expect(c.pages.length, greaterThan(base), reason: '放大字体后页数应增加');
  });
}

class _PendingAccountSource extends FakeBookSource {
  _PendingAccountSource() : super(chapters: 2);

  final Completer<String> oldBody = Completer<String>();
  bool newAccount = false;

  @override
  Future<String> loadChapterBody(int index) async {
    if (newAccount) return 'new account';
    if (index == 1) return oldBody.future;
    return 'old account';
  }
}
