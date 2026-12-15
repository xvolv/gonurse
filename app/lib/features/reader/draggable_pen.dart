import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

/// The "Mark this note" pen: a bare icon floating over the note. Drag it
/// anywhere; it stays where it was left, also next time (kept in [box] as a
/// fraction of the space, so it fits after turning the phone). Tap to mark.
class DraggablePen extends StatefulWidget {
  const DraggablePen({super.key, required this.box, required this.onTap});

  final Box box;
  final VoidCallback onTap;

  static const boxKey = 'pen_position';
  static const size = 56.0;

  @override
  State<DraggablePen> createState() => _DraggablePenState();
}

class _DraggablePenState extends State<DraggablePen> {
  /// Where the pen is, from 0 to 1 across and down the free space.
  late Offset _at = _load();

  Offset _load() {
    final saved = widget.box.get(DraggablePen.boxKey);
    if (saved is List && saved.length == 2) {
      return Offset(
        (saved[0] as num).toDouble().clamp(0, 1),
        (saved[1] as num).toDouble().clamp(0, 1),
      );
    }
    return const Offset(1, 0.97); // bottom right, where a button would be
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const s = DraggablePen.size;
      const margin = 8.0;
      final free = Size(
        (box.maxWidth - s - 2 * margin).clamp(0, double.infinity),
        (box.maxHeight - s - 2 * margin).clamp(0, double.infinity),
      );
      return Stack(
        children: [
          Positioned(
            left: margin + _at.dx * free.width,
            top: margin + _at.dy * free.height,
            child: GestureDetector(
              onPanUpdate: (d) => setState(() {
                _at = Offset(
                  free.width == 0
                      ? 0
                      : (_at.dx + d.delta.dx / free.width).clamp(0, 1),
                  free.height == 0
                      ? 0
                      : (_at.dy + d.delta.dy / free.height).clamp(0, 1),
                );
              }),
              onPanEnd: (_) =>
                  widget.box.put(DraggablePen.boxKey, [_at.dx, _at.dy]),
              child: IconButton(
                key: const ValueKey('mark-pen'),
                tooltip: 'Mark this note. Drag to move.',
                iconSize: 36,
                constraints: const BoxConstraints.tightFor(width: s, height: s),
                color: Theme.of(context).colorScheme.primary,
                onPressed: widget.onTap,
                icon: const Icon(Icons.draw),
              ),
            ),
          ),
        ],
      );
    },
  );
}
