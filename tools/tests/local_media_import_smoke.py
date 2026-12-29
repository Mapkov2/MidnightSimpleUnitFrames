"""Default inventory needs only the standard library. --convert also runs the real codecs and antivirus interface."""
from io import BytesIO
from pathlib import Path
import struct
import sys
import tempfile
import zlib
from unittest.mock import patch
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
sys.dont_write_bytecode = True
import local_media as m


def refused(action):
    try:
        action()
    except ValueError:
        return
    raise AssertionError("invalid input accepted")


def check_names(tmp):
    dest = tmp / "Invalid.zip"
    for bad in (["Two (1).png"], ["Other.exe"], ["Dawn.png", "dawn.border.jpg"]):
        try:
            m.build([tmp / "Valid.png", *(tmp / name for name in bad)], dest)
        except ValueError as error:
            assert all(name in str(error) for name in bad), error
        else:
            raise AssertionError("invalid name accepted")
        assert not dest.exists()


def check_rules(tmp):
    for name in ("X.exe", "Y.lua.png", "photo|T.png", "a" * 33 + ".tga", "bad\nname.jpg", ".png", "A.ttf.jpg", " a.png"):
        refused(lambda: m.describe(Path(name)))
    assert m.describe(Path("Bright Blue.border.png")) == ("border", "Bright Blue", "png")
    for result in (-1, 2, 0x4000, 0x4FFF, 0x8000, 0x8001):
        refused(lambda: m.check_amsi(0, result))
    refused(lambda: m.check_amsi(1, 0))
    m.check_amsi(0, 1)
    m.check_amsi(0, 0)
    path, dest = tmp / "Art.png", tmp / "Media.zip"
    path.write_bytes(b"bad")
    with patch.object(m, "scan", side_effect=ValueError("scanner rejected file")) as scanner, \
            patch.object(m, "image_bytes") as decode:
        refused(lambda: m.build([path], dest))
        scanner.assert_called_once()
        decode.assert_not_called()
        assert not dest.exists()
    with patch.object(m, "scan") as scanner:
        for inputs in ([], [path] * 33, [path, tmp / "Art.PNG"], [path, tmp / "art.ttf"]):
            refused(lambda: m.build(inputs, dest))
        scanner.assert_not_called()
        with path.open("wb") as stream:
            stream.truncate(8 * 1024 * 1024 + 1)
        refused(lambda: m.build([path], dest))
        scanner.assert_not_called()
        path.write_bytes(b"small")
        with patch.object(m, "image_bytes", return_value=b"x" * 65), patch.object(m, "MAX_TOTAL", 64):
            refused(lambda: m.build([path], dest))
        assert not dest.exists()
    with patch.object(m, "image_bytes", return_value=b"converted"), \
            patch.object(m, "scan", side_effect=[None, ValueError("output rejected")]) as scanner:
        refused(lambda: m.build([path], dest))
        assert not dest.exists() and scanner.call_count == 2
    with patch.object(m, "scan"), patch.object(m, "image_bytes", return_value=b"tiny"):
        with patch.object(m, "MAX_TOTAL", 6):
            second = tmp / "Second.png"
            second.write_bytes(b"small")
            try:
                m.build([path, second], dest)
            except ValueError as error:
                assert "budget" in str(error), error
            else:
                raise AssertionError("exceeded aggregate budget")
        with patch("os.fsync", side_effect=OSError("interrupted")):
            try:
                m.build([path], dest)
            except OSError:
                pass
            assert not dest.exists(), "incomplete ZIP published"
        m.build([path], dest)
        with ZipFile(dest) as z:
            fields = z.read("MSUF_LocalMedia/MSUF_LocalMedia.toc").decode("ascii").splitlines()
            assert fields[-3:] == ["## X-MSUF-Media: 1", "## X-MSUF-Count: 1", "## X-MSUF-1: texture:0:Art"]
    for toc in (ROOT / "MidnightSimpleUnitFrames").glob("*.toc"):
        data = toc.read_text(encoding="utf-8-sig")
        assert "MSUF_LocalMedia" in next(line for line in data.splitlines() if line.startswith("## OptionalDeps:"))
        assert set(data.splitlines()[0].split(": ")[1].split(", ")) <= set(m.INTERFACES.split(", "))


def color_key_png(color_type, depth=16):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    if depth == 16:
        channels = 3 if color_type == 2 else 1
        key = b"\x80\x00" * channels
        row = b"\0" + b"".join(struct.pack(">H", v) * channels for v in (0, 32767, 32768, 65535))
        width = 4
    else:
        width = 8
        white = (1 << depth) - 1
        key = struct.pack(">H", white)
        row = b"\0" + sum(white << (x * depth) for x in range(0, width, 2)).to_bytes(depth, "big")
    header = struct.pack(">IIBBBBB", width, 1, depth, color_type, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"tRNS", key)
            + chunk(b"IDAT", zlib.compress(row)) + chunk(b"IEND", b""))


def rejected_pack(tmp, name, data):
    source, dest = tmp / name, tmp / "Rejected.zip"
    source.write_bytes(data)
    refused(lambda: m.build([source], dest))
    assert not dest.exists(), name


def check_jpeg(tmp):
    from PIL import Image
    for mode in ("RGB", "L", "CMYK"):
        for progressive in (False, True):
            buf = BytesIO()
            exif = Image.Exif()
            exif[274] = 6
            Image.new(mode, (64, 32), "red").save(buf, "JPEG", progressive=progressive, exif=exif)
            data = buf.getvalue()
            with Image.open(BytesIO(m.image_bytes(data, "jpeg", False))) as decoded:
                assert decoded.size == (32, 64)
                assert decoded.getpixel((0, 0)) == Image.open(buf).convert("RGBA").getpixel((0, 0))
            scan = data.index(b"\xff\xda") + 2
            start = scan + int.from_bytes(data[scan:scan + 2], "big")
            assert data.index(b"\xff", start) > start + 2, "need a partial first scan"
            for keep in (0, 2):
                rejected_pack(tmp, "Damaged.jpg", data[:start + keep] + b"\xff\xd9")


def check_tga_alpha(tmp):
    from PIL import Image
    for kind, red in ((3, 255), (4, 128)):
        header = struct.pack("<BBB9xHHBB", 0, 0, 2, 2, 1, 32, 8)
        pixels = bytes((0, 0, red, 128, 0, 0, 0, 0))
        extension = struct.pack("<H492xB", 495, kind)
        footer = struct.pack("<II", len(header + pixels), 0) + b"TRUEVISION-XFILE.\0"
        data = header + pixels + extension + footer
        with Image.open(BytesIO(m.image_bytes(data, "tga", False))) as decoded:
            assert decoded.getpixel((0, 0)) == (255, 0, 0, 128)
            assert decoded.getpixel((1, 0)) == (0, 0, 0, 0)
    refused(lambda: m.image_bytes(header + pixels + extension[:-1] + footer, "tga", False))
    for rle in (False, True):
        header = struct.pack("<BBB9xHHBB", 0, 0, 10 if rle else 2, 2, 1, 32, 8)
        payload = (b"\x01" if rle else b"") + pixels
        for area in (b"", extension):
            def tga(body):
                offset = len(header + body) if area else 0
                return header + body + area + struct.pack("<II", offset, 0) + b"TRUEVISION-XFILE.\0"
            assert m.image_bytes(tga(payload), "tga", False)
            rejected_pack(tmp, "Short.tga", tga(payload[:-4]))

    # A real alpha channel can come from the grayscale plane or the color map.
    for header, body, expected in (
        (struct.pack("<BBB9xHHBB", 0, 0, 3, 1, 1, 16, 8), b"\x80\x80", (255, 255, 255, 128)),
        (struct.pack("<BBBHHB4xHHBB", 0, 1, 1, 0, 1, 32, 1, 1, 8, 8), b"\0\0\x80\x80\0", (255, 0, 0, 128)),
        (struct.pack("<BBB9xHHBB", 0, 0, 2, 1, 1, 24, 0), b"\0\0\x80", None),
    ):
        data = header + body + extension + struct.pack("<II", 18 + len(body), 0) + b"TRUEVISION-XFILE.\0"
        if expected is None:
            refused(lambda: m.image_bytes(data, "tga", False))
        else:
            with Image.open(BytesIO(m.image_bytes(data, "tga", False))) as decoded:
                assert decoded.getpixel((0, 0)) == expected


def check_profiles(tmp):
    from PIL import Image, ImageCms
    srgb = ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB")).tobytes()
    linear = bytearray(srgb)
    # Replace the three tone curves by gamma 1 while retaining the sRGB primaries.
    for i in range(struct.unpack_from(">I", linear, 128)[0]):
        pos = 132 + 12 * i
        tag, offset, size = struct.unpack_from(">4sII", linear, pos)
        if tag in (b"rTRC", b"gTRC", b"bTRC"):
            linear[offset:offset + size] = struct.pack(">4s4xIH", b"curv", 1, 256).ljust(size, b"\0")
            struct.pack_into(">I", linear, pos + 8, 14)
    image = Image.new("RGBA", (4, 4), (128, 64, 32, 111))
    for profile, expected in ((srgb, (128, 64, 32)), (bytes(linear), (188, 137, 99))):
        buf = BytesIO()
        image.save(buf, "PNG", icc_profile=profile)
        with Image.open(BytesIO(m.image_bytes(buf.getvalue(), "png", False))) as decoded:
            assert decoded.getpixel((0, 0)) == expected + (111,)
    buf = BytesIO()
    image.save(buf, "PNG", icc_profile=b"invalid")
    refused(lambda: m.image_bytes(buf.getvalue(), "png", False))
    buf = BytesIO()
    image.save(buf, "PNG")
    png = buf.getvalue()
    compressed = zlib.compress(srgb)
    for payload in (b"invalid", compressed[:-3], compressed + b"extra"):
        chunk = b"iCCPname\0\0" + payload
        broken = struct.pack(">I", len(chunk) - 4) + chunk + struct.pack(">I", zlib.crc32(chunk))
        rejected_pack(tmp, "BadProfile.png", png[:33] + broken + png[33:])

    # Build a gray profile from the same white point and linear tone curve.
    gray = linear[:128]
    gray[16:20] = b"GRAY"
    tags = []
    for i in range(struct.unpack_from(">I", linear, 128)[0]):
        tag, offset, size = struct.unpack_from(">4sII", linear, 132 + 12 * i)
        if tag in (b"desc", b"cprt", b"wtpt", b"rTRC"):
            tags.append((b"kTRC" if tag == b"rTRC" else tag, linear[offset:offset + size]))
    gray.extend(struct.pack(">I", len(tags)) + bytes(12 * len(tags)))
    for i, (tag, value) in enumerate(tags):
        struct.pack_into(">4sII", gray, 132 + 12 * i, tag, len(gray), len(value))
        gray.extend(value)
        gray.extend(bytes(-len(gray) % 4))
    struct.pack_into(">I", gray, 0, len(gray))
    for mode, value, color, alpha in (("1", 255, 255, 255), ("L", 128, 188, 255), ("LA", (128, 115), 188, 115)):
        buf = BytesIO()
        Image.new(mode, (1, 1), value).save(buf, "PNG", icc_profile=bytes(gray))
        with Image.open(BytesIO(m.image_bytes(buf.getvalue(), "png", False))) as decoded:
            assert decoded.getpixel((0, 0)) == (color, color, color, alpha)


def check_block_width(tmp):
    from PIL import Image
    # Four left-hand pairs of red texels. The right-hand pairs are green padding at width 2.
    block = bytes.fromhex("00f8e00750505050")
    for encoding, depth, alpha in ((0, 0, b""), (0, 1, b""), (1, 4, b"\xff" * 8), (7, 8, b"\xff" + bytes(7))):
        for width in (1, 2, 4):
            header = bytearray(1172)
            struct.pack_into("<4sI4BIII", header, 0, b"BLP2", 1, 2, depth, encoding, 0, width, 4, len(header))
            struct.pack_into("<I", header, 84, len(alpha + block))
            data = bytes(header) + alpha + block
            with Image.open(BytesIO(m.image_bytes(data, "blp", False))) as decoded:
                for y in range(4):
                    assert decoded.getpixel((min(1, width - 1), y))[0] >= 248
                    if width == 4:
                        assert decoded.getpixel((3, y))[1] >= 252
            refused(lambda: m.image_bytes(data[:-1], "blp", False))
            rejected_pack(tmp, "Depth.blp", data[:9] + b"\xff" + data[10:])
            if encoding == 0:
                transparent = bytes(header) + bytes(4) + b"\xff" * 4
                with Image.open(BytesIO(m.image_bytes(transparent, "blp", False))) as decoded:
                    assert decoded.getpixel((0, 0))[3] == (0 if depth else 255)


def check_font_path(tmp):
    font = (ROOT / "MidnightSimpleUnitFrames/Media/Fonts/Expressway Regular.ttf").read_bytes()
    normal = m.font_bytes(font, "ttf")
    work = tmp / "Иван 中文"
    work.mkdir()
    with patch.object(tempfile, "tempdir", str(work)):
        assert m.font_bytes(font, "ttf") == normal
        refused(lambda: m.font_bytes(font[:150], "ttf"))


def check_conversion(tmp):
    from PIL import Image
    art, edge, font = tmp / "Dawn.png", tmp / "Brass.border.png", tmp / "Oak.ttf"
    image = Image.new("RGBA", (323, 71), (32, 90, 225, 160))
    image.save(art)
    Image.new("RGB", (256, 32), "white").save(edge)
    font.write_bytes((ROOT / "MidnightSimpleUnitFrames/Media/Fonts/Expressway Regular.ttf").read_bytes())
    dest = tmp / "MSUF_LocalMedia.zip"
    m.build([art, edge, font], dest)
    with ZipFile(dest) as z:
        prefix = "MSUF_LocalMedia/"
        assert set(z.namelist()) == {prefix + item for item in
            ("MSUF_LocalMedia.toc", "texture-Dawn.tga", "border-Brass.tga", "ttf-Oak.ttf")}
        toc = z.read(prefix + "MSUF_LocalMedia.toc").decode("ascii")
        assert all(line.startswith("## ") for line in toc.splitlines())
        assert "texture:0:Dawn" in toc and "border:0:Brass" in toc and ":Oak" in toc
        raw = z.read(prefix + "texture-Dawn.tga")
        with Image.open(BytesIO(raw)) as out:
            assert out.size == (512, 128) and out.mode == "RGBA"
            assert out.getpixel((0, 0))[3] == 160
        assert raw[2] == 2 and raw[16] == 32
        assert z.read(prefix + "ttf-Oak.ttf").startswith(b"\x00\x01\x00\x00")
    original = dest.read_bytes()
    refused(lambda: m.build([art], dest))
    assert dest.read_bytes() == original
    dest = tmp / "bad.zip"
    for color_type in (0, 2):
        refused(lambda: m.image_bytes(color_key_png(color_type), "png", False))
    for depth in (1, 2, 4, 8):
        converted = m.image_bytes(color_key_png(0, depth), "png", False)
        with Image.open(BytesIO(converted)) as decoded:
            assert decoded.getchannel("A").tobytes() == bytes((255, 0)) * 4, depth
    eight = BytesIO()
    Image.frombytes("L", (4, 1), bytes((0, 127, 128, 255))).save(eight, format="PNG", transparency=128)
    with Image.open(BytesIO(m.image_bytes(eight.getvalue(), "png", False))) as decoded:
        assert decoded.getchannel("A").tobytes() == bytes((255, 255, 0, 255))
    gray = Image.new("I;16", (4, 1))
    for x, val in enumerate([0, 64, 128, 255]):
        gray.putpixel((x, 0), val * 257)
    gray.save(tmp / "Gray.png")
    with Image.open(BytesIO(m.image_bytes((tmp / "Gray.png").read_bytes(), "png", False))) as decoded:
        assert [decoded.getpixel((x, 0))[0] for x in range(4)] == [0, 64, 128, 255]
    strip = Image.new("RGB", (128, 16), "blue")
    for x in range(0, 128, 32):
        strip.paste("red", (x, 0, x + 16, 16))
    strip.save(edge)
    with Image.open(BytesIO(m.image_bytes(edge.read_bytes(), "png", True))) as decoded:
        assert decoded.getpixel((31, 16))[:3] == (255, 0, 0)
        assert decoded.getpixel((32, 16))[:3] == (0, 0, 255)
    blp = Image.new("P", (8, 8), 1)
    blp.putpalette(b"\0\0\0\xff\0\0")
    blp.save(tmp / "Icon.blp")
    raw = (tmp / "Icon.blp").read_bytes()
    with Image.open(BytesIO(m.image_bytes(raw, "blp", False))) as decoded:
        assert decoded.getpixel((0, 0)) == (255, 0, 0, 255)
    for position, invalid in ((20, 148), (84, 65), (84, 63)):
        broken = bytearray(raw)
        struct.pack_into("<I", broken, position, invalid)
        rejected_pack(tmp, "Palette.blp", bytes(broken))
    refused(lambda: m.image_bytes(b"BLP1" + raw[4:], "blp", False))
    for depth in (1, 4, 8):
        alpha = bytes([0x55]) * (8 * depth)
        paletted = bytearray(raw + alpha)
        paletted[9] = depth
        struct.pack_into("<I", paletted, 84, 64 + len(alpha))
        refused(lambda: m.image_bytes(bytes(paletted), "blp", False))
    refused(lambda: m.image_bytes(raw[:8] + bytes([3]) + raw[9:], "blp", False))
    refused(lambda: m.image_bytes(raw[:-1], "blp", False))
    refused(lambda: m.image_bytes(art.read_bytes()[:-4], "png", False))
    refused(lambda: m.image_bytes(art.read_bytes()[:-1] + b"\x00", "png", False))
    png = art.read_bytes()
    for broken in (png + png, png + png[-12:], png[:-1] + b"\x00" + png[-12:]):
        refused(lambda: m.image_bytes(broken, "png", False))
    for filename, data in (
        ("Broken.png", art.read_bytes()[:45]), ("Broken.ttf", font.read_bytes()[:150]),
        ("Fake.jpg", art.read_bytes()), ("Fake.tga", b"MZ" + bytes(60)),
        ("Fake.ttf", b"OTTO" + bytes(24)), ("Bad.border.png", art.read_bytes()),
        ("Bad.otf", b"OTTO" + bytes(24)), ("Bad.tga", struct.pack("<BBB9xHHBB", 0, 0, 2, 5000, 4000, 32, 8)),
    ):
        bad = tmp / filename
        bad.write_bytes(data)
        refused(lambda: m.build([art, bad], dest))
        assert not dest.exists()
    huge = tmp / "Huge.png"
    Image.new("L", (4097, 1)).save(huge)
    refused(lambda: m.build([huge], dest))
    image.save(tmp / "Many.png", save_all=True, append_images=[Image.new("RGBA", image.size, "black")])
    refused(lambda: m.build([tmp / "Many.png"], dest))
    for ext in ("jpg", "tga"):
        source = tmp / ("Sun." + ext)
        image.convert("RGB").save(source)
        m.build([source], tmp / (ext + ".zip"))


with tempfile.TemporaryDirectory() as work:
    check_names(Path(work))
    check_rules(Path(work))
    if "--convert" in sys.argv:
        check_font_path(Path(work))
        check_jpeg(Path(work))
        check_tga_alpha(Path(work))
        check_profiles(Path(work))
        check_block_width(Path(work))
        check_conversion(Path(work))
print("Local media import OK", "with conversion" if "--convert" in sys.argv else "rules")
