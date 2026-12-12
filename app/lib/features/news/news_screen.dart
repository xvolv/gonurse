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

/// One news item: label, title, summary, status, checklist, notice and
/// links. Flat and square.
class NewsCard extends ConsumerWidget {
  const NewsCard(this.item, {super.key});

  final NewsItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      key: ValueKey('news-${item.id}'),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        border: Border.all(color: colors.outlineVariant),
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (item.tag.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  color: colors.secondary,
                  child: Text(
                    item.tag.toUpperCase(),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: colors.onSecondary,
                    ),
                  ),
                ),
              Text(
                formatDate(item.date),
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            item.title,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          if (item.body.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(item.body, style: const TextStyle(fontSize: 16, height: 1.5)),
          ],
          if (item.status case final status?) ...[
            const SizedBox(height: 16),
            _Status(status),
          ],
          if (item.needs.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text(
              'What you need',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final need in item.needs)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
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
                    const SizedBox(width: 10),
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
          if (item.notice case final notice?) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              color: dark
                  ? colors.secondaryContainer
                  : colors.secondaryContainer.withValues(alpha: 0.7),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info, color: colors.secondary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          notice.title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (notice.body.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            notice.body,
                            style: const TextStyle(fontSize: 15, height: 1.45),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (item.links.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final (i, link) in item.links.indexed)
                  if (i == 0)
                    FilledButton(
                      onPressed: () => _open(ref, link),
                      child: Text(link.label),
                    )
                  else
                    OutlinedButton(
                      onPressed: () => _open(ref, link),
                      child: Text(link.label),
                    ),
              ],
            ),
          ],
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
      color: color.withValues(alpha: 0.09),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            color: color,
            child: Icon(
              status.isClosed
                  ? Icons.event_busy
                  : status.isOpen
                  ? Icons.event_available
                  : Icons.schedule,
              color: Colors.white,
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
