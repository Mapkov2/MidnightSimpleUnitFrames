local root = assert(arg[1])
local Slice = assert(loadfile(root .. "/.github/scripts/msuf_source_slice.lua"))()
local path = arg[2] or root .. "/MidnightSimpleUnitFrames/Features/Gameplay/MSUF_Feature_GameplayRuntime.lua"
local source = Slice.Read(path)
local helpers = {}
local fn = Slice.Function(source, "function GameplayHelpers.PaintCrosshairGeometry", path)
local env = { GameplayHelpers = helpers, Clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end }
local chunk = assert(loadstring(fn)); setfenv(chunk, env); chunk()
local calls = 0
local function Texture()
    return { SetSize = function(self, w, h) self.w, self.h = w, h; calls = calls + 1 end }
end
for _, sample in ipairs({{40,2,40,2}, {20,1,20,1}, {80,10,80,10}, {999,-1,80,1}}) do
    local frame = { horiz = Texture(), vert = Texture() }
    local before = calls
    helpers.PaintCrosshairGeometry(frame, sample[1], sample[2])
    assert(frame.horiz.w == sample[3] and frame.horiz.h == sample[4] and frame.vert.w == sample[4] and frame.vert.h == sample[3], "geometry differs")
    assert(calls-before == 2, "runtime geometry native-call budget grew")
end
local preview = Slice.Read(root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Public/MSUF_Menu2_Gameplay.lua")
assert(preview:find("MSUF.Gameplay.PaintCrosshairGeometry(preview", 1, true), "preview does not use runtime painter")
assert(source:find("GameplayHelpers.PaintCrosshairGeometry(crosshairFrame, size, thickness)", 1, true), "runtime bypasses shared painter")
assert(not preview:find("size * 0.28", 1, true), "preview retains four-arm geometry")
-- Every value the two sliders offer is drawn as set.
local sizeEnds = { preview:match('"Crosshair size", (%d+), (%d+), %d+ }') }
local thicknessEnds = { preview:match('"Crosshair thickness", (%d+), (%d+), %d+ }') }
for i = 1, 2 do
    local size, thickness = assert(tonumber(sizeEnds[i])), assert(tonumber(thicknessEnds[i]))
    local frame = { horiz = Texture(), vert = Texture() }
    helpers.PaintCrosshairGeometry(frame, size, thickness)
    assert(frame.horiz.w == size and frame.horiz.h == thickness,
        ("the sliders offer %d/%d, the crosshair draws %d/%d"):format(size, thickness, frame.horiz.w, frame.horiz.h))
end
print("crosshair: preview/runtime 2 continuous lines; 2 native geometry calls")

do
    local base, override = 35395, 408385
    local answers, reads = {}, {}
    local rangeAPI = { IsSpellInRange = function(spell)
        reads[#reads + 1] = spell
        return answers[spell]
    end }
    local body = Slice.Function(source, "local function IsUnitInMeleeRange", path)
    local run = assert(loadstring(body .. "\nreturn IsUnitInMeleeRange"))
    setfenv(run, { C_Spell = rangeAPI, GetOverrideSpellID = function() return override end,
        tonumber = tonumber, PlainBool = function(value) if type(value) == "boolean" then return value end end })
    local range = run()
    answers[base], answers[override] = true, false
    assert(range("target", base) == false and #reads == 1, "a base spell cannot override a valid out-of-range result")
    answers[override] = nil
    assert(range("target", base) == true, "unavailable override must fall back to the base spell")
    answers[base] = nil
    assert(range("target", base) == nil, "an invalid range query must remain unknown")
end

-- Tint each line without replacing its texture on range or target changes.
do
    local textures, updates = 0, 0
    local function Line()
        return {
            SetPoint = function() end,
            SetColorTexture = function(self, r, g, b, a)
                assert(not self.white and r == 1 and g == 1 and b == 1 and a == 1, "crosshair base changed")
                textures, self.white = textures + 1, true
            end,
            SetVertexColor = function(self, r, g, b, a)
                assert(self.white and a == 0.9, "crosshair tint requires a white base and fixed opacity")
                updates, self.r, self.g, self.b = updates + 1, r, g, b
            end,
        }
    end
    local function Noop() end
    local frame = { SetSize = Noop, SetFrameStrata = Noop, SetClampedToScreen = Noop, EnableMouse = Noop, Hide = Noop, CreateTexture = Line }
    local valid, inRange, enabled, disabled = true, true, 0, 0
    local settings = { enableCombatCrosshair = true, enableCombatCrosshairMeleeRangeColor = true, spell = 11 }
    local scope = {
        GameplayDefaults = function() return settings end, InstallCombatCrosshairZoomHooks = Noop,
        PixelLayoutRegion = function(region) return region end, CreateFrame = function() return frame end,
        crosshairEventFrame = {}, AnchorCombatCrosshair = Noop, RequestCrosshairRangeRefresh = Noop,
        Clamp = function(v) return v end, GameplayHelpers = { PaintCrosshairGeometry = Noop },
        ResolveCrosshairRangeSpellID = function(g) return g.spell end, NormalizeRGB = function(_, ...) return ... end,
        CrosshairHasValidTarget = function() return valid end, IsUnitInMeleeRange = function() return inRange end,
        SetEnabledMeleeRangeCheck = function(spell) enabled = spell end,
        DisableCrosshairRangeCheck = function() disabled = disabled + 1 frame._msufRangeCheckEnabledSpellID = 0 end,
    }
    local run = assert(loadstring(Slice.Function(source, "local function SyncCrosshairRangeCache", path) .. "\n"
        .. Slice.Function(source, "UpdateCrosshairRangeColor = function", path) .. "\n"
        .. Slice.Function(source, "local function EnsureCombatCrosshair", path) .. "\nreturn EnsureCombatCrosshair"))
    setfenv(run, scope)
    local ensure = run()
    ensure()
    assert(textures == 2 and updates == 2 and enabled == 11 and frame.horiz.g == 1 and frame.vert.g == 1, "initial tint")
    settings.spell, inRange = 22, nil
    ensure()
    assert(enabled == 22 and updates == 2, "spell swap must update range registration only")
    valid = false
    ensure()
    assert(disabled == 1 and updates == 2, "target lost with unchanged tint")
    valid, inRange = true, false
    ensure()
    assert(updates == 4 and frame.horiz.r == 1 and frame.vert.r == 1, "out-of-range transition")
    settings.enableCombatCrosshairMeleeRangeColor = false
    ensure()
    assert(updates == 6 and frame.horiz.g == 1 and frame.vert.g == 1 and textures == 2, "range color disabled")
    settings.enableCombatCrosshairMeleeRangeColor = true
    ensure()
    assert(updates == 8 and frame.horiz.r == 1 and frame.vert.r == 1 and textures == 2, "range color re-enabled")
end

-- A new color reaches the drawn lines with the next apply, once per line, whatever the range state is; no other apply or
-- range event paints again. An apply reads the settings twice (EnsureCombatCrosshair, then ApplyCombatCrosshair).
do
    local writes, spell, inRange = 0, 0, nil
    local function Line()
        return { SetVertexColor = function(self, r, g, b, a)
            assert(a == 0.9)
            writes, self.color = writes + 1, r .. "," .. g .. "," .. b
        end }
    end
    local frame = { horiz = Line(), vert = Line() }
    local env = { crosshairFrame = frame, UpdateCrosshairRangeColor = false,
        ResolveCrosshairRangeSpellID = function() return spell end,
        NormalizeRGB = function(color, r, g, b) if color then return color[1], color[2], color[3] end return r, g, b end,
        CrosshairHasValidTarget = function() return true end, IsUnitInMeleeRange = function() return inRange end,
        SetEnabledMeleeRangeCheck = function() end, DisableCrosshairRangeCheck = function() end }
    local body = Slice.Function(source, "local function SyncCrosshairRangeCache", path) .. "\n"
        .. Slice.Function(source, "UpdateCrosshairRangeColor = function", path) .. "\nreturn SyncCrosshairRangeCache"
    local run = assert(loadstring(body)); setfenv(run, env)
    local Sync, settings = run(), { enableCombatCrosshair = true }
    local function Apply(color, count, what)
        local before = writes
        Sync(settings)
        env.UpdateCrosshairRangeColor()
        Sync(settings)
        env.UpdateCrosshairRangeColor()
        assert(frame.horiz.color == color and frame.vert.color == color, what .. " draws " .. tostring(frame.horiz.color) .. ", not " .. color)
        assert(writes - before == count, what .. " painted " .. (writes - before) .. " times, not " .. count)
    end
    Apply("0,1,0", 2, "the first apply")
    Apply("0,1,0", 0, "an apply without a change")
    settings.crosshairInRangeColor = { 0, 0, 1 }
    Apply("0,0,1", 2, "a new in-range color")
    settings.enableCombatCrosshairMeleeRangeColor, spell, inRange = true, 100, false
    Apply("1,0,0", 2, "a target out of range")
    settings.crosshairOutRangeColor = { 1, 1, 0 }
    Apply("1,1,0", 2, "a new out-of-range color")
    Apply("1,1,0", 0, "a range event without a change")
    settings.crosshairInRangeColor, settings.crosshairOutRangeColor = nil, nil
    Apply("1,0,0", 2, "the color reset")
end


do
    local writes, lastColor = 0, nil
    local function Tex()
        return { SetVertexColor = function(_, r, g, b, a)
            assert(a == 0.9)
            writes = writes + 1
            lastColor = { r, g, b }
        end }
    end
    local frame = { horiz = Tex(), vert = Tex() }
    local settings = { enableCombatCrosshair = true, enableCombatCrosshairMeleeRangeColor = true, crosshairRangeSpellID = 35395 }
    local config = root .. "/MidnightSimpleUnitFrames/Features/Gameplay/MSUF_Feature_GameplayConfig.lua"
    local normalize = Slice.Function(Slice.Read(config), "local function _MSUF_NormalizeRGB", config)
    local sync = Slice.Function(source, "local function SyncCrosshairRangeCache", path)
    local rangeAnswer = false
    local body = Slice.Function(source, "UpdateCrosshairRangeColor = function", path)
    local run = assert(loadstring(normalize .. "\nlocal NormalizeRGB = _MSUF_NormalizeRGB\n" .. sync
        .. "\nlocal UpdateCrosshairRangeColor\n" .. body .. "\nreturn SyncCrosshairRangeCache, UpdateCrosshairRangeColor"))
    setfenv(run, {
        crosshairFrame = frame, type = type, tonumber = tonumber,
        ResolveCrosshairRangeSpellID = function(g) return g.crosshairRangeSpellID end,
        CrosshairHasValidTarget = function() return true end,
        SetEnabledMeleeRangeCheck = function() end,
        DisableCrosshairRangeCheck = function() end,
        IsUnitInMeleeRange = function() return rangeAnswer end,
    })
    local apply, update = run()
    apply(settings)
    update()
    assert(writes == 2 and lastColor[1] == 1 and lastColor[2] == 0, "initial out-of-range paint failed")
    writes = 0
    update()
    assert(writes == 0, "repeated out-of-range refresh repainted unchanged textures (" .. writes .. " writes)")
    settings.crosshairOutRangeColor = { 0, 0, 1 }
    apply(settings)
    update()
    assert(writes == 2 and lastColor[1] == 0 and lastColor[3] == 1, "out-of-range color change did not repaint both lines")
    writes = 0
    settings.crosshairOutRangeColor[3] = 2
    apply(settings)
    update()
    assert(writes == 0, "same normalized RGB repainted the crosshair")
    rangeAnswer = nil
    update()
    assert(writes == 2 and lastColor[1] == 0 and lastColor[2] == 1, "transition from false to nil left crosshair out-of-range")
    writes = 0
    settings.crosshairInRangeColor = { 1, 1, 0 }
    apply(settings)
    update()
    update()
    assert(writes == 2 and lastColor[1] == 1 and lastColor[2] == 1, "new fallback color did not paint exactly once per line")
end

if arg[3] then
    local function PreviewWrites(text, file)
        local writes = 0
        local function Region()
            return { ClearAllPoints = function() writes = writes + 1 end,
                SetPoint = function() writes = writes + 1 end,
                SetSize = function() writes = writes + 1 end,
                SetVertexColor = function() end }
        end
        local g = { crosshairSize = 40, crosshairThickness = 2, enableCombatCrosshair = true }
        local scope = setmetatable({ Gameplay = function() return g end,
            CurrentMeleeSpellID = function() return 0 end, SpellName = function() end,
            floor = math.floor, bars = {Region(), Region(), Region(), Region()},
            preview = { GetWidth = function() return 260 end, GetHeight = function() return 120 end },
            MSUF = { Gameplay = helpers } }, { __index = _G })
        scope.preview.horiz, scope.preview.vert = scope.bars[1], scope.bars[2]
        local body = Slice.Function(text, "local previewRefresh = function", file)
        local run = assert(loadstring(body .. "\nreturn previewRefresh")); setfenv(run, scope)
        run()()
        return writes
    end
    local before = PreviewWrites(Slice.Read(arg[3]), arg[3])
    local after = PreviewWrites(preview, "Gameplay")
    assert(before == 12 and after == 2, "preview geometry write budget changed")
    print("preview geometry writes: " .. before .. " -> " .. after)
end

do
    local class, spec = "WARRIOR", 71
    local db = { gameplay = {} }
    local function SpecID() return spec end
    local function Identity(value) return value end
    local menu = { EnsureDB = function() return db end }
    local ns = { MSUF2 = menu, MSUF_GetPlayerSpecID = SpecID, Translate = Identity, ExportPublic = function() end,
        Optional = function() end, Require = function() return Identity end }
    local scope = setmetatable({ UnitClass = function() return class, class end, GetPlayerSpecID = SpecID,
        MSUF_DB = db }, { __index = _G })
    local support = assert(loadfile(root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_Support.lua"))
    setfenv(support, scope)("Options", ns)
    local resolver = Slice.Function(source, "local function ResolveCrosshairRangeSpellID", path)
    local runtime = setfenv(assert(loadstring(resolver .. "\nreturn ResolveCrosshairRangeSpellID")), scope)()
    local g = db.gameplay
    local function Expect(value)
        assert(menu.GetGameplayMeleeSpellID(g) == value and runtime(g) == value, "wrong fallback spell, expected " .. value)
    end
    local warning
    menu.ShowStatusFeedback = function(message) warning = message end
    scope.C_Spell = { GetSpellInfo = function(text) if text == "Hit" then return { spellID = 100 } end end }
    assert(menu.SetGameplayMeleeSpellID("Hit") == 100)
    assert(menu.SetGameplayMeleeSpellID("|Hspell:100|h[Hit]|h") == 100)
    assert(menu.SetGameplayMeleeSpellID("100") == 100)
    menu.SetGameplayMeleeSpellID("Hitt")
    assert(warning == "Check the spell name or ID." and g.nameplateMeleeSpellID == 100, "a typo cleared the shared spell")
    for _, invalid in ipairs({ "-1", "12.5", "2147483647" }) do
        assert(menu.SetGameplayMeleeSpellID(invalid) == false)
        Expect(100)
    end
    for _, key in ipairs({ "class", "spec" }) do
        g.meleeSpellPerClass, g.meleeSpellPerSpec = key == "class", key == "spec"
        menu.SeedGameplayMeleeSpellScope(key)
        Expect(100)
        assert(menu.SetGameplayMeleeSpellID("200") == 200)
        menu.SetGameplayMeleeSpellID("Hitt")
        Expect(200)
        Expect(200)
        assert(g.nameplateMeleeSpellID == 100, key .. " edit replaced the shared spell")
        class, spec = "MAGE", 62
        Expect(100)
        class, spec = "WARRIOR", 71
    end
    g.meleeSpellPerClass = true
    menu.SetGameplayMeleeSpellID("300")
    Expect(300)
    menu.SetGameplayMeleeSpellID("")
    Expect(200)
    spec = nil
    menu.SetGameplayMeleeSpellID("400")
    Expect(400)
    assert(g.nameplateMeleeSpellIDByClass.WARRIOR == 400 and g.nameplateMeleeSpellID == 100)
    class = nil
    menu.SetGameplayMeleeSpellID("500")
    Expect(500)
    g.meleeSpellPerClass, g.meleeSpellPerSpec = false, false
    Expect(500)
    print("crosshair: class, spec and shared fallback PASS")
end
