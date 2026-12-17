import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../data/providers.dart';
import '../exam/question.dart';

/// The exam domains of the MoH blueprint (Nursing EHPLE Information
/// Booklet 2024), with their share of the exam.
enum Domain {
  adult('Adult Health', 36.5),
  child('Child Health', 27),
  maternal('Maternal Health', 9.5),
  mental('Mental Health', 7.5),
  promotion('Health Promotion', 5.5),
  professionalism('Professionalism', 5),
  leadership('Leadership & Management', 5),
  scholar('Research (Scholar)', 4);

  const Domain(this.label, this.share);
  final String label;

  /// Percent of the exam.
  final double share;
}

const _courseDomain = {
  'medsurg': Domain.adult,
  'fundamentals': Domain.adult,
  'pharmacology': Domain.adult,
  'first_aid': Domain.adult,
  'pediatrics': Domain.child,
  'obgyn': Domain.maternal,
  'psychiatry': Domain.mental,
  'cdc': Domain.promotion,
  'community_health': Domain.promotion,
  'nutrition': Domain.promotion,
  'leadership': Domain.leadership,
  'research': Domain.scholar,
};

/// Minutes per question in the real exam (MoH Implementation Guideline:
/// "an average examinee would take one minute and a quarter").
const minutesPerQuestion = 1.25;

/// The real pass mark is set each round (Modified Angoff); results are
/// judged against this safe target.
const passTarget = 60;

/// A question with the course it belongs to.
class ExamItem {
  const ExamItem(this.courseId, this.question);
  final String courseId;
  final Question question;

  String get key => '$courseId/${question.id}';

  Domain get domain =>
      Domain.values.where((d) => d.name == question.domain).firstOrNull ??
      _courseDomain[courseId] ??
      Domain.adult;
}

/// Every question of every course on the phone, with its text (outline
/// stubs of locked courses have none and are left out).
final examPoolProvider = Provider<List<ExamItem>>((ref) {
  final courses = ref.watch(coursesProvider).valueOrNull ?? const [];
  return [
    for (final c in courses)
      for (final q in ref.watch(questionsProvider(c.id)))
        if (q.stem.isNotEmpty) ExamItem(c.id, q),
  ];
});

/// A past paper: its questions, oldest first as in the paper.
class Paper {
  const Paper(this.title, this.items);
  final String title;
  final List<ExamItem> items;

  /// The year in the title, for ordering (newest first).
  int get year =>
      int.tryParse(RegExp(r'\d{4}').firstMatch(title)?.group(0) ?? '') ?? 0;
}

final papersProvider = Provider<List<Paper>>((ref) {
  final byTitle = <String, List<ExamItem>>{};
  for (final item in ref.watch(examPoolProvider)) {
    final s = item.question.source;
    if (s.isNotEmpty) (byTitle[s] ??= []).add(item);
  }
  final papers = [
    for (final MapEntry(:key, :value) in byTitle.entries)
      Paper(key, value..sort((a, b) => a.question.id.compareTo(b.question.id))),
  ];
  return papers..sort((a, b) {
    final y = b.year.compareTo(a.year);
    return y != 0 ? y : a.title.compareTo(b.title);
  });
});

/// [count] questions drawn by the blueprint shares, shuffled.
List<ExamItem> buildMock(List<ExamItem> pool, int count, {Random? random}) {
  final rnd = random ?? Random();
  final byDomain = <Domain, List<ExamItem>>{};
  for (final i in pool) {
    (byDomain[i.domain] ??= []).add(i);
  }
  for (final list in byDomain.values) {
    list.shuffle(rnd);
  }
  // Largest-remainder rounding so the parts add up to [count].
  final raw = {for (final d in Domain.values) d: count * d.share / 100};
  final want = {for (final d in Domain.values) d: raw[d]!.floor()};
  final order = Domain.values.toList()
    ..sort((a, b) => (raw[b]! - want[b]!).compareTo(raw[a]! - want[a]!));
  var left = count - want.values.fold(0, (a, b) => a + b);
  for (final d in order) {
    if (left-- <= 0) break;
    want[d] = want[d]! + 1;
  }
  final picked = <ExamItem>[];
  for (final d in Domain.values) {
    picked.addAll((byDomain[d] ?? const []).take(want[d]!));
  }
  // A domain with too few questions: fill from the rest.
  if (picked.length < count) {
    final rest = pool.where((i) => !picked.contains(i)).toList()..shuffle(rnd);
    picked.addAll(rest.take(count - picked.length));
  }
  return picked..shuffle(rnd);
}

/// An exam being taken: saved after every answer so closing the app
/// loses nothing. The clock keeps running while the app is closed, as in
/// the real exam.
class Attempt {
  Attempt({
    required this.title,
    required this.keys,
    required this.endsAt,
    Map<int, int>? answers,
    Set<int>? flags,
    this.index = 0,
  }) : answers = answers ?? {},
       flags = flags ?? {};

  static const _key = 'exam_attempt';

  final String title;

  /// `course/questionId` of each question, in exam order.
  final List<String> keys;
  final DateTime endsAt;

  /// Question number (0-based) → chosen option.
  final Map<int, int> answers;
  final Set<int> flags;
  int index;

  Duration get left {
    final d = endsAt.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  bool get timeUp => left == Duration.zero;

  static Attempt? read(Box box) {
    final m = box.get(_key) as Map?;
    if (m == null) return null;
    return Attempt(
      title: m['title'] as String,
      keys: (m['keys'] as List).cast<String>(),
      endsAt: DateTime.fromMillisecondsSinceEpoch(m['ends'] as int),
      answers: {
        for (final MapEntry(:key, :value) in (m['answers'] as Map).entries)
          key as int: value as int,
      },
      flags: {for (final f in m['flags'] as List) f as int},
      index: m['index'] as int,
    );
  }

  void save(Box box) => box.put(_key, {
    'title': title,
    'keys': keys,
    'ends': endsAt.millisecondsSinceEpoch,
    'answers': answers,
    'flags': flags.toList(),
    'index': index,
  });

  static void clear(Box box) => box.delete(_key);
}

/// The exam in progress, if any (refreshed when one starts or ends).
final attemptProvider = StateProvider<Attempt?>(
  (ref) => Attempt.read(ref.watch(uiBoxProvider)),
);

/// A finished exam, kept for the history and the review.
class Result {
  const Result({
    required this.title,
    required this.at,
    required this.keys,
    required this.answers,
  });

  static const _key = 'exam_history';

  final String title;
  final DateTime at;
  final List<String> keys;
  final Map<int, int> answers;

  static List<Result> all(Box box) => [
    for (final m in (box.get(_key) as List? ?? const []).cast<Map>())
      Result(
        title: m['title'] as String,
        at: DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
        keys: (m['keys'] as List).cast<String>(),
        answers: {
          for (final MapEntry(:key, :value) in (m['answers'] as Map).entries)
            key as int: value as int,
        },
      ),
  ];

  /// Newest first; the last 30 are kept.
  void add(Box box) {
    final list = (box.get(_key) as List? ?? const []).toList();
    list.insert(0, {
      'title': title,
      'at': at.millisecondsSinceEpoch,
      'keys': keys,
      'answers': answers,
    });
    box.put(_key, list.take(30).toList());
  }
}

final historyProvider = StateProvider<List<Result>>(
  (ref) => Result.all(ref.watch(uiBoxProvider)),
);

/// Finds the questions of saved keys (a question removed since is skipped).
List<ExamItem?> itemsFor(List<String> keys, List<ExamItem> pool) {
  final byKey = {for (final i in pool) i.key: i};
  return [for (final k in keys) byKey[k]];
}

/// Score of a finished exam: right answers per domain and in all.
class Score {
  Score(List<ExamItem?> items, Map<int, int> answers) {
    for (final (n, item) in items.indexed) {
      if (item == null) continue;
      total++;
      final d = perDomain[item.domain] ??= [0, 0];
      d[1]++;
      if (answers[n] == item.question.answer) {
        right++;
        d[0]++;
      }
    }
  }

  int right = 0;
  int total = 0;

  /// Domain → [right, total].
  final Map<Domain, List<int>> perDomain = {};

  int get percent => total == 0 ? 0 : (right * 100 / total).round();
  bool get passed => percent >= passTarget;
}

String clock(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.inHours}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

/// The time allowed for [questions] questions, rounded up to a minute.
Duration timeFor(int questions) =>
    Duration(minutes: (questions * minutesPerQuestion).ceil());
