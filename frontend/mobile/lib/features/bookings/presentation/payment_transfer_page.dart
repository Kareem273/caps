import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/notifications/notification_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/core/utils/phone_validation.dart';
import 'package:yalla_match/features/bookings/presentation/booking_confirmed_page.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class PaymentTransferPage extends StatefulWidget {
  final Map<String, dynamic> reservation;
  final String customerSessionId;

  const PaymentTransferPage({
    super.key,
    required this.reservation,
    required this.customerSessionId,
  });

  @override
  State<PaymentTransferPage> createState() => _PaymentTransferPageState();
}

class _PaymentTransferPageState extends State<PaymentTransferPage> {
  bool isUploading = false;
  bool isConfirming = false;
  bool showConfirmButton = false;
  String? _uploadedFileName;
  String? _uploadedFileSizeLabel;
  String? message;
  Map<String, dynamic>? approvedReservation;

  late int _remainingSeconds;
  Timer? _countdownTimer;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final reservation = widget.reservation;
    final profile = CustomerSession.authNotifier.value;
    _nameController.text = reservation['customerName']?.toString().trim().isNotEmpty == true
        ? reservation['customerName'].toString()
        : (profile?.name ?? '');
    _phoneController.text = reservation['customerPhone']?.toString().trim().isNotEmpty == true
        ? reservation['customerPhone'].toString()
        : (profile?.phone ?? '');
    final screenshot = reservation['paymentScreenshotUrl'] ?? reservation['paymentConfirmation']?['screenshotPath'];
    final hasScreenshot = reservation['hasPaymentScreenshot'] == true || screenshot != null;
    if (hasScreenshot) {
      showConfirmButton = true;
      _uploadedFileName = screenshot != null ? screenshot.toString().split('/').last : 'receipt.jpg';
    }

    _remainingSeconds = _computeInitialRemainingSeconds(reservation);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remainingSeconds > 0) {
        setState(() => _remainingSeconds -= 1);
      }
    });
  }

  int _computeInitialRemainingSeconds(Map<String, dynamic> reservation) {
    final createdRaw = reservation['createdAtUtc']?.toString();
    if (createdRaw != null) {
      final created = DateTime.tryParse(createdRaw)?.toUtc();
      if (created != null) {
        final expiry = created.add(const Duration(minutes: 10));
        final diff = expiry.difference(DateTime.now().toUtc()).inSeconds;
        if (diff > 0 && diff <= 600) return diff;
        if (diff <= 0) return 0;
      }
    }
    return 600;
  }

  String _formatCountdown(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> uploadScreenshot() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (picked == null) return;

    setState(() {
      isUploading = true;
      showConfirmButton = false;
      message = null;
    });

    try {
      final bytes = await picked.readAsBytes();
      final fileName = picked.name.isNotEmpty ? picked.name : 'payment-confirmation.png';
      final sizeBytes = bytes.length;
      final sizeLabel = sizeBytes >= 1024 * 1024
          ? '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
          : '${(sizeBytes / 1024).ceil()} KB';
      final activationTournamentId = widget.reservation['tournamentActivationId']?.toString();
      final openMatchId = widget.reservation['openMatchId']?.toString();
      final openMatchPlayerId = widget.reservation['openMatchPlayerId']?.toString();
      final tournamentId = widget.reservation['tournamentId']?.toString();
      final teamId = widget.reservation['teamId']?.toString();
      final result = (openMatchId != null && openMatchPlayerId != null)
          ? await ApiService.uploadOpenMatchPlayerScreenshot(
              openMatchId: openMatchId,
              playerId: openMatchPlayerId,
              customerSessionId: widget.customerSessionId,
              fileName: fileName,
              bytes: bytes,
              path: picked.path,
            )
          : activationTournamentId != null
          ? await ApiService.uploadTournamentActivationScreenshot(
              tournamentId: activationTournamentId,
              customerSessionId: widget.customerSessionId,
              fileName: fileName,
              bytes: bytes,
              path: picked.path,
            )
          : (tournamentId != null && teamId != null)
              ? await ApiService.uploadTournamentTeamScreenshot(
                  tournamentId: tournamentId,
                  teamId: teamId,
                  customerSessionId: widget.customerSessionId,
                  fileName: fileName,
                  bytes: bytes,
                  path: picked.path,
                )
              : await ApiService.uploadPaymentScreenshot(
                  reservationId: widget.reservation['id'].toString(),
                  customerSessionId: widget.customerSessionId,
                  fileName: fileName,
                  bytes: bytes,
                  path: picked.path,
                );
      if (!mounted) return;
      setState(() {
        approvedReservation = result;
        showConfirmButton = true;
        _uploadedFileName = fileName;
        _uploadedFileSizeLabel = sizeLabel;
        message = null;
      });
      NotificationService.checkNow();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        showConfirmButton = false;
        message = 'Upload failed: $e';
      });
    } finally {
      if (mounted) setState(() => isUploading = false);
    }
  }

  Future<void> confirmBooking() async {
    final isAr = AppLanguageManager.isArabic;
    if (!showConfirmButton) {
      setState(() {
        message = isAr
            ? 'يرجى رفع صورة إيصال التحويل أولاً قبل التأكيد.'
            : 'Please upload your receipt screenshot before confirming.';
      });
      return;
    }

    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();

    if (name.isEmpty) {
      setState(() => message = isAr ? 'من فضلك أدخل الاسم.' : 'Please enter your name before confirming.');
      return;
    }

    final phoneError = validateEgyptianMobile(phone, required: true);
    if (phoneError != null) {
      setState(() => message = phoneError);
      return;
    }

    setState(() {
      isConfirming = true;
      message = null;
    });

    try {
      final reservation = approvedReservation ?? widget.reservation;
      final isTournamentPayment =
          widget.reservation['openMatchId'] != null ||
          widget.reservation['tournamentActivationId'] != null ||
          (widget.reservation['tournamentId'] != null && widget.reservation['teamId'] != null);
      if (!isTournamentPayment) {
        await ApiService.updateReservationCustomer(
          reservationId: reservation['id'].toString(),
          customerSessionId: widget.customerSessionId,
          customerName: name,
          customerPhone: phone,
        );
      }
      final mergedReservation = Map<String, dynamic>.from(widget.reservation)
        ..addAll(reservation)
        ..['customerName'] = name
        ..['customerPhone'] = phone;
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => BookingConfirmedPage(reservation: mergedReservation)),
        (route) => false,
      );
    } catch (e) {
      if (mounted) {
        setState(() => message = 'Could not save customer details: $e');
      }
    } finally {
      if (mounted) setState(() => isConfirming = false);
    }
  }

  void _copyToClipboard(String text) {
    final isAr = AppLanguageManager.isArabic;
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(isAr ? 'تم نسخ رقم التحويل' : 'Copied to clipboard!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;
    final reservation = approvedReservation ?? widget.reservation;
    final paymentPhone = reservation['courtPaymentPhone']?.toString() ?? '010 1234 5678';
    final price = reservation['totalPrice'] ?? reservation['price'] ?? 250;

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YallaTabHeader(
                title: isAr ? 'الدفع' : 'Payment',
                showLogo: false,
                showAccountButton: false,
              ),
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 540,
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

                  // Featured Transfer Card with Held Timer Badge
                  LiquidGlassBarSurface(
                    borderRadius: 22,
                    padding: EdgeInsets.all(r.scaled(16, min: 13, max: 20)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                isAr ? 'حوّل مبلغ EGP $price' : 'Transfer EGP $price',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: r.scaled(16, min: 14, max: 18),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusPillBadge(
                              label: isAr
                                  ? 'معلّق ${_formatCountdown(_remainingSeconds)}'
                                  : 'Held ${_formatCountdown(_remainingSeconds)}',
                              leadingIcon: Icons.access_time_rounded,
                              tone: StatusPillTone.amber,
                              padding: EdgeInsets.symmetric(
                                horizontal: r.scaled(10, min: 8, max: 12),
                                vertical: 4,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          isAr
                              ? 'أرسل المبلغ عبر فودافون كاش إلى رقم الملعب ثم ارفع صورة الإيصال.'
                              : 'Send the amount by Vodafone Cash to the venue number, then upload your receipt.',
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: r.scaled(12.5, min: 11.5, max: 14),
                            height: 1.45,
                          ),
                        ),
                        SizedBox(height: r.scaled(14, min: 10, max: 16)),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _copyToClipboard(paymentPhone);
                          },
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: r.scaled(15, min: 12, max: 18),
                              vertical: r.scaled(13, min: 10, max: 16),
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    paymentPhone,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: r.scaled(18, min: 15.5, max: 21),
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.copy_rounded,
                                  color: AppTheme.turfGreen,
                                  size: r.scaled(19, min: 17, max: 22),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: r.scaled(14, min: 10, max: 16)),

                  LiquidGlassTextField(
                    controller: _nameController,
                    label: isAr ? 'الاسم' : 'Name',
                    hint: isAr ? 'كريم عادل' : 'Karim Adel',
                    icon: Icons.person_outline_rounded,
                  ),
                  const SizedBox(height: 12),
                  LiquidGlassTextField(
                    controller: _phoneController,
                    label: isAr ? 'رقم الهاتف' : 'Phone',
                    hint: '010 1234 5678',
                    icon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                  ),
                  SizedBox(height: r.scaled(14, min: 10, max: 16)),

                  // Receipt Upload / Attached Bar
                  _PaymentUploadGlassCard(
                    isUploading: isUploading,
                    isAttached: showConfirmButton,
                    title: showConfirmButton
                        ? (_uploadedFileName ?? 'receipt.jpg')
                        : (isAr ? 'رفع صورة الإيصال' : 'Upload receipt screenshot'),
                    subtitle: showConfirmButton
                        ? (isAr
                            ? 'اضغط للاستبدال${_uploadedFileSizeLabel != null ? ' · $_uploadedFileSizeLabel' : ''}'
                            : 'Tap to replace${_uploadedFileSizeLabel != null ? ' · $_uploadedFileSizeLabel' : ''}')
                        : (isAr ? 'PNG أو JPG · حتى 5 ميجابايت' : 'PNG or JPG · up to 5 MB'),
                    attachedLabel: isAr ? 'مرفق' : 'Attached',
                    onTap: isUploading ? null : uploadScreenshot,
                  ),

                  if (message != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: const Color(0xFFFBBF24),
                        fontSize: r.scaled(12.5, min: 11.5, max: 14),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  SizedBox(height: r.scaled(20, min: 14, max: 24)),

                  _PaymentGlassCtaButton(
                    label: isAr ? 'تأكيد الحجز' : 'Confirm booking',
                    isLoading: isConfirming,
                    onPressed: confirmBooking,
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

class _PaymentUploadGlassCard extends StatefulWidget {
  final bool isUploading;
  final bool isAttached;
  final String title;
  final String subtitle;
  final String attachedLabel;
  final VoidCallback? onTap;

  const _PaymentUploadGlassCard({
    required this.isUploading,
    required this.isAttached,
    required this.title,
    required this.subtitle,
    required this.attachedLabel,
    required this.onTap,
  });

  @override
  State<_PaymentUploadGlassCard> createState() => _PaymentUploadGlassCardState();
}

class _PaymentUploadGlassCardState extends State<_PaymentUploadGlassCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final iconBoxSize = r.scaled(42, min: 36, max: 48);

    return GestureDetector(
      onTapDown: widget.onTap == null
          ? null
          : (_) {
              HapticFeedback.selectionClick();
              setState(() => _pressed = true);
            },
      onTapUp: widget.onTap == null
          ? null
          : (_) {
              setState(() => _pressed = false);
              widget.onTap?.call();
            },
      onTapCancel: () {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: LiquidGlassBarSurface(
          borderRadius: 20,
          elevated: _pressed,
          padding: EdgeInsets.symmetric(
            horizontal: r.scaled(14, min: 12, max: 18),
            vertical: r.scaled(14, min: 11, max: 16),
          ),
          child: Row(
            children: [
              Container(
                width: iconBoxSize,
                height: iconBoxSize,
                decoration: BoxDecoration(
                  color: widget.isAttached
                      ? AppTheme.turfGreen.withValues(alpha: 0.18)
                      : Colors.white.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: widget.isAttached
                        ? AppTheme.turfGreen.withValues(alpha: 0.45)
                        : Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: widget.isUploading
                    ? const Padding(
                        padding: EdgeInsets.all(10),
                        child: CircularProgressIndicator(
                          color: AppTheme.turfGreen,
                          strokeWidth: 2,
                        ),
                      )
                    : Icon(
                        Icons.arrow_upward_rounded,
                        color: widget.isAttached ? AppTheme.turfGreenLight : Colors.white70,
                        size: r.scaled(20, min: 18, max: 22),
                      ),
              ),
              SizedBox(width: r.scaled(12, min: 9, max: 14)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: r.scaled(14, min: 12.5, max: 15.5),
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: r.scaled(11.5, min: 10.5, max: 13),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (widget.isAttached) ...[
                const SizedBox(width: 10),
                StatusPillBadge(
                  label: widget.attachedLabel,
                  tone: StatusPillTone.emerald,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentGlassCtaButton extends StatefulWidget {
  final String label;
  final bool isLoading;
  final VoidCallback onPressed;

  const _PaymentGlassCtaButton({
    required this.label,
    required this.isLoading,
    required this.onPressed,
  });

  @override
  State<_PaymentGlassCtaButton> createState() => _PaymentGlassCtaButtonState();
}

class _PaymentGlassCtaButtonState extends State<_PaymentGlassCtaButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    return GestureDetector(
      onTapDown: widget.isLoading
          ? null
          : (_) {
              HapticFeedback.selectionClick();
              setState(() => _pressed = true);
            },
      onTapUp: widget.isLoading
          ? null
          : (_) {
              setState(() => _pressed = false);
              widget.onPressed();
            },
      onTapCancel: () {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: Container(
          height: r.scaled(52, min: 46, max: 58),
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
            child: widget.isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.3),
                  )
                : Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: r.scaled(15, min: 13.5, max: 16.5),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
