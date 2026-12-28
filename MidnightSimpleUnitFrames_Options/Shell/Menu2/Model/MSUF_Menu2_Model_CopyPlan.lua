-- The Copy window's model: the frames, the parts a copy can take ("chips"), what a copy from one frame to another would
-- change, and the copy itself. UI-free. A count and the after-picture come from the copy engines themselves (UnitCopy,
-- Group, UnitEditorOverrides.CrossCopy) run on a private profile: a table that copies a root of the active profile the
-- first time an engine reads it. The copy then runs the same engines on the active profile.
local _, MSUF = ...
local M = MSUF.MSUF2
local Plan = {}
M.CopyPlan = Plan

local pairs, type = pairs, type
local GROUPS = { party = true, raid = true, mythicraid = true, priority = true }
local ORDER = { "player", "target", "focus", "boss", "targettarget", "focustarget", "arena", "pet", "pettarget",
    "party", "raid", "mythicraid", "priority" }
local LABELS = { player = "Player", target = "Target", targettarget = "Target of target", focus = "Focus",
    focustarget = "Focus target", pet = "Pet", pettarget = "Pet target", boss = "Boss", arena = "Arena", party = "Party",
    raid = "Raid", mythicraid = "Mythic raid", priority = "Priority" }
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
local CHIP, ALL = {}, { unit = {}, group = {} }
local offered = { unit = {}, group = {}, cross = {} }
for _, chip in ipairs(Plan.CHIPS) do
    CHIP[chip.id] = chip
    for _, family in ipairs({ "unit", "group", "cross" }) do
        if chip[family] then
            local list = offered[family]
            list[#list + 1] = chip
        end
    end
    if chip.unit then ALL.unit[chip.unit] = true end
    if chip.group then ALL.group[chip.group] = true end
end

local priorityChips = { group = { CHIP.bars, CHIP.layout }, cross = { CHIP.health } }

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
function Plan.FrameOn(scope)
    if scope == "priority" then return MSUF.GF.GetPriorityConf().enabled == true end
    return M.EditorSpecs.FrameOn(OverrideScope(scope))
end

-- Per open window: sizes, counts, the last Trial's profile and the rows the cross copy resolved. A copy, a reopen or a
-- close starts over.
local session = { sizes = {}, counts = {}, declarations = {} }
function Plan.Begin()
    session = { sizes = {}, counts = {}, declarations = {} }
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
function Plan.Dimension(scope, key)
    local w, h = Size(scope)
    return key == "width" and w or h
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
-- The copy categories that can turn a Dispel display on or change the aura sensor: the Health bar part holds the Dispel
-- border, overlay and symbol (unit: basics, unit and group: bar), Buffs and debuffs the sensor and its lanes.
local function SensorCopy(cats) return cats.basics or cats.bar or cats.auras end
-- A category that the unit copy engine cannot transfer must not appear
-- checked or participate in the signatures of the counted copies.
local function Supported(src, dst, chip)
    if chip == CHIP.castbar then
        local bars = M.UnitPage.CASTBAR_FIELDS
        return bars[src] ~= nil and bars[dst] ~= nil
    end
    if chip == CHIP.auras or chip == CHIP.aurastyle then
        local units = M.UnitPage.AURA_COPY_UNITS
        return units[src] == true and units[dst] == true
    end
    return true
end
-- The engine's category table of the copy from src to dst; only = one chip alone. Returns cats, signature (nil: empty),
-- family, whether the copy takes the frame size and what its run costs in plain unit copies.
local function Categories(src, dst, manual, only)
    local family = Plan.Family(src, dst)
    local field = manual.field
    if field == "width" or field == "height" then
        -- Cross-family transfers have their own override and layout rules.
        if family == "cross" then return {}, nil, family, false, 0 end
        return { field = field }, "single:" .. field, family, true, 1
    end
    local chips = offered[family]
    if src == "priority" or dst == "priority" then
        chips = priorityChips[family]
    end
    local cats, signature, sized, heavy, same = {}, nil, false, false
    for _, chip in ipairs(chips) do
        local key = chip[family]
        if not only and manual[chip.id] == nil and same == nil then same = Plan.SizeClass(src, dst) == "same" end
        if (only == chip or not only and Plan.ChipOn(chip, same, manual))
            and (family ~= "unit" or Supported(src, dst, chip)) then
            cats[key] = true
            signature = (signature or "") .. chip.id .. ","
            sized = sized or chip.size == true
            heavy = heavy or chip.heavy == true
        end
    end
    -- A frame without its Aura sensor may get it from the copy (Engine): its aura settings then cost as much as an aura chip.
    heavy = heavy or family == "unit" and SensorCopy(cats) and M.AurasParts.UnitAuraSensorFlag(dst) == false
    return cats, signature, family, sized, (heavy or sized) and 3 or family ~= "unit" and 2 or 1
end

-- The words of a saved key that make it a size or position (castbarPlayerBarWidth, buffGrowthX, raidMarkerOffsetX):
-- without the size chip a copy keeps every one of them, whichever chip wrote it. A placement stays whole: what it
-- hangs on and how (portraitDetachedTo, portraitPlacement, portraitOverlayAlign) with its points.
local GEOMETRY_WORDS = { width = true, height = true, size = true, offset = true, spacing = true, padding = true,
    margin = true, gap = true, point = true, anchor = true, growth = true, row = true, rows = true, columns = true,
    position = true, scale = true, length = true, x = true, y = true, to = true, placement = true, align = true }
local function DetectGeometry(keys, key)
    local known = false
    if type(key) == "string" and not key:find("[Ll]evelOffset$") then
        for word in key:gsub("([%l%d])(%u)", "%1 %2"):gsub("(%u)(%u%l)", "%1 %2"):gmatch("%a+") do
            if GEOMETRY_WORDS[word:lower()] then known = true break end
        end
    end
    keys[key] = known
    return known
end
-- Both highlight keys belong to the health bar, including the legacy key ending in Size.
local geometric = setmetatable({ hlAggroSize = false }, { __index = DetectGeometry })
--- Whether a saved key holds a size or a position.
function Plan.Geometric(key) return geometric[key] end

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
local REMOVED = {}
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
local function KeepMark(a, b, marks, switch, key, aMarks, governed, keep)
    if not keep[key] then return end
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
local function KeepOwners(a, b, keep)
    for marks, switch in pairs(OWNERS) do
        if a[marks] ~= nil or b[marks] ~= nil or a[switch] ~= b[switch] then
            local aMarks, governed = type(a[marks]) == "table" and a[marks] or NONE, M[GOVERNED[marks]] or NONE
            if (a[switch] == true) ~= (b[switch] == true) then
                for key in pairs(governed) do
                    if a[key] ~= nil then KeepMark(a, b, marks, switch, key, aMarks, governed, keep) end
                end
            end
            for key in pairs(aMarks) do KeepMark(a, b, marks, switch, key, aMarks, governed, keep) end
            if type(b[marks]) == "table" then
                for key in pairs(b[marks]) do KeepMark(a, b, marks, switch, key, aMarks, governed, keep) end
            end
        end
    end
end
-- Record changed leaves only. A removed key counts too, including a removed ownership mark.
local function Diff(a, b, keep, changes, parent, field)
    if a == b then return 0 end
    local ta, tb = type(a) == "table", type(b) == "table"
    local path = changes and parent .. "\0" .. tostring(field)
    if not ta and not tb then
        if changes then changes[path] = b == nil and REMOVED or b end
        return 1
    end
    local n = 0
    if not ta and a ~= nil or not tb and b ~= nil then
        if changes then changes[path] = tb and REMOVED or b end
        n = 1
    end
    if not ta then a = NONE end
    if not tb then b, keep = NONE, nil end
    if keep then KeepOwners(a, b, keep) end
    for key, item in pairs(a) do
        if b[key] ~= item and not RUNTIME_KEYS[key] then
            if not (keep and keep[key]) then
                n = n + Diff(item, b[key], not OWNERS[key] and keep, changes, path, key)
            elseif type(item) ~= "table" or Diff(item, b[key]) > 0 then
                held = held + 1
                b[key] = Copy(item, {})
            end
        end
    end
    for key, item in pairs(b) do
        if a[key] == nil and not RUNTIME_KEYS[key] then
            if keep and keep[key] then
                held = held + 1
                b[key] = nil
            else
                n = n + Diff(nil, item, not OWNERS[key] and keep, changes, path, key)
            end
        end
    end
    return n
end
-- Compare the roots the trial read, excluding the aura model's runtime marker.
local function Compare(before, profile, keep, changes, partner)
    local n, mirrored = 0
    held = 0
    for key, value in pairs(profile) do
        if key ~= "normalized" then
            local count = Diff(before[key], value, keep, changes, "", key)
            if key == partner and count > 0 then mirrored = true end
            n = n + count
        end
    end
    return n, held, mirrored
end
function Plan.Changes(trial, keep) return Compare(M.EnsureDB(), trial, keep and geometric) end

-- Frame size owns geometry even when another chip is off. Take just those fields from the complete
-- copy, including nested placements, without creating any unrelated settings in a sparse destination.
local function TakeSizes(source, dest, parent)
    if source == dest or dest ~= nil and type(dest) ~= "table" then return dest end
    source = source or NONE
    local out = dest or {}
    KeepOwners(source, out, geometric)
    for key, value in pairs(source) do
        if parent == "spellIndicators" and key == "specs" then
            -- Spec and spell keys identify records. Only Features can add or remove them.
            for spec, spells in pairs(type(value) == "table" and value or NONE) do
                local existing = type(out.specs) == "table" and out.specs[spec]
                if type(existing) == "table" and type(spells) == "table" then
                    for spell, record in pairs(spells) do
                        if type(record) == "table" and type(existing[spell]) == "table" then TakeSizes(record, existing[spell]) end
                    end
                end
            end
        elseif geometric[key] then
            out[key] = value
        elseif type(value) == "table" and not OWNERS[key] and not RUNTIME_KEYS[key] then
            out[key] = TakeSizes(value, out[key], key)
        end
    end
    for key, value in pairs(out) do
        if source[key] == nil and not RUNTIME_KEYS[key] and not (parent == "spellIndicators" and key == "specs") then
            if geometric[key] then out[key] = nil
            elseif type(value) == "table" and not OWNERS[key] then TakeSizes(nil, value, key) end
        end
    end
    if dest or next(out) then return out end
end

local function PrepareContainers(family, src, dst, cats, profile, live)
    if family ~= "unit" or not (cats.layout or cats.auras or cats.aurastyle) then return end
    local units = M.UnitPage.AURA_COPY_UNITS
    if units and units[src] and units[dst] then return M.UnitPage.MaterializeCopyContainers(profile, dst, live) end
end

-- Read the desired pair before the engine can replace barStyle, then settle it before counting or refreshing.
local function Engine(family, src, dst, cats, db, keep)
    local overrides, profile = M.UnitEditorOverrides, db or M.EnsureDB()
    if cats.field then
        local w, h = Size(src)
        local value = cats.field == "width" and w or h
        if value <= 0 then return false end
        if family == "group" then return M.GroupPage.CopyDimension(dst, cats.field, value, db) end
        if db then
            local dest = M.UnitPage.EnsureUnitDB(dst, db)
            dest[cats.field] = value
        else
            M.SetUnitValue(dst, cats.field, value, "MSUF2_FRAME_SIZE")
        end
        return true
    end
    if src == "priority" or dst == "priority" then
        return M.GroupPage.CopyPrioritySettings(src, dst, cats, db)
    end
    local to = OverrideScope(dst)
    -- Only these roots can receive geometry. Snapshot them per destination, before its writers run.
    local function WrittenRoots()
        local roots = { [to] = profile[to] }
        if family == "unit" then
            if cats.castbar then roots.general = profile.general end
            if cats.auras or cats.aurastyle then roots.auras3 = profile.auras3 end
        end
        return roots
    end
    if not db then PrepareContainers(family, src, dst, cats, profile, true) end
    local before = keep and Copy(WrittenRoots(), {})
    local sizes
    if cats.layout or cats.general then
        for key in pairs(ALL[family]) do
            if not cats[key] then
                sizes = Plan.NewTrial()
                Engine(family, src, dst, ALL[family], sizes)
                break
            end
        end
    end
    local outline, highlight, keptBars
    if cats.basics or cats.bar then
        local from = OverrideScope(src)
        outline, highlight = overrides.BorderValues(from, profile[from])
        if keep and not db and not GROUPS[dst] and M.GlobalPage then
            keptBars = M.GlobalPage.KeepBarGeometry(profile[to], Plan.Geometric)
        end
    end
    local function settle()
        if outline then overrides.SetBorders(to, profile[to], outline, highlight) end
        if sizes then
            TakeSizes(sizes[to], profile[to])
            if family == "unit" then
                if not cats.castbar then TakeSizes(sizes.general, profile.general) end
                if rawget(sizes, "auras3") and not (cats.auras and cats.aurastyle) then
                    profile.auras3 = TakeSizes(sizes.auras3, profile.auras3)
                end
            end
        end
        if before then Compare(before, WrittenRoots(), geometric) end
        if keptBars then M.GlobalPage.RestoreBarGeometry(profile[to], keptBars) end
        -- Give a copied Dispel display its sensor in the same profile, before counting or refreshing.
        if not GROUPS[dst] and SensorCopy(cats) then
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
    return overrides.CrossCopy(OverrideScope(src), OverrideScope(dst), cats, into, session.declarations, settle) > 0
end

-- The copy from src to dst on a private profile. Counts are kept for the open window, the private profile of the last
-- Trial only (a count's profile is dropped once counted). Returns the count, the private profile (keep) and how many
-- sizes and positions the copy holds back for the size chip. known and not counted: nil and what the run would cost
-- (fourth).
local function Count(src, dst, manual, only, known, keep)
    local cats, signature, family, sized, cost = Categories(src, dst, manual, only)
    if not signature then return 0, nil, 0, nil, NONE end
    local key = src .. ">" .. dst .. ":" .. signature
    local entry = session.counts[key]
    if entry and (not keep or session.trialKey == key) then
        return entry.total, keep and session.trial or nil, entry.held, nil, entry
    end
    if known then return nil, nil, nil, cost end
    local trial = Plan.NewTrial()
    -- Keep geometry against the migrated record, but count the actual saved changes against the old profile.
    local migrated = PrepareContainers(family, src, dst, cats, trial, false)
    Engine(family, src, dst, cats, trial, migrated and not sized)
    entry = { changes = {} }
    if cats.field then
        local width, _, height = M.FramePicture.Size(dst, trial)
        entry.dimension = cats.field == "width" and width or height
    end
    local kept = held
    -- Only a Party aura copy can write the other raid. Reuse the trial's diff so a layout-only change shows no warning.
    local partner = src == "party" and (cats.auras or cats.aurastyle)
        and (dst == "raid" and "gf_mythicraid" or dst == "mythicraid" and "gf_raid")
    entry.total, entry.held, entry.sharedAuras = Compare(M.EnsureDB(), trial, not sized and not migrated and geometric, entry.changes, partner)
    if migrated and not sized then entry.held = kept end
    session.counts[key] = entry
    if keep then session.trialKey, session.trial = key, trial end
    return entry.total, keep and trial or nil, entry.held, nil, entry
end
-- Reuse the counted trial: scaling, rounding and the destination's limits can change the final pixels.
function Plan.ProjectedDimension(src, dst, manual)
    local _, _, _, _, entry = Count(src, dst, manual, nil, true)
    return entry and entry.dimension
end
--- How many saved values the copy from src to dst would change, and whether it also changes the other raid's auras.
--- only: that chip alone; known: nil instead of running
--- the engine when the open window has not counted it yet (fourth: the cost of the run it needs, 1 to 3 plain unit
--- copies).
function Plan.Try(src, dst, manual, only, known)
    local n, _, _, cost, entry = Count(src, dst, manual, only, known)
    return n, entry and entry.sharedAuras, nil, cost
end
--- Plan.Try and the private profile after the copy.
function Plan.Trial(src, dst, manual, only, known)
    local n, trial, back, cost = Count(src, dst, manual, only, known, true)
    return n, trial, back, cost
end
-- Count sizes last: they unlock geometry across all categories, so those changes belong to the size chip.
local SHARE_ORDER, picked = {}, {}
local function ShareRank(chip) return chip.size and 3 or chip.heavy and 2 or 1 end
for rank = 1, 3 do
    for _, chip in ipairs(Plan.CHIPS) do
        if ShareRank(chip) == rank then SHARE_ORDER[#SHARE_ORDER + 1] = chip end
    end
end
-- Each final change belongs to the first selected chip that produces its saved value. Prefixes that
-- temporarily change a different value never earn a share. At most one uncached engine runs per call.
function Plan.Share(src, dst, manual, chip, known)
    if not Plan.Offers(src, dst, chip) then return 0, 0 end
    local total, _, heldBack, cost, final = Count(src, dst, manual, nil, true)
    if not total then
        if not known then Count(src, dst, manual) end
        return nil, nil, nil, cost
    end
    local same = Plan.SizeClass(src, dst) == "same"
    local on, reached = Plan.ChipOn(chip, same, manual), false
    for _, item in ipairs(SHARE_ORDER) do
        reached = reached or item == chip
        picked[item.id] = item ~= chip and not (on and reached) and Plan.ChipOn(item, same, manual)
    end
    local base, back = final, heldBack
    if on then
        local n, _, previous, need, entry = Count(src, dst, picked, nil, true)
        if not n then
            if not known then Count(src, dst, picked) end
            return nil, nil, nil, need
        end
        base, back = entry, previous
    end
    picked[chip.id] = true
    local n, _, heldWith, need, part = Count(src, dst, picked, nil, known)
    if not n then return nil, nil, nil, need end
    local before = base.changes or NONE
    local after = on and final.changes or part.changes
    -- Only Party can send the same aura change to both members of the raid pair.
    local paths = chip.heavy and src == "party" and (dst == "raid" or dst == "mythicraid") and {} or nil
    local count = 0
    for path, value in pairs(part.changes) do
        if before[path] ~= value and after[path] == value then
            count = count + 1
            if paths then paths[path] = true end
        end
    end
    local family = Plan.Family(src, dst)
    if family == "unit" and manual.size or family == "group" and manual.layout then return count, 0, paths end
    return count, math.max(0, heldWith - back), paths
end
--- Whether the copy can count chip for src -> dst (its engine has the category).
function Plan.Offers(src, dst, chip)
    local family = Plan.Family(src, dst)
    if family == "unit" then return chip.unit ~= nil and Supported(src, dst, chip) end
    if src ~= "priority" and dst ~= "priority" then return chip[family] ~= nil end
    for _, allowed in ipairs(priorityChips[family]) do
        if allowed == chip then return true end
    end
    return false
end

--- What dst cannot take of the copy from src, said before copying ("Has no castbar"; both lines joined), or nil.
function Plan.Note(src, dst, manual)
    if manual.field then return nil end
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
        for _, pair in ipairs(copies) do
            local cats, signature, family, sized = Categories(pair[1], pair[2], manual)
            if signature then
                if Engine(family, pair[1], pair[2], cats, nil, not sized) then copied = copied + 1 end
            end
        end
        return copied > 0
    end)
    Plan.Begin()
    return copied
end
