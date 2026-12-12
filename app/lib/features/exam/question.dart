import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../models/course.dart';

/// One multiple-choice exam question.
class Question {
  final String unitId;
  final String noteId;
  final String stem;
  final List<Option> options;

  const Question({
    required this.unitId,
    required this.noteId,
    required this.stem,
    required this.options,
  });

  int get answer => options.indexWhere((o) => o.correct);
}

class Option {
  /// `a`–`d`.
  final String letter;
  final String text;
  final bool correct;

  /// Why this option is right or wrong.
  final String why;

  const Option({
    required this.letter,
    required this.text,
    required this.correct,
    required this.why,
  });

  static final _pattern = RegExp(r'^([a-d])[.)]\s*(.*?)\s*([✓✗])\s*:?\s*(.*)$');

  /// Parses `b. Hold digoxin ✓: toxicity from low potassium.`
  static Option? parse(String line) {
    final m = _pattern.firstMatch(line.trim());
    if (m == null) return null;
    return Option(letter: m[1]!, text: m[2]!, correct: m[3] == '✓', why: m[4]!);
  }
}

/// The course's questions, in course order.
///
/// For now they come from the practice questions inside the notes (the
/// `worked` sections); a separate questions file will replace this.
List<Question> questionsOf(Course course) => [
  for (final unit in course.units)
    for (final topic in unit.topics)
      for (final note in topic.notes)
        for (final s in note.sections.where((s) => s.type == 'worked'))
          ?_fromSection(unit.id, note.id, s),
];

Question? _fromSection(String unitId, String noteId, Section s) {
  if (s.lines.length < 3) return null;
  final options = [for (final l in s.lines.skip(1)) ?Option.parse(l.text)];
  if (options.length < 2 || options.where((o) => o.correct).length != 1) {
    return null;
  }
  return Question(
    unitId: unitId,
    noteId: noteId,
    stem: s.lines.first.text,
    options: options,
  );
}

final questionsProvider = Provider.family<List<Question>, String>((ref, id) {
  final course = ref.watch(courseProvider(id));
  return course == null ? const [] : questionsOf(course);
});
