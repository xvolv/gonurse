import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/activity.dart';
import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../reader/marks.dart';
import '../reader/reader_screen.dart';
import '../settings/profile_button.dart';

/// What she has done: notes she read lately, notes she marked with the
/// pen, and her practice scores.
class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(coursesProvider).valueOrNull ?? const [];
    final box = ref.watch(uiBoxProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity'),
        actions: const [ProfileButton()],
      ),
      body: ValueListenableBuilder(
        valueListenable: box.listenable(),
        builder: (context, box, _) {
          final byId = {for (final c in courses) c.id: c.course};
          final read = [
            for (final e in ReadingHistory.read(box))
              if (byId[e.courseId]?.notesById[e.noteId] case final note?)
                (e, note.title, byId[e.courseId]!.course),
          ];
          final marked = [
            for (final (c, n, marks) in MarksStore.marked(box))
              if (byId[c]?.notesById[n] case final note?)
                (c, n, note.title, byId[c]!.course, marks),
          ];
          final results = QuizResults.read(box);

          void open(String courseId, String noteId) =>
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      ReaderScreen(courseId: courseId, noteId: noteId),
                ),
              );

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              PageWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionLabel('Recently read'),
                    if (read.isEmpty)
                      const _Empty('Notes you open will show here.')
                    else
                      ListGroup(
                        children: [
                          for (final (e, title, course) in read.take(10))
                            ListRow(
                              key: ValueKey('read-${e.noteId}'),
                              title: title,
                              subtitle: '$course  ·  ${whenText(e.at)}',
                              onTap: () => open(e.courseId, e.noteId),
                            ),
                        ],
                      ),
                    const SectionLabel('Marked notes'),
                    if (marked.isEmpty)
                      const _Empty(
                        'Notes you mark with the pen will show here.',
                      )
                    else
                      ListGroup(
                        children: [
                          for (final (c, n, title, course, marks) in marked)
                            ListRow(
                              key: ValueKey('marked-$n'),
                              icon: Icons.draw,
                              title: title,
                              subtitle: '$course  ·  ${count(marks, 'mark')}',
                              onTap: () => open(c, n),
                            ),
                        ],
                      ),
                    const SectionLabel('Practice results'),
                    if (results.isEmpty)
                      const _Empty('Finished practice rounds show here.')
                    else
                      ListGroup(
                        children: [
                          for (final r in results.take(10))
                            _ResultRow(
                              r,
                              course: byId[r.courseId]?.course ?? '',
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// One finished round: what, when, and the score on the right.
class _ResultRow extends StatelessWidget {
  const _ResultRow(this.result, {required this.course});

  final QuizResult result;
  final String course;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if (course.isNotEmpty) course,
                    '${result.score} of ${result.total} correct',
                    whenText(result.at),
                  ].join('  ·  '),
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${result.percent}%',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: colors.secondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 14,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}
