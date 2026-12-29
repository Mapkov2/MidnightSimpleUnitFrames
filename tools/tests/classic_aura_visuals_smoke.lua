-- classic_aura_visuals_smoke.lua <repoRoot> <client>
--
-- Target auras on the Classic clients, drawn by the whole shipped core graph:
-- the Bar Only display of a duration bar, and the frame border that is redrawn
-- only when its dispel state changed.
local root, flavor = assert(arg[1], "repository root argument missing"), assert(arg[2], "client argument missing")
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, flavor)
local env = world.env
env.MAX_TOTEMS, env.MAX_BOSS_FRAMES, env.TotemFrame = 4, 5, false
env.UnitExists = function(unit) return unit == "player" or unit == "target" end
env.UnitGUID = function(unit) return "GUID-" .. tostring(unit) end
env.UnitHealth, env.UnitHealthMax = function() return 100 end, function() return 100 end
env.UnitPower, env.UnitPowerMax = function() return 0 end, function() return 5 end
local methods = world.widgets.Methods
methods.GetEffectiveScale = function() return 1 end
methods.IsForbidden = methods.IsForbidden or function() return false end
for _, name in ipairs({ "SetRoundLayoutToNearestPixel", "SetScaleAnimationMode", "SetTextureSliceMargins",
    "SetTextureSliceMode", "SetToFinalAlpha", "SetVertexColorFromBoolean" }) do
    methods[name] = methods[name] or function() end
end

-- Two ranks of one spell, which these clients give one name. The aura backend keeps the reader from its load.
local getSpellInfo = env.GetSpellInfo
env.GetSpellInfo = function(id)
    if id == 172 or id == 6222 then return "Corruption", nil, 136118, 0, 0, 0, id end
    return getSpellInfo and getSpellInfo(id)
end

local auras, nextID = {}, 0
local function Aura(helpful, duration, dispelName)
    nextID = nextID + 1
    return { auraInstanceID = nextID, spellId = 900000 + nextID, name = "Aura" .. nextID, icon = 134400 + nextID,
        applications = 1, duration = duration, expirationTime = duration > 0 and 100 + duration or 0,
        isHelpful = helpful, isHarmful = not helpful, dispelName = dispelName, sourceUnit = "target" }
end
local function Visible(unit, filter)
    local out = {}
    for _, aura in ipairs(unit == "target" and auras or {}) do
        if aura.isHarmful == (filter:find("HARMFUL", 1, true) ~= nil) then out[#out + 1] = aura end
    end
    return out
end
env.C_UnitAuras = {
    GetAuraSlots = function(unit, filter)
        local slots = {}
        for _, aura in ipairs(Visible(unit, filter)) do slots[#slots + 1] = aura.auraInstanceID end
        return nil, unpack(slots)
    end,
    GetAuraDataByAuraInstanceID = function(_, id)
        for _, aura in ipairs(auras) do if aura.auraInstanceID == id then return aura end end
    end,
    GetAuraDataByIndex = function(unit, index, filter) return Visible(unit, filter)[index] end,
}
env.C_UnitAuras.GetAuraDataBySlot = env.C_UnitAuras.GetAuraDataByAuraInstanceID

world:LoadGraph("MidnightSimpleUnitFrames", World.Graph(root, World.CoreTOC(world.client.tocSuffix or flavor), env.GetLocale()), world.core)
local failure = world:FirstFailure()
assert(not failure, failure and (failure.file .. ": " .. failure.message))
local core = world.core
local function Profile(general)
    return { _msufProfileSchema = core.ProfilePolicy.CurrentSchema, general = general,
        auras3 = { enabled = true, showTarget = true, shared = {}, perUnit = { target = {
            layout = {}, filters = {}, layoutShared = { showBuffs = true, showDebuffs = true } } } } }
end
world:LoadSavedVariables("MidnightSimpleUnitFrames", { MSUF_GlobalDB = {
    profiles = { Auras = Profile({}), Green = Profile({ aurasCooldownTextUseBuckets = false, useCustomFontColor = true,
        fontColorCustomR = 0, fontColorCustomG = 1, fontColorCustomB = 0 }) },
    char = { ["Tester-Realm"] = { activeProfile = "Auras" } },
} })
world:FireEvent("PLAYER_LOGIN")
world:FireEvent("PLAYER_ENTERING_WORLD", true, false)
local function Settle()
    local timers, n = world.widgets.timers, 0
    while #timers > 0 and n < 3000 do
        local entry = table.remove(timers, 1)
        n = n + 1
        if not entry.cancelled and type(entry.callback) == "function" then entry.callback() end
    end
end
Settle()

local A3, UF = core.MSUF_Auras3, core.UF
do
    local general = env.MSUF_DB.general
    local oldBuckets, oldSafe, oldSafeSeconds = general.aurasCooldownTextUseBuckets,
        general.aurasCooldownTextSafeColor, general.aurasCooldownTextSafeSeconds
    local getFontColor = core.MSUF_GetConfiguredFontColor
    core.MSUF_GetConfiguredFontColor = function() return 0.21, 0.32, 0.43 end
    general.aurasCooldownTextUseBuckets, general.aurasCooldownTextSafeColor = true, nil
    general.aurasCooldownTextSafeSeconds = 60
    local lane = {}
    A3._ClassicCompile.LaneSchema.GlobalTextColors(lane)
    assert(lane.cooldownSafeR == 0.21 and lane.cooldownSafeG == 0.32 and lane.cooldownSafeB == 0.43,
        "unset Safe timer color did not follow configured font color")
    general.aurasCooldownTextSafeColor = { 0.2, 0.8, 0.3 }
    A3._ClassicCompile.LaneSchema.GlobalTextColors(lane)
    general.aurasCooldownTextUseBuckets, general.aurasCooldownTextSafeColor = oldBuckets, oldSafe
    general.aurasCooldownTextSafeSeconds = oldSafeSeconds
    core.MSUF_GetConfiguredFontColor = getFontColor
end
local frame = assert(UF.frames.target, "the target frame did not spawn")
do
    local buttons = A3._ClassicBackend.Buttons
    local lane, button = frame._msufA3State.lanes.buff, frame._msufA3State.lanes.buff[1]
    local oldConfig, oldSetter = lane.config, button.Cooldown.SetCooldownTextColor
    local config = {}
    for key, value in pairs(oldConfig) do config[key] = value end
    config.showCooldown, config.showCooldownText, config.cooldownTextBuckets = true, true, true
    config.cooldownSafeSeconds, config.cooldownWarningSeconds, config.cooldownUrgentSeconds = 60, 15, 5
    config.cooldownNormalR, config.cooldownNormalG, config.cooldownNormalB = 0.21, 0.32, 0.43
    config.cooldownSafeR, config.cooldownSafeG, config.cooldownSafeB = 0.2, 0.8, 0.3
    config.cooldownWarnR, config.cooldownWarnG, config.cooldownWarnB = 1, 0.85, 0.2
    lane.config = config
    local painted = {}
    button.Cooldown.SetCooldownTextColor = function(_, r, g, b) painted = { r, g, b } end
    local function Paint(remaining)
        button.Cooldown._msufA3TextColorPlain = nil
        buttons.UpdateButton(lane, button, "target", {
            auraInstanceID = 800000 + remaining, icon = 134400, duration = 100,
            expirationTime = env.GetTime() + remaining, applications = 1,
        })
        return painted
    end
    local rgb = Paint(90)
    assert(rgb[1] == 0.21 and rgb[2] == 0.32 and rgb[3] == 0.43,
        "actual cooldown painter kept Safe color beyond Safe seconds")
    rgb = Paint(30)
    assert(rgb[1] == 0.2 and rgb[2] == 0.8 and rgb[3] == 0.3,
        "actual cooldown painter lost configured Safe color")
    rgb = Paint(10)
    assert(rgb[1] == 1 and rgb[2] == 0.85 and rgb[3] == 0.2,
        "actual cooldown painter lost Warning color")
    lane.config = oldConfig
    button.Cooldown.SetCooldownTextColor = oldSetter
    button.Cooldown._msufA3TextColorPlain = nil
end
local layout = env.MSUF_DB.auras3.perUnit.target.layoutShared
local function Update(event, payload) return UF.elements.Auras.Update(frame, event, "target", payload) end

-- 1. Bar Only: the icon stays hidden on every drawn button, the bar is what is left ----------------------------
local function Shown(kind)
    local button = frame._msufA3State.lanes[kind][1]
    local bar = button._msufA3DurationBar
    return button.Icon:IsShown(), bar and bar:IsShown() or false, bar and bar:GetValue()
end
local function Expect(what, icon, bar)
    for _, kind in ipairs({ "buff", "debuff" }) do
        local iconShown, barShown = Shown(kind)
        assert(iconShown == icon and barShown == bar, ("%s: the %s icon is %s and its bar is %s"):format(
            what, kind, iconShown and "shown" or "hidden", barShown and "shown" or "hidden"))
    end
end
local function Configure(show, display)
    for _, kind in ipairs({ "buff", "debuff" }) do
        layout[kind .. "ShowDurationBar"], layout[kind .. "DurationBarDisplay"] = show, display
    end
    A3.RefreshUnit("target")
    Settle()
end
auras = { Aura(true, 30), Aura(false, 30, "Magic") }
local timed = auras
Configure(true, "OVERLAY")
Expect("Overlay", true, true)
do
    local tooltip, shownAuraID = env.GameTooltip, nil
    local owner, ownerChecks = nil, 0
    tooltip.SetOwner = function(_, frame) owner = frame end
    tooltip.GetOwner = function() ownerChecks = ownerChecks + 1 return owner end
    tooltip.SetUnitAuraByAuraInstanceID = function(_, _, auraID) shownAuraID = auraID end
    local button = frame._msufA3State.lanes.debuff[1]
    button:GetScript("OnEnter")(button)
    assert(shownAuraID == timed[2].auraInstanceID, "hover did not show the current debuff tooltip")
    ownerChecks = 0
    auras = { Aura(true, 30), Aura(false, 30, "Magic") }
    Update("ForceUpdate")
    assert(button.auraInstanceID == auras[2].auraInstanceID and shownAuraID == auras[2].auraInstanceID,
        "a hovered recycled aura button kept the previous tooltip")
    assert(ownerChecks == 1, "tooltip ownership was checked for unrelated aura buttons")
    button:GetScript("OnLeave")(button)
    ownerChecks = 0
    auras = timed
    Update("ForceUpdate")
    assert(ownerChecks == 0, "tooltip ownership was checked after the pointer left the button")

    -- B2-4: OnLeave must never hide another frame's tooltip, and hiding a hovered button must release ownership.
    local hides = 0
    local origHide = tooltip.Hide
    tooltip.Hide = function(self) hides = hides + 1 owner = nil if origHide then return origHide(self) end end
    button:GetScript("OnEnter")(button)
    local foreign = env.CreateFrame("Frame")
    tooltip:SetOwner(foreign, "ANCHOR_RIGHT")
    hides = 0
    button:GetScript("OnLeave")(button)
    assert(hides == 0 and owner == foreign, "B2-4: OnLeave hid a tooltip owned by another frame")
    button:GetScript("OnEnter")(button)
    assert(owner == button, "B2-4: hover did not reclaim tooltip ownership")
    hides = 0
    button:GetScript("OnHide")(button)
    assert(hides == 1 and owner == nil, "B2-4: OnHide did not release owned GameTooltip")
    tooltip.Hide = origHide
end
Configure(true, "BAR_ONLY")
Expect("Bar Only", false, true)
Update("UNIT_AURA", { updatedAuraInstanceIDs = { timed[1].auraInstanceID, timed[2].auraInstanceID } })
Expect("Bar Only after a refreshed aura", false, true)
auras = { Aura(true, 0), Aura(false, 0, "Magic") }
Update("ForceUpdate")
Expect("Bar Only on a permanent aura", false, true)
local _, _, value = Shown("buff")
assert(value == 1, "Bar Only: the bar of a permanent aura is not full: " .. tostring(value))
Configure(true, "OVERLAY")
Expect("Overlay on a permanent aura", true, false)
auras = timed
Configure(false, "BAR_ONLY")
Expect("Bar Only kept from before, duration bar off", true, false)

-- 2. The frame border follows the dispel state: no redraw while that state stands -------------------------------
local Borders, redraws = UF.elements.Borders, 0
local draw = Borders.Update
Borders.Update = function(owner, event, ...)
    if event == "MSUF_A3_AURA_VISUAL" then redraws = redraws + 1 end
    return draw(owner, event, ...)
end
local magic, buff = timed[2], Aura(true, 30)
Update("ForceUpdate")
assert(frame._msufActiveElements.Borders == true and frame._msufA3DispelActive == true,
    "precondition: the target draws no dispel border for its Magic debuff")
redraws = 0
for _ = 1, 10 do
    auras[3] = buff
    Update("UNIT_AURA", { addedAuras = { buff } })
    auras[3] = nil
    Update("UNIT_AURA", { removedAuraInstanceIDs = { buff.auraInstanceID } })
end
assert(redraws == 0, "10 gained and lost buffs redrew the unchanged dispel border " .. redraws .. " times")
for _ = 1, 10 do Update("ForceUpdate") end
assert(redraws == 0, "10 full updates redrew the unchanged dispel border " .. redraws .. " times")
auras[2] = nil
Update("UNIT_AURA", { removedAuraInstanceIDs = { magic.auraInstanceID } })
assert(redraws == 1 and frame._msufA3DispelActive == false, "a removed Magic debuff did not redraw the border once: " .. redraws)
auras[2] = magic
Update("UNIT_AURA", { addedAuras = { magic } })
assert(redraws == 2 and frame._msufA3DispelActive == true, "a new Magic debuff did not redraw the border once: " .. redraws)
-- "Dispellable by group" keeps its meaning beside a border on any dispel type. These clients have no filter for what the
-- group can dispel: overlay and symbol then follow what the player can dispel, as the border does.
local anyBorder, symbol = { dispel = true, dispelTrigger = "DISPEL_TYPE" }, { enabled = true, trigger = "BY_RAID" }
for scope, spec in pairs({
    unit = { border = anyBorder, dispelOverlay = { enabled = true, trigger = "BY_RAID" }, dispelSymbol = symbol },
    group = { scope = "group", border = anyBorder,
        group = { dispelOverlayEnabled = true, dispelOverlayTrigger = "BY_RAID", dispelSymbol = symbol } },
}) do
    local visual = A3._ClassicCompile.CompileFrameAuraVisual(spec)
    assert(visual.borderTrigger == "DISPEL_TYPE" and visual.overlayTrigger == "BY_ME" and visual.symbol.trigger == "BY_ME",
        scope .. ": Dispellable by group shows " .. visual.overlayTrigger .. " as overlay and " .. visual.symbol.trigger .. " as symbol")
end

-- "Dispellable by me" asks for a unit the player can assist: its filter names dispel types, never a reaction. The border,
-- overlay and symbol of a hostile unit stay off on every Show on, and Any dispel type keeps them.
do
    local db, general, friendly, oldAssist = env.MSUF_DB, env.MSUF_DB.general, false, env.UnitCanAssist
    local asked = 0
    env.UnitCanAssist = function(_, unit) asked = asked + 1 return unit == "player" or friendly end
    local keys = { "dispelOutlineMode", "dispelBorderTrigger", "dispelBorderShowOn" }
    local unitKeys = { "unitDispelOverlayEnabled", "unitDispelOverlayTrigger", "unitDispelSymbolEnabled", "unitDispelSymbolTrigger" }
    local saved, savedUnit = {}, {}
    for _, key in ipairs(keys) do saved[key] = general[key] end
    for _, key in ipairs(unitKeys) do savedUnit[key] = db.target[key] end
    local function Apply()
        UF.Config.Refresh()
        UF.ApplySpec(frame, UF.Config.GetSpec("target"), "MSUF_APPLY", true)
        A3.RefreshUnit("target")
        Settle()
    end
    local function Shows()
        return (frame._msufA3DispelActive and "border " or "") .. (frame._msufA3DispelOverlayActive and "overlay " or "")
            .. (frame._msufA3ClassicDispelSymbolsActive and "symbol" or "")
    end
    auras = { Aura(false, 30, "Magic") }
    general.dispelOutlineMode = 1
    db.target.unitDispelOverlayEnabled, db.target.unitDispelOverlayTrigger = true, "BORDER"
    db.target.unitDispelSymbolTrigger = "BORDER"
    -- With the symbol the lane answers, without it the unit is read directly.
    for _, symbol in ipairs({ true, false }) do
        db.target.unitDispelSymbolEnabled = symbol
        local all = "border overlay " .. (symbol and "symbol" or "")
        for _, case in ipairs({ { "BY_ME", "BOTH", "", all }, { "BY_ME", "FRIENDLY", "", all },
            { "BY_ME", "ENEMY", "", (all:gsub("border ", "")) }, { "DISPEL_TYPE", "BOTH", all, all } }) do
            local trigger, showOn, hostile, assisted = unpack(case)
            general.dispelBorderTrigger, general.dispelBorderShowOn = trigger, showOn
            for _, side in ipairs({ false, true }) do
                friendly = side
                Apply()
                local want = side and assisted or hostile
                assert(Shows() == want, ("%s, Show on %s, %s unit: '%s' instead of '%s'"):format(
                    trigger, showOn, side and "friendly" or "hostile", Shows(), want))
            end
        end
        -- A duel or mind control flips the side with no aura event.
        general.dispelBorderTrigger, general.dispelBorderShowOn = "BY_ME", "BOTH"
        Apply()
        friendly = false
        world:FireEvent("UNIT_FACTION", "target")
        assert(Shows() == "", "the unit turned hostile and keeps: " .. Shows())
        -- Without a debuff to show the client is never asked for the side.
        local magic = auras
        auras, asked = {}, 0
        Update("ForceUpdate")
        assert(asked == 0, "a unit without debuffs asked for its side " .. asked .. " times")
        auras = magic
    end
    for _, key in ipairs(keys) do general[key] = saved[key] end
    for _, key in ipairs(unitKeys) do db.target[key] = savedUnit[key] end
    env.UnitCanAssist, auras = oldAssist, timed
    Apply()
end

-- A lane on the portrait keeps the portrait's place while the portrait is off -----------------------------------------------
do
    local db, dot = env.MSUF_DB, Aura(false, 30)
    dot.spellId, dot.sourceUnit, dot.isFromPlayerOrPlayerPet = 589, "player", true
    local before, oldMode, oldShow, oldShape = auras, db.target.portraitMode, db.target.showPortrait, db.target.portraitShape
    local container = A3.MenuModel.CustomContainer("target", 4, true)
    local saved = {}
    for key, value in pairs(container) do saved[key] = value end
    auras = { dot }
    container.enabled, container.targetDots, container.auraType = true, true, "DEBUFF"
    container.spellIDs, container.customSpellIDs = "589", { [589] = true }
    container.portraitIcon, container.portraitPositionWhenDisabled = true, true
    local function Portrait(mode)
        db.target.portraitMode, db.target.showPortrait = mode, mode ~= "OFF"
        UF.Config.Refresh()
        UF.ApplySpec(frame, UF.Config.GetSpec("target"), "MSUF_APPLY", true)
        A3.RefreshUnit("target")
        Settle()
    end
    local function Visible(region)
        while region do
            if not region:IsShown() then return false end
            if region == frame then return true end
            region = region:GetParent()
        end
        return true
    end
    local function Check(what)
        local lane = frame._msufA3State.lanes.targetDotPortrait
        local holder = frame.MSUFPortraitHolder
        assert(lane and lane.visibleByID[dot.auraInstanceID], what .. ": the portrait lane has no dot")
        assert(lane.frame:GetParent() == holder and Visible(lane.frame), what .. ": the dot on the portrait is not visible")
        return holder
    end
    db.target.portraitShape = "CIRCLE"
    Portrait("LEFT")
    Check("Portrait on")
    local function DotShape(kind) return frame._msufA3State.lanes[kind][1]._msufA3IconShape end
    assert(DotShape("targetDotPortrait") == "CIRCLE", "the dot on a round portrait is " .. tostring(DotShape("targetDotPortrait")))
    container.portraitIcon = false
    Portrait("LEFT")
    assert(DotShape("custom4") == "RECTANGLE", "the normal dot icons lost their own shape: " .. tostring(DotShape("custom4")))
    container.portraitIcon, db.target.portraitShape = true, oldShape
    Portrait("OFF")
    local holder = Check("Portrait switched off")
    assert(not frame.portrait:IsShown(), "the portrait itself came back with its place")
    -- An apply that changes nothing about the auras runs the portrait element alone.
    UF.ApplySpec(frame, UF.Config.GetSpec("target"), "MSUF_APPLY", true)
    Settle()
    Check("Portrait off, frame applied again")
    -- The menu preview puts its sample on the same place.
    local stage = env.CreateFrame("Frame", nil, env.UIParent)
    stage:SetSize(600, 300)
    local previews = core.GF.NewPreviewScene(stage)
    previews:Activate()
    local scene = previews:Unit("target")
    scene:Show()
    local host = scene:Frame()._msufGFFrameAuraPreviewHosts.targetDotPortrait
    local _, place = host:GetPoint(1)
    assert(place ~= nil and place == scene:Frame().MSUFPortraitHolder and place:IsShown(), "the preview's dot is not on the portrait's place")
    scene:Hide()
    container.portraitPositionWhenDisabled = false
    Portrait("OFF")
    assert(not holder:IsShown(), "the place of the portrait stays shown without a lane on it")
    container.portraitPositionWhenDisabled = true
    Portrait("OFF")
    Check("Position kept again")
    -- The Debuffs row leaves a dot to its own container only while that one shows it: with Max 0 the dot stays in the row.
    local placed, max = container.placed, container.placed.max
    container.portraitIcon = false
    for _, case in ipairs({ { 2, "custom4", "debuff" }, { 0, "debuff", "custom4" } }) do
        placed.max = case[1]
        Portrait("OFF")
        local shown, other = frame._msufA3State.lanes[case[2]], frame._msufA3State.lanes[case[3]]
        assert(shown and shown.visibleByID[dot.auraInstanceID], "Max " .. case[1] .. ": the dot is not in " .. case[2])
        assert(not (other and other.visibleByID[dot.auraInstanceID]), "Max " .. case[1] .. ": the dot is in " .. case[3] .. " as well")
    end
    container.portraitIcon, placed.max = true, max
    Portrait("OFF")
    A3.DisableFrame(frame)
    assert(not holder:IsShown(), "disabled auras keep the place of the portrait shown")
    for key in pairs(container) do container[key] = saved[key] end
    auras = before
    Portrait(oldMode)
    db.target.showPortrait = oldShow
    A3.EnableFrame(frame)
    Settle()
end

-- Icons, dispel symbols and frame effects sit in the slot their Layer picks on the scale of the texts and bars -------------
do
    local Layers, V, perUnit = UF.Layers, A3.ClassicVisuals, env.MSUF_DB.auras3.perUnit.target.layout
    local lanes, name = frame._msufA3State.lanes, frame.nameText:GetParent()
    local oldLayer = perUnit.buffLayer
    local function BuffLevel(layer)
        perUnit.buffLayer = layer
        A3.RefreshUnit("target")
        Settle()
        return lanes.buff.frame:GetFrameLevel()
    end
    local nameLayer = (name:GetFrameLevel() - Layers.TextLevel(frame, 0, 0)) / Layers.ELEMENT_LEVEL_STRIDE
    assert(BuffLevel(nameLayer + 1) > name:GetFrameLevel(), "a Layer above the name's keeps the buff icons under the name")
    assert(BuffLevel(nameLayer - 1) < name:GetFrameLevel(), "a Layer below the name's puts the buff icons over the name")
    assert(BuffLevel(0) > frame.hpBar:GetFrameLevel(), "Layer 0 puts the buff icons behind the health bar")
    perUnit.buffLayer = oldLayer
    A3.RefreshUnit("target")
    Settle()

    local symbol = { enabled = true, mode = "ALL", anchor = "TOPRIGHT" }
    local function SymbolLevel(layer)
        symbol.layer = layer
        V.UpdateDispelSymbols(frame, { symbol = symbol }, { Magic = true }, true)
        return frame._msufA3ClassicDispelSymbolPreviewHost:GetFrameLevel()
    end
    assert(SymbolLevel(nameLayer + 1) > name:GetFrameLevel() and SymbolLevel(nameLayer - 1) < name:GetFrameLevel(),
        "the dispel symbols ignore their Layer")
    V.HideDispelSymbols(frame, true)

    local owner = lanes.buff[1]
    local function EffectLevel(kind, layer, priority)
        V.ApplyPreviewFrameEffect(owner, { type = kind, layer = layer, priority = priority }, frame)
        return owner._msufA3ClassicFrameEffectRoot:GetFrameLevel()
    end
    assert(EffectLevel("namecolor", 0) > name:GetFrameLevel(), "the coloured name is painted under the original")
    local tint = EffectLevel("healthtint", 0)
    assert(tint > frame.hpBar:GetFrameLevel() and tint < Layers.TextLevel(frame, 0, 0), "a health tint left the band between bar and texts")
    assert(EffectLevel("healthtint", nameLayer + 1) > name:GetFrameLevel(), "a frame effect ignores its Layer")
    assert(EffectLevel("healthtint", 0, 1) > EffectLevel("healthtint", 0, 10), "priority 1 is no longer the strongest effect")
    V.HidePreviewFrameEffect(owner)
end

-- The Deadly Poison preset covers every rank: these clients name each rank apart ("Deadly Poison II").
if flavor ~= "Mists" then
    local container = A3.MenuModel.CustomContainer("target", 4, true)
    local enabled, spells, custom = container.enabled, container.spellIDs, container.customSpellIDs
    container.enabled = true
    assert(A3.MenuModel.AddCustomContainerSpell("target", 4, "2818"))
    A3.InvalidateUnitRuntimeConfig("target")
    local lane = A3.ResolveUnitFrameConfig("target", frame.MSUFSpec).lanes.custom4
    for _, id in ipairs({ 2818, 2819, 11353, 11354, 25349, flavor == "TBC" and 26968 or nil, flavor == "TBC" and 27187 or nil }) do
        assert(lane.includeSpellIDs[id], "Dots on target misses the Deadly Poison rank " .. id)
    end
    container.enabled, container.spellIDs, container.customSpellIDs = enabled, spells, custom
    A3.InvalidateUnitRuntimeConfig("target")
end

-- A preset blocks every rank of its spells, also on a list from an older or imported profile that holds the spell under a
-- number: the add keeps that key and marks the rank family beside it. A foreign marker value is no list to add to.
do
    local target, Model = env.MSUF_DB.auras3.perUnit.target, A3.MenuModel
    local override, saved, before = target.overrideBlacklist, target.blacklist, auras
    auras = { Aura(false, 30) }
    auras[1].spellId, auras[1].name = 6222, "Corruption"
    local function Blocked(spells, ranks, preset)
        local list = { spells = spells, rankFamilySpellIDs = ranks }
        target.overrideBlacklist, target.blacklist = true, { spells = {}, buffs = { spells = {} }, debuffs = list }
        Model.AddBlacklistSpell("target", 172, "debuff", preset)
        assert(Model.BlacklistCount("target", "debuff") == 1, "the add stored the spell twice")
        A3.RefreshUnit("target")
        Settle()
        return frame._msufA3State.lanes.debuff.visible == 0
    end
    assert(not Blocked({}, nil, false), "a spell added by hand blocks its other ranks")
    assert(Blocked({}, nil, true), "a preset leaves the other ranks of its spell visible")
    assert(Blocked({ [172] = true }, nil, true), "a preset leaves the other ranks of a spell listed as a number visible")
    assert(Blocked({ [172] = true }, { [172] = true }, true), "a rank marker saved as a number is dead")
    assert(Blocked({ [172] = true }, true, true), "a foreign marker value keeps the ranks visible")
    target.overrideBlacklist, target.blacklist, auras = override, saved, before
    A3.RefreshUnit("target")
    Settle()
end

-- The countdown takes font, outline and shadow of the Fonts page and exactly its Text Size, beside its own color --------
do
    local general, perUnit = env.MSUF_DB.general, env.MSUF_DB.auras3.perUnit.target.layout
    local cooldown = frame._msufA3State.lanes.buff[1].Cooldown
    local text = cooldown:CreateFontString(nil, "OVERLAY")
    -- What the client gives the countdown of a CooldownFrameTemplate.
    text:SetFont("Fonts\\FRIZQT__.TTF", 16, "")
    cooldown._msufA3TextRegion = nil
    rawset(cooldown, "GetNumRegions", function() return 1 end)
    rawset(cooldown, "GetRegions", function() return text end)
    local oldBold, oldSize = general.boldText, perUnit.buffCooldownTextSize
    for _, bold in ipairs({ false, true }) do
        general.boldText = bold
        for size = 13, 15 do
            perUnit.buffCooldownTextSize = size
            text:SetTextColor(0.1, 0.2, 0.3)
            A3.RefreshUnit("target")
            Settle()
            local wantPath, wantFlags = core.MSUF_GetGlobalFontSettings()
            local path, height, flags = text:GetFont()
            assert(path == wantPath and flags == wantFlags and height == size, ("countdown at Text Size %d: %s %s %s instead of %s %s"):format(
                size, tostring(path), tostring(height), tostring(flags), tostring(wantPath), tostring(wantFlags)))
        end
    end
    assert(text:GetTextColor() == 0.1, "the font pass recolors a countdown its color cache holds for painted")
    general.boldText, perUnit.buffCooldownTextSize = oldBold, oldSize
    A3.RefreshUnit("target")
    Settle()
    cooldown._msufA3TextRegion = nil
end

-- 3. Color by time off: countdown and duration bar take the default font color --------------------------------
local general = env.MSUF_DB.general
local shown = frame._msufA3State.lanes.buff[1]
local countdown, count = nil, { GetObjectType = function() return "FontString" end }
function count:SetTextColor(r, g, b) countdown = r .. "/" .. g .. "/" .. b end
-- These clients color the countdown through its text region alone.
rawset(shown.Cooldown, "SetCooldownTextColor", false)
rawset(shown.Cooldown, "SetTextColor", false)
shown.Cooldown.GetNumRegions, shown.Cooldown.GetRegions = function() return 1 end, function() return count end
local function FontColor(r, g, b)
    general.useCustomFontColor, general.fontColorCustomR, general.fontColorCustomG, general.fontColorCustomB = true, r, g, b
end
general.aurasCooldownTextUseBuckets = false
FontColor(0, 1, 0)
local barColor
rawset(shown._msufA3DurationBar, "SetStatusBarColor", function(_, r, g, b) barColor = r .. "/" .. g .. "/" .. b end)
Configure(true, "OVERLAY")
assert(countdown == "0/1/0", "the countdown ignores the default font color: " .. tostring(countdown))
assert(barColor == "0/1/0", "the duration bar ignores the default font color: " .. tostring(barColor))
-- A new default font color shows at once, without the next aura event; the same color again costs no scan.
local scans, getSlots = 0, env.C_UnitAuras.GetAuraSlots
env.C_UnitAuras.GetAuraSlots = function(...) scans = scans + 1 return getSlots(...) end
local function Push(r, g, b)
    scans = 0
    core._colorsAPI.SetGlobalFontColor(r, g, b)
    Settle()
end
Push(1, 0, 0)
assert(countdown == "1/0/0" and barColor == "1/0/0", "running timers kept the old font color: " .. countdown .. " " .. barColor)
Push(1, 0, 0)
assert(scans == 0, "the same font color scanned the auras " .. scans .. " times")
-- Another profile paints its own color; picking the old profile's color there is a change again.
assert(env.MSUF_SwitchProfile("Green"))
Settle()
assert(countdown == "0/1/0", "the other profile's font color did not reach the running timers: " .. countdown)
Push(1, 0, 0)
assert(countdown == "1/0/0", "the old profile's font color picked in the new one stayed off: " .. countdown)
-- A scoped apply can see an intermediate picker color before the queued color push runs.
core._colorsAPI.SetGlobalFontColor(0, 0, 1)
A3.RequestScope("target")
assert(countdown == "0/0/1", "target did not compile the intermediate color")
Push(1, 0, 0)
assert(countdown == "1/0/0", "target kept the intermediate font color after cancel: " .. countdown)
Push(1, 0, 0)
assert(scans == 0, "the settled color kept scanning auras")
env.C_UnitAuras.GetAuraSlots = getSlots
print("classic_aura_visuals_smoke: ok (" .. flavor .. ")")
