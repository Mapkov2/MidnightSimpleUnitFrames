-- classpower_controller_state_smoke.lua <root>
-- What the ClassPower controller and its Balance runtime keep, drop and repaint when one setting changes, on the real
-- Mainline stack (classpower_world.lua). Each section boots its own character.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local World = dofile(root .. "/tools/tests/classpower_world.lua")

local function Near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-6 end
local function Start(class, spec, primary, bars, hooks)
    hooks = hooks or {}
    local before = hooks.beforeLoad
    hooks.beforeLoad = function(...)
        Enum = Enum or {}
        Enum.PowerType = Enum.PowerType or { Mana = 0, LunarPower = 8 }
        MSUF_RefreshPlayerPowerBar = function() end
        -- The unit frame engine is not loaded here and the extra health bar stays off.
        MSUF_NS.UFBarTextCommon = setmetatable({ UF = MSUF_NS.UF }, { __index = function() return function() error("unexpected health paint") end end })
        MSUF_NS.Lifecycle = { OwnSystemFrame = function(_, frame) return frame end, SystemOff = function() return false end }
        MSUF_NS.Client.SupportsUnit = function() return true end
        MSUF_NS.Client.SupportsClassResource = function() return true end
        if before then before(...) end
    end
    return World.Start(root, "Mainline", class, spec, primary, bars, hooks)
end

-- Balance Druid: the Eclipse color and the Astral Power prediction belong to a bar that shows Astral Power.
do
    local SOLAR, WRATH = 1233346, 190984
    local ASTRAL, MANA = { 0.3, 0.52, 0.9 }, { 0, 0, 1 }
    local bar
    local t = Start("DRUID", 1, 8, nil, { beforeLoad = function()
        UnitHasPowerType = function() return true end
        C_UnitAuras.GetPlayerAuraBySpellID = function(id)
            if id == SOLAR then return { spellId = id, auraInstanceID = 77, expirationTime = GetTime() + 15 } end
        end
        -- What the Power element does on an ownership change: its own color and stamp for the displayed resource.
        MSUF_RefreshPlayerPowerBar = function()
            local color = MSUF_NS.ClassPowerOwnership.displayMana and MANA or ASTRAL
            bar._msufR, bar._msufG, bar._msufB, bar._msufA = color[1], color[2], color[3], 1
            bar:SetStatusBarColor(color[1], color[2], color[3], 1)
        end
    end })
    local player = t.ns.UF.GetFrame("player")
    bar = CreateFrame("StatusBar", nil, player)
    bar:SetStatusBarTexture("x")
    bar:SetSize(200, 10)
    player.targetPowerBar = bar
    MSUF_RefreshPlayerPowerBar()
    local overlay
    local create = bar.CreateTexture
    function bar:CreateTexture(...) overlay = create(self, ...) return overlay end
    local balance
    for _, frame in ipairs(t.env.frames) do
        if frame ~= t.eventFrame and frame.events and frame.events.UNIT_AURA and frame.events.UPDATE_SHAPESHIFT_FORM then balance = frame end
    end
    assert(balance, "the Balance runtime did not bind its events")
    local function Cast() balance.scripts.OnEvent(balance, "UNIT_SPELLCAST_START", "player", "Cast-A", WRATH) end
    local function Painted(color) return Near(bar.color[1], color[1]) and Near(bar.color[3], color[3]) end
    local function Select(source)
        MSUF_DB.player = { playerPowerSource = source }
        MSUF_ClassPower_Apply({ full = true, cdm = true })
    end
    local solar = { 0.82, 0, 0.25 }
    Select("AUTO")
    Cast()
    assert(Painted(solar) and overlay and overlay:IsShown(), "Solar Eclipse or the Wrath prediction is missing on Astral Power")
    Select("MANA")
    assert(t.ns.ClassPowerOwnership.displayMana == true, "the fixture did not select Mana")
    assert(Painted(MANA), "the Eclipse color covers the selected Mana")
    assert(not overlay:IsShown(), "the Astral Power prediction stayed on the Mana bar")
    assert(not balance.events.UNIT_SPELLCAST_START and not balance.events.UNIT_AURA, "a Mana bar still listens for Astral Power")
    Select("AUTO")
    Cast()
    assert(Painted(solar) and overlay:IsShown(), "Automatic did not bring the Eclipse color and the prediction back")
    local length = overlay:GetWidth()
    for dir, edge in pairs({ lr = "LEFT/RIGHT", rl = "RIGHT/LEFT", bt = "BOTTOM/TOP", tb = "TOP/BOTTOM" }) do
        local power = {}
        t.ns.UF.Shared.ResolvePowerFill(power, dir, false, false)
        bar._msufReverseFill = power.reverse
        bar._msufPowerOrientation = power.vertical and "VERTICAL" or "HORIZONTAL"
        bar:SetSize(power.vertical and 4 or 200, power.vertical and 200 or 4)
        Cast()
        local a, relative, b = overlay:GetPoint()
        assert(overlay:IsShown() and relative == bar:GetStatusBarTexture() and a .. "/" .. b == edge, dir .. " prediction edge")
        assert(Near(overlay:GetWidth(), power.vertical and 4 or length) and Near(overlay:GetHeight(), power.vertical and length or 4),
            dir .. " prediction size")
    end
end
print("classpower_controller_state_smoke: Balance on selected Mana PASS")
