import 'package:flutter/material.dart';

import '../../widgets/brand.dart';
import '../reader/reader_screen.dart';
import 'question.dart';

const _right = Color(0xFF2E7D32);

/// One question at a time. Tap an answer to see whether it is right and
/// why each option is right or wrong; then go to the next question.
class QuizScreen extends StatefulWidget {
  const QuizScreen({
    super.key,
    required this.courseId,
    required this.title,
    required this.questions,
  });

  final String courseId;
  final String title;
  final List<Question> questions;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  int _index = 0;
  int _score = 0;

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

  void _next() => setState(() {
    _index++;
    _chosen = null;
  });

  void _restart() => setState(() {
    _index = 0;
    _score = 0;
    _chosen = null;
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final total = widget.questions.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, overflow: TextOverflow.ellipsis),
        backgroundColor: colors.secondary,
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
            backgroundColor: Colors.white24,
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
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(16),
                  border: Border(
                    left: BorderSide(color: colors.secondary, width: 5),
                  ),
                ),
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
              Container(
                width: 150,
                height: 150,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.primary, width: 8),
                ),
                child: Text(
                  '$percent%',
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                    color: colors.primary,
                  ),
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
        Icons.check_circle_rounded,
      ),
      _OptionState.wrong => (
        colors.error,
        colors.error.withValues(alpha: 0.08),
        Icons.cancel_rounded,
      ),
      _OptionState.other => (colors.outlineVariant, null, null),
    };
    final showWhy = state != _OptionState.open && option.why.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: fill ?? Theme.of(context).cardTheme.color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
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
                CircleAvatar(
                  radius: 15,
                  backgroundColor: icon == null
                      ? colors.secondaryContainer
                      : border,
                  child: icon == null
                      ? Text(
                          option.letter.toUpperCase(),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.onSecondaryContainer,
                          ),
                        )
                      : Icon(icon, size: 20, color: Colors.white),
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
