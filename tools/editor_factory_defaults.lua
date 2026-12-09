-- The offline editor generator asks Core for factory scalars using the same codec as the corpus gate.
local root, client = ...
local corpus = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local world = corpus.NewWorld(root, client, "Editor-Realm")
local factory = assert(world.core.MSUF_CreateFactoryDefaultProfile(), "could not read " .. client .. " factory")
local function Encode(value)
    if type(value) == "boolean" then return value and "t" or "f" end
    if type(value) == "number" then return "n" .. ("%.17g"):format(value) end
    if type(value) == "string" then
        assert(not value:find("[%c]"), "unsupported control character in factory string")
        return "s" .. value
    end
end
for path in io.lines() do
    local value = factory
    for part in path:gmatch("[^.]+") do
        if type(value) ~= "table" then value = nil break end
        value = rawget(value, tonumber(part) or part)
    end
    local encoded = Encode(value)
    if encoded then print(path .. "\t" .. encoded) end
end
