import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

/// What the PDF view shows and how it reports back.
class PdfViewConfig {
  const PdfViewConfig({
    this.asset,
    this.file,
    required this.initialPage,
    required this.onPageChanged,
    this.onPageCount,
    this.controller,
    this.pagePaint = const [],
    this.night = false,
    this.customizeMenu,
  }) : assert((asset == null) != (file == null), 'give asset or file');

  /// A bundled PDF, or [file], a PDF on the phone.
  final String? asset;
  final String? file;
  final int initialPage;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int>? onPageCount;

  /// Lets the reader move, search and draw on the pages.
  final PdfViewerController? controller;

  /// Painted over each page: her marks, search matches.
  final List<PdfViewerPagePaintCallback> pagePaint;

  /// Dark pages for reading at night.
  final bool night;

  /// Adds to the menu shown on selected text (Copy): Ask AI.
  final PdfViewerContextMenuUpdateMenuItemsFunction? customizeMenu;
}

typedef PdfViewBuilder = Widget Function(PdfViewConfig config);

/// Builds the PDF view. A provider so widget tests (which have no PDFium)
/// can replace it.
final pdfViewBuilderProvider = Provider<PdfViewBuilder>((ref) => _pdfrxView);

/// Turns the page's colours around (white paper to black, black text to
/// white) and keeps colours roughly their own hue.
const _nightFilter = ColorFilter.matrix([
  -0.8, 0, 0, 0, 230, //
  0, -0.8, 0, 0, 230,
  0, 0, -0.8, 0, 230,
  0, 0, 0, 1, 0,
]);

Widget _pdfrxView(PdfViewConfig c) {
  final params = PdfViewerParams(
    onViewerReady: (document, _) => c.onPageCount?.call(document.pages.length),
    backgroundColor: c.night ? const Color(0xFF121212) : Colors.grey.shade300,
    margin: 6,
    onPageChanged: (page) {
      if (page != null) c.onPageChanged(page);
    },
    pagePaintCallbacks: c.pagePaint,
    customizeContextMenuItems: c.customizeMenu,
    viewerOverlayBuilder: c.controller == null
        ? null
        : (context, size, handleLinkTap) => [
            // A handle on the right: drag it to move through a long book.
            PdfViewerScrollThumb(
              controller: c.controller!,
              orientation: ScrollbarOrientation.right,
              thumbSize: const Size(44, 26),
              thumbBuilder: (context, thumbSize, pageNumber, controller) =>
                  DecoratedBox(
                    // White with black text; at night the filter makes it
                    // dark with light text.
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(
                        color: ink(const Color(0xFFD12824), c.night),
                      ),
                    ),
                    child: Center(
                      child: Text(
                        pageNumber?.toString() ?? '',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ),
            ),
          ],
    loadingBannerBuilder: (context, _, _) =>
        const Center(child: CircularProgressIndicator()),
    errorBannerBuilder: (context, error, _, _) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Could not open this file.\n$error',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
  final viewer = c.asset != null
      ? PdfViewer.asset(
          c.asset!,
          controller: c.controller,
          initialPageNumber: c.initialPage,
          params: params,
        )
      : PdfViewer.file(
          c.file!,
          controller: c.controller,
          initialPageNumber: c.initialPage,
          params: params,
        );
  return c.night
      ? ColorFiltered(colorFilter: _nightFilter, child: viewer)
      : viewer;
}

/// The colour to paint so that [color] shows: at [night] the night filter
/// turns colours around, so paint the colour it turns into [color].
Color ink(Color color, bool night) {
  if (!night) return color;
  int back(double v) => ((230 - v * 255) / 0.8).round().clamp(0, 255);
  return Color.fromARGB(
    (color.a * 255).round(),
    back(color.r),
    back(color.g),
    back(color.b),
  );
}

/// The night filter, so tests can find it.
ui.ColorFilter get nightFilter => _nightFilter;
