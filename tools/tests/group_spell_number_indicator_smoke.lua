-- A group spell indicator shown as "Number": the frames draw the digit the previews promise. It stands in the middle of
-- the indicator, follows its Size and its colour, and is there for a buff that does not stack.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local classic = flavor == "Vanilla" or flavor == "TBC" or flavor == "Mists"
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()

local buff = { name = "Rejuvenation", icon = 136081, applications = 1, duration = 12, expirationTime = 500, spellId = 774,
    sourceUnit = "player", isHelpful = true, isHarmful = false, isFromPlayerOrPlayerPet = true, auraInstanceID = 77 }

-- NumericRuleFormatterSharedDocumentation: the last rule whose threshold the value reaches rounds it to its step,
-- clamps it to min and max and prints it.
local function NumericRuleFormatter()
    local formatter, rules = {}, {}
    function formatter:SetBreakpoints(list) rules = list end
    function formatter:AddBreakpoint(rule) rules[#rules + 1] = rule end
    function formatter:FormatNumber(value)
        local rule
        for _, candidate in ipairs(rules) do if value >= candidate.threshold then rule = candidate end end
        if rule.step then value = math.floor(value / rule.step + 0.5) * rule.step end
        if rule.min then value = math.max(rule.min, value) end
        if rule.max then value = math.min(rule.max, value) end
        return rule.format:format(value)
    end
    return formatter
end

local names = {} -- the name overlay part fills it; every other unit keeps the harness answers
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    local env = h.env
    env.MAX_BOSS_FRAMES = 5
    -- The runtime captures these while it loads.
    local unitName, unitExists = env.UnitName, env.UnitExists
    env.UnitName = function(unit)
        if names[unit] then return names[unit], nil end
        return unitName(unit)
    end
    env.UnitExists = function(unit) return names[unit] ~= nil or unitExists(unit) end
    env.UnitIsConnected = env.UnitExists
    -- Edit Mode inputs the widget stub lacks.
    for _, name in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets", "SetMaxLetters",
        "ClearFocus", "SetCursorPosition", "HighlightText", "SetAutoFocus" }) do
        h.widgets.Methods[name] = h.widgets.Methods[name] or function() end
    end
    env.GetCursorPosition = function() return 0, 0 end
    if classic then
        local auras = env.C_UnitAuras
        local function Has(unit, filter) return unit == "party1" and filter:find("HELPFUL", 1, true) ~= nil end
        auras.GetAuraSlots = function(unit, filter) if Has(unit, filter) then return nil, 1 end end
        auras.GetAuraDataBySlot = function(unit) return unit == "party1" and buff or nil end
        auras.GetAuraDataByIndex = function(unit, index, filter) return index == 1 and Has(unit, filter) and buff or nil end
        auras.GetAuraDataByAuraInstanceID = function(unit, id) return unit == "party1" and id == 77 and buff or nil end
        return
    end
    local loadGraph = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return loadGraph(self, addon, ...) end
    end
    env.C_AddOns.IsAddOnLoaded = function() return true end
    env.UnitCanAssist = function() return true end
    env.INVSLOT_MAINHAND, env.INVSLOT_OFFHAND = 16, 17
    env.C_StringUtil = { CreateNumericRuleFormatter = NumericRuleFormatter }
    -- The native container builds the button of a slot at once and keeps the count region it is given.
    local M = h.widgets.Methods
    local function Noop() end
    for _, name in ipairs({ "SetAuraGroupFilterString", "SetAuraGroupLayout", "SetAuraGroupMaxFrameCount",
        "SetAuraGroupCandidateFilters", "SetAuraGroupSortMethod", "AddAuraGroup", "SetAuraSlotFilterString",
        "SetAuraSlotCandidateFilters", "SetAuraSlotSortMethod", "AddItemEnchantment", "SetFlowLayoutAnchorPoint",
        "SetFlowLayoutGrowthDirection", "SetFlowLayoutMaximumLineSize", "SetIcon", "ClearIcon",
        "SetDurationCooldown", "ClearDurationCooldown", "SetDurationBar", "ClearDurationBar",
        "ClearDurationText", "ClearApplicationCount", "AddDispelTypeTexture", "ClearDispelTypeTextures",
        "SetDispelTypeText", "ClearDispelTypeText", "SetCancelAuraButtons" }) do
        M[name] = Noop
    end
    function M:SetApplicationCount(region, options) self.count, self.formatter = region, options and options.formatter end
    function M:SetDurationText(region) self.timer = region end
    function M:AddAuraSlot(_, _, options) options.initializeFrame(env.CreateFrame("Button", nil, self)) end
    function M:SetEnabled(enabled) self.nativeEnabled = enabled end
    function M:IsEnabled() return self.nativeEnabled ~= false end
    function M:GetUnit() return self.nativeUnit end
    function M:SetUnit(unit) self.nativeUnit = unit end
end })

local env, GF, A3 = h.env, h.GF, h.core.MSUF_Auras3
GF.EnsureDB()
local spec = classic and "ClassicDruid" or "RestorationDruid"
if not (GF.SpellIndicators.SpellIDs[spec] and GF.SpellIndicators.SpellIDs[spec].Rejuvenation) then
    for key, ids in pairs(GF.SpellIndicators.SpellIDs) do if ids.Rejuvenation then spec = key end end
end
local spell = { enabled = true, onlyOwn = true, color = { 1, 0, 0, 1 },
    placed = { type = "number", size = 30, anchor = "TOPLEFT", x = 0, y = 0 } }
local conf = GF.GetConf("party")
conf.enabled = true
conf.spellIndicators = { enabled = true, spec = spec, specs = { [spec] = { Rejuvenation = spell } } }
A3.EnsureDB().enabled = true
h:SetRoster({ "player", "party1" })

local host = env.CreateFrame("Frame", nil, env.UIParent)
host:SetSize(400, 300)
local scene = GF.NewPreviewScene(host)
scene:Activate()
local sample = assert(scene:Group("party", 1, { immediate = true }):Frames()[1])

local function Apply()
    GF.InvalidateCompiledSpecs("party")
    GF.RefreshHeaderLayout()
    A3.BumpRuntimeConfig()
    h:RunTimers()
    h:RunDeferred()
    for _, frame in ipairs(h:Children(GF.headers.party)) do A3.EnableFrame(frame) end
    h:RunTimers()
end

local function Look(region)
    local point, _, _, x, y = region:GetPoint(1)
    local _, size = region:GetFont()
    local r, g, b = region:GetTextColor()
    return ("%.2f px %.1f/%.1f/%.1f %s %d %d"):format(size, r, g, b, point, x, y)
end

--- The number of party1's frame and what the client writes into it for a buff with this many applications.
local function Live(applications)
    buff.applications = applications
    if classic then
        h:Event("UNIT_AURA", "party1", { isFullUpdate = true })
        h:RunTimers()
        for _, button in ipairs(h.widgets.frames) do
            local cfg = button._msufA3LayoutConfig
            if cfg and cfg.visual == "number" and button:IsShown() then
                return button.Count, button.Count:IsShown() and tostring(button.Count:GetText()) or ""
            end
        end
    else
        for i = #h.widgets.frames, 1, -1 do
            local button = h.widgets.frames[i]
            local slot = button._msufA3SpellIndicatorSlot
            if slot and slot.visual == "number" and slot.unit == "party1" and button.count then
                -- Blizzard_CustomAuraButton.lua, ApplyApplicationCount.
                local text = button.formatter and button.formatter:FormatNumber(applications)
                    or applications > 1 and tostring(applications) or ""
                return button.count, button.count:IsShown() and text or ""
            end
        end
    end
    error("party1 has no Number indicator")
end

for _, case in ipairs({ { size = 30, scale = 100, color = { 1, 0, 0, 1 }, want = "21.60 px 1.0/0.0/0.0 CENTER 0 0" },
    { size = 12, scale = 100, color = { 0, 1, 0, 1 }, want = "8.64 px 0.0/1.0/0.0 CENTER 0 0" },
    { size = 30, scale = 200, color = { 0, 0, 1, 1 }, want = "43.20 px 0.0/0.0/1.0 CENTER 0 0" },
    -- Show Stack Count belongs to the icons: the digit is all a Number indicator has.
    { size = 30, scale = 100, color = { 1, 0, 0, 1 }, want = "21.60 px 1.0/0.0/0.0 CENTER 0 0", style = { showStacks = false } },
    }) do
    conf.spellIndicators.style = case.style
    spell.placed.size, spell.color, conf.spellIndicators.iconScale = case.size, case.color, case.scale
    Apply()
    local size = case.size * case.scale / 100
    local preview = assert(GF.PreviewSpellSample(sample, host, { visual = "number", size = size, width = size, height = size,
        anchor = "TOPLEFT", x = 0, y = 0, color = case.color }))._stack
    assert(Look(preview) == case.want, "the preview draws the number as " .. Look(preview))
    local region, single = Live(1)
    assert(Look(region) == case.want, ("Size %d, icon scale %d: the frame draws the number as %s, the preview as %s")
        :format(case.size, case.scale, Look(region), case.want))
    assert(single == "1", "a buff with one application shows \"" .. single .. "\" instead of 1")
    if not classic then
        for i = #h.widgets.frames, 1, -1 do
            local button = h.widgets.frames[i]
            local slot = button._msufA3SpellIndicatorSlot
            if slot and slot.visual == "number" and slot.unit == "party1" then
                assert(button.Icon == nil, "number indicator allocated an unused icon texture")
                break
            end
        end
    end
    local _, stacked = Live(3)
    assert(stacked == "3", "a buff with three applications shows \"" .. stacked .. "\"")
    if not classic then
        -- Blizzard_MawBuffs.lua: the client reports 0 applications for a buff that cannot stack.
        local _, unstacked = Live(0)
        assert(unstacked == "1", "a buff that cannot stack shows \"" .. unstacked .. "\" instead of 1")
    end
end

-- An icon keeps the stack text of the Spell Icon Style.
spell.placed.type, conf.spellIndicators.iconScale = "icon", 100
conf.spellIndicators.style = { stackSize = 14, stackAnchor = "TOPRIGHT", stackX = 2, stackY = 3 }
Apply()
buff.applications = 3
h:Event("UNIT_AURA", "party1", { isFullUpdate = true })
h:RunTimers()
local function IconSlot()
    local icon, config, owner
    for _, button in ipairs(h.widgets.frames) do
        local cfg = button._msufA3LayoutConfig or button._msufA3SpellIndicatorSlot
        -- A container of an earlier style is switched off and kept for its return.
        local off = button:GetParent() and button:GetParent().nativeEnabled == false
        if cfg and not off and cfg.visual == "icon" and cfg.unit == "party1" and cfg.size == 30 then icon, config, owner = button.Count, cfg, button end
    end
    return icon, config, owner
end
local icon = IconSlot()
assert(icon and Look(icon):find("^14.00 px 1.0/1.0/1.0 TOPRIGHT 2 3$"), "the icon's stack count lost the Spell Icon Style: "
    .. (icon and Look(icon) or "no icon"))
conf.spellIndicators.style.showStacks = false
Apply()
local _, bare = IconSlot()
assert(bare.showStacks == false, "Show Stack Count off leaves the count on an icon")

-- The counts of the samples have the colour of the live ones: the font colour, on Classic the saved stack colour.
local general, colors = env.MSUF_DB.general, h.core._colorsAPI
local lanes = conf.auras.buff
conf.auras.enabled, lanes.enabled, lanes.showStacks, lanes.showCooldownText = true, true, true, true
conf.spellIndicators.style = {}
local menuScene = scene:Group("party", 2, { immediate = true })

local function Colour(region)
    return ("%.1f/%.1f/%.1f"):format(region:GetTextColor())
end
--- Every shown `key` text of the samples' aura icons and Spell Icons.
local function CheckSamples(frames, key, want, label)
    for _, pool in ipairs({ "_msufGFFrameAuraPreviews", "_msufGFSpellIndicatorPreviews" }) do
        local seen = 0
        for _, frame in ipairs(frames) do
            for _, visual in ipairs(frame[pool] or {}) do
                local text = visual:IsShown() and visual[key]
                if text and text:IsShown() then
                    seen = seen + 1
                    assert(Colour(text) == want, ("%s: %s%s is %s instead of %s"):format(label, pool, key, Colour(text), want))
                end
            end
        end
        assert(seen > 0, label .. ": " .. pool .. " shows no " .. key)
    end
end
--- One colour setup on the live Spell Icon, in the menu, in Edit Mode and on a selected Spell Icon.
local function CheckColours(key, want, label)
    Apply()
    if classic then h:Event("UNIT_AURA", "party1", { isFullUpdate = true }) h:RunTimers() end
    local count, cfg, button = IconSlot()
    local live = key == "_stack" and count or button.timer
    -- Classic colours the countdown of the Cooldown widget from the compiled lane.
    live = live and Colour(live) or ("%.1f/%.1f/%.1f"):format(cfg.cooldownNormalR, cfg.cooldownNormalG, cfg.cooldownNormalB)
    assert(live == want, label .. ": the live Spell Icon" .. key .. " is " .. live .. " instead of " .. want)
    menuScene:Refresh()
    CheckSamples(menuScene:Frames(), key, want, label .. ", menu")
    env.MSUF_UnitEditModeActive = true
    assert(GF.ShowPreview("party", 2, { immediate = true }) ~= false, "Edit Mode samples did not open")
    h:RunTimers()
    CheckSamples(GF._previewFrames.party, key, want, label .. ", Edit Mode")
    GF.HidePreview("party")
    env.MSUF_UnitEditModeActive = nil
    for _, visual in ipairs(key == "_timer" and { "icon", "bar" } or { "icon" }) do
        local selected = GF.PreviewSpellSample(menuScene:Frames()[1], host, { visual = visual, size = 30, width = 30, height = 30,
            anchor = "TOPLEFT", x = 0, y = 0, color = { 0, 1, 1, 1 }, showStacks = true, showCooldownText = true })
        assert(Colour(selected[key]) == want, label .. ": the selected " .. visual .. key .. " is " .. Colour(selected[key]))
    end
end
--- A profile tried on in the menu brings its own colours; the active one is back afterwards.
local function CheckTriedOn(key, want, active)
    menuScene.choiceProfile = setmetatable({ general = setmetatable({ useCustomFontColor = true, fontColorCustomR = 0,
        fontColorCustomG = 0, fontColorCustomB = 1, aurasStackCountColor = { 1, 1, 0 } }, { __index = general }) },
        { __index = env.MSUF_DB })
    menuScene:RefreshData()
    CheckSamples(menuScene:Frames(), key, want, "tried-on profile")
    menuScene.choiceProfile = nil
    menuScene:RefreshData()
    CheckSamples(menuScene:Frames(), key, active, "active profile again")
end
CheckColours("_stack", "1.0/1.0/1.0", "default")
colors.SetGlobalFontColor(1, 0, 0)
CheckColours("_stack", classic and "1.0/1.0/1.0" or "1.0/0.0/0.0", "red font")
general.aurasStackCountColor = { 0, 1, 0 }
CheckColours("_stack", classic and "0.0/1.0/0.0" or "1.0/0.0/0.0", "red font, green stacks saved")
CheckTriedOn("_stack", classic and "1.0/1.0/0.0" or "0.0/0.0/1.0", classic and "0.0/1.0/0.0" or "1.0/0.0/0.0")
local numbered = GF.PreviewSpellSample(menuScene:Frames()[1], host, { visual = "number", size = 30, anchor = "TOPLEFT", color = { 0, 1, 1, 1 } })
assert(Colour(numbered._stack) == "0.0/1.0/1.0", "a Number indicator lost its own colour")
general.aurasStackCountColor = nil
colors.ResetGlobalFontToPalette()
CheckColours("_stack", "1.0/1.0/1.0", "font colour reset")
-- Countdowns start in the font colour on every client.
CheckColours("_timer", "1.0/1.0/1.0", "default")
colors.SetGlobalFontColor(1, 0, 0)
CheckColours("_timer", "1.0/0.0/0.0", "red font")
CheckTriedOn("_timer", "0.0/0.0/1.0", "1.0/0.0/0.0")
colors.ResetGlobalFontToPalette()
CheckColours("_timer", "1.0/1.0/1.0", "font colour reset")

if flavor == "Mainline" then
    local si = conf.spellIndicators
    local entries = si.specs[spec]
    local function CheckRejuvenation(expected)
        local group = GF.CompileSpecFromConf("party", conf, 5)
        local compiled = group.spellIndicators
        local watched = compiled.watched and compiled.watched[774] or false
        local included = group.auras.trackedBuffIncludeHash
        local slots = A3.SpellIndicators.CompileSlots("party1", compiled)
        local visual
        for _, slot in ipairs(slots and slots.slots or {}) do
            if slot.auraName == "Rejuvenation" then visual = slot.visual end
        end
        assert(watched == (expected ~= nil), "unexpected Rejuvenation watch")
        assert(visual == expected, "unexpected Rejuvenation slot")
        assert((included and included[774] or false) == (expected ~= nil), "unexpected Rejuvenation buff filter")
        assert(group.auras.showTrackedBuffs == false, "tracked buffs unexpectedly enabled")
        return group.auras.trackedBuffTrackedCount
    end
    local function CheckDefaults(saved, expected)
        entries.Rejuvenation = saved
        local count = CheckRejuvenation(expected)
        GF.SpellIndicators.EnsureSpecConfig(si, spec)
        assert(CheckRejuvenation(expected) == count, "default fill changed tracked buff count")
        return count
    end
    CheckDefaults(nil, "icon")
    local disabledCount = CheckDefaults({ enabled = false }, nil)
    assert(CheckDefaults(false, nil) == disabledCount, "disabled Rejuvenation changed tracked buff count")
    assert(entries.Rejuvenation == false, "filling spec defaults re-enabled Rejuvenation")
    entries.Rejuvenation = spell
end
-- Editing the IDs keeps the same custom icon and registry key.
spell.spells = "" -- a named built-in still resolves from the spec
local custom = { enabled = true, autoBlacklist = true, spellID = 1459, placed = { type = "icon" } }
conf.spellIndicators.specs[spec]["1459"] = custom
local function CheckCustomIDs(text, primary, secondary)
    custom.spells = text
    GF.SpellIndicators.RefreshFromDB()
    local compiled = GF.CompileSpecFromConf("party", conf, 2)
    local indicators, item = compiled.spellIndicators
    for _, candidate in ipairs(indicators.items) do
        if candidate.auraName == "1459" then item = candidate end
    end
    assert((item ~= nil) == (primary or secondary), "an empty custom list must remove the compiled icon")
    local function CheckIDs(ids, source)
        assert((ids and ids[1459] == true or false) == primary, source .. " kept the wrong primary ID for " .. tostring(text))
        assert((ids and ids[21562] == true or false) == secondary, source .. " kept the wrong secondary ID for " .. tostring(text))
    end
    if item then CheckIDs(item.includeSpellIDs, "custom icon") end
    CheckIDs(indicators.watched, "watched spells")
    CheckIDs(compiled.auras.trackedBuffIncludeHash, "tracked buffs")
    CheckIDs(compiled.auras.buffBlacklistHash, "automatic blacklist")
    assert(indicators.watched and indicators.watched[774], "named Rejuvenation lost its spec ID")
end
local function CheckEdits(marker)
    custom.custom = marker
    CheckCustomIDs("1459,21562", true, true)
    CheckCustomIDs("1459", true, false)
    CheckCustomIDs("21562", false, true)
    CheckCustomIDs("", false, false)
    CheckCustomIDs(nil, true, false) -- legacy entry without an editable list
end
CheckEdits(true)
CheckEdits(nil) -- older numeric keys also expose the editable list

-- Name Overlay copies the frame's name. With the name switched off it shows none, as after a reload.
local sealed = false
names.party1, names.target = "Anna", "Anna"
h.widgets.Methods.CanBeAccessedInContext = function() return not sealed end
local db = env.MSUF_DB
-- The range poll of a live target repeats for as long as it is on, so the queue would never run empty.
db.target.showName, db.target.rangeFadeEnabled = true, false
local auras = A3.EnsureDB()
auras.perUnit.target = auras.perUnit.target or {}
local lane = auras.perUnit.target
lane.enabled, lane.overrideSharedLayout, lane.layoutShared = true, true, lane.layoutShared or {}
lane.layoutShared.showDebuffs, lane.layoutShared.debuffFrameEffectType = true, "namecolor"
conf.spellIndicators.specs[spec] = { Rejuvenation = { enabled = true, onlyOwn = true, color = { 1, 0, 0, 1 },
    frame = { type = "namecolor", color = { 1, 0, 1, 1 } } } }
conf.showName = true

local function Member()
    for _, frame in ipairs(h:Children(GF.headers.party)) do if frame.MSUFUnitKey == "party1" then return frame end end
end
local function Overlay(frame)
    if classic then
        h:Event("UNIT_AURA", "party1", { isFullUpdate = true })
        h:RunTimers()
    end
    for _, button in ipairs(h.widgets.frames) do
        local drawn = button._msufA3ClassicFrameEffectRoot
        if drawn and drawn._name and drawn._msufA3EffectDrawn and button._msufA3ClassicFrameEffectFrame == frame then
            return drawn._name:GetText() or ""
        end
    end
    for button in pairs(frame._msufA3SpellIndicatorEffectButtons or {}) do
        local overlay = button._msufA3SpellIndicatorNameOverlay
        if overlay and overlay._msufA3NameSource then return overlay:GetText() or "" end
    end
end
local function Expect(frame, want, label)
    if want ~= "" then
        local name = frame.nameText:GetText()
        assert(frame.nameText:IsShown() and name == want, ("%s, %s: the frame itself shows %s instead of %q")
            :format(frame.MSUFUnitKey, label, tostring(name), want))
    end
    local shown = Overlay(frame)
    assert(shown == want, ("%s, %s: the name overlay shows %s instead of %q")
        :format(frame.MSUFUnitKey, label, tostring(shown), want))
end
--- The requests of the menu's Show Name switches.
local function Switch(key, on)
    local service = h.core.ApplyService
    if key == "target" then
        db.target.showName = on
        service.RequestUnitDomains("target", "MSUF2_SHOW_NAME_TEXT")
    else
        conf.showName = on
        service.RequestGroup("party", "font", "GF_PAGE")
    end
    h:RunDeferred()
end
local function Rename(frame, name)
    names[frame.MSUFUnitKey] = name
    h:Event(frame.MSUFUnitKey == "target" and "PLAYER_TARGET_CHANGED" or "UNIT_NAME_UPDATE", frame.MSUFUnitKey)
    h:RunDeferred()
end
Apply()
h.core.UF.Config.Refresh()
h.core.UF.Apply("target")
A3.EnableFrame(h.core.UF.frames.target)
h:Event("UNIT_NAME_UPDATE", "party1")
h:Event("PLAYER_TARGET_CHANGED")
h:RunDeferred()
-- The Classic unit lanes draw no frame effect.
for _, frame in ipairs(classic and { Member() } or { Member(), h.core.UF.frames.target }) do
    local key = frame.MSUFUnitKey
    Expect(frame, "Anna", "name on")
    Rename(frame, "Berta")
    Expect(frame, "Berta", "name on, next name")
    Switch(key, false)
    Expect(frame, "", "name off")
    Rename(frame, "Carla")
    Expect(frame, "", "name off, next name")
    Switch(key, true)
    Expect(frame, "Carla", "name on again")
    if not classic then
        -- A sealed aura button refuses the write; the end of the restriction delivers it.
        sealed = true
        Switch(key, false)
        sealed = false
        h:Event("ADDON_RESTRICTION_STATE_CHANGED")
        h:Event("PLAYER_REGEN_ENABLED")
        Expect(frame, "", "name switched off while sealed")
        Switch(key, true)
        Expect(frame, "Carla", "name on after the restriction")
    end
end

-- Edit Mode stands in for an absent target and hands the frame back. A name switched off in between stays away.
local target, editor = h.core.UF.frames.target, h.core.PublicGlobals.MSUF_EM2.State
local function Effect(kind)
    lane.layoutShared.debuffFrameEffectType = kind
    h.core.ApplyService.RequestAuras("target", "MSUF2_AURAS")
    h:RunDeferred()
end
local toggleMotion = h.core.PublicGlobals.MSUF_TogglePreviewAnimation
local function MotionTick()
    local driver
    for _, frame in ipairs(h.widgets.frames) do if frame.frameName == "MSUF_PreviewAnimationDriver" then driver = frame end end
    assert(driver:GetScript("OnUpdate"), "the preview animation stopped early")(driver, 0.06)
end
for _, case in ipairs({ { "name kept in Edit Mode" }, { "name switched off in Edit Mode", off = true },
    { "name switched off while Motion runs", off = true, motion = true },
    { "name switched off, next target inside Edit Mode", off = true, inside = true } }) do
    local label, off = case[1], case.off == true
    Rename(target, "Anna")
    Rename(target, nil)
    assert(editor.Enter("target"))
    h:RunDeferred()
    assert(target._msufPreviewAnimUnitRestore, "Edit Mode shows no stand-in for the absent target")
    if case.motion then
        assert(toggleMotion("edit_mode"))
        MotionTick()
    end
    if off then Switch("target", false) end
    if case.motion then MotionTick() end
    if case.inside then Rename(target, "Carla") end
    editor.Exit()
    h:RunDeferred()
    assert(not target._msufPreviewAnimUnitRestore, "the stand-in outlived Edit Mode")
    Rename(target, "Berta")
    local want = off and "" or "Berta"
    assert(target.nameText:GetText() == want and target.nameText:IsShown() == not off,
        label .. ": the frame holds " .. tostring(target.nameText:GetText()))
    if not classic then
        -- The parked buttons of the first effect come back with a fresh copy of the name.
        Effect("border")
        Effect("namecolor")
        Expect(target, want, label)
    end
    Switch("target", true)
    assert(target.nameText:GetText() == "Berta" and target.nameText:IsShown(), label .. ": the name did not come back")
    if not classic then Expect(target, "Berta", label .. ", on again") end
end
print("group_spell_number_indicator_smoke " .. flavor .. ": PASS")
