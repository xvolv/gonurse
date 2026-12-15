// Makes unlock codes for GoNurse. Run from the app folder:
//
//   dart run tool/unlock.dart ABCDE-FGHIJ    -> prints the unlock code
//   dart run tool/unlock.dart --new-key      -> makes the key pair (once)
//
// The private key lives at %USERPROFILE%\.gonurse\unlock_key and must never
// go into git. Back it up: without it no new codes can be made for phones
// running the current app.
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

File get _keyFile => File(
  '${Platform.environment['USERPROFILE'] ?? Platform.environment['HOME']}'
  '/.gonurse/unlock_key',
);

// Same text the app checks (lib/features/access/access.dart).
List<int> _message(String deviceCode) => utf8.encode(
  'gonurse:v1:${deviceCode.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '')}',
);

Future<void> main(List<String> args) async {
  final algo = Ed25519();
  if (args.isEmpty) {
    stderr.writeln(
      'Usage: dart run tool/unlock.dart <DEVICE-CODE> | --new-key',
    );
    exit(64);
  }
  if (args.first == '--new-key') {
    if (_keyFile.existsSync()) {
      stderr.writeln('A key already exists at ${_keyFile.path}. Not replaced.');
      exit(1);
    }
    final pair = await algo.newKeyPair();
    final seed = await pair.extractPrivateKeyBytes();
    final public = await pair.extractPublicKey();
    _keyFile.parent.createSync(recursive: true);
    _keyFile.writeAsStringSync(base64.encode(seed));
    stdout.writeln('Private key saved to ${_keyFile.path}');
    stdout.writeln('Public key (put in Access.publicKey):');
    stdout.writeln(base64.encode(public.bytes));
    return;
  }
  if (!_keyFile.existsSync()) {
    stderr.writeln('No key at ${_keyFile.path}. Run with --new-key first.');
    exit(1);
  }
  final pair = await algo.newKeyPairFromSeed(
    base64.decode(_keyFile.readAsStringSync().trim()),
  );
  final sig = await algo.sign(_message(args.first), keyPair: pair);
  stdout.writeln(base64Url.encode(sig.bytes).replaceAll('=', ''));
}
