local root, client = ...
local Open = dofile(root .. "/tools/tests/menu_entry_view_world.lua")
local mw = Open(root, client, { page = "home", clientScriptBindings = true,
    beforeCore = dofile(root .. "/tools/tests/menu_core_world.lua").InstallNativeUnitInputs })
local M = mw.M
local conf = M.EnsureDB().player
conf.texLayerEnabled, conf.texLayer2Enabled, conf.texLayer3Enabled = true, true, true
local function CheckDivisionHistory()
    local function Active()
        return mw.core.PublicGlobals.MSUF_RoundedUF_Active == true
    end
    assert(not Active(), "disabled gaps left the decorator active")
    assert(M.Undo())
    mw:RunTimers()
    assert(M.EnsureDB().player.healthTenths == "wide", "Undo lost the gap width")
    assert(Active(), "Undo did not enable the gap decorator")
    assert(M.Redo())
    mw:RunTimers()
    assert(M.EnsureDB().player.healthTenths == false and not Active(), "Redo left the gap decorator active")
    conf = M.EnsureDB().player
end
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
local hp = assert(divisions.healthTenths)
local basics = M.cache.uf_player.sections.frame_basics
local function CheckBasicsRow(widget, key)
    local point, parent, relative, _, y = widget:GetPoint(1)
    assert(parent == basics and point == "TOPLEFT" and relative == "TOPLEFT", key)
    local bottom = -y + widget:GetHeight()
    assert(bottom + 8 <= basics:GetHeight(), key .. " ends at " .. bottom .. " in Basics height " .. basics:GetHeight())
end
CheckBasicsRow(hp, "healthTenths")
CheckBasicsRow(assert(divisions.powerTenths), "powerTenths")
CheckBasicsRow(assert(divisions.resourceTenths), "resourceTenths")
local notice
for _, child in ipairs({ basics:GetChildren() }) do
    if child.SetMessage then notice = child end
end
CheckBasicsRow(assert(notice, "disabled frame notice"), "disabled frame notice")
for _, value in ipairs({"marks", "split", "wide", "off"}) do
    hp._msuf2OnValueChanged(value)
    mw:RunTimers()
    local expected = value == "marks" or value ~= "off" and value
    assert(conf.healthTenths == expected, value)
end
CheckDivisionHistory()
for _, key in ipairs({"powerTenths", "resourceTenths"}) do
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
