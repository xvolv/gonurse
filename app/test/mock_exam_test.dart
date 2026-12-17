import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/mock/exam_data.dart';
import 'package:gonurse/features/mock/exam_screen.dart';
import 'package:gonurse/models/course.dart';
import 'package:hive/hive.dart';

Question _q(String id, {String source = '', String domain = ''}) => Question(
  id: id,
  unitId: 'u',
  stem: 'Stem of $id',
  source: source,
  domain: domain,
  options: [
    for (final (i, l) in 'abcd'.split('').indexed)
      Option(
        letter: l,
        text: 'Option $l of $id',
        correct: i == 0,
        why: 'why $l',
      ),
  ],
);

/// [n] questions in each course.
List<ExamItem> _pool(int n) => [
  for (final c in [
    'medsurg',
    'pediatrics',
    'obgyn',
    'psychiatry',
    'cdc',
    'leadership',
    'research',
    'fundamentals',
  ])
    for (var i = 0; i < n; i++) ExamItem(c, _q('$c-$i')),
  for (var i = 0; i < n; i++)
    ExamItem('fundamentals', _q('ethics-$i', domain: 'professionalism')),
];

void main() {
  test('a mock follows the MoH blueprint shares', () {
    final mock = buildMock(_pool(100), 200, random: Random(1));
    expect(mock, hasLength(200));
    expect(
      mock.map((i) => i.key).toSet(),
      hasLength(200),
      reason: 'no repeats',
    );
    int of(Domain d) => mock.where((i) => i.domain == d).length;
    expect(of(Domain.adult), 73);
    expect(of(Domain.child), 54);
    expect(of(Domain.maternal), 19);
    expect(of(Domain.mental), 15);
    expect(of(Domain.promotion), 11);
    expect(of(Domain.professionalism), 10);
    expect(of(Domain.leadership), 10);
    expect(of(Domain.scholar), 8);
  });

  test('a domain short of questions is filled from the others', () {
    final pool = _pool(100).where((i) => i.domain != Domain.child).toList();
    expect(buildMock(pool, 200, random: Random(2)), hasLength(200));
  });

  test('time is 1.25 minutes a question, rounded up', () {
    expect(timeFor(200), const Duration(hours: 4, minutes: 10));
    expect(timeFor(50), const Duration(minutes: 63));
  });

  test('score per domain; unanswered counts as wrong', () {
    final items = [
      ExamItem('medsurg', _q('a')),
      ExamItem('medsurg', _q('b')),
      ExamItem('pediatrics', _q('c')),
      null, // removed since
    ];
    final s = Score(items, {0: 0, 1: 2});
    expect((s.right, s.total, s.percent), (1, 3, 33));
    expect(s.perDomain[Domain.adult], [1, 2]);
    expect(s.perDomain[Domain.child], [0, 1]);
    expect(s.passed, isFalse);
  });

  group('timed exam', () {
    late Box box;
    setUp(() async => box = await Hive.openBox('ui', bytes: Uint8List(0)));
    tearDown(() => box.close());

    testWidgets('answer, flag, navigate, submit: saved as it goes, then '
        'scored', (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final pool = [for (var i = 0; i < 3; i++) ExamItem('medsurg', _q('m$i'))];
      final attempt = Attempt(
        title: 'Short mock exam',
        keys: [for (final i in pool) i.key],
        endsAt: DateTime.now().add(const Duration(minutes: 4)),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            uiBoxProvider.overrideWithValue(box),
            examPoolProvider.overrideWithValue(pool),
          ],
          child: MaterialApp(home: ExamScreen(attempt: attempt)),
        ),
      );
      await tester.pump();
      expect(find.textContaining('Time left 0:0'), findsOneWidget);
      expect(find.text('Not yet answered'), findsOneWidget);
      expect(find.text('Marked out of 1.00'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('exam-option-0')));
      await tester.pump();
      expect(find.text('Answer saved'), findsOneWidget);
      expect(Attempt.read(box)!.answers, {0: 0}, reason: 'saved at once');

      await tester.tap(find.byKey(const ValueKey('exam-flag')));
      await tester.pump();
      expect(find.text('Remove flag'), findsOneWidget);
      expect(Attempt.read(box)!.flags, {0});

      await tester.tap(find.byKey(const ValueKey('exam-next')));
      await tester.pump();
      expect(find.text('Stem of m1'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('exam-option-3'))); // wrong
      await tester.pump();

      // Quiz navigation jumps to the last question.
      await tester.tap(find.byKey(const ValueKey('exam-navigation')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('2 of 3 answered · 1 flagged'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('exam-nav-2')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Stem of m2'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('exam-next'))); // Finish ...
      await tester.pump();
      expect(find.text('Summary of attempt'), findsOneWidget);
      expect(find.text('1 not yet answered, 1 flagged.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('exam-submit')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('exam-submit-confirm')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('33%'), findsOneWidget);
      expect(find.text('1 of 3 right · 1 not answered'), findsOneWidget);
      expect(find.text('Below the pass line'), findsOneWidget);
      expect(Attempt.read(box), isNull, reason: 'the attempt is over');
      expect(Result.all(box).single.answers, {0: 0, 1: 3});
    });

    testWidgets('when the time is up the exam submits itself', (tester) async {
      final pool = [ExamItem('medsurg', _q('m0'))];
      final attempt = Attempt(
        title: 'Full mock exam',
        keys: [pool.first.key],
        endsAt: DateTime.now().subtract(const Duration(seconds: 1)),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            uiBoxProvider.overrideWithValue(box),
            examPoolProvider.overrideWithValue(pool),
          ],
          child: MaterialApp(home: ExamScreen(attempt: attempt)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        find.text('Time is up. Your answers were submitted.'),
        findsOneWidget,
      );
      expect(Result.all(box), hasLength(1));
    });
  });

  testWidgets('practice: no clock; Check shows the right answer and why', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final box = await Hive.openBox('ui2', bytes: Uint8List(0));
    addTearDown(box.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [uiBoxProvider.overrideWithValue(box)],
        child: MaterialApp(
          home: ExamScreen(
            practiceItems: [
              ExamItem('obgyn', _q('p0', source: '2015 Model Exam')),
            ],
            title: '2015 Model Exam',
          ),
        ),
      ),
    );
    expect(find.textContaining('Time left'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('exam-option-1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('exam-check')));
    await tester.pump();
    expect(find.text('Incorrect'), findsOneWidget);
    expect(
      find.text('why a'),
      findsOneWidget,
      reason: 'why the right one is right',
    );
    expect(find.byIcon(Icons.check), findsOneWidget);
  });
}
