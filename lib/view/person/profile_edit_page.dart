import 'dart:async';

import 'package:book/common/app_colors.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_profile.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/widgets/pressable.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

typedef ProfileAvatarPicker = Future<XFile?> Function();

/// Account owner edits the nickname and avatar displayed to other readers.
class ProfileEditPage extends StatefulWidget {
  const ProfileEditPage({super.key, this.api, this.pickAvatar});

  final PlatformApi? api;
  final ProfileAvatarPicker? pickAvatar;

  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends State<ProfileEditPage> {
  final _nickname = TextEditingController();
  late final PlatformAccount? _account = PlatformSession.account;
  late final int _revision = PlatformSession.revision;
  late final PlatformApi _api = widget.api ?? PlatformApi.instance;
  PlatformUserProfile? _profile;
  PlatformProfileAvatar? _avatar;
  String? _error;
  bool _loading = true;
  bool _saving = false;
  double? _progress;

  bool get _isCurrent {
    final account = _account;
    return account != null && PlatformSession.isCurrent(account, _revision);
  }

  @override
  void initState() {
    super.initState();
    PlatformSession.changes.addListener(_onSessionChanged);
    final account = _account;
    if (account == null) {
      _loading = false;
      _error = '请使用已注册账号登录后编辑个人资料';
    } else {
      unawaited(_load(account));
    }
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_onSessionChanged);
    _nickname.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    if (_isCurrent || !mounted) return;
    setState(() {
      _profile = null;
      _avatar = null;
      _loading = false;
      _saving = false;
      _progress = null;
      _error = '登录状态已变化，请返回后重新打开个人资料';
    });
  }

  Future<void> _load(PlatformAccount account) async {
    try {
      final profile = await _api.fetchProfile(account);
      if (!_isCurrent || !mounted) return;
      await PlatformSession.applyProfile(account, _revision, profile);
      if (!_isCurrent || !mounted) return;
      setState(() {
        _profile = profile;
        // An empty public nickname must stay empty. The private login name is
        // never used as a draft or sent as the public nickname.
        _nickname.text = profile.nickname;
        _loading = false;
      });
    } on PlatformApiException catch (error) {
      if (!_isCurrent || !mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } on Object {
      if (!_isCurrent || !mounted) return;
      setState(() {
        _loading = false;
        _error = '个人资料暂时无法加载，请重试';
      });
    }
  }

  Future<void> _pickAvatar() async {
    if (_loading || _saving || !_isCurrent) return;
    try {
      final file = await (widget.pickAvatar ?? _pickFromGallery)();
      if (file == null || !mounted || !_isCurrent) return;
      final avatar = await PlatformProfileAvatar.read(file);
      if (!mounted || !_isCurrent) return;
      setState(() {
        _avatar = avatar;
        _error = null;
      });
    } on FormatException catch (error) {
      if (!mounted || !_isCurrent) return;
      setState(() => _error = error.message);
    } on PlatformException catch (error) {
      if (!mounted || !_isCurrent) return;
      setState(() => _error = error.message ?? '无法选择头像，请稍后重试');
    } on Object {
      if (!mounted || !_isCurrent) return;
      setState(() => _error = '无法选择头像，请稍后重试');
    }
  }

  Future<XFile?> _pickFromGallery() =>
      ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 100);

  Future<void> _save() async {
    final account = _account;
    final current = _profile;
    if (_loading || _saving || account == null || current == null) return;
    final nickname = _nickname.text.trim();
    final nicknameChanged = nickname != current.nickname;
    final loginName = PlatformSession.user?.username ?? '';
    if (nicknameChanged) {
      final error = platformProfileNicknameError(
        nickname,
        loginName: loginName,
      );
      if (error != null) {
        setState(() => _error = error);
        return;
      }
    }
    final avatar = _avatar;
    if (!nicknameChanged && avatar == null) {
      setState(() => _error = '请修改昵称或选择头像');
      return;
    }

    setState(() {
      _saving = true;
      _progress = avatar == null ? null : 0;
      _error = null;
    });
    try {
      final updated = await _api.updateProfile(
        account,
        nickname: nicknameChanged ? nickname : null,
        avatar: avatar?.toFile(),
        onSendProgress: avatar == null
            ? null
            : (sent, total) {
                if (!mounted || !_isCurrent) return;
                setState(() {
                  _progress = total <= 0 ? null : (sent / total).clamp(0, 1);
                });
              },
      );
      if (!mounted || !_isCurrent) return;
      await PlatformSession.applyProfile(account, _revision, updated);
      if (!mounted || !_isCurrent) return;
      Navigator.of(context).pop(true);
    } on PlatformApiException catch (error) {
      if (!mounted || !_isCurrent) return;
      setState(() => _error = error.message);
    } on Object {
      if (!mounted || !_isCurrent) return;
      setState(() => _error = '保存失败，请检查网络后重试');
    } finally {
      if (mounted && _isCurrent) {
        setState(() {
          _saving = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: palette.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: palette.canvas,
        appBar: AppBar(
          backgroundColor: palette.sheet,
          title: const Text('个人资料'),
          leading: IconButton(
            tooltip: '返回',
            onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
            icon: const Icon(CupertinoIcons.chevron_back),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                children: _profile == null
                    ? [_loadError(palette)]
                    : [
                        _avatarCard(palette),
                        const SizedBox(height: 18),
                        _nicknameCard(palette),
                        if (_error case final error?) ...[
                          const SizedBox(height: 14),
                          Text(
                            error,
                            key: const ValueKey('profile-edit-error'),
                            style: TextStyle(
                              color: palette.sectionAccent,
                              fontSize: 13,
                            ),
                          ),
                        ],
                        if (_saving && _progress != null) ...[
                          const SizedBox(height: 14),
                          LinearProgressIndicator(value: _progress),
                        ],
                        const SizedBox(height: 26),
                        Pressable(
                          scale: 0.98,
                          haptic: false,
                          onTap: _saving || !_isCurrent ? null : _save,
                          child: Container(
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: palette.cta,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: _saving
                                ? const SizedBox(
                                    width: 19,
                                    height: 19,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    '保存修改',
                                    style: TextStyle(
                                      color: palette.onCta,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                      ],
              ),
      ),
    );
  }

  Widget _loadError(AppPalette palette) {
    final account = _account;
    return Column(
      children: [
        Icon(
          CupertinoIcons.person_crop_circle_badge_exclam,
          size: 42,
          color: palette.inkTertiary,
        ),
        const SizedBox(height: 12),
        Text(
          _error ?? '个人资料暂时无法加载',
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.inkSecondary, fontSize: 13),
        ),
        if (account != null && _isCurrent) ...[
          const SizedBox(height: 16),
          TextButton(
            onPressed: () {
              setState(() {
                _loading = true;
                _error = null;
              });
              unawaited(_load(account));
            },
            child: const Text('重新加载'),
          ),
        ],
      ],
    );
  }

  Widget _avatarCard(AppPalette palette) => Container(
    color: palette.sheet,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('公开头像', style: TextStyle(color: palette.ink, fontSize: 14)),
              const SizedBox(height: 5),
              Text(
                'JPEG、PNG 或 WebP，最大 5 MiB',
                style: TextStyle(color: palette.inkTertiary, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        GestureDetector(
          key: const ValueKey('profile-edit-avatar'),
          onTap: _saving ? null : _pickAvatar,
          child: Stack(
            children: [
              Container(
                width: 72,
                height: 72,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.fill,
                  border: Border.all(color: palette.hairline),
                ),
                child: _avatar != null
                    ? Image.memory(
                        _avatar!.bytes,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _emptyAvatar(palette),
                      )
                    : _profile!.avatar.isEmpty
                    ? _emptyAvatar(palette)
                    : Image.network(
                        _profile!.avatar,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _emptyAvatar(palette),
                      ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 23,
                  height: 23,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: palette.cta,
                    shape: BoxShape.circle,
                    border: Border.all(color: palette.sheet, width: 2),
                  ),
                  child: Icon(
                    CupertinoIcons.camera_fill,
                    size: 11,
                    color: palette.onCta,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _emptyAvatar(AppPalette palette) => Center(
    child: Icon(
      CupertinoIcons.person_fill,
      size: 30,
      color: palette.inkTertiary,
    ),
  );

  Widget _nicknameCard(AppPalette palette) => Container(
    color: palette.sheet,
    padding: const EdgeInsets.fromLTRB(16, 15, 16, 6),
    child: TextField(
      key: const ValueKey('profile-edit-nickname'),
      controller: _nickname,
      enabled: !_saving,
      maxLength: platformProfileNicknameLimit,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(
        labelText: '公开昵称',
        hintText: '请输入公开昵称',
        helperText: '1 至 $platformProfileNicknameLimit 个字符，其他读者可见',
        counterText: '',
        border: InputBorder.none,
        labelStyle: TextStyle(color: palette.inkSecondary),
        helperStyle: TextStyle(color: palette.inkTertiary, fontSize: 11),
      ),
      style: TextStyle(color: palette.ink, fontSize: 15),
    ),
  );
}
