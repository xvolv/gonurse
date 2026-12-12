import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../reader/reader_screen.dart';

/// One unit: each topic as a heading with its notes listed under it.
/// Nothing expands; tap a note to read it.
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
    final colors = Theme.of(context).colorScheme;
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
                  for (final (i, note) in topic.notes.indexed)
                    FramedTile(
                      key: ValueKey('note-${note.id}'),
                      title: note.title,
                      accent: colors.secondary,
                      trailing: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: colors.outline,
                        ),
                      ),
                      onTap: () => Navigator.of(context).push(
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
