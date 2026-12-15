import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../data/providers.dart';
import '../ask/ask_action.dart';
import '../ask/ask_button.dart';
import '../ask/prompt_templates.dart';
import '../../widgets/floating_top_bar.dart';
import '../../widgets/keep_screen_on.dart';
import '../reader/draggable_pen.dart';
import '../reader/marks.dart';
import 'pdf_store.dart';
import 'pdf_view.dart';

/// Reads a PDF: her own (a [file]) or a course source file (an [asset]).
///
/// Search with every match lit, contents, bookmarks, go to a page, a night
/// mode, a handle to drag through long books, and the same pen as the
/// notes: Highlighter (only on text), Pen, Eraser, Undo, Clear.
class PdfReaderScreen extends ConsumerStatefulWidget {
  const PdfReaderScreen({
    super.key,
    required this.doc,
    required this.title,
    this.asset,
    this.file,
    required this.initialPage,
    this.pages = 0,
    this.unit = 'Page',
    this.onPage,
    this.onPageCount,
    this.onSend,
  });

  /// Names this PDF in [PdfStore]: `my:<id>` or `src:<file name>`.
  final String doc;
  final String title;
  final String? asset;
  final String? file;
  final int initialPage;

  /// How many pages, when known before opening (0: not yet).
  final int pages;

  /// "Page", or "Slide" for slides.
  final String unit;
  final ValueChanged<int>? onPage;
  final ValueChanged<int>? onPageCount;

  /// Sends the file to another app; only her own PDFs can be sent.
  final VoidCallback? onSend;

  @override
  ConsumerState<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends ConsumerState<PdfReaderScreen> {
  static const nightKey = 'pdf_night';

  final _controller = PdfViewerController();

  /// Made once the PDF is open: it reads the open document.
  PdfTextSearcher? _searcher;
  final _query = TextEditingController();

  late int _page = math.max(1, widget.initialPage);
  late int _pages = widget.pages;
  bool _searching = false;

  /// The pen bar is open while this is set; [MarkTool.scroll] draws nothing.
  MarkPen? _pen;
  MarkPen _lastPen = MarkPen(MarkTool.pen, markColors.first);

  /// Marks per page, read from the store when first painted.
  final _marks = <int, List<Stroke>>{};

  /// What the finger is doing now, on page [_livePage].
  int? _livePage;
  List<Offset>? _live;
  Offset? _textFrom;
  Offset? _textTo;
  List<Stroke>? _erasing;
  final _down = <int>{};

  /// Each page's text, for the text highlighter (null: a picture, no text).
  final _text = <int, PageText?>{};

  Box get _box => ref.read(uiBoxProvider);
  bool get _night => _box.get(nightKey, defaultValue: false) as bool;
  bool get _marking => _pen?.tool.marks ?? false;
  bool get _ready => _controller.isReady;

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    readingStarted();
  }

  @override
  void dispose() {
    readingEnded();
    _searcher?.removeListener(_refresh);
    _searcher?.dispose();
    _query.dispose();
    super.dispose();
  }

  // Pages -------------------------------------------------------------

  void _onPage(int page) {
    if (!mounted || page == _page) return;
    setState(() => _page = page);
    widget.onPage?.call(page);
  }

  void _onPageCount(int pages) {
    if (!mounted) return;
    setState(() {
      _pages = pages;
      _makeSearcher();
    });
    widget.onPageCount?.call(pages);
  }

  Future<void> _goTo(int page) async {
    final p = page.clamp(1, math.max(1, _pages)).toInt();
    if (_ready) await _controller.goToPage(pageNumber: p);
    _onPage(p);
  }

  Future<void> _askPage() async {
    final page = await showDialog<int>(
      context: context,
      builder: (_) => _GoToPageDialog(unit: widget.unit, pages: _pages),
    );
    if (page != null) await _goTo(page);
  }

  // Marks -------------------------------------------------------------

  List<Stroke> _marksOf(int page) =>
      _marks[page] ??= PdfStore.marks(_box, widget.doc, page);

  void _setMarks(int page, List<Stroke> marks) {
    _marks[page] = marks;
    PdfStore.setMarks(_box, widget.doc, page, marks);
    _repaint();
  }

  /// Redraws the pages (marks), and the bar (Undo, Clear).
  void _repaint() {
    _invalidate();
    _refresh();
  }

  /// Redraws only the pages: cheap enough for every finger move.
  void _invalidate() {
    if (_ready) _controller.invalidate();
  }

  void _paintPage(Canvas canvas, Rect pageRect, PdfPage page) {
    final n = page.pageNumber;
    final shown = [
      ...(n == _livePage && _erasing != null ? _erasing! : _marksOf(n)),
      ?_liveStroke(n),
    ];
    if (shown.isEmpty) return;
    final night = _night;
    paintPageMarks(canvas, pageRect, [
      for (final s in shown) Stroke(s.tool, ink(s.color, night), s.points),
    ]);
  }

  Stroke? _liveStroke(int page) {
    final pen = _pen;
    if (pen == null || page != _livePage) return null;
    if (_live case final live?) return Stroke(pen.tool, pen.color, live);
    if (_textFrom case final from?) {
      final boxes = _textBoxes(page, from, _textTo ?? from);
      if (boxes.isEmpty) return null;
      return Stroke(MarkTool.textHighlighter, pen.color, [
        for (final r in boxes) ...[r.topLeft, r.bottomRight],
      ]);
    }
    return null;
  }

  /// The page under [local] (a point on the view) and where on it, as
  /// shares of the page; [page] keeps a stroke on the page it began on.
  (int, Offset)? _hit(Offset local, {int? page}) {
    if (!_ready) return null;
    final doc = _controller.localToDocument(local);
    final layouts = _controller.layout.pageLayouts;
    var n = page;
    if (n == null) {
      for (var i = 0; i < layouts.length; i++) {
        if (layouts[i].contains(doc)) {
          n = i + 1;
          break;
        }
      }
    }
    if (n == null || n > layouts.length) return null;
    final r = layouts[n - 1];
    return (
      n,
      Offset(
        ((doc.dx - r.left) / r.width).clamp(0.0, 1.0),
        ((doc.dy - r.top) / r.height).clamp(0.0, 1.0),
      ),
    );
  }

  /// One page pixel in page shares, for the eraser's reach.
  double _eraseRadius(int page) {
    final r = _controller.layout.pageLayouts[page - 1];
    // 14 screen pixels, whatever the zoom.
    return 14 / _controller.currentZoom / r.width;
  }

  List<Rect> _textBoxes(int page, Offset from, Offset to) {
    final text = _text[page];
    if (text == null) return const [];
    final r = _controller.layout.pageLayouts[page - 1];
    return text.highlight(from, to, r.height / r.width);
  }

  Future<void> _loadText(int page) async {
    if (_text.containsKey(page) || !_ready) return;
    _text[page] = null;
    try {
      final text = await pageTextOf(_controller.pages[page - 1]);
      _text[page] = text.isEmpty ? null : text;
    } catch (_) {
      _text[page] = null;
    }
    if (!mounted) return;
    if (_text[page] == null && _pen?.tool == MarkTool.textHighlighter) {
      _say(
        'This page is a picture of text, so the highlighter cannot find '
        'words on it. Use the pen instead.',
      );
    }
    _repaint();
  }

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _onDown(PointerDownEvent e) {
    _down.add(e.pointer);
    if (_down.length > 1) {
      // A second finger: she wants to move the page, not draw.
      _cancelLive();
      return;
    }
    final hit = _hit(e.localPosition);
    if (hit == null) return;
    final (page, at) = hit;
    _livePage = page;
    switch (_pen!.tool) {
      case MarkTool.textHighlighter:
        _textFrom = _textTo = at;
        _loadText(page);
      case MarkTool.eraser:
        _erasing = List.of(_marksOf(page));
        _erase(page, at);
      default:
        _live = [at];
    }
    _repaint();
  }

  void _onMove(PointerMoveEvent e) {
    if (_down.length > 1) {
      // Two fingers move the pages.
      if (_ready) {
        final d = e.delta / _down.length.toDouble();
        _controller.value = _controller.makeMatrixInSafeRange(
          Matrix4.translationValues(d.dx, d.dy, 0) * _controller.value,
        );
      }
      return;
    }
    final page = _livePage;
    if (page == null) return;
    final hit = _hit(e.localPosition, page: page);
    if (hit == null) return;
    final at = hit.$2;
    if (_textFrom != null) {
      _textTo = at;
    } else if (_erasing != null) {
      _erase(page, at);
    } else if (_live != null) {
      _live!.add(at);
    }
    _invalidate();
  }

  void _onUp(PointerEvent e) {
    _down.remove(e.pointer);
    if (_down.isNotEmpty) return;
    final page = _livePage;
    if (page == null) return;
    final pen = _pen!;
    if (_erasing case final erased?) {
      if (erased.length != _marksOf(page).length) _setMarks(page, erased);
    } else if (_textFrom != null) {
      if (_liveStroke(page) case final s?) {
        _setMarks(page, [..._marksOf(page), s]);
      }
    } else if (_live case final live?) {
      final points = live.length == 1 ? [live.first, live.first] : live;
      _setMarks(page, [..._marksOf(page), Stroke(pen.tool, pen.color, points)]);
    }
    _cancelLive();
  }

  void _cancelLive() {
    _livePage = null;
    _live = null;
    _textFrom = _textTo = null;
    _erasing = null;
    _repaint();
  }

  void _erase(int page, Offset at) {
    final radius = _eraseRadius(page);
    final r = _controller.layout.pageLayouts[page - 1];
    final unit = Rect.fromLTWH(0, 0, 1, r.height / r.width);
    _erasing!.removeWhere(
      (s) => touchesOnPage(
        s,
        Offset(at.dx, at.dy),
        // Shares across and down to a square page of width 1.
        unit,
        radius,
      ),
    );
  }

  void _clearPage() => _setMarks(_page, const []);

  void _undo() {
    final m = _marksOf(_page);
    if (m.isNotEmpty) _setMarks(_page, m.sublist(0, m.length - 1));
  }

  // Search ------------------------------------------------------------

  /// The searcher reads the open document, so it is made once that is
  /// ready: when the page count comes, or when search opens.
  PdfTextSearcher? _makeSearcher() {
    if (_searcher == null && _ready) {
      _searcher = PdfTextSearcher(_controller)..addListener(_refresh);
    }
    return _searcher;
  }

  void _openSearch() => setState(() {
    _makeSearcher();
    _searching = true;
    _pen = null;
  });

  void _closeSearch() {
    _searcher?.resetTextSearch();
    _query.clear();
    setState(() => _searching = false);
    _repaint();
  }

  void _setNight(bool on) {
    _box.put(nightKey, on);
    _repaint();
  }

  // Ask AI ------------------------------------------------------------

  /// Adds "Ask AI" next to Copy on selected text.
  void _customizeMenu(
    PdfViewerContextMenuBuilderParams params,
    List<ContextMenuButtonItem> items,
  ) {
    items.add(
      ContextMenuButtonItem(
        label: 'Ask AI',
        onPressed: () async {
          final text = await params.textSelectionDelegate.getSelectedText();
          params.dismissContextMenu();
          if (mounted && text.trim().isNotEmpty) _askAi(text);
        },
      ),
    );
  }

  /// The prompt for [text] from this file: one paragraph (the PDF's line
  /// breaks are only where its lines ended), with the file and page as the
  /// topic.
  String _prompt(AskMode mode, String text) {
    return fillTemplate(
      ref.read(promptTemplatesProvider)[mode]!,
      topic: '${widget.title}, ${widget.unit.toLowerCase()} $_page',
      text: joinLines([pdfPromptText(text)]),
    );
  }

  Future<void> _askAi(String text) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Ask AI about this',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              text.replaceAll(RegExp(r'\s+'), ' ').trim(),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                height: 1.4,
                color: Theme.of(sheet).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: AskAiChoices(
                onSend: (target, mode) {
                  // The copy starts inside the tap, as it must.
                  askWithPrompt(
                    context: context,
                    ref: ref,
                    prompt: _prompt(mode, text),
                    target: target,
                  );
                  Navigator.pop(sheet);
                },
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Tap an AI for the Amharic explanation; hold it for more '
              'choices.',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(sheet).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  // Page notes ---------------------------------------------------------

  Future<void> _editNote(int page) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(
        title: 'Note on ${widget.unit.toLowerCase()} $page',
        text: PdfStore.note(_box, widget.doc, page) ?? '',
      ),
    );
    if (text == null) return;
    PdfStore.setNote(_box, widget.doc, page, text);
    _refresh();
  }

  // Sheets ------------------------------------------------------------

  Future<void> _openContents() async {
    final outline = _ready
        ? await _controller.document.loadOutline().catchError(
            (_) => <PdfOutlineNode>[],
          )
        : <PdfOutlineNode>[];
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ContentsSheet(
        outline: outline,
        document: _ready ? _controller.document : null,
        pages: _pages,
        current: _page,
        doc: widget.doc,
        box: _box,
        unit: widget.unit,
        onDest: (dest) {
          Navigator.pop(context);
          if (_ready) _controller.goToDest(dest);
        },
        onPage: (page) {
          Navigator.pop(context);
          _goTo(page);
        },
      ),
    );
    _refresh(); // a bookmark may have been renamed or removed
  }

  // Build -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final night = _night;
    final marked = PdfStore.isBookmarked(_box, widget.doc, _page);
    final pageNote = PdfStore.note(_box, widget.doc, _page);
    final view = ref.watch(pdfViewBuilderProvider)(
      PdfViewConfig(
        asset: widget.asset,
        file: widget.file,
        initialPage: math.max(1, widget.initialPage),
        onPageChanged: _onPage,
        onPageCount: _onPageCount,
        controller: _controller,
        night: night,
        customizeMenu: _customizeMenu,
        pagePaint: [?_searcher?.pageTextMatchPaintCallback, _paintPage],
      ),
    );

    return Scaffold(
      backgroundColor: night ? const Color(0xFF121212) : null,
      appBar: PageTopBar(
        title: InkWell(
          key: const ValueKey('pdf-go-to'),
          onTap: _askPage,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16),
              ),
              Text(
                _pages > 0
                    ? '${widget.unit} $_page of $_pages'
                    : '${widget.unit} $_page',
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            key: const ValueKey('pdf-search'),
            tooltip: 'Search in this file',
            icon: const Icon(Icons.search),
            onPressed: _openSearch,
          ),
          IconButton(
            key: const ValueKey('pdf-bookmark'),
            tooltip: marked ? 'Remove the bookmark' : 'Bookmark this page',
            isSelected: marked,
            icon: const Icon(Icons.bookmark_border),
            selectedIcon: Icon(Icons.bookmark, color: colors.primary),
            onPressed: () {
              PdfStore.toggleBookmark(_box, widget.doc, _page);
              _refresh();
              _say(
                marked
                    ? '${widget.unit} $_page: bookmark removed'
                    : '${widget.unit} $_page bookmarked',
              );
            },
          ),
          PopupMenuButton<String>(
            key: const ValueKey('pdf-more'),
            tooltip: 'More',
            onSelected: (a) => switch (a) {
              'contents' => _openContents(),
              'page' => _askPage(),
              'night' => _setNight(!night),
              'send' => widget.onSend?.call(),
              'note' => _editNote(_page),
              _ => null,
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'note',
                child: ListTile(
                  leading: const Icon(Icons.sticky_note_2_outlined),
                  title: Text(
                    pageNote == null
                        ? 'Write a note on this ${widget.unit.toLowerCase()}'
                        : 'Edit the note on this ${widget.unit.toLowerCase()}',
                  ),
                ),
              ),
              const PopupMenuItem(
                value: 'contents',
                child: ListTile(
                  leading: Icon(Icons.toc),
                  title: Text('Contents and bookmarks'),
                ),
              ),
              PopupMenuItem(
                value: 'page',
                child: ListTile(
                  leading: const Icon(Icons.numbers),
                  title: Text('Go to a ${widget.unit.toLowerCase()}'),
                ),
              ),
              PopupMenuItem(
                value: 'night',
                child: ListTile(
                  leading: Icon(
                    night
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                  ),
                  title: Text(night ? 'Day pages' : 'Night pages'),
                ),
              ),
              if (widget.onSend != null)
                const PopupMenuItem(
                  value: 'send',
                  child: ListTile(
                    leading: Icon(Icons.send_outlined),
                    title: Text('Send this PDF'),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (_searching)
            _SearchBar(
              controller: _query,
              searcher: _searcher,
              onChanged: (q) {
                final t = q.trim();
                final searcher = _makeSearcher();
                if (t.isEmpty) {
                  searcher?.resetTextSearch();
                } else {
                  searcher?.startTextSearch(t);
                }
                _refresh();
              },
              onClose: _closeSearch,
            ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: view),
                if (pageNote != null && !_searching)
                  Positioned(
                    left: 12,
                    right: 64,
                    top: 8,
                    child: _NoteBar(
                      text: pageNote,
                      onTap: () => _editNote(_page),
                    ),
                  ),
                if (_marking)
                  Positioned.fill(
                    child: Listener(
                      key: const ValueKey('pdf-mark-layer'),
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _onDown,
                      onPointerMove: _onMove,
                      onPointerUp: _onUp,
                      onPointerCancel: _onUp,
                    ),
                  ),
                if (_pen == null && !_searching)
                  Positioned.fill(
                    child: DraggablePen(
                      box: _box,
                      onTap: () => setState(
                        () => _pen = _lastPen.copyWith(tool: MarkTool.scroll),
                      ),
                    ),
                  ),
              ],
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
                      onPen: (p) => setState(() {
                        _pen = _lastPen = p;
                        if (p.tool == MarkTool.textHighlighter) {
                          _loadText(_page);
                        }
                      }),
                      canUndo: _marksOf(_page).isNotEmpty,
                      onUndo: _undo,
                      onClear: _clearPage,
                      onDone: () => setState(() => _pen = null),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Search box under the top bar: matches as you type, "3 of 27", up and
/// down to move between them.
class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.searcher,
    required this.onChanged,
    required this.onClose,
  });

  final TextEditingController controller;

  /// Null until the PDF is open.
  final PdfTextSearcher? searcher;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final s = searcher;
    final count = s?.matches.length ?? 0;
    final index = s?.currentIndex;
    final query = controller.text.trim();
    // Typing starts the search a moment later: until then, not "Not found".
    final waiting = query.isNotEmpty && s?.pattern != query;
    final status = s == null
        ? ''
        : waiting
        ? 'Searching'
        : s.isSearching
        ? 'Searching page ${s.searchingPageNumber ?? ''}'
              '${s.totalPageCount == null ? '' : ' of ${s.totalPageCount}'}'
        : controller.text.trim().isEmpty
        ? ''
        : count == 0
        ? 'Not found'
        : '${(index ?? 0) + 1} of $count';
    return Material(
      color: Theme.of(context).cardTheme.color ?? colors.surface,
      shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('pdf-search-field'),
                controller: controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Search in this file',
                  border: InputBorder.none,
                  isDense: true,
                ),
                onChanged: onChanged,
                onSubmitted: (_) => s?.goToNextMatch(),
              ),
            ),
            Text(
              status,
              key: const ValueKey('pdf-search-status'),
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
            IconButton(
              tooltip: 'Previous',
              icon: const Icon(Icons.keyboard_arrow_up),
              onPressed: count == 0 ? null : s!.goToPrevMatch,
            ),
            IconButton(
              tooltip: 'Next',
              icon: const Icon(Icons.keyboard_arrow_down),
              onPressed: count == 0 ? null : s!.goToNextMatch,
            ),
            IconButton(
              key: const ValueKey('pdf-search-close'),
              tooltip: 'Close search',
              icon: const Icon(Icons.close),
              onPressed: onClose,
            ),
          ],
        ),
      ),
    );
  }
}

class _GoToPageDialog extends StatefulWidget {
  const _GoToPageDialog({required this.unit, required this.pages});

  final String unit;
  final int pages;

  @override
  State<_GoToPageDialog> createState() => _GoToPageDialogState();
}

class _GoToPageDialogState extends State<_GoToPageDialog> {
  final _field = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _go() {
    final n = int.tryParse(_field.text.trim());
    final max = widget.pages;
    if (n == null || n < 1 || (max > 0 && n > max)) {
      setState(
        () => _error = max > 0 ? 'Choose from 1 to $max' : 'Write a number',
      );
      return;
    }
    Navigator.pop(context, n);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Go to a ${widget.unit.toLowerCase()}'),
    content: TextField(
      key: const ValueKey('pdf-go-to-field'),
      controller: _field,
      autofocus: true,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        hintText: widget.pages > 0 ? '1 to ${widget.pages}' : null,
        errorText: _error,
        border: const OutlineInputBorder(borderRadius: BorderRadius.zero),
      ),
      onSubmitted: (_) => _go(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('pdf-go-to-go'),
        onPressed: _go,
        child: const Text('Go'),
      ),
    ],
  );
}

/// The file's own contents (when it has them), her bookmarks, and the
/// pages she marked.
class _ContentsSheet extends StatefulWidget {
  const _ContentsSheet({
    required this.outline,
    required this.document,
    required this.pages,
    required this.current,
    required this.doc,
    required this.box,
    required this.unit,
    required this.onDest,
    required this.onPage,
  });

  final List<PdfOutlineNode> outline;

  /// The open file, for the page pictures (null in tests).
  final PdfDocument? document;
  final int pages;
  final int current;
  final String doc;
  final Box box;
  final String unit;
  final ValueChanged<PdfDest?> onDest;
  final ValueChanged<int> onPage;

  @override
  State<_ContentsSheet> createState() => _ContentsSheetState();
}

class _ContentsSheetState extends State<_ContentsSheet> {
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bookmarks = PdfStore.bookmarks(widget.box, widget.doc);
    final markedPages = PdfStore.markedPages(widget.box, widget.doc);
    final notes = PdfStore.notes(widget.box, widget.doc);
    final flat = <(int, PdfOutlineNode)>[];
    void walk(List<PdfOutlineNode> nodes, int depth) {
      for (final n in nodes) {
        flat.add((depth, n));
        walk(n.children, depth + 1);
      }
    }

    walk(widget.outline, 0);
    Widget empty(String text) => Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: colors.onSurfaceVariant, height: 1.4),
      ),
    );

    return DefaultTabController(
      length: 5,
      initialIndex: widget.outline.isEmpty && bookmarks.isNotEmpty ? 1 : 0,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                const Tab(text: 'Contents'),
                Tab(text: 'Bookmarks (${bookmarks.length})'),
                Tab(text: 'Notes (${notes.length})'),
                Tab(text: 'Marked (${markedPages.length})'),
                const Tab(text: 'Pages'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  flat.isEmpty
                      ? empty('This file has no contents list of its own.')
                      : ListView(
                          children: [
                            for (final (depth, n) in flat)
                              ListTile(
                                contentPadding: EdgeInsets.only(
                                  left: 16 + 16.0 * depth,
                                  right: 16,
                                ),
                                title: Text(
                                  n.title,
                                  style: TextStyle(
                                    fontWeight: depth == 0
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                                trailing: n.dest == null
                                    ? null
                                    : Text('${n.dest!.pageNumber}'),
                                onTap: () => widget.onDest(n.dest),
                              ),
                          ],
                        ),
                  bookmarks.isEmpty
                      ? empty(
                          'No bookmarks yet. Tap the bookmark at the top to '
                          'keep a ${widget.unit.toLowerCase()}.',
                        )
                      : ListView(
                          children: [
                            for (final b in bookmarks)
                              ListTile(
                                key: ValueKey('pdf-bookmark-${b.page}'),
                                leading: Icon(
                                  Icons.bookmark,
                                  color: colors.primary,
                                ),
                                title: Text(b.label),
                                subtitle: b.title.isEmpty
                                    ? null
                                    : Text('${widget.unit} ${b.page}'),
                                onTap: () => widget.onPage(b.page),
                                trailing: PopupMenuButton<String>(
                                  onSelected: (a) async {
                                    if (a == 'remove') {
                                      PdfStore.toggleBookmark(
                                        widget.box,
                                        widget.doc,
                                        b.page,
                                      );
                                    } else {
                                      final name = await _name(context, b);
                                      if (name == null) return;
                                      PdfStore.renameBookmark(
                                        widget.box,
                                        widget.doc,
                                        b.page,
                                        name,
                                      );
                                    }
                                    setState(() {});
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'name',
                                      child: Text('Name it'),
                                    ),
                                    PopupMenuItem(
                                      value: 'remove',
                                      child: Text('Remove'),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                  notes.isEmpty
                      ? empty(
                          'No notes yet. Use More, then Write a note, to keep '
                          'a thought on a ${widget.unit.toLowerCase()}.',
                        )
                      : ListView(
                          children: [
                            for (final MapEntry(key: p, value: text)
                                in notes.entries)
                              ListTile(
                                key: ValueKey('pdf-note-$p'),
                                leading: Icon(
                                  Icons.sticky_note_2_outlined,
                                  color: colors.primary,
                                ),
                                title: Text('${widget.unit} $p'),
                                subtitle: Text(
                                  text,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () => widget.onPage(p),
                              ),
                          ],
                        ),
                  markedPages.isEmpty
                      ? empty('Pages you highlight or write on show here.')
                      : ListView(
                          children: [
                            for (final p in markedPages)
                              ListTile(
                                leading: Icon(
                                  Icons.border_color,
                                  color: colors.primary,
                                ),
                                title: Text('${widget.unit} $p'),
                                subtitle: Text(
                                  '${PdfStore.marks(widget.box, widget.doc, p).length} marks',
                                ),
                                onTap: () => widget.onPage(p),
                              ),
                          ],
                        ),
                  _pagesGrid(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Every page as a small picture; tap one to go there.
  Widget _pagesGrid(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final doc = widget.document;
    if (doc == null || widget.pages == 0) {
      return Center(
        child: Text(
          'Pages show once the file is open.',
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      // Open near the page she is on.
      controller: ScrollController(
        initialScrollOffset: ((widget.current - 1) ~/ 3) * 190.0,
      ),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        mainAxisExtent: 178,
      ),
      itemCount: widget.pages,
      itemBuilder: (context, i) {
        final here = i + 1 == widget.current;
        return InkWell(
          onTap: () => widget.onPage(i + 1),
          child: Column(
            children: [
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(
                      color: here ? colors.primary : colors.outlineVariant,
                      width: here ? 2 : 1,
                    ),
                  ),
                  child: PdfPageView(
                    document: doc,
                    pageNumber: i + 1,
                    maximumDpi: 40,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${i + 1}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: here ? FontWeight.w700 : FontWeight.w400,
                  color: here ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<String?> _name(BuildContext context, PdfBookmark b) {
    final field = TextEditingController(text: b.title);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Name ${widget.unit.toLowerCase()} ${b.page}'),
        content: TextField(
          controller: field,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. Burn fluid formula',
            border: OutlineInputBorder(borderRadius: BorderRadius.zero),
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, field.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

/// The letters on [page] and their boxes as page shares, for the text
/// highlighter.
Future<PageText> pageTextOf(PdfPage page) async {
  final t = await page.loadStructuredText();
  return PageText(t.fullText, [
    for (final c in t.charRects)
      () {
        final r = c.toRect(page: page);
        return Rect.fromLTRB(
          r.left / page.width,
          r.top / page.height,
          r.right / page.width,
          r.bottom / page.height,
        );
      }(),
  ]);
}

/// Text selected in a PDF as one paragraph: the PDF breaks lines only where
/// its lines ended, and splits words there with a hyphen.
String pdfPromptText(String text) => text
    .replaceAll(RegExp(r'(?<=[a-z])-\s*\n\s*(?=[a-z])'), '')
    // "Beta-" then "Blockers": a real hyphen, kept, no space.
    .replaceAll(RegExp(r'-\s*\n\s*'), '-')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Her note on the page she is on, over the top of the page. Tap to edit.
class _NoteBar extends StatelessWidget {
  const _NoteBar({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('pdf-note-bar'),
      color: Theme.of(context).cardTheme.color ?? colors.surface,
      elevation: 3,
      shape: Border(left: BorderSide(color: colors.primary, width: 3)),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              Icon(
                Icons.sticky_note_2_outlined,
                size: 18,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, height: 1.35),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Writes or changes a page note; clearing the text and saving removes it.
class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.title, required this.text});

  final String title;
  final String text;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _field = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      key: const ValueKey('pdf-note-field'),
      controller: _field,
      autofocus: true,
      minLines: 3,
      maxLines: 8,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        hintText: 'e.g. Asked in the 2023 exam',
        border: OutlineInputBorder(borderRadius: BorderRadius.zero),
      ),
    ),
    actions: [
      if (widget.text.isNotEmpty)
        TextButton(
          key: const ValueKey('pdf-note-delete'),
          onPressed: () => Navigator.pop(context, ''),
          child: const Text('Delete'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('pdf-note-save'),
        onPressed: () => Navigator.pop(context, _field.text),
        child: const Text('Save'),
      ),
    ],
  );
}
