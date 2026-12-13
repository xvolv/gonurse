import 'package:flutter/material.dart';

/// One heartbeat as (x, y) in a 0–1 box; y = 0.5 is the baseline.
const ecgBeat = [
  (0.00, 0.50),
  (0.10, 0.50),
  (0.16, 0.38), // P wave
  (0.22, 0.50),
  (0.30, 0.50),
  (0.34, 0.62), // Q
  (0.42, 0.02), // R
  (0.50, 0.98), // S
  (0.56, 0.50),
  (0.64, 0.50),
  (0.74, 0.30), // T wave
  (0.84, 0.50),
  (1.00, 0.50),
];

/// A static heartbeat line: flat, then a P bump, a sharp QRS spike and a
/// T bump, then flat again. Decoration only.
class EcgLine extends StatelessWidget {
  const EcgLine({super.key, this.color = Colors.white, this.height = 28});

  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      child: CustomPaint(size: Size.infinite, painter: _EcgPainter(color)),
    ),
  );
}

class _EcgPainter extends CustomPainter {
  _EcgPainter(this.color);

  final Color color;

  static const _beat = ecgBeat;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final mid = size.height / 2;
    // The beat sits in the middle; flat line fills the rest.
    final beatWidth = (size.width * 0.42).clamp(60.0, 140.0);
    final left = (size.width - beatWidth) / 2;
    final path = Path()..moveTo(0, mid);
    for (final (x, y) in _beat) {
      path.lineTo(left + x * beatWidth, y * size.height);
    }
    path.lineTo(size.width, mid);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_EcgPainter old) => old.color != color;
}
