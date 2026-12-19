"""Generate directional bar masks and tintable contours for frame bars.

The cut follows the slant strength (bars.slantedBarStrength 1-5, UnitFrames/Effects/MSUF_UF_RoundedSurface.lua):
the texels of the 256 px track a slanted corner loses. Strength 3 is the original cut and keeps the original file
names; the other steps end in _s<step>.

Usage:
  python .github/scripts/generate_slanted_bar_media.py            # write the media
  python .github/scripts/generate_slanted_bar_media.py --check    # exit 1 when the files differ
"""

import argparse
import io
import sys
from pathlib import Path
from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[2] / "MidnightSimpleUnitFrames" / "Media" / "Masks"
WIDTH, HEIGHT, SCALE = 256, 64, 4
SLOPE = {1: 6, 2: 8, 3: 10, 4: 14, 5: 18}  # strength -> cut in texels
DEFAULT_STRENGTH = 3


VARIANTS = {
    "": (False, False, False, True),  # Original right-down shape and filename.
    "right_up": (False, True, False, False),
    "left_down": (False, False, True, False),
    "left_up": (True, False, False, False),
    "both_down": (False, False, True, True),
    "both_up": (True, True, False, False),
}


def polygon(inset, corners, slope):
    width, height = WIDTH * SCALE, HEIGHT * SCALE
    cut = slope * SCALE
    top_left, top_right, bottom_left, bottom_right = corners
    return [
        (inset + (cut if top_left else 0), inset),
        (width - 1 - inset - (cut if top_right else 0), inset),
        (width - 1 - inset - (cut if bottom_right else 0), height - 1 - inset),
        (inset + (cut if bottom_left else 0), height - 1 - inset),
    ]


def render(outline, corners, slope):
    size = WIDTH * SCALE, HEIGHT * SCALE
    image = Image.new("RGBA", size, (255, 255, 255, 0))
    draw = ImageDraw.Draw(image)
    draw.polygon(polygon(0, corners, slope), fill=(255, 255, 255, 255))
    if outline:
        draw.polygon(polygon(3 * SCALE, corners, slope), fill=(255, 255, 255, 0))
    data = io.BytesIO()
    image.resize((WIDTH, HEIGHT), Image.Resampling.LANCZOS).save(data, format="PNG")
    return data.getvalue()


def bar_files():
    for strength, slope in SLOPE.items():
        step = "" if strength == DEFAULT_STRENGTH else "_s" + str(strength)
        for suffix, corners in VARIANTS.items():
            name = ("_" + suffix if suffix else "") + step + ".png"
            yield "slanted_bar_mask" + name, False, corners, slope
            yield "slanted_bar_edge" + name, True, corners, slope


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    stale, count = [], 0
    for name, outline, corners, slope in bar_files():
        data, target = render(outline, corners, slope), ROOT / name
        count += 1
        if args.check:
            if not target.is_file() or target.read_bytes() != data:
                stale.append(name)
            continue
        target.write_bytes(data)
    if stale:
        print("stale slanted bar media: " + ", ".join(sorted(stale)))
        return 1
    print(("checked " if args.check else "wrote ") + str(count) + " slanted bar textures")
    return 0


if __name__ == "__main__":
    sys.exit(main())
