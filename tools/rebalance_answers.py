"""Spreads the right answer evenly over a, b, c and d.

Many of the questions written for a course had the right answer in b,
so students could pass by guessing b. For each course this moves the right
option of every question written for the course (not the past exam papers,
which keep their real order) to a position from a shuffled, balanced list.
The other options keep their order. Options that point at their neighbours
("All of the above") stay in place, and so does their question.

Seeded, so running it twice gives the same result.
    python -I tools/rebalance_answers.py
"""
import json
import pathlib
import random
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
FIXED = re.compile(r"\b(all|none) of the above\b", re.I)


def main() -> None:
    for path in sorted((ROOT / "content").glob("*_notes.json")):
        course = json.loads(path.read_text(encoding="utf-8"))
        own = [
            q for q in course["questions"]
            if not q.get("source")
            and not any(FIXED.search(o["text"]) for o in q["options"])
        ]
        rng = random.Random(path.stem)
        targets = []
        for q in own:
            if not targets:
                targets = [0, 1, 2, 3]
                rng.shuffle(targets)
            n = len(q["options"])
            want = targets.pop() % n
            right = next(o for o in q["options"] if o["correct"])
            rest = [o for o in q["options"] if o is not right]
            q["options"] = rest[:want] + [right] + rest[want:]
        path.write_text(
            json.dumps(course, ensure_ascii=False, indent=1) + "\n",
            encoding="utf-8",
        )
        counts = {}
        for q in own:
            k = "abcd"[[o["correct"] for o in q["options"]].index(True)]
            counts[k] = counts.get(k, 0) + 1
        print(path.name, dict(sorted(counts.items())))


if __name__ == "__main__":
    main()
