import 'dart:ui';
import 'package:flutter/material.dart';
import 'responsive.dart';

/// YallaMatch Liquid Glass Design System
/// Smoked obsidian glass panels with Turf Grass Green (لون النجيلة) ambient depth.
class AppTheme {
  static const Color bg = Color(0xFF040705);
  static const Color darkCard = Color(0xFF0C120E);

  static const Color turfGreen = Color(0xFF2CE66D);
  static const Color turfGreenDark = Color(0xFF16A34A);
  static const Color turfGreenLight = Color(0xFF56F38C);
  static const Color elsewedyRed = Color(0xFFE40000);

  static Color glassBg = const Color(0xFF121915).withValues(alpha: 0.72);
  static Color glassBorder = Colors.white.withValues(alpha: 0.16);
  static Color glassBorderGlow = const Color(0xFF2CE66D).withValues(alpha: 0.85);

  /// Multi-stop atmospheric dark backdrop so BackdropFilter shows genuine turf refraction.
  static BoxDecoration ambientBackgroundDecoration() {
    return const BoxDecoration(
      color: bg,
      gradient: RadialGradient(
        center: Alignment(0.18, -0.78),
        radius: 1.22,
        colors: [
          Color(0x2E22C55E),
          Color(0x1416A34A),
          Color(0xFF040705),
        ],
        stops: [0.0, 0.44, 1.0],
      ),
    );
  }

  /// Standard Liquid Glass Box Decoration with specular top highlight.
  static BoxDecoration liquidGlassDecoration({
    double borderRadius = 20,
    bool isSelected = false,
    Color? borderColor,
    Color? fillColor,
    double borderWidth = 1.0,
    bool glow = false,
  }) {
    return BoxDecoration(
      color: fillColor,
      gradient: fillColor != null
          ? null
          : (isSelected
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    turfGreen.withValues(alpha: 0.28),
                    const Color(0xFF0E1812).withValues(alpha: 0.86),
                  ],
                )
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.055),
                    Colors.black.withValues(alpha: 0.13),
                  ],
                )),
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(
        color: borderColor ??
            (isSelected
                ? turfGreen.withValues(alpha: 0.88)
                : Colors.white.withValues(alpha: 0.12)),
        width: isSelected ? 1.5 : borderWidth,
      ),
      boxShadow: [
        if (isSelected || glow) ...[
          BoxShadow(
            color: turfGreen.withValues(alpha: 0.34),
            blurRadius: 22,
            spreadRadius: 1,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ] else ...[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ],
    );
  }

  /// Neon Turf Green Liquid Button Decoration.
  static BoxDecoration greenGlowButtonDecoration({double borderRadius = 16}) {
    return BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [turfGreenLight, turfGreen, turfGreenDark],
      ),
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1),
      boxShadow: [
        BoxShadow(
          color: turfGreen.withValues(alpha: 0.48),
          blurRadius: 22,
          spreadRadius: 1,
        ),
      ],
    );
  }
}

/// Atmospheric Ambient Background Wrapper with subtle pitch blueprint underneath all UI.
class AmbientBackground extends StatelessWidget {
  final Widget child;

  const AmbientBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final mediaPadding = MediaQuery.paddingOf(context);
    final topInset = mediaPadding.top + 76.0;
    final bottomInset = mediaPadding.bottom + 24.0;

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: AppTheme.ambientBackgroundDecoration(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.82, 0.80),
                  radius: 1.05,
                  colors: [
                    AppTheme.turfGreen.withValues(alpha: 0.12),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: CustomPaint(
              painter: _FullScreenPitchBackdropPainter(
                topInset: topInset,
                bottomInset: bottomInset,
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _FullScreenPitchBackdropPainter extends CustomPainter {
  final double topInset;
  final double bottomInset;

  const _FullScreenPitchBackdropPainter({
    required this.topInset,
    required this.bottomInset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.045)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;

    final padX = (size.width * 0.055).clamp(14.0, 28.0);
    final safeTop = topInset.clamp(76.0, size.height * 0.30);
    final safeBottom = (size.height - bottomInset).clamp(safeTop + 120.0, size.height);
    final pitchRect = Rect.fromLTRB(
      padX,
      safeTop,
      size.width - padX,
      safeBottom,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(pitchRect, const Radius.circular(18)),
      linePaint,
    );

    // Halfway line & center circle across the pitch center
    final midY = pitchRect.top + pitchRect.height * 0.50;
    final midX = size.width * 0.50;
    canvas.drawLine(
      Offset(pitchRect.left, midY),
      Offset(pitchRect.right, midY),
      linePaint,
    );

    final centerRadius = (size.width * 0.22).clamp(62.0, 96.0);
    canvas.drawCircle(Offset(midX, midY), centerRadius, linePaint);
    canvas.drawCircle(
      Offset(midX, midY),
      3.5,
      Paint()..color = AppTheme.turfGreen.withValues(alpha: 0.14),
    );

    // Subtle top & bottom penalty boxes
    final boxWidth = pitchRect.width * 0.50;
    final boxHeight = pitchRect.height * 0.14;
    canvas.drawRect(
      Rect.fromLTWH(midX - boxWidth / 2, pitchRect.top, boxWidth, boxHeight),
      linePaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(midX - boxWidth / 2, pitchRect.bottom - boxHeight, boxWidth, boxHeight),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _FullScreenPitchBackdropPainter oldDelegate) =>
      oldDelegate.topInset != topInset || oldDelegate.bottomInset != bottomInset;
}

/// Reusable Liquid Glass Container with Frosted Blur and Specular Bevel.
class LiquidGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final bool isSelected;
  final Color? borderColor;
  final Color? fillColor;
  final double blur;
  final bool glow;

  const LiquidGlassCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = 20,
    this.isSelected = false,
    this.borderColor,
    this.fillColor,
    this.blur = 6,
    this.glow = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          if (isSelected || glow) ...[
            BoxShadow(
              color: AppTheme.turfGreen.withValues(alpha: 0.34),
              blurRadius: 20,
              spreadRadius: 1,
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ] else ...[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: fillColor,
              gradient: fillColor != null
                  ? null
                  : (isSelected
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppTheme.turfGreen.withValues(alpha: 0.28),
                            const Color(0xFF0E1812).withValues(alpha: 0.88),
                          ],
                        )
                      : LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(alpha: 0.055),
                            Colors.black.withValues(alpha: 0.13),
                          ],
                        )),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: borderColor ??
                    (isSelected
                        ? AppTheme.turfGreen.withValues(alpha: 0.90)
                        : Colors.white.withValues(alpha: 0.12)),
                width: isSelected ? 1.5 : 1.0,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );

    if (margin != null) {
      card = Padding(padding: margin!, child: card);
    }
    return card;
  }
}

/// Translucent Liquid Glass AppBar with frosted backdrop blur.
class LiquidGlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;

  const LiquidGlassAppBar({
    super.key,
    required this.title,
    this.actions,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: AppBar(
          backgroundColor: Colors.black.withValues(alpha: 0.22),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
          iconTheme: const IconThemeData(color: Colors.white),
          actions: actions,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(
              height: 1,
              color: Colors.white.withValues(alpha: 0.09),
            ),
          ),
        ),
      ),
    );
  }
}

/// Smooth staggered entrance animation for cards and list rows.
class YallaAnimatedEntrance extends StatelessWidget {
  final Widget child;
  final int index;

  const YallaAnimatedEntrance({
    super.key,
    required this.child,
    this.index = 0,
  });

  @override
  Widget build(BuildContext context) {
    final delayMs = (index * 35).clamp(0, 210);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 260 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1.0 - value) * 14),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Reusable Liquid Glass Action Button (primary emerald glow, smoked glass, or destructive glass).
class LiquidGlassButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isPrimary;
  final bool isDestructive;
  final bool isLoading;
  final double height;
  final double borderRadius;

  const LiquidGlassButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.isPrimary = true,
    this.isDestructive = false,
    this.isLoading = false,
    this.height = 50,
    this.borderRadius = 16,
  });

  @override
  State<LiquidGlassButton> createState() => _LiquidGlassButtonState();
}

class _LiquidGlassButtonState extends State<LiquidGlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isPrimary = widget.isPrimary;
    final isDestructive = widget.isDestructive;
    final isLoading = widget.isLoading;
    final borderRadius = widget.borderRadius;
    final height = widget.height;
    final decoration = isPrimary && !isDestructive
        ? AppTheme.greenGlowButtonDecoration(borderRadius: borderRadius)
        : isDestructive
            ? BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.redAccent.withValues(alpha: 0.30),
                    const Color(0xFF260A0C).withValues(alpha: 0.88),
                  ],
                ),
                borderRadius: BorderRadius.circular(borderRadius),
                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.55)),
              )
            : AppTheme.liquidGlassDecoration(borderRadius: borderRadius);

    final r = AppResponsive.of(context);
    final scaledHeight = r.scaled(height, min: height * 0.88, max: height * 1.12);
    final fg = isPrimary && !isDestructive ? Colors.black : Colors.white;
    final enabled = !isLoading && widget.onPressed != null;

    return AnimatedScale(
      scale: (_pressed && enabled) ? 0.96 : 1.0,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: (_pressed && enabled) ? 0.88 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              height: scaledHeight,
              decoration: decoration,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(borderRadius),
                  onTap: enabled ? widget.onPressed : null,
                  onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
                  onTapUp: (_) {
                    if (_pressed) setState(() => _pressed = false);
                  },
                  onTapCancel: () {
                    if (_pressed) setState(() => _pressed = false);
                  },
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: r.scaled(14, min: 10, max: 20),
                      ),
                      child: isLoading
                          ? SizedBox(
                              width: r.scaled(22, min: 18, max: 24),
                              height: r.scaled(22, min: 18, max: 24),
                              child: CircularProgressIndicator(
                                color: fg,
                                strokeWidth: 2.5,
                              ),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (widget.icon != null) ...[
                                  Icon(
                                    widget.icon,
                                    size: r.scaled(18, min: 16, max: 21),
                                    color: fg,
                                  ),
                                  SizedBox(width: r.scaled(8, min: 6, max: 10)),
                                ],
                                Flexible(
                                  child: Text(
                                    widget.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: fg,
                                      fontWeight: FontWeight.w800,
                                      fontSize: r.scaled(15, min: 13, max: 16.5),
                                    ),
                                  ),
                                ),
                              ],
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

/// Reusable Frosted Liquid Glass TextField Container with optional external label above input pill.
class LiquidGlassTextField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData? icon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final Widget? suffixIcon;
  final Widget? trailingWidget;
  final ValueChanged<String>? onSubmitted;
  final int maxLines;
  final int minLines;
  final bool externalLabel;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;

  const LiquidGlassTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.icon,
    this.obscureText = false,
    this.keyboardType,
    this.suffixIcon,
    this.trailingWidget,
    this.onSubmitted,
    this.maxLines = 1,
    this.minLines = 1,
    this.externalLabel = false,
    this.borderRadius = 18,
    this.padding,
  });

  @override
  State<LiquidGlassTextField> createState() => _LiquidGlassTextFieldState();
}

class _LiquidGlassTextFieldState extends State<LiquidGlassTextField> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;
  bool _hasText = false;

  void _onFocusChanged() {
    if (mounted && _focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  void _onTextChanged() {
    final hasText = widget.controller.text.isNotEmpty;
    if (mounted && _hasText != hasText) {
      setState(() => _hasText = hasText);
    }
  }

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.isNotEmpty;
    _focusNode.addListener(_onFocusChanged);
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant LiquidGlassTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      _hasText = widget.controller.text.isNotEmpty;
      widget.controller.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    widget.controller.removeListener(_onTextChanged);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    _hasText = widget.controller.text.isNotEmpty;
    final hidePrompt = _focused || _hasText;

    final fieldCard = LiquidGlassCard(
      borderRadius: widget.borderRadius,
      fillColor: Colors.black.withValues(alpha: 0.16),
      borderColor: _focused
          ? AppTheme.turfGreen.withValues(alpha: 0.65)
          : Colors.white.withValues(alpha: 0.12),
      glow: false,
      padding: widget.padding ??
          EdgeInsets.symmetric(
            horizontal: r.scaled(15, min: 12, max: 18),
            vertical: r.scaled(14, min: 11, max: 16),
          ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            Icon(
              widget.icon,
              color: _focused
                  ? Colors.white.withValues(alpha: 0.9)
                  : Colors.white60,
              size: r.scaled(19, min: 16, max: 21),
            ),
            SizedBox(width: r.scaled(11, min: 8, max: 13)),
          ],
          Expanded(
            child: TextField(
              focusNode: _focusNode,
              controller: widget.controller,
              obscureText: widget.obscureText,
              keyboardType: widget.keyboardType,
              onSubmitted: widget.onSubmitted,
              maxLines: widget.obscureText ? 1 : widget.maxLines,
              minLines: widget.obscureText ? 1 : widget.minLines,
              style: TextStyle(
                color: Colors.white,
                fontSize: r.scaled(15, min: 13.5, max: 16.5),
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                hintText: hidePrompt
                    ? null
                    : (widget.label.isNotEmpty ? widget.label : widget.hint),
                hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.48),
                  fontSize: r.scaled(14, min: 12.5, max: 15.5),
                  fontWeight: FontWeight.w500,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                suffixIcon: widget.suffixIcon,
              ),
            ),
          ),
          if (widget.trailingWidget != null) ...[
            SizedBox(width: r.scaled(10, min: 6, max: 12)),
            widget.trailingWidget!,
          ],
        ],
      ),
    );

    if (!widget.externalLabel || widget.label.isEmpty) {
      return fieldCard;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, bottom: 6),
          child: Text(
            widget.label,
            style: TextStyle(
              color: Colors.white60,
              fontSize: r.scaled(12.5, min: 11, max: 14),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        fieldCard,
      ],
    );
  }
}

/// Frosted Liquid Glass Dialog Wrapper (replaces plain opaque AlertDialog).
Future<T?> showLiquidGlassDialog<T>({
  required BuildContext context,
  required Widget child,
}) {
  return showDialog<T>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.65),
    builder: (ctx) => BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: LiquidGlassCard(
          borderRadius: 24,
          blur: 24,
          padding: const EdgeInsets.all(22),
          child: child,
        ),
      ),
    ),
  );
}

/// Frosted Liquid Glass Modal Bottom Sheet Wrapper.
Future<T?> showLiquidGlassModalSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.65),
    builder: (ctx) => ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          decoration: AppTheme.liquidGlassDecoration(borderRadius: 26),
          padding: const EdgeInsets.only(bottom: 16),
          child: builder(ctx),
        ),
      ),
    ),
  );
}
