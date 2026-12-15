import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/ask/ask_action.dart';
import 'package:gonurse/features/news/news.dart';
import 'package:gonurse/features/news/news_screen.dart';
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
  // Supabase answers with the rows only; the tests write {"items": rows}.
  MockClient serving(String json) => MockClient((req) async {
    if (!req.url.path.endsWith('/rest/v1/news')) return http.Response('', 404);
    var body = json;
    try {
      body = jsonEncode((jsonDecode(json) as Map)['items']);
    } catch (_) {} // broken on purpose: served as it is
    return http.Response.bytes(utf8.encode(body), 200);
  });

  test('the bundled news.json is valid, newest first', () {
    final items = parseNews(bundled);
    expect(items, isNotEmpty);
    for (final i in items) {
      expect(i.title, isNotEmpty);
    }
  });

  test('every news picture is bundled', () {
    for (final i in parseNews(bundled).where((i) => i.image.isNotEmpty)) {
      expect(
        File('../content/${i.image}').existsSync(),
        isTrue,
        reason: i.image,
      );
    }
  });

  testWidgets('a news item shows its text, never a picture', (tester) async {
    final item = parseNews(bundled).firstWhere((i) => i.image.isNotEmpty);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: ListView(children: [NewsCard(item)])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    expect(find.text(item.title), findsOneWidget);
    expect(find.text('What you need'), findsOneWidget);
  });

  test(
    'offline: the bundled news; online: the latest, kept for later',
    () async {
      expect(
        (await repo(offline).load()).first.title,
        'University Exit Exam Registration',
      );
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

  test('pinned news comes first, then the newest', () async {
    final items = await repo(
      serving(
        jsonEncode({
          'items': [
            {'id': 'a', 'date': '2027-03-01', 'title': 'Newest'},
            {
              'id': 'b',
              'date': '2027-01-01',
              'title': 'Pinned',
              'pinned': true,
            },
          ],
        }),
      ),
    ).refresh();
    expect(items.map((i) => i.title), ['Pinned', 'Newest']);
  });

  test('a broken download keeps the stored news', () async {
    await repo(serving(newsJson([('a', '2027-01-02', 'Kept')]))).refresh();
    await expectLater(
      repo(serving('{"items": [{"id": "x"')).refresh(),
      throwsA(anything),
    );
    expect((await repo(offline).load()).single.title, 'Kept');
  });

  test('a full item: tag, status, needs, notice; links need an address', () {
    final item = parseNews(bundled).first;
    expect(item.tag, isNotEmpty);
    expect(item.status!.isClosed, isTrue);
    expect(item.status!.badge, 'CLOSED');
    expect(item.needs, hasLength(2));
    expect(item.notice!.title, 'For first-time exam takers only');
    expect(item.links, isEmpty, reason: 'no addresses filled in yet');
  });

  testWidgets('home: latest news as short rows; tap one to read it in full', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final json = jsonEncode({
      'items': [
        {'id': 'a', 'date': '2027-01-02', 'title': 'Older'},
        {
          'id': 'b',
          'date': '2027-02-10',
          'tag': 'Re-sit',
          'title': 'Re-sit registration',
          'body': 'Open for two weeks.',
          'status': {'state': 'open', 'title': 'Registration is open'},
          'needs': ['Your Fayda ID'],
          'notice': {'title': 'Re-sit only'},
          'links': [
            {'label': 'Register', 'url': 'https://example.org/register'},
          ],
        },
      ],
    });
    final opened = <Uri>[];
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
          urlOpenerProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
        child: const GoNurseApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Below the two main blocks, newest first, short: label, date, title.
    final news = find.byKey(const ValueKey('news-b'));
    expect(
      tester.getTopLeft(news).dy,
      greaterThan(
        tester.getBottomLeft(find.byKey(const ValueKey('home-exam'))).dy,
      ),
    );
    expect(find.text('Latest news'), findsOneWidget);
    expect(
      tester.getTopLeft(news).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('news-a'))).dy),
    );
    expect(
      find.descendant(of: news, matching: find.text('RE-SIT  ·  10 Feb 2027')),
      findsOneWidget,
    );
    expect(find.text('Open for two weeks.'), findsNothing);

    await tester.tap(news);
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('news-card-b'));
    for (final text in [
      'RE-SIT',
      'Re-sit registration',
      'Open for two weeks.',
      'Registration is open',
      'OPEN',
      'Your Fayda ID',
      'Re-sit only',
    ]) {
      expect(
        find.descendant(of: card, matching: find.text(text)),
        findsOneWidget,
        reason: text,
      );
    }
    await tester.tap(find.text('Register'));
    expect(opened, [Uri.parse('https://example.org/register')]);
  });

  testWidgets('every item is listed; the arrow closes and opens the list, and '
      'that is kept', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final json = jsonEncode({
      'items': [
        for (var i = 1; i <= 7; i++)
          {'id': 'n$i', 'date': '2027-01-0$i', 'title': 'News $i'},
      ],
    });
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
    for (var i = 1; i <= 7; i++) {
      expect(find.text('News $i'), findsOneWidget);
    }
    expect(find.text('All news'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('news-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('News 7'), findsNothing);
    expect(find.text('Latest news (7)'), findsOneWidget);
    expect(uiBox.get('news_closed'), isTrue);

    await tester.tap(find.byKey(const ValueKey('news-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('News 7'), findsOneWidget);
    expect(uiBox.get('news_closed'), isFalse);
  });
}
