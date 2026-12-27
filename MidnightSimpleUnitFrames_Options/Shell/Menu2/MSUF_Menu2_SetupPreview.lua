-- A single, reusable fitting room. The draft belongs to this window only.
-- Never switch the active profile to draw a sample.
local _, MSUF = ...
local M, GF = MSUF.MSUF2, MSUF.GF
local T, Tr = M.Theme, M.Tr
local view
local IsSecretValue = issecretvalue or MSUF.Util.NoSecret
local counts = { 1, 5, 20, 40 }
if MSUF.Client.SupportsGroupKind("mythicraid") then counts[5] = "mythicraid" end
local units = { "player", "target", "targettarget", "pet", "focus" }
local viewers = { EssentialCooldownViewer = "cooldowns", UtilityCooldownViewer = "utilityCooldowns" }

local function Close()
    view:Hide()
end

local function Back()
    local resume = view.resume
    Close()
    if resume then resume() end
end

-- A Suite window owns the hit regions even when the scene is full screen.
local function CloseInstaller()
    local owner = view.installer
    Close()
    if owner then owner:Hide() end
end

local function Valid()
    if not view.identity then return false end
    if MSUF.Util.InCombat() then
        CloseInstaller()
        return false
    end
    if MSUF.ProfileRuntime.IsCurrentIdentity(view.identity) then return true end
    if view.installer and view.installer.setupApplying == true then
        -- The installer can switch and roll back within one transaction.
        view.identity = MSUF.ProfileRuntime.Identity()
        return true
    end
    CloseInstaller()
    return false
end

local function HideSamples(root)
    if view.samples then
        view.samples:Detach()
        view.samples = nil
        view.note:Show()
    end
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
    if view:GetScript("OnKeyDown") then
        view:SetScript("OnKeyDown", nil)
        view:EnableKeyboard(false)
    end
    MSUF.EventBus:Unregister("PLAYER_ENTERING_WORLD", view.root.eventKey)
    MSUF.EventBus:Unregister("UI_SCALE_CHANGED", view.root.eventKey)
    HideSamples(view.root)
    view.reveal:Hide()
    view.root:Deactivate()
    view.db, view.choices, view.prepare, view.select, view.modules = nil, nil, nil, nil, nil
    view.inline, view.resume, view.refitPending, view.installer = nil, nil, nil, nil
    if view.IsShown and view:IsShown() then view:Hide() end
end

local function AtRect(frame, rect)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", view, "TOPLEFT", rect.x, -rect.y)
end

-- The editor demonstrates all five dispel types together. The setup scene
-- uses ordinary sample debuffs, without the editor's test overlays.
local setupLayers = { dispelOverlay = false, dispelSymbol = false }

-- Only attach to already placed samples. Imported anchor cycles and external
-- providers must never create a dependency on a live or protected frame.
local function ShowUnit(key)
    local scene = view.root:Unit(key)
    if not scene then return end
    scene.choiceProfile, scene.level = view.db, view:GetFrameLevel() + 2
    local spec = scene:Compile()
    if not spec or spec.enabled == false then return end
    -- The shared portrait element paints a class or spell icon when no
    -- sample unit is supplied. Bind a real portrait only for 2D/3D styles.
    local portrait = spec.portrait
    local token
    if portrait.enabled and portrait.render ~= "CLASS" then
        token = "player"
        if key ~= "player" then
            local exists = UnitExists(key)
            if IsSecretValue(exists) ~= true and exists == true then token = key end
        end
    end
    scene:Sample().portraitUnit = token
    scene:SetLayerFilter(setupLayers)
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
    local kind = (count == 4 or count == 5) and "party" or count == "mythicraid" and "mythicraid" or "raid"
    if kind == "mythicraid" then count = 20 end
    local conf = view.db[GF.GetConfigDBKey(kind)]
    if not conf or conf.enabled == false then
        view.groupDisabled = kind == "party" and "Party Frames" or kind == "raid" and "Raid Frames" or "Mythic Raid"
        return
    end
    if kind == "party" and conf.showPlayer == false then count = 4 end
    local scene = view.root:Group(kind)
    scene.choiceProfile = view.db
    GF.EnsureStableGridPosition(kind, count, conf)
    scene:Configure({ level = view:GetFrameLevel() + 2, ignoreOocFade = true })
    scene:SetChoice(GF.CompileSpecFromConf(kind, conf, count, view.db.general, view.db), conf)
    scene:Show(count, { immediate = true })
    local frame = scene:Container()
    local layout = view.modules
    local projected = layout and layout[kind]
    if projected and projected.count == count then return AtRect(frame, projected) end
    if kind == "party" and layout and layout.party1 then return AtRect(frame, layout.party1) end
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

-- The Suite supplies fitted rectangles and display settings. These samples
-- never acquire real action buttons, combat data, map widgets or timers.
local icons = { 135940, 136048, 135812, 135846, 136075, 135932, 136243, 135807, 135953, 136116, 135756, 136170 }
local players = { "Jaina", "Thrall", "Anduin", "Tyrande", "Mapko" }
local rowColors = { "3FC7EB", "0070DD", "C5CBD3", "A330C9", "C69B6D" }
local meterTypes = { "Damage done", "Damage per second", "Healing done", "Healing per second", "Absorbs",
    "Interrupts", "Dispels", "Damage taken", "Avoidable damage taken", "Deaths", "Enemy damage taken", "Threat" }
local masks = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Masks\\"
local circle, rounded = masks .. "circle_mask.tga", masks .. "rounded_mask.tga"
local function Solid(texture, hex, opacity)
    local red, green, blue = T.MenuAccentHexToRGB(hex)
    texture:SetColorTexture(red or .03, green or .05, blue or .08, (opacity or 100) / 100)
end

local function ModulePart(slot, index, shape, border)
    local pool = border and slot.edges or slot.parts
    local part = pool[index]
    if not part then
        part = slot:CreateTexture(nil, border and "BACKGROUND" or "ARTWORK")
        pool[index] = part
    end
    part:ClearAllPoints()
    if shape ~= part.sampleShape then
        if shape then
            if not part.sampleMask then
                part.sampleMask = slot:CreateMaskTexture()
                part.sampleMask:SetAllPoints(part)
            end
            part.sampleMask:SetTexture(shape, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            if not part.sampleShape then part:AddMaskTexture(part.sampleMask) end
        else
            part:RemoveMaskTexture(part.sampleMask)
        end
        part.sampleShape = shape
    end
    part:Show()
    return part
end

local function SampleLine(slot, row, x, y, width, text, align, size)
    local line = slot.lines[row]
    if not line then
        line = T.Font(slot, "GameFontHighlightSmall", "", T.colors.text)
        line:SetWordWrap(false)
        slot.lines[row] = line
    end
    local path, old, flags = line:GetFont()
    if path and old ~= (size or 11) then line:SetFont(path, size or 11, flags) end
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", slot, "TOPLEFT", x, -y)
    line:SetWidth(math.max(1, width))
    line:SetJustifyH(align or "LEFT")
    line:SetTextColor(unpack(T.colors.text))
    T.SetTranslatedText(line, text)
    line:Show()
end

local keycaps = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }
local zoomKeys = { cooldowns = "ess_zoom", utilityCooldowns = "uti_zoom", defensiveCooldowns = "def_zoom", externalCooldowns = "ext_zoom" }
local function DrawIcons(slot, r, c)
    local count = math.min(100, r.count or 12)
    local columns = math.max(1, r.columns or count)
    local gap = r.gap or 0
    local w = r.iconWidth or (r.width + gap) / columns - gap
    local h = r.iconHeight or (r.height + gap) / math.max(1, r.rows or math.ceil(count / columns)) - gap
    local action = r.module == "actionbars"
    local shape = action and ((c[r.key .. "RoundButtons"] or c.buttonShape == 2) and circle or c.buttonShape == 3 and rounded)
    local zoom = c[zoomKeys[r.key]] or c.iconZoom or 7
    if zoom < 0 then zoom = c.globalZoom or 7 end
    local inset = math.max(0, math.min(c.borderSize or 0, (math.min(w, h) - 1) / 2))
    local width, height = math.max(1, w - inset * 2), math.max(1, h - inset * 2)
    local x, y = zoom / 100, zoom / 100
    if width > height then y = .5 - (.5 - y) * height / width
    elseif height > width then x = .5 - (.5 - x) * width / height end
    slot.back:Hide()
    local keys = action and c[r.key .. "Keybind"] and r.key == "bar1"
    for i = 1, count do
        local left, top = (i - 1) % columns * (w + gap), math.floor((i - 1) / columns) * (h + gap)
        if inset > 0 then
            local edge = ModulePart(slot, i, shape or nil, true)
            Solid(edge, c.borderColor)
            edge:SetPoint("TOPLEFT", slot, "TOPLEFT", left, -top)
            edge:SetSize(w, h)
        end
        local part = ModulePart(slot, i, shape or nil)
        part:SetTexture(icons[(i - 1) % #icons + 1])
        part:SetTexCoord(x, 1 - x, y, 1 - y)
        part:SetPoint("TOPLEFT", slot, "TOPLEFT", left + inset, -top - inset)
        part:SetSize(width, height)
        if keys and keycaps[i] then SampleLine(slot, i, left, top + 1, w - 2, keycaps[i], "RIGHT", math.min(12, h * .42)) end
    end
end

local function DrawMeter(slot, r, c)
    Solid(slot.back, c.bgColor, c.bgAlpha)
    local header = c.headerVisible ~= false and (c.headerHeight or 15) or 0
    local top = c.headerOutside and 0 or header
    if header > 0 then
        if not slot.header then slot.header = slot:CreateTexture(nil, "BACKGROUND", nil, 1) end
        slot.header:ClearAllPoints()
        slot.header:SetPoint("TOPLEFT", slot, "TOPLEFT", 0, header - top)
        slot.header:SetSize(r.width, header)
        Solid(slot.header, c.headerColor, c.headerAlpha)
        slot.header:Show()
        if c.showTitle ~= false then
            local size = c.headerFontSize or 11
            SampleLine(slot, 11, 4, top - (header + size) / 2, r.width - 8,
                Tr(meterTypes[c[r.key .. "Type"]] or r.label), "LEFT", size)
        end
    end
    local height, gap = c.barHeight or 18, c.barSpacing or 1
    for i = 1, #players do
        local y = top + (i - 1) * (height + gap)
        if y + height > r.height then break end
        local part = ModulePart(slot, i)
        Solid(part, c.classColors == false and c.barColor or rowColors[i], c.barAlpha)
        part:SetSize(r.width * (1.08 - i * .12), height)
        part:SetPoint("TOPLEFT", slot, "TOPLEFT", 0, -y)
        if c.showNames ~= false then
            local size = c.leftSize or 11
            local prefix = c.rank == false and "" or i .. ".  "
            SampleLine(slot, i, 5, y + (height - size) / 2, r.width - 54, prefix .. players[i], "LEFT", size)
        end
        if c.showValues ~= false then
            local size = c.rightSize or 11
            SampleLine(slot, i + 5, 0, y + (height - size) / 2, r.width - 5, (120 - 13 * i) .. "K", "RIGHT", size)
        end
    end
end

local function DrawMap(slot, r, c)
    slot.back:Hide()
    local art = ModulePart(slot, 1, c.shape == 2 and circle or nil)
    art:SetTexture("Interface\\AddOns\\MidnightSimpleUnitFrames_Options\\Media\\PreviewBackgrounds\\silvermoon.png")
    art:SetTexCoord(.25, .75, .08, .92)
    art:SetAllPoints(slot)
    local arrow = ModulePart(slot, 2)
    arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
    arrow:SetTexCoord(0, 1, 0, 1)
    arrow:SetSize(22, 22)
    arrow:SetPoint("CENTER", slot, "CENTER")
    if c.styleTexture == 8 or r.artwork then
        if not slot.trim then slot.trim = slot:CreateTexture(nil, "OVERLAY") end
        local trim = slot.trim
        trim:ClearAllPoints()
        trim:SetPoint("CENTER", slot, "CENTER")
        if c.styleTexture == 8 then
            trim:SetAtlas("ui-hud-minimap-frame")
            trim:SetSize(r.width * 215 / 198, r.height * 226 / 198)
        else
            trim:SetTexture(r.artwork)
            trim:SetTexCoord(0, 1, 0, 1)
            trim:SetSize(r.width, r.height)
        end
        trim:SetAlpha((c.styleAlpha or 100) / 100)
        trim:Show()
    end
    if c.infoClock then SampleLine(slot, 1, 0, r.height - 16, r.width, "12:00", "CENTER") end
end

local objectives = {
    { "Dalaran", "Kirin Tor", "5 / 8", "campaignColor" },
    { "Velyra", "Voidcaller", "0 / 1", "importantColor" },
    { "Silvermoon", "Sunwell", "3 / 5", "focusedColor" },
    { "Khaz Modan", "Ironforge", "2 / 3", "textColor" },
    { "Stormwind", "Mapko", "1 / 1", "completeColor" },
}
local function DrawList(slot, r, c)
    local chat = r.module == "chat"
    local size = chat and c.fontSize and c.fontSize > 0 and c.fontSize or c.entrySize or 11
    local detail = c.objectiveSize or 11
    local step = chat and size + 5 or size + detail + (c.compactQuestRows and 5 or 12)
    if chat then Solid(slot.back, c.panelColor, c.panelAlpha)
    else Solid(slot.back, c.backgroundColor, c.backgroundOpacity) end
    for i = 1, math.min(#players, math.floor((r.height - 18) / step)) do
        local y = 17 + (i - 1) * step
        if chat then
            SampleLine(slot, i, 6, y, r.width - 12, "|cff" .. rowColors[i] .. "[" .. players[i]
                .. "]|r  |T" .. icons[i] .. ":12|t  " .. (i * 3) .. "s", "LEFT", size)
        else
            local row = objectives[i]
            SampleLine(slot, i, 8, y, r.width - 16, "|cff" .. (c[row[4]] or "ffd36a") .. row[1] .. "|r", "LEFT", size)
            local icon = c.questProgressColumn and c.showQuestObjectiveIcons and ("|T" .. icons[i] .. ":12|t  ") or ""
            local progress = c.questProgressColumn and "" or "   " .. row[3]
            SampleLine(slot, i + 5, 14, y + size + 2, r.width - 24, "|cff" .. (c.mutedColor or "c7cfd9")
                .. icon .. row[2] .. progress .. "|r", "LEFT", detail)
            if c.questProgressColumn then
                SampleLine(slot, i + 10, 0, y + size + 2, r.width - 10, row[3], "RIGHT", detail)
            end
        end
    end
end

local dataValues = { [2] = "12 480g", [3] = "38 / 120", [4] = "96%", [5] = "12:00", [6] = "60 FPS", [7] = "28 ms",
    [9] = "Silvermoon", [13] = "60 FPS   28 ms", [24] = "Menu", [27] = "42 MB", [34] = "18 ms", [35] = "72%" }
local function DrawData(slot, r, c)
    local p, label = "bar" .. r.key:sub(5), ""
    if c[p .. "BackgroundEnabled"] == false then slot.back:Hide()
    else Solid(slot.back, c[p .. "BackgroundColor"], c[p .. "BackgroundOpacity"]) end
    for i = 1, 12 do
        local key = p .. "Slot" .. i
        local id = c[key]
        if id and id > 1 and not c[key .. "Hidden"] then
            local value = dataValues[id] or "-"
            label = label == "" and value or label .. "     " .. value
        end
    end
    SampleLine(slot, 1, 0, (r.height - (c[p .. "FontSize"] or 11)) / 2, r.width, label, "CENTER", c[p .. "FontSize"])
end

local function DrawPanel(slot, r, c)
    if r.key == "combatTime" then
        slot.back:Hide()
        SampleLine(slot, 1, 0, 0, r.width, "01:24", "CENTER", r.height)
        return
    end
    local label = view.titles[r.module] or Tr(r.label or r.module)
    if r.key == "compass" then
        slot.back:Hide()
        if r.compassArt then
            local strip = ModulePart(slot, 1)
            strip:SetTexture(r.compassArt)
            strip:SetTexCoord(0, 1, 0, 1)
            strip:SetPoint("BOTTOMLEFT", slot, "BOTTOMLEFT", 0, -r.height * 2 / 34)
            strip:SetSize(r.width, r.height * 16 / 34)
        end
        SampleLine(slot, 1, 0, 2, r.width, "N", "CENTER", 12)
        return
    end
    if r.key == "raidControl" then label = Tr(r.label) end
    if r.kind == "meter" then return DrawMeter(slot, r, c)
    elseif r.kind == "list" then DrawList(slot, r, c)
    elseif r.kind == "map" then return DrawMap(slot, r, c)
    elseif r.module == "dataTexts" then return DrawData(slot, r, c)
    elseif r.artwork then
        local part = ModulePart(slot, 1)
        part:SetTexture(r.artwork)
        part:SetTexCoord(0, 1, 0, 1)
        part:SetAllPoints(slot)
    elseif r.fillColor then
        local part = ModulePart(slot, 1)
        part:SetPoint("LEFT", slot, "LEFT")
        part:SetSize(r.width * .72, r.height)
        Solid(part, r.fillColor)
        if r.module == "xpBar" then
            Solid(slot.back, c.customPanel)
            SampleLine(slot, 1, 0, (r.height - (c.xpTextSize or 11)) / 2, r.width, "72%", "CENTER", c.xpTextSize)
            return
        end
        label = label .. "   72%"
    end
    if r.width >= 64 and r.height >= 14 then
        slot.name:SetText(label)
        slot.name:SetWidth(r.width - 6)
        slot.name:Show()
    end
end

local emptyConfig = {}
local function DrawModule(i, rect)
    local slot = view.slots[i]
    if not slot then
        slot = CreateFrame("Frame", nil, view.moduleLayer)
        slot.back = slot:CreateTexture(nil, "BACKGROUND")
        slot.back:SetAllPoints(slot)
        slot.name = T.Font(slot, "GameFontHighlightSmall", "", T.colors.text)
        slot.name:SetPoint("TOP", slot, "TOP", 0, -2)
        slot.name:SetWordWrap(false)
        slot.parts, slot.lines, slot.edges = {}, {}, {}
        view.slots[i] = slot
    end
    slot:SetSize(rect.width, rect.height)
    AtRect(slot, rect)
    for _, part in ipairs(slot.parts) do part:Hide() end
    for _, line in pairs(slot.lines) do line:Hide() end
    for _, edge in ipairs(slot.edges) do edge:Hide() end
    slot.name:Hide()
    if slot.trim then slot.trim:Hide() end
    if slot.header then slot.header:Hide() end
    slot.back:SetColorTexture(.03, .05, .08, .83)
    slot.back:Show()
    local c = rect.config or emptyConfig
    local samples = view.modules.samples
    if samples and samples.PaintPanel and samples:PaintPanel(view.moduleLayer, slot, rect) then
        slot.back:Hide()
    elseif rect.kind == "icons" then
        DrawIcons(slot, rect, c)
    else
        DrawPanel(slot, rect, c)
    end
    slot:Show()
    view.anchors[rect.key] = slot
end

-- Unit and group scenes already own portraits, auras, resources and casts.
-- Only these extra frame decorations have no equivalent in those painters.
local extras = { "playerDefensives", "combatTime", "mainSwing", "offSwing" }
local function DrawModules()
    wipe(view.anchors)
    for _, slot in ipairs(view.slots) do slot:Hide() end
    if not view.modules then return end
    local index = 0
    for _, rect in ipairs(view.modules) do
        if rect.module ~= "frames" then
            index = index + 1
            DrawModule(index, rect)
        end
    end
    for _, key in ipairs(extras) do
        local rect = view.modules[key]
        if rect and not view.anchors[key] then
            index = index + 1
            DrawModule(index, rect)
        end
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

local function FitUnit(conf, rect)
    if not rect or not conf then return end
    conf.width, conf.height = rect.width, rect.height
    if rect.config then
        for field, value in pairs(rect.config) do conf[field] = value end
    end
end

-- Only a disposable draft from the raw stand-alone catalog needs these hints.
local function FitSample(db, layout)
    for _, key in ipairs(units) do FitUnit(db[key], layout[key]) end
    FitUnit(db.boss, layout.boss)
    local party, conf = layout.party or layout.party1, db.gf_party
    if party and conf then
        conf.width, conf.height = party.cellWidth or party.width, party.cellHeight or party.height
        conf.spacing = party.gap or conf.spacing
    end
    local raid = layout.raid
    if raid and db.gf_raid then
        db.gf_raid.width, db.gf_raid.height, db.gf_raid.spacing = raid.cellWidth, raid.cellHeight, raid.gap
    end
end

local function Render(db, modules, standalone)
    if standalone and modules then FitSample(db, modules) end
    view.db, view.modules, view.approximate = db, modules, false
    DrawModules()
    view.moduleButton:SetShown(modules ~= nil)
    view.moduleLayer:SetShown(modules ~= nil and view.showModules)
    view.moduleButton:SetActive(view.showModules)
    M.UnitEditorAuraRows.PaintPreviewAuras(db, DrawUnits)
    SelectCount(view.count)
    view.samples = modules and modules.samples
    if view.samples then
        view.samples:Mount(view.moduleLayer, view.panel, view.inline, view.bottom, view.showModules, view.anchors, view.dock)
        if not view.inline then view.note:Hide() end
    end
end

local function FitScreen(width, height)
    local scale = math.min(UIParent:GetWidth() / width, UIParent:GetHeight() / height)
    view:SetSize(width, height)
    view:SetScale(scale * UIParent:GetEffectiveScale() / view:GetParent():GetEffectiveScale())
    view.panel:SetScale(math.min(1 / scale, (width - 12) / 816))
end

local function Paint(index)
    if not Valid() then return end
    local item = view.choices[index]
    view.keep:SetEnabled(false)
    view.index = index
    view.bottom = view.preferredBottom
    view.title:SetText(item.label .. "    " .. index .. " / " .. #view.choices)
    HideSamples(view.root)
    view.db, view.modules, view.approximate = nil, nil, false
    local db, projection = view.prepare(item)
    if not (db and db.general) then
        DrawModules()
        view.moduleButton:Hide()
        view.note:SetText(Tr("Import failed."))
        return
    end
    if projection then FitScreen(projection.width, projection.height)
    elseif view.suite and item.key then projection = M.SetupModulePreview(item.key, view:GetWidth(), view:GetHeight()) end
    if projection and item.samples then item.samples.FromPreset(projection, item) end
    if not view.choseGroup then view.count = projection and projection.raid and projection.raid.count or 5 end
    if not view.choseBoss then view.boss = projection and projection.boss ~= nil or false end
    Render(db, projection, item.standalone)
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
    if key == "ESCAPE" then Back()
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
    local inset, shift = 14, 0
    if view.samples then inset, shift = view.samples:Dock(bottom) end
    panel:SetPoint(point, view, point, shift or 0, bottom and inset or -inset)
    view.bottom = bottom
end

local function Toolbar()
    local panel = T.Panel(view, nil, T.colors.panel2, T.colors.borderSoft)
    view.panel, view.dock = panel, Dock
    panel:SetSize(816, 113)
    panel:EnableMouse(true)
    local shade = panel:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(panel)
    shade:SetColorTexture(.025, .035, .05, .96)
    Dock(false)
    Control("Back", 12, 10, 112, Back)
    Control("<", 134, 10, 46, function() Step(-1) end)
    view.title = T.Font(panel, "GameFontNormalLarge", "", T.colors.text)
    view.title:SetPoint("TOP", panel, "TOP", -86, -15)
    view.title:SetWidth(270)
    view.title:SetWordWrap(false)
    -- Dense layouts have no empty 816x113 space. Let the user inspect the
    -- whole composition and return by clicking anywhere, even over a sample.
    local reveal = CreateFrame("Button", nil, view)
    view.reveal = reveal
    reveal:SetAllPoints(view)
    reveal:Hide()
    reveal:SetScript("OnClick", function()
        reveal:Hide()
        panel:Show()
    end)
    view.hideToolbar = Control("Hide", 464, 10, 98, function()
        if view.samples then view.samples:Close() end
        panel:Hide()
        reveal:Show()
    end)
    Control(">", 570, 10, 46, function() Step(1) end)
    view.keep = Control("Select preset", 626, 10, 178, Keep)
    if T.ApplyNeonEdge then T.ApplyNeonEdge(view.keep, "ambient", { variant = "card" }) end
    local labels = { "Solo", "Party", "Raid 20", "Raid 40", "Mythic" }
    local step = math.floor(365 / #counts)
    for i, n in ipairs(counts) do
        view.sizes[n] = Control(labels[i], 12 + (i - 1) * step, 48, step - 6, function()
            if view.db then
                view.choseGroup = true
                if view.count ~= n then SelectCount(n) end
            end
        end)
    end
    view.bossButton = Control("Boss Frames", 382, 48, 134, function()
        if not view.db then return end
        view.choseBoss = true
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
        if view.samples then view.samples:SetVisible(view.showModules) end
        view.moduleButton:SetActive(view.showModules)
    end)
    view.note = T.Font(panel, "GameFontHighlightSmall", "", T.colors.muted)
    view.note:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -87)
    view.note:SetWidth(584)
    view.note:SetJustifyH("LEFT")
    Control("Move toolbar", 620, 80, 184, function()
        view.preferredBottom = not view.bottom
        Dock(view.preferredBottom)
    end)
end

-- Scale changes arrive in bursts. Project the final viewport once, unless
-- another installer action has already replaced or closed the scene.
local function RefitScene()
    if not view.refitPending then return end
    view.refitPending = nil
    if view:IsVisible() and Valid() then view.resume() end
end

local function RefreshScene(event)
    if not view:IsVisible() or not view.resume or not Valid() then
        Close()
    elseif view.inline and event == "PLAYER_ENTERING_WORLD" then
        -- World entry can change portrait units without changing the layout.
        M.UnitEditorAuraRows.PaintPreviewAuras(view.db, DrawUnits)
    elseif view.inline then
        view.refitPending = true
        MSUF.Scheduler.RunNextFrame(RefitScene)
    else
        Back()
    end
end

local function Create(parent)
    view = CreateFrame("Frame", nil, parent)
    view:Hide()
    view:SetClipsChildren(true)
    view._msuf2PreviewBackground = "city_scene"
    view.moduleLayer = CreateFrame("Frame", nil, view)
    view.moduleLayer:SetAllPoints(view)
    view.root = GF.NewPreviewScene(view, RefreshScene)
    -- The installer owns a snapshot. Applying the live profile can invalidate
    -- its identity, but only installer edits and viewport changes refit it.
    view.root.onConfig = Valid
    view.root.onCombat = CloseInstaller
    view:SetScript("OnHide", Finish)
    view.sizes, view.slots, view.anchors, view.titles = {}, {}, {}, {}
    Toolbar()
    M.setupPreview = view
end

-- One scene follows the visible installer. Keep the viewport in UI units:
-- only the outer canvas scales down, so anchors never resolve against a thumbnail.
local function Mount(parent, width, height, suite, inline)
    if not view then Create(parent) end
    if view.identity and inline and view.inline and view:GetParent() == parent and view.suite == suite
        and MSUF.ProfileRuntime.IsCurrentIdentity(view.identity) then
        HideSamples(view.root)
        view:SetSize(width, height)
        view:SetScale(math.min(parent:GetWidth() / width, parent:GetHeight() / height))
        return
    end
    if view.identity then Close() end
    view:ClearAllPoints()
    view:SetParent(parent)
    view.inline, view.suite = inline, suite
    view:SetFrameStrata(inline and parent:GetFrameStrata() or "FULLSCREEN_DIALOG")
    local level = inline and parent:GetFrameLevel() + 1 or M.MENU_POPUP_FRAME_LEVEL + 1
    view:SetFrameLevel(level)
    view:SetPoint("CENTER", inline and parent or UIParent, "CENTER", 0, 0)
    if inline then
        view:SetSize(width, height)
        view:SetScale(math.min(parent:GetWidth() / width, parent:GetHeight() / height))
    else
        FitScreen(width, height)
    end
    -- Reparenting resets levels. The toolbar and inline module inspector
    -- share this upper bound, above unit painters and the canvas hit regions.
    view.panel:SetFrameLevel(level + MSUF.UF.Layers.ElementLevel(30, 30, 31) + 32)
    view.reveal:SetFrameLevel(view.panel:GetFrameLevel() + 1)
    view:EnableMouse(not inline)
    view.panel:SetShown(not inline)
    M.PreviewHelpers.ApplyPreviewBackground(view, T.colors, T)
    view.casts, view.showModules = true, true
    view.choseGroup, view.choseBoss = false, false
    if suite then
        wipe(view.titles)
        for _, item in ipairs(MSUF.SuiteLink.ProfileModules()) do view.titles[item.id] = item.title end
    end
    view.identity = MSUF.ProfileRuntime.Identity()
    view:Show()
    view.root:Activate()
    MSUF.EventBus:Register("PLAYER_ENTERING_WORLD", view.root.eventKey, RefreshScene)
    MSUF.EventBus:Register("UI_SCALE_CHANGED", view.root.eventKey, RefreshScene)
end

function M.RenderSetupPreview(canvas, db, modules, refresh, standalone)
    if MSUF.Util.InCombat() or not canvas:IsVisible() then return false end
    if not db or not db.general then
        if view and view:GetParent() == canvas then Close() end
        return false
    end
    local width = modules and modules.width or UIParent:GetWidth()
    local height = modules and modules.height or UIParent:GetHeight()
    if width <= 0 or height <= 0 or canvas:GetWidth() <= 0 or canvas:GetHeight() <= 0 then return false end
    Mount(canvas, width, height, modules ~= nil, true)
    view.installer = modules and modules.layout and canvas.setupWindow or nil
    view.resume, view.refitPending = refresh, nil
    view.count = modules and modules.raid and modules.raid.count or 5
    view.boss = modules and modules.boss ~= nil or false
    Render(db, modules, standalone)
    return true
end

local function WindowKey(self, key)
    self:SetPropagateKeyboardInput(not Key(key))
end

function M.OpenSetupPreview(choices, current, suite, prepare, select, resume, owner)
    local parent = owner or M.frame
    if MSUF.Util.InCombat() or not parent:IsVisible() then return end
    Mount(parent, UIParent:GetWidth(), UIParent:GetHeight(), suite, false)
    view.installer = owner
    view.choices, view.prepare, view.select, view.resume = choices, prepare, select, resume
    view.index = 1
    for i, item in ipairs(choices) do if item.value == current then view.index = i end end
    if owner then
        view:SetScript("OnKeyDown", WindowKey)
        view:EnableKeyboard(true)
    else
        M.setupPreviewKey = Key
    end
    Paint(view.index)
end

-- The installer owns the fitted layout. Only private, normalized frame data
-- goes through the preview painters, including when keeping a live profile.
M.SetupPreview = {
    Render = M.RenderSetupPreview,
    Open = M.OpenSetupPreview,
    Prepare = function(frames) return MSUF.ProfileImportReview.PrepareSnapshot(frames) end,
}

-- The Suite installer layout also ships with standalone Core. Both owners
-- supply their own themed widgets and keep their own profile transaction.
local Setup = M.SetupPreview
function Setup.Header(window, label, count)
    window.brand = label(window, "GameFontNormalSmall", 36, -19, 310, 17)
    window.brand:SetText(Tr("Setup"))
    window.step = label(window, "GameFontNormalSmall", 455, -19, 89, 17)
    window.step:SetJustifyH("RIGHT")
    window.title = label(window, "GameFontNormalLarge", 36, -47, 508, 30)
    window.body = label(window, "GameFontHighlight", 36, -108, 508, 57)
    window.progress = {}
    local width = (508 - (count - 1) * 7) / count
    for i = 1, count do
        local segment = window:CreateTexture(nil, "ARTWORK")
        segment:SetSize(width, 3)
        segment:SetPoint("TOPLEFT", window, "TOPLEFT", 36 + (i - 1) * (width + 7), -87)
        segment:SetColorTexture(1, 1, 1, 1)
        window.progress[i] = segment
    end
end

function Setup.PresetRow(window, index, card, button, name, select, trial)
    local row = card(window, 36, 343 - (index - 1) * 20, select)
    row:SetSize(508, 19)
    row.title:ClearAllPoints()
    row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 16, -1)
    row.title:SetSize(256, 17)
    row.title:SetJustifyH("LEFT")
    row.title:SetText(name)
    row.mark:ClearAllPoints()
    row.mark:SetPoint("TOPLEFT", row, "TOPLEFT", 388, -1)
    row.mark:SetSize(105, 17)
    row.mark:SetJustifyH("RIGHT")
    row.try = button(row, 275, 0, 110, Tr("Try on"), trial)
    row.try:SetHeight(19)
    row.try.caption:SetSize(106, 18)
    row.try.caption:SetFontObject("GameFontHighlightSmall")
    return row
end

function Setup.PreviewPanel(window, panel, label, pixel, create)
    local pane = panel(window, 564, 58, 340, 390)
    pane.title = label(pane, "GameFontNormal", 14, -12, 312, 24, "section")
    pane.canvas = pixel(create("Frame", nil, pane))
    pane.canvas.setupWindow = window
    pane.canvas:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -44)
    pane.canvas:SetSize(312, 175.5)
    pane.canvas:SetClipsChildren(true)
    return pane
end
