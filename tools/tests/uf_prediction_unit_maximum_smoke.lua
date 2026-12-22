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
local payload = {}
local function Answer(field)
    local number = unit[field]
    if not (w and protected) or number == nil then return number end
    local value = w.Secrets.New("number")
    payload[value] = number
    return value
end

w = dofile(root .. "/tools/tests/health_tick_world.lua").New(root, flavor, { beforeFile = function(_, env)
    env.Enum.PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 } -- a new target checks its range on Forever
    env.UnitCanAttack = function() return false end
    env.UnitHealth = function() return Answer("health") end
    env.UnitHealthMax = function() return Answer("maximum") end
    env.UnitGetIncomingHeals = function() return Answer("heal") end
    env.UnitGetTotalAbsorbs = function() return Answer("shield") end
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

print("uf_prediction_unit_maximum_smoke: ok (" .. flavor .. ")")
