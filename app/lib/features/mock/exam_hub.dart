import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../../widgets/floating_top_bar.dart';
import '../access/access.dart';
import '../access/unlock_screen.dart';
import 'exam_data.dart';
import 'exam_screen.dart';
import 'result_screen.dart';

const fullMockQuestions = 200;

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `17 Dec 2026, 09:05`.
String _when(DateTime t) =>
    '${t.day} ${_months[t.month - 1]} ${t.year}, '
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
const shortMockQuestions = 50;

String _duration(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Starts a timed exam of [items], after asking if one is in progress.
Future<void> startExam(
  BuildContext context,
  WidgetRef ref,
  String title,
  List<ExamItem> items,
) async {
  if (ref.read(attemptProvider) != null) {
    final replace = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Start a new exam?'),
        content: const Text(
          'You have an exam in progress. Starting a new one ends it '
          'without a result.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('exam-replace'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Start new'),
          ),
        ],
      ),
    );
    if (replace != true) return;
  }
  final attempt = Attempt(
    title: title,
    keys: [for (final i in items) i.key],
    endsAt: DateTime.now().add(timeFor(items.length)),
  );
  attempt.save(ref.read(uiBoxProvider));
  ref.read(attemptProvider.notifier).state = attempt;
  if (!context.mounted) return;
  // Full screen, above the tabs, as on exam day.
  await Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute(builder: (_) => ExamScreen(attempt: attempt)));
}

/// Top of the Practice tab: the exam simulation.
class ExamHubSection extends ConsumerStatefulWidget {
  const ExamHubSection({super.key});

  @override
  ConsumerState<ExamHubSection> createState() => _ExamHubSectionState();
}

class _ExamHubSectionState extends ConsumerState<ExamHubSection> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // The "time left" of an exam in progress counts down here too.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && ref.read(attemptProvider) != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _mock(int count, String title) {
    final pool = ref.read(examPoolProvider);
    if (pool.length < count) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'The courses are still downloading. Connect to the internet '
            'and try again in a moment.',
          ),
        ),
      );
      unawaited(ref.read(coursesProvider.notifier).checkForUpdates());
      return;
    }
    startExam(context, ref, title, buildMock(pool, count));
  }

  @override
  Widget build(BuildContext context) {
    final unlocked = ref.watch(unlockedProvider);
    final attempt = ref.watch(attemptProvider);
    final papers = ref.watch(papersProvider);
    final history = ref.watch(historyProvider);
    final colors = Theme.of(context).colorScheme;
    final lock = unlocked
        ? null
        : Icon(Icons.lock_outline, color: colors.secondary);
    VoidCallback guard(VoidCallback open) =>
        unlocked ? open : () => openUnlock(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('Exam simulation'),
        if (attempt != null)
          ListCard(
            key: const ValueKey('exam-continue'),
            icon: Icons.play_circle_outline,
            accent: colors.primary,
            title: 'Continue: ${attempt.title}',
            subtitle:
                '${attempt.timeUp ? 'Time is up: open to see your result' : 'Time left ${clock(attempt.left)}'}'
                ' · ${attempt.answers.length} of ${attempt.keys.length} answered',
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute(builder: (_) => ExamScreen(attempt: attempt)),
            ),
          ),
        ListCard(
          key: const ValueKey('exam-full-mock'),
          icon: Icons.timer_outlined,
          accent: colors.primary,
          title: 'Full mock exam',
          subtitle:
              '$fullMockQuestions questions · '
              '${_duration(timeFor(fullMockQuestions))} · like the real exam',
          trailing: lock,
          onTap: guard(() => _mock(fullMockQuestions, 'Full mock exam')),
        ),
        ListCard(
          key: const ValueKey('exam-short-mock'),
          icon: Icons.timer_outlined,
          accent: colors.primary,
          title: 'Short mock exam',
          subtitle:
              '$shortMockQuestions questions · '
              '${_duration(timeFor(shortMockQuestions))}',
          trailing: lock,
          onTap: guard(() => _mock(shortMockQuestions, 'Short mock exam')),
        ),
        ListCard(
          key: const ValueKey('exam-papers'),
          icon: Icons.history_edu_outlined,
          accent: colors.primary,
          title: 'Past exam papers',
          subtitle: papers.isEmpty
              ? 'Choose a year'
              : '${count(papers.length, 'paper')} · choose a year',
          trailing: lock,
          onTap: guard(
            () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const PapersScreen())),
          ),
        ),
        if (history.isNotEmpty)
          ListCard(
            key: const ValueKey('exam-history'),
            icon: Icons.insights_outlined,
            accent: colors.secondary,
            title: 'Your results',
            subtitle: count(history.length, 'exam'),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
          ),
      ],
    );
  }
}

/// The past papers, newest first. Each can be taken as a timed exam or
/// practised with the answer after each question.
class PapersScreen extends ConsumerWidget {
  const PapersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final papers = ref.watch(papersProvider);
    return Scaffold(
      appBar: const PageTopBar(title: Text('Past exam papers')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (papers.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'The papers are still downloading. Connect to the '
                      'internet and come back in a moment.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                for (final p in papers)
                  ListCard(
                    key: ValueKey('paper-${p.title}'),
                    icon: Icons.description_outlined,
                    title: p.title,
                    subtitle:
                        '${count(p.items.length, 'question')} · '
                        '${_duration(timeFor(p.items.length))} timed',
                    onTap: () => _choose(context, ref, p),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _choose(BuildContext context, WidgetRef ref, Paper p) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(
                p.title,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ListTile(
              key: const ValueKey('paper-exam'),
              leading: const Icon(Icons.timer_outlined),
              title: const Text('Exam mode'),
              subtitle: Text(
                'Timed (${_duration(timeFor(p.items.length))}), answers at '
                'the end, like the real exam',
              ),
              onTap: () {
                Navigator.pop(sheet);
                startExam(context, ref, p.title, p.items);
              },
            ),
            ListTile(
              key: const ValueKey('paper-practice'),
              leading: const Icon(Icons.fact_check_outlined),
              title: const Text('Practice'),
              subtitle: const Text('No clock; check each answer and see why'),
              onTap: () {
                Navigator.pop(sheet);
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        ExamScreen(practiceItems: p.items, title: p.title),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

/// Finished exams, newest first.
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider);
    final pool = ref.watch(examPoolProvider);
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: const PageTopBar(title: Text('Your results')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final r in history)
                  Builder(
                    builder: (context) {
                      final s = Score(itemsFor(r.keys, pool), r.answers);
                      return ListCard(
                        title: '${r.title}  ·  ${s.percent}%',
                        subtitle:
                            '${_when(r.at)}'
                            ' · ${s.right} of ${s.total} right',
                        trailing: Icon(
                          s.passed ? Icons.check_circle : Icons.trending_up,
                          color: s.passed
                              ? const Color(0xFF2E7D32)
                              : colors.primary,
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ResultScreen(result: r),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
