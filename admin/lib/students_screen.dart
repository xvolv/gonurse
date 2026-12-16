import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'payments_screen.dart' show PaymentSheet, when;
import 'stats_screen.dart';

/// Every student (a payment that was approved, or revoked after), with
/// when their phone last opened the app. Tap one to manage them.
class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

enum _Filter { active, quiet, free, revoked, all }

const _filterNames = {
  _Filter.active: 'Active',
  _Filter.quiet: 'Not seen 14 days',
  _Filter.free: 'Free access',
  _Filter.revoked: 'Revoked',
  _Filter.all: 'All',
};

class _StudentsScreenState extends State<StudentsScreen> with LiveReload {
  late Future<Insights> _data = Insights.load();
  _Filter _filter = _Filter.active;
  String _search = '';

  @override
  Future<void> reload() async {
    final next = Insights.load();
    setState(() => _data = next);
    await next;
  }

  /// A student: approved, or approved once and then revoked.
  static bool _isStudent(Map p) =>
      p['status'] == 'approved' || p['decided_by'] == 'revoked';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('give-free'),
        icon: const Icon(Icons.card_giftcard),
        label: const Text('Give free access'),
        onPressed: () async {
          final d = await _data;
          if (!context.mounted) return;
          final done = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => GrantScreen(insights: d)),
          );
          if (done == true) reload();
        },
      ),
      appBar: AppBar(
        title: const Text('Students'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: reload,
          ),
        ],
      ),
      body: FutureBuilder<Insights>(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Could not load: ${snap.error}'));
          }
          final d = snap.data;
          if (d == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final quietSince = DateTime.now().subtract(const Duration(days: 14));
          DateTime? seen(Map p) =>
              DateTime.tryParse('${d.devices[p['device_code']]?['last_seen']}');
          final students = [
            for (final p in d.payments)
              if (_isStudent(p)) p,
          ];
          final q = _search.toLowerCase();
          final shown = [
            for (final p in students)
              if (switch (_filter) {
                    _Filter.active => p['status'] == 'approved',
                    _Filter.quiet =>
                      p['status'] == 'approved' &&
                          (seen(p)?.isBefore(quietSince) ?? true),
                    _Filter.free => p['free'] == true,
                    _Filter.revoked => p['status'] != 'approved',
                    _Filter.all => true,
                  } &&
                  (q.isEmpty ||
                      [
                        p['name'],
                        p['phone'],
                        p['tx_id'],
                        p['device_code'],
                      ].any((v) => '$v'.toLowerCase().contains(q))))
                p,
          ];
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Name, phone, transaction or phone ID',
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v.trim()),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final f in _Filter.values)
                      ChoiceChip(
                        label: Text(_filterNames[f]!),
                        selected: _filter == f,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${shown.length} of ${students.length} students',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Text(
                      'Nobody here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ),
                for (final p in shown)
                  _StudentRow(
                    p: p,
                    lastSeen: seen(p),
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => StudentScreen(p: p, insights: d),
                        ),
                      );
                      reload();
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// "Today", "Yesterday", "5 days ago", or a date.
String ago(DateTime? t) {
  if (t == null) return 'Never';
  final local = t.toLocal();
  final today = DateTime.now();
  final days = DateTime(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime(local.year, local.month, local.day)).inDays;
  return switch (days) {
    <= 0 => 'Today ${DateFormat('HH:mm').format(local)}',
    1 => 'Yesterday',
    < 30 => '$days days ago',
    _ => DateFormat('d MMM yyyy').format(local),
  };
}

class _StudentRow extends StatelessWidget {
  const _StudentRow({
    required this.p,
    required this.lastSeen,
    required this.onTap,
  });

  final Map<String, dynamic> p;
  final DateTime? lastSeen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final revoked = p['status'] != 'approved';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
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
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        decoration: revoked ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text('${p['phone']}'),
                    if (p['note'] != null)
                      Text(
                        '${p['note']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    revoked
                        ? 'REVOKED'
                        : p['free'] == true
                        ? 'FREE · SEEN'
                        : 'SEEN',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  Text(ago(lastSeen), style: const TextStyle(fontSize: 12.5)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One student: who they are, what they paid, how they use the app, and
/// what the admin can do (call, note, revoke or restore, move phone).
class StudentScreen extends StatefulWidget {
  const StudentScreen({super.key, required this.p, required this.insights});

  final Map<String, dynamic> p;
  final Insights insights;

  @override
  State<StudentScreen> createState() => _StudentScreenState();
}

class _StudentScreenState extends State<StudentScreen> {
  late Map<String, dynamic> _p = widget.p;
  bool _busy = false;

  Future<void> _refresh() async {
    final fresh = await db
        .from('payments')
        .select()
        .eq('id', _p['id'])
        .single();
    if (mounted) setState(() => _p = fresh);
  }

  Future<void> _run(
    String action,
    Map<String, Object?> args,
    String done,
  ) async {
    setState(() => _busy = true);
    try {
      await adminAction(action, {'id': _p['id'], ...args});
      await _refresh();
      if (!mounted) return;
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

  Future<String?> _ask(String title, String label, {String text = ''}) {
    final c = TextEditingController(text: text);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          minLines: 1,
          maxLines: 5,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, c.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final d = widget.insights;
    final p = _p;
    final device = d.devices['${p['device_code']}'];
    final approved = p['status'] == 'approved';
    final phone = '${p['phone']}';
    final daysActive30 =
        [
          for (var i = 0; i < 30; i++)
            DateTime.now().subtract(Duration(days: i)),
        ].where((t) {
          final day = DateTime(t.year, t.month, t.day);
          return d.activeByDay[day]?.contains(p['device_code']) ?? false;
        }).length;
    // Other payments from the same phone or phone number.
    final others = [
      for (final o in d.payments)
        if (o['id'] != p['id'] &&
            (o['device_code'] == p['device_code'] || o['phone'] == p['phone']))
          o,
    ];
    final outline = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(48),
    );

    return Scaffold(
      appBar: AppBar(title: Text('${p['name']}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Text(
            !approved
                ? 'REVOKED'
                : p['free'] == true
                ? 'ACTIVE · FREE ACCESS'
                : 'ACTIVE STUDENT',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: approved ? colors.onSurface : colors.outline,
            ),
          ),
          if (!approved && p['reason'] != null) Text('Reason: ${p['reason']}'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.call),
                  label: const Text('Call'),
                  onPressed: () => launchUrl(Uri.parse('tel:$phone')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: outline,
                  icon: const Icon(Icons.sms_outlined),
                  label: const Text('SMS'),
                  onPressed: () => launchUrl(Uri.parse('sms:$phone')),
                ),
              ),
            ],
          ),
          const _Heading('WHO'),
          _Info('Phone', phone, copy: true),
          _Info('Phone ID', '${p['device_code']}', copy: true),
          const _Heading('PAID'),
          _Info(
            'Amount',
            p['free'] == true
                ? '${birrText(d.amountOf(p))} (free, counted as paid)'
                : birrText(d.amountOf(p)),
          ),
          _Info(
            'Transaction',
            '${p['tx_id'] ?? 'Screenshot'}',
            copy: p['tx_id'] != null,
          ),
          _Info('Asked', when(p['created_at'])),
          if (p['decided_at'] != null)
            _Info('Decided', '${when(p['decided_at'])} (${p['decided_by']})'),
          if ((p['old_devices'] as List?)?.isNotEmpty ?? false)
            _Info('Old phones', (p['old_devices'] as List).join(', ')),
          const _Heading('USES THE APP'),
          _Info(
            'Last opened',
            ago(DateTime.tryParse('${device?['last_seen']}')),
          ),
          _Info(
            'First seen',
            ago(DateTime.tryParse('${device?['first_seen']}')),
          ),
          _Info('Times opened', '${device?['opens'] ?? 0}'),
          _Info('Days used (last 30)', '$daysActive30'),
          const _Heading('NOTE'),
          InkWell(
            onTap: _busy
                ? null
                : () async {
                    final note = await _ask(
                      'Note on ${p['name']}',
                      'Only you see it',
                      text: '${p['note'] ?? ''}',
                    );
                    if (note != null) {
                      await _run('note', {'note': note}, 'Note saved.');
                    }
                  },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Text(
                p['note'] == null ? 'Tap to add a note' : '${p['note']}',
                style: TextStyle(
                  color: p['note'] == null ? colors.onSurfaceVariant : null,
                ),
              ),
            ),
          ),
          if (others.isNotEmpty) ...[
            const _Heading('OTHER PAYMENTS (SAME PHONE OR NUMBER)'),
            for (final o in others)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${o['name']}  ·  ${o['tx_id'] ?? 'Screenshot'}'),
                subtitle: Text(when(o['created_at'])),
                trailing: Text(
                  '${o['status']}'.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
                onTap: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (_) => PaymentSheet(o),
                ),
              ),
          ],
          const _Heading('CONTROL'),
          if (approved) ...[
            OutlinedButton.icon(
              style: outline,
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
            if (p['free'] == true) ...[
              FilledButton.icon(
                key: const ValueKey('lock-again'),
                icon: const Icon(Icons.lock_outline),
                label: const Text('Lock this phone again'),
                onPressed: _busy
                    ? null
                    : () async {
                        final sure = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Lock this phone again?'),
                            content: const Text(
                              'The free access ends. The phone goes back to '
                              'the locked preview the next time it opens '
                              'GoNurse, with no message.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Lock'),
                              ),
                            ],
                          ),
                        );
                        if (sure == true) {
                          await _run(
                            'reject',
                            {},
                            'Locked. The phone locks when it next opens GoNurse.',
                          );
                        }
                      },
              ),
              const SizedBox(height: 8),
            ],
            if (p['free'] != true)
              OutlinedButton.icon(
                style: outline,
                icon: const Icon(Icons.block),
                label: const Text('Revoke access'),
                onPressed: _busy
                    ? null
                    : () async {
                        final reason = await _ask(
                          'Revoke access',
                          'Reason the student sees',
                        );
                        if (reason != null) {
                          await _run(
                            'reject',
                            {'reason': reason},
                            'Revoked. Their app locks when it goes online.',
                          );
                        }
                      },
              ),
          ] else
            FilledButton.icon(
              icon: const Icon(Icons.lock_open),
              label: Text(
                p['free'] == true ? 'Give free access again' : 'Restore access',
              ),
              onPressed: _busy
                  ? null
                  : () => _run('approve', {}, 'Restored. Their app unlocks.'),
            ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
      ),
    ),
  );
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.value, {this.copy = false});

  final String label;
  final String value;
  final bool copy;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: copy
        ? () {
            Clipboard.setData(ClipboardData(text: value));
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text('Copied $value')));
          }
        : null,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (copy) const Icon(Icons.copy, size: 16),
        ],
      ),
    ),
  );
}

/// Gives a phone access without payment: it unlocks as if it had paid and
/// counts as a payment at the price in Stats. Type the phone ID (on the
/// student's GoNurse Settings) or pick a phone that opened the app lately.
class GrantScreen extends StatefulWidget {
  const GrantScreen({super.key, required this.insights});

  final Insights insights;

  @override
  State<GrantScreen> createState() => _GrantScreenState();
}

class _GrantScreenState extends State<GrantScreen> {
  final _device = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_device, _name, _phone, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _give() async {
    final code = _device.text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (code.length != 10) {
      setState(() => _error = 'A phone ID has 10 letters and digits.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await adminAction('grant', {
        'device_code': code,
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'note': _note.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Free access given. The phone unlocks when it opens.'),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final d = widget.insights;
    final hasAccess = {
      for (final p in d.payments)
        if (p['status'] == 'approved') p['device_code'],
    };
    // Phones without access, most recently opened first.
    final recent = [
      for (final dev in d.devices.values)
        if (!hasAccess.contains(dev['device_code'])) dev,
    ]..sort((a, b) => '${b['last_seen']}'.compareTo('${a['last_seen']}'));

    return Scaffold(
      appBar: AppBar(title: const Text('Give free access')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Text(
            'It unlocks the phone as if it had paid, and counts as a payment '
            'of ${d.price > 0 ? birrText(d.price) : 'the price'} in Stats.',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('grant-device'),
            controller: _device,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Phone ID',
              helperText: 'In GoNurse Settings on their phone (tap it to copy)',
            ),
          ),
          if (recent.isNotEmpty) ...[
            const _Heading('OR PICK A PHONE THAT OPENED THE APP'),
            RadioGroup<String>(
              groupValue: _device.text.toUpperCase(),
              onChanged: (v) => setState(() => _device.text = v ?? ''),
              child: Column(
                children: [
                  for (final dev in recent.take(8))
                    RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      value: '${dev['device_code']}',
                      title: Text(
                        '${dev['device_code']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                      ),
                      subtitle: Text(
                        'Last opened ${ago(DateTime.tryParse('${dev['last_seen']}'))}'
                        '  ·  opened ${dev['opens']} times',
                      ),
                    ),
                ],
              ),
            ),
          ],
          const _Heading('WHO (OPTIONAL)'),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Phone number'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Note',
              hintText: 'e.g. My phone, for testing',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const ValueKey('grant-give'),
            icon: const Icon(Icons.lock_open),
            label: Text(_busy ? 'Giving' : 'Give free access'),
            onPressed: _busy ? null : _give,
          ),
        ],
      ),
    );
  }
}
