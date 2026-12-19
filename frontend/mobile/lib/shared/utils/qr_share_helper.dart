import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

class QrShareHelper {
  static Future<void> shareQrImage({
    required String qrData,
    required String title,
    String? trackingCode,
  }) async {
    if (qrData.trim().isEmpty) return;

    const double canvasSize = 840;
    const double qrSize = 620;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // White rounded card background
    final bgPaint = Paint()..color = Colors.white;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, canvasSize, canvasSize),
        const Radius.circular(48),
      ),
      bgPaint,
    );

    // Draw QR code centered near top
    final painter = QrPainter(
      data: qrData,
      version: QrVersions.auto,
      errorCorrectionLevel: QrErrorCorrectLevel.H,
      eyeStyle: const QrEyeStyle(
        color: Color(0xFF04140A),
      ),
      dataModuleStyle: const QrDataModuleStyle(
        color: Color(0xFF04140A),
      ),
    );

    canvas.save();
    canvas.translate((canvasSize - qrSize) / 2, 70);
    painter.paint(canvas, const Size(qrSize, qrSize));
    canvas.restore();

    // Draw tracking code label below QR
    final label = (trackingCode != null && trackingCode.trim().isNotEmpty)
        ? 'Yalla Match • $trackingCode'
        : 'Yalla Match Pass';
    final textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Color(0xFF0D5E32),
          fontSize: 34,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: canvasSize - 80);

    textPainter.paint(
      canvas,
      Offset((canvasSize - textPainter.width) / 2, 735),
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(canvasSize.toInt(), canvasSize.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return;

    final file = File(
      '${Directory.systemTemp.path}/yalla_qr_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(byteData.buffer.asUint8List());

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        text: title,
      ),
    );
  }
}
