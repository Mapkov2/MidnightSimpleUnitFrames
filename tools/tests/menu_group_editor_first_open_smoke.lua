-- The first group editor open runs no installed-addon scan for status icon packs: the icon style row of the Role, Leader and
-- Assist parts is decided from the built-in styles, and the preview's built-in icons never ask for a pack. The decision equals
-- the full pack list's answer for every status indicator and group scope, with 0, 1 and 3 registered packs (one of them named
-- like a built-in style), under the client's own support test and under one that supports a single built-in style. The scan
-- runs first when a style dropdown asks for the list, and that list is the full list as before.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local calls = 0
local mw = World.Open(root, client, {
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.IsAltKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
    end,
    beforeOptions = function(world)
        -- Every pack lookup goes through this table field; the first call walks the installed addons.
        local GF = world.core.GF
        local refresh = GF.RefreshExternalStatusIconPacks
        GF.RefreshExternalStatusIconPacks = function(force)
            calls = calls + 1
            return refresh(force)
        end
    end,
})
local M, GF = mw.M, mw.core.GF
local Icons = M.GroupIndicatorsParts.StatusIcons
local SPECS = M.GroupSpecs.GF_STATUS_ICON_SPECS

local function SizeEditor(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui.listScroll:SetSize(220, 470)
    ui:Layout()
end

-- The open and the first paint (the queued preview refresh included) of every group scope.
local ui = assert(M.GroupEditor.Open("party"), "the group editor did not open")
local scopes = {}
for _, tab in ipairs(ui.mod.adapter.ScopeTabs()) do scopes[#scopes + 1] = tab.value end
for _, scope in ipairs(scopes) do
    ui = assert(M.GroupEditor.Open(scope), "the group editor did not open on " .. scope)
    SizeEditor(ui)
    mw:RunTimers()
    assert(ui.scope == scope, "the group editor did not show " .. scope)
    assert(calls == 0, client .. " " .. scope .. ": the open or first paint of the group editor asked for the status icon packs")
end
local styleRows = 0
for _, part in ipairs(ui.mod.adapter.Parts("party")) do
    for _, setting in ipairs(part.settings) do
        if setting.status and setting.savedKey == "gf_party." .. tostring(setting.status.iconStyle) then styleRows = styleRows + 1 end
    end
end
assert(styleRows == 3, client .. ": the party editor lists " .. styleRows .. " icon style rows, not Role, Leader and Assist")
local roleIcon
for _, spec in ipairs(SPECS) do
    if spec.value == "roleIcon" then roleIcon = spec end
end

-- The scan runs first when the style dropdown of the Role icon part reads its list.
ui = M.GroupEditor.Open("party")
ui:SelectPart(roleIcon.text, true, nil, "all")
World.OpenSections(ui)
mw:RunTimers()
assert(calls > 0, client .. ": the Role icon style dropdown did not read the pack list")

-- The answer and the list as the full pack list gives them.
local function Listed(spec)
    local items = GF.GetIconStyleItems(false, true)
    local entries = Icons.PreviewEntries(spec)
    if type(entries) ~= "table" then return items end
    local out = {}
    for _, item in ipairs(items) do
        for _, entry in ipairs(entries) do
            if GF.StatusIconPackSupports(item.value, entry[1], entry[2], false) then
                out[#out + 1] = item
                break
            end
        end
    end
    if #out == 0 then out[1] = { value = "BLIZZARD", text = "Blizzard (Default)" } end
    return out
end
local function Compare(label)
    for _, spec in ipairs(SPECS) do
        for _, scope in ipairs(scopes) do
            local expected = (spec.iconStyle and Icons.IsRoleSpec(spec) and #Listed(spec) > 1) and true or false
            local answer = M.GroupPage.StatusIconStyleAvailable(spec, scope)
            assert(answer == expected, string.format("%s %s %s %s: the icon style row decision is %s, the full list says %s",
                client, label, spec.value, scope, tostring(answer), tostring(expected)))
        end
        M.editorGroupStatus = spec
        local shown, listed = Icons.IconPackValues(), Listed(spec)
        M.editorGroupStatus = nil
        assert(#shown == #listed, client .. " " .. label .. " " .. spec.value .. ": the style list changed length")
        for i = 1, #listed do
            assert(shown[i].value == listed[i].value and shown[i].text == listed[i].text,
                client .. " " .. label .. " " .. spec.value .. ": the style list changed at " .. i)
        end
    end
end
-- A support test that knows one built-in style and every registered pack.
local nativeSupports = GF.StatusIconPackSupports
local function OneBuiltin(style)
    local base = GF.SplitIconStyle(style)
    return base == "BLIZZARD" or tostring(base):find("^REGISTERED:") ~= nil
end
local function CompareBoth(packs)
    Compare(packs .. " packs")
    GF.StatusIconPackSupports = OneBuiltin
    Compare(packs .. " packs, one built-in style")
    GF.StatusIconPackSupports = nativeSupports
end

CompareBoth(0)
GF.StatusIconPackSupports = OneBuiltin
assert(M.GroupPage.StatusIconStyleAvailable(roleIcon, "party") == false, client .. ": one supported style offers a style row")
GF.StatusIconPackSupports = nativeSupports
assert(GF.RegisterStatusIconPack("m6g_classic", "Classic", "Interface\\AddOns\\M6GClassic\\Icons"), "the pack did not register")
CompareBoth(1)
GF.StatusIconPackSupports = OneBuiltin
assert(M.GroupPage.StatusIconStyleAvailable(roleIcon, "party") == false, client .. ": a pack named like a built-in style offers a style row")
GF.StatusIconPackSupports = nativeSupports
assert(GF.RegisterStatusIconPack("m6g_two", "M6G Two", "Interface\\AddOns\\M6GTwo\\Icons"), "the pack did not register")
assert(GF.RegisterStatusIconPack("m6g_three", "M6G Three", "Interface\\AddOns\\M6GThree\\Icons"), "the pack did not register")
CompareBoth(3)
GF.StatusIconPackSupports = OneBuiltin
assert(M.GroupPage.StatusIconStyleAvailable(roleIcon, "party") == true, client .. ": two packs leave no style row")
GF.StatusIconPackSupports = nativeSupports
print(string.format("PASS group editor first open without the status icon pack scan (%d scopes, %d indicators, 0/1/3 packs): %s",
    #scopes, #SPECS, client))
