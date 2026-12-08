"""The profile deflate check of Kernel/MSUF_Boundary.lua against real zlib.

payload_check_fuzz_smoke.lua judges the check with the emulator it was written
from; this smoke judges it with zlib's raw inflate. Every corpus and factory
stream, explicit block shapes, and a few thousand truncated, bit-flipped and
junk-appended variants go to the check and to zlib: both must accept with the
same end index, or both refuse. A valid stream the check refuses is an import
regression; a stream it passes that zlib refuses is a Lua error in game.

Nothing is caught on either side. The check runs in a Lua child process. zlib
runs in Python child processes that read the input listing from a line on: a
refusal raises zlib.error uncaught and ends the child, and the next child
starts on the line after it. Every child has a time limit, so a check that
loops goes red instead of hanging the gate.

Usage: payload_check_zlib_smoke.py --lua <Lua 5.1 interpreter>
"""
import argparse
import base64
from pathlib import Path
import random
import re
import subprocess
import sys
import tempfile
import zlib

ROOT = Path(__file__).resolve().parents[2]
CHILD_SECONDS = 120
# The check alone: TryDecompressNativeProfile hands native inflate only the
# bytes the check accepted, so the stub's argument is the check's verdict.
RUNNER = r"""
local root, inputs = arg[1], arg[2]
local ns = { ExportPublic = function(_, value) return value end }
assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_Boundary.lua"))("MidnightSimpleUnitFrames", ns)
-- No output cap: zlib has none, and payload_check_fuzz_smoke covers the cap.
ns.ProfileIOImportLimits = { decodedBytes = math.huge }
local passed
local native = { DecompressString = function(blob) passed = blob return "" end }
for line in io.lines(inputs) do
    local bytes = line:gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end)
    passed = nil
    ns.TryDecompressNativeProfile(native, bytes, 0)
    print(passed and "ok " .. #passed or "no")
end
"""
# zlib's verdict per listed stream from a byte offset on: the stream's end index, or "short" when it ends early.
ZLIB_CHILD = r"""
import sys
import zlib
with open(sys.argv[1], "rb") as listing:
    listing.seek(int(sys.argv[2]))
    for line in listing:
        data = bytes.fromhex(line.decode("ascii"))
        inflater = zlib.decompressobj(-15)
        inflater.decompress(data)
        print(len(data) - len(inflater.unused_data) if inflater.eof else "short", flush=True)
"""
REFUSAL = "zlib.error: Error -3 while decompressing data"
REFUSED = "refused"
CODE_LENGTH_ORDER = (16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15)


def run(command):
    """A child that runs past CHILD_SECONDS is killed and subprocess.run raises TimeoutExpired: the smoke goes red."""
    return subprocess.run(command, capture_output=True, text=True, timeout=CHILD_SECONDS)


def write_listing(path, streams):
    """One hex line per stream; returns the byte offset of each line."""
    offsets, at = [], 0
    with open(path, "w", encoding="ascii", newline="\n") as listing:
        for stream in streams:
            offsets.append(at)
            line = stream.hex() + "\n"
            listing.write(line)
            at += len(line)
    return offsets


def zlib_verdicts(listing, offsets):
    """Per stream: zlib's end index, None when the stream ends early, or REFUSED when zlib raised on it."""
    verdicts = []
    while len(verdicts) < len(offsets):
        child = run([sys.executable, "-I", "-c", ZLIB_CHILD, str(listing), str(offsets[len(verdicts)])])
        verdicts.extend(None if word == "short" else int(word) for word in child.stdout.split())
        if child.returncode == 0:
            assert len(verdicts) == len(offsets), "a zlib child stopped without a refusal:\n" + child.stderr
            continue
        last = child.stderr.strip().splitlines()[-1:]
        assert last and last[0].startswith(REFUSAL), "a zlib child failed other than by refusing:\n" + child.stderr
        verdicts.append(REFUSED)
    return verdicts


class Bits:
    """Bits to bytes least significant bit first (RFC 1951 3.1.1); Huffman codes go most significant bit first."""

    def __init__(self):
        self.bits = []

    def put(self, value, count):
        self.bits.extend((value >> i) & 1 for i in range(count))

    def code(self, code, count):
        self.bits.extend((code >> i) & 1 for i in range(count - 1, -1, -1))

    def bytes(self):
        return bytes(sum(bit << i for i, bit in enumerate(self.bits[at:at + 8])) for at in range(0, len(self.bits), 8))


def canonical(lengths):
    """RFC 1951 3.2.2: {symbol: code} for {symbol: length}."""
    codes, code = {}, 0
    for length in range(1, 16):
        for symbol in sorted(s for s, bits in lengths.items() if bits == length):
            codes[symbol] = code
            code += 1
        code <<= 1
    return codes


def dynamic_block(literal, distance, body, hlit=None):
    """One final dynamic block; code length codes 0-15 are all 4 bits long, so code length n is written as n."""
    hlit = hlit or max(257, max(literal) + 1)
    hdist = max(1, max(distance, default=-1) + 1)
    writer = Bits()
    writer.put(1, 1)
    writer.put(2, 2)
    writer.put(hlit - 257, 5)
    writer.put(hdist - 1, 5)
    writer.put(15, 4)
    for symbol in CODE_LENGTH_ORDER:
        writer.put(4 if symbol < 16 else 0, 3)
    for symbol in range(hlit):
        writer.code(literal.get(symbol, 0), 4)
    for symbol in range(hdist):
        writer.code(distance.get(symbol, 0), 4)
    tables = {"lit": (canonical(literal), literal), "dist": (canonical(distance), distance)}
    for kind, symbol in body:
        codes, lengths = tables[kind]
        writer.code(codes[symbol], lengths[symbol])
    return writer.bytes()


def repeat_block(ops):
    """One final dynamic block of 257 literal/length codes and 1 distance code whose code lengths are sent as ops,
    (code length symbol, its extra bits); the block is its end code, the only literal/length code of length 1."""
    alphabet, extra = {0: 2, 1: 2, 18: 2, 16: 3, 17: 3}, {16: 2, 17: 3, 18: 7}
    writer = Bits()
    writer.put(1, 1)
    writer.put(2, 2)
    writer.put(0, 5)
    writer.put(0, 5)
    writer.put(14, 4)
    for symbol in CODE_LENGTH_ORDER[:18]:
        writer.put(alphabet.get(symbol, 0), 3)
    codes = canonical(alphabet)
    for symbol, value in ops:
        writer.code(codes[symbol], alphabet[symbol])
        writer.put(value or 0, extra.get(symbol, 0))
    writer.code(0, 1)
    return writer.bytes()


def fixed_block(body):
    """One final block with the fixed codes of RFC 1951 3.2.6."""
    writer = Bits()
    writer.put(1, 1)
    writer.put(1, 2)
    for kind, symbol in body:
        if kind == "dist":
            writer.code(symbol, 5)
        elif symbol < 144:
            writer.code(0x30 + symbol, 8)
        elif symbol < 256:
            writer.code(0x190 + symbol - 144, 9)
        elif symbol < 280:
            writer.code(symbol - 256, 7)
        else:
            writer.code(0xC0 + symbol - 280, 8)
    return writer.bytes()


def lit(*symbols):
    return [("lit", symbol) for symbol in symbols]


# (label, stream, whether zlib accepts it): the vector must be what its label says.
VECTORS = [
    ("stored block", b"\x01\x03\x00\xfc\xffabc", True),
    ("stored length not inverted", b"\x01\x03\x00\x00\x00abc", False),
    ("fixed block", fixed_block(lit(97, 256)), True),
    ("junk after the final block", fixed_block(lit(97, 256)) + b"junk", True),
    ("fixed length 286", fixed_block(lit(97, 286, 0, 0)), False),
    ("fixed distance 30", fixed_block(lit(97, 257) + [("dist", 30)] + lit(256)), False),
    ("distance beyond the output", fixed_block(lit(97, 257) + [("dist", 1)] + lit(256)), False),
    ("dynamic block, one distance code of length 1",
     dynamic_block({97: 1, 256: 2, 257: 2}, {0: 1}, lit(97, 257) + [("dist", 0)] + lit(256)), True),
    ("dynamic block, no distance code", dynamic_block({97: 1, 256: 1}, {}, lit(97, 97, 256)), True),
    ("dynamic block, no distance code, a match read", dynamic_block({97: 1, 256: 2, 257: 2}, {}, lit(97, 257, 256)), False),
    ("incomplete literal/length code", dynamic_block({97: 2, 256: 2}, {0: 1}, lit(97, 256)), False),
    ("over-subscribed literal/length code", dynamic_block({97: 1, 98: 1, 256: 1}, {0: 1}, lit(97, 256)), False),
    ("287 literal/length codes", dynamic_block({97: 1, 256: 1}, {0: 1}, lit(97, 256), hlit=287), False),
    ("no end-of-block code", dynamic_block({97: 1, 98: 1}, {0: 1}, lit(97, 98)), False),
    ("code lengths sent with repeats", repeat_block([(18, 127), (18, 107), (1, None), (0, None)]), True),
    ("repeat of the previous code length first", repeat_block([(16, 3), (18, 127), (18, 101), (1, None), (0, None)]),
     False),
    ("a repeat past the last code length", repeat_block([(18, 127), (18, 107), (1, None), (17, 0)]), False),
    ("empty input", b"", False),
]


def genuine_streams():
    """The base64 bodies of the corpus imports and both factory strings, decoded."""
    texts = [(path.name, path.read_text(encoding="utf-8"))
             for path in sorted((ROOT / "tools/fixtures/profiles/imports").glob("*.txt"))]
    for name in ("MSUF_Defaults_FactoryData.lua", "MSUF_Defaults_ForeverFactory.lua"):
        source = (ROOT / "MidnightSimpleUnitFrames/State/Defaults" / name).read_text(encoding="utf-8")
        texts.append((name, "".join(re.findall(r"\[\[([^\]]*)\]\]", source))))
    streams = []
    for name, text in texts:
        match = re.fullmatch(r"MSUF[234]:([A-Za-z0-9+/]*)=*", re.sub(r"\s+", "", text))
        if match and len(match[1]) % 4 != 1:
            streams.append((name, base64.b64decode(match[1] + "=" * (-len(match[1]) % 4))))
    assert sum(name.endswith(".lua") for name, _ in streams) == 2, "a factory string moved"
    return streams


def zlib_made(plains):
    """Small streams zlib itself writes: every block type and strategy, and several blocks in one stream."""
    made = [("zlib empty stream", zlib.compressobj(9, zlib.DEFLATED, -15).flush())]
    for index, plain in enumerate(plains):
        sample = plain[:3000]
        for label, level, strategy in (("dynamic", 9, zlib.Z_DEFAULT_STRATEGY), ("fast", 1, zlib.Z_DEFAULT_STRATEGY),
                                       ("fixed", 9, zlib.Z_FIXED), ("huffman only", 9, zlib.Z_HUFFMAN_ONLY),
                                       ("run length", 9, zlib.Z_RLE), ("stored", 0, zlib.Z_DEFAULT_STRATEGY)):
            packer = zlib.compressobj(level, zlib.DEFLATED, -15, 9, strategy)
            made.append(("zlib %s %d" % (label, index), packer.compress(sample) + packer.flush()))
        packer = zlib.compressobj(9, zlib.DEFLATED, -15)
        blocks = packer.compress(sample[:1000]) + packer.flush(zlib.Z_SYNC_FLUSH)
        blocks += packer.compress(sample[1000:2000]) + packer.flush(zlib.Z_FULL_FLUSH) + packer.compress(sample[2000:])
        made.append(("zlib several blocks %d" % index, blocks + packer.flush()))
    return made


def variants(rng, label, stream, cuts, flips, span, junk):
    every_cut = range(len(stream)) if len(stream) <= cuts else [rng.randrange(len(stream)) for _ in range(cuts)]
    for cut in every_cut:
        yield "%s cut at %d" % (label, cut), stream[:cut]
    for _ in range(flips if stream else 0):
        at = rng.randrange(min(span or len(stream), len(stream)))
        yield "%s bit flip at %d" % (label, at), stream[:at] + bytes([stream[at] ^ (1 << rng.randrange(8))]) + stream[at + 1:]
    for _ in range(junk):
        yield "%s with junk" % label, stream + bytes(rng.randrange(256) for _ in range(1 + rng.randrange(32)))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--lua", required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="msuf-zlib-") as directory:
        runner, listing = Path(directory, "runner.lua"), Path(directory, "inputs.txt")
        genuine = genuine_streams()
        genuine_ends = zlib_verdicts(listing, write_listing(listing, [stream for _, stream in genuine]))
        # zlib read these to their end without raising, so reading them again here raises nothing.
        plains = [zlib.decompressobj(-15).decompress(stream) for (_, stream), end in zip(genuine, genuine_ends)
                  if end not in (None, REFUSED)]
        small = [(label, stream) for label, stream, accepted in VECTORS if accepted] + zlib_made(plains[:2])
        rng = random.Random(20261208)
        inputs = [(label, stream) for label, stream, _ in VECTORS] + genuine + small
        for label, stream in small:
            inputs.extend(variants(rng, label, stream, cuts=200, flips=100, span=None, junk=10))
        for label, stream in genuine:
            inputs.extend(variants(rng, label, stream, cuts=8, flips=8, span=512, junk=2))
        ends = zlib_verdicts(listing, write_listing(listing, [stream for _, stream in inputs]))
        runner.write_text(RUNNER, encoding="utf-8")
        child = run([args.lua, str(runner), ROOT.as_posix(), str(listing)])
    for (label, _, expected), end in zip(VECTORS, ends):
        assert (end not in (None, REFUSED)) == expected, "malformed vector: " + label
    assert child.returncode == 0, "the Lua check raised:\n" + child.stdout + child.stderr
    verdicts = child.stdout.splitlines()
    assert len(verdicts) == len(inputs), "the Lua check answered %d of %d inputs" % (len(verdicts), len(inputs))

    mismatches = []
    for (label, stream), verdict, end in zip(inputs, verdicts, ends):
        if verdict != ("no" if end in (None, REFUSED) else "ok %d" % end):
            mismatches.append("%s: check %s, zlib %s (%s...)" % (label, verdict, end, stream[:24].hex()))
    if mismatches:
        raise SystemExit("deflate check and zlib disagree on %d of %d inputs:\n%s"
                         % (len(mismatches), len(inputs), "\n".join(mismatches[:20])))
    refused, short = ends.count(REFUSED), ends.count(None)
    print("payload_check_zlib_smoke: %d inputs (%d genuine streams, %d vectors), %d accepted, %d refused by a zlib raise"
          " and %d cut short, the same by both" % (len(inputs), len(genuine), len(VECTORS),
                                                   len(inputs) - refused - short, refused, short))


if __name__ == "__main__":
    main()
