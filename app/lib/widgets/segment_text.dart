import 'package:flutter/material.dart';

/// Text drawn as 14-segment LED letters, like a digital "8" display.
/// Every letter fills the same box, so none look smaller than the others.
/// Only the letters it knows are drawn; others leave a blank cell.
class SegmentText extends StatelessWidget {
  const SegmentText(
    this.text, {
    super.key,
    required this.color,
    this.height = 9,
  });

  final String text;
  final Color color;

  /// Height of one letter in logical pixels.
  final double height;

  @override
  Widget build(BuildContext context) {
    final upper = text.toUpperCase();
    final w = height * _aspect;
    var width = 0.0;
    for (final ch in upper.runes) {
      width += ch == 0x20 ? w * 0.9 : w + height * _gap;
    }
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size(width, height),
          painter: _SegmentPainter(upper, color),
        ),
      ),
    );
  }
}

const _aspect = 0.62; // letter width / height
const _gap = 0.3; // space after a letter, as a share of the height

// Segments: a top, b upper right, c lower right, d bottom, e lower left,
// f upper left, g middle left, G middle right, h diagonal to top left,
// i centre top, j diagonal to top right, k diagonal to bottom left,
// l centre bottom, m diagonal to bottom right.
const _letters = {
  'A': 'abcefgG',
  'B': 'abcdGil',
  'C': 'adef',
  'D': 'abcdil',
  'E': 'adefg',
  'F': 'aefg',
  'G': 'acdefG',
  'H': 'bcefgG',
  'I': 'adil',
  'J': 'bcde',
  'K': 'efgjm',
  'L': 'def',
  'M': 'bcefhj',
  'N': 'bcefhm',
  'O': 'abcdef',
  'P': 'abefgG',
  'Q': 'abcdefm',
  'R': 'abefgGm',
  'S': 'acdfgG',
  'T': 'ail',
  'U': 'bcdef',
  'V': 'efjk',
  'W': 'bcefkm',
  'X': 'hjkm',
  'Y': 'hjl',
  'Z': 'adjk',
};

class _SegmentPainter extends CustomPainter {
  _SegmentPainter(this.text, this.color);

  final String text;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final w = h * _aspect;
    final s = (h * 0.13).clamp(1.0, 4.0); // stroke
    final paint = Paint()
      ..color = color
      ..strokeWidth = s
      ..strokeCap = StrokeCap.square;
    var x = 0.0;
    for (final ch in text.split('')) {
      if (ch == ' ') {
        x += w * 0.9;
        continue;
      }
      final segs = _letters[ch] ?? '';
      final l = x + s / 2, r = x + w - s / 2;
      final t = s / 2, b = h - s / 2, m = h / 2, c = x + w / 2;
      // Short gaps where segments meet, as on a real display.
      final d = s * 0.6;
      void line(double x1, double y1, double x2, double y2) =>
          canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
      for (final seg in segs.split('')) {
        switch (seg) {
          case 'a':
            line(l + d, t, r - d, t);
          case 'b':
            line(r, t + d, r, m - d);
          case 'c':
            line(r, m + d, r, b - d);
          case 'd':
            line(l + d, b, r - d, b);
          case 'e':
            line(l, m + d, l, b - d);
          case 'f':
            line(l, t + d, l, m - d);
          case 'g':
            line(l + d, m, c - d / 2, m);
          case 'G':
            line(c + d / 2, m, r - d, m);
          case 'h':
            line(l + d, t + d, c - d / 2, m - d / 2);
          case 'i':
            line(c, t + d, c, m - d);
          case 'j':
            line(r - d, t + d, c + d / 2, m - d / 2);
          case 'k':
            line(l + d, b - d, c - d / 2, m + d / 2);
          case 'l':
            line(c, m + d, c, b - d);
          case 'm':
            line(r - d, b - d, c + d / 2, m + d / 2);
        }
      }
      x += w + h * _gap;
    }
  }

  @override
  bool shouldRepaint(_SegmentPainter old) =>
      old.text != text || old.color != color;
}
