import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../widgets/brand.dart';
import '../pdf/pdf_store.dart';
import '../news/news_screen.dart' show formatDate;
import '../pdf/pdf_reader.dart';
import 'incoming.dart';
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

/// How the list is ordered.
enum PdfSort {
  recent('Recently read'),
  name('Name'),
  added('Newest added'),
  size('Biggest first');

  const PdfSort(this.label);
  final String label;
}

/// Opens one of her PDFs in the reader.
void openMyPdf(BuildContext context, MyPdf pdf) => Navigator.of(
  context,
).push(MaterialPageRoute(builder: (_) => MyPdfScreen(pdfId: pdf.id)));

/// Sends one of her PDFs to another app (Telegram, Bluetooth, email).
Future<void> sendMyPdf(BuildContext context, WidgetRef ref, MyPdf pdf) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final file = await ref.read(myPdfsProvider.notifier).fileOf(pdf);
    await ref.read(pdfSenderProvider)(file.path, pdf.name);
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not send the PDF.\n$e')),
    );
  }
}

/// Says what adding did: "PDF added", "2 PDFs added", "Already in My
/// files: Burns".
void reportAdded(ScaffoldMessengerState messenger, AddResult r) {
  final parts = [
    if (r.added == 1) 'PDF added',
    if (r.added > 1) '${r.added} PDFs added',
    if (r.already.isNotEmpty) 'Already in My files: ${r.already.join(', ')}',
  ];
  if (parts.isEmpty) return;
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(parts.join('. '))));
}

/// Her PDFs: continue reading, add, find, sort, read, rename, delete. Also
/// the My files tab of Library.
class MyPdfsList extends ConsumerStatefulWidget {
  const MyPdfsList({super.key});

  @override
  ConsumerState<MyPdfsList> createState() => _MyPdfsListState();
}

class _MyPdfsListState extends ConsumerState<MyPdfsList> {
  static const _sortKey = 'my_pdfs_sort';
  String _search = '';

  /// The course chip chosen: null for All, '' for Not sorted.
  String? _course;

  PdfSort get _sort =>
      PdfSort.values.asNameMap()[ref.read(uiBoxProvider).get(_sortKey)] ??
      PdfSort.recent;

  Future<void> _add() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      reportAdded(
        messenger,
        await ref.read(myPdfsProvider.notifier).pickAndAdd(),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not add the PDF.\n$e')),
      );
    }
  }

  List<MyPdf> _sorted(List<MyPdf> pdfs) {
    final q = _search.toLowerCase();
    final list = [
      for (final p in pdfs)
        if (q.isEmpty || p.name.toLowerCase().contains(q))
          if (_course == null || (p.course ?? '') == _course) p,
    ];
    DateTime read(MyPdf p) => p.opened ?? p.added;
    switch (_sort) {
      case PdfSort.recent:
        list.sort((a, b) => read(b).compareTo(read(a)));
      case PdfSort.name:
        list.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case PdfSort.added:
        list.sort((a, b) => b.added.compareTo(a.added));
      case PdfSort.size:
        list.sort((a, b) => b.bytes.compareTo(a.bytes));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final pdfs = ref.watch(myPdfsProvider);
    final colors = Theme.of(context).colorScheme;
    final muted = colors.onSurfaceVariant;
    final last = [
      for (final p in pdfs)
        if (p.opened != null) p,
    ]..sort((a, b) => b.opened!.compareTo(a.opened!));
    final names = <String, String>{
      for (final c in ref.watch(coursesProvider).valueOrNull ?? const [])
        c.id: c.course.course,
    };
    // Courses that hold PDFs, in course order, and how many each.
    final counts = <String, int>{};
    for (final p in pdfs) {
      counts[p.course ?? ''] = (counts[p.course ?? ''] ?? 0) + 1;
    }
    if (_course != null && !counts.containsKey(_course)) _course = null;
    final shown = _sorted(pdfs);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (last.isNotEmpty) ...[
                _ContinueCard(last.first),
                const SizedBox(height: 16),
              ],
              FilledButton.icon(
                key: const ValueKey('add-pdf'),
                onPressed: _add,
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
                    'and read it here, even offline. You can also open a '
                    'PDF from Telegram or Files with GoNurse.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, height: 1.5, color: muted),
                  ),
                )
              else ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (pdfs.length >= 4)
                      Expanded(
                        child: TextField(
                          key: const ValueKey('pdf-find'),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'Find a PDF',
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.zero,
                            ),
                          ),
                          onChanged: (v) => setState(() => _search = v.trim()),
                        ),
                      )
                    else
                      Expanded(
                        child: Text(
                          'YOUR PDFS',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            color: colors.secondary,
                          ),
                        ),
                      ),
                    PopupMenuButton<PdfSort>(
                      key: const ValueKey('pdf-sort'),
                      tooltip: 'Order',
                      initialValue: _sort,
                      onSelected: (s) => setState(
                        () => ref.read(uiBoxProvider).put(_sortKey, s.name),
                      ),
                      itemBuilder: (_) => [
                        for (final s in PdfSort.values)
                          PopupMenuItem(value: s, child: Text(s.label)),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.sort, size: 20, color: muted),
                            const SizedBox(width: 4),
                            Text(
                              _sort.label,
                              style: TextStyle(fontSize: 13, color: muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (counts.keys.any((c) => c.isNotEmpty)) ...[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (key, label) in [
                          (null, 'All (${pdfs.length})'),
                          for (final id in names.keys)
                            if (counts[id] case final n?)
                              (id, '${names[id]} ($n)'),
                          if (counts[''] case final n?) ('', 'Not sorted ($n)'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              key: ValueKey('pdf-course-${key ?? 'all'}'),
                              shape: const RoundedRectangleBorder(),
                              label: Text(label),
                              selected: _course == key,
                              onSelected: (_) => setState(() => _course = key),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _search.isEmpty
                          ? 'No PDF here.'
                          : 'No PDF named like "$_search".',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted),
                    ),
                  )
                else
                  ListGroup(
                    children: [
                      for (final pdf in shown)
                        _PdfRow(
                          pdf,
                          courseName: _course == null
                              ? names[pdf.course]
                              : null,
                          courses: names,
                        ),
                    ],
                  ),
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

/// The first page of a PDF, small; a PDF icon until it is drawn.
class PdfThumb extends ConsumerWidget {
  const PdfThumb(this.pdf, {super.key, this.width = 44});

  final MyPdf pdf;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final file = ref.watch(pdfThumbProvider(pdf.id)).valueOrNull;
    return Container(
      width: width,
      height: width * 1.3,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: file == null
          ? Icon(Icons.picture_as_pdf_outlined, color: colors.primary)
          : Image.file(
              file,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              errorBuilder: (_, _, _) =>
                  Icon(Icons.picture_as_pdf_outlined, color: colors.primary),
            ),
    );
  }
}

/// A thin line showing how far she has read.
class _Progress extends StatelessWidget {
  const _Progress(this.value);

  final double value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 3,
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: colors.outlineVariant)),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: box.maxWidth * value.clamp(0, 1),
              child: ColoredBox(color: colors.primary),
            ),
          ],
        ),
      ),
    );
  }
}

/// The PDF she read last, to go straight back to it.
class _ContinueCard extends StatelessWidget {
  const _ContinueCard(this.pdf);

  final MyPdf pdf;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: InkWell(
        key: const ValueKey('pdf-continue'),
        onTap: () => openMyPdf(context, pdf),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              PdfThumb(pdf, width: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CONTINUE READING',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      pdf.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (pdf.pages > 0) ...[
                      _Progress(pdf.progress),
                      const SizedBox(height: 6),
                      Text(
                        'Page ${pdf.page} of ${pdf.pages}',
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: colors.outline),
            ],
          ),
        ),
      ),
    );
  }
}

enum _Action { send, course, rename, delete }

class _PdfRow extends ConsumerWidget {
  const _PdfRow(this.pdf, {this.courseName, this.courses = const {}});

  final MyPdf pdf;

  /// Shown on the row when the list isn't filtered by course.
  final String? courseName;

  /// Course ID to name, to choose from.
  final Map<String, String> courses;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final box = ref.watch(uiBoxProvider);
    final bookmarks = PdfStore.bookmarks(box, pdf.doc).length;
    final where = [
      ?courseName,
      pdf.pages > 0
          ? 'Page ${pdf.page} of ${pdf.pages}'
          : 'Added ${formatDate(pdf.added)}',
      if (pdf.bytes > 0) formatSize(pdf.bytes),
      if (bookmarks > 0) bookmarks == 1 ? '1 bookmark' : '$bookmarks bookmarks',
    ].join(' · ');
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('pdf-${pdf.id}'),
        onTap: () => openMyPdf(context, pdf),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 0, 10),
          child: Row(
            children: [
              PdfThumb(pdf),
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
                    if (pdf.pages > 0) ...[
                      const SizedBox(height: 6),
                      _Progress(pdf.progress),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<_Action>(
                key: ValueKey('pdf-menu-${pdf.id}'),
                tooltip: 'More',
                onSelected: (a) => switch (a) {
                  _Action.send => sendMyPdf(context, ref, pdf),
                  _Action.course => _chooseCourse(context, ref),
                  _Action.rename => _rename(context, ref),
                  _Action.delete => _delete(context, ref),
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: _Action.send, child: Text('Send')),
                  PopupMenuItem(
                    value: _Action.course,
                    child: Text('Put in a course'),
                  ),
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

  Future<void> _chooseCourse(BuildContext context, WidgetRef ref) async {
    final colors = Theme.of(context).colorScheme;
    // Returns ('', ) for none: a record, so "no answer" stays null.
    final chosen = await showModalBottomSheet<(String?,)>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Put "${pdf.name}" in',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final MapEntry(key: id, value: name) in courses.entries)
                ListTile(
                  key: ValueKey('pdf-put-$id'),
                  title: Text(name),
                  trailing: pdf.course == id
                      ? Icon(Icons.check, color: colors.primary)
                      : null,
                  onTap: () => Navigator.pop(sheet, (id,)),
                ),
              ListTile(
                title: const Text('No course'),
                trailing: pdf.course == null
                    ? Icon(Icons.check, color: colors.primary)
                    : null,
                onTap: () => Navigator.pop(sheet, (null,)),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null) {
      ref.read(myPdfsProvider.notifier).setCourse(pdf, chosen.$1);
    }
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
        content: Text(
          '"${pdf.name}" will be removed from GoNurse, with its bookmarks '
          'and marks.',
        ),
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
  void initState() {
    super.initState();
    // After the first frame: the list must not change while building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(myPdfsProvider.notifier).opened(_start);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pdf =
        ref
            .watch(myPdfsProvider)
            .where((p) => p.id == widget.pdfId)
            .firstOrNull ??
        _start;
    final notifier = ref.read(myPdfsProvider.notifier);
    return FutureBuilder<File>(
      future: _file,
      builder: (context, snap) {
        final file = snap.data;
        if (file == null || !file.existsSync()) {
          return Scaffold(
            appBar: PageTopBar(title: Text(pdf.name)),
            body: Center(
              child: file == null
                  ? const CircularProgressIndicator()
                  : const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'This PDF is missing. Delete it and add it again.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
            ),
          );
        }
        return PdfReaderScreen(
          onSend: () => sendMyPdf(context, ref, pdf),
          doc: 'my:${pdf.id}',
          title: pdf.name,
          file: file.path,
          initialPage: _start.page,
          pages: pdf.pages,
          onPage: (page) {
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
    );
  }
}
