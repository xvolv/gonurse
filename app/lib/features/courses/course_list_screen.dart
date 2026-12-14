import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config.dart';
import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../../widgets/floating_top_bar.dart';
import '../exam/exam_setup_screen.dart';
import '../exam/question.dart';
import '../my_pdfs/my_pdfs_screen.dart';
import 'course_screen.dart';

enum StudyMode { read, exam }

/// The Library tab (courses to read, and her own PDFs) or the Practice
/// tab (courses to practise).
class CourseListScreen extends ConsumerWidget {
  const CourseListScreen({super.key, required this.mode});

  final StudyMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(coursesProvider).valueOrNull ?? const [];
    final read = mode == StudyMode.read;
    final colors = Theme.of(context).colorScheme;
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionLabel('Courses'),
              for (final c in courses)
                if (!read && ref.watch(questionsProvider(c.id)).isEmpty)
                  ListCard(
                    key: ValueKey('course-${c.id}'),
                    icon: Icons.fact_check_rounded,
                    title: c.course.course,
                    subtitle: 'Questions coming soon',
                  )
                else
                  ListCard(
                    key: ValueKey('course-${c.id}'),
                    icon: read
                        ? Icons.menu_book_rounded
                        : Icons.fact_check_rounded,
                    accent: read ? colors.primary : colors.secondary,
                    title: c.course.course,
                    subtitle: read
                        ? '${count(c.course.units.length, 'unit')} · '
                              '${count(c.course.noteCount, 'note')}'
                        : count(
                            ref.watch(questionsProvider(c.id)).length,
                            'question',
                          ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => read
                            ? CourseScreen(courseId: c.id)
                            : ExamSetupScreen(courseId: c.id),
                      ),
                    ),
                  ),
              for (final MapEntry(key: id, value: name)
                  in plannedCourses.entries)
                if (!courses.any((c) => c.id == id))
                  ListCard(
                    key: ValueKey('course-$id'),
                    icon: read
                        ? Icons.menu_book_rounded
                        : Icons.fact_check_rounded,
                    title: name,
                    subtitle: read
                        ? 'Notes coming soon'
                        : 'Questions coming soon',
                  ),
            ],
          ),
        ),
      ],
    );
    if (!read) {
      return Scaffold(
        appBar: const BrandTopBar(label: 'Practice'),
        body: list,
      );
    }
    // Library: Courses and My files as two tabs.
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: const BrandTopBar(label: 'Library'),
        body: Column(
          children: [
            const DashedTabs(
              tabs: [
                (Icons.auto_stories_outlined, 'Courses'),
                (Icons.folder_copy_outlined, 'My files'),
              ],
            ),
            Expanded(child: TabBarView(children: [list, const MyPdfsList()])),
          ],
        ),
      ),
    );
  }
}

/// Two (or more) tabs across the full width, each with an outline icon,
/// split by a dashed line. The chosen tab has a red dashed underline that
/// slides with the page. Uses the surrounding [DefaultTabController].
class DashedTabs extends StatelessWidget {
  const DashedTabs({super.key, required this.tabs});

  final List<(IconData, String)> tabs;

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: AnimatedBuilder(
        animation: controller.animation!,
        builder: (context, _) {
          final at = controller.animation!.value;
          return Column(
            children: [
              IntrinsicHeight(
                child: Row(
                  children: [
                    for (final (i, (icon, label)) in tabs.indexed) ...[
                      if (i > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: CustomPaint(
                            size: const Size(1, double.infinity),
                            painter: _Dashes(
                              color: colors.outline,
                              vertical: true,
                            ),
                          ),
                        ),
                      Expanded(
                        child: _Tab(
                          key: ValueKey('library-tab-$i'),
                          icon: icon,
                          label: label,
                          active: at.round() == i,
                          onTap: () => controller.animateTo(i),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // The dashed underline under the chosen half.
              LayoutBuilder(
                builder: (context, box) {
                  final part = box.maxWidth / tabs.length;
                  return SizedBox(
                    height: 3,
                    child: Stack(
                      children: [
                        Positioned(
                          left: at * part,
                          width: part,
                          top: 0,
                          bottom: 0,
                          child: CustomPaint(
                            painter: _Dashes(
                              color: colors.primary,
                              thickness: 2.5,
                              dash: 8,
                              gap: 5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fg = active ? colors.primary : colors.onSurfaceVariant;
    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: fg),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dashed line along the long side of its box.
class _Dashes extends CustomPainter {
  _Dashes({
    required this.color,
    this.vertical = false,
    this.thickness = 1,
    this.dash = 4,
    this.gap = 4,
  });

  final Color color;
  final bool vertical;
  final double thickness;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = thickness;
    final length = vertical ? size.height : size.width;
    final mid = (vertical ? size.width : size.height) / 2;
    for (var d = 0.0; d < length; d += dash + gap) {
      final end = (d + dash).clamp(0.0, length);
      canvas.drawLine(
        vertical ? Offset(mid, d) : Offset(d, mid),
        vertical ? Offset(mid, end) : Offset(end, mid),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Dashes old) =>
      old.color != color || old.vertical != vertical;
}
