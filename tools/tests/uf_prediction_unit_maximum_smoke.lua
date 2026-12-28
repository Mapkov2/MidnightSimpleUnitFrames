-- Heal, shield and heal-absorb bars show an amount as a share of the unit's maximum health. Another unit on the frame
-- or a changed maximum can arrive while a bar has no amount; the next amount must be drawn against the new maximum.
-- Usage: lua uf_prediction_unit_maximum_smoke.lua <repoRoot> <flavor>
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2], "client required")
-- Mainline and Forever return protected numbers and may answer no incoming heals with nil; the Classic clients return
-- plain numbers, and 0 for no amount.
local protected = flavor == "Mainline" or flavor == "Forever"

local w
local unit = { health = 5000, maximum = 10000, shield = 0, healAbsorb = 0, heal = not protected and 0 or nil }
local payload, maxReads, shieldReads = {}, 0, 0
local function Answer(field)
    local number = unit[field]
    if not (w and protected) or number == nil then return number end
    local value = w.Secrets.New("number")
    payload[value] = number
    return value
end

local function ReadShield()
    shieldReads = shieldReads + 1
    return Answer("shield")
end

-- Keep the shield payload observable through the two opaque text operations.
-- The generic client stub otherwise returns the same dummy table for both.
local function ShieldText(value)
    if w and w.Secrets.IsSecret(value) then
        local text = w.Secrets.New("string")
        payload[text] = payload[value]
        return text
    end
    return tostring(value)
end
w = dofile(root .. "/tools/tests/health_tick_world.lua").New(root, flavor, { beforeFile = function(path, env)
    if path:find("MSUF_UF_Text_Format.lua", 1, true) then
        env.C_StringUtil = { TruncateWhenZero = ShieldText, WrapString = ShieldText }
    end
    env.Enum.PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 } -- a new target checks its range on Forever
    env.UnitCanAttack = function() return false end
    env.UnitHealth = function() return Answer("health") end
    env.UnitHealthMax = function() maxReads = maxReads + 1 return Answer("maximum") end
    env.UnitGetIncomingHeals = function() return Answer("heal") end
    env.UnitGetTotalAbsorbs = ReadShield
    env.UnitGetTotalHealAbsorbs = function() return Answer("healAbsorb") end
end })
w.S.secret = protected
w.core.ExportPublic("MSUF_GF_PredictionSync", true) -- amounts are drawn with their event, not on the next frame

local function Check(condition, message, ...)
    if not condition then error(flavor .. ": " .. message:format(...), 2) end
end

local BARS = {
    { bar = "incomingHealBar", amount = "heal", event = "UNIT_HEAL_PREDICTION", label = "incoming heal" },
    { bar = "absorbBar", amount = "shield", event = "UNIT_ABSORB_AMOUNT_CHANGED", label = "shield" },
    { bar = "healAbsorbBar", amount = "healAbsorb", event = "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", label = "heal absorb" },
}
local function Send(frame, token, amount)
    for _, entry in ipairs(BARS) do
        unit[entry.amount] = amount
        if amount == 0 and protected and entry.amount == "heal" then unit.heal = nil end
        w:Fire(frame, token, entry.event)
    end
end
local function CheckAmounts(frame, token, amount, when)
    Send(frame, token, amount)
    for _, entry in ipairs(BARS) do
        local bar = frame[entry.bar]
        local _, maximum = bar:GetMinMaxValues()
        maximum = payload[maximum] or maximum
        Check(bar:IsShown() and (payload[bar.value] or bar.value) == amount, "%s: the %s of %d is not drawn %s",
            token, entry.label, amount, when)
        Check(maximum == unit.maximum, "%s: the %s of %d fills %.0f %% of the health bar instead of %.0f %% %s",
            token, entry.label, amount, amount / maximum * 100, amount / unit.maximum * 100, when)
    end
end

for _, case in ipairs({
    { frame = w.single, token = "target", event = "PLAYER_TARGET_CHANGED", when = "after a target change" },
    { frame = w.group, token = "raid1", event = "UNIT_MAXHEALTH", when = "after the maximum health changed" },
}) do
    local frame, token = case.frame, case.token
    for _, maximum in ipairs({ 10000, 4000, 20000 }) do
        -- The unit or its maximum changes while nothing heals, shields or eats heals.
        Send(frame, token, 0)
        unit.health, unit.maximum = maximum / 2, maximum
        w:Fire(frame, case.event ~= "PLAYER_TARGET_CHANGED" and token or nil, case.event)
        CheckAmounts(frame, token, 1000, case.when)
        -- The next amounts of the same unit find the maximum in place.
        w:StartCounting()
        CheckAmounts(frame, token, 1200, "on the same unit")
        Send(frame, token, 0)
        CheckAmounts(frame, token, 800, "on the same unit")
        Check(not w:StopCounting().SetMinMaxValues, "%s: an amount event wrote the unchanged maximum again", token)
    end
end

-- A CURRENT-only bar still needs the absolute range. Hand the very same
-- maximum to every prediction bar within this one event, even when protected.
do
    local frame, UF = w.single, w.UF
    local target = UF.Config.GetDB().target
    target.hpPowerTextOverride = true
    target.textLeft, target.textCenter, target.textRight = "NONE", "NONE", "CURRENT"
    UF.Config.Refresh()
    UF.ApplySpec(frame, UF.Config.GetSpec("target"), "MSUF_APPLY", true)
    Check(frame._msufHealthValuePlan == 2, "CURRENT did not select the absolute health bar")
    for _, maximum in ipairs({ 8000, 16000, 4000 }) do
        unit.health, unit.maximum, maxReads = maximum / 2, maximum, 0
        w:Fire(frame, "target", "UNIT_MAXHEALTH")
        local _, range = frame.hpBar:GetMinMaxValues()
        Check((payload[range] or range) == maximum and (payload[frame.hpBar.value] or frame.hpBar.value) == unit.health,
            "wrong CURRENT health fill or range after a maximum change")
        for _, entry in ipairs(BARS) do
            local _, actual = frame[entry.bar]:GetMinMaxValues()
            Check(rawequal(actual, range), "%s did not use the bar's current maximum", entry.label)
        end
        Check(maxReads == 1, "CURRENT reads the maximum %d times per maximum change", maxReads)
        w:Fire(frame, "target", "UNIT_HEALTH")
        Check(maxReads == 1, "CURRENT re-read a warm maximum")
        unit.maximum, maxReads = maximum * 2, 0
        w:Fire(frame, nil, "PLAYER_TARGET_CHANGED")
        local _, nextRange = frame.absorbBar:GetMinMaxValues()
        Check(maxReads == 1 and (payload[nextRange] or nextRange) == unit.maximum,
            "target change missed the new maximum or read it %d times", maxReads)
    end
end

-- A shield that no longer fits into the missing health lights the end of the bar. With current and maximum health as
-- text the health element hands its reading on, so the prediction bars do not ask the client for the maximum.
if not protected then
    local frame, UF = w.single, w.UF
    local target = UF.Config.GetDB().target
    target.hpPowerTextOverride, target.textRight = true, "CURMAX"
    UF.Config.Refresh()
    UF.ApplySpec(frame, UF.Config.GetSpec("target"), "MSUF_APPLY", true)
    for _, case in ipairs({ { 10000, 1000, false }, { 4000, 3000, true }, { 10000, 3000, false } }) do
        local maximum, shield, overflows = unpack(case)
        Send(frame, "target", 0)
        unit.health, unit.maximum = maximum / 2, maximum
        w:Fire(frame, nil, "PLAYER_TARGET_CHANGED")
        unit.shield = shield
        w:Fire(frame, "target", "UNIT_ABSORB_AMOUNT_CHANGED")
        Check(frame.overAbsorbGlowBar:IsShown() == overflows, "a shield of %d on a new target with %d of %d health %s", shield,
            unit.health, maximum, overflows and "does not light the end of the bar" or "lights the end of the bar")
    end
end

-- A flat shield and its text use the same direct API. A nested shield
-- event during the bar write supersedes the outer sample.
do
    local frame, UF = w.single, w.UF
    local db = UF.Config.GetDB()
    local general, target = db.general, db.target
    general.enableAbsorbBar, general.overAbsorbOverlay, general.fullHealthAbsorbStripe = true, false, false
    general.absorbAnchorMode = UF.Shared.ABSORB_ANCHOR.RIGHT
    target.textLeft, target.textCenter = "NONE", "NONE"
    local function Shield(value)
        unit.shield = value
        w:Fire(frame, "target", "UNIT_ABSORB_AMOUNT_CHANGED")
    end
    for _, mode in ipairs({ "ABSORB", "CURRENTABSORB" }) do
        target.textRight = mode
        UF.Config.Refresh()
        UF.ApplySpec(frame, UF.Config.GetSpec("target"), "MSUF_APPLY", true)
        Check(frame._msufPredictionSimpleAbsorb and frame._msufTextRuntime.healthUsesAbsorb,
            "%s did not bind the flat shield and its text", mode)
        local label, formatted = frame.hpTextRight, frame.hpTextRight.SetFormattedText
        local printed, set = nil, label.SetText
        label.SetText = function(self,value)
            printed = value
            return set(self,value)
        end
        label.SetFormattedText = function(self, fmt, current, amount, ...)
            printed = amount
            return formatted(self, fmt, current, amount, ...)
        end
        local elements = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/"
        local stop = w.Secrets.Watch({ elements .. "MSUF_UF_Elements_Prediction.lua",
            elements .. "MSUF_UF_Text_Runtime.lua" }, { strict = true })
        for _, amount in ipairs({ 770, 770, 0, 990 }) do
            shieldReads = 0
            Shield(amount)
            Check(shieldReads == 1, "%s reads a flat shield %d times", mode, shieldReads)
            local shield = frame.absorbBar
            if amount > 0 then
                Check((payload[shield.value] or shield.value) == amount and shield:IsShown(), "%s lost its shield", mode)
            end
        end
        local bar, original = frame.absorbBar, frame.absorbBar.SetValue
        bar.SetValue = function(self, ...)
            bar.SetValue = original
            original(self, ...)
            Shield(910)
        end
        Shield(850)
        Check((payload[bar.value] or bar.value) == 910, "%s missed the nested shield", mode)
        if mode == "CURRENTABSORB" then
            local sample = frame._msufTextRuntime.healthAbsorb
            Check((payload[sample] or sample) == 910, "outer text reused an obsolete shield")
        end
        Shield(850)
        Check((payload[bar.value] or bar.value) == 850, "%s reused the outer write after a nested shield", mode)
        if protected then
            Check(w.Secrets.IsSecret(printed) and payload[printed] == 850, "%s lost its protected shield text", mode)
        elseif mode == "ABSORB" then
            Check(label.text == "850", "shield text did not follow the bar back to 850")
        else
            Check(printed == " + 850", "combined text did not follow the bar back to 850")
        end
        if protected then
            -- Restrictions can lift while the opaque SetValue is still on the stack.
            bar.SetValue = function(self, ...)
                bar.SetValue = original
                original(self, ...)
                protected = false
                Shield(0)
            end
            Shield(870)
            protected = true
            Check(not bar:IsShown() and bar.value == 0, "%s showed a shield cleared inside a protected write", mode)
            Shield(870)
            Check(bar:IsShown() and payload[bar.value] == 870, "%s missed the next protected shield", mode)
        end
        local violations = stop()
        Check(#violations == 0, "%s", table.concat(violations, "\n"))
        if not protected then
            -- Clearing the bar can receive a new shield inside SetValue(0).
            bar.SetValue = function(self, ...)
                bar.SetValue = original
                original(self, ...)
                Shield(925)
            end
            Shield(0)
            Check(bar:IsShown() and bar.value == 925, "%s hid a newer shield during clear", mode)
            bar.SetValue = function() error("interrupted shield write") end
            local ok, err = pcall(Shield, 880)
            bar.SetValue = original
            Check(not ok and tostring(err):find("interrupted shield write", 1, true), "missing interrupted writer")
            Shield(880)
            Check(bar.value == 880, "%s cached an interrupted shield write", mode)
        end
        label.SetFormattedText, label.SetText = formatted, set
    end
end

-- A group percent bar does not know the absolute maximum. Its immediate
-- CURMAX text can consume the range prediction just applied.
do
    local GF = w.GF
    local conf = GF.GetConf("raid")
    conf.showHPText = true
    conf.overAbsorbOverlay, conf.fullHealthAbsorbStripe = false, false
    conf.absorbAnchorMode = w.UF.Shared.ABSORB_ANCHOR.RIGHT
    for _, mode in ipairs({ "ABSORB", "CURRENTABSORB", "CURMAX" }) do
        conf.textLeft, conf.textCenter, conf.textRight = "NONE", mode, "NONE"
        GF.InvalidateCompiledSpecs("raid")
        GF.RefreshHeaderLayout()
        w.h:Event("GROUP_ROSTER_UPDATE")
        w.h:RunTimers()
        local frame = assert(GF.FrameForUnit("raid1"))
        local function CheckRebind(event, method, bar)
            local text = frame.hpTextCenter
            bar = bar or frame.absorbBar
            local write, label, formatted = bar[method], text.SetText, text.SetFormattedText
            local rebound, stale = false, false
            bar[method] = function(self, ...)
                write(self, ...)
                frame.MSUFUnitKey, rebound = "raid2", true
            end
            text.SetText = function() stale = true end
            text.SetFormattedText = text.SetText
            unit.shield, unit.maximum = unit.shield + 100, unit.maximum + 1000
            w:Fire(frame, "raid1", event)
            frame.MSUFUnitKey, bar[method] = "raid1", write
            text.SetText, text.SetFormattedText = label, formatted
            Check(rebound and not stale, "%s repainted raid1 text after rebinding to raid2", mode)
        end
        if mode == "CURMAX" then
            local printed
            local original = frame.hpTextCenter.SetFormattedText
            frame.hpTextCenter.SetFormattedText = function(self, fmt, current, maximum)
                printed = maximum
                return original(self, fmt, current, maximum)
            end
            unit.maximum, maxReads = 17000, 0
            local stop = w.Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_Health.lua",
                { strict = true })
            w:Fire(frame, "raid1", "UNIT_MAXHEALTH")
            local violations = stop()
            Check(#violations == 0, "%s", table.concat(violations, "\n"))
            frame.hpTextCenter.SetFormattedText = original
            Check(maxReads == 1, "raid CURMAX reads the maximum %d times", maxReads)
            local _, range = frame.absorbBar:GetMinMaxValues()
            Check(rawequal(frame._msufTextHealthMax, range) and (payload[range] or range) == unit.maximum,
                "raid CURMAX retained a stale maximum")
            Check(protected and w.Secrets.IsSecret(printed) or not protected and printed == tostring(unit.maximum),
                "raid CURMAX did not refresh its visible maximum")
            CheckRebind("UNIT_MAXHEALTH", "SetMinMaxValues")
            w.S.pct = .31
            CheckRebind("UNIT_MAXHEALTH", "SetValue", frame.hpBar)
        else
            Check(frame._msufPredictionSimpleAbsorb and frame._msufTextRuntime.healthUsesAbsorb,
                "raid %s did not bind the flat shield and its text", mode)
            unit.shield, shieldReads = unit.shield + 100, 0
            w:Fire(frame, "raid1", "UNIT_ABSORB_AMOUNT_CHANGED")
            Check(shieldReads == 1, "raid %s reads a flat shield %d times", mode, shieldReads)
            CheckRebind("UNIT_ABSORB_AMOUNT_CHANGED", "SetValue")
        end
    end
end

print("uf_prediction_unit_maximum_smoke: ok (" .. flavor .. ")")
