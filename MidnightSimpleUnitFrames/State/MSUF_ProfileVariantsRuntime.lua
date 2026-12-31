-- Context changes share the existing full-profile apply order and combat gate.
-- With no configured variants there is no context-event subscription or timer.
local _, MSUF = ...
local Variants = MSUF.ProfileVariants
local driver, signature
-- Only the conditions the entries use subscribe; nothing is allocated per event.
local LOCATION_EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE" }
local DISPLAY_EVENTS = { "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "PLAYER_ENTERING_WORLD" }
local INPUT_EVENTS = { "INPUT_DEVICE_INTERFACE_TRANSITION", "PLAYER_ENTERING_WORLD" }
local SPEC_EVENTS = { "PLAYER_ENTERING_WORLD", "PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED" }
local function Subscribe(list)
    for _,event in ipairs(list) do
        if MSUF.Client.SupportsEvent(event) then driver:RegisterEvent(event) end
    end
end
local function Enabled()
    local schema=MSUF_DB and MSUF_DB.profileVariants
    return type(schema)=="table" and type(schema.entries)=="table" and #schema.entries>0
end
local function DeferApply(refresh)
    if Variants.regenPending and not refresh then return end
    Variants.regenPending = true
    MSUF.ProfileRuntime.regenPending = true
    if driver and not refresh then
        driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        Variants.RefreshEvents()
    end
end
function Variants.RequestApply(reason, force)
    if Variants.IsRecording and Variants.IsRecording() then return end
    if not Enabled() and not Variants.IsMaterialized(MSUF_DB) then return end
    if InCombatLockdown() then
        DeferApply()
        return
    end
    local db=MSUF_DB
    if type(db)~="table" or (not force and signature==Variants.MatchSignature(db)) then return end
    MSUF.ProfileRuntime.Apply(reason or "PROFILE_VARIANT_CONTEXT",false)
end
local function Event(_,event,unit)
    if event=="PLAYER_REGEN_ENABLED" then
        if not Variants.regenPending or InCombatLockdown() then return end
        driver:UnregisterEvent(event)
        Variants.regenPending = nil
        if not MSUF.ProfileRuntime.HasPendingApply() then
            MSUF.ProfileRuntime.ApplyAfterCombat(Variants.RequestApply, event)
        end
        return
    end
    if event=="PLAYER_LOGOUT" then
        if MSUF_DB == nil then return end
        -- The overlay and an unsaved recording come off the profile first,
        -- MSUF settings before any provider (Suite) code: an error in a later
        -- step must never save an overlay or a recording as the base.
        Variants.Restore()
        if Variants.CancelRecording then Variants.CancelRecording(false,true) end
        if MSUF.ProfileSync then MSUF.ProfileSync.Flush() end
        return
    end
    if event=="PLAYER_SPECIALIZATION_CHANGED" and unit~="player" then return end
    Variants.RequestApply(event)
end
function Variants.RefreshEvents()
    local enabled=Enabled()
    if not enabled and not driver and not Variants.regenPending then return end
    if not driver then driver=CreateFrame("Frame")
        driver:SetScript("OnEvent",Event) end
    driver:UnregisterAllEvents()
    if Variants.regenPending then driver:RegisterEvent("PLAYER_REGEN_ENABLED") end
    if enabled then
        local location,spec,display,input=Variants.ConditionKinds(MSUF_DB)
        if location then Subscribe(LOCATION_EVENTS) end
        if spec then Subscribe(SPEC_EVENTS) end
        if display then Subscribe(DISPLAY_EVENTS) end
        if input and MSUF.Client.IsForever then Subscribe(INPUT_EVENTS) end
        driver:RegisterEvent("PLAYER_LOGOUT")
    end
end
function Variants.ResolveCurrent()
    if Variants.IsRecording and Variants.IsRecording() then return true end
    if InCombatLockdown() then
        if Enabled() or Variants.IsMaterialized(MSUF_DB) then
            DeferApply(true)
        elseif driver then
            Variants.RefreshEvents()
        end
        return false
    end
    local db=MSUF_DB
    if type(db)~="table" then return false end
    Variants.Restore()
    local context=Variants.Context(db)
    local result,err=Variants.Resolve(db,context)
    if err then MSUF.Chat("warn","Your profile variants could not be applied (%s).",MSUF.Translate(tostring(err))) end
    signature=Variants.MatchSignature(db)
    Variants.RefreshEvents()
    return result,err
end
function Variants.Replace(db,schema)
    if type(db)~="table" then return false,"invalid profile" end
    if Variants.IsRecording and Variants.IsRecording() then return false,"finish editing the variant first" end
    if InCombatLockdown() then return false,"profile variants cannot be edited in combat" end
    local clean,err=Variants.ValidateForProfile(db,schema)
    if schema~=nil and not clean then return false,err end
    if db==MSUF_DB then Variants.Restore() end
    if Variants.NoteAuraVariantEdit then Variants.NoteAuraVariantEdit(db, clean) end
    db.profileVariants=clean
    if db==MSUF_DB then
        -- Reusing a deleted name must not reactivate its old selection.
        local manual, equipped = Variants.GetSelection()
        local keepManual = manual and clean and Variants.Find(db, manual) and manual
        local keepEquipped = equipped and clean and Variants.Find(db, equipped) and equipped
        if keepManual ~= manual or keepEquipped ~= equipped then
            Variants.ExchangeSelection(keepManual, keepEquipped)
        end
        signature=nil
        MSUF.ProfileRuntime.Apply("PROFILE_VARIANTS_EDIT",false)
    end
    return true
end
