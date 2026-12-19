-- Operates every option of one unit or group frame scope once, the way a player does, and records what it did: (a) the saved keys it
-- changed, (b) the runtime applies it asked for, (c) what changed in the compiled frame configuration, on the real frames and in the
-- editor preview, (d) whether setting it back restores the saved state and the frames, and (e) any Lua error. A recorder for the menu
-- rebuild, not a gate:
--   menu_option_effects.lua <root> <client> <scope> [record [out.tsv] | compare <recorded.tsv> [out.tsv]]
-- record writes one line per option (default <root>/.checks/option-effects-<client>-<scope>.tsv). compare runs the same on <root>,
-- operates each option to the value the record names, and writes every option that is lost, writes something else, is no longer
-- applied, has another effect or raises a new error (default: the recorded file with .compare.tsv).
-- The control is found the way a player finds it: through the home and section of a shell that offers adapter.Homes, else through
-- its part (ui:Reveal, where a search hit lands). A part's own switch is the list switch. A row the inspector does not list (a
-- palette color today) is built from its part as the inspector builds it. A greyed row first gets its gate opened: the switch its
-- "Needs" link names, the switch heading its block, its part's switch or the frame's own.
-- An option runs in a coroutine, so one that raises is recorded and the run goes on with the next.
local root, client, scope, mode, fileA, fileB = ...
assert(root and client and scope, "usage: menu_option_effects.lua <root> <client> <scope> [record [out] | compare <recorded> [out]]")
mode = mode or "record"
local selected = type(mode) == "table" and mode
assert(selected or mode == "record" or mode == "compare" and fileA, "the mode is record [out] or compare <recorded> [out]")
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
        if world.client.isClassic then env.GetPetExperience = function() return 0, 100 end end
        world.widgets.Methods.SetFlipBookFrameWidth = function(self, width) self.flipBookFrameWidth = width end
        world.widgets.Methods.SetFlipBookFrameHeight = function(self, height) self.flipBookFrameHeight = height end
        -- A frame the core files create is a runtime frame; the menu's own frames are its view.
        local create = env.CreateFrame
        env.CreateFrame = function(...)
            local frame = create(...)
            local source = debug.getinfo(2, "S").source
            if source:find("MidnightSimpleUnitFrames", 1, true) and not source:find("MidnightSimpleUnitFrames_Options", 1, true) then
                frame._verifyRuntime = true
            end
            return frame
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, env, core, world = mw.M, mw.env, mw.core, mw.world
-- The stub's IsVisible answers the frame's own flag; the client needs every ancestor shown.
function world.widgets.Methods.IsVisible(self)
    local frame = self
    while frame do
        if not frame.shown then return false end
        frame = frame.parent
    end
    return true
end
-- The test world lacks the C-side GCD duration that All frames and Player need to list the GCD bar (as menu_editor_spec_equiv.lua).
if client == "Mainline" then rawset(env.C_Spell, "GetSpellCooldownDuration", function() end) end
-- A resource mark's color curve sets its points through :SetRGBA, which the world's CreateColor lacks (as menu_editor_spec_equiv.lua).
do
    local create = env.CreateColor
    env.CreateColor = function(...)
        local color = create(...)
        if type(color) == "table" and not color.SetRGBA then
            function color:SetRGBA(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a end
        end
        return color
    end
end
local DB = env.MSUF_DB
local GROUPS = { party = true, raid = true, mythicraid = true, priority = true, pets = true, friendlyBoss = true }
local isGroup = GROUPS[scope] == true
local UNIT_KEY = { boss = "boss1", arena = "arena1" }
local GROUP_KINDS = { "party", "raid", "mythicraid" }
-- Frame Defaults ("all frames") write shared keys that every unit frame reads, so that scope fingerprints them all.
local SPEC_UNITS = scope == "all frames" and { "player", "target", "focus", "targettarget", "focustarget", "pet", "pettarget", "boss1",
    "arena1" } or { UNIT_KEY[scope] or scope }
assert(core.UF.Factory.SpawnAll(), "the unit frames did not spawn")
mw:RunTimers()

local function Canon(value, seen)
    local kind = type(value)
    if kind == "function" then return "fn" end
    if kind ~= "table" then return tostring(value) end
    seen = seen or {}
    if seen[value] then return "cycle" end
    seen[value] = true
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, key in ipairs(keys) do parts[#parts + 1] = tostring(key) .. "=" .. Canon(value[key], seen) end
    seen[value] = nil
    return "{" .. table.concat(parts, ",") .. "}"
end
local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, item in pairs(value) do copy[key] = Copy(item) end
    return copy
end
local function Restore(dst, src)
    for key in pairs(dst) do if src[key] == nil then dst[key] = nil end end
    for key, item in pairs(src) do
        if type(item) == "table" and type(dst[key]) == "table" then Restore(dst[key], item)
        else dst[key] = Copy(item) end
    end
end
-- The aura page build's migration stamp and the Fonts scope selector are no part of a write the player makes (menu_editor_spec_equiv).
local function Diff(a, b, path, out)
    if type(a) == "table" and type(b) == "table" then
        for key, value in pairs(a) do
            if value ~= b[key] then Diff(value, b[key], path .. "." .. tostring(key), out) end
        end
        for key in pairs(b) do if a[key] == nil then Diff(nil, b[key], path .. "." .. tostring(key), out) end end
    elseif a ~= b and (selected or not path:find("_msufA3LocalStyleFromShared_v1", 1, true) and not path:find("general._fontScopeKey", 1, true)) then
        out[#out + 1] = path .. "=" .. Canon(a) .. ">" .. Canon(b)
    end
    return out
end
local function Sorted(list) table.sort(list) return list end
local function Join(list)
    local out = {}
    for _, item in ipairs(list) do if item ~= "" then out[#out + 1] = item end end
    return table.concat(out, " ")
end

-- (b) What the menu asks the runtime for: each request with its unit, scope or mode and its domain flags. Reason strings are left
-- out (they name the caller, not the work).
local applyLog
local function ArgSig(value)
    local kind = type(value)
    if kind == "string" then return (value:find("^MSUF") or value:find("^[A-Z][A-Z0-9_]+$")) and "" or value end
    if kind == "number" or kind == "boolean" then return tostring(value) end
    if kind ~= "table" then return "" end
    local flags = {}
    for key, item in pairs(value) do
        local itemKind = type(item)
        if type(key) == "string" and not key:lower():find("reason") and item and itemKind ~= "function" and itemKind ~= "table" then
            flags[#flags + 1] = item == true and key or key .. "=" .. tostring(item)
        end
    end
    return "{" .. table.concat(Sorted(flags), ",") .. "}"
end
local Apply = M.ApplyService
for name, fn in pairs(Apply) do
    if type(fn) == "function" and (name:find("^Request") or name:find("^Refresh") or name:find("^ApplyPowerLayout")) then
        Apply[name] = function(...)
            if applyLog then
                local args = {}
                for i = 1, select("#", ...) do args[i] = ArgSig((select(i, ...))) end
                applyLog[name .. "(" .. table.concat(args, " "):gsub("%s+$", "") .. ")"] = true
            end
            return fn(...)
        end
    end
end
local function ApplySig(log)
    local list = {}
    for sig in pairs(log or {}) do list[#list + 1] = sig end
    return table.concat(Sorted(list), " ")
end

-- (c) The compiled frame configuration: a fresh compile of the saved settings, and the runtime's own cached copy.
local UF, GF = core.UF, core.GF
-- A compiled spec can hold its saved record itself (the group spec's _msufGFConf): that is the write, not its effect.
local savedRecords = {}
local function Flatten(value, path, out, seen, depth)
    if type(value) ~= "table" then
        out[path] = tostring(value)
        return out
    end
    if seen[value] or depth > 8 or rawget(value, "__env") or savedRecords[value] then return out end
    seen[value] = true
    for key, item in pairs(value) do
        local kind = type(item)
        if kind ~= "function" and kind ~= "userdata" and kind ~= "thread" then Flatten(item, path .. "." .. tostring(key), out, seen, depth + 1) end
    end
    seen[value] = nil
    return out
end
local function CompiledSpecs()
    local fresh, cached = {}, {}
    for key in pairs(savedRecords) do savedRecords[key] = nil end
    for _, record in pairs(DB) do if type(record) == "table" then savedRecords[record] = true end end
    if isGroup then
        for _, kind in ipairs(GROUP_KINDS) do
            if DB["gf_" .. kind] then
                Flatten(GF.CompileSpec(kind), kind, cached, {}, 0)
                GF.InvalidateCompiledSpecs(kind)
                Flatten(GF.CompileSpec(kind), kind, fresh, {}, 0)
            end
        end
    else
        for _, unit in ipairs(SPEC_UNITS) do
            if UF.frames[unit] or unit == SPEC_UNITS[1] then
                Flatten(UF.Config.CompileSpec(unit, {}, false), unit, fresh, {}, 0)
                Flatten(UF.Config.specs[unit] or {}, unit, cached, {}, 0)
                -- The aura configuration is compiled apart from the frame spec: fresh from the saved settings, and as the frame applied it.
                local A3, frame, tag = core.MSUF_Auras3, UF.frames[unit], #SPEC_UNITS > 1 and unit .. ".auras" or "auras"
                if A3._runtimeConfigCache then A3._runtimeConfigCache[unit] = nil end
                local config, applied = A3.ResolveUnitFrameConfig(unit, nil) or {}, frame and frame.Auras and frame.Auras._msufA3Config
                Flatten(config, tag, fresh, {}, 0)
                -- Auras turned off park the frame and drop its applied configuration (HideState): nothing stale to compare then.
                Flatten(applied or config.enabled ~= true and config or {}, tag, cached, {}, 0)
            end
        end
    end
    return fresh, cached
end

-- The visible state of one widget object, as the test world's widgets keep it: lower-case scalar fields, scalar lists (colors), and
-- anchors with the frame they hang on.
local SKIP = { parent = true, children = true, regions = true, scripts = true, events = true, points = true, masks = true,
    frameName = true, raised = true, tickers = true }
local function Props(object, ids)
    local out = {}
    for key, value in pairs(object) do
        if type(key) == "string" and not SKIP[key] and key:find("^[a-z]") then
            local kind = type(value)
            if kind == "string" or kind == "number" or kind == "boolean" then out[key] = tostring(value)
            elseif kind == "table" and rawget(value, "__env") then out[key] = ids[value] or "obj"
            elseif kind == "table" and value[1] ~= nil and type(value[1]) ~= "table" then out[key] = Canon(value) end
        end
    end
    for index, point in ipairs(object.points or {}) do
        local relative = point.relativeTo
        relative = ids[relative] or type(relative) == "table" and relative.frameName or "?"
        out["point" .. index] = table.concat({ tostring(point.point), relative, tostring(point.relativePoint),
            tostring(point.x), tostring(point.y) }, ":")
    end
    return out
end
local function Walk(object, id, ids, list)
    ids[object], list[#list + 1] = id, object
    for index, child in ipairs(object.children or {}) do
        if not ids[child] then Walk(child, child.frameName or id .. "/c" .. index, ids, list) end
    end
    for index, region in ipairs(object.regions or {}) do
        if not ids[region] then Walk(region, id .. "/r" .. index, ids, list) end
    end
end
local function Objects(roots)
    local ids, list, out = {}, {}, {}
    for _, item in ipairs(roots) do Walk(item[1], item[2], ids, list) end
    for _, object in ipairs(list) do out[ids[object]] = Props(object, ids) end
    return out
end
local ui
local function UnderMenu(frame)
    while frame do
        if frame == M.frame then return true end
        frame = frame.parent
    end
end
-- A runtime frame without a name is known by its place under its parent, which a frame created later does not move.
local function RuntimeRoots()
    local roots = {}
    for _, frame in ipairs(world.widgets.frames) do
        local parent = frame.parent
        if frame._verifyRuntime and not (parent and parent._verifyRuntime) and not UnderMenu(frame) then
            local id = frame.frameName
            if not id then
                for index, child in ipairs(parent and parent.children or {}) do
                    if child == frame then id = tostring(parent.frameName or "?") .. "/c" .. index break end
                end
            end
            roots[#roots + 1] = { frame, id or "?" }
        end
    end
    return roots
end
local function Fingerprint()
    local fresh, cached = CompiledSpecs()
    local preview = ui.preview and ui.preview.frame
    return { fresh = fresh, cached = cached, preview = Objects(preview and { { preview, "preview" } } or {}), world = Objects(RuntimeRoots()) }
end
local noise = {}
local function SpecDiff(a, b, out)
    for path, value in pairs(a) do if b[path] ~= value then out[#out + 1] = path end end
    for path in pairs(b) do if a[path] == nil then out[#out + 1] = path end end
    return Sorted(out)
end
-- common: only objects both fingerprints have (an object created on the way, hidden or not, is no difference then).
-- values: "id.key=result" of every changed property, for the digest compare checks.
local function ObjectDiff(a, b, layer, common, values)
    local changed, props, seen = {}, {}, {}
    local function One(id, x, y)
        x, y = x or {}, y or {}
        local hit
        local function Hit(key)
            hit, props[key] = hit or key, true
            if values then values[#values + 1] = id .. "." .. key .. "=" .. tostring(y[key]) end
        end
        for key, value in pairs(x) do if y[key] ~= value and not noise[layer .. id .. "." .. key] then Hit(key) end end
        for key in pairs(y) do if x[key] == nil and not noise[layer .. id .. "." .. key] then Hit(key) end end
        if hit then changed[#changed + 1] = id .. "." .. hit end
    end
    for id, x in pairs(a) do
        seen[id] = true
        if b[id] or not common then One(id, x, b[id]) end
    end
    for id, y in pairs(b) do if not seen[id] and not common then One(id, nil, y) end end
    local names = {}
    for key in pairs(props) do names[#names + 1] = key end
    return Sorted(changed), Sorted(names)
end
local function NoteNoise(a, b)
    for _, layer in ipairs({ "preview", "world" }) do
        for _, pair in ipairs({ { a[layer], b[layer] }, { b[layer], a[layer] } }) do
            for id, x in pairs(pair[1]) do
                local y = pair[2][id] or {}
                for key, value in pairs(x) do if y[key] ~= value then noise[layer .. id .. "." .. key] = true end end
            end
        end
    end
    for _, path in ipairs(SpecDiff(a.fresh, b.fresh, {})) do noise["spec" .. path] = true end
end
-- Bookkeeping fields of a compiled config (generations, signatures, revisions, serials) follow a change; they are none themselves.
local function Bookkeeping(path)
    local field = path:match("[^.]+$") or ""
    return field:find("Gen$") or field:find("Signature$") or field:find("Revision$") or field:find("[Ss]erial$")
end
local function Quiet(list, prefix)
    local out = {}
    for _, path in ipairs(list) do if not noise[prefix .. path] and not Bookkeeping(path) then out[#out + 1] = path end end
    return out
end
local function Head(list, n)
    if #list <= n then return table.concat(list, " ") end
    local out = {}
    for i = 1, n do out[i] = list[i] end
    return table.concat(out, " ") .. " +" .. (#list - n)
end
-- A short deterministic digest of a list of "path=value" entries (empty list: no digest).
local function Digest(list)
    if #list == 0 then return "-" end
    local h = 5381
    for _, entry in ipairs(Sorted(list)) do
        for i = 1, #entry do h = (h * 33 + entry:byte(i)) % 4294967296 end
        h = (h * 33 + 10) % 4294967296
    end
    return string.format("%08x", h)
end
-- What changed between two fingerprints, as columns: the compiled spec paths, the paths the runtime's cache missed, per layer the
-- changed properties (a stable signature for compare) with a few objects, and a digest of the resulting spec and runtime values
-- (the preview is left out of it: its layout belongs to the menu shell, not to the option).
local function Effects(a, b, common)
    local spec = Quiet(SpecDiff(a.fresh, b.fresh, {}), "spec")
    local stale, specValues, worldValues = {}, {}, {}
    for _, path in ipairs(spec) do
        if b.cached[path] ~= b.fresh[path] then stale[#stale + 1] = path end
        specValues[#specValues + 1] = path .. "=" .. tostring(b.fresh[path])
    end
    local out = { spec = #spec > 0 and #spec .. ":" .. Head(spec, 6) or "", stale = #stale > 0 and #stale .. ":" .. Head(stale, 4) or "" }
    for _, layer in ipairs({ "preview", "world" }) do
        local changed, names = ObjectDiff(a[layer], b[layer], layer, common, layer == "world" and worldValues or nil)
        out[layer] = #changed > 0 and #changed .. ":" .. table.concat(names, ",") .. "|" .. Head(changed, 3) or ""
    end
    out.values = "spec " .. Digest(specValues) .. " world " .. Digest(worldValues)
    return out
end

-- The editor, opened from the menu as the navigation does.
local function OpenEditor()
    if isGroup then core.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(env.MSUF_DB) end end
    ui = assert(isGroup and M.GroupEditor.Open(scope) or not isGroup and M.EditorPilot.Open(scope), "the editor did not open " .. scope)
    mw:RunTimers()
    if ui.body:GetWidth() < 1250 then
        ui.body:SetSize(1250, 540)
        ui.inspectorPanel:SetSize(380, 470)
        if ui.listScroll then ui.listScroll:SetSize(220, 470) end
        ui:Layout()
    end
    assert(not isGroup or ui.scope == scope, "this client offers no " .. scope .. " scope")
    mw:RunTimers()
end
-- Pet and friendly boss frames belong to the party and raid frames, whose own switches live in those scopes' editors: on first.
if scope == "pets" or scope == "friendlyBoss" then
    core.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(env.MSUF_DB) end
    for _, kind in ipairs(GROUP_KINDS) do
        local host = M.GroupEditor.Open(kind)
        mw:RunTimers()
        for _, part in ipairs(host and host.parts or {}) do
            if part.presence and part.presence.savedKey == "gf_" .. kind .. ".enabled" then
                host.mod.adapter.SetPresence(part, kind, true)
                mw:RunTimers()
            end
        end
    end
end
if selected and not isGroup and scope ~= "all frames" and not M.SupportsUnitPage("uf_" .. scope) then return {} end
OpenEditor()
local adapter = ui.mod.adapter

local Locate = {}
-- The row holder is the inspector child's own child.
local function HolderOf(widget)
    local frame = widget
    while frame and frame.parent ~= ui.inspectorChild do frame = frame.parent end
    return frame or widget
end
-- The rebuilt shell (ui.homes) shows a setting in a home's section (Homes.SectionOf, tab sections included), else under its part's
-- primary home's "More settings" (Homes.Settings); a setting in neither has no place a player can open.
local function InHome(setting, part)
    local Homes, list = M.UnitEditorHomes, ui.homes
    if Homes.SectionOf(list, part, setting) then return true end
    for _, item in ipairs(list.primary[part] and Homes.Settings(ui, list.primary[part]) or {}) do
        if item.setting == setting then return true end
    end
    return false
end
-- A row built here registers in ui.unitEditorWidgets as a listed row does: hidden before the next look, so a gate opened since
-- (the frame switch) gets a fresh build instead of the greyed one.
local builtHosts = {}
function Locate.Find(setting, part)
    local via = ui.homes and "home" or "reveal"
    for i = #builtHosts, 1, -1 do
        builtHosts[i]:Hide()
        builtHosts[i] = nil
    end
    -- Repaint the rows as the editor's refresh does after a write (the gates write through the list switch's setter).
    ui.controlRevision = (ui.controlRevision or 0) + 1
    if ui.homes and not InHome(setting, part) then return nil, nil, "no home" end
    -- The shell's own reveal opens the home, its tab and section on the rebuilt shell, the part on the parts list.
    if not ui:Reveal(scope, part.key, setting) then via = via .. " failed" end
    mw:RunTimers()
    local record = setting.revealAs or setting
    local widget = ui.unitEditorWidgets and ui.unitEditorWidgets[record.key]
    if widget and widget:IsVisible() then return widget, HolderOf(widget), via end
    local holder
    local host = env.CreateFrame("Frame", nil, ui.inspectorChild)
    builtHosts[#builtHosts + 1] = host
    widget, holder = adapter.BuildRow(host, setting, ui, ui.inspectWidth)
    return widget, holder or widget, via .. "+built"
end

-- Choices of a dropdown: a dynamic provider can supply headings and disabled entries (as menu_editor_spec_equiv.lua reads them).
local function Choice(item)
    if type(item) ~= "table" then return item end
    if item.header or item.categoryHeader then return end
    local disabled, enabled = item.disabled, item.enabled
    if type(disabled) == "function" then disabled = disabled(item) ~= false end
    if disabled == nil then
        if type(enabled) == "function" then enabled = enabled(item) or false end
        disabled = enabled == false
    end
    if disabled then return end
    if item.value ~= nil then return item.value end
    if item.key ~= nil then return item.key end
    if item[2] ~= nil then return item[2] end
    return item[1]
end
local function Choices(widget)
    local values = widget.values
    if type(values) == "function" then values = values() end
    local out = {}
    for _, item in ipairs(type(values) == "table" and values or {}) do
        local value = Choice(item)
        if value ~= nil then out[#out + 1] = value end
    end
    return out
end
local function Kind(widget)
    local action = widget._msuf2CommandAction
    if action then return action.kind end
    if widget._tiles then return "tiles" end
    if widget._msuf2DragRow then return "drag" end
    if widget._msuf2EditorTool then return "tool" end
    if widget:GetObjectType() == "EditBox" then return "composite" end
    return "button"
end
-- palette: a color the part's color picker sets (the button opens the picker; the pick is made on its first color).
local VALUE_KINDS = { toggle = true, slider = true, segment = true, dropdown = true, textinput = true, color = true, palette = true }
local function Read(widget, kind)
    if kind == "toggle" then return widget:GetChecked() and true or false end
    if kind == "textinput" then return widget:GetText() end
    if kind == "color" or kind == "palette" then return { widget:GetRGB() } end
    return widget:GetValue()
end
-- The value an option is moved to: the one a record names (compare), else another valid one.
local function Target(widget, kind, wanted)
    local current = Read(widget, kind)
    if kind == "toggle" then
        if wanted then return wanted == "true" end
        return not current
    elseif kind == "slider" then
        if wanted then return tonumber(wanted) end
        local low, high = widget:GetMinMaxValues()
        return current > (low + high) / 2 and low + (high - low) * 0.25 or low + (high - low) * 0.75
    elseif kind == "segment" then
        for _, button in ipairs(widget.buttons or {}) do
            local value = button._msuf2Value
            if button:IsEnabled() and (wanted and Canon(value) == wanted or not wanted and value ~= current) then return value end
        end
    elseif kind == "dropdown" then
        for _, value in ipairs(Choices(widget)) do
            if wanted and Canon(value) == wanted or not wanted and value ~= current then return value end
        end
    elseif kind == "textinput" then
        -- A number box (an offset) takes another number, a path box another path.
        local number = tonumber(current)
        if wanted or number then return wanted or tostring(number + 7) end
        return current == "Interface/Test/x" and "Interface/Test/y" or "Interface/Test/x"
    elseif kind == "color" or kind == "palette" then
        if wanted then
            local rgb = {}
            for number in wanted:gmatch("=([-%d%.e]+)") do rgb[#rgb + 1] = tonumber(number) end
            return rgb
        end
        return { current[1] > 0.5 and 0.1 or 0.9, 0.4, 0.6, current[4] }
    end
end
-- A dropdown is opened and its row clicked; a list that does not show the row (a long, scrolled list) takes the pick directly.
local function Pick(widget, value)
    -- A choice drawn as tiles (EditorTiles ChoiceFace): the player clicks the value's tile.
    if widget._msuf2TileFace then
        for _, tile in ipairs(widget.buttons) do
            if tile._msuf2Value == value then tile:Click("LeftButton") return "tile" end
        end
        return "no tile"
    end
    widget:Click("LeftButton")
    for _, row in ipairs(world.widgets.frames) do
        if row._msuf2Owner == widget and row._msuf2Value == value and row:IsVisible() then
            row:Click("LeftButton")
            return "list"
        end
    end
    if M.Widgets.CloseDropdown then M.Widgets.CloseDropdown({ immediate = true }) end
    widget._msuf2OnValueChanged(value)
    return "pick"
end
local function Set(widget, kind, value)
    if kind == "toggle" then
        if Read(widget, kind) ~= value then widget:Click("LeftButton") end
    elseif kind == "slider" then
        World.FireScript(widget, "OnMouseDown", "LeftButton")
        widget:SetValue(value)
        World.FireScript(widget, "OnValueChanged", value)
        World.FireScript(widget, "OnMouseUp", "LeftButton")
    elseif kind == "segment" then
        for _, button in ipairs(widget.buttons or {}) do
            if button._msuf2Value == value then button:Click("LeftButton") break end
        end
    elseif kind == "dropdown" then
        Pick(widget, value)
    elseif kind == "textinput" then
        widget._msuf2OnCommit(value)
    elseif kind == "color" then
        widget._msuf2OnColorChanged(value[1], value[2], value[3], value[4])
    elseif kind == "palette" then
        widget:_msuf2BeginColorInteraction()
        widget._msuf2OnColorChanged(value[1], value[2], value[3], value[4])
        widget:_msuf2CommitColorInteraction()
    end
    mw:RunTimers()
end
-- A control with no value of its own (a button, a tool, the custom anchor box, a spell tile, a drag row) is pressed once; it is set
-- back with Undo, as a player would.
local function Press(widget, kind, setting)
    if kind == "tiles" then
        widget._tiles[1]:Click("RightButton")
        widget._tiles[1]:Click("LeftButton")
    elseif kind == "drag" then
        -- Drop the first row of the order list on the second slot. The stub frames have no screen position.
        widget:GetParent().GetTop, widget.GetCenter = function() return 0 end, function() return 0, -37 end
        widget:GetScript("OnDragStart")(widget)
        widget:GetScript("OnDragStop")(widget)
    elseif kind == "composite" then
        widget:SetText("MSUF_TestAnchorFrame")
        widget:GetScript("OnEnterPressed")(widget)
    elseif setting.control:find("%.custom%.pick$") then
        -- Pick minimizes the menu for the anchor picker; Escape cancels it and brings the menu back.
        local picker = core.Require("MSUF_EnsureAnchorPicker", "menu_option_effects.lua")()
        World.FireVisibilityScripts(picker)
        widget:Click("LeftButton")
        if picker:IsShown() then World.FireScript(picker, "OnKeyDown", "ESCAPE") end
    else
        -- A color button opens the color picker (not drawn in this world): the picker's first color is the one to pick.
        local open, owner = M.Widgets.OpenColorContextPicker, nil
        M.Widgets.OpenColorContextPicker = function(_, owners, _, initial) owner = initial or owners[1] end
        widget:Click("LeftButton")
        M.Widgets.OpenColorContextPicker = open
        mw:RunTimers()
        return owner
    end
    mw:RunTimers()
end

-- Gates. Each step is what a player does to wake a greyed row; it returns the step's name or nil when it has nothing to do.
local Gates = {}
local function FramePart()
    for _, part in ipairs(ui.parts) do
        local presence = part.presence
        if presence and presence.savedKey and presence.savedKey:find("%.enabled$") and not part.companion
            and presence.savedKey:match("^([^.]+)") == (isGroup and "gf_" .. scope or scope) then return part end
    end
end
function Gates.SwitchOn(part, switch)
    if not part or adapter.Presence(part, scope, switch) ~= false then return end
    adapter.SetPresence(part, scope, true, switch)
    mw:RunTimers()
    if adapter.Presence(part, scope, switch) == true then return "switch " .. (switch or part.presence).control end
end
-- The "Needs X ›" link: a click reveals the switch or choice it names (in Frame Defaults when it lives there); a switch is turned
-- on, a choice is tried until the row wakes.
function Gates.Link(holder, isAwake, depth)
    local link = holder and holder.needsLine
    local goal = link and link:IsShown() and link.goal
    if not goal then return end
    link:Click("LeftButton")
    mw:RunTimers()
    local owner = goal.scope == scope and ui or M.EditorPilot.Open(goal.scope)
    local widget = owner and owner.unitEditorWidgets and owner.unitEditorWidgets[goal.key]
    local step = "link " .. tostring(goal.key)
    -- The switch or choice the link names can wait for a gate of its own (a container's style waits for the container).
    local goalPart = owner == ui and ui.partByKey[goal.part]
    if widget and not widget:IsEnabled() and goalPart and depth < 2 then
        for _, record in ipairs(goalPart.settings or {}) do
            if record.key == goal.key then
                local inner
                widget, _, inner = Gates.Open(record, goalPart, widget, HolderOf(widget), depth + 1)
                if #inner > 0 then step = Join(inner) .. " " .. step end
                break
            end
        end
    end
    if widget and widget:IsEnabled() then
        local kind = Kind(widget)
        if kind == "toggle" and not widget:GetChecked() then
            widget:Click("LeftButton")
            mw:RunTimers()
        elseif (kind == "dropdown" or kind == "segment") and owner == ui then
            -- Every choice once, in list order, until the row wakes (a pick can relist the choices: read them once).
            local values, current = {}, Read(widget, kind)
            if kind == "dropdown" then values = Choices(widget) end
            for _, button in ipairs(kind == "segment" and widget.buttons or {}) do
                if button:IsEnabled() then values[#values + 1] = button._msuf2Value end
            end
            for _, value in ipairs(values) do
                if value ~= current then
                    Set(widget, kind, value)
                    if isAwake() then break end
                    widget = ui.unitEditorWidgets[goal.key] or widget
                end
            end
        end
    end
    if owner ~= ui then OpenEditor() end
    return step
end
-- The switch heading the block the row sits in (no link: the muted look says enough there).
function Gates.BlockHead(setting)
    local head
    for _, entry in ipairs(ui.entries or {}) do
        if entry.block == "head" then head = entry.setting end
        if entry.setting == setting then
            local widget = entry.block == "row" and head and ui.unitEditorWidgets[head.key]
            if widget and widget:IsEnabled() and Kind(widget) == "toggle" and not widget:GetChecked() then
                widget:Click("LeftButton")
                mw:RunTimers()
                return "head " .. head.control
            end
            return
        end
    end
end
-- States a row needs that no gate shows. The rows of one resource mark edit the selected mark; with none they stay enabled and write
-- nothing, so a mark is added first with the part's own Add button. A custom aura container compiles nothing while its spell list is
-- empty (CompileUnitCustomLane), so it gets one spell (Rejuvenation) in its saved list; Dots on target keeps only class DoTs or the
-- own list (CustomLaneTracking), and the test Warrior has no DoT, so the spell goes in both.
local function CustomItem(part)
    local index = part.key == "Dots on target" and 4 or tonumber(part.key:match("^Custom container (%d)$"))
    local root = DB.auras3 and DB.auras3.customContainers and DB.auras3.customContainers.perUnit
    local item = index and root and root[scope] and root[scope].items and root[scope].items[index]
    return type(item) == "table" and item.enabled == true and (item.spellIDs or "") == "" and item
end
local SETUPS = {
    { part = "^Resource marks$", press = "%.marks%.add$", needed = function() return not (DB.bars.resourceMarks or {})[1] end },
    { part = "^Custom container %d$", needed = CustomItem, set = function(item) item.spellIDs = "774" return "spell list 774" end },
    { part = "^Dots on target$", needed = CustomItem,
        set = function(item) item.spellIDs, item.customSpellIDs = "774", "774" return "spell list 774" end },
}
function Gates.Setup(setting, part)
    for _, setup in ipairs(SETUPS) do
        local needed = part.key:find(setup.part) and setup.needed(part)
        if needed and setup.set then return setup.set(needed) end
        if needed and not setting.control:find(setup.press) then
            for _, record in ipairs(part.settings) do
                if record.control:find(setup.press) then
                    local button = Locate.Find(record, part)
                    if button then Press(button, "button", record) end
                    return "press " .. record.control
                end
            end
        end
    end
end
-- A row greyed with no "Needs" line names no gate. Last resort: each switch of the same part that reads off is tried, and kept only
-- if the row wakes ("unnamed" in the gate column marks such rows).
function Gates.Sibling(setting, part, isAwake)
    for _, record in ipairs(part.settings or {}) do
        local widget = record ~= setting and record.kind == "toggle" and Locate.Find(record, part)
        if widget and widget:IsEnabled() and Kind(widget) == "toggle" and not widget:GetChecked() then
            widget:Click("LeftButton")
            mw:RunTimers()
            if isAwake() then return "unnamed " .. record.control end
            widget = Locate.Find(record, part)
            if widget and widget:GetChecked() then widget:Click("LeftButton") mw:RunTimers() end
        end
    end
end
function Gates.Open(setting, part, widget, holder, depth)
    local steps = {}
    local function Awake()
        widget, holder = Locate.Find(setting, part)
        return widget and widget:IsEnabled()
    end
    for _ = 1, 5 do
        if not widget or widget:IsEnabled() then break end
        local step = Gates.Link(holder, Awake, depth or 0) or Gates.BlockHead(setting) or Gates.SwitchOn(FramePart())
            or Gates.SwitchOn(part)
        -- A unit part's child switches (gloss, absorb, text show); the group adapter has none.
        for _, switch in ipairs((step or isGroup) and {} or part.switches or {}) do step = step or Gates.SwitchOn(part, switch) end
        step = step or not (holder and holder.needsLine and holder.needsLine:IsShown()) and (depth or 0) == 0
            and Gates.Sibling(setting, part, Awake)
        if not step then break end
        steps[#steps + 1] = step
        Awake()
    end
    return widget, holder, steps
end

-- Saved state back to the snapshot, and the runtime, the editor and the preview told so.
local function Resync(before)
    Restore(DB, before)
    M.UnitEditorAuraRows.Release()
    core.MSUF_Auras3.MenuModel.InvalidateDefaultSeedCache()
    Apply.RequestGeneral("MSUF_VERIFY_RESYNC")
    for _, kind in ipairs(GROUP_KINDS) do if DB["gf_" .. kind] then Apply.RequestGroup(kind, "config", "MSUF_VERIFY_RESYNC") end end
    mw:RunTimers()
    if not (M.frame and M.frame:IsShown() and ui.body:IsVisible()) then OpenEditor() end
    ui:RefreshSelection()
    mw:RunTimers()
end
local function Clean(value) return (tostring(value == nil and "" or value):gsub("[\t\r\n]", " ")) end

-- One option, start to end. Fills row; raises on a Lua error (the caller's coroutine records it).
local function RunOption(setting, part, row, wanted)
    -- Some saved anchors are selectable only while the unit name is on.
    if selected and setting.control:match("%.status%.selected%.anchor$") and DB[scope].showName == false then
        for _, owner in ipairs(ui.parts) do
            for _, item in ipairs(owner.settings) do
                if item.savedKey == scope .. ".showName" then
                    if owner.presence == item then Gates.SwitchOn(owner)
                    else Set(assert(Locate.Find(item, owner)), "toggle", true) end
                    break
                end
            end
        end
        assert(DB[scope].showName == true, "cannot select name anchors")
    end
    local widget, holder, via
    local isList = part.presence == setting and not part.companion
    if isList then via = "list switch" else widget, holder, via = Locate.Find(setting, part) end
    row.via = via
    if not isList and not widget then row.gate = "no control" return end
    local steps
    -- A row is operated with its frame and its part on (an off frame and a hidden aura lane take settings and show none of them).
    local frame = FramePart()
    local setup = Join({ not isList and frame and frame.presence ~= setting and Gates.SwitchOn(frame) or "",
        not isList and part.presence and part.presence ~= setting and Gates.SwitchOn(part) or "", Gates.Setup(setting, part) or "" })
    setup = setup ~= "" and setup or nil
    if setup then widget, holder = Locate.Find(setting, part) end
    if not isList then
        row.kind = Kind(widget)
        widget, holder, steps = Gates.Open(setting, part, widget, holder)
    end
    steps = steps or {}
    if setup then table.insert(steps, 1, setup) end
    -- A state that needs a switch the gates just turned on (a container's spell list once the container is on).
    local late = not isList and Gates.Setup(setting, part)
    if late then
        steps[#steps + 1] = late
        widget, holder = Locate.Find(setting, part)
    end
    row.gate = steps and #steps > 0 and "opened: " .. Join(steps) or ""
    if not isList and not widget:IsEnabled() then
        row.gate = Clean(row.gate .. " greyed: " .. tostring(M.Widgets.DisabledReasonText(widget) or ""))
        return
    end
    if setting.opens then row.to = "opens" return end
    -- The fingerprint first: a group compile may seed defaults into the saved records.
    local fp0 = not selected and Fingerprint()
    local base = Copy(DB)
    local kind = isList and "toggle" or Kind(widget)
    row.kind = kind
    applyLog = {}
    M.ClearHistory()
    local value
    if isList then
        value = not adapter.Presence(part, scope)
        adapter.SetPresence(part, scope, value)
        mw:RunTimers()
    elseif VALUE_KINDS[kind] then
        value = Target(widget, kind, wanted)
        if value == nil then row.to = "no other value" return end
        local original = Read(widget, kind)
        Set(widget, kind, value)
        row.original = original
    else
        local owner = Press(widget, kind, setting)
        if owner then
            kind, widget = "palette", owner
            row.kind, value, row.original = kind, Target(owner, kind, wanted), Read(owner, kind)
            Set(owner, kind, value)
        end
    end
    row.to = Canon(value)
    row.write = Sorted(Diff(base, DB, "DB", {}))
    row.apply = ApplySig(applyLog)
    applyLog = nil
    if not selected then row.effects = Effects(fp0, Fingerprint()) end
    if not isList and not (M.frame and M.frame:IsShown()) then OpenEditor() end
    -- Back: the same control to the old value; a control without a value of its own by Undo.
    if isList then
        adapter.SetPresence(part, scope, not value)
        mw:RunTimers()
    elseif kind == "palette" then
        Set(widget, kind, row.original)
    elseif VALUE_KINDS[kind] then
        widget = Locate.Find(setting, part)
        if widget and widget:IsEnabled() then Set(widget, kind, row.original) end
    elseif #row.write > 0 then
        M.Undo()
        mw:RunTimers()
    end
    -- "explicit": the old value is back, but saved where the key was absent before (nil > its default).
    local left = Sorted(Diff(base, DB, "DB", {}))
    if selected then
        row.left = left
        if setting.control:match("%.layout%.visible$") then row.dispel = M.AurasParts.UnitDispelRequested(scope) end
        return
    end
    local explicit = #left > 0
    for _, entry in ipairs(left) do explicit = explicit and entry:find("=nil>", 1, true) ~= nil end
    row.back = #row.write == 0 and "" or #left == 0 and (VALUE_KINDS[kind] and "ok" or "undo ok")
        or (explicit and "explicit " or "left ") .. Head(left, 4)
    local returned = Effects(fp0, Fingerprint(), true)
    row.returned = Join({ returned.spec ~= "" and "spec " .. returned.spec or "", returned.world ~= "" and "world " .. returned.world or "" })
end

-- Every available setting of the scope's parts (a twin with no row of its own is left out, as the editor lists it).
local function Settings()
    local out = {}
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings or {}) do
            if not setting.editorTwin and (not adapter.IsAvailable or adapter.IsAvailable(setting, scope)) then
                out[#out + 1] = { part = part, setting = setting }
            end
        end
    end
    return out
end
local COLUMNS = { "id", "kind", "savedKey", "via", "gate", "to", "write", "apply", "spec", "stale", "preview", "world", "back", "returned",
    "error", "values" }
local function Line(row)
    local fx = row.effects or {}
    local cells = { row.id, row.kind or "", row.savedKey or "", row.via or "", row.gate or "", row.to or "",
        row.write and Head(row.write, 8) or "", row.apply or "", fx.spec or "", fx.stale or "", fx.preview or "", fx.world or "",
        row.back or "", row.returned or "", row.error or "", fx.values or "" }
    for i, cell in ipairs(cells) do cells[i] = Clean(cell) end
    return table.concat(cells, "\t")
end
local function Parse(text)
    local cells, row = {}, {}
    for cell in (text .. "\t"):gmatch("([^\t]*)\t") do cells[#cells + 1] = cell end
    for i, name in ipairs(COLUMNS) do row[name] = cells[i] or "" end
    return row
end
local function ReadTsv(path)
    local rows, order = {}, {}
    local handle = assert(io.open(path, "rb"), "cannot read " .. path)
    for text in handle:lines() do
        text = text:gsub("\r$", "")
        if not text:find("^#") and not text:find("^id\t") and text ~= "" then
            local row = Parse(text)
            rows[row.id], order[#order + 1] = row, row.id
        end
    end
    handle:close()
    return rows, order
end
local function Prop(cell) return (cell or ""):match("^%d+:([^|]*)") or "" end
local function CompareRow(old, new)
    local out = {}
    if not new then return { "lost" } end
    if old.error == "" and new.error ~= "" then out[#out + 1] = "new error: " .. new.error end
    if old.write ~= new.write then out[#out + 1] = "writes something else: " .. old.write .. " => " .. new.write end
    if old.apply ~= "" and new.apply == "" then out[#out + 1] = "no longer applied: " .. old.apply
    elseif old.apply ~= new.apply then out[#out + 1] = "asks other applies: " .. old.apply .. " => " .. new.apply end
    if old.stale == "" and new.stale ~= "" then out[#out + 1] = "runtime cache missed: " .. new.stale end
    for _, layer in ipairs({ "spec", "world", "preview" }) do
        local a, b = layer == "spec" and old.spec or Prop(old[layer]), layer == "spec" and new.spec or Prop(new[layer])
        if a ~= b then out[#out + 1] = "different " .. layer .. " effect: " .. a .. " => " .. b end
    end
    -- A record from before the digest column has none to compare.
    if old.values ~= "" and old.values ~= new.values then out[#out + 1] = "different resulting values: " .. old.values .. " => " .. new.values end
    if old.back ~= new.back then out[#out + 1] = "set back: " .. old.back .. " => " .. new.back end
    if old.gate:find("greyed") ~= new.gate:find("greyed") then out[#out + 1] = "gate: " .. old.gate .. " => " .. new.gate end
    return out
end

-- Warm-up writes, as menu_editor_spec_equiv.lua does them: the first write installs the history layer, the first group write repairs
-- the group records. Kept, as a profile that has seen a write has them.
M.UnitPage.SetBool("player", "opacityEnabled", false, "MSUF2_UNIT_OPACITY", { alpha = true })
M.UnitPage.SetBool("player", "opacityEnabled", true, "MSUF2_UNIT_OPACITY", { alpha = true })
for _, kind in ipairs(GROUP_KINDS) do
    if DB["gf_" .. kind] then
        M.GroupPage.Set(kind, "fadeInOnShow", true, "visual")
        M.GroupPage.Set(kind, "fadeInOnShow", false, "visual")
    end
end
mw:RunTimers()
ui:RefreshSelection()
mw:RunTimers()
-- Module mode for the set-back smoke. Exercise the same controls without sampling the rendered frames.
if selected then
    local results = {}
    local function Tile(part, token)
        for _, other in ipairs(part.settings) do
            if other.control:match("%.filters%.native%.(.+)$") == token then
                local tile = assert(Locate.Find(other, part))
                assert(tile:IsEnabled(), token)
                tile:Click("LeftButton")
                mw:RunTimers()
                return
            end
        end
        error("missing tile " .. token)
    end
    -- A filter is a single choice. Select the old tile to return, including after a by-me switch.
    local function Filter(setting, part, row, token)
        Gates.SwitchOn(FramePart())
        Gates.SwitchOn(part)
        local lane = assert(setting.control:match("%.lane%.(%a+)%."))
        local function Current()
            return M.AuraCatalogToken(M.AuraGroupSettings.GFReadGroup(scope, lane).filterToken)
        end
        local base, old = Copy(DB), Current()
        local target = old == token and "all" or token
        if old == target then target = "raid" end
        if lane == "buff" and target:match("player$") then
            Tile(part, target == "player" and "all" or target:gsub("player$", ""))
        end
        Tile(part, target)
        assert(Current() == target, row.id .. " picked " .. tostring(Current()))
        row.write, row.to = Diff(base, DB, "DB", {}), target
        if target == "player" or lane == "buff" and target:match("player$") then Tile(part, target) end
        if Current() ~= old then Tile(part, old) end
        assert(Current() == old, row.id .. " did not return to " .. old)
        row.left = Diff(base, DB, "DB", {})
    end
    for _, item in ipairs(Settings()) do
        local id = item.part.key .. "|" .. tostring(item.setting.control)
        if selected[id] and not results[id] then
            local before, reported = Copy(DB), #world.reported
            if type(selected[id]) == "function" then
                selected[id](mw, function(value)
                    local widget = assert(Locate.Find(item.setting, item.part))
                    Set(widget, Kind(widget), value)
                end)
            end
            local row = { id = id }
            local token = item.setting.control:match("%.filters%.native%.(.+)$")
            if token then Filter(item.setting, item.part, row, token) else RunOption(item.setting, item.part, row) end
            assert(#world.reported == reported, world.reported[reported + 1])
            results[id] = row
            if #Diff(before, DB, "DB", {}) > 0 then Resync(before) end
        end
    end
    local function Change(control, value)
        for _, item in ipairs(Settings()) do
            if item.setting.control == control then
                Gates.SwitchOn(FramePart())
                Gates.SwitchOn(item.part)
                local widget = assert(Locate.Find(item.setting, item.part))
                assert(widget:IsEnabled(), control)
                Set(widget, Kind(widget), value)
                return
            end
        end
        error("missing " .. control)
    end
    return results, DB, Change, M
end
-- Noise: what changes with no setting changed (two refreshes in a row) is no effect of any option.
do
    local a = Fingerprint()
    Resync(Copy(DB))
    local b = Fingerprint()
    Resync(Copy(DB))
    NoteNoise(a, b)
    NoteNoise(b, Fingerprint())
end
local noiseCount = 0
for _ in pairs(noise) do noiseCount = noiseCount + 1 end

local recorded = mode == "compare" and ReadTsv(fileA) or nil
local results, order = {}, {}
local errors, started = 0, os.clock()
local seen = {}
for _, item in ipairs(Settings()) do
    local setting, part = item.setting, item.part
    -- A part can list one control more than once (a text slot per anchor); the second and later get "#n".
    local id = part.key .. "|" .. tostring(setting.control)
    seen[id] = (seen[id] or 0) + 1
    local row = { id = seen[id] > 1 and id .. "#" .. seen[id] or id, savedKey = setting.savedKey }
    local old = recorded and recorded[row.id]
    local before, view = Copy(DB), { Copy(M.gfSpellIndicatorSelection), Copy(M.gfSpellMultiSpecSelection) }
    local reported = #world.reported
    local worker = coroutine.create(RunOption)
    local ok, message = coroutine.resume(worker, setting, part, row, old and old.to ~= "" and old.to or nil)
    applyLog = nil
    if not ok then
        errors = errors + 1
        row.error = tostring(message):gsub("^.-/MidnightSimpleUnitFrames", "MidnightSimpleUnitFrames")
        print("ERROR " .. row.id .. ": " .. row.error)
        print(debug.traceback(worker))
    end
    for i = reported + 1, #world.reported do row.error = (row.error and row.error .. " / " or "") .. "reported: " .. world.reported[i] end
    if #Diff(before, DB, "DB", {}) > 0 or not ok then Resync(before) end
    M.gfSpellIndicatorSelection, M.gfSpellMultiSpecSelection = view[1], view[2]
    results[row.id], order[#order + 1] = row, row.id
    -- The inspector keeps the rows of every part it showed; a full collection of this heap is cheap next to a row.
    if #order % 50 == 0 then collectgarbage() end
end

local header = ("# %s %s: %d options, %d errors, %d noise paths ignored, %.0f s"):format(client, scope, #order, errors, noiseCount,
    os.clock() - started)
print(header)
local outPath = mode == "record" and (fileA or root .. "/.checks/option-effects-" .. client .. "-" .. scope .. ".tsv")
    or fileB or fileA:gsub("%.tsv$", "") .. ".compare.tsv"
local handle = assert(io.open(outPath, "wb"), "cannot write " .. outPath)
handle:write(header, "\n", table.concat(COLUMNS, "\t"), "\n")
if mode == "record" then
    for _, id in ipairs(order) do handle:write(Line(results[id]), "\n") end
else
    local _, oldOrder = ReadTsv(fileA)
    local count = 0
    for _, id in ipairs(oldOrder) do
        local new = results[id] and Parse(Line(results[id]))
        for _, finding in ipairs(CompareRow(recorded[id], new)) do
            count = count + 1
            handle:write(id, "\t", Clean(finding), "\n")
        end
        results[id] = nil
    end
    for _, id in ipairs(order) do
        if results[id] then
            count = count + 1
            handle:write(id, "\tnew option\n")
        end
    end
    print(("# compare: %d differences against %s"):format(count, fileA))
end
handle:close()
print("wrote " .. outPath)
