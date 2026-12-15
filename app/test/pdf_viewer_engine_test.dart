import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/pdf/pdf_reader.dart';
import 'package:gonurse/features/pdf/pdf_store.dart';
import 'package:gonurse/features/reader/marks.dart';
import 'package:hive/hive.dart';
import 'package:pdfrx/pdfrx.dart';

/// The real viewer (PDFium on Windows): the pen lands where the finger
/// goes. Skipped when the engine can't load.
void main() {
  late Box box;
  var engine = false;

  setUpAll(() async {
    try {
      await pdfrxInitialize();
      engine = true;
    } catch (e) {
      markTestSkipped('no PDF engine: $e');
    }
  });
  setUp(() async => box = await Hive.openBox('ui', bytes: Uint8List(0)));
  tearDown(() => box.close());

  testWidgets('a pen line drawn across the middle of the page is stored '
      'across the middle of page 1', (tester) async {
    if (!engine) return;
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final file = File('../files/Asthma.pdf').absolute.path;
    await tester.runAsync(() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [uiBoxProvider.overrideWithValue(box)],
          child: MaterialApp(
            home: PdfReaderScreen(
              doc: 'my:engine',
              title: 'Asthma',
              file: file,
              initialPage: 1,
            ),
          ),
        ),
      );
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
        if (find.textContaining(' of ').evaluate().isNotEmpty) break;
      }
    });
    expect(find.textContaining('Page 1 of'), findsOneWidget, reason: 'open');

    // Open the pen, choose Pen, draw left to right through the view's
    // middle (page 1 fills the width at the top).
    await tester.tap(find.byKey(const ValueKey('mark-pen')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('mark-pen')));
    await tester.pump();
    final layer = tester.getRect(find.byKey(const ValueKey('pdf-mark-layer')));
    final y = layer.top + 120;
    final g = await tester.startGesture(Offset(layer.left + 100, y));
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(Offset(layer.left + 100 + i * 30, y));
      await tester.pump();
    }
    await g.up();
    await tester.pump();

    final marks = PdfStore.marks(box, 'my:engine', 1);
    expect(marks, hasLength(1));
    final s = marks.single;
    expect(s.tool, MarkTool.pen);
    // Left to right, level, within the page.
    expect(s.points.first.dx, lessThan(s.points.last.dx));
    expect((s.points.first.dy - s.points.last.dy).abs(), lessThan(0.01));
    for (final p in s.points) {
      expect(p.dx, inInclusiveRange(0, 1));
      expect(p.dy, inInclusiveRange(0, 1));
    }
    // 300 pixels of a page about 590 wide: about half the page width.
    final width = s.points.last.dx - s.points.first.dx;
    expect(width, closeTo(300 / (layer.width - 12), 0.08));

    Future<void> drag(Offset from, Offset to) async {
      final g = await tester.startGesture(from);
      for (var i = 1; i <= 8; i++) {
        await g.moveTo(Offset.lerp(from, to, i / 8)!);
        await tester.pump();
      }
      await g.up();
      await tester.pump();
    }

    // The eraser rubbed across the line removes it.
    await tester.tap(find.byKey(const ValueKey('mark-eraser')));
    await tester.pump();
    await drag(
      Offset(layer.left + 250, y - 30),
      Offset(layer.left + 250, y + 30),
    );
    expect(PdfStore.marks(box, 'my:engine', 1), isEmpty);

    // The text highlighter over a real line of text: boxes on letters.
    late PageText text;
    late double aspect;
    await tester.runAsync(() async {
      final doc = await PdfDocument.openFile(file);
      text = await pageTextOf(doc.pages.first);
      aspect = doc.pages.first.height / doc.pages.first.width;
      await doc.dispose();
    });
    final i = text.text.indexOf(RegExp(r'[A-Za-z]{5,}'));
    final c = text.boxes[i].center;
    // Page 1 drawn at full width (less the 6 px margins), from the top.
    final pageW = layer.width - 12;
    Offset onScreen(Offset share) => Offset(
      layer.left + 6 + share.dx * pageW,
      layer.top + 6 + share.dy * pageW * aspect,
    );
    await tester.tap(find.byKey(const ValueKey('mark-textHighlighter')));
    await tester.pump();
    // Load the page text (it loads on the first touch), then drag.
    await tester.runAsync(() async {
      final g = await tester.startGesture(onScreen(c));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await g.up();
    });
    await tester.pump();
    // That touch was a tap: it lit the word under it.
    final word = PdfStore.marks(box, 'my:engine', 1);
    expect(word, hasLength(1), reason: 'a tap lights a word');
    final w = Rect.fromPoints(word.single.points[0], word.single.points[1]);
    expect(w.inflate(0.01).contains(c), isTrue);

    // A drag along the line lights the letters it passes.
    await drag(onScreen(c), onScreen(c + const Offset(0.15, 0)));
    final lit = PdfStore.marks(box, 'my:engine', 1);
    expect(lit, hasLength(2));
    expect(lit.last.tool, MarkTool.textHighlighter);
    final r = Rect.fromPoints(lit.last.points[0], lit.last.points[1]);
    expect(r.inflate(0.02).contains(c), isTrue, reason: 'on that line');
    expect(r.height, lessThan(0.05), reason: 'one line high');
    expect(r.width, greaterThan(w.width), reason: 'more than the word');
  });

  testWidgets('search finds the word on the real pages: "1 of N"', (
    tester,
  ) async {
    if (!engine) return;
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final file = File('../files/Asthma.pdf').absolute.path;
    Future<void> waitFor(bool Function() done) async {
      for (var i = 0; i < 60 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }
    }

    await tester.runAsync(() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [uiBoxProvider.overrideWithValue(box)],
          child: MaterialApp(
            home: PdfReaderScreen(
              doc: 'my:search',
              title: 'Asthma',
              file: file,
              initialPage: 1,
            ),
          ),
        ),
      );
      await waitFor(() => find.textContaining(' of ').evaluate().isNotEmpty);
    });
    String status() =>
        tester
            .widget<Text>(find.byKey(const ValueKey('pdf-search-status')))
            .data ??
        '';

    await tester.tap(find.byKey(const ValueKey('pdf-search')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('pdf-search-field')),
      'asthma',
    );
    await tester.pump();
    expect(status(), 'Searching', reason: 'not "Not found" while waiting');
    // The search starts a moment after typing.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.runAsync(
      () => waitFor(() => RegExp(r'^1 of \d+$').hasMatch(status())),
    );
    expect(status(), matches(RegExp(r'^1 of \d+$')));
    final n = int.parse(status().split(' of ').last);
    expect(n, greaterThan(3), reason: 'a file about asthma says it often');

    await tester.enterText(
      find.byKey(const ValueKey('pdf-search-field')),
      'zzqxj',
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.runAsync(() => waitFor(() => status() == 'Not found'));
    expect(status(), 'Not found');
  });

  testWidgets('while the pen is on, two fingers move the pages and draw '
      'nothing', (tester) async {
    if (!engine) return;
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final file = File('../files/Asthma.pdf').absolute.path;
    await tester.runAsync(() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [uiBoxProvider.overrideWithValue(box)],
          child: MaterialApp(
            home: PdfReaderScreen(
              doc: 'my:two',
              title: 'Asthma',
              file: file,
              initialPage: 1,
            ),
          ),
        ),
      );
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
        if (find.textContaining(' of ').evaluate().isNotEmpty) break;
      }
    });
    await tester.tap(find.byKey(const ValueKey('mark-pen')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('mark-pen')));
    await tester.pump();
    final layer = tester.getRect(find.byKey(const ValueKey('pdf-mark-layer')));
    final a = await tester.startGesture(layer.center + const Offset(-60, 300));
    final b = await tester.startGesture(layer.center + const Offset(60, 300));
    for (var i = 0; i < 30; i++) {
      await a.moveBy(const Offset(0, -40));
      await b.moveBy(const Offset(0, -40));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    expect(find.text('Page 1 of 33'), findsNothing, reason: 'moved on');
    expect(PdfStore.markedPages(box, 'my:two'), isEmpty, reason: 'no ink');
  });
}
