/// 作者在作品信息中填写的角色资料。
class BookCharacter {
  const BookCharacter({
    required this.name,
    this.avatar = '',
    this.role = '',
    this.description = '',
  });

  factory BookCharacter.fromJson(Map<String, dynamic> json) => BookCharacter(
    name: _text(json['name']),
    avatar: _text(json['avatar']),
    role: _text(json['role']),
    description: _text(json['description']),
  );

  final String name;
  final String avatar;
  final String role;
  final String description;

  static String _text(Object? value) => value is String ? value.trim() : '';

  static List<BookCharacter> listFromJson(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map<String, dynamic>>()
        .map(BookCharacter.fromJson)
        .where((character) => character.name.isNotEmpty)
        .toList(growable: false);
  }

  static List<Map<String, dynamic>> listToJson(
    List<BookCharacter> characters,
  ) => characters.map((character) => character.toJson()).toList();

  Map<String, dynamic> toJson() => {
    'name': name,
    'avatar': avatar,
    'role': role,
    'description': description,
  };
}
