import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../widgets/ecg_line.dart';
import '../shell/app_shell.dart';

/// Shows [LoadingScreen] while the notes open, then fades into the app.
/// When the notes are ready on the very first frame, the app shows at once
/// with no loading screen at all.
class StartupGate extends ConsumerStatefulWidget {
  const StartupGate({super.key});

  @override
  ConsumerState<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends ConsumerState<StartupGate> {
  /// Once the app is shown it stays, even if the notes reload later.
  bool _ready = false;

  @override
  Widget build(BuildContext context) {
    final courses = ref.watch(coursesProvider);
    _ready = _ready || courses.hasValue || courses.hasError;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: _ready
          ? const AppShell(key: ValueKey('app'))
          : const LoadingScreen(key: ValueKey('loading')),
    );
  }
}

/// The brand colour, the round logo, and a heartbeat line with a bright
/// pulse running along it. Same colour as the Android launch screen, so
/// the handover does not flash.
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Matches android/app/src/main/res/values*/splash_colors.xml.
    final background = dark ? const Color(0xFF2A1E1A) : const Color(0xFFD12824);
    final trace = dark
        ? const Color(0xFFFF8A80).withValues(alpha: 0.35)
        : Colors.white.withValues(alpha: 0.28);
    final width = MediaQuery.sizeOf(context).width;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Material(
        color: background,
        child: Semantics(
          label: 'GoNurse is opening',
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipOval(
                  child: Image.asset(
                    'assets/logo.png',
                    width: 112,
                    height: 112,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 40),
                SizedBox(
                  width: (width * 0.72).clamp(200.0, 340.0),
                  height: 64,
                  child: PulsingEcg(trace: trace, pulse: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A faint heartbeat line with a bright white segment travelling along it.
class PulsingEcg extends StatefulWidget {
  const PulsingEcg({super.key, required this.trace, required this.pulse});

  final Color trace;
  final Color pulse;

  @override
  State<PulsingEcg> createState() => _PulsingEcgState();
}

class _PulsingEcgState extends State<PulsingEcg>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: _PulsePainter(
        progress: _controller,
        trace: widget.trace,
        pulse: widget.pulse,
      ),
    ),
  );
}

class _PulsePainter extends CustomPainter {
  _PulsePainter({
    required this.progress,
    required this.trace,
    required this.pulse,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color trace;
  final Color pulse;

  /// The path is the same every frame for a given size; keep it.
  Size? _size;
  late Path _path;
  late PathMetric _metric;

  /// Two heartbeats with flat line before, between and after.
  void _build(Size size) {
    if (_size == size) return;
    _size = size;
    const beats = 2;
    final mid = size.height / 2;
    final slot = size.width / beats;
    final beatWidth = slot * 0.62;
    final path = Path()..moveTo(0, mid);
    for (var b = 0; b < beats; b++) {
      final left = b * slot + (slot - beatWidth) / 2;
      for (final (x, y) in ecgBeat) {
        path.lineTo(left + x * beatWidth, y * size.height);
      }
    }
    path.lineTo(size.width, mid);
    _path = path;
    _metric = path.computeMetrics().first;
  }

  @override
  void paint(Canvas canvas, Size size) {
    _build(size);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(_path, line..color = trace);

    // The bright segment: its head runs from the start to past the end, so
    // the tail leaves the line cleanly before the next sweep.
    final length = _metric.length;
    final tail = length * 0.22;
    final head = Curves.easeInOut.transform(progress.value) * (length + tail);
    const pieces = 12;
    for (var i = 0; i < pieces; i++) {
      final from = head - tail + tail * i / pieces;
      final to = head - tail + tail * (i + 1) / pieces;
      if (to <= 0 || from >= length) continue;
      final fade = (i + 1) / pieces; // brightest at the head
      canvas.drawPath(
        _metric.extractPath(from.clamp(0, length), to.clamp(0, length)),
        line
          ..color = pulse.withValues(alpha: fade)
          ..strokeWidth = 2 + fade * 0.6,
      );
    }
    if (head > 0 && head < length) {
      final tip = _metric.getTangentForOffset(head)!.position;
      canvas.drawCircle(tip, 3, Paint()..color = pulse);
    }
  }

  @override
  bool shouldRepaint(_PulsePainter old) =>
      old.trace != trace || old.pulse != pulse;
}
