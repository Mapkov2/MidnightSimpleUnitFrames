-- The Colors page on an untouched profile marks no swatch as modified, and a right-click ("Right-click resets this color to
-- its default.") returns a color to what a new profile shows: the shipped color, or the one it follows until it is set.
--   lua tools/tests/menu_color_default_marks_smoke.lua <repo root> <Mainline|Vanilla|TBC|Mists|Forever>
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        local client = world.env
        client.C_ClassColor = { GetClassColor = function(token)
            if token == "MAGE" then return { GetRGB = function() return .25, .78, .92 end } end
        end }
        -- A living pet, friendly to its owner.
        for name, fact in pairs({ UnitExists = true, UnitIsPlayer = false, UnitIsConnected = true, UnitIsDeadOrGhost = false,
            UnitReaction = 5 }) do
            local other = client[name]
            client[name] = function(unit, ...) if unit == "pet" then return fact end return other(unit, ...) end
        end
    end })
local M, env, core = mw.M, mw.world.env, mw.core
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

-- A color that follows another one until it is set: no mark while it follows, and a right-click makes it follow again.
for _, case in ipairs({
    { "colors_castbar/Castbar text color", "colors_font/Default font color" },
    { "colors_auras/Safe", "colors_font/Default font color" },
    { "colors_group_frames/Low", "colors_appearance/Low" },
    { "colors_group_frames/Mid", "colors_appearance/Mid" },
    { "colors_group_frames/High", "colors_appearance/High" },
    { "colors_group_frames_background/Background Color", "colors_background/Bar background tint" },
}) do
    local follower, source = Swatch(case[1]), Swatch(case[2])
    local r, g, b = source._msuf2CommandAction.get()
    local function FollowsAt(cr, cg, cb, when)
        Pick(source, cr, cg, cb)
        M.RequestRefresh(nil, "test")
        Settle()
        Check(Shows(source, cr, cg, cb), case[2] .. " did not take the picked color")
        Check(Shows(follower, cr, cg, cb), case[1] .. " does not follow " .. case[2] .. " " .. when)
        Check(not follower._msuf2ColorModified, case[1] .. " only follows " .. case[2] .. " but is marked as modified " .. when)
    end
    FollowsAt(.3, .1, .5, "before it is set")
    RightClick(follower)
    FollowsAt(.5, .1, .3, "after a right-click on the untouched color")
    Pick(follower, .2, .4, .6)
    Check(Shows(follower, .2, .4, .6) and follower._msuf2ColorModified, case[1] .. ": an own color is not marked")
    RightClick(follower)
    Check(not follower._msuf2ColorModified, case[1] .. ": still marked after the reset")
    Check(M.Undo(), case[1] .. ": no Undo for the right-click")
    Settle()
    Check(Shows(follower, .2, .4, .6), case[1] .. ": Undo did not bring the own color back")
    RightClick(follower)
    FollowsAt(r, g, b, "after its own color was reset")
end

-- Two swatches cannot show what their unset color follows: a cast's target name takes the target's class color, the pet's
-- health bar the friendly NPC color. What the runtime paints tells an own color from none.
local targetName = { SetTextColor = function(self, ...) self.painted = ("%.2f, %.2f, %.2f"):format(...) end }
local function TargetName()
    core.Castbars.Driver.ApplyCastTargetTextColor({ unit = "target", castTargetText = targetName }, "MAGE")
    return targetName.painted
end
local function PetBar()
    local pet = { MSUFSpec = core.UF.Config.GetSpec("pet"), unit = "pet", MSUFUnitKey = "pet" }
    return ("%.2f, %.2f, %.2f"):format(core.UFBarTextCommon.HealthColor(pet, "pet", 100, 100))
end
for _, case in ipairs({
    { "colors_castbar/Cast Target Name Color", TargetName, "0.25, 0.78, 0.92", "a cast's target name (class color)" },
    { "colors_unit/Pet Frame Color", PetBar, "0.00, 1.00, 0.00", "the pet's health bar (friendly NPC color)" },
}) do
    local control, Painted, followed, what = Swatch(case[1]), case[2], case[3], case[4]
    local function Paints(expected, when)
        local painted = Painted()
        Check(painted == expected, case[1] .. ": " .. when .. " " .. what .. " is painted " .. painted .. " instead of " .. expected)
    end
    Paints(followed, "untouched,")
    RightClick(control)
    Paints(followed, "after a right-click on the untouched color")
    Pick(control, .2, .4, .6)
    Paints("0.20, 0.40, 0.60", "with an own color")
    RightClick(control)
    Paints(followed, "after its own color was reset with a right-click")
    Check(not control._msuf2ColorModified, case[1] .. ": still marked after the reset")
    Check(M.Undo(), case[1] .. ": no Undo for the right-click")
    Settle()
    Paints("0.20, 0.40, 0.60", "after Undo")
    Check(M.Redo(), case[1] .. ": no Redo for the right-click")
    Settle()
    Paints(followed, "after Redo")
end

-- Group Frames > Bar Background keeps no color of its own in any of the three groups.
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
