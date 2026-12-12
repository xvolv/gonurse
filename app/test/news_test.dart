import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/news/news.dart';
import 'package:gonurse/main.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'settings_screen_test.dart' show FakeRepository, loadCourse;

String newsJson(List<(String, String, String)> items) => jsonEncode({
  'items': [
    for (final (id, date, title) in items)
      {'id': id, 'date': date, 'title': title, 'body': 'Body of $title.'},
  ],
});

void main() {
  final bundled = File('../content/news.json').readAsStringSync();
  late Box box;
  late Box uiBox;

  setUp(() async {
    box = await Hive.openBox('content', bytes: Uint8List(0));
    uiBox = await Hive.openBox('ui', bytes: Uint8List(0));
  });
  tearDown(() async {
    await box.close();
    await uiBox.close();
  });

  NewsRepository repo(http.Client client) =>
      NewsRepository(box, loadAsset: (_) async => bundled, client: client);

  final offline = MockClient(
    (_) async => throw const SocketException('offline'),
  );
  MockClient serving(String json) => MockClient(
    (req) async => req.url.path.endsWith('/news.json')
        ? http.Response.bytes(utf8.encode(json), 200)
        : http.Response('', 404),
  );

  test('the bundled news.json is valid, newest first', () {
    final items = parseNews(bundled);
    expect(items, isNotEmpty);
    for (final i in items) {
      expect(i.title, isNotEmpty);
    }
  });

  test(
    'offline: the bundled news; online: the latest, kept for later',
    () async {
      expect((await repo(offline).load()).first.title, 'Welcome to GoNurse');
      await expectLater(repo(offline).refresh(), throwsA(anything));

      final fresh = newsJson([
        ('a', '2027-01-02', 'Older'),
        ('b', '2027-02-10', 'Exam date announced'),
      ]);
      final items = await repo(serving(fresh)).refresh();
      expect(items.map((i) => i.title), ['Exam date announced', 'Older']);
      expect((await repo(offline).load()).first.title, 'Exam date announced');
    },
  );

  test('a broken download keeps the stored news', () async {
    await repo(serving(newsJson([('a', '2027-01-02', 'Kept')]))).refresh();
    await expectLater(
      repo(serving('{"items": [{"id": "x"')).refresh(),
      throwsA(anything),
    );
    expect((await repo(offline).load()).single.title, 'Kept');
  });

  testWidgets('home shows the latest news as NEW until the news is opened', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final json = newsJson([
      ('a', '2027-01-02', 'Older'),
      ('b', '2027-02-10', 'Exam date announced'),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contentRepositoryProvider.overrideWithValue(
            FakeRepository({'pharmacology': loadCourse('pharmacology')}),
          ),
          uiBoxProvider.overrideWithValue(uiBox),
          newsRepositoryProvider.overrideWithValue(
            NewsRepository(
              box,
              loadAsset: (_) async => bundled,
              client: serving(json),
            ),
          ),
        ],
        child: const GoNurseApp(),
      ),
    );
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('home-news'));
    expect(
      find.descendant(of: card, matching: find.text('Exam date announced')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('NEW')),
      findsOneWidget,
    );

    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('Exam date announced'), findsOneWidget);
    expect(find.text('Body of Older.'), findsOneWidget);
    expect(find.text('10 FEB 2027'), findsOneWidget);
    expect(find.text('NEW'), findsNWidgets(2));

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.descendant(of: card, matching: find.text('NEW')), findsNothing);
  });
}
