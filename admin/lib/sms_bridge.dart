import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';

/// The Android side: the background SMS receiver for 127 and its queue.
class SmsBridge {
  static const _channel = MethodChannel('gonurse_admin/sms');

  static Future<bool> hasPermission() async =>
      await _channel.invokeMethod<bool>('hasPermission') ?? false;

  /// Shows Android's "Allow GoNurse Admin to read SMS?" question.
  static Future<bool> askPermission() async =>
      await _channel.invokeMethod<bool>('askPermission') ?? false;

  /// Gives the receiver the server address and its SMS key (from the admin
  /// function, which only answers a signed-in admin).
  static Future<void> configure() async {
    final res = await Supabase.instance.client.functions.invoke(
      'admin',
      body: {'action': 'sms_key'},
    );
    final key = (res.data as Map)['key'] as String;
    await _channel.invokeMethod('configure', {'url': supabaseUrl, 'key': key});
  }

  static Future<SmsStatus> status() async {
    final m = await _channel.invokeMapMethod<String, Object?>('status');
    return SmsStatus(
      configured: m?['configured'] as bool? ?? false,
      queued: m?['queued'] as int? ?? 0,
      lastPush: switch (m?['lastPush']) {
        final int ms when ms > 0 => DateTime.fromMillisecondsSinceEpoch(ms),
        _ => null,
      },
      lastError: m?['lastError'] as String?,
      batteryFree: m?['batteryFree'] as bool? ?? false,
    );
  }

  static Future<bool> flush() async =>
      await _channel.invokeMethod<bool>('flush') ?? false;

  /// Sends the last [days] days of Telebirr SMS from the inbox. The server
  /// skips ones it already has. Returns how many were new.
  static Future<int> scanInbox({int days = 3}) async {
    final list = await _channel.invokeListMethod<Map>('scanInbox', {
      'days': days,
    });
    if (list == null || list.isEmpty) return 0;
    final res = await Supabase.instance.client.functions.invoke(
      'admin',
      body: {
        'action': 'sms',
        'messages': [
          for (final m in list)
            {
              'sender': m['sender'],
              'body': m['body'],
              'sms_at': DateTime.fromMillisecondsSinceEpoch(
                m['at'] as int,
              ).toUtc().toIso8601String(),
            },
        ],
      },
    );
    final results = (res.data as Map)['results'] as List;
    return results.where((r) => (r as Map)['saved'] == true).length;
  }

  static Future<void> openBatterySettings() =>
      _channel.invokeMethod('openBatterySettings');

  static Future<void> openAppSettings() =>
      _channel.invokeMethod('openAppSettings');
}

class SmsStatus {
  final bool configured;
  final int queued;
  final DateTime? lastPush;
  final String? lastError;
  final bool batteryFree;

  const SmsStatus({
    required this.configured,
    required this.queued,
    required this.lastPush,
    required this.lastError,
    required this.batteryFree,
  });
}
