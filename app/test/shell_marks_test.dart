import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/activity.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/reader/marks.dart';
import 'package:gonurse/features/reader/reader_screen.dart';
import 'package:gonurse/main.dart';
import 'package:hive/hive.dart';

import 'settings_screen_test.dart' show FakeRepository, loadCourse;

void main() {
  final pharm = loadCourse('pharmacology');
  final courses = {'pharmacology': pharm, 'medsurg': loadCourse('medsurg')};
  late Box uiBox;

  setUp(() async => uiBox = await Hive.openBox('ui', bytes: Uint8List(0)));
  tearDown(() => uiBox.close());

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder tab(String name) => find.byKey(ValueKey('tab-$name'));

  group('bottom bar', () {
    Future<void> openApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            contentRepositoryProvider.overrideWithValue(
              FakeRepository(courses),
            ),
            uiBoxProvider.overrideWithValue(uiBox),
          ],
          child: const GoNurseApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('four tabs in the dock, each opens its page; Profile is in '
        'the top bar', (tester) async {
      await openApp(tester);
      for (final name in ['home', 'library', 'practice', 'activity']) {
        expect(tab(name), findsOneWidget);
      }
      expect(tab('profile'), findsNothing);
      await tap(tester, tab('library'));
      expect(find.widgetWithText(AppBar, 'Library'), findsOneWidget);
      expect(find.byKey(const ValueKey('my-pdfs')), findsOneWidget);
      await tap(tester, tab('practice'));
      expect(find.widgetWithText(AppBar, 'Practice'), findsOneWidget);
      await tap(tester, tab('activity'));
      expect(find.widgetWithText(AppBar, 'Activity'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('profile')));
      expect(find.byKey(const ValueKey('study-summary')), findsOneWidget);
      expect(find.byKey(const ValueKey('bottom-bar')), findsOneWidget);
      await tap(tester, tab('home'));
      expect(find.byKey(const ValueKey('home-study')), findsOneWidget);
    });

    testWidgets('each tab keeps its place; tapping it again goes to its '
        'first page', (tester) async {
      await openApp(tester);
      await tap(tester, tab('library'));
      await tap(tester, find.byKey(const ValueKey('course-medsurg')));
      expect(
        find.widgetWithText(AppBar, 'Medical-Surgical Nursing'),
        findsOneWidget,
      );
      // The bar stays on deeper pages.
      expect(find.byKey(const ValueKey('bottom-bar')), findsOneWidget);

      await tap(tester, tab('practice'));
      await tap(tester, tab('library'));
      expect(
        find.widgetWithText(AppBar, 'Medical-Surgical Nursing'),
        findsOneWidget,
      );

      await tap(tester, tab('library'));
      expect(find.widgetWithText(AppBar, 'Library'), findsOneWidget);
    });

    testWidgets('back goes up within the tab, then to Home', (tester) async {
      await openApp(tester);
      await tap(tester, tab('library'));
      await tap(tester, find.byKey(const ValueKey('course-medsurg')));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Library'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-study')), findsOneWidget);
    });

    testWidgets('Home links switch to Library and Practice', (tester) async {
      await openApp(tester);
      await tap(tester, find.byKey(const ValueKey('home-study')));
      expect(find.widgetWithText(AppBar, 'Library'), findsOneWidget);
      await tap(tester, tab('home'));
      await tap(tester, find.byKey(const ValueKey('home-exam')));
      expect(find.widgetWithText(AppBar, 'Practice'), findsOneWidget);
    });

    testWidgets('Activity lists read notes, marked notes and scores', (
      tester,
    ) async {
      final read = pharm.allNotes[2];
      final marked = pharm.allNotes[5];
      ReadingHistory.add(uiBox, 'pharmacology', read.id);
      MarksStore.write(uiBox, 'pharmacology', marked.id, [
        Stroke(MarkTool.pen, markColors.first, const [
          Offset(0.1, 10),
          Offset(0.5, 20),
        ]),
      ]);
      QuizResults.add(
        uiBox,
        QuizResult('pharmacology', 'CVS drugs', 8, 10, DateTime.now()),
      );
      await openApp(tester);
      await tap(tester, tab('activity'));
      expect(find.byKey(ValueKey('read-${read.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('marked-${marked.id}')), findsOneWidget);
      expect(find.textContaining('1 mark'), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);
      expect(find.textContaining('8 of 10 correct'), findsOneWidget);

      await tap(tester, find.byKey(ValueKey('read-${read.id}')));
      expect(find.text(read.title), findsWidgets);

      await tap(tester, tab('activity'));
      await tap(tester, find.byKey(const ValueKey('profile')));
      expect(find.text('80%'), findsWidgets, reason: 'average score');
    });
  });

  group('activity data', () {
    test('history: newest first, one entry per note, at most 30', () {
      for (var i = 0; i < 35; i++) {
        ReadingHistory.add(uiBox, 'c', 'n$i');
      }
      ReadingHistory.add(uiBox, 'c', 'n10');
      final h = ReadingHistory.read(uiBox);
      expect(h.length, ReadingHistory.max);
      expect(h.first.noteId, 'n10');
      expect(h.where((e) => e.noteId == 'n10').length, 1);
    });

    test('whenText', () {
      final now = DateTime(2026, 12, 13, 9);
      expect(whenText(DateTime(2026, 12, 13, 1), now: now), 'Today');
      expect(whenText(DateTime(2026, 12, 12, 23), now: now), 'Yesterday');
      expect(whenText(DateTime(2026, 12, 10), now: now), '3 days ago');
      expect(whenText(DateTime(2026, 11, 2), now: now), '2/11/2026');
    });
  });

  group('floating pen', () {
    final note = pharm.notesById['cvs-digoxin']!;

    Future<void> openReader(WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            courseProvider.overrideWith((ref, id) => pharm),
            uiBoxProvider.overrideWithValue(uiBox),
          ],
          child: const MaterialApp(
            home: ReaderScreen(courseId: 'pharmacology', noteId: 'cvs-digoxin'),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    List<Stroke> saved() =>
        MarksStore.read(uiBox, 'pharmacology', 'cvs-digoxin');

    Future<void> draw(WidgetTester tester, Offset from, Offset by) async {
      final g = await tester.startGesture(from);
      for (var i = 1; i <= 5; i++) {
        await g.moveTo(from + by * (i / 5));
        await tester.pump();
      }
      await g.up();
      await tester.pumpAndSettle();
    }

    final layer = find.byKey(const ValueKey('mark-layer'));

    testWidgets('pen: draw, saved per note; undo removes it', (tester) async {
      await openReader(tester);
      expect(layer, findsNothing, reason: 'reading: nothing to draw on');
      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      expect(find.byKey(const ValueKey('mark-done')), findsOneWidget);

      final start = tester.getTopLeft(layer) + const Offset(40, 200);
      await draw(tester, start, const Offset(150, 30));
      expect(saved(), hasLength(1));
      expect(saved().single.tool, MarkTool.pen);
      expect(saved().single.points.length, greaterThan(2));

      // Marks come back when the note is opened again.
      await tap(tester, find.byKey(const ValueKey('mark-done')));
      expect(layer, findsNothing);
      expect(ReadingHistory.read(uiBox).first.noteId, note.id);

      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      await tap(tester, find.byKey(const ValueKey('mark-undo')));
      expect(saved(), isEmpty);
    });

    testWidgets('highlighter and circle with a colour; eraser removes; '
        'clear asks first', (tester) async {
      await openReader(tester);
      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      final origin = tester.getTopLeft(layer);

      await tap(tester, find.byKey(const ValueKey('mark-highlighter')));
      final blue = markColors[1];
      await tap(tester, find.byKey(ValueKey('mark-color-${blue.toARGB32()}')));
      await draw(tester, origin + const Offset(20, 150), const Offset(200, 0));

      await tap(tester, find.byKey(const ValueKey('mark-circle')));
      await draw(tester, origin + const Offset(40, 300), const Offset(120, 60));
      expect(saved().map((s) => s.tool), [
        MarkTool.highlighter,
        MarkTool.circle,
      ]);
      expect(saved().first.color, blue);
      expect(saved().last.points, hasLength(2));

      // Rub across the highlight.
      await tap(tester, find.byKey(const ValueKey('mark-eraser')));
      await draw(tester, origin + const Offset(100, 120), const Offset(0, 60));
      expect(saved().map((s) => s.tool), [MarkTool.circle]);

      await tap(tester, find.byKey(const ValueKey('mark-clear')));
      await tap(tester, find.text('Cancel'));
      expect(saved(), hasLength(1));
      await tap(tester, find.byKey(const ValueKey('mark-clear')));
      await tap(tester, find.byKey(const ValueKey('mark-clear-yes')));
      expect(saved(), isEmpty);
    });

    testWidgets('while marking, one finger does not turn the page; two '
        'fingers scroll', (tester) async {
      await openReader(tester);
      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      final origin = tester.getTopLeft(layer);

      // A sideways swipe draws instead of moving to the next note.
      await draw(
        tester,
        origin + const Offset(300, 200),
        const Offset(-250, 0),
      );
      expect(find.text(note.title), findsWidgets);
      expect(saved(), hasLength(1));

      final scroll = tester.state<ScrollableState>(
        find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      final a = await tester.startGesture(origin + const Offset(100, 600));
      final b = await tester.startGesture(origin + const Offset(200, 600));
      for (var i = 1; i <= 5; i++) {
        await a.moveBy(const Offset(0, -40));
        await b.moveBy(const Offset(0, -40));
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, greaterThan(100));
      expect(saved(), hasLength(1), reason: 'scrolling draws nothing');
    });
  });

  test('a saved mark survives the round trip', () {
    final s = Stroke(MarkTool.circle, markColors[2], const [
      Offset(0.2, 40),
      Offset(0.6, 90),
    ]);
    final back = Stroke.fromMap(s.toMap())!;
    expect(back.tool, MarkTool.circle);
    expect(back.color, markColors[2]);
    expect(back.points, s.points);
    expect(back.touches(const Offset(0.2 * 300, 65), 300, 4), isTrue);
    expect(back.touches(const Offset(0.4 * 300, 65), 300, 4), isFalse);
    expect(Stroke.fromMap({'tool': 'nope'}), isNull);
  });
}
