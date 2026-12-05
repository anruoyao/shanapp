import 'package:flutter/material.dart';

/// 骨架屏灰块：放在 [SkeletonShimmer] 内部时带循环扫光。
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 12,
    this.radius = 4,
  });

  final double? width;
  final double height;
  final double radius;

  static Color baseColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF2A2D34)
      : const Color(0xFFECEEF1);

  static Color highlightColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF3C414C)
      : const Color(0xFFF9FAFC);

  @override
  Widget build(BuildContext context) {
    final base = baseColor(context);
    final animation = SkeletonShimmer.of(context);
    final decoration = BoxDecoration(
      color: base,
      borderRadius: BorderRadius.circular(radius),
    );
    if (animation == null) {
      return Container(width: width, height: height, decoration: decoration);
    }
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        // 高光带从左边缘扫到右边缘，循环播放。
        final v = animation.value * 2 - 1;
        return Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment(v - 1, 0),
              end: Alignment(v + 1, 0),
              colors: [
                base,
                highlightColor(context),
                base,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 骨架屏容器：为内部所有 [SkeletonBox] 提供同一个扫光动画。
class SkeletonShimmer extends StatefulWidget {
  const SkeletonShimmer({super.key, required this.child});

  final Widget child;

  static Animation<double>? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_ShimmerScope>()
      ?.animation;

  @override
  State<SkeletonShimmer> createState() => _SkeletonShimmerState();
}

class _SkeletonShimmerState extends State<SkeletonShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ShimmerScope(animation: _controller, child: widget.child);
  }
}

class _ShimmerScope extends InheritedWidget {
  const _ShimmerScope({required this.animation, required super.child});

  final Animation<double> animation;

  @override
  bool updateShouldNotify(_ShimmerScope oldWidget) =>
      animation != oldWidget.animation;
}
