import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ref_parser.dart';
import '../../data/settings.dart';
import '../../models/course.dart';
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
    this.jump,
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

  /// Scrolls to this block (a note's title in a unit) when it changes.
  final JumpTo? jump;

  @override
  ConsumerState<NotePage> createState() => _NotePageState();
}

class _NotePageState extends ConsumerState<NotePage> {
  /// The note's text, for the highlighter: it colours only letters.
  final _textKey = GlobalKey();

  late final _scroll = ScrollController(
    initialScrollOffset: widget.initialOffset,
  )..addListener(_onScroll);

  /// Whether the "back to the top" arrow shows: once she is a screen down.
  bool _farDown = false;

  void _onScroll() {
    final far =
        _scroll.hasClients &&
        _scroll.offset > _scroll.position.viewportDimension * 0.8;
    if (far != _farDown) setState(() => _farDown = far);
  }

  /// Back to the start of the unit at once, however far down she is.
  void _toTop() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  /// Keys of the topic and note titles, to scroll to them.
  final _titleKeys = <int, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _jump(widget.jump);
  }

  @override
  void didUpdateWidget(NotePage old) {
    super.didUpdateWidget(old);
    if (!identical(widget.jump, old.jump)) _jump(widget.jump);
  }

  void _jump(JumpTo? to) {
    if (to == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _titleKeys[to.line]?.currentContext;
      if (target == null || !mounted || !_scroll.hasClients) return;
      final box = target.findRenderObject() as RenderBox?;
      final list =
          _scroll.position.context.storageContext.findRenderObject()
              as RenderBox?;
      if (box == null || list == null) return;
      final y = box.localToGlobal(Offset.zero, ancestor: list).dy;
      _scroll.jumpTo(
        (_scroll.offset + y - 12).clamp(0, _scroll.position.maxScrollExtent),
      );
      widget.onScrolled(_scroll.offset);
    });
  }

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
    final lastSelected = note.blocks
        .where((b) => widget.selectedLines.contains(b.n))
        .lastOrNull;

    final page = NotificationListener<ScrollEndNotification>(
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
                    key: _textKey,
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
                      for (final block in note.blocks) ...[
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
                          key:
                              block.type == BlockType.section ||
                                  block.type == BlockType.topic
                              ? _titleKeys.putIfAbsent(block.n, GlobalKey.new)
                              : null,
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
                          onRefs: (refs) => openRefs(context, course, refs),
                        ),
                      ],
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
                      textKey: _textKey,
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
    return Stack(
      children: [
        Positioned.fill(child: page),
        // Bottom left: back to the top. A bare arrow, like the pen.
        if (_farDown)
          Positioned(
            left: 4,
            bottom: 4,
            child: SafeArea(
              top: false,
              child: IconButton(
                key: const ValueKey('to-top'),
                tooltip: 'Back to the top',
                iconSize: 36,
                color: colors.primary,
                icon: const Icon(Icons.arrow_upward),
                onPressed: _toTop,
              ),
            ),
          ),
      ],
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

/// A request to scroll to block [line]; a new object each time, so the
/// same line can be asked for twice.
class JumpTo {
  final int line;
  JumpTo(this.line);
}

class _BlockView extends StatelessWidget {
  const _BlockView({
    super.key,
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
    if (block.type == BlockType.topic) {
      // A topic over several notes: a small label with a rule.
      return Padding(
        padding: const EdgeInsets.only(top: 40, bottom: 0),
        child: Container(
          padding: const EdgeInsets.only(top: 10),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.primary, width: 2)),
          ),
          child: Text(
            block.text.toUpperCase(),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
              color: colors.secondary,
            ),
          ),
        ),
      );
    }
    if (block.type == BlockType.section) {
      // A note's title inside the unit.
      return Padding(
        padding: const EdgeInsets.only(top: 34, bottom: 2),
        child: Text(
          block.text,
          style: TextStyle(
            fontSize: body * 1.32,
            fontWeight: FontWeight.w800,
            height: 1.25,
          ),
        ),
      );
    }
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
