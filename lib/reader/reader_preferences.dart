import 'dart:convert';

import 'package:book/common/local_store.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart';

/// Persistence adapter for the reader configuration and reader notes.
///
/// The adapter deliberately uses the existing [SpUtil] facade instead of
/// reaching into SharedPreferences. All keys belong to the `reader_v2:`
/// namespace so this storage can coexist with the rest of the application.
class ReaderPreferences {
  ReaderPreferences._();

  static const String configKey = 'reader_v2:preferences';
  static const String _bookmarksPrefix = 'reader_v2:bookmarks:';
  static const String _underlinesPrefix = 'reader_v2:underlines:';
  static const String _commentsPrefix = 'reader_v2:comments:';
  static const String defaultFontFamily = 'HarmonyOSSansSC';
  static const _defaultFlipType = FlipType.simulation;
  static const flipTypes = [
    FlipType.simulation,
    FlipType.cover,
    FlipType.slideHorizontal,
    FlipType.scrollVertical,
  ];

  /// Loads persisted settings, falling back to reader defaults for missing or
  /// malformed values. [SpUtil.getInstance] is intentionally not called here:
  /// AppInit owns SpUtil initialization and this adapter is synchronous on the
  /// hot reader-open path.
  static ReaderConfig loadConfig() {
    final config = ReaderConfig();
    config.setFontFamily(defaultFontFamily);
    config.setFlipType(_defaultFlipType);

    final values = _readMap(configKey);
    if (values == null) return config;

    final fontSize = _number(values['fontSize']);
    if (fontSize != null) _restoreFontSize(config, fontSize);

    final lineHeight = _number(values['lineHeight']);
    if (lineHeight != null) config.setLineHeight(lineHeight);

    final indent = _integer(values['firstLineIndent']);
    if (indent != null) config.setFirstLineIndent(indent);

    final paragraphSpacing = _number(values['paragraphSpacing']);
    if (paragraphSpacing != null) config.setParagraphSpacing(paragraphSpacing);

    final justify = values['justify'];
    if (justify is bool) config.setJustify(justify);

    final theme = values['theme'];
    if (theme is String && theme.isNotEmpty) {
      config.setTheme(ReaderTheme.fromAlias(theme));
    }

    final flipType = _flipTypeFrom(values['flipType']);
    if (flipType != null) config.setFlipType(flipType);

    final dimLevel = _number(values['dimLevel']);
    if (dimLevel != null) config.setDimLevel(dimLevel);

    final showSegmentComments = values['showSegmentComments'];
    if (showSegmentComments is bool) {
      config.setSegmentCommentsVisible(visible: showSegmentComments);
    }
    return config;
  }

  /// Saves the reader settings as one JSON object.
  static Future<void> saveConfig(ReaderConfig config) async {
    final values = <String, dynamic>{
      'fontSize': config.fontSize,
      'lineHeight': config.lineHeight,
      'firstLineIndent': config.firstLineIndent,
      'paragraphSpacing': config.paragraphSpacing,
      'justify': config.justify,
      'theme': config.theme.alias,
      'flipType':
          (flipTypes.contains(config.flipType)
                  ? config.flipType
                  : _defaultFlipType)
              .name,
      'dimLevel': config.dimLevel,
      'showSegmentComments': config.showSegmentComments,
    };
    await SpUtil.putString(configKey, jsonEncode(values));
  }

  static ReaderTheme themeFromAlias(String? alias) =>
      ReaderTheme.fromAlias(alias);

  static String _bookmarksKey(Object bookId) =>
      '$_bookmarksPrefix${bookId.toString()}';
  static String _underlinesKey(Object bookId) =>
      '$_underlinesPrefix${bookId.toString()}';
  static String _commentsKey(Object bookId) =>
      '$_commentsPrefix${bookId.toString()}';

  static Map<String, dynamic>? _readMap(String key) {
    try {
      final raw = SpUtil.getString(key);
      if (raw.isEmpty) return null;
      final value = jsonDecode(raw);
      if (value is Map<String, dynamic>) return value;
      if (value is Map) return Map<String, dynamic>.from(value);
    } catch (_) {
      // A corrupt preference must never prevent the reader from opening.
    }
    return null;
  }

  static List<Map<String, dynamic>> _readMapList(String key) {
    try {
      final raw = SpUtil.getString(key);
      if (raw.isEmpty) return <Map<String, dynamic>>[];
      final value = jsonDecode(raw);
      if (value is! List) return <Map<String, dynamic>>[];
      return value
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> _writeMapList(
    String key,
    Iterable<Map<String, dynamic>> values,
  ) async {
    await SpUtil.putString(key, jsonEncode(values.toList(growable: false)));
  }

  static double? _number(Object? value) {
    if (value is num && value.toDouble().isFinite) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value);
      return parsed?.isFinite == true ? parsed : null;
    }
    return null;
  }

  static int? _integer(Object? value) {
    if (value is int) return value;
    if (value is num && value.isFinite) return value.round();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static void _restoreFontSize(ReaderConfig config, double value) {
    final target = value.round().clamp(
      ReaderConfig.minFontSize.toInt(),
      ReaderConfig.maxFontSize.toInt(),
    );
    var steps = 0;
    while (config.fontSize < target && steps < 18) {
      config.increaseFont();
      steps++;
    }
    while (config.fontSize > target && steps < 18) {
      config.decreaseFont();
      steps++;
    }
  }

  static FlipType? _flipTypeFrom(Object? value) {
    if (value is! String) return null;
    for (final type in flipTypes) {
      if (type.name == value) return type;
    }
    return null;
  }
}

/// SharedPreferences-backed bookmarks, isolated by book id.
class LocalReaderBookmarkStore extends ReaderBookmarkStore {
  const LocalReaderBookmarkStore();

  @override
  Future<List<Bookmark>> load(Object bookId) async {
    final values = ReaderPreferences._readMapList(
      ReaderPreferences._bookmarksKey(bookId),
    );
    final result = <Bookmark>[];
    for (final value in values) {
      try {
        result.add(Bookmark.fromJson(value));
      } catch (_) {
        // Ignore one malformed item while preserving the remaining notes.
      }
    }
    return result;
  }

  @override
  Future<void> save(Object bookId, List<Bookmark> bookmarks) async {
    await ReaderPreferences._writeMapList(
      ReaderPreferences._bookmarksKey(bookId),
      bookmarks.map((bookmark) => bookmark.toJson()),
    );
  }
}

/// SharedPreferences-backed highlights, isolated by book id.
class LocalReaderUnderlineStore extends ReaderUnderlineStore {
  const LocalReaderUnderlineStore();

  @override
  Future<List<Underline>> load(Object bookId) async {
    final values = ReaderPreferences._readMapList(
      ReaderPreferences._underlinesKey(bookId),
    );
    final result = <Underline>[];
    for (final value in values) {
      try {
        result.add(Underline.fromJson(value));
      } catch (_) {
        // Ignore one malformed item while preserving the remaining notes.
      }
    }
    return result;
  }

  @override
  Future<void> save(Object bookId, List<Underline> underlines) async {
    await ReaderPreferences._writeMapList(
      ReaderPreferences._underlinesKey(bookId),
      underlines.map((underline) => underline.toJson()),
    );
  }
}

/// SharedPreferences-backed comments, isolated by book id.
class LocalReaderCommentStore extends ReaderCommentStore {
  const LocalReaderCommentStore();

  @override
  Future<List<Comment>> load(Object bookId) async {
    final values = ReaderPreferences._readMapList(
      ReaderPreferences._commentsKey(bookId),
    );
    final result = <Comment>[];
    for (final value in values) {
      try {
        result.add(Comment.fromJson(value));
      } catch (_) {
        // Ignore one malformed item while preserving the remaining notes.
      }
    }
    return result;
  }

  @override
  Future<void> save(Object bookId, List<Comment> comments) async {
    await ReaderPreferences._writeMapList(
      ReaderPreferences._commentsKey(bookId),
      comments.map((comment) => comment.toJson()),
    );
  }
}
