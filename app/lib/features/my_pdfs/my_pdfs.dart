import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/providers.dart';
import '../pdf/pdf_store.dart';

/// A PDF she added herself. The file is copied into the app, so it stays
/// readable offline even if the original is moved or deleted.
class MyPdf {
  final String id;
  final String name;
  final DateTime added;

  /// Where she stopped reading, and how many pages it has (0 until opened).
  final int page;
  final int pages;

  /// Size of the copy on the phone, in bytes.
  final int bytes;

  /// When she last opened it (null: never).
  final DateTime? opened;

  const MyPdf({
    required this.id,
    required this.name,
    required this.added,
    this.page = 1,
    this.pages = 0,
    this.bytes = 0,
    this.opened,
  });

  /// How far she is, from 0 to 1 (0 until opened).
  double get progress =>
      pages <= 1 ? 0 : ((page - 1) / (pages - 1)).clamp(0, 1);

  /// Names it in the PDF store (bookmarks, marks).
  String get doc => 'my:$id';

  /// The copy's file name inside the app's PDF folder.
  String get fileName => '$id.pdf';

  MyPdf copyWith({
    String? name,
    int? page,
    int? pages,
    int? bytes,
    DateTime? opened,
  }) => MyPdf(
    id: id,
    name: name ?? this.name,
    added: added,
    page: page ?? this.page,
    pages: pages ?? this.pages,
    bytes: bytes ?? this.bytes,
    opened: opened ?? this.opened,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'added': added.toIso8601String(),
    'page': page,
    'pages': pages,
    'bytes': bytes,
    if (opened != null) 'opened': opened!.toIso8601String(),
  };

  factory MyPdf.fromJson(Map json) => MyPdf(
    id: json['id'] as String,
    name: json['name'] as String,
    added: DateTime.parse(json['added'] as String),
    page: json['page'] as int? ?? 1,
    pages: json['pages'] as int? ?? 0,
    bytes: json['bytes'] as int? ?? 0,
    opened: DateTime.tryParse(json['opened'] as String? ?? ''),
  );
}

/// A file she picked: its name and a way to read its bytes.
class PickedPdf {
  final String name;
  final Stream<List<int>> Function() open;

  /// The picker's own temporary copy (Android copies picked files into the
  /// app's cache). It is moved, not copied again, so the PDF is stored
  /// once. Never set for her original files.
  final String? tempCopy;

  const PickedPdf(this.name, this.open, {this.tempCopy});
}

/// Opens the phone's file picker for PDFs. A provider so tests can replace
/// it. Returns nothing if she cancels.
final pdfPickerProvider = Provider<Future<List<PickedPdf>> Function()>(
  (ref) => () async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    final cache = (await getTemporaryDirectory()).path;
    return [
      for (final f in files)
        PickedPdf(
          f.name,
          f.readAsByteStream,
          tempCopy: f.path != null && f.path!.startsWith(cache) ? f.path : null,
        ),
    ];
  },
);

/// Clears what the picker left in the cache. A provider so tests skip it.
final pickerCleanupProvider = Provider<Future<void> Function()>(
  (ref) => FilePicker.clearTemporaryFiles,
);

/// The folder holding the copies. A provider so tests can use a temp folder.
final myPdfDirProvider = FutureProvider<Directory>((ref) async {
  final docs = await getApplicationDocumentsDirectory();
  return Directory('${docs.path}${Platform.pathSeparator}my_pdfs')
    ..createSync(recursive: true);
});

/// Her PDFs, newest first, kept in the `ui` box.
final myPdfsProvider = NotifierProvider<MyPdfsNotifier, List<MyPdf>>(
  MyPdfsNotifier.new,
);

class MyPdfsNotifier extends Notifier<List<MyPdf>> {
  static const _key = 'my_pdfs';

  @override
  List<MyPdf> build() {
    final saved = ref.read(uiBoxProvider).get(_key) as List?;
    return [for (final m in saved ?? const []) MyPdf.fromJson(m as Map)];
  }

  void _save(List<MyPdf> list) {
    state = list;
    ref.read(uiBoxProvider).put(_key, [for (final p in list) p.toJson()]);
  }

  Future<File> fileOf(MyPdf pdf) async {
    final dir = await ref.read(myPdfDirProvider.future);
    return File('${dir.path}${Platform.pathSeparator}${pdf.fileName}');
  }

  /// Opens the picker and copies each chosen PDF in. Returns how many were
  /// added.
  Future<int> pickAndAdd() async {
    final picked = await ref.read(pdfPickerProvider)();
    var added = <MyPdf>[];
    for (final (i, p) in picked.indexed) {
      final pdf = MyPdf(
        id: '${DateTime.now().microsecondsSinceEpoch}$i',
        name: _title(p.name),
        added: DateTime.now(),
      );
      final file = await fileOf(pdf);
      try {
        await _store(p, file);
      } catch (_) {
        // Half a PDF is no use and takes space.
        if (file.existsSync()) await file.delete();
        rethrow;
      }
      added = [pdf.copyWith(bytes: file.lengthSync()), ...added];
    }
    if (added.isNotEmpty) _save([...added, ...state]);
    try {
      await ref.read(pickerCleanupProvider)();
    } catch (_) {
      // The cache is the phone's to clear; nothing she needs to know.
    }
    return added.length;
  }

  /// Moves the picker's temporary copy in (no extra space); otherwise
  /// copies the bytes.
  static Future<void> _store(PickedPdf p, File file) async {
    if (p.tempCopy case final temp?) {
      try {
        await File(temp).rename(file.path);
        return;
      } on FileSystemException {
        // A different drive: copy instead.
      }
    }
    final sink = file.openWrite();
    try {
      await sink.addStream(p.open());
    } finally {
      await sink.close();
    }
  }

  /// Space all her PDFs take on the phone.
  int get totalBytes => state.fold(0, (n, p) => n + p.bytes);

  void rename(MyPdf pdf, String name) {
    final clean = name.trim();
    if (clean.isEmpty) return;
    _save([
      for (final p in state) p.id == pdf.id ? p.copyWith(name: clean) : p,
    ]);
  }

  /// Remembers where she is, so the PDF reopens on that page.
  void setPage(MyPdf pdf, {int? page, int? pages}) {
    _save([
      for (final p in state)
        p.id == pdf.id ? p.copyWith(page: page, pages: pages) : p,
    ]);
  }

  /// Notes that she opened it now, for "Continue reading".
  void opened(MyPdf pdf) => _save([
    for (final p in state)
      p.id == pdf.id ? p.copyWith(opened: DateTime.now()) : p,
  ]);

  Future<void> delete(MyPdf pdf) async {
    final file = await fileOf(pdf);
    if (file.existsSync()) await file.delete();
    await PdfStore.forget(ref.read(uiBoxProvider), pdf.doc);
    _save([
      for (final p in state)
        if (p.id != pdf.id) p,
    ]);
  }

  /// "Burns lecture.pdf" → "Burns lecture".
  static String _title(String fileName) {
    final name = fileName.replaceFirst(
      RegExp(r'\.pdf$', caseSensitive: false),
      '',
    );
    return name.trim().isEmpty ? 'PDF' : name.trim();
  }
}
