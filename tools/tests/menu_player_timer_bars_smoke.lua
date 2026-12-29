-- menu_player_timer_bars_smoke.lua <root> [flavor]
-- The additional timer bars (breath, fatigue, feign death, battle start, group countdown) are edited on Player > Castbar:
--   * every timer row the editor catalog files under All frames is a Player row with the same control id and saved key, and
--     Player reveals it (a placed offset on its preview handle, any other row in the inspector);
--   * All frames lists no timer part and no timer row; opening Player reads no timer row before one is asked for;
--   * a timer's closed section row is its switch and writes general.castbarTimers.<id>.enabled;
--   * the Player preview draws the timer, selected and named, while its section is the focus, and drops it when another
--     section or home takes the focus;
--   * the Player reset reaches the timer settings, the All frames reset leaves them; a timer's part Reset takes its placed rows;
--   * with the Player frame off, a timer's switch, preview handle and part Reset still work;
--   * a link or search result made while the timers were All frames rows (no frame named) lands on its timer on Player.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = dofile(root .. "/tools/tests/menu_core_world.lua")
local Rows = dofile(root .. "/tools/tests/menu_editor_unit_rows.lua")
local codec = dofile(root .. "/tools/tests/encoding_util_emulator.lua")
local errors = {}
local mw = World.Open(root, flavor, { page = "uf_player", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        -- Model a client with the native GCD duration, as in menu_unit_editor_preview_xy_smoke.
        if flavor == "Mainline" then
            world.env.C_Spell = setmetatable({ GetSpellCooldownDuration = function() end }, { __index = world.env.C_Spell })
        end
        -- A page reset reads the client's factory profile through the codec.
        world.env.C_EncodingUtil = codec.New()
        world.env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
            { __index = world.env.Enum })
        -- A section heading click with Shift held opens or folds every section.
        world.env.IsShiftKeyDown = function() return false end
        world.env.IsAltKeyDown = function() return false end
        world.env.IsControlKeyDown = function() return false end
        -- No text field holds the keyboard, so an arrow key nudges the selected element.
        world.env.GetCurrentKeyBoardFocus = function() return nil end
        world.env.geterrorhandler = function() return function(message) errors[#errors + 1] = tostring(message) end end
    end })
local core, M, env = mw.core, mw.M, mw.env
local Bars, Homes = core.TimerBars, M.UnitEditorHomes
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, flavor .. ": " .. message)
    return ok
end
local function Settle()
    mw:RunTimers(20000)
    M.Theme.StopAllMenuAnimations()
end
-- The test world's IsVisible reads the frame's own flag: a row leaves the inspector by its holder hiding.
local function Visible(frame)
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
end

-- The catalog's timer rows of this client, by timer.
local catalog, byTimer = {}, {}
for _, source in ipairs(M.EditorCatalog.Scope("Unit frames", "all frames")) do
    if source.id == "Timer bars" then
        for _, group in ipairs(source.groups) do
            for _, row in ipairs(group.rows) do
                catalog[#catalog + 1] = row
                byTimer[row.prepareValue] = (byTimer[row.prepareValue] or 0) + 1
            end
        end
    end
end
Check(#catalog > 0, "the catalog files no timer rows under All frames")
-- Player reads them alone (EditorCatalog.Scope `only`, which decodes only their blocks): the same rows in the same order.
local only, read = M.EditorCatalog.Scope("Unit frames", "all frames", nil, "Timer bars"), 0
Check(#only == 1 and only[1].id == "Timer bars", "the timer-only read returned " .. #only .. " parts")
for _, group in ipairs(only[1].groups) do
    for _, row in ipairs(group.rows) do
        read = read + 1
        Check(catalog[read] and catalog[read].control == row.control and catalog[read].key == row.key,
            "the timer-only read differs at row " .. read .. ": " .. row.control)
    end
end
Check(read == #catalog, "the timer-only read has " .. read .. " rows, the whole tab " .. #catalog)

-- All frames keeps none of them.
local all = Rows.Open(mw, "all frames")
for _, part in ipairs(all.parts) do
    Check(not part.key:find("^timer:"), "All frames still lists " .. part.key)
    for _, s in ipairs(part.pending or part.settings) do
        Check(not (s.savedKey or ""):find("^general%.castbarTimers%."), "All frames still has " .. tostring(s.savedKey))
    end
end

-- Player offers each available timer with its rows.
local ui = Rows.Open(mw, "player")
local box = ui.unitBox
local function Heading(part)
    local section = Check(Homes.SectionOf(ui.homes, part, part.presence), part.key .. " has no section in the Castbar home")
    return Check(ui.currentRows.disclosures[section.id], "the inspector shows no heading for " .. section.id), section
end
-- Opening Player reads no timer row (UnitEditorSections AddTimers): the first ask of one timer's rows reads them all.
for _, id in ipairs(Bars.Order) do
    local part = ui.partByKey["timer:" .. id]
    Check(not part or rawget(part, "settings") == nil and rawget(part, "pending") == nil and rawget(part, "presence") == nil,
        "opening Player read the " .. id .. " timer's rows")
end
local timers, moved = {}, 0
for _, id in ipairs(Bars.Order) do
    local part = ui.partByKey["timer:" .. id]
    Check((part ~= nil) == (Bars.IsAvailable(id) == true), "Player " .. (part and "offers" or "lacks") .. " the " .. id .. " timer")
    if part then
        timers[#timers + 1] = id
        Check(#part.settings == byTimer[id] + 1, "the " .. id .. " part holds " .. #part.settings .. " rows, expected one anchor besides catalog " .. tostring(byTimer[id]))
        Check(part.presence and part.presence.savedKey == "general.castbarTimers." .. id .. ".enabled", id .. " has no Enable switch")
    end
end

-- The closed section row switches its timer.
Homes.Open(ui, "Castbar")
ui.inspectorPanel:SetSize(380, 2000)
ui:Paint()
Settle()
local g = env.MSUF_DB.general
-- Player's GCD timer has its own switch and keeps the existing general keys and preview handles.
local gcd = ui.partByKey["GCD bar"]
Check((gcd ~= nil) == M.CastbarGCDBarSupported() and (flavor ~= "Mainline" or gcd), "wrong GCD availability")
if gcd then
    local heading, section = Heading(gcd)
    Check(section.home.key == "Castbar" and section.caption == "Timer bars" and section.name == "GCD bar",
        "the GCD switch is outside Castbar > Timer bars")
    Check(not heading.entry.expanded and Visible(heading.presence), "no GCD switch on the closed timer")
    Check(#gcd.settings == 14 and gcd.presence.savedKey == "general.showGCDBar", "missing GCD settings")
    for _, setting in ipairs(gcd.settings) do
        local dest = Homes.SectionOf(ui.homes, gcd, setting)
        Check(dest == section or dest and dest.parent == section, setting.control .. " is outside the GCD timer")
    end
    Check(not ui.homes.byKey["More settings"], "Player still lists a More settings home")
    local saved, key = Homes.StateTable("editorHomes"), ui.ctx.key .. "/player"
    saved[key] = "More settings"
    Check(Homes.RememberedPart(ui) == gcd.key, "the former Player home no longer opens the GCD timer")
    saved[key] = "Castbar"
    local cast = ui.partByKey.Castbar
    local adapter = ui.mod.adapter
    local before = adapter.Presence(cast, "player")
    if before then adapter.SetPresence(cast, "player", false) end
    ui:RefreshSelection()
    Settle()
    for _, enabled in ipairs({ true, false }) do
        heading.presence:Click("LeftButton")
        Settle()
        Check((g.showGCDBar == true) == enabled, "GCD switch did not change showGCDBar")
        Check(adapter.Presence(cast, "player") == false, "GCD switch changed the Player castbar")
    end
    if before then adapter.SetPresence(cast, "player", true) end
    ui:RefreshSelection()
    Settle()
end
for _, id in ipairs(timers) do
    local heading, section = Heading(ui.partByKey["timer:" .. id])
    Check(not heading.entry.expanded, section.name .. " starts open")
    Check(Bars.Get(id, "enabled") == false, id .. " starts on")
    heading.presence:Click("LeftButton")
    Settle()
    Check(g.castbarTimers[id].enabled == true, "the " .. section.name .. " switch did not write general.castbarTimers." .. id .. ".enabled")
    heading.presence:Click("LeftButton")
    Settle()
    Check(g.castbarTimers[id].enabled ~= true and Bars.Get(id, "enabled") == false, "the " .. section.name .. " switch did not turn it off")
end

-- The preview draws the timer while its section has the focus.
local function Sample(id)
    local holder, handle = box._msuf2TimerHolder, box["handleTimer_" .. id .. "_bar"]
    return holder ~= nil and holder:IsShown() and box._msuf2TimerSample.id == id and handle ~= nil and handle:IsShown() and handle
end
local function Open(name)
    World.FireScript(Check(ui.currentRows.disclosures[ui.homes.byKey.Castbar.byName[name].id], "no " .. name .. " heading"),
        "OnClick", "LeftButton")
    Settle()
end
local first = timers[1]
if first then
    local part = ui.partByKey["timer:" .. first]
    local _, section = Heading(part)
    Check(not Sample(first), "the Castbar home draws a timer before its section opens")
    Open(section.name)
    local holderDbg, handleDbg = box._msuf2TimerHolder, box["handleTimer_" .. first .. "_bar"]
    local handle = Check(Sample(first), "opening " .. section.name .. " drew no timer on the Player preview DBG "
        .. tostring(ui.inspectedKey) .. " " .. tostring(box._msuf2Timer) .. " " .. tostring(holderDbg and holderDbg:IsShown()) .. " "
        .. tostring(handleDbg and handleDbg:IsShown()) .. " " .. tostring(box._msuf2TimerSample and box._msuf2TimerSample.id)
        .. " boxShown " .. tostring(box:IsShown()) .. " vis " .. tostring(box:IsVisible()) .. " painted " .. tostring(box._msuf2TimerPainted))
    Check(ui.inspectedKey == part.key, "opening " .. section.name .. " focused " .. tostring(ui.inspectedKey))
    Check(box._selectedHandle == handle, "the timer bar is not the selected element")
    local name = Bars.Labels[first]
    name = name:sub(1, 1) .. name:sub(2):lower() .. " timer bar"
    local label = box._msuf2SelectionBar.label:GetText()
    Check(label == name, "the element bar names " .. tostring(label) .. ", not " .. name)
    local y = Bars.Get(first, "y")
    World.FireScript(box, "OnKeyDown", "UP")
    Settle()
    Check(Bars.Get(first, "y") == y + 1 and g.castbarTimers[first].y == y + 1, "the arrow key did not move the timer bar")
    Open("Icon")
    Check(not Sample(first) and not box._msuf2TimerHolder:IsShown(), "the timer stayed on the preview with the Icon section open")
    Check(not handle:IsShown(), "the timer bar handle stayed with the Icon section open")
    Open(section.name)
    Check(Sample(first), "reopening " .. section.name .. " drew no timer")
    Homes.Open(ui, "Health bar")
    Settle()
    Check(not box._msuf2TimerHolder:IsShown() and not handle:IsShown(), "the timer stayed on the preview in the Health bar home")
end

-- Every catalog row is a Player row of the same control id and saved key, and Player reveals it.
for _, row in ipairs(catalog) do
    local part = ui.partByKey["timer:" .. row.prepareValue]
    if part then
        local setting
        for _, s in ipairs(part.settings) do
            if s.control == row.control then setting = s end
        end
        Check(setting and setting.savedKey == row.key, row.control .. " is not a Player row of " .. row.key)
        Check(ui:Reveal("player", part.key, setting), "Player did not reveal " .. row.control)
        Settle()
        Check(ui.homeKey == "Castbar" and ui.inspectedKey == part.key, row.control .. " landed on " .. tostring(ui.homeKey) .. " / "
            .. tostring(ui.inspectedKey))
        local handle = setting.handleField and box[setting.handleField]
        if setting == part.presence then
            Check(Visible(Heading(part).presence), "the " .. part.key .. " heading shows no switch")
        elseif handle and handle:IsShown() then
            Check(box._selectedHandle == handle, row.control .. " did not select its preview handle")
            local widget = ui.unitEditorWidgets[setting.key]
            Check(not (widget and Visible(widget)), row.control .. " is still a row while the preview places it")
        else
            local widget = ui.unitEditorWidgets[setting.key]
            Check(widget and Visible(widget), "the inspector shows no control for " .. row.control)
        end
        moved = moved + 1
    end
end
Check(#timers == 0 or moved > 0, "no timer row reached Player")
for _, timer in ipairs(timers) do
    local _, row = Rows.Find(ui, "general.castbarTimers." .. timer .. ".anchor")
    Check(row and row.kind == "dropdown", "missing timer anchor")
    local access = M.EditorSpecs.RowAccess(row, "player")
    access.write("target")
    Check(core.TimerBars.Get(timer, "anchor") == "target", "timer anchor write")
    access.write("none")
end
if gcd then
    for _, setting in ipairs(gcd.settings) do
        Check(ui:Reveal("player", gcd.key, setting), "cannot reveal " .. setting.control)
        Settle()
        Check(ui.homeKey == "Castbar" and ui.inspectedKey == gcd.key, "wrong destination for " .. setting.control)
        if not setting.color then
            local widget = ui.unitEditorWidgets[setting.key]
            Check(widget and Visible(widget), "hidden GCD control " .. setting.control)
        end
    end
    -- A search result of a GCD row opens the GCD bar of All frames; the anchor is a row of Player only and opens there.
    for _, setting in ipairs(gcd.settings) do
        if setting.page == "opt_castbar" then
            Check(M.Open("home"), "the home page did not open")
            local opened, matched = M.SearchBridge.OpenSearchTarget("opt_castbar", setting.label, setting.label, nil, nil,
                { controlId = setting.control, settingKey = setting.savedKey })
            Settle()
            local editor = M.cache[M.activeKey] and M.cache[M.activeKey].editorUI
            local scope = setting.savedKey == "general.gcdBarAnchor" and "player" or "all frames"
            Check(opened and matched and editor and editor.scope == scope and editor.inspectedKey == "GCD bar", ("the result %s opened %s / %s"):format(
                setting.control, tostring(editor and editor.scope or M.activeKey), tostring(editor and editor.inspectedKey)))
            if scope == "player" then Check(editor.inspectedSetting == setting, "the anchor result shows another row") end
        end
    end
    Check(M.EditorPilot.Open("player") == ui, "the Player page did not open again")
    Settle()
end

if first then
    -- Resets: the Player reset takes the timer settings, the All frames reset leaves them.
    Check(Bars.Set(first, "width", 321) and Bars.Set(first, "enabled", true) and Bars.SavePosition(first, 40, 50), "seeding failed")
    Check(M.ResetPageToDefaults("frame_defaults"), "the All frames reset failed")
    Settle()
    Check(Bars.Get(first, "width") == 321 and Bars.Get(first, "enabled") and Bars.Get(first, "x") == 40,
        "the All frames reset reached the timer bars")
    Check(M.ResetPageToDefaults("uf_player"), "the Player reset failed")
    Settle()
    for _, key in ipairs({ "width", "enabled", "x", "y" }) do
        Check(Bars.Get(first, key) == Bars.Default(first, key), "the Player reset left the timer's " .. key)
    end
    -- A timer's part Reset takes its placed rows as well (only the preview sets them), and leaves its switch.
    local part = ui.partByKey["timer:" .. first]
    Check(Bars.Set(first, "enabled", true) and Bars.SavePosition(first, 40, 50) and Bars.SaveTextPosition(first, "label", "LEFT", 7, 8)
        and Bars.Set(first, "hideBlizzard", not Bars.Default(first, "hideBlizzard")), "seeding failed")
    Check(ui:Reveal("player", part.key, part.presence), "Player did not open " .. part.key)
    Settle()
    local prompt, accept = M.ShowPrompt, nil
    M.ShowPrompt = function(_, spec) accept = spec.onAccept return true end
    Check(M.UnitEditorReset.Prompt(ui, part), "the " .. part.key .. " Reset found nothing to reset")
    M.ShowPrompt = prompt
    Check(accept and accept(), "the " .. part.key .. " Reset did not apply")
    Settle()
    for _, key in ipairs({ "x", "y", "labelPosition", "labelX", "labelY", "hideBlizzard" }) do
        Check(Bars.Get(first, key) == Bars.Default(first, key), "the part Reset left the timer's " .. key .. " at "
            .. tostring(Bars.Get(first, key)))
    end
    Check(Bars.Get(first, "enabled") == true, "the part Reset turned the timer off")
    Check(Bars.Set(first, "enabled", false), "turning the timer off failed")

    -- The timers run without the Player frame (MSUF_TimerBars reads no frame switch): with it off, their switch, preview handle and part
    -- Reset stay live, also when the Castbar home is shown again from another home (its stashed headings come back as painted).
    env.MSUF_DB.player.enabled = false
    ui:RefreshSelection()
    Settle()
    -- The second return finds the home's view as its last paint left it and shows the stashed rows again.
    for _ = 1, 2 do
        Homes.Open(ui, "Health bar")
        Settle()
        Homes.Open(ui, "Castbar")
        Settle()
    end
    Check(ui.frameOff, "the Player frame did not turn off")
    if gcd then
        local switch = Heading(gcd).presence
        Check(switch._msuf2AppliedEnabled ~= false, "Player off locks the GCD timer")
        switch:Click("LeftButton")
        Settle()
        Check(env.MSUF_DB.general.showGCDBar, "Player off: GCD switch did not write")
        if not Heading(gcd).entry.expanded then Open("GCD bar") end
        local _, place = Rows.Find(ui, "general.gcdBarDetached")
        local widget = ui.unitEditorWidgets[place.key]
        Check(widget and Visible(widget) and widget._msuf2AppliedEnabled ~= false, "Player off locks GCD placement")
        widget:Click("LeftButton")
        Settle()
        Check(env.MSUF_DB.general.gcdBarDetached, "Player off: cannot detach GCD timer")
        local _, anchor = Rows.Find(ui, "general.gcdBarAnchor")
        Check(anchor and anchor.kind == "dropdown", "missing GCD anchor")
        local access = M.EditorSpecs.RowAccess(anchor, "player")
        access.write("target")
        Settle()
        Check(env.MSUF_DB.general.gcdBarAnchor == "target", "GCD lost target")
        access.write("none")
        widget:Click("LeftButton")
        Settle()
        switch:Click("LeftButton")
        Settle()
        Open("GCD bar")
    end
    local heading, section = Heading(part)
    Check(heading:GetAlpha() == 1 and heading.presence._msuf2AppliedEnabled ~= false
        and not (heading.frameCover and heading.frameCover:IsShown()), "Player off locks the " .. section.name .. " switch")
    heading.presence:Click("LeftButton")
    Settle()
    Check(g.castbarTimers[first].enabled == true, "Player off: the " .. section.name .. " switch did not write")
    Open(section.name)
    local handle = Check(Sample(first), "Player off: opening " .. section.name .. " drew no timer")
    Check(box._selectedHandle == handle, "Player off: the timer bar is not the selected element")
    -- Down: the world's clock stands still, and the nudge drops a repeat of the last key (the Up above) as a double event.
    local y = Bars.Get(first, "y")
    World.FireScript(box, "OnKeyDown", "DOWN")
    Settle()
    Check(Bars.Get(first, "y") == y - 1, "Player off: the arrow key did not move the timer bar")
    M.ShowPrompt = function(_, spec) accept = spec.onAccept return true end
    accept = nil
    Check(M.UnitEditorReset.Prompt(ui, part), "Player off: the " .. part.key .. " Reset found nothing to reset")
    M.ShowPrompt = prompt
    Check(accept and accept(), "Player off: the " .. part.key .. " Reset did not apply")
    Settle()
    Check(Bars.Get(first, "y") == Bars.Default(first, "y"), "Player off: the part Reset left the timer's y")
    Check(Bars.Set(first, "enabled", false), "turning the timer off failed")
    env.MSUF_DB.player.enabled = true
end

-- The changelog's "Open Timer Bars" link names All frames' castbar page and no frame: it opens Player > Castbar > Breath at its switch.
local function FindLink()
    for _, entry in ipairs(mw.world.options.MSUF_FullChangelog.entries) do
        for _, section in ipairs(entry.sections) do
            for _, bullet in ipairs(section.bullets) do
                local found = bullet.link
                if found and found.controlId == "menu2.opt.castbar.global.timers.breath.enabled" then return found end
            end
        end
    end
end
local link = Check(FindLink(), "the changelog has no Timer Bars link")
Check(link.editorScope == nil, "the changelog link names a frame now; this case covers the link that names none")
if Bars.IsAvailable("breath") then
    Check(M.OpenChangelogMenuLink(link), "the changelog Timer Bars link did not open")
    Settle()
    local landed = M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI
    local breath = landed and landed.partByKey["timer:breath"]
    Check(landed and landed.scope == "player" and landed.inspectedKey == "timer:breath" and landed.inspectedSetting == breath.presence,
        "the changelog link landed on " .. tostring(M.activeKey) .. " / " .. tostring(landed and landed.inspectedKey))
    Check(Visible(Heading(breath).presence), "the changelog link did not show the Breath switch")
end

-- A search result indexed while the timers were All frames rows (the index is rebuilt elsewhere) opens without a Lua error.
local api, ready = M.Search._CoreAPI, false
Check(api.WhenIndexReady(function() ready = true end), "the search index did not start")
for _ = 1, 1000 do
    if ready then break end
    mw:RunTimers(100)
end
Check(ready, "the search index did not finish")
local outcomes, opened = {}, 0
for _, rec in ipairs(api.GetSearchRecords()) do
    local exact = rec.exactTarget
    if exact and ((exact.settingKey or ""):find("^general%.castbarTimers%.") or (exact.controlId or ""):find("%.global%.timers%.")) then
        local shown, region, matched = api.OpenSearchTarget(rec.key, rec.label, rec.anchorFallback or rec.label or rec.title,
            rec.anchor, rec.route, exact)
        Settle()
        local where = M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI or M.activeKey == "frame_defaults"
            and M.cache.frame_defaults.editorUI
        local outcome = table.concat({ tostring(shown), tostring(region), tostring(matched), tostring(M.activeKey),
            tostring(where and where.scope), tostring(where and where.inspectedKey) }, " ")
        outcomes[outcome] = (outcomes[outcome] or 0) + 1
        opened = opened + 1
        -- It lands on its timer's part of Player (EditorRoutes RevealTimerResult), or nowhere for a timer this client lacks.
        local id = (exact.controlId or ""):match("%.global%.timers%.(%a+)%.") or (exact.settingKey or ""):match("^general%.castbarTimers%.(%a+)%.")
        if id and Bars.IsAvailable(id) then
            Check(shown and M.activeKey == "uf_editor" and where.scope == "player" and where.inspectedKey == "timer:" .. id,
                tostring(exact.controlId) .. " landed on " .. outcome)
        end
    end
end
-- With the Utility cooldown viewer anchor active (Mainline), Reset position on the Player castbar writes 0/0
-- instead of the attached factory offsets while preserving the anchor switch and attached-mode factory defaults.
do
    local ui = assert(M.EditorPilot.Open("player", "Castbar"))
    Settle()
    local box = assert(ui.unitBox)
    local strip = assert(box._msuf2SelectionBar)
    local g = M.EnsureDB().general
    local factory = assert(M.UnitSectionsShared.FactoryProfile(), "no factory profile")
    local origUtil, origDetached = g.castbarPlayerAnchorToUtility, g.castbarPlayerDetached
    local origX, origY = g.castbarPlayerOffsetX, g.castbarPlayerOffsetY
    local origIconX, origIconY = g.castbarPlayerIconOffsetX, g.castbarPlayerIconOffsetY
    g.castbarPlayerDetached = nil
    g.castbarPlayerAnchorToUtility = true
    g.castbarPlayerOffsetX, g.castbarPlayerOffsetY = 17, -23
    box:RequestRefresh("SMOKE_CASTBAR_UTILITY_RESET")
    Settle()
    Check(box.handleCastbar:IsShown() and M.PreviewSelectionBar.SelectHandle(box, box.handleCastbar),
        "Player castbar handle could not be selected")
    Settle()
    local main = mw.core.Client.Family == "Mainline"
    local wantX = main and 0 or (factory.general.castbarPlayerOffsetX or 0)
    local wantY = main and 0 or (factory.general.castbarPlayerOffsetY or 0)
    strip.resetButton:Click()
    Settle()
    Check(g.castbarPlayerAnchorToUtility == true and g.castbarPlayerOffsetX == wantX and g.castbarPlayerOffsetY == wantY,
        "Utility-anchored castbar Reset wrote " .. tostring(g.castbarPlayerOffsetX) .. "/" .. tostring(g.castbarPlayerOffsetY)
        .. ", expected " .. tostring(wantX) .. "/" .. tostring(wantY))
    -- Attached mode still resets to the factory profile's attached offsets.
    g.castbarPlayerAnchorToUtility = nil
    g.castbarPlayerOffsetX, g.castbarPlayerOffsetY = 17, -23
    box:RequestRefresh("SMOKE_CASTBAR_ATTACHED_RESET")
    Settle()
    strip.resetButton:Click()
    Settle()
    Check(g.castbarPlayerOffsetX == (factory.general.castbarPlayerOffsetX or 0)
        and g.castbarPlayerOffsetY == (factory.general.castbarPlayerOffsetY or 0),
        "attached castbar Reset lost factory offsets: " .. tostring(g.castbarPlayerOffsetX) .. "/" .. tostring(g.castbarPlayerOffsetY))
    g.castbarPlayerAnchorToUtility, g.castbarPlayerDetached = origUtil, origDetached
    g.castbarPlayerOffsetX, g.castbarPlayerOffsetY = origX, origY
    g.castbarPlayerIconOffsetX, g.castbarPlayerIconOffsetY = origIconX, origIconY
end
local unexpected = {}
for _, message in ipairs(errors) do
    -- The test world has no Blizzard aura container (health_change_menu_smoke.lua drops the same message).
    if message ~= "MSUF Auras3: Blizzard_AuraContainer is not loaded: MISSING" then unexpected[#unexpected + 1] = message end
end
Check(#unexpected == 0, "errors: " .. table.concat(unexpected, " | "))
print(("ok %s: %d timer rows on Player, %d timers, %d checks; %d stale timer search results opened"):format(flavor, moved,
    #timers, checks, opened))
for outcome, count in pairs(outcomes) do print("  stale result (shown region matched page scope part): " .. outcome .. " x" .. count) end
