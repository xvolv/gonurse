import 'package:flutter/material.dart';

import 'api.dart';
import 'config.dart';
import 'push.dart';

/// What students see on the Unlock screen, and which course is free.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _price = TextEditingController();
  final _telebirr = TextEditingController();
  final _telegram = TextEditingController();
  String _free = 'pharmacology';
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await db.from('settings').select().single();
    if (!mounted) return;
    setState(() {
      _price.text = '${s['price']}';
      _telebirr.text = '${s['telebirr']}';
      _telegram.text = '${s['telegram']}';
      _free = s['free_course'] as String;
      _loaded = true;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    String message = 'Saved. Students see it next time they open Unlock.';
    try {
      await db
          .from('settings')
          .update({
            'price': int.tryParse(_price.text.trim()) ?? 0,
            'telebirr': _telebirr.text.trim(),
            'telegram': _telegram.text.trim().replaceFirst('@', ''),
            'free_course': _free,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', 1);
    } catch (e) {
      message = 'Failed: $e';
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    const border = OutlineInputBorder(borderRadius: BorderRadius.zero);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          TextField(
            controller: _price,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Price (birr)',
              border: border,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _telebirr,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Telebirr number students pay to',
              border: border,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _telegram,
            decoration: const InputDecoration(
              labelText: 'Telegram username for help (optional)',
              border: border,
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _free,
            decoration: const InputDecoration(
              labelText: 'Free course',
              border: border,
            ),
            items: [
              for (final MapEntry(:key, :value) in courseIds.entries)
                DropdownMenuItem(value: key, child: Text(value)),
            ],
            onChanged: (v) => setState(() => _free = v ?? _free),
          ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: const RoundedRectangleBorder(),
            ),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving' : 'Save'),
          ),
          const SizedBox(height: 32),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              shape: const RoundedRectangleBorder(),
            ),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
            onPressed: () async {
              await removePush().catchError((_) {});
              await db.auth.signOut();
            },
          ),
        ],
      ),
    );
  }
}
