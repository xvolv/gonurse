import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/providers.dart';
import 'access.dart';
import 'unlock_screen.dart';

/// In the top bar, next to Settings: a lock while on the free version, a
/// verified mark once paid. Either way it opens the Unlock screen.
class AccessButton extends ConsumerWidget {
  const AccessButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unlocked = ref.watch(unlockedProvider);
    return IconButton(
      key: ValueKey(unlocked ? 'access-unlocked' : 'access-locked'),
      tooltip: unlocked ? 'Unlocked' : 'Free version. Tap to unlock',
      // Unlocked: a filled light blue verified badge, white check.
      icon: unlocked
          ? const Icon(Icons.verified, color: verifiedBlue)
          : const Icon(Icons.lock_outline),
      onPressed: () => openUnlock(context),
    );
  }
}

/// On Home while on the free version: what is open and a way to unlock.
/// Closing it hides it for 3 days, then it comes back.
class FreeVersionCard extends ConsumerWidget {
  const FreeVersionCard({super.key});

  static const _hiddenKey = 'free_card_hidden_at';
  static const _hideFor = Duration(days: 3);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(unlockedProvider)) return const SizedBox.shrink();
    final box = ref.watch(uiBoxProvider);
    return ValueListenableBuilder(
      valueListenable: box.listenable(keys: [_hiddenKey]),
      builder: (context, box, _) {
        final hiddenAt = box.get(_hiddenKey) as int?;
        if (hiddenAt != null &&
            DateTime.now().difference(
                  DateTime.fromMillisecondsSinceEpoch(hiddenAt),
                ) <
                _hideFor) {
          return const SizedBox.shrink();
        }
        final colors = Theme.of(context).colorScheme;
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: DecoratedBox(
            key: const ValueKey('free-card'),
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color ?? colors.surface,
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.lock_outline, color: colors.primary, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Free version',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('free-card-close'),
                        tooltip: 'Hide for now',
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => box.put(
                          _hiddenKey,
                          DateTime.now().millisecondsSinceEpoch,
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text(
                      'One course is open. Unlock every course and every '
                      'practice question. Pay once, yours for good.',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const ValueKey('free-card-unlock'),
                    style: FilledButton.styleFrom(
                      shape: const RoundedRectangleBorder(),
                    ),
                    icon: const Icon(Icons.lock_open),
                    label: const Text('Unlock'),
                    onPressed: () => openUnlock(context),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
