import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

/// Body text size of the notes (one size for everyone; never below 16sp).
final bodyFontSizeProvider = Provider<double>((ref) => 18.0);

/// Light or dark theme (light by default).
final darkThemeProvider = NotifierProvider<DarkThemeNotifier, bool>(
  DarkThemeNotifier.new,
);

class DarkThemeNotifier extends Notifier<bool> {
  static const _key = 'dark_theme';

  @override
  bool build() =>
      ref.read(uiBoxProvider).get(_key, defaultValue: false) as bool;

  void set(bool dark) {
    state = dark;
    ref.read(uiBoxProvider).put(_key, dark);
  }
}
