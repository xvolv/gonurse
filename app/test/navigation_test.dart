import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/exam/question.dart';
import 'package:gonurse/main.dart';
import 'package:hive/hive.dart';

import 'settings_screen_test.dart' show FakeRepository, loadCourse;

void main() {
  final courses = {
    for (final id in ['pharmacology', 'medsurg', 'obgyn']) id: loadCourse(id),
  };
  late Box uiBox;

  setUp(() async => uiBox = await Hive.openBox('ui', bytes: Uint8List(0)));
  tearDown(() => uiBox.close());

  Future<void> openApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contentRepositoryProvider.overrideWithValue(FakeRepository(courses)),
          uiBoxProvider.overrideWithValue(uiBox),
        ],
        child: const GoNurseApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  group('read', () {
    testWidgets('Read lists every course with units and notes', (tester) async {
      await openApp(tester);
      await tap(tester, find.byKey(const ValueKey('home-study')));
      expect(find.text('Pharmacology'), findsOneWidget);
      expect(find.text('8 units · 51 notes'), findsOneWidget);
      expect(find.text('Medical-Surgical Nursing'), findsOneWidget);
      expect(find.text('6 units · 47 notes'), findsOneWidget);
      expect(find.text('Obstetrics & Gynecology Nursing'), findsOneWidget);
      expect(find.text('7 units · 47 notes'), findsOneWidget);
    });

    testWidgets('course → unit cards → topics with notes → reading', (
      tester,
    ) async {
      final course = courses['medsurg']!;
      final unit = course.units.first;
      final topic = unit.topics.first;
      final note = topic.notes.first;

      await openApp(tester);
      await tap(tester, find.byKey(const ValueKey('home-study')));
      await tap(tester, find.byKey(const ValueKey('course-medsurg')));
      for (final u in course.units) {
        expect(find.byKey(ValueKey('unit-${u.id}')), findsOneWidget);
      }
      expect(find.text('General Pharmacology'), findsNothing);

      await tap(tester, find.byKey(ValueKey('unit-${unit.id}')));
      // Every topic is a heading with all its notes under it: no dropdowns.
      for (final t in unit.topics) {
        expect(find.text(t.title.toUpperCase()), findsOneWidget);
        for (final n in t.notes) {
          expect(find.byKey(ValueKey('note-${n.id}')), findsOneWidget);
        }
      }

      await tap(tester, find.byKey(ValueKey('note-${note.id}')));
      expect(find.text(note.title), findsWidgets);
      expect((uiBox.get('last_note') as Map)['note'], note.id);
    });

    testWidgets('search finds notes by title and opens them', (tester) async {
      await openApp(tester);
      await tap(tester, find.byKey(const ValueKey('home-study')));
      await tap(tester, find.byKey(const ValueKey('course-pharmacology')));
      await tester.enterText(find.byType(TextField), 'digox');
      await tester.pumpAndSettle();
      final note = courses['pharmacology']!.notesById['v2-digoxin']!;
      expect(find.text(note.title), findsOneWidget);
      await tap(tester, find.text(note.title));
      expect((uiBox.get('last_note') as Map)['note'], 'v2-digoxin');
    });

    testWidgets('home offers to continue the last note', (tester) async {
      uiBox.put('last_note', {
        'course': 'obgyn',
        'note': courses['obgyn']!.allNotes[3].id,
        'offset': 0.0,
      });
      await openApp(tester);
      final title = courses['obgyn']!.allNotes[3].title;
      expect(find.text(title), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('continue-reading')));
      expect(find.text(title), findsWidgets);
    });
  });

  group('exam', () {
    test('every course has its practice questions, each with one answer', () {
      for (final c in courses.values) {
        final qs = questionsOf(c);
        expect(qs, isNotEmpty, reason: c.course);
        for (final q in qs) {
          expect(q.options.map((o) => o.letter), ['a', 'b', 'c', 'd']);
          expect(q.options.where((o) => o.correct), hasLength(1));
          expect(q.options.every((o) => o.text.isNotEmpty), isTrue);
          expect(q.stem, isNot(contains('✓')));
        }
      }
    });

    test('an option line is split into text, answer and reason', () {
      final o = Option.parse(
        'b. Hold digoxin and report ✓: toxicity from low potassium.',
      )!;
      expect(o.letter, 'b');
      expect(o.text, 'Hold digoxin and report');
      expect(o.correct, isTrue);
      expect(o.why, 'toxicity from low potassium.');
    });

    testWidgets('one unit: answer, see why, next, score at the end', (
      tester,
    ) async {
      final course = courses['pharmacology']!;
      final unit = course.units.firstWhere((u) => u.id == 'cvs');
      final qs = questionsOf(course).where((q) => q.unitId == 'cvs').toList();

      await openApp(tester);
      await tap(tester, find.byKey(const ValueKey('home-exam')));
      expect(
        find.text('${questionsOf(course).length} questions'),
        findsOneWidget,
      );
      expect(find.text('Exam Practice'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('course-pharmacology')));
      await tap(tester, find.byKey(const ValueKey('exam-cvs')));
      expect(find.text(unit.title), findsOneWidget);
      expect(find.text('1 / ${qs.length}'), findsOneWidget);

      for (final (i, q) in qs.indexed) {
        expect(find.text(q.stem), findsOneWidget);
        // Right on even questions, wrong on odd ones.
        final pick = i.isEven
            ? q.options[q.answer]
            : q.options.firstWhere((o) => !o.correct);
        await tap(tester, find.byKey(ValueKey('option-${pick.letter}')));
        // After answering, every option's reason shows.
        for (final o in q.options.where((o) => o.why.isNotEmpty)) {
          expect(find.text(o.why), findsWidgets);
        }
        await tap(tester, find.byKey(const ValueKey('next-question')));
      }
      final right = (qs.length + 1) ~/ 2;
      expect(find.text('$right of ${qs.length} correct'), findsOneWidget);
    });
  });
}
