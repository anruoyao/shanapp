import 'package:book/common/app_colors.dart';
import 'package:book/platform/platform_api.dart';
import 'package:book/platform/platform_models.dart';
import 'package:book/view/book/platform_book_list_page.dart';
import 'package:book/view/system/activity_surface.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class PlatformRankPage extends StatefulWidget {
  const PlatformRankPage({
    this.title = '排行榜',
    this.initialType = 'sale',
    this.initialPeriod = 'week',
    this.channel = '',
    this.categoryId = 0,
    this.signedOnly = false,
    this.api,
    super.key,
  });

  final String title;
  final String initialType;
  final String initialPeriod;
  final String channel;
  final int categoryId;
  final bool signedOnly;
  final PlatformApi? api;

  @override
  State<PlatformRankPage> createState() => _PlatformRankPageState();
}

class _PlatformRankPageState extends State<PlatformRankPage> {
  static const _types = {
    'sale': ('畅销榜', '订阅'),
    'vote': ('推荐榜', '推荐票'),
    'urge': ('催更榜', '催更票'),
    'month': ('月票榜', '月票'),
    'tip': ('打赏榜', '金币'),
    'fav': ('收藏榜', '收藏'),
    'new': ('新书榜', '字'),
    'update': ('更新榜', ''),
  };
  static const _periods = {
    'day': '日榜',
    'week': '周榜',
    'month': '月榜',
    'all': '总榜',
  };
  static final _updateDate = DateFormat('MM-dd');

  late String _type = widget.initialType;
  late String _period = widget.initialPeriod;
  List<PlatformBook> _books = const [];
  String? _error;
  bool _loading = true;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({String? type, String? period}) async {
    final requestId = ++_requestId;
    setState(() {
      if (type != null || period != null) _books = const [];
      _type = type ?? _type;
      _period = period ?? _period;
      _error = null;
      _loading = true;
    });
    try {
      final books = await (widget.api ?? PlatformApi.instance).rank(
        type: _type,
        period: _period,
        channel: widget.channel,
        categoryId: widget.categoryId,
        signedOnly: widget.signedOnly,
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _books = books;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = error is PlatformApiException ? '$error' : '榜单加载失败';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) =>
      ActivitySurface.browse('rank', _rankScreen(context));

  Widget _rankScreen(BuildContext context) {
    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(backgroundColor: p.sheet, title: Text(widget.title)),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: p.sheet,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final entry in _types.entries)
                          _choice(p, entry.value.$1, _type == entry.key, () {
                            _load(type: entry.key);
                          }),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final entry in _periods.entries)
                          _choice(p, entry.value, _period == entry.key, () {
                            _load(period: entry.key);
                          }),
                      ],
                    ),
                    if (widget.signedOnly && _type == 'new')
                      Text('仅展示已签约作品', style: TextStyle(color: p.inkSecondary)),
                  ],
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                color: p.accent,
                backgroundColor: p.sheet,
                child: _buildResults(p),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _choice(
    AppPalette p,
    String label,
    bool selected,
    VoidCallback onSelect,
  ) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (value) {
      if (value) onSelect();
    },
    showCheckmark: false,
    backgroundColor: p.fill,
    selectedColor: p.accentSoft,
    side: BorderSide.none,
    labelStyle: TextStyle(color: selected ? p.accent : p.inkSecondary),
    visualDensity: VisualDensity.compact,
  );

  Widget _buildResults(AppPalette p) {
    const physics = AlwaysScrollableScrollPhysics();
    if (_books.isEmpty) {
      return ListView(
        physics: physics,
        children: [
          const SizedBox(height: 100),
          if (_loading)
            Center(child: CircularProgressIndicator(color: p.accent))
          else if (_error == null)
            Center(
              child: Text('暂无上榜作品', style: TextStyle(color: p.inkSecondary)),
            ),
          if (_error case final error?) _errorView(p, error),
        ],
      );
    }
    return ColoredBox(
      color: p.sheet,
      child: ListView.separated(
        key: ValueKey((_type, _period)),
        physics: physics,
        padding: EdgeInsets.zero,
        itemCount: _books.length + (_error == null ? 0 : 1),
        separatorBuilder: (_, _) => Divider(height: 1, color: p.hairline),
        itemBuilder: (context, index) {
          if (_error case final error? when index == 0) {
            return _errorView(p, error);
          }
          final bookIndex = index - (_error == null ? 0 : 1);
          final book = _books[bookIndex];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PlatformBookListRow(book: book, rank: bookIndex + 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(106, 0, 12, 10),
                child: Text(
                  _metric(book),
                  style: TextStyle(fontSize: 12, color: p.accent),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _errorView(AppPalette p, String error) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Column(
      children: [
        Text(
          error,
          textAlign: TextAlign.center,
          style: TextStyle(color: p.ink),
        ),
        TextButton(onPressed: _load, child: const Text('重试')),
      ],
    ),
  );

  String _metric(PlatformBook book) {
    if (_type == 'update') {
      final date = DateTime.tryParse(book.updateTime);
      return date == null ? '最近更新' : '${_updateDate.format(date)}更新';
    }
    final value = switch (_type) {
      'sale' => book.subscribeCount,
      'new' => book.words,
      _ => book.rankValue,
    };
    return '$value${_types[_type]?.$2 ?? ''}';
  }
}
