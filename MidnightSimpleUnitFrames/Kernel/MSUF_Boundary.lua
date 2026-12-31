local _, MSUF = ...

-- Explicit validation failures may be reported without raising. Runtime
-- exceptions use the client's normal Lua error path at their original call.
local function ReportError(label, err)
    _G.geterrorhandler()("MSUF " .. tostring(label) .. ": " .. tostring(err))
    return true
end

MSUF.ReportError = ReportError
MSUF.ExportPublic("MSUF_ReportError", ReportError)

-- A foreign callback that raised stays quarantined: failed is set before the
-- call and cleared only once it returned (to false, never nil, so a warm call
-- allocates nothing). Returns true and the callback's two results, or false
-- for a quarantined state.
local function CallQuarantined(state, callback, ...)
    if state.failed then return false end
    state.failed = true
    local result, detail = callback(...)
    state.failed = false
    return true, result, detail
end

MSUF.CallQuarantined = CallQuarantined

-- One turn per item of an independent fan-out: the client's
-- secureexecuterange calls fn(key, value, ...) for each pair of list and hands
-- a raise to the error handler before the next pair. A harness without it, or
-- with a stand-in that is not a function, walks the same pairs in one turn.
local function RunEachInOneTurn(list, fn, ...)
    for key, value in next, list do fn(key, value, ...) end
end

MSUF.RunEach = type(secureexecuterange) == "function" and secureexecuterange or RunEachInOneTurn

-- Profile payload checks. Native C_EncodingUtil raises on bytes it cannot
-- read, so profile bytes are checked in Lua first and only bytes that pass
-- reach native: a garbled, truncated or hostile paste ends as the import
-- message. Both checks return the index of the last byte native may read,
-- or nil; they never raise and never build the output. Loading them reads no
-- global, so every harness that loads this file by path still can.
local POW2 = {}
for exponent = 0, 32 do POW2[exponent] = 2 ^ exponent end

-- RFC 1951 3.2.5: base values and extra bits of lengths 257-285 and distances 0-29.
local LENGTH_BASE = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131,
    163, 195, 227, 258 }
local LENGTH_EXTRA = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
local DIST_BASE = { 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049,
    3073, 4097, 6145, 8193, 12289, 16385, 24577 }
local DIST_EXTRA = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
local CODE_LENGTH_ORDER = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }
local END_OF_BLOCK = 256
-- 29 length and 30 distance codes: the fixed code's 286, 287, 30 and 31 are invalid when read.
local LENGTH_CODES, DISTANCE_CODES = #LENGTH_BASE, #DIST_BASE
local LITERAL_CODES = END_OF_BLOCK + 1 + LENGTH_CODES
local REPEAT_PREVIOUS, REPEAT_ZERO, REPEAT_ZERO_LONG = 16, 17, 18
local BLOCK_STORED, BLOCK_FIXED, BLOCK_DYNAMIC = 0, 1, 2
-- Codes up to this long resolve in one table lookup. A table costs at most
-- 2^ROOT_BITS writes, so the worst paste, 192 KiB of dynamic blocks that each
-- build a full 286-symbol table and end, costs about a second of CPU.
local ROOT_BITS = 9
local LONG_CODE = -1

-- REVERSED[v] is the ROOT_BITS-bit value v with its bits in reverse order.
-- The first check builds it (512 entries), so loading this file adds nothing
-- to the startup budget.
local REVERSED
local function BuildReversed()
    REVERSED = { [0] = 0 }
    for value = 1, POW2[ROOT_BITS] - 1 do
        REVERSED[value] = REVERSED[(value - value % 2) / 2] / 2 + value % 2 * POW2[ROOT_BITS - 1]
    end
end
-- A code of up to ROOT_BITS bits as the stream sends it, first bit lowest.
local function Reverse(value, bits)
    return REVERSED[value * POW2[ROOT_BITS - bits]]
end

-- A canonical Huffman code (RFC 1951 3.2.2) from the nonzero lengths
-- lens[first..last] of the ascending symbols syms[i] - base, with zlib's
-- acceptance rules: an over-subscribed set fails; an incomplete one fails
-- unless loose and it is one symbol of length 1; no symbol at all is an empty
-- code that fails only when read. Entries: symbol * 16 + length, or LONG_CODE
-- for the root prefix of a longer code, which ReadLong walks bit by bit.
local function BuildCode(syms, lens, first, last, base, loose)
    local count, maxBits = { [0] = 0 }, 0
    for bits = 1, 15 do count[bits] = 0 end
    for i = first, last do
        local bits = lens[i]
        count[bits] = count[bits] + 1
        if bits > maxBits then maxBits = bits end
    end
    local rootBits = maxBits < ROOT_BITS and maxBits or ROOT_BITS
    local code = { size = POW2[rootBits], rootBits = rootBits, maxBits = maxBits, count = count, sorted = {} }
    if maxBits == 0 then return code end
    local left = 1
    for bits = 1, 15 do
        left = left * 2 - count[bits]
        if left < 0 then return nil end
    end
    if left > 0 and not (loose and maxBits == 1) then return nil end
    local nextCode, offset, value = {}, { [1] = 0 }, 0
    for bits = 1, maxBits do
        value = (value + count[bits - 1]) * 2
        nextCode[bits] = value
        if bits > 1 then offset[bits] = offset[bits - 1] + count[bits - 1] end
    end
    local sorted = code.sorted
    for i = first, last do
        local bits, symbol = lens[i], syms[i] - base
        local codeValue = nextCode[bits]
        nextCode[bits] = codeValue + 1
        sorted[offset[bits]] = symbol
        offset[bits] = offset[bits] + 1
        if bits <= rootBits then
            for slot = Reverse(codeValue, bits), code.size - 1, POW2[bits] do code[slot] = symbol * 16 + bits end
        else
            local tail = POW2[bits - rootBits]
            code[Reverse((codeValue - codeValue % tail) / tail, rootBits)] = LONG_CODE
        end
    end
    return code
end

local fixedLiteral, fixedDistance
local function FixedCodes()
    if not fixedLiteral then
        local syms, lens = {}, {}
        for symbol = 0, 287 do
            local bits = 8
            if symbol >= 144 and symbol <= 255 then
                bits = 9
            elseif symbol >= 256 and symbol <= 279 then
                bits = 7
            end
            syms[symbol + 1], lens[symbol + 1] = symbol, bits
        end
        fixedLiteral = BuildCode(syms, lens, 1, 288, 0, false)
        -- 32 five-bit codes as in zlib; 30 and 31 are invalid when read.
        for i = 1, 32 do lens[i] = 5 end
        fixedDistance = BuildCode(syms, lens, 1, 32, 0, false)
    end
    return fixedLiteral, fixedDistance
end

-- The literal/length and distance codes of a dynamic block header, read
-- through the stream's Bits and Read (RFC 1951 3.2.7), or nil.
local function DynamicCodes(Bits, Read)
    local hlit, hdist, hclen = Bits(5), Bits(5), Bits(4)
    if not (hlit and hdist and hclen) then return nil end
    hlit, hdist = hlit + 257, hdist + 1
    if hlit > LITERAL_CODES or hdist > DISTANCE_CODES then return nil end
    local order = {}
    for i = 1, hclen + 4 do
        local bits = Bits(3)
        if not bits then return nil end
        order[CODE_LENGTH_ORDER[i]] = bits
    end
    local syms, lens, n = {}, {}, 0
    for symbol = 0, 18 do
        local bits = order[symbol]
        if bits and bits > 0 then
            n = n + 1
            syms[n], lens[n] = symbol, bits
        end
    end
    local lengthCode = BuildCode(syms, lens, 1, n, 0, false)
    if not lengthCode then return nil end
    local total, index, previous, hasEnd = hlit + hdist, 0, 0, false
    syms, lens, n = {}, {}, 0
    while index < total do
        local symbol = Read(lengthCode)
        if not symbol then return nil end
        local bits, run = symbol, 1
        if symbol == REPEAT_PREVIOUS then
            if index == 0 then return nil end
            bits, run = previous, Bits(2)
            run = run and run + 3
        elseif symbol == REPEAT_ZERO then
            bits, run = 0, Bits(3)
            run = run and run + 3
        elseif symbol == REPEAT_ZERO_LONG then
            bits, run = 0, Bits(7)
            run = run and run + 11
        end
        if not run or index + run > total then return nil end
        if bits > 0 then
            for at = index, index + run - 1 do
                n = n + 1
                syms[n], lens[n] = at, bits
                if at == END_OF_BLOCK then hasEnd = true end
            end
        end
        previous, index = bits, index + run
    end
    if not hasEnd then return nil end
    local split = n + 1
    for i = 1, n do
        if syms[i] >= hlit then
            split = i
            break
        end
    end
    local literal = BuildCode(syms, lens, 1, split - 1, 0, true)
    local distance = literal and BuildCode(syms, lens, split, n, hlit, true)
    if not distance then return nil end
    return literal, distance
end

local function ReadLongBits(code, buffer, have)
    local count, rest = code.count, buffer
    local value, firstCode, index = 0, 0, 0
    for bits = 1, code.maxBits do
        local bit = rest % 2
        rest = (rest - bit) / 2
        value = value + bit
        local n = count[bits]
        if value - n < firstCode then
            if bits > have then return nil end
            return code.sorted[index + value - firstCode], rest, have - bits
        end
        index = index + n
        firstCode = (firstCode + n) * 2
        value = value * 2
    end
end

-- One compressed block up to its end-of-block code; true + updated stream
-- state when valid. Inner bit-stream operations stay in local registers to
-- avoid millions of closure calls when validating large saved profiles.
local function InflateBlock(s, length, cap, literal, distance, buf, avail, pos, emitted)
    local byte = string.byte
    local litSize, distSize = literal.size, distance.size
    local pow2 = POW2
    local lenExtra, lenBase = LENGTH_EXTRA, LENGTH_BASE
    local distExtra, distBase = DIST_EXTRA, DIST_BASE
    while true do
        if avail < 15 then
            while avail <= 32 and pos <= length do
                buf = buf + byte(s, pos) * pow2[avail]
                pos = pos + 1
                avail = avail + 8
            end
        end
        local entry = literal[buf % litSize]
        local symbol
        if entry == nil then return false end
        if entry == LONG_CODE then
            symbol, buf, avail = ReadLongBits(literal, buf, avail)
            if not symbol then return false end
        else
            local bits = entry % 16
            if bits > avail then return false end
            local p = pow2[bits]
            buf = (buf - buf % p) / p
            avail = avail - bits
            symbol = (entry - bits) / 16
        end
        if symbol < END_OF_BLOCK then
            emitted = emitted + 1
        elseif symbol == END_OF_BLOCK then
            return true, buf, avail, pos, emitted
        else
            local index = symbol - END_OF_BLOCK
            if index > LENGTH_CODES then return false end
            local extraBits = lenExtra[index]
            local run = lenBase[index]
            if extraBits > 0 then
                if avail < extraBits then
                    while avail <= 32 and pos <= length do
                        buf = buf + byte(s, pos) * pow2[avail]
                        pos = pos + 1
                        avail = avail + 8
                    end
                    if avail < extraBits then return false end
                end
                local p = pow2[extraBits]
                local extra = buf % p
                buf = (buf - extra) / p
                avail = avail - extraBits
                run = run + extra
            end
            if avail < 15 then
                while avail <= 32 and pos <= length do
                    buf = buf + byte(s, pos) * pow2[avail]
                    pos = pos + 1
                    avail = avail + 8
                end
            end
            local dEntry = distance[buf % distSize]
            local code
            if dEntry == nil then return false end
            if dEntry == LONG_CODE then
                code, buf, avail = ReadLongBits(distance, buf, avail)
                if not code then return false end
            else
                local bits = dEntry % 16
                if bits > avail then return false end
                local p = pow2[bits]
                buf = (buf - buf % p) / p
                avail = avail - bits
                code = (dEntry - bits) / 16
            end
            if code >= DISTANCE_CODES then return false end
            local dIdx = code + 1
            local dExtraBits = distExtra[dIdx]
            local back = distBase[dIdx]
            if dExtraBits > 0 then
                if avail < dExtraBits then
                    while avail <= 32 and pos <= length do
                        buf = buf + byte(s, pos) * pow2[avail]
                        pos = pos + 1
                        avail = avail + 8
                    end
                    if avail < dExtraBits then return false end
                end
                local p = pow2[dExtraBits]
                local extra = buf % p
                buf = (buf - extra) / p
                avail = avail - dExtraBits
                back = back + extra
            end
            if back > emitted then return false end
            emitted = emitted + run
        end
        if emitted > cap then return false end
    end
end

-- A raw DEFLATE stream (RFC 1951) walked with zlib's acceptance rules, counting
-- its output instead of building it: no memory grows with the stream. Returns
-- the index of the stream's last byte, or nil for a stream zlib rejects or one
-- that would inflate to more than cap bytes.
local function InflateCheck(s, cap)
    if not REVERSED then BuildReversed() end
    local byte = string.byte
    local length, position = #s, 1
    local buffer, have, out = 0, 0, 0

    local function Fill() -- whole bytes up to 40 bits; the buffer stays an exact double
        while have <= 32 and position <= length do
            buffer = buffer + byte(s, position) * POW2[have]
            position = position + 1
            have = have + 8
        end
    end
    local function Bits(count)
        if have < count then
            Fill()
            if have < count then return nil end
        end
        local value = buffer % POW2[count]
        buffer = (buffer - value) / POW2[count]
        have = have - count
        return value
    end
    local function Read(code)
        if have < 15 then Fill() end
        local entry = code[buffer % code.size]
        if entry == nil then return nil end
        if entry == LONG_CODE then
            local symbol, nextBuf, nextHave = ReadLongBits(code, buffer, have)
            if not symbol then return nil end
            buffer, have = nextBuf, nextHave
            return symbol
        end
        local bits = entry % 16
        if bits > have then return nil end
        buffer = (buffer - buffer % POW2[bits]) / POW2[bits]
        have = have - bits
        return (entry - bits) / 16
    end

    local final
    repeat
        final = Bits(1)
        local kind = Bits(2)
        if not kind then return nil end
        if kind == BLOCK_STORED then
            -- Drop to the byte boundary; whole bytes still buffered go back.
            Bits(have % 8)
            position = position - have / 8
            buffer, have = 0, 0
            if position + 3 > length then return nil end
            local a, b, c, d = byte(s, position, position + 3)
            local size = a + b * 256
            if size + c + d * 256 ~= 65535 then return nil end
            position = position + 4 + size
            out = out + size
            if position - 1 > length or out > cap then return nil end
        elseif kind == BLOCK_FIXED or kind == BLOCK_DYNAMIC then
            local literal, distance
            if kind == BLOCK_FIXED then
                literal, distance = FixedCodes()
            else
                literal, distance = DynamicCodes(Bits, Read)
                if not literal then return nil end
            end
            local ok
            ok, buffer, have, position, out = InflateBlock(s, length, cap, literal, distance, buffer, have, position, out)
            if not ok then return nil end
        else
            return nil
        end
    until final == 1
    return position - 1 - (have - have % 8) / 8
end

-- Check one complete CBOR item before native reads it. Wago can encode Lua
-- strings as CBOR text, while C_EncodingUtil writes byte strings. Both carry
-- the same byte count. Change only the text heads visited by the parser,
-- keeping the original payload for native exports.
local MAJOR_BYTES, MAJOR_TEXT, MAJOR_ARRAY, MAJOR_MAP, MAJOR_TAG, MAJOR_SIMPLE = 2, 3, 4, 5, 6, 7
local ARGUMENT_BYTES = { [24] = 1, [25] = 2, [26] = 4, [27] = 8 }
local SIMPLE_VALUES = { [20] = true, [21] = true, [22] = true, [25] = true, [26] = true, [27] = true }

local function CheckedNativeCBOR(s, limits)
    if #s > limits.decodedBytes then return nil end
    local byte = string.byte
    local length, position, nodes, depth = #s, 1, 0, 0
    local maxNodes, maxDepth = limits.nodes, limits.depth
    local argBytes, simpleVals = ARGUMENT_BYTES, SIMPLE_VALUES
    local remaining, inMap = {}, {} -- per open container: items still to read; a map's alternate key and value
    local parts, start = nil, 1
    while true do
        if position > length then return nil end
        local head = byte(s, position)
        position = position + 1
        local info = head % 32
        local major = (head - info) / 32
        nodes = nodes + 1
        if nodes > maxNodes or major == MAJOR_TAG then return nil end
        if major == MAJOR_TEXT then
            parts = parts or {}
            parts[#parts + 1] = s:sub(start, position - 2)
            parts[#parts + 1] = string.char(MAJOR_BYTES * 32 + info)
            start, major = position, MAJOR_BYTES
        end
        if depth > 0 then
            local left = remaining[depth]
            if inMap[depth] and left % 2 == 0 and major > MAJOR_BYTES then return nil end
            remaining[depth] = left - 1
        end
        local argument = info
        if info > 23 then
            local width = argBytes[info]
            if not width or position + width - 1 > length then return nil end
            argument = 0
            for at = position, position + width - 1 do argument = argument * 256 + byte(s, at) end
            position = position + width
        end
        if major == MAJOR_SIMPLE then
            if not simpleVals[info] then return nil end
        elseif major == MAJOR_BYTES then
            if argument > length - position + 1 then return nil end
            position = position + argument
        elseif major == MAJOR_ARRAY or major == MAJOR_MAP then
            local items = major == MAJOR_MAP and argument * 2 or argument
            if items > length - position + 1 then return nil end
            if items > 0 then
                depth = depth + 1
                if depth > maxDepth then return nil end
                remaining[depth], inMap[depth] = items, major == MAJOR_MAP
            end
        end
        while depth > 0 and remaining[depth] == 0 do depth = depth - 1 end
        if depth == 0 then
            if position ~= length + 1 then return nil end
            if not parts then return s end
            parts[#parts + 1] = s:sub(start)
            return table.concat(parts)
        end
    end
end

-- Only a payload that is exactly one checked item reaches native, so a wrong
-- candidate of the legacy MSUF2 chain stays nil instead of becoming the table
-- of its first few bytes. The emulator's reader (tools/tests/
-- encoding_util_emulator.lua) also refuses bytes after the item; the client's
-- reader is not verified.
local function TryDeserializeNativeCBOR(encoding, payload)
    if type(payload) ~= "string" then return nil end
    payload = CheckedNativeCBOR(payload, MSUF.ProfileIOImportLimits)
    if not payload then return nil end
    local value = encoding.DeserializeCBOR(payload)
    return type(value) == "table" and value or nil
end

-- Native reads the checked stream up to its end, as zlib does, so junk pasted
-- after an export does not decide the result. A client without native inflate
-- keeps the legacy fallbacks (nil here).
local function TryDecompressNativeProfile(encoding, blob, method)
    local inflate = encoding.DecompressString
    if not inflate then return nil end
    local stop = InflateCheck(blob, MSUF.ProfileIOImportLimits.decodedBytes)
    if not stop then return nil end
    if stop < #blob then blob = blob:sub(1, stop) end
    local payload = inflate(blob, method)
    return type(payload) == "string" and payload or nil
end

function MSUF.IsValidProfileCBOR(payload)
    return type(payload) == "string" and CheckedNativeCBOR(payload, MSUF.ProfileIOImportLimits) ~= nil
end

MSUF.TryDeserializeNativeCBOR = TryDeserializeNativeCBOR
MSUF.TryDecompressNativeProfile = TryDecompressNativeProfile
