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
                  _TopicBlock(
                    notes: topic.notes,
                    onOpen: (note) => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            ReaderScreen(courseId: courseId, noteId: note.id),
                      ),
                    ),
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

class _TopicBlock extends StatelessWidget {
  const _TopicBlock({required this.notes, required this.onOpen});

  final List<Note> notes;
  final void Function(Note) onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? colors.surface,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, note) in notes.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                color: colors.outlineVariant,
              ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: ValueKey('note-${note.id}'),
                onTap: () => onOpen(note),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              note.title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${readingMinutes(note)} min read',
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: colors.outline),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
