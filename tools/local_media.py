"""Build a data-only MSUF_LocalMedia.zip locally. Run without arguments for file pickers."""
import argparse
import ctypes
import os
from io import BytesIO
from pathlib import Path
import re
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
import zlib
from zipfile import ZipFile

PACK = "MSUF_LocalMedia"
INTERFACES = "120007, 120100, 120105, 120107, 120200, 16001, 16002, 11509, 20506, 50504"
MIB = 1024 * 1024
MAX_TOTAL = 32 * MIB
IMAGES = {"png": "PNG", "jpg": "JPEG", "jpeg": "JPEG", "tga": "TGA", "blp": "BLP"}


def describe(path):
    ext = path.suffix[1:].lower()
    name = path.stem
    if ext in IMAGES:
        kind = "texture"
        if name.lower().endswith(".border"):
            kind, name = "border", name[:-7]
    elif ext in ("ttf", "otf"):
        kind = ext
    else:
        raise ValueError("Choose PNG, JPEG, TGA, BLP2, TTF or OTF files.")
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9 _-]{0,31}", name) or name.endswith(" "):
        raise ValueError("Use 1–32 ASCII letters, numbers, spaces, _ or - in the name. Start with a letter or number.")
    return kind, name, ext


def check_amsi(status, result):
    if status != 0 or result not in (0, 1):
        raise ValueError("Windows could not clear the file for import. Check your antivirus.")


def scan(data, filename):
    # Scan exactly the bounded bytes the converter will receive, never a path that can change afterwards.
    if sys.platform == "win32":
        amsi = ctypes.WinDLL("amsi.dll", winmode=0x800)  # System32 only
        context = ctypes.c_void_p()
        status = amsi.AmsiInitialize("MSUF Local Media", ctypes.byref(context))
        if status != 0 or not context:
            raise ValueError("Windows antimalware interface unavailable.")
        try:
            result = ctypes.c_int(-1)
            status = amsi.AmsiScanBuffer(context, data, len(data), filename, None, ctypes.byref(result))
            check_amsi(status, result.value)
        finally:
            amsi.AmsiUninitialize(context)
    else:
        scanner = shutil.which("clamscan")
        if not scanner:
            raise ValueError("Install ClamAV and update its signatures before importing media.")
        report = subprocess.run([scanner, "--no-summary", "-"], input=data, capture_output=True, timeout=60)
        if report.returncode != 0 or report.stdout.strip() != b"stdin: OK":
            raise ValueError("ClamAV rejected the file or could not complete its scan.")


def read_file(path, limit, remaining=MAX_TOTAL):
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or not 0 < info.st_size <= limit:
        raise ValueError(f"Expected a regular file of 1 byte to {limit // MIB} MiB.")
    if info.st_size > remaining:
        raise ValueError("Pack exceeds the 32 MiB import budget.")
    with path.open("rb") as stream:
        data = stream.read(limit + 1)
    if len(data) != info.st_size:
        raise ValueError("File changed during import.")
    return data


def check_png_end(data):
    # Pillow verifies chunk CRCs up to, but excluding, the first IEND.
    offset = 8
    profile_seen = pixels_seen = False
    while offset + 12 <= len(data):
        kind = data[offset + 4:offset + 8]
        end = offset + 8 + int.from_bytes(data[offset:offset + 4], "big")
        if kind == b"iCCP":
            from PIL.PngImagePlugin import MAX_TEXT_CHUNK

            # Pillow can return the entire profile even when the zlib trailer is missing.
            sep = data.find(b"\0", offset + 8, min(offset + 88, end))
            if (profile_seen or pixels_seen or end + 4 > len(data) or sep <= offset + 8
                    or sep + 2 >= end or data[sep + 1] != 0):
                raise ValueError("Invalid PNG color profile chunk.")
            profile_seen = True
            stream = zlib.decompressobj()
            try:
                size = len(stream.decompress(memoryview(data)[sep + 2:end], MAX_TEXT_CHUNK + 1))
            except zlib.error as error:
                raise ValueError("Damaged PNG color profile.") from error
            if not 0 < size <= MAX_TEXT_CHUNK or not stream.eof or stream.unused_data:
                raise ValueError("Incomplete or oversized PNG color profile.")
        elif kind in (b"PLTE", b"IDAT"):
            pixels_seen = True
        elif kind == b"IEND":
            if offset + 12 == len(data) and data[offset:] == b"\0\0\0\0IEND\xaeB\x60\x82":
                return
            break
        offset = end + 4
    raise ValueError("Missing or damaged PNG end marker or unexpected trailing data.")


def decode_jpeg(data, source):
    from PIL import Image
    import simplejpeg

    # Pillow tolerates incomplete scans. Require a strict decode, after checking the size
    # in both readers. Keep the original EXIF orientation and profile for normalization.
    height, width, _, _ = simplejpeg.decode_jpeg_header(data, strict=True)
    if source.size != (width, height):
        raise ValueError("Inconsistent JPEG dimensions.")
    mode = source.mode
    try:
        pixels = simplejpeg.decode_jpeg(data, colorspace="GRAY" if mode == "L" else mode, strict=True)
    except ValueError as error:
        raise ValueError("Damaged or unsupported JPEG.") from error
    image = Image.frombytes(mode, source.size, pixels, "raw", "CMYK;I" if mode == "CMYK" else mode)
    image.info.update(source.info)
    return image


def decode_blp(data, size):
    from PIL import Image

    # BLP2 has 16 mip offsets, 16 lengths and a fixed 256-entry BGRA palette.
    encoding, depth, alpha, mips = data[8:12]
    if data[4:8] != b"\x01\0\0\0" or encoding not in (1, 2) or mips not in (0, 1):
        raise ValueError("Unsupported BLP2 compression.")
    if encoding == 1:
        if depth:
            raise ValueError("For paletted BLP2 with alpha, export an RGBA PNG first.")
    else:
        codec = {0: 1, 1: 2, 7: 3}.get(alpha)
        if not codec or depth not in {1: (0, 1), 2: (4, 8), 3: (8,)}[codec]:
            raise ValueError("Unsupported BLP2 block encoding or alpha depth.")

    offsets = struct.unpack_from("<16I", data, 20)
    lengths = struct.unpack_from("<16I", data, 84)
    width, height = size
    end = 1172
    for level, (offset, length) in enumerate(zip(offsets, lengths)):
        if not offset and not length and level:
            continue
        w, h = max(1, width >> level), max(1, height >> level)
        needed = w * h if encoding == 1 else ((w + 3) // 4) * ((h + 3) // 4) * (8 if codec == 1 else 16)
        if offset < end or length != needed or offset + length > len(data):
            raise ValueError("Invalid or incomplete BLP2 mip level.")
        end = offset + length
    pixels = memoryview(data)[offsets[0]:offsets[0] + lengths[0]]
    if encoding == 1:
        image = Image.frombytes("P", size, pixels)
        image.putpalette(data[148:1172], rawmode="BGRX")
        return image
    # BCN drops the padding at the right edge of each 4x4 block row.
    image = Image.frombytes("RGBA", size, pixels, "bcn", (codec,))
    if codec == 1 and not depth:
        image.putalpha(255)
    return image


def tga_payload(data):
    # A short raw or RLE image must never borrow pixels from the following metadata.
    if not data.endswith(b"TRUEVISION-XFILE.\0"):
        return data, False
    footer = len(data) - 26
    if footer < 18:
        raise ValueError("Incomplete TGA header.")
    extension, directory = struct.unpack_from("<II", data, footer)
    end, premultiplied = footer, False
    if extension:
        if extension < 18 or extension + 495 > footer or struct.unpack_from("<H", data, extension)[0] != 495:
            raise ValueError("Invalid TGA extension area.")
        end = extension
        premultiplied = data[extension + 494] == 4
        # Color correction, thumbnail and scan-line table may precede the extension.
        for offset in struct.unpack_from("<III", data, extension + 482):
            if offset:
                if not 18 <= offset < footer:
                    raise ValueError("Invalid TGA extension offset.")
                end = min(end, offset)
    if directory:
        if directory < 18 or directory + 2 > footer:
            raise ValueError("Invalid TGA developer directory.")
        count = struct.unpack_from("<H", data, directory)[0]
        if directory + 2 + count * 10 > footer:
            raise ValueError("Incomplete TGA developer directory.")
        end = min(end, directory)
        for i in range(count):
            offset, length = struct.unpack_from("<II", data, directory + 4 + i * 10)
            if length:
                if offset < 18 or offset + length > footer:
                    raise ValueError("Invalid TGA developer data.")
                end = min(end, offset)
    return memoryview(data)[:end], premultiplied


def srgb_pixels(image):
    if "icc_profile" not in image.info:
        return image if image.mode == "RGBA" else image.convert("RGBA")
    from PIL import ImageCms

    # An unreadable iCCP chunk or incomplete JPEG ICC sequence can yield None.
    profile = image.info["icc_profile"]
    if not profile:
        raise ValueError("Unreadable embedded color profile.")
    try:
        source = ImageCms.ImageCmsProfile(BytesIO(profile))
        target = ImageCms.createProfile("sRGB")
        if image.mode in ("1", "L", "LA", "CMYK"):
            colors = image
            if image.mode == "1":
                colors = image.convert("L")
            elif image.mode == "LA":
                colors = image.getchannel("L")
            result = ImageCms.profileToProfile(colors, source, target, outputMode="RGB")
            if image.mode == "LA":
                result.putalpha(image.getchannel("A"))
            elif "transparency" in image.info:
                result.putalpha(image.convert("RGBA").getchannel("A"))
            else:
                result.putalpha(255)
            return result
        rgba = image if image.mode == "RGBA" else image.convert("RGBA")
        return ImageCms.profileToProfile(rgba, source, target, outputMode="RGBA")
    except (OSError, ImageCms.PyCMSError) as error:
        raise ValueError("Invalid or incompatible color profile. Export an sRGB image first.") from error


def image_bytes(data, ext, border):
    from PIL import Image, ImageOps
    from PIL.BlpImagePlugin import BLPFormatError

    if ext == "png":
        check_png_end(data)
    if ext == "blp" and (len(data) < 1172 or not data.startswith(b"BLP2")):
        raise ValueError("Expected a complete BLP2 header and palette.")
    if ext == "tga":
        data, premultiplied = tga_payload(data)
    if ext in ("jpg", "jpeg") and not data.endswith(b"\xff\xd9"):
        raise ValueError("Incomplete JPEG.")
    formats = [IMAGES[ext]]
    try:
        with Image.open(BytesIO(data), formats=formats) as source:
            # Pillow reduces 16-bit RGB before applying tRNS, so distinct values can collide.
            if ext == "png" and data[24] == 16 and "transparency" in source.info:
                raise ValueError("For a 16-bit PNG with a transparent color key, export an 8-bit RGBA PNG first.")
            width, height = source.size
            if max(width, height) > 4096 or width * height > 12 * 1024 * 1024:
                raise ValueError("Image exceeds 4096 per side or 12 megapixels.")
            if getattr(source, "is_animated", False):
                raise ValueError("Choose a single, still image.")
            if source.format == "JPEG":
                image = decode_jpeg(data, source)
            elif ext == "blp":
                image = decode_blp(data, source.size)
            elif ext == "tga":
                source.load()
                image = source
                if premultiplied:
                    if not image.has_transparency_data:
                        raise ValueError("Expected a TGA with an alpha channel.")
                    if image.mode != "RGBA":
                        image = image.convert("RGBA")
                    image = Image.frombytes("RGBA", image.size, image.tobytes(), "raw", "RGBa")
            else:
                source.verify()
                with Image.open(BytesIO(data), formats=formats) as decoded:
                    image = decoded.copy()
            ImageOps.exif_transpose(image, in_place=True)
            if image.mode in ("I;16", "I;16B", "I;16L", "I"):
                image = image.convert("I").point(lambda x: x * (1 / 257)).convert("L")
            # Pillow expands grayscale pixels to 8 bits but leaves the tRNS key unscaled.
            if ext == "png" and data[24] in (2, 4) and image.mode == "L" and "transparency" in image.info:
                white = (1 << data[24]) - 1
                key = image.info["transparency"]
                if key > white:
                    raise ValueError("Invalid grayscale transparency key.")
                image.info["transparency"] = key * 255 // white
            image = srgb_pixels(image)
    except (OSError, SyntaxError, Image.DecompressionBombError, BLPFormatError, IndexError, KeyError) as error:
        raise ValueError("Damaged image or unsupported encoding.") from error
    if border:
        if image.width != 8 * image.height:
            raise ValueError("A .border image needs eight square tiles in one horizontal strip.")
        side = image.height
        if side != 32:
            strip = Image.new("RGBA", (256, 32))
            for i in range(8):
                tile = image.crop((i * side, 0, (i + 1) * side, side))
                strip.paste(tile.resize((32, 32), Image.Resampling.LANCZOS), (i * 32, 0))
            image = strip
    else:
        target = tuple(min(1024, 1 << (side - 1).bit_length()) for side in image.size)
        if image.size != target:
            image = image.resize(target, Image.Resampling.LANCZOS)
    # Construct a new, uncompressed BGRA image without source metadata, profiles or trailers.
    image.info.clear()
    out = BytesIO()
    image.save(out, format="TGA", compression=None)
    return out.getvalue()


def font_bytes(data, ext):
    import ots
    from fontTools.ttLib import TTFont, TTLibError

    if not data.startswith(b"OTTO" if ext == "otf" else b"\x00\x01\x00\x00"):
        raise ValueError("Choose a single TTF or CFF OpenType font matching its extension.")
    with tempfile.TemporaryDirectory() as work:
        source, cleaned = Path(work) / ("input." + ext), Path(work) / ("clean." + ext)
        source.write_bytes(data)
        # OTS on Windows cannot open every Unicode path passed on its command line.
        result = subprocess.run([ots.OTS_SANITIZE, source.name, cleaned.name], cwd=work, timeout=15,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if result.returncode or not cleaned.is_file():
            raise ValueError("OpenType Sanitizer could not process this font.")
        output = read_file(cleaned, 4 * MIB)
    try:
        with TTFont(BytesIO(output), lazy=True) as font:
            if "fvar" in font:
                raise ValueError("Use a static font instead of a variable font.")
            cmap = font.getBestCmap() or {}
            if not all(code in cmap for code in range(32, 127)):
                raise ValueError("This font lacks basic text characters.")
            # LibSharedMedia language bits. Only advertise extra scripts present in this font.
            mask = 128
            for bit, sample in ((1, "한글체력마나"), (2, "Ёё" + "".join(map(chr, range(0x410, 0x450)))),
                                (4, "简体中文生命值"), (8, "繁體中文生命值")):
                if all(ord(c) in cmap for c in sample):
                    mask |= bit
    except TTLibError as error:
        raise ValueError("Unable to read the sanitized character map.") from error
    return output, mask


def build(paths, destination):
    if not 1 <= len(paths) <= 32:
        raise ValueError("Choose 1–32 files.")
    if destination.suffix.lower() != ".zip" or destination.exists():
        raise ValueError("Choose a new .zip file. Existing files are never replaced.")
    items, names = [], {}
    for path in paths:
        try:
            kind, name, ext = describe(path)
        except ValueError as error:
            raise ValueError(f"{path.name}: {error}") from error
        key = name.lower()
        if key in names:
            raise ValueError(f"{names[key]} and {path.name}: choose different media names.")
        names[key] = path.name
        items.append((path, kind, name, ext))
    toc = [f"## Interface: {INTERFACES}", "## Title: MSUF Local Media", "## X-MSUF-Media: 1", f"## X-MSUF-Count: {len(items)}"]
    archive = BytesIO()
    total = 0
    with ZipFile(archive, "w") as package:
        for index, (path, kind, name, ext) in enumerate(items, 1):
            try:
                image = ext in IMAGES
                data = read_file(path, (8 if image else 4) * MIB, MAX_TOTAL - total)
                scan(data, path.name)
                if image:
                    output, mask = image_bytes(data, ext, kind == "border"), 0
                else:
                    output, mask = font_bytes(data, ext)
                total += max(len(output), len(data))
                if total > MAX_TOTAL:
                    raise ValueError("Pack exceeds the 32 MiB import budget.")
                filename = f"{kind}-{name}.{'tga' if image else ext}"
                scan(output, filename)
            except (OSError, ValueError, subprocess.SubprocessError) as error:
                raise ValueError(f"{path.name}: {error}") from error
            package.writestr(f"{PACK}/{filename}", output)
            toc.append(f"## X-MSUF-{index}: {kind}:{mask}:{name}")
        package.writestr(f"{PACK}/{PACK}.toc", ("\n".join(toc) + "\n").encode("ascii"))
    # Publish only a completely written ZIP, without replacing an existing file.
    with tempfile.TemporaryDirectory(dir=destination.parent) as work:
        staged = Path(work) / "media.zip"
        with staged.open("xb") as file:
            file.write(archive.getbuffer())
            file.flush()
            os.fsync(file.fileno())
        if sys.platform == "win32":
            staged.rename(destination)  # On Windows rename fails if the destination appeared.
        else:
            os.link(staged, destination)


def choose():
    from tkinter import Tk, filedialog, messagebox
    window = Tk()
    window.withdraw()
    title = "MSUF Local Media"
    selected = filedialog.askopenfilenames(title="Choose images, .border images and fonts for one pack",
        filetypes=[("Local media", "*.png *.jpg *.jpeg *.tga *.blp *.ttf *.otf")])
    if not selected:
        return
    filename = filedialog.asksaveasfilename(title="Save a new media pack", defaultextension=".zip",
                                          initialfile=PACK + ".zip", filetypes=[("ZIP archive", "*.zip")])
    if not filename:
        return
    try:
        build([Path(name) for name in selected], Path(filename))
    except (ValueError, ImportError, OSError) as error:
        messagebox.showerror(title, str(error))
        return
    messagebox.showinfo(title, "Close WoW. Extract MSUF_LocalMedia into Interface/AddOns, then restart WoW. "
                        "Look for MSUF Local - in your texture and font lists.")


if __name__ == "__main__":
    if len(sys.argv) == 1:
        choose()
    else:
        parser = argparse.ArgumentParser(description=__doc__)
        parser.add_argument("files", nargs="+", type=Path)
        parser.add_argument("-o", "--output", type=Path, default=Path(PACK + ".zip"))
        args = parser.parse_args()
        try:
            build(args.files, args.output)
        except (ValueError, ImportError, OSError) as error:
            parser.error(str(error))
        print(f"Created {args.output} with {len(args.files)} local media files.")
