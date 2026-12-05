import 'package:book/common/local_store.dart';
import 'package:flutter/material.dart';
import 'package:book/common/common.dart';

/// Local static notices (no network).
class InfoPage extends StatefulWidget {
  const InfoPage({super.key});

  @override
  State<StatefulWidget> createState() {
    return InfoState();
  }
}

class InfoState extends State<InfoPage> {
  @override
  Widget build(BuildContext context) {
    final version = SpUtil.getString(PrefsKeys.version);
    return Scaffold(
      appBar: AppBar(
        title: Text("公告"),
        centerTitle: true,
        elevation: 0,
      ),
      body: Padding(
        padding: EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Center(
              child: Text(
                '山海书盟',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
            SizedBox(height: 12),
            Text(
              '本应用已接入山海书盟阅读平台：\n'
              '1. 书城、搜索、分类与榜单内容均来自平台\n'
              '2. 使用平台账号登录，书架与阅读数据保存在本机\n'
              '3. 阅读进度与章节缓存保存在本机\n\n'
              '请支持正版阅读，尊重作者版权。',
              textAlign: TextAlign.start,
              style: TextStyle(height: 1.5),
            ),
            Spacer(),
            Row(
              children: <Widget>[
                Expanded(child: Container()),
                Text(
                  version.isEmpty
                      ? DateUtil.getNowDateStr()
                      : 'v$version · ${DateUtil.getNowDateStr()}',
                  textAlign: TextAlign.start,
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                )
              ],
            )
          ],
        ),
      ),
    );
  }
}
