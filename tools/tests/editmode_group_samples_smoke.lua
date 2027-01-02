-- The party and raid samples of Edit Mode show what the group frames will look like.
-- Real load graph, Edit Mode opened over a solo player, settings applied the way the menu applies them.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local player = { health = 800 }
local h = dofile(root .. "/tools/tests/group_header_world.lua").New(root, flavor, { nativeLayout = true, beforeBoot = function(harness)
  MenuWorld.InstallNativeUnitInputs(harness.world)
  local env = harness.env
  env.MAX_BOSS_FRAMES = 5
  env.GetCursorPosition = function() return 300, 400 end
  env.UnitLevel = function() return 49 end
  -- The player's health and raid marker, and who he has as his target.
  env.UnitHealth, env.UnitHealthMax = function() return player.health end, function() return 1000 end
  env.UnitHealthPercent = function(_, _, curve) return player.health / 1000 * (curve ~= nil and 100 or 1) end
  env.GetRaidTargetIndex = function() return player.marker end
  local guid, exists = env.UnitGUID, env.UnitExists
  env.UnitGUID = function(unit) if unit == "target" then unit = player.target end return unit and guid(unit) end
  env.UnitExists = function(unit) if unit == "target" then return player.target ~= nil end return exists(unit) end
  env.UnitIsConnected = env.UnitExists
  env.UnitIsUnit = function(a, b) return env.UnitGUID(a) ~= nil and env.UnitGUID(a) == env.UnitGUID(b) end
  -- WoW Forever's missing-buff reminders read the members' auras; nobody carries one here.
  if flavor == "Forever" then
    env.C_UnitAuras.GetUnitAuras = function() return {} end
    env.C_UnitAuras.GetUnitAuraBySpellID = function() return nil end
    env.UnitIsVisible = function() return true end
  end
  -- The edit boxes of the frame popups.
  local Methods = harness.widgets.Methods
  for _, name in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets", "SetMaxLetters",
    "SetCursorPosition", "HighlightText", "SetAutoFocus", "ClearFocus" }) do Methods[name] = function() end end
  Methods.HasFocus = function() return false end
  -- The client runs OnShow and OnHide: there the engine gives a frame its unit events and takes them away.
  local function SetShown(self, shown)
    local changed = self.shown ~= shown
    self.shown = shown
    local handler = changed and self.scripts and self.scripts[shown and "OnShow" or "OnHide"]
    if handler then harness.RunInsecure(handler, self) end
  end
  function Methods:Show() SetShown(self, true) end
  function Methods:Hide() SetShown(self, false) end
  function Methods:SetShown(shown) SetShown(self, shown == true) end
end })
local GF, core, db = h.GF, h.core, h.env.MSUF_DB
local Apply = core.ApplyService

local failures = {}
local function Check(ok, message) if not ok then failures[#failures + 1] = message end end
local function Settle() h:RunDeferred(5000) end
local function EditMode(on)
  assert(core.PublicGlobals.MSUF_SetMSUFEditModeDirect(on, "player") ~= false, "Edit Mode did not switch")
  Settle()
end
-- How many samples of a kind show something, and how many samples there are.
local function Count(kind, shows)
  local frames, count = GF._previewFrames[kind], 0
  for i = 1, #frames do if shows(frames[i]) then count = count + 1 end end
  return count, #frames
end

GF.EnsureDB()
GF.GetConf("party").enabled, GF.GetConf("raid").enabled = true, true
local mythic = core.Client.SupportsGroupKind("mythicraid")
if mythic then GF.GetConf("mythicraid").enabled = true end
GF.RefreshHeaderLayout()
Settle()
EditMode(true)
local function VisibleSamples(kind, expected)
  local frames = GF._previewFrames[kind]
  assert(GF._previewActive[kind] and frames and #frames == expected, kind .. " samples missing without a popup")
  for i = 1, expected do assert(frames[i]:IsVisible(), kind .. " sample " .. i .. " hidden") end
  local mover = core.PublicGlobals.MSUF_EM2.Movers.Get("gf_" .. kind)
  assert(mover:IsShown() and mover:IsMouseEnabled(), kind .. " block cannot be dragged")
end
VisibleSamples("party", 5)
VisibleSamples("raid", 40)
if mythic then VisibleSamples("mythicraid", 20) end
-- Selecting a group changes only the presentation, including when two blocks share a position.
do
  local em = core.PublicGlobals.MSUF_EM2
  local party = core.PublicGlobals.MSUF_GF_EM2PreviewAnchor_party
  local raid = core.PublicGlobals.MSUF_GF_EM2PreviewAnchor_raid
  local serial = GF._previewBuildSerial.raid
  local function Click(button)
    assert(button:IsVisible(), "group control is not visible")
    button:GetScript("OnClick")(button, "LeftButton")
    Settle()
  end
  em.State.SetUnitKey("gf_raid")
  Settle()
  local bar = assert(em.HUDDock.groupPreviewBar, "selecting the raid offers no group controls")
  assert(raid:GetAlpha() == 1 and party:GetAlpha() > 0 and party:GetAlpha() < 1, "raid selection did not dim the party")
  assert(raid:GetFrameStrata() == "HIGH" and party:GetFrameStrata() ~= "HIGH", "selected raid stays behind other samples")
  assert((bar.tabs.mythicraid ~= nil) == mythic, "wrong Mythic tab for this client")
  local raidBlock, partyBlock = em.Registry.Get("gf_raid").peekFrame(), em.Registry.Get("gf_party").peekFrame()
  assert(raidBlock:GetFrameLevel() > partyBlock:GetFrameLevel(), "raid cannot take the drag at an overlap")
  assert(em.GroupPreview.Covers("gf_raid", "gf_party") and not em.GroupPreview.Covers("gf_raid", "player"),
    "overlap picker must still offer unrelated frames")
  assert(raidBlock._msufGroupGrip:IsVisible() and partyBlock._msufGroupGrip:IsVisible(), "missing group drag grip")
  Click(bar.tabs.party)
  assert(em.State.GetUnitKey() == "gf_party" and party:GetAlpha() == 1 and raid:GetAlpha() < 1, "party tab lost focus")
  assert(not em.Popups.IsAnyOpen() and not bar.sizes[20]:IsVisible(), "a tab opened a popup or left raid sizing on the party")
  em.Movers.SetSelectionOnly(true)
  Settle()
  assert(not raid:IsShown() and not raidBlock:IsMouseEnabled(), "isolated party still has a raid in the way")
  Click(bar.tabs.raid)
  assert(raid:IsShown() and not party:IsShown() and raidBlock:IsMouseEnabled(), "isolation did not follow the tab")
  em.Movers.SetSelectionOnly(false)
  Settle()
  assert(party:IsShown() and partyBlock:IsMouseEnabled() and GF._previewBuildSerial.raid == serial, "selection rebuilt the raid")
  for _, n in ipairs({ 10, 20, 25, 40 }) do
    Click(bar.sizes[n])
    VisibleSamples("raid", n)
    assert(bar.sizes[n]._msufActive and not em.Popups.IsAnyOpen(), "raid size needs a popup")
  end
  core.PublicGlobals.MSUF_EM2_ShowGFPopup("raid")
  Settle()
  Click(bar.sizes[25])
  for _, frame in ipairs(h.widgets.frames) do
    if frame.frameName == "MSUF_EM2_GFPopup_raid" then
      local slider = frame.previewSlider
      assert(slider:GetValue() == 25, "quick size did not update the open slider")
      slider:SetValue(17)
      slider:GetScript("OnValueChanged")(slider, 17)
    end
  end
  Settle()
  VisibleSamples("raid", 17)
  assert(not bar.sizes[25]._msufActive and bar.tabs.raid.count == 17, "slider left a stale size selected")
  Click(bar.sizes[40])
  local grip = partyBlock._msufGroupGrip
  grip:GetScript("OnMouseDown")(grip, "LeftButton")
  grip:GetScript("OnMouseUp")(grip, "LeftButton")
  Settle()
  assert(em.State.GetUnitKey() == "gf_party" and not em.Popups.IsAnyOpen(), "grip left another group's popup open")
  if mythic then
    Click(bar.tabs.mythicraid)
    assert(core.PublicGlobals.MSUF_GF_EM2PreviewAnchor_mythicraid:GetAlpha() == 1 and raid:GetAlpha() < 1)
  end
  em.State.SetUnitKey("player")
  Settle()
  assert(not bar:IsShown() and raid:GetAlpha() == 1 and party:GetAlpha() == 1, "group focus leaked into unit editing")
  em.State.SetUnitKey("gf_raid")
  core.PublicGlobals.MSUF_GF_EM2_HidePreview()
  Settle()
  assert(not bar:IsShown() and grip:GetParent() == partyBlock and not partyBlock:IsShown(), "controls survived Group preview off")
  core.PublicGlobals.MSUF_GF_EM2_ShowPreview()
  Settle()
  assert(bar:IsVisible() and grip:IsVisible() and party:GetAlpha() < 1, "group focus lost after restoring previews")
end
for _, kind in ipairs(mythic and { "raid", "mythicraid" } or { "raid" }) do
  core.PublicGlobals.MSUF_EM2_ShowGFPopup(kind)
  Settle()
  core.PublicGlobals.MSUF_EM2_HideGFPopup(kind)
  Settle()
  VisibleSamples("raid", 40)
  if mythic then VisibleSamples("mythicraid", 20) end
end

-- The frame outline and the font refresh the compiled settings of the group in place.
local function OutlineSize(frame) return (select(5, frame.MSUFBorderEdges.top:GetPoint(1))) end
local function Monochrome(frame) return select(3, frame.nameText:GetFont()):find("MONOCHROME", 1, true) ~= nil end
db.bars.barOutlineThickness = 6
Apply.RequestBarOutline("test", "shared")
Settle()
for _, kind in ipairs({ "party", "raid" }) do
  local count, all = Count(kind, function(frame) return OutlineSize(frame) == 6 end)
  Check(count == all, ("Bar outline thickness 6 shows on %d of %d %s samples in Edit Mode"):format(count, all, kind))
end
do
  local refresh, calls = GF.RefreshFonts, {}
  GF.RefreshFonts = function(kind, ...)
    calls[#calls + 1] = kind or "all"
    return refresh(kind, ...)
  end
  local function Fonts(scope, expected, second)
    calls = {}
    Apply.RequestFonts("test", scope)
    if second then Apply.RequestFonts("test", second) end
    Apply.Flush()
    assert(table.concat(calls, ",") == expected, scope .. " refreshed groups: " .. table.concat(calls, ","))
  end
  db.general.fontMonochrome = true
  Fonts("shared", "all")
  local epoch = h.env.MSUF_FontApplyEpoch
  Settle()
  assert(h.env.MSUF_FontApplyEpoch > epoch and table.concat(calls, ",") == "all,all", "missing or repeated font probe")
  for _, kind in ipairs({ "party", "raid" }) do
    local count, all = Count(kind, Monochrome)
    Check(count == all, ("The monochrome font shows on %d of %d %s samples in Edit Mode"):format(count, all, kind))
  end
  Fonts("gf_party", "party")
  Fonts("gf_priority", "priority")
  Fonts("gf_raid", "raid,mythicraid")
  Fonts("gf_mythicraid", "mythicraid")
  Fonts("target", "")
  Fonts("gf_party", "all", "gf_raid")
  GF.RefreshFonts = refresh
  Settle()
end

-- The samples are made-up members: what happens to the player behind them leaves them as they are.
do
  local function Member(frame)
    local text = frame.hpTextCenter and frame.hpTextCenter:GetText() or "none"
    local marker = frame.raidIcon:IsShown() and table.concat({ frame.raidIcon:GetTexCoord() }, ",") or "none"
    return ("health %d %%, text %s, marker %s, %s"):format(frame.hpBar:GetValue() / select(2, frame.hpBar:GetMinMaxValues()) * 100 + 0.5,
      text, marker, frame._msufGFTargetVisualShown and "marked as the target" or "not the target")
  end
  local function Members()
    local members = {}
    for _, kind in ipairs({ "party", "raid" }) do
      for i, frame in ipairs(GF._previewFrames[kind]) do members[#members + 1] = kind .. " sample " .. i .. ": " .. Member(frame) end
    end
    return members
  end
  local before = Members()
  local function After(what, event, ...)
    if event then h:Event(event, ...) end
    Settle()
    local changed, first = 0
    for i, member in ipairs(Members()) do
      if member ~= before[i] then changed, first = changed + 1, first or (before[i] .. " -> " .. member) end
    end
    Check(changed == 0, ("%s changes %d of %d samples, %s"):format(what, changed, #before, tostring(first)))
  end
  player.health = 850
  After("The player regenerates: this", "UNIT_HEALTH", "player")
  player.health = 900
  After("A member of the group comes online: this", "PARTY_MEMBER_ENABLE", "party1")
  player.marker = 8
  After("The player gets a raid marker: this", "RAID_TARGET_UPDATE")
  player.target = "player"
  After("The player targets himself: this", "PLAYER_TARGET_CHANGED")
  GF.GetConf("party").targetIndicatorSize = 3
  GF.GetConf("raid").targetIndicatorSize = 3
  GF.RefreshAll()
  After("The target highlight gets another size while the player is his own target: this")
  player.health, player.marker, player.target = 800, nil, nil
  h:Event("PLAYER_TARGET_CHANGED")
end

-- What sits on the raid samples has the size it gets in a raid of that many players: the samples show 40 players to a player alone.
do
  local raid = GF.GetConf("raid")
  -- "Preview size" in the raid popup.
  local function PreviewSize(count)
    core.PublicGlobals.MSUF_EM2_ShowGFPopup("raid")
    for _, frame in ipairs(h.widgets.frames) do
      if frame.frameName == "MSUF_EM2_GFPopup_raid" then
        frame.previewSlider:SetValue(count)
        frame.previewSlider:GetScript("OnValueChanged")(frame.previewSlider, count)
      end
    end
    -- Closing Size before the queued paint must still apply the chosen count.
    core.PublicGlobals.MSUF_EM2_HideGFPopup("raid")
    Settle()
    VisibleSamples("raid", count)
  end
  do
    local enabled = raid.petsEnabled
    raid.petsEnabled = true
    GF.RefreshAdditionalGroups()
    local function FirstPet(count)
      PreviewSize(count)
      local holder = assert(GF.GetAdditionalEditPreviewFrame("raid", "pets"))
      local shown = 0
      for _, button in ipairs(holder.buttons) do if button:IsShown() then shown = shown + 1 end end
      assert(shown == count and holder.buttons[1]:IsVisible(), "wrong number of visible raid pet samples")
      return holder.buttons[1]:GetLeft(), holder.buttons[1]:GetTop()
    end
    local left, top = FirstPet(40)
    local x, y = FirstPet(20)
    Check(x == left and y == top, "Preview size 20 moved the first raid pet away from its full block position")
    local compact = GF.GetAdditionalPreviewSpec("raid", "pets", 10, { sampleCount = 3 })
    Check(compact.count == 3 and compact.totalHeight == 3 * compact.height + 2 * compact.spacing,
      "the menu should only reserve space for its three pet samples")
    PreviewSize(40)
    raid.petsEnabled = enabled
    GF.RefreshAdditionalGroups()
  end
  -- The icons a frame draws are the containers of its live auras or the painted stand-ins of its sample.
  local function DebuffSize(frame)
    for _, icon in ipairs(frame._msufGFFrameAuraPreviews or {}) do
      if icon:IsShown() and icon._sceneAuraKind == "debuff" then return icon:GetWidth() end
    end
    return core.MSUF_Auras3.ResolveAuraPreviewConfig(frame, frame.MSUFUnitKey).lanes.debuff.size
  end
  local PARTS = {
    { "the power bar", function(frame) return frame.powerBar:GetHeight() end },
    { "the raid marker", function(frame) return frame.raidIcon:GetWidth() end },
    { "the debuff icon", DebuffSize },
    { "the outline", OutlineSize },
  }
  local function Sizes(frame)
    local sizes = {}
    for i, part in ipairs(PARTS) do sizes[i] = part[2](frame) end
    return sizes
  end
  local function CheckSamples(label, live)
    for i, part in ipairs(PARTS) do
      local shown = GF._previewFrames.raid[1]
      local count, all = Count("raid", function(frame) return part[2](frame) == live[i] end)
      Check(count == all, ("%s: %s has the size of the real raid (%s) on %d of %d samples, the first shows %s"):format(
        label, part[1], live[i], count, all, part[2](shown)))
    end
  end
  local function RaidSizes(count)
    EditMode(false)
    h:SetRaid(count)
    GF.RefreshAll()
    h:Event("GROUP_ROSTER_UPDATE")
    Settle()
    local sizes = Sizes(assert(GF.FrameForUnit("raid2"), "the raid has no frame for raid2"))
    h:SetRoster({ "player" })
    GF.RefreshAll()
    h:Event("GROUP_ROSTER_UPDATE")
    Settle()
    EditMode(true)
    return sizes
  end
  raid.width, raid.height, raid.maxColumns = 100, 40, 8
  raid.powerBarEnabled, raid.powerHeight, raid.raidMarker = true, 10, true
  raid.powerShowTank, raid.powerShowHealer, raid.powerShowDamager = true, true, true
  raid.scaleAt10, raid.scaleOver25 = 100, 70
  for _, mode in ipairs({
    { "Scale mode By group size", { frameScaleMode = "auto", autoScaleIndicatorsOnResize = true, autoScaleAurasOnResize = true } },
    -- The frames keep their size and only their contents follow the group.
    { "Scale mode By group size with one size for every group", { frameScaleMode = "auto", layoutTiersEnabled = true,
      tier10Width = 100, tier10Height = 40, tier40Width = 100, tier40Height = 40 } },
    { "Scale Icons for Large Groups", { dynamicScale = true } },
  }) do
    local label, settings = mode[1], mode[2]
    raid.auras.dynamicScale, settings.dynamicScale = settings.dynamicScale == true, nil
    for _, key in ipairs({ "frameScaleMode", "autoScaleIndicatorsOnResize", "autoScaleAurasOnResize", "layoutTiersEnabled" }) do
      raid[key] = settings[key]
    end
    for key, value in pairs(settings) do raid[key] = value end
    GF.RefreshAll()
    local ten, forty = RaidSizes(10), RaidSizes(40)
    assert(ten[1] ~= forty[1] or ten[3] ~= forty[3], label .. ": raids of 10 and 40 look the same here")
    CheckSamples(label .. ", 40 players", forty)
    PreviewSize(10)
    CheckSamples(label .. ", Preview size 10", ten)
    PreviewSize(40)
    CheckSamples(label .. ", Preview size back at 40", forty)
    db.bars.barOutlineThickness = db.bars.barOutlineThickness == 6 and 3 or 6
    Apply.RequestBarOutline("test", "shared")
    Settle()
    forty[4] = db.bars.barOutlineThickness
    CheckSamples(label .. ", outline changed", forty)
    -- The menu's aura sliders repaint the icons of the samples alone while they are dragged.
    core.PublicGlobals.MSUF_GF_RefreshPreviewAuras("raid")
    CheckSamples(label .. ", aura settings changed", forty)
  end
end

-- A layout shows as many samples as it shows members of a real group. A column limit hides members of a party and of a
-- raid without groups; occupied raid groups extend it, raid-wide role blocks do not.
do
  local party, raid = GF.GetConf("party"), GF.GetConf("raid")
  local function Real(kind)
    EditMode(false)
    if kind == "party" then h:SetRoster({ "player", "party1", "party2", "party3", "party4" }) else h:SetRaid(40) end
    GF.RefreshAll()
    h:Event("GROUP_ROSTER_UPDATE")
    Settle()
    local shown, anchor = 0, GF.anchors[kind]
    GF.ForEachHeader(kind, function(header)
      for _, child in ipairs(header:IsShown() and h:Children(header) or {}) do shown = shown + (child:IsShown() and 1 or 0) end
    end)
    local width, height = anchor:GetWidth(), anchor:GetHeight()
    h:SetRoster({ "player" })
    GF.RefreshAll()
    h:Event("GROUP_ROSTER_UPDATE")
    Settle()
    EditMode(true)
    return shown, width, height
  end
  local keys = { "unitsPerColumn", "maxColumns", "preserveRaidGroups", "sortMode", "sortRolesAcrossRaid" }
  for _, case in ipairs({
    { "Party, 3 per column", party, 3, { unitsPerColumn = 3, maxColumns = 1 } },
    { "Party, 2 per column, 2 columns", party, 4, { unitsPerColumn = 2, maxColumns = 2 } },
    { "Raid, 4 columns", raid, 20, { unitsPerColumn = 5, maxColumns = 4 } },
    { "Raid, groups preserved, 4 columns", raid, 40, { unitsPerColumn = 5, maxColumns = 4, preserveRaidGroups = true } },
    { "Raid, groups preserved, 4 columns, roles across the raid", raid, 20, { unitsPerColumn = 5, maxColumns = 4,
      preserveRaidGroups = true, sortMode = "ROLE", sortRolesAcrossRaid = true } },
  }) do
    local label, conf, expected, settings = unpack(case)
    local kind, saved = conf == party and "party" or "raid", {}
    for _, key in ipairs(keys) do saved[key] = conf[key] end
    conf.preserveRaidGroups, conf.sortMode, conf.sortRolesAcrossRaid = false, "INDEX", false
    for key, value in pairs(settings) do conf[key] = value end
    local shown, width, height = Real(kind)
    local samples, block = #GF._previewFrames[kind], GF._previewLayoutFrame[kind]
    assert(shown == expected, ("%s: a real group shows %d members"):format(label, shown))
    Check(samples == shown, ("%s: %d samples, a real group shows %d members"):format(label, samples, shown))
    -- The harness measures no secure header; the block of preserved groups is sized without one.
    Check(not conf.preserveRaidGroups or block:GetWidth() == width and block:GetHeight() == height, ("%s: the samples stand in %g x %g, a real group in %g x %g"):format(
      label, block:GetWidth(), block:GetHeight(), width, height))
    for _, key in ipairs(keys) do conf[key] = saved[key] end
  end
  GF.RefreshAll()
  Settle()
end

-- WoW Forever: the missing-buff reminders stand on the samples of the groups they are switched on for, and only there.
if flavor == "Forever" then
  assert(GF.RefreshBuffCoverage, "the missing-buff reminders did not load")
  local party, raid = GF.GetConf("party"), GF.GetConf("raid")
  local function Reminders(frame)
    local holder = frame._msufBuffCoverage
    return holder ~= nil and holder:IsShown() and holder.icons[1]:IsShown()
  end
  local function CheckReminders(when, raidOn)
    local count, all = Count("party", Reminders)
    Check(count == all, ("%s: missing-buff reminders on %d of %d party samples"):format(when, count, all))
    count, all = Count("raid", Reminders)
    Check(count == (raidOn and all or 0), ("%s: missing-buff reminders, %s for raids, on %d of %d raid samples"):format(
      when, raidOn and "on" or "off", count, all))
  end
  local function Reopen(partyOn, raidOn)
    EditMode(false)
    party.buffCoverageEnabled, raid.buffCoverageEnabled = partyOn, raidOn
    GF.RefreshAll()
    Settle()
    EditMode(true)
  end
  Reopen(true, false)
  CheckReminders("Edit Mode opened", false)
  party.nameFontSize = 17
  GF.RefreshAll()
  Settle()
  CheckReminders("Name size changed", false)
  Reopen(true, false)
  CheckReminders("Edit Mode opened again", false)
  Reopen(true, true)
  CheckReminders("Reminders switched on for raids", true)
  Reopen(false, false)
end

-- The raid can go while another block is held, before the mouse moves. The first motion then measures every block, and a drag
-- that ends where it began saves nothing. On release the full sample raid replaces the live block.
do
  local EM2 = core.PublicGlobals.MSUF_EM2
  local raid, env = GF.GetConf("raid"), h.env
  local cursorX, mouseDown, savedPets, savedCursor = 300, false, raid.petsEnabled, env.GetCursorPosition
  local savedMouseDown = env.IsMouseButtonDown
  env.GetCursorPosition = function() return cursorX, 400 end
  env.IsMouseButtonDown = function() return mouseDown end
  local ticker
  for _, frame in ipairs(h.widgets.frames) do if frame.frameName == "MSUF_EM2_TickerFrame" then ticker = frame end end
  assert(ticker, "Edit Mode has no drag ticker")
  -- Start history after the layout cases restored their column limits.
  EditMode(false)
  EditMode(true)
  local function DragGrip()
    local grip = EM2.Registry.Get("gf_raid").peekFrame()._msufGroupGrip
    local start = grip:GetLeft()
    mouseDown = true
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    assert(EM2.Ticker.IsDragging(), "raid grip did not start a drag")
    cursorX = 352
    ticker:GetScript("OnUpdate")(ticker, 0.016)
    mouseDown = false
    grip:GetScript("OnMouseUp")(grip, "LeftButton")
    Settle()
    assert(not EM2.Ticker.IsDragging() and math.abs(grip:GetLeft() - start - 52) < 1, "raid grip did not follow the cursor")
    assert(math.abs(grip:GetLeft() - GF._previewLayoutFrame.raid:GetLeft()) < 1, "the raid lost its grip")
    cursorX = 300
    EM2.Undo.DoUndo()
    Settle()
    assert(math.abs(grip:GetLeft() - start) < 1, "Undo did not put the raid back")
    EM2.Undo.DoRedo()
    Settle()
    assert(math.abs(grip:GetLeft() - start - 52) < 1, "Redo did not move the raid with its grip")
  end
  DragGrip()
  local function Pets()
    local frame, count = GF.GetAdditionalEditPreviewFrame("raid", "pets"), 0
    for _, button in ipairs(frame and frame.buttons or {}) do if button:IsShown() then count = count + 1 end end
    return count
  end
  raid.petsEnabled = true
  for _, case in ipairs({ { "without a motion", {} }, { "out and back to the start", { 340, 300 } } }) do
    EditMode(false)
    h:SetRaid(6)
    GF.RefreshAll()
    h:Event("GROUP_ROSTER_UPDATE")
    Settle()
    EditMode(true)
    local mover, held = EM2.Movers.Get("gf_raid"), EM2.Movers.Get("gf_party")
    assert(GF.WantsLiveGroupKind("raid") and not GF._previewActive.raid and mover:IsShown() and mover:IsMouseEnabled(),
      "Edit Mode does not offer the live raid as a block")
    local live = GF.anchors.raid
    local alpha, strata = live:GetAlpha(), live:GetFrameStrata()
    EM2.State.SetUnitKey("gf_raid")
    Settle()
    local bar = EM2.HUDDock.groupPreviewBar
    assert(bar:IsVisible() and not bar.sizes[25]:IsVisible(), "live raid offered a simulated size")
    assert(not EM2.Registry.Get("gf_raid").peekFrame()._msufGroupGrip:IsVisible(), "dummy grip on a live raid")
    assert(live:GetAlpha() == alpha and live:GetFrameStrata() == strata, "selection restyled the live raid")
    mouseDown = true
    held:GetScript("OnMouseDown")(held, "LeftButton")
    assert(EM2.Ticker.IsDragging(), "the party block was not picked up")
    h:SetRoster({ "player" })
    h:Event("GROUP_ROSTER_UPDATE")
    Settle()
    for _, x in ipairs(case[2]) do
      cursorX = x
      ticker:GetScript("OnUpdate")(ticker, 0.016)
    end
    mouseDown = false
    held:GetScript("OnMouseUp")(held, "LeftButton")
    Settle()
    assert(not EM2.Ticker.IsDragging() and not GF.WantsLiveGroupKind("raid"), "the drag or the raid did not end")
    VisibleSamples("raid", 40)
    local pets = Pets()
    core.PublicGlobals.MSUF_GF_EM2_ShowPreview()
    Settle()
    Check(pets == Pets(), ("The raid ends during a drag %s: %d raid pet samples instead of %d"):format(case[1], pets, Pets()))
  end
  env.GetCursorPosition, env.IsMouseButtonDown, raid.petsEnabled = savedCursor, savedMouseDown, savedPets
  GF.RefreshAll()
  Settle()
end

-- "Only show this" keeps the element its popup belongs to, also after another frame was dragged beside the open popup.
do
  local em, env, api = core.PublicGlobals.MSUF_EM2, h.env, core.EditModeAPI
  local priority = GF.GetPriorityConf()
  local wasEnabled = priority.enabled
  EditMode(false)
  priority.enabled = true
  local box, at = env.CreateFrame("Frame", nil, env.UIParent), { x = 0, y = 0 }
  box:SetSize(120, 40)
  box:SetPoint("CENTER", env.UIParent, "CENTER", -300, 200)
  local function Put(x, y) at.x, at.y = x, y end
  assert(api.RegisterElement("Probe", { id = "box", label = "Box", getFrame = function() return box end,
    getPosition = function() return at.x, at.y end, setPosition = Put,
    captureState = function() return { x = at.x, y = at.y } end, restoreState = function(to) Put(to.x, to.y) end }))
  EditMode(true)
  local function OnlyThis()
    for _, frame in ipairs(h.widgets.frames) do
      local button = frame._onlyThisBtn
      if button and frame:IsShown() then
        button:GetScript("OnClick")(button, "LeftButton")
        return Settle()
      end
    end
    error("no popup is open")
  end
  local keys = { "player", "castbar_player", "gf_party", "gf_raid", "gf_priority", "external:probe:box" }
  if mythic then keys[#keys + 1] = "gf_mythicraid" end
  local target = assert(em.Movers.Get("target"))
  for _, key in ipairs(keys) do
    em.State.SetUnitKey(key)
    Settle()
    local owner = assert(em.Movers.Get(key), key .. " has no mover")
    assert(em.Popups.Open(key, owner), key .. ": the popup did not open")
    -- A drag closes the popup of another castbar, the gamepad's selection leaves it open.
    if key == "castbar_player" then em.State.SetUnitKey("target")
    else em.Movers.SelectDragged("target", em.Registry.Get("target")) end
    Settle()
    assert(em.Popups.IsAnyOpen() and em.Focus.GetPopupKey() == key and em.State.GetUnitKey() == "target",
      key .. ": the new selection did not leave the popup open beside the target")
    em.Movers.SetSelectionOnly(true)
    Check(target:IsShown() and not owner:IsShown(), key .. ": the toolbar does not show the dragged target alone")
    em.Movers.SetSelectionOnly(false)
    OnlyThis()
    Check(owner:IsShown() and not target:IsShown() and em.State.GetUnitKey() == key,
      key .. ": Only show this does not show the popup's own element alone")
    OnlyThis()
    Check(owner:IsShown() and target:IsShown(), key .. ": Only show this does not bring the other frames back")
    em.Popups.CloseAll()
  end
  -- An aura popup's key names the unit: taking it over would drop the selected aura group.
  em.State.SetUnitKey("player")
  local group = env.CreateFrame("Frame", nil, env.UIParent)
  group._msufA3MoverKind, group._msufA3Unit = "buff", "player"
  core.PublicGlobals.MSUF_OpenAuras3PositionPopup("player", group)
  Settle()
  assert(em.AuraPopup.IsOpen(), "the aura popup did not open")
  local unitKey, selection = em.State.GetUnitKey(), em.Focus.GetSelection()
  OnlyThis()
  Check(em.AuraPopup.IsOpen() and em.Movers.SelectionOnly() and em.State.GetUnitKey() == unitKey
    and em.Focus.GetSelection() == selection, "Only show this changed the selection of the aura popup")
  EditMode(false)
  api.UnregisterElement("Probe", "box")
  priority.enabled = wasEnabled
  EditMode(true)
end

-- Group Frames switched off (Modules page): a player in a party gets no group block to drag, whether Edit Mode is open or opens later.
-- The switch holds for the whole session, so this block stays the last one.
do
  local EM2 = core.PublicGlobals.MSUF_EM2
  local party = GF.GetConf("party")
  party.petsEnabled = true
  EditMode(false)
  h:SetRoster({ "player", "party1", "party2" })
  h:Event("GROUP_ROSTER_UPDATE")
  Settle()
  EditMode(true)
  local function Blocks()
    local shown = {}
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }) do
      local config, mover = EM2.Registry.Get(key), EM2.Movers.Get(key)
      if config and (config.isEnabled() or mover and mover:IsShown() or config.peekFrame() and config.peekFrame():IsShown()) then
        shown[#shown + 1] = key
      end
    end
    for key, config in pairs(EM2.Registry.All()) do
      local mover = EM2.Movers.Get(key)
      if key:find("msuf_group_extras", 1, true) and (config.isEnabled() or mover and mover:IsShown()) then shown[#shown + 1] = key end
    end
    table.sort(shown)
    return table.concat(shown, ", ")
  end
  assert(Blocks():find("gf_party", 1, true), "a player in a party has no party block in Edit Mode")
  assert(core.Lifecycle.SetSystemWantedOff("groupframes", true), "the Modules switch was refused")
  Settle()
  Check(Blocks() == "", "Group Frames switched off while Edit Mode is open, still offered there: " .. Blocks())
  local previews = #(GF._previewFrames.raid or {})
  Check(previews == 0, previews .. " raid samples stay on screen with Group Frames off")
  EditMode(false)
  EditMode(true)
  Check(Blocks() == "", "Edit Mode opened with Group Frames off, offered there: " .. Blocks())
end

assert(#h.eventErrors == 0, h.eventErrors[1])
assert(#failures == 0, flavor .. ":\n  " .. table.concat(failures, "\n  "))
print("editmode_group_samples_smoke: ok (" .. flavor .. ")")
