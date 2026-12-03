local _, MSUF = ...
local M = MSUF.MSUF2
local Sections = {}
M.UnitEditorSections = Sections

local sectionParts = { transparency = "Opacity", load_conditions = "Visibility", anchoring = "Anchor",
    unit_dispel_symbol = "Dispel Symbol", unit_dispel_overlay = "Dispel" }
local textParts = { hp = "HP Text", power = "Power Text", name = "Name and texts" }
local labels = { ["Name and texts"] = "Name", Power = "Resource Bar", Dispel = "Cleanse Color Overlay",
    ["Texture layer"] = "Texture 1", ["Player power bar"] = "Detached power bar", ["Status icons"] = "Status options" }
local groups = { Anchor = "Frame", Visibility = "Frame", Opacity = "Frame", Health = "Bars", ["Stack spacing"] = "Frame",
    ["Borders and highlights"] = "Bars", ["Absorb and heal prediction"] = "Bars", ["Name and texts"] = "Text",
    ["HP Text"] = "Text", ["Power Text"] = "Text", ["Text settings"] = "Text", Portrait = "Portrait",
    Power = "Resource Bar", ["Player power bar"] = "Resource Bar", Dispel = "Auras", ["Dispel Symbol"] = "Auras",
    ["Texture layer"] = "Texture Layer", ["Texture 2"] = "Texture Layer", ["Texture 3"] = "Texture Layer",
    ["Status icons"] = "Status icons", ["Focus kick"] = "Castbar", ["GCD bar"] = "Castbar" }
local ranks = { Anchor = 1, Visibility = 2, Opacity = 3, Health = 1, Power = 1, ["Player power bar"] = 2, ["Name and texts"] = 1,
    ["HP Text"] = 2, ["Power Text"] = 3, ["Text settings"] = 4, ["Texture layer"] = 1, ["Texture 2"] = 2, ["Texture 3"] = 3,
    ["Custom container 1"] = 4, ["Custom container 2"] = 5, ["Custom container 3"] = 6, ["Defensive Buffs"] = 7,
    ["Dots on target"] = 7, Dispel = 8, ["Dispel Symbol"] = 9 }
Sections.Order = { "Frame", "Bars", "Auras", "Text", "Portrait", "Resource Bar", "Class Resources", "Castbar", "Status icons", "Texture Layer" }
local function Destination(source, s)
    local id = s.control
    if id:find(".unit.range_fade.",1,true) then return "Visibility" end
    if id:find(".unit.inline_text.",1,true) then return "Text settings" end
    if id:find(".unit.pet_frames.hots",1,true) then return "Buffs" end
    if id:match("%.unit%.portrait%.portraitcastspellicon$") then return "Portrait" end
    if id:match("%.basics%.force_blizzard_frame$") then return "Visibility" end
    if id == "menu2.opt.bars.global.scope.override.enabled" or id:match("%.basics%.fill_direction$") then return "Health" end
    if id:find(".preview.selection.dispel_symbol_offset_", 1, true) then return "Dispel Symbol" end
    if source == "Player power bar" then return "Power" end
    if s.status and not id:find(".status.preview.", 1, true) then return "status:" .. s.status end
    if source == "Status icons" and id:find(".status.level.", 1, true) then return "status:level" end
    if s.section == "texture_layer" then
        local slot = (s.prepareValue or ""):match("^([123])_")
        return slot and slot ~= "1" and "Texture " .. slot or "Texture layer"
    end
    if sectionParts[s.section] then return sectionParts[s.section] end
    local text = id:match("%.unit%.text%.(%a+)%.") or id:match("%.unit%.text%.advanced%.(%a+)textlayer$")
    if text == "advanced" then text = id:match("%.advanced%.(%a+)textlayer$") end
    if textParts[text] then return textParts[text] end
    if source == "Dispel" then return "Borders and highlights" end
    if s.section == "bars_absorb" then return "Absorb and heal prediction" end
    if source == "Whole frame" and (s.section == "bars_textures" or s.section == "bars_slanted") then return "Health" end
    if s.section == "fonts_name_power_colors" then
        if id:find(".health.text.",1,true) then return "HP Text" end
        if id:find(".power.text.",1,true) then return "Power Text" end
    end
    if source == "Name and texts" and (s.ownerFlag or s.section == "fonts_global_font" or s.section == "fonts_text_style"
        or id == "menu2.opt.fonts.global.scope.override.enabled") and not id:find(".name.shortening.",1,true)
        and s.section ~= "fonts_name_power_colors" then return "Text settings" end
    return source
end

function Sections.HandlePart(scope, part, section, key)
    if scope == "all frames" or not part or not key then return part end
    if section == "text" then
        local lane = key:match("^(%l+)")
        if key == "hpText" then lane = "hp" elseif key == "powerText" then lane = "power" end
        return textParts[lane] or part
    end
    if section == "texture_layer" then
        local slot = key:match("^texLayer([23])$")
        return slot and "Texture " .. slot or part
    end
    if part == "Player power bar" then return "Power" end
    if section == "dispel_symbol" then return "Dispel Symbol" end
    if section == "status" then
        local id = MSUF.UFPreview.Model.NormalizeStatusPreviewId(key)
        local spec = M.UnitPage.FindStatusSpec(scope, id)
        if spec and spec.value == id then return "status:" .. id end
    end
    return part
end

local auraTitles = { layout = "Layout", setup = "Setup", appearance = "Appearance", style = "Style", bars = "Bars",
    filters = "Filters", ordering = "Ordering", blacklist = "Blacklist", whitelist = "Whitelist" }
local groupTitles = { look = "Appearance", shown = "Visibility", size = "Size", text = "Text", colors = "Colors", layer = "Layer" }
local function DetailGroup(part, s)
    if s.layer then return "Layer" end
    if s.color then return "Colors" end
    local id, section = s.control, s.section or ""
    if part.key == "Opacity" then
        if id:find(".hp",1,true) then return "Health Bar" end
        if id:find(".power",1,true) then return "Resource Bar" end
        if id:find(".ooc",1,true) then return "Out of Combat" end
    end
    if part.textureSlot then
        local field = id:match("%.texture_layer%.(.+)$") or ""
        if field:find("gradient",1,true) then return "Gradient" end
        if field:find("health",1,true) or field == "combat_state" or field == "current_target_only" then return "Visibility" end
        if field:find("alpha",1,true) then return "Opacity" end
        if field:find("anchor",1,true) or field == "width" or field == "height" then return "Placement" end
        return "Appearance"
    end
    if part.key == "Power" then
        if id:find(".detached.",1,true) or s.savedKey:find("detachedPower",1,true) then return "Detached power bar" end
        if id:find(".gradient.",1,true) then return "Gradient" end
    end
    if part.key == "Visibility" then
        if id:find(".range_fade.",1,true) then return "Range Fade" end
        local field = s.savedKey
        if field:find("Combat",1,true) or field:find("Injured",1,true) then return "Combat" end
        if field:find("Group",1,true) or field:find("Solo",1,true) or field:find("Instance",1,true) then return "Group" end
        return "Hide frame when"
    end
    if section:find("visibility",1,true) then return "Visibility" end
    if section:find("textures",1,true) then return "Textures" end
    if section:find("behavior",1,true) then return "Behavior" end
    if s.prepareKind == "unitAuraWorkspace" then
        local tool = (s.prepareValue or ""):match("_(%w+)$")
        if auraTitles[tool] then return auraTitles[tool] end
    end
    if section:find("cooldown",1,true) then return "Cooldown" end
    if section:find("_stack",1,true) then return "Stack Count" end
    if section:find("duration_bar",1,true) then return "Duration Bar" end
    if part.key == "Portrait" then
        local field = s.savedKey
        if field:find("Dragon") or field:find("Blizzard") then return "Artwork" end
        if field:find("Border") or field:find("Edge") or field:find("Shadow") then return "Border" end
        if field:find("Detached") or field:find("Placement") or field:find("Offset") then return "Placement" end
    end
    if s.textSlot then return s.textSlot == "left" and "Left" or s.textSlot == "right" and "Right" or "Center" end
    return groupTitles[s.group] or s.group
end

-- Rank native fields by the task people open each part to do. Unlisted controls stay in More Options.
local common = {
    Anchor = "anchorToUnitframe point",
    Visibility = "loadCondHideNoTarget loadCondHideOutOfCombat loadCondHideInCombat loadCondHideSolo",
    Opacity = "hpBarAlpha powerBarAlpha oocFadeEnabled oocFadeAlpha",
    Health = "healthColorMode hlOverride enableGradient verticalFillBars healthLossStyle",
    ["Borders and highlights"] = "barOutlineThickness barOutlineClassColor aggroOutlineMode",
    ["Absorb and heal prediction"] = "positive.enabled negative.enabled prediction.enabled healPredAllHealers",
    ["Name and texts"] = "nameFontSize nameTextAnchor shortening.format shortenNames",
    ["Text settings"] = "fontOverride fontKey fontMonochrome textBackdrop",
    Portrait = "portraitRender portraitPlacement portraitMode portraitShape portraitSizeOverride",
    Power = "powerBarDetached powerBarHeight playerPowerSource embedPowerBarIntoHealth",
    ["Class resource"] = "classPowerHeight classPowerWidthMode classPowerWidth classPowerAnchorToCooldown",
    ["Alt mana bar"] = "altManaHeight altManaWidthMode altManaWidth altManaTextAnchor",
    ["Extra health bar"] = "playerHPBarAnchor playerHPBarHeight playerHPBarWidthMode playerHPBarWidth",
    ["Resource marks"] = "marks.target marks.resource marks.value marks.mark marks.add",
    Castbar = "castbar.provider castbar.width_mode castbar.manual_width castbar.height castbar.show_interrupt",
    ["Castbar icon"] = "msuf2_castbar_icon_position msuf2_castbar_icon_size msuf2_castbar_icon_spacing",
    ["Castbar text"] = "msuf2_castbar_spell_position msuf2_castbar_spell_size spell_text_width_mode",
    ["Castbar time"] = "msuf2_castbar_time_format msuf2_castbar_time_position msuf2_castbar_time_size",
    ["Cast target text"] = "msuf2_castbar_target_name_position msuf2_castbar_target_name_size",
    ["Focus kick"] = "focusKickShowCastbar focusKickIconWidth focusKickIconHeight focusKickTextSize",
    Dispel = "unitDispelOverlayTrigger unitDispelOverlayStyle unitDispelOverlayAlpha",
    ["Dispel Symbol"] = "unitDispelSymbolTrigger unitDispelSymbolStyle unitDispelSymbolAnchor unitDispelSymbolMode",
    ["Texture Layer"] = "texture anchor width height",
    Auras = "aura-type icon-size size max-icons max per-row perrow anchor growth",
}

local shared = {
    Health = "barMode enableHealthGradient barTexture barOutlineThickness",
    ["Frame shape"] = "roundedFramesEnabled roundedCornerStrength slantedBarsEnabled slantedBarDirection",
    ["Name and texts"] = "fontKey boldText shortenNames shortening.format",
    Castbar = "castbarTexture castbarFillDirection castbarOutlineThickness castbarFadeEnabled",
    ["Interrupt and latency"] = "castbarShowLatency castbarInterruptFeedbackDuration kickReadyStyle kickReadyAnchor",
    ["Timer bars"] = "enabled hideBlizzard ownSize width height lowWarning warningPercent",
    Power = "powerColorMode powerBarBgMatchBarColor colorPowerTextByType",
    ["GCD bar"] = "showGCDBar gcdBarDetached gcdBarHeight gcdBarWidth gcdBarTexture",
    Auras = "animateNewIcons showWeaponEnchants aurasCooldownTextUseBuckets",
    Appearance = "auras3-icon-shape styleBorderEnabled styleShadowEnabled hideBlizzardBuffFrame hideBlizzardDebuffFrame",
    ["Texture layer"] = "texLayerColorR texLayer2ColorR texLayer3ColorR",
}
local function Priorities(spec)
    for key, fields in pairs(spec) do
        local ranks, rank = {}, 0
        for field in fields:gmatch("%S+") do
            rank = rank + 1
            ranks[field] = rank
        end
        spec[key] = ranks
    end
end
Priorities(common)
Priorities(shared)

local function Rank(ranks, s)
    if not ranks then return end
    return ranks[s.savedKey:match("([^.]+)$")] or ranks[s.control:match("([^.]+%.[^.]+)$")] or ranks[s.control:match("([^.]+)$")]
end
local timerGroups = {
    hideBlizzard = "Visibility", showUnderNumbers = "Visibility", ownSize = "Size", width = "Size", height = "Size",
    lowWarning = "Low timer warning", warningPercent = "Low timer warning", labelPosition = "Label", labelSize = "Label",
    timePosition = "Time Text", timeSize = "Time Text", timeFont = "Time Text", timeFormat = "Time Text",
}
local timerParents = { width = "ownSize", height = "ownSize", warningPercent = "lowWarning" }
local interruptColors = { ["general.castbarInterruptFeedbackB"] = true, ["general.castbarInterruptUnavailableB"] = true,
    ["general.kickNotReadyColor"] = true, ["general.kickReadyColor"] = true }
local function SplitSharedCastbars(parts)
    local bars, interrupts = MSUF.TimerBars, nil
    for _, part in ipairs(parts) do if part.key == "Interrupt and latency" then interrupts = part end end
    for i = #parts, 1, -1 do
        local part = parts[i]
        if part.key == "Castbar" then
            local main, empowered = {}, { key = "Empowered Casts", label = "Empowered Casts", category = "Castbars", rank = 4, settings = {} }
            for _, row in ipairs(part.settings) do
                local target = row.section == "castbar_empowered" and empowered.settings or main
                if interrupts and interruptColors[row.savedKey] then target = interrupts.settings end
                target[#target + 1] = row
            end
            part.settings = main
            if #empowered.settings > 0 then parts[#parts + 1] = empowered end
        elseif part.key == "Timer bars" then
            table.remove(parts, i)
            local byId = {}
            for rank, id in ipairs(bars.Order) do
                if bars.IsAvailable(id) then
                    local timer = { key = "timer:" .. id, timer = id, label = bars.Labels[id], category = "Castbars", rank = rank, settings = {} }
                    byId[id], parts[#parts + 1] = timer, timer
                end
            end
            for _, row in ipairs(part.settings) do
                local id, field = row.savedKey:match("^general%.castbarTimers%.(%a+)%.(%w+)$")
                local timer = byId[id]
                if timer then
                    timer.settings[#timer.settings + 1] = row
                    if field == "enabled" then timer.presence = row end
                    row.detailGroup = timerGroups[field] or "Appearance"
                    row.timerParent = timerParents[field]
                    row.refreshTimerControls = field == "ownSize" or field == "lowWarning"
                    row.previewPlacement = M.TimerBarPreview.IsPlacementKey(row.savedKey)
                end
            end
        end
    end
end
function Sections.PrepareShared(parts)
    SplitSharedCastbars(parts)
    for _, part in ipairs(parts) do
        part.sharedSection = true
        if part.timer or part.key == "Channel ticks" or part.key == "Empowered Casts" or part.key == "Interrupt and latency" or part.key == "GCD bar" then
            part.sidebarParent = "Castbar"
        end
        -- Glow, spark and latency toggles describe optional effects on these shared settings.
        part.alwaysOn = part.key == "Health" or part.key == "Castbar" or part.key == "Interrupt and latency"
        local ranks = part.timer and shared["Timer bars"] or part.appearanceKind and shared.Appearance or shared[part.key] or common[part.key]
        for _, s in ipairs(part.settings) do
            if part.key == "GCD bar" then s.previewPlacement = M.TimerBarPreview.IsPlacementKey(s.savedKey) end
            s.basicRank = Rank(ranks, s)
            s.detailGroup = s.detailGroup or groupTitles[s.group] or s.group
        end
    end
end

local function BasicRank(part, s)
    if s.layer or s.color then return end
    local id = s.control
    if part.status then
        if id:match("%.selected%.anchor$") then return 1 end
        if id:match("%.selected%.symbol$") then return 2 end
        return
    end
    if part.key == "HP Text" or part.key == "Power Text" then
        local order = s.textSlot == "left" and 0 or s.textSlot == "center" and 2 or 4
        if id:match("%.slot%.mode$") then return order + 1 end
        if id:match("%.slot%.size$") then return order + 2 end
        return
    end
    local ranks = common[part.key]
    if part.textureSlot then ranks = common["Texture Layer"]
    elseif s.prepareKind == "unitAuraWorkspace" then
        if not (id:find(".layout.",1,true) or id:match("%.setup%.aura%-type$")) then return end
        ranks = common.Auras
    end
    return Rank(ranks, s)
end

function Sections.Arrange(parts, scope)
    local result, byKey, statusLabels = {}, {}, {}
    for _, spec in ipairs(M.UnitPage.StatusValues(scope)) do statusLabels[spec.value] = spec.text end
    local function Section(key)
        local status = key:match("^status:(.+)$")
        if status and not statusLabels[status] then key, status = "Status icons", nil end
        local part = byKey[key]
        if part then return part end
        part = { key = key, label = labels[key] or key, settings = {}, unitSection = true, alwaysOn = key == "Health",
            category = groups[key], rank = ranks[key] }
        if status then
            part.status, part.label, part.category = status, statusLabels[status], "Status icons"
        end
        if part.category == "Texture Layer" then part.textureSlot = tonumber(key:match("(%d)$")) or 1 end
        byKey[key], result[#result + 1] = part, part
        return part
    end
    for _, source in ipairs(parts) do
        for _, s in ipairs(source.settings) do
            local part = Section(Destination(source.key, s))
            local isSwitch = source.presence == s
            if not isSwitch then
                for _, switch in ipairs(source.switches or {}) do if switch == s then isSwitch = true break end end
            end
            if isSwitch and source.key ~= "Player power bar" then
                if source.presence == s or part.status or part.textureSlot or s.control:match("%.unit%.text%.%a+%.show$")
                    or s.control:match("%.unit%.dispel%.%a+%.enabled$") then part.presence = s
                else
                    part.switches = part.switches or {}
                    part.switches[#part.switches + 1] = s
                end
            end
            if part.textureSlot and s.control:match("%.texture_layer%.level$") then s.layer = true end
            s.basicRank, s.detailGroup = BasicRank(part, s), DetailGroup(part, s)
            s.basics = s.basicRank ~= nil
            if s.section == "transparency" then s.opacityControl = true end
            part.settings[#part.settings+1] = s
        end
    end
    local power = byKey.Power
    if power then
        local native = {}
        for _, row in ipairs(power.settings) do
            if row.control:find(".unit.power.", 1, true) then native[row.savedKey] = row end
        end
        for _, row in ipairs(power.settings) do
            if row.control:find("classpower.advanced.detached.power.",1,true) and native[row.savedKey] then row.editorTwin = native[row.savedKey] end
        end
    end
    local opacity = byKey.Opacity
    if opacity then
        local id = "menu2.uf_" .. scope .. ".unit.transparency.enabled"
        opacity.presence = { key=id, control=id, savedKey=scope .. ".opacityEnabled", page="uf_" .. scope, section="transparency",
            kind="toggle", label="Opacity", group="shown", factoryValue=true }
        opacity.settings[#opacity.settings+1] = opacity.presence
    end
    return result
end

-- Per-unit inspectors keep common controls on the first page. Exact links open the owning disclosure.
local function DetailEntries(ui, rows, fold)
    local entries, categories, ordered = {}, {}, {}
    local cache = ui.currentRows
    cache.openDetails = cache.openDetails or {}
    for _, s in ipairs(rows) do
        local name = s.color and "Colors" or s.detailGroup or "Options"
        local list = categories[name]
        if not list then
            list = {}
            categories[name], ordered[#ordered + 1] = list, name
        end
        list[#list + 1] = s
        if s.key == ui.revealSetting then cache.openDetails[name] = true end
    end
    for _, name in ipairs(ordered) do
        local disclosure = fold and #ordered > 1
        local expanded = not disclosure or cache.openDetails[name]
        if #ordered > 1 or name ~= "Options" then
            entries[#entries+1] = { heading=name, disclosure=disclosure, expanded=expanded }
        end
        if expanded then
            for _, s in ipairs(categories[name]) do entries[#entries+1] = { setting=s } end
        end
    end
    return entries
end
function Sections.Entries(ui, part, mode, eligible, previewFields)
    local basics, details, rows = {}, {}, {}
    local adapter = ui.mod.adapter
    for _, s in ipairs(eligible or part.settings) do
        local duplicate = s.editorTwin or part.presence and s.savedKey == part.presence.savedKey and s.control:match("%.enable_now$")
        if (s ~= part.presence or part.sidebarParent) and (not duplicate or ui.revealSetting == s.key) and (eligible or adapter.IsAvailable(s, ui.scope)) then
            local preview = previewFields and previewFields[s] or not previewFields
                and (s.previewPlacement or s.previewSize or s.geometry and ui.preview and adapter.PreviewField(ui, part, s))
            local inherited = s.timerParent and s.key ~= ui.revealSetting and not MSUF.TimerBars.Get(part.timer, s.timerParent)
            if not preview and not inherited then
                rows[#rows+1] = s
                local list = s.basicRank and basics or details
                list[#list+1] = s
            end
        end
    end
    table.sort(basics, function(a,b) return a.basicRank < b.basicRank end)
    local tabs = #rows > 5 and #basics > 0 and #details > 0
    if not tabs then
        rows = basics
        for _, s in ipairs(details) do rows[#rows+1] = s end
    end
    ui.basicButton:SetShown(tabs)
    ui.allButton:SetShown(tabs)
    if part.sharedSection and mode == "layer" then
        local filtered = {}
        for _, s in ipairs(rows) do if s[mode] then filtered[#filtered+1] = s end end
        ui.inspectorMode = mode
        M.Theme.SetTranslatedText(ui.allButton._msuf2Label, M.Tr("Advanced settings"))
        return DetailEntries(ui, filtered, false)
    end
    if not part.sharedSection then
        if ui.layerButton then ui.layerButton:Hide() end
    end
    if mode ~= "basics" then mode = "all" end
    if ui.revealSetting then
        mode = "all"
        for _, s in ipairs(basics) do if s.key == ui.revealSetting then mode = "basics" break end end
    end
    ui.inspectorMode = tabs and mode or "all"
    if tabs then
        M.Theme.SetTranslatedText(ui.allButton._msuf2Label, M.Tr("Advanced settings"))
        M.Theme.FitButtonWidth(ui.allButton, 96, ui.inspectWidth - 80)
    end
    if part.timer and tabs and mode == "basics" then
        local entries = {}
        for _, row in ipairs(basics) do entries[#entries + 1] = { setting = row } end
        return entries
    end
    local more = tabs and mode == "all"
    return DetailEntries(ui, not tabs and rows or more and details or basics, (more or not tabs) and #details > 7)
end
