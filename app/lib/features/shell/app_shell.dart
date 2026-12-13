import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../activity/activity_screen.dart';
import '../courses/course_list_screen.dart';
import '../home/home_screen.dart';
import '../settings/settings_screen.dart';

/// The five places at the bottom of every screen.
enum AppTab {
  home('Home', Icons.home_outlined, Icons.home),
  library('Library', Icons.local_library_outlined, Icons.local_library),
  practice('Practice', Icons.quiz_outlined, Icons.quiz),
  activity('Activity', Icons.insights_outlined, Icons.insights),
  profile('Profile', Icons.person_outline, Icons.person);

  const AppTab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// The bottom bar and one page stack per tab. Each tab keeps its own
/// history, so going to Practice and back to Library returns her to the
/// same note. Tapping the tab she is on goes back to its first page.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  /// Switches to [tab] from anywhere inside the shell, and optionally back
  /// to that tab's first page.
  static void select(BuildContext context, AppTab tab, {bool toRoot = false}) =>
      context.findAncestorStateOfType<_AppShellState>()?._select(
        tab,
        toRoot: toRoot,
      );

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppTab _tab = AppTab.home;
  final _navigators = {
    for (final t in AppTab.values) t: GlobalKey<NavigatorState>(),
  };

  void _select(AppTab tab, {bool toRoot = false}) {
    if (tab == _tab || toRoot) {
      _navigators[tab]!.currentState?.popUntil((r) => r.isFirst);
    }
    setState(() => _tab = tab);
  }

  static Widget _root(AppTab tab) => switch (tab) {
    AppTab.home => const HomeScreen(),
    AppTab.library => const CourseListScreen(mode: StudyMode.read),
    AppTab.practice => const CourseListScreen(mode: StudyMode.exam),
    AppTab.activity => const ActivityScreen(),
    AppTab.profile => const SettingsScreen(),
  };

  /// Android back: first back within the tab, then to Home, then out.
  void _back() {
    final nav = _navigators[_tab]!.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
    } else if (_tab != AppTab.home) {
      setState(() => _tab = AppTab.home);
    } else {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab.index,
          children: [
            for (final t in AppTab.values)
              // Only the visible tab takes taps and keyboard focus.
              TickerMode(
                enabled: t == _tab,
                child: Navigator(
                  key: _navigators[t],
                  onGenerateRoute: (settings) =>
                      MaterialPageRoute(builder: (_) => _root(t)),
                ),
              ),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          child: NavigationBar(
            key: const ValueKey('bottom-bar'),
            selectedIndex: _tab.index,
            onDestinationSelected: (i) => _select(AppTab.values[i]),
            destinations: [
              for (final t in AppTab.values)
                NavigationDestination(
                  key: ValueKey('tab-${t.name}'),
                  icon: Icon(t.icon),
                  selectedIcon: Icon(t.selectedIcon),
                  label: t.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
