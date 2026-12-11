import 'package:book/platform/platform_book_support.dart';
import 'package:json_annotation/json_annotation.dart';

import 'book.dart';
import 'book_character.dart';

part 'book_info.g.dart';

/// Detail-page / search-hit book metadata.
@JsonSerializable()
class BookInfo {
  String id;
  String name;
  String author;
  String coverUrl;
  String category;
  String description;
  String status;
  String latestChapter;
  String updatedAt;
  double rating;
  int ratingCount;
  List<Book> relatedBooks;
  int words;
  int subscribeCount;
  int collectionCount;
  int recommendationCount;
  int chapterCount;
  bool paidBook;
  bool signed;
  List<String> tags;
  @JsonKey(
    fromJson: BookCharacter.listFromJson,
    toJson: BookCharacter.listToJson,
  )
  final List<BookCharacter> characters;
  @JsonKey(fromJson: PlatformBookSupport.tryParse)
  final PlatformBookSupport? support;
  String authorTitle;
  String authorBio;
  int authorBookCount;
  String editorName;
  String teamName;

  @JsonKey(defaultValue: '')
  String sourceUrl;
  @JsonKey(defaultValue: '')
  String bookUrl;
  @JsonKey(defaultValue: '')
  String originName;
  @JsonKey(defaultValue: '')
  String tocUrl;

  factory BookInfo.fromJson(Map<String, dynamic> json) =>
      _$BookInfoFromJson(json);

  Map<String, dynamic> toJson() => _$BookInfoToJson(this);

  BookInfo({
    this.id = '',
    this.name = '',
    this.author = '',
    this.coverUrl = '',
    this.category = '',
    this.description = '',
    this.status = '',
    this.latestChapter = '',
    this.updatedAt = '',
    this.rating = 0,
    this.ratingCount = 0,
    this.relatedBooks = const [],
    this.words = 0,
    this.subscribeCount = 0,
    this.collectionCount = 0,
    this.recommendationCount = 0,
    this.chapterCount = 0,
    this.paidBook = false,
    this.signed = false,
    this.tags = const [],
    this.characters = const [],
    this.support,
    this.authorTitle = '',
    this.authorBio = '',
    this.authorBookCount = 0,
    this.editorName = '',
    this.teamName = '',
    this.sourceUrl = '',
    this.bookUrl = '',
    this.originName = '',
    this.tocUrl = '',
  });

  BookInfo.id(this.id, this.name, this.coverUrl)
    : author = '',
      category = '',
      description = '',
      status = '',
      latestChapter = '',
      updatedAt = '',
      rating = 0,
      ratingCount = 0,
      relatedBooks = const [],
      words = 0,
      subscribeCount = 0,
      collectionCount = 0,
      recommendationCount = 0,
      chapterCount = 0,
      paidBook = false,
      signed = false,
      tags = const [],
      characters = const [],
      support = null,
      authorTitle = '',
      authorBio = '',
      authorBookCount = 0,
      editorName = '',
      teamName = '',
      sourceUrl = '',
      bookUrl = '',
      originName = '',
      tocUrl = '';

  Book toBook() {
    return Book(
      id: id,
      name: name,
      author: author,
      coverUrl: coverUrl,
      category: category,
      status: status,
      description: description,
      latestChapter: latestChapter,
      updatedAt: updatedAt,
      sourceUrl: sourceUrl,
      bookUrl: bookUrl,
      originName: originName,
      tocUrl: tocUrl,
    );
  }
}
