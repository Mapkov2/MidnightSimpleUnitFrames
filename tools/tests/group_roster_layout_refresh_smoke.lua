-- lua tools/tests/group_roster_layout_refresh_smoke.lua <root> [flavor]
-- What a settled roster change has to bring along besides the unit tokens, on the real group runtime:
-- the block anchor covers every subgroup that is shown, aura icons take the size of the raid's step, the
-- Priority Frames key knows a raid member on whichever block the mouse is over, and the unit tooltip follows the
-- player its button shows.
local root, flavor = arg[1] or ".", arg[2] or "Mainline"
local subgroup, hovered, hidden, occupant, tanks = {}, {}, {}, {}, {}
local h = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))().New(root, flavor, {
    nativeLayout = true,
    beforeBoot = function(world)
        local env = world.env
        local members = env.GetNumGroupMembers
        env.GetNumGroupMembers = function()
            world.memberReads = (world.memberReads or 0) + 1
            return members()
        end
        env.GetRaidRosterInfo = function(index)
            local unit = world.units[index]
            if not unit then return nil end
            if index == subgroup.missing then return nil, 0, subgroup[index] end
            return "Name-" .. unit, 0, subgroup[index] or math.floor((index - 1) / 5) + 1, 60, "Warrior", "WARRIOR",
                nil, true, false, nil, nil, "DAMAGER"
        end
        env.IsInInstance = function() return false, "none" end
        -- What a profile switch reads outside the group frames.
        env.MAX_BOSS_FRAMES, env.MAX_ARENA_ENEMIES = 5, 5
        env.UnitPowerMax, env.UnitPower = function() return 5 end, function() return 3 end
        local unitName = env.UnitName
        env.UnitName = function(unit) return occupant[unit] or unitName(unit) end
        env.issecretvalue = function(value) return value == hidden end
        env.GetMouseFoci = function() return hovered end
        env.UnitGroupRolesAssigned = function(unit) return tanks[unit] and "TANK" or "DAMAGER" end
        env.UnitInRaid = function(unit)
            if hidden.on then return hidden end
            unit = world.raidAliases and world.raidAliases[unit] or unit
            for index = 1, world.raid and #world.units or 0 do if world.units[index] == unit then return index end end
        end
    end,
})
local GF = h.GF
GF.EnsureDB()
local party, raid, priority = GF.GetConf("party"), GF.GetConf("raid"), GF.GetPriorityConf()
party.smallRaidAsParty = false
raid.enabled, raid.width, raid.height, raid.spacing = true, 100, 40, 2
raid.frameScaleMode, raid.layoutTiersEnabled = "off", false
raid.unitsPerColumn, raid.maxColumns, raid.growth, raid.groupGrowth = 5, 8, "DOWN", nil
raid.point, raid.relativePoint, raid.offsetX, raid.offsetY = "CENTER", "CENTER", 0, 0

local function Settle()
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunDeferred()
end

-- One header per subgroup: the anchor must reach the last subgroup that is shown, or Priority Frames attached to
-- its right edge land on raid buttons.
do
    raid.preserveRaidGroups, raid.sortMode, raid.sortClassPriority = true, "GROUP_ROLE", true
    priority.enabled, priority.autoTanks, priority.anchorMode, priority.attachGap = true, false, "RIGHT", 8
    local function Raid(groups, collapse)
        for index = 1, 40 do subgroup[index] = groups[index] end
        raid.collapseEmptyGroups = collapse
        h:SetRaid(#groups)
        GF.RefreshAll()
        Settle()
    end
    local function Check(width, label)
        local anchor = GF.anchors.raid
        assert(anchor:GetWidth() == width, ("%s: anchor %s wide, expected %s"):format(label, anchor:GetWidth(), width))
        local right = anchor:GetLeft()
        for _, header in ipairs(GF.raidGroupHeaders) do
            for _, child in ipairs(h:Children(header)) do
                if header:IsShown() and child:IsShown() then right = math.max(right, child:GetRight()) end
            end
        end
        assert(right == anchor:GetRight(), label .. ": the anchor does not end at the last raid button")
        assert(GF.anchors.priority:GetLeft() >= right + 8, label .. ": Priority Frames overlap the raid")
    end
    Raid({ 1, 8 }, true)
    assert(GF.TogglePriorityUnit("raid2"))
    h:RunDeferred()
    Check(202, "subgroups 1 and 8 closed up")
    -- Until every name is known, native headers place members by subgroup number, even with collapse on.
    subgroup.missing = 3
    Raid({ 1, 2, 8 }, true)
    local second = GF.raidGroupHeaders[2]
    local button = h:Children(second)[1]
    assert(second:GetAttribute("groupFilter") == "2" and button:IsShown() and button:GetAttribute("unit") == "raid2")
    local edge = GF.anchors.priority:GetLeft()
    assert(edge >= button:GetRight() + 8, ("Priority at %s overlaps native subgroup 2 ending at %s"):format(edge, button:GetRight()))
    assert(GF.anchors.raid:GetWidth() == 814, "incomplete roster did not reserve the native header span")
    subgroup.missing = nil
    Settle()
    Check(304, "the full roster collapsed again")

    local uneven = { 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4 }
    Raid(uneven, false)
    Check(406, "fifteen members in four subgroups")
    -- The outdoor combat handover rebuilds the headers without a sorted roster; the block must not move for it.
    h:EnterCombat()
    assert(GF.raidGroupHeaders[1]:GetAttribute("nameList") == nil, "the pull did not hand the raid to the native sort")
    assert(GF.anchors.raid:GetWidth() == 406, "the raid block changed its size at the pull")
    h:LeaveCombat()
    h:RunDeferred()
    Raid({ 1, 1, 1, 1, 1, 2, 2, 2, 2, 2 }, false)
    Check(202, "two full subgroups")
    GF.ClearPriorityPins()
    priority.enabled = false
    raid.preserveRaidGroups, raid.collapseEmptyGroups, raid.sortMode, raid.sortClassPriority = false, false, "INDEX", false
end

-- A hidden reused secure header can retain its prior measured rectangle until
-- it is shown. Its stale size must not replace the freshly computed footprint.
do
    raid.preserveRaidGroups, raid.width, raid.height, raid.spacing = false, 100, 40, 2
    raid.unitsPerColumn, raid.maxColumns, raid.growth = 5, 8, "DOWN"
    h:SetRaid(5)
    GF.RefreshAll()
    Settle()
    local header, anchor = assert(GF.headers.raid), assert(GF.anchors.raid)
    header:Hide()
    assert(not header:IsShown(), "hidden-header fixture did not hide the reused header")
    local getWidth, getHeight = header.GetWidth, header.GetHeight
    header.GetWidth = function(self) return self:IsShown() and getWidth(self) or 165 end
    header.GetHeight = function(self) return self:IsShown() and getHeight(self) or 111 end
    header:SetSize(165, 111)
    raid.width = 300
    GF.RefreshAll()
    Settle()
    assert(GF.headers.raid == header, "the hidden-header fixture did not reuse its header")
    assert(anchor:GetWidth() >= 300,
        ("a hidden reused header replaced the new group footprint with its stale width %s"):format(anchor:GetWidth()))
    header.GetWidth, header.GetHeight = getWidth, getHeight

    local complete
    for index = 1, 80 do
        local name, value = debug.getupvalue(GF.SetupHeader, index)
        if name == "CompleteHeaderLayoutRebind" then complete = value break end
        if not name then break end
    end
    assert(complete, "the group setup no longer exposes its completion helper")
    local hiddenHeader = h.widgets:CreateFrame("Frame", nil, h.widgets.UIParent)
    hiddenHeader:SetSize(165, 111)
    hiddenHeader:Hide()
    complete(hiddenHeader, false, nil, nil, "raid", "raid", raid, anchor, 300, 200, 5, false, false, false, false)
    assert(anchor:GetWidth() == 300,
        ("hidden stale geometry changed the calculated anchor to %s"):format(anchor:GetWidth()))
end

-- Scale Icons for Large Groups: icons shrink above 15 and above 25 members and grow back, without a settings change.
do
    local auras = raid.auras
    raid.auras = true
    GF.EnsureDB()
    GF.InvalidateCompiledSpecs("raid")
    local fallback = GF.CompileSpec("raid")
    assert(not fallback.auras.dynamicScale and not GF.DynamicAuraScaleStale("raid"), "malformed auras should use the static defaults")
    raid.auras = auras
    auras.enabled, auras.dynamicScale, auras.buff.enabled, auras.buff.size, auras.buff.iconScale = true, true, true, 20, 100
    priority.enabled, priority.autoTanks = true, false
    for index = 1, 40 do subgroup[index] = nil end
    h:SetRaid(15)
    GF.InvalidateCompiledSpecs("raid")
    h.memberReads = 0
    GF.CompileSpec("raid")
    assert(h.memberReads == 1, ("a cold raid aura compile read the roster %d times"):format(h.memberReads))
    GF.RefreshAll()
    Settle()
    assert(GF.TogglePriorityUnit("raid2"))
    h:RunDeferred()
    local base
    for _, step in ipairs({ { 15, 20 }, { 16, 17 }, { 25, 17, true }, { 26, 14 }, { 25, 17 }, { 15, 20 } }) do
        local count, size, sameStep = unpack(step)
        h:SetRaid(count)
        Settle()
        local checked = { raid = 0, priority = 0 }
        for key in pairs(checked) do
            for _, child in ipairs(h:Children(GF.headers[key])) do
                if child:IsShown() then
                    local spec = (child._msufVisualFrame or child).MSUFSpec
                    assert(spec.auras.buffIconSize == size, ("%s button at %d members: %s px icons, expected %d"):format(
                        key, count, tostring(spec.auras.buffIconSize), size))
                    checked[key] = checked[key] + 1
                end
            end
        end
        assert(checked.raid == count and checked.priority == 1, "not every raid and Priority button was checked")
        if sameStep then assert(GF.CompileSpec("raid") == base, "a join inside one step compiled the raid settings again") end
        base = GF.CompileSpec("raid")
    end
    auras.dynamicScale = false
    GF.ClearPriorityPins()
    priority.enabled = false
    GF.RefreshAll()
end

-- A raid setting changed outside the raid: the menu preview compiles the raid look for a group of nobody, a font change
-- patches the one the raid left behind. Joining a raid of the same size as before still brings that size's look.
do
    local width, numberSize = raid.width, raid.groupNumberSize
    raid.width, raid.frameScaleMode, raid.scaleAt10, raid.scaleAt25 = 100, "auto", 100, 60
    raid.autoScaleIndicatorsOnResize, raid.groupNumberSize = true, 20
    local function Rejoin(label)
        h:SetRaid(25)
        Settle()
        local checked = 0
        for _, child in ipairs(h:Children(GF.headers.raid)) do
            if child:IsShown() then
                local number = child.MSUFSpec.status.raidGroup.size
                assert(child:GetWidth() == 60 and child:GetHeight() == 24, ("%s: a raid button is %s x %s, expected 60 x 24"):format(
                    label, child:GetWidth(), child:GetHeight()))
                assert(number == 12, ("%s: the group number is %s px, expected 12"):format(label, number))
                checked = checked + 1
            end
        end
        assert(checked == 25, label .. ": not every raid button was checked")
    end
    local function Leave()
        h:SetRoster({ "player" })
        Settle()
    end
    GF.RefreshAll()
    Rejoin("first raid")
    Leave()
    GF.RefreshVisuals("raid", GF.DIRTY_VISUAL)
    assert(GF.GetSampleBaseSpec("raid", 10).width == 100, "the preview fixture did not compile the small raid")
    Rejoin("after the menu preview")
    Leave()
    GF.RefreshVisuals("raid", GF.DIRTY_FONT)
    Rejoin("after a font change")
    raid.width, raid.frameScaleMode, raid.scaleAt25 = width, "off", nil
    raid.autoScaleIndicatorsOnResize, raid.groupNumberSize = false, numberSize
    GF.RefreshAll()
end

-- Priority Frames draw with the settings of the raid block. A raid size step leaves a strip with a size of its own as
-- it is, and so does a switch to a profile with the same raid size: its buttons still have to take the new settings.
do
    local powerHeight, scan, scans = raid.powerHeight, GF.ScanHeader, 0
    GF.ScanHeader = function(key, kind)
        if key == "priority" then scans = scans + 1 end
        return scan(key, kind)
    end
    local function Drawn(frame)
        local visual = frame._msufVisualFrame or frame
        return { ["power bar height"] = visual.powerBar:GetHeight(), ["role icon size"] = visual.roleIcon:GetWidth(),
            ["buff icon size"] = visual.MSUFSpec.auras.buffIconSize, ["bar texture"] = visual.hpBar.statusBarTexture.texture }
    end
    local function Check(label, height)
        local pinned
        for _, child in ipairs(h:Children(GF.headers.priority)) do if child:IsShown() then pinned = child end end
        local strip, button = Drawn(assert(pinned, label .. ": no Priority frame")), Drawn(GF.FrameForUnit("raid2"))
        assert(button["power bar height"] == height, label .. ": the raid button did not take its new power bar height")
        for part, value in pairs(button) do
            assert(strip[part] == value, ("%s: %s %s on the Priority frame, %s on the raid button"):format(
                label, part, tostring(strip[part]), tostring(value)))
        end
        Settle()
        scans = 0
        Settle()
        assert(scans == 0, label .. ": every roster event scans the Priority Frames again")
    end
    tanks.raid2, occupant.player = true, "Me"
    raid.powerHeight, raid.frameScaleMode = 10, "auto"
    raid.autoScaleIndicatorsOnResize, raid.autoScaleAurasOnResize = true, true
    priority.enabled, priority.autoTanks, priority.width, priority.height = true, false, 90, 36
    h:SetRaid(10)
    GF.RefreshAll()
    Settle()
    assert(GF.TogglePriorityUnit("raid2"))
    h:RunDeferred()
    Check("10 members", 10)
    for _, step in ipairs({ { 30, 7 }, { 10, 10 } }) do
        h:SetRaid(step[1])
        Settle()
        Check(step[1] .. " members", step[2])
    end
    priority.width, priority.height = 0, 0
    GF.RefreshAll()
    local profiles, first = h.env.MSUF_GlobalDB.profiles, h.env.MSUF_ActiveProfile
    profiles.Other = h.env.CopyTable(h.env.MSUF_DB)
    local other = profiles.Other.gf_raid
    other.powerHeight, other.barTextureOverride, other.barTexture = 14, true, "Interface\\Buttons\\WHITE8X8"
    for _, step in ipairs({ { "Other", 14 }, { first, 10 } }) do
        assert(h.env.MSUF_SwitchProfile(step[1]))
        h:RunDeferred()
        Check("profile " .. step[1], step[2])
    end
    -- A stored profile is packed when the player leaves it: the settings came back in new tables.
    party, raid, priority = GF.GetConf("party"), GF.GetConf("raid"), GF.GetPriorityConf()
    profiles.Other, tanks.raid2, occupant.player, GF.ScanHeader = nil, nil, nil, scan
    raid.powerHeight, raid.frameScaleMode = powerHeight, "off"
    raid.autoScaleIndicatorsOnResize, raid.autoScaleAurasOnResize = false, false
    GF.ClearPriorityPins()
    priority.enabled = false
    GF.RefreshAll()
end

-- Show Party Frames in Raid: the Party block hands out party1-4 for members whose raid button says raidN. The
-- Priority Frames key has to pin and unpin the same player from either block.
do
    party.enabled, party.showPartyInRaid, party.showPlayer = true, true, true
    priority.enabled, priority.autoTanks = true, false
    local function Press(unit, code, pinned)
        local frame = assert(GF.FrameForUnit(unit), unit .. " has no button")
        hovered[1] = frame._msufSecureShell or frame
        local _, answer = h.env.MSUF_Keybind_TogglePriorityFrame()
        h:RunDeferred()
        local pin = GF.GetPriorityPins()[1]
        assert(answer == code, ("the key answered %s over %s, expected %s"):format(tostring(answer), unit, code))
        assert((pin and pin.name) == pinned, ("the pin after %s is %s"):format(unit, tostring(pin and pin.name)))
        hovered[1] = nil
    end
    h:SetRaid(6, { 5, 6 })
    GF.RefreshAll()
    Settle()
    Press("party1", "ADDED", "Name-raid5")
    Press("raid5", "REMOVED", nil)
    h:SetRaid(6, { 6, 5 })
    Settle()
    Press("party1", "ADDED", "Name-raid6")
    Press("party1", "REMOVED", nil)
    -- Without a mouse focus the key looks for the frame under the cursor.
    local under = GF.FrameForUnit("party2")
    under.IsMouseOver = function() return true end
    assert(GF.GetHoveredPriorityUnit() == "raid5", "the frame under the cursor was not found")
    under.IsMouseOver = nil
    hidden.on = true
    Press("party1", "INVALID_UNIT", nil)
    hidden.on = nil
end

-- An arena team is a raid for the roster and the party for the frames. The team mate pinned outside keeps the Priority
-- frame and the Party look, and the key still finds him, also when "Use Party layout for raids up to 5 players" gives
-- the party buttons raid units.
if flavor == "Mainline" or flavor == "TBC" or flavor == "Mists" then
    local arena, width = false, party.width
    h.env.IsActiveBattlefieldArena = function() return arena end
    party.showPartyInRaid, party.width = false, 70
    occupant.player, occupant.party1, occupant.party2 = "Name-raid1", "Name-raid2", "Name-raid3"
    local function Check(label)
        local shown = {}
        for _, child in ipairs(h:Children(GF.headers.priority)) do
            if GF.headers.priority:IsShown() and child:IsShown() then shown[#shown + 1] = child end
        end
        assert(#shown == 1, ("%s: %d Priority frames for one pinned member"):format(label, #shown))
        local unit = shown[1]:GetAttribute("unit")
        assert(unit == "party1" or unit == "raid2", label .. ": the Priority frame shows " .. tostring(unit))
        assert(shown[1]:GetWidth() == 70, label .. ": the Priority frame does not have the Party width")
        local state = GF.GetPriorityState()
        assert(state.baseKind == "party" and state.partyFramesEnabled ~= state.raidFramesEnabled and state.activeCount == 1,
            label .. ": the menu does not see the Priority frame of the party")
        local button = h:Children(GF.headers.party)[2]
        hovered[1] = button
        for _, code in ipairs({ "REMOVED", "ADDED" }) do
            local _, answer = h.env.MSUF_Keybind_TogglePriorityFrame()
            assert(answer == code, ("%s: the key answered %s over %s, expected %s"):format(label, tostring(answer),
                button:GetAttribute("unit"), code))
        end
        hovered[1] = nil
        h:RunDeferred()
    end
    local function Move(label)
        h:Event("PLAYER_ENTERING_WORLD")
        Settle()
        Check(label)
    end
    h:SetRoster({ "player", "party1", "party2" })
    GF.RefreshAll()
    Settle()
    assert(GF.TogglePriorityUnit("party1"))
    h:RunDeferred()
    Check("party outside")
    for _, smallRaid in ipairs({ false, true }) do
        party.smallRaidAsParty, arena = smallRaid, true
        h:SetRaid(3, { 2, 3 })
        Move(smallRaid and "arena, small raids on the Party layout" or "arena")
        arena = false
        h:SetRoster({ "player", "party1", "party2" })
        Move("party after the arena")
    end
    party.smallRaidAsParty, party.width = false, width
    occupant.player, occupant.party1, occupant.party2 = nil, nil, nil
    GF.ClearPriorityPins()
end

-- A tank is only automatic while the slots reach that far: the key must not promise a frame that is not there.
do
    party.showPartyInRaid = false
    tanks.raid2, tanks.raid5 = true, true
    h:SetRaid(6)
    GF.RefreshAll()
    Settle()
    local function Press(code, selected)
        local _, answer = GF.TogglePriorityUnit("raid5")
        local names = GF.ResolvePrioritySelection()
        assert(answer == code, ("the key answered %s for the second tank, expected %s"):format(answer, code))
        assert(names == selected, ("%s with %s selected"):format(code, tostring(names)))
    end
    local both = "Name-raid2,Name-raid5"
    for _, step in ipairs({ { 1, "FULL", "REMOVED", "Name-raid2" }, { 2, "AUTO_TANK", "REMOVED_AUTO_TANK", both } }) do
        local slots, pressed, unpinned, selected = unpack(step)
        priority.enabled, priority.autoTanks, priority.maxFrames = false, true, slots
        Press(slots == 1 and "FULL" or "ADDED_AUTO_TANK", selected)
        assert(priority.enabled, "the key did not switch Priority Frames on")
        Press(pressed, selected)
        priority.autoTanks = false
        Press("ADDED", "Name-raid5")
        priority.autoTanks = true
        Press(unpinned, selected)
    end
    priority.autoTanks = false
    Press("ADDED", "Name-raid5")
    priority.enabled, priority.autoTanks = false, true
    Press("REMOVED", nil)
    priority.autoTanks, priority.maxFrames = false, 5
    tanks.raid2, tanks.raid5 = nil, nil
end

-- MSUF Edit Mode is open while the group changes: it shows what it shows when it is opened in that group, the real frames
-- of that kind and samples for every other one, and an open popup has the size of the raid layout it writes to.
do
    local public = h.core.PublicGlobals
    local editMode, tiers = public.MSUF_EM2, { tier40Width = 60, tier40Height = 30, tier10Width = 120, tier10Height = 44 }
    for _, name in ipairs({ "HasFocus", "SetNumeric", "SetTextInsets", "SetMaxLetters", "SetCursorPosition", "HighlightText",
        "SetAutoFocus" }) do
        h.widgets.Methods[name] = function() end
    end
    h.env.IsShiftKeyDown = function() return false end
    h.env.IsControlKeyDown, h.env.IsAltKeyDown = h.env.IsShiftKeyDown, h.env.IsShiftKeyDown
    party.enabled, raid.layoutTiersEnabled = true, true
    for key, value in pairs(tiers) do raid[key] = value end
    local function Picture()
        local parts = {}
        for _, kind in ipairs({ "party", "raid" }) do
            local samples, live = 0, 0
            for _, frame in ipairs(GF._previewFrames[kind] or {}) do samples = samples + (frame:IsShown() and 1 or 0) end
            GF.ForEachHeader(kind, function(header)
                for _, child in ipairs(header:IsShown() and h:Children(header) or {}) do live = live + (child:IsShown() and 1 or 0) end
            end)
            local box = editMode.Movers.Get("gf_" .. kind)
            parts[#parts + 1] = ("%s: %d samples, %d real frames, box %g x %g"):format(kind, samples, live, box:GetWidth(), box:GetHeight())
        end
        return table.concat(parts, "; ")
    end
    local function Open()
        assert(editMode.State.Enter("gf_party"), "Edit Mode did not open")
        h:RunDeferred()
        editMode.Movers.SyncAll() -- the samples come over several frames
    end
    h:SetRoster({ "player" })
    Settle()
    Open()
    for _, case in ipairs({ { "joined a party", { "player", "party1", "party2" }, "party: 0 samples, 3 real frames" },
        { "party grew", { "player", "party1", "party2", "party3" }, "party: 0 samples, 4 real frames" },
        { "party became a raid", 10, "raid: 0 samples, 10 real frames" }, { "raid grew", 30, "raid: 0 samples, 30 real frames" },
        { "left the raid", { "player" }, "raid: 40 samples, 0 real frames" },
        { "alone with Show while solo", { "player" }, "party: 0 samples, 1 real frames", "showSolo" },
        { "in a raid with Show Party Frames in Raid", 30, "party: 0 samples, 5 real frames", "showPartyInRaid", { 2, 3, 4, 5 } },
        { "alone in a raid group without the own frame", 30, "party: 4 samples, 0 real frames", "showPartyInRaid", {}, false } }) do
        local label, members, expected, option, peers, ownFrame = unpack(case)
        party.showSolo, party.showPartyInRaid = option == "showSolo", option == "showPartyInRaid"
        party.showPlayer = ownFrame ~= false
        public.MSUF_EM2_ShowGFPopup("raid")
        if type(members) == "number" then h:SetRaid(members, peers) else h:SetRoster(members) end
        Settle()
        local changed, popup = Picture(), nil
        for _, frame in ipairs(h.widgets.frames) do
            if frame.frameName == "MSUF_EM2_GFPopup_raid" then popup = frame end
        end
        local tier = members == 10 and "tier10" or "tier40"
        assert(changed:find(expected, 1, true), ("Edit Mode open, %s: %s"):format(label, changed))
        assert(tonumber(popup.wBox:GetText()) == tiers[tier .. "Width"] and tonumber(popup.hBox:GetText()) == tiers[tier .. "Height"],
            ("Edit Mode open, %s: the raid popup shows %s x %s"):format(label, popup.wBox:GetText(), popup.hBox:GetText()))
        editMode.State.Exit("test")
        h:RunDeferred()
        Open()
        public.MSUF_EM2_ShowGFPopup("raid") -- raid samples come with the popup
        Settle()
        assert(Picture() == changed, ("Edit Mode open, %s:\n  %s\nopened after that:\n  %s"):format(label, changed, Picture()))
    end
    party.showPlayer, party.showPartyInRaid = true, false
    -- Hide in Housing takes the real frames away on a plot and gives them back; Edit Mode swaps its samples with them.
    if h.core.Client.SupportsEvent("HOUSE_PLOT_ENTERED") then
        local housing, onPlot = h.env.C_Housing, false
        h.env.C_Housing = { IsInsideHouseOrPlot = function() return onPlot end }
        party.showSolo, party.hideInHousing = true, true
        h:SetRoster({ "player" })
        GF.RefreshAll()
        Settle()
        for _, step in ipairs({ { true, "HOUSE_PLOT_ENTERED", "party: 5 samples, 0 real frames" },
            { false, "HOUSE_PLOT_EXITED", "party: 0 samples, 1 real frames" } }) do
            onPlot = step[1]
            h:Event(step[2])
            h:RunDeferred()
            assert(Picture():find(step[3], 1, true), ("Edit Mode open, %s: %s"):format(step[2], Picture()))
        end
        party.showSolo, party.hideInHousing, h.env.C_Housing = false, false, housing
        GF.RefreshAll()
        Settle()
    end
    -- Scale mode "By group size": a sample is as large as the frames of the group it shows, whatever group the player is in, and
    -- its block stands at the saved position. Party Frames shown beside a raid take the raid's step, and so do their samples.
    raid.layoutTiersEnabled = false
    local saved = {}
    local scaling = { enabled = true, width = 100, height = 40, spacing = 0, unitsPerColumn = 5, maxColumns = 8, frameScaleMode = "auto",
        scaleAt10 = 100, scaleAt20 = 80, scaleAt25 = 70, scaleOver25 = 60, anchorPoint = "TOPLEFT", point = "TOPLEFT",
        offsetX = 40, offsetY = -60, positionMode = "GRID_BOUNDS_V2" }
    local samples = { { "party", 5, 100, 40 }, { "raid", 40, 60, 24 } }
    if h.core.Client.SupportsGroupKind("mythicraid") then samples[3] = { "mythicraid", 20, 80, 32 } end
    for index, sample in ipairs(samples) do
        local conf = GF.GetConf(sample[1])
        saved[index] = {}
        for key, value in pairs(scaling) do saved[index][key], conf[key] = { conf[key] }, value end
    end
    local oldDynamicScale = party.auras.dynamicScale
    party.auras.dynamicScale = true
    for _, case in ipairs({ { 1 }, { 30 }, { 30, { 2, 3, 4, 5 } } }) do
        local members, peers = unpack(case)
        party.showPartyInRaid = peers ~= nil
        if peers then samples[1] = { "party", 5, 60, 24 } end
        if members > 1 then h:SetRaid(members, peers) else h:SetRoster({ "player" }) end
        GF.RebuildAll()
        Settle()
        for _, sample in ipairs(samples) do
            local kind, count, width, height = unpack(sample)
            if kind ~= "party" then
                public.MSUF_EM2_ShowGFPopup(kind)
                Settle()
            end
            local frame, box = (GF._previewFrames[kind] or {})[1], editMode.Movers.Get("gf_" .. kind)
            assert(frame or kind == "raid" and members > 1 or kind == "party" and peers, "no sample of " .. kind .. " in a group of " .. members)
            local label = ("Edit Mode in a group of %d%s, %s block of %d players: "):format(members,
                peers and " with Party Frames" or "", kind, count)
            if kind == "raid" and members > 1 or kind == "party" and peers then
                assert(not (frame and frame:IsShown()), label .. "samples drawn over the real frames")
                frame = kind == "party" and h:Children(GF.headers.party)[1]
            end
            if frame then
                assert(frame:IsShown() and frame:GetWidth() == width and frame:GetHeight() == height,
                    ("%s%g x %g, not %d x %d"):format(label, frame:GetWidth(), frame:GetHeight(), width, height))
                assert(box:GetWidth() == count / 5 * width and box:GetHeight() == 5 * height,
                    ("%sthe box is %g x %g"):format(label, box:GetWidth(), box:GetHeight()))
                assert(box:GetLeft() == 40 and box:GetTop() == h.env.UIParent:GetHeight() - 60,
                    ("%sthe block stands at %g / %g"):format(label, box:GetLeft(), box:GetTop() - h.env.UIParent:GetHeight()))
            end
        end
    end
    -- The menu's party preview takes the place of the real Party Frames beside the raid: same size, same place, same aura step.
    local real = {}
    for _, button in ipairs(h:Children(GF.headers.party)) do
        assert(button:IsShown() and button.MSUFSpec.auras.rosterStep == 0.70, "the party frames beside the raid miss its aura step")
        real[#real + 1] = { button:GetLeft(), button:GetTop(), button:GetWidth(), button:GetHeight() }
    end
    assert(#real == 5, #real .. " real party frames beside the raid")
    editMode.State.Exit("test")
    h:RunDeferred()
    public.MSUF2_GFPagePreviewActive = true
    GF.ShowPreview("party", 5)
    h:RunDeferred()
    for index, place in ipairs(real) do
        local sample = GF._previewFrames.party[index]
        assert(sample.MSUFSpec.auras.rosterStep == 0.70, "the party sample beside the raid used a five-member aura scale")
        assert(sample:GetLeft() == place[1] and sample:GetTop() == place[2] and sample:GetWidth() == place[3]
            and sample:GetHeight() == place[4], ("party sample %d beside the raid is %g x %g, its frame %g x %g or somewhere else"):format(
                index, sample:GetWidth(), sample:GetHeight(), place[3], place[4]))
    end
    -- Edit Mode opened over that preview brings the retired block back instead of drawing samples in its place.
    GF.UpdateGroupVisibility()
    assert(not GF.headers.party, "the menu preview does not take the place of the real party")
    Open()
    assert(Picture():find("party: 0 samples, 5 real frames", 1, true), "Edit Mode opened over the menu preview: " .. Picture())
    editMode.State.Exit("test")
    h:RunDeferred()
    public.MSUF2_GFPagePreviewActive = nil
    party.auras.dynamicScale = oldDynamicScale
    party.showPartyInRaid = false
    for index, values in ipairs(saved) do
        for key, value in pairs(values) do GF.GetConf(samples[index][1])[key] = value[1] end
    end
    for key in pairs(tiers) do raid[key] = nil end
    -- Combat closes Edit Mode: the live block stands where it stands outside Edit Mode, in the fight and after it.
    local function Place()
        local point, _, _, x, y = GF.anchors.party:GetPoint(1)
        return ("%s %g/%g"):format(point, x, y)
    end
    local place = { showSolo = true, centerSolo = true, offsetX = -400, offsetY = 100 }
    for key, value in pairs(place) do place[key], party[key] = { party[key] }, value end
    h:SetRoster({ "player" })
    GF.RebuildAll()
    Settle()
    assert(Place() == "CENTER 0/0", "the solo block is not centered: " .. Place())
    for _, case in ipairs({ "", " with the preview off", " which hears the pull first" }) do
        Open()
        if case ~= "" then assert(public.MSUF_GF_EM2_ResetPosition("party")) end
        if case == " with the preview off" then public.MSUF_GF_EM2_HidePreview() end
        h:RunDeferred()
        assert(case == "" or Place() ~= "CENTER 0/0", "Edit Mode does not show the saved place")
        if case == " which hears the pull first" then
            for index, frame in ipairs(h.widgets.frames) do
                local handler = frame:GetScript("OnEvent")
                if handler and debug.getinfo(handler, "S").source:find("MSUF_EditMode_State", 1, true) then
                    table.insert(h.widgets.frames, 1, table.remove(h.widgets.frames, index))
                    break
                end
            end
        end
        for fight = 1, 2 do
            h:EnterCombat()
            h:RunDeferred()
            assert(Place() == "CENTER 0/0",
                ("Edit Mode%s closed by combat, fight %d: the solo block stands at %s"):format(case, fight, Place()))
            h:LeaveCombat()
            h:RunDeferred()
            assert(Place() == "CENTER 0/0",
                ("Edit Mode%s closed by combat, after fight %d: the solo block stands at %s"):format(case, fight, Place()))
        end
    end
    party.showSolo, party.centerSolo = false, false
    h:SetRoster({ "player", "party1", "party2" })
    Settle()
    local function Clamp() return tostring(GF.anchors.party._msufGFScreenClampKey):match("^%a+") end
    assert(Clamp() == "footprint", "the party block is not held on the screen")
    Open()
    h:EnterCombat()
    h:RunDeferred()
    h:LeaveCombat()
    h:RunDeferred()
    assert(Clamp() == "footprint", "Edit Mode closed by combat: only the anchor of the party block is held on the screen")
    for key, value in pairs(place) do party[key] = value[1] end
    h:SetRoster({ "player" })
    GF.RebuildAll()
    Settle()
end

-- The mouse rests on party1 while the group changes under it. The MSUF tooltip is text written on hover, so the
-- roster pass has to write it again, and only for the button the mouse is still on.
do
    local tooltips, panel, offers = h.core.Tooltips, nil, 0
    h.widgets.Methods.IsForbidden = function() return false end
    tooltips.SetPanelStyler(function(frame) panel = frame end)
    local showUnit = tooltips.ShowUnit
    tooltips.ShowUnit = function(...)
        offers = offers + 1
        return showUnit(...)
    end
    local general = h.env.MSUF_DB.general
    general.unitTooltipProvider, general.unitTooltipMode = "MSUF", "ALWAYS"
    tooltips.Refresh()
    party.enabled, party.showSolo, party.showPlayer = true, true, true
    local function Party(units, name)
        occupant.party1 = name
        h:SetRoster(units)
        Settle()
    end
    local function Shows(name, count)
        assert(panel:IsShown() == (name ~= nil), name and "the tooltip closed under the mouse" or "the tooltip stayed open")
        if name then
            assert(panel.name:GetText() == name, ("the tooltip says %s over %s"):format(tostring(panel.name:GetText()), name))
        end
        assert(offers == count, ("the tooltip was built %d times, expected %d"):format(offers, count))
    end
    GF.RefreshAll()
    Party({ "player", "party1", "party2" }, "Alice")
    assert(offers == 0, "a roster change without a hover built a tooltip")
    local button = GF.FrameForUnit("party1")
    button.IsMouseOver = function() return true end
    button:GetScript("OnEnter")(button)
    h:RunDeferred()
    Shows("Alice", 1)
    Party({ "player", "party1" }, "Betty")
    assert(GF.FrameForUnit("party1") == button)
    Shows("Betty", 2)
    h:EnterCombat()
    Party({ "player", "party1" }, "Carol")
    Shows("Carol", 3)
    h:LeaveCombat()
    h:RunDeferred()
    Shows("Carol", 4)
    -- The Edit Mode sample is the same panel; a roster change must not fill it.
    panel._msufEditPreviewActive = true
    Settle()
    Shows("Carol", 4)
    panel._msufEditPreviewActive = nil
    Party({ "player" }, nil)
    Shows(nil, 5)
    Party({ "player", "party1" }, "Alice")
    Shows(nil, 5)
    button = GF.FrameForUnit("party1")
    button.IsMouseOver = function() return true end
    button:GetScript("OnEnter")(button)
    h:RunDeferred()
    Shows("Alice", 6)
    button.IsMouseOver = nil
    button:GetScript("OnLeave")(button)
    Party({ "player", "party1" }, "Betty")
    Shows(nil, 6)

    -- The game's own tooltip keeps the unit it was opened for, and a tooltip that waits for its key opens long after
    -- the hover: both have to name the player the button shows by then.
    local tip, alt = tooltips.NativeUnitTooltip or h.env.GameTooltip, false
    function tip:SetOwner(owner) self.owner, self.shown = owner, false end
    function tip:IsOwned(owner) return self.owner == owner end
    function tip:IsShown() return self.shown == true end
    function tip:Show() self.shown = true end
    function tip:SetUnit(unit)
        self.text = h.env.UnitName(unit)
        self:Show()
        return true
    end
    function tip:Hide()
        local was = self.shown
        self.shown = false
        if was then self:GetScript("OnHide")(self) end
    end
    h.env.GameTooltip_SetDefaultAnchor = function(tooltip, owner) tooltip:SetOwner(owner) end
    h.env.IsAltKeyDown = function() return alt end
    local function Alt(down)
        alt = down
        h:Event("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
    end
    local function Reads(name, label)
        local text = panel:IsShown() and panel.name:GetText() or tip.shown and tip.text or nil
        assert(text == name, ("%s: the tooltip says %s, expected %s"):format(label, tostring(text), tostring(name)))
    end
    local function Hover(unit, style, mode)
        general.unitTooltipProvider, general.unitTooltipMode, general.unitTooltipModifier = style, mode, "ALT"
        tooltips.Refresh()
        button = GF.FrameForUnit(unit)
        button.IsMouseOver = function() return true end
        button:GetScript("OnEnter")(button)
        h:RunDeferred()
    end
    local function Leave(label)
        button.IsMouseOver = nil
        button:GetScript("OnLeave")(button)
        local count = offers
        Settle()
        Reads(nil, label .. " after the mouse left")
        assert(offers == count, label .. ": a roster change without a hover built a tooltip")
    end
    -- With separate groups, moving raid2 to another group hands its button to raid3.
    raid.preserveRaidGroups = true
    local function MoveRaid2(group)
        subgroup[2] = group
        Settle()
        assert(button:IsShown() and button:GetAttribute("unit") == "raid3", "the button under the mouse kept its player")
    end
    for _, style in ipairs({ "GAME", "MSUF" }) do
        for _, held in ipairs({ true, false }) do
            local label = style .. (held and " tooltip, key held during the move" or " tooltip, key pressed after the move")
            subgroup[2] = 1
            h:SetRaid(4)
            GF.RefreshAll()
            Settle()
            alt = held
            Hover("raid2", style, "MODIFIER")
            Reads(held and "Name-raid2" or nil, label .. ", before it")
            MoveRaid2(2)
            Reads(held and "Name-raid3" or nil, label)
            Alt(true)
            Reads("Name-raid3", label)
            Alt(false)
            Reads(nil, label .. ", key released")
            Leave(label)
        end
    end
    raid.preserveRaidGroups, subgroup[2] = false, nil
    Party({ "player", "party1", "party2" }, "Alice")
    GF.RefreshAll()
    Hover("party1", "GAME", "ALWAYS")
    Reads("Alice", "GAME tooltip over party1")
    Party({ "player", "party1" }, "Betty")
    Reads("Betty", "GAME tooltip over party1 after Alice left")
    Leave("GAME tooltip over party1")
    -- In combat only while holding a key: the group frame under the mouse follows both combat edges.
    for _, style in ipairs({ "GAME", "MSUF" }) do
        local label = style .. " tooltip with a key only in combat"
        alt = false
        Hover("party1", style, "COMBAT_MODIFIER")
        Reads("Betty", label .. ", before combat")
        h:EnterCombat()
        Reads(nil, label .. ", combat started")
        Party({ "player", "party1" }, "Carol")
        Alt(true)
        Reads("Carol", label .. ", key held")
        Alt(false)
        Reads(nil, label .. ", key released")
        h:LeaveCombat()
        h:RunDeferred()
        Reads("Carol", label .. ", after combat")
        Leave(label)
        Party({ "player", "party1" }, "Betty")
    end
end

assert(#h.violations == 0, h.violations[1])
print("roster changes carry block, icon size, Priority Frames and tooltip along: " .. flavor)
