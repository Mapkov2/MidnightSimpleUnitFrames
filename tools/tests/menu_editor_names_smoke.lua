-- menu_editor_names_smoke.lua <repoRoot> <flavor>
--
-- One name per thing in the unit editor, the group editor and Frame Defaults (UX12 C8-18, C8-19, C8-20, C8-21, C8-36):
-- 1. Both editors build their scope tabs with one helper: the full name in sentence case, never a short form ("FT").
-- 2. One table of part names: a part key reads the same in both editors; Frame Defaults names its shared parts from its own list.
-- 3. One table of group titles: every heading of a part's full list comes from it or is a title of the part's blocks, so no
--    heading is a raw catalog id, keeps "&" or "+", or repeats inside one part.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local w = World.Open(root, client, {
    beforeCore = function(fixture) World.InstallNativeUnitInputs(fixture) end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = w.M
local Sections, Shell = M.UnitEditorSections, M.EditorShell
local unit, group = Shell.Module("unitframes").adapter, Shell.Module("groupframes").adapter
local defaults = Shell.Module("framedefaults").adapter

-- 1. Scope tabs.
assert(Sections.ScopeTab("focustarget", "Focus Target").text == "Focus target", "the scope tab helper lost its sentence case")
local FULL = { targettarget = "Target of target", focustarget = "Focus target", pettarget = "Pet target" }
local seen = 0
for _, tabs in ipairs({ unit.ScopeTabs(), group.ScopeTabs() }) do
    for _, tab in ipairs(tabs) do
        assert(tab.compactText == nil, tab.value .. " still has a short tab name: " .. tostring(tab.compactText))
        assert(tab.text == Sections.Sentence(tab.text), "scope tab not in sentence case: " .. tab.text)
        if FULL[tab.value] then
            assert(tab.text == FULL[tab.value], tab.value .. " tab reads " .. tab.text)
            seen = seen + 1
        end
    end
end
assert(seen >= 1, "no target-of-target style tab was checked")

-- 2. Part names.
for key, name in pairs(Sections.PartNames) do
    local part, want = { key = key, label = key }, Sections.Sentence(name)
    assert(unit.PartLabel(part, "player") == want, key .. " reads " .. tostring(unit.PartLabel(part, "player")) .. " in the unit editor")
    assert(group.PartLabel(part) == want, key .. " reads " .. tostring(group.PartLabel(part)) .. " in the group editor")
    assert(not name:find("&", 1, true), "part name with &: " .. name)
end
for key, name in pairs(Sections.DefaultsPartNames) do
    assert(defaults.PartLabel({ key = key, label = key }, "all frames") == Sections.Sentence(name), key .. " lost its Frame Defaults name")
    assert(not name:find("&", 1, true), "Frame Defaults part name with &: " .. name)
end
assert(group.PartLabel({ key = "Absorb (positive)", label = "Absorb (positive)" }) == "Absorbs", "the group absorb part has its own name")

-- 3. Group titles and the headings of every part's full list.
assert(Sections.GroupTitle("look") == "Look" and Sections.GroupTitle("shown") == "Visibility", "the group titles changed")
assert(Sections.GroupTitle("Shake & Fill Direction") == "Shake and fill direction", "a raw catalog id kept its &")
local RAW = {}
for name in ("Appearance|When shown|Size and position|Options|Bar shading gradient|Bar Colors|Empowered Casts|Focus Kick|Frame Outline"
    .. "|Global Font|Highlight Borders|Interrupt Ready|Maximum Health Loss|Name Shortening|Rounded Texture|Slanted Bars|Text Colors"
    .. "|Text Style|Time Text"):gmatch("[^|]+") do RAW[name] = true end
local checked = 0
local function Headings(ui, where)
    w:RunTimers()
    ui.body:SetSize(1250, 540)
    -- Tall enough that every row of a part is painted at once.
    ui.inspectorPanel:SetSize(380, 6000)
    ui:Layout()
    for _, part in ipairs(ui.parts) do
        if ui:SelectPart(part.key, true, nil, "all") and ui.entries then
            World.OpenSections(ui)
            local listed = {}
            for _, entry in ipairs(ui.entries) do
                local heading = entry.heading
                if heading and entry.section then
                    local at = where .. "/" .. part.key .. ": " .. heading
                    assert(not RAW[heading] and not heading:find("&", 1, true) and not heading:find(" + ", 1, true),
                        "raw or unjoined heading " .. at)
                    assert(not listed[heading], "repeated heading " .. at)
                    listed[heading], checked = true, checked + 1
                end
            end
        end
    end
end
assert(M.Open("home") ~= false)
w:RunTimers()
for _, scope in ipairs({ "player", "target" }) do Headings(assert(M.EditorPilot.Open(scope)), scope) end
Headings(assert(M.EditorPilot.Open("all frames")), "all frames")
assert(M.GroupEditor.Open("party"))
Headings(assert(M.cache.gf_editor.editorUI), "party")
assert(checked > 20, "only " .. checked .. " headings checked")
print(("PASS menu_editor_names_smoke %s: scope tabs, part names, %d headings"):format(client, checked))
