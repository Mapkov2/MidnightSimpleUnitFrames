-- Build or read a temporary PUC Lua 5.1 archive of the exact source snapshot.
-- Each load reconstructs an independent chunk with its original debug source.
if arg and arg[1] == "--compile" and arg[0]:match("check_chunk_cache%.lua$") then
    local source = assert(io.open(arg[2], "rb"))
    local archive = assert(io.open(arg[3], "wb"))
    local slices = { "return {\n" }
    while true do
        local path = source:read("*l")
        if not path then break end
        local size = assert(tonumber(source:read("*l")))
        local bytes = assert(source:read(size))
        local chunk = loadstring(bytes, "@" .. path)
        -- Deliberately invalid fixture inputs continue through the native loader.
        if chunk then
            local binary = string.dump(chunk)
            local offset = assert(archive:seek())
            assert(archive:write(binary))
            -- A normal release archive fits both unsigned fields exactly in
            -- one Lua number. Avoid allocating one range table per source in
            -- each of the independent interpreter processes.
            if offset < 536870912 and #binary < 16777216 then
                local range = offset * 16777216 + #binary
                slices[#slices + 1] = ("[%q]=%.0f,\n"):format(path, range)
            else
                slices[#slices + 1] = ("[%q]={%d,%d},\n"):format(path, offset, #binary)
            end
        end
    end
    slices[#slices + 1] = "}\n"
    local index = assert(io.open(arg[4], "wb"))
    assert(index:write(string.dump(assert(loadstring(table.concat(slices), "@release-chunk-index")))))
    assert(index:close())
    assert(archive:close())
    assert(source:close())
    return
end

local directory = assert(os.getenv("MSUF_CHECK_CHUNKS"))
local archive = assert(io.open(directory .. "/chunks.bin", "rb"))
local slices = assert(loadfile(directory .. "/index.lua"))()
local nativeLoad, nativeDo = loadfile, dofile

local function CachedChunk(path)
    local slice = path and slices[path]
    if not slice and type(path) == "string" then
        local normalized = path:gsub("\\", "/")
        -- Manifest sources are fully qualified. Keep a UNC prefix intact
        -- when a caller joins an already-terminated checkout path.
        local prefix = normalized:sub(1, 2) == "//" and "//" or ""
        normalized = prefix .. normalized:sub(#prefix + 1):gsub("/+", "/")
        slice = slices[normalized]
    end
    if not slice then return nil end
    local offset, length
    if type(slice) == "number" then
        length = slice % 16777216
        offset = (slice - length) / 16777216
    else
        offset, length = slice[1], slice[2]
    end
    assert(archive:seek("set", offset))
    local bytes = assert(archive:read(length))
    return assert(loadstring(bytes, "@" .. path))
end

function loadfile(path)
    local chunk = CachedChunk(path)
    if chunk then return chunk end
    return nativeLoad(path)
end

function dofile(path)
    local chunk = CachedChunk(path)
    if chunk then return chunk() end
    return nativeDo(path)
end
