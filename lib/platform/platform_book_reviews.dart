import 'dart:convert';
import 'dart:typed_data';

import 'package:book/platform/platform_config.dart';

const platformBookReviewLimit = 360;
const platformBookReplyLimit = 255;
const platformBookReviewCaptchaRequired = 460;

class PlatformBookReview {
  const PlatformBookReview({
    required this.id,
    required this.author,
    required this.text,
    this.authorCode = 0,
    this.avatar = '',
    this.createdAt = '',
    this.replyCount = 0,
    this.latestReply = '',
    this.isPublic = true,
    this.quote,
  });

  factory PlatformBookReview.fromJson(Object? value) {
    final json = _map(value);
    final quote = json['quote'];
    return PlatformBookReview(
      id: _number(json['id'], min: 1),
      author: _text(json['author']),
      authorCode: _number(json['author_code']),
      avatar: PlatformConfig.resolveMediaUrl(_text(json['avatar'])),
      text: _text(json['text']),
      createdAt: _text(json['created_at']),
      isPublic: _boolean(json['is_public']),
      replyCount: _number(json['reply_count'] ?? 0),
      latestReply: _text(json['latest_reply'] ?? ''),
      quote: quote == null ? null : PlatformBookReviewQuote.fromJson(quote),
    );
  }

  final int id;
  final String author;
  final int authorCode;
  final String avatar;
  final String text;
  final String createdAt;
  final int replyCount;
  final String latestReply;
  final bool isPublic;
  final PlatformBookReviewQuote? quote;
}

class PlatformBookReviewQuote {
  const PlatformBookReviewQuote({required this.author, required this.text});

  factory PlatformBookReviewQuote.fromJson(Object? value) {
    final json = _map(value);
    return PlatformBookReviewQuote(
      author: _text(json['author']),
      text: _text(json['text']),
    );
  }

  final String author;
  final String text;
}

/// A page's count distinguishes separate public and viewer-only rows.
class PlatformBookReviewPage {
  const PlatformBookReviewPage({
    required this.reviews,
    required this.page,
    required this.publicCount,
    required this.writeBlockReason,
    this.nextPage,
    this.captchaRequired = false,
  });

  factory PlatformBookReviewPage.fromJson(
    Object? value, {
    required int bookId,
    required int page,
  }) {
    final json = _map(value);
    if (json['book_id'] != bookId || json['page'] != page) {
      throw const FormatException('Review page scope mismatch');
    }
    return PlatformBookReviewPage._parse(json, page);
  }

  factory PlatformBookReviewPage._parse(Map<String, dynamic> json, int page) {
    final list = json['list'];
    final next = json['next_page'];
    final total = _number(json['total']);
    final count = _number(json['public_count']);
    if (list is! List || count > total || (next != null && next != page + 1)) {
      throw const FormatException('Invalid review page');
    }
    return PlatformBookReviewPage(
      reviews: List.unmodifiable(list.map(PlatformBookReview.fromJson)),
      page: page,
      publicCount: count,
      nextPage: next == null ? null : _number(next, min: 2),
      writeBlockReason: _text(json['write_block_reason']),
      captchaRequired: _boolean(json['captcha_required'] ?? false),
    );
  }

  final List<PlatformBookReview> reviews;
  final int page;
  final int publicCount;
  final int? nextPage;
  final String writeBlockReason;
  final bool captchaRequired;
}

class PlatformBookReviewDetail {
  const PlatformBookReviewDetail({required this.review, required this.page});

  factory PlatformBookReviewDetail.fromJson(
    Object? value, {
    required int reviewId,
    required int page,
  }) {
    final json = _map(value);
    final review = PlatformBookReview.fromJson(json['review']);
    if (review.id != reviewId || json['page'] != page) {
      throw const FormatException('Review thread scope mismatch');
    }
    return PlatformBookReviewDetail(
      review: review,
      page: PlatformBookReviewPage._parse(json, page),
    );
  }

  final PlatformBookReview review;
  final PlatformBookReviewPage page;
}

class PlatformBookReviewPublication {
  const PlatformBookReviewPublication({
    required this.id,
    required this.isPublic,
  });

  factory PlatformBookReviewPublication.fromJson(
    Object? value, {
    required String targetKey,
    required int targetId,
  }) {
    final json = _map(value);
    if (json[targetKey] != targetId) {
      throw const FormatException('Review publication scope mismatch');
    }
    return PlatformBookReviewPublication(
      id: _number(json['id'], min: 1),
      isPublic: _boolean(json['is_public']),
    );
  }

  final int id;
  final bool isPublic;
}

typedef PlatformBookReviewCaptchaAnswer = ({String id, String code});

class PlatformBookReviewCaptcha {
  const PlatformBookReviewCaptcha._({
    required this.id,
    required this.image,
    required this.expiresAt,
    required this.codeLength,
  });

  factory PlatformBookReviewCaptcha.fromJson(Object? value) {
    final json = _map(value);
    final id = _text(json['id']);
    final png = _text(json['image_png']);
    final expiresIn = _number(json['expires_in'], min: 1);
    final codeLength = _number(json['code_length'], min: 4);
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(id) ||
        png.length > 128 * 1024 ||
        expiresIn > 300 ||
        codeLength > 8) {
      throw const FormatException('Invalid review captcha');
    }
    final image = base64Decode(png);
    const signature = [137, 80, 78, 71, 13, 10, 26, 10];
    if (image.length < 24 ||
        List.generate(
          signature.length,
          (i) => i,
        ).any((i) => image[i] != signature[i])) {
      throw const FormatException('Invalid captcha PNG');
    }
    final bytes = ByteData.sublistView(image);
    final width = bytes.getUint32(16);
    final height = bytes.getUint32(20);
    if (width < 1 || width > 512 || height < 1 || height > 256) {
      throw const FormatException('Invalid captcha PNG size');
    }
    return PlatformBookReviewCaptcha._(
      id: id,
      image: image,
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
      codeLength: codeLength,
    );
  }

  final String id;
  final Uint8List image;
  final DateTime expiresAt;
  final int codeLength;
}

Map<String, dynamic> _map(Object? value) {
  if (value is Map<String, dynamic>) return value;
  throw const FormatException('Expected review object');
}

int _number(Object? value, {int min = 0}) {
  if (value is int && value >= min) return value;
  throw const FormatException('Expected review integer');
}

String _text(Object? value) {
  if (value is String) return value;
  throw const FormatException('Expected review string');
}

bool _boolean(Object? value) {
  if (value is bool) return value;
  throw const FormatException('Expected review boolean');
}
