import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;

import '../../config.dart';
import '../../data/providers.dart';
import 'access.dart';

const _defaultFree = freeCourse;

/// Price, Telebirr number and the free course, set by the admin on the
/// server. Cached on the phone so the Unlock screen works offline.
class ShopSettings {
  final int price;
  final String telebirr;
  final String telegram;
  final String freeCourse;

  const ShopSettings({
    this.price = 0,
    this.telebirr = '',
    this.telegram = '',
    this.freeCourse = freeCourseDefault,
  });

  static const freeCourseDefault = _defaultFree;
  static const _key = 'shop_settings';

  factory ShopSettings.fromJson(Map json) => ShopSettings(
    price: (json['price'] as num?)?.toInt() ?? 0,
    telebirr: json['telebirr'] as String? ?? '',
    telegram: json['telegram'] as String? ?? '',
    freeCourse: json['free_course'] as String? ?? freeCourseDefault,
  );

  Map<String, Object> toJson() => {
    'price': price,
    'telebirr': telebirr,
    'telegram': telegram,
    'free_course': freeCourse,
  };

  static ShopSettings read(Box box) => switch (box.get(_key)) {
    final Map m => ShopSettings.fromJson(m),
    _ => const ShopSettings(),
  };

  void save(Box box) => box.put(_key, toJson());
}

/// Where a payment stands, as the server says.
enum PayStatus { none, pending, review, approved, rejected, moved }

class PayState {
  final PayStatus status;
  final String? reason;
  final String? txId;
  final String? unlockCode;

  const PayState(this.status, {this.reason, this.txId, this.unlockCode});

  factory PayState.fromJson(Map json) => PayState(
    PayStatus.values.asNameMap()[json['status']] ?? PayStatus.none,
    reason: json['reason'] as String?,
    txId: json['tx_id'] as String?,
    unlockCode: json['unlock_code'] as String?,
  );
}

/// A refusal the student should read (wrong number, already used...).
class PayError implements Exception {
  final String message;
  const PayError(this.message);
  @override
  String toString() => message;
}

/// Talks to the `pay` function and the settings table.
class PayApi {
  PayApi([http.Client? client]) : _client = client ?? http.Client();

  final http.Client _client;

  static const _headers = {
    'apikey': supabaseKey,
    'Content-Type': 'application/json',
  };

  Future<ShopSettings> settings() async {
    final res = await _client
        .get(
          Uri.parse('$supabaseUrl/rest/v1/settings?select=*'),
          headers: _headers,
        )
        .timeout(const Duration(seconds: 15));
    final rows = jsonDecode(res.body) as List;
    return ShopSettings.fromJson(rows.first as Map);
  }

  Future<PayState> status(String deviceCode) =>
      _call({'action': 'status', 'device_code': deviceCode});

  Future<PayState> submit({
    required String deviceCode,
    required String name,
    required String phone,
    required String txId,
  }) => _call({
    'action': 'submit',
    'device_code': deviceCode,
    'name': name,
    'phone': phone,
    'tx_id': txId,
  });

  Future<PayState> _call(Map<String, String> body) async {
    final res = await _client
        .post(
          Uri.parse('$supabaseUrl/functions/v1/pay'),
          headers: _headers,
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    final json = jsonDecode(res.body) as Map;
    if (res.statusCode != 200) {
      throw PayError(
        json['message'] as String? ?? 'Something went wrong. Try again.',
      );
    }
    return PayState.fromJson(json);
  }
}

final payApiProvider = Provider<PayApi>((ref) => PayApi());

/// The admin's settings: the cached copy at once, then the server's.
final shopSettingsProvider =
    NotifierProvider<ShopSettingsNotifier, ShopSettings>(
      ShopSettingsNotifier.new,
    );

class ShopSettingsNotifier extends Notifier<ShopSettings> {
  @override
  ShopSettings build() {
    Future(refresh);
    return ShopSettings.read(ref.read(uiBoxProvider));
  }

  Future<void> refresh() async {
    try {
      final fresh = await ref.read(payApiProvider).settings();
      fresh.save(ref.read(uiBoxProvider));
      state = fresh;
    } catch (_) {
      // Offline: keep the cached settings.
    }
  }
}

/// Asks the server about this phone and applies the answer: unlocks it when
/// a payment was approved (also after a reinstall), and locks it when the
/// admin moved the student to another phone. Silent when offline.
final accessSyncProvider = Provider<AccessSync>(AccessSync.new);

class AccessSync {
  AccessSync(this._ref);

  final Ref _ref;

  Future<PayState?> sync() async {
    try {
      final device = _ref.read(deviceCodeProvider);
      final state = await _ref.read(payApiProvider).status(device);
      final box = _ref.read(uiBoxProvider);
      await Access.saveCheckIn(box);
      _ref.read(checkInDueProvider.notifier).state = false;
      await applyPayState(box, device, state, (v) {
        _ref.read(unlockedProvider.notifier).state = v;
      });
      return state;
    } catch (_) {
      return null;
    }
  }
}

/// Saves an approved unlock code (after checking it), or clears it when the
/// phone was moved away from or the admin revoked it.
Future<void> applyPayState(
  Box box,
  String device,
  PayState state,
  void Function(bool) setUnlocked,
) async {
  if (state.status == PayStatus.approved && state.unlockCode != null) {
    if (await Access.verify(device, state.unlockCode!)) {
      await Access.saveCode(box, state.unlockCode!);
      setUnlocked(true);
    }
  } else if (state.status == PayStatus.moved ||
      state.status == PayStatus.rejected) {
    // Moved to another phone, or revoked by the admin.
    await Access.clearCode(box);
    setUnlocked(false);
  }
}
