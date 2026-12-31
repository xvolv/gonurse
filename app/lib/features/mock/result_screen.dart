import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/brand.dart';
import '../../widgets/floating_top_bar.dart';
import '../exam/explanation.dart';
import 'exam_data.dart';

const _right = Color(0xFF2E7D32);

/// After "Submit all and finish": the score against the pass target, the
/// score per exam domain (weakest first), and the way into the review.
class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key, required this.result, this.timeUp = false});

  final Result result;

  /// The clock ran out and the exam was submitted by itself.
  final bool timeUp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final items = itemsFor(result.keys, ref.watch(examPoolProvider));
    final score = Score(items, result.answers);
    final domains = score.perDomain.entries.toList()
      ..sort(
        (a, b) => (a.value[0] / a.value[1]).compareTo(b.value[0] / b.value[1]),
      );
    final unanswered = result.keys.length - result.answers.length;

    return Scaffold(
      appBar: PageTopBar(title: Text(result.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (timeUp)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Time is up. Your answers were submitted.',
                      style: TextStyle(color: colors.error, fontSize: 15),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  '${score.percent}%',
                  key: const ValueKey('result-percent'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 64,
                    fontWeight: FontWeight.w800,
                    color: score.passed ? _right : colors.primary,
                  ),
                ),
                Text(
                  '${score.right} of ${score.total} right'
                  '${unanswered > 0 ? ' · $unanswered not answered' : ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17),
                ),
                const SizedBox(height: 8),
                Text(
                  score.passed ? 'Above the pass line' : 'Below the pass line',
                  key: const ValueKey('result-verdict'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: score.passed ? _right : colors.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'GoNurse uses $passTarget% as a safe target. The real pass '
                  'mark is set by experts after each round of the exam.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                const SectionLabel('By exam domain, weakest first'),
                ListGroup(
                  children: [
                    for (final MapEntry(key: d, value: v) in domains)
                      _DomainRow(domain: d, right: v[0], total: v[1]),
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const ValueKey('result-review-wrong'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: const RoundedRectangleBorder(),
                  ),
                  icon: const Icon(Icons.error_outline),
                  label: Text(
                    'Review wrong and skipped (${score.total - score.right})',
                  ),
                  onPressed: score.total == score.right
                      ? null
                      : () => _review(context, items, wrongOnly: true),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const ValueKey('result-review-all'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: const RoundedRectangleBorder(),
                  ),
                  icon: const Icon(Icons.list_alt),
                  label: const Text('Review all answers'),
                  onPressed: () => _review(context, items, wrongOnly: false),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _review(
    BuildContext context,
    List<ExamItem?> items, {
    required bool wrongOnly,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ReviewScreen(
        title: wrongOnly ? 'Wrong and skipped' : 'All answers',
        items: items,
        answers: result.answers,
        wrongOnly: wrongOnly,
      ),
    ),
  );
}

class _DomainRow extends StatelessWidget {
  const _DomainRow({
    required this.domain,
    required this.right,
    required this.total,
  });

  final Domain domain;
  final int right;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pct = (right * 100 / total).round();
    final ok = pct >= passTarget;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  domain.label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '$pct%  ·  $right/$total',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: ok ? _right : colors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: right / total,
            minHeight: 6,
            color: ok ? _right : colors.primary,
            backgroundColor: colors.outlineVariant,
          ),
        ],
      ),
    );
  }
}

/// Each question with her answer, the right one, and why.
class ReviewScreen extends StatelessWidget {
  const ReviewScreen({
    super.key,
    required this.title,
    required this.items,
    required this.answers,
    required this.wrongOnly,
  });

  final String title;
  final List<ExamItem?> items;
  final Map<int, int> answers;
  final bool wrongOnly;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final shown = [
      for (final (n, item) in items.indexed)
        if (item != null && (!wrongOnly || answers[n] != item.question.answer))
          (n, item),
    ];
    return Scaffold(
      appBar: PageTopBar(title: Text(title)),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        itemCount: shown.length,
        separatorBuilder: (_, _) => const SizedBox(height: 16),
        itemBuilder: (context, i) {
          final (n, item) = shown[i];
          final chosen = answers[n];
          return Container(
            key: ValueKey('review-$n'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Question ${n + 1} · ${item.domain.label}'
                  '${chosen == null ? ' · not answered' : ''}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colors.secondary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  item.question.stem,
                  style: const TextStyle(fontSize: 16, height: 1.45),
                ),
                const SizedBox(height: 10),
                for (final (j, o) in item.question.options.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          o.correct
                              ? Icons.check_circle
                              : chosen == j
                              ? Icons.cancel
                              : Icons.circle_outlined,
                          size: 20,
                          color: o.correct
                              ? _right
                              : chosen == j
                              ? colors.error
                              : colors.outlineVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${o.letter}. ${o.text}',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: o.correct || chosen == j
                                      ? FontWeight.w700
                                      : null,
                                ),
                              ),
                              if (o.why.isNotEmpty)
                                Text(
                                  o.why,
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1.4,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                Explanation(item.question.explain),
              ],
            ),
          );
        },
      ),
    );
  }
}
