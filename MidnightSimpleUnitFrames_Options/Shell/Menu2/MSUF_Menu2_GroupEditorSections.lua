local _, MSUF = ...
local M = MSUF.MSUF2
local Sections = {}
M.GroupEditorSections = Sections

local companionKeys = { ["Pet frames"] = "pets", ["Allied boss frames"] = "friendlyBoss" }
Sections.CompanionKeys = companionKeys
Sections.Titles = { pets = "Pet frames", friendlyBoss = "Friendly boss frames" }
local owners = {}
for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do owners[entry.value] = M.UnitEditorSections.Sentence(entry.text) end
local companions = { pets = {}, friendlyBoss = {} }

function Sections.TakeCompanion(part, owner)
    local tab = companionKeys[part.key]
    if not tab then return end
    part.key, part.owner, part.companion = owner, owner, tab
    part.label, part.category = owners[owner], ""
    for _, row in ipairs(part.settings) do row.groupOwner = owner end
    companions[tab][owner] = part
    return true
end

function Sections.Companions(tab, build)
    local parts = {}
    for _, scope in ipairs(M.GroupSpecs.SCOPE_VALUES) do
        if not companions[tab][scope.value] then build(scope.value) end
        local part = companions[tab][scope.value]
        if part then parts[#parts+1] = part end
    end
    return parts
end

function Sections.Resolve(owner, page, exact, build)
    if page ~= "gf_layout" or not owners[owner] or not exact then return end
    build(owner)
    for tab, groups in pairs(companions) do
        local part = groups[owner]
        if part then
            for _, row in ipairs(part.settings) do
                if row.page == page and (not exact.controlId or exact.controlId == row.control)
                    and (not exact.settingKey or exact.settingKey == row.savedKey)
                    and (not exact.sectionId or exact.sectionId == row.section)
                    and (exact.controlId or exact.settingKey or exact.sectionId) then return tab end
            end
        end
    end
end

-- Keep the role filters and conditional text colors beside the switch
-- that enables them, even on clients without threat text.
local statusOwners = {}
for _, spec in ipairs(M.GroupSpecs.GF_STATUS_ICON_SPECS) do
    if spec.value == "roleIcon" then
        statusOwners.roleIconShowTank, statusOwners.roleIconShowHealer, statusOwners.roleIconShowDPS = spec.text, spec.text, spec.text
    elseif spec.value == "levelText" then
        statusOwners.levelTextDifficultyColor = spec.text
    elseif spec.value == "threatText" then
        statusOwners.threatTextColorCurve, statusOwners.threatTextBackground = spec.text, spec.text
    end
end
local visibility = { showSolo=true, showPlayer=true, showPartyInRaid=true, hideInClientScene=true, hideInHousing=true,
    hideMythicGroupsFiveToEight=true, hideOfflineDelay=true, hideOfflineInCombat=true, hideOfflineEnabled=true }
function Sections.Destination(scope, key, field, row)
    if row.section == "bars_outline" then return "Frame Outline" end
    if (row.control == "menu2.opt.bars.global.textures.foreground" or row.control == "menu2.opt.bars.global.textures.background") then return "Textures" end
    if scope == "priority" then return row.section == "who_appears" and "Whole group" or key end
    if row.section == "transparency" or field == "oocFadeEnabled" or field == "offlineAlpha" or field == "offlineFadeEnabled" then return "Opacity" end
    if key == "Status icons" and statusOwners[field] then return statusOwners[field] end
    if visibility[field] then return "Visibility" end
    if field == "reverseFill" then row.kind, row.label = "dropdown", "Fill direction" end
    if field == "gfBarMode" or field == "reverseFill" or field == "slantedBarDirection" then return "Health" end
    if field == "width" or field == "height" then return "Member frame" end
    if field == "spacing" then return "Whole group" end
    if row.section == "sorting" or row.section == "scaling" then return row.section == "sorting" and "Sorting" or "Scaling" end
    if row.section == "anchoring" or field == "anchorPoint" or field == "anchorToFrame" then return "Anchor" end
    if row.section == "fonts_global_font" or row.section == "fonts_text_style" then return "Text settings" end
    if field == "textLeft" or field == "textCenter" or field == "textRight" or field == "textDelimiter"
        or field == "textLayer" or field == "hpFullValueShort" or field == "healthTextDecimals" then return "Health text" end
    if field == "powerFullValueShort" then return "Power text" end
    if row.section == "name_bar" then return "Name bar" end
    if key == "Highlights" and field:find("^portrait") then return "Portrait" end
    if key == "Auras" and row.control:find(".auras.spell.style.",1,true) then return "Spell indicators" end
    return key
end

local common = {
    ["Whole group"] = "growth unitsPerColumn spacing maxColumns",
    ["Member frame"] = "width height frameScaleMode frameScaleManual frameBarShape barBgFillMode barBgColorMode",
    Visibility = "showPlayer showSolo showPartyInRaid hideOfflineEnabled hideInHousing",
    Opacity = "hpBarAlpha oocFadeEnabled oocFadeAlpha alphaExcludeTextPortrait",
    Anchor = "anchorToFrame anchorPoint offsetX offsetY",
    Sorting = "sortMode sortByRole playerFirstInRole sortAlphabeticalWithinRole",
    Scaling = "frameScaleMode frameScaleManual layoutTiersEnabled",
    Health = "gfBarMode barTexture enableGradient healthLossStyle reverseFill slantedBarDirection healthTenths",
    Power = "powerFillDirection powerBarDetached powerHeight powerShowHealer powerShowTank powerShowDamager",
    Name = "nameFontSize nameAnchor shortening.format max.length nameColorMode hideNameOnDeadOffline deadSkull",
    ["Name bar"] = "nameBarHeight nameBarAlpha",
    ["Health text"] = "textLeft hpTextLeftFontSize textCenter hpTextCenterFontSize textRight hpTextRightFontSize healthTextDecimals hpFullValueShort",
    ["Power text"] = "powerTextLeft powerTextLeftFontSize powerTextCenter powerTextCenterFontSize powerTextRight powerTextRightFontSize powerFullValueShort",
    ["Text settings"] = "fontOutline fontTextAlpha textBackdrop fontMonochrome",
    Portrait = "portraitRender portraitPlacement portraitShape portraitSizeMode portraitSizeOverride portraitWidth portraitHeight",
    Highlights = "aggroOutlineMode",
    Textures = "barTexture barBackgroundTexture powerBarTexture powerBarBgTexture",
    ["Frame Outline"] = "barOutlineThickness barOutlineTexture barOutlineColor barOutlineColorA barOutlineClassColor",
    ["Dispel Symbol"] = "dispelSymbolTrigger dispelSymbolStyle dispelSymbolAnchor dispelSymbolMode",
    ["Dispel Overlay"] = "dispelOverlayTrigger dispelOverlayMode dispelOverlayAlpha",
    ["Healer mana bars"] = "healerManaWidth healerManaHeight healerManaShowValue healerManaTextSize",
    ["Member targets"] = "targetsIncludePlayer targetsAttach targetsAttachPoint targetsWidth targetsHeight targetsSpacing targetsColumns targetsTextSize",
    ["Corner indicators"] = "ciSize ciSlotTL ciSlotTR ciSlotBL ciSlotBR",
    ["Absorb (positive)"] = "absorbBarTexture absorbAnchorMode absorbBarOpacity",
    ["Absorb (negative)"] = "healAbsorbBarTexture healAbsorbAnchorMode healAbsorbBarOpacity",
    ["Heal Prediction"] = "healPredAllHealers healPredAnchorMode healPredictionBarOpacity",
    Auras = "renderer dynamicScale",
    Lane = "size max perRow spacing anchor growth showCooldown showStacks",
    pets = "petsWidth petsHeight petsMaxCount petsColumns petsHealPrediction petsHoTsEnabled",
    friendlyBoss = "friendlyBossHealerOnly friendlyBossWidth friendlyBossHeight friendlyBossColumns",
    Priority = "maxFrames autoTanks growth unitsPerColumn spacing",
}
for key, list in pairs(common) do
    local rank, values = 0, {}
    for name in list:gmatch("%S+") do rank = rank + 1 values[name] = rank end
    common[key] = values
end
local categories = {
    ["Whole group"]="Frame", ["Member frame"]="Frame", Anchor="Frame", Visibility="Frame", Opacity="Opacity", ["Range fade"]="Frame",
    Sorting="Frame", Scaling="Frame",
    Health="Bars", Power="Bars", Textures="Bars", ["Frame Outline"]="Bars",
    Highlights="Bars", ["Target Highlight"]="Bars", ["Focus Highlight"]="Bars", ["Boss target border"]="Bars", ["Group Border"]="Bars",
    ["Absorb (positive)"]="Bars", ["Absorb (negative)"]="Bars", ["Heal Prediction"]="Bars",
    ["Show power bar border"]="Bars", ["Healer mana bars"]="Bars",
    Name="Text", ["Name bar"]="Text", ["Health text"]="Text", ["Power text"]="Text", ["Text settings"]="Text",
    Auras="Auras", Buffs="Auras", Debuffs="Auras", Externals="Auras", ["Spell indicators"]="Auras", ["Buff coverage"]="Auras",
    Dispel="Auras", ["Dispel Overlay"]="Auras", ["Dispel Symbol"]="Auras", ["Debuff Stripe"]="Auras",
    Portrait="Portrait", ["Group Number"]="Status icons", ["Member targets"]="Member targets",
}
local ranks = {
    ["Member frame"] = 1, Anchor = 2, Visibility = 3, ["Range fade"] = 5, Sorting = 6, Scaling = 7,
    Health = 1, Power = 2, Textures = 3, ["Frame Outline"] = 4, Highlights = 5, ["Target Highlight"] = 6, ["Focus Highlight"] = 7,
    ["Boss target border"] = 8, ["Group Border"] = 9, ["Show power bar border"] = 10,
    ["Absorb (positive)"] = 11, ["Absorb (negative)"] = 12, ["Heal Prediction"] = 13, ["Healer mana bars"] = 14,
    Name = 1, ["Name bar"] = 2, ["Health text"] = 3, ["Power text"] = 4, ["Text settings"] = 5,
    Auras = 1, Buffs = 2, Debuffs = 3, Externals = 4, ["Spell indicators"] = 5, ["Buff coverage"] = 6,
    Dispel = 7, ["Dispel Overlay"] = 8, ["Dispel Symbol"] = 9, ["Debuff Stripe"] = 10,
}
function Sections.PartRank(part) return ranks[part.key] or 99 end
Sections.Order = { "Frame", "Bars", "Text", "Auras", "Portrait", "Status icons", "Member targets" }
local laneTitles = { layout = "Layout", filters = "Filters", ordering = "Sorting", behavior = "Sorting",
    bars = "Bars", blacklist = "Blacklist", whitelist = "Whitelist" }
-- Long sections of single parts, split by what their rows are for: the row's saved field names its section.
local regroup = {
    Sorting = { classOrder = "Class order", sortClassPriority = "Class order", roleOrder = "Role order", sortRolesAcrossRaid = "Role order" },
    Portrait = { portraitBorderArt = "Border", portraitBorderDirection = "Border", portraitBorderStyle = "Border",
        portraitBorderThickness = "Border", portraitEdgeSoftness = "Border", portraitFillBorder = "Border",
        portraitModelInstanceCombat = "3D and zoom", portraitModelRotation = "3D and zoom", portraitPanX = "3D and zoom",
        portraitPanY = "3D and zoom" },
    ["Power text"] = { powerFullValueShort = "Format", powerTextDelimiter = "Format", powerTextLeftHidePercentSymbol = "Format",
        powerTextCenterHidePercentSymbol = "Format", powerTextRightHidePercentSymbol = "Format" },
}
function Sections.Prepare(part, scope)
    part.sharedSection, part.groupBlocks = true, true
    if not part.companion then part.category = categories[part.key] or part.category or part.key end
    local ranks = common[part.companion or part.lane and "Lane" or scope == "priority" and part.key == "Whole group" and "Priority" or part.key]
    local split = regroup[part.key]
    local isSpellIndicators = part.key == "Spell indicators"
    local isPriority = scope == "priority"
    local isLane = part.lane ~= nil
    local unitSections = M.UnitEditorSections
    if part.key == "Name" then unitSections.LinkNameFormat(part) end
    local PadStub, StyleFeature, GroupTitle = unitSections.PadStub, unitSections.StyleFeature, unitSections.GroupTitle
    local settings = part.settings
    for i = 1, #settings do
        local s = settings[i]
        local control = s.control
        if isLane and control:match("%.blacklist%.add%-preset%-set$") then s.label = "Blacklist set" end
        if (isPriority and control:find(".group.pins.", 1, true)) or PadStub(control) then s.editorTwin = true end
        local field
        if split or (ranks and not s.layer and not s.status) then
            field = s.savedKey:match("([^.]+)$")
        end
        local key
        if s.status then
            key = control:match("([^.]+)$")
            s.basicRank = key == "anchor" and 1 or key == "iconstyle" and 2 or nil
        elseif ranks and not s.layer then
            local rank = ranks[field]
            if not rank then
                local suffix = control:match("([^.]+%.[^.]+)$")
                rank = suffix and ranks[suffix]
                if not rank then
                    key = control:match("([^.]+)$")
                    rank = key and ranks[key]
                end
            end
            if field == "renderer" and control:sub(-9) ~= ".renderer" then rank = nil end
            s.basicRank = rank
        end
        if isLane and field == "showCooldown" then s.label = "Show remaining time" end
        local tool = isLane and (s.prepareValue or ""):match("_([^_]+)$")
        if s.textSlot then s.detailGroup = s.textSlot == "left" and "Left" or s.textSlot == "right" and "Right" or "Center"
        elseif s.status and s.layer then s.detailGroup = "Layer"
        else
            -- The style rows of an aura lane go by the feature they shape, as in the unit editor.
            s.detailGroup = laneTitles[tool] or tool == "style" and not s.layer and StyleFeature(s.section or "")
                or GroupTitle(s.group)
        end
        if isLane and control:match("%.animate%-new%-icons$") then s.detailGroup, s.keepHeading = "Aura animations", true end
        if split then
            s.detailGroup = split[field] or s.detailGroup
        end
        if isSpellIndicators then
            key = key or control:match("([^.]+)$")
            if key == "container-selector" or key == "tool-selector" then s.editorTwin = true end
        end
    end
    if part.key == "Anchor" then unitSections.LinkAnchorFields(part) end
end
