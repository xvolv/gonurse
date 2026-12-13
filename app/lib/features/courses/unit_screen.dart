import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../models/course.dart';
import '../../widgets/brand.dart';
import '../reader/reader_screen.dart';

/// Minutes to read a note at a slow, careful pace (150 words a minute).
int readingMinutes(Note note) {
  var words = 0;
  for (final b in note.blocks) {
    words += b.text.split(RegExp(r'\s+')).length;
    for (final item in b.items) {
      words += item.split(RegExp(r'\s+')).length;
    }
  }
  return (words / 150).ceil().clamp(1, 99);
}

/// One unit: each topic is one flat block, its notes are rows inside it,
/// separated by thin lines. Tap a row to read the note.
class UnitScreen extends ConsumerWidget {
  const UnitScreen({super.key, required this.courseId, required this.unitId});

  final String courseId;
  final String unitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final course = ref.watch(courseProvider(courseId));
    final unit = course?.units.where((u) => u.id == unitId).firstOrNull;
    if (course == null || unit == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(title: Text(unit.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final topic in unit.topics) ...[
                  SectionLabel(topic.title),
                  ListGroup(
                    children: [
                      for (final note in topic.notes)
                        ListRow(
                          key: ValueKey('note-${note.id}'),
                          title: note.title,
                          subtitle: '${readingMinutes(note)} min read',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ReaderScreen(
                                courseId: courseId,
                                noteId: note.id,
                              ),
                            ),
                          ),
                        ),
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
