--- Shell/Menu2/Search/MSUF_Menu2_Search_Routing.lua
--- Search target routing, accordion state, and anchor scrolling.
---
--- Search routing is UI navigation only: it may expand sections and scroll to anchors, but it
--- should not change the setting value behind the matched control. Combat checks stay here so
--- routing does not try to focus protected edit-mode surfaces at unsafe times.
local addonName, MSUF = ...
MSUF = MSUF or {}
local ExportPublic = MSUF.ExportPublic
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/Menu2/Search/MSUF_Menu2_Search_Routing.lua")

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local C_Timer = M.MenuTimer or _G.C_Timer
local Theme = M.Theme or {}

local Search = M.Search or {}
M.Search = Search
local C = Search._RoutingContext or {}

M = C.M or M
local NormalizeSearchText = C.NormalizeSearchText
local SearchCombatLocked = C.SearchCombatLocked
local ContentWidth = C.ContentWidth
local ContentHeight = C.ContentHeight
local DASHBOARD_ROUTE_RECOVERY = C.DASHBOARD_ROUTE_RECOVERY
local DASHBOARD_ROUTE_SCALING = C.DASHBOARD_ROUTE_SCALING
local Lines = M.Lines
local KeySetFromWords = M.KeySetFromWords

if not (NormalizeSearchText and SearchCombatLocked and ContentWidth and ContentHeight) then return end

local function SearchAnchorOwnership(wrapper, anchor)
    if not (wrapper and anchor and anchor.GetTop) then return false, nil end
    local node = anchor
    while node do
        if node == wrapper then return true, nil end
        if node._msuf2PageOwnerWrapper == wrapper then
            local record = node._msuf2StickyPageHeaderRecord
            local fixedRoot = record and record.active and not record.disposed
                and record.section == node and node or nil
            return true, fixedRoot
        end
        node = node.GetParent and node:GetParent() or nil
    end
    return false, nil
end

local function ExtractExpandedSectionId(controlId)
    if type(controlId) ~= "string" then return nil end
    return controlId:match("^menu2%.[^.]+%.section%.([^.]+)%.expanded%.colors$")
end

local function StripFontEditorScopePrepare(pageKey, exactTarget)
    if pageKey ~= "opt_fonts" or exactTarget.prepareKind ~= "editorScope" then return exactTarget end
    local copy = {}
    for k, v in pairs(exactTarget) do
        if k ~= "prepareKind" and k ~= "prepareValue" then copy[k] = v end
    end
    return copy
end

local function IsResourceColorSlot(pageKey, controlId)
    local colors = pageKey == "opt_colors" and M.ColorsPage
    local slots = colors and colors.NATIVE_CLASS_POWER_COLOR_STATES
    return slots and (slots[controlId] or 0) > 0
end

local function ResolveExactSearchAnchor(pageKey, exactTarget)
    if type(exactTarget) ~= "table" then return nil, nil end
    local controlId = tostring(exactTarget.controlId or "")
    local sectionId = tostring(exactTarget.sectionId or "")
    if sectionId == "" and controlId ~= "" then
        sectionId = ExtractExpandedSectionId(controlId) or ""
    end
    local declaredSection
    if sectionId ~= "" then
        local entry = M.cache and M.cache[pageKey]
        local sections = entry and entry.sections
        local section = sections and sections[sectionId]
        local visible = section and section.IsVisible and section:IsVisible()
        if not visible and entry and type(entry._msuf2ResolveMissingSection) == "function" then
            -- Some pages (currently Colors) build selector-owned section groups
            -- lazily. Activate/materialize the declared exact section before
            -- resolving its runtime control; otherwise a changelog/search link
            -- can fail on a cold page or resolve a widget under a hidden group.
            declaredSection = entry._msuf2ResolveMissingSection(sectionId)
        end
        entry = M.cache and M.cache[pageKey]
        declaredSection = (entry and entry.sections and entry.sections[sectionId]) or declaredSection
        -- A lazy accordion section builds its content before the catalog lookup.
        if declaredSection and M.Widgets and M.Widgets.EnsureSectionContent then M.Widgets.EnsureSectionContent(declaredSection) end
    end
    local catalog = M.RuntimeControlCatalog
    if controlId ~= "" then
        if not (catalog and type(catalog.ResolveExactTarget) == "function") then return nil, false, true end
        local record, widget = catalog.ResolveExactTarget(pageKey, StripFontEditorScopePrepare(pageKey, exactTarget))
        if widget then
            if widget._msuf2PrepareExactSearchTarget and not widget._msuf2ExactTargetKinds then
                widget:_msuf2PrepareExactSearchTarget(exactTarget)
            end
            local anchor = record.anchor
                or (widget.IsShown and not widget:IsShown() and widget._msuf2ContextColorSearchAnchor) or widget
            return anchor, true, true
        end
        if declaredSection and ExtractExpandedSectionId(controlId) then
            return declaredSection, true, true
        end
        return nil, false, true
    end
    local settingKey = tostring(exactTarget.settingKey or "")
    if settingKey == "" then
        -- A section identity is sufficient for section/color results. Virtual
        -- sections may resolve to their owning feature row through the page.
        if declaredSection and declaredSection._msuf2PrepareExactSearchTarget then
            local anchor = declaredSection:_msuf2PrepareExactSearchTarget(exactTarget)
            if anchor and anchor ~= true then return anchor, true, true end
        end
        if sectionId ~= "" then return declaredSection, declaredSection ~= nil, true end
        return nil, false, false
    end
    if not (catalog and type(catalog.FindBySettingKey) == "function") then return nil, false, true end
    local _, widget = catalog.FindBySettingKey(settingKey, pageKey, exactTarget)
    if widget then
        if type(widget._msuf2PrepareExactSearchTarget) == "function" then
            widget:_msuf2PrepareExactSearchTarget(exactTarget)
        end
        return widget, true, true
    end
    return nil, false, true
end

local function FindCurrentSearchAnchor(pageKey, query, fallback, preferredAnchor, exactTarget)
    local exactAnchor, exactMatched = ResolveExactSearchAnchor(pageKey, exactTarget)
    if exactMatched then
        local wrapper = M.cache and M.cache[pageKey] and M.cache[pageKey].wrapper
        if pageKey == "opt_colors" and exactAnchor then
            local record = exactAnchor._msuf2RuntimeControlRecord
            if IsResourceColorSlot(pageKey, record and record.controlId) and not exactAnchor:IsVisible() then return nil, false, true end
        end
        if SearchAnchorOwnership(wrapper, exactAnchor) then return exactAnchor, true end
        return nil, false
    end
    -- Page-only help stops at the page. Missing exact targets fail closed;
    -- query wording and visible labels never select a different widget.
    return nil, false
end

local function OpenAnchorCollapsibles(region)
    local entries, seen = {}, {}
    local parent = region
    while parent do
        local entry = parent._msuf2CollapsibleEntry
        if entry and not seen[entry] then
            seen[entry] = true
            entries[#entries + 1] = entry
        end
        parent = parent.GetParent and parent:GetParent() or nil
    end

    local opened = false
    for i = #entries, 1, -1 do
        local entry = entries[i]
        if entry and not entry.open and entry.SetOpenImmediate then
            -- Search and focus open at once; only a header click animates. An animated
            -- open would make the scroll target below chase a page that is still growing.
            entry._msuf2AutoOpened = nil
            entry.SetOpenImmediate(true)
            opened = true
        end
    end
    return opened
end

local function RegionDescendsFrom(region, ancestor)
    local node = region
    while node do
        if node == ancestor then return true end
        node = node.GetParent and node:GetParent() or nil
    end
    return false
end

local function FixedPreviewExpanderForAnchor(region)
    local node = region
    while node do
        local expander = node._msuf2FixedPreviewExpanderRecord
        if not expander then
            local header = node._msuf2FixedPagePreviewRecord or node._msuf2StickyPageHeaderRecord
            expander = header and header.previewExpander
        end
        if expander and not expander.disposed then return expander end
        node = node.GetParent and node:GetParent() or nil
    end
    return nil
end

local function OpenHiddenFixedPreviewAnchor(region)
    local expander = FixedPreviewExpanderForAnchor(region)
    if not expander or expander.expanded or type(expander.Open) ~= "function" then return false end
    if expander.button and RegionDescendsFrom(region, expander.button) then return false end

    -- Compact presentation deliberately hides secondary preview controls. Only
    -- expand for one of those hidden/clipped targets; visible title/chrome
    -- results keep the user's compact state intact.
    local hidden = false
    local node = region
    while node do
        if node.IsShown and not node:IsShown() then
            hidden = true
            break
        end
        if node == expander.section then break end
        node = node.GetParent and node:GetParent() or nil
    end
    local box = expander.box
    if not hidden and box and RegionDescendsFrom(region, box)
        and region.GetTop and region.GetBottom and box.GetTop and box.GetBottom
    then
        local top, bottom = region:GetTop(), region:GetBottom()
        local boxTop, boxBottom = box:GetTop(), box:GetBottom()
        if top and bottom and boxTop and boxBottom and (bottom > boxTop or top < boxBottom) then hidden = true end
    end
    if not hidden then return false end
    return expander:Open("SEARCH_FIXED_PREVIEW_TARGET") == true
end

local function ClampScrollOffset(offset)
    offset = math.max(0, tonumber(offset) or 0)
    local childH = (M.scrollChild and M.scrollChild.GetHeight and M.scrollChild:GetHeight()) or ContentHeight()
    local frameH = (M.scrollFrame and M.scrollFrame.GetHeight and M.scrollFrame:GetHeight()) or ContentHeight()
    local maxScroll = math.max(0, childH - frameH)
    if offset > maxScroll then offset = maxScroll end
    return offset
end

local SEARCH_ANCHOR_TOP_INSET = 44

local function SearchAnchorOffset(wrapper, region, topInset)
    if not (wrapper and region and wrapper.GetTop and region.GetTop) then return nil end
    local wrapperTop = wrapper:GetTop()
    local regionTop = region:GetTop()
    if not (wrapperTop and regionTop) then return nil end
    return ClampScrollOffset((wrapperTop - regionTop) - (tonumber(topInset) or SEARCH_ANCHOR_TOP_INSET))
end

local function HighlightSearchAnchor(wrapper, region, fixedRoot, exactControl)
    local owner = fixedRoot or wrapper
    if not (owner and region and owner.GetTop and region.GetTop) then return end
    local ownerTop = owner:GetTop()
    local regionTop = region:GetTop()
    if not (ownerTop and regionTop) then return end

    local highlight = owner._msuf2SearchHighlight
    if not highlight then
        highlight = PixelLayoutRegion(CreateFrame("Frame", nil, owner))
        highlight:EnableMouse(false)
        local fill = PixelLayoutRegion(highlight:CreateTexture(nil, "BACKGROUND"))
        fill:SetAllPoints()
        fill:SetColorTexture(0.20, 0.58, 1.00, 0.16)
        local top = PixelLayoutRegion(highlight:CreateTexture(nil, "ARTWORK"))
        top:SetHeight(1)
        top:SetPoint("TOPLEFT")
        top:SetPoint("TOPRIGHT")
        top:SetColorTexture(0.38, 0.78, 1.00, 0.65)
        local bottom = PixelLayoutRegion(highlight:CreateTexture(nil, "ARTWORK"))
        bottom:SetHeight(1)
        bottom:SetPoint("BOTTOMLEFT")
        bottom:SetPoint("BOTTOMRIGHT")
        bottom:SetColorTexture(0.38, 0.78, 1.00, 0.45)
        highlight._msuf2Anim = highlight:CreateAnimationGroup()
        if Theme.TrackMenuAnimationGroup then Theme.TrackMenuAnimationGroup(highlight._msuf2Anim) end
        local fade = highlight._msuf2Anim:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0)
        fade:SetStartDelay(0.75)
        fade:SetDuration(0.75)
        highlight._msuf2Anim:SetScript("OnFinished", function()
            if highlight then highlight:Hide() end
        end)
        owner._msuf2SearchHighlight = highlight
    end
    if highlight._msuf2Anim and highlight._msuf2Anim.Stop then highlight._msuf2Anim:Stop() end
    -- A control can live in a scaled scroll child or a narrow inspector. Native
    -- anchors follow its rendered rectangle and inherit clipping from that parent.
    local parent = exactControl and region:GetParent() or owner
    if highlight:GetParent() ~= parent then highlight:SetParent(parent) end
    local levelOwner = exactControl and region.GetFrameLevel and region or parent
    highlight:SetFrameLevel((levelOwner:GetFrameLevel() or 1) + 40)
    highlight:ClearAllPoints()
    if exactControl then
        highlight:SetAllPoints(region)
    else
        local offset = math.max(0, ownerTop - regionTop)
        highlight:SetPoint("TOPLEFT", owner, "TOPLEFT", 8, -math.max(0, offset - 8))
        highlight:SetSize(math.max(220, (owner.GetWidth and owner:GetWidth() or ContentWidth()) - 28), 32)
    end
    highlight:SetAlpha(1)
    highlight:Show()
    if highlight._msuf2Anim and highlight._msuf2Anim.Play then highlight._msuf2Anim:Play() end
end

local function RunSoon(fn)
    if SearchCombatLocked() then
        fn()
        return
    end
    C_Timer.After(0, fn)
end

--- A term is a whole word: "chi" names no resource inside "mischia". A * at its start or end lets the word go on there (endings, compounds).
local function SearchRouteHasTerm(padded, rawTerm)
    local term = NormalizeSearchText(rawTerm)
    if term == "" then return false end
    if rawTerm:sub(1, 1) ~= "*" then term = " " .. term end
    if rawTerm:sub(-1) ~= "*" then term = term .. " " end
    return padded:find(term, 1, true) ~= nil
end

local function SearchRouteHasAny(normalized, terms)
    if normalized == "" then return false end
    normalized = " " .. normalized .. " "
    if type(terms) == "string" then
        for rawTerm in terms:gmatch("[^|]+") do
            if SearchRouteHasTerm(normalized, rawTerm) then return true end
        end
        return false
    end
    if type(terms) ~= "table" then return false end
    for i = 1, #terms do
        if SearchRouteHasTerm(normalized, terms[i]) then return true end
    end
    return false
end

local function SearchNewRoute()
    return { state = {}, accordion = {}, tables = {}, nestedTables = {}, general = {} }
end

local function TableHasValues(t, depth)
    if type(t) ~= "table" then return false end
    for _, v in pairs(t) do
        if not depth or depth <= 0 or type(v) ~= "table" then return true end
        if TableHasValues(v, depth - 1) then return true end
    end
    return false
end

local function SearchRouteIsEmpty(route)
    if type(route) ~= "table" then return true end
    return not (TableHasValues(route.state) or TableHasValues(route.accordion)
        or TableHasValues(route.general) or TableHasValues(route.tables, 1)
        or TableHasValues(route.nestedTables, 2))
end

local function RouteBucket(route, name)
    local bucket = route[name] or {}
    route[name] = bucket
    return bucket
end

local function SearchRouteOpenAccordion(route, pageKey, id)
    if not (route and pageKey and id) then return end
    RouteBucket(route, "accordion")[tostring(pageKey) .. ":" .. tostring(id)] = true
end

local function SearchRouteSetState(route, field, value)
    if not (route and field) then return end
    RouteBucket(route, "state")[field] = value
end

local function SearchRouteSetGeneral(route, key, value)
    if not (route and key) then return end
    RouteBucket(route, "general")[key] = value
end

local function SearchRouteApplySectionSpecs(route, pageKey, normalized, specs)
    if not (route and pageKey and type(specs) == "table") then return end
    for i = 1, #specs do
        local spec = specs[i]
        local id = spec and (spec.id or spec[1])
        local terms = spec and (spec.terms or spec[2])
        if id and SearchRouteHasAny(normalized, terms) then
            SearchRouteOpenAccordion(route, pageKey, id)
        end
    end
end

local SECTION_ROW_CACHE = {}
local function SearchRouteApplySectionRows(route, pageKey, normalized, rows)
    local specs = SECTION_ROW_CACHE[rows]
    if not specs then
        specs = {}
        for line in Lines(rows) do
            local id, terms = line:match("^%s*([^=]+)=(.+)$")
            if id and terms then
                id = id:gsub("^%s+", ""):gsub("%s+$", "")
                specs[#specs + 1] = { id, terms }
            end
        end
        SECTION_ROW_CACHE[rows] = specs
    end
    SearchRouteApplySectionSpecs(route, pageKey, normalized, specs)
end

local function SearchFirstMatch(normalized, specs)
    for i = 1, #(specs or {}) do
        local spec = specs[i]
        if SearchRouteHasAny(normalized, spec[2]) then return spec[1] end
    end
end

local function SearchTermRows(text)
    local rows = {}
    local function Value(v)
        if v == "true" then return true end
        if v == "false" then return false end
        return v
    end
    for line in Lines(text) do
        local first, rest = line:match("^([^=]+)=(.*)$")
        if first then
            local second, third = rest:match("^([^=]*)=(.*)$")
            rows[#rows + 1] = { Value(first), second or rest, third }
        end
    end
    return rows
end

local GLOBAL_SCOPE_TERMS = SearchTermRows([[
shared=shared scope|shared style|global scope|global style|baseline
gf_raid=raid frame|raid frames|raid unit|raid units|raid font|raid fonts|raid texture|raid textures|raid health|raid text|raid power|raid bar|raid bars
gf_party=party frame|party frames|party unit|party units|party font|party fonts|party texture|party textures|party health|party text|]] ..
[[party power|party bar|party bars|group frame|group frames|group font*|group text
targettarget=target of target|targettarget|target target|tot frame|tot font|tot text|tot bar
focustarget=focus target|focustarget|focus target frame|focus target font|focus target text|focus target bar
player=player frame*|player unit*|player font*|player text|player health|player power|player bar|player bars
target=target frame*|target unit*|target font*|target text|target health|target power|target bar|target bars
focus=focus frame*|focus unit*|focus font*|focus text|focus health|focus power|focus bar|focus bars
pet=pet frame*|pet unit*|pet font*|pet text|pet health|pet power|pet bar|pet bars
pettarget=pet target|pettarget|pet target frame|pet target font|pet target text
boss=boss frame*|boss unit*|boss font*|boss text|boss health|boss power|boss bar|boss bars
]])

local function SearchGlobalScopeForText(normalized) return SearchFirstMatch(normalized, GLOBAL_SCOPE_TERMS) end

local POWER_COLOR_TERMS = SearchTermRows [[
RAGE=rage
ENERGY=energy
FOCUS=focus power|hunter focus
RUNIC_POWER=runic power
INSANITY=insanity
FURY=fury
PAIN=pain
ESSENCE=essence
LUNAR_POWER=astral power|lunar power
MAELSTROM=maelstrom
MANA=mana|manas|manab*|manaf*|manal*|manam*|manar*|manav*|manaw*
]]

local CLASS_POWER_TERMS = SearchTermRows [[
HOLY_POWER=holy power
SOUL_SHARDS=soul shards|soul shard
CHI=chi
ARCANE_CHARGES=arcane charges|arcane charge
RUNES=runes
CHARGED=empowered|charged
SOUL_FRAGMENTS_VENG=soul fragments vengeance|vengeance fragments
SOUL_FRAGMENTS_META=soul fragments void|void meta
SOUL_FRAGMENTS=soul fragments|soul fragment
MAELSTROM_ABOVE_5=maelstrom weapon 5
MAELSTROM=maelstrom weapon
AP_PREDICTION=astral prediction
ECLIPSE_SOLAR=solar eclipse|eclipse solar
ECLIPSE_LUNAR=lunar eclipse|eclipse lunar
ECLIPSE_CA=celestial alignment
STAGGER_GREEN=stagger light|green stagger
STAGGER_YELLOW=stagger moderate|yellow stagger
STAGGER_RED=stagger heavy|red stagger
INSANITY=insanity
MAELSTROM_POWER=maelstrom power
WHIRLWIND=whirlwind
TIP_OF_THE_SPEAR=tip of the spear
ICICLES=icicles
EBON_MIGHT=ebon might
RESOURCE_TEXT=resource text
ESSENCE=essence
COMBO_POINTS=combo points|combo point
]]

local PROFILE_EXPORT_TERMS = SearchTermRows [[
macros=macros only|export macros|macro export|nur makros|makros exportieren
bindings=key bindings only|export key bindings|export keybinds|keybind export|nur tastenbelegungen|tastenbelegungen exportieren
unitframe=export unitframe|export unitframes|unitframe export|unitframes export
castbar=export castbar|export castbars|castbar export|castbars export
colors=export colors|export colours|colors export|colours export
gameplay=export gameplay|gameplay export
groupframe=export group|export group frames|group frames export|groupframe export
suite_module:nameplates=export nameplates|nameplates export|suite module nameplates|export namensplaketten|namensplaketten export*|suite modul namensplaketten
all=msuf only|core only|nur msuf
suite_all=full profile|export full|full export|complete profile|*msuf suite*|vollstaendiges profil
]]

local PROFILE_IMPORT_TERMS = SearchTermRows [[
true=import create new|import new profile|create new profile|import and create new profile
false=import current profile|import to current|current profile import
]]

local DASHBOARD_ROUTE_TERMS = {
    { DASHBOARD_ROUTE_RECOVERY,
        "factory reset|fullreset|print help|display recovery|recovery tools|recover menu|reset all|help reset" },
    { DASHBOARD_ROUTE_SCALING, "scaling|ui scale|menu scale|msuf frame scale|msuf menu scale|make menu bigger|make menu smaller|options too big|" ..
        "options too small|resize window|*groesser*|*kleiner*|*skalierung*" },
}

local function SearchPowerColorTokenForText(normalized) return SearchFirstMatch(normalized, POWER_COLOR_TERMS) end
local function SearchClassPowerTokenForText(normalized) return SearchFirstMatch(normalized, CLASS_POWER_TERMS) end

local SEARCH_ROUTE_SECTION_ROWS = {
    profiles = [[
profiles_management=profile management|active profile|rename*|copy profile|reset profile
profiles_specs=spec profiles|specialization*|auto switch
profiles_io=*export*|*import|imports|*importe*|*importi*|importo|]] ..
[[importa|importac*|importad*|importand*|importar*|importat*|importaz*|importm*|importw*|importz*|*wago*|profile string*|*backup*|share profile*
]],
    opt_fonts = [[
fonts_global_font=global font*|font family|font*|font dropdown|*sharedmedia*|change font|change fonts|where to change font|where change font
fonts_text_style=text style*|*outline*|*shadow*|font size*
fonts_name_power_colors=name color*|power color*
fonts_name_shortening=name shortening|short names|realm names|truncate|names too long
]],
    opt_misc = [[
misc_language=language|*locale*|translation*|localization|localisation
misc_menu_behavior=menu behavior|menu snap|edge snap|window snap|menu resize|navigation icons|nav icons|navigation symbols|nav symbols|]] ..
[[navi symbole|navigationssymbole
misc_startup=startup|*welcome*|version check|versioncheck*|notices
misc_mouseover_highlight=mouseover highlight*|hover highlight|hover gradient|hover border|highlight style|highlight size
misc_tooltips=*tooltip*|unitframe tooltips|group frame tooltips|mouseover tooltip|modifier tooltip
misc_blizzard_frames=blizzard frames|default frames
]],
    opt_colors = [[
colors_font=global font color*|font color*
colors_classes=class bar colors|class color*|class colored
colors_background=bar background tint|background fill|full bar|missing health only|background color mode|custom tint|match health bar|]] ..
[[class color|health gradient*|background color*|backdrop*|missing health|dark mode
colors_appearance=unitframe global coloring|appearance|dark mode
colors_unit=unitframe colors|unit frame colors|reaction color*
colors_npc_type=npc type colors|npc color*
colors_bar_colors=bar colors|health color*|hp color*
colors_castbar=castbar color*|spell color*
colors_highlight=mouseover highlight color|hover highlight color|highlight colors
colors_gameplay=gameplay|crosshair|target sound*
colors_power=power bar colors|power bar color|mana color|rage color|energy color|focus power|runic power|insanity color|fury color|pain color|]] ..
[[essence color|astral power|lunar power|maelstrom color
colors_class_power=class power colors|combo point color|holy power color|soul shard|chi color|arcane charges|runes color|essence color|]] ..
[[soul fragments|maelstrom weapon|astral prediction|eclipse|stagger|icicles|ebon might
colors_auras=auras*|aura color*|buff color*|debuff color*|timer color*|cooldown text color*|stack color*|own buff*|own debuff*|safe warning urgent|*pandemic*
colors_portrait=portrait colors|portrait color
]],
    gameplay = [[
gameplay_timer=combat timer|*timer*
gameplay_state=combat enter|combat leave|enter combat|leave combat
gameplay_class_specific=class-specific|class specific|*totem*|statue*
gameplay_crosshair=combat crosshair|*crosshair*|targeting|mouse
]],
}

local function SearchRouteGlobalPage(route, pageKey, normalized, query)
    if pageKey == "profiles" then
        -- A result's help text may describe a different export than the one the player asked for.
        local requested = NormalizeSearchText(query or "")
        local exportKind = SearchFirstMatch(requested, PROFILE_EXPORT_TERMS)
        if requested == NormalizeSearchText(M.Tr("Macros only")) then exportKind = "macros"
        elseif requested == NormalizeSearchText(M.Tr("Key bindings only")) then exportKind = "bindings" end
        if exportKind == "suite_module:nameplates" or exportKind == "bindings" then
            local profiles = MSUF.SuiteLink.Profiles()
            if not (profiles and profiles.Available and profiles.Available())
                or (exportKind == "bindings" and not profiles.CaptureBindings)
                or (exportKind == "suite_module:nameplates" and not MSUF.SuiteLink.ModuleTitle("nameplates")) then
                exportKind = nil
            end
        end
        if exportKind then SearchRouteSetState(route, "profileExportKind", exportKind) end
        if exportKind or requested == NormalizeSearchText(M.Tr("Include general macros"))
            or requested == NormalizeSearchText(M.Tr("Include character macros"))
            or requested == NormalizeSearchText(M.Tr("Include action bar key bindings")) then
            SearchRouteOpenAccordion(route, pageKey, "profiles_io")
        end
        local importCreateNew = SearchFirstMatch(normalized, PROFILE_IMPORT_TERMS)
        if importCreateNew ~= nil then SearchRouteSetState(route, "profileImportCreateNew", importCreateNew) end
    elseif pageKey == "modules" then
        SearchRouteOpenAccordion(route, pageKey, "modules_style")
    elseif pageKey == "opt_fonts" then
        local scope = SearchGlobalScopeForText(normalized)
        if scope then SearchRouteSetGeneral(route, "_fontScopeKey", scope) end
        if not scope and SearchRouteHasAny(normalized, "font*|global font|font family|font dropdown|*sharedmedia*|change font|change fonts|" ..
            "where to change font|where change font|*schriftart*|schrift aendern") then
            SearchRouteSetGeneral(route, "_fontScopeKey", "shared")
        end
    elseif pageKey == "opt_colors" then
        -- Keep a caller's explicit route separate from the palette's text inference.
        route.inferredColors = true
        local powerToken = SearchPowerColorTokenForText(normalized)
        if powerToken then SearchRouteSetState(route, "colorsPowerToken", powerToken) end
        local classPowerToken = SearchClassPowerTokenForText(normalized)
        if classPowerToken then SearchRouteSetState(route, "colorsCPToken", classPowerToken) end
        if powerToken or (SearchRouteHasAny(normalized, "power color|power colors") and not classPowerToken) then
            SearchRouteOpenAccordion(route, pageKey, "colors_power")
        end
        if classPowerToken then SearchRouteOpenAccordion(route, pageKey, "colors_class_power") end
    end
end
-- Only whole names from the selectable resources or their existing aliases identify a swatch owner.
local RESOURCE_TERMS = {}
for _, spec in ipairs(CLASS_POWER_TERMS) do RESOURCE_TERMS[spec[1]] = spec[2] end

local function NamesResource(words, item)
    if words:find(" " .. NormalizeSearchText(M.Tr(item.text)) .. " ", 1, true) then return true end
    for term in (RESOURCE_TERMS[item.value] or item.text):gmatch("[^|]+") do
        if words:find(" " .. NormalizeSearchText(term) .. " ", 1, true) then return true end
    end
    return false
end

local function ResourceSlotRoute(query)
    local route = {}
    SearchRouteOpenAccordion(route, "opt_colors", "colors_class_power")
    local words = " " .. NormalizeSearchText(query) .. " "
    local colors, resource = M.ColorsPage
    for _, item in ipairs(colors.COLOR_CP_TOKENS) do
        if colors.ClassPowerSlotCount(item.value) > 0 and NamesResource(words, item) then
            if resource then return route end
            resource = item.value
        end
    end
    if resource then SearchRouteSetState(route, "colorsCPToken", resource) end
    return route
end

local function SearchRouteForTarget(pageKey, query, fallback)
    if M.editorSources[pageKey] then return end
    local normalized = NormalizeSearchText((query or "") .. " " .. (fallback or ""))
    if normalized == "" then return nil end
    if pageKey == "home" then
        return SearchFirstMatch(normalized, DASHBOARD_ROUTE_TERMS)
    end
    local route = SearchNewRoute()
    local rows = SEARCH_ROUTE_SECTION_ROWS[pageKey]
    if rows then SearchRouteApplySectionRows(route, pageKey, normalized, rows) end
    SearchRouteGlobalPage(route, pageKey, normalized, query)
    local selectedValue1
    if not (SearchRouteIsEmpty(route)) then selectedValue1 = route end
    return selectedValue1
end

local function ApplyRouteValues(target, values, setter, changedKeys)
    if type(target) ~= "table" or type(values) ~= "table" then return false end
    local changed = false
    for key, value in pairs(values) do
        if target == M and key == "colorsCPToken" and MSUF.Client.SupportsClassResource
            and not MSUF.Client.SupportsClassResource(value) then
            value = "COMBO_POINTS"
        end
        if target[key] ~= value then
            if setter then setter(key, value) else target[key] = value end
            changed = true
            if changedKeys then changedKeys[#changedKeys + 1] = key end
        end
    end
    return changed
end

--- True when the page declares views (spec.variantKey) that read this menu
--- state (spec.viewStateKeys): SelectPage then shows that view's cached entry
--- or builds it once, so the route needs no rebuild. WoW never frees a frame,
--- and a rebuild per search hop leaves a whole page tree behind.
local function RouteStateIsView(pageKey, name)
    local spec = M.pages and M.pages[pageKey]
    local owned = spec and spec.variantKey and spec.viewStateKeys
    return owned ~= nil and owned[name] == true
end

local function ApplySearchRoute(pageKey, route)
    if SearchCombatLocked() or (not (M.frame and M.frame.IsShown and M.frame:IsShown())) then return false end
    if type(route) ~= "table" then return false end
    local changed, rebuild = false, false
    if type(M.EnsurePersistentMenuState) == "function" then M.EnsurePersistentMenuState() end
    local state = route.state
    if type(state) == "table" then
        local changedKeys = {}
        changed = ApplyRouteValues(M, state, M.SetMenuStateValue, changedKeys) or changed
        for i = 1, #changedKeys do
            local key = changedKeys[i]
            local colorSelector = pageKey == "opt_colors" and (key == "colorsPowerToken" or key == "colorsCPToken")
            if not colorSelector and not RouteStateIsView(pageKey, key) then rebuild = true end
        end
    end
    local accordion = route.accordion
    if type(accordion) == "table" then
        -- Exact Search navigation resolves its control immediately
        -- after opening the page. Remember only the explicitly opened lazy
        -- sections so their page build can materialize those controls in the
        -- same call; ordinary cold page builds remain shell-only.
        M._msuf2SearchRouteOpenSections = M._msuf2SearchRouteOpenSections or {}
        for key, value in pairs(accordion) do
            if value == true then M._msuf2SearchRouteOpenSections[key] = true end
        end
        local target
        if type(M.GetPersistentMenuStateTable) == "function" then
            target = M.GetPersistentMenuStateTable("accordionState")
        end
        if type(target) ~= "table" then
            M.accordionState = M.accordionState or {}
            target = M.accordionState
        end
        local normalizedAccordion = {}
        for key, value in pairs(accordion) do normalizedAccordion[key] = value and true or false end
        -- No rebuild: a page built by the selection reads this state, and a
        -- cached one applies it in place (ApplyRouteSectionsInPlace).
        if ApplyRouteValues(target, normalizedAccordion) then changed = true end
    end
    local tables = route.tables
    if type(tables) == "table" then
        for tableName, values in pairs(tables) do
            if type(tableName) == "string" and type(values) == "table" then
                local target = M[tableName]
                if type(target) ~= "table" then
                    target = {}
                    M[tableName] = target
                end
                if ApplyRouteValues(target, values) then
                    changed = true
                    if not RouteStateIsView(pageKey, tableName) then rebuild = true end
                end
            end
        end
    end
    local nestedTables = route.nestedTables
    if type(nestedTables) == "table" then
        for tableName, firstLevel in pairs(nestedTables) do
            if type(tableName) == "string" and type(firstLevel) == "table" then
                local target = M[tableName]
                if type(target) ~= "table" then
                    target = {}
                    M[tableName] = target
                end
                for key1, secondLevel in pairs(firstLevel) do
                    if type(secondLevel) == "table" then
                        local nested = target[key1]
                        if type(nested) ~= "table" then
                            nested = {}
                            target[key1] = nested
                            changed = true
                        end
                        for key2, value in pairs(secondLevel) do
                            if nested[key2] ~= value then
                                nested[key2] = value
                                changed = true
                                if not RouteStateIsView(pageKey, tableName) then rebuild = true end
                            end
                        end
                    end
                end
            end
        end
    end
    local general = route.general
    if type(general) == "table" then
        local db
        if type(M.GetGeneralDB) == "function" then
            db = M.GetGeneralDB()
        elseif type(M.EnsureDB) == "function" then
            local root = M.EnsureDB()
            if type(root) == "table" then
                root.general = type(root.general) == "table" and root.general or {}
                db = root.general
            end
        end
        if type(db) ~= "table" then
            ExportPublic("MSUF_DB", type(_G.MSUF_DB) == "table" and _G.MSUF_DB or {})
            _G.MSUF_DB.general = type(_G.MSUF_DB.general) == "table" and _G.MSUF_DB.general or {}
            db = _G.MSUF_DB.general
        end
        -- These are existing menu selectors, never feature values. Reject all
        -- other fields even if an external caller supplies a route table.
        for _, key in ipairs({ "hpPowerTextSelectedKey", "_fontScopeKey" }) do
            local value = general[key]
            if value ~= nil and db[key] ~= value then
                db[key] = value
                changed = true
                if not RouteStateIsView(pageKey, "general." .. key) then rebuild = true end
            end
        end
    end
    if rebuild and pageKey and type(M.InvalidatePage) == "function" then
        M.InvalidatePage(pageKey)
    elseif changed and pageKey then
        local entry = M.cache and M.cache[pageKey]
        if entry then entry._msuf2RefreshRevision = nil end
    end
    return changed
end
--- The route's sections on the page now shown open or close in place, as a
--- header click does. A page this selection built read them already; a cached
--- one is never rebuilt for them: WoW never frees a frame.
local function ApplyRouteSectionsInPlace(pageKey, route)
    local accordion = type(route) == "table" and route.accordion
    local entry = M.cache and M.cache[pageKey]
    if type(accordion) ~= "table" or not (entry and entry.sections) then return end
    local prefix = tostring(pageKey) .. ":"
    local pending = M._msuf2SearchRouteOpenSections
    local shown, hidden
    for key, value in pairs(accordion) do
        if type(key) == "string" and key:sub(1, #prefix) == prefix then
            if pending then pending[key] = nil end
            local sectionId = key:sub(#prefix + 1)
            local section = entry.sections[sectionId]
            if value and section and section:IsVisible() then shown = true
            elseif value and (not hidden or sectionId < hidden) then hidden = sectionId end
            local collapsible = section and section._msuf2CollapsibleEntry
            local wanted = value and true or false
            if collapsible and collapsible.SetOpenImmediate and (collapsible.open == true) ~= wanted then
                collapsible.SetOpenImmediate(wanted)
            end
        end
    end
    -- Colors keeps the wanted section under another tab: show that tab.
    if hidden and not shown and entry._msuf2ResolveMissingSection then entry._msuf2ResolveMissingSection(hidden) end
end
local function ScrollToSearchAnchor(pageKey, query, fallback, preferredAnchor, exactTarget)
    if SearchCombatLocked() then return end
    if not (M.frame and M.frame.IsShown and M.frame:IsShown()) then return end
    if M.activeKey ~= pageKey then return end
    local entry = M.cache and M.cache[pageKey]
    local wrapper = entry and entry.wrapper
    if not wrapper then return end
    local region = FindCurrentSearchAnchor(pageKey, query, fallback, preferredAnchor, exactTarget)
    if not region then return end
    local opened = OpenAnchorCollapsibles(region)
    if OpenHiddenFixedPreviewAnchor(region) then opened = true end
    local reservedInset = SEARCH_ANCHOR_TOP_INSET
    local visit = M.pageVisit
    local function finish()
        if M.pageVisit ~= visit then return end
        -- Zero-delay/0.05 callbacks can cross a combat transition or outlive
        -- the options window. Do no resolver, layout, scroll, or highlight
        -- work once either condition becomes true.
        if SearchCombatLocked() then return end
        if not (M.frame and M.frame.IsShown and M.frame:IsShown()) then return end
        if M.activeKey ~= pageKey then return end
        local currentEntry = M.cache and M.cache[pageKey]
        wrapper = currentEntry and currentEntry.wrapper
        if not wrapper then return end
        region = FindCurrentSearchAnchor(pageKey, query, fallback, preferredAnchor, exactTarget)
        if not region then return end
        if OpenHiddenFixedPreviewAnchor(region) then
            RunSoon(finish)
            return
        end
        local _, fixedRoot = SearchAnchorOwnership(wrapper, region)
        if not fixedRoot then
            local offset = SearchAnchorOffset(wrapper, region, reservedInset)
            if offset and M.scrollFrame and M.scrollFrame.SetVerticalScroll then
                M.scrollFrame:SetVerticalScroll(offset)
            end
        end
        local exactControl = exactTarget and (tostring(exactTarget.controlId or "") ~= "" or tostring(exactTarget.settingKey or "") ~= "")
        HighlightSearchAnchor(wrapper, region, fixedRoot, exactControl)
    end
    if opened then RunSoon(finish) else finish() end
    -- Recheck on the existing bounded 0/0.05-second cycle so accordion growth
    -- and the structural fixed-header stack have both settled. The ScrollFrame
    -- already begins below that stack, so no preview-height inset is needed.
    RunSoon(finish)
    if not SearchCombatLocked() and C_Timer and C_Timer.After then C_Timer.After(0.05, finish) end
    return true
end
-- The Fonts page shows one text style at a time: All frames, the nameplates, one frame or one group.
local function SearchRouteFontScope(route, value)
    route = type(route) == "table" and route or {}
    local GP = M.GlobalPage
    local scope = value == "all frames" and "shared" or GP.NormalizeScopeKey(value)
    if scope == "shared" or scope == "nameplates" or GP.IsFrameScope(scope) then
        SearchRouteSetGeneral(route, "_fontScopeKey", scope)
    end
    return route
end
-- Deep links (changelog highlights) pass an explicit accordion route and skip
-- the query heuristics, so an exact target whose prepareKind selects a
-- structurally rebuilt Aura workspace must inject its selector state into the
-- route. The page then builds directly in the
-- linked view and the widget's prepare hook only confirms the selection;
-- rebuilding from inside the prepare hook instead would re-register the
-- control mid-resolution and orphan the anchor widget.
-- Release-link views (the exact-view contracts and the Bars scope): the
-- route selects the view before the page builds; the control's hook confirms
-- it. Returns nil for every other kind.
local function SearchRouteExactView(route, pageKey, exactTarget)
    local kind, value = exactTarget.prepareKind, tostring(exactTarget.prepareValue or "")
    if kind == "dashboardDisclosure" then
        route = type(route) == "table" and route or {}
        if pageKey == "home" and (value == "dashboardScalingOpen" or value == "dashboardRecoveryOpen"
            or value == "dashboardSupportOpen") then SearchRouteSetState(route, value, true) end
        return route
    elseif kind == "fontScope" then
        route = type(route) == "table" and route or {}
        if pageKey == "opt_fonts" and value == "nameplates" then SearchRouteSetGeneral(route, "_fontScopeKey", value) end
        return route
    elseif kind == "editorScope" and pageKey == "opt_fonts" then
        return SearchRouteFontScope(route, value)
    end
end

local function SearchRouteApplyExactPrepare(route, pageKey, exactTarget)
    if type(exactTarget) ~= "table" then return route end
    if pageKey == "opt_fonts" and exactTarget.settingKey == "general.characterNameParts" then
        route = type(route) == "table" and route or {}
        SearchRouteSetGeneral(route, "_fontScopeKey", "shared")
        return route
    end
    return SearchRouteExactView(route, pageKey, exactTarget) or route
end

local TARGET_RESOLVERS, TARGET_RESOLVER_ORDER = {}, {}
function M.RegisterSearchTargetResolver(name, resolver)
    assert(type(name) == "string" and name ~= "", "named search resolver required")
    if not TARGET_RESOLVERS[name] then TARGET_RESOLVER_ORDER[#TARGET_RESOLVER_ORDER + 1] = name end
    TARGET_RESOLVERS[name] = resolver
end
local function ResolveSearchTarget(pageKey, exactTarget, route)
    for _, name in ipairs(TARGET_RESOLVER_ORDER) do
        local page, target, prepared = TARGET_RESOLVERS[name](pageKey, exactTarget)
        if page == false then return false end
        if page then pageKey, exactTarget, route = page, target, prepared or route end
    end
    return pageKey, exactTarget, route
end
local function OpenSearchTarget(from, pageKey, query, fallback, preferredAnchor, route, exactTarget)
    if SearchCombatLocked() or not (M.frame and M.frame:IsShown()) then return false, false, false end
    pageKey, exactTarget, route = ResolveSearchTarget(pageKey, exactTarget, route)
    if pageKey == false then return false, false, false end
    if exactTarget and not M.SupportsSearchTarget(pageKey, exactTarget.settingKey, exactTarget.prepareKind, exactTarget.prepareValue) then
        return false, false, false
    end
    if SearchCombatLocked() or (not (M.frame and M.frame.IsShown and M.frame:IsShown())) then return false, false, false end
    if M.nav and M.nav.searchBox then M.nav.searchBox:ClearFocus() end
    local page = M.pages[pageKey]
    if exactTarget and page and page.revealSetting then
        local opened = M.SelectPage(pageKey) ~= false and M.activeKey == pageKey
        local matched = opened and page.revealSetting(M.cache[pageKey].editorUI, exactTarget) == true
        return opened, matched, matched
    end
    if M.editorSources[pageKey] then
        if not exactTarget then
            local opened = M.EditorPilot.Navigate(pageKey)
            return opened and true or false, false, false
        end
        local matched, reason = M.EditorPilot.RevealResult(pageKey, exactTarget)
        -- A cold editor has no width until its first layout, which paints and flashes the row it already selected.
        local revealed = matched == true or reason == "layout"
        return revealed or reason == "prerequisite", revealed, revealed
    end
    if exactTarget and (pageKey == "frame_defaults" or pageKey == "opt_colors" and exactTarget.editorScope) then
        local matched, reason = M.EditorPilot.RevealResult(pageKey, exactTarget)
        if matched or reason == "layout" then return true, true, true end
    end
    local routingFallback = fallback
    -- Each numbered swatch has many setting keys. Its representative key is not a request to change resource.
    if exactTarget and IsResourceColorSlot(pageKey, exactTarget.controlId) and (not route or route.inferredColors) then
        route = ResourceSlotRoute(query)
    elseif type(exactTarget) == "table" and type(exactTarget.settingKey) == "string" then
        routingFallback = tostring(fallback or "") .. " " .. exactTarget.settingKey
    end
    if type(exactTarget) == "table" and exactTarget.prepareKind == "profileEditor"
        and (pageKey ~= "profiles" or not M.ProfileSearch.Prepare(exactTarget)) then return false, false, false end
    -- A route is shared by every result that takes it (the Dashboard cards, the provider sections, the FAQ): the state and section this
    -- target adds go into a copy.
    route = M.DeepCopy(route or SearchRouteForTarget(pageKey, query, routingFallback))
    route = SearchRouteApplyExactPrepare(route, pageKey, exactTarget)
    local editorScope = exactTarget and exactTarget.editorScope
    if pageKey == "opt_fonts" and editorScope then route = SearchRouteFontScope(route, editorScope) end
    local sectionId = exactTarget and exactTarget.sectionId
    if (not sectionId or sectionId == "") and exactTarget then
        sectionId = ExtractExpandedSectionId(exactTarget.controlId)
    end
    if sectionId and sectionId ~= "" then
        route = type(route) == "table" and route or {}
        SearchRouteOpenAccordion(route, pageKey, sectionId)
    end
    -- Invalidate an earlier target's deferred scroll even on the same page.
    if pageKey == M.activeKey then M.pageVisit = (M.pageVisit or 0) + 1 end
    local routeChanged = ApplySearchRoute(pageKey, route)
    if routeChanged then preferredAnchor = nil end
    local selected = M.SelectPage(pageKey)
    local region, exactMatched
    if selected ~= false and M.activeKey == pageKey then
        ApplyRouteSectionsInPlace(pageKey, route)
        local entry = M.cache and M.cache[pageKey]
        if entry and entry.wrapper then
            local hiddenSlot
            region, exactMatched, hiddenSlot = FindCurrentSearchAnchor(pageKey, query, fallback, preferredAnchor, exactTarget)
            if hiddenSlot then M.RestoreColorSearchOrigin(from) end
        end
    end
    if region and exactTarget then
        M.pageHistoryAnchor = exactTarget.controlId or exactTarget.settingKey or exactTarget.sectionId
    end
    local visit = M.pageVisit
    RunSoon(function()
        if M.pageVisit == visit then ScrollToSearchAnchor(pageKey, query, fallback, preferredAnchor, exactTarget) end
    end)
    return selected ~= false and M.activeKey == pageKey, region ~= nil, exactMatched
end

Search._RoutingAPI = {
    -- A failed editor reveal can fall back to the Colors page in the same click.
    OpenSearchTarget = function(...) return M.NavigateSearchResult(OpenSearchTarget, ...) end,
    ScrollToSearchAnchor = ScrollToSearchAnchor,
    SearchRouteForTarget = SearchRouteForTarget,
    ApplySearchRoute = ApplySearchRoute,
}
