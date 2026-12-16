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
import 'draggable_pen.dart';
import 'marks.dart';
import '../../widgets/keep_screen_on.dart';
import 'note_page.dart';
import '../../widgets/floating_top_bar.dart';
import '../courses/course_download.dart';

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

/// One unit per page: all its notes in one scroll (see [UnitPage]), so
/// tapping a unit is enough to read it. Swiping moves to the next unit.
///
/// [noteId] is a unit (`unit:<id>`) or one note: then its unit opens at
/// that note's title (from search, Resume, related notes, the exam).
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

  /// Whether one finger marks the note now (Scroll is chosen: it doesn't).
  bool get _marking => _pen?.tool.marks ?? false;

  /// The last tool and colour, so the pen reopens the way she left it.
  MarkPen _lastPen = MarkPen(MarkTool.pen, markColors.first);

  /// Marks per note ID, read from the box the first time a note shows.
  final _marks = <String, List<Stroke>>{};

  /// Where to scroll on each unit page (a note's title), by unit page ID.
  final _jumps = <String, JumpTo>{};

  /// The unit page and line for a unit or note ID; null if unknown.
  (int, int?)? _find(Course course, String id) {
    for (final (i, u) in course.units.indexed) {
      if (UnitPage.idOf(u) == id) return (i, null);
    }
    final unit = course.unitByNoteId[id];
    if (unit == null) return null;
    return (course.units.indexOf(unit), course.pageOf(unit).starts[id]);
  }

  @override
  void initState() {
    super.initState();
    final course = ref.read(courseProvider(widget.courseId));
    final found = course == null ? null : _find(course, widget.noteId);
    _index = found?.$1 ?? 0;
    _pages = PageController(initialPage: _index);
    if (course != null && course.units.isNotEmpty) {
      final page = course.pageOf(course.units[_index]).note.id;
      final line = found?.$2;
      // A note asked for: its title; a unit: where she was.
      if (line != null && line > 1) _jumps[page] = JumpTo(line);
      _save(page, line == null ? widget.initialOffset : 0);
    }
    _lifecycle = AppLifecycleListener(onResume: _showPendingHighlight);
    readingStarted();
    // Also covers the app being closed while she was in the AI app.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _showPendingHighlight(),
    );
  }

  @override
  void dispose() {
    readingEnded();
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

  /// Clears every mark on the note at once, without asking.
  void _clearMarks(String noteId) => _setMarks(noteId, const []);

  void _toggle(int n) {
    setState(
      () => _selected.contains(n) ? _selected.remove(n) : _selected.add(n),
    );
  }

  /// Sends the selected lines (in order) to the AI with [mode]; the prompt
  /// names the note the first line comes from.
  void _send(UnitPage page, AiTarget target, AskMode mode) {
    final note = page.note;
    final lines = [
      for (final b in note.readable)
        if (_selected.contains(b.n)) b,
    ];
    if (lines.isEmpty) return;
    final from = page.sourceOf[lines.first.n];
    setState(_selected.clear);
    _justAsked?.cancel();
    _justAsked = Timer(const Duration(seconds: 2), () {});
    askAboutLines(
      context: context,
      ref: ref,
      course: ref.read(courseProvider(widget.courseId))!,
      note: from == null ? note : _askNote(note, from),
      lines: lines,
      mode: mode,
      target: target,
    );
  }

  /// The note named in the prompt, with the unit page's ID so the lines
  /// light up on this page when she comes back.
  Note _askNote(Note page, Note from) => Note(
    id: page.id,
    title: from.title,
    path: from.path,
    blocks: page.blocks,
  );

  /// Opens a unit or note: its unit page, at that note's title.
  void _open(Course course, String id) {
    final found = _find(course, id);
    if (found == null) return;
    final (i, line) = found;
    final page = course.pageOf(course.units[i]).note.id;
    setState(() {
      if (line != null) _jumps[page] = JumpTo(line);
    });
    if (i != _index) _pages.jumpToPage(i);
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
    if (course.outline) return CourseDownload(title: course.course);
    final units = course.units;
    final unit = units[_index.clamp(0, units.length - 1)];
    final current = course.pageOf(unit).note;
    final position = '[ ${_index + 1} | ${units.length} ]';

    return Scaffold(
      appBar: PageTopBar(
        title: Text(unit.title, overflow: TextOverflow.ellipsis),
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
      body: Stack(
        children: [
          Positioned.fill(child: _units(course)),
          if (_pen == null)
            Positioned.fill(
              child: DraggablePen(
                box: ref.read(uiBoxProvider),
                onTap: () => setState(() {
                  _selected.clear();
                  // Opens on Scroll: nothing is drawn until a tool is chosen.
                  _pen = _lastPen.copyWith(tool: MarkTool.scroll);
                }),
              ),
            ),
        ],
      ),
    );
  }

  Widget _units(Course course) {
    final units = course.units;
    return PageView.builder(
      controller: _pages,
      // While marking, one finger draws instead of turning the page.
      physics: _marking ? const NeverScrollableScrollPhysics() : null,
      itemCount: units.length,
      onPageChanged: (i) {
        // The selection belongs to one page.
        setState(() {
          _index = i;
          _selected.clear();
          // A jump is used once: coming back to a unit keeps her place.
          final here = course.pageOf(units[i]).note.id;
          _jumps.removeWhere((id, _) => id != here);
        });
        _save(course.pageOf(units[i]).note.id, 0);
      },
      itemBuilder: (context, i) {
        final page = course.pageOf(units[i]);
        final note = page.note;
        final next = i + 1 < units.length
            ? course.pageOf(units[i + 1]).note
            : null;
        return NotePage(
          key: ValueKey(note.id),
          course: course,
          note: note,
          nextNote: next,
          jump: _jumps[note.id],
          initialOffset: i == _index && widget.noteId == note.id
              ? widget.initialOffset
              : 0,
          onScrolled: (offset) => _save(note.id, offset),
          onOpenNote: (id) => _open(course, id),
          selectedLines: i == _index ? _selected : const {},
          selectionActions: i == _index && _selected.isNotEmpty && !_marking
              ? AskAiChoices(
                  onSend: (target, mode) => _send(page, target, mode),
                )
              : null,
          onToggleLine: _toggle,
          highlightedLines: _highlight?.noteId == note.id
              ? _highlight!.lines
              : const {},
          marks: _marksOf(note.id),
          onMarks: (m) => _setMarks(note.id, m),
          pen: i == _index && _marking ? _pen : null,
        );
      },
    );
  }
}
