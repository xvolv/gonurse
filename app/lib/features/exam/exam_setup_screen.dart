import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../access/access.dart';
import '../access/unlock_screen.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import 'question.dart';
import 'quiz_screen.dart';
import '../../widgets/floating_top_bar.dart';
import '../courses/course_download.dart';

/// Pick what the exam covers: the whole course or one unit.
class ExamSetupScreen extends ConsumerWidget {
  const ExamSetupScreen({super.key, required this.courseId});

  final String courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(courseOpenProvider(courseId))) return const LockedCourse();
    final course = ref.watch(courseProvider(courseId));
    final all = ref.watch(questionsProvider(courseId));
    final colors = Theme.of(context).colorScheme;
    if (course == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (course.outline) return CourseDownload(title: course.course);
    final unitIds = {for (final u in course.units) u.id};

    void start(String title, List<Question> questions) =>
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => QuizScreen(
              courseId: courseId,
              title: title,
              questions: questions,
            ),
          ),
        );

    return Scaffold(
      appBar: PageTopBar(title: Text(course.course)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionLabel('Full course'),
                ListCard(
                  key: const ValueKey('exam-all'),
                  icon: Icons.all_inclusive_rounded,
                  accent: colors.primary,
                  title: 'All units',
                  subtitle: '${count(all.length, 'question')}, mixed',
                  onTap: all.isEmpty
                      ? () {}
                      : () => start(course.course, [...all]..shuffle()),
                ),
                // Questions from past exit exams, not tied to a unit.
                if (all.where((q) => !unitIds.contains(q.unitId)).toList()
                    case final past when past.isNotEmpty) ...[
                  const SectionLabel('Past exit exams'),
                  ListCard(
                    key: const ValueKey('exam-past'),
                    icon: Icons.history_edu_rounded,
                    accent: colors.primary,
                    title: 'Past exam questions',
                    subtitle: '${count(past.length, 'question')}, mixed',
                    onTap: () =>
                        start('Past exam questions', [...past]..shuffle()),
                  ),
                ],
                const SectionLabel('By unit'),
                for (final unit in course.units)
                  if (all.where((q) => q.unitId == unit.id).toList()
                      case final qs when qs.isNotEmpty)
                    ListCard(
                      key: ValueKey('exam-${unit.id}'),
                      accent: colors.secondary,
                      title: unit.title,
                      subtitle: count(qs.length, 'question'),
                      onTap: () => start(unit.title, qs),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
