import 'package:book/common/app_colors.dart';
import 'package:book/common/common.dart';
import 'package:book/common/local_store.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_rewards.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/login_page.dart';
import 'package:book/view/person/recharge_page.dart';
import 'package:flutter/material.dart';

class RewardsPage extends StatefulWidget {
  const RewardsPage({super.key, this.title = '钱包'});

  final String title;

  @override
  State<RewardsPage> createState() => _RewardsPageState();
}

class _RewardsPageState extends State<RewardsPage> {
  final _api = PlatformApi.instance;
  PlatformAccount? _account;
  PlatformRewards? _rewards;
  PlatformTicketExchange? _pending;
  bool _busy = false;
  bool _needsLogin = false;
  String? _error;

  String _pendingKey(PlatformAccount account) =>
      '${PrefsKeys.platformPendingExchange}_${account.id}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    final account = PlatformSession.account;
    setState(() {
      _needsLogin = account == null;
      if (_account != account) {
        _account = account;
        _rewards = null;
        _pending = account == null
            ? null
            : PlatformTicketExchange.tryParse(
                SpUtil.getObject(_pendingKey(account)),
              );
      }
    });
    if (account != null) await _run(_api.rewards);
  }

  Future<void> _login() async {
    final loggedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const Login(returnToCaller: true)),
    );
    if (mounted && loggedIn == true) await _load();
  }

  Future<void> _openRecharge() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const RechargePage()));
    if (mounted) await _load();
  }

  Future<void> _run(
    Future<PlatformRewards> Function(PlatformAccount account) request, {
    String? success,
  }) async {
    if (_busy || _needsLogin) return;
    final account = _account;
    if (account == null || account != PlatformSession.account) {
      await _load();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final rewards = await request(account);
      await _apply(account, rewards);
      if (mounted && account == PlatformSession.account && success != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(success)));
      }
    } on PlatformApiException catch (error) {
      final rewards = PlatformRewards.tryParse(error.data);
      if (rewards != null) await _apply(account, rewards);
      if (mounted && account == PlatformSession.account) {
        setState(() {
          _error = error.toString();
          _needsLogin = error.unauthorized;
          if (_needsLogin) _rewards = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (account != PlatformSession.account) await _load();
      }
    }
  }

  Future<void> _apply(PlatformAccount account, PlatformRewards rewards) async {
    if (account != PlatformSession.account) return;
    if (mounted) setState(() => _rewards = rewards);
    await PlatformSession.updateWallet(
      account,
      score: rewards.score,
      coins: rewards.coins,
    );
  }

  Future<void> _confirmExchange(PlatformTicket type) async {
    final account = _account;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('兑换${type.label}'),
        content: Text(
          '使用 ${type.cost} ${type.currency.label}兑换 1 张${type.label}？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认兑换'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true && account == PlatformSession.account) {
      if (_pending == null) {
        await _exchange(PlatformTicketExchange.create(type));
      }
    }
  }

  Future<void> _exchange(PlatformTicketExchange exchange) => _run((
    account,
  ) async {
    final key = _pendingKey(account);
    final saved = await SpUtil.putObject(key, exchange.toJson());
    if (!saved) throw PlatformApiException(-1, '无法保存兑换请求，请重试');
    if (mounted) setState(() => _pending = exchange);
    if (account != PlatformSession.account) {
      throw PlatformApiException(401, '请先登录');
    }

    PlatformRewards result;
    try {
      result = await _api.exchangeTicket(account, exchange);
    } on PlatformApiException catch (error) {
      // A network or server failure may arrive after the exchange committed.
      if (error.code >= 400 && error.code < 500 && !error.unauthorized) {
        await _clearExchange(key);
      }
      rethrow;
    }
    await _clearExchange(key);
    return result;
  }, success: '已兑换 1 张${exchange.type.label}');

  Future<void> _clearExchange(String key) async {
    if (await SpUtil.remove(key) && mounted) {
      setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final rewards = _rewards;
    final pending = _pending;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: palette.canvas,
        appBar: AppBar(
          backgroundColor: palette.sheet,
          title: Text(widget.title),
        ),
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (_error case final message?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                      semanticsLabel: '操作提示：$message',
                    ),
                  ),
                if (_needsLogin)
                  FilledButton(
                    onPressed: _login,
                    child: Text(_account == null ? '登录后继续' : '重新登录'),
                  )
                else if (rewards == null && !_busy)
                  OutlinedButton(onPressed: _load, child: const Text('重新加载')),
                if (!_needsLogin && _account != null) ...[
                  Card(
                    color: palette.sheet,
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      title: Text(
                        '${rewards?.coins ?? PlatformSession.user?.jinbi ?? 0} 金币',
                      ),
                      trailing: TextButton(
                        onPressed: _busy ? null : _openRecharge,
                        child: const Text('充值金币'),
                      ),
                    ),
                  ),
                  if (rewards != null) ...[
                    const SizedBox(height: 12),
                    _checkInCard(context, palette, rewards),
                    const SizedBox(height: 24),
                    Text(
                      '票券兑换',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Card(
                      color: palette.sheet,
                      margin: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final type in PlatformTicket.values) ...[
                            if (type != PlatformTicket.values.first)
                              Divider(
                                height: 1,
                                indent: 16,
                                endIndent: 16,
                                color: palette.hairline,
                              ),
                            _ticketRow(rewards, type),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (pending != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      pending.type == PlatformTicket.monthly &&
                              pending.currency == null
                          ? '有一笔旧版月票兑换尚待确认，重试仅查询原兑换结果，不会扣除金币。'
                          : '${pending.type.label}兑换尚待确认，重试会继续同一笔兑换。',
                    ),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _exchange(pending),
                      child: const Text('重试兑换'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _checkInCard(
    BuildContext context,
    AppPalette palette,
    PlatformRewards rewards,
  ) {
    const dailyScore = PlatformRewards.dailyCheckinScore;
    return Card(
      color: palette.accentSoft,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('可用积分', style: TextStyle(color: palette.inkSecondary)),
            Text(
              '${rewards.score}',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            const Text('每天签到可领 $dailyScore 积分，按北京时间更新。'),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy || rewards.checkedIn
                  ? null
                  : () => _run(_api.checkIn, success: '签到成功，获得 $dailyScore 积分'),
              icon: Icon(
                rewards.checkedIn
                    ? Icons.check
                    : Icons.event_available_outlined,
              ),
              label: Text(rewards.checkedIn ? '今日已签到' : '签到领积分'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ticketRow(PlatformRewards rewards, PlatformTicket type) {
    final currency = type.currency;
    final balance = switch (currency) {
      PlatformTicketCurrency.score => rewards.score,
      PlatformTicketCurrency.coins => rewards.coins,
    };
    final affordable = balance != null && balance >= type.cost;
    return ListTile(
      title: Text(type.label),
      subtitle: Text(
        '已有 ${rewards.tickets[type]} 张 · ${type.cost} ${currency.label}/张',
      ),
      trailing: OutlinedButton(
        onPressed: _busy || !affordable || _pending != null
            ? null
            : () => _confirmExchange(type),
        child: Text(switch (balance) {
          null => '余额待更新',
          _ when affordable => '兑换',
          _ => '${currency.label}不足',
        }),
      ),
    );
  }
}
