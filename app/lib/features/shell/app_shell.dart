import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../activity/activity_screen.dart';
import '../courses/course_list_screen.dart';
import '../home/home_screen.dart';

/// The four places in the floating dock. Profile is in the top bar.
enum AppTab {
  home('Home', Icons.home_outlined, Icons.home),
  library('Library', Icons.local_library_outlined, Icons.local_library),
  practice('Practice', Icons.quiz_outlined, Icons.quiz),
  activity('Activity', Icons.insights_outlined, Icons.insights);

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
        bottomNavigationBar: _Dock(selected: _tab, onSelect: _select),
      ),
    );
  }
}

/// The bottom navigation as a floating pill: centred, with room on every
/// side and a soft shadow. The one rounded shape in the app (her choice).
class _Dock extends StatelessWidget {
  const _Dock({required this.selected, required this.onSelect});

  final AppTab selected;
  final ValueChanged<AppTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 6, 36, 0),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: DecoratedBox(
              decoration: const ShapeDecoration(
                shape: StadiumBorder(),
                shadows: [
                  BoxShadow(
                    color: Color(0x24000000),
                    blurRadius: 20,
                    offset: Offset(0, 6),
                  ),
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Material(
                key: const ValueKey('bottom-bar'),
                color: theme.cardTheme.color ?? colors.surface,
                shape: StadiumBorder(
                  side: BorderSide(color: colors.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      for (final t in AppTab.values)
                        Expanded(child: _DockItem(t, t == selected, onSelect)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem(this.tab, this.active, this.onSelect);

  final AppTab tab;
  final bool active;
  final ValueChanged<AppTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fg = active ? colors.primary : colors.onSurfaceVariant;
    return Semantics(
      selected: active,
      button: true,
      label: tab.label,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('tab-${tab.name}'),
          onTap: () => onSelect(tab),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: active ? colors.primaryContainer : Colors.transparent,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(active ? tab.selectedIcon : tab.icon, color: fg, size: 24),
                const SizedBox(height: 2),
                Text(
                  tab.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
