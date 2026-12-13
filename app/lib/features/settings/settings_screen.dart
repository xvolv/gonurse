import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/activity.dart';

import '../../data/content_repository.dart';
import '../../data/providers.dart';
import '../../data/settings.dart';
import '../ask/ai_target.dart';
import '../ask/prompt_templates.dart';
import '../reader/marks.dart';
import 'template_editor_screen.dart';

/// The Profile tab: a summary of her study, then the settings.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _checking = false;

  Future<void> _checkForUpdates() async {
    setState(() => _checking = true);
    final result = await ref.read(coursesProvider.notifier).checkForUpdates();
    if (!mounted) return;
    setState(() => _checking = false);
    final message = switch (result) {
      SyncResult.updated => 'Your notes were updated.',
      SyncResult.upToDate => 'Your notes are up to date.',
      SyncResult.offline => 'No internet. Your saved notes still work.',
    };
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final templates = ref.watch(promptTemplatesProvider);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              const _StudySummary(),
              const _Header('Appearance'),
              _ThemeRow(),

              const _Header('Ask AI'),
              _Padded(
                label: 'AI for explanations',
                child: SegmentedButton<AiTarget>(
                  segments: [
                    for (final t in AiTarget.values)
                      ButtonSegment(value: t, label: Text(t.label)),
                  ],
                  selected: {ref.watch(aiTargetProvider)},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) =>
                      ref.read(aiTargetProvider.notifier).set(s.single),
                ),
              ),
              for (final mode in AskMode.values)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  minTileHeight: 56,
                  leading: const Icon(Icons.edit_note),
                  title: Text('Prompt: ${mode.label}'),
                  subtitle: Text(
                    templates[mode] == mode.defaultTemplate
                        ? 'Default'
                        : 'Edited',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => TemplateEditorScreen(mode: mode),
                    ),
                  ),
                ),

              const _Header('Notes'),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonalIcon(
                    onPressed: _checking ? null : _checkForUpdates,
                    icon: _checking
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync),
                    label: const Text('Check for updated notes'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Text(
                  'Notes also update by themselves when the app starts '
                  'with internet.',
                  style: TextStyle(fontSize: 13, color: muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Theme  Light" with a sun/moon button that switches it.
class _ThemeRow extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = ref.watch(darkThemeProvider);
    void toggle() => ref.read(darkThemeProvider.notifier).set(!dark);
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
      minTileHeight: 60,
      title: const Text('Theme', style: TextStyle(fontSize: 16)),
      subtitle: Text(dark ? 'Dark' : 'Light'),
      onTap: toggle,
      trailing: IconButton.filledTonal(
        key: const ValueKey('theme-toggle'),
        tooltip: dark ? 'Switch to light' : 'Switch to dark',
        iconSize: 26,
        icon: Icon(dark ? Icons.dark_mode : Icons.light_mode),
        onPressed: toggle,
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 8),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

/// A label with a control under it.
class _Padded extends StatelessWidget {
  const _Padded({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 10),
        child,
      ],
    ),
  );
}

/// Notes read, notes marked, practice rounds and their average score.
class _StudySummary extends ConsumerWidget {
  const _StudySummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    return ValueListenableBuilder(
      valueListenable: ref.watch(uiBoxProvider).listenable(),
      builder: (context, box, _) {
        final read = ReadingHistory.read(box).length;
        final marked = MarksStore.marked(box).length;
        final results = QuizResults.read(box);
        final average = results.isEmpty
            ? null
            : (results.fold(0, (n, r) => n + r.percent) / results.length)
                  .round();
        Widget stat(String value, String label) => Expanded(
          child: Column(
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              ),
            ],
          ),
        );
        return Container(
          key: const ValueKey('study-summary'),
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardTheme.color,
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              stat('$read', 'notes read\nlately'),
              stat('$marked', 'notes\nmarked'),
              stat('${results.length}', 'practice\nrounds'),
              stat(average == null ? '–' : '$average%', 'average\nscore'),
            ],
          ),
        );
      },
    );
  }
}
