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
import 'features/my_pdfs/incoming.dart';
import 'features/my_pdfs/my_pdfs.dart';
import 'features/my_pdfs/my_pdfs_screen.dart';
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
  final paid = saved != null && await Access.verify(deviceCode, saved);
  // Paid, but offline too long: locked until the app reaches the server.
  final checkInDue = paid && Access.checkInDue(uiBox);
  final unlocked = paid && !checkInDue;

  runApp(
    ProviderScope(
      overrides: [
        contentRepositoryProvider.overrideWithValue(
          ContentRepository(
            contentBox,
            loadAsset: rootBundle.loadString,
            deviceCode: deviceCode,
          ),
        ),
        uiBoxProvider.overrideWithValue(uiBox),
        deviceCodeProvider.overrideWithValue(deviceCode),
        unlockedProvider.overrideWith((ref) => unlocked),
        checkInDueProvider.overrideWith((ref) => checkInDue),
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
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    // A PDF opened with GoNurse (or shared to it) from another app: when
    // the app starts, and whenever one comes while it is open.
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeIncoming());
    listenForIncomingPdfs(_takeIncoming);
    // Unlocks a phone whose payment was approved while the app was closed
    // (or after a reinstall), and locks one the student moved away from.
    // Each check also counts as the app being opened (admin Stats).
    _checkIn();
    // Coming back to the app (Android often keeps it in memory, so this is
    // most "opens"): again, at most every 30 minutes.
    _lifecycle = AppLifecycleListener(onResume: _checkIn);
  }

  late final AppLifecycleListener _lifecycle;
  DateTime? _lastCheckIn;

  void _checkIn() {
    final now = DateTime.now();
    final last = _lastCheckIn;
    if (last != null && now.difference(last) < const Duration(minutes: 30)) {
      return;
    }
    _lastCheckIn = now;
    Future(() => ref.read(accessSyncProvider).sync());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Adds PDFs from other apps to My files. One PDF opens at once (the one
  /// she has already, if it is the same file); several are listed there.
  Future<void> _takeIncoming() async {
    final List<PickedPdf> files;
    try {
      files = await ref.read(incomingPdfsProvider)();
    } catch (_) {
      return; // no Android side (tests, Windows)
    }
    if (files.isEmpty || !mounted) return;
    final notifier = ref.read(myPdfsProvider.notifier);
    final AddResult result;
    try {
      result = await notifier.add(files);
    } catch (e) {
      _messenger.currentState?.showSnackBar(
        SnackBar(content: Text('Could not open the PDF.\n$e')),
      );
      return;
    }
    if (!mounted) return;
    final one = files.length == 1
        ? (result.added == 1
              ? notifier.newest
              : notifier.named(files.single.name))
        : null;
    final navigator = _navigator.currentState;
    if (one != null && navigator != null) {
      navigator.push(
        MaterialPageRoute(builder: (_) => MyPdfScreen(pdfId: one.id)),
      );
      if (result.added == 1) {
        _messenger.currentState?.showSnackBar(
          const SnackBar(content: Text('Saved in Library, My files')),
        );
      }
    } else if (_messenger.currentState case final m?) {
      reportAdded(m, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigator,
      scaffoldMessengerKey: _messenger,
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
