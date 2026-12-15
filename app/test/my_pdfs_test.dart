import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/courses/course_list_screen.dart';
import 'package:gonurse/features/my_pdfs/incoming.dart';
import 'package:gonurse/features/my_pdfs/my_pdfs.dart';
import 'package:gonurse/main.dart';
import 'package:gonurse/features/pdf/pdf_screen.dart';
import 'package:hive/hive.dart';

import 'settings_screen_test.dart' show FakeRepository, loadCourse;

void main() {
  late Box uiBox;
  late Directory dir;
  late List<PickedPdf> toPick;
  late List<(String, int)> shown;
  late ValueChanged<int> turnPage;
  late ValueChanged<int>? setCount;
  late int cleanups;
  late List<(String, String)> sent;

  setUp(() async {
    uiBox = await Hive.openBox('ui', bytes: Uint8List(0));
    dir = Directory.systemTemp.createTempSync('my_pdfs_test');
    toPick = [];
    shown = [];
    cleanups = 0;
    sent = [];
  });
  tearDown(() async {
    await uiBox.close();
    dir.deleteSync(recursive: true);
  });

  Widget fakePdfView(PdfViewConfig c) {
    shown.add((c.file!, c.initialPage));
    turnPage = c.onPageChanged;
    setCount = c.onPageCount;
    return const Center(child: Text('PDF'));
  }

  Future<void> openApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contentRepositoryProvider.overrideWithValue(
            FakeRepository({'pharmacology': loadCourse('pharmacology')}),
          ),
          uiBoxProvider.overrideWithValue(uiBox),
          pdfPickerProvider.overrideWithValue(() async => toPick),
          pickerCleanupProvider.overrideWithValue(() async => cleanups++),
          myPdfDirProvider.overrideWith((ref) async => dir),
          pdfViewBuilderProvider.overrideWithValue(fakePdfView),
          pdfThumbnailerProvider.overrideWithValue((_, _) async => false),
          pdfSenderProvider.overrideWithValue(
            (path, name) async => sent.add((path, name)),
          ),
        ],
        child: const MaterialApp(home: CourseListScreen(mode: StudyMode.read)),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Taps [finder] in real time, so the file reads and writes it starts
  /// can finish (they don't in the test's fake time).
  Future<void> tapIo(WidgetTester tester, Finder finder) async {
    await tester.runAsync(() async {
      await tester.tap(finder);
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
  }

  PickedPdf pdf(String name, String text) =>
      PickedPdf(name, () => Stream.value(text.codeUnits));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('Library → My PDFs: add, read where she stopped, rename, '
      'delete', (tester) async {
    await openApp(tester);
    await tap(tester, find.text('My files'));
    expect(find.textContaining('even offline'), findsOneWidget);

    // Add: the file is copied into the app.
    toPick = [pdf('Burns lecture.pdf', '%PDF-burns')];
    await tapIo(tester, find.byKey(const ValueKey('add-pdf')));
    expect(find.text('Burns lecture'), findsOneWidget);
    final saved = MyPdf.fromJson((uiBox.get('my_pdfs') as List).single as Map);
    final copy = File('${dir.path}${Platform.pathSeparator}${saved.fileName}');
    expect(copy.readAsStringSync(), '%PDF-burns');

    // Read: opens the copy on page 1; the page is remembered.
    await tapIo(tester, find.byKey(ValueKey('pdf-${saved.id}')));
    expect(shown.last, (copy.path, 1));
    setCount!(30);
    turnPage(12);
    await tester.pumpAndSettle();
    expect(find.text('Page 12 of 30'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      find.text('Page 12 of 30 · 1 KB'),
      findsOneWidget,
      reason: 'in the list, with its size',
    );
    // Continue reading: the one she read last, at her page.
    expect(find.byKey(const ValueKey('pdf-continue')), findsOneWidget);
    await tapIo(tester, find.byKey(const ValueKey('pdf-continue')));
    expect(shown.last, (copy.path, 12), reason: 'reopens where she stopped');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Rename.
    await tap(tester, find.byKey(ValueKey('pdf-menu-${saved.id}')));
    await tap(tester, find.text('Rename'));
    await tester.enterText(find.byType(TextField), 'Burns (Dr. A)');
    await tap(tester, find.text('Save'));
    expect(find.text('Burns (Dr. A)'), findsWidgets);

    // Delete: gone from the list and from the phone.
    await tap(tester, find.byKey(ValueKey('pdf-menu-${saved.id}')));
    await tap(tester, find.text('Delete'));
    await tapIo(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(find.text('Burns (Dr. A)'), findsNothing);
    expect(copy.existsSync(), isFalse);
    expect(uiBox.get('my_pdfs'), isEmpty);
  });

  testWidgets('several at once, newest first; cancel adds nothing', (
    tester,
  ) async {
    await openApp(tester);
    await tap(tester, find.text('My files'));

    await tapIo(tester, find.byKey(const ValueKey('add-pdf')));
    expect(uiBox.get('my_pdfs'), isNull, reason: 'cancelled');

    toPick = [pdf('a.pdf', '1'), pdf('B.PDF', '2')];
    await tapIo(tester, find.byKey(const ValueKey('add-pdf')));
    expect(find.text('2 PDFs added'), findsOneWidget);

    // The same file again (same name and size) is not added twice.
    toPick = [pdf('a.pdf', '1'), pdf('c.pdf', '3')];
    await tapIo(tester, find.byKey(const ValueKey('add-pdf')));
    expect(find.text('PDF added. Already in My files: a'), findsOneWidget);
    expect(uiBox.get('my_pdfs') as List, hasLength(3));
    expect(dir.listSync(), hasLength(3), reason: 'the copy was removed');
    final names = [
      for (final m in uiBox.get('my_pdfs') as List) (m as Map)['name'],
    ];
    expect(names, ['c', 'B', 'a']);
  });

  testWidgets('the picker\'s temporary copy is moved in, not copied again; '
      'sizes are shown', (tester) async {
    final temp = File('${dir.path}${Platform.pathSeparator}picker_cache.pdf')
      ..writeAsStringSync('x' * 3000);
    await openApp(tester);
    await tap(tester, find.text('My files'));

    toPick = [
      PickedPdf(
        'Big book.pdf',
        () => throw StateError('must not be read: it is moved'),
        tempCopy: temp.path,
      ),
    ];
    await tapIo(tester, find.byKey(const ValueKey('add-pdf')));
    final saved = MyPdf.fromJson((uiBox.get('my_pdfs') as List).single as Map);
    final copy = File('${dir.path}${Platform.pathSeparator}${saved.fileName}');
    expect(temp.existsSync(), isFalse, reason: 'moved, so stored once');
    expect(copy.lengthSync(), 3000);
    expect(saved.bytes, 3000);
    expect(find.textContaining('3 KB'), findsWidgets);
    expect(
      find.text(
        'Your PDFs use 3 KB of the phone\'s storage. Delete ones you no '
        'longer need to free space.',
      ),
      findsOneWidget,
    );
    expect(cleanups, 1, reason: 'picker cache cleared');
  });

  testWidgets('a failed copy leaves nothing behind', (tester) async {
    await openApp(tester);
    await tap(tester, find.text('My files'));
    toPick = [
      PickedPdf(
        'broken.pdf',
        () => Stream.fromIterable([
          [1, 2, 3],
        ]).asyncMap<List<int>>((_) => throw const FileSystemException('full')),
      ),
    ];
    await tapIo(tester, find.byKey(const ValueKey('add-pdf')));
    expect(find.textContaining('Could not add the PDF'), findsOneWidget);
    expect(uiBox.get('my_pdfs'), isNull);
    expect(dir.listSync(), isEmpty, reason: 'no half-written file');
  });

  testWidgets('a PDF opened with GoNurse from another app is saved in My '
      'files and opens', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var arriving = <PickedPdf>[pdf('Malaria guideline.pdf', '%PDF-m')];
    await tester.runAsync(() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            contentRepositoryProvider.overrideWithValue(
              FakeRepository({'pharmacology': loadCourse('pharmacology')}),
            ),
            uiBoxProvider.overrideWithValue(uiBox),
            pickerCleanupProvider.overrideWithValue(() async {}),
            myPdfDirProvider.overrideWith((ref) async => dir),
            pdfViewBuilderProvider.overrideWithValue(fakePdfView),
            pdfThumbnailerProvider.overrideWithValue((_, _) async => false),
            incomingPdfsProvider.overrideWithValue(() async {
              final list = arriving;
              arriving = [];
              return list;
            }),
          ],
          child: const GoNurseApp(),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    // Home keeps animating, so pump a while rather than settle.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final saved = MyPdf.fromJson((uiBox.get('my_pdfs') as List).single as Map);
    expect(saved.name, 'Malaria guideline');
    // The reader finds the copy on disk, in real time.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await tester.pump();
    expect(shown.single.$1, endsWith(saved.fileName), reason: 'opened');
    expect(find.text('Saved in Library, My files'), findsOneWidget);
  });

  testWidgets('put a PDF in a course; the course chips show only its PDFs', (
    tester,
  ) async {
    await openApp(tester);
    await tap(tester, find.text('My files'));
    toPick = [pdf('Drug cards.pdf', '1'), pdf('Past paper.pdf', '22')];
    await tapIo(tester, find.byKey(const ValueKey('add-pdf')));
    expect(find.byKey(const ValueKey('pdf-course-all')), findsNothing);

    final cards = MyPdf.fromJson(
      (uiBox.get('my_pdfs') as List).firstWhere(
            (m) => (m as Map)['name'] == 'Drug cards',
          )
          as Map,
    );
    await tap(tester, find.byKey(ValueKey('pdf-menu-${cards.id}')));
    await tap(tester, find.text('Put in a course'));
    await tap(tester, find.byKey(const ValueKey('pdf-put-pharmacology')));

    expect(find.byKey(const ValueKey('pdf-course-all')), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('pdf-course-pharmacology')));
    expect(find.text('Drug cards'), findsOneWidget);
    expect(find.text('Past paper'), findsNothing);
    await tap(tester, find.byKey(const ValueKey('pdf-course-')));
    expect(find.text('Drug cards'), findsNothing);
    expect(find.text('Past paper'), findsOneWidget);
    expect(
      MyPdf.fromJson(
        (uiBox.get('my_pdfs') as List).firstWhere(
              (m) => (m as Map)['name'] == 'Drug cards',
            )
            as Map,
      ).course,
      'pharmacology',
    );
  });

  testWidgets('Send hands the copy and its name to the share sheet', (
    tester,
  ) async {
    await openApp(tester);
    await tap(tester, find.text('My files'));
    toPick = [pdf('Burns lecture.pdf', '%PDF-b')];
    await tapIo(tester, find.byKey(const ValueKey('add-pdf')));
    final saved = MyPdf.fromJson((uiBox.get('my_pdfs') as List).single as Map);
    await tap(tester, find.byKey(ValueKey('pdf-menu-${saved.id}')));
    await tapIo(tester, find.text('Send'));
    expect(sent.single.$1, endsWith(saved.fileName));
    expect(sent.single.$2, 'Burns lecture');
  });
}
