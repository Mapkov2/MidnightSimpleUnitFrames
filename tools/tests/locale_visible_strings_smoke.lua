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
local MENU = {
    -- Editor tiles, layer overview, preview bar and window
    "By health", "One color", "Incoming rez", "PvP flag", "Race", "Same on all frames", "Click: this frame follows All frames again.",
    "Click: this frame follows All frames again. Right-click: show it in All frames.",
    "Click: this frame follows All frames again. Right-click: Set in All frames or Copy to…", "Pick color", "Dwarf", "Battle", "Drinking",
    "Unit Texture Layers", "Unit Status", "Group Status", "Group Bars", "Group Auras", "Global Bars", "Suite DataTexts", "Suite Minimap",
    "Suite Nameplates", "Suite HUD", "Puts the selected part back to its default position.",
    "Puts this frame back to its default width and height.", "Custom preview background",
    "Choose a solid color. Changes are shown live in every preview.", "Drag to move", "Collapse", "Grid and snap", "Keep selected",
    "Sample icon", "Sample: %s", "Steps the preview through this icon's variants. Only the preview changes; no setting is saved.",
    "X/Y: Move & resize (top right)", "Shift-click to select multiple elements, then drag them together.",
    -- Color picker and text colors
    "%s (all frames)", "Default font color", "Cast text", "Bar outline", "Unified health bar", "Interrupt unavailable", "Player cast override",
    "Last channel tick", "Cast spell text", "Cast time text", "Cooldown warning", "Cooldown urgent", "Group health bar",
    "Dead / offline background", "Combat timer", "Combat enter", "Combat leave", "Health gradient - low", "Health gradient - middle",
    "Health gradient - high", "Friendly NPC", "Neutral NPC", "Enemy NPC", "Dead NPC", "Boss NPC", "Caster NPC", "Melee NPC", "Regular NPC",
    "Group font color", "Custom group name", "Choose a color relevant to this text.", "Edit the color used by this text.", "Health text colors",
    "Power text colors", "The same colors as the text settings named in the title.", "Text color mode",
    -- Combat icon choice
    "Thrown",
    -- Class resource, castbar and aura rows
    "Empowered background opacity (%)", "Text layer (0-30)", "Background opacity (%)", "Filled opacity (%)", "Empty opacity (%)",
    "Use player health text", "Show Ebon Might duration (Augmentation)", "Resource bar X", "Resource bar Y", "Bar icon position",
    "Bar icon size", "Bar icon spacing", "Aura bar texture", "Space around icons", "Stealable marker style", "Grey out missing auras",
    "Missing aura opacity", "Missing aura opacity (%)",
    "Draws a missing aura's icon without color so it reads at a glance. Turn this off to keep the spell's own colors and separate the two states by opacity or tint alone.",
    "How strongly the icon of a missing aura is drawn. Lower values keep the frame calm; the running aura always covers it completely either way.",
    "Tint opacity (%)",
    "Art for every unit's power bar. Leave on Same as bar texture to keep the bar art. Each unit frame can override this, and a detached Player power bar keeps its own texture.",
    "While External Defensives is shown and its Max is above 0, Buffs leaves out every aura Blizzard marks as an external defensive. With External Defensives off, those auras stay in Buffs.",
    "Icon scale (%)", "Icon effect", "Timer anchor", "Scale mode", "Mythic Raid frames only", "Raid frames only", "Party frames only",
    "Not None", "Not Custom Priority", "Not Fill bar", "Not Blizzard ring", "Not Use castbar position", "2D or 3D portrait",
    "Castbar border or box", "Circle / Diamond / Hex", "Bar / Round / Crystal", "Specific spec", "Custom spell",
    "Only Target and Focus frames support it.", "Colors follow this frame's effective health color scheme.",
    "Castbar text follows All frames until this text gets its own color.",
    "Turns off Own text style on every unit and group scope, so they all use All frames again.", "Priority Frames alignment shift", "Standard",
    "%d / sec",
    -- Search
    "Smart search", "Search examples", "Still indexing menu pages…", "Action", "MSUF menu",
}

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
