-- The Colors page on an untouched profile marks no swatch as modified, and a right-click ("Right-click resets this color to
-- its default.") returns a color to what a new profile shows: the shipped color, or the All frames one a group inherits.
--   lua tools/tests/menu_color_default_marks_smoke.lua <repo root> <Mainline|Vanilla|TBC|Mists|Forever>
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world) MenuWorld.InstallNativeUnitInputs(world) end })
local M, env = mw.M, mw.world.env
local function Check(ok, why) return ok or error(flavor .. ": " .. why, 2) end
local function Settle()
    for _ = 1, 30 do
        if #mw.world.widgets.timers == 0 then break end
        mw:RunTimers(1000)
    end
    M.Theme.StopAllMenuAnimations()
end
assert(mw:Select("opt_colors") ~= false)
Settle()
local page = M.cache.opt_colors
for _, category in ipairs({ "unit", "group", "cast", "auras", "resources" }) do
    M.ColorsSetPainterCategory(category)
    Settle()
    for _, section in pairs(page.sections) do
        local entry = section._msuf2CollapsibleEntry
        if entry and entry.SetOpenImmediate then entry.SetOpenImmediate(true) end
        M.Widgets.EnsureSectionContent(section)
    end
    Settle()
end

local swatches, checked = {}, 0
for id, section in pairs(page.sections) do
    local entry = section._msuf2CollapsibleEntry
    for _, control in ipairs(entry and entry._msuf2DefaultColorControls or {}) do
        swatches[id .. "/" .. control._msuf2ColorLabel], checked = control, checked + 1
    end
end
Check(checked > 80, "the page built only " .. checked .. " swatches")
local marked = {}
for name, control in pairs(swatches) do
    if control._msuf2ColorModified then marked[#marked + 1] = name end
end
table.sort(marked)
Check(#marked == 0, "untouched swatches are marked as modified: " .. table.concat(marked, ", "))

local function Swatch(name) return Check(swatches[name], "missing swatch " .. name) end
local function Shows(control, r, g, b)
    local cr, cg, cb = control._msuf2CommandAction.get()
    return math.abs(cr - r) < .003 and math.abs(cg - g) < .003 and math.abs(cb - b) < .003
end
local function Pick(control, r, g, b)
    control._msuf2OnColorChanged(r, g, b)
    Settle()
end
local function RightClick(control)
    control:GetScript("OnClick")(control, "RightButton")
    Settle()
end

-- Castbar colors. The player's own color is picked only in its Custom mode.
local general = env.MSUF_DB.general
general.playerCastbarOverrideMode = "CUSTOM"
M.RequestRefresh(nil, "test")
Settle()
for _, case in ipairs({
    { "colors_castbar/Non-interruptible cast color", 1, 0, 0 },
    { "colors_castbar/Interrupt color (all castbars)", 1, 1, 0 },
    { "colors_castbar/Custom color", 1, 1, 1 },
}) do
    local control = Swatch(case[1])
    Check(control:IsEnabled(), case[1] .. " is disabled")
    RightClick(control)
    Check(Shows(control, case[2], case[3], case[4]), case[1] .. ": a right-click changed the shipped color")
    Pick(control, .2, .4, .6)
    Check(control._msuf2ColorModified, case[1] .. ": an own color is not marked")
    RightClick(control)
    Check(Shows(control, case[2], case[3], case[4]), case[1] .. ": a right-click did not return to the shipped color")
    Check(not control._msuf2ColorModified, case[1] .. ": still marked after the reset")
end

-- Group Frames > Bar Background follows All frames until it gets its own color.
local background = Swatch("colors_group_frames_background/Background Color")
local tr, tg, tb = background._msuf2CommandAction.get()
Check(tr == 0 and tg == 0 and tb == 0, "the untouched group background does not show the All frames tint")
local function Follows()
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local conf = env.MSUF_DB[key]
        if conf.barBgColorOverride == true or conf.barBgColorMode ~= nil then return false end
    end
    return true
end
RightClick(background)
Check(Follows() and Shows(background, tr, tg, tb), "a right-click gave the untouched group frames an own background")
Pick(background, .2, .4, .6)
Check(not Follows() and background._msuf2ColorModified, "an own group background is not marked")
RightClick(background)
Check(Follows(), "a right-click did not return the group background to All frames")
Check(Shows(background, tr, tg, tb) and not background._msuf2ColorModified, "the group swatch does not show the All frames color")
Check(M.Undo(), "no Undo for the right-click")
Settle()
Check(not Follows() and Shows(background, .2, .4, .6), "Undo did not bring the own group background back")
Check(M.Redo(), "no Redo for the right-click")
Settle()
Check(Follows() and Shows(background, tr, tg, tb), "Redo did not repeat the reset")

-- A group background mode picked in the dropdown is not a color of its own, and it survives the color's reset.
for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do env.MSUF_DB[key].barBgColorMode = "class" end
M.RequestRefresh(nil, "test")
Settle()
Check(not background._msuf2ColorModified, "a picked background mode marks the untouched color")
RightClick(background)
Check(env.MSUF_DB.gf_party.barBgColorMode == "class", "a right-click on the untouched color dropped the picked background mode")
print("menu_color_default_marks_smoke " .. flavor .. ": " .. checked .. " swatches")
