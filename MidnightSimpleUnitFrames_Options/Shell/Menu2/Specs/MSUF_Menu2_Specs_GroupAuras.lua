local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- The group aura rows (7.0 page gf_auras) as editor specs: the Buffs, Debuffs and External Defensives parts of Party and
-- Raid, the Auras root switch and the Dispel part. Each row is the Schema row the 7.0 page binds
-- (Pages/MSUF_Menu2_Auras_Group.lua for Style, Ordering and Filters, Pages/MSUF_Menu2_GroupAuras.lua for Layout): the same
-- control id, saved key, read, write, apply reason and gate. A group row reads and writes the group the editor scope names
-- (env.unit, passed to every read and write below); the lane and the tool a row belongs to are its control id and its view, so
-- nothing here reads M.editorGroupAuraLane or M.editorGroupAuraTool. A lane's Bars rows are in Specs_AuraBars.lua (one table
-- for units and groups); the Spell indicators part's rows are in Specs_GroupIndicators.lua.
local LANES = { "buff", "debuff", "externals" }
local CONTROL = "menu2.gf_auras.auras."
local NOTE = "Resolves the selected aura scope and lane, canonicalizes values and requests the aura runtime."
local GROUP_WRITE = "Writes the selected aura lane to paired Raid scopes and activates their renderer."
local RENDERERS = { "gf_party.auras.renderer", "gf_raid.auras.renderer", "gf_mythicraid.auras.renderer" }
local OWN_RENDERER = { "gf_{scope}.auras.renderer" }
local HOOK_LINE = { hook = true, titleAsLine = true }
local AURA_ONLY = { auraOnly = true }
local OVERLAY_ON = { showDurationBar = true, durationBarDisplay = "OVERLAY" }
local OVERLAY_OFF = { showDurationBar = false, durationBarDisplay = "BAR_ONLY" }
local NATIVE_KEY = { buff = "buffs", debuff = "debuffs", externals = "externals" }

local function Settings() return M.AuraGroupSettings end
local function GP() return M.GroupPage end
local function Model() return MSUF.MSUF_Auras3.MenuModel end
local function Retail() return MSUF.Client.IsRetail == true end
local function Reduced() return M.CLASSIC_AURA_FILTERS_REDUCED == true end
local function Tip(title, body) return Specs.Tip(title, body, Specs.TipOpts.aura) end
local function Route(scope, suffix) return { searchSettingKeys = M.GroupAuraSettingKeys(scope, suffix) } end
local function Combat() return M.IsConfigCombatLocked() end
local function Read(scope, lane) return Settings().GFReadGroup(scope, lane) end
local function Repaint() GP().RefreshGFPreview() end

-- The Schema row the page prepares for a group aura control (AurasPage.Row, Schema.Build). r: kind, label, meta, get, set,
-- write (a write contract), fallback, tip, values (dropdown), min and max (slider), note (why its set is a custom one),
-- enabled, alwaysOn, beforeBind; shared (a setting of every aura frame, no renderer to write), companions (the renderer keys
-- a write activates). A layout row (r.layout, r.key) binds the declaration the page's BindAuraWidget builds for its widget.
local function Declaration(r)
    local meta, kind = r.meta, r.kind
    local args = { r.label }
    if kind == "slider" then args = { r.label, r.min, r.max, 1 }
    elseif kind == "dropdown" then args = { r.label, r.values } end
    local decl = { kind = kind, values = r.values, enabled = r.enabled, reason = r.reason, alwaysOn = r.alwaysOn, beforeBind = r.beforeBind }
    if not r.layout then
        decl.row = { kind, meta.controlId, r.fallback, args, get = r.get, set = r.set, write = r.write, meta = meta, tip = r.tip,
            customSetReason = r.set and (r.note or GROUP_WRITE) or nil, scope = r.shared and "auras" or "groups", domain = "auras",
            companionWrites = not r.shared and (r.companions or RENDERERS) or nil }
        return decl
    end
    local range
    if kind == "slider" then range, meta.step, meta.roundStep = { r.min, r.max, 1 }, 1, true end
    decl.row = { kind, r.key, r.fallback, args }
    function decl.spec()
        return { id = meta.controlId, kind = kind, labelKey = r.label, scope = "groups", applyDomain = "auras", get = r.get, set = r.set,
            customSetReason = "Resolves the active group aura lane and updates its runtime and layout companions.", meta = meta,
            range = range, writeTargets = GP().AuraWriteTargets(meta), companionWrites = OWN_RENDERER,
            defaultSource = function() return r.fallback end }
    end
    return decl
end

-- One group aura row: build(scope, ctx) returns the page row's fields. Its meta is the page's for the control id, with the
-- row's search route (r.route), unless the row brings its own. The search view is the one the page sets while it builds the
-- lane's tool (kind groupAuraWorkspace, value <scope>_<lane>_<tool>).
local function Group(id, build)
    Specs.AddRow(CONTROL .. id, function(env)
        local ctx, C = env.ctx, M.AuraControls
        C.ConfigureSearchView(ctx, env.setting.prepareKind, env.setting.prepareValue)
        local r = build(env.unit:sub(4), ctx)
        r.meta = r.meta or C.AuraControlMeta(ctx, id, nil, r.route)
        return Declaration(r)
    end)
end

-- Lane > Style and Ordering (7.0: BuildGroupStyle*, BuildGroupOrdering). token, saved field, kind, label, default, apply mode;
-- then the row's range, values (a function of the lane), tip (or help, a function that builds it), a label that depends on the
-- lane, the page's own read and write, the duration bar rule (on), the ordering path the row shows under (visible) and whether
-- a write repaints the preview. A lane's switch, slider or dropdown writes both paired Raid scopes (GFWriteGroupValue).
local function Anchors() return M.AuraSettings.GFAnchorValues() end
local function SettingValues(name) return function() return M.AuraSettings[name] end end
local function Reverse(field) return function(group) return group[field] == true and "REVERSE" or "NORMAL" end end
local function IsReverse(value) return value == "REVERSE" end
local function SortMethod(value, lane) return M.AuraSettings.NormalizeAuraSortMethodForLane(lane, value or "DEFAULT") end
local function IconTimer(lane) return Retail() and (lane == "buff" or lane == "debuff") end
local function DurationLabel(lane) return IconTimer(lane) and "Show Timer on Icon" or "Show Duration Bar" end
-- 7.0: AuraControls.AddAuraTooltipHelp.
local function AuraTooltip()
    return Tip("Aura tooltip", M.Format("Controls this aura lane independently. The \"Show unit frame tooltips\" choice under %s affects "
        .. "only unit and group frames. Auras only reuse the selected Blizzard/MSUF look and cursor placement.",
        M.NavPath("opt_misc", "Unit frame tooltips")))
end
-- Retail shows the duration bar as a timer on the icon (it turns the OVERLAY display on); its rows follow the lane's bar state.
local function WriteDurationBar(scope, lane, value, mode)
    local G = Settings()
    if IconTimer(lane) then
        G.GFWriteGroupValues(scope, lane, value and OVERLAY_ON or OVERLAY_OFF, mode)
    else
        G.GFWriteGroupValue(scope, lane, "showDurationBar", value and true or false, mode)
    end
end
local function ReadDurationBar(group, lane)
    if IconTimer(lane) and group.durationBarDisplay ~= "OVERLAY" then return false end
    return group.showDurationBar and true or false
end
-- timer: what only an icon draws (aura bars place their own texts and have no swipe).
local BAR_RULES = {
    timer = function(_, asBars) return not asBars end,
    bar = function(on, asBars) return on and not asBars end,
    fill = function(on, asBars) return on or asBars end,
}
local STYLE = {
    { "iconzoom", "iconZoom", "slider", "Icon zoom (%)", 100, "visual", min = 100, max = 200, route = true },
    { "showtooltip", "showTooltip", "toggle", "Show Tooltip", true, "visual", help = AuraTooltip },
    { "showcooldown", "showCooldown", "toggle", "Show Cooldown Text", true, "visual" },
    { "showcooldownswipe", "showCooldownSwipe", "toggle", "Show Cooldown Swipe", true, "visual", on = "timer" },
    { "cooldownsize", "cooldownSize", "slider", "Cooldown text size", 8, "auras", min = 6, max = 24 },
    { "cooldownanchor", "cooldownAnchor", "dropdown", "Cooldown anchor", "CENTER", "auras", values = Anchors, on = "timer" },
    { "cooldownx", "cooldownX", "slider", "Cooldown X", 0, "auras", min = -40, max = 40, on = "timer" },
    { "cooldowny", "cooldownY", "slider", "Cooldown Y", 0, "auras", min = -40, max = 40, on = "timer" },
    { "cooldown-swipe-direction", "cooldownSwipeReverse", "dropdown", "Swipe direction", "NORMAL", "visual", on = "timer",
        values = SettingValues("COOLDOWN_SWIPE_DIRECTION_VALUES"), read = Reverse("cooldownSwipeReverse"), store = IsReverse,
        tip = { "Cooldown swipe direction", "Reverses only the swipe overlay. Icon size and position stay unchanged." } },
    { "cooldowndecimalseconds", "cooldownDecimalSeconds", "slider", "Show decimals below (seconds)", 3, "visual", min = 0, max = 30,
        tip = { "Cooldown text format", "Remaining time below this value uses one decimal place. Timers show unitless seconds below 1 minute "
            .. "and localized minutes above it. Set 0 for whole seconds only." } },
    { "showstacks", "showStacks", "toggle", "Show Stack Count", true, "visual" },
    { "stacksize", "stackSize", "slider", "Stack text size", 10, "auras", min = 6, max = 24 },
    { "stackanchor", "stackAnchor", "dropdown", "Stack anchor", "BOTTOMRIGHT", "auras", values = Anchors, on = "timer" },
    { "stackx", "stackX", "slider", "Stack X", 0, "auras", min = -40, max = 40, on = "timer" },
    { "stacky", "stackY", "slider", "Stack Y", 0, "auras", min = -40, max = 40, on = "timer" },
    { "showdurationbar", "showDurationBar", "toggle", "Show Duration Bar", false, "auras", label = DurationLabel, on = "timer",
        read = ReadDurationBar, write = WriteDurationBar },
    { "durationbarheight", "durationBarHeight", "slider", "Height", 2, "visual", min = 1, max = 16, on = "bar" },
    { "durationbardisplay", "durationBarDisplay", "dropdown", "Display", "BAR_ONLY", "visual",
        values = SettingValues("DURATION_BAR_DISPLAY_VALUES"),
        tip = { "Duration bar display", "Bar Only hides the aura icon. Icon + Bar keeps the icon and draws the duration bar on it." } },
    { "durationbarposition", "durationBarPosition", "dropdown", "Position", "BOTTOM", "visual", on = "bar",
        values = SettingValues("DURATION_BAR_POSITION_VALUES"),
        tip = { "Duration bar position", "Places the duration bar at the top or bottom edge of the aura slot." } },
    { "durationbardirection", "durationBarDirection", "dropdown", "Fill mode", "REMAINING", "auras", on = "fill",
        values = SettingValues("DURATION_BAR_DIRECTION_VALUES"),
        tip = { "Duration bar fill mode", "Remaining shrinks as the aura expires. Elapsed grows until the aura expires." } },
    { "sortmethod", "sortMethod", "dropdown", "Sort by", "DEFAULT", "visual", visible = "ordering.sort-method", route = true,
        repaint = false, values = function(lane) return M.AuraSettings.AuraSortMethodValues(lane) end, store = SortMethod,
        read = function(group, lane) return SortMethod(group.sortMethod, lane) end,
        tip = { "Aura sorting", "Only relevant sorting methods are shown for helpful and harmful auras." } },
    { "sort-direction", "sortReverse", "dropdown", "Order", "NORMAL", "visual", visible = "ordering.sort-direction", route = true,
        repaint = false, values = SettingValues("AURA_SORT_DIRECTION_VALUES"), read = Reverse("sortReverse"), store = IsReverse,
        tip = { "Aura sort order", "Reversed flips the complete priority order." } },
}

-- Mythic raid shares Raid's duration bar, but shows its own lanes as bars.
local function AsBars(scope, lane) return GP().AuraGroup(scope, lane).showAuraBars == true end

-- What enables a duration bar row on the Retail clients (7.0: refreshDurationBarSummary), given the lane's bar state.
local function BarRule(scope, lane, name)
    if not (name and IconTimer(lane)) then return nil end
    local rule = BAR_RULES[name]
    return function()
        local group = Read(scope, lane)
        return rule(group.showDurationBar == true and group.durationBarDisplay == "OVERLAY", AsBars(scope, lane))
    end
end
local function BarReason(scope, lane, name)
    if not (name and IconTimer(lane)) then return nil end
    local W = M.Widgets
    local function NotBars() return not AsBars(scope, lane) end
    local function TimerOn()
        local group = Read(scope, lane)
        return group.showDurationBar == true and group.durationBarDisplay == "OVERLAY"
    end
    if name == "timer" then return W.TurnOffReason("Show as Bars", NotBars) end
    if name == "bar" then
        return W.ReasonChain(W.TurnOffReason("Show as Bars", NotBars), W.TurnOnReason(DurationLabel(lane), TimerOn))
    end
    return W.TurnOnReason(DurationLabel(lane), function() return TimerOn() or not NotBars() end)
end

local function StyleGet(def, scope, lane)
    local field, default, kind = def[2], def[5], def[3]
    return function()
        local group = Read(scope, lane)
        if def.read then return def.read(group, lane) end
        local value = group[field]
        if kind == "toggle" then
            if value == nil and field == "showTooltip" then value = Settings().GFReadRoot(scope).showTooltip end
            if value == nil then value = default end
            return value and true or false
        end
        if kind == "slider" then return tonumber(value) or default end
        return value or default
    end
end

local function StyleSet(def, scope, lane)
    local field, default, kind, mode = def[2], def[5], def[3], def[6]
    return function(value)
        if def.write then
            def.write(scope, lane, value, mode)
        else
            if def.store then value = def.store(value, lane)
            elseif kind == "slider" then value = M.AuraSettings.Round(value)
            elseif kind == "toggle" then value = value and true or false
            else value = value or default end
            Settings().GFWriteGroupValue(scope, lane, field, value, mode)
        end
        if def.repaint ~= false then Repaint() end
    end
end

local function StyleRow(lane, def)
    local path = "group-style.lane." .. lane .. "." .. def[1]
    Group(path, function(scope, ctx)
        local route = def.route and Route(scope, ".auras." .. lane .. "." .. def[2])
        return { kind = def[3], label = def.label and def.label(lane) or def[4], min = def.min, max = def.max, route = route,
            meta = def.visible and M.AuraControls.AuraControlMetaAtVisiblePath(ctx, path, "group-workspace.lane." .. lane .. "." .. def.visible,
                nil, route),
            tip = def.help and def.help() or def.tip and Tip(def.tip[1], def.tip[2]),
            values = def.values and def.values(lane), enabled = BarRule(scope, lane, def.on),
            reason = BarReason(scope, lane, def.on),
            get = StyleGet(def, scope, lane), set = StyleSet(def, scope, lane) }
    end)
end

-- Style rows that are not a field of the lane's group: the debuff border mode (Dispel part), the Large Groups scale of the root
-- and the shared Animate new icons switch (Mainline).
local function SpecialStyleRows()
    Group("group-style.lane.debuff.dispel-border-mode", function(scope)
        local G = Settings()
        return { kind = "dropdown", label = "Dispel-type Border", values = Model().DebuffTypeBorderModeValues(),
            note = "Writes the paired aura scopes and synchronizes the legacy debuff border mode.",
            get = function() return G.ReadGroupDebuffTypeBorderMode(scope, "debuff") end,
            set = function(value)
                G.WriteGroupDebuffTypeBorderMode(scope, "debuff", value)
                Repaint()
            end }
    end)
    Group("group-style.root.dynamicscale", function(scope)
        local G = Settings()
        return { kind = "toggle", label = "Scale Icons for Large Groups",
            get = function() return G.GFReadRoot(scope).dynamicScale and true or false end,
            set = function(value)
                G.GFWriteRootValue(scope, "dynamicScale", value and true or false, "auras")
                Repaint()
            end }
    end)
    if MSUF.Client.Family ~= "Mainline" then return end
    -- One switch for every aura frame: Frame Defaults is its home, each lane shows it greyed with the link there (UX12 C8-04).
    local setting, home = "auras3.shared.animateNewIcons", Specs.SetInFrameDefaults("Animate new icons")
    for _, lane in ipairs(LANES) do
        Group("group-style.lane." .. lane .. ".animate-new-icons", function()
            return { kind = "toggle", label = "Animate new icons", shared = true, note = NOTE, enabled = Specs.Never, reason = home,
                route = { settingKey = setting, setting = setting },
                tip = Tip("Animate new icons", "New icons fade in. This setting applies to Unit Frames and Group Frames."),
                get = function() return Model().ReadSharedBool("animateNewIcons", false) end,
                set = function(value)
                    Model().WriteSharedBool("animateNewIcons", value == true)
                    M.AuraControls.RequestAuraRuntime("shared", "AURAS3_NEW_ICON_ANIMATION")
                    M.AurasParts.ApplyService.Flush()
                    Repaint()
                end }
        end)
    end
end

-- Lane > Layout (7.0: Pages/MSUF_Menu2_GroupAuras.lua, BuildLaneLayoutSection).
local growthValues
local function GrowthValues()
    growthValues = growthValues or M.ValueTextList("RIGHTDOWN", "Right then Down", "LEFTDOWN", "Left then Down",
        "RIGHTUP", "Right then Up", "LEFTUP", "Left then Up", "UP", "Up (Single Column)", "DOWN", "Down (Single Column)")
    return growthValues
end
local function LaneAnchors()
    local gp = GP()
    return #gp.STATUS_ICON_ANCHORS > 0 and gp.STATUS_ICON_ANCHORS or gp.AURA_ANCHORS
end
-- saved field, label, kind, then the slider's range. external: the search route names the Externals key; route: every lane's.
local LAYOUT = {
    { "anchor", "Anchor", "dropdown", values = LaneAnchors },
    { "growth", "Growth", "dropdown", values = GrowthValues, external = true },
    { "max", "Max", "slider", 0, 20, external = true },
    { "size", "Size", "slider", 8, 80 },
    { "layer", "Layer (1-30)", "slider", 1, 30, external = true },
    { "perRow", "Per row", "slider", 1, 20 },
    { "spacing", "Gap", "slider", 0, 12 },
    { "iconScale", "Icon scale (%)", "slider", 20, 300, token = "icon-scale", fallback = 100, route = true },
}

-- The fixed fallback of each lane's layout the rows show while nothing is saved; saved aura values keep their own owner.
local LAYOUT_DEFAULTS = {
    buff = { anchor = "BOTTOMRIGHT", growth = "LEFTUP", size = 22, perRow = 4, max = 6, spacing = 1, layer = 5 },
    externals = { anchor = "CENTER", growth = "RIGHTDOWN", size = 28, perRow = 3, max = 2, spacing = 1, layer = 7 },
    debuff = { anchor = "TOPLEFT", growth = "RIGHTDOWN", size = 20, perRow = 3, max = 6, spacing = 1, layer = 6 },
}

local function QueueLane(scope, activated)
    if not activated then GP().AurasRoot(scope, true) end
    GP().QueueGF(scope, "auras")
end
local function RepaintLane(scope)
    if not Combat() then GP().RefreshGFPreview(scope, AURA_ONLY) end
end

local function LayoutDropdown(scope, lane, key, fallback)
    local function get() return GP().AuraGroup(scope, lane)[key] or fallback end
    local function set(value)
        if Combat() then return end
        local group = GP().AuraGroup(scope, lane)
        value = value or fallback
        if group[key] == value then return end
        group[key] = value
        GP().AurasRoot(scope, true)
        RepaintLane(scope)
        QueueLane(scope)
    end
    return get, set
end

-- 7.0: BindLiveAuraSlider. The preview repaints on every tick; the runtime applies once when the drag ends (the first menu timer
-- after the mouse is released), or when the row hides or shows again.
local function LayoutSlider(scope, lane, key, fallback)
    local live = {}
    local function Flush()
        if not live.pending then return end
        if Combat() then
            live.scheduled = nil
            return
        end
        local current = live.root == GP().AurasRoot(scope)
        live.pending, live.root, live.scheduled = nil, nil, nil
        if current then QueueLane(scope, true) end
    end
    local function Release()
        if not live.pending or live.scheduled or Combat() then return end
        live.scheduled = true
        M.MenuTimer.After(0, Flush)
    end
    function live.get() return tonumber(GP().AuraGroup(scope, lane)[key]) or fallback end
    function live.set(value)
        value = math.floor((tonumber(value) or fallback or 0) + 0.5)
        local group = GP().AuraGroup(scope, lane)
        if group[key] == value then return end
        group[key] = value
        live.root, live.pending = GP().AurasRoot(scope, true), true
        RepaintLane(scope)
        if live.scheduled or live.control and live.control._msuf2SliderActive == true then return end
        Flush()
    end
    function live.hook(control)
        live.control = control
        control:HookScript("OnMouseUp", Release)
        control:HookScript("OnHide", Flush)
        control:HookScript("OnShow", Flush)
    end
    return live
end

-- The lane's controls follow its backend switch; Per row also waits for a growth that wraps and for the icon layout.
local function LayoutGate(scope, lane, key, reason)
    local function shown() return GP().AuraLaneEnabled(scope, lane) end
    if key ~= "perRow" then return shown, reason end
    return Specs.AuraRows.PerRowGate(function()
        local group = GP().AuraGroup(scope, lane)
        return group.growth or LAYOUT_DEFAULTS[lane].growth, Retail() and lane ~= "externals" and group.showAuraBars == true
    end, shown, reason)
end

-- The lane's own Visible switch and the group aura root switch both gate it (GP.AuraLaneEnabled reads the two).
local function LaneReason(scope, lane)
    local W = M.Widgets
    return W.ReasonChain(W.TurnOnReason("Visible", function() return GP().AuraGroup(scope, lane).enabled ~= false end),
        W.TurnOnReason("Enable group auras", function() return GP().AurasRoot(scope).enabled ~= false end))
end

local function LayoutRow(lane, def)
    local key, kind = def[1], def[3]
    Group("group-workspace.lane." .. lane .. ".layout." .. (def.token or M.AuraCatalogToken(key)), function(scope)
        -- The fixed fallback of a lane the page shows while nothing is saved.
        local fallback = def.fallback or LAYOUT_DEFAULTS[lane][key]
        local enabled, reason = LayoutGate(scope, lane, key, LaneReason(scope, lane))
        local r = { layout = true, key = key, kind = kind, label = def[2], fallback = fallback, enabled = enabled, reason = reason,
            route = (def.route or def.external and lane == "externals") and Route(scope, ".auras." .. lane .. "." .. key) or nil }
        if kind == "slider" then
            local live = LayoutSlider(scope, lane, key, fallback)
            r.min, r.max, r.get, r.set, r.beforeBind = def[4], def[5], live.get, live.set, live.hook
        else
            r.values = def.values()
            r.get, r.set = LayoutDropdown(scope, lane, key, fallback)
        end
        return r
    end)
end

-- A temporary change of visibility takes over the native lane. Returning to the original state restores its
-- previous ownership, including implicit defaults. Each profile and group has its own lane table.
local switched = setmetatable({}, { __mode = "k" })
local function SetVisible(scope, lane, on)
    local root, group = GP().AurasRoot(scope), GP().AuraGroup(scope, lane)
    local native = NATIVE_KEY[lane]
    local prior = switched[group]
    if prior and prior.on == on and root.enabled == true and group.enabled == not on
        and root.blizzardTypes[native] == false and root.renderer == "CUSTOM"
        and (not prior.snapshot or MSUF.ProfileFields.Equal(root, prior.snapshot)) then
        group.enabled, root.blizzardTypes[native], root.enabled = prior.lane, prior.native, prior.root
        switched[group] = nil
    else
        local state = { lane = group.enabled, native = root.blizzardTypes[native], root = root.enabled,
            on = GP().AuraLaneEnabled(scope, lane) }
        root.enabled, root.blizzardTypes[native], group.enabled = true, false, on
        -- Never switch the whole group back off over a later edit to another lane.
        if state.root ~= true then
            state.snapshot = M.DeepCopy(root)
            state.snapshot.renderer = "CUSTOM"
        end
        switched[group] = state
    end
    QueueLane(scope)
end

-- Both switches stay editable while the lane is off.
local function SwitchRows()
    for _, lane in ipairs(LANES) do
        Group("group-workspace.lane." .. lane .. ".enabled", function(scope)
            return { layout = true, kind = "toggle", key = "laneEnabled", label = "Visible", alwaysOn = true,
                route = Route(scope, ".auras." .. lane .. ".enabled"),
                get = function() return GP().AuraLaneEnabled(scope, lane) end,
                set = function(value) SetVisible(scope, lane, value == true) end }
        end)
    end
    Group("group-workspace.root.enabled", function(scope)
        return { layout = true, kind = "toggle", key = "rootEnabled", label = "Enable group auras", route = Route(scope, ".auras.enabled"),
            get = function() return GP().AurasRoot(scope).enabled ~= false end,
            set = function(value)
                GP().AurasRoot(scope).enabled = value and true or false
                QueueLane(scope)
            end }
    end)
    Group("group-workspace.lane.externals.auto-blacklist-buffs", function(scope)
        local key = ".auras.externals.autoBlacklistBuffs"
        return { kind = "toggle", label = "Auto-blacklist from Buffs", fallback = true, companions = OWN_RENDERER,
            -- One catalog identity covers every scope search captures.
            route = { searchSettingKeys = { "gf_party" .. key, "gf_raid" .. key, "gf_mythicraid" .. key } },
            tip = Specs.Tip("Auto-blacklist from Buffs", "While External Defensives is shown and its Max is above 0, Buffs leaves out every "
                .. "aura Blizzard marks as an external defensive. With External Defensives off, those auras stay in Buffs.", HOOK_LINE),
            get = function() return GP().AuraGroup(scope, "externals").autoBlacklistBuffs ~= false end,
            write = { source = function() return GP().AuraGroup(scope, "externals") end, strictBoolean = true,
                resolve = function() return "gf_" .. scope .. key end,
                after = function() QueueLane(scope) end } --[[schema setter: J5.GroupAuras.AutoBlacklist]] }
    end)
end

-- Lane > Filters (7.0: BuildCompactGroupAuraFilters). The blacklist reads and writes go through the group filter model.
local function FilterToken(scope, lane) return Settings().CanonicalGroupFilterValue(Read(scope, lane).filterToken or "ALL", lane) end
-- MSUF Highlights is its own complete buff list: the runtime leaves Hide permanent and Maximum duration out of it
-- (MSUF_UF_Group_Config.lua, allowDurationless), so both rows wait while it is the buff filter.
local HIGHLIGHTS = "MSUF_GROUP_HIGHLIGHTS_V1"
local function DurationGate(scope, lane, r)
    if lane ~= "buff" then return r end
    function r.enabled() return FilterToken(scope, lane) ~= HIGHLIGHTS end
    function r.reason()
        if FilterToken(scope, lane) == HIGHLIGHTS then return M.Tr("MSUF Highlights ignores this option.") end
    end
    return r
end

local function HidePermanentRow(lane)
    Group("group-workspace.lane." .. lane .. ".filters.hide-permanent", function(scope)
        local reduced = Reduced()
        return DurationGate(scope, lane, { kind = "toggle", label = "Hide permanent",
            note = reduced and "Executes the existing composite command, conversion or selection-dependent policy." or NOTE,
            -- Raid and Mythic Raid share the blacklist; search knows it by the one Raid key.
            route = { searchSettingKeys = { (scope == "party" and "gf_party" or "gf_raid") .. ".auras." .. lane .. ".blacklist.hidePermanent" } },
            tip = Tip("Hide permanent auras", reduced and "Always excludes auras without a duration."
                or "Hides auras without a duration. MSUF Highlights uses its own spell list and ignores this option."),
            get = function() return Model().ReadGroupBlacklistHidePermanent(scope, lane) == true end,
            set = function(value)
                if Model().WriteGroupBlacklistHidePermanent(scope, lane, value) then Settings().QueueGroupScope(scope, reduced and "auras" or "visual") end
            end })
    end)
end

local function MaxDurationRow(lane)
    Group("group-workspace.lane." .. lane .. ".filters.max-duration", function(scope)
        return DurationGate(scope, lane, { kind = "slider", label = "Maximum duration", min = 0, max = 180, note = NOTE, route = {},
            beforeBind = M.AuraControls.ConfigureMaxDurationSlider,
            get = function() return Model().ReadGroupBlacklistMaxDuration(scope, lane) or 0 end,
            set = function(value)
                if Model().WriteGroupBlacklistMaxDuration(scope, lane, value) then Settings().QueueGroupScope(scope, "visual") end
            end })
    end)
end

-- One native filter switch of a lane: only one token is active, so turning the active one off falls back to All.
local function NativeFilterRow(lane, item)
    Group("group-workspace.lane." .. lane .. ".filters.native." .. M.AuraCatalogToken(item.value), function(scope, ctx)
        return { kind = "toggle", label = item.text or item.value,
            route = FilterToken(scope, lane) == item.value and Route(scope, ".auras." .. lane .. ".filterToken") or nil,
            tip = Tip(item.tooltipTitle or item.text or item.value, item.tooltip or item.description or "Only one filter can be active."),
            get = function() return FilterToken(scope, lane) == item.value end,
            set = function(enabled)
                local current, off = FilterToken(scope, lane), {}
                if enabled and current ~= item.value then
                    for _, other in ipairs(Settings().GroupFilterValues(lane)) do
                        if other.value == current then off[1] = other.text or other.value end
                    end
                end
                Settings().GFWriteGroupValue(scope, lane, "filterToken", enabled and item.value or (current == item.value and "ALL" or current),
                    "visual")
                M.AuraControls.FiltersTurnedOff(off)
                M.AuraControls.QueueAurasPageRefresh(ctx, "group-native-filter-choice")
            end }
    end)
end

-- The Classic aura backends keep the ownership filters the unit lanes have (Only mine, Non-Player Auras on debuffs).
local function OwnershipFilterRow(lane, token, label, saved, tip)
    Group("group-workspace.lane." .. lane .. ".filters." .. token, function(scope)
        return { kind = "toggle", label = label, tip = tip, route = Route(scope, ".auras." .. lane .. ".filterToken"),
            get = function() return FilterToken(scope, lane) == saved end,
            set = function(value)
                local current, off = FilterToken(scope, lane), {}
                if value == true and current ~= saved and current ~= "ALL" then
                    for _, other in ipairs(Settings().GroupFilterValues(lane)) do
                        if other.value == current then off[1] = other.text end
                    end
                end
                Settings().GFWriteGroupValue(scope, lane, "filterToken", value == true and saved or "ALL", "auras")
                M.AuraControls.FiltersTurnedOff(off)
            end }
    end)
end

-- 12.2: Blizzard marks the debuffs its own party and raid frames leave out, and its aura containers filter on that mark.
local function BlizzardHiddenRow()
    Group("group-workspace.lane.debuff.filters.hide-blizzard-hidden", function(scope)
        return { kind = "toggle", label = "Hide debuffs Blizzard hides", fallback = false,
            route = Route(scope, ".auras.debuff.hideBlizzardHidden"),
            tip = Tip("Hide debuffs Blizzard hides", "Leaves out the debuffs Blizzard's own party and raid frames leave out. "
                .. "Blizzard picks them, and the list can change with patches. Works together with the other filters."),
            get = function() return Read(scope, "debuff").hideBlizzardHidden == true end,
            set = function(value) Settings().GFWriteGroupValue(scope, "debuff", "hideBlizzardHidden", value == true or nil, "visual") end }
    end)
end

local function FilterRows()
    if MSUF.Client.SupportsPartyFrameDebuffFilter then BlizzardHiddenRow() end
    for _, lane in ipairs({ "buff", "debuff" }) do
        HidePermanentRow(lane)
        if Reduced() then
            OwnershipFilterRow(lane, "only-mine", "Only mine", "Player", Tip("Only mine", lane == "debuff"
                and "Only Debuffs applied by the player." or "Only auras applied by the player."))
        else
            MaxDurationRow(lane)
            for _, item in ipairs(Settings().GroupFilterValues(lane)) do NativeFilterRow(lane, item) end
        end
    end
    if Reduced() then OwnershipFilterRow("debuff", "non-player", "Non-Player Auras", "NonPlayer") end
end

-- Lane > Blacklist (7.0: BuildCompactGroupAuraBlacklist). The add buttons of the editor are tool rows: they open the aura list
-- tool on the lane's blacklist (the preset and spell pickers and the blocked list live there).
local BLACKLIST_TOOLS = { buff = { "add", "add-preset-set", "add-preset-spell" }, debuff = { "add-preset-set", "add-preset-spell" } }
local function OpenList(ui, setting) return M.AuraLists.OpenSetting(ui, setting) or false end
local function BlacklistTool() return { kind = "tool", open = OpenList } end

Specs.Late(function()
    for _, lane in ipairs(LANES) do
        for _, def in ipairs(STYLE) do StyleRow(lane, def) end
        for _, def in ipairs(LAYOUT) do LayoutRow(lane, def) end
    end
    SpecialStyleRows()
    SwitchRows()
    FilterRows()
    for _, scope in ipairs({ "party", "raid", "mythicraid" }) do
        for lane, actions in pairs(BLACKLIST_TOOLS) do
            for _, action in ipairs(actions) do
                Specs.AddRow(CONTROL .. "group-workspace.scope." .. scope .. ".lane." .. lane .. ".blacklist." .. action, BlacklistTool)
            end
        end
    end
end, { rows = { "menu2.gf_auras.auras" } })
