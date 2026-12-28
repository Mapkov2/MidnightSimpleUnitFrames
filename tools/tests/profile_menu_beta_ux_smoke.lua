local root, flavor = assert(arg[1]):gsub("\\", "/"), arg[2] or "Forever"
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = MenuWorld.InstallNativeUnitInputs })
local M, core = mw.M, mw.core
local withSuite = flavor == "Mainline" or flavor == "Forever"
local originalProfiles, originalModules = core.SuiteLink.Profiles, core.SuiteLink.ProfileModules
local suite = {
    Available = function() return true end,
    CaptureBindings = function() return { Q = "ACTIONBUTTON1" } end,
    OfferBindings = function() return true end,
    Export = function() return "MSUFS2:frames\nmodules" end,
    ExportModule = function(id) return "MSUFM2:" .. id end,
}
if withSuite then
    core.SuiteLink.Profiles = function() return suite end
    core.SuiteLink.ProfileModules = function() return { { id = "nameplates", title = "Nameplates" } } end
end
-- Profile transfers live in a folded card. A search from Home must find them before that card exists.
do
    local api = M.Search._CoreAPI
    api.GetSearchRecords()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then break end
        mw:RunTimers(1000)
    end
    local function FindProfile(label)
        for rank, record in ipairs(api.SearchPages(label)) do
            if rank > 6 then break end
            if record.key == "profiles" then return true end
        end
        return false
    end
    assert(FindProfile("Macros only"), "macro export missing from cold search")
    assert(FindProfile("Key bindings only") == withSuite, "key export search ignored Suite availability")
end
assert(mw:Select("profiles") ~= false)

local function Drain()
    for _ = 1, 30 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("menu timers did not settle")
end
Drain()
local entry = assert(M.cache.profiles)

local function Find(frame, label)
    if frame.GetText and frame:GetText() == label then return frame end
    if frame.GetRegions then
        for _, region in ipairs({ frame:GetRegions() }) do
            if region.GetText and region:GetText() == label then return region end
        end
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        local found = Find(child, label)
        if found then return found end
    end
end

local function Control(suffix)
    for _, widget in ipairs(entry.searchWidgets or {}) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:sub(-#suffix) == suffix then return widget end
    end
    error("control missing: " .. suffix)
end

local switch = assert(Find(entry.wrapper, "Switch profile"))
local switchButton = switch:GetObjectType() == "Button" and switch or switch:GetParent()
local hero = switchButton:GetParent()
assert(not Find(hero, "Export backup"), "old one-click export shortcut is still present")
local link = assert(Find(hero, "Import & Export"), "import/export shortcut is missing")
assert(Find(hero, "Active profile") and not Find(hero, "ACTIVE PROFILE") and not Find(hero, "P"),
    "the hero still shows the upper-case label or the placeholder mark")
local linkButton = link:GetObjectType() == "Button" and link or link:GetParent()
local _, relative, point, _, y = linkButton:GetPoint()
assert(relative == switchButton and point == "BOTTOMRIGHT" and y < 0, "shortcut is not in the second row")

local ioSection = assert(entry.sections.profiles_io)
local management = assert(entry.sections.profiles_management)
local chooser = assert(entry.sections.profiles_unit_selection)
local ioEntry, manageEntry = ioSection._msuf2CollapsibleEntry, management._msuf2CollapsibleEntry
assert(not ioEntry.open and manageEntry.open, "unexpected default section state")
assert(ioEntry.guidedOrder > manageEntry.guidedOrder and chooser._msuf2CollapsibleEntry.guidedOrder > ioEntry.guidedOrder,
    "transfer and export controls are out of order")
local export = core.PublicGlobals.MSUF_ExportSelectionToString
local exports = 0
core.PublicGlobals.MSUF_ExportSelectionToString = function()
    exports = exports + 1
    return "unexpected export"
end
local before = M.profileImportString
linkButton:Click()
Drain()
assert(ioEntry.open and exports == 0 and M.profileImportString == before, "shortcut serialized or rewrote the draft")
core.PublicGlobals.MSUF_ExportSelectionToString = export

local box = Control("import.export.buffer")
local picker = Control("export.kind")
local full = withSuite and "suite_all" or "all"
assert(picker:TextFor("macros") == "Macros only")
assert(M.Search.RouteForTarget("profiles", "export macros").state.profileExportKind == "macros")
local keyRoute = M.Search.RouteForTarget("profiles", "export keybinds")
if withSuite then
    assert(picker:TextFor("bindings") == "Key bindings only" and keyRoute.state.profileExportKind == "bindings")
else
    assert(not keyRoute or not keyRoute.state.profileExportKind)
    for _, row in ipairs(picker.values) do assert(row.value ~= "bindings") end
end
assert(picker:GetValue() == full, flavor .. ": default export omits the active Suite or requires an absent one")
assert(M.Search.RouteForTarget("profiles", "full profile").state.profileExportKind == "suite_all",
    "full-profile search forces the Core-only choice")
do
    local help = "MSUF + Suite includes Nameplates and other Suite modules."
    local plain = M.Search.RouteForTarget("profiles", "Nameplates", help)
    assert(not plain or not plain.state.profileExportKind, "help text changed the export selection")
    for _, query in ipairs({ "export nameplates", "Suite module: Nameplates", "Namensplaketten exportieren" }) do
        local route = M.Search.RouteForTarget("profiles", query, help)
        if withSuite then
            assert(route and route.state.profileExportKind == "suite_module:nameplates"
                and route.accordion["profiles:profiles_io"], "wrong export scope for " .. query)
        else
            assert(not route or not route.state.profileExportKind, "search selected unavailable Nameplates")
        end
    end
end
if withSuite then
    assert(picker:TextFor("suite_all") == "MSUF + Suite" and picker:TextFor("all") == "MSUF only")
    assert(picker.values[1].value == "suite_all" and picker.values[2].value == "all")
    assert(Find(entry.wrapper, "MSUF + Suite includes Nameplates and other Suite modules."))
    local status, message = M.ShowStatusFeedback
    M.ShowStatusFeedback = function(text) message = text end
    local function Generate(expected, label)
        assert(Control("export.generate"):Click() and box:GetText() == expected, "wrong export payload for " .. label)
        assert(message and message:find(label, 1, true), "copy feedback omitted " .. label)
    end
    Generate("MSUFS2:frames\nmodules", "MSUF + Suite")
    local function Oversize(method, reason)
        local original, previous = suite[method], box:GetText()
        suite[method] = function() return nil, reason end
        assert(not Control("export.generate"):Click() and box:GetText() == previous, "failed export changed the draft")
        assert(message:find(reason, 1, true), "export failure hid the size refusal")
        suite[method] = original
    end
    Oversize("Export", "Suite profile is too large")
    picker._msuf2OnValueChanged("all")
    Drain()
    assert(box:GetText() == "MSUFS2:frames\nmodules", "changing export kind overwrote the current text")
    core.PublicGlobals.MSUF_ExportSelectionToString = function(kind) assert(kind == "all") return "MSUF3:frames" end
    Generate("MSUF3:frames", "MSUF only")
    picker._msuf2OnValueChanged("suite_module:nameplates")
    Drain()
    Generate("MSUFM2:nameplates", "Nameplates")
    Oversize("ExportModule", "Suite module profile is too large")
    suite.BeginImport = function(text)
        assert(text == "MSUFM2:nameplates")
        return { phase = "apply", completed = 0, total = 1, id = "nameplates", Step = function() return true, true end }
    end
    assert(Control("import.execute"):Click())
    Drain()
    assert(message == "Imported Nameplates settings into the active profile.", "module import did not identify what was applied")
    picker._msuf2OnValueChanged("suite_all")
    Drain()
    local function ChangeAvailability(available, expected)
        local beforeChange = box:GetText()
        suite.Available = function() return available end
        assert(not Control("export.generate"):Click() and box:GetText() == beforeChange,
            "export silently switched scope before the picker refreshed")
        Drain()
        assert(picker:GetValue() == expected and picker:TextFor(expected), "picker did not follow Suite availability")
        assert((Find(entry.wrapper, "MSUF + Suite includes Nameplates and other Suite modules.") ~= nil) == available,
            "stale Suite help")
    end
    ChangeAvailability(false, "all")
    Generate("MSUF3:frames", "Full profile")
    ChangeAvailability(true, "suite_all")
    Generate("MSUFS2:frames\nmodules", "MSUF + Suite")
    picker._msuf2OnValueChanged("all")
    Drain()
    ChangeAvailability(false, "all")
    Generate("MSUF3:frames", "Full profile")
    ChangeAvailability(true, "all")
    Generate("MSUF3:frames", "MSUF only")
    M.ShowStatusFeedback, core.PublicGlobals.MSUF_ExportSelectionToString = status, export
    core.SuiteLink.Profiles, core.SuiteLink.ProfileModules = originalProfiles, originalModules
    M.RequestRefresh()
    Drain()
end
local selectionHint = "Choose which frames to include when exporting Selected unit frames."
-- The closed section builds its switches on its first open.
assert(M.Widgets.EnsureSectionContent(chooser) and Find(chooser, selectionHint), "unit-frame selection is not presented as export-only")
assert(not Find(ioSection, "Quick Mode"), "the profile editor still offers a hidden-text mode")

local raw = "MSUFS3:MSUF3:" .. string.rep("A", 100000) .. "\r\nMSUFM1:MSUF3:É雪\r\nMSKIN1:" .. string.rep("B", 6000)
box:SetText(raw)
MenuWorld.FireScript(box, "OnTextChanged", true)
assert(M.profileImportString == raw and box:GetText() == raw, "normal editor changed multiline input")

local target = Control("import.create.new.mode")
local name = Control("import.new.profile.name")
local legacy
for _, child in ipairs({ name:GetParent():GetChildren() }) do
    local label = child._msuf2Label
    if label and label:GetText() == "Old profile is from Retail" then legacy = child end
end
assert(legacy, "legacy source switch missing")
assert(not legacy:GetChecked(), "new strings inherit the Retail origin flag")
assert(not legacy:IsEnabled(), "Retail source is offered for a Suite bundle it cannot affect")
box:SetText("MSUF3:standalone profile")
MenuWorld.FireScript(box, "OnTextChanged", true)
assert(legacy:IsEnabled(), "Retail source remains disabled for a standalone MSUF profile")
if not target:GetChecked() then target:Click() end
Drain()
assert(name:IsVisible(), "the new profile name is hidden")
local _, _, _, _, legacyY = legacy:GetPoint()
local _, _, _, _, titleY = name._msuf2Title:GetPoint()
assert(legacyY - legacy:GetHeight() > titleY, "the legacy source switch overlaps the profile name")
legacy:Click()
assert(legacy:GetChecked(), "cannot select Retail as the legacy source")
MenuWorld.FireScript(box, "OnTextChanged", true)
assert(legacy:GetChecked(), "unchanged input lost its source selection")
box:SetText("different profile")
MenuWorld.FireScript(box, "OnTextChanged", true)
assert(not legacy:GetChecked(), "changed input retained the old source selection")

-- A frame switch makes the export partial: the picker and the header badge say so.
M.SetMenuStateValue("profileExportKind", "all")
M.RequestRefresh()
Drain()
assert(Control("export.kind"):GetValue() == "all")
local frameSwitch = Control("export.unit.target")
frameSwitch:SetChecked(true)
MenuWorld.FireScript(frameSwitch, "OnClick", "LeftButton")
Drain()
assert(M.profileExportKind == "unitselection" and Control("export.kind"):GetValue() == "unitselection",
    flavor .. ": the export kind picker still promises a full profile")
assert(ioEntry._msuf2Badges[1]._msuf2BadgeText == M.Tr("Selected unit frames"),
    flavor .. ": the header badge still promises a full profile")
Control("export.kind")._msuf2OnValueChanged("castbar")
Drain()
assert(ioEntry._msuf2Badges[1]._msuf2BadgeText == M.Tr("Castbars"), flavor .. ": the header badge does not follow the picked export kind")
M.SetMenuStateValue("profileExportKind", "unitselection")

M.profileExportUnits = { player = true, target = false }
local exportButton = Control("export.generate")
core.PublicGlobals.MSUF_ExportSelectionToString = function(kind, units)
    assert(kind == "unitselection" and units.player and units.target == false, "wrong export selection")
    return "selected frame export"
end
assert(exportButton:Click() == true and box:GetText() == "selected frame export", "export could not fill the field")

-- A saved Suite kind falls back to the full profile while the Suite is off, and is back with it.
core.PublicGlobals.MSUF_ExportSelectionToString = function(kind) return "export " .. kind end
local function CheckExport(saved, shown, badge, text)
    M.SetMenuStateValue("profileExportKind", saved)
    M.RequestRefresh()
    Drain()
    assert(Control("export.kind"):GetValue() == shown and ioEntry._msuf2Badges[1]._msuf2BadgeText == M.Tr(badge),
        flavor .. ": the saved export kind " .. saved .. " is not shown as " .. badge)
    assert(exportButton:Click() == true and box:GetText() == text, flavor .. ": the saved export kind " .. saved .. " blocks Export")
end
CheckExport("suite_all", "all", "Full profile", "export all")
CheckExport("suite_module:skin", "all", "Full profile", "export all")
CheckExport("castbar", "castbar", "Castbars", "export castbar")
local suiteProfiles = core.SuiteLink.Profiles
core.SuiteLink.Profiles = function()
    return { Available = function() return true end, Export = function() return "suite export" end }
end
CheckExport("suite_all", "suite_all", "MSUF + Suite", "suite export")
local modules, skinEnabled = core.SuiteLink.ProfileModules, core.SuiteLink.SkinAddOnEnabled
local lists, skin = 0, false
core.SuiteLink.ProfileModules = function()
    lists = lists + 1
    return { { id = "chat", title = "Chat" } }
end
core.SuiteLink.SkinAddOnEnabled = function() return skin end
CheckExport("suite_module:skin", "suite_all", "MSUF + Suite", "suite export")
assert(M.profileExportKind == "suite_module:skin", "a temporary fallback lost the saved kind")
skin = true
M.RequestRefresh()
Drain()
assert(Control("export.kind"):GetValue() == "suite_module:skin", "reenabling Skinning did not restore the saved export")
CheckExport("castbar", "castbar", "Castbars", "export castbar")
lists = 0
M.RequestRefresh()
Drain()
assert(lists == 0, "a Core export enumerated the Suite catalog on refresh")
core.SuiteLink.ProfileModules, core.SuiteLink.SkinAddOnEnabled = modules, skinEnabled
core.SuiteLink.Profiles = suiteProfiles
core.PublicGlobals.MSUF_ExportSelectionToString = export

-- The old automatic "all" was written even when the player never touched the picker.
local savedState = M.EnsurePersistentMenuState()
local character = assert(mw.env.MSUF_GlobalDB.char[core.PublicGlobals.MSUF_GetCharKey()])
local function LoadKind(version, kind)
    character.menu2State = { version = version, profileExportKind = kind }
    return M.EnsurePersistentMenuState().profileExportKind
end
assert(LoadKind(7, nil) == "suite_all", "missing selection inherited another character's partial export")
assert(LoadKind(7, "all") == "suite_all", "the previous automatic Core default survived the upgrade")
assert(LoadKind(7, "castbar") == "castbar" and LoadKind(7, "suite_module:nameplates") == "suite_module:nameplates")
assert(LoadKind(savedState.version, "all") == "all", "explicit Core-only choice lost on reload")
assert(LoadKind(savedState.version, nil) == "suite_all", "reset selection inherited the previous export kind")
character.menu2State = savedState
M.EnsurePersistentMenuState()

-- An empty name creates nothing and says why.
local createProfile, feedback, said, creates = core.PublicGlobals.MSUF_CreateProfile, M.ShowStatusFeedback, {}, 0
core.PublicGlobals.MSUF_CreateProfile = function() creates = creates + 1 return true end
M.ShowStatusFeedback = function(text) said[#said + 1] = text end
Control("draft.create.copy.name"):SetText("  ")
Control("profile.create"):Click()
assert(creates == 0 and said[1] == "Enter a name for the new profile first.", "an empty profile name failed without a word")
local duplicate = mw.env.MSUF_ActiveProfile
for _, action in ipairs({ "profile.create", "profile.copy.current" }) do
    local field = Control("draft.create.copy.name")
    field:SetText(duplicate)
    Control(action):Click()
    Drain()
    assert(creates == 0 and field:GetText() == duplicate and said[#said]:find(duplicate, 1, true),
        "a taken name was submitted or erased without a specific error: " .. action)
end
Control("draft.create.copy.name"):SetText("")
M.profileCreateCopyName = ""
core.PublicGlobals.MSUF_CreateProfile, M.ShowStatusFeedback = createProfile, feedback

-- A one-visit shortcut opens a collapsed section without erasing the player's saved collapse.
assert(manageEntry.header, "Profile Management has no collapsible header")
manageEntry.header:Click()
Drain()
assert(not manageEntry.open and M.accordionState["profiles:profiles_management"] == false,
    "clicking the Profile Management header did not save collapsed")
switchButton:Click()
Drain()
assert(manageEntry.open and manageEntry._msuf2AutoOpened == true, "Switch profile did not temporarily open Profile Management")
assert(mw:Select("home") ~= false)
Drain()
assert(mw:Select("profiles") ~= false)
Drain()
assert(M.accordionState["profiles:profiles_management"] == false,
    "Switch profile shortcut erased the saved Profile Management collapse")
assert(not manageEntry.open, "Profile Management stayed open after leaving the shortcut visit")
M.InvalidatePage("profiles")
assert(mw:Select("profiles") ~= false)
Drain()
local rebuilt = assert(M.cache.profiles.sections.profiles_management._msuf2CollapsibleEntry)
assert(not rebuilt.open, "rebuilding Profiles reopened the collapsed Profile Management section")

print(flavor .. ": beta profile shortcut, full editor, Retail source and selected-frame export passed")
