-- unit_tooltip_raiderio_smoke.lua <repoRoot> [flavor]
--
-- Raider.IO draws its profile from a Unit tooltip post-call that finds the
-- unit through the tooltip data's GUID and skips the tooltip when that GUID is
-- secret. MSUF builds its unit tooltips as addon code, so under restrictions
-- (a running keystone, combat) the GUID arrives secret and the score was
-- missing on MSUF frames while Blizzard's frames showed it.
-- Tooltips.ShowUnit (Runtime/MSUF_UnitTooltips.lua) therefore adds one post-call
-- that hands Raider.IO the plain unit token MSUF hovered.
--
-- This smoke boots each client's real load graph and pins: a secret GUID draws
-- the profile once for the hovered unit; a readable GUID is left to Raider.IO
-- (never drawn twice); Raider.IO's unit-tooltip, modifier and combat settings
-- hold; non-players, a frame no longer hovered, a hidden tooltip and other
-- tooltips draw nothing; a refresh while hovered draws again; without
-- Raider.IO no post-call is added.
--
-- Plain Lua 5.1, repo root as arg 1; one flavor as arg 2, or Mainline, Forever
-- and Vanilla.

local root = assert(arg and arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", "")
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()

local function Check(condition, message)
    if not condition then error(message, 2) end
end

local SECRET = newproxy(false)
local UNIT_TYPE = 2

local function Boot(flavor, withRaiderIO, ptr)
    local world = World.New(root, flavor)
    local env = world.env
    -- MSUF_UnitTooltips captures issecretvalue while it loads.
    env.issecretvalue = function(value) return value == SECRET end
    if flavor == "Mainline" then
        env.GetBuildInfo = function()
            if ptr then return "12.2.0", "71269", "Dec 3 2026", 120200 end
            return "12.1.5", "70340", "Nov 25 2026", 120105
        end
    end
    local owned
    if ptr then
        local createFrame = env.CreateFrame
        env.CreateFrame = function(kind, name, parent, template, ...)
            local frame = createFrame(kind, name, parent, template, ...)
            if kind == "GameTooltip" and template == "GameTooltipTemplate" then
                Check(not owned and name and parent == env.UIParent, "native tooltip factory parameters")
                owned = frame
            end
            return frame
        end
        env.GameTooltip_OnUpdate = function() end
    end
    world:Boot()
    local failure = world:FirstFailure()
    Check(failure == nil, flavor .. ": load failed in " .. tostring(failure and failure.file) .. ": "
        .. tostring(failure and failure.message))
    local Tooltips = assert(world.core.Tooltips, flavor .. ": no MSUF.Tooltips")
    -- The one client flag every 12.2 branch reads: on only for Midnight 12.2 and later, never on Forever.
    Check(world.core.Client.TaggedSecrets == (ptr == true), flavor .. ": the 12.2 client flag is " .. tostring(world.core.Client.TaggedSecrets))

    local state = { postCalls = {}, drawn = {}, guid = SECRET, players = { party1 = true }, modifier = false }
    -- The world's Enum is a stub that drops writes; layer the tooltip type on it.
    env.Enum = setmetatable({ TooltipDataType = { Unit = UNIT_TYPE } }, { __index = env.Enum })
    env.TooltipDataProcessor = {
        AddTooltipPostCall = function(kind, callback)
            state.postCalls[#state.postCalls + 1] = { kind = kind, callback = callback }
        end,
    }
    env.UnitExists = function(unit) return unit == "party1" or unit == "target" end
    env.UnitIsPlayer = function(unit) return state.players[unit] == true end
    env.IsModifierKeyDown = function() return state.modifier end
    -- The world answers unknown globals with a stub table; false reads as absent.
    env.RaiderIO, env.RaiderIO_Config = false, false
    if withRaiderIO then
        env.RaiderIO_Config = {}
        env.RaiderIO = {
            ShowProfile = function(tooltip, unit)
                state.drawn[#state.drawn + 1] = { tooltip = tooltip, unit = unit }
                return true
            end,
        }
    end

    -- GameTooltip as the client owns it; SetUnit runs the Unit post-calls the
    -- way TooltipDataHandlerMixin:ProcessInfo does.
    local gt = ptr and assert(owned, "12.2 created no dedicated native unit tooltip") or env.GameTooltip
    if ptr then
        for _, name in ipairs({ "IsForbidden", "CanBeAccessedInContext", "SetOwner", "SetUnit", "Show", "Hide", "IsShown", "IsOwned" }) do
            env.GameTooltip[name] = function() error("shared protected tooltip accessed: " .. name) end
        end
    end
    gt.owner, gt.shown = nil, false
    function gt:SetOwner(owner) self.owner = owner end
    function gt:IsOwned(frame) return self.owner == frame end
    function gt:GetOwner() return self.owner end
    function gt:GetPrimaryTooltipData() return self.data end
    function gt:RunPostCalls()
        for _, entry in ipairs(state.postCalls) do
            if entry.kind == UNIT_TYPE then entry.callback(self, self.data) end
        end
    end
    function gt:SetUnit(unit)
        state.unitCalls = (state.unitCalls or 0) + 1
        if state.rejectUnit then return false end
        self.unit = unit
        self.data = { type = UNIT_TYPE, guid = state.guid }
        self:RunPostCalls()
        if ptr then self:Show(); return true end
    end
    function gt:IsShown() return self.shown end
    function gt:Show() self.shown = true end
    function gt:Hide()
        if not self.shown then return end
        self.shown = false
        local onHide = self.scripts and self.scripts.OnHide
        if onHide then onHide(self) end
    end
    function gt:IsForbidden() return false end
    function gt:ClearAllPoints() end
    function gt:SetPoint() end
    env.GameTooltip_SetDefaultAnchor = function(tooltip, parent) tooltip:SetOwner(parent, "ANCHOR_NONE") end

    -- 7.0 keeps namespace exports off the global table.
    local ensureDB = env.MSUF_EnsureDB or world.core.PublicGlobals.MSUF_EnsureDB
    ensureDB()
    local general = env.MSUF_DB.general
    general.unitTooltipProvider = "GAME"
    general.unitTooltipMode = "ALWAYS"
    general.unitTooltipAnchor = "EXTERNAL"
    if Tooltips.Refresh then Tooltips.Refresh() end

    local frame = env.CreateFrame("Button", nil, env.UIParent)
    frame.mouseOver = true
    return world, env, Tooltips, gt, frame, state
end

local function RunWithRaiderIO(flavor)
    local world, env, Tooltips, gt, frame, state = Boot(flavor, true)
    local function Hover(unit)
        gt:Hide()
        local before = #state.drawn
        Check(Tooltips.ShowUnit(frame, unit or "party1") == true, flavor .. ": the hover built no tooltip")
        return #state.drawn - before
    end

    Check(Hover() == 1, flavor .. ": a secret GUID must draw the Raider.IO profile once")
    Check(#state.postCalls == 1 and state.postCalls[1].kind == UNIT_TYPE,
        flavor .. ": exactly one Unit post-call must be added")
    local last = state.drawn[#state.drawn]
    Check(last.tooltip == gt and last.unit == "party1", flavor .. ": the profile went to the wrong tooltip or unit")
    Check(Hover() == 1 and #state.postCalls == 1, flavor .. ": a second hover added another post-call")

    -- A readable GUID is Raider.IO's own post-call; drawing it here doubles it.
    state.guid = "Player-1-0000001"
    Check(Hover() == 0, flavor .. ": a readable GUID was drawn a second time")
    state.guid = SECRET

    state.players.party1 = nil
    Check(Hover() == 0, flavor .. ": a non-player got a Raider.IO profile")
    state.players.party1 = true

    -- Raider.IO's own unit-tooltip settings.
    env.RaiderIO_Config.enableUnitTooltips = false
    Check(Hover() == 0, flavor .. ": disabled Raider.IO unit tooltips were drawn")
    env.RaiderIO_Config.enableUnitTooltips = nil
    env.RaiderIO_Config.showScoreModifier = true
    Check(Hover() == 0, flavor .. ": the modifier-only score was drawn without a modifier")
    state.modifier = true
    Check(Hover() == 1, flavor .. ": the modifier-only score was not drawn with a modifier")
    state.modifier = false
    env.RaiderIO_Config.showScoreModifier = nil
    env.RaiderIO_Config.showScoreInCombat = false
    world:EnterCombat()
    Check(Hover() == 0, flavor .. ": the out-of-combat-only score was drawn in combat")
    world:LeaveCombat()
    Check(Hover() == 1, flavor .. ": the out-of-combat-only score was not drawn out of combat")
    env.RaiderIO_Config.showScoreInCombat = nil

    -- A data refresh while hovered draws again; a frame no longer hovered (a
    -- marker another UI left behind) and a hidden tooltip draw nothing.
    Hover()
    local count = #state.drawn
    gt:RunPostCalls()
    Check(#state.drawn == count + 1, flavor .. ": a refresh while hovered lost the profile")
    frame.mouseOver = false
    gt:RunPostCalls()
    Check(#state.drawn == count + 1, flavor .. ": a frame no longer hovered drew a profile")
    frame.mouseOver = true
    gt:Hide()
    gt:RunPostCalls()
    Check(#state.drawn == count + 1, flavor .. ": a hidden tooltip drew a profile")

    local other = env.CreateFrame("GameTooltip", nil, env.UIParent)
    other._msufUnitTooltipOwner, other._msufUnitTooltipUnit = frame, "party1"
    other.data = { type = UNIT_TYPE, guid = SECRET }
    function other:GetPrimaryTooltipData() return self.data end
    state.postCalls[1].callback(other, other.data)
    Check(#state.drawn == count + 1, flavor .. ": another tooltip got a profile")
end

local function RunPTR()
    local world, env, tooltips, tip, owner, state = Boot("Mainline", true, true)
    Check(world.core.HostAPI.GetNativeUnitFrameTooltip() == tip, "the Core host API did not expose its native frame")
    world:EnterCombat()
    Check(tooltips.ShowUnit(owner, "party1") and tip:IsShown() and tip.unit == "party1", "PTR native unit tooltip did not show")
    Check(#state.drawn == 1, "PTR native Unit post-call did not retain the Raider.IO profile")
    Check(tooltips.ShowUnit(owner, "party1") and state.unitCalls == 1, "PTR repeated an identical native build")
    state.rejectUnit = true
    Check(not tooltips.ShowUnit(owner, "target") and not tip:IsShown(), "PTR showed stale contents after native denial")
    state.rejectUnit = false
    Check(tooltips.ShowUnit(owner, "target") and tip.unit == "target", "PTR native unit tooltip did not recover")
    -- A world cursor update may arrive without a unit-button OnLeave, or
    -- indicate leaving the world as the cursor enters the unit button.
    local worldFocus, focusForbidden, focusReads = false, false, 0
    env.Enum.ForbiddenAspect = { QueryFocus = 1 }
    env.WorldFrame.CanBeAccessedInContext = function() return true end
    env.WorldFrame.HasAnyForbiddenAspects = function(_, aspect)
        Check(aspect == env.Enum.ForbiddenAspect.QueryFocus, 'the world focus guard checked a different aspect')
        return focusForbidden
    end
    env.WorldFrame.IsMouseMotionFocus = function() focusReads = focusReads + 1; return worldFocus end
    world:FireEvent("WORLD_CURSOR_TOOLTIP_UPDATE", 1)
    Check(tip:IsShown(), "a world-leave update dismissed the unit-frame tooltip")
    worldFocus = SECRET
    world:FireEvent("WORLD_CURSOR_TOOLTIP_UPDATE", 1)
    Check(tip:IsShown(), "a secret focus result dismissed the unit-frame tooltip")
    focusForbidden = true
    worldFocus = true
    local before = focusReads
    world:FireEvent("WORLD_CURSOR_TOOLTIP_UPDATE", 1)
    Check(tip:IsShown() and focusReads == before, "the restricted world focus API was queried")
    focusForbidden = false
    worldFocus = true
    world:FireEvent("WORLD_CURSOR_TOOLTIP_UPDATE", 1)
    Check(not tip:IsShown() and tip._msufUnitTooltipOwner == nil, "the native world hover did not release a stale unit-frame tooltip")
    before = focusReads
    world:FireEvent("WORLD_CURSOR_TOOLTIP_UPDATE", 1)
    Check(focusReads == before, "the hidden unit-frame tooltip kept watching world cursor updates")
    worldFocus = false
    Check(tooltips.ShowUnit(owner, "target") and tip:IsShown(), "the next unit-frame hover did not reopen its tooltip")
    tooltips.HideUnit(owner)
    Check(not tip:IsShown(), "PTR tooltip survived OnLeave")
    env.MSUF_DB.general.unitTooltipMode = "OOC"
    tooltips.Refresh()
    Check(not tooltips.ShowUnit(owner, "target"), "PTR out-of-combat mode showed in combat")
    world:LeaveCombat()
    Check(tooltips.ShowUnit(owner, "target"), "PTR native unit tooltip did not resume outside combat")
end

local function RunWithoutRaiderIO(flavor)
    local world, _, Tooltips, _, frame, state = Boot(flavor, false)
    Check(Tooltips.ShowUnit(frame, "party1") == true, flavor .. ": the hover built no tooltip")
    Check(#state.postCalls == 0, flavor .. ": a post-call was added without Raider.IO")
    local api, styled = world.core.HostAPI, nil
    Check(api.GetNativeUnitFrameTooltip() == nil, "the old client offered the shared Blizzard tooltip as Core-owned")
    Check(api.SetUnitFrameTooltipPanelStyler(function(panel) styled = panel end), "panel styler registration failed")
    Check(api.SetUnitFrameTooltipSetting("unitTooltipProvider", "MSUF"), "could not choose the custom tooltip")
    Check(Tooltips.ShowUnit(frame, "party1") and styled and styled.name and styled.line2,
        "the custom panel did not offer its own title and body to Suite")
    Check(api.SetUnitFrameTooltipPanelStyler(nil), "panel styler could not unsubscribe")
    Check(api.SetUnitFrameTooltipSetting("unitTooltipMode", "NEVER") and Tooltips.hoverInert,
        "the moved options did not apply to unit hover behavior")
end

for _, flavor in ipairs(arg[2] and { arg[2] } or { "Mainline", "Forever", "Vanilla" }) do
    RunWithRaiderIO(flavor)
    RunWithoutRaiderIO(flavor)
    if flavor == "Mainline" then RunPTR() end
    print("unit_tooltip_raiderio_smoke: ok (" .. flavor .. ")")
end
