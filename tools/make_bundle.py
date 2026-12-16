"""Builds bundle/, the notes built into the app, from content/.

Only the free course is bundled in full. Every other course is bundled as
an outline: its units, topics and note titles (for the course lists and
counts) and stub questions (for the question counts), but no note text and
no question text. "outline": true and "version": 0 mark it, so the real
notes, downloaded from the server once the phone has paid, always replace
it. The paid notes are therefore not inside the APK, which anyone can
download.

Run it after changing notes (and after tools/publish_content.sh):
    python tools/make_bundle.py
"""
import json
import pathlib
import shutil

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "content"
OUT = ROOT / "bundle"
FREE = "pharmacology"  # app/lib/config.dart freeCourse


def outline(course: dict) -> dict:
    return {
        "course": course["course"],
        "version": 0,
        "outline": True,
        "updated": course.get("updated", ""),
        "language": course.get("language", "en"),
        "sources": {},
        "units": [
            {
                **{k: v for k, v in unit.items() if k != "topics"},
                "topics": [
                    {
                        **{k: v for k, v in topic.items() if k != "notes"},
                        "notes": [
                            {"id": n["id"], "title": n["title"],
                             "path": n.get("path", []), "blocks": []}
                            for n in topic["notes"]
                        ],
                    }
                    for topic in unit["topics"]
                ],
            }
            for unit in course["units"]
        ],
        "questions": [
            {"id": q["id"], "unit": q["unit"], "stem": "", "options": []}
            for q in course.get("questions", [])
        ],
    }


def main() -> None:
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir()
    versions = json.loads((SRC / "version.json").read_text(encoding="utf-8"))
    for cid in versions:
        name = f"{cid}_notes.json"
        if cid == FREE:
            shutil.copyfile(SRC / name, OUT / name)
            continue
        course = json.loads((SRC / name).read_text(encoding="utf-8"))
        (OUT / name).write_text(
            json.dumps(outline(course), ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8",
        )
    shutil.copyfile(SRC / "version.json", OUT / "version.json")
    # News shown on the first launch offline.
    shutil.copyfile(SRC / "news.json", OUT / "news.json")
    if (SRC / "news").exists():
        shutil.copytree(SRC / "news", OUT / "news")
    total = sum(f.stat().st_size for f in OUT.rglob("*") if f.is_file())
    print(f"bundle/: {len(versions)} courses ({FREE} in full), {total // 1024} KB")


if __name__ == "__main__":
    main()
