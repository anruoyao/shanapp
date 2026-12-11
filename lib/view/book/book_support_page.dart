import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_book_support.dart';
import 'package:book/platform/platform_rewards.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/login_page.dart';
import 'package:book/view/person/rewards_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class BookSupportPage extends StatefulWidget {
  const BookSupportPage({
    super.key,
    required this.api,
    required this.bookId,
    required this.title,
    required this.onUpdated,
    this.ticket,
  });

  final PlatformApi api;
  final int bookId;
  final String title;
  final ValueChanged<PlatformBookSupport> onUpdated;
  final PlatformTicket? ticket;

  @override
  State<BookSupportPage> createState() => _BookSupportPageState();
}

class _BookSupportPageState extends State<BookSupportPage> {
  final _amount = TextEditingController(text: '100');
  PlatformAccount? _account;
  PlatformRewards? _wallet;
  int? _coins;
  PlatformSupportRequest? _pending;
  bool _needsLogin = false;
  bool _busy = false;
  String? _error;

  bool get _isTip => widget.ticket == null;

  String _pendingKey(PlatformAccount account) =>
      '${PrefsKeys.platformPendingSupport}_${account.id}_${widget.bookId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy) return;
    final account = PlatformSession.account;
    setState(() {
      _account = account;
      _needsLogin = account == null;
      _wallet = null;
      _coins = null;
      _error = null;
      _pending = account == null
          ? null
          : PlatformSupportRequest.tryParse(
              SpUtil.getObject(_pendingKey(account)),
              widget.bookId,
            );
    });
    if (account == null || _pending != null) return;
    await _run(account, () async {
      if (_isTip) {
        await _refreshCoins(account, reportError: true);
      } else {
        await _applyWallet(account, await widget.api.rewards(account));
      }
    });
  }

  Future<void> _login() async {
    final loggedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const Login(returnToCaller: true)),
    );
    if (mounted && loggedIn == true) await _load();
  }

  Future<void> _openWallet() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const RewardsPage()));
    if (mounted) await _load();
  }

  Future<void> _run(
    PlatformAccount account,
    Future<void> Function() work,
  ) async {
    if (_busy) return;
    if (account != PlatformSession.account) {
      await _load();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } on PlatformApiException catch (error) {
      if (mounted && account == PlatformSession.account) {
        setState(() {
          _error = error.toString();
          _needsLogin = error.unauthorized;
        });
      }
    } on Exception {
      if (mounted && account == PlatformSession.account) {
        setState(() => _error = '无法保存操作状态，请重试确认');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (account != PlatformSession.account) await _load();
      }
    }
  }

  Future<void> _applyWallet(
    PlatformAccount account,
    PlatformRewards wallet,
  ) async {
    if (!mounted || account != PlatformSession.account) return;
    setState(() => _wallet = wallet);
    await PlatformSession.updateWallet(account, score: wallet.score);
  }

  Future<void> _confirm() async {
    final account = _account;
    if (account == null || _busy || _pending != null) return;
    final ticket = widget.ticket;
    final int? coins = ticket == null ? int.tryParse(_amount.text) : null;
    if (ticket == null &&
        (coins == null ||
            coins < 1 ||
            coins > PlatformSupportRequest.maxTipCoins)) {
      setState(() => _error = '请输入 1 至 1000000 之间的整数');
      return;
    }
    if (coins != null && (_coins ?? 0) < coins) {
      setState(() => _error = '金币不足，请先充值');
      return;
    }
    final request = ticket == null
        ? PlatformSupportRequest.tip(widget.bookId, coins!)
        : PlatformSupportRequest.vote(widget.bookId, ticket);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(request.description),
        content: Text('确认向《${widget.title}》${request.description}？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _submit(account, request);
  }

  Future<void> _submit(
    PlatformAccount account,
    PlatformSupportRequest request,
  ) => _run(account, () async {
    final key = _pendingKey(account);
    final saved = await SpUtil.putObject(key, request.toJson());
    if (!saved) {
      throw PlatformApiException(-1, '无法保存请求，请重试');
    }
    if (mounted) setState(() => _pending = request);
    if (account != PlatformSession.account) return;

    PlatformSupportResult result;
    try {
      result = await widget.api.supportBook(account, request);
    } on PlatformApiException catch (error) {
      final snapshot = PlatformSupportResult.fromJson(error.data);
      if (error.code >= 400 && error.code < 500 && !error.unauthorized) {
        await _clearPending(key);
      }
      await _applyResult(account, snapshot);
      if (request.coins != null && error.code == 409) {
        await _refreshCoins(account);
      }
      rethrow;
    }
    await _clearPending(key);
    await _applyResult(account, result);
    if (request.coins != null || _isTip) await _refreshCoins(account);
    if (!mounted || account != PlatformSession.account) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('${request.description}成功')));
  });

  Future<void> _clearPending(String key) async {
    if (await SpUtil.remove(key) && mounted) setState(() => _pending = null);
  }

  Future<void> _applyResult(
    PlatformAccount account,
    PlatformSupportResult result,
  ) async {
    if (!mounted || account != PlatformSession.account) return;
    if (result.support case final support?) widget.onUpdated(support);
    if (result.wallet case final wallet?) await _applyWallet(account, wallet);
  }

  Future<void> _refreshCoins(
    PlatformAccount account, {
    bool reportError = false,
  }) async {
    if (!mounted || account != PlatformSession.account) return;
    setState(() => _coins = null);
    try {
      final profile = await widget.api.accountProfile(account);
      if (!mounted || account != PlatformSession.account) return;
      setState(() => _coins = profile.jinbi);
      await PlatformSession.updateWallet(
        account,
        score: profile.score,
        coins: profile.jinbi,
      );
    } on PlatformApiException {
      if (reportError) rethrow;
      // The mutation has a definitive result. Leave the coin balance unknown.
    }
  }

  @override
  Widget build(BuildContext context) {
    final ticket = widget.ticket;
    final pending = _pending;
    final balance = ticket == null ? _coins : _wallet?.tickets[ticket];
    final label = ticket == null ? '打赏金币' : '投${ticket.label}';
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(label)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              if (_busy) const LinearProgressIndicator(),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (_needsLogin)
                FilledButton(
                  onPressed: _busy ? null : _login,
                  child: const Text('登录后继续'),
                )
              else if (pending != null) ...[
                Text('「${pending.description}」尚待确认，重试将继续同一笔操作。'),
                FilledButton(
                  onPressed: _busy || _account == null
                      ? null
                      : () => _submit(_account!, pending),
                  child: const Text('重试确认'),
                ),
              ] else if (balance != null) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    ticket == null
                        ? '可用金币 $balance'
                        : '可用${ticket.label} $balance 张',
                  ),
                  trailing: TextButton(
                    onPressed: _busy ? null : _openWallet,
                    child: Text(ticket == null ? '钱包' : '兑换票券'),
                  ),
                ),
                if (ticket == null)
                  TextField(
                    controller: _amount,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: '打赏金额',
                      suffixText: '金币',
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy || balance == 0 ? null : _confirm,
                  child: Text(ticket == null ? '打赏' : '投 1 张${ticket.label}'),
                ),
              ] else if (!_busy)
                OutlinedButton(onPressed: _load, child: const Text('刷新余额')),
            ],
          ),
        ),
      ),
    );
  }
}
