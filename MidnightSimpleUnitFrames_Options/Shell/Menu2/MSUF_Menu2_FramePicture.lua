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
local GROUP_KINDS = { party = true, raid = true, mythicraid = true, priority = true }
-- Sample names and health of each frame, as in the pictures.
local SAMPLES = {
    player = { name = "Mapko", hp = 0.78 }, target = { name = "Hogger", hp = 1 }, focus = { name = "Anduin", hp = 0.72 },
    boss = { name = "Ragnaros", hp = 0.64 }, targettarget = { name = "Thrynn", hp = 0.88 },
    focustarget = { name = "Hogger", hp = 0.55 }, pet = { name = "Wolf", hp = 0.95 }, pettarget = { name = "Boar", hp = 0.40 },
    arena = { name = "Valeera", hp = 0.60 },
    -- Not a priest: a white class bar on a light card reads as an empty block.
    party = { name = "Sylvia", hp = 0.35, player = true, class = "HUNTER", reaction = "friendly" },
    raid = { name = "Kazzara", hp = 0.60, player = true, class = "PALADIN", reaction = "friendly" },
    priority = { name = "Sylvia", hp = 0.35, player = true, class = "HUNTER", reaction = "friendly" },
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
-- A paint or compile that raised must not leave another profile in MSUF_DB until a logout saves it: heal next frame too.
local healQueued
local function HealNextFrame()
    if healQueued then return end
    healQueued = true
    M.MenuTimer.After(0, function()
        healQueued = nil
        HealGetConf()
        HealDB()
    end)
end
local function UseDB(db)
    if db and db ~= MSUF_DB then
        liveDB, MSUF_DB = MSUF_DB, db
        HealNextFrame()
    end
end

local PictureSpec
local function CompileSpec(scope, db, out, baseKind)
    if scope == "priority" then
        local gf = MSUF.GF
        local kind = baseKind or gf.GetPriorityBaseKind() or "party"
        local conf = db and db.gf_priority or gf.GetPriorityConf()
        local base = db and CompileGroupSpec(kind, db) or PictureSpec(kind)
        local width, height = gf.ResolvePriorityFrameSize(conf, base.width, base.height)
        return gf.ComputeFrameOverlay(kind, "TANK", {
            base = base, conf = Profile(db)[gf.GetConfigDBKey(kind)], priority = conf,
            width = width, height = height,
        })
    end
    if GROUP_KINDS[scope] then return CompileGroupSpec(scope, db) end
    local unit = MSUF.UF.UnitScene.Normalize(scope)
    -- Bar only: a picture shows no auras, and compiling them would leave this profile's in the live aura cache.
    return unit and MSUF.UF.Config.CompileSpec(unit, out, true, Profile(db))
end

-- The size pass, the pictures and Priority's base read the same live spec. A left-aligned group sample only lays its
-- own text fields over it. Private profiles always compile in their own output table.
local sizeSlots = { live = {}, other = {}, left = {} }
local function Slot(slots, scope)
    local slot = slots[scope]
    if not slot then
        slot = { out = {} }
        slots[scope] = slot
    end
    return slot
end

-- The number of the live spec's last compile; nil when it has to compile again. No stamp: a write may be unannounced.
local compiles, applies = 0, 0
local function LiveRevision(scope)
    local slot, apply, history = sizeSlots.live[scope], MSUF.ApplyService, MSUF.History
    if slot and slot.spec and slot.applies == applies and slot.stamp and apply and history and not history.IsHistoryWriteOpen()
        and slot.stamp == apply.writeSerial and slot.profile == M.EnsureDB() and slot.serial == MSUF.UF.Config.serial
        and (scope ~= "priority" or slot.baseKind == (MSUF.GF.GetPriorityBaseKind() or "party")) then
        return slot.revision
    end
end

local function LeftSpec(scope, base, revision)
    if not base.text then return base end
    local slot = Slot(sizeSlots.left, scope)
    if slot.revision ~= revision then
        slot.revision = revision
        slot.spec = setmetatable({ text = setmetatable({ nameAnchor = "LEFT", nameX = 3 }, { __index = base.text }) },
            { __index = base })
    end
    return slot.spec
end

function PictureSpec(scope, db, leftName)
    if db then return CompileSpec(scope, db, Slot(sizeSlots.other, scope).out) end
    local slot = Slot(sizeSlots.live, scope)
    if not LiveRevision(scope) then
        local apply, history = MSUF.ApplyService, MSUF.History
        local stamp = apply and history and not history.IsHistoryWriteOpen() and apply.writeSerial or nil
        local profile, serial = M.EnsureDB(), MSUF.UF.Config.serial
        local baseKind = scope == "priority" and (MSUF.GF.GetPriorityBaseKind() or "party") or nil
        slot.spec = nil
        slot.spec = CompileSpec(scope, nil, slot.out, baseKind)
        compiles = compiles + 1
        slot.stamp, slot.profile, slot.serial = stamp, profile, serial
        slot.baseKind, slot.revision, slot.applies = baseKind, compiles, applies
    end
    return leftName and slot.spec and LeftSpec(scope, slot.spec, slot.revision) or slot.spec
end

local function CastbarShown(scope, db)
    if not M.UnitPage.CASTBAR_FIELDS[scope] then return false end
    local profile = Profile(db)
    local disabled = scope == "player" and profile.player and profile.player.enabled == false
    return profile.general and MSUF.Castbars.Backend.Resolve(scope, profile.general, disabled) == "MSUF"
end

--- Size including the castbar, height without it, and a read-only spec. Nil for an unsupported frame.
function FramePicture.Size(scope, db)
    local spec = PictureSpec(scope, db)
    if not spec then return nil end
    return spec.width, spec.height + (CastbarShown(scope, db) and CAST_GAP + CAST_HEIGHT or 0), spec.height, spec
end
-- The shaped ring always straddles the rim. Only straight edges can be drawn inside.
local function PortraitBorder(p)
    local border = p.border
    if p.shape == "BLIZZARD" then
        if MSUF.Client.IsVanilla then return MSUF.UF.elements.Portrait.RingInflation(p, p, 2) end
        return 0, 0
    end
    if not border or not border.style or border.style == "NONE" then return 0, 0 end
    local thickness = math.max(1, tonumber(border.thickness) or 2)
    if border.art == "RELIEF" then return MSUF.UF.elements.Portrait.RingInflation(p, p, thickness) end
    if border.fill and (p.shape or "SQUARE") == "SQUARE" then return 0, 0 end
    return thickness, thickness
end

--- Attached portrait overflow beyond the frame's left, right, top and bottom edges, including offsets.
function FramePicture.PortraitOutside(spec, height)
    local p = spec and spec.portrait
    if not (p and p.enabled == true and (p.placement or "ATTACHED") == "ATTACHED") then return 0, 0, 0, 0 end
    local width, x, frameW = tonumber(p.width) or tonumber(p.size) or height, tonumber(p.x) or 0, tonumber(spec.width) or 0
    local from = p.side == "RIGHT" and frameW + x or x - width
    local padX, padY = PortraitBorder(p)
    local extra = ((tonumber(p.height) or tonumber(p.size) or height) - height) / 2 + padY
    -- Attached portraits centre on the health bar. Health.Layout reserves embedded power first, then the name strip.
    local power, bottom = spec.power, 0
    if power and power.enabled == true and power.embed ~= false and power.detached ~= true then
        bottom = math.max(0, tonumber(power.height) or 3)
    end
    local top = math.max(0, math.min(tonumber(spec.health and spec.health.topInset) or 0, height - bottom - 1))
    local y = (tonumber(p.y) or 0) + (bottom - top) / 2
    return math.max(0, padX - from), math.max(0, from + width + padX - frameW), math.max(0, extra + y), math.max(0, extra - y)
end
local PortraitOutside = FramePicture.PortraitOutside

-- Use the power element's resolved size (including synced widths and orbs) and its actual preview anchor.
local function FitPicture(picture, frame, width, height, left, right, top, bottom, pad)
    local bar = frame.targetPowerBar
    if bar and bar._msufDetached and bar:IsShown() then
        local point, parent, _, x, y = bar:GetPoint(1)
        if parent == frame then
            local w = bar:GetWidth()
            local start = x + (point == "TOPLEFT" and 0 or (width - w) / 2)
            left, right = math.max(left, pad - start), math.max(right, start + w + pad - width)
            top, bottom = math.max(top, y + pad - height), math.max(bottom, bar:GetHeight() - y + pad)
        end
    end
    local scale = math.min(1, picture:GetWidth() / math.max(1, width + left + right),
        picture:GetHeight() / math.max(1, height + top + bottom))
    -- A box not laid out yet is 0 wide. Its layout paints again once it has a size.
    picture.body:SetScale(scale > 0 and scale or 0.05)
    return (left - right) / 2, (bottom - top) / 2
end

local Picture = {}

local counting = false
local function ScreenHeight()
    return GetPhysicalScreenSize and select(2, GetPhysicalScreenSize()) or nil
end
-- Whether the picture's last complete paint still is what Paint would draw now.
local function Kept(self, scope, sample, scale, offsetY)
    local last = self.last
    if not counting or not last.revision or last.scope ~= scope or last.sample ~= sample or last.scale ~= scale
        or last.offsetY ~= offsetY or last.level ~= self.body:GetFrameLevel()
        or last.revision ~= LiveRevision(scope) then return false end
    if not scale and (last.width ~= self:GetWidth() or last.height ~= self:GetHeight()) then return false end
    return last.screen == ScreenHeight() and last.screenScale == UIParent:GetEffectiveScale()
end
local function Keep(self, scope, sample, scale, offsetY)
    local last = self.last
    last.revision = LiveRevision(scope)
    last.scope, last.sample, last.scale, last.offsetY = scope, sample, scale, offsetY
    last.level, last.width, last.height = self.body:GetFrameLevel(), self:GetWidth(), self:GetHeight()
    last.screen, last.screenScale = ScreenHeight(), UIParent:GetEffectiveScale()
end

-- A single profile apply publishes many CONFIG_APPLIED notifications. Share one next-frame
-- callback across the visible pictures. A direct paint (look click) already consumes the request.
local pending, flushing, scheduled = {}, {}, false
local function FlushPictures()
    scheduled = false
    pending, flushing = flushing, pending
    for picture in pairs(flushing) do
        flushing[picture] = nil
        if picture.root:IsActive() and picture:IsVisible() then
            picture:Paint(picture.scope, picture.db, picture.scale, picture.sample)
        end
    end
end
local function RequestPicture(picture)
    if not picture.scope or pending[picture] or not picture:IsVisible() then return end
    pending[picture] = true
    if scheduled then return end
    scheduled = M.MenuTimer.After(0, FlushPictures)
    if not scheduled then pending[picture] = nil end
end

-- Share subscriptions across the pictures. Remember applies between tab
-- visits only for the open menu session. Quiesce invalidates all pictures.
local LISTENER = "MSUF2.FramePicture"
local showing = {}
local function RequestShown()
    for picture in pairs(showing) do RequestPicture(picture) end
end
local function OnConfig()
    applies = applies + 1
    RequestShown()
end
local function OnCombat()
    for picture in pairs(showing) do picture.root.onCombat() end
end
local function Listen(picture)
    local bus = MSUF.EventBus
    if not counting then counting = bus:Register("CONFIG_APPLIED", LISTENER, OnConfig) end
    if not next(showing) then
        bus:Register("PLAYER_REGEN_ENABLED", LISTENER, RequestShown)
        bus:Register("PLAYER_REGEN_DISABLED", LISTENER, OnCombat)
    end
    showing[picture] = true
end
local function Unlisten(picture)
    if not showing[picture] then return end
    showing[picture] = nil
    if next(showing) then return end
    MSUF.EventBus:Unregister("PLAYER_REGEN_ENABLED", LISTENER)
    MSUF.EventBus:Unregister("PLAYER_REGEN_DISABLED", LISTENER)
end

M.MenuRuntime:SetQuiesceSettler(LISTENER, function()
    -- The runtime has already cancelled both timer handles.
    scheduled = false
    if healQueued then
        healQueued = nil
        HealGetConf()
        HealDB()
    end
    for picture in pairs(showing) do picture:Rest() end
    if counting then
        MSUF.EventBus:Unregister("CONFIG_APPLIED", LISTENER)
        counting = false
        applies = applies + 1
    end
end)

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
    local private
    function scene:Compile()
        local db = picture.db
        local frame = self:Frame()
        local leftName = isGroup and picture.sample and picture.sample.leftName
        if db then
            -- Never pass a shared live spec as the compiler's mutable output.
            self.spec = CompileSpec(scope, db, private and self.spec or nil)
            private = true
            if leftName and self.spec and self.spec.text then
                self.spec.text.nameAnchor, self.spec.text.nameX = "LEFT", 3
            end
        else
            private = nil
            self.spec = PictureSpec(scope, nil, leftName)
        end
        local conf = self.spec and Profile(db)[self.spec.key]
        frame._msufRUFDirectionConfig, frame._msufRUFScopeGroup = conf, isGroup or nil
        return self.spec
    end
    return scene
end

local function CastColor(scope, general, class)
    if scope == "player" and general.playerCastbarOverrideEnabled then
        local r, g, b
        if general.playerCastbarOverrideMode == "CUSTOM" then
            r, g, b = tonumber(general.playerCastbarOverrideR), tonumber(general.playerCastbarOverrideG),
                tonumber(general.playerCastbarOverrideB)
        elseif class then
            r, g, b = MSUF.Require("MSUF_GetClassBarColor", FILE)(class)
        end
        if r and g and b then return r, g, b end
    end
    return MSUF.Castbars.Utils.ResolveCastbarColors(scope, general)
end

local function PaintCastbar(self, scope, db, frame)
    local cast = self.cast
    if not CastbarShown(scope, db) then
        cast:Hide()
        return
    end
    local general = Profile(db).general
    cast:SetStatusBarTexture(MSUF.Require("MSUF_GetCastbarTexture", FILE)(general))
    -- Pictures can use another profile while the live castbar cache still belongs to the active one.
    local reverse = general.castbarFillDirection == "RTL"
    if scope == "target" and general.castbarOpositeDirectionTarget == true then reverse = not reverse end
    cast:SetReverseFill(reverse)
    local r, g, b = CastColor(scope, general, frame._msufPortraitSampleClass)
    cast:SetStatusBarColor(r, g, b, 1)
    cast:ClearAllPoints()
    cast:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -CAST_GAP)
    cast:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -CAST_GAP)
    cast:Show()
end

--- Paints scope as db draws it (nil: the active profile). Without scale the frame fits its box and is never enlarged.
--- sample (optional): who the frame shows (name, hp, class, ...); nil shows the scope's own sample.
--- The second result is true when the picture came back as it was last painted (never for another profile).
function Picture:Paint(scope, db, scale, sample, offsetY)
    HealGetConf()
    HealDB()
    self.scope, self.db, self.scale, self.sample = scope, db, scale, sample
    if M.IsConfigCombatLocked() then return false end
    pending[self], flushing[self] = nil, nil
    local scene = SceneFor(self, scope)
    for key, other in pairs(self.root.units) do
        if key ~= scope and other.want then other:Hide() end
    end
    if not scene then
        self.cast:Hide()
        return false
    end
    UseDB(db)
    local width, height, frameH, spec
    if not scale or not offsetY then
        width, height, frameH, spec = FramePicture.Size(scope, db)
        offsetY = (height - frameH) / 2
    end
    local want = sample and Prepare(sample) or SAMPLES[scope]
    local kept = not db and Kept(self, scope, want, scale, offsetY)
    if not self.root:IsActive() then
        -- Activation replays wanted scenes. Paint once, after installing this picture's sample and level.
        scene.want = nil
        self.root:Activate()
        Listen(self)
    end
    if kept and scene:Reveal() then
        PaintCastbar(self, scope, nil, scene:Frame())
        return true, true
    end
    self.last.revision = nil
    local left, right, top, bottom, pad
    if scale then
        self.body:SetScale(math.max(0.05, scale))
    else
        left, right, top, bottom = PortraitOutside(spec, frameH)
        bottom = math.max(height - frameH, bottom)
        local power = spec and spec.power
        pad = math.max(1, tonumber(power and power.detachedOutline) or 0, tonumber(power and power.borderThickness) or 0)
    end
    if scene.override ~= want then scene:SetSample(want, true) end
    -- The scene's text, border and icon levels count from its base: above the picture, so a popup high in its strata
    -- does not draw over them.
    scene.level = self.body:GetFrameLevel() + 1
    local painted = scene:Show()
    local frame = scene:Frame()
    local x, y = 0, offsetY
    if not scale then x, y = FitPicture(self, frame, width, frameH, left, right, top, bottom, pad) end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", self.body, "CENTER", x, y)
    frame._msufScenePlaced = true
    PaintCastbar(self, scope, db, frame)
    HealDB()
    if painted and not db then Keep(self, scope, want, scale, offsetY) end
    return true
end

--- Moves the sample with an owner's clock (SceneRoot:SetClock). The next Paint draws the static sample again.
function Picture:SetClock(elapsed, noRefresh)
    self.last.revision = nil
    self.root:SetClock(elapsed, noRefresh)
end

--- Grey for "nothing to copy".
function Picture:SetMuted(muted)
    self:SetAlpha(muted and 0.4 or 1)
end

--- Stops the picture's scene (it listens to config changes while active) and lets go of the private profile it drew;
--- its hide does this too. The next Paint shows it again, and draws it only when something changed.
function Picture:Rest()
    HealGetConf()
    HealDB()
    pending[self], flushing[self] = nil, nil
    self.root:Deactivate()
    Unlisten(self)
    self.db = nil
end

--- A plain frame (no mouse) of the given box size; Paint draws into it.
function FramePicture.Create(parent, width, height)
    local picture = CreateFrame("Frame", nil, parent)
    picture:SetSize(width, height)
    picture:EnableMouse(false)
    picture.last = {}
    for key, fn in pairs(Picture) do picture[key] = fn end
    local body = CreateFrame("Frame", nil, picture)
    body:SetSize(1, 1)
    body:SetPoint("CENTER")
    picture.body = body
    -- A config write repaints what the picture shows (Listen).
    picture.root = MSUF.GF.NewPreviewScene(body, false)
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
