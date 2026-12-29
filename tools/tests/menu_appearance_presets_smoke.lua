-- Exercise the real Misc dropdown with and without an available external skin.
local root, flavor = assert(arg[1]), assert(arg[2])
local World = assert(loadfile(root .. '/tools/tests/client_world.lua'))()
local world = World.New(root, flavor):Boot()
local failure = world:FirstFailure()
assert(not failure, failure and tostring(failure.message))
local M = world.core.MSUF2
-- Native widget methods not provided by the shared offline stubs.
local createFrame = world.env.CreateFrame
world.env.CreateFrame = function(kind, ...)
    local frame = createFrame(kind, ...)
    if kind == 'CheckButton' then
        frame.SetChecked = function(self, value) self.checked = value end
        frame.GetChecked = function(self) return self.checked end
    elseif kind == 'Slider' then
        frame.SetValueStep = function(self, step) self.step = step end
        frame:SetValue(0)
    elseif kind == 'EditBox' then
        for _, name in ipairs({'SetAutoFocus','SetNumeric','SetTextInsets','SetMaxLetters','ClearFocus','SetCursorPosition','HighlightText'}) do
            frame[name] = function() end
        end
        frame.HasFocus = function() return false end
    end
    return frame
end
local bound = {}
for _, name in ipairs({'BindDropdown', 'BindSlider', 'BindColor', 'BindToggle'}) do
    local original = M[name]
    M[name] = function(ctx, widget, get, set, meta)
        if meta and meta.settingKey then bound[meta.settingKey] = {widget=widget, get=get, set=set} end
        return original(ctx, widget, get, set, meta)
    end
end
M.scrollChild = world.env.CreateFrame('Frame')
M.GetContentMetrics = function() return 900, 800 end
M.GetGeneralDB().menuAccent = 'custom'
M.BuildPageEntry('opt_misc', true)
local style = assert(bound['general.menuAppearancePreset'], 'appearance dropdown missing')
local accent = assert(bound['general.menuAccent'], 'accent dropdown missing')
local swatch = assert(bound['general.menuAccentColor'], 'custom accent swatch missing').widget
assert(swatch:IsShown() and not swatch._msuf2ContextColorSearchAnchor,
    'custom accent swatch has a second launcher on the same section')
local version = assert(bound['general.versionCheckEnabled'], 'version switch missing').widget
assert(version._msuf2LabelHit and version._msuf2LabelHit._msuf2TooltipTarget, 'the version switch never shows its tooltip under the mouse')
local opacity = assert(bound['general.menuBackgroundOpacity'], 'background slider missing')
local choices = type(style.widget.values) == 'function' and style.widget.values() or style.widget.values
local expected = {'modernMSUF','midnightBlue','classicGlass','midnightDark','class','ember','jade','violet','custom'}
assert(#choices == #expected, 'appearance dropdown lost its legacy choices')
for i, value in ipairs(expected) do assert(choices[i].value == value, 'missing preset: ' .. value) end
local general = M.GetGeneralDB()
local theme = M.Theme
-- A first Custom selection must paint exactly like saving the blue shown by the picker.
do
    local function FreshTheme()
        local ns = { MSUF2 = { Lines = M.Lines, GetGeneralDB = M.GetGeneralDB }, ApplyClassicMenuTheme = world.options.ApplyClassicMenuTheme }
        assert(world:LoadFile(root .. '/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_Theme_Tokens.lua',
            'MidnightSimpleUnitFrames_Options', ns))
        local t = ns.MSUF2.Theme
        t.ApplyMenuAccent()
        return t
    end
    assert(general.menuAccentColor == nil)
    for material, takesTint in pairs({ classicGlass = true, midnightBlue = true, modernMSUF = false, midnightDark = false }) do
        style.set(material)
        accent.set('custom')
        local r, g, b = swatch:GetRGB()
        assert(theme.MenuAccentRGBToHex(r, g, b) == '3b82f6')
        swatch._msuf2OnColorChanged(r, g, b)
        assert(general.menuAccentColor == nil, 'confirming the default swatch wrote a new color')
        assert(theme.MenuAccentSignature(general) == 'custom:3b82f6', material .. ': missing first custom accent')
        general.menuAccentTintSurfaces = true
        local first = FreshTheme()
        assert(first.menuAppearancePreset == material, material .. ': wrong material after reload')
        local expectedAccent = takesTint and 'custom:3b82f6+tint' or 'custom:3b82f6'
        assert(first._menuAccentApplied == expectedAccent, material .. ': wrong first custom tint')
        assert(general.menuAccentColor == nil)
        general.menuAccentColor = '3b82f6'
        local saved = FreshTheme()
        assert(first._menuAccentApplied == saved._menuAccentApplied, material)
        for _, key in ipairs({'accent', 'panel'}) do
            for i = 1, 3 do
                assert(first.colors[key][i] == saved.colors[key][i], material .. ': wrong first custom ' .. key)
            end
        end
        general.menuAccentColor = nil
    end
end
local default = flavor == 'Forever' and 'classicGlass' or 'modernMSUF'
assert(theme.GetMenuAppearancePreset(nil) == default and theme.GetMenuAppearancePreset({}) == default)
assert(theme.GetMenuAppearancePreset({menuAppearancePreset = 'unknown'}) == default)
local old = {menuAppearancePreset = 'midnight', menuAccent = 'midnight', mapkoSkinMenus = false}
assert(theme.GetMenuAppearancePreset(old) == 'modernMSUF' and old.menuAppearancePreset == 'midnight')
for _, accentKey in ipairs({'class', 'custom', 'jade', 'ember', 'violet'}) do
    old.menuAccent = accentKey
    assert(theme.GetMenuAppearancePreset(old) == 'midnightBlue', 'existing color preset changed material')
end
for _, value in ipairs({'modernMSUF', 'midnightBlue', 'classicGlass', 'midnightDark'}) do
    assert(theme.GetMenuAppearancePreset({menuAppearancePreset = value}) == value)
end
-- An accent recolors the menu, it never swaps the material, whatever an older profile stored.
for _, preset in ipairs({ false, 'midnight' }) do
    for _, before in ipairs({ 'midnight', 'ember' }) do
        for _, pick in ipairs({ accent, style }) do
            general.menuAppearancePreset, general.menuAccent = preset or nil, before
            local shown = theme.GetMenuAppearancePreset(general)
            pick.set('jade')
            assert(general.menuAccent == 'jade' and theme.GetMenuAppearancePreset(general) == shown,
                ('an accent changed the material: preset %s, accent %s, %s -> %s'):format(tostring(preset or nil), before, shown,
                    theme.GetMenuAppearancePreset(general)))
        end
        general.menuAppearancePreset, general.menuAccent = preset or nil, before
        local shown = theme.GetMenuAppearancePreset(general)
        accent.set('midnight')
        assert(theme.GetMenuAppearancePreset(general) == shown, 'the default accent changed the material')
    end
end
general.menuAppearancePreset, general.menuAccent = nil, 'custom'
assert(choices[1].text == M.Tr('Modern MSUF Skin') and choices[2].text == M.Tr('Midnight Blue'))
local skinToggle = assert(bound['general.mapkoSkinMenus'])
general.mapkoSkinMenus = nil
assert(not skinToggle.get(), 'custom accent should disable the automatic skin')
accent.set('class')
assert(skinToggle.get() and general.mapkoSkinMenus == nil, 'skin checkbox kept the old accent fallback')
accent.set('custom')
assert(not skinToggle.get() and general.mapkoSkinMenus == nil, 'selecting custom pinned the automatic skin off')
accent.set('class')
assert(skinToggle.get() and general.mapkoSkinMenus == nil, 'leaving custom did not restore automatic skin ownership')
local color = 'cc6633'
general.menuAccentColor = color
local suiteLook, moduleTexture = 'cleanModern', 'Custom texture'
local skinLook = 'cleanModern'
world.env.MapkoSkin = { addonName = 'MSUF_Suite_Skin', Theme = {
    ApplyLook = function(look)
        skinLook, suiteLook, moduleTexture = look, look, 'Preset texture'
        return true
    end,
} }
local function CheckSuite()
    assert(skinLook == 'cleanModern', 'MSUF menu preset changed the global skin')
    assert(suiteLook == 'cleanModern' and moduleTexture == 'Custom texture',
        'MSUF menu preset overwrote Suite module appearance')
end

general.menuAppearancePreset, general.menuAccent = 'midnight', 'midnight'
general.mapkoSkinMenus = false
assert(style.get() == 'modernMSUF', 'previous Midnight Blue did not upgrade')
style.set('midnightBlue')
assert(style.get() == 'midnightBlue' and theme.GetMenuAppearancePreset(general) == 'midnightBlue')
style.set('modernMSUF')
assert(style.get() == 'modernMSUF' and general.menuAccentColor == color)
style.set('classicGlass')
CheckSuite()

-- The current provider is shown as its own choice so a client can select
-- even its default material while MapkoSkin is drawing the menu.
local bridge = {}
local events, onEvent = {}, nil
local client = { ReleaseAll = function() end }
local api = {
    RegisterAddon = function(_, name)
        assert(name == 'MidnightSimpleUnitFrames', 'skin is registered outside MSUF')
        return client
    end,
    IsEnabled = function() return true end,
    GetAppearanceSnapshot = function() return {} end,
}
world.env.MapkoSkin.GetAPI = function() return api end
local env = setmetatable({
    MapkoSkin = world.env.MapkoSkin,
    CreateFrame = function()
        return {
            RegisterEvent = function(_, event) events[event] = true end,
            UnregisterEvent = function(_, event) events[event] = nil end,
            SetScript = function(_, _, callback) onEvent = callback end,
        }
    end,
    InCombatLockdown = function() return false end,
    hooksecurefunc = function() end,
}, { __index = _G })
env._G = env
setfenv(assert(loadfile(root .. '/MidnightSimpleUnitFrames/Shell/UI/MSUF_MapkoSkin.lua')), env)('', bridge)
env.MSUF_DB = { general = general }
if events.PLAYER_LOGIN then onEvent(nil, 'PLAYER_LOGIN') end
local skin = assert(bridge.MenuSkin)
assert(skin.IsAvailable() and not skin.IsActive(), 'reloading with the native choice activated the external skin')
world.core.MenuSkin = skin
general.mapkoSkinMenus = true
skin.Refresh()
assert(skin.IsActive(), 'MSUF skin switch did not restore external ownership')
assert(style.get() == 'mapkoSkin', 'dropdown reports a native look while the provider owns the menu')
local withSkin = style.widget.values()
assert(#withSkin == #expected + 1 and withSkin[#withSkin].value == 'mapkoSkin',
    'the available provider has no appearance choice')
for _, material in ipairs({'classicGlass', 'modernMSUF', 'midnightBlue', 'midnightDark'}) do
    style.widget._msuf2OnValueChanged(material)
    assert(style.get() == material and general.menuAppearancePreset == material)
    CheckSuite()
    assert(general.mapkoSkinMenus == false, 'MSUF material left the menu under external skin ownership')
    assert(accent.get() == 'midnight' and general.menuAccentTintSurfaces == false)
    for _, value in ipairs({'class','ember','jade','violet','custom'}) do
        style.set(value)
        assert(style.get() == value and accent.get() == value, 'preset does not select: ' .. value)
        assert(general.menuAppearancePreset == material, 'color choice changed the material')
        assert(general.menuAccentColor == color, 'preset discarded the saved custom color')
        CheckSuite()
    end
end
-- The gray materials have no hue to rotate: the tint switch stays visible but greyed, keeps its value and asks for no reload.
do
    local tint = assert(bound['general.menuAccentTintSurfaces'], 'surface tint switch missing')
    for material, takesTint in pairs({ modernMSUF = false, midnightDark = false, midnightBlue = true, classicGlass = true }) do
        style.set(material)
        assert(tint.widget:IsShown() and tint.widget._msuf2DesiredEnabled == false, material .. ': tint is on offer without an accent')
        accent.set('ember')
        local plain = theme.MenuAccentSignature(general)
        general.menuAccentTintSurfaces = true
        assert(tint.widget._msuf2DesiredEnabled == takesTint, material .. ': wrong state of the surface tint switch')
        assert((theme.MenuAccentSignature(general) ~= plain) == takesTint, material .. ': wrong reload identity of the surface tint')
        assert(general.menuAccentTintSurfaces == true, material .. ': the saved surface tint was lost')
        local reason = tint.widget._msuf2DisabledReason
        if type(reason) == 'function' then reason = reason(tint.widget) end
        assert((reason == nil) == takesTint, material .. ': wrong reason ' .. tostring(reason))
    end
    style.set('midnightDark')
    style.set('custom')
end
style.set('invalid')
assert(style.get() == 'custom', 'invalid preset overwrote the selection')
accent.set('jade')
assert(style.get() == 'jade', 'separate accent selector does not update appearance selection')
style.set('mapkoSkin')
assert(style.get() == 'mapkoSkin' and general.mapkoSkinMenus == true)
assert(general.menuAppearancePreset == 'midnightDark' and general.menuAccent == 'jade',
    'choosing the external renderer discarded the saved native look')
CheckSuite()
accent.set('custom')
assert(style.get() == 'custom' and general.mapkoSkinMenus == false, 'custom accent did not take ownership')
style.set('mapkoSkin')
bound['general.menuAccentColor'].set(1, 0, 0)
assert(general.menuAccentColor == 'ff0000' and style.get() == 'custom', 'skin masked the custom swatch')
for _, before in ipairs({ { 'Cc6633', true }, {}, { '123456', false }, { nil, true } }) do
    general.menuAccentColor, general.mapkoSkinMenus = before[1], before[2]
    swatch:SetRGB(bound['general.menuAccentColor'].get())
    local original = swatch:_msuf2CaptureColorState()
    bound['general.menuAccentColor'].set(0, 1, 0)
    assert(general.menuAccentColor == '00ff00' and general.mapkoSkinMenus == false)
    swatch:_msuf2RestoreColorState(original)
    assert(general.menuAccentColor == before[1] and general.mapkoSkinMenus == before[2], 'cancel changed the saved accent or skin')
    local r, g, b = bound['general.menuAccentColor'].get()
    local sr, sg, sb = swatch:GetRGB()
    assert(sr == r and sg == g and sb == b, 'cancel left the preview color on the swatch')
end
style.set('mapkoSkin')
style.set('violet')
assert(style.get() == 'violet' and general.mapkoSkinMenus == false,
    'a menu accent could not take ownership from the external renderer')
CheckSuite()
local parse = assert(opacity.widget._msuf2ValueParser, 'background opacity cannot parse its percent suffix')
assert(parse('90%') == 90 and parse('90abc%') == nil)
opacity.set(89)
assert(opacity.get() == 89 and general.menuBackgroundOpacity == 89)

-- A skin change while the menu is closed paints no hidden target; it repaints once when it next shows.
do
    local paints, hooks, onShow = 0, 0, nil
    local target = { visible = false }
    function target:IsVisible() return self.visible end
    function target:HookScript(script, callback)
        assert(script == 'OnShow')
        hooks, onShow = hooks + 1, callback
    end
    skin.TrackPaint(target, function() paints = paints + 1 end)
    skin.Refresh()
    skin.Refresh()
    assert(paints == 0 and hooks == 1, 'a skin change painted a hidden target or hooked it twice')
    target.visible = true
    onShow(target)
    onShow(target)
    assert(paints == 1, 'a stale target did not repaint exactly once when shown')
    skin.Refresh()
    assert(paints == 2 and hooks == 1, 'a shown target missed the skin change')
end
print('PASS ' .. flavor .. ': menu-only materials and accents, renderer ownership, custom color preservation, opacity,'
    .. ' hidden-target repaint on show')

-- Classic Glass uses the thin caption artwork without a Suite renderer.
do
    local source = arg[3] or root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_WindowControls.lua"
    local ok, err = world:LoadFile(source, "MidnightSimpleUnitFrames_Options", world.core)
    assert(ok, err)
    local theme = M.Theme
    local captionIcons = assert(theme.media.captionControlIcons, "Classic Glass has no dedicated caption artwork")
    assert(captionIcons ~= theme.media.windowControlIcons, "Classic Glass reused the thicker segmented artwork")
    theme.classicAtlas = true
    world.core.MenuSkin = nil
    local parent = world.env.CreateFrame("Frame", nil, world.env.UIParent)
    local group = M.CreateWindowControlGroup(parent, 3)
    local minimize = M.CreateWindowControlButton(group, "minimize", nil, nil, 1)
    local maximize = M.CreateWindowControlButton(group, "maximize", nil, nil, 2)
    local close = M.CreateWindowControlButton(group, "close", nil, nil, 3)
    assert(not group._msuf2ControlGroupBase, "Classic Glass gained a bitmap background")
    assert(group:GetWidth() == minimize:GetWidth() + maximize:GetWidth() + close:GetWidth(),
        "caption hit rectangles do not fill the strip")

    local function CheckGlyph(button, kind, cell)
        for _, region in ipairs({button:GetRegions()}) do
            if region:GetTexture() == captionIcons then
                local l, r, t, b = region:GetTexCoord()
                assert(l == cell / 4 and r == (cell + 1) / 4 and t == 0 and b == 1,
                    kind .. " uses the wrong atlas cell")
                assert(region:IsShown() and region:GetWidth() == 16 and region:GetHeight() == 16,
                    kind .. " needs a visible 16-unit square texture")
                assert(region.snapToPixelGrid == false and region.texelSnappingBias == 0,
                    kind .. " needs smooth texture sampling")
                local point, owner, anchor, x, y = region:GetPoint(1)
                assert(owner == button and point == "CENTER" and anchor == "CENTER" and x == 0 and y == 0,
                    kind .. " is not centered in its hit rectangle")
                assert(region:GetWidth() < button:GetWidth() and region:GetHeight() < button:GetHeight(),
                    kind .. " spills out of its hit rectangle")
                return region
            end
        end
        error(kind .. " still draws without a filtered atlas glyph")
    end

    local dash = CheckGlyph(minimize, "minimize", 0)
    local square = CheckGlyph(maximize, "maximize", 1)
    local cross = CheckGlyph(close, "close", 3)
    CheckGlyph(theme.SearchClearButton(parent), "search clear", 3)
    close:GetScript("OnEnter")(close)
    local r, g, b, a = unpack(close._msuf2CaptionFill.colorTexture)
    assert(r == 0.769 and g == 0.169 and b == 0.11 and a == 0.9, "close hover did not use the Suite caption color")
    r, g, b = cross:GetVertexColor()
    assert(r == 1 and g == 1 and b == 1, "hovered close glyph is not white")
    close:GetScript("OnLeave")(close)
    maximize:SetWindowControlIcon("restore")
    assert(CheckGlyph(maximize, "restore", 2) == square, "restore allocated a second glyph")
    maximize:SetWindowControlIcon("maximize")
    assert(CheckGlyph(maximize, "maximize", 1) == square, "maximize discarded its glyph")

    -- The glyphs follow both parent scales without a relayout callback.
    local oldScale = world.env.UIParent:GetScale()
    local previousScale = dash:GetEffectiveScale()
    world.env.UIParent:SetScale((oldScale or 1) * 0.6)
    parent:SetScale(0.8)
    assert(math.abs(dash:GetEffectiveScale() - previousScale * 0.48) < 0.000001,
        "caption did not inherit the parent scales")
    assert(CheckGlyph(minimize, "minimize", 0) == dash)
    assert(CheckGlyph(maximize, "maximize", 1) == square)
    assert(CheckGlyph(close, "close", 3) == cross)
    world.env.UIParent:SetScale(oldScale)
end
print("PASS " .. flavor .. ": filtered caption glyphs, restore state and inherited UI scale")
