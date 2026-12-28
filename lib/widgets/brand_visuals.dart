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
        colors: [Color(0xFF24201A), Color(0xFF101012), Color(0xFF050608)],
      ),
      border: Border.all(color: const Color(0x99FFC21A), width: 1.15),
      boxShadow: glow ? const [
        BoxShadow(color: Color(0x33FFC21A), blurRadius: 18, spreadRadius: 1),
        BoxShadow(color: Color(0x18FFC21A), blurRadius: 24, offset: Offset(0, 5)),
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
      colors: [Color(0x20FFC21A), Color(0x00FFC21A)],
    ).createShader(Rect.fromCircle(
      center: Offset(size.width * .94, size.height * .06),
      radius: size.width * .78,
    ));
    final mint = Paint()..shader = const RadialGradient(
      colors: [Color(0x12FFE0A0), Color(0x00FFE0A0)],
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

    // The approved Click2Ray identity: a gold open C and a click pointer.
    final c = Path()
      ..moveTo(78, 15)
      ..cubicTo(67, 7, 54, 5, 42, 9)
      ..cubicTo(19, 15, 7, 33, 7, 54)
      ..cubicTo(7, 76, 21, 94, 42, 100)
      ..cubicTo(55, 104, 69, 101, 80, 94);
    final innerC = Path()
      ..moveTo(65, 35)
      ..cubicTo(58, 29, 48, 28, 40, 34)
      ..cubicTo(30, 41, 29, 56, 36, 66)
      ..cubicTo(43, 76, 56, 78, 66, 70);
    canvas.drawPath(innerC, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white);
    canvas.drawPath(c, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.round
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFD54A), Color(0xFFFFB800), Color(0xFFE99A00)],
      ).createShader(const Rect.fromLTWH(4, 4, 82, 100)));

    // Small dark inset gives the pointer a crisp silhouette at launcher size.
    final pointer = Path()
      ..moveTo(48, 40)
      ..lineTo(87, 53)
      ..lineTo(73, 61)
      ..lineTo(85, 76)
      ..lineTo(77, 83)
      ..lineTo(65, 67)
      ..lineTo(56, 80)
      ..close();
    canvas.drawPath(pointer, Paint()..color = const Color(0xFF080A0D));
    canvas.drawPath(pointer, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFFFC21A));
    final spark = Paint()
      ..color = const Color(0xFFFFC21A)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(44, 34), const Offset(40, 27), spark);
    canvas.drawLine(const Offset(36, 45), const Offset(28, 42), spark);
    canvas.drawLine(const Offset(52, 28), const Offset(54, 20), spark);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) => false;
}
