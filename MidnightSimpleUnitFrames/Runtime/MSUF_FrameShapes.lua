-- The core's frame shapes in the Suite's terms: a family (square, rounded or slanted), a size and a lean per part.
-- The writes behind the menu's Rounded and Slanted switches live here, so the menu (MidnightSimpleUnitFrames_Options
-- Model/MSUF_Menu2_Model_Bars*.lua) and the host interface (MSUF_HostAPI.GetFrameShapes) share one copy.
--
-- Host interface (FrameShapes.Host, version 2):
--   Parts()                        -> the frame part ids in display order (a shared array: read it, never change it)
--   Label(part)                    -> the part's English label, nil for an unknown part
--   Get(part)                      -> family, size, lean, strength
--       family "square" | "rounded" | "slanted" | "mixed" (the part's frames differ); size 1|2|3 from the corner
--       strength 2/3/5 (one value for every part), else nil; lean 1 (RIGHT_DOWN) | 2 (RIGHT_UP) while the part is
--       slanted and every frame of it cuts that way, else nil; strength 1-5 (corner rounding for rounded, slant
--       strength for slanted), else nil.
--   "auras", MSUF's aura icons, is a part outside Parts() that part nil never writes. Get: "square", "rounded",
--       "slanted" (lean 1: top-left and bottom-right corners cut, 2: the mirror), "own" for a shape of MSUF's own
--       (circle, diamond, ...) or "mixed" when the icon types differ; an icon type that follows its frame's portrait
--       (Player defensives by default) is not counted. size is always nil; strength is 1-5 for rounded or slanted
--       icons, else nil. Set writes every icon type, as the menu's "Icon shape (all icon types)" row does; size is
--       checked, not written; strength writes the step id and the shared bar strength; slanted without a lean keeps
--       the icons' lean (else 1).
--   Set(part, family, size, lean, strength)  -> changed
--       part nil: every part, the way the menu's switches do it. One part: its own switches and frames; a switch the
--       write turns on that would restyle another part is answered by that part's own switch, and a master switch
--       whose family no part draws any more turns off. Power bars, castbars and class resources cut the way their
--       frames do, so lean is written for unit and group frames only. strength (1-5, optional) writes
--       roundedCornerStrength (rounded; wins over size) or slantedBarStrength (slanted).
--       One undo step, and one queued apply redraws the shapes. In combat, and for an unknown part, family, size,
--       lean or strength, it writes nothing and returns false.
--   Revision()                     -> a number that moves when any shape setting changes (menu, undo, profile, Set)
--   Open(part)                     -> opened
--       Opens All frames > Frame shape (or All frames > Aura icons > Icon shape for "auras") in MSUF's menu, loading
--       the menu on demand. false in combat, for an unknown part, or when the menu cannot open.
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
    if spec and spec.get then return spec.get() end
    if not (spec and db and db.bars) then return nil end
    Kit.UpdateSlantedBarState()
    local keys = spec.keys
    local style, direction = spec.style(keys[1]), Kit.SlantedDirection(keys[1])
    for i = 2, #keys do
        if spec.style(keys[i]) ~= style then style = nil end
        if Kit.SlantedDirection(keys[i]) ~= direction then direction = nil end
    end
    local _, _, strength = RoundedSurface.ResolveMedia()
    local activeStrength = style == "ROUNDED" and strength or style == "SLANTED" and RoundedSurface.SlantStrength() or nil
    return FAMILY[style] or "mixed", SIZE[strength], style == "SLANTED" and LEAN[direction] or nil, activeStrength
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

local function ValidStrength(value)
    return type(value) == "number" and value >= 1 and value <= 5 and value == math.floor(value)
end

local function Set(part, family, size, lean, strength)
    if IsSecret(part) or IsSecret(family) or IsSecret(size) or IsSecret(lean) or IsSecret(strength) then return false end
    local spec, style = PART[part], STYLE[family]
    -- Combat: refused like the menu's own writes, so nothing lands without its undo step.
    if InCombat() or not style or (part ~= nil and not spec) or (size ~= nil and not STRENGTH[size])
        or (lean ~= nil and not DIRECTION[lean]) or (strength ~= nil and not ValidStrength(strength)) then return false end
    if spec and spec.set then return spec.set(family, lean, strength) end
    local direction = style == "SLANTED" and DIRECTION[lean] or nil
    return History.RunWithHistory("Frame shapes", "hostapi:frame-shapes", function()
        -- The queued apply clears the module's off state as well; the readings of this write must see it cleared.
        Kit.SetForceDisabled(false)
        local db = History.EnsureDB()
        local changed
        if spec then changed = WritePart(db, spec, style, direction) else changed = WriteAll(db, style, direction) end
        if strength and style == "ROUNDED" then changed = Put(db.bars, "roundedCornerStrength", strength) or changed
        elseif size then changed = Put(db.bars, "roundedCornerStrength", STRENGTH[size]) or changed end
        if strength and style == "SLANTED" then changed = Put(db.bars, "slantedBarStrength", strength) or changed end
        if changed then ApplyService.RequestRoundedBars("MSUF_HOSTAPI_FRAME_SHAPES") end
        return changed
    end) == true
end

-- ---- Aura icons --------------------------------------------------------------------------------------------------------

-- Outside PARTS, so Parts() and Set(nil) keep to the frames the Suite's MSUF row walks. Each icon type keeps its own
-- shape (auras3.shared.appearanceIconShapes); the menu's model owns the reads and writes.
local AuraModel = MSUF.MSUF_Auras3.MenuModel
local IconShape = MSUF.MSUF_Auras3.IconShape
local AURA_FAMILY, AURA_LEAN, AURA_STRENGTH = { RECTANGLE = "square" }, {}, {}
local ROUNDED_ICONS, SLANTED_ICONS = IconShape.STEP_IDS.ROUNDED, IconShape.STEP_IDS.SLANTED
for step = 1, 5 do
    local rid = ROUNDED_ICONS[step][1]
    AURA_FAMILY[rid], AURA_STRENGTH[rid] = "rounded", step
    for lean = 1, 2 do
        local sid = SLANTED_ICONS[step][lean]
        AURA_FAMILY[sid], AURA_LEAN[sid], AURA_STRENGTH[sid] = "slanted", lean, step
    end
end

local function GetAuras()
    if not MSUF_DB then return nil end
    local seen, family, lean, strength
    for _, kind in ipairs(AuraModel.ALL_APPEARANCE_KINDS) do
        local shape = AuraModel.ReadSharedAppearanceIconShape(kind)
        -- Following the portrait draws the frame's shape, not an icon shape.
        if shape ~= "FOLLOW_PORTRAIT" then
            local key = AURA_FAMILY[shape] or shape
            if seen and key ~= seen then return "mixed" end
            if not seen then
                lean, strength = AURA_LEAN[shape], AURA_STRENGTH[shape]
            else
                if lean ~= AURA_LEAN[shape] then lean = nil end
                if strength ~= AURA_STRENGTH[shape] then strength = nil end
            end
            seen, family = key, AURA_FAMILY[shape] or "own"
        end
    end
    return family or "own", nil, lean, strength
end

local function SetAuras(family, lean, strength)
    local currentFamily, _, currentLean, currentStrength = GetAuras()
    local shape
    if family == "square" then
        shape = "RECTANGLE"
    elseif family == "rounded" then
        local step = strength or (currentFamily == "rounded" and currentStrength) or select(3, RoundedSurface.ResolveMedia())
        shape = ROUNDED_ICONS[step][1]
    else
        local step = strength or (currentFamily == "slanted" and currentStrength) or RoundedSurface.SlantStrength()
        shape = SLANTED_ICONS[step][lean or currentLean or 1]
    end
    return History.RunWithHistory("Frame shapes", "hostapi:frame-shapes", function()
        local db = History.EnsureDB()
        local changed = AuraModel.WriteAllSharedAppearanceIconShape(shape)
        local barsChanged = false
        if strength and family == "rounded" then
            barsChanged = Put(db.bars, "roundedCornerStrength", strength)
        elseif strength and family == "slanted" then
            barsChanged = Put(db.bars, "slantedBarStrength", strength)
        end
        if barsChanged then ApplyService.RequestRoundedBars("MSUF_HOSTAPI_FRAME_SHAPES") end
        if changed then ApplyService.RequestAuras("shared", "MSUF_HOSTAPI_AURA_SHAPES") end
        return changed or barsChanged
    end) == true
end
PART.auras = { label = "Aura icons", get = GetAuras, set = SetAuras }

-- ---- Menu ----------------------------------------------------------------------------------------------------------

local function OpenFrameShapePart() MSUF.MSUF2.EditorPilot.Open("all frames", "Frame shape") end
local function OpenAurasShapePart()
    MSUF.MSUF2.EditorPilot.RevealResult("auras3_buffs", {
        controlId = "menu2.auras3_buffs.auras.style.lane.buff.auras3-icon-shape",
    })
end
local function Open(part)
    if InCombat() or IsSecret(part) or (part ~= nil and not PART[part]) then return false end
    return MSUF.OpenOptionsFromLauncher(nil, part == "auras" and OpenAurasShapePart or OpenFrameShapePart) ~= false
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
    "slantedPowerBars", "slantedCastbars", "slantedClassResources", "slantedBarDirection", "slantedBarStrength",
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
    local a3 = db and db.auras3
    local shapes = a3 and a3.shared and a3.shared.appearanceIconShapes
    for _, kind in ipairs(AuraModel.ALL_APPEARANCE_KINDS) do
        i = i + 1
        moved = Note(i, shapes and shapes[kind], moved)
    end
    if moved then revision = revision + 1 end
    return revision
end
FrameShapes.Revision = Revision

FrameShapes.Host = {
    version = 2,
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
