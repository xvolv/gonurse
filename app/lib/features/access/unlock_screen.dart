import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../../widgets/floating_top_bar.dart';
import 'access.dart';

/// Opens the Unlock screen.
void openUnlock(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute(builder: (_) => const UnlockScreen()));

/// Pay, send the device code, enter the unlock code.
class UnlockScreen extends ConsumerStatefulWidget {
  const UnlockScreen({super.key});

  @override
  ConsumerState<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends ConsumerState<UnlockScreen> {
  final _code = TextEditingController();
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text case final text?) {
      _code.text = text.trim();
      setState(() => _error = null);
    }
  }

  Future<void> _unlock() async {
    final code = _code.text.trim();
    if (code.isEmpty) return;
    setState(() => _checking = true);
    final ok = await Access.verify(ref.read(deviceCodeProvider), code);
    if (!mounted) return;
    if (ok) {
      await Access.saveCode(ref.read(uiBoxProvider), code);
      ref.read(unlockedProvider.notifier).state = true;
    }
    setState(() {
      _checking = false;
      _error = ok
          ? null
          : 'This code is not for this phone. Check it and try again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final unlocked = ref.watch(unlockedProvider);
    final device = ref.watch(deviceCodeProvider);
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: const PageTopBar(title: Text('Unlock GoNurse')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          PageWidth(
            child: unlocked
                ? _Unlocked(colors: colors)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionLabel('What you get'),
                      const ListGroup(
                        children: [
                          _Line(
                            Icons.menu_book_outlined,
                            'Every note in every course',
                          ),
                          _Line(
                            Icons.fact_check_outlined,
                            'Every practice question',
                          ),
                          _Line(
                            Icons.update,
                            'New notes and questions as they come',
                          ),
                        ],
                      ),
                      const SectionLabel('1  Pay'),
                      ListGroup(
                        children: [
                          if (payPrice.isNotEmpty)
                            _Line(Icons.sell_outlined, payPrice),
                          if (payTelebirr.isNotEmpty)
                            _Line(
                              Icons.phone_android,
                              'Telebirr  $payTelebirr',
                            ),
                          if (payPrice.isEmpty && payTelebirr.isEmpty)
                            const _Line(
                              Icons.chat_outlined,
                              'Message us on Telegram for the price and how to pay',
                            ),
                        ],
                      ),
                      const SectionLabel(
                        '2  Send us your receipt and this code',
                      ),
                      _DeviceCode(code: device),
                      if (payTelegram.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          key: const ValueKey('unlock-telegram'),
                          icon: const Icon(Icons.send_outlined),
                          label: Text('Telegram  @$payTelegram'),
                          onPressed: () => launchUrl(
                            Uri.parse('https://t.me/$payTelegram'),
                            mode: LaunchMode.externalApplication,
                          ),
                        ),
                      ],
                      const SectionLabel(
                        '3  Enter the unlock code we send you',
                      ),
                      TextField(
                        key: const ValueKey('unlock-code'),
                        controller: _code,
                        minLines: 1,
                        maxLines: 3,
                        decoration: InputDecoration(
                          border: const OutlineInputBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                          hintText: 'Unlock code',
                          errorText: _error,
                          suffixIcon: IconButton(
                            key: const ValueKey('unlock-paste'),
                            tooltip: 'Paste',
                            icon: const Icon(Icons.content_paste),
                            onPressed: _paste,
                          ),
                        ),
                        onChanged: (_) {
                          if (_error != null) setState(() => _error = null);
                        },
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        key: const ValueKey('unlock-button'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          shape: const RoundedRectangleBorder(),
                        ),
                        onPressed: _checking ? null : _unlock,
                        child: Text(_checking ? 'Checking' : 'Unlock'),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Unlocked extends StatelessWidget {
  const _Unlocked({required this.colors});

  final ColorScheme colors;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 48),
    child: Column(
      children: [
        Icon(Icons.verified_outlined, size: 56, color: colors.primary),
        const SizedBox(height: 16),
        const Text(
          'GoNurse is unlocked on this phone',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Every note and question is open.',
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
      ],
    ),
  );
}

/// The device code in large letters, with a copy button.
class _DeviceCode extends StatelessWidget {
  const _DeviceCode({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? colors.surface,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
        child: Row(
          children: [
            Expanded(
              child: SelectableText(
                code,
                key: const ValueKey('device-code'),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                  color: colors.primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('device-code-copy'),
              tooltip: 'Copy',
              icon: const Icon(Icons.copy),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Device code copied')),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 52,
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(text, style: const TextStyle(fontSize: 15)),
  );
}

/// Shown instead of a locked course's screens, in case one is reached by a
/// path other than the course list (an old Resume button, a link).
class LockedCourse extends StatelessWidget {
  const LockedCourse({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: const PageTopBar(title: Text('Locked')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              key: const ValueKey('course-locked'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 48, color: colors.primary),
                const SizedBox(height: 14),
                const Text(
                  'This course is locked',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'Unlock GoNurse to open every course and practise every '
                  'question.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const ValueKey('locked-unlock'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: const RoundedRectangleBorder(),
                  ),
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Unlock'),
                  onPressed: () => openUnlock(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
