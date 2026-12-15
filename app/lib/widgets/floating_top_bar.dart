import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'segment_text.dart';
import '../features/access/access_button.dart';

import '../features/settings/settings_button.dart';
import '../features/shell/app_shell.dart';
import 'ecg_line.dart';

/// A white top bar that floats like the bottom dock: a rounded pill with
/// room on every side and a soft shadow. Use as `Scaffold.appBar`.
class FloatingTopBar extends StatelessWidget implements PreferredSizeWidget {
  const FloatingTopBar({
    super.key,
    required this.title,
    this.actions = const [],
    this.padding = const EdgeInsets.fromLTRB(14, 6, 6, 6),
  });

  final Widget title;
  final List<Widget> actions;
  final EdgeInsets padding;

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bar = theme.appBarTheme;
    final colors = theme.colorScheme;
    // Red icons and buttons, dark title, on a white pill.
    final fg = colors.primary;
    // The page shows behind the status bar now, so its icons go dark on
    // the light theme.
    final overlay = theme.brightness == Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(statusBarColor: Colors.transparent),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: DecoratedBox(
            key: const ValueKey('top-bar'),
            decoration: ShapeDecoration(
              color: theme.cardTheme.color ?? colors.surface,
              shape: StadiumBorder(
                side: BorderSide(color: colors.outlineVariant),
              ),
              shadows: const [
                BoxShadow(
                  color: Color(0x1F000000),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
                BoxShadow(
                  color: Color(0x1A000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            // Red icons and text buttons on the white pill.
            child: TextButtonTheme(
              data: TextButtonThemeData(
                style: TextButton.styleFrom(foregroundColor: fg),
              ),
              child: IconTheme(
                data: IconThemeData(color: fg),
                child: DefaultTextStyle(
                  style: (bar.titleTextStyle ?? const TextStyle()).copyWith(
                    color: colors.onSurface,
                  ),
                  child: Padding(
                    padding: padding,
                    child: Row(
                      children: [
                        Expanded(child: title),
                        ...actions,
                      ],
                    ),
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

/// The floating top bar of the main pages: round logo, the page name (if
/// any), a red heartbeat line, and Settings on the right.
class BrandTopBar extends StatelessWidget implements PreferredSizeWidget {
  const BrandTopBar({super.key, this.label});

  /// The page name, e.g. "Library". None on Home.
  final String? label;

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) => FloatingTopBar(
    title: Row(
      children: [
        // Tapping the logo goes Home, like the Home icon in the dock.
        Semantics(
          button: true,
          label: 'Home',
          child: InkWell(
            key: const ValueKey('logo-home'),
            customBorder: const CircleBorder(),
            onTap: () => AppShell.select(context, AppTab.home),
            child: ClipOval(
              child: Image.asset(
                'assets/logo.png',
                width: 40,
                height: 40,
                fit: BoxFit.cover,
                semanticLabel: 'GoNurse',
              ),
            ),
          ),
        ),
        if (label case final label?) ...[
          const SizedBox(width: 12),
          Text(label),
        ],
        // A red heartbeat line up to Settings.
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: label == null
                // Home: the slogan in small digital letters under the line.
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      EcgLine(
                        color: Theme.of(context).colorScheme.primary,
                        height: 22,
                      ),
                      const SizedBox(height: 3),
                      SegmentText(
                        'ace your exit exam',
                        key: const ValueKey('slogan'),
                        height: 8,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ],
                  )
                : EcgLine(color: Theme.of(context).colorScheme.primary),
          ),
        ),
      ],
    ),
    actions: const [AccessButton(), SettingsButton()],
  );
}

/// The floating top bar of inner pages (a course, a unit, a note, the
/// quiz, Settings…): back arrow on the left, the title centred, buttons on
/// the right, all in the same white pill as the main pages. An optional
/// [bottom] (the quiz progress) sits just under the pill.
class PageTopBar extends StatelessWidget implements PreferredSizeWidget {
  const PageTopBar({
    super.key,
    required this.title,
    this.actions = const [],
    this.bottom,
  });

  final Widget title;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize => Size.fromHeight(
    76 + (bottom == null ? 0 : bottom!.preferredSize.height + 6),
  );

  @override
  Widget build(BuildContext context) {
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final bar = FloatingTopBar(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
      title: NavigationToolbar(
        centerMiddle: true,
        middleSpacing: 8,
        leading: canPop ? const BackButton() : null,
        middle: DefaultTextStyle.merge(
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          child: title,
        ),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: actions),
      ),
    );
    if (bottom == null) return bar;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(height: 76 + MediaQuery.paddingOf(context).top, child: bar),
        Padding(
          padding: const EdgeInsets.fromLTRB(36, 0, 36, 6),
          child: bottom,
        ),
      ],
    );
  }
}
