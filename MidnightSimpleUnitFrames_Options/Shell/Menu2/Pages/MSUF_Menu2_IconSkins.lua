local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Menu2/IconSkins")

-- Style > Icon Skins is the ONE place where icon skins are chosen: the default
-- skin and look (auras3.shared.iconSkinDefault), a live strip of every icon
-- type, the gallery, and where each icon type's skin comes from (Same as default skin,
-- No skin or its own): MSUF's aura types, then the areas other modules (the
-- Suite's Cooldown Manager and action bars) register with Page.RegisterArea.
-- Other pages show only a status row with a link here (Page.StatusRow). The
-- engine (Auras3/MSUF_Auras3_IconSkins.lua) owns the aura data and its combat
-- snapshot; every write runs the normal aura apply, so a change made in combat
-- shows when combat ends.
local A3 = MSUF.MSUF_Auras3
local Model = A3 and A3.MenuModel
local W, T = M.Widgets, M.Theme
if not (Model and W and T and M.AuraControls) then return end

local floor, ceil, max, min, tonumber = math.floor, math.ceil, math.max, math.min, tonumber
local Schema = M.ControlSchema
local ROW_OPTIONS = Schema.UnitOptions()
local RequestAuraRuntime = M.AuraControls.RequestAuraRuntime

local PAGE = "icon_skins"
local CUSTOM, DEFAULT, RECTANGLE, FOLLOW_PORTRAIT = "CUSTOM", "DEFAULT", "RECTANGLE", "FOLLOW_PORTRAIT"
local SKIN_COLOR_DEFAULT = { 0, 0, 0, 1 }
local GLOSS_COLOR_DEFAULT = { 1, 1, 1, 0.12 }
local PRODUCTS = {
    { kind = "buff", label = "Buffs", icon = "Interface\\Icons\\Spell_Holy_WordFortitude" },
    { kind = "debuff", label = "Debuffs", icon = "Interface\\Icons\\Spell_Shadow_ShadowWordPain" },
    { kind = "playerDefensives", label = "Player Defensives", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield" },
    { kind = "targetDots", label = "Dots on Target", icon = "Interface\\Icons\\Spell_Shadow_AbominationExplosion" },
    { kind = "externals", label = "External Defensives", icon = "Interface\\Icons\\Spell_Holy_PainSupression" },
}
local FAMILIES = { "ALL", "Shadow", "Dark", "Frame", "Metal", "Pixel", "Glass", "Round", "Blizzard" }
-- Unset follows each skin's own gloss default, so the control has three states.
local GLOSS_VALUES = { { value = "AUTO", text = "Skin default" }, { value = "ON", text = "On" },
    { value = "OFF", text = "Off" } }
local SEARCH_KEYWORDS = { "masque", "skin", "skins", "icon skin", "icon skins", "icon border", "button skin" }

-- The path's middle segments name the search breadcrumb (the section title). A settingKey names the profile
-- key the control writes; history stays whole-profile (historyScope = false) because one pick also moves
-- the icon shapes of the icon types that follow the default.
local function Meta(path, classification, settingKey)
    local identity = "icon_skins." .. path
    local meta = {
        controlId = "menu2." .. PAGE .. "." .. identity,
        pageKey = PAGE,
        identityKey = identity,
        controlPath = "icon_skins/" .. path:gsub("%.", "/"),
        classification = classification or "setting",
        settingKey = settingKey,
    }
    if settingKey then meta.historyScope = false end
    if classification == "ephemeral" then meta.historyMode = "none" end
    if path == "default-skin.skin" or path == "custom-look.icon-shape" or path == "custom-look.border-style" then
        meta.reapplySelection = true
    end
    -- Custom look reads the Buff example, but its setters update every appearance kind.
    if path:match("^custom%-look%.") and Model.ALL_APPEARANCE_KINDS then
        local keys = {}
        for i, kind in ipairs(Model.ALL_APPEARANCE_KINDS) do
            keys[i] = settingKey:gsub("%.buff", "." .. kind, 1)
        end
        meta.writeTargets = Schema.Family(keys)
    end
    return meta
end
-- Positional rows with the former binder signatures: Schema.Build creates, binds and places each one.
local function Row(ctx, parent, row)
    if type(row.set) == "table" then row.write, row.set = row.set.write, nil end
    row.customSetReason = row.customSetReason or "Writes appearance choices and synchronizes the dependent product shapes or registered provider areas."
    local meta = row.meta
    row[2], row.domain = meta.controlId, meta.classification == "ephemeral" and "menuState" or "iconSkins"
    local widget = Schema.Build(ctx, parent, { row }, ROW_OPTIONS)[row[2]]
    -- Dropdowns and sliders carry a placement tuple. Switches take x and y after the label.
    if parent.fields then
        local pos, start = row[5] or row[4], row[5] and 1 or 2
        local x, y = pos[start], pos[start + 1]
        local field = { widget = widget, right = x > 24, y = y }
        parent.fields[#parent.fields + 1] = field
    end
    return widget
end
local function BindSwitch(ctx, parent, label, x, y, width, get, set, meta)
    return Row(ctx, parent, { "switch", nil, nil, { label, x, y, width or 180 }, get = get, set = set, meta = meta })
end
local function BindSlider(ctx, parent, label, x, y, minVal, maxVal, step, width, get, set, meta)
    return Row(ctx, parent, { "slider", nil, nil, { label, minVal, maxVal, step, width }, { x, y, width },
        get = get, set = set, meta = meta })
end
local function BindDropdown(ctx, parent, label, x, y, values, width, get, set, meta, opts)
    return Row(ctx, parent, { "dropdown", nil, nil, { label, values, width, opts }, { x, y, width }, get = get, set = set, meta = meta })
end

-------------------------------------------------------------------------------
--  Page: the shared reads and writes (also used by the Aura Appearance rows).
-------------------------------------------------------------------------------

local Page = { PAGE = PAGE, PRODUCTS = PRODUCTS }
M.IconSkinsPage = Page

-- The core always loads the skin engine before the menu. A headless page build
-- that skips it (the search index harness) sees no skins: only No skin.
local NO_SKINS = {
    MenuItems = function() return { { value = CUSTOM, text = "No skin (your border and shadow)" } } end,
    Normalize = function() return CUSTOM end,
    Get = function() return nil end,
    ShapeOf = function() return RECTANGLE end,
    ReadDefault = function(_, fallback) return fallback end,
    WriteDefault = function() return false end,
    AttachPreview = function(style) return style end,
}
local function Skins() return A3.IconSkins or NO_SKINS end

function Page.Read(key, fallback)
    return Skins().ReadDefault(key, fallback)
end

function Page.Color(key, default)
    local c = Page.Read(key, default)
    return type(c) == "table" and c or default
end

--- The look every skin is drawn with (the Icon Skins page edits it).
function Page.Look()
    local skins = Skins()
    local live = skins.LiveDefault and skins.LiveDefault()
    local color, gloss = live and live.styleSkinColor, live and live.styleSkinGlossColor
    return {
        styleSkinColor = type(color) == "table" and color or SKIN_COLOR_DEFAULT,
        styleSkinColorOverride = live and live.styleSkinColorOverride or false,
        styleSkinGloss = live and live.styleSkinGloss,
        styleSkinGlossColor = type(gloss) == "table" and gloss or GLOSS_COLOR_DEFAULT,
    }
end

function Page.DefaultSkin()
    return Skins().Normalize(Page.Read("styleSkin", CUSTOM))
end

-- Rows of "Where it applies" beyond MSUF's aura types, in registration order.
local areas, areaByKey = {}, {}

--- Adds an icon type of another module (the Suite) to "Where it applies". spec:
---   key    unique id (never an aura kind)
---   group  header the row sits under ("Cooldown Manager"), menu text
---   label  row text ("Essential"), menu text
---   order  optional order inside the group
---   read   function() -> "DEFAULT" (Same as default skin), "CUSTOM" (No skin) or a skin id
---   write  function(value): stores and applies the choice, or returns false and asks the player first
---   asks   optional function(value) -> true while write(value) would ask; it changes nothing
---   shape  optional function() -> the icon shape these icons have (RECTANGLE)
---   setShape optional function(shape): a skin for another shape sets it, as for
---          auras; without it the row offers only skins drawn on its shape
---   skinVariants optional true: a fixed-shape area draws alternate art for that shape
---   refresh optional function(reason): runs after any change on this page (the
---          default skin or look changed), so the module repaints its icons
---   icon   optional texture: the row also gets a sample in "Your icons"
---   available optional function() -> true, or false and a reason the caller
---          has already translated: while it is false the row is greyed out
---          with that reason and the status row shows it (the module that
---          draws these icons is off, for example)
--- Returns true when the row was added.
function Page.RegisterArea(spec)
    if not (spec and spec.key and spec.group and spec.label and spec.read and spec.write) then return false end
    if areaByKey[spec.key] then return false end
    for i = 1, #PRODUCTS do
        if PRODUCTS[i].kind == spec.key then return false end
    end
    areas[#areas + 1] = spec
    areaByKey[spec.key] = spec
    if M.InvalidatePage then M.InvalidatePage(PAGE) end
    return true
end

--- DEFAULT, CUSTOM or an available skin id, for an aura kind or an area key.
function Page.ProductSkin(key)
    local area, value = areaByKey[key], nil
    if area then value = area.read() else value = Model.ReadSharedAppearanceValue(key, "styleSkin", DEFAULT) end
    if value == nil or value == DEFAULT then return DEFAULT end
    return Skins().Normalize(value)
end

function Page.EffectiveSkin(key)
    local own = Page.ProductSkin(key)
    if own == DEFAULT then return Page.DefaultSkin() end
    return own
end

function Page.SkinName(id)
    if id == CUSTOM then return M.Tr("No skin (your border and shadow)") end
    local def = Skins().Get(id)
    return def and M.Tr(def.text or def.id) or M.Tr("No skin (your border and shadow)")
end

function Page.ProductShape(key)
    local area = areaByKey[key]
    if area then return area.shape and area.shape() or RECTANGLE end
    return Model.ReadSharedAppearanceIconShape and Model.ReadSharedAppearanceIconShape(key) or RECTANGLE
end

local function Fits(shape, wanted)
    return shape == wanted or (wanted == RECTANGLE and shape == FOLLOW_PORTRAIT)
end

local function SkinFits(area, shape, id)
    if area and area.skinVariants then return Skins().Get(id, shape) ~= nil end
    return Fits(shape, Skins().ShapeOf(id))
end

--- A skin made for a round, rounded or hex icon sets that shape; a square skin
--- replaces a fixed shape it cannot draw on (Follow Portrait stays: a square
--- portrait shows the skin). An area without setShape keeps its shape.
function Page.MatchShape(key, id)
    if id == CUSTOM then return end
    local area = areaByKey[key]
    local write = area and area.setShape or (not area and Model.WriteSharedAppearanceIconShape)
    if not write then return end
    local shape, wanted = Page.ProductShape(key), Skins().ShapeOf(id)
    if Fits(shape, wanted) then return end
    if area then write(wanted) else write(key, wanted) end
end

--- True while the effective skin draws these icons (its shape matches).
function Page.SkinDraws(key)
    local skin = Page.EffectiveSkin(key)
    return skin ~= CUSTOM and SkinFits(areaByKey[key], Page.ProductShape(key), skin)
end

local refreshers = setmetatable({}, { __mode = "k" })
function Page.OnChange(owner, fn) refreshers[owner] = fn end

function Page.Apply(reason)
    reason = reason or "AURAS3_ICON_SKIN"
    RequestAuraRuntime("shared", reason)
    local apply = M.ApplyService
    if apply and apply.Flush then apply.Flush() end
    for i = 1, #areas do
        if areas[i].refresh then areas[i].refresh(reason) end
    end
    for _, fn in pairs(refreshers) do fn() end
end

--- Every icon type, aura kinds first, then the registered areas.
function Page.Keys()
    local keys = {}
    for i = 1, #PRODUCTS do keys[i] = PRODUCTS[i].kind end
    for i = 1, #areas do keys[#keys + 1] = areas[i].key end
    return keys
end

local function WriteProduct(key, id)
    local area = areaByKey[key]
    if area then return area.write(id) end
    return Model.WriteSharedAppearanceValue(key, "styleSkin", id)
end

local function FollowDefault(key, pending)
    if not Page.AreaAvailable(key) then return false end
    if Page.ProductSkin(key) == DEFAULT then return true end
    local area = areaByKey[key]
    if area and pending[area.group] then return false end
    if WriteProduct(key, DEFAULT) ~= false then return true end
    -- Another prompt from this group would replace the open question.
    if area then pending[area.group] = true end
    return false
end

function Page.SelectDefault(id)
    local skins = Skins()
    skins.WriteDefault("styleSkin", id)
    -- Picking a skin (even the current one) puts available rows back on the
    -- default. No skin and look edits leave individual choices intact.
    if skins.Normalize(id) ~= CUSTOM then
        local pending = {}
        for _, key in ipairs(Page.Keys()) do
            if FollowDefault(key, pending) then Page.MatchShape(key, id) end
        end
    end
    Page.Apply("AURAS3_ICON_SKIN")
end

function Page.SelectProduct(key, id)
    WriteProduct(key, id)
    Page.MatchShape(key, id == DEFAULT and Page.DefaultSkin() or id)
    Page.Apply("AURAS3_ICON_SKIN")
end

--- Dropdown items for one icon type: Same as default skin, No skin, then every skin
--- (an area that cannot change its shape gets only the skins drawn on it).
-- The dropdown and search read the same choices. Keep only the current
-- catalog/default, with one list per shape and variant policy.
local catalog, defaultSkin, byShape, byVariant
function Page.ProductValues(key)
    local list, current = Skins().MenuItems(), Page.DefaultSkin()
    if catalog ~= list or defaultSkin ~= current then
        catalog, defaultSkin, byShape, byVariant = list, current, {}, {}
    end
    local area = key and areaByKey[key]
    local shape = area and not area.setShape and Page.ProductShape(key) or nil
    local choices = area and area.skinVariants and byVariant or byShape
    local items = choices[shape or false]
    if items then return items end
    items = { { value = DEFAULT, text = M.Format("Same as default skin (%s)", Page.SkinName(current)), translate = false } }
    choices[shape or false] = items
    for i = 1, #list do
        local item = list[i]
        if not shape or item.value == CUSTOM or SkinFits(area, shape, item.value) then items[#items + 1] = item end
    end
    return items
end

function Page.Open()
    if M.SelectPage then M.SelectPage(PAGE) end
end

-- Resolve once per row. Only the texture and the painter's button state
-- differ between its icons. A hover or a real edit always reads a fresh style.
local function SampleStyle(key, skinId, look)
    local area = areaByKey[key]
    local wanted = skinId and Skins().ShapeOf(skinId)
    local shape = key and Page.ProductShape(key) or wanted
    if wanted and skinId ~= CUSTOM and (not area or area.setShape) and not Fits(shape, wanted) then
        shape = wanted
    end
    if shape == FOLLOW_PORTRAIT then shape = RECTANGLE end
    local style, auras = nil, M.AurasPage
    if not skinId and not area then
        style = auras and auras.ProductIconStyle and auras.ProductIconStyle(key) or nil
    else
        local id = skinId or Page.EffectiveSkin(key)
        local variantShape = area and area.skinVariants and shape or nil
        style = id ~= CUSTOM and Skins().AttachPreview({}, { styleSkin = id }, look or Page.Look(), variantShape) or nil
    end
    return shape, style
end

local function PaintIcon(icon, size, shape, style)
    A3.IconShape.ApplyIconShape(icon, shape, nil, false, icon.tex)
    A3.ApplyIconStyleSkinned(icon, style, size, shape)
end

function Page.PaintSample(icon, key, size, skinId, look)
    if not (A3.IconShape and A3.ApplyIconStyleSkinned) then return end
    PaintIcon(icon, size, SampleStyle(key, skinId, look))
end

--- Whether an area's icons can show a skin now (spec.available; aura kinds and
--- areas without it always can), and the caller's reason when they cannot.
function Page.AreaAvailable(key)
    local area = areaByKey[key]
    if not (area and area.available) then return true end
    local ok, reason = area.available()
    if ok then return true end
    return false, reason
end

--- The row another page shows instead of skin settings of its own: the skin
--- `key` (an aura type or an area) shows, what that does, and the button to
--- this page. `key` may be a function returning the key, read at every refresh
--- (one row that follows a page's own selector). Refreshes with the host page.
--- Returns its height, the button and the two text lines.
Page.STATUS_ROW_KEY_FUNCTION = true
function Page.StatusRow(ctx, parent, x, y, width, key)
    local value = W.Text(parent, "", x, y, max(160, width - 196), T.colors.text)
    local hint = W.Text(parent, "", x, y - 20, max(160, width - 196), T.colors.muted)
    local open = W.Button(parent, "Open Icon Skins", 180)
    open:ClearAllPoints()
    open:SetPoint("TOPLEFT", parent, "TOPLEFT", x + max(176, width - 180), y - 2)
    open:SetScript("OnClick", Page.Open)
    local function Refresh()
        local current = key
        if type(current) == "function" then current = current() end
        local own, skin = Page.ProductSkin(current), Page.EffectiveSkin(current)
        local name = skin == CUSTOM and M.Tr("No skin") or Page.SkinName(skin)
        T.SetTranslatedText(value, M.Format(own == DEFAULT and "Skin: %s, like the default" or "Skin: %s", name))
        local text
        local available, reason = Page.AreaAvailable(current)
        if not available and reason then
            text = reason
        elseif skin == CUSTOM then
            text = M.Tr("These icons keep their own border and shadow. Skins are chosen on the Icon Skins page.")
        elseif Page.SkinDraws(current) then
            text = M.Tr("The skin draws the border of these icons. Skins are chosen on the Icon Skins page.")
        else
            text = M.Tr("This skin is made for another icon shape, so these icons keep their own border and shadow.")
        end
        T.SetTranslatedText(hint, text)
    end
    M.TrackRefresh(ctx, Refresh)
    return 48, open, value, hint
end

-------------------------------------------------------------------------------
--  Sections
-------------------------------------------------------------------------------

local ART = {
    "Interface\\Icons\\Ability_Warrior_Charge", "Interface\\Icons\\Ability_Rogue_Eviscerate",
    "Interface\\Icons\\Spell_Shadow_DemonBreath", "Interface\\Icons\\Ability_Warrior_SavageBlow",
    "Interface\\Icons\\Spell_Fire_Immolation", "Interface\\Icons\\Ability_Warrior_ShieldWall",
    "Interface\\Icons\\Ability_Warrior_DefensiveStance", "Interface\\Icons\\Ability_Warrior_Cleave",
}
local SHORT = { playerDefensives = "Defensives", targetDots = "Dots on target", externals = "Externals" }
local SAMPLE, TILE, GAP = 48, 62, 8
local function Place(frame, parent, x, y, width, height)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    frame:SetSize(width, height)
end

local function NewIcon(parent, texture, size)
    local icon = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    icon:SetSize(size, size)
    icon.tex = PixelLayoutRegion(icon:CreateTexture(nil, "ARTWORK"))
    icon.tex:SetAllPoints(icon)
    icon.tex:SetTexture(texture)
    icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return icon
end

local function SampleRow(P, row, texture, count, label)
    local sample = CreateFrame("Button", nil, P.preview.scene)
    M.SkipHistoryCheckpoint(sample)
    sample.key, sample.icons = row.key, {}
    sample.label = T.Font(sample, "GameFontNormal", label, T.colors.title, "body")
    sample.label:SetJustifyH("LEFT")
    sample.label:SetWordWrap(true)
    sample.label:SetNonSpaceWrap(true)
    sample.label:SetWidth(440)
    sample.label:SetPoint("TOPLEFT", sample, "TOPLEFT", 0, 0)
    for n = 1, count do
        sample.icons[n] = NewIcon(sample, n == 1 and texture or ART[(n + #P.samples - 2) % #ART + 1], SAMPLE)
    end
    sample:SetScript("OnClick", function() P.RevealArea(row) end)
    M.AddTooltip(sample, label, function()
        local own = Page.ProductSkin(row.key)
        return own == DEFAULT and M.Tr("Same as default") or Page.SkinName(own)
    end, { owner = "ANCHOR_BOTTOM" })
    P.samples[#P.samples + 1] = sample
end

-- The strip can collapse during a visit. A saved closed strip must not leave the preview column empty.
local function WireStrip(P)
    local view = P.preview
    local id, key = "icon_skins_strip", "icon_skins:icon_skins_strip"
    local hint = view.hint
    local arrow = hint:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(10, 10)
    arrow:SetTexture(M.Theme.media.collapseArrow)
    arrow:SetPoint("LEFT", hint, "LEFT", 9, 0)
    local message = view.hintText:GetText()
    local entry = { header = hint, sectionId = id, pageKey = PAGE, stateKey = key, outer = view.host, body = view.scroll, arrow = arrow,
        defaultOpen = true }
    local function Display(open)
        if entry.open ~= nil and open ~= entry.open then view.SetHint(open and message or M.Tr("Your icons")) end
        entry.open = open
        view.scroll:SetShown(open)
        T.ApplyCollapseVisual(arrow, nil, open, true)
        if open then view.Refresh() end
    end
    function entry.SetOpenImmediate(open)
        open = open == true or open == 1
        M.accordionState[key] = open
        Display(open)
        return true
    end
    hint._msuf2SkipHistoryCheckpoint = true
    hint:SetScript("OnClick", function() entry.SetOpenImmediate(not entry.open) end)
    W.RegisterSectionToggle(entry, P.ctx, "Your icons")
    function P.OpenStrip()
        if M.accordionState[key] == false then M.accordionState[key] = nil end
        if not entry.open then Display(true) end
    end
    Display(true)
    view.host._msuf2SectionId = id
    view.host._msuf2CollapsibleEntry = entry
    P.ctx.entry.sections[id] = view.host
    local function Open()
        P.Show("skins")
        if not entry.open then entry.SetOpenImmediate(true) end
        return hint
    end
    M.SetSectionEnsureVisible(entry, Open)
    M.SetSearchTargetPrepare(view.host, Open)
    M.SetSearchTargetPrepare(hint, Open)
end

local function PaintRow(sample, trial)
    if not (A3.IconShape and A3.ApplyIconStyleSkinned) then return end
    local shape, style = SampleStyle(sample.key, trial)
    for _, icon in ipairs(sample.icons) do PaintIcon(icon, SAMPLE, shape, style) end
end

local function BuildStrip(P)
    P.samples = {}
    local function Paint(view)
        local y = 16
        for _, sample in ipairs(P.samples) do
            local top = max(16, ceil(sample.label:GetStringHeight())) + 10
            if sample.rowY ~= y or sample.iconTop ~= top then
                Place(sample, view.scene, 20, y, 440, top + SAMPLE)
                if sample.iconTop ~= top then
                    for n, icon in ipairs(sample.icons) do
                        icon:SetPoint("TOPLEFT", sample, "TOPLEFT", (n - 1) * (SAMPLE + GAP), -top)
                    end
                end
                sample.rowY, sample.iconTop = y, top
            end
            PaintRow(sample)
            y = y + top + SAMPLE + 34
        end
        return 480, y
    end
    P.preview = M.LooksPreview.Create(P.body, PAGE, Paint, "Click a group to give it its own skin")
    for g, group in ipairs(P.groups) do
        for n, row in ipairs(group.rows) do
            local spec = g == 1 and PRODUCTS[n] or areaByKey[row.key]
            if spec.icon then
                -- The group names where the icons are: "Auras (Buffs)" and "Player aura layout (Buffs)" read apart.
                local label = (g == 1 or #group.rows > 1) and M.Format("%s (%s)", group.title, SHORT[row.key] or row.label)
                    or group.title
                SampleRow(P, row, spec.icon, n == 1 and 8 or n == 2 and 5 or 4, label)
            end
        end
    end
    WireStrip(P)
end

local function AlphaSlider(P, section, label, x, y, width, key, default, reason)
    local slider
    slider = BindSlider(P.ctx, section, label, x, y, 0, 100, 1, width,
        function() return floor(((tonumber(Page.Color(key, default)[4]) or default[4]) * 100) + 0.5) end,
        function(value)
            local c = Page.Color(key, default)
            Skins().WriteDefault(key, { c[1] or default[1], c[2] or default[2], c[3] or default[3],
                (tonumber(value) or 100) / 100 })
            P.Queue(slider, reason)
        end,
        Meta("default-skin." .. key:lower() .. "-alpha", nil, "auras3.shared.iconSkinDefault." .. key))
    slider:HookScript("OnMouseUp", P.Flush)
    slider:HookScript("OnHide", P.Flush)
    return slider
end

local function ColorTarget(label, historyLabel, key, default, reason)
    return {
        label = label,
        historyLabel = historyLabel,
        getRGB = function()
            local c = Page.Color(key, default)
            return c[1] or default[1], c[2] or default[2], c[3] or default[3]
        end,
        setRGB = function(r, g, b)
            Skins().WriteDefault(key, { r, g, b, Page.Color(key, default)[4] or default[4] })
            Page.Apply(reason)
        end,
        defaultR = default[1], defaultG = default[2], defaultB = default[3],
    }
end

local function BuildLook(P, section, width, top)
    local ctx, col = P.ctx, max(140, floor((width - 68) / 2))
    local gloss = BindDropdown(ctx, section, "Gloss", 24, top, GLOSS_VALUES, col,
        function()
            local value = Page.Read("styleSkinGloss", nil)
            if value == nil then return "AUTO" end
            return value == true and "ON" or "OFF"
        end,
        { write = { keyOnly = true, call = function(key, value) Skins().WriteDefault(key, value) end,
            convert = function(value) if value == "ON" then return true elseif value == "OFF" then return false end end,
            after = function() Page.Apply("AURAS3_ICON_SKIN_GLOSS") end
        } --[[schema setter: J5.IconSkins.Gloss]] },
        Meta("default-skin.gloss", nil, "auras3.shared.iconSkinDefault.styleSkinGloss"))
    if M.AuraControls.AddTooltip then
        M.AuraControls.AddTooltip(gloss, "Skin gloss",
            "Draws the skin's highlight above the cooldown swipe. Strength sets how bright it is.")
    end
    AlphaSlider(P, section, "Gloss Strength (%)", 34 + col, top + 4, col, "styleSkinGlossColor",
        GLOSS_COLOR_DEFAULT, "AURAS3_ICON_SKIN_GLOSS_COLOR")
    AlphaSlider(P, section, "Skin Alpha (%)", 24, top - 56, col, "styleSkinColor", SKIN_COLOR_DEFAULT,
        "AURAS3_ICON_SKIN_COLOR")
    local own = BindSwitch(ctx, section, "Use Own Color", 34 + col, top - 60, col,
        function() return Page.Read("styleSkinColorOverride", false) == true end,
        { write = { keyOnly = true, call = function(key, value) Skins().WriteDefault(key, value) end,
            strictBoolean = true, after = function() Page.Apply("AURAS3_ICON_SKIN_COLOR") end
        } --[[schema setter: J5.IconSkins.OwnColor]] },
        Meta("default-skin.own-color", nil, "auras3.shared.iconSkinDefault.styleSkinColorOverride"))
    if M.AuraControls.AddTooltip then
        M.AuraControls.AddTooltip(own, "Own skin color",
            "Paints the skin's frames, metal and rings in the Skin Color from the three dots instead of their own colours. Shadows keep theirs.")
    end
    if W.AttachContextColorShortcut then
        W.AttachContextColorShortcut(section, {
            title = "Icon Skin Colors",
            scopeTag = "Shared",
            historySource = "menu:icon-skins-color",
            getTargets = function()
                return {
                    ColorTarget("Skin Color", "Aura icon skin color", "styleSkinColor", SKIN_COLOR_DEFAULT, "AURAS3_ICON_SKIN_COLOR"),
                    ColorTarget("Gloss Color", "Aura icon gloss color", "styleSkinGlossColor", GLOSS_COLOR_DEFAULT,
                        "AURAS3_ICON_SKIN_GLOSS_COLOR"),
                }
            end,
        })
    end
    return top - 104 -- Skin Alpha title, 24px label gap and 24px slider.
end

-- Try a skin on the sample icons only. The gallery, area providers and live
-- icons stay as they are until the selected row is committed.
local function BindSkinSample(P, dropdown, key)
    W.BindDropdownPreview(dropdown, function(value)
        if M.IsConfigCombatLocked() or not P.preview or not P.preview.host:IsVisible() then return end
        local id = value == DEFAULT and Page.DefaultSkin() or value
        for _, sample in ipairs(P.samples) do
            if not key or sample.key == key then
                local trial = id
                if not key and value and (not Page.AreaAvailable(sample.key)
                    or value == CUSTOM and Page.ProductSkin(sample.key) ~= DEFAULT) then trial = nil end
                PaintRow(sample, trial)
                if key then return end
            end
        end
    end)
end

local function BuildDefault(P, b, section)
    local width = section._msuf2Width
    -- Keep the searchable keyboard picker as the binding for every picture.
    P.skinDropdown = BindDropdown(P.ctx, section, "Skin", 24, -18, Skins().MenuItems, width - 48,
        Page.DefaultSkin, Page.SelectDefault, Meta("default-skin.skin", nil, "auras3.shared.iconSkinDefault.styleSkin"),
        { searchable = true })
    BindSkinSample(P, P.skinDropdown)
    section.fields[1].full = 48
    section._msuf2CursorY = BuildLook(P, section, width, -80)
    b:FinishSection(section, 14)
end

local function NearestRow(P)
    return floor(P.galleryScroll:GetVerticalScroll() / P.rowStep + 0.5)
end

local function LayoutTiles(P, width, y, available)
    local cols = max(1, floor((width + GAP) / (108 + GAP)))
    local cell = floor((width + GAP) / cols) - GAP
    local size, caption = width >= 680 and 74 or TILE, 0
    local n = P.tileCount or 0
    local rebuild = n == 0 or P.tileWidth ~= width or P.tileFamily ~= P.family
    if rebuild then
        n, P.tileCount = 0, 0
        P.grid:SetWidth(width)
        for _, tile in ipairs(P.tiles) do
            local shown = P.family == "ALL" or tile.skinId == CUSTOM or tile.family == P.family
            tile:SetShown(shown)
            if shown then
                tile._msuf2Label:SetWidth(cell - 12)
                tile.size = size
                tile.icon:SetSize(size, size)
                n = n + 1
                P.filteredTiles[n] = tile
            end
        end
    end
    -- Text can reflow with a new font even if the frame size is unchanged.
    for i = 1, n do
        caption = max(caption, ceil(P.filteredTiles[i]._msuf2Label:GetStringHeight()))
    end
    -- Share spare height between complete rows, with room for the tallest wrapped caption.
    local content = size + 12 + caption
    local minimum = max(132, content + 24) + GAP
    local rows = max(1, floor((available + GAP) / minimum))
    local step = max(minimum, floor((available + GAP) / rows))
    local viewport = rows * step - GAP
    local scroll = P.galleryScroll
    if not rebuild and P.tileY == y and P.rowStep == step and P.tileViewport == viewport and P.tileCaption == caption then
        return viewport
    end
    P.tileCount = 0
    local row = P.rowStep and P.rowStep ~= step and NearestRow(P)
    Place(scroll, P.skins, 0, y, width, viewport)
    local inset = floor((step - GAP - content) / 2)
    for i = 1, n do
        local tile = P.filteredTiles[i]
        tile.offset = floor((i - 1) / cols) * step
        Place(tile, P.grid, (i - 1) % cols * (cell + GAP), tile.offset, cell, step - GAP)
        tile.icon:SetPoint("TOP", tile, "TOP", 0, -inset)
    end
    P.tileWidth, P.tileFamily, P.tileY, P.tileCaption = width, P.family, y, caption
    P.grid:SetHeight(max(1, ceil(n / cols) * step - GAP))
    scroll:_msuf2RefreshScrollBar()
    if row then scroll:SetVerticalScroll(row * step) end
    P.rowStep, P.tileColumns, P.tileCount, P.tileViewport = step, cols, n, viewport
    return viewport
end

-- Keep the full grid for keyboard focus and search. Only create skin layers for rows in view,
-- including the incoming row during a smooth wheel movement.
local function PaintVisibleTiles(P, look)
    local scroll, stamp = P.galleryScroll, P.galleryStamp
    if not stamp or P.tileCount == 0 or not M.EditorPreview.Shown(scroll) or M.IsConfigCombatLocked() then return end
    local y = max(0, M.AccessibleNumber(scroll:GetVerticalScroll(), 0))
    local first = floor(y / P.rowStep) * P.tileColumns + 1
    local last = min(P.tileCount, ceil((y + P.tileViewport) / P.rowStep) * P.tileColumns)
    for i = first, last do
        local tile = P.filteredTiles[i]
        if tile.paintedStamp ~= stamp or tile.paintedSize ~= tile.size then
            tile.paintedStamp, tile.paintedSize = stamp, tile.size
            look = look or Page.Look()
            Page.PaintSample(tile.icon, nil, tile.size, tile.skinId, look)
        end
    end
end

local function BuildGallery(P)
    local parent = P.skins
    parent._msuf2SectionId = "icon_skins_default"
    P.title = T.Font(parent, "GameFontNormalHuge", "Pick a frame for your icons", T.colors.title, "heading")
    P.line = T.Font(parent, "GameFontHighlight", "One click changes the icons on all your bars and frames.", T.colors.muted, "body")
    local values = {}
    for i, family in ipairs(FAMILIES) do
        values[i] = { value = family, text = family == "ALL" and "All" or family, width = 38 }
    end
    local width = parent:GetWidth() - 12
    P.familyBar = Row(P.ctx, parent, { "segment", nil, nil, { "Family", values, width, { wrap = true } }, { 0, -26, width },
        get = function() return P.family end,
        customSetReason = "Changes only the gallery filter.", set = function(value)
            P.family = value
            P.tileCount = 0
            P.galleryScroll:SetVerticalScroll(0)
            P.Refresh()
        end,
        meta = Meta("default-skin.family", "ephemeral") })
    P.familyBar._msuf2Title:Hide()
    P.galleryScroll, P.grid = M.EditorShellPanels.ScrollPanel(parent, 0)
    P.galleryScroll._msuf2SnapScroll = function(target, delta)
        local round = delta < 0 and ceil or floor
        return round(target / P.rowStep) * P.rowStep
    end
    local function SnapToRow()
        if P.rowStep then P.galleryScroll:SetVerticalScroll(NearestRow(P) * P.rowStep) end
    end
    P.galleryScroll._msuf2ScrollBar:HookScript("OnMouseUp", SnapToRow)
    P.galleryScroll:HookScript("OnShow", SnapToRow)
    P.galleryScroll:HookScript("OnVerticalScroll", function() PaintVisibleTiles(P) end)
    P.tiles, P.filteredTiles = {}, {}
    local list = Skins().MenuItems()
    for n = 1, #list do
        local item = list[n % #list + 1] -- No skin is the first dropdown item and the last picture.
        local name = item.value == CUSTOM and "No border" or item.text
        local tile = M.EditorTiles.Picture(P.grid, name, 138)
        tile.skinId, tile.family = item.value, item.family
        tile.icon = NewIcon(tile, ART[(n - 1) % 6 + 1], TILE)
        local label = tile._msuf2Label
        label:ClearAllPoints()
        label:SetPoint("TOP", tile.icon, "BOTTOM", 0, -12)
        label:SetNonSpaceWrap(true)
        label:SetJustifyH("CENTER")
        M.MarkRuntimeControlComponent(tile, P.skinDropdown)
        tile:SetScript("OnClick", function()
            P.OpenStrip()
            P.skinDropdown._msuf2OnValueChanged(item.value)
        end)
        P.tiles[n] = tile
    end
    P.where = T.Font(parent, "GameFontNormal", "Where do you want it?", T.colors.title, "section")
    P.explain = T.Font(parent, "GameFontHighlightSmall", "Everything follows this skin until you give it its own.", T.colors.muted, "control")
    P.customize = M.LooksPage.DetailButton(parent, "For all icon skins", "border size, color, shine, icon shape", function() P.Show("look") end)
end

-- A tile shows its own skin in the shared look: a pick only moves the highlight, a look change repaints the art.
local function LookStamp(look)
    local c, g = look.styleSkinColor, look.styleSkinGlossColor
    return table.concat({ tostring(look.styleSkinColorOverride), tostring(look.styleSkinGloss),
        c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 1, g[1] or 0, g[2] or 0, g[3] or 0, g[4] or 1 }, ",")
end
local function RefreshGallery(P)
    local selected = Page.DefaultSkin()
    if P.gallerySelection ~= selected then
        for _, tile in ipairs(P.tiles) do
            if not P.gallerySelection or tile.skinId == selected or tile.skinId == P.gallerySelection then
                tile:SetActive(tile.skinId == selected)
            end
        end
        P.gallerySelection = selected
    end
    local look = Page.Look()
    P.galleryStamp = LookStamp(look)
    PaintVisibleTiles(P, look)
end

--- The groups of "Where it applies": MSUF's aura types, then each module's
--- areas under their own header, ordered by spec.order.
local function AreaGroups()
    local first = { title = "Auras", rows = {} }
    for i = 1, #PRODUCTS do first.rows[i] = { key = PRODUCTS[i].kind, label = PRODUCTS[i].label } end
    local groups, byTitle = { first }, {}
    for i = 1, #areas do
        local spec = areas[i]
        local group = byTitle[spec.group]
        if not group then
            group = { title = spec.group, rows = {} }
            byTitle[spec.group] = group
            groups[#groups + 1] = group
        end
        group.rows[#group.rows + 1] = { key = spec.key, label = spec.label, order = spec.order or i }
    end
    for i = 2, #groups do table.sort(groups[i].rows, function(a, c) return a.order < c.order end) end
    return groups
end

local function BuildAreaRow(P, section, row, y, width)
    local key = row.key
    local dropdown = BindDropdown(P.ctx, section, row.label, 24, y, function() return Page.ProductValues(key) end,
        width - 48, function() return Page.ProductSkin(key) end,
        function(value) Page.SelectProduct(key, value) end, Meta("where-it-applies." .. key:lower(), nil,
            not areaByKey[key] and "auras3.shared.appearanceIconStyles." .. key .. ".styleSkin" or nil))
    BindSkinSample(P, dropdown, key)
    if M.AuraControls.AddTooltip then
        M.AuraControls.AddTooltip(dropdown, "Icon skin",
            "No skin keeps your own border and shadow. Changes made in combat apply when combat ends.")
    end
    local area = areaByKey[key]
    if area and area.available then
        W.SetControlDisabledReason(dropdown, function()
            local available, reason = Page.AreaAvailable(key)
            if available then return nil end
            return reason
        end)
        M.TrackRefresh(P.ctx, function() W.SetControlEnabled(dropdown, (Page.AreaAvailable(key))) end)
    end
    section.fields[#section.fields].full = 48
    section.fields[#section.fields].y = nil
    return dropdown
end

local function NormalizeAreaFilter(text)
    local norm = M.Search and M.Search.Text and M.Search.Text.NormalizeSearchText
    if norm then return norm(text) end
    return tostring(text or ""):lower():gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
end

local function AreaRowMatches(row, words)
    if #words == 0 then return true end
    -- The saved choice as its dropdown names it: the dropdown's own text may not have refreshed yet.
    local own = Page.ProductSkin(row.key)
    local selected = own == DEFAULT and M.Format("Same as default skin (%s)", Page.SkinName(Page.DefaultSkin()))
        or Page.SkinName(own)
    local haystack = row.baseSearch
    if selected ~= "" then haystack = haystack .. " " .. NormalizeAreaFilter(selected) end
    for i = 1, #words do
        if not haystack:find(words[i], 1, true) then return false end
    end
    return true
end

local function CreateAreaSearchBox(section, width, onFilter)
    local search = PixelLayoutRegion(CreateFrame("EditBox", nil, section, "InputBoxScriptTemplate"))
    search:SetPoint("TOPLEFT", section, "TOPLEFT", 24, -14)
    search:SetSize(max(180, width - 48), 26)
    search:SetFontObject(GameFontHighlightSmall)
    search:SetAutoFocus(false)
    search:SetAltArrowKeyMode(false)
    search:SetMaxLetters(80)
    search:SetTextInsets(26, 26, 0, 0)
    search:EnableMouse(true)
    T.SkinEditBox(search)
    T.StyleFontString(search, T.colors.text, 0, "control")
    if M.SkipHistoryCheckpoint then M.SkipHistoryCheckpoint(search) end

    local icon = PixelLayoutRegion(search:CreateTexture(nil, "OVERLAY"))
    icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    icon:SetSize(12, 12)
    icon:SetPoint("LEFT", search, "LEFT", 8, 0)
    icon:SetVertexColor(T.colors.muted[1], T.colors.muted[2], T.colors.muted[3], 0.85)

    local placeholder = T.Font(search, "GameFontDisableSmall", "",
        T.colors.searchPlaceholder or T.colors.muted, "control")
    T.SetTranslatedText(placeholder, M.Tr("Search") .. "...")
    placeholder:SetPoint("LEFT", search, "LEFT", 26, 0)
    placeholder:SetPoint("RIGHT", search, "RIGHT", -26, 0)
    placeholder:SetJustifyH("LEFT")
    placeholder:SetWordWrap(false)

    local clear = T.Button(search, "", 20, 20, { history = false, noSearch = true })
    if M.SkipHistoryCheckpoint then M.SkipHistoryCheckpoint(clear) end
    clear:SetPoint("RIGHT", search, "RIGHT", -3, 0)
    clear:SetText("×", true)
    clear:Hide()
    clear:SetScript("OnClick", function()
        search:SetText("")
        search:SetFocus()
    end)

    search:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then self:SetFocus() end
    end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        placeholder:SetShown(text == "")
        clear:SetShown(text ~= "")
        onFilter(text)
    end)
    return search
end

local function ApplyAreaFilter(P, b, section, groups, empty, footer, query)
    local norm = NormalizeAreaFilter(query)
    if P.areaFilterNorm == norm then return end
    P.areaFilterNorm = norm
    local words = {}
    for word in norm:gmatch("%S+") do words[#words + 1] = word end
    local y, anyShown = -76, false
    for i = 1, #groups do
        local group, groupShown = groups[i], false
        local headerY = y
        for j = 1, #group.rows do
            local row = group.rows[j]
            local shown = AreaRowMatches(row, words)
            W.SetControlShown(row.dropdown, shown)
            if shown then
                if not groupShown then
                    groupShown = true
                    anyShown = true
                    y = y - 28
                end
                W.MoveWidget(row.dropdown, section, 24, y)
                y = y - 52
            end
        end
        group.header:SetShown(groupShown)
        if groupShown then
            group.header:ClearAllPoints()
            group.header:SetPoint("TOPLEFT", section, "TOPLEFT", 24, headerY)
        end
    end
    empty:SetShown(not anyShown)
    footer:SetShown(anyShown)
    if not anyShown then
        local trimmed = tostring(query or ""):gsub("^%s+", ""):gsub("%s+$", "")
        T.SetTranslatedText(empty, trimmed ~= ""
            and M.Format("No results for \"%s\".", (trimmed:gsub("|", "||"))) or M.Tr("No results"))
        section._msuf2CursorY = -96
    else
        footer:ClearAllPoints()
        footer:SetPoint("TOPLEFT", section, "TOPLEFT", 24, y)
        section._msuf2CursorY = y - 16
    end
    b:FinishSection(section, 14)
end

local function AreasHeight(groups)
    local height = 106
    for i = 1, #groups do height = height + 28 + #groups[i].rows * 52 end
    return height
end

local function BuildAreas(P, b, section)
    local groups = P.groups
    local width = section._msuf2Width or b.width or 720
    P.areaFilterNorm = nil
    local empty, footer
    function P.ClearAreaFilter()
        if not P.areaSearch then return true end
        if (P.areaSearch:GetText() or "") ~= "" then P.areaSearch:SetText("") end
        ApplyAreaFilter(P, b, section, groups, empty, footer, "")
        if P.areaSearch.HasFocus and P.areaSearch:HasFocus() then P.areaSearch:ClearFocus() end
        return true
    end
    P.areaSearch = CreateAreaSearchBox(section, width, function(text)
        ApplyAreaFilter(P, b, section, groups, empty, footer, text)
    end)
    -- A skin picked since the filter ran changes which rows match it.
    function P.RefilterAreas()
        local text = P.areaSearch:GetText() or ""
        if text == "" then return end
        P.areaFilterNorm = nil
        ApplyAreaFilter(P, b, section, groups, empty, footer, text)
    end
    local note = W.Text(section, "No skin keeps the icons' own border and shadow.", 24, -50, width - 48, T.colors.muted)
    empty = W.Text(section, "", 24, -76, width - 48, T.colors.muted)
    empty:Hide()
    local y = -76
    for i = 1, #groups do
        local group = groups[i]
        local groupSearch = group.title .. " " .. M.Tr(group.title)
        group.header = W.Text(section, group.title, 24, y, width - 48, T.colors.accent or T.colors.text)
        y = y - 28
        for j = 1, #group.rows do
            local row = group.rows[j]
            row.baseSearch = NormalizeAreaFilter(groupSearch .. " " .. row.label .. " " .. M.Tr(row.label))
            row.dropdown = BuildAreaRow(P, section, row, y, width)
            y = y - 52
        end
    end
    footer = W.Text(section, "Changes made in combat apply when combat ends.", 24, y, width - 48, T.colors.muted)
    P.areaText = { note, empty, footer }
    for _, group in ipairs(groups) do P.areaText[#P.areaText + 1] = group.header end
    ApplyAreaFilter(P, b, section, groups, empty, footer, "")
end

local function NewPageState(ctx)
    local P = { ctx = ctx, family = "ALL" }
    -- Slider drags repaint the menu only; one runtime apply follows on release,
    -- or after a short pause for wheel and text input.
    function P.Queue(slider, reason)
        P.pending = reason
        if P.timer then P.timer:Cancel() end
        P.timer = nil
        if P.preview then P.preview.Refresh() end
        if slider and slider._msuf2SliderActive then
            P.dragSlider = slider
            return
        end
        P.dragSlider = nil
        local timers = M.MenuTimer or C_Timer
        P.timer = timers.NewTimer(M.AURA_ICON_STYLE_APPLY_DELAY or 0.18, function()
            P.timer = nil
            P.Flush()
        end)
    end
    function P.Flush()
        if P.timer then P.timer:Cancel() end
        P.timer = nil
        local reason = P.pending
        P.pending = nil
        if reason then Page.Apply(reason) end
    end
    -- The menu timer drops its callback once the combat lock engages, and a
    -- menu hide cancels it; either leaves the apply pending. The page's OnHide
    -- and refresh hand it over, never under the combat lock. A refresh leaves
    -- a live timer (a menu task stays active until it runs) and a drag alone.
    function P.FlushStranded(onHide)
        if not P.pending or M.IsConfigCombatLocked() then return end
        if not onHide then
            local timer, drag = P.timer, P.dragSlider
            if timer and timer.active ~= false then return end
            if drag and drag._msuf2SliderActive then return end
        end
        P.Flush()
    end
    return P
end

local function BuildTrinketShape(P, b, section)
    local function SetShape(value)
        M.ControlSchema.SetUnit("arenaTrinket", "arena", "trinketShape", value, "MSUF2_ARENA_TRINKET", "dropdown")
        M.RequestRefresh(P.ctx, "trinket-shape")
    end
    local meta = M.UnitPage.SettingMeta(P.ctx, "trinket_shape", "arena", "trinketShape")
    BindDropdown(P.ctx, section, "Icon shape", 24, -20, M.IconShapeValues(), max(260, (b.width or 720) - 220),
        function() return M.UnitPage.GetConf("arena").trinketShape or RECTANGLE end, SetShape, meta)
    section.fields[1].full = 48
    local reset = W.Button(section, "Reset section", 150)
    section.reset = reset
    W.MoveWidget(reset, section, 24, -78)
    reset:SetScript("OnClick", function() SetShape(RECTANGLE) end)
end

local CAST_SHAPE_ROWS = {
    { unit = "player", label = "Player", prefix = "castbarPlayer", key = "castbarPlayerIconShape" },
    { unit = "target", label = "Target", prefix = "castbarTarget", key = "castbarTargetIconShape" },
    { unit = "focus", label = "Focus", prefix = "castbarFocus", key = "castbarFocusIconShape" },
    { unit = "boss", label = "Boss", prefix = "bossCast", key = "bossCastIconShape" },
    { unit = "arena", label = "Arena", prefix = "arenaCast", key = "arenaCastIconShape" },
}

local function CastShapeReason(row)
    local general = M.GetGeneralDB()
    local backend = MSUF.Castbars.Backend.Resolve(row.unit, general)
    if backend == "HIDE" then
        return M.Format("%s castbar is off. Turn it on to use the MSUF castbar.", M.Tr(row.label))
    end
    if backend ~= "MSUF" then
        return M.Format("%s castbar uses Blizzard. Select MSUF to adjust castbar layout and text behavior.", M.Tr(row.label))
    end
    if not MSUF.Castbars.Visuals.ShowIconForUnit(general, row.unit, row.prefix) then
        return M.Format("%s castbar icon is off. Turn on Show icon to change its shape.", M.Tr(row.label))
    end
end

local function CastShapeCount()
    local count = 0
    for _, row in ipairs(CAST_SHAPE_ROWS) do if MSUF.Client.SupportsUnit(row.unit) then count = count + 1 end end
    return count
end

local function BuildCastbarShapes(P, b, section)
    local width, y = section._msuf2Width or b.width or 720, -20
    for _, row in ipairs(CAST_SHAPE_ROWS) do
        if MSUF.Client.SupportsUnit(row.unit) then
            local function SetShape(value)
                M.SetGeneralValue(row.key, value, "MSUF2_CASTBAR_ICON_SHAPE", { castbar = true, preview = true })
                M.RequestRefresh(P.ctx, "castbar-shape")
            end
            local meta = Meta("castbar_shape." .. row.unit)
            meta.settingKey, meta.scope = "general." .. row.key, row.unit
            meta.keywords = { "Castbar", "Icon Shape", row.label }
            local dropdown = BindDropdown(P.ctx, section, row.label, 24, y, M.IconShapeValues(), max(140, width - 170),
                function() return MSUF.Castbars.Visuals.IconShape(M.GetGeneralDB(), row.prefix) end, SetShape, meta)
            local reset = W.Button(section, "Reset", 90)
            local field = section.fields[#section.fields]
            field.full, field.reset = 170, reset
            W.MoveWidget(reset, section, max(176, width - 114), y - 18)
            reset:SetScript("OnClick", function() SetShape(RECTANGLE) end)
            W.SetControlsDisabledReason({ dropdown, reset }, function() return CastShapeReason(row) end)
            M.TrackRefresh(P.ctx, M.BindGateGroup(P.ctx, nil, {
                { controls = { dropdown, reset }, on = function() return CastShapeReason(row) == nil end },
            }))
            y = y - 60
        end
    end
end

local function BuildFocusShape(P, b, section)
    local function SetShape(value)
        if M.SetGeneralValue("focusKickIconShape", value, "MSUF2_FOCUS_KICK_SHAPE", { castbar = true, preview = true }) then
            M.GlobalPage.ApplyFocusKickOptions()
        end
        M.RequestRefresh(P.ctx, "focus-kick-shape")
    end
    local meta = Meta("focus_kick_shape")
    meta.settingKey, meta.keywords = "general.focusKickIconShape", { "Focus interrupt tracker", "Icon Shape" }
    local dropdown = BindDropdown(P.ctx, section, "Icon shape", 24, -20, M.IconShapeValues(), max(140, (b.width or 720) - 220),
        function() return A3.IconShape.Resolve(M.GetGeneralDB().focusKickIconShape) end, SetShape, meta)
    section.fields[1].full = 48
    local reset = W.Button(section, "Reset section", 140)
    section.reset = reset
    W.MoveWidget(reset, section, 24, -78)
    reset:SetScript("OnClick", function() SetShape(RECTANGLE) end)
    local function Enabled() return M.GetGeneralDB().enableFocusKickIcon == true end
    W.SetControlsDisabledReason({ dropdown, reset }, W.TurnOnReason("Focus interrupt tracker", Enabled))
    M.TrackRefresh(P.ctx, M.BindGateGroup(P.ctx, nil, { { controls = { dropdown, reset }, on = Enabled } }))
end

-- Your border and shadow are in use while any icon type draws without a skin (No skin, or a skin that does not fit its shape).
local function CustomBorderActive()
    for i = 1, #PRODUCTS do if not Page.SkinDraws(PRODUCTS[i].kind) then return true end end
    for i = 1, #areas do if not Page.SkinDraws(areas[i].key) then return true end end
    return false
end
Page.CustomBorderActive = CustomBorderActive
function Page.CustomBorderReason()
    if not CustomBorderActive() then
        return M.Format("Skin: %s", Page.SkinName(Page.EffectiveSkin("buff")))
            .. "\n" .. M.Tr("Icon Skins") .. " > " .. M.Tr("Where it is used")
            .. "\n" .. M.Tr("No skin keeps the icons' own border and shadow.")
    end
end

local function BuildCustomLook(P, b, section)
    local ctx = P.ctx
    local width = section._msuf2Width or b.width or 720
    local col = max(140, floor((width - 68) / 2))
    local BORDER_DEFAULT = { 0, 0, 0, 1 }
    local SHADOW_DEFAULT = { 0, 0, 0, 0.8 }
    section.note = W.Text(section, "No border uses your own border and shadow.", 24, -16, width - 48, T.colors.muted)
    local y = -50
    local shapeDrop = BindDropdown(ctx, section, "Icon shape (all icon types)", 24, y, M.AURA_ICON_SHAPE_VALUES, width - 48,
        function() return A3.IconShape.AtStrength(Model.ReadSharedAppearanceIconShape("buff"), 3) end,
        function(value)
            if Model.WriteAllSharedAppearanceIconShape then
                if not Model.WriteAllSharedAppearanceIconShape(value or RECTANGLE) then return end
            else
                Model.WriteSharedAppearanceIconShape("buff", value or RECTANGLE)
            end
            Page.Apply("AURAS3_ICON_SHAPE")
        end,
        Meta("custom-look.icon-shape", nil, "auras3.shared.appearanceIconShapes.buff"))
    section.fields[1].full = 48
    y = y - 58
    local borderOn = BindSwitch(ctx, section, "Icon border", 24, y, col,
        function() return Model.ReadSharedAppearanceBool("buff", "styleBorderEnabled", false) end,
        function(value)
            if Model.WriteAllSharedAppearanceBool then Model.WriteAllSharedAppearanceBool("styleBorderEnabled", value == true)
            else Model.WriteSharedAppearanceBool("buff", "styleBorderEnabled", value == true) end
            Page.Apply("AURAS3_ICON_STYLE_BORDER")
        end,
        Meta("custom-look.border-enabled", nil, "auras3.shared.appearanceIconStyles.buff.styleBorderEnabled"))
    local shadowOn = BindSwitch(ctx, section, "Icon shadow", 34 + col, y, col,
        function() return Model.ReadSharedAppearanceBool("buff", "styleShadowEnabled", false) end,
        function(value)
            if Model.WriteAllSharedAppearanceBool then Model.WriteAllSharedAppearanceBool("styleShadowEnabled", value == true)
            else Model.WriteSharedAppearanceBool("buff", "styleShadowEnabled", value == true) end
            Page.Apply("AURAS3_ICON_STYLE_SHADOW")
        end,
        Meta("custom-look.shadow-enabled", nil, "auras3.shared.appearanceIconStyles.buff.styleShadowEnabled"))
    y = y - 48
    local borderStyle = BindDropdown(ctx, section, "Border style", 24, y, function() return Model.BorderStyleValues() end, col,
        function() return Model.ReadSharedAppearanceBorderStyle("buff") end,
        function(value)
            if Model.WriteAllSharedAppearanceBorderStyle then
                if not Model.WriteAllSharedAppearanceBorderStyle(value) then return end
            else
                Model.WriteSharedAppearanceBorderStyle("buff", value)
            end
            Page.Apply("AURAS3_ICON_STYLE_BORDER")
        end,
        Meta("custom-look.border-style", nil, "auras3.shared.appearanceIconStyles.buff.styleBorderStyle"))
    local borderThick
    borderThick = BindSlider(ctx, section, "Border thickness", 34 + col, y + 4, 1, 8, 1, col,
        function() return Model.ReadSharedAppearanceNumber("buff", "styleBorderThickness", 1, 1, 8) end,
        function(value)
            local v = tonumber(value) or 1
            if Model.WriteAllSharedAppearanceValue then Model.WriteAllSharedAppearanceValue("styleBorderThickness", v)
            else Model.WriteSharedAppearanceValue("buff", "styleBorderThickness", v) end
            P.Queue(borderThick, "AURAS3_ICON_STYLE_BORDER")
        end,
        Meta("custom-look.border-thickness", nil, "auras3.shared.appearanceIconStyles.buff.styleBorderThickness"))
    borderThick:HookScript("OnMouseUp", P.Flush)
    borderThick:HookScript("OnHide", P.Flush)
    y = y - 58
    local borderAlpha
    borderAlpha = BindSlider(ctx, section, "Border opacity (%)", 24, y + 4, 0, 100, 1, col,
        function()
            local c = Model.ReadSharedAppearanceValue("buff", "styleBorderColor", BORDER_DEFAULT)
            return floor(((tonumber(type(c) == "table" and c[4] or 1) or 1) * 100) + 0.5)
        end,
        function(value)
            Model.WriteAllSharedAppearanceColor("styleBorderColor", BORDER_DEFAULT, nil, nil, nil, (tonumber(value) or 100) / 100)
            P.Queue(borderAlpha, "AURAS3_ICON_STYLE_BORDER_COLOR")
        end,
        Meta("custom-look.border-alpha", nil, "auras3.shared.appearanceIconStyles.buff.styleBorderColor"))
    borderAlpha:HookScript("OnMouseUp", P.Flush)
    borderAlpha:HookScript("OnHide", P.Flush)
    local shadowSize
    shadowSize = BindSlider(ctx, section, "Shadow size", 34 + col, y + 4, 1, 16, 1, col,
        function() return Model.ReadSharedAppearanceNumber("buff", "styleShadowSize", 4, 1, 16) end,
        function(value)
            local v = tonumber(value) or 4
            if Model.WriteAllSharedAppearanceValue then Model.WriteAllSharedAppearanceValue("styleShadowSize", v)
            else Model.WriteSharedAppearanceValue("buff", "styleShadowSize", v) end
            P.Queue(shadowSize, "AURAS3_ICON_STYLE_SHADOW")
        end,
        Meta("custom-look.shadow-size", nil, "auras3.shared.appearanceIconStyles.buff.styleShadowSize"))
    shadowSize:HookScript("OnMouseUp", P.Flush)
    shadowSize:HookScript("OnHide", P.Flush)
    y = y - 58
    local shadowAlpha
    shadowAlpha = BindSlider(ctx, section, "Shadow opacity (%)", 24, y + 4, 0, 100, 1, col,
        function()
            local c = Model.ReadSharedAppearanceValue("buff", "styleShadowColor", SHADOW_DEFAULT)
            return floor(((tonumber(type(c) == "table" and c[4] or 0.8) or 0.8) * 100) + 0.5)
        end,
        function(value)
            Model.WriteAllSharedAppearanceColor("styleShadowColor", SHADOW_DEFAULT, nil, nil, nil, (tonumber(value) or 80) / 100)
            P.Queue(shadowAlpha, "AURAS3_ICON_STYLE_SHADOW_COLOR")
        end,
        Meta("custom-look.shadow-alpha", nil, "auras3.shared.appearanceIconStyles.buff.styleShadowColor"))
    shadowAlpha:HookScript("OnMouseUp", P.Flush)
    shadowAlpha:HookScript("OnHide", P.Flush)
    local SkinReason = Page.CustomBorderReason
    local function BorderEnabled() return CustomBorderActive() and Model.ReadSharedAppearanceBool("buff", "styleBorderEnabled", false) end
    local function ShadowEnabled() return CustomBorderActive() and Model.ReadSharedAppearanceBool("buff", "styleShadowEnabled", false) end
    W.SetControlsDisabledReason({ borderOn, shadowOn }, SkinReason)
    W.SetControlsDisabledReason({ borderStyle, borderThick, borderAlpha },
        W.ReasonChain(SkinReason, W.TurnOnReason("Icon Border", function() return Model.ReadSharedAppearanceBool("buff", "styleBorderEnabled", false) end)))
    W.SetControlsDisabledReason({ shadowSize, shadowAlpha },
        W.ReasonChain(SkinReason, W.TurnOnReason("Icon Shadow", function() return Model.ReadSharedAppearanceBool("buff", "styleShadowEnabled", false) end)))
    M.TrackRefresh(ctx, M.BindGateGroup(ctx, nil, {
        { controls = { shapeDrop }, on = function() return true end },
        { controls = { borderOn, shadowOn }, on = CustomBorderActive },
        { controls = { borderStyle, borderThick, borderAlpha }, on = BorderEnabled },
        { controls = { shadowSize, shadowAlpha }, on = ShadowEnabled },
    }))
    if W.AttachContextColorShortcut and M.AurasParts and M.AurasParts.IconStyleColorOptions then
        local options = M.AurasParts.IconStyleColorOptions("all", function() P.preview.Refresh() end)
        options.tooltipText = function(button) return button.reason or "Open the colors used in this area." end
        W.AttachContextColorShortcut(section, options)
        section.skinReason = SkinReason
    end
    section._msuf2CursorY = y - 50
    b:FinishSection(section, 14)
end

-- A group of registered rows is one shortcut. A mixed group, like a row with an
-- override, goes to its exact dropdown instead of overwriting individual choices.
local function ChipState(chip)
    local first, value, reason, own, mixed
    for _, row in ipairs(chip.rows) do
        local available, why = Page.AreaAvailable(row.key)
        if available then
            local current = Page.ProductSkin(row.key)
            if not first then first, value = row, current end
            if current ~= value then mixed = true end
            if current ~= DEFAULT and current ~= CUSTOM then own = own or row end
        else
            reason = reason or why
        end
    end
    return first, value, reason, own or (mixed and first), mixed
end

local function ClickChip(P, chip)
    if M.BlockCombatAction() then return end
    local first, value, _, target = ChipState(chip)
    if not first then return end
    if target then return P.RevealArea(target) end
    local pick = value == DEFAULT and CUSTOM or DEFAULT
    if #chip.rows == 1 then return first.dropdown._msuf2OnValueChanged(pick) end
    -- Ask before any row is written: taking a skin back does not bring back the shape it replaced.
    for _, row in ipairs(chip.rows) do
        local asks = areaByKey[row.key].asks
        if asks and Page.AreaAvailable(row.key) and asks(pick) then
            Page.SelectProduct(row.key, pick)
            return P.RevealArea(row)
        end
    end
    local asked
    M.CaptureHistory(M.Tr(chip.name), "menu:icon-skins:" .. first.key, function()
        local done = {}
        for _, row in ipairs(chip.rows) do
            if Page.AreaAvailable(row.key) then
                -- false: the module asks the player first (a bar without icon border). One question at a time and the
                -- group all or nothing: undo this click's rows and leave that row to its question.
                if areaByKey[row.key].write(pick) == false then
                    for i = #done, 1, -1 do areaByKey[done[i]].write(value) end
                    asked, done = row, {}
                    break
                end
                done[#done + 1] = row.key
            end
        end
        if pick == DEFAULT then
            for _, key in ipairs(done) do Page.MatchShape(key, Page.DefaultSkin()) end
        end
        Page.Apply("AURAS3_ICON_SKIN")
    end)
    if asked then P.RevealArea(asked) end
end

local function ChipTooltip(chip)
    local first, value, _, _, mixed = ChipState(chip)
    if not first then return end
    if mixed then return M.Tr("Mixed") end
    return value == DEFAULT and M.Tr("Same as default") or Page.SkinName(value)
end

local CHIP_TEXT = 36
local function BuildChips(P)
    P.chips = {}
    -- Use the menu checkbox art. The whole chip remains the only click and tooltip target.
    local function Layer(box, texture, size, level)
        local art = box:CreateTexture(nil, "ARTWORK", nil, level)
        art:SetTexture(texture)
        art:SetSize(size, size)
        art:SetPoint("CENTER", box, "CENTER")
        return art
    end
    local function Add(name, rows)
        local chip = T.Button(P.chipRow, name, 80, 30, { tab = true, noSearch = true, history = false, fontRole = "control" })
        chip.name, chip.rows = name, rows
        chip._msuf2Label:ClearAllPoints()
        chip._msuf2Label:SetPoint("LEFT", chip, "LEFT", CHIP_TEXT, 0)
        chip._msuf2Label:SetWordWrap(true)
        chip._msuf2Label:SetNonSpaceWrap(true)
        chip._msuf2Label:SetJustifyH("LEFT")
        chip.check = CreateFrame("Frame", nil, chip)
        chip.check:SetSize(23, 23)
        chip.check:SetPoint("LEFT", chip, "LEFT", 7, 0)
        chip.edge = Layer(chip.check, T.media.checkBoxEdge, 23, 0)
        chip.fill = Layer(chip.check, T.media.checkBoxFill, 21, 1)
        chip.mark = Layer(chip.check, T.media.checkTickMedium, 15, 2)
        chip.dash = T.PixelBarTexture(chip.check:CreateTexture(nil, "ARTWORK", nil, 2))
        chip.dash:SetSize(11, 3)
        chip.dash:SetPoint("CENTER")
        chip:SetScript("OnClick", function() ClickChip(P, chip) end)
        M.AddTooltip(chip, name, ChipTooltip, { hook = true })
        W.SetControlDisabledReason(chip, function() return chip.reason end)
        P.chips[#P.chips + 1] = chip
    end
    for n, group in ipairs(P.groups) do
        if n == 1 then
            for _, row in ipairs(group.rows) do Add(SHORT[row.key] or row.label, { row }) end
        else
            Add(group.title, group.rows)
        end
    end
end

local function LayoutChips(P, width)
    local x, y, rowHeight = 0, 0, 0
    for _, chip in ipairs(P.chips) do
        local first, value, reason, target, mixed = ChipState(chip)
        local active = first ~= nil and (value ~= CUSTOM or mixed == true)
        local label = chip._msuf2Label
        local text = M.Tr(chip.name)
        if target and not mixed then text = M.Format("%s (%s)", text, Page.SkinName(value)) end
        chip.reason = reason
        T.SetTranslatedText(label, text)
        W.SetControlEnabled(chip, first ~= nil)
        chip:SetActive(active)
        local checked = active and not mixed
        chip.mark:SetShown(checked)
        chip.dash:SetShown(mixed == true)
        local fill = active and T.colors.checkActive or T.colors.checkInactive
        local edge = active and T.colors.checkActiveEdge or T.colors.checkInactiveEdge
        if not first then fill, edge = T.colors.disabledSurface, T.colors.disabledEdge end
        chip.fill:SetVertexColor(fill[1], fill[2], fill[3], active and 0.98 or 0.8)
        chip.edge:SetVertexColor(edge[1], edge[2], edge[3], active and 0.88 or 1)
        local w = min(width, T.MeasureTabWidth(text, 40, label) + CHIP_TEXT - 7)
        if x > 0 and x + w > width then x, y, rowHeight = 0, y + rowHeight + 6, 0 end
        label:SetWidth(w - CHIP_TEXT - 8)
        local h = max(30, ceil(label:GetStringHeight()) + 8)
        Place(chip, P.chipRow, x, y, w, h)
        rowHeight = max(rowHeight, h)
        M.RefreshOwnedTooltip(chip)
        x = x + w + 6
    end
    return y + rowHeight
end

local function SizeText(label, parent, y, width, minimum)
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
    label:SetJustifyH("LEFT")
    label:SetWidth(width)
    return y + max(minimum, ceil(label:GetStringHeight()))
end

local function LayoutGallery(P, width, height)
    local parent = P.skins
    local y = SizeText(P.title, parent, 4, width, 24)
    y = SizeText(P.line, parent, y + 4, width, 16)
    W.MoveWidget(P.familyBar, parent, 0, -y - 8 + 24, width)
    P.familyBar._msuf2Title:Hide()
    y = y + 18 + P.familyBar:GetHeight()
    local chips = LayoutChips(P, width)
    local noteWidth = ceil(P.where:GetStringWidth()) + 10
    local wrap = noteWidth + P.explain:GetStringWidth() > width
    local note = wrap and 44 or 26
    local reserved = y + 16 + note + chips + 86
    local gridH = LayoutTiles(P, width - 12, y, height - reserved)
    height = max(height, reserved + gridH)
    local chipY = height - 86 - chips
    P.where:ClearAllPoints()
    P.where:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, note - chipY)
    P.explain:ClearAllPoints()
    P.explain:SetPoint("TOPLEFT", P.where, "TOPLEFT", wrap and 0 or noteWidth, wrap and -20 or -2)
    Place(P.chipRow, parent, 0, chipY, width, chips)
    Place(P.customize, parent, 0, height - 64, width, 64)
    return height
end

-- Reposition the original bound controls, including their labels and slider inputs, on retained-page resize.
local function SizeSection(section, width)
    local entry = section._msuf2CollapsibleEntry
    entry.outer:SetWidth(width)
    width = min(width, M.formContentMaxWidth or 980)
    section:SetWidth(width)
    section._msuf2Width = width
    local col = floor((width - 68) / 2)
    for _, field in ipairs(section.fields) do
        local x, w = field.right and 34 + col or 24, col
        if field.full then w = width - field.full end
        local widget = field.widget
        if widget._msuf2ControlKind == "toggle" then w = w - widget:GetWidth() - 12 end
        local y = field.y or widget._msuf2ContextLayoutY
        W.MoveWidget(widget, section, x, y, w)
        if field.reset then W.MoveWidget(field.reset, section, width - 114, y - 18) end
    end
    if section.note then section.note:SetWidth(width - 48) end
end

local function SizePanel(panel, width, height)
    local w = width - 18
    panel:SetSize(width, height)
    Place(panel.scroll, panel, 0, 0, w, height)
    panel.child:SetWidth(w)
    panel.builder.width = w
    for _, entry in ipairs(panel.builder.collapsibles) do SizeSection(entry.body, w) end
    panel.scroll:_msuf2RefreshScrollBar()
end

local function ShiftPair(P, blend)
    local panel, host = P[P.tab], P.preview.host
    if not panel or not P.body then return end
    local x = P.stacked and 0 or P.body:GetWidth() - panel:GetWidth()
    local px = P.stacked and 0 or P.body:GetWidth() - host:GetWidth()
    local y = P.stacked and P.body:GetHeight() - panel:GetHeight() or 0
    local py = P.stacked and P.body:GetHeight() - host:GetHeight() or 0
    panel:ClearAllPoints()
    host:ClearAllPoints()
    panel:SetPoint("TOPLEFT", P.body, "TOPLEFT", x * blend, -y * blend)
    host:SetPoint("TOPLEFT", P.body, "TOPLEFT", px * (1 - blend), -py * (1 - blend))
end

local function Layout(P)
    local ctx = P.ctx
    if not ctx._msuf2Building and (M.activeKey ~= PAGE or M.cache[PAGE] ~= ctx.entry) then return end
    -- Docking can raise the selection fill without changing the active tab.
    W.RefreshSelectionMotion(P.selector)
    local width = ctx.width - 24
    local _, visible = M.GetContentMetrics()
    local viewport = M.scrollFrame and M.scrollFrame:GetHeight() or 0
    if viewport > 0 then visible = min(viewport, visible) end
    local height = max(460, visible - 60)
    local settings, preview, left, right = M.LooksPage.Split(width)
    local stacked = M.EditorShell.Columns(width, true, nil, P.body).stacked or settings < 384
    local band = stacked and 274 or 0
    if stacked then settings, preview, left, right = width, width, 0, 0 end
    P.stacked, P.previewFirst = stacked, M.EditorShell.PreviewFirst()
    local panel = P[P.tab]
    Place(panel, P.body, left, band, settings, height)
    if P.tab == "skins" then
        height = LayoutGallery(P, settings, height)
        panel:SetHeight(height)
    else
        SizePanel(panel, settings, height)
        if panel == P.areas then
            local w = P.areaBody._msuf2Width - 48
            P.areaSearch:SetWidth(w)
            for _, line in ipairs(P.areaText) do line:SetWidth(w) end
        end
    end
    Place(P.preview.host, P.body, right, 0, preview, stacked and band - 12 or height)
    P.body:SetSize(width, height + band)
    P.resetPair()
    P.section:SetSize(ctx.width, height + band + 24)
    ctx:SetContentHeight(height + band + 60)
end

local function NewPanel(P, width)
    local panel = CreateFrame("Frame", nil, P.body)
    panel.scroll, panel.child = M.EditorShellPanels.ScrollPanel(panel, 0)
    panel.child:SetWidth(width)
    panel.builder = W.PageBuilder(P.ctx, { parent = panel.child, width = width, contentX = 0, onContentHeight = function(height)
        panel.child:SetHeight(height)
        panel.scroll:_msuf2RefreshScrollBar()
    end })
    return panel
end

local function SetCustomRows(P, reveal)
    local body = P.custom
    local enabled = CustomBorderActive()
    local shown = enabled or reveal == true
    body.note:SetShown(shown)
    local dots = body._msuf2ContextColorShortcut
    if dots then
        dots.reason = body.skinReason()
        dots:SetEnabled(enabled)
    end
    for n, field in ipairs(body.fields) do
        if n > 1 then W.SetControlShown(field.widget, shown) end
    end
    local shape = body.fields[1]
    shape.y = shown and -50 or -16
    W.MoveWidget(shape.widget, body, 24, shape.y, body._msuf2Width - 48)
    local bottom = shown and P.customBottom or -70
    if body._msuf2CursorY ~= bottom then
        body._msuf2CursorY = bottom
        P.look.builder:FinishSection(body, 14)
    end
end

local function Show(P, tab)
    if M.BlockCombatAction() then return end
    if P.tab ~= tab then
        P[P.tab]:Hide()
        P.tab = tab
        P[tab]:Show()
        if P[tab].scroll then P[tab].scroll:SetVerticalScroll(0) end
        P.selector:Refresh()
        M.scrollFrame:SetVerticalScroll(0)
    end
    P.revealCustom = nil
    if tab == "look" then SetCustomRows(P, false) end
    if tab == "areas" then P.RefilterAreas() end
    Layout(P)
    if tab == "skins" then RefreshGallery(P) end
end

local function Reveal(P, panel, section, widget)
    Show(P, panel == P.look and "look" or "areas")
    if section == P.areaBody then P.ClearAreaFilter() end
    if section == P.custom and widget ~= section.fields[1].widget then
        P.revealCustom = true
        SetCustomRows(P, true)
    end
    local entry = section._msuf2CollapsibleEntry
    entry.SetOpenImmediate(true)
    local _, _, _, _, y = entry.outer:GetPoint()
    local offset = widget and widget._msuf2ContextLayoutY
    panel.scroll:SetVerticalScroll(-y - (offset or 0) - 8)
    return true
end

-- Keep the section shortcut reachable even when its rows are folded or a skin draws the border.
local function HeaderColors(section, entry, open)
    local button = section._msuf2ContextColorShortcut
    if not button then return end
    button:SetParent(entry.header)
    button:ClearAllPoints()
    button:SetPoint("RIGHT", entry.header, "RIGHT", -10, 0)
    button:SetFrameLevel(entry.header:GetFrameLevel() + 3)
    M.ReserveSectionActions(entry, button, button:GetWidth() + 8)
    M.RefreshSectionLayout(entry)
    local meta = Meta(entry.sectionId .. ".colors", "action")
    meta.anchor, meta.sectionId = button, entry.sectionId
    local default = entry.sectionId == "icon_skins_default"
    meta.keywords = default and { "Skin Color", "Gloss Color" } or { "Icon Border Color", "Icon Shadow Color" }
    M.RegisterControlMetadata(button, meta, button._msuf2ContextColorOptions.title, "button")
    Schema.ContextColors(section, meta.controlId, "iconSkins")
    M.SetSearchTargetPrepare(button, open)
end

local function BuildSections(P)
    local function Section(panel, id, title, height, open, fill)
        local b = panel.builder
        local section = b:CollapsibleSection(id, title, height, open)
        section.fields = {}
        fill(P, b, section)
        local entry = section._msuf2CollapsibleEntry
        local function Open() return Reveal(P, panel, section) end
        HeaderColors(section, entry, Open)
        M.SetSectionEnsureVisible(entry, Open)
        M.SetSearchTargetPrepare(entry.header, Open)
        if section.reset then M.SetSearchTargetPrepare(section.reset, Open) end
        M.SetSearchTargetPrepare(section, Open)
        for _, field in ipairs(section.fields) do
            local function Focus() return Reveal(P, panel, section, field.widget) end
            M.SetSearchTargetPrepare(field.widget, Focus)
            if field.reset then M.SetSearchTargetPrepare(field.reset, Focus) end
        end
        return section
    end
    P.look.builder.y = -44
    local default = Section(P.look, "icon_skins_default", "Default skin", 200, true, BuildDefault)
    P.custom = Section(P.look, "icon_skins_custom", "Icon shape, border and shadow", 336, true, BuildCustomLook)
    P.customBottom = P.custom._msuf2CursorY
    P.areaBody = Section(P.areas, "icon_skins_areas", "Where it applies", AreasHeight(P.groups), true, BuildAreas)
    if MSUF.Client.MaxArenaOpponents ~= 0 then
        Section(P.areas, "icon_skins_trinket_shape", "PvP Trinket", 118, false, BuildTrinketShape)
    end
    Section(P.areas, "icon_skins_castbar_shapes", "Castbars", 52 + CastShapeCount() * 60, false, BuildCastbarShapes)
    if MSUF.Client.SupportsUnit("focus") then
        Section(P.areas, "icon_skins_focus_shape", "Focus interrupt tracker", 118, false, BuildFocusShape)
    end
    function P.RevealArea(row)
        Reveal(P, P.areas, P.areaBody, row.dropdown)
    end
    return default
end

local TABS = { { value = "skins", text = "Skins" }, { value = "areas", text = "Where it is used" } }
local function BuildIconSkins(ctx)
    local P, b = NewPageState(ctx), W.PageBuilder(ctx)
    P.tab, P.groups = "skins", AreaGroups()
    -- A link that builds the page focuses its section while it builds, before the section's tab reveal exists.
    local link = MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest
    link = type(link) == "table" and link.explicit == true and not link.consumed and (link.pageKey or PAGE) == PAGE
        and link.sectionId and tostring(link.sectionId)
    function P.Show(tab) Show(P, tab) end
    function P.Layout() Layout(P) end
    M.LooksPage.Header(ctx, b, P, "Icon Skins", TABS, function() return P.tab == "look" and "skins" or P.tab end,
        P.Show, ShiftPair)
    P.section = b:Section("Icon Skins", 560)
    P.section.title:Hide()
    P.body = CreateFrame("Frame", nil, P.section)
    P.body:SetPoint("TOPLEFT", P.section, "TOPLEFT", 12, -12)
    local width = max(384, (M.LooksPage.Split(ctx.width - 24)))
    P.skins = CreateFrame("Frame", nil, P.body)
    P.skins:SetWidth(width)
    P.chipRow = CreateFrame("Frame", nil, P.skins)
    P.areas, P.look = NewPanel(P, width), NewPanel(P, width)
    P.areas:Hide()
    P.look:Hide()
    P.back = M.EditorShellPanels.Button(P.look.child, "‹ Back to skins", function() P.Show("skins") end)
    P.back:SetPoint("TOPLEFT", P.look.child, "TOPLEFT", 0, -6)
    local default = BuildSections(P)
    BuildGallery(P)
    BuildChips(P)
    BuildStrip(P)
    -- Named search results share the original default section. Reveal the matching
    -- picture without making a selection or changing the saved default.
    local function Gallery(_, target)
        P.Show("skins")
        if target and target.label then
            for _, tile in ipairs(P.tiles) do
                if tile._msuf2Label:GetText() == target.label then
                    if not tile:IsShown() then
                        P.family = "ALL"
                        P.familyBar:SetValue("ALL")
                        Layout(P)
                    end
                    P.galleryScroll:SetVerticalScroll(tile.offset)
                    RefreshGallery(P)
                    return tile
                end
            end
        end
        return P.familyBar
    end
    M.SetSearchTargetPrepare(default, Gallery)
    M.SetSearchTargetPrepare(P.familyBar, Gallery)
    function P.Refresh()
        if M.activeKey ~= PAGE or M.cache[PAGE] ~= ctx.entry or not M.EditorPreview.Shown(ctx.wrapper) then return end
        Page.view = P
        if P.tab == "look" then
            if CustomBorderActive() then P.revealCustom = nil end
            SetCustomRows(P, P.revealCustom)
        elseif P.tab == "areas" then
            P.RefilterAreas()
        end
        Layout(P)
        P.preview.Refresh()
        if P.tab == "skins" then RefreshGallery(P) end
    end
    Page.OnChange(P, function()
        if M.activeKey ~= PAGE or M.cache[PAGE] ~= ctx.entry or not ctx.wrapper:IsVisible() then return end
        P.Refresh()
        M.RequestRefresh(ctx, "icon-skins")
    end)
    ctx.entry.skinsUI = P
    ctx:AddResizeCallback(function()
        if M.cache[PAGE] ~= ctx.entry or M.activeKey ~= PAGE then return end
        Layout(P)
        if P.tab == "skins" then RefreshGallery(P) end
    end)
    M.TrackRefresh(ctx, P.Refresh)
    M.TrackRefresh(ctx, function() P.FlushStranded(false) end)
    ctx.wrapper:HookScript("OnHide", function() P.FlushStranded(true) end)
    ctx.wrapper:HookScript("OnShow", function()
        P.OpenStrip()
        P.Refresh()
    end)
    if ctx.wrapper:IsVisible() and M.activeKey == PAGE then P.OpenStrip() end
    local linked = link and ctx.entry.sections[link]
    local entry = linked and linked._msuf2CollapsibleEntry
    if entry and entry._msuf2EnsureVisible then entry._msuf2EnsureVisible(entry) end
    Layout(P)
end

M.RegisterPage(PAGE, { title = "Icon Skins", build = BuildIconSkins, version = 1 })

-- Search: the page also answers the names players know from other addons
-- ("masque"); a page row adds these words to the page's own record.
-- Every skin is a result of its own (its name in the menu language, the English
-- name as a keyword) that opens the Default skin section, ranked like any other
-- control label: page keywords alone lose to other pages' labels ("Pixel").
if M.RegisterSearchProvider then
    M.RegisterSearchProvider("icon-skins", function()
        local rows, list = { { pageKey = PAGE, kind = "page", keywords = SEARCH_KEYWORDS } }, Skins().MenuItems()
        local section = M.Tr("Default skin")
        for i = 2, #list do
            local name = list[i].text
            rows[#rows + 1] = { pageKey = PAGE, kind = "dropdown", label = M.Tr(name), section = section,
                keywords = { name }, sectionId = "icon_skins_default" }
        end
        return rows
    end)
end

-- Reset: the default skin and look, the icons' own shape, border and shadow, and every row of Where it applies back to Same as
-- default skin.
local RESET_STYLE = { "styleBorderEnabled", "styleBorderStyle", "styleBorderThickness", "styleBorderColor",
    "styleShadowEnabled", "styleShadowSize", "styleShadowColor" }
if M.RegisterPageResetProvider then
    M.RegisterPageResetProvider("msuf_icon_skins", {
        pages = { [PAGE] = true },
        canReset = function() return true end,
        warning = function()
            return M.Tr("Resets the default icon skin, icon shape, border and shadow, and sets every row of Where it applies back to Same as default skin.")
        end,
        reset = function()
            local skins = Skins()
            skins.WriteDefault("styleSkin", CUSTOM)
            skins.WriteDefault("styleSkinColor", { 0, 0, 0, 1 })
            skins.WriteDefault("styleSkinColorOverride", false)
            skins.WriteDefault("styleSkinGloss", nil)
            skins.WriteDefault("styleSkinGlossColor", { 1, 1, 1, 0.12 })
            local styles = MSUF.Defaults.Get("auras3", "shared").appearanceIconStyles
            for i = 1, #PRODUCTS do
                local kind = PRODUCTS[i].kind
                -- What the factory leaves unset for Externals is cleared, so they follow Buffs again.
                local style = styles[kind] or {}
                for j = 1, #RESET_STYLE do Model.WriteSharedAppearanceValue(kind, RESET_STYLE[j], style[RESET_STYLE[j]]) end
                Model.WriteSharedAppearanceValue(kind, "styleSkin", DEFAULT)
                Model.WriteSharedAppearanceIconShape(kind, kind == "playerDefensives" and FOLLOW_PORTRAIT or RECTANGLE)
            end
            for i = 1, #CAST_SHAPE_ROWS do
                if MSUF.Client.SupportsUnit(CAST_SHAPE_ROWS[i].unit) then
                    M.SetGeneralValue(CAST_SHAPE_ROWS[i].key, RECTANGLE, "MSUF2_ICON_SKIN_RESET", { castbar = true, preview = true })
                end
            end
            if M.SetGeneralValue("focusKickIconShape", RECTANGLE, "MSUF2_ICON_SKIN_RESET", { castbar = true, preview = true })
                and MSUF.Client.SupportsUnit("focus") then
                M.GlobalPage.ApplyFocusKickOptions()
            end
            if MSUF.Client.MaxArenaOpponents ~= 0 then
                M.ControlSchema.SetUnit("arenaTrinket", "arena", "trinketShape", RECTANGLE, "MSUF2_ICON_SKIN_RESET", "dropdown")
            end
            for i = 1, #areas do areas[i].write(DEFAULT) end
            return true
        end,
        finish = function() Page.Apply("AURAS3_ICON_SKIN_RESET") end,
    })
end
