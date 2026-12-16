import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/access/access.dart';
import 'package:gonurse/features/access/pay_api.dart';
import 'package:gonurse/features/access/unlock_screen.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const studentSms =
    'Dear Abebe You have transferred ETB 100.00 to Sara (2519****2035) on '
    '15/12/2026 22:32:03. Your transaction number is DLF8MEEZVM. Your '
    'current balance is ETB 12.00. https://transactioninfo.ethiotelecom.et/'
    'receipt/DLF8MEEZVM';

const amharicSms =
    'ውድ ደንበኛ ብር 100.00 ወደ ሳራ (2519****2035) አስተላልፈዋል። የግብይት ቁጥርዎ '
    'DLF8MEEZVM ነው።';

/// A 1x1 PNG.
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  group('findTxId', () {
    test('their own SMS, the Amharic SMS, the receipt link', () {
      expect(findTxId(studentSms), 'DLF8MEEZVM');
      expect(findTxId(amharicSms), 'DLF8MEEZVM');
      expect(
        findTxId('https://transactioninfo.ethiotelecom.et/receipt/DLF8MEEZVM'),
        'DLF8MEEZVM',
      );
      expect(findTxId('dlf8meezvm'), 'DLF8MEEZVM');
    });

    test('text without a number finds nothing', () {
      expect(findTxId('I paid 100 birr yesterday'), isNull);
      expect(findTxId('251912345678'), isNull);
      expect(findTxId(''), isNull);
    });
  });

  group('Unlock screen', () {
    late Box box;
    late List<Map> sent;
    late Map<String, Object?> answer;
    late String readText;

    setUp(() async {
      box = await Hive.openBox('ui', bytes: Uint8List(0));
      sent = [];
      answer = {'status': 'none'};
      readText = '';
    });
    tearDown(() => box.close());

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/settings')) {
          return http.Response(
            jsonEncode([
              {'price': 100, 'telebirr': '0912345678', 'telegram': ''},
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        final body = jsonDecode(req.body) as Map;
        if (body['action'] == 'submit') sent.add(body);
        return http.Response(
          jsonEncode(body['action'] == 'submit' ? answer : {'status': 'none'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            uiBoxProvider.overrideWithValue(box),
            deviceCodeProvider.overrideWithValue('TEST000000'),
            unlockedProvider.overrideWith((ref) => false),
            payApiProvider.overrideWithValue(PayApi(client)),
            screenshotPickerProvider.overrideWithValue(() async => png),
            screenshotReaderProvider.overrideWithValue((_) async => readText),
          ],
          child: const MaterialApp(home: UnlockScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> fillContact(WidgetTester tester) async {
      await tester.enterText(find.byKey(const ValueKey('pay-name')), 'Abebe');
      await tester.enterText(
        find.byKey(const ValueKey('pay-phone')),
        '0911223344',
      );
    }

    /// Copies [text] (as from the SMS app) and taps Paste.
    Future<void> paste(WidgetTester tester, String text) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.getData' ? {'text': text} : null,
      );
      await tester.tap(find.byKey(const ValueKey('pay-paste')));
      await tester.pumpAndSettle();
    }

    Future<void> send(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const ValueKey('pay-submit')));
      await tester.tap(find.byKey(const ValueKey('pay-submit')));
      await tester.pumpAndSettle();
    }

    testWidgets('paste the SMS: the number shows, and the whole text is sent', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Unlock GoNurse'), findsOneWidget);
      await paste(tester, studentSms);
      expect(find.text('DLF8MEEZVM'), findsOneWidget);
      expect(find.text('Paste again'), findsOneWidget);

      answer = {'status': 'pending', 'tx_id': 'DLF8MEEZVM'};
      await fillContact(tester);
      await send(tester);
      expect(sent.single['sms_text'], studentSms);
      expect(sent.single.containsKey('screenshot'), isFalse);
      expect(find.byKey(const ValueKey('pay-waiting')), findsOneWidget);
      expect(find.text('Your payment is being confirmed'), findsOneWidget);
    });

    testWidgets('a message without a number is not sent', (tester) async {
      await open(tester);
      await paste(tester, 'I paid 100 birr');
      expect(find.text('No transaction number found'), findsOneWidget);
      await fillContact(tester);
      await send(tester);
      expect(sent, isEmpty);
      expect(find.byKey(const ValueKey('pay-error')), findsOneWidget);
    });

    testWidgets('a screenshot: shown, then sent as a picture', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('proof-screenshot')));
      await tester.pump();
      await fillContact(tester);
      await send(tester);
      expect(sent, isEmpty, reason: 'no picture chosen yet');
      expect(find.text('Choose a screenshot first.'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('pay-pick')));
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('pay-pick')));
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
          if (find.byKey(const ValueKey('pay-shot')).evaluate().isNotEmpty) {
            break;
          }
        }
      });
      expect(find.byKey(const ValueKey('pay-shot')), findsOneWidget);

      answer = {'status': 'review', 'screenshot': true};
      await send(tester);
      final pic = base64Decode(sent.single['screenshot'] as String);
      expect(pic.sublist(0, 4), [0x89, 0x50, 0x4e, 0x47], reason: 'a PNG');
      expect(sent.single.containsKey('sms_text'), isFalse);
      expect(sent.single.containsKey('screenshot_text'), isFalse);
      expect(find.text('We are checking your payment'), findsOneWidget);
    });

    testWidgets('a receipt screenshot: the number is read and sent with it', (
      tester,
    ) async {
      // What the text reader gives for the Telebirr receipt screen.
      readText =
          'Successful\n-101.00 (ETB)\nTransaction Time:\n2026/12/15 22:59:01\n'
          'Transaction To:\nferuza\nTransaction Number:\nDLF7MF75XP';
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('proof-screenshot')));
      await tester.pump();
      await fillContact(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('pay-pick')));
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
          if (find.byKey(const ValueKey('pay-shot')).evaluate().isNotEmpty) {
            break;
          }
        }
      });
      expect(find.text('Transaction number found: DLF7MF75XP'), findsOneWidget);
      answer = {'status': 'pending', 'tx_id': 'DLF7MF75XP'};
      await send(tester);
      expect(sent.single['screenshot_text'], readText);
      expect(sent.single['screenshot'], isNotNull);
    });

    testWidgets('name and phone are needed', (tester) async {
      await open(tester);
      await paste(tester, studentSms);
      await send(tester);
      expect(sent, isEmpty);
      expect(find.text('Enter your name and phone number.'), findsOneWidget);
    });
  });
}
