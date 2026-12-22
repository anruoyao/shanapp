import 'package:book/common/pic_widget.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_author.dart';
import 'package:book/platform/platform_session.dart';
import 'package:book/view/person/author_studio_theme.dart';
import 'package:book/widgets/skeleton.dart';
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
  late DateTime _selectedDate;
  int _requestId = 0;

  bool get _isCurrent => mounted && widget.account == PlatformSession.account;

  @override
  void initState() {
    super.initState();
    PlatformSession.changes.addListener(_sessionChanged);
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selectedDate = DateTime(now.year, now.month, now.day);
    _load();
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (!mounted) return;
    _requestId++;
    setState(() {
      _calendar = null;
      _error = null;
      _busy = false;
    });
    if (_isCurrent) _load();
  }

  String get _monthValue =>
      '${_month.year.toString().padLeft(4, '0')}-${_month.month.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    if (_busy || !_isCurrent) return;
    final requestId = ++_requestId;
    final owner = widget.account;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.authorCalendar(
        widget.account,
        month: _monthValue,
      );
      if (_canCommit(requestId, owner)) setState(() => _calendar = result);
    } on PlatformApiException catch (error) {
      if (_canCommit(requestId, owner)) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (_canCommit(requestId, owner)) setState(() => _busy = false);
    }
  }

  bool _canCommit(int requestId, PlatformAccount owner) =>
      mounted &&
      requestId == _requestId &&
      widget.account == owner &&
      PlatformSession.account == owner;

  void _shiftMonth(int delta) {
    final next = DateTime(_month.year, _month.month + delta);
    if (next.isAfter(DateTime.now())) return;
    final now = DateTime.now();
    final lastDay = DateTime(next.year, next.month + 1, 0).day;
    final selectedDay = next.year == now.year && next.month == now.month
        ? now.day
        : lastDay;
    setState(() {
      _month = next;
      _selectedDate = DateTime(next.year, next.month, selectedDay);
      _calendar = null;
      _error = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    final calendar = _calendar;
    return AuthorStudioTheme(
      child: Scaffold(
        backgroundColor: p.background,
        appBar: AppBar(
          backgroundColor: p.surface,
          foregroundColor: p.ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: const Text('打卡日历'),
          actions: [
            IconButton(
              tooltip: '刷新',
              onPressed: _busy || !_isCurrent ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: !_isCurrent
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: _StudioNotice(
                    palette: p,
                    icon: Icons.lock_outline,
                    message: '登录账号已变更，请返回作者中心重新打开。',
                  ),
                )
              : RefreshIndicator(
                  color: p.accent,
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                        child: Row(
                          children: [
                            Icon(
                              Icons.edit_calendar_outlined,
                              color: p.calendarAccent,
                              size: 24,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '把每一次创作记下来',
                                    style: TextStyle(
                                      color: p.ink,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '每一笔创作，都留在自己的时间线上。',
                                    style: TextStyle(
                                      color: p.secondary,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(22),
                          ),
                        ),
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_error != null)
                              _StudioNotice(
                                palette: p,
                                icon: Icons.sync_problem_outlined,
                                message: _error!,
                                action: TextButton(
                                  onPressed: _busy ? null : _load,
                                  child: const Text('重新加载'),
                                ),
                              ),
                            if (_busy && calendar == null && _error == null)
                              const _CalendarLoadingSkeleton()
                            else if (calendar != null) ...[
                              _calendarMonthCard(p, calendar),
                              if (calendar.available) ...[
                                const SizedBox(height: 12),
                                _dayGrid(p, calendar),
                                const SizedBox(height: 10),
                                _selectedDayDetail(p, calendar),
                              ],
                            ] else if (!_busy && _error == null) ...[
                              _calendarMonthCard(p, null),
                              const SizedBox(height: 12),
                              _StudioNotice(
                                palette: p,
                                icon: Icons.calendar_month_outlined,
                                message: '本月还没有创作记录。',
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _calendarMonthCard(StudioPalette p, PlatformAuthorCalendar? calendar) {
    final available = calendar?.available == true;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
      decoration: BoxDecoration(
        color: p.inset,
        borderRadius: BorderRadius.circular(18),
      ),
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
                  calendar?.month.isNotEmpty == true
                      ? calendar!.month
                      : _monthValue,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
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
          const SizedBox(height: 6),
          if (available)
            Row(
              children: [
                _calendarStat(p, '${calendar!.writingDays}', '写作天数'),
                _calendarStat(p, '${calendar.totalChapters}', '新增章节'),
                _calendarStat(p, _compact(calendar.totalWords), '累计字数'),
              ],
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 17, color: p.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      calendar?.reason.trim().isNotEmpty == true
                          ? calendar!.reason
                          : '创作日历数据暂不可用。',
                      style: TextStyle(color: p.secondary, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _calendarStat(StudioPalette p, String value, String label) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: p.accent,
          ),
        ),
        const SizedBox(height: 3),
        Text(label, style: TextStyle(fontSize: 12, color: p.secondary)),
      ],
    ),
  );

  Widget _dayGrid(StudioPalette p, PlatformAuthorCalendar? calendar) {
    if (calendar == null) {
      return _StudioNotice(
        palette: p,
        icon: Icons.edit_calendar_outlined,
        message: '本月还没有创作记录。',
      );
    }
    if (!calendar.available) {
      return const SizedBox.shrink();
    }
    final byDate = <String, PlatformAuthorCalendarDay>{
      for (final day in calendar.days)
        if (day.date.length >= 10) day.date.substring(0, 10): day,
    };
    final first = DateTime(_month.year, _month.month);
    final leading = first.weekday % 7;
    final dayCount = DateTime(_month.year, _month.month + 1, 0).day;
    final cellCount = ((leading + dayCount + 6) ~/ 7) * 7;
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    const labels = <String>['日', '一', '二', '三', '四', '五', '六'];
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              for (final label in labels)
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: p.muted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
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
              final date = DateTime(_month.year, _month.month, dayNumber);
              final isFuture = date.isAfter(todayDate);
              final key =
                  '${_month.year.toString().padLeft(4, '0')}-'
                  '${_month.month.toString().padLeft(2, '0')}-'
                  '${dayNumber.toString().padLeft(2, '0')}';
              final day = byDate[key];
              final active = day != null && (day.words > 0 || day.chapters > 0);
              final selected = date == _selectedDate;
              return Semantics(
                button: !isFuture,
                selected: selected,
                label: '$dayNumber日',
                value: isFuture
                    ? '尚未到达，不可选择'
                    : day == null
                    ? '暂无创作记录'
                    : '${day.words}字，${day.chapters}章',
                child: Material(
                  color: selected ? p.softAccent : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: isFuture
                        ? null
                        : () => setState(() => _selectedDate = date),
                    borderRadius: BorderRadius.circular(12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$dayNumber',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: active || selected
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: isFuture
                                ? p.muted.withValues(alpha: .55)
                                : selected || active
                                ? p.accent
                                : p.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isFuture
                              ? ''
                              : day == null
                              ? '0'
                              : _compact(day.words),
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                          style: TextStyle(
                            fontSize: 11,
                            color: isFuture ? Colors.transparent : p.secondary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        SizedBox(
                          width: 7,
                          height: 7,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: active ? p.accent : Colors.transparent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _selectedDayDetail(StudioPalette p, PlatformAuthorCalendar calendar) {
    final key =
        '${_selectedDate.year.toString().padLeft(4, '0')}-'
        '${_selectedDate.month.toString().padLeft(2, '0')}-'
        '${_selectedDate.day.toString().padLeft(2, '0')}';
    PlatformAuthorCalendarDay? selected;
    for (final day in calendar.days) {
      if (day.date.length >= 10 && day.date.substring(0, 10) == key) {
        selected = day;
        break;
      }
    }
    final hasWriting =
        selected != null && (selected.words > 0 || selected.chapters > 0);
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.line),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: p.softAccent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.edit_calendar_outlined,
              color: p.accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  hasWriting
                      ? '新增 ${selected.chapters} 章 · ${_compact(selected.words)} 字'
                      : '这一天暂无写作记录',
                  style: TextStyle(color: p.secondary, fontSize: 12),
                ),
              ],
            ),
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

class _StudioNotice extends StatelessWidget {
  const _StudioNotice({
    required this.palette,
    required this.icon,
    required this.message,
    this.action,
  });

  final StudioPalette palette;
  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: palette.inset,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: palette.secondary, size: 19),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message, style: TextStyle(color: palette.secondary)),
              if (action != null) ...[const SizedBox(height: 8), action!],
            ],
          ),
        ),
      ],
    ),
  );
}

class _CalendarLoadingSkeleton extends StatelessWidget {
  const _CalendarLoadingSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
          decoration: BoxDecoration(
            color: StudioPalette.of(context).inset,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              const Row(
                children: [
                  SkeletonBox(width: 40, height: 40, radius: 20),
                  Spacer(),
                  SkeletonBox(width: 96, height: 20, radius: 10),
                  Spacer(),
                  SkeletonBox(width: 40, height: 40, radius: 20),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (var index = 0; index < 3; index++) ...[
                    if (index > 0) const SizedBox(width: 8),
                    const Expanded(
                      child: Column(
                        children: [
                          SkeletonBox(width: 44, height: 22, radius: 8),
                          SizedBox(height: 7),
                          SkeletonBox(width: 58, height: 12, radius: 6),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          decoration: BoxDecoration(
            color: StudioPalette.of(context).surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: StudioPalette.of(context).line),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  for (var index = 0; index < 7; index++) ...[
                    Expanded(
                      child: Center(
                        child: SkeletonBox(width: 13, height: 12, radius: 6),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 35,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 4,
                  childAspectRatio: .78,
                ),
                itemBuilder: (_, _) => const SkeletonBox(
                  width: double.infinity,
                  height: 46,
                  radius: 9,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _MetricsLoadingSkeleton extends StatelessWidget {
  const _MetricsLoadingSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonShimmer(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SkeletonBox(width: 110, height: 21, radius: 7),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var index = 0; index < 3; index++) ...[
              if (index > 0) const SizedBox(width: 8),
              const Expanded(child: SkeletonBox(height: 36, radius: 18)),
            ],
          ],
        ),
        const SizedBox(height: 18),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 9,
          crossAxisSpacing: 9,
          mainAxisExtent: 76,
          children: [
            for (var index = 0; index < 5; index++)
              const SkeletonBox(width: double.infinity, height: 76, radius: 13),
          ],
        ),
        const SizedBox(height: 14),
        const _SkeletonPanel(
          height: 204,
          children: [
            SkeletonBox(width: 102, height: 17, radius: 7),
            SizedBox(height: 18),
            SkeletonBox(width: double.infinity, height: 140, radius: 12),
          ],
        ),
        const SizedBox(height: 14),
        const _SkeletonPanel(
          height: 128,
          children: [
            SkeletonBox(width: 92, height: 16, radius: 7),
            SizedBox(height: 16),
            SkeletonBox(width: double.infinity, height: 26, radius: 9),
            SizedBox(height: 10),
            SkeletonBox(width: 160, height: 12, radius: 6),
          ],
        ),
      ],
    ),
  );
}

class _EarningsLoadingSkeleton extends StatelessWidget {
  const _EarningsLoadingSkeleton({required this.daily});

  final bool daily;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return SkeletonShimmer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: p.slateLight.withValues(alpha: .46),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const SkeletonBox(width: 104, height: 18, radius: 8),
                    const Spacer(),
                    SkeletonBox(width: daily ? 84 : 110, height: 18, radius: 8),
                  ],
                ),
                const SizedBox(height: 20),
                const SkeletonBox(width: 152, height: 33, radius: 10),
                const SizedBox(height: 22),
                Row(
                  children: [
                    const Expanded(child: SkeletonBox(height: 18, radius: 8)),
                    const SizedBox(width: 18),
                    const Expanded(child: SkeletonBox(height: 18, radius: 8)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const _SkeletonPanel(
            height: 236,
            children: [
              SkeletonBox(width: 105, height: 18, radius: 7),
              SizedBox(height: 16),
              SkeletonBox(width: double.infinity, height: 154, radius: 12),
              SizedBox(height: 13),
              SkeletonBox(width: 176, height: 12, radius: 6),
            ],
          ),
          const SizedBox(height: 14),
          const _SkeletonPanel(
            height: 100,
            children: [
              SkeletonBox(width: 96, height: 18, radius: 7),
              SizedBox(height: 16),
              SkeletonBox(width: double.infinity, height: 15, radius: 7),
            ],
          ),
          const SizedBox(height: 14),
          const _SkeletonPanel(
            height: 128,
            children: [
              SkeletonBox(width: 100, height: 18, radius: 7),
              SizedBox(height: 16),
              SkeletonBox(width: double.infinity, height: 39, radius: 10),
              SizedBox(height: 9),
              SkeletonBox(width: double.infinity, height: 39, radius: 10),
            ],
          ),
        ],
      ),
    );
  }
}

class _SkeletonPanel extends StatelessWidget {
  const _SkeletonPanel({required this.height, required this.children});

  final double height;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    return Container(
      height: height,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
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
  String? _chartMetric;
  int _requestGeneration = 0;

  bool get _isCurrent => mounted && widget.account == PlatformSession.account;

  @override
  void initState() {
    super.initState();
    PlatformSession.changes.addListener(_sessionChanged);
    _load();
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (!mounted) return;
    _requestGeneration++;
    setState(() {
      _metrics = null;
      _error = null;
      _busy = false;
    });
    if (_isCurrent) _load();
  }

  Future<void> _load() async {
    if (_busy || !_isCurrent) return;
    final generation = ++_requestGeneration;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // The server exposes a 30-day window; 14 days is a real, exact slice of
      // that daily series.  Other periods use the server's exact window.
      final result = await widget.api.authorMetrics(
        widget.account,
        widget.book.id,
        range: _range == '14d' ? '30d' : _range,
      );
      if (_isCurrent && generation == _requestGeneration) {
        setState(() => _metrics = result);
      }
    } on PlatformApiException catch (error) {
      if (_isCurrent && generation == _requestGeneration) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && generation == _requestGeneration) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    final metrics = _metrics;
    return AuthorStudioTheme(
      child: Scaffold(
        backgroundColor: p.slateDark,
        appBar: AppBar(
          backgroundColor: p.slateDark,
          foregroundColor: Colors.white,
          title: const Text('每日数据'),
          actions: [
            IconButton(
              tooltip: '刷新',
              onPressed: _busy || !_isCurrent ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: !_isCurrent
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: _StudioNotice(
                    palette: p,
                    icon: Icons.lock_outline,
                    message: '登录账号已变更，请返回作者中心重新打开。',
                  ),
                )
              : RefreshIndicator(
                  color: p.accent,
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    children: [
                      _StudioBookLead(
                        palette: p,
                        book: widget.book,
                        note: '数据周期：$_rangeLabel',
                      ),
                      _StudioSheet(
                        palette: p,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_metrics == null && _busy && _error == null)
                              const _MetricsLoadingSkeleton()
                            else ...[
                              if (_error != null) ...[
                                _StudioNotice(
                                  palette: p,
                                  icon: Icons.sync_problem_outlined,
                                  message: _error!,
                                  action: TextButton(
                                    onPressed: _busy ? null : _load,
                                    child: const Text('重新加载'),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                              Text(
                                '作品数据',
                                style: TextStyle(
                                  color: p.ink,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '订阅读者为每日去重后的人次合计，不代表周期内去重总人数。',
                                style: TextStyle(
                                  color: p.secondary,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 16),
                              SegmentedButton<String>(
                                segments: const [
                                  ButtonSegment(value: '7d', label: Text('7日')),
                                  ButtonSegment(
                                    value: '14d',
                                    label: Text('14日'),
                                  ),
                                  ButtonSegment(
                                    value: 'month',
                                    label: Text('本月'),
                                  ),
                                ],
                                selected: {_range},
                                onSelectionChanged: _busy
                                    ? null
                                    : (selection) {
                                        final next = selection.first;
                                        if (next == _range) return;
                                        setState(() {
                                          _range = next;
                                          _metrics = null;
                                          _error = null;
                                        });
                                        _load();
                                      },
                              ),
                              const SizedBox(height: 16),
                              if (metrics != null) ...[
                                if (_availabilityMessage(metrics)
                                    case final text?)
                                  _StudioNotice(
                                    palette: p,
                                    icon: Icons.info_outline,
                                    message: text,
                                  ),
                                if (_availabilityMessage(metrics) != null)
                                  const SizedBox(height: 12),
                                _metricsGrid(p, metrics),
                                const SizedBox(height: 14),
                                _metricsTrendCard(p, metrics),
                                const SizedBox(height: 14),
                                _metricsRollupCard(p, metrics),
                              ] else if (!_busy && _error == null)
                                _StudioNotice(
                                  palette: p,
                                  icon: Icons.insights_outlined,
                                  message: '暂无可呈现数据。',
                                ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _metricsGrid(StudioPalette p, PlatformAuthorMetrics metrics) {
    final points = _visiblePoints(metrics);
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      mainAxisExtent: 76,
      children: [
        _StudioMetricTile(
          palette: p,
          label: '订阅读者人次',
          value: _summaryValue(metrics, 'readers', points),
          available: _available(metrics, 'readers'),
          emphasized: true,
        ),
        _StudioMetricTile(
          palette: p,
          label: '访客人次',
          value: _summaryValue(metrics, 'visitors', points),
          available: _available(metrics, 'visitors'),
        ),
        _StudioMetricTile(
          palette: p,
          label: '评论次数',
          value: _summaryValue(metrics, 'comments', points),
          available: _available(metrics, 'comments'),
        ),
        _StudioMetricTile(
          palette: p,
          label: '收藏人数',
          value: metrics.summary.favorites,
          available: _available(metrics, 'favorites'),
        ),
        _StudioMetricTile(
          palette: p,
          label: '收益预估',
          value: '¥${_money(_summaryValue(metrics, 'revenue', points) as num)}',
          available: _available(metrics, 'revenue'),
        ),
      ],
    );
  }

  Widget _metricsTrendCard(StudioPalette p, PlatformAuthorMetrics metrics) {
    final points = _visiblePoints(metrics);
    final options = _chartOptions(metrics);
    if (points.isEmpty || options.isEmpty) {
      return _StudioCard(
        palette: p,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(p, '数据趋势'),
            const SizedBox(height: 10),
            Text('当前周期没有可绘制的日趋势数据。', style: TextStyle(color: p.muted)),
          ],
        ),
      );
    }
    final selected = options.contains(_chartMetric)
        ? _chartMetric!
        : options.first;
    final series = [
      _StudioChartSeries(
        label: _metricLabel(selected),
        color: p.accent,
        values: [for (final point in points) _pointValue(point, selected)],
      ),
    ];
    return _StudioCard(
      palette: p,
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _sectionTitle(p, '数据趋势')),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: selected,
                  isDense: true,
                  items: [
                    for (final key in options)
                      DropdownMenuItem(
                        value: key,
                        child: Text(_metricLabel(key)),
                      ),
                  ],
                  onChanged: (value) => setState(() => _chartMetric = value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _StudioTrendChart(
            labels: [for (final point in points) point.date],
            series: series,
            fractionDigits: _studioChartFractionDigits(series),
          ),
        ],
      ),
    );
  }

  Widget _metricsRollupCard(StudioPalette p, PlatformAuthorMetrics metrics) {
    final points = _visiblePoints(metrics).reversed.toList(growable: false);
    if (points.isEmpty) {
      return const SizedBox.shrink();
    }
    return _StudioCard(
      palette: p,
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        title: Text(
          '每日明细',
          style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${points.length} 天 · 仅展示当前周期',
          style: TextStyle(color: p.muted, fontSize: 12),
        ),
        children: [
          for (var i = 0; i < points.length; i++) ...[
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              title: Text(points[i].date),
              subtitle: Text(
                '订阅读者人次 ${_pointCount(metrics, 'readers', points[i].readers)}'
                ' · 访客 ${_pointCount(metrics, 'visitors', points[i].visitors)}'
                ' · 评论 ${_pointCount(metrics, 'comments', points[i].comments)}',
              ),
              trailing: Text(
                _available(metrics, 'revenue')
                    ? '¥${_money(points[i].revenue)}'
                    : '—',
                style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
              ),
            ),
            if (i < points.length - 1) Divider(height: 1, color: p.line),
          ],
        ],
      ),
    );
  }

  Widget _sectionTitle(StudioPalette p, String text) => Text(
    text,
    style: TextStyle(color: p.ink, fontSize: 16, fontWeight: FontWeight.w600),
  );

  List<PlatformAuthorMetricPoint> _visiblePoints(
    PlatformAuthorMetrics metrics,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = switch (_range) {
      '7d' => today.subtract(const Duration(days: 6)),
      '14d' => today.subtract(const Duration(days: 13)),
      'month' => DateTime(today.year, today.month),
      _ => today.subtract(const Duration(days: 6)),
    };
    return [
      for (final point in metrics.series)
        if (_parseDay(point.date) case final date?)
          if (!date.isBefore(first) && !date.isAfter(today)) point,
    ];
  }

  Object? _summaryValue(
    PlatformAuthorMetrics metrics,
    String key,
    List<PlatformAuthorMetricPoint> points,
  ) {
    if (_range != '14d') {
      return switch (key) {
        'readers' => metrics.summary.readers,
        'visitors' => metrics.summary.visitors,
        'comments' => metrics.summary.comments,
        'revenue' => metrics.summary.revenue,
        _ => null,
      };
    }
    return switch (key) {
      'readers' => points.fold<int>(0, (sum, point) => sum + point.readers),
      'visitors' => points.fold<int>(0, (sum, point) => sum + point.visitors),
      'comments' => points.fold<int>(0, (sum, point) => sum + point.comments),
      'revenue' => points.fold<num>(0, (sum, point) => sum + point.revenue),
      _ => null,
    };
  }

  List<String> _chartOptions(PlatformAuthorMetrics metrics) => [
    for (final key in const ['readers', 'visitors', 'comments', 'revenue'])
      if (_available(metrics, key)) key,
  ];

  double _pointValue(PlatformAuthorMetricPoint point, String key) =>
      switch (key) {
        'readers' => point.readers.toDouble(),
        'visitors' => point.visitors.toDouble(),
        'comments' => point.comments.toDouble(),
        'revenue' => point.revenue.toDouble(),
        _ => 0,
      };

  String _pointCount(PlatformAuthorMetrics metrics, String key, int value) =>
      _available(metrics, key) ? '$value' : '—';

  String _metricLabel(String key) => switch (key) {
    'readers' => '订阅读者人次',
    'visitors' => '访客人次',
    'comments' => '评论',
    'revenue' => '收益估算',
    _ => key,
  };

  String get _rangeLabel => switch (_range) {
    '7d' => '近 7 日（含今日）',
    '14d' => '近 14 日（含今日）',
    'month' => '本月（含今日）',
    _ => '当前周期',
  };

  bool _available(PlatformAuthorMetrics metrics, String key) {
    if (_range == '14d' && key == 'favorites') return false;
    return metrics.availability.containsKey(key)
        ? metrics.availability[key]!.available
        : metrics.available;
  }

  String? _availabilityMessage(PlatformAuthorMetrics metrics) {
    final reasons = <String>[];
    const labels = <String, String>{
      'readers': '订阅读者',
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
    if (_range == '14d' &&
        (metrics.availability['favorites']?.available ?? metrics.available)) {
      reasons.add('收藏：接口未提供每日收藏明细，无法精确拆分近 14 日。');
    }
    if (reasons.isEmpty &&
        !metrics.available &&
        metrics.reason.trim().isNotEmpty) {
      reasons.add(metrics.reason.trim());
    }
    return reasons.isEmpty ? null : reasons.join('\n');
  }

  DateTime? _parseDay(String value) =>
      value.length < 10 ? null : DateTime.tryParse(value.substring(0, 10));

  String _money(num value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 2);
}

enum AuthorEarningsMode { daily, monthly }

/// Earnings from the same monthly endpoint, presented as a daily or monthly
/// view without implying a payout or lifetime settlement total.
class AuthorEarningsPage extends StatefulWidget {
  const AuthorEarningsPage({
    super.key,
    required this.api,
    required this.account,
    required this.book,
    required this.month,
    this.mode = AuthorEarningsMode.monthly,
  });

  final PlatformApi api;
  final PlatformAccount account;
  final PlatformAuthorBook book;
  final String month;
  final AuthorEarningsMode mode;

  @override
  State<AuthorEarningsPage> createState() => _AuthorEarningsPageState();
}

class _AuthorEarningsPageState extends State<AuthorEarningsPage> {
  PlatformAuthorEarnings? _earnings;
  List<_EarningsMonthTrend> _monthlyTrend = const [];
  bool _busy = false;
  String? _error;
  late String _selectedMonth;
  int _dailyWindow = 7;
  int _requestGeneration = 0;

  bool get _isCurrent => mounted && widget.account == PlatformSession.account;
  bool get _isDaily => widget.mode == AuthorEarningsMode.daily;

  @override
  void initState() {
    super.initState();
    _selectedMonth = _normalizeMonth(widget.month);
    PlatformSession.changes.addListener(_sessionChanged);
    _load();
  }

  @override
  void dispose() {
    PlatformSession.changes.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (!mounted) return;
    _requestGeneration++;
    setState(() {
      _earnings = null;
      _monthlyTrend = const [];
      _error = null;
      _busy = false;
    });
    if (_isCurrent) _load();
  }

  Future<void> _load() async {
    if (_busy || !_isCurrent) return;
    final generation = ++_requestGeneration;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_isDaily) {
        final result = await widget.api.authorEarnings(
          widget.account,
          widget.book.id,
          month: _selectedMonth,
        );
        if (_isCurrent && generation == _requestGeneration) {
          setState(() => _earnings = result);
        }
      } else {
        final responses = await Future.wait([
          for (final month in _monthlyTrendMonths()) _loadMonth(month),
        ]);
        if (!_isCurrent || generation != _requestGeneration) return;
        final selected = responses.firstWhere(
          (response) => response.month == _selectedMonth,
        );
        final trend = <_EarningsMonthTrend>[
          for (final response in responses)
            if (response.data case final data?)
              if (data.available)
                _EarningsMonthTrend(
                  month: response.month,
                  total: _sum(
                    _monthDaysFor(data, response.month),
                    (day) => day.total,
                  ),
                ),
        ]..sort((left, right) => left.month.compareTo(right.month));
        setState(() {
          _earnings = selected.data;
          _monthlyTrend = trend;
          _error = selected.error;
        });
      }
    } on PlatformApiException catch (error) {
      if (_isCurrent && generation == _requestGeneration) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && generation == _requestGeneration) {
        setState(() => _busy = false);
      }
    }
  }

  Future<_EarningsMonthResponse> _loadMonth(String month) async {
    try {
      return _EarningsMonthResponse(
        month: month,
        data: await widget.api.authorEarnings(
          widget.account,
          widget.book.id,
          month: month,
        ),
      );
    } on PlatformApiException catch (error) {
      return _EarningsMonthResponse(
        month: month,
        error: month == _selectedMonth ? error.toString() : null,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = StudioPalette.of(context);
    final earnings = _earnings;
    final monthDays = _monthDays(earnings);
    final visibleDays = _isDaily ? _dailyDays(monthDays) : monthDays;
    return AuthorStudioTheme(
      child: Scaffold(
        backgroundColor: p.slateDark,
        appBar: AppBar(
          backgroundColor: p.slateDark,
          foregroundColor: Colors.white,
          title: Text(_isDaily ? '每日收益' : '每月稿费'),
          actions: [
            IconButton(
              tooltip: '刷新',
              onPressed: _busy || !_isCurrent ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: !_isCurrent
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: _StudioNotice(
                    palette: p,
                    icon: Icons.lock_outline,
                    message: '登录账号已变更，请返回作者中心重新打开。',
                  ),
                )
              : RefreshIndicator(
                  color: p.accent,
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    children: [
                      if (_busy &&
                          earnings == null &&
                          (_isDaily || _monthlyTrend.isEmpty))
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                          child: _EarningsLoadingSkeleton(daily: _isDaily),
                        )
                      else ...[
                        _StudioBookLead(
                          palette: p,
                          book: widget.book,
                          note: _isDaily
                              ? '每日估算 · ${_monthLabel(_selectedMonth)}'
                              : '按流水估算 · ${_monthLabel(_selectedMonth)}',
                        ),
                        if (!_isDaily)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                            child: _earningsOverview(
                              p,
                              earnings,
                              monthDays,
                              visibleDays,
                            ),
                          ),
                        _StudioSheet(
                          palette: p,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_error != null) ...[
                                _StudioNotice(
                                  palette: p,
                                  icon: Icons.sync_problem_outlined,
                                  message: _error!,
                                  action: TextButton(
                                    onPressed: _busy ? null : _load,
                                    child: const Text('重新加载'),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                              if (_isDaily)
                                _earningsOverview(
                                  p,
                                  earnings,
                                  monthDays,
                                  visibleDays,
                                ),
                              if (_isDaily) const SizedBox(height: 14),
                              if (earnings != null ||
                                  (!_isDaily && _monthlyTrend.isNotEmpty)) ...[
                                if (_isDaily) const SizedBox(height: 14),
                                _earningsChart(p, earnings, visibleDays),
                                if (earnings != null) ...[
                                  const SizedBox(height: 14),
                                  _earningsComposition(p, earnings, monthDays),
                                  const SizedBox(height: 14),
                                  _earningsRollup(p, earnings, visibleDays),
                                ],
                                const SizedBox(height: 12),
                                Text(
                                  '按平台可用流水估算，并非正式结算或实际打款金额。',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: p.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ] else if (!_busy && _error == null) ...[
                                const SizedBox(height: 14),
                                _StudioNotice(
                                  palette: p,
                                  icon: Icons.account_balance_wallet_outlined,
                                  message: '暂无可呈现数据。',
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _earningsOverview(
    StudioPalette p,
    PlatformAuthorEarnings? earnings,
    List<PlatformAuthorEarningsDay> monthDays,
    List<PlatformAuthorEarningsDay> visibleDays,
  ) {
    final monthTotal = _sum(monthDays, (day) => day.total);
    final lastDay = visibleDays.isEmpty ? null : visibleDays.last;
    final totalAvailable = earnings?.available == true;
    final readingAvailable = earnings?.readingAvailable == true;
    final interactionAvailable = earnings?.interactionAvailable == true;
    final background = p.slateLight.withValues(alpha: p.isDark ? .34 : .52);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _isDaily ? '收益概览' : '稿费概览',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                enabled: !_busy,
                tooltip: '选择月份',
                initialValue: _selectedMonth,
                onSelected: (month) {
                  if (month == _selectedMonth) return;
                  setState(() {
                    _selectedMonth = month;
                    _earnings = null;
                    _monthlyTrend = const [];
                    _error = null;
                  });
                  _load();
                },
                itemBuilder: (_) => [
                  for (final month in _recentMonths())
                    PopupMenuItem(
                      value: month,
                      child: Text(_monthLabel(month)),
                    ),
                ],
                child: Semantics(
                  button: true,
                  label: '选择统计月份，当前${_monthLabel(_selectedMonth)}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Text(
                          _monthLabel(_selectedMonth),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Icon(
                          Icons.keyboard_arrow_down,
                          color: Colors.white,
                          size: 19,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_isDaily && earnings != null) ...[
            const SizedBox(height: 8),
            Text(
              lastDay == null ? '周期末日' : '周期末日 · ${lastDay.date}',
              style: TextStyle(color: Colors.white.withValues(alpha: .78)),
            ),
          ] else ...[
            const SizedBox(height: 12),
            Text(
              _isCurrentMonth ? '本月稿费' : '所选月份稿费',
              style: TextStyle(color: Colors.white.withValues(alpha: .82)),
            ),
          ],
          const SizedBox(height: 5),
          Text(
            earnings == null
                ? '—'
                : _isDaily
                ? (lastDay == null || !totalAvailable
                      ? '—'
                      : '¥${_money(lastDay.total)}')
                : (!totalAvailable ? '—' : '¥${_money(monthTotal)}'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 29,
              height: 1.15,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (_isDaily) ...[
            const SizedBox(height: 15),
            Row(
              children: [
                Expanded(
                  child: _overviewStat(
                    p,
                    _isCurrentMonth ? '本月累计' : '所选月累计',
                    earnings == null || !totalAvailable
                        ? '—'
                        : '¥${_money(monthTotal)}',
                  ),
                ),
                Expanded(
                  child: _overviewStat(
                    p,
                    switch (_dailyWindow) {
                      7 => '近 7 日合计',
                      14 => '近 14 日合计',
                      _ => '所选月合计',
                    },
                    earnings == null || !totalAvailable
                        ? '—'
                        : '¥${_money(_sum(visibleDays, (day) => day.total))}',
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 17),
            Divider(color: Colors.white.withValues(alpha: .24), height: 1),
            const SizedBox(height: 13),
            Row(
              children: [
                Expanded(
                  child: _overviewStat(
                    p,
                    '阅读收益',
                    earnings == null || !readingAvailable
                        ? '—'
                        : '¥${_money(_sum(monthDays, (day) => day.reading))}',
                  ),
                ),
                Expanded(
                  child: _overviewStat(
                    p,
                    '互动收益',
                    earnings == null || !interactionAvailable
                        ? '—'
                        : '¥${_money(_sum(monthDays, (day) => day.interaction))}',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _overviewStat(StudioPalette p, String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        label,
        style: TextStyle(
          color: Colors.white.withValues(alpha: .78),
          fontSize: 12,
        ),
      ),
    ],
  );

  Widget _earningsChart(
    StudioPalette p,
    PlatformAuthorEarnings? earnings,
    List<PlatformAuthorEarningsDay> visibleDays,
  ) {
    if (!_isDaily) return _monthlyTrendChart(p);
    if (earnings == null) return const SizedBox.shrink();
    final series = <_StudioChartSeries>[
      if (earnings.readingAvailable)
        _StudioChartSeries(
          label: '阅读收益',
          color: p.accent,
          values: [for (final day in visibleDays) day.reading.toDouble()],
        ),
      if (earnings.interactionAvailable)
        _StudioChartSeries(
          label: '互动收益',
          color: p.slateLight,
          values: [for (final day in visibleDays) day.interaction.toDouble()],
        ),
    ];
    return _StudioCard(
      palette: p,
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle(p, '收益趋势'),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 7, label: Text('7日')),
              ButtonSegment(value: 14, label: Text('14日')),
              ButtonSegment(value: 0, label: Text('本月')),
            ],
            selected: {_dailyWindow},
            onSelectionChanged: (selection) {
              setState(() => _dailyWindow = selection.first);
            },
          ),
          if (series.isEmpty || visibleDays.isEmpty) ...[
            const SizedBox(height: 14),
            Text('当前范围没有可绘制的收益流水。', style: TextStyle(color: p.muted)),
          ] else ...[
            const SizedBox(height: 8),
            _StudioTrendChart(
              labels: [for (final day in visibleDays) day.date],
              series: series,
              fractionDigits: _studioChartFractionDigits(series),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 18,
              runSpacing: 6,
              children: [
                for (final item in series)
                  _StudioLegend(label: item.label, color: item.color),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _monthlyTrendChart(StudioPalette p) {
    final series = [
      _StudioChartSeries(
        label: '月度稿费估算',
        color: p.accent,
        values: [for (final item in _monthlyTrend) item.total.toDouble()],
      ),
    ];
    return _StudioCard(
      palette: p,
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle(p, '稿费情况'),
          const SizedBox(height: 4),
          Text(
            '近 7 月估算趋势 · 仅展示阅读与互动流水均可用的月份',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
          if (_monthlyTrend.isEmpty) ...[
            const SizedBox(height: 14),
            Text(
              '近 7 月没有完整可用的月度流水，暂无法绘制总额趋势。',
              style: TextStyle(color: p.muted),
            ),
          ] else ...[
            const SizedBox(height: 8),
            _StudioTrendChart(
              labels: [for (final item in _monthlyTrend) item.month],
              series: series,
              fractionDigits: _studioChartFractionDigits(series),
            ),
            const SizedBox(height: 8),
            _StudioLegend(label: '月度稿费估算', color: p.accent),
          ],
        ],
      ),
    );
  }

  Widget _earningsComposition(
    StudioPalette p,
    PlatformAuthorEarnings earnings,
    List<PlatformAuthorEarningsDay> monthDays,
  ) {
    final reading = _sum(monthDays, (day) => day.reading);
    final interaction = _sum(monthDays, (day) => day.interaction);
    final bothAvailable =
        earnings.readingAvailable && earnings.interactionAvailable;
    final monthTotal = bothAvailable ? reading + interaction : 0;
    final showShare = bothAvailable && monthTotal > 0;
    return _StudioCard(
      palette: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle(p, '稿费构成'),
          const SizedBox(height: 15),
          if (!earnings.readingAvailable && !earnings.interactionAvailable)
            Text('暂无可用的稿费构成数据。', style: TextStyle(color: p.muted))
          else ...[
            if (showShare)
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 8,
                  child: Row(
                    children: [
                      if (reading > 0)
                        Expanded(
                          flex: (reading / monthTotal * 1000).round().clamp(
                            1,
                            1000,
                          ),
                          child: ColoredBox(color: p.accent),
                        ),
                      if (interaction > 0)
                        Expanded(
                          flex: (interaction / monthTotal * 1000).round().clamp(
                            1,
                            1000,
                          ),
                          child: ColoredBox(color: p.slateLight),
                        ),
                    ],
                  ),
                ),
              ),
            if (showShare) const SizedBox(height: 14),
            _compositionRow(
              p,
              label: '阅读收益',
              value: earnings.readingAvailable ? '¥${_money(reading)}' : '—',
              color: p.accent,
            ),
            const SizedBox(height: 10),
            _compositionRow(
              p,
              label: '互动收益',
              value: earnings.interactionAvailable
                  ? '¥${_money(interaction)}'
                  : '—',
              color: p.slateLight,
            ),
            if (!bothAvailable) ...[
              const SizedBox(height: 12),
              Text(
                '缺少的流水类别不会按 ¥0 计入合计。',
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _compositionRow(
    StudioPalette p, {
    required String label,
    required String value,
    required Color color,
  }) => Row(
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(label, style: TextStyle(color: p.secondary)),
      ),
      Text(
        value,
        style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
      ),
    ],
  );

  Widget _earningsRollup(
    StudioPalette p,
    PlatformAuthorEarnings earnings,
    List<PlatformAuthorEarningsDay> visibleDays,
  ) {
    if (visibleDays.isEmpty) {
      return _StudioCard(
        palette: p,
        child: Text('所选时间段暂无每日记录。', style: TextStyle(color: p.muted)),
      );
    }
    final days = visibleDays.reversed.toList(growable: false);
    return _StudioCard(
      palette: p,
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        title: Text(
          '每日明细',
          style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${days.length} 天 · ${_isDaily ? _dailyRangeLabel : _monthLabel(_selectedMonth)}',
          style: TextStyle(color: p.muted, fontSize: 12),
        ),
        children: [
          for (var i = 0; i < days.length; i++) ...[
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              title: Text(days[i].date),
              subtitle: Text(
                '阅读 ${earnings.readingAvailable ? '¥${_money(days[i].reading)}' : '—'}'
                ' · 互动 ${earnings.interactionAvailable ? '¥${_money(days[i].interaction)}' : '—'}',
              ),
              trailing: Text(
                earnings.available ? '¥${_money(days[i].total)}' : '—',
                style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
              ),
            ),
            if (i < days.length - 1) Divider(height: 1, color: p.line),
          ],
        ],
      ),
    );
  }

  List<PlatformAuthorEarningsDay> _monthDays(PlatformAuthorEarnings? earnings) {
    if (earnings == null) return const [];
    return _monthDaysFor(earnings, _selectedMonth);
  }

  List<PlatformAuthorEarningsDay> _monthDaysFor(
    PlatformAuthorEarnings earnings,
    String monthValue,
  ) {
    final month = _monthStart(monthValue);
    if (month == null) return const [];
    final now = DateTime.now();
    final isCurrent = monthValue == _monthValue(DateTime.now());
    final lastAllowed = isCurrent
        ? DateTime(now.year, now.month, now.day)
        : DateTime(month.year, month.month + 1, 0);
    return [
      for (final day in earnings.days)
        if (_parseDay(day.date) case final date?)
          if (!date.isBefore(month) && !date.isAfter(lastAllowed)) day,
    ];
  }

  List<PlatformAuthorEarningsDay> _dailyDays(
    List<PlatformAuthorEarningsDay> monthDays,
  ) {
    if (!_isDaily || _dailyWindow == 0 || monthDays.isEmpty) return monthDays;
    final lastDate = _parseDay(monthDays.last.date);
    if (lastDate == null) return monthDays;
    final start = lastDate.subtract(Duration(days: _dailyWindow - 1));
    return [
      for (final day in monthDays)
        if (_parseDay(day.date) case final date?)
          if (!date.isBefore(start)) day,
    ];
  }

  List<String> _recentMonths() {
    final now = DateTime.now();
    final values = <String>[
      for (var delta = 0; delta < 12; delta++)
        _monthValue(DateTime(now.year, now.month - delta)),
    ];
    if (!values.contains(_selectedMonth)) values.add(_selectedMonth);
    return values;
  }

  List<String> _monthlyTrendMonths() {
    final selected = _monthStart(_selectedMonth);
    if (selected == null) return [_selectedMonth];
    return [
      for (var offset = 0; offset < 7; offset++)
        _monthValue(DateTime(selected.year, selected.month - offset)),
    ];
  }

  bool get _isCurrentMonth => _selectedMonth == _monthValue(DateTime.now());

  String get _dailyRangeLabel => switch (_dailyWindow) {
    7 => '近 7 日',
    14 => '近 14 日',
    _ => '所选月',
  };

  String _normalizeMonth(String value) {
    final parsed = _monthStart(value);
    final now = DateTime.now();
    final current = DateTime(now.year, now.month);
    return parsed == null || parsed.isAfter(current)
        ? _monthValue(current)
        : _monthValue(parsed);
  }

  DateTime? _monthStart(String value) {
    if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(value)) return null;
    return DateTime.tryParse('$value-01');
  }

  DateTime? _parseDay(String value) =>
      value.length < 10 ? null : DateTime.tryParse(value.substring(0, 10));

  String _monthLabel(String value) {
    final month = _monthStart(value);
    if (month == null) return value;
    return '${month.year}年${month.month}月';
  }

  String _monthValue(DateTime month) =>
      '${month.year.toString().padLeft(4, '0')}-'
      '${month.month.toString().padLeft(2, '0')}';

  num _sum(
    List<PlatformAuthorEarningsDay> days,
    num Function(PlatformAuthorEarningsDay) value,
  ) => days.fold<num>(0, (total, day) => total + value(day));

  String _money(num value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 2);

  Widget _sectionTitle(StudioPalette p, String text) => Text(
    text,
    style: TextStyle(color: p.ink, fontSize: 16, fontWeight: FontWeight.w600),
  );
}

class _StudioBookLead extends StatelessWidget {
  const _StudioBookLead({
    required this.palette,
    required this.book,
    required this.note,
  });

  final StudioPalette palette;
  final PlatformAuthorBook book;
  final String note;

  @override
  Widget build(BuildContext context) => Container(
    color: palette.slateDark,
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
    child: Row(
      children: [
        PicWidget(book.cover, width: 48, height: 66, radius: 7),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                book.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                '${book.statusLabel} · ${book.chapterCount} 章 · ${book.wordCount} 字',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .78),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                note,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .78),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _EarningsMonthResponse {
  const _EarningsMonthResponse({required this.month, this.data, this.error});

  final String month;
  final PlatformAuthorEarnings? data;
  final String? error;
}

class _EarningsMonthTrend {
  const _EarningsMonthTrend({required this.month, required this.total});

  final String month;
  final num total;
}

class _StudioSheet extends StatelessWidget {
  const _StudioSheet({required this.palette, required this.child});

  final StudioPalette palette;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: palette.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
    ),
    padding: const EdgeInsets.fromLTRB(18, 22, 18, 30),
    child: child,
  );
}

class _StudioCard extends StatelessWidget {
  const _StudioCard({
    required this.palette,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final StudioPalette palette;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: palette.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: palette.line),
    ),
    child: child,
  );
}

class _StudioMetricTile extends StatelessWidget {
  const _StudioMetricTile({
    required this.palette,
    required this.label,
    required this.value,
    required this.available,
    this.emphasized = false,
  });

  final StudioPalette palette;
  final String label;
  final Object? value;
  final bool available;
  final bool emphasized;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: emphasized
          ? palette.accent.withValues(alpha: palette.isDark ? .12 : .09)
          : palette.inset,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          available ? '$value' : '—',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: emphasized ? palette.accent : palette.ink,
            fontSize: 19,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: palette.secondary, fontSize: 12),
        ),
      ],
    ),
  );
}

class _StudioChartSeries {
  const _StudioChartSeries({
    required this.label,
    required this.color,
    required this.values,
  });

  final String label;
  final Color color;
  final List<double> values;
}

class _StudioLegend extends StatelessWidget {
  const _StudioLegend({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: TextStyle(
          color: StudioPalette.of(context).secondary,
          fontSize: 12,
        ),
      ),
    ],
  );
}

class _StudioTrendChart extends StatelessWidget {
  const _StudioTrendChart({
    required this.labels,
    required this.series,
    this.fractionDigits = 0,
  });

  final List<String> labels;
  final List<_StudioChartSeries> series;
  final int fractionDigits;

  @override
  Widget build(BuildContext context) {
    final summary = series
        .map((item) => '${item.label}: ${item.values.length} 个日值')
        .join('，');
    return Semantics(
      label: '每日趋势图。$summary',
      child: SizedBox(
        width: double.infinity,
        height: 190,
        child: CustomPaint(
          painter: _StudioTrendPainter(
            labels: labels,
            series: series,
            gridColor: StudioPalette.of(context).line,
            textColor: StudioPalette.of(context).muted,
            fractionDigits: fractionDigits,
          ),
        ),
      ),
    );
  }
}

int _studioChartFractionDigits(List<_StudioChartSeries> series) {
  var maximum = 0.0;
  for (final line in series) {
    for (final value in line.values) {
      if (value.isFinite && value > maximum) maximum = value;
    }
  }
  return maximum > 0 && maximum < 10 ? 2 : 0;
}

class _StudioTrendPainter extends CustomPainter {
  const _StudioTrendPainter({
    required this.labels,
    required this.series,
    required this.gridColor,
    required this.textColor,
    required this.fractionDigits,
  });

  final List<String> labels;
  final List<_StudioChartSeries> series;
  final Color gridColor;
  final Color textColor;
  final int fractionDigits;

  @override
  void paint(Canvas canvas, Size size) {
    if (labels.isEmpty) return;
    const left = 42.0;
    const right = 6.0;
    const top = 8.0;
    const bottom = 25.0;
    final width = (size.width - left - right).clamp(1.0, size.width);
    final height = size.height - top - bottom;
    var maximum = 0.0;
    for (final line in series) {
      for (final value in line.values) {
        if (value.isFinite && value > maximum) maximum = value;
      }
    }
    final scale = maximum <= 0 ? 1.0 : maximum;
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final axisText = TextStyle(color: textColor, fontSize: 10);
    for (var index = 0; index <= 3; index++) {
      final y = top + height * index / 3;
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        gridPaint,
      );
      final label = TextPainter(
        text: TextSpan(
          text: (scale * (3 - index) / 3).toStringAsFixed(fractionDigits),
          style: axisText,
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: left - 5);
      label.paint(canvas, Offset(0, y - label.height / 2));
    }
    double xAt(int index) => labels.length == 1
        ? left + width / 2
        : left + width * index / (labels.length - 1);
    for (final line in series) {
      if (line.values.isEmpty) continue;
      final length = line.values.length < labels.length
          ? line.values.length
          : labels.length;
      if (length == 0) continue;
      final points = [
        for (var index = 0; index < length; index++)
          Offset(
            xAt(index),
            top + height * (1 - line.values[index].clamp(0, scale) / scale),
          ),
      ];
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var index = 1; index < points.length; index++) {
        path.lineTo(points[index].dx, points[index].dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = line.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.1
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      final dotPaint = Paint()..color = line.color;
      for (final point in points) {
        canvas.drawCircle(point, labels.length > 14 ? 2.1 : 2.8, dotPaint);
      }
    }
    final indices =
        labels.length <= 7
              ? List<int>.generate(labels.length, (index) => index)
              : <int>{0, labels.length ~/ 2, labels.length - 1}.toList()
          ..sort();
    for (final index in indices) {
      final raw = labels[index];
      final textValue = raw.length >= 10
          ? raw.substring(5, 10)
          : raw.length >= 7
          ? '${raw.substring(5, 7)}月'
          : raw;
      final text = TextPainter(
        text: TextSpan(text: textValue, style: axisText),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (xAt(index) - text.width / 2).clamp(
        left,
        size.width - right - text.width,
      );
      text.paint(canvas, Offset(x, size.height - text.height));
    }
  }

  @override
  bool shouldRepaint(covariant _StudioTrendPainter oldDelegate) =>
      oldDelegate.labels != labels ||
      oldDelegate.series != series ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.textColor != textColor ||
      oldDelegate.fractionDigits != fractionDigits;
}
