-- Selected and primary controls (tabs, chips, tiles, segmented switches, primary buttons) keep a readable label (WCAG 4.5
-- for text) under every menu accent, with and without surface tint, painted natively and by the menu skin; a selected
-- tab's label stays above its sliding selection fill.
--   lua tools/tests/menu_accent_contrast_contract.lua <repo root> <Mainline|Forever|...>
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local client = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local w = World.Open(root, client, {})
local env, core, M = w.env, w.core, w.M
local T = M.Theme
local function Check(ok, message) if not ok then error(client .. ": " .. message, 2) end return ok end

local function Linear(c) if c <= 0.03928 then return c / 12.92 end return ((c + 0.055) / 1.055) ^ 2.4 end
local function Luminance(c) return 0.2126 * Linear(c[1]) + 0.7152 * Linear(c[2]) + 0.0722 * Linear(c[3]) end
local function Ratio(a, b)
    local la, lb = Luminance(a), Luminance(b)
    if la < lb then la, lb = lb, la end
    return (la + 0.05) / (lb + 0.05)
end
local function Over(fg, alpha, bg)
    return { fg[1] * alpha + bg[1] * (1 - alpha), fg[2] * alpha + bg[2] * (1 - alpha), fg[3] * alpha + bg[3] * (1 - alpha) }
end
-- The lighter top of a control's fill gradient (Theme_Surfaces ShadeColorComponents).
local function Lighter(c, amount)
    return { c[1] + (1 - c[1]) * amount, c[2] + (1 - c[2]) * amount, c[3] + (1 - c[3]) * amount, c[4] }
end

------------------------------------------------------------------ native paint, every accent
-- A bright class color stands in for "class" (Rogue yellow is the lightest).
env.UnitClass = function() return "Rogue", "ROGUE" end
env.RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 0.96, b = 0.41 } }
env.CUSTOM_CLASS_COLORS = nil
local pristine = {}
for key, color in pairs(T.colors) do
    if type(color) == "table" and type(color[1]) == "number" then pristine[key] = { color[1], color[2], color[3], color[4] } end
end
local function Reset()
    for key, saved in pairs(pristine) do
        local color = T.colors[key]
        color[1], color[2], color[3], color[4] = saved[1], saved[2], saved[3], saved[4]
        color._msuf2Rehued = nil
    end
    T._menuAccentApplied, T._menuAccentHue, T._menuAccentSatScale = nil, nil, nil
end
local ACCENTS = { { "midnight" }, { "class" }, { "ember" }, { "jade" }, { "violet" },
    { "custom", "ffffff" }, { "custom", "ff0000" }, { "custom", "008080" }, { "custom", "111111" }, { "custom", "2c2c2c" } }
local general = M.GetGeneralDB()
local checked = 0
for _, accent in ipairs(ACCENTS) do
    for _, tint in ipairs({ false, true }) do
        Reset()
        general.menuAccent, general.menuAccentColor, general.menuAccentTintSurfaces = accent[1], accent[2], tint
        T.ApplyMenuAccent()
        -- A translucent panel stands for the window behind it: its own color is the backdrop (as the theme measures).
        local c = T.colors
        local panel, nav = c.panel, c.panelNav
        if accent[2] == "ffffff" then
            local helpers, owner = M.PreviewHelpers, {}
            local opts = helpers.LayerChipButtonOpts(M.Tr, c, helpers.PreviewChromePalette(T), {})
            local chip = helpers.CreateLayerButton(env.UIParent, owner, { key = "bar", label = "Bar" }, 1, 80, opts)
            chip:Refresh()
            local enabled = { chip.fs:GetTextColor() }
            owner._msuf2SelectedPreviewLayerKey = "bar"
            chip:Refresh()
            local selected = { chip.fs:GetTextColor() }
            Check(Luminance(enabled) > 0.45 and Luminance(selected) < 0.02, "preview chip needs light text until selected")
            checked = checked + 2
            for _, key in ipairs({ "pillTextActive", "navTextActive" }) do
                Check(Luminance(c[key]) < 0.02, key .. " needs dark ink on white")
            end
            for _, key in ipairs({ "pillActive", "navPillActive" }) do
                Check(Luminance(c[key]) > 0.35, key .. " lost the light fill")
            end
            for label, style in pairs({ Changelog = {}, ["All frames"] = { tab = true }, ["Unit Frames"] = { nav = "item" } }) do
                local button = T.Button(env.UIParent, label, 132, 24, style)
                button:SetActive(true)
                Check(Luminance({ button._msuf2Label:GetTextColor() }) < 0.02, label .. " needs dark ink")
                if style.nav or not style.tab then
                    button._msuf2HoverTextAccent = not style.nav
                    World.FireScript(button, "OnEnter")
                    Check(Luminance({ button._msuf2Label:GetTextColor() }) < 0.02, label .. " lost its dark label on hover")
                end
            end
        elseif accent[1] == "midnight" or accent[2] == "008080" then
            Check(Luminance(c.pillTextActive) > 0.65 and Luminance(c.navTextActive) > 0.65, "dark selections lost their light labels")
        end
        local pairs_ = {
            { "selected tab, chip and tile", Over(Lighter(c.pillActive, 0.16), c.pillActive[4] or 1, panel), c.pillTextActive },
            { "selected rail item", Over(Lighter(c.navPillActive, 0.16), c.navPillActive[4] or 1, nav), c.navTextActive },
            { "primary button", Over(Lighter(c.coreBlue, 0.08), 0.64, panel), { 1, 1, 1 } },
        }
        -- The Parts list's All | On switch (a segmented switch) paints its chosen part with the selected tab's fill.
        local switch = M.EditorShellPanels.Button(env.UIParent, "All", function() end, 42)
        switch:SetActive(true)
        pairs_[#pairs_ + 1] = { "chosen part of the All | On switch", pairs_[1][2], { switch._msuf2Label:GetTextColor() } }
        for _, pair in ipairs(pairs_) do
            local ratio = Ratio(pair[2], pair[3])
            Check(ratio >= 4.5, string.format("%s %s%s: %s label at %.2f:1", accent[1], accent[2] or "", tint and " tinted" or "",
                pair[1], ratio))
            checked = checked + 1
        end
    end
end
Reset()
general.menuAccent, general.menuAccentColor, general.menuAccentTintSurfaces = "midnight", nil, false
T.ApplyMenuAccent()

------------------------------------------------------------------ the menu skin
-- Skins whose active fill is light, dark, or (with the gradient off) a solid light tone beside a black "blue" token
-- the skin does not draw (as Suite Dark): the label must read on the fill as the skin draws it.
local cases = {
    { name = "light gradient", palette = { active = { 0.86, 0.86, 0.86, 1 }, blue = { 0.70, 0.70, 0.70, 1 } },
        look = { gradient = true, gradientStrength = 1 } },
    { name = "dark gradient", palette = { active = { 0.14, 0.30, 0.62, 1 }, blue = { 0.10, 0.20, 0.45, 1 } },
        look = { gradient = true, gradientStrength = 1 } },
    { name = "light solid", palette = { active = { 0.62, 0.62, 0.62, 1 }, blue = { 0, 0, 0, 1 } }, look = { gradient = false } },
}
local palette, snapshot = cases[1].palette, cases[1].look
local base = { text = { 0.95, 0.95, 0.95, 1 }, title = { 1, 1, 1, 1 }, background = { 0.04, 0.04, 0.05, 1 },
    ink = { 0.07, 0.07, 0.08, 1 }, disabled = { 0.5, 0.5, 0.5, 1 } }
local api = {}
local skinClient = { SkinButton = function() return true, "applied" end, SkinFrame = function() return true, "applied" end,
    SetActive = function() end, Release = function() end, ReleaseAll = function() end }
function api:RegisterAddon() return skinClient end
function api:IsEnabled() return true end
function api:GetAppearanceSnapshot() return snapshot end
function api:GetColor(token)
    local color = palette[token] or base[token] or base.text
    return color[1], color[2], color[3], color[4]
end
api.OnAppearanceChanged = function() end
-- The bridge file runs again on its own, with the stub provider and its login event (as menu_appearance_presets_smoke).
local bridge, onEvent = {}, nil
local skinEnv = setmetatable({
    MapkoSkin = { GetAPI = function() return api end },
    CreateFrame = function()
        return { RegisterEvent = function() end, UnregisterEvent = function() end,
            SetScript = function(_, _, callback) onEvent = callback end }
    end,
    InCombatLockdown = function() return false end, hooksecurefunc = function() end,
    MSUF_DB = { general = { mapkoSkinMenus = true } },
}, { __index = env })
skinEnv._G = skinEnv
setfenv(assert(loadfile(root .. "/MidnightSimpleUnitFrames/Shell/UI/MSUF_MapkoSkin.lua")), skinEnv)("", bridge)
onEvent(nil, "PLAYER_LOGIN")
local Skin = bridge.MenuSkin
Check(Skin.IsActive(), "the stub skin did not take the menu")
-- A saved custom accent wins over the automatic skin. An explicit skin choice still owns the menu.
for _, hex in ipairs({ "ff0000", "ffffff" }) do
    Reset()
    general.menuAccent, general.menuAccentColor = "custom", hex
    T.ApplyMenuAccent()
    skinEnv.MSUF_DB.general = general
    general.mapkoSkinMenus = nil
    Skin.Refresh(nil, "profile")
    local colors = {}
    for _, key in ipairs({ "accent", "pillEdgeActive", "navPillEdgeActive", "pillActive", "navPillActive" }) do
        colors[key] = { unpack(T.colors[key]) }
    end
    Skin.BindColors(colors)
    Skin.Refresh(nil, "color")
    for key, color in pairs(colors) do
        local other = hex == "ffffff" and color[1] or 0
        Check(color[1] > 0.45 and color[2] == other and color[3] == other, key .. " lost " .. hex .. " under the automatic skin")
    end
    Check(not Skin.IsActive(), "the skin still owns custom buttons")
end
general.mapkoSkinMenus = true
Skin.Refresh(nil, "profile")
Check(Skin.IsActive(), "explicit skin choice was ignored")
Reset()
general.menuAccent, general.menuAccentColor = "midnight", nil
T.ApplyMenuAccent()
for _, case in ipairs(cases) do
    palette, snapshot = case.palette, case.look
    Skin.Refresh(nil, "color")
    local name, chosen = case.name, case.palette
    -- The ends of the fill the skin draws: "blue" only with the gradient on.
    local ends = case.look.gradient and { "active", "blue" } or { "active" }
    for _, kind in ipairs({ "selected tab", "primary button", "chosen switch part" }) do
        local button = kind == "chosen switch part" and M.EditorShellPanels.Button(env.UIParent, "All", function() end, 42)
            or T.Button(env.UIParent, "Run", 80, 24, { tab = kind == "selected tab", history = false, noSearch = true })
        button._msuf2Primary = kind == "primary button" or nil
        Skin.Button(button, kind ~= "primary button", false, function() end)
        local r, g, b = button._msuf2Label:GetTextColor()
        for _, token in ipairs(ends) do
            local ratio = Ratio({ r, g, b }, chosen[token])
            Check(ratio >= 4.5, string.format("skin %s: %s label on its %s fill at %.2f:1", name, kind, token, ratio))
            checked = checked + 1
        end
    end
end
-- A field that paints its own text color (the layer overview's number) keeps it when it gains and loses the focus.
do
    local box, focused = env.CreateFrame("EditBox", nil, env.UIParent), false
    box.HasFocus = function() return focused end
    box._msuf2OwnTextColor = true
    box:SetTextColor(0.2, 0.9, 0.3, 1)
    for _, focus in ipairs({ true, false }) do
        focused = focus
        Skin.Surface(box, "input", function() end, focus, nil, 7)
        local r, g, b = box:GetTextColor()
        Check(math.abs(r - 0.2) < 0.01 and math.abs(g - 0.9) < 0.01 and math.abs(b - 0.3) < 0.01,
            ("the skin repainted a field's own text color to %.2f %.2f %.2f"):format(r, g, b))
        checked = checked + 1
    end
end

------------------------------------------------------------------ the selected tab's label above its fill
-- A sticky page header raises the head: the frame levels of tab and fill move, the label must stay on top.
Check(M.Open("home"), "the menu did not open")
w:RunTimers()
World.FireScript(M.navButtons.uf_player, "OnClick", "LeftButton")
w:RunTimers()
local selector = M.cache.looks_units.looksUI.selector
local tab = selector.buttons[1]
local selection = Check(tab._msuf2SelectionMotion, "the head tab has no selection fill")
local host = tab._msuf2MotionForeground
tab:SetFrameLevel(40)
host:SetFrameLevel(41)
selection.driver:SetFrameLevel(41)
selection.driver.art:SetFrameLevel(42)
M.Widgets.RefreshSelectionMotion(selector, true)
Check(host:GetFrameLevel() > selection.driver.art:GetFrameLevel(),
    "the selected tab's label (level " .. host:GetFrameLevel() .. ") sits under its fill (level " .. selection.driver.art:GetFrameLevel() .. ")")
-- Editor scope tabs share the rounded ScopeOverrideBar pill fill (no square picture ring), keep
-- their dropdown chevron in the foreground host, and paint carried motion on frame 0 without flashing.
Check(not tab._msuf2Picture, "the head tab opted into the square picture selection ring")
Check(not (selection.driver.art._msuf2Ring and selection.driver.art._msuf2Ring:IsShown()),
    "the head tab's moving fill drew a square picture ring over the rounded pill")
local chevronTab = selector.buttons[#selector.buttons]
if chevronTab and chevronTab._msuf2TabChevron then
    Check(chevronTab._msuf2TabChevron:GetParent() == chevronTab._msuf2MotionForeground,
        "the dropdown chevron sits under the moving tab fill")
end
local prevReduced = T.ReducedMotionEnabled
T.ReducedMotionEnabled = function() return false end
local allWidth = selection.driver.art:GetWidth()
World.FireScript(selector.buttons[3], "OnClick", "LeftButton")
local ufSelector = M.cache.uf_editor.editorUI.selector
local ufSelection = Check(ufSelector.buttons[3]._msuf2SelectionMotion, "the unit editor head tab has no selection fill")
local ufDriver = Check(ufSelection.driver, "the unit editor head tab has no selection driver")
Check(not ufSelector.buttons[3]._msuf2Picture and not (ufDriver.art._msuf2Ring and ufDriver.art._msuf2Ring:IsShown()),
    "the unit editor head tab drew a square picture ring over the rounded pill")
Check(ufDriver:GetScript("OnUpdate") ~= nil, "switching from All frames to Target did not animate")
Check(math.abs(ufDriver.art:GetWidth() - allWidth) < 0.01,
    ("carried tab motion started at width %.1f instead of %.1f on frame 0"):format(ufDriver.art:GetWidth(), allWidth))
T.ReducedMotionEnabled = prevReduced
T.StopAllMenuAnimations()

-- Closed-window skin refresh deferral (S2): per-root buckets defer closed windows
-- independently (even while another window or loose text is visible), flush text
-- colors immediately even if a window opens in combat, and flush records on show/regen.
do
    local b2, onEv2, inCombat = {}, nil, false
    local textCol = { 0.1, 0.2, 0.3, 1 }
    local appearance2 = { gradient = false }
    local api2 = {
        RegisterAddon = function() return skinClient end,
        IsEnabled = function() return true end,
        GetAppearanceSnapshot = function() return appearance2 end,
        GetColor = function(_, token)
            if token == "muted" then return 0.13, 0.2, 0.3, 1 end
            return unpack(textCol)
        end,
        OnAppearanceChanged = function() end,
    }
    local env2 = setmetatable({
        MapkoSkin = { GetAPI = function() return api2 end },
        CreateFrame = function()
            return { RegisterEvent = function() end, UnregisterEvent = function() end,
                SetScript = function(_, _, cb) onEv2 = cb end }
        end,
        InCombatLockdown = function() return inCombat end, hooksecurefunc = function() end,
        MSUF_DB = { general = { mapkoSkinMenus = true } },
    }, { __index = env })
    env2._G = env2
    setfenv(assert(loadfile(root .. "/MidnightSimpleUnitFrames/Shell/UI/MSUF_MapkoSkin.lua")), env2)("", b2)
    onEv2(nil, "PLAYER_LOGIN")
    local S2 = b2.MenuSkin
    local pal = { text = { 0.9, 0.9, 0.9, 1 }, muted = { 0.5, 0.5, 0.5, 1 } }
    S2.BindColors(pal)
    local hiddenWin = env.CreateFrame("Frame", nil, env.UIParent)
    hiddenWin:Hide()
    local otherWin = env.CreateFrame("Frame", nil, env.UIParent)
    otherWin:Show()
    local child = env.CreateFrame("Frame", nil, hiddenWin)
    local fs = child:CreateFontString(nil, "OVERLAY")
    local otherFs = otherWin:CreateFontString(nil, "OVERLAY")
    local looseFs = env.UIParent:CreateFontString(nil, "OVERLAY")
    local textCalls, paintCalls, otherCalls, looseCalls, lastR = 0, 0, 0, 0, nil
    local origSet = fs.SetTextColor
    fs.SetTextColor = function(self, r, g, b, a) textCalls, lastR = textCalls + 1, r; return origSet(self, r, g, b, a) end
    local origOther = otherFs.SetTextColor
    otherFs.SetTextColor = function(self, r, g, b, a) otherCalls = otherCalls + 1; return origOther(self, r, g, b, a) end
    local origLoose = looseFs.SetTextColor
    looseFs.SetTextColor = function(self, r, g, b, a) looseCalls = looseCalls + 1; return origLoose(self, r, g, b, a) end
    S2.TrackText(fs, pal.text)
    S2.TrackText(otherFs, pal.text)
    S2.TrackText(otherFs, pal.muted) -- reused before its first window assignment
    S2.TrackText(looseFs, pal.text)
    S2.TrackPaint(child, function() paintCalls = paintCalls + 1 end)
    textCol = { 0.4, 0.5, 0.6, 1 }
    S2.Refresh(nil, "color")
    Check(textCalls == 0 and paintCalls == 0 and otherCalls == 1 and looseCalls == 1,
        ("per-root deferral failed (hiddenT=%d hiddenP=%d otherT=%d looseT=%d)"):format(textCalls, paintCalls, otherCalls, looseCalls))
    Check(otherFs:GetTextColor() == 0.13, "first refresh ignored a pooled label's new color")
    -- Opening the hidden window in combat still flushes text color immediately; records wait for combat end.
    inCombat = true
    hiddenWin:Show()
    World.FireScript(hiddenWin, "OnShow")
    Check(textCalls == 1 and math.abs((lastR or 0) - 0.4) < 0.01 and paintCalls == 0,
        ("combat OnShow did not flush text immediately or painted records in combat (t=%d p=%d r=%s)"):format(textCalls, paintCalls, tostring(lastR)))
    inCombat = false
    onEv2(nil, "PLAYER_REGEN_ENABLED")
    Check(paintCalls == 1, "combat end did not flush deferred record paint")
    textCol = { 0.8, 0.2, 0.1, 1 }
    S2.Refresh(nil, "color")
    Check(textCalls == 3 and paintCalls == 2 and math.abs((lastR or 0) - 0.8) < 0.01,
        "visible-window Skin.Refresh did not repaint immediately")

    -- A pooled row can change color both after assignment and between a hidden refresh and OnShow.
    hiddenWin:Hide()
    S2.TrackText(otherFs, pal.text)
    S2.TrackText(looseFs, pal.muted)
    S2.Refresh(nil, "color")
    Check(otherFs:GetTextColor() == 0.8 and looseFs:GetTextColor() == 0.13, "visible or loose label kept its first color")
    Check(textCalls == 3, "hidden label painted before OnShow")
    S2.TrackText(fs, pal.muted)
    hiddenWin:Show()
    World.FireScript(hiddenWin, "OnShow")
    Check(textCalls == 4 and lastR == 0.13, "OnShow ignored a new color assigned while hidden")

    -- Warning notes have their own tone until the row returns to a palette color.
    local warning = { 1, 0.5, 0.1, 1 }
    S2.TrackText(fs, warning)
    S2.TrackText(looseFs, warning)
    fs:SetTextColor(unpack(warning))
    looseFs:SetTextColor(unpack(warning))
    S2.Refresh(nil, "color")
    Check(lastR == 1 and looseFs:GetTextColor() == 1, "skin overwrote a warning tone")
    appearance2.windowActionStyle = "native"
    S2.Refresh(nil, "windowAction")
    Check(lastR == 1 and looseFs:GetTextColor() == 1, "a full repaint overwrote a warning tone")
    appearance2.windowActionStyle = nil
    S2.TrackText(fs, pal.text)
    S2.TrackText(looseFs, pal.muted)
    S2.Refresh(nil, "color")
    Check(lastR == 0.8 and looseFs:GetTextColor() == 0.13, "row did not resume palette updates after a warning")
    checked = checked + 1
end
print("menu_accent_contrast_contract " .. client .. ": ok (" .. checked .. " label pairs)")
