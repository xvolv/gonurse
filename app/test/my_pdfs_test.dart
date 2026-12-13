import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/courses/course_list_screen.dart';
import 'package:gonurse/features/my_pdfs/my_pdfs.dart';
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

  setUp(() async {
    uiBox = await Hive.openBox('ui', bytes: Uint8List(0));
    dir = Directory.systemTemp.createTempSync('my_pdfs_test');
    toPick = [];
    shown = [];
    cleanups = 0;
  });
  tearDown(() async {
    await uiBox.close();
    dir.deleteSync(recursive: true);
  });

  Widget fakePdfView({
    String? asset,
    String? file,
    required int initialPage,
    required ValueChanged<int> onPageChanged,
    ValueChanged<int>? onPageCount,
  }) {
    shown.add((file!, initialPage));
    turnPage = onPageChanged;
    setCount = onPageCount;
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
    await tap(tester, find.byKey(const ValueKey('my-pdfs')));
    expect(find.text('My PDFs'), findsOneWidget);
    expect(find.textContaining('even offline'), findsOneWidget);

    // Add: the file is copied into the app.
    toPick = [pdf('Burns lecture.pdf', '%PDF-burns')];
    await tapIo(tester, find.byKey(const ValueKey('add-pdf')));
    expect(find.text('Burns lecture'), findsOneWidget);
    final saved = MyPdf.fromJson((uiBox.get('my_pdfs') as List).single as Map);
    final copy = File('${dir.path}${Platform.pathSeparator}${saved.fileName}');
    expect(copy.readAsStringSync(), '%PDF-burns');

    // Read: opens the copy on page 1; the page is remembered.
    await tapIo(tester, find.text('Burns lecture'));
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
    await tapIo(tester, find.text('Burns lecture'));
    expect(shown.last, (copy.path, 12), reason: 'reopens where she stopped');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Rename.
    await tap(tester, find.byKey(ValueKey('pdf-menu-${saved.id}')));
    await tap(tester, find.text('Rename'));
    await tester.enterText(find.byType(TextField), 'Burns (Dr. A)');
    await tap(tester, find.text('Save'));
    expect(find.text('Burns (Dr. A)'), findsOneWidget);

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
    await tap(tester, find.byKey(const ValueKey('my-pdfs')));

    await tapIo(tester, find.byKey(const ValueKey('add-pdf')));
    expect(uiBox.get('my_pdfs'), isNull, reason: 'cancelled');

    toPick = [pdf('a.pdf', '1'), pdf('B.PDF', '2')];
    await tapIo(tester, find.byKey(const ValueKey('add-pdf')));
    expect(find.text('2 PDFs added'), findsOneWidget);
    final names = [
      for (final m in uiBox.get('my_pdfs') as List) (m as Map)['name'],
    ];
    expect(names, ['B', 'a']);
    expect(dir.listSync(), hasLength(2));
  });

  testWidgets('the picker\'s temporary copy is moved in, not copied again; '
      'sizes are shown', (tester) async {
    final temp = File('${dir.path}${Platform.pathSeparator}picker_cache.pdf')
      ..writeAsStringSync('x' * 3000);
    await openApp(tester);
    await tap(tester, find.byKey(const ValueKey('my-pdfs')));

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
    await tap(tester, find.byKey(const ValueKey('my-pdfs')));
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
}
