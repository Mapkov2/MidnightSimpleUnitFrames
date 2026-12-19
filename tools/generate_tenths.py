"""Build the static bar overlays and health masks used by MSUF_UF_TextureLayer.lua."""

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
    return png(WIDTH, height, rows)


def png(width, height, rows):
    header = struct.pack(">2I5B", width, height, 8, 6, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


# Slant strength (bars.slantedBarStrength) -> texels of the 256 px track a slanted corner loses, as the slanted bar
# masks cut them (.github/scripts/generate_slanted_bar_media.py). Strength 3 keeps the original names.
SLOPE = {1: 6, 2: 8, 3: 10, 4: 14, 5: 18}
SLANTS = ("right_up", "right_down", "left_up", "left_down", "both_up", "both_down")


def gap_styles():
    yield "", "", 10
    for strength, slope in SLOPE.items():
        for style in SLANTS:
            yield style, style + ("" if strength == 3 else "_s" + str(strength)), slope
    for strength in range(1, 6):
        yield "round" + str(strength), "round" + str(strength), 10


def gap_assets():
    for size, gap in (("", 0.014), ("_wide", 0.026)):
        for vertical in (False, True):
            root = "_gap" + size + ("_vertical" if vertical else "")
            for style, name, slope in gap_styles():
                yield root + ("_" + name if name else ""), split_mask(style, vertical, gap, slope=slope)
                if vertical and style.startswith("round"):
                    yield root + "_" + name + "_top", split_mask(style, vertical, gap, True)
                elif vertical and style:
                    for band in range(1, 5):
                        yield f"{root}_{name}_p{band}", split_mask(style, vertical, gap, power=band / 5, slope=slope)


def split_mask(style, vertical, gap, top_only=False, power=0, slope=10):
    """One alpha field per silhouette. Native masks sample the complete file."""
    width, height = ((256, 256) if vertical else (WIDTH, 64)) if style else ((2, WIDTH) if vertical else (WIDTH, 2))
    radius = int(style[-1]) + 0.5 if style.startswith("round") else 0
    rows = bytearray()
    for y in range(height):
        v = (y + 0.5) / height
        # The slanted silhouette moves `slope` texels across a 256-wide track.
        frame_v = v * (1 - power)
        inset = (frame_v if style.endswith("_down") else 1 - frame_v) * slope / 256
        left = inset if style.startswith(("left", "both")) else 0
        right = inset if style.startswith(("right", "both")) else 0
        rows.append(0)
        for x in range(width):
            u = (x + 0.5) / width
            along = v if vertical else (u - left) / (1 - left - right)
            index = round(along * 10)
            distance = abs(along - index / 10) - gap / 2
            alpha = distance * (height if vertical else width) + 0.5 if 1 <= index <= 9 else 1
            if radius:
                # A fixed mask cannot use the frame's nine-slice margins: the
                # internal divisions must stay proportional on resize.
                dx = max(0, radius - min(u, 1 - u) * 240)
                dy = max(0, radius - (v if top_only else min(v, 1 - v)) * 40)
                alpha = min(alpha, (radius - math.hypot(dx, dy)) * 2 + 0.5)
            elif style:
                alpha = min(alpha, min(u - left, 1 - right - u) * width + 0.5)
            rows.extend((255, 255, 255, round(255 * max(0, min(1, alpha)))))
    return png(width, height, rows)


def assets():
    for suffix, height in (("", 2), ("_slant", 64), ("_both", 64)):
        yield suffix, overlay(suffix, height)
    yield from gap_assets()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for suffix, data in assets():
        path = OUTPUT / ("msuf_tenths" + suffix + ".png")
        if args.check:
            if path.read_bytes() != data:
                raise SystemExit(f"Out of date: {path}")
        else:
            path.write_bytes(data)
        print(path.name, len(data))


if __name__ == "__main__":
    main()

