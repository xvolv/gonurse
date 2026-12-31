import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../exam/explanation.dart';
import 'exam_data.dart';
import 'result_screen.dart';

// The exam screen looks like the real one (the Moodle quiz the national
// exam runs on), so nothing on exam day is new. These are Moodle's colours.
const _moodleBlue = Color(0xFF0F6CBF);
const _infoFill = Color(0xFFF8F9FA);
const _questionFill = Color(0xFFE7F3F5);
const _line = Color(0xFFDEE2E6);
const _right = Color(0xFF2E7D32);

/// Takes an exam question by question, Moodle style.
///
/// Timed: the clock runs from [Attempt.endsAt], answers are shown only
/// after "Submit all and finish", and the attempt is saved after every
/// change. Practice ([attempt] null, [practiceItems] given): no clock, and
/// "Check" shows whether the answer is right and why.
class ExamScreen extends ConsumerStatefulWidget {
  const ExamScreen({super.key, this.attempt, this.practiceItems, this.title});

  final Attempt? attempt;
  final List<ExamItem>? practiceItems;
  final String? title;

  @override
  ConsumerState<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends ConsumerState<ExamScreen> {
  Timer? _tick;
  late final Attempt? _attempt = widget.attempt;
  late final List<ExamItem?> _items;
  late final String _title;

  // Practice keeps its answers here (nothing is saved).
  final Map<int, int> _practiceAnswers = {};
  final Set<int> _practiceFlags = {};
  final Set<int> _checked = {};
  int _practiceIndex = 0;
  bool _summary = false;
  bool _submitting = false;

  bool get _timed => _attempt != null;
  Map<int, int> get _answers => _attempt?.answers ?? _practiceAnswers;
  Set<int> get _flags => _attempt?.flags ?? _practiceFlags;
  int get _index => _attempt?.index ?? _practiceIndex;
  set _index(int i) {
    if (_attempt != null) {
      _attempt.index = i;
    } else {
      _practiceIndex = i;
    }
  }

  @override
  void initState() {
    super.initState();
    if (_attempt != null) {
      _items = itemsFor(_attempt.keys, ref.read(examPoolProvider));
      _title = _attempt.title;
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_attempt.timeUp) {
          _submit(auto: true);
        } else {
          setState(() {});
        }
      });
      if (_attempt.timeUp) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _submit(auto: true),
        );
      }
    } else {
      _items = widget.practiceItems!;
      _title = widget.title ?? 'Practice';
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _save() {
    final a = _attempt;
    if (a != null) a.save(ref.read(uiBoxProvider));
  }

  void _go(int i) {
    setState(() {
      _summary = false;
      _index = i.clamp(0, _items.length - 1);
    });
    _save();
  }

  void _choose(int option) {
    if (_checked.contains(_index)) return;
    setState(() => _answers[_index] = option);
    _save();
  }

  void _toggleFlag() {
    setState(() {
      if (!_flags.remove(_index)) _flags.add(_index);
    });
    _save();
  }

  Future<void> _submit({bool auto = false}) async {
    final a = _attempt;
    if (a == null || _submitting) return;
    _submitting = true;
    _tick?.cancel();
    final box = ref.read(uiBoxProvider);
    final result = Result(
      title: a.title,
      at: DateTime.now(),
      keys: a.keys,
      answers: Map.of(a.answers),
    );
    result.add(box);
    Attempt.clear(box);
    ref.read(attemptProvider.notifier).state = null;
    ref.read(historyProvider.notifier).state = Result.all(box);
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ResultScreen(result: result, timeUp: auto),
      ),
    );
  }

  Future<void> _confirmSubmit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Submit all your answers and finish?'),
        content: const Text(
          'Once you submit, you will no longer be able to change your '
          'answers for this attempt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('exam-submit-confirm'),
            style: FilledButton.styleFrom(backgroundColor: _moodleBlue),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Submit all and finish'),
          ),
        ],
      ),
    );
    if (ok == true) await _submit();
  }

  Future<void> _leave() async {
    // Timed: the attempt is saved and the clock keeps running.
    if (_timed) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Leave the exam?'),
          content: const Text(
            'Your answers are saved and you can come back from Practice. '
            'The clock keeps running, as in the real exam.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Stay'),
            ),
            TextButton(
              key: const ValueKey('exam-leave'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Leave'),
            ),
          ],
        ),
      );
      if (leave != true) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _openNavigation() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(),
      builder: (context) => _Navigation(
        count: _items.length,
        current: _index,
        answered: _answers.keys.toSet(),
        flags: _flags,
        onTap: (i) {
          Navigator.pop(context);
          _go(i);
        },
        onFinish: _timed
            ? () {
                Navigator.pop(context);
                setState(() => _summary = true);
              }
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          // Plain, like the exam site's header.
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          surfaceTintColor: Colors.transparent,
          shape: Border(
            bottom: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          title: Text(
            _title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          leading: IconButton(
            tooltip: 'Leave',
            icon: const Icon(Icons.close),
            onPressed: _leave,
          ),
          actions: [
            IconButton(
              key: const ValueKey('exam-navigation'),
              tooltip: 'Quiz navigation',
              onPressed: _openNavigation,
              icon: const Icon(Icons.grid_view),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(child: _summary ? _buildSummary() : _buildQuestion()),
      ),
    );
  }

  Widget _timeLeft() => Align(
    alignment: Alignment.centerRight,
    child: Container(
      key: const ValueKey('exam-time-left'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        border: Border.all(
          color: _attempt!.left.inMinutes < 5
              ? Colors.red
              : const Color(0xFFCA3120),
        ),
      ),
      child: Text(
        'Time left ${clock(_attempt.left)}',
        style: const TextStyle(fontSize: 16),
      ),
    ),
  );

  Widget _buildQuestion() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final n = _index;
    final item = _items[n];
    final chosen = _answers[n];
    final checked = _checked.contains(n);
    final last = n == _items.length - 1;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              if (_timed) ...[_timeLeft(), const SizedBox(height: 12)],
              // Moodle's info box: number, state, mark, flag.
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                decoration: BoxDecoration(
                  color: dark ? colors.surfaceContainer : _infoFill,
                  border: Border.all(
                    color: dark ? colors.outlineVariant : _line,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(
                            text: 'Question ',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(
                            text: '${n + 1}',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      checked
                          ? (chosen == item?.question.answer
                                ? 'Correct'
                                : 'Incorrect')
                          : chosen == null
                          ? 'Not yet answered'
                          : 'Answer saved',
                      key: const ValueKey('exam-state'),
                    ),
                    const SizedBox(height: 6),
                    const Text('Marked out of 1.00'),
                    TextButton.icon(
                      key: const ValueKey('exam-flag'),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: _moodleBlue,
                      ),
                      onPressed: _toggleFlag,
                      icon: Icon(
                        _flags.contains(n) ? Icons.flag : Icons.outlined_flag,
                        color: _flags.contains(n) ? Colors.red : null,
                        size: 20,
                      ),
                      label: Text(
                        _flags.contains(n) ? 'Remove flag' : 'Flag question',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (item == null)
                const Text('This question was removed from GoNurse.')
              else
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                  color: dark ? colors.surfaceContainerHigh : _questionFill,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.question.stem,
                        key: const ValueKey('exam-stem'),
                        style: const TextStyle(fontSize: 17, height: 1.5),
                      ),
                      const SizedBox(height: 14),
                      for (final (i, o) in item.question.options.indexed) ...[
                        InkWell(
                          key: ValueKey('exam-option-$i'),
                          onTap: () => _choose(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  chosen == i
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_unchecked,
                                  size: 22,
                                  color: chosen == i
                                      ? _moodleBlue
                                      : Colors.grey,
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 24,
                                  child: Text(
                                    '${o.letter}.',
                                    style: const TextStyle(fontSize: 16),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    o.text,
                                    style: TextStyle(
                                      fontSize: 16,
                                      height: 1.4,
                                      color: checked && o.correct
                                          ? _right
                                          : null,
                                      fontWeight: checked && o.correct
                                          ? FontWeight.w700
                                          : null,
                                    ),
                                  ),
                                ),
                                if (checked && o.correct)
                                  const Icon(Icons.check, color: _right),
                                if (checked && chosen == i && !o.correct)
                                  const Icon(Icons.close, color: Colors.red),
                              ],
                            ),
                          ),
                        ),
                        if (checked && o.why.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(56, 0, 0, 8),
                            child: Text(
                              o.why,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.4,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                      if (checked) Explanation(item.question.explain),
                      if (!_timed && !checked)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: OutlinedButton(
                            key: const ValueKey('exam-check'),
                            style: OutlinedButton.styleFrom(
                              shape: const RoundedRectangleBorder(),
                            ),
                            onPressed: chosen == null
                                ? null
                                : () => setState(() => _checked.add(n)),
                            child: const Text('Check'),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: n == 0
                    ? const SizedBox()
                    : FilledButton(
                        key: const ValueKey('exam-previous'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFCED4DA),
                          foregroundColor: Colors.black87,
                          shape: const RoundedRectangleBorder(),
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: () => _go(n - 1),
                        child: const Text('Previous page'),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('exam-next'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _moodleBlue,
                    shape: const RoundedRectangleBorder(),
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: last
                      ? (_timed
                            ? () => setState(() => _summary = true)
                            : () => Navigator.of(context).pop())
                      : () => _go(n + 1),
                  child: Text(
                    last
                        ? (_timed ? 'Finish attempt ...' : 'Done')
                        : 'Next page',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Moodle's "Summary of attempt": every question and its state.
  Widget _buildSummary() {
    final colors = Theme.of(context).colorScheme;
    final unanswered = _items.length - _answers.length;
    return Column(
      children: [
        Expanded(
          child: ListView(
            key: const ValueKey('exam-summary'),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              _timeLeft(),
              const SizedBox(height: 12),
              const Text(
                'Summary of attempt',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                unanswered == 0
                    ? 'All questions answered.'
                    : '$unanswered not yet answered, ${_flags.length} flagged.',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < _items.length; i++)
                      InkWell(
                        onTap: () => _go(i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            border: i == 0
                                ? null
                                : Border(
                                    top: BorderSide(
                                      color: colors.outlineVariant,
                                    ),
                                  ),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 48,
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (_flags.contains(i))
                                const Padding(
                                  padding: EdgeInsets.only(right: 6),
                                  child: Icon(
                                    Icons.flag,
                                    color: Colors.red,
                                    size: 18,
                                  ),
                                ),
                              Text(
                                _answers.containsKey(i)
                                    ? 'Answer saved'
                                    : 'Not yet answered',
                                style: TextStyle(
                                  color: _answers.containsKey(i)
                                      ? null
                                      : colors.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('exam-return'),
                  style: OutlinedButton.styleFrom(
                    shape: const RoundedRectangleBorder(),
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () => setState(() => _summary = false),
                  child: const Text('Return to attempt'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('exam-submit'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _moodleBlue,
                    shape: const RoundedRectangleBorder(),
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: _confirmSubmit,
                  child: const Text('Submit all and finish'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Moodle's "Quiz navigation": a numbered box per question. Answered boxes
/// are shaded, flagged ones carry a red corner, the current one is outlined.
class _Navigation extends StatelessWidget {
  const _Navigation({
    required this.count,
    required this.current,
    required this.answered,
    required this.flags,
    required this.onTap,
    this.onFinish,
  });

  final int count;
  final int current;
  final Set<int> answered;
  final Set<int> flags;
  final ValueChanged<int> onTap;
  final VoidCallback? onFinish;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Quiz navigation',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '${answered.length} of $count answered · ${flags.length} flagged',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: GridView.builder(
                  key: const ValueKey('exam-grid'),
                  shrinkWrap: true,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 52,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                  ),
                  itemCount: count,
                  itemBuilder: (context, i) => InkWell(
                    key: ValueKey('exam-nav-$i'),
                    onTap: () => onTap(i),
                    child: Stack(
                      children: [
                        Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: answered.contains(i)
                                ? colors.surfaceContainerHighest
                                : null,
                            border: Border.all(
                              color: i == current
                                  ? _moodleBlue
                                  : colors.outline,
                              width: i == current ? 2.5 : 1,
                            ),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (flags.contains(i))
                          const Positioned(
                            top: 0,
                            right: 0,
                            child: Icon(
                              Icons.flag,
                              size: 14,
                              color: Colors.red,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (onFinish != null)
                TextButton(
                  key: const ValueKey('exam-finish'),
                  style: TextButton.styleFrom(foregroundColor: _moodleBlue),
                  onPressed: onFinish,
                  child: const Text('Finish attempt ...'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
