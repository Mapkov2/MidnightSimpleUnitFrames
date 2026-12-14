--- WoW Forever ClassPower provider.
---
--- Forever reads the Mainline TOC and runs the Retail ClassPower controller,
--- but Blizzard loads none of the Retail class resource bars for its camelot
--- game type (Blizzard_UnitFrame.toc excludes the Paladin, Shard, Arcane
--- Charges, Rogue/Druid combo point, Rune, Essence, Insanity, Harmony and
--- Stagger bars). Its only class resource display is the target-owned
--- ComboFrame: GetComboPoints(unit, "target"), refreshed on
--- PLAYER_TARGET_CHANGED. Forever therefore routes like the Classic Era
--- provider - combo points for Rogues and Cat Form Druids, nothing for any
--- other class - and reads no Retail specialization index.
---
--- Blizzard's ComboFrame is not suppressed from here: on Forever it is a
--- UIParent child that Blizzard re-anchors to TargetFrame, so it follows the
--- Blizzard target frame in Kernel/MSUF_BlizzardFrames.lua, not the class
--- resource suppression the Classic compat layer drives.
---
--- Every other Mainline client returns at once, so Midnight keeps its routing,
--- its event bindings and MSUF.CPClient nil.
local _, MSUF = ...

local Client = MSUF.Client
if Client.IsForever ~= true then return end

local TargetCombo = assert(MSUF.CPTargetCombo, "shared target-combo module must load first")
local K = MSUF.Require("MSUF_CP_CONST", "Game/Forever/ClassPower.lua")
local CPK = K.CPK or {}
local MODE = CPK.MODE or {}
local PT = K.PT or {}
local NotSecret = MSUF.Secrets.NotSecret
local PLAYER_CLASS = select(2, UnitClass("player"))

local Provider = { Flavor = "Forever" }

Provider.UnitPower = TargetCombo.NewPowerReader()
Provider.AcceptPowerToken = TargetCombo.NewPowerTokenTest(PLAYER_CLASS)

--- The Mainline controller reads the target-change rule through a Client table,
--- where the Classic controller reads it from the provider itself.
Provider.Client = { NeedsTargetChanged = TargetCombo.NeedsTargetChanged }

--- Combo points can move to a new target without a target swap.
local supportsEvent = Client.SupportsEvent
Provider.comboTargetEvent = supportsEvent("COMBO_TARGET_CHANGED") == true

local function CreateClassPowerType(PLAYER_CLASS, UnitPowerType, GetShapeshiftFormID)
    return function()
        if PLAYER_CLASS == "ROGUE" then
            return PT.ComboPoints, MODE.SEGMENTED, false
        end
        if PLAYER_CLASS == "DRUID" then
            local primaryPower = UnitPowerType("player")
            if NotSecret(primaryPower) then
                if primaryPower == PT.Energy then return PT.ComboPoints, MODE.SEGMENTED, false end
            elseif GetShapeshiftFormID and GetShapeshiftFormID() == 1 then
                --- DRUID_CAT_FORM is 1 on Forever (Blizzard_FrameXMLBase Constants.lua).
                return PT.ComboPoints, MODE.SEGMENTED, false
            end
        end
        return nil, MODE.NONE, false
    end
end
Provider.GetClassPowerType = CreateClassPowerType(PLAYER_CLASS, UnitPowerType, GetShapeshiftFormID)
function Provider.CreateSampleResolver(sample)
    return CreateClassPowerType(sample.class, sample.PrimaryPower, sample.GetForm)
end

--- Opt-in Druid form arrangement (bars.druidFormResourceLayout). In Cat Form
--- the Player Power (Energy), Class Resource (combo points) and Alternative
--- Mana surfaces, in Bear Form Player Power (Rage) and Alternative Mana, are
--- each assigned to a slot or left out. No resource is drawn here: the owners
--- keep their bars, values, events and visibility rules. Assigned surfaces stack
--- in slot order at the detached Player Power bar's own placement; a surface
--- that is left out is hidden by its owner's alpha lane (Class Resource,
--- Player Power) or by hiding the Alternative Mana container. The two moved
--- containers are plain child frames, so the arrangement follows automatic form
--- changes in combat; leaving the form, Edit Mode, a vehicle or turning the
--- option off restores the owners' own anchors.
local FORM_KIND = { [1] = "cat", [5] = "bear", [8] = "bear" }
local FORM_LAYOUT = {
    slots = { cat = { "druidCatResourceOrder1", "druidCatResourceOrder2", "druidCatResourceOrder3" },
        bear = { "druidBearResourceOrder1", "druidBearResourceOrder2" } },
    defaults = { cat = { "power", "class", "mana" }, bear = { "power", "mana" } },
    allowed = { cat = { power = true, class = true, mana = true }, bear = { power = true, mana = true } },
}
Provider.DruidFormLayout = FORM_LAYOUT

local function Number(value)
    if NotSecret(value) and type(value) == "number" and value == value then return value end
end

--- A container promoted into a protected anchor family cannot move during
--- combat lockdown (Layout.Gate defers the same way). Its saved anchor is
--- kept and the arrangement runs again once combat ends; plain children
--- keep rearranging in combat.
local function Locked(frame)
    return InCombatLockdown and InCombatLockdown() and frame.IsProtected and frame:IsProtected() == true
end

local function FormKind(b, editMode, vehicle)
    if not (b and b.druidFormResourceLayout == true) or editMode or vehicle == true then return nil end
    if not GetShapeshiftFormID then return nil end
    local form = GetShapeshiftFormID()
    if not NotSecret(form) then return nil end
    -- A cancel-and-recast macro can leave the ID nil while Energy is back.
    if form == nil then
        local power = UnitPowerType("player")
        if NotSecret(power) and power == PT.Energy then return "cat" end
    end
    return FORM_KIND[form or 0]
end

function Provider.CreateDruidFormStack(env)
    if PLAYER_CLASS ~= "DRUID" then return nil end
    local CP, AM = env.CP, env.AM
    local saved, order, used = {}, {}, {}
    local Stack = {}
    local resume

    local function Defer()
        if not resume then
            if not CreateFrame then Stack.pending = true return end
            resume = CreateFrame("Frame")
            resume:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                Stack.pending = nil
                if env.Resume then env.Resume() else Stack.Apply() end
            end)
        end
        Stack.pending = true
        resume:RegisterEvent("PLAYER_REGEN_ENABLED")
    end

    --- Show/Hide follow the same rule: a promoted Mana container waits for the
    --- end of combat, where the rerun applies the then-current visibility.
    local function SetManaShown(shown)
        local container = AM.container
        if not container then return end
        if Locked(container) then return Defer() end
        if shown then container:Show() else container:Hide() end
    end

    local function Snapshot(frame)
        if saved[frame] then return end
        local snap = { count = frame:GetNumPoints(), width = Number(frame:GetWidth()) }
        for i = 1, snap.count do snap[i] = { frame:GetPoint(i) } end
        saved[frame] = snap
    end

    local function Restore(frame)
        local snap = frame and saved[frame]
        if not snap then return end
        if Locked(frame) then return Defer() end
        saved[frame] = nil
        frame:ClearAllPoints()
        for i = 1, snap.count do frame:SetPoint(unpack(snap[i])) end
        if snap.width and snap.width > 0 then frame:SetWidth(snap.width) end
    end

    local function Release()
        Restore(CP.container)
        Restore(AM.container)
        CP.formClassHidden = nil
        env.SetPowerHidden(false)
        if AM.visible then SetManaShown(true) end
        Stack.kind = nil
    end

    local function Surface(key)
        if key == "class" then return CP.visible and CP.container or nil end
        if key == "mana" then return AM.visible and AM.container or nil end
    end

    local function Height(frame) return Number(frame:GetHeight()) or 0 end

    --- relaid: "all" after a full refresh (both owners just placed their
    --- containers), "class" after a Class Resource-only relayout. Class
    --- Resource keeps its point during combat lockdown, so its saved anchor
    --- stays valid there.
    function Stack.Apply(relaid, editMode)
        local lockdown = InCombatLockdown and InCombatLockdown()
        if relaid and CP.container and not lockdown then saved[CP.container] = nil end
        if relaid == "all" and AM.container then saved[AM.container] = nil end
        if editMode == nil then editMode = MSUF_UnitEditModeActive == true end
        local db = MSUF_DB
        local b = db and db.bars
        local kind = FormKind(b, editMode, CP.isVehicle)
        if not kind then return Release() end
        Stack.kind = kind
        for i = #order, 1, -1 do order[i] = nil end
        for key in pairs(used) do used[key] = nil end
        local slots, defaults, allowed = FORM_LAYOUT.slots[kind], FORM_LAYOUT.defaults[kind], FORM_LAYOUT.allowed[kind]
        for i = 1, #slots do
            local value = b[slots[i]]
            if value == nil then value = defaults[i] end
            if allowed[value] and not used[value] then
                used[value] = true
                order[#order + 1] = value
            end
        end
        env.SetPowerHidden(not used.power)
        CP.formClassHidden = not used.class or nil
        if used.mana and AM.visible then SetManaShown(true) elseif not used.mana then SetManaShown(false) end

        --- The order needs the detached Player Power bar as the stack's place,
        --- anchored independently of the two moved containers.
        local frame = env.GetPlayerFrame()
        local bar = frame and frame.targetPowerBar
        local player = db.player
        local point, relative, relativePoint, x, y
        if bar and bar._msufDetached == true and bar:IsShown() and bar:GetNumPoints() == 1
            and not (player and player.detachedPowerBarAnchorToClassPower == true) then
            point, relative, relativePoint, x, y = bar:GetPoint(1)
        end
        x, y = Number(x), Number(y)
        if (point ~= "TOP" and point ~= "TOPLEFT") or not x or not y or not relative
            or relative == CP.container or relative == AM.container then
            Restore(CP.container)
            Restore(AM.container)
            return
        end
        local suffix = point == "TOPLEFT" and "LEFT" or ""
        local gap = Number(tonumber(b.druidFormResourceGap)) or 2
        if gap < 0 then gap = 0 elseif gap > 20 then gap = 20 end
        local function Place(surface, edge, offset)
            if Locked(surface) then return Defer() end
            Snapshot(surface)
            local width = Number(surface:GetWidth())
            surface:ClearAllPoints()
            surface:SetPoint(edge .. suffix, relative, relativePoint, x, offset)
            if width and width > 0 then surface:SetWidth(width) end
        end
        local pivot
        for i = 1, #order do if order[i] == "power" then pivot = i end end
        if pivot then
            local up = y + gap
            for i = pivot - 1, 1, -1 do
                local surface = Surface(order[i])
                if surface then
                    Place(surface, "BOTTOM", up)
                    up = up + Height(surface) + gap
                end
            end
        end
        local down = pivot and (y - Height(bar) - gap) or y
        for i = (pivot or 0) + 1, #order do
            local surface = Surface(order[i])
            if surface then
                Place(surface, "TOP", down)
                down = down - Height(surface) - gap
            end
        end
        if not used.class then Restore(CP.container) end
        if not used.mana then Restore(AM.container) end
    end

    return Stack
end

MSUF.CPClient = Provider
