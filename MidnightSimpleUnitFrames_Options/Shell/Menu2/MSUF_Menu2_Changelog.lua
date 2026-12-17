-- Menu2 full changelog page with direct links from release highlights to the
-- owning Menu2 controls. Both payloads (the compact State/MSUF_Changelog.lua
-- and the full history) are bundled with the LoD Options addon; core parses no
-- changelog at login.
local _, MSUF = ...
MSUF = MSUF or {}
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/Menu2/MSUF_Menu2_Changelog.lua")

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local T = M.Theme
local CreateFrame = CreateFrame
local max = math.max
local tostring = tostring
local type = type

local Tr = M.Tr

-- A release history is usable only when its first entry is a table.
local function UsableHistory(data)
    if type(data) == "table" and type(data.entries) == "table" and type(data.entries[1]) == "table" then
        return data
    end
end

local function ChangelogData()
    return UsableHistory(MSUF.MSUF_FullChangelog) or UsableHistory(MSUF.MSUF_Changelog)
end

-- The optional Suite owns its release history. It loads with MSUF_Suite_Options,
-- which the Suite attaches as soon as this options addon has loaded.
local function SuiteChangelogData()
    return UsableHistory(MSUF.SuiteLink.GetChangelog())
end

local function SourceData(source)
    if source == "suite" then return SuiteChangelogData() end
    return ChangelogData()
end
local function SelectedField(source)
    return source == "suite" and "suiteChangelogSelectedVersion" or "changelogSelectedVersion"
end
local function SeenField(source)
    return source == "suite" and "seenSuiteChangelogVersion" or "seenChangelogVersion"
end

local function ChangelogLinkSupported(link)
    if type(link) ~= "table" or not M.SupportsSearchTarget(link.pageKey, link.settingKey, link.prepareKind, link.prepareValue) then
        return false
    end
    if link.settingKey == "player.pvpIndicatorCountdownEnabled" then
        return MSUF.UF.Config.Status.SupportsPVPCountdown("player")
    end
    if link.pageKey == "classpower" and (link.sectionId == "classpower_resource_pain" or link.sectionId == "classpower_resource_arcane") then
        return MSUF.Client.IsRetail == true and not MSUF.Client.IsForever
    end
    return true
end

function M.GetChangelogBullet(value)
    if type(value) == "table" then
        return tostring(value.text or ""), ChangelogLinkSupported(value.link) and value.link or nil
    end
    return tostring(value or ""), nil
end

local function OpenMenuLink(link)
    if not ChangelogLinkSupported(link) then return false end
    local pageKey = tostring(link.pageKey or "")
    local query = tostring(link.query or "")
    local label = tostring(link.label or query)
    local sectionId = tostring(link.sectionId or "")
    local controlId = tostring(link.controlId or "")
    if pageKey == "" or sectionId == "" or controlId == "" then return false end

    local bridge = M.SearchBridge
    if bridge and type(bridge.OpenSearchTarget) == "function" then
        local exactTarget = {
            pageKey = pageKey,
            sectionId = sectionId,
            controlId = controlId,
            settingKey = tostring(link.settingKey or ""),
            prepareKind = tostring(link.prepareKind or ""),
            prepareValue = tostring(link.prepareValue or ""),
        }
        local route = { accordion = { [pageKey .. ":" .. sectionId] = true } }
        local called, opened, focused, exact = bridge.OpenSearchTarget(
            pageKey, query ~= "" and query or label, label, nil, route, exactTarget)
        if called and opened == true and focused == true and exact == true then return true end
    end
    return false
end
M.OpenChangelogMenuLink = OpenMenuLink

local function SelectChangelog(offset)
    if not M.SelectPage("changelog") then return false end
    M.scrollFrame:SetVerticalScroll(offset or 0)
    return true
end

local function AddSourceTabs(root, rows, source)
    for index, tab in ipairs({ { key = "msuf", label = "MSUF" }, { key = "suite", label = "MSUF Suite" } }) do
        local tabKey = tab.key
        local button = T.Button(root, tab.label, 164, 30)
        rows[#rows + 1] = { region = button, tab = index, gap = index == 1 and 0 or 42 }
        if T.CenterButtonLabel then T.CenterButtonLabel(button) end
        if source == tabKey and T.SkinPrimaryButton then T.SkinPrimaryButton(button) end
        button:SetScript("OnClick", function()
            if M.BlockCombatAction() or source == tabKey then return end
            M.changelogSource = tabKey
            if SelectChangelog() then M.MarkChangelogSeen(tabKey) end
        end)
    end
end

-- Wrapped left-aligned release text; returns the height it needs.
local function FlowText(fs, width)
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(true) end
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
    if fs.SetSpacing then fs:SetSpacing(3) end
    return max(14, (fs.GetStringHeight and fs:GetStringHeight()) or 0, (fs.GetHeight and fs:GetHeight()) or 0)
end

-- Account-wide on purpose: a profile switch must not resurrect release notes
-- the player has already read. Re-resolved on every call because profile repair
-- and a full reset replace the SavedVariables root (see MSUF_UpgradeHighlights).
local function SeenStore(create)
    local gdb = MSUF_GlobalDB
    if type(gdb) ~= "table" then
        if not create then return nil end
        gdb = MSUF.ExportPublic("MSUF_GlobalDB", {})
    end
    if type(gdb.global) ~= "table" then
        if not create then return nil end
        gdb.global = {}
    end
    return gdb.global
end

-- Only the Options addon owns the copy, artwork and exact navigation targets.
-- The account receipt is independent of the version badges for Core and Suite.
local UPDATE_ROWS = {
    {
        title = "Divide your health bar", body = "Fine lines mark every 10% of your health.",
        link = { pageKey = "uf_player", sectionId = "frame_basics", controlId = "menu2.uf_player.unit.basics.health_tenths",
            settingKey = "player.healthTenths", query = "10 HP segments", label = "10 HP segments" },
    },
    {
        title = "Space out party targets", body = "Adjust the gap between your party members' target frames.",
        link = { pageKey = "gf_layout", sectionId = "party_targets", controlId = "menu2.gf_layout.group.field.targetsspacing",
            settingKey = "gf_party.targetsSpacing", query = "Target spacing", label = "Target spacing",
            prepareKind = "groupScope", prepareValue = "party" },
    },
    {
        title = "Animate your health bar", body = "Add a glow or a moving highlight with Texture Layers.",
        link = { pageKey = "uf_player", sectionId = "texture_layer", controlId = "menu2.uf_player.unit.texture_layer.motion",
            settingKey = "player.texLayer2Motion", query = "HP bar animation", label = "HP bar animation",
            prepareKind = "unitTextureLayer", prepareValue = "2_motion" },
        enable = { pageKey = "uf_player", sectionId = "texture_layer", controlId = "menu2.uf_player.unit.texture_layer.enabled",
            settingKey = "player.texLayer2Enabled", query = "Enable Texture Layer", label = "Enable Texture Layer",
            prepareKind = "unitTextureLayer", prepareValue = "2_setup" },
    },
}

-- Wayfarer's plaque and warm sweep, scaled for the popup. Use the Core
-- renderer with a fixed sample, without decoding or applying a profile.
local function PaintHealthSample(sample)
    MSUF.TextureLayer.PaintSample(sample, nil, 84, 100, nil, {
        texLayerEnabled = true, texLayerSourceMode = "CUSTOM", texLayerColorMode = "CUSTOM",
        texLayerCustomTexturePath = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Presets\\WayfarerPlaque.tga",
        texLayerSizeMode = "MANUAL", texLayerWidth = 80, texLayerHeight = 10,
        texLayerAnchor = "TOP", texLayerOffsetY = 10, texLayerLevel = 2,
        texLayer2Enabled = not T.ReducedMotionEnabled(), texLayer2Motion = "SWEEP", texLayer2Level = 3,
        texLayer2MotionSpeed = 0.65, texLayer2MotionStrength = 0.48, texLayer2MotionClip = true,
        texLayer2ColorMode = "CUSTOM", texLayer2ColorR = 1, texLayer2ColorG = 0.89, texLayer2ColorB = 0.68,
    })
end

local function UpdateHealthSample(parent)
    local sample = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    sample:SetSize(90, 14)
    sample:SetPoint("LEFT", parent, "LEFT", 16, -5)
    local track = PixelLayoutRegion(sample:CreateTexture(nil, "BACKGROUND"))
    track:SetAllPoints()
    track:SetColorTexture(0.10, 0.18, 0.20, 1)
    local bar = PixelLayoutRegion(CreateFrame("StatusBar", nil, sample))
    bar:SetAllPoints()
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(0.08, 0.68, 0.56, 1)
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(84)
    sample.hpBar = bar
    return sample
end

local function UpdateIcon(parent, index)
    if index == 3 then return UpdateHealthSample(parent) end
    local art = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    art:SetSize(94, 32)
    art:SetPoint("LEFT", parent, "LEFT", 16, 0)
    local function Strip(x, y, w, h, color, alpha)
        local bar = PixelLayoutRegion(art:CreateTexture(nil, "ARTWORK"))
        bar:SetPoint("TOPLEFT", art, "TOPLEFT", x, -y)
        bar:SetSize(w, h)
        bar:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    end
    local colors = T.colors
    if index == 1 then
        for i = 0, 9 do Strip(i * 9, 5, 8, 17, i < 7 and colors.ok or colors.muted, i < 7 and 1 or 0.22) end
        Strip(0, 24, 76, 3, colors.coreHot)
    else
        Strip(5, 1, 76, 7, colors.coreHot)
        Strip(5, 13, 57, 7, colors.ok)
        Strip(5, 25, 68, 7, colors.accent2)
    end
    return art
end

local function ReleaseTooltip(self)
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function UpdateRow(card, data, index, dismiss)
    local row = PixelLayoutRegion(CreateFrame("Button", nil, card))
    local wash = PixelLayoutRegion(row:CreateTexture(nil, "HIGHLIGHT"))
    wash:SetAllPoints(row)
    wash:SetColorTexture(T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], 0.12)
    local line = PixelLayoutRegion(row:CreateTexture(nil, "BACKGROUND"))
    line:SetPoint("TOPLEFT", row, "TOPLEFT", 12, 0)
    line:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, 0)
    line:SetHeight(1)
    line:SetColorTexture(T.colors.border[1], T.colors.border[2], T.colors.border[3], 1)
    local arrow = PixelLayoutRegion(row:CreateTexture(nil, "OVERLAY"))
    arrow:SetSize(10, 10)
    arrow:SetTexture(T.media.collapseArrow)
    arrow:SetPoint("RIGHT", row, "RIGHT", -16, 0)
    local function Target()
        if data.enable and not (MSUF_DB.player and MSUF_DB.player.texLayer2Enabled) then return data.enable end
        return data.link
    end
    local function EnableHint()
        return string.format(Tr("Enable this layer, then select %s."), Tr("Motion"))
    end
    function row:Refresh()
        self.releaseLink = Target()
        if index == 3 then PaintHealthSample(self.art) end
    end
    row.art = UpdateIcon(row, index)
    row.heading = T.Font(row, "GameFontNormal", data.title, T.colors.text, "card")
    row.summary = T.Font(row, "GameFontHighlightSmall", data.body, T.colors.muted, "body")
    row:SetScript("OnClick", function()
        if M.BlockCombatAction() then return end
        local link = Target()
        dismiss()
        if not OpenMenuLink(link) then
            M.ShowStatusFeedback(Tr("Menu link unavailable"), "danger", 1.6, true)
        elseif link == data.enable then
            M.ShowStatusFeedback(EnableHint(), "info", 5, true)
        end
    end)
    M.AddTooltip(row, function() return Target().label end, function()
        if Target() == data.enable then return EnableHint() end
        return "Opens and highlights this feature's setting."
    end, { hook = true })
    row:HookScript("OnHide", ReleaseTooltip)
    return row
end

local function LayoutUpdatePopup(card, width)
    card:SetWidth(width)
    local height = max(54, FlowText(card.title, width - 78) + 32)
    local inset = width >= 480 and 122 or 16
    for _, row in ipairs(card.rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", card, "TOPLEFT", 2, -height)
        row:SetPoint("TOPRIGHT", card, "TOPRIGHT", -2, -height)
        row.art:SetShown(inset > 16)
        local textWidth = width - inset - 44
        local headH = FlowText(row.heading, textWidth)
        local bodyH = FlowText(row.summary, textWidth)
        local rowH = max(58, headH + bodyH + 22)
        local offset = math.floor((rowH - headH - bodyH - 4) / 2)
        row.heading:ClearAllPoints()
        row.heading:SetPoint("TOPLEFT", row, "TOPLEFT", inset, -offset)
        row.summary:ClearAllPoints()
        row.summary:SetPoint("TOPLEFT", row, "TOPLEFT", inset, -offset - headH - 4)
        row:SetHeight(rowH)
        height = height + rowH
    end
    local all, done = card.allChanges, card.done
    local doneWidth = math.min(T.MeasureButtonWidth(done, 116), width - 36)
    local allWidth = math.min(T.MeasureButtonWidth(all, 128), width - 36)
    done:SetWidth(doneWidth)
    all:SetWidth(allWidth)
    all:ClearAllPoints()
    if doneWidth + allWidth + 48 > width then
        all:SetPoint("BOTTOMRIGHT", done, "TOPRIGHT", 0, 8)
        height = height + 38
    else
        all:SetPoint("RIGHT", done, "LEFT", -10, 0)
    end
    card:SetHeight(height + 62)
end

-- One transient surface per account update. It lives above the window, outside
-- page caches, so neither the dashboard nor release history owns a copy.
local function BuildUpdatePopup(window)
    local veil = PixelLayoutRegion(CreateFrame("Button", nil, UIParent))
    veil:Hide()
    veil:SetAllPoints(window)
    local dim = PixelLayoutRegion(veil:CreateTexture(nil, "BACKGROUND"))
    dim:SetAllPoints()
    dim:SetColorTexture(0.005, 0.008, 0.014, 0.64)
    local card = M.CreateMenuPopupPanel(veil, { priority = false, border = T.colors.accent })
    card:SetPoint("CENTER", veil, "CENTER", 0, 0)
    local function Dismiss() veil:Hide() end
    card.Dismiss = Dismiss
    veil:SetScript("OnClick", Dismiss)
    veil:EnableMouseWheel(true)
    veil:SetScript("OnMouseWheel", M.Noop)
    veil:EnableKeyboard(true)
    veil:SetScript("OnKeyDown", function(self, key)
        if MSUF.Util.InCombat() then return end
        self:SetPropagateKeyboardInput(key ~= "ESCAPE")
        if key == "ESCAPE" then Dismiss() end
    end)
    card.title = T.Font(card, "GameFontNormalLarge", "New in MSUF 7.10", T.colors.accent2, "title")
    card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 18, -16)
    local close = T.CloseButton(card)
    close:SetPoint("TOPRIGHT", card, "TOPRIGHT", -16, -16)
    close:SetScript("OnClick", Dismiss)
    M.AddTooltip(close, "Hide highlights", "See New Features", { hook = true })
    close:HookScript("OnHide", ReleaseTooltip)
    card.dismiss = close
    card.rows = {}
    for index, data in ipairs(UPDATE_ROWS) do
        if ChangelogLinkSupported(data.link) then
            card.rows[#card.rows + 1] = UpdateRow(card, data, index, Dismiss)
        end
    end
    local all = T.Button(card, "All changes", 128, 30, { history = false, noSearch = true })
    local done = T.Button(card, "Got it", 116, 30, { history = false, noSearch = true })
    T.CenterButtonLabel(all)
    T.CenterButtonLabel(done)
    T.SkinPrimaryButton(done)
    done:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -18, 16)
    done:SetScript("OnClick", function()
        local store = SeenStore(false)
        if store and store.updateHighlights71 == "pending" then store.updateHighlights71 = "acknowledged" end
        Dismiss()
    end)
    all:SetScript("OnClick", function()
        if M.BlockCombatAction() then return end
        Dismiss()
        M.OpenSeeNewFeatures("msuf")
    end)
    card.allChanges, card.done = all, done
    window:HookScript("OnHide", Dismiss)
    if MSUF.PadNavigation then MSUF.PadNavigation.Track(card, Dismiss) end
    M.updateHighlightsPopup = card
    return card
end

function M.ShowUpdateHighlights(window)
    local store = SeenStore(false)
    if not store or store.updateHighlights71 ~= "pending" or not MSUF.FirstLoad6.IsUpdate71() then return end
    if not window:IsVisible() or MSUF.GuidedTour6:IsActive() or MSUF.FirstLoad6:ShouldShowDashboard()
        or M.IsUnitFrameSetupActive() or MSUF.UpgradeHighlights:ShouldShow() or M.BlockCombatAction() then return end
    local card = M.updateHighlightsPopup or BuildUpdatePopup(window)
    local veil = card:GetParent()
    veil:SetScale(window:GetScale())
    M.ApplyMenuPopupFramePriority(veil)
    veil:SetPropagateKeyboardInput(true)
    for _, row in ipairs(card.rows) do row:Refresh() end
    LayoutUpdatePopup(card, math.min(576, max(260, window:GetWidth() - 48)))
    veil:Show()
    return card:IsVisible()
end

-- Reuse the same widgets while resizing, including the space above a selected
-- release. Store header offsets without the open body, as switching collapses it.
local function LayoutNotes(ctx, rows)
    local root = ctx.wrapper
    local width = max(240, (tonumber(ctx.width) or 760) - 36)
    local y, firstHeader = -18
    for _, row in ipairs(rows) do
        local region = row.region
        local x = row.x or 18
        local w = width - (row.inset or 0)
        if row.tab then
            w = math.min(164, math.floor((width - 8) / 2))
            x = x + (row.tab - 1) * (w + 8)
        end
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", root, "TOPLEFT", x, y)
        if row.dot then
            row.dot:ClearAllPoints()
            row.dot:SetPoint("TOPLEFT", root, "TOPLEFT", 44, y - 6)
        end
        if row.text then
            local height = FlowText(row.text, w)
            if region ~= row.text then region:SetSize(w, height) end
            y = y - height
        else
            region:SetWidth(w)
            if row.header then
                firstHeader = firstHeader or -y - 8
                region.notesOffset = firstHeader + (row.header - 1) * 42
            end
        end
        y = y - row.gap
    end
    ctx:SetContentHeight(math.abs(y) + 36)
end

local function BuildFullChangelog(ctx)
    local suiteData = SuiteChangelogData()
    local source = M.changelogSource == "suite" and suiteData and "suite" or "msuf"
    local data = source == "suite" and suiteData or ChangelogData()
    local root = ctx.wrapper
    local width = max(320, tonumber(ctx.width) or 760)
    local contentWidth = max(280, width - 36)
    local rows = {}
    local function Layout() LayoutNotes(ctx, rows) end
    ctx:AddResizeCallback(Layout)

    local function AddText(text, template, color, x, availableWidth, gap, role)
        local fs = T.Font(root, template or "GameFontHighlightSmall", text, color or T.colors.text, role)
        rows[#rows + 1] = { region = fs, text = fs, x = x, inset = contentWidth - availableWidth, gap = gap }
    end

    local function AddLinkedText(text, link, x, availableWidth, gap)
        local button = PixelLayoutRegion(CreateFrame("Button", nil, root))
        local fs = T.Font(button, "GameFontHighlightSmall", text, T.colors.accent2 or T.colors.warning, "body")
        fs:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
        rows[#rows + 1] = { region = button, text = fs, x = x, inset = contentWidth - availableWidth, gap = gap }
        local PaintFeatureLink = T.StyleFeatureLink(button, fs) or nil
        button:SetScript("OnClick", function()
            if not OpenMenuLink(link) and type(M.ShowStatusFeedback) == "function" then
                M.ShowStatusFeedback(Tr("Menu link unavailable"), "danger", 1.6, true)
            end
        end)
        button:SetScript("OnEnter", function()
            if PaintFeatureLink then PaintFeatureLink(true) end
        end)
        button:SetScript("OnLeave", function()
            if PaintFeatureLink then PaintFeatureLink(false) end
        end)
        if type(M.AddTooltip) == "function" then
            M.AddTooltip(button, link.label or link.query or "", "Opens and highlights this feature's setting.", { hook = true })
            button:HookScript("OnHide", ReleaseTooltip)
        end

    end

    AddText("See New Features", "GameFontNormalHuge", T.colors.title or T.colors.text, 18, contentWidth, 8, "title")
    if suiteData then
        AddSourceTabs(root, rows, source)
    end
    if source == "msuf" then
        AddText("Browse releases from 6.02 onward. Highlight links open the matching feature directly in the MSUF menu.",
            "GameFontHighlightSmall", T.colors.muted, 18, contentWidth, 18, "body")
    end

    if not data then
        AddText("No release notes bundled with this build.", "GameFontHighlight", T.colors.muted, 18, contentWidth, 10, "body")
        return Layout()
    end

    local entries = data.entries
    local selectedField = SelectedField(source)
    local selectedVersion = tostring(M[selectedField] or data.currentVersion or entries[1].version or "")
    local selectedFound = false
    for i = 1, #entries do
        if tostring(entries[i].version or "") == selectedVersion then
            selectedFound = true
            break
        end
    end
    if not selectedFound then selectedVersion = tostring(entries[1].version or "") end
    M[selectedField] = selectedVersion

    for entryIndex = 1, #entries do
        local entry = entries[entryIndex]
        if type(entry) == "table" then
            local version = tostring(entry.version or "")
            local date = tostring(entry.date or "")
            local selected = version == selectedVersion
            local detail = type(entry.title) == "string" and entry.title ~= "" and entry.title or date
            local heading = detail ~= "" and (version .. "  -  " .. detail) or version
            local header = T.Button(root, heading, contentWidth, 34)
            rows[#rows + 1] = { region = header, header = entryIndex, gap = 42 }
            if T.CenterButtonLabel then T.CenterButtonLabel(header) end
            if selected and T.SkinPrimaryButton then T.SkinPrimaryButton(header) end
            header:SetScript("OnClick", function()
                if M.BlockCombatAction() or M[selectedField] == version then return end
                M[selectedField] = version
                SelectChangelog(header.notesOffset)
            end)
            if type(M.RegisterSearchWidget) == "function" then
                local token = version:gsub("[^%w]+", "_"):lower()
                M.RegisterSearchWidget(header, {
                    controlId = "menu2.changelog.release." .. token,
                    identityKey = "changelog.release." .. token,
                    controlPath = "changelog/release/" .. token,
                    pageKey = "changelog",
                    classification = "ephemeral",
                    ephemeral = true,
                    label = heading,
                    kind = "button",
                    help = Tr("Shows this bundled release entry."),
                    historyMode = "none",
                })
            end
            -- The third beta only added Forever fixes. Keep the cumulative
            -- first two betas readable under it without a second click.
            local combined = source == "msuf" and selectedVersion == "7.1-beta3" and version == "7.1-beta2"
            if (selected or combined) and type(entry.sections) == "table" then
                for sectionIndex = 1, #entry.sections do
                    local section = entry.sections[sectionIndex]
                    if type(section) == "table" and type(section.bullets) == "table" and #section.bullets > 0 then
                        local isHighlights = tostring(section.title or ""):lower() == "highlights"
                        local sectionTitle = source == "suite" and section.title == "Changes" and "Changelog" or section.title
                        AddText(sectionTitle or "", "GameFontNormal", isHighlights and T.colors.accent or T.colors.accent2,
                            34, contentWidth - 32, 8, "section")
                        for bulletIndex = 1, #section.bullets do
                            local text, link = M.GetChangelogBullet(section.bullets[bulletIndex])
                            local dot = PixelLayoutRegion(root:CreateTexture(nil, "ARTWORK"))
                            dot:SetSize(5, 5)
                            local dotColor = isHighlights and T.colors.accent2 or T.colors.accent
                            dot:SetColorTexture(dotColor[1], dotColor[2], dotColor[3], 0.95)
                            if link then
                                AddLinkedText(text, link, 58, contentWidth - 56, 7)
                            else
                                AddText(text, "GameFontHighlightSmall", T.colors.text, 58, contentWidth - 56, 7, "body")
                            end
                            rows[#rows].dot = dot
                        end
                        rows[#rows].gap = rows[#rows].gap + 4
                    end
                end
                rows[#rows].gap = rows[#rows].gap + 8
            end
        end
    end

    Layout()
end

local function CurrentChangelogVersion(source)
    local data = SourceData(source)
    if type(data) ~= "table" then return "" end
    local version = tostring(data.currentVersion or "")
    if version ~= "" then return version end
    local first = type(data.entries) == "table" and data.entries[1] or nil
    return type(first) == "table" and tostring(first.version or "") or ""
end

local function HasUnseenSource(source)
    local version = CurrentChangelogVersion(source)
    if version == "" then return false end
    local store = SeenStore(false)
    return tostring(store and store[SeenField(source)] or "") ~= version
end

--- True while the bundled release has never been opened through the toolbar.
--- Drives the Blizzard NEW badge on the See New Features button.
function M.HasUnseenChangelog()
    return HasUnseenSource("msuf") or HasUnseenSource("suite")
end

function M.MarkChangelogSeen(source)
    source = source == "suite" and "suite" or "msuf"
    local version = CurrentChangelogVersion(source)
    if version == "" then return false end
    local store = SeenStore(true)
    if type(store) ~= "table" then return false end
    local field = SeenField(source)
    if tostring(store[field] or "") == version then return false end
    store[field] = version
    if type(M.RefreshSeeNewFeaturesBadge) == "function" then M.RefreshSeeNewFeaturesBadge() end
    return true
end

function M.OpenSeeNewFeatures(requested)
    if M.BlockCombatAction() then return false end
    -- The toolbar returns to unfinished highlights. All changes opens the notes directly.
    if not requested and M.frame and M.ShowUpdateHighlights(M.frame) then return true end
    local source = (requested == "msuf" or HasUnseenSource("msuf")) and "msuf"
        or HasUnseenSource("suite") and "suite"
        or (M.changelogSource == "suite" and SuiteChangelogData() and "suite") or "msuf"
    M.changelogSource = source
    local version = CurrentChangelogVersion(source)
    if version ~= "" then M[SelectedField(source)] = version end
    if SelectChangelog() then
        M.MarkChangelogSeen(source)
        return true
    end
    return false
end

-- One cached view per notes source and selected release: picking a release
-- again shows the view built for it instead of a new frame tree (review C5.2).
local CHANGELOG_VIEWS = { msuf = {}, suite = {} }
local function ChangelogViewKey()
    local source = M.changelogSource == "suite" and "suite" or "msuf"
    local selected = M[SelectedField(source)]
    if selected == nil then return source end
    local views = CHANGELOG_VIEWS[source]
    local view = views[selected]
    if not view then
        view = source .. "|" .. tostring(selected)
        views[selected] = view
    end
    return view
end
M.RegisterPage("changelog", { title = "See New Features", build = BuildFullChangelog, version = 1, variantKey = ChangelogViewKey })
