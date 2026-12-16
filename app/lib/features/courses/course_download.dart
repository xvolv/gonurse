import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/content_repository.dart';
import '../../data/providers.dart';
import '../../widgets/floating_top_bar.dart';

/// A course she may open whose notes aren't on the phone yet: the app
/// ships with only an outline of the paid courses. Gets the notes at once;
/// without internet it says so, with a button to try again. The screen
/// that shows it rebuilds with the notes when they arrive.
class CourseDownload extends ConsumerStatefulWidget {
  const CourseDownload({super.key, required this.title});

  final String title;

  @override
  ConsumerState<CourseDownload> createState() => _CourseDownloadState();
}

class _CourseDownloadState extends ConsumerState<CourseDownload> {
  var _busy = true;
  SyncResult? _result;

  @override
  void initState() {
    super.initState();
    _get();
  }

  Future<void> _get() async {
    setState(() => _busy = true);
    final result = await ref.read(coursesProvider.notifier).checkForUpdates();
    if (mounted) {
      setState(() {
        _busy = false;
        _result = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: PageTopBar(title: Text(widget.title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              key: const ValueKey('course-download'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_busy) ...[
                  const CircularProgressIndicator(),
                  const SizedBox(height: 20),
                  const Text(
                    'Getting the notes of this course',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                ] else ...[
                  Icon(
                    _result == SyncResult.offline
                        ? Icons.wifi_off
                        : Icons.cloud_download_outlined,
                    size: 48,
                    color: colors.primary,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _result == SyncResult.offline
                        ? 'Connect to the internet'
                        : 'The notes are not here yet',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _result == SyncResult.offline
                        ? 'This course downloads once. After that it works '
                              'without internet.'
                        : 'Try again in a moment.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    key: const ValueKey('course-download-retry'),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Try again'),
                    onPressed: _get,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
