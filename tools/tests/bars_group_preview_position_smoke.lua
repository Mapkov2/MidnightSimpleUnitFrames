local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Test = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()

local function Run(preserveRaidGroups)
    local h = Harness.New(root, flavor, { nativeLayout = true, beforeBoot = function(world)
        local boot = world.env
        boot.MAX_BOSS_FRAMES, boot.TotemFrame, boot.C_EncodingUtil = 5, false, codec.New()
        boot.UnitPowerMax = function() return 100 end
        boot.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
            { __index = boot.Enum })
    end })
    local mw = Test.Open(root, flavor, { world = h.world, page = "home", clientScriptBindings = true })
    local M, env, core = mw.M, mw.env, mw.core
    local gf, state = core.GF, core.EditModeController.State
    local party, raid = gf.GetConf("party"), gf.GetConf("raid")

    env.UIParent:SetScale(0.8)

    for _, conf in ipairs({ party, raid }) do
        conf.enabled = true
        conf.positionMode, conf.point, conf.relativePoint = "GRID_BOUNDS_V2", "CENTER", "CENTER"
        conf.anchorFrameName, conf.screenPositionMode = nil, nil
        conf.unitsPerColumn, conf.maxColumns, conf.spacing = 5, 8, 4
    end
    party.showSolo, party.centerSolo, party.showPlayer = false, false, true
    party.offsetX, party.offsetY, party.width, party.height, party.growth = -260, -60, 140, 40, "DOWN"
    raid.layoutTiersEnabled, raid.preserveRaidGroups = true, preserveRaidGroups
    raid.tier10Position, raid.tier10X, raid.tier10Y = true, 30, 40
    raid.tier10Width, raid.tier10Height, raid.tier10Growth = 60, 22, "DOWN"
    raid.tier40Position, raid.tier40X, raid.tier40Y = true, 180, -72
    raid.tier40Width, raid.tier40Height, raid.tier40Growth = 92, 36, "UP"
    raid.groupGrowth = "LEFT"

    local function Settle()
        mw:RunTimers()
        M.Theme.StopAllMenuAnimations()
    end

    local function First(kind)
        local frame = assert(gf._previewFrames[kind][1], kind .. " preview missing")
        assert(frame:IsShown(), kind .. " preview is hidden")
        return { frame:GetRect() }
    end
    local function Same(kind, sample, edit)
        for i, field in ipairs({ "X", "Y", "width", "height" }) do
            assert(sample[i] == edit[i], ("%s %s differs: sample=%g Edit Mode=%g"):format(kind, field, sample[i], edit[i]))
        end
    end

    local function SetRoster(raidCount, units)
        if raidCount then h:SetRaid(raidCount, { 2, 3, 4, 5 }) else h:SetRoster(units) end
        h:Event("GROUP_ROSTER_UPDATE")
        gf.UpdateGroupVisibility()
        h:RunDeferred()
    end

    -- No menu page opens on-screen group samples any more (the Bars page set this flag); the core preview API still
    -- draws them when the flag is set, and its first frame must agree with Edit Mode and the live header.
    local sampleOptions = { singleSample = true }
    local function ShowSamples()
        core.PublicGlobals.MSUF2_GFPagePreviewActive = true
        assert(gf.ShowPreview("party", nil, sampleOptions) ~= false and gf.ShowPreview("raid", nil, sampleOptions) ~= false)
        Settle()
    end
    local function HideSamples()
        core.PublicGlobals.MSUF2_GFPagePreviewActive = nil
        gf.HidePreview("party")
        gf.HidePreview("raid")
        gf.UpdateGroupVisibility()
        Settle()
    end

    local function CheckLive(kind, sample)
        if kind == "party" then
            SetRoster(nil, { "player", "party1", "party2", "party3", "party4" })
        else
            SetRoster(40)
        end
        local header = assert(gf.headers[kind], kind .. " runtime header missing")
        local first = assert(header:GetAttribute("child1"), kind .. " runtime frame missing")
        assert(header:IsShown() and first:IsShown(), kind .. " runtime frame hidden")
        Same(kind .. " runtime", sample, { first:GetRect() })
        assert(not gf._previewActive[kind], kind .. " preview covered the live group")
        SetRoster(nil, { "player" })
    end

    local function Check(label, verifyAdaptivePosition)
        ShowSamples()
        assert(#gf._previewFrames.party == 1 and #gf._previewFrames.raid == 1, label .. " built more than one sample")
        local partySample, raidSample = First("party"), First("raid")
        assert(gf.RefreshPreviewLayout("party") and gf.RefreshPreviewLayout("raid"))
        Settle()
        assert(#gf._previewFrames.party == 1 and #gf._previewFrames.raid == 1, label .. " lost cap after refresh")
        Same("party refresh", First("party"), partySample)
        Same("raid refresh", First("raid"), raidSample)
        if verifyAdaptivePosition then
            assert(party.screenPositionHeight == 800 and party.offsetX == -144.6, "the sample rewrote the screen reference")
        end

        assert(state.Enter("gf_party"))
        Settle()
        assert(#gf._previewFrames.party == 5 and #gf._previewFrames.raid == 40, label .. " capped Edit Mode")
        Same(label .. " party", partySample, First("party"))
        Same(label .. " raid", raidSample, First("raid"))
        if verifyAdaptivePosition then
            assert(party.screenPositionHeight == env.UIParent:GetHeight(), "Edit Mode kept the stale height reference")
            local x = First("party")[1]
            local offsetX = party.offsetX
            assert(core.PublicGlobals.MSUF_GF_EM2_NudgePreview("party", 12, 0))
            assert(math.abs(First("party")[1] - x - 12) < 1, "adaptive nudge used the stale profile scale")
            party.offsetX = offsetX
        end
        state.Exit("test")
        assert(not state.IsActive(), "Edit Mode did not exit")
        HideSamples()
        return partySample, raidSample
    end

    local function CheckAttachedParty(label)
        local priority, em = gf.GetPriorityConf(), core.PublicGlobals.MSUF_EM2
        priority.enabled, priority.anchorMode, priority.attachGap = true, "RAID_RIGHT", 8
        assert(state.Enter("gf_party"))
        Settle()
        local group = assert(em.Registry.Get("gf_party").getFrame())
        local strip = assert(em.Registry.Get("gf_priority").getFrame())
        local right = group:GetRight()
        assert(math.abs(strip:GetLeft() - right - 8) < 1, label .. " Priority gap")
        assert(core.PublicGlobals.MSUF_GF_EM2_NudgePreview("party", 12, 0))
        Settle()
        assert(math.abs(group:GetRight() - right - 12) < 1 and math.abs(strip:GetLeft() - group:GetRight() - 8) < 1,
            label .. " Priority lost the moving Party")
        priority.anchorMode, priority.attachGap = "RAID_LEFT", 24
        em.Movers.SyncAll()
        Settle()
        assert(math.abs(group:GetLeft() - strip:GetRight() - 24) < 1, label .. " Priority left gap")
        state.Exit("test")
        priority.enabled, priority.anchorMode, priority.attachGap = false, "RAID_RIGHT", 8
        party.offsetX = -260
    end
    assert(not gf.anchors.party)
    CheckAttachedParty("fresh solo")
    local partySample, raidSample = Check("centered anchors and raid tiers")
    CheckLive("party", partySample)
    assert(gf.anchors.party)
    CheckAttachedParty("retired Party")
    CheckLive("raid", raidSample)
    party.point, party.relativePoint, party.growth = "TOPLEFT", "TOPLEFT", "UP"
    party.centerSolo = true
    local savedSample = Check("saved Party anchor with solo centering")
    CheckLive("party", savedSample)

    party.screenPositionMode, party.screenPositionHeight = "relativeHeight", 800
    party.offsetX, party.offsetY = -144.6, -120.5
    local adaptiveSample = Check("relative-height profile", true)
    CheckLive("party", adaptiveSample)

    -- The size layouts' own offsets follow the screen height with the base ones: in the preview without a write,
    -- then exactly once in the profile. A missing axis keeps following the base, a named anchor changes nothing.
    local TIERS = { "tier10", "tier20", "tier25", "tier40" }
    local height, tier25Position = env.UIParent:GetHeight(), raid.tier25Position
    local function StaleRaid()
        raid.screenPositionMode, raid.screenPositionHeight = "relativeHeight", height * 1.25
        raid.offsetX, raid.offsetY = -500, 100
        for _, tier in ipairs(TIERS) do raid[tier .. "X"], raid[tier .. "Y"] = -500, 100 end
        raid.tier20Y, raid.tier25Position = nil, false
    end
    local function CheckRaid(label, x, y)
        for _, tier in ipairs(TIERS) do
            local seenX, seenY = raid[tier .. "X"], raid[tier .. "Y"]
            assert(math.abs(seenX - x) < .01 and (tier == "tier20" and seenY == nil or math.abs(seenY - y) < .01),
                ("%s: %s is at %s/%s, not %d/%d"):format(label, tier, tostring(seenX), tostring(seenY), x, y))
        end
        assert(math.abs(raid.offsetX - x) < .01 and math.abs(raid.offsetY - y) < .01, label .. ": the base raid position differs")
    end
    StaleRaid()
    for _, tier in ipairs(TIERS) do
        local x, y = gf.ResolvePreviewPositionOffsets("raid", raid, tier .. "X", tier .. "Y", env.UIParent, env.UIParent)
        assert(math.abs(x + 400) < 1 and math.abs(y - 80) < 1, ("preview of %s sits at %g/%g, not -400/80"):format(tier, x, y))
    end
    CheckRaid("after the preview", -500, 100)
    local Adapt = core.UF.Config.AdaptScreenPosition
    Adapt(raid, "SomeAddonFrame")
    CheckRaid("named anchor", -500, 100)
    Adapt(raid)
    CheckRaid("new height", -400, 80)
    Adapt(raid)
    CheckRaid("same height again", -400, 80)
    StaleRaid()
    local _, adaptiveRaid = Check("relative-height raid sizes")
    CheckLive("raid", adaptiveRaid)
    CheckRaid("after Edit Mode and a live raid", -400, 80)
    raid.tier25Position = tier25Position
    -- The preview uses a player binding for portraits. A live health refresh
    -- between the undo and the scheduled sample paint would flash the player's HP.
    assert(state.Enter("gf_raid"))
    h:RunDeferred()
    local last = assert(gf._previewFrames.raid[40])
    assert(last:IsShown() and last.hpBar, "The eighth raid row was never painted")
    local hp = last.hpBar:GetValue()
    assert(hp > 0 and hp < 100)
    assert(M.SyncExternalHistoryState())
    assert(core.PublicGlobals.MSUF_GF_EM2_NudgePreview("raid", 10, 4))
    h:RunDeferred()
    assert(core.EditModeController.Undo.DoUndo())
    h:RunDeferred(nil, function()
        assert(last.hpBar:GetValue() == hp, "Raid sample lost its health during Undo")
    end)
    state.Exit("test")
    if preserveRaidGroups then return end

    -- Free Priority Frames keep their part of the screen like the group next to them: through an export string, in Edit
    -- Mode without a group, and when only the UI scale changes (UIParent is 768 / UI scale units high).
    local ui, priority = env.UIParent, gf.GetPriorityConf()
    local function Screen(units)
        ui:SetSize(units * 16 / 9, units)
        h:Event("UI_SCALE_CHANGED")
        h:RunDeferred()
    end
    local function At(label, frame, x, y)
        local cx, cy = frame:GetCenter()
        local ux, uy = ui:GetCenter()
        local seenX, seenY = (cx - ux) / ui:GetHeight(), (cy - uy) / ui:GetHeight()
        assert(x == nil or math.abs(seenX - x) < .003 and math.abs(seenY - y) < .003,
            ("%s: Priority Frames at %.3f/%.3f of the screen height, not %.3f/%.3f"):format(label, seenX, seenY, x or 0, y or 0))
        return seenX, seenY
    end
    local function Strip()
        SetRoster(5)
        return (assert(gf.headers.priority and gf.anchors.priority, "no Priority Frames"))
    end
    local function Mover()
        SetRoster(nil, { "player" })
        assert(state.Enter("gf_priority"))
        Settle()
        return (assert(core.PublicGlobals.MSUF_EM2.Registry.Get("gf_priority").getFrame(), "no Priority Frames mover"))
    end
    local Nudge = core.PublicGlobals.MSUF_GF_EM2_NudgePreview
    Screen(1200)
    raid.screenPositionMode, raid.screenPositionHeight = nil, nil
    priority.enabled, priority.anchorMode, priority.offsetX, priority.offsetY = true, "FREE", -400, 300
    priority.screenPositionMode, priority.screenPositionHeight = nil, nil
    SetRoster(5)
    assert(gf.TogglePriorityUnit("raid1"))
    At("no reference", Strip(), -400 / 1200, 300 / 1200)
    assert(priority.screenPositionMode == nil, "a strip next to an absolute group became relative")
    local text = assert(core.PublicGlobals.MSUF_ExportSelectionToString("groupframe"))
    Screen(768)
    SetRoster(nil, { "player" })
    assert(core.PublicGlobals.MSUF_ImportFromString(text))
    Settle()
    party, raid, priority = gf.GetConf("party"), gf.GetConf("raid"), gf.GetPriorityConf()
    -- Passed on before the strip was shown on this screen, its offsets still count in the height of the first string.
    text = assert(core.PublicGlobals.MSUF_ExportSelectionToString("groupframe"))
    assert(core.PublicGlobals.MSUF_ImportFromString(text))
    Settle()
    party, raid, priority = gf.GetConf("party"), gf.GetConf("raid"), gf.GetPriorityConf()
    At("import in Edit Mode", Mover(), -400 / 1200, 300 / 1200)
    assert(Nudge("priority", 12, 0))
    Settle()
    At("nudge after the import", Mover(), -400 / 1200 + 12 / 768, 300 / 1200)
    state.Exit("test")
    At("import in the raid", Strip(), -400 / 1200 + 12 / 768, 300 / 1200)

    -- Moved off the party's anchor without a live strip, the attached one may still carry the height of the import.
    SetRoster(nil, { "player", "party1" })
    assert(gf.anchors.party:GetCenter(), "no Party anchor")
    priority.anchorMode, priority.screenPositionHeight = "RAID_RIGHT", 1200
    local x, y = At("attached", Mover())
    x = x + 12 / 768
    assert(Nudge("priority", 12, 0) and priority.anchorMode == "FREE")
    Settle()
    At("detached", Mover(), x, y)
    state.Exit("test")
    At("detached, in the raid", Strip(), x, y)

    -- A strip that has no reference takes over its group's when it is shown.
    priority.screenPositionMode, priority.screenPositionHeight = nil, nil
    assert(raid.screenPositionMode == "relativeHeight")
    At("a strip without a reference", Strip(), x, y)
    Screen(1200)
    At("a new UI scale", gf.anchors.priority, x, y)
    assert(core.PublicGlobals.MSUF_SetCurrentProfileScreenReferenceHeight(1440))
    x, y = x * 1200 / 1440, y * 1200 / 1440
    At("a place measured on another screen", gf.anchors.priority, x, y)

    -- Edit Mode shows it, too: placed there without a group, it stays when the UI scale changes before the next raid.
    priority.screenPositionMode, priority.screenPositionHeight = nil, nil
    assert(party.screenPositionMode == "relativeHeight")
    Mover()
    assert(Nudge("priority", 24, 0))
    Settle()
    x = x + 24 / 1200
    At("placed without a group", Mover(), x, y)
    state.Exit("test")
    Screen(768)
    At("a new UI scale without a group", Mover(), x, y)
    state.Exit("test")
    At("a new UI scale before the raid", Strip(), x, y)

    -- An arrow moves its own axis by exactly its step: the opposite arrow and Undo lead back to the saved place.
    SetRoster(nil, { "player" })
    local em = core.PublicGlobals.MSUF_EM2
    for _, case in ipairs({ { "party", "offsetX", "offsetY" }, { "raid", "tier40X", "tier40Y" }, { "priority", "offsetX", "offsetY" } }) do
        local kind, xKey, yKey = unpack(case)
        local function Saved(label, wantX, wantY)
            local conf = kind == "priority" and gf.GetPriorityConf() or gf.GetConf(kind)
            assert(conf[xKey] == wantX and conf[yKey] == wantY, ("%s frames %s: saved %s/%s, not %s/%s"):format(
                kind, label, tostring(conf[xKey]), tostring(conf[yKey]), wantX, wantY))
        end
        for _, place in ipairs({ { 100, 22 }, { 100.5, 22.5 }, { -281.75, -65.25 } }) do
            local startX, startY = place[1], place[2]
            for _, conf in ipairs({ gf.GetConf("party"), gf.GetConf("raid"), gf.GetPriorityConf() }) do
                conf.screenPositionMode, conf.screenPositionHeight = nil, nil
                conf.anchorPoint, conf.point, conf.relativePoint = "CENTER", "CENTER", nil
            end
            local conf = kind == "priority" and gf.GetPriorityConf() or gf.GetConf(kind)
            conf[xKey], conf[yKey] = startX, startY
            assert(state.Enter("gf_" .. kind))
            Settle()
            assert(M.SyncExternalHistoryState())
            Saved(("at %s/%s before the first arrow"):format(startX, startY), startX, startY)
            local frame = assert(em.Registry.Get("gf_" .. kind).getFrame())
            local left, bottom = frame:GetRect()
            for _, step in ipairs({ { 1, 0 }, { 0, 1 }, { 5, 0 }, { 0, -10 } }) do
                local dx, dy = step[1], step[2]
                local label = ("at %s/%s, arrow %d/%d"):format(startX, startY, dx, dy)
                assert(em.Nudge.By(dx, dy), label .. ": nothing moved")
                Settle()
                Saved(label, startX + dx, startY + dy)
                local newLeft, newBottom = frame:GetRect()
                assert(math.abs(newLeft - left - dx) < .01 and math.abs(newBottom - bottom - dy) < .01,
                    ("%s frames %s: the block moved by %g/%g"):format(kind, label, newLeft - left, newBottom - bottom))
                assert(em.Nudge.By(-dx, -dy))
                Settle()
                Saved(label .. " and back", startX, startY)
            end
            assert(em.Nudge.By(1, 0))
            Settle()
            assert(em.Undo.DoUndo())
            Settle()
            Saved(("at %s/%s after Undo"):format(startX, startY), startX, startY)
            state.Exit("test")
            Settle()
        end
    end
end

Run(true)
Run(false)
print("PASS group sample, Edit Mode and runtime first-frame position on " .. flavor)
