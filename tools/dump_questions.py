"""Prints a course's questions compactly, for writing explanations.
    python -I tools/dump_questions.py medsurg [start] [count]
Questions that already have an explanation in tools/explain/ are skipped."""
import json, pathlib, sys
sys.stdout.reconfigure(encoding="utf-8")
ROOT = pathlib.Path(__file__).resolve().parent.parent
c = sys.argv[1]
start = int(sys.argv[2]) if len(sys.argv) > 2 else 0
count = int(sys.argv[3]) if len(sys.argv) > 3 else 10**6
done_p = ROOT / "tools" / "explain" / f"{c}.json"
done = json.loads(done_p.read_text(encoding="utf-8")) if done_p.exists() else {}
qs = [q for q in json.loads((ROOT / "content" / f"{c}_notes.json").read_text(encoding="utf-8"))["questions"] if q["id"] not in done]
print(len(qs), "left")
for q in qs[start:start + count]:
    print(f"## {q['id']}: {q['stem']}")
    for o in q["options"]:
        print(("  * " if o["correct"] else "  - ") + o["text"] + " // " + o["why"])
