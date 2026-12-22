-- The extra player health bar's text while health is secret: the copy of the player frame's text.
-- <repoRoot> <client>. Real addon, real event routes and the real 0.25 s text drain. Only the unit values, the
-- number formatters and the text sink are simulated: Shown() is what the client would print for a secret.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local printed = setmetatable({}, { __mode = "k" })
local function Secret(kind, value)
    local secret = Secrets.New(kind)
    printed[secret] = value
    return secret
end
local function Shown(value)
    if Secrets.IsSecret(value) then return printed[value] end
    return value
end
local MAXIMUM, health, absorb, secretMaximum = 100000, 60000, 0, false
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    MenuWorld.InstallNativeUnitInputs(h.world)
    local env = h.env
    env.MAX_BOSS_FRAMES = 5
    h.world.widgets.Methods.SetFormattedText = function(self, pattern, ...)
        local values = { ... }
        for i = 1, select("#", ...) do values[i] = Shown(values[i]) end
        self:SetText(Secret("string", pattern:format(unpack(values))))
    end
    local function Abbreviate(value)
        if Secrets.IsSecret(value) then return Secret("string", tostring(printed[value])) end
        return tostring(value)
    end
    env.AbbreviateNumbers, env.AbbreviateLargeNumbers, env.BreakUpLargeNumbers = Abbreviate, Abbreviate, Abbreviate
    env.issecretvalue, env.type, env.tonumber = Secrets.IsSecret, type, tonumber
    env.UnitHealth = function() return Secret("number", health) end
    env.UnitHealthMax = function() return secretMaximum and Secret("number", MAXIMUM) or MAXIMUM end
    env.UnitHealthMissing = function() return Secret("number", MAXIMUM - health) end
    env.UnitHealthPercent = function() return Secret("number", health / MAXIMUM * 100) end
    env.UnitGetTotalAbsorbs = function() return absorb end
end })
local db = h.UF.Config.GetDB()
local bars = db.bars
bars.playerHPBarEnabled = true
assert(h.core.UF.Factory.SpawnAll())
h:Event("PLAYER_ENTERING_WORLD")
h:RunDeferred()
local PHP, player = h.core.UF.PlayerHP.State, h.UF.frames.player
PHP.frame:GetScript("OnShow")(PHP.frame)
assert(PHP.visible and bars.playerHPBarUsePlayerText == true, "the bar does not start as a copy of the player text")
local ApplyClassPower = h.core.Require("MSUF_ClassPower_Apply", "classpower_playerhp_text_smoke")

local function Text(fontString) return tostring(Shown(fontString:GetText() or "")) end
local function Fire(event) h.world:FireEvent(event, "player") end
local function Drain()
    for _, widgets in ipairs({ h.widgets, h.world.widgets ~= h.widgets and h.world.widgets or nil }) do
        for _, ticker in ipairs(widgets.tickers or {}) do
            if not ticker.cancelled then (ticker.callback or ticker.fn or ticker[2])(ticker) end
        end
    end
end
local function Apply()
    ApplyClassPower({ playerHP = true })
    h:RunTimers()
    h:RunDeferred()
    Drain()
end
local function Same(label)
    local wanted, copy = Text(player.hpTextRight), Text(PHP.right)
    assert(copy == wanted, label .. ": the player frame says '" .. wanted .. "', the extra bar '" .. copy .. "'")
    return wanted
end

for _, isSecret in ipairs({ false, true }) do
    secretMaximum = isSecret
    Apply()
    for _, value in ipairs({ 60000, 80000, 100000 }) do
        health = value
        Fire("UNIT_HEALTH")
        Drain()
    end
    -- No health event follows a heal to full.
    assert(Same("healed to full"):find("100%", 1, true), "the player text itself did not reach 100%")
end

local writes, native = 0, PHP.right.SetText
PHP.right.SetText = function(...) writes = writes + 1 return native(...) end
for value = 90000, 90004 do
    health = value
    Fire("UNIT_HEALTH")
end
assert(writes == 0, "a health event copied text the player frame had not written yet")
Drain()
assert(writes == 1 and Same("burst"):find("90004", 1, true), "a burst was not copied once, at the drain")
PHP.right.SetText = nil

-- A full refresh writes the player text at once and must not take the queued copy away.
health = 40000
Fire("UNIT_HEALTH")
h.UF.elements.HealthText.Update(player, "MSUF_FORCE_UPDATE", "player")
Drain()
assert(Same("refresh before the drain"):find("40000", 1, true))

local mode = db.player.textRight
db.player.textRight = "CURRENTABSORB"
h.UF.Config.Refresh()
assert(h.UF.Apply("player"))
Drain()
absorb = 5000
Fire("UNIT_ABSORB_AMOUNT_CHANGED")
assert(Same("new shield"):find("5000", 1, true), "the player text itself does not show the shield")
db.player.textRight, absorb = mode, 0
h.UF.Config.Refresh()
assert(h.UF.Apply("player"))
Drain()

-- Neither the bar's own text nor a hidden bar takes the player text.
bars.playerHPBarUsePlayerText, bars.playerHPBarTextRight = false, "NONE"
Apply()
health = 50000
Fire("UNIT_HEALTH")
Drain()
assert(Text(PHP.right) == "", "the player text replaced the bar's own text")
bars.playerHPBarUsePlayerText = true
Apply()
bars.playerHPBarEnabled = false
Apply()
assert(player._msufHealthTextMirror == nil, "a hidden bar still copies")
assert(#h.eventErrors == 0, h.eventErrors[1])
print("PASS classpower_playerhp_text_smoke " .. flavor)
