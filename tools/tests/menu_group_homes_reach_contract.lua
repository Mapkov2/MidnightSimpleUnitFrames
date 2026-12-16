-- The Party and Raid options the effects record (menu_option_effects.lua, Mainline) found lost or no longer applied, each reached
-- where the group homes show it and operated as a player does, with the saved write, the runtime refresh and the compiled result:
--   1. every status icon switch is its tile in the Status icons home (the Status icons part's overview rows are its twins);
--   2. the Buffs and Debuffs aura list cards (the Auras part's twins) open that lane's list;
--   3. the buff filters: a kind's tile picks it, "Only cast by me" then takes its by-me value, All buffs turns MSUF Highlights off;
--      a search that lands on another kind's "Only cast by me" shows it greyed with its reason, never live and inert;
--   4. Hide permanent and Maximum duration wait with their reason under MSUF Highlights, which leaves both out (MSUF_UF_Group_Config
--      AuraIncludeHash), and are saved, compiled and refreshed once another filter is picked; clients without Highlights keep them live.
-- menu_group_homes_reach_contract.lua <root> [client]
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = dofile(root .. "/tools/tests/menu_core_world.lua")
local mw = MW.Open(root, flavor, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world) MW.InstallNativeUnitInputs(world) end })
local core, M, env, world = mw.core, mw.M, mw.env, mw.world
-- A row counts as reachable only with every ancestor shown (the stub answers the frame's own flag).
function world.widgets.Methods.IsVisible(self)
    local frame = self
    while frame do
        if not frame.shown then return false end
        frame = frame.parent
    end
    return true
end
assert(core.UF.Factory.SpawnAll(), "the unit frames did not spawn")
mw:RunTimers()
local DB, GF = env.MSUF_DB, core.GF
core.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(env.MSUF_DB) end
local failures = {}
local function Check(ok, message) if not ok then failures[#failures + 1] = message end end

-- The runtime refreshes the menu asks for, by request and group.
local asked = {}
for name, fn in pairs(M.ApplyService) do
    if type(fn) == "function" and name:find("^Request") then
        M.ApplyService[name] = function(...)
            asked[#asked + 1] = name .. "(" .. tostring((...)) .. ")"
            return fn(...)
        end
    end
end
local function Asked(scope)
    local list = table.concat(asked, " ")
    asked = {}
    return list:find("RequestGroup(" .. scope .. ")", 1, true) ~= nil, list
end
-- The compiled group spec as path=value lines (the saved record it carries is the write, not its result).
local function Flat(value, path, out, seen)
    if type(value) ~= "table" then
        out[path] = tostring(value)
        return out
    end
    if seen[value] then return out end
    seen[value] = true
    for key, item in pairs(value) do
        local kind = type(item)
        if key ~= "_msufGFConf" and kind ~= "function" and kind ~= "userdata" then Flat(item, path .. "." .. tostring(key), out, seen) end
    end
    return out
end
local function Compiled(scope)
    GF.InvalidateCompiledSpecs(scope)
    return Flat(GF.GetCompiledSpec(scope), scope, {}, {})
end
local function Changed(a, b)
    for path, value in pairs(b) do
        if a[path] ~= value and not path:find("Revision", 1, true) and not path:find("Generation", 1, true) then return path end
    end
    for path in pairs(a) do if b[path] == nil then return path end end
end

local function OpenGroup(kind)
    local ui = assert(M.GroupEditor.Open(kind), "the group editor did not open " .. kind)
    mw:RunTimers()
    if ui.scope ~= kind then return nil end
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    if ui.listScroll then ui.listScroll:SetSize(220, 470) end
    ui:Layout()
    mw:RunTimers()
    for _, part in ipairs(ui.parts) do
        if part.presence and part.presence.savedKey == "gf_" .. kind .. ".enabled" then ui.mod.adapter.SetPresence(part, kind, true) end
    end
    mw:RunTimers()
    assert(ui.homes, "the " .. kind .. " editor shows no homes")
    return ui
end
local function Part(ui, key)
    for _, part in ipairs(ui.parts) do if part.key == key then return part end end
end
local function Setting(part, control, savedKey)
    for _, setting in ipairs(part and part.settings or {}) do
        if setting.control == control and (not savedKey or setting.savedKey == savedKey) then return setting end
    end
end
-- The control a player finds for a setting: the home's own widget, opened by the shell's reveal (a search hit lands there too).
local function Reach(ui, part, setting, what)
    ui.controlRevision = (ui.controlRevision or 0) + 1
    Check(M.UnitEditorHomes.SectionOf(ui.homes, part, setting) ~= nil, what .. " has no home section")
    Check(ui:Reveal(ui.scope, part.key, setting), what .. " did not open")
    mw:RunTimers()
    local widget = ui.unitEditorWidgets[(setting.revealAs or setting).key]
    Check(widget and widget:IsVisible(), what .. " is not shown in its home")
    return widget and widget:IsVisible() and widget or nil
end
local function Reason(widget) return M.Widgets.DisabledReasonText(widget) or "" end
local function Live(widget, what)
    Check(widget and widget:IsEnabled(), what .. " is greyed: " .. Reason(widget))
    return widget and widget:IsEnabled()
end
local function Click(widget)
    asked = {}
    widget:Click("LeftButton")
    mw:RunTimers()
end

-- 1. Status icons: each overview row's switch is its icon's tile.
local function StatusTiles(ui, scope)
    local overview = assert(Part(ui, "Status icons"), scope .. " has no Status icons part")
    local count = 0
    for _, twin in ipairs(overview.settings) do
        if twin.status and twin.editorTwin then
            local what = scope .. " status tile " .. twin.status.text
            local part = Part(ui, twin.status.text)
            local setting = part and part.presence
            Check(setting and setting.savedKey == twin.savedKey, what .. " has no switch of its own")
            local widget = setting and Reach(ui, part, setting, what)
            if widget and Live(widget, what) then
                Check(widget._msuf2TileFace and widget._msuf2TileFace ~= nil, what .. " is not a tile")
                local conf, field = DB["gf_" .. scope], twin.savedKey:match("^gf_[^.]+%.(.+)$")
                local before, spec = conf[field] == true, Compiled(scope)
                Click(widget)
                local requested, list = Asked(scope)
                Check((conf[field] == true) ~= before, what .. " did not save " .. twin.savedKey)
                Check(requested, what .. " asked for no group refresh: " .. list)
                Check(Changed(spec, Compiled(scope)), what .. " changed nothing in the compiled frames")
                Click(widget)
                Check((conf[field] == true) == before, what .. " did not turn back")
                count = count + 1
            end
        end
    end
    Check(count >= 15, scope .. " shows " .. count .. " status tiles, the record has 15")
end

-- 2. The aura list cards.
local function ListCards(ui, scope)
    local auras = Part(ui, "Auras")
    local twins = 0
    for _, setting in ipairs(auras and auras.settings or {}) do
        if setting.control == "menu2.aura_lists.card" then
            twins = twins + 1
            Check(setting.editorTwin, scope .. " Auras list card " .. twins .. " is a second row of its own")
        end
    end
    for _, case in ipairs({ { "Buffs", "buff" }, { "Debuffs", "debuff" } }) do
        local what = scope .. " " .. case[1] .. " list card"
        local part = Part(ui, case[1])
        local setting = Setting(part, "menu2.aura_lists.card")
        Check(setting and not setting.editorTwin, what .. " has no card")
        local widget = setting and Reach(ui, part, setting, what)
        if widget and Live(widget, what) then
            Click(widget)
            local tool = ui.auraListTool
            Check(tool and tool.frame:IsVisible(), what .. " opened no list")
            Check(tostring(ui.auraListLane or ""):find(case[2], 1, true) == 1, what .. " opened the list of " .. tostring(ui.auraListLane))
            M.AuraLists.Hide(ui)
            mw:RunTimers()
        end
    end
end

-- 3. and 4. The buff filters.
local FILTERS = "menu2.gf_auras.auras.group-workspace.lane.buff.filters."
local HIGHLIGHTS = "MSUF_GROUP_HIGHLIGHTS_V1"
local function BuffFilters(ui, scope)
    local buffs = assert(Part(ui, "Buffs"), scope .. " has no Buffs part")
    local buff = DB["gf_" .. scope].auras.buff
    local function Find(token, what) return Reach(ui, buffs, assert(Setting(buffs, FILTERS .. token), what .. " is not listed"), what) end
    local function Pick(token, want)
        -- A picked tile stays picked: the profile's own pick needs no click.
        if buff.filterToken == want then return end
        local what = scope .. " buff filter tile " .. token
        local widget = Find(token, what)
        if not (widget and Live(widget, what)) then return end
        local spec = Compiled(scope)
        Click(widget)
        local requested, list = Asked(scope)
        Check(buff.filterToken == want, what .. " saved " .. tostring(buff.filterToken) .. ", not " .. want)
        Check(DB["gf_" .. scope].auras.renderer == "CUSTOM", what .. " left the renderer at " .. tostring(DB["gf_" .. scope].auras.renderer))
        Check(requested, what .. " asked for no group refresh: " .. list)
        Check(Changed(spec, Compiled(scope)), what .. " changed nothing in the compiled frames")
    end
    local function Duration(highlights)
        local hide = Find("hide-permanent", scope .. " Hide permanent")
        -- The reduced Classic filters (ownership only) have no Maximum duration.
        local max = not M.CLASSIC_AURA_FILTERS_REDUCED and Find("max-duration", scope .. " Maximum duration")
        if highlights then
            for name, widget in pairs({ ["Hide permanent"] = hide or false, ["Maximum duration"] = max or false }) do
                if widget then
                    Check(not widget:IsEnabled(), scope .. " " .. name .. " is live under MSUF Highlights")
                    Check(Reason(widget):find("MSUF Highlights", 1, true), scope .. " " .. name .. " under MSUF Highlights says: " .. Reason(widget))
                end
            end
            return
        end
        if hide and Live(hide, scope .. " Hide permanent") then
            local was = buff.blacklist and buff.blacklist.hidePermanent == true
            Click(hide)
            local requested, list = Asked(scope)
            Check((buff.blacklist.hidePermanent == true) ~= was, scope .. " Hide permanent did not save")
            Check(requested, scope .. " Hide permanent asked for no group refresh: " .. list)
            Check(GF.GetCompiledSpec(scope).auras.buffHidePermanent == not was, scope .. " Hide permanent is not compiled")
            Click(hide)
        end
        if max and Live(max, scope .. " Maximum duration") then
            asked = {}
            MW.FireScript(max, "OnMouseDown", "LeftButton")
            max:SetValue(135)
            MW.FireScript(max, "OnValueChanged", 135)
            MW.FireScript(max, "OnMouseUp", "LeftButton")
            mw:RunTimers()
            local requested, list = Asked(scope)
            Check(buff.blacklist.maxDuration == 135, scope .. " Maximum duration saved " .. tostring(buff.blacklist.maxDuration))
            Check(requested, scope .. " Maximum duration asked for no group refresh: " .. list)
            GF.InvalidateCompiledSpecs(scope)
            Check(GF.GetCompiledSpec(scope).auras.buffMaxDuration == 135, scope .. " Maximum duration is not compiled")
        end
    end
    if not Setting(buffs, FILTERS .. "native.msuf-group-highlights-v1") then
        -- No Highlights list on this client: both duration filters are live under every filter.
        buff.filterToken = HIGHLIGHTS
        Duration(false)
        return
    end
    Pick("native.msuf-group-highlights-v1", HIGHLIGHTS)
    Duration(true)
    Pick("native.all", "ALL")
    Duration(false)
    Pick("native.msuf-group-highlights-v1", HIGHLIGHTS)
    for _, case in ipairs({ { "raidplayer", "raid", "RaidPlayer", "Raid" }, { "bigdefensiveplayer", "bigdefensive", "BigDefensivePlayer", "BigDefensive" },
        { "externaldefensiveplayer", "externaldefensive", "ExternalDefensivePlayer", "ExternalDefensive" } }) do
        local byMe, what = "native." .. case[1], scope .. " Only cast by me (" .. case[3] .. ")"
        -- A search on the by-me value while Highlights is picked lands on a switch that says why it waits.
        local switch = Find(byMe, what)
        if switch then
            Check(not switch:IsEnabled(), what .. " is live under MSUF Highlights, and a click on it does nothing")
            Check(Reason(switch):find("MSUF Highlights", 1, true), what .. " under MSUF Highlights says: " .. Reason(switch))
        end
        Pick("native." .. case[2], case[4])
        switch = Find(byMe, what)
        if switch and Live(switch, what) then
            local spec = Compiled(scope)
            Click(switch)
            local requested, list = Asked(scope)
            Check(buff.filterToken == case[3], what .. " saved " .. tostring(buff.filterToken))
            Check(requested, what .. " asked for no group refresh: " .. list)
            Check(Changed(spec, Compiled(scope)), what .. " changed nothing in the compiled frames")
            Click(Find(byMe, what))
            Check(buff.filterToken == case[4], what .. " did not turn back to " .. case[4])
        end
        Pick("native.msuf-group-highlights-v1", HIGHLIGHTS)
    end
end

local scopes = 0
for _, scope in ipairs({ "party", "raid" }) do
    local ui = OpenGroup(scope)
    if ui then
        scopes = scopes + 1
        StatusTiles(ui, scope)
        ListCards(ui, scope)
        BuffFilters(ui, scope)
    end
end
Check(scopes == 2, "only " .. scopes .. " of Party and Raid open on " .. flavor)
assert(#failures == 0, "group homes reach contract failed (" .. flavor .. "):\n  " .. table.concat(failures, "\n  "))
print("group homes reach contract passed (" .. flavor .. ")")
