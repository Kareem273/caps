import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/core/updates/app_update_service.dart';
import 'package:yalla_match/features/auth/presentation/player_account_page.dart';
import 'package:yalla_match/features/courts/presentation/home_page.dart';
import 'package:yalla_match/features/open_matches/presentation/open_matches_page.dart';
import 'package:yalla_match/features/settings/presentation/settings_page.dart';
import 'package:yalla_match/features/tournaments/presentation/tournaments_page.dart';
import 'package:yalla_match/features/tracking/presentation/reservation_tracking_page.dart';
import 'package:yalla_match/shared/models/court_sport.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';

/// Official Yalla Match pitch+Y brand emblem matching Page 1 / Page 2 / Page 4.
class YallaSquircleLogo extends StatelessWidget {
  final double size;
  final double borderRadius;
  final bool showGlow;

  const YallaSquircleLogo({
    super.key,
    this.size = 78,
    this.borderRadius = 22,
    this.showGlow = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF0D5E32),
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: showGlow
            ? [
                BoxShadow(
                  color: AppTheme.turfGreen.withValues(alpha: 0.28),
                  blurRadius: 24,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.asset(
          'assets/images/logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

class _OfficialYallaLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final whiteStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.056).clamp(1.6, 4.4)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Inner rounded pitch frame
    final frameInset = s * 0.14;
    final frameRect = Rect.fromLTWH(
      frameInset,
      frameInset,
      s - frameInset * 2,
      s - frameInset * 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(frameRect, Radius.circular(s * 0.14)),
      whiteStroke,
    );

    // Bottom goal penalty box resting on the inner bottom line
    final boxW = s * 0.28;
    final boxH = s * 0.13;
    canvas.drawRect(
      Rect.fromLTWH(
        (s - boxW) / 2,
        frameRect.bottom - boxH,
        boxW,
        boxH,
      ),
      whiteStroke,
    );

    // Bold diagonal Y arms + stem above goal box
    final armPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.085).clamp(2.2, 6.8)
      ..strokeCap = StrokeCap.round;

    final center = Offset(s * 0.50, s * 0.48);
    canvas.drawLine(Offset(s * 0.31, s * 0.28), center, armPaint);
    canvas.drawLine(Offset(s * 0.69, s * 0.28), center, armPaint);
    canvas.drawLine(center, Offset(s * 0.50, frameRect.bottom - boxH), armPaint);

    // Neon green kickoff center dot
    canvas.drawCircle(
      center,
      (s * 0.105).clamp(3.0, 9.0),
      Paint()..color = const Color(0xFF42F177),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Full-width 2D tactical court wireframe banner parameterized by [CourtSport] (`Football`, `Handball`, `Volleyball`, `Padel`).
class PitchWireframeBox extends StatelessWidget {
  final double? width;
  final double height;
  final double borderRadius;
  final CourtSport sport;

  const PitchWireframeBox({
    super.key,
    this.width,
    this.height = 84,
    this.borderRadius = 16,
    this.sport = CourtSport.football,
  });

  List<Color> _bannerGradientColors() {
    switch (sport.apiValue) {
      case 'Handball':
        return const [Color(0xFF1A7A58), Color(0xFF0E4B35)];
      case 'Volleyball':
        return const [Color(0xFF1D7E4E), Color(0xFF114D2F)];
      case 'Padel':
        return const [Color(0xFF166F5A), Color(0xFF0B4136)];
      case 'Multipurpose':
        return const [Color(0xFF1A5E4E), Color(0xFF0E3830)];
      default:
        return const [Color(0xFF219653), Color(0xFF105B32)];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _bannerGradientColors(),
        ),
        border: Border.all(
          color: AppTheme.turfGreen.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: CustomPaint(painter: _FullPitchBannerPainter(sport: sport)),
      ),
    );
  }
}

class _FullPitchBannerPainter extends CustomPainter {
  final CourtSport sport;

  const _FullPitchBannerPainter({required this.sport});

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.52)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;

    final padX = (size.width * 0.05).clamp(8.0, 14.0);
    final padY = (size.height * 0.09).clamp(6.0, 10.0);
    final field = Rect.fromLTWH(
      padX,
      padY,
      size.width - padX * 2,
      size.height - padY * 2,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(field, const Radius.circular(3)),
      linePaint,
    );

    final midX = field.left + field.width / 2;
    final midY = field.top + field.height / 2;
    canvas.drawLine(Offset(midX, field.top), Offset(midX, field.bottom), linePaint);

    switch (sport.apiValue) {
      case 'Handball':
        final arcR = (field.height * 0.38).clamp(14.0, 26.0);
        canvas.drawArc(
          Rect.fromCircle(center: Offset(field.left, midY), radius: arcR),
          -1.57,
          3.14,
          false,
          linePaint,
        );
        canvas.drawArc(
          Rect.fromCircle(center: Offset(field.right, midY), radius: arcR),
          1.57,
          3.14,
          false,
          linePaint,
        );
        canvas.drawCircle(Offset(midX, midY), 3.0, linePaint);
        break;
      case 'Volleyball':
        // Attack lines (3m zone)
        final attackOffset = field.width * 0.17;
        canvas.drawLine(
          Offset(midX - attackOffset, field.top),
          Offset(midX - attackOffset, field.bottom),
          linePaint,
        );
        canvas.drawLine(
          Offset(midX + attackOffset, field.top),
          Offset(midX + attackOffset, field.bottom),
          linePaint,
        );
        break;
      case 'Padel':
        // Service boxes and center T lines
        final serviceInset = field.width * 0.22;
        canvas.drawLine(
          Offset(field.left + serviceInset, field.top),
          Offset(field.left + serviceInset, field.bottom),
          linePaint,
        );
        canvas.drawLine(
          Offset(field.right - serviceInset, field.top),
          Offset(field.right - serviceInset, field.bottom),
          linePaint,
        );
        canvas.drawLine(
          Offset(field.left + serviceInset, midY),
          Offset(field.right - serviceInset, midY),
          linePaint,
        );
        break;
      case 'Multipurpose':
        final circleRadius = (field.height * 0.25).clamp(11.0, 20.0);
        canvas.drawCircle(Offset(midX, midY), circleRadius, linePaint);
        final keyW = field.width * 0.16;
        final keyH = field.height * 0.42;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(field.left, midY - keyH / 2, keyW, keyH),
            const Radius.circular(6),
          ),
          linePaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(field.right - keyW, midY - keyH / 2, keyW, keyH),
            const Radius.circular(6),
          ),
          linePaint,
        );
        break;
      default:
        final circleRadius = (field.height * 0.25).clamp(11.0, 20.0);
        canvas.drawCircle(Offset(midX, midY), circleRadius, linePaint);

        final boxW = field.width * 0.14;
        final boxH = field.height * 0.48;
        canvas.drawRect(Rect.fromLTWH(field.left, midY - boxH / 2, boxW, boxH), linePaint);
        canvas.drawRect(Rect.fromLTWH(field.right - boxW, midY - boxH / 2, boxW, boxH), linePaint);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _FullPitchBannerPainter oldDelegate) =>
      oldDelegate.sport.apiValue != sport.apiValue;
}

/// Circular frosted back button `<` matching Pages 3, 5, 6, 7, 11.
class LiquidGlassBackButton extends StatelessWidget {
  final VoidCallback? onPressed;

  const LiquidGlassBackButton({super.key, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final btnSize = r.scaled(38, min: 34, max: 44);
    return GestureDetector(
      onTap: onPressed ?? () => Navigator.of(context).maybePop(),
      child: Container(
        width: btnSize,
        height: btnSize,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.05),
          border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
        ),
        child: Center(
          child: Icon(
            isRtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
            color: Colors.white,
            size: r.scaled(22, min: 19, max: 25),
          ),
        ),
      ),
    );
  }
}

/// Shared fixed top header slot keeping [YallaSquircleLogo] in the exact same top-left spot when [showLogo] is true.
class YallaTopBarFrame extends StatelessWidget {
  final Widget content;
  final bool showLogo;

  const YallaTopBarFrame({
    super.key,
    required this.content,
    this.showLogo = true,
  });

  static double barHeight(AppResponsive r) => r.scaled(46, min: 40, max: 54);

  static EdgeInsets padding(AppResponsive r) => EdgeInsets.fromLTRB(
        r.pageHorizontalPadding,
        r.scaled(12, min: 8, max: 16),
        r.pageHorizontalPadding,
        r.scaled(10, min: 8, max: 14),
      );

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final logoSize = r.scaled(36, min: 32, max: 42);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: padding(r),
        child: SizedBox(
          height: barHeight(r),
          child: Row(
            children: [
              if (showLogo) ...[
                YallaSquircleLogo(
                  size: logoSize,
                  borderRadius: r.scaled(10, min: 8, max: 12),
                  showGlow: false,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(child: content),
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating rounded Liquid Glass Pill Header (`[<] Title`) optionally paired with the fixed top-left brand emblem.
class LiquidGlassPillHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onBack;
  final bool showLogo;

  const LiquidGlassPillHeader({
    super.key,
    required this.title,
    this.onBack,
    this.showLogo = true,
  });

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final textDir = Directionality.of(context);
    final btnSize = r.scaled(38, min: 34, max: 44);
    final barH = YallaTopBarFrame.barHeight(r);
    return YallaTopBarFrame(
      showLogo: showLogo,
      content: LiquidGlassCard(
        borderRadius: 30,
        borderColor: Colors.white.withValues(alpha: 0.12),
        padding: EdgeInsets.symmetric(horizontal: r.scaled(6, min: 5, max: 8)),
        child: SizedBox(
          height: barH - 2,
          child: Row(
            children: [
              LiquidGlassBackButton(onPressed: onBack),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  textDirection: textDir,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: r.scaled(16, min: 14, max: 18),
                    fontWeight: FontWeight.w800,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: btnSize),
            ],
          ),
        ),
      ),
    );
  }
}

/// Circular frosted Account button placed in the top-right App Bar.
class YallaAccountButton extends StatelessWidget {
  const YallaAccountButton({super.key});

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final btnSize = r.scaled(38, min: 34, max: 44);
    return ValueListenableBuilder<AppUpdateInfo?>(
      valueListenable: AppUpdateService.pendingUpdateNotifier,
      builder: (context, pendingUpdate, _) {
        return ValueListenableBuilder<CustomerAuthProfile?>(
          valueListenable: CustomerSession.authNotifier,
          builder: (context, auth, _) {
            final isSignedIn = auth != null;
            final accountBtn = GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PlayerAccountPage()),
                );
              },
              child: Container(
                width: btnSize,
                height: btnSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSignedIn
                      ? AppTheme.turfGreen.withValues(alpha: 0.16)
                      : Colors.white.withValues(alpha: 0.05),
                  border: Border.all(
                    color: isSignedIn
                        ? AppTheme.turfGreen.withValues(alpha: 0.50)
                        : Colors.white.withValues(alpha: 0.13),
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.person_outline_rounded,
                    color: isSignedIn ? AppTheme.turfGreenLight : Colors.white,
                    size: r.scaled(20, min: 18, max: 23),
                  ),
                ),
              ),
            );

            if (pendingUpdate == null) {
              return accountBtn;
            }

            return LiquidGlassBarSurface(
              borderRadius: 999,
              showHighlight: false,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      AppUpdateService.showPendingUpdateDialog(context);
                    },
                    child: Container(
                      height: btnSize - 4,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: AppTheme.turfGreen.withValues(alpha: 0.22),
                        border: Border.all(
                          color: AppTheme.turfGreenLight.withValues(alpha: 0.50),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.system_update_rounded,
                            color: AppTheme.turfGreenLight,
                            size: r.scaled(14, min: 12, max: 16),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'v${pendingUpdate.latestVersion}',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: r.scaled(11, min: 10, max: 12.5),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  accountBtn,
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Top header bar for tab screens with fixed top-left emblem, optional back button, and title.
class YallaTabHeader extends StatelessWidget {
  final String title;
  final bool allowBack;
  final bool showLogo;
  final bool showAccountButton;
  final bool trailingBackButton;

  const YallaTabHeader({
    super.key,
    required this.title,
    this.allowBack = true,
    this.showLogo = true,
    this.showAccountButton = true,
    this.trailingBackButton = false,
  });

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final textDir = Directionality.of(context);
    final canPop = allowBack && Navigator.of(context).canPop();
    return YallaTopBarFrame(
      showLogo: showLogo,
      content: Row(
        children: [
          if (canPop && !trailingBackButton) ...[
            const LiquidGlassBackButton(),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.left,
              textDirection: textDir,
              style: TextStyle(
                color: Colors.white,
                fontSize: r.scaled(22, min: 19, max: 26),
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          if (showAccountButton) ...[
            const SizedBox(width: 10),
            const YallaAccountButton(),
          ],
          if (canPop && trailingBackButton) ...[
            const SizedBox(width: 10),
            const LiquidGlassBackButton(),
          ],
        ],
      ),
    );
  }
}

/// Fixed plain brand app bar placing emblem at top-start followed by wordmark and account button.
class YallaBrandBadge extends StatelessWidget {
  final bool showAccountButton;

  const YallaBrandBadge({super.key, this.showAccountButton = true});

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    return YallaTopBarFrame(
      content: Row(
        children: [
          Expanded(
            child: Text(
              'YALLA MATCH',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: r.scaled(18, min: 15.5, max: 21),
                fontWeight: FontWeight.w900,
                letterSpacing: 0.7,
              ),
            ),
          ),
          if (showAccountButton) ...[
            const SizedBox(width: 10),
            const YallaAccountButton(),
          ],
        ],
      ),
    );
  }
}

/// Outlined translucent status badge pill (`Player`, `Confirmed`, `Live`, `Attached`, `31h left · under 48h`, etc.).
enum StatusPillTone { emerald, amber, red, neutral }

class StatusPillBadge extends StatelessWidget {
  final String label;
  final StatusPillTone tone;
  final VoidCallback? onTap;
  final IconData? leadingIcon;
  final EdgeInsetsGeometry padding;

  const StatusPillBadge({
    super.key,
    required this.label,
    this.tone = StatusPillTone.emerald,
    this.onTap,
    this.leadingIcon,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
  });

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color border;
    Color fg;

    switch (tone) {
      case StatusPillTone.emerald:
        bg = AppTheme.turfGreen.withValues(alpha: 0.14);
        border = AppTheme.turfGreen.withValues(alpha: 0.45);
        fg = AppTheme.turfGreen;
        break;
      case StatusPillTone.amber:
        bg = const Color(0xFFF59E0B).withValues(alpha: 0.14);
        border = const Color(0xFFF59E0B).withValues(alpha: 0.55);
        fg = const Color(0xFFFBBF24);
        break;
      case StatusPillTone.red:
        bg = const Color(0xFFEF4444).withValues(alpha: 0.14);
        border = const Color(0xFFEF4444).withValues(alpha: 0.50);
        fg = const Color(0xFFF87171);
        break;
      case StatusPillTone.neutral:
        bg = Colors.white.withValues(alpha: 0.08);
        border = Colors.white.withValues(alpha: 0.22);
        fg = Colors.white70;
        break;
    }

    final r = AppResponsive.of(context);
    final pill = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingIcon != null) ...[
            Icon(
              leadingIcon,
              size: r.scaled(12, min: 10.5, max: 14),
              color: fg,
            ),
            SizedBox(width: r.scaled(5, min: 4, max: 6)),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: r.scaled(11.5, min: 10, max: 13),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return pill;
    return GestureDetector(onTap: onTap, child: pill);
  }
}

/// Dashed border box reusable for dropzones or accented highlights.
class DashedGlassContainer extends StatelessWidget {
  final Widget child;
  final Color borderColor;
  final Color? fillColor;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;

  const DashedGlassContainer({
    super.key,
    required this.child,
    required this.borderColor,
    this.fillColor,
    this.borderRadius = 20,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(
        color: borderColor,
        radius: borderRadius,
      ),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: fillColor ?? borderColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        child: child,
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedBorderPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    final path = Path()..addRRect(rrect);

    const dashWidth = 5.0;
    const dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = (distance + dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.radius != radius;
  }
}

/// Shared bottom navigation bar builder (`Home`, `Open Play`, `Tournaments`, `Track`, `Settings`).
Widget buildYallaBottomNav(BuildContext context, int currentIndex) {
  final isAr = AppLanguageManager.isArabic;
  return LiquidGlassNavBar(
    currentIndex: currentIndex,
    items: [
      LiquidGlassNavItem(icon: Icons.home_outlined, label: isAr ? 'الرئيسية' : 'Home'),
      LiquidGlassNavItem(icon: Icons.group_add_outlined, label: isAr ? 'العب' : 'Open Play'),
      LiquidGlassNavItem(icon: Icons.emoji_events_outlined, label: isAr ? 'المسابقات' : 'Cups'),
      LiquidGlassNavItem(icon: Icons.qr_code_2_rounded, label: isAr ? 'تتبّع' : 'Track'),
      LiquidGlassNavItem(icon: Icons.tune_rounded, label: isAr ? 'الإعدادات' : 'Settings'),
    ],
    onTap: (index) async {
      if (index == currentIndex) return;
      HapticFeedback.lightImpact();

      Widget target;
      if (index == 0) {
        final session = await CustomerSession.getOrCreate();
        target = HomePage(userId: session);
      } else if (index == 1) {
        target = const OpenMatchesPage();
      } else if (index == 2) {
        target = const TournamentsPage();
      } else if (index == 3) {
        target = const ReservationTrackingPage();
      } else {
        target = const SettingsPage();
      }

      if (!context.mounted) return;
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (_, _, _) => target,
          transitionDuration: const Duration(milliseconds: 160),
          transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
        ),
      );
    },
  );
}
