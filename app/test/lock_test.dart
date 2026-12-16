import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/access/access.dart';
import 'package:gonurse/features/reader/reader_screen.dart';
import 'package:gonurse/models/course.dart';
import 'package:hive/hive.dart';

Map<String, Object> note(String id, String path) => {
  'id': id,
  'title': id,
  'path': [path],
  'blocks': [
    for (var i = 1; i <= 7; i++) {'type': 'p', 'text': '$id line $i'},
  ],
};

final course = Course.fromJson({
  'course': 'Lock Course',
  'version': 1,
  'units': [
    {
      'id': 'free',
      'title': 'Free unit',
      'topics': [
        {
          'title': 'A',
          'notes': [note('open', 'Free unit')],
        },
      ],
    },
    {
      'id': 'paid',
      'title': 'Paid unit',
      'topics': [
        {
          'title': 'B',
          'notes': [note('shut', 'Paid unit')],
        },
      ],
    },
  ],
});

void main() {
  late Box uiBox;
  setUp(() async => uiBox = await Hive.openBox('ui', bytes: Uint8List(0)));
  tearDown(() => uiBox.close());

  Future<void> open(WidgetTester tester, String id, {required bool unlocked}) =>
      tester.pumpWidget(
        ProviderScope(
          overrides: [
            courseProvider.overrideWith((ref, _) => course),
            uiBoxProvider.overrideWithValue(uiBox),
            unlockedProvider.overrideWith((ref) => unlocked),
          ],
          child: MaterialApp(
            home: ReaderScreen(courseId: 'c', noteId: id),
          ),
        ),
      );

  testWidgets('locked: a note outside unit 1 stops after the preview', (
    tester,
  ) async {
    await open(tester, 'shut', unlocked: false);
    await tester.pumpAndSettle();
    expect(find.text('shut line 4'), findsOneWidget);
    expect(find.text('shut line 5'), findsNothing);
    expect(find.byKey(const ValueKey('note-locked')), findsOneWidget);
  });

  testWidgets('locked: unit 1 is open in full', (tester) async {
    await open(tester, 'open', unlocked: false);
    await tester.pumpAndSettle();
    expect(find.text('open line 7'), findsOneWidget);
    expect(find.byKey(const ValueKey('note-locked')), findsNothing);
  });

  testWidgets('unlocked: every note is whole', (tester) async {
    await open(tester, 'shut', unlocked: true);
    await tester.pumpAndSettle();
    expect(find.text('shut line 7'), findsOneWidget);
    expect(find.byKey(const ValueKey('note-locked')), findsNothing);
  });
}
