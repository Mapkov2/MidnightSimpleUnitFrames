"""Build the three static bar overlays used by MSUF_UF_TextureLayer.lua."""

import argparse
import math
from pathlib import Path
import struct
import zlib


OUTPUT = Path(__file__).resolve().parents[1] / "MidnightSimpleUnitFrames/Media/Effects"
WIDTH = 1024
# At a 280 px track the stroke is about 2 px wide. Prefilter in track
# coordinates so a slant still samples intermediate opacity after reduction.
HALF_STROKE = 0.00405
SIGMA = 0.00205
INK = (12, 10, 16)


def coverage(distance):
    """Integral of a Gaussian across the stroke, sampled at the texel center."""
    scale = SIGMA * math.sqrt(2)
    return 0.5 * (math.erf((distance + HALF_STROKE) / scale)
                  - math.erf((distance - HALF_STROKE) / scale))


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))


def overlay(shape, height):
    rows = bytearray()
    for y in range(height):
        v = (y + 0.5) / height
        shift = (v - 0.5) * 0.032 if shape == "_slant" else 0
        inset = (1 - v) / 32 if shape == "_both" else 0
        spacing = (1 - 2 * inset) / 10
        rows.append(0)  # PNG scanline without a prediction filter
        for x in range(WIDTH):
            u = (x + 0.5) / WIDTH - shift - inset
            index = round(u / spacing)
            alpha = round(210 * coverage(u - index * spacing)) if 1 <= index <= 9 else 0
            rows.extend((*INK, alpha))
    header = struct.pack(">2I5B", WIDTH, height, 8, 6, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for suffix, height in (("", 2), ("_slant", 64), ("_both", 64)):
        path = OUTPUT / ("msuf_tenths" + suffix + ".png")
        data = overlay(suffix, height)
        if args.check:
            if path.read_bytes() != data:
                raise SystemExit(f"Out of date: {path}")
        else:
            path.write_bytes(data)
        print(path.name, len(data))


if __name__ == "__main__":
    main()

