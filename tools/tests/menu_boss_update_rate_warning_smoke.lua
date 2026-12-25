-- Usage: lua5.1 menu_boss_update_rate_warning_smoke.lua <root> <client>
-- Boss Range Fade "Updates per second": a custom rate raises a performance prompt once per menu session. While the slider is
-- dragged the prompt waits; the release shows it once, and a second drag in the same session shows none, as on the 7.0 page
-- (its Schema.Build called the row's beforeBind, then the page styled the slider).
local root, client = ...
assert(root and client, "usage: <root> <client>")
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, env = mw.M, mw.env
local CONTROL = "menu2.uf_boss.unit.range_fade.update_rate"
local WARNING = "MSUF2_BOSS_RANGE_UPDATE_RATE_WARNING"
local prompts = {}
M.ShowPrompt = function(key) prompts[#prompts + 1] = key end
env.MSUF_DB.boss.rangeFadeEnabled = true

-- One drag: press, move to value, release. Returns the prompts seen while the button was held and after the release.
local function Drag(widget, value)
    World.FireScript(widget, "OnMouseDown", "LeftButton")
    widget:SetValue(value)
    World.FireScript(widget, "OnValueChanged", value)
    local held = #prompts
    World.FireScript(widget, "OnMouseUp", "LeftButton")
    mw:RunTimers()
    return held, #prompts
end
local function Check(label, widget)
    M._msuf2BossUpdateRateWarningSession, prompts = nil, {}
    local held, released = Drag(widget, 5)
    assert(env.MSUF_DB.boss.rangeFadeUpdateRate == 5, label .. ": the drag did not write the rate")
    assert(held == 0, label .. ": the performance prompt opened while the slider was held")
    assert(released == 1 and prompts[1] == WARNING, label .. ": " .. released .. " prompts after the release, expected 1")
    held, released = Drag(widget, 8)
    assert(env.MSUF_DB.boss.rangeFadeUpdateRate == 8, label .. ": the second drag did not write the rate")
    assert(held == 1 and released == 1, label .. ": the prompt opened again in the same menu session")

    -- R2ST-14: Real WoW EditBox inherits FontInstance directly (SetTextColor on editBox, no GetFontString).
    local eb = assert(widget.editBox, label .. ": missing updateRate.editBox")
    local origGetFS, origSetColor = eb.GetFontString, eb.SetTextColor
    local paintedColor
    eb.GetFontString = nil
    eb.SetTextColor = function(_, r, g, b, a) paintedColor = { r, g, b, a } end
    widget:SetValue(5)
    World.FireScript(widget, "OnValueChanged", 5)
    local warn = M.Theme.colors and (M.Theme.colors.warning or M.Theme.colors.accent2)
    assert(paintedColor and warn and paintedColor[1] == warn[1] and paintedColor[2] == warn[2] and paintedColor[3] == warn[3],
        label .. ": R2ST-14 EditBox warning color was not painted directly on editBox")
    widget:SetValue(0)
    World.FireScript(widget, "OnValueChanged", 0)
    local normal = M.Theme.colors and M.Theme.colors.text
    assert(paintedColor and normal and paintedColor[1] == normal[1] and paintedColor[2] == normal[2] and paintedColor[3] == normal[3],
        label .. ": R2ST-14 EditBox normal color was not restored directly on editBox")
    eb.GetFontString, eb.SetTextColor = origGetFS, origSetColor

    local setValue = widget.SetValue
    function widget:SetValue(value)
        setValue(self, value)
        World.FireScript(self, "OnValueChanged", self:GetValue())
    end
    local function Enter(text, expected)
        World.FireScript(eb, "OnEditFocusGained")
        eb:SetText(text)
        World.FireScript(eb, "OnEnterPressed")
        World.FireScript(eb, "OnEditFocusLost")
        mw:RunTimers()
        assert(env.MSUF_DB.boss.rangeFadeUpdateRate == expected, "wrong boss rate after " .. text)
    end
    Enter("12", 12)
    Enter("13 / sec", 13)
    Enter("abc", 13)
    Enter("abc7", 13)
    Enter("5.5", 6)
    Enter("Standard", 0)
    widget.SetValue = setValue
end

assert(M.Open("uf_boss"))
mw:RunTimers()
local ui = assert(M.cache.uf_editor.editorUI)
ui.body:SetSize(1250, 540)
ui:Layout()
if ui.scope ~= "boss" then
    ui:SetScope("boss")
    mw:RunTimers()
end
local part, setting
for _, candidate in ipairs(ui.parts) do
    for _, row in ipairs(candidate.settings) do
        if row.control == CONTROL then part, setting = candidate, row end
    end
end
assert(part, "no " .. CONTROL .. " row in the boss editor on " .. client)
ui:SelectPart(part.key, false)
mw:RunTimers()
assert(ui:Reveal("boss", part.key, setting), "the update-rate row does not reveal")
Check("editor", assert(ui.unitEditorWidgets[setting.key], "the update-rate row built no widget"))
print("PASS boss update rate prompt waits for the release, once per session: " .. client)
