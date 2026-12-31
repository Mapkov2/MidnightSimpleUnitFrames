local _, MSUF = ...
local M = MSUF.MSUF2
local H = M.PreviewHelpers
local FILE = "Shell/Menu2/MSUF_Menu2_Preview_Scenes.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)

-- A gesture owns only its temporary contrast and guides. It never writes layer flags,
-- changes hit testing or asks the runtime to paint a different sample.
local Smart = {}
H.SmartPreview = Smart
-- Engine samples can inherit a restricted Alpha aspect. Only plain
-- readbacks are usable for comparisons, scaling and later restoration.
local IsSecret = issecretvalue
local function ReadAlpha(region)
    local alpha = region:GetAlpha()
    if not IsSecret(alpha) then return alpha end
end
H.ReadPreviewAlpha = ReadAlpha

-- Only for temporary masks on our own samples. A newer readable paint wins.
-- When readback is restricted, undo our mask with its original plain value.
local function ReleaseAlpha(region, original, applied)
    local current = ReadAlpha(region)
    if not current or current == applied then region:SetAlpha(original) end
end
H.ReleasePreviewAlpha = ReleaseAlpha
local families = { buff = "aura", debuff = "aura", external = "aura", auras = "aura", auraText = "aura",
    si = "aura", trackedBuff = "aura", dispelSymbol = "aura", nameText = "text", hpText = "text", powerText = "text" }
local context = { text = true, power = true, portrait = true, health = true, border = true }
local always = { status_roleIcon = true, status_leaderIcon = true, status_assistIcon = true, leader = true, assist = true }
local function Family(handle)
    local key = handle._previewLayerKey
    return families[key] or key
end

-- Transient effects remain visible collision targets. They must not pull a
-- label away from the position chosen by the user.
function Smart.Text(handle)
    return Family(handle) == "text"
end

function Smart.Enabled(owner)
    -- Only standalone previews have a layer switch. Editors always use smart alignment.
    if owner and owner._msuf2SmartEditor then return true end
    return M.GetPersistentMenuStateTable("smartPreview").off ~= true
end
function Smart.Pin(box, layer, on)
    local owner = box._handles and not box._msuf2SmartEditor and M or box
    owner._smartPins = owner._smartPins or {}
    owner._smartPins[layer] = on or nil
end

-- Examples can cover the value being positioned. Keep them selectable. Restore only opacity we still own.
local SAMPLE_TEXT = { "statusText", "statusGhostText", "statusAFKText", "statusDNDText", "statusConsumptionText" }
local function FocusSample(box, sample, selected, x, y)
    if not sample then return end
    local shown = x and y and sample:IsShown()
    if x and y and not IsSecret(shown) and shown then
        local sx, sy = sample:GetCenter()
        local k = sample:GetEffectiveScale() / selected:GetEffectiveScale()
        if sx and sy and math.abs(x - sx * k) * 2 < selected:GetWidth() + sample:GetWidth() * k
            and math.abs(y - sy * k) * 2 < selected:GetHeight() + sample:GetHeight() * k then
            local alpha = ReadAlpha(sample)
            if alpha and alpha > 0.15 then
                sample._msuf2SampleAlpha = alpha
                sample:SetAlpha(0.12)
                sample._msuf2DimAlpha = ReadAlpha(sample) or 0.12
            end
            box._msuf2DimmedSamples = true
            return
        end
    end
    if sample._msuf2SampleAlpha then
        ReleaseAlpha(sample, sample._msuf2SampleAlpha, sample._msuf2DimAlpha)
        sample._msuf2SampleAlpha, sample._msuf2DimAlpha = nil, nil
    end
end
function Smart.FocusSamples(box, selected)
    local family = selected and Family(selected)
    local active = selected and (box._msuf2SmartEditor and (selected._cfgStatus or selected._cfgText or family == "status" or family == "text")
        or selected._previewLayerKey == "hpText" or selected._previewLayerKey == "powerText")
    if box._smartPreview and box._smartPreview.active then active = false end
    if not active and not box._msuf2DimmedSamples then return end
    box._msuf2DimmedSamples = nil
    local x, y
    if active then x, y = selected:GetCenter() end
    local mock = box.mock
    if mock and mock.icons then
        for i = 1, #SAMPLE_TEXT do
            local key = SAMPLE_TEXT[i]
            FocusSample(box, mock.icons[key], selected, selected and selected._key ~= key and x, y)
        end
    end
    local frame = mock and mock._body or box._mock and box._mock._cell
    local auras = frame and frame._msufGFFrameAuraPreviews
    for i = 1, auras and #auras or 0 do FocusSample(box, auras[i], selected, x, y) end
end

-- Group icons live on their handles. Unit handles sit above separate painted regions.
local function FrameTarget(box, handle, active)
    local layer, family = handle._previewLayerKey, Family(handle)
    local region = handle
    local pins = box._smartPreview.pins
    if box._unitScene then
        local mock = box.mock
        if handle._fields and handle._fields.texLayer then
            -- A decorative backdrop is allowed to overlap its contents.
            -- Leave it fully visible when editing textures or pinning that layer.
            if pins and pins[layer] or active._fields and active._fields.texLayer then return end
            return mock.texLayers and mock.texLayers[handle._fields.textureIndex], .22, true
        end
        region = handle._msufAuraDragVisual or mock.icons and mock.icons[handle._key]
        if not region and handle == box.handleCastbar then region = mock.cast end
        if not region and handle == box.handleClassPower then region = mock.classPower end
    end
    if context[family] or always[handle._key] or pins and pins[layer] then return region, 1 end
    if family == "status" and box._msuf2PickedDrag == active then
        -- Competing symbols under the explicit choice stay quiet until we
        -- leave their bounds. Re-entering them is a new collision.
        return region, .18, false, true
    end
    if family and family == Family(active) then return region, 1 end
    if family == "status" then return region, .14 end
    if family == "aura" then return region, .33 end
    if family == "castbar" or family == "classPower" then return region, .55 end
    return region, 1
end

-- One pooled outline per simultaneous collision, independent of the snap preference.
local function Edge(frame, first, last, vertical)
    local line = PixelLayoutRegion(frame:CreateTexture(nil, "OVERLAY"))
    line:SetColorTexture(1, .52, .13, .94)
    line:SetPoint(first)
    line:SetPoint(last)
    if vertical then line:SetWidth(2) else line:SetHeight(2) end
end
local function Mark(state, item)
    local handle = item.handle
    local n = state.shown + 1
    state.shown = n
    local marker = state.markers[n]
    if not marker then
        marker = PixelLayoutRegion(CreateFrame("Frame", nil, state.surface))
        marker:EnableMouse(false)
        Edge(marker, "TOPLEFT", "TOPRIGHT")
        Edge(marker, "BOTTOMLEFT", "BOTTOMRIGHT")
        Edge(marker, "TOPLEFT", "BOTTOMLEFT", true)
        Edge(marker, "TOPRIGHT", "BOTTOMRIGHT", true)
        state.markers[n] = marker
    end
    if marker.target ~= handle then
        marker.target = handle
        marker:ClearAllPoints()
        local l, b, r, t = H.PreviewRect(handle, true)
        local scale = marker:GetEffectiveScale()
        if l and scale > 0 then
            marker:SetPoint("TOPLEFT", handle, "TOPLEFT", (item.l - l) / scale, (item.t - t) / scale)
            marker:SetPoint("BOTTOMRIGHT", handle, "BOTTOMRIGHT", (item.r - r) / scale, (item.b - b) / scale)
        else
            marker:SetAllPoints(handle)
        end
        marker:SetFrameLevel(math.max(state.surface:GetFrameLevel(), handle:GetFrameLevel()) + 8)
    end
    marker:Show()
end
local function Tidy(state)
    for n = state.shown + 1, state.previous do
        local marker = state.markers[n]
        marker:Hide()
        marker:ClearAllPoints()
        marker.target = nil
    end
    state.previous = state.shown
end

local function Contrast(item, factor)
    local region = item.region
    if not region or item.dim == 1 and not item.effect then return end
    local alpha = ReadAlpha(region)
    if not alpha then return end
    if alpha ~= item.applied then
        item.base = alpha
    elseif item.factor == factor then
        return
    end
    if not item.base then return end
    local want = item.base * factor
    if alpha ~= want then
        region:SetAlpha(want)
        -- Clients can quantize alpha. Read back only after a change.
        alpha = ReadAlpha(region) or want
    end
    item.applied, item.factor = alpha, factor
end
function Smart.End(owner)
    local state = owner._smartPreview
    if not (state and state.active) then return end
    state.active, state.shown = nil, 0
    state.focus, state.describeEffect, state.hintFocus, state.collision, state.pins = nil, nil, nil, nil, nil
    if state.hint then state.hint:Hide() end
    Tidy(state)
    for i = 1, state.count do
        local item = state.rows[i]
        if item.applied and item.factor ~= 1 and item.applied ~= item.base then
            ReleaseAlpha(item.region, item.base, item.applied)
        end
        item.handle, item.region, item.near, item.applied, item.base = nil, nil, nil, nil, nil
    end
end

local function Track(state, handle, region, dim, overlay, picked)
    local l, b, r, t
    if not overlay then
        l, b, r, t = H.PreviewRect(handle)
        if not l or r <= l or t <= b then return end
    end
    if region and state.seen[region] then return end
    if region then state.seen[region] = true end
    state.count = state.count + 1
    local item = state.rows[state.count]
    if not item then item = {} state.rows[state.count] = item end
    item.handle, item.region, item.dim = handle, region, dim or 1
    local family = handle and Family(handle)
    item.effect = (family == "aura" or family == "status") and not always[handle._key]
        and not (state.pins and state.pins[handle._previewLayerKey])
    item.l, item.b, item.r, item.t = l, b, r, t
    item.leaving = picked and l < state.r and r > state.l and b < state.t and t > state.b
end

function H.PreviewStackHint()
    return M.Tr("Click to choose a part. Drag to move it. Click again to switch.")
end

function Smart.Begin(owner, surface, active, handles, describe, ignore, describeEffect)
    Smart.End(owner)
    if not (surface and active and handles) or M.IsConfigCombatLocked() or owner._msuf2ColorPainterHideSelectionChrome then return end
    if not Smart.Enabled(owner) or (owner._handles and not owner._msuf2SmartEditor and M.gfPreviewSoloLayer) then return end
    local l, b, r, t = H.PreviewRect(active)
    if not l then return end
    local state = owner._smartPreview
    if not state then
        state = { markers = {}, rows = {}, previous = 0, seen = {} }
        owner._smartPreview = state
    end
    if owner._msuf2DimmedSamples then Smart.FocusSamples(owner, nil) end
    state.surface, state.active, state.count = surface, active, 0
    state.choice, state.hintAlt = nil, nil
    state.describeEffect = describeEffect
    state.pins = (owner._handles and not owner._msuf2SmartEditor and M or owner)._smartPins
    if owner._msuf2PickedDrag == active and active._pendingPick then state.choice = owner._msuf2PickedLabel end
    if (owner._msuf2SmartEditor or owner._msuf2LayersButton) and not state.hint then
        local hint = PixelLayoutRegion(CreateFrame("Frame", nil, surface))
        hint:EnableMouse(false)
        hint:SetFrameLevel(surface:GetFrameLevel() + 100)
        local bg = hint:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(hint)
        bg:SetColorTexture(.025, .04, .055, .92)
        local text = M.Theme.Font(hint, "GameFontHighlight", "Hold Alt to see all visible layers and move freely.", M.Theme.colors.text)
        text:SetPoint("TOPLEFT", hint, "TOPLEFT", 4, -4)
        text:SetPoint("TOPRIGHT", hint, "TOPRIGHT", -4, -4)
        state.hint, state.hintText = hint, text
    end
    if state.hint then
        local _, bottom, _, top = H.PreviewRect(surface)
        state.hintBottom, state.middle = nil, top and (top + bottom) / 2
    end
    state.l, state.b, state.r, state.t = l, b, r, t
    state.dx, state.dy, state.alt, state.native = nil, nil, nil, nil
    state.padding = 5 * surface:GetEffectiveScale()
    wipe(state.seen)
    describe = describe or FrameTarget
    for _, handle in pairs(handles) do
        if handle ~= active and handle._msufPlaced ~= false and handle:IsVisible() and not (ignore and ignore(owner, active, handle)) then
            local region, dim, backdrop, picked = describe(owner, handle, active)
            if dim then Track(state, not backdrop and handle or nil, region, dim, backdrop, picked) end
        end
    end
    wipe(state.seen)
    local overlay = owner._mock and owner._mock._msufGFPreviewDispelOverlayHost
        or owner._unitScene and owner._unitScene.frame._msufSceneDispelOverlay
    local pins = state.pins
    if overlay and overlay:IsVisible() and Family(active) ~= "aura" and not (pins and pins.dispelOverlay) then
        Track(state, nil, overlay, 0, true)
    end
end

-- Bounds are physical pixels. Keep a little more clearance on the way out than
-- on the way in, so moving along an icon's edge does not pulse its visibility.
local function Paint(state, l, b, r, t, alt)
    state.shown = 0
    local count, best, score, first, hits = 0, nil, 0, nil, 0
    for i = 1, state.count do
        local item = state.rows[i]
        local handle = item.handle
        item.hit = false
        if not alt and handle and handle:IsVisible() then
            local gap = math.max(item.l - r, l - item.r, item.b - t, b - item.t)
            if gap >= 0 then item.leaving = nil end
            item.near = not item.leaving and gap <= state.padding * (item.near and 2 or 1)
            item.hit = gap < 0 and not item.leaving
            if item.hit then
                first = first or item
                hits = hits + 1
            end
            if item.hit and item.effect then
                -- Compare the covered fraction of the smaller shape. A long
                -- aura lane shouldn't win just because it is wider than an icon.
                local area = math.min((r-l)*(t-b), (item.r-item.l)*(item.t-item.b))
                local overlap = (math.min(r, item.r) - math.max(l, item.l)) * (math.min(t, item.t) - math.max(b, item.b))
                local weight = overlap / math.max(1, area)
                if state.focus == item then weight = weight + .08 end
                count = count + 1
                if weight > score then best, score = item, weight end
            end
        else
            item.near = nil
        end
    end
    -- Only declutter a crowd of temporary effects. Keep text, permanent
    -- landmarks, user pins and the dragged part at their normal contrast.
    state.focus = count >= 3 and best or nil
    state.collision = best or first
    for i = 1, state.count do
        local item = state.rows[i]
        local quiet = state.focus and item.effect and item.near and item ~= state.focus
        if item.hit and not quiet then Mark(state, item) end
        item.contrast = quiet and math.min(item.dim, .32) or (alt or item.near) and 1 or item.dim
        Contrast(item, item.contrast)
    end
    -- Count every overlap, including pinned targets and dimmed effects.
    state.extra = hits > 0 and hits - 1 or 0
    Tidy(state)
end

local function PartLabel(state, handle)
    local label = state.describeEffect and state.describeEffect(handle) or handle._previewText or handle._label
    return type(label) == "string" and M.Tr(label) or nil
end

-- Keep the hint on the opposite edge from the moving label. A dead band
-- around the middle prevents a jump when aligning to the horizontal centre.
local function ShowHint(state, center, alt)
    local hint = state.hint
    if state.surface:GetHeight() < 160 then hint:Hide() return end
    local bottom = state.hintBottom or false
    if state.middle then
        bottom = center > state.middle + (bottom and -4 or 4) * state.padding
    end
    local focus = state.collision
    local update = state.hintAlt ~= alt or state.hintFocus ~= focus or focus and state.hintExtra ~= state.extra
    local changed = state.hintBottom ~= bottom or update
    if not changed and hint:IsShown() then return end
    if state.hintBottom ~= bottom then
        state.hintBottom = bottom
        hint:ClearAllPoints()
        local edge, y = bottom and "BOTTOM" or "TOP", bottom and 32 or -26
        hint:SetPoint(edge .. "LEFT", state.surface, edge .. "LEFT", 6, y)
        hint:SetPoint(edge .. "RIGHT", state.surface, edge .. "RIGHT", -6, y)
    end
    if update then
        state.hintAlt, state.hintFocus, state.hintExtra = alt, focus, state.extra
        local hint = M.Tr(alt and "Free movement, full visibility" or "Hold Alt to see all visible layers and move freely.")
        local subject = state.choice or PartLabel(state, state.active)
        local target = focus and PartLabel(state, focus.handle)
        if subject and target then
            hint = M.Format("%s overlaps %s", subject, target)
            if state.extra > 0 then hint = hint .. "  +" .. state.extra end
        elseif subject and not alt then
            hint = subject .. "  /  " .. M.Tr("Hold Alt to place freely.")
        end
        state.hintText:SetText(hint)
    end
    hint:SetHeight(math.max(20, state.hintText:GetStringHeight() + 8))
    hint:Show()
end

function Smart.Update(owner, dx, dy, resize)
    local state = owner._smartPreview
    if not (state and state.active) then return end
    if not state.active:IsVisible() or M.IsConfigCombatLocked() then return Smart.End(owner) end
    local alt = IsAltKeyDown and IsAltKeyDown() == true
    local l, b, r, t
    if resize then
        l, b, r, t = H.PreviewRect(state.active)
        if not l then return Smart.End(owner) end
        if state.native and state.alt == alt and state.l == l and state.b == b and state.r == r and state.t == t then return end
        state.l, state.b, state.r, state.t = l, b, r, t
    else
        if state.dx == dx and state.dy == dy and state.alt == alt then return end
        l, b, r, t = state.l + dx, state.b + dy, state.r + dx, state.t + dy
    end
    state.dx, state.dy, state.alt, state.native = dx, dy, alt, resize
    Paint(state, l, b, r, t, alt)
    if state.hint then ShowHint(state, (b + t) / 2, alt) end
end

function Smart.Repaint(owner)
    if owner._msuf2EnabledUI then M.EditorPreview.EnabledHandleReady(owner) end
    local state = owner._smartPreview
    if not (state and state.active and state.dx) then return end
    for i = 1, state.count do
        local item = state.rows[i]
        Contrast(item, item.contrast)
    end
end

-- Cold-bound policies retain each preview's cleanup, hint and refresh order.
function H.CreateAnimationStarter(inCombat, refresh, refreshButton, clearState, combatHint, finishToggle, unregisterCombat)
    local interval = 1 / 20
    local function Stop(box)
        if not (box and box.SetScript) then return end
        box:SetScript("OnUpdate", nil)
        if unregisterCombat and box.UnregisterEvent then box:UnregisterEvent("PLAYER_REGEN_DISABLED") end
    end
    local function Kill(box)
        if not box then return end
        Stop(box)
        box._animationEnabled = nil
        box._animationElapsed = 0
        box._animationAccum = 0
        clearState(box)
        refreshButton(box)
    end
    local function Tick(box, elapsed)
        if not (box and box._animationEnabled == true and box.IsShown and box:IsShown()) then
            Stop(box)
            return
        end
        if inCombat() then
            Kill(box)
            combatHint(box)
            return
        end
        elapsed = tonumber(elapsed) or 0
        box._animationElapsed = (tonumber(box._animationElapsed) or 0) + elapsed
        box._animationAccum = (tonumber(box._animationAccum) or 0) + elapsed
        if box._animationAccum < interval then return end
        box._animationAccum = 0
        refresh(box)
    end
    local function Start(box)
        if not (box and box._animationEnabled == true) then return end
        if inCombat() then
            Stop(box)
            return
        end
        if box.RegisterEvent then box:RegisterEvent("PLAYER_REGEN_DISABLED") end
        box:SetScript("OnUpdate", Tick)
    end
    local function SetEnabled(box, enabled, reason)
        if not box then return end
        enabled = enabled == true
        if enabled and inCombat() then
            Kill(box)
            combatHint(box)
            refreshButton(box)
            return
        end
        if enabled and box._animationEnabled ~= true then
            box._animationElapsed = 0
            box._animationAccum = 0
        end
        box._animationEnabled = enabled
        if enabled then
            Start(box)
        else
            Stop(box)
            clearState(box, true)
        end
        refreshButton(box)
        finishToggle(box, reason)
    end
    return Start, Stop, Kill, SetEnabled
end

-- Group scenes own these spec/config copies. Sample counts and editor selection must never
-- write into the compiled config shared by live frames or Edit Mode's independent scenes.
local GROUP_SAMPLE_SOURCES = { "auras", "spellIndicators", "cornerIndicators" }
local function CopyPreviewFields(source)
    local copy = {}
    for key, value in pairs(source or {}) do copy[key] = value end
    -- Group binding specs inherit immutable compiler fields (including portrait) from their scope.
    return setmetatable(copy, getmetatable(source))
end
local function SelectSpellSample(sample, item, inputs)
    if sample._msufMenuEnabled == nil then sample._msufMenuEnabled = sample.enabled == true end
    local selected = item.specKey == inputs.selectedSpellSpecKey and item.auraName == inputs.selectedSpellAuraName
    sample.enabled = sample._msufMenuEnabled and (selected or inputs.previewAllSpecSpellIcons == true)
end

function H.PrepareGroupSceneSamples(frame, scene, inputs)
    local spec = frame.MSUFSpec
    if frame._msufMenuGroupSpec ~= spec then
        spec = CopyPreviewFields(spec)
        for i = 1, #GROUP_SAMPLE_SOURCES do
            local key = GROUP_SAMPLE_SOURCES[i]
            if spec[key] then spec[key] = CopyPreviewFields(spec[key]) end
        end
        frame._msufMenuGroupSpec = spec
        frame.MSUFSpec, frame._msufGFSpecBase = spec, spec
    end
    local auras = MSUF.MSUF_Auras3
    local config = auras.ResolveAuraPreviewConfig(frame, "player", spec)
    local classicItems = MSUF.Client.IsClassic and spec.spellIndicators and spec.spellIndicators.items
    scene.auraSampleCount = 40
    for key, lane in pairs(config and config.lanes or {}) do
        -- Classic spell and corner lanes have independent source indices.
        if classicItems and lane.sourceIndex and key:find("spellIndicator", 1, true) == 1 then
            local item = classicItems[lane.sourceIndex]
            if item then SelectSpellSample(lane, item, inputs) end
        end
        local entries = lane._msufMenuEntries or {}
        lane._msufMenuEntries, lane._msufSceneEntries = entries, entries
        local icons = inputs.S.GF_AURA_MOCK_ICON_IDS[key] or inputs.S.GF_AURA_MOCK_ICON_IDS.buff
        local count = math.min(40, math.max(0, math.floor(tonumber(lane.max) or 0)))
        for i = 1, count do
            local entry = entries[i] or {}
            entry.icon = icons and #icons > 0 and icons[((i - 1) % #icons) + 1] or nil
            entries[i] = entry
        end
        for i = #entries, count + 1, -1 do entries[i] = nil end
    end
    local indicators = config and config.spellIndicators
    for _, slot in ipairs(indicators and indicators.slots or {}) do
        -- Custom corners share these slots but have no editable spell.
        if slot.specKey == nil then
            slot.enabled = false
        else
            SelectSpellSample(slot, slot, inputs)
        end
    end
    return config
end

-- Project an engine region into the unscaled interaction plane. Parenting the visual to
-- the handle keeps pointer dragging native: no new call or allocation in the drag update.
local GROUP_HANDLE_OPTIONS = {}
function H.BindGroupSceneHandle(handle, mock, visual, scale, anchor, configX, configY)
    if not handle then return false end
    if not (visual and visual:IsShown()) then
        handle._msufEngineVisual = nil
        handle:Hide()
        return false
    end
    handle._msufEngineVisual = visual
    handle._previewScale, handle._previewWriteScale = scale, scale
    if handle._dragging then return true end
    local regions = handle._msufEngineRegions or {}
    handle._msufEngineRegions, regions[1] = regions, visual
    if not H.PlaceHandleAroundRegions(handle, mock, regions, 0, GROUP_HANDLE_OPTIONS) then return false end
    local fractions = MSUF.MSUF2.GroupPreviewSpecs.ANCHOR_FRAC
    local point = fractions[anchor or "CENTER"] or fractions.CENTER
    local width, height = visual:GetWidth() * scale, visual:GetHeight() * scale
    handle._previewOriginX = (handle:GetWidth() - width) * 0.5 + point[1] * width
    handle._previewOriginY = (handle:GetHeight() - height) * 0.5 + point[2] * height
    handle._previewAnchorFrame = mock
    local _, _, _, x, y = handle:GetPoint(1)
    handle._msufEngineOffsetX = configX and ((x or 0) - configX * scale) or nil
    handle._msufEngineOffsetY = configY and ((y or 0) - configY * scale) or nil
    local geometry = handle._msufEngineGeometry or { points = {} }
    handle._msufEngineGeometry = geometry
    geometry.active = true
    geometry.parent = visual:GetParent()
    geometry.scale = visual.GetScale and visual:GetScale()
    geometry.level = visual.GetFrameLevel and visual:GetFrameLevel()
    geometry.count = visual:GetNumPoints()
    for i = 1, geometry.count do
        local point = geometry.points[i] or {}
        point[1], point[2], point[3], point[4], point[5] = visual:GetPoint(i)
        geometry.points[i] = point
    end
    -- Retail textures also have SetScale; only frames have a frame level.
    if visual.GetFrameLevel then
        -- Aura hosts/portraits are frames. Their children inherit the same scale they
        -- had under the engine frame; the parent is now the unscaled drag handle.
        local level = geometry.level
        handle._msufEngineFrameLevel = math.max(0, level - 1)
        handle:SetFrameLevel(handle._msufEngineFrameLevel)
        visual:SetParent(handle)
        visual:SetFrameLevel(level)
        visual:SetScale(scale)
        visual:ClearAllPoints()
        visual:SetPoint("CENTER", handle, "CENTER", 0, 0)
    else
        local level = geometry.parent:GetFrameLevel()
        handle._msufEngineFrameLevel = math.max(0, level - 1)
        handle:SetFrameLevel(handle._msufEngineFrameLevel)
        local holder = handle._msufEngineRegionHost
        if not holder then
            holder = PixelLayoutRegion(CreateFrame("Frame", nil, handle))
            holder:EnableMouse(false)
            handle._msufEngineRegionHost = holder
        end
        holder:SetFrameLevel(level)
        holder:SetScale(scale)
        holder:SetSize(visual:GetWidth(), visual:GetHeight())
        holder:ClearAllPoints()
        holder:SetPoint("CENTER", handle, "CENTER", 0, 0)
        visual:SetParent(holder)
        visual:ClearAllPoints()
        visual:SetPoint("CENTER", holder, "CENTER", 0, 0)
    end
    return true
end

local function GroupSceneDispelTypes(frame, native)
    local present = frame._msufMenuDispelTypes
    if not present then
        present = {}
        frame._msufMenuDispelTypes = present
        for i = 1, #native.DispelTypes do present[native.DispelTypes[i]] = true end
    end
    return present
end
function H.PaintGroupSceneDispel(frame, config)
    local auras = MSUF.MSUF_Auras3
    if auras.PaintSceneEffects then
        auras.PaintSceneEffects(frame, config and config.sensors)
    else
        local visual, native = config and config.visual, auras.ClassicVisuals
        local present = GroupSceneDispelTypes(frame, native)
        native.UpdateDispelOverlay(frame, visual, visual and visual.overlayEnabled,
            visual and visual.r, visual and visual.g, visual and visual.b, 1)
        native.UpdateDispelSymbols(frame, visual, present)
        frame._msufSceneDispelOverlay = frame._msufA3ClassicDispelOverlayHost
        frame._msufSceneDispelSymbol = frame._msufA3ClassicDispelSymbolHost
    end
end

-- Reattach before engine layout/teardown so native caches and pooling retain their
-- own parents/anchors. No listener, ticker or hook runs outside an open menu preview.
function H.RestoreGroupSceneHandles(box, force, keepSpellSamples)
    local regions = box._msufMenuAlphaRegions
    if regions then
        for region, alpha in pairs(regions) do
            ReleaseAlpha(region, alpha, region._msuf2LayerAlpha)
            region._msuf2LayerAlpha, regions[region] = nil, nil
        end
    end
    if not box._handleList then return end
    for _, handle in ipairs(box._handleList) do
        local visual, geometry = handle._msufEngineVisual, handle._msufEngineGeometry
        if visual and geometry and geometry.active and (force or not handle._dragging)
            and not (keepSpellSamples and visual._msufMenuSpellSample) then
            visual:SetParent(geometry.parent)
            if geometry.scale then visual:SetScale(geometry.scale) end
            if geometry.level then
                visual._msuf2PreviewFrameLevel = nil
                visual:SetFrameLevel(geometry.level)
            end
            visual:ClearAllPoints()
            for i = 1, geometry.count do
                local point = geometry.points[i]
                visual:SetPoint(point[1], point[2], point[3], point[4], point[5])
            end
            geometry.active = false
            -- A selection sample is repainted only if it is still needed. The
            -- configured-slot pool is refreshed separately by the engine scene.
            if visual._msufMenuSpellSample then MSUF.GF.HidePreviewSpellSample(visual) end
        end
    end
end

function H.ApplyGroupSceneLayerAlpha(box, region, multiplier)
    if not region or multiplier == 1 then return end
    local alpha = ReadAlpha(region)
    if not alpha or alpha == 0 then return end
    local regions = box._msufMenuAlphaRegions
    if not regions then regions = {} box._msufMenuAlphaRegions = regions end
    regions[region] = alpha
    local want = alpha * multiplier
    region:SetAlpha(want)
    region._msuf2LayerAlpha = want == 0 and 0 or ReadAlpha(region) or want
end

function H.BindPreviewAnimationButton(button, box, toggle, active, inCombat, setEnabled, reason)
    button:SetScript("OnClick", function(self) toggle(self._preview) end)
    button._msuf2CommandAction = {
        kind = "toggle",
        historyMode = "none",
        get = function() return active(box) end,
        set = function(enabled)
            if enabled == true and inCombat() then return false end
            setEnabled(box, enabled == true, reason)
            return active(box) == (enabled == true)
        end,
    }
end

-- Small examples retain engine scenes. Native frame scaling is only the
-- viewport transform; every texture, layout and colour remains runtime-owned.
local BAR_UNIT_OPTIONS = { barOnly = true }
local BAR_GROUP_LAYERS = { text = false, status = false, si = false, buff = false,
    trackedBuff = false, debuff = false, external = false }
function H.NewRuntimeUnitSurface(parent, unit, sample, configure, barOnly)
    local root = MSUF.GF.NewPreviewScene(parent)
    local surface = { root = root, sample = sample, configure = configure, fit = true }
    local function UnitScene(key)
        local scene = root:Unit(key, barOnly and BAR_UNIT_OPTIONS or nil)
        if not scene._msufMenuSurface then
            scene._msufMenuSurface = surface
            local compile, refresh = scene.Compile, scene.Refresh
            function scene:Compile()
                if surface.configure and not barOnly then self.spec = nil end
                local spec = compile(self)
                if surface.configure then surface.configure(spec, self) end
                return spec
            end
            function scene:Refresh()
                local result = refresh(self)
                local frame = self.frame
                if frame and surface.fit then
                    frame:SetScale(math.min(1, parent:GetWidth() / math.max(1, frame:GetWidth()),
                        parent:GetHeight() / math.max(1, frame:GetHeight())))
                end
                if frame and surface.layout then surface.layout(frame, self) end
                return result
            end
        end
        return scene
    end
    local function GroupScene(key)
        local scene = root:Group(key)
        if not scene._msufMenuSurface then
            scene._msufMenuSurface = surface
            scene.barOnly = barOnly
            local show = scene.Show
            function scene:Show(...)
                local result = show(self, ...)
                -- Show only records the wanted count while the root is inactive (or in combat);
                -- a scene that was never painted has no frame list yet. Activate repaints via this wrapper.
                local frames = self:Frames()
                local frame = frames and frames[1]
                if result and frame and surface.fit then
                    self:SetScale(math.min(1, parent:GetWidth() / math.max(1, frame:GetWidth()),
                        parent:GetHeight() / math.max(1, frame:GetHeight())))
                end
                return result
            end
        end
        return scene
    end
    function surface:Refresh(nextSample)
        if not parent:IsVisible() or M.IsConfigCombatLocked(true) then return nil end
        if nextSample then self.sample = nextSample end
        local key = type(unit) == "function" and unit() or unit or "player"
        local group = key == "party" or key == "raid" or key == "mythicraid"
        if self.key ~= key then
            if self.scene then self.scene:Hide() end
            self.key = key
            self.scene = group and GroupScene(key) or UnitScene(MSUF.UF.UnitScene.Normalize(key) or "player")
        end
        local scene = self.scene
        if not group then scene.layerVisible = self.layerVisible end
        if group then
            scene:Configure({ fit = true, ignoreOocFade = true, sample = self.sample,
                bodyOnly = barOnly, layerVisible = barOnly and BAR_GROUP_LAYERS or nil })
            scene:Show(1)
            root:Activate()
            local frames = scene:Frames()
            return frames and frames[1]
        end
        if not barOnly or scene.override ~= self.sample then scene:SetSample(self.sample, true) end
        scene:Show()
        root:Activate()
        return scene:Frame()
    end
    parent:HookScript("OnHide", function() root:Deactivate() end)
    parent:HookScript("OnShow", function() surface:Refresh() end)
    return surface
end
