-- menu_text_runtime_slots_smoke.lua <root> <flavor>
-- Short numbers in the Power Text part of the unit and group editors reach the runtime text slots and the editor preview.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local mw = MW.Open(root, flavor, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
        MW.InstallNativeUnitInputs(world)
        world.env.AbbreviateNumbers = function(value)
            return value >= 1000 and "short:" .. value or tostring(value)
        end
        world.env.BreakUpLargeNumbers = function(value)
            return value >= 1000 and "full:" .. value or tostring(value)
        end
    end })
local M, core, db = mw.M, mw.core, mw.env.MSUF_DB
local text = core.UFText
-- Public health can be paired with a restricted absorb. The combined writer must
-- forward the suffix to the font string without testing or caching its value.
if flavor == "Mainline" or flavor == "Forever" then
    local Secrets = assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
    local function RestrictedText() return Secrets.New("string") end
    local env = setmetatable({ issecretvalue = Secrets.IsSecret,
        C_StringUtil = { TruncateWhenZero = RestrictedText, WrapString = RestrictedText } }, { __index = mw.env })
    local isolated = { UFText = setmetatable({ BreakUpLargeNumbers = function(value)
        if Secrets.IsSecret(value) then return RestrictedText() end
        return tostring(value)
    end }, { __index = text }) }
    local folder = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/"
    local path = folder .. "MSUF_UF_Text_Format.lua"
    setfenv(assert(loadfile(folder .. "MSUF_UF_Text_SlotCompile.lua")), env)("MSUF", isolated)
    setfenv(assert(loadfile(path)), env)("MSUF", isolated)
    local slots, writes = {}, 0
    local fs = { SetFormattedText = function(_, _, _, suffix)
        assert(Secrets.IsSecret(suffix), "restricted absorb suffix was lost")
        writes = writes + 1
    end }
    isolated.UFText.AddTextSlot(slots, 1, fs, "CURRENTABSORB", " ", false, false, 0, false)
    local stop = Secrets.Watch(path, { strict = true })
    for i = 1, 2 do
        slots[1].writer(slots[1], 50, 100, nil, false, { healthAbsorb = Secrets.New("number") })
    end
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    assert(writes == 2 and not Secrets.IsSecret(fs._aFmtS), "restricted absorb was cached")
end
local function CheckPowerFormatting(scope, conf, getSpec, legacyShort)
    conf.enabled, conf.powerFullValueShort, conf.hpFullValueShort = true, nil, true
    conf.showPowerText, conf.powerTextLeft, conf.powerTextCenter, conf.powerTextRight = true, "NONE", "CURMAXPERCENT", "NONE"
    local toggle, _, ui = Rows.Show(mw, (scope:gsub("^gf_", "")), scope .. ".powerFullValueShort")
    local frame = { powerTextCenter = mw.env.UIParent:CreateFontString() }
    local function CheckFormatting(short)
        assert(toggle._msuf2CommandAction.get() == short, scope .. " displayed the wrong format setting")
        local spec = getSpec()
        assert(spec.text.shortNumbers == short and spec.text.healthShortNumbers == true, scope .. " power setting did not reach the runtime spec")
        local runtime = text.CompileTextRuntime(frame, spec, spec.text)
        text.UpdateTextSlots(runtime.powerSlots, runtime.powerSlotCount, 12450, 15000, "player", function() return 83 end, true, runtime)
        local prefix = short and "short:" or "full:"
        local output = frame.powerTextCenter:GetText()
        assert(output:find(prefix .. "12450", 1, true) and output:find(prefix .. "15000", 1, true) and output:find("83%", 1, true),
            scope .. " did not format the current and max values while preserving percent: " .. output)
    end
    CheckFormatting(legacyShort)
    toggle:Click("LeftButton")
    mw:RunTimers()
    assert(conf.powerFullValueShort == not legacyShort and conf.hpFullValueShort == true, scope .. " toggle wrote to the wrong field")
    CheckFormatting(not legacyShort)
    conf.powerTextCenter = "PERCENT"
    ui:RefreshSelection()
    mw:RunTimers()
    assert(not toggle:IsEnabled(), scope .. " kept Short numbers enabled for a percent-only text")
end
db.general.useShortNumbers = false
CheckPowerFormatting("player", db.player, function() return core.UF.Config.CompileSpec("player") end, false)
db.general.useShortNumbers = true
CheckPowerFormatting("player", db.player, function() return core.UF.Config.CompileSpec("player") end, true)
assert(db.target.powerFullValueShort == nil, "Player toggle changed the Target setting")
db.general.useShortNumbers = false
core.GF.EnsureDB()
local scopes = { "party", "raid" }
if M.SupportsFrameScope("mythicraid") then scopes[#scopes + 1] = "mythicraid" end
for _, scope in ipairs(scopes) do
    core.GF.InvalidateCompiledSpecs(scope)
    CheckPowerFormatting("gf_" .. scope, core.GF.GetConf(scope), function() return core.GF.GetCompiledSpec(scope) end, true)
end
print("menu_text_runtime_slots_smoke " .. flavor .. ": power formats and runtime writers passed")
