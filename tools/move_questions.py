"""Moves practice questions (`worked` sections) out of the notes into the
course's `questions` list. Run once per course file; safe to re-run."""
import json, re, sys

OPT = re.compile(r'^([a-d])[.)]\s*(.*?)\s*([✓✗])\s*:?\s*(.*)$')

def main(path):
    c = json.load(open(path, encoding='utf-8'))
    questions = c.get('questions', [])
    for u in c['units']:
        for t in u['topics']:
            for n in t['notes']:
                if 'sections' not in n:
                    continue
                kept = []
                k = 0
                for s in n['sections']:
                    if s['type'] != 'worked':
                        kept.append(s)
                        continue
                    lines = [l['text'] for l in s['lines']]
                    opts = []
                    for l in lines[1:]:
                        m = OPT.match(l.strip())
                        if not m:
                            raise SystemExit(f'{n["id"]}: bad option {l!r}')
                        opts.append({'text': m[2], 'correct': m[3] == '✓', 'why': m[4]})
                    assert sum(o['correct'] for o in opts) == 1, n['id']
                    k += 1
                    questions.append({
                        'id': f'{n["id"]}-q{k}', 'unit': u['id'], 'note': n['id'],
                        'stem': lines[0], 'options': opts,
                    })
                n['sections'] = kept
    c['questions'] = questions
    json.dump(c, open(path, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    print(path, len(questions), 'questions')

for p in sys.argv[1:]:
    main(p)
