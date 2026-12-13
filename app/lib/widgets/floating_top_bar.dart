import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/settings/settings_button.dart';
import 'ecg_line.dart';

/// A red top bar that floats like the bottom dock: a rounded pill with
/// room on every side and a soft shadow. Use as `Scaffold.appBar`.
class FloatingTopBar extends StatelessWidget implements PreferredSizeWidget {
  const FloatingTopBar({
    super.key,
    required this.title,
    this.actions = const [],
  });

  final Widget title;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bar = theme.appBarTheme;
    final fg = bar.foregroundColor ?? Colors.white;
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
              color: bar.backgroundColor ?? theme.colorScheme.primary,
              shape: const StadiumBorder(),
              shadows: const [
                BoxShadow(
                  color: Color(0x33000000),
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
            child: IconTheme(
              data: IconThemeData(color: fg),
              child: DefaultTextStyle(
                style: (bar.titleTextStyle ?? const TextStyle()).copyWith(
                  color: fg,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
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
    );
  }
}

/// The floating top bar of the main pages: round logo, the page name (if
/// any), a white heartbeat line, and Settings on the right.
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
        ClipOval(
          child: Image.asset(
            'assets/logo.png',
            width: 40,
            height: 40,
            fit: BoxFit.cover,
            semanticLabel: 'GoNurse',
          ),
        ),
        if (label case final label?) ...[
          const SizedBox(width: 12),
          Text(label),
        ],
        // A white heartbeat line up to Settings.
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: EcgLine(color: Colors.white.withValues(alpha: 0.85)),
          ),
        ),
      ],
    ),
    actions: const [SettingsButton()],
  );
}
