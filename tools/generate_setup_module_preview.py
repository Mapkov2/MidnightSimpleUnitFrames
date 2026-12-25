"""Rebuild or check the cold Options-only geometry samples against the Suite installer."""
import argparse
import base64
import math
import os
from pathlib import Path
import shutil
import subprocess
import zlib

import cbor2

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_SetupModuleData.lua"

# UIParent dimensions, in UI units. Include the usual fractional 768-high HUD,
# 16:10, ultrawide and compact screens. Unlisted dimensions use local anchors.
VIEWS = [
    (1024, 768), (1085, 720), (1152, 720), (1200, 800), (1228.8, 768),
    (1280, 720), (1280, 800), (1280, 960), (1280, 1024), (1365, 768),
    (4096 / 3, 768), (1366, 768), (1440, 810), (1440, 900), (1536, 864),
    (1600, 900), (1600, 1000), (1680, 1050), (5120 / 3, 960), (1720, 720),
    (1920, 800), (1920, 1080), (1920, 1200), (2048, 1152), (6400 / 3, 1200),
    (2304, 1296), (2560, 1080), (2560, 1440), (2560, 1600), (3440, 1440),
    (3840, 1600), (3840, 2160), (5120, 1440),
]

# The live API supplies the preset key, but only the Suite owns the layout
# fitters. Sample those fitters offline without loading any runtime module.
ORACLE = r"""
local root = arg[1]
local codec = dofile("tools/tests/encoding_util_emulator.lua").New()
local harness = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local sizes = {SIZES}
local hints = {player=true, target=true, focus=true, pet=true, targettarget=true,
    resource=true, playerPower=true, playerCast=true, targetCast=true, focusCast=true,
    party=true, party1=true, raid=true, playerDefensives=true, boss=true, mainSwing=true, offSwing=true, combatTime=true}
-- Keep a display-only subset. Never serialize whole module settings or bindings.
local fieldsByModule = {
    damageMeter="bgColor bgAlpha barHeight barSpacing barAlpha barColor classColors rank showNames showValues showTitle headerVisible headerOutside headerColor headerAlpha headerHeight leftSize rightSize headerFontSize",
    actionbars="buttonShape iconZoom", minimap="shape styleTexture styleAlpha infoClock",
    objectives="backgroundColor backgroundOpacity campaignColor entrySize",
    chat="panelColor panelAlpha fontSize", xpBar="customPanel xpTextSize",
    playerAuras="iconZoom", cooldownManager="globalZoom ess_zoom uti_zoom def_zoom ext_zoom",
}
local frameArt = "portraitWidth portraitHeight portraitSizeOverride portraitOffsetX portraitOffsetY "
    .. "texLayerWidth texLayerHeight texLayerOffsetX texLayerOffsetY "
    .. "texLayer2Width texLayer2Height texLayer3Width texLayer3Height "
    .. "powerBarHeight detachedPowerBarWidth detachedPowerBarHeight detachedPowerBarOffsetX detachedPowerBarOffsetY"
local function style(item, fitted)
    local c, values = item.config or {}, {}
    if item.module == "frames" and fitted[item.key] then
        local row = fitted[item.key]
        for name in frameArt:gmatch("%S+") do
            if type(row[name]) == "number" then values[name] = row[name] end
        end
    end
    local function take(name) values[name] = c[name] end
    for name in (fieldsByModule[item.module] or ""):gmatch("%S+") do take(name) end
    if item.module == "actionbars" then
        take(item.key.."RoundButtons")
        take(item.key.."Keybind")
    end
    if item.kind == "meter" then take(item.key.."Type") end
    if item.module == "dataTexts" then
        local prefix = "bar"..item.key:sub(5)
        for _, name in ipairs({"BackgroundEnabled","BackgroundColor","BackgroundOpacity","FontSize"}) do take(prefix..name) end
        for i=1,12 do
            take(prefix.."Slot"..i)
            take(prefix.."Slot"..i.."Hidden")
        end
    end
    if item.kind == "icons" then
        take("borderSize")
        take("borderColor")
    end
    return values
end
local function include(item)
    return item.module ~= "frames" or hints[item.key] or item.key:match("^boss%d") and not item.key:match("buff$")
end
local function decode(text)
    assert(text:sub(1,6) == "MSUF3:")
    return codec.DeserializeCBOR(codec.DecompressString(codec.DecodeBase64(text:sub(7)), 0))
end
local function anchor(a,b)
    -- Probe independent width/height changes. Quantize to left/center/right
    -- (or top/center/bottom) so rounding in a fitter cannot amplify a shift.
    return math.max(0, math.min(2, math.floor((b-a)/2 + .5)))
end
local function project(S, profile, frames, key, w, h)
    local function layout(n)
        return S.InstallerPreviewModel.Build(profile, frames, key, nil, {width=w, height=h, raid=n})
    end
    local scene, fitted, configs = layout(nil)
    -- Preserve the installer's initial composition. Alternate group sizes
    -- are user choices, never evidence that a preset starts in a raid.
    if scene.raid then
        local party = layout(5).party
        if party then scene[#scene+1], scene.party = party, party end
    end
    return scene, fitted, configs
end
local function emit(S, profile, frames, key, w, h)
    local scene, fitted, configs = project(S, profile, frames, key, w, h)
    if verify then return verify(S, key, scene, style, include, fitted, configs) end
    local right = project(S, profile, frames, key, w+4, h)
    local down = project(S, profile, frames, key, w, h+4)
    print("view", key, S.Client.isForever and 2 or 1, w, h, scene.externalFrames and 1 or 0)
    for _, item in ipairs(scene) do
        if include(item) then
            for name,value in pairs(style(item, fitted)) do
                print("style",item.key,name,type(value),value)
            end
            local x = anchor(item.x, (right[item.key] or item).x)
            local y = anchor(item.y, (down[item.key] or item).y)
            print("rect", item.key, item.module, item.kind, item.label, x, y,
                item.x - w*x/2, item.y - h*y/2, item.width, item.height,
                item.count, item.columns, item.rows, item.iconWidth, item.iconHeight,
                item.gap, item.cellWidth, item.cellHeight, item.artwork, item.compassArt, item.fillColor)
        end
    end
end
for _, forever in ipairs({false, true}) do
    local S = harness.Setup({root=root, forever=forever})
    MSUF_TryDecodeCompactString = decode
    for _, entry in ipairs(S.InstallerProfiles.Layouts) do
        local key = entry[1]
        local raw = assert(S.ProfileIO.PrepareProfile(S.Presets.Layout(key, "Module"), false))
        local profile = S.Presets.SetupProfile(raw, key)
        local frames = assert(S.HostBridge.FactoryFramePreview(key))
        for _, size in ipairs(sizes) do emit(S, profile, frames, key, size[1], size[2]) end
    end
    assert(#harness.reported == 0 and #harness.appliedScales == 0 and S.RootDB.installation.status == "pending")
    for name in pairs(harness.loaded) do assert(name == "MSUF_Suite_Presets", name) end
end
"""

# Independent round trip through the real Core load graph, codec and layout
# selector. Compare the drawn list against Suite's original rows, before any
# anchor quantization, projection or serialization.
VERIFY = r"""
local World = dofile("tools/tests/menu_core_world.lua")
local Codec = dofile("tools/tests/encoding_util_emulator.lua")
local function reader(flavor)
    local world = World.Open(".", flavor, {page="home", beforeCore=function(w)
        World.InstallNativeUnitInputs(w)
        w.env.C_EncodingUtil = Codec.New()
        w.env.Enum = setmetatable({CompressionMethod=Codec.CompressionMethod,
            CompressionLevel=Codec.CompressionLevel}, {__index=w.env.Enum})
    end})
    local read = assert(world.M.SetupModulePreview)
    assert(not read("blizzard", 1920, 1080), "projected a Suite without PreviewSetup")
    world.core.SuiteLink.CanPreviewSetup = function() return true end
    assert(not read("unknown", 1920, 1080) and not read("blizzard", 0, 768))
    world.core.Util.InCombat("PLAYER_REGEN_DISABLED")
    assert(not read("blizzard", 1920, 1080), "decoded layout in combat")
    world.core.Util.InCombat("PLAYER_REGEN_ENABLED")
    return read
end
local readers = { reader("Mainline"), reader("Forever") }
for _, flavor in ipairs({"Vanilla", "TBC", "Mists"}) do
    assert(not reader(flavor)("blizzard", 1365, 768), flavor)
end
local fields = {"key","module","kind","label","x","y","width","height","count","columns","rows",
    "iconWidth","iconHeight","gap","cellWidth","cellHeight","artwork","compassArt","fillColor"}
local checked, modules, anchorCount = 0, 0, 0
-- Cross-check full rows, not just the owning frame or the first two
-- examples. These assertions run for each projection on both clients.
local function verifyFit(S, key, scene, frames, configs)
    local function clear(x, y, w, h, r, name)
        assert(x >= -1 and y >= -1 and x+w <= scene.width+1 and y+h <= scene.height+1, key .. " clipped " .. name)
        assert(not r or x+w <= r.x+.01 or x >= r.x+r.width-.01 or y+h <= r.y+.01 or y >= r.y+r.height-.01,
            key .. " " .. name .. " overlaps " .. (r and r.key or ""))
    end
    local c = configs.groupBloodlust
    if c and c.enabled then
        local k = c.scale / 100
        assert(c.point == 1, key .. " group indicator anchor")
        for _, r in ipairs(scene) do clear(c.x*k, -c.y*k, c.width*k, c.height*k, r, "groupBloodlust") end
    end
    c = configs.targetDistance
    if not S.Client.isForever and c and c.enabled and c.attachTarget and scene.target then
        local t, k = scene.target, c.scale / 100
        local x, y = t.x + (t.width - c.width*k)/2 + c.attachX*k, t.y + t.height - c.attachY*k
        for _, r in ipairs(scene) do clear(x, y, c.width*k, (c.fontSize+8)*k, r, "targetDistance") end
    end
    local meter = configs.damageMeter
    if scene.w2 and meter then
        assert(meter.w1Type ~= meter.w2Type or meter.w1Session ~= meter.w2Session, key .. " duplicate meters")
    end
    local units = frames.auras3.perUnit
    local function pair(unit, r)
        local lane = assert(units[unit], key .. " missing " .. unit .. " layout")
        local row, shared = lane.layout, lane.layoutShared
        assert(lane.overrideLayout and lane.overrideSharedLayout, key .. " inherited " .. unit .. " rows")
        local function bounds(kind, count)
            local size = row[kind .. "GroupIconSize"]
            local width = size*count + row[kind .. "Spacing"]*(count-1)
            local x = r.x + row[kind .. "GroupOffsetX"]
            if row[kind .. "Anchor"] == "TOPRIGHT" then x = x + r.width - width end
            return {key=unit .. kind, x=x, y=r.y - row[kind .. "GroupOffsetY"], width=width, height=size}
        end
        local b = bounds("buff", shared.maxBuffs)
        local d = bounds("debuff", shared.maxDebuffs)
        clear(b.x,b.y,b.width,b.height,d,b.key)
        for _, bar in ipairs({b,d}) do
            clear(bar.x,bar.y,bar.width,bar.height,r,bar.key)
            clear(bar.x,bar.y,bar.width,bar.height,scene.focus,bar.key)
            if unit:match("^boss") then
                if key == "blizzard" then
                    assert(bar.x+bar.width < r.x, "boss auras cover name or portrait")
                else
                    assert(bar.x >= r.x and bar.x+bar.width <= r.x+r.width, key .. " aura outside boss column")
                end
                for i=1,5 do
                    clear(bar.x,bar.y,bar.width,bar.height,scene["boss"..i.."Cast"],bar.key)
                end
            end
        end
    end
    if scene.pet then pair("pet", scene.pet) end
    if key == "wayfarer" then pair("player", scene.player) end
    if key == "centered" then
        local row = units.player.layout
        for _, name in ipairs({"buff", "debuff"}) do
            local y = scene.player.y - row[name .. "GroupOffsetY"]
            local size = row[name .. "GroupIconSize"]
            assert(y >= scene.playerCast.y + scene.playerCast.height + 1 and y + size <= scene.resource.y - 1,
                "player aura must fit between cast and resource")
        end
    end
    if key == "deck" or key == "centered" or key == "glow" or key == "cinematic" or key == "nexus" or key == "yulu" then
        local g = frames.general
        assert(g.castbarTargetIconOffsetY == 0 and g.castbarTargetIconSize <= scene.targetCast.height,
            key .. " target spell icon outside cast " .. tostring(g.castbarTargetIconSize) .. "/" .. scene.targetCast.height .. " y=" .. tostring(g.castbarTargetIconOffsetY))
    end
    if key == "blizzard" then
        pair("target", scene.target)
        -- A second line here occupies the next boss name or the target aura lane.
        assert(frames.general.bossCastSpellNamePosition == "LEFT", "boss cast label outside its row")
        assert(frames.general.castbarTargetSpellNamePosition == "LEFT", "target cast label in aura lane")
        assert(meter.w1Height >= 50 and meter.w2Height >= 50, "meter shorter than the settings minimum")
        local t, frame = scene.target, frames.target
        local size = frame.portraitSizeOverride
        local x = t.x + t.width + frame.portraitOffsetX
        local y = t.y + (t.height - size)/2 - frame.portraitOffsetY
        for _, name in ipairs({"w1","w2","quests"}) do
            clear(x-8, y-8, size+16, size+16, scene[name], "target portrait border")
        end
    end
    if key == "blizzard" or key == "yulu" then
        for i=1,5 do pair("boss"..i, i == 1 and scene.boss or scene["boss"..i]) end
    end
end
local function verify(S, key, scene, style, include, fitted, configs)
    verifyFit(S, key, scene, fitted, configs)
    local read = readers[S.Client.isForever and 2 or 1]
    local view = assert(read(key, scene.width, scene.height), key)
    assert(math.abs(view.referenceWidth-scene.width)<.00001 and math.abs(view.referenceHeight-scene.height)<.00001)
    assert(view.externalFrames == (scene.externalFrames == true))
    local n = 0
    for _, original in ipairs(scene) do
        local item = view[original.key]
        assert(not include(original) or item, key .. " missing anchor " .. original.key)
        if item then
            for name,value in pairs(style(original, fitted)) do
                assert(item.config and item.config[name]==value, key .. "." .. original.key .. "." .. name)
            end
        end
        if original.module ~= "frames" then
            n, modules = n+1, modules+1
            assert(view[n] and view[n] == item, key .. " missing " .. original.key)
        elseif item then anchorCount = anchorCount+1 end
        if item then
            for _, field in ipairs(fields) do
                local a, b = item[field], original[field]
                if a ~= b and not (type(a) == "number" and type(b) == "number" and math.abs(a-b) < .00001) then
                    error(key .. "." .. item.key .. "." .. field .. ": " .. tostring(a) .. " vs " .. tostring(b))
                end
            end
        end
    end
    assert(n == #view and n > 0 and view.player and view.target, key)
    checked = checked+1
end
"""

SUMMARY = r"""
for _, read in ipairs(readers) do
    local a = assert(read("blizzard", 1791.25, 1031.5))
    local x = a.minimap.x
    a.minimap.x = -12345
    local b = assert(read("blizzard", 1791.25, 1031.5))
    assert(b.minimap.x == x and b.width == 1791.25 and b.height == 1031.5, "samples are shared")
end
print(checked .. " projections, " .. modules .. " module rectangles and " .. anchorCount .. " anchors match Suite")
"""

HEADER = """-- Generated by tools/generate_setup_module_preview.py from the Suite installer.
-- Private samples contain geometry and display hints only. Setup owns their lifetime.
local _, MSUF = ...
local M = MSUF.MSUF2
local layouts = MSUF.Client.IsRetail and {
"""

READER = """
}

local function Nearest(views, width, height)
    local best, distance
    for _, view in ipairs(views) do
        local x, y = (width - view[1]) / width, (height - view[2]) / height
        local score = x*x + y*y
        if not distance or score < distance then best, distance = view, score end
    end
    return best
end

-- Only the requested preset is decoded. No profiles, module code, frames or
-- timer callbacks survive through this reader. Named Core rectangles are
-- anchor references. Only Suite surfaces belong in the paint list.
function M.SetupModulePreview(key, width, height)
    local compact = layouts and layouts[key]
    if not compact or not MSUF.SuiteLink.CanPreviewSetup()
        or MSUF.Util.InCombat() or width <= 0 or height <= 0 then return end
    local catalog = MSUF.PublicGlobals.MSUF_TryDecodeCompactString(compact)
    if not catalog then return end
    local view = Nearest(catalog[MSUF.Client.IsForever and 2 or 1], width, height)
    local styles = catalog[4]
    local scene = { width = width, height = height, referenceWidth = view[1],
        referenceHeight = view[2], externalFrames = view[3] }
    for _, index in ipairs(view[4]) do
        local r = catalog[3][index]
        local item = { key = r[1], config = styles[r[22]], module = r[2], kind = r[3], label = r[4],
            x = r[7] + width * r[5] / 2, y = r[8] + height * r[6] / 2,
            width = r[9], height = r[10], count = r[11] or nil, columns = r[12] or nil,
            rows = r[13] or nil, iconWidth = r[14] or nil, iconHeight = r[15] or nil,
            gap = r[16] or nil, cellWidth = r[17] or nil, cellHeight = r[18] or nil,
            artwork = r[19] or nil, compassArt = r[20] or nil, fillColor = r[21] or nil }
        scene[item.key] = item
        if item.module ~= "frames" then scene[#scene + 1] = item end
    end
    return scene
end
"""


def lua_run(lua, script, *args):
    return subprocess.run([lua, "-", *args], cwd=ROOT, input=script, text=True, encoding="utf-8",
                          stdout=subprocess.PIPE, check=True).stdout


def number(text):
    value = round(float(text), 6)
    if not math.isfinite(value):
        raise ValueError(text)
    return int(value) if value.is_integer() else value


def sample(output):
    result = {}
    for line in output.splitlines():
        tag, *fields = line.split("\t")
        if tag == "view":
            key, client, w, h, external = fields
            clients = result.setdefault(key, [[], [], {}])
            views, styles = clients[int(client) - 1], clients[2]
            config = {}
            rects = []
            views.append([number(w), number(h), external == "1", rects])
        elif tag == "style":
            item, name, kind, value = fields
            if kind == "boolean":
                value = value == "true"
            elif kind == "number":
                value = number(value)
            elif kind == "string":
                value = value.encode()
            else:
                raise ValueError(line)
            config[name.encode()] = value
        elif tag == "rect" and len(fields) == 21:
            row = [False if value == "nil" else number(value) if 4 <= i < 18 else value.encode()
                   for i, value in enumerate(fields)]
            if config:
                row.append(styles.setdefault(tuple(sorted(config.items())), len(styles) + 1))
                config = {}
            while row[-1] is False:
                row.pop()
            rects.append(tuple(row))
        else:
            raise ValueError(line)
    if not result or any(len(views) != len(VIEWS) for clients in result.values() for views in clients[:2]):
        raise ValueError("Incomplete Suite setup samples")
    return result


def compact(clients):
    rows = {}
    packed = []
    for views in clients[:2]:
        packed.append([[w, h, external, [rows.setdefault(row, len(rows) + 1) for row in rects]]
                       for w, h, external, rects in views])
    packed.append(list(rows))
    packed.append([dict(style) for style in clients[2]])
    payload = zlib.compress(cbor2.dumps(packed), level=9, wbits=-15)
    return "MSUF3:" + base64.b64encode(payload).decode("ascii")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--suite", type=Path, default=ROOT.parent / "MSUF-Suite")
    parser.add_argument("--lua", default=os.environ.get("MSUF_LUA51") or shutil.which("lua"))
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--write", action="store_true")
    mode.add_argument("--verify", action="store_true", help="Compare the Core reader with the real Suite scenes")
    args = parser.parse_args()
    sizes = ",".join("{%s,%s}" % pair for pair in VIEWS)
    oracle = ORACLE.replace("SIZES", sizes)
    suite = str(args.suite.resolve())
    if args.verify:
        print(lua_run(args.lua, VERIFY + oracle + SUMMARY, suite), end="")
        return
    samples = sample(lua_run(args.lua, oracle, suite))
    entries = []
    for key, clients in samples.items():
        payload = compact(clients)
        entries.append(f'    ["{key}"] = [[')
        entries.extend(payload[i:i+144] for i in range(0, len(payload), 144))
        entries.append("    ]],")
    source = HEADER + "\n".join(entries) + READER
    if args.write:
        DEST.write_bytes(source.replace("\n", "\r\n").encode())
    elif not DEST.exists() or source != DEST.read_text(encoding="utf-8"):
        raise SystemExit(f"Run {Path(__file__).name} --write to refresh {DEST.name}")
    print(f"{len(samples)} Suite presets, 2 clients, {len(VIEWS)} reference sizes, {len(source)} bytes")


if __name__ == "__main__":
    main()
