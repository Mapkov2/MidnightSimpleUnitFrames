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
        if ui.homes then
            local found
            for _, b in ipairs(ui.homeDotButtons or {}) do
                if b:IsVisible() and b.dots.part.key == ui.inspectedKey then found = found or b end
            end
            assert(not ui.colorButton)
            assert(found and found._msuf2ThreeDotTextures[3]:IsShown(), "the home shows no dots for " .. tostring(ui.inspectedKey))
            return found
        end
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
    -- Reveal a color and check its actual section button, including when its picker is waiting on a switch.
    local function SectionDots(ui, row)
        local button = assert(ui.colorDots and ui.colorDots[row], "no dots for " .. row.label)
        local widget = ui.unitEditorWidgets[row.key]
        assert(button:IsVisible() and button._msuf2ThreeDotTextures[3]:IsShown() and not (widget and widget:IsVisible()), row.label)
        assert(button:IsEnabled() or button.reason and button.reason ~= "", row.label .. " is grey without a reason")
        return button
    end
    local function ColorRow(ui, label)
        for _, row in ipairs(ui.partByKey.Buffs.settings) do
            if row.label == label and ui:Reveal(ui.scope, "Buffs", row) then
                w:RunTimers()
                return SectionDots(ui, row)
            end
        end
        error("no color row " .. label)
    end
    local function ByLabel(targets, label)
        for _, target in ipairs(targets) do if (target.label or target._msuf2ColorLabel) == label then return target end end
        local seen = {}
        for _, target in ipairs(targets) do seen[#seen + 1] = tostring(target.label or target._msuf2ColorLabel) end
        error("header lost " .. label .. " (" .. table.concat(seen, ", ") .. ")")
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
    -- Copy is an explicit action, like Save. A mouse click can blur the channel first.
    do
        local owner = { r = 0, g = 1, b = 0 }
        function owner:GetRGB() return self.r, self.g, self.b end
        function owner:SetRGB(r, g, b) self.r, self.g, self.b = r, g, b end
        local other = { r = 0, g = 0, b = 1, GetRGB = owner.GetRGB, SetRGB = owner.SetRGB }
        local picker = M.Widgets.OpenColorContextPicker("RGB", { owner, other })
        picker:SetAdvanced(true)
        local red = picker.rgb[1]
        red:SetFocus()
        red:SetText("17")
        world.FireScript(red, "OnTextChanged", true)
        red:ClearFocus()
        picker.copy:Click("LeftButton")
        assert(picker.hex:GetText() == "#11FF00" and owner.r == 17 / 255,
            "Copy selected the previous HEX value after an RGB edit")
        picker.hex:ClearFocus()
        -- Copy leaves the keyboard focus in HEX, and only a typed draft may keep a field from following the color.
        local fields, focused = { picker.hex, picker.rgb[1], picker.rgb[2], picker.rgb[3] }
        for _, box in ipairs(fields) do
            box.SetFocus = function(self) focused = self end
            box.ClearFocus = function(self) if focused == self then focused = nil end end
            box.HasFocus = function(self) return focused == self end
        end
        picker.copy:Click("LeftButton")
        assert(focused == picker.hex, "Copy did not select the HEX field")
        world.FireScript(picker.colorSelect, "OnColorSelect", 1, 0, 0)
        picker.copy:Click("LeftButton")
        assert(picker.hex:GetText() == "#FF0000", "a second Copy selected the color from before the wheel")
        picker:SetOwner(other)
        assert(picker.hex:GetText() == "#0000FF", "the focused HEX field kept the previous target's color")
        picker:SetOwner(owner)
        red:SetFocus()
        world.FireScript(picker.colorSelect, "OnColorSelect", 0, 1, 0)
        assert(tonumber(red:GetText()) == 0, "the focused R field kept the color from before the wheel")
        picker.hex:SetFocus()
        picker.hex:SetText("#778899")
        world.FireScript(picker.hex, "OnTextChanged", true)
        picker:Apply(0, 1, 0)
        assert(picker.hex:GetText() == "#00FF00", "choosing the current color again left the typed HEX in its field")
        picker.hex:ClearFocus()
        for _, box in ipairs(fields) do box.SetFocus, box.ClearFocus, box.HasFocus = nil, nil, nil end
        local dropdown, picked = M.Widgets.OpenDropdown
        M.Widgets.OpenDropdown = function(_, _, _, choose) picked = choose return true end
        local function Switch(box, text, target)
            picked = nil
            box:SetText(text)
            world.FireScript(box, "OnTextChanged", true)
            picker.selector:Click("LeftButton")
            if picked then picked(target) end
        end
        Switch(picker.hex, "#112233", other)
        assert(picker.owner == other and owner.g == 34 / 255, "changing targets dropped the HEX edit")
        Switch(picker.rgb[1], "35", owner)
        assert(picker.owner == owner and other.r == 35 / 255, "changing targets dropped the RGB edit")
        Switch(picker.hex, "bad hex", other)
        assert(picker.owner == owner and picker.hex:GetText() == "bad hex", "invalid HEX silently switched targets")
        M.Widgets.OpenDropdown = dropdown
        picker.cancel:Click("LeftButton")
        assert(owner.r == 0 and owner.g == 1 and other.r == 0, "Cancel kept the colors submitted by Copy or switching targets")
        -- The Editing list closes itself on Escape, so the next Escape belongs to the picker.
        picker = M.Widgets.OpenColorContextPicker("RGB", { owner, other })
        local selector = picker.selector
        selector.GetLeft, selector.GetRight = function() return 100 end, function() return 400 end
        selector.GetTop, selector.GetBottom = function() return 500 end, function() return 470 end
        selector:Click("LeftButton")
        assert(M.Widgets.IsDropdownOpen(selector), "the Editing list did not open")
        for _, frame in ipairs(w.world.widgets.frames) do
            if frame:GetName() == "MSUF2NativeDropdownList" then world.FireScript(frame, "OnKeyDown", "ESCAPE") break end
        end
        assert(not M.Widgets.IsDropdownOpen() and picker:IsShown(), "Escape closed more than the Editing list")
        world.FireScript(picker, "OnKeyDown", "ESCAPE")
        assert(not picker:IsShown(), "the closed Editing list swallowed the picker's Escape")
        -- The picker can get the key first. Then it closes only its list.
        picker = M.Widgets.OpenColorContextPicker("RGB", { owner, other })
        selector:Click("LeftButton")
        world.FireScript(picker, "OnKeyDown", "ESCAPE")
        assert(not M.Widgets.IsDropdownOpen() and picker:IsShown(), "Escape closed the picker under its open list")
        picker.cancel:Click("LeftButton")
        selector.GetLeft, selector.GetRight, selector.GetTop, selector.GetBottom = nil, nil, nil, nil
        -- A palette target that brings no undo state of its own: Cancel takes its transaction back.
        M.ClearHistory()
        local general = M.EnsureDB().general
        local r = general.healPredictionColorR
        M.Widgets.OpenContextColors(nil, {}, { { label = "Heal", getRGB = function() return r or 0, 1, 0 end,
            setRGB = function(value) general.healPredictionColorR = value end } })
        picker:Apply(.7, 1, 0)
        assert(general.healPredictionColorR == .7 and M.IsHistoryCapturing(), "the palette target did not take the color")
        picker.cancel:Click("LeftButton")
        w:RunTimers()
        assert(general.healPredictionColorR == r and M.GetHistoryState().undoCount == 0 and not M.IsHistoryCapturing(),
            "Cancel kept a value or an Undo step of a palette color")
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
    -- The custom-color dialog belongs to the background selection. Cancel restores the prior scene as well as RGB.
    do
        local H, widgets = M.PreviewHelpers, M.Widgets
        local previous, dropdown = H.GetPreviewBackground(), widgets.OpenDropdown
        local button = H.EnsurePreviewBackgroundButton({}, w.env.CreateFrame("Frame", nil, w.env.UIParent))
        widgets.OpenDropdown = function(_, _, _, choose) choose("custom") end
        H.SetPreviewBackground("city_scene")
        local picker = OpenPicker(button)
        assert(H.GetPreviewBackground() == "custom")
        picker:Apply(.21, .22, .23)
        picker.cancel:Click("LeftButton")
        assert(H.GetPreviewBackground() == "city_scene", "Cancel kept the custom scene")
        picker = OpenPicker(button)
        picker:Apply(.42, .43, .44)
        picker.done:Click("LeftButton")
        assert(H.GetPreviewBackground() == "custom" and M.previewBackgroundCustomR == .42)
        picker = OpenPicker(button)
        picker:Apply(.65, .66, .67)
        picker.cancel:Click("LeftButton")
        assert(H.GetPreviewBackground() == "custom" and M.previewBackgroundCustomR == .42, "Cancel lost the earlier custom RGB")
        H.SetPreviewBackground(previous)
        widgets.OpenDropdown = dropdown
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
    -- A reveal picks the requested owner in its section, including when the section has several colors.
    local function ColorDots(ui, partKey, label)
        for _, row in ipairs(ui.partByKey[partKey].settings) do
            if row.color and row.label == label and ui:Reveal(ui.scope, partKey, row) then
                w:RunTimers()
                return SectionDots(ui, row)
            end
        end
        local seen = {}
        for _, row in ipairs(ui.partByKey[partKey].settings) do if row.color then seen[#seen + 1] = tostring(row.label) end end
        error(ui.scope .. ": no color row " .. label .. " in " .. partKey .. " (" .. table.concat(seen, ", ") .. ")")
    end
    local function Picked(ui, partKey, label, target)
        local picker = OpenPicker(ColorDots(ui, partKey, label))
        local owner = ByLabel(picker.owners, target or label)
        assert(picker.owner == owner, "the reveal opened the wrong color for " .. label)
        return picker
    end
    local function CancelSwatch(record)
        party.ciCustomTL = record
        M.ClearHistory() -- the fixture installed this sparse profile outside Menu2
        local count = M.GetHistoryState().undoCount
        local picker = Picked(group, "Corner indicators", "Custom Color", "Custom spell color")
        picker:Apply(.12, .34, .56)
        assert(party.ciCustomTL and party.ciCustomTL.r == .12, "native picker did not edit the selected Party corner")
        picker:Finish(true)
        assert(party.ciCustomTL == record, "Cancel materialized the sparse corner record")
        assert(M.GetHistoryState().undoCount == count, "Cancel created an Undo step")
        if record then assert(record.spells == "12345" and record.r == .21 and record.g == nil and record.b == 0) end
    end
    local function HomesCorner()
        db.menu2ColorPicker = nil
        CancelSwatch(nil)
        assert(db.menu2ColorPicker == nil, "opening and cancelling created picker preferences")
        -- Every available corner color belongs to the same section picker.
        local colors = 0
        for _, row in ipairs(group.partByKey["Corner indicators"].settings) do
            if row.color and group.mod.adapter.IsAvailable(row, "party") then
                assert(group:Reveal("party", "Corner indicators", row))
                w:RunTimers()
                local dots = SectionDots(group, row)
                assert(dots == Header(group) and dots.dots.offered[row], row.control .. " is missing from corner colors")
                colors = colors + 1
            end
        end
        assert(colors >= 2, "the Corners tab lost its colors")
        CancelSwatch({ spells = "12345", r = .21, b = 0 })
        -- A picker opened for TL stays on TL when the slot moves, also where TR is a Custom Spell slot as well.
        local saved, priorRaid = party.ciCustomTL, raid.ciAggroColorR
        party.ciCustomTL = { spells = "12345", r = .28 }
        local aggro = Picked(group, "Corner indicators", "Corner aggro color")
        aggro:Apply(.62, .51, .42)
        aggro:Finish(false)
        assert(party.ciAggroColorR == .62 and raid.ciAggroColorR == priorRaid, "the aggro color left the Party profile")
        local picker = Picked(group, "Corner indicators", "Custom Color", "Custom spell color")
        local other, slotTR = party.ciCustomTR, party.ciSlotTR
        M.SetMenuStateValue("gfCornerSlotSelection", "TR")
        party.ciSlotTR = "custom"
        w.core.GF.InvalidateConfCache()
        picker:Apply(.98, .36, .51)
        assert(party.ciCustomTR == other, "a stale picker wrote another corner")
        picker:Finish(true)
        assert(party.ciCustomTL.r == .28, "Cancel after a slot change kept the picked TL color")
        party.ciSlotTR = slotTR
        w.core.GF.InvalidateConfCache()
        M.SetMenuStateValue("gfCornerSlotSelection", "TL")
        -- A picker of Party left open while the editor shows Raid writes neither group.
        picker = Picked(group, "Corner indicators", "Custom Color", "Custom spell color")
        Open(group, "raid", "Whole group")
        local raidCorner = raid.ciCustomTL
        picker:Apply(.98, .36, .51)
        picker:Finish(false)
        assert(party.ciCustomTL.r == .28 and raid.ciCustomTL == raidCorner and (not raidCorner or raidCorner.r ~= .98),
            "a Party picker wrote after the switch to Raid")
        party.ciCustomTL = saved
        -- Raid's own colors write Raid: the health bar color in its home, the outline in Borders and highlights.
        raid.gfBarMode = "dark"
        local oldPartyDark, oldPartyOutline = party.gfDarkR, party.barOutlineColorR
        local cases = { { "Health", "Health bar color", .56, .26, .36 }, { "Frame Outline", "Frame Outline Color", .39, .87, .21, "Outline color" } }
        for _, case in ipairs(cases) do
            local paint = Picked(group, case[1], case[2], case[6])
            paint:Apply(case[3], case[4], case[5])
            paint:Finish(false)
        end
        assert(raid.gfDarkR == .56 and raid.barOutlineColorR == .39 and party.gfDarkR == oldPartyDark and party.barOutlineColorR == oldPartyOutline,
            "a Raid color picker wrote another group")
        -- The health color picker follows every mode with a color of its own: Dark, One color and Custom (no tile hides it).
        for _, barMode in ipairs({ "unified", "CUSTOM" }) do
            raid.gfBarMode = barMode
            w.core.GF.InvalidateConfCache()
            group:RefreshSelection()
            -- Shown all the way up: the tile section hides a row of another mode through its frame.
            local frame = ColorDots(group, "Health", "Health bar color")
            assert(frame:IsEnabled() and ByLabel(Palette(group), "Health bar color"))
            while frame and frame ~= group.inspectorPanel do
                assert(frame:IsShown(), "the health color button hides in " .. barMode)
                frame = frame:GetParent()
            end
        end
        raid.gfBarMode = "dark"
        w.core.GF.InvalidateConfCache()
        Open(group, "priority", "Whole group")
        local outline = Picked(group, "Frame Outline", "Frame outline color")
        outline:Apply(.71, .31, .55)
        outline:Finish(false)
        assert(db.gf_priority.barOutlineColor[1] == .71 and raid.barOutlineColorR == .39, "the Priority outline color left Priority")
        w.env.CreateFrame = create
    end
    if group.homes then
        HomesCorner()
    else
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
        ByLabel(Palette(group), "Frame outline color").setRGB(.71, .31, .55)
        assert(db.gf_priority.barOutlineColor[1] == .71 and raid.barOutlineColorR == .39)
    end
    if w.core.Client.IsRetail then
        -- Both fields replace one style table. Cancel must also restore the
        -- renderer and layout inheritance, even when both colors were edited.
        local function EnableBuffs(ui, scope)
            Open(ui, scope, "Buffs")
            local part = ui.partByKey.Buffs
            if ui.mod.adapter.Presence(part, scope) == false then
                ui.listScroll:SetSize(220, 2000)
                ui:Layout()
                local on = ui.homes and assert(ui.visibleByKey[ui.homeKey]).presence or ui.turnOnButton
                assert(on:IsVisible() and on:IsEnabled(), scope .. ": Buffs switch unavailable")
                on:Click("LeftButton")
                w:RunTimers()
            end
            assert(ui.mod.adapter.Presence(part, scope), scope .. ": Buffs stayed off")
        end
        local function CancelBars(ui, scope, lane, key, player)
            EnableBuffs(ui, scope)
            if player then player.overrideSharedLayout = false end
            local old = lane[key]
            M.ClearHistory()
            local button
            if ui.homes then
                -- Both colors share one picker and one Cancel.
                button = ColorRow(ui, "Aura Bar Fill Color")
                assert(ColorRow(ui, "Outline Color") == button, "the aura bar colors sit behind two buttons")
                assert(lane[key] == old and M.GetHistoryState().undoCount == 0, "revealing the aura bar colors wrote a value")
            else
                button = Header(ui)
            end
            assert(button:IsEnabled(), scope .. ": " .. tostring(button.reason))
            local picker = OpenPicker(button)
            picker:SetOwner(ByLabel(picker.owners, "Aura Bar Fill Color"))
            picker:Apply(.21, .22, .23)
            picker:SetOwner(ByLabel(picker.owners, "Outline Color"))
            picker:Apply(.31, .32, .33)
            assert(lane[key].fillColor[1] == .21 and lane[key].outlineColor[1] == .31)
            picker:Finish(true)
            w:RunTimers()
            assert(lane[key] == old, "Cancel replaced the original aura bar style")
            assert(M.GetHistoryState().undoCount == 0, "Cancel left an aura bar change in Undo")
        end
        party.auras.renderer, party.auras.buff.auraBarStyle = "NATIVE_12_1", nil
        CancelBars(group, "party", party.auras.buff, "auraBarStyle")
        assert(party.auras.renderer == "NATIVE_12_1")
        local player = db.auras3.perUnit.player
        player.layoutShared.buffAuraBarStyle = { height = 11 }
        CancelBars(M.EditorPilot.Open("player", "Buffs"), "player", player.layoutShared, "buffAuraBarStyle", player)
        assert(player.overrideSharedLayout == false)
        local pet = M.EditorPilot.Open("pet", "Buffs")
        EnableBuffs(pet, "pet")
        db.auras3.perUnit.pet = nil
        pet:RefreshSelection()
        M.ClearHistory()
        local button = pet.homes and ColorRow(pet, "Outline Color") or Header(pet)
        assert(button:IsEnabled(), tostring(button.reason))
        assert(not db.auras3.perUnit.pet and M.GetHistoryState().undoCount == 0, "revealing the pet's outline color made an override")
        local picker = OpenPicker(button)
        local outline = ByLabel(picker.owners, "Outline Color")
        if pet.homes then assert(picker.owner == outline, "the pet picker opened on the wrong color") end
        picker:SetOwner(outline)
        picker:Apply(.31, .32, .33)
        assert(db.auras3.perUnit.pet.layoutShared.buffAuraBarStyle.outlineColor[1] == .31)
        picker:Finish(true)
        w:RunTimers()
        assert(not db.auras3.perUnit.pet and M.GetHistoryState().undoCount == 0, "Cancel created a pet override")
    end
    -- The member frame palette owns the ordinary bar background. Changing a
    -- swatch must update the rendered mode, and Cancel restores sparse fields.
    do
        group = M.GroupEditor.Open("party", "Member frame")
        Open(group, "party", "Member frame")
        if group.homes then
            -- The rows of one home section sit on top of each other: keep all of them in view, so each paints and is live.
            group.inspectorPanel:SetSize(390, 2400)
            group:RefreshSelection()
        end
        local current = M.EnsureDB().gf_party
        current.barBgColorOverride, current.barBgColorMode, current.deadBgEnabled = nil, nil, false
        w.core.GF.InvalidateCompiledSpecs("party")
        group:RefreshSelection()
        local fields = {}
        for _, row in ipairs(group.partByKey["Member frame"].settings) do fields[row.savedKey] = row end
        local mode = assert(fields["gf_party.barBgColorMode"])
        assert(group:Reveal("party", "Member frame", mode))
        local order = {}
        for index, entry in ipairs(group.entries) do
            if entry.setting then order[entry.setting.savedKey] = index end
        end
        assert(order["gf_party.barBgFillMode"] < order[mode.savedKey] and order[mode.savedKey] < order["gf_party.deadBgEnabled"]
            and not order["gf_party.bgR"], "member frame should lead with normal backgrounds and keep the color behind dots")
        local function Swatch()
            if group.homes then
                local color = fields["gf_party.bgR"]
                assert(group:Reveal("party", "Member frame", color))
                w:RunTimers()
                local button = SectionDots(group, color)
                assert(button:IsEnabled() and not group.unitEditorWidgets[mode.key].backgroundSwatch:IsVisible())
                return button
            end
            local dropdown = group.unitEditorWidgets[mode.key]
            local chip = assert(dropdown.backgroundSwatch, "missing inline background swatch")
            assert(chip:IsVisible() and chip:IsEnabled() and chip:GetWidth() + dropdown:GetWidth() + 6 <= dropdown:GetParent():GetWidth())
            return chip
        end
        local function BackgroundRGB()
            if not group.homes then return Swatch():GetRGB() end
            return ByLabel(Swatch().dots.own.targets(), "Background Color").getRGB()
        end
        assert(group.unitEditorWidgets[mode.key]:GetValue() == "GLOBAL")
        local base = w.core.PublicGlobals.MSUF_GetBarBackgroundTintRGBA()
        assert(BackgroundRGB() == base)
        local other = M.EnsureDB().gf_raid
        local oldR, oldMode, oldOverride = other.bgR, other.barBgColorMode, other.barBgColorOverride
        local function Pick()
            local picker = OpenPicker(group.homes and Swatch() or Header(group))
            local owner = ByLabel(picker.owners, "Background Color")
            picker:SetOwner(owner)
            return picker, owner
        end
        local function Changed(conf)
            assert(conf.barBgColorMode == "custom" and conf.barBgColorOverride == true, "background picker left inherited mode")
            assert(conf.bgR == .21 and conf.bgG == .32 and conf.bgB == .43)
        end
        local function Inherited(conf, red, blue)
            assert(conf.barBgColorMode == nil and conf.barBgColorOverride == nil and conf.bgR == red and conf.bgG == .17 and conf.bgB == blue,
                "cancel or undo seeded a group override")
        end
        -- Finish pending client initialization before installing a sparse profile.
        w:RunTimers()
        current.bgR, current.bgG, current.bgB = nil, .17, nil
        M.ClearHistory()
        local picker = Pick()
        picker:Apply(.21, .32, .43)
        Changed(current)
        assert(BackgroundRGB() == .21, "live palette changes left a stale inline background")
        picker:Finish(true)
        w:RunTimers()
        Inherited(current)
        assert(BackgroundRGB() == base, "swatch ignored Cancel")
        -- The pick showed Custom in the mode row; the cancel puts the mode back, and the row shows it.
        assert(group.unitEditorWidgets[mode.key]:GetValue() == "GLOBAL",
            "background mode shows " .. tostring(group.unitEditorWidgets[mode.key]:GetValue()) .. " after Cancel")
        assert(M.GetHistoryState().undoCount == 0)
        -- Undo restores a fully populated profile, including dormant RGB values.
        current.bgR, current.bgB = .13, .18
        M.ClearHistory()
        picker = OpenPicker(Swatch())
        assert(picker.owner == ByLabel(picker.owners, "Background Color"), "swatch opened the wrong palette entry")
        picker:Apply(.21, .32, .43)
        picker:Finish(false)
        w:RunTimers()
        Changed(current)
        assert(group.unitEditorWidgets[mode.key]:GetValue() == "custom", "background mode still displays Frame Defaults")
        assert(BackgroundRGB() == .21, "swatch did not follow picker")
        local spec = w.core.GF.GetCompiledSpec("party")
        local r, g, b = w.core.PublicGlobals.MSUF_GetEffectiveHealthBarBackgroundTintRGBA({ MSUFSpec = spec })
        assert(r == .21 and g == .32 and b == .43, "rendered group background differs from the picker")
        local reopened, swatch = Pick()
        local x, y, z = swatch:GetRGB()
        assert(x == r and y == g and z == b, "reopened background picker lost the applied tint")
        reopened:Finish(true)
        assert(other.bgR == oldR and other.barBgColorMode == oldMode and other.barBgColorOverride == oldOverride)
        assert(M.Undo())
        w:RunTimers()
        Inherited(M.EnsureDB().gf_party, .13, .18)
        assert(BackgroundRGB() == base, "swatch ignored Undo")
        assert(M.Redo())
        w:RunTimers()
        current = M.EnsureDB().gf_party
        Changed(current)
        assert(group:Reveal("party", "Member frame", mode))
        local choose = group.unitEditorWidgets[mode.key]._msuf2CommandAction
        assert(choose.get() == "custom")
        choose.set("GLOBAL")
        w:RunTimers()
        assert(choose.get() == "GLOBAL" and current.barBgColorMode == nil and not current.barBgColorOverride,
            "Same as Frame Defaults still renders an override")
        local defaults, inherited = Pick()
        local dr, dg, db = w.core.PublicGlobals.MSUF_GetBarBackgroundTintRGBA()
        local pr, pg, pb = inherited:GetRGB()
        assert(pr == dr and pg == dg and pb == db, "Frame Defaults picker still shows the dormant swatch")
        defaults:Finish(true)
        choose.set("class")
        w:RunTimers()
        assert(not group.unitEditorWidgets[mode.key].backgroundSwatch:IsVisible(), "class mode showed a static tint")
        choose.set("custom")
        w:RunTimers()
        Changed(current)
        assert(BackgroundRGB() == .21, "switching to Custom tint lost the local swatch")
        for _, advanced in ipairs({ false, true }) do
            local typed = Pick()
            typed:SetAdvanced(advanced)
            local edit = advanced and typed.hex or typed.compactHex
            edit:SetFocus()
            edit:SetText("#525252")
            world.FireScript(edit, "OnTextChanged", true)
            edit:ClearFocus()
            world.FireScript(edit, "OnEditFocusLost")
            typed.done:Click("LeftButton")
            w:RunTimers()
            local value = 82 / 255
            assert(current.bgR == value and current.bgG == value and current.bgB == value, "Apply Color lost typed HEX")
            assert(M.Undo(), "HEX edit has no Undo")
            w:RunTimers()
            current = M.EnsureDB().gf_party
            Changed(current)
        end
        picker = Pick()
        picker:SetAdvanced(true)
        local red = picker.rgb[1]
        red:SetText("999")
        world.FireScript(red, "OnTextChanged", true)
        world.FireScript(red, "OnEnterPressed")
        assert(current.bgR == 1 and tonumber(red:GetText()) == 255, "RGB field differs from applied color")
        for i, value in ipairs({ 11, 77, 125 }) do
            local field = picker.rgb[i]
            field:SetText(tostring(value))
            world.FireScript(field, "OnTextChanged", true)
            world.FireScript(field, "OnEditFocusLost")
        end
        picker.done:Click("LeftButton")
        w:RunTimers()
        assert(current.bgR == 11 / 255 and current.bgG == 77 / 255 and current.bgB == 125 / 255, "Apply lost typed RGB")
        assert(M.Undo(), "RGB edit has no Undo")
        w:RunTimers()
        current = M.EnsureDB().gf_party
        Changed(current)
        picker = Pick()
        picker:SetAdvanced(true)
        picker.hex:SetText("oops")
        world.FireScript(picker.hex, "OnTextChanged", true)
        picker.done:Click("LeftButton")
        assert(picker:IsShown(), "malformed HEX dismissed the picker")
        picker.hex:SetText("#121212")
        world.FireScript(picker.hex, "OnTextChanged", true)
        picker.cancel:Click("LeftButton")
        Changed(current)
        -- Modern Raid UI supplies local RGB and an override but inherits the custom mode.
        current.barBgColorMode = nil
        current.bgR, current.bgG, current.bgB = .32, .32, .32
        assert(choose.get() == "custom" and current.barBgColorMode == nil, "preset tint mislabeled as Frame Defaults")
        local toggle, dead = fields["gf_party.deadBgEnabled"], fields["gf_party.deadBgR"]
        assert(group:Reveal("party", "Member frame", toggle))
        local deadColor = group.unitEditorWidgets[dead.key]
        assert(not (deadColor and deadColor:IsVisible()) and not (group.inPalette or {})[dead],
            "disabled dead tint masquerades as the ordinary background")
        group.unitEditorWidgets[toggle.key]._msuf2CommandAction.set(true)
        w:RunTimers()
        -- The enabled dead tint joins the ordinary background in its picker.
        assert(group.homes or group.inPalette[dead] and ByLabel(Palette(group), "Dead / Offline Background"))
        local function DeadSwatch()
            assert(group:Reveal("party", "Member frame", dead))
            w:RunTimers()
            local button = SectionDots(group, dead)
            assert(button == group.colorDots[fields["gf_party.bgR"]] and button.dots.offered[dead], "dead tint missed the background dots")
            return button
        end
        if group.homes then DeadSwatch() else assert(group:Reveal("party", "Member frame", dead)) end
        picker = OpenPicker(Swatch())
        assert(picker.owner == ByLabel(picker.owners, "Background Color"), "shortcut reopened the previously selected dead tint")
        picker:Finish(true)
        picker = OpenPicker(group.homes and DeadSwatch() or Header(group))
        assert(picker.owner == ByLabel(picker.owners, "Dead / Offline Background"), "shortcut changed the header selection")
        picker:Apply(.67, .23, .12)
        assert(current.deadBgR == .67 and current.bgR == .32, "dead tint overwrote the normal background")
        picker:Finish(true)
        w:RunTimers()
        group.unitEditorWidgets[toggle.key]._msuf2CommandAction.set(false)
        w:RunTimers()
        if group.homes then
            assert(not group:Reveal("party", "Member frame", dead) and not Swatch().dots.offered[dead], "disabled dead tint stayed in the picker")
        else
            assert(not group.inPalette[dead] and ByLabel(Palette(group), "Background Color"))
        end
    end
    -- Some layouts carry a local tint without a local mode. The shared
    -- shortcut must not recolor every other frame behind that override.
    do
        local unit = M.EditorPilot.Open("player", "Whole frame")
        local current = M.EnsureDB()
        local general, player, other = current.general, current.player, current.target
        general.barBgColorMode, general.darkBgCustomColor = "custom", true
        general.classBarBgR, general.classBarBgG, general.classBarBgB = .07, .08, .09
        player.barBgColorOverride, player.bgR, player.bgG, player.bgB = true, .12, .10, .08
        other.barBgColorOverride, other.bgR = true, .32
        local function Pick(key)
            unit = M.EditorPilot.Open("player", key)
            Open(unit, "player", key)
            w:RunTimers()
            local picker = OpenPicker(Header(unit))
            picker:SetOwner(ByLabel(picker.owners, "Player: Background Color"))
            return picker
        end
        local picker = Pick("Health")
        -- A home's dots open the Health bar's colors in place; the parts list's palette opened them in All frames.
        assert((unit.homes or M.activeKey == "frame_defaults") and picker.owner:GetRGB() == .12)
        picker:Apply(.21, .31, .41)
        assert(player.bgR == .21 and other.bgR == .32 and general.classBarBgR == .07)
        picker:Finish(true)
        assert(player.bgR == .12 and player.barBgColorOverride)
        picker = Pick("Whole frame")
        assert(picker.colorMode:IsVisible() and not picker.owner._msuf2GetColorMode())
        local function TypeAndToggle(text)
            picker.compactHex:SetText(text)
            world.FireScript(picker.compactHex, "OnTextChanged", true)
            picker.colorMode:Click()
        end
        TypeAndToggle("bad hex")
        assert(player.barBgColorOverride and picker.compactHex:GetText() == "bad hex", "invalid HEX switched modes")
        TypeAndToggle("#112233")
        assert(not player.barBgColorOverride and player.bgR == 17 / 255, "inheritance lost the local HEX edit")
        general.classBarBgR, general.classBarBgG, general.classBarBgB = 0, 0, 0
        picker:Refresh()
        assert(picker.owner:GetRGB() == 0)
        picker.colorMode:Click()
        assert(player.barBgColorOverride and player.bgR == 17 / 255, "a plain toggle did not restore the previous local tint")
        picker.colorMode:Click()
        TypeAndToggle("#000000")
        assert(player.barBgColorOverride and player.bgR == 0 and player.bgG == 0 and player.bgB == 0,
            "an explicit HEX matching the shared tint restored an older local tint")
        TypeAndToggle("#112233")
        picker:SetAdvanced(true)
        picker.rgb[1]:SetText("0")
        world.FireScript(picker.rgb[1], "OnTextChanged", true)
        picker.colorMode:Click()
        assert(player.barBgColorOverride and player.bgR == 0 and player.bgG == 0 and player.bgB == 0,
            "an explicit RGB matching the shared tint restored an older local tint")
        picker:SetAdvanced(false)
        picker.colorMode:Click()
        general.classBarBgR, general.classBarBgG, general.classBarBgB = .07, .08, .09
        picker:Refresh()
        TypeAndToggle("#334455")
        assert(player.barBgColorOverride and player.bgR == 51 / 255, "typing over a shared color inverted the requested mode")
        picker.colorMode:Click()
        assert(not player.barBgColorOverride and picker.owner:GetRGB() == .07)
        picker:Finish(true)
        assert(player.barBgColorOverride and player.bgR == .12)
        M.ClearHistory()
        picker = Pick("Whole frame")
        picker.colorMode:Click()
        picker:Finish(false)
        w:RunTimers()
        assert(not player.barBgColorOverride and player.bgR == .12)
        assert(M.Undo())
        w:RunTimers()
        assert(M.EnsureDB().player.barBgColorOverride)
        assert(M.Redo())
        w:RunTimers()
        current = M.EnsureDB()
        player = current.player
        assert(not player.barBgColorOverride)
        picker = Pick("Whole frame")
        assert(picker.owner._msuf2GetColorMode() and picker.owner:GetRGB() == .07)
        local label = picker.colorMode:GetText()
        local oldOpacity = current.general.classBarBgA
        picker:ApplyOpacity(.72)
        assert(player.hpBgAlpha == .72 and not player.barBgColorOverride and current.general.classBarBgA == oldOpacity)
        picker:Apply(.42, .53, .64)
        assert(not picker.owner._msuf2GetColorMode() and player.barBgColorOverride and label ~= picker.colorMode:GetText())
        picker:Finish(false)
        w:RunTimers()
        local frame = unit.unitBox._unitScene:Frame()
        local r, g, b = w.core.PublicGlobals.MSUF_GetEffectiveHealthBarBackgroundTintRGBA(frame)
        assert(r == .42 and g == .53 and b == .64, "unit background did not repaint")
        assert(current.general.classBarBgR == .07 and current.target.bgR == .32)
        assert(M.ResolveContextColorReferences("health.background.current", { scope = "shared" })[1].getRGB() == .07)
        -- The same space in the picker holds the existing power color switch.
        picker = Pick("Whole frame")
        local wasClass = M.PowerBarColorByClass.get()
        local power = M.ResolveContextColorReferences("power.current", { unit = "player" })[1]
        picker:SetOwner(ByLabel(picker.owners, power.label .. " (all frames)"))
        assert(picker.colorMode:IsVisible() and picker.colorMode:GetText():find("Power bar color by class", 1, true))
        picker.colorMode:Click()
        assert(M.PowerBarColorByClass.get() ~= wasClass and player.barBgColorOverride)
        picker:Finish(true)
        assert(M.PowerBarColorByClass.get() == wasClass)
        -- Turning off inheritance without moving the wheel still pins the
        -- current color. Cancel restores the absence of all four fields.
        player.barBgColorOverride, player.bgR, player.bgG, player.bgB = nil, nil, nil, nil
        picker = Pick("Whole frame")
        picker.colorMode:Click()
        assert(player.barBgColorOverride and player.bgR == .07 and player.bgG == .08 and player.bgB == .09,
            "disabling inheritance left channels linked to the shared color")
        picker:Finish(true)
        assert(not player.barBgColorOverride and not player.bgR and not player.bgG and not player.bgB)
        current.general.barBgColorMode = "class"
        assert(#M.ResolveContextColorReferences("health.background.current", { unit = "player" }) == 0)
    end
    -- Custom name color is editable where the mode is chosen. Use the actual picker, including its scope and history.
    local function NameColor(scope, key)
        local grouped, defaults = key:find("^gf_"), key == "general"
        local part = (grouped or defaults) and "Name" or "Name and texts"
        local current = M.EnsureDB()
        local conf = current[key]
        local sibling = key == "gf_raid" and (current.gf_mythicraid or current.gf_party) or current.gf_raid
        sibling.nameColorR = .91
        if not defaults then
            current.general.nameColorMode, current.general.nameColorR = "CUSTOM", .24
            conf.fontStyle = conf.fontStyle or {}
            conf.fontStyle.nameColorMode, conf.fontStyle.nameClassColor = false, false
            conf.nameColorMode, conf.nameColorR = "DEFAULT", .16
        end
        if grouped then conf.enabled = true w.core.GF.InvalidateConfCache() end
        local ui = grouped and M.GroupEditor.Open(scope, part) or M.EditorPilot.Open(scope, part)
        Open(ui, scope, part)
        local setting
        for _, row in ipairs(ui.partByKey[part].settings) do
            if row.control == "menu2.opt.fonts.global.colors.player.name" then setting = row end
        end
        assert(ui:Reveal(scope, part, assert(setting)))
        w:RunTimers()
        local function Dropdown() return ui.unitEditorWidgets[setting.key] end
        local function Choose(value)
            local control = Dropdown()
            control:Click()
            assert(M.Widgets.IsDropdownOpen(control), key .. ": name mode locked")
            for _, row in ipairs(w.world.widgets.frames) do
                if row._msuf2Owner == control and row._msuf2Value == value and row:IsShown() then row:Click() break end
            end
            w:RunTimers()
            assert(Dropdown():GetValue() == value, key .. ": wrong player name mode")
        end
        local function Swatch()
            local control = Dropdown()
            if grouped then
                local button = Header(ui)
                assert(button:IsEnabled() and not control.nameSwatch and button:GetWidth() <= ui.inspectWidth, key .. ": name dots inaccessible")
                return button
            end
            local chip = assert(control.nameSwatch, key .. ": Custom name color offers no picker")
            assert(chip:IsVisible() and chip:IsEnabled(), key .. ": name swatch inaccessible")
            assert(chip:GetWidth() + control:GetWidth() + 6 <= control:GetParent():GetWidth())
            return chip
        end
        local function NameRGB()
            if not grouped then return Swatch():GetRGB() end
            local panel = OpenPicker(Swatch())
            local red = panel.owner:GetRGB()
            panel:Finish(true)
            return red
        end
        local function Inactive()
            if not grouped then return not Dropdown().nameSwatch:IsVisible() end
            local dots = Header(ui)
            return not Dropdown().nameSwatch and not dots:IsEnabled() and dots.reason and dots.reason ~= ""
        end
        if not defaults then
            assert(Dropdown():GetValue() == "CUSTOM" and NameRGB() == .24, key .. ": inherited custom tint hidden")
            local inherited = OpenPicker(Swatch())
            inherited:Apply(.31, .12, .53)
            assert(conf.nameColorR == .31 and conf.nameColorMode == "CUSTOM" and conf.fontStyle.nameColorMode)
            assert(current.general.nameColorR == .24)
            inherited:Finish(true)
            w:RunTimers()
            assert(conf.nameColorMode == "DEFAULT" and conf.nameColorR == .16 and conf.fontStyle.nameColorMode == false)
            assert(NameRGB() == .24)
        end
        Choose("CLASS")
        assert(Inactive())
        Choose("CUSTOM")
        Swatch()
        local oldOverride = conf.fontOverride
        conf.nameColorR, conf.nameColorG, conf.nameColorB = nil, .17, nil
        if not defaults then
            conf.fontStyle.nameColorR, conf.fontStyle.nameColorG, conf.fontStyle.nameColorB = false, true, nil
        end
        local function Original(entry, r, b)
            assert(entry.nameColorR == r and entry.nameColorG == .17 and entry.nameColorB == b)
            assert(entry.fontOverride == oldOverride and entry.nameColorMode == "CUSTOM")
            if not defaults then
                assert(entry.fontStyle.nameColorR == false and entry.fontStyle.nameColorG and entry.fontStyle.nameColorB == nil,
                    key .. ": Cancel/Undo changed channel ownership")
            end
        end
        M.ClearHistory()
        local picker = OpenPicker(Swatch())
        picker:Apply(.21, .32, .43)
        assert(conf.nameColorR == .21 and (grouped and picker.owner:GetRGB() or Swatch():GetRGB()) == .21, key .. ": stale picker color")
        picker:Finish(true)
        w:RunTimers()
        Original(conf)
        assert(M.GetHistoryState().undoCount == 0, key .. ": Cancel wrote history")
        -- Undo reloads the profile and fills missing channels. Pin non-white values to prove all three survive.
        conf.nameColorR, conf.nameColorB = .13, .18
        M.ClearHistory()
        picker = OpenPicker(Swatch())
        assert(picker.owner:GetRGB() == .13)
        picker:Apply(.32, .43, .54)
        picker:Apply(.47, .58, .69)
        picker:Finish(false)
        w:RunTimers()
        assert(conf.nameColorR == .47 and conf.nameColorG == .58 and conf.nameColorB == .69 and NameRGB() == .47)
        assert(conf.fontOverride == oldOverride and (defaults or current.general.nameColorR == .24))
        assert(sibling.nameColorR == .91, key .. ": changed a sibling's color")
        if grouped then
            local cell = ui.groupBox._mock._cell
            assert(cell.MSUFSpec.text.nameColor.r == .47 and cell.nameText.textColor[1] == .47, key .. ": stale preview")
        end
        assert(M.GetHistoryState().undoCount == 1 and M.Undo())
        w:RunTimers()
        Original(M.EnsureDB()[key], .13, .18)
        assert(NameRGB() == .13)
        assert(M.Redo())
        w:RunTimers()
        assert(M.EnsureDB()[key].nameColorR == .47 and NameRGB() == .47)
        picker = OpenPicker(Swatch())
        local owner = picker.owner
        picker:Finish(true)
        Choose("DEFAULT")
        assert(Inactive())
        owner._msuf2OnColorChanged(.12, .24, .36)
        assert(not owner:IsEnabled() and M.EnsureDB()[key].nameColorR == .47, key .. ": inactive swatch accepted input")
    end
    NameColor("party", "gf_party")
    NameColor("raid", "gf_raid")
    if w.world.flavor == "Mainline" then NameColor("mythicraid", "gf_mythicraid") end
    NameColor("player", "player")
    NameColor("all frames", "general")
    -- All frames keeps waiting gradient colors behind the disabled header dots. Hover must actually explain the lock.
    do
        local defaults = assert(M.EditorPilot.Open("all frames", "Bar gradients"))
        Open(defaults, "all frames", "Bar gradients")
        local count = 0
        for _, row in ipairs(defaults.partByKey["Bar gradients"].settings) do
            if M.Widgets.IsDetailColor(row) and defaults.mod.adapter.IsAvailable(row, defaults.scope) then
                assert(defaults:Reveal(defaults.scope, "Bar gradients", row))
                local dots = Header(defaults)
                for _, entry in ipairs(defaults.entries) do assert(entry.setting ~= row, row.label .. " has a row") end
                assert(not dots:IsEnabled() and dots.reason and dots.reason ~= "", row.label .. " has no disabled reason")
                local tooltip, said = w.env.GameTooltip
                local add = tooltip.AddLine
                tooltip.AddLine = function(_, line) said = said or line == M.Tr(dots.reason) end
                world.FireScript(dots, "OnEnter")
                tooltip.AddLine = add
                world.FireScript(dots, "OnLeave")
                assert(said, row.label .. " has no tooltip reason")
                count = count + 1
            end
        end
        assert(count >= 3, "missing gradient colors")
        -- All frames' steps set these colors on the dots of their sections (AF-B1): each usable one is in its dots' picker.
        for _, key in ipairs({ "Auras", "Interrupt and latency" }) do
            Open(defaults, "all frames", key)
            local tested = 0
            for _, row in ipairs(defaults.partByKey[key].settings) do
                if M.Widgets.IsDetailColor(row) and defaults.mod.adapter.IsAvailable(row, defaults.scope)
                    and (key == "Auras" or row.label == "Unavailable fill color") then
                    assert(defaults:Reveal(defaults.scope, key, row))
                    w:RunTimers()
                    local dots = SectionDots(defaults, row)
                    local access = M.EditorRows.InPalette(defaults, dots.dots.colors or {})[row]
                    if access then
                        local picker = OpenPicker(dots)
                        local owner = ByLabel(picker.owners, access.decl.colorLabel or row.label)
                        local r, g, b = access.get()
                        local countBefore = M.GetHistoryState().undoCount
                        picker:SetOwner(owner)
                        picker:Apply(.12, .34, .56)
                        assert(math.abs(access.get() - .12) < .001, row.label .. " did not apply")
                        picker:Finish(true)
                        local red, green, blue = access.get()
                        assert(red == r and green == g and blue == b, row.label .. " failed to restore RGB")
                        assert(M.GetHistoryState().undoCount == countBefore, row.label .. " created an undo step on Cancel")
                        tested = tested + 1
                    end
                end
            end
            assert(tested == (key == "Auras" and 3 or 1), key .. " did not expose all added colors (" .. tested .. ")")
        end
        -- One pick paints the icons of every aura type. Cancel gives each type its own color back, and none to a type that stored none.
        local appearance = w.core.MSUF_Auras3.MenuModel
        local styles = db.auras3.shared.appearanceIconStyles
        styles.externals = nil
        for label, key in pairs({ ["Icon Border Color"] = "styleBorderColor", ["Icon Shadow Color"] = "styleShadowColor" }) do
            appearance.WriteSharedAppearanceValue("buff", key, { 1, 0, 0, .7 })
            appearance.WriteSharedAppearanceValue("debuff", key, { 0, 1, 0, .4 })
            M.ClearHistory()
            local options = M.AurasParts.IconStyleColorOptions("all")
            local open, picker = M.Widgets.OpenColorContextPicker
            M.Widgets.OpenColorContextPicker = function(...) picker = open(...) return picker end
            M.Widgets.OpenContextColors(nil, options)
            M.Widgets.OpenColorContextPicker = open
            picker:SetOwner(ByLabel(picker.owners, label))
            picker:Apply(.27, .38, .49)
            for _, kind in ipairs(appearance.ALL_APPEARANCE_KINDS) do
                assert(styles[kind][key][1] == .27, label .. " did not paint " .. kind)
            end
            assert(styles.buff[key][4] == .7 and styles.debuff[key][4] == .4, label .. " gave Debuffs the opacity of Buffs")
            picker:Finish(true)
            assert(table.concat(styles.buff[key], ",") == "1,0,0,0.7", label .. ": Cancel changed Buffs")
            assert(table.concat(styles.debuff[key], ",") == "0,1,0,0.4", label .. ": Cancel gave Debuffs the color of Buffs")
            assert(styles.externals == nil, label .. ": Cancel stored a color for External defensives")
            assert(M.GetHistoryState().undoCount == 0, label .. ": Cancel left an Undo step")
        end
        -- The opacity rows of All frames > Auras set the opacity of every type and leave its color.
        local all, rows = M.EditorPilot.Open("all frames"), 0
        for _, setting in ipairs(all.partByKey.Auras.settings) do
            local key = setting.control:find("color-alpha", 1, true) and setting.savedKey:match("%.(%w+)$")
            if key then
                assert(M.EditorSpecs.RowAccess(setting, "all frames")).set(33)
                assert(table.concat(styles.buff[key], ",") == "1,0,0,0.33" and table.concat(styles.debuff[key], ",") == "0,1,0,0.33",
                    setting.label .. " gave Debuffs the color of Buffs")
                rows = rows + 1
            end
        end
        assert(rows == 2, "All frames lost its icon opacity rows")
        w:RunTimers()
    end
    local unit = M.EditorPilot.Open("player", "Defensive Buffs")
    Open(unit, "player", "Defensive Buffs")
    local part, checked = unit.partByKey["Defensive Buffs"], 0
    for _, row in ipairs(part.settings) do
        if row.color then
            assert(unit:Reveal("player", part.key, row))
            w:RunTimers()
            assert(unit.homeKey == "Buffs" and M.UnitEditorHomes.Tab(unit, unit.homes.byKey.Buffs).label == "Defensive")
            local dots = SectionDots(unit, row)
            assert(dots:IsEnabled(), row.label .. ": " .. tostring(dots.reason))
            local access = assert(dots.dots.offered[row], row.label)
            local r, g, b = access.get()
            local count = M.GetHistoryState().undoCount
            local picker = OpenPicker(dots)
            assert(picker.owner == ByLabel(picker.owners, access.decl.colorLabel or row.label), row.label)
            picker:Apply(.12, .34, .56)
            assert(access.get() == .12, row.label .. " did not apply")
            picker:Finish(true)
            w:RunTimers()
            local red, green, blue = access.get()
            assert(red == r and green == g and blue == b, row.label .. " failed to restore RGB")
            assert(M.GetHistoryState().undoCount == count, row.label .. " created an undo step on Cancel")
            picker = OpenPicker(ColorDots(unit, part.key, row.label))
            picker:Apply(.17, .29, .41)
            picker:Apply(.27, .39, .51)
            picker:Finish(false)
            assert(access.get() == .27 and M.GetHistoryState().undoCount == count + 1, row.label .. " was not one Undo step")
            assert(M.Undo())
            w:RunTimers()
            red, green, blue = access.get()
            assert(red == r and green == g and blue == b and M.GetHistoryState().undoCount == count, row.label .. " Undo lost RGB")
            checked = checked + 1
        end
    end
    assert(checked > 0, "Defensive Buffs lost its color")
end
