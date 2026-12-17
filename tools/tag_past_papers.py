"""Tags every question that came from a past paper (exam/question_bank_v3.json)
with its paper ("source") and, for ethics questions, the exam domain
"professionalism". Covers the pe-* questions and the ones that were already
in the app (matched by wording). Bumps the versions of courses that change."""
import difflib, json, re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTENT = ROOT / "content"
PAPER = {
    "Jan 2016 exit exam (real screenshots)": "January 2016 Exit Exam",
    "2016 exit exam (recalled)": "2016 Exit Exam (recalled)",
    "2017 exit exam review set": "2017 Exit Exam Review",
    "2016 model exam": "2016 Model Exam",
    "2015 model exam": "2015 Model Exam",
}
DOMAIN = {"Ethics & Professionalism": "professionalism"}
norm = lambda s: re.sub(r"[^a-z0-9 ]", "", s.lower())

bank = json.loads((ROOT / "exam" / "question_bank_v3.json").read_text(encoding="utf-8"))["questions"]
files = {f.name[:-11]: f for f in CONTENT.glob("*_notes.json")}
courses = {k: json.loads(f.read_text(encoding="utf-8")) for k, f in files.items()}
byid = {q["id"]: (cid, q) for cid, c in courses.items() for q in c["questions"]}
changed, tagged = set(), 0
for b in bank:
    hit = byid.get(f"pe-{b['id']}")
    if not hit:
        s, best = norm(b["stem"]), (0, None)
        for cid, c in courses.items():
            for q in c["questions"]:
                sm = difflib.SequenceMatcher(None, s, norm(q["stem"]))
                if sm.quick_ratio() > 0.7 and (r := sm.ratio()) > best[0]:
                    best = (r, (cid, q))
        hit = best[1] if best[0] > 0.7 else None
    if not hit:
        print("no match:", b["id"]); continue
    cid, q = hit
    want = {"source": PAPER[b["source"]]}
    if b["course"] in DOMAIN:
        want["domain"] = DOMAIN[b["course"]]
    if any(q.get(k) != v for k, v in want.items()):
        q.update(want); changed.add(cid)
    tagged += 1
version = json.loads((CONTENT / "version.json").read_text(encoding="utf-8"))
for cid in sorted(changed):
    c = courses[cid]
    c["version"] = version[cid] = version[cid] + 1
    c["updated"] = "2026-12-17"
    files[cid].write_text(json.dumps(c, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
(CONTENT / "version.json").write_text(json.dumps(version), encoding="utf-8")
print(f"tagged {tagged}; courses changed: {sorted(changed)}")
