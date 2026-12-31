import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../data/providers.dart';

import '../reader/reader_screen.dart';
import 'explanation.dart';
import 'question.dart';
import '../../widgets/brand.dart';
import '../../widgets/floating_top_bar.dart';

const _right = Color(0xFF2E7D32);

/// The quiz she was last in: which questions, where she was, her score.
class LastQuiz {
  static const key = 'last_quiz';

  final String courseId;
  final String title;
  final List<String> questionIds;
  final int index;
  final int score;

  const LastQuiz(
    this.courseId,
    this.title,
    this.questionIds,
    this.index,
    this.score,
  );

  static LastQuiz? read(Box box) {
    final m = box.get(key) as Map?;
    if (m == null) return null;
    return LastQuiz(
      m['course'] as String,
      m['title'] as String,
      (m['ids'] as List).cast<String>(),
      m['index'] as int,
      m['score'] as int,
    );
  }

  void save(Box box) => box.put(key, {
    'course': courseId,
    'title': title,
    'ids': questionIds,
    'index': index,
    'score': score,
  });

  static void clear(Box box) => box.delete(key);
}

/// One question at a time. Tap an answer to see whether it is right and
/// why each option is right or wrong; then go to the next question.
class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({
    super.key,
    required this.courseId,
    required this.title,
    required this.questions,
    this.startIndex = 0,
    this.startScore = 0,
  });

  final String courseId;
  final String title;
  final List<Question> questions;

  /// Where to start when resuming from Home.
  final int startIndex;
  final int startScore;

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  late int _index = widget.startIndex.clamp(0, widget.questions.length);
  late int _score = widget.startScore;

  @override
  void initState() {
    super.initState();
    _remember();
  }

  /// Saved at the start of each question, so Resume on Home comes back here.
  /// A finished quiz is forgotten.
  void _remember() {
    final box = ref.read(uiBoxProvider);
    if (_done) {
      LastQuiz.clear(box);
    } else {
      LastQuiz(
        widget.courseId,
        widget.title,
        [for (final q in widget.questions) q.id],
        _index,
        _score,
      ).save(box);
    }
  }

  /// The option she chose for the current question, or null.
  int? _chosen;

  bool get _done => _index >= widget.questions.length;

  void _choose(int i) {
    if (_chosen != null) return;
    setState(() {
      _chosen = i;
      if (widget.questions[_index].options[i].correct) _score++;
    });
  }

  void _next() {
    setState(() {
      _index++;
      _chosen = null;
    });
    _remember();
  }

  void _restart() {
    setState(() {
      _index = 0;
      _score = 0;
      _chosen = null;
    });
    _remember();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final total = widget.questions.length;
    return Scaffold(
      appBar: PageTopBar(
        title: Text(widget.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (!_done)
            Padding(
              padding: const EdgeInsets.only(right: 20),
              child: Center(
                child: Text(
                  '${_index + 1} / $total',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: total == 0 ? 1 : _index / total,
            minHeight: 4,
            color: colors.primary,
            backgroundColor: colors.primaryContainer,
          ),
        ),
      ),
      body: _done ? _result(colors, total) : _question(colors),
    );
  }

  Widget _question(ColorScheme colors) {
    final q = widget.questions[_index];
    final answered = _chosen != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
      children: [
        PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                color: colors.secondaryContainer,
                child: Text(
                  q.stem,
                  key: const ValueKey('question-stem'),
                  style: const TextStyle(fontSize: 18, height: 1.45),
                ),
              ),
              const SizedBox(height: 16),
              for (final (i, o) in q.options.indexed)
                _OptionTile(
                  key: ValueKey('option-${o.letter}'),
                  option: o,
                  state: !answered
                      ? _OptionState.open
                      : o.correct
                      ? _OptionState.right
                      : i == _chosen
                      ? _OptionState.wrong
                      : _OptionState.other,
                  onTap: () => _choose(i),
                ),
              if (answered) ...[
                Explanation(q.explain),
                const SizedBox(height: 8),
                Row(
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.menu_book_rounded),
                      label: const Text('Read the note'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ReaderScreen(
                            courseId: widget.courseId,
                            noteId: q.noteId,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    FilledButton(
                      key: const ValueKey('next-question'),
                      onPressed: _next,
                      child: Text(
                        _index + 1 < widget.questions.length
                            ? 'Next'
                            : 'See result',
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _result(ColorScheme colors, int total) {
    final percent = total == 0 ? 0 : (_score * 100 / total).round();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The score as large red figures, no box behind it.
              Text(
                '$percent%',
                style: TextStyle(
                  fontSize: 56,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '$_score of $total correct',
                key: const ValueKey('quiz-score'),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 28),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: _restart,
                child: const Text('Try again'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _OptionState { open, right, wrong, other }

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    super.key,
    required this.option,
    required this.state,
    required this.onTap,
  });

  final Option option;
  final _OptionState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (border, fill, icon) = switch (state) {
      _OptionState.open => (colors.outlineVariant, null, null),
      _OptionState.right => (
        _right,
        _right.withValues(alpha: 0.08),
        Icons.check,
      ),
      _OptionState.wrong => (
        colors.error,
        colors.error.withValues(alpha: 0.08),
        Icons.close,
      ),
      _OptionState.other => (colors.outlineVariant, null, null),
    };
    final showWhy = state != _OptionState.open && option.why.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: fill ?? Theme.of(context).cardTheme.color,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: border,
            width: state == _OptionState.open ? 1 : 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: state == _OptionState.open ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The letter, or a right/wrong mark, as plain text.
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Center(
                    child: icon == null
                        ? Text(
                            option.letter.toUpperCase(),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: colors.secondary,
                            ),
                          )
                        : Icon(icon, size: 22, color: border),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.text,
                        style: const TextStyle(fontSize: 17, height: 1.4),
                      ),
                      if (showWhy) ...[
                        const SizedBox(height: 6),
                        Text(
                          option.why,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.4,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
