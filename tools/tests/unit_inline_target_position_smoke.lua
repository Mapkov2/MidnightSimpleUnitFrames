local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Secrets = assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local inlineExists = true
local inlineName = "Ally"
local mw = World.Open(root, flavor, { beforeCore = function(world)
    World.InstallNativeUnitInputs(world)
    world.env.issecretvalue = Secrets.IsSecret
    world.env.UnitIsPlayer = function() return true end
    world.env.UnitClass = function() return "Warrior", "WARRIOR", 1 end
    local unitExists, unitName = world.env.UnitExists, world.env.UnitName
    world.env.UnitExists = function(unit)
        if unit == "targettarget" then return inlineExists end
        return unitExists(unit)
    end
    world.env.UnitName = function(unit)
        if unit == "targettarget" then return inlineName end
        return unitName(unit)
    end
end })
local M, core = mw.M, mw.core
local db, text = M.EnsureDB(), core.UFText

-- The Pre-Midnight target keeps a large direct name box. Its inline suffix
-- should follow the short name inside that box.
local target = db.target
target.showName = true
target.directTextLayout, target.directNameWidth = true, 200
target.directNamePoint, target.directNameRelativePoint = "TOPLEFT", "TOPLEFT"
target.directNameOffsetX, target.directNameOffsetY = 8, -2
target.nameTextAnchor = "TOPRIGHT"
db.targettarget.showToTInTargetName = true
local frame = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
local function Paint()
    core.UF.Config.Refresh()
    local spec = core.UF.Config.GetSpec("target")
    frame.MSUFSpec = spec
    text.Apply(frame, spec)
    text.PaintSampleName(frame, "Mapko")
    text.PaintSampleInline(frame, "Ally")
end
local function CheckAnchor(point)
    local name, proxy = frame.nameText, assert(frame._msufNameAnchorText)
    assert(name._msufPoint == point and proxy._msufPoint == point)
    assert(proxy._msufRelPoint == point and proxy._msufX == 8 and proxy._msufY == -2)
    assert(name:GetWidth() == 200 and proxy:GetWidth() == 0, "the name twin must size to its text")
    assert(name:GetText() == "Mapko" and proxy:GetText() == "Mapko")
    local sep = frame.totInlineSep
    assert(sep._msufRelativeTo == proxy and sep._msufRelPoint == "RIGHT",
        "inline text must follow the target's rendered name")
    assert(frame.totInlineText._msufRelativeTo == sep and frame.totInlineText:GetText() == "Ally")
end
Paint()
CheckAnchor("TOPLEFT")

target.enabled = true
local action = Rows.Show(mw, "target", "target.nameTextAnchor")._msuf2CommandAction
assert(action.get() == "TOPLEFT", "menu did not read the active direct point")
action.set("FRAMECENTER")
assert(target.directNamePoint == "CENTER" and target.directNameRelativePoint == "CENTER")
assert(action.get() == "FRAMECENTER")
Paint()
CheckAnchor("CENTER")
action.set("TOPRIGHT")
Paint()
local suffix, glyph, sep = frame.totInlineText, frame._msufInlineRightGlyph, frame.totInlineSep
assert(action.get() == "TOPRIGHT" and suffix._msufPoint == "TOPRIGHT")
assert(suffix._msufRelPoint == "TOPRIGHT" and suffix._msufX == 8 and suffix._msufY == -2)
assert(glyph:GetText() == "Ally" and glyph:GetWidth() == 0 and suffix._msufJustifyH == "RIGHT")
assert(sep._msufRelativeTo == glyph and sep._msufRelPoint == "LEFT")
assert(frame.nameText._msufRelativeTo == sep and frame.nameText._msufRelPoint == "LEFT",
    "right placement must fit the entire inline row before the anchor")
text.PaintSampleInline(frame, "")
assert(frame.nameText._msufPoint == "TOPRIGHT" and frame.nameText._msufRelativeTo == suffix._msufRelativeTo,
    "losing the suffix displaced the target's own name")
text.PaintSampleInline(frame, "Another ally")
assert(frame.nameText._msufRelativeTo == sep and glyph:GetText() == "Another ally")
inlineExists = false
text.UpdateInline(frame, "UNIT_TARGET", "target")
assert(frame.nameText._msufRelativeTo == suffix._msufRelativeTo and not suffix:IsShown())
inlineExists = true
if flavor == "Mainline" or flavor == "Forever" then
    inlineName = Secrets.New("string")
    local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Text_Runtime.lua", { strict = true })
    text.UpdateInline(frame, "UNIT_TARGET", "target")
    assert(#stop() == 0, "the inline update inspected a restricted name")
    assert(Secrets.IsSecret(suffix:GetText()) and Secrets.IsSecret(glyph:GetText()),
        "the restricted name must reach both native text sinks")
    inlineName = "Ally"
end
action.set("TOPLEFT")
Paint()
CheckAnchor("TOPLEFT")
assert(not glyph:IsShown(), "left placement retained the right-side glyph sink")

db.shortenNames, db.general.shortenNameMaxChars, db.general.shortenNameShowDots = true, 4, true
target.directTextLayout = false
Paint()
local dots = assert(frame._msufInlineDotsFS, "inline shortening dots were not built")
for _, enabled in ipairs({ true, false }) do
    db.general.shortenNameShowDots = enabled
    Paint()
    for _, present in ipairs({ true, false, true }) do
        inlineExists = present
        text.UpdateInline(frame, "UNIT_TARGET", "target")
        assert(dots:IsShown() == (enabled and present), "inline shortening dots did not follow target presence")
    end
end
local g = db.general
g.nameClassColor, g.useCustomFontColor = true, true
g.fontColorCustomR, g.fontColorCustomG, g.fontColorCustomB = 0, 1, 0
frame.MSUFUnitKey = "target"
core.UF.Config.Refresh()
frame.MSUFSpec = core.UF.Config.GetSpec("target")
text.Apply(frame, frame.MSUFSpec)
text.UpdateInline(frame, "UNIT_TARGET", "target")
local r, green, b = suffix:GetTextColor()
assert(r and (r ~= 0 or green ~= 1 or b ~= 0), "missing inline class color")
target.nameOffsetX = (target.nameOffsetX or 0) + 2
g.shortenNameShowDots = true
core.UF.Config.Refresh()
frame.MSUFSpec = core.UF.Config.GetSpec("target")
text.Apply(frame, frame.MSUFSpec)
text.UpdateInline(frame, "UNIT_TARGET", "target")
for _, label in ipairs({ suffix, frame._msufInlineDotsFS }) do
    local rr, gg, bb = label:GetTextColor()
    assert(rr == r and gg == green and bb == b, "layout reset the inline class color")
end
-- The dots are part of the shortened name: they take its Foreground opacity, also when they appear after the opacity did.
local function CheckOpacity(expected)
    for _, key in ipairs({ "nameText", "_msufNameDotsFS", "totInlineText", "_msufInlineDotsFS" }) do
        local region = assert(frame[key], key .. " was not built")
        assert(math.abs(region:GetAlpha() - expected) < 0.001, ("%s has the opacity %s, not %s"):format(key, region:GetAlpha(), expected))
    end
end
for _, opacity in ipairs({ 0.4, 1, 0.4 }) do
    target.hpBarAlpha = opacity
    Paint()
    core.UF.elements.Alpha.Apply(frame, frame.MSUFSpec)
    CheckOpacity(opacity)
end
frame = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
g.shortenNameShowDots = false
Paint()
core.UF.elements.Alpha.Apply(frame, frame.MSUFSpec)
assert(not frame._msufNameDotsFS and not frame._msufInlineDotsFS)
g.shortenNameShowDots = true
Paint()
CheckOpacity(0.4)
-- Custom player name colors are part of the effective inline name color, too.
g.nameColorMode, g.nameColorR, g.nameColorG, g.nameColorB = "CUSTOM", 0.83, 0.17, 0.29
g.nameClassColor, g.npcNameRed, g.nameNpcClassColor = false, false, false
for index, mode in ipairs({ "AUTO", "TARGET_NAME", "TOT_NAME" }) do
    local expectedR, expectedG, expectedB = 0.83 - index / 10, 0.17 + index / 10, 0.29
    g.nameColorR, g.nameColorG, g.nameColorB = expectedR, expectedG, expectedB
    db.targettarget.totInlineColorMode = mode
    Paint()
    text.UpdateInline(frame, "UNIT_TARGET", "target")
    local cr, cg, cb = frame.totInlineText:GetTextColor()
    assert(cr == expectedR and cg == expectedG and cb == expectedB,
        "inline Target of Target name lost the custom name color in " .. mode .. " mode")
end
-- B2-1: InlineToT driver validates compound RegisterUnitEvent filters, rejects foreign units, and suspends on Target hide.
do
    local inlineElem = assert(core.UF.elements.InlineToT, "B2-1: InlineToT element missing")
    frame.unit = "target"
    frame.MSUFUnitKey = "target"
    frame._msufActiveElements = frame._msufActiveElements or {}
    frame._msufActiveElements.InlineToT = true
    local beforeCount = #mw.world.widgets.frames
    assert(inlineElem.Apply(frame, frame.MSUFSpec) == true, "B2-1: InlineToT.Apply did not configure driver")
    local driver = assert(mw.world.widgets.frames[beforeCount + 1], "B2-1: inline ToT driver frame was not created")
    -- Stub IsEventRegistered returns (true, nil), simulating rejected compound filter fallback: driver must unregister.
    assert(not next(driver.events or {}), "B2-1: rejected compound RegisterUnitEvent fallback was not unregistered")
    -- Simulate client accepting the compound unit filter: verify foreign unit rejection and hide/show lifecycle.
    driver.IsEventRegistered = function(self, ev)
        if self.events and self.events[ev] then return true, "targettarget" end
        return false, nil
    end
    assert(inlineElem.Apply(frame, frame.MSUFSpec) == true)
    assert(driver.events and driver.events.UNIT_NAME_UPDATE == true, "B2-1: accepted compound filter did not stay registered")
    local beforeText = frame.totInlineText:GetText()
    local savedInlineName = inlineName
    inlineName = "ForeignLeakName"
    driver:GetScript("OnEvent")(driver, "UNIT_NAME_UPDATE", "raid22")
    assert(frame.totInlineText:GetText() == beforeText,
        "B2-1: foreign unit token raid22 updated inline Target-of-Target name")
    driver:GetScript("OnEvent")(driver, "UNIT_NAME_UPDATE", Secrets.New("string"))
    assert(frame.totInlineText:GetText() == beforeText,
        "B2-1: secret unit token updated inline Target-of-Target name")
    driver:GetScript("OnEvent")(driver, "UNIT_NAME_UPDATE", "targettarget")
    assert(frame.totInlineText:GetText() == "ForeignLeakName",
        "B2-1: valid targettarget unit token did not update inline Target-of-Target name")
    inlineName = savedInlineName
    frame:Hide()
    World.FireScript(frame, "OnHide")
    assert(not next(driver.events or {}), "B2-1: hiding target frame left inline ToT driver events registered")
    frame:Show()
    World.FireScript(frame, "OnShow")
    assert(driver.events and driver.events.UNIT_NAME_UPDATE == true, "B2-1: showing target frame did not rebind inline ToT driver")
    inlineElem.Disable(frame)
end
db.targettarget.showToTInTargetName = false
Paint()
assert(frame._msufNameAnchorTextActive ~= true and not frame.totInlineSep:IsShown(),
    "turning inline text off retained the suffix or its sizing sink")
print("PASS inline Target of Target name sizing and position control: " .. flavor)
