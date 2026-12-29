-- menu_copy_window_smoke.lua <repoRoot> <flavor>
-- The editors' Copy window (MSUF_Menu2_CopyWindow.lua) and its model (Model/MSUF_Menu2_Model_CopyPlan.lua) on the
-- flavor's real core and Options graph:
--   every source and destination frame pair, each part ("chip") alone: the count the window shows equals the saved
--   values the copy really changes, the private profile the count came from equals the profile after the copy, and the
--   copy never changes the destination's position or its on/off switch;
--   every pair with the window's default parts: the same, so a grey card ("Nothing would change") changes nothing;
--   every pair with all parts: one undo step, and Undo restores the whole profile;
--   unit frame to group and back moves the bar and text settings both have;
--   every frame's picture (FramePicture) paints from the active and from a private profile;
--   the window: opens from the Copy… button, counts over several frames (each frame's work under a ceiling), paints the
--   numbers the model counts, runs one copy, and closes on Escape, a click outside, combat and a page change.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    nativeButtonLifecycle = true, beforeCore = World.InstallNativeUnitInputs })
local M = mw.M
local Plan = assert(M.CopyPlan, "CopyPlan did not load")
local checks = 0
local function Check(value, reason)
    checks = checks + 1
    if not value then error(reason .. "\n" .. table.concat(mw.world.reported, "\n"), 2) end
end

local function DeepCopy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = DeepCopy(item) end
    return out
end
local function Snapshot()
    local out = {}
    for key, value in pairs(M.EnsureDB()) do out[key] = DeepCopy(value) end
    return out
end
-- Back to saved, in place: the roots keep their identity (the group runtime caches its conf tables).
local function Restore(saved)
    local live = M.EnsureDB()
    for key in pairs(live) do
        if saved[key] == nil then live[key] = nil end
    end
    for key, value in pairs(saved) do
        local current = live[key]
        if type(value) == "table" and type(current) == "table" then
            for k in pairs(current) do current[k] = nil end
            for k, item in pairs(value) do current[k] = DeepCopy(item) end
        else
            live[key] = DeepCopy(value)
        end
    end
end

-- The destination's position and on/off switch, as the engines name them.
local UNIT_FIXED = { "enabled", "offsetX", "offsetY", "point", "relativePoint", "anchorFrameName", "anchorToUnitframe" }
local GROUP_FIXED = { "enabled", "blizzardFallbackMode", "offsetX", "offsetY", "point", "positionMode", "anchorMode",
    "anchorPoint", "anchorToFrame", "customAnchorFrame", "attachGap", "attachOffset" }
local function Conf(db, scope)
    if scope == "priority" then return db.gf_priority or {} end
    if Plan.IsGroup(scope) then return db[mw.core.GF.GetConfigDBKey(scope)] or {} end
    return db[scope] or {}
end
local function CheckFixed(saved, scope, what)
    local before, after = Conf(saved, scope), Conf(M.EnsureDB(), scope)
    for _, key in ipairs(Plan.IsGroup(scope) and GROUP_FIXED or UNIT_FIXED) do
        Check(after[key] == before[key], what .. ": " .. scope .. "." .. key .. " changed")
    end
end

-- Sizes and positions as a player reads the saved keys: without the Frame size chip no part copies one of them.
local SIZE_WORDS = { "width", "height", "size", "offset", "spacing", "padding", "anchor", "growth", "perrow", "position",
    "point", "placement", "align" }
local function SizeKey(key)
    if type(key) ~= "string" then return false end
    if key:find("[Ll]evelOffset$") then return false end
    if key == "x" or key == "y" or key:find("[%l%d][XY]$") or key:find("%lTo$") then return true end
    local low = key:lower()
    for _, word in ipairs(SIZE_WORDS) do
        if low:find(word, 1, true) then return true end
    end
    return false
end
local RUNTIME = "_msufAurasRuntime"
-- Count saved leaves independently, including removed keys and ownership marks. During the pair sweep
-- check geometry and restore changed leaves in the same pass, keeping every unchanged subtree in place.
local moved
local function Changed(a, b, restore, key)
    if a == b then return 0 end
    local ta, tb = type(a) == "table", type(b) == "table"
    if restore and not (ta and tb) and SizeKey(key) then moved = key end
    if not ta and not tb then return 1 end
    local n = 0
    if not ta then n, a = a ~= nil and 1 or 0, {} end
    if not tb then n, b = b ~= nil and 1 or 0, {} end
    for k, v in pairs(a) do
        local current = b[k]
        if current ~= v then
            if k ~= RUNTIME then n = n + Changed(v, current, restore, k) end
            if restore and (k == RUNTIME or type(v) ~= "table" or type(current) ~= "table") then b[k] = DeepCopy(v) end
        end
    end
    for k, v in pairs(b) do
        if a[k] == nil then
            if k ~= RUNTIME then n = n + Changed(nil, v, restore, k) end
            if restore then b[k] = nil end
        end
    end
    return n
end

local frames = Plan.Frames()
local listed = {}
for _, scope in ipairs(frames) do listed[scope] = true end
Check(listed.player and listed.target and listed.pet and listed.party and listed.raid, "the window misses a frame every client has")
for _, scope in ipairs(frames) do Check(M.SupportsFrameScope(scope), scope .. " is listed but the client has no such frame") end
if mw.core.Client.IsForever then
    for _, scope in ipairs(frames) do Check(scope ~= "arena" and scope ~= "mythicraid", "Forever lists " .. scope) end
end
local ALL = {}
for _, chip in ipairs(Plan.CHIPS) do ALL[chip.id] = true end

-- The aura runtime stamps migration marks into the profile when it first resolves a frame's auras: one copy and its
-- refresh first, so the marks are in the profile the copies below start from.
Plan.Run({ { "player", "target" } }, ALL, "Copy warm-up")
mw:RunTimers()
-- One copy on the saved profile, measured against saved and restored. manual: the chips; label: the undo step.
local saved = Snapshot()
local function Measure(src, dst, manual, only, what)
    Plan.Begin()
    local n, trial = Plan.Trial(src, dst, manual, only)
    local runManual = manual
    if only then
        runManual = {}
        for _, chip in ipairs(Plan.CHIPS) do runManual[chip.id] = chip == only end
    end
    Plan.Run({ { src, dst } }, runManual, "Copy test")
    if trial then Check(Plan.Changes(trial) == 0, what .. ": the counted profile differs from the copied one") end
    CheckFixed(saved, dst, what)
    moved = nil
    local real = Changed(saved, M.EnsureDB(), true)
    Check(n == real, what .. ": the window counts " .. tostring(n) .. ", the copy changed " .. real)
    if not (only and only.size) then
        Check(not moved, what .. ": without the Frame size chip the copy changed " .. tostring(moved))
    end
    return n
end

local pairsChecked, chipsChecked, grey = 0, 0, 0
-- Each measurement restores the profile. Record history once for the batch, then check individual undo steps below.
local function MeasurePairs()
    for _, src in ipairs(frames) do
        for _, dst in ipairs(frames) do
            if src ~= dst then
                pairsChecked = pairsChecked + 1
                for _, chip in ipairs(Plan.CHIPS) do
                    if Plan.Offers(src, dst, chip) then
                        chipsChecked = chipsChecked + 1
                        Measure(src, dst, {}, chip, src .. " to " .. dst .. ", " .. chip.id)
                    end
                end
                local total = Measure(src, dst, {}, nil, src .. " to " .. dst .. ", default parts")
                if total == 0 then grey = grey + 1 end
                -- The ticked chips' counts add up to the card's: each value counts for one chip only.
                local same, shares = Plan.SizeClass(src, dst) == "same", 0
                for _, chip in ipairs(Plan.CHIPS) do
                    if Plan.ChipOn(chip, same, {}) then
                        -- A call runs one engine at most: nil while a part is uncounted.
                        local n = Plan.Share(src, dst, {}, chip) or Plan.Share(src, dst, {}, chip)
                        shares = shares + n
                    end
                end
                Check(shares == total, src .. " to " .. dst .. ": the chips count " .. shares .. ", the card " .. total)
            end
        end
    end
end
M.RunWithHistory("Measure copies", "copy:measure", MeasurePairs)
Check(Plan.Changes(saved) == 0, "the measured copies left the profile changed")
print(string.format("%s: %d pairs, %d pair parts counted equal to the copy, %d grey pairs", flavor, pairsChecked, chipsChecked, grey))

-- Undo: one step per copy, and it restores the whole profile.
for _, src in ipairs(frames) do
    for _, dst in ipairs(frames) do
        if src ~= dst then
            local top = M.historyUndo[#M.historyUndo]
            Plan.Run({ { src, dst } }, ALL, "Copy undo test")
            if Plan.Changes(saved) > 0 then
                -- One new step (the stack is full by now, so its depth stays): one Undo restores everything below.
                local step = M.historyUndo[#M.historyUndo]
                Check(step ~= top and step.label == "Copy undo test", src .. " to " .. dst .. ": the copy is no undo step of its own")
                M.Undo()
            end
            Check(Plan.Changes(saved) == 0, src .. " to " .. dst .. ": Undo did not restore the profile")
        end
    end
end

-- The menu window's size is no part of a copy's undo step: resized (written outside history), copied, undone.
local general = M.EnsureDB().general
local windowW, windowH = general.msuf2WindowW, general.msuf2WindowH
local resizedTarget = M.EnsureDB().target
local originalWidth = resizedTarget.width
resizedTarget.width = M.EnsureDB().player.width + 13
M.SyncExternalHistoryState()
general.msuf2WindowW, general.msuf2WindowH = 1700, 1079
Plan.Begin()
local topStep = M.historyUndo[#M.historyUndo]
Plan.Run({ { "player", "target" } }, ALL, "Copy undo test")
Check(M.historyUndo[#M.historyUndo] ~= topStep, "Player to Target made no undo step")
M.Undo()
Check(general.msuf2WindowW == 1700 and general.msuf2WindowH == 1079, "Undo of a copy wrote the menu window size back: "
    .. tostring(general.msuf2WindowW) .. " x " .. tostring(general.msuf2WindowH))
Check(resizedTarget.width == M.EnsureDB().player.width + 13, "Undo did not restore Target's width")
resizedTarget.width = originalWidth
general.msuf2WindowW, general.msuf2WindowH = windowW, windowH
M.SyncExternalHistoryState()
Check(Plan.Changes(saved) == 0, "the window size check left the profile changed")

-- Unit frame to group and back: the shared bar and text settings travel, the frames' own sizes stay.
local GF = mw.core.GF
local db = M.EnsureDB()
local texture = db.player.healthBarTexture == "Flat" and "Blizzard" or "Flat"
db.player.healthBarTexture = texture
saved = Snapshot()
Plan.Begin()
local n = Plan.Try("player", "party", {})
Check(n > 0, "Player to Party counts nothing after the Player texture changed")
Plan.Run({ { "player", "party" } }, {}, "Copy test")
local party = db[GF.GetConfigDBKey("party")]
Check(party.barTexture == texture, "Player's health bar texture did not reach Party")
Check(party.width == saved.gf_party.width, "Player to Party changed the Party frame size")
party.barTexture = "Blizzard" == texture and "Flat" or "Blizzard"
Plan.Begin()
Plan.Run({ { "party", "player" } }, {}, "Copy test")
Check(db.player.healthBarTexture == party.barTexture, "Party's texture did not come back to Player")
Check(db.player.width == saved.player.width, "Party to Player changed the Player frame size")
Restore(saved)

-- A setting under a switch the destination has off travels with that switch: the count holds it, and a second copy finds
-- nothing left. The group's aggro roles are no setting of a unit frame.
for _, case in ipairs({
    { "target", "party", { enableAbsorbBar = true, absorbTextMode = 2, absorbBarOpacity = 0.35 }, { enableAbsorbBar = false, absorbTextMode = 1 } },
    { "target", "party", { tempMaxHealthEnabled = true, tempMaxHealthOpacity = 0.4 }, { tempMaxHealthEnabled = false } },
    { "party", "target", { enablePowerGradient = true, powerGradientStrength = 0.77, powerGradientDirUp = true }, { enablePowerGradient = false } },
    { "party", "target", { aggroMode = "TANK" }, {} },
}) do
    local src, dst, set, off = unpack(case)
    local from, to = Conf(db, src), Conf(db, dst)
    for key, value in pairs(set) do from[key] = value M.GlobalPage.SetBarKeyOwner(from, key, true) end
    for key, value in pairs(off) do to[key] = value M.GlobalPage.SetBarKeyOwner(to, key, true) end
    local chips, before, roles = {}, Snapshot(), to.aggroMode
    for _, chip in ipairs(Plan.CHIPS) do chips[chip.id] = chip.id == "health" end
    Plan.Begin()
    local counted, trial = Plan.Trial(src, dst, chips)
    local planned = DeepCopy(Conf(trial, dst))
    Plan.Run({ { src, dst } }, chips, "Copy test")
    for key, value in pairs(set) do
        if key ~= "aggroMode" then
            Check(to[key] == value, src .. " to " .. dst .. " left out " .. key .. ": " .. tostring(to[key]))
            Check(planned[key] == value, src .. " to " .. dst .. ": the count does not hold " .. key)
        end
    end
    Check(dst ~= "target" or to.aggroMode == roles, "the group's aggro roles landed on " .. dst)
    Plan.Begin()
    Check(Plan.Trial(src, dst, chips) == 0, src .. " to " .. dst .. ": a second copy still finds changes after " .. counted)
    Restore(before)
end
Restore(saved)

-- Smaller frames keep their own texts: the Health bar (bars) part carries no text switch, content, font size or offset.
local KEEPS = { unit = { showName = false, showHP = false, showPower = false },
    group = { showPowerText = true, powerFontSize = 17, powerOffsetX = 9, powerTextLeft = "PERCENT" } }
local kept, base = 0, Snapshot()
for _, pair in ipairs({ { "player", "pet" }, { "party", "raid" } }) do
    local src, dst = pair[1], pair[2]
    Plan.Begin()
    if Plan.SizeClass(src, dst) ~= "same" then
        kept = kept + 1
        local group = Plan.IsGroup(src)
        local from = group and db[GF.GetConfigDBKey(src)] or M.UnitPage.EnsureUnitDB(src)
        local to = group and db[GF.GetConfigDBKey(dst)] or M.UnitPage.EnsureUnitDB(dst)
        for key, value in pairs(group and KEEPS.group or KEEPS.unit) do from[key] = value end
        saved = Snapshot()
        Plan.Run({ { src, dst } }, {}, "Copy test")
        for key in pairs(group and KEEPS.group or KEEPS.unit) do
            Check(to[key] == Conf(saved, dst)[key], src .. " to smaller " .. dst .. " changed " .. dst .. "." .. key)
        end
        Restore(base)
    end
end
Check(kept > 0, "no smaller frame to check the text rule on")

-- Without Frame size a kept size keeps its owner mark (Target's own absorb height stays Target's after Health bar from a
-- Player that reads the shared one), and a placement stays whole (Portrait between two detached portraits).
local function Only(id)
    local manual = {}
    for _, chip in ipairs(Plan.CHIPS) do manual[chip.id] = chip.id == id end
    return manual
end

-- Assign the engine's declared fields to their chips, then compare every single-chip trial.
-- Also track actual leaf paths, so nested tables, prefix fields and ownership marks cannot overlap.
local function SweepOwnership(src, dst, categories)
    local family = Plan.Family(src, dst)
    local from, to = Conf(db, src), Conf(db, dst)
    local owners, writes, byCategory = { [to] = {} }, {}, {}
    local size
    for _, chip in ipairs(Plan.CHIPS) do
        if chip[family] then
            byCategory[chip[family]] = chip
            if chip.size then size = chip end
        end
    end
    local function Register(owner, key, a, b)
        if key == "barStyle" or key == "fontStyle" then
            a[key], b[key] = {}, {}
            owners[b[key]] = owners[b]
            return
        end
        if Plan.Geometric(key) and not key:find("[Ll]evelOffset$") then owner = size end
        owners[b] = owners[b] or {}
        owners[b][key] = owner
        if type(a[key]) ~= "table" and type(b[key]) ~= "table" and a[key] == b[key] then
            a[key] = type(b[key]) == "number" and b[key] + 1 or not b[key]
        end
    end
    local priority = src == "priority" or dst == "priority"
    if priority then
        from.width, from.height, from.spacing, from.unitsPerColumn, from.growth = 171, 53, 7, 3, "UP"
        from.barTexture, from.barOutlineThickness, from.barOutlineClassColor = "Solid", 6, false
        if src ~= "priority" then from.hlOverride, from.barStyle = true, nil end
        for _, row in ipairs(M.GroupFrameAppearance.rows) do owners[to][row[1]] = byCategory.health end
    end
    for _, cat in ipairs(categories) do
        local chip = byCategory[cat.key]
        for _, key in ipairs(cat.keys or {}) do Register(chip, key, from, to) end
        for _, key in ipairs(cat.colors or {}) do Register(chip, key, from, to) end
        for _, spec in ipairs(cat.scoped or {}) do
            for _, key in ipairs(spec.fields) do Register(chip, key, from, to) end
        end
        for _, prefix in ipairs(cat.prefix or {}) do
            for key in pairs(from) do
                if key:sub(1, #prefix) == prefix and not owners[to][key] then Register(chip, key, from, to) end
            end
        end
        for _, suffix in ipairs(cat.suffixes or {}) do
            local fields = M.UnitPage.CASTBAR_FIELDS
            local key = fields[dst].stylePrefix .. suffix
            owners[db.general] = owners[db.general] or {}
            owners[db.general][key] = Plan.Geometric(key) and not key:find("[Ll]evelOffset$") and size or chip
            db.general[fields[src].stylePrefix .. suffix] = 17
            db.general[key] = 31
        end
    end
    if priority then
        if dst ~= "priority" then
            to.barStyle = {}
            owners[to.barStyle] = owners[to]
        end
    elseif family == "group" then
        Register(nil, "barStyle", from, to)
        from.auras.renderer, to.auras.renderer = "CUSTOM", "OFF"
        for _, key in ipairs({ "highlight", "health" }) do
            M.GroupPage.EachGatedField(key, function(_, _, field) Register(byCategory[key], field, from, to) end)
        end
        for _, cat in ipairs(categories) do
            for _, key in ipairs(cat.tables or {}) do
                local a, b = from[key], to[key]
                if a and b then
                    for field, value in pairs(a) do
                        if type(value) ~= "table" then Register(byCategory[cat.key], field, a, b) end
                    end
                end
            end
        end
        for _, cat in ipairs(categories) do
            for _, key in ipairs(cat.spell or {}) do Register(byCategory[cat.key], key, from.spellIndicators, to.spellIndicators) end
            for _, key in ipairs(cat.root or {}) do Register(byCategory[cat.key], key, from.auras, to.auras) end
            for _, key in ipairs(cat.lane or {}) do Register(byCategory[cat.key], key, from.auras.buff, to.auras.buff) end
        end
    else
        local model = mw.core.MSUF_Auras3.MenuModel
        local a, b = model.CustomContainer(src, 1, true), model.CustomContainer(dst, 1, true)
        for key in pairs(model.CustomContainerStylePlacedKeys) do Register(byCategory.aurastyle, key, a.placed, b.placed) end
        for key in pairs(b) do
            if type(b[key]) ~= "table" and key:sub(1, 1) ~= "_" then Register(byCategory.auras, key, a, b) end
        end
    end
    local function Inspect(a, b, path, chip)
        if a == b then return end
        if type(a) ~= "table" and type(b) ~= "table" then
            local prior = writes[path]
            Check(not prior or prior == chip, chip.id .. " also wrote " .. path .. " owned by " .. (prior and prior.id or ""))
            writes[path] = chip
            return
        end
        if type(a) ~= "table" then a = {} end
        if type(b) ~= "table" then b = {} end
        local function Visit(key)
            if key == RUNTIME or a[key] == b[key] then return end
            local owner = owners[a] and owners[a][key]
            if owner and owner ~= chip and Changed(a[key], b[key]) > 0 then
                error(chip.id .. " changed " .. path .. "." .. key .. " owned by " .. owner.id)
            end
            Inspect(a[key], b[key], path .. "." .. key, chip)
        end
        for key in pairs(a) do Visit(key) end
        for key in pairs(b) do if a[key] == nil then Visit(key) end end
    end
    Plan.Begin()
    for _, chip in ipairs(Plan.CHIPS) do
        if Plan.Offers(src, dst, chip) then
            local _, trial = Plan.Trial(src, dst, {}, chip)
            for key, value in pairs(trial) do
                if key ~= "normalized" then Inspect(db[key], value, key, chip) end
            end
        end
    end
    Restore(base)
end
SweepOwnership("player", "target", M.UnitPage.UF_COPY_CATEGORIES)
SweepOwnership("party", "raid", M.GroupPage.GF_COPY_CATEGORIES)
SweepOwnership("priority", "raid", M.GroupPage.GF_COPY_CATEGORIES)
SweepOwnership("party", "priority", M.GroupPage.GF_COPY_CATEGORIES)

-- Each regression runs the preview and the saved copy against the same starting profile.
do
    local function Copy(src, dst, manual)
        Plan.Begin()
        local n, trial = Plan.Trial(src, dst, manual)
        local before = Snapshot()
        Plan.Run({ { src, dst } }, manual, "Copy test")
        Check(trial and Plan.Changes(trial) == 0 and Changed(before, db) == n, src .. " to " .. dst .. ": trial and saved copy differ")
    end
    -- An absent setting is meaningful in a sparse profile. Capture the source
    -- independently of the trial: both engines could otherwise make the same mistake.
    do
        local src, dst = db.gf_party, db.gf_raid
        src.showName, dst.showName = false, true
        src.hpTextLeftAbsorbIcon, dst.hpTextLeftAbsorbIcon = nil, true
        src.powerFullValueShort, dst.powerFullValueShort = nil, true
        src.frameScaleManual, dst.frameScaleManual = nil, 125
        src.hpTextLeftFontSize, dst.hpTextLeftFontSize = nil, 21
        src.threatTextColorCurve, dst.threatTextColorCurve = nil, true
        src.dispelBorderEnabled, dst.dispelBorderEnabled = nil, true
        src.hlOverride, dst.hlOverride = true, true
        src.hlPrioEnabled, dst.hlPrioEnabled, src.hlPrioOrder, dst.hlPrioOrder = nil, nil, nil, nil
        src.highlightPrioEnabled, dst.highlightPrioEnabled = false, true
        src.highlightPrioOrder, dst.highlightPrioOrder = { "dispel", "aggro" }, { "aggro", "dispel" }
        local policy = GF.BlessingPriorities
        if policy then
            for key in pairs(policy.Defaults) do src[key], dst[key] = nil, true end
        end
        local initial = DeepCopy(src)
        Copy("party", "raid", Only("texts"))
        Check(dst.showName == false and dst.hpTextLeftAbsorbIcon == nil and dst.powerFullValueShort == nil
            and dst.frameScaleManual == 125 and dst.hpTextLeftFontSize == 21, "sparse Texts leaked or retained overrides")
        Copy("party", "raid", Only("status"))
        Check(dst.threatTextColorCurve == nil and dst.dispelBorderEnabled, "sparse Status leaked or retained overrides")
        Copy("party", "raid", Only("highlight"))
        Check(dst.dispelBorderEnabled == nil and dst.highlightPrioEnabled == false and dst.highlightPrioOrder[1] == "dispel"
            and dst.highlightPrioOrder ~= src.highlightPrioOrder, "Highlight missed its legacy fields or shared the table")
        Copy("party", "raid", Only("bars"))
        if policy then for key in pairs(policy.Defaults) do Check(dst[key] == true, "Bars touched " .. key) end end
        Copy("party", "raid", Only("layout"))
        Check(dst.frameScaleManual == nil and dst.hpTextLeftFontSize == nil, "sparse Layout left a manual value")
        if policy then for key in pairs(policy.Defaults) do Check(dst[key] == nil, "Layout retained " .. key) end end
        Check(Changed(initial, src) == 0, "Party mutated while copying a sparse profile")
        Restore(base)
        src.spellIndicators, dst.spellIndicators = nil, { specs = { one = { old = true } }, style = { alpha = .5 } }
        src.auras.iconZoom = .54
        Copy("party", "raid", Only("aurastyle"))
        Check(src.spellIndicators == nil and dst.spellIndicators.specs.one.old and dst.auras.iconZoom == .54,
            "Aura style wrote the source or replaced tracked spells")
        Copy("party", "raid", Only("features"))
        Check(not (dst.spellIndicators.specs and dst.spellIndicators.specs.one), "an empty source kept tracked spells")
        src.auras, dst.auras.buff.enabled, dst.auras.iconZoom = nil, true, .43
        Copy("party", "raid", Only("auras"))
        Check(src.auras == nil and not dst.auras.buff.enabled and dst.auras.iconZoom == .43, "empty Aura options lost style")
        Restore(base)
        db.player.key, db.player.copy, db.player.value = 11, 12, 13
        db.target.showName = not db.player.showName
        Copy("target", "player", Only("texts"))
        Check(db.player.key == 11 and db.player.copy == 12 and db.player.value == 13, "Texts contains comment words")
        for _, flag in ipairs({ true, false, "inherit" }) do
            db.target.opacityEnabled, db.player.opacityEnabled = flag, not flag
            if flag == "inherit" then db.target.opacityEnabled, db.player.opacityEnabled = nil, true end
            db.target.hpBgAlpha, db.target.powerBarAlpha = .26, .31
            Copy("target", "player", Only("opacity"))
            local one = mw.core.UF.Config.CompileSpec("target", {}, false)
            local two = mw.core.UF.Config.CompileSpec("player", {}, false)
            Check(db.player.opacityEnabled == db.target.opacityEnabled and one.backgroundAlpha == two.backgroundAlpha
                and one.power.alpha == two.power.alpha, "copied opacity is inactive")
        end
        Restore(base)
    end
    -- Options keep the destination's appearance, even before its first legacy migration.
    do
        local auras = db.auras3
        auras.customContainers.perUnit.target = nil
        local style = { iconZoom = .19, alpha = .63, showStacks = false, stackSize = 17, size = 27 }
        auras.customDisplays = { perUnit = { target = { override = true, items = {
            { placed = style, frame = { alpha = .42 } },
        } } } }
        Copy("player", "target", Only("auras"))
        local item = auras.customContainers.perUnit.target.items[1]
        Check(item and item.frame and item.frame.alpha == .42 and item.placed.iconZoom == .19 and item.placed.alpha == .63
            and item.placed.showStacks == false and item.placed.stackSize == 17 and item.placed.size == 27, "Aura options lost legacy style")
        Restore(base)
    end

    do
        local party, raid, priority = db.gf_party, db.gf_raid, GF.GetPriorityConf()
        local function CheckPowerCopy(shared)
            raid.barStyle = { barTexture = true, barBackgroundTexture = true }
            raid.barTexture, raid.barBackgroundTexture = "Solid", "Flat"
            raid.powerBarTexture, raid.powerBarBgTexture = nil, nil
            party.powerBarTexture, party.powerBarBgTexture = nil, nil
            db.bars.powerBarTexture, db.bars.powerBarBgTexture = shared, shared
            mw.core.ApplyService.NoteWrite()
            local source = GF.CompileSpecFromConf("raid", raid)
            local function CheckSpec(profile)
                local _, _, _, shown = M.FramePicture.Size("priority", profile)
                Check(shown.power.texture == source.power.texture, "Priority power did not follow the copied Raid bar")
                Check(shown.power.backgroundTexture == source.power.backgroundTexture, "Priority power background did not follow Raid")
            end
            Plan.Begin()
            local _, planned = Plan.Trial("raid", "priority", Only("bars"))
            CheckSpec(planned)
            Copy("raid", "priority", Only("bars"))
            CheckSpec()
            if shared ~= "" then Check(priority.powerBarTexture == nil, "Priority pinned an explicit shared texture") end
            Restore(base)
        end
        CheckPowerCopy("")
        CheckPowerCopy("Flat")
        local function CheckPowerExport(dst, shared, own, inheritBackground)
            db.general.barTexture, db.general.barBackgroundTexture = "MSUF Lucent", "RaidHP"
            db.bars.powerBarTexture, db.bars.powerBarBgTexture = shared, shared
            party.powerBarTexture, party.powerBarBgTexture = nil, nil
            party.barStyle = { barTexture = false, barBackgroundTexture = false }
            priority.barTexture, priority.barBackgroundTexture = "Solid", "Flat"
            priority.powerBarTexture, priority.powerBarBgTexture = own, own
            if inheritBackground then
                party.barTexture, party.barBackgroundTexture = "MSUF Lucent", ""
                party.barStyle = { barTexture = true, barBackgroundTexture = true }
                priority.barBackgroundTexture = nil
            end
            mw.core.ApplyService.NoteWrite()
            GF.InvalidateCompiledSpecs("party")
            local _, _, _, shown = M.FramePicture.Size("priority")
            local front, back = shown.power.texture, shown.power.backgroundTexture
            local background = shown.backgroundTexture or GF.CompileSpecFromConf("party", party).backgroundTexture
            local function CheckSpec(conf)
                local spec = GF.CompileSpecFromConf(dst, conf)
                Check(spec.backgroundTexture == background, dst .. " changed Priority's inherited health background")
                if own == "" then Check(conf.powerBarBgTexture == "", dst .. " lost explicit background follow") end
                Check(spec.power.texture == front, dst .. " lost Priority's inherited power texture")
                Check(spec.power.backgroundTexture == back, dst .. " lost Priority's inherited power background")
                if shared ~= "" and own == nil then
                    Check(conf.powerBarTexture == nil and conf.powerBarBgTexture == nil, dst .. " pinned a shared power texture")
                end
            end
            Plan.Begin()
            local _, planned = Plan.Trial("priority", dst, Only("bars"))
            CheckSpec(Conf(planned, dst))
            Copy("priority", dst, Only("bars"))
            CheckSpec(Conf(db, dst))
            Restore(base)
        end
        CheckPowerExport("raid", "")
        CheckPowerExport("party", "")
        CheckPowerExport("raid", "RaidPower")
        CheckPowerExport("raid", "", "")
        for _, dst in ipairs({ "party", "raid" }) do
            CheckPowerExport(dst, "", nil, true)
            CheckPowerExport(dst, "", "", true)
        end
        db.bars.barOutlineThickness = 2
        db.general.barOutlineColorR, db.general.barOutlineColorG, db.general.barOutlineColorB = 0, 0, 0
        db.bars.barOutlineClassColor = nil
        party.barStyle = { barOutlineThickness = true, barOutlineClassColor = true, barOutlineColorR = true, barOutlineColorG = true, barOutlineColorB = true }
        party.barOutlineThickness, party.barOutlineClassColor = 7, true
        party.barOutlineColorR, party.barOutlineColorG, party.barOutlineColorB = .8, 0, 0
        raid.barStyle, raid.barOutlineThickness = { barOutlineThickness = false }, 6
        priority.barOutlineThickness = nil
        Plan.Begin()
        local n, trial = Plan.Trial("raid", "priority", Only("bars"))
        Check(n > 0 and trial.gf_priority.barOutlineThickness == 2 and priority.barOutlineThickness == nil,
            "Priority preview missed the inherited Raid outline")
        local _, _, _, spec = M.FramePicture.Size("priority", trial)
        Check(spec.border.thickness == 2 and not spec.border.classColor and spec.border.r == 0 and spec.border.g == 0 and spec.border.b == 0,
            "Priority preview kept Party's outline color")
        Copy("raid", "priority", Only("bars"))
        Check(priority.barOutlineThickness == GF.GetBarOutlineThickness("raid") and GF.GetBarOutlineThickness("party") == 7,
            "Priority kept Party's outline")
        Restore(base)

        party.fontOverride, raid.fontOverride = false, true
        party.fontStyle = { nameColorMode = true, nameColorR = true, nameColorG = true, nameColorB = true, nameFormat = false }
        raid.fontStyle = { nameColorMode = false, fontTextAlpha = false }
        party.nameColorMode, party.nameColorR, party.nameColorG, party.nameColorB = "CUSTOM", .13, .37, .71
        Copy("party", "raid", Only("texts"))
        local r, g, b = GF.ResolveNameColor("raid")
        Check(r == .13 and g == .37 and b == .71 and raid.fontStyle.nameColorR and raid.fontStyle.nameFormat == false
            and raid.fontOverride and raid.fontStyle.fontTextAlpha == false, "Texts lost name ownership or changed Font")
        party.fontStyle.nameColorMode = false
        Copy("party", "raid", Only("font"))
        Check(mw.core.UF.FontKeyOwned(raid, "nameColorMode"), "Font changed Texts ownership")
        Restore(base)

        party.width, party.height, party.frameScaleMode, party.frameScaleManual = 120, 40, "manual", 150
        Copy("party", "priority", Only("layout"))
        Check(priority.width == 180 and priority.height == 60, "Priority ignored scaled Party dimensions")
        raid.layoutTiersEnabled, raid.frameScaleMode, raid.frameScaleManual = true, "manual", 125
        local tier, width, height = GF.GetLayoutTier("raid"), raid.width, raid.height
        raid[tier .. "Width"], raid[tier .. "Height"] = 98, 49
        Copy("raid", "priority", Only("layout"))
        Check(priority.width == 98 and priority.height == 49, "Priority missed the active Raid size tier")
        priority.width, priority.height = 157, 55
        Copy("priority", "raid", Only("layout"))
        local w, h = GF.GetScaledFrameMetrics("raid", nil, true)
        Check(w == 157 and h == 55 and raid.width == width and raid.height == height, "Priority wrote the wrong Raid size keys")
        Restore(base)
    end
    for _, chip in ipairs({ "size", "aurastyle" }) do
        local auras = db.auras3
        auras.customContainers.perUnit.target = nil
        auras.customDisplays = { perUnit = { target = { override = true, items = {
            { enabled = true, onlyOwn = true, spellIDs = "12345", auraType = "DEBUFF", placed = { size = 27 } },
            { enabled = false, includeSpellIDs = "23456" },
        } } } }
        Copy("player", "target", Only(chip))
        local items = auras.customContainers.perUnit.target.items
        Check(items[1] and items[1].enabled and items[1].filters.onlyMine and items[1].spellIDs == "12345"
            and items[1].auraType == "DEBUFF" and (chip == "size" or items[1].placed.size == 27)
            and items[2] and items[2].enabled == false and items[2].spellIDs == "23456",
            chip .. " lost legacy tracked spells or filters")
        Restore(base)
    end
    -- A detached Player bar saves "border off" as outline 0. That is no thickness: the copied frame keeps a border that shows
    -- when it is turned on, as from an attached Player bar. A 0 the player set on an attached bar still travels.
    for _, case in ipairs({ { true, 3, 0, 3 }, { true, 0, 0, 1 }, { false, 2, 0, 2 }, { false, 0, 0, 0 } }) do
        db.player.powerBarDetached, db.player.powerBarBorderEnabled, db.player.powerBarBorderThickness = case[1], false, case[2]
        db.bars.detachedPowerBarOutline, db.bars.powerBarBorderThickness = case[3], 1
        db.target.powerBarBorderEnabled, db.target.powerBarBorderThickness = false, 5
        Copy("player", "target", Only("power"))
        Check(db.target.powerBarBorderEnabled == false and db.target.powerBarBorderThickness == case[4],
            ("Player detached=%s border off thickness %d reached Target as %s"):format(tostring(case[1]), case[2],
                tostring(db.target.powerBarBorderThickness)))
        Restore(base)
    end
    db.player.powerBarDetached, db.bars.detachedPowerBarOutline = true, 4
    Copy("player", "target", Only("power"))
    Check(db.target.powerBarBorderEnabled == true and db.target.powerBarBorderThickness == 4,
        "a detached Player border did not travel with its thickness")
    Restore(base)
    local fields = M.UnitPage.CASTBAR_FIELDS
    local icon = fields.target.stylePrefix .. "IconFrameLevelOffset"
    db.player.portraitLevelOffset, db.player.detachedPowerBarFrameLevelOffset, db.general[fields.player.stylePrefix .. "IconFrameLevelOffset"] = 2, 3, 4
    db.target.portraitLevelOffset, db.target.detachedPowerBarFrameLevelOffset, db.general[icon] = 22, 23, 24
    Copy("player", "target", Only("size"))
    Check(db.target.portraitLevelOffset == 22 and db.target.detachedPowerBarFrameLevelOffset == 23 and db.general[icon] == 24,
        "Frame size changed draw order")
    for _, id in ipairs({ "portrait", "power", "castbar" }) do Copy("player", "target", Only(id)) end
    Check(db.target.portraitLevelOffset == 2 and db.target.detachedPowerBarFrameLevelOffset == 3 and db.general[icon] == 4,
        "Layer did not travel with its chip")
    Restore(base)
    -- A castbar value the source never set (automatic, global, manual width) replaces the destination's own. A key the
    -- defaults fill keeps the destination's value when an old profile lacks it.
    do
        local g, src, dst = db.general, fields.player.stylePrefix, fields.target.stylePrefix
        local look = { IconShape = "CIRCLE", IconFrameLevelOffset = 9, GlowMode = "OFF" }
        for _, color in ipairs({ "SpellNameColor", "TimeColor", "TargetNameColor" }) do
            look[color .. "R"], look[color .. "G"], look[color .. "B"] = .2, .3, .4
        end
        local sizes = { IconSize = 42, SpellNameFontSize = 23, TimeFontSize = 20 }
        for _, own in ipairs({ look, sizes }) do
            for key, value in pairs(own) do g[src .. key], g[dst .. key] = nil, value end
        end
        g[fields.player.match], g[fields.target.match] = nil, "unitframe"
        g[src .. "IconBorderStyle"], g[dst .. "IconBorderStyle"] = nil, "CASTBAR"
        local manual = Only("castbar")
        Copy("player", "target", manual)
        for key in pairs(look) do Check(g[dst .. key] == nil, "Castbar kept Target's own " .. key) end
        for key, value in pairs(sizes) do Check(g[dst .. key] == value, "Castbar without Frame size changed " .. key) end
        Check(g[fields.target.match] == "unitframe", "Castbar without Frame size changed the width mode")
        manual.size = true
        Copy("player", "target", manual)
        for key in pairs(sizes) do Check(g[dst .. key] == nil, "Castbar kept Target's own " .. key) end
        Check(g[fields.target.match] == nil, "Castbar kept Target's width mode over the manual width")
        Check(g[dst .. "IconBorderStyle"] == "CASTBAR", "a missing seeded key erased Target's border style")
        Plan.Begin()
        Check(Plan.Try("player", "target", manual) == 0, "a second castbar copy still finds changes")
        Restore(base)
        -- Offsets travel only between castbars that hang off their own frames. Player's gap from the Utility viewer stays
        -- out in both directions; only Retail and Forever have that anchor, a stale key on Classic changes nothing.
        local x, y, px, py = fields.target.offsetX, fields.target.offsetY, fields.player.offsetX, fields.player.offsetY
        local playerHalfGap = (tonumber(db.player.width) - tonumber(g[fields.player.w])) / 2
        for _, case in ipairs({ { "castbarPlayerAnchorToUtility", mw.core.Client.Family == "Mainline" }, { fields.target.detached, true }, { nil, false } }) do
            local key, stays = case[1], case[2]
            if key then g[key] = true end
            g[px], g[py], g[x], g[y] = 0, 0, 65, -15
            Copy("player", "target", manual)
            Check(g[x] == (stays and 65 or playerHalfGap) and g[y] == (stays and -15 or 0), tostring(key) .. ": Target's castbar moved to " .. g[x] .. ", " .. g[y])
            g[px], g[py], g[x], g[y] = 0, 0, 35, -45
            Copy("target", "player", Only("size"))
            Check(g[px] == (stays and 0 or 35 - playerHalfGap) and g[py] == (stays and 0 or -45), tostring(key) .. ": Player's castbar moved to " .. g[px] .. ", " .. g[py])
            Restore(base)
        end
    end
    local party, raid = db.gf_party, db.gf_raid
    for _, both in ipairs({ false, true }) do
        local manual = Only("bars")
        manual.highlight = both
        db.bars.barOutlineClassColor = false
        party.hlOverride, party.barStyle, party.barOutlineClassColor = nil, nil, nil
        raid.hlOverride, raid.barStyle, raid.barOutlineClassColor = true, { barOutlineClassColor = false }, true
        Copy("party", "raid", manual)
        Check(not GF.CompileSpecFromConf("raid", raid).border.classColor and not mw.core.UF.BarKeyOwned(raid, "barOutlineClassColor"),
            "Missing source key reactivated Raid's class outline")
        Restore(base)
    end
    db.player.healthBarTexture = "Solid"
    Copy("player", "party", Only("health"))
    party.barBackgroundTexture, party.barStyle.barBackgroundTexture = "Flat", false
    Copy("party", "raid", Only("bars"))
    Check(raid.barTexture == "Solid" and M.GlobalPage.GroupEntryOwnsTextures(raid, "barTexture")
        and not M.GlobalPage.GroupEntryOwnsTextures(raid, "barBackgroundTexture"), "Group copy lost the foreground override")
    party.barStyle.barTexture, party.barStyle.barBackgroundTexture = false, true
    Copy("party", "raid", Only("bars"))
    Check(raid.barBackgroundTexture == "Flat" and M.GlobalPage.GroupEntryOwnsTextures(raid, "barBackgroundTexture")
        and not M.GlobalPage.GroupEntryOwnsTextures(raid, "barTexture"), "Group copy lost the background override")
    Restore(base)
    -- "Health and power bars" carries the look of the bars (absorbs, heal prediction, gradient, gloss, maximum-health loss) and "Highlight
    -- and aggro" what the borders mark: each chip leaves the other's part of the destination, also under the switch both share.
    for _, switch in ipairs({ true, false }) do
        local look = { enableAbsorbBar = true, absorbBarOpacity = .37, healAbsorbEnabled = true, healPredEnabled = true, healPredictionBarOpacity = .41,
            enableGradient = true, gradientStrength = .77, healthGlossEnabled = true, healthGlossStrength = .66, tempMaxHealthEnabled = true,
            tempMaxHealthOpacity = .55 }
        local marks = { aggroOutlineMode = 1, dispelOutlineMode = 1, highlightPrioEnabled = true, barOutlineColorA = .45, barOutlineLayer = 3 }
        local function Other(value)
            if type(value) == "boolean" then return not value end
            return value + (value < 1 and .2 or 1)
        end
        local function Owned(conf, key)
            return (key:find("[Gg]radient") and mw.core.UF.GradientKeyActive or mw.core.UF.BarKeyOwned)(conf, key)
        end
        party.hlOverride, party.barStyle, raid.hlOverride, raid.barStyle = true, nil, switch, nil
        for _, list in ipairs({ look, marks }) do
            for key, value in pairs(list) do
                party[key], raid[key] = value, Other(value)
                if not switch then raid.barStyle = raid.barStyle or {} raid.barStyle[key] = true end
            end
        end
        local kept = Snapshot()
        for chip, lists in pairs({ bars = { look, marks }, highlight = { marks, look } }) do
            local owned = {}
            for key in pairs(lists[2]) do owned[key] = Owned(raid, key) end
            Copy("party", "raid", Only(chip))
            for key, value in pairs(lists[1]) do
                Check(raid[key] == value and Owned(raid, key) == Owned(party, key), chip .. " does not carry " .. key)
            end
            for key, value in pairs(lists[2]) do
                Check(raid[key] == Other(value) and Owned(raid, key) == owned[key], chip .. " also carries " .. key)
            end
            local spec = GF.CompileSpecFromConf("raid", raid)
            local prediction = spec.prediction
            Check(prediction.absorb == (chip == "bars") and prediction.heal == (chip == "bars")
                and spec.health.barGloss.enabled == (chip == "bars"), chip .. " alone draws Party's absorbs, heal prediction or gloss wrongly on Raid")
            Restore(kept)
        end
        Restore(base)
    end
    party.reverseFill, party.verticalFillBars, party.healthTenths, party.powerFillDirection, party.powerTenths = true, true, nil, nil, nil
    raid.reverseFill, raid.verticalFillBars, raid.healthTenths, raid.powerFillDirection, raid.powerTenths = false, false, true, "tb", true
    Copy("party", "raid", Only("highlight"))
    Check(not raid.reverseFill and not raid.verticalFillBars and raid.healthTenths and raid.powerFillDirection == "tb" and raid.powerTenths,
        "Highlight changed group fill")
    Copy("party", "raid", Only("bars"))
    Check(raid.reverseFill and raid.verticalFillBars and raid.healthTenths == nil and raid.powerFillDirection == nil and raid.powerTenths == nil,
        "Group bar copy left an old fill override")
    Restore(base)
    local directions = { powerGradientDirUp = true, powerGradientDirDown = false, powerGradientDirLeft = false,
        powerGradientDirRight = false, powerGradientDirection = "UP" }
    party.barStyle, party.hlOverride, party.enablePowerGradient = { enablePowerGradient = true }, false, true
    for key, value in pairs(directions) do party[key], party.barStyle[key], raid[key] = value, true, not value end
    Copy("party", "raid", Only("bars"))
    local gradient = mw.core.UF.ResolveBarGradient(raid, db.general, "enablePowerGradient")
    Check(gradient.enabled and gradient.up and not gradient.right, "Raid did not draw an upward power gradient")
    for key, value in pairs(directions) do
        Check(raid[key] == value and mw.core.UF.GradientKeyActive(raid, key), "Group copy missed " .. key)
    end
    Restore(base)
    local priority = GF.GetPriorityConf()
    local adapter = M.EditorShell.Module("groupframes").adapter
    Check(listed.priority and Plan.IsGroup("priority") and adapter.HeaderAction("priority", {}), "Missing Priority card or Copy button")
    local original = DeepCopy(party)
    local beforeEnabled, beforePlacement = priority.enabled, priority.anchorMode
    db.player.healthBarTexture, priority.width, priority.barTexture = "Solid", 157, "Flat"
    Copy("player", "priority", Only("health"))
    Check(priority.barTexture == "Solid" and priority.width == 157, "Unit copy missed Priority")
    Copy("priority", "raid", Only("layout"))
    Check(raid.width == 157 and Changed(original, party) == 0, "Priority copy used Party")
    Copy("raid", "priority", Only("bars"))
    Check(priority.barTexture == nil and Changed(original, party) == 0, "Group copy used Party instead of Priority")
    priority.barTexture, priority.barOutlineClassColor = "Solid", false
    Copy("priority", "target", Only("health"))
    Check(db.target.healthBarTexture == "Solid" and db.target.barOutlineClassColor == false and Changed(original, party) == 0,
        "Priority did not export its appearance")
    Check(priority.enabled == beforeEnabled and priority.anchorMode == beforePlacement, "Priority placement or enable changed")
    Restore(base)

    -- Spell names and specs are identities, even when a name looks like a geometry key.
    local own = { enabled = true, placed = { anchor = "BOTTOM", x = 8, y = 9 } }
    party.spellIndicators.specs = { one = { shared = { enabled = true, placed = { x = 17, y = 21 } }, extra = own }, two = { extra = own } }
    raid.spellIndicators.specs = { one = { shared = { enabled = false, placed = { x = 4 } }, Size = DeepCopy(own) }, three = { extra = DeepCopy(own) } }
    Copy("party", "raid", Only("layout"))
    local specs = raid.spellIndicators.specs
    Check(not specs.one.extra and not specs.two and Changed(specs.one.Size, own) == 0 and Changed(specs.three.extra, own) == 0
        and specs.one.shared.enabled == false and specs.one.shared.placed.x == 17 and specs.one.shared.placed.y == 21,
        "Layout changed unmatched spells or failed to place the matching spell")
    Restore(base)

    party.barTexture, party.barTextureOverride, party.barStyle = "Solid", true, nil
    party.barBgTexture, party.barBackgroundTexture, priority.barTexture = "Flat", nil, nil
    local inherited = GF.CompileSpecFromConf("party", party).texture
    local before = DeepCopy(party)
    Copy("priority", "party", Only("bars"))
    Check(Changed(before, party) == 0 and GF.CompileSpecFromConf("party", party).texture == inherited,
        "Priority erased its inherited appearance")
    Copy("priority", "raid", Only("bars"))
    Check(raid.barTexture == "Solid" and raid.barBackgroundTexture == "Flat" and GF.CompileSpecFromConf("raid", raid).texture == inherited,
        "Priority did not export its inherited textures")
    Copy("priority", "target", Only("health"))
    Check(db.target.healthBarTexture == "Solid", "Priority did not export its inherited foreground to a unit")
    Restore(base)

    db.general.barTexture = "Solid"
    party.barTexture, party.barStyle = "Solid", { barTexture = true }
    raid.barTexture, raid.barStyle = "Flat", { barTexture = false }
    Copy("priority", "raid", Only("bars"))
    Check(raid.barTexture == "Flat" and raid.barStyle.barTexture == false and GF.ResolveBarTexture("raid") == GF.ResolveBarTexture("party"),
        "Priority replaced Raid's matching shared texture with a local override")
    Restore(base)

    party.width, party.height, party.frameScaleMode, party.frameScaleManual = 120, 40, "manual", 150
    priority.width, priority.height = 0, 0
    Check(M.FramePicture.Size("priority") == 180, "Priority did not inherit Party's scaled width")
    Copy("priority", "party", Only("layout"))
    Check(party.width == 120 and party.height == 40 and M.FramePicture.Size("party") == 180, "Priority scaled Party twice")
    raid.frameScaleMode, raid.frameScaleManual = "manual", 125
    Copy("priority", "raid", Only("layout"))
    local w, _, h = M.FramePicture.Size("raid")
    Check(raid.width == 144 and raid.height == 48 and w == 180 and h == 60, "Priority ignored Raid's scale")
    Restore(base)

    party.hlOverride, party.barStyle, party.barOutlineThickness, party.highlightBorderThickness = true, nil, 7, 9
    raid.hlOverride, raid.barStyle, raid.barOutlineThickness, raid.highlightBorderThickness = true, nil, 3, 4
    Check(M.GroupPage.SyncLookToAllGroups("party"), "Group sync failed")
    local border = GF.CompileSpecFromConf("raid", raid).border
    Check(border.thickness == 7 and border.highlightThickness == 9, "Sync look skipped border thickness")
    Restore(base)
    -- An older profile's own power text color, which the frame reads before the current one, travels with its owner.
    db.general.colorPowerTextByType = false
    party.fontOverride, party.fontStyle, party.powerTextColorByType = nil, { powerTextColorByType = true }, true
    raid.fontOverride, raid.fontStyle, raid.powerTextColorByType, raid.colorPowerTextByType = nil, nil, nil, nil
    Copy("party", "raid", Only("font"))
    local ByType = mw.core.UF.Shared.ResolvePowerTextColorByType
    Check(ByType(db.general, raid), "Font from Party lost the power text color of an older profile")
    db.player.fontOverride, db.player.fontStyle, db.player.powerTextColorByType = nil, { powerTextColorByType = true }, true
    db.target.fontOverride, db.target.fontStyle, db.target.powerTextColorByType = nil, nil, nil
    Copy("player", "target", Only("texts"))
    Check(ByType(db.general, db.target), "Texts from Player lost the power text color of an older profile")
    Restore(base)

    priority.width, priority.height = 5, 4
    local liveW, liveH = GF.GetPriorityFrameMetrics("party")
    local pictureW, _, pictureH = M.FramePicture.Size("priority")
    Copy("priority", "raid", Only("layout"))
    Check(pictureW == liveW and pictureH == liveH and liveW == 20 and liveH == 10 and raid.width == 40 and raid.height == 16,
        "Priority minimum size disagrees with the picture or Raid bounds")
    priority.width, priority.height = 500, 200
    Copy("priority", "raid", Only("layout"))
    Check(raid.width == 400 and raid.height == 200, "Priority exceeded Raid's maximum size")
    Restore(base)
end

local sliders = {}
local function HighlightSlider(scope)
    local slider = sliders[scope]
    if not slider then
        slider = M.EditorSpecs.rows["menu2.opt.bars.global.highlight.border.thickness"]({ unit = scope, width = 240 })
        sliders[scope] = slider
    end
    return slider.invoke(slider.row.get)
end

do
    local player, target = db.player, db.target
    db.general.highlightBorderThickness, db.general.hlAggroSize = nil, nil
    db.bars.barOutlineThickness = 2
    target.barOutlineThickness, target.barStyle = 2, { barOutlineThickness = true }
    Plan.Run({ { "player", "target" } }, Only("texts"), "Copy test")
    db.bars.barOutlineThickness = 6
    Check(mw.core.UF.Config.CompileSpec("target", {}, false).border.thickness == 2, "Texts removed an equal owned outline")
    db.bars.barOutlineThickness = 2
    player.barOutlineThickness, player.highlightBorderThickness = 5, 5
    player.barStyle = { barOutlineThickness = true, highlightBorderThickness = true }
    Plan.Run({ { "player", "target" } }, Only("health"), "Copy test")
    local drawn = mw.core.UF.Config.CompileSpec("target", {}, false).border.highlightThickness
    Check(drawn == 5 and HighlightSlider("target") == drawn, "Target slider reads " .. HighlightSlider("target") .. ", drew " .. drawn)
    Restore(base)
end

local function BorderSelections()
    local texts, health = Only("texts"), Only("health")
    local textsSize, healthSize = Only("texts"), Only("health")
    textsSize.size, healthSize.size = true, true
    return { texts, textsSize, health, healthSize, ALL }
end

local function SweepBorders()
    -- Exercise the real Trial/Run and their settlement on just the border profile. The window cases below
    -- run the complete category writers, refresh, history and per-chip counts.
    local profile = { player = db.player, target = db.target, gf_party = db.gf_party, general = db.general, bars = db.bars }
    for _, conf in pairs(profile) do
        for key in pairs(conf) do conf[key] = nil end
    end
    -- A missing mode enables the legacy Dispel border. This fixture counts only outline and highlight changes.
    profile.general.dispelOutlineMode = 0
    local function Finish(_, _, _, _, settle) settle() return true end
    local model = {
        UnitEditorOverrides = { BorderValues = M.UnitEditorOverrides.BorderValues, SetBorders = M.UnitEditorOverrides.SetBorders,
            CrossCopy = function(_, _, _, _, _, settle) settle() return 1 end },
        UnitPage = { CopyUnitInto = Finish, CopyUnitSettings = Finish, EnsureUnitDB = M.UnitPage.EnsureUnitDB,
            CASTBAR_FIELDS = {}, AURA_COPY_UNITS = {} },
        AurasParts = M.AurasParts,
        GlobalBarsParts = M.GlobalBarsParts,
        EnsureDB = function() return profile end,
        FramePicture = { Size = function() return 100, 40, 40 end },
        RunWithHistory = function(_, _, run) return run() end,
        BlockCombatAction = M.BlockCombatAction,
    }
    assert(loadfile(root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Model/MSUF_Menu2_Model_CopyPlan.lua"))(
        "Options", { MSUF2 = model, GF = GF })
    local plan, cases = model.CopyPlan, 0
    local function Set(conf, outline, highlight)
        conf.barOutlineThickness = outline or nil
        conf.highlightBorderThickness, conf.hlAggroSize = highlight or nil, highlight or nil
        conf.barStyle = { barOutlineThickness = outline and true or nil,
            highlightBorderThickness = highlight and true or nil, hlAggroSize = highlight and true or nil }
    end
    local function Stored(conf, key, value, inherited)
        local mark = conf.barStyle and conf.barStyle[key]
        if value == inherited then return conf[key] == nil and mark == nil end
        return conf[key] == value and mark == true
    end
    -- Compile each distinct input once per shared configuration. This gives the sweep an independent
    -- renderer value even when an owned value happens to match a shared default.
    local function Draw(scope, choice, cache)
        if not cache[choice] then
            local conf = Conf(profile, scope)
            Set(conf, choice[1], choice[2])
            local spec = Plan.IsGroup(scope) and GF.CompileSpecFromConf(scope, conf) or mw.core.UF.Config.CompileSpec(scope, {}, false)
            cache[choice] = { spec.border.thickness, math.max(1, spec.border.highlightThickness) }
        end
        return unpack(cache[choice])
    end
    local function Case(pair, manual, source, target, outline, highlight)
        local src, dst = pair[1], pair[2]
        local group = Plan.IsGroup(dst)
        local scope = group and "gf_" .. dst or dst
        local from, to = Conf(profile, src), profile[scope]
        Set(from, source[1], source[2])
        Set(to, target[1], target[2])
        local before = DeepCopy(to)
        local total, trial = plan.Trial(src, dst, manual)
        local untouched = Changed(before, to) == 0 and trial and trial[scope] ~= to
        local ran = plan.Run({ pair }, manual, "Copy sweep")
        local agrees = untouched and ran == 1 and trial and Changed(trial[scope], to) == 0 and plan.Changes(trial) == 0
        local actual, glow = model.UnitEditorOverrides.BorderValues(scope, to)
        local slider = HighlightSlider(scope)
        local inherited = db.bars.barOutlineThickness or (group and 2 or 1)
        local fallback = db.general.highlightBorderThickness or (group and db.general.hlAggroSize) or outline
        local changed = Changed(before, to)
        local laterOutline, laterHighlight
        local stored
        if manual.health then
            stored = Stored(to, "barOutlineThickness", outline, inherited)
                and Stored(to, "highlightBorderThickness", highlight, fallback) and Stored(to, "hlAggroSize", highlight, fallback)
            laterOutline, laterHighlight = outline == inherited and 6 or outline, highlight == fallback and 9 or highlight
        else
            stored = changed == 0
            laterOutline, laterHighlight = target[1] or 6, target[2] or 9
            glow = math.max(1, glow)
        end
        db.bars.barOutlineThickness, db.general.highlightBorderThickness = 6, 9
        local later, updated = model.UnitEditorOverrides.BorderValues(scope, to)
        cases = cases + 1
        local reason = (total < 0 or total ~= changed) and "count" or not agrees and "trial"
            or (actual ~= outline or glow ~= highlight) and "draw" or slider ~= glow and "slider"
            or (actual < 0 or actual > 8 or glow < 1 or glow > 30) and "range" or not stored and "storage"
            or (later ~= laterOutline or updated ~= laterHighlight) and "inheritance"
        if reason then
            error(string.format("%s to %s case %d: %s, drew %d/%d wanted %d/%d, slider %d, total/changed %d/%d",
                src, dst, cases, reason, actual, glow, outline, highlight, slider, total, changed))
        end
    end
    local values, choices, selections = { false, 0, 3, 8 }, {}, BorderSelections()
    for _, outline in ipairs(values) do
        for _, highlight in ipairs(values) do choices[#choices + 1] = { outline, highlight } end
    end
    for _, pair in ipairs({ { "player", "target" }, { "player", "party" }, { "party", "player" } }) do
        for _, shared in ipairs({ false, 2, 5 }) do
            for _, glow in ipairs({ false, 2, 7 }) do
                for _, legacy in ipairs({ false, 5 }) do
                    local sources, targets = {}, {}
                    db.general.hlAggroSize = legacy or nil
                    for _, source in ipairs(choices) do
                        for _, target in ipairs(choices) do
                            for _, manual in ipairs(selections) do
                                db.bars.barOutlineThickness, db.general.highlightBorderThickness = shared or nil, glow or nil
                                if manual.health then
                                    Case(pair, manual, source, target, Draw(pair[1], source, sources))
                                else
                                    Case(pair, manual, source, target, Draw(pair[2], target, targets))
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    Restore(base)
    print(string.format("%s: %d border cases", flavor, cases))
    Check(cases == 69120, "incomplete border sweep")
end
SweepBorders()
do
    local UP, UF = M.UnitPage, mw.core.UF
    local player, target = UP.EnsureUnitDB("player"), UP.EnsureUnitDB("target")
    target.absorbBarHeight, target.barStyle = 17, { absorbBarHeight = true }
    player.absorbBarHeight, player.barStyle, player.hlOverride = nil, nil, nil
    player.portraitPlacement, player.portraitDetachedPoint, player.portraitDetachedTo = "DETACHED", "LEFT", "LEFT"
    target.portraitPlacement, target.portraitDetachedPoint, target.portraitDetachedTo = "DETACHED", "LEFT", "RIGHT"
    Plan.Begin()
    Plan.Run({ { "player", "target" } }, Only("health"), "Copy test")
    Check(target.absorbBarHeight == 17 and UF.BarKeyOwned(target, "absorbBarHeight"),
        "Health bar from Player took Target's own absorb height away")
    -- Also when Target owns it through its whole-frame switch.
    target.absorbBarHeight, target.barStyle, target.hlOverride = 17, nil, true
    Plan.Begin()
    Plan.Run({ { "player", "target" } }, Only("health"), "Copy test")
    Check(target.absorbBarHeight == 17 and UF.BarKeyOwned(target, "absorbBarHeight"),
        "Health bar from Player took the absorb height Target owns through its switch away")
    -- Only for settings the bar switch governs (M.BarsScopeKeys): no marks for portrait offsets, icon sizes or text
    -- positions.
    local marks = 0
    for key in pairs(target.barStyle or {}) do
        marks = marks + 1
        Check(M.BarsScopeKeys[key], "Health bar from Player marked Target's " .. key .. ", which the bar switch does not govern")
    end
    print(string.format("%s: Health bar from Player kept %d bar marks of Target", flavor, marks))
    Restore(base)
    -- Identical outlines leave the highlight inherited even when the slider falls back to a different value.
    M.GlobalPage.Bars().barOutlineThickness = 5
    db.general.highlightBorderThickness, db.general.hlAggroSize = nil, nil
    target.healthBarTexture = player.healthBarTexture
    for _, conf in ipairs({ player, target }) do
        conf.barOutlineThickness, conf.highlightBorderThickness, conf.hlAggroSize = nil, nil, nil
        conf.barStyle, conf.hlOverride = nil, false
    end
    local initial = UF.Config.CompileSpec("target", {}, false).border.highlightThickness
    Plan.Begin()
    local identical = Plan.Try("player", "target", Only("health"))
    Plan.Run({ { "player", "target" } }, Only("health"), "Copy test")
    db.general.highlightBorderThickness = 8
    local updated = UF.Config.CompileSpec("target", {}, false).border.highlightThickness
    Check(initial == 5 and identical == 0 and target.highlightBorderThickness == nil and target.hlAggroSize == nil
        and not UF.BarKeyOwned(target, "highlightBorderThickness") and not UF.BarKeyOwned(target, "hlAggroSize") and updated == 8,
        string.format("Identical Health bar copy counted %d changes, Target drew %s then %s, expected 0 changes and 5 then 8", identical, initial, updated))
    Restore(base)
    -- Health bar carries both thicknesses even without Frame size. Other chips keep the original pair.
    player.barOutlineThickness, player.highlightBorderThickness, player.hlAggroSize = 5, 7, 7
    player.barStyle = { barOutlineThickness = true, highlightBorderThickness = true, hlAggroSize = true }
    local original = UF.Config.CompileSpec("target", {}, false).border.highlightThickness
    local beforeHighlight = Snapshot()
    Plan.Begin()
    for _, id in ipairs({ "texts", "health" }) do
        local count, trial = Plan.Trial("player", "target", Only(id))
        Plan.Run({ { "player", "target" } }, Only(id), "Copy test")
        local border = UF.Config.CompileSpec("target", {}, false).border
        local copied = id == "health"
        local expected = copied and 7 or original
        Check(original == 2 and border.thickness == (copied and 5 or 2) and border.highlightThickness == expected
            and HighlightSlider("target") == expected and Plan.Changes(beforeHighlight) == count
            and target.highlightBorderThickness == (copied and 7 or nil) and target.hlAggroSize == (copied and 7 or nil)
            and UF.BarKeyOwned(target, "highlightBorderThickness") == copied and UF.BarKeyOwned(target, "hlAggroSize") == copied
            and Plan.Changes(trial) == 0, id .. " drew highlight " .. tostring(border.highlightThickness) .. ", expected " .. expected)
        Restore(beforeHighlight)
    end
    Restore(base)
    local party, raid = db[GF.GetConfigDBKey("party")], db[GF.GetConfigDBKey("raid")]
    -- The slider writes both keys. The border compiler prefers highlightBorderThickness.
    raid.highlightBorderThickness, raid.hlAggroSize, raid.hlOverride = 7, 7, true
    party.highlightBorderThickness, party.hlAggroSize, party.hlOverride = 3, 3, true
    raid.barStyle, party.barStyle = { highlightBorderThickness = true, hlAggroSize = true }, {}
    Plan.Begin()
    Plan.Run({ { "party", "raid" } }, Only("highlight"), "Copy test")
    local thickness = GF.CompileSpecFromConf("raid", raid).border.highlightThickness
    Check(thickness == 7, "Raid highlight compiled at " .. tostring(thickness) .. " instead of 7 after copying Party's highlight")
    Check(raid.hlAggroSize == 7 and raid.highlightBorderThickness == 7, "the two Raid highlight size keys did not stay at 7")
    Check(raid.barStyle and raid.barStyle.highlightBorderThickness and raid.barStyle.hlAggroSize, "Raid lost its highlight size marks")
    Restore(base)
    -- Across families the Health bar chip carries both thickness keys and their ownership marks.
    player.highlightBorderThickness, player.hlAggroSize = 7, 7
    player.barStyle = { highlightBorderThickness = true, hlAggroSize = true }
    party.highlightBorderThickness, party.hlAggroSize = 3, 3
    party.barStyle = { highlightBorderThickness = false, hlAggroSize = false }
    Plan.Begin()
    local count, trial = Plan.Trial("player", "party", Only("health"))
    local after = Conf(trial, "party")
    Check(count > 0 and after.highlightBorderThickness == 7 and after.hlAggroSize == 7, "Player to Party missed thickness 7 in the preview")
    Plan.Run({ { "player", "party" }, { "player", "target" } }, Only("health"), "Copy test")
    Check(party.highlightBorderThickness == 7 and party.hlAggroSize == 7, "Player to Party did not change both thickness keys from 3 to 7")
    Check(UF.BarKeyOwned(party, "highlightBorderThickness") and UF.BarKeyOwned(party, "hlAggroSize"), "Party did not take ownership of thickness")
    Check(GF.CompileSpecFromConf("party", party).border.highlightThickness == 7, "Party did not draw Player's highlight thickness")
    Restore(base)
    -- Migrated Party profiles can own only the legacy thickness key.
    party.highlightBorderThickness, party.hlAggroSize, party.hlOverride, party.barStyle = nil, 7, true, nil
    db.general.highlightBorderThickness = nil
    Plan.Begin()
    local _, migrated = Plan.Trial("party", "player", Only("health"))
    Plan.Run({ { "party", "player" } }, Only("health"), "Copy test")
    local drawn = UF.Config.CompileSpec("player", {}, false).border.highlightThickness
    Check(drawn == 7 and player.highlightBorderThickness == 7 and player.hlAggroSize == 7
        and UF.BarKeyOwned(player, "highlightBorderThickness") and UF.BarKeyOwned(player, "hlAggroSize") and Plan.Changes(migrated) == 0,
        "Player drew " .. tostring(drawn) .. " after copying migrated Party thickness 7, expected both owned keys in preview and copy")
    Restore(base)
    -- After promoting a migrated Raid highlight to All frames, only groups inherit the legacy 5.
    db.general.highlightBorderThickness, db.general.hlAggroSize = nil, 5
    player.highlightBorderThickness, player.hlAggroSize, player.hlOverride, player.barStyle = nil, nil, false, nil
    party.highlightBorderThickness, party.hlAggroSize, party.hlOverride, party.barStyle = nil, nil, false, nil
    local expected = UF.Config.CompileSpec("player", {}, false).border.highlightThickness
    Plan.Begin()
    local _, promoted = Plan.Trial("player", "party", Only("health"))
    Plan.Run({ { "player", "party" } }, Only("health"), "Copy test")
    local actual = GF.CompileSpecFromConf("party", party).border.highlightThickness
    Check(expected == 2 and actual == expected and party.highlightBorderThickness == expected and party.hlAggroSize == expected
        and UF.BarKeyOwned(party, "highlightBorderThickness") and UF.BarKeyOwned(party, "hlAggroSize") and Plan.Changes(promoted) == 0,
        string.format("After promoting Raid's legacy 5, Party drew %s after copying Player's %s", tostring(actual), tostring(expected)))
    Restore(base)
    -- A disabled Player outline resolves to zero, below the highlight slider's minimum.
    db.general.highlightBorderThickness, db.general.hlAggroSize = nil, 5
    player.barOutlineThickness, player.barStyle = 0, { barOutlineThickness = true }
    beforeHighlight = Snapshot()
    Plan.Begin()
    local minimumCount, minimum = Plan.Trial("player", "party", Only("health"))
    Plan.Run({ { "player", "party" } }, Only("health"), "Copy test")
    actual = GF.CompileSpecFromConf("party", party).border.highlightThickness
    Check(actual == 1 and party.highlightBorderThickness == 1 and party.hlAggroSize == 1
        and HighlightSlider("gf_party") == 1 and Plan.Changes(beforeHighlight) == minimumCount
        and UF.BarKeyOwned(party, "highlightBorderThickness") and UF.BarKeyOwned(party, "hlAggroSize") and Plan.Changes(minimum) == 0,
        "Party drew " .. tostring(actual) .. " after copying Player's zero outline, expected both highlight keys at 1")
    Restore(base)
    -- Player's old outline matches Party's inherited highlight, but the copied outline does not.
    db.general.highlightBorderThickness, db.general.hlAggroSize = nil, 5
    M.GlobalPage.Bars().barOutlineThickness = 2
    player.barOutlineThickness, player.barStyle = 5, { barOutlineThickness = true }
    party.highlightBorderThickness, party.hlAggroSize, party.hlOverride, party.barStyle = nil, nil, false, nil
    Plan.Begin()
    local _, inherited = Plan.Trial("party", "player", Only("health"))
    Plan.Run({ { "party", "player" } }, Only("health"), "Copy test")
    drawn = UF.Config.CompileSpec("player", {}, false).border.highlightThickness
    Check(drawn == 5 and UF.ConfigScopedValue(player, M.GlobalPage.Bars(), "barOutlineThickness") == 2 and Plan.Changes(inherited) == 0,
        "First Party copy drew Player highlight " .. tostring(drawn) .. ", expected 5 over outline 2 in preview and copy")
    Restore(base)
    -- A governed size without a shared value keeps its owner too (Raid's aggro outline 7 after Highlight and aggro from
    -- a Party without custom settings).
    raid.hlAggroSize, raid.hlOverride, raid.barStyle = 7, true, nil
    party.hlOverride, party.barStyle, party.hlAggroSize = false, nil, nil
    db.general.hlAggroSize = nil
    Plan.Begin()
    Plan.Run({ { "party", "raid" } }, Only("highlight"), "Copy test")
    Check(raid.hlAggroSize == 7 and UF.BarKeyOwned(raid, "hlAggroSize"),
        "Highlight and aggro from Party took Raid's own aggro outline size away")
    Check(not raid.barStyle or raid.barStyle.hlAggroSize == nil, "Highlight added a mark to a legacy border")
    raid.barOutlineThickness, raid.highlightBorderThickness, raid.hlAggroSize = 2, 0, 7
    raid.barStyle = { barOutlineThickness = true, highlightBorderThickness = false, hlAggroSize = true }
    party.barOutlineThickness, party.highlightBorderThickness, party.hlAggroSize = 5, 6, 6
    party.barStyle = { barOutlineThickness = false, highlightBorderThickness = true, hlAggroSize = false }
    Plan.Run({ { "party", "raid" } }, Only("highlight"), "Copy test")
    Check(raid.barOutlineThickness == 2 and raid.highlightBorderThickness == 0 and raid.hlAggroSize == 7
        and raid.barStyle.barOutlineThickness == true and raid.barStyle.highlightBorderThickness == false and raid.barStyle.hlAggroSize == true,
        "Highlight replaced active or inactive border values or their marks")
    Restore(base)
    player, target = UP.EnsureUnitDB("player"), UP.EnsureUnitDB("target")
    player.portraitPlacement, player.portraitDetachedPoint, player.portraitDetachedTo = "DETACHED", "LEFT", "LEFT"
    target.portraitPlacement, target.portraitDetachedPoint, target.portraitDetachedTo = "DETACHED", "LEFT", "RIGHT"
    Plan.Begin()
    Plan.Run({ { "player", "target" } }, Only("portrait"), "Copy test")
    Check(target.portraitDetachedPoint == "LEFT" and target.portraitDetachedTo == "RIGHT",
        "Portrait from Player moved Target's detached portrait: " .. tostring(target.portraitDetachedPoint) .. "/"
        .. tostring(target.portraitDetachedTo))
    Restore(base)
end

-- Unit frame to group: a text setting both inherit from Frame Defaults stays inherited (the thick outline of Frame
-- Defaults is no Party override "OUTLINE" afterwards).
local GP, UF = M.GlobalPage, mw.core.UF
local UNIT_FONT = { "boldText", "noOutline", "nameFormat", "shortenNames", "shortenNameMaxChars", "shortenNameClipSide",
    "shortenNameShowDots", "nameColorMode", "nameClassColor" }
local GROUP_FONT = { "fontOutline", "nameFormat", "nameShortenEnabled", "nameMaxChars", "nameClipSide", "nameNoEllipsis",
    "nameColorMode" }
GP.G().boldText, GP.G().noOutline = true, false
for _, key in ipairs(UNIT_FONT) do GP.SetFontKeyOwner(db.player, key, false) end
for _, key in ipairs(GROUP_FONT) do GP.SetFontKeyOwner(party, key, false) end
saved = Snapshot()
Plan.Begin()
Plan.Run({ { "player", "party" } }, { texts = true }, "Copy test")
for _, key in ipairs(GROUP_FONT) do
    Check(not (party[key] ~= nil and UF.FontKeyOwned(party, key)), "Player to Party made the inherited Party." .. key .. " its own")
end
Restore(base)

-- A frame that is off takes the copy like any other (its switch stays off); the copy refreshes Party once per kind.
party.enabled = false
db.player.barOutlineThickness = 7
GP.SetBarKeyOwner(db.player, "barOutlineThickness", true)
saved = Snapshot()
local queued, QueueGF = 0, M.GroupPage.QueueGF
M.GroupPage.QueueGF = function(...)
    queued = queued + 1
    return QueueGF(...)
end
Plan.Begin()
Plan.Run({ { "player", "party" } }, { texts = true }, "Copy test")
M.GroupPage.QueueGF = QueueGF
Check(party.barOutlineThickness == 7, "Party is off and did not take Player's bar outline thickness")
Check(party.enabled == false, "the copy turned Party on")
Check(queued <= 2, "Player to Party asked " .. queued .. " Party refreshes")
Restore(base)
mw:RunTimers()

-- FramePicture: every frame paints from the active profile and from a private one (a width there reaches the scene;
-- the active profile's size stays).
local picture = M.FramePicture.Create(mw.env.UIParent, 160, 60)
picture:Show()
for _, scope in ipairs(frames) do
    Check(picture:Paint(scope), scope .. " did not paint")
    local scene = picture.root.units[scope]
    Check(scene and scene:Frame():IsShown(), scope .. ": the picture shows no frame")
    local width = M.FramePicture.Size(scope)
    local trial = Plan.NewTrial()
    local conf = Conf(trial, scope)
    conf.width = width + 37
    Check(picture:Paint(scope, trial) and scene.spec.width == width + 37, scope .. ": the private profile's width did not reach the picture")
    Check(M.FramePicture.Size(scope) == width, scope .. ": painting a private profile changed the active one")
end
picture:Hide()

-- The window.
Check(M.Open("home"), "the menu did not open")
mw:RunTimers()
World.FireScript(assert(M.navButtons.uf_player), "OnClick", "LeftButton")
mw:RunTimers()
-- Unit Frames opens on its All frames tab (the looks) the first time; Player is the next tab.
assert(M.activeKey == "looks_units", "Unit Frames did not open on All frames")
World.FireScript(M.cache.looks_units.looksUI.selector.buttons[2], "OnClick", "LeftButton")
mw:RunTimers()
local ui = assert(M.cache.uf_editor.editorUI)
ui:SetScope("target")
mw:RunTimers()
Check(ui.headerAction:IsShown() and ui.headerAction._msuf2Label:GetText() == "Copy…", "the Target header has no Copy… button")
local ticks = 0
local function Tick() ticks = ticks + 1 end
local function Count(fn)
    ticks = 0
    debug.sethook(Tick, "", 100)
    fn()
    debug.sethook()
    return ticks / 10
end
local state = M.CopyWindow.State()
-- The window and its pictures run OnShow and OnHide as the client does (created shown; the world fires them only for
-- frames it is told to).
local CreatePanel, CreatePicture = M.CreateMenuPopupPanel, M.FramePicture.Create
M.CreateMenuPopupPanel = function(...)
    local panel = CreatePanel(...)
    World.FireVisibilityScripts(panel)
    return panel
end
M.FramePicture.Create = function(...)
    local made = CreatePicture(...)
    World.FireVisibilityScripts(made)
    return made
end
local steps, worst = { Count(function() World.FireScript(ui.headerAction, "OnClick", "LeftButton") end) }, 0
local popup = assert(ui.copyPopup.GetPopup())
Check(popup:IsShown(), "the Copy… button did not open the window")
Check(state.tab == "to" and state.scope == "target" and not popup.run._msuf2DesiredEnabled, "Copy to starts without targets")
Check(popup:GetWidth() < 500 and popup.modes.single:GetText() == "Single setting", "compact What to copy controls missing")
local function CardLabel(card)
    local short = { targettarget = "ToT", focustarget = "FT", pettarget = "PT" }
    return short[card.scope] or Plan.Label(card.scope)
end
World.FireScript(popup.from, "OnClick", "LeftButton")
Check(state.tab == "from", "Copy from did not select a single source")
Check(popup:IsEventRegistered("GLOBAL_MOUSE_DOWN") and popup:IsEventRegistered("PLAYER_REGEN_DISABLED"),
    "the first open does not listen for a click outside and combat")
local function Waiting() return state.timer ~= nil and state.timer.active end
while Waiting() do
    state.timer:Cancel()
    steps[#steps + 1] = Count(M.CopyWindow.Paint)
end
mw:RunTimers()
for i = 2, #steps do worst = math.max(worst, steps[i]) end
Check(#steps > 2, "the window counted everything in one frame")
-- Ceilings in thousands of VM instructions: the 2026-12-16 measurement (both flavors, worst 679k for the first frame,
-- 323k for a later one) plus about 20 %. The first frame also builds the window and its cards.
Check(steps[1] <= 820, string.format("the window's first frame cost %.1fk instructions", steps[1]))
Check(worst <= 390, string.format("one frame of counting cost %.1fk instructions", worst))
print(string.format("%s: window counted in %d frames, first %.1fk, worst later %.1fk instructions", flavor, #steps, steps[1], worst))
for _, card in ipairs(popup.cards) do
    if card:IsShown() then
        local count = Plan.Try(card.scope, "target", state.manual)
        local text = card.detail
        Check(text:find(count == 0 and "Nothing would change" or count == 1 and "1 change" or count .. " changes", 1, true) == 1,
            "card " .. card.scope .. " says " .. text .. ", the model counts " .. count)
        Check(not card.picture and card.name:GetText() == CardLabel(card), "wrong copy target label")
    end
end
Check(popup.run:GetText() == "Copy from Player", "the run button says " .. tostring(popup.run:GetText()))
-- The standalone picture still fits the portrait and frame together, including the castbar.
do
    local cardPicture = M.FramePicture.Create(mw.env.UIParent, 160, 46)
    cardPicture:Show()
    local trial = Plan.NewTrial()
    local player = trial.player
    player.width, player.height = 100, 40
    player.portraitMode, player.portraitPlacement, player.portraitSizeMode = "LEFT", "ATTACHED", "SEPARATE"
    player.portraitWidth, player.portraitHeight = 32, 256
    trial.general[M.UnitPage.CASTBAR_FIELDS.player.enable] = true
    for _, offset in ipairs({ 0, 120, -120, -1200 }) do
        player.portraitOffsetY = offset
        Check(cardPicture:Paint("player", trial), "Player card did not paint")
        local scene = cardPicture.root.units.player
        local portrait = scene.spec.portrait
        Check(portrait.enabled and portrait.height == 256 and portrait.y == offset and cardPicture.cast:IsShown(),
            "Player card did not draw the tall portrait and castbar")
        local _, _, _, _, y = scene:Frame():GetPoint(1)
        local scale = cardPicture.body:GetScale()
        local bar = scene:Frame().hpBar
        local center = offset + (bar._msufHealthPowerInset - bar._msufHealthTopInset) / 2
        local top = (y + math.max(20, center + 128)) * scale
        local bottom = (y + math.min(-27, center - 128)) * scale
        Check(math.abs(top - 23) < 0.01 and math.abs(bottom + 23) < 0.01,
            string.format("Player card at Y %d spans %.2f to %.2f in a 46 high picture", offset, bottom, top))
    end
    -- A card painted before its layout sized it (0 wide) must not ask SetScale for 0, and gives the live profile back.
    local liveDB, w, h = MSUF_DB, cardPicture:GetWidth(), cardPicture:GetHeight()
    cardPicture:SetSize(0, 0)
    Check(cardPicture:Paint("player", trial) and cardPicture.body:GetScale() > 0 and MSUF_DB == liveDB,
        "Player card in a 0-size box painted at scale 0 or kept the other profile")
    cardPicture:SetSize(w, h)
    player.portraitOffsetY, player.portraitOffsetX = 0, 0
    player.portraitBorderStyle, player.portraitBorderThickness = "SOLID", 12
    for _, case in ipairs({ { "FLAT", false, 12, 12 }, { "FLAT", true, 0, 0 }, { "RELIEF", true, 18, 146 } }) do
        player.portraitBorderArt, player.portraitFillBorder = case[1], case[2]
        Check(cardPicture:Paint("player", trial), "bordered portrait did not paint")
        local spec = cardPicture.root.units.player.spec
        local left, right, top, bottom = M.FramePicture.PortraitOutside(spec, spec.height)
        Check(left == 32 + case[3] and right == 0 and top + bottom + spec.height == 256 + 2 * case[4],
            case[1] .. " portrait border missing from card bounds")
        Check(math.abs((256 + 2 * case[4]) * cardPicture.body:GetScale() - 46) < 0.01, case[1] .. " portrait overflows fitted card")
    end
    cardPicture:Paint("player")
end
-- The ticked chips' counts add up to what the copy writes.
local function ChipSum()
    local sum = 0
    for _, button in ipairs(popup.chips) do
        if button:IsShown() and button.on then sum = sum + (button.changes or 0) end
    end
    return sum
end
local fromCount = Plan.Try("player", "target", state.manual)
Check(ChipSum() == fromCount, "the chips of Copy from Player count " .. ChipSum() .. ", the copy " .. fromCount)
-- A ticked chip whose sizes wait for the size chip (Frame size; Size and layout between groups) says so.
local function Holding(src, dst, sizeChip)
    dst, sizeChip = dst or "target", sizeChip or "Frame size"
    local holding = 0
    for _, button in ipairs(popup.chips) do
        if button:IsShown() and button.on and not button.chip.size then
            local _, back = Plan.Share(src, dst, state.manual, button.chip, true)
            local text = button.detail
            local says = text:find("sizes with ", 1, true) ~= nil
            Check(says == ((back or 0) > 0) and (not says or text:find("sizes with " .. sizeChip, 1, true) ~= nil),
                src .. ": " .. button.chip.id .. " holds back " .. tostring(back) .. " sizes, its chip says " .. text)
            if says then holding = holding + 1 end
        end
    end
    print(string.format("%s: %d chips of Copy from %s say their sizes go with %s", flavor, holding, src, sizeChip))
    return holding
end
Holding("player")
-- Also with parts that write the same values (both aura chips ticked, from a smaller frame).
M.CopyWindow.Pick("pet")
state.manual.auras, state.manual.aurastyle, state.shares = true, true, {}
M.CopyWindow.Paint()
while Waiting() do
    state.timer:Cancel()
    M.CopyWindow.Paint()
end
fromCount = Plan.Try("pet", "target", state.manual)
Check(ChipSum() == fromCount, "the chips of Copy from Pet count " .. ChipSum() .. ", the copy " .. fromCount)
-- From a smaller frame without Frame size the sizes stay: the chips that would write some say so.
Check(Holding("pet") > 0, "no chip of Copy from Pet says its sizes go with Frame size")
state.manual.auras, state.manual.aurastyle, state.shares = nil, nil, {}
M.CopyWindow.Pick("player")
-- Between groups the sizes wait for Size and layout, the size chip a group copy offers (Party like Raid; the bars chip
-- ticked, as between other sizes it writes nothing but the power height it holds).
do
    local party, raid = db[GF.GetConfigDBKey("party")], db[GF.GetConfigDBKey("raid")]
    local partyH, raidH = party.powerHeight, raid.powerHeight
    party.powerHeight, raid.powerHeight = 4, 9
    M.CopyWindow.Toggle(state.anchor, state.ui, "party")
    M.CopyWindow.SetTab("from")
    state.manual.bars = true
    M.CopyWindow.Pick("raid")
    while Waiting() do
        state.timer:Cancel()
        M.CopyWindow.Paint()
    end
    Check(Holding("raid", "party", "Size and layout") > 0, "no chip of Party like Raid says its sizes go with Size and layout")
    party.powerHeight, raid.powerHeight = partyH, raidH
    M.CopyWindow.Toggle(state.anchor, state.ui, "target")
    M.CopyWindow.SetTab("from")
    while Waiting() do
        state.timer:Cancel()
        M.CopyWindow.Paint()
    end
end
-- A card shows its dot or its tick box, never a tick of the other; the dot is round.
local function Visible(region)
    while region do
        if not region:IsShown() then return false end
        region = region:GetParent()
    end
    return true
end
local function CheckMarks(tab)
    for _, card in ipairs(popup.cards) do
        if card:IsShown() then
            local shown, hidden = card.dot, card.mark
            if tab == "to" then shown, hidden = card.mark, card.dot end
            Check(Visible(shown) == card.marks and not Visible(hidden.tick), tab .. ": card " .. card.scope .. " shows a stale mark")
        end
    end
end
CheckMarks("from")
-- Standalone pictures draw their text over a high parent.
picture:Show()
for _, card in ipairs(popup.cards) do
    local scene = card:IsShown() and not Plan.IsGroup(card.scope) and picture:Paint(card.scope) and picture.root.units[card.scope]
    local text = scene and (scene:Frame().nameText or scene:Frame().hpText)
    if text then
        local over = popup:GetFrameLevel() + 3
        picture.body:SetFrameLevel(over)
        picture:Paint(card.scope)
        local level = text:GetParent():GetFrameLevel()
        Check(text:IsShown() and text:GetText() ~= "" and level > over, string.format(
            "card %s draws its text at level %d under its picture's %d", card.scope, level, over))
    end
end
picture:Hide()
Check(popup.cards[1].dot.rim:GetTexture():find("circle", 1, true), "the choice dot is not round")
M.CopyWindow.SetTab("to")
M.CopyWindow.Pick("player")
M.CopyWindow.Pick("pet")
mw:RunTimers()
CheckMarks("to")
World.FireScript(popup.modes.single, "OnClick", "LeftButton")
mw:RunTimers()
Check(popup.fields.width:IsShown() and state.manual.field == "width", "single setting did not expose dimensions")
Check(state.picked.player and state.picked.pet and not popup.chips[1]:IsShown(), "single width lost targets or left categories active")
M.CopyWindow.SetField("parts")
mw:RunTimers()
Check(state.picked.player and state.picked.pet and popup.chips[1]:IsShown(), "categories did not return after single width")
Check(popup.run:GetText() == "Copy to 2 frames", "the Copy to button says " .. tostring(popup.run:GetText()))
saved = Snapshot()
World.FireScript(popup.run, "OnClick", "LeftButton")
mw:RunTimers()
Check(not popup:IsShown(), "the window stayed open after the copy")
Check(M.historyUndo[#M.historyUndo].label == "Copy Target to Player, Pet", "the copy's undo step is " .. M.historyUndo[#M.historyUndo].label)
Check(Plan.Changes(saved) > 0, "Copy to 2 frames changed nothing")
CheckFixed(saved, "player", "window copy")
CheckFixed(saved, "pet", "window copy")
M.Undo()
mw:RunTimers()

local function Reopen()
    if not popup:IsShown() then World.FireScript(ui.headerAction, "OnClick", "LeftButton") end
    Check(popup:IsShown(), "the window did not reopen")
end
local function Settle()
    for _ = 1, 400 do
        if not Waiting() then return end
        mw:RunTimers()
    end
end
local function Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for key, value in pairs(a) do if not Same(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

-- Mixed defaults, explicit None and a history change while the dialog is open.
do
    local initial = Snapshot()
    local function Click(button)
        World.FireScript(button, "OnClick", "LeftButton")
        Settle()
    end
    local function Chip(key)
        for _, button in ipairs(popup.chips) do
            if button:IsShown() and button.chip.id == key then return button end
        end
    end
    Reopen()
    M.CopyWindow.Pick("party")
    Click(popup.family)
    local pinnedTarget
    for _, card in ipairs(popup.cards) do
        if card:IsShown() and card.scope == "party" then pinnedTarget = card end
    end
    Check(pinnedTarget and pinnedTarget.mark:IsShown(), "folding Group Frames dropped the chosen destination")
    M.CopyWindow.PickAll(true)
    Check(state.picked.party, "All dropped a visible destination from the other family")
    Click(popup.none)
    Click(popup.family)
    Check(not state.picked.party, "None reselected a hidden destination")
    popup:Hide()
    -- Folding the other family must not silently replace a chosen source with the first sibling.
    M.CopyWindow.Toggle(ui.headerAction, ui, "party")
    Click(popup.from)
    Click(popup.family)
    M.CopyWindow.Pick("player")
    Click(popup.family)
    local pinned = 0
    for _, card in ipairs(popup.cards) do
        if card:IsShown() and not Plan.IsGroup(card.scope) then
            Check(card.scope == "player" and card.dot:IsShown(), "the wrong source stayed visible")
            pinned = pinned + 1
        end
    end
    Check(pinned == 1 and state.choice.party == "player" and popup.run:GetText() == "Copy from Player",
        "folding Unit Frames switched the Party copy source")
    Click(popup.family)
    Check(state.choice.party == "player", "expanding the list changed the source")
    popup:Hide()
    M.CopyWindow.Toggle(ui.headerAction, ui, "party")
    Click(popup.checkNone)
    M.CopyWindow.Pick("player")
    Settle()
    Check(not Chip("health").on and not popup.run._msuf2DesiredEnabled, "None selected a newly shown category")
    popup:Hide()
    db.target.width, db.player.width, db.pet.width = 301, 301, 96
    db.target.height, db.player.height, db.pet.height = 36, 36, 21
    db.target.showName, db.player.showName, db.pet.showName = true, false, false
    M.SyncExternalHistoryState()
    Reopen()
    M.CopyWindow.Pick("player")
    M.CopyWindow.Pick("pet")
    Settle()
    Check(Chip("texts").mixed and Chip("texts").name:GetText():find("1/2", 1, true), "mixed defaults read as all")
    Click(Chip("texts"))
    Check(not Chip("texts").mixed and Chip("texts"):GetChecked(), "mixed click did not select both")
    Click(popup.run)
    Check(db.player.showName and db.pet.showName and M.Undo() and not db.player.showName and not db.pet.showName, "mixed copy or undo")
    Reopen()
    M.CopyWindow.Pick("player")
    M.CopyWindow.Pick("pet")
    Click(popup.modes.single)
    Click(popup.fields.width)
    Click(popup.run)
    local single = M.GetHistoryState()
    Check(single.undoChange:find("96 px -> 301 px", 1, true) and single.undoAction:find("301 px -> 96 px", 1, true)
        and single.undoChange:find("Pet", 1, true) and not single.undoChange:find("Player", 1, true), "width feedback: " .. single.undoChange)
    Check(M.Undo() and M.GetHistoryState().redoChange == single.undoChange, "missing width redo")
    db.player.width = 255
    M.SyncExternalHistoryState()
    Reopen()
    M.CopyWindow.Pick("player")
    M.CopyWindow.Pick("pet")
    Click(popup.modes.single)
    Click(popup.fields.width)
    Check(popup.comparison:GetText():find("Player  255 px -> 301 px", 1, true)
        and popup.comparison:GetText():find("Pet  96 px -> 301 px", 1, true), "missing width previews")
    Click(popup.run)
    local mixed = M.GetHistoryState()
    Check(mixed.undoDetails == "Player · 301 px -> 255 px\nPet · 301 px -> 96 px", "wrong widths on Undo: " .. tostring(mixed.undoDetails))
    Check(M.Undo() and M.GetHistoryState().redoDetails == "Player · 255 px -> 301 px\nPet · 96 px -> 301 px", "wrong widths on Redo")
    M.RunWithHistory("Test width", "test:width", function() M.SetUnitValue("target", "width", 333, "MSUF2_FRAME_SIZE") end)
    mw:RunTimers()
    Reopen()
    M.CopyWindow.Pick("pet")
    Click(popup.modes.single)
    Check(M.Undo() and not popup:IsShown(), "outdated copy survived undo")
    M.CopyWindow.Run()
    Check(db.pet.width == 96 and db.target.width == 301, "stale width copied after undo")
    Restore(initial)
    M.SyncExternalHistoryState()
end

-- Mirrored paths count once across both destinations. Per-row changes still count separately.
if listed.mythicraid then
    local initial = Snapshot()
    db.gf_party.auras.iconZoom = .19
    db.gf_raid.auras.iconZoom, db.gf_mythicraid.auras.iconZoom = .02, .03
    db.gf_party.auras.buff.enabled, db.gf_raid.auras.buff.enabled, db.gf_mythicraid.auras.buff.enabled = true, false, false
    db.gf_party.auras.buff.filterToken, db.gf_raid.auras.buff.filterToken, db.gf_mythicraid.auras.buff.filterToken = "Player", "ALL", "ALL"
    M.SyncExternalHistoryState()
    M.CopyWindow.Toggle(ui.headerAction, ui, "raid")
    state.manual, state.shares = Only("auras"), {}
    M.CopyWindow.SetTab("from")
    M.CopyWindow.Pick("party")
    Settle()
    Check(popup.note:IsShown() and popup.note:GetText() == "Raid and Mythic Raid share aura settings.",
        "Raid copying from Party does not disclose the shared change")
    popup:Hide()
    M.CopyWindow.Toggle(ui.headerAction, ui, "party")
    state.manual, state.shares = Only("aurastyle"), {}
    state.manual.auras = true
    M.CopyWindow.SetTab("to")
    M.CopyWindow.Pick("raid")
    Settle()
    Check(popup.note:IsShown() and popup.note:GetText() == "Raid and Mythic Raid share aura settings.",
        "Party to Raid does not disclose the shared change before copying")
    state.manual, state.shares = Only("texts"), {}
    M.CopyWindow.Paint()
    Settle()
    Check(not popup.note:IsShown(), "a non-aura copy still shows the shared notice")
    state.manual, state.shares = Only("aurastyle"), {}
    state.manual.auras = true
    M.CopyWindow.Pick("mythicraid")
    Settle()
    local before, count = Snapshot(), ChipSum()
    M.CopyWindow.Run()
    local changed = Changed(before, db)
    Check(count == changed and changed >= 6, "Raid pair counted " .. count .. " changes for " .. changed .. " saved paths")
    Check(M.Undo() and Changed(before, db) == 0, "One Undo did not restore the raid pair")
    Restore(initial)
end

do
    local initial = Snapshot()
    db.pet.showName = not db.target.showName
    Reopen()
    state.manual, state.shares = Only("texts"), {}
    M.CopyWindow.SetTab("to")
    M.CopyWindow.Pick("pet")
    Settle()
    local line
    for _, card in ipairs(popup.cards) do
        if card:IsShown() and card.scope == "pet" then line = card.detail end
    end
    Check(line and line:lower():find("texts") and not line:lower():find("color"), "Texts-only Pet card says " .. tostring(line))
    popup:Hide()
    Restore(initial)
end

-- Sweep the individual Copy to buttons in both directions between the two thickness settings.
do
    local initial = Snapshot()
    local rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local from, to = db.target, db.player
    for _, field in ipairs({ "highlightBorderThickness", "barOutlineThickness" }) do
        local glow = field == "highlightBorderThickness"
        local other = glow and "barOutlineThickness" or "highlightBorderThickness"
        db.bars.barOutlineThickness, db.general.highlightBorderThickness = 2, 2
        from[field], from.barStyle, to.enabled = 7, { [field] = true }, true
        local _, setting = rows.Show(mw, "target", function(row) return row.barField == field end)
        local row = assert(ui.currentRows.widgets[setting.key])
        if not row.styleCopy:IsShown() then World.FireScript(row.styleDefault, "OnClick", "RightButton") mw:RunTimers() end
        for _, owner in ipairs({ true, false, "legacy" }) do
            to.barStyle, to.hlOverride = {}, false
            to[field] = nil
            to[other], to.hlAggroSize = 2, 2
            if owner ~= "legacy" then to.barStyle[other], to.barStyle.hlAggroSize = owner, owner end
            World.FireScript(row.styleCopy, "OnClick", "LeftButton")
            local picker = assert(ui.styleCopy.popup.GetPopup())
            for i, category in ipairs(ui.styleCopy.categories) do
                if category.key == "player" then
                    picker._checks[i]:SetChecked(true)
                    World.FireScript(picker._checks[i], "OnClick", "LeftButton")
                end
            end
            for i, category in ipairs(ui.styleCopy.categories) do
                if category.key == "player" then
                    Check(picker._checks[i].compare:GetText() == "2 -> 7", "inherited thickness misrepresented")
                end
            end
            World.FireScript(picker._runBtn, "OnClick", "LeftButton")
            db.bars.barOutlineThickness, db.general.highlightBorderThickness = 5, 5
            local border = mw.core.UF.Config.CompileSpec("player", {}, false).border
            local mark = to.barStyle[other]
            Check(to[field] == 7 and to.barStyle[field] and to[other] == 2 and (mark == owner or owner == "legacy" and mark == nil)
                and to.hlAggroSize == (glow and 7 or 2) and to.barStyle.hlAggroSize == (glow or mark)
                and (glow and border.thickness or border.highlightThickness) == (owner == true and 2 or 5),
                "Copy to Player changed the other thickness or its owner for " .. field .. "/" .. tostring(owner))
            db.bars.barOutlineThickness, db.general.highlightBorderThickness = 2, 2
        end
    end
    Restore(initial)
end

do
    local initial, from, to = Snapshot(), db.gf_party, db.gf_raid
    db.general.healthBarGradientColorR, db.general.gradientStrength = .11, .33
    from.hlOverride, from.barStyle, from.gradientOverride, from.gradientOverrideVersion = true, nil, true, 2
    from.gradientOverrideKeys = { healthBarGradientColorR = true }
    from.healthBarGradientColorR, from.gradientStrength = .87, .92
    to.hlOverride, to.barStyle = false, nil
    Plan.Begin()
    local _, trial = Plan.Trial("party", "raid", Only("bars"))
    Plan.Run({ { "party", "raid" } }, Only("bars"), "Copy test")
    local gradient = GF.CompileSpecFromConf("raid", to).health.barGradient
    Check(gradient.r == .87 and gradient.strength == .33 and to.hlOverride == false and Plan.Changes(trial) == 0, "Raid lost gradient ownership, red " .. gradient.r .. ", strength " .. gradient.strength)
    Restore(initial)
end

do
    local initial, from, to = Snapshot(), db.player, db.target
    db.general.showEliteIcon = false
    from.showEliteIcon, from.eliteIconStyle, from.showRaidMarker = nil, nil, true
    to.stateIconsTestMode, to.statusIconsTestMode = false, false
    to.showEliteIcon, to.eliteIconStyle, to.eliteIconLayer, to.showRaidMarker = true, "CUSTOM", 13, false
    Plan.Begin()
    local _, trial = Plan.Trial("player", "target", Only("status"))
    Plan.Run({ { "player", "target" } }, Only("status"), "Copy test")
    local elite = mw.core.UF.Config.CompileSpec("target", {}, false).status.elite
    Check(elite.enabled and elite.layer == 13 and to.showEliteIcon and to.eliteIconStyle == "CUSTOM" and to.showRaidMarker
        and Plan.Changes(trial) == 0, "Player status copy removed Target's elite icon")
    Check(to.stateIconsTestMode == false and to.statusIconsTestMode == false, "Copy changed Target's preview mode")
    Restore(initial)
end

-- Single dimensions travel without any other saved change, including offsets and the other dimension.
do
    for _, pair in ipairs({ { "player", "target" }, { "party", "raid" }, { "party", "priority" } }) do
        for _, field in ipairs({ "width", "height" }) do
            local initial, one = Snapshot(), { field = field }
            Plan.Begin()
            local count, trial = Plan.Trial(pair[1], pair[2], one)
            Check(count <= 1, "single dimension counted unrelated changes")
            if count > 0 then
                Check(Plan.Run({ pair }, one, "Copy dimension") == 1 and Plan.Changes(trial) == 0,
                    "single dimension did not match its trial")
            end
            Restore(initial)
        end
    end
    Plan.Begin()
    Check(Plan.Try("player", "raid", { field = "width" }) == 0, "single dimension crossed frame families")
end

-- Each visible count is an exclusive set of saved keys, even on a fresh aura workspace.
do
    local initial, tested = Snapshot(), {}
    local function FinishCounting()
        while Waiting() do
            state.timer:Cancel()
            M.CopyWindow.Paint()
        end
    end
    local function Buttons()
        local buttons = {}
        for _, button in ipairs(popup.chips) do
            if button:IsShown() then buttons[button.chip.id] = button end
        end
        return buttons
    end
    local function SweepChips(src, dst, size)
        local manual = DeepCopy(ALL)
        manual.size, manual.layout = size, size
        M.CopyWindow.Toggle(ui.headerAction, ui, dst)
        M.CopyWindow.SetTab("from")
        state.manual, state.shares = manual, {}
        M.CopyWindow.Pick(src)
        FinishCounting()
        local total, full = Plan.Trial(src, dst, manual)
        local counts = {}
        for id, button in pairs(Buttons()) do
            if button.on then counts[id] = assert(button.changes) end
        end
        for id, count in pairs(counts) do
            local button = Buttons()[id]
            local _, _, _, x, y = button:GetPoint(1)
            local w = button:GetWidth()
            World.FireScript(button, "OnClick", "LeftButton")
            FinishCounting()
            local buttons = Buttons()
            local n, trial = Plan.Trial(src, dst, manual)
            local what = src .. " to " .. dst .. " without " .. id
            Check(buttons[id] and not buttons[id].on, what .. ": unchecked chip vanished or rechecked")
            local _, _, _, px, py = buttons[id]:GetPoint(1)
            Check(px == x and py == y and buttons[id]:GetWidth() == w, what .. ": click moved the copy button")
            for other, expected in pairs(counts) do
                if other ~= id then
                    local otherButton = buttons[other]
                    Check(otherButton and otherButton.on and otherButton.changes == expected,
                        what .. ": count changed for " .. other)
                end
            end
            Check(n == total - count and ChipSum() == n, what .. ": wrong number of keys omitted")
            -- Priority has only Bars when layout is off. An empty selection has no trial profile.
            if not trial then
                Check(n == 0 and not size and id == "bars" and (src == "priority" or dst == "priority"), what .. ": missing trial")
                trial = db
            end
            local delta = 0
            for key, value in pairs(full) do
                if key ~= "normalized" then delta = delta + Changed(value, trial[key]) end
            end
            Check(delta == count, what .. ": unrelated keys changed")
            if id == "auras" and src == "player" then
                local before = Snapshot()
                Plan.Run({ { src, dst } }, manual, "Copy without aura options")
                Check(db.auras3.showTarget == false and Plan.Changes(trial) == 0 and Changed(before, db) == n,
                    what .. ": saved copy differs from preview")
                Restore(before)
            end
            tested[id] = true
            World.FireScript(buttons[id], "OnClick", "LeftButton")
            FinishCounting()
        end
        popup:Hide()
    end
    local player, party = db.player, db.gf_party
    db.auras3.customContainers.perUnit.player, db.auras3.customContainers.perUnit.target = nil, nil
    db.auras3.showPlayer, db.auras3.showTarget = true, false
    player.width, player.barOutlineThickness, player.barStyle = 321, 7, { barOutlineThickness = true }
    -- Unchecking Buffs and debuffs keeps the sensor off when no Dispel display needs it.
    for _, conf in ipairs({ player, db.target }) do
        conf.barStyle = conf.barStyle or {}
        conf.barStyle.dispelOutlineMode, conf.dispelOutlineMode = true, 0
        conf.unitDispelOverlayEnabled, conf.unitDispelSymbolEnabled = false, false
    end
    player.showName, player.showRaidMarker, player.showPowerBar = not db.target.showName, not db.target.showRaidMarker, not db.target.showPowerBar
    player.portraitMode, player.hpBarAlpha, player.texLayerEnabled, player.loadCondActive = "CLASS", .47, true, true
    db.general[M.UnitPage.CASTBAR_FIELDS.player.time] = not db.general[M.UnitPage.CASTBAR_FIELDS.target.time]
    party.width, party.powerBarEnabled, party.fontTextAlpha, party.showName = 127, not db.gf_raid.powerBarEnabled, .71, not db.gf_raid.showName
    party.aggroEnabled = not db.gf_raid.aggroEnabled
    party.dispelOverlayAlpha, party.debuffStripeAlpha, party.ciAlpha, party.rangeFadeAlpha = .13, .14, .15, .16
    party.auras.iconZoom, party.auras.buff.enabled = .17, not db.gf_raid.auras.buff.enabled
    db.gf_priority.width, db.gf_priority.barTexture = 171, "Solid"
    for _, size in ipairs({ false, true }) do
        SweepChips("player", "target", size)
        SweepChips("party", "raid", size)
        SweepChips("priority", "raid", size)
        SweepChips("party", "priority", size)
        -- With the same chip unchecked, a copied Dispel border needs a sensor but must not show aura icons.
        local before, manual = Snapshot(), DeepCopy(ALL)
        manual.auras, manual.size = false, size
        player.dispelOutlineMode = 1
        local saved = Snapshot()
        Plan.Begin()
        local n, trial = Plan.Trial("player", "target", manual)
        Check(trial.auras3.showTarget and Changed(saved, db) == 0, "Dispel sensor missing in preview or written before copy")
        Plan.Run({ { "player", "target" } }, manual, "Copy with Dispel border")
        Check(db.auras3.customContainers.perUnit.player == nil, "Dispel copy created a source container")
        Check(Plan.Changes(trial) == 0 and Changed(saved, db) == n, "Dispel copy disagreed with preview")
        Check(M.AurasParts.UnitDispelRequested("target") and M.AurasParts.UnitAuraSensorFlag("target"), "Dispel copy missed sensor")
        Check(not M.AurasParts.UnitLaneShown("target", "buff") and not M.AurasParts.UnitLaneShown("target", "debuff"),
            "Dispel copy showed aura icons")
        Restore(before)
    end
    for _, chip in ipairs(Plan.CHIPS) do Check(tested[chip.id], "chip not exercised: " .. chip.id) end
    Restore(initial)
end

-- Sample the entire UI and the real category writers, including both group chips with opposing ownership.
do
    local initial, cases = Snapshot(), 0
    local function WindowCase(src, dst, manual)
        M.CopyWindow.Toggle(ui.headerAction, ui, dst)
        M.CopyWindow.SetTab("from")
        state.manual, state.shares = manual, {}
        M.CopyWindow.Pick(src)
        Settle()
        local before = Snapshot()
        local total, trial = Plan.Trial(src, dst, manual)
        local what = src .. " to " .. dst .. " case " .. (cases + 1)
        for _, button in ipairs(popup.chips) do
            if button:IsShown() and (button.on or not button.chip.size) then
                Check(button.changes and button.changes >= 0, what .. ": negative or missing count for " .. button.chip.id)
            end
        end
        Check(total >= 0 and ChipSum() == total, what .. ": chip sum differs from total")
        World.FireScript(popup.run, "OnClick", "LeftButton")
        if total == 0 then
            Check(not popup.run._msuf2DesiredEnabled and popup:IsShown(), what .. ": no-op submitted")
            popup:Hide()
        end
        Check(not popup:IsShown() and Changed(before, db) == total and Plan.Changes(trial) == 0, what .. ": count, trial and copy disagree")
        local conf = Conf(db, dst)
        local spec = Plan.IsGroup(dst) and GF.CompileSpecFromConf(dst, conf) or mw.core.UF.Config.CompileSpec(dst, {}, false)
        local slider = HighlightSlider(Plan.IsGroup(dst) and "gf_" .. dst or dst)
        Check(slider == math.max(1, spec.border.highlightThickness), what .. ": slider disagrees with renderer")
        if manual.bars and manual.highlight and not manual.health then
            Check(slider == 2 and spec.border.thickness == 2, "combined group copy drew the inactive outline")
            for _, key in ipairs({ "barOutlineThickness", "highlightBorderThickness", "hlAggroSize" }) do
                Check(conf[key] == nil and (not conf.barStyle or conf.barStyle[key] == nil), "combined group copy kept " .. key)
            end
            db.bars.barOutlineThickness, db.general.highlightBorderThickness = 6, 9
            local later = GF.CompileSpecFromConf(dst, conf).border
            Check(later.thickness == 6 and later.highlightThickness == 9, "combined group copy lost inheritance")
        elseif not manual.health and not manual.bars then
            local prior = Conf(before, dst)
            for _, key in ipairs({ "barOutlineThickness", "highlightBorderThickness", "hlAggroSize" }) do
                Check(prior[key] == conf[key] and (prior.barStyle and prior.barStyle[key]) == (conf.barStyle and conf.barStyle[key]),
                    what .. ": changed " .. key .. " or its owner")
            end
        end
        Restore(initial)
        cases = cases + 1
    end
    for _, pair in ipairs({ { "player", "target" }, { "player", "party" }, { "party", "player" }, { "party", "raid" } }) do
        for _, manual in ipairs(BorderSelections()) do
            local from, to = Conf(db, pair[1]), Conf(db, pair[2])
            db.bars.barOutlineThickness = 2
            db.general.highlightBorderThickness, db.general.hlAggroSize = nil, nil
            from.barOutlineThickness, from.highlightBorderThickness, from.hlAggroSize = 5, 5, 5
            from.barStyle = { barOutlineThickness = true, highlightBorderThickness = true, hlAggroSize = true }
            to.barOutlineThickness, to.barStyle = manual.size and 0 or 2, { barOutlineThickness = true }
            to.highlightBorderThickness, to.hlAggroSize, to.hlOverride = nil, nil, nil
            if pair[2] == "raid" and manual ~= ALL then manual.bars, manual.layout = manual.health, manual.size end
            WindowCase(pair[1], pair[2], manual)
        end
    end
    db.bars.barOutlineThickness = 2
    db.general.highlightBorderThickness, db.general.hlAggroSize = nil, nil
    db.gf_party.barOutlineThickness, db.gf_party.barStyle = 2, { barOutlineThickness = true }
    db.gf_raid.barOutlineThickness, db.gf_raid.barStyle = 6, { barOutlineThickness = false }
    local both = Only("bars")
    both.highlight = true
    WindowCase("party", "raid", both)
    Check(cases == 21, "incomplete window sample")
end

-- The menu's quiesce cancels the counting task: the next open counts to the end.
Reopen()
Check(Waiting(), "the window counted everything in its first frame")
M.MenuRuntime:CancelPendingTasks("test")
popup:Hide()
Reopen()
Settle()
for _, card in ipairs(popup.cards) do
    Check(not card:IsShown() or card.detail ~= "Counting…", "card " .. tostring(card.scope) .. " counts forever after a quiesce")
end

-- Copy to… and back: the Copy to… section heads go.
M.CopyWindow.SetTab("to")
Settle()
M.CopyWindow.SetTab("from")
Settle()
Check(not popup.now and not popup.after and not popup.result, "Copy from still builds result pictures")
Check(not popup.all:IsShown() and not popup.none:IsShown(), "multi-select actions shown in Copy from")
-- A recycled card never shows another frame's name, also in the first frame after a tab switch with counts left.
local function LabelsMatch(what)
    for _, card in ipairs(popup.cards) do
        Check(not card:IsShown() or (not card.picture and card.name:GetText() == CardLabel(card)),
            what .. ": wrong frame label for " .. tostring(card.scope))
    end
end
-- Pet as large as Target: Copy to… then lists it among the same size first, so the cards change frames.
local petConf = M.UnitPage.EnsureUnitDB("pet")
local petSize = { petConf.width, petConf.height }
petConf.width, petConf.height = M.FramePicture.Size("target"), select(3, M.FramePicture.Size("target"))
Plan.Begin()
M.CopyWindow.SetTab("to")
LabelsMatch("Copy to…")
M.CopyWindow.Pick("player")
state.manual.texts = false
M.CopyWindow.SetTab("from")
LabelsMatch("Copy from… after unticking Texts")
Settle()
LabelsMatch("Copy from… counted")
for _, card in ipairs(popup.cards) do
    Check(not card:IsShown() or card.name:IsShown(), "missing frame label")
end
state.manual.texts = nil
petConf.width, petConf.height = petSize[1], petSize[2]

-- All frames while counting: the button stays off until every picked frame is counted, and the copy takes exactly the
-- frames the button names. Counting keeps no private profile it does not paint; closing lets go of all of them.
local alive, NewTrial = setmetatable({}, { __mode = "k" }), Plan.NewTrial
Plan.NewTrial = function()
    local trial = NewTrial()
    alive[trial] = true
    return trial
end
popup:Hide()
Reopen()
M.CopyWindow.SetTab("to")
World.FireScript(popup.family, "OnClick", "LeftButton")
M.CopyWindow.PickAll()
Check(Waiting(), "All frames counted everything in one frame")
Check(not popup.run._msuf2DesiredEnabled, "the Copy to button is on while frames are still being counted")
saved = Snapshot()
M.CopyWindow.Run()
Check(Plan.Changes(saved) == 0, "a copy ran while frames were still being counted")
-- Each frame of counting all frames stays under the counting ceiling, and a repaint of what is counted is cheap (the
-- 2026-12-16 measurement, 54k Mainline and 48k Forever, plus about 20 %).
local passes, worstAll, totalAll = 0, 0, 0
while Waiting() do
    state.timer:Cancel()
    passes = passes + 1
    local c = Count(M.CopyWindow.Paint)
    worstAll, totalAll = math.max(worstAll, c), totalAll + c
end
local repaint = Count(M.CopyWindow.Paint)
print(string.format("%s: All frames counted in %d frames, %.0fk in all, worst %.1fk, a counted repaint %.1fk instructions",
    flavor, passes, totalAll, worstAll, repaint))
Check(worstAll <= 390, string.format("one frame of counting all frames cost %.1fk instructions", worstAll))
Check(repaint <= 65,string.format("a counted All frames repaint cost %.1fk instructions", repaint))
collectgarbage("collect")
local kept = 0
for _ in pairs(alive) do kept = kept + 1 end
Check(kept <= 1, "the open window keeps " .. kept .. " private profiles")
local label = popup.run:GetText()
local named = tonumber(label:match("^Copy to (%d+) frames$") or "") or (label:find("^Copy to ") and 1 or 0)
Check(named > 0 and popup.run._msuf2DesiredEnabled, "All frames would copy nothing: " .. label)
M.CopyWindow.Run()
mw:RunTimers()
local changed = 0
for _, scope in ipairs(frames) do
    if scope ~= "target" and not Same(Conf(saved, scope), Conf(M.EnsureDB(), scope)) then changed = changed + 1 end
end
Check(changed == named, label .. " changed " .. changed .. " frames")
M.Undo()
mw:RunTimers()
Reopen()
popup:Hide()
collectgarbage("collect")
Check(next(alive) == nil, "the closed window keeps private profiles")
Plan.NewTrial = NewTrial
-- Both aura chips ticked for all frames: every other chip's share then runs the aura copy too, still one a frame.
Reopen()
M.CopyWindow.SetTab("to")
state.manual.auras, state.manual.aurastyle = true, true
local worstAura = Count(M.CopyWindow.PickAll)
while Waiting() do
    state.timer:Cancel()
    worstAura = math.max(worstAura, Count(M.CopyWindow.Paint))
end
print(string.format("%s: All frames with both aura chips, worst frame %.1fk instructions", flavor, worstAura))
Check(worstAura <= 390, string.format("one frame of counting all frames with both aura chips cost %.1fk instructions", worstAura))
popup:Hide()

-- The window opens at the menu's scale.
local menuScale = M.frame:GetScale()
M.frame:SetScale(0.69)
Reopen()
Check(math.abs(popup:GetEffectiveScale() - M.frame:GetEffectiveScale()) < 0.001, string.format(
    "the window's scale is %.3f, the menu's %.3f", popup:GetEffectiveScale(), M.frame:GetEffectiveScale()))
local solid = popup._msuf2SolidFill
Check(solid and solid:IsShown() and solid.colorTexture and solid.colorTexture[4] == 1, "the window is see-through")
popup:Hide()
M.frame:SetScale(menuScale)

-- A frame of the same size that has no castbar says so on its card.
local UP = M.UnitPage
local bare
for _, scope in ipairs(frames) do
    if not Plan.IsGroup(scope) and scope ~= "target" and not UP.CASTBAR_FIELDS[scope] then bare = bare or scope end
end
if UP.CASTBAR_FIELDS.target and bare then
    local base = Snapshot()
    local w, _, h = M.FramePicture.Size("target")
    local conf = UP.EnsureUnitDB(bare)
    conf.width, conf.height = w, h
    mw.core.ApplyService.NoteWrite() -- the fixture wrote the active profile raw
    Reopen()
    M.CopyWindow.SetTab("to")
    Settle()
    Check(Plan.SizeClass("target", bare) == "same", bare .. " did not get Target's size")
    for _, chip in ipairs(Plan.CHIPS) do
        if chip.id == "castbar" then
            Check(not Plan.Offers("target", bare, chip) and not Plan.Offers(bare, "target", chip), "castbar offered for " .. bare)
        end
    end
    local said
    for _, card in ipairs(popup.cards) do
        if card:IsShown() and card.scope == bare then said = card.detail end
    end
    Check(said and said:find("Has no castbar", 1, true), bare .. "'s card says " .. tostring(said))
    print(string.format("%s: same-size %s card says %q", flavor, bare, said))
    popup:Hide()
    Restore(base)
end
Reopen()
World.FireScript(popup, "OnKeyDown", "ESCAPE")
Check(not popup:IsShown(), "Escape did not close the window")
Reopen()
local inside, anchorOver = popup.IsMouseOver, ui.headerAction.IsMouseOver
popup.IsMouseOver = function() return false end
ui.headerAction.IsMouseOver = function() return false end
World.FireScript(popup, "OnEvent", "GLOBAL_MOUSE_DOWN")
popup.IsMouseOver, ui.headerAction.IsMouseOver = inside, anchorOver
Check(not popup:IsShown(), "a click outside did not close the window")
Reopen()
World.FireScript(popup, "OnEvent", "PLAYER_REGEN_DISABLED")
Check(not popup:IsShown(), "combat start did not close the window")
Reopen()
ui:SetScope("player")
mw:RunTimers()
Check(not popup:IsShown(), "a scope change did not close the window")
Reopen()
-- A page change hides the editor and with it the Copy… button (the world does not pass a parent's hide down).
World.FireScript(ui.headerAction, "OnHide")
Check(not popup:IsShown(), "a page change did not close the window")
do
    local groupUI = { scope = "priority" }
    local action = M.EditorShell.Module("groupframes").adapter.HeaderAction("priority", groupUI)
    action.click(ui.headerAction)
    Settle()
    Check(popup:IsShown() and state.scope == "priority" and not popup.now, "Priority opened a different frame")
    popup:Hide()
    Reopen()
    M.CopyWindow.SetTab("to")
    Settle()
    World.FireScript(popup.family, "OnClick", "LeftButton")
    Settle()
    local found
    for _, card in ipairs(popup.cards) do
        if card:IsShown() and card.scope == "priority" then found = card.name:GetText() == Plan.Label("priority") end
    end
    Check(found, "Missing Priority destination label")
    popup:Hide()
end
-- The world has no Blizzard_AuraContainer (a fixture limit the aura copy reports); nothing else may be reported.
for _, message in ipairs(mw.world.reported) do
    Check(message == "MSUF Auras3: Blizzard_AuraContainer is not loaded: MISSING", "reported: " .. message)
end
-- Boss and Arena castbars hang from their frame's bottom edge, the others stand on its top edge. The copy keeps the
-- castbar's place at the frame, read here from the real bars' anchors and heights.
local hung = M.SupportsFrameScope("boss") and "boss" or M.SupportsFrameScope("arena") and "arena"
if hung then
    local C, UF, g, fields = mw.core.Castbars, mw.core.UF, db.general, M.UnitPage.CASTBAR_FIELDS
    Check(UF.Factory.SpawnAll(), "the unit frames did not spawn")
    -- The client's CreateFrame publishes a named frame; the world does not.
    mw.env["MSUF_" .. hung .. "1"] = UF.GetFrame(hung .. "1")
    for _, unit in ipairs({ "target", hung }) do C.Backend.Set(unit, "MSUF", g) end
    C.Driver.CastbarDriver_ApplyBackendState("target")
    C.Pools.kinds[hung].Ensure()
    mw:RunTimers()
    -- From the frame's bottom edge down to the castbar's top edge; negative over or above the frame.
    local function Gap(unit)
        C.Config.Invalidate()
        M.RequestUnitDomains(unit, "TEST", { applyUnit = true, castbar = true })
        mw:RunTimers()
        local bar = unit == hung and C.Pools.kinds[hung].Bar(1) or C.Frames.Get("target")
        local owner = UF.GetFrame(unit == hung and hung .. "1" or "target")
        local point, _, edge, _, y = bar:GetPoint(1)
        Check(point .. edge == (unit == hung and "TOPLEFTBOTTOMLEFT" or "BOTTOMLEFTTOPLEFT"), unit .. "'s castbar left its frame")
        return -y - (unit == hung and 0 or owner:GetHeight() + bar:GetHeight())
    end
    local placed = Snapshot()
    for _, case in ipairs({ { "target", hung, -60 }, { hung, "target", 0 }, { "target", hung, 8 }, { hung, "target", 50 } }) do
        local src, dst, y = unpack(case)
        g[fields[src].offsetY] = y
        local gap = Gap(src)
        for _, castbar in ipairs({ true, false }) do
            local manual = Only("size")
            manual.castbar = castbar
            local before = Snapshot()
            Plan.Begin()
            Check(Plan.Run({ { src, dst } }, manual, "Copy") == 1, src .. " to " .. dst .. ": the copy refused")
            local copied = Gap(dst)
            Check(math.abs(copied - gap) <= 2, string.format("%s's castbar starts %d px below its frame, its copy on %s %d px below",
                src, gap, dst, copied))
            Plan.Begin()
            Check(Plan.Try(src, dst, manual) == 0, src .. " to " .. dst .. ": a second copy still finds changes")
            Restore(before)
        end
        Restore(placed)
    end
    do
        local playerFields, targetFields = fields.player, fields.target
        local before = Snapshot()
        g[playerFields.match], g[targetFields.match] = nil, nil
        g[playerFields.detached], g[targetFields.detached] = false, false
        local castbarAndFrame = Only("size")
        castbarAndFrame.layout = true
        for _, width in ipairs({ 150, 350 }) do
            g[playerFields.w], g[targetFields.w] = width, width
            g[playerFields.offsetX], g[targetFields.offsetX] = 0, 0
            db.player.width, db.target.width = 275, 200
            Plan.Begin()
            Check(Plan.Run({ { "player", "target" } }, castbarAndFrame, "Copy") == 1, "wide Player castbar copy refused")
            Check(db.target.width == 275, "Player to Target frame width was not copied")
            Check(g[targetFields.offsetX] == (275 - width) / 2,
                ("Player to Target width %d lost left edge: %s"):format(width, tostring(g[targetFields.offsetX])))
            g[targetFields.offsetX] = (275 - width) / 2
            db.player.width = 200
            Plan.Begin()
            Check(Plan.Run({ { "target", "player" } }, castbarAndFrame, "Copy") == 1, "wide Target castbar copy refused")
            Check(db.player.width == 275, "Target to Player frame width was not copied")
            Check(g[playerFields.offsetX] == 0,
                ("Target to Player width %d lost left edge: %s"):format(width, tostring(g[playerFields.offsetX])))
        end
        g[playerFields.offsetX], g[targetFields.offsetX] = nil, 44
        Plan.Begin()
        Check(Plan.Run({ { "player", "target" } }, Only("size"), "Copy") == 1, "sparse Player castbar copy refused")
        Check(g[targetFields.offsetX] == 44, "missing Player X overwrote the destination offset")
        Restore(before)
    end
    if fields.boss and fields.arena then
        local playerFields, bossFields = fields.player, fields.boss
        local before = Snapshot()
        db.player.width, db.boss.width = 275, 275
        g[playerFields.w], g[bossFields.w], g[playerFields.offsetX], g[bossFields.offsetX] = 150, 150, 0, 0
        g[playerFields.match], g[bossFields.match] = nil, nil
        g[playerFields.detached], g[bossFields.detached] = false, false
        Plan.Begin()
        Check(Plan.Run({ { "player", "boss" } }, Only("size"), "Copy") == 1, "Player to Boss castbar copy refused")
        Check(g[bossFields.offsetX] == 62.5, ("Player to Boss lost castbar left edge: %s"):format(tostring(g[bossFields.offsetX])))
        g[bossFields.offsetX] = 62.5
        Plan.Begin()
        Check(Plan.Run({ { "boss", "player" } }, Only("size"), "Copy") == 1, "Boss to Player castbar copy refused")
        Check(g[playerFields.offsetX] == 0, ("Boss to Player lost castbar left edge: %s"):format(tostring(g[playerFields.offsetX])))
        Restore(before)
        g[fields.boss.offsetY], g[fields.arena.offsetY] = -7, 3
        Plan.Begin()
        Plan.Run({ { "boss", "arena" } }, Only("size"), "Copy")
        Check(g[fields.arena.offsetY] == -7, "Boss to Arena changed the castbar's offset to " .. g[fields.arena.offsetY])
        Restore(placed)
    end
end
print(string.format("menu_copy_window_smoke %s passed (%d checks)", flavor, checks))
