"""Generate the rounded icon shape media steps: masks in Media/Masks, rings in Media/Borders.

A rounded icon is the square icon with rounded corners following the corner rounding strength
(bars.roundedCornerStrength 1-5): strength 3 keeps the original Masks/rounded_mask.tga (radius ~5.25 u, 21 px of
128) and Borders/msuf_portrait_ring_rounded.tga untouched; the other steps end in _s<step> (ids ROUNDED_S<step>).
The new rings are white thin outlines like slanted_icon_ring.tga and circle_ring_thin.tga, so SetVertexColor tints
them cleanly.

Distances are in "u", 1/32 of the icon side, with the same antialiased profiles as tools/generate_aura_icon_skins.py
and tools/generate_slanted_icon_shapes.py, so the files are byte-reproducible without Pillow.

Usage:
  python tools/generate_rounded_icon_shapes.py            # write the media (steps 1, 2, 4, 5)
  python tools/generate_rounded_icon_shapes.py --check    # exit 1 when the files differ
"""

import argparse
import sys

from generate_aura_icon_skins import ROOT, Canvas, clamp01, rounded_distance, step, supersample, tga_bytes

MEDIA = ROOT / "MidnightSimpleUnitFrames" / "Media"
SIZE = 128
# u, the corner radius by strength. Step 3 is the existing rounded_mask.tga (~5.25 u) and is kept byte-identical.
RADIUS = {1: 2.0, 2: 3.5, 4: 7.0, 5: 9.0}
RING = 0.75  # u: 3 px of 128, matching slanted_icon_ring.tga and circle_ring_thin.tga
SOFT = 0.25  # u: one texel of antialiasing


def rounded_d(x, y, radius):
    """Signed distance (u, positive outward) to a rounded square spanning -16..16."""
    return rounded_distance(abs(x) - 16.0, abs(y) - 16.0, radius)


def mask(u, v, radius):
    d = rounded_d(u * 32 - 16, v * 32 - 16, radius)
    return step(0.0, d, SOFT), 1.0


def ring(u, v, radius):
    d = rounded_d(u * 32 - 16, v * 32 - 16, radius)
    return min(step(0.0, d, SOFT), step(RING, -d, SOFT)), 1.0


def render(fn):
    image = Canvas(SIZE, SIZE)
    for py in range(SIZE):
        for px in range(SIZE):
            alpha, lum = supersample(fn, px, py, SIZE)
            image.alpha[py][px] = round(255 * clamp01(alpha))
            image.lum[py][px] = round(255 * clamp01(lum))
    return image


def shape_files():
    files = {}
    for strength, radius in RADIUS.items():
        suffix = "_s" + str(strength) + ".tga"
        files["Masks/rounded_mask" + suffix] = render(lambda u, v, r=radius: mask(u, v, r))
        files["Borders/msuf_portrait_ring_rounded" + suffix] = render(lambda u, v, r=radius: ring(u, v, r))
    return files


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    stale = []
    files = shape_files()
    for name, image in files.items():
        data, target = tga_bytes(image), MEDIA / name
        if args.check:
            if not target.is_file() or target.read_bytes() != data:
                stale.append(name)
            continue
        target.write_bytes(data)
    if stale:
        print("stale rounded icon shapes: " + ", ".join(sorted(stale)))
        return 1
    print(("checked " if args.check else "wrote ") + str(len(files)) + " rounded icon shape textures")
    return 0


if __name__ == "__main__":
    sys.exit(main())
