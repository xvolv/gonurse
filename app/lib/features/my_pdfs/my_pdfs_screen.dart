import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/brand.dart';
import '../news/news_screen.dart' show formatDate;
import '../pdf/pdf_screen.dart';
import 'my_pdfs.dart';
import '../../widgets/floating_top_bar.dart';

/// "850 KB", "4.2 MB", "1.3 GB".
String formatSize(int bytes) {
  const kb = 1024, mb = kb * 1024, gb = mb * 1024;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(1)} GB';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  return '${(bytes / kb).ceil()} KB';
}

/// PDFs she added from her phone, as a page of its own.
class MyPdfsScreen extends StatelessWidget {
  const MyPdfsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: PageTopBar(title: const Text('My PDFs')),
    body: const MyPdfsList(),
  );
}

/// Her PDFs: add, read, rename, delete. Also the My files tab of Library.
class MyPdfsList extends ConsumerWidget {
  const MyPdfsList({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final n = await ref.read(myPdfsProvider.notifier).pickAndAdd();
      if (n > 0) {
        messenger.showSnackBar(
          SnackBar(content: Text(n == 1 ? 'PDF added' : '$n PDFs added')),
        );
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not add the PDF.\n$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pdfs = ref.watch(myPdfsProvider);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                key: const ValueKey('add-pdf'),
                onPressed: () => _add(context, ref),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.upload_file),
                label: const Text(
                  'Add a PDF from your phone',
                  style: TextStyle(fontSize: 16),
                ),
              ),
              if (pdfs.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 32, 8, 0),
                  child: Text(
                    'Add any PDF, such as a handout, a past paper or a book, '
                    'and read it here, even offline.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, height: 1.5, color: muted),
                  ),
                )
              else ...[
                const SectionLabel('Your PDFs'),
                ListGroup(children: [for (final pdf in pdfs) _PdfRow(pdf)]),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                  child: Text(
                    key: const ValueKey('pdf-total'),
                    'Your PDFs use ${formatSize(pdfs.fold(0, (n, p) => n + p.bytes))} '
                    'of the phone\'s storage. Delete ones you no longer '
                    'need to free space.',
                    style: TextStyle(fontSize: 13, height: 1.4, color: muted),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

enum _Action { rename, delete }

class _PdfRow extends ConsumerWidget {
  const _PdfRow(this.pdf);

  final MyPdf pdf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final where = [
      pdf.pages > 0
          ? 'Page ${pdf.page} of ${pdf.pages}'
          : 'Added ${formatDate(pdf.added)}',
      if (pdf.bytes > 0) formatSize(pdf.bytes),
    ].join(' · ');
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('pdf-${pdf.id}'),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => MyPdfScreen(pdfId: pdf.id))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 0, 10),
          child: Row(
            children: [
              Icon(Icons.picture_as_pdf_outlined, color: colors.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pdf.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      where,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_Action>(
                key: ValueKey('pdf-menu-${pdf.id}'),
                tooltip: 'More',
                onSelected: (a) => switch (a) {
                  _Action.rename => _rename(context, ref),
                  _Action.delete => _delete(context, ref),
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: _Action.rename, child: Text('Rename')),
                  PopupMenuItem(value: _Action.delete, child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(pdf.name),
    );
    if (name != null) ref.read(myPdfsProvider.notifier).rename(pdf, name);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this PDF?'),
        content: Text('"${pdf.name}" will be removed from GoNurse.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true) await ref.read(myPdfsProvider.notifier).delete(pdf);
  }
}

/// Owns its text box, so the box lives until the dialog has closed.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog(this.name);

  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: const Text('Save'),
      ),
    ],
  );
}

/// Reads one of her PDFs, opening where she stopped.
class MyPdfScreen extends ConsumerStatefulWidget {
  const MyPdfScreen({super.key, required this.pdfId});

  final String pdfId;

  @override
  ConsumerState<MyPdfScreen> createState() => _MyPdfScreenState();
}

class _MyPdfScreenState extends ConsumerState<MyPdfScreen> {
  late final MyPdf _start = _pdf!;
  late final Future<File> _file = ref
      .read(myPdfsProvider.notifier)
      .fileOf(_start);

  MyPdf? get _pdf =>
      ref.read(myPdfsProvider).where((p) => p.id == widget.pdfId).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final pdf =
        ref
            .watch(myPdfsProvider)
            .where((p) => p.id == widget.pdfId)
            .firstOrNull ??
        _start;
    final notifier = ref.read(myPdfsProvider.notifier);
    return Scaffold(
      appBar: PageTopBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              pdf.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16),
            ),
            if (pdf.pages > 0)
              Text(
                'Page ${pdf.page} of ${pdf.pages}',
                style: const TextStyle(fontSize: 13),
              ),
          ],
        ),
      ),
      body: FutureBuilder<File>(
        future: _file,
        builder: (context, snap) {
          final file = snap.data;
          if (file == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!file.existsSync()) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'This PDF is missing. Delete it and add it again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16),
                ),
              ),
            );
          }
          return ref.watch(pdfViewBuilderProvider)(
            file: file.path,
            initialPage: _start.page,
            onPageChanged: (page) {
              if (mounted && page != _pdf?.page) {
                notifier.setPage(pdf, page: page);
              }
            },
            onPageCount: (pages) {
              if (mounted && pages != _pdf?.pages) {
                notifier.setPage(pdf, pages: pages);
              }
            },
          );
        },
      ),
    );
  }
}
