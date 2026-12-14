I am attaching handouts and slides for one nursing course: [COURSE NAME].
Write study notes from them for my app, in the exact format below.

RULES
- Use ONLY what is in the attached files. If something is not in them, leave it out.
- Simple, clear English, for an Ethiopian nursing student preparing for the national exit exam.
- Full readable notes: short paragraphs and lists under headings, like a good study book. Not phrases to memorise.
- No practice questions, no emoji, no tables, no bold or italics.
- Fix obvious mistakes in the slides, and keep doses and numbers exactly as written.
- Do not explain what you did. Do not write a summary, plan or extra documents.

OUTPUT
- First, one short list of the source files: a short key, the exact file name, and its number of pages (or slides). Example:
  PD slide | Pediatrics unit 3.pptx | 84 slides
  IMNCI p. | IMNCI chart booklet.pdf | 60 pages
- Then one Markdown file per unit, each in its own code block, named 01-<unit>.md, 02-<unit>.md, ...
- Nothing else.

FORMAT OF EACH FILE
# unit <unit-id>: <Unit title>

## <Topic title>

### note <note-id>: <Note title>
links: <other-note-id>, <other-note-id>

<One or two sentences: a short realistic patient situation that the note answers.> {KEY p.N}

#### <Heading inside the note>

<A paragraph.> {KEY p.N}

- <bullet>
- <bullet>
{KEY p.N}

1. <numbered step>
2. <numbered step>
{KEY slide N}

! <One line to remember, the most exam-relevant fact of the note.> {KEY p.N}

DETAILS
- IDs: lowercase letters, numbers and hyphens. Start every unit ID and note ID with [PREFIX]- (e.g. pd-imnci, pd-croup).
- Every paragraph, list and "!" line ends with its source in curly brackets: the key, then the page or slide number(s). Examples: {PD slide 12}, {IMNCI p. 4-5}, {PD slide 12, 15}.
- Headings (#, ##, ###, ####) never get a source.
- "links:" lists 1-3 related notes from the same course (optional).
- Each note covers one exam topic and is about 200-500 words; each unit has 3-10 notes.
- Leave a blank line between every block.
