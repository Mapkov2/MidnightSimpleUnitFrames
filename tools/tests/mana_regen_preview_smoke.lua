-- The Class resource part's "Mana return pulse" example draws the regeneration indicator on the editor's frame preview.
local root, flavor = assert(arg[1]), arg[2] or "Forever"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, {page="home",beforeOptions=function(world)
    world.env.C_DurationUtil = {CreateDuration=function() return MenuWorld.Stub end}
end})
local M, env = mw.M, mw.env
local bars = env.MSUF_DB.bars
local ui = assert(M.EditorPilot.Open("player", "Class resource"))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
mw:RunTimers()
M.ResourceExtrasPreview.Select("pulse")
local part = assert(ui.partByKey["Class resource"])
local function Control(key)
    for _, row in ipairs(part.settings) do
        if row.savedKey == key then
            assert(ui:Reveal("player", part.key, row), "unreachable " .. key)
            return assert(ui.unitEditorWidgets[row.key], "missing actual control " .. key)
        end
    end
    error("missing actual control " .. key)
end
local box = ui.unitBox
local function Write(key, value) Control(key)._msuf2CommandAction.set(value) end
Write("bars.manaRegenSparkWidth", 5)
Write("bars.manaRegenSparkAlpha", .6)
assert(bars.manaRegenSparkWidth==5 and bars.manaRegenSparkAlpha==.6,"sliders did not persist")
local function Under(frame, parent)
    while frame do if frame == parent then return true end frame=frame:GetParent() end
end
for _, style in ipairs({"spark","bars","spark"}) do
    Write("bars.manaRegenStyle", style)
    assert(bars.manaRegenStyle==style,"style control did not persist")
    box:RequestRefresh("MSUF2_UNIT_EDITOR_EXTRAS")
    mw:RunTimers()
    local found = false
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame.markerReady and frame:IsShown() and Under(frame,box) then
            found=true
            assert(frame.markerStyle==style,"menu preview has another marker style")
            if style=="spark" then
                assert(frame.manaSpark:IsShown() and frame.manaSpark:GetWidth()==5,"menu preview ignores width")
                local _,_,_,alpha=frame.manaGlow:GetVertexColor()
                assert(alpha==.6,"menu preview ignores glow")
            else assert(frame:GetHeight()==2 or frame:GetHeight()==3,"menu preview lost separate strips") end
        end
    end
    assert(found,"menu preview has no mana regeneration indicator")
end
assert(bars.manaRegenStyle=="spark" and bars.manaRegenSparkWidth==5 and bars.manaRegenSparkAlpha==.6)
print("mana_regen_preview_smoke: "..flavor.." styles/width/glow PASS")
