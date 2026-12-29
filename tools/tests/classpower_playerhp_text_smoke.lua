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
local function InstallClient(h)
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
    env.C_StringUtil = {
        TruncateWhenZero = function(value)
            local whole = math.floor(Shown(value))
            return Secret("string", whole == 0 and "" or tostring(whole))
        end,
        WrapString = function(infix, prefix, suffix)
            local body = Shown(infix)
            return Secret("string", body == "" and "" or (Shown(prefix) or "") .. body .. (Shown(suffix) or ""))
        end,
    }
    env.issecretvalue, env.type, env.tonumber = Secrets.IsSecret, type, tonumber
    env.UnitHealth = function() return secretHealth and Secret("number", health) or health end
    env.UnitHealthMax = function() return secretMaximum and Secret("number", MAXIMUM) or MAXIMUM end
    env.UnitHealthMissing = function() return secretHealth and Secret("number", MAXIMUM - health) or (MAXIMUM - health) end
    env.UnitHealthPercent = function() return secretHealth and Secret("number", health / MAXIMUM * 100) or (health / MAXIMUM * 100) end
    env.UnitGetTotalAbsorbs = function() return absorb end
end
local h = Harness.New(root, flavor, { beforeBoot = InstallClient })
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

-- A link shows only its body.
local function Text(fontString) return (tostring(Shown(fontString:GetText() or "")):gsub("|H.-|h(.-)|h", "%1")) end
local function Fire(event) h.world:FireEvent(event, "player") end
local function Drain()
    for _, widgets in ipairs({ h.widgets, h.world.widgets ~= h.widgets and h.world.widgets or nil }) do
        for _, ticker in ipairs(widgets.tickers or {}) do
            if not ticker.cancelled then (ticker.callback or ticker.fn or ticker[2])(ticker) end
        end
    end
end
local function Hide(frame) -- the stub runs no OnHide
    frame:Hide()
    local onHide = frame:GetScript("OnHide")
    if onHide then onHide(frame) end
end
local function Apply()
    ApplyClassPower({ playerHP = true })
    h:RunTimers()
    h:RunDeferred()
    Drain()
end
do
    local playerConfig = h.UF.Config.GetDB().player
    local oldMode, oldSeparator, oldEnabled = playerConfig.hpTextMode, playerConfig.hpTextSeparator, playerConfig.showHP
    player:Hide()
    playerConfig.hpTextMode, playerConfig.hpTextSeparator = "CURMAX", " / "
    h.UF.Config.Refresh()
    assert(h.UF.Apply("player"))
    h:RunTimers()
    h:RunDeferred()
    assert(Text(PHP.right):find(" / ", 1, true), "hidden Player text format change did not refresh the independent bar")
    playerConfig.showHP = false
    h.UF.Config.Refresh()
    assert(h.UF.Apply("player"))
    h:RunTimers()
    h:RunDeferred()
    assert(Text(PHP.right) == "", "turning off hidden Player health text left a stale independent bar label")
    playerConfig.hpTextMode, playerConfig.hpTextSeparator, playerConfig.showHP = oldMode, oldSeparator, oldEnabled
    h.UF.Config.Refresh()
    player:Show()
    assert(h.UF.Apply("player"))
    h:RunTimers()
    h:RunDeferred()
end
do
    local owner = h.env.CreateFrame("Frame", nil, h.env.UIParent)
    owner.hpBar = h.env.CreateFrame("StatusBar", nil, owner)
    owner.hpTextRight = owner:CreateFontString()
    owner.hpTextRight:SetText("720000 - 72.0%")
    owner.hpTextRight:SetTextColor(0.23, 0.41, 0.67, 1)
    local auxiliary = h.core.CPBuilders.NewAuxiliarySurface(owner)
    local sampleBars = {}
    for key, value in pairs(bars) do sampleBars[key] = value end
    sampleBars.playerHPBarEnabled, sampleBars.playerHPBarTextEnabled, sampleBars.playerHPBarUsePlayerText = true, true, true
    auxiliary:Configure(owner, {}, sampleBars, h.UF.Config.GetDB().player, "PRIEST", 1, 0, 1, 0, "MANA", true)
    auxiliary:PaintHP(.74)
    assert(auxiliary.PHP.right:GetText() == "720000 - 72.0%",
        "preview extra health text did not copy the Player health text format")
    local r, g, b = auxiliary.PHP.right:GetTextColor()
    assert(r == 0.23 and g == 0.41 and b == 0.67,
        "preview extra health text did not copy the Player health text color")
end
do
    local oldOutline, oldOffset = bars.playerHPBarOutline, bars.playerHPBarFrameLevelOffset
    bars.playerHPBarOutline, bars.playerHPBarFrameLevelOffset = 2, 7
    Apply()
    assert(PHP.borderHost and PHP.borderHost:GetFrameLevel() == PHP.frame:GetFrameLevel() + 2,
        "initial extra health outline level is incorrect")
    bars.playerHPBarFrameLevelOffset = 12
    Apply()
    assert(PHP.borderHost:GetFrameLevel() == PHP.frame:GetFrameLevel() + 2,
        "extra health outline did not follow its bar after a Layer change")
    bars.playerHPBarOutline, bars.playerHPBarFrameLevelOffset = oldOutline, oldOffset
    Apply()
end
local function Same(label, source, bar)
    source, bar = source or player.hpTextRight, bar or PHP.right
    local wanted, copy = Text(source), Text(bar)
    assert(copy == wanted, label .. ": the player frame says '" .. wanted .. "', the extra bar '" .. copy .. "'")
    local r, g, b = source:GetTextColor()
    local copyR, copyG, copyB = bar:GetTextColor()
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

-- The independent bar stays on the screen while the player frame is hidden: current health, still in the player text's look.
bars.playerHPBarIndependentVisibility = true
Apply()
local function Hidden(label, wanted)
    assert(PHP.frame:IsVisible() and not player:IsVisible(), label .. ": the bar has to be alone on the screen")
    local text = Text(PHP.right)
    assert(text:find(wanted, 1, true), label .. ": the extra bar says '" .. text .. "' instead of '" .. wanted .. "'")
    Same(label)
end
health = 90000
Fire("UNIT_HEALTH")
Hide(player)
Drain()
Hidden("player frame hidden right after a health event", "90000 - 90.0%")
for _, value in ipairs({ 30000, 60000 }) do
    health = value
    Fire("UNIT_HEALTH")
    Hidden("health " .. value .. " with a hidden player frame", ("%d - %.1f%%"):format(value, value / 1000))
end
h.core.Require("MSUF_UpdateAllFonts", "classpower_playerhp_text_smoke")()
h:RunDeferred()
Hidden("new font with a hidden player frame", "60000 - 60.0%")
db.player.textRight = "CURRENTABSORB"
h.UF.Config.Refresh()
assert(h.UF.Apply("player")) -- shows the frame
Hide(player)
health, absorb = 70000, 5000
Fire("UNIT_HEALTH")
Hidden("shield with a hidden player frame", "5000")
db.player.textRight, absorb = "CURPERCENT", 0
h.UF.Config.Refresh()
assert(h.UF.Apply("player"))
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

do
    local mouse, previous = player.IsMouseOver, db.player.hpTextMouseover
    bars.playerHPBarUsePlayerText = false
    Apply()
    db.player.hpTextMouseover = true
    player.IsMouseOver = function() return false end
    h.UF.Config.Refresh()
    assert(h.UF.Apply("player"))
    Drain()
    health = 53000
    Fire("UNIT_HEALTH")
    Drain()
    assert(player._msufHoverHealth and player._msufHoverHealth._msufHoverPending, "no pending hidden HP")
    bars.playerHPBarUsePlayerText = true
    Apply()
    assert(Same("new mirror while hidden"):find("53000", 1, true))
    health = 54000
    Fire("UNIT_HEALTH")
    Drain()
    assert(Same("hidden source with active mirror"):find("54000", 1, true))
    db.player.hpTextMouseover = previous
    h.UF.Config.Refresh()
    assert(h.UF.Apply("player"))
    player.IsMouseOver = mouse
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

-- The thin independent bar needs no numeric paint for an all-label layout.
do
    bars.playerHPBarTextEnabled, bars.playerHPBarUsePlayerText = true, false
    bars.playerHPBarTextLeft, bars.playerHPBarTextCenter, bars.playerHPBarTextRight = "HEALTHLABEL", "NONE", "CUSTOMTEXT"
    bars.playerHPBarTextRightCustom, bars.playerHPBarTextReverse = "Armor", false
    local h0, size0 = bars.playerHPBarHeight, bars.playerHPBarTextSize
    bars.playerHPBarHeight, bars.playerHPBarTextSize = 6, 15
    Apply()
    assert(Text(PHP.left) == "HP" and Text(PHP.right) == "Armor", "independent labels missing")
    assert(PHP.left:GetHeight() >= 15, "font exceeds the thin HP bar text region")
    local g, color, x = db.general, bars.playerHPBarColorMode, bars.playerHPBarTextOffsetX
    local oldR, oldG, oldB = g.darkBarR, g.darkBarG, g.darkBarB
    bars.playerHPBarColorMode, bars.playerHPBarTextOffsetX = "DARK", -31
    g.darkBarR, g.darkBarG, g.darkBarB = 0.07, 0.07, 0.07
    h.UF.Config.RefreshSettingsCache()
    Apply()
    assert(PHP.left:GetTextColor() == 1, "caption disappeared into a dark fill")
    g.darkBarR, g.darkBarG, g.darkBarB = 0.4, 0.95, 0.5
    h.UF.Config.RefreshSettingsCache()
    Apply()
    local red, green = PHP.left:GetTextColor()
    assert(red == 0.4 and green == 0.95, "bright accent was lost")
    bars.playerHPBarColorMode, bars.playerHPBarTextOffsetX = color, x
    g.darkBarR, g.darkBarG, g.darkBarB = oldR, oldG, oldB
    h.UF.Config.RefreshSettingsCache()
    bars.playerHPBarTextSize = 22
    Apply()
    assert(PHP.left:GetHeight() >= 22, "text region stale after font size change")
    bars.playerHPBarHeight, bars.playerHPBarTextSize = h0, size0
    Apply()
    local writes, original = 0, PHP.left.SetText
    PHP.left.SetText = function(...) writes = writes + 1 return original(...) end
    for i = 1, 25 do health = 50000 + i Fire("UNIT_HEALTH") end
    Drain()
    assert(writes == 0, "fixed label repainted on health tick")
    PHP.left.SetText = nil
    bars.playerHPBarTextReverse, bars.playerHPBarTextRight = true, "CURRENT"
    Apply()
    assert(Text(PHP.right) == "HP" and Text(PHP.left):find("50025"), "mixed reverse slots")
    bars.playerHPBarUsePlayerText, bars.playerHPBarTextReverse = true, false
    Apply()
end
-- Switching from independent captions to a numeric-free mirror must not drop its source.
do
    local conf = db.player
    local left, mid, right, custom = conf.textLeft, conf.textCenter, conf.textRight, conf.textLeftCustom
    local show, wasSecret = conf.showHP, secretHealth
    local function Refresh()
        h.UF.Config.Refresh()
        assert(h.UF.Apply("player"))
        Apply()
    end
    conf.showHP, conf.textLeft, conf.textCenter, conf.textRight = true, "HEALTHLABEL", "NONE", "NONE"
    for _, protected in ipairs({ false, NATIVE_SECRETS }) do
        secretHealth = protected
        conf.textLeft = "HEALTHLABEL"
        Refresh()
        assert(Same("only HP", player.hpTextLeft, PHP.left) == "HP")
        conf.textLeft, conf.textLeftCustom = "CUSTOMTEXT", "Life"
        Refresh()
        assert(Same("only custom", player.hpTextLeft, PHP.left) == "Life")
        conf.showHP = false
        Refresh()
        assert(not PHP.left:IsShown() or Text(PHP.left) == "", "hidden player caption leaked")
        conf.showHP = true
    end
    local mode, before, previousMax = db.general.colorHealthTextByHealth, health, secretMaximum
    db.general.colorHealthTextByHealth, secretHealth, secretMaximum = "HEALTH", false, false
    conf.textLeft = "HEALTHLABEL"
    Refresh()
    health = 22000
    Fire("UNIT_HEALTH")
    Drain()
    assert(Same("queued mirror color", player.hpTextLeft, PHP.left) == "HP")
    assert(player._msufTextRuntime._textGradientPct == 22, "mirror missed the 22% health tick")
    db.general.colorHealthTextByHealth, health, secretMaximum = mode, before, previousMax
    conf.textLeft, conf.textCenter, conf.textRight, conf.textLeftCustom = left, mid, right, custom
    conf.showHP, secretHealth = show, wasSecret
    Refresh()
end
-- A login while the player frame's load condition hides it.
local function LoginWithHiddenPlayer()
    health, absorb, secretMaximum, secretHealth = 60000, 0, false, NATIVE_SECRETS
    local login = Harness.New(root, flavor, { beforeBoot = function(world)
        InstallClient(world)
        -- The client resolves a state driver at registration; out of combat this condition's own rule comes first.
        world.env.RegisterStateDriver = function(frame, state, rules)
            if state == "visibility" and rules:find("^%[nocombat%] hide") then Hide(frame) end
        end
    end })
    local saved = login.UF.Config.GetDB()
    saved.bars.playerHPBarEnabled, saved.bars.playerHPBarIndependentVisibility = true, true
    saved.general.colorHealthTextByHealth, saved.player.healthTextDecimals = "CLASS", true
    saved.player.loadCondHideOutOfCombat = true
    login.UF.Config.Refresh()
    assert(login.core.UF.Factory.SpawnAll())
    login:Event("PLAYER_ENTERING_WORLD")
    login:RunDeferred()
    local bar, frame = login.core.UF.PlayerHP.State, login.UF.frames.player
    bar.frame:GetScript("OnShow")(bar.frame)
    local label = "login with a hidden player frame"
    assert(bar.frame:IsVisible() and not frame:IsVisible(), label .. ": the bar has to be alone on the screen")
    assert(Same(label, frame.hpTextRight, bar.right) == "60000 - 60.0%", label .. ": the player text itself is wrong")
    assert(#login.eventErrors == 0, login.eventErrors[1])
end

-- Neither the bar's own text nor a hidden bar takes the player text.
local function Finish()
    bars.playerHPBarUsePlayerText, bars.playerHPBarTextRight = false, "NONE"
    Apply()
    health = 50000
    Fire("UNIT_HEALTH")
    Drain()
    assert(Text(PHP.right) == "", "the player text replaced the bar's own text")
    local r, g, b = PHP.right:GetTextColor()
    assert(r == 1 and g == 1 and b == 1, "the bar's own text kept the player text's colour")
    bars.playerHPBarUsePlayerText = true
    Apply()
    Same("copy switched on again")
    bars.playerHPBarEnabled = false
    Apply()
    assert(player._msufHealthTextMirror == nil, "a hidden bar still copies")
    assert(#h.eventErrors == 0, h.eventErrors[1])
    LoginWithHiddenPlayer()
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
    bars.playerHPBarTextRight, health = "DEFICIT", MAXIMUM
    Apply()
    assert(Text(PHP.right) == "", "own text DEFICIT (secretMax=" .. tostring(isSecret) .. "): full health shows " .. Text(PHP.right))
    health = 70000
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
