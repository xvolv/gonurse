import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/providers.dart';
import '../../theme.dart';
import '../../widgets/brand.dart';
import '../courses/course_list_screen.dart';
import '../news/news.dart';
import '../news/news_screen.dart';
import '../reader/reader_screen.dart';
import '../settings/settings_screen.dart';

/// The start page: Continue reading, Study Notes, Exam Practice, then News.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(coursesProvider);
    return Scaffold(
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
        data: (list) => ListView(
          padding: EdgeInsets.zero,
          children: [
            const _Header(),
            PageWidth(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ContinueReading(list),
                    const SizedBox(height: 6),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _BigChoice(
                              key: const ValueKey('home-study'),
                              icon: Icons.menu_book_rounded,
                              title: 'Study Notes',
                              subtitle: 'Your courses, unit by unit',
                              color: Brand.red,
                              onTap: () => _open(
                                context,
                                const CourseListScreen(mode: StudyMode.read),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _BigChoice(
                              key: const ValueKey('home-exam'),
                              icon: Icons.fact_check_rounded,
                              title: 'Exam Practice',
                              subtitle: 'Questions with explained answers',
                              color: Brand.brown,
                              onTap: () => _open(
                                context,
                                const CourseListScreen(mode: StudyMode.exam),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    const _LatestNews(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void _open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
}

/// Flat red band with the logo, name and settings.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      color: Brand.red,
      padding: EdgeInsets.fromLTRB(20, top + 16, 8, 24),
      child: PageWidth(
        child: Row(
          children: [
            Image.asset('assets/logo.png', width: 60, height: 60),
            const SizedBox(width: 16),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'GoNurse',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Nursing exit exam preparation',
                    style: TextStyle(color: Brand.cream, fontSize: 15),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Settings',
              color: Colors.white,
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
            ),
          ],
        ),
      ),
    );
  }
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
    return ListCard(
      key: const ValueKey('continue-reading'),
      icon: Icons.bookmark_rounded,
      title: note.title,
      subtitle: 'Continue reading · ${entry!.course.course}',
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReaderScreen(
            courseId: last.courseId,
            noteId: last.noteId,
            initialOffset: last.offset,
          ),
        ),
      ),
    );
  }
}

/// A large flat block in a brand colour, sharp corners.
class _BigChoice extends StatelessWidget {
  const _BigChoice({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Colors.white, size: 34),
              const SizedBox(height: 36),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: 14,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
