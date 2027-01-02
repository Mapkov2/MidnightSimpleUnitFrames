local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

-- Advanced Gameplay page.
-- Builds controls for optional gameplay helpers such as combat timer, crosshair, melee range,
-- and totem/statue frames. Live frame work belongs to GameplayRuntime.
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Menu2/Public/Gameplay")
local W = M.Widgets
local T = M.Theme
local AP = M.AdvancedPage or {}
local floor = math.floor
local max = math.max
local min = math.min

local Gameplay, MoveWidget, LabelAt = AP.Gameplay, AP.MoveWidget, AP.LabelAt
local ControlMeta, RegisterControl = AP.ControlMeta, AP.RegisterControl
local GAMEPLAY_SETTING_BY_PATH = {
    ["timer.enabled"] = "gameplay.enableCombatTimer",
    ["combat_state.enabled"] = "gameplay.enableCombatStateText",
    ["totem_frame.enabled"] = "gameplay.enablePlayerTotems",
    ["crosshair.enabled"] = "gameplay.enableCombatCrosshair",
    ["crosshair.melee_spell"] = "gameplay.nameplateMeleeSpellID",
}
local GAMEPLAY_ACTION_BY_PATH = {
    ["totem_frame.reset_layout"] = "reset_player_totems_layout",
}
local function Meta(path, classification, exact)
    local resolved = {}
    if type(exact) == "table" then
        for key, value in pairs(exact) do resolved[key] = value end
    end
    local dbKey = tostring(path or ""):match("^setting%.(.+)$")
    resolved.settingKey = resolved.settingKey or GAMEPLAY_SETTING_BY_PATH[path]
        or (dbKey and ("gameplay." .. dbKey))
    resolved.actionKey = resolved.actionKey or GAMEPLAY_ACTION_BY_PATH[path]
    return ControlMeta("gameplay", "advanced", path, classification, resolved)
end
local ApplyGameplay = M.ApplyGameplay
local Schema = M.ControlSchema
local VT = M.ValueTextList
local function PaintSpellInput(input, edgeAlpha, withFill, withBorder)
    local accent = T.colors.accent
    if withFill and input._msuf2SpellInputFill then input._msuf2SpellInputFill:SetVertexColor(0.025, 0.034, 0.070, 0.98) end
    if input._msuf2SpellInputEdge then input._msuf2SpellInputEdge:SetVertexColor(accent[1], accent[2], accent[3], edgeAlpha) end
    if withFill and input.SetBackdropColor then input:SetBackdropColor(0.025, 0.034, 0.070, 0.98) end
    if withBorder and input.SetBackdropBorderColor then input:SetBackdropBorderColor(accent[1], accent[2], accent[3], edgeAlpha) end
end
local function TotemFrameAvailable() return TotemFrame ~= nil end

-- Standalone HUD settings share the overview's history and combat gate. Only
-- the live layout owner is asked to repaint, so an active timer keeps running.
local function WriteHUDLayer(edit, value)
    if edit.root == "castbarTimers" then return MSUF.TimerBars.Set(edit.key, "layer", value) end
    if edit.root == "swingTimers" then return MSUF.SwingTimer.Set(edit.key, "layer", value) end
    local db = MSUF_DB
    if not db then return false end
    if value == -1 then value = nil end
    local conf = db[edit.root]
    if not conf then
        if not value then return false end
        conf = {}
        db[edit.root] = conf
    end
    if conf[edit.key] == value then return false end
    conf[edit.key] = value
    if edit.root == "general" then
        local castbars = MSUF.Castbars
        castbars.Config.Refresh()
        if edit.key == "castbarGCDLayer" then castbars.GCD.ApplyDetachedLayer(conf)
        else castbars.FocusKick.ApplyLayer(conf) end
    elseif edit.root == "arena" then
        MSUF.Require("MSUF_ArenaMatch_SyncStealthOverlays", "Menu2/Public/Gameplay")()
    elseif edit.key == "playerTotemsLayer" then
        MSUF.MSUF_Gameplay_PlayerTotems_Apply(conf)
    else
        MSUF.Gameplay.ApplyLayers(conf)
    end
    return true
end
local function SetHUDLayer(edit, value)
    return M.LayerOverview.RunLayerHistory(edit, function() return WriteHUDLayer(edit, value) end) ~= false
end

local function HUDRow(sink, area, scope, label, root, key, value, enabled, follows)
    local setting, edit = root .. "." .. key
    if root == "bars" then
        edit = { kind = "class-resources", key = key }
    elseif root:sub(1, 3) == "gf_" then
        edit = { kind = "group", scope = root:sub(4), dbKey = root, path = { key }, mode = "rebuild" }
    else
        if root == "castbarTimers" then setting = "general." .. setting .. ".layer"
        elseif root == "swingTimers" then setting = setting .. ".layer" end
        edit = { kind = "external", module = "coreHud", root = root, key = key, label = label,
            id = "hud." .. setting, allowAuto = true, set = SetHUDLayer }
    end
    local manual = MSUF.UF.Layers.HUDRank(value)
    sink:Layer({ id = "hud." .. setting, area = area, scope = scope, label = label, settingKey = setting,
        value = manual or follows or 0, default = 0, automatic = not manual, enabled = enabled == true, edit = edit })
end

local function GroupHUDRows(sink, db, scope, label)
    if not M.SupportsFrameScope(scope) then return end
    local root = "gf_" .. scope
    local conf = db[root] or {}
    local function Add(prefix, name)
        local key = prefix .. "Layer"
        HUDRow(sink, "Group Frames", label, name, root, key, conf[key], conf.enabled and conf[prefix .. "Enabled"])
    end
    if scope == "party" then Add("targets", "Member targets") end
    Add("pets", "Pets")
    if MSUF.GF.ADDITIONAL_HAS_BOSS_UNITS then Add("friendlyBoss", "Friendly Boss Frames") end
    Add("healerMana", "Healer Mana")
end

M.RegisterLayerOverviewProvider("core-hud", function(sink)
    local db = MSUF_DB or {}
    local g, general, bars = db.gameplay or {}, db.general or {}, db.bars or {}
    HUDRow(sink, "Gameplay", "Player", "Combat Timer", "gameplay", "combatTimerLayer", g.combatTimerLayer, g.enableCombatTimer)
    HUDRow(sink, "Gameplay", "Player", "Combat state", "gameplay", "combatStateLayer", g.combatStateLayer, g.enableCombatStateText)
    HUDRow(sink, "Gameplay", "Player", "Combat Crosshair", "gameplay", "combatCrosshairLayer", g.combatCrosshairLayer, g.enableCombatCrosshair)
    if TotemFrameAvailable() then
        HUDRow(sink, "Gameplay", "Player", "Player Totems", "gameplay", "playerTotemsLayer", g.playerTotemsLayer, g.enablePlayerTotems)
    end
    if M.SupportsFrameScope("arena") then
        local arena = db.arena or {}
        HUDRow(sink, "Unit Status", "Arena", "Stealthed", "arena", "stealthLayer", arena.stealthLayer, arena.enabled ~= false)
    end
    if MSUF.Castbars.GCD.GCDBar_IsSupported() then
        HUDRow(sink, "Castbars", "Player", "Detached GCD Bar", "general", "castbarGCDLayer",
            general.castbarGCDLayer, general.showGCDBar and general.gcdBarDetached)
    end
    if M.SupportsFrameScope("focus") then
        HUDRow(sink, "Castbars", "Focus", "Focus interrupt tracker", "general", "castbarFocusKickLayer",
            general.castbarFocusKickLayer, general.enableFocusKickIcon)
    end
    local timers = MSUF.TimerBars
    for _, id in ipairs(timers.Order) do
        if timers.IsAvailable(id) then
            HUDRow(sink, "Castbars", "Player", timers.Labels[id], "castbarTimers", id, timers.Get(id, "layer"),
                timers.Get(id, "enabled"), general.castbarPlayerFrameLevelOffset or 6)
        end
    end
    local swing = MSUF.SwingTimer
    if swing and swing.IsAvailable() then
        local cfg = db.swingTimers or {}
        for hand, label in pairs({ main = "Main Hand", off = "Off Hand", ranged = "Ranged" }) do
            local bar = cfg[hand] or {}
            HUDRow(sink, "Swing Timers", "Player", label, "swingTimers", hand, bar.layer, cfg.enabled and bar.enabled)
        end
    end
    HUDRow(sink, "Class Resources", "Player", "Additional resources", "bars", "resourceExtraLayer",
        bars.resourceExtraLayer, bars.showIgnorePain or bars.showArcaneWindow)
    GroupHUDRows(sink, db, "party", "Party")
    GroupHUDRows(sink, db, "raid", "Raid")
    GroupHUDRows(sink, db, "mythicraid", "Mythic Raid")
end)

local function MeleeRangeEnabled(g)
    return g.enableCombatCrosshair == true and g.enableCombatCrosshairMeleeRangeColor == true
end
local function MeleeSpecEnabled(g)
    return MeleeRangeEnabled(g) and M.GetGameplayPlayerSpecID() ~= nil
end
local function GameplayDeclarations(anchorValues,frameAnchors)
    local timerFormats = VT("none", "1:23", "square", "[1:23]", "round", "(1:23)", "curly", "{1:23}", "angle", "<1:23>")
    local limit = MSUF.Gameplay.OFFSET_LIMIT
    return {
        combatTimerAnchor = { "dropdown", "combatTimerAnchor", nil, { "Anchor", anchorValues("combatTimerAnchor", "combat_timer") } },
        combatFontSize = { "slider", "combatFontSize", nil, { "Timer size", 10, 64, 1 } },
        lockCombatTimer = { "flowToggle", "lockCombatTimer", nil, { "Lock position" } },
        combatTimerClickThrough = { "flowToggle", "combatTimerClickThrough", nil, { "Click-through (ALT to drag when unlocked)" } },
        combatTimerBrackets = { "dropdown", "combatTimerBrackets", nil, { "Format", timerFormats } },
        combatOffsetX = { "slider", "combatOffsetX", nil, { "X", -limit, limit, 1 } },
        combatOffsetY = { "slider", "combatOffsetY", nil, { "Y", -limit, limit, 1 } },
        combatStateAnchor = { "dropdown", "combatStateAnchor", nil, { "Anchor", anchorValues("combatStateAnchor", "combat_state") } },
        playerTotemsAnchor = { "dropdown", "playerTotemsAnchor", nil, { "Anchor", anchorValues("playerTotemsAnchor") } },
        lockCombatState = { "flowToggle", "lockCombatState", nil, { "Lock position" } },
        combatStateFontSize = { "slider", "combatStateFontSize", nil, { "Text size", 10, 64, 1 } },
        combatStateDuration = { "slider", "combatStateDuration", nil, { "Duration (s)", 0.5, 5.0, 0.5 } },
        combatStateOffsetX = { "slider", "combatStateOffsetX", nil, { "X", -limit, limit, 1 } },
        combatStateOffsetY = { "slider", "combatStateOffsetY", nil, { "Y", -limit, limit, 1 } },
        playerTotemsIconSize = { "slider", "playerTotemsIconSize", nil, { "Icon size", 8, 64, 1 } },
        playerTotemsOffsetX = { "slider", "playerTotemsOffsetX", nil, { "X", -limit, limit, 1 } },
        playerTotemsOffsetY = { "slider", "playerTotemsOffsetY", nil, { "Y", -limit, limit, 1 } },
        playerTotemsAnchorFrom = { "dropdown", "playerTotemsAnchorFrom", nil, { "From", frameAnchors } },
        playerTotemsAnchorTo = { "dropdown", "playerTotemsAnchorTo", nil, { "To", frameAnchors } },
        enableCombatCrosshairMeleeRangeColor = { "flowToggle", "enableCombatCrosshairMeleeRangeColor", nil,
            { "Crosshair: color by melee range to target (green=in range, red=out)" } },
        meleeSpellPerClass = { "flowToggle", "meleeSpellPerClass", nil, { "Store per class" } },
        meleeSpellPerSpec = { "flowToggle", "meleeSpellPerSpec", nil, { "Store per spec" } },
        crosshairThickness = { "slider", "crosshairThickness", nil, { "Crosshair thickness", 1, 10, 1 } },
        crosshairSize = { "slider", "crosshairSize", nil, { "Crosshair size", 20, 80, 2 } },
    }
end
local function GameplayRow(declarations,key,layout,apply,defaultApply)
    local row = assert(declarations[key], "unknown Gameplay schema row")
    local fallback = Schema.Default("gameplay", key)
    row[3], row.meta, row.scope, row.domain = fallback, Meta("setting." .. key), "gameplay", "gameplay"
    if key == "meleeSpellPerClass" then row.companionWrites = { "gameplay.nameplateMeleeSpellIDByClass" }
    elseif key == "meleeSpellPerSpec" then row.companionWrites = { "gameplay.nameplateMeleeSpellIDBySpec" } end
    if row[1] == "slider" then row[4][5] = layout.width or 280
    elseif row[1] == "dropdown" then row[4][3] = layout.width or 280 end
    row[5] = { layout.x, layout.y }
    row.get = function()
        local value = Gameplay()[key]
        if value == nil then return fallback end
        if key == "combatTimerBrackets" then
            if value == true then return "square" end -- Legacy checkbox.
            for _, item in ipairs(row[4][2]) do
                if item.value == value then return value end
            end
            return fallback
        end
        if row[1] == "slider" then return tonumber(value) or fallback end
        if row[1] == "flowToggle" then return value and true or false end
        return value
    end
    row.write = { call = AP.SetValue, source = Gameplay, args = { apply or defaultApply }, dropdownDefault = fallback,
        returns = true } --[[schema setter: AdvancedGameplay.1]]
    return row
end
local function SwitchAt(ctx, section, label, x, y, width, key, apply, meta)
    local fallback = Schema.Default("gameplay", key)
    return AP.Row(ctx, section, { "switch", key, fallback, { label, x, y, width },
        meta = meta, scope = "gameplay", domain = "gameplay",
        get = function() return AP.BoolValue(Gameplay(), key, fallback) end,
        write = { call = AP.SetValue, source = Gameplay, args = { apply }, returns = true }, --[[schema setter: AdvancedGameplay.2]]
    })
end
local function BindGameplayText(ctx,list,input,getValue,setValue,metadata,apply,label)
    local write
    if metadata.settingKey == "gameplay.combatStateEnterText" or metadata.settingKey == "gameplay.combatStateLeaveText" then
        write = { source = Gameplay, convert = function(value) return tostring(value or "") end,
            after = apply } --[[schema setter: H4.AdvancedGameplay.Text]]
    end
    Schema.Bind(ctx, input, {
        id = metadata.controlId, kind = "textinput", labelKey = label, settingPath = metadata.settingKey,
        scope = "gameplay", applyDomain = "gameplay", meta = metadata, commitOnBlur = true,
        get = getValue, customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
        set = not write and function(value) setValue(value) apply() end or nil, write = write,
    })
    M.AppendValues(list, input)
end
local function GameplayContentWidth(ctx)
    return min(tonumber(M.formContentMaxWidth) or 980, tonumber(ctx.width) or 900)
end
local TOTEM_LAYOUT_KEYS = { "playerTotemsIconSize", "playerTotemsOffsetX", "playerTotemsOffsetY",
    "playerTotemsAnchor", "playerTotemsAnchorFrom", "playerTotemsAnchorTo" }
-- Search metadata plus schema declaration for one totem button; only Preview reads runtime state.
local function RegisterTotemButton(button, label, path, classification, domain, getState)
    local meta = Meta(path, classification)
    RegisterControl(button, meta, label, "button")
    local action = Schema.ButtonAction(button)
    Schema.Custom(button, {
        id = meta.controlId, kind = "button", labelKey = label, meta = meta,
        scope = "gameplay", applyDomain = domain, gate = TotemFrameAvailable,
        get = getState, actionKey = meta.actionKey, set = action,
        customSetReason = "Runs the totem preview command or resets the coupled totem layout fields.",
        action = action, owner = button,
    })
end
local function BindTotemActions(ctx,previewBtn,resetTotemBtn,ApplyGameplayUI)
    -- The runtime owns preview state and drops it on its own (class without a TotemFrame, or the
    -- master toggle going off), so the button reads it back rather than tracking a local flag.
    local function SyncTotemPreviewButton()
        local active = type(MSUF.MSUF_PlayerTotems_IsPreviewActive) == "function"
            and MSUF.MSUF_PlayerTotems_IsPreviewActive() == true
        T.ApplyButtonRole(previewBtn, active and "success" or "normal")
    end
    local function ToggleTotemPreview()
        if MSUF and type(MSUF.MSUF_PlayerTotems_TogglePreview) == "function" then MSUF.MSUF_PlayerTotems_TogglePreview() end
        SyncTotemPreviewButton()
    end
    previewBtn:SetScript("OnClick", ToggleTotemPreview)
    -- Like the unit and group samples, the totem sample ends with the menu.
    M.MenuRuntime:SetQuiesceSettler("totem-preview", function()
        if MSUF.MSUF_PlayerTotems_IsPreviewActive() then ToggleTotemPreview() end
    end)
    SyncTotemPreviewButton()
    RegisterTotemButton(previewBtn, "Preview", "totem_frame.preview", "ephemeral", "totemPreview",
        MSUF.MSUF_PlayerTotems_IsPreviewActive)
    resetTotemBtn:SetScript("OnClick", function()
        local g = Gameplay()
        for _, key in ipairs(TOTEM_LAYOUT_KEYS) do g[key] = Schema.Default("gameplay", key) end
        ApplyGameplayUI()
        if M.RequestRefresh then M.RequestRefresh(ctx, "advanced-gameplay-totems-reset") elseif M.Refresh then M.Refresh(ctx) end
    end)
    RegisterTotemButton(resetTotemBtn, "Reset TotemFrame layout", "totem_frame.reset_layout", "action", "gameplay")
    return SyncTotemPreviewButton
end
local function StyleMeleeSpellInput(spellInput, spellInputW)
    if spellInput then
        spellInput:SetSize(spellInputW, T.controlHeights.input)
        if spellInput._msuf2Title then
            spellInput._msuf2Title:SetTextColor(T.colors.text[1], T.colors.text[2], T.colors.text[3], 1)
            spellInput._msuf2Title:SetWidth(spellInputW)
        end
        if T.CreateSuperellipseLayers then
            local fill, edge = T.CreateSuperellipseLayers(spellInput, "_msuf2SpellInput", 1, "BACKGROUND", "OVERLAY")
            spellInput._msuf2SpellInputFill = fill
            spellInput._msuf2SpellInputEdge = edge
        end
        PaintSpellInput(spellInput, 0.58, true, true)
        spellInput:HookScript("OnEditFocusGained", function(self) PaintSpellInput(self, 0.95, false, false) end)
        spellInput:HookScript("OnEditFocusLost", function(self) PaintSpellInput(self, 0.58, false, true) end)
        spellInput:HookScript("OnShow", function(self) PaintSpellInput(self, 0.58, true, true) end)
    end
end

-- Layout geometry of one section. `requested` caps the stacked control width and the column
-- width; `width` is the raw section width the label rows measure against.
local function SectionGeometry(ctx, section, requested)
    local sectionW = tonumber(section._msuf2Width) or GameplayContentWidth(ctx)
    local cardW = max(220, sectionW - 28)
    local gap = 36
    local colW = max(120, floor((max(160, cardW - 32) - gap) * 0.5))
    return {
        width = section._msuf2Width or ctx.width or 900, cardW = cardW,
        controlW = min(requested, max(120, sectionW - 60)),
        left = 32, right = 32 + colW + gap, colW = min(requested, colW), requested = requested,
    }
end
-- Stacked layouts put every control at x = 30 with the control width; wide layouts use two columns.
local function Columns(stacked, g)
    if stacked then return 30, 30, g.controlW end
    return g.left, g.right, g.colW
end
local function OpenSection(env, opts, id, title, stackedHeight, wideHeight, expanded, fill)
    local stacked = GameplayContentWidth(env.ctx) < 620
    env.b:LazyCollapsibleSection(id, title, stacked and stackedHeight or wideHeight, expanded,
        function(section) fill(env, section, stacked) end, opts)
end
-- A body builds lazily, so its gate group binds with it; ApplyGameplayUI refreshes every bound group.
local function BindSectionGates(env, entries, also)
    env.gates[#env.gates + 1] = M.BindGateGroup(env.ctx, Gameplay, entries, { also = also })
end
local function AddCards(section, cardW, ys)
    for i = 1, #ys, 2 do W.ControlCardBackdrop(section, 14, ys[i], cardW, ys[i + 1]) end
end
local function AddRow(env, list, section, key, x, y, width, apply)
    local spec = GameplayRow(env.declarations, key, { x = x, y = y, width = width }, apply, env.apply)
    if spec[1] == "slider" then spec.roundStep = true end
    local widget = AP.Row(env.ctx, section, spec)
    list[#list + 1] = widget
    return widget
end
-- Rows are { key, wide column, stacked y, wide y, stacked width cap, wide width cap, apply }.
local function PlaceRows(env, list, section, stacked, g, rows)
    local placed = {}
    for i = 1, #rows do
        local r = rows[i]
        if stacked then
            placed[i] = AddRow(env, list, section, r[1], 30, r[3], r[5] and min(r[5], g.controlW) or g.controlW, r[7])
        else
            placed[i] = AddRow(env, list, section, r[1], r[2] == 2 and g.right or g.left, r[4],
                r[6] and min(r[6], g.colW) or g.colW, r[7])
        end
    end
    env.ctx:AddResizeCallback(function()
        local geometry = SectionGeometry(env.ctx, section, g.requested)
        for i = 1, #rows do
            local r = rows[i]
            if placed[i] then
                local x = stacked and 30 or (r[2] == 2 and geometry.right or geometry.left)
                local y = stacked and r[3] or r[4]
                local cap = stacked and r[5] or r[6]
                local available = stacked and geometry.controlW or geometry.colW
                W.MoveWidget(placed[i], section, x, y, cap and min(cap, available) or available)
            end
        end
    end)
end
-- What PlaceRows does not build follows its column on a resize of the wide layout. Parts are { widget, column, dw }: a width
-- that follows the column too is the column width plus dw.
local function FollowColumns(env, section, stacked, g, parts)
    if stacked then return end
    for i = 1, #parts do
        local part = parts[i]
        local _, _, _, x, y = part[1]:GetPoint()
        part.dx = (part[1]._msuf2ContextLayoutX or x) - (part[2] == 2 and g.right or g.left)
        part.y = part[1]._msuf2ContextLayoutY or y
    end
    env.ctx:AddResizeCallback(function()
        local geometry = SectionGeometry(env.ctx, section, g.requested)
        for i = 1, #parts do
            local part = parts[i]
            local widget, width = part[1], part[3] and geometry.colW + part[3]
            W.MoveWidget(widget, section, (part[2] == 2 and geometry.right or geometry.left) + part.dx, part.y, width)
            if width and not widget._msuf2ControlKind then widget:SetWidth(width) end
        end
    end)
end
local Specs, Text, Layers = M.EditorSpecs, MSUF.GameplayText, MSUF.FontLayers
local function OwnText(base)
    return Text.Own(M.EnsureDB().gameplay, base)
end
-- Choosing Custom again revives the saved style. Editing a linked field starts
-- from the current parent instead, so no unrelated value changes on screen.
local function SetTextOwner(custom, base, apply, key, value)
    if M.BlockCombatAction() or custom == OwnText(base) then return false end
    local g = Gameplay()
    return M.RunWithHistory(M.Tr(Specs.HUDTexts[base].label), "menu:font:gameplay." .. base, function()
        if custom then
            local source, prefix = Text.Source(g, base)
            Layers.Begin(g, base, source, prefix, key == nil)
        else g[base .. "Own"] = false end
        if key then g[key] = value end
        apply()
        return true
    end)
end
function Specs.GameplayTextOwner(row)
    return Specs.LinkedTextOwner(row, row.parentLabel, function() return OwnText(row.base) end,
        function(custom) SetTextOwner(custom, row.base, ApplyGameplay) end)
end
function Specs.WriteGameplayText(base, key, value, apply)
    if key == base .. "Font" and (value == nil or value == "") then return SetTextOwner(false, base, apply) end
    if key ~= Specs.HUDTexts[base].size and not OwnText(base) then
        return SetTextOwner(true, base, apply, key, value)
    end
    return AP.SetValue(Gameplay(), key, value, apply)
end
local function AddTextControls(env, section, stacked, geo, base, top, title, historySource)
    local role = Specs.HUDTexts[base]
    W.AttachContextColorReferences(section, role.colors, { title = title, historySource = historySource, offsetY = -8 })
    local gates, placed = {}, {}
    local function Position(i, geometry)
        local x1, x2, width = Columns(stacked, geometry)
        local line = stacked and i or math.ceil(i / 2)
        return i % 2 == 1 and x1 or x2, top - 10 - line * 62, width
    end
    AddCards(section, geo.cardW, { top, (stacked and #role.fields or math.ceil(#role.fields / 2)) * 62 + 74 })
    local ownKey = base .. "Own"
    local writes = { "gameplay." .. ownKey }
    for _, suffix in ipairs(Layers.fields) do writes[#writes + 1] = "gameplay." .. base .. suffix end
    local labels = VT(false, base == "combatState" and "Combat Timer" or "Global Font", true, "Custom")
    local owner = AP.Row(env.ctx, section, {
        "segment", ownKey, false, { "Text Style", labels, min(420, geo.width - 60) }, { 30, top - 10 },
        scope = "gameplay", domain = "gameplay", meta = Meta("setting." .. ownKey), companionWrites = writes,
        get = function() return OwnText(base) end,
        write = { call = SetTextOwner, valueOnly = true, args = { base, env.applyText } },
    })
    gates[1] = { controls = owner, on = function(g) return g[role.gate] == true end }
    for i, def in ipairs(role.fields) do
        local x, y, width = Position(i, geo)
        local decl = Specs.HUDTextDeclaration(role, def, width, env.applyText)
        local row = decl.row
        row[5], row.meta, row.scope, row.domain = { x, y }, Meta("setting." .. row[2]), "gameplay", "gameplay"
        if def.key == "Font" then row.meta.reapplySelection = true end
        row.companionWrites = writes
        if decl.switch then row[1], row[4] = "switch", { def.label, x, y, width - 46 } end
        local widget = AP.Row(env.ctx, section, row)
        if decl.afterBind then decl.afterBind(widget, decl.enabled) end
        placed[i] = widget
        gates[i + 1] = { controls = widget, on = decl.enabled }
    end
    BindSectionGates(env, gates)
    env.ctx:AddResizeCallback(function()
        local geometry = SectionGeometry(env.ctx, section, geo.requested)
        W.MoveWidget(owner, section, 30, top - 10, min(420, geometry.width - 60))
        for i, widget in ipairs(placed) do
            local x, y, width = Position(i, geometry)
            W.MoveWidget(widget, section, x, y, width)
        end
    end)
end
local function AddLockTooltip(toggle, text)
    if type(M.AddTooltip) == "function" and toggle then
        M.AddTooltip(toggle, "Lock position", text, { hook = true, labelHit = true })
    end
end
-- The combat colors are edited on the Colors page; the link opens the row it names there.
local function CombatColorsLink(section, x, y, path, settingKey, rowLabel)
    local link = T.Button(section, "Colors > Combat Feedback", 200, T.controlHeights.button)
    link:SetPoint("TOPLEFT", section, "TOPLEFT", x, y)
    T.CenterButtonLabel(link)
    M.AddTooltip(link, "Colors > Combat Feedback", "Open the Colors page at its Combat Feedback section.", { hook = true })
    link:SetScript("OnClick", function() M.OpenExactSettingControl(settingKey, rowLabel, "opt_colors") end)
    RegisterControl(link, Meta(path, "navigation", { navigationKey = "opt_colors" }), "Colors > Combat Feedback", "button")
    return link
end
local function AddGameplayTextInput(env, list, input, key)
    return BindGameplayText(env.ctx, list, input, function() return Gameplay()[key] or Schema.Default("gameplay", key) end,
        function(v) Gameplay()[key] = tostring(v or "") end, Meta("setting." .. key), env.apply,
        key == "combatStateEnterText" and "Enter text" or "Leave text")
end
local function CurrentMeleeSpellID()
    if type(M.GetGameplayMeleeSpellID) == "function" then return M.GetGameplayMeleeSpellID(Gameplay()) end
    return tonumber(Gameplay().nameplateMeleeSpellID) or 0
end
local function SpellName(id)
    if type(M.GetGameplaySpellName) == "function" then return M.GetGameplaySpellName(id) end
    return nil
end
local function SeedMeleeScope(scope)
    if type(M.SeedGameplayMeleeSpellScope) == "function" then M.SeedGameplayMeleeSpellScope(scope) end
end
local function SetMeleeSpellID(value)
    if type(M.SetGameplayMeleeSpellID) == "function" then return M.SetGameplayMeleeSpellID(value) end
    Gameplay().nameplateMeleeSpellID = floor((tonumber(value) or 0) + 0.5)
end

local TIMER_ROWS = {
    { "combatTimerAnchor", 2, -88, -48, 220, 220 },
    { "combatFontSize", 1, -148, -94, nil, 270 },
    { "lockCombatTimer", 2, -274, -110 },
    { "combatTimerClickThrough", 2, -306, -142 },
    { "combatTimerBrackets", 1, -214, -156, 220, 220 },
}
local TIMER_OFFSET_ROWS = {
    { "combatOffsetX", 1, -402, -270 },
    { "combatOffsetY", 2, -472, -270 },
}
local function BuildGameplayTimer(env, timer, stacked)
    local controls = {}
    local geo = SectionGeometry(env.ctx, timer, 300)
    local x1, _, w = Columns(stacked, geo)
    AddCards(timer, geo.cardW, stacked and { -38, 306, -360, 238 } or { -38, 180, -232, 150 })
    local enable = SwitchAt(env.ctx, timer, "Combat Timer", x1, -48, min(230, w), "enableCombatTimer", env.apply, Meta("timer.enabled"))
    PlaceRows(env, controls, timer, stacked, geo, TIMER_ROWS)
    LabelAt(timer, "Timer position (offset)", 30, stacked and -370 or -242, 260, "GameFontHighlightSmall", T.colors.muted)
    PlaceRows(env, controls, timer, stacked, geo, TIMER_OFFSET_ROWS)
    CombatColorsLink(timer, 30, stacked and -572 or -356, "timer.open_colors", "gameplay.combatTimerColor", "Combat timer text color")
    AddTextControls(env, timer, stacked, geo, "combatTimer", stacked and -614 or -398, "Combat Timer Color", "menu:gameplay-timer-color")
    -- controls[3] is the timer's "Lock position" toggle in both layouts above.
    AddLockTooltip(controls[3], "While unlocked, the Combat Timer stays visible out of combat as a movable 0:00 placeholder. Drag it with the mouse or nudge "
        .. "it with the arrow keys - with click-through enabled, hold ALT to drag. Lock it to freeze the position.")
    BindSectionGates(env, { { enable = enable, controls = controls, on = function(g) return g.enableCombatTimer == true end,
        reason = W.TurnOnReason("Combat Timer", function() return Gameplay().enableCombatTimer == true end) } })
end

local STATE_ROWS = {
    { "combatStateFontSize", 1, -258, -152 },
    { "combatStateDuration", 2, -328, -152 },
    { "combatStateOffsetX", 1, -398, -238 },
    { "combatStateOffsetY", 2, -468, -238 },
    { "combatStateAnchor", 1, -538, -312, 220, 220 },
}
local function BuildGameplayState(env, state, stacked)
    local controls = {}
    local geo = SectionGeometry(env.ctx, state, 260)
    local x1, x2, w = Columns(stacked, geo)
    AddCards(state, geo.cardW, stacked and { -38, 196, -250, 352 } or { -38, 136, -144, 228 })
    local enable = SwitchAt(env.ctx, state, "Combat Enter/Leave", x1, -40, min(270, w), "enableCombatStateText", env.apply, Meta("combat_state.enabled"))
    local lock = AddRow(env, controls, state, "lockCombatState", x2, stacked and -74 or -40)
    local inputW = stacked and w or min(220, w)
    local enterInput = MoveWidget(W.TextInput(state, "Enter text", inputW), state, x1, stacked and -120 or -86)
    local leaveInput = MoveWidget(W.TextInput(state, "Leave text", inputW), state, x2, stacked and -174 or -86)
    PlaceRows(env, controls, state, stacked, geo, STATE_ROWS)
    FollowColumns(env, state, stacked, geo, { { lock, 2 }, { leaveInput, 2 } })
    AddLockTooltip(lock, "While unlocked, the Combat Enter/Leave text is shown permanently as a movable handle. Drag it with the mouse or nudge it "
        .. "with the arrow keys. Lock it so the text only appears when entering or leaving combat.")
    AddGameplayTextInput(env, controls, enterInput, "combatStateEnterText")
    AddGameplayTextInput(env, controls, leaveInput, "combatStateLeaveText")
    AddTextControls(env, state, stacked, geo, "combatState", stacked and -618 or -388, "Combat State Colors", "menu:gameplay-state-colors")
    BindSectionGates(env, { { enable = enable, controls = controls, on = function(g) return g.enableCombatStateText == true end,
        reason = W.TurnOnReason("Combat Enter/Leave", function() return Gameplay().enableCombatStateText == true end) } })
end

local TOTEM_ROWS = {
    { "playerTotemsIconSize", 2, -238, -84 },
    { "playerTotemsOffsetX", 2, -308, -168 },
    { "playerTotemsOffsetY", 2, -378, -252 },
    { "playerTotemsAnchor", 1, -558, -300, 220, 220 },
}
local function BuildGameplayTotems(env, sec, stacked)
    local ctx, controls = env.ctx, {}
    local geo = SectionGeometry(ctx, sec, 300)
    local x1, _, w = Columns(stacked, geo)
    local description = TotemFrameAvailable()
        and "Uses Blizzard TotemFrame; MSUF only re-anchors it out of combat."
        or "Blizzard TotemFrame is not available on this client."
    AddCards(sec, geo.cardW, stacked and { -38, 584 } or { -38, 334 })
    LabelAt(sec, "Totem / Statue frame", x1, -38, min(360, stacked and geo.width - 60 or w), "GameFontNormalSmall", T.colors.text)
    LabelAt(sec, description, x1, -60, min(520, stacked and geo.width - 60 or geo.cardW - 32), "GameFontDisableSmall", T.colors.muted)
    local enable = SwitchAt(ctx, sec, "Blizzard TotemFrame", x1, -92, min(300, w), "enablePlayerTotems", env.apply, Meta("totem_frame.enabled"))
    local previewBtn = T.Button(sec, "Preview", stacked and min(120, w) or 120, T.controlHeights.button)
    previewBtn:SetPoint("TOPLEFT", sec, "TOPLEFT", stacked and 32 or x1, -128)
    local resetTotemBtn = T.Button(sec, "Reset TotemFrame layout", stacked and min(190, w) or 190, T.controlHeights.button)
    local anchorGap = 12
    -- Buttons live in the left column; the sliders own everything from the right column on. Returns how far the pair pushes
    -- the rows below it down, and the width of the From/To dropdowns: they share one row, so both come out of the same split.
    -- Sizing the width and the second column from unrelated formulas let them overlap each other and bleed into the slider
    -- column at every content width.
    local function PlaceLeftColumn(g)
        local btnRowW = max(160, g.right - g.left - 12)
        T.FitButtonWidth(previewBtn, 90, btnRowW)
        local previewW = previewBtn:GetWidth() or 120
        local resetW = T.MeasureButtonWidth(resetTotemBtn, 140, btnRowW)
        resetTotemBtn:SetWidth(resetW)
        resetTotemBtn:ClearAllPoints()
        -- Long translations ("Réinitialiser la disposition TotemFrame") cannot share the row with
        -- Preview, so the pair wraps to a second line instead of truncating.
        local wrapped = (previewW + 12 + resetW) > btnRowW
        if wrapped then
            resetTotemBtn:SetPoint("TOPLEFT", previewBtn, "BOTTOMLEFT", 0, -8)
        else
            resetTotemBtn:SetPoint("TOPLEFT", previewBtn, "TOPRIGHT", 12, 0)
        end
        return wrapped and 30 or 0, min(180, max(96, floor((btnRowW - anchorGap) * 0.5)))
    end
    local rowShift, anchorW = 0, min(220, w)
    if stacked then
        resetTotemBtn:SetPoint("TOPLEFT", sec, "TOPLEFT", 32, -160)
        T.FitButtonWidth(previewBtn, 90, max(120, geo.cardW - 64))
        T.FitButtonWidth(resetTotemBtn, 140, max(190, geo.cardW - 64))
    else
        rowShift, anchorW = PlaceLeftColumn(geo)
    end
    local tip = LabelAt(sec, "Tip: Move the preview via mousedrag or arrow keys.", x1, stacked and -196 or -158 - rowShift,
        min(520, stacked and geo.width - 60 or geo.cardW - 32), "GameFontDisableSmall", T.colors.muted)
    PlaceRows(env, controls, sec, stacked, geo, TOTEM_ROWS)
    local fromY = stacked and -448 or -202 - rowShift
    local anchorFrom = AddRow(env, controls, sec, "playerTotemsAnchorFrom", x1, fromY, anchorW)
    local anchorTo = AddRow(env, controls, sec, "playerTotemsAnchorTo", stacked and 30 or x1 + anchorW + anchorGap,
        stacked and -502 or fromY, anchorW)
    if not stacked then
        ctx:AddResizeCallback(function()
            rowShift, anchorW = PlaceLeftColumn(SectionGeometry(ctx, sec, geo.requested))
            W.MoveWidget(tip, sec, x1, -158 - rowShift)
            W.MoveWidget(anchorFrom, sec, x1, -202 - rowShift, anchorW)
            W.MoveWidget(anchorTo, sec, x1 + anchorW + anchorGap, -202 - rowShift, anchorW)
        end)
    end
    local SyncTotemPreviewButton = BindTotemActions(ctx, previewBtn, resetTotemBtn, env.apply)
    local function NoTotemReason()
        if not TotemFrameAvailable() then return M.Tr("Blizzard TotemFrame is not available on this client.") end
    end
    W.SetControlDisabledReason(enable, NoTotemReason)
    -- TotemFrame availability follows the same native frame as the runtime owner.
    BindSectionGates(env, {
        { enable = enable, controls = { previewBtn, resetTotemBtn }, enableOn = TotemFrameAvailable, on = TotemFrameAvailable,
            reason = "Blizzard TotemFrame is not available on this client." },
        { controls = controls, on = function(g) return TotemFrameAvailable() and g.enablePlayerTotems == true end,
            reason = W.ReasonChain(NoTotemReason,
                W.TurnOnReason("Blizzard TotemFrame", function() return Gameplay().enablePlayerTotems == true end)) },
    }, SyncTotemPreviewButton)
end

local CROSS_ROWS = {
    { "crosshairThickness", 2, -560, -378 },
    { "crosshairSize", 2, -630, -448 },
}
local function BuildGameplayCrosshair(env, cross, stacked)
    local ctx, controls, meleeControls = env.ctx, {}, {}
    if W.AttachContextColorReferences then
        W.AttachContextColorReferences(cross, { "gameplay.crosshair_in", "gameplay.crosshair_out" }, {
            title = "Combat crosshair colors",
            note = "Used when melee-range coloring is enabled.",
            historySource = "menu:gameplay-crosshair-colors",
            offsetY = -8,
        })
    end
    local geo = SectionGeometry(ctx, cross, 300)
    local x1, x2, w = Columns(stacked, geo)
    local controlX = x2
    local leftCard, rightCard
    local spellInputW = min(260, w)
    local function MeleeScopeApply(key, scope)
        return function()
            if Gameplay()[key] then SeedMeleeScope(scope) end
            env.apply()
        end
    end
    if stacked then
        AddCards(cross, geo.cardW, { -38, 332, -390, 346 })
    else
        leftCard = W.ControlCardBackdrop(cross, x1 - 14, -38, w + 28, 158)
        rightCard = W.ControlCardBackdrop(cross, controlX - 14, -38, w + 28, 500)
    end
    local enable = SwitchAt(ctx, cross, "Combat Crosshair", controlX, -40, min(390, w), "enableCombatCrosshair", env.apply, Meta("crosshair.enabled"))
    local meleeColor = AddRow(env, controls, cross, "enableCombatCrosshairMeleeRangeColor", controlX, -74)
    local noteX = controlX + 24
    local spellNote = LabelAt(cross, "Uses the spell selected below.", noteX, -104, min(420, stacked and geo.width - 82 or w),
        "GameFontDisableSmall", T.colors.muted)
    local noSpellWarn = LabelAt(cross, "Choose a spell you have learned.", noteX, -126,
        min(520, stacked and geo.width - 82 or w - 24), "GameFontNormalSmall", { 1, 0.55, 0.1, 1 })
    local spellInput = MoveWidget(W.TextInput(cross, "Choose spell ID or name", spellInputW), cross, controlX, -178)
    local infoX, infoW = stacked and 30 or x2, min(360, stacked and geo.width - 60 or w)
    local selectedSpellText = LabelAt(cross, "", infoX, -242, infoW, "GameFontDisableSmall", T.colors.muted)
    local usedByText = LabelAt(cross, "Used by: Crosshair melee-range color.", infoX, -264, infoW, "GameFontDisableSmall", T.colors.muted)
    AddRow(env, controls, cross, "meleeSpellPerClass", controlX, -298, nil, MeleeScopeApply("meleeSpellPerClass", "class"))
    AddRow(env, controls, cross, "meleeSpellPerSpec", controlX, -332, nil,
        MeleeScopeApply("meleeSpellPerSpec", "spec"))
    local classSpellToggle, specSpellToggle = controls[#controls - 1], controls[#controls]
    local preview = T.Panel(cross, nil, { 0, 0, 0, 0.92 }, T.colors.borderSoft)
    preview:SetPoint("TOPLEFT", cross, "TOPLEFT", stacked and 32 or x1, stacked and -412 or -50)
    preview:SetSize(stacked and min(260, max(160, geo.cardW - 28)) or spellInputW, 120)
    PlaceRows(env, controls, cross, stacked, geo, CROSS_ROWS)
    local colorsLink = CombatColorsLink(cross, infoX, stacked and -706 or -514, "crosshair.open_colors",
        "gameplay.crosshairInRangeColor", "Crosshair in-range color")
    StyleMeleeSpellInput(spellInput, spellInputW)
    FollowColumns(env, cross, stacked, geo, { { leftCard, 1, 28 }, { rightCard, 2, 28 }, { enable, 2, 0 }, { meleeColor, 2 },
        { spellNote, 2, 0 }, { noSpellWarn, 2, -24 }, { spellInput, 2 }, { selectedSpellText, 2, 0 }, { usedByText, 2, 0 },
        { classSpellToggle, 2 }, { specSpellToggle, 2 }, { colorsLink, 2 } })
    BindGameplayText(ctx, controls, spellInput,
        function()
            local id = CurrentMeleeSpellID()
            return id > 0 and tostring(id) or ""
        end,
        function(v) SetMeleeSpellID(v) end,
        Meta("crosshair.melee_spell"), env.apply, "Choose spell ID or name")
    M.AppendValues(meleeControls, spellInput, classSpellToggle, specSpellToggle)
    local bars = {}
    for i = 1, 2 do
        bars[i] = PixelLayoutRegion(preview:CreateTexture(nil, "ARTWORK"))
        bars[i]:SetColorTexture(1, 1, 1, 1)
        bars[i]:SetPoint("CENTER", preview, "CENTER", 0, 0)
    end
    preview.horiz, preview.vert = bars[1], bars[2]
    local previewRefresh = function()
        local g = Gameplay()
        local id = CurrentMeleeSpellID()
        local name = SpellName(id)
        if selectedSpellText then T.SetTranslatedText(selectedSpellText,
            (id > 0 and M.Format("Selected: %s (%d)", name or M.Tr("Spell"), id)) or M.Tr("Selected: none")) end
        local rangeColor = g.enableCombatCrosshairMeleeRangeColor == true
        -- An empty editable selection can still have a runtime override.
        local missingSpell = rangeColor and id <= 0 and MSUF.Gameplay.ResolveCrosshairRangeSpellID(g) <= 0
        if noSpellWarn then noSpellWarn:SetShown(missingSpell) end
        MSUF.Gameplay.PaintCrosshairGeometry(preview, tonumber(g.crosshairSize), tonumber(g.crosshairThickness))
        local color = g.crosshairInRangeColor
        local r, gr, b = (color and color[1]) or 0, (color and color[2]) or 1, (color and color[3]) or 0
        if rangeColor and not missingSpell then
            local c = g.crosshairOutRangeColor
            r, gr, b = (c and c[1]) or 1, (c and c[2]) or 0, (c and c[3]) or 0
        end
        for i = 1, 2 do
            local bar = bars[i]
            bar:SetVertexColor(r or 1, gr or 0, b or 0, g.enableCombatCrosshair and 1 or 0.35)
        end
    end
    -- The rows combine client availability and the user's master toggle.
    BindSectionGates(env, {
        { enable = enable, controls = controls, on = function(g) return g.enableCombatCrosshair == true end,
            reason = W.TurnOnReason("Combat Crosshair", function() return Gameplay().enableCombatCrosshair == true end) },
        { controls = meleeControls, on = MeleeRangeEnabled,
            reason = W.TurnOnReason("Crosshair: color by melee range to target (green=in range, red=out)",
                function() return MeleeRangeEnabled(Gameplay()) end) },
        { controls = specSpellToggle, on = MeleeSpecEnabled,
            reason = "Specialization data is not available for this character yet." },
    }, previewRefresh)
end

local function BuildGameplay(ctx)
    local b = W.PageBuilder(ctx)
    local gates = {}
    local function ApplyGameplayUI()
        -- Gameplay edits often change both enabled state and preview visibility. Apply the
        -- runtime once, then refresh the gate groups of the built sections; each also refreshes its preview.
        ApplyGameplay()
        for i = 1, #gates do gates[i]() end
    end
    local function ApplyTextStyle()
        ApplyGameplayUI()
        M.RequestRefresh(ctx, "gameplay-text-style")
    end
    local function anchorValues(setting, id)
        local exclude = id and "external:msuf_gameplay:" .. id
        return function() return M.FrameAnchorValues(Gameplay()[setting], exclude, setting == "combatTimerAnchor") end
    end
    local env = { ctx = ctx, b = b, apply = ApplyGameplayUI, applyText = ApplyTextStyle, gates = gates,
        declarations = GameplayDeclarations(anchorValues, M.UnitSectionsShared.PointValues()) }
    -- The click frame builds every header and the Combat Timer body only: each later open body builds in a visible
    -- frame of its own after the page (under the Suite Skin's content fade when it runs), a closed body on its first open.
    local function Shell(body) Schema.Section(body, "gameplay") end
    local first, later = { shell = Shell }, { shell = Shell, deferOpen = true }
    --- Old order: Combat Timer, Combat Enter/Leave, Class-specific toggles, Combat Crosshair.
    OpenSection(env, first, "gameplay_timer", "Combat Timer", 1088, 684, true, BuildGameplayTimer)
    OpenSection(env, later, "gameplay_state", "Combat Enter/Leave", 1092, 674, false, BuildGameplayState)
    OpenSection(env, later, "gameplay_class_specific", "Class-specific toggles", 684, 448, false, BuildGameplayTotems)
    OpenSection(env, later, "gameplay_crosshair", "Combat Crosshair", 800, 588, false, BuildGameplayCrosshair)
    ctx:SetContentHeight(math.abs(b.y) + 42)
end
M.RegisterPage("gameplay", { title = "Gameplay", build = BuildGameplay, version = 10 })
