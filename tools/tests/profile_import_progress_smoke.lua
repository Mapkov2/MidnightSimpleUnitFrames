-- profile_import_progress_smoke.lua <repo root> [client] [baseline] [child case]
-- Child import-raise (arg[4]; arg[3] "" for no baseline): an import step that raises, uncaught.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local baseline = arg[3] ~= "" and arg[3] or nil
local case = arg[4]
local Kit = dofile(root .. "/tools/tests/armed_test_kit.lua")
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = MenuWorld.InstallNativeUnitInputs }, baseline)
local M, core, env = mw.M, mw.core, mw.env
-- The import's step turns (MSUF.RunEach's one item, from MSUF_Menu2_Profiles.lua): stepping holds the import while
-- one runs. skipStep ends the next one without its item, as the client goes on after an item that raised.
local runEach, stepping, skipStep = core.RunEach, nil, false
core.RunEach = function(list, fn, ...)
    if not debug.getinfo(fn, "S").source:find("MSUF_Menu2_Profiles.lua", 1, true) then return runEach(list, fn, ...) end
    if skipStep then
        skipStep = false
        return
    end
    stepping = ...
    runEach(list, fn, ...)
    stepping = nil
end
local clock, prompts = 100, 0
local ShowPrompt = M.ShowPrompt
env.ReloadUI = function() error("reload before import confirmation") end
env.GetTime = function() return clock end
M.ShowPrompt = function(id)
    assert(id == "MSUF2_IMPORT_RELOAD_PROMPT", tostring(id))
    prompts = prompts + 1
end

local function Drain()
    for _ = 1, 30 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("menu timers did not settle")
end
local function Until(predicate)
    for _ = 1, 100 do
        if predicate() then return end
        clock = clock + 0.25
        mw:RunTimers(1)
    end
    error("queued import did not advance")
end
local function Control(suffix)
    for _, widget in ipairs(M.cache.profiles.searchWidgets or {}) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:sub(-#suffix) == suffix then return widget end
    end
    error("control missing: " .. suffix)
end
local function OpenImport()
    assert(mw:Select("profiles") ~= false)
    Drain()
    -- The import cards build on the section's first open; a saved open section waits for a frame the harness never runs.
    local section = M.cache.profiles.sections.profiles_io
    assert(M.Widgets.FocusCollapsibleSection(section) and M.Widgets.EnsureSectionContent(section))
    Drain()
    local import = Control("import.execute")
    return import, Control("import.export.buffer"), import:GetParent()
end
local function Progress(card)
    for _, child in ipairs({ card:GetChildren() }) do
        if child.bar and child.label then return child end
    end
end
local function Text(box, value)
    box:SetText(value)
    MenuWorld.FireScript(box, "OnTextChanged", true)
end

local widgetMethods = mw.world.widgets.Methods
widgetMethods.GetAlpha = widgetMethods.GetAlpha or function(self) return self.alpha or 1 end
local focusedEditBox
widgetMethods.SetFocus = function(self) focusedEditBox = self end
widgetMethods.HasFocus = function(self) return focusedEditBox == self end
widgetMethods.ClearFocus = function(self)
    if focusedEditBox == self then focusedEditBox = nil end
end

local contexts, bindText = {}, M.BindTextInput
M.BindTextInput = function(ctx, editBox, ...)
    contexts[editBox] = ctx
    return bindText(ctx, editBox, ...)
end
local import, box, card = OpenImport()
M.BindTextInput = bindText
local progress = Progress(card)
local db = M.EnsureDB()
local oldWidth, newWidth = db.player.width, db.player.width + 19
local harness = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
local source = harness.Literal({ addon = "MSUF", fmt = 2, schema = 600, kind = "unitframe", payload = { player = { width = newWidth } } })
local begun, steps, stepCheck = 0, 0, nil
local begin = core.ProfileImportReview.BeginImport
core.ProfileImportReview.BeginImport = function(...)
    begun = begun + 1
    local job, why, stage = begin(...)
    if not job then return nil, why, stage end
    local step = job.Step
    job.Step = function(self)
        steps = steps + 1
        if stepCheck then stepCheck() end
        return step(self)
    end
    return job
end

-- Stubs only expose a widget's own shown bit. Native visibility includes parents.
local function Visible(widget)
    while widget do
        if not widget:IsShown() then return false end
        widget = widget:GetParent()
    end
    return true
end
local function CheckPercent(meter, expected)
    -- Finish the menu's visual interpolation without advancing a profile job.
    meter.motion:Stop()
    assert(meter.bar:GetValue() == expected and meter.percent:GetText() == expected .. "%",
        "progress label and bar disagree at " .. expected .. "%")
    assert(not meter.motion:GetScript("OnUpdate"), "settled progress kept ticking")
end
local function CheckPaste()
    local scroll = box:GetParent()
    local host = scroll:GetParent()
    local paste = assert(Progress(host), "profile input is missing paste feedback")
    assert(paste.percent and progress.percent and not paste.spinner and not progress.spinner, "missing percent display")
    assert(not Visible(paste) and not Visible(progress))
    local _, anchor, point, _, y = paste:GetPoint()
    assert(anchor == host and point == "BOTTOMLEFT" and y < 0, "progress covers the profile string")
    local raw = "MSUFS3:" .. string.rep("A", 40000) .. "\r\nMSUF3:" .. string.rep("B", 8000) .. "\r\nMSUFSKIN:" .. string.rep("C", 2000)
    local changes, scrollWrites, textWrites, offset = 0, 0, 0, 0
    -- The widget model does not derive focus or viewport height from input and anchors.
    local hasFocus, getHeight = box.HasFocus, scroll.GetHeight
    local focused = true
    box.HasFocus = function() return focused end
    scroll.GetHeight = function() return 120 end
    local changed = M.ProfileWorkbenchUI.ImportChanged
    local setVerticalScroll, getVerticalScroll = scroll.SetVerticalScroll, scroll.GetVerticalScroll
    M.ProfileWorkbenchUI.ImportChanged = function(value)
        changes = changes + 1
        return changed(value)
    end
    scroll.SetVerticalScroll = function(_, value)
        scrollWrites = scrollWrites + 1
        offset = value
    end
    scroll.GetVerticalScroll = function() return offset end

    box:SetFocus()
    local function Key(event,key) MenuWorld.FireScript(box,event,key) end
    Key("OnKeyDown","LCTRL")
    assert(not Visible(paste), "Ctrl alone showed paste progress")
    Key("OnKeyDown","C")
    assert(not Visible(paste), "copy left paste feedback running")
    Key("OnKeyDown","RCTRL")
    Key("OnKeyUp","RCTRL")
    assert(not Visible(paste), "unreleased modifier feedback")
    Key("OnKeyDown","LCTRL")
    Key("OnKeyDown","V")
    assert(Visible(paste), "missing pre-paste status")
    CheckPercent(paste, 0)
    Drain()
    assert(not Visible(paste), "empty clipboard left feedback running")
    Key("OnKeyDown","LCTRL")
    Key("OnKeyDown","V")
    box:SetText(raw)
    MenuWorld.FireScript(box, "OnCursorChanged", 0, -300, 1, 12)
    MenuWorld.FireScript(box, "OnTextChanged", false)
    Key("OnKeyUp","LCTRL")
    assert(Visible(paste), "paste did not start visible feedback")
    local driver = paste.motion
    driver.foldClock.GetSmoothProgress = function() return 0.5 end
    assert(driver:GetScript("OnUpdate"), "paste progress did not animate")(driver, 0)
    assert(paste.bar:GetValue() == 25 and paste.percent:GetText() == "25%", "motion did not follow the completed work")
    CheckPercent(paste, 50)
    assert(M.profileImportString == raw and box:GetText() == raw, "paste changed the raw Suite separators")
    MenuWorld.FireScript(box, "OnTextChanged", true)
    MenuWorld.FireScript(box, "OnCursorChanged", 0, -450, 1, 12)
    MenuWorld.FireScript(box, "OnCursorChanged", 0, -600, 1, 12)
    assert(changes == 1 and scrollWrites == 0, "paste repeated the text notification or scrolled inline")
    assert(begun == 0 and steps == 0 and not progress:IsShown() and db.player.width == oldWidth,
        "paste started the import job")
    mw:RunTimers(1)
    assert(paste:IsShown() and scrollWrites == 0, "paste feedback could not paint before caret scroll")
    Until(function() return scrollWrites == 1 end)
    assert(Visible(paste) and paste.label:GetText():find(tostring(#raw), 1, true), "missing received byte count")
    CheckPercent(paste, 100)
    assert(offset == 612 - scroll:GetHeight(), "paste did not follow the final caret position")
    Drain()
    assert(not paste:IsShown() and scrollWrites == 1, "paste left stale feedback or repeated its cursor write")

    focused = false
    box:ClearFocus()
    MenuWorld.FireScript(box, "OnEditFocusLost")
    local setText = box.SetText
    box.SetText = function(self, value)
        textWrites = textWrites + 1
        return setText(self, value)
    end
    M.RequestRefresh(assert(contexts[box], "profile input was not bound"), "profile-paste-test")
    Drain()
    assert(textWrites == 0 and box:GetText() == raw and M.profileImportString == raw,
        "menu refresh rewrote the unchanged long text")
    box.SetText = setText

    Text(box, raw .. "DDEEFF")
    MenuWorld.FireScript(box, "OnCursorChanged", 0, -800, 1, 12)
    assert(Visible(paste), "bulk input without a key did not show progress")
    MenuWorld.FireScript(host, "OnHide")
    Drain()
    assert(not paste:IsShown() and scrollWrites == 1, "hidden editor ran a stale paste callback")
    local reduced = M.Theme.ReducedMotionEnabled
    M.Theme.ReducedMotionEnabled = function() return true end
    Text(box, raw)
    assert(paste.bar:GetValue() == 50 and not paste.motion:GetScript("OnUpdate"), "reduced motion was ignored")
    Text(box, raw .. "x")
    Drain()
    assert(not paste:IsShown() and paste.bar:GetValue() ~= 100, "a superseded paste reported completion")
    M.Theme.ReducedMotionEnabled = reduced
    M.ProfileWorkbenchUI.ImportChanged = changed
    scroll.SetVerticalScroll, scroll.GetVerticalScroll = setVerticalScroll, getVerticalScroll
    box.HasFocus, scroll.GetHeight = hasFocus, getHeight
end
CheckPaste()

-- The native editor may stop OnChar at its byte limit, omit line breaks
-- from OnChar, or report only the resulting text. The field owns the paste.
local function CheckNativePaste()
    local host = box:GetParent():GetParent()
    local paste = Progress(host)
    local nativeGet, nativeSet, maxBytes = box.GetText, box.SetText, 0
    local previousStatus, warnings, writes = M.ShowStatusFeedback, 0, 0
    M.ShowStatusFeedback = function(message)
        if message == "Could not paste the complete profile. The previous text was kept." then warnings = warnings + 1 end
    end
    box.GetMaxBytes = function() return maxBytes end
    box.SetMaxBytes = function(_, limit) maxBytes = limit end
    box.SetText = function(self, value)
        writes = writes + 1
        nativeSet(self, value)
        MenuWorld.FireScript(self, "OnTextChanged", false)
    end
    local function Paste(raw, mode, delayed)
        box:SetFocus()
        writes = 0
        local onChar = box:GetScript("OnChar")
        local length = #raw
        if onChar and mode ~= "text" then
            local bytes = 0
            for char in raw:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
                local accepted = maxBytes == 0 or bytes + #char <= maxBytes
                if accepted then
                    bytes = bytes + #char
                    if bytes < 256 then nativeSet(box, raw:sub(1, bytes)) end
                elseif mode == "accepted" then break end
                if mode ~= "skip-lines" or not char:find("[\r\n]") then onChar(box, char) end
            end
            length = bytes
        end
        nativeSet(box, raw:sub(1, length))
        if not delayed then MenuWorld.FireScript(box, "OnTextChanged", true) end
    end
    local function Check(raw, mode)
        Paste(raw, mode)
        Drain()
        assert(nativeGet(box) == raw and M.profileImportString == raw,
            "valid paste disappeared: " .. raw:sub(1, 7) .. " / " .. mode)
        assert(warnings == 0 and writes == 0 and maxBytes == 0, "native text was rejected or rewritten")
        assert(not Visible(paste) and import:IsEnabled() and Control("export.generate"):IsEnabled())
        assert(begun == 0 and steps == 0 and prompts == 0 and db.player.width == oldWidth, "paste applied a profile")
    end
    local raw = "MSUFS3:MSUF3:" .. string.rep("a", 90000) .. "\r\nMSUFM1:MSUF3:\195\137\233\155\170\r\nMSKIN1:" .. string.rep("b", 35000)
    local large = "MSUFS2:MSUF3:" .. string.rep("a", 220000) .. "\nMSUFM1:" .. string.rep("b", 30000)
    local unicode = "MSUFM2:" .. string.rep("a", 94) .. "\195\137\233\155\170" .. string.rep("x", 300)
    for _, mode in ipairs({ "accepted", "skip-lines", "all", "text" }) do
        Check(raw, mode)
        Check(large, mode)
        Check(unicode, mode)
        Check("MSKIN1:" .. string.rep("k", 340), mode)
        Check("MSUF3:" .. string.rep("a", 200), mode)
    end
    local corpus = dofile(root .. "/tools/profile_corpus_golden.lua")
    Check(corpus.ReadImportFixture(root, "tools/fixtures/profiles/imports/hist_2026-08-06_msuf3_full_schema1.txt"), "accepted")
    local limit = core.ProfileIOImportLimits.encodedBytes
    assert(box.maxLetters > limit, "native truncation must remain detectable above the profile limit")
    for n = 127, 129 do Check(source .. string.rep(" ", n - #source), "accepted") end
    Check("MSUF3:test", "text")
    Check("prefix" .. string.rep("x", 400), "accepted")
    -- Editing a partial string must not erase the field before the decoder sees it.
    Check("MSUFS3:MSUF3:" .. string.rep("m", 500) .. "\nMSUFM1:joinedMSKIN1:missing", "accepted")
    Paste(raw, "accepted")
    MenuWorld.FireScript(box, "OnEditFocusLost")
    MenuWorld.FireScript(host, "OnHide")
    Drain()
    assert(nativeGet(box) == raw and M.profileImportString == raw and not Visible(paste))
    Paste(large, "accepted")
    assert(core.Util.InCombat("PLAYER_REGEN_DISABLED"))
    M.MenuRuntime:Quiesce("combat")
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    M.MenuRuntime:Resume("test")
    assert(nativeGet(box) == large and M.profileImportString == large and M.MenuRuntime:PendingTaskCount() == 0)
    Paste(raw, "accepted")
    Paste(unicode, "accepted")
    Drain()
    assert(nativeGet(box) == unicode and M.profileImportString == unicode, "two consecutive pastes were spliced")
    core.ProfileIOImportLimits.encodedBytes = 2048
    local boundary = string.rep("x", 2048)
    Check(boundary, "accepted")
    Paste(boundary .. "x", "accepted")
    Drain()
    assert(warnings == 1 and writes == 1 and nativeGet(box) == boundary and M.profileImportString == boundary,
        "oversized paste replaced the last complete text")
    for _, action in ipairs({ "OnEditFocusLost", "OnEnterPressed", "import" }) do
        Paste(boundary .. "x", "accepted", true)
        if action == "import" then
            assert(not import:Click(), "oversized native paste started an import before OnTextChanged")
        else
            MenuWorld.FireScript(box, action)
        end
        MenuWorld.FireScript(box, "OnTextChanged", true)
        Drain()
        assert(nativeGet(box) == boundary and M.profileImportString == boundary and writes == 1,
            "oversized text replaced the previous draft on " .. action)
    end
    core.ProfileIOImportLimits.encodedBytes = limit
    assert(warnings == 4 and begun == 0, "oversize warning was missing or duplicated")
    local secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
    local previous = env.issecretvalue
    env.issecretvalue = secrets.IsSecret
    local path = (baseline or root) .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Public/MSUF_Menu2_Profiles.lua"
    local stop = secrets.Watch(path, { strict = true })
    box.GetText = function() return secrets.New("string") end
    MenuWorld.FireScript(box, "OnTextChanged", true)
    MenuWorld.FireScript(box, "OnEditFocusLost")
    assert(#stop() == 0 and M.profileImportString == boundary, "restricted paste text reached the draft")
    env.issecretvalue, box.GetText = previous, nativeGet
    -- A replacement sharing the old prefix arrives just before the old job would apply.
    local prefix = source .. string.rep(" ", 128 - #source)
    for _, key in ipairs({ "V", "INSERT", false }) do
        Text(box, prefix)
        Drain()
        assert(import:Click())
        Until(function() return steps == 3 end)
        assert(db.player.width == oldWidth and progress:IsShown())
        if key then
            local shift = env.IsShiftKeyDown
            env.IsShiftKeyDown = function() return key == "INSERT" end
            if key == "V" then MenuWorld.FireScript(box, "OnKeyDown", "LCTRL") end
            MenuWorld.FireScript(box, "OnKeyDown", key)
            env.IsShiftKeyDown = shift
            assert(not progress:IsShown(), "paste key left the old import active")
        end
        local replacement = prefix .. string.rep("x", 400)
        Paste(replacement, "accepted", true)
        Drain()
        assert(steps == 3 and prompts == 0 and not progress:IsShown() and db.player.width == oldWidth,
            "new paste let the old import apply")
        MenuWorld.FireScript(box, "OnTextChanged", true)
        Drain()
        assert(box:GetText() == replacement and M.profileImportString == replacement)
        begun, steps = 0, 0
    end
    box.GetText, box.SetText = nativeGet, nativeSet
    box.GetMaxBytes, box.SetMaxBytes = nil, nil
    M.ShowStatusFeedback = previousStatus
end
CheckNativePaste()

-- Model native selection replacement. Only GetText materializes a pending
-- segment, so even the negative control never builds a string per character.
local function CheckBufferedPaste()
    -- The extra OnChar calls bound native layout work. Keep one final full write.
    local fire = MenuWorld.FireScript
    local get, set, getCursor, setCursor = box.GetText, box.SetText, box.GetCursorPosition, box.SetCursorPosition
    local clearFocus, feedback, warnings = box.ClearFocus, M.ShowStatusFeedback, 0
    local data, first, last, suffix, cursor, longest, writes, restricted, truncate
    box.GetText = function(self)
        if data then return data:sub(first, last) .. suffix end
        return get(self)
    end
    box.GetCursorPosition = function() return restricted or cursor end
    box.SetCursorPosition = function(_, value) cursor = value end
    box.ClearFocus = function(self)
        clearFocus(self)
        fire(self, "OnEditFocusLost")
    end
    box.SetText = function(self, value)
        if data and value == "" then
            first, suffix = last + 1, ""
        else
            data, writes = nil, writes + 1
        end
        if truncate and value ~= "" then
            value, truncate = value:sub(1, -2), false
        end
        set(self, value)
        fire(self, "OnTextChanged", false)
    end
    M.ShowStatusFeedback = function(message)
        if message == "Could not paste the complete profile. The previous text was kept." then warnings = warnings + 1 end
    end
    local function Paste(raw, finish, tail)
        local old = "previous draft" .. (tail or "")
        box:SetFocus()
        set(box, old)
        fire(box, "OnTextChanged", true)
        fire(box, "OnEditFocusGained")
        Drain()
        fire(box, "OnKeyDown", "LCTRL")
        fire(box, "OnKeyDown", "V")
        local onChar = box:GetScript("OnChar")
        truncate = finish == "truncate"
        data, first, last, suffix, longest, writes = raw, 1, 0, tail or "", 0, 0
        for char in raw:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            last = last + #char
            cursor = last - first + 1
            if cursor > longest then longest = cursor end
            if onChar and char ~= "\r" and char ~= "\n" then onChar(box, char) end
        end
        set(box, box:GetText())
        data = nil
        fire(box, "OnTextChanged", true)
        assert(M.profileImportString == old or M.profileImportString == raw .. (tail or ""), "partial draft escaped")
        if finish == "import" then
            assert(not import:Click(), "oversized buffered paste imported a previous draft")
        elseif finish and finish ~= "truncate" then fire(box, finish, "V") end
        Drain()
        if not restricted then assert(longest <= 264, "unbounded native paste: " .. longest) end
        local cancel = finish == "OnEscapePressed" or finish == "import" or finish == "truncate"
        local expected = cancel and old or raw .. (tail or "")
        assert(get(box) == expected and M.profileImportString == expected, "buffered paste lost bytes on " .. tostring(finish))
        if not cancel and not restricted then
            assert(writes == 1 and cursor == #raw, "paste must restore exactly once at the insertion point")
        end
        local meter = Progress(box:GetParent():GetParent())
        assert(not meter:IsShown() and (not cancel or meter.motion.channels[1].target < 100), "cancelled paste reported completion")
        assert(Visible(box) and box:GetAlpha() > 0 and box:GetParent():GetScrollChild() == box, "paste hid the profile string")
        assert(begun == 0 and steps == 0 and prompts == 0 and db.player.width == oldWidth)
    end
    local raw = "MSUFS3:MSUF3:" .. string.rep("a", 90000) .. "\r\nMSUFM1:\195\137\233\155\170\r\nMSKIN1:" .. string.rep("b", 35000)
    Paste(raw, "OnKeyUp")
    Paste("MSUFS2:" .. string.rep("x", 4000) .. "\nMSUFM1:test", nil, "\r\n ")
    Paste(string.rep("x", 512), "OnEditFocusLost")
    Paste(string.rep("z", 555), "OnEnterPressed")
    Paste(string.rep("x", 550), "OnEscapePressed")
    assert(warnings == 0)
    local limit = core.ProfileIOImportLimits.encodedBytes
    core.ProfileIOImportLimits.encodedBytes = 2048
    Paste(string.rep("x", 2048), "OnKeyUp")
    Paste(string.rep("x", 2049), "import")
    core.ProfileIOImportLimits.encodedBytes = limit
    assert(warnings == 1, "missing or repeated size warning")
    Paste(raw, "truncate")
    assert(warnings == 2, "truncated restoration went unnoticed")
    local secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
    local previous = env.issecretvalue
    env.issecretvalue = secrets.IsSecret
    local path = (baseline or root) .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Public/MSUF_Menu2_Profiles.lua"
    restricted = secrets.New("number")
    local stop = secrets.Watch(path, { strict = true })
    Paste(string.rep("x", 550), "OnKeyUp")
    assert(#stop() == 0 and writes == 0, "restricted cursor must leave native input alone")
    env.issecretvalue, M.ShowStatusFeedback = previous, feedback
    box.GetText, box.SetText, box.GetCursorPosition, box.SetCursorPosition, box.ClearFocus = get, set, getCursor, setCursor, clearFocus
end
CheckBufferedPaste()

local function CheckVisibleEditor()
    local scroll = box:GetParent()
    local function CheckViewport()
        local _, anchor, point = box:GetPoint()
        assert(Visible(box) and box:GetAlpha() > 0 and box:IsEnabled(), "hidden or disabled profile text")
        assert(anchor == scroll and point == "TOPLEFT" and scroll:GetScrollChild() == box, "profile text left the scroll viewport")
    end
    CheckViewport()
    local record, target = M.RuntimeControlCatalog.ResolveExactTarget("profiles", {
        controlId = box._msuf2RuntimeControlRecord.controlId,
    })
    assert(target == box and record.anchor == box._msuf2Title and record.anchor:IsVisible(), "profile string search lost its visible target")
    local export, kind = core.PublicGlobals.MSUF_ExportSelectionToString, M.profileExportKind
    local raw = "MSUF3:" .. string.rep("A", 102000)
    local highlight, highlights = box.HighlightText, 0
    box.HighlightText = function(self, ...)
        highlights = highlights + 1
        return highlight(self, ...)
    end
    core.PublicGlobals.MSUF_ExportSelectionToString = function() return raw end
    env.MSUF_ExportSelectionToString = core.PublicGlobals.MSUF_ExportSelectionToString
    M.profileExportKind = "all"
    assert(Control("export.generate"):Click() == true)
    CheckViewport()
    assert(box:GetText() == raw and box:HasFocus() and highlights == 1, "export did not select the complete visible profile")
    assert(core.Util.InCombat("PLAYER_REGEN_DISABLED"))
    assert(not Control("export.generate"):Click() and box:GetText() == raw and highlights == 1, "blocked export changed the input")
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    core.PublicGlobals.MSUF_ExportSelectionToString, env.MSUF_ExportSelectionToString = export, export
    M.profileExportKind, box.HighlightText = kind, highlight
    Drain()
end
CheckVisibleEditor()

Text(box, source)
local started = clock
-- Each step runs in a turn of its own on the running import, its progress shown.
local stepInTurn
stepCheck = function()
    stepInTurn = stepInTurn ~= false and stepping ~= nil and stepping.running == true and progress:IsShown()
end
assert(import:Click() == true, "click did not queue import")
assert(progress and progress:IsShown() and not import:IsEnabled(), "import did not show and lock progress immediately")
CheckPercent(progress, 0)
assert(begun == 0 and steps == 0 and db.player.width == oldWidth, "import ran in the click")
assert(MenuWorld.FireScript(import, "OnClick", "LeftButton") == false, "reentrant import click accepted")
Until(function() return begun == 1 end)
assert(steps == 0 and db.player.width == oldWidth, "constructor and first phase shared a timer")
Until(function() return steps == 1 end)
assert(progress:IsShown() and db.player.width == oldWidth, "first phase did not show detached progress")
CheckPercent(progress, 25)
assert(progress.label:GetText():find(string.format("%.1f s", clock - started), 1, true), "elapsed time did not update")
for step = 2, 4 do
    Until(function() return steps == step end)
    assert(progress:IsShown() and import:IsEnabled() == (step == 4), "progress delayed or unlocked the import")
    CheckPercent(progress, step * 25)
end
Until(function() return not progress:IsShown() end)
assert(import:IsEnabled() and db.player.width == newWidth and prompts == 1, "completed import did not apply and restore controls")
assert(M.profileImportString == source and box:GetText() == source, "completed import discarded the input")
stepCheck = nil
assert(stepInTurn == true, "an import step ran outside its turn, not running or without progress")
Drain()

local function CancelAfterStart(cancel)
    import, box, card = OpenImport()
    progress = assert(Progress(card))
    Text(box, source)
    local before = steps
    assert(import:Click() == true)
    Until(function() return steps > before end)
    cancel()
    local after = steps
    Drain()
    assert(not progress:IsShown() and import:IsEnabled() and steps == after and prompts == 1, "cancelled job ran or retained the busy state")
    assert(progress.motion.channels[1].target < 100, "cancelled job reported success")
end
CancelAfterStart(function() Text(box, "changed input") end)
CancelAfterStart(function()
    box:SetText("replaced input")
    MenuWorld.FireScript(box, "OnTextChanged", false)
end)
CancelAfterStart(function() assert(mw:Select("home") ~= false) end)
CancelAfterStart(function()
    mw.world.widgets:EnterCombat()
    mw.world.widgets:LeaveCombat()
end)
assert(M.Open("profiles") ~= false)
Drain()
local originalName = env.MSUF_ActiveProfile
CancelAfterStart(function() env.MSUF_ActiveProfile = "Other profile" end)
env.MSUF_ActiveProfile = originalName
CancelAfterStart(function() M.HideSlashMenuAndMinibar(M.frame) end)
assert(M.Open("profiles") ~= false)
Drain()
-- A step whose turn ended in a raise: the import stops in that tick, its progress lock goes and nothing stays queued.
CancelAfterStart(function()
    skipStep = true
    Until(function() return not progress:IsShown() end)
    assert(not skipStep and import:IsEnabled() and M.MenuRuntime:PendingTaskCount() == 0,
        "an import step that raised kept the import running or queued")
end)

import, box, card = OpenImport()
progress = assert(Progress(card))
local suiteCalls = 0
local oldSuite = core.SuiteLink.Profiles
core.SuiteLink.Profiles = function()
    return { ImportModule = function(text)
        assert(text == "MSUFM2:legacy")
        suiteCalls = suiteCalls + 1
        return true
    end }
end
Text(box, "MSUFM2:legacy")
assert(import:Click() == true and suiteCalls == 1 and not progress:IsShown(), "older Suite API lost its synchronous fallback")
core.SuiteLink.Profiles = function()
    return { BeginImport = function(text, name)
        assert(text == "MSUFM2:staged" and name == nil)
        return {
            completed = 0, total = 2, phase = "validate",
            Step = function(self)
                self.completed = self.completed + 1
                suiteCalls = suiteCalls + 1
                if self.completed == 2 then return true, true end
                self.phase = "apply"
                return false
            end,
        }
    end }
end
Text(box, "MSUFM2:staged")
assert(import:Click() == true and suiteCalls == 1 and progress:IsShown(), "staged Suite bypassed progress")
Until(function() return suiteCalls == 2 end)
assert(progress:IsShown())
CheckPercent(progress, 50)
Until(function() return suiteCalls == 3 end)
assert(progress:IsShown() and import:IsEnabled(), "Suite job did not settle")
CheckPercent(progress, 100)
assert(import:Click() == true, "completion feedback blocked a new import")
CheckPercent(progress, 0)
Drain()
assert(suiteCalls == 5 and not progress:IsShown(), "previous completion affected the next import")
-- The final phase can synchronously trigger Menu2 hide through a profile
-- lifecycle notification. The completed import must still explain the restart.
local commitsToBlizzard, clickInProgress, staged = 0, false, core.Client.SupportsBlizzardEditMode
local activeLayout, saveFails = "Imported layout", false
local function CommitStaged(layoutName)
    assert(clickInProgress, "profile import committed staged Blizzard settings outside the confirmation click")
    assert(layoutName == "Imported layout", "profile import committed a different Blizzard layout")
    if layoutName ~= activeLayout then return false, "layout_changed" end
    if saveFails then return false end
    commitsToBlizzard = commitsToBlizzard + 1
    staged = false
    return true
end
local reloadPrompt
M.ShowPrompt = function(id, spec)
    assert(id == "MSUF2_IMPORT_RELOAD_PROMPT", tostring(id))
    reloadPrompt = ShowPrompt(id, spec)
    return reloadPrompt
end
-- The client's shared button strings. The import offers "Reload" (RELOAD) like every menu reload prompt (N11).
env.RELOAD, env.OKAY = "Reload", "Okay"
local reloads = 0
env.ReloadUI = function()
    assert(clickInProgress and reloadPrompt:IsShown(), "ReloadUI must be called by the click before the dialog closes")
    assert(not staged, "ReloadUI called with unsaved imported settings")
    reloads = reloads + 1
end
local function ClickPrompt(index)
    clickInProgress = true
    reloadPrompt._msufPromptButtons[index]:Click()
    clickInProgress = false
end
if core.Client.SupportsBlizzardEditMode then
    core.PublicGlobals.MSUF_BlizzardEditMode_StagedLayoutName = function() return staged and activeLayout end
    env.MSUF_BlizzardEditMode_CommitStaged = CommitStaged
    core.PublicGlobals.MSUF_BlizzardEditMode_CommitStaged = CommitStaged
end
local commits = 0
core.SuiteLink.Profiles = function()
    return { BeginImport = function(text, name)
        assert(text == "MSUFS3:staged" and name == "Imported Suite")
        return {
            completed = 0, total = 2, phase = "validate",
            Step = function(self)
                self.completed = self.completed + 1
                if self.completed == 1 then self.phase = "apply" return false end
                commits = commits + 1
                M.HideSlashMenuAndMinibar(M.frame)
                assert(MenuWorld.FireScript(import, "OnClick", "LeftButton") == false, "hide allowed a reentrant commit")
                return true, true
            end,
        }
    end }
end
Text(box, "MSUFS3:staged")
assert(import:Click() == false and M.profileImportCreateNew == true, "full Suite import lost its new-name requirement")
Drain()
import, box, card = OpenImport()
progress = assert(Progress(card))
local name = Control("import.new.profile.name")
name:SetFocus()
MenuWorld.FireScript(name, "OnEditFocusGained")
Text(name, "Imported Suite")
name:ClearFocus()
MenuWorld.FireScript(name, "OnEditFocusLost")
Control("export.kind")._msuf2OnValueChanged("castbar")
Drain()
assert(name:GetText() == "Imported Suite" and box:GetText() == "MSUFS3:staged" and commits == 0,
    "changing the export kind after blur lost the import draft")
name:SetFocus()
MenuWorld.FireScript(name, "OnEditFocusGained")
Text(name, "Discard this edit")
MenuWorld.FireScript(name, "OnEscapePressed")
MenuWorld.FireScript(name, "OnEditFocusLost")
assert(name:GetText() == "Imported Suite" and commits == 0, "Escape did not restore the pending profile name")
-- Escape restores the original text programmatically, even after the job has started.
Text(name, "Previous name")
name:SetFocus()
MenuWorld.FireScript(name, "OnEditFocusGained")
Text(name, "Imported Suite")
assert(import:Click() == true)
MenuWorld.FireScript(name, "OnEscapePressed")
MenuWorld.FireScript(name, "OnEditFocusLost")
Drain()
assert(commits == 0 and import:IsEnabled() and name:GetText() == "Previous name",
    "Escape restored the name but the import still used the discarded name")
do
    Text(name, "Imported Suite")
    assert(import:Click() == true)
    local secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
    local previous, get = env.issecretvalue, name.GetText
    env.issecretvalue = secrets.IsSecret
    local path = (baseline or root) .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Public/MSUF_Menu2_Profiles.lua"
    local stop = secrets.Watch(path, { strict = true })
    name.GetText = function() return secrets.New("string") end
    Drain()
    local violations = stop()
    env.issecretvalue, name.GetText = previous, get
    assert(#violations == 0 and commits == 0 and import:IsEnabled(), "restricted name reached the import")
end
Text(name, "Previous name")
name:SetFocus()
MenuWorld.FireScript(name, "OnEditFocusGained")
Text(name, "Imported Suite")
assert(import:Click() == true)
Until(function() return not progress:IsShown() end)
assert(commits == 1 and commitsToBlizzard == 0 and M.profileImportNewName == "" and name:GetText() == "", "quiescing during commit swallowed or repeated completion")
assert(not name:HasFocus(), "successful import left the previous name available to Escape")
assert(reloadPrompt and reloadPrompt:IsShown(), "completed named Suite import did not show restart instructions")
assert(reloads == 0, "import reloaded without a click")
if staged then
    assert(reloadPrompt._msufPromptButtons[1]:GetText() == "Apply", "reload was offered before staging was committed")
    mw.world.widgets:EnterCombat()
    ClickPrompt(1)
    assert(commitsToBlizzard == 0 and reloadPrompt:IsShown(), "combat committed staged settings or discarded the confirmation")
    mw.world.widgets:LeaveCombat()
    activeLayout = "Other layout"
    ClickPrompt(1)
    local recovery = reloadPrompt._msufPromptText:GetText()
    assert(commitsToBlizzard == 0 and recovery:find("Switch back", 1, true) and recovery:find("Imported layout", 1, true),
        "layout switch changed the consent target or failed to explain how to recover")
    activeLayout, saveFails = "Imported layout", true
    ClickPrompt(1)
    assert(reloads == 0 and commitsToBlizzard == 0 and staged and reloadPrompt:IsShown(),
        "failed save did not keep the imported settings and confirmation for retry")
    saveFails = false
    ClickPrompt(1)
    assert(reloads == 0 and commitsToBlizzard == 1 and reloadPrompt:IsShown(),
        "Apply did not commit once before offering reload")
end
local reloadText = reloadPrompt._msufPromptText:GetText()
assert(reloadText:find("Imported profile 'Imported Suite'.", 1, true) and reloadText:sub(-11) == "Reload now?"
    and reloadPrompt._msufPromptButtons[1]:GetText() == M.Tr("Reload")
    and reloadPrompt._msufPromptButtons[2]:GetText() == M.Tr("Not now"),
    "the import must say why and ask \"Reload now?\" with Reload and Not now: " .. tostring(reloadText))
local previousCommitCount = commitsToBlizzard
mw.world.widgets:EnterCombat()
ClickPrompt(1)
assert(reloads == 0 and reloadPrompt:IsShown(), "reload was attempted in combat")
mw.world.widgets:LeaveCombat()
ClickPrompt(1)
assert(reloads == 1 and commitsToBlizzard == previousCommitCount and reloadPrompt:IsShown(),
    "reload should perform no save work and remain retryable if the native call returns")
-- Escape answers "Not now": the imported profile stays saved and live without a reload.
reloadPrompt:GetScript("OnKeyDown")(reloadPrompt, "ESCAPE")
assert(reloads == 1 and not reloadPrompt:IsShown(), "Escape (Not now) triggered a reload or left the prompt open")
assert(M.Open("profiles") ~= false)
Drain()

import, box, card = OpenImport()
progress = assert(Progress(card))
core.SuiteLink.Profiles = function()
    return { BeginImport = function()
        return {
            completed = 0, total = 2, phase = "validate",
            Step = function() error("injected profile step error") end, -- raise: import
        }
    end }
end
Text(box, "MSUFM2:error")
-- Switch back to current profile mode to reach the injected module error.
Control("import.create.new.mode"):Click()
Drain()
-- Child import-raise: a step that raises is not caught. Here MSUF.RunEach walks its item in this turn, so the raise
-- leaves the timer turn; on the client the turn ends there and the tick stops the import (the case above).
if case == "import-raise" then
    assert(import:Click() == true)
    Until(function() return not progress:IsShown() end)
    error("the import step did not raise")
end
core.SuiteLink.Profiles = oldSuite

if flavor == "Forever" then
    local retailSource
    for _, child in ipairs({ card:GetChildren() }) do
        local label = child._msuf2Label
        if label and label:GetText() == "Old profile is from Retail" then retailSource = child end
    end
    assert(retailSource, "legacy source switch missing")
    local nameField = Control("import.new.profile.name")
    local createNew = Control("import.create.new.mode")
    local hadCreateNew = createNew:GetChecked()
    if not hadCreateNew then
        createNew:Click()
        Drain()
    end
    assert(nameField:IsVisible(), "create-new mode did not show the name field")
    local _, _, _, _, nameTop = nameField._msuf2Title:GetPoint()
    local _, _, _, _, createTop = createNew:GetPoint()
    local _, _, _, _, retailTop = retailSource:GetPoint()
    assert(retailTop < createTop - createNew:GetHeight() and retailTop - retailSource:GetHeight() > nameTop,
        "the old Retail source switch overlaps the import mode or the profile name")
    if not hadCreateNew then
        createNew:Click()
        Drain()
    end
    local old = harness.Literal({ addon = "MSUF", fmt = 2, schema = 1, kind = "all",
        payload = { auras2 = { perUnit = { target = { overrideBlacklist = true,
            blacklist = { buffs = { spells = { ["299991"] = true } } } } } } },
    })
    Text(box, old)
    retailSource:Click()
    assert(retailSource:GetChecked(), "legacy source switch did not select Retail")
    assert(import:Click() == true)
    assert(not retailSource:IsEnabled(), "legacy source switch remained enabled during staging")
    Until(function() return not progress:IsShown() end)
    local stored = M.EnsureDB()._msufAuraClients
    assert(stored and stored.clients.Mainline.auras2.perUnit.target.blacklist.buffs.spells["299991"],
        "legacy source was lost between the import control and staged job")
    Text(box, source)
    assert(not retailSource:GetChecked(), "legacy source followed an unrelated new paste")
end

-- A refused import says why on the page, for the current profile, a new one and the review: the chat line can hide behind the menu.
-- That holds for a broken text, and for a good one with a name that is too long or while a variant is being edited.
local function CheckRefusals()
    local broken = "Import failed: this text is incomplete or not an MSUF profile. Copy the whole text and paste it again."
    local editing = "Import failed: finish editing the variant first"
    local long = "That profile name is too long. Choose a shorter one."
    local V = core.ProfileVariants
    local show, chat, wasNew = M.ShowStatusFeedback, env.print, M.profileImportCreateNew
    local page, said = {}, {}
    M.ShowStatusFeedback = function(text) page[#page + 1] = text end
    env.print = function(text) said[#said + 1] = text end
    for _, case in ipairs({
        { control = "import.execute", lines = 1, reason = broken },
        { control = "import.execute", lines = 1, reason = broken, name = "Refused" },
        { control = "import.review", lines = 0, reason = broken },
        { control = "import.execute", lines = 1, reason = long, name = ("x"):rep(81) },
        -- The guard of every profile change says first how to go on.
        { control = "import.execute", lines = 2, reason = editing },
        { control = "import.execute", lines = 2, reason = editing, name = "Refused" },
    }) do
        local reason = case.reason
        local label = case.control .. " " .. (case.name or "current profile") .. (reason == editing and " while editing a variant" or "")
        M.profileImportCreateNew = case.name ~= nil
        M.RequestRefresh(assert(contexts[box]), "profile-refusal-test")
        Drain()
        if case.name then Control("import.new.profile.name"):SetText(case.name) end
        Text(box, reason == broken and "MSUF3:broken" or source)
        if reason == editing then
            assert(V.Replace(env.MSUF_DB, { version = 1, entries = { { name = "Editing", conditions = {}, patch = {} } } }))
            assert(V.BeginRecording("Editing"))
        end
        page, said = {}, {}
        Control(case.control):Click()
        Drain()
        if reason == editing then
            V.CancelRecording()
            env.MSUF_DB.profileVariants = nil
        end
        assert(#page == 1 and page[1] == reason, label .. ": the page says " .. table.concat(page, " / "))
        assert(#said == case.lines and (case.lines == 0 or said[#said]:find(reason, 1, true)), label .. ": the chat says " .. table.concat(said, " / "))
        assert(not (case.name and env.MSUF_GlobalDB.profiles[case.name]), label .. ": a refused import made a profile")
    end
    M.ShowStatusFeedback, env.print, M.profileImportCreateNew = show, chat, wasNew
end
CheckRefusals()

local function CheckTransfers()
    M.RequestRefresh(assert(contexts[box]), "profile-transfer-test")
    Drain()
    local general = Control("import.export.general.macros")
    for _, suffix in ipairs({ "general.macros", "character.macros", "bindings" }) do
        local widget = Control("import.export." .. suffix)
        local _, target = M.RuntimeControlCatalog.ResolveExactTarget("profiles", {
            controlId = widget._msuf2RuntimeControlRecord.controlId,
        })
        assert(target == widget and widget:IsVisible(), "profile transfer search target missing: " .. suffix)
    end
    local character = Control("import.export.character.macros")
    local bindings = Control("import.export.bindings")
    local export, create = Control("export.generate"), Control("import.create.new.mode")
    local active, reads, writes, offers = env.MSUF_ActiveProfile, 0, 0, 0
    local max, rows = 3, {
        [1] = { "General", 134400, "#showtooltip\n/say hello" }, [2] = { "Keep", 17, "/say old" },
        [4] = { "Char", 23, "/say character" },
    }
    env.MAX_ACCOUNT_MACROS, env.MAX_CHARACTER_MACROS = max, 1
    env.Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = max, MAX_CHARACTER_MACROS = 1 } }
    env.C_Macro = { GetSelectedMacroIcon = function(i) return rows[i][2] end }
    local a, c = 2, 1
    env.GetNumMacros = function() reads = reads + 1 return a, c end
    env.GetMacroInfo = function(i) return rows[i][1], 999, rows[i][3] end
    env.CreateMacro = function(name, icon, body, perCharacter)
        assert(not core.Util.InCombat() and (perCharacter and c < 1 or not perCharacter and a < max))
        if perCharacter then c = c + 1 else a = a + 1 end
        local i = perCharacter and max + c or a
        rows[i], writes = { name, icon, body }, writes + 1
        return i
    end
    local emulator = dofile(root .. "/tools/tests/encoding_util_emulator.lua")
    env.C_EncodingUtil = emulator.New()
    env.Enum.CompressionMethod, env.Enum.CompressionLevel = emulator.CompressionMethod, emulator.CompressionLevel
    local Decode = core.PublicGlobals.MSUF_TryDecodeCompactString
    local Encode = core.PublicGlobals.MSUF_EncodeCompactTableMSUF3
    local consent, reload
    M.ShowPrompt = function(key, spec)
        if key == "MSUF2_IMPORT_MACROS" then consent = spec
        else assert(key == "MSUF2_IMPORT_RELOAD_PROMPT", key) reload = true end
    end
    local function Export(kind)
        M.profileExportKind = kind
        assert(export:Click(), kind)
        return assert(Decode(box:GetText():match("(MSUF[34]:[^\n]+)")), kind)
    end
    assert(not general:GetChecked() and not character:GetChecked())
    assert(not Export("all").macros and reads == 0, "default export read macros")
    general:Click()
    assert(not Export("unitframe").macros and reads == 0, "partial export read macros")
    local full = Export("all")
    assert(full.macros.general[1].icon == 134400 and not full.macros.character and not full.payload.macros)
    assert(not core.ProfileMacroTransfer and not Decode(env.MSUF_ExportSelectionToString("all")).macros,
        "an unrelated export inherited the opt-in")
    character:Click()
    local both = Export("macros")
    assert(both.macros.character[1].name == "Char" and not both.payload and not both.keys)
    assert(not create:IsEnabled() and not Control("import.review"):IsEnabled())
    M.profileImportCreateNew = true
    assert(import:Click() and consent and writes == 0 and not reload, "standalone import did not wait for consent")
    consent = nil
    a, c, rows = 1, 0, { { "keep", 7, "/say local" } }
    assert(import:Click() and consent)
    core.Util.InCombat("PLAYER_REGEN_DISABLED")
    assert(not consent.canAnswer("onAccept") and writes == 0)
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    consent.onAccept()
    assert(writes == 2 and rows[1][3] == "/say local" and rows[2][2] == 134400
        and rows[2][3] == "#showtooltip\n/say hello" and rows[4][1] == "Char")
    assert(import:Click())
    consent.onAccept()
    assert(writes == 2 and env.MSUF_ActiveProfile == active and not reload, "duplicate, full tab or profile mutation")
    consent = nil
    both.macros.character[1].body = string.rep("a", 256)
    Text(box, "MSUFX1:" .. Encode(both))
    assert(not import:Click() and not consent and writes == 2, "malformed macro accepted")
    -- Re-encode malformed records through the same byte-string codec as a real paste.
    local function PasteMacros(list, wanted)
        consent = nil
        Text(box, "MSUFX1:" .. Encode({ kind = "macros", macros = { general = list } }))
        local ok = import:Click()
        assert((ok == true) == wanted and (consent ~= nil) == wanted and writes == 2, "macro validation mismatch")
    end
    local function Row(name, body, icon)
        return { name = name, body = body, icon = icon or 134400 }
    end
    local valid = Row(string.rep("\195\164", 16), string.rep("\240\159\140\159", 255))
    PasteMacros({ valid }, true)
    env.MSUF_ActiveProfile = "Other"
    consent.onAccept()
    env.MSUF_ActiveProfile = active
    assert(writes == 2, "an old macro confirmation wrote to a different profile")
    PasteMacros({ valid }, true)
    core.Util.InCombat("PLAYER_REGEN_DISABLED")
    consent.onAccept()
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    assert(writes == 2, "combat started after prompt validation")
    PasteMacros({ [2] = valid }, false)
    PasteMacros({ valid, valid, valid, valid }, false)
    PasteMacros({ valid, Row(string.rep("x", 17), "") }, false)
    PasteMacros({ Row("macro", "x\0y") }, false)
    PasteMacros({ Row("macro", "", 0) }, false)
    PasteMacros({ Row("macro", "", 1.5) }, false)
    for _, malformed in ipairs({ "\128", "\192\128", "\224\128\128", "\237\160\128", "\240\159", "\244\144\128\128", "\255" }) do
        PasteMacros({ Row("macro", "/say " .. malformed) }, false)
        PasteMacros({ Row(malformed, "") }, false)
    end
    a, c = 0, 0
    M.profileExportKind = "macros"
    assert(not export:Click(), "empty tabs produced a standalone string that cannot be imported")
    assert(not Export("all").macros, "full profile should omit an empty attachment")
    a, c = 2, 1
    -- Filter each tab independently on input, including a malformed tab we did not request.
    character:Click()
    Text(box, "MSUFX1:" .. Encode(both))
    assert(import:Click() and consent and consent.text:find("2") and consent.text:find("0"))
    consent = nil
    character:Click()
    M.profileImportCreateNew = false
    character:Click()
    general:Click()
    local standalone = Export("macros")
    assert(standalone.macros.general and standalone.macros.character, "standalone default must include both tabs")
    local packet = Export("all")
    assert(not packet.macros and create:IsEnabled())
    packet.macros = full.macros
    Text(box, Encode(packet))
    assert(import:Click())
    Drain()
    assert(not consent and reload and writes == 2 and not M.EnsureDB().macros, "unchecked import applied or stored macros")
    reload = nil
    general:Click()
    assert(import:Click() and not general:IsEnabled())
    Drain()
    assert(consent and not reload and general:IsEnabled(), "full profile did not offer macros before reload")
    consent.onCancel()
    assert(reload and writes == 2, "declining macros skipped the reload question")
    consent, reload = nil, nil
    local secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
    local previous = env.issecretvalue
    env.issecretvalue = secrets.IsSecret
    local watch = secrets.Watch(root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Public/MSUF_Menu2_Profiles_Transfer.lua", { strict = true })
    local name = rows[1][1]
    rows[1][1] = secrets.New("string")
    assert(not export:Click())
    rows[1][1] = name
    local violations = watch()
    env.issecretvalue = previous
    assert(#violations == 0, table.concat(violations, "\n"))
    general:Click()
    local suite = {
        Available = function() return true end,
        CaptureBindings = function() return { Q = "ACTIONBUTTON1" } end,
        OfferBindings = function(keys) assert(keys.Q == "ACTIONBUTTON1") offers = offers + 1 return true end,
        Export = function(options)
            assert(options.includeBindings == false)
            return "MSUFS2:" .. env.MSUF_ExportSelectionToString("all") .. "\nMSUFM1:modules"
        end,
    }
    core.SuiteLink.Profiles = function() return suite end
    M.RequestRefresh(assert(contexts[box]), "profile-transfer-test")
    Drain()
    assert(bindings:IsEnabled() and bindings:GetChecked())
    bindings:Click()
    local keys = Export("bindings")
    assert(keys.keys.Q and not keys.macros and not keys.payload and import:Click() and offers == 1)
    assert(not consent and not reload and env.MSUF_ActiveProfile == active)
    character:Click()
    local bundle = Export("suite_all")
    assert(bundle.macros.character and not bundle.macros.general and not core.ProfileMacroTransfer)
    core.SuiteLink.Profiles = oldSuite
end
CheckTransfers()

local script = assert(arg[0], "script path required")
local raise = "profile_import_progress_smoke.lua:" .. Kit.LineOf(script, "-- raise: " .. "import") .. ": injected profile step error"
Kit.Child(script, { root, flavor, baseline or "", "import-raise" }, raise)
print("profile_import_progress_smoke: " .. flavor .. " visible buffered paste, phased Core and Suite imports, percentage, time, cancellation and legacy fallback passed")
