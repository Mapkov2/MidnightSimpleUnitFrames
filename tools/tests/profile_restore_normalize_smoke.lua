local root = assert(arg[1])
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, arg[2] or "Mainline", { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
        MW.InstallNativeUnitInputs(world)
    end })
local W, F, V, db = mw.core.ProfileWorkbench, mw.core.ProfileFields, mw.core.ProfileVariants, mw.M.EnsureDB()
local legacy = assert(W.Snapshot())
legacy.core.general.fontSize = -7
legacy.core.general.barTexture = "MSUF Flat"
legacy.core._msufStateSchema = nil
legacy.core.player.statusTextEnabled = false
legacy.core.player.statusDeadTextEnabled = nil
legacy.core.general.showNavigationIcons = false
local saved = F.CopySnapshot(legacy)
assert(W.ApplySnapshot(legacy, "Legacy restore"))
assert(db.player.statusDeadTextEnabled == false, "saved restore point did not migrate the legacy status master switch")
assert(db.general.barTexture == "Solid", "legacy media name was not repaired")
assert(db.general.showNavigationIcons == false, "restoration overwrote the stored navigation choice")
assert(db.general.fontSize == 14, "saved restore point bypassed legacy font normalization: " .. tostring(db.general.fontSize))
assert(F.Equal(legacy, saved), "normalization mutated the stored restore point")
local current = assert(W.Snapshot())
current.core.profileVariants = { version = 1, entries = {
    { name = "Historical variant", conditions = { manual = true }, patch = {
        { path = { "player", "width" }, value = 281 },
    } },
} }
assert(W.ApplySnapshot(current, "Restore variants"))
assert(db.profileVariants.entries[1].name == "Historical variant", "restoration replaced the historical variants")
local providerRestores = 0
W.RegisterProvider("normalization-order", {
    Capture = function() return { value = 1 } end,
    Restore = function() providerRestores = providerRestores + 1 return true end,
})
local failure = assert(W.Snapshot())
local points = #W.Points()
local normalize = mw.core.ProfileImportReview.PrepareSnapshot
-- Normalization is a direct call: a raise now reaches the error handler, so the stub refuses.
mw.core.ProfileImportReview.PrepareSnapshot = function() return nil, "Deliberate normalization refusal" end
assert(W.ApplySnapshot(failure, "Refused legacy restore") == false)
mw.core.ProfileImportReview.PrepareSnapshot = normalize
assert(providerRestores == 0 and #W.Points() == points, "failed normalization touched providers or restore-point history")
assert(db.general.fontSize == 14, "failed normalization changed the live core")
do -- The two window sizes keep separate controls for the same workbench drafts.
    local Menu = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
    local ui = Menu.Open(root, arg[2] or "Mainline", { page = "profiles", clientScriptBindings = true, nativeButtonLifecycle = true,
        tocMetadata = true, beforeCore = function(world)
            Menu.InstallNativeUnitInputs(world)
            world.env.UIParent:SetSize(1920, 1080)
            world.env.GetPhysicalScreenSize = function() return 1920, 1080 end
        end })
    local M, W, V, db = ui.M, ui.core.ProfileWorkbench, ui.core.ProfileVariants, ui.env.MSUF_DB
    local function Settle(page)
        for _ = 1, 3 do ui.world.widgets:AdvanceTime(.5) ui:RunTimers() end
        assert(M.activeKey == (page or "profiles") and #ui.world.widgets.timers == 0)
    end
    local function Resize(page)
        ui.win.maximizeButton:Click()
        for _ = 1, 10 do
            local anim = ui.win._msuf2WindowLayoutAnim
            if not anim then break end
            Menu.FireScript(anim.driver, "OnUpdate", .15)
        end
        Settle(page)
        assert(not ui.win._msuf2WindowLayoutAnim)
    end
    local function Row(id, enabled)
        local section = M.cache.profiles.sections[id:match("^version%.") and "workbench_versions" or "workbench_display"]
        local entry = section._msuf2CollapsibleEntry
        if not entry.open then entry.header:Click() Settle() end
        assert(M.Widgets.EnsureSectionContent(section))
        local row = assert(section._msuf2ProfileRows["menu2.profile.tools.profiles." .. id], id)
        assert(row.used and row.widget:IsVisible() and row.widget:IsEnabled() == (enabled ~= false), id)
        return row.widget
    end
    local function Type(id, value, cancel)
        local field = Row(id)
        Menu.FireScript(field, "OnEditFocusGained")
        field:SetText(value)
        Menu.FireScript(field, "OnTextChanged", true)
        if cancel then Menu.FireScript(field, "OnEscapePressed") end
        Menu.FireScript(field, "OnEditFocusLost")
        return field
    end
    Settle()
    Type("version.name", "Discard", true)
    Row("version.save"):Click()
    Settle()
    assert(W.Points(true)[1].label == M.Tr("Restore point"))
    Type("version.name", "")
    Row("version.save"):Click()
    Settle()
    assert(W.Points(true)[1].label == "")
    local normal = Type("version.name", "Alpha")
    Resize()
    assert(Row("version.name") ~= normal and Row("version.name"):GetText() == "Alpha")
    Type("version.name", "Beta")
    Resize()
    assert(Row("version.name") == normal)
    Type("version.name", "Cancelled", true)
    local shown = normal:GetText()
    Row("version.save"):Click()
    Settle()
    assert(shown == "Beta" and W.Points(true)[1].label == shown, "restore point draft: " .. shown)

    local function SelectDesk()
        local picker = Row("display.variant")
        picker:Click()
        for _, option in ipairs(ui.world.widgets.frames) do
            if option._msuf2Owner == picker and option._msuf2Value == "Desk" and option:IsVisible() then
                option:Click()
                break
            end
        end
        Settle()
        assert(picker:GetValue() == "Desk")
        return picker
    end
    local original = ui.env.MSUF_ActiveProfile
    assert(V.Replace(db, { version = 1, entries = { { name = "Desk", patch = {}, conditions = {
        display = { minWidth = 1200, minAspect = 1, maxWidth = 3100, maxAspect = 3 },
    } } } }))
    Settle()
    local firstName = Type("display.name", "First")
    Menu.FireScript(firstName, "OnEditFocusGained")
    ui.env.MSUF_GlobalDB.profiles.Other = assert(W.Snapshot()).core
    Resize()
    assert(Row("display.name"):GetText() == "First", "opening the other display editor erased the draft")
    assert(ui.core.PublicGlobals.MSUF_SwitchProfile("Other"))
    M.Refresh()
    Settle()
    assert(Row("display.name"):GetText() == "", "display draft crossed profiles")
    SelectDesk()
    Type("display.width", "2187")
    Type("display.name", "Other layout")
    -- The normal editor last saw the original profile, but the shared draft now belongs to Other.
    M.SelectPage("home")
    Settle("home")
    assert(ui.core.PublicGlobals.MSUF_SwitchProfile(original))
    M.Refresh()
    Settle("home")
    Resize("home")
    M.SelectPage("profiles")
    Settle()
    M.Refresh()
    Settle()
    assert(ui.env.MSUF_DB == db and Row("display.name") == firstName)
    assert(firstName:GetText() == "", "foreign recording name: " .. firstName:GetText())
    assert(Row("display.variant"):GetValue() == "" and Row("display.width", false):GetText() == "0")
    Row("display.save", false)
    Menu.FireScript(firstName, "OnEscapePressed")
    Menu.FireScript(firstName, "OnEditFocusLost")
    assert(firstName:GetText() == "", "Escape revived a previous profile draft")
    Row("display.record"):Click()
    Settle()
    assert(not V.RecordingName() and #db.profileVariants.entries == 1)
    assert(db.profileVariants.entries[1].conditions.display.minWidth == 1200)
    local picker = SelectDesk()
    Resize()
    assert(Row("display.width"):GetText() == "1200")
    local bounds = { width = "1900", aspect = "1.2", maxwidth = "2800", maxaspect = "2.5" }
    for key, value in pairs(bounds) do Type("display." .. key, value) end
    Type("display.name", "Second")
    Resize()
    assert(Row("display.variant") == picker and picker:GetValue() == "Desk")
    for key, value in pairs(bounds) do assert(Row("display." .. key):GetText() == value, key) end
    assert(Row("display.name"):GetText() == "Second")
    Row("display.save"):Click()
    Settle()
    local rule = db.profileVariants.entries[1].conditions.display
    assert(rule.minWidth == 1900 and rule.minAspect == 1.2 and rule.maxWidth == 2800 and rule.maxAspect == 2.5)
    Type("display.name", "Third")
    Resize()
    shown = Row("display.name"):GetText()
    Row("display.record"):Click()
    assert(shown == "Third" and V.RecordingName() == shown and db.profileVariants.entries[2].name == shown)
end

do -- Unsaved sync group and variant choices stay until their own editor saves or chooses another entry.
    local Menu = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
    local ui = Menu.Open(root, arg[2] or "Mainline", { page = "profiles", clientScriptBindings = true, nativeButtonLifecycle = true,
        tocMetadata = true, beforeCore = function(world)
            Menu.InstallNativeUnitInputs(world)
            world.env.UIParent:SetSize(1920, 1080)
            world.env.GetPhysicalScreenSize = function() return 1920, 1080 end
        end })
    local M, env, W = ui.M, ui.env, ui.core.ProfileWorkbench
    local TOOL = "menu2.profile.tools.profiles."
    local function Settle() for _ = 1, 3 do ui.world.widgets:AdvanceTime(.5) ui:RunTimers() end end
    local function Row(sectionKey, key)
        local section = assert(M.cache.profiles.sections[sectionKey], sectionKey)
        local entry = section._msuf2CollapsibleEntry
        if not entry.open then entry.header:Click() Settle() end
        M.Widgets.EnsureSectionContent(section)
        local row = assert(section._msuf2ProfileRows[key], key)
        assert(row.used, key)
        return row.widget
    end
    local function Click(sectionKey, key) Row(sectionKey, key):Click() Settle() end
    --- Chooses `value`, or without one any entry that is not chosen yet.
    local function Pick(sectionKey, key, value)
        local picker = Row(sectionKey, key)
        local now = picker:GetValue()
        picker:Click()
        for _, option in ipairs(ui.world.widgets.frames) do
            local offered = option._msuf2Owner == picker and option:IsVisible() and option._msuf2Value
            if offered and (offered == value or value == nil and offered ~= now) then
                option:Click()
                Settle()
                assert(picker:GetValue() == offered, key .. " did not take the choice")
                return
            end
        end
        error(key .. " offers no " .. tostring(value))
    end
    local function Create(sectionKey, field, button, text)
        local input = Row(sectionKey, field)
        input:SetFocus()
        input:SetText(text)
        Menu.FireScript(input, "OnTextChanged", true)
        input:ClearFocus()
        Click(sectionKey, button)
    end
    local function Cast() return Row("profiles_sync", "sync.module.castbars"):GetChecked() and true or false end
    local function Where() return Row("profiles_variants", "variant.condition.context"):GetValue() end
    Settle()
    env.MSUF_DB.player.width, env.MSUF_DB.target.width = 281, 282
    M.Refresh()
    Settle()
    for _, name in ipairs({ "G2", "G" }) do Create("profiles_sync", "sync.group.name", "button:sync.group.create", name) end
    for _, name in ipairs({ "V2", "V" }) do Create("profiles_variants", "variant.name", "button:variant.create", name) end
    Row("workbench_inspector", TOOL .. "inspector.select")
    Row("workbench_versions", TOOL .. "version.save")
    Row("workbench_display", TOOL .. "display.variant")
    --- `cast` and `where`: which of the two drafts must survive the action.
    local function Case(label, cast, where, action)
        M.ProfileVariantPage.Dirty()
        M.Refresh()
        Settle()
        assert(Cast() == false and Where() == "any", label .. ": does not start from the saved state")
        Click("profiles_sync", "sync.module.castbars")
        Pick("profiles_variants", "variant.condition.context", "raid")
        assert(Cast() and Where() == "raid", label .. ": no draft")
        action()
        if cast then assert(Cast(), label .. " dropped the unsaved sync group choice") end
        if where then assert(Where() == "raid", label .. " dropped the unsaved variant condition: " .. tostring(Where())) end
    end
    Case("an ordinary refresh", true, true, function() M.Refresh() Settle() end)
    Case("choosing a changed setting", true, true, function()
        local before = Row("workbench_inspector", "workbench.text.-92"):GetText()
        local changes, other = W.Changes()
        local shown = Row("workbench_inspector", TOOL .. "inspector.select"):GetValue()
        for i, change in ipairs(changes) do
            -- Two groups of settings can read the same, such as "3 settings".
            if type(change.effective) ~= "table" and tostring(change.effective) ~= tostring(changes[shown].effective) then other = i break end
        end
        Pick("workbench_inspector", TOOL .. "inspector.select", assert(other))
        assert(Row("workbench_inspector", "workbench.text.-92"):GetText() ~= before, "the inspector kept its old entry")
    end)
    Case("saving a restore point", true, true, function()
        local count = #W.Points(true)
        Click("workbench_versions", TOOL .. "version.save")
        assert(#W.Points(true) == count + 1)
        Pick("workbench_versions", TOOL .. "version.select", W.Points(true)[1].id)
    end)
    Case("choosing a display variant", true, true, function() Pick("workbench_display", TOOL .. "display.variant", "V") end)
    Case("saving a display condition", true, false, function() Click("workbench_display", TOOL .. "display.save") end)
    Case("choosing another variant", true, false, function() Pick("profiles_variants", "variant.select", "V2") end)
    Pick("profiles_variants", "variant.select", "V")
    Case("choosing another sync group", false, true, function() Pick("profiles_sync", "sync.group.select", "G2") end)
    Pick("profiles_sync", "sync.group.select", "G")
    Case("saving the sync group", true, true, function() Click("profiles_sync", "button:sync.group.save") end)
    Click("profiles_sync", "sync.module.castbars")
    Click("profiles_sync", "button:sync.group.save")
    Case("saving the variant conditions", true, true, function() Click("profiles_variants", "button:variant.conditions.save") end)
    assert(env.MSUF_DB.profileVariants.entries[2].conditions.context == "raid", "the variant condition was not saved")
end
print("profile_restore_normalize_smoke: current import normalization applied to saved legacy restore point")
