import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/brand.dart';
import '../ask/ask_action.dart';
import 'news.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String formatDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

const _green = Color(0xFF2E7D32);

/// All news, newest first, as a compact list.
class NewsScreen extends ConsumerWidget {
  const NewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(newsProvider).valueOrNull ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('News')),
      body: RefreshIndicator(
        onRefresh: () => ref.read(newsProvider.notifier).refresh(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'No news yet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              PageWidth(
                child: ListGroup(
                  children: [for (final item in items) NewsRow(item)],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One news item in a list: label and date, then the title. Tap to read.
class NewsRow extends StatelessWidget {
  const NewsRow(this.item, {super.key});

  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('news-${item.id}'),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => NewsDetailScreen(item))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        if (item.tag.isNotEmpty) item.tag.toUpperCase(),
                        formatDate(item.date),
                      ].join('  ·  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: colors.outline),
            ],
          ),
        ),
      ),
    );
  }
}

/// One news item in full, on a plain white page.
class NewsDetailScreen extends StatelessWidget {
  const NewsDetailScreen(this.item, {super.key});

  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: dark ? null : Colors.white,
      appBar: AppBar(title: const Text('News')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [PageWidth(child: NewsCard(item))],
      ),
    );
  }
}

const _gold = Color(0xFFE8B04A);

/// One news item in full: label, date, title, text, notice, buttons,
/// "What you need" and the status. Flat, square, no picture.
class NewsCard extends ConsumerWidget {
  const NewsCard(this.item, {super.key});

  final NewsItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final status = item.status;
    final details = [
      if (item.needs.isNotEmpty) ...[
        const SizedBox(height: 18),
        Row(
          children: [
            Icon(Icons.schedule, size: 22, color: colors.onSurface),
            const SizedBox(width: 10),
            const Text(
              'What you need',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final need in item.needs)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  margin: const EdgeInsets.only(top: 2),
                  color: _green,
                  child: const Icon(Icons.check, size: 16, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    need,
                    style: const TextStyle(fontSize: 16, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
      ],
      if (status != null) ...[const SizedBox(height: 10), _Status(status)],
    ];

    return Column(
      key: ValueKey('news-card-${item.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_Headline(item, onDark: false), ...details],
    );
  }
}

/// Label, date, title, summary, notice and buttons.
class _Headline extends ConsumerWidget {
  const _Headline(this.item, {required this.onDark});

  final NewsItem item;
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final text = onDark ? Colors.white : colors.onSurface;
    final soft = onDark ? Colors.white70 : colors.onSurfaceVariant;
    final gold = onDark ? _gold : colors.primary;
    final status = item.status;
    final actions = item.links.take(1).toList();
    final help = item.links.skip(1).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (item.tag.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                color: gold.withValues(alpha: 0.18),
                child: Text(
                  item.tag.toUpperCase(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: onDark ? _gold : colors.primary,
                  ),
                ),
              ),
            Text(
              formatDate(item.date),
              style: TextStyle(fontSize: 13, color: soft),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          item.title,
          style: TextStyle(
            fontSize: onDark ? 26 : 23,
            fontWeight: FontWeight.w900,
            height: 1.15,
            color: text,
          ),
        ),
        if (item.body.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            item.body,
            style: TextStyle(
              fontSize: 16,
              height: 1.55,
              color: onDark ? soft : colors.onSurface,
            ),
          ),
        ],
        if (item.notice case final notice?) ...[
          const SizedBox(height: 18),
          _Notice(notice, onDark: onDark),
        ],
        if ((status != null && status.isClosed) || actions.isNotEmpty) ...[
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (status != null && status.isClosed)
                FilledButton.icon(
                  onPressed: null,
                  style: onDark
                      ? FilledButton.styleFrom(
                          disabledBackgroundColor: Colors.white12,
                          disabledForegroundColor: Colors.white54,
                        )
                      : null,
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: Text(status.title),
                ),
              for (final link in actions)
                OutlinedButton.icon(
                  onPressed: () => _open(ref, link),
                  style: onDark
                      ? OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white60),
                        )
                      : null,
                  icon: const Icon(Icons.search, size: 18),
                  label: Text(link.label),
                ),
            ],
          ),
        ],
        if (help.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Need help?', style: TextStyle(fontSize: 14, color: soft)),
              for (final link in help)
                TextButton.icon(
                  onPressed: () => _open(ref, link),
                  style: TextButton.styleFrom(foregroundColor: text),
                  icon: Icon(_helpIcon(link.label), color: gold, size: 18),
                  label: Text(link.label),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

IconData _helpIcon(String label) {
  final l = label.toLowerCase();
  if (l.contains('telegram')) return Icons.send;
  if (l.contains('video')) return Icons.play_circle;
  return Icons.open_in_new;
}

/// "For first-time exam takers only": a gold bar on the left, as on the
/// registration page.
class _Notice extends StatelessWidget {
  const _Notice(this.notice, {required this.onDark});

  final NewsNotice notice;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final gold = onDark ? _gold : colors.secondary;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: onDark
            ? Colors.white.withValues(alpha: 0.07)
            : colors.secondaryContainer.withValues(alpha: 0.6),
        border: Border.all(color: gold.withValues(alpha: 0.5)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info, color: gold, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notice.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: onDark ? Colors.white : colors.onSurface,
                  ),
                ),
                if (notice.body.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    notice.body,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      color: onDark ? Colors.white70 : colors.onSurface,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void _open(WidgetRef ref, NewsLink link) =>
    ref.read(urlOpenerProvider)(Uri.parse(link.url));

/// "Registration is closed" with a square badge.
class _Status extends StatelessWidget {
  const _Status(this.status);

  final NewsStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = status.isClosed
        ? colors.primary
        : status.isOpen
        ? _green
        : colors.secondary;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            color: Theme.of(context).colorScheme.surface,
            child: Icon(
              status.isClosed
                  ? Icons.event_busy
                  : status.isOpen
                  ? Icons.event_available
                  : Icons.schedule,
              color: color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status.title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                if (status.detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(status.detail, style: const TextStyle(fontSize: 14)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            key: const ValueKey('news-status-badge'),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            color: color,
            child: Text(
              status.badge,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
