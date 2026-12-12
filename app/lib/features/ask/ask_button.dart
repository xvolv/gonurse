import 'package:flutter/material.dart';

import 'prompt_templates.dart';

/// App-bar button that sends the selected lines to the AI.
///
/// Greyed out until a line is selected; then shows how many. Tap sends with
/// "Explain in Amharic"; long-press picks another mode for this send only.
class AskAiButton extends StatelessWidget {
  const AskAiButton({
    super.key = const ValueKey('ask-ai'),
    required this.count,
    required this.label,
    required this.onSend,
  });

  /// Number of selected lines.
  final int count;

  /// Name of the AI it opens (ChatGPT, DeepSeek or Gemini), for screen readers.
  final String label;
  final ValueChanged<AskMode> onSend;

  bool get _enabled => count > 0;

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
    if (mode != null) onSend(mode);
  }

  @override
  Widget build(BuildContext context) {
    // Drawn in the app bar's colour (white on the red bar).
    final barColor = IconTheme.of(context).color ?? Colors.white;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      enabled: _enabled,
      label: 'Ask $label about $count selected lines',
      child: InkResponse(
        radius: 24,
        highlightShape: BoxShape.rectangle,
        onTap: _enabled ? () => onSend(AskMode.explain) : null,
        onLongPress: _enabled ? () => _chooseMode(context) : null,
        child: SizedBox.square(
          dimension: 48,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                Icons.auto_awesome,
                color: _enabled ? barColor : barColor.withAlpha(97),
              ),
              if (_enabled)
                Positioned(
                  top: 6,
                  right: 4,
                  // A square count, in brown, so it shows on the red bar.
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    color: colors.secondary,
                    alignment: Alignment.center,
                    child: Text(
                      '$count',
                      key: const ValueKey('ask-count'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: colors.onSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
