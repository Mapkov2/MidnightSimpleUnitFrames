-- Bars materials (gradients, gloss, outline) on the editor's All frames sample: every shared write repaints the dummy at once,
-- through the same compile the live frames use.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MW.Open(root, flavor, { page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true })
local M = mw.M
local function Settle() mw:RunTimers(); M.Theme.StopAllMenuAnimations() end

local db = M.EnsureDB()
local ui = assert(M.EditorPilot.Open("all frames", "Health"))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
Settle()
local sample = assert(ui.sharedSample, "All frames has no sample")
-- The offline frame keeps the default size of a SetAllPoints host: size the host the way the layout sizes the column.
sample.host:SetSize(634, 540)
MW.FireScript(sample.host, "OnSizeChanged", 634, 540)
local frame = sample.unit:Frame()
assert(sample.host:IsVisible() and frame:IsVisible(), "the sample is not on screen")
assert(frame.hpBar and (frame.targetPowerBar or frame.powerBar), "the sample frame lacks its health or power bar")

-- The row of a shared bar control, revealed in its own part the way a click on the list opens it.
local function Row(partKey, savedKey)
    for _, setting in ipairs(assert(ui.partByKey[partKey], "missing part " .. partKey).settings) do
        if setting.savedKey == savedKey then
            assert(ui:Reveal("all frames", partKey, setting), "reveal did not open " .. savedKey)
            Settle()
            return assert(ui.unitEditorWidgets[setting.key], "row not built: " .. savedKey), setting
        end
    end
    error("setting missing: " .. savedKey)
end
local function Flip(partKey, savedKey)
    local widget = Row(partKey, savedKey)
    local before = widget._msuf2CommandAction.get()
    widget:Click("LeftButton")
    Settle()
    assert(widget._msuf2CommandAction.get() == not before, savedKey .. " did not flip through its row")
end

-- Each write repaints at once.
local spec = function() return frame.MSUFSpec end
Flip("Bar gradients", "general.enableGradient")
assert(db.general.enableGradient == true and spec().health.barGradient.enabled == true, "health gradient did not reach the sample")
local grads = frame.hpGradients
assert(grads and grads.right and grads.right:IsShown(), "health gradient was not painted")
Flip("Bar gradients", "general.enablePowerGradient")
assert(spec().power.barGradient.enabled == true, "power gradient did not reach the sample")
Flip("Health", "general.healthGlossEnabled")
assert(spec().health.barGloss.enabled == true and frame.hpGloss and frame.hpGloss.upper:IsShown(), "health gloss was not painted")
Flip("Health", "general.powerGlossEnabled")
assert(spec().power.barGloss.enabled == true and frame.powerGloss and frame.powerGloss.upper:IsShown(), "power gloss was not painted")

-- One write is one repaint; selecting another part is none.
local paints, compile = 0, sample.unit.Compile
function sample.unit:Compile()
    paints = paints + 1
    return compile(self)
end
Flip("Bar gradients", "general.enableGradient")
assert(paints > 0 and spec().health.barGradient.enabled == false, "turning the gradient off did not repaint the sample")
paints = 0
assert(ui:SelectPart("Power")); Settle()
assert(ui:SelectPart("Health")); Settle()
assert(paints == 0, "selecting parts repainted the static sample")
sample.unit.Compile = nil

-- The shared outline: class colour, then the placement toggle that only a true outline texture unlocks.
local classOutline = Row("Outline and borders", "bars.barOutlineClassColor")
assert(classOutline._msuf2CommandAction.get() == false, "class outline must default off")
Flip("Outline and borders", "bars.barOutlineClassColor")
assert(db.bars.barOutlineClassColor == true and spec().border.classColor == true, "the shared toggle did not repaint the sample")
assert(mw.core.GF.GetCompiledSpec("party", {}, "player").border.classColor == true, "party did not inherit the shared class outline")
Flip("Outline and borders", "bars.barOutlineClassColor")
assert(spec().border.classColor == false, "turning the class outline off did not repaint the sample")

local function Style(value)
    local widget = Row("Outline and borders", "bars.barOutlineTexture")
    widget._msuf2OnValueChanged(value)
    Settle()
end
local function Inside() return (Row("Outline and borders", "bars.barOutlineInside")) end
assert(not Inside():IsEnabled() and db.bars.barOutlineInside ~= true, "solid outline shows an active placement toggle")
Style("BORDER:DIALOG")
assert(Inside():IsEnabled(), "true outline did not unlock the placement toggle")
Inside():Click("LeftButton")
Settle()
assert(db.bars.barOutlineInside == true and spec().border.textureInside == true,
    "placement toggle did not write the shared value and repaint the sample")
Style("")
assert(not Inside():IsEnabled() and db.bars.barOutlineInside == true and not spec().border.textureInside,
    "solid outline failed to suspend the stored textured placement")
Style("BORDER:DIALOG")
assert(Inside():IsEnabled() and spec().border.textureInside == true, "switching back to a true outline discarded the stored placement")

local thickness = Row("Outline and borders", "bars.barOutlineThickness")
local width = db.bars.barOutlineThickness == 4 and 5 or 4
thickness:SetValue(width)
MW.FireScript(thickness, "OnValueChanged", width)
Settle()
assert(db.bars.barOutlineThickness == width and spec().border.thickness == width, "the outline thickness did not repaint the sample")
print("bars_material_preview_smoke: ok " .. flavor)
