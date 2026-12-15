import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../access/access.dart';
import '../access/unlock_screen.dart';

import '../../data/providers.dart';
import '../../models/course.dart';
import '../../widgets/brand.dart';
import '../reader/reader_screen.dart';
import '../../widgets/floating_top_bar.dart';

/// One unit. A topic with several notes gets a heading with its notes
/// under it; a topic with one note is just that note's row, and such
/// rows next to each other share one block. Tap a row to read the note.
class UnitScreen extends ConsumerWidget {
  const UnitScreen({super.key, required this.courseId, required this.unitId});

  final String courseId;
  final String unitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(courseOpenProvider(courseId))) return const LockedCourse();
    final course = ref.watch(courseProvider(courseId));
    final unit = course?.units.where((u) => u.id == unitId).firstOrNull;
    if (course == null || unit == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    Widget row(Note note) => ListRow(
      key: ValueKey('note-${note.id}'),
      title: note.title,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReaderScreen(courseId: courseId, noteId: note.id),
        ),
      ),
    );
    return Scaffold(
      appBar: PageTopBar(title: Text(unit.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, run) in _runs(unit.topics).indexed)
                  if (run.single)
                    // One-note topics: just the note rows, no heading
                    // repeating the same name.
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 12 : 20),
                      child: ListGroup(
                        children: [
                          for (final t in run.topics) row(t.notes.single),
                        ],
                      ),
                    )
                  else ...[
                    SectionLabel(run.topics.single.title),
                    ListGroup(
                      children: [
                        for (final note in run.topics.single.notes) row(note),
                      ],
                    ),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Topics in order, with neighbouring one-note topics put together.
List<({bool single, List<Topic> topics})> _runs(List<Topic> topics) {
  final runs = <({bool single, List<Topic> topics})>[];
  for (final t in topics) {
    final single = t.notes.length == 1;
    if (single && runs.isNotEmpty && runs.last.single) {
      runs.last.topics.add(t);
    } else {
      runs.add((single: single, topics: [t]));
    }
  }
  return runs;
}
