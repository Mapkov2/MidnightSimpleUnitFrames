--- GroupFrames/MSUF_GroupFrames_DB_Geometry.lua
--- Group-frame geometry: grid metrics, anchor points and their screen clamp,
--- frame scaling and layout tiers, group roles and the per-role power bar.
--- Split by cohesion from MSUF_GroupFrames_DB.lua (2026-10-01). Loads right
--- after it (UFCore_Group.xml and the Classic GroupFrames.xml manifests) and
--- shares the one MSUF.GF table; see that file for the module's API surface.
local _, MSUF = ...

MSUF.GF = MSUF.GF or {}
local GF = MSUF.GF
-- Classic and WoW Forever groups may leave roles unassigned (client facts, read once).
local USE_UNASSIGNED_POWER_FALLBACK = MSUF.Client.IsForever == true or MSUF.Client.IsClassic == true

local math_max = math.max
local math_min = math.min
local math_ceil = math.ceil
local math_floor = math.floor
local tonumber = tonumber
local tostring = tostring
local type = type
local _GF_UnitGroupRolesAssigned = UnitGroupRolesAssigned
local _GF_issecretvalue = issecretvalue

local PARTY_DEFAULTS = GF.PARTY_DEFAULTS
local RAID_DEFAULTS = GF.RAID_DEFAULTS
local MYTHIC_RAID_DEFAULTS = GF.MYTHIC_RAID_DEFAULTS
local PRIORITY_DEFAULTS = GF.PRIORITY_DEFAULTS

---
--- Grid metrics (V2 stores the selected anchor point of the complete grid bounds)
---
GF._measuredFirstCenterDelta = GF._measuredFirstCenterDelta or {}

local LEGACY_GRID_POSITION_MODE = GF.GRID_POSITION_MODES.LEGACY
local STABLE_GRID_POSITION_MODE = GF.GRID_POSITION_MODES.STABLE

function GF.GetHeaderOriginToFirstCenter(kind, w, h)
    local t = GF._measuredFirstCenterDelta and GF._measuredFirstCenterDelta[kind]
    if t and t.x ~= nil and t.y ~= nil then
        return t.x, t.y
    end
    return (w or 0) * 0.5, -(h or 0) * 0.5
end

local function IsRaidLikeKind(kind)
    return kind == "raid" or kind == "mythicraid"
end

local function IsDefaultsConf(kind, conf)
    if kind == "raid" then return conf == RAID_DEFAULTS end
    if kind == "mythicraid" then return conf == MYTHIC_RAID_DEFAULTS end
    return conf == PARTY_DEFAULTS
end

---
--- Anchor point
--- Party, Raid and Mythic Raid expose exactly ONE anchor control ("Anchor
--- Point"): it pins the chosen corner of the block to the identical corner of
--- the anchor frame. `point` is only its legacy projection, and `relativePoint`
--- has no control at all - but profiles still carry both, and the placement code
--- used to let a stale `relativePoint` win over the visible setting. A scope
--- whose leftover said CENTER anchored to the middle of the anchor frame while a
--- scope without one anchored to its corner, so two scopes showing the same
--- Anchor Point and the same X/Y landed half an anchor frame apart (GitHub #67).
--- Retire the leftovers on the first placement - folding them into the saved
--- offsets keeps the block exactly where it is - and let the visible setting own
--- both sides from then on. Priority Frames are excluded on purpose: point and
--- relativePoint are real, settable options there (GF.SetPriorityOption).
---
local ANCHOR_POINTS = {
    CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}

local function AnchorPointFraction(point)
    local fx, fy = 0.5, 0.5
    if point == "LEFT" or point == "TOPLEFT" or point == "BOTTOMLEFT" then
        fx = 0
    elseif point == "RIGHT" or point == "TOPRIGHT" or point == "BOTTOMRIGHT" then
        fx = 1
    end
    if point == "BOTTOM" or point == "BOTTOMLEFT" or point == "BOTTOMRIGHT" then
        fy = 0
    elseif point == "TOP" or point == "TOPLEFT" or point == "TOPRIGHT" then
        fy = 1
    end
    return fx, fy
end

function GF.GetAnchorPoint(conf)
    local point = conf and (conf.anchorPoint or conf.point) or "CENTER"
    if not ANCHOR_POINTS[point] then point = "CENTER" end
    return point
end

local function ConfigureAnchorScreenClamp(frame, key, left, right, top, bottom)
    if not (frame and frame.SetClampedToScreen and frame.SetClampRectInsets) then return false end
    if frame._msufGFScreenClampKey ~= key then
        frame:SetClampRectInsets(left, right, top, bottom)
        frame._msufGFScreenClampKey = key
    end
    if frame._msufScreenClampEnabled ~= true then
        frame:SetClampedToScreen(true)
        frame._msufScreenClampEnabled = true
    end
    return true
end

--- Clamp the configured anchor point, not the complete group footprint.
--- Party and Raid can have very different grid sizes. Full-frame clamping
--- silently adds a size-dependent delta after SetPoint, so identical
--- Anchor To / Anchor Point / X / Y values no longer identify the same screen
--- point. Blizzard's clamp rect supports an exact point-sized selection (the
--- same mechanism Edit Mode uses for selection bounds), preserving recovery at
--- the screen edge without changing the saved coordinate contract.
function GF.ConfigureAnchorPointScreenClamp(frame, point, width, height)
    if not (frame and frame.SetClampedToScreen) then return false end
    point = ANCHOR_POINTS[point] and point or "CENTER"
    local w = tonumber(width) or (frame.GetWidth and tonumber(frame:GetWidth()))
    local h = tonumber(height) or (frame.GetHeight and tonumber(frame:GetHeight()))
    if not (frame.SetClampRectInsets and w and h and w >= 0 and h >= 0) then
        --- A full-frame fallback would reintroduce the Party/Raid divergence.
        frame:SetClampedToScreen(false)
        frame._msufScreenClampEnabled = nil
        frame._msufGFAnchorPointClampKey = nil
        frame._msufGFScreenClampKey = nil
        return false
    end

    local fx, fy = AnchorPointFraction(point)
    local half = 0.5
    local left, right = w * fx - half, -w * (1 - fx) + half
    local top, bottom = -h * (1 - fy) + half, h * fy - half
    local key = point .. "\030" .. tostring(w) .. "\030" .. tostring(h)
    local configured = ConfigureAnchorScreenClamp(frame, "point\030" .. key, left, right, top, bottom)
    frame._msufGFAnchorPointClampKey = configured and key or nil
    return configured
end

--- After the live secure headers have settled, clamp their measured selection
--- instead of the logical point. The caller supplies native clamp insets in the
--- anchor's local coordinate space; saved offsets and the point-only Preview /
--- Edit Mode contract remain untouched.
function GF.ConfigureAnchorFootprintScreenClamp(frame, left, right, top, bottom)
    if _GF_issecretvalue and (_GF_issecretvalue(left) == true or _GF_issecretvalue(right) == true
        or _GF_issecretvalue(top) == true or _GF_issecretvalue(bottom) == true) then
        return false
    end
    if type(left) ~= "number" or type(right) ~= "number"
        or type(top) ~= "number" or type(bottom) ~= "number" then
        return false
    end
    local key = table.concat({
        "footprint", tostring(left), tostring(right), tostring(top), tostring(bottom),
    }, "\030")
    local configured = ConfigureAnchorScreenClamp(frame, key, left, right, top, bottom)
    if configured then frame._msufGFAnchorPointClampKey = nil end
    return configured
end

--- Convert a legacy relativePoint into the saved offsets. Returns false while
--- the anchor frame has no measurable size so the next placement can retry;
--- until then the old pair stays live and the block does not jump.
local function RetireLegacyRelativePoint(conf, point, parent)
    local legacy = conf.relativePoint
    if not ANCHOR_POINTS[legacy] or legacy == point then
        conf.relativePoint = nil
        return true
    end
    local w = parent and parent.GetWidth and tonumber(parent:GetWidth())
    local h = parent and parent.GetHeight and tonumber(parent:GetHeight())
    if not (w and h and w > 0 and h > 0) then return false end
    local fx, fy = AnchorPointFraction(point)
    local rfx, rfy = AnchorPointFraction(legacy)
    conf.offsetX = math_floor(((tonumber(conf.offsetX) or 0) + w * (rfx - fx)) + 0.5)
    conf.offsetY = math_floor(((tonumber(conf.offsetY) or 0) + h * (rfy - fy)) + 0.5)
    conf.relativePoint = nil
    return true
end

--- Anchor points for one group block, ready to feed a SetPoint call. `parent` is
--- the already resolved anchor frame; it is only read to retire the legacy pair.
--- Callers must read conf.offsetX/offsetY AFTER this, since retiring rewrites
--- them. Cold path only (header setup, preview build, Edit Mode sync).
function GF.ResolveAnchorPoint(kind, conf, parent)
    local point = GF.GetAnchorPoint(conf)
    if kind == "priority" then
        local relativePoint = conf and conf.relativePoint
        return point, ANCHOR_POINTS[relativePoint] and relativePoint or point
    end
    --- Callers reach this with a header key ("raid" also carries the Mythic Raid
    --- conf), so reject every defaults table instead of the one for `kind`:
    --- a shared defaults table must never collect a scope's position.
    if type(conf) ~= "table"
        or conf == PARTY_DEFAULTS or conf == RAID_DEFAULTS
        or conf == MYTHIC_RAID_DEFAULTS or conf == PRIORITY_DEFAULTS then
        return point, point
    end
    if conf.relativePoint ~= nil and not RetireLegacyRelativePoint(conf, point, parent) then
        return point, conf.relativePoint
    end
    --- Keep the legacy projection in step so exports, imports and the menu
    --- never read a point the menu no longer shows.
    if conf.point ~= point then conf.point = point end
    return point, point
end

---
--- Group Frame Scaling
--- Scales the physical frame geometry first; render modules then use the
--- cached scale for fonts and icons. Keeping the math here prevents the
--- header, preview, mover, and child-scan paths from drifting apart.
---
local SCALE_AUTO_DEFAULTS = {
    { max = 10, scale = 100 },  --- 1-10 players
    { max = 20, scale = 85  },  --- 11-20 players
    { max = 25, scale = 80  },  --- 21-25 players
    --- 26+ uses scaleOver25
}
local SCALE_OVER25_DEFAULT = 70

local function ClampScalePct(v, fallback)
    v = tonumber(v) or fallback or 100
    if v < 50 then v = 50 elseif v > 150 then v = 150 end
    return v
end

local function RoundScaled(v, scale)
    v = (tonumber(v) or 0) * (tonumber(scale) or 1)
    if v >= 0 then return math_floor(v + 0.5) end
    return -math_floor((-v) + 0.5)
end

---
--- Subgroup filter. conf.groupFilter is the native SecureGroupHeader string
--- ("1,2,WARRIOR") or a per-subgroup table from the 4.x "Show Groups" buttons
--- and older imports ({ [1] = true, [3] = false }, integer or string keys; the
--- integer key wins). This is the one reading of it, for the native header
--- filter, name lists, preserved raid blocks and the grid size alike:
---   * a table hides exactly the subgroups it marks false; a missing or true
---     entry shows its subgroup. Every release through 6.21 showed a table this
---     way, and the 4.x buttons stored true on an off/on toggle while all eight
---     stayed checked, so { true, true, true } shows every subgroup;
---   * a table that would leave no subgroup is ignored, as the native filter
---     always did;
---   * in a string only the numeric tokens name subgroups, and a string without
---     one allows every subgroup (class and role tokens filter units).
---
local GROUP_FILTER_KEYS = { "1", "2", "3", "4", "5", "6", "7", "8" }

local function GroupFilterEntry(filter, group)
    local value = filter[group]
    if value == nil then value = filter[GROUP_FILTER_KEYS[group]] end
    return value
end

function GF.GroupFilterAllowsSubgroup(filter, group)
    group = tonumber(group)
    if type(filter) == "table" then
        local key = GROUP_FILTER_KEYS[group]
        if not key then return true end
        local value = filter[group]
        if value == nil then value = filter[key] end
        if value ~= false then return true end
        for other = 1, 8 do
            if GroupFilterEntry(filter, other) ~= false then return false end
        end
        return true
    elseif type(filter) == "string" then
        local numeric = false
        for token in filter:gmatch("[^,]+") do
            local n = tonumber(token)
            if n then
                if n == group then return true end
                numeric = true
            end
        end
        return not numeric
    end
    return true
end

local layoutCountCache = {}
function GF.InvalidateLayoutRoster() wipe(layoutCountCache) end
function GF.GetLayoutGroupCount(kind)
    local conf = GF.GetConf(kind)
    local count = GetNumGroupMembers() or 0
    if kind == "party" or conf.excludeHiddenGroups ~= true or not IsInRaid() then return count end
    local cached = layoutCountCache[kind]
    if cached then return cached end
    local visible = 0
    for i = 1, count do
        local _, _, group = GetRaidRosterInfo(i)
        if (not _GF_issecretvalue or _GF_issecretvalue(group) ~= true) and type(group) == "number" then
            local allowed = not (kind == "mythicraid" and conf.hideMythicGroupsFiveToEight == true and group > 4)
                and GF.GroupFilterAllowsSubgroup(conf.groupFilter, group)
            if allowed then visible = visible + 1 end
        else
            -- Incomplete/opaque roster: preserve the public total until settled.
            return count
        end
    end
    layoutCountCache[kind] = visible
    return visible
end
--- `count` is the member count a layout is drawn for: previews and Edit Mode
--- pass their sample count, nil means the live roster.
function GF.GetLayoutTier(kind, count, conf)
    conf = conf or GF.GetConf(kind)
    if kind == "party" or conf.layoutTiersEnabled ~= true then return nil end
    local n = tonumber(count) or GF.GetLayoutGroupCount(kind)
    return n <= 10 and "tier10" or n <= 20 and "tier20" or n <= 25 and "tier25" or "tier40"
end
function GF.ResolveLayoutGrowth(kind, conf, count)
    conf = conf or GF.GetConf(kind)
    local tier = GF.GetLayoutTier(kind, count, conf)
    local value = tier and conf[tier .. "Growth"]
    if value == "UP" or value == "DOWN" or value == "LEFT" or value == "RIGHT" then return value end
    return conf.growth or "DOWN"
end

function GF.ResolveFrameScale(kind, count, conf)
    conf = conf or GF.GetConf(kind)
    if not conf then return 1 end
    local mode = conf.frameScaleMode or "off"
    if mode == "off" then return 1 end
    if mode == "manual" then
        return ClampScalePct(conf.frameScaleManual, 100) / 100
    end

    local n = tonumber(count) or GF.GetLayoutGroupCount(kind)
    local s10 = ClampScalePct(conf.scaleAt10,  SCALE_AUTO_DEFAULTS[1].scale)
    local s20 = ClampScalePct(conf.scaleAt20,  SCALE_AUTO_DEFAULTS[2].scale)
    local s25 = ClampScalePct(conf.scaleAt25,  SCALE_AUTO_DEFAULTS[3].scale)
    local s26 = ClampScalePct(conf.scaleOver25, SCALE_OVER25_DEFAULT)
    if n <= 10 then return s10 / 100 end
    if n <= 20 then return s20 / 100 end
    if n <= 25 then return s25 / 100 end
    return s26 / 100
end

-- Transient runtime frame-scale cache keyed by conf table (never written into saved profiles).
local resolvedFrameScale = setmetatable({}, { __mode = "k" })

function GF.ApplyFrameScale(kind)
    local conf = GF.GetConf(kind)
    if not conf then return 1 end
    local s = GF.ResolveFrameScale(kind)
    if not IsDefaultsConf(kind, conf) then
        resolvedFrameScale[conf] = s
    end
    return s
end

function GF.GetFrameScale(kind)
    return GF.ApplyFrameScale(kind)
end

function GF.ScaleValue(value, scale, minValue)
    local v = RoundScaled(value, scale)
    if minValue ~= nil and v < minValue then v = minValue end
    return v
end

function GF.ScaleFrameValue(kind, value, minValue)
    local conf = GF.GetConf(kind)
    local scale = (conf and resolvedFrameScale[conf]) or GF.ApplyFrameScale(kind) or 1
    return GF.ScaleValue(value, scale, minValue)
end

function GF.GetScaledFrameMetrics(kind, count, readOnly, conf)
    local liveConf = GF.GetConf(kind)
    local foreignConf = conf ~= nil and conf ~= liveConf
    conf = conf or liveConf
    local isRaidLike = IsRaidLikeKind(kind)
    if not conf then
        return isRaidLike and 80 or 120, isRaidLike and 32 or 40, 1, 1
    end
    -- A read-only sample or non-live conf resolves scale without replacing the live scale cache.
    local scale = (readOnly or foreignConf) and GF.ResolveFrameScale(kind, count, conf) or GF.ApplyFrameScale(kind)
    local w = GF.ScaleValue(tonumber(conf.width) or (isRaidLike and 80 or 120), scale, 1)
    local h = GF.ScaleValue(tonumber(conf.height) or (isRaidLike and 32 or 40), scale, 1)
    local tier = GF.GetLayoutTier(kind, count, conf)
    if tier then
        local tw, th = tonumber(conf[tier .. "Width"]), tonumber(conf[tier .. "Height"])
        if tw and tw > 0 then w = math_floor(math_max(20, math_min(500, tw)) + .5) end
        if th and th > 0 then h = math_floor(math_max(10, math_min(200, th)) + .5) end
    end
    local sp = GF.ScaleValue(tonumber(conf.spacing) or 1, scale, 0)
    return w, h, sp, scale
end

--- Where the active layout sits, for the live anchor, the previews and Edit
--- Mode alike: the conf keys holding its offsets (offsetX/offsetY, or a size
--- tier's own pair when that tier positions itself) and whether the block is
--- pinned to the screen centre instead (Party "Center party frames while solo";
--- never while arranging the saved layout or previewing its position).
function GF.ResolveGroupPositionKeys(kind, conf, count, useSavedPosition)
    conf = conf or GF.GetConf(kind)
    if kind == "party" and conf.centerSolo == true and not useSavedPosition and GF._groupEditActive ~= true
        and not (IsInGroup and IsInGroup()) then
        return nil, nil, true
    end
    local tier = GF.GetLayoutTier(kind, count, conf)
    if tier and conf[tier .. "Position"] == true then return tier .. "X", tier .. "Y", false end
    return "offsetX", "offsetY", false
end

--- Resolve the runtime's screen adaptation without writing preview offsets to the profile.
function GF.ResolvePreviewPositionOffsets(kind, conf, xKey, yKey, owner, parent)
    local x = tonumber(conf[xKey]) or tonumber(conf.offsetX)
    local y = tonumber(conf[yKey]) or tonumber(conf.offsetY)
    local adaptive = parent == UIParent and conf.screenPositionMode == "relativeHeight"
    if adaptive then
        local position = {
            offsetX = x, offsetY = y, screenPositionMode = conf.screenPositionMode,
            screenPositionHeight = conf.screenPositionHeight, screenPositionWidth = conf.screenPositionWidth,
        }
        MSUF.UF.Config.AdaptScreenPosition(position)
        x, y = position.offsetX, position.offsetY
    end
    x, y = x or (kind == "party" and -400 or -500), y or 0
    if adaptive then
        local snap = MSUF.Require("MSUF_Snap", "GroupFrames/MSUF_GroupFrames_DB_Geometry.lua")
        return snap(owner, x), snap(owner, y)
    end
    return x, y
end

--- The conf keys the active layout's frame size comes from: a size tier's own
--- width or height when it sets one (non-zero), the base size otherwise.
function GF.ResolveGroupSizeKeys(kind, conf, count)
    conf = conf or GF.GetConf(kind)
    local tier = GF.GetLayoutTier(kind, count, conf)
    local widthKey, heightKey = "width", "height"
    if tier then
        if (tonumber(conf[tier .. "Width"]) or 0) > 0 then widthKey = tier .. "Width" end
        if (tonumber(conf[tier .. "Height"]) or 0) > 0 then heightKey = tier .. "Height" end
    end
    return widthKey, heightKey
end

--- `kind` names the scope `conf` belongs to; callers that compile a scope pass
--- it. Without it the scope is recovered from the conf table's identity.
--- `sampleCount` reads the size of a sample of that many members.
function GF.GetResizeScale(conf, kind, sampleCount)
    kind = kind or (conf == GF.GetConf("raid") and "raid" or conf == GF.GetConf("mythicraid") and "mythicraid" or "party")
    local w, h = GF.GetScaledFrameMetrics(kind, sampleCount, sampleCount ~= nil, conf)
    local baseW, baseH = tonumber(conf.width) or 120, tonumber(conf.height) or 40
    return math_max(.25, math_min(3, w / math_max(1, baseW), h / math_max(1, baseH)))
end

-- Zero keeps the active group's already scaled dimensions.
function GF.ResolvePriorityFrameSize(conf, w, h)
    local width, height = tonumber(conf.width) or 0, tonumber(conf.height) or 0
    if width > 0 then w = math_floor(math.max(20, math.min(500, width)) + .5) end
    if height > 0 then h = math_floor(math.max(10, math.min(200, height)) + .5) end
    return w, h
end

function GF.GetPriorityFrameMetrics(kind)
    local conf = GF.GetPriorityConf and GF.GetPriorityConf() or PRIORITY_DEFAULTS
    return GF.ResolvePriorityFrameSize(conf, GF.GetScaledFrameMetrics(kind))
end

function GF.GetScaledPowerHeight(kind, sampleCount, conf)
    local liveConf = GF.GetConf(kind)
    local foreignConf = conf ~= nil and conf ~= liveConf
    conf = conf or liveConf
    if conf and conf.powerBarEnabled == false then return 0 end
    local raw = tonumber(conf and conf.powerHeight) or (IsRaidLikeKind(kind) and 4 or 6)
    if raw <= 0 then return 0 end
    if not conf then return raw end
    local scale = (sampleCount or foreignConf) and GF.ResolveFrameScale(kind, sampleCount, conf)
        or resolvedFrameScale[conf] or GF.ApplyFrameScale(kind) or 1
    return GF.ScaleValue(raw, scale, 1)
end

function GF.NormalizeGroupRole(role)
    if _GF_issecretvalue then
        if _GF_issecretvalue(role) == true then return "DAMAGER" end
    end
    if role == "TANK" or role == "HEALER" or role == "DAMAGER" then
        return role
    end
    return "DAMAGER"
end

function GF.GetUnitGroupRole(unit)
    local role = unit and _GF_UnitGroupRolesAssigned and _GF_UnitGroupRolesAssigned(unit)
    return GF.NormalizeGroupRole(role)
end

--- Classic and Forever groups may not have assigned roles. An unassigned
--- healer still needs a mana bar when any role is allowed to show power.
--- Explicit roles, disabled bars and secret roles retain their usual filters.
local function IsUnassignedClassicRole(unit)
    if not (USE_UNASSIGNED_POWER_FALLBACK and unit) then return false end
    if not _GF_UnitGroupRolesAssigned then return true end
    local role = _GF_UnitGroupRolesAssigned(unit)
    if _GF_issecretvalue and _GF_issecretvalue(role) == true then return false end
    return role ~= "TANK" and role ~= "HEALER" and role ~= "DAMAGER"
end

--- `unit` is optional; role-only previews keep the explicit role filter.
function GF.ShouldShowPowerBarForRole(kind, role, conf, unit)
    conf = conf or GF.GetConf(kind)
    if not conf then return false end
    if conf.powerBarEnabled == false then return false end
    local raw = tonumber(conf.powerHeight) or (IsRaidLikeKind(kind) and 4 or 6)
    if raw <= 0 then return false end

    if IsUnassignedClassicRole(unit) then
        return conf.powerShowTank ~= false or conf.powerShowHealer ~= false
            or conf.powerShowDamager ~= false
    end
    role = GF.NormalizeGroupRole(role)
    if role == "TANK" then
        return conf.powerShowTank ~= false
    elseif role == "HEALER" then
        return conf.powerShowHealer ~= false
    end
    return conf.powerShowDamager ~= false
end

function GF.ShouldShowPowerBarForUnit(kind, unit, conf)
    return GF.ShouldShowPowerBarForRole(kind, GF.GetUnitGroupRole(unit), conf, unit)
end

function GF.GetEffectivePowerHeight(kind, unit, role, conf, sampleCount)
    conf = conf or GF.GetConf(kind)
    if not GF.ShouldShowPowerBarForRole(kind, role or GF.GetUnitGroupRole(unit), conf, unit) then
        return 0
    end
    return GF.GetScaledPowerHeight(kind, sampleCount, conf)
end

---
--- Shown members. One rule for the live header (MSUF_UF_Group_Headers.lua), the
--- previews, Edit Mode and the grid metrics below: what a column limit hides in
--- play is not drawn as a sample either.
---
local function ClampInt(value, fallback, minValue, maxValue)
    value = math_floor((tonumber(value) or fallback or minValue or 1) + 0.5)
    if minValue and value < minValue then value = minValue end
    if maxValue and value > maxValue then value = maxValue end
    return value
end
GF.ClampLayoutInt = ClampInt

--- Column cap of a header without preserved subgroups. Raid keeps imported and
--- manual values above the menu slider range. `isolated`: for a menu picture,
--- which shows the setting and not the group the player is in.
function GF.GetHeaderColumnLimit(kind, conf, isolated)
    if kind ~= "party" then return ClampInt(conf.maxColumns, 8, 1, 40) end
    local columns = ClampInt(conf.maxColumns, 1, 1, 8)
    -- Party layout for a raid of up to five: a member who joins in combat stays
    -- on this header (SetupHeader defers, so the raid header cannot take over
    -- until combat ends), so it keeps raid capacity like the raid header.
    if not isolated and GF.IsSmallRaidPartyContext() then
        columns = math_max(columns, math_ceil(40 / ClampInt(conf.unitsPerColumn, 5, 1, 40)))
    end
    return columns
end

--- "Max columns" as a number of subgroups; nil when nothing limits them.
function GF.GetPreservedRaidGroupLimit(conf)
    if not conf then return nil end
    local mythicCap = conf.hideMythicGroupsFiveToEight == true and GF.IsMythicRaidContext()
    if conf.preserveRaidGroups ~= true then return mythicCap and 4 or nil end
    return math_min(ClampInt(conf.maxColumns, 8, 1, 8), mythicCap and 4 or 8)
end

--- Occupied subgroups extend that limit.
function GF.GetPreservedRaidGroupCount(conf, maxRosterGroup)
    local groups = GF.GetPreservedRaidGroupLimit(conf) or 8
    if maxRosterGroup and maxRosterGroup > groups then groups = maxRosterGroup end
    return groups > 8 and 8 or groups
end

--- The subgroup blocks of a raid of `count` members, five in each. Raid-wide role
--- blocks are slices of the raid, not subgroups, and end at the limit.
local function PreservedBlockCount(conf, count)
    if conf.sortRolesAcrossRaid == true and GF.ResolveSortMode("raid", conf) == "ROLE" then
        return GF.GetPreservedRaidGroupLimit(conf)
    end
    return GF.GetPreservedRaidGroupCount(conf, math_ceil((tonumber(count) or 0) / 5))
end

--- How many frames a group of `count` members gets.
function GF.GetVisibleLayoutCount(kind, count, conf, isolated)
    count = math_floor((tonumber(count) or 0) + 0.5)
    if count < 1 then return count end
    conf = conf or GF.GetConf(kind)
    if IsRaidLikeKind(kind) and conf.preserveRaidGroups == true then
        return math_min(count, 5 * PreservedBlockCount(conf, count))
    end
    return math_min(count, ClampInt(conf.unitsPerColumn, 5, 1, 40) * GF.GetHeaderColumnLimit(kind, conf, isolated))
end

local function GetRaidGroupLayoutParts(conf, count, preservedGroupCount)
    local upc = math_floor((tonumber(conf and conf.unitsPerColumn) or 5) + 0.5)
    if upc < 1 then upc = 1 elseif upc > 40 then upc = 40 end
    local primary = math_min(upc, 5)
    local groups = ClampInt(preservedGroupCount or PreservedBlockCount(conf, count), 8, 1, 8)
    local blockColumns = math_ceil(5 / primary)
    if blockColumns < 1 then blockColumns = 1 end
    return upc, primary, groups, blockColumns
end

local function GridCenterOffsets(kind, w, h, totalW, totalH, growth)
    local firstDX, firstDY = GF.GetHeaderOriginToFirstCenter(kind, w, h)
    local dx, dy = firstDX, firstDY
    if growth == "DOWN" then
        dx = dx + (totalW - w) * 0.5
        dy = dy - (totalH - h) * 0.5
    elseif growth == "UP" then
        dx = dx + (totalW - w) * 0.5
        dy = dy + (totalH - h) * 0.5
    elseif growth == "RIGHT" then
        dx = dx + (totalW - w) * 0.5
        dy = dy - (totalH - h) * 0.5
    elseif growth == "LEFT" then
        dx = dx - (totalW - w) * 0.5
        dy = dy - (totalH - h) * 0.5
    end
    return dx, dy, firstDX, firstDY
end

--- `blockSpan`: blocks the live roster spans, gaps included. Without it the head count
--- estimates them, which is short as soon as a subgroup is not full.
function GF.GetPreservedRaidGridMetrics(kind, count, preservedGroupCount, blockSpan, sampleScale, conf)
    conf = conf or GF.GetConf(kind)
    local tierCount = (tonumber(count) or 0) > 0 and count or nil
    local w, h, sp = GF.GetScaledFrameMetrics(kind, tierCount, sampleScale, conf)
    local growth = GF.ResolveLayoutGrowth(kind, conf, tierCount)

    count = tonumber(count) or 0
    local upc, primary, maxGroups, blockColumns = GetRaidGroupLayoutParts(conf, count, preservedGroupCount)
    local groups = blockSpan or (count > 0 and math_ceil(count / 5)) or maxGroups
    if groups < 1 then groups = 1 end
    groups = math_min(maxGroups, groups)

    local blockW, blockH
    if growth == "DOWN" or growth == "UP" then
        blockW = blockColumns * w + math_max(0, blockColumns - 1) * sp
        blockH = primary      * h + math_max(0, primary - 1) * sp
    else
        blockW = primary      * w + math_max(0, primary - 1) * sp
        blockH = blockColumns * h + math_max(0, blockColumns - 1) * sp
    end

    local totalW, totalH
    if growth == "DOWN" or growth == "UP" then
        totalW = groups * blockW + math_max(0, groups - 1) * sp
        totalH = blockH
    else
        totalW = blockW
        totalH = groups * blockH + math_max(0, groups - 1) * sp
    end

    local dx, dy, firstDX, firstDY = GridCenterOffsets(kind, w, h, totalW, totalH, growth)

    return dx, dy, totalW, totalH, w, h, sp, growth, upc, count, firstDX, firstDY, primary, groups, blockColumns, blockW, blockH
end

function GF.GetGridMetrics(kind, count, preservedGroupCount, blockSpan, sampleScale, conf, isolated)
    conf = conf or GF.GetConf(kind)
    if IsRaidLikeKind(kind) and conf.preserveRaidGroups == true and GF.GetPreservedRaidGridMetrics then
        return GF.GetPreservedRaidGridMetrics(kind, count, preservedGroupCount, blockSpan, sampleScale, conf)
    end

    local tierCount = (tonumber(count) or 0) > 0 and count or nil
    local w, h, sp = GF.GetScaledFrameMetrics(kind, tierCount, sampleScale, conf)
    local growth = GF.ResolveLayoutGrowth(kind, conf, tierCount)
    local upc = math_floor((tonumber(conf.unitsPerColumn) or 5) + 0.5)
    if upc < 1 then upc = 1 elseif upc > 40 then upc = 40 end

    count = tonumber(count) or 0
    if count < 1 then count = (IsRaidLikeKind(kind) and 10 or 5) end

    local numCols = math_ceil(count / upc)
    if numCols < 1 then numCols = 1 end
    numCols = math_min(numCols, GF.GetHeaderColumnLimit(kind, conf, isolated))
    local major = math_min(count, upc)

    local totalW, totalH
    if growth == "DOWN" or growth == "UP" then
        totalW = numCols * w + math_max(0, numCols - 1) * sp
        totalH = major   * h + math_max(0, major   - 1) * sp
    else
        totalW = major   * w + math_max(0, major   - 1) * sp
        totalH = numCols * h + math_max(0, numCols - 1) * sp
    end

    local dx, dy, firstDX, firstDY = GridCenterOffsets(kind, w, h, totalW, totalH, growth)

    return dx, dy, totalW, totalH, w, h, sp, growth, upc, count, firstDX, firstDY
end

local function StoreStablePosition(conf, x, y)
    conf.offsetX, conf.offsetY = x, y
    conf.positionMode = STABLE_GRID_POSITION_MODE
    conf.positionMigrationCount = nil
    conf.positionMigrationDX, conf.positionMigrationDY = nil, nil
end

--- GRID_CENTER_V1 was rendered by shifting an already full-size header by the
--- origin-to-center delta. That made the stored point a count-dependent corner
--- in practice. Convert only when a group is actually about to be displayed so
--- the current live/preview count preserves the exact legacy on-screen bounds.
function GF.EnsureStableGridPosition(kind, count, conf, preservedGroupCount)
    conf = conf or (GF.GetConf and GF.GetConf(kind))
    if type(conf) ~= "table" then return false end
    if conf.positionMode == STABLE_GRID_POSITION_MODE then return false end
    if conf.positionMode ~= LEGACY_GRID_POSITION_MODE then return false end

    -- Undo exactly the delta the legacy stamp added. Whoever converts first
    -- (live header, Edit Mode, preview) otherwise supplies a different count
    -- than the migration did, and the difference is written to disk for good.
    local pinnedCount = tonumber(conf.positionMigrationCount)
    local dx, dy = conf.positionMigrationDX, conf.positionMigrationDY
    if type(dx) ~= "number" or type(dy) ~= "number" then
        dx, dy = GF.GetGridMetrics(kind, pinnedCount or count, preservedGroupCount, nil, true, conf)
    end
    local fallbackX = IsRaidLikeKind(kind) and -500 or -400
    local x = (tonumber(conf.offsetX) or fallbackX) - (tonumber(dx) or 0)
    local y = (tonumber(conf.offsetY) or 0) - (tonumber(dy) or 0)
    local history = MSUF.History
    -- First display can migrate a saved grid while the user is only browsing.
    if history and conf == GF.GetConf(kind) and not history.IsHistoryCapturing() then
        history.MaterializeHistoryDefaults({ GF.GetConfigDBKey(kind) }, function() StoreStablePosition(conf, x, y) end)
    else
        StoreStablePosition(conf, x, y)
    end
    return true
end

local function GetMigrationCount(kind, conf)
    if IsRaidLikeKind(kind) then
        local isInRaid = IsInRaid
        local getNum = GetNumGroupMembers
        local n = (type(getNum) == "function") and (getNum() or 0) or 0
        if (type(isInRaid) == "function" and isInRaid()) and n > 0 then
            return n
        end
        return 10
    end

    local getSub = GetNumSubgroupMembers
    local n = (type(getSub) == "function") and (getSub() or 0) or 0
    if n > 0 then
        if conf.showPlayer ~= false then n = n + 1 end
        return n
    end
    if conf.showSolo and conf.showPlayer ~= false then
        return 1
    end
    return 5
end

--- Legacy stamp half of the pair above; the EnsureDB repair pipeline
--- (MSUF_GroupFrames_DB_Migrations.lua) runs it once per member scope.
function GF.MigrateGroupPositionToGridCenter(conf, kind)
    if not conf then return end
    if conf.positionMode == LEGACY_GRID_POSITION_MODE or conf.positionMode == STABLE_GRID_POSITION_MODE then return end
    local migrationCount = GetMigrationCount(kind, conf)
    local dx, dy = GF.GetGridMetrics(kind, migrationCount, nil, nil, true, conf)
    conf.offsetX = (conf.offsetX or (IsRaidLikeKind(kind) and -500 or -400)) + dx
    conf.offsetY = (conf.offsetY or 0) + dy
    conf.positionMode = LEGACY_GRID_POSITION_MODE
    -- Carry the count forward so EnsureStableGridPosition can subtract the very
    -- same delta instead of whatever roster the converting surface happens to see.
    conf.positionMigrationCount = migrationCount
    conf.positionMigrationDX, conf.positionMigrationDY = dx, dy
end
