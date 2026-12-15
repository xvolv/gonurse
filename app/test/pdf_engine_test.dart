import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/features/pdf/pdf_reader.dart';
import 'package:gonurse/features/pdf/pdf_store.dart';
import 'package:pdfrx/pdfrx.dart';

/// Runs the real PDF engine (PDFium, downloaded on first run) on a course
/// file: the text the highlighter uses, and a first-page picture. Skipped
/// when the engine can't be loaded (no internet on the first run).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final file = File('../files/Asthma.pdf');
  late PdfDocument doc;
  var ready = false;

  setUpAll(() async {
    try {
      await pdfrxInitialize();
      doc = await PdfDocument.openFile(file.path);
      ready = true;
    } catch (e) {
      markTestSkipped('no PDF engine: $e');
    }
  });
  tearDownAll(() async {
    if (ready) await doc.dispose();
  });

  test(
    'page text: letters with boxes on the page; a word can be lit',
    () async {
      if (!ready) return;
      // The first page with some paragraphs on it.
      late PdfPage page;
      late PageText text;
      for (final p in doc.pages) {
        page = p;
        text = await pageTextOf(p);
        if (text.text.length > 300) break;
      }
      expect(text.text.length, greaterThan(300));
      expect(text.boxes.length, text.text.length);
      for (final r in text.boxes.where((r) => !r.isEmpty)) {
        expect(r.left, inInclusiveRange(-0.01, 1.01));
        expect(r.top, inInclusiveRange(-0.01, 1.01));
      }
      // Tap the middle of the first real letter: one word, one line.
      final i = text.text.indexOf(RegExp(r'[A-Za-z]{4,}'));
      final at = text.boxes[i].center;
      final lit = text.highlight(at, at, page.height / page.width);
      expect(lit, hasLength(1));
      final (s, e) = text.wordAt(i);
      expect(text.text.substring(s, e + 1), matches(RegExp(r'^[A-Za-z]{4,}')));
      // Drag across a few lines: one box per line, top to bottom.
      final j = text.text.indexOf('\n', i + 40);
      final k = text.text.indexOf('\n', j + 1 + 40);
      if (j > 0 && k > 0) {
        final boxes = text.highlight(
          at,
          text.boxes[k - 2].center,
          page.height / page.width,
        );
        expect(boxes.length, greaterThanOrEqualTo(2));
        for (var n = 1; n < boxes.length; n++) {
          expect(boxes[n].top, greaterThanOrEqualTo(boxes[n - 1].top - 0.005));
        }
      }
    },
  );

  test('first-page picture', () async {
    if (!ready) return;
    final page = doc.pages.first;
    const w = 180;
    final h = (w * page.height / page.width).round();
    final img = await page.render(
      width: w,
      height: h,
      fullWidth: w.toDouble(),
      fullHeight: h.toDouble(),
      backgroundColor: 0xFFFFFFFF,
    );
    expect(img, isNotNull);
    expect(img!.width, w);
    expect(img.height, h);
    // Not a blank page: some pixels are dark (the text).
    var dark = 0;
    for (var p = 0; p + 3 < img.pixels.length; p += 4) {
      if (img.pixels[p] < 100) dark++;
    }
    expect(dark, greaterThan(50));
    img.dispose();
    expect(const Color(0xFFFFFFFF), isA<ui.Color>());
  });
}
