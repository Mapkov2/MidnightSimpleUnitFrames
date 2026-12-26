-- locale_visible_strings_smoke.lua <root>
-- Renamed or new visible texts keep an entry in every locale pack: a key without one shows English in that language.
-- Texts shown before the Options addon loads (Edit Mode, chat) also need theirs in the small Core pack.
local root = assert(arg[1], "usage: <root>")
local LOCALES = root .. "/MidnightSimpleUnitFrames/Locales/"
local PACKS = { "enUS", "enGB", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }
local CORE = {
    -- Edit Mode windows, bar and messages
    "Embedded power bar", "Copy size to…", "Same width as class resource", "Attach to class resource", "Open Castbar settings",
    "Open Aura Style settings", "Managed by its addon", "Edit Mode was closed by combat.", "Nothing to reset for this frame.",
    "Reset this part in its popup.", "This frame's position is locked.", "Tooltip - Frame", "Tooltip bounds", "Tooltip settings",
    "Reset the position of the selected frame,\nor of the part in the open popup. Size stays unchanged.",
    "Discard everything changed since Edit Mode was switched on,\noptions settings included, and leave Edit Mode.",
    "Attach all unit frames to the\nEssential Cooldown Manager.",
    "Left-click: pick a frame that all unit frames attach to.\nPicking one stops attaching them to the Cooldown Manager.",
    "Unit frames are attached to %s.\nLeft-click: pick another frame.\nRight-click: clear the anchor (back to the screen).",
    -- Profile messages in chat
    "That profile name is too long. Choose a shorter one.", "Copied '%s' to '%s'.", "Renamed '%s' to '%s'.",
}
local MENU = {}

local function Formats(text)
    local list = {}
    for format in text:gmatch("%%[sd]") do list[#list + 1] = format end
    return table.concat(list)
end
local missing = {}
local function Check(where, pack, keys)
    for _, key in ipairs(keys) do
        local text = pack[key]
        if type(text) ~= "string" or text == "" then missing[#missing + 1] = where .. ": " .. key
        else assert(Formats(text) == Formats(key), where .. ": format fields differ for " .. key) end
    end
end

for _, name in ipairs(PACKS) do
    local private = {}
    MSUF_NS = { LOCALE = name, L = {} }
    assert(loadfile(LOCALES .. name .. ".lua"))("MidnightSimpleUnitFrames_Options", private)
    local pack = {}
    private.clientLocaleLoader(pack)
    Check(name, pack, CORE)
    Check(name, pack, MENU)
end

local loaders, core = {}, { L = {} }
core.RegisterLocaleLoader = function(name, loader) loaders[name] = loader end
assert(loadfile(LOCALES .. "MSUF_CoreLocales.lua"))("MidnightSimpleUnitFrames", core)
for _, name in ipairs(PACKS) do
    if name ~= "enUS" and name ~= "enGB" then
        core.L = {}
        loaders[name]()
        Check("Core pack " .. name, core.L, CORE)
    end
end
assert(#missing == 0, #missing .. " texts without a translation:\n" .. table.concat(missing, "\n"))
print("locale_visible_strings_smoke: " .. #CORE + #MENU .. " texts in " .. #PACKS .. " packs")
