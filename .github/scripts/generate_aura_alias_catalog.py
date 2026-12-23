"""Repack the Retail SpellName groups into indexed pages of successor IDs.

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


# Tags are ordered by the width of the payload where possible. The Lua
# reader skips records using just the ID increment and record size.
# Frequent gap/jump pairs need one byte. Extended tags give short
# positive jumps more codes than the relatively rare backwards jumps.
DIRECT = [(gap, jump) for jump, count in enumerate((10, 5, 3, 2), 1) for gap in range(count)]
DIRECT += [(0, jump) for jump in range(5, 11)]
DIRECT += [(0, -1), (0, -2), (1, -2), (0, -3), (2, -3), (0, -4)]
EXTRA = [(0, 1, 74), (0, 1, 168), (1, 1, 74), (2, 1, 74)]
EXTRA += [(gap, 2, 7036 + i * RADIX**2) for gap, count in enumerate((5, 2, 1, 1)) for i in range(count)]
GAPS = 12
RUNS = (2, 3, 4, 6, 10, 16)
FIRST_WIDTH = len(DIRECT) + len(EXTRA)
FIRST_RUN = FIRST_WIDTH + 3 * GAPS
FIRST_SKIP = FIRST_RUN + len(RUNS)
assert FIRST_SKIP + 7 == RADIX
SHORT = {pair: chr(33 + i) for i, pair in enumerate(DIRECT)}
EXTENDED = {gap: [(chr(33 + i + len(DIRECT)), width, base)
                  for i, (g, width, base) in enumerate(EXTRA) if g == gap] for gap in range(GAPS)}


def record(gap, source, target, banks):
    jump = target - source
    short = SHORT.get((gap, jump))
    if short:
        return short
    for tag, width, base in EXTENDED[gap]:
        if base <= jump < base + RADIX**width:
            return tag + digits(jump - base, width)
    if -20 <= jump <= 73:
        width, value = 1, jump + 20
    elif -1800 <= jump <= 7035:
        width, value = 2, jump + 1800
    else:
        # A dense region number + two digits within the region address
        # every ID, including isolated IDs in otherwise empty regions.
        region, local_id = divmod(target, PAGE**2)
        width, value = 3, banks[region] * PAGE**2 + local_id
    return chr(33 + FIRST_WIDTH + (width - 1) * GAPS + gap) + digits(value, width)


def pack(groups):
    edges = {}
    for group in groups:
        if len(group) < 2 or tuple(sorted(group)) != group:
            raise ValueError("unordered group")
        for spell, target in zip(group, group[1:] + group[:1]):
            if spell <= 0 or spell in edges:
                raise ValueError("invalid or duplicate spell")
            edges[spell] = target
    regions = sorted({spell // PAGE**2 for spell in edges})
    banks = {region: i for i, region in enumerate(regions)}
    if len(banks) > RADIX:
        raise ValueError("too many nonempty regions")
    offsets, stream = [], []
    length = through = 0
    # Never span a page: every page must be independently searchable.
    for spell, target in sorted(edges.items()):
        if spell <= through:
            continue
        page = spell // PAGE
        while len(offsets) <= page:
            through = len(offsets) * PAGE - 1
            offsets.append(length)
        gap = spell - through - 1
        through = spell
        if gap >= GAPS:
            skip, gap = divmod(gap, GAPS)
            stream.append(chr(33 + FIRST_SKIP + skip - 1))
            length += 1
        if not gap and target == spell + 1:
            count = 1
            while count < RUNS[-1] and spell % PAGE + count < PAGE and edges.get(spell + count) == target + count:
                count += 1
            if count > 1:
                span = max(run for run in RUNS if run <= count)
                stream.append(chr(33 + FIRST_RUN + RUNS.index(span)))
                through += span - 1
                length += 1
                continue
        text = record(gap, spell, target, banks)
        stream.append(text)
        length += len(text)
    offsets.append(length)
    # Subtract a linear prediction within each region. The remaining
    # differences all fit into two printable digits instead of three.
    count = regions[-1] + 1 if regions else 0
    directory = [digits(count, 2)]
    leaves = []
    for region in range(count):
        if region not in banks:
            directory.append(digits(0, 6))
            continue
        start = region * PAGE
        bounds = offsets[start:start + PAGE + 1]
        bounds.extend([bounds[-1]] * (PAGE + 1 - len(bounds)))
        deltas = [offset - i * PAGE for i, offset in enumerate(bounds)]
        base = min(deltas)
        directory.append(digits(2 + count * 6 + len(leaves) * 2, 3) + digits(base + PAGE**2, 3))
        leaves.extend(digits(offset - base, 2) for offset in deltas)
    # The Lua reader indexes this final array backwards using negative offsets.
    reverse = [digits(region, 2) for region in reversed(regions)]
    return "".join(directory + leaves + reverse), "".join(stream)


def unpack(index, data):
    edges = {}
    for page in range(number(index[:2]) * PAGE):
        region, local_page = divmod(page, PAGE)
        at = 2 + region * 6
        start = number(index[at:at + 3])
        if start == 0:
            continue
        base = number(index[at + 3:at + 6]) - PAGE**2 + local_page * PAGE
        offset = start + local_page * 2
        pos = base + number(index[offset:offset + 2])
        end = base + PAGE + number(index[offset + 2:offset + 4])
        spell = page * PAGE - 1
        while pos < end:
            tag = number(data[pos])
            pos += 1
            if tag >= FIRST_SKIP:
                spell += (tag - FIRST_SKIP + 1) * GAPS
                continue
            if tag >= FIRST_RUN:
                for _ in range(RUNS[tag - FIRST_RUN]):
                    spell += 1
                    edges[spell] = spell + 1
                continue
            if tag < len(DIRECT):
                gap, jump = DIRECT[tag]
                spell += gap + 1
                edges[spell] = spell + jump
                continue
            if tag < FIRST_WIDTH:
                gap, width, bias = EXTRA[tag - len(DIRECT)]
            else:
                size, gap = divmod(tag - FIRST_WIDTH, GAPS)
                width, bias = size + 1, (-20, -1800, 0)[size]
            spell += gap + 1
            value = number(data[pos:pos + width])
            pos += width
            if width == 3:
                bank, local_id = divmod(value, PAGE**2)
                address = len(index) - 2 * (bank + 1)
                edges[spell] = number(index[address:address + 2]) * PAGE**2 + local_id
            else:
                edges[spell] = spell + value + bias
        assert pos == end
    yield from groups_from_edges(edges)


def groups_from_edges(edges):
    for spell in list(edges):
        if spell not in edges:
            continue
        group = [spell]
        target = edges.pop(spell)
        while target != spell:
            group.append(target)
            target = edges.pop(target)
        yield tuple(group)


def unpack_v1(index, data):
    """Read the previous 3-digit-offset format when upgrading an existing export."""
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
    yield from groups_from_edges(edges)


def render(source, field):
    owner = "MSUF.MSUF_Auras3.AuraAliasCatalog." + field
    if owner + " = [[\n" in source:
        header, data = source.split(owner + " = [[\n", 1)
        groups = list(b89_groups(data.rsplit("]]", 1)[0]))
    else:
        header, text = source.split(owner + "Index = " + START, 1)
        index, data = text.split(END + "\n" + owner + " = " + START, 1)
        reader = unpack_v1 if "indexed successor deltas" in header else unpack
        groups = list(reader(index, data.rsplit(END, 1)[0]))
    index, data = pack(groups)
    if (index + END).find(END) != len(index) or (data + END).find(END) != len(data) or list(unpack(index, data)) != sorted(groups):
        raise ValueError("unrepresentable catalog or round-trip mismatch")
    header = header.replace("b89 IDs", "indexed pages").replace("indexed successor deltas", "indexed pages")
    header = header.replace('width = 4, encoding = "b89"', 'encoding = "successor"')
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
