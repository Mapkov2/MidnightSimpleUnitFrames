"""Repack the Retail SpellName groups into indexed, cyclic ID deltas.

Pass a directory of original b89 exports (or a previous compact export) to
--input. No live spell lookup is needed. The input, including its locale and
build, is authoritative. Re-read all groups from each output before writing.
"""
from __future__ import annotations

import argparse
from pathlib import Path

RADIX = 94
PAGE = 94
START = "[=====[\n"
END = "]=====]"
B89 = "".join(chr(i) for i in range(33, 125) if i not in (91, 92, 93))
TARGET = Path(__file__).resolve().parents[2] / "MidnightSimpleUnitFrames/Auras3/AliasData"


def digits(value, width):
    out = ""
    for _ in range(width):
        value, digit = divmod(value, RADIX)
        out = chr(33 + digit) + out
    if value:
        raise ValueError("ID or offset exceeds the packed range")
    return out


def number(text):
    value = 0
    for char in text:
        value = value * RADIX + ord(char) - 33
    return value


def b89_groups(data):
    for line in data.splitlines():
        if not line:
            continue
        group = []
        pos = 0
        while pos < len(line):
            bank = max(0, ord(line[pos]) - 124)
            pos += int(bank > 0)
            value = bank
            for char in line[pos:pos + 3]:
                value = value * 89 + B89.index(char)
            group.append(value)
            pos += 3
        yield tuple(group)


def pack(groups):
    # The successor of the last ID is the first. Each ID appears exactly
    # once. Its successor can be looked up without decoding the entire file.
    edges = {}
    for group in groups:
        if len(group) < 2 or tuple(sorted(group)) != group:
            raise ValueError("unordered group")
        for spell, target in zip(group, group[1:] + group[:1]):
            if spell <= 0 or spell in edges:
                raise ValueError("invalid or duplicate spell")
            edges[spell] = target - spell
    offsets, stream = [], []
    length = 0
    for spell, jump in sorted(edges.items()):
        page = spell // PAGE
        while len(offsets) <= page:
            previous = len(offsets) * PAGE - 1
            offsets.append(digits(length, 3))
        gap = spell - previous - 1
        previous = spell
        if gap >= 12:
            stream.append(chr(33 + 93) + chr(33 + gap))
            gap = 0
            length += 2
        if gap < 8 and -1 <= jump <= 4:
            tag = 4 if jump == -1 else jump - 1
            record = chr(33 + tag * 8 + gap)
        else:
            value = 2 * abs(jump) - 2 + (jump < 0)
            width = 1 if value < RADIX else 2 if value < RADIX**2 else 3 if value < RADIX**3 else 4
            record = chr(33 + 40 + (width - 1) * 12 + gap) + digits(value, width)
        stream.append(record)
        length += len(record)
    offsets.append(digits(length, 3))
    # A two-level directory omits empty regions of the spell ID space.
    # Each nonempty region carries PAGE starting offsets plus the end.
    regions = (len(offsets) - 2) // PAGE + 1
    directory = [digits(regions, 3)]
    leaves = []
    for region in range(regions):
        start = region * PAGE
        bounds = offsets[start:start + PAGE + 1]
        if bounds[0] == bounds[-1]:
            directory.append(digits(0, 3))
        else:
            directory.append(digits(3 * (regions + 1 + len(leaves)), 3))
            leaves.extend(bounds)
            leaves.extend([bounds[-1]] * (PAGE + 1 - len(bounds)))
    return "".join(directory + leaves), "".join(stream)


def unpack(index, data):
    edges = {}
    for page in range(number(index[:3]) * PAGE):
        region, local_page = divmod(page, PAGE)
        at = 3 + region * 3
        start = number(index[at:at + 3])
        if start == 0:
            continue
        offset = start + local_page * 3
        pos = number(index[offset:offset + 3])
        end = number(index[offset + 3:offset + 6])
        spell = page * PAGE - 1
        while pos < end:
            tag = number(data[pos])
            pos += 1
            if tag == 93:
                spell += number(data[pos])
                pos += 1
            elif tag < 40:
                spell += tag % 8 + 1
                edges[spell] = spell + (tag // 8 + 1 if tag < 32 else -1)
            else:
                width, gap = divmod(tag - 40, 12)
                spell += gap + 1
                value = number(data[pos:pos + width + 1])
                pos += width + 1
                edges[spell] = spell + (value // 2 + 1) * (-1 if value % 2 else 1)
        assert pos == end
    for spell in list(edges):
        if spell not in edges:
            continue
        group = [spell]
        target = edges.pop(spell)
        while target != spell:
            group.append(target)
            target = edges.pop(target)
        yield tuple(group)


def render(source, field):
    owner = "MSUF.MSUF_Auras3.AuraAliasCatalog." + field
    if owner + " = [[\n" in source:
        header, data = source.split(owner + " = [[\n", 1)
        groups = list(b89_groups(data.rsplit("]]", 1)[0]))
    else:
        header, text = source.split(owner + "Index = " + START, 1)
        index, data = text.split(END + "\n" + owner + " = " + START, 1)
        groups = list(unpack(index, data.rsplit(END, 1)[0]))
    index, data = pack(groups)
    if (index + END).find(END) != len(index) or (data + END).find(END) != len(data) or list(unpack(index, data)) != sorted(groups):
        raise ValueError("unrepresentable catalog or round-trip mismatch")
    header = header.replace("b89 IDs", "indexed successor deltas").replace('width = 4, encoding = "b89"', 'encoding = "successor"')
    return (header + owner + "Index = " + START + index + END + "\n"
            + owner + " = " + START + data + END + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, default=TARGET)
    parser.add_argument("--output", type=Path, default=TARGET)
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    files = sorted(args.input.glob("MSUF_Auras3_AliasData_*.lua"))
    if len(files) != 12:
        raise SystemExit("Expected common and eleven locale inputs")
    for path in files:
        field = "common" if path.stem.endswith("_Common") else "localized"
        source = path.read_text(encoding="ascii")
        result = render(source, field)
        dest = args.output / path.name
        if args.verify:
            if result != dest.read_text(encoding="ascii"):
                raise SystemExit(f"{dest}: data mismatch")
        else:
            dest.write_text(result, encoding="ascii", newline="\n")
        print(path.name, len(source), len(result), flush=True)


if __name__ == "__main__":
    main()
