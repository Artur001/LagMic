#!/usr/bin/env python3
"""Builds sim/data/api.json, the API database of the headless engine (sim/lib/engine).

It merges two public sources: the client's API dump (classes, members, types, security, enums) and the default
property values that ship with the open source `rbx_reflection_database` crate (Rojo and Lune use the same file).
The BrickColor palette comes from the `rbx_types` crate.

Usage: tools/api_trim.py <Mini-API-Dump.json> [database.msgpack] [output.json]
The dump is in https://github.com/MaximumADHD/Roblox-Client-Tracker; the database is found in the sources that cargo
keeps after tools/setup.sh has installed rojo.

Output, kept short on purpose because it is parsed on every test run:
  classes[name] = {
    s: superclass, t: tags as letters (N not creatable, S service, R not replicated, D deprecated),
    p: { property: [type, flags, write capability, read capability, alias] },
    m: { method: [flags, parameters, result types, capability, alias] },   parameters: [name, type, default]
    e: { event: [flags, capability] }, c: { callback: [flags, capability] },
    d: { property: default value } (only where it differs from the superclass),
  }
  enums[name] = [item, value, item, value, ...]
  brickColors = [number, name, red, green, blue, ...]
Types: b bool, i int, l int64, f float, d double, s string, #Enum, @Class, otherwise the datatype or group name; a
trailing ? allows nil. Flags: r read only, w write only, n not replicated, d deprecated, y yields, h hidden.
Default values are plain JSON or ["Type", numbers...], the encoding that tools/place_to_json.luau uses as well.
"""

import glob
import json
import math
import os
import re
import struct
import sys

PRIMITIVES = {"bool": "b", "int": "i", "int64": "l", "float": "f", "double": "d", "string": "s"}
RENAMED = {
    "CoordinateFrame": "CFrame",
    "OptionalCoordinateFrame": "CFrame?",
    "Color3uint8": "Color3",
    "BinaryString": "s",
    "ProtectedString": "s",
}
CLASS_TAGS = {"NotCreatable": "N", "Service": "S", "NotReplicated": "R", "Deprecated": "D"}
# Capabilities that ordinary game scripts never have.
PRIVILEGED = {
    "RobloxScriptSecurity": "RobloxScript",
    "RobloxSecurity": "RobloxEngine",
    "PluginSecurity": "Plugin",
    "LocalUserSecurity": "LocalUser",
    "NotAccessibleSecurity": "NotAccessible",
    "PluginOrOpenCloud": "PluginOrOpenCloud",
    "InternalTest": "InternalTest",
    "Assistant": "Assistant",
}
# Parameters that may be left out although the dump does not say so.
OPTIONAL = {("Instance", "WaitForChild", "timeOut"), ("Player", "Kick", "message")}


def read_msgpack(data):
    position = 0

    def take(count):
        nonlocal position
        position += count
        return data[position - count : position]

    def number(fmt):
        return struct.unpack(fmt, take(struct.calcsize(fmt)))[0]

    def mapping(count):
        result = {}
        for _ in range(count):
            key = value()
            result[str(key) if isinstance(key, (list, dict)) else key] = value()
        return result

    scalars = {
        0xCA: ">f", 0xCB: ">d", 0xCC: ">B", 0xCD: ">H", 0xCE: ">I", 0xCF: ">Q",
        0xD0: ">b", 0xD1: ">h", 0xD2: ">i", 0xD3: ">q",
    }  # fmt: skip

    def value():
        tag = take(1)[0]
        if tag < 0x80:
            return tag
        if tag < 0x90:
            return mapping(tag & 15)
        if tag < 0xA0:
            return [value() for _ in range(tag & 15)]
        if tag < 0xC0:
            return take(tag & 31).decode()
        if tag >= 0xE0:
            return tag - 256
        if tag in scalars:
            return number(scalars[tag])
        if tag == 0xC0:
            return None
        if tag in (0xC2, 0xC3):
            return tag == 0xC3
        if tag in (0xC4, 0xC5, 0xC6):
            return take(number({0xC4: ">B", 0xC5: ">H", 0xC6: ">I"}[tag]))
        if tag in (0xD9, 0xDA, 0xDB):
            return take(number({0xD9: ">B", 0xDA: ">H", 0xDB: ">I"}[tag])).decode()
        if tag in (0xDC, 0xDD):
            return [value() for _ in range(number(">H" if tag == 0xDC else ">I"))]
        if tag in (0xDE, 0xDF):
            return mapping(number(">H" if tag == 0xDE else ">I"))
        raise ValueError(f"unknown msgpack tag {tag:#x}")

    return value()


def type_code(value_type):
    name, optional = value_type["Name"], ""
    if name.endswith("?"):
        name, optional = name[:-1], "?"
    category = value_type["Category"]
    if category == "Primitive":
        return PRIMITIVES.get(name, name) + optional
    if category == "Enum":
        return "#" + name + optional
    if category == "Class":
        return "@" + name + optional
    return RENAMED.get(name, name) + optional


def string_tags(entry):
    return {tag for tag in entry.get("Tags", []) if isinstance(tag, str)}


def alias_of(entry):
    for tag in entry.get("Tags", []):
        if isinstance(tag, dict):
            return tag["PreferredDescriptorName"]
    return None


def capability(security, capabilities):
    if security in PRIVILEGED:
        return PRIVILEGED[security]
    for name in capabilities or []:
        if name in PRIVILEGED:
            return PRIVILEGED[name]
    return ""


def trimmed(values):
    """Drops empty values from the end of a record; the reader treats missing as empty."""
    while values and values[-1] in ("", None, []):
        values.pop()
    return values


def number_text(value):
    """Shortest text that still gives the same 32-bit float. JSON has no infinity, so that is spelled out."""
    if isinstance(value, float):
        if math.isinf(value):
            return ["number", "inf" if value > 0 else "-inf"]
        for digits in range(1, 10):
            short = float(f"{value:.{digits}g}")
            if struct.pack("<f", short) == struct.pack("<f", value):
                return int(short) if short == int(short) and abs(short) < 1e15 else short
    return value


def flat(value):
    if isinstance(value, list):
        return [number_text(item) for part in value for item in flat(part)]
    return [value]


def default_value(variant):
    """rbx_types value ({type: value}) -> our JSON encoding; None when scripts cannot see such a value."""
    kind, value = next(iter(variant.items()))
    if kind in ("Bool", "Int32", "Int64", "Float32", "Float64", "String", "ContentId"):
        return number_text(value)
    if kind in ("Enum", "BrickColor", "Axes", "Faces"):
        return [kind, value]
    if kind == "Color3uint8":
        return ["Color3"] + [number_text(channel / 255) for channel in value]
    if kind in ("Vector2", "Vector3", "CFrame", "Color3", "UDim", "UDim2", "NumberRange", "Vector3int16", "Rect", "Ray"):
        return [kind] + flat(value)
    if kind in ("NumberSequence", "ColorSequence"):
        return [kind] + flat(value[0])
    if kind == "Font":
        return [kind] + value[:3]
    if kind == "Content":
        return ["Content", value["Uri"]] if isinstance(value, dict) else ["Content"]
    return None


def build(dump, database):
    defaults_by_class = {name: entry[4] for name, entry in database[1].items()}
    classes, children = {}, {}
    for entry in dump["Classes"]:
        children.setdefault(entry["Superclass"], []).append(entry["Name"])

    for entry in dump["Classes"]:
        record = {"s": entry["Superclass"]}
        letters = "".join(CLASS_TAGS[tag] for tag in CLASS_TAGS if tag in string_tags(entry))
        if letters:
            record["t"] = letters
        for member in entry["Members"]:
            tags = string_tags(member)
            if "NotScriptable" in tags:
                continue
            kind, name = member["MemberType"], member["Name"]
            capabilities = member.get("Capabilities")
            flags = "d" if "Deprecated" in tags else ""
            flags += "h" if "Hidden" in tags else ""
            alias = alias_of(member)
            if kind == "Property":
                security = member["Security"]
                wanted = capabilities if isinstance(capabilities, dict) else {}
                flags += "r" if "ReadOnly" in tags else ""
                flags += "w" if "WriteOnly" in tags else ""
                flags += "n" if "NotReplicated" in tags else ""
                read = capability(security["Read"], wanted.get("Read"))
                write = capability(security["Write"], wanted.get("Write")) or read
                record.setdefault("p", {})[name] = trimmed([type_code(member["ValueType"]), flags, write, read, alias])
                continue
            blocked = capability(member["Security"], capabilities if isinstance(capabilities, list) else None)
            if kind == "Function":
                flags += "y" if tags & {"Yields", "CanYield"} else ""
                results = member["ReturnType"] if isinstance(member["ReturnType"], list) else [member["ReturnType"]]
                parameters = []
                for p in member["Parameters"]:
                    default = "nil" if (entry["Name"], name, p["Name"]) in OPTIONAL else p.get("Default")
                    parameters.append(trimmed([p["Name"], type_code(p["Type"]), default]))
                if blocked:
                    parameters, results = [], []
                codes = [type_code(result) for result in results]
                codes = [] if codes == ["null"] else codes
                record.setdefault("m", {})[name] = trimmed([flags, parameters, codes, blocked, alias])
            elif kind == "Event":
                record.setdefault("e", {})[name] = trimmed([flags, blocked, alias])
            elif kind == "Callback":
                record.setdefault("c", {})[name] = trimmed([flags, blocked, alias])
        classes[entry["Name"]] = record

    def visible(name):
        while name in classes:
            yield from classes[name].get("p", {})
            name = classes[name]["s"]

    known = {}
    for name in classes:
        found = {}
        source = defaults_by_class.get(name, {})
        for prop in set(visible(name)):
            if prop in source:
                value = default_value(source[prop])
                if value is not None:
                    found[prop] = value
        known[name] = found

    # Abstract classes have no defaults of their own: take the most common value among their subclasses.
    def settle(name):
        below = [settle(child) for child in children.get(name, [])]
        if not known[name]:
            votes = {}
            for values in below:
                for prop, value in values.items():
                    if prop in classes_visible[name]:
                        votes.setdefault(prop, []).append(json.dumps(value))
            known[name] = {
                prop: json.loads(max(sorted(set(texts)), key=texts.count)) for prop, texts in votes.items()
            }
        return known[name]

    classes_visible = {name: set(visible(name)) for name in classes}
    settle("Instance")

    for name, record in classes.items():
        inherited = {}
        above = record["s"]
        while above in classes:
            for prop, value in known[above].items():
                inherited.setdefault(prop, value)
            above = classes[above]["s"]
        own = {prop: value for prop, value in sorted(known[name].items()) if inherited.get(prop) != value}
        if own:
            record["d"] = own

    enums = {}
    for entry in dump["Enums"]:
        enums[entry["Name"]] = [part for item in entry["Items"] for part in (item["Name"], item["Value"])]
    return {"version": ".".join(str(part) for part in database[0]), "classes": classes, "enums": enums}


def brick_colors():
    source = max(glob.glob(os.path.expanduser("~/.cargo/registry/src/*/rbx_types-*/src/brick_color.rs")))
    with open(source, encoding="utf-8") as file:
        rows = re.findall(r'\[\w+, "([^"]+)", (\d+), \((\d+), (\d+), (\d+)\)\]', file.read())
    return [part for name, number, r, g, b in rows for part in (int(number), name, int(r), int(g), int(b))]


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    args = sys.argv[1:]
    if not args:
        sys.exit(__doc__)
    dump_path = args[0]
    if len(args) > 1:
        database_path = args[1]
    else:
        found = glob.glob(os.path.expanduser("~/.cargo/registry/src/*/rbx_reflection_database-*/database.msgpack"))
        database_path = max(found, key=lambda path: path.split("roblox-")[-1])
    output = args[2] if len(args) > 2 else os.path.join(here, "..", "sim", "data", "api.json")
    with open(dump_path, encoding="utf-8-sig") as file:
        dump = json.load(file)
    with open(database_path, "rb") as file:
        database = read_msgpack(file.read())
    api = build(dump, database)
    api["brickColors"] = brick_colors()
    text = json.dumps(api, separators=(",", ":"), ensure_ascii=False)
    with open(output, "w", encoding="utf-8") as file:
        file.write(text + "\n")
    print(f"{output}: {len(api['classes'])} classes, {len(api['enums'])} enums, {len(text) // 1024} KB")


if __name__ == "__main__":
    main()
