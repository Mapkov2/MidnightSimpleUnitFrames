"""Build a data-only MSUF_LocalMedia.zip locally. Run without arguments for file pickers."""
import argparse
import ctypes
import os
from io import BytesIO
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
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
    while offset + 12 <= len(data):
        if data[offset + 4:offset + 8] == b"IEND":
            if offset + 12 == len(data) and data[offset:] == b"\0\0\0\0IEND\xaeB\x60\x82":
                return
            break
        offset += 12 + int.from_bytes(data[offset:offset + 4], "big")
    raise ValueError("Missing or damaged PNG end marker or unexpected trailing data.")


def image_bytes(data, ext, border):
    from PIL import Image, ImageOps
    from PIL.BlpImagePlugin import BLPFormatError

    if ext == "png":
        check_png_end(data)
    if ext == "blp":
        if len(data) < 20 or not data.startswith(b"BLP2"):
            raise ValueError("Only BLP2 images are supported.")
        # The palette decoder ignores a separate alpha plane.
        if data[8] == 1 and data[9] != 0:
            raise ValueError("For paletted BLP2 with alpha, export an RGBA PNG first.")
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
            source.verify()
        with Image.open(BytesIO(data), formats=formats) as source:
            source.load()
            image = ImageOps.exif_transpose(source)
            if image.mode in ("I;16", "I;16B", "I;16L", "I"):
                image = image.convert("I").point(lambda x: x * (1 / 257)).convert("L")
            # Pillow expands grayscale pixels to 8 bits but leaves the tRNS key unscaled.
            if ext == "png" and data[24] in (2, 4) and image.mode == "L" and "transparency" in image.info:
                white = (1 << data[24]) - 1
                key = image.info["transparency"]
                if key > white:
                    raise ValueError("Invalid grayscale transparency key.")
                image.info["transparency"] = key * 255 // white
            image = image.convert("RGBA")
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
        result = subprocess.run([ots.OTS_SANITIZE, str(source), str(cleaned)], timeout=15,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if result.returncode or not cleaned.is_file():
            raise ValueError("OpenType Sanitizer rejected this font.")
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
    items = [(path, *describe(path)) for path in paths]
    if len({name.lower() for _, _, name, _ in items}) != len(items):
        raise ValueError("Each image, border and font needs a unique name.")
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
