import 'dart:math' as math;
import 'dart:ui';

import 'package:hive/hive.dart';

import '../reader/marks.dart';

/// A page she bookmarked in a PDF, with an optional name.
class PdfBookmark {
  final int page;
  final String title;

  const PdfBookmark(this.page, [this.title = '']);

  /// "Page 12", or her name for it.
  String get label => title.isEmpty ? 'Page $page' : title;

  Map toMap() => {'page': page, 'title': title};

  static PdfBookmark? fromMap(Object? m) => m is Map && m['page'] is int
      ? PdfBookmark(m['page'] as int, m['title'] as String? ?? '')
      : null;
}

/// What she keeps per PDF: bookmarks, and marks per page. [doc] names the
/// PDF: `my:<id>` for her own files, `src:<file name>` for the course
/// source files. Kept in the `ui` box.
///
/// Marks on a PDF page keep every point as a share of the page (0 to 1
/// across and down), so they stay on their words at any zoom.
abstract final class PdfStore {
  static String _bookmarksKey(String doc) => 'pdf_bookmarks:$doc';
  static String _marksKey(String doc, int page) => 'pdf_marks:$doc:$page';
  static String _marksPrefix(String doc) => 'pdf_marks:$doc:';
  static String _notesKey(String doc) => 'pdf_notes:$doc';

  /// Her typed notes, by page.
  static Map<int, String> notes(Box box, String doc) {
    final m = box.get(_notesKey(doc)) as Map?;
    final notes = <int, String>{
      for (final e in (m ?? const {}).entries)
        ?int.tryParse('${e.key}'): '${e.value}',
    };
    return Map.fromEntries(
      notes.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
  }

  static String? note(Box box, String doc, int page) => notes(box, doc)[page];

  /// Keeps [text] as the note on [page]; empty text removes it.
  static void setNote(Box box, String doc, int page, String text) {
    final all = notes(box, doc);
    final clean = text.trim();
    if (clean.isEmpty) {
      all.remove(page);
    } else {
      all[page] = clean;
    }
    all.isEmpty
        ? box.delete(_notesKey(doc))
        : box.put(_notesKey(doc), {
            for (final e in all.entries) '${e.key}': e.value,
          });
  }

  static List<PdfBookmark> bookmarks(Box box, String doc) => [
    for (final m in (box.get(_bookmarksKey(doc)) as List?) ?? const [])
      ?PdfBookmark.fromMap(m),
  ]..sort((a, b) => a.page.compareTo(b.page));

  static bool isBookmarked(Box box, String doc, int page) =>
      bookmarks(box, doc).any((b) => b.page == page);

  /// Adds [page], or removes it when it is already there.
  static void toggleBookmark(Box box, String doc, int page) {
    final list = bookmarks(box, doc);
    final had = list.any((b) => b.page == page);
    _writeBookmarks(box, doc, [
      for (final b in list)
        if (b.page != page) b,
      if (!had) PdfBookmark(page),
    ]);
  }

  static void renameBookmark(Box box, String doc, int page, String title) =>
      _writeBookmarks(box, doc, [
        for (final b in bookmarks(box, doc))
          b.page == page ? PdfBookmark(page, title.trim()) : b,
      ]);

  static void _writeBookmarks(Box box, String doc, List<PdfBookmark> list) =>
      list.isEmpty
      ? box.delete(_bookmarksKey(doc))
      : box.put(_bookmarksKey(doc), [
          for (final b in list..sort((a, b) => a.page.compareTo(b.page)))
            b.toMap(),
        ]);

  static List<Stroke> marks(Box box, String doc, int page) => [
    for (final m in (box.get(_marksKey(doc, page)) as List?) ?? const [])
      ?Stroke.fromMap(m),
  ];

  static void setMarks(Box box, String doc, int page, List<Stroke> marks) =>
      marks.isEmpty
      ? box.delete(_marksKey(doc, page))
      : box.put(_marksKey(doc, page), [for (final s in marks) s.toMap()]);

  /// Pages of [doc] that have marks, in order.
  static List<int> markedPages(Box box, String doc) {
    final prefix = _marksPrefix(doc);
    return [
      for (final k in box.keys)
        if (k is String && k.startsWith(prefix))
          ?int.tryParse(k.substring(prefix.length)),
    ]..sort();
  }

  /// Forgets everything about [doc] (when the PDF is deleted).
  static Future<void> forget(Box box, String doc) => box.deleteAll([
    _bookmarksKey(doc),
    _notesKey(doc),
    for (final p in markedPages(box, doc)) _marksKey(doc, p),
  ]);
}

/// A point on a page (shares 0 to 1) in [page] pixels.
Offset onPage(Offset share, Rect page) => Offset(
  page.left + share.dx * page.width,
  page.top + share.dy * page.height,
);

/// Whether [at] (page shares) is within [radius] (pixels) of [s], on a page
/// drawn as [page].
bool touchesOnPage(Stroke s, Offset at, Rect page, double radius) {
  final p = onPage(at, page);
  final px = [for (final q in s.points) onPage(q, page)];
  if (s.tool == MarkTool.textHighlighter) {
    for (var i = 0; i + 1 < px.length; i += 2) {
      if (Rect.fromPoints(px[i], px[i + 1]).inflate(radius).contains(p)) {
        return true;
      }
    }
    return false;
  }
  // Along each segment, not only at the points: a fast stroke has gaps.
  for (var i = 0; i < px.length; i++) {
    final a = px[i], b = px[math.min(i + 1, px.length - 1)];
    if (_distanceToSegment(p, a, b) <= radius) return true;
  }
  return false;
}

double _distanceToSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (len2 == 0) return (p - a).distance;
  final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

/// Paints [marks] on a page drawn as [page]. [scale] is how many screen
/// pixels one page pixel is, so lines keep their width when zoomed.
void paintPageMarks(Canvas canvas, Rect page, List<Stroke> marks) {
  // Line widths follow the page, so they zoom with it: a page 600 wide
  // gets a 2.4 pen and a 12 high free-hand highlighter.
  final unit = page.width / 600;
  for (final s in marks) {
    final px = [for (final q in s.points) onPage(q, page)];
    if (px.isEmpty) continue;
    if (s.tool == MarkTool.textHighlighter) {
      final fill = Paint()..color = s.color.withValues(alpha: 0.35);
      for (var i = 0; i + 1 < px.length; i += 2) {
        canvas.drawRect(Rect.fromPoints(px[i], px[i + 1]), fill);
      }
      continue;
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = s.tool == MarkTool.highlighter
          ? s.color.withValues(alpha: 0.35)
          : s.color
      ..strokeWidth = (s.tool == MarkTool.highlighter ? 12 : 2.4) * unit;
    final path = Path()..moveTo(px.first.dx, px.first.dy);
    if (px.length == 1 || (px.length == 2 && px.first == px.last)) {
      path.lineTo(px.first.dx + 0.1, px.first.dy);
    }
    for (var i = 1; i < px.length - 1; i++) {
      final mid = (px[i] + px[i + 1]) / 2;
      path.quadraticBezierTo(px[i].dx, px[i].dy, mid.dx, mid.dy);
    }
    if (px.length > 1) path.lineTo(px.last.dx, px.last.dy);
    canvas.drawPath(path, paint);
  }
}

/// Text on one PDF page, for the text highlighter: the characters and
/// their boxes as page shares (0 to 1, top left origin).
class PageText {
  final String text;
  final List<Rect> boxes;

  const PageText(this.text, this.boxes);

  bool get isEmpty => text.trim().isEmpty;

  /// The character nearest [at] (page shares), or null with no text.
  /// [aspect] is the page's height / width, so distances are fair.
  int? charAt(Offset at, double aspect) {
    int? best;
    var bestD = double.infinity;
    for (var i = 0; i < boxes.length && i < text.length; i++) {
      final r = boxes[i];
      if (r.isEmpty || text[i].trim().isEmpty) continue;
      if (r.contains(at)) return i;
      final dx = at.dx < r.left
          ? r.left - at.dx
          : at.dx > r.right
          ? at.dx - r.right
          : 0.0;
      final dy =
          (at.dy < r.top
              ? r.top - at.dy
              : at.dy > r.bottom
              ? at.dy - r.bottom
              : 0.0) *
          aspect;
      // Being off the line counts more than being beside the word.
      final d = dx + 3 * dy;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  /// The boxes of the text from [from] to [to] (character indices, both
  /// included, either order), joined into one box per line.
  List<Rect> rangeBoxes(int from, int to) {
    final a = math.min(from, to), b = math.max(from, to);
    final lines = <Rect>[];
    for (var i = a; i <= b && i < boxes.length; i++) {
      final r = boxes[i];
      if (r.isEmpty || text[i].trim().isEmpty) continue;
      if (lines.isNotEmpty && _sameLine(lines.last, r)) {
        lines.last = lines.last.expandToInclude(r);
      } else {
        lines.add(r);
      }
    }
    return lines;
  }

  /// The word around character [i]: (first, last) indices.
  (int, int) wordAt(int i) {
    bool letter(int j) =>
        j >= 0 && j < text.length && text[j].trim().isNotEmpty;
    var s = i, e = i;
    while (letter(s - 1) && !_stop(text[s - 1])) {
      s--;
    }
    while (letter(e + 1) && !_stop(text[e + 1])) {
      e++;
    }
    return (s, e);
  }

  static bool _stop(String c) => ',.;:!?()[]{}"'.contains(c);

  static bool _sameLine(Rect a, Rect b) {
    final overlap = math.min(a.bottom, b.bottom) - math.max(a.top, b.top);
    return overlap > 0.5 * math.min(a.height, b.height) &&
        b.left >= a.left - a.height; // not a jump back to the line start
  }

  /// The highlight from [from] to [to] (page shares), like selecting text.
  /// The two points together (a tap) give the word under it. Empty when
  /// the page has no text there.
  List<Rect> highlight(Offset from, Offset to, double aspect) {
    final a = charAt(from, aspect);
    if (a == null) return const [];
    if ((to - from).distance < 0.01) {
      if (!boxes[a].inflate(0.01).contains(from)) return const [];
      final (s, e) = wordAt(a);
      return rangeBoxes(s, e);
    }
    final b = charAt(to, aspect);
    if (b == null) return const [];
    return rangeBoxes(a, b);
  }
}
