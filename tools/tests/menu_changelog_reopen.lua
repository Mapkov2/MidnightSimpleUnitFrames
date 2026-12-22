local root = assert(arg[1])
for row in io.lines(root .. "/MidnightSimpleUnitFrames_Options/State/MSUF_ChangelogFull.lua") do
    assert(not row:find("^K\t.*\t\r?$"), "compact changelog link ends in a tab")
end
local badgeTemplate
local mw = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().Open(root, arg[2] or "Mainline", {
    page = "home",
    beforeOptions = function(world)
        -- A client with the native GCD duration, as in menu_player_timer_bars_smoke.
        if arg[2] == "Mainline" then
            world.env.C_Spell = setmetatable({ GetSpellCooldownDuration = function() end }, { __index = world.env.C_Spell })
        end
        world.env.NewFeatureLabelMixin = {}
        local CreateFrame = world.env.CreateFrame
        world.env.CreateFrame = function(kind, name, parent, template, ...)
            local frame = CreateFrame(kind, name, parent, template, ...)
            if template == "NewFeatureLabelTemplate" or template == "NewFeatureLabelNoAnimateTemplate" then
                badgeTemplate = template
                frame.Glow = frame:CreateTexture()
                function frame:GetTextWidth() return 30 end
            end
            return frame
        end
    end,
})
local M = mw.M
local button = assert(mw.win.status.seeNewFeaturesButton)
local badge = assert(button._msuf2NewBadge)
local label = button._msuf2Label
local unreadWidth = button:GetWidth()
assert(M.HasUnseenChangelog() and button._msuf2Active, "unread release does not emphasize the whole toolbar button")
assert(badge:IsShown() and badgeTemplate == "NewFeatureLabelNoAnimateTemplate", "unread release badge is missing or pulsing")
assert(not badge.Glow:IsShown(), "badge glow spills past the button")
local point, relative, relativePoint, x, y = badge:GetPoint()
assert(point == "CENTER" and relative == label and relativePoint == "RIGHT" and x > 15 and y == 0,
    "NEW badge should follow the label on the same line")
local labelPoint, labelRelative, labelRelativePoint, labelX = label:GetPoint()
assert(labelPoint == "CENTER" and labelRelative == button and labelRelativePoint == "CENTER", "label is not anchored to button center")
local labelHalfWidth = label:GetStringWidth() * 0.5
local left = labelX - labelHalfWidth
local right = labelX + labelHalfWidth + x + badge:GetTextWidth() * 0.5
assert(math.abs(left + right) < 0.01, "label and NEW badge are not centered as a group")
assert(right <= unreadWidth * 0.5 - 12, "label and NEW badge do not fit inside the button")
button:Click()
mw:RunTimers()
assert(M.activeKey == "changelog" and not M.HasUnseenChangelog(), "toolbar click did not acknowledge the open release")
assert(not button._msuf2Active and not badge:IsShown(), "read release kept the unread style")
assert(button:GetWidth() == unreadWidth, "click moved the toolbar hit targets")
local _, _, _, centeredX = label:GetPoint()
assert(centeredX == 0, "read button label did not return to center")
mw.win:RefreshStatus()
assert(not button._msuf2Active and not badge:IsShown(), "refresh resurrected a read release")
local data = mw.world.options.MSUF_FullChangelog
local version = data.currentVersion
data.currentVersion = "next-test-update"
mw.win:RefreshStatus()
assert(button._msuf2Active and badge:IsShown() and button._msuf2NewBadge == badge, "next release did not reuse the unread style")
data.currentVersion = version
mw.win:RefreshStatus()
assert(not button._msuf2Active and not badge:IsShown(), "restoring the read version kept the unread style")
local scroll = assert(M.scrollFrame)
scroll:SetVerticalScroll(120)
assert(scroll:GetVerticalScroll() > 0, "changelog fixture did not scroll")
button:Click()
mw:RunTimers()
assert(scroll:GetVerticalScroll() == 0, "toolbar did not return to the latest notes at the top of the changelog")
local frames, entry = mw:Frames(), M.cache.changelog
local counts = {}
for i = 1, 3 do
    M.SelectPage("home")
    assert(M.OpenSeeNewFeatures())
    mw:RunTimers()
    counts[i] = mw:Frames() - frames
end
print("changelog reopen frames: " .. table.concat(counts, ","))
assert(mw:Frames() == frames and M.cache.changelog == entry, "unchanged changelog rebuilt its frame tree")

do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local shared = M.UnitSectionsShared
    local reads = 0
    local getFactory = shared.FactoryProfile
    shared.FactoryProfile = function()
        reads = reads + 1
        return getFactory()
    end
    local link = {
        pageKey = "uf_player", sectionId = "text", controlId = "menu2.uf_player.unit.text.power.full_value_short",
        settingKey = "player.powerFullValueShort", prepareKind = "menuTab", prepareValue = "power",
        query = "power text short numbers", label = "Short numbers",
    }
    assert(not M.cache.uf_editor, "cold changelog test prebuilt the unit editor")
    -- A rendered link of the shown release is clicked cold. The fixture body has no width yet, so the first reveal waits for the
    -- editor's first layout: the click counts as done (no "Menu link unavailable") and the layout paints the row.
    local bullets
    for _, release in ipairs(data.entries) do
        if release.version == M.changelogSelectedVersion then bullets = release.sections[1].bullets end
    end
    bullets[#bullets + 1] = { text = "Cold changelog link", link = link }
    M.InvalidatePage("changelog")
    assert(M.SelectPage("changelog"))
    mw:RunTimers()
    local rendered
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame:GetParent() == M.cache.changelog.wrapper and frame:GetScript("OnClick") then
            for _, region in ipairs({ frame:GetRegions() }) do
                if region.GetText and (region:GetText() or ""):find("Cold changelog link", 1, true) == 1 then rendered = frame end
            end
        end
    end
    assert(rendered, "the shown release did not render the cold changelog link")
    local feedback, showFeedback = {}, M.ShowStatusFeedback
    M.ShowStatusFeedback = function(text) feedback[#feedback + 1] = text end
    rendered:Click()
    M.ShowStatusFeedback = showFeedback
    assert(#feedback == 0, "a cold changelog link click reported: " .. tostring(feedback[1]))
    bullets[#bullets] = nil
    M.InvalidatePage("changelog")
    assert(M.activeKey == "uf_editor", "cold changelog link did not open the unit editor")
    local ui = Rows.Open(mw, "player")
    assert(ui.inspectedSetting and ui.inspectedSetting.savedKey == link.settingKey, "cold changelog link lost the Power Text setting")
    mw:RunTimers()
    local cold = ui.unitEditorWidgets[ui.inspectedSetting.key]
    assert(cold and cold:IsVisible(), "the first layout did not reveal the Power Text row of a cold changelog link")
    M.SelectPage("changelog")
    mw:RunTimers()
    assert(M.OpenChangelogMenuLink(link), "cached changelog link did not focus the exact Power Text control")
    mw:RunTimers()
    local widget = ui.unitEditorWidgets[ui.inspectedSetting.key]
    assert(M.activeKey == "uf_editor" and widget and widget:IsVisible(), "the changelog link did not reveal the Power Text control")
    assert(reads == 0, "changelog navigation walked the factory profile outside a reset")
    shared.FactoryProfile = getFactory
end

local countdown = {
    text = "PvP countdown",
    link = {
        pageKey = "uf_player", sectionId = "status_icons", controlId = "menu2.uf_player.unit.status.pvp.countdown",
        settingKey = "player.pvpIndicatorCountdownEnabled", prepareKind = "unitStatus", prepareValue = "statusPvp",
        query = "show pvp countdown", label = "Show PvP countdown",
    },
}
local isForever = mw.core.Client.IsForever == true
if not isForever then
    local bridge = M.SearchBridge
    local original = bridge.OpenSearchTarget
    local attempted = false
    bridge.OpenSearchTarget = function()
        attempted = true
        return false
    end
    assert(not M.OpenChangelogMenuLink(countdown.link) and not attempted, "changelog routed an unavailable countdown control")
    bridge.OpenSearchTarget = original
end
local text, link = M.GetChangelogBullet(countdown)
assert(text == countdown.text and (link ~= nil) == isForever, "countdown link visibility differs from its menu control")
if isForever then
    assert(M.OpenChangelogMenuLink(link), "countdown link did not open the Forever setting")
end

local function FindButton(entry, matches)
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame:GetParent() == entry.wrapper and frame:GetScript("OnClick") and matches(frame) then return frame end
    end
end

button:Click()
mw:RunTimers()
local current = assert(M.cache.changelog)
local olderVersion = data.entries[2].version
local function IsVersion(header, expected)
    local headerLabel = header._msuf2Label
    return headerLabel and headerLabel:GetText():find(expected .. "  -  ", 1, true) == 1
end
local function Older(header) return IsVersion(header, olderVersion) end
local older = assert(FindButton(current, Older), "older release button is missing")
local _, _, _, _, oldY = older:GetPoint()
scroll:SetVerticalScroll(-oldY - 8)
older:Click()
mw:RunTimers()
local selected = assert(FindButton(M.cache.changelog, Older), "older release disappeared after selection")
local _, _, _, _, selectedY = selected:GetPoint()
assert(M.changelogSelectedVersion == olderVersion and scroll:GetVerticalScroll() == -selectedY - 8,
    "selecting older notes scrolled past their heading")
button:Click()
assert(M.cache.changelog == current and scroll:GetVerticalScroll() == 0, "toolbar did not restore the latest cached release")

local function FindHighlight(prefix)
    return FindButton(M.cache.changelog, function(frame)
        for _, region in ipairs({ frame:GetRegions() }) do
            if region.GetText and (region:GetText() or ""):find(prefix, 1, true) == 1 then return true end
        end
    end)
end
if version ~= "7.0.4" then
    local release = assert(FindButton(current, function(header) return IsVersion(header, "7.0.4") end))
    release:Click()
end
local castbarLink = assert(FindHighlight("Player castbar Force Off"), "7.0.4 has no clickable castbar highlight")
M.scrollFrame:SetVerticalScroll(123)
local offset = M.scrollFrame:GetVerticalScroll()
assert(offset > 0, "the release fixture is not scrolled")
castbarLink:Click()
local editor = M.EditorPilot.Open("player")
assert(M.activeKey == "uf_editor" and editor.scope == "player" and editor.inspectedKey == "Castbar"
    and editor.inspectedSetting and editor.inspectedSetting.savedKey == "general.castbarPlayerBackend",
    "rendered castbar highlight did not open the Player castbar setting in the editor")
local release = M.changelogSelectedVersion
assert(M.GoBackPage() and M.activeKey == "changelog")
mw:RunTimers()
assert(M.changelogSelectedVersion == release and M.scrollFrame:GetVerticalScroll() == offset, "Back lost the scrolled release")
assert(M.GoForwardPage() and M.activeKey == "uf_editor" and editor.inspectedSetting.savedKey == "general.castbarPlayerBackend",
    "Forward lost the linked castbar setting")
assert(M.GoBackPage() and M.activeKey == "changelog")
local auraBarsLink = FindHighlight("Aura Lanes and Bars")
assert((auraBarsLink ~= nil) == (mw.core.Client.IsRetail == true), "aura highlight link visibility differs from the Bars tab")
if auraBarsLink then
    auraBarsLink:Click()
    local setting = editor.inspectedSetting
    local widget = setting and editor.unitEditorWidgets[setting.key]
    assert(M.activeKey == "uf_editor" and setting and setting.savedKey == "auras3.perUnit.player.layoutShared.buffShowAuraBars"
        and widget and widget:IsVisible(), "aura highlight did not open the Player Buffs Bars toggle")
end

assert(M.SelectPage("changelog"))
local outlineLink = assert(FindHighlight("Outline Settings gear"), "outline highlight has no direct link")
outlineLink:Click()
local defaults = assert(M.cache.frame_defaults and M.cache.frame_defaults.editorUI, "outline link missed Frame Defaults")
defaults.body:SetSize(1250, 540)
defaults.inspectorPanel:SetSize(380, 470)
defaults:Layout()
mw:RunTimers()
local outline = defaults.inspectedSetting
local outlineWidget = outline and defaults.unitEditorWidgets[outline.key]
assert(M.activeKey == "frame_defaults" and defaults.scope == "all frames" and outline and outline.savedKey == "bars.barOutlineThickness"
    and outlineWidget and outlineWidget:IsVisible(), "outline highlight did not open the Frame Outline thickness slider")

local arenaLink = { pageKey = "uf_arena", sectionId = "arena", controlId = "test.arena" }
local _, visibleArenaLink = M.GetChangelogBullet({ text = "Arena", link = arenaLink })
assert((visibleArenaLink ~= nil) == mw.core.Client.SupportsUnit("arena"), "unavailable arena highlight stayed clickable")

-- Every link the notes show opens its own setting; a setting this client does not have stays plain text.
local visited, clickable = {}, {}
for _, entry in ipairs(data.entries) do
    for _, section in ipairs(entry.sections) do
        for _, bullet in ipairs(section.bullets) do
            local target = type(bullet) == "table" and bullet.link
            if target then assert(type(target.settingKey) == "string", "changelog link lost its settingKey") end
            local route = target and table.concat({ target.pageKey, target.controlId, target.settingKey, target.prepareValue }, "|")
            if target and not visited[route] then
                visited[route] = true
                local _, shown = M.GetChangelogBullet(bullet)
                clickable[target.controlId] = shown ~= nil
                assert(not shown or M.OpenChangelogMenuLink(shown), entry.version .. " shows a dead link: " .. route)
                mw:RunTimers()
            end
        end
    end
end
local client = mw.core.Client
for control, expected in pairs({
    ["menu2.opt.colors.advanced.npc.tap.denied.gray"] = client.SupportsTapDenied,
    ["menu2.opt.fonts.global.name.shortening.character.name.parts"] = client.HasCharacterSurnames,
    ["menu2.swingtimers.swing.enabled"] = isForever,
    ["menu2.gf_layout.group.field.buffcoverageenabled"] = isForever,
    ["menu2.classpower.advanced.behavior.sweeping"] = client.SupportsClassResource("SWEEPING_STRIKES"),
    ["menu2.classpower.advanced.resource.extras.show.ignore.pain"] = client.IsRetail == true and not isForever,
    ["menu2.opt.castbar.global.gcd.gcd.bar.detached"] = M.CastbarGCDBarSupported(),
    ["menu2.classpower.advanced.style.text.mode"] = true,
}) do
    assert(clickable[control] == expected, control .. " is " .. (clickable[control] and "" or "not ") .. "clickable on this client")
end

mw.core.SuiteLink.GetChangelog = function()
    return { entries = { { version = "Suite latest" }, { version = "Suite older" } } }
end
M.changelogSource = nil
M.InvalidatePage("changelog")
assert(M.SelectPage("changelog"))
local function SourceTab(label)
    return assert(FindButton(M.cache.changelog, function(frame)
        return frame._msuf2Label and frame._msuf2Label:GetText() == label
    end))
end
local coreEntry = M.cache.changelog
SourceTab("MSUF"):Click()
assert(M.cache.changelog == coreEntry, "clicking the active source discarded its cached entries")
SourceTab("MSUF Suite"):Click()
assert(M.suiteChangelogSelectedVersion == "Suite latest" and not M.HasUnseenChangelog(), "Suite notes did not open and clear their badge")
M.suiteChangelogSelectedVersion = "Suite older"
assert(M.SelectPage("changelog"))
button:Click()
assert(M.suiteChangelogSelectedVersion == "Suite latest", "toolbar did not reopen the newest Suite notes without currentVersion")
