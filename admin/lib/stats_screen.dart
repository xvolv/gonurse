import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'theme.dart';

/// Everything loaded for Stats and Students in one go.
class Insights {
  final List<Map<String, dynamic>> payments;
  final Map<String, Map<String, dynamic>> smsByTx;
  final Map<String, Map<String, dynamic>> devices;

  /// Phones that opened the app, by Ethiopian day.
  final Map<DateTime, Set<String>> activeByDay;
  final int price;

  const Insights({
    required this.payments,
    required this.smsByTx,
    required this.devices,
    required this.activeByDay,
    required this.price,
  });

  static Future<Insights> load() async {
    final since = DateTime.now()
        .subtract(const Duration(days: 120))
        .toIso8601String()
        .substring(0, 10);
    final results = await Future.wait([
      db.from('payments').select().order('created_at', ascending: false),
      db.from('sms').select('tx_id, amount, paid_at, created_at, payer'),
      db.from('devices').select(),
      db.from('device_days').select().gte('day', since),
      db.from('settings').select('price').single(),
    ]);
    final active = <DateTime, Set<String>>{};
    for (final r in results[3] as List) {
      final day = DateTime.parse('${r['day']}');
      (active[day] ??= {}).add('${r['device_code']}');
    }
    return Insights(
      payments: [for (final p in results[0] as List) p as Map<String, dynamic>],
      smsByTx: {
        for (final s in results[1] as List)
          if (s['tx_id'] != null) '${s['tx_id']}': s as Map<String, dynamic>,
      },
      devices: {
        for (final d in results[2] as List)
          '${d['device_code']}': d as Map<String, dynamic>,
      },
      activeByDay: active,
      price: ((results[4] as Map)['price'] as num?)?.toInt() ?? 0,
    );
  }

  List<Map<String, dynamic>> get approved => [
    for (final p in payments)
      if (p['status'] == 'approved') p,
  ];

  /// Birr from an approved payment: its Telebirr SMS, else the price (a
  /// screenshot, or free access, which counts as paid at the price).
  num amountOf(Map<String, dynamic> p) =>
      (smsByTx['${p['tx_id']}']?['amount'] as num?) ?? price;

  /// When the money counted: when it was approved.
  static DateTime? dayOf(Object? iso) {
    final t = DateTime.tryParse('$iso')?.toLocal();
    return t == null ? null : DateTime(t.year, t.month, t.day);
  }

  /// Money per day for the last [days] days, oldest first.
  List<num> moneyPerDay(int days) {
    final today = dayOf(DateTime.now().toIso8601String())!;
    final out = List<num>.filled(days, 0);
    for (final p in approved) {
      final d = dayOf(p['decided_at']);
      if (d == null) continue;
      final i = days - 1 - today.difference(d).inDays;
      if (i >= 0 && i < days) out[i] += amountOf(p);
    }
    return out;
  }

  /// New students (approved) per day for the last [days] days.
  List<num> studentsPerDay(int days) {
    final today = dayOf(DateTime.now().toIso8601String())!;
    final out = List<num>.filled(days, 0);
    for (final p in approved) {
      final d = dayOf(p['decided_at']);
      if (d == null) continue;
      final i = days - 1 - today.difference(d).inDays;
      if (i >= 0 && i < days) out[i] += 1;
    }
    return out;
  }

  /// Phones that opened the app per day for the last [days] days.
  List<num> activePerDay(int days) {
    final today = dayOf(DateTime.now().toIso8601String())!;
    return [
      for (var i = days - 1; i >= 0; i--)
        activeByDay[today.subtract(Duration(days: i))]?.length ?? 0,
    ];
  }

  /// Phones seen at least once in the last [days] days.
  int activeIn(int days) {
    final today = dayOf(DateTime.now().toIso8601String())!;
    final seen = <String>{};
    for (var i = 0; i < days; i++) {
      seen.addAll(activeByDay[today.subtract(Duration(days: i))] ?? const {});
    }
    return seen.length;
  }

  /// Phones first seen in the last [days] days.
  int newPhonesIn(int days) {
    final from = DateTime.now().subtract(Duration(days: days));
    return devices.values
        .where((d) => DateTime.parse('${d['first_seen']}').isAfter(from))
        .length;
  }

  /// Telebirr money in the last 30 days that no payment claimed.
  num get unclaimed {
    final claimed = {for (final p in payments) p['tx_id']};
    final from = DateTime.now().subtract(const Duration(days: 30));
    num sum = 0;
    for (final MapEntry(:key, :value) in smsByTx.entries) {
      final at = DateTime.tryParse(
        '${value['paid_at'] ?? value['created_at']}',
      );
      if (!claimed.contains(key) && at != null && at.isAfter(from)) {
        sum += value['amount'] as num? ?? 0;
      }
    }
    return sum;
  }
}

/// Calls [reload] whenever a payment changes (free access given or locked,
/// a payment approved, rejected or new), so Stats and Students never show
/// old numbers.
mixin LiveReload<T extends StatefulWidget> on State<T> {
  StreamSubscription<List<Map<String, dynamic>>>? _live;
  Timer? _soon;
  var _first = true;

  Future<void> reload();

  @override
  void initState() {
    super.initState();
    _live = live(() => db.from('payments').stream(primaryKey: ['id'])).listen((
      _,
    ) {
      // The first event is what is there now: already loaded.
      if (_first) {
        _first = false;
        return;
      }
      _soon?.cancel();
      _soon = Timer(const Duration(milliseconds: 400), () {
        if (mounted) reload();
      });
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _live?.cancel();
    _soon?.cancel();
    super.dispose();
  }
}

String birrText(num n) => '${NumberFormat.decimalPattern().format(n)} birr';

/// Money, students and phones at a glance. Charts are monochrome: a white
/// bar grew from the day before, a black bar fell.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> with LiveReload {
  late Future<Insights> _data = Insights.load();
  int _days = 30;

  @override
  Future<void> reload() async {
    final next = Insights.load();
    setState(() => _data = next);
    await next;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stats'),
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
          final money = d.moneyPerDay(_days * 2);
          final now = money.sublist(_days);
          final before = money.sublist(0, _days);
          num sum(List<num> l) => l.fold<num>(0, (a, b) => a + b);
          final students = d.studentsPerDay(_days * 2);
          final active = d.activePerDay(_days);
          final allMoney = d.approved.fold<num>(0, (a, p) => a + d.amountOf(p));
          final phones = d.devices.length;
          final waiting = d.payments
              .where((p) => p['status'] == 'pending' || p['status'] == 'review')
              .length;

          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final n in const [7, 30, 90])
                      ChoiceChip(
                        key: ValueKey('days-$n'),
                        label: Text('$n days'),
                        selected: _days == n,
                        onSelected: (_) => setState(() => _days = n),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _Tile(
                      'Earned',
                      birrText(sum(now)),
                      change: _change(sum(now), sum(before)),
                    ),
                    const SizedBox(width: 10),
                    _Tile(
                      'New students',
                      '${sum(students.sublist(_days))}',
                      change: _change(
                        sum(students.sublist(_days)),
                        sum(students.sublist(0, _days)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _Tile('Phones active', '${d.activeIn(_days)}'),
                    const SizedBox(width: 10),
                    _Tile('New phones', '${d.newPhonesIn(_days)}'),
                  ],
                ),
                const SizedBox(height: 22),
                _Chart(
                  title: 'Money per day',
                  values: now,
                  format: (v) => birrText(v),
                ),
                _Chart(
                  title: 'Phones that opened the app',
                  values: active,
                  format: (v) => '$v phones',
                ),
                _Chart(
                  title: 'New students per day',
                  values: students.sublist(_days),
                  format: (v) => '$v students',
                ),
                const _Heading('ALL TIME'),
                _Line('Money earned', birrText(allMoney)),
                _Line('Students', '${d.approved.length}'),
                _Line(
                  'Of them, free access',
                  '${d.approved.where((p) => p['free'] == true).length}',
                ),
                _Line('Phones with the app', '$phones'),
                _Line(
                  'Phones that paid',
                  phones == 0
                      ? '-'
                      : '${(d.approved.length * 100 / phones).toStringAsFixed(1)}%',
                ),
                _Line('Price now', d.price > 0 ? birrText(d.price) : 'Not set'),
                const _Heading('NEEDS YOU'),
                _Line('Payments waiting', '$waiting'),
                _Line(
                  'Telebirr money not claimed (30 days)',
                  birrText(d.unclaimed),
                ),
                const SizedBox(height: 8),
                Text(
                  'Charts: a white bar is up on the day before, a black bar '
                  'is down. Tap a bar for its day.',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Percent change, or null when there is nothing to compare with.
  static double? _change(num now, num before) => before == 0
      ? (now == 0 ? null : double.infinity)
      : (now - before) / before;
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value, {this.change});

  final String label;
  final String value;

  /// Against the period before: positive grew, negative fell.
  final double? change;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final c = change;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (c != null) ...[const SizedBox(height: 6), _ChangeBadge(c)],
          ],
        ),
      ),
    );
  }
}

/// Up: white with a black border and text. Down: black with white text.
class _ChangeBadge extends StatelessWidget {
  const _ChangeBadge(this.change);

  final double change;

  @override
  Widget build(BuildContext context) {
    final up = change >= 0;
    final text = change.isInfinite
        ? 'new'
        : '${up ? '+' : ''}${(change * 100).toStringAsFixed(0)}%';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: up ? Mono.white : Mono.black,
        border: Border.all(color: up ? Mono.black : Mono.white),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            up ? Icons.arrow_upward : Icons.arrow_downward,
            size: 12,
            color: up ? Mono.black : Mono.white,
          ),
          const SizedBox(width: 3),
          Text(
            '$text vs before',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: up ? Mono.black : Mono.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bars, one per day, oldest left. A bar is white when it is at least the
/// day before, black when lower; every bar has an ink border so both show
/// on any background. Tap a bar to see its day and value.
class _Chart extends StatefulWidget {
  const _Chart({
    required this.title,
    required this.values,
    required this.format,
  });

  final String title;
  final List<num> values;
  final String Function(num) format;

  @override
  State<_Chart> createState() => _ChartState();
}

class _ChartState extends State<_Chart> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final values = widget.values;
    final days = values.length;
    final today = DateTime.now();
    final picked = _picked;
    final day = picked == null
        ? null
        : today.subtract(Duration(days: days - 1 - picked));
    final total = values.fold<num>(0, (a, b) => a + b);
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                picked == null
                    ? 'Total ${widget.format(total)}'
                    : '${DateFormat('EEE d MMM').format(day!)}: '
                          '${widget.format(values[picked])}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) => GestureDetector(
              onTapDown: (e) {
                final i = (e.localPosition.dx / box.maxWidth * days)
                    .floor()
                    .clamp(0, days - 1);
                setState(() => _picked = _picked == i ? null : i);
              },
              child: CustomPaint(
                size: Size(box.maxWidth, 130),
                painter: _BarsPainter(
                  values: values,
                  ink: colors.onSurface,
                  grid: colors.outlineVariant,
                  picked: picked,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                DateFormat(
                  'd MMM',
                ).format(today.subtract(Duration(days: days - 1))),
                style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
              ),
              const Spacer(),
              Text(
                'Today',
                style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.ink,
    required this.grid,
    required this.picked,
  });

  final List<num> values;
  final Color ink;
  final Color grid;
  final int? picked;

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(size.width, size.height - 0.5),
      base,
    );
    if (values.isEmpty) return;
    final top = values.reduce((a, b) => a > b ? a : b);
    if (top <= 0) return;
    final slot = size.width / values.length;
    final gap = slot > 8 ? slot * 0.22 : 1.0;
    final border = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = picked == null ? 1 : 1;
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v <= 0) continue;
      final h = (v / top) * (size.height - 4);
      final rect = Rect.fromLTWH(
        i * slot + gap / 2,
        size.height - h,
        slot - gap,
        h,
      );
      final up = i == 0 || v >= values[i - 1];
      canvas.drawRect(rect, Paint()..color = up ? Mono.white : Mono.black);
      canvas.drawRect(
        rect.deflate(0.5),
        border..strokeWidth = i == picked ? 2.5 : 1,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.values != values || old.picked != picked || old.ink != ink;
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 6),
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

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    ),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}
