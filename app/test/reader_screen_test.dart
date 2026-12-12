import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/reader/reader_screen.dart';
import 'package:gonurse/models/course.dart';
import 'package:hive/hive.dart';

/// A small course in the reading format, independent of the real notes.
final sample = Course.fromJson({
  'course': 'Sample Course',
  'version': 1,
  'sources': {
    'CVS p.': {'file': 'CVS pharmacology (1).pdf', 'pages': 159},
    'RCVS p.': {
      'file': 'Renal & cardiovascular pharmacology.pdf',
      'pages': 171,
    },
  },
  'units': [
    {
      'id': 'u1',
      'title': 'Heart',
      'topics': [
        {
          'title': 'Heart failure',
          'notes': [
            {
              'id': 'digoxin',
              'title': 'Digoxin',
              'path': ['Heart', 'Heart failure'],
              'links': ['nitrates'],
              'blocks': [
                {
                  'type': 'p',
                  'text': 'Digoxin makes the heart beat more strongly.',
                  'ref': 'CVS p.96',
                },
                {'type': 'h', 'text': 'How it works'},
                {
                  'type': 'p',
                  'text': 'It blocks the sodium–potassium pump.',
                  'ref': 'CVS p.97, RCVS p.114',
                },
                {
                  'type': 'list',
                  'items': ['Congestive heart failure', 'Atrial fibrillation'],
                  'ref': 'CVS p.98',
                },
                {
                  'type': 'steps',
                  'items': ['Stop digoxin.', 'Stop the diuretic.'],
                  'ref': 'RCVS p.119',
                },
                {
                  'type': 'key',
                  'text': 'Low potassium makes a normal dose toxic.',
                },
              ],
            },
            {
              'id': 'dobutamine',
              'title': 'Dobutamine',
              'path': ['Heart', 'Heart failure'],
              'blocks': [
                {'type': 'p', 'text': 'Dobutamine is given by IV infusion.'},
              ],
            },
          ],
        },
        {
          'title': 'Angina',
          'notes': [
            {
              'id': 'nitrates',
              'title': 'Nitrates',
              'path': ['Heart', 'Angina'],
              'blocks': [
                {'type': 'p', 'text': 'Nitrates relieve chest pain.'},
              ],
            },
          ],
        },
      ],
    },
  ],
});

void main() {
  late Box uiBox;

  // In memory: a file-backed box never finishes writing inside widget tests.
  setUp(() async => uiBox = await Hive.openBox('ui', bytes: Uint8List(0)));
  tearDown(() => uiBox.close());

  Future<void> pumpReader(
    WidgetTester tester,
    String noteId, {
    Course? course,
  }) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          courseProvider.overrideWith((ref, id) => course ?? sample),
          uiBoxProvider.overrideWithValue(uiBox),
        ],
        child: MaterialApp(
          home: ReaderScreen(courseId: 'sample', noteId: noteId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String? savedNote() => (uiBox.get('last_note') as Map?)?['note'] as String?;

  testWidgets('a note reads as text: headings, paragraphs, bullets, steps, '
      'Remember; no refs shown', (tester) async {
    await pumpReader(tester, 'digoxin');
    expect(find.text('HEART  ·  HEART FAILURE'), findsOneWidget);
    expect(find.text('Digoxin'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget, reason: 'position in topic');
    expect(find.text('How it works'), findsOneWidget);
    expect(find.text('It blocks the sodium–potassium pump.'), findsOneWidget);
    expect(find.text('Congestive heart failure'), findsOneWidget);
    expect(find.text('Atrial fibrillation'), findsOneWidget);
    expect(find.text('Stop digoxin.'), findsOneWidget);
    expect(find.text('1'), findsOneWidget, reason: 'step number');
    expect(find.text('2'), findsOneWidget);
    expect(find.text('REMEMBER'), findsOneWidget);
    expect(
      find.text('Low potassium makes a normal dose toxic.'),
      findsOneWidget,
    );
    expect(find.textContaining('p.9'), findsNothing);
    expect(savedNote(), 'digoxin');
  });

  testWidgets('swiping past the end of a topic continues into the next topic', (
    tester,
  ) async {
    await pumpReader(tester, 'dobutamine');
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 2000);
    await tester.pumpAndSettle();
    expect(find.text('Nitrates relieve chest pain.'), findsOneWidget);
    expect(find.text('Angina'), findsOneWidget, reason: 'app bar: topic');
    expect(savedNote(), 'nitrates');
  });

  testWidgets('"Next" opens the next note; related notes open too', (
    tester,
  ) async {
    await pumpReader(tester, 'digoxin');
    expect(find.text('RELATED NOTES'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('next-note')));
    await tester.pumpAndSettle();
    expect(find.text('Dobutamine is given by IV infusion.'), findsOneWidget);

    await pumpReader(tester, 'digoxin');
    await tester.tap(find.text('Nitrates'));
    await tester.pumpAndSettle();
    expect(find.text('Nitrates relieve chest pain.'), findsOneWidget);
    expect(savedNote(), 'nitrates');
  });

  testWidgets('long-press a block: "Open in my notes" for each of its refs', (
    tester,
  ) async {
    await pumpReader(tester, 'digoxin');
    await tester.longPress(find.text('It blocks the sodium–potassium pump.'));
    await tester.pumpAndSettle();
    expect(find.text('Open in my notes · CVS p.97'), findsOneWidget);
    expect(find.text('Open in my notes · RCVS p.114'), findsOneWidget);
    expect(find.text('CVS pharmacology (1).pdf · page 97'), findsOneWidget);
  });

  testWidgets('long-press a list item opens the list\'s page; a block without '
      'a ref offers nothing', (tester) async {
    await pumpReader(tester, 'digoxin');
    await tester.longPress(find.text('Atrial fibrillation'));
    await tester.pumpAndSettle();
    expect(find.text('Open in my notes'), findsOneWidget);
    expect(find.text('CVS pharmacology (1).pdf · page 98'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.longPress(
      find.text('Low potassium makes a normal dose toxic.'),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Open in my notes'), findsNothing);
  });

  testWidgets('older notes (sections of lines) read as headings and '
      'paragraphs; practice questions are left out', (tester) async {
    final legacy = Course.fromJson({
      'course': 'Old',
      'version': 1,
      'sources': <String, dynamic>{},
      'units': [
        {
          'id': 'u',
          'title': 'U',
          'topics': [
            {
              'title': 'T',
              'notes': [
                {
                  'id': 'old',
                  'title': 'Old note',
                  'sections': [
                    {
                      'type': 'scene',
                      'lines': [
                        {'n': 1, 'text': 'A patient arrives.'},
                      ],
                    },
                    {
                      'type': 'notice',
                      'title': 'Signs',
                      'lines': [
                        {'n': 2, 'text': 'Slow pulse.'},
                      ],
                    },
                    {
                      'type': 'worked',
                      'lines': [
                        {'n': 3, 'text': 'Which is right?'},
                      ],
                    },
                  ],
                },
              ],
            },
          ],
        },
      ],
    });
    expect(legacy.notesById['old']!.readable.map((b) => b.text), [
      'A patient arrives.',
      'Slow pulse.',
    ]);
    await pumpReader(tester, 'old', course: legacy);
    expect(find.text('The situation'), findsOneWidget, reason: 'default');
    expect(find.text('Signs'), findsOneWidget);
    expect(find.text('Slow pulse.'), findsOneWidget);
    expect(find.text('Which is right?'), findsNothing);
  });
}
