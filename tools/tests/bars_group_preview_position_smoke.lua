local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Test = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()

local function Run(preserveRaidGroups)
    local h = Harness.New(root, flavor, { nativeLayout = true, beforeBoot = function(world)
        world.env.MAX_BOSS_FRAMES = 5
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
    party.showSolo, party.centerSolo = false, false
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
            assert(sample[i] == edit[i], ("%s %s differs: Bars=%g Edit Mode=%g"):format(kind, field, sample[i], edit[i]))
        end
    end

    local function SetRoster(raidCount, units)
        if raidCount then h:SetRaid(raidCount, { 2, 3, 4, 5 }) else h:SetRoster(units) end
        h:Event("GROUP_ROSTER_UPDATE")
        gf.UpdateGroupVisibility()
        h:RunDeferred()
    end

    local function CheckLive(kind, sample)
        if kind == "party" then
            SetRoster(nil, { "player", "party1", "party2", "party3", "party4" })
        else
            SetRoster(30)
        end
        local header = assert(gf.headers[kind], kind .. " runtime header missing")
        local first = assert(header:GetAttribute("child1"), kind .. " runtime frame missing")
        assert(header:IsShown() and first:IsShown(), kind .. " runtime frame hidden")
        Same(kind .. " runtime", sample, { first:GetRect() })
        assert(mw:OpenNativePage("opt_bars"))
        Settle()
        assert(header:IsShown() and first:IsShown() and not gf._previewActive[kind], kind .. " Bars covered the live group")
        Same(kind .. " runtime in Bars", sample, { first:GetRect() })
        assert(M.Open("home"))
        Settle()
        SetRoster(nil, { "player" })
    end

    local function Check(label, verifyAdaptivePosition)
        assert(mw:OpenNativePage("opt_bars"))
        Settle()
        assert(#gf._previewFrames.party == 1 and #gf._previewFrames.raid == 1, label .. " built more than one sample")
        local partySample, raidSample = First("party"), First("raid")
        assert(gf.RefreshPreviewLayout("party") and gf.RefreshPreviewLayout("raid"))
        Settle()
        assert(#gf._previewFrames.party == 1 and #gf._previewFrames.raid == 1, label .. " lost cap after refresh")
        Same("party refresh", First("party"), partySample)
        Same("raid refresh", First("raid"), raidSample)
        if verifyAdaptivePosition then
            assert(party.screenPositionHeight == 800 and party.offsetX == -144.6, "Bars rewrote the screen reference")
        end

        assert(state.Enter("gf_party"))
        Settle()
        assert(#gf._previewFrames.party == 5 and #gf._previewFrames.raid == 30, label .. " capped Edit Mode")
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
        assert(M.Open("home"))
        Settle()
        return partySample, raidSample
    end

    local partySample, raidSample = Check("centered anchors and raid tiers")
    CheckLive("party", partySample)
    CheckLive("raid", raidSample)
    party.point, party.relativePoint, party.growth = "TOPLEFT", "TOPLEFT", "UP"
    party.centerSolo = true
    local savedSample = Check("saved Party anchor with solo centering")
    CheckLive("party", savedSample)

    party.screenPositionMode, party.screenPositionHeight = "relativeHeight", 800
    party.offsetX, party.offsetY = -144.6, -120.5
    local adaptiveSample = Check("relative-height profile", true)
    CheckLive("party", adaptiveSample)

    local function CheckLiveBars(kind)
        local header = assert(gf.headers[kind], kind .. " runtime header missing")
        assert(header:IsShown(), kind .. " runtime header hidden before Bars")
        assert(mw:OpenNativePage("opt_bars"))
        Settle()
        assert(header:IsShown() and not gf._previewActive[kind], kind .. " Bars replaced a visible runtime header")
        assert(M.Open("home"))
        Settle()
    end

    raid.showSolo = true
    SetRoster(nil, { "player" })
    CheckLiveBars("raid")
    raid.showSolo = false
    party.showPartyInRaid = true
    SetRoster(30)
    CheckLiveBars("party")
    if core.Client.SupportsGroupKind("mythicraid") then
        gf.GetConf("mythicraid").enabled = true
        env.GetRaidDifficultyID = function() return 16 end
        SetRoster(20)
        assert(gf.headers.raid and gf.headers.raid._msufGFKind == "mythicraid", "Mythic layout did not start")
        CheckLiveBars("raid")
    end
end

Run(true)
Run(false)
print("PASS Bars sample, Edit Mode and runtime first-frame position on " .. flavor)
