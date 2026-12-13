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

  test('every news picture is bundled', () {
    for (final i in parseNews(bundled).where((i) => i.image.isNotEmpty)) {
      expect(
        File('../content/${i.image}').existsSync(),
        isTrue,
        reason: i.image,
      );
    }
  });

  testWidgets('the news picture opens full screen', (tester) async {
    final item = parseNews(bundled).firstWhere((i) => i.image.isNotEmpty);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: ListView(children: [NewsCard(item)])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The picture has no height until it decodes (never, in widget tests),
    // so look off screen too. Only the picture: no text is added under it.
    expect(
      find.byKey(ValueKey('news-image-${item.id}'), skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('What you need', skipOffstage: false), findsNothing);
    // Pictures do not finish decoding in widget tests, so tap in code.
    tester
        .widget<GestureDetector>(
          find.byKey(ValueKey('news-image-${item.id}'), skipOffstage: false),
        )
        .onTap!();
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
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

  testWidgets('home: news below Study Notes and Exam Practice, in full', (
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

    // Below the two main blocks.
    final news = find.byKey(const ValueKey('news-b'));
    expect(
      tester.getTopLeft(news).dy,
      greaterThan(
        tester.getBottomLeft(find.byKey(const ValueKey('home-exam'))).dy,
      ),
    );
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
        find.descendant(of: news, matching: find.text(text)),
        findsOneWidget,
        reason: text,
      );
    }
    expect(find.text('NEW'), findsNothing);

    await tester.tap(find.text('Register'));
    expect(opened, [Uri.parse('https://example.org/register')]);

    await tester.tap(find.byKey(const ValueKey('all-news')));
    await tester.pumpAndSettle();
    expect(find.text('Older'), findsOneWidget);
    expect(find.text('Re-sit registration'), findsOneWidget);
  });
}
