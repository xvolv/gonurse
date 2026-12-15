import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get db => Supabase.instance.client;

/// Actions that need the server's signing key go through the admin function.
Future<void> adminAction(String action, Map<String, Object?> args) async {
  final res = await db.functions.invoke(
    'admin',
    body: {'action': action, ...args},
  );
  final data = res.data;
  if (data is Map && data['error'] != null) {
    throw Exception(data['error']);
  }
}

String birr(num? n) =>
    n == null ? '-' : '${n.toStringAsFixed(n % 1 == 0 ? 0 : 2)} birr';
