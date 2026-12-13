import 'package:flutter/material.dart';

import 'settings_screen.dart';

/// Top-bar button to her Profile (study summary and settings).
class ProfileButton extends StatelessWidget {
  const ProfileButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('profile'),
    tooltip: 'Profile',
    icon: const Icon(Icons.account_circle_outlined),
    onPressed: () => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
  );
}
