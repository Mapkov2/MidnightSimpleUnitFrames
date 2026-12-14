local root, client = ...
local Open = dofile(root .. "/tools/tests/menu_entry_view_world.lua")
local mw = Open(root, client, { page = "home", clientScriptBindings = true,
    beforeCore = dofile(root .. "/tools/tests/menu_core_world.lua").InstallNativeUnitInputs })
local M = mw.M
local conf = M.EnsureDB().player
conf.texLayerEnabled, conf.texLayer2Enabled, conf.texLayer3Enabled = true, true, true
local divisions = {}
local byHost, slotBars = {}, {}
local bind, scopeBar = M.ControlSchema.Bind, M.Widgets.ScopeOverrideBar
function M.ControlSchema.Bind(ctx, widget, spec)
    local result = bind(ctx, widget, spec)
    if type(spec.key) == "string" and spec.key:match("Tenths$") then divisions[spec.key] = widget end
    if type(spec.key) == "string" and spec.key:match("^Motion") then
        byHost[ctx.wrapper] = byHost[ctx.wrapper] or {}
        byHost[ctx.wrapper][spec.key] = widget
    end
    return result
end
function M.Widgets.ScopeOverrideBar(ctx, parent, options)
    local bar = scopeBar(ctx, parent, options)
    if options.label == "Texture:" then slotBars[ctx.wrapper] = bar end
    return bar
end
local function Host()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
    local entry = M.cache.uf_player
    local area = entry.pageAreas and entry.pageAreas.texture
    return area and area.active.host or entry.wrapper
end
assert(M.SelectPage("uf_player") ~= false)
mw:RunTimers()
assert(M.Widgets.FocusCollapsibleSection(M.cache.uf_player.sections.frame_basics,
    { persist = true, scroll = false, flash = false }))
mw:RunTimers()
for part, key in pairs({Health = "healthTenths", Power = "powerTenths", ["Class resource"] = "resourceTenths"}) do
    local widget = assert(divisions[key], key)
    for _, enabled in ipairs({true, false}) do
        widget:GetScript("OnClick")(widget, "LeftButton")
        mw:RunTimers()
        assert((conf[key] == true) == enabled, key)
    end
end
assert(M.Widgets.FocusCollapsibleSection(M.cache.uf_player.sections.texture_layer,
    { persist = true, scroll = false, flash = false }))
for slot, prefix in ipairs({"texLayer", "texLayer2", "texLayer3"}) do
    assert(slotBars[Host()]):SetValue(slot)
    local controls = assert(byHost[Host()])
    assert(controls.MotionClip and controls.MotionSpeed and controls.MotionReverse and controls.MotionStrength)
    controls.Motion._msuf2OnValueChanged("SWEEP")
    mw:RunTimers()
    assert(conf[prefix .. "Motion"] == "SWEEP", prefix)
    controls.Motion._msuf2OnValueChanged("NONE")
    mw:RunTimers()
    assert(conf[prefix .. "Motion"] == "NONE")
end
print("PASS menu idle texture motion", client)
