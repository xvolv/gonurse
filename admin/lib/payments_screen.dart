import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';

const _filters = {
  'waiting': 'Waiting',
  'approved': 'Approved',
  'rejected': 'Rejected',
  'all': 'All',
};

/// Every student payment, live. Waiting (pending or review) first.
class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key});

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  String _filter = 'waiting';
  String _search = '';

  final _stream = live(
    () => db
        .from('payments')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false),
  );

  bool _shows(Map p) {
    final status = p['status'] as String;
    final ok = switch (_filter) {
      'waiting' => status == 'pending' || status == 'review',
      'all' => true,
      _ => status == _filter,
    };
    if (!ok) return false;
    if (_search.isEmpty) return true;
    final q = _search.toLowerCase();
    return [
      p['name'],
      p['phone'],
      p['tx_id'],
      p['device_code'],
    ].any((v) => '$v'.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Could not load: ${snap.error}'));
          }
          final all = snap.data;
          if (all == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final shown = all.where(_shows).toList();
          final today = DateTime.now();
          final approvedToday = all.where((p) {
            final at = DateTime.tryParse('${p['decided_at']}')?.toLocal();
            return p['status'] == 'approved' &&
                at != null &&
                at.year == today.year &&
                at.month == today.month &&
                at.day == today.day;
          }).length;
          final waiting = all
              .where((p) => p['status'] == 'pending' || p['status'] == 'review')
              .length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Row(
                children: [
                  _Stat('Waiting', '$waiting', colors.primary),
                  const SizedBox(width: 12),
                  _Stat('Approved today', '$approvedToday', colors.secondary),
                  const SizedBox(width: 12),
                  _Stat(
                    'Students',
                    '${all.where((p) => p['status'] == 'approved').length}',
                    colors.onSurface,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Name, phone, transaction or phone ID',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _search = v.trim()),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final MapEntry(:key, :value) in _filters.entries)
                    ChoiceChip(
                      shape: const RoundedRectangleBorder(),
                      label: Text(value),
                      selected: _filter == key,
                      onSelected: (_) => setState(() => _filter = key),
                    ),
                ],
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
              for (final p in shown) _PaymentRow(p),
            ],
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    ),
  );
}

String when(Object? iso) {
  final t = DateTime.tryParse('$iso')?.toLocal();
  return t == null ? '' : DateFormat('d MMM, HH:mm').format(t);
}

Color statusColor(BuildContext context, String status) {
  final c = Theme.of(context).colorScheme;
  // Monochrome: approved in full ink, waiting in grey, rejected faint.
  return switch (status) {
    'approved' => c.onSurface,
    'rejected' => c.outline,
    _ => c.onSurfaceVariant,
  };
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow(this.p);

  final Map<String, dynamic> p;

  @override
  Widget build(BuildContext context) {
    final status = p['status'] as String;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => PaymentSheet(p),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${p['name']}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${p['tx_id'] ?? (p['free'] == true
                              ? 'FREE ACCESS'
                              : p['screenshot'] != null
                              ? 'SCREENSHOT'
                              : '-')}'
                      '  ·  ${p['phone']}',
                    ),
                    Text(
                      when(p['created_at']),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(
                status.toUpperCase(),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  color: statusColor(context, status),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One payment: details, the matching Telebirr SMS, and the actions.
class PaymentSheet extends StatefulWidget {
  const PaymentSheet(this.p, {super.key});

  final Map<String, dynamic> p;

  @override
  State<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<PaymentSheet> {
  bool _busy = false;

  /// The Telebirr SMS with this payment's number (none for a screenshot).
  late final Future<Map<String, dynamic>?> _sms = widget.p['tx_id'] == null
      ? Future.value(null)
      : db
            .from('sms')
            .select()
            .eq('tx_id', widget.p['tx_id'] as String)
            .maybeSingle();

  /// For a screenshot: a link to see it (private, valid for an hour).
  late final Future<String?> _shotUrl = widget.p['screenshot'] == null
      ? Future.value(null)
      : db.storage
            .from('receipts')
            .createSignedUrl(widget.p['screenshot'] as String, 3600)
            .then<String?>((u) => u)
            .catchError((_) => null);

  /// For a screenshot: the last week's SMS that no payment has claimed,
  /// newest first, to pick the one in the picture.
  late final Future<List<Map<String, dynamic>>> _unclaimed =
      widget.p['screenshot'] == null
      ? Future.value(const [])
      : () async {
          final since = DateTime.now()
              .subtract(const Duration(days: 7))
              .toUtc()
              .toIso8601String();
          final sms = await db
              .from('sms')
              .select()
              .gte('created_at', since)
              .order('created_at', ascending: false);
          final used = await db
              .from('payments')
              .select('tx_id')
              .not('tx_id', 'is', null);
          final taken = {for (final u in used) u['tx_id']};
          return [
            for (final m in sms)
              if (!taken.contains(m['tx_id'])) m,
          ];
        }();

  /// The SMS chosen for a screenshot.
  String? _pickedTx;

  Future<void> _run(
    String action,
    Map<String, Object?> args,
    String done,
  ) async {
    setState(() => _busy = true);
    try {
      await adminAction(action, {'id': widget.p['id'], ...args});
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _ask(String title, String label) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, c.text.trim()),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final status = p['status'] as String;
    final colors = Theme.of(context).colorScheme;
    final square = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(48),
      shape: const RoundedRectangleBorder(),
    );
    final squareOutline = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(48),
      shape: const RoundedRectangleBorder(),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${p['name']}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              status.toUpperCase(),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
                color: statusColor(context, status),
              ),
            ),
            if (p['reason'] != null) Text('${p['reason']}'),
            const SizedBox(height: 12),
            _Info('Phone', '${p['phone']}'),
            if (p['tx_id'] != null) _Info('Transaction', '${p['tx_id']}'),
            _Info('Phone ID', '${p['device_code']}'),
            _Info('Sent', when(p['created_at'])),
            if (p['decided_at'] != null)
              _Info('Decided', '${when(p['decided_at'])} (${p['decided_by']})'),
            if ((p['old_devices'] as List?)?.isNotEmpty ?? false)
              _Info('Old phones', (p['old_devices'] as List).join(', ')),
            if (p['sms_text'] != null) ...[
              const SizedBox(height: 12),
              const _Heading('WHAT THEY PASTED'),
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: SelectableText('${p['sms_text']}'),
                ),
              ),
            ],
            if (p['screenshot'] != null) ...[
              const SizedBox(height: 12),
              const _Heading('THEIR SCREENSHOT'),
              FutureBuilder(
                future: _shotUrl,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  final url = snap.data;
                  if (url == null) {
                    return Text(
                      'Could not load the screenshot.',
                      style: TextStyle(color: colors.error),
                    );
                  }
                  return GestureDetector(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: Text('${p['name']}')),
                          body: InteractiveViewer(
                            maxScale: 5,
                            child: Center(child: Image.network(url)),
                          ),
                        ),
                      ),
                    ),
                    child: Container(
                      constraints: const BoxConstraints(maxHeight: 360),
                      decoration: BoxDecoration(
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Image.network(url, fit: BoxFit.contain),
                    ),
                  );
                },
              ),
              const SizedBox(height: 4),
              const Text(
                'Tap the picture to zoom.',
                style: TextStyle(fontSize: 12),
              ),
            ],
            const SizedBox(height: 12),
            if (p['screenshot'] != null && status != 'approved') ...[
              const _Heading('WHICH TELEBIRR SMS IS IT?'),
              FutureBuilder(
                future: _unclaimed,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  final list = snap.data ?? const [];
                  if (list.isEmpty) {
                    return Text(
                      'No unclaimed SMS in the last 7 days. Wait for the '
                      'Telebirr SMS, or reject.',
                      style: TextStyle(color: colors.error),
                    );
                  }
                  return RadioGroup<String>(
                    groupValue: _pickedTx,
                    onChanged: (v) => setState(() => _pickedTx = v),
                    child: Column(
                      children: [
                        for (final m in list)
                          RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            value: '${m['tx_id']}',
                            title: Text(
                              '${birr(m['amount'] as num?)}  ·  ${m['tx_id']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${m['payer'] ?? ''}  ${when(m['paid_at'] ?? m['created_at'])}',
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ] else ...[
              const Text(
                'TELEBIRR SMS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 6),
              FutureBuilder(
                future: _sms,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  final sms = snap.data;
                  if (sms == null) {
                    return Text(
                      'No SMS with this transaction number yet.',
                      style: TextStyle(color: colors.error),
                    );
                  }
                  return Text(
                    '${birr(sms['amount'] as num?)} from ${sms['payer']}, '
                    '${when(sms['paid_at'] ?? sms['created_at'])}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  );
                },
              ),
            ],
            const SizedBox(height: 20),
            if (status != 'approved')
              FilledButton.icon(
                style: square,
                icon: const Icon(Icons.check),
                label: const Text('Approve'),
                onPressed:
                    _busy || (p['screenshot'] != null && _pickedTx == null)
                    ? null
                    : () => _run('approve', {
                        'tx_id': ?_pickedTx,
                      }, 'Approved. Their app unlocks.'),
              ),
            if (status != 'rejected' && status != 'approved') ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: squareOutline,
                icon: const Icon(Icons.close),
                label: const Text('Reject'),
                onPressed: _busy
                    ? null
                    : () async {
                        final reason = await _ask(
                          'Reject payment',
                          'Reason the student sees',
                        );
                        if (reason != null) {
                          await _run('reject', {'reason': reason}, 'Rejected.');
                        }
                      },
              ),
            ],
            if (status == 'approved') ...[
              OutlinedButton.icon(
                style: squareOutline,
                icon: const Icon(Icons.phonelink_setup),
                label: const Text('Move to a new phone'),
                onPressed: _busy
                    ? null
                    : () async {
                        final code = await _ask(
                          'Move to a new phone',
                          'Phone ID from Settings on the new phone',
                        );
                        if (code != null && code.isNotEmpty) {
                          await _run(
                            'move',
                            {'device_code': code},
                            'Moved. The old phone locks when it goes online.',
                          );
                        }
                      },
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: squareOutline,
                icon: const Icon(Icons.block),
                label: const Text('Revoke'),
                onPressed: _busy
                    ? null
                    : () async {
                        final reason = await _ask(
                          'Revoke access',
                          'Reason the student sees',
                        );
                        if (reason != null) {
                          await _run('reject', {'reason': reason}, 'Revoked.');
                        }
                      },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: SelectableText(value)),
      ],
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
      ),
    ),
  );
}
