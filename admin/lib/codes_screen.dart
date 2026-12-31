import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';

/// Free access codes: one code for several people. Share it (Telegram); each
/// person types it on the Unlock screen and their phone unlocks at once.
/// Their phones then show under Students as free access.
class CodesScreen extends StatefulWidget {
  const CodesScreen({super.key});

  @override
  State<CodesScreen> createState() => _CodesScreenState();
}

class _CodesScreenState extends State<CodesScreen> {
  late Future<List<Map>> _codes = _load();

  Future<List<Map>> _load() async {
    final res = await adminCall('codes', {});
    return [for (final c in res['codes'] as List? ?? []) c as Map];
  }

  void _reload() => setState(() => _codes = _load());

  /// The message to paste into Telegram.
  static String message(String code) =>
      'GoNurse free access code: $code\n\n'
      'Open GoNurse, tap Unlock, scroll down to "Free access code", type '
      '$code and tap Use code.';

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: message(code)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copied. Paste it in Telegram.')),
    );
  }

  Future<void> _create() async {
    final made = await showDialog<String>(
      context: context,
      builder: (_) => const _NewCode(),
    );
    if (made == null) return;
    _reload();
    await _copy(made);
  }

  Future<void> _revoke(Map c) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Stop ${c['code']}?'),
        content: const Text(
          'Nobody new can use it. Phones already unlocked with it stay '
          'unlocked; take one back under Students.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Stop code'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await adminAction('code_revoke', {'code': c['code']});
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('code-new'),
        icon: const Icon(Icons.add),
        label: const Text('New code'),
        onPressed: _create,
      ),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: FutureBuilder<List<Map>>(
          future: _codes,
          builder: (context, snap) {
            if (snap.hasError) {
              return ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Could not load: ${snap.error}'),
                  ),
                ],
              );
            }
            final codes = snap.data;
            if (codes == null) {
              return const Center(child: CircularProgressIndicator());
            }
            if (codes.isEmpty) {
              return ListView(
                children: const [
                  Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No codes yet. Tap New code, choose how many people '
                      'may use it, and paste the copied message in your '
                      'Telegram group or channel.',
                      style: TextStyle(fontSize: 16, height: 1.5),
                    ),
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: codes.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final c = codes[i];
                final code = c['code'] as String;
                final uses = c['uses'] as int;
                final max = c['max_uses'] as int;
                final stopped = c['revoked'] == true;
                final full = uses >= max;
                final note = c['note'] as String?;
                return ListTile(
                  key: ValueKey('code-$code'),
                  title: Text(
                    code,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2,
                      color: stopped || full ? colors.outline : null,
                      decoration: stopped ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  subtitle: Text(
                    [
                      '$uses of $max used',
                      if (stopped) 'stopped' else if (full) 'used up',
                      ?note,
                    ].join(' · '),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Copy message',
                        icon: const Icon(Icons.copy),
                        onPressed: () => _copy(code),
                      ),
                      if (!stopped && !full)
                        IconButton(
                          tooltip: 'Stop code',
                          icon: const Icon(Icons.block),
                          onPressed: () => _revoke(c),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// How many people, and a note for yourself. Pops with the new code.
class _NewCode extends StatefulWidget {
  const _NewCode();

  @override
  State<_NewCode> createState() => _NewCodeState();
}

class _NewCodeState extends State<_NewCode> {
  final _uses = TextEditingController(text: '10');
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _uses.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _make() async {
    final uses = int.tryParse(_uses.text.trim());
    if (uses == null || uses < 1 || uses > 1000) {
      setState(() => _error = 'Between 1 and 1000 people');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await adminCall('code_create', {
        'uses': uses,
        'note': _note.text.trim(),
      });
      if (mounted) Navigator.pop(context, res['code'] as String);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New free access code'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('code-uses'),
          controller: _uses,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'How many people can use it',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('code-note'),
          controller: _note,
          decoration: const InputDecoration(
            labelText: 'Note for you (optional)',
            hintText: 'e.g. Telegram testers',
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('code-make'),
        onPressed: _busy ? null : _make,
        child: Text(_busy ? 'Making...' : 'Make code'),
      ),
    ],
  );
}
