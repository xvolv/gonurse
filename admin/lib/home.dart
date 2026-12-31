import 'package:flutter/material.dart';

import 'codes_screen.dart';
import 'news_screen.dart';
import 'payments_screen.dart';
import 'push.dart';
import 'settings_screen.dart';
import 'sms_bridge.dart';
import 'sms_screen.dart';
import 'stats_screen.dart';
import 'students_screen.dart';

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
        StatsScreen(),
        StudentsScreen(),
        PaymentsScreen(),
        SmsScreen(),
        _More(),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.insights_outlined),
          selectedIcon: Icon(Icons.insights),
          label: 'Stats',
        ),
        NavigationDestination(
          icon: Icon(Icons.people_outline),
          selectedIcon: Icon(Icons.people),
          label: 'Students',
        ),
        NavigationDestination(
          icon: Icon(Icons.payments_outlined),
          selectedIcon: Icon(Icons.payments),
          label: 'Payments',
        ),
        NavigationDestination(
          icon: Icon(Icons.sms_outlined),
          selectedIcon: Icon(Icons.sms),
          label: 'SMS',
        ),
        NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
      ],
    ),
  );
}

/// News and Settings, which are opened less often.
class _More extends StatelessWidget {
  const _More();

  @override
  Widget build(BuildContext context) {
    // Each opens with its own title bar and Back.
    void open(String title, Widget screen) => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: screen,
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.newspaper_outlined),
            title: const Text('News'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open('News', const NewsScreen()),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.card_giftcard),
            title: const Text('Free access codes'),
            subtitle: const Text('One code for many testers, no phone IDs'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open('Free access codes', const CodesScreen()),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            subtitle: const Text('Price, Telebirr number, sign out'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open('Settings', const SettingsScreen()),
          ),
        ],
      ),
    );
  }
}
