-- Own values of All frames. A frame owns a value when the value it shows (saved, else as its page reads it: inherited, factory or
-- default) differs from the value All frames shows, saved or not; a normal All frames edit keeps it, a release brings it back. The page
-- shows and a write keeps the same set.
--   Own.Value(field)               the All frames value of a pushed field: the saved one, else what most frames use
--   Own.Learned(field)             true and what most frames use, once learned; false while not (never computes)
--   Own.FactoryValue(field)        what the row shows in a new profile, the target of its resets
--   Own.SLICE                      the values one frame may learn
--   Own.Frames(setting)            the own frames of an All frames row, { { scope = "player", own = 2, total = 10 }, ... },
--                                  scopes as the unit editor ("player") and the group editor ("party") name them
--   Own.Known(setting)             the row's own frames as Frames lists them once learned, nil while not (never computes)
--   Own.StepCount(settings)        the distinct own frames of the rows; nil while one is not learned yet
--   Own.Warm(settings, done)       learns the rows in timer slices while All frames is open; done() after the last one
--   Own.Busy()                     whether slices are still queued
--   Own.Stop()                     drops the slices still queued
--   Own.Key(setting)               what a row's own frames are kept under: one per field or real global, nil for any other row
--   Own.Release(settings, scope)   the rows' own values of one frame (nil: of every frame) back to All frames, one undo step
--   Own.Owns(field, path)          whether the slot at a saved path of a pushed field is own (a frame page's "Custom")
--   Own.Global(savedKey)           { kind, unit field, group field } of a real global a frame can own (UnitEditorOverrides, or
--                                  its own value / use: the bar mode, castbar text sizes, power bar textures)
--   Own.GlobalWrite(key, invoke)   the write scope of such a row: frames that hold the old value without owning it follow
--   Own.Follow(key)                that step alone, for a setter that runs it itself (the bar mode)
--   Own.Of(setting, scope)         a frame page's row against All frames: { pushed = field }, { kind = "bar"/"font", field },
--                                  { map, field } (bar mode, castbar text size, power bar texture); nil without an All frames counterpart
--   Own.Side(setting, scope, known) true while that frame owns the row's value, false while it follows, nil without a
--                                  counterpart; known: never inspects (a pushed field not learned yet is nil)
--   Own.Holds(scope)               whether that frame owns a value from what asks no inspection: a bar or text value, its bar
--                                  mode, a castbar text size, a power bar texture, a learned pushed field (false: Side known is never true on its rows)
--   Own.Back(settings, scope)      the rows that frame owns follow All frames again, one undo step
-- Owned by FrameDefaults: Own.Prepare(field) (the slots a write keeps), Own.Wrote(setting), Own.Inspect(field, db) (value and own
-- slots as another profile shows them).
local _, MSUF = ...
local M = MSUF.MSUF2
local Own = {}
M.FrameDefaultsOwn = Own
local EMPTY, NONE = {}, {}

-- All frames saved key -> the per-frame override it has: { kind, unit field, group field }, as each scope's parts decorate
-- them (barField / fontField). Static: building every scope's parts costs more than a cold open. menu_all_frames_own_smoke
-- pins it against the parts.
local GLOBALS = {}
local function Map(prefix, kind, words)
    for key in words:gmatch("%S+") do GLOBALS[prefix .. key] = { kind, key, key } end
end
Map("general.", "bar", [[absorbAnchorMode absorbBarHeight absorbBarOffsetY absorbBarOpacity absorbBarTexture fullHealthAbsorbStripe
    overAbsorbOverlay healAbsorbAnchorMode healAbsorbBarHeight healAbsorbBarOffsetY healAbsorbBarOpacity healAbsorbBarTexture
    healAbsorbEnabled healPredAllHealers healPredAnchorMode healPredEnabled healPredictionBarHeight healPredictionBarOffsetY
    healPredictionBarOpacity healPredictionBarTexture tempMaxHealthBackgroundOpacity tempMaxHealthColor tempMaxHealthEnabled
    tempMaxHealthOpacity tempMaxHealthTexture healthGlossEnabled healthGlossStrength powerGlossEnabled powerGlossStrength
    enableGradient enablePowerGradient gradientStrength powerGradientStrength gradientDirUp gradientDirDown gradientDirLeft
    gradientDirRight powerGradientDirUp powerGradientDirDown powerGradientDirLeft powerGradientDirRight barOutlineColorA
    aggroOutlineMode dispelOutlineMode dispelBorderTrigger dispelBorderShowOn highlightBorderThickness highlightPrioEnabled
    hlPrioOrder]])
Map("bars.", "bar", "slantedBarDirection barOutlineThickness barOutlineClassColor barOutlineLayer barOutlineInside barOutlineTexture")
Map("general.", "font", [[colorHealthTextByHealth colorPowerTextByType fontBaselineOffset fontMonochrome fontShadowDistance
    fontShadowOpacity fontTextAlpha textBackdrop nameNpcClassColor]])
GLOBALS["general.absorbTextMode"] = { "bar", "absorbTextMode", "enableAbsorbBar" }
GLOBALS["general.barTexture"] = { "bar", "healthBarTexture", "barTexture" }
GLOBALS["general.barBackgroundTexture"] = { "bar", "healthBarBackgroundTexture", "barBackgroundTexture" }
GLOBALS["general.aggroMode"] = { "bar", false, "aggroMode" }
GLOBALS["general.purgeOutlineMode"] = { "bar", "purgeOutlineMode", false }
GLOBALS["general.fontKey"] = { "font", "fontFamily", "fontFamily" }
GLOBALS["general.boldText"] = { "font", "boldText", "fontOutline" }
GLOBALS["general.nameFormat"] = { "font", "nameFormat", "nameClipSide" }
GLOBALS["general.nameClassColor"] = { "font", "nameClassColor", "nameColorMode" }
GLOBALS["shortenNames"] = { "font", "shortenNames", "nameMaxChars" }

-- Per-frame values outside UnitEditorOverrides: a frame's bar mode, castbar text sizes and power bar textures. value(frame, field) says how the
-- frame holds it (nil: it follows, "same", "own"), use(frame, field) makes it follow; the frame as ComputeGlobal names it.
local UNIT_MODES, GROUP_MODES = {}, {}
for mode in ("class gradient healthclassic classred dark unified"):gmatch("%S+") do
    UNIT_MODES[mode], GROUP_MODES[mode], GROUP_MODES[mode:upper()] = mode, mode, mode
end
GROUP_MODES.custom, GROUP_MODES.CUSTOM = "custom", "custom"
-- The mode a frame's key names, read as its runtime reads it (UF Config: any case; Group Config: lower or upper case only).
local function BarMode(frame, field)
    local conf, group = M.EnsureDB()[frame], frame:find("^gf_")
    local raw = conf and conf[field]
    if type(raw) ~= "string" then return end
    if group then return GROUP_MODES[raw] end
    return UNIT_MODES[raw:lower()]
end
-- A group naming Dark or One color paints its own color of that mode where it keeps one (Group_Config ApplyFixedBarColor): the same
-- mode in another color is own.
local FIXED = { dark = { "gfDark", "darkBar" }, unified = { "gfUnified", "unifiedBar", R = 0.10, G = 0.60, B = 0.90 } }
local function OwnFixedColor(conf, mode)
    local fixed = FIXED[mode]
    if not fixed then return false end
    local cache, general = MSUF.UF.Config.GetSettingsCache() or EMPTY, M.EnsureDB().general or EMPTY
    local gray = tonumber(general.darkBarGray or general.darkBgBrightness) or 0.07
    for channel in ("RGB"):gmatch(".") do
        local own, key = tonumber(conf[fixed[1] .. channel]), fixed[2] .. channel
        if own and own ~= (tonumber(cache[key] or general[key]) or fixed[channel] or gray) then return true end
    end
    return false
end
local function BarModeValue(frame, field)
    local mode = BarMode(frame, field)
    if not mode then return end
    if mode ~= M.AdvancedColorsParts.BAR_MODE.get() then return "own" end
    return frame:find("^gf_") and OwnFixedColor(M.EnsureDB()[frame], mode) and "own" or "same"
end
local function BarModeUse(frame, field)
    local conf = M.EnsureDB()[frame]
    M.ControlSchema.ForgetProjection(conf, field)
    conf[field] = nil
    M.AdvancedColorsParts.ApplyUnitframeColorWithReload()
end
-- The size a frame's castbar text shows while it follows All frames (MSUF_CastbarVisuals: the shared size, 0 the font size; a
-- shared time 0 the frame's spell text size). A frame size of 0 or none follows.
local function SharedCastSize(g, prefix, suffix)
    if suffix == "TimeFontSize" and (tonumber(g.castbarTimeFontSize) or 0) > 0 then return tonumber(g.castbarTimeFontSize) end
    local spell = tonumber(g.castbarSpellNameFontSize) or 0
    local own = suffix == "TimeFontSize" and tonumber(g[prefix .. "SpellNameFontSize"]) or 0
    if own > 0 then spell = own end
    if spell <= 0 then spell = tonumber(g.fontSize) or 14 end
    return spell
end
local function CastSizeValue(frame, suffix)
    local prefix = M.UnitPage.CastbarSpecKit.prefix[frame]
    local g = prefix and M.EnsureDB().general
    local size = g and tonumber(g[prefix .. suffix])
    if not (size and size > 0) then return end
    return size == SharedCastSize(g, prefix, suffix) and "same" or "own"
end
local CAST_REASONS = { SpellNameFontSize = "MSUF2_CASTBAR_SPELL_SIZE", TimeFontSize = "MSUF2_CASTBAR_TIME_SIZE" }
local function CastSizeUse(frame, suffix)
    M.SetGeneralValue(M.UnitPage.CastbarSpecKit.prefix[frame] .. suffix, nil, CAST_REASONS[suffix],
        { castbar = true, preview = true, applyAll = false })
end
local function PowerTexture(frame, field)
    local conf = M.EnsureDB()[frame]
    return conf and M.GlobalBarsParts.OwnPowerTexture(conf, not frame:find("^gf_"), field)
end
local function SharedPowerTexture(field) return (M.EnsureDB().bars or EMPTY)[field] or "" end
local function PowerTextureValue(frame, field)
    local texture = PowerTexture(frame, field)
    if texture then return texture == SharedPowerTexture(field) and "same" or "own" end
end
local function PowerTextureUse(frame, field)
    M.EnsureDB()[frame][field] = M.GlobalBarsParts.FollowedPowerTexture(frame)
    local group = frame:match("^gf_(.+)")
    if group then return M.GroupPage.QueueGF(group, "visual") end
    M.RequestUnitDomains(frame, "MSUF2_HEALTH_TEXTURE", { preview = true, applyUnit = true, power = true })
end
-- The bar mode's setter (the Colors page and All frames alike) makes its frames follow itself (Own.Follow): no write scope.
GLOBALS["general.barMode"] = { false, "healthColorMode", "gfBarMode", value = BarModeValue, use = BarModeUse, follows = true }
GLOBALS["general.castbarSpellNameFontSize"] = { false, "SpellNameFontSize", false, value = CastSizeValue, use = CastSizeUse }
GLOBALS["general.castbarTimeFontSize"] = { false, "TimeFontSize", false, value = CastSizeValue, use = CastSizeUse }
Own.POWER_TEXTURE_KEYS = { "powerBarTexture", "powerBarBgTexture" }
local POWER_TEXTURES = {}
for _, field in ipairs(Own.POWER_TEXTURE_KEYS) do
    POWER_TEXTURES[field] = { false, field, field, value = PowerTextureValue, use = PowerTextureUse }
    GLOBALS["bars." .. field] = POWER_TEXTURES[field]
end
local function FrameValue(map, frame, field)
    if map.value then return map.value(frame, field) end
    return M.UnitEditorOverrides.FrameValue(frame, map[1], field)
end
local function UseAllFrames(map, frame, field)
    if map.use then return map.use(frame, field) end
    M.UnitEditorOverrides.UseAllFrames(frame, map[1], field)
end
function Own.Global(key) return GLOBALS[key] end

local function Units()
    local list = {}
    for _, tab in ipairs(M.EditorShell.Module("unitframes").adapter.ScopeTabs()) do
        if tab.value ~= "all frames" then list[#list + 1] = tab.value end
    end
    return list
end

-- What most frames use: each frame votes once with its own majority. A tie keeps the field's initial value when it is among
-- the tied values, else the first in scope order (Player first); without a vote it is the initial value.
local function Vote(counts, order, initial)
    local best, top = nil, 0
    for _, value in ipairs(order) do
        if counts[value] > top then best, top = value, counts[value] end
    end
    if initial ~= nil and (counts[initial] or 0) == top then return initial end
    return best
end
local function Tally(counts, order, value)
    if not counts[value] then
        counts[value] = 0
        order[#order + 1] = value
    end
    counts[value] = counts[value] + 1
end

-- A unit frame's anchor at its name is none of the anchors of a row groups share: it keeps its frame apart and never becomes the
-- All frames value.
local function Offered(field, value)
    if field.status ~= "Anchor" then return true end
    for _, option in ipairs(field.args[2]) do
        if option.value == value then return true end
    end
    return false
end

local function Saved(field, db)
    local saved = (db or M.EnsureDB()).general.frameDefaults
    return saved and saved[field.id]
end
-- The words of a text row's slots by the path of their mode, and the All frames word: the saved one, else what most frames use while
-- most show Custom Text (mode), else none.
local function ComputeWords(field, mode, modes, db)
    local words, counts, order = {}, {}, {}
    M.FrameDefaults.Slots(field.word, function(_, path, word)
        path = path:match("^(.*)Custom$")
        words[path] = word
        if mode == "CUSTOMTEXT" and modes[path] == mode then Tally(counts, order, word) end
    end, db)
    return words, Saved(field.word, db) or Vote(counts, order, field.word.initial)
end

-- Every slot of a pushed field through FrameDefaults' own inspection: the All frames value, the own slots and the frames.
-- Each slot votes with the value its frame shows (an unsaved one with what its page reads) and is own when that value is apart.
-- Custom Text is one value with its word: another word is own, and the word's slot is own with its mode.
-- db: the profile to inspect, the live one without it.
local function ComputeField(field, db)
    local frames, byScope, values, custom = {}, {}, {}, false
    M.FrameDefaults.Slots(field, function(scope, path, value)
        custom = custom or value == "CUSTOMTEXT"
        if value == nil then value = NONE end
        local frame = byScope[scope]
        if not frame then
            frame = { scope = scope, total = 0, own = 0, paths = {}, counts = {}, order = {} }
            byScope[scope], frames[#frames + 1] = frame, frame
        end
        frame.total = frame.total + 1
        frame.paths[frame.total] = path
        values[path] = value
        if Offered(field, value) then Tally(frame.counts, frame.order, value) end
    end, db)
    local value = Saved(field, db)
    if value == nil then
        local counts, order = {}, {}
        for _, frame in ipairs(frames) do
            if frame.order[1] ~= nil then Tally(counts, order, Vote(frame.counts, frame.order, field.initial)) end
        end
        value = Vote(counts, order, field.initial)
        if value == NONE then value = nil end
    end
    local own, owned, words, word = {}, {}, nil, nil
    if custom then words, word = ComputeWords(field, value, values, db)
    elseif field.word then word = Saved(field.word, db) or field.word.initial end
    for _, frame in ipairs(frames) do
        for _, path in ipairs(frame.paths) do
            local slot = values[path]
            if slot == NONE then slot = nil end
            if slot ~= value or slot == "CUSTOMTEXT" and words[path] ~= word then
                own[path], frame.own = true, frame.own + 1
                if field.word then own[path .. "Custom"] = true end
            end
        end
        frame.paths, frame.counts, frame.order = nil, nil, nil
        if frame.own > 0 then owned[#owned + 1] = frame end
    end
    return { value = value, word = word, own = own, owned = owned }
end

Own.Inspect = ComputeField

-- A real global: the frames that own another value (FrameValue), by unit scope or group name.
local function ComputeGlobal(map)
    local owned, own = {}, {}
    local function Add(scope, frame, field)
        if field and FrameValue(map, scope, field) == "own" then
            owned[#owned + 1], own[frame] = { scope = frame, own = 1, total = 1 }, true
        end
    end
    for _, unit in ipairs(Units()) do Add(unit, unit, map[2]) end
    for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do Add("gf_" .. entry.value, entry.value, map[3]) end
    return { own = own, owned = owned }
end

local function KeyOf(setting)
    if setting.frameDefault then return setting.wordOf or setting end
    return GLOBALS[setting.savedKey] and setting.savedKey or nil
end
local function Compute(key)
    if type(key) == "string" then return ComputeGlobal(GLOBALS[key]) end
    return ComputeField(key)
end

------------------------------------------------------------------ cache
-- Valid while no saved value changed: the write stamp, the menu data revision and the profile. Own writes of one history
-- step drop only what they wrote; anything else (a write elsewhere, Undo, Redo, a profile switch, a reset) drops it all.
local cache, stamp, revision, profile = {}, nil, nil, nil
local wrote, wroteTop, WIPE = nil, nil, {}
-- Bumped whenever an entry is dropped or learned: a step's count is read again only then.
local generation = 0
local function Top()
    local undo = M.historyUndo
    return undo and undo[#undo] or false
end
local function Valid()
    local now = M.UnitEditorHomes.WriteStamp()
    if now == nil then return false end
    local db, rev = M.EnsureDB(), M._msuf2MenuDataRevision
    if now == stamp and rev == revision and db == profile then return true end
    local undo = M.historyUndo
    local ours = wrote and wrote ~= WIPE and db == profile
        and ((undo and undo[#undo - 1] or false) == wroteTop and #undo > 0 or Top() == wroteTop and M.IsHistoryCapturing())
    if ours then
        for key in pairs(wrote) do cache[key] = nil end
    else
        for key in pairs(cache) do cache[key] = nil end
    end
    wrote, wroteTop, generation = nil, nil, generation + 1
    stamp, revision, profile = now, rev, db
    return true
end
local function Entry(key, fresh)
    if fresh or not Valid() then return Compute(key) end
    local entry = cache[key]
    if not entry then
        entry = Compute(key)
        cache[key], generation = entry, generation + 1
    end
    return entry
end
function Own.Wrote(setting)
    local key, top = KeyOf(setting), Top()
    if not wrote then wrote, wroteTop = {}, top
    elseif wroteTop ~= top then wrote = WIPE end
    if wrote ~= WIPE and key then
        wrote[key] = true
        if key == "general.castbarSpellNameFontSize" then wrote["general.castbarTimeFontSize"] = true end
        for _, heir in ipairs(setting.heirs or EMPTY) do wrote[heir] = true end
    end
end

-- A drag writes many times inside one history transaction, announced (a bound slider) or not (a preview handle, the color
-- picker). The first write of a row keeps its own set until the transaction ends, so a value the drag passes never captures
-- a frame. Weak: an ended transaction (and the snapshot it holds) is not kept alive here.
local frozen = setmetatable({}, { __mode = "k" })
local function Kept(key, compute)
    local tx = MSUF.History.OpenHistoryTransaction()
    if not tx then return compute() end
    local db = M.EnsureDB()
    local kept = frozen[tx]
    if not kept or kept.db ~= db then
        kept = { db = db, own = {} }
        frozen[tx] = kept
    end
    local own = kept.own[key]
    if not own then
        own = compute()
        kept.own[key] = own
    end
    return own
end

function Own.Prepare(field)
    local key = KeyOf(field)
    return Kept(key, function() return ComputeField(key).own end)
end
function Own.Value(field)
    local saved = Saved(field)
    if saved ~= nil then return saved end
    local entry = Entry(KeyOf(field))
    if field.wordOf then return entry.word end
    return entry.value
end
-- The value the row shows in a new profile: the same vote over the factory profile. A field's initial value is only the stand-in
-- for a slot without any default. Kept for the session: the factory profile never changes.
local factoryValues = {}
function Own.FactoryValue(field)
    local value = factoryValues[field.id]
    if value ~= nil then return value end
    local factory = M.UnitSectionsShared.FactoryProfile()
    if not factory then return field.initial end
    local entry = ComputeField(KeyOf(field), factory)
    if field.wordOf then value = entry.word else value = entry.value end
    if value == nil then value = field.initial end
    factoryValues[field.id] = value
    return value
end
function Own.Learned(field)
    local entry = Valid() and cache[KeyOf(field)]
    if not entry then return false end
    if field.wordOf then return true, entry.word end
    return true, entry.value
end
function Own.Frames(setting)
    local key = KeyOf(setting)
    return key and Entry(key).owned or EMPTY
end
function Own.Owns(field, path) return Entry(field).own[path] == true end
function Own.Known(setting)
    local key = KeyOf(setting)
    if not key then return EMPTY end
    local entry = Valid() and cache[key]
    return entry and entry.owned or nil
end
Own.Key = KeyOf

-- Before a write of a real global: the frames that hold its old value without owning it follow the new one.
function Own.Follow(key, beforeRelease)
    local map = GLOBALS[key]
    local own = Kept(key, function() return ComputeGlobal(map).own end)
    for _, unit in ipairs(map[2] and Units() or EMPTY) do
        if not own[unit] and FrameValue(map, unit, map[2]) then
            if beforeRelease then beforeRelease(unit) end
            UseAllFrames(map, unit, map[2])
        end
    end
    for _, entry in ipairs(map[3] and M.GroupSpecs.SCOPE_VALUES or EMPTY) do
        local scope = "gf_" .. entry.value
        if not own[entry.value] and FrameValue(map, scope, map[3]) then
            if beforeRelease then beforeRelease(scope) end
            UseAllFrames(map, scope, map[3])
        end
    end
    Own.Wrote({ savedKey = key })
end
function Own.GlobalWrite(key, invoke)
    if GLOBALS[key].follows then return invoke end
    return function(fn, ...)
        Own.Follow(key)
        if invoke then return invoke(fn, ...) end
        return fn(...)
    end
end

function Own.Release(settings, scope)
    if M.BlockCombatAction() then return false end
    local work = {}
    for _, setting in ipairs(settings) do
        local key = KeyOf(setting)
        for _, frame in ipairs(key and Entry(key, true).owned or EMPTY) do
            if scope == nil or frame.scope == scope then work[#work + 1] = { setting, frame.scope } end
        end
    end
    if #work == 0 then return false end
    local done = {}
    return M.RunWithHistory(M.Tr("Use All frames"), "framedefaults:release", function()
        for _, item in ipairs(work) do
            local setting, frame = item[1], item[2]
            if setting.frameDefault then
                if scope or not done[setting] then
                    done[setting] = true
                    M.FrameDefaults.Project(setting, Own.Value(setting), true, nil, nil, scope and frame)
                end
            else
                local map = GLOBALS[setting.savedKey]
                local unit = map[2] and frame ~= "party" and frame ~= "raid" and frame ~= "mythicraid"
                UseAllFrames(map, unit and frame or "gf_" .. frame, unit and map[2] or map[3])
                Own.Wrote(setting)
            end
        end
        return true
    end)
end

------------------------------------------------------------------ frame pages
-- scope: the row's, as the editors name it ("player", "gf_party"). The answers are shared tables: asking allocates nothing. known:
-- a row whose pushed field is not mapped yet stays nil while the engine has learned nothing (the list dots ask so), and a status
-- row waits for the status catalog.
local CAST = { SpellNameFontSize = "general.castbarSpellNameFontSize", TimeFontSize = "general.castbarTimeFontSize" }
local styleOf, valuedOf, pushedOf = { bar = {}, font = {} }, {}, setmetatable({}, { __mode = "k" })
local function Valued(scope)
    local list = valuedOf[scope]
    if not list then
        local mode = GLOBALS["general.barMode"]
        local field = mode[scope:find("^gf_") and 3 or 2]
        list = { [scope .. "." .. field] = { map = mode, field = field } }
        local prefix = M.UnitPage.CastbarSpecKit.prefix[scope]
        for suffix, key in pairs(prefix and CAST or EMPTY) do list["general." .. prefix .. suffix] = { map = GLOBALS[key], field = suffix } end
        -- Priority frames follow their group, not All frames.
        for texture, map in pairs(scope ~= "gf_priority" and POWER_TEXTURES or EMPTY) do
            list[scope .. "." .. texture] = { map = map, field = texture }
        end
        valuedOf[scope] = list
    end
    return list
end
function Own.Of(setting, scope, known)
    M.FrameDefaults.Declare()
    local style = setting.barField or setting.fontField
    if style then
        if style == "bossTargetHighlightEnabled" or style == "aggroMode" then return nil end
        local list = styleOf[setting.barField and "bar" or "font"]
        local of = list[style]
        if not of then
            of = { kind = setting.barField and "bar" or "font", field = style }
            list[style] = of
        end
        return of
    end
    local valued = Valued(scope)[setting.savedKey or false]
    if valued then return valued end
    local of = pushedOf[setting]
    if of == nil then
        if known and next(cache) == nil then return nil end
        local field, waits = M.FrameDefaults.FieldOf(setting, known)
        if waits then return nil end
        of = field and (pushedOf[field] or { pushed = field }) or false
        if field then pushedOf[field] = of end
        pushedOf[setting] = of
    end
    return of or nil
end
function Own.Side(setting, scope, known)
    local of = Own.Of(setting, scope, known)
    if not of then return nil end
    if of.map then return of.map.value(scope, of.field) == "own" end
    if not of.pushed then return M.UnitEditorOverrides.FrameValue(scope, of.kind, of.field) == "own" end
    local entry = not known and Entry(of.pushed) or Valid() and cache[of.pushed]
    if entry then return entry.own[setting.savedKey] == true end
end
function Own.DisplayValue(value)
    if type(value) == "boolean" then return M.Tr(value and "On" or "Off") end
    if type(value) == "number" then return tostring(value) end
    if type(value) == "string" and value ~= "" and #value <= 38 and not value:find("[|\\]") then return M.Tr(value) end
end
-- The first override already identified by a list dot. Only read its two
-- values when the user asks for the tooltip. Never build a settings panel here.
local function ComparisonValues(setting, scope, of)
    if of.pushed then
        return M.UnitEditorReset.Read(M.EnsureDB(), setting.savedKey), Own.Value(of.pushed)
    end
    if not of.map then return M.UnitEditorOverrides.CompareField(scope, of.kind, of.field) end
    if of.map == GLOBALS["general.barMode"] then
        local mode = M.AdvancedColorsParts.BAR_MODE
        local current, common = BarMode(scope, of.field), mode.get()
        local a, b
        for _, option in ipairs(mode.values) do
            if option.value == current then a = option.text end
            if option.value == common then b = option.text end
        end
        return a, b
    end
    if POWER_TEXTURES[of.field] then return PowerTexture(scope, of.field), SharedPowerTexture(of.field) end
    local prefix, g = M.UnitPage.CastbarSpecKit.prefix[scope], M.EnsureDB().general
    if prefix then return g[prefix .. of.field], SharedCastSize(g, prefix, of.field) end
end

function Own.Comparison(setting, scope)
    local of = Own.Of(setting, scope, true)
    if not of then return end
    local current, common = ComparisonValues(setting, scope, of)
    local secret = MSUF.Util and MSUF.Util.IsSecret
    if secret and (secret(current) or secret(common)) then return end
    local before, after = Own.DisplayValue(common), Own.DisplayValue(current)
    local label = setting.label and (setting.localizedLabel and setting.label or M.Tr(setting.label))
    if not before or not after or before == after then return label end
    local values = M.Tr("All frames (%s)"):format(before) .. " -> " .. after
    return label and label .. "   " .. values or values
end

function Own.SlotKind(setting)
    if not setting.textSlot then return end
    local field = setting.savedKey and setting.savedKey:match("%.([%a]+FontSize)$")
    if field == M.TextSlotFontSizeKey("hp", setting.textSlot) then return "hp" end
    if field == M.TextSlotFontSizeKey("power", setting.textSlot) then return "power" end
end
function Own.SlotSize(scope, kind, key, db)
    local group = scope:match("^gf_(.+)")
    if group then return M.EditorSpecs.GroupSlotSize(group, kind, key, db) end
    return M.EditorSpecs.UnitSlotSize(scope, kind, key, db)
end
function Own.Holds(scope)
    if M.UnitEditorOverrides.OwnsAny(scope) then return true end
    for _, of in pairs(Valued(scope)) do
        if of.map.value(scope, of.field) == "own" then return true end
    end
    if not Valid() then return false end
    local frame = scope:match("^gf_(.+)") or scope
    for key, entry in pairs(cache) do
        for _, owner in ipairs(type(key) ~= "string" and entry.owned or EMPTY) do
            if owner.scope == frame then return true end
        end
    end
    return false
end
function Own.Back(settings, scope)
    if M.BlockCombatAction() then return false end
    local work, font = {}, false
    for _, setting in ipairs(settings) do
        if Own.Side(setting, scope) then
            work[#work + 1] = setting
            font = font or Own.Of(setting, scope).kind == "font"
        end
    end
    if not work[1] then return false end
    -- A font override's step keeps that frame's text settings (UnitEditorOverrides: as its Use All frames did).
    M.RunWithHistory(M.Tr("Use All frames"), "framedefaults:back:" .. scope, function()
        for _, setting in ipairs(work) do
            local of = Own.Of(setting, scope)
            if of.pushed then M.FrameDefaults.Project(of.pushed, Own.Value(of.pushed), true, setting.savedKey)
            elseif of.map then of.map.use(scope, of.field)
            else M.UnitEditorOverrides.UseAllFrames(scope, of.kind, of.field) end
        end
    end, font and scope or nil)
    return true
end

------------------------------------------------------------------ slices
-- After the page opens, one slice per frame while All frames stays the open page; nothing runs or waits while it is closed.
local SLICE = 10
Own.SLICE = SLICE
local queue, head, task, onDone = {}, 1, nil, nil
local function Open() return M.activeKey == "frame_defaults" and M.frame ~= nil and M.frame:IsShown() end
function Own.Stop()
    if task then task:Cancel() end
    task, onDone, head = nil, nil, 1
    for i = #queue, 1, -1 do queue[i] = nil end
end
local function Slice()
    task = nil
    if not Open() then return Own.Stop() end
    if Valid() then
        local budget = SLICE
        while budget > 0 and queue[head] do
            local key = queue[head]
            head = head + 1
            if not cache[key] then
                cache[key], generation = Compute(key), generation + 1
                budget = budget - (type(key) == "string" and 0.2 or 1)
            end
        end
    end
    if queue[head] then
        task = M.MenuTimer.After(0, Slice)
        return
    end
    local done = onDone
    Own.Stop()
    if done then done() end
end
function Own.Warm(settings, done)
    if not Open() then return end
    -- A slice the menu's close (or combat) cancelled never runs: its queue goes with it.
    if not (task and task.active) then Own.Stop() end
    for _, setting in ipairs(settings) do
        local key = KeyOf(setting)
        if key then queue[#queue + 1] = key end
    end
    onDone = done or onDone
    if not task then task = M.MenuTimer.After(0, Slice) end
end
function Own.Busy() return task ~= nil and task.active == true end
-- A list row asks on every paint: the count is kept per list until an entry is dropped or learned.
local counted, countedAt = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
function Own.StepCount(settings)
    if not Valid() then return nil end
    if countedAt[settings] == generation then return counted[settings] end
    local seen, count = {}, 0
    for _, setting in ipairs(settings) do
        local key = KeyOf(setting)
        local entry = key and cache[key]
        if key and not entry then
            count = nil
            break
        end
        for _, frame in ipairs(entry and entry.owned or EMPTY) do
            if not seen[frame.scope] then seen[frame.scope], count = true, count + 1 end
        end
    end
    counted[settings], countedAt[settings] = count, generation
    return count
end
