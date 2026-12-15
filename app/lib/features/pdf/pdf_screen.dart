import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config.dart';
import '../../models/course.dart';
import 'pdf_reader.dart';

export 'pdf_view.dart'
    show PdfViewBuilder, PdfViewConfig, pdfViewBuilderProvider;

/// One of her source files (bundled with the app), opened at [page].
/// Back returns to the note exactly where she was.
class PdfScreen extends ConsumerStatefulWidget {
  const PdfScreen({super.key, required this.source, required this.page});

  final Source source;
  final int page;

  @override
  ConsumerState<PdfScreen> createState() => _PdfScreenState();
}

class _PdfScreenState extends ConsumerState<PdfScreen> {
  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    return PdfReaderScreen(
      doc: 'src:${source.pdfFile}',
      title: source.pdfFile,
      asset: '$sourceFilesAssetDir${source.pdfFile}',
      initialPage: widget.page.clamp(1, source.pages),
      pages: source.pages,
      unit: source.isSlide ? 'Slide' : 'Page',
    );
  }
}
