import 'package:book/platform/platform_activity.dart';
import 'package:flutter/material.dart';

/// Reports a rendered screen, not a route push, a rebuild, or a fetch. A menu,
/// dialog or pushed page can cover the reader without disposing its controller.
class ActivitySurface extends StatefulWidget {
  const ActivitySurface({
    super.key,
    required this.page,
    this.changes,
    this.activity,
    required this.child,
  });
  ActivitySurface.browse(String route, Widget screen, {super.key})
    : page = (() => (kind: route, id: 0)),
      changes = null,
      activity = null,
      child = screen;
  final ActivityPage? Function() page;
  final Listenable? changes;
  final PlatformActivity? activity;
  final Widget child;

  @override
  State<ActivitySurface> createState() => _ActivitySurfaceState();
}

class _ActivitySurfaceState extends State<ActivitySurface>
    with WidgetsBindingObserver {
  PlatformActivity get activity => widget.activity ?? PlatformActivity.instance;
  bool _visible = false;
  bool _queued = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.changes?.addListener(_sync);
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null) activity.foreground(state == AppLifecycleState.resumed);
  }

  @override
  void didUpdateWidget(ActivitySurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activity != widget.activity) {
      (oldWidget.activity ?? PlatformActivity.instance).hide(this);
    }
    if (oldWidget.changes != widget.changes) {
      oldWidget.changes?.removeListener(_sync);
      widget.changes?.addListener(_sync);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    activity.foreground(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed) _sync();
  }

  void _sync() {
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted) return;
      if (_visible) {
        activity.show(this, widget.page());
      } else {
        activity.hide(this);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    _visible =
        (ModalRoute.isCurrentOf(context) ?? false) &&
        TickerMode.valuesOf(context).enabled;
    _sync();
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => activity.touch(),
      onPointerMove: (_) => activity.touch(),
      onPointerSignal: (_) => activity.touch(),
      child: widget.child,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.changes?.removeListener(_sync);
    activity.hide(this);
    super.dispose();
  }
}
