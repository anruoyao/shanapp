import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/login_page.dart';
import 'package:book/view/person/recharge_page.dart';
import 'package:flutter/material.dart';

/// Runs one explicitly confirmed subscription at a time for the current page.
class SubscriptionFlow {
  bool _busy = false;

  Future<void> subscribeBook(
    BuildContext context,
    PlatformApi api,
    int bookId, {
    Future<void> Function()? retry,
  }) => _run(context, () async {
    var account = PlatformSession.account;
    account ??= await _login(context);
    if (!context.mounted || account == null) return;
    final detail = await _loadBook(api, bookId);
    if (!context.mounted || PlatformSession.account != account) return;
    final refreshed = await _confirmBook(context, api, account, detail);
    if (refreshed && context.mounted) await retry?.call();
  });

  Future<PlatformBookDetail> _loadBook(PlatformApi api, int bookId) async {
    final detail = await api.book(bookId);
    if (detail.book.id != bookId) {
      throw PlatformApiException(-1, '作品信息返回异常，请稍后重试');
    }
    return detail;
  }

  Future<bool> _confirmBook(
    BuildContext context,
    PlatformApi api,
    PlatformAccount account,
    PlatformBookDetail detail,
  ) async {
    if (!detail.paidBook) {
      _message(context, '本书免费阅读');
      return true;
    }
    if (!detail.boughtFull && detail.fullPrice == 0) {
      _message(context, '当前已发布章节无需再订阅');
      return true;
    }
    final price = detail.boughtFull
        ? '新增付费章节按每章 ${detail.chapterPrice} 金币计费，费用由服务器按尚未订阅的章节计算。'
        : '预计消耗 ${detail.fullPrice} 金币。';
    return _confirmAndSubscribe(
      context,
      api,
      account,
      bookId: detail.book.id,
      title: detail.boughtFull ? '补订本书' : '订阅本书',
      description: '$price\n订阅范围为当前已发布章节。',
    );
  }

  Future<void> unlockChapter(
    BuildContext context,
    PlatformApi api,
    PlatformChapterContent chapter,
    Future<void> Function() retry,
  ) => _run(context, () async {
    final canSubscribe = chapter.reason == 'pay' && chapter.price > 0;
    if (!canSubscribe && chapter.reason != 'login') return;
    var account = PlatformSession.account;
    if (account == null || chapter.reason == 'login') {
      account = await _login(context);
      if (context.mounted && account != null) await retry();
      return;
    }
    // The single-chapter endpoint treats any full-book purchase as ownership,
    // even when its coverage ends before the chapter we're trying to open.
    final detail = await _loadBook(api, chapter.bookId);
    if (!context.mounted || PlatformSession.account != account) return;
    if (detail.boughtFull || !detail.paidBook) {
      final refreshed = await _confirmBook(context, api, account, detail);
      if (refreshed && context.mounted) await retry();
      return;
    }
    final refreshed = await _confirmAndSubscribe(
      context,
      api,
      account,
      bookId: chapter.bookId,
      chapterId: chapter.chapterId,
      title: '订阅本章',
      description: '使用 ${chapter.price} 金币订阅「${chapter.chapterTitle}」。',
    );
    if (refreshed && context.mounted) await retry();
  });

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    if (_busy) return;
    _busy = true;
    try {
      await action();
    } on PlatformApiException catch (error) {
      if (context.mounted) _message(context, error.message);
    } on Object {
      if (context.mounted) _message(context, '暂时无法完成订阅，请稍后重试');
    } finally {
      _busy = false;
    }
  }

  Future<PlatformAccount?> _login(BuildContext context) async {
    final loggedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const Login(returnToCaller: true),
      ),
    );
    if (!context.mounted || loggedIn != true) return null;
    return PlatformSession.account;
  }

  Future<bool> _confirmAndSubscribe(
    BuildContext context,
    PlatformApi api,
    PlatformAccount account, {
    required int bookId,
    int chapterId = 0,
    required String title,
    required String description,
  }) async {
    final confirmed = await _confirm(context, title, description, '确认订阅');
    if (!confirmed || !context.mounted || PlatformSession.account != account) {
      return false;
    }
    try {
      final result = await api.subscribe(
        account,
        bookId: bookId,
        chapterId: chapterId,
      );
      await PlatformSession.updateWallet(
        account,
        coins: result.balance,
        score: result.scoreBalance ?? PlatformSession.user?.score ?? 0,
      );
      if (!context.mounted || PlatformSession.account != account) return false;
      _message(
        context,
        result.free
            ? '当前内容可免费阅读'
            : result.already
            ? '当前内容已订阅'
            : '订阅成功，余额 ${result.balance} 金币',
      );
      return true;
    } on PlatformApiException catch (error) {
      if (!context.mounted || PlatformSession.account != account) return false;
      final data = platformMap(error.data);
      final balance = data['balance'];
      final requiredCoins = data['need_jinbi'];
      if (error.code == 402 &&
          balance is int &&
          requiredCoins is int &&
          balance < requiredCoins) {
        final recharge = await _confirm(
          context,
          '金币不足',
          '本次订阅需要 $requiredCoins 金币，当前余额 $balance 金币。',
          '去充值',
        );
        if (recharge && context.mounted && PlatformSession.account == account) {
          await Navigator.of(
            context,
          ).push<void>(MaterialPageRoute(builder: (_) => const RechargePage()));
        }
      } else if (error.unauthorized) {
        final login = await _confirm(context, '请重新登录', error.message, '去登录');
        if (login && context.mounted && PlatformSession.account == account) {
          await _login(context);
        }
      } else {
        _message(context, error.message);
      }
      return false;
    }
  }

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String description,
    String action,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(description),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  void _message(BuildContext context, String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}
