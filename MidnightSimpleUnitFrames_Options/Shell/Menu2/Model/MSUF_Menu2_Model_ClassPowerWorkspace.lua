-- Resource kinds, exact-search preparation and the Copy to / Reset writes. Gameplay remains in ClassPower.
local _, MSUF = ...
local M = MSUF.MSUF2
local AP = M.AdvancedPage
local Workspace = {}
M.ClassPowerWorkspace = Workspace
local LABELS = { class = "Class Resource", power = "Player Power", hp = "Extra Health Bar",
    mana = "Alternative Mana", extras = "Additional resources" }
local COPY = {
    { key = "size", label = "Size", fields = { "width", "height", "orb" } },
    { key = "appearance", label = "Appearance", fields = { "texture", "background", "alpha", "outline" } },
    { key = "text", label = "Text size", fields = { "fontSize" } },
    { key = "behavior", label = "Smooth fill", fields = { "smooth" } },
}
Workspace.LABELS, Workspace.COPY = LABELS, COPY
local FIELDS = {
    class = { width = "bars.classPowerWidth", height = "bars.classPowerHeight", texture = "bars.classPowerTexture",
        background = "bars.classPowerBgTexture", alpha = "bars.classPowerBgAlpha", outline = "bars.classPowerOutline",
        fontSize = "bars.classPowerFontSize", smooth = "bars.classPowerSmoothFill" },
    power = { width = "player.detachedPowerBarWidth", height = "player.detachedPowerBarHeight", orb = "player.detachedPowerOrbSize",
        outline = "bars.detachedPowerBarOutline", fontSize = "player.powerFontSize", smooth = "player.powerSmoothFill" },
    hp = { width = "bars.playerHPBarWidth", height = "bars.playerHPBarHeight", orb = "bars.playerHPBarOrbSize",
        texture = "bars.playerHPBarTexture", background = "bars.playerHPBarBgTexture", alpha = "bars.playerHPBarBgAlpha",
        outline = "bars.playerHPBarOutline", fontSize = "bars.playerHPBarTextSize", smooth = "bars.playerHPBarSmoothFill" },
    mana = { width = "bars.altManaWidth", height = "bars.altManaHeight", fontSize = "bars.altManaTextSize", smooth = "bars.altManaSmoothFill" },
}
local WIDTH_MODES = { class = "bars.classPowerWidthMode", power = "bars.detachedPowerBarWidthMode",
    hp = "bars.playerHPBarWidthMode", mana = "bars.altManaWidthMode" }
local LIMITS = {
    class = { width = { 30, 800 }, height = { 2, 30 }, fontSize = { 6, 32 }, outline = { 0, 4 }, alpha = { 0, 1 } },
    power = { width = { 10, 800 }, height = { 2, 800 }, fontSize = { 6, 48 }, orb = { 20, 160 }, outline = { 0, 8 } },
    hp = { width = { 20, 1200 }, height = { 2, 80 }, fontSize = { 6, 48 }, orb = { 20, 160 }, outline = { 0, 8 }, alpha = { 0, 1 } },
    mana = { width = { 20, 1200 }, height = { 2, 30 }, fontSize = { 6, 48 } },
}
local function Read(db, path)
    local scope, key = path:match("^(%w+)%.(.+)$")
    return db[scope] and db[scope][key]
end
local function Write(db, path, value)
    local scope, key = path:match("^(%w+)%.(.+)$")
    db[scope] = db[scope] or {}
    db[scope][key] = AP.DeepCopyTable(value)
end
function Workspace.KindForPath(path)
    if path:find("^detached_power%.") or path == "layout.independent_powerbar_shape" then return "power" end
    if path:find("^player_hp%.") then return "hp" end
    if path:find("^alternative_mana%.") then return "mana" end
    if path:find("^resource_extras%.") then return "extras" end
    return "class"
end
function Workspace.Decorate(exact, path)
    local kind = Workspace.KindForPath(path)
    exact.searchPrepareKind, exact.searchPrepareValue = "classPowerWorkspace", kind
    local styleTab = path:match("^style%.(resources)%.") or path:match("^style%.(text)%.")
        or path:match("^style%.(opacity)%.") or path:match("^style%.(pips)%.")
    if styleTab then
        exact.searchPrepareKind, exact.searchPrepareValue = "classPowerStyleTab", styleTab
        exact.searchPrepareSettingKey = exact.settingKey
    end
    exact.prepareExactSearchTarget = function()
        if kind == "extras" then M.ResourceExtrasPreview.FocusPath(path) end
        return Workspace.Select(kind)
    end
    return exact
end
function Workspace.Select(kind)
    if not LABELS[kind] then return false end
    M.classPowerWorkspaceKey = kind
    return true
end

-- Every saved key one resource kind owns: Reset writes the factory value of each.
local function KeysOf(kind)
    local keys = {}
    for path, key in pairs(M.ClassPowerPageParts.CLASSPOWER_SETTING_KEY_BY_PATH) do
        if Workspace.KindForPath(path) == kind then keys[key] = true end
    end
    if kind == "power" then
        keys["player.detachedPowerBarShape"] = true
        keys["player.powerFontSize"] = true
        keys["player.showPowerText"], keys["player.powerTextMode"] = true, true
        -- The outline slider also writes the attached bar's border; a free bar remembers its place on the screen.
        keys["player.powerBarBorderEnabled"], keys["player.powerBarBorderThickness"] = true, true
        keys["player.detachedPowerBarOriginX"], keys["player.detachedPowerBarOriginY"] = true, true
        for _, slot in ipairs({ "Left", "Center", "Right" }) do
            keys["player.powerText" .. slot .. "Custom"] = true
            keys["player.powerText" .. slot .. "FontSize"] = true
            keys["player.powerText" .. slot .. "OffsetX"] = true
            keys["player.powerText" .. slot .. "OffsetY"] = true
        end
    elseif kind == "hp" then
        for _, slot in ipairs({ "Left", "Center", "Right" }) do
            keys["bars.playerHPBarText" .. slot .. "Custom"] = true
        end
    elseif kind == "class" then
        -- This flag marks an offset that has already been converted from the
        -- Player frame to the cooldown anchor's top edge.
        keys["bars.classPowerCooldownTopAnchor"] = true
        keys["player.resourceTenths"] = true
    elseif kind == "extras" then
        for key in pairs(M.ResourceExtrasPage.SettingKeys()) do keys[key] = true end
    end
    return keys
end
local function ApplyAll(powerWidthModeChanged)
    local Parts = M.ClassPowerPageParts
    Parts.ApplyClassPower()
    if powerWidthModeChanged then Parts.ApplyDetachedPowerSource()
    else Parts.ApplyDetachedPowerBar() end
    Parts.ApplyPlayerHPBar()
end
-- Copy the active width. Player-linked Alt Mana has an inset of two units
-- on either side (AM_Layout). Extra Health can follow another resource.
local function ResolvedWidth(db, kind, resolve)
    local mode = Read(db, WIDTH_MODES[kind])
    local player = tonumber(db.player.width) or 275
    if kind == "hp" and mode ~= "custom" then
        if mode == "player" then return player end
        return ResolvedWidth(db, mode == "power" and "power" or "class", resolve)
    end
    if kind == "mana" and mode ~= "custom" then return player - 4 end
    local shown = resolve and resolve(kind)
    if shown then return shown end
    if kind == "class" and mode ~= "custom" then return player end
    if kind == "power" and mode and mode ~= "manual" then return player end
    local configured = tonumber(Read(db, FIELDS[kind].width))
    if configured and configured >= LIMITS[kind].width[1] then return configured end
    return kind == "mana" and player - 4 or player
end
function Workspace.CanCopy(source, target, key)
    local from, to = FIELDS[source], FIELDS[target]
    if not from or not to or source == target then return false end
    for _, category in ipairs(COPY) do
        if category.key == key then
            for _, field in ipairs(category.fields) do
                if from[field] and to[field] then return true end
            end
        end
    end
    return false
end
-- Defaults used by the resource controls when an old profile lacks the key.
local DEFAULTS = {
    class = { fontSize = 16, texture = "", background = "", alpha = .3, outline = 1 },
    power = { height = 6, orb = 54, smooth = false },
    hp = { height = 6, orb = 54, fontSize = 14, texture = "", background = "", alpha = .35, outline = 1, smooth = false },
    mana = { height = 4, fontSize = 12 },
}
local function ResourceValue(db, source, field, resolve)
    if field == "width" then return ResolvedWidth(db, source, resolve) end
    if field == "height" and source == "class" then return MSUF.ClassPowerConfig.ResolveHeight(db.bars) end
    if source == "power" then
        local parts = M.ClassPowerPageParts
        if field == "fontSize" then return parts.Page.DetachedTextFontSize() end
        if field == "outline" then return parts.PlayerPowerOutline() end
        if field == "smooth" and db.player.powerChunkedFill then return false end
    end
    local value = Read(db, FIELDS[source][field])
    if value ~= nil then return value end
    if field == "smooth" and (source == "class" or source == "mana") then
        return db.bars.smoothPowerBar == true
    end
    return DEFAULTS[source][field]
end
local function StoreResourceValue(db, target, field, value)
    local parts = M.ClassPowerPageParts
    local limits = LIMITS[target][field]
    if limits then value = math.max(limits[1], math.min(limits[2], value)) end
    if target == "power" then
        if field == "outline" then return parts.SetPlayerPowerOutline(value, parts.ApplyDetachedPowerBarOutline) end
        if field == "fontSize" then
            return parts.SetPlayerTextValue(parts.Page.DetachedTextSlots.SlotFontSizeKey("power"), value, parts.ApplyDetachedPowerText)
        end
    end
    Write(db, FIELDS[target][field], value)
    if field == "width" then
        if target == "power" then
            db.player.detachedPowerBarSyncClassPower = false
        else
            Write(db, WIDTH_MODES[target], "custom")
        end
    elseif field == "smooth" and target == "power" then
        parts.ApplyDetachedPlayerPowerSmoothing()
    end
end
-- Copies the chosen categories from one bar to another; `after` runs once the history step is closed.
-- Returns false plus the reason when no category is selected or nothing is compatible, for the caller to show.
function Workspace.CopyResource(source, target, scopes, resolve, after)
    if M.BlockCombatAction() or not FIELDS[source] or not FIELDS[target] or target == source then return false end
    local from, to = FIELDS[source], FIELDS[target]
    local selected, changed = false, false
    for _, category in ipairs(COPY) do if scopes[category.key] then selected = true end end
    if not selected then return false, "No copy categories selected." end
    M.RunWithHistory("Copy resource bar settings", "classpower:copy:" .. source, function()
        local db = M.EnsureDB()
        for _, category in ipairs(COPY) do
            if scopes[category.key] then
                for _, field in ipairs(category.fields) do
                    -- Copying a manual width must not replace Player's selected cooldown source.
                    if from[field] and to[field] and (target ~= "power" or field ~= "width" or M.EditorSpecs.PowerBar.IsManualWidth(db.bars)) then
                        local value = ResourceValue(db, source, field, resolve)
                        if value ~= nil then
                            StoreResourceValue(db, target, field, value)
                            changed = true
                        end
                    end
                end
            end
        end
        if changed then ApplyAll() end
    end)
    if not changed then return false, "No compatible settings to copy." end
    if after then after() end
    return true
end
-- Shipped direct offsets fit only the shipped point: a slot anchored elsewhere keeps the rebuilt ones, as in the preview's reset.
local function ResetDirectPowerText(player, shipped)
    M.SyncDirectPowerTextOffsets(player)
    if player.directTextLayout ~= true or shipped.directTextLayout ~= true then return end
    for _, slot in ipairs({ "Left", "Center", "Right" }) do
        local key = "directPower" .. slot
        if player[key .. "Point"] == shipped[key .. "Point"] and player[key .. "RelativePoint"] == shipped[key .. "RelativePoint"] then
            player[key .. "OffsetX"], player[key .. "OffsetY"] = shipped[key .. "OffsetX"], shipped[key .. "OffsetY"]
        end
    end
end
-- Writes the factory value of every key the kind owns as one history step; the editor asks first.
function Workspace.ResetToDefaults(kind)
    local defaults = MSUF.MSUF_CreateFactoryDefaultProfile()
    M.RunWithHistory("Reset resource bar settings", "classpower:reset:" .. kind, function()
        local db = M.EnsureDB()
        local powerWidthModeChanged = kind == "power"
            and Read(db, WIDTH_MODES.power) ~= Read(defaults, WIDTH_MODES.power)
        for path in pairs(KeysOf(kind)) do Write(db, path, Read(defaults, path)) end
        -- Each resource owns only its own optional caption fields.
        local styles = db.bars.classPowerTextStyles
        if type(styles) == "table" then
            if kind == "class" then styles.resource = nil
            elseif kind == "mana" then styles.mana = nil
            elseif kind == "hp" then styles.health = nil
            elseif kind == "extras" then styles.pain, styles.arcane = nil, nil end
            if not next(styles) then db.bars.classPowerTextStyles = nil end
        end
        if kind == "power" then ResetDirectPowerText(db.player, defaults.player) end
        if kind == "class" then
            -- The slot override takes precedence over the legacy combo setting.
            local modes = db.bars.classPowerSlotColorModes
            if type(modes) ~= "table" then modes = {} end
            local factory = defaults.bars.classPowerSlotColorModes
            M.ControlSchema.ForgetProjection(modes, "COMBO_POINTS")
            modes.COMBO_POINTS = factory and factory.COMBO_POINTS
            db.bars.classPowerSlotColorModes = next(modes) and modes or nil
        end
        ApplyAll(powerWidthModeChanged)
    end)
end
