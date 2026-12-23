-- The party and raid samples of Edit Mode show what the group frames will look like.
-- Real load graph, Edit Mode opened over a solo player, settings applied the way the menu applies them.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local h = dofile(root .. "/tools/tests/group_header_world.lua").New(root, flavor, { beforeBoot = function(harness)
  MenuWorld.InstallNativeUnitInputs(harness.world)
  local env = harness.env
  env.MAX_BOSS_FRAMES = 5
  env.GetCursorPosition = function() return 300, 400 end
  env.UnitLevel = function() return 49 end
  -- The edit boxes of the frame popups.
  local Methods = harness.widgets.Methods
  for _, name in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets", "SetMaxLetters",
    "SetCursorPosition", "HighlightText", "SetAutoFocus", "ClearFocus" }) do Methods[name] = function() end end
  Methods.HasFocus = function() return false end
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
GF.RefreshHeaderLayout()
Settle()
EditMode(true)
assert(#GF._previewFrames.party == 5 and #GF._previewFrames.raid == 40, "Edit Mode does not show 5 party and 40 raid samples")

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
db.general.fontMonochrome = true
Apply.RequestFonts("test", "shared")
Settle()
for _, kind in ipairs({ "party", "raid" }) do
  local count, all = Count(kind, Monochrome)
  Check(count == all, ("The monochrome font shows on %d of %d %s samples in Edit Mode"):format(count, all, kind))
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
    Settle()
    assert(#GF._previewFrames.raid == count, "Preview size does not show " .. count .. " raid samples")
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

assert(#h.eventErrors == 0, h.eventErrors[1])
assert(#failures == 0, flavor .. ":\n  " .. table.concat(failures, "\n  "))
print("editmode_group_samples_smoke: ok (" .. flavor .. ")")
