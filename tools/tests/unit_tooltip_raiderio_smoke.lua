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
-- Raider.IO no post-call is added. It also pins, on MSUF's own unit frames, that
-- the open tooltip moves on to the next unit the hovered frame shows, and that each of the five "Show unit frame
-- tooltips" choices holds before, during and after a fight, with the key up and down.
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
    local state = {
        postCalls = {}, drawn = {}, guid = SECRET, players = { party1 = true }, modifier = false,
        names = { party1 = "Alice", target = "Hogger" },
    }
    -- One specialization per class on Forever, named like the class (ChrSpecialization 1.60.1).
    local spec = env.C_SpecializationInfo
    if flavor == "Mainline" or flavor == "Forever" then
        spec.GetSpecialization = function() return 1 end
        spec.GetSpecializationInfo = function() return 1, flavor == "Forever" and "Warrior" or "Protection" end
    end
    -- The unit frames capture UnitExists while they load.
    env.UnitExists = function(unit) return state.names[unit] ~= nil end
    env.UnitName = function(unit) return state.names[unit] end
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

    -- The world's Enum is a stub that drops writes; layer the tooltip type on it.
    env.Enum = setmetatable({ TooltipDataType = { Unit = UNIT_TYPE } }, { __index = env.Enum })
    env.TooltipDataProcessor = {
        AddTooltipPostCall = function(kind, callback)
            state.postCalls[#state.postCalls + 1] = { kind = kind, callback = callback }
        end,
    }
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
    function gt:IsShown() return state.secretShown and SECRET or self.shown end
    function gt:Show() self.shown = true end
    function gt:Hide()
        Check(not state.secretShown, "hid a tooltip whose visibility was secret")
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

local function RunSharedOwner(flavor, env, tooltips, tip, owner, state)
    for _, anchor in ipairs({ "CURSOR", "FIXED", "EXTERNAL" }) do
        env.MSUF_DB.general.unitTooltipAnchor = anchor
        Check(tooltips.ShowUnit(owner, "party1") and tip:IsOwned(owner), flavor .. ": wrong " .. anchor .. " owner")
        local calls = state.unitCalls
        Check(tooltips.ShowUnit(owner, "party1") and state.unitCalls == calls, "identical hover rebuilt the unit")
        tooltips.RefreshUnit(owner, "party1")
        Check(state.unitCalls == calls + 1 and tooltips.PanelOwner() == owner, "unit change lost the hovered frame")
        tip:Hide()
        Check(tip._msufUnitTooltipOwner == nil and tooltips.PanelOwner() == nil, "OnHide retained the unit frame")

        -- A different owner can take over before the first Show, without an OnHide.
        local count = #state.drawn
        local first = { kind = UNIT_TYPE, callback = function(t) t:SetOwner(env.UIParent, "ANCHOR_NONE") end }
        table.insert(state.postCalls, 1, first)
        Check(tooltips.ShowUnit(owner, "party1") and tip:IsOwned(env.UIParent), "missing foreign tooltip")
        table.remove(state.postCalls, 1)
        Check(#state.drawn == count and tooltips.PanelOwner() == nil, "the previous unit still owns the profile")
        calls = state.unitCalls
        tooltips.RefreshUnit(owner, "party1")
        tooltips.HideUnit(owner)
        Check(tip:IsShown() and tip:IsOwned(env.UIParent) and state.unitCalls == calls, "refresh or leave took another tooltip")
        Check(tooltips.ShowUnit(owner, "party1") and tip:IsOwned(owner), "a new hover did not reclaim the tooltip")
        tooltips.HideUnit(owner)
        Check(not tip:IsShown() and tooltips.PanelOwner() == nil, "leave kept the owned tooltip")
    end
end

local function RunExternalOwner(env, tooltips, tip, owner, state)
    local defaultAnchor = env.GameTooltip_SetDefaultAnchor
    env.GameTooltip_SetDefaultAnchor = function(t, frame)
        defaultAnchor(t, frame)
        t:SetOwner(env.UIParent, "ANCHOR_NONE")
    end
    env.MSUF_DB.general.unitTooltipAnchor = "EXTERNAL"
    local profiles = #state.drawn
    Check(tooltips.ShowUnit(owner, "party1") and tip:IsOwned(env.UIParent), "missing external anchor")
    Check(tooltips.PanelOwner() == owner and #state.drawn == profiles + 1, "external anchor lost the logical unit")
    local calls = state.unitCalls
    Check(tooltips.ShowUnit(owner, "party1") and state.unitCalls == calls, "external anchor rebuilt the same tooltip")
    tooltips.RefreshUnit(owner, "target")
    Check(tip.unit == "target" and tip:IsOwned(env.UIParent), "external anchor lost the next unit")
    tooltips.HideUnit(owner)
    Check(not tip:IsShown() and tooltips.PanelOwner() == nil, "external tooltip survived leave")

    -- A transfer back to the logical frame during SetUnit is still a different native owner.
    table.insert(state.postCalls, 1, { kind = UNIT_TYPE, callback = function(t) t:SetOwner(owner, "ANCHOR_NONE") end })
    Check(tooltips.ShowUnit(owner, "party1") and tip:IsOwned(owner), "missing transfer during external build")
    table.remove(state.postCalls, 1)
    Check(tooltips.PanelOwner() == nil and #state.drawn == profiles + 1, "external transfer inherited our profile")
    tooltips.HideUnit(owner)
    Check(tip:IsShown(), "external transfer lost its new tooltip")
    tip:Hide()
    env.GameTooltip_SetDefaultAnchor = defaultAnchor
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
    if flavor == "Mainline" or flavor == "Forever" then
        RunSharedOwner(flavor, env, Tooltips, gt, frame, state)
        RunExternalOwner(env, Tooltips, gt, frame, state)
    end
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
    state.names.player, state.players.player = "Aldor", true
    world.env.UnitClass = function() return "Warrior", "WARRIOR", 1 end
    Check(Tooltips.ShowUnit(frame, "player"), flavor .. ": no custom panel for the player")
    local class = styled.line3:GetText()
    Check(class == (flavor == "Mainline" and "Protection Warrior" or "Warrior"), flavor .. ": the player's panel reads " .. tostring(class))
    Check(api.SetUnitFrameTooltipPanelStyler(nil), "panel styler could not unsubscribe")
    Check(api.SetUnitFrameTooltipSetting("unitTooltipMode", "NEVER") and Tooltips.hoverInert,
        "the moved options did not apply to unit hover behavior")
end

-- The mouse rests on a unit frame while its unit changes: the player picks another target, the target turns to
-- someone else, the next boss engages. The open tooltip has to describe the unit the frame shows.
local UNIT_CHANGES = {
    { "target", "PLAYER_TARGET_CHANGED" }, { "targettarget", "UNIT_TARGET", "target" },
    { "pet", "UNIT_PET", "player" }, { "pettarget", "UNIT_TARGET", "pet" },
    { "focus", "PLAYER_FOCUS_CHANGED" }, { "focustarget", "UNIT_TARGET", "focus" },
    { "boss1", "INSTANCE_ENCOUNTER_ENGAGE_UNIT" }, { "arena1", "ARENA_OPPONENT_UPDATE", "arena1" },
}
local function RunUnitChanges(flavor, ptr)
    local world, env, Tooltips, gt, _, state = Boot(flavor, false, ptr)
    local UF, db, names = world.core.UF, env.MSUF_DB, state.names
    local client, panel, place, alt = ptr and "Mainline 12.2" or flavor, nil, nil, false
    env.IsAltKeyDown = function() return alt end
    Tooltips.SetPanelStyler(function(frame) panel = frame end)
    local setUnit = gt.SetUnit
    function gt:SetUnit(unit)
        self.described = names[unit]
        return setUnit(self, unit)
    end
    local function Reads(expected, when)
        local text
        if gt:IsShown() then text = gt.described elseif panel and panel:IsShown() then text = panel.name:GetText() end
        Check(text == expected, ("%s, %s: the tooltip names %s instead of %s %s"):format(client, place, text or "nobody",
            expected or "nobody", when))
    end
    local function Becomes(change, name)
        names[change[1]] = name
        world:FireEvent(change[2], change[3])
        -- Targets of units, bosses and arena opponents refresh on the next frame.
        local driver = world.core.Scheduler.frame
        local update = driver and driver:GetScript("OnUpdate")
        if update then update(driver, 0.02) end
    end
    local function Mouse(region, over)
        region.mouseOver = over
        region:GetScript(over and "OnEnter" or "OnLeave")(region)
    end
    local function Hover(change, region, style, anchor, mode)
        place = ("%s %s, %s style, %s anchor, mode %s"):format(change[1], region == UF.frames[change[1]] and "frame" or "portrait",
            style, anchor, mode)
        local general = db.general
        general.unitTooltipProvider, general.unitTooltipAnchor, general.unitTooltipMode = style, anchor, mode
        Tooltips.Refresh()
        Becomes(change, "Hogger")
        Mouse(region, true)
        Reads("Hogger", "under the mouse")
    end
    local function Follows(change, region, style, anchor)
        Hover(change, region, style, anchor, "ALWAYS")
        Becomes(change, "Gamon")
        Reads("Gamon", "after the frame changed to Gamon")
        Mouse(region, false)
        Reads(nil, "after the mouse left")
        Becomes(change, "Hogger")
        Reads(nil, "without the mouse")
    end

    db.target.portraitMode, db.target.portraitClickable = "LEFT", true
    db.pettarget.enabled, db.focustarget.enabled = true, true
    for _, change in ipairs(UNIT_CHANGES) do
        local unit = change[1]
        if UF.IsManagedUnit(unit) then
            names[unit] = "Hogger"
            Check(UF.Apply(unit), flavor .. ": the " .. unit .. " frame did not apply")
            for _, anchor in ipairs({ "EXTERNAL", "FIXED", "CURSOR" }) do Follows(change, UF.frames[unit], "GAME", anchor) end
            Follows(change, UF.frames[unit], "MSUF", "FIXED")
        end
    end

    local change, frame = UNIT_CHANGES[1], UF.frames.target
    Follows(change, assert(frame.MSUFPortraitClickTarget, "the target frame has no clickable portrait"), "GAME", "FIXED")
    for _, style in ipairs({ "GAME", "MSUF" }) do
        -- Held open by its modifier key, it follows as well, and it still closes with the key.
        alt = true
        Hover(change, frame, style, "FIXED", "MODIFIER")
        Becomes(change, "Gamon")
        Reads("Gamon", "after the frame changed to Gamon")
        alt = false
        world:FireEvent("MODIFIER_STATE_CHANGED", "LALT", 0)
        Reads(nil, "after the key was released")
        Becomes(change, "Hogger")
        Reads(nil, "without the key")
        Mouse(frame, false)
        -- Closed by the fight, it stays closed.
        Hover(change, frame, style, "FIXED", "OOC")
        world:EnterCombat()
        Becomes(change, "Gamon")
        Reads(nil, "in combat")
        world:LeaveCombat()
        Mouse(frame, false)
        -- Closed by someone else while the mouse rests there, it stays closed, too.
        Hover(change, frame, style, "FIXED", "ALWAYS")
        local tooltip = style == "GAME" and gt or panel
        tooltip:Hide()
        Becomes(change, "Gamon")
        Reads(nil, "after it was closed")
        Mouse(frame, false)
    end

    -- The five choices. Each row: out of combat, combat starts with the mouse on the frame, the key goes down, the key
    -- goes up, combat ends, and the same for a first hover inside the fight (its third entry is the end of combat).
    local MODES = {
        { "ALWAYS", { true, true, true, true, true }, { true, true, true } },
        -- Closed by the fight, it opens again with the next hover.
        { "OOC", { true, false, false, false, false }, { false, false, false } },
        { "COMBAT_MODIFIER", { true, false, true, false, true }, { false, true, true } },
        { "MODIFIER", { false, false, true, false, false }, { false, true, false } },
        { "NEVER", { false, false, false, false, false }, { false, false, false } },
    }
    local watcher
    local function WatchesKey() return watcher ~= nil and watcher.events.MODIFIER_STATE_CHANGED == true end
    for _, candidate in ipairs(world.widgets.frames) do
        if candidate.events and candidate.events.PLAYER_REGEN_DISABLED and candidate.events.PLAYER_ENTERING_WORLD
            and candidate:GetScript("OnEvent") and not watcher then
            local before = candidate.events.MODIFIER_STATE_CHANGED
            Tooltips.TrackUnitHover(frame, "target")
            if not before and candidate.events.MODIFIER_STATE_CHANGED then watcher = candidate end
            Tooltips.HideUnit(frame)
        end
    end
    Check(watcher, flavor .. ": the tooltip event frame was not found")
    local function Key(down)
        alt = down
        world:FireEvent("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
    end
    local function Expect(shown, when) Reads(shown and "Hogger" or nil, when) end
    db.general.unitTooltipModifier = "ALT"
    for _, style in ipairs({ "GAME", "MSUF" }) do
        for _, row in ipairs(MODES) do
            local mode, open, first = row[1], row[2], row[3]
            db.general.unitTooltipProvider, db.general.unitTooltipAnchor, db.general.unitTooltipMode = style, "FIXED", mode
            Tooltips.Refresh()
            Check(db.general.unitTooltipMode == mode, flavor .. ": the choice " .. mode .. " was not kept")
            place = ("%s style, mode %s"):format(style, mode)
            names.target = "Hogger"
            Mouse(frame, true)
            Expect(open[1], "out of combat")
            Check(WatchesKey() == (mode == "MODIFIER"), place .. ": the key is watched out of combat")
            world:EnterCombat()
            Expect(open[2], "after combat started")
            Key(true)
            Expect(open[3], "with the key down in combat")
            Key(false)
            Expect(open[4], "with the key up in combat")
            world:LeaveCombat()
            Expect(open[5], "after combat ended")
            Check(WatchesKey() == (mode == "MODIFIER"), place .. ": the key is still watched after combat")
            Mouse(frame, false)
            Reads(nil, "after the mouse left")
            Check(not WatchesKey(), place .. ": the key is watched without a hover")
            world:EnterCombat()
            Check(not WatchesKey(), place .. ": a fight without a hover watches the key")
            Mouse(frame, true)
            Expect(first[1], "on the first hover in combat")
            Key(true)
            Expect(first[2], "on the first hover in combat with the key")
            Key(false)
            world:LeaveCombat()
            Expect(first[3], "on the first hover in combat after it ended")
            Mouse(frame, false)
            Reads(nil, "after the mouse left again")
        end
        -- The key held while combat starts keeps the tooltip; another unit under the mouse is the one the key shows; a
        -- mouse that left the frame during the fight brings nothing back.
        db.general.unitTooltipMode = "COMBAT_MODIFIER"
        Tooltips.Refresh()
        Mouse(frame, true)
        alt = true
        world:EnterCombat()
        Expect(true, "with the key held while combat started")
        Key(false)
        Expect(false, "after that key was released")
        Becomes(change, "Gamon")
        Reads(nil, "for a new target without the key")
        Key(true)
        Reads("Gamon", "for a new target with the key")
        Key(false)
        Mouse(frame, false)
        Key(true)
        Reads(nil, "with the key but without the mouse")
        Key(false)
        world:LeaveCombat()
        Reads(nil, "after a fight the mouse left in")
        Becomes(change, "Hogger")
    end
    if world.core.Client.IsRetail then
        local access = gt.CanBeAccessedInContext
        db.general.unitTooltipProvider, db.general.unitTooltipMode = "GAME", "COMBAT_MODIFIER"
        Tooltips.Refresh()
        for _, failure in ipairs({ "unavailable", "failed", "secretShown" }) do
            for _, held in ipairs({ true, false }) do
                place = failure .. (held and " on hover" or " on ALT")
                world:EnterCombat()
                alt = held
                gt.CanBeAccessedInContext = function() return failure ~= "unavailable" end
                state.rejectUnit = failure ~= "unavailable"
                state.secretShown = failure == "secretShown"
                local calls = state.unitCalls
                Mouse(frame, true)
                if not held then Key(true) end
                state.secretShown = false
                local attempted = calls + (state.rejectUnit and 1 or 0)
                Check(WatchesKey() and not gt:IsShown() and state.unitCalls == attempted, place .. ": missing denial")
                gt.CanBeAccessedInContext, state.rejectUnit = access, false
                world:FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
                Check(state.unitCalls == attempted, place .. ": SHIFT repeated a rejected build")
                world:LeaveCombat()
                Expect(true, "after combat ended")
                Check(not WatchesKey() and state.unitCalls == attempted + 1, place .. ": expected exactly one build at regen")
                Mouse(frame, false)
            end
        end
        local calls = state.unitCalls
        state.secretShown = true
        Check(Tooltips.ShowUnit(frame, "target") == false, "secret visibility escaped from ShowUnit")
        Check(Tooltips.ShowUnit(frame, "target") == false and state.unitCalls == calls + 1, "secret visibility caused a rebuild")
        state.secretShown = false
        Tooltips.HideUnit(frame)
        for _, leave in ipairs({ true, false }) do
            alt = true
            world:EnterCombat()
            state.rejectUnit = true
            Mouse(frame, true)
            state.rejectUnit = false
            if leave then
                Mouse(frame, false)
            else
                gt:SetOwner(env.UIParent, "ANCHOR_NONE")
                gt:SetUnit("party1")
                gt:Show()
            end
            local calls = state.unitCalls
            world:LeaveCombat()
            Check(not WatchesKey() and state.unitCalls == calls, "regen reclaimed a cancelled or occupied tooltip")
            if not leave then
                Check(gt:IsShown() and gt:IsOwned(env.UIParent), "regen closed the replacement tooltip")
                Mouse(frame, false)
                gt:Hide()
            end
        end
        alt = false
    end
    if not ptr and world.core.Client.IsRetail then
        for _, mode in ipairs({ "MODIFIER", "COMBAT_MODIFIER" }) do
            if mode == "COMBAT_MODIFIER" then world:EnterCombat() end
            alt = true
            Hover(change, frame, "GAME", "CURSOR", mode)
            gt:SetOwner(env.UIParent, "ANCHOR_NONE")
            gt:SetUnit("party1")
            local calls = state.unitCalls
            world:FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
            world:FireEvent("MODIFIER_STATE_CHANGED", "RALT", 1)
            world:FireEvent("MODIFIER_STATE_CHANGED", "LALT", 0)
            Check(gt:IsOwned(env.UIParent) and gt:IsShown() and state.unitCalls == calls, "held ALT reclaimed a foreign tooltip")
            alt = false
            world:FireEvent("MODIFIER_STATE_CHANGED", "RALT", 0)
            Check(gt:IsShown() and gt:IsOwned(env.UIParent), "releasing ALT hid a foreign tooltip")
            Key(true)
            Check(gt:IsOwned(frame) and state.unitCalls == calls + 1, "pressing ALT again lost the unit")
            gt:SetOwner(env.UIParent, "ANCHOR_NONE")
            gt:SetUnit("party1")
            if mode == "COMBAT_MODIFIER" then
                world:LeaveCombat()
                Check(gt:IsOwned(env.UIParent) and not WatchesKey(), "combat end reclaimed an already permitted tooltip")
            end
            Mouse(frame, false)
            Mouse(frame, true)
            Check(gt:IsOwned(frame), "a genuine hover could not reclaim the unit")
            Mouse(frame, false)
            alt = false
        end
    end
    -- The Suite's page asks which choices this Core knows before it offers them.
    local api = world.core.HostAPI
    for _, row in ipairs(MODES) do
        Check(api.AcceptsUnitFrameTooltipSetting("unitTooltipMode", row[1]) and api.SetUnitFrameTooltipSetting("unitTooltipMode", row[1])
            and api.GetUnitFrameTooltipSetting("unitTooltipMode") == row[1], flavor .. ": the host refuses " .. row[1])
    end
    Check(not api.AcceptsUnitFrameTooltipSetting("unitTooltipMode", "SOMETIMES") and not api.AcceptsUnitFrameTooltipSetting("mode", "ALWAYS")
        and not api.AcceptsUnitFrameTooltipSetting("unitTooltipMode", SECRET), flavor .. ": the host accepts an unknown choice")
end

for _, flavor in ipairs(arg[2] and { arg[2] } or { "Mainline", "Forever", "Vanilla" }) do
    RunWithRaiderIO(flavor)
    RunWithoutRaiderIO(flavor)
    RunUnitChanges(flavor)
    if flavor == "Mainline" then
        RunPTR()
        RunUnitChanges(flavor, true)
    end
    print("unit_tooltip_raiderio_smoke: ok (" .. flavor .. ")")
end
