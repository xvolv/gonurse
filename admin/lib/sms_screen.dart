import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'payments_screen.dart' show when;
import 'sms_bridge.dart';

/// Is the SMS reader working, and the Telebirr payments it has seen.
class SmsScreen extends StatefulWidget {
  const SmsScreen({super.key});

  @override
  State<SmsScreen> createState() => _SmsScreenState();
}

class _SmsScreenState extends State<SmsScreen> {
  SmsStatus? _status;
  bool _permission = false;
  bool _scanning = false;
  Timer? _timer;

  final _stream = live(
    () => db
        .from('sms')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(100),
  );

  final _payments = live(() => db.from('payments').stream(primaryKey: ['id']));

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final permission = await SmsBridge.hasPermission();
    final status = await SmsBridge.status();
    if (mounted) {
      setState(() {
        _permission = permission;
        _status = status;
      });
    }
  }

  Future<void> _scan() async {
    setState(() => _scanning = true);
    String message;
    try {
      if (!await SmsBridge.hasPermission()) await SmsBridge.askPermission();
      await SmsBridge.configure();
      await SmsBridge.flush();
      final n = await SmsBridge.scanInbox(days: 30);
      message = n == 0
          ? 'No new Telebirr payments.'
          : '$n new payment SMS sent.';
    } catch (e) {
      message = 'Failed: $e';
    }
    if (!mounted) return;
    setState(() => _scanning = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final s = _status;
    final ok = _permission && (s?.configured ?? false);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        ok ? Icons.check_circle_outline : Icons.error_outline,
                        color: ok ? colors.onSurface : colors.error,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        ok
                            ? 'Reading Telebirr SMS from 127'
                            : 'SMS reader is off',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (!_permission)
                    _Fix('SMS permission is not allowed', 'Allow', () async {
                      if (!await SmsBridge.askPermission()) {
                        await SmsBridge.openAppSettings();
                      }
                      _refresh();
                    }),
                  if (s != null && !s.batteryFree)
                    _Fix(
                      'Battery saver may stop the reader',
                      'Unrestrict',
                      () async {
                        await SmsBridge.openBatterySettings();
                        _refresh();
                      },
                    ),
                  if (s != null) ...[
                    Text(
                      'Last sent: ${s.lastPush == null ? 'never' : when(s.lastPush!.toIso8601String())}',
                    ),
                    if (s.queued > 0)
                      Text('Waiting to send: ${s.queued} (no internet?)'),
                    if (s.lastError != null)
                      Text(
                        'Last problem: ${s.lastError}',
                        style: TextStyle(color: colors.error),
                      ),
                  ],
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      shape: const RoundedRectangleBorder(),
                    ),
                    icon: const Icon(Icons.manage_search),
                    label: Text(
                      _scanning ? 'Checking' : 'Check inbox (last 30 days)',
                    ),
                    onPressed: _scanning ? null : _scan,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'PAYMENTS RECEIVED',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _payments,
            builder: (context, pays) {
              final claimed = {
                for (final p in pays.data ?? const <Map<String, dynamic>>[])
                  p['tx_id']: p,
              };
              return StreamBuilder<List<Map<String, dynamic>>>(
                stream: _stream,
                builder: (context, snap) {
                  final list = snap.data;
                  if (list == null) return const LinearProgressIndicator();
                  if (list.isEmpty) {
                    return Text(
                      'None yet.',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    );
                  }
                  return Column(
                    children: [
                      for (final m in list) _SmsRow(m, claimed[m['tx_id']]),
                    ],
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Fix extends StatelessWidget {
  const _Fix(this.text, this.action, this.onTap);

  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          text,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
      TextButton(onPressed: onTap, child: Text(action)),
    ],
  );
}

/// One Telebirr payment, and which student claimed it (if any).
class _SmsRow extends StatelessWidget {
  const _SmsRow(this.m, this.claim);

  final Map<String, dynamic> m;
  final Map<String, dynamic>? claim;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    birr(m['amount'] as num?),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text('${m['payer'] ?? ''}'),
                  Text(
                    '${m['tx_id']}  ·  ${when(m['paid_at'] ?? m['created_at'])}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            Text(
              claim == null ? 'UNCLAIMED' : '${claim!['name']}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: claim == null ? colors.onSurfaceVariant : colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
