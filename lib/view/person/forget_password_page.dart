import 'package:book/platform/platform_config.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// 平台暂未提供 App 端找回密码接口，引导用户到官网处理。
class ForgetPass extends StatelessWidget {
  const ForgetPass({super.key});

  Future<void> _openSite(BuildContext context) async {
    final ok = await launchUrl(
      Uri.parse('https://shbook.top'),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无法打开浏览器，请手动访问 shbook.top')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("找回密码"),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 24),
        child: Column(
          children: <Widget>[
            Icon(Icons.lock_reset, size: 64, color: Colors.grey),
            const SizedBox(height: 20),
            const Text(
              '请前往${PlatformConfig.sourceName}官网登录页找回密码',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 8),
            const Text(
              'App 端暂未开放密码重置；如官网无法找回，请联系平台客服处理。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 28),
            ElevatedButton(
              onPressed: () => _openSite(context),
              child: const Text('打开官网'),
            ),
          ],
        ),
      ),
    );
  }
}
