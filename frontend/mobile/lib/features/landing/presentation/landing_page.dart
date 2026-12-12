import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/features/auth/presentation/customer_auth_page.dart';
import 'package:yalla_match/features/courts/presentation/home_page.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class LandingPage extends StatelessWidget {
  const LandingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    return ValueListenableBuilder<Locale>(
      valueListenable: AppLanguageManager.localeNotifier,
      builder: (context, locale, _) {
        final isAr = locale.languageCode == 'ar';
        return Scaffold(
          backgroundColor: AppTheme.bg,
          body: AmbientBackground(
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Padding(
                      padding: YallaTopBarFrame.padding(r),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            AppLanguageManager.setLanguage(isAr ? 'English' : 'Arabic');
                          },
                          child: LiquidGlassBarSurface(
                            borderRadius: 9999,
                            elevated: true,
                            showHighlight: false,
                            blurSigma: 3.6,
                            tintColor: null,
                            padding: EdgeInsets.symmetric(
                              horizontal: r.scaled(14, min: 11, max: 18),
                              vertical: r.scaled(6, min: 5, max: 8),
                            ),
                            child: Text(
                              'العربية · EN',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: r.scaled(11.5, min: 10.5, max: 13),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ResponsiveBody(
                      maxWidth: 540,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          r.pageHorizontalPadding,
                          r.scaled(8, min: 6, max: 14),
                          r.pageHorizontalPadding,
                          r.scaled(18, min: 12, max: 24),
                        ),
                        child: Center(
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Center(
                                  child: YallaSquircleLogo(
                                    size: r.scaled(80, min: 64, max: 98),
                                    borderRadius: r.scaled(22, min: 18, max: 26),
                                  ),
                                ),
                                SizedBox(height: r.scaled(18, min: 12, max: 22)),
                                Text(
                                  'YALLA MATCH',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: r.scaled(28, min: 24, max: 34),
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  isAr ? 'اختر طريقة المتابعة' : 'Choose how you want to continue',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white60,
                                    fontSize: r.scaled(13.5, min: 12, max: 15),
                                  ),
                                ),
                                SizedBox(height: r.scaled(30, min: 20, max: 36)),
                                ValueListenableBuilder<CustomerAuthProfile?>(
                                  valueListenable: CustomerSession.authNotifier,
                                  builder: (context, auth, _) {
                                    if (auth != null) {
                                      return Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          _LandingOptionCard(
                                            icon: Icons.verified_user_outlined,
                                            title: auth.name.isNotEmpty
                                                ? (isAr ? 'المتابعة باسم ${auth.name}' : 'Continue as ${auth.name}')
                                                : auth.email,
                                            subtitle: auth.email,
                                            isSelected: true,
                                            onTap: () async {
                                              final session = await CustomerSession.getOrCreate();
                                              if (!context.mounted) return;
                                              Navigator.of(context).pushReplacement(
                                                MaterialPageRoute(builder: (_) => HomePage(userId: session)),
                                              );
                                            },
                                          ),
                                          const SizedBox(height: 12),
                                          _LandingOptionCard(
                                            icon: Icons.person_outline_rounded,
                                            title: isAr ? 'تبديل حساب اللاعب' : 'Switch Player Account',
                                            subtitle: isAr ? 'الدخول بحساب مختلف' : 'Sign in with another account',
                                            onTap: () {
                                              Navigator.of(context).push(
                                                MaterialPageRoute(
                                                  builder: (_) => const CustomerAuthPage(initialIsSignUp: false),
                                                ),
                                              );
                                            },
                                          ),
                                          const SizedBox(height: 12),
                                        ],
                                      );
                                    }

                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        _LandingOptionCard(
                                          icon: Icons.person_outline_rounded,
                                          title: isAr ? 'تسجيل دخول اللاعب' : 'Player Sign In',
                                          subtitle: isAr
                                              ? 'الوصول لحجوزاتك وملفك الشخصي'
                                              : 'Access your bookings and profile',
                                          isSelected: true,
                                          onTap: () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) => const CustomerAuthPage(initialIsSignUp: false),
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 12),
                                        _LandingOptionCard(
                                          icon: Icons.add_rounded,
                                          title: isAr ? 'إنشاء حساب لاعب' : 'Create Player Account',
                                          subtitle: isAr ? 'انضم في أقل من دقيقة' : 'Join in under a minute',
                                          onTap: () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) => const CustomerAuthPage(initialIsSignUp: true),
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 12),
                                      ],
                                    );
                                  },
                                ),
                                _LandingOptionCard(
                                  icon: Icons.sports_soccer_outlined,
                                  title: isAr ? 'الحجز كضيف' : 'Guest Booking',
                                  subtitle: isAr
                                      ? 'احجز ملعبك مباشرة بدون إنشاء حساب'
                                      : 'Book a court without an account',
                                  onTap: () async {
                                    final session = await CustomerSession.getOrCreate();
                                    if (!context.mounted) return;
                                    Navigator.of(context).pushReplacement(
                                      MaterialPageRoute(builder: (_) => HomePage(userId: session)),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LandingOptionCard extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool isSelected;

  const _LandingOptionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.isSelected = false,
  });

  @override
  State<_LandingOptionCard> createState() => _LandingOptionCardState();
}

class _LandingOptionCardState extends State<_LandingOptionCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final active = widget.isSelected || _pressed;
    final iconBoxSize = r.scaled(42, min: 36, max: 48);

    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.selectionClick();
        setState(() => _pressed = true);
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: LiquidGlassBarSurface(
          borderRadius: 24,
          elevated: active,
          showHighlight: false,
          blurSigma: 3.6,
          tintColor: null,
          padding: EdgeInsets.symmetric(
            horizontal: r.scaled(16, min: 12, max: 20),
            vertical: r.scaled(15, min: 12, max: 18),
          ),
          child: Row(
            children: [
              LiquidGlassBarSurface(
                borderRadius: 14,
                elevated: active,
                showHighlight: false,
                blurSigma: 3.6,
                tintColor: null,
                child: SizedBox(
                  width: iconBoxSize,
                  height: iconBoxSize,
                  child: Icon(
                    widget.icon,
                    color: active ? Colors.white : Colors.white.withValues(alpha: 0.78),
                    size: r.scaled(20, min: 18, max: 23),
                  ),
                ),
              ),
              SizedBox(width: r.scaled(14, min: 10, max: 16)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        fontSize: r.scaled(15, min: 13.5, max: 16.5),
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.subtitle,
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: r.scaled(12, min: 11, max: 13.5),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                color: Colors.white60,
                size: r.scaled(20, min: 18, max: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
