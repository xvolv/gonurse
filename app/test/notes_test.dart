import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/reader/reader_screen.dart';
import 'package:gonurse/models/course.dart';
import 'package:hive/hive.dart';

/// Every note of every course renders all its text, and no refs.
void main() {
  final courseIds =
      (jsonDecode(File('../content/version.json').readAsStringSync())
              as Map<String, dynamic>)
          .keys;

  for (final id in courseIds) {
    group(id, () {
      final course = Course.fromJson(
        jsonDecode(File('../content/${id}_notes.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      late Box uiBox;
      setUp(() async => uiBox = await Hive.openBox('ui', bytes: Uint8List(0)));
      tearDown(() => uiBox.close());

      // A unit is read as one page: every note in it shows all its text.
      for (final unit in course.units) {
        testWidgets('${unit.id}: all notes, all text shown, no refs', (
          tester,
        ) async {
          // Tall enough that much of the unit is on screen.
          tester.view.physicalSize = const Size(800, 12000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final unitPage = course.pageOf(unit);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                courseProvider.overrideWith((ref, id) => course),
                uiBoxProvider.overrideWithValue(uiBox),
              ],
              child: MaterialApp(
                home: ReaderScreen(courseId: id, noteId: unitPage.note.id),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final page = find.byKey(ValueKey(unitPage.note.id));
          for (final note in [for (final t in unit.topics) ...t.notes]) {
            expect(
              find.descendant(of: page, matching: find.text(note.title)),
              findsWidgets,
              reason: '${note.id} title',
            );
            for (final b in note.blocks) {
              for (final text in b.items.isEmpty ? [b.text] : b.items) {
                expect(
                  find.descendant(of: page, matching: find.text(text)),
                  findsWidgets,
                  reason: '${note.id} #${b.n}',
                );
              }
            }
            for (final b in note.blocks.where((b) => b.ref.isNotEmpty)) {
              expect(find.text(b.ref), findsNothing);
            }
          }
        });
      }
    });
  }
}
