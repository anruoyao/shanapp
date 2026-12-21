import 'package:book/common/local_store.dart';
import 'package:book/reader/reader_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await SpUtil.getInstance();
  });

  setUp(() async {
    final keys = SpUtil.getKeys()
        .where((key) => key.startsWith('reader_v2:'))
        .toList(growable: false);
    for (final key in keys) {
      await SpUtil.remove(key);
    }
  });

  test('loads defaults and restores all reader settings', () async {
    final defaults = ReaderPreferences.loadConfig();
    expect(defaults.fontFamily, ReaderPreferences.defaultFontFamily);
    expect(defaults.flipType, FlipType.simulation);

    final config = ReaderConfig();
    for (var i = 0; i < 8; i++) {
      config.increaseFont();
    }
    config.setLineHeight(2.1);
    config.setFirstLineIndent(4);
    config.setParagraphSpacing(20);
    config.setJustify(false);
    config.setTheme(ReaderTheme.night);
    config.setFlipType(FlipType.scrollVertical);
    config.setDimLevel(0.55);
    config.setSegmentCommentsVisible(visible: false);

    await ReaderPreferences.saveConfig(config);
    final loaded = ReaderPreferences.loadConfig();

    expect(loaded.fontSize, config.fontSize);
    expect(loaded.lineHeight, config.lineHeight);
    expect(loaded.firstLineIndent, config.firstLineIndent);
    expect(loaded.paragraphSpacing, config.paragraphSpacing);
    expect(loaded.justify, isFalse);
    expect(loaded.theme.alias, ReaderTheme.night.alias);
    expect(loaded.flipType, FlipType.scrollVertical);
    expect(loaded.dimLevel, config.dimLevel);
    expect(loaded.showSegmentComments, isFalse);
    expect(loaded.fontFamily, ReaderPreferences.defaultFontFamily);
  });

  test(
    'clamps persisted numeric settings and uses safe fallback for bad JSON',
    () async {
      await SpUtil.putString(
        ReaderPreferences.configKey,
        '{"fontSize":999,"lineHeight":-10,"firstLineIndent":99,'
        '"paragraphSpacing":999,"dimLevel":99,"flipType":"unknown"}',
      );

      final clamped = ReaderPreferences.loadConfig();
      expect(clamped.fontSize, ReaderConfig.maxFontSize);
      expect(clamped.lineHeight, ReaderConfig.minLineHeight);
      expect(clamped.firstLineIndent, 4);
      expect(clamped.paragraphSpacing, 32);
      expect(clamped.dimLevel, 0.7);
      expect(clamped.flipType, FlipType.simulation);

      await SpUtil.putString(ReaderPreferences.configKey, '{broken');
      final fallback = ReaderPreferences.loadConfig();
      expect(fallback.fontFamily, ReaderPreferences.defaultFontFamily);
      expect(fallback.flipType, FlipType.simulation);
    },
  );

  test('migrates the retired no-animation setting to simulation', () async {
    await SpUtil.putString(
      ReaderPreferences.configKey,
      '{"flipType":"none","theme":"${ReaderTheme.night.alias}",'
      '"showSegmentComments":false}',
    );
    final config = ReaderPreferences.loadConfig();
    addTearDown(config.dispose);
    expect(config.flipType, FlipType.simulation);
    expect(config.theme.alias, ReaderTheme.night.alias);
    expect(config.showSegmentComments, isFalse);

    await ReaderPreferences.saveConfig(config);
    expect(
      SpUtil.getString(ReaderPreferences.configKey),
      contains('"flipType":"simulation"'),
    );
  });

  test('stores notes independently for each book', () async {
    const bookmark = Bookmark(
      chapterIndex: 2,
      charOffset: 30,
      chapterTitle: '第二章',
      createdAt: 100,
    );
    const underline = Underline(
      chapterIndex: 2,
      start: 30,
      end: 36,
      text: '一段文字',
      chapterTitle: '第二章',
      createdAt: 100,
    );
    const comment = Comment(
      chapterIndex: 2,
      start: 30,
      end: 36,
      quote: '一段文字',
      text: '我的想法',
      chapterTitle: '第二章',
      createdAt: 100,
    );

    const bookmarks = LocalReaderBookmarkStore();
    const underlines = LocalReaderUnderlineStore();
    const comments = LocalReaderCommentStore();
    await bookmarks.save('book-a', const [bookmark]);
    await underlines.save('book-a', const [underline]);
    await comments.save('book-a', const [comment]);

    expect((await bookmarks.load('book-a')).single.key, bookmark.key);
    expect((await underlines.load('book-a')).single.key, underline.key);
    expect((await comments.load('book-a')).single.key, comment.key);
    expect(await bookmarks.load('book-b'), isEmpty);
    expect(await underlines.load('book-b'), isEmpty);
    expect(await comments.load('book-b'), isEmpty);
  });

  test('returns empty note lists when stored JSON is damaged', () async {
    await SpUtil.putString('reader_v2:bookmarks:book-a', '{bad');
    await SpUtil.putString('reader_v2:underlines:book-a', '"not-a-list"');
    await SpUtil.putString(
      'reader_v2:comments:book-a',
      '[{"chapterIndex":"bad"}]',
    );

    expect(await LocalReaderBookmarkStore().load('book-a'), isEmpty);
    expect(await LocalReaderUnderlineStore().load('book-a'), isEmpty);
    expect(await LocalReaderCommentStore().load('book-a'), isEmpty);
  });

  test(
    'does not share note keys across book ids with similar prefixes',
    () async {
      const first = Bookmark(
        chapterIndex: 0,
        charOffset: 1,
        chapterTitle: '甲',
        createdAt: 1,
      );
      const store = LocalReaderBookmarkStore();
      await store.save('book', const [first]);
      await store.save('book-2', const []);

      expect(await store.load('book'), hasLength(1));
      expect(await store.load('book-2'), isEmpty);
    },
  );
}
