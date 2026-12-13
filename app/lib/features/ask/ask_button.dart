import 'package:flutter/material.dart';

import 'ai_target.dart';
import 'prompt_templates.dart';

/// The ChatGPT and DeepSeek logos, shown at the right just under the lines
/// she selected. Tap one to send the lines there with "Explain in
/// Amharic"; long-press one to pick another prompt (Quiz me, …).
class AskAiChoices extends StatelessWidget {
  const AskAiChoices({super.key, required this.onSend});

  final void Function(AiTarget target, AskMode mode) onSend;

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey('ask-ai'),
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final t in AiTarget.values) ...[
        if (t != AiTarget.values.first) const SizedBox(width: 8),
        _AiSquare(target: t, onSend: onSend),
      ],
    ],
  );
}

/// The logo file of each AI (transparent background).
String aiIcon(AiTarget t) => switch (t) {
  AiTarget.chatGpt => 'assets/ai/chatgpt.png',
  AiTarget.deepSeek => 'assets/ai/deepseek.png',
};

/// The ChatGPT logo is one colour: dark on light, light on dark.
Widget aiLogo(BuildContext context, AiTarget t, double size) => Image.asset(
  aiIcon(t),
  width: size,
  height: size,
  color: t == AiTarget.chatGpt ? Theme.of(context).colorScheme.onSurface : null,
);

class _AiSquare extends StatelessWidget {
  const _AiSquare({required this.target, required this.onSend});

  final AiTarget target;
  final void Function(AiTarget target, AskMode mode) onSend;

  Future<void> _chooseMode(BuildContext context) async {
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final position = RelativeRect.fromRect(
      box.localToGlobal(Offset.zero, ancestor: overlay) & box.size,
      Offset.zero & overlay.size,
    );
    final mode = await showMenu<AskMode>(
      context: context,
      position: position,
      items: [
        for (final m in AskMode.values)
          PopupMenuItem(
            value: m,
            height: 52,
            child: Text(m.label, style: const TextStyle(fontSize: 16)),
          ),
      ],
    );
    if (mode != null) onSend(target, mode);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Ask ${target.label} about the selected lines',
      excludeSemantics: true,
      child: Tooltip(
        message: target.label,
        child: Material(
          color: Theme.of(context).cardTheme.color ?? colors.surface,
          elevation: 3,
          shadowColor: Colors.black.withValues(alpha: 0.3),
          shape: RoundedRectangleBorder(
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: InkWell(
            key: ValueKey('ask-${target.name}'),
            onTap: () => onSend(target, AskMode.explain),
            onLongPress: () => _chooseMode(context),
            child: SizedBox.square(
              dimension: 44,
              child: Center(child: aiLogo(context, target, 26)),
            ),
          ),
        ),
      ),
    );
  }
}
