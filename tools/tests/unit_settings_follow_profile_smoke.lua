-- A live unit frame shows the active profile's indicators after a profile switch and after Undo, like after a /reload.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local targetOfTarget, targetName, targetNameReads = "Tank", "Boss", 0
local mw = World.Open(root, flavor, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        local exists, name = env.UnitExists, env.UnitName
        env.UnitExists = function(unit) return unit == "targettarget" or exists(unit) end
        env.UnitName = function(unit)
            if unit == "targettarget" then targetNameReads = targetNameReads + 1; return targetOfTarget end
            return unit == "target" and targetName or name(unit)
        end
        env.UnitDetailedThreatSituation = function() return false, 1, 50, 50, 1000 end
        env.UnitThreatPercentageOfLead = nil
        -- A happy hunter pet with 40 of 100 experience.
        local function Happiness() return 3, 1.25, 0 end
        if flavor == "Forever" then env.C_PetInfo = { GetPetHappiness = Happiness }
        else env.C_PetInfo, env.GetPetHappiness = {}, Happiness end
        env.HasPetUI = function() return true, true end
        env.GetPetExperience = function() return 40, 100 end
    end,
    keepFlush = true, clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, core, env = mw.M, mw.core, mw.env
local UF = core.UF
local profiles, first = env.MSUF_GlobalDB.profiles, env.MSUF_ActiveProfile

local INDICATORS = {
    { element = "ThreatIndicator", label = "threat text", unit = "target", key = "showThreatIndicator",
        x = "threatIndicatorOffsetX", field = "threatIndicatorText" },
    { element = "PetHappinessIndicator", label = "pet happiness icon", unit = "pet", key = "showPetHappinessIndicator",
        x = "petHappinessIndicatorOffsetX", field = "petHappinessIndicatorIcon" },
    { element = "PetXPBar", label = "pet experience bar", unit = "pet", key = "showPetXPBar", x = "petXPBarOffsetX", field = "petXPBar" },
}

local function Login()
    UF.Config.Refresh()
    assert(UF.Factory.SpawnAll())
    mw.world:FireEvent("PLAYER_ENTERING_WORLD")
    mw:RunTimers()
end
local function Switch(name)
    assert(env.MSUF_SwitchProfile(name))
    mw:RunTimers()
end
local function Shown(item)
    local region = UF.frames[item.unit][item.field]
    return region ~= nil and region:IsShown()
end
local function Place(item)
    local _, _, _, x = UF.frames[item.unit][item.field]:GetPoint(1)
    return x
end

for _, item in ipairs(INDICATORS) do
    if UF.elements[item.element] then
        local unit, key = item.unit, item.key
        env.MSUF_DB[unit].threatIndicatorBackground = false
        env.MSUF_DB[unit].enabled, env.MSUF_DB[unit][key], env.MSUF_DB[unit][item.x] = true, false, 11
        profiles.Shown = env.CopyTable(env.MSUF_DB)
        profiles.Shown[unit][key], profiles.Shown[unit][item.x] = true, 47
        Login()
        assert(not Shown(item), item.label .. " is drawn although it is off")
        Switch("Shown")
        assert(Shown(item), "the new profile's " .. item.label .. " is missing after the profile switch")
        local place = Place(item)
        profiles[first][unit][key] = true
        Switch(first)
        assert(Place(item) == place - 36, item.label .. " kept the old profile's place")
        env.MSUF_DB[unit][key] = false
        Switch("Shown")
        Switch(first)
        assert(not Shown(item), item.label .. " of the old profile stayed on the frame")
        -- Undo of the menu's own switch
        Switch("Shown")
        M.ClearHistory()
        M.UnitPage.SetBool(unit, key, false, "MSUF2_STATUS_INDICATOR", { preview = true })
        mw:RunTimers()
        assert(env.MSUF_DB[unit][key] == false)
        assert(M.Undo())
        mw:RunTimers()
        assert(env.MSUF_DB[unit][key] == true and Shown(item), "Undo did not bring the " .. item.label .. " back")
        Switch(first)
    end
end

-- The boss number is drawn at login, and its menu switch works on the live frames.
if UF.IsManagedUnit("boss1") then
    local function Numbers()
        local out = {}
        for index = 1, 2 do
            local text = UF.frames["boss" .. index].bossNumberText
            out[index] = text and text:IsShown() and tostring(text:GetText()) or "none"
        end
        return table.concat(out, " ")
    end
    env.MSUF_DB.boss.enabled, env.MSUF_DB.boss.showBossNumberIndicator = true, true
    Login()
    assert(Numbers() == "1 2", "the boss frames do not show their number after login: " .. Numbers())
    local ui = assert(M.EditorPilot.Open("boss"))
    mw:RunTimers()
    local part = assert(ui.partByKey["status:bossNumber"])
    for _, shown in ipairs({ false, true }) do
        assert(M.UnitEditorRows.SetPresence(part.presence or part, ui.scope, shown))
        mw:RunTimers()
        assert(env.MSUF_DB.boss.showBossNumberIndicator == shown)
        assert(Numbers() == (shown and "1 2" or "none none"), "the menu switch did not reach the boss numbers: " .. Numbers())
    end
end

-- The target of the target written behind the target's name belongs to the name line: it goes and comes with "Show Name"
-- and always names the current target of the target.
do
    local function Line()
        local out = {}
        for _, key in ipairs({ "nameText", "totInlineSep", "totInlineText" }) do
            local region = UF.frames.target[key]
            if region and region:IsShown() then out[#out + 1] = tostring(region:GetText()):match("^%s*(.-)%s*$") end
        end
        return table.concat(out, " ")
    end
    local function Expect(name, expected, step)
        targetOfTarget = name
        local frame = UF.frames.target
        if frame.events.UNIT_TARGET then frame:GetScript("OnEvent")(frame, "UNIT_TARGET", "target") end
        mw:RunTimers()
        assert(Line() == expected, ("%s: the target frame shows %q instead of %q"):format(step, Line(), expected))
    end
    local function ShowName(shown)
        M.UnitPage.SetBool("target", "showName", shown, "MSUF2_SHOW_NAME_TEXT", { text = true, preview = true })
        mw:RunTimers()
        assert(env.MSUF_DB.target.showName == shown)
    end
    local db = env.MSUF_DB
    db.target.enabled, db.target.showName = true, true
    db.targettarget.showToTInTargetName, db.targettarget.totInlineSeparator = true, "|"
    profiles.NameOn = env.CopyTable(db)
    Login()
    local targetFrame = UF.frames.target
    targetFrame:Hide()
    targetNameReads = 0
    mw.world:FireEvent("UNIT_NAME_UPDATE", "targettarget")
    mw:RunTimers()
    assert(targetNameReads == 0, "hidden target frame read its target of target")
    targetFrame:Show()
    Expect("Healer", "Boss | Healer", "after login")
    ShowName(false)
    assert(Line() == "", "Show Name off left a piece of the name line: " .. Line())
    targetNameReads = 0
    mw.world:FireEvent("UNIT_NAME_UPDATE", "targettarget")
    mw:RunTimers()
    assert(targetNameReads == 0, "Show Name off left a target-of-target event reader active")
    Expect("Mage", "", "target of the target changed with Show Name off")
    -- A nickname addon, and on Forever the choice of name parts, have every frame read its names again.
    assert(core.API.Nicknames.RegisterProvider("probe", function() end, 1))
    mw:RunTimers()
    assert(Line() == "", "a nickname addon brought back a piece of the hidden name line: " .. Line())
    if flavor == "Forever" then
        M.GlobalFontsParts.Rows.characterNameParts.set("FIRST")
        mw:RunTimers()
        assert(env.MSUF_DB.general.characterNameParts == "FIRST")
        assert(Line() == "", "the character name option brought back a piece of the hidden name line: " .. Line())
    end
    ShowName(true)
    Expect("Rogue", "Boss | Rogue", "Show Name switched on")
    db.target.showName = false
    Login()
    Switch("NameOn")
    Expect("Priest", "Boss | Priest", "switch to a profile that shows the name")
    env.MSUF_DB.targettarget.showToTInTargetName = false
    Login()
    assert(not UF.frames.target:IsElementEnabled("InlineToT"), "the inline name keeps working while its option is off")
end

-- Separate name and inline truncation dots follow their owning name line through a refresh.
do
    local function ShowName(shown)
        M.UnitPage.SetBool("target", "showName", shown, "MSUF2_SHOW_NAME_TEXT", { text = true, preview = true })
        mw:RunTimers()
        assert(env.MSUF_DB.target.showName == shown)
    end
    local db = env.MSUF_DB
    db.target.enabled, db.target.showName = true, true
    db.target.showHP, db.target.showPowerText, db.target.directTextLayout = false, false, false
    db.targettarget.showToTInTargetName, db.targettarget.totInlineSeparator = true, "|"
    db.shortenNames, db.general.shortenNameMaxChars, db.general.shortenNameShowDots = true, 4, true
    targetName, targetOfTarget = "BossLongName", "TankyHealer"
    Login()
    local frame = UF.frames.target
    local nameDots, inlineDots = frame._msufNameDotsFS, frame._msufInlineDotsFS
    assert(nameDots and nameDots:IsShown() and inlineDots and inlineDots:IsShown(),
        "long names did not create both separate truncation dots")
    ShowName(false)
    assert(not nameDots:IsShown() and not inlineDots:IsShown(), "Show Name off left truncation dots visible")
    targetNameReads = 0
    mw.world:FireEvent("UNIT_NAME_UPDATE", "targettarget")
    mw:RunTimers()
    assert(targetNameReads == 0, "hidden name refresh read the target of target")
    assert(core.API.Nicknames.RegisterProvider("hidden-name-probe", function() end, 2))
    mw:RunTimers()
    assert(not nameDots:IsShown() and not inlineDots:IsShown(), "a name refresh brought hidden truncation dots back")
    ShowName(true)
    assert(nameDots:IsShown() and inlineDots:IsShown(), "Show Name on did not restore truncation dots")
end
print("PASS unit frame settings follow profile switch and Undo: " .. flavor)
