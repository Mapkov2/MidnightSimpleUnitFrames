-- A deflate stream native inflate would reject never reaches it: the paste ends as an input failure.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
local world = C.NewWorld(root, flavor, "Tester-Realm")
C.Login(world, {})
local env, ns = world.env, world.core
local E, decode = env.C_EncodingUtil, env.MSUF_TryDecodeCompactString
local originalInflate = E.DecompressString
local calls = 0
-- Like the client, native inflate raises on a stream it cannot read.
E.DecompressString = function(blob, method)
    calls = calls + 1
    local plain = originalInflate(blob, method)
    if plain == nil then error("DecompressString(): internal decompression error") end
    return plain
end
local sample = { addon = "MSUF", marker = "roundtrip" }
local plain = E.SerializeCBOR(sample)
local packed = E.CompressString(plain, env.Enum.CompressionMethod.Deflate)
local truncated = packed:sub(1, -2)
assert(originalInflate(truncated) == nil, "fixture is not a truncated deflate stream")
local bad = { truncated, string.char(7), "garbage bytes" }
for _, prefix in ipairs({ "MSUF2:", "MSUF3:", "MSUF4:" }) do
    for _, blob in ipairs(bad) do
        local before = calls
        local value = decode(prefix .. E.EncodeBase64(blob))
        assert(value == nil and calls == before, prefix .. " sent a stream native rejects to native inflate")
    end
    for _, blob in ipairs({ packed, plain }) do
        local value = decode(prefix .. E.EncodeBase64(blob))
        assert(value and value.marker == sample.marker, prefix .. " lost a supported representation")
    end
end
assert(calls > 0, "no supported representation reached native inflate")

-- Native inflate that returns nothing, or no string, for a stream the check passed: nil, no raise, no import.
local raising = E.DecompressString
for _, answer in ipairs({ "nothing", "a number" }) do
    E.DecompressString = function()
        calls = calls + 1
        if answer == "a number" then return 0 end
    end
    local before = calls
    local value = ns.TryDecompressNativeProfile(E, packed, env.Enum.CompressionMethod.Deflate)
    assert(value == nil and calls == before + 1, "native inflate returning " .. answer .. " was passed on")
    assert(decode("MSUF4:" .. E.EncodeBase64(packed)) == nil, "native inflate returning " .. answer .. " imported")
end
E.DecompressString = raising

-- A stream the check refuses still permits the existing external library fallback.
env.LibDeflate = { DecompressDeflate = function(_, blob)
    if blob == "external representation" then return plain end
end }
local fallback = decode("MSUF3:" .. E.EncodeBase64("external representation"))
assert(fallback and fallback.marker == sample.marker, "native rejection blocked LibDeflate fallback")
env.LibDeflate = nil

-- The existing cap must be applied before the native call.
local beforeCalls = calls
local oversized = string.rep("x", ns.ProfileIOImportLimits.compressedBytes + 1)
assert(decode("MSUF3:" .. E.EncodeBase64(oversized)) == nil)
assert(calls == beforeCalls, "oversized input reached native decompression")

-- A highly compressible profile can exceed the reader's budget before it hits the compressed cap.
do
    local encode, limits = ns.PublicGlobals.MSUF_EncodeCompactTableMSUF3, ns.ProfileIOImportLimits
    local sizeError = "profile exceeds snapshot limits"
    local list = {}
    for i = 1, limits.nodes - 3 do list[i] = false end -- map, key and array also count
    local envelope = { payload = list }
    local restored = assert(decode(assert(encode(envelope, sizeError))))
    assert(#restored.payload == #list and restored.payload[#list] == false, "node limit did not round-trip")
    list[#list + 1] = true
    local text, reason = encode(envelope, sizeError)
    assert(text == nil and reason == sizeError, "profile one node over the limit published")

    local nested = false
    for i = 1, limits.depth do nested = { nested } end
    assert(decode(assert(encode(nested, sizeError))), "depth limit did not round-trip")
    text, reason = encode({ nested }, sizeError)
    assert(text == nil and reason == sizeError, "profile one level over the limit published")
    assert(encode({ nested }), "generic transport inherited profile limits")

    local decodedBytes = limits.decodedBytes
    limits.decodedBytes = #plain
    assert(decode(assert(encode(sample, sizeError))).marker == sample.marker)
    limits.decodedBytes = #plain - 1
    text, reason = encode(sample, sizeError)
    limits.decodedBytes = decodedBytes
    assert(text == nil and reason == sizeError, "profile one decoded byte over the limit published")
end

-- Control the compressor output at the exact import boundary, independent of client compression ratios.
do
    local api, limit = ns.PublicGlobals, ns.ProfileIOImportLimits.compressedBytes
    local compress, encode = E.CompressString, E.EncodeBase64
    local stream, encoded = oversized:sub(1, limit), 0
    E.CompressString = function() return stream end
    E.EncodeBase64 = function(bytes)
        assert(bytes == stream)
        encoded = encoded + 1
        return "encoded"
    end
    local function Export(macros)
        if macros then ns.ProfileMacroTransfer = { outgoing = { general = { { name = "Test", body = "/wave" } } } } end
        local text, reason = api.MSUF_ExportSelectionToString("all")
        ns.ProfileMacroTransfer = nil
        return text, reason
    end
    assert(Export(false) == "MSUF3:encoded" and Export(true) == "MSUF3:encoded")
    local ok, text = api.MSUF_ExportExternal(env.MSUF_ActiveProfile)
    assert(ok and text == "MSUF3:encoded" and encoded == 3)
    stream = oversized
    local value, reason = Export(false)
    assert(value == nil and reason == "profile exceeds snapshot limits", "oversized profile published")
    value, reason = Export(true)
    assert(value == nil and reason == "Profile with macros is too large.", "lost macro size error")
    value, reason = api.MSUF_ExportSelectionToString("colors")
    assert(value == nil and reason == "profile exceeds snapshot limits", "oversized partial profile published")
    value, reason = api.MSUF_ExportSelectionToString("all", nil, true)
    assert(value == nil and reason == "profile exceeds snapshot limits", "oversized copy string published")
    assert(api.MSUF_CopyProfile(env.MSUF_ActiveProfile, "Inactive"), "direct copy should not need a string")
    for _, key in ipairs({ env.MSUF_ActiveProfile, "Inactive" }) do
        ok, reason = api.MSUF_ExportExternal(key)
        assert(ok == false and reason == "profile exceeds snapshot limits", "oversized external profile published: " .. key)
    end
    assert(encoded == 3, "oversized profile reached base64")
    assert(api.MSUF_EncodeCompactTableMSUF3({ kind = "bindings" }) == "MSUF3:encoded", "generic encoder contract changed")
    E.CompressString, E.EncodeBase64 = compress, encode
end

-- Reject before any active, new-profile or external import writes.
local before = H.Literal(env.MSUF_GlobalDB)
local db, active = env.MSUF_DB, env.MSUF_ActiveProfile
local invalid = "MSUF3:" .. E.EncodeBase64(truncated)
for _, entry in ipairs({
    function() return ns.PublicGlobals.MSUF_ImportFromString(invalid) end,
    function() return ns.PublicGlobals.MSUF_ImportIntoNewProfile("Rejected", invalid) end,
    function() return ns.PublicGlobals.MSUF_ImportExternal(invalid, "Rejected") end,
}) do
    local result, why = entry()
    assert(result == false and type(why) == "string", "import did not reject with a reason")
    assert(H.Literal(env.MSUF_GlobalDB) == before, "rejected import changed SavedVariables")
    assert(env.MSUF_DB == db and env.MSUF_ActiveProfile == active, "rejected import changed active profile")
end
assert(#C.UnexpectedErrors({ world = world, flavor = flavor }, {}) == 0, "codec reported a Lua error")
print("profile_decompression_smoke: " .. flavor .. " rejection, legacy formats, limits and atomic imports passed")
