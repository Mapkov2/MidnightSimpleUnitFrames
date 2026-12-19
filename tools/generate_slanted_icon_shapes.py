"""Generate the slanted icon shape media: masks in Media/Masks, rings in Media/Borders.

A slanted icon is the square icon with two opposite corners cut at 45 degrees:
SLANTED cuts the top-left and bottom-right corners, SLANTED_MIRROR the top-right
and bottom-left ones (Auras3/MSUF_Auras3_IconShape.lua, Shape.MEDIA). The mask
(white, the shape in alpha) is also the cooldown swipe; the ring is a white
outline inside the shape's edge, stretched over the icon like the other thin
rings. The cut scales with the icon, like the rounded mask's corner, and follows the slant strength
(bars.slantedBarStrength 1-5): strength 3 is the original cut with the original names and ids, the other steps end
in _s<step> (ids SLANTED_S<step>, SLANTED_MIRROR_S<step>).

Distances are in "u", 1/32 of the icon side, with the same antialiased
profiles as tools/generate_aura_icon_skins.py, so the files are
byte-reproducible without Pillow.

Usage:
  python tools/generate_slanted_icon_shapes.py            # write the media
  python tools/generate_slanted_icon_shapes.py --check    # exit 1 when the files differ
"""

import argparse
import math
import sys

from generate_aura_icon_skins import ROOT, Canvas, clamp01, step, supersample, tga_bytes

MEDIA = ROOT / "MidnightSimpleUnitFrames" / "Media"
SIZE = 128
CUT = {1: 3.0, 2: 5.0, 3: 7.0, 4: 9.0, 5: 11.0}  # u, the cut leg by strength; 3: 22% of the side, the mockup's cut
DEFAULT_STRENGTH = 3
RING = 0.75  # u: 3 px of 128, the width of the thin circle ring
SOFT = 0.25  # u: one texel of antialiasing


def slanted_d(x, y, mirror, cut):
    """Signed distances (u, positive outward) to the cut edges and to the whole outline; the icon spans -16..16,
    y down. The straight edges are the texture's own: they stay crisp, only the cuts are antialiased."""
    if mirror:
        x = -x
    corner = (abs(x + y) - (32.0 - cut)) / math.sqrt(2.0)
    return corner, max(abs(x) - 16.0, abs(y) - 16.0, corner)


def mask(u, v, mirror, cut):
    corner, _ = slanted_d(u * 32 - 16, v * 32 - 16, mirror, cut)
    return step(0.0, corner, SOFT), 1.0


def ring(u, v, mirror, cut):
    corner, outline = slanted_d(u * 32 - 16, v * 32 - 16, mirror, cut)
    return min(step(0.0, corner, SOFT), step(RING, -outline, SOFT)), 1.0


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
    for strength, cut in CUT.items():
        step = "" if strength == DEFAULT_STRENGTH else "_s" + str(strength)
        for suffix, mirror in (("", False), ("_mirror", True)):
            name = suffix + step + ".tga"
            files["Masks/slanted_icon_mask" + name] = render(lambda u, v, m=mirror, c=cut: mask(u, v, m, c))
            files["Borders/slanted_icon_ring" + name] = render(lambda u, v, m=mirror, c=cut: ring(u, v, m, c))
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
        print("stale slanted icon shapes: " + ", ".join(sorted(stale)))
        return 1
    print(("checked " if args.check else "wrote ") + str(len(files)) + " slanted icon shape textures")
    return 0


if __name__ == "__main__":
    sys.exit(main())
