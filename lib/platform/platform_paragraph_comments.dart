import 'dart:convert';

import 'package:book/platform/platform_models.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_book_reader/flutter_book_reader.dart';

class PlatformParagraph {
  const PlatformParagraph(this.number, this.hash, this.count);

  factory PlatformParagraph.fromJson(Map<String, dynamic> json) =>
      PlatformParagraph(
        platformInt(json['paragraph']),
        platformStr(json['hash']),
        platformInt(json['count']),
      );

  final int number;
  final String hash;
  final int count;

  static final _spacing = RegExp(r'[\p{Z}\x09-\x0d]+', unicode: true);

  /// The website numbers image-only paragraphs too. Pair the text paragraphs
  /// in order and require the complete sequence to match the on-screen body.
  static List<PlatformParagraph> match(
    String body,
    List<PlatformParagraph> published,
  ) {
    final rendered = readerParagraphsOf(body);
    if (rendered.length != published.length) return const [];
    for (var i = 0; i < rendered.length; i++) {
      final text = rendered[i].replaceAll(_spacing, '');
      if (sha256.convert(utf8.encode(text)).toString() != published[i].hash) {
        return const [];
      }
    }
    return published;
  }
}

class PlatformParagraphComment {
  const PlatformParagraphComment(
    this.id,
    this.author,
    this.text,
    this.createdAt, {
    this.avatar = '',
    this.isMine = false,
  });

  factory PlatformParagraphComment.fromJson(Map<String, dynamic> json) =>
      PlatformParagraphComment(
        platformInt(json['id']),
        platformStr(json['author']),
        platformStr(json['text']),
        platformStr(json['created_at']),
        avatar: platformStr(json['avatar']),
        isMine: platformBool(json['is_mine']),
      );

  final int id;
  final String author;
  final String avatar;
  final bool isMine;
  final String text;
  final String createdAt;
}

class PlatformParagraphCommentPage {
  const PlatformParagraphCommentPage(
    this.comments,
    this.nextBefore, {
    this.total,
  });

  factory PlatformParagraphCommentPage.fromJson(Map<String, dynamic> json) {
    final next = platformInt(json['next_before']);
    return PlatformParagraphCommentPage(
      platformMapList(
        json['list'],
      ).map(PlatformParagraphComment.fromJson).toList(growable: false),
      next > 0 ? next : null,
      total: json['total'] == null ? null : platformInt(json['total']),
    );
  }

  final List<PlatformParagraphComment> comments;
  final int? nextBefore;
  final int? total;
}
