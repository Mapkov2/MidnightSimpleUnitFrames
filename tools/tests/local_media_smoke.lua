-- Exercise the shipped load graph, actual LibSharedMedia and Options models.
local root, client = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local addon, key = "MSUF_LocalMedia", "MSUF Local - Dawn"
local base = "Interface\\AddOns\\" .. addon .. "\\"
local fields = {
    ["X-MSUF-Media"] = "1",
    ["X-MSUF-Count"] = "4",
    ["X-MSUF-1"] = "texture:0:Dawn",
    ["X-MSUF-2"] = "border:0:Brass",
    ["X-MSUF-3"] = "ttf:128:Oak",
    ["X-MSUF-4"] = "otf:130:Beech Bold",
}
local reads = 0
local mw = MenuWorld.Open(root, client, { open = false, locale = "deDE", clientScriptBindings = true, nativeButtonLifecycle = true,
    tocMetadata = true, beforeCore = function(world)
    MenuWorld.InstallNativeUnitInputs(world)
    world.env.GetCurrentKeyBoardFocus = function() return nil end
    local api = world.env.C_AddOns
    local loaded, metadata = api.IsAddOnLoaded, api.GetAddOnMetadata
    api.IsAddOnLoaded = function(name)
        if name == addon then return true, true end
        return loaded(name)
    end
    api.GetAddOnMetadata = function(name, field)
        if name ~= addon then return metadata(name, field) end
        reads = reads + 1
        return fields[field]
    end
end })
local ns, M = mw.core, mw.M
assert(ns.FinalizeLocale() == "deDE")
assert(mw:OpenNativePage("home"))
mw:RunTimers()
local lsm = ns.LSM
local texture, font = base .. "texture-Dawn.tga", base .. "ttf-Oak.ttf"
local function Find(items, value)
    for _, item in ipairs(items) do if item.value == value then return item end end
    error("choice missing: " .. value)
end
assert(lsm:HashTable("statusbar")[key] == texture, "local texture missing at startup")
assert(lsm:HashTable("background")[key] == texture)
assert(not lsm:HashTable("border")[key], "an ordinary image is not an edge strip")
assert(ns.BorderStyles.Resolve("LSM:MSUF Local - Brass") == base .. "border-Brass.tga")
assert(Find(ns.BorderStyles.FrameList(), key).texturePreview == texture)
assert(Find(M.StatusBarTextureItems("Same as bar texture"), key).texture == texture)
assert(ns.Media.GetBarTexture({ barTexture = key }) == texture)
assert(ns.Media.GetBarBackgroundTexture({ barBackgroundTexture = key }) == texture)
assert(ns.Media.ResolveStatusbarTextureKey("MSUF Local - Missing") == "Interface\\TargetingFrame\\UI-StatusBar")
assert(ns.Media.ResolveStatusbarTextureKey("Flat") == "Interface\\Buttons\\WHITE8x8")
assert(ns.Fonts.ResolveKeyPath("MSUF Local - Oak") == font)
assert(ns.Fonts.ResolveKeyPath("MSUF Local - Beech Bold") == base .. "otf-Beech Bold.otf")
assert(not ns.Fonts.ResolveKeyPath(base .. "ttf-Missing.ttf"))
assert(Find(M.GlobalPage.FontValues(false), font).fontPath == font)
assert(Find(M.GlobalPage.MenuFontValues(), font).text == "MSUF Local - Oak")
local db, bars, fonts = M.EnsureDB(), M.GlobalBarsParts, M.GlobalPage
local oldBar, oldFont = bars.BarTextureForScope(), fonts.FontKeyGet()
assert(bars.SetBarTextureForScope(key))
assert(db.general.barTexture == key and ns.Media.GetBarTexture() == texture)
assert(not bars.SetBarTextureForScope(key))
fonts.FontKeySet(font)
assert(db.general.fontKey == font and fonts.FontKeyGet() == font)
assert(bars.SetBarTextureForScope(oldBar))
fonts.FontKeySet(oldFont)
assert(fonts.FontKeyGet() == oldFont and bars.BarTextureForScope() == oldBar)
local ui = assert(M.EditorPilot.Open("all frames"))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui.listScroll:SetHeight(2000)
ui:Layout()
mw:RunTimers()
local tooltip = mw.env.GameTooltip
local owner, text
function tooltip:SetOwner(field) owner = field end
function tooltip:GetOwner() return owner end
function tooltip:IsOwned(field) return owner == field end
function tooltip:AddLine(body) text = text or body end
local function CheckHelp(field)
    MenuWorld.FireVisibilityScripts(field)
    assert(field:IsShown())
    text = nil
    MenuWorld.FireScript(field, "OnEnter")
    assert(owner == field and tooltip:IsShown() and text == M.Tr(field._msuf2TTBody))
    field:Hide()
    assert(not tooltip:IsShown(), "hidden media control kept its tooltip")
    field:Show()
    tooltip:SetOwner(ui)
    tooltip:Show()
    field:Hide()
    assert(tooltip:IsShown() and owner == ui, "closed another control's tooltip")
    tooltip:Hide()
    field:Show()
end
local function Pick(step, id, value)
    assert(M.UnitEditorHomes.Open(ui, step))
    mw:RunTimers()
    ui:Paint()
    mw:RunTimers()
    local field = assert(ui.unitEditorWidgets[id], id)
    local tip = field._msuf2TTBody
    assert(type(tip) == "string" and tip:find("local_media.py", 1, true), "missing local import help: " .. id)
    assert(M.Tr(tip):find("eigene", 1, true), "early Options lost translated help: " .. id)
    CheckHelp(field)
    field:Click("LeftButton")
    assert(M.Widgets.IsDropdownOpen(field), "not open: " .. id)
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Owner == field and row._msuf2Value == value and row:IsShown() then
            row:Click("LeftButton")
            mw:RunTimers()
            assert(not M.Widgets.IsDropdownOpen())
            return
        end
    end
    error("missing " .. value .. " in " .. id)
end
Pick("Texture", "menu2.opt.bars.global.textures.foreground", key)
assert(db.general.barTexture == key and ns.Media.GetBarTexture() == texture)
Pick("Texture", "menu2.opt.bars.global.textures.background", key)
assert(db.general.barBackgroundTexture == key and ns.Media.GetBarBackgroundTexture() == texture)
Pick("Font", "menu2.opt.fonts.global.font.family", font)
assert(db.general.fontKey == font)
assert(M.Undo())
mw:RunTimers()
assert(fonts.FontKeyGet() == oldFont, "undo failed to restore previous font")
local function OpenList(field)
    field:Click("LeftButton")
    assert(M.Widgets.IsDropdownOpen(field))
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame:GetName() == "MSUF2NativeDropdownList" then return frame, assert(frame._msuf2SearchBox) end
    end
    error("no menu")
end
local function Type(box, value)
    box:SetText(value)
    MenuWorld.FireScript(box, "OnTextChanged")
end
local function Enter(box) MenuWorld.FireScript(box, "OnEnterPressed") end
local path = [[Interface\AddOns\My Art\Blue Sea.tga]]
local function CheckPath(id, setting, resolve)
    assert(M.UnitEditorHomes.Open(ui, "Texture"))
    ui:Paint()
    mw:RunTimers()
    local field = assert(ui.unitEditorWidgets["menu2.opt.bars.global.textures." .. id])
    local popup, box = OpenList(field)
    local edit = assert(box._msuf2PathButton, "texture path button missing")
    assert(box:IsShown() and edit:IsShown())
    assert(edit._msuf2Label:GetText() == "Pfad", "path button not localized")
    CheckHelp(edit)
    edit:Click("LeftButton")
    for _, invalid in ipairs({"Blizzard", [[C:\Users\Private\Me.tga]], [[Interface\AddOns\..\Me.tga]], [[Interface\Art\x.lua]],
        [[Interface\Art\|TIcon|t.blp]], [[Interface\Art\]] .. string.rep("a", 255) .. ".tga" }) do
        Type(box, invalid)
        Enter(box)
        assert(M.Widgets.IsDropdownOpen(field) and db.general[setting] == key, "invalid path committed")
    end
    Type(box, [["E:\World of Warcraft\_retail_\Interface/AddOns/My Art/Blue Sea.tga"]])
    assert(popup._msuf2RowCount == 1 and db.general[setting] == key)
    MenuWorld.FireScript(box, "OnEscapePressed")
    assert(not M.Widgets.IsDropdownOpen() and db.general[setting] == key)
    popup, box = OpenList(field)
    Type(box, [[Interface/AddOns/My Art/Blue Sea.tga]])
    Enter(box)
    mw:RunTimers()
    assert(db.general[setting] == path and resolve() == path, id .. " custom path")
    assert(not M.Widgets.IsDropdownOpen())
    popup, box = OpenList(field)
    edit:Click("LeftButton")
    assert(box:GetText() == path, "reopen current path")
    Type(box, "")
    assert(popup._msuf2RowCount > 1)
    MenuWorld.FireScript(box, "OnEscapePressed")
    assert(M.Undo())
    mw:RunTimers()
    assert(db.general[setting] == key and resolve() == texture, "undo path")
end
CheckPath("foreground", "barTexture", ns.Media.GetBarTexture)
CheckPath("background", "barBackgroundTexture", ns.Media.GetBarBackgroundTexture)
assert(ns.BorderStyles.Resolve(path) == path and ns.BorderStyles.Normalize(path) == path)
local mode, _, raw = ns.BorderStyles.ResolveFrame("BORDER:" .. path)
assert(mode == ns.BorderStyles.FRAME_BORDER and raw == path)
local anchor = ui.unitEditorWidgets["menu2.opt.bars.global.textures.foreground"]
local picked
local _, sharedBox = OpenList(anchor)
MenuWorld.FireScript(sharedBox, "OnEscapePressed")
local function PickPath(list, value, input)
    local box = sharedBox
    assert(M.Widgets.OpenDropdown(anchor, list, value, function(choice) picked = choice end))
    box._msuf2PathButton:Click("LeftButton")
    if input then Type(box, input) else Type(box, box:GetText()) end
    Enter(box)
    assert(not M.Widgets.IsDropdownOpen() and picked, "path not accepted")
    local result = picked
    picked = nil
    return result
end
assert(PickPath(ns.BorderStyles.FrameList(), "BORDER:" .. path) == "BORDER:" .. path, "reopen changed renderer")
assert(PickPath(ns.BorderStyles.FrameList(), "", [[My Art\Blue Sea.tga]]) == path)
assert(PickPath(ns.BorderStyles.List(), "", [[AddOns\My Art\Blue Sea.tga]]) == path)
assert(PickPath(M.UnitPage.StatusIconAssetValues({ { "leader" } }), "", path) == path)
assert(PickPath(M.UnitPage.StatusIconAssetValues(nil), "", path) == path)
local kind, absorb = M.GroupBarsParts.AbsorbChoices(false)
assert(kind == "dropdown" and PickPath(absorb, "value", path) == path and M.GroupBarsParts.AbsorbValue(path) == path)
assert(M.Widgets.OpenDropdown(anchor, absorb, "value", function(choice) picked = choice end))
Type(sharedBox, [[Interface\AddOns\Art\100%.tga]])
Enter(sharedBox)
assert(not picked and M.Widgets.IsDropdownOpen(anchor), "unsafe text icon path")
MenuWorld.FireScript(sharedBox, "OnEscapePressed")
assert(M.UnitEditorHomes.Open(ui, "Font"))
ui:Paint()
mw:RunTimers()
local _, fontBox = OpenList(assert(ui.unitEditorWidgets["menu2.opt.fonts.global.font.family"]))
assert(not fontBox._msuf2PathButton:IsShown(), "path action leaked into fonts")
MenuWorld.FireScript(fontBox, "OnEscapePressed")
for _, prefix in ipairs({ "texLayer", "texLayer2", "texLayer3" }) do
    local conf = { [prefix .. "SourceMode"] = "SHAREDMEDIA", [prefix .. "Texture"] = key, [prefix .. "CustomTexturePath"] = "old" }
    assert(ns.TextureLayer.ResolveLayerTexture(conf, prefix) == texture)
end
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local manual = Rows.Show(mw, "player", "player.texLayerCustomTexturePath")
CheckHelp(manual)
local before = reads
for i = 1, 200 do
    assert(ns.Media.ResolveStatusbarTextureKey(key) == texture)
    assert(ns.Fonts.ResolveKeyPath(font) == font)
end
assert(reads == before and reads == 7, "manifest must be read only once at startup")
print("Local media " .. client .. " OK")
