-- The Colors page's dispel type colours reach the debuffs of the live Classic frames: border and symbol, switched on and off.
--   lua5.1 tools/tests/classic_dispel_type_colors_smoke.lua <repoRoot> <Vanilla|TBC|Mists>
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Vanilla"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local auras, hasTarget = {}, false
for i, name in ipairs({ "Magic", "Curse" }) do
    auras[i] = { auraInstanceID = i, spellId = 900000 + i, name = name, icon = 134400, applications = 0, duration = 0,
        expirationTime = 0, isHarmful = true, isHelpful = false, dispelName = name, isFromPlayerOrPlayerPet = true,
        sourceUnit = "player" }
end
local h = Harness.New(root, flavor, { beforeBoot = function(H)
    MenuWorld.ApplyCoreTocMetadata(H.world)
    MenuWorld.InstallNativeUnitInputs(H.world)
    local env, fire = H.env, H.Event
    env.MAX_BOSS_FRAMES = 5
    env.DebuffTypeColor = { Magic = { r = .2, g = .6, b = 1 }, Curse = { r = .6, g = 0, b = 1 }, none = { r = .8, g = 0, b = 0 } }
    local known = env.UnitExists
    env.UnitExists = function(unit) if unit == "target" then return hasTarget end return known(unit) end
    env.C_UnitAuras = {
        GetAuraSlots = function(unit, filter)
            if unit == "target" and filter:find("HARMFUL", 1, true) then return nil, 1, 2 end
        end,
        GetAuraDataBySlot = function(_, slot) return auras[slot] end,
        GetAuraDataByAuraInstanceID = function(_, id) return auras[id] end,
        GetAuraDataByIndex = function(unit, i, filter)
            if unit == "target" and filter:find("HARMFUL", 1, true) then return auras[i] end
        end,
        IsAuraFilteredOutByInstanceID = function(_, _, filter) return not filter:find("HARMFUL", 1, true) end,
    }
    H.Event = function(self, event, ...)
        if event == "PLAYER_LOGIN" then self.core.Require("MSUF_EnsureDB", "classic_dispel_type_colors_smoke")(true) end
        return fire(self, event, ...)
    end
end })
h:RunTimers()
h:RunDeferred()
local core, env = h.core, h.env
local UF = core.UF
if not UF.GetFrame("target") then assert(UF.Factory.SpawnAll()) h:RunDeferred() end
local mw = MenuWorld.Open(root, flavor, { world = h.world, keepFlush = true, clientScriptBindings = true })
local M = mw.M
-- The live target polls its range, so its timers never run dry: one turn each.
local function Settle() mw:RunTimers() M.ApplyService.Flush() mw:RunTimers() end
local frame = assert(UF.GetFrame("target"))
hasTarget = true
core.MSUF_Auras3.MenuModel.WriteDebuffTypeBorderMode("target", "SYMBOL")
M.ApplyService.RequestAuras("target", "test")
Settle()
h:Event("PLAYER_TARGET_CHANGED")
Settle()
local function Button(name)
    local lane = assert(frame._msufA3State and frame._msufA3State.lanes.debuff, "the target has no debuff lane")
    for i = 1, #lane do
        if lane[i].auraInstanceID == (name == "Magic" and 1 or 2) then return lane[i] end
    end
    error(name .. " is not shown")
end
local function Check(name, r, g, b, tinted, what)
    local button = Button(name)
    local border, symbol = button._msufA3DispelOverlay, button._msufA3DispelTypeSymbol
    assert(border and border:IsShown() and symbol and symbol:IsShown(), what .. ": " .. name .. " has no border or symbol")
    assert(border._msufA3R == r and border._msufA3G == g and border._msufA3B == b,
        ("%s: %s border is %s,%s,%s"):format(what, name, tostring(border._msufA3R), tostring(border._msufA3G), tostring(border._msufA3B)))
    -- The stub keeps the last atlas and the last file side by side, so only the drawn kind is compared.
    assert((symbol._msufA3Tinted == true) == tinted, what .. ": " .. name .. " symbol is tinted wrongly")
    assert(not tinted or tostring(symbol.texture):find("Tintable", 1, true), what .. ": " .. name .. " symbol has no tintable art")
end
Check("Magic", .2, .6, 1, false, "default")
Check("Curse", .6, 0, 1, false, "default")
local magic
for _, row in ipairs(M.AdvancedColorsParts.DISPEL_ROWS) do if row.switch.label == "Magic custom" then magic = row end end
magic.switch.set(true)
magic.color.set(1, 0, 1)
Settle()
Check("Magic", 1, 0, 1, true, "own colour")
Check("Curse", .6, 0, 1, false, "own colour for another type")
magic.color.set(0, 1, 0)
Settle()
Check("Magic", 0, 1, 0, true, "second own colour")
magic.switch.set(false)
Settle()
Check("Magic", .2, .6, 1, false, "switched off")
-- Damaged values fall back to the client's colour instead of erroring.
env.MSUF_DB.general.dispelTypeColorOverrides = { Magic = { "x" }, Curse = false }
M.ApplyService.RequestAuraFonts("shared", "test")
Settle()
Check("Magic", .2, .6, 1, false, "damaged value")
print("PASS " .. flavor .. ": dispel type colours on live debuffs")
