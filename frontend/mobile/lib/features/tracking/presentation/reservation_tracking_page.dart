import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/shared/utils/qr_share_helper.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class ReservationTrackingPage extends StatefulWidget {
  final String? initialTrackingCode;

  const ReservationTrackingPage({super.key, this.initialTrackingCode});

  @override
  State<ReservationTrackingPage> createState() => _ReservationTrackingPageState();
}

class _ReservationTrackingPageState extends State<ReservationTrackingPage> {
  final TextEditingController controller = TextEditingController();
  final TextEditingController _refundReasonCtrl = TextEditingController();
  bool isLoading = false;
  bool isRefundLoading = false;
  Map<String, dynamic>? reservation;
  String? message;
  String? refundMessage;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialTrackingCode?.trim();
    if (initial != null && initial.isNotEmpty) {
      controller.text = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) track();
      });
    }
  }

  @override
  void dispose() {
    controller.dispose();
    _refundReasonCtrl.dispose();
    super.dispose();
  }

  Future<void> track() async {
    final isAr = AppLanguageManager.isArabic;
    final code = controller.text.trim();
    if (code.isEmpty) {
      setState(() => message = isAr ? 'أدخل رمز تتبع الحجز أولاً' : 'Please enter a tracking code');
      return;
    }

    setState(() {
      isLoading = true;
      message = null;
      refundMessage = null;
      reservation = null;
    });

    try {
      final result = await ApiService.trackReservation(code);
      if (!mounted) return;
      setState(() => reservation = result);
    } catch (_) {
      if (!mounted) return;
      setState(() => message = isAr ? 'لم يتم العثور على الحجز' : 'Reservation not found');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  DateTime? _kickoffDateTime(Map<String, dynamic> r) {
    final dateString = r['date']?.toString();
    final fromHour = int.tryParse(r['fromHour']?.toString() ?? '');
    if (dateString == null || fromHour == null) return null;
    return DateTime.tryParse('${dateString}T${fromHour.toString().padLeft(2, '0')}:00:00');
  }

  bool _isWithinRefundWindow(Map<String, dynamic> reservation) {
    final start = _kickoffDateTime(reservation);
    if (start == null) return false;
    return start.difference(DateTime.now()) < const Duration(hours: 48);
  }

  bool _canRequestRefund(Map<String, dynamic> reservation) {
    final status = reservation['status']?.toString();
    final paymentStatus = reservation['paymentStatus']?.toString();
    return status == 'Confirmed' && paymentStatus == 'Approved' && !_isWithinRefundWindow(reservation);
  }

  Future<void> _submitRefundRequest(Map<String, dynamic> reservation) async {
    final isAr = AppLanguageManager.isArabic;
    if (_isWithinRefundWindow(reservation)) {
      setState(() {
        refundMessage = isAr
            ? 'لا يمكن طلب استرداد قبل أقل من 48 ساعة من موعد الحجز.'
            : 'Refunds cannot be requested less than 48 hours before booking.';
      });
      return;
    }

    final trackingCode = reservation['trackingCode']?.toString();
    if (trackingCode == null || trackingCode.isEmpty) {
      setState(() => refundMessage = isAr ? 'لا يوجد رمز تتبع صالح.' : 'Invalid tracking code.');
      return;
    }

    setState(() {
      isRefundLoading = true;
      refundMessage = null;
    });

    try {
      final reason = _refundReasonCtrl.text.trim();
      await ApiService.requestRefundByTrackingCode(
        trackingCode: trackingCode,
        reason: reason.isEmpty ? null : reason,
      );
      if (!mounted) return;
      setState(() {
        refundMessage = isAr
            ? 'تم إرسال طلب الاسترداد بنجاح وهو قيد المراجعة.'
            : 'Refund request submitted successfully and is under review.';
      });
      await track();
    } catch (e) {
      if (!mounted) return;
      setState(() => refundMessage = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => isRefundLoading = false);
    }
  }

  void _showQrZoomDialog(String qrToken) {
    final resp = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;
    showLiquidGlassDialog<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isAr ? 'تذكرة الدخول' : 'Your QR pass',
            style: TextStyle(
              color: Colors.white,
              fontSize: resp.scaled(18, min: 16, max: 21),
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: resp.scaled(16, min: 12, max: 20)),
          Container(
            padding: EdgeInsets.all(resp.scaled(14, min: 10, max: 18)),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: QrImageView(
              data: qrToken,
              size: (resp.width * 0.52).clamp(160.0, 230.0),
              errorCorrectionLevel: QrErrorCorrectLevel.H,
              embeddedImage: const AssetImage('assets/images/logo.png'),
              embeddedImageStyle: const QrEmbeddedImageStyle(size: Size(38, 38)),
            ),
          ),
          SizedBox(height: resp.scaled(16, min: 12, max: 20)),
          LiquidGlassButton(
            label: isAr ? 'إغلاق' : 'Close',
            isPrimary: false,
            height: 44,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resp = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;

    return Scaffold(
      backgroundColor: AppTheme.bg,
      extendBody: true,
      bottomNavigationBar: buildYallaBottomNav(context, 3),
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YallaTabHeader(title: isAr ? 'تتبّع الحجز' : 'Track booking'),
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 660,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      resp.pageHorizontalPadding,
                      resp.scaled(6, min: 4, max: 10),
                      resp.pageHorizontalPadding,
                      resp.bottomNavClearance,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [

                  // Search Capsule with inline Search pill
                  LiquidGlassTextField(
                    controller: controller,
                    label: '',
                    hint: isAr ? 'رمز الحجز (YM-2044-X7K)' : 'YM-2044-X7K',
                    icon: Icons.search_rounded,
                    externalLabel: false,
                    borderRadius: 24,
                    padding: EdgeInsets.fromLTRB(
                      resp.scaled(15, min: 12, max: 18),
                      6,
                      8,
                      6,
                    ),
                    onSubmitted: (_) => track(),
                    trailingWidget: isLoading
                        ? const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 14),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(color: AppTheme.turfGreen, strokeWidth: 2),
                            ),
                          )
                        : StatusPillBadge(
                            label: isAr ? 'بحث' : 'Search',
                            tone: StatusPillTone.emerald,
                            padding: EdgeInsets.symmetric(
                              horizontal: resp.scaled(14, min: 11, max: 16),
                              vertical: 7,
                            ),
                            onTap: track,
                          ),
                  ),

                  if (message != null) ...[
                    SizedBox(height: resp.scaled(14, min: 10, max: 16)),
                    LiquidGlassBarSurface(
                      borderRadius: 16,
                      tintColor: Colors.redAccent,
                      padding: EdgeInsets.all(resp.scaled(14, min: 11, max: 16)),
                      child: Text(
                        message!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: const Color(0xFFFCA5A5),
                          fontWeight: FontWeight.w600,
                          fontSize: resp.scaled(13.5, min: 12, max: 15),
                        ),
                      ),
                    ),
                  ],

                  if (refundMessage != null) ...[
                    const SizedBox(height: 12),
                    LiquidGlassBarSurface(
                      borderRadius: 16,
                      tintColor: AppTheme.turfGreen,
                      padding: EdgeInsets.all(resp.scaled(14, min: 11, max: 16)),
                      child: Text(
                        refundMessage!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppTheme.turfGreenLight,
                          fontWeight: FontWeight.w600,
                          fontSize: resp.scaled(13.5, min: 12, max: 15),
                        ),
                      ),
                    ),
                  ],

                  if (reservation != null) ...[
                    SizedBox(height: resp.scaled(14, min: 10, max: 18)),
                    _buildReservationCard(reservation!, isAr),
                    const SizedBox(height: 12),
                    if ((reservation!['status']?.toString().toLowerCase() == 'confirmed' ||
                            reservation!['status']?.toString().toLowerCase() == 'checkedin') &&
                        ((reservation!['qrToken']?.toString().isNotEmpty ?? false) ||
                            (reservation!['trackingCode']?.toString().isNotEmpty ?? false))) ...[
                      _buildQrPassCard(reservation!, isAr),
                      const SizedBox(height: 12),
                    ],
                    _buildRefundCard(reservation!, isAr),
                  ],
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

  Widget _buildReservationCard(Map<String, dynamic> r, bool isAr) {
    final resp = AppResponsive.of(context);
    final status = r['status']?.toString() ?? 'Unknown';
    final courtName = r['courtName']?.toString() ?? 'Court';
    final date = r['date']?.toString() ?? '';
    final fromHour = int.tryParse(r['fromHour']?.toString() ?? '');
    final toHour = int.tryParse(r['toHour']?.toString() ?? '');
    final slotLabel = fromHour != null
        ? '$date · ${fromHour.toString().padLeft(2, '0')}:00–${((toHour ?? fromHour) + 1).toString().padLeft(2, '0')}:00'
        : date;
    final price = r['price']?.toString() ?? r['totalPrice']?.toString() ?? '0';

    final statusTone = status.toLowerCase().contains('confirm') || status.toLowerCase().contains('check')
        ? StatusPillTone.emerald
        : status.toLowerCase().contains('cancel') || status.toLowerCase().contains('reject')
            ? StatusPillTone.red
            : StatusPillTone.amber;

    return LiquidGlassBarSurface(
      borderRadius: 22,
      padding: EdgeInsets.all(resp.scaled(16, min: 13, max: 20)),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  isAr ? 'الحجز' : 'Reservation',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: resp.scaled(15, min: 13.5, max: 17),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusPillBadge(label: status, tone: statusTone),
            ],
          ),
          const SizedBox(height: 12),
          Divider(color: Colors.white.withValues(alpha: 0.10), height: 1),
          const SizedBox(height: 10),
          _TrackingDetailRow(label: isAr ? 'الملعب' : 'Court', value: courtName),
          const SizedBox(height: 8),
          Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
          const SizedBox(height: 8),
          _TrackingDetailRow(label: isAr ? 'الموعد' : 'Slot', value: slotLabel),
          const SizedBox(height: 8),
          Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
          const SizedBox(height: 8),
          _TrackingDetailRow(label: isAr ? 'المبلغ' : 'Amount', value: 'EGP $price'),
        ],
      ),
    );
  }

  Widget _buildQrPassCard(Map<String, dynamic> r, bool isAr) {
    final resp = AppResponsive.of(context);
    final qrToken = r['qrToken']?.toString() ?? r['trackingCode']?.toString() ?? '';
    final thumbSize = (resp.width * 0.14).clamp(48.0, 68.0);
    final shareBtnSize = resp.scaled(38, min: 34, max: 44);
    return LiquidGlassBarSurface(
      borderRadius: 22,
      padding: EdgeInsets.all(resp.scaled(14, min: 11, max: 18)),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              _showQrZoomDialog(qrToken);
            },
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: QrImageView(
                data: qrToken,
                size: thumbSize,
                errorCorrectionLevel: QrErrorCorrectLevel.H,
                embeddedImage: const AssetImage('assets/images/logo.png'),
                embeddedImageStyle: const QrEmbeddedImageStyle(size: Size(18, 18)),
              ),
            ),
          ),
          SizedBox(width: resp.scaled(14, min: 10, max: 16)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAr ? 'تذكرة QR الخاصة بك' : 'Your QR pass',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: resp.scaled(14.5, min: 13, max: 16.5),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isAr ? 'أظهرها عند تسجيل الدخول' : 'Show it at check-in',
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: resp.scaled(12, min: 11, max: 13.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              QrShareHelper.shareQrImage(
                qrData: qrToken,
                trackingCode: r['trackingCode']?.toString(),
                title: '${isAr ? "تذكرة الحجز" : "Yalla Match QR Pass"}: ${r['trackingCode'] ?? ''}',
              );
            },
            child: LiquidGlassBarSurface(
              borderRadius: 9999,
              child: SizedBox(
                width: shareBtnSize,
                height: shareBtnSize,
                child: Icon(
                  Icons.ios_share_rounded,
                  color: Colors.white70,
                  size: resp.scaled(17, min: 15, max: 19),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRefundCard(Map<String, dynamic> r, bool isAr) {
    final resp = AppResponsive.of(context);
    final isRefundRequested = r['paymentStatus']?.toString() == 'RefundRequested';
    final canRefund = _canRequestRefund(r);
    final start = _kickoffDateTime(r);
    final hoursLeft = start?.difference(DateTime.now()).inHours;

    final badgeLabel = isRefundRequested
        ? (isAr ? 'قيد المراجعة' : 'Under review')
        : canRefund
            ? (isAr ? 'مؤهل · أكثر من 48 ساعة' : 'Eligible · over 48h left')
            : hoursLeft != null && hoursLeft > 0
                ? (isAr ? 'متبقٍ $hoursLeftس · أقل من 48س' : '${hoursLeft}h left · under 48h')
                : (isAr ? 'غير متاح للاسترداد' : 'Not eligible');

    final badgeTone = isRefundRequested || (!canRefund && hoursLeft != null && hoursLeft > 0)
        ? StatusPillTone.amber
        : canRefund
            ? StatusPillTone.emerald
            : StatusPillTone.neutral;

    return LiquidGlassBarSurface(
      borderRadius: 22,
      padding: EdgeInsets.all(resp.scaled(16, min: 13, max: 20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                isAr ? 'طلب استرداد' : 'Request a refund',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: resp.scaled(15, min: 13.5, max: 17),
                  fontWeight: FontWeight.w800,
                ),
              ),
              StatusPillBadge(label: badgeLabel, tone: badgeTone),
            ],
          ),
          if (!isRefundRequested) ...[
            const SizedBox(height: 12),
            LiquidGlassTextField(
              controller: _refundReasonCtrl,
              label: '',
              hint: isAr ? 'سبب طلب الاسترداد...' : 'Reason for refund…',
              maxLines: 2,
              minLines: 2,
              externalLabel: false,
            ),
            const SizedBox(height: 12),
            _TrackingGlassButton(
              label: isAr ? 'إرسال طلب الاسترداد' : 'Submit refund request',
              isLoading: isRefundLoading,
              height: 46,
              borderRadius: 18,
              onPressed: () => _submitRefundRequest(r),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Text(
              isAr
                  ? 'تم إرسال طلب الاسترداد وجارٍ مراجعته من الإدارة.'
                  : 'Your refund request is submitted and currently under management review.',
              style: TextStyle(
                color: const Color(0xFFFBBF24),
                fontSize: resp.scaled(12.5, min: 11.5, max: 14),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TrackingDetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _TrackingDetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final resp = AppResponsive.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white54,
            fontSize: resp.scaled(12.5, min: 11, max: 14),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: Colors.white,
              fontSize: resp.scaled(13.5, min: 12, max: 15),
              fontWeight: FontWeight.w700,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _TrackingGlassButton extends StatefulWidget {
  final String label;
  final VoidCallback onPressed;
  final bool isLoading;
  final double height;
  final double borderRadius;

  const _TrackingGlassButton({
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.height = 46,
    this.borderRadius = 18,
  });

  @override
  State<_TrackingGlassButton> createState() => _TrackingGlassButtonState();
}

class _TrackingGlassButtonState extends State<_TrackingGlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final scaledHeight = r.scaled(widget.height, min: widget.height * 0.88, max: widget.height * 1.12);
    const fg = Color(0xFFFCA5A5);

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
        child: LiquidGlassBarSurface(
          borderRadius: widget.borderRadius,
          elevated: _pressed,
          tintColor: const Color(0xFFEF4444),
          child: SizedBox(
            height: scaledHeight,
            child: Center(
              child: widget.isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: fg, strokeWidth: 2.2),
                    )
                  : Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w800,
                        fontSize: r.scaled(14.5, min: 12.5, max: 16),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
