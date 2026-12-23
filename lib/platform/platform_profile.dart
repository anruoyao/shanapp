import 'dart:typed_data';

import 'package:book/platform/platform_config.dart';
import 'package:image_picker/image_picker.dart' show XFile;

const platformProfileNicknameLimit = 25;
const platformProfileAvatarMaxBytes = 5 * 1024 * 1024;

/// The authenticated account's public fields; never contains login or wallet data.
class PlatformUserProfile {
  const PlatformUserProfile({
    required this.ucode,
    required this.nickname,
    required this.avatar,
  });

  factory PlatformUserProfile.fromJson(Object? data, {required int userCode}) {
    if (data is! Map || data['ucode'] != userCode || userCode <= 0) {
      throw const FormatException('个人资料与当前账号不一致');
    }
    final nickname = data['nickname'];
    final avatar = data['avatar'];
    if (data['ucode'] is! int || nickname is! String || avatar is! String) {
      throw const FormatException('个人资料返回格式异常');
    }
    final url = PlatformConfig.resolveMediaUrl(avatar);
    return PlatformUserProfile(
      ucode: userCode,
      nickname: nickname.trim(),
      avatar: (Uri.tryParse(url)?.userInfo.isNotEmpty ?? false) ? '' : url,
    );
  }

  final int ucode;
  final String nickname;
  final String avatar;
}

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final _phoneNumber = RegExp(r'^\+?[0-9]{7,15}$');
final _phoneSeparators = RegExp(r'[\s()-]');
final _control = RegExp(r'[\x00-\x1f\x7f]');

String? platformProfileNicknameError(String value, {String loginName = ''}) {
  final nickname = value.trim();
  if (nickname.isEmpty ||
      nickname.runes.length > platformProfileNicknameLimit) {
    return '请输入 1 至 $platformProfileNicknameLimit 个字符';
  }
  if (nickname.runes.any((rune) => rune > 0xffff)) {
    return '昵称暂不支持 Emoji 等扩展字符，请使用常见字符';
  }
  if (_control.hasMatch(nickname)) return '昵称不能包含控制字符';
  if (_email.hasMatch(nickname) ||
      _phoneNumber.hasMatch(nickname.replaceAll(_phoneSeparators, '')) ||
      nickname.toLowerCase() == loginName.trim().toLowerCase()) {
    return '不能使用邮箱、手机号或登录账号作为公开昵称';
  }
  return null;
}

/// A bounded snapshot of a picked file. Type is derived from its bytes,
/// not from a picker-supplied extension, MIME type or original filename.
class PlatformProfileAvatar {
  const PlatformProfileAvatar._(this.bytes, this.extension, this.mimeType);

  final Uint8List bytes;
  final String extension;
  final String mimeType;

  XFile toFile() => XFile.fromData(bytes, name: 'avatar.$extension');

  static Future<PlatformProfileAvatar> read(XFile file) async {
    final buffer = BytesBuilder(copy: false);
    const sizeError = FormatException('头像不能为空，且大小不能超过 5 MiB');
    try {
      final length = await file.length();
      if (length <= 0 || length > platformProfileAvatarMaxBytes) {
        throw sizeError;
      }
      await for (final chunk in file.openRead()) {
        if (buffer.length + chunk.length > platformProfileAvatarMaxBytes) {
          throw sizeError;
        }
        buffer.add(chunk);
      }
    } on FormatException {
      rethrow;
    } on Exception {
      throw const FormatException('无法读取头像，请重新选择');
    }
    final bytes = buffer.takeBytes().asUnmodifiableView();
    if (bytes.isEmpty) throw sizeError;

    bool matches(int start, List<int> signature) {
      if (bytes.length < start + signature.length) return false;
      for (var i = 0; i < signature.length; i++) {
        if (bytes[start + i] != signature[i]) return false;
      }
      return true;
    }

    if (matches(0, const [0xff, 0xd8, 0xff])) {
      return PlatformProfileAvatar._(bytes, 'jpg', 'image/jpeg');
    }
    if (matches(0, const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
      return PlatformProfileAvatar._(bytes, 'png', 'image/png');
    }
    if (matches(0, const [0x52, 0x49, 0x46, 0x46]) &&
        matches(8, const [0x57, 0x45, 0x42, 0x50])) {
      return PlatformProfileAvatar._(bytes, 'webp', 'image/webp');
    }
    throw const FormatException('请选择 JPEG、PNG 或 WebP 图片');
  }
}
