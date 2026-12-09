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
    class = { width = { 30, 800 }, height = { 1, 40 }, fontSize = { 6, 32 }, outline = { 0, 8 }, alpha = { 0, 1 } },
    power = { width = { 20, 800 }, height = { 2, 80 }, fontSize = { 6, 48 }, orb = { 20, 160 }, outline = { 0, 8 } },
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
        for _, slot in ipairs({ "Left", "Center", "Right" }) do
            keys["player.powerText" .. slot .. "FontSize"] = true
            keys["player.powerText" .. slot .. "OffsetX"] = true
            keys["player.powerText" .. slot .. "OffsetY"] = true
        end
    elseif kind == "extras" then
        for key in pairs(M.ResourceExtrasPage.SettingKeys()) do keys[key] = true end
    end
    return keys
end
local function ApplyAll()
    local Parts = M.ClassPowerPageParts
    Parts.ApplyClassPower()
    Parts.ApplyDetachedPowerBar()
    Parts.ApplyPlayerHPBar()
end
-- resolve(kind) may return the width the preview shows for the bar; without one the saved width counts.
local function ResolvedWidth(db, kind, resolve)
    local shown = resolve and resolve(kind)
    if shown then return shown end
    local configured = tonumber(Read(db, FIELDS[kind].width))
    if configured and configured >= 20 then return configured end
    return tonumber(db.player.width) or 250
end
-- Copies the chosen categories from one bar to another; `after` runs once the history step is closed.
-- Returns false plus the reason when no category is selected or nothing is compatible, for the caller to show.
function Workspace.CopyResource(source, target, scopes, resolve, after)
    if M.BlockCombatAction() or not FIELDS[source] or not FIELDS[target] or target == source then return false end
    local from, to = FIELDS[source], FIELDS[target]
    local selected, changed = false, false
    for _, category in ipairs(COPY) do if scopes[category.key] then selected = true end end
    if not selected then return false, "No copy categories selected." end
    local Page = M.ClassPowerPageParts.Page
    M.RunWithHistory("Copy resource bar settings", "classpower:copy:" .. source, function()
        local db = M.EnsureDB()
        for _, category in ipairs(COPY) do
            if scopes[category.key] then
                for _, field in ipairs(category.fields) do
                    if from[field] and to[field] then
                        local value = field == "width" and ResolvedWidth(db, source, resolve) or Read(db, from[field])
                        if field == "fontSize" and source == "power" then value = Page.DetachedTextFontSize() end
                        if value ~= nil then
                            local limits = LIMITS[target][field]
                            if limits then value = math.max(limits[1], math.min(limits[2], value)) end
                            local path = to[field]
                            if field == "fontSize" and target == "power" then
                                path = "player." .. Page.DetachedTextSlots.SlotFontSizeKey("power")
                            end
                            Write(db, path, value)
                            if field == "width" then
                                Write(db, WIDTH_MODES[target], target == "power" and "manual" or "custom")
                                if target == "power" then db.player.detachedPowerBarSyncClassPower = false end
                            end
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
-- Writes the factory value of every key the kind owns as one history step; the editor asks first.
function Workspace.ResetToDefaults(kind)
    local defaults = MSUF.MSUF_CreateFactoryDefaultProfile()
    M.RunWithHistory("Reset resource bar settings", "classpower:reset:" .. kind, function()
        local db = M.EnsureDB()
        for path in pairs(KeysOf(kind)) do Write(db, path, Read(defaults, path)) end
        ApplyAll()
    end)
end
