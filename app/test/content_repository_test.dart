import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/config.dart';
import 'package:gonurse/data/content_repository.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A copy of a real notes file with a different version and course name,
/// so tests can tell which copy was loaded.
String notesJson(String id, {required int version, required String name}) {
  final json =
      jsonDecode(File('../content/${id}_notes.json').readAsStringSync())
          as Map<String, dynamic>;
  return jsonEncode({...json, 'version': version, 'course': name});
}

/// Note count of a real bundled notes file.
int realNoteCount(String id) => [
  for (final u
      in (jsonDecode(File('../content/${id}_notes.json').readAsStringSync())
              as Map)['units']
          as List)
    for (final t in u['topics'] as List) ...t['notes'] as List,
].length;

final pharmacologyNotes = realNoteCount('pharmacology');

void main() {
  late Directory dir;
  late Box box;
  final requested = <String>[];

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('gonurse_test');
    Hive.init(dir.path);
    box = await Hive.openBox(ContentRepository.boxName);
    requested.clear();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  /// An app that bundles only Pharmacology, at [bundledVersion].
  ContentRepository repo({
    required http.Client client,
    int bundledVersion = 1,
  }) => ContentRepository(
    box,
    loadAsset: (asset) async => switch (asset) {
      '${bundledContentDir}version.json' => '{"pharmacology": $bundledVersion}',
      '${bundledContentDir}pharmacology_notes.json' => notesJson(
        'pharmacology',
        version: bundledVersion,
        name: 'Bundled',
      ),
      _ => throw StateError('no asset $asset'),
    },
    deviceCode: 'TESTTEST00',
    client: client,
  );

  /// The pay function's "content" answer: [versions], and links for the
  /// courses in [open] (all by default) to notes files named 'Remote'.
  MockClient server(Map<String, int> versions, {Set<String>? open}) =>
      MockClient((req) async {
        if (req.url.path.endsWith('/functions/v1/pay')) {
          final body = jsonDecode(req.body) as Map;
          expect(body, {'action': 'content', 'device_code': 'TESTTEST00'});
          requested.add('content');
          return http.Response(
            jsonEncode({
              'versions': versions,
              'urls': {
                for (final id in versions.keys)
                  if (open == null || open.contains(id))
                    id: 'https://files.test/${notesFile(id)}?token=x',
              },
            }),
            200,
          );
        }
        final file = req.url.pathSegments.last;
        requested.add(file);
        for (final MapEntry(key: id, value: v) in versions.entries) {
          if (file == notesFile(id)) {
            return http.Response.bytes(
              utf8.encode(notesJson(id, version: v, name: 'Remote $id')),
              200,
            );
          }
        }
        return http.Response('', 404);
      });

  final offline = MockClient(
    (_) async => throw const SocketException('offline'),
  );

  test('first launch offline uses the bundled notes', () async {
    final r = repo(client: offline);
    expect(await r.courseIds(), ['pharmacology']);
    final course = (await r.load('pharmacology'))!;
    expect(course.course, 'Bundled');
    expect(course.noteCount, pharmacologyNotes);
    await expectLater(r.sync(), throwsA(isA<SocketException>()));
  });

  test(
    'newer remote version is downloaded, stored and used offline later',
    () async {
      final r = repo(client: server({'pharmacology': 2}));
      await r.load('pharmacology');
      expect(await r.sync(), ['pharmacology']);
      expect(r.localVersion('pharmacology'), 2);

      final later = repo(client: offline);
      expect((await later.load('pharmacology'))!.course, 'Remote pharmacology');
    },
  );

  test('same remote version: notes are not downloaded', () async {
    final r = repo(client: server({'pharmacology': 1}));
    await r.load('pharmacology');
    expect(await r.sync(), isEmpty);
    expect(requested, ['content']);
  });

  test('a broken download keeps the current notes', () async {
    final r = repo(
      client: MockClient(
        (req) async => req.url.path.endsWith('/pay')
            ? http.Response(
                '{"versions": {"pharmacology": 5}, "urls": {"pharmacology": '
                '"https://files.test/pharmacology_notes.json"}}',
                200,
              )
            : http.Response('{"course": "half a fi', 200),
      ),
    );
    await r.load('pharmacology');
    await expectLater(r.sync(), throwsA(anything));
    expect(r.localVersion('pharmacology'), 1);
    expect((await r.load('pharmacology'))!.course, 'Bundled');
  });

  test(
    'a newer bundled copy (app update) wins over older stored notes',
    () async {
      final r = repo(client: server({'pharmacology': 2}));
      await r.load('pharmacology');
      await r.sync();

      final updatedApp = repo(client: offline, bundledVersion: 3);
      expect((await updatedApp.load('pharmacology'))!.course, 'Bundled');
      expect(updatedApp.localVersion('pharmacology'), 3);
    },
  );

  test('a new key on the server is downloaded and becomes a course', () async {
    final r = repo(client: server({'pharmacology': 1, 'medsurg': 1}));
    expect(await r.load('medsurg'), isNull, reason: 'not on the device yet');
    expect(await r.sync(), ['medsurg']);
    expect(requested, ['content', 'medsurg_notes.json']);

    // Later, offline: it is still listed and loads.
    final later = repo(client: offline);
    expect(await later.courseIds(), ['pharmacology', 'medsurg']);
    final medsurg = (await later.load('medsurg'))!;
    expect(medsurg.course, 'Remote medsurg');
    expect(medsurg.noteCount, realNoteCount('medsurg'));
  });

  test('a locked course is not downloaded', () async {
    final r = repo(
      client: server({'pharmacology': 2, 'medsurg': 1}, open: {'pharmacology'}),
    );
    await r.load('pharmacology');
    expect(await r.sync(), ['pharmacology']);
    expect(requested, ['content', 'pharmacology_notes.json']);
    expect(await r.load('medsurg'), isNull);
  });

  ContentRepository realBundle(http.Client client) => ContentRepository(
    box,
    loadAsset: (asset) async => File(
      '../bundle/${asset.substring(bundledContentDir.length)}',
    ).readAsString(),
    deviceCode: 'TESTTEST00',
    client: client,
  );

  test('the real bundle: the free course in full, the others as outlines '
      'with the same titles and counts but no text', () async {
    final r = realBundle(offline);
    expect((await r.courseIds()).take(3), ['pharmacology', 'medsurg', 'obgyn']);
    final pharma = (await r.load('pharmacology'))!;
    expect(pharma.outline, isFalse);
    expect(pharma.noteCount, pharmacologyNotes);

    for (final id in await r.courseIds()) {
      if (id == 'pharmacology') continue;
      final outline = (await r.load(id))!;
      final full = jsonDecode(
        File('../content/${notesFile(id)}').readAsStringSync(),
      );
      expect(outline.outline, isTrue, reason: id);
      expect(outline.version, 0, reason: id);
      expect(outline.course, full['course'], reason: id);
      expect(outline.noteCount, realNoteCount(id), reason: id);
      expect(
        outline.questions.length,
        (full['questions'] as List).length,
        reason: id,
      );
      expect(
        outline.allNotes.every((n) => n.blocks.isEmpty),
        isTrue,
        reason: '$id: no note text in the app',
      );
      expect(
        outline.questions.every((q) => q.stem.isEmpty && q.options.isEmpty),
        isTrue,
        reason: '$id: no question text in the app',
      );
    }
  });

  test('once paid, an outline is replaced by the real notes', () async {
    final r = realBundle(server({'pharmacology': 1, 'medsurg': 1}));
    expect((await r.load('medsurg'))!.outline, isTrue);
    expect(await r.sync(), ['medsurg']);
    final medsurg = (await r.load('medsurg'))!;
    expect(medsurg.outline, isFalse);
    expect(medsurg.course, 'Remote medsurg');
    expect(medsurg.allNotes.first.blocks, isNotEmpty);
  });
}
