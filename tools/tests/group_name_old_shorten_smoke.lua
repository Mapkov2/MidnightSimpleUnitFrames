-- "Shorten names" switched on before there were name formats cuts group names exactly as "Cut to length" does.
--   lua5.1 tools/tests/group_name_old_shorten_smoke.lua <repoRoot> <flavor>
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local NAMES = { player = "Me", party1 = "Tyrande", party2 = "Ann" }
local GROUPS = { "gf_party", "gf_raid", "gf_mythicraid" }
local h = Harness.New(root, flavor, { beforeBoot = function(w)
    MenuWorld.InstallNativeUnitInputs(w.world)
    w.env.MAX_BOSS_FRAMES = 5
    w.env.UnitName = function(unit) return NAMES[unit], nil end
end })
h:RunTimers()
h.GF.GetConf("party").enabled, h.GF.GetConf("party").showPlayer = true, true
h:SetRoster({ "player", "party1", "party2" })
h:Event("GROUP_ROSTER_UPDATE")
h.GF.RefreshHeaderLayout()
h:RunTimers()
local db, GF, UF = h.env.MSUF_DB, h.GF, h.core.UF
local function Frame(unit)
    for _, header in ipairs(h.headers) do
        for _, frame in ipairs(h:Children(header)) do
            if frame.attributes and frame.attributes.unit == unit and frame.nameText then return frame end
        end
    end
    error("no frame for " .. unit)
end
local function Look(unit)
    local frame = Frame(unit)
    local out = { tostring(frame.nameText:GetText()), tostring(frame.nameText.justifyH) }
    local dots = frame._msufNameDotsFS
    if dots and dots:IsShown() then out[#out + 1] = "loose dots" end
    for i = 1, frame.nameText:GetNumPoints() do
        local point, relative, relativePoint, x, y = frame.nameText:GetPoint(i)
        out[#out + 1] = table.concat({ point, relative == frame.hpBar and "bar" or "other", tostring(relativePoint),
            tostring(x), tostring(y) }, ":")
    end
    return table.concat(out, " ")
end
local function Apply(format, side, dots, anchor)
    db.shortenNames = true
    db.general.nameFormat, db.general.shortenNameMaxChars = format, 6
    db.general.shortenNameClipSide, db.general.shortenNameShowDots = side, dots
    for _, key in ipairs(GROUPS) do
        local conf = db[key]
        conf._msufLegacyNameAnchorToFrame, conf.fontOverride, conf.nameFormat = nil, false, nil
        conf.nameShortenEnabled, conf.nameMaxChars, conf.nameClipSide, conf.nameNoEllipsis = nil, nil, nil, nil
        conf.nameAnchor = anchor
    end
    GF.InvalidateConfCache()
    for _, kind in ipairs({ "party", "raid", "mythicraid" }) do GF.InvalidateCompiledSpecs(kind) end
    UF.Config.Refresh()
    GF.RefreshAll()
    h:RunTimers()
end
for _, anchor in ipairs({ "LEFT", "CENTER", "RIGHT" }) do
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        for _, dots in ipairs({ true, false }) do
            local where = ("%s, name %s, keep %s, dots %s: "):format(flavor, anchor, side, tostring(dots))
            Apply("CUT", side, dots, anchor)
            local long, short = Look("party1"), Look("party2")
            Apply(nil, side, dots, anchor)
            assert(Look("party1") == long, where .. Look("party1") .. " instead of " .. long)
            assert(Look("party2") == short, where .. Look("party2") .. " instead of " .. short)
        end
    end
end
assert(Look("party1"):find("^Tyrand "), flavor .. ": six letters expected, " .. Look("party1"))
-- Profiles from before 6.0 keep their own cut.
for _, key in ipairs(GROUPS) do db[key]._msufLegacyNameAnchorToFrame = true end
GF.InvalidateConfCache()
GF.InvalidateCompiledSpecs("party")
assert(GF.CompileSpec("party").text.nameFormat == nil, flavor .. ": an old profile lost its own cut")
print("PASS " .. flavor .. ": older shortening cuts group names in place")
