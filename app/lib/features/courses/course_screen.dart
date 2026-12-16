import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../access/access.dart';
import '../access/unlock_screen.dart';

import '../../data/providers.dart';
import '../../models/course.dart';
import '../../widgets/brand.dart';
import '../reader/reader_screen.dart';
import '../../widgets/floating_top_bar.dart';
import 'course_download.dart';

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
    if (!ref.watch(courseOpenProvider(widget.courseId))) {
      return const LockedCourse();
    }
    final course = ref.watch(courseProvider(widget.courseId));
    if (course == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (course.outline) return CourseDownload(title: course.course);
    final query = _search.text.trim();
    return Scaffold(
      appBar: PageTopBar(title: Text(course.course)),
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
          // Wider than tall: a low rectangle, not a square.
          mainAxisExtent: 96,
        ),
        itemCount: course.units.length,
        itemBuilder: (context, i) => _UnitCard(
          number: i + 1,
          unit: course.units[i],
          // Straight into the whole unit, where she left it if she was
          // reading it last.
          onTap: () {
            final id = UnitPage.idOf(course.units[i]);
            final last = LastPosition.read(ref.read(uiBoxProvider));
            final here =
                last?.courseId == widget.courseId && last?.noteId == id;
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ReaderScreen(
                  courseId: widget.courseId,
                  noteId: id,
                  initialOffset: here ? last!.offset : 0,
                ),
              ),
            );
          },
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
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A small plain label, no box behind it.
              Text(
                'UNIT $number',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Text(
                  unit.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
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
        fillColor: Theme.of(context).cardTheme.color,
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
          ListCard(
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
