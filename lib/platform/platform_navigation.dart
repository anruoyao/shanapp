import 'package:book/entity/book_info.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/view/book/book_detail.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';

/// 进入平台书籍详情（首页 / 书单页共用）。
///
/// 页面立即推入并展示骨架屏，详情数据由页面自身拉取。
Future<void> openPlatformBookDetail(
  BuildContext context,
  int bookId, {
  PlatformApi? api,
}) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlatformBookDetailPage(bookId: bookId, api: api),
    ),
  );
}

/// 平台书籍详情（供需要 BookInfo 的调用方复用）。
Future<BookInfo> fetchPlatformBookInfo(int bookId) async {
  final detail = await PlatformApi.instance.book(bookId);
  return detail.toBookInfo();
}

/// 兼容已经持有 SearchItem 的列表页。
Future<void> openSearchItemDetail(BuildContext context, String bookUrl) async {
  final bookId = int.tryParse(bookUrl.trim());
  if (bookId == null) {
    BotToast.showText(text: '该书籍缺少平台 ID，请重新搜索');
    return;
  }
  await openPlatformBookDetail(context, bookId);
}
