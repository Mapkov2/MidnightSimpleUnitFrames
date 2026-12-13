--- EditMode/MSUF_EditMode_Layout_Grid.lua - Edit Mode grid overlay
--- Midnight-styled background, pooled grid lines, accent-colored crosshair.
--- Zero overhead when hidden (no OnUpdate, no timers).
--- The layout family loads from MSUF_EditMode.xml right after Core, whose
--- Util it reads at load: Grid, Snap, Nudge, then the drag ticker
--- (MSUF_EditMode_Layout.lua).
local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/EditMode/MSUF_EditMode_Layout_Grid.lua")
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", "Shell/EditMode/MSUF_EditMode_Layout_Grid.lua", MSUF.Util)
local ExportPublic = MSUF.ExportPublic

local EM2 = MSUF.Optional("MSUF_EM2")
if not EM2 then return end

local Grid = {}
EM2.Grid = Grid

local floor = math.floor
local max   = math.max
local min   = math.min
local ThemeColor = (EM2.Util or {}).ThemeColor
local LegacyTheme = MSUF.Optional("MSUF_THEME")

local function T()
    local legacy = LegacyTheme or {}
    local bg = ThemeColor("bg", { legacy.bgR or 0.08, legacy.bgG or 0.09, legacy.bgB or 0.10, legacy.bgA or 0.94 })
    local edge = ThemeColor("borderSoft", { legacy.edgeR or 0.20, legacy.edgeG or 0.30, legacy.edgeB or 0.50, 1 })
    local accent = ThemeColor("accent", { legacy.titleR or 1.00, legacy.titleG or 0.82, legacy.titleB or 0.00, 1 })
    return {
        bgR = bg[1], bgG = bg[2], bgB = bg[3], bgA = bg[4] or 0.94,
        edgeR = edge[1], edgeG = edge[2], edgeB = edge[3],
        titleR = accent[1], titleG = accent[2], titleB = accent[3],
    }
end

--- DB helpers (always live): the active profile's general table, created
--- only on write so a read never adds keys to the profile.
local function GeneralDB(create)
    local db = MSUF_DB
    if not db then return nil end
    if create then db.general = db.general or {} end
    return db.general
end

local function GetBgAlpha()
    local general = GeneralDB()
    if general and type(general.editModeBgAlpha) == "number" then
        return general.editModeBgAlpha
    end
    return 0.75
end

local function SetBgAlpha(v)
    local general = GeneralDB(true)
    if general then general.editModeBgAlpha = v end
end

local function GetGridStep()
    local general = GeneralDB()
    if general and type(general.editModeGridStep) == "number" then
        return general.editModeGridStep
    end
    return 32
end

local function SetGridStep(v)
    local general = GeneralDB(true)
    if general then general.editModeGridStep = v end
end

local function GetGridEnabled()
    local general = GeneralDB()
    if general and general.editModeGridEnabled == false then
        return false
    end
    return true
end

local function SetGridEnabled(v)
    local general = GeneralDB(true)
    if general then
        general.editModeGridEnabled = v and true or false
    end
end

--- Frame + texture pools
local gridFrame
local bgTex
local crossV, crossH, pipV, pipH
local crossVShadow, crossHShadow, pipVShadow, pipHShadow
local lines     = {}
local lineShadows = {}
local lineCount = 0
local RebuildLines

local function GetCanvasSize()
    local w = UIParent and UIParent.GetWidth and (UIParent:GetWidth() or 0) or 0
    local h = UIParent and UIParent.GetHeight and (UIParent:GetHeight() or 0) or 0

    if w <= 0 and type(GetScreenWidth) == "function" then
        w = GetScreenWidth() or 0
    end
    if h <= 0 and type(GetScreenHeight) == "function" then
        h = GetScreenHeight() or 0
    end

    return w, h
end

local function GetGridStyle()
    local th = T()
    local bg = max(0, min(1, GetBgAlpha()))
    local boost = max(0, min(1, (0.60 - bg) / 0.60))
    local r = (th.edgeR or 0.20) + (0.72 - (th.edgeR or 0.20)) * boost
    local g = (th.edgeG or 0.30) + (0.88 - (th.edgeG or 0.30)) * boost
    local b = (th.edgeB or 0.50) + (1.00 - (th.edgeB or 0.50)) * boost
    local lineAlpha = 0.16 + 0.64 * boost
    local crossAlpha = 0.40 + 0.35 * boost
    local pipAlpha = 0.55 + 0.30 * boost
    local shadowAlpha = 0.10 + 0.42 * boost
    return r, g, b, lineAlpha, crossAlpha, pipAlpha, shadowAlpha
end

local lastCenterR, lastCenterG, lastCenterB, lastCrossAlpha, lastPipAlpha, lastCenterShadowAlpha
local lastCenterShown
local lastBgR, lastBgG, lastBgB, lastBgAlpha

local function ApplyGridVisibility()
    local r, g, b, _, crossAlpha, pipAlpha, shadowAlpha = GetGridStyle()
    if lastCenterR == r and lastCenterG == g and lastCenterB == b
        and lastCrossAlpha == crossAlpha and lastPipAlpha == pipAlpha
        and lastCenterShadowAlpha == shadowAlpha then
        return
    end
    lastCenterR, lastCenterG, lastCenterB = r, g, b
    lastCrossAlpha, lastPipAlpha, lastCenterShadowAlpha = crossAlpha, pipAlpha, shadowAlpha
    if crossVShadow then crossVShadow:SetColorTexture(0, 0, 0, shadowAlpha) end
    if crossHShadow then crossHShadow:SetColorTexture(0, 0, 0, shadowAlpha) end
    if pipVShadow then pipVShadow:SetColorTexture(0, 0, 0, shadowAlpha + 0.10) end
    if pipHShadow then pipHShadow:SetColorTexture(0, 0, 0, shadowAlpha + 0.10) end
    if crossV then crossV:SetColorTexture(r, g, b, crossAlpha) end
    if crossH then crossH:SetColorTexture(r, g, b, crossAlpha) end
    if pipV then pipV:SetColorTexture(1, 1, 1, pipAlpha) end
    if pipH then pipH:SetColorTexture(1, 1, 1, pipAlpha) end
end

local function SetCenterGridShown(shown)
    shown = shown == true
    if lastCenterShown == shown then return end
    lastCenterShown = shown
    local method = shown and "Show" or "Hide"
    if crossVShadow then crossVShadow[method](crossVShadow) end
    if crossHShadow then crossHShadow[method](crossHShadow) end
    if pipVShadow then pipVShadow[method](pipVShadow) end
    if pipHShadow then pipHShadow[method](pipHShadow) end
    if crossV then crossV[method](crossV) end
    if crossH then crossH[method](crossH) end
    if pipV then pipV[method](pipV) end
    if pipH then pipH[method](pipH) end
end

local function CreateCenterLine(vertical, thickness, subLevel)
    local tex = PixelLayoutLeaf(gridFrame:CreateTexture(nil, "BACKGROUND", nil, subLevel))
    if vertical then
        tex:SetWidth(thickness)
        tex:SetPoint("TOP", UIParent, "TOP", 0, 0)
        tex:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 0)
    else
        tex:SetHeight(thickness)
        tex:SetPoint("LEFT", UIParent, "LEFT", 0, 0)
        tex:SetPoint("RIGHT", UIParent, "RIGHT", 0, 0)
    end
    return tex
end

local function CreateCenterPip(vertical, thickness, length, subLevel)
    local tex = PixelLayoutLeaf(gridFrame:CreateTexture(nil, "BACKGROUND", nil, subLevel))
    if vertical then
        tex:SetWidth(thickness)
        tex:SetHeight(length)
    else
        tex:SetHeight(thickness)
        tex:SetWidth(length)
    end
    tex:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    return tex
end

local function EnsureGridFrame()
    if gridFrame then return gridFrame end

    gridFrame = PixelLayoutRegion(CreateFrame("Frame", "MSUF_EM2_Grid", UIParent))
    gridFrame:SetFrameStrata("LOW")
    gridFrame:SetFrameLevel(0)
    gridFrame:SetAllPoints(UIParent)
    gridFrame:Hide()
    gridFrame:SetScript("OnSizeChanged", function()
        if gridFrame:IsShown() and RebuildLines then RebuildLines() end
    end)

    --- Background overlay
    bgTex = PixelLayoutLeaf(gridFrame:CreateTexture(nil, "BACKGROUND", nil, -8))
    bgTex:SetAllPoints()
    local th = T()
    local alpha = GetBgAlpha()
    lastBgR, lastBgG, lastBgB, lastBgAlpha = th.bgR, th.bgG, th.bgB, alpha
    bgTex:SetColorTexture(th.bgR, th.bgG, th.bgB, alpha)

    --- Center crosshair (accent colored, full screen length)
    crossVShadow = CreateCenterLine(true, 3, -6)
    crossV = CreateCenterLine(true, 1, -5)
    crossHShadow = CreateCenterLine(false, 3, -6)
    crossH = CreateCenterLine(false, 1, -5)

    --- Short white pip at dead center
    pipVShadow = CreateCenterPip(true, 3, 24, -5)
    pipV = CreateCenterPip(true, 1, 20, -4)
    pipHShadow = CreateCenterPip(false, 3, 24, -5)
    pipH = CreateCenterPip(false, 1, 20, -4)
    ApplyGridVisibility()

    --- Keep legacy global alive (Style scanner etc.)
    ExportPublic("MSUF_GridFrame", gridFrame)

    return gridFrame
end

--- Grid line rebuild (pooled textures, no GC)
local lastGridW, lastGridH, lastGridStep
local lastGridR, lastGridG, lastGridB, lastGridAlpha, lastGridShadowAlpha
local gridColorGen, gridShadowGen = 0, 0
local lineColorGen, lineShadowGen = {}, {}

local function InvalidateGridCache()
    lastGridW = nil
end

local function GetLine(idx)
    local tex = lines[idx]
    if not tex then
        tex = PixelLayoutLeaf(gridFrame:CreateTexture(nil, "BACKGROUND", nil, -5))
        lines[idx] = tex
        return tex, true
    end
    return tex, false
end

local function GetLineShadow(idx)
    local tex = lineShadows[idx]
    if not tex then
        tex = PixelLayoutLeaf(gridFrame:CreateTexture(nil, "BACKGROUND", nil, -6))
        lineShadows[idx] = tex
        return tex, true
    end
    return tex, false
end

local function HideGridLines(fromIndex)
    for i = fromIndex or 1, lineCount do
        if lines[i] then lines[i]:Hide() end
        if lineShadows[i] then lineShadows[i]:Hide() end
    end
end

local function DrawGridLine(idx, vertical, pos, lineR, lineG, lineB, lineAlpha, shadowAlpha, prevCount)
    local shadow, shadowNew = GetLineShadow(idx)
    if not shadowNew then shadow:ClearAllPoints() end
    if shadowNew or lineShadowGen[idx] ~= gridShadowGen then
        shadow:SetColorTexture(0, 0, 0, shadowAlpha)
        lineShadowGen[idx] = gridShadowGen
    end

    local tex, texNew = GetLine(idx)
    if not texNew then tex:ClearAllPoints() end
    if texNew or lineColorGen[idx] ~= gridColorGen then
        tex:SetColorTexture(lineR, lineG, lineB, lineAlpha)
        lineColorGen[idx] = gridColorGen
    end

    if vertical then
        shadow:SetWidth(3)
        shadow:SetPoint("TOPLEFT", gridFrame, "TOPLEFT", pos - 1, 0)
        shadow:SetPoint("BOTTOMLEFT", gridFrame, "BOTTOMLEFT", pos - 1, 0)
        tex:SetWidth(1)
        tex:SetPoint("TOPLEFT", gridFrame, "TOPLEFT", pos, 0)
        tex:SetPoint("BOTTOMLEFT", gridFrame, "BOTTOMLEFT", pos, 0)
    else
        shadow:SetHeight(3)
        shadow:SetPoint("TOPLEFT", gridFrame, "TOPLEFT", 0, -pos + 1)
        shadow:SetPoint("TOPRIGHT", gridFrame, "TOPRIGHT", 0, -pos + 1)
        tex:SetHeight(1)
        tex:SetPoint("TOPLEFT", gridFrame, "TOPLEFT", 0, -pos)
        tex:SetPoint("TOPRIGHT", gridFrame, "TOPRIGHT", 0, -pos)
    end

    if shadowNew or idx > prevCount then shadow:Show() end
    if texNew or idx > prevCount then tex:Show() end
end

function RebuildLines()
    if not gridFrame then return end

    local step = max(8, min(64, floor(GetGridStep())))
    local w, h = GetCanvasSize()
    local lineR, lineG, lineB, lineAlpha, _, _, shadowAlpha = GetGridStyle()

    if not GetGridEnabled() then
        InvalidateGridCache()
        HideGridLines(1)
        SetCenterGridShown(false)
        lineCount = 0
        return
    end

    ApplyGridVisibility()
    SetCenterGridShown(true)

    if w <= 0 or h <= 0 then
        InvalidateGridCache()
        HideGridLines(1)
        lineCount = 0
        return
    end

    if lastGridW == w and lastGridH == h and lastGridStep == step
        and lastGridR == lineR and lastGridG == lineG and lastGridB == lineB
        and lastGridAlpha == lineAlpha and lastGridShadowAlpha == shadowAlpha then
        return
    end
    if lastGridR ~= lineR or lastGridG ~= lineG or lastGridB ~= lineB or lastGridAlpha ~= lineAlpha then
        gridColorGen = gridColorGen + 1
    end
    if lastGridShadowAlpha ~= shadowAlpha then
        gridShadowGen = gridShadowGen + 1
    end
    local prevCount = lineCount

    local idx = 0
    local cx = floor(w / 2)
    local cy = floor(h / 2)

    local function AddLine(vertical, pos)
        idx = idx + 1
        DrawGridLine(idx, vertical, pos, lineR, lineG, lineB, lineAlpha, shadowAlpha, prevCount)
    end

    --- Vertical lines from center outward
    local x = cx - step
    while x > 0 do
        AddLine(true, x)
        x = x - step
    end
    x = cx + step
    while x < w do
        AddLine(true, x)
        x = x + step
    end

    --- Horizontal lines from center outward
    local y = cy - step
    while y > 0 do
        AddLine(false, y)
        y = y - step
    end
    y = cy + step
    while y < h do
        AddLine(false, y)
        y = y + step
    end

    if idx < prevCount then HideGridLines(idx + 1) end
    lineCount = idx
    lastGridW, lastGridH, lastGridStep = w, h, step
    lastGridR, lastGridG, lastGridB, lastGridAlpha, lastGridShadowAlpha = lineR, lineG, lineB, lineAlpha, shadowAlpha
end

--- Public API
function Grid.Show()
    EnsureGridFrame()
    local entering = not gridFrame:IsShown()
    local th = T()
    local alpha = GetBgAlpha()
    if lastBgR ~= th.bgR or lastBgG ~= th.bgG or lastBgB ~= th.bgB or lastBgAlpha ~= alpha then
        lastBgR, lastBgG, lastBgB, lastBgAlpha = th.bgR, th.bgG, th.bgB, alpha
        bgTex:SetColorTexture(th.bgR, th.bgG, th.bgB, alpha)
    end
    RebuildLines()
    gridFrame:Show()
    if entering then EM2.Util.PlayEntryFade(gridFrame) end
    C_Timer.After(0, function()
        if gridFrame and gridFrame:IsShown() then RebuildLines() end
    end)
end

function Grid.Hide()
    if not gridFrame then return end
    EM2.Util.StopEntryFade(gridFrame)
    gridFrame:Hide()
end

function Grid.IsShown()
    return gridFrame and gridFrame:IsShown() or false
end

function Grid.SetBgAlpha(v)
    v = max(0, min(0.85, v))
    SetBgAlpha(v)
    if bgTex then
        local th = T()
        lastBgR, lastBgG, lastBgB, lastBgAlpha = th.bgR, th.bgG, th.bgB, v
        bgTex:SetColorTexture(th.bgR, th.bgG, th.bgB, v)
    end
    ApplyGridVisibility()
    if gridFrame and gridFrame:IsShown() then RebuildLines() end
end

function Grid.SetGridStep(v)
    v = max(8, min(64, floor(v)))
    SetGridStep(v)
    if gridFrame and gridFrame:IsShown() then RebuildLines() end
end

function Grid.GetBgAlpha()    return GetBgAlpha() end
function Grid.GetGridStep()   return GetGridStep() end
function Grid.GetEnabled()    return GetGridEnabled() end
function Grid.SetEnabled(v)
    SetGridEnabled(v)
    if gridFrame then RebuildLines() end
end
function Grid.ToggleEnabled()
    local enabled = not GetGridEnabled()
    Grid.SetEnabled(enabled)
    return enabled
end
function Grid.Rebuild()       RebuildLines() end
