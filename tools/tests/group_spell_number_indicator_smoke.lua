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

local h = Harness.New(root, flavor, { beforeBoot = function(h)
    local env = h.env
    env.MAX_BOSS_FRAMES = 5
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
        "SetDurationCooldown", "ClearDurationCooldown", "SetDurationBar", "ClearDurationBar", "SetDurationText",
        "ClearDurationText", "ClearApplicationCount", "AddDispelTypeTexture", "ClearDispelTypeTextures",
        "SetDispelTypeText", "ClearDispelTypeText", "SetCancelAuraButtons" }) do
        M[name] = Noop
    end
    function M:SetApplicationCount(region, options) self.count, self.formatter = region, options and options.formatter end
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
    local icon, config
    for _, button in ipairs(h.widgets.frames) do
        local cfg = button._msufA3LayoutConfig or button._msufA3SpellIndicatorSlot
        if cfg and cfg.visual == "icon" and cfg.unit == "party1" and cfg.size == 30 then icon, config = button.Count, cfg end
    end
    return icon, config
end
local icon = IconSlot()
assert(icon and Look(icon):find("^14.00 px 1.0/1.0/1.0 TOPRIGHT 2 3$"), "the icon's stack count lost the Spell Icon Style: "
    .. (icon and Look(icon) or "no icon"))
conf.spellIndicators.style.showStacks = false
Apply()
local _, bare = IconSlot()
assert(bare.showStacks == false, "Show Stack Count off leaves the count on an icon")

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
print("group_spell_number_indicator_smoke " .. flavor .. ": PASS")
