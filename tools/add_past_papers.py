"""Adds the past exit exam questions (exam/question_bank_v3.json) to the
courses in content/, skipping ones already there. They are not linked to a
unit or note: unit "past-exam" puts them under "All units" and the
"Past exam questions" card. Run once; running again adds nothing new."""
import difflib, json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BANK = ROOT / "exam" / "question_bank_v3.json"
CONTENT = ROOT / "content"
UNIT = "past-exam"

COURSE = {
    "Pediatrics": "pediatrics", "Medical-Surgical": "medsurg",
    "Maternity": "obgyn", "Gynecology": "obgyn", "Research": "research",
    "Psychiatry": "psychiatry", "Leadership & Management": "leadership",
    "Nursing Education": "leadership", "Fundamentals": "fundamentals",
    "Ethics & Professionalism": "fundamentals",
    "Communicable Disease Control": "cdc", "Nutrition": "nutrition",
    "Community Health": "community_health",
}

# Fixes from the answer review (2026-12-16).
FIX = {
    "q121": {
        "stem": "At 34 weeks, a woman complains of breathlessness at night. "
                "Polyhydramnios is suspected. Which examination finding supports it?",
        "options": [
            ("Fundal height smaller than dates", False, "that points to growth restriction or oligohydramnios."),
            ("Fetal parts easily felt", False, "excess fluid makes fetal parts hard to feel."),
            ("Fundal height larger than dates with a tense uterus", True, "excess amniotic fluid makes the uterus large for dates, tense, with fetal parts hard to feel."),
            ("Strong, regular contractions", False, "not a sign of polyhydramnios."),
        ],
    },
    "q110": {
        "stem": "A breastfeeding mother has swollen, tender, lumpy breasts and her baby can't latch and feed. What is the priority nursing diagnosis?",
        "options": [
            ("Risk for imbalanced body temperature", False, "possible later, but not the current problem."),
            ("Risk for impaired skin integrity", False, "not the main problem."),
            ("Ineffective breastfeeding related to breast engorgement", True, "engorged breasts stop the baby latching: the actual problem now is ineffective breastfeeding."),
            ("Risk for injury", False, "not the issue."),
        ],
    },
}
WHY = {
    ("q186", 2): "no fast breathing is described.",
    ("q186", 3): "no fast heart rate is described.",
    ("q193", 2): "steroids help, but the child needs oxygen and admission.",
    ("q282", 3): "replacing the hazard at its source is substitution, more effective than engineering, administrative controls or PPE.",
}
TEXT = {("q282", 3): "Substitution control", ("q057", 3): "None of the above"}
WHY[("q057", 3)] = "C is a true statement about wellness diagnoses."


def norm(s):
    return re.sub(r"[^a-z0-9 ]", "", s.lower())


def main():
    bank = json.loads(BANK.read_text(encoding="utf-8"))["questions"]
    courses = {f.name[:-11]: json.loads(f.read_text(encoding="utf-8"))
               for f in CONTENT.glob("*_notes.json")}
    have = [norm(q["stem"]) for c in courses.values() for q in c["questions"]]
    ids = {q["id"] for c in courses.values() for q in c["questions"]}
    added = {}
    for q in bank:
        qid = f"pe-{q['id']}"
        if qid in ids:
            continue
        s = norm(q["stem"])
        if any(difflib.SequenceMatcher(None, s, h).quick_ratio() > 0.7
               and difflib.SequenceMatcher(None, s, h).ratio() > 0.7 for h in have):
            continue
        fix = FIX.get(q["id"])
        if fix:
            stem = fix["stem"]
            options = [{"text": t, "correct": c, "why": w} for t, c, w in fix["options"]]
        else:
            stem = q["stem"]
            options = [{
                "text": TEXT.get((q["id"], i), o["text"]),
                "correct": o["correct"] is True,
                "why": WHY.get((q["id"], i), o["why"]),
            } for i, o in enumerate(q["options"])]
        assert len(options) == 4 and sum(o["correct"] for o in options) == 1, q["id"]
        cid = COURSE[q["course"]]
        courses[cid]["questions"].append({
            "id": qid, "unit": UNIT, "note": "", "stem": stem,
            "options": options, "source": q["source"],
        })
        added[cid] = added.get(cid, 0) + 1
    if not added:
        print("nothing new")
        return
    version = json.loads((CONTENT / "version.json").read_text(encoding="utf-8"))
    for cid, n in added.items():
        c = courses[cid]
        c["version"] = version[cid] = version[cid] + 1
        c["updated"] = "2026-12-16"
        (CONTENT / f"{cid}_notes.json").write_text(
            json.dumps(c, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        print(f"{cid}: +{n} (now {len(c['questions'])}, version {version[cid]})")
    (CONTENT / "version.json").write_text(json.dumps(version), encoding="utf-8")
    print("added", sum(added.values()))


if __name__ == "__main__":
    sys.exit(main())
