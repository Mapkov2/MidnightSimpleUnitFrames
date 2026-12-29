-- The undo strip names a setting's change "<frame or page>, <setting>: <new value>", the value as the control shows it
-- (option text, On/Off, a number) and a color without one, and the step keeps that text once it is made.
--   lua tools/tests/history_step_label_smoke.lua <repo root> <Mainline|Forever|...>
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local client = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local w = World.Open(root, client, { beforeCore = function(world) World.InstallNativeUnitInputs(world) end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true })
local M, db = w.M, w.env.MSUF_DB
local function Check(ok, message) if not ok then error(client .. ": " .. message, 2) end return ok end
local function Fit(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
end
-- The step a change made: its label is text (built when the step was made) and the strip shows that text.
local function Step(want, what)
    w:RunTimers()
    local top = M.historyUndo[#M.historyUndo]
    Check(top and type(top.label) == "string", what .. ": the step holds no text label")
    local shown = M.GetHistoryState().undoLabel
    Check(shown == want, what .. ": the step reads \"" .. tostring(shown) .. "\", not \"" .. want .. "\"")
    return top
end

-- Unit frame: Target's health color scheme, a pick on the tile face (the menu's option text).
local ui = assert(M.EditorPilot.Open("target"))
Fit(ui)
Check(ui:SelectPart("Health", true, nil, "basics"), "no Target health part")
w:RunTimers()
local scheme = assert(ui.unitEditorWidgets["menu2.uf_target.unit.basics.health_color_mode"])
Check(scheme._msuf2Title:GetText() == "Health color scheme", "the scheme row is no longer named Health color scheme")
local pick = db.target.healthColorMode == "unified" and "class" or "unified"
for _, tile in ipairs(scheme.buttons) do
    if tile._msuf2Value == pick then tile:Click("LeftButton") end
end
Check(db.target.healthColorMode == pick, "the tile click did not write the scheme")
Step("Target, Health color scheme: " .. (pick == "unified" and "One color" or "Class color"), "unit frame pick")
Check(M.Undo() and M.GetHistoryState().redoLabel == "Target, Health color scheme: "
    .. (pick == "unified" and "One color" or "Class color"), "Redo lost the step's label")
Check(M.Redo(), "Redo refused")

-- The fixture drains timers but does not advance native fade animations.
local function FinishFeedback(row)
    w:RunTimers()
    if row.feedback:IsShown() then
        World.FireScript(row.feedback._msuf2AlphaFade, "OnFinished")
    end
    Check(not row.feedback:IsShown() and not row.feedbackIcon:IsShown() and row.label:IsShown(),
        "feedback did not release the strip")
end

-- Undo shows the return trip, Redo the same original setting and direction after moving to the other stack.
local function CheckChange(prefix, old, new)
    local fwd, back = prefix .. old .. " -> " .. new, prefix .. new .. " -> " .. old
    local s, row = M.GetHistoryState(), M.historyControls
    Check(s.undoChange == fwd and s.undoAction == back, "wrong directions: " .. tostring(s.undoChange) .. " / " .. tostring(s.undoAction))
    Check(row.label:GetText() == "Last change: " .. fwd, "footer missing values: " .. tostring(row.label:GetText()))
    Check(M.Undo() and M.GetHistoryState().redoChange == fwd, "wrong Redo direction")
    Check(row.nextRedo:GetText() == "Redo: " .. fwd, "redo slot lost the next change")
    local original = row:GetWidth()
    local function Resize(width)
        row:SetWidth(width)
        World.FireScript(row, "OnSizeChanged", width, row:GetHeight())
    end
    local function CheckFeedback(action)
        Check(row.feedback:GetText() == action, "missing history feedback")
        Check(not row.label:IsShown() and not row.nextRedo:IsShown() and not row.divider:IsShown(),
            "history text shares the feedback slot")
    end
    CheckFeedback("Undid " .. back)
    Resize(420)
    Resize(1400)
    CheckFeedback("Undid " .. back)
    FinishFeedback(row)
    Check(row.nextRedo:IsShown() and row.divider:IsShown() and row.label:GetWidth() + row.nextRedo:GetWidth() < 1200,
        "Undo and Redo must fit between the buttons and the counter")
    Resize(420)
    Check(not row.nextRedo:IsShown() and not row.divider:IsShown() and row.redo:IsEnabled(), "narrow strip loses the Redo button or overlaps")
    Resize(original)
    Check(M.Redo() and M.GetHistoryState().undoChange == fwd and row.nextRedo:GetText() == "", "Redo retained a stale action")
    CheckFeedback("Redid " .. fwd)
    FinishFeedback(row)
end

-- A color names no value.
-- The color sits behind the Health part's color dots: the picker's swatch for it makes the step.
local record
for _, setting in ipairs(ui.partByKey.Health.settings) do
    if setting.key == "menu2.uf_target.unit.basics.health_color" then record = setting end
end
Check(record and ui:Reveal(ui.scope, "Health", record), "no Target health color")
w:RunTimers()
local dots = assert(ui.colorDots and ui.colorDots[record], "the health color has no color dots")
local colorName = M.EditorSpecs.RowAccess(record, ui.scope).decl.colorLabel or record.label
local open, owners = M.Widgets.OpenColorContextPicker, nil
M.Widgets.OpenColorContextPicker = function(_, list) owners = list end
World.FireScript(dots, "OnClick", "LeftButton")
M.Widgets.OpenColorContextPicker = open
local swatch
for _, owner in ipairs(owners or {}) do if owner._msuf2ColorLabel == colorName then swatch = owner end end
Check(swatch, "the dots do not offer " .. colorName)
swatch:_msuf2BeginColorInteraction()
swatch._msuf2OnColorChanged(0.21, 0.43, 0.65)
swatch:_msuf2CommitColorInteraction()
Step("Target, " .. M.Tr(record.label), "color")

-- A part's switch in the parts list (the spec's write step) names its frame and On or Off too.
local portrait = assert(M.EditorShellPanels.List.ShowPart(ui, assert(ui.partByKey.Portrait)))
local portraitOn = portrait.presence:GetChecked() and true or false
portrait.presence:Click("LeftButton")
Step("Target, Portrait: " .. (portraitOn and "Off" or "On"), "parts list switch")

CheckChange("Target, Portrait: ", portraitOn and "On" or "Off", portraitOn and "Off" or "On")

-- Group frame: Party's switch and slider (On/Off, the number as the field shows it).
-- Its rows are live only while Party frames are on.
db.gf_party.enabled = true
Check(M.Open("party"), "no Party page")
local group = assert(M.cache.gf_editor.editorUI)
Check(group:SetScope("party"), "no Party scope")
Fit(group)
Check(group:SelectPart("Health", false, nil, "basics"), "no Party health part")
w:RunTimers()
-- A home opens on its first section: the gradient switch is revealed where it lives.
local GRADIENT = "menu2.opt.bars.global.gradient.enable.gradient"
if group.homes then
    local gradient, owner
    for _, part in ipairs(group.parts) do
        for _, s in ipairs(part.settings) do if s.control == GRADIENT then gradient, owner = s, part end end
    end
    Check(gradient and group:Reveal("party", owner.key, gradient), "the Party gradient switch is not revealed")
    w:RunTimers()
end
local switch = assert(group.unitEditorWidgets[GRADIENT])
local switchName = switch._msuf2Label and switch._msuf2Label:GetText() or switch._msuf2Title:GetText()
local was = switch:GetChecked() and true or false
switch:Click("LeftButton")
Check((switch:GetChecked() and true or false) ~= was, "the Party switch did not turn")
Step("Party, " .. switchName .. ": " .. (was and "Off" or "On"), "group switch")
-- The gradient strength the switch just turned on: its value reads as its field shows it (a share in percent).
local strength
for _, row in ipairs(group.entries) do
    if row.setting and row.setting.savedKey == "gf_party.gradientStrength" then strength = group.unitEditorWidgets[row.setting.key] end
end
Check(strength and strength:IsVisible() and strength:IsEnabled(), "no live Party gradient strength slider")
local strengthName = strength._msuf2Title:GetText()
local function Saved(want) return math.abs((tonumber(db.gf_party.gradientStrength) or -1) - want) < 0.001 end
local target = Saved(0.7) and 0.6 or 0.7
World.FireScript(strength, "OnValueChanged", target)
Check(Saved(target), "the Party slider did not write")
Step(("Party, %s: %d%%"):format(strengthName, math.floor(target * 100 + 0.5)), "group slider")
-- A drag is one step, named by the value it ends on (read when the step is made, at the release).
local steps = #M.historyUndo
World.FireScript(strength, "OnMouseDown", "LeftButton")
-- The drag's step is named once, when it opens: its ticks build no label (no allocation per frame of a drag).
local makeLabel, labels = M.HistoryStepLabel, 0
M.HistoryStepLabel = function(...) labels = labels + 1 return makeLabel(...) end
World.FireScript(strength, "OnValueChanged", target + 0.1)
World.FireScript(strength, "OnValueChanged", target + 0.2)
M.HistoryStepLabel = makeLabel
Check(labels == 0, "the drag's ticks built " .. labels .. " step labels")
World.FireScript(strength, "OnMouseUp", "LeftButton")
Check(Saved(target + 0.2), "the Party drag did not write")
w:RunTimers()
Check(#M.historyUndo == steps + 1, "the drag is not one step")
Step(("Party, %s: %d%%"):format(strengthName, math.floor((target + 0.2) * 100 + 0.5)), "group slider drag")
CheckChange("Party, " .. strengthName .. ": ", math.floor(target * 100 + 0.5) .. "%", math.floor((target + 0.2) * 100 + 0.5) .. "%")
-- The step of a release is made a tick later: a switch to Raid before it must not name Raid's value.
local final = Saved(0.9) and 0.85 or 0.9
World.FireScript(strength, "OnMouseDown", "LeftButton")
World.FireScript(strength, "OnValueChanged", final)
World.FireScript(strength, "OnMouseUp", "LeftButton")
db.gf_raid.enabled = true
Check(group:SetScope("raid"), "no Raid scope")
Check(Saved(final), "the Party release did not write")
Step(("Party, %s: %d%%"):format(strengthName, math.floor(final * 100 + 0.5)), "slider step made after a switch to Raid")
-- A value the player typed is shown as typed: no machine key turned into words.
local typed = tostring(M.HistoryStepLabel(function() return "Gameplay" end, "Combat enter text", "PULL_NOW"))
Check(M.HistoryDisplayLabel(typed) == "Gameplay, Combat enter text: PULL_NOW", "a typed value reads " .. M.HistoryDisplayLabel(typed))
-- Redo of the last step disables Redo under the mouse. The client runs no OnLeave on a disabled button unless it keeps its
-- motion scripts; the tooltip must still go when the mouse leaves.
local strip = M.historyControls
-- The world's tooltip has no owner: this one keeps its owner and whether it is shown; other calls do nothing.
local tooltip = setmetatable({}, { __index = function() return function() end end })
function tooltip:SetOwner(owner) self.owner, self.shown = owner, false end
function tooltip:GetOwner() return self.owner end
function tooltip:Show() self.shown = true end
function tooltip:Hide() self.shown, self.owner = false, nil end
function tooltip:IsShown() return self.shown == true end
w.env.GameTooltip = tooltip
Check(M.Undo() and M.GetHistoryState().canRedo, "no step to redo")
World.FireScript(strip.redo, "OnEnter")
Check(tooltip:IsShown(), "Redo shows no tooltip")
strip.redo:Click("LeftButton")
w:RunTimers()
Check(not strip.redo:IsEnabled(), "Redo stays on with nothing to redo")
if strip.redo:IsEnabled() or strip.redo:GetMotionScriptsWhileDisabled() then World.FireScript(strip.redo, "OnLeave") end
Check(not tooltip:IsShown(), "the Redo tooltip stays up after the mouse left the disabled button")
-- Reopening the menu preserves both stacks and the session count until reload.
local function Reopen()
    M.frame:Hide()
    w:RunTimers()
    Check(M.Open("party"), "the menu did not open again")
    w:RunTimers()
end
local function Count(want, what)
    local count = M.GetHistoryState().sessionUndoCount
    Check(count == want, what .. ": the strip counts " .. tostring(count) .. " changes, not " .. want)
end
-- From an empty history: that change is the only step.
M.ClearHistory()
Check(M.RunWithHistory("Earlier change", "test:earlier", function() db.gf_party.gradientStrength = 0.55 return true end),
    "the earlier change was not recorded")
Reopen()
Count(1, "after the reopen")
Check(strip.undoAll:IsEnabled() and strip.undo:IsEnabled(), "the reopened menu lost Undo all or Undo")
Check(M.Undo(), "Undo of the earlier session's change refused")
FinishFeedback(strip)
Count(0, "Undo of the earlier change")
Check(strip.undoAll:IsShown() and not strip.undoAll:IsEnabled(), "Undo all must stay in place, disabled, once nothing is left to undo")
Check(M.GetHistoryState().canRedo and strip.redo:IsEnabled(), "Redo is off after the Undo")
Check(strip.nextRedo:IsShown() and strip.nextRedo:GetText() == "Redo: Earlier change" and not strip.divider:IsShown(),
    "the only Redo step lost the empty strip")
Check(strip.label:GetText() ~= "Older changes can only be undone with Undo all",
    "the strip says only Undo all undoes it while Redo does")
-- A Redo survives another close and restores the original count.
Reopen()
Count(0, "after the second reopen")
Check(M.Redo(), "Redo of the earlier session's undone change refused")
w:RunTimers()
Count(1, "Redo after the second reopen")
-- Undo all names what it changes back before it asks and keeps saying what it did until the next change.
M.ClearHistory()
Check(strip.label:GetText() == "No open changes" and strip.undoAll:IsShown() and not strip.undoAll:IsEnabled(),
    "an empty history does not say so")
local targetWidth, fontKey = db.target.width, db.general.fontKey
Check(M.RunWithHistory("Raid", "test:raid", function() db.gf_raid.gradientStrength = 0.11 return true end)
    and M.RunWithHistory("Raid back", "test:raid2", function() db.gf_raid.gradientStrength = 0.12 return true end)
    and M.RunWithHistory("Target", "test:target", function() db.target.width = targetWidth + 9 return true end)
    and M.RunWithHistory("Font", "test:font", function() db.general.fontKey = "UX_TEST" return true end), "no changes to undo")
local petWidth = db.pet.width
Check(M.RunWithHistory("Pet", "test:pet", function() db.pet.width = petWidth + 5 return true end)
    and M.RunWithHistory("Pet back", "test:pet2", function() db.pet.width = petWidth return true end), "no net-zero change")
local asked, showPrompt = nil, M.ShowPrompt
M.ShowPrompt = function(_, spec) asked = spec end
strip.undoAll:Click("LeftButton")
M.ShowPrompt = showPrompt
Check(asked and asked.text:find("Affected: Target, Raid, General\n", 1, true) and asked.text:find("Changes undone: 6.", 1, true),
    "Undo all does not name the areas it changes back: " .. tostring(asked and asked.text))
w:RunTimers()
Check(db.target.width == targetWidth + 9, "Undo all did not wait for the answer")
asked.onAccept()
Check(db.target.width == targetWidth and db.general.fontKey == fontKey, "Undo all kept a change")
w:RunTimers()
M.RefreshHistoryControls()
Check(strip.label:IsShown() and strip.label:GetText() == "Changes undone: 6 (Target, Raid, General)",
    "the strip does not keep saying what Undo all did: " .. tostring(strip.label:GetText()))
Check(M.RunWithHistory("Next", "test:next", function() db.target.width = targetWidth + 1 return true end) and M.Undo(), "no next change")
FinishFeedback(strip)
Check(strip.label:GetText() == "", "the next change did not end the message")
-- The question counts for its profile only: after a switch the answer leaves the changes made since then alone.
do
    local own, switch = w.env.MSUF_ActiveProfile, w.core.PublicGlobals.MSUF_SwitchProfile
    w.env.MSUF_GlobalDB.profiles.Other = w.core.ProfileFields.CopySnapshot(w.env.MSUF_DB)
    Check(M.RunWithHistory("Own", "test:own", function() db.target.width = targetWidth + 3 return true end), "no change to ask about")
    asked = nil
    M.ShowPrompt = function(_, spec) asked = spec end
    strip.undoAll:Click("LeftButton")
    M.ShowPrompt = showPrompt
    Check(asked and switch("Other"), "Undo all did not ask, or the switch was refused")
    local other = w.env.MSUF_DB
    Check(M.RunWithHistory("Other", "test:other", function() other.target.width = targetWidth + 5 return true end), "no change in the other profile")
    asked.onAccept()
    Check(other.target.width == targetWidth + 5, "Undo all took back the changes of a profile it did not ask about")
    Check(switch(own) and w.env.MSUF_DB.target.width == targetWidth + 3, "the asked profile lost its change")
end
print(("history step labels: ok (%s)"):format(client))
