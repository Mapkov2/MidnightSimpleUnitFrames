-- Exercise the group runtime, real addon frames and the secure-header emulator.
local root, flavor = assert(arg[1]), assert(arg[2])
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local compiledChunks = {}

local function World(zone, raid, partyMode, configure)
  local h = Harness.New(root, flavor, { compiledChunks = compiledChunks, nativeLayout = true, beforeBoot = function(world)
    local env = world.env
    env.IsInInstance = function() return zone ~= "none", zone end
    env.GetInstanceInfo = function() return "Area", zone, zone == "raid" and 14 or 0 end
    local subgroupCount = env.GetNumSubgroupMembers
    env.GetNumSubgroupMembers = function() return world.reportedCompanions or subgroupCount() end
    local name = env.UnitName
    env.UnitName = function(unit)
      if world.pendingName == unit then return nil end
      if world.rosterNames and world.rosterNames[unit] then return world.rosterNames[unit] end
      if raid and zone == "none" and unit == "raid11" and env.UnitExists(unit) then return "Arrival" end
      if unit == (partyMode == "solo" and "party1" or "party2") and env.UnitExists(unit) then return "Arrival" end
      return name(unit)
    end
    local guid, raidInfo = env.UnitGUID, env.GetRaidRosterInfo
    env.UnitGUID = function(unit)
      if world.rosterNames and world.rosterNames[unit] then return "Player-" .. world.rosterNames[unit] end
      return guid(unit)
    end
    env.GetRaidRosterInfo = function(index)
      local unit = world.units[index]
      if world.rosterNames and world.rosterNames[unit] then
        return world.rosterNames[unit], 0, 1, 60, "Warrior", "WARRIOR", nil, true
      end
      return raidInfo(index)
    end
    if raid then
      env.UnitHealth = function() return 81 end
      env.UnitHealthMax = function() return 100 end
      env.UnitPowerType = function() return 0, "MANA" end
      env.UnitPower = function() return 47 end
      env.UnitPowerMax = function() return 100 end
      env.AbbreviateNumbers, env.AbbreviateLargeNumbers, env.BreakUpLargeNumbers = tostring, tostring, tostring
    end
    if configure then configure(world) end
  end })
  for _, kind in ipairs({ "party", "raid" }) do
    local conf = h.GF.GetConf(kind)
    conf.enabled, conf.smallRaidAsParty, conf.preserveRaidGroups, conf.showName = true, false, false, true
  end
  if partyMode == "named" then
    local conf = h.GF.GetConf("party")
    conf.sortMode, conf.playerFirstInRole = "ROLE", true
  end
  if raid then
    local conf = h.GF.GetConf("raid")
    conf.showHPText, conf.textRight = true, "CURRENT"
    conf.powerBarEnabled, conf.powerHeight, conf.powerShowDamager = true, 6, true
    h.GF.SetPowerTextEnabled("raid", true)
    conf.powerTextLeft, conf.powerTextCenter, conf.powerTextRight = "CURRENT", "NONE", "NONE"
  end
  if raid then h:SetRaid(4) elseif partyMode ~= "solo" then h:SetRoster({ "player", "party1" }) end
  h.GF.RefreshAll()
  h:Event("PLAYER_ENTERING_WORLD")
  h:RunDeferred()
  return h
end

local function Visible(frame)
  while frame do
    if not frame:IsShown() then return false end
    frame = frame:GetParent()
  end
  return true
end

local function Rect(frame)
  return table.concat({frame:GetRect()}, ",")
end

local function Ordered(h, header)
  local seen = {}
  for _, child in ipairs(h:Children(header)) do
    if Visible(child) then seen[#seen + 1] = assert(child:GetAttribute("unit")) end
  end
  return table.concat(seen, ",")
end

local function LateDungeonPartyName(option)
  local h = World("party", false)
  local conf = h.GF.GetConf("party")
  conf.sortMode, conf.playerFirstInRole, conf.sortClassPriority = "ROLE", false, false
  conf[option] = true
  h.GF.Rebuild("party")
  h:RunDeferred()
  local header = assert(h.GF.headers.party)
  assert(header:GetAttribute("sortMethod") == "NAMELIST", "custom Party sort should start active")

  h.pendingName = "party2"
  h:SetRoster({ "player", "party1", "party2" })
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  assert(header:GetAttribute("nameList") == nil, "third join published an incomplete Party nameList: " .. option)
  h.pendingName = nil
  h:Event("UNIT_NAME_UPDATE", "party2")
  local visibleOnFirstTurn = false
  h:RunDeferred(nil, function(turn)
    if turn ~= 1 then return end
    local names = header:GetAttribute("nameList")
    local frame = h.GF.FrameForUnit("party2")
    visibleOnFirstTurn = names and names:find("Arrival", 1, true) and frame and Visible(frame)
  end)
  assert(visibleOnFirstTurn and Ordered(h, header) == "player,party1,party2",
    "third member must be visible on the first layout after its name event: " .. option)

  -- A readable name can still acquire its full identity after the first roster snapshot.
  h.rosterNames = { party2 = "Arrival-Realm" }
  h:Event("UNIT_NAME_UPDATE", "party2")
  h:RunDeferred()
  assert(header:GetAttribute("nameList"):find("Arrival-Realm", 1, true) and Visible(assert(h.GF.FrameForUnit("party2"))),
    "a completed list retained the old Party identity")

  h.reportedCompanions = 1
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  assert(header:GetAttribute("nameList") == nil, "stale subgroup count filtered an existing Party token")
  h:EnterCombat()
  h.reportedCompanions = nil
  h:Event("UNIT_NAME_UPDATE", "party2")
  h:RunDeferred()
  assert(header:GetAttribute("nameList") == nil, "late identity changed the frozen dungeon header")
  h:LeaveCombat()
  h:RunDeferred()
  assert(header:GetAttribute("nameList"):find("Arrival-Realm", 1, true), "regen lost custom Party sorting")

  conf.enabled = false
  h.GF.RefreshHeaderLayout("party")
  assert(not h.GF.headers.party, "disabled Party header stayed active")
  conf.enabled = true
  h.pendingName = "party2"
  h.GF.UpdateGroupVisibility()
  assert(h.GF.headers.party == header and not header:GetAttribute("nameList"), "Party header was not restored")
  h.pendingName = nil
  h:Event("UNIT_NAME_UPDATE", "party2")
  h:RunDeferred()
  assert(header:GetAttribute("nameList"), "restoring Party visibility did not resume name updates")

  conf[option] = false
  h.GF.Rebuild("party")
  h:RunDeferred()
  local layouts, refresh = 0, h.GF.RefreshHeaderLayout
  h.GF.RefreshHeaderLayout = function(...)
    layouts = layouts + 1
    return refresh(...)
  end
  h:Event("UNIT_NAME_UPDATE", "party2")
  h:RunDeferred()
  assert(layouts == 0 and not header:GetAttribute("nameList"), "native Party sorting scheduled a layout for a name")
  assert(#h.violations == 0, h.violations[1])
end

local function PartyNameBurst(option)
  local h = World("party", false)
  local gf, conf = h.GF, h.GF.GetConf("party")
  conf.sortMode, conf[option] = "ROLE", true
  h:SetRoster({ "player", "party1", "party2", "party3", "party4" })
  gf.Rebuild("party")
  h:RunDeferred()
  local header = assert(gf.headers.party)
  local initialNames = assert(header:GetAttribute("nameList"))
  h:EnterCombat()
  h:RunDeferred()
  local deferrals, layouts = 0, 0
  local defer, refresh = gf.DeferGroupRuntime, gf.RefreshHeaderLayout
  gf.DeferGroupRuntime = function(...)
    deferrals = deferrals + 1
    return defer(...)
  end
  gf.RefreshHeaderLayout = function(...)
    layouts = layouts + 1
    return refresh(...)
  end
  h.rosterNames = { party2 = "Arrival-Realm" }
  for i = 1, 20 do h:Event("UNIT_NAME_UPDATE", "party" .. ((i - 1) % 4 + 1)) end
  for i = 1, 20 do h:Event("UNIT_NAME_UPDATE", "nameplate1") end
  h:RunDeferred()
  assert(deferrals == 1, option .. ": expected one frozen-roster request, got " .. deferrals)
  assert(layouts == 0 and header:GetAttribute("nameList") == initialNames, "name burst rebuilt the header in combat")
  gf.DeferGroupRuntime, gf.RefreshHeaderLayout = defer, refresh
  h:LeaveCombat()
  h:RunDeferred()
  assert(header:GetAttribute("nameList"):find("Arrival-Realm", 1, true), "regen missed the new Party identity")

  h:EnterCombat()
  h:LeaveCombat()
  h.rosterNames.party2 = "Arrival-Home"
  h:Event("UNIT_NAME_UPDATE", "party2")
  h:RunDeferred()
  assert(header:GetAttribute("nameList"):find("Arrival-Home", 1, true), "quiet combat did not restore name updates")
  assert(#h.violations == 0, h.violations[1])
end

local function FrozenRoster(zone, raidAsParty)
  local raid = zone == "raid"
  local h = World(zone, raid)
  local kind = raid and not raidAsParty and "raid" or "party"
  if raidAsParty then h.GF.GetConf("party").smallRaidAsParty = true end
  local function SetMembers(names)
    local tokens = {}
    h.rosterNames = {}
    for i, name in ipairs(names) do
      local unit = raid and "raid" .. i or (i == 1 and "player" or "party" .. (i - 1))
      tokens[i], h.rosterNames[unit] = unit, name
    end
    if raid then h:SetRaid(#names) else h:SetRoster(tokens) end
    h:Event("GROUP_ROSTER_UPDATE")
  end
  if raid and not raidAsParty then
    SetMembers({"Alpha", "Bravo"})
    h:RunDeferred()
    assert(not h.GF.FrameForUnit("raid3"), "instance raid fixture started with a third visible member")
  end
  SetMembers({"Alpha", "Bravo", "Cora"})
  h:RunDeferred()
  if raid and not raidAsParty then
    local invitee = assert(h.GF.FrameForUnit("raid3"), "missing instance raid invite outside combat")
    local header = assert(h.GF.headers.raid)
    assert(Ordered(h, header) == "raid1,raid2,raid3" and Visible(invitee)
      and invitee:GetWidth() > 0 and invitee:GetHeight() > 0
      and Rect(invitee) ~= Rect(assert(h.GF.FrameForUnit("raid2"))), "instance raid invite failed to lay out before pull")
    for field, value in pairs({nameText = "Cora", hpTextRight = "81", powerTextLeft = "47"}) do
      local region = assert(invitee[field])
      assert(Visible(region) and tostring(region:GetText()) == value, "instance raid invite " .. field .. " missing before pull")
    end
  end
  local priority
  if raidAsParty then
    assert(h.GF.TogglePriorityUnit("raid2"))
    assert(h.GF.TogglePriorityUnit("raid3"))
    h.GF.RefreshAll()
    h:RunDeferred()
    priority = assert(h.GF.headers.priority)
    assert(Ordered(h, priority) == "raid2,raid3", "priority fixture must show both pinned members")
  end
  local header = assert(h.GF.headers[kind])
  local expected = table.concat(h.units, ",")
  assert(Ordered(h, header) == expected, zone .. " fixture has missing slots")
  local original, mutations, nextSlot = {}, {}, 0
  local buttons = h:Children(header)
  local priorityButtons = priority and h:Children(priority)
  local function Watch(frame)
    for _, key in ipairs({"SetPoint", "ClearAllPoints", "SetAllPoints", "SetParent",
        "SetSize", "SetWidth", "SetHeight", "SetScale", "Show", "Hide", "SetShown", "SetAttribute", "ClearAttribute"}) do
      local originalMethod = frame[key]
      if originalMethod then
        frame[key] = function(self, ...)
          local keyName = ...
          if (key ~= "SetAttribute" and key ~= "ClearAttribute") or keyName == "unit" then
            mutations[#mutations + 1] = key
          end
          return originalMethod(self, ...)
        end
      end
    end
  end
  local function Record(frame)
    original[#original + 1] = { frame = frame, rect = Rect(frame), visible = Visible(frame),
      unit = frame:GetAttribute("unit"), parent = frame:GetParent() }
    Watch(frame)
  end
  Record(header)
  for _, child in ipairs(buttons) do
    local unit = child:GetAttribute("unit")
    if unit then
      nextSlot = nextSlot + 1
      Record(child)
      local visual = assert(h.GF.FrameForUnit(unit))
      if visual ~= child then Record(visual) end
    end
  end
  if priority then
    Record(priority)
    for _, child in ipairs(priorityButtons) do Record(child) end
  end
  assert(nextSlot == 3 and Rect(header:GetAttribute("child1")) ~= Rect(header:GetAttribute("child2")),
    "fixture must use distinct native slot coordinates")
  local function CheckPositions(phase)
    assert(header == h.GF.headers[kind] and Ordered(h, header) == expected, zone .. " " .. phase .. " changed slot order")
    for i, child in ipairs(buttons) do assert(header:GetAttribute("child" .. i) == child, phase .. " replaced a button") end
    if priority then
      assert(priority == h.GF.headers.priority and Ordered(h, priority) == "raid2,raid3", phase .. " repacked priority")
      for i, child in ipairs(priorityButtons) do assert(priority:GetAttribute("child" .. i) == child, phase .. " replaced a priority button") end
    end
    for _, slot in ipairs(original) do
      local frame = slot.frame
      assert(Rect(frame) == slot.rect and Visible(frame) == slot.visible and frame:GetParent() == slot.parent
        and frame:GetAttribute("unit") == slot.unit, phase .. " moved, hid, replaced or rebound a slot")
    end
  end
  h:EnterCombat()
  CheckPositions("pull")
  assert(#mutations == 0, "pull repainted protected geometry through " .. tostring(mutations[1]))
  local born, layouts, headers = #h.born, h.headerUpdates, #h.headers
  local geometryCalls = 0
  for _, method in ipairs({"RefreshHeaderLayout", "SetupHeader", "InvalidateLayoutRoster", "ApplyGroupBorder"}) do
    local geometry = h.GF[method]
    h.GF[method] = function(...)
      geometryCalls = geometryCalls + 1
      return geometry(...)
    end
  end
  local function AssertFrozen(phase)
    CheckPositions(phase)
    assert(#mutations == 0, phase .. " performed a protected layout write " .. tostring(mutations[1]))
    assert(#h.born == born and h.headerUpdates == layouts and #h.headers == headers, phase .. " rebuilt a native header")
    assert(geometryCalls == 0, phase .. " invoked group geometry")
  end
  -- A join, a departure with a different member taking its slot, and a reorder
  -- are distinct combat events. A single coalesced final snapshot can miss them.
  for _, roster in ipairs({
      {"Alpha", "Bravo", "Cora", "Delta", "Echo"},
      {"Alpha", "Cora", "Delta", "Echo"},
      {"Alpha", "Echo", "Cora", "Delta"},
  }) do
    SetMembers(roster)
    AssertFrozen("roster event")
    h:Event("UNIT_NAME_UPDATE", h.units[2])
    AssertFrozen("name event")
    h:RunDeferred(nil, nil, function() AssertFrozen("deferred roster or name event") end)
  end
  for i = 1, 8 do
    h:Event("UNIT_HEALTH", h.units[2])
    h:Event("UNIT_POWER_UPDATE", h.units[2], "MANA")
  end
  h:RunDeferred()
  AssertFrozen("ordinary unit updates")
  -- Keep the instance freeze and its pending changes until an unlocked regen.
  h:Event("PLAYER_REGEN_ENABLED")
  assert(h.GF._raidRosterCombatActive and h.GF._instanceRosterFrozen and header._msufRaidRosterFrozen
    and header:GetAttribute("_ignore") and h.GF._pendingGroupRuntime, "locked regen released the instance roster")
  AssertFrozen("locked regen")
  assert(#h.violations == 0, h.violations[1])
  h:LeaveCombat()
  h:RunDeferred()
  assert(not h.GF._instanceRosterFrozen and not header._msufRaidRosterFrozen and not header:GetAttribute("_ignore"),
    "unlocked regen left the instance roster frozen")
  assert(Ordered(h, assert(h.GF.headers[kind])) == table.concat(h.units, ","), "regen failed to reconcile latest slots")
  for _, unit in ipairs(h.units) do
    local frame = assert(h.GF.FrameForUnit(unit))
    assert(Visible(frame) and frame.nameText:GetText() == h.rosterNames[unit], "regen kept stale occupant in " .. unit)
  end
  if priority then
    assert(Ordered(h, assert(h.GF.headers.priority)) == "raid3", "regen retained a departed priority member")
  end
end

local function OpenWorldInvite(partyMode)
  local h = World("none", false, partyMode, function(world)
    world.env.SetPortraitTexture = function(texture, unit) texture.portraitUnit = unit end
  end)
  if partyMode == "solo" then
    local conf = h.GF.GetConf("party")
    conf.portraitMode, conf.portraitRender = "RIGHT", "2D"
    h.GF.Rebuild("party")
    h:RunDeferred()
  end
  local unit = partyMode == "solo" and "party1" or "party2"
  local roster = partyMode == "solo" and {"player", "party1"} or {"player", "party1", "party2"}
  local previous = h.GF.FrameForUnit("party1")
  if partyMode ~= "solo" then assert(previous and Visible(previous), "initial outdoor party member missing") end
  assert(not h.GF.FrameForUnit(unit), "outdoor fixture already contains the newcomer")
  if partyMode == "named" then
    assert(h.GF.headers.party:GetAttribute("nameList"), "outdoor fixture must start on a fixed name list")
  end
  h:EnterCombat()
  if partyMode == "solo" then
    assert(not h.GF.headers.raid and not h.GF._headerPool.raid, "solo combat prepared an unused raid header")
  end
  h:SetRoster(roster)
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  local newcomer = assert(h.GF.FrameForUnit(unit), partyMode .. " outdoor invite missing before regen")
  assert(Visible(newcomer) and newcomer:GetWidth() > 0 and newcomer:GetHeight() > 0,
    "outdoor invite has no visible footprint before regen")
  if previous then
    assert(previous == h.GF.FrameForUnit("party1") and Visible(previous) and Rect(newcomer) ~= Rect(previous),
      "outdoor invite displaced or covered the existing member")
  end
  assert(newcomer.nameText and Visible(newcomer.nameText) and newcomer.nameText:GetText() == "Arrival",
    "newcomer's name missing before regen")
  if partyMode == "solo" then
    assert(Visible(newcomer.MSUFPortraitHolder) and newcomer.portrait.portraitUnit == unit,
      "first invite after a solo pull did not paint the 2D portrait during combat")
    assert(newcomer:GetAttribute("*type1") == "target", "first invite lost secure targeting")
    -- With toggleForVehicle, Blizzard's secure click swaps in the vehicle, which this frame never shows.
    assert(not newcomer:GetAttribute("toggleForVehicle"), "a click on a member in a vehicle hits the vehicle")
  end
  local layouts, born = h.headerUpdates, #h.born
  for i = 1, 8 do
    h:Event("UNIT_HEALTH", unit)
    h:Event("UNIT_POWER_UPDATE", unit, "MANA")
  end
  h:RunDeferred()
  assert(h.headerUpdates == layouts and #h.born == born, "ordinary outdoor unit updates rebuilt the roster")
  assert(#h.violations == 0, h.violations[1])
  if partyMode == "named" then
    h:LeaveCombat()
    h:RunDeferred()
    local names = h.GF.headers.party:GetAttribute("nameList")
    assert(names and names:find("Arrival", 1, true), "regen did not restore the saved sort with the new member")
  end
end

local function SoloCombatPortraitInvite()
  local secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
  local h = World("none", false, nil, function(world)
    world.env.issecretvalue = secrets.IsSecret
    world.widgets.Methods.SetUnit = function(model, unit) model.boundUnit = unit end
  end)
  local gf, conf = h.GF, h.GF.GetConf("party")
  conf.portraitMode, conf.portraitRender, conf.portraitClickable = "RIGHT", "3D", true
  conf.powerBarEnabled, conf.powerHeight, conf.powerShowDamager = true, 7, true
  gf.Rebuild("party")
  h:RunDeferred()
  local child = assert(gf.FrameForUnit("party1"))
  local bar, holder, button = child.hpBar, child.MSUFPortraitHolder, child.MSUFPortraitClickTarget
  local model = assert(holder.model3D)
  local inset = bar._msufHealthPowerInset
  assert(inset > 0 and model.boundUnit == "party1" and button:IsShown(), "initial clickable party portrait missing")

  local function CheckHitBounds()
    assert(button:GetNumPoints() == holder:GetNumPoints() and holder:GetNumPoints() > 0)
    for i = 1, holder:GetNumPoints() do
      local point, anchor, relPoint, x, y = holder:GetPoint(i)
      local bp, ba, br, bx, by = button:GetPoint(i)
      assert(bp == point and ba == anchor and br == relPoint and bx == x and by == y,
        "secure hit target does not match the portrait anchors")
    end
    if holder:GetNumPoints() == 1 then
      assert(button:GetWidth() == holder:GetWidth() and button:GetHeight() == holder:GetHeight(), "wrong portrait hit size")
    end
  end

  -- A secure click button also protects the regions it is anchored to. The ordinary
  -- header fixture models parent protection only. Refuse the reported native writes.
  local blocked = {}
  local function Guard(region, method, restricted)
    local original = region[method]
    region[method] = function(self, ...)
      if h.env.InCombatLockdown() and restricted() then
        blocked[#blocked + 1] = self:GetObjectType() .. ":" .. method
        return
      end
      return original(self, ...)
    end
  end
  -- The client can retain protection on a previously anchored health bar.
  h.Protect(bar)
  bar.IsProtected = function() return true, false end
  bar.CanChangeProtectedState = function() return not h.env.InCombatLockdown() end
  Guard(bar, "ClearAllPoints", bar.IsProtected)
  Guard(bar, "SetPoint", bar.IsProtected)
  local function HolderAnchorsSecureButton()
    return button.allPoints == holder or select(2, button:GetPoint()) == holder
  end
  Guard(holder, "Show", HolderAnchorsSecureButton)
  Guard(holder, "SetShown", HolderAnchorsSecureButton)
  Guard(holder, "ClearAllPoints", HolderAnchorsSecureButton)

  h:SetRoster({"player"})
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  assert(not gf.FrameForUnit("party1") and not holder:IsShown(), "leaving the group did not retire the slot")
  local _, _, _, _, oldOffset = bar:GetPoint(2)
  assert(oldOffset == 0, "retired slot still reserves the old occupant's power bar")
  model.boundUnit = nil
  h.rosterNames = { party1 = "Incoming" }
  h:EnterCombat()
  h:SetRoster({"player", "party1"})
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  assert(#blocked == 0, "solo combat invite attempted protected geometry: " .. tostring(blocked[1]))
  assert(gf.FrameForUnit("party1") == child and child:GetAttribute("unit") == "party1"
    and Visible(holder) and Visible(model) and model.boundUnit == "party1"
    and child.nameText:GetText() == "Incoming", "retired portrait did not display the new occupant during combat")
  local _, _, _, _, combatOffset = bar:GetPoint(2)
  assert(combatOffset == oldOffset and bar._msufHealthPowerInset == oldOffset, "locked bar committed an unapplied inset")
  h:SetRoster({"player", "party1", "party2"})
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  local fresh = assert(gf.FrameForUnit("party2"))
  assert(fresh.hpBar._msufHealthPowerInset == inset and Visible(fresh.MSUFPortraitHolder.model3D)
    and fresh.MSUFPortraitHolder.model3D.boundUnit == "party2", "fresh combat child lost its health geometry or portrait")

  -- The native widget-security answer can itself be secret.
  local secret = secrets.New("boolean")
  local function Opaque() return secret end
  local stop = secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_Health.lua", { strict = true })
  bar.CanChangeProtectedState = Opaque
  h.core.UF.elements.Health.Layout(child)
  bar.CanChangeProtectedState, bar.IsProtected = nil, Opaque
  h.core.UF.elements.Health.Layout(child)
  local misuse = stop()
  assert(#misuse == 0, misuse[1])
  assert(#blocked == 0, "opaque protection state allowed a health anchor write")

  h:LeaveCombat()
  h:RunDeferred()
  local _, _, _, _, restoredOffset = bar:GetPoint(2)
  assert(restoredOffset == inset and bar._msufHealthPowerInset == inset, "regen did not restore the current health inset")
  CheckHitBounds()
  conf.portraitOffsetX, conf.portraitOffsetY = 6, -4
  for _, placement in ipairs({"OVERLAY", "DETACHED", "ATTACHED"}) do
    conf.portraitPlacement, conf.portraitOverlayAlign = placement, "FULL"
    gf.Rebuild("party")
    CheckHitBounds()
  end
  -- A reapply may see new placement before the already-active secure target can move.
  h:EnterCombat()
  conf.portraitOffsetX = 19
  gf.InvalidateCompiledSpecs("party")
  assert(gf.ApplyButton(child, "party", "UNIT_CHANGED"))
  CheckHitBounds()
  h:LeaveCombat()
  h:RunDeferred()
  CheckHitBounds()
  assert(holder._msufX == 19, "regen lost deferred portrait placement")
  assert(button:IsShown() and button:GetAttribute("useparent-unit") and Visible(model), "regen did not restore portrait targeting")
  assert(#h.violations == 0, h.violations[1])
end

local function SoloInviteWorldTransition()
  local h = World("none", false, "solo")
  h:EnterCombat()
  h:SetRoster({"player", "party1"})
  h:Event("GROUP_ROSTER_UPDATE")
  h:Event("PLAYER_LEAVING_WORLD")
  h:RunDeferred()
  h:Event("PLAYER_ENTERING_WORLD")
  h:RunDeferred()
  local child = h.GF.FrameForUnit("party1")
  assert(child and Visible(child) and child:GetAttribute("unit") == "party1" and child.nameText:GetText() == "Arrival",
    "returning to the outdoor world lost the invite queued during combat")

  h:SetRoster({"player", "party1", "party2"})
  h:Event("GROUP_ROSTER_UPDATE")
  h:Event("PLAYER_LEAVING_WORLD")
  h.env.IsInInstance = function() return true, "party" end
  h:Event("PLAYER_ENTERING_WORLD")
  h:RunDeferred()
  assert(not h.GF.FrameForUnit("party2"), "an outdoor binding was applied inside the instance in combat")
  h:LeaveCombat()
  h:RunDeferred()
  assert(h.GF.FrameForUnit("party2"), "regen lost the member on entry to the instance")
  assert(#h.violations == 0, h.violations[1])
end

local function OpenWorldRaidReinvite()
  local h = World("none", true)
  local function RosterChanged()
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunDeferred()
  end
  h:SetRaid(11)
  RosterChanged()
  local retired = assert(h.GF.FrameForUnit("raid11"))
  h:SetRoster({"player"})
  RosterChanged()
  h:SetRaid(10)
  RosterChanged()
  assert(not h.GF.FrameForUnit("raid11"), "warm raid fixture retained the departing member")
  h:EnterCombat()
  h:SetRaid(11)
  RosterChanged()
  local newcomer = assert(h.GF.FrameForUnit("raid11"), "outdoor raid invite missing before regen")
  assert(newcomer == retired and Visible(newcomer), "outdoor raid failed to reuse its previous native slot")
  assert(Visible(newcomer.nameText) and newcomer.nameText:GetText() == "Arrival"
    and Visible(newcomer.hpTextRight) and tostring(newcomer.hpTextRight:GetText()) == "81",
    "reused outdoor raid member missing current name or HP")
  assert(#h.violations == 0, h.violations[1])
end

-- Blizzard creates child1 even for an empty secure header. Its initial size
-- recipe runs once, so a pooled button must pick up later profile dimensions.
local function ResizedSoloParty(withPreview)
  local h = World("none", false, "solo")
  local conf = h.GF.GetConf("party")
  conf.width, conf.height, conf.showSolo = 120, 40, false
  h.GF.RefreshAll()
  h:RunDeferred()
  h:EnterCombat()
  local child = assert(h.GF.headers.party:GetAttribute("child1"))
  assert(not child:IsShown() and child:GetWidth() == 120 and child:GetHeight() == 40, "missing old-size parked child")
  h:LeaveCombat()
  h:RunDeferred()

  local nextConf = {}
  for key, value in pairs(conf) do nextConf[key] = value end
  nextConf.width, nextConf.height, nextConf.showPlayer = 229, 59, false
  h.env.MSUF_DB.gf_party = nextConf
  h.GF.InvalidateConfCache()
  h.GF.RefreshAll()
  h:RunDeferred()
  if withPreview then
    -- Blizzard's UnitFrame.lua provides this constant to additional previews.
    h.env.MAX_BOSS_FRAMES = 5
    h.core.ExportPublic("MSUF2_GFPagePreviewActive", true)
    assert(h.GF.ShowPreview("party", 5) ~= false and h.GF._previewActive.party)
  end
  h:EnterCombat()
  if withPreview then h.env.MAX_BOSS_FRAMES = nil end
  assert(child:GetWidth() == 229 and child:GetHeight() == 59, "hidden party button kept the previous profile's size")
  h:SetRoster({"player", "party1"})
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  assert(h.GF.headers.party:GetAttribute("child1") == child and child:GetAttribute("unit") == "party1"
    and Visible(child) and child:GetWidth() == 229 and child:GetHeight() == 59, "wrong click target for first outdoor invite")
  assert(#h.violations == 0, h.violations[1])
end


local function PartyAlongsideRaid()
  local h = World("raid", true)
  local gf = h.GF
  local party = gf.GetConf("party")
  assert(party.showPartyInRaid == false and gf.GetDefault("raid", "showPartyInRaid") == nil,
    "parallel party frames must be opt-in and scoped to Party")

  local function Roster(size, subgroup)
    h:SetRaid(size, subgroup)
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunDeferred()
  end

  local function RefreshParty()
    gf.RefreshHeaderLayout("party")
    h:RunDeferred()
  end

  Roster(4, {2, 4})
  assert(gf.headers.raid and not gf.headers.party, "raid should start with only its normal frame")
  party.smallRaidAsParty = true
  gf.RefreshHeaderLayout()
  h:RunDeferred()
  assert(not gf.headers.raid and Ordered(h, assert(gf.headers.party)) == "raid1,raid2,raid3,raid4",
    "the existing small-raid setting should use the whole roster")

  party.showPartyInRaid = true
  party.sortMode, party.playerFirstInRole, party.groupBorderEnabled = "ROLE", true, true
  RefreshParty()
  local header = assert(gf.headers.party)
  local border = assert(gf.anchors.party.MSUFGFGroupBorder)
  local _, edge = next(border)
  assert(edge and Visible(edge), "parallel party frames must show their border")
  assert(Ordered(h, header) == "player,party1,party2" and not header:GetAttribute("showRaid"),
    "parallel small raid must display only the subgroup via native party tokens")
  assert(Ordered(h, assert(gf.headers.raid)) == "raid1,raid2,raid3,raid4",
    "party-scoped refresh must restore the Raid layout for a small raid")
  assert(header:GetAttribute("nameList"), "Party role/player-first sort must remain available in raid")

  -- The native list is also a filter, so unreadable names must fall back to native membership.
  h.rosterNames = { party2 = "" }
  RefreshParty()
  assert(Ordered(h, header) == "player,party1,party2" and not header:GetAttribute("nameList"),
    "a partial sort list must not hide a subgroup member")
  h.rosterNames = nil
  RefreshParty()

  h:EnterCombat()
  h.rosterNames = { party2 = "Subgroup-Realm" }
  h:Event("UNIT_NAME_UPDATE", "party2")
  h:LeaveCombat()
  h:RunDeferred()
  assert(header:GetAttribute("nameList"):find("Subgroup-Realm", 1, true),
    "a subgroup-only name event must also refresh the Party header alongside Raid")
  h.rosterNames = nil
  RefreshParty()

  h:EnterCombat()
  Roster(6, {5, 6})
  assert(gf.headers.party == header and not header:GetAttribute("showRaid"),
    "crossing the small-raid threshold in combat must retain party-token bindings")
  assert(#h.violations == 0, h.violations[1])
  h:LeaveCombat()
  h:RunDeferred()
  assert(Ordered(h, header) == "player,party1,party2"
    and h.env.UnitGUID("party1") == h.env.UnitGUID("raid5")
    and h.env.UnitGUID("party2") == h.env.UnitGUID("raid6"), "subgroup slots must rebind to the new members")
  assert(Ordered(h, assert(gf.headers.raid)) == "raid1,raid2,raid3,raid4,raid5,raid6",
    "raid layout must still include every member")

  Roster(6, {})
  assert(Ordered(h, header) == "player", "a singleton subgroup should show the player")
  party.showPlayer = false
  RefreshParty()
  assert(Ordered(h, header) == "" and gf.headers.raid and not Visible(edge),
    "an empty subgroup must hide its frames and border")

  party.showPlayer = true
  Roster(4, {2, 4})
  h:EnterCombat()
  party.showPartyInRaid = false
  RefreshParty()
  party.spacing = party.spacing + 1
  RefreshParty()
  assert(gf.headers.raid and not header:GetAttribute("showRaid"), "a combat refresh must defer protected visibility")
  h:LeaveCombat()
  h:RunDeferred()
  assert(not gf.headers.raid and Ordered(h, assert(gf.headers.party)) == "raid1,raid2,raid3,raid4",
    "deferred party-scoped refresh must restore the small-raid layout")
  Roster(6, {5, 6})
  assert(gf.headers.raid and not gf.headers.party, "turning off the setting must hide Party in a larger raid")
  assert(#h.violations == 0, h.violations[1])
end

-- The client's side of the proxy above Blizzard's raid container: the native state driver with its 0.2 s update.
local function RaidProxyDriver()
  local proxy, driver
  local function Tick(h)
    if not driver then return end
    local shown = proxy:IsShown()
    local value = h.env.UnitExists("raid6") and "show" or "hide"
    local state = "state-" .. driver
    h.RunSecure(function()
      if driver == "visibility" then
        proxy:SetShown(value == "show")
      elseif proxy:GetAttribute(state) ~= value then
        proxy:SetAttribute(state, value)
        local handler = assert(loadstring(proxy:GetAttribute("_onstate-" .. driver)))
        setfenv(handler, { self = proxy, newstate = value })
        handler()
      end
    end)
    -- Only secure headers dispatch their own OnShow in this fixture.
    local onShow = proxy:GetScript("OnShow")
    if not shown and proxy:IsShown() and onShow then onShow(proxy) end
  end
  local function Install(world)
    local unregister = world.env.UnregisterStateDriver
    world.env.UnregisterStateDriver = function(frame, state)
      if frame ~= proxy then return unregister(frame, state) end
      assert(driver == state, "unexpected proxy driver removal")
      driver = nil
    end
    local register = world.env.RegisterStateDriver
    world.env.RegisterStateDriver = function(frame, state, condition)
      if frame:GetName() ~= "MSUF_GF_BlizzardSmallRaidParent" then return register(frame, state, condition) end
      assert(condition == "[@raid6,exists] show; hide", "unexpected native raid proxy driver")
      proxy, driver = frame, state
      Tick(world)
    end
  end
  return Tick, Install, function() return proxy, driver end
end

local function NativeRaidWorld(withParty)
  local owner
  local secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
  local Tick, Install, Proxy = RaidProxyDriver()
  local h = Harness.New(root, flavor, { compiledChunks = compiledChunks, beforeBoot = function(world)
    world.env.issecretvalue = secrets.IsSecret
    Install(world)
  end })
  for _, frame in ipairs(h.widgets.frames) do
    local handler = frame.scripts and frame.scripts.OnEvent
    if handler and debug.getinfo(handler, "S").source:match("MSUF_UF_Group_Blizzard%.lua$") then owner = frame end
  end
  local parent = h.env.CreateFrame("Frame", nil, h.env.UIParent)
  local container = h.env.CreateFrame("Frame", "CompactRaidFrameContainer", parent)
  if withParty then
    local nativeParty = h.env.CreateFrame("Frame", "PartyFrame", parent)
    h.Protect(container)
    h.Protect(nativeParty)
    h.env.PartyFrame = nativeParty
  end
  h.env.CompactRaidFrameContainer = container
  local gf = h.GF
  local party, raid = gf.GetConf("party"), gf.GetConf("raid")
  party.enabled, party.smallRaidAsParty = true, true
  raid.enabled, raid.blizzardFallbackMode = false, "SHOW"
  h:SetRaid(4, {2, 4})
  gf.RefreshHeaderLayout()
  h:RunDeferred()
  local proxy = Proxy()
  assert(container:GetParent() == proxy and not Visible(container), "legacy small raid must hide the Blizzard raid frames")

  return h, proxy, owner, container, parent, Tick, secrets
end

local function StopNativeRaidFallback(stage)
  local h, proxy, owner, container, parent, tick = NativeRaidWorld()
  local gf = h.GF
  h.Protect(container)
  if stage ~= "direct" then
    gf.GetConf("party").smallRaidAsParty = false
    gf.RefreshHeaderLayout("party")
    h:RunDeferred()
    assert(proxy:GetScript("OnShow") and not Visible(container), "missing pending native handback")
    if stage == "shown" then tick(h) end
  end
  assert(h.core.Lifecycle.SetSystemWantedOff("groupframes", true))
  local calls, apply = 0, gf.ApplyBlizzardGroupFrameOwnership
  gf.ApplyBlizzardGroupFrameOwnership = function(reason)
    calls = calls + 1
    return apply(reason)
  end
  assert(not proxy:GetScript("OnShow") and not owner:IsEventRegistered("GROUP_ROSTER_UPDATE"), "stop retained proxy or roster: " .. stage)
  assert(Visible(container) == (stage == "shown"), "stop changed native visibility")
  tick(h)
  h:RunDeferred()
  assert(Visible(container) and calls == 0, "queued ownership survived stop: " .. stage)
  if stage == "shown" then assert(container:GetParent() == parent, "visible handback was abandoned") end
  h:EnterCombat()
  h:LeaveCombat()
  h:RunDeferred()
  for _, count in ipairs({ 5, 6, 4 }) do
    h:SetRaid(count, {2})
    h:Event("GROUP_ROSTER_UPDATE")
    tick(h)
    h:RunDeferred()
    assert(Visible(container) and not owner:IsEventRegistered("GROUP_ROSTER_UPDATE"), "stop lost native visibility or resumed roster")
  end
  assert(calls == 0 and not owner:IsEventRegistered("PLAYER_REGEN_ENABLED"), "ownership resumed after stop")
  assert(#h.violations == 0, h.violations[1])
end

local function NativeRaidFallbackAlongsideParty()
  local h, proxy, owner, container, parent, Tick, secrets = NativeRaidWorld(true)
  local gf = h.GF
  local party, raid = gf.GetConf("party"), gf.GetConf("raid")
  local nativeParty = h.env.PartyFrame

  -- Blizzard can restore either protected container while the addon cannot.
  local hiddenParent = nativeParty:GetParent()
  assert(hiddenParent ~= parent and not nativeParty:IsShown(), "party fixture must start hard-hidden")
  h.widgets:SetCombat(true)
  h.RunSecure(function()
    nativeParty:SetParent(parent)
    container:SetParent(parent)
  end)
  h:Event("PLAYER_REGEN_ENABLED")
  assert(#h.violations == 0, h.violations[1])
  assert(nativeParty:GetParent() == parent and container:GetParent() == parent, "locked regen reclaimed a container")
  h:LeaveCombat()
  assert(container:GetParent() == proxy, "locked regen lost the pending small raid parent")
  assert(nativeParty:GetParent() == hiddenParent, "locked regen lost the pending party parent")
  h:RunDeferred()
  party.showPartyInRaid = true
  gf.RefreshHeaderLayout("party")
  h:RunDeferred()
  assert(not Visible(container), "addon refresh must defer the Blizzard visibility change to the native driver")
  Tick(h)
  assert(Visible(container) and Ordered(h, assert(gf.headers.party)) == "player,party1,party2" and not gf.headers.raid,
    "parallel Party mode must coexist with the configured Blizzard raid frames")
  -- Checking pending ownership before the signature adds four roster5 VM instructions, with one fewer fixture call.
  local function Released()
    assert(Visible(container) and container:GetParent() == parent, "visible native parent should regain the container")
    assert(not owner:IsEventRegistered("GROUP_ROSTER_UPDATE"), "released raid still has an ownership listener")
  end
  parent:Hide()
  h:RunDeferred()
  assert(Visible(container) and container:GetParent() == proxy, "reparenting must preserve effective visibility")
  parent:Show()
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  Released()
  Tick(h)

  party.showPartyInRaid = false
  gf.RefreshHeaderLayout("party")
  h:RunDeferred()
  Tick(h)
  assert(not Visible(container), "legacy behavior must return when the parallel setting is off")

  local function Replace(enabled)
    party.smallRaidAsParty = enabled
    gf.RefreshHeaderLayout("party")
    h:RunDeferred()
  end
  Replace(false)
  assert(not Visible(container) and not gf.headers.party, "only the secure driver may reveal the raid")
  Tick(h)
  assert(Visible(container) and not gf.headers.raid, "disabling replacement stranded Blizzard raid frames")
  h:RunDeferred()
  Released()
  Replace(true)
  Tick(h)
  Replace(false)
  Replace(true)
  Tick(h)
  assert(not Visible(container) and owner:IsEventRegistered("GROUP_ROSTER_UPDATE"), "renewed replacement lost the proxy")
  Replace(false)
  h:EnterCombat()
  Tick(h)
  h:RunDeferred()
  assert(Visible(container) and container:GetParent() == proxy, "combat must hold the handback")
  h:LeaveCombat()
  h:RunDeferred()
  Released()
  Replace(true)
  Tick(h)
  h:EnterCombat()
  for _, count in ipairs({ 5, 6, 5 }) do
    h:SetRaid(count, {2})
    h:Event("GROUP_ROSTER_UPDATE")
    Tick(h)
    assert(Visible(container) == (count == 6), "secure raid visibility at " .. count)
  end
  Replace(false)
  Tick(h)
  assert(not Visible(container), "combat release must wait for regen")
  h:LeaveCombat()
  h:RunDeferred()
  Tick(h)
  assert(Visible(container) and not gf.headers.party, "deferred release stranded Blizzard raid frames")
  local visible = parent.IsVisible
  local secret = secrets.New("boolean")
  parent.IsVisible = function() return secret end
  local stop = secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Group/MSUF_UF_Group_Blizzard.lua", { strict = true })
  h:RunDeferred()
  assert(container:GetParent() == proxy, "opaque parent visibility allowed a handback")
  parent.IsVisible = visible
  local getParent = container.GetParent
  container.GetParent = function() return secrets.New("table") end
  gf.ApplyBlizzardGroupFrameOwnership("lean-runtime")
  container.GetParent = getParent
  local misuse = stop()
  assert(#misuse == 0, misuse[1])
  assert(container:GetParent() == proxy and owner:IsEventRegistered("GROUP_ROSTER_UPDATE"),
    "opaque hierarchy dropped ownership")
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  Released()

  Replace(true)
  Tick(h)
  Replace(false)
  raid.blizzardFallbackMode, gf.GetConf("mythicraid").blizzardFallbackMode = "NONE", "NONE"
  gf.RefreshHeaderLayout("raid")
  Tick(h)
  h:RunDeferred()
  assert(not Visible(container) and container:GetParent() ~= proxy and not proxy:GetScript("OnShow"),
    "hard ownership must cancel pending handback")
  assert(#h.violations == 0, h.violations[1])
end

-- Raid on MSUF and Mythic raid on Blizzard's frames, as in profiles made before both shipped on, or the other way round:
-- one Blizzard container serves both kinds, so whatever the first kind takes from the screen has to come back for the second.
-- Blizzard decides about it on two events (CompactRaidFrameManager_OnEvent) and with its saved options, which can come
-- after PLAYER_LOGIN; its XML leaves it shown until then.
local function SharedRaidContainer(raidOn, startInRaid)
  local Tick, Install, Proxy = RaidProxyDriver()
  local mythic, container, edges = false, nil, 0
  local h = Harness.New(root, flavor, { compiledChunks = compiledChunks, beforeBoot = function(world)
    local env = world.env
    env.GetInstanceInfo = function() return "Place", world.raid and "raid" or "none", world.raid and (mythic and 16 or 15) or 0 end
    env.GetRaidDifficultyID = function() return 15 end
    Install(world)
    container = env.CreateFrame("Frame", "CompactRaidFrameContainer", env.CreateFrame("Frame", nil, env.UIParent))
    env.CompactRaidFrameContainer = container
    container:SetFrameStrata("HIGH")
    local manager = env.CreateFrame("Frame")
    manager:SetScript("OnEvent", function() world.RunSecure(function() container:SetShown(env.IsInRaid()) end) end)
    manager:RegisterEvent("PLAYER_ENTERING_WORLD")
    manager:RegisterEvent("GROUP_ROSTER_UPDATE")
    world.Protect(container)
    -- A change of its visibility from addon code runs the scripts of Blizzard's raid buttons in that code.
    for _, name in ipairs({ "Show", "Hide", "SetParent" }) do
      local original = container[name]
      container[name] = function(self, ...)
        local before = Visible(self)
        original(self, ...)
        if world.secure == 0 and world.env.IsInRaid() and before ~= Visible(self) then edges = edges + 1 end
      end
    end
  end })
  local gf = h.GF
  gf.GetConf("party").enabled, gf.GetConf("party").smallRaidAsParty = true, false
  gf.GetConf("raid").enabled, gf.GetConf("mythicraid").enabled = raidOn, not raidOn
  local label = (raidOn and "Raid" or "Mythic raid") .. " on MSUF"
  local function Settle() for _ = 1, 3 do h:RunDeferred() Tick(h) end h:RunDeferred() end
  local function Go(count, isMythic)
    mythic = isMythic == true
    if count == 1 then h:SetRoster({ "player" }) else h:SetRaid(count) end
    h:Event("GROUP_ROSTER_UPDATE")
    h:Event("PLAYER_DIFFICULTY_CHANGED")
    Settle()
  end
  local function Check(step)
    local own = gf.headers.raid ~= nil
    local wanted = h.env.IsInRaid() and mythic ~= raidOn
    assert(own == wanted and Visible(container) == (h.env.IsInRaid() and not wanted),
      ("%s, %s: MSUF raid frames %s, Blizzard raid frames %s"):format(label, step, own and "shown" or "off",
        Visible(container) and "shown" or "off"))
  end
  if startInRaid then h:SetRaid(20) end
  gf.RefreshHeaderLayout() -- what the runtime does on PLAYER_LOGIN, here before Blizzard's first decision
  assert(startInRaid or container.shown, label .. ": the login pass hid a container that nobody sees")
  h:Event("PLAYER_ENTERING_WORLD")
  Settle()
  Check("login")
  if startInRaid then
    -- On screen when MSUF first hides it: that stays a hard hide until a reload.
    if raidOn then assert(not container.shown, "the container on screen was not hidden hard") return end
    Go(1)
  end
  Go(20)
  Check("Heroic")
  Go(20, true)
  Check("Mythic")
  assert(not container:GetParent():GetScript("OnShow"), "a shared container is not waiting for a handback")
  Go(20)
  Check("Heroic again")
  local _, active = Proxy()
  assert(active, "the shared container lost its driver")
  local count, apply = 0, gf.ApplyBlizzardGroupFrameOwnership
  gf.ApplyBlizzardGroupFrameOwnership = function(reason)
    count = count + 1
    return apply(reason)
  end
  h:Event("GROUP_ROSTER_UPDATE")
  Settle()
  gf.ApplyBlizzardGroupFrameOwnership = apply
  assert(count == 1, "duplicate shared raid ownership passes: " .. count)
  Go(1)
  Check("alone")
  Go(20, true)
  Check("Mythic after a break")
  Go(4)
  Check("Heroic with four")
  h:EnterCombat()
  h:SetRaid(12)
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  Tick(h)
  assert(Visible(container) == not raidOn, label .. ", raid grows in a fight: wrong Blizzard raid frames")
  h:LeaveCombat()
  Settle()
  Check("after the fight")
  if raidOn and not startInRaid then
    -- Without MSUF headers the fallback still depends on difficulty, even when the roster has not changed.
    gf.GetConf("party").enabled, gf.GetConf("raid").enabled = false, false
    gf.GetConf("raid").blizzardFallbackMode, gf.GetConf("mythicraid").blizzardFallbackMode = "NONE", "SHOW"
    gf.RefreshHeaderLayout()
    Settle()
    assert(not Visible(container), "the Heroic fallback did not hide Blizzard's frames")
    mythic = true
    h:Event("PLAYER_DIFFICULTY_CHANGED")
    Settle()
    assert(Visible(container), "the Mythic fallback missed a difficulty change without a roster update")
    mythic = false
    h:Event("PLAYER_DIFFICULTY_CHANGED")
    Settle()
    assert(not Visible(container), "the Heroic fallback missed the change back")
  end
  assert(container:GetFrameStrata() == "HIGH" and container:GetParent():GetFrameStrata() == "HIGH", "wrong strata")
  assert(edges == 0, label .. ": addon code changed what is on screen of Blizzard's raid frames " .. edges .. " times")
  gf.GetConf("raid").enabled, gf.GetConf("mythicraid").enabled = false, false
  gf.GetConf("raid").blizzardFallbackMode, gf.GetConf("mythicraid").blizzardFallbackMode = "SHOW", "SHOW"
  gf.RefreshHeaderLayout()
  Settle()
  local proxy, driver = Proxy()
  assert(container:GetParent() ~= proxy and not driver, "released raid retained its secure driver")
  Go(1)
  gf.GetConf("raid").enabled = true
  gf.RefreshHeaderLayout()
  Settle()
  Go(20)
  assert(container:GetParent() == proxy and not Visible(container) and select(2, Proxy()), "raid proxy did not restart")
  gf.GetConf("mythicraid").enabled = true
  gf.RefreshHeaderLayout()
  Settle()
  assert(container:GetParent() ~= proxy and not select(2, Proxy()), "hard hide retained its secure driver")
  assert(#h.violations == 0, h.violations[1])
end

-- A secure header creates a missing member button while the fight runs, so its first style pass is a combat pass.
local function CombatJoinGloss(raid)
  local h = World("none", raid, not raid and "solo" or nil)
  local gf, general = h.GF, h.env.MSUF_DB.general
  local conf = gf.GetConf(raid and "raid" or "party")
  conf.powerBarEnabled, conf.powerHeight, conf.powerShowDamager = true, 6, true
  conf.showGroupNumber = false -- its text would restyle a new raid button after the fight on its own
  general.healthGlossEnabled, general.powerGlossEnabled = true, true
  gf.InvalidateCompiledSpecs()
  gf.RefreshAll()
  h:RunDeferred()

  local units = raid and { "raid5", "raid6" } or { "player", "party1" }
  local function CheckGloss(moment)
    for _, unit in ipairs(units) do
      local frame = assert(gf.FrameForUnit(unit), "no button for " .. unit)
      for _, bar in ipairs({ "health", "power" }) do
        local gloss = frame[bar == "health" and "hpGloss" or "powerGloss"]
        assert(gloss and Visible(gloss.upper) and Visible(gloss.lower),
          unit .. " got its frame during a fight and has no " .. bar .. " bar gloss " .. moment)
      end
    end
  end
  h:EnterCombat()
  if raid then h:SetRaid(6) else h:SetRoster(units) end
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  assert(#h.born > 0 and h.born[#h.born].combat, "the secure header must create the new button in combat")
  CheckGloss("in the fight")
  h:LeaveCombat()
  h:RunDeferred()
  CheckGloss("after the fight")
  assert(#h.violations == 0, h.violations[1])
end

SoloCombatPortraitInvite()
SoloInviteWorldTransition()
LateDungeonPartyName("playerFirstInRole")
LateDungeonPartyName("sortClassPriority")
PartyNameBurst("playerFirstInRole")
PartyNameBurst("sortClassPriority")
ResizedSoloParty(false)
ResizedSoloParty(true)
PartyAlongsideRaid()
NativeRaidFallbackAlongsideParty()
for _, stage in ipairs({ "waiting", "shown", "direct" }) do StopNativeRaidFallback(stage) end
if flavor == "Mainline" then
  for _, raidOn in ipairs({ true, false }) do
    for _, startInRaid in ipairs({ false, true }) do SharedRaidContainer(raidOn, startInRaid) end
  end
end

FrozenRoster("raid")
FrozenRoster("party")
FrozenRoster("raid", true)
do
  local h = World("none", false, "named")
  h.pendingName = "party2"
  h:SetRoster({ "player", "party1", "party2" })
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  local header = assert(h.GF.headers.party)
  assert(not header:GetAttribute("nameList"), "outdoor join must start on native sorting while its name is missing")
  h:EnterCombat()
  h.pendingName = nil
  h:Event("UNIT_NAME_UPDATE", "party2")
  h:LeaveCombat()
  h:RunDeferred()
  assert(header:GetAttribute("nameList"):find("Arrival", 1, true), "regen lost an outdoor name that arrived during combat")
  assert(#h.violations == 0, h.violations[1])
end
OpenWorldInvite("existing")
OpenWorldInvite("named")
OpenWorldInvite("solo")
OpenWorldRaidReinvite()
CombatJoinGloss(false)
CombatJoinGloss(true)

-- A parked member frame must consume a group style change when the secure
-- header reuses it for a new raid member during combat.
do
  local h = World("none", true)
  local gf, conf = h.GF, h.GF.GetConf("raid")
  h:SetRaid(6)
  gf.RefreshAll()
  h:RunDeferred()
  local parked = assert(gf.FrameForUnit("raid5"), "missing initial raid5 frame")
  h:SetRaid(4)
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  assert(not gf.FrameForUnit("raid5"), "raid5 was not parked after leaving")
  conf.nameFontSize = 20
  gf.InvalidateCompiledSpecs("raid")
  gf.RefreshAll()
  h:RunDeferred()
  h:EnterCombat()
  h:SetRaid(6)
  h:Event("GROUP_ROSTER_UPDATE")
  h:RunDeferred()
  local rebound = assert(gf.FrameForUnit("raid5"), "the returning raid5 member has no frame")
  assert(rebound == parked, "the secure header did not reuse the parked raid5 frame")
  assert(rebound.MSUFSpec.nameFontSize == 20,
    ("a frame reused in combat kept name size %s instead of the current 20"):format(tostring(rebound.MSUFSpec.nameFontSize)))
  local _, liveNameSize = rebound.nameText:GetFont()
  assert(liveNameSize == 20,
    ("a frame reused in combat still draws a %s-pixel name instead of 20"):format(tostring(liveNameSize)))
  h:LeaveCombat()
  h:RunDeferred()
end

-- The group setting decides whether power text follows a detached power bar.
do
  local h = World("none", false)
  local gf, conf = h.GF, h.GF.GetConf("party")
  conf.powerBarEnabled, conf.powerBarDetached = true, true
  conf.showHPText, conf.textLeft, conf.textCenter, conf.textRight = true, "CURRENT", "CURRENT", "CURRENT"
  conf.detachedPowerBarTextOnBar, conf.powerShowDamager = false, true
  conf.powerTextLeft, conf.powerTextCenter, conf.powerTextRight = "CURRENT", "CURRENT", "CURRENT"
  gf.SetPowerTextEnabled("party", true)
  gf.InvalidateCompiledSpecs("party")
  gf.RefreshAll()
  h:RunDeferred()
  local frame = assert(gf.FrameForUnit("party1"), "missing party frame for detached power text")
  local function AnchoredTo(region, relative)
    for _, point in ipairs(region.points or {}) do
      if point[2] == relative or point.relativeTo == relative then return true end
    end
    return false
  end
  local function FirstRelative(region)
    local point = region and region.points and region.points[1]
    return point and (point[2] or point.relativeTo)
  end
  assert(frame.MSUFSpec.text.anchorToBars == true, "detached power changed the shared group bar-anchor mode")
  for _, textName in ipairs({ "hpTextLeft", "hpTextCenter", "hpTextRight" }) do
    assert(AnchoredTo(frame[textName], frame.hpBar), textName .. " moved away from the health bar")
  end
  local nameRelative = FirstRelative(frame.nameText)
  assert(frame.targetPowerBar and frame.powerTextRight and not AnchoredTo(frame.powerTextRight, frame.targetPowerBar),
    "disabled Text on detached bar still anchors power text to the detached bar: anchorToBars="
      .. tostring(frame.MSUFSpec.text.anchorToBars))
  assert(AnchoredTo(frame.powerTextLeft, frame.hpBar) and AnchoredTo(frame.powerTextCenter, frame.hpBar),
    "disabled Text on detached bar moved left/center power text away from health bar")
  assert(FirstRelative(frame.nameText) == nameRelative, "name anchor changed with detached power text")
  conf.detachedPowerBarTextOnBar = true
  gf.InvalidateCompiledSpecs("party")
  gf.RefreshAll()
  h:RunDeferred()
  assert(AnchoredTo(frame.powerTextRight, frame.targetPowerBar),
    "enabled Text on detached bar did not anchor power text to the detached bar")
  assert(AnchoredTo(frame.powerTextLeft, frame.targetPowerBar) and AnchoredTo(frame.powerTextCenter, frame.targetPowerBar),
    "enabled Text on detached bar did not move left/center power text with the detached bar")
  assert(FirstRelative(frame.nameText) == nameRelative, "name anchor changed when detached power text was enabled")
end
print("combat roster layout " .. flavor .. ": ok")
