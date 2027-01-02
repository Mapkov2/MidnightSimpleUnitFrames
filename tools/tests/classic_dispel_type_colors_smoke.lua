-- The Colors page's dispel type colours reach the debuffs of the live Classic frames: border and symbol, switched on and off.
--   lua5.1 tools/tests/classic_dispel_type_colors_smoke.lua <repoRoot> <Vanilla|TBC|Mists>
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Vanilla"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local auras, hasTarget = {}, false
for i, name in ipairs({ "Magic", "Curse" }) do
    auras[i] = { auraInstanceID = i, spellId = 900000 + i, name = name, icon = 134400, applications = 0, duration = 0,
        expirationTime = 0, isHarmful = true, isHelpful = false, dispelName = name, isFromPlayerOrPlayerPet = true,
        sourceUnit = "player" }
end
local h = Harness.New(root, flavor, { beforeBoot = function(H)
    MenuWorld.ApplyCoreTocMetadata(H.world)
    MenuWorld.InstallNativeUnitInputs(H.world)
    local env, fire = H.env, H.Event
    env.MAX_BOSS_FRAMES = 5
    env.DebuffTypeColor = { Magic = { r = .2, g = .6, b = 1 }, Curse = { r = .6, g = 0, b = 1 }, none = { r = .8, g = 0, b = 0 } }
    local known = env.UnitExists
    env.UnitExists = function(unit) if unit == "target" then return hasTarget end return known(unit) end
    env.C_UnitAuras = {
        GetAuraSlots = function(unit, filter)
            if unit == "target" and filter:find("HARMFUL", 1, true) then return nil, 1, 2 end
        end,
        GetAuraDataBySlot = function(_, slot) return auras[slot] end,
        GetAuraDataByAuraInstanceID = function(_, id) return auras[id] end,
        GetAuraDataByIndex = function(unit, i, filter)
            if unit == "target" and filter:find("HARMFUL", 1, true) then return auras[i] end
        end,
        IsAuraFilteredOutByInstanceID = function(_, _, filter) return not filter:find("HARMFUL", 1, true) end,
    }
    H.Event = function(self, event, ...)
        if event == "PLAYER_LOGIN" then self.core.Require("MSUF_EnsureDB", "classic_dispel_type_colors_smoke")(true) end
        return fire(self, event, ...)
    end
end })
h:RunTimers()
h:RunDeferred()
local core, env = h.core, h.env
local UF = core.UF
if not UF.GetFrame("target") then assert(UF.Factory.SpawnAll()) h:RunDeferred() end
local mw = MenuWorld.Open(root, flavor, { world = h.world, keepFlush = true, clientScriptBindings = true })
local M = mw.M
-- The live target polls its range, so its timers never run dry: one turn each.
local function Settle() mw:RunTimers() M.ApplyService.Flush() mw:RunTimers() end
local frame = assert(UF.GetFrame("target"))
hasTarget = true
core.MSUF_Auras3.MenuModel.WriteDebuffTypeBorderMode("target", "SYMBOL")
-- A custom debuff row can show the same spell next to the standard row.
local model = core.MSUF_Auras3.MenuModel
for _, index in ipairs({ 1, 4 }) do
    local custom = model.ResetCustomContainer("target", index)
    custom.enabled, custom.auraType, custom.autoBlacklistDebuffs = true, "DEBUFF", false
    custom.placed = custom.placed or {}
    custom.placed.debuffTypeBorderMode = "SYMBOL"
    assert(model.AddCustomContainerSpell("target", index, tostring(auras[1].spellId), true))
end
model.Apply("target", "test")
M.ApplyService.RequestAuras("target", "test")
Settle()
h:Event("PLAYER_TARGET_CHANGED")
Settle()
local function Button(name, kind)
    local lane = assert(frame._msufA3State and frame._msufA3State.lanes[kind or "debuff"], "the target has no " .. (kind or "debuff") .. " lane")
    for i = 1, #lane do
        if lane[i].auraInstanceID == (name == "Magic" and 1 or 2) then return lane[i] end
    end
    error(name .. " is not shown")
end
local function CheckLane(name, r, g, b, tinted, what, kind)
    local button = Button(name, kind)
    local border, symbol = button._msufA3DispelOverlay, button._msufA3DispelTypeSymbol
    assert(border and border:IsShown() and symbol and symbol:IsShown(), what .. ": " .. name .. " has no border or symbol")
    assert(border._msufA3R == r and border._msufA3G == g and border._msufA3B == b,
        ("%s: %s border is %s,%s,%s"):format(what, name, tostring(border._msufA3R), tostring(border._msufA3G), tostring(border._msufA3B)))
    -- The stub keeps the last atlas and the last file side by side, so only the drawn kind is compared.
    assert((symbol._msufA3Tinted == true) == tinted, what .. ": " .. name .. " symbol is tinted wrongly")
    assert(not tinted or tostring(symbol.texture):find("Tintable", 1, true), what .. ": " .. name .. " symbol has no tintable art")
end
local function Check(name, r, g, b, tinted, what)
    CheckLane(name, r, g, b, tinted, what)
    if name == "Magic" then
        CheckLane(name, r, g, b, tinted, what .. " (custom)", "custom1")
        CheckLane(name, r, g, b, tinted, what .. " (dots)", "custom4")
    end
end
Check("Magic", .2, .6, 1, false, "default")
Check("Curse", .6, 0, 1, false, "default")
-- The round previews draw the type they ask for. The stealable marker asks for the client's own colour.
local a3, GF = core.MSUF_Auras3, core.GF
local canvas = env.CreateFrame("Frame", nil, env.UIParent)
local sample = canvas:CreateTexture(nil, "OVERLAY")
local function Drawn(region, r, g, b, what)
    local c = assert(region and region:IsShown() and region.vertexColor, what .. ": nothing drawn")
    assert(c[1] == r and c[2] == g and c[3] == b, ("%s: preview is %s,%s,%s"):format(what, tostring(c[1]), tostring(c[2]), tostring(c[3])))
end
local function CheckPreviews(what, magicR, magicG, magicB, curseR, curseG, curseB)
    for index, color in ipairs({ { magicR, magicG, magicB }, { curseR, curseG, curseB }, { .6, .4, 0 } }) do
        a3.MockAuraPainter.DispelBorder(sample, canvas, 24, "BORDER", "CIRCLE", index)
        Drawn(sample, color[1], color[2], color[3], what .. " (sample " .. index .. ")")
    end
    for _, wanted in ipairs({ "Magic", "Curse", "Unknown", false }) do
        local curse = wanted == "Curse"
        assert(a3.ApplyAuraDispelPreview(sample, canvas, 24, "SYMBOL", "CIRCLE", wanted or nil))
        Drawn(sample, curse and curseR or magicR, curse and curseG or magicG, curse and curseB or magicB, what .. " (" .. tostring(wanted) .. ")")
        assert(a3.ApplyAuraDispelPreview(sample, canvas, 24, "SYMBOL", "CIRCLE", wanted or nil, false))
        Drawn(sample, curse and .6 or .2, curse and 0 or .6, 1, what .. " (stock " .. tostring(wanted) .. ")")
    end
    -- The group painter, with this target's own rows made round.
    local function Round(kind)
        local lane = {}
        for key, value in pairs(frame._msufA3State.lanes.debuff.config) do lane[key] = value end
        lane.kind, lane.iconShape, lane.enabled, lane.max, lane.perRow = kind, "CIRCLE", true, 5, 5
        lane.showAuraBorder, lane.showStealableMarker, lane.stealableStyle = kind == "debuff", kind == "buff", "BORDER"
        return lane
    end
    local resolve, lanes = a3.ResolveAuraPreviewConfig, { buff = Round("buff"), debuff = Round("debuff") }
    a3.ResolveAuraPreviewConfig = function() return { lanes = lanes } end
    assert(GF.PreviewFrameAuras(canvas, "party", 1, { enabled = true }, nil, { default = true }), what .. ": the group preview is empty")
    a3.ResolveAuraPreviewConfig = resolve
    local types, marked = {}, 0
    local stock = { Disease = { .6, .4, 0 }, Poison = { 0, .6, 0 }, Bleed = { .8, .1, .1 } }
    stock.Magic, stock.Curse = { magicR, magicG, magicB }, { curseR, curseG, curseB }
    local icons = 0
    for _, visual in ipairs(canvas._msufGFFrameAuraPreviews) do
        if visual._stealableMarker and visual._stealableMarker:IsShown() then
            marked = marked + 1
            Drawn(visual._stealableMarker, .2, .6, 1, what .. " (stealable)")
        elseif visual:IsShown() and visual._dispelBorder and visual._dispelBorder:IsShown() then
            icons = icons + 1
            -- The third row starts four samples in.
            local name = a3.PreviewDispelTypeForIndex(icons + 4)
            types[name] = true
            Drawn(visual._dispelBorder, stock[name][1], stock[name][2], stock[name][3], what .. " (group " .. name .. ")")
        end
    end
    assert(marked == 1 and icons == 5 and types.Magic and types.Curse, what .. ": the group preview lost a sample")
    assert(not a3.ApplyAuraDispelPreview(sample, canvas, 24, "BORDER", "RECTANGLE", "Curse"), what .. ": the square preview left the stock art")
    assert(not a3.ApplyAuraDispelPreview(sample, canvas, 24, "OFF", "CIRCLE", "Curse"), what .. ": a switched off border was drawn")
end
CheckPreviews("default", .2, .6, 1, .6, 0, 1)
local magic
for _, row in ipairs(M.AdvancedColorsParts.DISPEL_ROWS) do if row.switch.label == "Magic custom" then magic = row end end
magic.switch.set(true)
magic.color.set(1, 0, 1)
Settle()
Check("Magic", 1, 0, 1, true, "own colour")
Check("Curse", .6, 0, 1, false, "own colour for another type")
CheckPreviews("own colour", 1, 0, 1, .6, 0, 1)
-- One compiled frame visual and its Debuff row build the palette once, whatever draws with it.
local compiler, visuals = a3._ClassicCompile, a3.ClassicVisuals
local function CheckPalette(what, custom)
    local resolve, builds = visuals.DispelTypeColors, 0
    visuals.DispelTypeColors = function(...) builds = builds + 1 return resolve(...) end
    local border, on = { dispel = true }, { enabled = true }
    for _, case in ipairs({
        { "all off", {} },
        { "border", { border = border } },
        { "overlay", { dispelOverlay = on } },
        { "border and symbol", { border = border, dispelSymbol = on } },
        { "overlay and symbol", { dispelOverlay = on, dispelSymbol = on } },
        { "border, overlay and symbol", { border = border, dispelOverlay = on, dispelSymbol = on } },
        { "symbol", { dispelSymbol = on } },
    }) do
        local name, spec = what .. ", " .. case[1], case[2]
        local wanted = next(spec) and 1 or 0
        builds = 0
        local visual = compiler.CompileFrameAuraVisual(spec)
        local lane = { kind = "debuff", renderEnabled = true }
        compiler.LaneSchema.DispelTypeBorder(lane, visual and "SYMBOL" or "OFF", visual)
        assert(builds == wanted, ("%s: %d palettes instead of %d"):format(name, builds, wanted))
        assert((visual ~= nil) == (wanted == 1), name .. ": wrong compiled visual")
        if visual then
            local magic, curse = lane.dispelTypeColors.Magic, lane.dispelTypeColors.Curse
            assert(magic[1] == (custom and 1 or .2) and magic[2] == (custom and 0 or .6) and magic[3] == 1
                and curse[1] == .6 and curse[2] == 0 and curse[3] == 1, name .. ": wrong colours")
            local tint = visual.symbol and visual.symbol.tint
            assert((visual.symbol ~= nil) == (spec.dispelSymbol ~= nil), name .. ": wrong symbol")
            assert((tint and tint.Magic) == (custom and spec.dispelSymbol and magic or nil) and not (tint and tint.Curse),
                name .. ": wrong symbol tint")
        end
    end
    -- A group frame's Dispellable corners join in, and resolve their own palette only without a Debuff row.
    for _, drawn in ipairs({ true, false }) do
        builds = 0
        local config = compiler.ResolveGroupFrameConfig({ _msufGFKind = "party", MSUFSpec = {
            scope = "group", auras = { enabled = false }, group = { dispelOverlayEnabled = drawn, dispelSymbol = { enabled = drawn } },
            cornerIndicators = { enabled = true, needsDispel = true, dispelSlots = {}, size = 8, alpha = 1 } } }, "party1")
        local magic = config.dispelCorners.dispelTypeColors.Magic
        assert(builds == 1, ("%s, group corners: %d palettes instead of 1"):format(what, builds))
        assert((config.lanes.debuff ~= nil) == drawn and magic[1] == (custom and 1 or .2) and magic[2] == (custom and 0 or .6),
            what .. ", group corners: wrong colours")
    end
    visuals.DispelTypeColors = resolve
end
CheckPalette("own colour", true)
local symbol = Button("Magic")._msufA3DispelTypeSymbol
local texture, tint, writes = symbol.SetTexture, symbol.SetVertexColor, 0
symbol.SetTexture = function(self, ...) writes = writes + 1 return texture(self, ...) end
symbol.SetVertexColor = function(self, ...) writes = writes + 1 return tint(self, ...) end
for i = 1, 3 do
    auras[1].applications = i
    h:Event("UNIT_AURA", "target", { updatedAuraInstanceIDs = { 1 } })
    Settle()
end
symbol.SetTexture, symbol.SetVertexColor = texture, tint
assert(writes == 0, "changing a stack repainted unchanged dispel art")
magic.color.set(0, 1, 0)
Settle()
Check("Magic", 0, 1, 0, true, "second own colour")
magic.switch.set(false)
Settle()
Check("Magic", .2, .6, 1, false, "switched off")
CheckPreviews("switched off", .2, .6, 1, .6, 0, 1)
CheckPalette("switched off", false)
env.MSUF_DB.general.dispelTypeColorOverrides = { Curse = { r = 0, g = 1, b = 0 } }
CheckPreviews("own curse colour", .2, .6, 1, 0, 1, 0)
-- Damaged values fall back to the client's colour instead of erroring.
env.MSUF_DB.general.dispelTypeColorOverrides = { Magic = { "x" }, Curse = false }
M.ApplyService.RequestAuraFonts("shared", "test")
Settle()
Check("Magic", .2, .6, 1, false, "damaged value")
CheckPreviews("damaged value", .2, .6, 1, .6, 0, 1)
-- Edit Mode keeps its icons: a square debuff shows the client's own art, without the tint of a round one drawn there before.
env.MSUF_DB.general.dispelTypeColorOverrides = { Magic = { 1, 0, 1 } }
core.ExportPublic("MSUF_UnitEditModeActive", true)
core.ExportPublic("MSUF_UnitPreviewActive", true)
env.MSUF_DB.auras3.perUnit.target.layoutShared.maxDebuffs = 4
local function EditBorders(shape)
    model.WriteSharedAppearanceIconShape("debuff", shape)
    a3.BumpRuntimeConfig()
    a3.InvalidateUnitRuntimeConfig("target")
    a3.EditMode.RefreshUnit("target")
    local group = assert(a3.EditMode.groups.target and a3.EditMode.groups.target.debuff, "Edit Mode shows no debuffs")
    local borders = {}
    assert(#group._icons == 4, "Edit Mode shows " .. #group._icons .. " debuffs instead of 4")
    for i, icon in ipairs(group._icons) do borders[i] = icon.DispelBorder end
    return borders
end
local function CheckSquare(borders, what)
    for i, border in ipairs(borders) do
        -- A texture nobody tinted reports no colour here; the client draws it white.
        local r, g, b = border:GetVertexColor()
        assert(border:IsShown() and border.atlas == "ui-debuff-border-magic-icon", what .. ": sample " .. i .. " has no stock border")
        assert((r or 1) == 1 and (g or 1) == 1 and (b or 1) == 1,
            ("%s: square sample %d is tinted %s,%s,%s"):format(what, i, tostring(r), tostring(g), tostring(b)))
    end
end
CheckSquare(EditBorders("RECTANGLE"), "fresh")
local borders = EditBorders("CIRCLE")
Drawn(borders[1], 1, 0, 1, "Edit Mode Magic")
Drawn(borders[4], 0, .6, 0, "Edit Mode Poison")
local poison, tints = borders[4].SetVertexColor, 0
borders[4].SetVertexColor = function(self, ...) tints = tints + 1 return poison(self, ...) end
CheckSquare(EditBorders("RECTANGLE"), "reused")
a3.EditMode.RefreshUnit("target")
assert(tints == 1, "the square border was tinted " .. tints .. " times")
Drawn(EditBorders("CIRCLE")[4], 0, .6, 0, "Edit Mode Poison again")
print("PASS " .. flavor .. ": dispel type colours on live debuffs and round previews")
