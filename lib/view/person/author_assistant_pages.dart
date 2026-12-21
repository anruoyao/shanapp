import 'package:book/common/app_colors.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_page_components.dart';
import 'package:flutter/material.dart';

/// Writing calendar shown from the author workspace.
class AuthorCalendarPage extends StatefulWidget {
  const AuthorCalendarPage({
    super.key,
    required this.api,
    required this.account,
  });

  final PlatformApi api;
  final PlatformAccount account;

  @override
  State<AuthorCalendarPage> createState() => _AuthorCalendarPageState();
}

class _AuthorCalendarPageState extends State<AuthorCalendarPage> {
  PlatformAuthorCalendar? _calendar;
  bool _busy = false;
  String? _error;
  late DateTime _month;

  bool get _isCurrent => mounted && widget.account == PlatformSession.account;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _load();
  }

  String get _monthValue =>
      '${_month.year.toString().padLeft(4, '0')}-${_month.month.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    if (_busy || !_isCurrent) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.authorCalendar(
        widget.account,
        month: _monthValue,
      );
      if (_isCurrent) setState(() => _calendar = result);
    } on PlatformApiException catch (error) {
      if (_isCurrent) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _shiftMonth(int delta) {
    final next = DateTime(_month.year, _month.month + delta);
    if (next.isAfter(DateTime.now())) return;
    setState(() {
      _month = next;
      _calendar = null;
      _error = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final calendar = _calendar;
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.sheet,
        title: const Text('打卡日历'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('返回助手'),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: !_isCurrent
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: AuthorNotice(
                  icon: Icons.lock_outline,
                  message: '登录账号已变更，请返回作者中心重新打开。',
                ),
              )
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_busy) const LinearProgressIndicator(),
                    if (_error != null)
                      AuthorNotice(
                        icon: Icons.sync_problem_outlined,
                        message: _error!,
                        action: OutlinedButton(
                          onPressed: _busy ? null : _load,
                          child: const Text('重新加载'),
                        ),
                      ),
                    AuthorPanel(
                      child: Column(
                        children: [
                          Row(
                            children: [
                              IconButton(
                                tooltip: '上个月',
                                onPressed: _busy ? null : () => _shiftMonth(-1),
                                icon: const Icon(Icons.chevron_left),
                              ),
                              Expanded(
                                child: Text(
                                  _calendar?.month.isNotEmpty == true
                                      ? _calendar!.month
                                      : _monthValue,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                              IconButton(
                                tooltip: '下个月',
                                onPressed:
                                    _busy ||
                                        DateTime(
                                          _month.year,
                                          _month.month + 1,
                                        ).isAfter(DateTime.now())
                                    ? null
                                    : () => _shiftMonth(1),
                                icon: const Icon(Icons.chevron_right),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _calendarSummary(p, calendar),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (calendar == null && !_busy && _error == null)
                      const AuthorNotice(
                        icon: Icons.calendar_month_outlined,
                        message: '本月还没有创作记录。',
                      )
                    else
                      _dayGrid(p, calendar),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _calendarSummary(AppPalette p, PlatformAuthorCalendar? calendar) {
    final values = [
      ('写作天数', calendar?.writingDays ?? 0),
      ('新增章节', calendar?.totalChapters ?? 0),
      ('累计字数', calendar?.totalWords ?? 0),
    ];
    return Row(
      children: [
        for (var i = 0; i < values.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Column(
              children: [
                Text(
                  _compact(values[i].$2),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: p.accent,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  values[i].$1,
                  style: TextStyle(fontSize: 12, color: p.inkSecondary),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _dayGrid(AppPalette p, PlatformAuthorCalendar? calendar) {
    if (calendar == null) {
      return const AuthorNotice(
        icon: Icons.edit_calendar_outlined,
        message: '本月还没有创作记录。',
      );
    }
    if (!calendar.available) {
      return AuthorNotice(
        icon: Icons.lock_clock_outlined,
        message: calendar.reason.trim().isEmpty
            ? '创作日历暂时不可用。'
            : calendar.reason,
      );
    }
    final byDate = <String, PlatformAuthorCalendarDay>{
      for (final day in calendar.days) day.date.substring(0, 10): day,
    };
    final first = DateTime(_month.year, _month.month);
    final leading = first.weekday % 7;
    final dayCount = DateTime(_month.year, _month.month + 1, 0).day;
    final cellCount = ((leading + dayCount + 6) ~/ 7) * 7;
    final labels = <String>['日', '一', '二', '三', '四', '五', '六'];
    return AuthorPanel(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
      child: Column(
        children: [
          Row(
            children: [
              for (final label in labels)
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: p.inkSecondary),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cellCount,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 4,
              childAspectRatio: .78,
            ),
            itemBuilder: (context, index) {
              final dayNumber = index - leading + 1;
              if (dayNumber < 1 || dayNumber > dayCount) {
                return const SizedBox.shrink();
              }
              final key =
                  '${_month.year.toString().padLeft(4, '0')}-'
                  '${_month.month.toString().padLeft(2, '0')}-'
                  '${dayNumber.toString().padLeft(2, '0')}';
              final day = byDate[key];
              final active = day != null && (day.words > 0 || day.chapters > 0);
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  color: active ? p.accentSoft : p.fill,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$dayNumber',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                        color: active ? p.accent : p.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      day == null ? '—' : '${day.words}字',
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      style: TextStyle(fontSize: 10, color: p.inkSecondary),
                    ),
                    Text(
                      day == null ? '' : '${day.chapters}章',
                      style: TextStyle(fontSize: 10, color: p.inkTertiary),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  String _compact(int value) {
    if (value >= 10000) return '${(value / 10000).toStringAsFixed(1)}万';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
    return '$value';
  }
}

/// Daily readers and interaction metrics for one work.
class AuthorMetricsPage extends StatefulWidget {
  const AuthorMetricsPage({
    super.key,
    required this.api,
    required this.account,
    required this.book,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final PlatformAuthorBook book;

  @override
  State<AuthorMetricsPage> createState() => _AuthorMetricsPageState();
}

class _AuthorMetricsPageState extends State<AuthorMetricsPage> {
  PlatformAuthorMetrics? _metrics;
  bool _busy = false;
  String? _error;
  String _range = '7d';

  bool get _isCurrent => mounted && widget.account == PlatformSession.account;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy || !_isCurrent) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.authorMetrics(
        widget.account,
        widget.book.id,
        range: _range,
      );
      if (_isCurrent) setState(() => _metrics = result);
    } on PlatformApiException catch (error) {
      if (_isCurrent) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final metrics = _metrics;
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.sheet,
        title: Text('${widget.book.title} · 每日数据'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('返回助手'),
          ),
          PopupMenuButton<String>(
            enabled: !_busy,
            initialValue: _range,
            onSelected: (range) {
              setState(() {
                _range = range;
                _metrics = null;
                _error = null;
              });
              _load();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: '7d', child: Text('近 7 天')),
              PopupMenuItem(value: '30d', child: Text('近 30 天')),
              PopupMenuItem(value: 'month', child: Text('本月')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: !_isCurrent
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: AuthorNotice(
                  icon: Icons.lock_outline,
                  message: '登录账号已变更，请返回作者中心重新打开。',
                ),
              )
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_busy) const LinearProgressIndicator(),
                    if (_error != null)
                      AuthorNotice(
                        icon: Icons.sync_problem_outlined,
                        message: _error!,
                        action: OutlinedButton(
                          onPressed: _busy ? null : _load,
                          child: const Text('重新加载'),
                        ),
                      ),
                    if (metrics != null) ...[
                      if (_available(metrics, 'revenue'))
                        const AuthorNotice(
                          icon: Icons.info_outline,
                          message: '收益按业务流水估算，正式金额以平台财务结算为准。',
                        ),
                      if (_available(metrics, 'revenue'))
                        const SizedBox(height: 10),
                      if (!metrics.available ||
                          _availabilityMessage(metrics) != null)
                        _availabilityNotice(metrics),
                      _summary(p, metrics),
                      if (metrics.series.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _series(p, metrics),
                      ],
                    ] else if (!_busy && _error == null)
                      const AuthorNotice(
                        icon: Icons.insights_outlined,
                        message: '暂无数据。',
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _summary(AppPalette p, PlatformAuthorMetrics metrics) => AuthorPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_rangeLabel, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 16,
          children: [
            _metric(
              p,
              '读者',
              metrics.summary.readers,
              available: _available(metrics, 'readers'),
            ),
            _metric(
              p,
              '访客',
              metrics.summary.visitors,
              available: _available(metrics, 'visitors'),
            ),
            _metric(
              p,
              '评论',
              metrics.summary.comments,
              available: _available(metrics, 'comments'),
            ),
            _metric(
              p,
              '收藏',
              metrics.summary.favorites,
              available: _available(metrics, 'favorites'),
            ),
            _metric(
              p,
              '收益预估',
              metrics.summary.revenue,
              available: _available(metrics, 'revenue'),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _metric(
    AppPalette p,
    String label,
    Object value, {
    required bool available,
  }) => SizedBox(
    width: 92,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          available ? '$value' : '—',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: p.accent,
          ),
        ),
        const SizedBox(height: 3),
        Text(label, style: TextStyle(fontSize: 12, color: p.inkSecondary)),
      ],
    ),
  );

  Widget _series(AppPalette p, PlatformAuthorMetrics metrics) {
    final points = metrics.series;
    if (points.isEmpty) {
      return const AuthorNotice(icon: Icons.show_chart, message: '暂无每日趋势数据。');
    }
    final chartKey = [
      'readers',
      'comments',
      'revenue',
    ].where((key) => _available(metrics, key)).firstOrNull;
    final chartValues = chartKey == null
        ? const <double>[]
        : [
            for (final point in points)
              switch (chartKey) {
                'readers' => point.readers.toDouble(),
                'comments' => point.comments.toDouble(),
                'revenue' => point.revenue.toDouble(),
                _ => 0.0,
              },
          ];
    return AuthorPanel(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
      child: Column(
        children: [
          if (chartKey != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${_chartLabel(chartKey)}趋势',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            const SizedBox(height: 12),
            _AuthorBarChart(
              values: chartValues,
              color: p.accent,
              gridColor: p.hairline,
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: p.hairline),
          ],
          for (var i = 0; i < points.length; i++) ...[
            ListTile(
              title: Text(points[i].date),
              subtitle: Text(
                '读者 ${_pointValue(metrics, 'readers', points[i].readers)} · '
                '访客 ${_pointValue(metrics, 'visitors', points[i].visitors)} · '
                '评论 ${_pointValue(metrics, 'comments', points[i].comments)}',
              ),
              trailing: Text(
                _available(metrics, 'revenue')
                    ? '¥${_money(points[i].revenue)}'
                    : '—',
              ),
            ),
            if (i < points.length - 1) Divider(height: 1, color: p.hairline),
          ],
        ],
      ),
    );
  }

  String _money(num value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 2);

  String _pointValue(PlatformAuthorMetrics metrics, String key, int value) =>
      _available(metrics, key) ? '$value' : '—';

  String _chartLabel(String key) => switch (key) {
    'readers' => '读者',
    'comments' => '评论',
    'revenue' => '收益预估',
    _ => '收藏',
  };

  String get _rangeLabel => switch (_range) {
    '7d' => '近 7 天概况',
    '30d' => '近 30 天概况',
    'month' => '本月概况',
    _ => '数据概况',
  };

  bool _available(PlatformAuthorMetrics metrics, String key) =>
      metrics.availability.containsKey(key)
      ? metrics.availability[key]!.available
      : metrics.available;

  String? _availabilityMessage(PlatformAuthorMetrics metrics) {
    final reasons = <String>[];
    if (!metrics.available && metrics.reason.trim().isNotEmpty) {
      reasons.add(metrics.reason.trim());
    }
    const labels = <String, String>{
      'readers': '读者',
      'visitors': '访客',
      'comments': '评论',
      'favorites': '收藏',
      'revenue': '收益',
    };
    for (final entry in metrics.availability.entries) {
      final status = entry.value;
      if (!status.available && status.reason.trim().isNotEmpty) {
        reasons.add(
          '${labels[entry.key] ?? entry.key}：${status.reason.trim()}',
        );
      }
    }
    return reasons.isEmpty ? null : reasons.join('\n');
  }

  Widget _availabilityNotice(PlatformAuthorMetrics metrics) => AuthorNotice(
    icon: Icons.info_outline,
    message: _availabilityMessage(metrics) ?? '部分数据暂时不可用，已用“—”显示。',
  );
}

/// Earnings details for one work and one month.
class AuthorEarningsPage extends StatefulWidget {
  const AuthorEarningsPage({
    super.key,
    required this.api,
    required this.account,
    required this.book,
    required this.month,
    this.title = '收益预估明细',
  });

  final PlatformApi api;
  final PlatformAccount account;
  final PlatformAuthorBook book;
  final String month;
  final String title;

  @override
  State<AuthorEarningsPage> createState() => _AuthorEarningsPageState();
}

class _AuthorEarningsPageState extends State<AuthorEarningsPage> {
  PlatformAuthorEarnings? _earnings;
  bool _busy = false;
  String? _error;

  bool get _isCurrent => mounted && widget.account == PlatformSession.account;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy || !_isCurrent) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.authorEarnings(
        widget.account,
        widget.book.id,
        month: widget.month,
      );
      if (_isCurrent) setState(() => _earnings = result);
    } on PlatformApiException catch (error) {
      if (_isCurrent) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final earnings = _earnings;
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.sheet,
        title: Text('${widget.book.title} · ${widget.title}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('返回助手'),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: !_isCurrent
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: AuthorNotice(
                  icon: Icons.lock_outline,
                  message: '登录账号已变更，请返回作者中心重新打开。',
                ),
              )
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_busy) const LinearProgressIndicator(),
                    if (_error != null)
                      AuthorNotice(
                        icon: Icons.sync_problem_outlined,
                        message: _error!,
                        action: OutlinedButton(
                          onPressed: _busy ? null : _load,
                          child: const Text('重新加载'),
                        ),
                      ),
                    if (earnings != null) ...[
                      const AuthorNotice(
                        icon: Icons.info_outline,
                        message:
                            '以下金额按每日流水估算；每日分组取整与正式月结合并取整可能略有差异，实际应付以平台财务结算为准。',
                      ),
                      const SizedBox(height: 10),
                      if (!earnings.available)
                        AuthorNotice(
                          icon: Icons.info_outline,
                          message: earnings.reason.trim().isEmpty
                              ? '稿费数据暂时不可用。'
                              : earnings.reason,
                        ),
                      _total(p, earnings),
                      if (earnings.readingAvailable ||
                          earnings.interactionAvailable) ...[
                        const SizedBox(height: 12),
                        _days(p, earnings),
                      ],
                    ] else if (!_busy && _error == null)
                      const AuthorNotice(
                        icon: Icons.account_balance_wallet_outlined,
                        message: '暂无稿费数据。',
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _total(AppPalette p, PlatformAuthorEarnings earnings) => AuthorPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(earnings.month, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 14),
        Text(
          earnings.available ? '¥${_money(earnings.total)}' : '—',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w700,
            color: p.accent,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _line(
                p,
                '阅读收益',
                earnings.reading,
                earnings.readingAvailable,
              ),
            ),
            Expanded(
              child: _line(
                p,
                '互动收益',
                earnings.interaction,
                earnings.interactionAvailable,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _line(AppPalette p, String label, num value, bool available) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        available ? '¥${_money(value)}' : '—',
        style: TextStyle(fontSize: 16, color: p.ink),
      ),
      const SizedBox(height: 3),
      Text(label, style: TextStyle(fontSize: 12, color: p.inkSecondary)),
    ],
  );

  Widget _days(AppPalette p, PlatformAuthorEarnings earnings) {
    final days = earnings.days;
    if (days.isEmpty) {
      return const AuthorNotice(
        icon: Icons.receipt_long_outlined,
        message: '本月暂无每日收益。',
      );
    }
    return AuthorPanel(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
      child: Column(
        children: [
          if (earnings.readingAvailable || earnings.interactionAvailable) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '每日收益趋势',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            const SizedBox(height: 12),
            _AuthorBarChart(
              values: [
                for (final day in days)
                  earnings.readingAvailable
                      ? day.reading.toDouble()
                      : earnings.interactionAvailable
                      ? day.interaction.toDouble()
                      : 0,
              ],
              color: p.accent,
              gridColor: p.hairline,
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: p.hairline),
          ],
          for (var i = 0; i < days.length; i++) ...[
            ListTile(
              title: Text(days[i].date),
              subtitle: Text(
                '阅读 ${earnings.readingAvailable ? '¥${_money(days[i].reading)}' : '—'} · '
                '互动 ${earnings.interactionAvailable ? '¥${_money(days[i].interaction)}' : '—'}',
              ),
              trailing: Text(
                earnings.available ? '¥${_money(days[i].total)}' : '—',
              ),
            ),
            if (i < days.length - 1) Divider(height: 1, color: p.hairline),
          ],
        ],
      ),
    );
  }

  String _money(num value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 2);
}

class _AuthorBarChart extends StatelessWidget {
  const _AuthorBarChart({
    required this.values,
    required this.color,
    required this.gridColor,
  });

  final List<double> values;
  final Color color;
  final Color gridColor;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 150,
    child: CustomPaint(
      painter: _AuthorBarChartPainter(
        values: values,
        color: color,
        gridColor: gridColor,
        textColor: AppPalette.of(context).inkTertiary,
      ),
    ),
  );
}

class _AuthorBarChartPainter extends CustomPainter {
  const _AuthorBarChartPainter({
    required this.values,
    required this.color,
    required this.gridColor,
    required this.textColor,
  });

  final List<double> values;
  final Color color;
  final Color gridColor;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 30.0;
    const rightPadding = 4.0;
    const top = 8.0;
    const bottomPadding = 8.0;
    final baseline = size.height - bottomPadding;
    final plotWidth = size.width - left - rightPadding;
    final plotHeight = baseline - top;
    final maxValue = values.fold<double>(
      0,
      (max, value) => value > max ? value : max,
    );
    final scale = maxValue <= 0 ? 1 : maxValue;
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final barPaint = Paint()..color = color;
    final textStyle = TextStyle(color: textColor, fontSize: 10);
    for (var line = 0; line <= 3; line++) {
      final y = top + plotHeight * line / 3;
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - rightPadding, y),
        gridPaint,
      );
      final label = TextPainter(
        text: TextSpan(
          text: '${(scale * (3 - line) / 3).round()}',
          style: textStyle,
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: left - 4);
      label.paint(canvas, Offset(0, y - label.height / 2));
    }
    if (values.isEmpty) return;
    final slot = plotWidth / values.length;
    final barWidth = (slot * .62).clamp(2.0, 18.0).toDouble();
    for (var index = 0; index < values.length; index++) {
      final barHeight = (values[index].clamp(0.0, scale) / scale) * plotHeight;
      if (barHeight <= 0) continue;
      final leftEdge = left + index * slot + (slot - barWidth) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(leftEdge, baseline - barHeight, barWidth, barHeight),
          const Radius.circular(3),
        ),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AuthorBarChartPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.color != color ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.textColor != textColor;
}
