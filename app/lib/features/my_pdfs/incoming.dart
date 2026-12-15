import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'my_pdfs.dart';

const _channel = MethodChannel('gonurse/incoming');

/// PDFs opened with or shared to GoNurse from another app (Telegram,
/// Files, Chrome), copied into the app's cache by MainActivity.kt and not
/// yet in My files. A provider so tests can replace it.
final incomingPdfsProvider = Provider<Future<List<PickedPdf>> Function()>(
  (ref) => () async {
    final list = await _channel.invokeListMethod<Map>('take') ?? const [];
    return [
      for (final m in list)
        PickedPdf(
          m['name'] as String,
          () => File(m['path'] as String).openRead(),
          tempCopy: m['path'] as String,
        ),
    ];
  },
);

/// Opens Android's share sheet to send the PDF at [path] as [name] (to
/// Telegram, for example). A provider so tests can replace it.
final pdfSenderProvider = Provider<Future<void> Function(String, String)>(
  (ref) =>
      (path, name) =>
          _channel.invokeMethod<void>('send', {'path': path, 'name': name}),
);

/// Calls [onArrived] when a PDF comes in while the app is already open.
void listenForIncomingPdfs(Future<void> Function() onArrived) =>
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'arrived') await onArrived();
    });
