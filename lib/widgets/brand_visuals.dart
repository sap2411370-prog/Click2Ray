import 'package:flutter/material.dart';

/// Scalable Click2Ray emblem shared by the app header, dashboard and drawer.
class Click2RayBrandMark extends StatelessWidget {
  const Click2RayBrandMark({super.key, this.size = 44, this.glow = true});
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * .30),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF17465D), Color(0xFF0B2436), Color(0xFF071522)],
      ),
      border: Border.all(color: const Color(0x9948D8F0), width: 1.15),
      boxShadow: glow ? const [
        BoxShadow(color: Color(0x3348D8F0), blurRadius: 18, spreadRadius: 1),
        BoxShadow(color: Color(0x1854E0B0), blurRadius: 24, offset: Offset(0, 5)),
      ] : const [],
    ),
    child: CustomPaint(painter: _BrandMarkPainter()),
  );
}

/// Subtle ambient light: decorative only, with no animation or frame cost.
class Click2RayAmbientBackground extends StatelessWidget {
  const Click2RayAmbientBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(children: [
    const Positioned.fill(child: CustomPaint(painter: _AmbientPainter())),
    child,
  ]);
}

class _AmbientPainter extends CustomPainter {
  const _AmbientPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final blue = Paint()..shader = const RadialGradient(
      colors: [Color(0x1D21B6D7), Color(0x0021B6D7)],
    ).createShader(Rect.fromCircle(
      center: Offset(size.width * .94, size.height * .06),
      radius: size.width * .78,
    ));
    final mint = Paint()..shader = const RadialGradient(
      colors: [Color(0x1454E0B0), Color(0x0054E0B0)],
    ).createShader(Rect.fromCircle(
      center: Offset(size.width * .02, size.height * .70),
      radius: size.width * .66,
    ));
    canvas.drawRect(Offset.zero & size, blue);
    canvas.drawRect(Offset.zero & size, mint);
  }

  @override
  bool shouldRepaint(covariant _AmbientPainter oldDelegate) => false;
}

class _BrandMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 108;
    canvas.save();
    canvas.scale(scale);

    final shield = Path()
      ..moveTo(54, 6)
      ..cubicTo(69, 14, 82, 18, 96, 21)
      ..lineTo(94, 54)
      ..cubicTo(92, 76, 76, 94, 54, 103)
      ..cubicTo(32, 94, 16, 76, 14, 54)
      ..lineTo(12, 21)
      ..cubicTo(26, 18, 39, 14, 54, 6)
      ..close();

    canvas.drawPath(shield, Paint()..color = const Color(0xFF081B2A));
    canvas.drawPath(shield, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..shader = const LinearGradient(
        colors: [Color(0xFF72E6F3), Color(0xFF21B6D7), Color(0xFF54E0B0)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(const Rect.fromLTWH(12, 6, 84, 98)));

    // Orbit ring and latitude/longitude lines form a compact network globe.
    final globe = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..color = const Color(0xFF35C5E1);
    canvas.drawCircle(const Offset(54, 53), 24, globe);
    canvas.drawOval(Rect.fromCenter(center: const Offset(54, 53), width: 12, height: 47), globe);
    canvas.drawLine(const Offset(31, 45), const Offset(77, 45), globe);
    canvas.drawLine(const Offset(31, 61), const Offset(77, 61), globe);

    // A mint-colored forward ray cuts through the globe: the Click2Ray signature.
    final ray = Path()
      ..moveTo(51, 35)
      ..lineTo(76, 49)
      ..lineTo(54, 68)
      ..lineTo(58, 55)
      ..lineTo(42, 51)
      ..close();
    canvas.drawPath(ray, Paint()..color = const Color(0xFF54E0B0));
    canvas.drawPath(ray, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFB7FFE6));

    // Tiny endpoint nodes make the emblem read as a connected route.
    final node = Paint()..color = const Color(0xFFB7F5FA);
    canvas.drawCircle(const Offset(29, 30), 2.2, node);
    canvas.drawCircle(const Offset(79, 78), 2.2, Paint()..color = const Color(0xFF54E0B0));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) => false;
}
