-- castbar_anchor_toggle_clamp_smoke.lua <root> <flavor>
-- Detaching a castbar from its unit frame and attaching it again keeps the bar where it is on screen. The switch
-- re-anchors with the old offsets first and measures the move; that in-between place can lie off screen, where the
-- screen clamp would shift the measured rect and leave the saved offsets wrong by the clamp distance on every switch.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, flavor)
world.env.MAX_BOSS_FRAMES = 5
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and (failure.file .. ": " .. failure.message))
local env, MSUF = world.env, world.core
local UIParent = env.UIParent
local W, H = UIParent:GetWidth(), UIParent:GetHeight()

-- The fixture has no layout engine. The castbar resolves its first point against the unit frame or UIParent and
-- honours the screen clamp the way the client does; the unit frame keeps a fixed screen rect.
local POINT_X = { LEFT = -1, TOPLEFT = -1, BOTTOMLEFT = -1, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local POINT_Y = { TOP = 1, TOPLEFT = 1, TOPRIGHT = 1, BOTTOM = -1, BOTTOMLEFT = -1, BOTTOMRIGHT = -1 }
local function Box(frame)
    if frame == UIParent then return 0, 0, W, H end
    local p = frame.points[1]
    if not p then return frame.left, frame.bottom, frame.width, frame.height end
    local rl, rb, rw, rh = Box(p.relativeTo)
    local ax = rl + rw * (1 + (POINT_X[p.relativePoint] or 0)) / 2 + p.x
    local ay = rb + rh * (1 + (POINT_Y[p.relativePoint] or 0)) / 2 + p.y
    local w, h = frame.width, frame.height
    local left = ax - w * (1 + (POINT_X[p.point] or 0)) / 2
    local bottom = ay - h * (1 + (POINT_Y[p.point] or 0)) / 2
    if frame.clampedToScreen then
        left = math.min(math.max(left, 0), W - w)
        bottom = math.min(math.max(bottom, 0), H - h)
    end
    return left, bottom, w, h
end

-- A player frame near the left edge: the detached offsets read against it put the bar off screen. Both anchors are
-- centre-based and the frame width is even, so every centre is whole and the offsets must come back exactly.
local owner = env.CreateFrame("Button", "MSUF_player", UIParent)
owner:SetSize(276, 40)
owner.MSUFUnitKey, owner.unit = "player", "player"
owner.left, owner.bottom = 20, 300
owner:Show()
MSUF.UF.frames.player = owner

local bar = env.CreateFrame("StatusBar", nil, UIParent)
bar:SetSize(271, 18)
bar:SetClampedToScreen(true)
bar:Show()
function bar:IsClampedToScreen() return self.clampedToScreen == true end
function bar:GetLeft() return (Box(self)) end
function bar:GetBottom() return select(2, Box(self)) end
function bar:GetRight() local l, _, w = Box(self) return l + w end
function bar:GetTop() local _, b, _, h = Box(self) return b + h end
MSUF.Castbars.Frames.Register("player", nil, bar)

local g = env.MSUF_DB.general
MSUF.Castbars.Backend.Set("player", "MSUF", g)
g.castbarPlayerDetached, g.castbarPlayerAnchorToUtility = nil, nil
g.castbarPlayerOffsetX, g.castbarPlayerOffsetY = -2, 4
MSUF.Require("MSUF_ApplyCastbarUnitAndSync", "castbar_anchor_toggle_clamp_smoke")("player")
assert(MSUF.Castbars.Frames.Get("player") == bar, "the fixture castbar was replaced")

local Toggle = MSUF.Require("MSUF_EM_SetCastbarAnchoredToUnit", "castbar_anchor_toggle_clamp_smoke")
local function Center()
    local l, b, w, h = Box(bar)
    return l + w / 2, b + h / 2
end
local startX, startY = Center()
local p = bar.points[1]
assert(p and p.relativeTo == owner and p.x == -2 and p.y == 4,
    ("the bar did not start on the player frame: %s %s,%s"):format(tostring(p and p.relativeTo), tostring(p and p.x), tostring(p and p.y)))

-- The last cycle runs with the bar hidden, as it is while nothing is cast: the menu's switch works outside Edit Mode.
local detachedX, detachedY
for cycle = 1, 3 do
    for _, anchored in ipairs({ false, true }) do
        bar:SetShown(cycle < 3)
        Toggle("player", anchored)
        local x, y = Center()
        local step = ("cycle %d %s%s"):format(cycle, anchored and "attach" or "detach", cycle < 3 and "" or " of the hidden bar")
        assert((g.castbarPlayerDetached == true) == not anchored, step .. ": wrong anchor flag")
        assert(math.abs(x - startX) <= 1 and math.abs(y - startY) <= 1,
            ("%s moved the bar from %.1f,%.1f to %.1f,%.1f (offsets %s,%s)"):format(step, startX, startY, x, y,
                tostring(g.castbarPlayerOffsetX), tostring(g.castbarPlayerOffsetY)))
        assert(bar.clampedToScreen == true, step .. ": the screen clamp was not restored")
        if anchored then
            assert(g.castbarPlayerOffsetX == -2 and g.castbarPlayerOffsetY == 4,
                ("%s: attached offsets drifted to %s,%s"):format(step, tostring(g.castbarPlayerOffsetX), tostring(g.castbarPlayerOffsetY)))
        else
            detachedX = detachedX or g.castbarPlayerOffsetX
            detachedY = detachedY or g.castbarPlayerOffsetY
            assert(g.castbarPlayerOffsetX == detachedX and g.castbarPlayerOffsetY == detachedY,
                ("%s: detached offsets drifted to %s,%s"):format(step, tostring(g.castbarPlayerOffsetX), tostring(g.castbarPlayerOffsetY)))
        end
    end
end

-- Boss castbars changed their anchor once: a defaults pass converts the old offset of an attached bar a single time.
-- A bar detached during that change has no old offset, so attaching it again must not be converted by a later import.
local MARK = "_msufBossCastbarPhysicalEdgeAnchor_v1"
local EnsureDB = MSUF.Require("MSUF_EnsureDB", "castbar_anchor_toggle_clamp_smoke")
local function Boss(detached, offsetY)
    local general = env.MSUF_DB.general
    general[MARK], general.bossCastbarDetached, general.bossCastbarOffsetY = nil, detached, offsetY
end
local function CheckBoss(label, offsetY)
    EnsureDB(true)
    local general = env.MSUF_DB.general
    assert(general.bossCastbarOffsetY == offsetY, ("%s: boss offset %s became %s"):format(label, offsetY, tostring(general.bossCastbarOffsetY)))
    assert(general[MARK] == true, label .. ": the anchor change stays open for the next import")
end
env.MSUF_DB.boss.height, g.bossCastbarHeight = 30, 12
Boss(nil, -46)
CheckBoss("old attached offset", 0)
CheckBoss("converted offset", 0)
Boss(true, 120)
CheckBoss("detached bar", 120)

local bossBar = env.CreateFrame("StatusBar", nil, UIParent)
bossBar:SetSize(176, 12)
-- The Edit Mode preview stays visible across the switch.
function bossBar:IsShown() return true end
function bossBar:IsVisible() return true end
local function BossY()
    local general = env.MSUF_DB.general
    return (general.bossCastbarDetached and 300 or 430) + general.bossCastbarOffsetY
end
function bossBar:GetLeft() return 400 end
function bossBar:GetRight() return 576 end
function bossBar:GetTop() return BossY() + 6 end
function bossBar:GetBottom() return BossY() - 6 end
MSUF.Castbars.Frames.Register("bossPreview", nil, bossBar)
Boss(true, 120)
Toggle("boss", true)
assert(env.MSUF_DB.general.bossCastbarOffsetY == -10 and BossY() == 420, "attaching the boss castbar moved it")
CheckBoss("bar attached again", -10)

-- An attached castbar also stands on a Target or Focus frame that is off at login. The castbar login pass runs before
-- the unit frames exist and an off frame runs no element, so the frame spawn has to place the bar.
do
    local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
    local menu = MenuWorld.Open(root, flavor, { clientScriptBindings = true, tocMetadata = true, keepFlush = true,
        beforeCore = MenuWorld.InstallNativeUnitInputs,
        beforeOptions = function(login)
            login:LoadSavedVariables("MidnightSimpleUnitFrames", { MSUF_GlobalDB = {
                profiles = { Off = { _msufProfileSchema = login.core.ProfilePolicy.CurrentSchema, general = {},
                    target = { enabled = false }, focus = { enabled = false } } },
                char = { ["Tester-Realm"] = { activeProfile = "Off" } },
            } })
            login:FireEvent("PLAYER_LOGIN")
            login:FireEvent("PLAYER_ENTERING_WORLD", true, false)
        end })
    local core = menu.core
    menu:RunTimers()
    local scheduler = core.Scheduler.frame
    local flush = scheduler:GetScript("OnUpdate")
    if flush then flush(scheduler, 0.02) end
    menu:RunTimers()
    for _, unit in ipairs(flavor == "Vanilla" and { "target" } or { "target", "focus" }) do
        local frame, castbar = core.UF.frames[unit], core.Castbars.Frames.Get(unit)
        assert(menu.env.MSUF_DB[unit].enabled == false and frame and not frame:IsShown(), unit .. ": the frame is not off")
        local point = assert(castbar, unit .. ": no castbar at login").points[1]
        assert(point and point.relativeTo == frame, unit .. ": the castbar of the off frame has no place after login")
    end

    -- The popup's anchor button with the Utility switch of a Retail profile saved: on Mainline the bar hangs there and one
    -- click attaches it to its frame. Elsewhere nothing reads the switch, so the button toggles and the switch stays saved.
    local g, mainline, popup = menu.env.MSUF_DB.general, core.Client.Family == "Mainline", nil
    g.castbarPlayerAnchorToUtility, g.castbarPlayerDetached = true, nil
    core.PublicGlobals.MSUF_EM2.CastPopup.Open("player", menu.env.UIParent)
    menu:RunTimers()
    for _, frame in ipairs(menu.world.widgets.frames) do
        if rawget(frame, "detachBtn") and rawget(frame, "unitCastbarBtn") then popup = frame end
    end
    assert(popup, "the castbar popup did not open")
    for click, detached in ipairs(mainline and { false, true } or { true, false }) do
        MenuWorld.FireScript(popup.detachBtn, "OnClick", "LeftButton")
        menu:RunTimers()
        assert((g.castbarPlayerDetached == true) == detached, ("click %d on the anchor button: detached is %s"):format(
            click, tostring(g.castbarPlayerDetached)))
        assert(g.castbarPlayerAnchorToUtility == (not mainline or nil), "the Utility switch is " .. tostring(g.castbarPlayerAnchorToUtility))
    end
end
print("castbar_anchor_toggle_clamp_smoke: " .. flavor .. " ok")
