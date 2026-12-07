-- The nameplate-style header picker must address the native writers, including the
-- active group and corner slot; a color it sets is not listed again as a row.
return function(world, w)
    local M, db = w.M, w.env.MSUF_DB
    local function Open(ui, scope, key)
        assert(ui:SetScope(scope) and ui:SelectPart(key))
        ui.body:SetSize(1250, 540)
        ui.inspectorPanel:SetSize(390, 540)
        ui:Layout()
        ui:RefreshSelection()
    end
    local function Header(ui)
        local button = assert(ui.headerPalette)
        assert(button:GetParent() == ui.inspector and button:IsVisible() and button._msuf2ThreeDotTextures[3]:IsShown())
        assert(not ui.colorButton)
        return button
    end
    local function Palette(ui)
        local original, targets = M.Widgets.OpenContextColors
        M.Widgets.OpenContextColors = function(_, _, rows) targets = rows end
        world.FireScript(Header(ui), "OnClick", "LeftButton")
        M.Widgets.OpenContextColors = original
        return assert(targets, "the current section did not open a color picker")
    end
    local function ByLabel(targets, label)
        for _, target in ipairs(targets) do if (target.label or target._msuf2ColorLabel) == label then return target end end
        error("header lost " .. label)
    end
    local group = M.GroupEditor.Open("party", "Corner indicators")
    local party, raid = db.gf_party, db.gf_raid
    party.enabled, party.ciEnabled, party.ciSlotTL = true, true, "custom"
    M.SetMenuStateValue("gfCornerSlotSelection", "TL")
    w.core.GF.InvalidateConfCache()
    Open(group, "party", "Corner indicators")
    -- MenuWorld supplies generic frames. Give its ColorSelect just the native texture
    -- slots so the real picker, transaction and Cancel button can run.
    local create = w.env.CreateFrame
    w.env.CreateFrame = function(kind, ...)
        local frame = create(kind, ...)
        if kind == "ColorSelect" then
            local function Thumb(self, path)
                local region = self:CreateTexture()
                region:SetTexture(path)
                return region
            end
            function frame:SetColorWheelTexture(texture) self.wheelTexture = texture end
            function frame:SetColorValueTexture(texture) self.valueTexture = texture end
            function frame:SetColorWheelThumbTexture(path) self.wheelThumb = Thumb(self, path) end
            function frame:SetColorValueThumbTexture(path) self.valueThumb = Thumb(self, path) end
            function frame:GetColorWheelThumbTexture() return self.wheelThumb end
            function frame:GetColorValueThumbTexture() return self.valueThumb end
            function frame:SetColorRGB(r, g, b) self.r, self.g, self.b = r, g, b end
        end
        return frame
    end
    local function OpenPicker(button)
        local open, panel = M.Widgets.OpenColorContextPicker
        M.Widgets.OpenColorContextPicker = function(...)
            panel = open(...)
            return panel
        end
        world.FireScript(button, "OnClick", "LeftButton")
        M.Widgets.OpenColorContextPicker = open
        return assert(panel, "the native color picker did not open")
    end
    local function CancelEdit(button, record)
        party.ciCustomTL = record
        M.ClearHistory() -- the fixture installed this sparse profile outside Menu2
        local count = M.GetHistoryState().undoCount
        local picker = OpenPicker(button)
        picker:SetOwner(ByLabel(picker.owners, "Custom spell color"))
        picker:Apply(.12, .34, .56)
        assert(party.ciCustomTL.r == .12, "native picker did not edit the selected Party corner")
        picker:Finish(true)
        assert(party.ciCustomTL == record, "Cancel materialized the sparse corner record")
        assert(M.GetHistoryState().undoCount == count, "Cancel created an Undo step")
        if record then assert(record.spells == "12345" and record.r == .21 and record.g == nil and record.b == 0) end
    end
    db.menu2ColorPicker = nil
    CancelEdit(Header(group), nil)
    assert(db.menu2ColorPicker == nil, "opening and cancelling created picker preferences")
    w.env.CreateFrame = create
    local targets = Palette(group)
    local custom, aggro = ByLabel(targets, "Custom spell color"), ByLabel(targets, "Corner aggro color")
    assert(group.layerButton:IsVisible())
    local layer, priorRaid = group.layerButton, raid.ciAggroColorR
    aggro.setRGB(.62, .51, .42)
    custom.setRGB(.28, .18, .52)
    assert(party.ciAggroColorR == .62 and party.ciCustomTL.r == .28 and raid.ciAggroColorR == priorRaid)
    -- A color the header picker sets has no row of its own (owner 2026-12-06, EditorRows.InPalette): a reveal ends on the header's
    -- button. One that waits for a switch keeps its row under Colors.
    local checkedCustom
    for _, row in ipairs(group.partByKey["Corner indicators"].settings) do
        if row.color then
            assert(group:Reveal("party", "Corner indicators", row) and group.inspectorMode == "all")
            local widget = group.unitEditorWidgets[row.key]
            if group.inPalette[row] then
                assert(not (widget and widget:IsVisible()), "the header picker sets a color that is listed too")
                if row.control == "menu2.gf_indicators.group.corner.editor.color" then
                    checkedCustom = true
                    local saved = party.ciCustomTL
                    CancelEdit(Header(group), { spells = "12345", r = .21, b = 0 })
                    local picker = OpenPicker(Header(group))
                    picker:SetOwner(ByLabel(picker.owners, "Custom spell color"))
                    local other = party.ciCustomTR
                    M.SetMenuStateValue("gfCornerSlotSelection", "TR")
                    picker:Apply(.12, .34, .56)
                    picker:Finish(true)
                    assert(party.ciCustomTR == other, "a stale picker wrote another corner")
                    M.SetMenuStateValue("gfCornerSlotSelection", "TL")
                    party.ciCustomTL = saved
                end
            else
                assert(group.currentRows.openDetails.Colors and group.currentRows.disclosures.Colors:IsVisible())
                assert(widget and widget:IsVisible() and widget._msuf2CommandAction.kind == "color")
            end
            assert(Header(group) and group.layerButton == layer and layer:IsVisible())
        end
    end
    assert(checkedCustom, "the header picker lost the custom corner color")
    local ancestor = group.inspector
    while ancestor do
        local stray = ancestor._msuf2ContextColorShortcut
        assert(not (stray and stray._msuf2BoundColorShortcut and stray:IsVisible()), "a palette leaked from a swatch into the group host")
        ancestor = ancestor:GetParent()
    end
    local captured = assert(custom.captureState, "the corner color target has no captured state")()
    custom.setRGB(.5, .5, .5)
    assert(party.ciCustomTL.r == .5, "the TL palette did not write TL")
    M.SetMenuStateValue("gfCornerSlotSelection", "TR")
    -- The palette opened for TL stays on TL, also where TR is a Custom Spell slot as well (its rows are enabled then).
    local slotTR = party.ciSlotTR
    party.ciSlotTR = "custom"
    w.core.GF.InvalidateConfCache()
    custom.setRGB(.98, .36, .51)
    assert(party.ciCustomTL.r == .5 and (not party.ciCustomTR or party.ciCustomTR.r ~= .98), "a palette opened for TL wrote the TR corner")
    -- Its Cancel still puts TL back after the slot moved: the captured state names its own corner.
    custom.restoreState(captured)
    assert(party.ciCustomTL.r == .28, "Cancel after a slot change kept the picked TL color")
    party.ciSlotTR = slotTR
    w.core.GF.InvalidateConfCache()
    Open(group, "raid", "Whole group")
    M.SetMenuStateValue("gfCornerSlotSelection", "TL")
    local raidCorner = raid.ciCustomTL
    custom.setRGB(.98, .36, .51)
    assert(party.ciCustomTL.r == .28 and raid.ciCustomTL == raidCorner and (not raidCorner or raidCorner.r ~= .98))
    aggro.setRGB(.91, .21, .22)
    assert(party.ciAggroColorR == .62 and raid.ciAggroColorR == priorRaid)
    raid.gfBarMode = "dark"
    local oldPartyDark, oldPartyOutline = party.gfDarkR, party.barOutlineColorR
    local whole = Palette(group)
    ByLabel(whole, "Health bar color").setRGB(.56, .26, .36)
    ByLabel(whole, "Outline color").setRGB(.39, .87, .21)
    assert(raid.gfDarkR == .56 and raid.barOutlineColorR == .39 and party.gfDarkR == oldPartyDark and party.barOutlineColorR == oldPartyOutline)
    Open(group, "priority", "Whole group")
    ByLabel(Palette(group), "Frame Outline Color").setRGB(.71, .31, .55)
    assert(db.gf_priority.barOutlineColor[1] == .71 and raid.barOutlineColorR == .39)
    local unit = M.EditorPilot.Open("player", "Defensive Buffs")
    Open(unit, "player", "Defensive Buffs")
    assert(Header(unit) and #Palette(unit) >= 1)
    local part = unit.partByKey["Defensive Buffs"]
    for _, row in ipairs(part.settings) do
        if row.color then
            assert(unit:Reveal("player", part.key, row) and unit.inspectorMode == "all" and Header(unit))
            if not unit.inPalette[row] then
                -- R3 U6: a part of 20 rows or fewer lists every group open; a folded Colors group still has to open for the reveal.
                local disclosure = unit.currentRows.disclosures and unit.currentRows.disclosures.Colors
                assert(not disclosure or unit.currentRows.openDetails.Colors and disclosure:IsVisible())
                assert(unit.unitEditorWidgets[row.key]:IsVisible())
            end
            return
        end
    end
    error("Defensive Buffs lost its color")
end
