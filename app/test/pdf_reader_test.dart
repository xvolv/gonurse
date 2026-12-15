import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/pdf/pdf_reader.dart';
import 'package:gonurse/features/pdf/pdf_store.dart';
import 'package:gonurse/features/pdf/pdf_view.dart';
import 'package:gonurse/features/reader/marks.dart';
import 'package:hive/hive.dart';

void main() {
  late Box box;
  setUp(() async => box = await Hive.openBox('ui', bytes: Uint8List(0)));
  tearDown(() => box.close());

  group('store', () {
    test('bookmarks: toggle, in page order, named, forgotten', () {
      PdfStore.toggleBookmark(box, 'my:a', 30);
      PdfStore.toggleBookmark(box, 'my:a', 4);
      expect(PdfStore.bookmarks(box, 'my:a').map((b) => b.page), [4, 30]);
      expect(PdfStore.isBookmarked(box, 'my:a', 30), isTrue);
      expect(PdfStore.bookmarks(box, 'my:b'), isEmpty, reason: 'per file');

      PdfStore.renameBookmark(box, 'my:a', 30, '  Burn formula ');
      expect(PdfStore.bookmarks(box, 'my:a').last.label, 'Burn formula');
      expect(PdfStore.bookmarks(box, 'my:a').first.label, 'Page 4');

      PdfStore.toggleBookmark(box, 'my:a', 4);
      expect(PdfStore.bookmarks(box, 'my:a').map((b) => b.page), [30]);
    });

    test('marks per page; marked pages; forget removes all', () async {
      final s = Stroke(MarkTool.pen, markColors.first, const [
        Offset(0.1, 0.1),
        Offset(0.5, 0.5),
      ]);
      PdfStore.setMarks(box, 'my:a', 12, [s]);
      PdfStore.setMarks(box, 'my:a', 3, [s, s]);
      PdfStore.setMarks(box, 'my:b', 1, [s]);
      expect(PdfStore.markedPages(box, 'my:a'), [3, 12]);
      expect(PdfStore.marks(box, 'my:a', 3), hasLength(2));
      expect(PdfStore.marks(box, 'my:a', 3).first.points, s.points);

      PdfStore.toggleBookmark(box, 'my:a', 5);
      PdfStore.setNote(box, 'my:a', 5, 'x');
      await PdfStore.forget(box, 'my:a');
      expect(PdfStore.notes(box, 'my:a'), isEmpty);
      expect(PdfStore.markedPages(box, 'my:a'), isEmpty);
      expect(PdfStore.bookmarks(box, 'my:a'), isEmpty);
      expect(PdfStore.markedPages(box, 'my:b'), [1], reason: 'others kept');
    });

    test('the eraser reaches along a line, not only its points', () {
      final line = Stroke(MarkTool.pen, markColors.first, const [
        Offset(0.1, 0.5),
        Offset(0.9, 0.5),
      ]);
      const page = Rect.fromLTWH(0, 0, 1, 1.4);
      expect(touchesOnPage(line, const Offset(0.5, 0.5), page, 0.01), isTrue);
      expect(touchesOnPage(line, const Offset(0.5, 0.6), page, 0.01), isFalse);
    });
  });

  group('text highlighter on a PDF page', () {
    // Two lines: "Burns are" and "graded by depth.", 0.05 wide letters.
    PageText page() {
      const a = 'Burns are';
      const b = 'graded by depth.';
      final boxes = <Rect>[
        for (var i = 0; i < a.length; i++)
          Rect.fromLTWH(0.1 + i * 0.05, 0.10, 0.05, 0.03),
        Rect.zero, // the line break
        for (var i = 0; i < b.length; i++)
          Rect.fromLTWH(0.1 + i * 0.05, 0.15, 0.05, 0.03),
      ];
      return PageText('$a\n$b', boxes);
    }

    test('a tap colours the word under it', () {
      final r = page().highlight(
        const Offset(0.13, 0.11),
        const Offset(0.13, 0.11),
        1.4,
      );
      expect(r, hasLength(1));
      expect(r.single.left, closeTo(0.1, 1e-9));
      expect(r.single.right, closeTo(0.35, 1e-9), reason: '"Burns"');
    });

    test('a drag colours the letters between, one box per line', () {
      final r = page().highlight(
        const Offset(0.36, 0.115), // "are"
        const Offset(0.16, 0.165), // "graded"
        1.4,
      );
      expect(r, hasLength(2));
      expect(r.first.top, closeTo(0.10, 1e-9));
      expect(r.last.top, closeTo(0.15, 1e-9));
      expect(r.last.right, closeTo(0.2, 1e-9));
    });

    test('a tap away from any word colours nothing', () {
      expect(
        page().highlight(const Offset(0.8, 0.8), const Offset(0.8, 0.8), 1.4),
        isEmpty,
      );
    });

    test('no text (a scanned page): nothing', () {
      const empty = PageText('', []);
      expect(empty.isEmpty, isTrue);
      expect(
        empty.highlight(const Offset(0.1, 0.1), const Offset(0.5, 0.5), 1.4),
        isEmpty,
      );
    });
  });

  test('Ask AI: selected PDF text becomes one paragraph', () {
    expect(
      pdfPromptText('Burns are classi-\nfied by depth  and\n  extent.\n'),
      'Burns are classified by depth and extent.',
    );
    expect(
      pdfPromptText('Beta-\nBlockers'),
      'Beta-Blockers',
      reason: 'a capital after the hyphen: a real hyphen, kept',
    );
  });

  test('night ink: painting the turned colour shows the real one', () {
    const red = Color(0xFFD12824);
    final painted = ink(red, true);
    // The night filter: 230 - 0.8 * value, per channel.
    int shown(double v) => (230 - 0.8 * v * 255).round().clamp(0, 255);
    expect(shown(painted.r), closeTo(0xD1, 2));
    expect(shown(painted.g), closeTo(0x28, 2));
    expect(shown(painted.b), closeTo(0x24, 2));
    expect(ink(red, false), red);
  });

  group('reader', () {
    late List<PdfViewConfig> shown;
    late ValueChanged<int> turnPage;

    Future<void> open(WidgetTester tester, {int pages = 40}) async {
      shown = [];
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            uiBoxProvider.overrideWithValue(box),
            pdfViewBuilderProvider.overrideWithValue((c) {
              shown.add(c);
              turnPage = c.onPageChanged;
              return const Center(child: Text('PDF'));
            }),
          ],
          child: const MaterialApp(
            home: PdfReaderScreen(
              doc: 'my:t',
              title: 'Burns lecture',
              file: 'burns.pdf',
              initialPage: 7,
              pages: 40,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    testWidgets('opens on its page; the title follows the page', (
      tester,
    ) async {
      await open(tester);
      expect(shown.last.initialPage, 7);
      expect(shown.last.file, 'burns.pdf');
      expect(find.text('Page 7 of 40'), findsOneWidget);
      turnPage(9);
      await tester.pumpAndSettle();
      expect(find.text('Page 9 of 40'), findsOneWidget);
    });

    testWidgets('bookmark the page; it shows in Contents and bookmarks, '
        'and can be named', (tester) async {
      await open(tester);
      await tap(tester, find.byKey(const ValueKey('pdf-bookmark')));
      expect(PdfStore.isBookmarked(box, 'my:t', 7), isTrue);
      expect(find.text('Page 7 bookmarked'), findsOneWidget);

      await tap(tester, find.byKey(const ValueKey('pdf-more')));
      await tap(tester, find.text('Contents and bookmarks'));
      expect(find.text('Bookmarks (1)'), findsOneWidget);
      expect(
        find.text('Page 7'),
        findsOneWidget,
        reason: 'no contents list in a fake file: opens on Bookmarks',
      );

      await tap(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('pdf-bookmark-7')),
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await tap(tester, find.text('Name it'));
      await tester.enterText(find.byType(TextField).last, 'Rule of nines');
      await tap(tester, find.text('Save'));
      expect(find.text('Rule of nines'), findsOneWidget);
      expect(PdfStore.bookmarks(box, 'my:t').single.label, 'Rule of nines');
    });

    testWidgets('a note on a page: shown on that page, listed, edited, '
        'deleted', (tester) async {
      await open(tester);
      expect(find.byKey(const ValueKey('pdf-note-bar')), findsNothing);
      await tap(tester, find.byKey(const ValueKey('pdf-more')));
      await tap(tester, find.text('Write a note on this page'));
      await tester.enterText(
        find.byKey(const ValueKey('pdf-note-field')),
        'Asked in 2023',
      );
      await tap(tester, find.byKey(const ValueKey('pdf-note-save')));
      expect(PdfStore.note(box, 'my:t', 7), 'Asked in 2023');
      expect(find.text('Asked in 2023'), findsOneWidget, reason: 'on page');

      turnPage(8);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pdf-note-bar')), findsNothing);
      turnPage(7);
      await tester.pumpAndSettle();

      await tap(tester, find.byKey(const ValueKey('pdf-more')));
      await tap(tester, find.text('Contents and bookmarks'));
      await tap(tester, find.text('Notes (1)'));
      expect(find.byKey(const ValueKey('pdf-note-7')), findsOneWidget);
      await tester.tapAt(const Offset(10, 10)); // close the sheet
      await tester.pumpAndSettle();

      await tap(tester, find.byKey(const ValueKey('pdf-note-bar')));
      await tap(tester, find.byKey(const ValueKey('pdf-note-delete')));
      expect(PdfStore.note(box, 'my:t', 7), isNull);
      expect(find.byKey(const ValueKey('pdf-note-bar')), findsNothing);
    });

    testWidgets('go to a page: only pages the file has', (tester) async {
      await open(tester);
      await tap(tester, find.byKey(const ValueKey('pdf-go-to')));
      await tester.enterText(
        find.byKey(const ValueKey('pdf-go-to-field')),
        '99',
      );
      await tap(tester, find.byKey(const ValueKey('pdf-go-to-go')));
      expect(find.text('Choose from 1 to 40'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('pdf-go-to-field')),
        '25',
      );
      await tap(tester, find.byKey(const ValueKey('pdf-go-to-go')));
      expect(find.text('Page 25 of 40'), findsOneWidget);
    });

    testWidgets('night pages: kept for next time', (tester) async {
      await open(tester);
      expect(shown.last.night, isFalse);
      await tap(tester, find.byKey(const ValueKey('pdf-more')));
      await tap(tester, find.text('Night pages'));
      expect(shown.last.night, isTrue);
      expect(box.get('pdf_night'), isTrue);
      await tap(tester, find.byKey(const ValueKey('pdf-more')));
      expect(find.text('Day pages'), findsOneWidget);
    });

    testWidgets('search opens under the bar and closes; the pen hides '
        'while searching', (tester) async {
      await open(tester);
      expect(find.byKey(const ValueKey('mark-pen')), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('pdf-search')));
      expect(find.byKey(const ValueKey('pdf-search-field')), findsOneWidget);
      expect(find.byKey(const ValueKey('mark-pen')), findsNothing);
      await tap(tester, find.byKey(const ValueKey('pdf-search-close')));
      expect(find.byKey(const ValueKey('pdf-search-field')), findsNothing);
    });

    testWidgets('the pen opens on Scroll (nothing to draw on); a marking '
        'tool covers the page', (tester) async {
      await open(tester);
      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      expect(find.byKey(const ValueKey('pdf-mark-layer')), findsNothing);
      await tap(tester, find.byKey(const ValueKey('mark-pen'))); // the tool
      expect(find.byKey(const ValueKey('pdf-mark-layer')), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('mark-done')));
      expect(find.byKey(const ValueKey('pdf-mark-layer')), findsNothing);
    });
  });
}
