-- The real core OnShow path may consume the following target-change event.
-- Its portrait and elite paint must already describe the newly visible target.
local root, flavor = assert(arg[1]), arg[2] or "Forever"
local state = { identity = "old", guid = "old-guid", classification = "elite", calls = 0 }
local installed = false
local World = dofile(root .. "/tools/tests/health_tick_world.lua")
local w = World.New(root, flavor, { beforeFile = function(_, env)
  if installed then return end
  installed = true
  local guid, isPlayer = env.UnitGUID, env.UnitIsPlayer
  local create = env.CreateFrame
  env.CreateFrame = function(kind, ...)
    local widget = create(kind, ...)
    if kind == "PlayerModel" then
      function widget:SetUnit(unit)
        self.binds = (self.binds or 0) + 1
        if unit == "target" and env.issecretvalue(state.guid) then return false end
        self.identity = state.identity
        return true
      end
    end
    return widget
  end
  env.UnitGUID = function(unit)
    if unit == "target" then return state.guid end
    return guid(unit)
  end
  env.UnitIsPlayer = function(unit)
    if unit == "target" or unit == state.present then return false end
    return isPlayer(unit)
  end
  local exists = env.UnitExists
  env.UnitExists = function(unit) return unit == state.present or exists(unit) end
  env.UnitPowerMax = function() return 5 end
  env.UnitIsVisible = function() return true end
  env.UnitClassification = function()
    state.reads = (state.reads or 0) + 1
    return state.classification
  end
  local inInstance, canAttack = env.IsInInstance, env.UnitCanAttack
  env.IsInInstance = function()
    if state.inside then return true, "raid" end
    if inInstance then return inInstance() end
    return false, "none"
  end
  env.UnitCanAttack = function(unit, other)
    if state.inside and other == "target" then return state.hostile end
    return canAttack and canAttack(unit, other)
  end
  env.SetPortraitTexture = function(texture, unit)
    state.calls = state.calls + 1
    texture.nativePortrait = state.identity
  end
end })
w.env.TotemFrame = false
local UF, frame = w.UF, w.single
local db = UF.Config.GetDB()
db.target.showPortrait, db.target.portraitMode, db.target.portraitRender = true, "LEFT", "2D"
db.target.portraitShape, db.target.portraitBlizzardElite = "BLIZZARD", true
UF.Config.Refresh()
UF.ApplySpec(frame, UF.Config.GetSpec("target"), "MSUF_APPLY", true)
assert(frame.MSUFSpec.portrait.enabled and frame.MSUFSpec.portrait.blizzardElite)
local dragon = assert(frame.MSUFPortraitHolder.blizzElite)
assert(dragon:IsShown())
local onHide, onShow = assert(frame:GetScript("OnHide")), assert(frame:GetScript("OnShow"))
for _, guidKind in ipairs({ "plain", "secret", "missing" }) do
  state.identity, state.classification = "old-" .. guidKind, "elite"
  state.guid = guidKind == "plain" and "old-guid" or guidKind == "secret" and w.Secrets.New("string") or nil
  frame:GetScript("OnEvent")(frame, "PLAYER_TARGET_CHANGED")
  UF.RunLeanIdentity(frame, "MSUF_UNIT_IDENTITY_SOFT")
  UF.RunLeanIdentity(frame, "MSUF_UNIT_IDENTITY_SOFT")
  assert(frame.portrait.nativePortrait == "old-" .. guidKind and frame.portrait._msufPortraitKey ~= nil,
    "old portrait cache was not seeded")
  assert(dragon:IsShown(), "old elite dragon was not seeded")
  frame:Hide()
  onHide(frame)
  state.identity, state.classification = guidKind, "normal"
  state.guid = guidKind == "plain" and "new-guid" or guidKind == "secret" and w.Secrets.New("string") or nil
  state.calls = 0
  frame:Show()
  onShow(frame)
  assert(frame.portrait.nativePortrait == guidKind, "real core OnShow kept old " .. guidKind .. " portrait")
  assert(not dragon:IsShown(), "real core OnShow kept elite dragon")
  local before = state.calls
  frame:GetScript("OnEvent")(frame, "PLAYER_TARGET_CHANGED")
  if guidKind == "plain" then
    assert(state.calls == before, "plain GUID follower must still coalesce")
  end
  assert(frame.portrait.nativePortrait == guidKind)
  assert(not dragon:IsShown())
end
-- Without "Keep enemy dragons in instances" the dragon follows the target between friendly and hostile.
do
  local portrait = UF.elements.Portrait
  local function Listens()
    for _, event in ipairs(portrait.GetEvents(frame, frame.MSUFSpec)) do
      if event == "UNIT_FACTION" then return true end
    end
    return false
  end
  local function Configure(keep, background)
    db.target.portraitDragonInInstances = keep
    db.target.portraitBgEnabled, db.target.portraitBgColorMode = background ~= nil, background or "CUSTOM"
    UF.Config.Refresh()
    UF.ApplySpec(frame, UF.Config.GetSpec("target"), "MSUF_APPLY", true)
  end
  local function Turn(hostile)
    state.hostile = hostile
    frame:GetScript("OnEvent")(frame, "UNIT_FACTION", "target")
    return dragon:IsShown()
  end
  state.inside, state.hostile, state.classification = true, false, "elite"
  Configure(true)
  assert(not Listens(), "the kept dragon listens to reaction changes")
  assert(dragon:IsShown() and Turn(true), "the kept dragon left a hostile target")
  for _, background in ipairs({ false, "REACTION" }) do
    state.hostile = false
    Configure(false, background or nil)
    assert(dragon:IsShown(), "a friendly target lost its dragon")
    assert(Listens(), "the instance rule does not follow a reaction change")
    for _, fight in ipairs({ false, true }) do
      if fight then w.h:EnterCombat() end
      assert(not Turn(true), "the dragon stayed on a target that turned hostile")
      assert(Turn(false), "the dragon stayed away from a target that turned friendly")
      assert(not Turn(w.Secrets.New("boolean")), "a restricted reaction showed the dragon")
      assert(Turn(false))
      if fight then w.h:LeaveCombat() end
    end
  end
  state.inside = false
  assert(Turn(true), "the instance rule reached the open world")
  Configure(nil)
  assert(not Listens())
end
-- A shown boss, arena or pet frame keeps its token while another unit takes it over: each token's own identity event
-- repaints the dragon, not only the ones of target and focus. A cast changes no unit, so it reads no classification.
for _, case in ipairs({ { "boss1", "INSTANCE_ENCOUNTER_ENGAGE_UNIT" }, { "arena1", "ARENA_OPPONENT_UPDATE" }, { "pet", "UNIT_PET" } }) do
  local unit, event = case[1], case[2]
  if w.core.Client.SupportsUnit(unit) then
    local key = unit:gsub("%d", "")
    local conf = db[key]
    conf.enabled, conf.showPortrait, conf.portraitMode, conf.portraitRender = true, true, "LEFT", "2D"
    conf.portraitShape, conf.portraitBlizzardElite, conf.portraitCastSpellIcon = "BLIZZARD", true, true
    UF.Config.Refresh()
    local other = w.env.CreateFrame("Button", "MSUF_" .. unit, w.env.UIParent)
    other.MSUFUnitKey, UF.frames[unit] = unit, other
    UF.AttachFrame(other, { scope = "single" })
    state.present, state.classification = unit, "normal"
    UF.ApplySpec(other, UF.Config.GetSpec(unit), "MSUF_APPLY", true)
    local function Takeover(classification)
      state.classification = classification
      w.h.widgets:AdvanceTime(1)
      w:Fire(other, unit == "pet" and "player" or unit, event)
      -- Boss and arena queue their identity refresh for the next frame.
      local scheduler = w.core.Scheduler.frame
      local nextFrame = scheduler:GetScript("OnUpdate")
      if nextFrame then nextFrame(scheduler, 1 / 60) end
      local shown = other.MSUFPortraitHolder.blizzElite
      return shown and shown:IsShown() and shown._msufDragonAtlas or nil
    end
    assert(not Takeover("normal"), unit .. ": dragon on a normal unit")
    assert(Takeover("elite") == "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold", unit .. ": the elite taking over the token has no dragon")
    assert(Takeover("worldboss") == "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold-Winged", unit .. ": the dragon of the previous unit stayed")
    assert(not Takeover("normal"), unit .. ": the previous unit's dragon stayed on a normal unit")
    local reads = state.reads
    w:Fire(other, unit, "UNIT_SPELLCAST_START")
    w:Fire(other, unit, "UNIT_SPELLCAST_STOP")
    assert(state.reads == reads, unit .. ": a cast read the classification")
  end
end
if flavor == "Mainline" or flavor == "Forever" then
  -- Actual core dispatch, out of combat and outside an instance. A native
  -- refusal would retain the old model. No model/portrait event follows.
  state.identity, state.guid = "self", "self-guid"
  db.target.portraitRender = "3D"
  UF.Config.Refresh()
  UF.ApplySpec(frame, UF.Config.GetSpec("target"), "MSUF_APPLY", true)
  local model = assert(frame.MSUFPortraitHolder.model3D)
  assert(model:IsShown() and model.identity == "self")
  local before = model.binds
  for _, unit in ipairs({ "npc A", "npc B" }) do
    state.identity, state.guid = unit, w.Secrets.New("string")
    w.h.widgets:AdvanceTime(0.016)
    frame:GetScript("OnEvent")(frame, "PLAYER_TARGET_CHANGED")
    assert(not model:IsShown() and model.binds == before and frame.portrait:IsShown()
      and frame.portrait.nativePortrait == unit, "the restricted NPC did not get its current portrait")
  end
  state.identity, state.guid = "another player", "other-guid"
  w.h.widgets:AdvanceTime(0.016)
  frame:GetScript("OnEvent")(frame, "PLAYER_TARGET_CHANGED")
  assert(model:IsShown() and model.identity == "another player" and model.binds == before + 1
    and not frame.portrait:IsShown(), "a readable target did not resume 3D")
end
print("portrait_identity_lifecycle_smoke: ok (" .. flavor .. ", actual loaded core OnShow and target swaps)")
