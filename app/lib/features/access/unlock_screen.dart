import 'dart:async';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io' show File;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../../widgets/floating_top_bar.dart';
import 'access.dart';
import 'pay_api.dart';

/// Opens the gallery for one picture; its bytes, or null if she cancels.
/// A provider so tests can replace it.
final screenshotPickerProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => () async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return null;
    final b = BytesBuilder(copy: false);
    await for (final chunk in files.first.readAsByteStream()) {
      b.add(chunk);
    }
    return b.takeBytes();
  },
);

/// Reads the text in a picture on the phone (no internet): the Telebirr
/// receipt prints "Transaction Number: DLF7MF75XP", so the number can be
/// found and matched by itself. Empty when nothing could be read. A
/// provider so tests can replace it.
final screenshotReaderProvider = Provider<Future<String> Function(Uint8List)>(
  (ref) => (bytes) async {
    final reader = TextRecognizer(script: TextRecognitionScript.latin);
    final file = File(
      '${(await getTemporaryDirectory()).path}/pay_screenshot.png',
    );
    try {
      await file.writeAsBytes(bytes, flush: true);
      final read = await reader.processImage(
        InputImage.fromFilePath(file.path),
      );
      return read.text;
    } catch (_) {
      return '';
    } finally {
      await reader.close();
      if (await file.exists()) await file.delete();
    }
  },
);

/// Opens the Unlock screen.
void openUnlock(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute(builder: (_) => const UnlockScreen()));

/// In Amharic, for students who don't know what a transaction number is:
/// pay with Telebirr, then show it by pasting the whole SMS from 127 (the
/// number is found in it; unlocks by itself) or by sending a screenshot
/// (the admin checks it). Then wait: the app unlocks when approved.
class UnlockScreen extends ConsumerStatefulWidget {
  const UnlockScreen({super.key});

  @override
  ConsumerState<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends ConsumerState<UnlockScreen> {
  static const _contactKey = 'pay_contact';

  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _sms = TextEditingController();
  final _code = TextEditingController();
  String? _codeError;
  PayState? _state;

  /// How she proves it: false pastes the SMS, true sends a screenshot.
  bool _byScreenshot = false;

  /// The screenshot, already made small enough to send.
  Uint8List? _shot;

  /// The text read in it (empty if none could be read).
  String _shotText = '';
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
    _sms.dispose();
    _code.dispose();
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

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      setState(() => _error = 'Copy the SMS from 127 first.');
      return;
    }
    setState(() {
      _sms.text = text.trim();
      _error = null;
    });
  }

  Future<void> _pickShot() async {
    final bytes = await ref.read(screenshotPickerProvider)();
    if (bytes == null || !mounted) return;
    setState(() => _busy = true);
    final small = await shrinkScreenshot(bytes);
    // Read from the full picture: small print is clearer there.
    final text = small == null
        ? ''
        : await ref.read(screenshotReaderProvider)(bytes);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _shot = small;
      _shotText = text;
      _error = small == null
          ? 'That picture could not be opened. Choose another screenshot.'
          : null;
    });
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final text = _sms.text.trim();
    if (name.isEmpty || phone.isEmpty) {
      setState(() => _error = 'Enter your name and phone number.');
      return;
    }
    if (_byScreenshot ? _shot == null : text.isEmpty) {
      setState(
        () => _error = _byScreenshot
            ? 'Choose a screenshot first.'
            : 'Paste the SMS from 127 first.',
      );
      return;
    }
    if (!_byScreenshot && findTxId(text) == null) {
      setState(
        () => _error =
            'No transaction number in this message. Paste the whole SMS '
            'from 127, or send a screenshot.',
      );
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
          .submit(
            deviceCode: device,
            name: name,
            phone: phone,
            smsText: _byScreenshot ? null : text,
            screenshot: _byScreenshot ? _shot : null,
            screenshotText: _byScreenshot && _shotText.isNotEmpty
                ? _shotText
                : null,
          );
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
        setState(() => _error = 'No internet. Turn it on and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A free access code from the admin: unlocks at once.
  Future<void> _redeem() async {
    final code = _code.text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (code.length < 4) {
      setState(() => _codeError = 'Type the code you were given.');
      return;
    }
    setState(() {
      _busy = true;
      _codeError = null;
    });
    try {
      final device = ref.read(deviceCodeProvider);
      final name = _name.text.trim();
      final phone = _phone.text.trim();
      final state = await ref
          .read(payApiProvider)
          .redeem(
            deviceCode: device,
            code: code,
            name: name.isEmpty ? null : name,
            phone: phone.isEmpty ? null : phone,
          );
      await applyPayState(ref.read(uiBoxProvider), device, state, (v) {
        ref.read(unlockedProvider.notifier).state = v;
      });
      if (!mounted) return;
      setState(() => _state = state);
    } on PayError catch (e) {
      if (mounted) setState(() => _codeError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _codeError = 'No internet. Turn it on and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unlocked = ref.watch(unlockedProvider);
    final shop = ref.watch(shopSettingsProvider);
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
                        const SectionLabel('Free access code'),
                        Text(
                          'Were you given a code? Type it here to unlock for free.',
                          style: TextStyle(
                            fontSize: 15,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _Field(
                          key: const ValueKey('code-field'),
                          controller: _code,
                          label: 'Code',
                          icon: Icons.card_giftcard,
                        ),
                        if (_codeError != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              _codeError!,
                              key: const ValueKey('code-error'),
                              style: TextStyle(
                                color: colors.error,
                                fontSize: 15,
                                height: 1.4,
                              ),
                            ),
                          ),
                        OutlinedButton(
                          key: const ValueKey('code-use'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            shape: const RoundedRectangleBorder(),
                            textStyle: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onPressed: _busy ? null : _redeem,
                          child: const Text('Use code'),
                        ),
                        const SizedBox(height: 8),
                        const SectionLabel('Pay with Telebirr'),
                        _PayTo(shop: shop),
                        const SectionLabel('Show us you paid'),
                        if (state?.status == PayStatus.rejected &&
                            !state!.quiet)
                          _Notice(
                            icon: Icons.error_outline,
                            text:
                                'Your last request was not approved'
                                '${state.reason == null ? '.' : ': ${state.reason}'}',
                          ),
                        if (state?.status == PayStatus.moved)
                          const _Notice(
                            icon: Icons.phonelink_erase,
                            text:
                                'GoNurse moved to another phone. Pay again '
                                'or contact us.',
                          ),
                        _ProofChoice(
                          byScreenshot: _byScreenshot,
                          onChanged: (v) => setState(() {
                            _byScreenshot = v;
                            _error = null;
                          }),
                        ),
                        const SizedBox(height: 12),
                        if (!_byScreenshot)
                          _PasteSms(text: _sms.text, onPaste: _paste)
                        else
                          _Screenshot(
                            shot: _shot,
                            txId: _shotText.isEmpty
                                ? null
                                : findTxId(_shotText),
                            busy: _busy,
                            onPick: _pickShot,
                          ),
                        const SizedBox(height: 16),
                        _Field(
                          key: const ValueKey('pay-name'),
                          controller: _name,
                          label: 'Name',
                          icon: Icons.person_outline,
                        ),
                        _Field(
                          key: const ValueKey('pay-phone'),
                          controller: _phone,
                          label: 'Phone Number',
                          icon: Icons.phone_outlined,
                          keyboard: TextInputType.phone,
                        ),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              _error!,
                              key: const ValueKey('pay-error'),
                              style: TextStyle(
                                color: colors.error,
                                fontSize: 15,
                                height: 1.4,
                              ),
                            ),
                          ),
                        FilledButton(
                          key: const ValueKey('pay-submit'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            shape: const RoundedRectangleBorder(),
                            textStyle: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onPressed: _busy ? null : _submit,
                          child: Text(_busy ? 'Sending...' : 'Send'),
                        ),
                      ],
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
            'Turn on the internet to see the price and the number to pay',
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
          subtitle: const Text('Send to this Telebirr number'),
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
                    : 'Your payment is being confirmed',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                review
                    ? 'We will confirm it soon. You can close this page; GoNurse '
                          'unlocks by itself once approved.'
                    : 'It usually takes a few minutes. You can close this page; '
                          'GoNurse unlocks by itself.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              if (state.txId != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Transaction number  ${state.txId}',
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
                'Turn on the internet',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'GoNurse checks your purchase every ${Access.checkInDays} days. '
                'Turn on data or Wi-Fi once and everything opens again.',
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
    this.keyboard,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final TextInputType? keyboard;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      keyboardType: keyboard,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(
        border: const OutlineInputBorder(borderRadius: BorderRadius.zero),
        labelText: label,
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
        const Icon(Icons.verified, size: 64, color: verifiedBlue),
        const SizedBox(height: 16),
        const Text(
          'GoNurse is unlocked on this phone',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'All notes and questions are open.',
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

/// Makes a screenshot small enough to send (at most 1000 px wide, PNG).
/// Null when it isn't a picture.
Future<Uint8List?> shrinkScreenshot(Uint8List bytes) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final width = descriptor.width;
    final codec = await descriptor.instantiateCodec(
      targetWidth: width > 1000 ? 1000 : width,
    );
    final frame = await codec.getNextFrame();
    final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    frame.image.dispose();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
    return png?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

/// The two ways to show the payment, as two big buttons.
class _ProofChoice extends StatelessWidget {
  const _ProofChoice({required this.byScreenshot, required this.onChanged});

  final bool byScreenshot;
  final ValueChanged<bool> onChanged;

  /// Height of the picture in each box.
  static const _picture = 150.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget option(bool value, Widget picture, String label, String key) {
      final chosen = byScreenshot == value;
      return Expanded(
        child: InkWell(
          key: ValueKey(key),
          onTap: () => onChanged(value),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(
                color: chosen ? colors.primary : colors.outlineVariant,
                width: chosen ? 2.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: _picture,
                  child: ClipRect(child: picture),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: colors.outlineVariant),
                    ),
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: chosen ? FontWeight.w800 : FontWeight.w500,
                      color: chosen ? colors.primary : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        option(false, const _SmsPicture(), 'SMS from 127', 'proof-sms'),
        const SizedBox(width: 10),
        option(
          true,
          Image.asset(
            'assets/pay/telebirr_receipt.png',
            key: const ValueKey('proof-screenshot-sample'),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
          ),
          'Screenshot',
          'proof-screenshot',
        ),
      ],
    );
  }
}

/// What the SMS from 127 looks like in the Messages app: the sender and
/// the start of the message in a bubble.
class _SmsPicture extends StatelessWidget {
  const _SmsPicture();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      key: const ValueKey('proof-sms-sample'),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFF0B57D0),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.person, size: 18, color: Colors.white),
              ),
              const SizedBox(width: 8),
              const Text(
                '127',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                  bottomRight: Radius.circular(14),
                ),
              ),
              child: Builder(
                builder: (context) {
                  final style = TextStyle(
                    fontSize: 10.5,
                    height: 1.35,
                    color: colors.onSurface,
                  );
                  return Text.rich(
                    TextSpan(
                      style: style,
                      children: [
                        const TextSpan(
                          text: 'Dear Abebe You have transferred ',
                        ),
                        // The amount is blurred: the price can change.
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: ImageFiltered(
                            imageFilter: ui.ImageFilter.blur(
                              sigmaX: 3,
                              sigmaY: 3,
                            ),
                            child: Text('ETB 100.00', style: style),
                          ),
                        ),
                        const TextSpan(
                          text:
                              ' to Sara on 15/12/2026. Your transaction '
                              'number is DLF7MF75XP. Thank you for using '
                              'telebirr',
                        ),
                      ],
                    ),
                    overflow: TextOverflow.fade,
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Paste the SMS from 127: one big Paste button; once pasted, the number
/// found and the start of the message (not the whole text: too much to
/// read), with Paste again.
class _PasteSms extends StatelessWidget {
  const _PasteSms({required this.text, required this.onPaste});

  final String text;
  final VoidCallback onPaste;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pasteStyle = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(60),
      shape: const RoundedRectangleBorder(),
      textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    );
    if (text.isEmpty) {
      return OutlinedButton.icon(
        key: const ValueKey('pay-paste'),
        style: pasteStyle,
        icon: const Icon(Icons.content_paste),
        label: const Text('Paste'),
        onPressed: onPaste,
      );
    }
    final tx = findTxId(text);
    final ok = tx != null;
    return Container(
      key: const ValueKey('pay-pasted'),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
      decoration: BoxDecoration(
        border: Border.all(
          color: ok ? const Color(0xFF2E7D32) : colors.error,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ok ? Icons.check_circle : Icons.error_outline,
                color: ok ? const Color(0xFF2E7D32) : colors.error,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  ok ? tx : 'No transaction number found',
                  key: const ValueKey('pay-found'),
                  style: TextStyle(
                    fontSize: ok ? 20 : 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: ok ? 1.5 : 0,
                    color: ok ? null : colors.error,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const ValueKey('pay-paste'),
              icon: const Icon(Icons.content_paste, size: 18),
              label: const Text('Paste again'),
              onPressed: onPaste,
            ),
          ),
        ],
      ),
    );
  }
}

/// Choose a screenshot of the SMS or the Telebirr receipt; shows it.
class _Screenshot extends StatelessWidget {
  const _Screenshot({
    required this.shot,
    required this.txId,
    required this.busy,
    required this.onPick,
  });

  final Uint8List? shot;

  /// The transaction number read in it, if any.
  final String? txId;
  final bool busy;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (shot != null) ...[
          Container(
            constraints: const BoxConstraints(maxHeight: 320),
            decoration: BoxDecoration(
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Image.memory(
              shot!,
              key: const ValueKey('pay-shot'),
              fit: BoxFit.contain,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Icon(
                  txId == null ? Icons.info_outline : Icons.check_circle,
                  size: 20,
                  color: txId == null
                      ? colors.onSurfaceVariant
                      : const Color(0xFF2E7D32),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    txId == null
                        ? 'We could not read the number. Send it anyway; we will check it.'
                        : 'Transaction number found: $txId',
                    key: const ValueKey('pay-shot-found'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        OutlinedButton.icon(
          key: const ValueKey('pay-pick'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(60),
            shape: const RoundedRectangleBorder(),
            textStyle: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          icon: const Icon(Icons.image_outlined),
          label: Text(shot == null ? 'Choose screenshot' : 'Choose another'),
          onPressed: busy ? null : onPick,
        ),
      ],
    );
  }
}
