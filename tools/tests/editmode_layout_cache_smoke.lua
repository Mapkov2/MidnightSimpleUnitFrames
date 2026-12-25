-- Real cache/save/event owners, isolated from movers and their native frames.
local root = assert(arg[1]):gsub("\\", "/")
local measure = arg[2] == "measure"
local w = dofile(root .. "/tools/tests/client_world.lua").New(root, "Mainline")
local env, reads, now, active, saves = w.env, 0, 0, 3, 0
local nativeX
local source = assert(io.open(root .. "/MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_Blizzard.lua", "rb"))
local text = source:read("*a"):gsub("\r\n", "\n")
source:close()
local first = assert(text:find("local cachedLayoutInfo", 1, true))
local last = assert(text:find("local function ActiveLayout()", first, true))
env.GetTime = function() return now end
env.InCombat = function() return false end
local api = {}
function api.GetLayouts()
    reads = reads + 1
    local info = { activeLayout = active, layouts = {} }
    for i = 1, 5 do
        local layout = { systems = {} }
        info.layouts[i] = layout
        for j = 1, 100 do layout.systems[j] = { system = j, anchorInfo = { offsetX = nativeX or j, offsetY = i } } end
    end
    return info
end
function api.SaveLayouts(info) saves = saves + 1 end
env.Blizzard = function() return api end
env.EditModeManagerFrame = { layoutInfo = { activeLayout = active, layouts = { "preset1", "preset2" } } }
local activeEnd = assert(text:find("local function SystemEntry(", last, true))
local sessionStart = assert(text:find("local function SessionChanged(enabled)", 1, true))
local sessionEnd = assert(text:find("local Add =", sessionStart, true))
env.Enabled = function() return true end
env.EditModeRuleBlocked = function() return false end
env.OfferReload = function() end
env.SystemFrame = function() end
env.systemEnum = {}
env.PresetCount = function() return 2 end
env.SetLayoutEventsEnabled = function() end
local captures = 0
local controller = { State = { After = function() captures = captures + 1 end } }
env.MSUF = { Require = function() return controller end }
local chunk = assert(loadstring(text:sub(first, activeEnd - 1) .. text:sub(sessionStart, sessionEnd - 1)
    .. "\nreturn LayoutInfo, ValidateLayoutCache, OnLayoutsUpdated, SaveLayouts, InvalidateLayoutCache, SessionChanged"))
setfenv(chunk, env)
local Info, Validate, Updated, Save, Invalidate, Session = chunk()
local original = assert(Info())
reads = 0
Session(true)
print("A2 cached layout session-entry reads=" .. reads)
assert(reads == 1, "session entry must recover from a lost own-save echo")
original = Info()
for pass = 1, 2 do
reads = 0
collectgarbage("collect")
collectgarbage("stop")
local kb, vm = collectgarbage("count"), 0
debug.sethook(function() vm = vm + 1 end, "", 1)
for i = 1, 18 do Validate() assert(Info() == original) end
debug.sethook()
local delta = collectgarbage("count") - kb
collectgarbage("restart")
print(string.format("A2 layout-validation x18 vm=%d kb=%.3f native=%d", vm, delta, reads))
if not measure then assert(reads == 0, "unchanged layouts fetched native tables again") end
end
active = 4
env.EditModeManagerFrame.layoutInfo.activeLayout = active
Validate()
assert(Info().activeLayout == 4 and Info() ~= original, "silent layout switch was missed")
original = Info()
assert(Save(api, original) and saves == 1)
original.layouts[2].systems[1].anchorInfo.offsetX = 888
active = 3 -- the native read is one behind until the save echo
env.EditModeManagerFrame.layoutInfo.activeLayout = 3
local before = reads
Validate()
assert(Info() == original and reads == before, "own save lost the in-flight table")
active = 4
env.EditModeManagerFrame.layoutInfo.activeLayout = 4
Updated(nil, "EDIT_MODE_LAYOUTS_UPDATED")
assert(Info() == original and Info().layouts[2].systems[1].anchorInfo.offsetX == 888)
assert(captures == 0, "an own save echo asked for a new Undo baseline")
Updated(nil, "EDIT_MODE_LAYOUTS_UPDATED")
assert(Info() ~= original, "foreign save failed to invalidate")
assert(captures == 1, "a foreign layout change left Undo without its baseline")
original = Info()
assert(Save(api, original))
nativeX = 9
Updated(nil, "EDIT_MODE_LAYOUTS_UPDATED") -- a foreign update consumed the stale own-save token
assert(Info() == original)
Session(true)
assert(Info().layouts[1].systems[1].anchorInfo.offsetX == 9, "entry retained a same-index foreign layout")
env.EditModeManagerFrame = nil
active = 5
Validate()
assert(Info().activeLayout == 5, "missing manager fallback lost active layout")
Invalidate()
assert(Info().activeLayout == 5)
-- Outside a session no layout event is watched: one frame reads one table, a later frame
-- fetches again, and only an unanswered own save keeps its in-flight table.
env.sessionActive = false
reads, now = 0, now + 1
local outside = Info()
assert(Info() == outside and reads == 1, "one frame read two layout tables")
now = now + 1
outside = Info()
assert(reads == 2, "a later frame reused an unwatched cache")
assert(Save(api, outside))
now = now + 1
assert(Info() == outside and reads == 2, "an unanswered own save lost its in-flight table")
now = now + 5
assert(Info() ~= outside and reads == 3, "an expired own save kept an unwatched cache")
env.sessionActive = true

-- Drive the real staged commit in a layout with two imported systems. Reload
-- is protected even outside combat, and the staged rows must survive a save error.
local copyStart = assert(text:find("local function CopyTable(", 1, true))
local copyEnd = assert(text:find("\nend", copyStart, true)) + 3
local commitStart = assert(text:find("local ONE_SAVE, saveResult", 1, true))
local commitEnd = assert(text:find("local function OfferReload(", commitStart, true))
local commitChunk = assert(loadstring(text:sub(copyStart, copyEnd) .. "\n" .. text:sub(commitStart, commitEnd - 1)
    .. "\nreturn CommitStaged"))
local staged = { { [1] = 8 }, { [2] = 9 } }
local stageRoot = { ["Imported layout"] = { bags = staged[1], micromenu = staged[2] } }
local entries = { { settings = {} }, { settings = {} } }
local combat, saveError, stagedSaves, snapshots, reported = false, false, 0, 0, 0
local saveCallback
env.STAGED_KEYS = { [1] = "bags", [2] = "micromenu" }
env.StagedRows = function(id)
    local layout = stageRoot["Imported layout"]
    local key = env.STAGED_KEYS[id]
    return layout and layout[key], layout, key, stageRoot, "Imported layout"
end
env.SystemEntry = function(id) return entries[id] end
env.ActiveLayout = function() return original, { layoutName = "Imported layout" } end
env.ValidateLayoutCache = function() end
env.InCombat = function() return combat end
env.ApplySettingsTo = function(entry, rows)
    for key, value in pairs(rows) do entry.settings[key] = value end
end
env.SaveLayouts = function()
    assert(next(staged[1]) and next(staged[2]), "staged settings were discarded before save")
    if saveError then error("native save failed") end
    stagedSaves = stagedSaves + 1
    if saveCallback then saveCallback() end
    return true
end
env.StoreSnapshot = function() snapshots = snapshots + 1 end
env.ReloadUI = function() error("protected reload called from staged commit") end
env.geterrorhandler = function() return function(message)
    assert(message:find("native save failed", 1, true))
    reported = reported + 1
end end
env.MSUF = {}
local boundary = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_Boundary.lua"))
setfenv(boundary, env)
env.MSUF.ExportPublic = function() end
boundary("MSUF", env.MSUF)
-- The client's secureexecuterange ends a raising pair in its own turn and hands it to the error handler.
-- Structural stand-in: while saveError is set the save pair is cut where the native save would raise.
env.MSUF.RunEach = function(list, fn, ...)
    for key, value in next, list do
        if saveError then env.geterrorhandler()("native save failed") else fn(key, value, ...) end
    end
end
setfenv(commitChunk, env)
local commit = commitChunk()
local target = "Imported layout"
combat = true
assert(not commit(target) and stagedSaves == 0 and snapshots == 0)
combat = false
assert(not commit("Other layout") and not next(entries[1].settings) and stagedSaves == 0)
local second = entries[2]
entries[2] = nil
assert(not commit(target) and not next(entries[1].settings) and stagedSaves == 0)
entries[2] = second
saveError = true
assert(not commit(target) and reported == 1 and staged[1][1] == 8 and staged[2][2] == 9 and snapshots == 0)
assert(not next(entries[1].settings) and not next(entries[2].settings), "failed save leaked into the cached layout")
saveError = false
assert(commit(target) and stagedSaves == 1 and snapshots == 2)
assert(entries[1].settings[1] == 8 and entries[2].settings[2] == 9)
assert(not next(staged[1]) and not next(staged[2]))
assert(not next(stageRoot), "committed layout left an empty staged entry")
assert(commit(target) and stagedSaves == 1 and snapshots == 2, "empty retry saved the layout twice")

staged[1][1], staged[1][3], staged[2][2] = 20, 21, 22
stageRoot[target] = { bags = staged[1], micromenu = staged[2] }
local imported = { [1] = { [1] = "20" } }
saveError = true
assert(not commit(target, imported) and entries[1].settings[1] == 8 and staged[1][1] == 20)
assert(stagedSaves == 1 and reported == 2 and snapshots == 2)
saveError = false
saveCallback = function()
    staged[1][1] = 23
end
assert(commit(target, imported) and stagedSaves == 2 and snapshots == 3)
assert(entries[1].settings[1] == 20 and entries[1].settings[3] == nil and entries[2].settings[2] == 9,
    "import persisted an unrelated pending setting")
assert(staged[1][1] == 23 and staged[1][3] == 21 and staged[2][2] == 22,
    "import discarded an unrelated or reentrant pending setting")
saveCallback = nil
assert(commit(target, imported) and stagedSaves == 2, "obsolete import retried with a newer staged value")
assert(commit(target) and stagedSaves == 3 and snapshots == 5 and not next(stageRoot),
    "unrelated staged settings stopped being independently committable")
-- A synchronous API import can request native layout apply during combat.
-- The deferred callback must keep import mode and stay bound to that profile.
local applyStart = assert(text:find("local snapshotRetry,", 1, true))
local applyEnd = assert(text:find("local function UIPanel(", applyStart, true))
local applyChunk = assert(loadstring(text:sub(applyStart, applyEnd - 1) .. "\nreturn ApplyProfileSnapshot"))
local nativeEntry = { system = 1, anchorInfo = {}, settings = {} }
local layout = { layoutName = target, systems = { nativeEntry } }
local settings = { [4] = 24 }
local general = { blizzardEditModeSnapshot = { bags = { point = "CENTER", settings = settings } } }
local profile = {}
local eventFrame, importCommits, importSaves = nil, 0, 0
env.SNAPSHOT_KEYS, env.IS_FOREVER = { [1] = "bags" }, false
env.General = function() return general end
env.OwnSaveInFlight = function() return true end
env.ActiveLayout = function() return original, layout end
env.SplitStaged = function(_, _, values) assert(values == settings) end
env.SaveLayouts = function() importSaves = importSaves + 1 return true end
env.ApplyAnchorVisual = function() end
env.ApplyVisual = function() end
env.CommitStaged = function(name, scope)
    assert(not combat and name == target and scope[1] == settings)
    importCommits = importCommits + 1
    return true
end
env.MSUF.ProfileRuntime = {
    Identity = function() return profile end,
    IsCurrentIdentity = function(identity) return identity == profile end,
}
env.CreateFrame = function()
    eventFrame = {
        SetScript = function(self, _, handler) self.fire = handler end,
        RegisterEvent = function(self, event) self.event = event end,
        UnregisterAllEvents = function(self) self.event = nil end,
    }
    return eventFrame
end
setfenv(applyChunk, env)
local applySnapshot = applyChunk()
combat = true
assert(not applySnapshot(true) and eventFrame.event == "PLAYER_REGEN_ENABLED")
assert(importSaves == 0 and importCommits == 0)
combat = false
eventFrame:fire()
assert(importSaves == 1 and importCommits == 1 and not eventFrame.event, "combat retry lost import mode")
combat = true
assert(not applySnapshot(true))
profile = {}
combat = false
eventFrame:fire()
assert(importSaves == 1 and importCommits == 1, "combat retry applied to a changed profile")
combat = true
assert(not applySnapshot())
combat = false
eventFrame:fire()
assert(importSaves == 2 and importCommits == 1, "restore retried as an import")
-- The alert itself stays hidden. Only the Suite sample participates in Edit
-- Mode, while the Blizzard layout round-trips the actual alert's anchor.
local function CheckAlert(forever)
    local system = { Minimap = 1, ChatFrame = 2, MicroMenu = 3, LossOfControl = 4, HudTooltip = 5 }
    local anchor = { point = "CENTER", relativeTo = "UIParent", relativePoint = "CENTER", offsetX = 12, offsetY = -7 }
    local row = { system = system.LossOfControl, anchorInfo = anchor, settings = { { setting = 0, value = 5 } } }
    local info = { activeLayout = 3, layouts = { { systems = { row } } } }
    local alert, session, locked, supplied, shown, writes = nil, nil, false, nil, false, 0
    local native = { ClearAllPoints = function() end, GetScale = function(self) return self.scale or 1 end,
        SetScale = function(self, scale) self.scale = scale end,
        SetPoint = function(self, point, relative, opposite, x, y) self.x, self.y = x, y end }
    local sample = { Show = function() shown = true end, Hide = function() shown = false end, IsShown = function() return shown end }
    local general = { blizzardEditModeSnapshot = {} }
    local external = {
        CreateElementRegistrar = function()
            return function(element)
                if element.id == "lossOfControl" then alert = element end
                return true
            end
        end,
        CreateEnabledSetter = function() return function() end end,
        ActivateAtLogin = function(enabled, activate) assert(enabled() and activate()) end,
    }
    local providers = {
        MSUF_EM2 = { ExternalProviders = external },
        MSUF_EditModeAPI = { RegisterSessionListener = function(_, fn) session = fn end, RefreshOwner = function() end },
        MSUF_GetGeneralDB = function() return general end,
        MSUF_Tooltip_IsBlizzardControlled = function() return true end,
    }
    local host = { Client = { IsForever = forever, IsGameRuleActive = function() return false end,
        SupportsEvent = function() return false end }, Require = function(key) return assert(providers[key], key) end,
        ExportPublic = function(key, fn) providers[key] = fn end }
    local globals = setmetatable({
        Enum = { EditModeSystem = system, EditModeLossOfControlSetting = { Size = 0 } },
        UIParent = {}, LossOfControlFrame = native,
        InCombatLockdown = function() return locked end, GetTime = function() return 10 end,
        C_EditMode = { GetLayouts = function() return info end,
            SaveLayouts = function(value) assert(value == info) writes = writes + 1 end },
    }, { __index = _G })
    globals._G = globals
    local link = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_SuiteLink.lua"))
    setfenv(link, globals)("MidnightSimpleUnitFrames", host)
    setfenv(assert(loadstring(text)), globals)("MidnightSimpleUnitFrames", host)
    assert(alert and not alert.isEnabled() and not alert.captureState())
    globals.MSUFSuite = { API = { version = 1 } }
    assert(not alert.isEnabled(), "older Suite exposed the native alert")
    globals.MSUFSuite.API.GetLossOfControlPreview = function() return supplied end
    session(true)
    assert(not alert.isEnabled() and not shown)
    supplied = sample
    assert(alert.isEnabled() and shown, "enabling the skin during a session lost the mover")
    supplied = nil
    sample:Hide()
    assert(not alert.isEnabled() and not shown)
    supplied = sample
    assert(alert.isEnabled() and shown, "toggling the skin did not restore the mover")
    session(false)
    local start = assert(alert.captureState())
    session(true)
    assert(shown and alert.isEnabled() and alert.getFrame() == sample and start.x == 12 and start.y == -7)
    local drag = { state = start, phase = "preview", deltaX = 65, deltaY = -33 }
    assert(alert.movePosition(drag) and writes == 0 and native.x == 77 and native.y == -40 and anchor.offsetX == 12)
    drag.phase, locked = "commit", true
    assert(not alert.movePosition(drag) and writes == 0)
    locked = false
    assert(alert.movePosition(drag) and writes == 1 and anchor.offsetX == 77 and anchor.offsetY == -40)
    assert(alert.restoreState(start) and writes == 2 and native.x == 12 and anchor.offsetY == -7)
    session(false)
    assert(not shown and not native.Show)
    for _, setting in ipairs({ 15, 0 }) do
        local state = assert(general.blizzardEditModeSnapshot.lossOfControl)
        assert(state.x == 12 and state.y == -7 and (state.forever == true) == forever)
        state.settings[0] = setting
        assert(providers.MSUF_BlizzardEditMode_ApplyProfileSnapshot())
        assert(native.scale == (setting == 15 and 2 or .5))
        assert(native.x * native.scale == 12 and native.y * native.scale == -7, "import moved the scaled alert")
    end
    supplied = nil
    assert(not alert.isEnabled() and not alert.captureState())
    -- Blizzard's editor can open over a running session and then shows the tooltip box itself.
    local box, blizzard, checked = false, false, true
    globals.Enum.EditModeAccountSetting = { ShowHudTooltip = 7 }
    globals.EditModeManagerFrame = {
        registeredSystemFrames = { { system = system.HudTooltip, IsShown = function() return box end,
            Show = function() box = true end, Hide = function() box = false end } },
        IsEditModeActive = function() return blizzard end,
        GetAccountSettingValueBool = function(_, setting) return setting == 7 and checked end,
    }
    session(true)
    assert(box, "the session did not show the tooltip box")
    session(false)
    assert(not box, "the session left its tooltip box behind")
    session(true)
    blizzard = true
    session(false)
    assert(box, "closing MSUF hid the box Blizzard's open editor shows")
    session(true)
    session(false)
    assert(box, "a session hid a box it did not show")
    box, checked = false, false
    session(true)
    assert(box)
    session(false)
    assert(not box, "an unchecked box stayed behind")
end
CheckAlert(false)
CheckAlert(true)
-- Blizzard's own layout list stays reachable during the MSUF session. Undo and
-- Discard belong to the layout the edit was made in: they never write another one.
local function CheckLayoutSwitch(flavor)
    local World = dofile(root .. "/tools/tests/client_world.lua")
    local NamespaceView = dofile(root .. "/tools/tests/namespace_view.lua")
    local world = World.New(root, flavor)
    local env, ns = NamespaceView(world), world.core
    for _, name in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets",
        "SetMaxLetters", "ClearFocus", "SetCursorPosition", "HighlightText", "SetAutoFocus" }) do
        world.widgets.Methods[name] = function() end
    end
    world.widgets.Methods.HasFocus = function() return false end
    local function Copy(value)
        if type(value) ~= "table" then return value end
        local result = {}
        for key, child in pairs(value) do result[key] = Copy(child) end
        return result
    end
    local function Layout(name, x, size)
        return { layoutName = name, layoutType = 1, systems = { { system = 2, settings = { { setting = 2, value = size } },
            anchorInfo = { point = "TOPRIGHT", relativeTo = "UIParent", relativePoint = "TOPRIGHT", offsetX = x, offsetY = 0 } } } }
    end
    local server, writes, echo = { activeLayout = 4, layouts = { Layout("Mine", 0, 5), Layout("Other", -212, 9) } }, 0, nil
    env.Enum = setmetatable({ EditModeSystem = { Minimap = 2, ChatFrame = 4, MicroMenu = 13 },
        EditModePresetLayoutsMeta = { NumValues = 3 },
        EditModeMinimapSetting = { HeaderUnderneath = 0, RotateMinimap = 1, Size = 2 } }, { __index = env.Enum })
    env.C_EditMode = {
        GetLayouts = function() return Copy(server) end,
        SaveLayouts = function(info)
            writes = writes + 1
            server.layouts = Copy(info.layouts)
            echo()
        end,
        SetActiveLayout = function(index) server.activeLayout = index echo() end,
        IsValidLayoutName = function(name) return name ~= "Refused" end,
    }
    local function Styled(name, style)
        local layout = Layout(name, 0, 5)
        layout.interfaceStyle = style
        return layout
    end
    env.EditModePresetLayoutManager = { GetCopyOfPresetLayouts = function()
        return { Styled("Modern", 0), Styled("Classic", 0), Styled("Gamepad", 1) }
    end }
    local cluster = env.CreateFrame("Frame", "MinimapCluster", env.UIParent)
    cluster:SetSize(200, 200)
    cluster:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, 0)
    cluster.GetScale = function() return 1 end
    env.MinimapCluster = cluster
    local gameType = world.client.isForever and "camelot" or nil
    world:LoadGraph("MidnightSimpleUnitFrames", World.Graph(root, World.CoreTOC(world.client.tocSuffix or flavor), "enUS", gameType), ns)
    assert(world:FirstFailure() == nil, "layout switch core graph failed")
    env.MSUF_InitProfiles()
    ns.ApplyService.QueueFlush, ns.ApplyService.Flush = function() return true end, function() end
    env.MSUF_ForceReanchorAllUnitFrames_Once = function() end
    ns.UF.Apply = function() return true end
    local em, key, warnings = env.MSUF_EM2, "external:msuf.blizzard:minimap", 0
    local external, chat = em.ExternalElements, ns.Chat
    ns.Chat = function(kind, ...)
        if kind == "warn" then warnings = warnings + 1 return end
        return chat(kind, ...)
    end
    if not external.GetRecord(key) then env.MSUF_BlizzardEditMode_SetEnabled(true) end
    assert(external.GetRecord(key), "no minimap element")
    -- Only the minimap has a layout row here.
    ns.EditModeAPI.UnregisterElement("MSUF.Blizzard", "chat")
    ns.EditModeAPI.UnregisterElement("MSUF.Blizzard", "micromenu")
    echo = function() world:FireEvent("EDIT_MODE_LAYOUTS_UPDATED") end
    local function Switch(index, event)
        server.activeLayout = index
        env.EditModeManagerFrame = { layoutInfo = { activeLayout = index } }
        if event then world:FireEvent(event, "player") else echo() end
    end
    local function X(index) return server.layouts[index].systems[1].anchorInfo.offsetX end
    local function Enter()
        writes, warnings = 0, 0
        assert(em.State.Enter("player") ~= false, "layout switch entry refused")
    end
    -- Nothing edited: Discard leaves the layout that was picked meanwhile alone and has nothing to report.
    Enter()
    Switch(5)
    em.State.CancelAll()
    assert(X(2) == -212 and server.layouts[2].systems[1].settings[1].value == 9 and writes == 0,
        flavor .. ": Discard wrote the entry layout into the active one: " .. X(2))
    assert(warnings == 0, "a layout switch alone was reported as a failed restore")
    -- Nothing edited: the map's rotation belongs to whoever set it (a Suite minimap turns the map itself).
    local turned = {}
    cluster.SetRotateMinimap = function(_, on) turned[#turned + 1] = on end
    server.layouts[1].systems[1].settings[2] = { setting = 1, value = 0 }
    Switch(4)
    Enter()
    em.State.CancelAll()
    assert(#turned == 0, flavor .. ": Discard set a rotation nobody changed")
    Enter()
    for _, control in ipairs(external.GetRecord(key).extraControls) do
        if control.id == "rotate" then assert(control.set(true) ~= false) end
    end
    assert(turned[#turned] == true, "the rotation toggle did nothing")
    em.State.CancelAll()
    assert(turned[#turned] == false, flavor .. ": Discard kept an edited rotation")
    -- An edit of the first layout is not undone in the second one, and is undone after the switch back.
    Switch(4)
    Enter()
    assert(external.Nudge(key, -37, 0) and X(1) == -37 and writes == 1)
    Switch(5)
    assert(not em.Undo.DoUndo() and X(2) == -212 and X(1) == -37 and writes == 1,
        flavor .. ": Undo crossed the layouts: " .. X(1) .. " / " .. X(2))
    -- A unit frame edit in between records no layout difference and stays undoable.
    local x = env.MSUF_DB.player.offsetX
    assert(ns.History.CaptureHistory("test", "test:player", function() env.MSUF_DB.player.offsetX = x + 3 return true end))
    assert(em.Undo.DoUndo() and env.MSUF_DB.player.offsetX == x and X(2) == -212 and writes == 1,
        flavor .. ": a frame edit was tied to the layout switch")
    Switch(4)
    assert(em.Undo.DoUndo() and X(1) == 0 and X(2) == -212, flavor .. ": Undo was lost after the switch back: " .. X(1))
    -- Discard restores the active layout's own edits, keeps the other one and says so.
    assert(external.Nudge(key, -37, 0) and X(1) == -37)
    Switch(5)
    assert(external.Nudge(key, 12, 0) and X(2) == -200)
    em.State.CancelAll()
    assert(X(2) == -212 and X(1) == -37 and warnings > 0,
        flavor .. ": Discard after edits in two layouts left " .. X(1) .. " / " .. X(2) .. ", warnings " .. warnings)
    Switch(4)
    Enter()
    assert(external.Nudge(key, 7, 0) and X(1) == -30)
    em.State.CancelAll()
    assert(X(1) == -37 and warnings == 0, "Discard in one layout failed")
    -- A specialization switches the layout without a layout event.
    Enter()
    Switch(5, "PLAYER_SPECIALIZATION_CHANGED")
    assert(external.Nudge(key, 12, 0) and X(2) == -200)
    em.State.CancelAll()
    assert(X(2) == -212 and X(1) == -37 and warnings == 0, flavor .. ": the first edit after a specialization change was kept: " .. X(2))
    -- A layout created from a preset during the session starts at the preset's places.
    Switch(1)
    Enter()
    assert(env.MSUF_BlizzardEditMode_EnsureLayout() and #server.layouts == 3 and server.activeLayout == 6)
    assert(external.Nudge(key, -9, 0) and X(3) == -9)
    em.State.CancelAll()
    assert(X(3) == 0 and X(2) == -212 and X(1) == -37, flavor .. ": Discard kept the first edit of a new layout: " .. X(3))
    -- The dialog takes the name as typed: 24 letters are up to 72 bytes in some scripts.
    local prefix = ("\231\149\140"):rep(8)
    local dialog
    local function Create(name, preset)
        Switch(preset or 1)
        writes = 0
        external.GetRecord(key).onSelect()
        for _, frame in ipairs(world.widgets.frames) do
            if frame.frameName == "MSUF_EM2_BlizzardLayoutDialog" then dialog = frame end
        end
        dialog._nameBox:SetText(name)
        dialog._nameBox:GetScript("OnEnterPressed")(dialog._nameBox)
    end
    server.layouts = { Layout(prefix, 0, 5) }
    Enter()
    Create(prefix .. "A")
    assert(#server.layouts == 2 and server.activeLayout == 5 and server.layouts[2].layoutName == prefix .. "A",
        flavor .. ": a new name opened the layout it starts with")
    Create(" A" .. prefix .. " ")
    assert(#server.layouts == 3 and server.layouts[3].layoutName == "A" .. prefix, flavor .. ": the new layout's name was cut")
    Create(prefix)
    assert(#server.layouts == 3 and server.activeLayout == 4 and writes == 0, flavor .. ": an existing name was not reused")
    Create("Refused")
    assert(#server.layouts == 3 and server.activeLayout == 1 and writes == 0 and dialog:IsShown()
        and dialog._statusFS:GetText() == ns.Translate("The Blizzard layout could not be created."),
        flavor .. ": a name the client refuses was saved")
    -- A layout belongs to the keyboard UI (0, or no style in an older one) or to the Gamepad UI (1). Blizzard's
    -- list offers only those of the UI in use and refuses a name twice.
    for _, first in ipairs({ { "keyboard" }, { "keyboard", 0 }, { "Gamepad", 1 } }) do
        server.layouts = { Styled("MSUF", first[2]) }
        for _, ui in ipairs({ { "Gamepad", 3, 1 }, { "keyboard", 1, 0 }, { "Gamepad", 3, 1 } }) do
            Create("MSUF", ui[2])
            local layout = server.layouts[server.activeLayout - 3]
            assert(layout and (layout.interfaceStyle or 0) == ui[3], flavor .. ": with a " .. first[1]
                .. " layout MSUF, accepting the name MSUF in the " .. ui[1] .. " UI opened the other UI's layout")
        end
        assert(#server.layouts == 2 and server.layouts[1].layoutName == "MSUF" and server.layouts[2].layoutName == "MSUF 2",
            flavor .. ": each UI needs one layout with a name of its own")
    end
    em.State.CancelAll()
end
CheckLayoutSwitch("Mainline")
CheckLayoutSwitch("Forever")
print("PASS editmode_layout_cache_smoke")
