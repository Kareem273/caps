import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/updates/app_update_service.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/features/landing/presentation/landing_page.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  void _showLanguagePicker() {
    showLiquidGlassModalSheet<void>(
      context: context,
      builder: (ctx) {
        final isAr = AppLanguageManager.isArabic;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isAr ? 'اختر اللغة' : 'Choose language',
              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            ListTile(
              title: const Text('العربية (Arabic)', style: TextStyle(color: Colors.white)),
              trailing: isAr ? const Icon(Icons.check_circle, color: AppTheme.turfGreen) : null,
              onTap: () {
                AppLanguageManager.setLanguage('Arabic');
                setState(() {});
                Navigator.of(ctx).pop();
              },
            ),
            ListTile(
              title: const Text('English (الإنجليزي)', style: TextStyle(color: Colors.white)),
              trailing: !isAr ? const Icon(Icons.check_circle, color: AppTheme.turfGreen) : null,
              onTap: () {
                AppLanguageManager.setLanguage('English');
                setState(() {});
                Navigator.of(ctx).pop();
              },
            ),
          ],
        );
      },
    );
  }

  void _openPolicyTab(int initialTab) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PolicyPage(initialTab: initialTab)),
    );
  }

  void _logout() {
    final isAr = AppLanguageManager.isArabic;
    final isGuest = CustomerSession.authNotifier.value == null;
    showLiquidGlassDialog<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isGuest
                ? (isAr ? 'الخروج من وضع الضيف' : 'Exit Guest Mode')
                : (isAr ? 'تسجيل الخروج' : 'Log Out'),
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            isGuest
                ? (isAr
                    ? 'هل تريد الخروج من وضع الضيف والعودة لشاشة البداية؟'
                    : 'Exit guest mode and return to the start screen?')
                : (isAr ? 'هل أنت متأكد من تسجيل الخروج؟' : 'Are you sure you want to log out?'),
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _SettingsGlassButton(
                  label: isAr ? 'إلغاء' : 'Cancel',
                  height: 44,
                  borderRadius: 16,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SettingsGlassButton(
                  label: isAr ? 'تأكيد' : 'Confirm',
                  isDestructive: true,
                  height: 44,
                  borderRadius: 16,
                  onPressed: () async {
                    await CustomerSession.clearAuth();
                    ApiService.setCustomerToken(null);
                    if (!mounted) return;
                    Navigator.of(context).pop();
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const LandingPage()),
                      (route) => false,
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;

    return Scaffold(
      backgroundColor: AppTheme.bg,
      extendBody: true,
      bottomNavigationBar: buildYallaBottomNav(context, 4),
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YallaTabHeader(title: isAr ? 'الإعدادات' : 'Settings'),
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 640,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      r.pageHorizontalPadding,
                      r.scaled(6, min: 4, max: 10),
                      r.pageHorizontalPadding,
                      r.bottomNavClearance,
                    ),
                    children: [

                LiquidGlassBarSurface(
                  borderRadius: 22,
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _SettingsRowTile(
                        icon: Icons.language_rounded,
                        title: isAr ? 'اللغة' : 'Language',
                        trailingText: isAr ? 'العربية' : 'English',
                        onTap: _showLanguagePicker,
                      ),
                      Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
                      _SettingsRowTile(
                        icon: Icons.shield_outlined,
                        title: isAr ? 'سياسة الخصوصية' : 'Privacy Policy',
                        onTap: () => _openPolicyTab(0),
                      ),
                      Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
                      _SettingsRowTile(
                        icon: Icons.description_outlined,
                        title: isAr ? 'الشروط والأحكام' : 'Terms & Conditions',
                        onTap: () => _openPolicyTab(1),
                      ),
                      Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
                      _SettingsRowTile(
                        icon: Icons.article_outlined,
                        title: isAr ? 'حقوق النشر' : 'Copyright',
                        onTap: () => _openPolicyTab(2),
                      ),
                      Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
                      _SettingsRowTile(
                        icon: Icons.system_update_rounded,
                        title: isAr ? 'التحقق من التحديثات' : 'Check for Updates',
                        onTap: () => AppUpdateService.checkForUpdate(context, manual: true),
                      ),
                    ],
                  ),
                ),

                SizedBox(height: r.scaled(14, min: 10, max: 18)),
                ValueListenableBuilder<CustomerAuthProfile?>(
                  valueListenable: CustomerSession.authNotifier,
                  builder: (context, auth, _) {
                    final isGuest = auth == null;
                    return _SettingsGlassButton(
                      label: isGuest
                          ? (isAr ? 'الخروج من وضع الضيف' : 'Exit Guest Mode')
                          : (isAr ? 'تسجيل الخروج' : 'Log Out'),
                      icon: isGuest ? Icons.exit_to_app_rounded : Icons.logout_rounded,
                      isDestructive: true,
                      height: 50,
                      borderRadius: 20,
                      onPressed: _logout,
                    );
                  },
                ),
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

class _SettingsRowTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final String? trailingText;
  final VoidCallback onTap;

  const _SettingsRowTile({
    required this.icon,
    required this.title,
    this.trailingText,
    required this.onTap,
  });

  @override
  State<_SettingsRowTile> createState() => _SettingsRowTileState();
}

class _SettingsRowTileState extends State<_SettingsRowTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        HapticFeedback.selectionClick();
        setState(() => _pressed = true);
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        color: _pressed ? Colors.white.withValues(alpha: 0.05) : Colors.transparent,
        padding: EdgeInsets.symmetric(
          horizontal: r.scaled(16, min: 13, max: 20),
          vertical: r.scaled(15, min: 12, max: 18),
        ),
        child: Row(
          children: [
            Icon(
              widget.icon,
              color: AppTheme.turfGreen,
              size: r.scaled(19, min: 17, max: 21),
            ),
            SizedBox(width: r.scaled(12, min: 10, max: 14)),
            Expanded(
              child: Text(
                widget.title,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: r.scaled(14.5, min: 13, max: 16),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (widget.trailingText != null) ...[
              Text(
                widget.trailingText!,
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: r.scaled(13, min: 11.5, max: 14.5),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Icon(
              isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
              color: Colors.white38,
              size: r.scaled(18, min: 16, max: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsGlassButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onPressed;
  final bool isDestructive;
  final double height;
  final double borderRadius;

  const _SettingsGlassButton({
    required this.label,
    this.icon,
    required this.onPressed,
    this.isDestructive = false,
    this.height = 46,
    this.borderRadius = 20,
  });

  @override
  State<_SettingsGlassButton> createState() => _SettingsGlassButtonState();
}

class _SettingsGlassButtonState extends State<_SettingsGlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final scaledHeight = r.scaled(widget.height, min: widget.height * 0.88, max: widget.height * 1.12);
    final fg = widget.isDestructive ? const Color(0xFFFCA5A5) : Colors.white;

    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.selectionClick();
        setState(() => _pressed = true);
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onPressed();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: LiquidGlassBarSurface(
          borderRadius: widget.borderRadius,
          elevated: _pressed,
          tintColor: widget.isDestructive ? const Color(0xFFEF4444) : null,
          child: SizedBox(
            height: scaledHeight,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: r.scaled(14, min: 10, max: 18)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.icon != null) ...[
                    Icon(
                      widget.icon,
                      size: r.scaled(18, min: 16, max: 20),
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
                        fontSize: r.scaled(14.5, min: 12.5, max: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PolicyPage extends StatefulWidget {
  final int initialTab;
  final String? title;
  final String? content;

  const PolicyPage({
    super.key,
    this.initialTab = 0,
    this.title,
    this.content,
  });

  @override
  State<PolicyPage> createState() => _PolicyPageState();
}

class _PolicySection {
  final String heading;
  final String body;
  const _PolicySection(this.heading, this.body);
}

class _PolicyPageState extends State<PolicyPage> {
  late int _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 2);
  }

  List<_PolicySection> _sectionsForTab(bool isAr) {
    if (_tab == 1) {
      return isAr
          ? const [
              _PolicySection('تأكيد الحجز', 'يتم تثبيت حجز الملعب بعد مراجعة صورة إيصال التحويل من إدارة المنشأة.'),
              _PolicySection('الالتزام بالموعد', 'يرجى الحضور قبل بداية الموعد بعشر دقائق مع إظهار تذكرة الـ QR.'),
              _PolicySection('سياسة الاسترداد', 'يحق للاعب طلب الاسترداد قبل موعد المباراة بـ 48 ساعة على الأقل.'),
              _PolicySection('التواصل', 'للاستفسار يرجى مراسلة support@yallamatch.app.'),
            ]
          : const [
              _PolicySection('Booking confirmation', 'Your court slot is held pending payment receipt verification by the venue team.'),
              _PolicySection('Arrival & check-in', 'Arrive 10 minutes before kickoff with your QR pass ready at the gate.'),
              _PolicySection('Refund window', 'Refund requests can be submitted online more than 48 hours before kickoff.'),
              _PolicySection('Contact', 'Questions about booking terms can be sent to support@yallamatch.app.'),
            ];
    }

    if (_tab == 2) {
      return isAr
          ? const [
              _PolicySection('الملكية الفكرية', 'جميع العلامات التجارية والتصميمات والبرمجيات الخاصة بـ Yalla Match محفوظة.'),
              _PolicySection('الاستخدام المصرح', 'يُمنح المستخدم ترخيصاً شخصياً للاستفادة من خدمات حجز الملاعب فقط.'),
              _PolicySection('الحقوق', '© 2026 YALLA MATCH. جميع الحقوق محفوظة.'),
            ]
          : const [
              _PolicySection('Ownership', 'All Yalla Match trademarks, visual designs, and platform software remain protected.'),
              _PolicySection('Permitted use', 'Players are granted a personal, non-commercial license to book courts and track passes.'),
              _PolicySection('Copyright', '© 2026 YALLA MATCH. All rights reserved.'),
            ];
    }

    return isAr
        ? const [
            _PolicySection('البيانات التي نجمعها', 'نجمع الاسم ورقم الموبايل والبريد الإلكتروني وصور إيصالات الدفع المرفوعة لتأكيد الحجز.'),
            _PolicySection('كيفية الاستخدام', 'تُستخدم بياناتك لحجز الملاعب ومراجعة المدفوعات وإصدار تذكرة الـ QR ومعالجة طلبات الاسترداد.'),
            _PolicySection('خياراتك', 'يمكنك تسجيل الخروج أو تغيير لغة التطبيق في أي وقت، أو طلب حذف سجل حجوزاتك من المنشأة.'),
            _PolicySection('التواصل', 'للاستفسارات الخاصة بالخصوصية راسل support@yallamatch.app.'),
          ]
        : const [
            _PolicySection('Information we collect', 'We collect your name, mobile number, email and the payment receipts you upload to confirm a booking.'),
            _PolicySection('How we use it', 'Your details are used to reserve courts, verify payments, issue your QR pass and process refund requests.'),
            _PolicySection('Your choices', 'You can sign out at any time, change the app language, or ask the venue to remove your booking history.'),
            _PolicySection('Contact', 'Questions about this policy can be sent to support@yallamatch.app.'),
          ];
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;
    final headerTitles = isAr
        ? const ['سياسة الخصوصية', 'الشروط والأحكام', 'حقوق النشر']
        : const ['Privacy Policy', 'Terms & Conditions', 'Copyright'];
    final chipLabels = isAr
        ? const ['الخصوصية', 'الشروط', 'الحقوق']
        : const ['Privacy', 'Terms', 'Copyright'];
    final sections = _sectionsForTab(isAr);

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LiquidGlassPillHeader(
                title: widget.title ?? headerTitles[_tab],
              ),
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 660,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      r.pageHorizontalPadding,
                      r.scaled(6, min: 4, max: 10),
                      r.pageHorizontalPadding,
                      r.scaled(24, min: 18, max: 32),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [

                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(3, (index) {
                      final selected = _tab == index;
                      return GestureDetector(
                        onTap: () => setState(() => _tab = index),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: EdgeInsets.symmetric(
                            horizontal: r.scaled(14, min: 11, max: 18),
                            vertical: r.scaled(6, min: 5, max: 8),
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            color: selected
                                ? AppTheme.turfGreen.withValues(alpha: 0.22)
                                : Colors.white.withValues(alpha: 0.06),
                            border: Border.all(
                              color: selected
                                  ? AppTheme.turfGreen.withValues(alpha: 0.72)
                                  : Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Text(
                            chipLabels[index],
                            style: TextStyle(
                              color: selected ? AppTheme.turfGreenLight : Colors.white60,
                              fontWeight: FontWeight.w700,
                              fontSize: r.scaled(12.5, min: 11, max: 14),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  SizedBox(height: r.scaled(14, min: 10, max: 18)),

                  LiquidGlassCard(
                    borderRadius: 24,
                    isSelected: true,
                    borderColor: AppTheme.turfGreen.withValues(alpha: 0.30),
                    padding: EdgeInsets.all(r.scaled(18, min: 14, max: 22)),
                    child: widget.content != null
                        ? Text(
                            widget.content!,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: r.scaled(13.5, min: 12, max: 15),
                              height: 1.5,
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isAr ? 'آخر تحديث: 1 ديسمبر 2026' : 'Last updated 1 December 2026',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: r.scaled(12, min: 11, max: 13.5),
                                ),
                              ),
                              SizedBox(height: r.scaled(14, min: 10, max: 18)),
                              ...sections.map(
                                (section) => Padding(
                                  padding: EdgeInsets.only(bottom: r.scaled(16, min: 12, max: 20)),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        section.heading,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: r.scaled(15, min: 13.5, max: 17),
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        section.body,
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: r.scaled(13, min: 12, max: 14.5),
                                          height: 1.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
                    ),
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
