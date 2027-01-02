-- Profile synchronization is a cold-path delta transfer. Groups never subscribe
-- to gameplay events and never copy effective specialization/context overrides.
local _, MSUF = ...
local Fields, Variants, Sync = MSUF.ProfileFields, MSUF.ProfileVariants, {}
MSUF.ProfileSync = Sync
local baseline, activeName, logoutFrame
-- Settings an import or a restored version brought stay in this profile: localNow knows, for each, what the members have
-- instead. That belongs to the state of the settings, as the order of the marks does, so the history keeps and restores it
-- (syncLocal) and no way back or forth over an import is an edit for the members. localSent belongs to the baseline.
-- A state never changes and is a function, so snapshots share it instead of copying it.
local localNow, localSent, localEpoch = nil, nil, 0
local function LocalState(fields, edited, marks)
    local db, epoch = MSUF_DB, localEpoch
    return function()
        if db == MSUF_DB and epoch == localEpoch then return fields, edited, marks end
    end
end
local function ReadLocal(state)
    if state then return state() end
end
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
classPowerTextLayer classPowerTextMode classPowerTextOffsetX classPowerTextOffsetY classPowerTextStyles classPowerTexture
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
resourceExtraHideOOC resourceExtraIndependentVisibility resourceExtraLayer resourceExtraOffsetX resourceExtraOffsetY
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
local function VariantExcluded(path, db, exact)
    local entries = db.profileVariants and db.profileVariants.entries
    if not entries then return false end
    for _, entry in ipairs(entries) do
        for _, field in ipairs(entry.patch or {}) do
            if (not exact or #path == #field.path) and Fields.Overlaps(path, field.path) then return true end
        end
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
local function Changes(before,after,full,marksOnly)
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
    if marksOnly then
        path[1], path[2] = "bars", "resourceMarks"
        if not Visit(before, after, 2) then return nil, "sync exceeds field limits" end
        return out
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
local markSlots
local function ResourceMarks(db)
    local marks = db and type(db.bars) == "table" and db.bars.resourceMarks
    if type(marks) == "table" then return marks end
end
local function BaseMarks()
    return Variants.BaseMarkRows(MSUF_DB, ResourceMarks(MSUF_DB))
end
-- History restores values into reused tables. Keep row identity outside the profile.
local rowIDs, nextRowID = setmetatable({}, { __mode = "k" }), 0
local function MarkID(row)
    local id = rowIDs[row]
    if not id then
        nextRowID = nextRowID + 1
        id = nextRowID
        rowIDs[row] = id
    end
    return id
end
function Sync.CaptureMarkOrder(base)
    local marks = BaseMarks()
    if not marks then return end
    -- A variant-created row can acquire real base fields. History already knows which rows survived.
    local saved = base and ResourceMarks(base)
    if base and not saved then return end
    local order
    for i, row in pairs(marks) do
        if type(i) == "number" and i > 0 and type(row) == "table" and (not saved or saved[i]) then
            order = order or {}
            order[i] = MarkID(row)
        end
    end
    return order
end
function Sync.RestoreMarkOrder(order, db)
    local marks = order and ResourceMarks(db)
    if not marks then return end
    for i, row in pairs(marks) do
        if type(i) == "number" and i > 0 and type(row) == "table" then rowIDs[row] = order[i] end
    end
end
-- A raid-only row can leave a hole before the next base row. Only the snapshot owns the slots.
local function MarkExtent(marks, live)
    local last, count, kept = 0, 0, 0
    if marks then
        for i in pairs(marks) do
            if type(i) == "number" and i > 0 then
                if i > last then last = i end
                count = count + 1
                if live and markSlots[rowIDs[live[i]]] == i then kept = kept + 1 end
            end
        end
    end
    return last, count, kept
end
local function SetMarkSlots(marks, live)
    markSlots = nil
    local last, count = MarkExtent(marks)
    if count == 0 then return end
    live = live or BaseMarks()
    markSlots = { last = last, count = count }
    for index in pairs(marks) do
        local mark = live and live[index]
        if type(index) == "number" and index > 0 and type(mark) == "table" then markSlots[MarkID(mark)] = index end
    end
end
-- live: the rows that hold the identity of the snapshot's marks, without it the ones of the profile.
local function SetBaseline(snapshot, name, sameRows, live)
    baseline, activeName, localSent = snapshot, name, localNow
    if not sameRows then SetMarkSlots(ResourceMarks(snapshot), live) end
end
local ShareMarks
local function HasResourceMarkExclusion(group)
    for _, path in ipairs(group and group.exclude or {}) do
        if type(path) == "table" and path[1] == "bars" and path[2] == "resourceMarks" then return true end
    end
    return false
end
local function SharedMarkMembers(groups, source)
    for _, group in ipairs(groups) do
        if group.modules.resources and group.members[source] and not HasResourceMarkExclusion(group) then
            return group.members
        end
    end
end
local function KeepShared(bound, source, groups, after)
    if not bound then return end
    local before = SharedMarkMembers(groups, source)
    local members = after and SharedMarkMembers(after, source)
    for name in pairs(bound) do
        if not (before and before[name] and (not after or members and members[name])) then bound[name] = nil end
    end
    if next(bound) then return bound end
end
-- Only the mark lists from successful transfers survive a switch. Account
-- recovery can also replace the profiles table inside the same store.
local parked, owner = {}, setmetatable({}, { __mode = "v" })
local function CheckStore()
    local profiles = MSUF_GlobalDB and MSUF_GlobalDB.profiles
    if owner.db ~= MSUF_GlobalDB or owner.profiles ~= profiles then
        owner.db, owner.profiles = MSUF_GlobalDB, profiles
        parked = {}
        SetBaseline(nil)
    end
end
local function ChangeReceiver(bound, name, replacement)
    if not bound then return end
    if replacement then bound[replacement] = bound[name] end
    bound[name] = nil
end
local function ChangeParked(name, replacement)
    if not name or not next(parked) then return end
    if replacement then parked[replacement] = parked[name] end
    parked[name] = nil
    for source, saved in pairs(parked) do
        ChangeReceiver(saved.bound, name, replacement)
        if not next(saved.bound) then parked[source] = nil end
    end
end
function Sync.Activate(force)
    CheckStore()
    if localNow and not localNow() then localNow, localSent = nil, nil end
    local name=MSUF_ActiveProfile
    if force or name~=activeName or not baseline then
        local groups = Groups()
        local enabled = next(groups) ~= nil
        if enabled then FillLazyDefaults() end
        local saved = not force and parked[name]
        ChangeParked(name)
        local snapshot = enabled and Variants.BaseSnapshot(MSUF_DB,true) or nil
        SetBaseline(snapshot, name, nil, snapshot and ShareMarks(snapshot))
        if saved and markSlots and Fields.Equal(saved.marks, ResourceMarks(baseline)) then
            markSlots.bound = KeepShared(saved.bound, name, groups)
        end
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
local function MemberSnapshot(target, group, source)
    -- Only a shared, available provider may open or compare an add-on profile.
    local skip = {suiteModules=true}
    if source.suiteModules then
        for id in pairs(group.modules) do
            if id:match("^suite:") then skip=nil break end
        end
    end
    return Variants.BaseSnapshot(target, true, skip)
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
local SCREEN_PLACE_MEMBER = { screenPositionMode = true, screenPositionHeight = true, screenPositionWidth = true }
local DETACHED_SCREEN_PLACE = {
    detachedPowerBarOriginX = true, detachedPowerBarOriginY = true,
    detachedPowerBarOffsetX = true, detachedPowerBarOffsetY = true,
}
local function ScreenPlaceFamily(key)
    if DETACHED_SCREEN_PLACE[key] then return "detached" end
    if Fields.ScreenPlace[key] then return "frame" end
end
local function ScaledPlace(adapted, root, key, from, to, sourceHeight, targetHeight, uiScale)
    local scale
    if from and from.screenPositionWidth and to and to.screenPositionWidth then
        adapted.screenPositionHeight, adapted.screenPositionWidth = sourceHeight, from.screenPositionWidth
        if not root:find("^gf_") then
            adapted.width, adapted.height = from.width or from.frameWidth, from.height or from.frameHeight
            adapted.point, adapted.relativePoint = from.point, from.relativePoint
            scale = tonumber(uiScale) or 1
        end
    end
    Fields.ScaleScreenPlace(adapted, targetHeight / sourceHeight, to and to.screenPositionWidth, scale)
    return adapted[key]
end
local function ScaleScreenPositionChanges(changes, group, source, target, member)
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
    -- A full copy owns its change list. When a reference stays local, equal raw
    -- coordinates may describe different positions. Compare those after scaling.
    local rawCount = #changes
    if member then
        for root in pairs(blockedReferenceRoot) do
            local from, to = source[root], member[root]
            if type(from) == "table" and type(to) == "table"
                and from.screenPositionMode == "relativeHeight" and to.screenPositionMode == "relativeHeight"
                and (from.screenPositionHeight ~= to.screenPositionHeight or from.screenPositionWidth ~= to.screenPositionWidth) then
                for key in pairs(Fields.ScreenPlace) do
                    local value = from[key]
                    if type(value) == "number" and value ~= 0 and value == to[key] then
                        changes[#changes + 1] = { path = { root, key }, value = value }
                    end
                end
            end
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
        elseif #path == 2 and not member and SCREEN_PLACE_MEMBER[key] then
            BeginCopy(index)
            scaled[index] = false
        elseif #path == 2 and Fields.ScreenPlace[key] and type(value) == "number" then
            local root = path[1]
            -- A value from before an import counts in the reference of that time.
            local origin = field.from and { [root] = field.from, general = field.from } or source
            local sourceMode = Fields.Read(origin, { root, "screenPositionMode" })
            local targetMode = Fields.Read(target, { root, "screenPositionMode" })
            local sourceHeight = Fields.Read(origin, { root, "screenPositionHeight" })
            local targetHeight = Fields.Read(target, { root, "screenPositionHeight" })
            if (not member or blockedReferenceRoot[root])
                and sourceMode == "relativeHeight" and targetMode == "relativeHeight"
                and type(sourceHeight) == "number" and type(targetHeight) == "number"
                and sourceHeight >= 400 and sourceHeight <= 10000
                and targetHeight >= 400 and targetHeight <= 10000 then
                local adapted = { [key] = value }
                if key == "detachedPowerBarOffsetX" or key == "detachedPowerBarOffsetY" then
                    local originPath = { root, "detachedPowerBarOriginX" }
                    local anchorPath = { root, "detachedPowerBarAnchorToClassPower" }
                    local originDB = Excluded(originPath, group, source, target) and target or origin
                    local anchorDB = Excluded(anchorPath, group, source, target) and target or origin
                    adapted.detachedPowerBarOriginX = Fields.Read(originDB, originPath)
                    adapted.detachedPowerBarAnchorToClassPower = Fields.Read(anchorDB, anchorPath)
                end
                value = ScaledPlace(adapted, root, key, origin[root], target[root], sourceHeight, targetHeight,
                    origin.general and origin.general.msufUiScale)
            end
            if value ~= field.value then
                BeginCopy(index)
                scaled[index] = { path = path, value = value, remove = field.remove }
            elseif index > rawCount then
                BeginCopy(index)
                scaled[index] = false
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
local function AlignMarks(marks, layout)
    local rows = {}
    for old, slot in pairs(layout.mapped) do rows[slot] = marks[old] end
    return rows
end
local function SourceMarkLayout(source, live)
    if not markSlots or activeName ~= MSUF_ActiveProfile then return end
    local current = ResourceMarks(source)
    local before = markSlots.last
    local after, count, kept = MarkExtent(current, live)
    if kept == count and kept == markSlots.count then return nil, true end
    local mapped, append = {}, kept == markSlots.count
    if current and live then
        for i in pairs(current) do
            if type(i) == "number" and i > 0 then
                local old = markSlots[rowIDs[live[i]]]
                if old then mapped[old] = i end
                if i <= before and old ~= i then append = false end
            end
        end
    end
    return { before = before, after = after, mapped = mapped, append = append, gap = count < after }
end
-- A field edit keeps the source order, but the member can have different rows.
local function FieldMarkLayout(source, changes)
    local last = 0
    for _, field in ipairs(changes) do
        if IsResourceMarkField(field) and type(field.path[3]) == "number" then last = math.max(last, field.path[3]) end
    end
    if last == 0 then return end
    local mapped, count = {}, markSlots.last
    for i in pairs(ResourceMarks(source)) do
        if type(i) == "number" and i > 0 then mapped[i] = i end
    end
    return { before = count, after = count, mapped = mapped, changes = changes, last = last, gap = markSlots.count < count }
end
local function AlignedChanges(layout, source, changes, rows, last)
    local aligned = AlignMarks(ResourceMarks(baseline), layout)
    if last then
        for _, slot in pairs(layout.mapped) do
            if slot <= last and not (rows and rows[slot]) then aligned[slot] = nil end
        end
    end
    local fields, why = Changes(aligned, ResourceMarks(source) or {}, false, true)
    if not fields then return nil, why end
    for _, field in ipairs(changes) do
        if not IsResourceMarkField(field) then fields[#fields + 1] = field end
    end
    return fields
end
local function SameMark(row, base, index, group, source, target)
    if type(row) ~= "table" or type(base) ~= "table" then return false end
    for _, key in ipairs(RESOURCE_MARK_IDENTITY) do
        if row[key] ~= base[key] and (not group or not Excluded({ "bars", "resourceMarks", index, key }, group, source, target)) then
            return false
        end
    end
    return true
end
local function LinkedMarks(marks, previous, before, group, source, target)
    for i = 1, math.min(#marks, before) do
        if not SameMark(marks[i], previous[i], i, group, source, target) then return false end
    end
    return true
end
-- Prefer surviving duplicates when the member has fewer occurrences.
local function MatchResourceMarks(marks, previous, layout, before, indices)
    local slots, own, used, complete = {}, {}, {}, true
    for n = indices and #indices or before, 1, -1 do
        local i = indices and indices[n] or n
        local key = ResourceMarkIdentity(previous[i])
        if key then
            local list = slots[key] or { needed = 0 }
            list[#list + 1] = i
            slots[key] = list
        end
    end
    for i, mark in ipairs(marks) do
        local list = slots[ResourceMarkIdentity(mark)]
        if list and list.needed < #list then
            list.needed = list.needed + 1
            own[i] = list
        elseif i <= before then
            -- An extra local tail must not invalidate an otherwise complete permutation.
            complete = false
        end
    end
    for i = 1, #marks do
        local list = own[i]
        if list then
            while layout and #list > list.needed and not layout.mapped[list[#list]] do table.remove(list) end
            local old = table.remove(list)
            list.needed = list.needed - 1
            own[i], used[old] = old, i
        end
    end
    return own, used, complete
end
local function SortedMarkIndices(marks)
    local indices = {}
    for i in pairs(marks) do
        if type(i) == "number" and i > 0 then indices[#indices + 1] = i end
    end
    table.sort(indices)
    return indices
end
local function FirstMemberSlots(marks, previous, group, source, target, layout, slots)
    local before = slots.last
    local function Slot(old)
        if layout then return layout.mapped[old] end
        if previous[old] then return old end
    end
    -- Preserve duplicate order without walking every empty index in an imported profile.
    local indices = slots.indices
    if not indices and slots.count < before then
        indices = SortedMarkIndices(previous)
        slots.indices = indices
    end
    local own, used, complete = MatchResourceMarks(marks, previous, layout, before, indices)
    if not complete then
        -- A local tail must not displace a protected row in an otherwise linked list.
        if #marks > before and LinkedMarks(marks, previous, before, group, source, target) then
            for i = before + 1, #marks do
                if own[i] then used[own[i]], own[i] = nil, nil end
            end
        end
        -- Prefer the duplicate already in place unless that would discard the other one.
        for i = 1, math.min(#marks, before) do
            local holder, old = used[i], own[i]
            local keep
            if holder then
                -- The displaced member gets our old source row, or its own position if still free.
                local other = old or (holder <= before and not used[holder] and holder)
                keep = not Slot(i) or (other and Slot(other))
            else keep = Slot(i) end
            if old ~= i and keep and ResourceMarkIdentity(marks[i]) == ResourceMarkIdentity(previous[i]) then
                own[i], used[i] = i, i
                if holder then own[holder] = old end
                if old then used[old] = holder end
            end
        end
    end
    -- A different local value can still refer to the same surviving row.
    for i = 1, math.min(#marks, before) do
        if not own[i] and not used[i] and Slot(i) then own[i], used[i] = i, true end
    end
    local rank, total = 1, indices and #indices or before
    for i = 1, #marks do
        if not own[i] then
            while rank <= total do
                local old = indices and indices[rank] or rank
                rank = rank + 1
                if not used[old] and Slot(old) then
                    own[i], used[old] = old, true
                    break
                end
            end
        end
    end
    return own
end
-- A local delta keeps a divergent value unless its original identity was only moved.
local function DeletedMark(mark, old, previous, origin)
    if not old then return false end
    if SameMark(mark, previous[old]) then return true end
    if origin and SameMark(mark, origin[old]) then
        for _, row in pairs(previous) do
            if SameMark(mark, row) then return true end
        end
    end
    return false
end
local function MemberMarkLayout(marks, group, source, target, layout, full, origin)
    local current = ResourceMarks(source) or {}
    local previous = activeName == MSUF_ActiveProfile and ResourceMarks(baseline)
    local slots = previous and markSlots
    if not slots then
        previous = layout and layout.initial or current
        local last, count = MarkExtent(previous)
        slots = { last = last, count = count }
    end
    local before = slots.last
    local order = origin and origin.order
    if order then
        origin = origin.base
    elseif layout and layout.last then
        if origin or LinkedMarks(marks, previous, before) then
            if layout.last <= #marks then return end
            if not target.profileVariants then return layout end
            return { before = #marks, after = layout.last, mapped = layout.mapped }
        end
    elseif #marks == before and (origin and full or not origin and LinkedMarks(marks, previous, before)) then
        return layout
    end
    -- A successful sync already put this member's rows in source order.
    local own
    if not origin then own = FirstMemberSlots(marks, previous, group, source, target, layout, slots) end
    local mapped, count, moved = {}, layout and layout.after or before, layout ~= nil
    local last = layout and layout.last
    for i = 1, #marks do
        local old = own and own[i]
        if origin and i <= before then
            old = order and order[i] or i
            if old > before then old = nil end
        end
        local slot = old
        if layout and old then slot = layout.mapped[old] end
        if not slot and not full and not DeletedMark(marks[i], old, previous, origin) then
            count = count + 1
            slot = count
        end
        mapped[i] = slot
        moved = moved or slot ~= i
        if last and slot and slot > last then last = slot end
    end
    -- A variant-only suffix follows the actual receiving list, even if its prefix did not move.
    if moved or #marks < count then return { before = #marks, after = last or count, mapped = mapped } end
end
-- All variants share the same slots. Keep fields before the first displaced
-- row in place and preserve the order of the remaining suffix.
local function DisplacedMarkTail(entries, rows, before)
    local first
    for _, entry in ipairs(entries) do
        for _, field in ipairs(entry.patch or {}) do
            local slot = IsResourceMarkField(field) and field.path[3]
            if type(slot) == "number" and slot > before and (#field.path == 3 or rows[slot])
                and (not first or slot < first) then first = slot end
        end
    end
    return first
end
-- A covered row can still have base fields. Only close slots left empty after all writes.
local function CanSkipMark(field, source, rows)
    local path = field.path
    -- A reset can protect the only base field of a row missing from the member.
    return #path == 3 or field.value ~= nil
        or (field.remove and not rows[path[3]] and Fields.Read(source, path) ~= nil)
end
-- Structural matching uses base rows in order. A hole belongs to the private suffix, never to a deleted row.
local function OrderedMemberMarks(marks)
    local last, count = MarkExtent(marks)
    if last == count then return marks end
    local indices, rows = SortedMarkIndices(marks), {}
    for rank, slot in ipairs(indices) do rows[rank] = marks[slot] end
    return rows, indices
end
local function MemberMarkIndex(indices, slot)
    local low, high = 1, #indices
    while low <= high do
        local mid = math.floor((low + high) / 2)
        local index = indices[mid]
        if index == slot then return mid end
        if index < slot then low = mid + 1 else high = mid - 1 end
    end
    -- Subtract preceding base rows to keep all variant-only slots in their original order.
    return #indices + slot - high
end
local function PlanResourceMarks(group, source, target, layout, full, origin)
    if not group.modules.resources or not (layout or full) then return end
    local marks = ResourceMarks(target)
    local empty = not marks or (not marks[1] and not next(marks))
    if HasResourceMarkExclusion(group) then
        -- Positions stay fixed. LastMarkEdit and the writes check each group and variant exclusion.
        local short = not full and not layout.last and not empty and #marks < layout.before and #marks < layout.after
        return nil, empty and not full, (short or layout and layout.last) and marks
    end
    -- A reset can remove the base list while leaving a variant-only suffix.
    -- Plan against an empty prefix. Only real field writes may create bars or the list.
    if empty then
        if not (source.profileVariants or target.profileVariants) then return nil, not full end
        marks = marks or {}
    end
    -- A positional delta can bind the member only when appending to a confirmed prefix.
    -- Deletions move whole rows, including local fields absent from the source diff.
    local plain = not source.profileVariants and not target.profileVariants
    local needsVariant = full or (layout.append and #marks == layout.before
        and (origin or LinkedMarks(marks, ResourceMarks(baseline), layout.before)))
    -- A deleted variant can leave a gap before the first transfer. A full copy can reuse the unchanged baseline.
    local gap
    if layout then gap = layout.gap
    elseif markSlots then gap = markSlots.count < markSlots.last
    else
        -- The first full copy can precede the first baseline rows.
        local last, count = MarkExtent(ResourceMarks(source))
        gap = count < last
    end
    local compact = gap or (origin and origin.order)
    if needsVariant and plain and not compact then return end
    local original, indices = marks
    if not empty then
        marks, indices = OrderedMemberMarks(marks)
        if indices and origin and not origin.order then origin = { base = origin, order = indices } end
    end
    local own = MemberMarkLayout(marks, group, source, target, layout, full, origin)
    -- Matching dense ranks still requires moving the original rows and their private paths.
    if not own and indices then
        local mapped = {}
        for i = 1, #indices do mapped[i] = i end
        own = { before = #indices, after = #indices, mapped = mapped }
    end
    if not own then
        -- A full copy can skip planning for equal rows. A blocked list still cannot establish a binding.
        if full and not origin and not plain then
            local path = { "bars", "resourceMarks" }
            if VariantExcluded(path, source, true) or VariantExcluded(path, target, true) then return false end
        end
        if layout and layout.last and not origin then return nil, nil, marks end
        return
    end
    local plan = { marks = original, rows = AlignMarks(marks, own) }
    if compact then plan.limit = own.after end
    if indices then plan.indices = indices end
    if plain then return plan end
    for _, db in ipairs({ source, target }) do
        -- The editor already moved source exclusions with their base rows.
        local places = db == target and own
        local entries = db.profileVariants and db.profileVariants.entries
        local displaced = places and not indices and entries and not full and layout.last and places.after > places.before
            and DisplacedMarkTail(entries, plan.rows, places.before)
        for _, entry in ipairs(entries or {}) do
            local patch = entry.patch
            for index = patch and #patch or 0, 1, -1 do
                local field = patch[index]
                if IsResourceMarkField(field) then
                    local path = field.path
                    local old = path[3]
                    if #path == 2 then return false end
                    if type(old) ~= "number" then return nil, nil, layout and layout.last and marks end
                    if places and indices then old = MemberMarkIndex(indices, old) end
                    local slot = old
                    if not places and not plan.limit and old <= own.after and CanSkipMark(field, source, plan.rows) then
                        plan.limit = own.after
                    end
                    local move = {}
                    if places then
                        if old <= places.before then
                            slot = places.mapped[old]
                        elseif indices or full or not layout.last or #path == 3 or (displaced and old >= displaced) then
                            move.tail = old - places.before
                            slot = places.after + move.tail
                        end
                        -- A private field can block the only write to a missing member row.
                        if slot and slot <= own.after and not plan.rows[slot] then plan.limit = own.after end
                    end
                    if slot then
                        move.path = Fields.Copy(path)
                        move.path[3] = slot
                    elseif Variants.IsOwnMark(field) then
                        -- The base mark on its slot goes alone. The new slot depends on the rows the member ends up with.
                        plan.behind = plan.behind or {}
                        plan.behind[#plan.behind + 1] = { entry = entry, field = field }
                        move.behind = true
                    end
                    if db == target then move.patch, move.index = patch, index end
                    plan[#plan + 1] = move
                end
            end
        end
    end
    if #plan == 0 and needsVariant and not indices and not compact then return nil, empty and not full end
    return plan, empty and not full
end
local function MarkExcluded(path, plan)
    for _, move in ipairs(plan) do
        if move.path and Fields.Overlaps(path, move.path) then return true end
    end
    return false
end
local function HasMarkField(rows, path)
    local value = rows
    for i = 3, #path do
        if type(value) ~= "table" then return false end
        value = value[path[i]]
    end
    return value ~= nil
end
-- Exclusions pin slots. A missing row with no writable field blocks new rows beyond it.
local function OpenMarkField(value, path, group, source, target)
    if type(value) ~= "table" then return Fields.Path(path) and not Excluded(path, group, source, target) end
    local depth = #path + 1
    for key, child in pairs(value) do
        if not Fields.IsPrivateKey(key) then
            path[depth] = key
            if OpenMarkField(child, path, group, source, target) then return true end
            path[depth] = nil
        end
    end
    return false
end
local function FirstMarkGap(rows, marks, group, source, target)
    local slot = 1
    while true do
        if not (marks and marks[slot]) then
            local row = rows and rows[slot]
            if type(row) ~= "table" or not OpenMarkField(row, { "bars", "resourceMarks", slot }, group, source, target) then
                return slot
            end
        end
        slot = slot + 1
    end
end
local function PastMarkGap(path, gap, marks)
    local slot = path[3]
    return path[1] == "bars" and path[2] == "resourceMarks"
        and type(slot) == "number" and slot >= gap and not (marks and marks[slot])
end
-- Test the original edits against the proposed member order before synthesizing any missing fields.
local function LastMarkEdit(changes, rows, plan, group, source, target, gap)
    local last, identity = 0, false
    for _, field in ipairs(changes) do
        local path = field.path
        local slot = path[3]
        if IsResourceMarkField(field) and type(slot) == "number" and slot > last
            and (not field.remove or HasMarkField(rows, path)) then
            local excluded
            if plan then excluded = MarkExcluded(path, plan)
            else excluded = (gap and PastMarkGap(path, gap, rows)) or Excluded(path, group, source, target) end
            if not excluded then
                last = slot
            elseif not identity and rows and rows[slot] and not field.remove then
                for _, key in ipairs(RESOURCE_MARK_IDENTITY) do
                    if path[4] == key then
                        identity = not GroupExcluded(path, group) and not VariantExcluded(path, source)
                        break
                    end
                end
            end
        end
    end
    -- A protected value swap still needs its previous row identities, but must never add a row.
    if last == 0 and identity then
        local count = plan and #(plan.indices or plan.marks) or #rows
        for i = 1, count do if not rows[i] then return 0 end end
        return count
    end
    return last
end
-- A variant's fields are private because the member keeps its own base values there. A row the member does not
-- have yet holds none, so once any field of it is shared it arrives with every base value.
local function NewMarkRows(changes, plan, rows, group, source, target, gap)
    local created
    for _, field in ipairs(changes) do
        local path = field.path
        local slot = path[3]
        if IsResourceMarkField(field) and slot and not field.remove and not (rows and rows[slot])
            and not (created and created[slot]) then
            local excluded
            if plan then excluded = MarkExcluded(path, plan)
            else excluded = (gap and PastMarkGap(path, gap, rows)) or Excluded(path, group, source, target) end
            if not excluded then
                created = created or {}
                created[slot] = true
            end
        end
    end
    return created
end
local function ApplyMarkPlan(plan)
    if plan.indices then
        for _, slot in ipairs(plan.indices) do plan.marks[slot] = nil end
    else
        for i = 1, #plan.marks do plan.marks[i] = nil end
    end
    for slot, mark in pairs(plan.rows) do plan.marks[slot] = mark end
    for _, move in ipairs(plan) do
        if move.patch then
            if move.path then move.patch[move.index].path = move.path
            elseif not move.behind then table.remove(move.patch, move.index) end
        end
    end
end
-- Keep comparisons and exclusions in source coordinates until all writes succeed.
local function CloseMarkGaps(plan)
    local marks = ResourceMarks(plan.target) or plan.marks
    local limit = plan.limit
    local first = 1
    while first <= limit and marks[first] do first = first + 1 end
    if first > limit then return end
    -- A released override can leave another hole before the last surviving row.
    local order, positions, count = {}, {}, 0
    for _, index in ipairs(SortedMarkIndices(marks)) do
        if index > limit then break end
        count = count + 1
        order[count], positions[index] = index, count
        if count ~= index then marks[count], marks[index] = marks[index], nil end
    end
    -- Reserve one place per private slot without a base row, in front of the existing tail.
    local private
    for _, move in ipairs(plan) do
        local index = move.patch and move.path and move.path[3]
        if index and index <= limit and positions[index] == nil then
            positions[index] = false
            private = private or {}
            private[#private + 1] = index
        end
    end
    if private then
        table.sort(private)
        for _, index in ipairs(private) do
            count = count + 1
            positions[index] = count
        end
    end
    local shift = limit - count
    for _, move in ipairs(plan) do
        if move.patch and move.path then
            local index = move.path[3]
            if index > limit then move.path[3] = index - shift
            elseif positions[index] then move.path[3] = positions[index] end
        end
    end
    return order
end
local function HasSharedChange(changes, group)
    for _, field in ipairs(changes) do
        if group.modules[Sync.Owner(field.path)] then return true end
    end
    return false
end
local function ApplyMemberChanges(profile, group, source, changes, pending, layout, origin)
    local why, member, resolvedRoot, wroteMarks, newMarks
    local watchMarks = group.modules.resources and next(parked)
    local target, restored = MemberTarget(profile, group.modules.castbars == true)
    if pending then
        member, why = MemberSnapshot(target, group, source)
        if not member then return restored, why end
    end
    local plan, absent, fixed = PlanResourceMarks(group, source, target, layout, pending, origin)
    local rows = plan and plan.rows or fixed
    local gap, marks
    if group.modules.resources and HasResourceMarkExclusion(group) then
        marks = ResourceMarks(target)
        gap = FirstMarkGap(ResourceMarks(source), marks, group, source, target)
    end
    if pending then
        if plan and type(member.bars) == "table" then member.bars.resourceMarks = plan.rows end
        changes, why = Changes(member, source, true)
        if not changes then return restored, why end
    elseif fixed and not layout.last then
        -- Group exclusions pin positions. Fill only through the last writable edit.
        local last = LastMarkEdit(changes, fixed, nil, group, source, target, gap)
        if last > #fixed then
            local mapped = {}
            for i in pairs(ResourceMarks(baseline)) do
                if type(i) == "number" and i > 0 and (i <= #fixed or i > last) then mapped[i] = i end
            end
            changes, why = AlignedChanges({ mapped = mapped }, source, changes)
            if not changes then return restored, why end
        end
    elseif absent or rows then
        changes = layout.changes
        local last = layout.after
        if layout.last or absent then
            last = LastMarkEdit(changes, rows, plan, group, source, target, gap)
            if last == 0 then
                -- False keeps the existing binding and discards every provisional move.
                plan = false
            elseif plan then
                for slot in pairs(rows) do last = math.max(last, slot) end
                if last < (layout.last or layout.after) then
                    for _, move in ipairs(plan) do
                        if move.tail then move.path[3] = last + move.tail end
                    end
                    if plan.limit then plan.limit = last end
                end
            end
        end
        if last > 0 and not (fixed and last <= #fixed) then
            for _, slot in pairs(layout.mapped) do
                if slot <= last and not (rows and rows[slot]) then
                    changes, why = AlignedChanges(layout, source, changes, rows, last)
                    if not changes then return restored, why end
                    break
                end
            end
        end
    end
    local entries = target.profileVariants and target.profileVariants.entries
    local isExternal = entries and entries[1] and Fields.IsExternal
    changes = ScaleScreenPositionChanges(changes, group, source, target, member)
    if plan ~= false and group.modules.resources then
        newMarks = NewMarkRows(changes, plan, rows or ResourceMarks(target), group, source, target, gap)
    end
    for _, field in ipairs(changes) do
        if group.modules[Sync.Owner(field.path)] then
            local excluded
            if plan == false and IsResourceMarkField(field) then excluded = true
            elseif field.remove and IsResourceMarkField(field) and (absent or (layout and layout.last
                and not HasMarkField(rows or ResourceMarks(target), field.path))) then excluded = true
            elseif plan and IsResourceMarkField(field) then excluded = MarkExcluded(field.path, plan)
            else excluded = (gap and PastMarkGap(field.path, gap, marks)) or Excluded(field.path, group, source, target) end
            if excluded and newMarks and IsResourceMarkField(field) and newMarks[field.path[3]] then
                excluded = GroupExcluded(field.path, group)
            end
            if not excluded then
                if watchMarks and IsResourceMarkField(field) then wroteMarks = true end
                if pending then
                    field.target = target
                    pending[#pending + 1] = field
                elseif layout and IsResourceMarkField(field) then
                    -- Another member can still refuse alignment. Keep shared delta fields unmodified.
                    local writes = layout.writes or {}
                    writes[#writes + 1], writes[#writes + 2] = target, field
                    layout.writes = writes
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
    if plan and (plan.limit or plan.behind) then plan.target = target end
    return restored, nil, plan, wroteMarks
end

local PLACE_KEYS = { "screenPositionMode", "screenPositionHeight", "screenPositionWidth", "width", "frameWidth", "height",
    "frameHeight", "point", "relativePoint", "detachedPowerBarOriginX", "detachedPowerBarAnchorToClassPower" }
-- What the offsets of a frame count in.
local function PlaceReference(db, root, places)
    local place, conf = places[root], db[root]
    if not place then
        place = { msufUiScale = db.general and db.general.msufUiScale }
        for _, key in ipairs(PLACE_KEYS) do place[key] = type(conf) == "table" and conf[key] or nil end
        places[root] = place
    end
    return place
end
local function IsPlace(path) return #path == 2 and Fields.ScreenPlace[path[2]] end
-- A frame converts an imported place to this screen when it first shows. That is not an edit.
local function IsLocal(field, value, db)
    if Fields.Equal(value, field.value) then return true end
    local root, key = field.path[1], field.path[2]
    local from, to = field.at, db[root]
    if not from or type(to) ~= "table" or type(value) ~= "number" or type(field.value) ~= "number"
        or from.screenPositionMode ~= "relativeHeight" or to.screenPositionMode ~= "relativeHeight" then return false end
    local before, after = tonumber(from.screenPositionHeight), tonumber(to.screenPositionHeight)
    if not before or not after or before <= 0 then return false end
    local adapted = { [key] = field.value, detachedPowerBarAnchorToClassPower = from.detachedPowerBarAnchorToClassPower }
    adapted.detachedPowerBarOriginX = adapted.detachedPowerBarOriginX or from.detachedPowerBarOriginX
    if to.screenPositionWidth and not from.screenPositionWidth then
        -- Config.AdaptScreenPosition took the same aspect ratio for a place without a width.
        from = setmetatable({ screenPositionWidth = to.screenPositionWidth * before / after }, { __index = from })
    end
    return math.abs(ScaledPlace(adapted, root, key, from, to, before, after, from.msufUiScale) - value) < .01
end
-- The second value is the reference of a place the members have instead.
local function MemberValue(fields, edited, key, path, db)
    local value = Fields.Read(db, path)
    local field = fields and not (edited and edited[key]) and fields[key]
    if field and IsLocal(field, value, db) then return field.shared, field.was end
    return value
end
-- The same number in another reference is another place.
local function SamePlace(path, before, after)
    if not IsPlace(path) or type(before) ~= "table" or type(after) ~= "table" then return true end
    for _, key in ipairs({ "screenPositionHeight", "screenPositionWidth" }) do
        if type(before[key]) == "number" and type(after[key]) == "number" and before[key] ~= after[key] then return false end
    end
    return true
end
-- Compares what the members have with what they are to have, for the settings that were local at the baseline or are now.
local function WithoutLocal(changes, source)
    local was, wasEdited = ReadLocal(localSent)
    local now, nowEdited = ReadLocal(localNow)
    if not was and not now then return changes end
    local seen, out = {}, {}
    for _, fields in pairs({ was or now, now }) do
        for key, field in pairs(fields) do
            if not seen[key] then
                seen[key] = true
                local root = field.path[1]
                local old, oldPlace = MemberValue(was, wasEdited, key, field.path, baseline)
                local value, place = MemberValue(now, nowEdited, key, field.path, source)
                if not Fields.Equal(old, value) or not SamePlace(field.path, oldPlace or baseline[root], place or source[root]) then
                    out[#out + 1] = { path = field.path, value = value, remove = value == nil, from = place }
                end
            end
        end
    end
    for _, change in ipairs(changes) do
        if IsResourceMarkField(change) or not seen[Fields.ID(change.path)] then out[#out + 1] = change end
    end
    return out
end
-- A copy of the rows with their identity.
local function CopyMarks(marks)
    local copy = Fields.CopySnapshot(marks or {}) or {}
    for index, row in pairs(copy) do rowIDs[row] = MarkID(marks[index]) end
    return copy
end
-- Marks sync by rows, so the state of an import keeps three things: its rows, the shared rows the members have instead, and
-- links from the one to the other. An edit of an imported row reaches the shared row behind it, or adds the row if there
-- is none. Every other shared row stays as it was. Returns the shared rows with the edits since, and their links.
local function MemberMarks()
    local _, _, marks = ReadLocal(localNow)
    local live = BaseMarks()
    if not marks then return live end
    local rows, slots, last = CopyMarks(marks.shared), {}, 0
    for _, index in ipairs(SortedMarkIndices(rows)) do slots[rowIDs[rows[index]]], last = index, index end
    local imported, links, gone = {}, {}, nil
    for _, row in pairs(marks.rows) do imported[rowIDs[row]] = row end
    for _, index in ipairs(SortedMarkIndices(live or {})) do
        local row = live[index]
        local id = MarkID(row)
        local link, old = marks.links[id], imported[id]
        local slot = link and slots[link]
        local changes = old and Changes({ old }, { row }, false, true)
        imported[id] = nil
        if slot then
            links[id] = link
            for _, change in ipairs(changes or {}) do
                change.path[3] = slot
                Fields.WriteInRoot({ resourceMarks = rows }, change.path, (Fields.CopySnapshot(change.value)))
            end
        elseif not changes or changes[1] then
            last = last + 1
            rows[last], links[id] = CopyMarks({ row })[1], id
        end
    end
    -- Deleting an imported row takes the shared one along only if both were the same mark.
    for id, row in pairs(imported) do
        local slot = slots[marks.links[id]]
        if slot and SameMark(rows[slot], row) then
            gone = gone or {}
            gone[slot] = true
        end
    end
    if gone then
        local left, shift = {}, 0
        for _, index in ipairs(SortedMarkIndices(rows)) do
            if gone[index] then shift = shift + 1 else left[index - shift] = rows[index] end
        end
        rows = left
    end
    return rows, links
end
-- Puts what the members are to have in place of imported marks. Returns the rows with the identity of the snapshot's marks.
-- A full copy gives the members the imported rows: each takes the place of the one behind it.
ShareMarks = function(snapshot, full)
    local rows, links = MemberMarks()
    if not links then return rows end
    if full then
        local live, marks = BaseMarks(), ResourceMarks(snapshot)
        for index, row in pairs(marks or {}) do rowIDs[row] = links[rowIDs[live[index]]] or rowIDs[live[index]] end
        return marks, true
    end
    if type(snapshot.bars) ~= "table" then snapshot.bars = {} end
    snapshot.bars.resourceMarks = rows
    return rows
end
-- The rows an import brought, each linked to the same mark of the members, else to the one in its place.
local function ImportedMarks(shared)
    local rows, links = CopyMarks(BaseMarks()), {}
    local own, used = MatchResourceMarks(shared, rows, nil, (MarkExtent(rows)), SortedMarkIndices(rows))
    for index, row in pairs(shared) do
        local imported = rows[own[index] or not used[index] and index]
        if imported then links[rowIDs[imported]] = rowIDs[row] end
    end
    return { rows = rows, shared = shared, links = links }
end
function Sync.Flush(full, incoming)
    CheckStore()
    if activeName then parked[activeName] = nil end
    if Variants.IsRecording and Variants.IsRecording() then return false,"finish editing the variant first" end
    local groups=Groups()
    if #groups==0 then
        if next(parked) then parked = {} end
        SetBaseline(nil)
        return true
    end
    local source,why=Variants.BaseSnapshot(MSUF_DB,true)
    if not source then return false,why end
    local live, relinked = ShareMarks(source, full)
    local changes, pending, errorText
    if full then
        -- Check every member before replacing any settings.
        pending = {}
    elseif activeName==MSUF_ActiveProfile and baseline then
        changes,errorText=Changes(baseline,source)
        if not changes then return false,errorText end
        changes=WithoutLocal(changes,source)
    else
        SetBaseline(source, MSUF_ActiveProfile, nil, live)
        return true
    end
    local layout, sameRows = SourceMarkLayout(source, live)
    if layout and not full then
        layout.changes, errorText = AlignedChanges(layout, source, changes)
        if not layout.changes then return false, errorText end
    elseif sameRows and not full and changes[1] then
        layout = FieldMarkLayout(source, changes)
    elseif not full and changes[1] then
        -- No row IDs exist before the first insertion. The delta already contains every new leaf.
        local current = ResourceMarks(source)
        if current and next(current) then
            local initial = ResourceMarks(baseline) or {}
            if not next(initial) then
                local last, count = MarkExtent(current)
                layout = { before = 0, after = last, mapped = {}, changes = changes, initial = initial, gap = count < last }
            end
        end
    end
    local profiles=MSUF_GlobalDB.profiles
    local restored, remapPending, bindings, touched, compact
    for _,group in ipairs(groups) do
        if group.members[MSUF_ActiveProfile] then
            local bind = (layout or full) and group.modules.resources and not HasResourceMarkExclusion(group)
            local shared = pending or (layout and group.modules.resources) or HasSharedChange(changes, group)
            for name in pairs(group.members) do
                local target = profiles[name]
                -- Without a shared change a member stays packed: unpacking and repacking it costs a whole migration.
                if not errorText and name ~= MSUF_ActiveProfile and type(target) == "table"
                    and (shared or not MSUF.DefaultsSchema.HasCurrentSparseProfile(target)) then
                    local expanded, plan, wroteMarks
                    local bound = bind and markSlots and markSlots.bound
                    local origin = bound and bound[name]
                    expanded, errorText, plan, wroteMarks = ApplyMemberChanges(target, group, source, changes, pending, layout, origin)
                    if wroteMarks or (plan and next(parked)) then
                        if pending or layout then
                            touched = touched or {}
                            touched[name] = true
                        else
                            ChangeParked(name)
                        end
                    end
                    if bind and not errorText and (plan ~= false or (sameRows and origin)) then
                        bindings = bindings or {}
                        if plan == false then bindings[name] = origin
                        elseif layout and layout.initial then bindings[name] = layout.initial
                        -- The first full copy can precede the first row IDs.
                        elseif not layout and not sameRows then bindings[name] = ResourceMarks(source)
                        else bindings[name] = origin and origin.base or origin or ResourceMarks(baseline) end
                    end
                    if plan and plan.limit then
                        compact = compact or {}
                        compact[name] = plan
                    end
                    if plan then
                        remapPending = remapPending or {}
                        remapPending[#remapPending + 1] = plan
                    end
                    if expanded and name ~= incoming then
                        restored = restored or {}
                        restored[#restored + 1] = name
                    end
                end
            end
        end
    end
    if not errorText then
        if remapPending then
            for _, plan in ipairs(remapPending) do ApplyMarkPlan(plan) end
        end
        if pending then
            for _, field in ipairs(pending) do WriteField(field.target, field, source) end
        elseif layout and layout.writes then
            local writes = layout.writes
            for i = 1, #writes, 2 do WriteField(writes[i], writes[i + 1], source) end
        end
        if compact then
            for name, plan in pairs(compact) do
                compact[name] = CloseMarkGaps(plan)
            end
        end
        if remapPending then
            for _, plan in ipairs(remapPending) do
                local target = plan.target
                if plan.behind then
                    Variants.MoveMarksBehind(ResourceMarks(target) or plan.marks, target.profileVariants.entries, plan.behind)
                end
            end
        end
    end
    if restored then MSUF.DefaultsSchema.CompactInactiveProfiles(MSUF_GlobalDB, restored) end
    if errorText then return false,errorText end
    if touched then
        for name in pairs(touched) do ChangeParked(name) end
    end
    -- A full copy gave the members the local settings too.
    if full then localEpoch = localEpoch + 1 end
    SetBaseline(source, MSUF_ActiveProfile, sameRows and not relinked, not relinked and live or nil)
    if bindings and markSlots then
        if layout and not sameRows then
            -- Members first aligned together share the same snapshot of surviving rows.
            local remapped = {}
            for name, origin in pairs(bindings) do
                local rows = remapped[origin]
                if not rows then
                    rows = AlignMarks(origin, layout)
                    for slot, mark in pairs(ResourceMarks(source)) do rows[slot] = rows[slot] or mark end
                    remapped[origin] = rows
                end
                bindings[name] = rows
            end
        end
        if compact then
            for name, order in pairs(compact) do
                if bindings[name] then bindings[name] = { base = bindings[name], order = order } end
            end
        end
        markSlots.bound = bindings
    end
    if incoming and incoming ~= activeName and markSlots then
        local bound = KeepShared(markSlots.bound, activeName, groups)
        if bound then parked[activeName] = { marks = ResourceMarks(source), bound = bound } end
    end
    return true
end
function Sync.CaptureLocal() return localNow end
local function LocalSnapshot()
    return activeName == MSUF_ActiveProfile and baseline or Variants.BaseSnapshot(MSUF_DB, true)
end
-- Before an import or a restored version replaces settings of the active profile. Edits that wait reach the members first.
-- The returned function runs after the replacement. Both work without a sync group: one can be made before the Undo.
function Sync.BeginLocal()
    local bound = Sync.Flush() and markSlots and markSlots.bound
    local before, rows, shared = LocalSnapshot(), CopyMarks(BaseMarks()), CopyMarks((MemberMarks()))
    return function()
        local after = LocalSnapshot()
        local changes = before and after and Changes(before, after)
        if not changes then return end
        local fields, edited, marks = ReadLocal(localNow)
        local live, was, at = BaseMarks() or {}, {}, {}
        local changed = not Fields.Equal(rows, live)
        if changed then marks = ImportedMarks(shared)
        else for index, row in pairs(live) do rowIDs[row] = rowIDs[rows[index]] end end
        local kept = {}
        for key, field in pairs(fields or {}) do
            if not (edited and edited[key]) then kept[key] = field end
        end
        local function Keep(path, value)
            local key, place = Fields.ID(path), IsPlace(path)
            local member, reference = MemberValue(fields, edited, key, path, before)
            kept[key] = { path = path, value = value, shared = member,
                was = place and (reference or PlaceReference(before, path[1], was)) or nil,
                at = place and PlaceReference(after, path[1], at) or nil }
        end
        for _, change in ipairs(changes) do
            local path = change.path
            if not IsResourceMarkField(change) then
                changed = true
                Keep(path, change.value)
                -- The same offset in another reference is a new place, too.
                if #path == 2 and SCREEN_PLACE_MEMBER[path[2]] and type(after[path[1]]) == "table" then
                    for key in pairs(Fields.ScreenPlace) do
                        local value = after[path[1]][key]
                        if type(value) == "number" then Keep({ path[1], key }, value) end
                    end
                end
            end
        end
        if changed then
            localNow = LocalState(kept, nil, marks)
            localSent = localNow
        end
        if baseline and activeName == MSUF_ActiveProfile then
            local sharedRows = ShareMarks(baseline)
            SetMarkSlots(ResourceMarks(baseline), sharedRows)
            if markSlots then markSlots.bound = bound or nil end
        end
    end
end
-- The history put the settings of this state back.
function Sync.RestoreLocal(state) localNow = state end
-- A step of the history: a local setting it edits goes to the members from now on, and its Undo makes it local again.
-- Returns that as one more change of the step (an import brings its own) and the table this state holds besides the older ones.
function Sync.EditLocal(diff)
    local fields, edited, marks = ReadLocal(localNow)
    if not fields then return end
    local before, after, external = {}, {}, false
    for _, change in ipairs(diff) do
        local path = change.path
        if path[1] == "syncLocal" then return nil, { fields, marks } end
        if path[1] == "profileDB" and path[2] then
            local inner = { unpack(path, 2) }
            Fields.Write(before, inner, change.before)
            Fields.Write(after, inner, change.after)
        end
        external = external or path[1] == "externalProviders"
    end
    local hit, newMarks
    local function Edit(key)
        if edited and edited[key] or hit and hit[key] then return end
        if not hit then
            hit = {}
            for old in pairs(edited or {}) do hit[old] = true end
        end
        hit[key] = true
    end
    for _, change in ipairs(Changes(before, after) or {}) do
        local key = Fields.ID(change.path)
        local field, conf = fields[key], after[change.path[1]]
        local converted = field and field.at and type(conf) == "table" and conf.screenPositionHeight
            and IsLocal(field, change.value, MSUF_DB)
        if field and not converted then Edit(key) end
        if marks and not newMarks and IsResourceMarkField(change) then
            local shared, links = MemberMarks()
            newMarks = { rows = CopyMarks(BaseMarks()), shared = shared, links = links }
        end
    end
    -- A provider's step has paths of its own, and an overlay of a variant is no edit.
    local db = external and MSUF_DB
    if db and Variants.IsMaterialized(db) then db = Variants.BaseSnapshot(db, true) end
    if db then
        for key, field in pairs(fields) do
            if Fields.IsExternal(field.path[1]) and not Fields.Equal(Fields.Read(db, field.path), field.value) then Edit(key) end
        end
    end
    if not hit and not newMarks then return end
    local old = localNow
    localNow = LocalState(fields, hit or edited, newMarks or marks)
    return { path = { "syncLocal" }, before = old, after = localNow }, { hit, newMarks }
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
    -- Only uninterrupted sharing preserves the receiver's established order.
    local kept = ok and markSlots and markSlots.bound
    if kept or next(parked) then
        local before = Groups()
        kept = KeepShared(kept, MSUF_ActiveProfile, before, clean)
        for source, saved in pairs(parked) do
            if not KeepShared(saved.bound, source, before, clean) then parked[source] = nil end
        end
    end
    MSUF_GlobalDB.global=MSUF_GlobalDB.global or {}
    MSUF_GlobalDB.global.profileSyncGroups=clean
    SetBaseline(nil)
    Sync.Activate()
    if markSlots and kept then markSlots.bound = kept end
    Sync.RefreshEvents()
    return true
end
Sync.Report=Report
function Sync.ForgetMember(name)
    ChangeReceiver(markSlots and markSlots.bound, name)
    ChangeParked(name)
end
function Sync.RenameOrDelete(name,replacement)
    ChangeReceiver(markSlots and markSlots.bound, name, replacement)
    ChangeParked(name, replacement)
    for _,group in ipairs(Groups()) do
        if group.members[name] then group.members[name]=nil
            if replacement then group.members[replacement]=true end end
    end
    if activeName==name and replacement then activeName=replacement end
end
function Sync.GetGroups() return Fields.Copy(Groups(),0,nil,{count=0,limit=16384,maxDepth=16}) end
