--- Runtime/MSUF_TextureRuntime.lua
--- Runtime bar texture refresh and deferred texture apply wrappers.
--- Shared texture runtime helpers with stable exported globals.
---
--- Texture selection/resolution happens elsewhere; this file applies the chosen
--- textures to existing unit frames, prediction bars, detached power bars, and
--- castbars, then schedules a UF apply commit when needed.

local addonName, MSUF = ...
local FILE = "Runtime/MSUF_TextureRuntime.lua"
MSUF.Textures = MSUF.Textures or {}

local type, tonumber = type, tonumber
local pairs = pairs

local ExportPublic = MSUF.ExportPublic
local Require, Optional = MSUF.Require, MSUF.Optional



local EnsureDBSafe = MSUF.Util.EnsureDBSafe

local function NormalizeScope(scope)
    scope = tostring(scope or ""):lower()
    if scope == "" or scope == "*" or scope == "shared" or scope == "global" or scope == "all" then return nil end
    if scope == "tot" or scope == "targetoftarget" then return "targettarget" end
    if scope == "focus_target" or scope == "focustargettarget" then return "focustarget" end
    if scope:match("^boss%d+$") then return scope end
    return scope
end

local function GroupKindsForScope(scope)
    scope = NormalizeScope(scope)
    if scope == "gf_party" or scope == "party" then return "party" end
    if scope == "gf_raid" or scope == "raid" then return "raid", "mythicraid" end
    if scope == "gf_mythicraid" or scope == "mythicraid" then return "mythicraid" end
    return nil
end

local function UnitFrameInScope(frame, scope)
    scope = NormalizeScope(scope)
    if not scope then return true end
    if GroupKindsForScope(scope) then return false end
    local unit = frame and (frame.MSUFUnitKey or frame.unit)
    if unit == scope then return true end
    local units = MSUF.UF.UnitsForConfigKey(scope)
    for i = 1, #(units or {}) do
        if units[i] == unit then return true end
    end
    return false
end

local function ForEachUnitFrame(fn, scope)
    local UF = MSUF and MSUF.UF
    local frames = UF and UF.frames
    if type(frames) ~= "table" then return end
    for _, frame in pairs(frames) do
        if frame and UnitFrameInScope(frame, scope) then fn(frame) end
    end
end

--- Profile/menu texture changes can arrive in bursts. Defer the final UF dirty
--- apply so multiple setters collapse into one engine commit.


local ScheduleApplyCommit = MSUF.Require("MSUF_UF_ScheduleApplyCommit", FILE)

local _iterState = {}
local PREDICTION_REFRESH_ELEMENTS = { "Prediction", "Alpha" }

-- The unit-frame engine (Libs/MSUFUnitFrames, UnitFrames/Engine) and the group
-- runtime load after this file on every client; these helpers run only once the
-- addon has loaded, so they call the engine directly.
local function RefreshPredictionElements(reason, scope, skipUnitFrames)
    return MSUF.UF.RefreshPredictionBars(scope, reason or "MSUF2_ABSORB_TEXTURE", skipUnitFrames) or false
end

-- Rounded unit frames repaint their bars after a global texture change.
local function ApplyRoundedUnitframes(scope)
    if not NormalizeScope(scope) and MSUF.PublicGlobals.MSUF_RoundedUF_Active == true then
        local applyRounded = Optional("MSUF_RoundedUF_OnApplyAll")
        if type(applyRounded) == "function" then
            applyRounded()
        end
    end
end

local function RefreshGroupBarVisuals(scope)
    local kindA, kindB = GroupKindsForScope(scope)
    local normalized = NormalizeScope(scope)
    local GF = MSUF.GF
    local refreshed = false
    if kindA then
        refreshed = GF.RefreshVisuals(kindA, GF.DIRTY_VISUAL) or refreshed
        if kindB then refreshed = GF.RefreshVisuals(kindB, GF.DIRTY_VISUAL) or refreshed end
    elseif not normalized then
        refreshed = GF.RefreshVisuals(nil, GF.DIRTY_VISUAL) or refreshed
    end
    return refreshed
end

local function _ApplyTexCached(sb, tex)
    if not sb or not tex then return false end
    -- Full frame applies paint through the element cache. A preset switch can
    -- therefore leave the global cache at an older texture.
    if sb.MSUF_cachedStatusbarTexture ~= tex or sb._msufTexture ~= tex then
        sb:SetStatusBarTexture(tex)
        sb.MSUF_cachedStatusbarTexture = tex
        sb._msufTexture = tex
        sb._msufAlphaStatusTextureObject = nil
        sb._msufGFStatusBarTextureWidget = nil
        return true
    end
    return false
end

local function _Iter_ApplyAllBarTex(f)
    local S = _iterState
    local spec = f and f.MSUFSpec
    local hpTex = (spec and spec.health and spec.health.texture) or (spec and spec.texture) or S.texHP
    local healthTextureChanged = _ApplyTexCached(f.hpBar, hpTex)
    S.applyBg(f)

    -- The compiler owns the full power-texture precedence (global bars value ->
    -- Class Resources detached art -> per-unit override), so the finished spec
    -- value is authoritative for every unit. This pass therefore needs no
    -- detached/Player special case and no second texture-key resolve.
    local pbTex = (spec and spec.power and spec.power.texture) or (spec and spec.texture) or hpTex
    -- ROUND/CRYSTAL/ORB use fixed fill art owned by the Power element. A global
    -- statusbar refresh must not replace that art with the rectangular bar media.
    local powerTextureChanged = false
    if not (f.targetPowerBar and f.targetPowerBar._msufPowerShapeActive == true) then
        powerTextureChanged = _ApplyTexCached(f.targetPowerBar, pbTex)
    end
    -- A swapped fill drops the Alpha element's cached texture object above;
    -- re-run the frame's alpha so the new fill gets its opacity now.
    if healthTextureChanged or powerTextureChanged then
        MSUF.UF.ApplyAlphaFrame(f, "MSUF_FORCE_UPDATE")
    end
end

--- Immediate refresh path used by the deferred wrapper and direct callers. Keep
--- this frame-iteration-only; it should not normalize profile texture keys.
local function UpdateAllBarTextures(scope, skipUnitFrames, skipCastbars)
    local kindA = GroupKindsForScope(scope)
    if kindA then
        -- GroupVisuals owns group health/power/bar media. A bar-texture apply
        -- therefore keeps the full visual mask; the narrow Prediction+Alpha
        -- follower is only sufficient for prediction/absorb-only refreshes.
        RefreshGroupBarVisuals(scope)
        return
    end

    -- Refresh the scoped specs before reading frame.MSUFSpec below. Prediction
    -- owns the same Health/Power config dependency, so doing it first gives the
    -- direct texture pass current data without a second deferred full apply.
    if not NormalizeScope(scope) then
        if skipUnitFrames ~= true then
            MSUF.UF.RefreshElements(nil, PREDICTION_REFRESH_ELEMENTS, "MSUF2_BAR_TEXTURE")
        end
        RefreshGroupBarVisuals(nil)
    else
        RefreshPredictionElements("MSUF2_BAR_TEXTURE", scope, skipUnitFrames)
    end

    if skipUnitFrames ~= true then
        local texHP = Require("MSUF_GetBarTexture", FILE)()
        if not texHP then return end

        _iterState.texHP = texHP
        _iterState.applyBg = Require("MSUF_ApplyBarBackgroundVisual", FILE)

        ForEachUnitFrame(_Iter_ApplyAllBarTex, scope)
    end
    ApplyRoundedUnitframes(scope)

    -- Castbars load after this file; a texture refresh during the core load
    -- leaves them to their own first apply.
    local updateCastbars = Optional("MSUF_UpdateCastbarTextures_Immediate") or Optional("MSUF_UpdateCastbarTextures")
    if skipCastbars ~= true and not NormalizeScope(scope) and updateCastbars then
        updateCastbars()
    end
    -- The class resources read the shared texture; they load after this file too.
    local refreshClassPower = not NormalizeScope(scope) and Optional("MSUF_ClassPower_RefreshTextures")
    if refreshClassPower then refreshClassPower() end
    MSUF.EventBus:Publish("CONFIG_APPLIED", "MSUF_UpdateAllBarTextures_Immediate")
end

local function UpdateAbsorbBarTextures(scope)
    local refreshed = RefreshPredictionElements("MSUF2_ABSORB_TEXTURE", scope)
    ApplyRoundedUnitframes(scope)
    return refreshed
end

MSUF.MSUF_UpdateAbsorbBarTextures = UpdateAbsorbBarTextures
ExportPublic("MSUF_UpdateAbsorbBarTextures", UpdateAbsorbBarTextures)
MSUF.MSUF_UpdateAllBarTextures = UpdateAllBarTextures
ExportPublic("MSUF_UpdateAllBarTextures", UpdateAllBarTextures)
--- Deprecated compatibility alias: the unprefixed global predates the MSUF_
--- prefix and may still be called by user scripts. MSUF itself never reads it;
--- it is only claimed while no other addon owns that name.
if rawget(_G, "UpdateAllBarTextures") == nil then
    ExportPublic("UpdateAllBarTextures", UpdateAllBarTextures)
end
MSUF.Compat = MSUF.Compat or {}
MSUF.Compat.DeprecatedAliases = MSUF.Compat.DeprecatedAliases or {}
MSUF.Compat.DeprecatedAliases.UpdateAllBarTextures = "MSUF_UpdateAllBarTextures_Immediate"

local function DetachedPowerBarRefreshTextures()
    -- The detached Player bar has no dedicated texture keys anymore; the
    -- compiled spec owns the full power-texture precedence, so a plain
    -- player-scoped refresh repaints everything.
    UpdateAllBarTextures("player")
end
MSUF.MSUF_DetachedPowerBar_RefreshTextures = DetachedPowerBarRefreshTextures
ExportPublic("MSUF_DetachedPowerBar_RefreshTextures", DetachedPowerBarRefreshTextures)

if not Optional("MSUF_UpdateAllBarTextures_Immediate") then
    ExportPublic("MSUF_UpdateAllBarTextures_Immediate", UpdateAllBarTextures)
    --- A unit scope marks its frames dirty for the next UF apply commit. A
    --- global or group scope has no dirty-frame route, so it repaints on the
    --- next frame instead; a burst of calls collapses into one pass, and a
    --- global request covers every scoped one.
    local deferredAll, deferredScopes = false, {}
    local function FlushDeferredBarTextures()
        if deferredAll then
            deferredAll = false
            for scope in pairs(deferredScopes) do deferredScopes[scope] = nil end
            UpdateAllBarTextures(nil)
            return
        end
        for scope in pairs(deferredScopes) do
            deferredScopes[scope] = nil
            UpdateAllBarTextures(scope)
        end
    end
    local ScheduleOnce = MSUF.Scheduler.ScheduleOnce
    ExportPublic("MSUF_UpdateAllBarTextures", function(scope)
        MSUF.EventBus:Publish("CONFIG_APPLIED", "MSUF_UpdateAllBarTextures")
        local normalized = NormalizeScope(scope)
        if normalized and not GroupKindsForScope(normalized) then
            MSUF.UF.MarkDirty(normalized)
            ScheduleApplyCommit()
            return
        end
        if normalized then deferredScopes[normalized] = true else deferredAll = true end
        ScheduleOnce("MSUF_BAR_TEXTURES_DEFERRED", FlushDeferredBarTextures)
    end)
end

if MSUF then
    MSUF.MSUF_UpdateAllBarTextures = UpdateAllBarTextures
end

local function MSUF_UpdateAbsorbDisplayMode(mode)
    EnsureDBSafe()
    local db = MSUF_DB
    local g = db and db.general
    if not g then return end
    mode = tonumber(mode or g.absorbTextMode) or 2
    if mode == 1 or mode == 4 then
        g.absorbTextMode = 1
        g.enableAbsorbBar = false
    else
        g.absorbTextMode = 2
        g.enableAbsorbBar = true
    end
    g.showTotalAbsorbAmount = false
end

MSUF.MSUF_UpdateAbsorbDisplayMode = MSUF_UpdateAbsorbDisplayMode
ExportPublic("MSUF_UpdateAbsorbDisplayMode", MSUF_UpdateAbsorbDisplayMode)

MSUF.Textures.UpdateAllBarTextures = UpdateAllBarTextures
MSUF.Textures.UpdateAbsorbBarTextures = UpdateAbsorbBarTextures
