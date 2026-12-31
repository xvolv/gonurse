/// Data models for a course file (`content/<course>_notes.json`).
///
/// A course has units → topics → notes to read, and a separate list of
/// exam questions. A note is a list of blocks: headings, paragraphs, bullet
/// lists, numbered steps and "Remember" boxes. Older files whose notes have
/// `sections` of numbered lines are still read: each section becomes a
/// heading and each line a paragraph.
library;

class Course {
  final String course;
  final int version;
  final String updated;
  final String language;
  final Map<String, Source> sources;
  final List<Unit> units;
  final List<Question> questions;

  /// Built into the app without its text (a paid course before paying):
  /// titles and counts only. The real notes replace it once downloaded.
  final bool outline;

  /// Every note in reading order, and a lookup by note ID.
  final List<Note> allNotes;
  final Map<String, Note> notesById;

  /// The topic each note belongs to, by note ID.
  final Map<String, Topic> topicByNoteId;

  Course({
    required this.course,
    required this.version,
    required this.updated,
    required this.language,
    required this.sources,
    required this.units,
    this.questions = const [],
    this.outline = false,
  }) : allNotes = [
         for (final u in units)
           for (final t in u.topics) ...t.notes,
       ],
       notesById = {
         for (final u in units)
           for (final t in u.topics)
             for (final n in t.notes) n.id: n,
       },
       topicByNoteId = {
         for (final u in units)
           for (final t in u.topics)
             for (final n in t.notes) n.id: t,
       };

  factory Course.fromJson(Map<String, dynamic> json) => Course(
    course: json['course'] as String,
    version: json['version'] as int,
    updated: json['updated'] as String? ?? '',
    language: json['language'] as String? ?? 'en',
    sources: {
      for (final e in (json['sources'] as Map<String, dynamic>).entries)
        e.key: Source.fromJson(e.value as Map<String, dynamic>),
    },
    units: [
      for (final u in json['units'] as List)
        Unit.fromJson(u as Map<String, dynamic>),
    ],
    outline: json['outline'] == true,
    questions: [
      for (final q in json['questions'] as List? ?? const [])
        Question.fromJson(q as Map<String, dynamic>),
    ],
  );

  int get noteCount => allNotes.length;

  /// The unit each note belongs to, by note ID.
  late final Map<String, Unit> unitByNoteId = {
    for (final u in units)
      for (final t in u.topics)
        for (final n in t.notes) n.id: u,
  };

  late final Map<String, UnitPage> _pages = {};

  /// [unit] read as one page (built once).
  UnitPage pageOf(Unit unit) => _pages[unit.id] ??= UnitPage.of(this, unit);
}

/// A whole unit as one note, so tapping a unit opens all of it: each topic
/// with several notes gets its name, each note its title, then the note's
/// blocks. Blocks are numbered again from 1 through the unit.
class UnitPage {
  /// The joined note; its ID is `unit:<unit id>`.
  final Note note;

  /// Where each note starts (its title block's number), by note ID.
  final Map<String, int> starts;

  /// The note each block came from, by block number.
  final Map<int, Note> sourceOf;

  const UnitPage(this.note, this.starts, this.sourceOf);

  static String idOf(Unit unit) => 'unit:${unit.id}';

  factory UnitPage.of(Course course, Unit unit) {
    final blocks = <Block>[];
    final starts = <String, int>{};
    final sourceOf = <int, Note>{};
    final inUnit = <String>{};
    final links = <String>[];
    Block again(Block b, BlockType type, {String? text}) => Block(
      n: blocks.length + 1,
      type: type,
      text: text ?? b.text,
      items: b.items,
      ref: b.ref,
    );
    for (final t in unit.topics) {
      if (t.notes.length > 1) {
        blocks.add(
          Block(n: blocks.length + 1, type: BlockType.topic, text: t.title),
        );
      }
      for (final note in t.notes) {
        inUnit.add(note.id);
        final title = Block(
          n: blocks.length + 1,
          type: BlockType.section,
          text: note.title,
        );
        starts[note.id] = title.n;
        sourceOf[title.n] = note;
        blocks.add(title);
        for (final b in note.blocks) {
          final copy = again(b, b.type);
          sourceOf[copy.n] = note;
          blocks.add(copy);
        }
        links.addAll(note.links);
      }
    }
    return UnitPage(
      Note(
        id: idOf(unit),
        title: unit.title,
        path: [course.course],
        blocks: blocks,
        // Related notes outside this unit, once each.
        links: [
          for (final id in {...links})
            if (!inUnit.contains(id)) id,
        ],
      ),
      starts,
      sourceOf,
    );
  }
}

class Source {
  final String file;
  final int pages;

  /// `page` or `slide`.
  final String kind;

  const Source({required this.file, required this.pages, required this.kind});

  factory Source.fromJson(Map<String, dynamic> json) => Source(
    file: json['file'] as String,
    pages: json['pages'] as int? ?? 0,
    kind: json['kind'] as String? ?? 'page',
  );

  /// Slide decks (`slide`/`slides`) count slides; other kinds count pages.
  bool get isSlide => kind.startsWith('slide');

  /// Name of the PDF in `files/`. Slide decks are stored as PDFs converted
  /// from PowerPoint, so `x.pptx` becomes `x.pdf` (slide N = PDF page N).
  String get pdfFile => file.toLowerCase().endsWith('.pptx')
      ? '${file.substring(0, file.length - 5)}.pdf'
      : file;
}

class Unit {
  final String id;
  final String title;
  final List<Topic> topics;

  const Unit({required this.id, required this.title, required this.topics});

  factory Unit.fromJson(Map<String, dynamic> json) => Unit(
    id: json['id'] as String,
    title: json['title'] as String,
    topics: [
      for (final t in json['topics'] as List)
        Topic.fromJson(t as Map<String, dynamic>),
    ],
  );

  int get noteCount => topics.fold(0, (sum, t) => sum + t.notes.length);
}

class Topic {
  final String title;
  final List<Note> notes;

  const Topic({required this.title, required this.notes});

  factory Topic.fromJson(Map<String, dynamic> json) => Topic(
    title: json['title'] as String,
    notes: [
      for (final n in json['notes'] as List)
        Note.fromJson(n as Map<String, dynamic>),
    ],
  );
}

class Note {
  final String id;
  final String title;

  /// Unit and topic titles, for the breadcrumb.
  final List<String> path;
  final List<Block> blocks;

  /// IDs of related notes.
  final List<String> links;

  const Note({
    required this.id,
    required this.title,
    required this.path,
    required this.blocks,
    this.links = const [],
  });

  factory Note.fromJson(Map<String, dynamic> json) {
    final raw = json['blocks'] as List?;
    final blocks = raw != null
        ? [
            for (final (i, b) in raw.indexed)
              Block.fromJson(b as Map<String, dynamic>, i + 1),
          ]
        : _fromSections(json['sections'] as List? ?? const []);
    return Note(
      id: json['id'] as String,
      title: json['title'] as String,
      path: [for (final p in json['path'] as List? ?? const []) p as String],
      blocks: blocks,
      links: [for (final l in json['links'] as List? ?? const []) l as String],
    );
  }

  /// Blocks she can select and ask about (all but headings).
  List<Block> get readable => [
    for (final b in blocks)
      if (!b.isHeading) b,
  ];
}

/// Older format: section title → heading, each line → paragraph. Practice
/// questions (`worked`) are left out: they belong in the exam.
List<Block> _fromSections(List sections) {
  final blocks = <Block>[];
  for (final s in sections.cast<Map<String, dynamic>>()) {
    final type = s['type'] as String;
    if (type == 'worked') continue;
    final title = s['title'] as String? ?? '';
    blocks.add(
      Block(
        n: blocks.length + 1,
        type: BlockType.heading,
        text: title.isNotEmpty ? title : _legacyTitles[type] ?? type,
      ),
    );
    for (final l in (s['lines'] as List).cast<Map<String, dynamic>>()) {
      blocks.add(
        Block(
          n: blocks.length + 1,
          type: BlockType.paragraph,
          text: l['text'] as String,
          ref: l['ref'] as String? ?? '',
        ),
      );
    }
  }
  return blocks;
}

const _legacyTitles = {
  'big_idea': 'The big idea',
  'how': 'How it works',
  'patient': 'For the patient',
  'facts': 'Remember',
  'trap': 'Exam trap',
  'scene': 'The situation',
  'rules': 'The rules',
  'notice': 'What you notice',
  'actions': 'What the nurse does',
  'why': 'Why',
  'traps': 'Common traps',
  'numbers': 'Key numbers',
};

enum BlockType {
  /// A topic's name, over its notes, when a unit is read as one page.
  topic('topic'),

  /// A note's title, when a unit is read as one page.
  section('section'),
  heading('h'),
  paragraph('p'),
  bullets('list'),
  steps('steps'),
  remember('key');

  const BlockType(this.code);
  final String code;

  static BlockType parse(String code) => values.firstWhere(
    (t) => t.code == code,
    orElse: () => BlockType.paragraph,
  );
}

/// One piece of a note.
class Block {
  /// Position in the note, from 1. Selection and Ask AI use it.
  final int n;
  final BlockType type;

  /// Heading, paragraph or Remember text.
  final String text;

  /// Bullet or step items.
  final List<String> items;

  /// Where it comes from, e.g. `CVS p.97, 98`. Long-press opens it.
  final String ref;

  const Block({
    required this.n,
    required this.type,
    this.text = '',
    this.items = const [],
    this.ref = '',
  });

  factory Block.fromJson(Map<String, dynamic> json, int n) => Block(
    n: n,
    type: BlockType.parse(json['type'] as String),
    text: json['text'] as String? ?? '',
    items: [for (final i in json['items'] as List? ?? const []) i as String],
    ref: json['ref'] as String? ?? '',
  );

  bool get isHeading =>
      type == BlockType.heading ||
      type == BlockType.section ||
      type == BlockType.topic;

  /// The block as plain text, e.g. for the AI prompt.
  String get plainText => switch (type) {
    BlockType.bullets => [for (final i in items) '• $i'].join('\n'),
    BlockType.steps => [
      for (final (k, i) in items.indexed) '${k + 1}) $i',
    ].join('\n'),
    _ => text,
  };
}

/// One multiple-choice exam question.
class Question {
  final String id;
  final String unitId;

  /// The note to read about it, if any.
  final String noteId;
  final String stem;
  final List<Option> options;

  /// The past exam paper it came from (e.g. "2015 Model Exam"), or ''.
  final String source;

  /// The exam domain when it differs from the course's (e.g.
  /// "professionalism" for an ethics question in Fundamentals), or ''.
  final String domain;

  /// A few sentences on what the question tests and why the right answer
  /// is right, shown once she has answered. '' when not written yet.
  final String explain;

  const Question({
    required this.id,
    required this.unitId,
    required this.stem,
    required this.options,
    this.noteId = '',
    this.source = '',
    this.domain = '',
    this.explain = '',
  });

  factory Question.fromJson(Map<String, dynamic> json) {
    final options = json['options'] as List;
    return Question(
      id: json['id'] as String,
      unitId: json['unit'] as String,
      noteId: json['note'] as String? ?? '',
      source: json['source'] as String? ?? '',
      domain: json['domain'] as String? ?? '',
      explain: json['explain'] as String? ?? '',
      stem: json['stem'] as String,
      options: [
        for (final (i, o) in options.indexed)
          Option.fromJson(o as Map<String, dynamic>, 'abcdefgh'[i]),
      ],
    );
  }

  int get answer => options.indexWhere((o) => o.correct);
}

class Option {
  /// `a`, `b`, `c`, ...
  final String letter;
  final String text;
  final bool correct;

  /// Why this option is right or wrong.
  final String why;

  const Option({
    required this.letter,
    required this.text,
    required this.correct,
    this.why = '',
  });

  factory Option.fromJson(Map<String, dynamic> json, String letter) => Option(
    letter: letter,
    text: json['text'] as String,
    correct: json['correct'] as bool? ?? false,
    why: json['why'] as String? ?? '',
  );
}
