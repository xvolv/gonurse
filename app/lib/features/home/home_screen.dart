import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../courses/course_list_screen.dart';
import '../exam/question.dart';
import '../my_pdfs/my_pdfs_screen.dart';
import '../news/news.dart';
import '../news/news_screen.dart';
import '../reader/reader_screen.dart';
import '../settings/settings_screen.dart';

/// The start page, in the same light list style as the study notes:
/// a red bar, then sections with a brown heading and white rows.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(coursesProvider);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Image.asset('assets/logo.png', width: 32, height: 32),
            const SizedBox(width: 12),
            const Text('GoNurse'),
          ],
        ),
        actions: [
          IconButton(
            key: const ValueKey('my-pdfs'),
            tooltip: 'My PDFs',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => _open(context, const MyPdfsScreen()),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _open(context, const SettingsScreen()),
          ),
        ],
      ),
      body: courses.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Could not open your notes.\n$e',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (list) {
          final notes = list.fold(0, (n, c) => n + c.course.noteCount);
          final questions = list.fold(
            0,
            (n, c) => n + ref.watch(questionsProvider(c.id)).length,
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              PageWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ContinueReading(list),
                    const SectionLabel('Study'),
                    ListGroup(
                      children: [
                        ListRow(
                          key: const ValueKey('home-study'),
                          icon: Icons.menu_book_rounded,
                          title: 'Study Notes',
                          subtitle:
                              '${count(list.length, 'course')} · '
                              '${count(notes, 'note')}',
                          onTap: () => _open(
                            context,
                            const CourseListScreen(mode: StudyMode.read),
                          ),
                        ),
                        ListRow(
                          key: const ValueKey('home-exam'),
                          icon: Icons.fact_check_rounded,
                          title: 'Exam Practice',
                          subtitle:
                              '${count(questions, 'question')} '
                              'with explained answers',
                          onTap: () => _open(
                            context,
                            const CourseListScreen(mode: StudyMode.exam),
                          ),
                        ),
                      ],
                    ),
                    const _LatestNews(),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static void _open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
}

/// The latest news, in full, with a link to all news.
class _LatestNews extends ConsumerWidget {
  const _LatestNews();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(newsProvider).valueOrNull ?? const [];
    if (items.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: SectionLabel('News')),
            if (items.length > 1)
              TextButton(
                key: const ValueKey('all-news'),
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const NewsScreen())),
                child: Text(
                  'All news (${items.length})',
                  style: TextStyle(color: colors.primary),
                ),
              ),
          ],
        ),
        NewsCard(items.first),
      ],
    );
  }
}

/// The note she was last reading, if any.
class _ContinueReading extends ConsumerWidget {
  const _ContinueReading(this.courses);

  final List<CourseEntry> courses;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final box = ref.watch(uiBoxProvider);
    // Rebuilds when she reads something else and comes back.
    return ValueListenableBuilder(
      valueListenable: box.listenable(keys: [LastPosition.key]),
      builder: (context, box, _) => _tile(context, LastPosition.read(box)),
    );
  }

  Widget _tile(BuildContext context, LastPosition? last) {
    if (last == null) return const SizedBox.shrink();
    final entry = courses.where((c) => c.id == last.courseId).firstOrNull;
    final note = entry?.course.notesById[last.noteId];
    if (note == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('Continue reading'),
        ListGroup(
          children: [
            ListRow(
              key: const ValueKey('continue-reading'),
              icon: Icons.bookmark_rounded,
              title: note.title,
              subtitle: entry!.course.course,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ReaderScreen(
                    courseId: last.courseId,
                    noteId: last.noteId,
                    initialOffset: last.offset,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
