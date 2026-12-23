Map<String, Object?> bookReviewRow({
  int id = 91,
  String author = '甲书友',
  int authorCode = 701,
  String avatar = '',
  String text = '故事节奏很好，期待后续。',
  bool isPublic = true,
  int replyCount = 0,
  String latestReply = '',
  Map<String, String>? quote,
}) => {
  'id': id,
  'author': author,
  'author_code': authorCode,
  'avatar': avatar,
  'text': text,
  'created_at': '2026-12-20 12:00:00',
  'is_public': isPublic,
  'reply_count': replyCount,
  'latest_reply': latestReply,
  'quote': quote,
};

Map<String, Object?> bookReviewPage({
  int bookId = 72,
  int page = 1,
  int? nextPage,
  int? total,
  int? publicCount,
  List<Map<String, Object?>> list = const [],
  Map<String, Object?>? review,
  String writeBlock = '',
  bool captchaRequired = false,
}) => {
  'book_id': bookId,
  'page': page,
  'next_page': nextPage,
  'total': total ?? list.length,
  'public_count': publicCount ?? list.length,
  'list': list,
  'write_block_reason': writeBlock,
  'captcha_required': captchaRequired,
  'review': ?review,
};

const bookReviewCaptchaId = '0123456789abcdef0123456789abcdef';

Map<String, Object?> bookReviewCaptcha({String id = bookReviewCaptchaId}) => {
  'id': id,
  'image_png':
      'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAACXBIWXMAAA7EAAAOxAGVKw4bAAAAC0lEQVQImWNgQAYAAA4AAbGa6gYAAAAASUVORK5CYII=',
  'expires_in': 300,
  'code_length': 5,
};
