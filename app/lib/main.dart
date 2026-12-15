import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

import 'data/content_repository.dart';
import 'data/providers.dart';
import 'data/settings.dart';
import 'features/access/access.dart';
import 'features/access/pay_api.dart';
import 'features/shell/app_shell.dart';
import 'features/news/news.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // App data goes in the app-support folder (AppData on Windows), not in
  // Documents, which is often synced by OneDrive.
  Hive.init((await getApplicationSupportDirectory()).path);
  final contentBox = await Hive.openBox(ContentRepository.boxName);
  final uiBox = await Hive.openBox('ui');
  final deviceCode = await Access.deviceCode(uiBox);
  final saved = Access.savedCode(uiBox);
  final unlocked = saved != null && await Access.verify(deviceCode, saved);

  runApp(
    ProviderScope(
      overrides: [
        contentRepositoryProvider.overrideWithValue(
          ContentRepository(contentBox, loadAsset: rootBundle.loadString),
        ),
        uiBoxProvider.overrideWithValue(uiBox),
        deviceCodeProvider.overrideWithValue(deviceCode),
        unlockedProvider.overrideWith((ref) => unlocked),
        newsRepositoryProvider.overrideWithValue(
          NewsRepository(contentBox, loadAsset: rootBundle.loadString),
        ),
      ],
      child: const GoNurseApp(),
    ),
  );
}

class GoNurseApp extends ConsumerStatefulWidget {
  const GoNurseApp({super.key});

  @override
  ConsumerState<GoNurseApp> createState() => _GoNurseAppState();
}

class _GoNurseAppState extends ConsumerState<GoNurseApp> {
  @override
  void initState() {
    super.initState();
    // Unlocks a phone whose payment was approved while the app was closed
    // (or after a reinstall), and locks one the student moved away from.
    Future(() => ref.read(accessSyncProvider).sync());
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GoNurse',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ref.watch(darkThemeProvider)
          ? ThemeMode.dark
          : ThemeMode.light,
      home: const AppShell(),
    );
  }
}
