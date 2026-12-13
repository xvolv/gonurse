import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import 'question.dart';
import 'quiz_screen.dart';

/// Pick what the exam covers: the whole course or one unit.
class ExamSetupScreen extends ConsumerWidget {
  const ExamSetupScreen({super.key, required this.courseId});

  final String courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final course = ref.watch(courseProvider(courseId));
    final all = ref.watch(questionsProvider(courseId));
    final colors = Theme.of(context).colorScheme;
    if (course == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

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
      appBar: AppBar(
        title: Text(course.course),
        backgroundColor: colors.secondary,
        actions: const [HomeButton()],
      ),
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
