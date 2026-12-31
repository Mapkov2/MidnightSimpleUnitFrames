-- Geometry hot paths, all five anchor modes and both axes/reverse directions.
-- <root> [pre-split Prediction.lua]: optional baseline is measurement-only.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local base = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/"
local function Read(path)
    local f = assert(io.open(path, "rb"))
    local source = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return source
end
local anchor = { LEFT = 1, RIGHT = 2, FOLLOW_HP = 3, FOLLOW_HP_OVERFLOW = 4, REVERSE_FROM_MAX = 5 }
local natives = 0
local methods = {}
for _, name in ipairs({ "ClearAllPoints", "SetPoint", "SetAllPoints", "SetClipsChildren", "EnableMouse" }) do
    methods[name] = function() natives = natives + 1 end
end
for _, entry in ipairs({ { "Parent", "parent" }, { "FrameLevel", "level" }, { "FrameStrata", "strata" },
    { "Width", "width" }, { "Height", "height" }, { "ReverseFill", "reverse" }, { "Orientation", "orientation" } }) do
    local field = entry[2]
    methods["Get" .. entry[1]] = function(self) natives = natives + 1; return self[field] end
    methods["Set" .. entry[1]] = function(self, value) natives = natives + 1; self[field] = value end
end
methods.GetStatusBarTexture = function(self) natives = natives + 1; return self.texture end
methods.HookScript = function(self, _, callback) natives = natives + 1; self.sizeChanged = callback end
local mt = { __index = methods }
local function Widget(_, _, parent)
    return setmetatable({ parent = parent, width = 200, height = 30, strata = "MEDIUM", level = 5, texture = {} }, mt)
end
local ns = { UFModuleFactories = {}, UF = { Shared = { ABSORB_ANCHOR = anchor } } }
local env = setmetatable({ CreateFrame = Widget, issecretvalue = function() return false end }, { __index = _G })
local layout, path
local names = { "LayoutBarIfNeeded", "LayoutHealAbsorbBar", "EnsureHpGeometryHook", "NormalizeAnchorMode", "ReverseForMode" }
if arg[2] then
    path = arg[2]
    local source = Read(path)
    local first = assert(source:find("local function NormalizeAnchorMode(", 1, true))
    local last = assert(source:find("local function HideBar(", first, true))
    local a = assert(source:find("-- SetParent resets a frame's strata", 1, true))
    local b = assert(source:find("local function MixedFollowNeedsClamp(", a, true))
    local exports = {}
    for _, name in ipairs(names) do exports[#exports + 1] = name .. "=" .. name end
    local header = "local ABSORB_ANCHOR, PixelLayoutRegion = ...\n"
        .. "local FOLLOW_HP,FOLLOW_HP_OVERFLOW=ABSORB_ANCHOR.FOLLOW_HP,ABSORB_ANCHOR.FOLLOW_HP_OVERFLOW\n"
        .. "local CreateFrame,issecretvalue,tonumber=CreateFrame,issecretvalue,tonumber\n"
    local chunk = assert(loadstring(header .. source:sub(first, last - 1) .. source:sub(a, b - 1)
        .. "\nreturn {" .. table.concat(exports, ",") .. "}", "@" .. path))
    setfenv(chunk, env)
    layout = chunk(anchor, function(f) return f end)
else
    path = base .. "MSUF_UF_Prediction_Layout.lua"
    local chunk = assert(loadfile(path))
    setfenv(chunk, env)
    chunk("test", ns)
    layout = ns.UFModuleFactories.PredictionLayout(function(f) return f end)
end
local items = {}
for mode = 1, 5 do
    for _, vertical in ipairs({ false, true }) do
        for _, reverse in ipairs({ false, true }) do
            local frame = Widget()
            frame.hpBar = Widget()
            frame._msufPredictionVertical, frame._msufPredictionHpReverse = vertical, reverse
            frame._msufPredictionFrameWidth = 200
            local bar, healAbsorb, follow = Widget(), Widget(), Widget()
            items[#items + 1] = { frame, bar, healAbsorb, follow, mode, layout.ReverseForMode(mode, reverse) }
            if not arg[2] then
                frame.absorbBar, frame.healAbsorbBar = bar, healAbsorb
                frame._msufPredictionHealAbsorbMode = mode
                layout.PreparePredictionClip(frame, mode, mode, true)
            end
            layout.EnsureHpGeometryHook(frame.hpBar)
        end
    end
end
-- Only the fill endpoint comes from a visible following heal.
if not arg[2] then
    local frame, hp, heal, shield = Widget(), Widget(), Widget(), Widget()
    frame.hpBar, frame.incomingHealBar, frame.absorbBar = hp, heal, shield
    layout.EnsureHpGeometryHook(hp)
    heal._msufShown, shield._msufShown = true, true
    local points, first, target, edge, dx, dy
    function shield:ClearAllPoints() natives, points = natives + 1, 0 end
    function shield:SetPoint(point, ref, relative, x, y)
        points = points + 1
        first, target, edge, dx, dy = point, ref, relative, x, y
    end
    for _, mode in ipairs({ anchor.FOLLOW_HP, anchor.FOLLOW_HP_OVERFLOW }) do
        for _, vertical in ipairs({ false, true }) do
            for _, reverse in ipairs({ false, true }) do
                frame._msufPredictionVertical, frame._msufPredictionHpReverse = vertical, reverse
                local cross = vertical and "width" or "height"
                local start = vertical and (reverse and "TOP" or "BOTTOM") or (reverse and "RIGHT" or "LEFT")
                local finish = vertical and (reverse and "BOTTOM" or "TOP") or (reverse and "LEFT" or "RIGHT")
                local function check(follow, height, offset, expected, shift)
                    layout.LayoutBarIfNeeded(frame, shield, 2, mode, reverse, follow, height, offset, true)
                    assert(target == (follow or hp).texture and points == (expected and 1 or 2), "shield span")
                    if expected then
                        assert(shield[cross] == expected and first == start and edge == finish, "shield endpoint")
                    end
                    assert(dx == (vertical and shift or 0) and dy == (vertical and 0 or shift), "shield center")
                    local before = natives
                    layout.LayoutBarIfNeeded(frame, shield, 2, mode, reverse, follow, height, offset, true)
                    assert(natives == before, "unchanged shield layout touched widgets")
                end
                layout.LayoutBar(frame, heal, 1, mode, reverse, nil, 4, 6)
                check(nil, 0, 0, nil, 0)
                check(heal, 0, 0, hp[cross], -6)
                local function resize(size, writes)
                    hp[cross] = size
                    local before = natives
                    hp.sizeChanged(hp, hp.width, hp.height)
                    if writes == 1 then
                        assert(shield[cross] == size and points == 1 and target == heal.texture, "stale shield on HP resize")
                        assert(first == start and edge == finish, "resize changed endpoint")
                    end
                    assert(natives == before + writes, "unexpected resize work")
                end
                local size = hp[cross]
                -- Full and fixed thickness can match on re-enable, then diverge on resize.
                local cached = natives
                check(heal, size, 0, size, -6)
                assert(natives == cached, "fixed sizing changed identical geometry")
                resize(size + 5, 0)
                assert(shield[cross] == size, "fixed shield grew after re-enable")
                resize(size, 0)
                check(heal, size, 0, size, -6)
                cached = natives
                check(heal, 0, 0, size, -6)
                assert(natives == cached, "full sizing changed identical geometry")
                resize(size + 5, 1)
                resize(size + 5, 0)
                resize(size, 1)
                resize(0, 0)
                layout.LayoutBar(frame, shield, 2, mode, reverse, heal, 0, 0)
                resize(size + 3, 1)
                local before = natives
                check(heal, 0, 0, hp[cross], -6)
                assert(natives == before, "resize left stale geometry")
                shield._msufShown = false
                resize(size, 0)
                shield._msufShown = true
                check(heal, 0, 0, size, -6)
                frame.hpBar = Widget()
                resize(size + 1, 0)
                frame.hpBar = hp
                heal._msufShown = false
                resize(size + 2, 0)
                heal._msufShown = true
                resize(size + 3, 1)
                -- Apply can switch to a fixed thickness equal to the current full size.
                layout.LayoutBar(frame, shield, 2, mode, reverse, heal, size + 3, 0)
                resize(size, 0)
                check(heal, 7, -2, 7, -8)
                resize(size + 1, 0)
                assert(shield[cross] == 7, "fixed thickness followed HP size")
                layout.LayoutBar(frame, heal, 1, mode, reverse, nil, 4, -3)
                check(heal, 7, -2, 7, 1)
                layout.LayoutBar(frame, heal, 1, mode, reverse, nil, 0, -3)
                check(heal, 0, -2, nil, 1)
                resize(size + 2, 0)
                layout.LayoutBar(frame, heal, 1, mode, reverse, nil, 4, -3)
                check(heal, 0, -2, hp[cross], 1)
                check(nil, 0, -2, nil, -2)
                resize(size, 0)
            end
        end
    end
end
-- A layer-only repair on a clipped FOLLOW_HP bar keeps its existing anchor points.
if not arg[2] then
    local frame = Widget()
    frame.hpBar, frame.healAbsorbBar = Widget(), Widget()
    frame._msufPredictionHealAbsorbMode = anchor.FOLLOW_HP
    layout.PreparePredictionClip(frame, anchor.FOLLOW_HP, anchor.FOLLOW_HP, true)
    local bar = frame.healAbsorbBar
    layout.LayoutHealAbsorbBar(frame, bar, 3, false, anchor.FOLLOW_HP, 0, 0)
    assert(frame._msufPredictionClip and bar:GetParent() == frame._msufPredictionClip)
    function bar:ClearAllPoints() error("layer-only heal absorb repair rewrote its anchors") end
    frame.hpBar.level = frame.hpBar.level + 1
    layout.LayoutHealAbsorbBar(frame, bar, 3, false, anchor.FOLLOW_HP, 0, 0)
    assert(bar.level == frame.hpBar.level + 3)
end
local function Batch(resize)
    for _, item in ipairs(items) do
        local frame, bar, healAbsorb, follow, mode, reverse = unpack(item)
        if resize then frame.hpBar.sizeChanged(frame.hpBar) end
        layout.LayoutBarIfNeeded(frame, bar, 2, mode, reverse, follow, 0, 0)
        layout.LayoutHealAbsorbBar(frame, healAbsorb, 3, frame._msufPredictionHpReverse, mode, 0, 0)
    end
end
for _, resize in ipairs({ false, true }) do
    Batch(resize)
    Batch(resize)
    local instructions, calls = 0, 0
    natives = 0
    debug.sethook(function(event)
        if debug.getinfo(2, "S").source == "@" .. path then
            if event == "count" then instructions = instructions + 1 end
            if event == "call" then calls = calls + 1 end
        end
    end, "c", 1)
    for _ = 1, 50 do Batch(resize) end
    debug.sethook()
    local count, nativeCount = #items * 50, natives
    local kb = math.huge
    for _ = 1, 2 do
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 50 do Batch(resize) end
        kb = math.min(kb, (collectgarbage("count") - before) / count)
        collectgarbage("restart")
    end
    print(string.format("layout %s: %.3f instructions, %.3f calls, %.3f natives, %.6f KB/item",
        resize and "resize" or "warm", instructions / count, calls / count, nativeCount / count, kb))
    local budget = resize and { 298, 11.6, 8.2 } or { 279, 10.6, 6.2 }
    assert(instructions / count <= budget[1] and calls / count <= budget[2] and nativeCount / count <= budget[3],
        "layout exceeded the pre-split instruction/call/native budget")
    assert(kb == 0, "layout allocated on a warm update")
end
print("PASS uf_prediction_layout_budget: 20 geometries; cache reuse and resize invalidation")
