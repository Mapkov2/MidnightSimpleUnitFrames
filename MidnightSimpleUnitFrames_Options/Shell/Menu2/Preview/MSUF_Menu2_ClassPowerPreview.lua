--- Class Resources preview support: the two preview switches the editor binds (Specs/MSUF_Menu2_Specs_Power.lua),
--- the preview class token, and the container geometry the unit frame preview draws the class resource with.
--- The page-only mini preview that used to live here is gone; Edit Mode owns movement.
local MSUF = select(2, ...)
MSUF = MSUF or {}
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Menu2/ClassPowerPreview")
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local Preview = M.ClassPowerStackPreview or {}
M.ClassPowerStackPreview = Preview
local CPPreview = M.ClassPowerPreview or {}
local NormalizeControlPath = M.NormalizeControlPath
local function PreviewControlMeta(ctx, semanticPath, classification, exact)
    local pageKey = NormalizeControlPath((ctx and ctx.key) or M.activeKey or "classpower")
    if pageKey == "" then pageKey = "classpower" end
    local path = NormalizeControlPath(semanticPath)
    local identity = pageKey .. ".class-power-preview." .. path
    local meta = {
        controlId = "menu2." .. identity,
        identityKey = identity,
        controlPath = identity:gsub("%.", "/"),
        pageKey = pageKey,
        classification = classification or "ephemeral",
    }
    if meta.classification == "ephemeral" then meta.ephemeral = true end
    if type(exact) == "table" then
        for key, value in pairs(exact) do meta[key] = value end
    end
    return meta
end
local PREVIEW_SETTINGS = {
    guides = { "layer.guides", "Guides preview layer", "general.classPowerPreviewGuidesEnabled" },
    animate = { "animation.toggle", "Animate Preview", "general.classPowerPreviewAnimate" },
}
local GetEffectiveCooldownFrame = MSUF.Require("MSUF_GetEffectiveCooldownFrame", "Menu2/ClassPowerPreview")
local function EnsureDB()
    return M.EnsureDB()
end
--- A saved-variables section of the active profile, created on first use.
local function Section(name)
    local db = EnsureDB()
    db[name] = db[name] or {}
    return db[name]
end
-- The two preview switches the editor's row specs (Specs/MSUF_Menu2_Specs_Power.lua) bind. The frame preview draws the class
-- resource, so each one shows and sets the state of that preview; its saved flag is only kept in step for the profile.
Preview.Settings, Preview.Meta = PREVIEW_SETTINGS, PreviewControlMeta
function Preview.GuidesEnabled() return MSUF.UFPreviewViewChrome.PreviewGuidesEnabled() end
function Preview.SetGuidesEnabled(enabled)
    Section("general").classPowerPreviewGuidesEnabled = enabled == true
    MSUF.UFPreviewViewChrome.SetPreviewGuidesEnabled(enabled == true)
    MSUF.UFPreview.RequestRefresh("UNIT_PREVIEW_LAYER")
end
local function AnimateCommand()
    local box = MSUF.UFPreview.active
    local button = box and box.animateCombatButton
    return button and button._msuf2CommandAction, box
end
function Preview.Animating()
    local command = AnimateCommand()
    return command ~= nil and command.get()
end
function Preview.SetAnimating(enabled)
    Section("general").classPowerPreviewAnimate = enabled == true
    local command, box = AnimateCommand()
    if not command then return end
    -- As on the button: a still sample scene ends first.
    if box.ClearExample then box.ClearExample() end
    command.set(enabled == true)
end
local PREVIEW_CLASS_BY_PREFIX = { deathknight = "DEATHKNIGHT", demonhunter = "DEMONHUNTER", druid = "DRUID", evoker = "EVOKER", hunter = "HUNTER",
    mage = "MAGE", monk = "MONK", paladin = "PALADIN", priest = "PRIEST", rogue = "ROGUE", shaman = "SHAMAN", warlock = "WARLOCK", warrior = "WARRIOR" }
-- The spec's own class token, upper-cased, when it names one.
local function SpecToken(spec)
    local token = spec and (spec.classToken or spec.class)
    return token and tostring(token):upper() or nil
end
local function PreviewClassToken(spec)
    local token = SpecToken(spec)
    if token then return token end
    local prefix = spec and tostring(spec.key or ""):match("^([^_]+)")
    token = prefix and PREVIEW_CLASS_BY_PREFIX[prefix]
    if token then return token end
    return M.GetClassPowerPreviewClassToken()
end

CPPreview.ClassForSpec = PreviewClassToken
--- A Cooldown Manager viewer by frame name: the effective (relocated) frame first, then the global.
local function CooldownFrame(frameName)
    return GetEffectiveCooldownFrame(frameName) or _G[frameName]
end
--- Plain rectangles of the shown Cooldown Manager viewers, placed relative to the live player frame when
--- there is one (the scene sizes and anchors the container from these like the live layout does).
local CDM_VIEWERS = { "EssentialCooldownViewer", "UtilityCooldownViewer", "BuffIconCooldownViewer" }
function CPPreview.ProjectCooldowns(out)
    local player = MSUF.UF.GetFrame and MSUF.UF.GetFrame("player")
    local pe = player and player.GetEffectiveScale and tonumber(player:GetEffectiveScale())
    local px, py
    if pe and pe > 0 and player.GetCenter then px, py = player:GetCenter() end
    local any
    for i = 1, #CDM_VIEWERS do
        local name = CDM_VIEWERS[i]
        local frame = CooldownFrame(name)
        if frame and frame.IsShown and frame:IsShown() and (tonumber(frame:GetWidth()) or 0) > 0 then
            local entry = out[name]
            if not entry then
                entry = {}
                out[name] = entry
            end
            any = true
            local ve = tonumber(frame:GetEffectiveScale()) or 1
            entry.width, entry.height = frame:GetWidth(), frame:GetHeight()
            entry.scale = px and ve / pe or tonumber(frame:GetScale()) or 1
            local vx, vy = frame:GetCenter()
            if px and vx and vy and ve > 0 then
                entry.x, entry.y = (vx * ve - px * pe) / ve, (vy * ve - py * pe) / ve
            else
                entry.x, entry.y = nil, nil
            end
        else
            out[name] = nil
        end
    end
    return any and out or nil
end
--- Width of the class resource container on a player frame `frameW` wide, by the
--- live rule (ClassPower Layout.ResolveWidth): the pip auto-fit, a Cooldown
--- Manager viewer's scaled width, the custom width, else the frame width less
--- the engine's inset. Unclamped like the live container; the unit preview
--- clamps it for its own canvas. `nativeBar` is a Warrior-style
--- bar that never takes a pip shape.
function CPPreview.ContainerWidth(bars, frameW, height, segCount, nativeBar)
    local scene = CPPreview._widthScene
    if not scene then
        local parent = PixelLayoutRegion(CreateFrame("Frame"))
        parent:Hide()
        scene = { opts = { sample = {} }, root = { parent = parent } }
        scene.frame = MSUF.UF.PreviewSurfaces.ClassPower.Create(scene)
        CPPreview._widthScene = scene
    end
    scene.config.bars = bars
    scene.frame:SetSize(frameW, 40)
    return scene.layout.MeasureWidth(scene.frame, segCount, height, nativeBar and "WHIRLWIND" or nil)
end

--- Distance of the container's left edge from the player frame (ClassPower
--- Layout.Position); the Offset X setting comes on top.
function CPPreview.ContainerInsetX(bars)
    local _, insetX = MSUF.UF.Shared.ClassPowerFrameInsets(bars and bars.classPowerWidthMode or "player")
    return insetX
end
