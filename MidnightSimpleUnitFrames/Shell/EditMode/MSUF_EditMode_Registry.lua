--- EditMode/MSUF_EditMode_Registry.lua - Edit Mode element registration
--- Every moveable element (unit frame, castbar, aura group, class power)
--- registers here. Edit Mode iterates the registry, never hardcoded lists.
local _, MSUF = ...
local EM2 = MSUF.Require("MSUF_EM2", "Shell/EditMode/MSUF_EditMode_Registry.lua")

local Registry = {}
EM2.Registry = Registry

local elements = {}
local order    = {}
local dirty    = true
local registryListeners = {}

local function NotifyRegistryListeners(action, key, cfg)
    for _, listener in pairs(registryListeners) do
        if type(listener) == "function" then
            listener(action, key, cfg)
        end
    end
end

--- Register a moveable element.
--- cfg fields:
--- key (string) unique identifier ("player", "castbar_player", "aura_target", ...)
--- label (string) display name for mover overlay
--- order (number) sort priority (lower = earlier)
--- getFrame (function) -> frame returns the live frame reference
--- getConf (function) -> table returns the DB config table for this element
--- popupType (string) "unit" | "castbar" | "aura" | "classpower" | "custom" | nil
--- isEnabled (function) -> bool whether element exists and should show a mover
--- canResize (bool) whether mover allows resize handles
--- canNudge (bool) whether arrow keys can move this element (default true)
--- onEnter (function) optional callback when edit mode enters
--- onExit (function) optional callback when edit mode exits
function Registry.Register(cfg)
    if not cfg or not cfg.key then return end
    elements[cfg.key] = cfg
    dirty = true
    NotifyRegistryListeners("register", cfg.key, cfg)
end

function Registry.Unregister(key)
    if not key then return end
    local cfg = elements[key]
    elements[key] = nil
    dirty = true
    NotifyRegistryListeners("unregister", key, cfg)
end

--- Cold-path listener used by optional Edit Mode shells whose elements can
--- register after PLAYER_LOGIN (notably Group Frames). Runtime render paths do
--- not touch this list.
function Registry.RegisterChangeListener(owner, listener)
    if owner == nil or type(listener) ~= "function" then return false end
    registryListeners[owner] = listener
    return true
end

function Registry.UnregisterChangeListener(owner)
    if owner == nil then return end
    registryListeners[owner] = nil
end

function Registry.Get(key)
    return elements[key]
end

function Registry.All()
    return elements
end

--- Sorted key list. Rebuilt lazily when dirty.
function Registry.Order()
    if not dirty then return order end
    local n = 0
    for k in pairs(elements) do
        n = n + 1
        order[n] = k
    end
    for i = n + 1, #order do order[i] = nil end
    table.sort(order, function(a, b)
        local oa = elements[a].order or 1000
        local ob = elements[b].order or 1000
        if oa ~= ob then return oa < ob end
        return a < b
    end)
    dirty = false
    return order
end

function Registry.Count()
    local n = 0
    for _ in pairs(elements) do n = n + 1 end
    return n
end

--- Iterate in order: fn(key, cfg)
function Registry.ForEach(fn)
    local keys = Registry.Order()
    for i = 1, #keys do
        local k = keys[i]
        fn(k, elements[k])
    end
end

-- A mover is not necessarily a live anchor. Some getters create an edit
-- preview or return a Blizzard window. Only use explicit runtime providers.
local function AnchorReader(key)
    local element = elements[key]
    if not element then return end
    if element.popupType == "unit" and MSUF.Client.SupportsUnit(key) then return element.getFrame, element.isEnabled end
    if element.castbarUnit and not MSUF.Client.SupportsUnit(element.castbarUnit) then return end
    return element.getAnchorFrame
end

function Registry.IsAnchorTarget(key)
    return AnchorReader(key) ~= nil
end

local function ResolveTarget(host, key)
    local read, enabled = AnchorReader(key)
    if not read or (enabled and not enabled()) then return end
    local target = read()
    if issecretvalue(target) or type(target) ~= "table" or target == host then return end
    if enabled and (target._msufDisabledByConfig or target._msufVariantOff or MSUF.Lifecycle.SystemOff("unitframes")) then return end
    -- Include measured links as well as native SetPoint and parent edges.
    if MSUF.UF.Factory.AnchorDependsOn(target, host, { follow = true }) or not target.GetRect then return end
    return target
end

local function Number(value)
    return not issecretvalue(value) and type(value) == "number" and value > -math.huge and value < math.huge
end

local function Coordinates(target, point)
    if target.IsForbidden then
        local forbidden = target:IsForbidden()
        if issecretvalue(forbidden) or forbidden then return end
    end
    if not MSUF.UF.Factory.AnchorRegionReadable(target) then return end
    local left, bottom, width, height = target:GetRect()
    if not (Number(left) and Number(bottom) and Number(width) and Number(height)) then return end
    local scale, root = target:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not (Number(scale) and Number(root)) or scale <= 0 or root <= 0 then return end
    local ratio = scale / root
    if point:find("RIGHT", 1, true) then left = left + width
    elseif not point:find("LEFT", 1, true) then left = left + width * .5 end
    if point:find("TOP", 1, true) then bottom = bottom + height
    elseif not point:find("BOTTOM", 1, true) then bottom = bottom + height * .5 end
    return left * ratio, bottom * ratio
end

-- Only an empty probe joins the target's anchor family. The movable host
-- follows a point in UIParent space, retaining its own scale and local X/Y.
-- A hidden frame may still point at its marker. Reuse it only for that host.
local active, dormant = {}, {}
local function Place(link)
    local marker, target, point = link.marker, link.target, link.point
    local x, y
    if target then x, y = Coordinates(target, point) end
    marker._msufFollows = target
    if link.placed == point and link.x == x and link.y == y then return end
    link.placed, link.x, link.y = point, x, y
    marker:ClearAllPoints()
    marker:SetPoint(point, UIParent, x and "BOTTOMLEFT" or point, x or 0, y or 0)
end

local function ProbeChanged(probe)
    local link = probe.link
    if not link.target or link.binding or MSUF.Util.InCombat() then return end
    Place(link)
end

local function NewLink()
    local probe, marker = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
    local link = { probe = probe, marker = marker }
    marker:SetSize(1, 1)
    probe.link = link
    probe:SetScript("OnSizeChanged", ProbeChanged)
    return link
end

local function Bind(host, link)
    local target = ResolveTarget(host, link.key)
    if target ~= link.target or link.bound ~= link.point then
        link.binding = true
        link.probe:ClearAllPoints()
        link.target, link.bound = target, link.point
        if target then
            link.probe:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT")
            link.probe:SetPoint("TOPRIGHT", target, link.point)
        end
        link.binding = nil
    end
    Place(link)
end

local EVENT_KEY = "MSUF_FRAME_ANCHORS"
local function OnAnchorEvent(event)
    if MSUF.Util.InCombat(event) or InCombatLockdown() then return end
    for host, link in pairs(active) do
        if link.release then Registry.ReleaseAnchor(host) else Bind(host, link) end
    end
end

-- Stop runs with SystemOff already set. All unit, castbar and resource
-- readers must drop their previous identity even if no layout follows.
MSUF.Lifecycle.OnSystemStop("unitframes", OnAnchorEvent)

function Registry.HasAnchors()
    return next(active) ~= nil
end

function Registry.RefreshAnchor(key)
    if not next(active) then return end
    for host, link in pairs(active) do
        if not link.release and link.key == key and not MSUF.Util.InCombat() then Bind(host, link) end
    end
end

local function Changed(_, key)
    Registry.RefreshAnchor(key)
end

local function AnchorChanged(unit)
    if unit == "boss1" then unit = "boss" elseif unit == "arena1" then unit = "arena" end
    Registry.RefreshAnchor(unit)
end

local function Listen(on)
    MSUF.UF.RefreshAnchor = on and AnchorChanged or nil
    local fn = on and MSUF.Require("MSUF_EventBus_Register", EVENT_KEY) or MSUF.Require("MSUF_EventBus_Unregister", EVENT_KEY)
    if on then Registry.RegisterChangeListener(EVENT_KEY, Changed) else Registry.UnregisterChangeListener(EVENT_KEY) end
    fn("PLAYER_ENTERING_WORLD", EVENT_KEY, OnAnchorEvent)
    fn("PLAYER_REGEN_ENABLED", EVENT_KEY, OnAnchorEvent)
    fn("UI_SCALE_CHANGED", EVENT_KEY, OnAnchorEvent)
end

function Registry.ReleaseAnchor(host)
    local link = active[host]
    if not link then return end
    if MSUF.Util.InCombat() then link.release = true return end
    active[host] = nil
    link.target, link.key, link.bound, link.release = nil, nil, nil, nil
    link.probe:ClearAllPoints()
    link.marker._msufFollows = nil
    link.marker:ClearAllPoints()
    link.placed = nil
    dormant[host] = link
    if not next(active) then Listen(false) end
end

function Registry.AnchorParent(host, key, point)
    local link = active[host]
    if type(key) ~= "string" or key == "" or key == "none" then
        if link then Registry.ReleaseAnchor(host) end
        return UIParent
    end
    if link and link.key == key and link.point == point and not link.release then return link.marker end
    if not host then return UIParent end
    if not link then
        if not next(active) then Listen(true) end
        link = dormant[host] or NewLink()
        active[host], dormant[host] = link, nil
    end
    link.key, link.point, link.release = key, point, nil
    if not MSUF.Util.InCombat() then
        Bind(host, link)
    elseif not link.placed then
        Place(link)
    end
    return link.marker
end
