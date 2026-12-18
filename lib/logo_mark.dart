import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// The One Line a Day logo: a crescent moon over a single line.
/// Drawn in code from the same shape as assets/logo/*.svg (a 100x100 box).
/// [lineProgress] (0..1) lets the line draw itself in from the centre.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 48, this.color = C.accent, this.lineProgress = 1});

  final double size;
  final Color color;
  final double lineProgress;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'One Line a Day logo',
        image: true,
        child: CustomPaint(
          size: Size.square(size),
          painter: _LogoPainter(color, lineProgress.clamp(0.0, 1.0)),
        ),
      );
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.color, this.lineProgress);

  final Color color;
  final double lineProgress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;
    final moon = Path()
      ..moveTo(70.01, 55.13)
      ..arcToPoint(const Offset(48.81, 24.03), radius: const Radius.circular(22), largeArc: true)
      ..arcToPoint(const Offset(70.01, 55.13),
          radius: const Radius.circular(18.92), clockwise: false)
      ..close();
    canvas.drawPath(moon, paint);
    if (lineProgress > 0) {
      final w = 34 * lineProgress;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(50 - w / 2, 75.25, w, 3.5), const Radius.circular(1.75)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.color != color || old.lineProgress != lineProgress;
}
