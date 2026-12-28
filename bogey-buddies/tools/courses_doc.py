"""Writes docs/COURSES.md and its pictures from the finished holes, so the guide always fits the game.

    python tools/courses_doc.py                  all courses with pictures (about 5 minutes)
    python tools/courses_doc.py --text           only the text
    python tools/courses_doc.py clover frost     pictures of these courses, text of all

Needs Pillow (the venv of tools/setup.sh content has it) and the picture tool in tools/render.
"""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PICTURES = ROOT / "docs" / "pictures"
SIZE = 560, 350  # one hole on the sheet
COLUMNS = 3
VIEW = "orbit:32,33"

INTRO = """# The courses

{count} holes on {courses} courses, all made for this game: every shape, texture and machine comes from `content/`. A computer opponent has
proven for each of them that the cup can be reached, that no ball gets stuck and that the par is fair. This page is written by
`tools/courses_doc.py`; do not edit it by hand.

"""


def read(path):
    return json.loads(path.read_text())


def courses():
    found = [read(path) for path in sorted((ROOT / "assets" / "courses").glob("*.json"))]
    return sorted(found, key=lambda course: course["difficulty"])


def sheet(course):
    """All holes of a course in one picture."""
    from PIL import Image

    tiles = []
    with tempfile.TemporaryDirectory() as folder:
        for hole in course["holes"]:
            out = Path(folder) / f"{hole}.png"
            size = f"{SIZE[0] * 2}x{SIZE[1] * 2}"
            command = ["node", ROOT / "tools/render/hole.mjs", hole, "--view", VIEW, "--size", size, "--out", out]
            subprocess.run([str(word) for word in command], check=True, stdout=subprocess.DEVNULL)
            tiles.append(Image.open(out).convert("RGB").resize(SIZE, Image.LANCZOS))
    rows = -(-len(tiles) // COLUMNS)
    whole = Image.new("RGB", (SIZE[0] * COLUMNS, SIZE[1] * rows), "white")
    for index, tile in enumerate(tiles):
        whole.paste(tile, (index % COLUMNS * SIZE[0], index // COLUMNS * SIZE[1]))
    PICTURES.mkdir(parents=True, exist_ok=True)
    whole.save(PICTURES / f"{course['id']}.jpg", quality=82, optimize=True, progressive=True)


def text(all_courses):
    count = sum(len(course["holes"]) for course in all_courses)
    parts = [INTRO.format(count=count, courses=len(all_courses))]
    for course in all_courses:
        holes = [read(ROOT / "assets" / "holes" / f"{name}.json") for name in course["holes"]]
        stars = "★" * course["difficulty"] + "☆" * (5 - course["difficulty"])
        par = sum(hole["par"] for hole in holes)
        parts.append(f"## {course['name']}\n\n*{course['tagline']}.* {stars}, par {par}\n\n")
        if (PICTURES / f"{course['id']}.jpg").exists():
            parts.append(f"![{course['name']}](pictures/{course['id']}.jpg)\n\n")
        parts.append("| | Hole | Par | What it says on the tee |\n|---|---|---|---|\n")
        parts += [f"| {i} | {hole['name']} | {hole['par']} | {hole['hint']} |\n" for i, hole in enumerate(holes, 1)]
        parts.append("\n")
    (ROOT / "docs" / "COURSES.md").write_text("".join(parts).rstrip() + "\n")


def main(words):
    all_courses = courses()
    chosen = [word for word in words if not word.startswith("--")]
    if "--text" not in words:
        for course in all_courses:
            if not chosen or course["id"] in chosen:
                sheet(course)
                print(course["name"])
    text(all_courses)
    print("docs/COURSES.md")


if __name__ == "__main__":
    main(sys.argv[1:])
