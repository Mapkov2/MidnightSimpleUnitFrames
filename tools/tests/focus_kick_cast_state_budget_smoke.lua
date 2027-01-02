-- focus_kick_cast_state_budget_smoke.lua <repoRoot> [print]
--
-- The Focus Interrupt Tracker icon receives every focus cast state the castbar
-- engine publishes (MSUF_FocusKick_StateDriver.lua -> ApplyCastState). Its
-- geometry and time-text font are owned by the option, font, drag and shake
-- paths; a cast state only re-lays the icon out when that geometry changed
-- underneath it. Pinned:
--   * budget: one active cast state, Lua VM instructions and bytes with the
--     collector stopped (frozen 2026-10-02 from the cost before the change,
--     plus 2 %);
--   * a cast state re-anchors the icon after a profile changes its size or
--     position without the options path, and during a drag or the interrupt
--     shake, exactly as before;
--   * an unchanged cast state does not re-anchor the icon or its edges;
--   * the aura icon shapes: a circle masks the backdrop and the spell icon of
--     the live icon and the on-screen preview and swaps the square edges for
--     the shape ring, which the ready colour keeps tinting; Follow Portrait
--     and Rectangle bring the edges back, and a never-shaped icon is left as
--     it was.
--
-- Plain Lua 5.1, repo root as arg 1.

local root = assert(arg and arg[1], "repository root argument missing"):gsub("\\", "/"):gsub("/$", "")
local loadfile = assert(loadfile(root .. "/tools/tests/castbar_namespace_fixture.lua"))().Loader(loadfile)
local printOnly = arg[2] == "print"

local function Check(condition, message)
    if not condition then error(message or "check failed", 2) end
end

local anchors = 0
local function NoOp() end
local WIDGET_MT = { __index = function(_, key)
    if type(key) == "string" and key:match("^%u%l") then return NoOp end
    return nil
end }
local function Widget(name)
    local widget = setmetatable({ shown = false, name = name, scripts = {} }, WIDGET_MT)
    function widget:SetScript(script, handler) self.scripts[script] = handler end
    function widget:HookScript() end
    function widget:Show() self.shown = true end
    function widget:Hide() self.shown = false end
    function widget:IsShown() return self.shown end
    function widget:SetPoint(_, relative) anchors = anchors + 1 self.relative = relative end
    function widget:GetCenter() return 500, 400 end
    function widget:CreateTexture() return Widget() end
    function widget:CreateFontString() return Widget() end
    function widget:CreateAnimationGroup() return Widget() end
    function widget:CreateAnimation() return Widget() end
    if name then _G[name] = widget end
    return widget
end
_G.WOW_PROJECT_ID, _G.WOW_PROJECT_MAINLINE = 1, 1
_G.UIParent = Widget("UIParent")
_G.CreateFrame = function(_, name) return Widget(name) end
local pending = {}
_G.C_Timer = { After = function(_, fn) pending[#pending + 1] = fn end }
_G.InCombatLockdown = function() return false end
_G.MSUF_SetFontChecked = function() return true end
_G.MSUF_DB = { general = { enableFocusKickIcon = true }, focus = {} }
if _G.MSUF and _G.MSUF.Castbars and _G.MSUF.Castbars.Config.ready then _G.MSUF.Castbars.Config.Compile() end
-- The providers the icon calls; each loads before it in every TOC (Kernel
-- Util and Libs, Runtime/MSUF_FontRegistry.lua, Castbars_Core, the castbar
-- manager, the state driver, the interrupt-ready indicator).
_G.MSUF_GetFontPath = function() return "Fonts\\FRIZQT__.TTF" end
_G.MSUF_GetFontFlags = function() return "OUTLINE" end
_G.MSUF_GetConfiguredFontColor = function() return 1, 1, 1 end
_G.MSUF_MarkFontApplyFailed = NoOp
-- Runtime/MSUF_FontRegistry.lua and MSUF_Fonts.lua, which the icon requires: the
-- budget pins the icon's own cost, so the font owners answer through the checked
-- font setter above (the path this pin was frozen on).
_G.MSUF_ResolveSafeFontPath = function(fontPath) return fontPath end
_G.MSUF_ApplyResolvedFont = function(fontString, fontPath, fontSize, fontFlags)
    return _G.MSUF_SetFontChecked(fontString, fontPath, fontSize, fontFlags)
end
_G.MSUF_GetCastbarTimeFormat = function() return "CURRENT" end
_G.MSUF_RegisterCastbar = NoOp
_G.MSUF_SetIconTexture = function(texture, icon) texture:SetTexture(icon) end
_G.MSUF_KickReady_Init = NoOp
_G.MSUF_KickReady_IsReady = function() return true end
_G.MSUF_KickReady_EvaluateRGBA = function() return 0.2, 1, 0.2, 1 end
_G.MSUF_FocusKickDriver_ForceUpdate = NoOp

local ns = { ExportPublic = function(name, value) _G[name] = value return value end }
assert(loadfile(root .. "/MidnightSimpleUnitFrames/Libs/MSUFUnitFrames/MSUF_UF_Layers.lua"))("MidnightSimpleUnitFrames", ns)
assert(loadfile(root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_CastbarVisuals.lua"))("MidnightSimpleUnitFrames", ns)
assert(loadfile(root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_FocusKickIcon.lua"))("MidnightSimpleUnitFrames", ns)
local apply = assert(_G.MSUF.Castbars.FocusKick.FocusKick_ApplyCastState, "MSUF_FocusKick_ApplyCastState missing")

local state = { active = true, icon = 136243, isNotInterruptible = false }
apply(state)
local icon = assert(_G.MSUF.Castbars.Frames.focusKick, "focus kick icon not built")

-- Budget ----------------------------------------------------------------------
-- Before the change: 871 instructions and 200 bytes (a font closure per call).
local BUDGET = { 888, 8 }
local WARMUP, INSTRUCTION_REPS, ALLOCATION_REPS = 50, 200, 2000
for _ = 1, WARMUP do apply(state) end
local ticks = 0
debug.sethook(function() ticks = ticks + 1 end, "", 1)
for _ = 1, INSTRUCTION_REPS do apply(state) end
debug.sethook()
collectgarbage("collect")
collectgarbage("stop")
local before = collectgarbage("count")
for _ = 1, ALLOCATION_REPS do apply(state) end
local bytes = (collectgarbage("count") - before) * 1024 / ALLOCATION_REPS
collectgarbage("restart")
local instructions = ticks / INSTRUCTION_REPS
local line = string.format("focus kick cast state %8.1f instructions %8.1f bytes  (budget %d / %d)",
    instructions, bytes, BUDGET[1], BUDGET[2])
if printOnly then print(line) return end
Check(instructions <= BUDGET[1] and bytes <= BUDGET[2], "focus kick cast state over budget: " .. line)

-- Behaviour ---------------------------------------------------------------
local general = _G.MSUF_DB.general
local function Anchors(fn)
    local before = anchors
    fn()
    return anchors - before
end

Check(Anchors(function() apply(state) end) == 0, "an unchanged cast state re-anchored the icon")

-- A profile switch rewrites the settings without the options path.
local levelReads, levelWrites, strataWrites = 0, 0, 0
local level, strata = 23, "HIGH"
do
    function icon:GetFrameLevel()
        levelReads = levelReads + 1
        return level
    end
    function icon:GetFrameStrata() return strata end
    function icon:SetFrameLevel(value)
        level, levelWrites = value, levelWrites + 1
    end
    function icon:SetFrameStrata(value)
        strata, strataWrites = value, strataWrites + 1
    end
    general.castbarFocusKickLayer = 30
    apply(state)
    Check(level == ns.UF.Layers.ElementLevel(30, 0) and strata == "MEDIUM", "a layer-only profile switch was missed")
    Check(Anchors(function() apply(state) end) == 0, "an unchanged layer invalidated layout")
    general.castbarFocusKickLayer = nil
    apply(state)
    Check(level == 23 and strata == "HIGH", "a profile switch to Auto retained the manual focus-kick layer")
    general.castbarFocusKickLayer = 30
    ns.Castbars.FocusKick.ApplyLayer(general)
    general.castbarFocusKickLayer = nil
    apply(state)
    Check(level == 23 and strata == "HIGH", "Auto after an overview edit reused the previous layout cache")
end
general.focusKickIconWidth = 52
Check(Anchors(function() apply(state) end) > 0, "a cast state kept the icon at the old profile's width")
Check(Anchors(function() apply(state) end) == 0, "the re-anchored icon was anchored again")
general.focusKickIconOffsetX = 120
Check(Anchors(function() apply(state) end) > 0, "a changed X offset was not applied")
general.focusKickIconOffsetY = -40
Check(Anchors(function() apply(state) end) > 0, "a changed Y offset was not applied")
general.focusKickIconHeight = 48
Check(Anchors(function() apply(state) end) > 0, "a changed height was not applied")

-- During a drag the next cast state snaps the icon back, as before.
icon.scripts.OnDragStart(icon)
Check(Anchors(function() apply(state) end) > 0, "a cast state during a drag kept the dragged position")

-- The interrupt shake moves the icon itself; a cast state in between
-- re-anchors it, and the shake's last step restores the layout.
_G.MSUF.Castbars.FocusKick.FocusKick_PlayInterruptFeedback()
Check(Anchors(function() apply(state) end) > 0, "a cast state during the interrupt shake kept the shaken position")
for _ = 1, 20 do
    local queued = pending
    pending = {}
    for index = 1, #queued do queued[index]() end
end
Check(Anchors(function() apply(state) end) == 0, "the layout after the shake was not remembered")

-- Icon shape ------------------------------------------------------------------
assert(loadfile(root .. "/MidnightSimpleUnitFrames/UnitFrames/Effects/MSUF_UF_RoundedSurface.lua"))("MidnightSimpleUnitFrames", ns)
assert(loadfile(root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_CastbarRounded.lua"))("MidnightSimpleUnitFrames", ns)
ns.MSUF_Auras3 = {}
assert(loadfile(root .. "/MidnightSimpleUnitFrames/Auras3/MSUF_Auras3_IconShape.lua"))("MidnightSimpleUnitFrames", ns)
-- 12.2: the ready colour of a hidden cast is secret. SetVertexColor takes it (Color capability) and marks the
-- region: from then on GetVertexColor returns secrets without that capability, which SetVertexColor refuses.
local HIDDEN, READ_BACK = {}, {}
local function Track(region)
    function region:AddMaskTexture(mask) self.mask = mask end
    function region:RemoveMaskTexture() self.mask = nil end
    function region:SetVertexColor(r, g, b, a)
        Check(r ~= READ_BACK, "a hidden colour read back from a region was painted again")
        self.color, self.hidden = { r, g, b, a }, self.hidden or r == HIDDEN
    end
    function region:GetVertexColor()
        if self.hidden then return READ_BACK, READ_BACK, READ_BACK, READ_BACK end
        local c = self.color or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4]
    end
    function region:SetShown(shown) self.visible = shown and true or false end
    return region
end
local function Owner(frame)
    function frame:CreateMaskTexture() return Widget() end
    function frame:CreateTexture() return Track(Widget()) end
    return frame
end
Owner(icon)
Track(icon.bg)
Track(icon.icon)
for index = 1, #icon.edges do Track(icon.edges[index]) end

general.focusKickIconWidth = 44
apply(state)
Check(icon._msufA3AuraShapeMask == nil and icon.edges[1].visible == nil, "a rectangular icon was reshaped")

general.focusKickIconShape = "CIRCLE"
Check(Anchors(function() apply(state) end) > 0, "a changed icon shape was not applied")
local mask = icon._msufA3AuraShapeMask
Check(mask ~= nil and icon.bg.mask == mask and icon.icon.mask == mask, "a circle did not mask the backdrop and the icon")
for index = 1, #icon.edges do Check(icon.edges[index].visible == false, "a circular icon kept its square edges") end
local rings = icon._msufA3ShapedStyleBorders or {}
Check(#rings == 2 and rings[1].shown and rings[2].shown, "the ring is not the 2 px of the square edges")
Check(rings[1].color and rings[1].color[1] == 0.2 and rings[1].color[2] == 1, "the ring is not in the ready colour")
apply({ active = true, icon = 136243, isNotInterruptible = true })
Check(rings[2].color[1] == 0.6 and icon.edges[1].color[1] == 0.6, "the not-interruptible grey did not tint the ring")

-- A focus cast with a hidden ready colour, a layout change while it shows, then the kick (red, shake, layout).
local kickReady = _G.MSUF.Castbars.KickReady
local readyColor = kickReady.KickReady_EvaluateRGBA
kickReady.KickReady_EvaluateRGBA = function() return HIDDEN, HIDDEN, HIDDEN, 1 end
apply(state)
general.focusKickIconWidth = 48
Check(Anchors(function() apply(state) end) > 0, "a changed width was not applied")
Check(rings[1].color[1] == HIDDEN and rings[2].color[1] == HIDDEN, "the new layout lost the hidden ready colour")
_G.MSUF.Castbars.FocusKick.FocusKick_PlayInterruptFeedback()
for _ = 1, 6 do
    local queued = pending
    pending = {}
    for index = 1, #queued do queued[index]() end
end
Check(icon._msufFocusKickLayoutValid == true, "the layout after the shake was not restored")
kickReady.KickReady_EvaluateRGBA = readyColor

local createFrame = _G.CreateFrame
local widgets = assert(loadfile(root .. "/.github/scripts/msuf_test_stubs.lua"))().New({
    shown = true, registerGlobalNames = true, pin = { EnableKeyboard = NoOp },
})
_G.CreateFrame = function(...) return Owner(widgets:CreateFrame(...)) end
local kick = ns.Castbars.FocusKick
general.showFocusCastTime = false
kick.FocusKick_SetPreviewEnabled(true)
_G.CreateFrame = createFrame
local preview = assert(_G.MSUF_FocusKickPreviewFrame, "focus kick preview not built")
Check(preview.icon.mask ~= nil and preview.icon.mask == preview._msufA3AuraShapeMask, "the preview icon is not a circle")
local text, timer = preview.timeText, preview._msufFakeTimerAG
local function CheckTimeOff()
    Check(preview:IsShown() and not text:IsShown() and text:GetText() == "" and not timer:IsPlaying(),
        "the tracker preview counted down with focus cast time disabled")
end
CheckTimeOff()
general.showFocusCastTime = true
kick.FocusKick_SyncPreview()
Check(text:IsShown() and text:GetText() == "5.0" and timer:IsPlaying(), "enabling time did not start the sample")
timer:GetScript("OnLoop")(timer)
local sample = text:GetText()
kick.FocusKick_SyncPreview()
Check(sample ~= "5.0" and text:GetText() == sample and timer:IsPlaying(), "a layout refresh reset the sample")
general.showFocusCastTime = false
kick.FocusKick_SyncPreview()
CheckTimeOff()
kick.FocusKick_SetPreviewEnabled(false)
general.showFocusCastTime = nil
kick.FocusKick_SetPreviewEnabled(true)
Check(text:IsShown() and timer:IsPlaying(), "the default time setting did not restore the sample")
kick.FocusKick_SetPreviewEnabled(false)
Check(not preview:IsShown() and not timer:IsPlaying(), "closing the preview kept the timer running")
kick.FocusKick_SetPreviewEnabled(true)
Check(timer:IsPlaying(), "reopening the preview did not restart the sample")
kick.FocusKick_SetPreviewEnabled(false)

general.focusKickIconShape = "FOLLOW_PORTRAIT"
apply(state)
Check(icon.bg.mask == nil and icon.icon.mask == nil, "Follow Portrait kept the circle mask")
for index = 1, #icon.edges do Check(icon.edges[index].visible == true, "Follow Portrait did not bring the edges back") end
Check(not (rings[1].shown or rings[2].shown), "Follow Portrait kept the ring")
general.focusKickIconShape = nil
Check(Anchors(function() apply(state) end) > 0, "clearing the icon shape was not applied")
Check(Anchors(function() apply(state) end) == 0, "the rectangular icon was anchored again")

-- A cast stop keeps the anchor. Disabling the backend must drop it even
-- without an options layout, then reacquire it with unchanged settings.
ns.EditModeController = {}
_G.MSUF_EM2 = ns.EditModeController
local shared = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/MSUF_UF_Shared.lua"
local fixture = assert(loadfile(root .. "/tools/tests/castbar_namespace_fixture.lua"))()
fixture.PrepareFile(root, ns, _G, _G.loadfile, shared)
assert(loadfile(shared))("MidnightSimpleUnitFrames", ns)
assert(loadfile(root .. "/MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_Registry.lua"))("MidnightSimpleUnitFrames", ns)
local registry = ns.EditModeController.Registry
local setPoint, show = icon.SetPoint, icon.Show
local width, height, x, y, shownAt, shownX, shownY
function icon:SetSize(w, h) width, height = w, h end
function icon:SetPoint(point, relative, other, dx, dy)
    x, y = dx, dy
    setPoint(self, point, relative, other, dx, dy)
end
local shownLevel, shownStrata
function icon:Show()
    if not shownLevel then shownLevel, shownStrata = level, strata end
    shownAt, shownX, shownY = self.relative, x, y
    show(self)
end
general.focusKickIconAnchor = "player"
apply(state)
apply(nil)
Check(not icon:IsShown() and ns.UF.IsAnchorFollowed("player"), "a cast stop dropped the enabled tracker anchor")
apply(state)
ns.Castbars.Backend.Set("focus", "HIDE", general)
apply(nil)
Check(not icon:IsShown() and not registry.HasAnchors(), "the disabled focus castbar kept the tracker anchor")
Check(general.enableFocusKickIcon and general.focusKickIconAnchor == "player", "disabling the backend changed tracker settings")
ns.Castbars.Backend.Set("focus", "MSUF", general)
apply(state)
Check(icon:IsShown() and ns.UF.IsAnchorFollowed("player"), "the re-enabled tracker did not rebind its anchor")
Check(Anchors(function() apply(state) end) == 0, "the rebound tracker repeated its layout")

-- A start and interrupt in the same frame can show feedback before the
-- queued cast state ever lays the re-enabled icon out.
local castbars = root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_"
assert(loadfile(castbars .. "CastbarUtils.lua"))("MidnightSimpleUnitFrames", ns)
assert(loadfile(castbars .. "CastbarEngine.lua"))("MidnightSimpleUnitFrames", ns)
assert(loadfile(castbars .. "FocusKick_StateDriver.lua"))("MidnightSimpleUnitFrames", ns)
local engine = ns.Castbars.Engine
engine.BuildCastState = NoOp -- idle focus
local function Drain()
    while #pending > 0 do table.remove(pending, 1)() end
end
local function SwitchBackend(value)
    ns.Castbars.Backend.Set("focus", value, general)
    ns.Castbars.FocusDriver.FocusKickDriver_ForceUpdate()
    Drain()
end
SwitchBackend("MSUF")
local marker = icon.relative
Check(marker and marker ~= UIParent and not icon:IsShown(), "idle focus lost the Player marker")
SwitchBackend("HIDE")
Check(not registry.HasAnchors() and not icon:IsShown(), "idle disable kept the tracker anchor")
local function FirstInterrupt(parent, retained)
    if retained then
        ns.Castbars.FocusDriver.FocusKickDriver_ForceUpdate()
        Drain()
        Check(not icon:IsShown() and icon.relative == parent and ns.UF.IsAnchorFollowed("player"),
            "idle refresh lost the retained Player marker")
    else
        SwitchBackend("MSUF")
        Check(not icon:IsShown() and not registry.HasAnchors(), "idle re-enable eagerly rebound the tracker")
    end
    engine:Notify("focus", state, "UNIT_SPELLCAST_START")
    Check(#pending == 1 and not icon:IsShown(), "start did not queue a single cast update")
    local before = anchors
    engine:Notify("focus", nil, "UNIT_SPELLCAST_INTERRUPTED")
    local points = anchors - before
    Check(icon:IsShown() and icon.relative == parent and registry.HasAnchors() == (parent ~= UIParent),
        "the first shake missed the selected anchor")
    Check(parent == UIParent or ns.UF.IsAnchorFollowed(general.focusKickIconAnchor), "feedback followed the old unit")
    Check(shownAt == parent and shownY == general.focusKickIconOffsetY
        and (shownX == general.focusKickIconOffsetX or shownX == general.focusKickIconOffsetX + 6),
        "feedback showed at a stale position")
    Check(x == general.focusKickIconOffsetX + 6 and y == general.focusKickIconOffsetY, "wrong first shake offset")
    table.remove(pending, 1)() -- the queued start, before either feedback timer
    Check(icon:IsShown() and icon.relative == parent and not icon._msufFocusCastActive, "the coalesced stop lost feedback")
    SwitchBackend("HIDE")
    Check(not registry.HasAnchors() and not icon:IsShown(), "feedback rebound the disabled tracker")
    return points
end
-- No live provider in this fixture: one marker point and one shake point.
Check(FirstInterrupt(marker) <= 2, "unchanged first shake repeated icon or edge layout")
local function CheckFeedbackLayer(layer, expectedLevel, expectedStrata, writes, retained)
    if retained then
        SwitchBackend("MSUF")
        engine:Notify("focus", state, "UNIT_SPELLCAST_START")
        Drain()
        Check(icon:IsShown() and icon.relative == marker, "ordinary cast did not acquire the Player marker")
        engine:Notify("focus", nil, "UNIT_SPELLCAST_STOP")
        Drain()
        Check(not icon:IsShown() and registry.HasAnchors(), "ordinary cast stop released the Player marker")
    end
    general.castbarFocusKickLayer = layer
    shownLevel, shownStrata = nil, nil
    levelReads, levelWrites, strataWrites = 0, 0, 0
    local points = FirstInterrupt(marker, retained)
    Check(points == (retained and 1 or 2), "a layer-only switch missed or repeated tracker placement")
    Check(shownLevel == expectedLevel and shownStrata == expectedStrata, "first feedback showed on the old layer")
    Check(levelReads == writes and levelWrites == writes and strataWrites == writes,
        "feedback repeated layer work or missed the layer change")
end
local manualLevel = ns.UF.Layers.ElementLevel(30, 0)
for _, retained in ipairs({ false, true }) do
    CheckFeedbackLayer(30, manualLevel, "MEDIUM", 1, retained)
    CheckFeedbackLayer(30, manualLevel, "MEDIUM", 0, retained)
    CheckFeedbackLayer(nil, 23, "HIGH", 1, retained)
    CheckFeedbackLayer(nil, 23, "HIGH", 0, retained)
end
general.focusKickIconAnchor = "target"
general.focusKickIconOffsetX, general.focusKickIconOffsetY = 82, -15
Check(FirstInterrupt(marker) <= 2, "moving the tracker repeated its edge layout")
general.focusKickIconWidth, general.focusKickIconHeight = 67, 55
FirstInterrupt(marker)
Check(width == 67 and height == 55, "first feedback kept the old icon size")
general.focusKickIconShape = "CIRCLE"
FirstInterrupt(marker)
Check(icon.icon.mask and icon.icon.mask == icon._msufA3AuraShapeMask, "first feedback kept the old shape")
general.focusKickIconAnchor = "none"
Check(FirstInterrupt(UIParent) == 1, "unanchored feedback repeated the layout")

print("focus_kick_cast_state_budget_smoke: ok (" .. line .. ")")
