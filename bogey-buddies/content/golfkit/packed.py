"""Long lists of numbers as short text.

Every hole file becomes a script, and Roblox takes at most 200,000 characters per script. The floor of a hole is by far
the longest part of it, so it is written as "4000 0 1500 250 0 0": thousandths, each the difference to the number one
corner earlier. The game (src/shared/Physics/HoleData.luau) and the renderer (tools/render/lib/content.mjs) read it back.
"""

_LISTS = {"verts": (3, 1000), "tris": (4, 1)}  # name in "physics": numbers that belong together, steps per stud


def pack(numbers, step, scale):
    whole = [round(number * scale) for number in numbers]
    return " ".join(str(n - whole[i - step] if i >= step else n) for i, n in enumerate(whole))


def unpack(text, step, scale):
    whole = []
    for i, word in enumerate(text.split()):
        whole.append(int(word) + (whole[i - step] if i >= step else 0))
    return [n / scale for n in whole] if scale != 1 else whole


def pack_hole(doc):
    """The hole as it is written to its file."""
    if "physics" not in doc:
        return doc  # the clubhouse
    lists = {name: pack(doc["physics"][name], *how) for name, how in _LISTS.items()}
    return {**doc, "physics": {**doc["physics"], **lists}}


def unpack_hole(doc):
    """The hole as the course tools work with it. Files from before the packing are fine too."""
    if "physics" not in doc:
        return doc
    lists = {name: unpack(doc["physics"][name], *how) for name, how in _LISTS.items() if isinstance(doc["physics"][name], str)}
    return {**doc, "physics": {**doc["physics"], **lists}}
