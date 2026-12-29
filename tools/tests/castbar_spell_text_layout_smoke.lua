local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { page = "opt_castbar" })
local core = mw.core
local C, M, g = core.Castbars, mw.M, mw.env.MSUF_DB.general

local function CheckAnchor(frame, expected, context)
    local point, parent, relative, x = frame.castText:GetPoint(1)
    assert(point == "CENTER" and relative == "CENTER" and parent == frame.statusBar, context .. " lost its center anchor")
    assert(frame.castText:GetJustifyH() == "CENTER", context .. " lost its center justification")
    assert(x == expected, ("%s expected anchor X=%g, got %s"):format(context, expected, tostring(x)))
end

local function Frame(unit, width)
    local frame = C.Frames.CreateCastbarPreviewFrame(unit, nil, { parent = mw.env.UIParent, width = width, height = 30 })
    frame._msufIsPreview = false
    frame.castText:SetText("Flame Buffet")
    frame.timeText:SetText("0.8")
    return frame
end

for _, unit in ipairs({ "player", "target" }) do
    local capitalized = unit:gsub("^%l", string.upper)
    local prefix, showTime = "castbar" .. capitalized, "show" .. capitalized .. "CastTime"
    g[prefix .. "SpellNamePosition"], g[prefix .. "ShowSpellName"], g[prefix .. "ShowIcon"] = "CENTER", true, false
    g[prefix .. "TimeFontSize"], g[prefix .. "TimeFormat"] = 12, "CURRENT"
    g[prefix .. "SpellNameMaxWidth"] = 1000
    local frame = Frame(unit, 350)
    frame._msufCastTimeFormat = "CURRENT"
    g[prefix .. "TimeFormat"] = "ELAPSED_TOTAL"

    local function Paint(bar, timePosition, mode, offset, shown, timeOffset)
        g[showTime], g[prefix .. "TimePosition"] = shown ~= false, timePosition
        g[prefix .. "SpellNameTruncate"], g[prefix .. "TextOffsetX"] = mode, offset
        g[prefix .. "TimeOffsetX"] = timeOffset or -2
        C.Config.Compile("style")
        C.Visuals.ApplyCastbarDetailLayout(bar, unit, g)
        assert(g[prefix .. "TextOffsetX"] == offset and g[prefix .. "SpellNamePosition"] == "CENTER",
            unit .. " layout rewrote profile settings")
        return bar.castText:GetWidth(), bar.statusBar:GetWidth()
    end

    -- A settings pass uses the new format before the runtime copy refreshes.
    g[prefix .. "TimeFormat"] = "CURRENT"
    local oldFormatWidth = Paint(frame, "LEFT", "AUTO", 0)
    frame._msufCastTimeFormat = "CURRENT"
    g[prefix .. "TimeFormat"] = "ELAPSED_TOTAL"
    local textWidth, barWidth = Paint(frame, "LEFT", "AUTO", 0)
    assert(textWidth < oldFormatWidth, unit .. " layout kept the old timer reserve after a format change")
    g[prefix .. "TimeFormat"] = "CURRENT"
    -- At 12pt, CURRENT reserves 46 units on the left for the timer in this fixture.
    textWidth, barWidth = Paint(frame, "LEFT", "AUTO", 0)
    CheckAnchor(frame, 0, unit .. " with left timer")
    assert(textWidth > 0 and textWidth <= barWidth - 92, unit .. " auto fit overlaps the left timer")

    textWidth, barWidth = Paint(frame, "RIGHT", "CLIP", 5)
    CheckAnchor(frame, 5, unit .. " with right timer and saved offset")
    assert(textWidth > 0 and textWidth <= barWidth - 106, unit .. " manual fit overlaps the right timer")

    local narrow = Frame(unit, 60)
    textWidth = Paint(narrow, "LEFT", "AUTO", 0)
    CheckAnchor(narrow, 0, unit .. " with narrow bar")
    assert(textWidth == 1, unit .. " narrow bar must keep a positive font string width")

    textWidth, barWidth = Paint(frame, "CENTER", "AUTO", 0, true, 0)
    -- With equal space left and right, the existing layout places the name in the left interval.
    local leftRoom = (barWidth - 46) / 2
    CheckAnchor(frame, (leftRoom - barWidth) / 2, unit .. " with centered timer")
    assert(textWidth > 1 and textWidth <= leftRoom, unit .. " centered timer left no usable spell-name width")

    textWidth = Paint(frame, "LEFT", "NONE", -7)
    CheckAnchor(frame, -7, unit .. " without width limit")
    assert(textWidth >= 1000, unit .. " no-width-limit mode clipped the name")

    local visibleTimeFont, visibleTimeSize, visibleTimeFlags = frame.timeText:GetFont()
    local hiddenTime = Frame(unit, 350)
    hiddenTime.timeText:SetFont("GameFontHighlight", 12)
    textWidth, barWidth = Paint(hiddenTime, "LEFT", "AUTO", 0, false)
    CheckAnchor(hiddenTime, 0, unit .. " with hidden timer")
    assert(textWidth > barWidth - 92, unit .. " hidden timer still consumes spell-name width")
    local timeFont, timeSize, timeFlags = hiddenTime.timeText:GetFont()
    assert(timeFont == visibleTimeFont and timeSize == visibleTimeSize and timeFlags == visibleTimeFlags,
        unit .. " hidden time text did not receive the configured time font")

    Paint(frame, "LEFT", "AUTO", 0)
    local globalPreview = mw:OpenCastbarPreview()
    M.SetCastbarPreviewUnit(unit)
    M.SetCastbarPreviewType("normal")
    globalPreview:Refresh()
    CheckAnchor(assert(globalPreview.frame), 0, unit .. " global Cast Bars preview")

    assert(mw:Select("uf_" .. unit) ~= false)
    mw:RunTimers()
    local box = assert(M.cache.uf_editor.editorUI.unitBox)
    assert(box.key == unit and box:IsVisible())
    box.canvas:SetSize(400, 200)
    core.UFPreview.Refresh(box, "CASTBAR_LAYOUT_TEST")
    local scene = assert(box._castScene)
    assert(not scene.retired and scene.opts.matchParent == core.Client.IsRetail, "cast preview ignored its layout slot")
    local unitPreview = scene:Frame()
    local slot = box.mock.cast
    local width, height = slot:GetWidth(), slot:GetHeight()
    local pixel = core.Require("MSUF_GetPhysicalPixelSize", "castbar layout test")(slot)
    assert(math.abs(width / pixel - math.floor(width / pixel + 0.5)) < 1e-6, "cast slot width is off grid")
    assert(math.abs(height / pixel - math.floor(height / pixel + 0.5)) < 1e-6, "cast slot height is off grid")
    CheckAnchor(assert(unitPreview, unit .. " preview missing"), 0, unit .. " unit preview")
    assert(g[prefix .. "TextOffsetX"] == 0 and g[prefix .. "SpellNamePosition"] == "CENTER",
        unit .. " preview rewrote profile settings")
end

-- A frame's spell size of 0 is Auto, the same as none: the time text follows the size the spell name shows.
g.fontSize, g.castbarSpellNameFontSize, g.castbarTimeFontSize = 14, 22, 0
for unit, prefix in pairs({ player = "castbarPlayer", target = "castbarTarget", focus = "castbarFocus", boss = "bossCast", arena = "arenaCast" }) do
    if core.Client.SupportsUnit((unit == "boss" or unit == "arena") and unit .. "1" or unit) then
        g[prefix .. "TimeFontSize"] = nil
        local frame = Frame(unit, 260)
        for _, own in ipairs({ "none", 0, 18 }) do
            g[prefix .. "SpellNameFontSize"] = own ~= "none" and own or nil
            C.Config.Compile("style")
            C.Visuals.ApplyCastbarDetailLayout(frame, unit, g)
            local _, spellSize = frame.castText:GetFont()
            local _, timeSize = frame.timeText:GetFont()
            local want = own == 18 and 18 or 22
            assert(spellSize == want and timeSize == want, ("%s with spell size %s: spell name %s, time %s, expected %s")
                :format(unit, tostring(own), tostring(spellSize), tostring(timeSize), want))
        end
    end
end

-- The shortener counts what the client draws. The class colour around an interrupter's name takes no room, and a cut
-- inside the name closes the colour before the dots.
do
    local colored = "Interrupted by |cfffff468Stabbington|r"
    g.castbarSpellNameShortening = 1
    local frame = Frame("target", 260)
    for _, case in ipairs({
        { 30, colored, colored },
        { 26, colored, colored },
        { 20, colored, "Interrupted by |cfffff468Stabb|r..." },
        { 15, colored, "Interrupted by ..." },
        { 12, colored, "Interrupted ..." },
        { 7, "|cfffff468Stabbington|r interrupted", "|cfffff468Stabbin|r..." },
        { 11, "|cfffff468Stabbington|r interrupted", "|cfffff468Stabbington|r..." },
        { 4, "Fl\195\164mme", "Fl\195\164m..." },
        { 6, "a|b", "a|b" },
    }) do
        g.castbarSpellNameMaxLen = case[1]
        C.Config.Compile("texture")
        frame._msufSpellTextFitWidth = nil
        local cut = C.Utils.ShortenCastbarSpellName(frame, case[2])
        assert(cut == case[3], ("cut at %d: expected %q, got %q"):format(case[1], case[3], cut))
    end
    -- The pixel fit cuts through the same function: no width may leave half a colour code.
    g.castbarSpellNameMaxLen = 80
    C.Config.Compile("texture")
    for width = 40, 400, 7 do
        frame._msufSpellTextFitWidth = width
        local cut = C.Utils.ShortenCastbarSpellName(frame, colored)
        local plain = cut:gsub("|c%x%x%x%x%x%x%x%x(.-)|r", "%1")
        assert(not plain:find("|", 1, true), ("fit to %d broke the colour code: %q"):format(width, cut))
    end
end

print("castbar_spell_text_layout_smoke " .. flavor .. ": passed (player, target, live layout and both previews)")
