import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_payment.dart';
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
    if (!context.mounted) return;
    if (PlatformSession.account != account) {
      _message(context, '登录状态已变化，订阅操作已取消');
      return;
    }
    final refreshed = await _confirmBook(context, api, account, detail);
    if (refreshed && context.mounted) await retry?.call();
  });

  /// Lets the reader choose an inclusive, one-based range from the catalog.
  /// Chapter purchases use the existing single-chapter subscription endpoint.
  Future<void> subscribeChapterRange(
    BuildContext context,
    PlatformApi api,
    int bookId, {
    List<PlatformChapter>? catalog,
    int initialChapterId = 0,
    Future<void> Function()? retry,
  }) => _run(context, () async {
    var account = PlatformSession.account;
    account ??= await _login(context);
    if (!context.mounted || account == null) return;
    final detail = await _loadBook(api, bookId);
    if (!context.mounted) return;
    if (PlatformSession.account != account) {
      _message(context, '登录状态已变化，订阅操作已取消');
      return;
    }
    if (!detail.paidBook) {
      _message(context, '本书免费阅读');
      return;
    }
    final chapters = catalog ?? await api.allChapters(bookId);
    if (!context.mounted) return;
    if (PlatformSession.account != account) {
      _message(context, '登录状态已变化，订阅操作已取消');
      return;
    }
    if (chapters.isEmpty) {
      _message(context, '暂无可订阅章节');
      return;
    }
    final chapterIndex = chapters.indexWhere(
      (chapter) => chapter.id == initialChapterId,
    );
    final initialStart = chapterIndex < 0 ? 1 : chapterIndex + 1;
    final initialEnd = (initialStart + 9)
        .clamp(initialStart, chapters.length)
        .toInt();
    final range = await _chooseRange(
      context,
      chapters,
      initialStart: initialStart,
      initialEnd: initialEnd,
      chapterPrice: detail.chapterPrice,
    );
    if (!context.mounted || range == null) return;
    if (PlatformSession.account != account) {
      _message(context, '登录状态已变化，订阅操作已取消');
      return;
    }
    final selected = chapters.getRange(range.$1 - 1, range.$2);
    final selectedCount = range.$2 - range.$1 + 1;
    final pendingCount = selected.where(_isPayLockedAndUnbought).length;
    if (pendingCount == 0) {
      _message(context, '所选范围内没有需要订阅的付费章节');
      return;
    }

    final estimatedCoins = detail.chapterPrice * pendingCount;
    final estimate = detail.chapterPrice > 0
        ? '预计消耗 $estimatedCoins 金币（按每章 ${detail.chapterPrice} 金币估算，最终以服务器结算为准）。'
        : '费用由服务器按尚未订阅的章节计算。';
    final confirmed = await _confirm(
      context,
      detail.boughtFull ? '补订所选章节' : '订阅所选章节',
      '第${range.$1}至${range.$2}章，共 $selectedCount 章；其中 $pendingCount 章尚未订阅。\n$estimate',
      '确认订阅',
    );
    if (!context.mounted || !confirmed) {
      return;
    }
    if (PlatformSession.account != account) {
      _message(context, '登录状态已变化，订阅操作已取消');
      return;
    }

    var completed = 0;
    var stopped = false;
    var accountChanged = false;
    for (final chapter in selected) {
      if (!_isPayLockedAndUnbought(chapter)) continue;
      if (!context.mounted || PlatformSession.account != account) {
        accountChanged = true;
        break;
      }
      PlatformSubscriptionResult? result;
      try {
        result = await _requestSubscription(
          context,
          api,
          account,
          bookId: bookId,
          chapterId: chapter.id,
          showFailureMessage: completed == 0,
        );
      } on Object {
        if (context.mounted && completed == 0) {
          _message(context, '订阅失败，批量操作已停止');
        }
      }
      if (result == null) {
        stopped = true;
        accountChanged = !context.mounted || PlatformSession.account != account;
        break;
      }
      completed++;
    }
    if (!context.mounted) return;
    if (accountChanged || PlatformSession.account != account) {
      _message(context, '登录状态已变化，批量订阅已停止');
      return;
    }
    if (completed > 0) {
      _message(
        context,
        stopped
            ? '已处理 $completed 章，部分章节未完成，余额 ${PlatformSession.user?.jinbi ?? 0} 金币'
            : '成功订阅 $completed 章，余额 ${PlatformSession.user?.jinbi ?? 0} 金币',
      );
      await retry?.call();
    }
  });

  Future<PlatformBookDetail> _loadBook(PlatformApi api, int bookId) async {
    final detail = await api.book(bookId);
    if (detail.book.id != bookId) {
      throw PlatformApiException(-1, '作品信息返回异常，请稍后重试');
    }
    return detail;
  }

  bool _isPayLockedAndUnbought(PlatformChapter chapter) =>
      chapter.id > 0 &&
      !chapter.isFree &&
      !chapter.bought &&
      (chapter.reason.isEmpty || chapter.reason == 'pay');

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
    final result = await _requestSubscription(
      context,
      api,
      account,
      bookId: bookId,
      chapterId: chapterId,
    );
    if (result == null ||
        !context.mounted ||
        PlatformSession.account != account) {
      return false;
    }
    _message(
      context,
      result.free
          ? '当前内容可免费阅读'
          : result.already
          ? '当前内容已订阅'
          : '订阅成功，余额 ${result.balance} 金币',
    );
    return true;
  }

  Future<PlatformSubscriptionResult?> _requestSubscription(
    BuildContext context,
    PlatformApi api,
    PlatformAccount account, {
    required int bookId,
    int chapterId = 0,
    bool showFailureMessage = true,
  }) async {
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
      return result;
    } on PlatformApiException catch (error) {
      if (!context.mounted || PlatformSession.account != account) return null;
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
      } else if (showFailureMessage) {
        _message(context, error.message);
      }
      return null;
    }
  }

  Future<(int, int)?> _chooseRange(
    BuildContext context,
    List<PlatformChapter> chapters, {
    required int initialStart,
    required int initialEnd,
    required int chapterPrice,
  }) async {
    final chapterCount = chapters.length;
    final startController = TextEditingController(text: '$initialStart');
    final endController = TextEditingController(text: '$initialEnd');
    var selectedPreset = 'custom';
    String? error;
    try {
      return await showModalBottomSheet<(int, int)>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        clipBehavior: Clip.antiAlias,
        constraints: const BoxConstraints(maxWidth: 560),
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, setSheetState) {
            final start = int.tryParse(startController.text.trim());
            final end = int.tryParse(endController.text.trim());
            final valid =
                start != null &&
                end != null &&
                start >= 1 &&
                start <= end &&
                end <= chapterCount;
            final selected = valid ? chapters.getRange(start - 1, end) : null;
            final payableCount =
                selected?.where(_isPayLockedAndUnbought).length ?? 0;
            final estimatedCoins = chapterPrice * payableCount;
            final walletBalance = PlatformSession.user?.jinbi ?? 0;

            void selectPreset(String preset) {
              if (preset == 'custom') {
                setSheetState(() {
                  selectedPreset = preset;
                  error = null;
                });
                return;
              }
              final parsedStart = int.tryParse(startController.text.trim());
              final safeStart = (parsedStart ?? initialStart)
                  .clamp(1, chapterCount)
                  .toInt();
              final presetEnd = preset == 'next20'
                  ? (safeStart + 19).clamp(safeStart, chapterCount).toInt()
                  : chapterCount;
              setSheetState(() {
                selectedPreset = preset;
                startController.text = '$safeStart';
                endController.text = '$presetEnd';
                error = null;
              });
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                8,
                24,
                MediaQuery.viewInsetsOf(context).bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '选择订阅章节范围',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text('目录共 $chapterCount 章，选择连续范围，包含首尾章节。'),
                    const SizedBox(height: 16),
                    Text('快速选择', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('后 20 章'),
                          selected: selectedPreset == 'next20',
                          onSelected: (_) => selectPreset('next20'),
                        ),
                        ChoiceChip(
                          label: const Text('后续章节'),
                          selected: selectedPreset == 'upcoming',
                          onSelected: (_) => selectPreset('upcoming'),
                        ),
                        ChoiceChip(
                          label: const Text('自定义'),
                          selected: selectedPreset == 'custom',
                          onSelected: (_) => selectPreset('custom'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: startController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: '起始章',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setSheetState(() {
                              selectedPreset = 'custom';
                              error = null;
                            }),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: endController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: '结束章',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setSheetState(() {
                              selectedPreset = 'custom';
                              error = null;
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (selected != null)
                      Text(
                        '已选第 $start 至 $end 章，共 ${selected.length} 章；预计订阅 $payableCount 章未购买付费内容。',
                      )
                    else
                      Text('可选范围：第 1 至 $chapterCount 章'),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '当前余额',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.labelMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$walletBalance 金币',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '预计金币',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.labelMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  chapterPrice > 0
                                      ? '$estimatedCoins 金币'
                                      : '以服务器结算',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await Navigator.of(sheetContext).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => const RechargePage(),
                                ),
                              );
                              if (sheetContext.mounted) {
                                setSheetState(() {});
                              }
                            },
                            child: const Text('充值'),
                          ),
                        ],
                      ),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(sheetContext),
                            child: const Text('取消'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () {
                              final selectedStart = int.tryParse(
                                startController.text.trim(),
                              );
                              final selectedEnd = int.tryParse(
                                endController.text.trim(),
                              );
                              if (selectedStart == null ||
                                  selectedEnd == null) {
                                setSheetState(() => error = '请输入有效的章节序号');
                                return;
                              }
                              if (selectedStart < 1 ||
                                  selectedEnd > chapterCount ||
                                  selectedStart > selectedEnd) {
                                setSheetState(
                                  () => error =
                                      '范围需在 1 至 $chapterCount 章之间，且起始章不能大于结束章',
                                );
                                return;
                              }
                              Navigator.pop(sheetContext, (
                                selectedStart,
                                selectedEnd,
                              ));
                            },
                            child: const Text('下一步'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } finally {
      startController.dispose();
      endController.dispose();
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
