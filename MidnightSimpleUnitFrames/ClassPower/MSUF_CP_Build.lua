local _, MSUF = ...
local shared = MSUF.CPFactoryShared.Core
local builders = shared.builders
local PixelLayoutRegion = shared.PixelLayoutRegion
local CP_ResolveTextLayerLevel = shared.CP_ResolveTextLayerLevel
local type = shared.type
local math_max = shared.math_max
local tonumber = shared.tonumber
local CP_LevelOffset = shared.CP_LevelOffset
local CP_ResolveBarPaths = shared.CP_ResolveBarPaths
local SetRoundLayoutToNearestPixel = MSUF.Require("MSUF_SetRoundLayoutToNearestPixel", "ClassPower/MSUF_CP_Build.lua")

local function EnsureTextFrame(CP, _cpDB, CreateFrame)
    if CP.textFrame then return CP.textFrame end
    local c = CP.container
    if not c then return nil end

    local tf = PixelLayoutRegion(CreateFrame("Frame", nil, c))
    tf:SetAllPoints(c)
    local textLevel = CP_ResolveTextLayerLevel(c, _cpDB.bars)
    tf:SetFrameLevel(textLevel)
    tf._msufFrameLevelStamp = textLevel
    if tf.SetFrameStrata and c.GetFrameStrata then tf:SetFrameStrata(c:GetFrameStrata()) end
    if tf.EnableMouse then tf:EnableMouse(false) end
    CP.textFrame = tf
    CP.druidVisibilityMode = nil
    return tf
end

builders.BUILD = function(E)
    --- Bound once by BUILD at controller load.
    local CP, _cpDB, CreateFrame, CP_ResolveTexture

    local function CP_EnsureRuneText(bar)
        if not bar then return nil, false end
        if bar._runeText then return bar._runeText, false end
        local tf = EnsureTextFrame(CP, _cpDB, CreateFrame)
        if not tf then return nil, false end

        local rfs = PixelLayoutRegion(tf:CreateFontString(nil, "OVERLAY"))

        rfs:SetPoint("CENTER", bar, "CENTER", 0, 0)
        rfs:SetJustifyH("CENTER")
        if rfs.SetJustifyV then rfs:SetJustifyV("MIDDLE") end
        rfs:SetFontObject("GameFontHighlightSmall")
        rfs:SetTextColor(1, 1, 1, 1)
        rfs:SetShadowColor(0, 0, 0, 1)
        rfs:SetShadowOffset(1, -1)
        rfs:Hide()
        bar._runeText = rfs
        if bar._cpPaint then
            rfs._cpTarget = bar._cpTarget and bar._cpTarget._runeText
            rfs._cpPlate = bar._cpPlate and bar._cpPlate._runeText
            rfs._cpPaint = bar._cpPaint
        end
        return rfs, true
    end

    local function CP_EnsureMainText()
        if CP.text then return CP.text, false end
        local tf = EnsureTextFrame(CP, _cpDB, CreateFrame)
        if not tf then return nil, false end

        local fs = PixelLayoutRegion(tf:CreateFontString(nil, "OVERLAY"))

        fs:SetPoint("CENTER", tf, "CENTER", 0, 0)
        fs:SetJustifyH("CENTER")
        if fs.SetJustifyV then fs:SetJustifyV("MIDDLE") end
        fs:SetFontObject("GameFontHighlightSmall")
        fs:SetTextColor(1, 1, 1, 1)
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(1, -1)
        fs:Hide()
        CP.text = fs
        return fs, true
    end

    local function CP_EnsureBars(parent, count)
        if count <= CP.maxBars then return end

        --- Resolve textures once for all new bars. Existing bars are refreshed
        --- by PRESENTATION so this path only pays setup cost for newly needed
        --- resource slots.
        local b = _cpDB.bars or {}
        local fgPath, bgPath = CP_ResolveBarPaths(b, CP_ResolveTexture)

        for i = CP.maxBars + 1, count do
            local bar = PixelLayoutRegion(CreateFrame("StatusBar", nil, CP.druidVisual or CP.container))

            bar:SetStatusBarTexture(fgPath)
            bar._msufCPTexturePath = fgPath
            bar:SetMinMaxValues(0, 1)
            bar._msufCPMin, bar._msufCPMax = 0, 1
            bar:SetValue(0)
            bar._msufCPValue = 0
            bar:Hide()

            local bg = PixelLayoutRegion(bar:CreateTexture(nil, "BACKGROUND"))
            bg:SetAllPoints(bar)
            bg:SetTexture(bgPath)
            bg._msufCPTexturePath = bgPath
            bg:SetVertexColor(0, 0, 0, 0.3)
            bar._bg = bg

            CP.bars[i] = bar
        end

        --- Tick separators (between bars)
        for i = math_max(1, CP.maxBars), count - 1 do
            if not CP.ticks[i] then
                local tick = PixelLayoutRegion((CP.druidVisual or CP.container):CreateTexture(nil, "OVERLAY"))

                tick:SetTexture("Interface\\Buttons\\WHITE8x8")
                tick:SetVertexColor(0, 0, 0, 1)
                tick:Hide()
                CP.ticks[i] = tick
            end
        end

        CP.maxBars = count
    end

    local function CP_Create(playerFrame)
        if CP.container then return end

        --- Parent to the player frame so ClassPower follows scale, strata, and
        --- secure visibility rules from the owning unit frame.
        local c = PixelLayoutRegion(CreateFrame("Frame", "MSUF_ClassPowerContainer", playerFrame._msufHealthVisualRoot or playerFrame))
        -- Native pixel rounding (12.1.5); the pips anchor against this rect.
        SetRoundLayoutToNearestPixel(c, true)
        --- No _msufOwnedAnchorRoot: this bar shows, hides and moves in combat, so a unit frame placed on it has to hang on the
        --- shared anchor proxy, which lets go for combat. A direct link would make the client protect the bar.
        local b = _cpDB.bars or {}
        local levelOffset = CP_LevelOffset(b.classPowerFrameLevelOffset, 5)
        local layers = MSUF.UF and MSUF.UF.Layers
        c:SetFrameLevel(layers and layers.ElementLevel and layers.ElementLevel(levelOffset, 5, 0)
            or (playerFrame:GetFrameLevel() + levelOffset))
        c:Hide()
        CP.container = c

        -- Only druids need separate alpha for bar art and its text.
        local visual = c
        if E.PLAYER_CLASS == "DRUID" then
            visual = PixelLayoutRegion(CreateFrame("Frame", nil, c))
            visual:SetAllPoints(c)
            visual:SetFrameLevel(c:GetFrameLevel())
            CP.druidVisual = visual
        end

        --- Background
        local bg = PixelLayoutRegion(visual:CreateTexture(nil, "BACKGROUND"))
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetAllPoints(c)
        bg:SetVertexColor(0, 0, 0, 0.3)
        CP.bgTex = bg

        --- Pre-allocate common max (6 for DK, 5 for most others)
        CP_EnsureBars(playerFrame, 8)

    end

    local API = {
        CP_EnsureBars = CP_EnsureBars,
        CP_Create = CP_Create,
        CP_EnsureRuneText = CP_EnsureRuneText,
        CP_EnsureMainText = CP_EnsureMainText,
    }

        CP, _cpDB = E.CP, E._cpDB
        CreateFrame, CP_ResolveTexture = E.CreateFrame, E.CP_ResolveTexture
    return API
end

-- A view owns geometry and widgets only. The controller's stamped writes fan out
-- to these sinks, including restricted values. No getter, value cache or event
-- handler is needed when the selected nameplate changes.
local function PaintCopies(region, method, ...)
    local target, plate = region._cpTarget, region._cpPlate
    if target then target[method](target, ...) end
    if plate then plate[method](plate, ...) end
end

local function Link(source, target, plate)
    if not source then return end
    source._cpTarget, source._cpPlate = target, plate
    source._cpPaint = (target or plate) and PaintCopies or nil
end

local function UnnamedFrame(kind, _, parent, template)
    return CreateFrame(kind, nil, parent, template)
end

local function NoPlayer() return nil end

local function NewView(parent, db, colors, class, key, constants)
    local view = { bars = {}, ticks = {}, maxBars = 0, output = key, parent = parent }
    local env = {
        CP = view, _cpDB = db, CPConst = constants, PT = constants.PT, PLAYER_CLASS = class,
        CreateFrame = UnnamedFrame, CoreUnitFrame = NoPlayer, GetProfileScopedCache = NoPlayer,
        CP_ResolveTexture = MSUF.ClassPowerConfig.ResolveTexture,
        ResolveClassPowerBgColor = colors.ResolveClassPowerBgColor,
        ApplyRoundedSurface = function()
            if MSUF.RoundedSurface then MSUF.RoundedSurface.ApplyClassPower(view) end
        end,
    }
    view.build, view.layout, view.style = builders.BUILD(env), builders.LAYOUT(env), builders.PRESENTATION(env)
    view.build.CP_Create(parent)
    view.container:EnableMouse(false)
    return view
end

local function Place(view)
    if not view.layout.CP_Layout(view.parent, view.currentMax, view.height, view.powerType) then
        view.source.outputPending = true
        return
    end
    local bar = view.bars[1]
    if bar and view.powerType == "IRONFUR" then
        bar._cpHashWidth, bar._cpHashHeight = bar:GetWidth(), bar:GetHeight()
    end
    local source = view.source
    if source.DrawNotches and (view.fragNotches or (source.notchCount or 0) > 0) then
        source.DrawNotches(view, source.notchCount or 0)
    end
end

local function Park(view)
    if not view or not view.visible then return end
    view.visible = false
    if view.nativeAuras then view.nativeAuras.Disable() end
    if MSUF.Util.InCombat() and view.container.IsProtected and view.container:IsProtected() then
        view.container:SetAlpha(0)
    else
        view.container:Hide()
    end
end

local function LayoutView(view, source, width, height, x, y)
    view.width, view.height, view.x, view.y = width, height, x, y
    view.powerType, view.renderMode, view.currentMax = source.powerType, source.renderMode, source.currentMax
    view.modeDescriptor, view.visual, view.visible = source.modeDescriptor, source.visual, true
    view.build.CP_EnsureBars(view.parent, view.currentMax)
    if source.text then view.build.CP_EnsureMainText() end
    Place(view)
    view.style.CP_RefreshTexture()
    view.style.CP_ApplyFont()
    if not view._layoutDirty then view.container:Show() end
    return view
end

local function LinkBars(source, target, plate)
    Link(source.container, target and target.container, plate and plate.container)
    Link(source.druidVisual, target and target.druidVisual, plate and plate.druidVisual)
    Link(source.textFrame, target and target.textFrame, plate and plate.textFrame)
    Link(source.text, target and target.text, plate and plate.text)
    source.druidVisibilityMode = nil
    if source.text then
        source.text._msufCPShown, source.text._msufCPText, source.text._msufCPTextColorR = nil, nil, nil
    end
    -- A newly connected sink must get the first paint even for a stationary
    -- value. Invalidate only the painter stamps, never read back secret widgets.
    for i = 1, source.maxBars do
        local bar = source.bars[i]
        local t, p = target and target.bars[i], plate and plate.bars[i]
        Link(bar, t, p)
        Link(bar._bg, t and t._bg, p and p._bg)
        Link(bar._runeText, t and t._runeText, p and p._runeText)
        bar._msufCPMin, bar._msufCPValue, bar._msufCPAlpha, bar._msufCPR = nil, nil, nil, nil
        bar._msufCPShown = nil
        bar._msufCPVisualVersion, bar._msufContLastCur, bar._msufEssenceValue = nil, nil, nil
        bar._runeTextQ, bar._runeTextVisible = nil, nil
        bar._runeNativeStart, bar._essNativeStart = nil, nil
        bar._essNativeRate = nil
        if bar._bg then bar._bg._msufCPR = nil end
    end
    source._segLastCur, source._runeColorVersion = nil, nil
end

function shared.NewOutputs(source, db, colors, class, constants)
    local outputs = {}
    local function View(key, parent)
        local view = outputs[key]
        if view and view.parent ~= parent then
            Park(view)
            view = nil
        end
        if not view then
            view = NewView(parent, db, colors, class, key, constants)
            outputs[key] = view
        end
        view.source = source
        if source.renderMode == constants.CPK.MODE.RUNE_CD and db.bars.runeShowTime ~= false then
            for i = 1, source.currentMax do view.build.CP_EnsureRuneText(view.bars[i]) end
        end
        return view
    end

    function outputs.Refresh()
        source.outputPending = nil
        local b = db.bars
        local frame = b.showTargetClassPower and shared.CoreUnitFrame("target")
        local plate = MSUF.ClassPowerConfig.plate
        if not frame and not plate and not outputs.linked then return end
        local t, p
        if frame then
            t = LayoutView(View("target", frame), source, b.targetClassPowerWidth or 114, b.targetClassPowerHeight or 5,
                b.targetClassPowerOffsetX or 5, b.targetClassPowerOffsetY or -8)
        else Park(outputs.target) end
        if plate then
            p = LayoutView(View("plate", plate), source, outputs.width, outputs.height)
        else Park(outputs.plate) end
        LinkBars(source, t, p)
        outputs.linked = t or p
    end

    function MSUF.ClassPowerConfig.PlaceTarget()
        local view, b = outputs.target, db.bars
        if not (view and view.visible) then return end
        view.width, view.height = b.targetClassPowerWidth or 114, b.targetClassPowerHeight or 5
        view.x, view.y = b.targetClassPowerOffsetX or 5, b.targetClassPowerOffsetY or -8
        Place(view)
        if view.nativeMaximum then view.nativeAuras.Sync(view.nativeMaximum) end
    end

    function outputs.ResizePlate(width, height)
        if outputs.width == width and outputs.height == height then return end
        outputs.width, outputs.height = width, height
        local view = outputs.plate
        if not (view and view.visible) then return end
        view.width, view.height = width, height
        Place(view)
        if view.nativeMaximum then view.nativeAuras.Sync(view.nativeMaximum) end
    end

    -- Each Blizzard aura button accepts one application bar and one count.
    -- Bind native display elements only. The source resolves the limit once.
    local function Native(view, maximum)
        if not (view and view.visible) then return end
        if maximum and not view.nativeAuras then
            view.nativeAuras = MSUF.CPBuilders.NativeAuras({
                CP = view, db = db, Texture = MSUF.ClassPowerConfig.ResolveTexture,
                TextLevel = MSUF.ClassPowerConfig.CreatePowerTextLevel(view),
            })
        end
        if view.nativeAuras then
            view.nativeMaximum = maximum
            view.nativeAuras.Sync(maximum)
            if view.nativeAuraPending then source.nativeAuraPending = true end
        end
    end

    function outputs.Native(maximum)
        Native(outputs.target, maximum)
        Native(outputs.plate, maximum)
    end

    function outputs.Style()
        local t, p = outputs.target, outputs.plate
        if t and t.visible then
            t.style.CP_RefreshTexture()
            t.style.CP_ApplyFont()
        end
        if p and p.visible then
            p.style.CP_RefreshTexture()
            p.style.CP_ApplyFont()
        end
    end

    function outputs.Hide()
        if not outputs.linked then return end
        Park(outputs.target)
        Park(outputs.plate)
        LinkBars(source)
        outputs.linked = nil
    end
    return outputs
end
