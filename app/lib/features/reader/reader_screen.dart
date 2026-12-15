import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../access/access.dart';
import '../access/unlock_screen.dart';
import 'package:hive/hive.dart';

import '../../data/providers.dart';
import '../../models/course.dart';
import '../ask/ai_target.dart';
import '../ask/ask_action.dart';
import '../ask/ask_button.dart';
import '../ask/prompt_templates.dart';
import 'marks.dart';
import 'note_page.dart';
import '../../widgets/floating_top_bar.dart';

/// Where she was reading, saved so the app reopens there.
class LastPosition {
  static const key = 'last_note';

  final String courseId;
  final String noteId;
  final double offset;

  const LastPosition(this.courseId, this.noteId, this.offset);

  static LastPosition? read(Box box) {
    final m = box.get(key) as Map?;
    if (m == null) return null;
    return LastPosition(
      m['course'] as String,
      m['note'] as String,
      (m['offset'] as num).toDouble(),
    );
  }

  void save(Box box) =>
      box.put(key, {'course': courseId, 'note': noteId, 'offset': offset});
}

/// Notes one per page. Swiping moves through the whole course in order, so
/// the end of a topic continues into the next topic.
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    super.key,
    required this.courseId,
    required this.noteId,
    this.initialOffset = 0,
  });

  final String courseId;
  final String noteId;
  final double initialOffset;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  late final PageController _pages;
  late int _index;

  /// Lines selected (double-tap) in the current note, by line number.
  /// Swiping to another note clears them.
  final _selected = <int>{};

  /// Lines she sent to the AI, briefly highlighted when she comes back.
  AskPending? _highlight;
  Timer? _highlightTimer;

  /// Runs for 2 seconds after sending; resumes during it are ignored.
  Timer? _justAsked;

  late final AppLifecycleListener _lifecycle;

  /// The floating pen: null while reading, set while marking.
  MarkPen? _pen;

  /// The last tool and colour, so the pen reopens the way she left it.
  MarkPen _lastPen = MarkPen(MarkTool.pen, markColors.first);

  /// Marks per note ID, read from the box the first time a note shows.
  final _marks = <String, List<Stroke>>{};

  @override
  void initState() {
    super.initState();
    final course = ref.read(courseProvider(widget.courseId));
    final i = course?.allNotes.indexWhere((n) => n.id == widget.noteId) ?? -1;
    _index = i < 0 ? 0 : i;
    _pages = PageController(initialPage: _index);
    _save(widget.noteId, widget.initialOffset);
    _lifecycle = AppLifecycleListener(onResume: _showPendingHighlight);
    // Also covers the app being closed while she was in the AI app.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _showPendingHighlight(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _highlightTimer?.cancel();
    _justAsked?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _save(String noteId, double offset) => LastPosition(
    widget.courseId,
    noteId,
    offset,
  ).save(ref.read(uiBoxProvider));

  void _showPendingHighlight() {
    // On Windows the app briefly regains focus while the browser opens; that
    // is not her coming back, so keep the highlight for the real return.
    if (_justAsked?.isActive ?? false) return;
    final box = ref.read(uiBoxProvider);
    final pending = AskPending.read(box);
    if (pending == null || !mounted) return;
    AskPending.clear(box);
    setState(() => _highlight = pending);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _highlight = null);
    });
  }

  List<Stroke> _marksOf(String noteId) => _marks[noteId] ??= MarksStore.read(
    ref.read(uiBoxProvider),
    widget.courseId,
    noteId,
  );

  void _setMarks(String noteId, List<Stroke> strokes) {
    setState(() => _marks[noteId] = strokes);
    MarksStore.write(ref.read(uiBoxProvider), widget.courseId, noteId, strokes);
  }

  Future<void> _clearMarks(String noteId) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear marks?'),
        content: const Text('All your marks on this note will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('mark-clear-yes'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (sure ?? false) _setMarks(noteId, const []);
  }

  void _toggle(int n) {
    setState(
      () => _selected.contains(n) ? _selected.remove(n) : _selected.add(n),
    );
  }

  /// Sends the selected lines (in note order) to the AI with [mode].
  void _send(Note note, AiTarget target, AskMode mode) {
    final lines = [
      for (final b in note.readable)
        if (_selected.contains(b.n)) b,
    ];
    if (lines.isEmpty) return;
    setState(_selected.clear);
    _justAsked?.cancel();
    _justAsked = Timer(const Duration(seconds: 2), () {});
    askAboutLines(
      context: context,
      ref: ref,
      course: ref.read(courseProvider(widget.courseId))!,
      note: note,
      lines: lines,
      mode: mode,
      target: target,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(courseOpenProvider(widget.courseId))) {
      return const LockedCourse();
    }
    final course = ref.watch(courseProvider(widget.courseId));
    if (course == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final notes = course.allNotes;
    final current = notes[_index.clamp(0, notes.length - 1)];
    final topic = course.topicByNoteId[current.id]!;
    final position =
        '[ ${topic.notes.indexOf(current) + 1} | ${topic.notes.length} ]';

    return Scaffold(
      appBar: PageTopBar(
        title: Text(topic.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (_selected.isNotEmpty)
            IconButton(
              key: const ValueKey('clear-selection'),
              icon: const Icon(Icons.close),
              onPressed: () => setState(_selected.clear),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 20, left: 4),
            child: Center(
              child: Text(
                position,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: _pen != null
          ? null
          // Just the pen, floating: no button box behind it.
          : IconButton(
              key: const ValueKey('mark-pen'),
              tooltip: 'Mark this note',
              iconSize: 36,
              color: Theme.of(context).colorScheme.primary,
              onPressed: () => setState(() {
                _selected.clear();
                _pen = _lastPen;
              }),
              icon: const Icon(Icons.draw),
            ),
      bottomNavigationBar: _pen == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Center(
                  heightFactor: 1,
                  child: FittedBox(
                    child: MarkToolbar(
                      pen: _pen!,
                      onPen: (p) => setState(() => _pen = _lastPen = p),
                      canUndo: _marksOf(current.id).isNotEmpty,
                      onUndo: () {
                        final m = _marksOf(current.id);
                        _setMarks(current.id, m.sublist(0, m.length - 1));
                      },
                      onClear: () => _clearMarks(current.id),
                      onDone: () => setState(() => _pen = null),
                    ),
                  ),
                ),
              ),
            ),
      body: PageView.builder(
        controller: _pages,
        // While marking, one finger draws instead of turning the page.
        physics: _pen == null ? null : const NeverScrollableScrollPhysics(),
        itemCount: notes.length,
        onPageChanged: (i) {
          // The selection belongs to one note.
          setState(() {
            _index = i;
            _selected.clear();
          });
          _save(notes[i].id, 0);
        },
        itemBuilder: (context, i) => NotePage(
          key: ValueKey(notes[i].id),
          course: course,
          note: notes[i],
          nextNote: i + 1 < notes.length ? notes[i + 1] : null,
          initialOffset: notes[i].id == widget.noteId
              ? widget.initialOffset
              : 0,
          onScrolled: (offset) => _save(notes[i].id, offset),
          onOpenNote: (id) {
            final target = notes.indexWhere((n) => n.id == id);
            if (target >= 0) _pages.jumpToPage(target);
          },
          selectedLines: i == _index ? _selected : const {},
          selectionActions: i == _index && _selected.isNotEmpty && _pen == null
              ? AskAiChoices(
                  onSend: (target, mode) => _send(notes[i], target, mode),
                )
              : null,
          onToggleLine: _toggle,
          highlightedLines: _highlight?.noteId == notes[i].id
              ? _highlight!.lines
              : const {},
          marks: _marksOf(notes[i].id),
          onMarks: (m) => _setMarks(notes[i].id, m),
          pen: i == _index ? _pen : null,
        ),
      ),
    );
  }
}
