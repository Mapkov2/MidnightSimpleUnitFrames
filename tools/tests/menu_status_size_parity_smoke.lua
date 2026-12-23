-- An unsized status icon or state text has the size its menu row and Reset selected show, whatever the name font is.
-- Only the name-like texts and the state texts follow the name. Reset selected gives every indicator back what a new profile has.
-- Usage: lua menu_status_size_parity_smoke.lua <repoRoot> <flavor>
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
-- With the client's decoder the fresh profile is the shipped one.
local mw = World.Open(root, flavor, { page = "home", beforeCore = function(world)
    World.InstallNativeUnitInputs(world)
    local env = world.env
    env.C_EncodingUtil = Codec.New()
    env.Enum = setmetatable({ CompressionMethod = Codec.CompressionMethod, CompressionLevel = Codec.CompressionLevel }, { __index = env.Enum })
end })
local core, UP, UF = mw.core, mw.M.UnitPage, mw.core.UF
local ENTRY = { raidmarker = "raidMarker", raceText = "race", raidgroupname = "raidGroup", eliteicon = "elite", statusCombat = "combat",
    statusResting = "resting", statusIncomingRes = "incomingRes", statusPvp = "pvp", statusPetHappiness = "petHappiness",
    statusPetXP = "petXP", statusThreat = "threat" }
-- Entry -> the region the frame lays out with it.
local REGION = { leader = "leaderIcon", raidMarker = "raidTargetIcon", combat = "combatStateIndicatorIcon", elite = "eliteIcon" }
local TEXTS = { statusText = "dead", statusGhostText = "ghost", statusAFKText = "afk", statusDNDText = "dnd" }

local frame = mw.env.CreateFrame("Button", "MSUF_target", mw.env.UIParent)
frame.MSUFUnitKey = "target"
UF.AttachFrame(frame, { scope = "single" })
UF.frames.target = frame

local checked, regions = 0, 0
local function Check(unit, spec, stage)
    UF.Config.Refresh()
    local compiled = UF.Config.CompileSpec((unit == "boss" or unit == "arena") and unit .. "1" or unit, {})
    local label = ("%s %s %s, %s: "):format(flavor, unit, spec.value, stage)
    local state = TEXTS[spec.value]
    local entry = state and compiled.status.statusText[state] or compiled.status[ENTRY[spec.value] or spec.value]
    if not entry then return end
    if state then
        local want = UP.GetConf(unit)[spec.size] or compiled.nameFontSize + 2
        assert(entry.size == want, label .. "state text " .. entry.size .. ", not " .. want)
    end
    local menu = UP.ReadStatusSize(unit, spec)
    assert(entry.size == menu, label .. "menu " .. menu .. ", frame " .. entry.size)
    checked = checked + 1
    local field = unit == "target" and entry.enabled and REGION[ENTRY[spec.value] or spec.value]
    if field then
        UF.ApplySpec(frame, UF.Config.GetSpec(unit), "MSUF_APPLY", true)
        assert(frame[field]:GetWidth() == menu, label .. "menu " .. menu .. ", on the frame " .. frame[field]:GetWidth())
        regions = regions + 1
    end
end
-- Reset selected on an indicator with settings of its own: the frame saves what a new profile saves for it.
local OPTIONS = { level = { "levelIndicatorDifficultyColor", "levelIndicatorForeverBadge" }, raidgroupname = { "raidGroupNameStyle" },
    statusThreat = { "threatIndicatorColorCurve", "threatIndicatorBackground" } }
local function Reset(unit, spec, conf, new)
    local keys = { unpack(OPTIONS[spec.value] or {}) }
    for _, field in ipairs({ "x", "y", "anchor", "layer", "size", "symbol", "iconStyle", "customIcon", "width" }) do
        keys[#keys + 1] = spec[field]
    end
    for _, channel in ipairs({ "R", "G", "B" }) do keys[#keys + 1] = spec.colorPrefix and spec.colorPrefix .. "Color" .. channel end
    for _, key in ipairs(keys) do conf[key] = "own" end
    UP.ClearStatusSettings(unit, spec)
    for _, key in ipairs(keys) do
        assert(conf[key] == new[key], ("%s %s: Reset selected of %s saves %s = %s, a new profile has %s")
            :format(flavor, unit, spec.value, key, tostring(conf[key]), tostring(new[key])))
    end
end
for _, unit in ipairs({ "player", "target", "targettarget", "focustarget", "focus", "pet", "pettarget", "boss", "arena" }) do
    if core.Client.SupportsUnit(unit) then
        local conf = UP.GetConf(unit)
        local new = mw.M.DeepCopy(conf)
        for _, spec in ipairs(UP.STATUS_CONTROLS) do
            if not spec.allowed or spec.allowed(unit) then
                local name = conf.nameFontSize
                Check(unit, spec, "factory")
                Reset(unit, spec, conf, new)
                Check(unit, spec, "after Reset selected")
                conf[spec.size] = nil
                Check(unit, spec, "without a size")
                conf.nameFontSize = 21
                Check(unit, spec, "name font 21")
                conf[spec.size] = 29
                Check(unit, spec, "size 29")
                conf[spec.size], conf.nameFontSize = nil, name
            end
        end
    end
end
local happiness = UF.Config.CompileSpec("pet", {}).status.petHappiness
assert(core.Client.SupportsPetHappiness ~= true or happiness.size == 24, "pet happiness is not at its own size")
assert(regions == 20, "laid out " .. regions .. " icons")
print("menu_status_size_parity_smoke " .. flavor .. ": " .. checked .. " sizes ok")
