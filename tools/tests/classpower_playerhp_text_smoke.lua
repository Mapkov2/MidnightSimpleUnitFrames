-- The extra player health bar's text: the copy of the player frame's text, with secret health on Mainline and Forever
-- and plain health on the Classic clients.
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
local NATIVE_SECRETS = flavor == "Mainline" or flavor == "Forever"
local MAXIMUM, health, absorb, secretMaximum, secretHealth = 100000, 60000, 0, false, NATIVE_SECRETS
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    MenuWorld.InstallNativeUnitInputs(h.world)
    local env = h.env
    env.MAX_BOSS_FRAMES = 5
    h.world.widgets.Methods.SetFormattedText = function(self, pattern, ...)
        local values = { ... }
        for i = 1, select("#", ...) do values[i] = Shown(values[i]) end
        local text = pattern:format(unpack(values))
        self:SetText(NATIVE_SECRETS and Secret("string", text) or text)
    end
    local function Abbreviate(value)
        if Secrets.IsSecret(value) then return Secret("string", tostring(printed[value])) end
        return tostring(value)
    end
    env.AbbreviateNumbers, env.AbbreviateLargeNumbers, env.BreakUpLargeNumbers = Abbreviate, Abbreviate, Abbreviate
    env.AbbreviateShortNumber = false -- no client has it
    env.issecretvalue, env.type, env.tonumber = Secrets.IsSecret, type, tonumber
    env.UnitHealth = function() return secretHealth and Secret("number", health) or health end
    env.UnitHealthMax = function() return secretMaximum and Secret("number", MAXIMUM) or MAXIMUM end
    env.UnitHealthMissing = function() return secretHealth and Secret("number", MAXIMUM - health) or (MAXIMUM - health) end
    env.UnitHealthPercent = function() return secretHealth and Secret("number", health / MAXIMUM * 100) or (health / MAXIMUM * 100) end
    env.UnitGetTotalAbsorbs = function() return absorb end
end })
local db = h.UF.Config.GetDB()
local bars = db.bars
bars.playerHPBarEnabled = true
db.general.colorHealthTextByHealth, db.player.healthTextDecimals = "CLASS", true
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
    local r, g, b = player.hpTextRight:GetTextColor()
    local copyR, copyG, copyB = PHP.right:GetTextColor()
    assert(copyR == r and copyG == g and copyB == b, ("%s: the player text is %.2f/%.2f/%.2f, the extra bar's %.2f/%.2f/%.2f")
        :format(label, r, g, b, copyR, copyG, copyB))
    return wanted
end

-- Login, a loading screen, a changed setting and a new font bring no health event: the bar takes the player text at once.
assert(Same("login"):find("60.0%", 1, true), "the player text itself shows no decimals")
h:Event("PLAYER_ENTERING_WORLD", false, false)
h:RunDeferred()
Same("loading screen")
bars.playerHPBarHeight = 14
Apply()
Same("changed bar height")
h.core.Require("MSUF_UpdateAllFonts", "classpower_playerhp_text_smoke")()
h:RunDeferred()
Same("new font")

-- A hidden player frame writes no text: the independent bar shows the current health itself until the frame is back.
bars.playerHPBarIndependentVisibility = true
Apply()
player:Hide()
player:GetScript("OnHide")(player)
for _, value in ipairs({ 30000, 60000 }) do
    health = value
    Fire("UNIT_HEALTH")
    Drain()
    assert(PHP.frame:IsVisible() and Text(PHP.right):find(value, 1, true),
        "hidden player frame, health " .. value .. ": the extra bar says '" .. Text(PHP.right) .. "'")
end
player:Show()
player:GetScript("OnShow")(player)
Same("player frame shown again")
bars.playerHPBarIndependentVisibility = false

db.player.healthTextDecimals = false
h.UF.Config.Refresh()
assert(h.UF.Apply("player"))

for _, isSecret in ipairs(NATIVE_SECRETS and { false, true } or { false }) do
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
local function Finish()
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
end
if not NATIVE_SECRETS then return Finish() end

-- Own-text modes with secret health (and both plain/secret maximums), compact orb, reversal and plain/secret cache sync.
local phpPath = root .. "/MidnightSimpleUnitFrames/ClassPower/MSUF_CP_PlayerHP.lua"
local stopSecretWatch = Secrets.Watch(phpPath, { strict = true, secretCalls = { "UnitHealthMissingAPI" } })
bars.playerHPBarUsePlayerText = false
bars.playerHPBarTextLeft = "NONE"
bars.playerHPBarTextCenter = "NONE"
bars.playerHPBarTextSeparator = "/"
bars.playerHPBarTextReverse = false
bars.playerHPBarShape = "BAR"
health = 70000
for _, isSecret in ipairs({ false, true }) do
    secretMaximum = isSecret
    local expected = {
        CURRENT = "70000",
        MAX = "100000",
        DEFICIT = "-30000",
        CURMAX = "70000 / 100000",
        CURPERCENT = "70000 / 70%",
        CURMAXPERCENT = "70000 / 100000 / 70%",
        PERCENT = "70%",
    }
    for modeName, want in pairs(expected) do
        bars.playerHPBarTextRight = modeName
        Apply()
        local got = Text(PHP.right)
        assert(got == want, "own text " .. modeName .. " (secretMax=" .. tostring(isSecret) .. "): expected '" .. want .. "', got '" .. got .. "'")
    end
end
-- Reversed slots swap left/right and reverse paired modes; hide-symbol follows the slot.
bars.playerHPBarTextLeft = "CURRENT"
bars.playerHPBarTextRight = "CURPERCENT"
bars.playerHPBarTextRightHidePercentSymbol = true
bars.playerHPBarTextReverse = true
secretMaximum = true
Apply()
assert(Text(PHP.left) == "70 / 70000", "reversed left expected '70 / 70000', got '" .. Text(PHP.left) .. "'")
assert(Text(PHP.right) == "70000", "reversed right expected '70000', got '" .. Text(PHP.right) .. "'")
bars.playerHPBarTextReverse = false
bars.playerHPBarTextRightHidePercentSymbol = nil
-- Compact orb selects center/right/left and formats values natively.
bars.playerHPBarShape = "ORB"
bars.playerHPBarTextLeft = "NONE"
bars.playerHPBarTextCenter = "NONE"
bars.playerHPBarTextRight = "CURMAX"
Apply()
assert(Text(PHP.center) == "70000 / 100000", "orb compact CURMAX expected '70000 / 100000', got '" .. Text(PHP.center) .. "'")
bars.playerHPBarTextRight = "DEFICIT"
Apply()
assert(Text(PHP.center) == "-30000", "orb compact DEFICIT expected '-30000', got '" .. Text(PHP.center) .. "'")
-- Plain -> secret -> plain transition keeps both caches coherent.
bars.playerHPBarShape = "BAR"
bars.playerHPBarTextRight = "CURRENT"
secretHealth, secretMaximum = false, false
health = 70000
Apply()
local plain70 = Text(PHP.right)
assert(plain70 == "70K" or plain70 == "70000", "plain start expected formatted 70000, got '" .. plain70 .. "'")
secretHealth = true
health = 55000
Fire("UNIT_HEALTH")
assert(Text(PHP.right) == "55000", "secret middle expected '55000', got '" .. Text(PHP.right) .. "'")
secretHealth = false
health = 70000
Fire("UNIT_HEALTH")
assert(Text(PHP.right) == plain70, "plain return expected '" .. plain70 .. "', got '" .. Text(PHP.right) .. "'")
secretHealth = true
local secretViolations = stopSecretWatch()
assert(#secretViolations == 0, table.concat(secretViolations, "\n"))

Finish()
