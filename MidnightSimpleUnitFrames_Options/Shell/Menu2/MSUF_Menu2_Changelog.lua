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

-- A release history is usable only when its first entry is a table (or a compact lazy payload has entries).
local function UsableHistory(data)
    if type(data) == "table" and (data._hasEntries == true
        or (type(data.entries) == "table" and type(data.entries[1]) == "table")) then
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

-- The changelog data writes "" for a key a link does not have; the editor would take "" as a key the row must match.
local function LinkKey(value)
    if value ~= nil and value ~= "" then return tostring(value) end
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
            settingKey = LinkKey(link.settingKey),
            prepareKind = LinkKey(link.prepareKind),
            prepareValue = LinkKey(link.prepareValue),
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

local function AddSourceTabs(root, contentWidth, y, source)
    local tabWidth = math.min(164, math.floor((contentWidth - 8) / 2))
    for index, tab in ipairs({ { key = "msuf", label = "MSUF" }, { key = "suite", label = "MSUF Suite" } }) do
        local tabKey = tab.key
        local button = T.Button(root, tab.label, tabWidth, 30)
        button:SetPoint("TOPLEFT", root, "TOPLEFT", 18 + (index - 1) * (tabWidth + 8), y)
        if T.CenterButtonLabel then T.CenterButtonLabel(button) end
        if source == tabKey and T.SkinPrimaryButton then T.SkinPrimaryButton(button) end
        button:SetScript("OnClick", function()
            if M.BlockCombatAction() or source == tabKey then return end
            M.changelogSource = tabKey
            if SelectChangelog() then M.MarkChangelogSeen(tabKey) end
        end)
    end
    return y - 42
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

local function BuildFullChangelog(ctx)
    local suiteData = SuiteChangelogData()
    local source = M.changelogSource == "suite" and suiteData and "suite" or "msuf"
    local data = source == "suite" and suiteData or ChangelogData()
    local root = ctx.wrapper
    local width = max(320, tonumber(ctx.width) or 760)
    local inset = T.spacing.lg
    local contentWidth = max(280, width - 2 * inset)
    local y = -inset

    local function AddText(text, template, color, x, availableWidth, gap, role)
        local fs = T.Font(root, template or "GameFontHighlightSmall", text, color or T.colors.text, role)
        fs:SetPoint("TOPLEFT", root, "TOPLEFT", x or 18, y)
        local height = FlowText(fs, max(80, availableWidth or contentWidth))
        y = y - height - (gap or 6)
        return fs, height
    end

    local function AddLinkedText(text, link, x, availableWidth, gap)
        local button = PixelLayoutRegion(CreateFrame("Button", nil, root))
        button:SetPoint("TOPLEFT", root, "TOPLEFT", x or 18, y)
        local linkWidth = max(80, availableWidth or contentWidth)
        button:SetWidth(linkWidth)
        local fs = T.Font(button, "GameFontHighlightSmall", text, T.colors.accent2 or T.colors.warning, "body")
        fs:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
        local height = FlowText(fs, linkWidth)
        button:SetHeight(height)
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
            M.AddTooltip(button, Tr(link.label or link.query or ""), Tr("Opens and highlights this feature's setting."), { hook = true })
        end
        y = y - height - (gap or 7)
        return button
    end

    AddText("Changelog", "GameFontNormalHuge", T.colors.title or T.colors.text, inset, contentWidth, 8, "title")
    if suiteData then
        y = AddSourceTabs(root, contentWidth, y, source)
    end
    if source == "msuf" then
        AddText("Browse releases from 6.02 onward. Highlight links open the matching feature directly in the MSUF menu.",
            "GameFontHighlightSmall", T.colors.muted, inset, contentWidth, 18, "body")
    end

    if not data then
        AddText("No release notes bundled with this build.", "GameFontHighlight", T.colors.muted, inset, contentWidth, 10, "body")
        ctx:SetContentHeight(math.abs(y) + 36)
        return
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

    local earlierNotesHeight = 0
    for entryIndex = 1, #entries do
        local entry = entries[entryIndex]
        if type(entry) == "table" then
            local version = tostring(entry.version or "")
            local headerOffset = max(0, -y - earlierNotesHeight - 8)
            local date = tostring(entry.date or "")
            local selected = version == selectedVersion
            local detail = type(entry.title) == "string" and entry.title ~= "" and entry.title or date
            local heading = detail ~= "" and (version .. "  -  " .. detail) or version
            local header = T.Button(root, heading, contentWidth, 34)
            header:SetPoint("TOPLEFT", root, "TOPLEFT", inset, y)
            if T.CenterButtonLabel then T.CenterButtonLabel(header) end
            if selected and T.SkinPrimaryButton then T.SkinPrimaryButton(header) end
            header:SetScript("OnClick", function()
                if M.BlockCombatAction() or M[selectedField] == version then return end
                M[selectedField] = version
                SelectChangelog(headerOffset)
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
            y = y - 42

            if selected and type(entry.sections) == "table" then
                local notesTop = y
                for sectionIndex = 1, #entry.sections do
                    local section = entry.sections[sectionIndex]
                    if type(section) == "table" and type(section.bullets) == "table" and #section.bullets > 0 then
                        local isHighlights = tostring(section.title or ""):lower() == "highlights"
                        local sectionTitle = source == "suite" and section.title == "Changes" and "Changelog" or section.title
                        AddText(sectionTitle or "", "GameFontNormal", isHighlights and T.colors.accent or T.colors.accent2,
                            2 * inset, contentWidth - 32, 8, "section")
                        for bulletIndex = 1, #section.bullets do
                            local text, link = M.GetChangelogBullet(section.bullets[bulletIndex])
                            local dot = PixelLayoutRegion(root:CreateTexture(nil, "ARTWORK"))
                            -- Title, dot and text step in by the grid: the dot spacing.md after the title's edge, the text spacing.sm after it.
                            dot:SetSize(T.spacing.xs, T.spacing.xs)
                            dot:SetPoint("TOPLEFT", root, "TOPLEFT", 2 * inset + T.spacing.md, y - 6)
                            local dotColor = isHighlights and T.colors.accent2 or T.colors.accent
                            dot:SetColorTexture(dotColor[1], dotColor[2], dotColor[3], 0.95)
                            if link then
                                AddLinkedText(text, link, 56, contentWidth - 56, 7)
                            else
                                AddText(text, "GameFontHighlightSmall", T.colors.text, 56, contentWidth - 56, 7, "body")
                            end
                        end
                        y = y - 4
                    end
                end
                y = y - 8
                earlierNotesHeight = notesTop - y
            end
        end
    end

    ctx:SetContentHeight(math.abs(y) + 36)
end

local function CurrentChangelogVersion(source)
    local data = SourceData(source)
    if type(data) ~= "table" then return "" end
    local version = tostring(data.currentVersion or "")
    if version ~= "" then return version end
    local first = type(data.entries) == "table" and data.entries[1] or nil
    return type(first) == "table" and tostring(first.version or "") or ""
end

-- Account-wide on purpose: a profile switch must not resurrect release notes
-- the player has already read. Re-resolved on every call because profile repair
-- and a full reset replace the SavedVariables root.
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

function M.OpenSeeNewFeatures()
    if M.BlockCombatAction() then return false end
    local source = HasUnseenSource("msuf") and "msuf"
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
M.RegisterPage("changelog", { title = "Changelog", build = BuildFullChangelog, version = 1, variantKey = ChangelogViewKey })
