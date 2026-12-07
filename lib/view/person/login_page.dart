import 'package:book/common/app_colors.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/route/routes.dart';
import 'package:book/store/providers.dart';
import 'package:book/widgets/pressable.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class Login extends ConsumerStatefulWidget {
  const Login({super.key, this.returnToCaller = false});

  final bool returnToCaller;

  @override
  ConsumerState<Login> createState() => _LoginState();
}

class _LoginState extends ConsumerState<Login> {
  String username = '';
  String pwd = "";
  bool busy = false;

  Future<void> login(BuildContext context) async {
    FocusScope.of(context).unfocus();
    if (busy) return;
    final account = username.trim();
    if (account.isEmpty || pwd.isEmpty) {
      BotToast.showText(text: '请输入账号和密码');
      return;
    }
    setState(() => busy = true);
    try {
      final result = await PlatformApi.instance.login(
        account: account,
        password: pwd,
      );
      if (!mounted) return;
      final user = result.user;
      if (!result.success || user == null) {
        BotToast.showText(text: '登录失败，请稍后重试');
        return;
      }
      final shelf = ref.read(shelfModelProvider);
      await PlatformSession.save(token: result.token, user: user);
      BotToast.showText(text: '登录成功');
      await shelf.refreshShelf();
      if (!context.mounted) return;
      if (widget.returnToCaller) {
        Navigator.of(context).pop(true);
      } else {
        Navigator.of(context).popUntil(ModalRoute.withName('/'));
      }
    } on PlatformApiException catch (e) {
      BotToast.showText(text: e.message);
    } catch (e) {
      BotToast.showText(text: '登录失败：$e');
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
        title: const Text("登录"),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Image.asset(
                'images/logo_shsm.png',
                width: 300,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 10),
              Text(
                '网文自留地，作家避风港',
                style: TextStyle(fontSize: 11, color: p.inkTertiary),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Container(
            color: p.sheet,
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _field(
                  p,
                  hint: '账号 / 邮箱 / 手机号',
                  icon: Icons.person_outline,
                  onChanged: (value) => username = value,
                ),
                const SizedBox(height: 10),
                _field(
                  p,
                  hint: '密码',
                  icon: Icons.lock_outline,
                  obscure: true,
                  onChanged: (value) => pwd = value,
                ),
                const SizedBox(height: 18),
                Pressable(
                  scale: 0.98,
                  haptic: false,
                  onTap: () => login(context),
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
                            '登 录',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '登录后可使用书架同步与阅读权益',
                  style: TextStyle(fontSize: 11, color: p.inkTertiary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: () {
                  Routes.navigateTo(context, Routes.modifyPassword);
                },
                child: const Text('忘记密码'),
              ),
              TextButton(
                onPressed: () {
                  Routes.navigateTo(context, Routes.register);
                },
                child: const Text('注册新账号'),
              ),
            ],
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
