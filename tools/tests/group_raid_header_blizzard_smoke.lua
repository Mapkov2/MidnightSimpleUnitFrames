-- group_raid_header_blizzard_smoke.lua <repoRoot>
--
-- The real UnitFrames/Engine/Group/MSUF_UF_Group_Headers.lua against Blizzard's
-- real Blizzard_RestrictedAddOnEnvironment/SecureGroupHeaders.lua, read per client
-- branch (live, forever, classic, classic_anniversary, classic_era) from the UI
-- mirror at _local_workflows/references/wow-ui-source. Without the mirror (the
-- self-contained CI gate) only the attribute contracts below are checked.
--
-- 1. Raid slots freeze in combat. Native roster layout pauses; existing
--    units/visibility/header dimensions stay fixed. Regen explicitly rebuilds
--    the native header even when the configured capacity/attributes are equal.
-- 2. Mythic "Hide groups 5-8" with preserved groups and the raid-wide role
--    fill: the role fill ignores the block cap but must keep subgroups 5-8
--    (the bench) out of the name lists; they used to take the slots of active
--    raiders in subgroups 1-4.
--
-- Plain Lua 5.1, repo root as arg 1.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local HEADERS = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Group/MSUF_UF_Group_Headers.lua"
local MIRROR = root .. "/_local_workflows/references/wow-ui-source"
local SGH_PATH = "Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/SecureGroupHeaders.lua"
local BRANCHES = { "live", "forever", "classic", "classic_anniversary", "classic_era" }

local function Check(condition, message)
    if not condition then error(message, 2) end
end

local function MirrorPresent()
    for _, path in ipairs({ MIRROR .. "/.git/HEAD", MIRROR .. "/.git" }) do
        local file = io.open(path, "rb")
        if file then
            file:close()
            return true
        end
    end
    return false
end

-- One `git cat-file --batch` for every branch: each git start in the mirror
-- costs about a second.
local function ReadBranches()
    local names = {}
    for index, branch in ipairs(BRANCHES) do names[index] = "upstream/" .. branch .. ":" .. SGH_PATH end
    local windows = package.config:sub(1, 1) == "\\"
    local feed = windows
        and ('cmd /d /c "echo ' .. table.concat(names, "&echo ") .. '"')
        or ("printf '%s\\n' " .. table.concat(names, " "))
    -- Windows text pipes alter newlines and invalidate git's byte-counted blobs;
    -- POSIX popen accepts only "r"/"w" and already preserves these bytes.
    local pipe = assert(io.popen(feed .. '|git -C "' .. MIRROR .. '" cat-file --batch', windows and "rb" or "r"))
    local out = pipe:read("*a")
    pipe:close()
    local runs, position = {}, 1
    for index, name in ipairs(names) do
        local kind, size, body = out:match("^%x+ (%a+) (%d+)\n()", position)
        Check(kind == "blob", "the Blizzard UI mirror has no " .. name)
        local source = out:sub(body, body + size - 1)
        Check(source:find("function SecureGroupHeader_Update", 1, true) ~= nil, name .. " has no SecureGroupHeader_Update")
        runs[index] = { label = BRANCHES[index], source = source }
        position = body + size + 1
    end
    return runs
end

-- The client's string/table extensions SecureGroupHeaders.lua captures at load.
string.trim = string.trim or function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
table.wipe = table.wipe or function(t) for k in pairs(t) do t[k] = nil end return t end

local Frame = {}
Frame.__index = Frame
function Frame:SetAttribute(key, value)
    self._attr[key] = value
    if self._nativeHeader then self._env.SecureGroupHeader_OnAttributeChanged(self, key, value) end
end
function Frame:GetAttribute(key) return self._attr[key] end
local function PropagateShown(frame)
    if frame._scripts.OnShow then frame._scripts.OnShow(frame) end
    for _, child in ipairs(frame._children) do
        if child:IsVisible() then PropagateShown(child) end
    end
end
function Frame:Show()
    local wasVisible = self:IsVisible()
    self._shown = true
    if not wasVisible and self:IsVisible() then PropagateShown(self) end
end
function Frame:Hide() self._shown = false end
function Frame:IsShown() return self._shown end
function Frame:IsVisible() return self._shown and (not self._parent or self._parent:IsVisible()) end
function Frame:GetName() return self._name end
function Frame:GetParent() return self._parent end
function Frame:SetParent(parent) self._parent = parent end
function Frame:SetWidth(width) self._w = width end
function Frame:SetHeight(height) self._h = height end
function Frame:GetWidth() return self._w end
function Frame:GetHeight() return self._h end
function Frame:SetSize(width, height) self._w, self._h = width, height end
function Frame:GetRect() return nil end
function Frame:GetCenter() return 0, 0 end
function Frame:GetEffectiveScale() return 1 end
function Frame:SetScript(script, handler)
    self._scriptWrites = (self._scriptWrites or 0) + 1
    self._scripts[script] = handler
end
function Frame:GetScript(script) return self._scripts[script] end
function Frame:RegisterEvent(event) self._events[event] = true end
function Frame:UnregisterEvent(event) self._events[event] = nil end
local function Noop() end
for _, name in ipairs({ "SetPoint", "ClearAllPoints", "EnableMouse", "SetClampedToScreen",
    "UnregisterAllEvents", "HookScript", "SetAlpha" }) do
    Frame[name] = Noop
end

-- One isolated client: its own globals, roster and MSUF namespace, with the real
-- Headers.lua (and the real SecureGroupHeaders.lua when given) loaded into it.
local function NewWorld(sghSource, conf, liveKind, mythic)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    local world = { env = env, conf = conf, roster = {}, combat = false, frames = {}, wraps = {} }
    env.InCombatLockdown = function() return world.combat end
    env.issecretvalue = function() return false end
    env.scrub = function(...) return ... end
    env.GetFrameHandle = function(frame) return frame end
    env.GetManagedEnvironment = function() return {} end
    env.CallRestrictedClosure = Noop
    env.CLASS_SORT_ORDER = { "WARRIOR", "PRIEST" }
    env.strsplit = function(separator, text)
        local out = {}
        for piece in (text .. separator):gmatch("(.-)" .. separator:gsub("%p", "%%%0")) do out[#out + 1] = piece end
        return unpack(out)
    end
    local function NewFrame(name, parent)
        local frame = setmetatable({ _attr = {}, _events = {}, _scripts = {}, _children = {}, _env = env, _shown = false,
            _name = name, _parent = parent, _w = 0, _h = 0 }, Frame)
        world.frames[#world.frames + 1] = frame
        if parent then parent._children[#parent._children + 1] = frame end
        if name then env[name] = frame end
        return frame
    end
    -- Restricted prebody execution and retained original script only. No fake
    -- "tainted" flag: a real WoW combat/taint test remains separate evidence.
    env.SecureHandlerWrapScript = function(frame, script, owner, prebody, postbody)
        Check(not world.combat and script == "OnShow" and postbody == nil, "unexpected secure wrapper")
        local original = frame:GetScript(script)
        local pre = assert(loadstring(prebody, "=SecureHandlerWrapScript.OnShow"))
        -- RestrictedFrames.lua only exposes public attributes to wrapped scripts.
        local function Handle(widget)
            return { GetAttribute = function(_, name)
                if type(name) == "string" and not name:match("^_") then return widget:GetAttribute(name) end
            end }
        end
        setfenv(pre, { self = Handle(frame), control = Handle(owner) })
        local wrapper = function(self, ...)
            if pre() == false then return end
            if original then return original(self, ...) end
        end
        frame._scripts[script] = wrapper
        world.wraps[frame] = { original = original, wrapper = wrapper, owner = owner }
    end
    env.CreateFrame = function(frameType, name, parent, template)
        local frame = NewFrame(name, parent)
        if template == "SecureGroupHeaderTemplate" and sghSource then
            frame._nativeHeader = true
            env.SecureGroupHeader_OnLoad(frame)
            frame:SetScript("OnShow", env.SecureGroupHeader_Update)
            frame:SetScript("OnEvent", env.SecureGroupHeader_OnEvent)
        end
        if frameType == "Button" then frame._w, frame._h = 80, 32 end
        return frame
    end
    env.UIParent = NewFrame("UIParent")
    env.UIParent._shown = true

    local roster = world.roster
    env.GetNumGroupMembers = function() return #roster end
    env.GetNumSubgroupMembers = function() return 4 end
    env.IsInRaid = function() return true end
    env.IsInGroup = function() return true end
    env.GetRaidRosterInfo = function(index)
        local member = roster[index]
        if not member then return nil end
        return member.name, 0, member.group, 80, "Warrior", member.class, "zone", true, false, nil, nil, member.role
    end
    env.UnitExists = function() return true end
    env.UnitName = function(unit) return unit end
    env.UnitClass = function() return "Warrior", "WARRIOR" end
    env.UnitGroupRolesAssigned = function(unit)
        local member = roster[tonumber(unit:match("%d+") or 0)]
        return member and member.role or "NONE"
    end
    env.GetPartyAssignment = function() return false end
    env.UnitGUID = function(unit) return unit end

    local MSUF = {
        Client = { IsClassic = false, Family = "Mainline" },
        Secrets = { UnitMissing = function() return false end },
        Lifecycle = { SystemOff = function() return false end },
    }
    local GF = {
        GetLiveGroupKind = function() return liveKind end,
        GetLiveRaidKind = function() return liveKind end,
        IsMythicRaidContext = function() return mythic == true end,
        GRID_POSITION_MODES = {},
        -- This fixture supplies the scope directly; no SavedVariables need repair.
        EnsureDB = Noop,
        GetConf = function() return conf end,
    }
    -- Runtime is deliberately absent in this native-header component fixture.
    -- Its defer provider records only the input the real Runtime consumes.
    GF.DeferGroupRuntime = function(reason, kind)
        Check(reason == "setup" or (reason == "roster" and kind == "raid"), "unexpected native defer input")
        GF._pendingGroupRuntime = true
        local reasons = GF._pendingGroupRuntimeReasons or {}
        GF._pendingGroupRuntimeReasons = reasons
        reasons[reason] = true
        kind = kind or false
        local current = GF._pendingGroupRuntimeKind
        if current == nil then GF._pendingGroupRuntimeKind = kind
        elseif current ~= kind then GF._pendingGroupRuntimeKind = false end
        GF._deferCalls = (GF._deferCalls or 0) + 1
    end
    MSUF.GF = GF
    local function UnexpectedVisualApply()
        error("native-header fixture does not own MSUF visual frames", 2)
    end
    MSUF.UF = {
        IsUnitToken = function(unit) return type(unit) == "string" and unit ~= "" end,
        AttachFrame = UnexpectedVisualApply,
        ApplySpec = UnexpectedVisualApply,
    }
    -- The shipped Kernel API (export policy, registry, Require) in this client's globals.
    local RequireFixture = assert(loadfile(root .. "/tools/tests/require_fixture.lua"))()
    RequireFixture.InstallKernel(root, MSUF, env, loadfile)
    -- Headers binds the shipped player-unit identity helper from Kernel Util.
    RequireFixture.LoadShipped(root, "MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_Geometry.lua", MSUF, env)
    RequireFixture.LoadShipped(root, "MidnightSimpleUnitFrames/Kernel/MSUF_Util.lua", MSUF, env)
    MSUF.ExportPublic("MSUF_PixelLayoutRegion", function(region) return region end)
    MSUF.ExportPublic("MSUF_SetRoundLayoutToNearestPixel", Noop)
    -- The real shared anchor helpers (point fractions, on-screen clamp) the headers bind when they load.
    RequireFixture.LoadShipped(root, "MidnightSimpleUnitFrames/UnitFrames/Engine/MSUF_UF_Shared.lua", MSUF, env)
    -- Keep the shipped rebind transaction and its error/cleanup boundary.
    env.geterrorhandler = function() return function(message) error(message, 2) end end
    RequireFixture.LoadShipped(root, "MidnightSimpleUnitFrames/Kernel/MSUF_Boundary.lua", MSUF, env)
    -- The column and subgroup limits of a header, and the grid it is placed on.
    RequireFixture.LoadShipped(root, "MidnightSimpleUnitFrames/GroupFrames/MSUF_GroupFrames_DB_Geometry.lua", MSUF, env)
    RequireFixture.LoadShipped(root, "MidnightSimpleUnitFrames/UnitFrames/Engine/Group/MSUF_UF_Group_Adapter.lua", MSUF, env)
    -- Native buttons have no MSUF visual layer here. Its scan boundary only
    -- validates the requested header; native roster/layout assertions stay below.
    GF.ScanHeader = function(key, kind)
        Check(GF.headers[key] ~= nil and kind == liveKind, "unexpected native-header scan")
        return false, true
    end
    local function Defer(path)
        local file = assert(io.open(path, "rb"))
        RequireFixture.DeferRequired(MSUF, file:read("*a"), path, env)
        file:close()
    end

    if sghSource then
        local sgh = assert(loadstring(sghSource, "=SecureGroupHeaders.lua"))
        setfenv(sgh, env)
        sgh()
    end
    local CONTROLLER = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Group/MSUF_UF_Group_HeaderController.lua"
    Defer(CONTROLLER)
    local controller = assert(loadfile(CONTROLLER))
    setfenv(controller, env)
    controller("MidnightSimpleUnitFrames", MSUF)
    Defer(HEADERS)
    local headers = assert(loadfile(HEADERS))
    setfenv(headers, env)
    headers("MidnightSimpleUnitFrames", MSUF)
    world.GF = GF

    -- What OnShow / OnEvent(GROUP_ROSTER_UPDATE) run on a visible header.
    function world:Update(header)
        if not header:IsShown() then header:Show() end
        env.SecureGroupHeader_Update(header)
    end
    function world:Event(header, event, unit)
        -- Only roster changes use the absent Runtime event-frame input. Name
        -- changes reach the real shared observer through ordinary dispatch.
        if self.combat and event == "GROUP_ROSTER_UPDATE" then GF.DeferGroupRuntime("roster", "raid") end
        for _, frame in ipairs(self.frames) do
            local onEvent = frame:GetScript("OnEvent")
            if frame._events[event] and onEvent then onEvent(frame, event, unit) end
        end
    end
    -- Roster names with a shown frame on `header`.
    function world:Shown(header, out)
        out = out or {}
        for index = 1, 40 do
            local child = header:GetAttribute("child" .. index)
            if not child then break end
            local unit = child._shown and child:GetAttribute("unit")
            if unit then out[roster[tonumber(unit:match("%d+"))].name] = true end
        end
        return out
    end
    return world
end

local function Add(roster, name, group, role, class)
    roster[#roster + 1] = { name = name, group = group, role = role or "DAMAGER", class = class or "WARRIOR" }
end

local function Missing(world, shown)
    local missing = {}
    for _, member in ipairs(world.roster) do
        if not shown[member.name] then missing[#missing + 1] = member.name end
    end
    return table.concat(missing, " ")
end

------------------------------------------------------------------ 1. combat join
local function FlatConf(mode)
    return {
        enabled = true, width = 80, height = 32, spacing = 1, growth = "DOWN",
        unitsPerColumn = 5, maxColumns = 8, preserveRaidGroups = false,
        sortMode = mode, showPlayer = true,
    }
end

local function CombatJoin(label, sghSource, mode)
    local world = NewWorld(sghSource, FlatConf(mode), "raid", false)
    for index = 1, 10 do Add(world.roster, "Member" .. index, index <= 5 and 1 or 2) end
    local header = world.GF.SetupHeader("raid", "raid")
    Check(header ~= nil and header._msufRaidGroupIndex == nil, label .. ": no flat raid header")
    Check(header:GetAttribute("unitsPerColumn") == 5 and header:GetAttribute("maxColumns") == 8,
        label .. ": a ten-member raid wrote maxColumns=" .. tostring(header:GetAttribute("maxColumns"))
        .. " instead of the configured cap 8; Blizzard's in-combat relayout cannot grow past it")
    if sghSource then
        world:Update(header)
        local shown = world:Shown(header)
        Check(Missing(world, shown) == "", label .. ": out of combat, no frame for " .. Missing(world, shown))
    end

    local nativeEvent, nativeShow, scriptWrites = header:GetScript("OnEvent"), header:GetScript("OnShow"), header._scriptWrites
    if sghSource then
        world.GF.SetRaidRosterFrozen(true)
        Check(header._scriptWrites == scriptWrites and header:GetScript("OnEvent") == nativeEvent
            and header:GetScript("OnShow") == nativeShow, label .. ": freeze replaced a native header handler")
        Check(not header._events.UNIT_NAME_UPDATE and not header._events.GROUP_ROSTER_UPDATE,
            label .. ": native combat events remain registered")
    end
    -- Lockdown: native events must not birth, resize or reorder raid slots.
    world.combat = true
    Add(world.roster, "Joiner", 1, "HEALER", "PRIEST")
    Check(world.GF.SetupHeader("raid", "raid") == nil, label .. ": SetupHeader did not defer in combat")
    if sghSource then
        local width, height = header:GetWidth(), header:GetHeight()
        local units = {}
        for i = 1, 10 do units[i] = header:GetAttribute("child" .. i):GetAttribute("unit") end
        world:Event(header, "GROUP_ROSTER_UPDATE")
        world:Event(header, "UNIT_NAME_UPDATE", "raid1")
        Check(not header:GetAttribute("child11"), label .. ": combat join built a slot")
        Check(header:GetWidth() == width and header:GetHeight() == height, label .. ": combat resized header")
        for i = 1, 10 do
            Check(header:GetAttribute("child" .. i):GetAttribute("unit") == units[i], label .. ": combat reordered slots")
        end
    end
    world.combat = false
    if sghSource then
        world.GF.SetRaidRosterFrozen(false)
        world.GF.SetupHeader("raid", "raid")
        local shown = world:Shown(header)
        Check(Missing(world, shown) == "", label .. ": regen missed " .. Missing(world, shown))
        Check(header._scriptWrites == scriptWrites and header:GetScript("OnEvent") == nativeEvent
            and header:GetScript("OnShow") == nativeShow, label .. ": regen replaced a native header handler")
    end

    -- The configured cap still binds: two columns of five show ten of eleven.
    world.conf.maxColumns = 2
    world.GF.SetupHeader("raid", "raid")
    Check(header:GetAttribute("maxColumns") == 2, label .. ": the configured column cap was not written")
    if sghSource then
        world:Update(header)
        local count = 0
        for _ in pairs(world:Shown(header)) do count = count + 1 end
        Check(count == 10, label .. ": maxColumns=2 showed " .. count .. " frames instead of 10")
    end
end

------------------------------------------------------------------ 2. mythic bench
local function MythicConf(maxColumns)
    return {
        enabled = true, width = 80, height = 32, spacing = 1, growth = "DOWN", groupGrowth = "RIGHT",
        unitsPerColumn = 5, maxColumns = maxColumns, preserveRaidGroups = true,
        sortMode = "ROLE", sortRolesAcrossRaid = true, roleOrder = "TANK,HEALER,DAMAGER",
        hideMythicGroupsFiveToEight = true, showPlayer = true,
    }
end

-- 20 active raiders in subgroups 1-4, five bench members in subgroup 5.
local function MythicRoster(roster)
    Add(roster, "TankA", 1, "TANK"); Add(roster, "TankB", 1, "TANK"); Add(roster, "HealA", 1, "HEALER")
    Add(roster, "Dps01", 1); Add(roster, "Dps02", 1)
    Add(roster, "HealB", 2, "HEALER"); for i = 3, 6 do Add(roster, ("Dps%02d"):format(i), 2) end
    Add(roster, "HealC", 3, "HEALER"); for i = 7, 10 do Add(roster, ("Dps%02d"):format(i), 3) end
    Add(roster, "HealD", 4, "HEALER"); for i = 11, 14 do Add(roster, ("Dps%02d"):format(i), 4) end
    Add(roster, "BenchTank", 5, "TANK"); Add(roster, "BenchHeal", 5, "HEALER")
    Add(roster, "BenchDps1", 5); Add(roster, "BenchDps2", 5); Add(roster, "BenchDps3", 5)
end

-- Names listed by, and (with the real header) shown in, the allowed blocks.
local function RoleFill(world)
    world.GF.SetupHeader("raid", "mythicraid")
    local listed, shown = {}, {}
    for groupIndex = 1, 8 do
        local header = world.GF.raidGroupHeaders[groupIndex]
        if header and header._msufPreservedGroupAllowed == true then
            Check(header:GetAttribute("sortMethod") == "NAMELIST", "block " .. groupIndex .. " is not a role-fill name list")
            for name in tostring(header:GetAttribute("nameList") or ""):gmatch("[^,]+") do listed[name] = true end
            if world.env.SecureGroupHeader_Update then
                world:Update(header)
                world:Shown(header, shown)
            end
        end
    end
    return listed, shown
end

local function BenchAndMissing(world, names)
    local bench, missing = {}, {}
    for _, member in ipairs(world.roster) do
        if member.group > 4 and names[member.name] then bench[#bench + 1] = member.name end
        if member.group <= 4 and not names[member.name] then missing[#missing + 1] = member.name end
    end
    return table.concat(bench, " "), table.concat(missing, " ")
end

local function MythicBench(label, sghSource)
    local world = NewWorld(sghSource, MythicConf(8), "mythicraid", true)
    MythicRoster(world.roster)
    local listed, shown = RoleFill(world)
    local bench, missing = BenchAndMissing(world, listed)
    Check(bench == "", label .. ": Hide groups 5-8 listed bench members " .. bench)
    Check(missing == "", label .. ": active raiders missing from the role fill: " .. missing)
    if sghSource then
        bench, missing = BenchAndMissing(world, shown)
        Check(bench == "" and missing == "", label .. ": real header shows bench [" .. bench
            .. "], hides active [" .. missing .. "]")
    end

    -- The role fill still ignores the block cap: outside Mythic, four blocks
    -- take raiders of every subgroup in role order (the tanks of subgroup 5 first).
    world = NewWorld(sghSource, MythicConf(4), "raid", false)
    MythicRoster(world.roster)
    listed = RoleFill(world)
    Check(listed.BenchTank and listed.BenchHeal, label .. ": the raid-wide role fill lost subgroup 5 outside Mythic")
    local count = 0
    for _ in pairs(listed) do count = count + 1 end
    Check(count == 20, label .. ": four blocks of five listed " .. count .. " names")
end

local function PreservedCombat(label, sghSource, mode)
    if not sghSource then return end
    local conf = FlatConf(mode)
    conf.preserveRaidGroups, conf.sortClassPriority = true, true
    local world = NewWorld(sghSource, conf, "raid", false)
    for i = 1, 10 do Add(world.roster, "Member" .. i, math.ceil(i / 5)) end
    world.GF.SetupHeader("raid", "raid")
    local before = {}
    world.GF.ForEachHeader("raid", function(header)
        world:Update(header)
        local state = { width = header:GetWidth(), height = header:GetHeight(), units = {} }
        for i = 1, 5 do
            local child = header:GetAttribute("child" .. i)
            state.units[i] = child and child:GetAttribute("unit") or false
        end
        before[header] = state
    end)
    world.GF.SetRaidRosterFrozen(true)
    world.combat = true
    table.remove(world.roster, 1)
    Add(world.roster, "Joiner", 3, "HEALER", "PRIEST")
    for header, state in pairs(before) do
        world:Event(header, "GROUP_ROSTER_UPDATE")
        world:Event(header, "UNIT_NAME_UPDATE", "raid1")
        header:SetAttribute("_freezeProbe", true)
        local onShow = header:GetScript("OnShow")
        if onShow then onShow(header) end
        Check(header:GetWidth() == state.width and header:GetHeight() == state.height, label .. ": block resized")
        for i = 1, 5 do
            local child = header:GetAttribute("child" .. i)
            Check((child and child:GetAttribute("unit") or false) == state.units[i], label .. ": block compacted")
        end
    end
    world.combat = false
    world.GF.SetRaidRosterFrozen(false)
    world.GF.SetupHeader("raid", "raid")
    local shown = {}
    world.GF.ForEachHeader("raid", function(header) world:Shown(header, shown) end)
    Check(Missing(world, shown) == "", label .. ": regen missed " .. Missing(world, shown))
end

-- The real native NAME sorter must catch up on a name-only event without
-- a roster/count/configuration change or an extra manual native update.
local function NameOnlyCombat(label, sghSource)
    if not sghSource then return end
    local world = NewWorld(sghSource, FlatConf("NAME"), "raid", false)
    Add(world.roster, "Alpha", 1)
    Add(world.roster, "Beta", 1)
    Add(world.roster, "Gamma", 1)
    local header = world.GF.SetupHeader("raid", "raid")
    world:Update(header)
    Check(header:GetAttribute("child1"):GetAttribute("unit") == "raid1", label .. ": initial native name order wrong")
    world.GF.SetRaidRosterFrozen(true)
    world.combat = true
    world:Event(header, "UNIT_NAME_UPDATE", "nameplate1")
    Check(not world.GF._pendingGroupRuntime, label .. ": unrelated name event deferred raid work")
    world.roster[1].name = "Zulu"
    for _ = 1, 20 do world:Event(header, "UNIT_NAME_UPDATE", "raid1") end
    Check(world.GF._deferCalls == 1, label .. ": repeated name events did not coalesce")
    Check(world.GF._pendingGroupRuntime, label .. ": name-only update not marked deferred")
    Check(header:GetAttribute("child1"):GetAttribute("unit") == "raid1", label .. ": combat name update changed slots")
    world.combat = false
    world.GF.SetRaidRosterFrozen(false)
    Check(header:GetAttribute("child1"):GetAttribute("unit") == "raid2", label .. ": regen missed native name-only sort")
    Check(Missing(world, world:Shown(header)) == "", label .. ": name-only update lost membership")
end

-- Frame visibility includes ancestors. A hidden native header can miss an
-- OOC roster update, then receive ancestor OnShow while its layout is frozen.
local function HiddenParentCombat(label, sghSource)
    if not sghSource then return end
    local world = NewWorld(sghSource, FlatConf("INDEX"), "raid", false)
    for i = 1, 3 do Add(world.roster, "Member" .. i, 1) end
    local header = world.GF.SetupHeader("raid", "raid")
    world:Update(header)
    Check(header:GetAttribute("child3"):GetAttribute("unit") == "raid3", label .. ": initial roster incomplete")
    world.env.UIParent:Hide()
    Add(world.roster, "Member4", 1)
    world:Event(header, "GROUP_ROSTER_UPDATE")
    world.GF.SetupHeader("raid", "raid")
    Check(not header:GetAttribute("child4"), label .. ": hidden header unexpectedly caught up")
    world.GF.SetRaidRosterFrozen(true)
    world.combat = true
    world.env.UIParent:Show()
    Check(not header:GetAttribute("child4"), label .. ": parent OnShow bypassed combat freeze")
    world.combat = false
    world.GF.SetRaidRosterFrozen(false)
    local child = header:GetAttribute("child4")
    Check(child and child:GetAttribute("unit") == "raid4", label .. ": regen missed hidden OOC change")
    Check(not header._msufRaidRosterHiddenAtFreeze and not world.GF._raidRosterCombatActive,
        label .. ": resumed header retained combat lifecycle state")
end

-- A pooled header returns with fewer members. Under a hidden parent its Show lays out nothing, so the anchor must
-- not take the size of the old roster.
local function PooledReturn(label, sghSource)
    if not sghSource then return end
    for _, hidden in ipairs({ false, true }) do
        local world = NewWorld(sghSource, FlatConf("INDEX"), "raid", false)
        for i = 1, 5 do Add(world.roster, "Member" .. i, 1) end
        local header = world.GF.SetupHeader("raid", "raid")
        world.GF.ShowHeaders("raid")
        local anchor = world.GF.anchors.raid
        local full = header:GetHeight()
        Check(anchor:GetHeight() == full, label .. ": five members do not fit the anchor")
        world.GF.RetireHeader("raid")
        if hidden then world.env.UIParent:Hide() end
        world.roster[5], world.roster[4] = nil, nil
        Check(world.GF.SetupHeader("raid", "raid") == header, label .. ": the pooled header was not reused")
        world.GF.ShowHeaders("raid")
        if hidden then
            Check(header:IsShown() and not header:IsVisible() and header:GetHeight() == full,
                label .. ": the hidden header laid out early")
            world.env.UIParent:Show()
        end
        Check(header:GetHeight() < full and Missing(world, world:Shown(header)) == "", label .. ": three members not laid out")
        Check(anchor:GetHeight() == header:GetHeight(), label .. ": anchor " .. anchor:GetHeight() .. " around a "
            .. header:GetHeight() .. " header, hidden parent " .. tostring(hidden))
    end
end

------------------------------------------------------------------ run
local runs = MirrorPresent() and ReadBranches() or { { label = "attributes only (no Blizzard UI mirror)" } }
for _, run in ipairs(runs) do
    for _, mode in ipairs({ "INDEX", "GROUP", "ROLE", "GROUP_ROLE", "NAME" }) do
        CombatJoin(run.label .. " " .. mode, run.source, mode)
        PreservedCombat(run.label .. " preserved " .. mode, run.source, mode)
    end
    MythicBench(run.label .. " mythic", run.source)
    NameOnlyCombat(run.label .. " name-only", run.source)
    HiddenParentCombat(run.label .. " parent-show", run.source)
    PooledReturn(run.label .. " pooled return", run.source)
end
print(("group_raid_header_blizzard_smoke: ok (%s)"):format(#runs > 1 and (#runs .. " Blizzard branches") or runs[1].label))
