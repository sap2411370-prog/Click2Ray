import 'package:flutter/material.dart';

/// Lightweight vector identity mark and ambient background for Click2Ray.
class Click2RayBrandMark extends StatelessWidget {
  const Click2RayBrandMark({super.key, this.size = 44, this.glow = true});
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * .29),
      gradient: const LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [Color(0xFF143D55), Color(0xFF091827)],
      ),
      border: Border.all(color: const Color(0x8848D8F0), width: 1),
      boxShadow: glow ? const [
        BoxShadow(color: Color(0x2248D8F0), blurRadius: 14, spreadRadius: 1),
      ] : const [],
    ),
    child: CustomPaint(painter: _BrandMarkPainter()),
  );
}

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
      colors: [Color(0x1821B6D7), Color(0x0021B6D7)],
    ).createShader(Rect.fromCircle(center: Offset(size.width * .92, size.height * .08), radius: size.width * .72));
    final mint = Paint()..shader = const RadialGradient(
      colors: [Color(0x1054E0B0), Color(0x0054E0B0)],
    ).createShader(Rect.fromCircle(center: Offset(size.width * .02, size.height * .62), radius: size.width * .60));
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
      ..moveTo(54, 7)..cubicTo(69, 15, 82, 18, 94, 21)
      ..lineTo(94, 51)..cubicTo(94, 75, 77, 93, 54, 102)
      ..cubicTo(31, 93, 14, 75, 14, 51)..lineTo(14, 21)
      ..cubicTo(26, 18, 39, 15, 54, 7)..close();
    canvas.drawPath(shield, Paint()..color = const Color(0xFF0A1B2A));
    canvas.drawPath(shield, Paint()
      ..style = PaintingStyle.stroke..strokeWidth = 3
      ..color = const Color(0xFF48D8F0));
    final globe = Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5
      ..color = const Color(0xFF21B6D7);
    canvas.drawCircle(const Offset(54, 53), 22, globe);
    canvas.drawOval(Rect.fromCenter(center: const Offset(54, 53), width: 12, height: 44), globe);
    canvas.drawLine(const Offset(33, 46), const Offset(75, 46), globe);
    canvas.drawLine(const Offset(33, 60), const Offset(75, 60), globe);
    final ray = Path()..moveTo(51, 42)..lineTo(73, 50)..lineTo(53, 65)
      ..lineTo(56, 55)..lineTo(44, 51)..close();
    canvas.drawPath(ray, Paint()..color = const Color(0xFF54E0B0));
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) => false;
}
