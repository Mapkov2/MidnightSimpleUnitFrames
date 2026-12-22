-- Shared aura rounding on live and Forever. Classic uses the game's own cooldown numbers.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local w = World.Open(root, client, {
    keepFlush = true, clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(fixture)
        World.InstallNativeUnitInputs(fixture)
        local env = fixture.env
        env.C_EncodingUtil = codec.New()
        env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel }, { __index = env.Enum })
    end,
})
local A3, M, env = w.core.MSUF_Auras3, w.M, w.env
local function RoundingRow(scope, name)
    local module = scope == "all frames" and "framedefaults" or scope == "party" and "groupframes" or "unitframes"
    local mod = M.EditorShell.Module(module)
    for _, part in ipairs(mod.adapter.Parts(scope)) do
        if part.key == name then
            for index, row in ipairs(part.settings) do
                if row.savedKey == "auras3.shared.roundUpDurationText" then
                    if scope ~= "all frames" then assert(part.settings[index + 1].control:match("%.cooldowndecimalseconds$")) end
                    local ctx = { key = row.page, refreshers = {} }
                    return M.EditorSpecs.Resolve(assert(M.EditorSpecs.Row(row, scope)),
                        { ctx = ctx, setting = row, scope = scope, unit = scope, width = 300 })
                end
            end
        end
    end
end
local home = RoundingRow("all frames", "Cooldown text")
assert(not RoundingRow("all frames", "Auras"), "rounding duplicated in the general aura settings")
local player = RoundingRow("player", "Debuffs")
local party = RoundingRow("party", "Buffs")
-- Edit Mode's sample shows tenths from the saved limit the aura on the frame reads.
do
    local frame, frames = env.CreateFrame("Frame", nil, env.UIParent), A3._runtimeFrames
    local edit, auras = w.core.PublicGlobals.MSUF_EditState, A3.EnsureDB()
    frame:SetSize(250, 40)
    A3._runtimeFrames = { target = frame }
    local active, shown = edit.active, auras.showTarget
    edit.active, auras.showTarget = true, true
    w.core.ExportPublic("MSUF_UnitPreviewActive", true)
    for _, limit in ipairs({ 10, 0, 3 }) do
        for _, kind in ipairs({ "buff", "debuff" }) do
            A3.MenuModel.WriteLaneStyleNumber("target", kind, "cooldownDecimalSeconds", limit, 0, 30)
        end
        A3.BumpRuntimeConfig()
        A3.EditMode.RefreshUnit("target")
        for _, kind in ipairs({ "buff", "debuff" }) do
            local sample = A3.EditMode.groups.target[kind]._msufA3AnimationTextConfig.cooldownDecimalSeconds
            assert(A3.ResolveUnitFrameConfig("target").lanes[kind].cooldownDecimalSeconds == limit and sample == limit,
                kind .. " sample in Edit Mode shows tenths below " .. tostring(sample) .. ", not " .. limit)
        end
    end
    w.core.ExportPublic("MSUF_UnitPreviewActive", false)
    A3.EditMode.HideUnit("target")
    edit.active, auras.showTarget, A3._runtimeFrames = active, shown, frames
end
if client ~= "Mainline" and client ~= "Forever" then
    assert(not home and not player and not party and not A3.RoundUpDurationText)
    print("aura_duration_rounding_smoke " .. client .. " passed")
    return
end
assert(home and player and party and RoundingRow("player", "Custom container 1") and RoundingRow("party", "Spell indicators"))
local specs = M.EditorSpecs
local function Read(d) return specs.Run(d, d.row.get) end
local function Set(d, v) specs.RunWrite(d, d.row.set, v) end
local function Preview(threshold)
    return w.core.PreviewAnimation.BuildAuraState("debuff", 1, {}, { duration = 2, oneShot = true, decimalThreshold = threshold }, .9).text
end

-- Inspect the real cached formatter behind the native button without exporting a test API.
local function Upvalue(fn, key)
    for i = 1, 60 do
        local name, value = debug.getupvalue(fn, i)
        if name == key then return value end
    end
    error(key)
end
local lane = { cooldownDecimalSeconds = 0 }
env.C_StringUtil = { CreateNumericRuleFormatter = function()
    return { AddBreakpoint = function(self, rule) self[rule.threshold] = rule end }
end }
env.Enum.NumericRuleFormatRounding = { Up = 1, Down = 2 }
local prepare = Upvalue(A3.Runtime.ButtonVisuals.PaintSample, "PrepareStage")
local build = Upvalue(prepare.PrepareCooldownText, "BuildAuraDurationStyle")
local function Seconds(inputs)
    return build({ _msufA3NativeVisualInputs = inputs, cooldownDecimalSeconds = 0 }).formatter[0].rounding
end
local rules = build(lane).formatter
assert(rules[0].rounding == 1 and rules[0].min == 1, "whole seconds should round up by default")
for _, threshold in ipairs({ 60, 5401, 129601 }) do
    assert(rules[threshold].rounding == 2 and rules[threshold].components[1].rounding == 2)
end
local decimals = build({ cooldownDecimalSeconds = 3 }).formatter
assert(decimals[0].rounding == 2 and decimals[0].step == .1 and decimals[3].rounding == 1)
assert(Read(home) and Read(player) and Read(party) and Preview(0) == "2" and Preview(3) == "1.1")
-- Open the actual Frame Defaults control and verify one reversible edit.
local ui = assert(M.EditorPilot.Open("all frames", "Cooldown text"))
ui.body:SetSize(940, 600)
ui:Layout()
w:RunTimers()
local key = "menu2.auras3_styling.auras.style.appearance.round-up-duration-text"
assert(ui:Reveal("all frames", "Cooldown text", key))
w:RunTimers()
local toggle = assert(ui.unitEditorWidgets[key])
assert(toggle:IsVisible() and toggle:IsEnabled(), "the global rounding switch is unreachable")
M.ClearHistory()
World.FireScript(toggle, "OnClick", "LeftButton")
w:RunTimers()
assert(not Read(player) and not Read(party) and Preview(0) == "1" and M.GetHistoryState().undoCount == 1)
assert(M.Undo())
w:RunTimers()
assert(Read(home) and Read(player) and Read(party) and Preview(0) == "2")
local first = A3.GetNativeVisualInputs()
Set(player, false)
assert(not Read(home) and not Read(party) and not Read(player))
assert(Preview(0) == "1" and Preview(3) == "1.1")
assert(build(lane).formatter[0].rounding == 2 and Seconds(first) == 1)
local second = A3.GetNativeVisualInputs()
Set(party, true)
assert(Read(home) and Read(player) and Preview(0) == "2")
assert(build(lane).formatter[0].rounding == 1 and Seconds(second) == 2)
Set(home, false)
assert(not Read(player))
assert(M.ResetPageToDefaults("frame_defaults"))
assert(Read(home) and Read(player) and Read(party) and build(lane).formatter[0].rounding == 1)
print("aura_duration_rounding_smoke " .. client .. " passed")
