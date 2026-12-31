import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';

/// Free access codes, each good for one phone. Make a batch, copy them, send
/// one to each person (Telegram). They type it at the top of the Unlock
/// screen and are in at once. A used code shows who used it, and can lock
/// that phone again (or unlock it back).
class CodesScreen extends StatefulWidget {
  const CodesScreen({super.key});

  @override
  State<CodesScreen> createState() => _CodesScreenState();
}

class _Code {
  final String code;
  final bool stopped;
  final String? note;

  /// The free access this code gave, if it was used.
  final Map? payment;

  _Code(Map c, this.payment)
    : code = c['code'] as String,
      stopped = c['revoked'] == true,
      note = c['note'] as String?;

  bool get used => payment != null;
  bool get locked => payment != null && payment!['status'] != 'approved';
}

class _CodesScreenState extends State<CodesScreen> {
  late Future<List<_Code>> _codes = _load();

  Future<List<_Code>> _load() async {
    final res = await adminCall('codes', {});
    // Newest use of each code.
    final byCode = <String, Map>{};
    for (final p in res['used'] as List? ?? []) {
      byCode.putIfAbsent((p as Map)['access_code'] as String, () => p);
    }
    return [
      for (final c in res['codes'] as List? ?? [])
        _Code(c as Map, byCode[c['code']]),
    ];
  }

  void _reload() => setState(() => _codes = _load());

  void _say(String text) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(text)));

  /// The message for one person.
  static String message(String code) =>
      'Your GoNurse free access code: $code\n'
      'Open GoNurse, tap any locked course, type the code at the top and '
      'tap Use code. It works on one phone only.';

  Future<void> _copy(String text, String done) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) _say(done);
  }

  Future<void> _create() async {
    final made = await showDialog<List<String>>(
      context: context,
      builder: (_) => const _NewCodes(),
    );
    if (made == null) return;
    _reload();
    await _copy(
      made.join('\n'),
      '${made.length} codes made and copied. Send one to each person.',
    );
  }

  Future<bool> _sure(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) _say(done);
      _reload();
    } catch (e) {
      if (mounted) _say('$e');
    }
  }

  Future<void> _stop(_Code c) async {
    if (!await _sure(
      'Cancel ${c.code}?',
      'Nobody will be able to use this code.',
      'Cancel code',
    )) {
      return;
    }
    await _run(
      () => adminAction('code_revoke', {'code': c.code}),
      'Code cancelled.',
    );
  }

  Future<void> _lock(_Code c) async {
    final who = c.payment!['name'];
    if (!await _sure(
      'Lock $who?',
      'Their phone locks again the next time it goes online.',
      'Lock',
    )) {
      return;
    }
    await _run(
      () => adminAction('reject', {'id': c.payment!['id']}),
      'Locked.',
    );
  }

  Future<void> _unlock(_Code c) => _run(
    () => adminAction('approve', {'id': c.payment!['id']}),
    'Unlocked again.',
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('code-new'),
        icon: const Icon(Icons.add),
        label: const Text('Make codes'),
        onPressed: _create,
      ),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: FutureBuilder<List<_Code>>(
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
                      'No codes yet. Tap Make codes and choose how many. '
                      'Each code unlocks one phone. They are copied for you; '
                      'send one to each person.',
                      style: TextStyle(fontSize: 16, height: 1.5),
                    ),
                  ),
                ],
              );
            }
            final unused = [
              for (final c in codes)
                if (!c.used && !c.stopped) c.code,
            ];
            return ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                if (unused.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: OutlinedButton.icon(
                      key: const ValueKey('code-copy-unused'),
                      style: OutlinedButton.styleFrom(
                        shape: const RoundedRectangleBorder(),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Icon(Icons.copy),
                      label: Text('Copy ${unused.length} unused codes'),
                      onPressed: () =>
                          _copy(unused.join('\n'), 'Unused codes copied.'),
                    ),
                  ),
                for (final c in codes) ...[
                  _row(c, colors),
                  const Divider(height: 1),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _row(_Code c, ColorScheme colors) {
    final p = c.payment;
    final String state;
    if (p != null) {
      final who = [
        p['name'],
        if ((p['phone'] as String? ?? '').isNotEmpty) p['phone'],
      ].join(', ');
      state = c.locked ? 'Used by $who · locked' : 'Used by $who';
    } else if (c.stopped) {
      state = 'Cancelled';
    } else {
      state = 'Not used yet';
    }
    final faded = c.stopped || c.locked;
    return ListTile(
      key: ValueKey('code-${c.code}'),
      title: Text(
        c.code,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: 2,
          color: faded ? colors.outline : null,
          decoration: c.stopped ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: Text([state, ?c.note].join(' · ')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!c.used && !c.stopped) ...[
            IconButton(
              tooltip: 'Copy message',
              icon: const Icon(Icons.copy),
              onPressed: () =>
                  _copy(message(c.code), 'Copied. Paste it in Telegram.'),
            ),
            IconButton(
              tooltip: 'Cancel code',
              icon: const Icon(Icons.block),
              onPressed: () => _stop(c),
            ),
          ],
          if (c.used && !c.locked)
            TextButton(onPressed: () => _lock(c), child: const Text('Lock')),
          if (c.locked)
            TextButton(
              onPressed: () => _unlock(c),
              child: const Text('Unlock'),
            ),
        ],
      ),
    );
  }
}

/// How many codes, and a note for yourself. Pops with the new codes.
class _NewCodes extends StatefulWidget {
  const _NewCodes();

  @override
  State<_NewCodes> createState() => _NewCodesState();
}

class _NewCodesState extends State<_NewCodes> {
  final _count = TextEditingController(text: '10');
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _count.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _make() async {
    final count = int.tryParse(_count.text.trim());
    if (count == null || count < 1 || count > 200) {
      setState(() => _error = 'Between 1 and 200 codes');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await adminCall('code_create', {
        'count': count,
        'note': _note.text.trim(),
      });
      if (mounted) {
        Navigator.pop(context, [
          for (final c in res['codes'] as List) c as String,
        ]);
      }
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
    title: const Text('Make free access codes'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Each code unlocks one phone.'),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('code-count'),
          controller: _count,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'How many codes'),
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
        child: Text(_busy ? 'Making...' : 'Make codes'),
      ),
    ],
  );
}
