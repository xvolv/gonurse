import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config.dart';
import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../exam/exam_setup_screen.dart';
import '../exam/question.dart';
import '../my_pdfs/my_pdfs_screen.dart';
import '../settings/profile_button.dart';
import 'course_screen.dart';

enum StudyMode { read, exam }

/// The Library tab (courses to read, and her own PDFs) or the Practice
/// tab (courses to practise).
class CourseListScreen extends ConsumerWidget {
  const CourseListScreen({super.key, required this.mode});

  final StudyMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(coursesProvider).valueOrNull ?? const [];
    final read = mode == StudyMode.read;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(read ? 'Library' : 'Practice'),
        backgroundColor: read ? null : colors.secondary,
        actions: const [ProfileButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (read) ...[
                  const SectionLabel('My files'),
                  ListCard(
                    key: const ValueKey('my-pdfs'),
                    icon: Icons.picture_as_pdf_outlined,
                    accent: colors.secondary,
                    title: 'My PDFs',
                    subtitle: 'Course files you added',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const MyPdfsScreen()),
                    ),
                  ),
                ],
                const SectionLabel('Courses'),
                for (final c in courses)
                  if (!read && ref.watch(questionsProvider(c.id)).isEmpty)
                    ListCard(
                      key: ValueKey('course-${c.id}'),
                      icon: Icons.fact_check_rounded,
                      title: c.course.course,
                      subtitle: 'Questions coming soon',
                    )
                  else
                    ListCard(
                      key: ValueKey('course-${c.id}'),
                      icon: read
                          ? Icons.menu_book_rounded
                          : Icons.fact_check_rounded,
                      accent: read ? colors.primary : colors.secondary,
                      title: c.course.course,
                      subtitle: read
                          ? '${count(c.course.units.length, 'unit')} · '
                                '${count(c.course.noteCount, 'note')}'
                          : count(
                              ref.watch(questionsProvider(c.id)).length,
                              'question',
                            ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => read
                              ? CourseScreen(courseId: c.id)
                              : ExamSetupScreen(courseId: c.id),
                        ),
                      ),
                    ),
                for (final MapEntry(key: id, value: name)
                    in plannedCourses.entries)
                  if (!courses.any((c) => c.id == id))
                    ListCard(
                      key: ValueKey('course-$id'),
                      icon: read
                          ? Icons.menu_book_rounded
                          : Icons.fact_check_rounded,
                      title: name,
                      subtitle: read
                          ? 'Notes coming soon'
                          : 'Questions coming soon',
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
