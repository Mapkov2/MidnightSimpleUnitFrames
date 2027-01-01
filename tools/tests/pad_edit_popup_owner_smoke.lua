-- Forever's gamepad moves the element under the ring, and in a popup the element the popup belongs to.
--   lua5.1 tools/tests/pad_edit_popup_owner_smoke.lua <repoRoot>
local root = (arg[1] or "."):gsub("/$", "")
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local NamespaceView = assert(loadfile(root .. "/tools/tests/namespace_view.lua"))()
local w = World.New(root, "Forever")
local ns = w.core
local function Fire(f, script, ...) local h = f.scripts[script] if h then return h(f, ...) end end
w.env.GetCursorPosition = function() return 300, 400 end
w.env.SetOverrideBindingClick = function() end
w.env.ClearOverrideBindings = function() end
w:LoadGraph("MidnightSimpleUnitFrames", World.Graph(root, World.CoreTOC(w.client.tocSuffix or "Forever"), "enUS", "camelot"), ns)
assert(not w:FirstFailure(), tostring(w:FirstFailure()))
local env = NamespaceView(w)
-- The stub has no named globals, no parent visibility and no OnShow/OnHide. Widget behaviour only, no add-on logic.
local function Publish() for _, f in ipairs(w.widgets.frames) do if f.frameName then w.env[f.frameName] = w.env[f.frameName] or f end end end
Publish()
local rawCreate = w.env.CreateFrame
w.env.CreateFrame = function(t, n, ...) local f = rawCreate(t, n, ...) if n then w.env[n] = f end return f end
local M = w.widgets.Methods
for _, n in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets", "SetMaxLetters",
    "ClearFocus", "SetCursorPosition", "HighlightText", "SetAutoFocus", "EnableGamePadStick" }) do M[n] = function() end end
M.HasFocus = function() return false end
M.IsVisible = function(self) local f = self while f do if not f.shown then return false end f = f.parent end return true end
M.Show = function(self) if not self.shown then self.shown = true Fire(self, "OnShow") end end
M.Hide = function(self) if self.shown then self.shown = false Fire(self, "OnHide") end end
M.SetShown = function(self, on) if on then self:Show() else self:Hide() end end
M.GetRect = function(self)
    if self._barKey then local c = env.MSUF_EM2.Registry.Get(self._barKey) local f = c and c.getFrame and c.getFrame()
        if f then return f.left, f.bottom, f.width, f.height end end
    return self.left or 50, self.bottom or 50, math.max(self.width or 0, 20), math.max(self.height or 0, 20)
end
M.IsMouseEnabled = function(self) local o = self:GetObjectType() -- buttons take clicks by default
    if self.mouseEnabled == nil then return o == "Button" or o == "EditBox" or o == "Slider" end return self.mouseEnabled end
M.GetEffectiveAlpha = function() return 1 end
for _, n in ipairs({ "SetOwner", "AddLine", "AddDoubleLine", "ClearLines" }) do M[n] = M[n] or function() end end
M.IsOwned = M.IsOwned or function() return false end
M.Finish = nil -- a stub method that frames do not have
local input
M.EnableGamePadButton = function(self, on) if on then input = self end end
-- The client's click runs the real scripts.
M.MouseDown = function(self, b) Fire(self, "OnMouseDown", b) end
M.MouseUp = function(self, b) Fire(self, "OnMouseUp", b) if self:IsObjectType("Button") then Fire(self, "OnClick", b) end end
w.env.InputUtil = { IsGamepadUIEnabled = function() return true end }
w.env.IsAltKeyDown, w.env.IsControlKeyDown, w.env.IsShiftKeyDown = function() return false end, function() return false end, function() return false end
env.MSUF_InitProfiles()
env.MSUF_EnsureOptionsLoaded = function() return false end
local em, pad, db = env.MSUF_EM2, ns.PadNavigation, env.MSUF_DB
local function Region(x, y, ww, hh)
    local f = env.CreateFrame("Frame", nil, env.UIParent); f:SetSize(ww, hh); f.left, f.bottom = x, y; f:Show(); return f
end
local bars = { player = Region(200, 400, 200, 40), target = Region(700, 400, 200, 40) }
ns.UF.GetFrame = function(k) return bars[k] end
for k, f in pairs(bars) do local c = em.Registry.Get(k) c.getFrame = function() return f end end
ns.UF.Apply = function() return true end
local cfg = em.Registry.Get("castbar_target")
local castRegion = Region(700, 300, 200, 20)
cfg.getFrame = function() return castRegion end
if cfg.isEnabled then cfg.isEnabled = function() return true end end
assert(env.MSUF_SetMSUFEditModeDirect(true, "player"))
em.Movers.Show(); em.Movers.SyncAll(); Publish()
local Poll
local function Press(b) Publish() Fire(input, "OnGamePadButtonDown", b); Fire(input, "OnGamePadButtonUp", b) Poll() end
local now = env.GetTime()
local function Ring() local control = pad.GetSelection() return control and control._barKey or "popup" end
w:FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
function Poll() -- PadNavigation's 4 Hz ticker
    for _, t in ipairs(w.widgets.tickers) do if t.delay == 0.25 and not t.cancelled then t.callback() end end
    w.widgets:AdvanceTime(0.3) w.widgets:RunTimers(100)
end
for _ = 1, 4 do Poll() end
assert(pad.IsCapturing() and input, "the pad is not active")
w.widgets:RunTimers(100)
local function Goto(key) for _ = 1, 40 do if Ring() == key then return end Press("PADRSHOULDER") end error("RB does not reach " .. key) end
local function Move() Press("PAD4"); Press("PADDRIGHT"); Press("PAD4") end

local function Moved(want, label)
    local function X() return { player = db.player.offsetX, target = db.target.offsetX, castbar = db.general.castbarTargetOffsetX or 0 } end
    local before = X()
    Move()
    for key, x in pairs(X()) do
        assert((x == before[key] + 1) == (key == want) and (key == want or x == before[key]),
            ("%s: %s went from %s to %s"):format(label, key, tostring(before[key]), tostring(x)))
    end
end
-- A click on a preview can change Focus while the ring's unit key stays on Player.
Goto("player")
assert(em.State.GetUnitKey() == "player")
em.Popups.Open("castbar_target", em.Movers.Get("castbar_target"))
Poll()
Poll()
assert(em.CastPopup.IsOpen())
if Ring() == "popup" then Press("PADRTRIGGER") end
Goto("player")
Moved("player", "on the player after opening the castbar preview")
em.Popups.CloseAll()
Goto("castbar_target") Press("PAD1")
assert(em.CastPopup.IsOpen(), "A did not open the castbar's popup")
Moved("castbar", "in the castbar's popup")
Press("PADRTRIGGER") Goto("player")
assert(em.CastPopup.IsOpen(), "the popup closed by itself")
Moved("player", "on the player beside the castbar's popup")
Press("PADRTRIGGER")
assert(Ring() == "popup", "RT did not return to the popup")
Moved("castbar", "back in the castbar's popup")
em.Popups.CloseAll()
Goto("target") Press("PAD1")
Moved("target", "in the target's popup")
Press("PADRTRIGGER") Goto("player")
Moved("player", "on the player beside the target's popup")
Press("PADRTRIGGER")
Moved("target", "back in the target's popup")
assert(em.State.GetUnitKey() == "target", "the popup's element is not selected")
assert(#(w.reported or {}) == 0, (w.reported or {})[1])
print("PASS Forever: the gamepad moves what it points at")
