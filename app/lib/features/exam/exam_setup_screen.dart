import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../access/access.dart';
import '../access/unlock_screen.dart';
import 'question.dart';
import 'quiz_screen.dart';
import '../../widgets/floating_top_bar.dart';

/// Pick what the exam covers: the whole course or one unit.
class ExamSetupScreen extends ConsumerWidget {
  const ExamSetupScreen({super.key, required this.courseId});

  final String courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final course = ref.watch(courseProvider(courseId));
    final every = ref.watch(questionsProvider(courseId));
    final unlocked = ref.watch(unlockedProvider);
    final colors = Theme.of(context).colorScheme;
    if (course == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    // Locked: only the free unit's questions.
    final all = unlocked
        ? every
        : [
            for (final q in every)
              if (q.unitId == course.freeUnitId) q,
          ];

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
                  subtitle: unlocked
                      ? '${count(all.length, 'question')}, mixed'
                      : '${count(all.length, 'free question')}, unit 1',
                  onTap: all.isEmpty
                      ? () {}
                      : () => start(course.course, [...all]..shuffle()),
                ),
                const SectionLabel('By unit'),
                for (final unit in course.units)
                  if (every.where((q) => q.unitId == unit.id).toList()
                      case final qs when qs.isNotEmpty)
                    if (unlocked || unit.id == course.freeUnitId)
                      ListCard(
                        key: ValueKey('exam-${unit.id}'),
                        accent: colors.secondary,
                        title: unit.title,
                        subtitle: count(qs.length, 'question'),
                        onTap: () => start(unit.title, qs),
                      )
                    else
                      ListCard(
                        key: ValueKey('exam-${unit.id}'),
                        accent: colors.secondary,
                        trailing: Icon(
                          Icons.lock_outline,
                          color: colors.secondary,
                        ),
                        title: unit.title,
                        subtitle: '${count(qs.length, 'question')}, locked',
                        onTap: () => openUnlock(context),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
