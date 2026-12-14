import 'package:flutter/material.dart';

/// `1 note`, `3 notes`.
String count(int n, String word) => '$n ${n == 1 ? word : '${word}s'}';

/// A flat, sharp-cornered card row: optional square icon, title,
/// subtitle and a chevron (or [trailing]).
class ListCard extends StatelessWidget {
  const ListCard({
    super.key,
    required this.title,
    this.onTap,
    this.subtitle,
    this.icon,
    this.accent,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;

  /// Colour of the icon square; the brand red by default.
  final Color? accent;
  final Widget? trailing;

  /// Null: a placeholder, shown greyed out and not tappable.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    final color = enabled ? accent ?? colors.primary : colors.outlineVariant;
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 44,
                  height: 44,
                  color: color,
                  child: Icon(icon, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        color: enabled ? null : colors.onSurfaceVariant,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (enabled)
                trailing ?? Icon(Icons.chevron_right, color: colors.outline),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small section heading in the brand brown.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
        color: Theme.of(context).colorScheme.secondary,
      ),
    ),
  );
}

/// Centres page content and keeps it readable on wide screens.
class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: child,
    ),
  );
}

/// Rows of one section in a single flat block, split by thin lines: the
/// light list style of the study notes. No numbers, no box per row.
class ListGroup extends StatelessWidget {
  const ListGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? colors.surface,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                color: colors.outlineVariant,
              ),
            child,
          ],
        ],
      ),
    );
  }
}

/// One row of a [ListGroup]: title, a quiet line under it, and an arrow.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.icon,
    this.corner,
    this.cornerAtBottom = false,
  });

  final String title;
  final String? subtitle;

  /// Optional small button in the row's top-right corner (or bottom-left
  /// with [cornerAtBottom]), away from the middle she taps to open.
  final Widget? corner;
  final bool cornerAtBottom;

  /// Optional small icon in the brand colour, left of the title.
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                corner != null && !cornerAtBottom ? 38 : 14,
                8,
                corner != null && cornerAtBottom ? 38 : 14,
              ),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: colors.primary, size: 24),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle!,
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: colors.outline),
                ],
              ),
            ),
            if (corner != null)
              Positioned(
                // Top-right, or bottom-left with cornerAtBottom.
                left: cornerAtBottom ? 8 : null,
                right: cornerAtBottom ? null : 8,
                top: cornerAtBottom ? null : 6,
                bottom: cornerAtBottom ? 6 : null,
                child: corner!,
              ),
          ],
        ),
      ),
    );
  }
}
