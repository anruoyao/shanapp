import 'package:book/platform/platform_config.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class AuthorCenterPage extends StatelessWidget {
  const AuthorCenterPage({super.key});

  Future<void> _open(BuildContext context, String route) async {
    final uri = Uri.parse(
      PlatformConfig.apiBase,
    ).resolve('/index.php').replace(queryParameters: {'p': '/member/$route'});
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } on Exception {
      // Show the same message when the system cannot handle the link.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('无法打开浏览器，请稍后重试')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('作者中心')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('在浏览器登录山海书盟作者账号后查看。'),
          ),
          ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('作品管理与数据'),
            subtitle: const Text('查看作品票券、打赏数据和单本稿费明细'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => _open(context, 'yc'),
          ),
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: const Text('稿费收入'),
            subtitle: const Text('查看每月打赏分成和结算状态'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => _open(context, 'gf'),
          ),
        ],
      ),
    ),
  );
}
