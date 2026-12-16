-- Small pictures of one frame as a profile draws it: the runtime's own unit scene (GF.NewPreviewScene), compiled from
-- the given profile, so texture, colour rule, shape, border, portrait and texts come from the runtime resolvers and
-- painters. Buffs, debuffs and status icons are left out. Cold path: painted when its window opens and after a change.
local _, MSUF = ...
local FILE = "Shell/Menu2/MSUF_Menu2_FramePicture.lua"
local M = MSUF.MSUF2
local FramePicture = {}
M.FramePicture = FramePicture

local WHITE = "Interface\\Buttons\\WHITE8X8"
local CAST_GAP, CAST_HEIGHT = 3, 4
local HP_MAX = 100000
-- The elements a picture shows: the bars, portrait, border and name and health text.
local MASK = { Health = true, TempMaxHealth = true, Power = true, Portrait = true, Borders = true, Text = true,
    NameText = true, HealthText = true, Alpha = true }
local GROUP_KINDS = { party = true, raid = true, mythicraid = true }
-- Sample names and health of each frame, as in the pictures.
local SAMPLES = {
    player = { name = "Mapko", hp = 0.78 }, target = { name = "Hogger", hp = 1 }, focus = { name = "Anduin", hp = 0.72 },
    boss = { name = "Ragnaros", hp = 0.64 }, targettarget = { name = "Thrynn", hp = 0.88 },
    focustarget = { name = "Hogger", hp = 0.55 }, pet = { name = "Wolf", hp = 0.95 }, pettarget = { name = "Boar", hp = 0.40 },
    arena = { name = "Valeera", hp = 0.60 },
    -- Not a priest: a white class bar on a light card reads as an empty block.
    party = { name = "Sylvia", hp = 0.35, player = true, class = "HUNTER", reaction = "friendly" },
    raid = { name = "Kazzara", hp = 0.60, player = true, class = "PALADIN", reaction = "friendly" },
    mythicraid = { name = "Kazzara", hp = 0.60, player = true, class = "PALADIN", reaction = "friendly" },
}
-- A picture's sample: no auras, leader, raid mark or combat; fields the sample sets itself stay.
local function Prepare(sample)
    if sample.hpMax == nil then sample.hpMax = HP_MAX end
    if sample.omitUnitAuras == nil then sample.omitUnitAuras = true end
    if sample.leader == nil then sample.leader = false end
    if sample.combat == nil then sample.combat = false end
    return sample
end
for _, sample in pairs(SAMPLES) do Prepare(sample) end
-- A group picture is a unit scene standing for this token; its spec is the group's own.
local GROUP_STAND_IN = "targettarget"

local function Profile(db) return db or M.EnsureDB() end

-- The live GF.GetConf, restored if a compile under another profile raised half way (heals on the next paint and hide).
local liveGetConf
local function HealGetConf()
    local GF = MSUF.GF
    if liveGetConf and GF.GetConf ~= liveGetConf then GF.GetConf = liveGetConf end
end
-- The group resolvers read their settings by kind through GF.GetConf; for one compile they read `conf`.
local function CompileGroupSpec(kind, db)
    local GF = MSUF.GF
    if not db then return GF.CompileSpecFromConf(kind, GF.GetConf(kind)) end
    local key = GF.GetConfigDBKey(kind)
    local conf = type(db[key]) == "table" and db[key] or GF.GetConf(kind)
    liveGetConf = liveGetConf or GF.GetConf
    HealGetConf()
    GF.GetConf = function(asked)
        if GF.GetConfigDBKey(asked) == key then return conf end
        return liveGetConf(asked)
    end
    local spec = GF.CompileSpecFromConf(kind, conf)
    GF.GetConf = liveGetConf
    return spec
end

-- The painters and global getters read MSUF_DB (bar textures, fonts, tints, bar shape): while a picture of another
-- profile paints, MSUF_DB is that profile. A paint that raised half way is healed on the next paint and hide.
local liveDB
local function HealDB()
    if not liveDB then return end
    MSUF_DB, liveDB = liveDB, nil
    -- Hot code reads the shared settings cache without asking: build it again for the live profile.
    MSUF.UF.Config.GetSettingsCache()
end
local function UseDB(db)
    if db and db ~= MSUF_DB then liveDB, MSUF_DB = MSUF_DB, db end
end

local function CompileSpec(scope, db, out)
    if GROUP_KINDS[scope] then return CompileGroupSpec(scope, db) end
    local unit = MSUF.UF.UnitScene.Normalize(scope)
    return unit and MSUF.UF.Config.CompileSpec(unit, out, false, Profile(db))
end

local function CastbarShown(scope, db)
    local fields = M.UnitPage.CASTBAR_FIELDS[scope]
    local general = Profile(db).general
    return fields ~= nil and general ~= nil and general[fields.enable] ~= false
end

local sizeSpec = {}
--- The frame's own size in a profile (nil db: the active one), its castbar line included, and the frame's height without
--- it; nil when the client has no such frame. Also the compiled spec (kept until the next call).
function FramePicture.Size(scope, db)
    local spec = CompileSpec(scope, db, sizeSpec)
    if not spec then return nil end
    return spec.width, spec.height + (CastbarShown(scope, db) and CAST_GAP + CAST_HEIGHT or 0), spec.height, spec
end
--- How far an attached portrait reaches out of the frame on the left and on the right (Size's spec and frame height),
--- its X offset included: a left portrait hangs off the frame's left edge, a right one off its right edge.
function FramePicture.PortraitOutside(spec, height)
    local p = spec and spec.portrait
    if not (p and p.enabled == true and (p.placement or "ATTACHED") == "ATTACHED") then return 0, 0 end
    local width, x, frameW = tonumber(p.width) or tonumber(p.size) or height, tonumber(p.x) or 0, tonumber(spec.width) or 0
    local from = p.side == "RIGHT" and frameW + x or x - width
    return math.max(0, -from), math.max(0, from + width - frameW)
end
local PortraitOutside = FramePicture.PortraitOutside

local Picture = {}

local function SceneFor(self, scope)
    local units = self.root.units
    local scene = units[scope]
    if scene then return scene end
    local isGroup = GROUP_KINDS[scope]
    local UnitScene = MSUF.UF.UnitScene
    local unit = UnitScene.Normalize(isGroup and GROUP_STAND_IN or scope)
    if not unit or isGroup and not M.SupportsFrameScope(scope) then return nil end
    -- Keyed by scope, not by unit token as SceneRoot:Unit keys them: a group picture and a Target of target picture
    -- are two scenes. The root still conceals them in combat and repaints them after it.
    scene = UnitScene.New(self.root, unit, SAMPLES[scope])
    units[scope] = scene
    scene.elementMask = MASK
    local picture = self
    function scene:Compile()
        local db = picture.db
        local frame = self:Frame()
        self.spec = CompileSpec(scope, db, self.spec)
        local conf = self.spec and (isGroup and Profile(db)[MSUF.GF.GetConfigDBKey(scope)] or Profile(db)[self.spec.key])
        frame._msufRUFDirectionConfig, frame._msufRUFScopeGroup = conf, isGroup or nil
        return self.spec
    end
    return scene
end

local function PaintCastbar(self, scope, db, frame)
    local cast = self.cast
    if not CastbarShown(scope, db) then
        cast:Hide()
        return
    end
    local general = Profile(db).general
    cast:SetStatusBarTexture(MSUF.Require("MSUF_GetCastbarTexture", FILE)(general))
    local r, g, b = MSUF.Castbars.Utils.GetInterruptibleCastColor(general)
    cast:SetStatusBarColor(r or 0, g or 0.9, b or 0.8, 1)
    cast:ClearAllPoints()
    cast:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -CAST_GAP)
    cast:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -CAST_GAP)
    cast:Show()
end

--- Paints scope as db draws it (nil: the active profile). Without scale the frame fits its box and is never enlarged.
--- sample (optional): who the frame shows (name, hp, class, ...); nil shows the scope's own sample.
function Picture:Paint(scope, db, scale, sample)
    HealGetConf()
    HealDB()
    self.scope, self.db, self.scale, self.sample = scope, db, scale, sample
    if M.IsConfigCombatLocked() then return false end
    local scene = SceneFor(self, scope)
    for key, other in pairs(self.root.units) do
        if key ~= scope and other.want then other:Hide() end
    end
    if not scene then
        self.cast:Hide()
        return false
    end
    UseDB(db)
    local width, height, frameH, spec = FramePicture.Size(scope, db)
    -- A fitted picture fits frame and attached portrait into the box together, centred; a given scale keeps the frame
    -- where its caller laid it out.
    local left, right = 0, 0
    if not scale then
        left, right = PortraitOutside(spec, frameH)
        local boxW, boxH = self:GetWidth(), self:GetHeight()
        scale = math.min(1, boxW / math.max(1, width + left + right), boxH / math.max(1, height))
    end
    self.body:SetScale(math.max(0.05, scale))
    if not self.root:IsActive() then self.root:Activate() end
    local want = sample and Prepare(sample) or SAMPLES[scope]
    if scene.override ~= want then scene:SetSample(want, true) end
    -- The scene's text, border and icon levels count from its base: above the picture, so a popup high in its strata
    -- does not draw over them.
    scene.level = self.body:GetFrameLevel() + 1
    scene.want = true
    scene:Show()
    local frame = scene:Frame()
    frame:ClearAllPoints()
    -- Centred with the castbar line under it.
    frame:SetPoint("CENTER", self.body, "CENTER", (left - right) / 2, (height - frame:GetHeight()) / 2)
    frame._msufScenePlaced = true
    PaintCastbar(self, scope, db, frame)
    HealDB()
    return true
end

--- Grey for "nothing to copy".
function Picture:SetMuted(muted)
    self:SetAlpha(muted and 0.4 or 1)
end

--- Stops the picture's scene (it listens to config changes while active) and lets go of the private profile it drew;
--- its hide does this too. The next Paint draws again.
function Picture:Rest()
    HealGetConf()
    HealDB()
    self.root:Deactivate()
    self.db = nil
end

--- A plain frame (no mouse) of the given box size; Paint draws into it.
function FramePicture.Create(parent, width, height)
    local picture = CreateFrame("Frame", nil, parent)
    picture:SetSize(width, height)
    picture:EnableMouse(false)
    for key, fn in pairs(Picture) do picture[key] = fn end
    local body = CreateFrame("Frame", nil, picture)
    body:SetSize(1, 1)
    body:SetPoint("CENTER")
    picture.body = body
    -- A config write repaints what the picture showed; the root asks only while it is active (the picture shown).
    picture.root = MSUF.GF.NewPreviewScene(body, function()
        if picture.scope and picture:IsVisible() then picture:Paint(picture.scope, picture.db, picture.scale, picture.sample) end
    end)
    local cast = CreateFrame("StatusBar", nil, body)
    cast:SetHeight(CAST_HEIGHT)
    cast:SetMinMaxValues(0, 1)
    cast:SetValue(0.6)
    cast:SetStatusBarTexture(WHITE)
    local back = cast:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.55)
    cast:Hide()
    picture.cast = cast
    picture:SetScript("OnHide", picture.Rest)
    return picture
end
