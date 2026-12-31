"""Adds the explanations in tools/explain/<course>.json to the questions in
content/<course>_notes.json (the "explain" field), and says what is missing.
    python -I tools/add_explanations.py
Bump the course versions and publish afterwards."""
import json, pathlib
ROOT = pathlib.Path(__file__).resolve().parent.parent
for path in sorted((ROOT / "content").glob("*_notes.json")):
    c = path.name[:-len("_notes.json")]
    ex_p = ROOT / "tools" / "explain" / f"{c}.json"
    ex = json.loads(ex_p.read_text(encoding="utf-8")) if ex_p.exists() else {}
    course = json.loads(path.read_text(encoding="utf-8"))
    ids = {q["id"] for q in course["questions"]}
    stray = set(ex) - ids
    assert not stray, (c, stray)
    for q in course["questions"]:
        if q["id"] in ex:
            q["explain"] = ex[q["id"]].strip()
    missing = sum(1 for q in course["questions"] if not q.get("explain"))
    path.write_text(json.dumps(course, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{c}: {len(course['questions']) - missing}/{len(course['questions'])} explained")
