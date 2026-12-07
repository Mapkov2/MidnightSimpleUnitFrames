local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema = M.EditorSpecs, M.ControlSchema

-- The group layout rows (7.0 page gf_layout: Pages/MSUF_Menu2_GroupLayout.lua) as editor specs. A row is one line of a table below
-- and the Schema row its page binds; tools/tests/menu_editor_spec_equiv.lua holds each to the page's control in every group scope.
--   plain      the page binds it with Schema.GroupBinding (decl.group): the group's own record, read and written by key
--   own        a row with its own get and write (the page binds it as a unit row)
--   sizing     the page binds it through GroupPage.BindScope*, with the Size & Scaling search meta
-- A row waits for its frame (Specs.Gate) and for the switch named by enabled; the frame switch (frameSwitch) and the rows that choose
-- what Blizzard shows instead (outsideFrame) stay live.
local FILE = "Shell/Menu2/Specs/MSUF_Menu2_Specs_GroupLayout.lua"
local ID = "menu2.gf_layout.group."
local KIND = { switch = "toggle", sectionSwitch = "toggle" }
local TIP = Specs.TipOpts.label

local function GP() return M.GroupPage end
local function Flag(key, default) return function(scope) return GP().Bool(scope:sub(4), key, default) end end
local function Is(group) return function(scope) return scope == group end end
local function Not(group) return function(scope) return scope ~= group end end
local function Mode(group)
    local conf = GP().Conf(group)
    return conf.sortMode or conf.sortByRole and "ROLE" or "INDEX"
end
local function UsesRoles(scope)
    local mode = Mode(scope:sub(4))
    return mode == "ROLE" or mode == "GROUP_ROLE"
end
local function RaidRoles(scope) return scope ~= "gf_party" and UsesRoles(scope) end
local function ScaleMode(mode) return function(scope) return GP().Val(scope:sub(4), "frameScaleMode", "off") == mode end end
local function Tiers(scope) return scope ~= "gf_party" and GP().Bool(scope:sub(4), "layoutTiersEnabled", false) end
local function Preserved(scope) return scope ~= "gf_party" and GP().Bool(scope:sub(4), "preserveRaidGroups", false) end
local OfflineOn, OocOn = Flag("hideOfflineEnabled", false), Flag("oocFadeEnabled", false)
local RangeOn, OfflineFadeOn = Flag("rangeFadeEnabled", false), Flag("offlineFadeEnabled", false)
local function OfflineShown(scope) return not OfflineOn(scope) end
local function OfflineAlphaOn(scope) return OfflineOn(scope) or OfflineFadeOn(scope) end
local NameOn = Flag("showName", true)

-- The power bar is on unless it is switched off or its height is 0; its rows wait for it, and the detached ones for the detached bar.
local function DefaultPowerHeight(group) return (group == "raid" or group == "mythicraid") and 4 or 6 end
local function PowerHeight(group)
    local raw = tonumber(GP().Conf(group).powerHeight)
    if raw and raw > 0 then return raw end
    return DefaultPowerHeight(group)
end
local function PowerBar(group)
    local conf = GP().Conf(group)
    return conf.powerBarEnabled ~= false and (tonumber(conf.powerHeight) or 1) > 0
end
local function PowerOn(scope) return PowerBar(scope:sub(4)) end
local PowerDetachedOn = Flag("powerBarDetached", false)
local function PowerAttached(scope) return PowerOn(scope) and not PowerDetachedOn(scope) end
local function PowerDetached(scope) return PowerOn(scope) and PowerDetachedOn(scope) end
local PowerBorderOn = Flag("powerBarBorderEnabled", false)
local function PowerBordered(scope) return PowerOn(scope) and PowerBorderOn(scope) end

-- The value lists the rows below show, built on first use.
local FADE_LAYERS, SCALE_MODES
-- { kind, key, default, label, [min, max, step], domain = , enabled = , values = , tip = , family = }
-- A greyed row names what it waits for: needs = the label of its switch, or value = { dropdown label, choice } for a row a dropdown
-- choice gates. applies = the frames the rule is for: a frame the row is not for (Party has no raid sorting) says nothing.
local PLAIN = {
    { "toggle", "showPlayer", true, "Show player", domain = "rebuild" },
    { "toggle", "showSolo", false, "Show while solo", domain = "rebuild" },
    { "toggle", "hideInHousing", false, "Hide in Housing", domain = "visual" },
    { "toggle", "reverseFill", false, "Reverse fill direction", domain = "visual" },
    { "toggle", "hideInClientScene", true, "Hide during client scene", domain = "visual" },
    { "toggle", "clickCastEnabled", true, "Click casting / Clique", domain = "rebuild" },
    { "switch", "hideOfflineEnabled", false, "Offline Members", domain = "visual" },
    { "toggle", "hideOfflineInCombat", false, "Hide offline in combat", domain = "visual", enabled = OfflineOn, needs = "Offline Members" },
    { "slider", "hideOfflineDelay", 0, "Hide offline after", 0, 120, 1, domain = "visual", enabled = OfflineOn, needs = "Offline Members" },
    { "toggle", "opacityEnabled", true, "Opacity", domain = "visual" },
    { "toggle", "fadeInOnShow", false, "Fade in when shown", domain = "visual" },
    { "toggle", "alphaExcludeTextPortrait", false, "Keep text + portrait visible", domain = "visual" },
    { "toggle", "alphaExcludePredictionBars", false, "Keep Absorbs + Prediction Visible", domain = "visual" },
    { "toggle", "oocFadeEnabled", false, "Fade frame out of combat", domain = "visual" },
    { "slider", "unitsPerColumn", 5, "Units per column", 1, 40, 1, domain = "rebuild" },
    { "slider", "maxColumns", 8, "Max columns", 1, 8, 1, domain = "rebuild" },
    { "toggle", "preserveRaidGroups", false, "Preserve raid groups", domain = "rebuild", enabled = Not("gf_party") },
    { "toggle", "collapseEmptyGroups", false, "Collapse empty preserved raid groups", domain = "rebuild", enabled = Preserved,
        needs = "Preserve raid groups", applies = Not("gf_party") },
    { "toggle", "hideMythicGroupsFiveToEight", false, "Hide groups 5–8 in Mythic raids", domain = "rebuild", enabled = Is("gf_mythicraid") },
    { "toggle", "centerSolo", false, "Center party frames while solo", domain = "rebuild", enabled = Is("gf_party") },
    { "toggle", "smallRaidAsParty", false, "Use Party layout for raids up to 5 players", domain = "rebuild", enabled = Is("gf_party") },
    { "toggle", "showPartyInRaid", false, "Show Party Frames in Raid", domain = "rebuild", family = "gf_party.showPartyInRaid",
        tip = "Shows your own subgroup in the Party layout alongside the raid frames, including raids of up to 5 players." },
    { "toggle", "playerFirstInRole", false, "Player first in role", domain = "rebuild", enabled = UsesRoles, value = { "Sort Mode", "By Role" } },
    { "toggle", "sortRolesAcrossRaid", false, "Sort roles across entire raid", domain = "rebuild", enabled = RaidRoles,
        value = { "Sort Mode", "By Role" }, applies = Not("gf_party"),
        tip = "Orders tanks, healers, and damage dealers across the whole raid instead of within each raid group. Raid and "
            .. "Mythic Raid only: applies to By Role together with Preserve raid groups, and to Group + Role." },
    { "toggle", "sortAlphabeticalWithinRole", false, "Alphabetize names within roles", domain = "rebuild", enabled = RaidRoles,
        value = { "Sort Mode", "By Role" }, applies = Not("gf_party"),
        tip = "Sorts names alphabetically after role priority. Works within each raid group or across the entire raid, "
            .. "according to the role sorting options above. Raid and Mythic Raid only." },
    { "toggle", "sortClassPriority", false, "Use class priority", domain = "rebuild" },
    { "dropdown", "anchorPoint", "CENTER", "Anchor Point", domain = "rebuild", values = function() return GP().GF_ANCHOR_POINTS end },
    { "sectionSwitch", "rangeFadeEnabled", false, "Range Fade" },
    { "segment", "rangeFadeLayerMode", "frame", "Affects", enabled = RangeOn, values = function()
        FADE_LAYERS = FADE_LAYERS or M.ValueTextList("frame", "Frame", "health", "HP")
        return FADE_LAYERS
    end },
    { "toggle", "offlineFadeEnabled", false, "Fade offline members", enabled = OfflineShown },
    { "switch", "showName", true, "Show Name", domain = "font" },
    { "toggle", "hideNameOnDeadOffline", false, "Hide name on dead/offline", enabled = NameOn },
    { "dropdown", "nameAnchor", "LEFT", "Anchor", domain = "font", enabled = NameOn, values = function() return GP().ANCHORS end },
    { "slider", "nameFontSize", 12, "Size", 6, 48, 1, domain = "font", enabled = NameOn },
    { "slider", "nameTextLayer", 5, "Name layer", 0, 30, 1, domain = "font", enabled = NameOn },
    { "toggle", "embedPowerBarIntoHealth", true, "Embed into health", domain = "geometry", enabled = PowerAttached },
    { "toggle", "powerBarBorderEnabled", false, "Power bar border", domain = "color", enabled = PowerOn },
    { "slider", "powerBarBorderThickness", 1, "Border thickness", 0, 6, 1, domain = "color", enabled = PowerBordered },
    { "toggle", "powerShowTank", true, "Tank", enabled = PowerOn },
    { "toggle", "powerShowHealer", true, "Healer", enabled = PowerOn },
    { "toggle", "powerShowDamager", false, "DPS", enabled = PowerOn },
    { "toggle", "detachedPowerBarTextOnBar", false, "Text on detached bar", domain = "geometry", enabled = PowerDetached },
    { "slider", "detachedPowerBarWidth", 80, "Detached width", 20, 800, 1, domain = "geometry", enabled = PowerDetached },
    { "slider", "detachedPowerBarHeight", 6, "Detached height", 2, 80, 1, domain = "geometry", enabled = PowerDetached },
    { "slider", "detachedPowerBarFrameLevelOffset", 6, "Detached layer", 0, 30, 1, domain = "geometry", enabled = PowerDetached,
        needs = "Detach from frame", applies = PowerOn },
}

-- The page binds these through GroupPage.BindScope*; TAB is the label of the Size & Scaling tab the row sits on.
local TAB = { general = "General", tier10 = "1–10 players", tier20 = "11–20 players", tier25 = "21–25 players",
    tier40 = "26+ players" }
local SIZING = {
    { "slider", "width", 120, "Width", 40, 300, 1, domain = "rebuild" },
    { "slider", "height", 40, "Height", 16, 120, 1, domain = "rebuild" },
    { "slider", "spacing", 1, "Spacing", 0, 60, 1, domain = "rebuild" },
    { "dropdown", "frameScaleMode", "off", "Scale Mode", domain = "rebuild", values = function()
        SCALE_MODES = SCALE_MODES or M.ValueTextList("off", "Off", "manual", "Manual", "auto", "By group size")
        return SCALE_MODES
    end },
    { "slider", "frameScaleManual", 100, "Manual scale (%)", 50, 150, 5, domain = "rebuild", enabled = ScaleMode("manual"),
        value = { "Scale Mode", "Manual" } },
    { "toggle", "layoutTiersEnabled", false, "Use raid size overrides", domain = "rebuild", switch = true, enabled = Not("gf_party") },
    { "toggle", "excludeHiddenGroups", false, "Exclude hidden groups from group size", domain = "rebuild", enabled = Not("gf_party") },
    { "toggle", "autoScaleIndicatorsOnResize", false, "Scale indicators with frame dimensions", domain = "rebuild" },
    { "toggle", "autoScaleAurasOnResize", false, "Scale auras with frame dimensions", domain = "rebuild" },
    { "toggle", "autoScaleTrackedOnResize", false, "Scale tracked buffs with frame dimensions", domain = "rebuild" },
    { "slider", "scaleAt10", 100, "Group size scale (%)", 50, 100, 5, domain = "rebuild", tab = "tier10", enabled = ScaleMode("auto") },
    { "slider", "scaleAt20", 85, "Group size scale (%)", 50, 100, 5, domain = "rebuild", tab = "tier20", enabled = ScaleMode("auto") },
    { "slider", "scaleAt25", 80, "Group size scale (%)", 50, 100, 5, domain = "rebuild", tab = "tier25", enabled = ScaleMode("auto") },
    { "slider", "scaleOver25", 70, "Group size scale (%)", 50, 100, 5, domain = "rebuild", tab = "tier40", enabled = ScaleMode("auto") },
}
-- The four raid size overrides: frame size, growth and an own position, each editable once the overrides are on.
local TIER_GROWTH = { { value = "INHERIT", text = "Same as the base layout" }, { value = "DOWN", text = "Down" }, { value = "UP", text = "Up" },
    { value = "LEFT", text = "Left" }, { value = "RIGHT", text = "Right" } }
for _, tier in ipairs({ "tier10", "tier20", "tier25", "tier40" }) do
    local function Placed(scope) return Tiers(scope) and GP().Bool(scope:sub(4), tier .. "Position", false) end
    local function Entry(kind, field, default, label, lo, hi, enabled)
        SIZING[#SIZING + 1] = { kind, tier .. field, default, label, lo, hi, 1, domain = "rebuild", tab = tier, labeled = true, enabled = enabled or Tiers }
    end
    Entry("slider", "Width", 0, "Frame width for this raid size (0 = base)", 0, 500)
    Entry("slider", "Height", 0, "Frame height for this raid size (0 = base)", 0, 200)
    SIZING[#SIZING + 1] = { "dropdown", tier .. "Growth", "INHERIT", "Growth direction", domain = "rebuild", tab = tier, labeled = true,
        enabled = Tiers, values = function() return TIER_GROWTH end }
    Entry("toggle", "Position", false, "Own position for this raid size")
    Entry("slider", "X", 0, "Horizontal position", -2000, 2000, Placed)
    Entry("slider", "Y", 0, "Vertical position", -2000, 2000, Placed)
end

for _, e in ipairs(SIZING) do
    local tab = e.tab or "general"
    e.meta = function(meta, decl)
        meta.searchPrepareKind, meta.searchPrepareValue = "groupSizingTab", tab
        meta.keywords = "size scaling " .. TAB[tab]
        if decl.kind ~= "toggle" or e.labeled then meta.label = e[4] end
        meta.kind = decl.kind
        if decl.kind == "dropdown" then meta.values = decl.row[4][2] end
    end
end

-- A row with its search meta (e.meta) is declared through its page's own Schema.GroupSpec call, so it carries that meta.
local function Row(env, e)
    local kind, args = e[1], { e[4] }
    if kind == "slider" then args = { e[4], e[5], e[6], e[7], env.width }
    elseif e.values then args = { e[4], e.values(), env.width } end
    local tip = e.tip and Specs.Tip(e[4], e.tip, e.tipOpts or TIP) or kind == "sectionSwitch" and Specs.Tip(e[4]) or nil
    local row = { kind, e[2], e[3], args, domain = e.domain, path = e.path, tip = tip, setting = e.family and Schema.Family({ e.family }) }
    local decl = { kind = KIND[kind] or kind, switch = kind == "switch" or e.switch, group = true, enabled = e.enabled, row = row }
    if not e.applies or e.applies(env.unit) then
        decl.value = e.value
        if e.needs then
            decl.reason = M.Widgets.TurnOnReason(e.needs, function() return e.enabled("gf_" .. GP().CurrentScope()) end)
        end
    end
    if e.meta then
        decl.spec = function(ctx)
            row.meta = GP().ControlMeta(ctx, "field." .. e[2])
            e.meta(row.meta, decl)
            return Schema.GroupSpec(ctx, row, decl.kind)
        end
    end
    return decl
end

-- Opacity edited in percent on a 0-1 record: the slider reads and writes the group by itself. The fade sliders carry their name in the
-- search meta instead of the row and write through the record.
local ALPHA = {
    { "hpBarAlpha", 1, "Foreground" },
    { "hpBgAlpha", 0.85, "Background" },
    { "oocFadeAlpha", 0.5, "Out of Combat Opacity", enabled = OocOn },
    { "rangeFadeAlpha", 0.4, "Out of range", enabled = RangeOn, fade = true },
    { "offlineAlpha", 0.5, "Offline", enabled = OfflineAlphaOn, fade = true },
}
local function Alpha(env, e)
    local key, default, gp, ctx = e[1], e[2], GP(), env.ctx
    local function Read() return gp.Num(gp.CurrentScope(), key, default) end
    local meta = gp.ControlMeta(ctx, "field." .. key)
    local write, before = { call = gp.Set, group = true, numberDefault = default, args = { "visual" } }, --[[schema setter: GroupLayout.5]] M.UsePercentInput
    local decl
    if e.fade then
        meta.label = e[3]
        write = { source = function() return gp.Conf(gp.CurrentScope()) end, numberDefault = default, skipEqual = true,
            after = function() gp.QueueGF(gp.CurrentScope(), "visual") end } --[[schema setter: GroupBars.15]]
        -- The label refreshes outside the row's group scope, so its read runs inside it.
        before = function(control)
            M.BindSliderLiveLabel(ctx, control, function() return Specs.Run(decl, Read) end,
                function(value) return M.AlphaLabel(e[3], tonumber(value) or default) end, true)
        end
    end
    decl = { kind = "slider", beforeBind = before, enabled = e.enabled,
        row = { "slider", key, default, { e.fade and "" or e[3], 0, 1, 0.05, env.width }, scope = "group", domain = "visual", meta = meta,
            get = Read, write = write } }
    return decl
end

local COMPOSITE = "Executes the existing composite command, conversion or selection-dependent policy."
local NORMALIZES = "Normalizes values or coordinates dependent profile writes and their runtime side effects."
local EXCLUSIVE = "Turning one fill style on turns the other off in the same undo step."
local function ScopeLabel(group)
    for _, info in ipairs(GP().SCOPE_VALUES) do
        if info.value == group then return info.text or group end
    end
    return group
end

-- The rows that read and write the group by themselves: Schema rows with their own get and set or write.
-- The frame switch stays live while the frame is off, and so do the three rows that choose what Blizzard shows instead of the group
-- (provider, Use MSUF, raid manager: outsideFrame); every other row waits for the frame (owner 2026-12-06).
Specs.AddRow(ID .. "field.enabled", function(env)
    local gp, ctx = GP(), env.ctx
    return { kind = "toggle", alwaysOn = true, frameSwitch = true,
        row = { "sectionSwitch", "enable", nil, { "Enable", "Enable" }, scope = "group", domain = "rebuild", tip = Specs.Tip("Enable"),
            get = function() return gp.Bool(gp.CurrentScope(), "enabled", false) end,
            write = { call = gp.Set, group = true, strictBoolean = true, args = { "rebuild" }, after = function() M.Refresh(ctx) end },
            --[[schema setter: GroupLayout.1]]
            meta = gp.ControlMeta(ctx, "field.enabled") } }
end)
Specs.AddRow(ID .. "basics.frame_provider", function(env)
    local gp, ctx, group = GP(), env.ctx, env.unit:sub(4)
    return { kind = "dropdown", alwaysOn = true, outsideFrame = true,
        tip = Specs.Tip(function() return M.Format("%s frame provider", ScopeLabel(group)) end,
            function() return gp.FrameProviderTooltip(group) end, Specs.TipOpts.right),
        row = { "dropdown", "frameProvider", nil, { "Frames used in this scope", gp.GROUP_FRAME_PROVIDER_VALUES, env.width },
            scope = "group", domain = "rebuild", customSetReason = COMPOSITE,
            get = function() return gp.FrameProvider(gp.CurrentScope()) end,
            set = function(value)
                gp.SetFrameProvider(gp.CurrentScope(), value)
                gp.RefreshContext(ctx)
            end,
            meta = gp.ControlMeta(ctx, "basics.frame_provider") } }
end)
-- Use MSUF: the button of the page's notice while the group shows Blizzard frames (Pages/MSUF_Menu2_GroupLayout.lua); it hands
-- the group to MSUF, as the provider row above does with MSUF picked.
Specs.AddRow(ID .. "scope.use_msuf_now", function(env)
    local label = "Use MSUF"
    return { kind = "button", alwaysOn = true, outsideFrame = true, row = { "button", "scope.use_msuf_now", nil, { label } },
        enabled = function(scope) return GP().FrameProvider(scope:sub(4)) ~= "MSUF" end,
        spec = function(ctx)
            local meta = GP().ControlMeta(ctx, "scope.use_msuf_now", "setting")
            return { id = meta.controlId, kind = "button", labelKey = label, scope = "group", applyDomain = "rebuild",
                setting = Schema.GroupKeys("blizzardFallbackMode"), meta = meta }
        end,
        action = function()
            local gp = GP()
            gp.SetFrameProvider(gp.CurrentScope(), "MSUF")
            gp.RefreshContext(env.ctx)
        end }
end)
Specs.AddRow(ID .. "basics.raid_manager", function(env)
    local gp, ctx = GP(), env.ctx
    return { kind = "dropdown", alwaysOn = true, outsideFrame = true,
        tip = Specs.Tip(function() return M.Tr("Blizzard Raid Manager") end, function()
            return M.Tr("Blizzard's tab at the left screen edge with ready check, raid markers, and role filters. One shared frame, so "
                .. "this setting is the same for Party, Raid, and Mythic Raid.")
        end, Specs.TipOpts.right),
        row = { "dropdown", "raidManager", nil, { "Blizzard Raid Manager", gp.GROUP_RAID_MANAGER_VALUES, env.width },
            scope = "group", domain = "visual", customSetReason = COMPOSITE,
            get = gp.RaidManagerMode, set = gp.SetRaidManagerMode, meta = gp.ControlMeta(ctx, "basics.raid_manager") } }
end)
Specs.AddRow(ID .. "field.sortmode", function(env)
    local gp, ctx = GP(), env.ctx
    return { kind = "dropdown", row = { "dropdown", "sortMode", nil, { "Sort Mode", gp.SORT_MODES, env.width },
        scope = "group", domain = "rebuild", customSetReason = NORMALIZES, companionWrites = Schema.GroupKeys("sortByRole").keys,
        get = function() return Mode(gp.CurrentScope()) end,
        set = function(value)
            local scope = gp.CurrentScope()
            local conf = gp.Conf(scope)
            conf.sortMode = value or "INDEX"
            conf.sortByRole = conf.sortMode == "ROLE"
            gp.QueueGF(scope, "rebuild")
        end,
        meta = gp.ControlMeta(ctx, "field.sortMode") } }
end)
Specs.AddRow(ID .. "field.sortbyrole", function(env)
    local gp, ctx = GP(), env.ctx
    return { kind = "toggle", row = { "toggle", "roleSort", nil, { "Sort by Role" },
        scope = "group", domain = "rebuild", customSetReason = NORMALIZES, companionWrites = Schema.GroupKeys("sortMode").keys,
        get = function() return Mode(gp.CurrentScope()) == "ROLE" end,
        set = function(value)
            local scope = gp.CurrentScope()
            local conf = gp.Conf(scope)
            conf.sortByRole = value and true or false
            conf.sortMode = value and "ROLE" or "INDEX"
            gp.QueueGF(scope, "rebuild")
        end,
        meta = gp.ControlMeta(ctx, "field.sortByRole") } }
end)
Specs.AddRow(ID .. "field.anchortoframe", function(env)
    local gp, ctx = GP(), env.ctx
    local function Conf() return gp.Conf(gp.CurrentScope()) end
    return { kind = "dropdown", row = { "dropdown", "anchorTo", nil,
        { "Anchor To", function() return M.AnchorTargetValues(gp.GF_ANCHOR_TO, Conf().anchorToFrame) end, env.width },
        scope = "group", domain = "rebuild", customSetReason = NORMALIZES, get = function() return Conf().anchorToFrame or "FREE" end,
        write = { source = Conf, convert = function(value) if value ~= "FREE" then return value end end,
            after = function() gp.QueueGF(gp.CurrentScope(), "rebuild") end }, --[[schema setter: H4.GroupLayout.7]]
        meta = gp.ControlMeta(ctx, "field.anchorToFrame") } }
end)

-- The resource bar: the switch stays live, the height is the one number the switch and the height share, and detaching seeds its width.
Specs.AddRow(ID .. "field.powerbarenabled", function(env)
    local gp, ctx = GP(), env.ctx
    return { kind = "toggle",
        row = { "sectionSwitch", "powerEnabled", nil, { "Show Power Bar" }, scope = "group", domain = "geometry", customSetReason = COMPOSITE,
            companionWrites = Schema.GroupKeys("powerHeight").keys, tip = Specs.Tip("Show Power Bar"),
            get = function() return PowerBar(gp.CurrentScope()) end,
            set = function(value)
                local group = gp.CurrentScope()
                gp.Set(group, "powerBarEnabled", value and true or false, "geometry")
                if value and (tonumber(gp.Conf(group).powerHeight) or 0) <= 0 then gp.Set(group, "powerHeight", DefaultPowerHeight(group), "geometry") end
            end,
            meta = gp.ControlMeta(ctx, "field.powerBarEnabled") } }
end)
Specs.AddRow(ID .. "field.powerheight", function(env)
    local gp, group = GP(), env.unit:sub(4)
    local meta = gp.ControlMeta(env.ctx, "field.powerHeight")
    meta.step, meta.roundStep = 1, true
    return { kind = "slider", enabled = PowerAttached,
        row = { "slider", "powerHeight", DefaultPowerHeight(group), { "Power height", 1, 30, 1, env.width }, scope = "group", domain = "geometry",
            roundStep = true, get = function() return PowerHeight(gp.CurrentScope()) end,
            write = { call = gp.Set, group = true, defaultSource = function() return PowerHeight(gp.CurrentScope()) end, clamp = true, round = true,
                args = { "geometry" } }, --[[schema setter: GroupBars.5]]
            meta = meta } }
end)
Specs.AddRow(ID .. "field.powerbardetached", function(env)
    local gp = GP()
    return { kind = "toggle", switch = true, enabled = PowerOn,
        row = { "toggle", "detachPower", nil, { "Detach from frame" }, scope = "group", domain = "geometry", customSetReason = NORMALIZES,
            companionWrites = Schema.GroupKeys("detachedPowerBarWidth").keys,
            get = function() return gp.Bool(gp.CurrentScope(), "powerBarDetached", false) end,
            set = function(value)
                local group = gp.CurrentScope()
                local conf = gp.Conf(group)
                if value and not ((tonumber(conf.detachedPowerBarWidth) or 0) > 0) then conf.detachedPowerBarWidth = tonumber(conf.width) or 80 end
                gp.Set(group, "powerBarDetached", value and true or false, "geometry")
            end,
            meta = gp.ControlMeta(env.ctx, "field.powerBarDetached") } }
end)
-- Smooth fill and chunked power loss exclude each other: turning one on turns the other off, in one undo step. The page binds them as
-- a composite that needs its own registration, so the generators keep the page's projection (pageProjection, read by menu_spec_records.lua).
for _, e in ipairs({ { "powerSmoothFill", "powerChunkedFill", "Smooth fill", "Smooth group power fill" },
    { "powerChunkedFill", "powerSmoothFill", "Chunked power loss", "Chunked group power loss" } }) do
    local key, peer, label, history = e[1], e[2], e[3], e[4]
    Specs.AddRow(ID .. "field." .. key:lower(), function(env)
        local gp = GP()
        return { kind = "toggle", enabled = PowerOn, pageProjection = true,
            row = { "toggle", key, false, { label }, scope = "group", domain = "visual", customSetReason = EXCLUSIVE,
                setting = Schema.Record({ "gf_{scope}." .. key, "gf_{scope}." .. peer }),
                get = function() return gp.Bool(gp.CurrentScope(), key, false) end,
                set = function(value)
                    local group, on = gp.CurrentScope(), value == true
                    return M.RunWithHistory(history, "group:" .. group .. ":powerFillMode", function()
                        local conf = gp.Conf(group)
                        local peerOn = on and conf[peer] ~= false
                        if conf[key] == on and not peerOn then return false end
                        conf[key] = on
                        if peerOn then conf[peer] = false end
                        gp.QueueGF(group, "visual")
                        return true
                    end)
                end,
                meta = gp.ControlMeta(env.ctx, "field." .. key) } }
    end)
end

-- The power bar textures of the group's Appearance rows: the Schema row is the one the Priority Frames page builds (Appearance.Line).
local function Texture(env, row) return { kind = "dropdown", row = M.GroupFrameAppearance.Line(env.ctx, env.unit:sub(4), row, false) } end

-- The three health change styles of the Health card (loss, heal, fill edge): the lists play each style, search finds them by the
-- names of the toggles they replaced.
local HEALTH_CHANGE = {
    { "loss", "Health loss", "instant", "How health shows damage. Open the list to watch each style. The ::: button on this card sets the "
        .. "colors the styles use.", "smooth fill chunked health loss ember trail damage animation falling flash sparks liquid magma lava" },
    { "gain", "Heal", "none", "How health shows healing. In large raids heals land constantly, so a heal style costs a little more there.",
        "heal highlight heal flash healing animation golden glow light sweep heal preview" },
    { "edge", "Fill edge", "none", "A short accent on the fill edge whenever health changes, for damage and heals alike.",
        "fill edge flare splash health change animation" },
}
local function HealthChange(info)
    local Shared, kind = M.UnitSectionsShared, info[1]
    return { "dropdown", Shared.HealthChangeKey(kind), info[3], info[2], domain = "visual", tip = info[4], tipOpts = Specs.TipOpts.right,
        values = function() return Shared.HealthChangeChoices(kind, function() return GP().Conf(GP().CurrentScope()) end) end,
        meta = function(meta) meta.keywords = info[5] end }
end

-- The custom anchor frame of the group: a text box with Pick and Clear beside it, built by the page's own editor with the page's options.
local function AnchorBox(env)
    return { kind = "custom", build = function(ctx, row, width, Active, Enabled)
        local options = M.GroupLayoutParts.CustomAnchorOptions(ctx, 0, 0, width - 110)
        local read = options.getValue
        options.getValue = function() if Active() then return read() end end
        options.canWrite = function() return Enabled() and not M.IsConfigCombatLocked() end
        local editor = M.UnitSectionsShared.CustomAnchorEditor(ctx, row, options)
        editor.box._msuf2ControlSchema.id = env.setting.control
        return editor.box
    end }
end
-- The custom anchor's Pick and Clear buttons: each is the page's action on the group's anchor, through the page's own options
-- (CustomAnchorOptions), as the buttons beside the anchor box above.
local function AnchorButton(path, label, actionKey, action)
    Specs.AddRow(ID .. "anchor.custom." .. path, function(env)
        local options = M.GroupLayoutParts.CustomAnchorOptions(env.ctx)
        return { kind = "button", row = { "button", path, nil, { label } },
            spec = function(ctx)
                local meta = GP().ControlMeta(ctx, "anchor.custom." .. path, "action")
                return { id = meta.controlId, kind = "button", labelKey = label, scope = "group", applyDomain = "rebuild",
                    setting = options.valueSetting, actionKey = actionKey, actionInputArg = "scope", meta = meta }
            end,
            action = function() return action(options) end }
    end)
end
AnchorButton("clear", "Clear", "clear_group_custom_anchor", function(options) options.clearValue() end)
AnchorButton("pick", "Pick", "start_group_custom_anchor_picker", function(options)
    local overlay = MSUF.Require("MSUF_EnsureAnchorPicker", FILE)()
    if not overlay then return end
    overlay._isCandidateAllowed = options.isCandidateAllowed
    overlay._onPick = function(frameName)
        M.RunWithHistory(options.pickTitle, options.pickKey(), function() options.setValue(frameName or "", "pick") end)
    end
    overlay:Show()
end)

-- The class and role priority lists. The page drags a row onto a slot and the row that was there takes its old slot; a row here is the same move
-- from a position list, written through the page's own order command (one undo step: GroupLayoutParts.ClassPriority*, GroupPage.WriteRoleOrder).
local ClassPriority = {
    saved = "classOrder", switch = "Use class priority",
    on = function(group) return GP().Conf(group).sortClassPriority == true end,
    entries = function(group)
        local parts = M.GroupLayoutParts
        local definitions, byKey = parts.ClassPriorityDefinitions()
        local slots, list = parts.ClassPrioritySlots(group, definitions, byKey), {}
        for i = 1, #definitions do list[slots[i]] = definitions[i] end
        return list
    end,
    write = function(group, keys)
        M.RunWithHistory("Class priority order", "group:classOrder:" .. group, function() GP().Set(group, "classOrder", table.concat(keys, ","), "rebuild") end)
    end,
}
local RolePriority = {
    saved = "roleOrder", value = { "Sort Mode", "By Role" },
    on = function(group) return UsesRoles("gf_" .. group) end,
    entries = function(group)
        local byKey, list = {}, {}
        for _, def in ipairs(GP().ROLE_SORT_DEFS) do byKey[def.key] = def end
        for token in GP().RoleOrder(group):gmatch("[^,]+") do list[#list + 1] = byKey[token] end
        return list
    end,
    write = function(group, keys) GP().WriteRoleOrder(group, table.concat(keys, ",")) end,
}
local function Priority(env, list, key, path)
    local gp = GP()
    local entries = list.entries(env.unit:sub(4))
    -- The page names a row by its entry (the localized class name, the role); a client without that name falls back to the catalog's.
    local values, label = {}, env.setting.label
    for i = 1, #entries do
        values[i] = { value = i, text = tostring(i) }
        if entries[i].key == key and type(entries[i].label) == "string" then label = entries[i].label end
    end
    local function Position(group)
        for i, entry in ipairs(list.entries(group)) do if entry.key == key then return i end end
    end
    -- The row is a position list where the page draws a drag row (kind, name and the class a client lacks differ), so the generators keep the
    -- page's projection (pageProjection, read by menu_spec_records.lua).
    return { kind = "dropdown", values = values, pageProjection = true, value = list.value,
        reason = list.switch and M.Widgets.TurnOnReason(list.switch, function() return list.on(gp.CurrentScope()) end) or nil,
        enabled = function(scope) return Position(scope:sub(4)) ~= nil and list.on(scope:sub(4)) end,
        row = { "dropdown", list.saved, nil, { label, values, env.width }, scope = "group", domain = "rebuild", customSetReason = COMPOSITE,
            get = function() return Position(gp.CurrentScope()) end,
            set = function(value)
                local group = gp.CurrentScope()
                local order, from, to = list.entries(group), Position(group), tonumber(value)
                if not from or not to or to == from or not order[to] then return end
                order[from], order[to] = order[to], order[from]
                local keys = {}
                for i = 1, #order do keys[i] = order[i].key end
                list.write(group, keys)
            end,
            meta = gp.ControlMeta(env.ctx, path) } }
end
-- The Party portrait (7.0 page gf_layout: Pages/MSUF_Menu2_Group_Portrait.lua). It is fixed to Party: each row reads and writes gf_party
-- whichever group the editor shows, through the page's own row builder (M.GroupPortraitParts.Row), and waits for the portrait and for the
-- choice that makes it matter. Its two offsets are fields of the preview: their tools select the portrait there.
local function PartyConf() return GP().Conf("party") end
-- The page's portrait rules, read when asked: they live once, in Model/MSUF_Menu2_Model_Group_Portrait.lua.
local function PortraitOn(conf) return M.GroupPortraitParts.Active(conf) end
local function Placed(conf, value) return M.GroupPortraitParts.Placed(conf, value) end
local function FillsBar(conf) return M.GroupPortraitParts.FillsBar(conf) end
local function SeparateSize(conf) return M.GroupPortraitParts.UsesSeparateSize(conf) end
local turnOnPortrait
local function WaitsForPortrait()
    turnOnPortrait = turnOnPortrait or M.Widgets.TurnOnReason("Portrait", function() return PortraitOn(PartyConf()) end)
    return turnOnPortrait
end
local function Render(conf) return conf.portraitRender or "2D" end
local function Bordered(conf) return PortraitOn(conf) and (conf.portraitBorderStyle or "NONE") ~= "NONE" end
local function BorderArt(conf) return conf.portraitBorderArt or "FLAT" end
local function Sized(conf) return PortraitOn(conf) and not FillsBar(conf) end
local function Background(conf) return PortraitOn(conf) and conf.portraitBgEnabled == true end
-- { key, kind, default, label, [min, max, step], list = value list of the page, on = rule of its record, turn = names the Portrait switch
-- as what it waits for, reason = the page's reason function (a GroupPortraitParts field) }; placement and class styles are read from
-- the page when asked.
local PORTRAIT = {
    { "portraitRender", "dropdown", "2D", "Render", list = "render", on = PortraitOn, turn = true },
    { "portraitClickable", "toggle", false, "Clickable portrait", on = PortraitOn, turn = true },
    { "portraitModelInstanceCombat", "toggle", false, "Keep 3D in instanced combat", reason = "InstancedReason",
        on = function(conf) return PortraitOn(conf) and Render(conf) == "3D" and MSUF.Client.IsRetail == true end },
    { "portraitSizeOverride", "slider", 0, "Size override", 0, 128, 1, turn = true,
        on = function(conf) return Sized(conf) and not SeparateSize(conf) end },
    { "portraitWidth", "slider", 0, "Width override", 0, 256, 1, turn = true, on = function(conf) return Sized(conf) and SeparateSize(conf) end },
    { "portraitHeight", "slider", 0, "Height override", 0, 256, 1, turn = true, on = function(conf) return Sized(conf) and SeparateSize(conf) end },
    { "portraitZoom", "slider", 100, "Portrait zoom", 100, 300, 1, on = function(conf) return PortraitOn(conf) and Render(conf) ~= "CLASS" end },
    { "portraitPanX", "slider", 0, "Zoom center X", -100, 100, 1, on = function(conf) return PortraitOn(conf) and Render(conf) ~= "CLASS" end },
    { "portraitPanY", "slider", 0, "Zoom center Y", -100, 100, 1, on = function(conf) return PortraitOn(conf) and Render(conf) ~= "CLASS" end },
    { "portraitModelRotation", "slider", 0, "3D rotation", -180, 180, 1, reason = "ChooseThreeD",
        on = function(conf) return PortraitOn(conf) and Render(conf) == "3D" end },
    { "portraitPlacement", "dropdown", "ATTACHED", "Placement", list = "placement", on = PortraitOn, turn = true },
    { "portraitDetachedPoint", "dropdown", "RIGHT", "Portrait anchor point", list = "points", on = function(conf) return Placed(conf, "DETACHED") end },
    { "portraitDetachedTo", "dropdown", "LEFT", "Attach to frame point", list = "points", on = function(conf) return Placed(conf, "DETACHED") end },
    { "portraitOverlayAlign", "dropdown", "LEFT", "Overlay alignment", list = "overlay", on = function(conf) return Placed(conf, "OVERLAY") end },
    { "portraitLevelOffset", "slider", 7, "Layer offset", 0, 30, 1, on = PortraitOn, turn = true },
    { "portraitAlpha", "slider", 100, "Portrait opacity", 0, 100, 1, on = PortraitOn, turn = true },
    { "portraitShape", "dropdown", "SQUARE", "Shape", list = "shape", on = PortraitOn, turn = true },
    { "portraitBorderStyle", "dropdown", "NONE", "Border", list = "border", on = PortraitOn, turn = true },
    { "portraitEdgeSoftness", "slider", 0, "Portrait edge softness", 0, 30, 2, turn = true,
        on = function(conf) return PortraitOn(conf) and (conf.portraitShape or "SQUARE") ~= "BLIZZARD" and (conf.portraitBorderStyle or "NONE") == "NONE" end },
    { "portraitBorderArt", "dropdown", "FLAT", "Border art", list = "borderArt", on = Bordered },
    { "portraitBorderDirection", "dropdown", "UP", "Border direction", list = "borderDirection",
        on = function(conf) return Bordered(conf) and BorderArt(conf) == "RELIEF" end },
    { "portraitBorderThickness", "slider", 2, "Border thickness", 1, 12, 1, on = Bordered },
    { "portraitFillBorder", "toggle", false, "Fill border into frame gap",
        on = function(conf) return Bordered(conf) and (conf.portraitShape or "SQUARE") == "SQUARE" and BorderArt(conf) ~= "RELIEF" end },
    { "portraitClassStyle", "dropdown", "BLIZZARD", "Class portrait style", list = "classStyle",
        normalize = function(value) return M.NormalizePortraitClassStyle(value) end,
        on = function(conf) return PortraitOn(conf) and Render(conf) == "CLASS" end },
    { "portraitBgEnabled", "toggle", false, "Portrait background", on = PortraitOn, turn = true },
    { "portraitBgColorMode", "dropdown", "CUSTOM", "Background color", list = "bgColorMode", on = Background,
        normalize = function(value) return MSUF.UF.Shared.NormalizePortraitBgColorMode(value) end },
    { "portraitBgColor", "color", { 0.05, 0.05, 0.05 }, "Portrait Background Color",
        on = function(conf) return Background(conf) and MSUF.UF.Shared.NormalizePortraitBgColorMode(conf.portraitBgColorMode) == "CUSTOM" end },
    { "portraitBgColorA", "slider", 0.85, "Background opacity", 0, 1, 0.05, on = Background, beforeBind = function(control) M.UsePercentInput(control) end },
    { "portraitCastSpellIcon", "toggle", false, "Show cast spell icon in portrait", on = PortraitOn, turn = true },
}
-- The two rows that read and write by themselves: the side of an attached portrait and the size mode.
local function PortraitOwn(env, key)
    local P, ctx = M.GroupPortraitParts, env.ctx
    local function Call(field, value) P.SetValue(ctx, field, value) end
    if key == "position" then
        return { "segment", "position", nil, { "Position", P.Lists.position, env.width }, meta = P.Meta(ctx, "position", "portraitMode"),
            get = function() return GP().Val("party", "portraitMode", "OFF") == "RIGHT" and "RIGHT" or "LEFT" end,
            write = { call = Call, keyOnly = true, convert = function(value) return value == "RIGHT" and "RIGHT" or "LEFT" end,
                before = function(value) M._msuf2LastGroupPortraitSide = value end } --[[schema setter: J5.GroupPortrait.Position]] }
    end
    return { "segment", "portraitSizeMode", nil, { "Size mode", P.Lists.sizeMode, env.width },
        get = function()
            local mode = PartyConf().portraitSizeMode
            if mode == "UNIFORM" or mode == "SEPARATE" then return mode end
            return SeparateSize(PartyConf()) and "SEPARATE" or "UNIFORM"
        end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
        write = { call = Call, keyOnly = true, convert = function(value) return value == "SEPARATE" and "SEPARATE" or "UNIFORM" end }
        --[[schema setter: H4.Group.7]] }
end
local function PortraitList(name)
    local P = M.GroupPortraitParts
    if name == "classStyle" then return P.ClassStyleValues end
    return P.Lists[name] or M.UnitSectionsShared.PortraitPlacementValues()[name == "placement" and "modes" or name]
end
local function Portrait(env, e)
    local P, key, kind = M.GroupPortraitParts, e[1], e[2]
    local args, values = { e[4] }, e.list and PortraitList(e.list)
    if kind == "slider" then args = { e[4], e[5], e[6], e[7], env.width }
    elseif values then args = { e[4], values, env.width } end
    return { kind = kind, values = values, beforeBind = e.beforeBind, reason = e.turn and WaitsForPortrait() or e.reason and P[e.reason],
        enabled = function() return e.on(PartyConf()) end,
        onOptionSelected = key == "portraitRender" and function(value)
            if value == "3D" then M.UnitSectionsShared.Show3DPortraitWarning(GP().Val("party", "portraitModelInstanceCombat", false) ~= true) end
        end or nil,
        row = P.Row(env.ctx, { kind, key, e[3], args, normalize = e.normalize }, kind) }
end
Specs.AddRow(ID .. "portrait.enabled", function(env)
    local row = M.GroupPortraitParts.SwitchRow(env.ctx)
    row.tip = Specs.Tip("Portrait")
    return { kind = "toggle", row = row }
end)
for _, e in ipairs(PORTRAIT) do Specs.AddRow(ID .. "portrait." .. e[1]:lower(), function(env) return Portrait(env, e) end) end
for _, key in ipairs({ "position", "portraitSizeMode" }) do
    local on = key == "position" and function(conf) return Placed(conf, "ATTACHED") end or function(conf) return Sized(conf) end
    Specs.AddRow(ID .. "portrait." .. key:lower(), function(env)
        return { kind = "segment", row = M.GroupPortraitParts.Row(env.ctx, PortraitOwn(env, key), "segment"), enabled = function() return on(PartyConf()) end,
            reason = key ~= "position" and WaitsForPortrait() or nil }
    end)
end
for _, axis in ipairs({ "x", "y" }) do
    Specs.AddRow(ID .. "preview.selection.portrait_offset_" .. axis, function()
        return { kind = "tool", open = function(ui)
            local box = ui.groupBox
            local handle = box and box._handles.portrait
            if not handle then return false end
            M.PreviewSelectionBar.SelectHandle(box, handle)
            local bar = box._msuf2SelectionBar
            return M.EditorPilot.Flash(axis == "x" and bar.editX or bar.editY)
        end }
    end)
end

Specs.GroupLayout = { Row = Row, Flag = Flag }
Specs.Late(function()
    for _, row in ipairs(M.GroupFrameAppearance.rows) do
        if row.group then
            for _, group in ipairs({ "party", "raid", "mythicraid" }) do
                Specs.AddRow(ID .. "appearance." .. group .. "." .. row[1]:lower(), function(env) return Texture(env, row) end)
            end
        end
    end
    for _, list in ipairs({ PLAIN, SIZING }) do
        for _, e in ipairs(list) do Specs.AddRow(ID .. (e.path or "field." .. e[2]):lower(), function(env) return Row(env, e) end) end
    end
    for _, info in ipairs(HEALTH_CHANGE) do
        local e = HealthChange(info)
        Specs.AddRow(ID .. "field." .. e[2]:lower(), function(env) return Row(env, e) end)
    end
    for _, e in ipairs(ALPHA) do Specs.AddRow(ID .. "field." .. e[1]:lower(), function(env) return Alpha(env, e) end) end
    Specs.AddRow(ID .. "anchor.custom.value", AnchorBox)
    -- The growth tiles: a click sets the group's growth direction (the page's tile command).
    for _, info in ipairs(GP().GROWTH_TILE_VALUES) do
        local path = "field.growth.option." .. info.value:lower()
        Specs.AddRow(ID .. path, function()
            local label = M.Format("Growth: %s", M.Tr(info.text))
            return { kind = "button", row = { "button", path, nil, { label } },
                spec = function(ctx)
                    local meta = GP().ControlMeta(ctx, path, "setting")
                    return { id = meta.controlId, kind = "button", labelKey = label, scope = "group", applyDomain = "geometry",
                        setting = Schema.GroupKeys("growth"), meta = meta }
                end,
                action = function() GP().Set(GP().CurrentScope(), "growth", info.value, "geometry") end }
        end)
    end
    for token in M.GroupLayoutParts.ClassPriorityTokens:gmatch("[^,]+") do
        local path = "sorting.class_priority.row." .. token:lower()
        Specs.AddRow(ID .. path, function(env) return Priority(env, ClassPriority, token, path) end)
    end
    for _, def in ipairs(GP().ROLE_SORT_DEFS) do
        local path = "sorting.role_priority.row." .. def.key:lower()
        Specs.AddRow(ID .. path, function(env) return Priority(env, RolePriority, def.key, path) end)
    end
end, { rows = { "menu2.gf_layout.group" } })