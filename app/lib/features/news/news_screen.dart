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

/// All news, newest first.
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
              ),
            for (final item in items)
              PageWidth(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: NewsCard(item),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The deep panel behind the headline, like the registration page.
const _night = Color(0xFF2B1A14);
const _gold = Color(0xFFE8B04A);

/// One news item, laid out like the exit-exam registration page:
/// a dark panel with label, title, summary, notice and actions, then a
/// light panel with "What you need" and the status. Flat and square.
class NewsCard extends ConsumerWidget {
  const NewsCard(this.item, {super.key});

  final NewsItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final status = item.status;
    final actions = item.links.take(1).toList();
    final help = item.links.skip(1).toList();
    return Column(
      key: ValueKey('news-${item.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: _night,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
          child: Column(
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
                      color: _gold.withValues(alpha: 0.18),
                      child: Text(
                        item.tag.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: _gold,
                        ),
                      ),
                    ),
                  Text(
                    formatDate(item.date),
                    style: const TextStyle(fontSize: 13, color: Colors.white60),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                item.title,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                  color: Colors.white,
                ),
              ),
              if (item.body.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  item.body,
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.5,
                    color: Colors.white70,
                  ),
                ),
              ],
              if (item.notice case final notice?) ...[
                const SizedBox(height: 18),
                _Notice(notice),
              ],
              if (status != null || actions.isNotEmpty) ...[
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (status != null && status.isClosed)
                      FilledButton.icon(
                        onPressed: null,
                        style: FilledButton.styleFrom(
                          disabledBackgroundColor: Colors.white12,
                          disabledForegroundColor: Colors.white54,
                        ),
                        icon: const Icon(Icons.lock_outline, size: 18),
                        label: Text(status.title),
                      ),
                    for (final link in actions)
                      OutlinedButton.icon(
                        onPressed: () => _open(ref, link),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white60),
                        ),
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
                    const Text(
                      'Need help?',
                      style: TextStyle(fontSize: 14, color: Colors.white60),
                    ),
                    for (final link in help)
                      TextButton.icon(
                        onPressed: () => _open(ref, link),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                        ),
                        icon: Icon(
                          _helpIcon(link.label),
                          color: _gold,
                          size: 18,
                        ),
                        label: Text(link.label),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (item.needs.isNotEmpty || status != null)
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color ?? colors.surface,
              border: Border(
                left: BorderSide(color: colors.outlineVariant),
                right: BorderSide(color: colors.outlineVariant),
                bottom: BorderSide(color: colors.outlineVariant),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.needs.isNotEmpty) ...[
                  Row(
                    children: [
                      Icon(Icons.schedule, size: 22, color: colors.onSurface),
                      const SizedBox(width: 10),
                      const Text(
                        'What you need',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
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
                            child: const Icon(
                              Icons.check,
                              size: 16,
                              color: Colors.white,
                            ),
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
                if (status != null) ...[
                  if (item.needs.isNotEmpty) const SizedBox(height: 8),
                  _Status(status),
                ],
              ],
            ),
          ),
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
  const _Notice(this.notice);

  final NewsNotice notice;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        border: const Border(left: BorderSide(color: _gold, width: 4)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info, color: _gold, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notice.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                if (notice.body.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    notice.body,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      color: Colors.white70,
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
