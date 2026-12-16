import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/ref_parser.dart';
import 'package:gonurse/models/course.dart';

Course load(String id) => Course.fromJson(
  jsonDecode(File('../content/${id}_notes.json').readAsStringSync())
      as Map<String, dynamic>,
);

void main() {
  final courseIds =
      (jsonDecode(File('../content/version.json').readAsStringSync())
              as Map<String, dynamic>)
          .keys
          .toList();

  test('version.json lists the courses, each with a notes file', () {
    expect(courseIds.take(3), ['pharmacology', 'medsurg', 'obgyn']);
    for (final id in courseIds) {
      expect(File('../content/${id}_notes.json').existsSync(), isTrue);
    }
  });

  test('course names', () {
    expect(load('pharmacology').course, 'Pharmacology');
    expect(load('medsurg').course, 'Medical-Surgical Nursing');
    expect(load('obgyn').course, 'Obstetrics & Gynecology Nursing');
  });

  for (final id in courseIds) {
    group(id, () {
      final course = load(id);
      final unitIds = {for (final u in course.units) u.id};

      test('has units and notes; note IDs are unique', () {
        expect(course.units, isNotEmpty);
        expect(course.noteCount, greaterThan(0));
        final ids = course.allNotes.map((n) => n.id).toList();
        expect(ids.toSet().length, ids.length);
      });

      test('every note has text to read', () {
        for (final note in course.allNotes) {
          expect(note.readable, isNotEmpty, reason: note.id);
          for (final b in note.blocks) {
            expect(
              b.plainText.trim(),
              isNotEmpty,
              reason: '${note.id} #${b.n}',
            );
            if (b.type == BlockType.bullets || b.type == BlockType.steps) {
              expect(b.items, isNotEmpty, reason: '${note.id} #${b.n}');
            }
          }
        }
      });

      test('every link resolves to a note', () {
        for (final note in course.allNotes) {
          for (final link in note.links) {
            expect(course.notesById, contains(link), reason: note.id);
          }
        }
      });

      test('every ref names a known source and a page in range', () {
        for (final note in course.allNotes) {
          for (final b in note.blocks.where((b) => b.ref.isNotEmpty)) {
            final refs = parseRefs(b.ref, course.sources.keys);
            expect(refs, isNotEmpty, reason: '${note.id}: ${b.ref}');
            for (final r in refs) {
              final source = course.sources[r.sourceKey]!;
              expect(
                r.page,
                inInclusiveRange(1, source.pages),
                reason: '${note.id}: ${b.ref}',
              );
            }
          }
        }
      });

      test(
        'questions: unique IDs, a known unit and note, one right answer',
        () {
          final ids = course.questions.map((q) => q.id).toList();
          expect(ids.toSet().length, ids.length);
          for (final q in course.questions) {
            // Past exam questions are not tied to a unit.
            expect({...unitIds, 'past-exam'}, contains(q.unitId), reason: q.id);
            if (q.noteId.isNotEmpty) {
              expect(course.notesById, contains(q.noteId), reason: q.id);
            }
            expect(q.stem, isNotEmpty);
            expect(q.options.length, inInclusiveRange(3, 5), reason: q.id);
            expect(
              q.options.where((o) => o.correct),
              hasLength(1),
              reason: q.id,
            );
            expect(q.options.every((o) => o.text.isNotEmpty), isTrue);
          }
        },
      );
    });
  }

  test('slide sources map to PDF file names; "slides" counts as slides', () {
    final pharm = load('pharmacology');
    expect(pharm.sources['Gen slide']!.pdfFile, 'general pharmacology-1.pdf');
    expect(pharm.sources['CVS p.']!.pdfFile, 'CVS pharmacology (1).pdf');
    final medsurg = load('medsurg');
    expect(medsurg.sources['Burns slide']!.isSlide, isTrue); // kind "slides"
    expect(medsurg.sources['Mal p.']!.isSlide, isFalse); // kind "book"
  });

  test('blocks: types, numbering from 1, plain text for the AI', () {
    final note = Note.fromJson(const {
      'id': 'x',
      'title': 'X',
      'blocks': [
        {'type': 'h', 'text': 'Uses'},
        {'type': 'p', 'text': 'Para.', 'ref': 'CVS p.96'},
        {
          'type': 'list',
          'items': ['One', 'Two'],
        },
        {
          'type': 'steps',
          'items': ['First', 'Then'],
        },
        {'type': 'key', 'text': 'Remember this.'},
        {'type': 'future-type', 'text': 'Shown as a paragraph.'},
      ],
    });
    expect([for (final b in note.blocks) b.n], [1, 2, 3, 4, 5, 6]);
    expect(
      [for (final b in note.blocks) b.type],
      [
        BlockType.heading,
        BlockType.paragraph,
        BlockType.bullets,
        BlockType.steps,
        BlockType.remember,
        BlockType.paragraph,
      ],
    );
    expect(note.readable.map((b) => b.n), [2, 3, 4, 5, 6]);
    expect(note.blocks[2].plainText, '• One\n• Two');
    expect(note.blocks[3].plainText, '1) First\n2) Then');
  });

  test('a question: options lettered in order, the right one known', () {
    final q = Question.fromJson(const {
      'id': 'q1',
      'unit': 'u',
      'stem': 'Which?',
      'options': [
        {'text': 'A', 'why': 'no'},
        {'text': 'B', 'correct': true, 'why': 'yes'},
        {'text': 'C'},
        {'text': 'D'},
      ],
    });
    expect(q.options.map((o) => o.letter), ['a', 'b', 'c', 'd']);
    expect(q.answer, 1);
    expect(q.noteId, '');
    expect(q.options[2].why, '');
  });
}
