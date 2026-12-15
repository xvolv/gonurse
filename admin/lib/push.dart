// The server sends to classic FCM registration tokens (HTTP v1 `token`),
// so this keeps getToken/onTokenRefresh, still supported though deprecated
// in favour of the newer installation-ID registration.
// ignore_for_file: deprecated_member_use
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'api.dart';
import 'payments_screen.dart';

/// Shared so alerts can open a payment from anywhere.
final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Registers this phone for payment alerts and handles taps on them.
/// Called once signed in.
Future<void> setUpPush() async {
  final fcm = FirebaseMessaging.instance;
  await fcm.requestPermission();
  if (await fcm.getToken() case final token?) await _save(token);
  fcm.onTokenRefresh.listen(_save);

  // Tapped while the app was closed, or in the background.
  if (await fcm.getInitialMessage() case final m?) _open(m);
  FirebaseMessaging.onMessageOpenedApp.listen(_open);

  // While the app is open Android shows nothing, so show a bar.
  FirebaseMessaging.onMessage.listen((m) {
    final n = m.notification;
    if (n == null) return;
    messengerKey.currentState?.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Text('${n.title}\n${n.body ?? ''}'),
        action: m.data['payment'] == null
            ? null
            : SnackBarAction(label: 'Open', onPressed: () => _open(m)),
      ),
    );
  });
}

/// Stops alerts to this phone (on sign out).
Future<void> removePush() async {
  final token = await FirebaseMessaging.instance.getToken();
  if (token != null) {
    await db.from('admin_devices').delete().eq('token', token);
  }
}

Future<void> _save(String token) async {
  final user = db.auth.currentUser;
  if (user == null) return;
  await db.from('admin_devices').upsert({
    'token': token,
    'user_id': user.id,
    'updated_at': DateTime.now().toUtc().toIso8601String(),
  });
}

Future<void> _open(RemoteMessage m) async {
  final id = m.data['payment'];
  if (id == null) return;
  final p = await db.from('payments').select().eq('id', id).maybeSingle();
  final context = navigatorKey.currentContext;
  if (p == null || context == null || !context.mounted) return;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => PaymentSheet(p),
  );
}
