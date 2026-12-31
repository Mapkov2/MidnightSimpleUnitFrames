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

print("profile_restore_normalize_smoke: current import normalization applied to saved legacy restore point")
