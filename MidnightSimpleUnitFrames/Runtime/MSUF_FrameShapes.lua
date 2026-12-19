-- The core's frame shapes in the Suite's terms: a family (square, rounded or slanted), a size and a lean per part.
-- The writes behind the menu's Rounded and Slanted switches live here, so the menu (MidnightSimpleUnitFrames_Options
-- Model/MSUF_Menu2_Model_Bars*.lua) and the host interface (MSUF_HostAPI.GetFrameShapes) share one copy.
--
-- Host interface (FrameShapes.Host, version 1):
--   Parts()                        -> the part ids in display order (a shared array: read it, never change it)
--   Label(part)                    -> the part's English label, nil for an unknown part
--   Get(part)                      -> family, size, lean
--       family "square" | "rounded" | "slanted" | "mixed" (the part's frames differ); size 1|2|3 from the corner
--       strength 2/3/5 (one value for every part), else nil; lean 1 (RIGHT_DOWN) | 2 (RIGHT_UP) while the part is
--       slanted and every frame of it cuts that way, else nil.
--   Set(part, family, size, lean)  -> changed
--       part nil: every part, the way the menu's switches do it. One part: its own switches and frames; a switch the
--       write turns on that would restyle another part is answered by that part's own switch, and a master switch
--       whose family no part draws any more turns off. Power bars, castbars and class resources cut the way their
--       frames do, so lean is written for unit and group frames only.
--       One undo step, and one queued apply redraws the shapes. In combat, and for an unknown part, family, size or
--       lean, it writes nothing and returns false.
--   Revision()                     -> a number that moves when any shape setting changes (menu, undo, profile, Set)
--   Open()                         -> opened
--       Opens All frames > Frame shape in MSUF's menu, loading the menu on demand. false in combat or when the menu
--       cannot open.
--   SetFollowSource(source)        -> accepted
--       source: nil, or { Line = function() -> text | nil, Open = function() }. While Line() has text, All frames >
--       Frame shape shows it as one link row at its top ("<text> ›"); a click calls Open(). Line() is read when the
--       part's rows are built and painted (the menu's own refresh), never per frame. nil removes the source; a table
--       without both functions is refused (false).
local _, MSUF = ...
local Kit = MSUF.RoundedSurfaceKit
local RoundedSurface = MSUF.RoundedSurface
local ApplyService = MSUF.ApplyService
local History = MSUF.History
local IsSecret = MSUF.Util.IsSecret
local InCombat = MSUF.Util.InCombat
local ipairs = ipairs

local FrameShapes = {}
MSUF.FrameShapes = FrameShapes

local UNIT_KEYS, GROUP_KEYS = Kit.UNIT_SHAPE_KEYS, Kit.GROUP_SHAPE_KEYS
-- PROBE: what the runtime's resolvers read to find a frame's saved config, a unit's config key or a group's kind.
local ALL_KEYS, PROBE = {}, {}
for _, key in ipairs(UNIT_KEYS) do
    ALL_KEYS[#ALL_KEYS + 1] = key
    PROBE[key] = { configKey = key }
end
for _, key in ipairs(GROUP_KEYS) do
    ALL_KEYS[#ALL_KEYS + 1] = key
    PROBE[key] = { _msufIsGroupFrame = true, _msufGFKind = key:sub(4) }
end
FrameShapes.UNIT_KEYS, FrameShapes.GROUP_KEYS, FrameShapes.ALL_KEYS = UNIT_KEYS, GROUP_KEYS, ALL_KEYS

-- Saved switches that count as on while unset (MSUF_Defaults_Schema.lua; slantedBarsEnabled: the runtime's reading).
local DEFAULT_ON = {
    roundedUnitFrames = true, roundedGroupFrames = true, roundedPowerBars = true,
    slantedBarsEnabled = true, slantedUnitFrames = true, slantedGroupFrames = true, slantedPowerBars = true,
}
local function On(bars, key)
    local value = bars[key]
    if value == nil then return DEFAULT_ON[key] == true end
    return value and true or false
end
-- Turn writes a switch only when its effective value differs; Put writes the exact value.
local function Turn(bars, key, value)
    if On(bars, key) == value then return false end
    bars[key] = value
    return true
end
local function Put(tbl, key, value)
    if tbl[key] == value then return false end
    tbl[key] = value
    return true
end

-- ---- Writes shared with the menu --------------------------------------------------------------------------------------

function FrameShapes.AnySlanted(db)
    for _, key in ipairs(ALL_KEYS) do
        local conf = db[key]
        if conf and conf.frameBarShape == "SLANTED" then return true end
    end
    return false
end

function FrameShapes.SlantScopes(db, keys)
    local changed = false
    for _, key in ipairs(keys) do
        db[key] = db[key] or {}
        changed = Put(db[key], "frameBarShape", "SLANTED") or changed
    end
    return changed
end

-- Rounded switches. Turning the master on replaces the slanted style, and when every rounded target was turned off
-- earlier it brings the unit and group targets back, so the switch never turns on as a silent no-op.
-- Returns changed, and whether the slanted style was replaced.
function FrameShapes.WriteRounded(bars, key, value)
    local master = key == "roundedFramesEnabled" and value
    local switchStyle = master and bars.slantedBarsEnabled ~= false
    local restoreTargets = master and bars.roundedUnitFrames == false and bars.roundedGroupFrames == false
        and bars.roundedCastbars ~= true and bars.roundedClassResources ~= true
    if bars[key] == value and not switchStyle and not restoreTargets then return false, false end
    bars[key] = value
    if switchStyle then bars.slantedBarsEnabled = false end
    if restoreTargets then bars.roundedUnitFrames, bars.roundedGroupFrames = true, true end
    return true, switchStyle
end

-- The Slanted master: on restyles every enabled unit and group family and replaces the rounded style; the targets come
-- back as for the rounded master.
function FrameShapes.WriteSlanted(db, value)
    local bars = db.bars
    local switchStyle = value and bars.roundedFramesEnabled == true
    local restoreTargets = value and bars.slantedUnitFrames == false and bars.slantedGroupFrames == false
        and bars.slantedCastbars ~= true and bars.slantedClassResources ~= true
    local needsApply = value and not FrameShapes.AnySlanted(db)
    if bars.slantedBarsEnabled == value and not switchStyle and not needsApply and not restoreTargets then return false end
    bars.slantedBarsEnabled = value
    if switchStyle then bars.roundedFramesEnabled = false end
    if restoreTargets then bars.slantedUnitFrames, bars.slantedGroupFrames = true, true end
    if value then
        if bars.slantedUnitFrames ~= false then FrameShapes.SlantScopes(db, UNIT_KEYS) end
        if bars.slantedGroupFrames ~= false then FrameShapes.SlantScopes(db, GROUP_KEYS) end
    end
    return true
end

-- ---- Reading the settings ---------------------------------------------------------------------------------------------

-- What each frame draws, from the runtime's own resolvers. Their slanted gates are the kit's cached state: every
-- reading pass refreshes it first (Kit.UpdateSlantedBarState).
local function FrameStyle(key) return (Kit.ResolveFrameStyle(PROBE[key])) end
local function PowerStyle(key) return Kit.RoundedPowerBarsEnabled(PROBE[key]) and FrameStyle(key) or "SQUARE" end
local function CastbarStyle() return RoundedSurface.CastbarShape() or "SQUARE" end
local function ClassResourceStyle() return RoundedSurface.ClassResourceShape() or "SQUARE" end

-- keys: the frames whose shape and cut the part draws. frames: its frames carry the per-frame shape. own: the part has a
-- shape of its own, under the master switches; power bars draw their frame's shape and follow it.
local PARTS = { "unitFrames", "groupFrames", "powerBars", "castbars", "classResources" }
local PART = {
    unitFrames = { label = "Unit frames", rounded = "roundedUnitFrames", slanted = "slantedUnitFrames", keys = UNIT_KEYS,
        style = FrameStyle, frames = true, own = true },
    groupFrames = { label = "Group frames", rounded = "roundedGroupFrames", slanted = "slantedGroupFrames", keys = GROUP_KEYS,
        style = FrameStyle, frames = true, own = true },
    powerBars = { label = "Power bars", rounded = "roundedPowerBars", slanted = "slantedPowerBars", keys = ALL_KEYS,
        style = PowerStyle },
    castbars = { label = "Castbars", rounded = "roundedCastbars", slanted = "slantedCastbars",
        keys = { "player", "target", "focus", "boss", "arena" }, style = CastbarStyle, own = true },
    classResources = { label = "Class resources", rounded = "roundedClassResources", slanted = "slantedClassResources",
        keys = { "player" }, style = ClassResourceStyle, own = true },
}
local FAMILY = { SQUARE = "square", ROUNDED = "rounded", SLANTED = "slanted" }
local STYLE = { square = "SQUARE", rounded = "ROUNDED", slanted = "SLANTED" }
local SIZE, STRENGTH = { [2] = 1, [3] = 2, [5] = 3 }, { 2, 3, 5 }
local LEAN, DIRECTION = { RIGHT_DOWN = 1, RIGHT_UP = 2 }, { "RIGHT_DOWN", "RIGHT_UP" }
local NO_CONF = {}

local function PartOf(part)
    if not IsSecret(part) then return PART[part] end
end

-- The style of each of the part's frames, into `out`.
local function PartStyles(spec, out)
    Kit.UpdateSlantedBarState()
    for i, key in ipairs(spec.keys) do out[i] = spec.style(key) end
    return out
end
local function Has(styles, style)
    for i = 1, #styles do
        if styles[i] == style then return true end
    end
    return false
end
local function AllStyles()
    local all = {}
    for i, part in ipairs(PARTS) do all[i] = PartStyles(PART[part], {}) end
    return all
end
local function Drawn(all, style)
    for _, styles in ipairs(all) do
        if Has(styles, style) then return true end
    end
    return false
end

local function Get(part)
    local spec, db = PartOf(part), MSUF_DB
    if not (spec and db and db.bars) then return nil end
    Kit.UpdateSlantedBarState()
    local keys = spec.keys
    local style, direction = spec.style(keys[1]), Kit.SlantedDirection(keys[1])
    for i = 2, #keys do
        if spec.style(keys[i]) ~= style then style = nil end
        if Kit.SlantedDirection(keys[i]) ~= direction then direction = nil end
    end
    local _, _, strength = RoundedSurface.ResolveMedia()
    return FAMILY[style] or "mixed", SIZE[strength], style == "SLANTED" and LEAN[direction] or nil
end

-- ---- Set -------------------------------------------------------------------------------------------------------------

local function ClearShape(db, keys, shape)
    local changed = false
    for _, key in ipairs(keys) do
        local conf = db[key]
        if conf and conf.frameBarShape == shape then
            conf.frameBarShape, changed = nil, true
        end
    end
    return changed
end

-- Cuts the frames toward `direction`: through the shared direction where it already gives it, else their own.
local function Lean(db, keys, direction)
    local shared = Kit.SlantedDirection(nil, NO_CONF)
    local changed = false
    for _, key in ipairs(keys) do
        if Kit.SlantedDirection(key) ~= direction then
            db[key] = db[key] or {}
            db[key].slantedBarDirection, changed = shared ~= direction and direction or nil, true
        end
    end
    return changed
end

local function WriteAll(db, style, direction)
    local bars = db.bars
    local changed = false
    if style == "SQUARE" then
        changed = Turn(bars, "roundedFramesEnabled", false)
        changed = Turn(bars, "slantedBarsEnabled", false) or changed
        return ClearShape(db, ALL_KEYS, "ROUNDED") or changed
    end
    if style == "ROUNDED" then
        changed = FrameShapes.WriteRounded(bars, "roundedFramesEnabled", true)
        changed = ClearShape(db, ALL_KEYS, "SQUARE") or changed
    else
        changed = FrameShapes.WriteSlanted(db, true)
        changed = FrameShapes.SlantScopes(db, ALL_KEYS) or changed
        if direction then
            changed = Put(bars, "slantedBarDirection", direction) or changed
            changed = Lean(db, ALL_KEYS, direction) or changed
        end
    end
    local field = style == "ROUNDED" and "rounded" or "slanted"
    for _, part in ipairs(PARTS) do changed = Turn(bars, PART[part][field], true) or changed end
    return changed
end

-- A master switch this write turned on restyles the other parts' frames; their own switch turns that back.
local function Pin(db, target, before, after)
    local bars, changed = db.bars, false
    for p, part in ipairs(PARTS) do
        local spec = PART[part]
        if spec ~= target and spec.own then
            for i, style in ipairs(after[p]) do
                if style ~= before[p][i] and style ~= "SQUARE" then
                    changed = Turn(bars, style == "SLANTED" and spec.slanted or spec.rounded, false) or changed
                end
            end
        end
    end
    return changed
end

local function WritePart(db, spec, style, direction)
    local bars = db.bars
    local before = AllStyles()
    local changed = false
    if style == "ROUNDED" then
        changed = spec.own and Put(bars, "roundedFramesEnabled", true) or false
        changed = Turn(bars, spec.rounded, true) or changed
        if spec.frames then changed = ClearShape(db, spec.keys, "SQUARE") or changed end
        -- The part's slanted frames fall back to the rounded style; power bars follow their frames instead.
        if spec.own and Has(PartStyles(spec, {}), "SLANTED") then changed = Turn(bars, spec.slanted, false) or changed end
    elseif style == "SLANTED" then
        -- Explicit, so the menu's switch shows what the runtime draws (it reads an unset switch as on).
        changed = spec.own and Put(bars, "slantedBarsEnabled", true) or false
        changed = Turn(bars, spec.slanted, true) or changed
        if spec.frames then
            changed = FrameShapes.SlantScopes(db, spec.keys) or changed
            if direction then changed = Lean(db, spec.keys, direction) or changed end
        end
    else
        if Has(PartStyles(spec, {}), "SLANTED") then changed = Turn(bars, spec.slanted, false) end
        if spec.frames then changed = ClearShape(db, spec.keys, "ROUNDED") or changed end
        if Has(PartStyles(spec, {}), "ROUNDED") then changed = Turn(bars, spec.rounded, false) or changed end
    end
    changed = Pin(db, spec, before, AllStyles()) or changed
    -- A family no part draws any more turns its master off, so a part write back to square ends as cold as it began.
    local after = AllStyles()
    if not Drawn(after, "ROUNDED") then changed = Turn(bars, "roundedFramesEnabled", false) or changed end
    -- The slanted master only when saved on: unset reads as on, and with no part slanted it draws nothing.
    if not Drawn(after, "SLANTED") and bars.slantedBarsEnabled then bars.slantedBarsEnabled, changed = false, true end
    return changed
end

local function Set(part, family, size, lean)
    if IsSecret(part) or IsSecret(family) or IsSecret(size) or IsSecret(lean) then return false end
    local spec, style = PART[part], STYLE[family]
    -- Combat: refused like the menu's own writes, so nothing lands without its undo step.
    if InCombat() or not style or (part ~= nil and not spec) or (size ~= nil and not STRENGTH[size])
        or (lean ~= nil and not DIRECTION[lean]) then return false end
    local direction = style == "SLANTED" and DIRECTION[lean] or nil
    return History.RunWithHistory("Frame shapes", "hostapi:frame-shapes", function()
        -- The queued apply clears the module's off state as well; the readings of this write must see it cleared.
        Kit.SetForceDisabled(false)
        local db = History.EnsureDB()
        local changed
        if spec then changed = WritePart(db, spec, style, direction) else changed = WriteAll(db, style, direction) end
        if size then changed = Put(db.bars, "roundedCornerStrength", STRENGTH[size]) or changed end
        if changed then ApplyService.RequestRoundedBars("MSUF_HOSTAPI_FRAME_SHAPES") end
        return changed
    end) == true
end

-- ---- Menu ----------------------------------------------------------------------------------------------------------

local function OpenFrameShapePart() MSUF.MSUF2.EditorPilot.Open("all frames", "Frame shape") end
local function Open()
    if InCombat() then return false end
    return MSUF.OpenOptionsFromLauncher(nil, OpenFrameShapePart) ~= false
end

-- The host's line as the menu's route link (UnitEditorHomes' RouteRow reads routeLabel on every paint).
local followLink
local function SetFollowSource(source)
    if source ~= nil and not (type(source) == "table" and type(source.Line) == "function"
        and type(source.Open) == "function") then return false end
    followLink = source and {
        routeLabel = function() return source.Line() or "" end,
        click = function() source.Open() end,
    }
    return true
end
-- The link while the host's line has text, else nil: asked when All frames builds the Frame shape part's rows.
function FrameShapes.FollowLink()
    if followLink and followLink.routeLabel() ~= "" then return followLink end
end

-- ---- Revision ----------------------------------------------------------------------------------------------------------

local BAR_FIELDS = {
    "roundedFramesEnabled", "roundedUnitFrames", "roundedGroupFrames", "roundedPowerBars", "roundedCastbars",
    "roundedClassResources", "roundedCornerStrength", "slantedBarsEnabled", "slantedUnitFrames", "slantedGroupFrames",
    "slantedPowerBars", "slantedCastbars", "slantedClassResources", "slantedBarDirection",
}
local revision, seenSerial, seenDB = 0, nil, nil
local seen = {} -- the shape settings as Revision last read them, by position
local function Note(i, value, moved)
    if seen[i] == value then return moved end
    seen[i] = value
    return true
end
-- Every announced settings write moves ApplyService.writeSerial and a profile switch swaps MSUF_DB; only then are the
-- shape settings compared, so an unchanged profile costs two comparisons.
local function Revision()
    local db = MSUF_DB
    local serial = ApplyService.writeSerial
    if serial == seenSerial and db == seenDB then return revision end
    seenSerial, seenDB = serial, db
    local bars = db and db.bars
    local moved, i = false, 0
    for _, field in ipairs(BAR_FIELDS) do
        i = i + 1
        moved = Note(i, bars and bars[field], moved)
    end
    for _, key in ipairs(ALL_KEYS) do
        local conf = db and db[key]
        moved = Note(i + 1, conf and conf.frameBarShape, moved)
        moved = Note(i + 2, conf and conf.slantedBarDirection, moved)
        i = i + 2
    end
    if moved then revision = revision + 1 end
    return revision
end
FrameShapes.Revision = Revision

FrameShapes.Host = {
    version = 1,
    Parts = function() return PARTS end,
    Label = function(part)
        local spec = PartOf(part)
        return spec and spec.label
    end,
    Get = Get,
    Set = Set,
    Revision = Revision,
    Open = Open,
    SetFollowSource = SetFollowSource,
}
