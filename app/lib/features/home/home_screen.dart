import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/providers.dart';
import '../../theme.dart';
import '../../widgets/brand.dart';
import '../courses/course_list_screen.dart';
import '../reader/reader_screen.dart';
import '../settings/settings_screen.dart';

/// The start page: Read or Take exam, plus "Continue reading".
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
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ContinueReading(list),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _BigChoice(
                              key: const ValueKey('home-read'),
                              icon: Icons.menu_book_rounded,
                              title: 'Read',
                              subtitle: 'Notes from your books',
                              color: Brand.red,
                              onTap: () => _open(
                                context,
                                const CourseListScreen(mode: StudyMode.read),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _BigChoice(
                              key: const ValueKey('home-exam'),
                              icon: Icons.quiz_rounded,
                              title: 'Take exam',
                              subtitle: 'Questions and answers',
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

/// Red banner with the logo, name and settings.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Brand.red, Brand.redDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, top + 12, 8, 28),
      child: PageWidth(
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset('assets/logo.png', width: 64, height: 64),
            ),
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
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Exit exam study',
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: FramedTile(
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
      ),
    );
  }
}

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
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: Colors.white, size: 32),
              ),
              const SizedBox(height: 28),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
