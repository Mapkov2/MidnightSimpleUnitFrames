--- Reused config snapshots. Profile writes stay at apply/backend boundaries.
local _, MSUF = ...
local Castbars = MSUF.Require("MSUF", "Castbars/MSUF_CastbarConfig.lua").Castbars
local Config, Backend = Castbars.Config, Castbars.Backend
local PublicAPI = Castbars.PublicAPI
local KINDS = { "player", "target", "focus", "boss", "arena" }
local TIME_KEYS = {
    player = "showPlayerCastTime", target = "showTargetCastTime", focus = "showFocusCastTime",
    boss = "showBossCastTime", arena = "showArenaCastTime",
}
local TARGET_KEYS = {
    player = "castbarPlayerShowTargetName",
    target = "castbarTargetShowTargetName", focus = "castbarFocusShowTargetName",
    boss = "showBossCastTargetName", arena = "showArenaCastTargetName",
}
local general = {}
Config.DB = {}
Config.records = {}
Config.revisions = { style = 1, time = 1, texture = 1 }
Config.styleRevision, Config.timeRevision, Config.textureRevision = 1, 1, 1
Config.revision = 1
Config.playerFrameDisabled = false
local compiledRevision = 0

local GLOW_KEYS = {
    player = "castbarPlayerGlowMode", target = "castbarTargetGlowMode", focus = "castbarFocusGlowMode",
    boss = "bossCastGlowMode", arena = "arenaCastGlowMode",
}

for index = 1, #KINDS do
    local kind = KINDS[index]
    Config.records[kind] = { unit = {}, general = general, glowKey = GLOW_KEYS[kind], backend = "MSUF", enabled = true, timeEnabled = true }
end
for index = 1, 5 do
    Config.records["boss" .. index] = Config.records.boss
    Config.records["arena" .. index] = Config.records.arena
end

-- Never called at file load: SavedVariables are available only after loading.
-- The SavedVariables root is read by its global name: the profile code
-- reassigns it directly, so no namespace mirror can stand in for it.
function Config.Source(create)
    local db = MSUF_DB
    if not db and create then
        MSUF.Require("MSUF_EnsureDB", "Castbars/MSUF_CastbarConfig.lua")()
        db = MSUF_DB
    end
    if db and create then db.general = db.general or {} end
    return db
end

-- Cold geometry observes public/drag edits without compiling unrelated settings.
function Config.Geometry()
    return MSUF_DB or Config.DB
end

local function Copy(source, target)
    for key in pairs(target) do target[key] = nil end
    if source then
        for key, value in pairs(source) do target[key] = value end
    end
end

function Config.Advance(kind)
    if not kind then return end
    local revisions = Config.revisions
    revisions[kind] = revisions[kind] + 1
    Config.styleRevision = revisions.style
    Config.timeRevision = revisions.time
    Config.textureRevision = revisions.texture
    if kind == "texture" then PublicAPI.Publish("MSUF_CastbarStyleRevision", revisions.texture) end
end

-- Writes invalidate without running readers or holding state across callbacks.
function Config.Invalidate(kind)
    Config.revision = Config.revision + 1
    if kind then Config.Advance(kind) end
end
Config.Refresh = Config.Invalidate

-- Commit the frame preference from a settings apply. A dirty snapshot can be
-- compiled by a cast event while the settings queue is waiting for combat to end.
function Config.SyncPlayerFrameSetting()
    local db = Config.Source()
    local player = db and db.player
    local disabled = player and player.enabled == false or false
    if disabled == Config.playerFrameDisabled then return end
    Config.playerFrameDisabled = disabled
    Config.Invalidate()
end

function Config.GlowEnabled(unit, settings)
    local record = Config.records[unit]
    local mode = record and settings and settings[record.glowKey]
    if mode == "ON" then return true end
    if mode == "OFF" then return false end
    return not settings or settings.castbarShowGlow ~= false
end

-- Reuse every table; a shared snapshot compiles all unit records once per revision.
-- Explicit Compile remains the cold compatibility entry for source-only callers.
function Config.Compile(kind, current)
    if not current then Config.Invalidate(kind) end
    local source = Config.Source()
    Config.sourceGeneral = source and source.general
    Copy(source and source.general, general)
    Copy(source, Config.DB)
    Config.DB.general = source and source.general and general or nil
    Config.playerSpellRank = general.castbarPlayerShowSpellRank == true
    Config.playerTargetName = general.castbarPlayerShowTargetName == true
    Config.fadeEnabled = general.castbarFadeEnabled == true and general.reducedMotion ~= true
    for index = 1, #KINDS do
        local kind = KINDS[index]
        local record = Config.records[kind]
        Copy(source and source[kind], record.unit)
        Config.DB[kind] = source and source[kind] and record.unit or nil
        -- Drag/shake geometry must observe live edits between cold revisions.
        record.geometry = source and source.general or general
        record.backend = Backend.Resolve(kind, general, Config.playerFrameDisabled)
        record.enabled = record.backend == "MSUF"
        record.timeEnabled = general[TIME_KEYS[kind]] ~= false
        local timeFormat = MSUF.Public and MSUF.Public.GetCastbarTimeFormat
        record.timeFormat = timeFormat and timeFormat(kind, general) or "CURRENT"
        record.showTargetName = TARGET_KEYS[kind] and general[TARGET_KEYS[kind]] == true or false
        record.showGlow = Config.GlowEnabled(kind, general)
        record.revision = Config.revision
    end
    Config.ready = true
    compiledRevision = Config.revision
    return Config.DB
end

-- The ordinary read is only a revision comparison after the first access.
function Config.Read(unit)
    if unit then
        local record = Config.records[unit]
        if record and record.revision ~= Config.revision then Config.Compile(nil, true) end
        return record
    end
    if compiledRevision ~= Config.revision then Config.Compile(nil, true) end
    return Config.DB
end

function Config.EnsureSource()
    return Config.Source(true)
end

PublicAPI.Publish("MSUF_CastbarStyleRevision", Config.textureRevision)
