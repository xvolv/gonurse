import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../../widgets/floating_top_bar.dart';
import 'access.dart';
import 'pay_api.dart';

/// Opens the Unlock screen.
void openUnlock(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute(builder: (_) => const UnlockScreen()));

/// Pay with Telebirr, enter name, phone and the transaction number, then
/// wait: the server approves (or the admin does) and the app unlocks.
class UnlockScreen extends ConsumerStatefulWidget {
  const UnlockScreen({super.key});

  @override
  ConsumerState<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends ConsumerState<UnlockScreen> {
  static const _contactKey = 'pay_contact';

  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _tx = TextEditingController();
  PayState? _state;
  bool _busy = false;
  String? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    final saved = ref.read(uiBoxProvider).get(_contactKey) as Map?;
    _name.text = saved?['name'] as String? ?? '';
    _phone.text = saved?['phone'] as String? ?? '';
    ref.read(shopSettingsProvider.notifier).refresh();
    _check();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _name.dispose();
    _phone.dispose();
    _tx.dispose();
    super.dispose();
  }

  bool get _waiting =>
      _state?.status == PayStatus.pending || _state?.status == PayStatus.review;

  /// Asks the server; while waiting, asks again every 10 seconds.
  Future<void> _check() async {
    final state = await ref.read(accessSyncProvider).sync();
    if (!mounted) return;
    if (state != null) setState(() => _state = state);
    _poll?.cancel();
    if (_waiting) _poll = Timer(const Duration(seconds: 10), _check);
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final tx = _tx.text.trim();
    if (name.isEmpty || phone.isEmpty || tx.isEmpty) {
      setState(() => _error = 'Fill in all three.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    ref.read(uiBoxProvider).put(_contactKey, {'name': name, 'phone': phone});
    try {
      final device = ref.read(deviceCodeProvider);
      final state = await ref
          .read(payApiProvider)
          .submit(deviceCode: device, name: name, phone: phone, txId: tx);
      await applyPayState(ref.read(uiBoxProvider), device, state, (v) {
        ref.read(unlockedProvider.notifier).state = v;
      });
      if (!mounted) return;
      setState(() => _state = state);
      _poll?.cancel();
      if (_waiting) _poll = Timer(const Duration(seconds: 10), _check);
    } on PayError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No internet. Connect and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unlocked = ref.watch(unlockedProvider);
    final shop = ref.watch(shopSettingsProvider);
    final device = ref.watch(deviceCodeProvider);
    final colors = Theme.of(context).colorScheme;
    final state = _state;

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
                      if (ref.watch(checkInDueProvider))
                        _CheckIn(onRetry: _check)
                      else if (_waiting)
                        _Waiting(state: state!, telegram: shop.telegram)
                      else ...[
                        const SectionLabel('1  Pay with Telebirr'),
                        _PayTo(shop: shop),
                        const SectionLabel('2  Tell us it was you'),
                        if (state?.status == PayStatus.rejected)
                          _Notice(
                            icon: Icons.error_outline,
                            text:
                                'Your last request was not approved'
                                '${state?.reason == null ? '.' : ': ${state!.reason}'}',
                          ),
                        if (state?.status == PayStatus.moved)
                          const _Notice(
                            icon: Icons.phonelink_erase,
                            text:
                                'GoNurse was moved to another phone. Pay again '
                                'or contact us to move it back.',
                          ),
                        _Field(
                          key: const ValueKey('pay-name'),
                          controller: _name,
                          label: 'Your full name',
                          icon: Icons.person_outline,
                        ),
                        _Field(
                          key: const ValueKey('pay-phone'),
                          controller: _phone,
                          label: 'Your phone number',
                          icon: Icons.phone_outlined,
                          keyboard: TextInputType.phone,
                        ),
                        _Field(
                          key: const ValueKey('pay-tx'),
                          controller: _tx,
                          label: 'Transaction number',
                          hint: 'In the Telebirr SMS, e.g. CLJ4X7Y9ZQ',
                          icon: Icons.receipt_long_outlined,
                          caps: true,
                        ),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              _error!,
                              key: const ValueKey('pay-error'),
                              style: TextStyle(color: colors.error),
                            ),
                          ),
                        FilledButton(
                          key: const ValueKey('pay-submit'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            shape: const RoundedRectangleBorder(),
                          ),
                          onPressed: _busy ? null : _submit,
                          child: Text(_busy ? 'Sending' : 'Send'),
                        ),
                      ],
                      const SizedBox(height: 28),
                      // For support: the admin can find or move this phone.
                      Text(
                        'Phone ID  $device',
                        key: const ValueKey('device-code'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          letterSpacing: 1,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// The price and the Telebirr number to pay, with a copy button.
class _PayTo extends StatelessWidget {
  const _PayTo({required this.shop});

  final ShopSettings shop;

  @override
  Widget build(BuildContext context) {
    if (shop.telebirr.isEmpty) {
      return const ListGroup(
        children: [
          _Line(
            Icons.wifi_off,
            'Connect to the internet to see the price and where to pay',
          ),
        ],
      );
    }
    return ListGroup(
      children: [
        if (shop.price > 0) _Line(Icons.sell_outlined, '${shop.price} birr'),
        ListTile(
          minTileHeight: 52,
          leading: Icon(
            Icons.phone_android,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(
            shop.telebirr,
            key: const ValueKey('pay-telebirr'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
          subtitle: const Text('Telebirr'),
          trailing: IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: shop.telebirr));
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Number copied')));
            },
          ),
        ),
      ],
    );
  }
}

/// Sent: waiting for the SMS match or the admin.
class _Waiting extends StatelessWidget {
  const _Waiting({required this.state, required this.telegram});

  final PayState state;
  final String telegram;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final review = state.status == PayStatus.review;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: DecoratedBox(
        key: const ValueKey('pay-waiting'),
        decoration: BoxDecoration(
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            children: [
              Icon(
                review ? Icons.manage_search : Icons.hourglass_top,
                size: 40,
                color: colors.primary,
              ),
              const SizedBox(height: 12),
              Text(
                review
                    ? 'We are checking your payment'
                    : 'Waiting for approval',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                review
                    ? (state.reason ?? 'Something did not match.')
                    : 'Usually a few minutes. You can leave this page: '
                          'GoNurse unlocks by itself.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              if (state.txId != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Transaction  ${state.txId}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
              ],
              if (telegram.isNotEmpty) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  icon: const Icon(Icons.send_outlined),
                  label: Text('Ask us on Telegram  @$telegram'),
                  onPressed: () => launchUrl(
                    Uri.parse('https://t.me/$telegram'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Paid, but the phone has been offline too long.
class _CheckIn extends StatelessWidget {
  const _CheckIn({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: DecoratedBox(
        key: const ValueKey('check-in-due'),
        decoration: BoxDecoration(
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            children: [
              Icon(Icons.wifi_off, size: 40, color: colors.primary),
              const SizedBox(height: 12),
              const Text(
                'Connect to the internet',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'GoNurse checks your purchase every '
                '${Access.checkInDays} days. Turn on data or Wi-Fi once and '
                'everything opens again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: const RoundedRectangleBorder(),
                ),
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: colors.error, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: colors.error)),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.hint,
    this.keyboard,
    this.caps = false,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData icon;
  final TextInputType? keyboard;
  final bool caps;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      keyboardType: keyboard,
      textCapitalization: caps
          ? TextCapitalization.characters
          : TextCapitalization.words,
      decoration: InputDecoration(
        border: const OutlineInputBorder(borderRadius: BorderRadius.zero),
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
      ),
    ),
  );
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
