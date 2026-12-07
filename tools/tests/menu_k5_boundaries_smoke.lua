local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local base = root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/"
for _, path in ipairs({ "Pages/MSUF_Menu2_UnitSections.lua", "Model/MSUF_Menu2_Model_UnitSections.lua",
    "Model/MSUF_Menu2_Model_Unit.lua", "Model/MSUF_Menu2_Model_UnitCopy.lua",
    "Preview/MSUF_Menu2_GroupPreview_Render.lua",
    "Model/MSUF_Menu2_Model_UnitVisual_Power.lua",
    "Model/MSUF_Menu2_Model_UnitVisual_Castbar.lua", "Model/MSUF_Menu2_Model_UnitSections_Page.lua",
    "Tools/MSUF_Menu2_Tools_UnitSections_Page.lua", "Model/MSUF_Menu2_Model_UnitSections_Layout.lua",
    "Preview/MSUF_Menu2_GroupPreview_Auras.lua", "Preview/MSUF_Menu2_GroupPreview_Frame.lua", "Preview/MSUF_Menu2_GroupPreview_Spells.lua" }) do
    local file = assert(io.open(base .. path, "rb"))
    local source = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    local _, lines = source:gsub("\n", "")
    assert(lines <= 1200, path .. ": state owners still bundled (" .. lines .. " lines)")
end
print("PASS menu responsibility boundaries")
