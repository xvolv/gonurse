import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get db => Supabase.instance.client;

/// Actions that need the server's signing key go through the admin function.
Future<void> adminAction(String action, Map<String, Object?> args) =>
    adminCall(action, args);

/// Like [adminAction], with the server's answer.
Future<Map> adminCall(String action, Map<String, Object?> args) async {
  final res = await db.functions.invoke(
    'admin',
    body: {'action': action, ...args},
  );
  final data = res.data;
  if (data is Map && data['error'] != null) {
    throw Exception(data['error']);
  }
  return data is Map ? data : const {};
}

String birr(num? n) =>
    n == null ? '-' : '${n.toStringAsFixed(n % 1 == 0 ? 0 : 2)} birr';

/// Renews the login token if it has run out (or nearly), and gives the new
/// one to the live connection.
Future<void> renewToken() async {
  final session = db.auth.currentSession;
  if (session == null) return;
  if (session.isExpired) await db.auth.refreshSession();
  await db.realtime.setAuth(db.auth.currentSession?.accessToken);
}

/// Fires when the app comes back to the front.
final _resumed = StreamController<void>.broadcast();

class _ResumeWatcher with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _resumed.add(null);
  }
}

/// Call once at start, after Supabase.initialize.
void watchResume() => WidgetsBinding.instance.addObserver(_ResumeWatcher());

/// Rows of a table, kept live. While the phone sleeps the login token is not
/// renewed, so the server drops the live connection ("token has expired").
/// Then, and whenever the app comes back to the front, the token is renewed
/// and the connection opened again. The screen keeps its rows meanwhile; an
/// error is shown only if it can't load at all.
Stream<List<Map<String, dynamic>>> live(
  Stream<List<Map<String, dynamic>>> Function() open,
) {
  late final StreamController<List<Map<String, dynamic>>> out;
  StreamSubscription<List<Map<String, dynamic>>>? rows;
  StreamSubscription<void>? resumed;
  Timer? retry;
  var failures = 0;
  var loaded = false;

  void connect() {
    retry?.cancel();
    rows?.cancel();
    rows = open().listen(
      (data) {
        failures = 0;
        loaded = true;
        out.add(data);
      },
      onError: (Object e) {
        rows?.cancel();
        rows = null;
        failures++;
        if (!loaded && failures >= 3) out.addError(e);
        retry = Timer(Duration(seconds: min(30, 2 * failures)), () async {
          try {
            await renewToken();
          } catch (_) {
            // Offline: the next try renews it.
          }
          if (!out.isClosed) connect();
        });
      },
    );
  }

  out = StreamController(
    onListen: () {
      connect();
      resumed = _resumed.stream.listen((_) async {
        try {
          await renewToken();
        } catch (_) {
          // Offline: the reconnect below retries.
        }
        if (!out.isClosed) connect();
      });
    },
    onCancel: () {
      retry?.cancel();
      rows?.cancel();
      resumed?.cancel();
    },
  );
  return out.stream;
}
