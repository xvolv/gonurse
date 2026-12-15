import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

/// What the floating pen draws with.
enum MarkTool {
  /// Draws nothing: the note scrolls and pages turn as usual. The tool the
  /// pen opens with.
  scroll('Scroll, no marking', Icons.pan_tool_outlined),
  highlighter('Highlighter', Icons.border_color),
  pen('Pen', Icons.edit_outlined),
  eraser('Eraser', Icons.cleaning_services_outlined),

  /// No longer offered; only so circles drawn before still show.
  circle('Circle', Icons.circle_outlined);

  const MarkTool(this.label, this.icon);

  final String label;
  final IconData icon;

  /// The tools on the bar, in order.
  static const shown = [scroll, highlighter, pen, eraser];

  /// Whether one finger on the note marks (or erases) instead of scrolling.
  bool get marks => this != scroll;
}

/// Ink colours for the pen; the highlighter uses the same, see-through.
const markColors = [
  Color(0xFFD12824), // red
  Color(0xFF1565C0), // blue
  Color(0xFF2E7D32), // green
  Color(0xFFF9A825), // yellow
  Color(0xFF212121), // black
];

/// The tool and colour she is drawing with.
class MarkPen {
  final MarkTool tool;
  final Color color;

  const MarkPen(this.tool, this.color);

  MarkPen copyWith({MarkTool? tool, Color? color}) =>
      MarkPen(tool ?? this.tool, color ?? this.color);
}

/// One mark on a note. Points are stored with x as a share of the note's
/// width (0–1) and y in pixels from the top of the note, so marks stay on
/// their words when the note scrolls. A circle keeps two points: the
/// corners of the box it fills.
class Stroke {
  final MarkTool tool;
  final Color color;
  final List<Offset> points;

  const Stroke(this.tool, this.color, this.points);

  Map toMap() => {
    'tool': tool.name,
    'color': color.toARGB32(),
    'points': [
      for (final p in points) ...[p.dx, p.dy],
    ],
  };

  static Stroke? fromMap(Object? m) {
    if (m is! Map) return null;
    final tool = MarkTool.values.asNameMap()[m['tool']];
    final flat = (m['points'] as List?)?.cast<num>() ?? const [];
    if (tool == null || !tool.marks || tool == MarkTool.eraser) return null;
    if (flat.length < 2) return null;
    return Stroke(tool, Color(m['color'] as int), [
      for (var i = 0; i + 1 < flat.length; i += 2)
        Offset(flat[i].toDouble(), flat[i + 1].toDouble()),
    ]);
  }

  /// Points in pixels for a note [width] wide.
  List<Offset> pixels(double width) => [
    for (final p in points) Offset(p.dx * width, p.dy),
  ];

  /// Whether [at] (pixels) is within [radius] of this mark's line.
  bool touches(Offset at, double width, double radius) {
    final px = pixels(width);
    final line = tool == MarkTool.circle ? _ellipse(px.first, px.last) : px;
    return line.any((p) => (p - at).distance <= radius);
  }

  static List<Offset> _ellipse(Offset a, Offset b) {
    final rect = Rect.fromPoints(a, b);
    return [
      for (var i = 0; i < 48; i++)
        rect.center +
            Offset(
              rect.width / 2 * math.cos(i * math.pi / 24),
              rect.height / 2 * math.sin(i * math.pi / 24),
            ),
    ];
  }
}

/// Her marks, one list per note, kept in the UI box.
abstract final class MarksStore {
  static const prefix = 'marks:';

  static String key(String courseId, String noteId) =>
      '$prefix$courseId:$noteId';

  static List<Stroke> read(Box box, String courseId, String noteId) => [
    for (final m in (box.get(key(courseId, noteId)) as List?) ?? const [])
      ?Stroke.fromMap(m),
  ];

  static void write(
    Box box,
    String courseId,
    String noteId,
    List<Stroke> strokes,
  ) => strokes.isEmpty
      ? box.delete(key(courseId, noteId))
      : box.put(key(courseId, noteId), [for (final s in strokes) s.toMap()]);

  /// Every note with marks: (course ID, note ID, number of marks).
  static List<(String, String, int)> marked(Box box) => [
    for (final k in box.keys)
      if (k is String && k.startsWith(prefix))
        if (k.substring(prefix.length).split(':') case [final c, final n])
          (c, n, ((box.get(k) as List?) ?? const []).length),
  ];
}

/// Paints [strokes] over a note and, while [pen] is set, lets her draw:
/// one finger draws, two fingers scroll [scroll].
class MarkLayer extends StatefulWidget {
  const MarkLayer({
    super.key,
    required this.strokes,
    required this.onChanged,
    this.pen,
    this.scroll,
  });

  final List<Stroke> strokes;
  final ValueChanged<List<Stroke>> onChanged;
  final MarkPen? pen;
  final ScrollController? scroll;

  @override
  State<MarkLayer> createState() => _MarkLayerState();
}

class _MarkLayerState extends State<MarkLayer> {
  final _down = <int>{};
  List<Offset>? _live;

  /// Strokes erased in this drag, saved once the finger lifts.
  List<Stroke>? _erasing;

  static const _eraseRadius = 16.0;

  @override
  void didUpdateWidget(MarkLayer old) {
    super.didUpdateWidget(old);
    if (widget.pen == null) {
      _down.clear();
      _live = null;
      _erasing = null;
    }
  }

  Offset _share(Offset p, double width) =>
      Offset((p.dx / width).clamp(0.0, 1.0), p.dy);

  void _onDown(PointerDownEvent e, double width) {
    _down.add(e.pointer);
    if (_down.length > 1) {
      // A second finger: she wants to scroll, not draw.
      setState(() => _live = null);
      _finishErasing();
      return;
    }
    if (widget.pen!.tool == MarkTool.eraser) {
      _erasing = List.of(widget.strokes);
      _erase(e.localPosition, width);
    } else {
      setState(() => _live = [_share(e.localPosition, width)]);
    }
  }

  void _onMove(PointerMoveEvent e, double width) {
    if (_down.length > 1) {
      final scroll = widget.scroll;
      if (scroll != null && scroll.hasClients) {
        final pos = scroll.position;
        scroll.jumpTo(
          (pos.pixels - e.delta.dy / _down.length).clamp(
            pos.minScrollExtent,
            pos.maxScrollExtent,
          ),
        );
      }
      return;
    }
    if (_erasing != null) {
      _erase(e.localPosition, width);
    } else if (_live != null) {
      final p = _share(e.localPosition, width);
      setState(() {
        if (widget.pen!.tool == MarkTool.circle) {
          _live = [_live!.first, p];
        } else {
          _live!.add(p);
        }
      });
    }
  }

  void _onUp(PointerEvent e) {
    _down.remove(e.pointer);
    if (_down.isNotEmpty) return;
    _finishErasing();
    final live = _live;
    _live = null;
    if (live == null) return;
    final pen = widget.pen!;
    if (pen.tool == MarkTool.circle && live.length < 2) {
      setState(() {});
      return;
    }
    // A tap with the pen leaves a dot.
    final points = live.length == 1 ? [live.first, live.first] : live;
    widget.onChanged([...widget.strokes, Stroke(pen.tool, pen.color, points)]);
  }

  void _erase(Offset at, double width) {
    final before = _erasing!.length;
    _erasing!.removeWhere((s) => s.touches(at, width, _eraseRadius));
    if (_erasing!.length != before) setState(() {});
  }

  void _finishErasing() {
    final erased = _erasing;
    _erasing = null;
    if (erased != null && erased.length != widget.strokes.length) {
      widget.onChanged(erased);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pen = widget.pen;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final paint = CustomPaint(
          size: Size.infinite,
          painter: _MarksPainter(
            strokes: [
              ...(_erasing ?? widget.strokes),
              if (_live case final live? when pen != null)
                Stroke(pen.tool, pen.color, live),
            ],
            width: width,
          ),
        );
        if (pen == null) return IgnorePointer(child: paint);
        return Listener(
          key: const ValueKey('mark-layer'),
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _onDown(e, width),
          onPointerMove: (e) => _onMove(e, width),
          onPointerUp: _onUp,
          onPointerCancel: _onUp,
          // Mouse wheel on Windows still scrolls while marking.
          onPointerSignal: (e) {
            final scroll = widget.scroll;
            if (e is PointerScrollEvent &&
                scroll != null &&
                scroll.hasClients) {
              final pos = scroll.position;
              scroll.jumpTo(
                (pos.pixels + e.scrollDelta.dy).clamp(
                  pos.minScrollExtent,
                  pos.maxScrollExtent,
                ),
              );
            }
          },
          child: paint,
        );
      },
    );
  }
}

class _MarksPainter extends CustomPainter {
  _MarksPainter({required this.strokes, required this.width});

  final List<Stroke> strokes;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      final px = s.pixels(width);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      switch (s.tool) {
        case MarkTool.highlighter:
          paint
            ..color = s.color.withValues(alpha: 0.35)
            ..strokeWidth = 20
            ..strokeCap = StrokeCap.butt;
        case MarkTool.pen ||
            MarkTool.circle ||
            MarkTool.eraser ||
            MarkTool.scroll:
          paint
            ..color = s.color
            ..strokeWidth = 3;
      }
      if (s.tool == MarkTool.circle) {
        canvas.drawOval(Rect.fromPoints(px.first, px.last), paint);
        continue;
      }
      final path = Path()..moveTo(px.first.dx, px.first.dy);
      if (px.length == 2 && px.first == px.last) {
        path.lineTo(px.first.dx + 0.1, px.first.dy);
      }
      // Smooth the line through the middle of each pair of points.
      for (var i = 1; i < px.length - 1; i++) {
        final mid = (px[i] + px[i + 1]) / 2;
        path.quadraticBezierTo(px[i].dx, px[i].dy, mid.dx, mid.dy);
      }
      if (px.length > 1) path.lineTo(px.last.dx, px.last.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) => true;
}

/// The bar while the pen is open: tools, colours, undo, clear, and the pen
/// again to close it.
class MarkToolbar extends StatelessWidget {
  const MarkToolbar({
    super.key,
    required this.pen,
    required this.onPen,
    required this.canUndo,
    required this.onUndo,
    required this.onClear,
    required this.onDone,
  });

  final MarkPen pen;
  final ValueChanged<MarkPen> onPen;
  final bool canUndo;
  final VoidCallback onUndo;
  final VoidCallback onClear;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget tool(MarkTool t) {
      final on = pen.tool == t;
      return IconButton(
        key: ValueKey('mark-${t.name}'),
        tooltip: t.label,
        isSelected: on,
        style: IconButton.styleFrom(
          shape: RoundedRectangleBorder(
            side: on
                ? BorderSide(color: colors.primary, width: 2)
                : BorderSide.none,
          ),
          foregroundColor: on ? colors.primary : colors.onSurfaceVariant,
        ),
        icon: Icon(t.icon),
        onPressed: () => onPen(pen.copyWith(tool: t)),
      );
    }

    return Material(
      elevation: 6,
      color: Theme.of(context).cardTheme.color ?? colors.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final t in MarkTool.shown) tool(t),
                const SizedBox(width: 4),
                IconButton(
                  key: const ValueKey('mark-undo'),
                  tooltip: 'Undo',
                  icon: const Icon(Icons.undo),
                  onPressed: canUndo ? onUndo : null,
                ),
                IconButton(
                  key: const ValueKey('mark-clear'),
                  tooltip: 'Clear all marks on this note',
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: canUndo ? onClear : null,
                ),
                const SizedBox(width: 4),
                // The same pen that opened the bar closes it.
                IconButton(
                  key: const ValueKey('mark-done'),
                  tooltip: 'Close the pen',
                  iconSize: 30,
                  color: colors.primary,
                  icon: const Icon(Icons.draw),
                  onPressed: onDone,
                ),
              ],
            ),
            if (pen.tool == MarkTool.pen || pen.tool == MarkTool.highlighter)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final c in markColors)
                      InkWell(
                        key: ValueKey('mark-color-${c.toARGB32()}'),
                        onTap: () => onPen(pen.copyWith(color: c)),
                        child: Container(
                          width: 32,
                          height: 32,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: c,
                            border: Border.all(
                              width: pen.color == c ? 3 : 1,
                              color: pen.color == c
                                  ? colors.onSurface
                                  : colors.outlineVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}
