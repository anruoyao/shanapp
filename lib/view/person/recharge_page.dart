import 'dart:async';

import 'package:book/common/app_colors.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/platform/platform_payment.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/platform/pending_recharges.dart';
import 'package:book/widgets/pressable.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class RechargePage extends StatefulWidget {
  const RechargePage({super.key, this.api, this.launchCheckout});

  final PlatformApi? api;
  final Future<bool> Function(Uri)? launchCheckout;

  @override
  State<RechargePage> createState() => _RechargePageState();
}

class _RechargePageState extends State<RechargePage>
    with WidgetsBindingObserver {
  PlatformPaymentOptions? _options;
  PlatformPaymentMethod? _method;
  int? _selectedCents;
  PlatformRechargeOrder? _order;
  bool _loading = true;
  bool _submitting = false;
  int? _checkingGeneration;
  String? _error;
  Timer? _poller;
  PlatformAccount? _owner;
  var _orderGeneration = 0;
  var _optionsGeneration = 0;
  var _walletGeneration = 0;

  PlatformApi get _api => widget.api ?? PlatformApi.instance;
  bool get _checking => _checkingGeneration == _orderGeneration;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PlatformSession.changes.addListener(_onAccountChanged);
    _onAccountChanged();
  }

  @override
  void dispose() {
    _poller?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    PlatformSession.changes.removeListener(_onAccountChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _order != null) {
      _checkOrder(showMessage: false);
    }
  }

  void _onAccountChanged() {
    final account = PlatformSession.account;
    final orders = account == null ? null : PendingRecharges(account.id).load();
    _poller?.cancel();
    setState(() {
      _owner = account;
      _options = null;
      _method = null;
      _selectedCents = null;
      _error = null;
      _loading = account != null;
      _submitting = false;
      _order = orders?.lastOrNull;
      _orderGeneration++;
    });
    unawaited(_loadOptions());
    _startPolling();
  }

  bool _isOwnerCurrent(PlatformAccount owner, int generation) =>
      PlatformSession.revision == generation &&
      PlatformSession.account == owner;

  bool _canApply(PlatformAccount owner, int generation) =>
      mounted && _owner == owner && _isOwnerCurrent(owner, generation);

  bool _canApplyOrder(
    PlatformAccount owner,
    int generation,
    int orderGeneration,
  ) => _canApply(owner, generation) && _orderGeneration == orderGeneration;

  Future<void> _loadOptions() async {
    final account = _owner;
    if (account == null) return;
    final generation = PlatformSession.revision;
    final request = ++_optionsGeneration;
    final walletGeneration = _walletGeneration;
    bool isCurrent() =>
        _canApply(account, generation) && _optionsGeneration == request;
    try {
      final options = await _api.paymentOptions(account);
      if (!isCurrent()) return;
      final profile = PlatformSession.user;
      if (_walletGeneration == walletGeneration &&
          (options.balance != null || options.score != null) &&
          profile != null) {
        await PlatformSession.updateWallet(
          account,
          coins: options.balance,
          score: options.score ?? profile.score,
        );
      }
      if (!isCurrent()) return;
      setState(() {
        _options = options;
        _method = _method != null && options.methods.contains(_method)
            ? _method
            : options.methods.isEmpty
            ? null
            : options.methods.first;
        _selectedCents = options.tiers.keys.isEmpty
            ? null
            : options.tiers.keys.first;
        _loading = false;
        _error = null;
      });
    } on PlatformApiException catch (error) {
      if (isCurrent()) {
        setState(() {
          _loading = false;
          _error = error.message;
        });
      }
    } on Object {
      if (isCurrent()) {
        setState(() {
          _loading = false;
          _error = '暂时无法获取充值配置，请稍后重试';
        });
      }
    }
  }

  Future<void> _createOrder() async {
    final account = _owner;
    final cents = _selectedCents;
    final method = _method;
    if (account == null) {
      BotToast.showText(text: '请先登录');
      return;
    }
    if (cents == null || method == null) {
      BotToast.showText(text: '请选择充值金额和支付方式');
      return;
    }
    if (_submitting) return;
    final generation = PlatformSession.revision;
    setState(() => _submitting = true);
    try {
      final order = await _api.createRecharge(
        account,
        cents: cents,
        method: method,
      );
      await PendingRecharges(account.id).add(order);
      if (!_canApply(account, generation)) return;
      setState(() {
        _order = order;
        _orderGeneration++;
      });
      await _openCheckout(order, account, generation, _orderGeneration);
    } on PlatformApiException catch (error) {
      if (_canApply(account, generation)) {
        BotToast.showText(text: error.message);
      }
    } on Object {
      if (_canApply(account, generation)) {
        BotToast.showText(text: '创建订单失败，请稍后重试');
      }
    } finally {
      if (_canApply(account, generation)) setState(() => _submitting = false);
    }
  }

  Future<void> _openCheckout(
    PlatformRechargeOrder order,
    PlatformAccount owner,
    int generation,
    int orderGeneration,
  ) async {
    bool isCurrent() => _canApplyOrder(owner, generation, orderGeneration);
    if (!isCurrent()) return;
    try {
      final opened =
          await (widget.launchCheckout?.call(order.checkout) ??
              launchUrl(order.checkout, mode: LaunchMode.externalApplication));
      if (!opened && isCurrent()) BotToast.showText(text: '无法打开支付页面');
    } on Object {
      if (isCurrent()) BotToast.showText(text: '无法打开支付页面');
    } finally {
      if (isCurrent()) _startPolling();
    }
  }

  void _startPolling() {
    _poller?.cancel();
    if (_order == null) return;
    _poller = Timer.periodic(const Duration(seconds: 4), (_) {
      _checkOrder(showMessage: false);
    });
    _checkOrder(showMessage: false);
  }

  Future<void> _checkOrder({required bool showMessage}) async {
    final account = _owner;
    final order = _order;
    if (account == null || order == null || _checking) return;
    final generation = PlatformSession.revision;
    final orderGeneration = _orderGeneration;
    bool isCurrent() => _canApplyOrder(account, generation, orderGeneration);
    setState(() => _checkingGeneration = orderGeneration);
    try {
      final status = await _api.rechargeStatus(account, order.number);
      if (status.state == PlatformPaymentState.paid) {
        final store = PendingRecharges(account.id);
        // Confirmed orders must be removed even if this page or order is stale.
        final removal = store.remove(order.number);
        if (_orderGeneration == orderGeneration &&
            _isOwnerCurrent(account, generation)) {
          _walletGeneration++;
          await Future.wait([
            removal,
            PlatformSession.updateWallet(
              account,
              coins: status.balance,
              score: status.score,
            ),
          ]);
        } else {
          await removal;
        }
        if (!isCurrent()) return;
        setState(() {
          _order = store.load().lastOrNull;
          _orderGeneration++;
        });
        BotToast.showText(text: '充值成功，已到账 ${order.coins} 金币');
        _startPolling();
      } else if (showMessage && isCurrent()) {
        BotToast.showText(text: _statusText(status.state));
      }
    } on PlatformApiException catch (error) {
      if (showMessage && isCurrent()) BotToast.showText(text: error.message);
    } on Object {
      if (showMessage && isCurrent()) BotToast.showText(text: '暂时无法查询订单状态');
    } finally {
      if (isCurrent()) setState(() => _checkingGeneration = null);
    }
  }

  String _statusText(PlatformPaymentState state) => switch (state) {
    PlatformPaymentState.pending => '订单尚未支付',
    PlatformPaymentState.cancelled => '订单已取消',
    PlatformPaymentState.review => '订单正在审核，请稍后查询',
    PlatformPaymentState.unavailable => '暂时无法确认订单，请稍后重试',
    PlatformPaymentState.paid => '充值成功',
  };

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.sheet,
        title: const Text('充值中心'),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadOptions,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                children: [
                  _BalanceCard(palette: p, user: PlatformSession.user),
                  const SizedBox(height: 18),
                  if (_error != null)
                    _ErrorCard(palette: p, text: _error!)
                  else if (_options?.methods.isEmpty ?? true)
                    _ErrorCard(palette: p, text: '充值暂不可用，请稍后重试')
                  else ...[
                    _sectionTitle(p, '支付方式'),
                    const SizedBox(height: 8),
                    _methodPicker(p),
                    const SizedBox(height: 18),
                    _sectionTitle(p, '充值金额'),
                    const SizedBox(height: 8),
                    _tierPicker(p),
                    const SizedBox(height: 22),
                    _primaryButton(p),
                    if (_order != null) ...[
                      const SizedBox(height: 14),
                      _orderCard(p),
                    ],
                  ],
                ],
              ),
            ),
    );
  }

  Widget _sectionTitle(AppPalette p, String text) => Text(
    text,
    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.ink),
  );

  Widget _methodPicker(AppPalette p) => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      for (final method in _options!.methods)
        _ChoiceChip(
          label: method.label,
          selected: _method == method,
          palette: p,
          onTap: () => setState(() => _method = method),
        ),
    ],
  );

  Widget _tierPicker(AppPalette p) => GridView.count(
    crossAxisCount: 3,
    crossAxisSpacing: 10,
    mainAxisSpacing: 10,
    childAspectRatio: 1.45,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    children: [
      for (final entry in _options!.tiers.entries)
        _ChoiceCard(
          title: '￥${paymentAmount(entry.key)}',
          subtitle: '${entry.value} 金币',
          selected: _selectedCents == entry.key,
          palette: p,
          onTap: () => setState(() => _selectedCents = entry.key),
        ),
    ],
  );

  Widget _primaryButton(AppPalette p) => Pressable(
    onTap: _submitting ? null : _createOrder,
    child: Container(
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.cta,
        borderRadius: BorderRadius.circular(23),
      ),
      child: _submitting
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Text(
              '立即支付',
              style: TextStyle(color: Colors.white, fontSize: 15),
            ),
    ),
  );

  Widget _orderCard(AppPalette p) {
    final order = _order!;
    final owner = _owner!;
    final generation = PlatformSession.revision;
    final orderGeneration = _orderGeneration;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.fill,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '待支付订单',
            style: TextStyle(fontWeight: FontWeight.w600, color: p.ink),
          ),
          const SizedBox(height: 5),
          Text(
            '￥${paymentAmount(order.cents)} · ${order.coins} 金币',
            style: TextStyle(fontSize: 12, color: p.inkSecondary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _checking
                      ? null
                      : () => _checkOrder(showMessage: true),
                  child: const Text('查询状态'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _checking
                      ? null
                      : () => _openCheckout(
                          order,
                          owner,
                          generation,
                          orderGeneration,
                        ),
                  child: const Text('继续支付'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.palette, required this.user});

  final AppPalette palette;
  final PlatformUser? user;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 18),
    decoration: BoxDecoration(
      color: palette.fill,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Expanded(child: _value('现有金币', '${user?.jinbi ?? 0}')),
        Container(width: .5, height: 32, color: palette.hairline),
        Expanded(child: _value('现有积分', '${user?.score ?? 0}')),
      ],
    ),
  );

  Widget _value(String label, String value) => Column(
    children: [
      Text(
        value,
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: palette.ink,
        ),
      ),
      const SizedBox(height: 4),
      Text(label, style: TextStyle(fontSize: 11, color: palette.inkSecondary)),
    ],
  );
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      decoration: BoxDecoration(
        color: selected ? palette.accentSoft : palette.fill,
        border: Border.all(
          color: selected ? palette.accent : palette.cardBorder,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label, style: TextStyle(color: palette.ink, fontSize: 13)),
    ),
  );
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? palette.accentSoft : palette.fill,
        border: Border.all(
          color: selected ? palette.accent : palette.cardBorder,
        ),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(fontSize: 11, color: palette.inkSecondary),
          ),
        ],
      ),
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.palette, required this.text});

  final AppPalette palette;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: palette.fill,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: palette.inkSecondary),
    ),
  );
}
