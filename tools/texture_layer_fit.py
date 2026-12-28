"""Bake frame apertures from shipped alpha channels. Run --write on pack changes."""
from pathlib import Path
import argparse
import re
from PIL import Image, ImageChops, ImageFilter, ImageDraw
from math import exp

MASK_DIR = Path(__file__).resolve().parents[1] / "MidnightSimpleUnitFrames/Media/TextureLayers/Fit"

ROOT = Path(__file__).resolve().parents[1]
MODEL = ROOT / "MidnightSimpleUnitFrames_Options/Shell/Menu2/Model/MSUF_Menu2_Model_UnitTextureLayer.lua"
CORE = ROOT / "MidnightSimpleUnitFrames"
RUNTIME = CORE / "UnitFrames/Effects/MSUF_UF_TextureLayer.lua"
BEGIN = "-- BEGIN generated frame apertures"
END = "-- END generated frame apertures"


def quantile(values, q):
    values = sorted(values)
    return values[round((len(values) - 1) * q)]


def bounds(lines, center):
    # Cast rays toward each rail from inside the opening. Use the outer
    # decile of hits so ornamental teeth overlap the bar instead of leaving
    # gaps. Missing hits (open ends, segmented rails) carry no weight.
    low, high = [], []
    for line in lines:
        start, stop = line.rfind(b"\xff", 0, center), line.find(b"\xff", center)
        if 0 <= start < center - 1:
            low.append(start + 1)
        if stop > center:
            high.append(stop)
    return (quantile(low, .1) if low else None, quantile(high, .9) if high else None)


def opening(image):
    """Trace the enclosed playable area. Never truncate an angled end to a percentile."""
    alpha = image.getchannel("A").point(lambda v: 255 if v >= 92 else 0)
    x0, y0, x1, y1 = alpha.getbbox() or (0, 0, 0, 0)
    seed = (x0 + x1) // 2, (y0 + y1) // 2
    if alpha.getpixel(seed):
        return None
    ImageDraw.floodfill(alpha, seed, 127)
    inside = alpha.point(lambda v: 255 if v == 127 else 0)
    left, top, right, bottom = inside.getbbox()
    w, h = image.size
    if left <= x0 or top <= y0 or right >= x1 or bottom >= y1:
        return None  # open rails use the ray intersections
    if right-left < w/8 or bottom-top < h/12:
        return None
    # A thin tab can eat the entire first section of a low resource bar.
    # Reserve the longest run of broad, continuous rows. Fill the unused
    # pockets with an independently tinted underlay, never a stretched HP fill.
    rows = []
    for y in range(top, bottom):
        span = inside.crop((left, y, right, y+1)).getbbox()
        rows.append((span[0]+left, span[2]+left))
    wide = [b-a >= .955*(right-left) for a,b in rows]
    runs = list(re.finditer("1+", "".join("1" if ok else "0" for ok in wide)))
    run = max(runs, key=lambda match: len(match.group()), default=None)
    if run and len(run.group()) >= .65*(bottom-top):
        top, bottom = top+run.start(), top+run.end()
        rows = rows[run.start():run.end()]
    # The left edge of an embedded, left-to-right resource must reach
    # the first sample. Never let a narrow ornament swallow low values.
    band = max(1, len(rows)//6)
    left = max(x for x,_ in rows[-band:])
    right = max(x for _,x in rows)
    # The longest inner edge defines the tip. Continue the taper through
    # flat cut-outs near the end of a diagonal rather than adding a step.
    tip = next(i for i,(_,x) in enumerate(rows) if x == right)
    # Match the sloping entrance at the top and the taper under the tip.
    # A sampled vertical cut halfway down a slope is a hole in the art.
    taper = rows[-1][1] < right-6 and 0 < tip < len(rows)-1
    # Follow the lower shoulder past the flat notch at the start of the
    # last rail. Leave the first resource pixels visible on the rows above.
    rise = max(0, rows[-1][0] - min(x for x,_ in rows[tip:]))
    bevel = min(band//2, round((right-left)*.016), rise*2)
    shape = Image.new("L", (right-left, bottom-top))
    drawer = ImageDraw.Draw(shape)
    for i,(lo,hi) in enumerate(rows):
        if taper and i > tip:
            hi = min(hi, round(right-max(.86, (right-rows[-1][1])/(len(rows)-1-tip))*(i-tip)))
        if rows[0][1] < right-6 and i < tip:
            hi = min(hi, round(rows[0][1]+(right-rows[0][1])*i/tip))
        if taper and i < tip:
            lo = max(lo, left+round(.8*(tip-i)))
        if bevel and i >= len(rows)-bevel:
            lo = max(lo, left+bevel-(len(rows)-1-i))
        drawer.line((max(0,lo-left),i,hi-left-1,i),fill=255)
    covered = Image.new("L", image.size)
    covered.paste(shape,(left,top))
    covered = ImageChops.multiply(inside, covered)
    # The mask remains in the bar's normalised space. The opaque joint
    # belongs to the artwork and fades out together with the other metal.
    joint = ImageChops.subtract(inside.filter(ImageFilter.MaxFilter(3)), covered)
    return (w,h,left,top,right,bottom), covered.crop((left,top,right,bottom)), joint


def aperture(image):
    if "A" not in image.getbands():
        raise ValueError("Frame art requires an alpha channel")
    alpha = image.getchannel("A").point(lambda x: 255 if x >= 128 else 0)
    box = alpha.getbbox()
    if not box:
        raise ValueError("Empty frame")
    x0, y0, x1, y1 = box
    cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
    w, h = image.size
    if alpha.getpixel((cx, cy)):
        raise ValueError("The opening must include the center of the artwork bounds")
    rows = alpha.tobytes()
    # Ignore the extreme ends when estimating the two horizontal rails.
    pad = (x1 - x0) // 8
    top, bottom = bounds((rows[x::w] for x in range(x0 + pad, x1 - pad)), cy)
    top = y0 if top is None else top
    bottom = y1 if bottom is None else bottom
    spans = [rows[y*w:(y+1)*w] for y in range(top, bottom)]
    left, right = bounds(spans, cx)
    # Rails with entirely open sides still span the bar. Discard outlying
    # corner decorations and let the bar meet the visible rail ends.
    if left is not None and left > x0 + (x1-x0)*.30:
        left = None
    if right is not None and right < x1 - (x1-x0)*.30:
        right = None
    if left is None or right is None:
        columns = [x for x in range(x0, x1) if b"\xff" in rows[x::w]]
        if left is None:
            left = quantile(columns, .015)
        if right is None:
            right = quantile(columns, .985) + 1
    if right-left < w/8 or bottom-top < h/12:
        raise ValueError("No usable central frame opening")
    return w, h, left, top, right, bottom


def catalog():
    model = MODEL.read_text(encoding="utf-8-sig")
    groups = re.findall(r'role = "(FRAME|BASE)"[^{}]*?textures = \[\[(.*?)\]\]', model, re.S)
    if {role for role, _ in groups} != {"FRAME", "BASE"}:
        raise ValueError("Missing frame groups")
    for _, values in groups:
        for item in values.split("|"):
            key, _ = item.strip().split("=", 1)
            if not re.fullmatch(r"[A-Z0-9_]+", key):
                raise ValueError(key)
            yield "msuf_texlayer_" + key.lower() + ".png"


def contour(image, rect):
    """Compile the inside of a frame into binary coverage for a native mask.

    A row sees the side rails, a column sees the top and bottom rails. Leave
    breaks in open art open. Extend two source pixels under solid strokes so
    downsampling doesn't expose the background at the seam.
    """
    w, h, left, top, right, bottom = rect
    xmid, ymid = (left + right) // 2, (top + bottom) // 2
    data = image.getchannel("A").point(lambda x: 255 if x >= 92 else 0).tobytes()

    def extent(line, a, mid, b):
        lo = line.rfind(b"\xff", a, mid)
        hi = line.find(b"\xff", mid, b)
        # Detached ornament in the center does not define an outside edge.
        if lo < a or lo > a + .32*(b-a):
            lo = a
        if hi < b - .32*(b-a):
            hi = b
        return lo - 1, hi + 2

    xs = [extent(data[y*w:(y+1)*w], left, xmid, right) for y in range(top, bottom)]
    ys = [extent(data[x::w], top, ymid, bottom) for x in range(left, right)]
    cells = bytearray()
    exposed = 0
    for y, (xlo, xhi) in enumerate(xs, top):
        for x, (ylo, yhi) in enumerate(ys, left):
            inside = xlo <= x < xhi and ylo <= y < yhi
            if not inside and not data[y*w+x]:
                exposed += 1
            cells.append(255 if inside else 0)
    if exposed < 10:
        return None
    # Near diagonal tips, a ray can pass through an open end and produce
    # a detached island on the far side of the border. Keep only the
    # component reached from the centre of the aperture.
    field = Image.frombytes("L", (right-left, bottom-top), bytes(cells))
    seed = (xmid-left, ymid-top)
    if not field.getpixel(seed):
        raise ValueError("Frame centre is not inside the aperture")
    ImageDraw.floodfill(field, seed, 127)
    return field.point(lambda value: 255 if value == 127 else 0)


def accent(image):
    """Derive coverage for the luminous inlay, never for the HP opening."""
    r, g, b, alpha = image.convert("RGBA").split()
    high = ImageChops.lighter(r, ImageChops.lighter(g, b))
    low = ImageChops.darker(r, ImageChops.darker(g, b))
    chroma = ImageChops.subtract(high, low)
    strength = ImageChops.multiply(chroma, high)
    signal = ImageChops.multiply(strength, alpha)
    # Faint metal reflections have low colour separation. On neutral art,
    # use the brightest highlights instead of flashing the whole frame.
    if sum(signal.histogram()[64:]) < 24:
        signal = ImageChops.multiply(high, alpha)
    peak = max(i for i, count in enumerate(signal.histogram()) if count)
    if not peak:
        return None
    rail = signal.point(lambda x: max(0, min(255, int(520 * (x / peak - .34)))))
    # The white core of a blue streak has almost zero chroma. Connect the
    # bright shoulders across it, then reject anything outside the artwork.
    ridge = rail.filter(ImageFilter.MaxFilter(5))
    return ImageChops.multiply(alpha, ridge.filter(ImageFilter.GaussianBlur(1.05)))


def scan(write):
    # A shared native intensity flipbook. Two identical rows per side of
    # the centre prevent vertical interpolation from crossing a hard edge.
    field = Image.new("RGBA", (256, 512))
    for frame in range(128):
        center = (frame / 127) * 1.30 - .15
        row = []
        for x in range(256):
            d = x / 255 - center
            strength = .82 * exp(-((d/.043)**2)) + .18 * exp(-((d/.11)**2))
            row.append((95, 192, 255, round(255 * strength)))
        for y in range(frame*4, frame*4+4):
            for x, pixel in enumerate(row):
                field.putpixel((x, y), pixel)
    path = MASK_DIR.parent / "Rail" / "scan.png"
    if write:
        path.parent.mkdir(parents=True, exist_ok=True)
        field.save(path, compress_level=9)
    else:
        with Image.open(path) as old:
            if old.size != field.size or old.tobytes() != field.tobytes():
                raise ValueError(f"Stale scan {path}")


def masks(name, field, write, directory=MASK_DIR, size=(512, 128)):
    # MaskTexture has no portable UV mirroring. Store only distinct orientations.
    flips = Image.Transpose
    unique, ids = [], []
    # Round fractional source pixels once. Flipping the source before BOX
    # reduction can move one-pixel notches to the other side of a sample.
    base = field.resize(size, Image.Resampling.BOX)
    for i in range(4):
        sample = base
        if i & 1:
            sample = sample.transpose(flips.FLIP_LEFT_RIGHT)
        if i & 2:
            sample = sample.transpose(flips.FLIP_TOP_BOTTOM)
        if sample.tobytes() in unique:
            ids.append(str(unique.index(sample.tobytes())))
            continue
        path = directory / (name[:-4] + "_" + str(len(unique)) + ".png")
        ids.append(str(len(unique)))
        unique.append(sample.tobytes())
        if write:
            directory.mkdir(parents=True, exist_ok=True)
            out = Image.new("RGBA", sample.size, "white")
            out.putalpha(sample)
            out.save(path, compress_level=9)
        else:
            with Image.open(path) as old:
                if old.size != sample.size or old.getchannel("A").tobytes() != sample.tobytes():
                    raise ValueError(f"Stale mask {path}")
    return ', "' + "".join(ids) + '"'


def block(write=False):
    scan(write)
    lines = [BEGIN, "-- tools/texture_layer_fit.py --write   (image width, height, left, top, right, bottom)",
             r'local ART = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\TextureLayers\\"',
             "local FRAME_APERTURES = {"]
    for name in catalog():
        with Image.open(CORE / "Media/TextureLayers" / name) as image:
            closed = opening(image)
            if closed:
                rect, field, joint = closed
                if field.getextrema() == (255, 255):
                    field = None
            else:
                rect = aperture(image)
                field = contour(image, rect)
            values = ", ".join(map(str, rect))
            values += masks(name, field, write) if field is not None else ", nil"
            light = accent(image)
            if light is not None:
                values += masks(name, light, write, MASK_DIR.parent / "Rail", (512, 256))
            if closed and joint.getbbox():
                path = MASK_DIR / (name[:-4] + "_joint.png")
                sample = joint.resize((1024, 256), Image.Resampling.BOX)
                if write:
                    out = Image.new("RGBA", sample.size, "white")
                    out.putalpha(sample)
                    out.save(path, compress_level=9)
                else:
                    with Image.open(path) as old:
                        if old.getchannel("A").tobytes() != sample.tobytes():
                            raise ValueError(f"Stale joint {path}")
                if light is None:
                    values += ", nil"
                values += ", true"
        lines.append('  [ART .. "' + name + '"] = { ' + values + ' },')
    return "\n".join(lines + ["}", END])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    old = RUNTIME.read_bytes()
    start, stop = old.index(BEGIN.encode()), old.index(END.encode()) + len(END)
    generated = block(args.write).encode()
    if b"\r\n" in old:
        generated = generated.replace(b"\n", b"\r\n")
    if old[start:stop] != generated:
        if not args.write:
            raise SystemExit("Stale apertures. Run python tools/texture_layer_fit.py --write")
        RUNTIME.write_bytes(old[:start] + generated + old[stop:])
    print(f"Frame apertures checked: {len(list(catalog()))}")
