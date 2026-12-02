"""Build the health change style textures (MSUF_UF_Elements_LossFx.lua).

msuf_fx_spark.tga: one glowing spark streak pointing up, a dense head and a
fading tail, white so the spark colour tints it, inside the inscribed circle
so any SetRotation keeps it whole.
msuf_fx_wave_body.tga / msuf_fx_wave_rim.tga: the splash edge. Across the
texture (x) the left half lies inside the fill and the right half bulges past
the fill edge; along it (y) three crests repeat, so a part stretched over two
bar thicknesses shows one and a half crests per thickness and can travel one
thickness along the edge. The body is tinted with the fill colour, the rim is
the light surface line on top of it. All white or premultiplied colour with
eight alpha bits, written without an ID field or footer. Run from any directory.
"""
from pathlib import Path
import math
import struct


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'MidnightSimpleUnitFrames/Media/Effects'


def write_tga(path, width, height, pixels):
    # Uncompressed BGRA, top-left origin, eight alpha bits.
    header = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, width, height, 32, 0x28)
    path.write_bytes(header + bytes(pixels))


def clamp(value, low=0.0, high=1.0):
    return low if value < low else high if value > high else value


def smooth(edge0, edge1, value):
    t = clamp((value - edge0) / (edge1 - edge0))
    return t * t * (3 - 2 * t)


def put(out, r, g, b, a):
    out.extend((round(clamp(b) * 255), round(clamp(g) * 255), round(clamp(r) * 255), round(clamp(a) * 255)))


def build_spark(size=64):
    out = bytearray()
    for row in range(size):
        for col in range(size):
            # u across, v along (v = 1 at the top: the head leads upward).
            u = (col + 0.5) / size * 2 - 1
            v = 1 - (row + 0.5) / size * 2
            head = 0.32
            if v > head:
                along = math.exp(-((v - head) / 0.2) ** 2)
            else:
                along = math.exp(-((v - head) / 0.62) ** 2)
            width = 0.07 + 0.05 * clamp((v + 0.6) / 1.2)
            core = along * math.exp(-(u / width) ** 2)
            halo = 0.28 * math.exp(-((u / 0.26) ** 2 + ((v - head) / 0.3) ** 2))
            fade = 1 - smooth(0.82, 0.95, math.hypot(u, v))
            put(out, 1, 1, 1, clamp(core + halo) * fade)
    write_tga(OUT / 'msuf_fx_spark.tga', size, size, out)


def crest(v):
    return 0.5 + 0.5 * math.sin(2 * math.pi * 3 * v)


def build_wave(width=64, height=256):
    body, rim = bytearray(), bytearray()
    for row in range(height):
        v = (row + 0.5) / height
        lift = crest(v)
        bound = 0.5 + 0.44 * lift
        for col in range(width):
            u = (col + 0.5) / width
            inside = (bound - u) * width
            put(body, 1, 1, 1, clamp(inside / 2.5 + 0.5))
            band = smooth(-1.2, 0.4, inside) * (1 - smooth(5.0, 7.5, inside))
            band *= smooth(0.5, 0.56, u) * smooth(0.02, 0.2, lift)
            put(rim, 1, 1, 1, band)
    write_tga(OUT / 'msuf_fx_wave_body.tga', width, height, body)
    write_tga(OUT / 'msuf_fx_wave_rim.tga', width, height, rim)


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    build_spark()
    build_wave()
