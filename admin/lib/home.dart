import 'package:flutter/material.dart';

import 'news_screen.dart';
import 'payments_screen.dart';
import 'push.dart';
import 'settings_screen.dart';
import 'sms_bridge.dart';
import 'sms_screen.dart';

/// Payments, SMS, News, Settings. Also keeps the SMS reader set up: on start and
/// whenever the app comes back, it sends any Telebirr SMS it missed.
class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _catchUp();
    setUpPush().catchError((_) {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _catchUp();
  }

  Future<void> _catchUp() async {
    try {
      if (!await SmsBridge.hasPermission() &&
          !await SmsBridge.askPermission()) {
        return;
      }
      await SmsBridge.configure();
      await SmsBridge.flush();
      await SmsBridge.scanInbox();
    } catch (_) {
      // Offline: the receiver's queue keeps them for later.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _tab,
      children: const [
        PaymentsScreen(),
        SmsScreen(),
        NewsScreen(),
        SettingsScreen(),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.payments_outlined),
          selectedIcon: Icon(Icons.payments),
          label: 'Payments',
        ),
        NavigationDestination(
          icon: Icon(Icons.sms_outlined),
          selectedIcon: Icon(Icons.sms),
          label: 'Telebirr SMS',
        ),
        NavigationDestination(
          icon: Icon(Icons.newspaper_outlined),
          selectedIcon: Icon(Icons.newspaper),
          label: 'News',
        ),
        NavigationDestination(
          icon: Icon(Icons.tune_outlined),
          selectedIcon: Icon(Icons.tune),
          label: 'Settings',
        ),
      ],
    ),
  );
}
