import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'news_editor.dart';

/// Everything students see under "Latest news": written here, or brought in
/// from Telegram every 6 hours. Deleted items stay under Deleted and can be
/// restored.
class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key});

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  final _stream = live(
    () => db
        .from('news')
        .stream(primaryKey: ['id'])
        .order('date', ascending: false),
  );
  bool _deleted = false;
  bool _fetching = false;

  Future<void> _fetch() async {
    setState(() => _fetching = true);
    String message;
    try {
      final res = await db.functions.invoke('news-fetch');
      final data = res.data as Map;
      message = data['error'] != null
          ? 'Failed: ${data['error']}'
          : data['added'] == 0
          ? 'Nothing new on Telegram.'
          : '${data['added']} new from Telegram.';
    } catch (e) {
      message = 'Failed: $e';
    }
    if (!mounted) return;
    setState(() => _fetching = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openNewsEditor(context, null),
        icon: const Icon(Icons.add),
        label: const Text('New'),
      ),
      body: SafeArea(
        child: StreamBuilder<List<Map<String, dynamic>>>(
          stream: _stream,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Could not load news.\n${snap.error}',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final all = snap.data!;
            final live = all.where((n) => n['deleted_at'] == null).toList()
              ..sort(_shownOrder);
            final deleted = all.where((n) => n['deleted_at'] != null).toList()
              ..sort(
                (a, b) => '${b['deleted_at']}'.compareTo('${a['deleted_at']}'),
              );
            final shown = _deleted ? deleted : live;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Row(
                  children: [
                    ChoiceChip(
                      shape: const RoundedRectangleBorder(),
                      label: Text('Live (${live.length})'),
                      selected: !_deleted,
                      onSelected: (_) => setState(() => _deleted = false),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      shape: const RoundedRectangleBorder(),
                      label: Text('Deleted (${deleted.length})'),
                      selected: _deleted,
                      onSelected: (_) => setState(() => _deleted = true),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    shape: const RoundedRectangleBorder(),
                  ),
                  onPressed: _fetching ? null : _fetch,
                  icon: const Icon(Icons.sync),
                  label: Text(
                    _fetching ? 'Fetching' : 'Fetch from Telegram now',
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _deleted
                      ? 'Students do not see these. Restore one to show it '
                            'again.'
                      : 'Students see the newest 30 here, pinned first. '
                            'Telegram is checked every 6 hours.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: Text(
                      'Nothing here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ),
                for (final n in shown) _NewsRow(n),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The order students see: pinned first, then newest.
int _shownOrder(Map<String, dynamic> a, Map<String, dynamic> b) {
  final pa = a['pinned'] == true, pb = b['pinned'] == true;
  if (pa != pb) return pa ? -1 : 1;
  return '${b['date']}'.compareTo('${a['date']}');
}

class _NewsRow extends StatelessWidget {
  const _NewsRow(this.n);

  final Map<String, dynamic> n;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final deleted = n['deleted_at'] != null;
    final pinned = n['pinned'] == true;
    final date = DateTime.tryParse('${n['date']}');
    final label = [
      if (pinned) 'PINNED',
      if ('${n['tag']}'.isNotEmpty) '${n['tag']}'.toUpperCase(),
      if (date != null) DateFormat('d MMM yyyy').format(date),
      if (n['source'] == 'telegram') 'FROM TELEGRAM',
    ].join('  ·  ');
    return Card(
      child: InkWell(
        onTap: () => openNewsEditor(context, n),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 0, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: deleted ? colors.outline : colors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${n['title']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                        color: deleted ? colors.onSurfaceVariant : null,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                shape: const RoundedRectangleBorder(),
                onSelected: (a) => _act(context, a),
                itemBuilder: (_) => [
                  if (!deleted) ...[
                    PopupMenuItem(
                      value: 'pin',
                      child: Text(pinned ? 'Unpin' : 'Pin to the top'),
                    ),
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ] else
                    const PopupMenuItem(
                      value: 'restore',
                      child: Text('Restore'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _act(BuildContext context, String action) async {
    final messenger = ScaffoldMessenger.of(context);
    if (action == 'edit') {
      openNewsEditor(context, n);
      return;
    }
    try {
      switch (action) {
        case 'pin':
          await updateNews(n['id'] as String, {'pinned': n['pinned'] != true});
        case 'delete':
          await deleteNews(n['id'] as String);
          messenger.showSnackBar(
            SnackBar(
              content: const Text('Deleted. Students no longer see it.'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () => restoreNews(n['id'] as String),
              ),
            ),
          );
        case 'restore':
          await restoreNews(n['id'] as String);
          messenger.showSnackBar(
            const SnackBar(content: Text('Restored. Students see it again.')),
          );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }
}

Future<void> updateNews(String id, Map<String, Object?> changes) => db
    .from('news')
    .update({
      ...changes,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    })
    .eq('id', id);

Future<void> deleteNews(String id) =>
    updateNews(id, {'deleted_at': DateTime.now().toUtc().toIso8601String()});

Future<void> restoreNews(String id) => updateNews(id, {'deleted_at': null});
