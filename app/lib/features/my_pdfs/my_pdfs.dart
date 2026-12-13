import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/providers.dart';

/// A PDF she added herself. The file is copied into the app, so it stays
/// readable offline even if the original is moved or deleted.
class MyPdf {
  final String id;
  final String name;
  final DateTime added;

  /// Where she stopped reading, and how many pages it has (0 until opened).
  final int page;
  final int pages;

  const MyPdf({
    required this.id,
    required this.name,
    required this.added,
    this.page = 1,
    this.pages = 0,
  });

  /// The copy's file name inside the app's PDF folder.
  String get fileName => '$id.pdf';

  MyPdf copyWith({String? name, int? page, int? pages}) => MyPdf(
    id: id,
    name: name ?? this.name,
    added: added,
    page: page ?? this.page,
    pages: pages ?? this.pages,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'added': added.toIso8601String(),
    'page': page,
    'pages': pages,
  };

  factory MyPdf.fromJson(Map json) => MyPdf(
    id: json['id'] as String,
    name: json['name'] as String,
    added: DateTime.parse(json['added'] as String),
    page: json['page'] as int? ?? 1,
    pages: json['pages'] as int? ?? 0,
  );
}

/// A file she picked: its name and a way to read its bytes.
class PickedPdf {
  final String name;
  final Stream<List<int>> Function() open;

  const PickedPdf(this.name, this.open);
}

/// Opens the phone's file picker for PDFs. A provider so tests can replace
/// it. Returns nothing if she cancels.
final pdfPickerProvider = Provider<Future<List<PickedPdf>> Function()>(
  (ref) => () async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    return [for (final f in files) PickedPdf(f.name, f.readAsByteStream)];
  },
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
      final sink = file.openWrite();
      try {
        await sink.addStream(p.open());
      } finally {
        await sink.close();
      }
      added = [pdf, ...added];
    }
    if (added.isNotEmpty) _save([...added, ...state]);
    return added.length;
  }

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

  Future<void> delete(MyPdf pdf) async {
    final file = await fileOf(pdf);
    if (file.existsSync()) await file.delete();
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
