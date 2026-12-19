import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/features/auth/presentation/customer_auth_page.dart';
import 'package:yalla_match/features/bookings/presentation/booking_confirmed_page.dart';
import 'package:yalla_match/features/bookings/presentation/payment_transfer_page.dart';
import 'package:yalla_match/features/landing/presentation/landing_page.dart';
import 'package:yalla_match/features/notifications/presentation/notifications_page.dart';
import 'package:yalla_match/features/profile/presentation/player_profile_page.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class PlayerAccountPage extends StatefulWidget {
  const PlayerAccountPage({super.key});

  @override
  State<PlayerAccountPage> createState() => _PlayerAccountPageState();
}

class _PlayerAccountPageState extends State<PlayerAccountPage> {
  List<Map<String, dynamic>> _bookings = [];
  bool _loadingBookings = true;
  int _avatarVersion = 0;
  bool _uploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    _loadBookings();
  }

  Future<void> _loadBookings({bool forceRefresh = false}) async {
    if (_bookings.isEmpty || forceRefresh) {
      setState(() => _loadingBookings = _bookings.isEmpty);
    }
    try {
      final session = await CustomerSession.getOrCreate();
      final list = await ApiService.getReservations(
        customerSessionId: session,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _bookings = list
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loadingBookings = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingBookings = false);
    }
  }

  Future<void> _showBookingDetailsSheet(Map<String, dynamic> booking, bool isAr) async {
    final courtName = booking['courtName']?.toString() ?? 'Court';
    final date = booking['date']?.toString() ?? '';
    final fromHour = int.tryParse(booking['fromHour']?.toString() ?? '');
    final toHour = int.tryParse(booking['toHour']?.toString() ?? '');
    final status = booking['status']?.toString() ?? 'Pending';
    final paymentStatus = booking['paymentStatus']?.toString() ?? status;
    final price = booking['price']?.toString() ?? booking['totalPrice']?.toString() ?? '0';
    final trackingCode = booking['trackingCode']?.toString() ?? '-';
    final qrToken = booking['qrToken']?.toString() ?? '-';
    final isRecorded = booking['isRecorded'] == true;
    final isAwaitingPayment = status.toLowerCase() == 'awaitingpaymentscreenshot';
    final timeText = fromHour != null
        ? '$date · ${fromHour.toString().padLeft(2, '0')}:00–${((toHour ?? fromHour) + 1).toString().padLeft(2, '0')}:00'
        : date;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          decoration: BoxDecoration(
            color: AppTheme.bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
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
                courtName,
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(timeText, style: const TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 14),
              LiquidGlassBarSurface(
                borderRadius: 18,
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    _DetailRow(label: isAr ? 'السعر' : 'Total Price', value: 'EGP $price'),
                    const SizedBox(height: 8),
                    _DetailRow(label: isAr ? 'حالة الحجز' : 'Booking Status', value: status),
                    const SizedBox(height: 8),
                    _DetailRow(label: isAr ? 'حالة الدفع' : 'Payment Status', value: paymentStatus),
                    const SizedBox(height: 8),
                    _DetailRow(
                      label: isAr ? 'التصوير' : 'Recording',
                      value: isRecorded
                          ? (isAr ? 'مُسجلة بالفيديو' : 'Recorded')
                          : (isAr ? 'بدون تسجيل' : 'Not Recorded'),
                    ),
                    const SizedBox(height: 8),
                    _DetailRow(label: isAr ? 'كود المتابعة' : 'Tracking Code', value: trackingCode),
                    const SizedBox(height: 8),
                    _DetailRow(label: 'QR Token', value: qrToken),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _AccountGlassButton(
                      label: isAr ? 'إغلاق' : 'Close',
                      height: 44,
                      borderRadius: 16,
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _AccountGlassButton(
                      label: isAwaitingPayment
                          ? (isAr ? 'أكمل الدفع' : 'Pay Now')
                          : (isAr ? 'عرض التذكرة' : 'View Ticket'),
                      isPrimary: true,
                      height: 44,
                      borderRadius: 16,
                      onPressed: () async {
                        Navigator.of(sheetCtx).pop();
                        if (isAwaitingPayment) {
                          final session = await CustomerSession.getOrCreate();
                          if (!mounted) return;
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PaymentTransferPage(
                                reservation: booking,
                                customerSessionId: session,
                              ),
                            ),
                          );
                        } else {
                          if (!mounted) return;
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => BookingConfirmedPage(reservation: booking),
                            ),
                          );
                        }
                        if (mounted) _loadBookings();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickAndUploadAvatar(CustomerAuthProfile auth, bool isAr) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isAr ? 'تعذر قراءة الصورة.' : 'Could not read image bytes.')),
        );
      }
      return;
    }

    setState(() => _uploadingAvatar = true);
    try {
      final session = await CustomerSession.getOrCreate();
      await ApiService.uploadCustomerAvatar(
        customerSessionId: session,
        bytes: bytes,
        filename: picked.name,
      );
      if (!mounted) return;
      setState(() {
        _avatarVersion = DateTime.now().millisecondsSinceEpoch;
        _uploadingAvatar = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isAr ? 'تم تحديث صورة الحساب بنجاح.' : 'Profile photo updated.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadingAvatar = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _showEditProfileSheet(CustomerAuthProfile auth, bool isAr) async {
    final nameCtrl = TextEditingController(text: auth.name);
    final phoneCtrl = TextEditingController(text: auth.phone);
    bool saving = false;
    String selectedGender = auth.gender ?? 'Male';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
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
                  border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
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
                      isAr ? 'تعديل بيانات الحساب' : 'Edit Profile Data',
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: isAr ? 'الاسم' : 'Full Name',
                        labelStyle: const TextStyle(color: Colors.white70),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: isAr ? 'رقم الموبايل' : 'Phone Number',
                        labelStyle: const TextStyle(color: Colors.white70),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setSheetState(() => selectedGender = 'Male'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: selectedGender == 'Male'
                                    ? AppTheme.turfGreen.withValues(alpha: 0.22)
                                    : Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: selectedGender == 'Male'
                                      ? AppTheme.turfGreen
                                      : Colors.white.withValues(alpha: 0.14),
                                ),
                              ),
                              child: Text(
                                isAr ? 'ذكر (Male)' : 'Male',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: selectedGender == 'Male' ? AppTheme.turfGreenLight : Colors.white70,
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
                            onTap: () => setSheetState(() => selectedGender = 'Female'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: selectedGender == 'Female'
                                    ? Colors.pinkAccent.withValues(alpha: 0.20)
                                    : Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: selectedGender == 'Female'
                                      ? Colors.pinkAccent
                                      : Colors.white.withValues(alpha: 0.14),
                                ),
                              ),
                              child: Text(
                                isAr ? 'أنثى (Female)' : 'Female',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: selectedGender == 'Female' ? Colors.pinkAccent.shade100 : Colors.white70,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: _AccountGlassButton(
                            label: isAr ? 'إلغاء' : 'Cancel',
                            height: 44,
                            borderRadius: 16,
                            onPressed: () => Navigator.of(sheetCtx).pop(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _AccountGlassButton(
                            label: saving ? (isAr ? 'جاري الحفظ...' : 'Saving...') : (isAr ? 'حفظ' : 'Save'),
                            isPrimary: true,
                            height: 44,
                            borderRadius: 16,
                            onPressed: () async {
                              if (saving) return;
                              setSheetState(() => saving = true);
                              try {
                                final session = await CustomerSession.getOrCreate();
                                final updated = await ApiService.updateCustomerProfile(
                                  customerSessionId: session,
                                  name: nameCtrl.text,
                                  phone: phoneCtrl.text,
                                  gender: selectedGender,
                                );
                                await CustomerSession.saveAuth(
                                  CustomerAuthProfile(
                                    id: auth.id,
                                    name: updated['name']?.toString() ?? nameCtrl.text.trim(),
                                    email: updated['email']?.toString() ?? auth.email,
                                    phone: updated['phone']?.toString() ?? phoneCtrl.text.trim(),
                                    token: auth.token,
                                    gender: updated['gender']?.toString() ?? selectedGender,
                                  ),
                                );
                                if (!sheetCtx.mounted) return;
                                Navigator.of(sheetCtx).pop();
                              } catch (e) {
                                setSheetState(() => saving = false);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
                                );
                              }
                            },
                          ),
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

    nameCtrl.dispose();
    phoneCtrl.dispose();
  }

  Future<void> _signOut() async {
    await CustomerSession.clearAuth();
    ApiService.setCustomerToken(null);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LandingPage()),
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
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YallaTabHeader(
                title: isAr ? 'حساب اللاعب' : 'Player Account',
                allowBack: true,
                showAccountButton: false,
                trailingBackButton: true,
              ),
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 680,
                  child: RefreshIndicator(
                    color: AppTheme.turfGreen,
                    onRefresh: () => _loadBookings(forceRefresh: true),
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        r.pageHorizontalPadding,
                        r.scaled(6, min: 4, max: 10),
                        r.pageHorizontalPadding,
                        r.bottomNavClearance,
                      ),
                      children: [

                  ValueListenableBuilder<CustomerAuthProfile?>(
                    valueListenable: CustomerSession.authNotifier,
                    builder: (context, auth, _) {
                      if (auth != null) {
                        final initial = auth.name.trim().isNotEmpty
                            ? auth.name.trim()[0].toUpperCase()
                            : auth.email[0].toUpperCase();
                        final avatarSize = r.scaled(48, min: 42, max: 56);
                        return LiquidGlassBarSurface(
                          borderRadius: 24,
                          padding: EdgeInsets.all(r.scaled(18, min: 14, max: 22)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  GestureDetector(
                                    onTap: _uploadingAvatar ? null : () => _pickAndUploadAvatar(auth, isAr),
                                    child: Stack(
                                      children: [
                                        Container(
                                          width: avatarSize,
                                          height: avatarSize,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: AppTheme.turfGreen.withValues(alpha: 0.14),
                                            border: Border.all(color: AppTheme.turfGreen, width: 1.4),
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          alignment: Alignment.center,
                                          child: auth.id.isNotEmpty
                                              ? Image.network(
                                                  ApiService.customerAvatarUrl(auth.id, version: _avatarVersion),
                                                  width: avatarSize,
                                                  height: avatarSize,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, _, _) => Text(
                                                    initial,
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: r.scaled(19, min: 16, max: 22),
                                                      fontWeight: FontWeight.w900,
                                                    ),
                                                  ),
                                                )
                                              : Text(
                                                  initial,
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: r.scaled(19, min: 16, max: 22),
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                        ),
                                        Positioned(
                                          right: 0,
                                          bottom: 0,
                                          child: Container(
                                            width: 19,
                                            height: 19,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: AppTheme.turfGreen,
                                              border: Border.all(color: AppTheme.bg, width: 1.5),
                                            ),
                                            child: _uploadingAvatar
                                                ? const Padding(
                                                    padding: EdgeInsets.all(3),
                                                    child: CircularProgressIndicator(
                                                      strokeWidth: 1.5,
                                                      color: Colors.white,
                                                    ),
                                                  )
                                                : const Icon(
                                                    Icons.camera_alt_rounded,
                                                    size: 11,
                                                    color: Colors.white,
                                                  ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(width: r.scaled(14, min: 10, max: 16)),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          auth.name.isNotEmpty ? auth.name : 'Player Account',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: r.scaled(16.5, min: 14.5, max: 18.5),
                                            fontWeight: FontWeight.w800,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          auth.email,
                                          style: TextStyle(
                                            color: Colors.white60,
                                            fontSize: r.scaled(12.5, min: 11, max: 14),
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        if (auth.phone.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            auth.phone,
                                            style: TextStyle(
                                              color: AppTheme.turfGreenLight,
                                              fontSize: r.scaled(12, min: 11, max: 13.5),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () => _showEditProfileSheet(auth, isAr),
                                    child: StatusPillBadge(label: isAr ? 'تعديل' : 'Edit'),
                                  ),
                                ],
                              ),
                              SizedBox(height: r.scaled(16, min: 12, max: 20)),
                              Row(
                                children: [
                                  Expanded(
                                    child: _AccountGlassButton(
                                      label: isAr ? 'تبديل الحساب' : 'Switch Account',
                                      height: 44,
                                      borderRadius: 16,
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => const CustomerAuthPage(initialIsSignUp: false),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _AccountGlassButton(
                                      label: isAr ? 'تسجيل الخروج' : 'Sign Out',
                                      isDestructive: true,
                                      height: 44,
                                      borderRadius: 16,
                                      onPressed: _signOut,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _AccountGlassButton(
                                      label: isAr ? 'الإحصائيات والفيديوهات' : 'Stats & Videos',
                                      height: 44,
                                      borderRadius: 16,
                                      onPressed: () {
                                        if (auth.id.isEmpty) return;
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => PlayerProfilePage(customerId: auth.id),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _AccountGlassButton(
                                      label: isAr ? 'الإشعارات' : 'Notifications',
                                      height: 44,
                                      borderRadius: 16,
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => const NotificationsPage(),
                                          ),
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

                      final guestAvatarSize = r.scaled(46, min: 40, max: 54);
                      return LiquidGlassBarSurface(
                        borderRadius: 24,
                        padding: EdgeInsets.all(r.scaled(18, min: 14, max: 22)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: guestAvatarSize,
                                  height: guestAvatarSize,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppTheme.turfGreen.withValues(alpha: 0.14),
                                    border: Border.all(color: AppTheme.turfGreen, width: 1.2),
                                  ),
                                  child: Icon(
                                    Icons.person_outline_rounded,
                                    color: AppTheme.turfGreenLight,
                                    size: r.scaled(22, min: 19, max: 26),
                                  ),
                                ),
                                SizedBox(width: r.scaled(14, min: 10, max: 16)),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isAr ? 'أنت تتصفح كضيف' : 'Browsing as Guest',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: r.scaled(16, min: 14.5, max: 18),
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        isAr
                                            ? 'سجّل دخولك أو أنشئ حساباً لحفظ حجوزاتك ومزامنتها'
                                            : 'Sign in or create a player account to sync bookings',
                                        style: TextStyle(
                                          color: Colors.white60,
                                          fontSize: r.scaled(12.5, min: 11.5, max: 14),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: r.scaled(16, min: 12, max: 20)),
                            _AccountGlassButton(
                              label: isAr ? 'تسجيل دخول اللاعب' : 'Player Sign In',
                              isPrimary: true,
                              height: 48,
                              borderRadius: 20,
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const CustomerAuthPage(initialIsSignUp: false),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 10),
                            _AccountGlassButton(
                              label: isAr ? 'إنشاء حساب جديد' : 'Create Player Account',
                              height: 46,
                              borderRadius: 20,
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const CustomerAuthPage(initialIsSignUp: true),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 10),
                            _AccountGlassButton(
                              label: isAr ? 'الخروج من وضع الضيف' : 'Exit Guest Mode',
                              icon: Icons.exit_to_app_rounded,
                              isDestructive: true,
                              height: 44,
                              borderRadius: 20,
                              onPressed: _signOut,
                            ),
                          ],
                        ),
                      );
                    },
                  ),

                  SizedBox(height: r.scaled(22, min: 16, max: 26)),
                  Text(
                    isAr ? 'حجوزاتي' : 'My Bookings',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: r.scaled(16, min: 14.5, max: 18.5),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (_loadingBookings)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: CircularProgressIndicator(color: AppTheme.turfGreen)),
                    )
                  else if (_bookings.isEmpty)
                    LiquidGlassBarSurface(
                      borderRadius: 20,
                      padding: EdgeInsets.all(r.scaled(20, min: 16, max: 24)),
                      child: Text(
                        isAr
                            ? 'لا توجد حجوزات مسجّلة على هذا الحساب حتى الآن.'
                            : 'No reservations found for this account yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white60,
                          fontSize: r.scaled(13, min: 12, max: 14.5),
                        ),
                      ),
                    )
                  else
                    ..._bookings.map((booking) {
                      final courtName = booking['courtName']?.toString() ?? 'Court';
                      final date = booking['date']?.toString() ?? '';
                      final fromHour = int.tryParse(booking['fromHour']?.toString() ?? '');
                      final toHour = int.tryParse(booking['toHour']?.toString() ?? '');
                      final status = booking['status']?.toString() ?? 'Pending';
                      final price = booking['price']?.toString() ?? '0';
                      final timeText = fromHour != null
                          ? '$date · ${fromHour.toString().padLeft(2, '0')}:00–${((toHour ?? fromHour) + 1).toString().padLeft(2, '0')}:00'
                          : date;
                      final isAwaitingPayment = status.toLowerCase() == 'awaitingpaymentscreenshot';
                      final statusLabel = isAwaitingPayment
                          ? (isAr ? 'أكمل الدفع' : 'Complete payment')
                          : status;
                      final tone = status.toLowerCase().contains('confirm') || status.toLowerCase().contains('check')
                          ? StatusPillTone.emerald
                          : status.toLowerCase().contains('cancel') || status.toLowerCase().contains('reject')
                              ? StatusPillTone.red
                              : StatusPillTone.amber;

                      return _AccountBookingCard(
                        courtName: courtName,
                        subtitle: '$timeText · EGP $price',
                        status: statusLabel,
                        tone: tone,
                        onTap: () => _showBookingDetailsSheet(booking, isAr),
                      );
                    }),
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

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _AccountGlassButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onPressed;
  final bool isPrimary;
  final bool isDestructive;
  final double height;
  final double borderRadius;

  const _AccountGlassButton({
    required this.label,
    this.icon,
    required this.onPressed,
    this.isPrimary = false,
    this.isDestructive = false,
    this.height = 46,
    this.borderRadius = 20,
  });

  @override
  State<_AccountGlassButton> createState() => _AccountGlassButtonState();
}

class _AccountGlassButtonState extends State<_AccountGlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final scaledHeight = r.scaled(widget.height, min: widget.height * 0.88, max: widget.height * 1.12);
    final Color? buttonTint = widget.isDestructive
        ? const Color(0xFFEF4444)
        : widget.isPrimary
            ? AppTheme.turfGreen
            : null;
    final Color fg = widget.isDestructive
        ? const Color(0xFFFCA5A5)
        : Colors.white;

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
          elevated: _pressed || widget.isPrimary,
          tintColor: buttonTint,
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

class _AccountBookingCard extends StatefulWidget {
  final String courtName;
  final String subtitle;
  final String status;
  final StatusPillTone tone;
  final VoidCallback onTap;

  const _AccountBookingCard({
    required this.courtName,
    required this.subtitle,
    required this.status,
    required this.tone,
    required this.onTap,
  });

  @override
  State<_AccountBookingCard> createState() => _AccountBookingCardState();
}

class _AccountBookingCardState extends State<_AccountBookingCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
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
            borderRadius: 20,
            elevated: _pressed,
            padding: EdgeInsets.all(r.scaled(15, min: 12, max: 18)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.courtName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: r.scaled(14.5, min: 13, max: 16.5),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white60,
                          fontSize: r.scaled(12, min: 11, max: 13.5),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPillBadge(label: widget.status, tone: widget.tone),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
