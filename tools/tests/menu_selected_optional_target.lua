-- Selected icon controls stay harmless when the selected status has no icon field.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MW.Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    nativeButtonLifecycle = true, beforeCore = MW.InstallNativeUnitInputs })
local M, core, schema = mw.M, mw.core, mw.M.ControlSchema
local selected
local bind = schema.Bind
schema.Bind = function(ctx, widget, spec)
    if arg[3] == "--without-optional-guard" and spec.write then spec.write.targetAvailable = nil end
    local result = bind(ctx, widget, spec)
    if spec.key == "iconStyle" and spec.scope == "group" then selected = spec end
    return result
end
-- The group editor builds only the inspected part's rows, so each status is opened as its own part.
local function Open(status)
    local ui = M.GroupEditor.Open("party", status)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    ui:RefreshSelection()
    mw:RunTimers()
    return ui
end
local function StatusPart(ui, status)
    for _, part in ipairs(ui.mod.adapter.Parts("party")) do
        if part.presence and part.presence.savedKey == "gf_party." .. status then return part end
    end
end
local ui = Open("Role Icon")
local rolePart = assert(StatusPart(ui, "roleIcon"), "the Role Icon part is missing")
assert(ui.inspectedKey == rolePart.key, "Role Icon did not open as the inspected part")
M.SetMenuStateValue("gfStatusIconSelection", "roleIcon")
assert(selected and selected.write, "selected style is not a derived scalar")
assert(selected.write.targetAvailable or arg[3] == "--without-optional-guard", "selected style lost its optional-field guard")
local path = schema.ResolvePath(selected)
local owner, field = path:match("^([^.]+)%.([^.]+)$")
assert(owner and field, "style target is not a scope field")
local stale = { _msuf2SchemaResetTargets = { { spec = selected, root = owner, key = field } } }
-- Threat text exists only where the client supports it; Mainline must not offer it.
assert((StatusPart(ui, "threatText") ~= nil) == (core.Client.SupportsThreatText == true), "threat text part does not follow the client")
local reopened = 0
for _, status in ipairs({ "levelText", "threatText" }) do
    local part = StatusPart(ui, status)
    if part then
        M.SetMenuStateValue("gfStatusIconSelection", status)
        ui = Open(part.key)
        assert(ui.inspectedKey == part.key, "text status did not open as the inspected part: " .. status)
        schema.ResetSection(stale, { field }, M.EnsureDB()[owner], {}, {}, false)
        M.InvalidatePage("gf_editor")
        ui = Open(part.key)
        assert(M.cache.gf_editor and not M.cache.gf_editor._msuf2BuildIncomplete, "text status prevented editor build: " .. status)
        local layer
        for _, row in ipairs(part.settings) do
            if row.savedKey == "gf_party." .. status .. "Layer" then layer = ui.unitEditorWidgets[row.key] end
        end
        assert(layer, "text status did not rebuild its own rows: " .. status)
        reopened = reopened + 1
    end
end
assert(reopened == (core.Client.SupportsThreatText == true and 2 or 1), "not every text status was reopened")
print("PASS selected optional targets " .. flavor .. ": icon to text, stale reset and reopen")
