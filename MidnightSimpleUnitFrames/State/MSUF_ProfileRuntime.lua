--- Applies an active profile to runtime owners, after the full core TOC loads.
--- Profile storage/import code calls Apply after committing the new DB.
local _, MSUF = ...
local pendingApply, deferFrame

--- Active profile identity. Profile storage calls BeforeMutation right before
--- it switches, resets, renames, deletes or imports into the active profile,
--- which bumps the generation: a snapshot taken before the mutation never
--- matches afterwards, even when the table and the name stay the same (an
--- import). Undo history and the Edit Mode session snapshot carry an Identity()
--- stamp and refuse a restore that IsCurrentIdentity() rejects, so a restore
--- only ever writes back into the profile it was taken from.
local profileGeneration, restoredGeneration = 0, nil

local function MSUF_ProfileIO_Identity()
    return { name = _G.MSUF_ActiveProfile, db = _G.MSUF_DB, generation = profileGeneration }
end

local function MSUF_ProfileIO_IsCurrentIdentity(identity)
    return type(identity) == "table" and identity.generation == profileGeneration
        and identity.db == _G.MSUF_DB and identity.name == _G.MSUF_ActiveProfile
end

--- Runs before the active profile table or its contents are replaced: an open
--- MSUF Edit Mode session ends against the profile it edited.
local function MSUF_ProfileIO_BeforeActiveProfileMutation(restoreGeneration)
    local menu = MSUF.MSUF2
    if menu and menu.CloseColorPickerForProfileChange then menu.CloseColorPickerForProfileChange() end
    if menu and menu.CloseQuickSetupForProfileChange then menu.CloseQuickSetupForProfileChange() end
    local previous = profileGeneration
    profileGeneration, restoredGeneration = previous + 1, restoreGeneration
    local auras = MSUF.MSUF_Auras3
    -- In combat auras apply the new profile at combat end; lanes compiled
    -- meanwhile keep the current icon look (Auras3/MSUF_Auras3_IconSkins.lua).
    if auras and auras.IconSkins then auras.IconSkins.FreezeProfile() end
    if auras and auras.BumpRuntimeConfig then auras.BumpRuntimeConfig() end
    local em2 = _G.MSUF_EM2
    local state = type(em2) == "table" and em2.State or nil
    if type(state) == "table" and type(state.ExitForProfileChange) == "function" then
        state.ExitForProfileChange()
    end
    return previous
end

--- After the mutation the Menu2 history is rebased onto the new profile. The
--- history refuses while combat locks configuration; the next apply retries,
--- and every restore path refuses a snapshot of another profile meanwhile.
local function MSUF_ProfileIO_RebaseHistory()
    local history = MSUF.History
    local rebase = type(history) == "table" and history.RebaseHistoryForProfileChange or nil
    local origin = restoredGeneration
    restoredGeneration = nil
    if type(rebase) == "function" then rebase(origin) end
end

local function MSUF_ProfileIO_SafeMSUFScale()
    local g = type(MSUF_DB) == "table" and type(MSUF_DB.general) == "table" and MSUF_DB.general or nil
    local scale = tonumber(g and g.msufUiScale) or 1
    if scale < 0.25 then
        scale = 1
    elseif scale > 2.0 then
        scale = 2.0
    end
    return scale
end
local function MSUF_ProfileIO_RunFrameScaleApply()
    _G.MSUF_ApplyMsufScale(MSUF_ProfileIO_SafeMSUFScale())
end
local function MSUF_ProfileIO_ApplyCastbarRuntime(reason)
    MSUF.PublicGlobals.MSUF_Castbars_OnSettingsChanged(reason, true, true)
    MSUF.PublicGlobals.MSUF_ApplyAllCastbarsAndSync(true)
end

--- The coordinated UF apply already owns unit-frame text, while the explicit
--- class-power/castbar passes below own their fonts. Keep one font-runtime pass
--- for external consumers and Auras3. Imports refresh their aura payload before
--- this hook, so they skip the otherwise required profile-switch aura refresh.
local function MSUF_ProfileIO_ApplyExternalFontFollowers(skipAuras)
    MSUF.PublicGlobals.MSUF_UpdateAllFonts_Immediate(nil, true, true, true, skipAuras == true)
end

local MSUF_ProfileIO_PostProfileRuntimeApply
local function MSUF_ProfileIO_CheckLocaleReload()
    local namespace = _G.MSUF_NS or _G.MSUF
    if not (namespace and type(namespace.SetLocale) == "function") then return false end
    local configured = type(namespace.ResolveConfiguredLocale) == "function"
        and namespace.ResolveConfiguredLocale(_G.MSUF_DB)
        or (_G.GetLocale and _G.GetLocale())
    local _, reloadRequired = namespace.SetLocale(configured)
    if reloadRequired ~= true then return false end

    local isOptionsLoaded = MSUF.PublicGlobals and MSUF.PublicGlobals.MSUF_IsOptionsLoaded
    local menu = (not isOptionsLoaded or isOptionsLoaded() == true) and (namespace.MSUF2 or _G.MSUF2) or nil
    if menu and type(menu.ShowLocaleReloadRequired) == "function" then
        menu.ShowLocaleReloadRequired()
    else
        MSUF.Chat("warn", "Menu language changed with the profile. Reload the UI to apply it.")
    end
    return true
end
local function MSUF_ProfileIO_InCombatLockdown()
    return _G.InCombatLockdown()
end

--- One fanout point after profile mutations. If protected frame work is unsafe
--- in combat, the expensive/restricted part is deferred but cheap visual state
--- such as scale and Blizzard-frame ownership is still nudged immediately.
local function MSUF_ProfileIO_DeferPostProfileRuntimeApply(reason, applyAll)
    if not MSUF_ProfileIO_InCombatLockdown() then
        return false
    end
    MSUF.ProfileRuntime.regenPending = true
    pendingApply = {
        reason = reason or "PROFILE_APPLY",
        applyAll = applyAll == true,
    }
    local f = deferFrame
    if not f then
        f = _G.CreateFrame("Frame")
        deferFrame = f
        f:SetScript("OnEvent", function(self, event)
            if event ~= "PLAYER_REGEN_ENABLED" then return end
            if MSUF_ProfileIO_InCombatLockdown() then return end
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            local pending = pendingApply
            pendingApply = nil
            if pending then
                MSUF.ProfileRuntime.ApplyAfterCombat(MSUF_ProfileIO_PostProfileRuntimeApply, pending.reason, pending.applyAll)
            end
        end)
    end
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    MSUF.UF.DisableBlizzardFrames()
    MSUF_ProfileIO_RunFrameScaleApply()
    return true
end
-- Frame shutdown lasts until reload. A nested Suite variant apply or a staged
-- import must not stop systems or change the locale before the final decision.
local importDepth, pendingEffects, importEffects = 0, false, {}
local function CommitSelection()
    if not pendingEffects or importDepth > 0 or MSUF.ProfileRuntime.PendingSelection() then return end
    pendingEffects = false
    if pendingApply then return end -- the existing combat driver owns the final apply
    MSUF.Lifecycle.ApplyProfileSystems()
    MSUF_ProfileIO_RebaseHistory()
    MSUF_ProfileIO_CheckLocaleReload()
end

--- Runtime dependency order after a profile becomes active. The sequence
--- below is the only place this order is written down; each step assumes the
--- earlier ones already ran on the new MSUF_DB:
---   1. Blizzard frame ownership, then the MSUF frame scale.
---   2. Small profile-scoped switches (target sounds, NSRT nicknames) and the
---      external Edit Mode adapters (Ellesmere, Grid2, Details, Dominos,
---      Danders, Blizzard).
---   3. Cached-view invalidation: group-frame conf cache, number-format
---      upvalues, unit-frame compiled configs. These must precede any rebuild
---      or the rebuild reads the previous profile's cached tables.
---   4. The coordinated unit-frame apply, then modules, group frames, class power,
---      embedded power bar layout, castbars, font followers, external icon skins.
---   5. An open MSUF Edit Mode, whose popups and previews read the frames.
---   6. Locale reload check last, because it may prompt a UI reload.
--- Do not reorder or rename the string-named globals here without checking
--- every consumer: providers load later in the core TOC and are required.
MSUF_ProfileIO_PostProfileRuntimeApply = function(reason, applyAll)
    MSUF.Castbars.Config.Invalidate()
    reason = reason or "PROFILE_APPLY"
    if MSUF_ProfileIO_DeferPostProfileRuntimeApply(reason, applyAll) then
        return
    end
    pendingEffects = importDepth > 0 or MSUF.ProfileRuntime.PendingSelection() ~= nil
    if not pendingEffects then MSUF.Lifecycle.ApplyProfileSystems() end
    -- Imports schedule their own aura work once the final settings are committed.
    local auras = MSUF.MSUF_Auras3
    if applyAll ~= true and auras and auras.QueueProfileRefresh then auras.QueueProfileRefresh() end
    if not pendingEffects then MSUF_ProfileIO_RebaseHistory() end
    if MSUF.ProfileVariants then MSUF.ProfileVariants.ResolveCurrent() end
    if MSUF.ProfileSync then MSUF.ProfileSync.Activate()
        MSUF.ProfileSync.RefreshEvents() end
    MSUF.UF.DisableBlizzardFrames()
    MSUF.Require("MSUF_ApplyCurrentProfileGlobalUiScale", "State/MSUF_ProfileRuntime.lua")()
    MSUF_ProfileIO_RunFrameScaleApply()
    MSUF.PublicGlobals.MSUF_TargetSoundDriver_ApplySetting()
    _G.MSUF_NSRTNicknames_ApplySetting()
    local activeGeneral = _G.MSUF_DB and _G.MSUF_DB.general
    if MSUF.Client.SupportsEllesmereEditMode then
        _G.MSUF_EllesmereEditMode_SetEnabled(not (type(activeGeneral) == "table" and activeGeneral.ellesmereEditModeIntegration == false))
    end
    MSUF.PublicGlobals.MSUF_Grid2EditMode_SetEnabled(not (type(activeGeneral) == "table" and activeGeneral.grid2EditModeIntegration == false))
    MSUF.PublicGlobals.MSUF_DetailsEditMode_SetEnabled(not (type(activeGeneral) == "table" and activeGeneral.detailsEditModeIntegration == false))
    MSUF.PublicGlobals.MSUF_DominosEditMode_SetEnabled(not (type(activeGeneral) == "table" and activeGeneral.dominosEditModeIntegration == false))
    MSUF.PublicGlobals.MSUF_DandersEditMode_SetEnabled(not (type(activeGeneral) == "table" and activeGeneral.dandersEditModeIntegration == false))
    if MSUF.Client.SupportsBlizzardEditMode then
        MSUF.PublicGlobals.MSUF_BlizzardEditMode_SetEnabled(not (type(activeGeneral) == "table" and activeGeneral.blizzardEditModeIntegration == false))
        --- The stored Blizzard Edit Mode snapshot is not pushed here: it can be
        --- older than the live Blizzard layout. Only an import that carries it
        --- with the profiles-page opt-in on applies it (MSUF_Profiles.lua).
    end
    --- Group-frame config tables are cached by identity. Drop those references
    --- before the runtime rebuild reads the newly active profile root.
    MSUF.PublicGlobals.MSUF_GF_InvalidateConfCache()
    -- Compiled aura configs notice no change of settings on their own. A profile variant announces none, so without this
    -- the live auras keep the old icon look, and the Edit Mode previews the old place and size.
    if auras then auras.BumpRuntimeConfig() end

    --- The number-abbreviation style is held as an upvalue in every text
    --- consumer, so it must be re-resolved from the new profile before the
    --- rebuild below formats anything.
    MSUF.NumberFormat.Refresh()
    if MSUF.MinimapButton then MSUF.MinimapButton.RefreshProfileBinding() end
    if MSUF.GameMenu then MSUF.GameMenu.RefreshProfileBinding() end
    if MSUF.MenuSkin then MSUF.MenuSkin.Refresh() end
    MSUF.Tooltips.Refresh()
    MSUF.Highlight.Refresh()
    MSUF.MSUF_ApplyGameplayVisuals()
    if MSUF.TooltipSpellIDs then
        MSUF.TooltipSpellIDs.Apply()
        MSUF.TooltipSpellIDs.ApplyCasterNames()
    end

    local UF = MSUF and MSUF.UF
    local metadata = UF and UF.Metadata
    local coordinatedApplyMask = metadata and metadata.coordinatedApplyMask
    _G.MSUF_UFCore_NotifyConfigChanged(nil, true, true, reason, coordinatedApplyMask)
    MSUF.PublicGlobals.MSUF_ApplyModules()
    if MSUF.SwingTimer then MSUF.SwingTimer.Apply() end
    MSUF.PublicGlobals.MSUF_GF_RebuildAll()
    _G.MSUF_ClassPower_Apply({ full = true, cdm = true })
    MSUF.PublicGlobals.MSUF_ApplyPowerBarEmbedLayout_All()
    MSUF_ProfileIO_ApplyCastbarRuntime(reason)
    MSUF_ProfileIO_ApplyExternalFontFollowers(applyAll == true)
    if MSUF.ProfileFields and MSUF.ProfileFields.ApplyExternal then MSUF.ProfileFields.ApplyExternal(reason) end
    -- Icon skins painted outside the aura runtime (MSUF_HostAPI.GetIconSkins)
    -- follow the new profile's default skin.
    if auras and auras.IconSkins then auras.IconSkins.NotifyChanged("profile") end
    -- A profile variant changes settings under a running Edit Mode. An open popup writes all its boxes back with the
    -- next edit, so it has to show the settings that are active now, also in the box the cursor stands in.
    MSUF.EditModeController.QuickPopup.DiscardFocusedEdits()
    MSUF.EditModeController.RefreshAfterHistoryRestore(reason)
    if not pendingEffects then MSUF_ProfileIO_CheckLocaleReload() end
end

-- What an import changes outside its new profile: only the one that is still in use at the final decision keeps it.
local function RunImportEffect(_, effect)
    if effect.name == _G.MSUF_ActiveProfile then effect.run() end
end

local REGEN_TURN = { true }
local function RunRegenApply(_, _, apply, ...)
    apply(...)
end

MSUF.ProfileRuntime = {
    -- A full apply also resolves the variant, whichever driver receives regen first.
    HasPendingApply = function() return pendingApply ~= nil end,
    ApplyAfterCombat = function(apply, ...)
        -- Let the client report a failed apply without stranding the shared regen gate.
        MSUF.RunEach(REGEN_TURN, RunRegenApply, apply, ...)
        local runtime = MSUF.ProfileRuntime
        if pendingApply or (MSUF.ProfileVariants and MSUF.ProfileVariants.regenPending) then return end
        runtime.regenPending = nil
        local resume = runtime.resumeArenaPrep
        if resume then
            runtime.resumeArenaPrep = nil
            resume()
        end
    end,
    CommitSelection = CommitSelection,
    AfterImport = function(run)
        if importDepth == 0 then return run() end
        importEffects[#importEffects + 1] = { name = _G.MSUF_ActiveProfile, run = run }
    end,
    BeginProfileImport = function()
        local outer = importDepth
        importDepth = outer + 1
        return outer
    end,
    EndProfileImport = function(outer)
        importDepth = outer
        if outer == 0 and importEffects[1] then
            local effects = importEffects
            importEffects = {}
            MSUF.RunEach(effects, RunImportEffect)
        end
        CommitSelection()
    end,
    Apply = MSUF_ProfileIO_PostProfileRuntimeApply,
    BeforeMutation = MSUF_ProfileIO_BeforeActiveProfileMutation,
    Identity = MSUF_ProfileIO_Identity,
    IsCurrentIdentity = MSUF_ProfileIO_IsCurrentIdentity,
}
