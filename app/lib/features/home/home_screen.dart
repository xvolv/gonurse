import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../../widgets/floating_top_bar.dart';
import '../exam/question.dart';
import '../news/news.dart';
import '../news/news_screen.dart';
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
                          trailing: _ResumeButton(list),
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
/// A small "Resume" button on the Study Notes row: opens the note she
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
      builder: (context, box, _) => _button(context, LastPosition.read(box)),
    );
  }

  Widget _button(BuildContext context, LastPosition? last) {
    if (last == null) return const SizedBox.shrink();
    final entry = courses.where((c) => c.id == last.courseId).firstOrNull;
    final note = entry?.course.notesById[last.noteId];
    if (note == null) return const SizedBox.shrink();
    void open() => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          courseId: last.courseId,
          noteId: last.noteId,
          initialOffset: last.offset,
        ),
      ),
    );
    return OutlinedButton.icon(
      key: const ValueKey('continue-reading'),
      onPressed: open,
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(0, 32),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      icon: const Icon(Icons.bookmark_outline, size: 16),
      label: Text('Resume', semanticsLabel: 'Resume ${note.title}'),
    );
  }
}
