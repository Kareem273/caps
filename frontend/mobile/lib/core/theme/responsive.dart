import 'package:flutter/material.dart';

/// Window-size responsive metrics derived dynamically from `MediaQuery.sizeOf(context)`.
class AppResponsive {
  final double width;
  final double height;

  const AppResponsive._(this.width, this.height);

  factory AppResponsive.of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return AppResponsive._(size.width, size.height);
  }

  double get scaleFactor => (width / 390.0).clamp(0.84, 1.32);

  bool get isCompact => width < 360;
  bool get isTablet => width >= 600;
  bool get isDesktop => width >= 900;

  double scaled(double base, {double? min, double? max}) {
    final value = base * scaleFactor;
    return value.clamp(min ?? base * 0.82, max ?? base * 1.32);
  }

  double get pageHorizontalPadding => (width * 0.048).clamp(14.0, 28.0);

  double get bottomNavClearance => scaled(104, min: 92, max: 122);
}

/// Constrains maximum content width cleanly on large windows while keeping centered alignment.
class ResponsiveBody extends StatelessWidget {
  final double maxWidth;
  final Widget child;

  const ResponsiveBody({
    super.key,
    this.maxWidth = 640,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
