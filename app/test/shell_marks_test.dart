import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/reader/marks.dart';
import 'package:gonurse/features/reader/reader_screen.dart';
import 'package:gonurse/main.dart';
import 'package:gonurse/models/course.dart';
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

  /// [text] as the title in the floating top bar.
  Finder barTitle(String text) => find.descendant(
    of: find.byKey(const ValueKey('top-bar')),
    matching: find.text(text),
  );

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

    testWidgets('three tabs in the dock, each opens its page; Settings is '
        'in the top bar', (tester) async {
      await openApp(tester);
      for (final name in ['home', 'library', 'practice']) {
        expect(tab(name), findsOneWidget);
      }
      expect(tab('activity'), findsNothing);
      await tap(tester, tab('library'));
      expect(barTitle('Library'), findsOneWidget);
      await tap(tester, tab('practice'));
      expect(barTitle('Practice'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('settings')));
      expect(barTitle('Settings'), findsOneWidget);
      expect(find.byKey(const ValueKey('bottom-bar')), findsOneWidget);
      await tap(tester, tab('home'));
      expect(find.byKey(const ValueKey('home-study')), findsOneWidget);
    });

    testWidgets('Library: Courses first, My files second', (tester) async {
      await openApp(tester);
      await tap(tester, tab('library'));
      expect(find.byKey(const ValueKey('course-medsurg')), findsOneWidget);
      expect(find.byKey(const ValueKey('add-pdf')), findsNothing);
      await tap(tester, find.byKey(const ValueKey('library-tab-1')));
      expect(find.byKey(const ValueKey('add-pdf')), findsOneWidget);
      expect(find.byKey(const ValueKey('course-medsurg')), findsNothing);
      await tap(tester, find.byKey(const ValueKey('library-tab-0')));
      expect(find.byKey(const ValueKey('course-medsurg')), findsOneWidget);
    });

    testWidgets('each tab keeps its place; tapping it again goes to its '
        'first page', (tester) async {
      await openApp(tester);
      await tap(tester, tab('library'));
      await tap(tester, find.byKey(const ValueKey('course-medsurg')));
      expect(barTitle('Medical-Surgical Nursing'), findsOneWidget);
      // The bar stays on deeper pages.
      expect(find.byKey(const ValueKey('bottom-bar')), findsOneWidget);

      await tap(tester, tab('practice'));
      await tap(tester, tab('library'));
      expect(barTitle('Medical-Surgical Nursing'), findsOneWidget);

      await tap(tester, tab('library'));
      expect(barTitle('Library'), findsOneWidget);
    });

    testWidgets('back goes up within the tab, then to Home', (tester) async {
      await openApp(tester);
      await tap(tester, tab('library'));
      await tap(tester, find.byKey(const ValueKey('course-medsurg')));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(barTitle('Library'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-study')), findsOneWidget);
    });

    testWidgets('Home links switch to Library and Practice', (tester) async {
      await openApp(tester);
      await tap(tester, find.byKey(const ValueKey('home-study')));
      expect(barTitle('Library'), findsOneWidget);
      await tap(tester, tab('home'));
      await tap(tester, find.byKey(const ValueKey('home-exam')));
      expect(barTitle('Practice'), findsOneWidget);
    });
  });

  group('floating pen', () {
    final note = pharm.notesById['cvs-digoxin']!;
    // A unit with digoxin alone, so its page starts with digoxin.
    final unit = pharm.unitByNoteId[note.id]!;
    final course = Course(
      course: pharm.course,
      version: pharm.version,
      updated: pharm.updated,
      language: pharm.language,
      sources: pharm.sources,
      units: [
        Unit(
          id: unit.id,
          title: unit.title,
          topics: [
            Topic(title: note.title, notes: [note]),
          ],
        ),
      ],
    );
    // Marks belong to the unit's page.
    final unitPageId = UnitPage.idOf(unit);
    final page = find.byKey(ValueKey(unitPageId));

    final layer = find.byKey(const ValueKey('mark-layer'));

    // Where the text starts: below the unit title and digoxin's title.
    Offset textTop(WidgetTester tester) => Offset(
      tester.getTopLeft(layer).dx,
      tester.getTopLeft(layer).dy +
          tester.getRect(find.text(note.title).first).top -
          tester
              .getRect(
                find.descendant(of: page, matching: find.text(unit.title)),
              )
              .top,
    );

    Future<void> openReader(WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            courseProvider.overrideWith((ref, id) => course),
            uiBoxProvider.overrideWithValue(uiBox),
          ],
          child: const MaterialApp(
            home: ReaderScreen(courseId: 'pharmacology', noteId: 'cvs-digoxin'),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    List<Stroke> saved() => MarksStore.read(uiBox, 'pharmacology', unitPageId);

    Future<void> draw(WidgetTester tester, Offset from, Offset by) async {
      final g = await tester.startGesture(from);
      for (var i = 1; i <= 5; i++) {
        await g.moveTo(from + by * (i / 5));
        await tester.pump();
      }
      await g.up();
      await tester.pumpAndSettle();
    }

    testWidgets('the pen opens on Scroll: nothing is drawn, the note still '
        'scrolls; the pen on the bar closes it', (tester) async {
      await openReader(tester);
      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      expect(find.byKey(const ValueKey('mark-done')), findsOneWidget);
      expect(layer, findsNothing, reason: 'Scroll: nothing to draw on');
      expect(find.textContaining('finger'), findsNothing);
      expect(find.byKey(const ValueKey('mark-circle')), findsNothing);

      final scroll = tester.state<ScrollableState>(
        find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      await tester.drag(find.text(note.title).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, greaterThan(100));
      expect(saved(), isEmpty);

      await tap(tester, find.byKey(const ValueKey('mark-done')));
      expect(find.byKey(const ValueKey('mark-done')), findsNothing);
    });

    testWidgets('pen: draw, saved per note; undo removes it', (tester) async {
      await openReader(tester);
      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      await tap(tester, find.byKey(const ValueKey('mark-pen'))); // the tool

      final start = textTop(tester) + const Offset(40, 200);
      await draw(tester, start, const Offset(150, 30));
      expect(saved(), hasLength(1));
      expect(saved().single.tool, MarkTool.pen);
      expect(saved().single.points.length, greaterThan(2));

      // Marks come back when the note is opened again.
      await tap(tester, find.byKey(const ValueKey('mark-done')));
      expect(layer, findsNothing);

      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      await tap(tester, find.byKey(const ValueKey('mark-undo')));
      expect(saved(), isEmpty);
    });

    testWidgets('text highlighter: a tap colours one word; nothing outside '
        'the text', (tester) async {
      await openReader(tester);
      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      await tap(tester, find.byKey(const ValueKey('mark-textHighlighter')));
      final title = tester.getRect(find.text(note.title).first);
      final width = tester.getSize(layer).width;

      await tester.tapAt(title.topLeft + const Offset(8, 10));
      await tester.pumpAndSettle();
      final word = saved().single
          .boxes(width)
          .first
          .shift(tester.getTopLeft(layer));
      expect(title.inflate(1).contains(word.center), isTrue);
      expect(word.width, lessThan(title.width));

      // In the blank gap between the unit title and the note title: nothing.
      final gap =
          (tester
                  .getRect(
                    find.descendant(of: page, matching: find.text(unit.title)),
                  )
                  .bottom +
              title.top) /
          2;
      await draw(tester, Offset(title.left + 20, gap), const Offset(200, 0));
      expect(saved(), hasLength(1));
    });

    testWidgets('highlighter and pen with a colour; eraser removes; '
        'clear removes all at once', (tester) async {
      await openReader(tester);
      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      await tap(tester, find.byKey(const ValueKey('mark-textHighlighter')));
      final origin = textTop(tester);

      final blue = markColors[1];
      await tap(tester, find.byKey(ValueKey('mark-color-${blue.toARGB32()}')));
      await draw(tester, origin + const Offset(20, 150), const Offset(200, 0));

      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      await draw(tester, origin + const Offset(40, 300), const Offset(120, 60));
      expect(saved().map((s) => s.tool), [
        MarkTool.textHighlighter,
        MarkTool.pen,
      ]);
      expect(saved().first.color, blue);
      // Boxes around letters, one line high, not the finger's path.
      final boxes = saved().first.boxes(tester.getSize(layer).width);
      expect(boxes, isNotEmpty);
      for (final r in boxes) {
        expect(r.height, lessThan(40));
      }

      // Rub across the highlight.
      await tap(tester, find.byKey(const ValueKey('mark-eraser')));
      await draw(tester, origin + const Offset(100, 120), const Offset(0, 60));
      expect(saved().map((s) => s.tool), [MarkTool.pen]);

      await tap(tester, find.byKey(const ValueKey('mark-clear')));
      expect(find.byType(AlertDialog), findsNothing);
      expect(saved(), isEmpty);
    });

    testWidgets('while marking, one finger does not turn the page; two '
        'fingers scroll', (tester) async {
      await openReader(tester);
      await tap(tester, find.byKey(const ValueKey('mark-pen')));
      await tap(tester, find.byKey(const ValueKey('mark-pen'))); // the tool
      final origin = textTop(tester);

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
