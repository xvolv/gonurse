import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/data/content_repository.dart';
import 'package:gonurse/data/providers.dart';
import 'package:gonurse/features/ask/ai_target.dart';
import 'package:gonurse/features/ask/prompt_templates.dart';
import 'package:gonurse/main.dart';
import 'package:gonurse/models/course.dart';
import 'package:hive/hive.dart';

/// Serves the real notes of both courses; [sync] behaves as told.
class FakeRepository implements ContentRepository {
  FakeRepository(this.courses);

  final Map<String, Course> courses;
  Object syncOutcome = const SocketException('offline');

  @override
  Future<List<String>> courseIds() async => courses.keys.toList();

  @override
  Future<Course?> load(String id) async => courses[id];

  @override
  int localVersion(String id) => courses[id]?.version ?? 0;

  @override
  Future<List<String>> sync() async {
    final outcome = syncOutcome;
    if (outcome is List<String>) return outcome;
    throw outcome;
  }
}

Course loadCourse(String id) => Course.fromJson(
  jsonDecode(File('../content/${id}_notes.json').readAsStringSync())
      as Map<String, dynamic>,
);

void main() {
  final courses = {
    for (final id in ['pharmacology', 'medsurg', 'obgyn']) id: loadCourse(id),
  };
  late Box uiBox;
  late FakeRepository repo;

  setUp(() async {
    uiBox = await Hive.openBox('ui', bytes: Uint8List(0));
    repo = FakeRepository(courses);
  });
  tearDown(() => uiBox.close());

  Future<void> openApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contentRepositoryProvider.overrideWithValue(repo),
          uiBoxProvider.overrideWithValue(uiBox),
        ],
        child: const GoNurseApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('home: Study Notes and Exam Practice', (tester) async {
    await openApp(tester);
    expect(find.text('Study Notes'), findsOneWidget);
    expect(find.text('Exam Practice'), findsOneWidget);
  });

  final summary = find.byKey(const ValueKey('study-summary'));

  Future<ProviderContainer> openSettings(WidgetTester tester) async {
    await openApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-profile')));
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(summary));
  }

  testWidgets('dark theme switches the whole app and is saved', (tester) async {
    await openSettings(tester);
    Brightness brightness() =>
        Theme.of(tester.element(find.text('Theme'))).brightness;
    expect(brightness(), Brightness.light);

    await tester.tap(find.byKey(const ValueKey('theme-toggle')));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    expect(uiBox.get('dark_theme'), true);
  });

  testWidgets('AI for explanations: ChatGPT by default, DeepSeek saved', (
    tester,
  ) async {
    final container = await openSettings(tester);
    expect(container.read(aiTargetProvider), AiTarget.chatGpt);
    await tester.tap(find.text('DeepSeek'));
    await tester.pumpAndSettle();
    expect(container.read(aiTargetProvider), AiTarget.deepSeek);
    expect(uiBox.get('ai_target'), 'deepSeek');
  });

  testWidgets('edit a prompt template, then reset it', (tester) async {
    final container = await openSettings(tester);
    await tester.tap(find.text('Prompt: Quiz me'));
    await tester.pumpAndSettle();

    // Without {text} it cannot be saved.
    await tester.enterText(find.byType(TextField), 'Quiz me on {topic}');
    await tester.pump();
    expect(find.text('Keep {text} in the prompt'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    await tester.enterText(find.byType(TextField), 'Quiz me: {text}');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      container.read(promptTemplatesProvider)[AskMode.quiz],
      'Quiz me: {text}',
    );
    expect(uiBox.get('prompt_quiz'), 'Quiz me: {text}');
    expect(find.text('Edited'), findsOneWidget);

    await tester.tap(find.text('Prompt: Quiz me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset to default'));
    await tester.pumpAndSettle();
    expect(
      container.read(promptTemplatesProvider)[AskMode.quiz],
      AskMode.quiz.defaultTemplate,
    );
    expect(uiBox.get('prompt_quiz'), isNull);
  });

  testWidgets('check for updated notes reports the result', (tester) async {
    await openSettings(tester);
    await tester.tap(find.text('Check for updated notes'));
    await tester.pumpAndSettle();
    expect(
      find.text('No internet. Your saved notes still work.'),
      findsOneWidget,
    );

    repo.syncOutcome = <String>[];
    ScaffoldMessenger.of(tester.element(summary)).clearSnackBars();
    await tester.tap(find.text('Check for updated notes'));
    await tester.pumpAndSettle();
    expect(find.text('Your notes are up to date.'), findsOneWidget);
  });
}
