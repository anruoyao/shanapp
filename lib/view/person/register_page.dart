import 'package:book/common/app_colors.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/route/routes.dart';
import 'package:book/store/providers.dart';
import 'package:book/widgets/pressable.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class Register extends ConsumerStatefulWidget {
  const Register({super.key});

  @override
  ConsumerState<Register> createState() {
    return _RegisterState();
  }
}

class _RegisterState extends ConsumerState<Register> {
  String name = '';
  String nickname = '';
  String pwd = '';
  String repassword = '';
  bool busy = false;

  Future<void> _submit() async {
    FocusScope.of(context).requestFocus(FocusNode());
    if (busy) return;
    final account = name.trim();
    final nick = nickname.trim().isEmpty ? account : nickname.trim();
    if (account.isEmpty || pwd.isEmpty) {
      BotToast.showText(text: '账号和密码不能为空');
      return;
    }
    if (pwd != repassword) {
      BotToast.showText(text: '两次密码不一致');
      return;
    }
    setState(() => busy = true);
    try {
      final result = await PlatformApi.instance.register(
        account: account,
        nickname: nick,
        password: pwd,
        confirmPassword: repassword,
      );
      if (!mounted) return;
      final user = result.user;
      if (result.success && user != null) {
        final shelf = ref.read(shelfModelProvider);
        await PlatformSession.save(token: result.token, user: user);
        BotToast.showText(text: '注册成功');
        await shelf.refreshShelf();
        if (!mounted) return;
        Navigator.of(context).popUntil(ModalRoute.withName('/'));
        return;
      }
      BotToast.showText(text: '注册成功，请等待管理员审核后登录');
      if (!mounted) return;
      Routes.navigateTo(context, Routes.login, replace: true);
    } on PlatformApiException catch (e) {
      BotToast.showText(text: e.message);
    } catch (e) {
      BotToast.showText(text: '注册失败：$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.sheet,
        title: const Text("注册"),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        children: [
          Text(
            '注册山海书盟账号',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '网文自留地，作家避风港',
            style: TextStyle(fontSize: 11, color: p.inkTertiary),
          ),
          const SizedBox(height: 20),
          Container(
            color: p.sheet,
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _field(
                  p,
                  hint: '账号 / 邮箱 / 手机号',
                  icon: Icons.person_outline,
                  onChanged: (value) => name = value,
                ),
                const SizedBox(height: 10),
                _field(
                  p,
                  hint: '昵称',
                  icon: Icons.badge_outlined,
                  onChanged: (value) => nickname = value,
                ),
                const SizedBox(height: 10),
                _field(
                  p,
                  hint: '密码',
                  icon: Icons.lock_outline,
                  obscure: true,
                  onChanged: (value) => pwd = value,
                ),
                const SizedBox(height: 10),
                _field(
                  p,
                  hint: '重复密码',
                  icon: Icons.lock_reset_outlined,
                  obscure: true,
                  onChanged: (value) => repassword = value,
                ),
                const SizedBox(height: 18),
                Pressable(
                  scale: 0.98,
                  haptic: false,
                  onTap: busy ? null : _submit,
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.cta,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            '注册',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: TextButton(
              onPressed: () {
                Routes.navigateTo(context, Routes.login, replace: true);
              },
              child: const Text('已有账号？去登录'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
    AppPalette p, {
    required String hint,
    required IconData icon,
    bool obscure = false,
    required ValueChanged<String> onChanged,
  }) {
    return TextFormField(
      autofocus: false,
      obscureText: obscure,
      onChanged: onChanged,
      style: TextStyle(fontSize: 14, color: p.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 13, color: p.inkTertiary),
        prefixIcon: Icon(icon, size: 18, color: p.inkTertiary),
        prefixIconConstraints: const BoxConstraints(minWidth: 42),
        filled: true,
        fillColor: p.fill,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: p.accent.withValues(alpha: 0.5)),
        ),
      ),
    );
  }
}
