-- Optional Menu/Edit Mode chrome provider. Never touches unit frames or DB colors.
local _, MSUF = ...
local Skin = {}
MSUF.MenuSkin = Skin
local api, client, active
local events
local loginReached = false
local appearance = {}
local appearanceGen = 0
local tokenColors = {}
local records = setmetatable({}, { __mode = "k" })
local windowGrips = setmetatable({}, { __mode = "k" })
-- Window buckets track membership only. A pooled label can switch palettes even while its window is hidden.
local texts = setmetatable({}, { __mode = "k" })
local palettes = setmetatable({}, { __mode = "k" })
local groups = setmetatable({}, { __mode = "k" })
local deferred = {
    buckets = setmetatable({}, { __mode = "k" }),
    pendingRecords = setmetatable({}, { __mode = "k" }),
    pendingTexts = setmetatable({}, { __mode = "k" }),
    looseRecords = setmetatable({}, { __mode = "k" }),
    looseTexts = setmetatable({}, { __mode = "k" }),
}
local FlushBucket
local function FindRootWindow(obj)
    if type(obj) ~= "table" or not obj.GetParent then return nil end
    local uiParent = UIParent
    local cur = obj
    for _ = 1, 32 do
        local parent = cur.GetParent and cur:GetParent()
        if not parent or parent == uiParent then
            if cur ~= uiParent and cur.HookScript and cur.IsVisible then return cur end
            return nil
        end
        cur = parent
    end
    return nil
end
local function OnBucketRootShow(root)
    local bucket = deferred.buckets[root]
    if bucket and (bucket.textsDirty or bucket.recordsDirty) then FlushBucket(bucket) end
end
local function EnsureBucket(root)
    local bucket = deferred.buckets[root]
    if bucket then return bucket end
    bucket = {
        texts = setmetatable({}, { __mode = "k" }),
        records = setmetatable({}, { __mode = "k" }),
        textsDirty = false,
        recordsDirty = false,
    }
    deferred.buckets[root] = bucket
    root:HookScript("OnShow", OnBucketRootShow)
    return bucket
end
local function AssignPending()
    for fs in pairs(deferred.pendingTexts) do
        deferred.pendingTexts[fs] = nil
        local root = FindRootWindow(fs)
        if root then
            EnsureBucket(root).texts[fs] = true
        else
            deferred.looseTexts[fs] = true
        end
    end
    for target, record in pairs(deferred.pendingRecords) do
        deferred.pendingRecords[target] = nil
        local root = FindRootWindow(target)
        if root then
            EnsureBucket(root).records[target] = record
        else
            deferred.looseRecords[target] = record
        end
    end
end
local unpack = unpack
local tokens = {
    bg = "background", popup = "popup", panel = "surface", panelNav = "ink", panel2 = "raised",
    card = "card", header = "surface", border = "border", borderSoft = "borderSoft", cardBorder = "borderSoft",
    coreShadow = "background", coreInk = "ink", coreSurface = "surface", coreRaised = "raised", coreRim = "rim",
    coreBlue = "blue", coreGlow = "accent", coreHot = "accentBright", accent = "accent", accent2 = "accentAlt",
    text = "text", title = "title", muted = "muted", searchPlaceholder = "muted", dim = "dim", disabled = "disabled",
    checkActive = "active", checkActiveEdge = "checkmark", checkInactive = "input", checkInactiveEdge = "buttonBorder",
    pillBase = "buttonFill", pillBaseSolid = "buttonFill", pillHover = "hover", pillActive = "active",
    pillEdge = "buttonBorder", pillEdgeButton = "buttonBorder", pillEdgeHover = "accentBright", pillEdgeActive = "accent",
    pillText = "text", pillTextActive = "title", navPillBase = "ink", navPillBaseSolid = "background",
    navPillHover = "hover", navPillActive = "active", navPillEdge = "borderSoft", navPillEdgeHover = "accentBright",
    navPillEdgeActive = "accent", navText = "text", navTextActive = "title", navHeaderText = "muted",
    navHeaderHover = "accentBright", navArrowOpen = "accent", navArrowClosed = "muted",
    glassShell = "background", glassRail = "ink", glassHost = "surface", glassStatus = "surface", glassPopup = "popup",
    -- danger/ok/warning and arbitrary preview colors deliberately retain MSUF semantics.
}
local surfaceKeys = {
    "_msuf2AtlasDecoration",
    "_msuf2Bg", "_msufUIGradient", "_msuf2MaterialGradient", "_msuf2PanelAsset", "_msuf2PanelAssetDepth",
    "_msuf2GlassTint", "_msuf2GlassWash", "_msuf2GlassDepth", "_msuf2GlassGrain", "_msuf2GlassOuterGlow",
    "_msuf2GlassTopGlow", "_msuf2GlassTopLine", "_msuf2GlassBottomLine", "_msuf2GlassLeftLine", "_msuf2GlassRightLine",
    "_msuf2PlasticTop", "_msuf2PlasticBottom", "_msuf2PlasticLip", "_msuf2EditBg", "_msuf2EditEdges",
    "_msuf2RoundedEditFill", "_msuf2RoundedEditEdge",
}
local buttonKeys = { "_msuf2Fill", "_msuf2Edge", "_msufUIFill", "_msufUIEdge", "_msuf2NavPillArt",
    "_msuf2CloseFill", "_msuf2CloseEdge", "_msuf2CloseLineA", "_msuf2CloseLineB", "_msuf2CloseFallback",
    "_msufUICloseLabel",
    "_msuf2ControlFill", "_msuf2ControlEdge", "_msuf2ControlIcon", "_msuf2ControlIconShadow" }
local partKeys = { "TL", "T", "TR", "L", "C", "M", "R", "BL", "B", "BR", "texture", "hoverWash", "glow", "sheen",
    "top", "bottom", "left", "right", "fill", "edge", "leftGlint", "rightGlint", "cornerGlow" }

-- Callers pass a present part; children past depth 3 are never visited.
local function HidePart(part, hidden, depth)
    if part.Hide and part.IsShown then
        if hidden[part] == nil then hidden[part] = part:IsShown() end
        part:Hide()
    elseif type(part) == "table" then
        if part._neonPulse and part._neonPulse.Stop then part._neonPulse:Stop() end
        if part._neonPulse2 and part._neonPulse2.Stop then part._neonPulse2:Stop() end
        if depth >= 3 then return end
        for i = 1, #partKeys do
            local child = part[partKeys[i]]
            if child then HidePart(child, hidden, depth + 1) end
        end
        for i = 1, #part do
            local child = part[i]
            if child then HidePart(child, hidden, depth + 1) end
        end
    end
end
local function RestoreHidden(hidden)
    if not hidden then return end
    for region, shown in pairs(hidden) do
        if shown and not region:IsShown() then region:Show() end
        hidden[region] = nil
    end
end
local function Suppress(target, record, keys)
    -- Late artwork cache: docs/MENU_SKIN_BRIDGE.md.
    if record.suppressed and record.roundedFill == target._msuf2RoundedEditFill
        and record.roundedEdge == target._msuf2RoundedEditEdge then return end
    local hidden = record.hidden
    for i = 1, #keys do
        local part = target[keys[i]]
        if part then
            if not hidden then
                hidden = {}
                record.hidden = hidden
            end
            HidePart(part, hidden, 0)
        end
    end
    if target.GetBackdropColor and target.SetBackdropColor then
        record.bg = record.bg or { target:GetBackdropColor() }
        record.edge = record.edge or (target.GetBackdropBorderColor and { target:GetBackdropBorderColor() } or nil)
        target:SetBackdropColor(0, 0, 0, 0)
        if target.SetBackdropBorderColor then target:SetBackdropBorderColor(0, 0, 0, 0) end
    end
    record.roundedFill, record.roundedEdge = target._msuf2RoundedEditFill, target._msuf2RoundedEditEdge
    record.suppressed = true
end
local function Restore(target, record)
    RestoreHidden(record.hidden)
    if record.bg and record.bg[1] and target.SetBackdropColor then target:SetBackdropColor(unpack(record.bg)) end
    if record.edge and record.edge[1] and target.SetBackdropBorderColor then target:SetBackdropBorderColor(unpack(record.edge)) end
    record.bg, record.edge, record.suppressed, record.skinned = nil, nil, nil, nil
    record.focused, record.roundedFill, record.roundedEdge = nil, nil, nil
    record.textToken, record.textGen, record.textLabel = nil, nil, nil
    -- Reset native painter caches.
    target._msuf2BackdropInfoApplied, target._msuf2BackdropR, target._msuf2BackdropBorderR = nil, nil, nil
    target._msuf2GlassApplied, target._msuf2SliderVisualReady = nil, nil
end
local function Record(target, kind, paint, a, b, rank)
    if not api or not target then return nil end
    local record = records[target]
    if not record then
        record = { kind = kind }
        records[target] = record
        deferred.pendingRecords[target] = record
    end
    if record.kind ~= kind then return nil end
    if (rank or 0) >= (record.rank or 0) then
        if (rank or 0) > (record.rank or 0) then record.suppressed = nil end
        record.paint, record.a, record.b, record.rank = paint, a, b, rank
    end
    return record
end
local function Role(role)
    if type(role) == "table" then role = role.glass end
    if role == "shell" or role == "popup" or role == "card" or role == "input" or role == "status" then return role end
    if role == "rail" then return "navigation" end
    return "panel"
end

local surfaceSpecs = {}
-- A list's text is drawn by its scroll child, outside the provider's artwork.
-- Keep the popup palette without sliding or fading the fill behind those rows.
local dropdownSpec = { role = "popup", ownedArt = true, motion = false, paletteMotion = false }
local buttonSpecs = {}

local function GetCachedColor(token)
    local c = tokenColors[token]
    if not c then
        local r, g, b, a = api:GetColor(token)
        c = { r, g, b, a }
        tokenColors[token] = c
    end
    return c[1], c[2], c[3], c[4]
end

-- A label on an active or primary fill reads on both ends of the fill as the skin draws it: the "active" token, and with
-- the appearance's gradient on, the way toward "blue" by its strength; each at the control opacity over the background.
-- The first of the light tokens, then white or black, that clears 4.5:1 against both; else the best of them.
local function Linear(c) if c <= 0.03928 then return c / 12.92 end return ((c + 0.055) / 1.055) ^ 2.4 end
local function Luminance(r, g, b) return 0.2126 * Linear(r) + 0.7152 * Linear(g) + 0.0722 * Linear(b) end
local ON_FILL = { "title", "text", { 1, 1, 1, 1 }, { 0, 0, 0, 1 } }
local onFill, onFillGen = {}, nil
local function FillLuminance(r, g, b, a)
    local br, bg, bb = GetCachedColor("background")
    a = math.max(0, math.min(1, (a or 1) * (tonumber(appearance.controlOpacity) or 1)))
    return Luminance(r * a + br * (1 - a), g * a + bg * (1 - a), b * a + bb * (1 - a))
end
local function FillEnds()
    local r, g, b, a = GetCachedColor("active")
    if appearance.gradient ~= true then
        local l = FillLuminance(r, g, b, a)
        return l, l
    end
    local s = tonumber(appearance.gradientStrength) or 1
    local tr, tg, tb, ta = GetCachedColor("blue")
    a, ta = a or 1, ta or 1
    return FillLuminance(r, g, b, a), FillLuminance(r + (tr - r) * s, g + (tg - g) * s, b + (tb - b) * s, a + (ta - a) * s)
end
local function OnFillColor()
    if onFillGen == appearanceGen then return onFill end
    onFillGen = appearanceGen
    local fillA, fillB = FillEnds()
    local best = -1
    for i = 1, #ON_FILL do
        local c = ON_FILL[i]
        local r, g, b, a
        if type(c) == "string" then r, g, b, a = GetCachedColor(c) else r, g, b, a = c[1], c[2], c[3], c[4] end
        local l = Luminance(r, g, b)
        local ratio = math.min((math.max(l, fillA) + 0.05) / (math.min(l, fillA) + 0.05),
            (math.max(l, fillB) + 0.05) / (math.min(l, fillB) + 0.05))
        if ratio > best then best, onFill[1], onFill[2], onFill[3], onFill[4] = ratio, r, g, b, a or 1 end
        if ratio >= 4.5 then break end
    end
    return onFill
end

function Skin.Surface(target, role, paint, a, b, rank)
    local record = Record(target, "surface", paint, a, b, rank)
    if not record or not active then return false end
    if record.skinned and (rank or 0) < (record.rank or 0) then return true end
    role = Role(role)
    if not record.skinned or record.role ~= role then
        local spec = role == "popup" and target._msuf2DropdownList and dropdownSpec or surfaceSpecs[role]
        if not spec then
            local wantMotion = role == "shell" or role == "popup" or role == "input"
            spec = { role = role, activeRole = role == "input" and "navigationActive" or nil,
                paletteMotion = true, ownedArt = true, motion = wantMotion or nil }
            surfaceSpecs[role] = spec
        end
        local ok, reason = client:SkinFrame(target, spec)
        if not ok or reason ~= "applied" then return false end
        record.skinned, record.role = true, role
    end
    Suppress(target, record, surfaceKeys)
    if role == "input" then
        local focused = target.HasFocus and target:HasFocus() == true or false
        if record.focused ~= focused then
            client:SetActive(target, focused)
            record.focused = focused
            -- A focused field takes the active fill: its typed text follows the label rule of active controls. A field that
            -- paints its own text color (_msuf2OwnTextColor) keeps it.
            if target.SetTextColor and not target._msuf2OwnTextColor then
                if focused then target:SetTextColor(unpack(OnFillColor())) else target:SetTextColor(GetCachedColor("text")) end
            end
        end
    end
    return true
end

function Skin.Button(button, selected, hover, paint)
    local record = Record(button, "button", paint, selected, hover)
    if not record or not active then return false end
    local nav = button._msuf2NavItem == true
    local tab = button._msuf2SegmentChoice == true and not nav
        and (not button._msuf2MotionSurface or button._msuf2SelectionSurface == true)
    local enabled = not button.IsEnabled or button:IsEnabled()
    local surfaceSelected = selected == true and (not tab or enabled) and not button._msuf2SelectionMotion
    local role = (button._msuf2Danger or button._msufUIDanger) and "buttonDanger"
        or (button._msuf2Success or button._msufUISuccess) and "buttonSuccess"
        or (button._msuf2Primary or button._msufUIPrimary) and "buttonPrimary"
        or nav and "navigation" or "button"
    if not record.skinned or record.role ~= role or record.nav ~= nav or record.tab ~= tab then
        -- Native button ownership: docs/MENU_SKIN_BRIDGE.md.
        local ownedArt = button._msuf2RawSetScript ~= nil
        local byRole = buttonSpecs[role]
        if not byRole then
            byRole = {}
            buttonSpecs[role] = byRole
        end
        local mask = (nav and 1 or 0) + (tab and 2 or 0) + (surfaceSelected and 4 or 0) + (ownedArt and 8 or 0)
        local spec = byRole[mask]
        if not spec then
            spec = {
                role = role,
                activeRole = nav and "button" or role == "button" and "buttonPrimary" or role,
                useControlShape = true, active = surfaceSelected, listItem = nav, paletteMotion = true,
                selectionEdge = tab, ownedArt = ownedArt,
            }
            byRole[mask] = spec
        end
        local ok, reason = client:SkinButton(button, spec)
        if not ok or reason ~= "applied" then return false end
        record.skinned, record.role, record.nav, record.tab, record.selected = true, role, nav, tab, surfaceSelected
    elseif record.selected ~= surfaceSelected then
        client:SetActive(button, surfaceSelected)
        record.selected = surfaceSelected
    end
    Suppress(button, record, buttonKeys)
    local label = button._msuf2Label or button._label
    if label and label.SetTextColor then
        -- A selected tab's label sits on the active fill even when a sliding selection surface draws that fill.
        local onActive = enabled and not nav and (selected == true or role == "buttonPrimary")
        local token = not enabled and "disabled" or role == "buttonDanger" and "danger"
            or role == "buttonSuccess" and "success" or onActive and "onFill" or "text"
        if enabled and button._msuf2LabelColor then
            record.textToken = nil
        elseif record.textToken ~= token or record.textGen ~= appearanceGen or record.textLabel ~= label then
            record.textToken, record.textGen, record.textLabel = token, appearanceGen, label
            if token == "onFill" then label:SetTextColor(unpack(OnFillColor())) else label:SetTextColor(GetCachedColor(token)) end
        end
    end
    return true
end

function Skin.WindowAction(button, kind, paint, hover, down)
    local record = Record(button, "action", paint, hover, down)
    if not record or not active or appearance.windowActionStyle == "native" then return false end
    if kind == "restore" then kind = "minimize" end
    if not record.skinned or record.action ~= kind then
        local ok, reason = client:SkinWindowAction(button, kind)
        if not ok or reason ~= "applied" then return false end
        record.skinned, record.action = true, kind
    end
    Suppress(button, record, buttonKeys)
    local group = button._msuf2ControlGroup
    if group then
        local hidden = groups[group]
        if not hidden then
            hidden = {}
            groups[group] = hidden
        end
        if group._msuf2ControlGroupBase then HidePart(group._msuf2ControlGroupBase, hidden, 0) end
        if group._msuf2ControlGroupHover then HidePart(group._msuf2ControlGroupHover, hidden, 0) end
    end
    return true
end

function Skin.TrackPaint(target, paint, a, b)
    Record(target, "native", paint, a, b)
end
function Skin.TrackWindowGrip(button)
    windowGrips[button] = true
    MSUF.SuiteLink.BindWindowGrip(button)
end

local function BindWindowGrips()
    for button in pairs(windowGrips) do MSUF.SuiteLink.BindWindowGrip(button) end
end

function Skin.TrackText(fs, color)
    if not api or not fs then return end
    if palettes[color] then
        if texts[fs] == nil then deferred.pendingTexts[fs] = true end
        texts[fs] = color
    elseif texts[fs] then
        texts[fs] = false -- Keep the window assignment while the caller owns the color.
    end
end
local function PaintTexts(labels)
    for fs in pairs(labels) do
        local color = texts[fs]
        if color and fs.SetTextColor then fs:SetTextColor(unpack(color)) end
    end
end
local function PaintPalette(color, entry)
    if active then
        local r, g, b, a = api:GetColor(entry.token)
        if entry.token == "disabled" then
            local gray = r * 0.2126 + g * 0.7152 + b * 0.0722
            r, g, b = gray, gray, gray
        end
        color[1], color[2], color[3], color[4] = r, g, b, a
    else
        for i = 1, 4 do color[i] = entry[i] end
    end
end
function Skin.BindColors(colors)
    if not api or type(colors) ~= "table" then return end
    for key, token in pairs(tokens) do
        local color = colors[key]
        if type(color) == "table" and not palettes[color] then
            local entry = { color[1], color[2], color[3], color[4], token = token }
            palettes[color] = entry
            PaintPalette(color, entry)
        end
    end
end
function Skin.IsAvailable() return api ~= nil and api:IsEnabled() end
function Skin.IsActive() return active == true end
function Skin.GetAppearanceGen() return appearanceGen end
function Skin.MotionReduced()
    return active == true and (appearance.menuAnimations == false or appearance.reduceMotion == true)
end
function Skin.ScrollMotionReduced()
    return active == true and (appearance.smoothScrolling == false or appearance.reduceMotion == true)
end
function Skin.Owns(target) return active == true and records[target] and records[target].skinned == true end

local function Repaint(target, record)
    record.paint(target, record.a, record.b)
end
local function RepaintOnShow(target)
    local record = records[target]
    if not (record and record.stale and record.paint) then return end
    record.stale = nil
    Repaint(target, record)
end
--- A hidden target repaints when it next shows, so an appearance change while
--- the menu and Edit Mode are closed runs no painter.
local function RepaintWhenShown(target, record)
    if not (target.HookScript and target.IsVisible) or target:IsVisible() then
        record.stale = nil
        return Repaint(target, record)
    end
    record.stale = true
    if record.showHooked then return end
    record.showHooked = true
    target:HookScript("OnShow", RepaintOnShow)
end

local function FlushRecordTable(list, skipSkinnedSurfaces)
    for target, record in pairs(list) do
        target._msuf2SliderVisualReady = nil
        if record.paint and not (skipSkinnedSurfaces and record.kind == "surface" and record.skinned) then
            RepaintWhenShown(target, record)
        end
    end
end
FlushBucket = function(bucket)
    if bucket.textsDirty then
        bucket.textsDirty = false
        PaintTexts(bucket.texts)
    end
    if not bucket.recordsDirty then return end
    if InCombatLockdown and InCombatLockdown() then
        Skin.pending = true
        if events then events:RegisterEvent("PLAYER_REGEN_ENABLED") end
        return
    end
    bucket.recordsDirty = false
    FlushRecordTable(bucket.records, active)
end

function Skin.Refresh(_, domain, key)
    if not api then return end
    if domain and domain ~= "ready" and domain ~= "profile" and domain ~= "color" and domain ~= "theme"
        and domain ~= "appearance" and domain ~= "geometry" and domain ~= "windowAction" and domain ~= "motion"
        and not (domain == "adapter" and key == "master") then return end
    if InCombatLockdown and InCombatLockdown() then
        Skin.pending = true
        if events then events:RegisterEvent("PLAYER_REGEN_ENABLED") end
        return
    end
    local wasActive = active
    local general = MSUF_DB and MSUF_DB.general
    -- Automatic ownership must not replace a saved custom palette. An explicit skin choice still wins.
    active = api:IsEnabled() and not (general and (general.mapkoSkinMenus == false
        or general.mapkoSkinMenus == nil and general.menuAccent == "custom"))
    appearance = api:GetAppearanceSnapshot()
    appearanceGen = appearanceGen + 1
    for k in pairs(tokenColors) do tokenColors[k] = nil end
    if Skin.MotionReduced() then
        local menu = MSUF.MSUF2
        if menu and menu.Theme then menu.Theme.StopAllMenuAnimations() end
    end
    for color, entry in pairs(palettes) do PaintPalette(color, entry) end
    local needsRelease = not active or appearance.windowActionStyle == "native"
    if active and wasActive and not needsRelease then
        AssignPending()
        for fs in pairs(deferred.looseTexts) do
            local root, color = FindRootWindow(fs), texts[fs]
            if root then
                deferred.looseTexts[fs] = nil
                EnsureBucket(root).texts[fs] = true
            elseif color and fs.SetTextColor then
                fs:SetTextColor(unpack(color))
            end
        end
        for target, record in pairs(deferred.looseRecords) do
            local root = FindRootWindow(target)
            if root then
                deferred.looseRecords[target] = nil
                EnsureBucket(root).records[target] = record
            else
                target._msuf2SliderVisualReady = nil
                if record.paint and not (record.kind == "surface" and record.skinned) then
                    RepaintWhenShown(target, record)
                end
            end
        end
        for root, bucket in pairs(deferred.buckets) do
            bucket.textsDirty, bucket.recordsDirty = true, true
            if root:IsVisible() then FlushBucket(bucket) end
        end
        Skin.pending = nil
        if events then events:UnregisterEvent("PLAYER_REGEN_ENABLED") end
        return
    end
    for _, bucket in pairs(deferred.buckets) do
        bucket.textsDirty, bucket.recordsDirty = false, false
    end
    -- Release before repaint.
    if not active then client:ReleaseAll() end
    if needsRelease then
        for _, hidden in pairs(groups) do RestoreHidden(hidden) end
        for target, record in pairs(records) do
            if not active or (record.kind == "action" and appearance.windowActionStyle == "native") then
                if active and record.skinned then client:Release(target) end
                Restore(target, record)
            end
        end
    end
    PaintTexts(texts)
    FlushRecordTable(records, active and wasActive)
    Skin.pending = nil
    if events then events:UnregisterEvent("PLAYER_REGEN_ENABLED") end
end

-- Connect after login; refresh on profile binds.
local function Connect()
    if not loginReached or api then return end
    local provider = MapkoSkin
    if provider and provider.migrationOnly then return end
    local candidate = provider and provider.GetAPI and provider.GetAPI(2, 1)
    if not candidate or type(hooksecurefunc) ~= "function" then return end
    local registered = candidate:RegisterAddon("MidnightSimpleUnitFrames", { integrationVersion = 1 })
    if not registered then return end
    api, client = candidate, registered
    hooksecurefunc(api, "OnAppearanceChanged", Skin.Refresh)
    Skin.Refresh()
    Skin.BindColors(MSUF.UI and MSUF.UI.colors)
end
events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_LOGIN" then
        loginReached = true
        BindWindowGrips()
        events:UnregisterEvent(event)
        Connect()
        if api then events:UnregisterEvent("ADDON_LOADED") end
    elseif event == "ADDON_LOADED" and name == "MSUF_Suite" then
        BindWindowGrips()
    elseif event == "ADDON_LOADED" and (name == "MapkoSkin" or name == "MSUF_Suite_Skin") then
        Connect()
        if api then events:UnregisterEvent("ADDON_LOADED") end
    elseif event == "PLAYER_REGEN_ENABLED" and Skin.pending then Skin.Refresh() end
end)
