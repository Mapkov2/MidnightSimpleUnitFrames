-- menu_named_page_interfaces.lua <root> <client> [ownedBaseline] [--observe]
-- The unit section factories (Layout, Castbar, Portrait, Power) went with the 7.0 unit pages; the group preview factories stay.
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
}
local domains = {
    Frame = { "Runtime", "Scene", "Layout", "Layers" },
    Spells = { "Runtime", "Layout", "Layers", "Scene" },
}
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "uf_player", beforeCore = function(world)
    local load = world.LoadFile
    function world:LoadFile(path, addon, ns)
        if path:match("MSUF_Menu2_GroupPreview_Render.lua$") then
            for _, name in ipairs({ "Frame", "Spells" }) do
                local factories = world.core.MSUF2.GroupRenderFactories
                local factory = factories[name]
                factories[name] = function(...)
                    local prior = captured[name]
                    captured[name] = { factory = factory, args = { ... }, calls = (prior and prior.calls or 0) + 1 }
                    return factory(...)
                end
            end
        end
        return load(self, path, addon, ns)
    end
end }, arg[3])
local count = 0
for _, name in ipairs({ "Frame", "Spells" }) do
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
local M = mw.M
print("PASS named page interfaces " .. flavor .. ": " .. count .. " required fields; one binding per group render owner")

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
    local mock = box._msufGFScene.mock
    assert(mock._cell, "group preview did not compose an engine cell")
    if scope == "party" then
        assert(box._handles.hpTextCenter:IsShown() and not box._handles.hpText:IsShown(),
            "a single health value must keep its own hit target")
    end
    -- A tall FontString must not steal clicks from a neighbour above or below the actual name.
    local fs, handle = mock._nameFS, box._handles.nameText
    local ratio = fs:GetEffectiveScale() / mock:GetEffectiveScale()
    local height = math.min(fs:GetHeight(), fs:GetStringHeight()) * ratio
    assert(handle:IsShown() and math.abs(handle:GetHeight() - math.max(18, height + 6)) < 0.001,
        scope .. " name hit area does not fit its text")
    local _, parent, anchor, _, y = handle:GetPoint(1)
    local center = (fs:GetBottom() + fs:GetTop()) * 0.5 * ratio - mock:GetBottom()
    assert(parent == mock and anchor == "BOTTOMLEFT" and math.abs(y + handle:GetHeight() / 2 - center) < 0.001,
        scope .. " name hit area moved off its text")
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
-- Compared with the 8.0 positional receipt, the closed layer rail skips its
-- paint, unchanged levels and status visibility are cached and full-opacity
-- handles skip a redundant fade. The selection bar owns Reset visibility.
-- Cell:Show now prepares the sample before its first paint, skipping the
-- duplicate RefreshData pass. Classic also paints the native spell sample,
-- including the configured icon shape on TBC and Mists. The selection bar caches its
-- label tint, saving one SetTextColor per refresh and animation in each scope.
-- Still auras use the animation's starting values. The same 16 SetText calls change on each client:
-- eight timers from 8 to 1m, four from 8 to 15 and four stacks from 2 to 1. No drawing calls moved.
-- Numeric class colors replace placeholder objects in four SetStatusBarColor
-- calls. The other arguments, call count and order match the previous trace.
-- The scene skips 20 full-opacity writes and name caching skips four white tints.
-- Four health fills now pass alpha explicitly. Outside Forever the modern palette
-- changes six texture tints and eight label tints. Call order is otherwise unchanged.
-- TBC and Mists: a spell effect starts on the live level of its Layer (110), not on a fixed one above the texts (414), and the
-- sample puts it back above its own frame (513) after every refresh, not only the first: one more SetFrameLevel per scope.
local drawingPins = {
    Mainline = { 1014, 3320660002 }, Vanilla = { 1092, 322242471 }, TBC = { 1122, 278915092 },
    Mists = { 1114, 802982332 }, Forever = { 1038, 1323741033 },
}
if not observe then
    local pin = assert(drawingPins[flavor], "missing positional drawing receipt")
    assert(#drawing == pin[1] and digest == pin[2], "group drawing changed from positional owners")
end
for name, entry in pairs(captured) do assert(entry.calls == 1, name .. " interface was allocated per preview") end
