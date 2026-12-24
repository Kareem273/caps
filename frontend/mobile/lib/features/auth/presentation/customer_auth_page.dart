import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/core/utils/phone_validation.dart';
import 'package:yalla_match/features/courts/presentation/home_page.dart';
import 'package:yalla_match/features/profile/presentation/referee_matches_page.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class CustomerAuthPage extends StatefulWidget {
  final bool initialIsSignUp;

  const CustomerAuthPage({super.key, this.initialIsSignUp = false});

  @override
  State<CustomerAuthPage> createState() => _CustomerAuthPageState();
}

class _CustomerAuthPageState extends State<CustomerAuthPage> {
  late bool _isSignUp;
  String _selectedGender = 'Male';
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  bool _submitPressed = false;
  String? _error;

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _isSignUp = widget.initialIsSignUp;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isAr = AppLanguageManager.isArabic;
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (_isSignUp) {
      if (_nameCtrl.text.trim().isEmpty) {
        setState(() => _error = isAr ? 'الاسم الكامل مطلوب.' : 'Full name is required.');
        return;
      }
      final phoneError = validateEgyptianMobile(_phoneCtrl.text.trim(), required: true);
      if (phoneError != null) {
        setState(() => _error = phoneError);
        return;
      }
    }

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = isAr ? 'أدخل بريداً إلكترونياً صحيحاً.' : 'Please enter a valid email address.');
      return;
    }

    if (password.length < 8) {
      setState(() => _error = isAr
          ? 'كلمة المرور يجب أن تكون 8 أحرف على الأقل وتحتوي على رقم.'
          : 'Password needs at least 8 characters and one number.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final guestSession = await CustomerSession.getOrCreate();
      final result = _isSignUp
          ? await ApiService.registerCustomer(
              name: _nameCtrl.text.trim(),
              phone: _phoneCtrl.text.trim(),
              email: email,
              password: password,
              gender: _selectedGender,
              customerSessionId: guestSession,
            )
          : await ApiService.loginCustomer(
              email: email,
              password: password,
              customerSessionId: guestSession,
            );

      final profile = CustomerAuthProfile(
        id: result['id']?.toString() ?? '',
        name: result['name']?.toString() ?? _nameCtrl.text.trim(),
        email: result['email']?.toString() ?? email,
        phone: result['phone']?.toString() ?? _phoneCtrl.text.trim(),
        token: result['token']?.toString() ?? '',
        gender: result['gender']?.toString() ?? (_isSignUp ? _selectedGender : null),
      );
      await CustomerSession.saveAuth(profile);

      if (!mounted) return;
      if (_isSignUp && result['requiresEmailVerification'] == true) {
        final preview = result['verificationCodePreview']?.toString();
        await _showEmailVerificationModal(
          profile.email,
          preview,
          AppLanguageManager.isArabic,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => HomePage(userId: guestSession)),
        (route) => false,
      );
    } catch (e) {
      if (!_isSignUp) {
        try {
          final staffRes = await ApiService.adminLogin(email, password);
          final role = (staffRes['role'] ?? staffRes['Role'] ?? '').toString().toLowerCase();
          final token = (staffRes['token'] ?? staffRes['Token'] ?? '').toString();
          if (role == 'referee' && token.isNotEmpty) {
            if (!mounted) return;
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => RefereeMatchesPage(refereeToken: token)),
            );
            return;
          }
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      final googleSignIn = GoogleSignIn(
        scopes: ['email', 'profile'],
        serverClientId:
            '643278067265-4cr6bi9vcavgg81g1vl9fesm3o06ffkc.apps.googleusercontent.com',
      );
      final account = await googleSignIn.signIn();
      if (account == null) {
        if (mounted) setState(() => _isSubmitting = false);
        return;
      }
      final auth = await account.authentication;
      final idToken = auth.idToken;
      final accessToken = auth.accessToken;
      if ((idToken == null || idToken.isEmpty) &&
          (accessToken == null || accessToken.isEmpty)) {
        throw Exception(
          AppLanguageManager.isArabic
              ? 'تعذر الحصول على رمز Google Sign-In. تأكد من إعداد Google OAuth.'
              : 'Could not retrieve Google Sign-In token. Configure your Google OAuth.',
        );
      }

      final guestSession = await CustomerSession.getOrCreate();
      final result = await ApiService.loginWithGoogle(
        customerSessionId: guestSession,
        idToken: idToken,
        accessToken: accessToken,
      );
      final profile = CustomerAuthProfile(
        id: result['id']?.toString() ?? '',
        name: result['name']?.toString() ?? account.displayName ?? '',
        email: result['email']?.toString() ?? account.email,
        phone: result['phone']?.toString() ?? '',
        token: result['token']?.toString() ?? '',
        gender: result['gender']?.toString(),
      );
      await CustomerSession.saveAuth(profile);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => HomePage(userId: guestSession)),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _showEmailVerificationModal(String email, String? previewCode, bool isAr) async {
    final codeCtrl = TextEditingController(text: previewCode ?? '');
    String? modalErr;
    bool verifying = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.bg,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isAr ? 'تأكيد البريد الإلكتروني' : 'Verify Your Email',
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isAr
                          ? 'أدخل كود التحقق المكون من 6 أرقام المرسل إلى $email'
                          : 'Enter the 6-digit verification code sent to $email',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    if (previewCode != null && previewCode.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        isAr ? 'كود التجربة (SMTP غير مفعّل): $previewCode' : 'Dev preview code: $previewCode',
                        style: const TextStyle(color: AppTheme.turfGreenLight, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ],
                    const SizedBox(height: 14),
                    TextField(
                      controller: codeCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      style: const TextStyle(color: Colors.white, letterSpacing: 4, fontSize: 18, fontWeight: FontWeight.w700),
                      decoration: InputDecoration(
                        hintText: '123456',
                        hintStyle: const TextStyle(color: Colors.white30),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    if (modalErr != null) ...[
                      const SizedBox(height: 6),
                      Text(modalErr!, style: const TextStyle(color: Colors.redAccent, fontSize: 12.5)),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () async {
                            try {
                              final r = await ApiService.resendCustomerVerification(email: email);
                              final newCode = r['verificationCodePreview']?.toString();
                              if (newCode != null && newCode.isNotEmpty) {
                                codeCtrl.text = newCode;
                              }
                            } catch (_) {}
                          },
                          child: Text(
                            isAr ? 'إعادة إرسال' : 'Resend',
                            style: const TextStyle(color: AppTheme.turfGreenLight, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => Navigator.of(sheetCtx).pop(),
                          child: Text(
                            isAr ? 'تخطي مؤقتاً' : 'Verify Later',
                            style: const TextStyle(color: Colors.white60),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.turfGreen,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: verifying
                              ? null
                              : () async {
                                  setSheetState(() {
                                    verifying = true;
                                    modalErr = null;
                                  });
                                  try {
                                    await ApiService.verifyCustomerEmail(email: email, code: codeCtrl.text);
                                    if (!sheetCtx.mounted) return;
                                    Navigator.of(sheetCtx).pop();
                                  } catch (e) {
                                    setSheetState(() {
                                      verifying = false;
                                      modalErr = e.toString().replaceFirst('Exception: ', '');
                                    });
                                  }
                                },
                          child: Text(verifying ? '...' : (isAr ? 'تأكيد' : 'Verify')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    codeCtrl.dispose();
  }

  Future<void> _continueAsGuest() async {
    final session = await CustomerSession.getOrCreate();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => HomePage(userId: session)),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;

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
                  child: SizedBox(
                    height: YallaTopBarFrame.barHeight(r),
                    child: Row(
                      children: [
                        const LiquidGlassBackButton(),
                        Expanded(
                          child: Center(
                            child: Text(
                              isAr ? 'حساب اللاعب' : 'Player Account',
                              textAlign: TextAlign.center,
                              textDirection: Directionality.of(context),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: r.scaled(20, min: 17.5, max: 24),
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: r.scaled(38, min: 34, max: 44)),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 480,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      r.pageHorizontalPadding,
                      r.scaled(6, min: 4, max: 12),
                      r.pageHorizontalPadding,
                      r.scaled(24, min: 18, max: 32),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: YallaSquircleLogo(
                            size: r.scaled(68, min: 56, max: 82),
                            borderRadius: r.scaled(20, min: 16, max: 24),
                            showGlow: false,
                          ),
                        ),
                        SizedBox(height: r.scaled(16, min: 12, max: 20)),
                        LiquidGlassBarSurface(
                          borderRadius: 28,
                          showHighlight: false,
                          padding: EdgeInsets.all(r.scaled(16, min: 13, max: 20)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _AuthModeGlassBar(
                                signInLabel: isAr ? 'تسجيل الدخول' : 'Sign In',
                                signUpLabel: isAr ? 'إنشاء حساب' : 'Create Account',
                                isSignUp: _isSignUp,
                                onSelect: (isSignUp) => setState(() {
                                  _isSignUp = isSignUp;
                                  _error = null;
                                }),
                              ),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      LiquidGlassCard(
                        borderRadius: 16,
                        borderColor: const Color(0xFFEF4444).withValues(alpha: 0.45),
                        fillColor: const Color(0xFFEF4444).withValues(alpha: 0.12),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: Color(0xFFFCA5A5),
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (_isSignUp) ...[
                      LiquidGlassTextField(
                        controller: _nameCtrl,
                        label: isAr ? 'الاسم' : 'Name',
                        hint: isAr ? 'كريم عادل' : 'Karim Adel',
                        icon: Icons.person_outline_rounded,
                      ),
                      const SizedBox(height: 12),
                      LiquidGlassTextField(
                        controller: _phoneCtrl,
                        label: isAr ? 'رقم الموبايل' : 'Mobile phone',
                        hint: '+20 10 1234 5678',
                        icon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _selectedGender = 'Male'),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                decoration: BoxDecoration(
                                  color: _selectedGender == 'Male'
                                      ? AppTheme.turfGreen.withValues(alpha: 0.22)
                                      : Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: _selectedGender == 'Male'
                                        ? AppTheme.turfGreen
                                        : Colors.white.withValues(alpha: 0.14),
                                  ),
                                ),
                                child: Text(
                                  isAr ? 'ذكر (Male)' : 'Male',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _selectedGender == 'Male' ? AppTheme.turfGreenLight : Colors.white70,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _selectedGender = 'Female'),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                decoration: BoxDecoration(
                                  color: _selectedGender == 'Female'
                                      ? Colors.pinkAccent.withValues(alpha: 0.20)
                                      : Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: _selectedGender == 'Female'
                                        ? Colors.pinkAccent
                                        : Colors.white.withValues(alpha: 0.14),
                                  ),
                                ),
                                child: Text(
                                  isAr ? 'أنثى (Female)' : 'Female',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _selectedGender == 'Female' ? Colors.pinkAccent.shade100 : Colors.white70,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    LiquidGlassTextField(
                      controller: _emailCtrl,
                      label: isAr ? 'البريد الإلكتروني' : 'Email',
                      hint: 'karim@example.com',
                      icon: Icons.mail_outline_rounded,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 12),
                    LiquidGlassTextField(
                      controller: _passwordCtrl,
                      label: isAr ? 'كلمة المرور' : 'Password',
                      hint: '••••••••••',
                      icon: Icons.lock_outline_rounded,
                      obscureText: _obscurePassword,
                      trailingWidget: GestureDetector(
                        onTap: () => setState(() => _obscurePassword = !_obscurePassword),
                        child: Icon(
                          _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          color: Colors.white60,
                          size: 19,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    GestureDetector(
                      onTapDown: _isSubmitting
                          ? null
                          : (_) {
                              HapticFeedback.selectionClick();
                              setState(() => _submitPressed = true);
                            },
                      onTapUp: _isSubmitting
                          ? null
                          : (_) {
                              setState(() => _submitPressed = false);
                              _submit();
                            },
                      onTapCancel: () {
                        if (_submitPressed) setState(() => _submitPressed = false);
                      },
                      child: AnimatedScale(
                        scale: _submitPressed ? 0.975 : 1.0,
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        child: _AuthPrimaryGlassButton(
                          label: _isSignUp
                              ? (isAr ? 'إنشاء حساب' : 'Create Account')
                              : (isAr ? 'تسجيل الدخول' : 'Sign In'),
                          icon: _isSignUp
                              ? Icons.person_add_alt_1_rounded
                              : Icons.login_rounded,
                          isLoading: _isSubmitting,
                          height: r.scaled(52, min: 46, max: 58),
                        ),
                      ),
                    ),
                    SizedBox(height: r.scaled(10, min: 8, max: 12)),
                    GestureDetector(
                      onTap: _isSubmitting ? null : _signInWithGoogle,
                      child: LiquidGlassBarSurface(
                        borderRadius: 24,
                        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.g_mobiledata_rounded, color: Colors.white, size: 24),
                            const SizedBox(width: 8),
                            Text(
                              isAr ? 'المتابعة بحساب جوجل' : 'Continue with Google',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: r.scaled(13.5, min: 12.5, max: 15),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: r.scaled(8, min: 6, max: 12)),
                    Center(
                      child: TextButton(
                        onPressed: _continueAsGuest,
                        child: Text(
                          isAr ? 'الحجز كضيف' : 'Guest',
                          style: TextStyle(
                            color: AppTheme.turfGreen,
                            fontSize: r.scaled(12.5, min: 11.5, max: 13.5),
                            fontWeight: FontWeight.w700,
                          ),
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

class _AuthModeGlassBar extends StatelessWidget {
  final String signInLabel;
  final String signUpLabel;
  final bool isSignUp;
  final ValueChanged<bool> onSelect;

  const _AuthModeGlassBar({
    required this.signInLabel,
    required this.signUpLabel,
    required this.isSignUp,
    required this.onSelect,
  });

  Widget _buildSegment({
    required String label,
    required IconData icon,
    required bool selected,
    required TextDirection labelDir,
    required double fontSize,
    required double iconSize,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.expand(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: iconSize,
                    color: selected
                        ? AppTheme.turfGreenLight
                        : Colors.white.withValues(alpha: 0.56),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      textDirection: labelDir,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.62),
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                        fontSize: fontSize,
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

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final labelDir = Directionality.of(context);
    final barHeight = r.scaled(50, min: 44, max: 56);
    final fontSize = r.scaled(13.5, min: 11.5, max: 15);
    final iconSize = r.scaled(16, min: 14, max: 18);

    return LiquidGlassBarSurface(
      borderRadius: 9999,
      showHighlight: false,
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        height: barHeight - 8,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final slotWidth = constraints.maxWidth / 2;
            return Stack(
              fit: StackFit.expand,
              children: [
                AnimatedAlign(
                  alignment: isSignUp
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutBack,
                  child: Container(
                    width: slotWidth,
                    height: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9999),
                      color: AppTheme.turfGreen.withValues(alpha: 0.20),
                      border: Border.all(
                        color: AppTheme.turfGreen.withValues(alpha: 0.45),
                        width: 1.0,
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSegment(
                        label: signInLabel,
                        icon: Icons.login_rounded,
                        selected: !isSignUp,
                        labelDir: labelDir,
                        fontSize: fontSize,
                        iconSize: iconSize,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onSelect(false);
                        },
                      ),
                      _buildSegment(
                        label: signUpLabel,
                        icon: Icons.person_add_alt_1_rounded,
                        selected: isSignUp,
                        labelDir: labelDir,
                        fontSize: fontSize,
                        iconSize: iconSize,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onSelect(true);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AuthPrimaryGlassButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isLoading;
  final double height;

  const _AuthPrimaryGlassButton({
    required this.label,
    required this.icon,
    required this.isLoading,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: AppTheme.turfGreen.withValues(alpha: 0.24),
        border: Border.all(
          color: AppTheme.turfGreen.withValues(alpha: 0.52),
          width: 1.15,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Center(
        child: isLoading
            ? SizedBox(
                width: r.scaled(22, min: 18, max: 24),
                height: r.scaled(22, min: 18, max: 24),
                child: const CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.4,
                ),
              )
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      color: Colors.white,
                      size: r.scaled(19, min: 17, max: 22),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: r.scaled(15.5, min: 14, max: 17),
                          fontWeight: FontWeight.w800,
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
