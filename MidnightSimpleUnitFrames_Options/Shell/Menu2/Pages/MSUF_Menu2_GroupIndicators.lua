local addonName, MSUF = ...
MSUF = MSUF or {}
local FILE = "Shell/Menu2/Pages/MSUF_Menu2_GroupIndicators.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local M = MSUF.MSUF2 or {}
-- Load-time dependency handoff; runtime callbacks retain their original local bindings.
local Parts = {}
M.GroupIndicatorsParts = Parts
MSUF.MSUF2 = M
-- Core functions this page calls by their global names: required here at
-- load, resolved per call so a hook installed on one later still applies.
M.RequireGlobals(FILE, {
    "MSUF_SetIconTexture",
})

-- Group Status & Indicators: the value lists, status-icon rules and spell-indicator helpers the editor spec rows and the spell
-- workspace share. Runtime indicator dispatch remains in the GroupFrames engine.
local W = M.Widgets
local Schema = M.ControlSchema
local T = M.Theme
local GP = M.GroupPage or {}
local Tr = M.TranslateText or M.Tr
local floor = math.floor
local max = math.max
local min = math.min
local table_concat = table.concat
local C_Timer = M.MenuTimer or C_Timer
local VT = M.ValueTextList
local WHITE_RGB = { 1, 1, 1 }
local SPELL_INDICATORS_121_PTR_DISABLED = false
local issecretvalue = MSUF.Util.IsSecret
local STATUS_ICON_RESET_FIELDS = M.WordList "size anchor x y layer iconStyle customIcon"
local STATUS_ICON_ANCHORS, GF_STATUS_ICON_SPECS = GP.STATUS_ICON_ANCHORS or {}, GP.GF_STATUS_ICON_SPECS or {}
local PLACED_INDICATOR_TYPES = GP.PLACED_INDICATOR_TYPES or {}
local FRAME_EFFECT_TYPES, ICON_EFFECT_TYPES, SPELL_GROWTH_VALUES = GP.FRAME_EFFECT_TYPES or {}, GP.ICON_EFFECT_TYPES or {}, GP.SPELL_GROWTH_VALUES or {}
local CI_SLOT_VALUES, CI_SLOT_DEFAULTS = GP.CI_SLOT_VALUES or {}, GP.CI_SLOT_DEFAULTS or {}
local GF, RefreshGFPreview, Conf, Val, QueueGF, Set, Bool, Num = GP.GF, GP.RefreshGFPreview, GP.Conf, GP.Val, GP.QueueGF, GP.Set, GP.Bool, GP.Num
local CurrentScope = GP.CurrentScope
local SpellIndicators, IconStyleValues = GP.SpellIndicators, GP.IconStyleValues
local CurrentGFStatusSpec, QueueSpellIndicators, SpellSpecValues = GP.CurrentGFStatusSpec, GP.QueueSpellIndicators, GP.SpellSpecValues
local SpellTrackedSpecValues, IsAllSpecsSpellSpec, CurrentSpellMultiSpec = GP.SpellTrackedSpecValues, GP.IsAllSpecsSpellSpec, GP.CurrentSpellMultiSpec
local EffectiveSpellSpec, SpellAuraValues, SetCurrentSpellAura = GP.EffectiveSpellSpec, GP.SpellAuraValues, GP.SetCurrentSpellAura
local ClearCurrentSpellAura, CurrentSpellAura, CurrentSpellConfig = GP.ClearCurrentSpellAura, GP.CurrentSpellAura, GP.CurrentSpellConfig
local PlacedConfig, FrameEffectConfig, CICategoryValues, CIFilterValues = GP.PlacedConfig, GP.FrameEffectConfig, GP.CICategoryValues, GP.CIFilterValues
local CIModeValues, CurrentCISlot, CICustomConfig = GP.CIModeValues, GP.CurrentCISlot, GP.CICustomConfig
local SetOptionEnabled, SetOptionsEnabled = GP.SetOptionEnabled, GP.SetOptionsEnabled
local SetSectionBadgesAndStatus, TrackSectionRefresh, OnOffBadge = GP.SetSectionBadgesAndStatus, GP.TrackSectionRefresh, GP.OnOffBadge
local OptionText, ControlMeta, RegisterControl = GP.OptionText, GP.ControlMeta, GP.RegisterControl
OnOffBadge = OnOffBadge or M.OnOffBadge
OptionText = OptionText or M.OptionText
-- A corner Custom Spell slot's "When: Show when missing" needs the Classic scan
-- backend (Game/Classic/Auras), the same fact the custom container reminders key
-- on. A Retail or WoW Forever AuraContainer slot never tells MSUF that its aura
-- is absent, so there the choice is offered disabled with its reason. A stored
-- "missing" stays as it is; the runtime shows such a slot while the aura is up.
local CORNER_MISSING_AVAILABLE = MSUF.Client.IsClassic == true
local cornerModeSource, cornerModeValues
local function CornerModeValues()
    local values = CIModeValues()
    if CORNER_MISSING_AVAILABLE then return values end
    if cornerModeSource ~= values then
        cornerModeSource, cornerModeValues = values, {}
        for i = 1, #values do
            local copy = {}
            for key, value in pairs(values[i]) do copy[key] = value end
            if copy.value == "missing" then copy.disabled = true end
            cornerModeValues[i] = copy
        end
    end
    return cornerModeValues
end
local function ResolvePlacedSpellIndicatorControlVisibility(placed)
    local placedType = type(placed) == "table" and tostring(placed.type or "none"):lower() or "none"
    local iconSelected = placedType == "icon"
    local barSelected = placedType == "bar"
    return iconSelected, barSelected, barSelected and placed.barShowTimer == true
end
local function IconPackValues()
    -- Style options come from the group runtime when available, with a small fallback for
    -- early load or test contexts where the runtime has not registered styles yet.
    -- No "follow global style" entry: every indicator picks its own style, and the Midnight
    -- art of each pack is listed as its own entry instead of a separate toggle.
    local gf = GF()
    if gf and type(gf.GetIconStyleItems) == "function" then return gf.GetIconStyleItems(false, true) end
    local values = {}
    local src = type(IconStyleValues) == "function" and IconStyleValues() or {}
    for i = 1, #src do
        local item = src[i]
        if type(item) == "table" then
            values[#values + 1] = {
                value = item.value or item.key,
                text = item.text or item.label or item.value or item.key,
            }
        end
    end
    return values
end
local GROUP_NUMBER_STYLES = VT("PAREN", "(2)", "BRACKET", "[2]", "NONE", "2")
local function SetManyEnabled(enabled, ...)
    for i = 1, select("#", ...) do SetOptionEnabled(select(i, ...), enabled) end
end
local function StepMeta(ctx, path, step)
    local meta = ControlMeta(ctx, path)
    meta.step, meta.roundStep = step, true
    return meta
end

local CUSTOM_BUFF_LIMIT = 10
local CUSTOM_BUFF_COLOR = { 0.45, 0.85, 1.00 }

local function AddCustomBuffSpellID(out, seen, value)
    if issecretvalue(value) == true then return 0 end
    local id = tonumber(value)
    if not id then return 0 end
    id = floor(id + 0.5)
    if id <= 0 or seen[id] then return 0 end
    seen[id] = true
    out[#out + 1] = id
    return 1
end

local function CustomBuffSpellIDs(value)
    local out, seen = {}, {}
    if issecretvalue(value) == true then return nil end
    if type(value) == "number" then
        AddCustomBuffSpellID(out, seen, value)
        return #out > 0 and out or nil
    end
    value = tostring(value or "")
    -- Extract the actual ID from spell links first. Do not treat link payload,
    -- color codes, ranks, or digits inside a spell name as additional IDs.
    for token in value:gmatch("|Hspell:(%d+)") do AddCustomBuffSpellID(out, seen, token) end
    for token in value:gmatch("spell:(%d+)") do AddCustomBuffSpellID(out, seen, token) end
    local plain = value
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|Hspell:%d+[^|]*|h.-|h", " ")
        :gsub("spell:%d+", " ")
        :gsub("|r", "")
    if plain:match("^%s*[%d,%s;]+%s*$") then
        for token in plain:gmatch("%d+") do AddCustomBuffSpellID(out, seen, token) end
    end
    return #out > 0 and out or nil
end

local function ResolveCustomBuffSpellIDs(value)
    if issecretvalue(value) == true then return nil end
    local ids = CustomBuffSpellIDs(value)
    if ids then return ids end
    local identifier = tostring(value or ""):match("^%s*(.-)%s*$")
    if identifier == "" then return nil end
    local cs = C_Spell
    local resolver = cs and cs.GetSpellIDForSpellIdentifier
    if type(resolver) ~= "function" then return nil end
    local spellID = resolver(identifier)

    if issecretvalue(spellID) == true then return nil end
    local out, seen = {}, {}
    AddCustomBuffSpellID(out, seen, spellID)
    return #out > 0 and out or nil
end

local function RequestCustomBuffSpellData(spellIDs)
    local request = C_Spell and C_Spell.RequestLoadSpellData
    if type(request) ~= "function" or type(spellIDs) ~= "table" then return end
    for i = 1, #spellIDs do request(spellIDs[i]) end
end

local function CustomBuffSpellIDListText(ids)
    if type(ids) ~= "table" or #ids == 0 then return "" end
    local parts = {}
    for i = 1, #ids do parts[i] = tostring(ids[i]) end
    return table_concat(parts, ",")
end

local function CustomBuffSpellID(value)
    local ids = CustomBuffSpellIDs(value)
    return ids and ids[1] or nil
end

--- Name and icon of a custom buff, each nil while the client has no spell data
--- for it yet.
local function CustomBuffInfo(spellID)
    local name, icon
    local cs = C_Spell
    if cs and type(cs.GetSpellInfo) == "function" then
        local info = cs.GetSpellInfo(spellID)
        if issecretvalue(info) ~= true and type(info) == "table" then
            name = info.name
            icon = info.iconID or info.iconFileID or info.icon
        elseif issecretvalue(info) ~= true and type(info) == "string" then
            name = info
        end
    end
    if issecretvalue(name) == true then name = nil end
    if issecretvalue(icon) == true then icon = nil end
    if not name and cs and type(cs.GetSpellName) == "function" then name = cs.GetSpellName(spellID) end
    if issecretvalue(name) == true then name = nil end
    if not icon and cs and type(cs.GetSpellTexture) == "function" then icon = cs.GetSpellTexture(spellID) end
    if issecretvalue(icon) == true then icon = nil end
    if (not name or not icon) and type(GetSpellInfo) == "function" then
        local n, _, tex = GetSpellInfo(spellID)
        if issecretvalue(n) ~= true then name = name or n end
        if issecretvalue(tex) ~= true then icon = icon or tex end
    end
    return name, icon
end

local function SuggestedActivePlayerAuraID(spellIDs)
    if type(spellIDs) ~= "table" or #spellIDs ~= 1 then return nil end
    if InCombatLockdown and InCombatLockdown() then return nil end
    local enteredID = spellIDs[1]
    local spellName = CustomBuffInfo(enteredID)
    if issecretvalue(spellName) == true or type(spellName) ~= "string" or spellName == "" then return nil end
    local getByName = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if type(getByName) ~= "function" then return nil end
    local aura = getByName("player", spellName, "HELPFUL")

    if issecretvalue(aura) == true then return nil end
    if aura == nil or type(aura) ~= "table" then return nil end
    local auraSpellID = aura.spellId
    if issecretvalue(auraSpellID) == true then return nil end
    auraSpellID = tonumber(auraSpellID)
    if not auraSpellID then return nil end
    auraSpellID = floor(auraSpellID + 0.5)
    if auraSpellID <= 0 or auraSpellID == enteredID then return nil end
    return auraSpellID, spellName
end

local function IsCustomBuffEntry(auraName, entry)
    return (type(entry) == "table" and entry.custom == true) or CustomBuffSpellID(auraName) ~= nil
end

local function DefaultCustomBuffPlaced(index)
    index = max(1, min(CUSTOM_BUFF_LIMIT, tonumber(index) or 1))
    local col = (index - 1) % 5
    local row = floor((index - 1) / 5)
    return {
        type = "icon",
        anchor = "TOPLEFT",
        x = 1 + col * 22,
        y = -24 - row * 22,
        size = 18,
        showCooldownSwipe = true,
        showCooldown = true,
    }
end

local function CollectGroupOutline(rows, name, label, sizeKey, enabledKey, defaultSize, limit)
    local colors = M.ResolveContextColorReferences({ "group." .. name }, {})[1]
    for _, item in ipairs(GP.SCOPE_VALUES) do
        local scope = item.value
        rows[#rows + 1] = {
            id = "core.group." .. name .. "." .. scope, group = label, label = item.text, min = 1, max = limit,
            getWidth = function() return Num(scope, sizeKey, defaultSize) end,
            setWidth = function(value) return Set(scope, sizeKey, value, "visual") end,
            widthEnabled = function() return Bool(scope, enabledKey, name ~= "border") end,
            getColor = colors and colors.getRGB,
            setColor = colors and function(r, g, b)
                local _, _, _, a = colors.getRGB()
                return colors.setRGB(r, g, b, a)
            end,
        }
    end
end

M.RegisterOutlineOverviewProvider("core.group", function(rows)
    CollectGroupOutline(rows, "border", "Group Border", "groupBorderSize", "groupBorderEnabled", 1, 12)
    CollectGroupOutline(rows, "target", "Target Highlight", "targetIndicatorSize", "targetIndicator", 2, 8)
    CollectGroupOutline(rows, "focus", "Focus Highlight", "hlFocusSize", "hlFocusEnabled", 2, 6)
end)

-- The Target Highlight note of the group editor: set while the frame outline sits above the highlight and is as thick as the
-- runtime draws it (the compiled spec rounds and clamps the saved size).
function Parts.OutlineWarning(scope)
    if not (Bool(scope, "targetIndicator", true) and Bool(scope, "enabled", false)) then return end
    local border = GF().GetCompiledSpec(scope).border
    if border.enabled and border.a > 0 and not border.textureInside
        and border.layer > MSUF.UF.Layers.ClampLayer(Val(scope, "targetIndicatorLayer"), 0)
        and border.thickness >= max(1, min(8, floor(Num(scope, "targetIndicatorSize", 2) + 0.5))) then
        return M.Format("The frame outline can cover the target highlight. Set the target highlight layer to %d or higher.", border.layer),
            border.layer
    end
end

-- The color palette of a group status text part (7.0's Selected Status Text Settings). A difficulty-graded Level Text and a
-- threat-curved Threat % list the global colors they are painted with; nil keeps the group font color every other status text uses.
function Parts.EditorStatusTextOptions(scope, spec)
    return {
        title = "Selected Status Text Settings",
        historyLabel = "Group status text color",
        historySource = "menu:group-status-text-color",
        textSettings = {
            scope = scope,
            group = true,
            kind = "status",
            subtitle = "Font style and color are synchronized with the Fonts menu for this group scope.",
            colorTitle = "Group status text color",
            colorReferences = function()
                if spec.value == "levelText" and Bool(scope, "levelTextDifficultyColor", true) then
                    return M._levelDifficultyColorReferences
                end
                if spec.value == "threatText" and Bool(scope, "threatTextColorCurve", true)
                    and M._threatCurveColorReferences and #M._threatCurveColorReferences > 0 then
                    return M._threatCurveColorReferences
                end
                return nil
            end,
            maxColorTargets = 5,
            capabilities = { baseline = false },
        },
    }
end

-- The status-icon helpers the editor spec rows share (value lists, selected-field options, Reset selected), plus the
-- Status Preview card widgets. They read only the selected scope and indicator.
local StatusIcons = {}
function StatusIcons.SpecDefault(spec, value)
    if type(value) == "function" then return value(spec) end
    return value
end
function StatusIcons.PreviewEntries(spec)
    local value = spec and spec.value
    if value == "raidMarker" then return { { "raidMarker", 1 }, { "raidMarker", 5 }, { "raidMarker", 8 } } end
    if value == "readyCheckIcon" then return { { "readyCheck", "ready" }, { "readyCheck", "notready" }, { "readyCheck", "waiting" } } end
    if value == "summonIcon" then return { { "summon", 1 }, { "summon", 2 }, { "summon", 3 } } end
    if value == "resurrectIcon" then return { { "incomingRes", "resurrect" } } end
    if value == "pvpIcon" then return { { "pvp", "Alliance" }, { "pvp", "Horde" }, { "pvp", "FFA" } } end
    if value == "phaseIcon" then return { { "phase", "phase" } } end
    if value == "leaderIcon" then return { { "leader" } } end
    if value == "assistIcon" then return { { "assist" } } end
    if value == "roleIcon" then return { { "role", "TANK" }, { "role", "HEALER" }, { "role", "DAMAGER" } } end
    return nil
end
function StatusIcons.IsRoleSpec(spec)
    local value = spec and spec.value
    return value == "roleIcon" or value == "leaderIcon" or value == "assistIcon"
end
function StatusIcons.StyleLabel(spec)
    return spec and spec.value == "roleIcon" and "Role icon style" or "Indicator style"
end
-- The pack probe and the texture resolver run from refreshes and dropdown sources, so each core
-- function is resolved once, on first use (the core publishes both before this page loads).
local packSupports
--- Each style value carries its own Midnight flag now, so the support probe runs per entry
--- and silently drops packs that ship no art for the selected indicator.
function StatusIcons.IconPackValues()
    local values = IconPackValues()
    local spec = CurrentGFStatusSpec()
    local entries = StatusIcons.PreviewEntries(spec)
    if type(entries) ~= "table" then return values end
    packSupports = packSupports or MSUF.Require("MSUF_StatusIconPackSupports", FILE)
    local supports = packSupports
    local out = {}
    for i = 1, #values do
        local item = values[i]
        local value = item and (item.value or item.key)
        local keep = false
        for j = 1, #entries do
            local entry = entries[j]
            if supports(value, entry[1], entry[2], false) then
                keep = true
                break
            end
        end
        if keep then out[#out + 1] = item end
    end
    if #out == 0 then out[1] = { value = "BLIZZARD", text = "Blizzard (Default)" } end
    return out
end
function M.GroupPage.StatusIconStyleAvailable(spec, scope)
    if not (spec.iconStyle and StatusIcons.IsRoleSpec(spec)) then return false end
    local previousStatus, previousScope = M.editorGroupStatus, M.editorGroupScope
    M.editorGroupStatus, M.editorGroupScope = spec, scope
    local available = #StatusIcons.IconPackValues() > 1
    M.editorGroupStatus, M.editorGroupScope = previousStatus, previousScope
    return available
end
function StatusIcons.IconAssetValues()
    return M.UnitPage.StatusIconAssetValues(StatusIcons.PreviewEntries(CurrentGFStatusSpec()))
end
--- Profiles saved before the per-indicator split still store "DEFAULT"; resolve it through
--- the runtime so the dropdown shows the style that is actually drawn rather than an entry
--- the list no longer offers.
function StatusIcons.CurrentIconStyle()
    local spec = CurrentGFStatusSpec()
    local key = spec and spec.iconStyle
    local resolved
    local stored = key and Val(CurrentScope(), key, "DEFAULT") or "DEFAULT"
    if type(stored) == "string" and stored ~= "" and stored ~= "DEFAULT" then
        resolved = stored
    else
        local gf = GF()
        if spec and gf and type(gf.GetIndicatorIconStyle) == "function" then
            local style, midnight = gf.GetIndicatorIconStyle(CurrentScope(), spec.value)
            if type(style) == "string" and style ~= "" then
                resolved = (midnight and type(gf.JoinIconStyle) == "function")
                    and gf.JoinIconStyle(style, true) or style
            end
        end
    end
    -- The inherited style can be one this indicator has no art for (the old global default
    -- was role-only), and that style is filtered out of the list. Show Blizzard instead of
    -- a value the dropdown cannot render.
    local values = StatusIcons.IconPackValues()
    for i = 1, #values do
        local item = values[i]
        if item and (item.value or item.key) == resolved then return resolved end
    end
    return "BLIZZARD"
end
-- Status declarations share the selected-field binder with their own GP readers.
local STATUS_ROW_OPTIONS = Schema.GroupSelectedOptions({
    selected = CurrentGFStatusSpec, specs = GF_STATUS_ICON_SPECS, scope = CurrentScope, default = StatusIcons.SpecDefault,
    bool = Bool, number = Num, value = Val, write = Set,
    path = "status.selected.", meta = ControlMeta, stepMeta = StepMeta,
})
StatusIcons.RowOptions = STATUS_ROW_OPTIONS
--- Reset selected: the selected indicator's saved fields go back to the profile defaults (the page button and the editor row).
function StatusIcons.ResetSelected()
    local kind = CurrentScope()
    local spec = CurrentGFStatusSpec()
    local conf = Conf(kind)
    local gf = GF()
    for i = 1, #STATUS_ICON_RESET_FIELDS do
        local key = spec[STATUS_ICON_RESET_FIELDS[i]]
        if key then conf[key] = gf and gf.GetDefault and gf.GetDefault(kind, key) or nil end
    end
    if spec.value == "levelText" then
        conf.levelTextDifficultyColor = gf and gf.GetDefault and gf.GetDefault(kind, "levelTextDifficultyColor") or nil
    end
    if spec.value == "threatText" then
        conf.threatTextColorCurve = gf and gf.GetDefault and gf.GetDefault(kind, "threatTextColorCurve") or nil
        conf.threatTextBackground = gf and gf.GetDefault and gf.GetDefault(kind, "threatTextBackground")
    end
    -- The reset fields include anchor and offsets, which the Anchor
    -- dropdown applies with the geometry pass; size and style are visual.
    QueueGF(kind, "geometry")
    QueueGF(kind, "visual")
end
--- Status Preview: preview mode buttons, Reset selected and the icon strip.
function StatusIcons.BuildPreviewCard(state, ctx)
    local previewCard, siconRightW = state.previewCard, state.siconRightW
    local previewInnerW = max(190, siconRightW - 32)
    local previewButtonGap = 8
    local previewCurrentW = min(142, max(112, floor(previewInnerW * 0.58)))
    local previewAllW = min(112, max(76, previewInnerW - previewCurrentW - previewButtonGap))
    previewCurrentW = max(96, previewInnerW - previewAllW - previewButtonGap)
    local function SetStatusPreviewMode(mode)
        local gf = GF()
        M.SetMenuStateValue("gfStatusPreviewMode", mode)
        if gf and gf.SetPreviewFocus then gf.SetPreviewFocus("sicons") end
        if gf and gf.SetStatusPreviewMode then gf.SetStatusPreviewMode(mode) end
        if mode == "current" and gf and gf._PreviewSelectStatusIcon then gf._PreviewSelectStatusIcon(CurrentGFStatusSpec().value) end
        RefreshGFPreview()
        if state.RefreshPreviewButtons then state.RefreshPreviewButtons() end
    end
    local function PreviewActionButton(parent, label, width, semanticPath, onClick)
        local btn = W.Button(parent, label, width)
        btn:SetScript("OnClick", onClick)
        RegisterControl(btn, ctx, semanticPath, label, "button", "ephemeral")
        btn:ClearAllPoints()
        btn:SetSize(width, 24)
        return btn
    end
    state.PreviewActionButton = PreviewActionButton
    local previewCurrent = PreviewActionButton(previewCard, "Preview current", previewCurrentW, "status.preview.current", function()
        SetStatusPreviewMode("current")
    end)
    previewCurrent:ClearAllPoints()
    previewCurrent:SetPoint("TOPLEFT", previewCard, "TOPLEFT", 16, -56)
    local previewAll = PreviewActionButton(previewCard, "Show all", previewAllW, "status.preview.all", function()
        SetStatusPreviewMode("all")
    end)
    previewAll:SetPoint("LEFT", previewCurrent, "RIGHT", previewButtonGap, 0)
    local statusReset = W.Button(previewCard, "Reset selected", min(160, previewInnerW))
    statusReset:SetScript("OnClick", function()
        StatusIcons.ResetSelected()
        state.RefreshStatusIconMenu()
    end)
    RegisterControl(statusReset, ctx, "status.selected.reset", "Reset selected", "button", "action", {
        actionKey = "reset_selected_group_status_icon",
    })
    Schema.Owned(statusReset, CurrentScope(), "groupStatus")
    statusReset:ClearAllPoints()
    statusReset:SetPoint("TOPLEFT", previewCard, "TOPLEFT", 16, -86)
    statusReset:SetSize(min(160, previewInnerW), 24)
    local iconPreviewLabel = W.LabelAt(previewCard, "Icon preview", 16, -120, previewInnerW, "GameFontNormalSmall", T.colors.accent)
    local iconPreviewStrip, iconPreviewTextures = M.UnitPage.CreateStatusIconStrip(previewCard, -132, previewInnerW)
    state.previewCurrent, state.previewAll, state.statusReset = previewCurrent, previewAll, statusReset
    state.iconPreviewLabel, state.iconPreviewStrip, state.iconPreviewTextures = iconPreviewLabel, iconPreviewStrip, iconPreviewTextures
end
function StatusIcons.RefreshIconPreviewStrip(state, spec, enabled)
    local iconPreviewStrip, iconPreviewTextures = state.iconPreviewStrip, state.iconPreviewTextures
    local entries = StatusIcons.PreviewEntries(spec)
    local shown = entries and spec and (StatusIcons.IsRoleSpec(spec) or spec.customIcon)
    state.iconPreviewLabel:SetShown(shown and true or false)
    iconPreviewStrip:SetShown(shown and true or false)
    if not shown then return end
    local cfg = { style = StatusIcons.CurrentIconStyle(),
        customIcon = spec.customIcon and Val(CurrentScope(), spec.customIcon, "") or nil }
    local status = { kind = CurrentScope(), useMidnight = false }
    iconPreviewStrip:SetAlpha(enabled and 1 or 0.46)
    for i = 1, #iconPreviewTextures do
        local holder, entry = iconPreviewTextures[i], entries[i]
        if entry and MSUF.UFStatusRuntime.PaintIconSample(holder.tex, cfg, status, entry[1], entry[2]) then
            holder.tex:SetVertexColor(1, 1, 1, 1)
            holder:Show()
        else
            holder:Hide()
        end
    end
end

-- Spell data operations live outside the page builder so UI closures retain only page state.
-- All lookups continue to use the runtime's 12.1-safe AuraSlot/SpellID registries.

-- Explicit load-time exports for the following responsibility modules.
Parts.AddCustomBuffSpellID = AddCustomBuffSpellID
Parts.Bool = Bool
Parts.CICategoryValues = CICategoryValues
Parts.CICustomConfig = CICustomConfig
Parts.CIFilterValues = CIFilterValues
Parts.CI_SLOT_DEFAULTS = CI_SLOT_DEFAULTS
Parts.CI_SLOT_VALUES = CI_SLOT_VALUES
Parts.CORNER_MISSING_AVAILABLE = CORNER_MISSING_AVAILABLE
Parts.CUSTOM_BUFF_COLOR = CUSTOM_BUFF_COLOR
Parts.CUSTOM_BUFF_LIMIT = CUSTOM_BUFF_LIMIT
Parts.C_Timer = C_Timer
Parts.ClearCurrentSpellAura = ClearCurrentSpellAura
Parts.Conf = Conf
Parts.ControlMeta = ControlMeta
Parts.CornerModeValues = CornerModeValues
Parts.CurrentCISlot = CurrentCISlot
Parts.CurrentScope = CurrentScope
Parts.CurrentSpellAura = CurrentSpellAura
Parts.CurrentSpellConfig = CurrentSpellConfig
Parts.CurrentSpellMultiSpec = CurrentSpellMultiSpec
Parts.CustomBuffInfo = CustomBuffInfo
Parts.CustomBuffSpellID = CustomBuffSpellID
Parts.CustomBuffSpellIDListText = CustomBuffSpellIDListText
Parts.CustomBuffSpellIDs = CustomBuffSpellIDs
Parts.DefaultCustomBuffPlaced = DefaultCustomBuffPlaced
Parts.EffectiveSpellSpec = EffectiveSpellSpec
Parts.FRAME_EFFECT_TYPES = FRAME_EFFECT_TYPES
Parts.FrameEffectConfig = FrameEffectConfig
Parts.GF = GF
Parts.GP = GP
Parts.GROUP_NUMBER_STYLES = GROUP_NUMBER_STYLES
Parts.ICON_EFFECT_TYPES = ICON_EFFECT_TYPES
Parts.IsAllSpecsSpellSpec = IsAllSpecsSpellSpec
Parts.IsCustomBuffEntry = IsCustomBuffEntry
Parts.OnOffBadge = OnOffBadge
Parts.OptionText = OptionText
Parts.PLACED_INDICATOR_TYPES = PLACED_INDICATOR_TYPES
Parts.PixelLayoutRegion = PixelLayoutRegion
Parts.PlacedConfig = PlacedConfig
Parts.QueueGF = QueueGF
Parts.QueueSpellIndicators = QueueSpellIndicators
Parts.RefreshGFPreview = RefreshGFPreview
Parts.RegisterControl = RegisterControl
Parts.RequestCustomBuffSpellData = RequestCustomBuffSpellData
Parts.ResolveCustomBuffSpellIDs = ResolveCustomBuffSpellIDs
Parts.ResolvePlacedSpellIndicatorControlVisibility = ResolvePlacedSpellIndicatorControlVisibility
Parts.SPELL_GROWTH_VALUES = SPELL_GROWTH_VALUES
Parts.SPELL_INDICATORS_121_PTR_DISABLED = SPELL_INDICATORS_121_PTR_DISABLED
Parts.STATUS_ICON_ANCHORS = STATUS_ICON_ANCHORS
Parts.Schema = Schema
Parts.SetCurrentSpellAura = SetCurrentSpellAura
Parts.SetManyEnabled = SetManyEnabled
Parts.SetOptionEnabled = SetOptionEnabled
Parts.SetOptionsEnabled = SetOptionsEnabled
Parts.SetSectionBadgesAndStatus = SetSectionBadgesAndStatus
Parts.SpellAuraValues = SpellAuraValues
Parts.SpellIndicators = SpellIndicators
Parts.SpellSpecValues = SpellSpecValues
Parts.SpellTrackedSpecValues = SpellTrackedSpecValues
Parts.StatusIcons = StatusIcons
Parts.StepMeta = StepMeta
Parts.SuggestedActivePlayerAuraID = SuggestedActivePlayerAuraID
Parts.T = T
Parts.Tr = Tr
Parts.TrackSectionRefresh = TrackSectionRefresh
Parts.VT = VT
Parts.Val = Val
Parts.W = W
Parts.WHITE_RGB = WHITE_RGB
Parts.floor = floor
Parts.issecretvalue = issecretvalue
Parts.max = max
Parts.min = min
