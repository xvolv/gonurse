import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import 'pay_api.dart';

/// Locks the app to a preview until it is unlocked.
///
/// Each phone shows a short device code. After she pays, the owner turns that
/// code into an unlock code with `tool/unlock.dart`, which signs it with a
/// private key kept only on the owner's PC. The app checks the signature with
/// the public key below, offline, so codes can't be made up and a code only
/// works on the phone it was made for.
class Access {
  /// Ed25519 public key (base64) matching the private key of `tool/unlock.dart`.
  static const publicKey = 'OqhZjo+QmS0TD/Yh1GpCSji4T0hwNoUJ8JAVKqPN3Is=';

  static const _codeKey = 'unlock_code';
  static const _idKey = 'device_id';
  static const _channel = MethodChannel('gonurse/device');

  /// What gets signed for a device: the tool signs exactly the same text.
  static List<int> message(String deviceCode) =>
      utf8.encode('gonurse:v1:${normalize(deviceCode)}');

  /// Upper case, without spaces or dashes, so `abcde-fghij` matches.
  static String normalize(String code) =>
      code.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  /// This phone's code, shown as `XXXXX-XXXXX`.
  ///
  /// On Android it comes from the Android ID, so it survives a reinstall;
  /// elsewhere (and in tests) a random code is made once and saved.
  static Future<String> deviceCode(Box box) async {
    String? seed;
    try {
      seed = await _channel.invokeMethod<String>('androidId');
    } catch (_) {}
    if (seed == null || seed.isEmpty) {
      seed = box.get(_idKey) as String?;
      if (seed == null) {
        final r = Random.secure();
        seed = List.generate(
          16,
          (_) => r.nextInt(256).toRadixString(16),
        ).join();
        await box.put(_idKey, seed);
      }
    }
    final hash = await Sha256().hash(utf8.encode('gonurse-device:$seed'));
    final code = _base32(hash.bytes).substring(0, 10);
    return '${code.substring(0, 5)}-${code.substring(5)}';
  }

  /// True if [unlockCode] is a valid signature for [deviceCode].
  static Future<bool> verify(String deviceCode, String unlockCode) async {
    try {
      final sig = base64Url.decode(base64Url.normalize(unlockCode.trim()));
      if (sig.length != 64) return false;
      return await Ed25519().verify(
        message(deviceCode),
        signature: Signature(
          sig,
          publicKey: SimplePublicKey(
            base64.decode(publicKey),
            type: KeyPairType.ed25519,
          ),
        ),
      );
    } catch (_) {
      return false;
    }
  }

  static String? savedCode(Box box) => box.get(_codeKey) as String?;

  static Future<void> saveCode(Box box, String code) =>
      box.put(_codeKey, code.trim());

  static Future<void> clearCode(Box box) => box.delete(_codeKey);

  /// An unlocked phone must reach the server at least this often, so a
  /// revoke can't be dodged by staying offline.
  static const checkInDays = 14;
  static const _checkKey = 'last_check_in';

  static Future<void> saveCheckIn(Box box) =>
      box.put(_checkKey, DateTime.now().millisecondsSinceEpoch);

  /// True when the last successful check with the server is too old. A
  /// phone that never checked in starts its count now.
  static bool checkInDue(Box box) {
    final last = box.get(_checkKey) as int?;
    if (last == null) {
      saveCheckIn(box);
      return false;
    }
    final age = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(last),
    );
    return age > const Duration(days: checkInDays);
  }

  // Crockford base32: no I, L, O or U, so the code is easy to read out.
  static const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  static String _base32(List<int> bytes) {
    final out = StringBuffer();
    var buffer = 0, bits = 0;
    for (final b in bytes) {
      buffer = (buffer << 8) | b;
      bits += 8;
      while (bits >= 5) {
        out.write(_alphabet[(buffer >> (bits - 5)) & 31]);
        bits -= 5;
      }
      buffer &= (1 << bits) - 1;
    }
    return out.toString();
  }
}

/// This phone's device code. Overridden in `main()`.
/// The light blue of a verified badge (as on Telegram, Instagram and X),
/// shown once GoNurse is unlocked.
const verifiedBlue = Color(0xFF1D9BF0);

final deviceCodeProvider = Provider<String>((ref) => '');

/// Whether the app is unlocked. `main()` always overrides it with the result
/// of checking the saved code, so this default only applies in tests, which
/// mostly read whole notes; the lock's own tests override it to false.
final unlockedProvider = StateProvider<bool>((ref) => true);

/// Unlocked, but locked for now because the phone hasn't reached the server
/// in [Access.checkInDays] days. Overridden in `main()`.
final checkInDueProvider = StateProvider<bool>((ref) => false);

/// Whether a course can be opened: every course once unlocked, otherwise
/// only the free course the admin chose.
final courseOpenProvider = Provider.family<bool, String>(
  (ref, courseId) =>
      ref.watch(unlockedProvider) ||
      courseId == ref.watch(shopSettingsProvider).freeCourse,
);
