import 'dart:math' as math;

import 'package:book/app_init.dart';
import 'package:book/platform/platform_activity.dart';
import 'package:book/route/routes.dart';
import 'package:book/service/firebase_bootstrap.dart';
import 'package:book/store/providers.dart';
import 'package:book/view/system/main_shell.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';

GetIt locator = GetIt.instance;

void main() => AppInit.init().then(
      (value) => runApp(const ProviderScope(child: MyApp())),
    );

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  @override
  void initState() {
    super.initState();
    // Cold-start: register the saved reader font with FontLoader + resolve path.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(colorModelProvider).ensureCurrentFontLoaded();
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = ref.watch(colorModelProvider);
    return MaterialApp(
      title: '山海书盟',
      home: const MainShell(),
      builder: (context, child) => BotToastInit()(
        context,
        Stack(
          clipBehavior: Clip.none,
          children: [
            ?child,
            const _LaunchSplash(),
          ],
        ),
      ),
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        scrollbars: false,
      ),
      navigatorObservers: [
        BotToastNavigatorObserver(),
        ...FirebaseBootstrap.navigatorObservers,
      ],
      onGenerateRoute: Routes.router.generator,
      theme: model.theme,
    );
  }
}

/// 启动页：纯白背景，书法 logo 渐显 → 停留 → 渐隐后进入首页。
class _LaunchSplash extends StatefulWidget {
  const _LaunchSplash();

  @override
  State<_LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends State<_LaunchSplash>
    with SingleTickerProviderStateMixin {
  static const double _aspect = 1677 / 952;

  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _scale;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _opacity = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.0,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 28,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 42),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 30,
      ),
    ]).animate(_controller);
    _scale = Tween<double>(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0, 0.5, curve: Curves.easeOutCubic),
      ),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _visible = false);
        PlatformActivity.instance.initialize();
      }
    });
    // 等首帧绘制后再开始，确保渐显从白色背景开始。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    var width = math.min(size.width * 0.78, 320.0);
    var height = width / _aspect;
    final maxHeight = size.height * 0.40;
    if (height > maxHeight) {
      height = maxHeight;
      width = height * _aspect;
    }
    return Positioned.fill(
      child: AbsorbPointer(
        child: ColoredBox(
          color: Colors.white,
          child: Center(
            child: FadeTransition(
              opacity: _opacity,
              child: ScaleTransition(
                scale: _scale,
                child: Image.asset(
                  'images/logo_shsm.png',
                  width: width,
                  height: height,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
