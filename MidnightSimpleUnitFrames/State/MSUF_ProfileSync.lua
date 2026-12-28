-- Profile synchronization is a cold-path delta transfer. Groups never subscribe
-- to gameplay events and never copy effective specialization/context overrides.
local _, MSUF = ...
local Fields, Variants, Sync = MSUF.ProfileFields, MSUF.ProfileVariants, {}
MSUF.ProfileSync = Sync
local baseline, activeName, logoutFrame
Sync.Modules = { "unitframes", "groupframes", "castbars", "colors", "auras", "resources", "gameplay" }
local modules = {}
for _,id in ipairs(Sync.Modules) do modules[id]=true end
-- Root ownership is shared with the variants (State/MSUF_ProfileFields.lua).
local roots = Fields.RootModules
-- profile.bars holds the class resource settings next to the unit frame bar
-- settings. Every key the Class Resources page writes there (and the class
-- resource colours of the Colors page) belongs to the Class Resources module;
-- a key a Unit Frames page also writes stays with Unit Frames. The list is
-- derived from the page sources by tools/tests/profile_sync_smoke.lua, which
-- fails while it is stale; `lua tools/tests/profile_sync_smoke.lua <repoRoot>
-- --write` rewrites it. Sync runs without the menu (logout, Edit Mode), so the
-- core keeps the list.
local RESOURCE_BAR_KEYS = {}
for key in ([[
altManaHeight altManaHideOOC altManaHideWhenEmpty altManaHideWhenFull altManaIndependentVisibility
altManaOffsetX altManaOffsetY altManaSmoothFill altManaTextAnchor altManaTextEnabled
altManaTextHidePercentSymbol altManaTextMode altManaTextOffsetX altManaTextOffsetY altManaTextSeparator
altManaTextSize altManaWidth altManaWidthMode arcaneWindowColor arcaneWindowSoulColor arcaneWindowText
arcaneWindowTextFrom arcaneWindowWarnColor arcaneWindowWarnLastGCD arcaneWindowWarnSeconds
chargedComboPointBgAlpha chargedComboPointBgMode classPowerAnchorToCooldown classPowerBearVisibility
classPowerBgAlpha classPowerBgTexture classPowerCasterVisibility classPowerCatVisibility classPowerColorByType
classPowerComboPointColorMode classPowerCooldownTopAnchor classPowerEmptyAlpha classPowerFillReverse
classPowerFilledAlpha classPowerFontSize classPowerFrameLevelOffset classPowerFullColorEnabled classPowerGap
classPowerHeight classPowerHideOOC classPowerHideWhenEmpty classPowerHideWhenFull
classPowerIndependentVisibility classPowerMoonkinVisibility classPowerOffsetX classPowerOffsetY
classPowerOutline classPowerShape classPowerShapeAlign classPowerShowPrediction classPowerShowText
classPowerSlotColorModes classPowerSmoothFill classPowerSyncPlayerPowerOOC classPowerTextAlign
classPowerTextLayer classPowerTextMode classPowerTextOffsetX classPowerTextOffsetY classPowerTexture
classPowerTickWidth classPowerWidth classPowerWidthMode druidBearResourceOrder1 druidBearResourceOrder2
druidCatResourceOrder1 druidCatResourceOrder2 druidCatResourceOrder3 druidFormResourceGap
druidFormResourceLayout guardianIronfurShowHashLines ignorePainColor ignorePainTimeMarker manaCostColor
manaGainPulse manaGainPulseColor manaRegenPause manaRegenPauseColor manaRegenSparkAlpha manaRegenSparkWidth
manaRegenStyle manaUpcomingCost playerHPBarAnchor playerHPBarBgAlpha playerHPBarBgTexture playerHPBarColorMode
playerHPBarEnabled playerHPBarFrameLevelOffset playerHPBarGap playerHPBarHeight playerHPBarHideOOC
playerHPBarHideWhenEmpty playerHPBarHideWhenFull playerHPBarIndependentVisibility playerHPBarOffsetX
playerHPBarOffsetY playerHPBarOrbSize playerHPBarOutline playerHPBarShape playerHPBarSmoothFill
playerHPBarTextLeftCustom playerHPBarTextCenterCustom playerHPBarTextRightCustom
playerHPBarTextCenter playerHPBarTextCenterHidePercentSymbol playerHPBarTextEnabled playerHPBarTextLeft
playerHPBarTextLeftHidePercentSymbol playerHPBarTextOffsetX playerHPBarTextOffsetY playerHPBarTextReverse
playerHPBarTextRight playerHPBarTextRightHidePercentSymbol playerHPBarTextSeparator playerHPBarTextSize
playerHPBarTexture playerHPBarUsePlayerText playerHPBarWidth playerHPBarWidthMode playerPowerHideOOC
playerPowerHideWhenEmpty playerPowerHideWhenFull playerPowerIndependentVisibility resourceExtraHeight
resourceExtraHideOOC resourceExtraIndependentVisibility resourceExtraOffsetX resourceExtraOffsetY
resourceExtraWidth resourceMarks runeShowTime showAltMana showArcaneWindow showChargedComboPoints
showClassPower showEbonMight showEleMaelstrom showGuardianIronfur showIgnorePain showShadowMana
showSweepingStrikes
]]):gmatch("%S+") do RESOURCE_BAR_KEYS[key] = true end
local function BarsOwner(key)
    if RESOURCE_BAR_KEYS[key] == true then return "resources" end
    return roots.bars
end
function Sync.Owner(path)
    -- A status preview belongs only to the open menu, including during a full sync.
    if path[2] == "stateIconsTestMode" and (path[1] == "general" or roots[path[1]] == "unitframes") then return end
    if Fields.ExternalOwner then local owner=Fields.ExternalOwner(path)
        if owner then return owner end end
    if path[1]=="bars" then return BarsOwner(path[2]) end
    if path[1]~="general" then return roots[path[1]] end
    local key=path[2]
    if type(key)~="string" or key:match("^_") then return end
    -- Menu/account integration preferences are local to each profile. The general
    -- key owner registry (State/MSUF_ProfileFields.lua) decides after the more
    -- specific runtime owners, except keys declared profile-local always stay local.
    if Fields.GeneralOwner(key)=="profile" then return end
    local lower=key:lower()
    if lower:find("classpower",1,true) or lower:find("resource",1,true) then return "resources" end
    if lower:find("aura",1,true) then return "auras" end
    return Fields.GeneralSyncOwner(key)
end
local function Report(message,detail)
    if detail==nil then return MSUF.Chat("warn",message) end
    MSUF.Chat("warn",message,MSUF.Translate(tostring(detail)))
end
-- Saved groups are repaired, never trusted and never allowed to block a
-- profile operation: an invalid group, member, module or exclusion is dropped,
-- a profile that no longer exists leaves its groups, and a profile module that
-- two groups claim stays with the first. S.Validate stays strict for edits.
local repairReported
local function Sanitize(groups)
    if type(groups)~="table" or getmetatable(groups) then return {},true end
    local profiles=MSUF_GlobalDB and MSUF_GlobalDB.profiles
    local clean,names,ownership,changed,completed={},{},{},false,false
    for key in pairs(groups) do
        if type(key)~="number" or key<1 or key>#groups or key~=math.floor(key) then changed=true end
    end
    for _,group in ipairs(groups) do
        local name=type(group)=="table" and group.name
        if #clean>=16 or type(name)~="string" or #name<1 or #name>64 or name:find("[%c]") or names[name]
            or type(group.members)~="table" or type(group.modules)~="table" or getmetatable(group) then
            changed=true
        else
            names[name]=true
            local out,count={name=name,members={},modules={},exclude={}},0
            for module,on in pairs(group.modules) do
                if on==true and (modules[module] or (type(module)=="string" and module:match("^suite:[%w_]+$"))) then
                    out.modules[module]=true
                else changed=true end
            end
            for member,on in pairs(group.members) do
                local keep=on==true and type(member)=="string" and #member>=1 and #member<=128 and count<64
                    and (type(profiles)~="table" or type(profiles[member])=="table")
                for module in pairs(out.modules) do
                    if keep and ownership[member] and ownership[member][module] then keep=false end
                end
                if keep then
                    count=count+1
                    out.members[member]=true
                    ownership[member]=ownership[member] or {}
                    for module in pairs(out.modules) do ownership[member][module]=true end
                else changed=true end
            end
            local exclusions=group.exclude
            if type(exclusions)=="table" then
                for key in pairs(exclusions) do
                    if type(key)~="number" or key<1 or key>#exclusions or key~=math.floor(key) then changed=true end
                end
                for _,path in ipairs(exclusions) do
                    if #out.exclude<512 and Fields.Path(path) then out.exclude[#out.exclude+1]=Fields.Copy(path) else changed=true end
                end
            elseif exclusions==nil then completed=true
            else changed=true end
            clean[#clean+1]=out
        end
    end
    return clean,changed,completed
end
-- The repaired list replaces the saved one, so callers that edit members
-- (rename/delete) edit the stored table.
local function Groups()
    local global=MSUF_GlobalDB and MSUF_GlobalDB.global
    if type(global)~="table" or global.profileSyncGroups==nil then return {} end
    local clean,changed,completed=Sanitize(global.profileSyncGroups)
    if not changed and not completed then return global.profileSyncGroups end
    -- A group saved before exclusions existed only gains its empty list; nothing
    -- was removed, so that completion stays silent.
    global.profileSyncGroups=clean
    if changed and not repairReported then
        repairReported=true
        Report("Saved profile sync groups had invalid entries; those entries were removed.")
    end
    return clean
end
function Sync.Validate(groups)
    if type(groups)~="table" or getmetatable(groups) or #groups>16 then return nil,"invalid sync groups" end
    local clean, names, ownership = {}, {}, {}
    for i,group in ipairs(groups) do
        if type(group)~="table" or type(group.name)~="string" or #group.name<1 or #group.name>64
            or group.name:find("[%c]") or names[group.name] then return nil,"invalid sync group name" end
        names[group.name]=true
        local out={name=group.name,members={},modules={},exclude={}}
        if type(group.members)~="table" or type(group.modules)~="table" then return nil,"invalid sync members" end
        local count=0
        for name,on in pairs(group.members) do
            if type(name)~="string" or #name<1 or #name>128 or on~=true then return nil,"invalid sync member" end
            count=count+1
            if count>64 then return nil,"too many sync members" end
            out.members[name]=true
        end
        for module,on in pairs(group.modules) do
            if (not modules[module] and not (type(module)=="string" and module:match("^suite:[%w_]+$"))) or on~=true then return nil,"invalid sync module" end
            out.modules[module]=true
            for name in pairs(out.members) do
                ownership[name]=ownership[name] or {}
                if ownership[name][module] then return nil,"profile module belongs to another sync group" end
                ownership[name][module]=true
            end
        end
        local exclusions=group.exclude or {}
        if type(exclusions)~="table" or #exclusions>512 then return nil,"too many sync exclusions" end
        for index,path in ipairs(exclusions) do
            if not Fields.Path(path) then return nil,"invalid sync exclusion" end
            out.exclude[index]=Fields.Copy(path)
        end
        for index in pairs(exclusions) do
            if type(index)~="number" or index<1 or index>#out.exclude or index~=math.floor(index) then return nil,"invalid sync exclusions" end
        end
        clean[i]=out
    end
    for i in pairs(groups) do
        if type(i)~="number" or i<1 or i>#clean or i~=math.floor(i) then return nil,"invalid sync groups" end
    end
    return clean
end
local function GroupExcluded(path, group)
    for _,excluded in ipairs(group.exclude) do if Fields.Overlaps(path,excluded) then return true end end
    return false
end
local function VariantExcluded(path, db)
    local entries = db.profileVariants and db.profileVariants.entries
    if not entries then return false end
    for _, entry in ipairs(entries) do
        for _, field in ipairs(entry.patch or {}) do if Fields.Overlaps(path, field.path) then return true end end
    end
    return false
end
local function Excluded(path, group, source, target)
    return GroupExcluded(path, group) or VariantExcluded(path, source) or VariantExcluded(path, target)
end
-- Walk leaves even when a whole source table was inserted/deleted. Copying that
-- parent wholesale would bypass excluded descendants in the receiving profile.
-- Every changed leaf is an edit, a first value for an unset (nil) key included:
-- late default fills are absorbed into the baseline (see FillLazyDefaults).
local function Changes(before,after,full)
    local out,path,count={}, {},0
    local function Visit(a,b,depth)
        count=count+1
        if count>65536 or depth>12 then return false end
        if a==b then return true end
        if (type(a)=="table" or a==nil) and (type(b)=="table" or b==nil)
            and (type(a)=="table" or type(b)=="table")
            and not (full and (a==nil or b==nil) and next(a or b)==nil) then
            local keys={}
            for key in pairs(a or {}) do keys[key]=true end
            for key in pairs(b or {}) do keys[key]=true end
            for key in pairs(keys) do
                path[depth+1]=key
                if not Fields.IsPrivateKey(key) then
                    if not Visit(a and a[key],b and b[key],depth+1) then return false end
                end
                path[depth+1]=nil
            end
        elseif Fields.Path(path) and not Fields.Equal(a,b) then
            -- The bounded snapshot already accepted the value; the tighter limits of a variant patch do not apply.
            out[#out+1]={path=Fields.Copy(path),value=b,remove=b==nil}
        end
        return true
    end
    for root in pairs(roots) do
        path[1]=root
        if not Visit(before[root],after[root],1) then return nil,"sync exceeds field limits" end
    end
    for root in pairs(Fields.ExternalRoots and Fields.ExternalRoots() or {}) do
        path[1]=root
        if not Visit(before[root],after[root],1) then return nil,"sync exceeds field limits" end
    end
    path[1]="general"
    if not Visit(before.general,after.general,1) then return nil,"sync exceeds field limits" end
    return out
end
-- The defaults, gameplay, group-frame and aura ensures add missing keys the
-- first time a module reads its settings (review F9). They run on the active
-- profile before its baseline is taken, so such a fill never reaches the
-- members as an edit and a member's own value survives it.
local function FillLazyDefaults()
    if type(MSUF_DB)~="table" then return end
    if MSUF.MSUF_EnsureDB then MSUF.MSUF_EnsureDB() end
    if MSUF.MSUF_EnsureGameplayDefaults then MSUF.MSUF_EnsureGameplayDefaults() end
    if MSUF.GF and MSUF.GF.EnsureDB then MSUF.GF.EnsureDB() end
    if MSUF.MSUF_Auras3 and MSUF.MSUF_Auras3.EnsureDB then MSUF.MSUF_Auras3.EnsureDB() end
end
function Sync.Activate(force)
    local name=MSUF_ActiveProfile
    if force or name~=activeName or not baseline then
        activeName=name
        local enabled=next(Groups())~=nil
        if enabled then FillLazyDefaults() end
        baseline=enabled and Variants.BaseSnapshot(MSUF_DB,true) or nil
    end
end
-- A reset or import replaces the active profile on purpose; it stays in that
-- profile. Re-basing makes only the edits after it reach the other members.
function Sync.Rebase() Sync.Activate(true) end
local function MemberTarget(profile, migrate)
    local schema = MSUF.DefaultsSchema
    local dormant = schema.HasCurrentSparseProfile(profile)
    local target = dormant and MSUF.ProfileNormalize.ResolveStoredProfile(profile, true) or profile
    if schema.IsQuarantinedProfile(target) then target = schema.QuarantineProfile(target) end
    if migrate then
        local migrations = MSUF.ProfileMigrations
        if not schema.IsCurrentProfile(target) then target = migrations.PrepareBinding(target) or target end
    end
    return target, dormant and target == profile
end
local function CopyChanges(target, group, source)
    -- Only a shared, available provider may open or compare an add-on profile.
    local skip = {suiteModules=true}
    if source.suiteModules then
        for id in pairs(group.modules) do
            if id:match("^suite:") then skip=nil break end
        end
    end
    local member, why = Variants.BaseSnapshot(target, true, skip)
    if not member then return nil, why end
    return Changes(member, source, true)
end
local function WriteField(target, field, source, owner)
    local path, value = field.path, field.value
    value = type(value) == "table" and Fields.CopySnapshot(value) or value
    if owner then Fields.WriteInRoot(owner, path, value)
    else Fields.Write(target, path, value) end
    if not field.remove then return end
    -- The members share one list of changes. Drop empty list items up to the shared root.
    path = Fields.Copy(path)
    for depth = #path, 3, -1 do
        path[depth] = nil
        local parent = Fields.Read(target, path)
        if type(parent) ~= "table" or next(parent) or Fields.Read(source, path) ~= nil then break end
        Fields.Write(target, path, nil)
    end
end
local SCREEN_PLACE_MEMBER = { screenPositionMode = true, screenPositionHeight = true }
local DETACHED_SCREEN_PLACE = {
    detachedPowerBarOriginX = true, detachedPowerBarOriginY = true,
    detachedPowerBarOffsetX = true, detachedPowerBarOffsetY = true,
}
local function ScreenPlaceFamily(key)
    if DETACHED_SCREEN_PLACE[key] then return "detached" end
    if Fields.ScreenPlace[key] then return "frame" end
end
local function ScaleScreenPositionChanges(changes, group, source, target, pending)
    local scaled, variantPlaceRoot, blockedReferenceRoot = nil, {}, {}
    local function MarkVariantPlaces(db)
        local entries = db.profileVariants and db.profileVariants.entries or {}
        for _, entry in ipairs(entries) do
            for _, field in ipairs(entry.patch or {}) do
                local path = field.path
                if type(path) == "table" and #path == 2 then
                    local family = ScreenPlaceFamily(path[2])
                    if family then
                        variantPlaceRoot[path[1]] = variantPlaceRoot[path[1]] or {}
                        variantPlaceRoot[path[1]][family] = true
                    end
                    if family or SCREEN_PLACE_MEMBER[path[2]] then
                        blockedReferenceRoot[path[1]] = true
                    end
                end
            end
        end
    end
    MarkVariantPlaces(source)
    MarkVariantPlaces(target)
    local function BeginCopy(index)
        if scaled then return end
        scaled = {}
        for i = 1, index - 1 do scaled[i] = changes[i] end
    end
    for _, path in ipairs(group.exclude) do
        if #path == 2 and (Fields.ScreenPlace[path[2]] or SCREEN_PLACE_MEMBER[path[2]]) then
            blockedReferenceRoot[path[1]] = true
        end
    end
    for index, field in ipairs(changes) do
        local path, key = field.path, field.path[#field.path]
        local value = field.value
        local family = #path == 2 and ScreenPlaceFamily(key)
        if family and variantPlaceRoot[path[1]] and variantPlaceRoot[path[1]][family] then
            BeginCopy(index)
            scaled[index] = false
        elseif #path == 2 and blockedReferenceRoot[path[1]] and SCREEN_PLACE_MEMBER[key] then
            BeginCopy(index)
            scaled[index] = false
        elseif #path == 2 and not pending and SCREEN_PLACE_MEMBER[key] then
            BeginCopy(index)
            scaled[index] = false
        elseif #path == 2 and Fields.ScreenPlace[key] and type(value) == "number" then
            local root = path[1]
            local sourceMode = Fields.Read(source, { root, "screenPositionMode" })
            local targetMode = Fields.Read(target, { root, "screenPositionMode" })
            local sourceHeight = Fields.Read(source, { root, "screenPositionHeight" })
            local targetHeight = Fields.Read(target, { root, "screenPositionHeight" })
            if (not pending or blockedReferenceRoot[root])
                and sourceMode == "relativeHeight" and targetMode == "relativeHeight"
                and type(sourceHeight) == "number" and type(targetHeight) == "number"
                and sourceHeight >= 400 and sourceHeight <= 10000
                and targetHeight >= 400 and targetHeight <= 10000 then
                local adapted = { [key] = value }
                if key == "detachedPowerBarOffsetX" or key == "detachedPowerBarOffsetY" then
                    local originPath = { root, "detachedPowerBarOriginX" }
                    local anchorPath = { root, "detachedPowerBarAnchorToClassPower" }
                    local originDB = Excluded(originPath, group, source, target) and target or source
                    local anchorDB = Excluded(anchorPath, group, source, target) and target or source
                    adapted.detachedPowerBarOriginX = Fields.Read(originDB, originPath)
                    adapted.detachedPowerBarAnchorToClassPower = Fields.Read(anchorDB, anchorPath)
                end
                Fields.ScaleScreenPlace(adapted, targetHeight / sourceHeight)
                value = adapted[key]
            end
            if value ~= field.value then
                BeginCopy(index)
                scaled[index] = { path = path, value = value, remove = field.remove }
            elseif scaled then
                scaled[index] = field
            end
        elseif scaled then
            scaled[index] = field
        end
    end
    if not scaled then return changes end
    local result = {}
    for i = 1, #changes do if scaled[i] then result[#result + 1] = scaled[i] end end
    return result
end
local function IsResourceMarkField(field)
    local path = field and field.path
    return path and path[1] == "bars" and path[2] == "resourceMarks"
end
local function HasResourceMarkExclusion(group)
    for _, path in ipairs(group and group.exclude or {}) do
        if type(path) == "table" and path[1] == "bars" and path[2] == "resourceMarks" then return true end
    end
    return false
end
local RESOURCE_MARK_IDENTITY = { "target", "resource", "mode", "value", "spellID", "spellName" }
local function ResourceMarkIdentity(mark)
    if type(mark) ~= "table" then return nil end
    local parts = {}
    local identified = false
    for i = 1, #RESOURCE_MARK_IDENTITY do
        local value = mark[RESOURCE_MARK_IDENTITY[i]]
        if value ~= nil then identified = true end
        parts[i] = tostring(value)
    end
    if not identified then return nil end
    return table.concat(parts, "\031")
end
local function CompactResourceMarks(profile, expectedCount)
    local bars = type(profile) == "table" and profile.bars
    local marks = type(bars) == "table" and bars.resourceMarks
    if type(marks) ~= "table" then return marks, 0 end
    local indices, numericKeys = {}, {}
    for index, mark in pairs(marks) do
        if type(index) == "number" and index >= 1 and index % 1 == 0 then
            numericKeys[#numericKeys + 1] = index
            if (expectedCount == nil or index <= expectedCount) and type(mark) == "table" and next(mark) ~= nil then
                indices[#indices + 1] = index
            end
        end
    end
    table.sort(indices)
    local ordered = {}
    for i = 1, #indices do ordered[i] = marks[indices[i]] end
    for _, index in ipairs(numericKeys) do marks[index] = nil end
    for i = 1, #ordered do marks[i] = ordered[i] end
    return marks, #ordered
end
local function RemapResourceMarkVariantPaths(profile, previous, current, currentCount)
    local variants = profile.profileVariants
    local entries = type(variants) == "table" and variants.entries
    if type(entries) ~= "table" or type(previous) ~= "table" or type(current) ~= "table" then return end
    if currentCount >= #previous then return end
    local mapped, ambiguous, oldOccurrences, newOccurrences = {}, {}, {}, {}
    for oldIndex, mark in ipairs(previous) do
        local key = ResourceMarkIdentity(mark)
        if key then
            local occurrences = oldOccurrences[key]
            if not occurrences then
                occurrences = {}
                oldOccurrences[key] = occurrences
            end
            occurrences[#occurrences + 1] = oldIndex
        else
            ambiguous[oldIndex] = true
        end
    end
    for index = 1, currentCount do
        local mark = current[index]
        local key = ResourceMarkIdentity(mark)
        if key then
            local occurrences = newOccurrences[key]
            if not occurrences then
                occurrences = {}
                newOccurrences[key] = occurrences
            end
            occurrences[#occurrences + 1] = index
        end
    end
    for key, oldIndices in pairs(oldOccurrences) do
        local currentIndices = newOccurrences[key] or {}
        for occurrence, oldIndex in ipairs(oldIndices) do
            local nextIndex = currentIndices[occurrence]
            if nextIndex then mapped[oldIndex] = nextIndex end
        end
    end
    for _, entry in ipairs(entries) do
        local patch = type(entry) == "table" and entry.patch
        if type(patch) == "table" then
            for index = #patch, 1, -1 do
                local field = patch[index]
                local path = type(field) == "table" and field.path
                if type(path) == "table" and path[1] == "bars" and path[2] == "resourceMarks"
                    and type(path[3]) == "number" then
                    local nextIndex = mapped[path[3]]
                    if nextIndex then
                        path[3] = nextIndex
                    elseif not ambiguous[path[3]] then
                        table.remove(patch, index)
                    end
                end
            end
        end
    end
end
local function HasResourceMarkVariantPaths(entries)
    for _, entry in ipairs(entries or {}) do
        for _, field in ipairs(type(entry) == "table" and entry.patch or {}) do
            if IsResourceMarkField(field) and type(field.path[3]) == "number" then return true end
        end
    end
    return false
end
local function HasSharedChange(changes, group)
    for _, field in ipairs(changes) do
        if group.modules[Sync.Owner(field.path)] then return true end
    end
    return false
end
local function ApplyMemberChanges(profile, group, source, changes, pending)
    local why, oldMarks, marksTouched, resolvedRoot
    local target, restored = MemberTarget(profile, group.modules.castbars == true)
    if pending then
        changes, why = CopyChanges(target, group, source)
        if not changes then return restored, why, target end
    end
    local entries = target.profileVariants and target.profileVariants.entries
    local isExternal = entries and entries[1] and Fields.IsExternal
    changes = ScaleScreenPositionChanges(changes, group, source, target, pending ~= nil)
    for _, field in ipairs(changes) do
        if group.modules[Sync.Owner(field.path)] then
            if not Excluded(field.path, group, source, target) then
                if IsResourceMarkField(field) and not marksTouched then
                    marksTouched = true
                    local bars = target.bars
                    if type(bars) == "table" and type(bars.resourceMarks) == "table" then
                        oldMarks = Fields.CopySnapshot(bars.resourceMarks)
                    end
                end
                if pending then
                    field.target = target
                    pending[#pending + 1] = field
                elseif isExternal and field.path[1] ~= resolvedRoot and isExternal(field.path[1]) then
                    -- Opening the provider for the first eligible edit can migrate the member's variants.
                    local owner = Fields.ProfileRoot(target, field.path[1], not field.remove)
                    if owner then
                        resolvedRoot = field.path[1]
                        if not VariantExcluded(field.path, target) then WriteField(target, field, source, owner) end
                    end
                else
                    WriteField(target, field, source)
                end
            end
        end
    end
    return restored, nil, target, oldMarks, marksTouched
end

function Sync.Flush(full, incoming)
    if Variants.IsRecording and Variants.IsRecording() then return false,"finish editing the variant first" end
    local groups=Groups()
    if #groups==0 then baseline=nil
        return true end
    local source,why=Variants.BaseSnapshot(MSUF_DB,true)
    if not source then return false,why end
    local changes, pending, errorText
    if full then
        -- Check every member before replacing any settings.
        pending = {}
    elseif activeName==MSUF_ActiveProfile and baseline then
        changes,errorText=Changes(baseline,source)
        if not changes then return false,errorText end
    else
        baseline,activeName=source,MSUF_ActiveProfile
        return true
    end
    local profiles=MSUF_GlobalDB.profiles
    local restored, remapPending
    for _,group in ipairs(groups) do
        if group.members[MSUF_ActiveProfile] then
            local shared = pending or HasSharedChange(changes, group)
            for name in pairs(group.members) do
                local target = profiles[name]
                -- Without a shared change a member stays packed: unpacking and repacking it costs a whole migration.
                if not errorText and name ~= MSUF_ActiveProfile and type(target) == "table"
                    and (shared or not MSUF.DefaultsSchema.HasCurrentSparseProfile(target)) then
                    local expanded
                    local member, oldMarks, marksTouched
                    expanded, errorText, member, oldMarks, marksTouched = ApplyMemberChanges(target, group, source, changes, pending)
                    local entries = member and member.profileVariants and member.profileVariants.entries
                    if marksTouched and oldMarks and member and type(entries) == "table"
                        and not HasResourceMarkExclusion(group) then
                        local sourceBars = source.bars
                        local sourceMarks = type(sourceBars) == "table" and sourceBars.resourceMarks
                        local expectedCount = type(sourceMarks) == "table" and #sourceMarks or 0
                        if expectedCount < #oldMarks and HasResourceMarkVariantPaths(entries) then
                            if pending then
                                remapPending = remapPending or {}
                                remapPending[#remapPending + 1] = { member = member, oldMarks = oldMarks, expectedCount = expectedCount }
                            elseif not errorText then
                                local marks, count = CompactResourceMarks(member, expectedCount)
                                RemapResourceMarkVariantPaths(member, oldMarks, marks, count)
                            end
                        end
                    end
                    if expanded and name ~= incoming then
                        restored = restored or {}
                        restored[#restored + 1] = name
                    end
                end
            end
        end
    end
    if pending and not errorText then
        for _, field in ipairs(pending) do WriteField(field.target, field, source) end
        for _, record in ipairs(remapPending or {}) do
            local marks, count = CompactResourceMarks(record.member, record.expectedCount)
            RemapResourceMarkVariantPaths(record.member, record.oldMarks, marks, count)
        end
    end
    if restored then MSUF.DefaultsSchema.CompactInactiveProfiles(MSUF_GlobalDB, restored) end
    if errorText then return false,errorText end
    baseline,activeName=source,MSUF_ActiveProfile
    return true
end
function Sync.RegisterModule(id,label)
    if modules[id] then return end
    modules[id]=true
    Sync.Modules[#Sync.Modules+1]=id
    Sync.Labels=Sync.Labels or {}
    Sync.Labels[id]=label
end
-- settled: the add-on finished a profile that came in after the baseline was taken; its default fills are no edits.
function Sync.RebaseExternal(root,settled)
    if baseline and (settled or baseline[root]==nil) and activeName==MSUF_ActiveProfile then
        local snapshot=Variants.BaseSnapshot(MSUF_DB,true)
        if snapshot then baseline[root]=snapshot[root] end
    end
end
function Sync.RefreshEvents()
    local enabled=next(Groups())~=nil
    if not enabled and not logoutFrame then return end
    if not logoutFrame then
        logoutFrame=CreateFrame("Frame")
        logoutFrame:SetScript("OnEvent",function() if MSUF_DB ~= nil then Sync.Flush() end end)
    end
    logoutFrame:UnregisterAllEvents()
    if enabled then logoutFrame:RegisterEvent("PLAYER_LOGOUT") end
end
function Sync.Replace(groups)
    if InCombatLockdown() then return false,"sync groups cannot be edited in combat" end
    if Variants.IsRecording and Variants.IsRecording() then return false,"finish editing the variant first" end
    local clean,err=Sync.Validate(groups)
    if not clean then return false,err end
    -- Pending edits reach the members of the saved (repaired) groups first; a
    -- flush that cannot run is reported and never locks the editor.
    local ok,why=Sync.Flush()
    if not ok then Report("Profile sync skipped (%s).",why) end
    MSUF_GlobalDB.global=MSUF_GlobalDB.global or {}
    MSUF_GlobalDB.global.profileSyncGroups=clean
    baseline,activeName=nil,nil
    Sync.Activate()
    Sync.RefreshEvents()
    return true
end
Sync.Report=Report
function Sync.RenameOrDelete(name,replacement)
    for _,group in ipairs(Groups()) do
        if group.members[name] then group.members[name]=nil
            if replacement then group.members[replacement]=true end end
    end
    if activeName==name and replacement then activeName=replacement end
end
function Sync.GetGroups() return Fields.Copy(Groups(),0,nil,{count=0,limit=16384,maxDepth=16}) end
