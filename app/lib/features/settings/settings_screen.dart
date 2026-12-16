import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/content_repository.dart';
import '../../data/providers.dart';
import '../../data/settings.dart';
import '../access/access.dart';
import '../access/unlock_screen.dart';
import '../ask/ai_target.dart';
import '../ask/prompt_templates.dart';
import '../../widgets/brand.dart';
import 'template_editor_screen.dart';
import '../../widgets/floating_top_bar.dart';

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
    final target = ref.watch(aiTargetProvider);
    final unlocked = ref.watch(unlockedProvider);

    return Scaffold(
      appBar: PageTopBar(
        title: const Text('Settings'),
        actions: [
          // Check for updated notes, in the corner.
          IconButton(
            key: const ValueKey('check-updates'),
            tooltip: 'Check for updates',
            onPressed: _checking ? null : _checkForUpdates,
            icon: _checking
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionLabel('GoNurse'),
                _Section(
                  children: [
                    ListTile(
                      key: const ValueKey('settings-unlock'),
                      contentPadding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
                      minTileHeight: 60,
                      leading: unlocked
                          ? const Icon(Icons.verified, color: verifiedBlue)
                          : const Icon(Icons.lock_outline),
                      title: Text(unlocked ? 'Unlocked' : 'Unlock GoNurse'),
                      subtitle: Text(
                        unlocked
                            ? 'Every note and question is open'
                            : 'Preview only. Unlock every note and question',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openUnlock(context),
                    ),
                    const _PhoneIdRow(),
                  ],
                ),

                const SectionLabel('Appearance'),
                _Section(children: [_ThemeRow()]),

                const SectionLabel('Ask AI'),
                _Section(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          for (final t in AiTarget.values) ...[
                            if (t != AiTarget.values.first)
                              const SizedBox(width: 12),
                            Expanded(
                              child: _AiChoice(
                                target: t,
                                selected: t == target,
                                onTap: () =>
                                    ref.read(aiTargetProvider.notifier).set(t),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),

                const SectionLabel('Prompts'),
                _Section(
                  children: [
                    for (final mode in AskMode.values)
                      ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
                        minTileHeight: 56,
                        leading: const Icon(Icons.edit_note),
                        title: Text(mode.label),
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
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One settings group: a flat white box with thin lines between rows.
class _Section extends StatelessWidget {
  const _Section({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListGroup(children: children);
}

/// The ChatGPT or DeepSeek logo, tap to choose it. The chosen one has a
/// red frame and a tick.
class _AiChoice extends StatelessWidget {
  const _AiChoice({
    required this.target,
    required this.selected,
    required this.onTap,
  });

  final AiTarget target;
  final bool selected;
  final VoidCallback onTap;

  static String _icon(AiTarget t) => switch (t) {
    AiTarget.chatGpt => 'assets/ai/chatgpt.png',
    AiTarget.deepSeek => 'assets/ai/deepseek.png',
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: target.label,
      excludeSemantics: true,
      child: Tooltip(
        message: target.label,
        child: Material(
          color: selected ? colors.primaryContainer : Colors.transparent,
          shape: RoundedRectangleBorder(
            side: BorderSide(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            key: ValueKey('ai-${target.name}'),
            onTap: onTap,
            child: SizedBox(
              height: 84,
              child: Stack(
                children: [
                  Center(
                    child: Image.asset(_icon(target), width: 48, height: 48),
                  ),
                  if (selected)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Icon(
                        Icons.check_circle,
                        size: 20,
                        color: colors.primary,
                      ),
                    ),
                ],
              ),
            ),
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
      contentPadding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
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

/// This phone's ID, the one place it is shown: the admin needs it to give
/// free access or move a student to a new phone. One tap copies it.
class _PhoneIdRow extends ConsumerWidget {
  const _PhoneIdRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(deviceCodeProvider);
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      key: const ValueKey('settings-phone-id'),
      contentPadding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
      minTileHeight: 60,
      leading: const Icon(Icons.smartphone_outlined),
      title: const Text('Phone ID'),
      subtitle: Text(
        id,
        key: const ValueKey('device-code'),
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.5,
          color: colors.onSurface,
        ),
      ),
      trailing: Icon(Icons.copy, color: colors.primary),
      onTap: () {
        Clipboard.setData(ClipboardData(text: id));
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('Phone ID copied')));
      },
    );
  }
}
