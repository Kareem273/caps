import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/core/theme/app_theme.dart';
import 'package:yalla_match/core/theme/responsive.dart';
import 'package:yalla_match/features/bookings/presentation/payment_transfer_page.dart';
import 'package:yalla_match/features/courts/presentation/home_page.dart';
import 'package:yalla_match/shared/widgets/liquid_glass_nav_bar.dart';
import 'package:yalla_match/shared/widgets/yalla_ui_kit.dart';

class BookingConfirmedPage extends StatelessWidget {
  final Map<String, dynamic> reservation;

  const BookingConfirmedPage({super.key, required this.reservation});

  Future<void> _copyToClipboard(BuildContext context, String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied to clipboard')),
    );
  }

  Future<void> _shareValue(String value, String label) async {
    await SharePlus.instance.share(ShareParams(text: '$label:\n$value'));
  }

  Future<void> _returnHome(BuildContext context) async {
    final session = await CustomerSession.getOrCreate();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => HomePage(userId: session)),
      (route) => false,
    );
  }

  String _formatSlotRange(String dateStr, int? fromHour, int? toHour) {
    if (dateStr.isEmpty) return '';
    if (fromHour == null) return dateStr;
    final fromText = '${fromHour.toString().padLeft(2, '0')}:00';
    final endVal = (toHour ?? fromHour) + 1;
    final toText = '${endVal.toString().padLeft(2, '0')}:00';
    return '$dateStr · $fromText–$toText';
  }

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    final isAr = AppLanguageManager.isArabic;
    final qrToken = reservation['qrToken']?.toString();
    final trackingCode = reservation['trackingCode']?.toString() ?? reservation['id']?.toString() ?? '';
    final courtName = reservation['courtName']?.toString() ?? 'Court';
    final dateStr = reservation['date']?.toString() ?? '';
    final fromHour = int.tryParse(reservation['fromHour']?.toString() ?? '');
    final toHour = int.tryParse(reservation['toHour']?.toString() ?? '');
    final slotText = _formatSlotRange(dateStr, fromHour, toHour);
    final customerName = reservation['customerName']?.toString() ?? reservation['CustomerName']?.toString() ?? '';
    final status = reservation['status']?.toString() ?? '';
    final isAwaitingPayment = status == 'AwaitingPaymentScreenshot';
    final isApproved = status == 'Confirmed' || status == 'CheckedIn';
    final passData = (qrToken != null && qrToken.isNotEmpty) ? qrToken : trackingCode;
    final copyPayload = trackingCode.isNotEmpty ? trackingCode : passData;
    final badgeSize = r.scaled(64, min: 52, max: 76);
    final qrSize = (r.width * 0.40).clamp(128.0, 196.0);

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const YallaBrandBadge(showAccountButton: false),
              Expanded(
                child: ResponsiveBody(
                  maxWidth: 480,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        r.pageHorizontalPadding,
                        r.scaled(8, min: 6, max: 14),
                        r.pageHorizontalPadding,
                        r.scaled(24, min: 18, max: 32),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                        width: badgeSize,
                        height: badgeSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [AppTheme.turfGreenLight, AppTheme.turfGreen],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.turfGreen.withValues(alpha: 0.45),
                              blurRadius: 22,
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          color: const Color(0xFF04140A),
                          size: r.scaled(32, min: 26, max: 38),
                        ),
                      ),
                    ),
                    SizedBox(height: r.scaled(16, min: 12, max: 20)),
                    Text(
                      isApproved
                          ? (isAr ? 'تم تأكيد الحجز' : 'Booking confirmed')
                          : (isAr ? 'تم إرسال الحجز' : 'Booking submitted'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: r.scaled(22, min: 19, max: 26),
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      isApproved
                          ? (isAr ? 'أظهر هذه التذكرة عند بوابة الملعب' : 'Show this pass at the court')
                          : (isAr ? 'جارٍ مراجعة التحويل الآن' : 'We are verifying your payment'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: r.scaled(13, min: 11.5, max: 14.5),
                      ),
                    ),
                    SizedBox(height: r.scaled(18, min: 14, max: 22)),

                    // Consolidated Glass Details Card (QR shown only once confirmed)
                    LiquidGlassBarSurface(
                      borderRadius: 24,
                      padding: EdgeInsets.fromLTRB(
                        r.scaled(18, min: 14, max: 22),
                        r.scaled(20, min: 16, max: 24),
                        r.scaled(18, min: 14, max: 22),
                        r.scaled(18, min: 14, max: 22),
                      ),
                      child: Column(
                        children: [
                          if (isApproved && passData.isNotEmpty) ...[
                            Container(
                              padding: EdgeInsets.all(r.scaled(14, min: 10, max: 16)),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppTheme.turfGreen.withValues(alpha: 0.25),
                                    blurRadius: 18,
                                  ),
                                ],
                              ),
                              child: QrImageView(
                                data: passData,
                                size: qrSize,
                                errorCorrectionLevel: QrErrorCorrectLevel.H,
                                embeddedImage: const AssetImage('assets/images/logo.png'),
                                embeddedImageStyle: QrEmbeddedImageStyle(
                                  size: Size(qrSize * 0.22, qrSize * 0.22),
                                ),
                                eyeStyle: const QrEyeStyle(
                                  eyeShape: QrEyeShape.square,
                                  color: Color(0xFF04140A),
                                ),
                                dataModuleStyle: const QrDataModuleStyle(
                                  dataModuleShape: QrDataModuleShape.square,
                                  color: Color(0xFF04140A),
                                ),
                              ),
                            ),
                            SizedBox(height: r.scaled(16, min: 12, max: 20)),
                          ],
                          if (trackingCode.isNotEmpty) ...[
                            Text(
                              trackingCode,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: r.scaled(19, min: 16, max: 22),
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.5,
                              ),
                            ),
                            SizedBox(height: r.scaled(14, min: 10, max: 18)),
                          ],
                          Divider(color: Colors.white.withValues(alpha: 0.10), height: 1),
                          const SizedBox(height: 12),
                          if (customerName.isNotEmpty) ...[
                            _SubmittedDetailRow(label: isAr ? 'اللاعب' : 'Player', value: customerName),
                            const SizedBox(height: 8),
                            Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
                            const SizedBox(height: 8),
                          ],
                          _SubmittedDetailRow(label: isAr ? 'الملعب' : 'Court', value: courtName),
                          if (slotText.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
                            const SizedBox(height: 8),
                            _SubmittedDetailRow(label: isAr ? 'الموعد' : 'Slot', value: slotText),
                          ],
                        ],
                      ),
                    ),
                    SizedBox(height: r.scaled(14, min: 10, max: 18)),

                    Row(
                      children: [
                        Expanded(
                          child: LiquidGlassButton(
                            label: isAr ? 'نسخ' : 'Copy',
                            icon: Icons.copy_rounded,
                            isPrimary: false,
                            height: 46,
                            borderRadius: 18,
                            onPressed: () => _copyToClipboard(context, copyPayload, 'Booking code'),
                          ),
                        ),
                        if (isApproved) ...[
                          SizedBox(width: r.scaled(12, min: 8, max: 14)),
                          Expanded(
                            child: LiquidGlassButton(
                              label: isAr ? 'مشاركة' : 'Share',
                              icon: Icons.ios_share_rounded,
                              isPrimary: false,
                              height: 46,
                              borderRadius: 18,
                              onPressed: () => _shareValue(
                                '${isAr ? "كود الحجز" : "Yalla Match Booking Code"}: $trackingCode${qrToken != null && qrToken.isNotEmpty ? "\nQR: $qrToken" : ""}',
                                'Yalla Match Booking',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (isAwaitingPayment) ...[
                      const SizedBox(height: 12),
                      LiquidGlassButton(
                        label: isAr ? 'إكمال الدفع' : 'Complete payment',
                        icon: Icons.payment_rounded,
                        height: 50,
                        borderRadius: 25,
                        onPressed: () async {
                          final session = await CustomerSession.getOrCreate();
                          if (!context.mounted) return;
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                              builder: (_) => PaymentTransferPage(
                                reservation: reservation,
                                customerSessionId: session,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 12),

                    LiquidGlassButton(
                      label: isAr ? 'العودة للرئيسية' : 'Return home',
                      height: 52,
                      borderRadius: 26,
                      onPressed: () => _returnHome(context),
                    ),
                        ],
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
  }
}

class _SubmittedDetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _SubmittedDetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final r = AppResponsive.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white54,
            fontSize: r.scaled(12.5, min: 11, max: 14),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: Colors.white,
              fontSize: r.scaled(13.5, min: 12, max: 15),
              fontWeight: FontWeight.w700,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
