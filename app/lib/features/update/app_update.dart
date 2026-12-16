import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../config.dart';

const _device = MethodChannel('gonurse/device');

/// A newer GoNurse on the GitHub release than the one installed.
class AppUpdate {
  const AppUpdate(this.version, this.apkUrl);

  /// e.g. "1.1.0".
  final String version;
  final String apkUrl;
}

/// True when [latest] ("1.2.0" or "v1.2.0") is newer than [installed].
bool isNewer(String latest, String installed) {
  List<int> parts(String v) => [
    for (final p
        in v.replaceFirst(RegExp('^v'), '').split('+').first.split('.'))
      int.tryParse(p) ?? 0,
  ];
  final a = parts(latest), b = parts(installed);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

/// The installed version (null where there is no Android side, as in tests).
final installedVersionProvider = FutureProvider<String?>((ref) async {
  try {
    return await _device.invokeMethod<String>('appVersion');
  } catch (_) {
    return null;
  }
});

/// The update to offer, or null: none newer, offline, or GitHub unreachable.
final appUpdateProvider = FutureProvider<AppUpdate?>((ref) async {
  final installed = await ref.watch(installedVersionProvider.future);
  if (installed == null) return null;
  try {
    final res = await http
        .get(
          Uri.parse(latestReleaseApi),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final release = jsonDecode(res.body) as Map<String, dynamic>;
    final tag = release['tag_name'] as String? ?? '';
    if (!isNewer(tag, installed)) return null;
    final apk = (release['assets'] as List? ?? []).cast<Map>().where(
      (a) => a['name'] == releaseApkName,
    );
    if (apk.isEmpty) return null;
    return AppUpdate(
      tag.replaceFirst(RegExp('^v'), ''),
      apk.first['browser_download_url'] as String,
    );
  } catch (_) {
    return null;
  }
});

/// On Home: a newer GoNurse is out. Update downloads it in the app and
/// opens Android's installer; notes, marks and the unlock stay.
class UpdateCard extends ConsumerStatefulWidget {
  const UpdateCard({super.key});

  @override
  ConsumerState<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends ConsumerState<UpdateCard> {
  /// Download progress 0..1 while downloading, else null.
  double? _progress;
  bool _downloading = false;
  String? _error;
  File? _apk;

  Future<void> _update(AppUpdate update) async {
    setState(() {
      _downloading = true;
      _progress = null;
      _error = null;
    });
    final client = http.Client();
    try {
      final dir = Directory('${(await getTemporaryDirectory()).path}/update');
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      dir.createSync(recursive: true);
      final file = File('${dir.path}/GoNurse-${update.version}.apk');
      final res = await client
          .send(http.Request('GET', Uri.parse(update.apkUrl)))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw HttpException('${res.statusCode}');
      final total = res.contentLength ?? 0;
      var got = 0;
      final sink = file.openWrite();
      await for (final chunk in res.stream.timeout(
        const Duration(seconds: 60),
      )) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0 && mounted) setState(() => _progress = got / total);
      }
      await sink.close();
      if (total > 0 && got != total) throw const HttpException('cut off');
      _apk = file;
      await _install();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'The download stopped. Check the internet and try again.',
        );
      }
    } finally {
      client.close();
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _install() async {
    try {
      await _device.invokeMethod('installApk', _apk!.path);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open the installer.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = ref.watch(appUpdateProvider).value;
    if (update == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final button = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(48),
      shape: const RoundedRectangleBorder(),
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: DecoratedBox(
        key: const ValueKey('update-card'),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color ?? colors.surface,
          border: Border.all(color: colors.primary, width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.system_update, color: colors.primary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'GoNurse ${update.version} is ready',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Your notes, marks and unlock stay.',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              if (_downloading) ...[
                LinearProgressIndicator(value: _progress, minHeight: 6),
                const SizedBox(height: 8),
                Text(
                  _progress == null
                      ? 'Downloading...'
                      : 'Downloading ${(_progress! * 100).round()}%',
                  key: const ValueKey('update-progress'),
                ),
              ] else
                FilledButton(
                  key: const ValueKey('update-now'),
                  style: button,
                  onPressed: () => _apk != null && _error == null
                      ? _install()
                      : _update(update),
                  child: Text(
                    _apk != null && _error == null ? 'Install' : 'Update',
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: colors.error)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
