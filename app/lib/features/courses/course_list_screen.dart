import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../exam/exam_setup_screen.dart';
import '../exam/question.dart';
import 'course_screen.dart';

enum StudyMode { read, exam }

/// The courses, for reading or for an exam.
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
        title: Text(read ? 'Read' : 'Take exam'),
        backgroundColor: read ? null : colors.secondary,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionLabel(
                  read ? 'Choose a course' : 'Exam on which course?',
                ),
                for (final c in courses)
                  FramedTile(
                    key: ValueKey('course-${c.id}'),
                    icon: read ? Icons.menu_book_rounded : Icons.quiz_rounded,
                    accent: read ? colors.primary : colors.secondary,
                    title: c.course.course,
                    subtitle: read
                        ? '${c.course.units.length} units · '
                              '${c.course.noteCount} notes'
                        : '${ref.watch(questionsProvider(c.id)).length} '
                              'questions',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => read
                            ? CourseScreen(courseId: c.id)
                            : ExamSetupScreen(courseId: c.id),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
