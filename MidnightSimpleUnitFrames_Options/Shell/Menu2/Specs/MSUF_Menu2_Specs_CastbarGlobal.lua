local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, W = M.EditorSpecs, M.Widgets

-- The All frames castbar rows of the 7.0 Castbars page (Pages/MSUF_Menu2_GlobalCastbars.lua) and its timer bars (shown on
-- Player > Castbar: UnitEditorSections AddTimers). A row is the Schema row that page binds, minus its card position: the same control id,
-- saved key, default, write contract, apply reason and tip. The page runs a gate from a refresh after its section builds;
-- here a row names its gate (BuildGates) and the switch that opens it re-reads the selection (dependents). The four unit
-- switches of Interrupt Ready and the target fill direction are rows here too: a unit's Castbar part borrows them.
-- tools/tests/menu_editor_spec_equiv.lua holds each row to the page's control.
local CONTROL = "menu2.opt.castbar.global."
local KIND = { flowToggle = "toggle", switch = "toggle", toggle = "toggle", slider = "slider", dropdown = "dropdown", color = "color" }
local NORMALIZES = "Normalizes values or coordinates dependent profile writes and their runtime side effects."
local KICK_TOGGLES = { target = "kickReadyShowTarget", focus = "kickReadyShowFocus", boss = "kickReadyShowBoss", arena = "kickReadyShowArena" }
-- The page tables and the gates, filled in by the Specs.Late registration at the end (the pages load after the Specs files).
local GP, GATES

local function Always() return true end
local function ToFlag(value) return value and 1 or 0 end
local function TextureList() return GP.TextureValues(nil) end
local function TextureItems(follow) return function() return M.StatusBarTextureItems(follow) end end

-- What a write runs after its value is saved (the preview redraw, the focus kick and interrupt ready refreshes) is the page's own set,
-- GP.RefreshCastPreview, GP.ApplyKickReady, GP.ApplyFocusKickOptions and the rest (Preview/MSUF_Menu2_GlobalCastbars_Preview.lua).
local function InterruptDurationChanged()
    MSUF.Castbars.Config.Refresh()
    M.PlayCastbarPreviewInterrupt()
end
local function RefreshGCDLayout() GP.Provider("MSUF_GCDBar_RefreshLayout")() end

-- The gates the page syncs after its sections build.
local function NameShorteningOn()
    -- Older profiles used booleans or several positive shortening modes.
    local value = GP.ReadG("castbarSpellNameShortening", 0)
    return value == true or (tonumber(value) or 0) > 0
end
local function NameplatesRunning() return MSUF.Castbars.KickReady.HasNameplateConsumers() end
-- Only the box has a size and a place; the border and the fill draw on the castbar itself.
local function KickBox() return GP.ReadG("kickReadyStyle", "border") == "box" end
-- Only a toggle this client builds can turn the indicator on.
local function KickOn()
    for unit, key in pairs(KICK_TOGGLES) do
        if M.SupportsFrameScope(unit) and GP.ReadGBool(key, false) then return true end
    end
    return GP.ReadGBool("kickReadyShowNameplates", false) and M.CastbarSuiteNameplatesSupported()
end
-- The module's title reads at hover (the Suite may load after the options); its reason is built once per title.
local nameplatesTitle, nameplatesReason
local function NameplatesReason(control)
    local title = M.CastbarSuiteNameplatesTitle()
    if not nameplatesReason or title ~= nameplatesTitle then
        nameplatesTitle, nameplatesReason = title, W.TurnOnReason(title, NameplatesRunning)
    end
    return nameplatesReason(control)
end
local function BuildGates()
    local function Flag(key, default) return function() return GP.ReadGBool(key, default) end end
    local function Gate(label, isOn) return { enabled = isOn, reason = W.TurnOnReason(label, isOn) } end
    local master = Gate("Show GCD bar for instant casts", Flag("showGCDBar", false))
    local detached = Gate("Place GCD bar separately", Flag("gcdBarDetached", false))
    local needsBox = W.SetValueReason("Indicator style", "Color box next to cast", function() return not KickOn() or KickBox() end)
    return {
        spark = Gate("Spark (leading edge highlight)", Flag("castbarShowSpark", false)),
        artwork = Gate("Castbar artwork", Flag("castbarArtworkEnabled", false)),
        ticks = Gate("Spell-specific channel tick markers", Flag("castbarShowChannelTicks", false)),
        blink = Gate("Add stage blink (Empowered casts)", Flag("empowerStageBlink", true)),
        shorten = Gate("Spell name shortening", NameShorteningOn),
        focus = Gate("Focus interrupt tracker", Flag("enableFocusKickIcon", false)),
        gcd = master,
        gcdDetached = { enabled = function() return master.enabled() and detached.enabled() end,
            reason = W.ReasonChain(master.reason, detached.reason) },
        kick = { enabled = KickOn },
        kickBox = { enabled = function() return KickOn() and KickBox() end, reason = needsBox },
        kickSize = { enabled = function() return KickOn() and KickBox() and not GP.ReadGBool("kickReadyAutoSize", true) end,
            reason = W.ReasonChain(needsBox, W.TurnOffReason("Auto-size to castbar height",
                function() return not KickOn() or not KickBox() or not GP.ReadGBool("kickReadyAutoSize", true) end)) },
        nameplates = { enabled = NameplatesRunning, reason = NameplatesReason },
    }
end

local function RowArgs(kind, label, def)
    if kind == "slider" then return { label, def.range[1], def.range[2], def.range[3], 300 } end
    if kind == "dropdown" then return { label, def.values, 300 } end
    return { label }
end

local function ApplyInterruptReset(batch)
    GP.RefreshCastPreview()
    if batch.kickReady then batch.kickReady() end
end

-- The Schema row of a page row. def: key, row kind, default, label, apply reason, then range (slider), values (dropdown),
-- precise (a slider that keeps decimals), writeDefault, settingKey, classification, get, write (a factory), set,
-- customSetReason, after (what runs after the write), presence, dependents, gate, tip.
local function GlobalRow(prefix, def)
    local key, kind, default, label, reason = def[1], def[2], def[3], def[4], def[5]
    local toggle, slider = KIND[kind] == "toggle", kind == "slider"
    local exact = def.classification ~= "ephemeral" and { settingKey = def.settingKey or "general." .. key } or nil
    local meta = GP.CastbarControlMeta(prefix .. "." .. key, def.classification, exact)
    if slider then meta.step, meta.roundStep = def.range[3], not def.precise end
    local fallback = def.writeDefault
    if fallback == nil then fallback = default end
    local row = { kind, key, fallback, RowArgs(kind, label, def), reason = reason, domain = "castbar", meta = meta,
        customSetReason = def.customSetReason, set = def.set, get = def.get, tip = def.tip and Specs.Tip(label, def.tip, GP.CAST_TIP) }
    if not row.get then
        if toggle then row.get = function() return GP.ReadGBool(key, default) end
        elseif slider then row.get = function() return tonumber(GP.ReadG(key, default)) or default end
        else row.get = function() return GP.ReadG(key, default) end end
    end
    if def.write then
        row.write = def.write()
    elseif not def.set then
        local after = def.after
        local interrupt = prefix == "interrupt_ready" or prefix == "interrupt_ready.placement"
        row.write = { call = toggle and GP.SetGBool or GP.SetG, keyOnly = true,
            args = { reason, { castbar = def.castbar ~= false, preview = true, interruptLook = def.interruptLook } },
            numberDefault = slider and fallback or nil, round = slider and not def.precise,
            fallback = kind == "dropdown" and default or nil,
            after = function(value)
                local batch = M.editorResetBatch
                if interrupt and batch then
                    batch.afterWrite = ApplyInterruptReset
                    -- A synchronous consumer update also covers the engine and preview requests.
                    if not batch.kickReady or after == GP.ApplyKickReady
                        or after == GP.ApplyCastbarKickReady and batch.kickReady == GP.RequestCastPreviewRefresh then
                        batch.kickReady = after
                    end
                    return
                end
                GP.RefreshCastPreview()
                if after then after(value) end
            end } --[[schema setter: GlobalCastbars.Rows]]
    end
    return row
end

local function Decl(prefix, def)
    local gate = def.gate
    return { kind = KIND[def[2]], row = GlobalRow(prefix, def), switch = def[2] == "switch" or nil, dependents = def.dependents or def.presence,
        enabled = gate and gate.enabled, reason = gate and gate.reason }
end

-- The rows of one page prefix. A def that sets `presence` is also a list switch of its part: it reads and enables from the saved
-- key, and its row answers a write, so the switch builds no declaration while the list paints.
local function AddRows(prefix, defs)
    for _, def in ipairs(defs) do
        local id = CONTROL .. M.NormalizeControlPath(prefix .. "." .. def[1])
        Specs.AddRow(id, function() return Decl(prefix, def) end)
        if def.presence then
            Specs.AddPresence(id, { enabled = Always, read = function() return GP.ReadGBool(def[1], def[3]) end,
                row = function() return GlobalRow(prefix, def), "toggle" end })
        end
    end
end

-- Shared fallback sizes for units whose own size is zero. Keep them out
-- of Basics so the three castbar visibility switches stay together.
local FONT_SIZES = {
    { "castbarSpellNameFontSize", "slider", 0, "Castbar text", "MSUF2_CASTBAR_SPELL_SIZE", range = { 0, 48, 1 } },
    { "castbarTimeFontSize", "slider", 0, "Castbar time", "MSUF2_CASTBAR_TIME_SIZE", range = { 0, 48, 1 } },
}
function Specs.CastbarFontControl(key)
    return CONTROL .. M.NormalizeControlPath("behavior." .. key)
end
function Specs.AddSharedCastFonts(settings)
    for _, def in ipairs(FONT_SIZES) do
        local id = Specs.CastbarFontControl(def[1])
        settings[#settings + 1] = { key = id, control = id, page = "opt_castbar", section = "castbar_behavior",
            group = "text", detailGroup = "Font size", kind = "slider", label = def[4], savedKey = "general." .. def[1] }
    end
end

local function RegisterGeneral()
    FONT_SIZES[1].tip = "0 = " .. M.Tr("Auto")
    FONT_SIZES[2].tip = "0 = " .. M.Tr("Castbar text")
    AddRows("behavior", FONT_SIZES)
    AddRows("behavior", {
        { "castbarFadeEnabled", "flowToggle", false, "Fade castbars in and out", "MSUF2_CASTBAR_FADE", after = GP.RequestCastPreviewRefresh },
        { "castbarInterruptShake", "flowToggle", true, "Shake on interrupt", "MSUF2_CASTBAR_SHAKE", after = GP.RequestCastPreviewRefresh,
            tip = "Jolts a castbar sideways when the cast it shows is interrupted, so kicks are easy to notice. Applies to every castbar." },
        { "castbarShakeStrength", "slider", 8, "Shake strength", "MSUF2_CASTBAR_SHAKE_STRENGTH", range = { 0, 30, 1 }, after = GP.ShakeCastPreview,
            tip = "How far the bar jolts, in pixels. 0 turns the shake off even while Shake on interrupt is enabled." },
        { "castbarInterruptFeedbackDuration", "slider", 0.5, "Interrupt display duration (sec)", "MSUF2_CASTBAR_INTERRUPT_DURATION",
            range = { 0, 5, 0.1 }, precise = true, customSetReason = NORMALIZES,
            write = function()
                return { call = GP.SetG, keyOnly = true, numberDefault = 0.5, clamp = true,
                    args = { "MSUF2_CASTBAR_INTERRUPT_DURATION", { preview = true } }, after = InterruptDurationChanged }
                    --[[schema setter: H4.GlobalCastbars.1]]
            end,
            tip = "How long an interrupted cast stays visible with the interrupt message before the bar hides. 0 hides it immediately." },
        { "castbarUnifiedDirection", "flowToggle", false, "Always use fill direction for all casts", "MSUF2_CASTBAR_UNIFIED_DIRECTION",
            after = GP.RequestCastPreviewRefresh,
            tip = "Makes channeled spells fill up like normal casts. Off keeps the classic look where a channel starts full and drains." },
        { "castbarOpositeDirectionTarget", "flowToggle", false, "Use opposite fill direction for target", "MSUF2_CASTBAR_TARGET_DIRECTION",
            after = GP.RequestCastPreviewRefresh,
            tip = "Flips the fill direction on the Target castbar only, so it can mirror your Player castbar when the two frames face each "
                .. "other." },
        { "castbarFillDirection", "dropdown", "RTL", "Castbar fill direction", "MSUF2_CASTBAR_FILL_DIRECTION",
            values = M.ValueTextList("RTL", "Right to left (default)", "LTR", "Left to right"), after = GP.RequestCastPreviewRefresh,
            tip = "Which way the bar grows during a cast, on every castbar. Channels drain the other way unless Always use fill "
                .. "direction for all casts is on." },
        { "castbarShowChannelTicks", "flowToggle", false, "Spell-specific channel tick markers", "MSUF2_CASTBAR_TICKS",
            after = GP.RequestCastPreviewRefresh, dependents = true,
            tip = "Shows tick separators on the Player castbar while channeling.\n\nSupported spells use their actual tick count, including "
                .. "supported talent and channel-duration changes. Unsupported channels keep five evenly spaced fallback lines. Custom "
                .. "channel tick settings override the automatic layout.\n\nThe markers are event-driven and add no recurring channel polling." },
        { "castbarChannelTickSound", "flowToggle", false, "Play a sound on channel ticks", "MSUF2_CASTBAR_TICK_SOUND" },
        { "castbarAccentLastTick", "flowToggle", false, "Highlight last channel tick", "MSUF2_CASTBAR_LAST_TICK",
            after = GP.RequestCastPreviewRefresh, gate = GATES.ticks },
    })
    AddRows("filters", {
        { "castbarHideTradeSkills", "flowToggle", false, "Hide profession casts", "MSUF2_CASTBAR_HIDE_TRADESKILLS",
            after = GP.RequestCastPreviewRefresh,
            tip = "Keeps crafting and gathering casts off every castbar.\n\nThe profession flag is never a protected value, so this filter "
                .. "also holds for units whose spell data is restricted in PvP." },
        { "castbarShowPushback", "flowToggle", false, "Show cast pushback", "MSUF2_CASTBAR_PUSHBACK", after = GP.RequestCastPreviewRefresh,
            tip = "Appends the delay a cast has accumulated to the spell name, for example \"Fireball +0.4\".\n\nThe delay is read once per "
                .. "cast from the same event that starts the bar." },
        { "castbarHideLongCasts", "flowToggle", true, "Hide casts longer than 5 minutes", "MSUF2_CASTBAR_HIDE_LONG_CASTS",
            after = GP.RequestCastPreviewRefresh, tip = "Hides casts and channels with a known total duration longer than 5 minutes." },
    })
    AddRows("empowered", {
        { "empowerColorStages", "flowToggle", true, "Add color to stages (Empowered casts)", "MSUF2_CASTBAR_EMPOWER_COLOR",
            after = GP.ShowEmpoweredPreview },
        { "empowerStageBlink", "flowToggle", true, "Add stage blink (Empowered casts)", "MSUF2_CASTBAR_EMPOWER_BLINK",
            after = GP.ShowEmpoweredPreview, dependents = true },
        { "empowerStageBlinkTime", "slider", 0.25, "Stage blink time (sec)", "MSUF2_CASTBAR_EMPOWER_TIME", range = { 0.05, 1, 0.01 },
            precise = true, after = GP.ShowEmpoweredPreview, gate = GATES.blink },
    })
end

local function RegisterTextures()
    AddRows("textures", {
        { "castbarTexture", "dropdown", "Blizzard", "Foreground texture", "MSUF2_CASTBAR_TEXTURE", values = TextureList,
            after = GP.RequestCastPreviewRefresh },
        { "castbarBackgroundTexture", "dropdown", "Blizzard", "Castbar background texture", "MSUF2_CASTBAR_BG_TEXTURE", values = TextureList,
            after = GP.RequestCastPreviewRefresh,
            get = function()
                local value = GP.ReadG("castbarBackgroundTexture", nil)
                return (type(value) == "string" and value ~= "") and value or GP.ReadG("castbarTexture", "Blizzard")
            end },
        { "castbarArtworkEnabled", "flowToggle", false, "Castbar artwork", "MSUF2_CASTBAR_ARTWORK",
            after = GP.RequestCastPreviewRefresh, dependents = true },
        { "castbarArtworkNamePanel", "flowToggle", true, "Show dark cast name panel", "MSUF2_CASTBAR_NAME_PANEL",
            after = GP.RequestCastPreviewRefresh, gate = GATES.artwork },
        { "castbarOutlineThickness", "slider", 1, "Outline thickness", "MSUF2_CASTBAR_OUTLINE", range = { 0, 6, 1 },
            after = GP.RequestCastPreviewRefresh,
            tip = "Width of the border around each castbar, in pixels; 0 removes it. The Interrupt Ready border style colors this border, "
                .. "so keep it above 0 for that style." },
        { "castbarShowGlow", "flowToggle", false, "Show castbar glow effect", "MSUF2_CASTBAR_GLOW", after = GP.RequestCastPreviewRefresh,
            presence = true,
            tip = "Gradually brightens the bar toward white as a cast nears its end, so the last moment of a cast is easy to spot." },
        { "castbarShowLatency", "flowToggle", true, "Show latency indicator", "MSUF2_CASTBAR_LATENCY", after = GP.RequestCastPreviewRefresh,
            presence = true,
            tip = "Shades the end of the Player castbar by your latency or spell queue window, whichever is larger, to help time your next "
                .. "spell. Player castbar only." },
        { "castbarShowSpark", "flowToggle", false, "Show spark (leading edge highlight)", "MSUF2_CASTBAR_SPARK",
            after = GP.RequestCastPreviewRefresh, presence = true },
        { "castbarSparkOverflow", "flowToggle", true, "Spark extends beyond bar", "MSUF2_CASTBAR_SPARK_OVERFLOW",
            after = GP.RequestCastPreviewRefresh, gate = GATES.spark,
            tip = "Lets the spark stick out above and below the bar at about twice its height. Only matters while the spark is shown." },
        { "castbarShowLatencyText", "flowToggle", false, "Show network latency in milliseconds", "MSUF2_CASTBAR_LATENCY_TEXT",
            after = GP.RequestCastPreviewRefresh },
    })
    AddRows("name_shortening", {
        -- The switch saves 0 or 1 under the page's own key, so it names its read and write.
        { "shorten", "switch", nil, "Spell name shortening", nil, settingKey = "general.castbarSpellNameShortening",
            get = NameShorteningOn, dependents = true, customSetReason = NORMALIZES,
            write = function()
                return { call = GP.SetG, keyOnly = true, convert = ToFlag,
                    args = { "MSUF2_CASTBAR_NAME_SHORTEN", { castbar = true, preview = true } }, after = GP.RequestCastPreviewRefresh }
                    --[[schema setter: H4.GlobalCastbars.2]]
            end,
            tip = "Cuts long spell names on every castbar to Max name length and marks the cut with '...'. Reserved space applies only "
                .. "while this is on." },
        { "castbarSpellNameMaxLen", "slider", 30, "Max name length", "MSUF2_CASTBAR_NAME_MAX", range = { 6, 30, 1 },
            after = GP.RequestCastPreviewRefresh, gate = GATES.shorten,
            tip = "Spell names longer than this many characters are cut and end in '...'. Names are also trimmed to fit the free bar "
                .. "width, so narrow bars may show fewer." },
        { "castbarSpellNameReservedSpace", "slider", 8, "Reserved space", "MSUF2_CASTBAR_NAME_RESERVED", range = { 0, 30, 1 },
            after = GP.RequestCastPreviewRefresh, gate = GATES.shorten,
            tip = "Keeps this many extra pixels free next to the spell name, on top of the room kept for the cast time, so long names "
                .. "stay clear of the timer." },
    })
end

local function RegisterFocusKick()
    local focus = GATES.focus
    -- The range of the icon's drags and arrow keys (MSUF_FocusKickIcon.lua SavePlace).
    local limit = MSUF.Gameplay.OFFSET_LIMIT
    AddRows("focus_kick", {
        { "enableFocusKickIcon", "switch", false, "Focus interrupt tracker", "MSUF2_FOCUS_KICK_ENABLE", after = GP.FocusKickToggled,
            dependents = true },
        { "preview", "flowToggle", nil, "Show on-screen preview", nil, classification = "ephemeral", gate = focus,
            get = function() return GP.Provider("MSUF_FocusKick_IsPreviewEnabled")() or false end,
            customSetReason = "Changes preview or editor selection state through its existing owner.",
            set = function(value) GP.Provider("MSUF_FocusKick_SetPreviewEnabled")(value and true or false) end },
        { "focusKickShowCastbar", "flowToggle", false, "Show castbar with Focus Kick icon", "MSUF2_FOCUS_KICK_CASTBAR", gate = focus,
            customSetReason = NORMALIZES,
            write = function()
                return { call = M.SetGeneralValue, keyOnly = true, boolean = true,
                    args = { "MSUF2_FOCUS_KICK_CASTBAR", { applyAll = false, preview = false, notify = false } },
                    afterChanged = GP.FocusKickCastbarChanged } --[[schema setter: H4.GlobalCastbars.4]]
            end },
        { "focusKickIconWidth", "slider", 40, "Width", "MSUF2_FOCUS_KICK_WIDTH", range = { 16, 128, 1 }, after = GP.ApplyFocusKickOptions,
            gate = focus },
        { "focusKickIconHeight", "slider", 40, "Height", "MSUF2_FOCUS_KICK_HEIGHT", range = { 16, 128, 1 }, after = GP.ApplyFocusKickOptions,
            gate = focus },
        -- The size follows the icon height until it is saved.
        { "text", "slider", nil, "Text size", nil, range = { 8, 24, 1 }, settingKey = "general.focusKickTextSize", gate = focus,
            customSetReason = NORMALIZES,
            get = function()
                local saved = tonumber(GP.ReadG("focusKickTextSize", nil))
                if saved then return saved end
                return (tonumber(GP.ReadG("focusKickIconHeight", 40)) or 40) >= 48 and 14 or 12
            end,
            write = function()
                return { call = GP.SetG, keyOnly = true, numberDefault = 12, round = true,
                    args = { "MSUF2_FOCUS_KICK_TEXT", { castbar = true, preview = true } }, after = GP.FocusKickTextChanged }
                    --[[schema setter: H4.GlobalCastbars.5]]
            end },
        { "focusKickIconAnchor", "dropdown", "none", "Anchor", "MSUF2_FOCUS_KICK_ANCHOR",
            values = function() return M.FrameAnchorValues(GP.ReadG("focusKickIconAnchor", "none")) end,
            after = GP.ApplyFocusKickOptions, gate = focus },
        -- Unset reads as 300 (off screen); a write that falls back, and the part reset, use 0.
        { "focusKickIconOffsetX", "slider", 300, "X", "MSUF2_FOCUS_KICK_X", range = { -limit, limit, 1 }, writeDefault = 0,
            after = GP.ApplyFocusKickOptions, gate = focus },
        { "focusKickIconOffsetY", "slider", 0, "Y", "MSUF2_FOCUS_KICK_Y", range = { -limit, limit, 1 },
            after = GP.ApplyFocusKickOptions, gate = focus },
    })
    Specs.AddRow(CONTROL .. "focus.kick.reset.position", function(env)
        local meta = GP.CastbarControlMeta("focus_kick.reset_position", "action")
        return { kind = "button", enabled = focus.enabled, reason = focus.reason,
            spec = function()
                return { id = meta.controlId, kind = "button", labelKey = "Reset Position", scope = env.ctx.key, applyDomain = "castbar",
                    meta = meta, actionKey = meta.actionKey, setting = M.ControlSchema.FromMeta(meta), settingPath = meta.settingKey }
            end,
            action = function()
                GP.SetG("focusKickIconAnchor", "none", "MSUF2_FOCUS_KICK_RESET", { castbar = true, preview = true })
                GP.SetG("focusKickIconOffsetX", 300, "MSUF2_FOCUS_KICK_RESET", { castbar = true, preview = true })
                GP.SetG("focusKickIconOffsetY", 0, "MSUF2_FOCUS_KICK_RESET", { castbar = true, preview = true })
                GP.ApplyFocusKickOptions()
                M.RequestRefresh(env.ctx, "castbars-focus-kick-reset")
            end }
    end)
end

local function RegisterInterruptReady()
    local kick, box = GATES.kick, GATES.kickBox
    -- A kick toggle gates the indicator rows beside it, so a write re-reads them (dependents).
    local toggles = {}
    for _, info in ipairs({ { "target", "Show on Target castbar" }, { "focus", "Show on Focus castbar" },
        { "boss", "Show on Boss castbars" }, { "arena", "Show on Arena castbars" } }) do
        toggles[#toggles + 1] = { KICK_TOGGLES[info[1]], "flowToggle", false, info[2], "MSUF2_KICK_READY_ENABLE", after = GP.ApplyCastbarKickReady,
            dependents = true }
    end
    AddRows("interrupt_ready", toggles)
    AddRows("interrupt_ready", {
        { "kickReadyShowNameplates", "flowToggle", false, "Show on enemy nameplates (MSUF Suite)", "MSUF2_KICK_READY_ENABLE",
            castbar = false, after = GP.ApplyKickReady, dependents = true, gate = GATES.nameplates },
        { "kickReadyStyle", "dropdown", "border", "Indicator style", "MSUF2_KICK_READY_STYLE",
            values = M.ValueTextList("border", "Castbar border", "box", "Color box next to cast", "fill", "Unavailable cast fill"),
            after = GP.ApplyCastbarKickReady, interruptLook = true, dependents = true, gate = kick },
        { "kickReadySize", "slider", 16, "Indicator size", "MSUF2_KICK_READY_SIZE", range = { 8, 32, 1 }, after = GP.RequestCastPreviewRefresh,
            interruptLook = true, gate = GATES.kickSize },
        { "kickReadyAutoSize", "flowToggle", true, "Auto-size to castbar height", "MSUF2_KICK_READY_AUTO", after = GP.ApplyCastbarKickReady,
            interruptLook = true, dependents = true, gate = box },
    })
    AddRows("interrupt_ready.placement", {
        -- Engine and consumers paint the projections directly, including casts that start before a queued apply.
        { "kickReadyTimeMarker", "flowToggle", false, "Show interrupt availability markers", "MSUF2_KICK_TIME_MARKER",
            castbar = false, after = GP.ApplyKickReady, gate = kick },
        { "kickReadyTimeSegment", "flowToggle", false, "Shade cast time after interrupts recover", "MSUF2_KICK_TIME_SEGMENT",
            castbar = false, after = GP.ApplyKickReady, gate = kick },
        { "kickReadyAnchor", "dropdown", "RIGHT", "Anchor", "MSUF2_KICK_READY_ANCHOR", interruptLook = true,
            values = M.ValueTextList("RIGHT", "Right", "LEFT", "Left", "TOP", "Top", "BOTTOM", "Bottom"), gate = box },
        { "kickReadyOffsetX", "slider", 4, "X", "MSUF2_KICK_READY_X", range = { -50, 50, 1 }, interruptLook = true, gate = box },
        { "kickReadyOffsetY", "slider", 0, "Y", "MSUF2_KICK_READY_Y", range = { -50, 50, 1 }, interruptLook = true, gate = box },
    })
end

-- The GCD bar: the client offers the section only where the C-side bar can run (M.CastbarGCDBarSupported).
local function RegisterGCDBar()
    local master, detached = GATES.gcd, GATES.gcdDetached
    AddRows("gcd", {
        { "showGCDBar", "switch", false, "Show GCD bar for instant casts", "MSUF2_CASTBAR_GCD",
            after = function(enabled) GP.Provider("MSUF_SetGCDBarEnabled")(enabled) end, dependents = true,
            presence = true, tip = "Runs a short castbar for the global cooldown whenever an instant spell triggers it.\n\nThe fill and time text are driven "
                .. "natively by the client from the real (haste-scaled) GCD duration - no per-frame addon work while the bar runs. A real "
                .. "cast, channel or empower always takes priority." },
        { "showGCDBarTime", "flowToggle", true, "GCD bar: show time text", "MSUF2_CASTBAR_GCD_TIME", gate = master, dependents = true,
            tip = "Shows the remaining global cooldown in the Player castbar time text while the GCD bar runs." },
        { "showGCDBarSpell", "flowToggle", true, "GCD bar: show spell name + icon", "MSUF2_CASTBAR_GCD_SPELL", gate = master, dependents = true,
            tip = "Writes the instant spell's name on the GCD bar and shows its icon. Off leaves the spell text blank." },
        { "gcdBarDetached", "flowToggle", false, "Place GCD bar separately", "MSUF2_CASTBAR_GCD_DETACHED", after = RefreshGCDLayout,
            dependents = true, gate = master },
        { "gcdBarIdle", "flowToggle", false, "Keep separate GCD background visible", "MSUF2_CASTBAR_GCD_IDLE", after = RefreshGCDLayout,
            gate = detached },
        { "gcdBarCombatOnly", "flowToggle", false, "Separate GCD bar only in combat", "MSUF2_CASTBAR_GCD_COMBAT", after = RefreshGCDLayout,
            gate = detached },
        { "gcdBarWidth", "slider", 180, "Separate GCD bar width", "MSUF2_CASTBAR_GCD_WIDTH", range = { 40, 600, 1 }, after = RefreshGCDLayout,
            gate = detached },
        { "gcdBarHeight", "slider", 12, "Separate GCD bar height", "MSUF2_CASTBAR_GCD_HEIGHT", range = { 4, 50, 1 }, after = RefreshGCDLayout,
            gate = detached },
        { "gcdBarAnchor", "dropdown", "none", "Anchor", "MSUF2_CASTBAR_GCD_ANCHOR",
            values = function() return M.FrameAnchorValues(GP.ReadG("gcdBarAnchor", "none"), "external:msuf.gcd:bar") end,
            after = RefreshGCDLayout, gate = detached },
        { "gcdBarX", "slider", 0, "Separate GCD horizontal position", "MSUF2_CASTBAR_GCD_X", range = { -2000, 2000, 1 },
            after = RefreshGCDLayout, gate = detached },
        { "gcdBarY", "slider", -180, "Separate GCD vertical position", "MSUF2_CASTBAR_GCD_Y", range = { -1500, 1500, 1 },
            after = RefreshGCDLayout, gate = detached },
        { "gcdBarOpacity", "slider", 100, "Separate GCD opacity (%)", "MSUF2_CASTBAR_GCD_ALPHA", range = { 0, 100, 5 },
            after = RefreshGCDLayout, gate = detached },
    })
end

local function HUDPath(role, def) return role.path .. "." .. def.key:lower() end
function Specs.AddHUDTextRows(part, base)
    if not part then return end
    local role = Specs.HUDTexts[base]
    for _, def in ipairs(role.fields) do
        local id = CONTROL .. HUDPath(role, def)
        local kind = def.kind or (def.key == "Color" and "color" or def.key == "FontSize" and "slider" or "dropdown")
        local setting = { key = id, control = id, page = "opt_castbar", section = role.focus and "focus_kick" or "castbar_gcd",
            savedKey = "general." .. base .. def.key, kind = kind, label = def.label, group = "text",
            color = kind == "color", scalarReset = kind ~= "color" }
        part.settings[#part.settings + 1], part.unplaced[#part.unplaced + 1] = setting, setting
        if part.resetCandidates then part.resetCandidates[#part.resetCandidates + 1] = setting end
    end
end
local function RegisterHUDTexts()
    for _, base in ipairs({ "gcdBarSpell", "gcdBarTime", "focusKickText" }) do
        local role = Specs.HUDTexts[base]
        for _, def in ipairs(role.fields) do
            local path = HUDPath(role, def)
            Specs.AddRow(CONTROL .. path, function(env)
                local decl = Specs.HUDTextDeclaration(role, def, env.width)
                decl.row.domain = "castbar"
                decl.row.meta = GP.CastbarControlMeta(path, "setting", { settingKey = "general." .. decl.row[2] })
                if def.key == "Font" then decl.row.meta.reapplySelection = true end
                decl.reason = (role.focus and GATES.focus or GATES.gcdDetached).reason
                decl.outsideFrame = not role.focus
                return decl
            end)
        end
    end
end

-- A write repaints the timer sample of the Player preview (TimerBarPreview).
local function RefreshTimerPreview() M.TimerBarPreview.Refresh() end

-- A timer's Schema row as the page bound it. The page's write also refreshed its hidden page, which the editor does through
-- `dependents`; the timer preview is the part that stays.
local function TimerRow(Bars, id, key, kind, args)
    local path = "timers." .. id .. "." .. key
    local row = { kind, key, Bars.Default(id, key), args, scope = id, domain = "castbarTimers",
        meta = GP.CastbarControlMeta(path, "setting", { settingKey = "general.castbarTimers." .. id .. "." .. key }),
        get = function() return Bars.Get(id, key) end,
        write = { call = Bars.Set, parent = true, after = RefreshTimerPreview } }
    if key == "timeFont" then
        row.meta.reapplySelection = true
    elseif key == "timeOutline" then
        row.get, args[2] = Specs.CastbarOutlineField(row.get, function()
            local flags = Bars.ResolveTextStyle(id)
            return flags:find("SLUG", 1, true)
        end, true)
    elseif key == "timeShadow" then
        row.get = function() return Specs.CastbarShadowChoice(Bars.Get(id, key)) end
        row.write.convert = Specs.CastbarShadowValue
    elseif key == "timeColor" then
        row.get = function()
            local _, _, _, _, r, g, b = Bars.ResolveTextStyle(id)
            return r, g, b
        end
        row.write.convert = function(r, g, b) return { r, g, b } end
    end
    return row
end

local function TimerColorState(id)
    return function()
        return {
            captureState = function() return MSUF.TimerBars.Get(id, "timeColor") end,
            restoreState = function(value)
                MSUF.TimerBars.Set(id, "timeColor", value)
                RefreshTimerPreview()
            end,
        }
    end
end
local TIMER_STYLES = {}
for _, def in ipairs(Specs.CastbarTextStyles) do
    TIMER_STYLES[#TIMER_STYLES + 1] = { "time" .. def.key, def.kind or "dropdown", def.label, style = def.key,
        values = function() return Specs.CastbarTextChoices(def.key, true) end,
        dependents = def.key == "Rendering" or def.key == "Shadow", metric = def.metric }
end
TIMER_STYLES[#TIMER_STYLES + 1] = { "timeColor", "color", "Cast time color" }
function Specs.AddTimerTextRows(part)
    for _, id in ipairs(MSUF.TimerBars.Order) do
        for _, field in ipairs(TIMER_STYLES) do
            local key, kind = field[1], field[2]
            local control = CONTROL .. M.NormalizeControlPath("timers." .. id .. "." .. key)
            part.settings[#part.settings + 1] = { key = control, control = control, page = "opt_castbar", section = "timers",
                savedKey = "general.castbarTimers." .. id .. "." .. key, group = "text", label = field[3],
                kind = kind, color = kind == "color", scalarReset = kind ~= "color" }
        end
    end
end

-- One tab of the "Other timer bars" section per timer; this list names each field once for every timer.
-- on: the field that has to be on, named: the field that has to name a place.
local function TimerFields(Preview, id)
    local fields = {
        { "enabled", "switch", "Enable" },
        { "hideBlizzard", "flowToggle", "Hide Blizzard timer bar" },
        { "ownSize", "flowToggle", "Use own timer bar size", dependents = true },
        { "lowWarning", "flowToggle", "Low timer warning", dependents = true },
        { "warningPercent", "slider", "Warning threshold (%)", range = { 1, 100, 1 }, on = "lowWarning" },
        { "width", "slider", "Width", range = { 40, 1200, 1 }, on = "ownSize" },
        { "height", "slider", "Height", range = { 4, 100, 1 }, on = "ownSize" },
        { "anchor", "dropdown", "Anchor", values = function() return M.FrameAnchorValues(MSUF.TimerBars.Get(id, "anchor")) end },
        { "x", "slider", "X", range = { -2000, 2000, 1 } },
        { "y", "slider", "Y", range = { -1200, 1200, 1 } },
        { "texture", "dropdown", "Timer bar texture", values = TextureItems("Same as castbar texture") },
        { "backgroundTexture", "dropdown", "Timer background texture", values = TextureItems("Same as castbar background texture") },
        { "timeFont", "dropdown", "Timer time text font", values = Preview.TimeFontItems, dependents = true },
        { "timeFormat", "dropdown", "Timer time format", values = Preview.TIME_FORMATS },
        { "labelPosition", "dropdown", "Timer label position", values = Preview.TEXT_POSITIONS, dependents = true },
        { "timePosition", "dropdown", "Timer time position", values = Preview.TEXT_POSITIONS, dependents = true },
        { "labelSize", "slider", "Timer label size", range = { 0, 48, 1 } },
        { "timeSize", "slider", "Timer time size", range = { 0, 48, 1 } },
        { "labelX", "slider", "Timer label X", range = { -300, 300, 1 }, named = "labelPosition" },
        { "timeX", "slider", "Timer time X", range = { -300, 300, 1 }, named = "timePosition" },
        { "labelY", "slider", "Timer label Y", range = { -300, 300, 1 }, named = "labelPosition" },
        { "timeY", "slider", "Timer time Y", range = { -300, 300, 1 }, named = "timePosition" },
        { "showUnderNumbers", "flowToggle", "Keep bar during countdown numbers", counts = true },
    }
    for _, field in ipairs(TIMER_STYLES) do fields[#fields + 1] = field end
    return fields
end

local function TimerGate(Bars, id, field)
    local on, named = field.on, field.named
    if field.metric then
        return function()
            local _, shadow = Bars.ResolveTextStyle(id)
            return shadow
        end
    end
    if on then return function() return Bars.Get(id, on) end end
    if named then return function() return Bars.Get(id, named) ~= "" end end
end
local TIMER_ON_LABELS = { lowWarning = "Low timer warning", ownSize = "Use own timer bar size" }
local TIMER_NAMED_LABELS = { labelPosition = "Timer label position", timePosition = "Timer time position" }
local function TimerReason(field, enabled)
    if not enabled then return nil end
    local onLabel = field.on and TIMER_ON_LABELS[field.on]
    if onLabel then return W.TurnOnReason(onLabel, enabled) end
    local namedLabel = field.named and TIMER_NAMED_LABELS[field.named]
    if namedLabel then return W.SetValueReason(namedLabel, "Not Use castbar position", enabled) end
end

local function RegisterTimers()
    local Bars, Preview = MSUF.TimerBars, M.TimerBarPreview
    for _, id in ipairs(Bars.Order) do
        -- The first local edit copies the linked style in FontLayers.Begin.
        -- All six controls share these writes, but keep their own search keys.
        local prefix = "general.castbarTimers." .. id .. ".time"
        local paths = { prefix .. "Own" }
        for _, name in ipairs(MSUF.FontLayers.fields) do paths[#paths + 1] = prefix .. name end
        local textWrites = M.ControlSchema.Family(paths)
        for _, field in ipairs(TimerFields(Preview, id)) do
            if not field.counts or Bars.States[id].numbersAt then
                local key, kind = field[1], field[2]
                local enabled = TimerGate(Bars, id, field)
                local reason = TimerReason(field, enabled)
                -- The timers run without the Player frame (MSUF_TimerBars reads no frame switch): their rows stay live while it is off.
                Specs.AddRow(CONTROL .. M.NormalizeControlPath("timers." .. id .. "." .. key), function()
                    local decl = { kind = KIND[kind], row = TimerRow(Bars, id, key, kind, RowArgs(kind, field[3], field)),
                        switch = kind == "switch" or nil, dependents = field.dependents, enabled = enabled, reason = reason,
                        state = kind == "color" and TimerColorState(id) or nil, outsideFrame = true }
                    if field.style or key == "timeFont" then decl.row.writeTargets = textWrites end
                    if not field.style then return decl end
                    return Specs.BindTextChoice(decl, field.style, function() return Bars.ResolveTextStyle(id) end,
                        function(mode) return Bars.Store(id, "timeRendering", mode) end)
                end)
            end
        end
    end
end

Specs.Late(function()
    GP = M.GlobalPage
    GATES = BuildGates()
    RegisterGeneral()
    RegisterTextures()
    RegisterFocusKick()
    RegisterInterruptReady()
    RegisterGCDBar()
    RegisterHUDTexts()
    RegisterTimers()
end, { rows = { "menu2.opt.castbar" }, presence = { "menu2.opt.castbar" } })
