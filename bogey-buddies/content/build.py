"""Builds holes, props, courses and art files from Python into assets/.

    python build.py                     everything
    python build.py clover              a course: its holes, its props, its data and its art file
    python build.py clover_3 lab_1      single holes
    python build.py "windmill*" props   props by name, or all of them
    python build.py courses             only names, light and colours of the courses

Run it from content/ with a Python that has the packages of requirements.txt. Every hole
is checked (golfkit/check.py); the exit code is 1 when something is wrong. Holes of the courses "lab" and "sample" are
for testing the kit and go to build/lab/ instead of assets/.

Art files hold the meshes of many holes and props. So that one hole can be built alone, the meshes of everything built
before are kept in build/kit/, and the art file is put together from there.
"""

import argparse
import fcntl
import fnmatch
import hashlib
import json
import multiprocessing
import os
import pickle
import sys
import time
import traceback
from pathlib import Path

os.environ.setdefault("OMP_NUM_THREADS", "1")  # the processes below share the machine already
sys.path.insert(0, str(Path(__file__).resolve().parent))

from golfkit import check, course, packed, props  # noqa: E402
from golfkit.hole import ASSETS  # noqa: E402

ROOT = ASSETS.parent
STORE = ROOT / "build" / "kit"
LAB = ROOT / "build" / "lab"
KIT = Path(props.__file__).parent
MODELLING = ("forms", "frames", "glyphs", "mesh", "parts", "props", "shading", "shapes")  # what props are made with


# Finished props -------------------------------------------------------------------------------------------------------


class PropStore(dict):
    """The props that golfkit.props has built, kept on disk until the code that makes them changes."""

    def __init__(self):
        super().__init__()
        self.kit = _fingerprint(KIT / f"{name}.py" for name in MODELLING)
        self.marks = {}

    def mark(self, name):
        """Changes whenever the file of the prop, a file it imports from content/props or the modelling code changes."""
        module = props._builders[name][0].__module__
        if module not in self.marks:
            files, open_ = set(), [module]
            while open_:
                found = sys.modules.get(open_.pop())
                if found is None or not getattr(found, "__file__", None) or Path(found.__file__) in files:
                    continue
                files.add(Path(found.__file__))
                for value in list(vars(found).values()):
                    source = getattr(value, "__module__", None) or getattr(value, "__name__", None)
                    if isinstance(source, str) and source.startswith("props."):
                        open_.append(source)
            self.marks[module] = _fingerprint(files)
        return self.marks[module] + self.kit

    def __contains__(self, name):
        if super().__contains__(name):
            return True
        path = STORE / "props" / f"{name}.pkl"
        if name not in props.names() or not path.exists():
            return False
        mark, prop = pickle.loads(path.read_bytes())
        if mark != self.mark(name):
            return False
        super().__setitem__(name, prop)
        return True

    def __setitem__(self, name, prop):
        super().__setitem__(name, prop)
        _keep(STORE / "props" / f"{name}.pkl", (self.mark(name), prop))


def _fingerprint(files):
    digest = hashlib.sha1()
    for path in sorted(files):
        digest.update(path.read_bytes())
    return digest.hexdigest()


def _keep(path, value):
    """Writes a file in one go, so that somebody else's build never reads half of it."""
    path.parent.mkdir(parents=True, exist_ok=True)
    draft = path.with_suffix(f".{os.getpid()}")
    draft.write_bytes(pickle.dumps(value, protocol=5))
    draft.replace(path)


# Work for one process -------------------------------------------------------------------------------------------------


def _start():
    props._built = PropStore()


def _guarded(work):
    """Runs one job; a mistake in one hole must not stop the others."""
    kind, name, thorough = work
    start = time.time()
    try:
        row = build_hole(name, thorough) if kind == "hole" else build_prop(name)
    except Exception as error:  # noqa: BLE001 - whatever an author's code does wrong is reported with its place
        lines = traceback.extract_tb(error.__traceback__)
        own = [line for line in lines if "/content/courses/" in line.filename or "/content/props/" in line.filename]
        place = f"{Path(own[-1].filename).name}:{own[-1].lineno}: " if own else ""
        inner = lines[-1]
        if not own:
            detail = "\n" + traceback.format_exc()[-1500:]
        elif isinstance(error, (ValueError, RuntimeError, KeyError)):
            detail = ""  # these say themselves what the author has to change
        else:
            detail = f" [{Path(inner.filename).name}:{inner.lineno}: {inner.line}]"
        row = {"name": name, "errors": [f"{place}{type(error).__name__}: {error}{detail}"], "warnings": []}
    return {"kind": kind, "seconds": time.time() - start, **row}


def build_prop(name):
    prop = props.get_prop(name)
    prop.write()
    return {
        "name": name, "file": prop.file, "parts": prop.part_count, "drawn": prop.triangle_count, "errors": [],
        "warnings": check.prop_warnings(prop),
    }  # fmt: skip


def build_hole(name, thorough=True):
    made = course.make(name)
    folder = _home(made.course)
    doc = made.to_dict()
    path = folder / "holes" / f"{name}.json"
    if path.exists():
        before = packed.unpack_hole(json.loads(path.read_text()))
        if before.get("solver") and before["physics"] == json.loads(json.dumps(doc["physics"])):
            doc["solver"] = before["solver"]  # still true: nothing the ball touches has changed
    text = json.dumps(packed.pack_hole(doc), separators=(",", ":")) + "\n"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    _keep(STORE / "holes" / f"{name}.pkl", made.meshes)
    own = getattr(made, "check", None)  # places without a ball know themselves what matters
    found = own(doc, len(text)) if own else check.check_hole(made, doc, len(text), thorough)
    return {
        "name": name,
        "title": made.name,
        "par": made.par,
        "props": sorted({p["prop"] for p in doc["art"]["props"]}),
        **found,
    }


def _home(course_id):
    """Where the files of a course go."""
    if course_id not in course.WORKSHOP:
        return ASSETS
    (LAB / "art").mkdir(parents=True, exist_ok=True)
    for name in ("looks.json", "textures", "images", "props", "courses"):
        if not (LAB / name).is_symlink():
            (LAB / name).symlink_to(ASSETS / name)
    return LAB


# Art files ------------------------------------------------------------------------------------------------------------


def write_art(files):
    """Puts the art files of these worlds together from everything that is built."""
    from golfkit import glb

    with open(STORE / "art.lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)  # several people may build at the same time
        for file in sorted(files):
            meshes = [
                mesh
                for name in props.names()
                if props._builders[name][1] == file
                for mesh in props.get_prop(name).meshes
            ]
            if file in course.available():
                for entry in course.entries(file):
                    path = STORE / "holes" / f"{entry.id}.pkl"
                    if not path.exists() and (_home(file) / "holes" / f"{entry.id}.json").exists():
                        _guarded(("hole", entry.id, False))  # built on another computer: do not lose its meshes
                    if path.exists():
                        meshes += pickle.loads(path.read_bytes())
                    else:
                        print(f"{file}.glb: without {entry.id}, which is not built yet or has errors")
            folder = _home(file) / "art"
            if file in course.WORKSHOP:
                _borrow_core(folder)
            if meshes:
                glb.write_art(meshes, folder)


def _borrow_core(folder):
    """The lab uses the art of the props that the game has."""
    source = ASSETS / "art"
    (folder / "index").mkdir(exist_ok=True)
    for path in (*source.glob("*.glb"), *source.glob("index/*.json")):
        link = folder / path.relative_to(source)
        if not link.exists():
            link.symlink_to(path)


# Command line ---------------------------------------------------------------------------------------------------------


def choose(words):
    """Which holes, props and courses the words on the command line mean."""
    holes, chosen, courses = [], [], []
    everything = not words
    for id in course.available():
        if everything or id in words:
            holes += [entry.id for entry in course.entries(id)]
            courses.append(id)
    ids = {entry.id for id in course.available() for entry in course.entries(id)} if words else set()
    for word in words:
        if word in courses:
            chosen += [name for name in props.names() if props._builders[name][1] == word]
        elif word in ("props", "courses"):
            chosen += props.names() if word == "props" else []
            courses += [id for id in course.COURSES if word == "courses"]
        elif word in ids:
            holes.append(word)
        else:
            found = fnmatch.filter(props.names(), word)
            if not found:
                sys.exit(
                    f"nothing is called {word!r}: give a course ({', '.join(course.available())}), a hole or a prop"
                )
            chosen += found
    chosen = props.names() if everything else sorted(set(chosen))
    _stop_if_broken(everything, {course.course_of(name) for name in holes} | {props._builders[n][1] for n in chosen})
    return holes, chosen, sorted(set(courses))


def _stop_if_broken(everything, files):
    """A build without some of its props would write art files with holes in them. Modules are named after their art file."""
    props.names()
    for module, why in props.broken.items():
        needed = everything or module.partition("_")[0] in files | {"core"}
        print(f"content/props/{module} cannot be loaded, {why}", file=sys.stderr)
        if needed:
            sys.exit("nothing was built")


def table(rows):
    heads = ("hole", "name", "par", "parts", "drawn", "collision", "props", "KB", "s", "")
    lines = [heads]
    for row in rows:
        state = "ERROR" if row["errors"] else f"{len(row['warnings'])} hints" if row["warnings"] else "ok"
        cells = [row.get(key, "-") for key in ("title", "par", "parts", "drawn", "collision", "placed", "kilobytes")]
        lines.append((row["name"], *map(str, cells), f"{row['seconds']:.0f}", state))
    widths = [max(len(line[i]) for line in lines) for i in range(len(heads))]
    for line in lines:
        cells = [cell.ljust(w) if i in (0, 1, 9) else cell.rjust(w) for i, (cell, w) in enumerate(zip(line, widths))]
        print("  ".join(cells).rstrip())


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("names", nargs="*", help="courses, holes, props; nothing means everything")
    parser.add_argument(
        "--no-art", action="store_true", help="leave the art files alone (faster; the preview needs them)"
    )
    parser.add_argument("--quick", action="store_true", help="skip the checks that roll balls")
    parser.add_argument("--jobs", type=int, default=3, help="processes at the same time, at most 3")
    options = parser.parse_args()

    began = time.time()
    _start()
    STORE.mkdir(parents=True, exist_ok=True)
    holes, chosen, courses = choose(options.names)
    jobs = max(1, min(options.jobs, 3))
    with multiprocessing.get_context("fork").Pool(jobs, _start) as pool:
        # Props first: holes ask them for their size, and find them finished.
        prop_rows = pool.map(_guarded, [("prop", name, True) for name in chosen], chunksize=1)
        rows = pool.map(_guarded, [("hole", name, not options.quick) for name in holes], chunksize=1)
        used = {name for row in rows for name in row.get("props", [])} - set(chosen)
        prop_rows += pool.map(_guarded, [("prop", name, True) for name in sorted(used)], chunksize=1)

    for id in courses:
        done = (
            [e.id for e in course.entries(id) if (ASSETS / "holes" / f"{e.id}.json").exists()]
            if id in course.available()
            else []
        )
        if id in course.COURSES and (done or "courses" in options.names):
            course.write_course(id, done)
    if not options.no_art:
        files = {row["file"] for row in prop_rows if "file" in row} | {course.course_of(name) for name in holes}
        files |= {"core"}  # the pictures are in there, and no prop says when they change
        files -= {"core"} if (ASSETS / "art" / "bogey_core.glb").exists() and not _core_is_old() else set()
        write_art(files)

    if not options.names:
        tidy(began)

    if rows:
        table(rows)
    asked = {row["name"] for row in rows} | set(chosen)
    for row in prop_rows + rows:
        for kind in ("errors", "warnings") if row["name"] in asked else ("errors",):
            for text in row[kind]:
                print(f"{row['name']}: {'ERROR ' if kind == 'errors' else ''}{text}")
    failed = [row["name"] for row in prop_rows + rows if row["errors"]]
    print(f"{len(rows)} holes, {len(prop_rows)} props" + (f"; failed: {', '.join(failed)}" if failed else ", all good"))
    sys.exit(1 if failed else 0)


def tidy(began):
    """Props that nobody makes any more must not travel with the game. Files that came while this ran belong to somebody else."""
    for path in (ASSETS / "props").glob("*.json"):
        if path.stem not in props.names() and path.stat().st_mtime < began - 1800:
            print(f"{path.stem}: has no source any more, removed")
            path.unlink()


def _core_is_old():
    """Whether a shared prop, a picture that travels with them, or the program that writes art files is newer than their file."""
    made = (ASSETS / "art" / "bogey_core.glb").stat().st_mtime
    sources = [STORE / "props" / f"{name}.pkl" for name in props.names() if props._builders[name][1] == "core"]
    sources += [*(ASSETS / "textures").iterdir(), *(ASSETS / "images").iterdir(), ASSETS / "looks.json"]
    sources.append(Path(__file__).parent / "golfkit" / "glb.py")
    return any(not path.exists() or path.stat().st_mtime > made for path in sources)


if __name__ == "__main__":
    main()
