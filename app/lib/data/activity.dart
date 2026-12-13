import 'package:hive/hive.dart';

/// A note she opened, newest first in [ReadingHistory].
class ReadEntry {
  final String courseId;
  final String noteId;
  final DateTime at;

  const ReadEntry(this.courseId, this.noteId, this.at);
}

/// The notes she opened lately, kept in the UI box (newest first, one
/// entry per note).
abstract final class ReadingHistory {
  static const key = 'reading_history';
  static const max = 30;

  static List<ReadEntry> read(Box box) => [
    for (final m in (box.get(key) as List?) ?? const [])
      if (m is Map)
        ReadEntry(
          m['course'] as String,
          m['note'] as String,
          DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
        ),
  ];

  static void add(Box box, String courseId, String noteId, {DateTime? at}) {
    final now = at ?? DateTime.now();
    final kept = [
      for (final e in read(box))
        if (e.courseId != courseId || e.noteId != noteId) e,
    ].take(max - 1);
    box.put(key, [
      _map(ReadEntry(courseId, noteId, now)),
      for (final e in kept) _map(e),
    ]);
  }

  static Map _map(ReadEntry e) => {
    'course': e.courseId,
    'note': e.noteId,
    'at': e.at.millisecondsSinceEpoch,
  };
}

/// One finished practice round.
class QuizResult {
  final String courseId;
  final String title;
  final int score;
  final int total;
  final DateTime at;

  const QuizResult(this.courseId, this.title, this.score, this.total, this.at);

  int get percent => total == 0 ? 0 : (score * 100 / total).round();
}

/// Finished practice rounds, newest first.
abstract final class QuizResults {
  static const key = 'quiz_results';
  static const max = 50;

  static List<QuizResult> read(Box box) => [
    for (final m in (box.get(key) as List?) ?? const [])
      if (m is Map)
        QuizResult(
          m['course'] as String,
          m['title'] as String,
          m['score'] as int,
          m['total'] as int,
          DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
        ),
  ];

  static void add(Box box, QuizResult r) => box.put(key, [
    {
      'course': r.courseId,
      'title': r.title,
      'score': r.score,
      'total': r.total,
      'at': r.at.millisecondsSinceEpoch,
    },
    ...((box.get(key) as List?) ?? const []).take(max - 1),
  ]);
}

/// "Today", "Yesterday", "3 days ago", or the date.
String whenText(DateTime at, {DateTime? now}) {
  final today = _day(now ?? DateTime.now());
  final days = today.difference(_day(at)).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 7) return '$days days ago';
  return '${at.day}/${at.month}/${at.year}';
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
