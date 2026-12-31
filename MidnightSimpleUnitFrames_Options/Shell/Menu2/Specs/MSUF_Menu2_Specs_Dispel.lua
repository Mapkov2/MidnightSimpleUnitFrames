local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- The Dispel overlay and Dispel symbol parts (7.0 page: Model/MSUF_Menu2_Model_UnitDispel.lua). The page declares both
-- cards from two row tables; so does this file, row for row, with the same read (the unit's own value, then the
-- general fallback), the same write and the same apply request. Dropdowns (incl. the symbol set picker with its
-- icon previews), sliders and toggles come from one builder. tools/tests/menu_editor_spec_equiv.lua holds each
-- row to the page's control.
local FILE = "Shell/Menu2/Specs/MSUF_Menu2_Specs_Dispel.lua"
local UNIT_APPLY_OPTS = { history = false, preview = true, auras = true, notify = false }

-- The value lists and the trigger normalizer are the page's own data, resolved on first use.
local shared
local function Shared()
    if shared then return shared end
    local VT = M.ValueTextList
    shared = {
        trigger = VT("BORDER", "Same as dispel border", "BY_ME", "Dispellable by me",
            "BY_RAID", "Dispellable by group", "DISPEL_TYPE", "Any dispel type"),
        styles = VT("FULL", "Full Frame", "TOP", "Top Fade", "BOTTOM", "Bottom Fade", "LEFT", "Left Fade", "RIGHT", "Right Fade"),
        symbolStyles = M.UnitSectionsShared.DispelSymbolStyles(),
        modes = VT("TOP", "Highest priority only", "ALL", "One per dispel type"),
        growth = VT("RIGHT", "Right", "LEFT", "Left", "UP", "Up", "DOWN", "Down"),
        strata = VT("AUTO", "Automatic", "BACKGROUND", "Background", "LOW", "Low",
            "MEDIUM", "Medium", "HIGH", "High", "DIALOG", "Dialog"),
        anchors = VT("TOPLEFT", "Top Left", "TOP", "Top", "TOPRIGHT", "Top Right", "LEFT", "Left", "CENTER", "Center",
            "RIGHT", "Right", "BOTTOMLEFT", "Bottom Left", "BOTTOM", "Bottom", "BOTTOMRIGHT", "Bottom Right"),
        normalize = MSUF.Require("MSUF_NormalizeDispelBorderTrigger", FILE),
    }
    return shared
end
local function NormalizeOverlayTrigger(value)
    if value == "BORDER" or value == "INHERIT" or value == "SAME" then return "BORDER" end
    return Shared().normalize(value)
end

local function ReadValue(unit, key, default)
    local UP = M.UnitPage
    local conf = UP.GetConf(unit)
    local value = conf and conf[key]
    if value == nil then
        local general = UP.GetGeneral()
        value = general and general[key]
    end
    if value == nil then return default end
    return value
end
local function SetValue(unit, key, value, reason)
    local owner = M.UnitPage.GetConf(unit)
    if not owner or owner[key] == value then return false end
    owner[key] = value
    M.RequestUnitDomains(unit, reason or "MSUF2_UF_DISPEL", UNIT_APPLY_OPTS)
    return true
end

local function Meta(ctx, unit, path, key)
    local meta = M.UnitPage.ControlMeta(ctx, "dispel." .. path, "setting")
    meta.settingKey = unit .. "." .. key
    meta.searchSettingKeys = { meta.settingKey, "general." .. key }
    return meta
end

-- kind, label, value list (a Shared() field), key, default, apply reason, plus the rule that enables the row. The labels
-- leave out "highlight" / "icon": each card is its own part, and the part's name says it. An opacity is stored 0-1, shown in %.
local OVERLAY = "unitDispelOverlayEnabled"
local SYMBOL = "unitDispelSymbolEnabled"
local ROWS = {
    { "overlay", "dropdown", "Detects", "trigger", "unitDispelOverlayTrigger", "BORDER", "MSUF2_UF_DISPEL_OVERLAY_TRIGGER",
        normalize = NormalizeOverlayTrigger, master = OVERLAY },
    { "overlay", "dropdown", "Style", "styles", "unitDispelOverlayStyle", "FULL", "MSUF2_UF_DISPEL_OVERLAY_STYLE", master = OVERLAY },
    { "overlay", "toggle", "Show on current health only", nil, "unitDispelOverlayOnHealth", true, "MSUF2_UF_DISPEL_OVERLAY_HEALTH", master = OVERLAY },
    { "overlay", "slider", "Opacity (%)", { 0.05, 1, 0.05 }, "unitDispelOverlayAlpha", 0.35, "MSUF2_UF_DISPEL_OVERLAY_ALPHA", master = OVERLAY,
        percent = true },
    { "symbol", "dropdown", "Icon set", "symbolStyles", "unitDispelSymbolStyle", "BLIZZARD", "MSUF2_UF_DISPEL_SYMBOL_STYLE", master = SYMBOL },
    { "symbol", "dropdown", "Show", "modes", "unitDispelSymbolMode", "ALL", "MSUF2_UF_DISPEL_SYMBOL_MODE", master = SYMBOL },
    { "symbol", "dropdown", "Detects", "trigger", "unitDispelSymbolTrigger", "BORDER", "MSUF2_UF_DISPEL_SYMBOL_TRIGGER", master = SYMBOL },
    { "symbol", "slider", "Size", { 4, 48, 1 }, "unitDispelSymbolSize", 14, "MSUF2_UF_DISPEL_SYMBOL_SIZE", master = SYMBOL },
    { "symbol", "slider", "Opacity (%)", { 0.05, 1, 0.05 }, "unitDispelSymbolAlpha", 1, "MSUF2_UF_DISPEL_SYMBOL_ALPHA", master = SYMBOL,
        percent = true },
    { "symbol", "dropdown", "Anchor", "anchors", "unitDispelSymbolAnchor", "TOPRIGHT", "MSUF2_UF_DISPEL_SYMBOL_ANCHOR", master = SYMBOL },
    { "symbol", "dropdown", "Grow", "growth", "unitDispelSymbolGrowth", "RIGHT", "MSUF2_UF_DISPEL_SYMBOL_GROWTH", master = SYMBOL, allMode = true },
    { "symbol", "slider", "Spacing", { 0, 32, 1 }, "unitDispelSymbolSpacing", 2, "MSUF2_UF_DISPEL_SYMBOL_SPACING", master = SYMBOL, allMode = true },
    { "symbol", "slider", "Layer (1-30)", { 1, 30, 1 }, "unitDispelSymbolLayer", 8, "MSUF2_UF_DISPEL_SYMBOL_LAYER", master = SYMBOL },
    { "symbol", "dropdown", "Strata", "strata", "unitDispelSymbolStrata", "AUTO", "MSUF2_UF_DISPEL_SYMBOL_STRATA", master = SYMBOL },
}

for _, def in ipairs(ROWS) do
    local section, kind, label, choices, key, default, reason = def[1], def[2], def[3], def[4], def[5], def[6], def[7]
    Specs.AddRow(("unit.dispel." .. section .. "." .. key):lower(), function(env)
        local unit = env.unit
        local normalize = def.normalize
        local row = { kind, key, default, nil, meta = Meta(env.ctx, unit, section .. "." .. key, key), scope = unit, domain = "dispel" }
        if kind == "dropdown" then
            row[4] = { label, Shared()[choices], 280 }
            row.get = function()
                local value = ReadValue(unit, key, default)
                return normalize and normalize(value) or value
            end
        elseif kind == "toggle" then
            row[4] = { label }
            row.get = function() return ReadValue(unit, key, default) ~= false end
        else
            row[4] = { label, choices[1], choices[2], choices[3], 340 }
            row.get = function() return tonumber(ReadValue(unit, key, default)) or default end
        end
        if normalize then
            row.customSetReason = "Canonicalizes client-specific dispel trigger values before the unit write."
            row.write = { call = SetValue, args = { reason }, convert = function(value) return normalize(value) end } --[[schema setter: H4.UnitDispel.3]]
        else
            row.write = { call = SetValue, args = { reason }, boolean = kind == "toggle",
                numberDefault = kind == "slider" and default or nil } --[[schema setter: UnitDispel.Rows]]
            if kind == "dropdown" then row.write.fallback = default end
        end
        return { kind = kind, row = row, beforeBind = def.percent and M.UsePercentInput or nil,
            dependents = key == "unitDispelSymbolMode" or nil,
            value = def.allMode and { "Show", "One per dispel type" } or nil,
            enabled = function(u)
            if ReadValue(u, def.master, false) ~= true then return false end
            return not def.allMode or ReadValue(u, "unitDispelSymbolMode", "ALL") == "ALL"
        end }
    end)
end

-- The master switch of each card (7.0: PrepareSwitch). Turning one on can also enable the unit's Aura sensor, which lives in
-- another profile root, so its undo step is a whole-profile one.
for _, def in ipairs({ { "overlay", "Dispel highlight", OVERLAY, "MSUF2_UF_DISPEL_OVERLAY" },
    { "symbol", "Dispel icon", SYMBOL, "MSUF2_UF_DISPEL_SYMBOL" } }) do
    local section, title, key, reason = def[1], def[2], def[3], def[4]
    Specs.AddRow("unit.dispel." .. section .. ".enabled", function(env)
        local unit = env.unit
        local meta = Meta(env.ctx, unit, section .. ".enabled", key)
        meta.historyScope = false
        -- Switching the sensor on also hides the Buff and Debuff lanes it did not show before (Parts.EnableUnitAuraSensor).
        local writes = M.AuraControls.UnitLayoutSetting(unit, { "showBuffs", "showDebuffs" }).keys
        writes[#writes + 1] = "auras3.show" .. unit:gsub("^%l", string.upper)
        return { kind = "toggle", row = { "toggle", key, false, { title }, meta = meta, scope = unit, domain = "dispel",
            tip = { title, nil, { hook = true } },
            companionWrites = writes,
            get = function() return ReadValue(unit, key, false) == true end,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            set = function(value)
                M.UnitPage.SetDispelMasterValue(unit, key, value, reason)
                if not value then Specs.StopDispelPreview(section, unit) end
            end } }
    end)
end

-- The live preview of each card (7.0: PreviewToggle): a core hook paints the live unit frame (the symbol one lets the user drag the
-- symbols), and clears when the part is left. Nothing is saved and no undo step is made. The editor lists the two rows itself
-- (Specs.DispelPreviewSettings): the catalog has no saved key to list them by. The core setter is resolved on first use; a client
-- without one (false) hides the row.
local PublicGlobals = MSUF.PublicGlobals
local PREVIEWS = {
    overlay = { label = "Preview dispel highlight", master = OVERLAY, setterName = "MSUF_SetDispelOverlayPreview",
        mode = "MSUF_DispelOverlayPreviewMode", scope = "MSUF_DispelOverlayPreviewScope", saved = "dispelOverlayPreview",
        tip = "Paints a stand-in tint on the frame so the highlight can be judged without a real dispellable debuff. " ..
            "Turns itself off when this page closes." },
    symbol = { label = "Preview dispel icons (drag)", master = SYMBOL, setterName = "MSUF_SetDispelSymbolPreview",
        mode = "MSUF_DispelSymbolPreviewMode", scope = "MSUF_DispelSymbolPreviewScope", saved = "dispelSymbolPreview",
        tip = "Shows stand-in icons on the frame and lets you drag them into position without a real debuff. " ..
            "Turns itself off when this page closes." },
}
local function PreviewSetter(def)
    local setter = def.setter
    if setter == nil then
        setter = MSUF.Optional(def.setterName) or false
        def.setter = setter
    end
    return setter
end
local function Running(def, unit) return PublicGlobals[def.mode] == true and PublicGlobals[def.scope] == unit end
-- Stops the tint (or the symbols) of this unit and clears the switch.
local function StopPreview(def, unit, control)
    local setter = Running(def, unit) and PreviewSetter(def)
    if not setter then return end
    setter(false)
    if control and control.SetChecked then control:SetChecked(false) end
end
-- A card's master switch going off ends the card's preview of the unit on every route that writes it (the row, the part's list
-- switch): a row scrolled out of view has no refresher to do it, and the preview would come back with the switch.
function Specs.StopDispelPreview(which, unit) StopPreview(PREVIEWS[which], unit) end
-- A dragged symbol writes its offsets back through the core's move handler, installed with the first symbol preview.
local dragInstalled
local function InstallSymbolDrag()
    if dragInstalled then return end
    dragInstalled = true
    MSUF.Require("MSUF_SetDispelSymbolPreviewMoveHandler", FILE)(function(scope, x, y)
        M.UnitPage.WriteDispelSymbolOffsets(tostring(scope or ""), x, y, "MSUF2_UF_DISPEL_SYMBOL_DRAG")
    end)
end

-- A row that starts a live preview stops it when the inspector no longer shows the row's part and scope (the part is left, the
-- scope changes, the inspector closes) and while the part's master switch is off. isOn(scope) answers for the master switch,
-- stop(control) clears the preview and the switch. The row also hides while it scrolls out of the inspector or its Basics list
-- drops it (EditorShellPanels PaintRows): the preview keeps running through that, and the row is remembered in ui.hiddenPreviews,
-- because a hidden row never hides again. The shell stops what is remembered when the part or the scope changes and when the
-- inspector hides (EditorShellPanels StopHiddenPreviews). The unit Dispel parts, the border tests and the group Bars part share it.
function Specs.DispelPreviewLifecycle(control, env, isOn, stop)
    local ui, unit = env.ui, env.unit
    -- Borders and Dispel share a part. A jump between them leaves the preview, scrolling within one does not.
    local part, scope, home = ui.inspectedKey, ui.scope, ui.homeKey
    local record = { part = part, scope = scope, home = home, stop = stop, isOn = isOn, unit = unit }
    -- The table exists only while a preview is remembered: the shell asks for it at every row-cache swap.
    local function Forget()
        local hidden = ui.hiddenPreviews
        if hidden then hidden[control] = nil end
    end
    control:HookScript("OnShow", Forget)
    control:HookScript("OnHide", function()
        if ui.inspector:IsVisible() and ui.inspectedKey == part and ui.scope == scope and ui.homeKey == home then
            ui.hiddenPreviews = ui.hiddenPreviews or {}
            ui.hiddenPreviews[control] = record
        else
            Forget()
            stop(control)
        end
    end)
    M.TrackRefresh(env.ctx, function() if not isOn(unit) then Forget() stop(control) end end)
end

for which, def in pairs(PREVIEWS) do
    Specs.AddRow("unit.dispel." .. which .. ".preview", function(env)
        local unit = env.unit
        local function On(scope) return ReadValue(scope, def.master, false) == true end
        -- No saved key and so no undo step: the schema declares the row ephemeral (EditorRows.BuildRow accepts that).
        local meta = M.UnitPage.ControlMeta(env.ctx, "dispel." .. which .. ".preview", "ephemeral")
        meta.ephemeralReason = "Starts a live preview on the unit frame; no profile setting is written."
        return { kind = "toggle", enabled = On, tip = Specs.Tip(def.label, def.tip),
            beforeBind = function(control) Specs.DispelPreviewLifecycle(control, env, On, function(c) StopPreview(def, unit, c) end) end,
            -- A folded shortcut has no visible row. Give it the same cleanup as a scrolled-out preview.
            foldedPreview = function(ui, active)
                local key = env.setting
                if not active then
                    if ui.hiddenPreviews then ui.hiddenPreviews[key] = nil end
                    return
                end
                ui.hiddenPreviews = ui.hiddenPreviews or {}
                ui.hiddenPreviews[key] = { part = ui.inspectedKey, scope = ui.scope, home = ui.homeKey, unit = unit,
                    isOn = On, stop = function() StopPreview(def, unit) end }
            end,
            row = { "toggle", "preview", false, { def.label }, scope = unit, domain = "preview", meta = meta,
                get = function() return Running(def, unit) end,
                customSetReason = "Changes preview or editor selection state through its existing owner.",
                set = function(value)
                    local setter = PreviewSetter(def)
                    if not setter then return end
                    if value and which == "symbol" then InstallSymbolDrag() end
                    setter(value and true or false, unit)
                end } }
    end)
end

-- The settings the unit editor appends to the Dispel part (overlay) and the Dispel Symbol part: the catalog lists rows by saved key
-- and these two have none, so the saved key below only names the row (nothing reads or writes it). A preview whose core setter
-- the client lacks is not listed.
function Specs.DispelPreviewSettings(scope)
    local list = {}
    for _, which in ipairs({ "overlay", "symbol" }) do
        local def = PREVIEWS[which]
        local control = "menu2.uf_" .. scope .. ".unit.dispel." .. which .. ".preview"
        if PreviewSetter(def) then
            list[#list + 1] = { key = control, control = control, savedKey = scope .. "." .. def.saved, page = "uf_" .. scope,
                section = "unit_dispel_" .. which, group = "look", label = def.label, kind = "toggle" }
        end
    end
    return list
end
