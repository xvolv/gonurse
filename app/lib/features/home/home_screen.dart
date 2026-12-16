import '../update/app_update.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/providers.dart';
import '../../models/course.dart';
import '../../widgets/brand.dart';
import '../../widgets/floating_top_bar.dart';
import '../access/access.dart';
import '../access/access_button.dart';
import '../exam/question.dart';
import '../news/news.dart';
import '../news/news_screen.dart';
import '../exam/quiz_screen.dart';
import '../reader/reader_screen.dart';
import '../shell/app_shell.dart';

/// The start page, in the same light list style as the study notes:
/// a floating red bar, then sections with a brown heading and white rows.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(coursesProvider);
    return Scaffold(
      appBar: const BrandTopBar(),
      body: courses.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Could not open your notes.\n$e',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (list) {
          final notes = list.fold(0, (n, c) => n + c.course.noteCount);
          final questions = list.fold(
            0,
            (n, c) => n + ref.watch(questionsProvider(c.id)).length,
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              PageWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const UpdateCard(),
                    const FreeVersionCard(),
                    const SectionLabel('Study'),
                    ListGroup(
                      children: [
                        ListRow(
                          key: const ValueKey('home-study'),
                          icon: Icons.menu_book_rounded,
                          title: 'Study Notes',
                          subtitle:
                              '${count(list.length, 'course')} · '
                              '${count(notes, 'note')}',
                          onTap: () => AppShell.select(context, AppTab.library),
                          corner: _ResumeButton(list),
                        ),
                        ListRow(
                          key: const ValueKey('home-exam'),
                          icon: Icons.fact_check_rounded,
                          title: 'Exam Practice',
                          subtitle:
                              '${count(questions, 'question')} '
                              'with explained answers',
                          onTap: () =>
                              AppShell.select(context, AppTab.practice),
                          corner: const _ResumeQuizButton(),
                          cornerAtBottom: true,
                        ),
                      ],
                    ),
                    const _LatestNews(),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// All news as short rows under a "Latest news" heading; tap one to read
/// it. The arrow on the heading closes the list to just the heading and
/// opens it again; her choice is kept.
class _LatestNews extends ConsumerWidget {
  const _LatestNews();

  static const _closedKey = 'news_closed';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(newsProvider).valueOrNull ?? const [];
    if (items.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final box = ref.watch(uiBoxProvider);
    return ValueListenableBuilder(
      valueListenable: box.listenable(keys: [_closedKey]),
      builder: (context, box, _) {
        final closed = box.get(_closedKey, defaultValue: false) as bool;
        void toggle() => box.put(_closedKey, !closed);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 8),
              child: InkWell(
                onTap: toggle,
                child: Row(
                  children: [
                    Icon(
                      Icons.campaign_outlined,
                      color: colors.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        closed
                            ? 'Latest news (${items.length})'
                            : 'Latest news',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('news-toggle'),
                      tooltip: closed ? 'Open news' : 'Close news',
                      icon: Icon(
                        closed ? Icons.expand_more : Icons.expand_less,
                        color: colors.primary,
                      ),
                      onPressed: toggle,
                    ),
                  ],
                ),
              ),
            ),
            if (!closed)
              ListGroup(children: [for (final item in items) NewsRow(item)]),
          ],
        );
      },
    );
  }
}

/// The note she was last reading, if any.
/// A small "Resume" button in the Study Notes row's top-right corner: opens the note she
/// read last, at the same place. Hidden until she has read something.
class _ResumeButton extends ConsumerWidget {
  const _ResumeButton(this.courses);

  final List<CourseEntry> courses;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final box = ref.watch(uiBoxProvider);
    // Rebuilds when she reads something else and comes back.
    return ValueListenableBuilder(
      valueListenable: box.listenable(keys: [LastPosition.key]),
      builder: (context, box, _) =>
          _button(context, ref, LastPosition.read(box)),
    );
  }

  Widget _button(BuildContext context, WidgetRef ref, LastPosition? last) {
    if (last == null) return const SizedBox.shrink();
    final entry = courses.where((c) => c.id == last.courseId).firstOrNull;
    final course = entry?.course;
    // A unit (read as one page) or, from before, one note.
    final title = course == null
        ? null
        : course.notesById[last.noteId]?.title ??
              course.units
                  .where((u) => UnitPage.idOf(u) == last.noteId)
                  .firstOrNull
                  ?.title;
    if (title == null) return const SizedBox.shrink();
    // Read before it was locked: nothing to resume.
    if (!ref.watch(courseOpenProvider(last.courseId))) {
      return const SizedBox.shrink();
    }
    void open() => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          courseId: last.courseId,
          noteId: last.noteId,
          initialOffset: last.offset,
        ),
      ),
    );
    return _ResumeChip(
      key: const ValueKey('continue-reading'),
      onPressed: open,
      semantics: 'Resume $title',
    );
  }
}

/// A small "Resume" button in the Exam Practice row's bottom-left corner:
/// back to the quiz she left, at the same question. Hidden when there is
/// none.
class _ResumeQuizButton extends ConsumerWidget {
  const _ResumeQuizButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final box = ref.watch(uiBoxProvider);
    return ValueListenableBuilder(
      valueListenable: box.listenable(keys: [LastQuiz.key]),
      builder: (context, box, _) {
        final last = LastQuiz.read(box);
        if (last == null || !ref.watch(courseOpenProvider(last.courseId))) {
          return const SizedBox.shrink();
        }
        final byId = {
          for (final q in ref.watch(questionsProvider(last.courseId))) q.id: q,
        };
        final questions = [for (final id in last.questionIds) ?byId[id]];
        // Questions changed in an update: nothing to resume.
        if (questions.length != last.questionIds.length ||
            last.index >= questions.length) {
          return const SizedBox.shrink();
        }
        return _ResumeChip(
          key: const ValueKey('resume-quiz'),
          semantics: 'Resume ${last.title} quiz',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => QuizScreen(
                courseId: last.courseId,
                title: last.title,
                questions: questions,
                startIndex: last.index,
                startScore: last.score,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The small borderless "Resume >" button used on both Study rows.
class _ResumeChip extends StatelessWidget {
  const _ResumeChip({
    super.key,
    required this.onPressed,
    required this.semantics,
  });

  final VoidCallback onPressed;
  final String semantics;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.only(left: 8, right: 2),
      minimumSize: const Size(0, 26),
      textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Resume', semanticsLabel: semantics),
        const Icon(Icons.chevron_right, size: 18),
      ],
    ),
  );
}
