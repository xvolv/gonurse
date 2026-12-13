"""Builds a course's notes from its Markdown sources.

    python tools/build_notes.py pharmacology

Reads content-src/<course>/*.md (in file-name order). Each unit written
there replaces the unit with the same ID in content/<course>_notes.json;
units not written yet are kept as they are, and so are `sources` and
`questions`.
Every ref is checked against the course's sources and page counts.

Source format
-------------
    # unit cvs: Renal & Cardiovascular       a unit (id: title)
    ## Heart failure                         a topic
    ### note cvs-digoxin: Digoxin            a note (id: title)
    replaces: v2-digoxin, v2-hf              optional: old note IDs whose
                                             exam questions now point here
    links: cvs-inotropes                     optional: related notes

    A paragraph, on one or more lines, ending with its source. {CVS p.96}

    #### How it works                       a heading inside the note

    - a bullet
    - another bullet
    {CVS p.98}                               the list's source

    1. a numbered step
    2. another step
    {RCVS p.119}

    ! A line to remember. {RCVS p.117}       a Remember block

A block without {ref} is allowed only for headings, except in a course
with no source PDFs (empty `sources`), or in a unit whose header is
followed by the line `sources: none` (a unit written from material that
is not among the course's PDFs). There refs are optional.

A course that has no notes file yet starts from content-src/<course>/
course.json: {"course": "Name", "version": 1, "updated": "YYYY-MM-DD"}.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REF_AT_END = re.compile(r'\s*\{([^{}]+)\}\s*$')


def ref_pattern(keys):
    keys = sorted(keys, key=len, reverse=True)
    return re.compile('(' + '|'.join(map(re.escape, keys)) + r')\s*([\d\-–, ]+)')


def check_ref(ref, sources, pattern, where):
    """Same reading as the app: a bare number after a comma belongs to the
    previous source."""
    pages = []
    for m in pattern.finditer(ref):
        key = m.group(1)
        for part in re.split(r'[,\s]+', m.group(2).strip()):
            if not part:
                continue
            first = int(re.split(r'[-–]', part)[0])
            pages.append((key, first))
    if not pages:
        raise SystemExit(f'{where}: ref {ref!r} names no known source')
    for key, page in pages:
        if not 1 <= page <= sources[key]['pages']:
            raise SystemExit(f'{where}: {key} {page} is past the end '
                             f'({sources[key]["pages"]})')


def split_ref(text):
    m = REF_AT_END.search(text)
    if not m:
        return text.strip(), ''
    return text[:m.start()].strip(), m.group(1).strip()


def parse(paths, sources):
    pattern = ref_pattern(sources.keys()) if sources else None
    units, replaces = [], {}
    unit = topic = note = None
    block_lines = []

    def flush():
        """Turns the collected lines into one block of the current note."""
        nonlocal block_lines
        lines, block_lines = block_lines, []
        if not lines:
            return
        where = f'{note["id"]}'
        first = lines[0]
        if first.startswith(('- ', '* ')) or re.match(r'\d+[.)] ', first):
            steps = bool(re.match(r'\d+[.)] ', first))
            ref = ''
            if REF_AT_END.fullmatch(lines[-1]) or lines[-1].startswith('{'):
                ref = lines.pop()[1:-1].strip()
            items = []
            for line in lines:
                m = re.match(r'(?:[-*]|\d+[.)])\s+(.*)', line)
                if m:
                    items.append(m.group(1).strip())
                elif items:  # continuation of the previous item
                    items[-1] += ' ' + line.strip()
            if not ref:
                items[-1], ref = split_ref(items[-1])
            block = {'type': 'steps' if steps else 'list', 'items': items}
        elif first.startswith('! '):
            text, ref = split_ref(' '.join(lines)[2:])
            block = {'type': 'key', 'text': text}
        else:
            text, ref = split_ref(' '.join(l.strip() for l in lines))
            block = {'type': 'p', 'text': text}
        if not ref:
            if sources and not unit.get('_norefs'):
                raise SystemExit(
                    f'{where}: block without a source: {lines[0][:60]!r}')
        else:
            if not sources:
                raise SystemExit(f'{where}: ref {ref!r} but the course has '
                                 'no sources')
            check_ref(ref, sources, pattern, where)
            block['ref'] = ref
        note['blocks'].append(block)

    for path in paths:
        for raw in path.read_text(encoding='utf-8').splitlines():
            line = raw.rstrip()
            if line.startswith('#### '):
                flush()
                note['blocks'].append({'type': 'h', 'text': line[5:].strip()})
            elif line.startswith('### note '):
                flush()
                nid, title = line[9:].split(':', 1)
                note = {'id': nid.strip(), 'title': title.strip(),
                        'path': [unit['title'], topic['title']],
                        'links': [], 'blocks': []}
                topic['notes'].append(note)
            elif line.startswith('## '):
                flush()
                topic = {'title': line[3:].strip(), 'notes': []}
                unit['topics'].append(topic)
            elif line.startswith('# unit '):
                flush()
                uid, title = line[7:].split(':', 1)
                unit = {'id': uid.strip(), 'title': title.strip(), 'topics': []}
                units.append(unit)
            elif unit is not None and not unit['topics'] \
                    and line.strip() == 'sources: none':
                unit['_norefs'] = True
            elif note is not None and not note['blocks'] and not block_lines \
                    and line.startswith(('replaces:', 'links:')):
                key, value = line.split(':', 1)
                ids = [v.strip() for v in value.split(',') if v.strip()]
                if key == 'links':
                    note['links'] = ids
                else:
                    for old in ids:  # the first note to claim an old ID owns it
                        replaces.setdefault(old, note['id'])
            elif not line.strip():
                flush()
            elif note is not None:
                block_lines.append(line)
    flush()
    return units, replaces


def main(course_id):
    path = ROOT / 'content' / f'{course_id}_notes.json'
    if path.exists():
        course = json.loads(path.read_text(encoding='utf-8'))
    else:
        meta = ROOT / 'content-src' / course_id / 'course.json'
        course = json.loads(meta.read_text(encoding='utf-8'))
        course.setdefault('language', 'en')
        course.setdefault('sources', {})
        course.setdefault('units', [])
        course.setdefault('questions', [])
    sources = course['sources']
    md = sorted((ROOT / 'content-src' / course_id).glob('*.md'))
    units, replaces = parse(md, sources)

    for u in units:
        u.pop('_norefs', None)
    written = {u['id']: u for u in units}
    kept = [u['id'] for u in course['units'] if u['id'] not in written]
    units = [written.pop(u['id'], u) for u in course['units']] + list(written.values())

    ids = [n['id'] for u in units for t in u['topics'] for n in t['notes']]
    dupes = {i for i in ids if ids.count(i) > 1}
    if dupes:
        raise SystemExit(f'duplicate note IDs: {sorted(dupes)}')
    for u in units:
        for t in u['topics']:
            for n in t['notes']:
                if 'links' in n:
                    links = [replaces.get(l, l) for l in n['links']]
                    n['links'] = [l for i, l in enumerate(links)
                                  if l not in links[:i] and l != n['id']]
                for link in n.get('links', []):
                    if link not in ids:
                        raise SystemExit(f'{n["id"]}: unknown link {link}')

    unit_ids = {u['id'] for u in units}
    for q in course.get('questions', []):
        q['note'] = replaces.get(q.get('note', ''), q.get('note', ''))
        old_unit = q['unit'] in kept
        if q['note'] and q['note'] not in ids and not old_unit:
            q['note'] = ''
        if q['unit'] not in unit_ids:
            raise SystemExit(f'question {q["id"]}: unit {q["unit"]} is gone')

    course['units'] = units
    path.write_text(json.dumps(course, ensure_ascii=False, indent=1) + '\n',
                    encoding='utf-8')
    blocks = sum(len(n.get('blocks', [])) for u in units for t in u['topics'] for n in t['notes'])
    print(f'{course_id}: {len(units)} units ({len(kept)} not rewritten yet), '
          f'{len(ids)} notes, {blocks} blocks')


if __name__ == '__main__':
    main(sys.argv[1])
