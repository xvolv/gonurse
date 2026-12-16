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
              'links': ['salbutamol'],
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
    {
      'id': 'u2',
      'title': 'Lungs',
      'topics': [
        {
          'title': 'Asthma',
          'notes': [
            {
              'id': 'salbutamol',
              'title': 'Salbutamol',
              'path': ['Lungs', 'Asthma'],
              'blocks': [
                {'type': 'p', 'text': 'Salbutamol opens the airways.'},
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

  testWidgets('a unit reads as one page: topic names, note titles, '
      'headings, paragraphs, bullets, steps, Remember; no refs shown', (
    tester,
  ) async {
    await pumpReader(tester, 'unit:u1');
    expect(find.text('SAMPLE COURSE'), findsOneWidget);
    expect(find.text('Heart'), findsWidgets, reason: 'unit title');
    expect(find.text('[ 1 | 2 ]'), findsOneWidget, reason: 'unit of units');
    // A topic with several notes gets its name; a one-note topic doesn't.
    expect(find.text('HEART FAILURE'), findsOneWidget);
    expect(find.text('ANGINA'), findsNothing);
    for (final title in ['Digoxin', 'Dobutamine', 'Nitrates']) {
      expect(find.text(title), findsOneWidget, reason: 'note title');
    }
    expect(find.text('Dobutamine is given by IV infusion.'), findsOneWidget);
    expect(find.text('Nitrates relieve chest pain.'), findsOneWidget);
    expect(find.text('How it works'), findsOneWidget);
    expect(find.text('It blocks the sodium–potassium pump.'), findsOneWidget);
    expect(find.text('Congestive heart failure'), findsOneWidget);
    expect(find.text('Stop digoxin.'), findsOneWidget);
    expect(find.text('1'), findsOneWidget, reason: 'step number');
    expect(find.text('REMEMBER'), findsOneWidget);
    expect(find.textContaining('p.9'), findsNothing);
    expect(savedNote(), 'unit:u1');
  });

  testWidgets('far down a unit, the arrow at the bottom left goes back to '
      'the top', (tester) async {
    // A long unit: one note of 80 paragraphs.
    final long = Course.fromJson({
      'course': 'Long',
      'version': 1,
      'sources': <String, dynamic>{},
      'units': [
        {
          'id': 'long',
          'title': 'Long unit',
          'topics': [
            {
              'title': 'All',
              'notes': [
                {
                  'id': 'n',
                  'title': 'Everything',
                  'blocks': [
                    for (var i = 1; i <= 80; i++)
                      {'type': 'p', 'text': 'Paragraph $i of the long note.'},
                  ],
                },
              ],
            },
          ],
        },
      ],
    });
    await pumpReader(tester, 'unit:long', course: long);
    tester.view.physicalSize = const Size(420, 900);
    await tester.pumpAndSettle();
    final toTop = find.byKey(const ValueKey('to-top'));
    expect(toTop, findsNothing, reason: 'at the top already');

    final scroll = tester.state<ScrollableState>(
      find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(toTop, findsOneWidget);
    expect(tester.getCenter(toTop).dx, lessThan(100), reason: 'bottom left');

    await tester.tap(toTop);
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, 0);
    expect(find.text('Paragraph 1 of the long note.'), findsOneWidget);
    expect(toTop, findsNothing);
  });

  testWidgets('a note opens its unit at that note', (tester) async {
    await pumpReader(tester, 'nitrates');
    expect(find.text('Digoxin'), findsOneWidget, reason: 'the whole unit');
    expect(find.text('Nitrates relieve chest pain.'), findsOneWidget);
    expect(savedNote(), 'unit:u1');
  });

  testWidgets('swiping moves to the next unit', (tester) async {
    await pumpReader(tester, 'unit:u1');
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 2000);
    await tester.pumpAndSettle();
    expect(find.text('Salbutamol opens the airways.'), findsOneWidget);
    expect(find.text('[ 2 | 2 ]'), findsOneWidget);
    expect(savedNote(), 'unit:u2');
  });

  testWidgets('"Next" opens the next unit; a related note opens its unit', (
    tester,
  ) async {
    await pumpReader(tester, 'unit:u1');
    expect(find.text('RELATED NOTES'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('next-note')));
    await tester.pumpAndSettle();
    expect(find.text('Salbutamol opens the airways.'), findsOneWidget);

    await pumpReader(tester, 'unit:u1');
    await tester.tap(find.text('Salbutamol').last);
    await tester.pumpAndSettle();
    expect(find.text('Salbutamol opens the airways.'), findsOneWidget);
    expect(savedNote(), 'unit:u2');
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
