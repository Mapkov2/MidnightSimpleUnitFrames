-- payload_check_fuzz_smoke.lua <repo root>
--
-- The profile payload checks in Kernel/MSUF_Boundary.lua, with native
-- C_EncodingUtil played by the raw decoders of encoding_util_emulator.lua.
-- Those raise on any byte they cannot read, so a check that lets one bad
-- stream through to "native" fails this smoke by raising:
--   * every corpus import string and both factory strings pass both checks,
--     and native reads exactly the stream and the CBOR item, nothing shorter;
--   * about 20,000 random, truncated, bit-flipped and junk-appended inputs
--     never raise, never reach native with bytes the emulator rejects, and a
--     truncation, a refused CBOR form or junk after a CBOR item never reaches
--     native at all (junk after a deflate stream is cut off before native);
--   * the depth and node limits hold at their exact boundary;
--   * a 192 KiB deflate bomb is refused at the output cap, and 192 KiB of
--     blocks that each build a full code table, the costliest paste per byte
--     known, is refused within a budget of VM instructions.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local Emulator = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local DEFLATE = Emulator.CompressionMethod.Deflate

---------------------------------------------------------------------------
-- The Boundary and the codec in a private client environment
---------------------------------------------------------------------------
local reads = { inflate = 0, cbor = 0 }
local api = Emulator.New()
local E = { EncodeBase64 = api.EncodeBase64, DecodeBase64 = api.DecodeBase64, SerializeCBOR = api.SerializeCBOR }
function E.DecompressString(blob, method)
    assert(method == DEFLATE, "native inflate received a method other than Deflate")
    reads.inflate, reads.lastInflate = reads.inflate + 1, blob
    reads.lastPlain = Emulator.Deflate.Decompress(blob)
    return reads.lastPlain
end
function E.DeserializeCBOR(bytes)
    reads.cbor, reads.lastCbor = reads.cbor + 1, bytes
    return Emulator.CBOR.Deserialize(bytes)
end

local env = setmetatable({}, { __index = _G })
env._G = env
env.C_EncodingUtil = E
env.Enum = { CompressionMethod = Emulator.CompressionMethod, CompressionLevel = Emulator.CompressionLevel }
local ns = { Client = { IsForever = true } }
function ns.ExportPublic(name, value)
    env[name] = value
    return value
end
for _, file in ipairs({ "Kernel/MSUF_Boundary.lua", "State/MSUF_ProfileCodec.lua",
    "State/Defaults/MSUF_Defaults_FactoryData.lua", "State/Defaults/MSUF_Defaults_ForeverFactory.lua" }) do
    local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/" .. file))
    setfenv(chunk, env)
    chunk("MidnightSimpleUnitFrames", ns)
end
local Inflate, Deserialize = ns.TryDecompressNativeProfile, ns.TryDeserializeNativeCBOR
local decode = env.MSUF_TryDecodeCompactString

local function Read(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end

-- Base64 body of an MSUF3/MSUF4 string, as the codec cleans it.
local function Blob(text)
    local body = text:match("^MSUF[34]:(.+)$")
    if not body then return nil end
    body = body:gsub("%s+", "")
    return assert(Emulator.Base64.Decode(body .. string.rep("=", (4 - #body % 4) % 4)), "corpus base64 is invalid")
end

---------------------------------------------------------------------------
-- Genuine strings: both checks pass and end exactly at the stream's end
---------------------------------------------------------------------------
-- The one raw-CBOR export, and the corrupt historical paste that must stay an import message.
local RAW_CBOR = { synth_msuf3_uncompressed_colors = true }
local UNDECODABLE = { ["hist_2026-05-04_msuf3_corrupt"] = true }
local genuine = {
    { id = "factory", text = ns.MSUF_FACTORY_DEFAULT_PROFILE_COMPACT },
    { id = "forever_factory", text = ns.MSUF_FOREVER_FACTORY_DEFAULT_PROFILE_COMPACT },
}
for _, entry in ipairs(assert(loadfile(root .. "/tools/fixtures/profiles/corpus.lua"))()) do
    for _, import in ipairs(entry.imports or {}) do
        genuine[#genuine + 1] = { id = import.id, text = (Read(root .. "/" .. import.file):gsub("[\r\n]", "")) }
    end
end
assert(#genuine == 21 and type(genuine[1].text) == "string" and type(genuine[2].text) == "string",
    "the corpus or the factory strings moved")

-- What native read during the codec's own decode shows where each check ended.
local streams, items = {}, {}
for _, entry in ipairs(genuine) do
    -- The text export (a table literal) is no compact string; the import page parses it.
    local compact = entry.text:find("^MSUF%d:") ~= nil
    local before = reads.inflate
    local value = compact and decode(entry.text)
    if UNDECODABLE[entry.id] then
        assert(value == nil, entry.id .. " decoded although it is corrupt")
    elseif compact then
        assert(type(value) == "table", entry.id .. " no longer imports")
    end
    local blob = not UNDECODABLE[entry.id] and Blob(entry.text)
    if blob and RAW_CBOR[entry.id] then
        assert(reads.inflate == before, entry.id .. ": raw CBOR passed the deflate check")
        assert(reads.lastCbor == blob, entry.id .. ": the CBOR check did not end at the item's end")
        items[#items + 1] = blob
    elseif blob then
        assert(reads.lastInflate == blob, entry.id .. ": the deflate check did not end at the stream's end")
        assert(reads.lastCbor == reads.lastPlain, entry.id .. ": the CBOR check did not end at the item's end")
        streams[#streams + 1] = blob
        items[#items + 1] = reads.lastPlain
    end
end
assert(#items == 17, "expected 17 base64 exports, checked " .. #items)

---------------------------------------------------------------------------
-- Refused forms never reach native
---------------------------------------------------------------------------
local function Refused(label, check, input)
    local inflate, cbor = reads.inflate, reads.cbor
    local result
    if check == "cbor" then
        result = Deserialize(E, input)
    else
        result = Inflate(E, input, DEFLATE)
    end
    assert(result == nil and reads.inflate == inflate and reads.cbor == cbor, label .. " reached native")
end

-- Bits to bytes least significant bit first (RFC 1951 3.1.1); Huffman codes go most significant bit first.
local function NewBits()
    local bits, writer = {}, {}
    function writer.Put(value, count)
        for _ = 1, count do
            bits[#bits + 1] = value % 2
            value = (value - value % 2) / 2
        end
    end
    function writer.Code(code, count)
        for shift = count - 1, 0, -1 do bits[#bits + 1] = math.floor(code / 2 ^ shift) % 2 end
    end
    function writer.Bytes()
        local out = {}
        for at = 1, #bits, 8 do
            local value = 0
            for i = 7, 0, -1 do value = value * 2 + (bits[at + i] or 0) end
            out[#out + 1] = string.char(value)
        end
        return table.concat(out)
    end
    return writer
end
local function FixedBlock()
    local writer = NewBits()
    writer.Put(1, 1)
    writer.Put(1, 2)
    return writer
end
-- One final dynamic block that writes literal 0; after it each pair of zero
-- bits is length 258 at distance 1, so zeros alone make it a deflate bomb.
local function ZeroRunBlock()
    local writer = NewBits()
    writer.Put(1, 1)
    writer.Put(2, 2)
    writer.Put(29, 5) -- 286 literal/length codes
    writer.Put(0, 5) -- 1 distance code
    writer.Put(14, 4) -- 18 code length codes
    -- In transmission order: symbol 18 gets 1 bit, symbols 2 and 1 get 2 bits.
    for _, length in ipairs({ 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 2 }) do writer.Put(length, 3) end
    writer.Code(3, 2) -- literal 0: length 2
    writer.Code(0, 1)
    writer.Put(127, 7) -- 138 zeros
    writer.Code(0, 1)
    writer.Put(106, 7) -- 117 zeros
    writer.Code(3, 2) -- end of block: length 2
    writer.Code(0, 1)
    writer.Put(17, 7) -- 28 zeros
    writer.Code(2, 2) -- length 258: length 1
    writer.Code(2, 2) -- distance 1: length 1
    writer.Code(2, 2) -- literal 0
    return writer
end
-- A small dynamic stream: the block, runs of 258 zeros and its end code.
local function ZeroRuns(runs)
    local writer = ZeroRunBlock()
    for _ = 1, 2 * runs do writer.Code(0, 1) end
    writer.Code(3, 2)
    return writer.Bytes()
end
-- Dynamic blocks that each build a full table of 286 literal/length codes
-- (226 of length 8, 60 of length 9, sent as repeats), have no distance code
-- and end at once; only the last one is final when final is set.
local function TableBlocks(count, final)
    local writer = NewBits()
    for index = 1, count do
        writer.Put(final and index == count and 1 or 0, 1)
        writer.Put(2, 2)
        writer.Put(29, 5) -- 286 literal/length codes
        writer.Put(0, 5) -- 1 distance code
        writer.Put(3, 4) -- 7 code length codes
        -- In transmission order 16, 17, 18, 0, 8, 7, 9: repeat 1 bit, 8 two bits, 0 and 9 three bits.
        for _, length in ipairs({ 1, 0, 0, 3, 2, 0, 3 }) do writer.Put(length, 3) end
        writer.Code(2, 2) -- 8
        for _ = 1, 37 do
            writer.Code(0, 1) -- repeat 6 times
            writer.Put(3, 2)
        end
        writer.Code(0, 1) -- repeat 3 times
        writer.Put(0, 2)
        writer.Code(7, 3) -- 9
        for _ = 1, 9 do
            writer.Code(0, 1)
            writer.Put(3, 2)
        end
        writer.Code(0, 1) -- repeat 5 times
        writer.Put(2, 2)
        writer.Code(6, 3) -- no distance code
        writer.Code(482, 9) -- end of block
    end
    return writer.Bytes()
end

local limits = ns.ProfileIOImportLimits
local nested = string.rep("\129", limits.depth) .. "\0"
assert(type(Deserialize(E, nested)) == "table", "arrays nested to the depth limit are refused")
Refused("one array nested past the depth limit", "cbor", "\129" .. nested)
-- An array of 4-byte count and its zeros: count + 1 heads.
local function ZeroArray(count)
    local head = string.char(154, math.floor(count / 16777216) % 256, math.floor(count / 65536) % 256,
        math.floor(count / 256) % 256, count % 256)
    return head .. string.rep("\0", count)
end
assert(type(Deserialize(E, ZeroArray(limits.nodes - 1))) == "table", "an item of exactly the node limit is refused")
Refused("one head past the node limit", "cbor", ZeroArray(limits.nodes))
Refused("a tag", "cbor", "\198\161\65\97\1")
Refused("an indefinite array", "cbor", "\159\1\255")
Refused("an indefinite byte string", "cbor", "\95\65\97\255")
-- Text keys and values from external encoders become native byte strings.
-- Leave mixed binary data alone, even if it contains apparent text heads.
local mixed = "\162\97a\130\98hi\67\97\98\120\65b\120\24" .. string.rep("x", 24)
local converted = Deserialize(E, mixed)
assert(converted and converted.a[1] == "hi" and converted.a[2] == "\97\98\120" and converted.b == string.rep("x", 24))
assert(reads.lastCbor == "\162\65a\130\66hi\67\97\98\120\65b\88\24" .. string.rep("x", 24))
Refused("indefinite text", "cbor", "\161\97a\127\97b\255")
Refused("a short text key", "cbor", "\161\99a\1")
Refused("a short text value", "cbor", mixed:sub(1, -2))
Refused("trailing bytes after text", "cbor", mixed .. "\0")
Refused("undefined", "cbor", "\161\65\97\247")
Refused("a simple value", "cbor", "\161\65\97\240")
Refused("a boolean map key", "cbor", "\161\245\1")
Refused("an array map key", "cbor", "\161\128\1")
Refused("a count beyond the bytes", "cbor", "\155" .. string.rep("\255", 8))
Refused("a block type 3", "deflate", "\7\0\0")
Refused("a stored block whose length is not inverted", "deflate", "\1\3\0\0\0abc")
local length286 = FixedBlock()
length286.Code(198, 8)
Refused("a fixed-code length 286", "deflate", length286.Bytes() .. "\0\0\0\0")
local distance30 = FixedBlock()
distance30.Code(48, 8) -- literal 0
distance30.Code(1, 7) -- length 3
distance30.Code(30, 5)
Refused("a fixed-code distance 30", "deflate", distance30.Bytes() .. "\0\0\0\0")
local tooFar = FixedBlock()
tooFar.Code(48, 8)
tooFar.Code(1, 7)
tooFar.Code(1, 5) -- distance 2, one byte written so far
tooFar.Code(0, 7)
Refused("a distance beyond the output", "deflate", tooFar.Bytes())

---------------------------------------------------------------------------
-- Fuzz: about 20,000 inputs, deterministic
---------------------------------------------------------------------------
local seed = 20261208
local function Random(n) -- Park-Miller: exact in doubles
    seed = seed * 16807 % 2147483647
    return seed % n
end
local function Junk(size)
    local bytes = {}
    for i = 1, size do bytes[i] = string.char(Random(256)) end
    return table.concat(bytes)
end
-- One bit flipped among the first span bytes.
local function Flip(text, span)
    local at = Random(math.min(span or #text, #text)) + 1
    local value = text:byte(at)
    local bit = 2 ^ Random(8)
    value = value % (2 * bit) >= bit and value - bit or value + bit
    return text:sub(1, at - 1) .. string.char(value) .. text:sub(at + 1)
end
-- Any input: neither check raises, and whatever reaches native it can read.
local inputs = 0
local function Either(input)
    inputs = inputs + 1
    local plain = Inflate(E, input, DEFLATE)
    if plain then Deserialize(E, plain) end
    Deserialize(E, input)
end
local function Truncated(check, sample, cut)
    inputs = inputs + 1
    Refused("a truncated " .. check .. " input", check, sample:sub(1, cut))
end

local dynamic, fixed -- the smallest corpus stream of each block type
for _, blob in ipairs(streams) do
    local kind = math.floor(blob:byte(1) / 2) % 4
    if kind == 2 and (not dynamic or #blob < #dynamic) then dynamic = blob end
    if kind == 1 and (not fixed or #blob < #fixed) then fixed = blob end
end
local item = items[1]
for i = 2, #items do if #items[i] < #item then item = items[i] end end
local storedPlain = Emulator.CBOR.Serialize({ 1, 2 })
local stored = "\1" .. string.char(#storedPlain, 0, 255 - #storedPlain, 255) .. storedPlain
assert(dynamic and fixed and Inflate(E, stored, DEFLATE) == storedPlain, "a block type sample is missing")
-- Flips walk a whole corpus stream; most go to this short one, whose code tables are all of it.
local small = ZeroRuns(20)
assert(Inflate(E, small, DEFLATE) == string.rep("\0", 1 + 258 * 20), "the zero-run block is malformed")

for _ = 1, 5000 do Either(Junk(Random(64))) end
for _ = 1, 1000 do Either(Junk(64 + Random(600))) end
-- Random bytes behind a fixed or a dynamic block header reach the code paths.
for _ = 1, 3000 do Either(string.char(Random(2) + 2 * (1 + Random(2)) + 8 * Random(32)) .. Junk(Random(200))) end
-- Every cut of the dynamic block's code tables, of the fixed, stored and zero-run samples, and of the CBOR item.
for cut = 0, math.min(#dynamic, 1024) - 1 do Truncated("deflate", dynamic, cut) end
for cut = 0, #fixed - 1 do Truncated("deflate", fixed, cut) end
for cut = 0, #stored - 1 do Truncated("deflate", stored, cut) end
for cut = 0, #small - 1 do Truncated("deflate", small, cut) end
for cut = 0, #item - 1 do Truncated("cbor", item, cut) end
for _, blob in ipairs(streams) do
    for _ = 1, 10 do Truncated("deflate", blob, Random(#blob)) end
end
for _, plain in ipairs(items) do
    for _ = 1, 10 do Truncated("cbor", plain, Random(#plain)) end
end
for _ = 1, 300 do Either(Flip(dynamic, 512)) end
for _ = 1, 2200 do Either(Flip(small)) end
for _ = 1, 1000 do Either(Flip(fixed)) end
for _ = 1, 300 do Either(Flip(stored)) end
for _ = 1, 2500 do Either(Flip(item)) end
for _ = 1, 300 do
    inputs = inputs + 1
    local tail = Junk(1 + Random(32))
    assert(Inflate(E, fixed .. tail, DEFLATE) and reads.lastInflate == fixed, "junk after a stream reached native")
    Refused("junk after a CBOR item", "cbor", item .. tail)
end
assert(inputs >= 20000, "only " .. inputs .. " fuzz inputs")

---------------------------------------------------------------------------
-- 192 KiB hostile pastes, refused within a work budget
---------------------------------------------------------------------------
-- Work is counted in millions of VM instructions, the same on any machine and under any load (os.clock is wall
-- time on Windows, so the time is only printed). The budget for any 192 KiB paste: the table blocks below, the
-- costliest paste per byte known, run 169 million (about 1 s of CPU, accepted by the owner), plus 10 percent.
local HOSTILE_BUDGET = 185
local function Work(label, stream)
    local millions = 0
    local clock = os.clock()
    debug.sethook(function() millions = millions + 1 end, "", 1000000)
    Refused(label, "deflate", stream)
    debug.sethook()
    assert(millions <= HOSTILE_BUDGET, string.format("the deflate check ran %d million instructions on %s, budget %d",
        millions, label, HOSTILE_BUDGET))
    return string.format("%d million instructions, %.2f s", millions, os.clock() - clock)
end
-- The zero-run block with zeros up to the compressed size limit would inflate to about 200 MiB.
local head = ZeroRunBlock().Bytes()
local bomb = Work("a deflate bomb", head .. string.rep("\0", limits.compressedBytes - #head))
-- About 7900 blocks that each build a 512-entry literal/length table and end, with no final block.
local eight = TableBlocks(8)
assert(#eight == 199 and Inflate(E, TableBlocks(1, true), DEFLATE) == "", "the table block is malformed")
local tables = Work("192 KiB of table blocks", eight:rep(math.floor(limits.compressedBytes / #eight)))

print(string.format("payload_check_fuzz_smoke: %d genuine strings, %d fuzz inputs, bomb refused (%s), "
    .. "table blocks refused (%s)", #genuine, inputs, bomb, tables))
