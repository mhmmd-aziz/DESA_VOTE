import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';

/// Vector Animated Widget: Kertas Suara (dengan Laser Scan) yang masuk ke Kotak Suara
class BallotScanLoader extends StatefulWidget {
  final double size;
  final String message;

  const BallotScanLoader({
    super.key,
    this.size = 200,
    this.message = 'Memproses...',
  });

  @override
  State<BallotScanLoader> createState() => _BallotScanLoaderState();
}

class _BallotScanLoaderState extends State<BallotScanLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final progress = _controller.value;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: widget.size,
              height: widget.size * 0.95,
              child: CustomPaint(
                painter: _BallotBoxPainter(progress: progress),
              ),
            ),
            const SizedBox(height: 16),
            _buildAnimatedMessage(progress),
          ],
        );
      },
    );
  }

  Widget _buildAnimatedMessage(double progress) {
    // Animasi titik-titik (dots) ...
    final dotCount = (progress * 4).floor() % 4;
    final dots = '.' * dotCount;

    return Text(
      '${widget.message}$dots',
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: Color(0xFF1F2937),
        letterSpacing: 0.3,
      ),
    );
  }
}

/// CustomPainter untuk menggambar Kotak Suara + Kertas Suara + Laser Scan secara presisi
class _BallotBoxPainter extends CustomPainter {
  final double progress; // 0.0 sampai 1.0

  _BallotBoxPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Timeline Siklus Animasi:
    // 0.00 - 0.25 : Kertas muncul dari atas dan mengapung perlahan (Hover)
    // 0.25 - 0.50 : Sinar laser scan menyapu kertas suara (Scanning Vote)
    // 0.50 - 0.78 : Kertas meluncur masuk ke celah lubang kotak suara
    // 0.78 - 0.90 : Kotak suara memantul (squash & stretch bounce) tanda suara masuk
    // 0.90 - 1.00 : Istirahat sejenak sebelum kertas berikutnya

    // Parameter kotak suara
    final boxW = w * 0.65;
    final boxH = h * 0.42;
    final boxLeft = (w - boxW) / 2;
    final boxTop = h * 0.52;

    // Efek pantulan kotak suara saat kertas masuk (0.75 - 0.90)
    double boxScaleY = 1.0;
    if (progress >= 0.75 && progress <= 0.90) {
      final tBounce = (progress - 0.75) / 0.15;
      boxScaleY = 1.0 - (math.sin(tBounce * math.pi) * 0.06);
    }

    // 1. Gambar Bayangan Kotak Suara di Lantai
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.08)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2, boxTop + boxH + 8),
        width: boxW * 0.95,
        height: 16,
      ),
      shadowPaint,
    );

    // 2. Gambar KERTAS SUARA (Diletakkan di layer belakang tutup depan kotak suara)
    _drawBallotPaper(canvas, size, boxTop);

    // 3. Gambar KOTAK SUARA (Tutup atas dan Badan Depan)
    canvas.save();
    // Anchor scale dari bawah kotak
    canvas.translate(w / 2, boxTop + boxH);
    canvas.scale(1.0, boxScaleY);
    canvas.translate(-w / 2, -(boxTop + boxH));

    _drawBallotBox(canvas, size, boxLeft, boxTop, boxW, boxH);
    canvas.restore();
  }

  void _drawBallotPaper(Canvas canvas, Size size, double boxTop) {
    final w = size.width;
    final paperW = w * 0.32;
    final paperH = paperW * 1.35;
    final slotY = boxTop - 2; // Titik lubang celah

    double paperY;
    double paperOpacity = 1.0;
    double paperTilt = 0.0;
    double scanLineY = -1.0; // -1 jika tidak ada scan

    if (progress < 0.25) {
      // Fase 1: Muncul & Melayang turun ke posisi scan
      final t = progress / 0.25;
      paperOpacity = (t * 2).clamp(0.0, 1.0);
      paperY = (size.height * 0.05) + (t * (size.height * 0.12));
      paperTilt = math.sin(t * math.pi) * 0.04;
    } else if (progress < 0.50) {
      // Fase 2: Berhenti melayang sambil di-scan sinar laser
      final t = (progress - 0.25) / 0.25;
      paperY = size.height * 0.17 + (math.sin(t * math.pi * 2) * 2.0);
      scanLineY = t; // Sinar laser bergerak dari 0.0 sampai 1.0
      paperTilt = 0.0;
    } else if (progress < 0.78) {
      // Fase 3: Meluncur masuk ke lubang kotak suara
      final t = (progress - 0.50) / 0.28;
      final startY = size.height * 0.17;
      final targetY = slotY + 15;
      // Gunakan ease-in kurva meluncur
      final curvedT = Curves.easeInOutCubic.transform(t);
      paperY = startY + (curvedT * (targetY - startY));
      paperTilt = 0.0;
    } else {
      // Fase 4: Sudah masuk habis ke dalam kotak
      paperOpacity = 0.0;
      paperY = slotY + 20;
    }

    if (paperOpacity <= 0) return;

    final paperLeft = (w - paperW) / 2;
    final paperRect = Rect.fromLTWH(paperLeft, paperY, paperW, paperH);

    // Batasi (CLIP) gambar kertas agar terpotong tepat di celah lubang kotak
    // sehingga terlihat benar-benar masuk ke dalam kotak!
    canvas.save();
    // Clip batas atas celah kotak
    canvas.clipRect(Rect.fromLTRB(0, 0, size.width, slotY + 4));

    canvas.translate(paperRect.center.dx, paperRect.center.dy);
    canvas.rotate(paperTilt);
    canvas.translate(-paperRect.center.dx, -paperRect.center.dy);

    // Bayangan Kertas
    final paperShadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.12 * paperOpacity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(paperRect.shift(const Offset(0, 4)), const Radius.circular(8)),
      paperShadow,
    );

    // Kertas Putih Utama
    final paperPaint = Paint()
      ..color = Colors.white.withValues(alpha: paperOpacity)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(paperRect, const Radius.circular(8)),
      paperPaint,
    );

    // Border Kertas Halus
    final paperBorder = Paint()
      ..color = const Color(0xFFE5E7EB).withValues(alpha: paperOpacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(paperRect, const Radius.circular(8)),
      paperBorder,
    );

    // Header Kertas (Pita Merah Pemilihan)
    final headerPaint = Paint()
      ..color = const Color(0xFFDC2626).withValues(alpha: paperOpacity)
      ..style = PaintingStyle.fill;
    final headerRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(paperLeft, paperY, paperW, paperH * 0.22),
      topLeft: const Radius.circular(8),
      topRight: const Radius.circular(8),
    );
    canvas.drawRRect(headerRect, headerPaint);

    // Garis teks miniatur di header
    final headerLine = Paint()
      ..color = Colors.white.withValues(alpha: 0.85 * paperOpacity)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(paperLeft + 10, paperY + (paperH * 0.11)),
      Offset(paperLeft + paperW - 10, paperY + (paperH * 0.11)),
      headerLine,
    );

    // Baris Konten Kertas (Simulasi Kotak Pilihan & Centang)
    final linePaint = Paint()
      ..color = const Color(0xFFE2E8F0).withValues(alpha: paperOpacity)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    final contentStartY = paperY + (paperH * 0.32);
    canvas.drawLine(
      Offset(paperLeft + 10, contentStartY),
      Offset(paperLeft + paperW * 0.65, contentStartY),
      linePaint,
    );
    canvas.drawLine(
      Offset(paperLeft + 10, contentStartY + 10),
      Offset(paperLeft + paperW * 0.50, contentStartY + 10),
      linePaint,
    );

    // Kotak Centang & Centang Hijau / Merah Resmi
    final checkCircle = Rect.fromCircle(
      center: Offset(paperLeft + paperW * 0.72, contentStartY + 5),
      radius: 9,
    );
    final checkCirclePaint = Paint()
      ..color = const Color(0xFF10B981).withValues(alpha: 0.15 * paperOpacity)
      ..style = PaintingStyle.fill;
    canvas.drawOval(checkCircle, checkCirclePaint);

    final checkMarkPaint = Paint()
      ..color = const Color(0xFF10B981).withValues(alpha: paperOpacity)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final checkPath = Path()
      ..moveTo(checkCircle.left + 5, checkCircle.top + 9)
      ..lineTo(checkCircle.left + 8, checkCircle.top + 12)
      ..lineTo(checkCircle.left + 14, checkCircle.top + 5);
    canvas.drawPath(checkPath, checkMarkPaint);

    // Baris pilihan 2
    canvas.drawLine(
      Offset(paperLeft + 10, contentStartY + 26),
      Offset(paperLeft + paperW * 0.55, contentStartY + 26),
      linePaint,
    );

    // 4. SINAR LASER SCANNING (Jika sedang di fase 0.25 - 0.50)
    if (scanLineY >= 0.0 && scanLineY <= 1.0) {
      final curScanY = paperY + (scanLineY * paperH);

      // Glow laser
      final laserGlow = Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            const Color(0xFF06B6D4).withValues(alpha: 0.6 * paperOpacity),
            const Color(0xFFDC2626).withValues(alpha: 0.8 * paperOpacity),
            const Color(0xFF06B6D4).withValues(alpha: 0.6 * paperOpacity),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(paperLeft - 10, curScanY - 3, paperW + 20, 6));

      canvas.drawRect(Rect.fromLTWH(paperLeft - 8, curScanY - 2, paperW + 16, 4), laserGlow);

      // Garis inti laser tajam
      final laserCore = Paint()
        ..color = Colors.white.withValues(alpha: paperOpacity)
        ..strokeWidth = 1.5;
      canvas.drawLine(
        Offset(paperLeft - 4, curScanY),
        Offset(paperLeft + paperW + 4, curScanY),
        laserCore,
      );
    }

    canvas.restore();
  }

  void _drawBallotBox(Canvas canvas, Size size, double x, double y, double w, double h) {
    // A. Tutup Atas Kotak (Perspektif 3D Lembut)
    final lidHeight = h * 0.32;
    final lidIndent = w * 0.09;

    final topLidPath = Path()
      ..moveTo(x, y + lidHeight)
      ..lineTo(x + lidIndent, y)
      ..lineTo(x + w - lidIndent, y)
      ..lineTo(x + w, y + lidHeight)
      ..close();

    // Gradien Tutup Atas (Silver/Abu-abu Mewah)
    final topLidPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF1F5F9), Color(0xFFCBD5E1)],
      ).createShader(Rect.fromLTWH(x, y, w, lidHeight));
    canvas.drawPath(topLidPath, topLidPaint);

    final lidStroke = Paint()
      ..color = const Color(0xFF94A3B8)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(topLidPath, lidStroke);

    // Celah Lubang Suara (Slot Opening) di Tutup Atas
    final slotW = w * 0.44;
    final slotH = 7.0;
    final slotX = x + (w - slotW) / 2;
    final slotY = y + (lidHeight * 0.48);

    final slotRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(slotX, slotY, slotW, slotH),
      const Radius.circular(4),
    );

    // Lubang Gelap Dalam Kotak
    final slotPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(slotRRect, slotPaint);

    // Bibir celah (Highlight)
    final slotRim = Paint()
      ..color = const Color(0xFF64748B)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    canvas.drawRRect(slotRRect, slotRim);

    // B. Badan Depan Kotak Suara
    final bodyY = y + lidHeight;
    final bodyH = h - lidHeight;
    final bodyRRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(x, bodyY, w, bodyH),
      bottomLeft: const Radius.circular(18),
      bottomRight: const Radius.circular(18),
    );

    // Gradien Badan Kotak (Merah Elegan Gampong)
    final bodyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFEF4444), Color(0xFFB91C1C)],
      ).createShader(Rect.fromLTWH(x, bodyY, w, bodyH));
    canvas.drawRRect(bodyRRect, bodyPaint);

    // Garis Tepi Badan Kotak
    final bodyBorder = Paint()
      ..color = const Color(0xFF991B1B)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawRRect(bodyRRect, bodyBorder);

    // C. Lambang & Emblem Resmi di Depan Kotak (Perisai Emas/Putih)
    final emblemCenter = Offset(x + (w / 2), bodyY + (bodyH * 0.46));
    final emblemRadius = bodyH * 0.28;

    // Lingkaran Luar Emas
    final goldCirclePaint = Paint()
      ..color = const Color(0xFFFDE68A)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(emblemCenter, emblemRadius, goldCirclePaint);

    // Lingkaran Dalam Putih
    final whiteCirclePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(emblemCenter, emblemRadius * 0.82, whiteCirclePaint);

    // Ikon Kotak Suara / Coblos di dalam Emblem
    final iconPaint = Paint()
      ..color = const Color(0xFFDC2626)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final checkInside = Path()
      ..moveTo(emblemCenter.dx - 6, emblemCenter.dy)
      ..lineTo(emblemCenter.dx - 2, emblemCenter.dy + 4)
      ..lineTo(emblemCenter.dx + 6, emblemCenter.dy - 4);
    canvas.drawPath(checkInside, iconPaint);

    // Efek Kilau / Highlight Halus di Kiri Kotak
    final highlightPath = Path()
      ..moveTo(x + 4, bodyY + 4)
      ..lineTo(x + 14, bodyY + 4)
      ..lineTo(x + 14, bodyY + bodyH - 12)
      ..lineTo(x + 4, bodyY + bodyH - 12)
      ..close();
    final highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;
    canvas.drawPath(highlightPath, highlightPaint);
  }

  @override
  bool shouldRepaint(covariant _BallotBoxPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

/// Modal / Overlay Penuh dengan Efek Blur Latar Belakang (Glassmorphism)
class BallotLoadingOverlay extends StatelessWidget {
  final String message;

  const BallotLoadingOverlay({
    super.key,
    this.message = 'Memproses data...',
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Efek Blur Latar Belakang Penuh (BackdropFilter)
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16.0, sigmaY: 16.0),
            child: Container(
              color: Colors.white.withValues(alpha: 0.70), // Scrim putih transparan blur bersih
            ),
          ),

          // 2. Vektor Ilustrasi & Teks Melayang Langsung (100% Transparan Tanpa Card Box)
          Center(
            child: BallotScanLoader(
              size: 210,
              message: message,
            ),
          ),
        ],
      ),
    );
  }
}

/// Helper Global AppLoading untuk Menampilkan Loading Screen & Transisi Layar
class AppLoading {
  static OverlayEntry? _overlayEntry;

  /// Tampilkan loading overlay
  static void show(BuildContext context, {String message = 'Memproses data...'}) {
    hide();
    final overlayState = Overlay.of(context, rootOverlay: true);
    _overlayEntry = OverlayEntry(
      builder: (context) => BallotLoadingOverlay(message: message),
    );
    overlayState.insert(_overlayEntry!);
  }

  /// Sembunyikan loading overlay
  static void hide() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  /// Helper praktis: Jalankan aksi asinkron dengan loading overlay otomatis
  static Future<T> wrap<T>(
    BuildContext context,
    Future<T> Function() asyncAction, {
    String message = 'Memproses data...',
  }) async {
    show(context, message: message);
    try {
      final result = await asyncAction();
      return result;
    } finally {
      hide();
    }
  }

  /// Helper transisi halaman dengan efek loading animasi kertas suara & blur
  static Future<T?> navigateTo<T>(
    BuildContext context,
    Widget targetScreen, {
    String message = 'Menyiapkan halaman...',
    Duration delay = const Duration(milliseconds: 700),
    bool replace = false,
  }) async {
    show(context, message: message);
    await Future.delayed(delay);
    hide();

    if (!context.mounted) return null;

    final route = PageRouteBuilder<T>(
      pageBuilder: (context, animation, secondaryAnimation) => targetScreen,
      transitionDuration: const Duration(milliseconds: 450),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          child: child,
        );
      },
    );

    if (replace) {
      return Navigator.pushReplacement(context, route);
    } else {
      return Navigator.push(context, route);
    }
  }
}
