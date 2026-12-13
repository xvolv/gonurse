import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../reader/reader_screen.dart';
import '../../widgets/floating_top_bar.dart';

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
      appBar: PageTopBar(title: Text(unit.title)),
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
