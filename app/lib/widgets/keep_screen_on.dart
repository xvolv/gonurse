import 'package:flutter/services.dart';

const _channel = MethodChannel('gonurse/screen');
var _readers = 0;

/// Keeps the screen from going dark while she reads (a note or a PDF):
/// call [readingStarted] when a reader opens and [readingEnded] when it
/// closes. Counted, so a PDF opened from a note doesn't turn it off for
/// the note. Does nothing where there is no Android side (tests).
void readingStarted() {
  if (_readers++ == 0) _set(true);
}

void readingEnded() {
  if (_readers > 0 && --_readers == 0) _set(false);
}

void _set(bool on) {
  _channel.invokeMethod<void>('keepOn', on).catchError((_) {});
}
