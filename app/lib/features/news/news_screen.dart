import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import 'news.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String formatDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// All news, newest first. Opening it marks the news as seen.
class NewsScreen extends ConsumerStatefulWidget {
  const NewsScreen({super.key});

  @override
  ConsumerState<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends ConsumerState<NewsScreen> {
  @override
  void initState() {
    super.initState();
    final items = ref.read(newsProvider).valueOrNull ?? const [];
    // Which items were new is decided before marking them seen.
    _new = {
      for (final i in items)
        if (NewsSeen.isNew(ref.read(uiBoxProvider), i)) i.id,
    };
    NewsSeen.markAll(ref.read(uiBoxProvider), items);
  }

  late final Set<String> _new;

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(newsProvider).valueOrNull ?? const [];
    final colors = Theme.of(context).colorScheme;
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
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            for (final item in items)
              PageWidth(
                child: Card(
                  key: ValueKey('news-${item.id}'),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              formatDate(item.date).toUpperCase(),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1,
                                color: colors.secondary,
                              ),
                            ),
                            if (_new.contains(item.id)) ...[
                              const SizedBox(width: 10),
                              const NewTag(),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.title,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        if (item.body.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            item.body,
                            style: const TextStyle(fontSize: 16, height: 1.55),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A small square "NEW" tag in the brand red.
class NewTag extends StatelessWidget {
  const NewTag({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      color: colors.primary,
      child: Text(
        'NEW',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: colors.onPrimary,
        ),
      ),
    );
  }
}
