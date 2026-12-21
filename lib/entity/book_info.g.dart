// GENERATED CODE - DO NOT MODIFY BY HAND
// Hand-maintained camelCase fields (no legacy key compat).

part of 'book_info.dart';

BookInfo _$BookInfoFromJson(Map<String, dynamic> json) {
  return BookInfo(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    author: json['author'] as String? ?? '',
    coverUrl: json['coverUrl'] as String? ?? '',
    category: json['category'] as String? ?? '',
    description: json['description'] as String? ?? '',
    status: json['status'] as String? ?? '',
    latestChapter: json['latestChapter'] as String? ?? '',
    updatedAt: json['updatedAt'] as String? ?? '',
    rating: (json['rating'] as num?)?.toDouble() ?? 0,
    ratingCount: json['ratingCount'] as int? ?? 0,
    relatedBooks:
        (json['relatedBooks'] as List<dynamic>?)
            ?.map((e) => Book.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <Book>[],
    words: json['words'] as int? ?? 0,
    subscribeCount: json['subscribeCount'] as int? ?? 0,
    collectionCount: json['collectionCount'] as int? ?? 0,
    recommendationCount: json['recommendationCount'] as int? ?? 0,
    chapterCount: json['chapterCount'] as int? ?? 0,
    paidBook: json['paidBook'] as bool? ?? false,
    signed: json['signed'] as bool? ?? false,
    tags: (json['tags'] as List<dynamic>?)?.cast<String>() ?? <String>[],
    characters: BookCharacter.listFromJson(json['characters']),
    support: PlatformBookSupport.tryParse(json['support']),
    authorTitle: json['authorTitle'] as String? ?? '',
    authorBio: json['authorBio'] as String? ?? '',
    authorBookCount: json['authorBookCount'] as int? ?? 0,
    editorName: json['editorName'] as String? ?? '',
    teamName: json['teamName'] as String? ?? '',
    sourceUrl: json['sourceUrl'] as String? ?? '',
    bookUrl: json['bookUrl'] as String? ?? '',
    originName: json['originName'] as String? ?? '',
    tocUrl: json['tocUrl'] as String? ?? '',
  );
}

Map<String, dynamic> _$BookInfoToJson(BookInfo instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'author': instance.author,
  'coverUrl': instance.coverUrl,
  'category': instance.category,
  'description': instance.description,
  'status': instance.status,
  'latestChapter': instance.latestChapter,
  'updatedAt': instance.updatedAt,
  'rating': instance.rating,
  'ratingCount': instance.ratingCount,
  'relatedBooks': instance.relatedBooks,
  'words': instance.words,
  'subscribeCount': instance.subscribeCount,
  'collectionCount': instance.collectionCount,
  'recommendationCount': instance.recommendationCount,
  'chapterCount': instance.chapterCount,
  'paidBook': instance.paidBook,
  'signed': instance.signed,
  'tags': instance.tags,
  'characters': BookCharacter.listToJson(instance.characters),
  'support': instance.support?.toJson(),
  'authorTitle': instance.authorTitle,
  'authorBio': instance.authorBio,
  'authorBookCount': instance.authorBookCount,
  'editorName': instance.editorName,
  'teamName': instance.teamName,
  'sourceUrl': instance.sourceUrl,
  'bookUrl': instance.bookUrl,
  'originName': instance.originName,
  'tocUrl': instance.tocUrl,
};
