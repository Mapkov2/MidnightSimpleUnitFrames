-- locale_visible_strings_smoke.lua <root>
-- Renamed or new visible texts keep an entry in every locale pack: a key without one shows English in that language.
-- Texts shown before the Options addon loads (Edit Mode, chat) also need theirs in the small Core pack.
-- tools/test_module_manifest.py turns red when the code no longer holds a text of CORE or MENU.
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
    "Import warning: missing texture file '%s' in %s. Add the file and restart WoW, or choose another texture.",
    -- Slash commands, recovery, frame switches and size copies
    "Absorb bars are on.", "Absorb bars are off.", "Unit Frames are off. A reload unloads them completely.", "Unit Frames start after a reload.",
    "Group Frames are off. A reload unloads them completely.", "Group Frames start after a reload.", "Turning a unit frame on or off",
    "This puts back all your profiles from before MSUF 7.0; every later change and profile is lost.",
    "This deletes every MSUF profile and setting on this account.", "This deletes every profile backup for good.",
    "This deletes the profile backup '%s' for good.", "Reset group position", "Copied group size",
}
local MENU = {
    "All frames share this font. SharedMedia fonts appear here too. For your own fonts, run local_media.py from the MSUF GitHub page, extract MSUF_LocalMedia into Interface/AddOns and restart WoW.",
    "Manual image paths are not checked. Clear the path to use the bar texture. For checked images, use local_media.py from the MSUF GitHub page and select MSUF Local under Texture.",
    "Path",
    "Paste a path under Interface/AddOns. Press Enter to apply or Esc to cancel. MSUF cannot check the file.",
    "Choose Path to use your own image under Interface/AddOns. Restart WoW after adding files. For file checks, use local_media.py from the MSUF GitHub page.",
    "At its default position, Blizzard's pet frame is attached to Blizzard's player frame, so both native frames stay active. To hide Blizzard's player frame, move the pet frame in Blizzard Edit Mode and reload the UI.",
    -- Editor tiles, layer overview, preview bar and window
    "By health", "One color", "Incoming rez", "PvP flag", "Race", "Same on all frames", "Click: this frame follows All frames again.",
    "Click: this frame follows All frames again. Right-click: show it in All frames.",
    "Click: this frame follows All frames again. Right-click: Set in All frames or Copy to…", "Pick color", "Dwarf", "Battle", "Drinking",
    "Unit Texture Layers", "Unit Status", "Group Status", "Group Bars", "Group Auras", "Global Bars", "Suite DataTexts", "Suite Minimap",
    "Suite Nameplates", "Suite HUD", "Puts the selected part back to its default position.",
    "Puts this frame back to its default width and height.", "Custom preview background",
    "Choose a solid color. Changes are shown live in every preview.", "Drag to move", "Collapse", "Grid and snap", "Keep selected",
    "Sample icon", "Sample: %s", "Steps the preview through this icon's variants. Only the preview changes; no setting is saved.",
    "X/Y: Move & resize (top right)",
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
    "Empowered background opacity (%)", "Text layer (1-30)", "Background opacity (%)", "Filled opacity (%)", "Empty opacity (%)",
    "Use player health text", "Show Ebon Might duration (Augmentation)", "Resource bar X", "Resource bar Y", "Bar icon position",
    "Orders the class resource bar and pips. Their numbers and rune times use Text layer (1-30) instead.",
    "Orders Class Resource numeric text and Rune times independently from the Class Resource bar and Player Power text.",
    "Orders the Player Power text, including the Ebon Might time. The visible Essence count belongs to Class Resource text.",
    "Bar icon size", "Bar icon spacing", "Aura bar texture", "Space around icons", "Stealable marker style", "Grey out missing auras",
    "Missing aura opacity", "Missing aura opacity (%)",
    "Pandemic window", "Full-frame effect",
    "Highlights the DoT icon when you can refresh the effect without losing any remaining duration.",
    "Shows the effect only while at least one tracked DoT is in its Pandemic window. Multiple DoTs can make the effect stronger.",
    "Draws a missing aura's icon without color so it reads at a glance. Turn this off to keep the spell's own colors and separate the two states by opacity or tint alone.",
    "How strongly the icon of a missing aura is drawn. Lower values keep the frame calm; the running aura always covers it completely either way.",
    "Tint opacity (%)",
    "Art for every unit's power bar. Leave on Same as bar texture to keep the bar art. Each unit frame can override this, and a detached Player power bar keeps its own texture.",
    "While External Defensives is shown and its Max is above 0, Buffs leaves out every aura Blizzard marks as an external defensive. With External Defensives off, those auras stay in Buffs.",
    "Icon scale (%)", "Icon effect", "Timer anchor", "Scale mode", "Mythic Raid frames only", "Raid frames only", "Party frames only",
    "Not None", "Not Custom Priority", "Not Fill bar", "Not Blizzard ring", "Not Use castbar position", "2D or 3D portrait",
    "Circle / Diamond / Hex", "Bar / Round / Crystal", "Specific spec", "Custom spell",
    "Only Target and Focus frames support it.", "Colors follow this frame's effective health color scheme.",
    "Castbar text follows All frames until this text gets its own color.",
    "Turns off Own text style on every unit and group scope, so they all use All frames again.", "Priority Frames alignment shift", "Standard",
    "%d / sec",
    -- Icon Skins
    "Resets the default icon skin, icon shape, border and shadow, and sets every row of Where it applies back to Same as default skin.",
    -- Search
    "Smart search", "Search examples", "Where is HP?", "Still indexing menu pages…", "Action", "MSUF menu",
    -- Unit frame home cards and their sections
    "Set up", "Show as", "Show only", "Never show", "Hide when", "On and off", "Size and place", "Place and size", "Rows and place",
    "Rows and growth", "Glow effect", "Icon look", "Own size", "More parts", "All auras", "Background and opacity", "Color and opacity",
    "Use opposite fill direction", "Arcane Surge (Mage)", "Ignore Pain (Warrior)", "Ignore Pain and Arcane bar", "Detached: hide when",
    "Detached: shape and place", "Detached: text", "Dragon artwork", "Example", "an example effect", "Focus interrupt icon",
    "Mouseover and fade", "Shape and texture", "Test mode", "Textures and look", "Length and format", "Picture", "Zoom and rotation",
    "Bars: color and outline", "Bars: shape and icon", "Border around the group", "Highlight the health bar", "Scale and overrides",
    "Show and hide", "Spacing and offset", "Strip behind the name", "Where it shows", "When it shows", "What it shows", "How they look",
    "On and place", "On the bar", "On the icon", "Other bars", "Other settings", "Positions",
    "Format and color", "Scale by raid size", "Show for roles", "Corner icons", "Detached bar",
    "Pet happiness", "Pet target", "Pets", "Battle start", "Feign death", "Group countdown", "Combo points", "Class order", "3D and zoom",
    "Bar look and textures", "Dispel and purge", "Which buffs", "Which debuffs", "Gloss, border, opacity", "Alt mana, extra health, marks",
    "Defensive buffs, custom lists", "Icon, spell name, time, target", "Your own artwork", "%d spell", "%d spells", "Absorbs and effects",
    "Bar effects", "Border and shadow", "Border and shape", "Fill and motion", "Health text slots", "Power text slots", "Interrupt ready",
    "Interrupt ready on", "Latency", "Name length", "Rounded corners", "Size and stacks", "Cooldown colors", "Fade", "All the same",
    -- Editor tools, lists and tips
    "Click: fold or open this section", "Shift-click: fold or open all sections", "Show only parts that are on", "Higher numbers draw on top.",
    "None of these colors is in use with the current settings.", "Shared health colors in All frames", "Dark tone in All frames",
    "Unit Frames and Group Frames", "Resets the own bar and text values of all unit frames and group frames to All frames.", "Set in All frames",
    "Promotes this value to All frames for all frames that follow defaults. Press Undo to revert.", "Friendly boss", "All groups",
    "Reset %s to defaults?\n\nThe other groups stay unchanged.",
    "Resets every group (Party, Raid, Mythic Raid, Priority) after you confirm and keeps your Priority pins.",
    "Hover an MSUF group frame and press this key to pin or unpin that player.",
    "No manual pins yet. In a group, hover an MSUF group frame and press the hotkey.", "No spells in this list. Add one above.",
    "No spells in this list. Add one in the full list editor.", "No blocked enemy debuffs. Add an exact SpellID above.",
    "Presets, live scan, search and ordering for this list.", "This item applies no aura to track.", "This list is full.",
    "Already in this list.", "No spell found for this ID, link or name.",
    "Drag this row to a new position. Reordering activates Custom Priority.", "Enter a valid buff Spell ID, link, or name.",
    "No spell-indicator spec selected.", "Buff already exists; selected existing icon.", "Custom buff limit reached.",
    "Copy detached power bar to…", "Reset detached power bar", "Reset…", "Reset profile…", "Set Anchor", "Pick Anchor", "Set Group Anchor",
    "Pick Group Anchor", "Set Unit Anchor", "All copy categories selected", "Copy categories cleared", "Focus interrupt tracker color",
    "Focus interrupt tracker colors", "Focus interrupt tracker text", "Focus interrupt tracker text follows All frames.",
    "Castbar font style follows All frames.", "Combat Timer text follows All frames.", "Combat Enter/Leave text follows All frames.",
    "Font style and color follow this group's text settings.",
    "Font style follows this frame's text settings; each indicator can have its own color.", "Loss color for the selected Bars scope.",
    "Outline color for the selected Bars scope.", "Shared by all Aura scopes.", "Custom color gives every name one color.",
    "Colors names of non-player units. NPC / Reaction uses hostile, neutral and friendly colors; Class color uses the NPC's class and falls back to reaction.",
    "Extra health text", "Alt mana text", "Click to hide this preview layer.", "Click to show this preview layer.",
    "Turn off to inspect the frame without mover outlines. The selected element can still be nudged with arrow keys.",
    "Guides are hidden. Turn this back on to see drag handles and selected borders.", "Shift-click clears solo layer",
    "Use the buttons or Ctrl + mouse wheel to zoom.", "Drag empty preview space to move the canvas. Fit recenters it.",
    "Fit shows the complete preview; 1:1 shows its configured pixel size.", "Real size", "Unhappy - 75% damage", "Content - 100% damage",
    "Happy - 125% damage", "More options", "Color & Brightness", "No colors here yet.", "Close the minimized MSUF menu.", "Expand Preview",
    "Name text color", "Layout editing lives on the Unit Frames and Group Frames pages.", "Group frame colors", "Window outline", "UI Suite",
    "Minimap, action bars, damage meter and skin colors.", "Suite modules and their shared skin palette.",
    "Cast states, feedback, text, border and background.", "Power and Class Resource colors.",
    "HP, name and power text share Font Coloring and remain editable here.",
    -- Looks, profiles, swing timer and setup
    "Player, Target, Focus, Party and the rest match. Size and position stay.",
    "Party, Raid, Mythic raid and Priority match. Size, position and font stay.", "textures, colors, text, castbar, for all frames",
    "textures, colors, text, shared with your unit frames", "‹ Looks", "Sample frames. Click one to edit.", "Current look",
    "Unit Frames are off", "Unit Frames are off. A reload unloads them completely. Reload now?", "Unit Frames start after a reload. Reload now?",
    "Group Frames are off", "Group Frames are off. A reload unloads them completely. Reload now?",
    "Group Frames start after a reload. Reload now?", "None of their code runs, so they cost nothing. Blizzard's frames are shown.",
    "The profile reset",
    "Reset profile '%s' to defaults?\n\nThis resets the entire selected profile to the current MSUF factory defaults. Every menu in that profile will be affected. This cannot be undone.",
    "MSUF Suite is not available", "Select at least one unit frame.", "Enter a name for the new profile first.",
    "Full MSUF + Suite imports create a new profile. Enter a name and import again.", "Install MSUF Suite to import this profile.",
    "Install MSUF Suite to import this module.", "Accept: %s", "Keep: %s", "Overridden settings",
    "Copy the shared modules of \"%s\" to the other profiles in its sync groups?\n\nTheir settings for these modules are replaced. Excluded settings and variant values are kept.",
    "Once per session it sends the MSUF version, which frames and features are on, the player and target frame sizes, the profile count and the scale, but no names, chat or positions.",
    "On: aura tooltips name who applied the aura, colored by reaction or class, through the game's own 12.1.5 option, and MSUF re-enables it after every login. Off (default): MSUF never touches the game option, so other addons or a manual console setting keep control; turning this switch off clears the option once.",
    "Whole bar", "Bar and time", "Only the number", "Clean Modern", "Class Style", "Style, size, place", "The bar", "Between two swings",
    "Off-hand lane", "Fills up", "Drains", "Or only in combat", "Texture, color, direction", "Texture, color, opacity", "Color, thickness",
    "Font, size, place", "Next-swing attacks", "Heroic Strike, Cleave …",
    "The title shows the queued attack in the cue color. Leave its text empty to use the spell name.",
    "Turn this off to use the same cue color for every queued attack.", "Turns gray", "Right to left", "Bottom to top", "Top to bottom",
    "The name uses the same font and color as the time.",
    "Replaces all built-in swing bars while enabled. Turning it off restores their previous visibility.", "Damage done", "Damage per second",
    "Healing done", "Healing per second", "Damage taken", "Avoidable damage taken", "Enemy damage taken", "This change",
    "Player Blizzard castbar", "Pick custom anchor", "Reset class resource colors",
    -- Search help questions and answers
    "How do I unlock or move frames?", "How do I undo a change?", "How do I change the breath, fatigue, or other timer bars?",
    "Boss frames normally appear only during boss encounters. Enable Boss in Frames > Unit Frames and use Move & resize (Edit Mode, top right) to test or position them outside combat.",
    "Click Move & resize (Edit Mode, top right), select a frame, and drag it. Use Frames > Unit Frames > Whole frame > Position only for exact anchor and X/Y fine-tuning.",
    "Use Frames > Unit Frames for per-unit castbars and Frames > Unit Frames > All frames > Castbar for shared textures, fill direction, ticks, and interrupt options.",
    "Open Frames > Unit Frames > All frames. Texture, Bar color (gradient), and Border and shape control shared bar styling, or customize per frame in Unit Frames.",
    "Shared absorb and heal prediction settings live in Frames > Unit Frames > All frames > Absorbs and effects. For Party or Raid frames, open Frames > Group Frames.",
    "Use Undo and Redo in the strip under every page. Shift-click Undo, or click Undo all, to take back every change made since you last reloaded or switched profiles.",
    "Open Frames > Unit Frames > Player > Castbar > Timer bars. Breath, Fatigue, Feign death, Battle start, and Group countdown each have their own part with size, texture, label, and a switch to hide Blizzard's bar.",
    "Opens: Dashboard (use Move & resize, top right, to move frames)", "Undo and Redo sit under every page",
    "Opens: Frames > Unit Frames > All frames > Castbar", "Opens: Frames > Unit Frames > All frames > Texture",
    "Opens: Frames > Unit Frames > All frames > Absorbs and effects", "Opens: Frames > Unit Frames > Player > Castbar > Timer bars > Breath",
}
-- The menu builds these from another label ("Show ...", "Reset " .. page), so no code string holds them.
local BUILT = { "On enemy nameplates (MSUF Suite)", "Group number", "Eating / drinking text", "Incoming pet heals", "Reset Priority frames" }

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
    if name == "enUS" or name == "enGB" then
        local writes = 0
        -- Keep the proxy empty so repeated writes still reach __newindex.
        private.clientLocaleLoader(setmetatable({}, {
            __index = pack,
            __newindex = function(_, key, value)
                if key == "Embedded power bar" then writes = writes + 1 end
                pack[key] = value
            end,
        }))
        assert(writes == 1, name .. ": expected one Embedded power bar template write, got " .. writes)
    else
        private.clientLocaleLoader(pack)
    end
    Check(name, pack, CORE)
    Check(name, pack, MENU)
    Check(name, pack, BUILT)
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
print("locale_visible_strings_smoke: " .. #CORE + #MENU + #BUILT .. " texts in " .. #PACKS .. " packs")
