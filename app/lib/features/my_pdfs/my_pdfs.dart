import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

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

  /// The course she put it in (a course ID), or null.
  final String? course;

  const MyPdf({
    required this.id,
    required this.name,
    required this.added,
    this.page = 1,
    this.pages = 0,
    this.bytes = 0,
    this.opened,
    this.course,
  });

  /// How far she is, from 0 to 1 (0 until opened).
  double get progress =>
      pages <= 1 ? 0 : ((page - 1) / (pages - 1)).clamp(0, 1);

  /// Names it in the PDF store (bookmarks, marks).
  String get doc => 'my:$id';

  /// The copy's file name inside the app's PDF folder.
  String get fileName => '$id.pdf';

  /// A small picture of the first page, next to the copy.
  String get thumbName => '$id.png';

  MyPdf copyWith({
    String? name,
    int? page,
    int? pages,
    int? bytes,
    DateTime? opened,
    String? course,
    bool noCourse = false,
  }) => MyPdf(
    id: id,
    name: name ?? this.name,
    added: added,
    page: page ?? this.page,
    pages: pages ?? this.pages,
    bytes: bytes ?? this.bytes,
    opened: opened ?? this.opened,
    course: noCourse ? null : course ?? this.course,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'added': added.toIso8601String(),
    'page': page,
    'pages': pages,
    'bytes': bytes,
    if (opened != null) 'opened': opened!.toIso8601String(),
    if (course != null) 'course': course,
  };

  factory MyPdf.fromJson(Map json) => MyPdf(
    id: json['id'] as String,
    name: json['name'] as String,
    added: DateTime.parse(json['added'] as String),
    page: json['page'] as int? ?? 1,
    pages: json['pages'] as int? ?? 0,
    bytes: json['bytes'] as int? ?? 0,
    opened: DateTime.tryParse(json['opened'] as String? ?? ''),
    course: json['course'] as String?,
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

/// Draws the first page of the PDF at [pdf] into a small PNG at [png].
/// False when it can't (a locked or broken file). A provider so tests
/// (which have no PDFium) can replace it.
final pdfThumbnailerProvider =
    Provider<Future<bool> Function(String pdf, String png)>(
      (ref) => _renderThumbnail,
    );

Future<bool> _renderThumbnail(String pdf, String png) async {
  await pdfrxFlutterInitialize();
  final doc = await PdfDocument.openFile(pdf);
  try {
    if (doc.pages.isEmpty) return false;
    final page = doc.pages.first;
    const w = 180;
    final h = (w * page.height / page.width).round().clamp(1, 4 * w);
    final img = await page.render(
      width: w,
      height: h,
      fullWidth: w.toDouble(),
      fullHeight: h.toDouble(),
      backgroundColor: 0xFFFFFFFF,
    );
    if (img == null) return false;
    try {
      final image = await img.createImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) return false;
      await File(png).writeAsBytes(data.buffer.asUint8List(), flush: true);
      return true;
    } finally {
      img.dispose();
    }
  } finally {
    await doc.dispose();
  }
}

/// The first-page picture of a PDF, made the first time it is asked for.
/// Null while there is none (or the file can't be drawn).
final pdfThumbProvider = FutureProvider.autoDispose.family<File?, String>((
  ref,
  id,
) async {
  final pdf = ref.read(myPdfsProvider).where((p) => p.id == id).firstOrNull;
  if (pdf == null) return null;
  final dir = await ref.read(myPdfDirProvider.future);
  final sep = Platform.pathSeparator;
  final png = File('${dir.path}$sep${pdf.thumbName}');
  if (png.existsSync() && png.lengthSync() > 0) return png;
  final source = File('${dir.path}$sep${pdf.fileName}');
  if (!source.existsSync()) return null;
  try {
    final ok = await ref.read(pdfThumbnailerProvider)(source.path, png.path);
    return ok && png.existsSync() ? png : null;
  } catch (_) {
    if (png.existsSync()) await png.delete();
    return null;
  }
});

/// What adding PDFs did: how many came in, and the names of those she had
/// already (same name and size), which were left out.
typedef AddResult = ({int added, List<String> already});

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

  /// Opens the picker and copies each chosen PDF in.
  Future<AddResult> pickAndAdd() async =>
      add(await ref.read(pdfPickerProvider)());

  /// Copies each PDF in (from the picker, or shared from another app).
  /// One she has already (same name and size) is left out.
  Future<AddResult> add(List<PickedPdf> picked) async {
    var added = <MyPdf>[];
    final already = <String>[];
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
      final bytes = file.lengthSync();
      final same = [
        ...state,
        ...added,
      ].where((p) => p.bytes == bytes && p.name == pdf.name);
      if (same.isNotEmpty) {
        await file.delete();
        already.add(pdf.name);
        continue;
      }
      added = [pdf.copyWith(bytes: bytes), ...added];
    }
    if (added.isNotEmpty) _save([...added, ...state]);
    try {
      await ref.read(pickerCleanupProvider)();
    } catch (_) {
      // The cache is the phone's to clear; nothing she needs to know.
    }
    return (added: added.length, already: already);
  }

  /// The PDF she added last (for opening one shared from another app).
  MyPdf? get newest => state.firstOrNull;

  /// Her PDF made from a file called [fileName], if she has one.
  MyPdf? named(String fileName) =>
      state.where((p) => p.name == _title(fileName)).firstOrNull;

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

  /// Puts it in a course (null: in none).
  void setCourse(MyPdf pdf, String? course) => _save([
    for (final p in state)
      p.id == pdf.id ? p.copyWith(course: course, noCourse: course == null) : p,
  ]);

  /// Notes that she opened it now, for "Continue reading".
  void opened(MyPdf pdf) => _save([
    for (final p in state)
      p.id == pdf.id ? p.copyWith(opened: DateTime.now()) : p,
  ]);

  Future<void> delete(MyPdf pdf) async {
    final file = await fileOf(pdf);
    if (file.existsSync()) await file.delete();
    final thumb = File(
      '${file.parent.path}${Platform.pathSeparator}${pdf.thumbName}',
    );
    if (thumb.existsSync()) await thumb.delete();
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
