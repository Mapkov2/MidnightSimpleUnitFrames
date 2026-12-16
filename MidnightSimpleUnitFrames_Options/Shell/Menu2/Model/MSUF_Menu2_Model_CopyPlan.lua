-- The Copy window's model: the frames, the parts a copy can take ("chips"), what a copy from one frame to another would
-- change, and the copy itself. UI-free. A count and the after-picture come from the copy engines themselves (UnitCopy,
-- Group, UnitEditorOverrides.CrossCopy) run on a private profile: a table that copies a root of the active profile the
-- first time an engine reads it. The copy then runs the same engines on the active profile.
local _, MSUF = ...
local M = MSUF.MSUF2
local Plan = {}
M.CopyPlan = Plan

local pairs, type = pairs, type
local GROUPS = { party = true, raid = true, mythicraid = true }
local ORDER = { "player", "target", "focus", "boss", "targettarget", "focustarget", "arena", "pet", "pettarget",
    "party", "raid", "mythicraid" }
local LABELS = { player = "Player", target = "Target", targettarget = "Target of target", focus = "Focus",
    focustarget = "Focus target", pet = "Pet", pettarget = "Pet target", boss = "Boss", arena = "Arena", party = "Party",
    raid = "Raid", mythicraid = "Mythic raid" }
-- Same size: width and height within this share of the source's.
local SAME_SIZE = 0.15

-- One chip per part the player sees. unit / group: the copy category of the unit and of the group copy engine; cross:
-- the kind UnitEditorOverrides moves between a unit frame and a group. rule: other sizes get it unless the player
-- unticks it; size: off unless ticked, shown last and without a count; heavy: its copy runs the aura model (the dearest).
Plan.CHIPS = {
    { id = "health", label = "Health bar", unit = "basics", cross = "bar", rule = true },
    { id = "bars", label = "Health and power bars", group = "health", rule = true },
    { id = "texts", label = "Texts", unit = "text", group = "text", cross = "font" },
    { id = "font", label = "Font", group = "font" },
    { id = "portrait", label = "Portrait", unit = "portrait" },
    { id = "power", label = "Power bar", unit = "power", rule = true },
    { id = "auras", label = "Buffs and debuffs", unit = "auras", group = "auras", heavy = true },
    { id = "aurastyle", label = "Buff and debuff look", unit = "aurastyle", group = "aurastyle", heavy = true },
    { id = "castbar", label = "Castbar", unit = "castbar", rule = true },
    { id = "status", label = "Status icons", unit = "status", group = "indicators" },
    { id = "dispel", label = "Dispel highlight", group = "dispel" },
    { id = "highlight", label = "Highlight and aggro", group = "highlight", rule = true },
    { id = "dstripe", label = "Debuff stripe", group = "dstripe" },
    { id = "features", label = "Corner and spell icons", group = "features" },
    { id = "load", label = "When to show", unit = "load" },
    { id = "opacity", label = "Opacity", unit = "transparency", rule = true },
    { id = "range", label = "Range fade", group = "range", rule = true },
    { id = "texlayer", label = "Extra textures", unit = "texlayer" },
    { id = "size", label = "Frame size", unit = "layout", size = true },
    { id = "layout", label = "Size and layout", group = "general", size = true },
}
local CHIP = {}
for _, chip in ipairs(Plan.CHIPS) do CHIP[chip.id] = chip end

local frames
--- The frames this client has, in the window's order.
function Plan.Frames()
    if frames then return frames end
    frames = {}
    for _, scope in ipairs(ORDER) do
        if M.SupportsFrameScope(scope) then frames[#frames + 1] = scope end
    end
    return frames
end
function Plan.Label(scope) return M.Tr(LABELS[scope] or scope) end
function Plan.IsGroup(scope) return GROUPS[scope] == true end
--- "unit", "group" or "cross" (a unit frame and a group).
function Plan.Family(src, dst)
    if GROUPS[src] and GROUPS[dst] then return "group" end
    if not GROUPS[src] and not GROUPS[dst] then return "unit" end
    return "cross"
end
local function OverrideScope(scope) return GROUPS[scope] and "gf_" .. scope or scope end
function Plan.FrameOn(scope) return M.EditorSpecs.FrameOn(OverrideScope(scope)) end

-- Per open window: sizes, counts, the last Trial's profile and the rows the cross copy resolved. A copy, a reopen or a
-- close starts over.
local session = { sizes = {}, counts = {}, held = {}, declarations = {} }
function Plan.Begin()
    session = { sizes = {}, counts = {}, held = {}, declarations = {} }
end
local function Size(scope)
    local size = session.sizes[scope]
    if not size then
        local w, _, h = M.FramePicture.Size(scope)
        size = { w or 0, h or 0 }
        session.sizes[scope] = size
    end
    return size[1], size[2]
end
--- "same" (width and height within 15 % of src), "smaller" or "other". A unit frame and a group are never the same.
function Plan.SizeClass(src, dst)
    local sw, sh = Size(src)
    local dw, dh = Size(dst)
    if Plan.Family(src, dst) ~= "cross" and math.abs(dw - sw) <= sw * SAME_SIZE and math.abs(dh - sh) <= sh * SAME_SIZE then
        return "same"
    end
    return dw * dh < sw * sh and "smaller" or "other"
end

--- Is the chip in the copy: the player's tick (manual[id]) or else the size rule.
function Plan.ChipOn(chip, sameSize, manual)
    local ticked = manual[chip.id]
    if ticked ~= nil then return ticked end
    if chip.size then return false end
    return sameSize or chip.rule == true
end
-- The engine's category table of the copy from src to dst; only = one chip alone. Returns cats, signature (nil: empty),
-- family, whether the copy takes the frame size and what its run costs in plain unit copies: 1, 2 with a group or the
-- frame size (it takes every part), 3 with an aura chip or into a frame without its Aura sensor.
-- The copy categories that can turn a Dispel display on or change the aura sensor: the Health bar part holds the Dispel
-- border, overlay and symbol (unit: basics, unit and group: bar), Buffs and debuffs the sensor and its lanes.
local function SensorCopy(cats) return cats.basics or cats.bar or cats.auras end
local function Categories(src, dst, manual, only)
    local family = Plan.Family(src, dst)
    local same = Plan.SizeClass(src, dst) == "same"
    local cats, signature, sized, heavy = {}, nil, false, false
    for _, chip in ipairs(Plan.CHIPS) do
        local key = chip[family]
        if key and (only == chip or not only and Plan.ChipOn(chip, same, manual)) then
            cats[key] = true
            signature = (signature or "") .. chip.id .. ","
            sized = sized or chip.size == true
            heavy = heavy or chip.heavy == true
        end
    end
    -- A frame without its Aura sensor may get it from the copy (Engine): its aura settings then cost as much as an aura chip.
    heavy = heavy or family == "unit" and SensorCopy(cats) and M.AurasParts.UnitAuraSensorFlag(dst) == false
    return cats, signature, family, sized, heavy and 3 or (sized or family ~= "unit") and 2 or 1
end

-- The words of a saved key that make it a size or position (castbarPlayerBarWidth, buffGrowthX, raidMarkerOffsetX):
-- without the size chip a copy keeps every one of them, whichever chip wrote it. A placement stays whole: what it
-- hangs on and how (portraitDetachedTo, portraitPlacement, portraitOverlayAlign) with its points.
local GEOMETRY_WORDS = { width = true, height = true, size = true, offset = true, spacing = true, padding = true,
    margin = true, gap = true, point = true, anchor = true, growth = true, row = true, rows = true, columns = true,
    position = true, scale = true, length = true, x = true, y = true, to = true, placement = true, align = true }
local geometric = {}
--- Whether a saved key holds a size or a position.
function Plan.Geometric(key)
    local known = geometric[key]
    if known ~= nil then return known end
    known = false
    if type(key) == "string" then
        for word in key:gsub("([%l%d])(%u)", "%1 %2"):gsub("(%u)(%u%l)", "%1 %2"):gmatch("%a+") do
            if GEOMETRY_WORDS[word:lower()] then known = true break end
        end
    end
    geometric[key] = known
    return known
end
local Geometric = Plan.Geometric

-- shortcut: a root key an engine sets to nil on the private profile reads the saved value again; only legacy unit
-- aliases do that, which the menu already folded. Upgrade to a recorded-deletion set if an engine starts removing roots.
local RUNTIME_KEYS = { _msufAurasRuntime = true }
local function Copy(value, seen)
    if type(value) ~= "table" then return value end
    local done = seen[value]
    if done then return done end
    local out = {}
    seen[value] = out
    for key, item in pairs(value) do
        if not RUNTIME_KEYS[key] then out[key] = Copy(item, seen) end
    end
    return out
end
--- A private profile: each root copies the active profile's the first time it is read.
function Plan.NewTrial()
    local live, seen = M.EnsureDB(), {}
    return setmetatable({}, { __index = function(trial, key)
        local value = Copy(live[key], seen)
        rawset(trial, key, value)
        return value
    end })
end
local function Leaves(value)
    if type(value) ~= "table" then return 1 end
    local n = 0
    for key, item in pairs(value) do
        if not RUNTIME_KEYS[key] then n = n + Leaves(item) end
    end
    return n
end
local NONE = {}
-- The sizes and positions the running Compare put back.
local held = 0
-- Who owns a frame's bar or text setting (UF.BarKeyOwned, UF.FontKeyOwned): its mark in barStyle / fontStyle, else the
-- frame's whole-frame switch.
local OWNERS = { barStyle = "hlOverride", fontStyle = "fontOverride" }
-- The settings each switch governs (the Bars and Fonts scope key sets of MSUF_Menu2_Bindings_Reset).
local GOVERNED = { barStyle = "BarsScopeKeys", fontStyle = "FontScopeKeys" }
local function Owns(conf, marks, switch, key)
    local keys = conf[marks]
    if type(keys) == "table" and keys[key] ~= nil then return keys[key] == true end
    return conf[switch] == true
end
-- b's mark for a kept size or position: a's own, or where a has none, the switch governs the setting and the copy
-- changed the switch, whether a's frame owns it.
local function KeepMark(a, b, marks, switch, key, aMarks, governed)
    if not Geometric(key) then return end
    local want = aMarks[key]
    if want == nil and governed[key] and (b[switch] == true) ~= Owns(a, marks, switch, key) then
        want = Owns(a, marks, switch, key)
    end
    local bMarks = b[marks]
    if type(bMarks) == "table" then
        bMarks[key] = want
    elseif want ~= nil then
        b[marks] = { [key] = want }
    end
end
-- A kept size or position keeps whether b's frame owns it (otherwise the runtime reads the shared value in its place):
-- its mark goes back with it. Before the count, so the marks it writes are counted; the geometry filter leaves the
-- mark tables alone.
local function KeepOwners(a, b)
    for marks, switch in pairs(OWNERS) do
        if a[marks] ~= nil or b[marks] ~= nil or a[switch] ~= b[switch] then
            local aMarks, governed = type(a[marks]) == "table" and a[marks] or NONE, M[GOVERNED[marks]] or NONE
            for key in pairs(a) do KeepMark(a, b, marks, switch, key, aMarks, governed) end
            for key in pairs(aMarks) do KeepMark(a, b, marks, switch, key, aMarks, governed) end
            if type(b[marks]) == "table" then
                for key in pairs(b[marks]) do KeepMark(a, b, marks, switch, key, aMarks, governed) end
            end
        end
    end
end
-- How many saved values b holds differently from a. keep: every size and position under b goes back to a's (nil: the
-- key was not there) and does not count.
local function Diff(a, b, keep)
    local ta, tb = type(a) == "table", type(b) == "table"
    if not (ta and tb) then
        if a == b then return 0 end
        if ta then return Leaves(a) + (b ~= nil and 1 or 0) end
        if tb then return (keep and Diff(NONE, b, true) or Leaves(b)) + (a ~= nil and 1 or 0) end
        return 1
    end
    if keep then KeepOwners(a, b) end
    local n = 0
    for key, item in pairs(a) do
        if not RUNTIME_KEYS[key] then
            local sized = false
            if keep then
                sized = geometric[key]
                if sized == nil then sized = Geometric(key) end
            end
            if not sized then
                n = n + Diff(item, b[key], keep and not OWNERS[key])
            elseif b[key] ~= item and (type(item) ~= "table" or Diff(item, b[key]) > 0) then
                held = held + 1
                b[key] = Copy(item, {})
            end
        end
    end
    for key, item in pairs(b) do
        if a[key] == nil and not RUNTIME_KEYS[key] then
            if keep and Geometric(key) then
                held = held + 1
                b[key] = nil
            else
                n = n + Diff(nil, item, keep and not OWNERS[key])
            end
        end
    end
    return n
end
-- Diff for each root profile holds (a private profile: the roots the copy read) against before's. Also returns how
-- many sizes and positions keep put back.
local function Compare(before, profile, keep)
    local n = 0
    held = 0
    for key, value in pairs(profile) do
        -- The aura model's mark that it normalized the profile it read.
        if key ~= "normalized" then n = n + Diff(before[key], value, keep) end
    end
    return n, held
end
--- How many saved values the private profile holds differently from the active one. keep: its sizes and positions go
--- back to the active profile's first (a copy without the size chip); then also how many it put back.
function Plan.Changes(trial, keep) return Compare(M.EnsureDB(), trial, keep) end

-- Runs the copy engine of family; db: a private profile, nil: the active one. settle() runs after its writes, before
-- anything is applied. Returns whether it copied, and the unit engine's result.
local function Engine(family, src, dst, cats, db, settle)
    -- A copy that turns a Dispel display on gives the destination its Aura sensor, in the profile the copy wrote and before
    -- anything is applied (inside the copy's undo step); a private profile's count then shows it too.
    local outer = settle
    if not GROUPS[dst] and SensorCopy(cats) then
        settle = function()
            if outer then outer() end
            M.GlobalBarsParts.EnsureUnitFrameAuraSensorsForScope(dst, db)
        end
    end
    if family == "unit" then
        if db then return M.UnitPage.CopyUnitInto(db, src, dst, cats, settle) end
        return M.UnitPage.CopyUnitSettings(src, dst, cats, nil, settle)
    end
    if family == "group" then return M.GroupPage.CopyGroupSettings(src, dst, cats, db, settle) == true end
    local into
    if db then
        if GROUPS[dst] then into = db[MSUF.GF.GetConfigDBKey(dst)] else into = M.UnitPage.EnsureUnitDB(dst, db) end
        if type(into) ~= "table" then return false end
    end
    local overrides = M.UnitEditorOverrides
    return overrides.CrossCopy(OverrideScope(src), OverrideScope(dst), cats, into, session.declarations, settle) > 0
end

-- The copy from src to dst on a private profile. Counts are kept for the open window, the private profile of the last
-- Trial only (a count's profile is dropped once counted). Returns the count, the private profile (keep) and how many
-- sizes and positions the copy holds back for the size chip. known and not counted: nil and what the run would cost
-- (fourth).
local function Count(src, dst, manual, only, known, keep)
    local cats, signature, family, sized, cost = Categories(src, dst, manual, only)
    if not signature then return 0, nil, 0 end
    local key = src .. ">" .. dst .. ":" .. signature
    local n = session.counts[key]
    if n and (not keep or session.trialKey == key) then return n, keep and session.trial or nil, session.held[key] end
    if known then return nil, nil, nil, cost end
    local trial = Plan.NewTrial()
    Engine(family, src, dst, cats, trial)
    local back
    n, back = Plan.Changes(trial, not sized)
    session.counts[key], session.held[key] = n, back
    if not keep then return n, nil, back end
    session.trialKey, session.trial = key, trial
    return n, trial, back
end
--- How many saved values the copy from src to dst would change. only: that chip alone; known: nil instead of running
--- the engine when the open window has not counted it yet (fourth: the cost of the run it needs, 1 to 3 plain unit
--- copies).
function Plan.Try(src, dst, manual, only, known)
    local n, _, _, cost = Count(src, dst, manual, only, known)
    return n, nil, nil, cost
end
--- Plan.Try and the private profile after the copy (for the after-picture).
function Plan.Trial(src, dst, manual, only, known) return Count(src, dst, manual, only, known, true) end
-- The order chips take their share of a count in: the size chips first, so a size a chip writes counts for that chip;
-- the aura chips last, so only the last counts run the aura copy (the dearest part).
local SHARE_ORDER, picked = {}, {}
local function ShareRank(chip) return chip.size and 1 or chip.heavy and 3 or 2 end
for rank = 1, 3 do
    for _, chip in ipairs(Plan.CHIPS) do
        if ShareRank(chip) == rank then SHARE_ORDER[#SHARE_ORDER + 1] = chip end
    end
end
--- What chip adds to the copy from src to dst: ticked, its share of Plan.Try (the shares of the ticked chips add up to
--- it); not ticked, what ticking it would add. Then the same share of the sizes and positions it holds back for the
--- size chip. known: as Plan.Try (the cost is the next run's, with the chips picked before this one); a call that is
--- not runs at most one engine and returns nil while a part is still uncounted.
function Plan.Share(src, dst, manual, chip, known)
    if not Plan.Offers(src, dst, chip) then return 0, 0 end
    local same = Plan.SizeClass(src, dst) == "same"
    local on, reached = Plan.ChipOn(chip, same, manual), false
    for _, item in ipairs(SHARE_ORDER) do
        reached = reached or item == chip
        picked[item.id] = item ~= chip and not (on and reached) and Plan.ChipOn(item, same, manual)
    end
    local base, _, baseBack, cost = Count(src, dst, picked, nil, true)
    if base == nil then
        if not known then Count(src, dst, picked) end
        return nil, nil, nil, cost
    end
    picked[chip.id] = true
    local with, _, back
    with, _, back, cost = Count(src, dst, picked, nil, known)
    if not with then return nil, nil, nil, cost end
    return with - base, back - baseBack
end
--- Whether the copy can count chip for src -> dst (its engine has the category).
function Plan.Offers(src, dst, chip) return chip[Plan.Family(src, dst)] ~= nil end

--- What dst cannot take of the copy from src, said before copying ("Has no castbar"; both lines joined), or nil.
function Plan.Note(src, dst, manual)
    if Plan.Family(src, dst) ~= "unit" then return nil end
    local same = Plan.SizeClass(src, dst) == "same"
    local UP, note = M.UnitPage, nil
    if UP.CASTBAR_FIELDS[src] and not UP.CASTBAR_FIELDS[dst] and Plan.ChipOn(CHIP.castbar, same, manual) then
        note = M.Tr("Has no castbar")
    end
    local units = UP.AURA_COPY_UNITS
    if units[src] and not units[dst] and (Plan.ChipOn(CHIP.auras, same, manual) or Plan.ChipOn(CHIP.aurastyle, same, manual)) then
        local aura = M.Tr("Has no buffs and debuffs")
        note = note and note .. " · " .. aura or aura
    end
    return note
end

--- Copies each pair ({ src, dst }) with its chips in one undo step. Returns how many frames were copied.
function Plan.Run(copies, manual, label)
    if M.BlockCombatAction() then return 0 end
    local copied, source = 0, "copy"
    for _, pair in ipairs(copies) do source = source .. ":" .. pair[1] .. ">" .. pair[2] end
    M.RunWithHistory(label, source, function()
        local live, before = M.EnsureDB(), nil
        for _, pair in ipairs(copies) do
            local cats, signature, family, sized = Categories(pair[1], pair[2], manual)
            local settle
            if signature and not sized then
                -- Without the size chip the copy keeps every size and position, before anything is applied. One
                -- snapshot serves the copies after it until one takes sizes.
                before = before or Copy(live, {})
                settle = function() Compare(before, live, true) end
            elseif signature then
                before = nil
            end
            if signature and Engine(family, pair[1], pair[2], cats, nil, settle) then copied = copied + 1 end
        end
        return copied > 0
    end)
    Plan.Begin()
    return copied
end
