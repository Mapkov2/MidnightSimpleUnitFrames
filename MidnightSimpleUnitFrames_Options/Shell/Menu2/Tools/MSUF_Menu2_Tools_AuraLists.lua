-- The aura list tool: the full editor of one list (a unit or group blacklist, a custom container's tracked spells) that
-- opens over the inspector and the preview from the list card of a part. Every list is one view, built once per scope and list
-- in the inspector's card look and repainted from the aura model whenever it shows. Its controls keep the search identities
-- of the 7.0 tool (menu2.aura_lists.auras.*), so a search hit lands on the same control. The lists are
-- Tools_AuraLists_Blacklists.lua and Tools_AuraLists_Containers.lua; M.AuraLists (MSUF_Menu2_SettingsWorkspace.lua) opens them.
local _, MSUF = ...
local M = MSUF.MSUF2
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/Menu2/Tools/MSUF_Menu2_Tools_AuraLists.lua")
local T = M.Theme
local CreateFrame = CreateFrame
local ipairs, tonumber, tostring = ipairs, tonumber, tostring
local KEY = "aura_lists"
local GROUPS = { party = true, raid = true, mythicraid = true }
-- The cards' inset in the view, the gap between two cards and the space under the last one.
local CARD_X, CARD_GAP, VIEW_BOTTOM = 12, 12, 20
local Tool = {}
M.AuraListTool = Tool

--- Adds a card of height px below the view's last one: the inspector's card surface with its section title
--- (opts.translated: a title already translated). Its _msuf2Width is the width the lists lay out in.
local function Card(view, title, height, opts)
    local card = T.Panel(view.parent, nil, T.colors.panel2, T.colors.cardBorder or T.colors.borderSoft)
    T.ApplySurface(card, "card")
    -- The title is a search hit of its own and names the card's controls in theirs, as the 7.0 tool's page sections did.
    M.Widgets.RegisterSearchObject(card, title, "section")
    card:SetPoint("TOPLEFT", view.parent, "TOPLEFT", CARD_X, -view.y)
    card:SetSize(view.width, height)
    card._msuf2Width = view.width
    local translated = opts ~= nil and opts.translated == true
    card.title = T.Font(card, "GameFontNormal", translated and "" or title, T.colors.text, "section")
    if translated then T.SetTranslatedText(card.title, title) end
    card.title._msuf2SearchText = title
    -- A title spans its card: a width measured before the card font arrived cut "Buff Blacklist".
    card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -12)
    card.title:SetPoint("TOPRIGHT", card, "TOPRIGHT", -16, -12)
    card.title:SetJustifyH("LEFT")
    view.first = view.first or card
    view.y = view.y + height + CARD_GAP
    return card
end

--- A list's Search box at (24, y). Typing repaints at once and a commit stores the same text; onChange() repaints the list.
--- scope is the box's schema scope (nil: the unit aura rows), setReason its custom setter reason. Returns the record whose
--- value the list painters read.
function Tool.ListSearch(ctx, card, y, width, path, onChange, scope, setReason)
    local search = { value = "" }
    local input = M.AurasPage.Row(ctx, card, { "textinput", nil, nil, { "Search", width }, { 24, y, width },
        get = function() return search.value end,
        customSetReason = setReason, set = function(value)
            search.value = tostring(value or "")
            onChange()
        end,
        meta = M.AuraControls.AuraControlMeta(ctx, path, "ephemeral"), commitOnBlur = true, textAdapter = true }, scope)
    if input and input.HookScript then
        input:HookScript("OnTextChanged", function(self)
            search.value = self.GetText and tostring(self:GetText() or "") or ""
            onChange()
        end)
    end
    return search
end

-- A unit list reads and writes through the aura view of the unit editor's rows (UnitEditorAuraRows), during its build and in
-- each repaint; the view is let go when the list hides.
local function BuildUnitList(ctx, view, unit, selected)
    local slot = tonumber(selected:match("^custom(%d+)$"))
    local tool = not slot and "blacklist" or slot < 4 and "whitelist" or unit == "player" and "defensives" or "dots"
    local read = M.UnitEditorAuraRows.Invoker({ page = ctx.auraSettingsPage, prepareKind = "unitAuraWorkspace",
        prepareValue = selected .. "_" .. tool })
    if slot then read(Tool.Container, ctx, view, unit, slot, tool) else read(Tool.UnitBlacklist, ctx, view, unit, selected) end
    for index, refresh in ipairs(ctx.refreshers) do ctx.refreshers[index] = function() read(refresh) end end
    view.parent:HookScript("OnHide", M.UnitEditorAuraRows.Release)
end

-- The view's controls join the search registry of the tool's page key while it builds (M.cache names the page's entry). It
-- builds hidden under the menu's scroll child, as a page does: the registrations walk that short parent chain, not the editor's.
-- The tool's scroll takes it as its child and scroll child when it shows.
local function Build(unit, selected, width)
    local wrapper = PixelLayoutRegion(CreateFrame("Frame", nil, M.scrollChild))
    wrapper:Hide()
    wrapper:SetWidth(width)
    local entry = { key = KEY, wrapper = wrapper, refreshers = {}, fontStrings = {}, searchWidgets = {}, auraContentWidth = width }
    entry.listScope, entry.listLane = unit, selected
    M.cache[KEY] = entry
    local ctx = M.CreateContext(KEY, wrapper, entry)
    ctx.auraSettingsPage = GROUPS[unit] and "gf_auras" or "uf_" .. unit
    ctx.width, ctx.fullWidth = width - 24, width - 24
    local view = { parent = wrapper, width = width - 24, y = CARD_X, Card = Card }
    entry._msuf2Building, ctx._msuf2Building = true, true
    if GROUPS[unit] then Tool.GroupBlacklist(ctx, view, unit, selected) else BuildUnitList(ctx, view, unit, selected) end
    entry._msuf2Building, ctx._msuf2Building = nil, nil
    entry.firstCard = view.first
    wrapper:SetHeight(view.y + VIEW_BOTTOM)
    return entry
end

-- Built views by "<window layout slot>|<scope>_<list>[|<auraType>]": the normal and the maximized window each keep their own copy, built at
-- that state's width. Custom 1-3 also key by BUFF/DEBUFF so switching aura type swaps to a view with matching labels and tooltips.
local views = {}
local function AuraTypeKey(unit, selected)
    if GROUPS[unit] then return "" end
    local slot = tonumber(selected:match("^custom([1-3])$"))
    if not slot then return "" end
    local model = MSUF.MSUF_Auras3 and MSUF.MSUF_Auras3.MenuModel
    local item = model and model.CustomContainer and model.CustomContainer(unit, slot, false)
    return item and item.auraType == "DEBUFF" and "|DEBUFF" or "|BUFF"
end
--- The view of unit's selected list in the window's current state, built at width the first time. Showing another view moves
--- the page's search registrations to it.
function Tool.Show(unit, selected, width)
    local id = M.CurrentPageLayoutSlot(KEY) .. "|" .. unit .. "_" .. selected .. AuraTypeKey(unit, selected)
    local view = views[id]
    if view and not view._msuf2Invalidated and M.cache[KEY] == view then return view end
    M.SearchBridge.ClearSearchRegistryPage(KEY)
    if view and not view._msuf2Invalidated then
        M.cache[KEY] = view
        M.RestorePageEntryRegistrations(view)
        return view
    end
    view = Build(unit, selected, width)
    views[id] = view
    local variants = M._msuf2PageLayoutVariants
    variants[KEY] = variants[KEY] or {}
    variants[KEY][id] = view
    return view
end
