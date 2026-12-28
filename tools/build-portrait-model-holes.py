"""Build the inverted shape masks for 3D portraits and Pandemic icon borders.

The solid ring of a shaped portrait is a filled shape drawn under the image.
Opaque 2D art hides its middle; a 3D model has a transparent background, so
the ring texture carries a second mask: the shipped portrait mask, inverted.
Each output keeps a white margin of PAD texels (RING_HOLE_PAD = 0.5 of the
shape) on every side, so CLAMP wrapping repeats white past the edges and a
ring wider than the margin keeps its outer band. Inputs are MSUF's own masks.
Run from any directory. Pass --check to verify the generated files without writing.
"""
import argparse
from pathlib import Path
import struct


ROOT = Path(__file__).resolve().parents[1]
MASKS = ROOT / 'MidnightSimpleUnitFrames/Media/Masks'
SHAPES = ('circle', 'rounded', 'diamond')
PAD_FRACTION = 0.5


def read_tga(path):
    data = path.read_bytes()
    id_length, color_map, image_type = data[0], data[1], data[2]
    width, height, depth, descriptor = struct.unpack('<HHBB', data[12:18])
    if color_map != 0 or image_type != 2 or depth != 32:
        raise SystemExit(f'{path.name}: expected an uncompressed 32-bit TGA')
    pixels = data[18 + id_length:18 + id_length + width * height * 4]
    top_origin = descriptor & 0x20 != 0
    rows = [pixels[r * width * 4:(r + 1) * width * 4] for r in range(height)]
    if not top_origin:
        rows.reverse()
    return width, height, rows


def tga_bytes(size, pixels):
    # Uncompressed BGRA, top-left origin, eight alpha bits.
    header = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, size, size, 32, 0x28)
    return header + pixels


def build_hole(source):
    width, height, rows = source
    if width != height:
        raise SystemExit('expected a square mask')
    pad = round(width * PAD_FRACTION)
    size = width + 2 * pad
    out = bytearray()
    for row in range(size):
        for col in range(size):
            x, y = col - pad, row - pad
            alpha = 255
            if 0 <= x < width and 0 <= y < height:
                alpha = 255 - rows[y][x * 4 + 3]
            out.extend((255, 255, 255, alpha))
    return tga_bytes(size, out)


def hexagon():
    # Keep the original edge's antialiased contour. Each scan line of the hexagon is convex.
    width, height, rows = read_tga(MASKS.parent / 'ClassPower/pip_hex_edge.tga')
    for index, row in enumerate(rows):
        alpha = row[3::4]
        left, right = alpha.find(b'\xff'), alpha.rfind(b'\xff')
        if left < right:
            rows[index] = row[:left * 4] + b'\xff' * ((right - left) * 4) + row[right * 4:]
    return width, height, rows


def generated_files():
    for name in SHAPES:
        yield f'portrait_model_hole_{name}.tga', build_hole(read_tga(MASKS / f'{name}_mask.tga'))
    for strength in range(1, 6):
        step = '' if strength == 3 else f'_s{strength}'
        if step:
            yield f'pandemic_hole_rounded{step}.tga', build_hole(read_tga(MASKS / f'rounded_mask{step}.tga'))
        for lean in ('', '_mirror'):
            base = f'slanted_icon_mask{lean}{step}.tga'
            yield f'pandemic_hole_slanted{lean}{step}.tga', build_hole(read_tga(MASKS / base))
    yield 'pandemic_hole_star.tga', build_hole(read_tga(MASKS.parent / 'Icons/Shapes/raid_star.tga'))
    filled = hexagon()
    yield 'pandemic_hexagon.tga', tga_bytes(filled[0], b''.join(filled[2]))
    yield 'pandemic_hole_hexagon.tga', build_hole(filled)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    stale = []
    for name, data in generated_files():
        path = MASKS / name
        if not path.exists() or path.read_bytes() != data:
            if args.check:
                stale.append(name)
            else:
                path.write_bytes(data)
    if stale:
        raise SystemExit('stale mask media: ' + ', '.join(stale))
