import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:yalla_match/core/theme/responsive.dart';

class LiquidGlassNavItem {
  final IconData icon;
  final String label;

  const LiquidGlassNavItem({required this.icon, required this.label});
}

/// Floating fluid Liquid Glass bottom dock with viscous spring squash-and-stretch and lens refraction.
class LiquidGlassNavBar extends StatefulWidget {
  final List<LiquidGlassNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  const LiquidGlassNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  @override
  State<LiquidGlassNavBar> createState() => _LiquidGlassNavBarState();
}

class _LiquidGlassNavBarState extends State<LiquidGlassNavBar>
    with SingleTickerProviderStateMixin {
  static double? _sharedPillPosition;
  static int _activeOwnerToken = 0;

  static const SpringDescription _liquidSpring = SpringDescription(
    mass: 0.95,
    stiffness: 250,
    damping: 19,
  );

  late final AnimationController _pillController;
  late final int _ownerToken;
  int _visualTargetIndex = 0;
  bool _isDragging = false;
  double _dragVelocity = 0.0;

  @override
  void initState() {
    super.initState();
    _ownerToken = ++_activeOwnerToken;
    _visualTargetIndex = widget.currentIndex;

    final startPos = _sharedPillPosition ?? widget.currentIndex.toDouble();
    _pillController = AnimationController.unbounded(
      value: startPos,
      vsync: this,
    );
    _pillController.addListener(() {
      if (_ownerToken == _activeOwnerToken) {
        _sharedPillPosition = _pillController.value;
      }
      if (mounted) {
        setState(() {});
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if ((_pillController.value - widget.currentIndex.toDouble()).abs() > 0.001) {
        _springTo(widget.currentIndex);
      }
    });
  }

  @override
  void didUpdateWidget(covariant LiquidGlassNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != oldWidget.currentIndex && !_isDragging) {
      _visualTargetIndex = widget.currentIndex;
      _springTo(widget.currentIndex);
    }
  }

  @override
  void dispose() {
    _pillController.dispose();
    super.dispose();
  }

  void _springTo(int targetIndex, {double velocity = 0}) {
    final target = targetIndex.toDouble();
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      _pillController.value = target;
      return;
    }
    _pillController.animateWith(
      SpringSimulation(_liquidSpring, _pillController.value, target, velocity),
    );
  }

  void _handleTap(int index) {
    if (index == widget.currentIndex) return;
    _visualTargetIndex = index;
    _springTo(index);
    widget.onTap(index);
  }

  void _handleDragUpdate(DragUpdateDetails details, double slotWidth) {
    if (slotWidth <= 0 || widget.items.isEmpty) return;
    final deltaSlots = details.delta.dx / slotWidth;
    final maxIdx = (widget.items.length - 1).toDouble();
    setState(() {
      _isDragging = true;
      _dragVelocity = (_dragVelocity * 0.65) + (deltaSlots.abs() * 14.0 * 0.35);
      _pillController.value = (_pillController.value + deltaSlots).clamp(0.0, maxIdx);
      _visualTargetIndex = _pillController.value.round().clamp(0, widget.items.length - 1);
    });
  }

  void _handleDragEnd(DragEndDetails details, double slotWidth) {
    if (!_isDragging) return;
    final velocitySlots =
        slotWidth > 0 ? details.velocity.pixelsPerSecond.dx / slotWidth : 0.0;
    final projected = (_pillController.value + velocitySlots * 0.075)
        .round()
        .clamp(0, widget.items.length - 1);
    setState(() {
      _isDragging = false;
      _dragVelocity = 0.0;
      _visualTargetIndex = projected;
    });
    _springTo(projected, velocity: velocitySlots);
    if (projected != widget.currentIndex) {
      widget.onTap(projected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final labelDirection = Directionality.of(context);
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final dockHeight = r.scaled(60, min: 54, max: 68);
    final iconSize = r.scaled(20, min: 18, max: 22);
    final labelSize = r.scaled(10, min: 9, max: 11.5);
    final dockPad = r.scaled(6, min: 5, max: 7);

    final activeSpeed = _isDragging ? _dragVelocity : _pillController.velocity.abs();
    final liquidStretch = reduceMotion ? 0.0 : (activeSpeed * 0.042).clamp(0.0, 0.22);
    final dropletScale = _isDragging ? 1.06 : (1.0 + liquidStretch * 0.14);

    return Directionality(
      textDirection: TextDirection.ltr,
      child: SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          (r.width * 0.04).clamp(12.0, 22.0),
          0,
          (r.width * 0.04).clamp(12.0, 22.0),
          r.scaled(14, min: 10, max: 18),
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 384),
            child: AnimatedScale(
              scale: _isDragging ? 1.022 : 1.0,
              duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              child: Container(
                height: dockHeight,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9999),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.64),
                      blurRadius: 32,
                      spreadRadius: -6,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9999),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 3.6, sigmaY: 3.6),
                    child: CustomPaint(
                      foregroundPainter: const BeveledGlassRimPainter(
                        topRimColor: Color(0x1AFFFFFF),
                        leftRimColor: Color(0x10FFFFFF),
                        rightRimColor: Color(0x4D000000),
                        bottomRimColor: Color(0x78000000),
                      ),
                      child: Container(
                        padding: EdgeInsets.all(dockPad),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(9999),
                          gradient: LinearGradient(
                            begin: const Alignment(-0.82, -0.57),
                            end: const Alignment(0.82, 0.57),
                            colors: [
                              Colors.white.withValues(alpha: 0.045),
                              Colors.black.withValues(alpha: 0.13),
                            ],
                          ),
                        ),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final count = widget.items.length;
                            final slotWidth = count > 0 ? constraints.maxWidth / count : 0.0;
                            final clampedPos = _pillController.value
                                .clamp(0.0, (count - 1).clamp(0, count).toDouble());
                            final pillLeft = slotWidth * clampedPos;

                            return GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              onHorizontalDragUpdate: (d) =>
                                  _handleDragUpdate(d, slotWidth),
                              onHorizontalDragEnd: (d) =>
                                  _handleDragEnd(d, slotWidth),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  if (count > 0)
                                    Positioned(
                                      left: pillLeft,
                                      top: 0,
                                      bottom: 0,
                                      width: slotWidth,
                                      child: IgnorePointer(
                                        child: Transform(
                                          alignment: Alignment.center,
                                          transform: Matrix4.diagonal3Values(
                                            (1.0 + liquidStretch) * dropletScale,
                                            (1.0 - liquidStretch * 0.28) * dropletScale,
                                            1.0,
                                          ),
                                          child: const _LiquidLensPill(),
                                        ),
                                      ),
                                    ),
                                  Row(
                                    children: List.generate(count, (index) {
                                      final item = widget.items[index];
                                      final proximity =
                                          (1.0 - (index - clampedPos).abs()).clamp(0.0, 1.0);
                                      final selected = index == _visualTargetIndex;
                                      final iconColor = Color.lerp(
                                        Colors.white.withValues(alpha: 0.58),
                                        Colors.white,
                                        proximity,
                                      )!;

                                      return Expanded(
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () => _handleTap(index),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                              vertical: 2,
                                            ),
                                            child: Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Transform.scale(
                                                  scale: reduceMotion
                                                      ? 1.0
                                                      : (1.0 + proximity * 0.14),
                                                  child: Icon(
                                                    item.icon,
                                                    size: iconSize,
                                                    color: iconColor,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Flexible(
                                                  child: Text(
                                                    item.label,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    textDirection: labelDirection,
                                                    style: TextStyle(
                                                      color: iconColor,
                                                      fontSize: labelSize,
                                                      fontWeight: selected
                                                          ? FontWeight.w700
                                                          : FontWeight.w500,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Active moving plain liquid lens droplet with soft internal curvature and no harsh glare bar.
class _LiquidLensPill extends StatelessWidget {
  const _LiquidLensPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9999),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.52),
            blurRadius: 18,
            spreadRadius: -5,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9999),
        child: CustomPaint(
          foregroundPainter: const BeveledGlassRimPainter(
            topRimColor: Color(0x1CFFFFFF),
            leftRimColor: Color(0x10FFFFFF),
            rightRimColor: Color(0x5A000000),
            bottomRimColor: Color(0x88000000),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Base slightly darker smoked lens volume
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9999),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.black.withValues(alpha: 0.24),
                      Colors.black.withValues(alpha: 0.34),
                      Colors.black.withValues(alpha: 0.44),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                    width: 1.0,
                  ),
                ),
              ),
              // Subtle curved lens meniscus shading
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9999),
                  gradient: RadialGradient(
                    center: const Alignment(0.0, -0.55),
                    radius: 0.95,
                    colors: [
                      Colors.white.withValues(alpha: 0.045),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9999),
                  gradient: RadialGradient(
                    center: const Alignment(0.0, 0.85),
                    radius: 0.80,
                    colors: [
                      Colors.white.withValues(alpha: 0.03),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reusable clear see-through beveled liquid glass surface matching the floating glass bar.
class LiquidGlassBarSurface extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final bool elevated;
  final bool showHighlight;
  final double blurSigma;
  final Color? tintColor;

  const LiquidGlassBarSurface({
    super.key,
    required this.child,
    this.borderRadius = 24,
    this.padding,
    this.elevated = false,
    this.showHighlight = false,
    this.blurSigma = 3.6,
    this.tintColor,
  });

  List<Color> _surfaceGradientColors() {
    final tint = tintColor;
    if (tint != null) {
      final topTint = Color.lerp(tint, Colors.white, elevated ? 0.24 : 0.14)!;
      final bottomTint = Color.lerp(tint, Colors.black, 0.42)!;
      return [
        topTint.withValues(alpha: elevated ? 0.26 : 0.19),
        tint.withValues(alpha: elevated ? 0.20 : 0.15),
        bottomTint.withValues(alpha: elevated ? 0.24 : 0.20),
      ];
    }
    return showHighlight
        ? [
            Colors.white.withValues(alpha: elevated ? 0.13 : 0.08),
            Colors.white.withValues(alpha: elevated ? 0.04 : 0.02),
            Colors.black.withValues(alpha: elevated ? 0.12 : 0.20),
          ]
        : [
            Colors.white.withValues(alpha: elevated ? 0.055 : 0.035),
            Colors.black.withValues(alpha: elevated ? 0.10 : 0.14),
          ];
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: elevated ? 0.50 : 0.40),
            blurRadius: elevated ? 22 : 18,
            spreadRadius: -5,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: CustomPaint(
            foregroundPainter: BeveledGlassRimPainter(
              cornerRadius: borderRadius,
              topRimColor: Color(showHighlight ? (elevated ? 0x36FFFFFF : 0x2BFFFFFF) : 0x16FFFFFF),
              leftRimColor: Color(showHighlight ? (elevated ? 0x22FFFFFF : 0x1AFFFFFF) : 0x0FFFFFFF),
              rightRimColor: const Color(0x4D000000),
              bottomRimColor: const Color(0x78000000),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: _surfaceGradientColors(),
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(
                          alpha: showHighlight
                              ? (elevated ? 0.20 : 0.13)
                              : (elevated ? 0.14 : 0.10),
                        ),
                        width: 1.0,
                      ),
                    ),
                  ),
                ),
                if (showHighlight) ...[
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        gradient: RadialGradient(
                          center: const Alignment(0.0, -0.60),
                          radius: 1.05,
                          colors: [
                            Colors.white.withValues(alpha: elevated ? 0.12 : 0.07),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        gradient: RadialGradient(
                          center: const Alignment(0.0, 0.90),
                          radius: 0.85,
                          colors: [
                            Colors.white.withValues(alpha: elevated ? 0.06 : 0.03),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                Padding(
                  padding: padding ?? EdgeInsets.zero,
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints soft beveled glass edges without specular glare streaks.
class BeveledGlassRimPainter extends CustomPainter {
  final double? cornerRadius;
  final Color topRimColor;
  final Color leftRimColor;
  final Color rightRimColor;
  final Color bottomRimColor;

  const BeveledGlassRimPainter({
    this.cornerRadius,
    required this.topRimColor,
    required this.leftRimColor,
    required this.rightRimColor,
    required this.bottomRimColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = cornerRadius ?? size.height / 2;
    final rrect = RRect.fromRectAndRadius(rect.deflate(0.75), Radius.circular(radius));

    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0.0, 0.35, 0.65, 1.0],
        colors: [topRimColor, leftRimColor, rightRimColor, bottomRimColor],
      ).createShader(rect);
    canvas.drawRRect(rrect, rimPaint);
  }

  @override
  bool shouldRepaint(covariant BeveledGlassRimPainter oldDelegate) {
    return oldDelegate.cornerRadius != cornerRadius ||
        oldDelegate.topRimColor != topRimColor ||
        oldDelegate.bottomRimColor != bottomRimColor;
  }
}
