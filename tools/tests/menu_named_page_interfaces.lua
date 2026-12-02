-- menu_named_page_interfaces.lua <root> <client> [ownedBaseline] [--observe]
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local observe = arg[3] == "--observe" or arg[4] == "--observe"
if arg[3] == "--observe" then arg[3] = nil end
local captured = {}
local contracts = {
    Frame = {
        Runtime = "Core Menu Exports EnsureDB IsSecret", Scene = "Render Stage RenderAuras AuraLanes ExtraOptions AdditionalPrefixes",
        Layout = "PixelLayoutRegion Floor Max Min", Layers = "API SetFrameLevel ElementLevel IsOn Alpha",
    },
    Spells = {
        Runtime = "Core Menu Wipe", Layout = "PixelLayoutRegion Floor Max Min IconScale",
        Layers = "API SetFrameLevel ElementLevel ApplyHandleStrata SyncIconDetailLevels",
        Scene = "Finalize Stage EmptyAppearance SelectedPlacedDefault",
    },
    Layout = {
        Profile = "EnsureDB GetConf GetGeneral ReadBool ReadNumber NormalizeBossLayoutMode UpdateLoadActive",
        Controls = "Widgets Theme Schema SetControlEnabled SettingMeta RegisterControl UnitOptions TooltipOptions Shared",
        Layout = "PixelLayoutRegion LoadConditions BossLayouts Separators AnchorSectionHeight",
        HealthColors = "Global Labels Aliases Options", Runtime = "Core RequestUnitApply",
    },
    Castbar = {
        Profile = "Fields GetGeneral UnitTopLabel ReadBool SetBool ReadGeneralBool SetGeneralBool NormalizePortrait SetPortraitValue",
        Controls = "Widgets Schema Row Card Note SettingMeta ReviewedMeta RegisterControl Shared",
        Runtime = "OnSettingsChanged SuppressBlizzardPlayerCastbars ShowReloadPopup", Tabs = "Normalize Current SetBodyHeight Build PrepareTarget",
    },
    Portrait = {
        Profile = "GetConf ReadBool ReadNumber SetNumber NormalizePortrait SetPortraitValue",
        Controls = "Widgets Schema Row Card PixelLayoutRegion ControlMeta ReviewedMeta Shared",
        Portrait = "Render Shapes Borders CastbarUnits", Tabs = "Normalize Current SetBodyHeight Build PrepareTarget",
    },
    Power = {
        Profile = "Units GetConf GetGeneral GetBars UnitTopLabel ReadBool SetBool ReadNumber SetNumber IsPlayerPowerManagedByClassResources",
        Controls = "Widgets Schema Row Card SettingMeta RegisterControl Shared", Runtime = "Core EnsureCooldownWidthObservers",
    },
}
local domains = {
    Frame = { "Runtime", "Scene", "Layout", "Layers" },
    Spells = { "Runtime", "Layout", "Layers", "Scene" },
    Layout = { "Profile", "Controls", "Layout", "HealthColors", "Runtime" },
    Castbar = { "Profile", "Controls", "Runtime", "Tabs" },
    Portrait = { "Profile", "Controls", "Portrait", "Tabs" },
    Power = { "Profile", "Controls", "Runtime" },
}
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "uf_player", beforeCore = function(world)
    local load = world.LoadFile
    function world:LoadFile(path, addon, ns)
        local names = path:match("MSUF_Menu2_UnitSections.lua$") and { "Layout" }
            or path:match("MSUF_Menu2_UnitFrameVisuals.lua$") and { "Castbar", "Portrait", "Power" }
            or path:match("MSUF_Menu2_GroupPreview_Render.lua$") and { "Frame", "Spells" }
        for _, name in ipairs(names or {}) do
            local factories = (name == "Frame" or name == "Spells") and world.core.MSUF2.GroupRenderFactories
                or name == "Layout" and world.core.MSUF2.UnitSectionFactories or world.core.MSUF2.UnitVisualFactories
            local factory = factories[name]
            factories[name] = function(...)
                local prior = captured[name]
                captured[name] = { factory = factory, args = { ... }, calls = (prior and prior.calls or 0) + 1 }
                return factory(...)
            end
        end
        return load(self, path, addon, ns)
    end
end }, arg[3])
local count = 0
for _, name in ipairs({ "Layout", "Castbar", "Portrait", "Power", "Frame", "Spells" }) do
    local entry = assert(captured[name], name .. " factory was not bound")
    if not observe then
        assert(#entry.args == #domains[name] and type(entry.args[1]) == "table",
            name .. " still takes a positional context list")
        for i, domainName in ipairs(domains[name]) do
            local domain, prefix = entry.args[i], name .. "." .. domainName
            for _, invalid in ipairs({ false, "missing" }) do
                if invalid == false then entry.args[i] = false else entry.args[i] = nil end
                local ok, message = pcall(entry.factory, unpack(entry.args, 1, #domains[name]))
                entry.args[i] = domain
                assert(not ok and tostring(message):find(prefix .. " interface is required", 1, true), prefix .. " was not required")
            end
            local required = {}
            for key in contracts[name][domainName]:gmatch("%S+") do
                required[key] = true
                local value = assert(domain[key], prefix .. "." .. key .. " was not supplied")
                domain[key] = nil
                local ok, message = pcall(entry.factory, unpack(entry.args))
                domain[key] = value
                assert(not ok and tostring(message):find(prefix .. "." .. key .. " is required", 1, true),
                    prefix .. " did not reject missing named field " .. key)
                count = count + 1
            end
            for key in pairs(domain) do assert(required[key], prefix .. "." .. key .. " lacks a missing-field test") end
        end
    end
    assert(entry.calls == 1, name .. " was rebound during page build")
end
-- Build the real lazy sections on every available unit page, including every portrait tab.
-- --observe replays the positional baseline too; compare its receipts with the named build.
local function Encode(value, seen)
    local kind = type(value)
    if kind == "function" then return "<function>" end
    if kind ~= "table" then return kind .. ":" .. tostring(value) end
    if value.GetObjectType then return "<widget>" end
    seen = seen or {}
    if seen[value] then return "<cycle>" end
    seen[value] = true
    local keys, out = {}, {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(keys) do out[#out + 1] = Encode(key) .. "=" .. Encode(value[key], seen) end
    seen[value] = nil
    return "{" .. table.concat(out, ",") .. "}"
end
-- Replayed both the positional owners at 13ac6bd6a and named owners with
-- the current client graph: every row matches. Dropdown search metadata now
-- retains semantic labels instead of the selected value and its stale anchor.
-- 7.0.5 adds 3D Render, rotation and portrait background settings.
-- Responsive controls use narrower slider widths and 26 px selectors; all
-- portrait/power rows were compared with the historical positional receipt.
local expectedReceipts = {
    Mainline = { 54, 1933807585 },
    Vanilla = { 30, 2955415786 },
    TBC = { 48, 951879892 },
    Mists = { 54, 3647689667 },
    Forever = { 48, 2117986231 },
}
local M, builds, receipts = mw.M, 0, {}
local function InSection(widget, entry)
    while widget do
        if widget == entry.sections.portrait or widget == entry.sections.power_bar then return true end
        widget = widget:GetParent()
    end
    return false
end
local portraitSegments = { ["unit/portrait/workspace_tab"] = true,
    ["unit/portrait/portraitsizemode"] = true, ["unit/portrait/position"] = true }
local function Receipt(page, tab)
    local entry, rows = M.cache[page], {}
    local resourcePresenceControls = 0
    for _, record in ipairs(M.RuntimeControlCatalog.GetRecords()) do
        local control = M.RuntimeControlCatalog.Get(record.controlId)
        local widget = control and control.widget
        if record.pageKey == page and widget and InSection(widget, entry) then
            local command = widget._msuf2CommandAction or record.command
            local values = widget.GetValues and widget:GetValues() or widget.values
            if type(values) == "function" then values = values() end
            local low, high = widget:GetMinMaxValues()
            -- Assert the intended resource limits, then retain the historical
            -- positional receipt for every other control property and layout.
            local setting = command and command.settingKey or ""
            if setting:match("%.detachedPowerBarWidth$") then
                assert(low == (arg[3] and 20 or 10) and high == 800, "detached width bounds changed unexpectedly")
                low = 20
            elseif setting:match("%.detachedPowerBarHeight$") then
                assert(low == 2 and high == (arg[3] and 80 or 800), "detached height bounds changed unexpectedly")
                high = 80
            end
            local height = widget:GetHeight()
            if portraitSegments[record.controlPath] then
                -- These three segments deliberately gained 2 px in the selected-tab design.
                assert(height == 26 or (observe and height == 24), "portrait segment height changed")
                height = 24
            end
            -- The new resource-presence toggle is tested explicitly; retain the
            -- positional parity receipt for every pre-existing control.
            if setting:match("%.powerHideMissingResource$") then
                assert(record.label == "Hide when resource is missing" and command.get() == false,
                    "resource-presence toggle changed its identity or opt-in default")
                resourcePresenceControls = resourcePresenceControls + 1
            else
                rows[#rows + 1] = Encode({ record, values, command and command.get and command.get(), low, high,
                    widget.valueStep, widget._msuf2SearchMeta, widget._msuf2ExactTargetContracts, widget:IsShown(), widget:IsEnabled(),
                    widget:GetWidth(), height })
            end
        end
    end
    assert(#rows > 0, page .. " did not build portrait/power controls")
    table.sort(rows)
    local a, b = 1, 0
    for _, row in ipairs(rows) do
        for i = 1, #row do a = (a + row:byte(i)) % 65521; b = (b + a) % 65521 end
    end
    local portrait, power = entry.sections.portrait, entry.sections.power_bar
    assert(resourcePresenceControls == (power and not arg[3] and 1 or 0), "resource-presence toggle missing or duplicated")
    -- The new opt-in row increases the owning section by exactly 24 px.
    local powerHeight = power and power:GetHeight() - (arg[3] and 0 or 24) or "absent"
    local receipt = string.format("PARITY %s %s %s controls=%d digest=%.0f heights=%s/%s", flavor, page, tab, #rows, b * 65536 + a,
        portrait and portrait:GetHeight() or "absent", powerHeight)
    receipts[#receipts + 1] = receipt
    if observe then print(receipt) end
end
for _, unit in ipairs({ "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss", "arena" }) do
    local page = "uf_" .. unit
    if M.pages[page] then
        assert(mw:Select(page), "could not select " .. page)
        local entry = assert(M.cache[page])
        for _, id in ipairs({ "portrait", "power_bar" }) do
            local sec = entry.sections[id]
            if sec then
                sec._msuf2CollapsibleEntry.SetOpenImmediate(true)
                assert(M.Widgets.EnsureSectionContent(sec), "could not build " .. page .. "." .. id)
                builds = builds + 1
            end
        end
        for _, tab in ipairs({ "general", "placement", "geometry", "border", "dragon", "advanced" }) do
            if entry.sections.portrait then assert(entry.sections.portrait._msuf2GuidedSelectTab(tab), "portrait tab " .. tab) end
            mw:RunTimers()
            M.Theme.StopAllMenuAnimations()
            Receipt(page, tab)
        end
    end
end
mw:Select("uf_target")
mw:Select("uf_player")
for name, entry in pairs(captured) do assert(entry.calls == 1, name .. " interface was allocated per build") end
assert(builds > 0, "no real lazy sections built")
local a, b = 1, 0
local receiptText = table.concat(receipts, "\n")
for i = 1, #receiptText do a = (a + receiptText:byte(i)) % 65521; b = (b + a) % 65521 end
local expected = assert(expectedReceipts[flavor], "unsupported receipt client")
if observe then print("NAMED_DIGEST " .. flavor .. " " .. #receipts .. " " .. string.format("%.0f", b * 65536 + a)) end
assert(#receipts == expected[1] and b * 65536 + a == expected[2], "portrait/power page build changed from positional baseline")
print("PASS named page interfaces " .. flavor .. ": " .. count .. " required fields; " .. builds .. " real sections; one binding per owner")

-- Compare the real composed preview's native drawing calls with the positional owners.
local drawing, methodNames = {}, { "SetTexture", "SetAtlas", "SetTexCoord", "SetText", "SetVertexColor", "SetTextColor",
    "SetStatusBarColor", "SetValue", "SetAlpha", "SetSize", "SetPoint", "SetFrameLevel", "SetShown" }
local active = false
for _, name in ipairs(methodNames) do
    local original = mw.world.widgets.Methods[name]
    if original then
        mw.world.widgets.Methods[name] = function(self, ...)
            if active then drawing[#drawing + 1] = name .. Encode({ ... }) end
            return original(self, ...)
        end
    end
end
mw.core.GF.EnsureDB()
-- Freeze the positional receipt's original Current mode. The new All default
-- and configured PvP examples have separate end-to-end status contracts.
M.gfStatusPreviewMode = "current"
for _, scope in ipairs({ "party", "raid" }) do
    M.gfScope = scope
    -- The old receipt includes PvP only where the live context enabled it.
    -- Freeze that visible input; preview-only PvP is covered separately.
    local conf = mw.core.GF.GetConf(scope)
    local pvp = conf.pvpIcon
    local pvpSpec = mw.core.GF.CompileSpec(scope).status.pvp
    conf.pvpIcon = pvpSpec.enabled == true
        and (flavor ~= "Forever" or mw.core.UF.PVPIndicatorContextActive())
    mw.core.GF.InvalidateCompiledSpecs(scope)
    local box = M.GroupPreview.CreateNative(mw.env.UIParent, { width = 760, key = "gf_layout" })
    box:Show()
    box._stage:SetSize(600, 220)
    box._animationEnabled, box._animationElapsed = true, 0.25
    for _ = 1, 3 do box:Refresh("SETTINGS") end
    local roleLabel = box._handles.status_roleIcon._label
    assert(roleLabel:GetText() == "Role", "role handle lost its creation label")
    local layerHandle = box._handles.status_layerStatusText
    assert((layerHandle ~= nil) == (flavor == "Forever"), "unexpected layer status handle availability")
    if layerHandle then assert(layerHandle._label:GetText() == "Layer Status Text", "layer status handle lost its creation label") end
    active = true
    box:Refresh("SETTINGS")
    assert(box:RefreshAnimation(), "group preview did not animate")
    active = false
    assert(box._msufGFScene.mock._cell, "group preview did not compose an engine cell")
    box:Hide()
    conf.pvpIcon = pvp
    mw.core.GF.InvalidateCompiledSpecs(scope)
end
local a, b = 1, 0
for _, row in ipairs(drawing) do
    for i = 1, #row do a = (a + row:byte(i)) % 65521; b = (b + a) % 65521 end
end
local digest = b * 65536 + a
if observe then print("GROUP_DRAWING " .. flavor .. " " .. #drawing .. " " .. string.format("%.0f", digest)) end
-- Both positional and named owners now delegate to the same runtime painter.
-- Compared with the original G1 receipt: 84 aura levels keep the +403 band,
-- 12 repeated health/power SetValue calls are cached, and six bar colors pass
-- RGB with the default alpha of 1. Warm passes no longer rewrite the
-- creation-time status labels. Forever also binds its layer status handle.
-- Beta 3: six first-in-lane sample timers display the actual countdown
-- to the preview expiry. Drawing order, counts and other arguments are unchanged.
-- The responsive theme changed label colors and drag-handle placement. Warm
-- lane hosts keep the same native anchors and sizes across repeated paints.
local drawingPins = {
    Mainline = { 1747, 758577627 }, Vanilla = { 1783, 3216794074 }, TBC = { 1783, 3216794074 },
    Mists = { 1771, 1137824899 }, Forever = { 1783, 4091494944 },
}
if not observe then
    local pin = assert(drawingPins[flavor], "missing positional drawing receipt")
    assert(#drawing == pin[1] and digest == pin[2], "group drawing changed from positional owners")
end
for name, entry in pairs(captured) do assert(entry.calls == 1, name .. " interface was allocated per preview") end
