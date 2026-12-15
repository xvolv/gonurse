import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ref_parser.dart';
import '../../data/settings.dart';
import '../../models/course.dart';
import '../access/access.dart';
import '../access/unlock_screen.dart';
import '../pdf/open_source.dart';
import 'marks.dart';

/// One note to read: breadcrumb, title, then its blocks (headings,
/// paragraphs, lists, steps, Remember), related notes and the next note.
///
/// Double-tap a block to select it for Ask AI; long-press it to open the
/// page of her course file it comes from.
class NotePage extends ConsumerStatefulWidget {
  const NotePage({
    super.key,
    required this.course,
    required this.note,
    required this.onOpenNote,
    required this.onScrolled,
    required this.onToggleLine,
    this.nextNote,
    this.initialOffset = 0,
    this.selectedLines = const {},
    this.highlightedLines = const {},
    this.marks = const [],
    this.onMarks,
    this.pen,
    this.selectionActions,
  });

  final Course course;
  final Note note;
  final Note? nextNote;
  final ValueChanged<String> onOpenNote;
  final ValueChanged<double> onScrolled;
  final double initialOffset;

  /// Double-tap selects or unselects a block (by its number `n`).
  final ValueChanged<int> onToggleLine;
  final Set<int> selectedLines;

  /// Blocks briefly highlighted after she comes back from the AI.
  final Set<int> highlightedLines;

  /// Her pen marks on this note, drawn over the text.
  final List<Stroke> marks;
  final ValueChanged<List<Stroke>>? onMarks;

  /// Set while she is marking: the page then stops scrolling by one finger.
  final MarkPen? pen;

  /// Shown at the right, just above the last selected line (the AI
  /// logos).
  final Widget? selectionActions;

  @override
  ConsumerState<NotePage> createState() => _NotePageState();
}

class _NotePageState extends ConsumerState<NotePage> {
  late final _scroll = ScrollController(
    initialScrollOffset: widget.initialOffset,
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final body = ref.watch(bodyFontSizeProvider);
    final colors = Theme.of(context).colorScheme;
    final note = widget.note;
    final course = widget.course;
    final related = [for (final id in note.links) ?course.notesById[id]];
    final next = widget.nextNote;
    final locked = !ref.watch(unlockedProvider) && !course.isFreeNote(note.id);
    final blocks = locked
        ? note.blocks.take(previewBlocks).toList()
        : note.blocks;
    final lastSelected = blocks
        .where((b) => widget.selectedLines.contains(b.n))
        .lastOrNull;

    return NotificationListener<ScrollEndNotification>(
      onNotification: (_) {
        widget.onScrolled(_scroll.offset);
        return false;
      },
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            controller: _scroll,
            physics: widget.pen == null
                ? null
                : const NeverScrollableScrollPhysics(),
            // Room at the end so the pen button never covers the last lines.
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
            children: [
              Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        note.path.join('  ·  ').toUpperCase(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                          color: colors.secondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        note.title,
                        style: TextStyle(
                          fontSize: body * 1.5,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final block in blocks) ...[
                        if (block == lastSelected &&
                            widget.selectionActions != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6, bottom: 2),
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: widget.selectionActions,
                            ),
                          ),
                        _BlockView(
                          block: block,
                          body: body,
                          selected: widget.selectedLines.contains(block.n),
                          highlighted: widget.highlightedLines.contains(
                            block.n,
                          ),
                          onDoubleTap: block.isHeading
                              ? null
                              : () => widget.onToggleLine(block.n),
                          sourceKeys: course.sources.keys,
                          onRefs: (refs) => locked
                              ? openUnlock(context)
                              : openRefs(context, course, refs),
                        ),
                      ],
                      if (locked) const _LockedRest(),
                      if (related.isNotEmpty) ...[
                        const _Label('Related notes'),
                        for (final r in related)
                          _NoteLink(
                            label: r.title,
                            onTap: () => widget.onOpenNote(r.id),
                          ),
                      ],
                      if (next != null) ...[
                        const _Label('Next'),
                        _NoteLink(
                          key: const ValueKey('next-note'),
                          label: next.title,
                          filled: true,
                          onTap: () => widget.onOpenNote(next.id),
                        ),
                      ],
                    ],
                  ),
                  Positioned.fill(
                    child: MarkLayer(
                      strokes: widget.marks,
                      pen: widget.pen,
                      scroll: _scroll,
                      onChanged: (m) => widget.onMarks?.call(m),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 32, bottom: 10),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.9,
        color: Theme.of(context).colorScheme.secondary,
      ),
    ),
  );
}

/// A flat row that opens another note.
class _NoteLink extends StatelessWidget {
  const _NoteLink({
    super.key,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fg = filled ? colors.onPrimary : colors.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: filled ? colors.primary : Theme.of(context).cardTheme.color,
        shape: filled
            ? const RoundedRectangleBorder()
            : RoundedRectangleBorder(
                side: BorderSide(color: colors.outlineVariant),
              ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
                Icon(Icons.arrow_forward, color: fg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BlockView extends StatelessWidget {
  const _BlockView({
    required this.block,
    required this.body,
    required this.onDoubleTap,
    required this.sourceKeys,
    required this.onRefs,
    this.selected = false,
    this.highlighted = false,
  });

  final Block block;
  final double body;
  final VoidCallback? onDoubleTap;

  /// The course's source keys, to read [Block.ref].
  final Iterable<String> sourceKeys;
  final ValueChanged<List<SourceRef>> onRefs;

  /// Chosen for Ask AI: tinted.
  final bool selected;

  /// Just sent to the AI: briefly tinted when she comes back.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (block.isHeading) {
      return Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 4),
        child: Text(
          block.text,
          style: TextStyle(
            fontSize: body * 1.15,
            fontWeight: FontWeight.w800,
            height: 1.3,
            color: colors.primary,
          ),
        ),
      );
    }
    final refs = parseRefs(block.ref, sourceKeys);
    final remember = block.type == BlockType.remember;
    return Padding(
      padding: EdgeInsets.only(
        top: remember ? 14 : 6,
        bottom: remember ? 8 : 4,
      ),
      child: AnimatedContainer(
        key: ValueKey('line-${block.n}'),
        duration: const Duration(milliseconds: 250),
        color: selected
            ? colors.primaryContainer.withAlpha(170)
            : highlighted
            ? colors.primaryContainer
            : remember
            ? colors.surfaceContainerHighest
            : colors.primaryContainer.withAlpha(0),
        child: InkWell(
          // Single tap does nothing, so reading and scrolling stay calm.
          onDoubleTap: onDoubleTap,
          // Only blocks from her files can be opened there.
          onLongPress: refs.isEmpty ? null : () => onRefs(refs),
          child: Padding(
            padding: remember
                ? const EdgeInsets.fromLTRB(16, 14, 16, 16)
                : const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: _content(colors),
          ),
        ),
      ),
    );
  }

  TextStyle get _text => TextStyle(fontSize: body, height: 1.6);

  Widget _content(ColorScheme colors) => switch (block.type) {
    BlockType.bullets => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in block.items)
          _Item(
            marker: Container(
              width: 7,
              height: 7,
              margin: EdgeInsets.only(top: body * 0.62),
              color: colors.primary,
            ),
            text: Text(item, style: _text),
          ),
      ],
    ),
    BlockType.steps => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, item) in block.items.indexed)
          _Item(
            marker: Container(
              width: 24,
              height: 24,
              margin: EdgeInsets.only(top: body * 0.18),
              alignment: Alignment.center,
              color: colors.secondary,
              child: Text(
                '${i + 1}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: colors.onSecondary,
                ),
              ),
            ),
            text: Text(item, style: _text),
          ),
      ],
    ),
    BlockType.remember => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'REMEMBER',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
            color: colors.primary,
          ),
        ),
        const SizedBox(height: 6),
        Text(block.text, style: _text.copyWith(fontWeight: FontWeight.w600)),
      ],
    ),
    _ => Text(block.text, style: _text),
  };
}

class _Item extends StatelessWidget {
  const _Item({required this.marker, required this.text});

  final Widget marker;
  final Widget text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 26,
          child: Align(alignment: Alignment.topLeft, child: marker),
        ),
        const SizedBox(width: 6),
        Expanded(child: text),
      ],
    ),
  );
}

/// Ends a locked note's preview: the rest is behind the unlock.
class _LockedRest extends StatelessWidget {
  const _LockedRest();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: DecoratedBox(
        key: const ValueKey('note-locked'),
        decoration: BoxDecoration(
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            children: [
              Icon(Icons.lock_outline, size: 32, color: colors.primary),
              const SizedBox(height: 10),
              const Text(
                'The rest of this note is locked',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Unlock GoNurse to read every note and practise every question.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('note-unlock'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: const RoundedRectangleBorder(),
                ),
                icon: const Icon(Icons.lock_open),
                label: const Text('Unlock'),
                onPressed: () => openUnlock(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
