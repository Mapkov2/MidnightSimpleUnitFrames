-- A single, reusable fitting room. The draft belongs to this window only.
-- Never switch the active profile to draw a sample.
local _, MSUF = ...
local M, GF = MSUF.MSUF2, MSUF.GF
local T, Tr = M.Theme, M.Tr
local view
local counts = { 1, 5, 20, 40 }
if MSUF.Client.SupportsGroupKind("mythicraid") then counts[5] = "mythicraid" end
local units = { "player", "target", "targettarget", "pet", "focus" }
local viewers = { EssentialCooldownViewer = "cooldowns", UtilityCooldownViewer = "utilityCooldowns" }

local function Close()
    view:Hide()
end

local function Valid()
    if not view.identity then return false end
    if MSUF.Util.InCombat() or not MSUF.ProfileRuntime.IsCurrentIdentity(view.identity) then
        Close()
        return false
    end
    return true
end

local function HideSamples(root)
    for _, surface in pairs(root.surfaces) do
        surface:Hide()
        surface.opts = {}
    end
    for _, unit in pairs(root.units) do unit:ClearChoice() end
    for _, group in pairs(root.groups) do
        group:Hide()
        group:SetChoice(nil, nil)
        group.choiceProfile = nil
    end
end

local function Finish()
    if not view.identity then return end
    M.setupPreviewKey, view.identity = nil, nil
    MSUF.EventBus:Unregister("PLAYER_ENTERING_WORLD", view.root.eventKey)
    MSUF.EventBus:Unregister("UI_SCALE_CHANGED", view.root.eventKey)
    HideSamples(view.root)
    view.root:Deactivate()
    view.db, view.choices, view.prepare, view.select, view.modules = nil, nil, nil, nil, nil
    if view.IsShown and view:IsShown() then view:Hide() end
end

local function AtRect(frame, rect)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", view, "TOPLEFT", rect.x, -rect.y)
end

-- Only attach to already placed samples. Imported anchor cycles and external
-- providers must never create a dependency on a live or protected frame.
local function ShowUnit(key)
    local scene = view.root:Unit(key)
    if not scene then return end
    scene.choiceProfile, scene.level = view.db, view:GetFrameLevel() + 2
    local spec = scene:Compile()
    if not spec or spec.enabled == false then return end
    scene:Show()
    local frame = scene:Frame()
    frame:SetClampedToScreen(true)
    local projected = view.modules and view.modules[key == "boss1" and "boss" or key]
    if projected then
        AtRect(frame, projected)
        return
    end
    local parent = view.root.units[spec.anchorToUnitframe]
    local external = spec.anchorFrameName
    local anchor = view
    if parent and parent ~= scene and parent:IsActive() then
        anchor = parent:Frame()
    elseif external and external ~= "UIParent" and external ~= "WorldFrame" and external ~= "" then
        anchor = view.anchors[viewers[external]] or view
        if anchor == view then view.approximate = true end
    end
    frame:ClearAllPoints()
    frame:SetPoint(spec.point, anchor, spec.relativePoint, spec.x, spec.y)
end

local function ShowGroup()
    for _, old in pairs(view.root.groups) do
        if old:IsActive() then old:Hide() end
    end
    local count = view.count
    view.groupDisabled = nil
    if count == 1 then return end
    local kind = count == 5 and "party" or count == "mythicraid" and "mythicraid" or "raid"
    if kind == "mythicraid" then count = 20 end
    local conf = view.db[GF.GetConfigDBKey(kind)]
    if not conf or conf.enabled == false then
        view.groupDisabled = kind == "party" and "Party Frames" or kind == "raid" and "Raid Frames" or "Mythic Raid"
        return
    end
    if count == 5 and conf.showPlayer == false then count = 4 end
    local scene = view.root:Group(kind)
    scene.choiceProfile = view.db
    GF.EnsureStableGridPosition(kind, count, conf)
    scene:Configure({ level = view:GetFrameLevel() + 2, ignoreOocFade = true })
    scene:SetChoice(GF.CompileSpecFromConf(kind, conf, count, view.db.general), conf)
    scene:Show(count, { immediate = true })
    local frame = scene:Container()
    local layout = view.modules
    if kind == "party" and layout and layout.party1 then
        AtRect(frame, layout.party1)
        return
    end
    local xKey, yKey = GF.ResolveGroupPositionKeys(kind, conf, count, true)
    local name = conf.anchorToFrame
    local token = type(name) == "string" and name:match("^MSUF_(%a+%d*)$")
    local parent = token and view.root.units[token]
    local owner = parent and parent:IsActive() and parent:Frame() or view
    local x, y = GF.ResolvePreviewPositionOffsets(kind, conf, xKey, yKey, frame, owner == view and UIParent or owner)
    local point = GF.GetAnchorPoint(conf)
    frame:ClearAllPoints()
    frame:SetPoint(point, owner, conf.relativePoint or point, x, y)
end

local function ShowCast(key)
    local owner = view.root.units[key]
    if not (owner and owner:IsActive()) then return end
    local family = key:match("^boss%d") and "boss" or key
    local g, fields = view.db.general, M.UnitPage.CASTBAR_FIELDS[family]
    if not fields or not owner.spec.castbar.enabled then return end
    local anchors = MSUF.Castbars.Anchors
    local w, h = anchors.GetCastbarDesiredSize(key, g, nil, owner.spec.width, 18)
    local match = g[fields.match]
    if match == "unitframe" or match == true or (not match and key ~= "player" and not g[fields.detached]
        and (tonumber(g[fields.w]) or 0) <= 0) then w = owner.spec.width end
    local utility = view.anchors.utilityCooldowns
    if match == "essential" and view.anchors.cooldowns then w = view.anchors.cooldowns:GetWidth() end
    if match == "utility" and utility then w = utility:GetWidth() end
    local projected = view.modules and view.modules[key .. "Cast"]
    if projected then w, h = projected.width, projected.height end
    local surface = view.root:Castbar(key, { choiceGeneral = g, width = w, height = h, levelBase = view:GetFrameLevel(),
        sample = { kind = "CAST", progress = key == "player" and .63 or .37, duration = 2.5 } })
    local frame = surface:Frame()
    frame:SetFrameStrata(view:GetFrameStrata())
    if projected then return AtRect(frame, projected) end
    local x, y = anchors.GetCastbarAnchorOffsets(g, family)
    frame:ClearAllPoints()
    if key == "player" and g.castbarPlayerAnchorToUtility and utility then
        frame:SetPoint("TOP", utility, "BOTTOM", x, y)
    elseif g[fields.detached] then
        frame:SetPoint("CENTER", view, "CENTER", x, y)
    else
        frame:SetPoint("BOTTOM", owner:Frame(), "TOP", x, y)
    end
end

local function ShowResource()
    local player, bars = view.root.units.player, view.db.bars
    if not (player and player:IsActive() and bars) or bars.showClassPower == false then return end
    local spec, CP = M.GetClassPowerPreviewSpec(), M.ClassPowerPreview
    if not spec or spec.enabled == false or spec.mode == "none" then return end
    local sample = CP.SceneStatic({ bars = bars }, spec, M.ClassPowerPreviewClassTokenForSpec(spec))
    CP.SceneValues(sample, spec)
    local opts = { sample = sample, playerWidth = player.spec.width, playerHeight = player.spec.height,
        frameLevel = view:GetFrameLevel() + 2, levelBase = player:Frame()._msufPreviewLevelBase }
    local rect = view.modules and view.modules.resource
    if rect then
        opts.outputWidth, opts.outputHeight = rect.width, rect.height
        opts.centerX, opts.centerY = 0, 0
    end
    local surface = view.root:ClassPower(opts)
    local frame = surface:Frame()
    frame:ClearAllPoints()
    if rect then
        frame:SetPoint("CENTER", view, "TOPLEFT", rect.x + rect.width / 2, -rect.y - rect.height / 2)
    else
        frame:SetPoint("CENTER", player:Frame(), "CENTER", 0, 0)
    end
    if surface.CP.visible then return surface.CP.container end
end

local function PlacePower(resource)
    local player = view.root.units.player
    if not (player and player:IsActive()) then return end
    local bar, power = player:Frame().targetPowerBar, player.spec.power
    if not (bar and bar._msufDetached and power) then return end
    local rect = view.modules and view.modules.playerPower
    if rect then
        bar:SetSize(rect.width, rect.height)
        AtRect(bar, rect)
    elseif power.detachedScreen and power.detachedOriginX and power.detachedOriginY then
        bar:ClearAllPoints()
        local point = power.detachedAnchorMode == "LEGACY_TOPLEFT" and "TOPLEFT" or "TOP"
        bar:SetPoint(point, view, "CENTER", power.detachedOriginX + (power.detachedX or 0),
            power.detachedOriginY + (power.detachedY or -4))
    elseif resource and power.detachedAnchorClass then
        bar:ClearAllPoints()
        if power.detachedSyncClass then bar:SetWidth(resource:GetWidth()) end
        bar:SetPoint("TOP", resource, "BOTTOM", power.detachedX or 0, power.detachedY or -4)
    end
end

local function ShowCasts()
    if view.casts then
        ShowCast("player")
        ShowCast("target")
        ShowCast("focus")
        if view.boss and view.root.units.boss1 and view.root.units.boss1:IsActive() then
            for i = 1, 5 do ShowCast("boss" .. i) end
        end
    else
        for _, surface in pairs(view.root.surfaces) do
            if surface.kind == "Castbar" then surface:Hide() end
        end
    end
    view.castButton:SetActive(view.casts)
end

local function ShowBosses()
    for i = 1, 5 do
        local key = "boss" .. i
        if view.boss then
            ShowUnit(key)
            if view.casts then ShowCast(key) end
        elseif view.root.units[key] then
            view.root.units[key]:Hide()
            local bar = view.root.surfaces["Castbar:" .. key]
            if bar then bar:Hide() end
        end
    end
    view.bossButton:SetActive(view.boss)
end

-- The optional Suite projection contains only layout geometry. Reuse the same
-- regions for every layout and never instantiate an action button or a meter.
local icons = { 135940, 136048, 135812, 135846, 136075, 135932, 136243, 135807, 135953, 136116, 135756, 136170 }
local function ModulePart(slot, index)
    local part = slot.parts[index]
    if not part then
        part = slot:CreateTexture(nil, "ARTWORK")
        slot.parts[index] = part
    end
    part:ClearAllPoints()
    part:Show()
    return part
end

local function DrawIcons(slot, r)
    local count = math.min(100, r.count or 12)
    local columns = math.max(1, r.columns or count)
    local gap = r.gap or 0
    local w = r.iconWidth or (r.width + gap) / columns - gap
    local h = r.iconHeight or (r.height + gap) / math.max(1, r.rows or math.ceil(count / columns)) - gap
    for i = 1, count do
        local part = ModulePart(slot, i)
        part:SetTexture(icons[(i - 1) % #icons + 1])
        part:SetTexCoord(.07, .93, .07, .93)
        part:SetPoint("TOPLEFT", slot, "TOPLEFT", (i - 1) % columns * (w + gap), -math.floor((i - 1) / columns) * (h + gap))
        part:SetSize(math.max(1, w - 1), math.max(1, h - 1))
    end
end

local players = { "Jaina", "Thrall", "Anduin", "Tyrande", "Mapko" }
local rowColors = { "3FC7EB", "0070DD", "C5CBD3", "A330C9", "C69B6D" }

local function SampleLine(slot, row, x, y, width, text, align)
    local line = slot.lines[row]
    if not line then
        line = T.Font(slot, "GameFontHighlightSmall", "", T.colors.text)
        line:SetWordWrap(false)
        slot.lines[row] = line
    end
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", slot, "TOPLEFT", x, -y)
    line:SetWidth(math.max(1, width))
    line:SetJustifyH(align or "LEFT")
    line:SetText(text)
    line:Show()
end

local function DrawRows(slot, r)
    local meter = r.kind == "meter"
    local rows = math.min(#players, math.floor((r.height - 18) / 15))
    if rows < 1 then return end
    local step = math.min(22, (r.height - 18) / rows)
    for i = 1, rows do
        local y = 17 + (i - 1) * step
        if meter then
            local part = ModulePart(slot, i)
            local red, green, blue = T.MenuAccentHexToRGB(rowColors[i])
            part:SetTexCoord(0, 1, 0, 1)
            part:SetColorTexture(red, green, blue, .68)
            part:SetSize(math.max(1, (r.width - 6) * (1.08 - i * .12)), step - 1)
            part:SetPoint("TOPLEFT", slot, "TOPLEFT", 3, -y)
            SampleLine(slot, i, 6, y + 2, r.width - 54, i .. ".  " .. players[i])
            SampleLine(slot, i + rows, 0, y + 2, r.width - 6, (120 - 13 * i) .. "K", "RIGHT")
        elseif r.module == "chat" then
            SampleLine(slot, i, 6, y, r.width - 12, "|cff" .. rowColors[i] .. "[" .. players[i]
                .. "]|r  |T" .. icons[i] .. ":12|t  " .. (i * 3) .. "s")
        else
            SampleLine(slot, i, 7, y, r.width - 14, "|cffffd36a" .. Tr("Level") .. "  " .. (60 + i)
                .. "|r    " .. (6 - i) .. " / 8")
        end
    end
end

local function DrawPanel(slot, r)
    local label = view.titles[r.module] or Tr(r.label or r.module)
    if r.kind == "meter" or r.kind == "list" then
        DrawRows(slot, r)
    elseif r.kind == "map" then
        local art = ModulePart(slot, 1)
        art:SetTexture("Interface\\AddOns\\MidnightSimpleUnitFrames_Options\\Media\\PreviewBackgrounds\\silvermoon.png")
        art:SetTexCoord(.25, .75, .08, .92)
        art:SetAllPoints(slot)
        local arrow = ModulePart(slot, 2)
        arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
        arrow:SetTexCoord(0, 1, 0, 1)
        arrow:SetSize(22, 22)
        arrow:SetPoint("CENTER", slot, "CENTER")
        SampleLine(slot, 1, 0, r.height - 16, r.width, "12:00", "CENTER")
    elseif r.artwork or r.compassArt then
        local part = ModulePart(slot, 1)
        part:SetAllPoints(slot)
        part:SetTexture(r.artwork or r.compassArt)
        part:SetTexCoord(0, 1, 0, 1)
    elseif r.fillColor then
        local part = ModulePart(slot, 1)
        part:SetPoint("LEFT", slot, "LEFT")
        part:SetSize(r.width * .72, r.height)
        part:SetColorTexture(T.MenuAccentHexToRGB(r.fillColor))
        label = label .. "   72%"
    elseif r.module == "dataTexts" then
        label = "12:00     60 FPS     28 ms"
    end
    if r.width >= 64 and r.height >= 14 then
        slot.name:SetText(label)
        slot.name:SetWidth(r.width - 6)
        slot.name:Show()
    end
end

local function DrawModules()
    wipe(view.anchors)
    for _, slot in ipairs(view.slots) do slot:Hide() end
    if not view.modules then return end
    for i, rect in ipairs(view.modules) do
        local slot = view.slots[i]
        if not slot then
            slot = CreateFrame("Frame", nil, view.moduleLayer)
            slot.back = slot:CreateTexture(nil, "BACKGROUND")
            slot.back:SetAllPoints(slot)
            slot.back:SetColorTexture(.03, .05, .08, .83)
            slot.name = T.Font(slot, "GameFontHighlightSmall", "", T.colors.text)
            slot.name:SetPoint("TOP", slot, "TOP", 0, -2)
            slot.name:SetWordWrap(false)
            slot.parts, slot.lines = {}, {}
            view.slots[i] = slot
        end
        slot:SetSize(rect.width, rect.height)
        AtRect(slot, rect)
        for _, part in ipairs(slot.parts) do part:Hide() end
        for _, line in ipairs(slot.lines) do line:Hide() end
        slot.name:Hide()
        if rect.kind == "icons" then DrawIcons(slot, rect) else DrawPanel(slot, rect) end
        slot:Show()
        view.anchors[rect.key] = slot
    end
end

local function SelectCount(count)
    view.count = count
    for _, n in ipairs(counts) do view.sizes[n]:SetActive(n == count) end
    M.UnitEditorAuraRows.PaintPreviewAuras(view.db, ShowGroup)
    local note = view.suite and not view.modules and "Frame preview only"
        or view.modules and "Sample data. Module selection and UI scale can change the layout."
        or view.approximate and "External anchors may differ." or "Preview only. Nothing is saved."
    view.note:SetText(view.groupDisabled and (Tr(view.groupDisabled) .. "  -  " .. Tr("Off")) or Tr(note))
end

local function DrawUnits()
    for _, key in ipairs(units) do ShowUnit(key) end
    PlacePower(ShowResource())
    ShowCasts()
    ShowBosses()
end

local function Paint(index)
    if not Valid() then return end
    local item = view.choices[index]
    view.keep:SetEnabled(false)
    view.index = index
    view.title:SetText(item.label .. "    " .. index .. " / " .. #view.choices)
    HideSamples(view.root)
    view.db, view.modules, view.approximate = nil, nil, false
    local db = view.prepare(item)
    if not (db and db.general) then
        DrawModules()
        view.moduleButton:Hide()
        view.note:SetText(Tr("Import failed."))
        return
    end
    view.db = db
    view.modules = view.suite and item.key and M.SetupModulePreview(item.key, view:GetWidth(), view:GetHeight()) or nil
    DrawModules()
    view.moduleButton:SetShown(view.modules ~= nil)
    view.moduleLayer:SetShown(view.showModules)
    view.moduleButton:SetActive(view.showModules)
    M.UnitEditorAuraRows.PaintPreviewAuras(db, DrawUnits)
    SelectCount(view.count)
    view.keep:SetEnabled(true)
end

local function Step(delta)
    if Valid() then Paint(((view.index or 1) + delta - 1) % #view.choices + 1) end
end

local function Keep()
    if not Valid() or not view.db then return end
    local select, item = view.select, view.choices[view.index]
    Close()
    select(item)
end

local function Key(key)
    if key == "ESCAPE" then Close()
    elseif key == "LEFT" then Step(-1)
    elseif key == "RIGHT" then Step(1)
    else return false end
    return true
end

local function Control(label, x, y, width, click)
    local button = T.Button(view.panel, label, width, 28, { noSearch = true, history = false })
    button:SetPoint("TOPLEFT", view.panel, "TOPLEFT", x, -y)
    T.CenterButtonLabel(button)
    button._msuf2Label:SetWidth(width - 6)
    button._msuf2Label:SetWordWrap(false)
    button:SetScript("OnClick", function()
        if Valid() then click() end
    end)
    return button
end

local function Dock(bottom)
    local panel = view.panel
    panel:ClearAllPoints()
    local point = bottom and "BOTTOM" or "TOP"
    panel:SetPoint(point, view, point, 0, bottom and 14 or -14)
    view.bottom = bottom
end

local function Toolbar()
    local panel = T.Panel(view, nil, T.colors.panel2, T.colors.borderSoft)
    view.panel = panel
    panel:SetSize(816, 113)
    panel:SetFrameLevel(view:GetFrameLevel() + MSUF.UF.Layers.ElementLevel(30, 30, 31) + 32)
    panel:EnableMouse(true)
    local shade = panel:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(panel)
    shade:SetColorTexture(.025, .035, .05, .96)
    Dock(false)
    Control("Back", 12, 10, 112, Close)
    Control("<", 134, 10, 46, function() Step(-1) end)
    view.title = T.Font(panel, "GameFontNormalLarge", "", T.colors.text)
    view.title:SetPoint("TOP", panel, "TOP", -32, -15)
    view.title:SetWidth(370)
    view.title:SetWordWrap(false)
    Control(">", 570, 10, 46, function() Step(1) end)
    view.keep = Control("Select preset", 626, 10, 178, Keep)
    if T.ApplyNeonEdge then T.ApplyNeonEdge(view.keep, "ambient", { variant = "card" }) end
    local labels = { "Solo", "Party", "Raid 20", "Raid 40", "Mythic" }
    local step = math.floor(365 / #counts)
    for i, n in ipairs(counts) do
        view.sizes[n] = Control(labels[i], 12 + (i - 1) * step, 48, step - 6, function()
            if view.db and view.count ~= n then SelectCount(n) end
        end)
    end
    view.bossButton = Control("Boss Frames", 382, 48, 134, function()
        if not view.db then return end
        view.boss = not view.boss
        M.UnitEditorAuraRows.PaintPreviewAuras(view.db, ShowBosses)
    end)
    view.bossButton:SetEnabled(MSUF.Client.SupportsUnit("boss"))
    view.castButton = Control("Castbars", 522, 48, 134, function()
        if not view.db then return end
        view.casts = not view.casts
        ShowCasts()
    end)
    view.moduleButton = Control("MSUF Suite", 662, 48, 142, function()
        view.showModules = not view.showModules
        view.moduleLayer:SetShown(view.showModules)
        view.moduleButton:SetActive(view.showModules)
    end)
    view.note = T.Font(panel, "GameFontHighlightSmall", "", T.colors.muted)
    view.note:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -87)
    view.note:SetWidth(584)
    view.note:SetJustifyH("LEFT")
    Control("Move toolbar", 620, 80, 184, function() Dock(not view.bottom) end)
end

local function Create()
    view = CreateFrame("Frame", nil, M.frame)
    view:Hide()
    view:SetFrameStrata("FULLSCREEN_DIALOG")
    view:SetFrameLevel(M.MENU_POPUP_FRAME_LEVEL + 1)
    view:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    view:EnableMouse(true)
    view:SetClipsChildren(true)
    view._msuf2PreviewBackground = "city_scene"
    view.moduleLayer = CreateFrame("Frame", nil, view)
    view.moduleLayer:SetAllPoints(view)
    view.root = GF.NewPreviewScene(view, Close)
    view.root.onCombat = Close
    view:SetScript("OnHide", Finish)
    view.sizes, view.slots, view.anchors, view.titles = {}, {}, {}, {}
    Toolbar()
    M.setupPreview = view
end

function M.OpenSetupPreview(choices, current, suite, prepare, select)
    if MSUF.Util.InCombat() or not M.frame:IsVisible() then return end
    if not view then Create() end
    if view.identity then Close() end
    local scale = (UIParent:GetEffectiveScale() or 1) / (M.frame:GetEffectiveScale() or 1)
    view:SetScale(scale)
    view:SetSize(UIParent:GetWidth(), UIParent:GetHeight())
    view.panel:SetScale(math.min(1, (view:GetWidth() - 12) / 816))
    M.PreviewHelpers.ApplyPreviewBackground(view, T.colors, T)
    view.choices, view.prepare, view.select, view.suite = choices, prepare, select, suite
    view.count, view.boss, view.casts, view.showModules = 5, false, true, true
    view.index = 1
    for i, item in ipairs(choices) do if item.value == current then view.index = i end end
    if suite then
        wipe(view.titles)
        for _, item in ipairs(MSUF.SuiteLink.ProfileModules()) do view.titles[item.id] = item.title end
    end
    view.identity = MSUF.ProfileRuntime.Identity()
    view.keep:SetEnabled(false)
    view:Show()
    view.root:Activate()
    MSUF.EventBus:Register("PLAYER_ENTERING_WORLD", view.root.eventKey, Close)
    MSUF.EventBus:Register("UI_SCALE_CHANGED", view.root.eventKey, Close)
    M.setupPreviewKey = Key
    Paint(view.index)
end
