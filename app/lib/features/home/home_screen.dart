import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../../widgets/ecg_line.dart';
import '../../widgets/floating_top_bar.dart';
import '../exam/question.dart';
import '../news/news.dart';
import '../news/news_screen.dart';
import '../reader/reader_screen.dart';
import '../settings/profile_button.dart';
import '../shell/app_shell.dart';

/// The start page, in the same light list style as the study notes:
/// a floating red bar, then sections with a brown heading and white rows.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(coursesProvider);
    return Scaffold(
      appBar: FloatingTopBar(
        title: Row(
          children: [
            ClipOval(
              child: Image.asset(
                'assets/logo.png',
                width: 40,
                height: 40,
                fit: BoxFit.cover,
                semanticLabel: 'GoNurse',
              ),
            ),
            // A white heartbeat line between the logo and Profile.
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: EcgLine(color: Colors.white.withValues(alpha: 0.85)),
              ),
            ),
          ],
        ),
        actions: const [ProfileButton()],
      ),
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
                    _ContinueReading(list),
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
class _ContinueReading extends ConsumerWidget {
  const _ContinueReading(this.courses);

  final List<CourseEntry> courses;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final box = ref.watch(uiBoxProvider);
    // Rebuilds when she reads something else and comes back.
    return ValueListenableBuilder(
      valueListenable: box.listenable(keys: [LastPosition.key]),
      builder: (context, box, _) => _tile(context, LastPosition.read(box)),
    );
  }

  Widget _tile(BuildContext context, LastPosition? last) {
    if (last == null) return const SizedBox.shrink();
    final entry = courses.where((c) => c.id == last.courseId).firstOrNull;
    final note = entry?.course.notesById[last.noteId];
    if (note == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    void open() => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          courseId: last.courseId,
          noteId: last.noteId,
          initialOffset: last.offset,
        ),
      ),
    );
    // Not a section like Study: one tinted panel she can pick up from.
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Material(
        color: colors.primaryContainer,
        child: InkWell(
          key: const ValueKey('continue-reading'),
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.bookmark_rounded,
                            size: 16,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'CONTINUE READING',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                              color: colors.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        note.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          entry!.course.course,
                          ?note.path.firstOrNull,
                        ].join('  ·  '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.onPrimaryContainer.withValues(
                            alpha: 0.75,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: open,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Continue'),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward, size: 18),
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
