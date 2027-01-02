-- Independent Forever Swing Timer module settings.
local _, MSUF = ...
if not MSUF.Client.IsForever then return end
local M = MSUF.MSUF2
local W, AP, T = M.Widgets, M.AdvancedPage, M.Theme
local Swing = MSUF.SwingTimer
local Schema = M.ControlSchema
local HANDS = { "main", "off", "ranged" }
local LABELS = { main = "Main hand", off = "Off hand", ranged = "Ranged" }
local COLORS = {
    { "color", "Bar color" }, { "backgroundColor", "Background color" },
    { "borderColor", "Border color" }, { "textColor", "Text color" },
    { "reachColor", "Out-of-range color" }, { "nextSwingColor", "Next-swing cue color" },
}
local function Meta(path, key, classification)
    return AP.ControlMeta("swingtimers", "swing", path, classification or "setting", {
        pageKey = "swingtimers", settingKey = key,
    })
end
local function TextureItems(followText)
    -- The shared list is handed out as it is: the items that take their path as value are copies.
    local items = {}
    for i, item in ipairs(M.StatusBarTextureItems(followText)) do
        if item.texture then
            local copy = {}
            for key, value in pairs(item) do copy[key] = value end
            copy.value, item = item.texture, copy
        end
        items[i] = item
    end
    return items
end
local SPECS = {
    { key = "visibility", kind = "dropdown", labelKey = "Visibility",
        values = function() return M.ValueTextList("always", "Always", "combat", "In combat") end },
    { key = "display", kind = "dropdown", labelKey = "Display mode",
        values = function() return M.ValueTextList("bar", "Bar and time", "text", "Only the number") end },
    { key = "width", kind = "slider", labelKey = "Width", range = { 4, 1200, 1 } },
    { key = "height", kind = "slider", labelKey = "Height", range = { 4, 400, 1 } },
    { key = "scale", kind = "slider", labelKey = "Scale (%)", range = { 50, 200, 1 } },
    { key = "opacity", kind = "slider", labelKey = "Opacity (%)", range = { 0, 100, 1 } },
    { key = "x", kind = "slider", labelKey = "X", range = { -2000, 2000, 1 } },
    { key = "y", kind = "slider", labelKey = "Y", range = { -1200, 1200, 1 } },
    { key = "texture", kind = "dropdown", labelKey = "Bar texture", values = function() return TextureItems() end },
    { key = "backgroundTexture", kind = "dropdown", labelKey = "Background texture",
        values = function() return TextureItems("Same as foreground texture") end },
    { key = "backgroundOpacity", kind = "slider", labelKey = "Background opacity", range = { 0, 100, 1 } },
    { key = "borderSize", kind = "slider", labelKey = "Border thickness", range = { 0, 8, 1 } },
    { key = "fill", kind = "dropdown", labelKey = "Timer progression",
        values = function() return M.ValueTextList("elapsed", "Fill up", "remaining", "Drain") end },
    { key = "direction", kind = "dropdown", labelKey = "Fill direction", values = function() return M.ValueTextList(
            "RIGHT", "Horizontal (left -> right)", "LEFT", "Horizontal (right -> left)",
            "UP", "Vertical (bottom -> top)", "DOWN", "Vertical (top -> bottom)") end },
    { key = "title", kind = "toggle", labelKey = "Show bar title" },
    { key = "time", kind = "toggle", labelKey = "Show remaining time" },
    { key = "font", kind = "dropdown", labelKey = "Timer font", values = function() return M.GlobalPage.FontValues(true) end },
    { key = "fontSize", kind = "slider", labelKey = "Font size", range = { 6, 72, 1 } },
    { key = "outline", kind = "dropdown", labelKey = "Font outline" },
    { key = "rendering", kind = "dropdown", labelKey = "Rendering", values = function() return M.GlobalFontsParts.Rows.rendering.values end },
    { key = "shadow", kind = "toggle", labelKey = "Text shadow" },
    { key = "shadowOpacity", kind = "dropdown", labelKey = "Shadow opacity (%)",
        values = function() return M.EditorSpecs.CastbarTextChoices("ShadowOpacity", false) end },
    { key = "shadowDistance", kind = "dropdown", labelKey = "Shadow distance",
        values = function() return M.GlobalFontsParts.Rows.shadowDistance.values end },
    { key = "textAlign", kind = "dropdown", labelKey = "Timer text alignment", values = function() return M.ValueTextList(
            "AUTO", "Automatic", "LEFT", "Left", "CENTER", "Center", "RIGHT", "Right") end },
    { key = "textX", kind = "slider", labelKey = "Timer text X", range = { -300, 300, 1 } },
    { key = "textY", kind = "slider", labelKey = "Timer text Y", range = { -200, 200, 1 } },
    { key = "reachCheck", kind = "toggle", labelKey = "Grey out while the target is out of range" },
    { key = "reachOpacity", kind = "slider", labelKey = "Out-of-range opacity (%)", range = { 0, 100, 1 } },
}
local COPY_CATEGORIES = {
    { key = "layout", label = "Size", fields = { "width", "height", "scale" } },
    { key = "appearance", label = "Appearance", fields = {
        "opacity", "texture", "backgroundTexture", "backgroundOpacity", "borderSize", "fill", "direction",
        "color", "backgroundColor", "borderColor" } },
    { key = "text", label = "Text", fields = {
        "title", "time", "font", "fontSize", "outline", "rendering", "shadow", "shadowOpacity", "shadowDistance",
        "textAlign", "textX", "textY", "textColor" } },
    { key = "behavior", label = "Behavior", fields = { "visibility", "display", "reachCheck", "reachOpacity", "reachColor" } },
}

local T, Specs, Homes = M.Theme, M.EditorSpecs, M.UnitEditorHomes
local adapter = { BuildRow = M.UnitEditorRows.BuildRow }
local tabs, parts, homes, fields = {}, {}, {}, {}
-- What a switch or "My colors" brings back, per profile and hand, for this session.
local remembered = setmetatable({}, { __mode = "k" })
local function Remembered(kind, hand)
    local profile = M.EnsureDB().swingTimers
    local slot = remembered[profile] or { sizes = {}, colors = {} }
    remembered[profile] = slot
    local hands = slot[kind]
    hands[hand] = hands[hand] or {}
    return hands[hand]
end
local options = {}
for _, spec in ipairs(SPECS) do options[spec.key] = spec end
for _, color in ipairs(COLORS) do options[color[1]] = { key = color[1], kind = "color", labelKey = color[2] } end
for i, hand in ipairs(HANDS) do tabs[i] = { value = hand, text = LABELS[hand] } end

local function Active()
    local entry = M.activeKey == "swingtimers" and M.cache.swingtimers
    return entry and entry.editorUI
end
local function Paint(hand, key, value)
    local ui = Active()
    if not ui or ui.scope ~= hand then return end
    local preview = ui.preview
    if key == "reachOpacity" or key == "reachColor" or key == "reachCheck" then
        preview.SetRangePreview(hand, value ~= false)
    elseif key:find("^nextSwing") then
        preview.ShowScene("Next swing", key:match("(%d+)$"))
    else preview.Paint() end
end

-- Palette identity is derived from all three saved colors. Keep the last custom triple for this profile in this session.
local function RGB(hex) return { T.MenuAccentHexToRGB(hex) } end
local function Palette(name, fill, back)
    return { text = name, value = name, color = RGB(fill), backgroundColor = RGB(back), borderColor = RGB("000000") }
end
local palettes = {
    Palette("Midnight Dark", "b9ab86", "151719"), Palette("Midnight Blue", "57c7df", "0a1522"),
    Palette("MSUF Forever", "d8b66a", "14181b"), Palette("Clean Modern", "e6ecf2", "101010"),
    Palette("Class Style", "c69b6d", "101010"), { text = "My colors", value = "My colors" },
}
local function Colors(hand)
    local cfg = M.EnsureDB().swingTimers[hand]
    local mine = Remembered("colors", hand)
    local _, class = UnitClass("player")
    local classColor = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if classColor and classColor.r then
        local c = palettes[5].color
        c[1], c[2], c[3] = classColor.r, classColor.g, classColor.b
    end
    for i = 1, 5 do
        local choice = palettes[i]
        if MSUF.ProfileFields.Equal(cfg.color, choice.color) and MSUF.ProfileFields.Equal(cfg.backgroundColor, choice.backgroundColor)
            and MSUF.ProfileFields.Equal(cfg.borderColor, choice.borderColor) then
            return choice.value, mine
        end
    end
    -- A replay may update the saved color tables in place.
    for i = 1, 3 do
        local key = COLORS[i][1]
        if not MSUF.ProfileFields.Equal(mine[key], cfg[key]) then mine[key] = MSUF.ProfileFields.Copy(cfg[key]) end
    end
    return "My colors", mine
end
local function ChooseColors(hand, value)
    local _, mine = Colors(hand)
    for _, choice in ipairs(palettes) do
        if choice.value == value then
            -- "My colors" with nothing remembered are the colors in use, as its tile shows them.
            if not choice.color and not mine.color then return end
            local source = choice.color and choice or mine
            for i = 1, 3 do
                local key = COLORS[i][1]
                Swing.Store(hand, key, source[key] or Swing.Default(hand, key))
            end
            Swing.Apply()
            Paint(hand, "color")
            return
        end
    end
end
local function PaintTile(tile, value, hand)
    local style = value == "bar" or value == "text"
    if not tile.sample then
        if value ~= "text" then
            local bar = CreateFrame("StatusBar", nil, tile, "BackdropTemplate")
            bar:SetPoint("TOPLEFT", tile, "TOPLEFT", 8, -9)
            bar:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -8, -9)
            bar:SetHeight(15)
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0.65)
            bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
            tile.sample = bar
        end
        if style and not tile.number then
            local text = T.Font(tile.sample or tile, value == "text" and "GameFontNormalLarge" or "GameFontHighlightSmall", "1.2", T.colors.text)
            text:SetPoint("TOP", tile, "TOP", 0, -10)
            tile.number = text
        end
    end
    if not tile.sample then return end
    local cfg = M.EnsureDB().swingTimers[hand]
    if not style then
        for _, palette in ipairs(palettes) do
            local mine = palette.value == value and not palette.color and Remembered("colors", hand)
            if palette.value == value then cfg = palette.color and palette or mine.color and mine or cfg end
        end
    end
    local bar = tile.sample
    bar:SetStatusBarTexture(Swing.ResolveTexture(Swing.Get(hand, "texture"), "Interface\\TargetingFrame\\UI-StatusBar"))
    bar:SetStatusBarColor(unpack(cfg.color or Swing.Default(hand, "color")))
    bar:SetBackdropColor(unpack(cfg.backgroundColor or Swing.Default(hand, "backgroundColor")))
    bar:SetBackdropBorderColor(unpack(cfg.borderColor or Swing.Default(hand, "borderColor")))
end

local function Resolve(env)
    local setting, hand = env.setting, env.scope
    local key, kind = setting.field, setting.kind
    local spec = setting.spec
    local args = { setting.label }
    if spec.range then args = { setting.label, unpack(spec.range) }
    elseif spec.values then args[2] = spec.values end
    local row = { kind, key, nil, args, scope = hand, domain = "swing", meta = setting.meta }
    if key == "module" then
        local ctx = env.ctx
        row.domain = "swingModule"
        row.get = Swing.GetEnabled
        row.write = { call = Swing.SetEnabled, valueOnly = true, after = function()
            local current = Active()
            if current and current.ctx.key == ctx.key then M.Refresh(current.ctx) end
        end } --[[schema setter: H4.SwingTimers.1]]
    elseif key == "palette" then
        row.get = function() return (Colors(hand)) end
        row.set = function(value) ChooseColors(hand, value) end
        row.setting = { keys = { "swingTimers." .. hand .. ".color", "swingTimers." .. hand .. ".backgroundColor", "swingTimers." .. hand .. ".borderColor" } }
        row.customSetReason = "One color choice applies the three colors of this bar together."
    elseif setting.derived then
        local field = setting.derived
        row.get = function()
            local current = Swing.Get(hand, field)
            if current > 0 then Remembered("sizes", hand)[field] = current end
            return current > 0
        end
        row.setting = "swingTimers." .. hand .. "." .. field
        row.set = function(on)
            Swing.Set(hand, field, on and (Remembered("sizes", hand)[field] or Swing.Default(hand, field)) or 0)
            Paint(hand, field)
        end
        row.customSetReason = "A switch restores the previous nonzero value or the hand default."
    else
        row[3] = Swing.Default(hand, key)
        row.get = function()
            local value = Swing.Get(hand, key)
            if (key == "texture" or key == "backgroundTexture") and value ~= "" then
                return Swing.ResolveTexture(value, "Interface\\TargetingFrame\\UI-StatusBar")
            end
            if kind == "color" then return unpack(value) end
            return value
        end
        local function After(value)
            if (key == "backgroundOpacity" or key == "borderSize") and value and value > 0 then Remembered("sizes", hand)[key] = value end
            Paint(hand, key, value)
        end
        if kind == "color" then
            row.write = { call = Swing.Set, parent = true, convert = function(r, g, b) return { r, g, b } end, after = After }
        else
            local ui = { Paint = After }
            row.write = { call = Swing.Set, parent = true, after = ui.Paint } --[[schema setter: SwingTimers.1]]
            if kind == "textinput" then row.commitOnBlur, row.write.fallback = true, "" end
        end
    end
    local enabled
    if key == "outline" then
        row.get, args[2] = Specs.CastbarOutlineField(row.get, function() return Swing.Get(hand, "rendering") == "SLUG" end, false)
    elseif key == "shadowOpacity" or key == "shadowDistance" then
        enabled = function() return Swing.Get(hand, "rendering") ~= "SLUG" and Swing.Get(hand, "shadow") end
    end
    local decl = { row = row, kind = kind, outsideFrame = true, enabled = enabled, dependents = kind ~= "slider" or key == "backgroundOpacity"
        or key == "borderSize" or key == "opacity", switch = kind == "toggle", tip = spec.tip }
    if key ~= "shadow" and key ~= "outline" then return decl end
    return Specs.BindTextChoice(decl, key == "shadow" and "Shadow" or "Outline",
        function() return Swing.ResolveTextStyle(hand) end, function(mode) return Swing.Store(hand, "rendering", mode) end, true)
end

local module
local function BuildParts(hand)
    local list, lookup = {}, {}
    parts[hand], fields[hand] = list, lookup
    local part
    local function Home(key, sub, sections, label)
        part = { key = key, label = label or key, sub = sub, settings = {}, sections = sections }
        list[#list + 1] = part
    end
    local function Add(key, section, label, kind, derived)
        local spec = options[key] or { kind = kind or "toggle", labelKey = label }
        local path = key == "module" and "enabled" or hand .. "." .. key
        local saved = not derived and key ~= "palette" and "swingTimers." .. path or nil
        local meta = Meta(path, saved)
        local setting = key == "module" and module or {
            key = meta.controlId, control = meta.controlId, savedKey = saved, page = "swingtimers", section = section,
            field = key, kind = spec.kind, label = spec.labelKey, spec = spec, meta = meta, derived = derived, group = section,
        }
        if key == "module" then module = setting end
        lookup[key] = setting
        part.settings[#part.settings + 1] = setting
        Specs.AddRow(setting.control, Resolve)
        return setting
    end
    local function Pick(key, section, cols, height)
        local s = Add(key, section)
        s.tileOptions = { cols = cols, height = height, paint = function(tile, value) PaintTile(tile, value, hand) end }
    end
    Home("Whole bar", "Style, size, place", { "+Style", "+Colors", "~The bar", "Between two swings", "Direction", "Opacity", "Off-hand lane" },
        "Swing Timers")
    part.styles = { Style = "pick", Colors = "pick" }
    part.presence = Add("module", "Style", "Enable Swing Timer module")
    module.switchTip = "Replaces all built-in swing bars while enabled. Turning it off restores their previous visibility."
    Pick("display", "Style", 2, 66)
    Pick("palette", "Colors", 3) -- Keep the standard picture height for two caption lines below the swatch.
    Add("fill", "Between two swings").valueText = function(h) return M.Tr(Swing.Get(h, "fill") == "elapsed" and "Fills up" or "Drains") end
    Add("direction", "Direction").valueText = function(h) return M.Tr(options.direction.names[Swing.Get(h, "direction")]) end
    Add("opacity", "Opacity").valueText = function(h) return Swing.Get(h, "opacity") .. "%" end
    for _, key in ipairs({ "width", "height", "scale", "x", "y" }) do Add(key, "Style").previewSize = true end
    if hand == "main" then Add("offhandLane", "Off-hand lane", "Show the off-hand timer as a lane in the main-hand bar") end
    Home("When shown", "Or only in combat", { "+Visibility" })
    part.count = function(h)
        local enabled = Swing.Get(h, "enabled")
        return M.Tr(enabled and (Swing.Get(h, "visibility") == "always" and "Always" or "In combat") or "Off"), enabled
    end
    Add("enabled", "Visibility", LABELS[hand])
    Add("visibility", "Visibility")
    Home("Bar", "Texture, color, direction", { "+Appearance" })
    Add("texture", "Appearance").spec.tip = Specs.Tip("Bar texture", "Use Preview and drag Swing Timers to see textures without attacking.")
    Add("color", "Appearance")
    Home("Background", "Texture, color, opacity", { "+Appearance" })
    part.presence = Add("background", "Appearance", "Background", "toggle", "backgroundOpacity")
    Add("backgroundTexture", "Appearance").spec.tip = Specs.Tip("Background texture",
        "Use Preview and drag Swing Timers to see textures without attacking.")
    Add("backgroundColor", "Appearance")
    Add("backgroundOpacity", "Appearance")
    Home("Border", "Color, thickness", { "+Appearance" })
    part.presence = Add("border", "Appearance", "Border", "toggle", "borderSize")
    Add("borderColor", "Appearance")
    Add("borderSize", "Appearance")
    Home("Name", nil, { "+Name" })
    part.presence = Add("title", "Name")
    Home("Time", "Font, size, place", { "+Font", "+Position" })
    part.presence = Add("time", "Font")
    for _, key in ipairs({ "font", "fontSize", "outline", "rendering", "textColor", "shadow", "shadowOpacity", "shadowDistance" }) do
        Add(key, "Font")
    end
    for _, key in ipairs({ "textAlign", "textX", "textY" }) do Add(key, "Position") end
    if hand == "main" then
        Home("Next swing", "Heroic Strike, Cleave …", { "+Next-swing attacks", "+Text", "+Colors" })
        part.presence = Add("nextSwingCue", "Next-swing attacks", "Show the queued next-swing attack")
        local text = Add("nextSwingText", "Next-swing attacks", "Name the queued attack on the main-hand bar")
        text.spec.tip = Specs.Tip(text.label, "The title shows the queued attack in the cue color. Leave its text empty to use the spell name.")
        local colors = Add("nextSwingAttackColors", "Next-swing attacks", "Use a separate cue color for each attack")
        colors.spec.tip = Specs.Tip(colors.label, "Turn this off to use the same cue color for every queued attack.")
        Add("nextSwingColor", "Colors")
        for _, attack in ipairs(Swing.CueAttacks()) do
            local name = attack.name or tostring(attack.id)
            Add(attack.key, "Text", M.Format("Text for %s (empty: spell name)", name), "textinput")
            Add(attack.colorKey, "Colors", M.Format("Cue color for %s", name), "color")
        end
    end
    Home("Out of range", "Turns gray", { "+Appearance" })
    part.presence = Add("reachCheck", "Appearance")
    Add("reachOpacity", "Appearance")
    Add("reachColor", "Appearance")
    homes[hand] = Homes.FromParts(hand, list)
end
options.direction.names = { RIGHT = "Left to right", LEFT = "Right to left", UP = "Bottom to top", DOWN = "Top to bottom" }
options.palette = { kind = "dropdown", labelKey = "Colors", values = palettes }
function adapter.Parts(hand)
    if not parts[hand] then BuildParts(hand) end
    return parts[hand]
end
function adapter.Homes(hand) return homes[hand] end
function adapter.ScopeTabs() return tabs end
function adapter.DefaultPart() return "Whole bar" end
function adapter.PartLabel(part) return part.label end
function adapter.IsAvailable() return true end
-- "Only the number" always shows the time: its switch reads on and waits, the saved choice stays for "Bar and time".
local function NumberOnly(part, hand) return part.key == "Time" and Swing.Get(hand, "display") == "text" end
function adapter.Presence(part, hand)
    if NumberOnly(part, hand) then return true end
    if part.presence then return Specs.Access(part.presence, hand).get() end
end
function adapter.CanToggle(part, hand) return not NumberOnly(part, hand) end
function adapter.SetPresence(part, hand, enabled)
    local ui = Active()
    if not ui or ui.scope ~= hand or M.IsConfigCombatLocked() then return false end
    local access = Specs.Access(part.presence, hand)
    if access.get() ~= enabled then access.write(enabled) end
    return access.get() == enabled
end
function adapter.BindPresence(ui, part, check)
    M.UnitEditorRows.BindPresence(ui, part, check)
    local command, hand = check._msuf2CommandAction, ui.scope
    command.set = function(value)
        if command.get() ~= nil then
            local applied = adapter.SetPresence(part, hand, value)
            ui:RefreshSelection()
            return applied
        end
    end
end
function adapter.Actions(part, hand, ui)
    if part.key == "Bar" then
        return { { label = "Direction", click = function() ui:Reveal(hand, "Whole bar", fields[hand].direction) end } }
    elseif part.key == "Name" then
        return { note = "The name uses the same font and color as the time.",
            { label = "Time", click = function() Homes.Open(ui, "Time") end } }
    end
end
local function CopySettings(ctx, source, target, scopes)
    if (target ~= "all" and not LABELS[target]) or target == source then return false end
    local selected = false
    for i = 1, #COPY_CATEGORIES do
        if scopes[COPY_CATEGORIES[i].key] then selected = true break end
    end
    if not selected then
        M.ShowStatusFeedback("No copy categories selected.", "warning", 2)
        return false
    end
    M.RunWithHistory("Copy Swing Timer settings", "swing:copy:" .. source, function()
        for i = 1, #HANDS do
            local hand = HANDS[i]
            if hand ~= source and (target == "all" or target == hand) then
                for j = 1, #COPY_CATEGORIES do
                    local category = COPY_CATEGORIES[j]
                    if scopes[category.key] then
                        for k = 1, #category.fields do
                            local key = category.fields[k]
                            Swing.Store(hand, key, Swing.Get(source, key))
                        end
                    end
                end
            end
        end
        Swing.Apply()
    end)
    M.Refresh(ctx)
    M.ShowStatusFeedback(M.Format("Copied to %s", target == "all" and M.Tr("All") or M.Tr(LABELS[target])), "ok", 1.8, true)
    return true
end
local function BuildCopy(ctx, ui)
    local button = ui.headerAction
    local scopes = { layout = true, appearance = true, text = true, behavior = true }
    local target = "off"
    local popup = M.UnitSectionsShared.MakeScopeCopyPopup(button, {
        controlDomain = "swing", controlPageKey = "swingtimers", controlPath = "copy",
        declareControl = function(widget) Schema.Owned(widget, "swing", "copyNavigation") end,
        copyTitle = "Swing Timers", categories = COPY_CATEGORIES, scopes = scopes,
        categoryRowsPerColumn = 2, targets = { "main", "off", "ranged", "all" },
        targetWidths = { main = 90, off = 90, ranged = 80, all = 48 },
        sourceKey = function() return ui.scope end,
        sourceLabel = function(hand) return M.Tr(LABELS[hand]) end,
        targetLabelText = function(hand) return hand == "all" and "All" or LABELS[hand] end,
        selectedTarget = function()
            if target == ui.scope then target = ui.scope == "main" and "off" or "main" end
            return target
        end,
        isTargetVisible = function(hand, source) return hand ~= source end,
        onTargetClick = function(hand) target = hand end,
        runLabel = "Copy selected", runWidth = 128,
        onRun = function(api, frame)
            if M.BlockCombatAction() then return false end
            if CopySettings(ctx, api.source, api.target, scopes) then frame:Hide() return true end
            return false
        end,
    })
    Schema.Custom(button, {
        id = "menu2.swingtimers.swing.copy.button", kind = "button", labelKey = "Copy to…",
        scope = "swing", applyDomain = "copyNavigation", action = Schema.ButtonAction(button), owner = button,
        ephemeralReason = "Opens the Swing Timer copy editor; this button does not write a profile setting.",
    })
    ui.copyPopup, ui.copyScopes = popup, scopes
end

function adapter.HeaderAction(_, ui)
    ui.copyAction = ui.copyAction or {
        label = "Copy…", tip = { "Copy to…", "Copies selected settings. Positions, enabled states and main-hand-only options stay unchanged." },
        click = function(button)
            if ui == Active() and not M.BlockCombatAction() then ui.copyPopup.Show(button) end
        end,
    }
    return ui.copyAction
end
local function Reset(ui, hand, geometry, profile)
    -- A confirmation answered after the menu closed or the profile changed resets nothing.
    if ui ~= Active() or ui.scope ~= hand or not (M.frame:IsShown() and ui.inspector:IsVisible()) or profile and profile ~= M.EnsureDB()
        or M.BlockCombatAction() then return false end
    local label = M.Format("Reset %s", M.Tr(LABELS[hand]))
    M.RunWithHistory(label, "swing:reset:" .. hand, function()
        for key, setting in pairs(fields[hand]) do
            if setting.savedKey and key ~= "module" and (not geometry or setting.previewSize) then
                Swing.Store(hand, key, Swing.Default(hand, key))
            end
        end
        -- The layer has its only row in the layer overview, so the page fields lack it.
        if not geometry then Swing.Store(hand, "layer", Swing.Default(hand, "layer")) end
        Swing.Apply()
    end)
    M.Refresh(ui.ctx)
    return true
end
function adapter.HeaderSecondaryAction(hand, ui)
    return { label = M.Format("Reset %s (button)", M.Tr(LABELS[hand])), localizedLabel = true, role = "reset", minWidth = 100,
        click = function()
            if ui ~= Active() or ui.scope ~= hand or M.BlockCombatAction() then return end
            local profile = M.EnsureDB()
            M.ShowPrompt("MSUF2_RESET_SWING_HAND", {
                text = M.Format("Reset all settings for %s?", M.Tr(LABELS[hand])),
                onAccept = function() return Reset(ui, hand, nil, profile) end,
            })
        end }
end

function adapter.FocusSetting(ui, _, setting)
    if setting.previewSize then
        local edit = ui.preview.axes[setting.field].edit
        if not M.IsConfigCombatLocked() and edit:IsVisible() then
            edit:SetFocus()
            edit:HighlightText()
            return true
        end
    end
end
function adapter.OnScope(hand, ui)
    M.swingTimerHand = hand
    if ui and ui.copyPopup then ui.copyPopup.Hide() end
end
function adapter.OnHide(ui)
    if ui.copyPopup then ui.copyPopup.Hide() end
    M.HidePrompt("MSUF2_RESET_SWING_HAND")
    Swing.SetPreview(false)
    if Swing.menuContext == ui.ctx then Swing.menuContext = nil end
end
function adapter.OnShow(ui)
    Swing.menuContext = ui.ctx
    if M.swingTimerHand and ui.scope ~= M.swingTimerHand then ui:SetScope(M.swingTimerHand) end
    ui.preview.Paint(true)
end
function adapter.Select(ui, part)
    if part.key == "Next swing" then ui.preview.ShowScene("Next swing")
    elseif part.key == "Out of range" then ui.preview.ShowScene("Out of range")
    else ui.preview.Paint() end
end
function adapter.Hover(ui, part, entering)
    if ui.preview then ui.preview.HoverPart(part.key, entering) end
end

local function Legacy(ui, section)
    if section == "swing_module" then return ui.scope, "Whole bar" end
    if section == "swing_next" then return "main", "Next swing" end
    local hand, suffix = section:match("^swing_(%a+)_?(%a*)$")
    if not LABELS[hand] then return end
    local destinations = { layout = "Whole bar", appearance = "Bar", text = "Time", reach = "Out of range", [""] = "When shown" }
    return hand, destinations[suffix]
end
local function Reveal(ui, target)
    if not ui or ui ~= Active() or M.IsConfigCombatLocked() then return false end
    local path, control = target.settingKey, target.controlId
    local hand = path and path:match("^swingTimers%.(%a+)%.") or target.prepareValue
        or control and control:match("^menu2%.swingtimers%.swing%.(%a+)%.")
    if not LABELS[hand] then hand = ui.scope end
    if not ui:SetScope(hand) then return false end
    if control == "menu2.swingtimers.swing.copy.button" then M.EditorPilot.Flash(ui.headerAction) return true end
    if control and control:lower() == "menu2.swingtimers.swing.previewhand" then M.EditorPilot.Flash(ui.head) return true end
    if control == "menu2.swingtimers.swing.preview" then M.EditorPilot.Flash(ui.preview.drag) return true end
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings) do
            if path and path == setting.savedKey or control and control == setting.control then
                local ok = ui:Reveal(hand, part.key, setting)
                if ok then M.EditorPilot.Flash(ui.unitEditorWidgets[setting.key]) end
                return ok
            end
        end
    end
    local section = target.sectionId or control and control:match("%.section%.([%w_]+)%.")
    if section and not path then
        local scope, key = Legacy(ui, section)
        return key and ui:Reveal(scope, key)
    end
    return false
end

-- While the module is off nothing can be previewed or dragged: the preview says so and turns the module on, nothing else.
local function BuildOffNote(ui, preview)
    local canvas = preview.canvas
    local box = CreateFrame("Frame", nil, canvas, T.Template())
    T.ApplyBackdrop(box, T.colors.panel, T.colors.cardBorder)
    box:SetFrameLevel(canvas:GetFrameLevel() + 40)
    box:SetHeight(96)
    box.text = T.Font(box, "GameFontHighlight", "Swing Timers are off. Turn them on to preview and drag the bars.", T.colors.text, "body")
    box.text:SetPoint("TOPLEFT", box, "TOPLEFT", 12, -10)
    box.text:SetPoint("TOPRIGHT", box, "TOPRIGHT", -12, -10)
    box.text:SetHeight(38)
    box.text:SetMaxLines(3)
    box.turnOn = T.Button(box, "Turn on Swing Timers", 180, 26, { history = false, noSearch = true })
    T.FitButtonWidth(box.turnOn, 180)
    box.turnOn:SetPoint("BOTTOM", box, "BOTTOM", 0, 12)
    box.turnOn:SetScript("OnClick", function()
        if ui ~= Active() or M.BlockCombatAction() then return end
        if adapter.SetPresence(ui.partByKey["Whole bar"], ui.scope, true) then M.Refresh(ui.ctx) end
    end)
    return box
end
local function BuildPreview(ui, parent)
    local preview = M.SwingTimerPreview.Build(ui, parent, fields, LABELS, function() Reset(ui, ui.scope, true) end)
    local label = "Preview and drag Swing Timers"
    preview.drag = W.SwitchAt(preview.canvas, label, 0, 0, 240)
    preview.drag:ClearAllPoints()
    preview.drag:SetPoint("BOTTOMLEFT", preview.canvas, "BOTTOMLEFT", 10, 9)
    Schema.Bind(ui.ctx, preview.drag, {
        id = "menu2.swingtimers.swing.preview", scope = "swing", kind = "toggle", applyDomain = "preview", labelKey = label,
        meta = Meta("preview", nil, "ephemeral"), get = Swing.GetPreview, set = Swing.SetPreview,
        customSetReason = "Changes only the temporary preview outside combat.",
    })
    preview.offNote = BuildOffNote(ui, preview)
    M.AddTooltip(preview.drag, label, "Enable the module, then drag the selected bars outside combat. Positions are saved in this profile.")
    return preview
end
local function Build(ctx)
    local ui = M.EditorShell.Attach(ctx, { module = "swingtimers", scope = M.swingTimerHand or "main", title = "Swing Timers", preview = BuildPreview })
    Swing.menuContext = ctx
    ctx._msuf2SwingTimerPreview = ui.preview
    ctx.entry.editorUI = ui
    ctx.entry._msuf2ResolveMissingSection = function(section)
        local hand, key = Legacy(ui, section)
        if key and not M.BlockCombatAction() and ui:Reveal(hand, key) then return ui.inspector end
    end
    BuildCopy(ctx, ui)
    M.TrackRefresh(ctx, ui.preview.Paint)
end
M.EditorShell.Register("swingtimers", { scopes = HANDS, scopeLabels = LABELS }, adapter)
M.RegisterPage("swingtimers", { title = "Swing Timers", build = Build, version = 5, refreshInPlace = true, revealSetting = Reveal })
M.RegisterSearchProvider("swingtimers", function()
    local rows = {}
    for _, hand in ipairs(HANDS) do
        for _, part in ipairs(adapter.Parts(hand)) do
            for _, s in ipairs(part.settings) do
                if s.savedKey and (s ~= module or hand == "main") then
                    local name = s == module and "Swing Timers" or LABELS[hand]
                    rows[#rows + 1] = { pageKey = "swingtimers", kind = s.kind, label = M.Tr(s.label), section = M.Tr(part.label),
                        hint = M.Tr(name) .. " > " .. M.Tr(part.label), keywords = { name, "Swing Timers", s.label },
                        settingKey = s.savedKey, controlId = s.control }
                end
            end
        end
    end
    return rows
end)
