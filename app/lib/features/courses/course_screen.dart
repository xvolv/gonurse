import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../models/course.dart';
import '../../widgets/brand.dart';
import '../reader/reader_screen.dart';
import 'unit_screen.dart';

/// A course: its units as cards, and a search over all its notes.
class CourseScreen extends ConsumerStatefulWidget {
  const CourseScreen({super.key, required this.courseId});

  final String courseId;

  @override
  ConsumerState<CourseScreen> createState() => _CourseScreenState();
}

class _CourseScreenState extends ConsumerState<CourseScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final course = ref.watch(courseProvider(widget.courseId));
    if (course == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final query = _search.text.trim();
    return Scaffold(
      appBar: AppBar(title: Text(course.course)),
      body: PageWidth(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: SearchField(
                controller: _search,
                onChanged: () => setState(() {}),
              ),
            ),
            Expanded(
              child: query.length >= 2
                  ? SearchResults(
                      courseId: widget.courseId,
                      course: course,
                      query: query,
                    )
                  : _units(course),
            ),
          ],
        ),
      ),
    );
  }

  Widget _units(Course course) {
    return LayoutBuilder(
      builder: (context, box) => GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: box.maxWidth > 560 ? 3 : 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          mainAxisExtent: 168,
        ),
        itemCount: course.units.length,
        itemBuilder: (context, i) => _UnitCard(
          number: i + 1,
          unit: course.units[i],
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => UnitScreen(
                courseId: widget.courseId,
                unitId: course.units[i].id,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UnitCard extends StatelessWidget {
  const _UnitCard({
    required this.number,
    required this.unit,
    required this.onTap,
  });

  final int number;
  final Unit unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey('unit-${unit.id}'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(height: 5, color: colors.primary),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: colors.primaryContainer,
                      child: Text(
                        '$number',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Text(
                        unit.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                    ),
                    Text(
                      '${unit.topics.length} topics · ${unit.noteCount} notes',
                      style: TextStyle(fontSize: 13, color: colors.secondary),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TextField(
      controller: controller,
      onChanged: (_) => onChanged(),
      style: const TextStyle(fontSize: 16),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search notes',
        prefixIcon: Icon(Icons.search, color: colors.primary),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear',
                icon: const Icon(Icons.close),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              ),
        filled: true,
        fillColor: colors.secondaryContainer.withValues(alpha: 0.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

/// Notes whose title contains [query] (2+ characters).
class SearchResults extends StatelessWidget {
  const SearchResults({
    super.key,
    required this.courseId,
    required this.course,
    required this.query,
  });

  final String courseId;
  final Course course;
  final String query;

  @override
  Widget build(BuildContext context) {
    final q = query.toLowerCase();
    final matches = [
      for (final n in course.allNotes)
        if (n.title.toLowerCase().contains(q)) n,
    ];
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    if (matches.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          'No notes match "$query"',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: muted),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        for (final note in matches)
          FramedTile(
            title: note.title,
            subtitle: note.path.join(' › '),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    ReaderScreen(courseId: courseId, noteId: note.id),
              ),
            ),
          ),
      ],
    );
  }
}
