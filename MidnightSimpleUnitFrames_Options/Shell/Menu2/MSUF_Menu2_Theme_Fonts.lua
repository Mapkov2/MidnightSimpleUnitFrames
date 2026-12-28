local _, MSUF = ...
local M = MSUF.MSUF2
local T = M.Theme
local FILE = "Shell/Menu2/MSUF_Menu2_Theme_Fonts.lua"
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", FILE, MSUF.Util)
local SetFontChecked = MSUF.Require("MSUF_SetFontChecked", FILE)
local CoreFont = {
    ResolveSafe = MSUF.Require("MSUF_ResolveSafeFontPath", FILE),
    PathMatches = MSUF.Require("MSUF_FontPathEquals", FILE),
    KeyPath = MSUF.Require("MSUF_ResolveFontKeyPath", FILE),
}
local SharedUI, MenuSkin = MSUF.UI, MSUF.MenuSkin
local Tr = M.Tr

local NO_MENU_FONT = {}
local menuFontCache = {}
local styledFontCache, styledMenuFontKey = {}, nil
local verifiedFontPaths, templateDefaults = {}, {}
local fontPageEntryByParent = setmetatable({}, { __mode = "k" })
local settledMenuFontKey = nil
local function EffectiveMenuFontKey()
    local db = MSUF_DB
    local general = (db and db.general) or M.GetGeneralDB()
    if type(general) ~= "table" then return nil end
    if general.menuFontKey == "GLOBAL" then return general.fontKey end
    return general.menuFontKey
end
local function ResolveMenuFontPath(key, size, flags, role)
    -- No theme sets a heading font: the Classic Glass preset keeps the user's
    -- readable menu font, so headings follow menuFontKey like every role.
    if type(key) ~= "string" or key == "" then return nil end
    size = tonumber(size) or 14
    flags = flags or ""
    local cacheKey = key .. "|" .. tostring(size) .. "|" .. tostring(flags) .. "|" .. tostring(role or "")
    local cached = menuFontCache[cacheKey]
    if cached ~= nil then return cached ~= NO_MENU_FONT and cached or nil end
    local path = key
    if not (path:find("\\", 1, true) or path:find("/", 1, true)) then
        path = CoreFont.KeyPath(key, size, flags) or path
    end
    path = CoreFont.ResolveSafe(path, size, flags, key)
    -- Navigation and Suite setting text keep the card weight at their own size.
    local weightRole = (role == "navigation" or role == "settingCard" or T.editorType[role]) and "card" or role
    path = SharedUI.ResolveRoleFontPath(path, weightRole)
    if type(path) ~= "string" or path == "" then path = nil end
    menuFontCache[cacheKey] = path or NO_MENU_FONT
    return path
end
function T.ClearMenuFontCache()
    menuFontCache, styledFontCache, verifiedFontPaths, settledMenuFontKey = {}, {}, {}, nil
end
-- FontStrings share resolved styles, while each string still verifies native
-- readback. A caller changing SetFont directly is repaired on the next apply.
local function StyledFont(font, size, role)
    local key = EffectiveMenuFontKey()
    if key ~= styledMenuFontKey then
        styledFontCache, styledMenuFontKey = {}, key
    end
    local fonts = styledFontCache[font]
    if not fonts then
        fonts = {}
        styledFontCache[font] = fonts
    end
    local roles = fonts[role or false]
    if not roles then
        roles = {}
        fonts[role or false] = roles
    end
    local style = roles[size]
    if not style then
        local path = ResolveMenuFontPath(key, size, "", role) or font
        style = { font = path, key = tostring(path or "") .. "\030" .. tostring(size or "") .. "\030" }
        roles[size] = style
    end
    return style
end
local function FontPathMatches(expected, actual)
    if expected == actual then return true end
    return CoreFont.PathMatches(expected, actual) == true
end
local function FontApplicationMatches(expectedFont, expectedSize, expectedFlags, actualFont, actualSize, actualFlags)
    if not FontPathMatches(expectedFont, actualFont) then return false end
    if type(actualSize) == "number" and math.abs(actualSize - expectedSize) > 0.01 then return false end
    if tostring(actualFlags or "") ~= tostring(expectedFlags or "") then return false end
    -- Hidden FontStrings may have zero glyph width despite a ready font tuple.
    return true
end
local function TryApplyStyledFont(fs, font, size, flags)
    if type(font) ~= "string" or font == "" then return false end
    if not SetFontChecked(fs, font, size, flags) then return false end
    if verifiedFontPaths[font] and not fs._msuf2DropdownDefaultFont then
        return true, font, size, flags
    end
    local actualFont, actualSize, actualFlags = fs:GetFont()
    if (actualFont == font and actualSize == size and (actualFlags or "") == flags)
        or FontApplicationMatches(font, size, flags, actualFont, actualSize, actualFlags) then
        verifiedFontPaths[font] = true
        return true, actualFont, actualSize, actualFlags
    end
    return false
end
local function ApplyStyledFont(fs, force)
    if not (fs and fs.GetFont and fs.SetFont) then return false end
    local origFont = fs._msuf2OrigFont
    local font, size, flags
    if not origFont then
        font, size, flags = fs:GetFont()
        if font and size then
            fs._msuf2OrigFont, fs._msuf2OrigSize, fs._msuf2OrigFlags = font, size, flags
            origFont = font
        else
            return false
        end
    end
    local role = fs._msuf2FontRole
    local bump = tonumber(fs._msuf2FontBump) or T.fontBump or 0
    local nextSize = role and T.FontSize(role)
        or T.NormalizeFontSize((tonumber(fs._msuf2OrigSize) or tonumber(size) or T.FontSize("body")) + bump)
    -- Menu text sits on its own surface; inherited outlines blur small labels.
    local nextFlags = ""
    local style = StyledFont(origFont, nextSize, role)
    local nextFont, fontKey = style.font, style.key
    if not force and fs._msuf2AppliedFontKey == fontKey then
        if font == nil then font, size, flags = fs:GetFont() end
        if font == nextFont and size == nextSize and (flags == nil or flags == "") then
            return true
        end
        if FontApplicationMatches(nextFont, nextSize, nextFlags, font, size, flags) then
            return true
        end
    end
    local applied, appliedFont, appliedSize, appliedFlags = TryApplyStyledFont(fs, nextFont, nextSize, nextFlags)
    -- Cold font readback can lag the native request. Leave it uncached for the
    -- next layout/font refresh; never abort construction of the options window.
    if applied and fs._msuf2DropdownDefaultFont and appliedFont and appliedSize then
        fs._msuf2DropdownDefaultFont = { appliedFont, appliedSize, appliedFlags or "" }
    end
    fs._msuf2AppliedFontKey = applied and fontKey or nil
    return applied
end
local function RegisterPageFontString(fs, parent)
    if fs._msuf2FontCollectionEntry then return end
    parent = parent or (fs.GetParent and fs:GetParent())
    local entry = parent and fontPageEntryByParent[parent]
    if entry == nil then
        entry = parent and M.FindPageEntry(parent) or (not parent and M.FindPageEntry(fs))
        if parent and type(entry) == "table" then fontPageEntryByParent[parent] = entry end
    end
    if type(entry) ~= "table" then return end
    local fontStrings = entry.fontStrings
    if type(fontStrings) ~= "table" then
        fontStrings = {}
        entry.fontStrings = fontStrings
    end
    fontStrings[#fontStrings + 1] = fs
    fs._msuf2FontCollectionEntry = entry
end
--- Apply only the font selected under Misc > MSUF menu font. This deliberately
--- leaves text color and shadow ownership with the caller so stateful surfaces
--- such as preview-layer chips keep their existing active/off/disabled paint.
function T.ApplyMenuFont(fs, bump, role)
    if not fs then return fs end
    RegisterPageFontString(fs)
    if role ~= nil then fs._msuf2FontRole = role end
    if fs.GetFont and fs.SetFont then
        fs._msuf2FontBump = tonumber(bump) or T.fontBump or 0
        ApplyStyledFont(fs)
    end
    return fs
end
function T.StyleFontString(fs, color, bump, role, parent)
    if T.fontRoleColors and (color == nil or color == T.colors.text) then
        color = T.fontRoleColors[role or (fs and fs._msuf2FontRole)] or color
    end
    MenuSkin.TrackText(fs, color or T.colors.text)
    if not fs then return fs end
    RegisterPageFontString(fs, parent)
    if role ~= nil then fs._msuf2FontRole = role end
    local c = color or T.colors.text
    local cr, cg, cb, ca = c[1], c[2], c[3], c[4] or 1
    if fs.SetTextColor
        and (fs._msuf2TextColorR ~= cr
            or fs._msuf2TextColorG ~= cg
            or fs._msuf2TextColorB ~= cb
            or fs._msuf2TextColorA ~= ca)
    then
        fs._msuf2TextColorR, fs._msuf2TextColorG, fs._msuf2TextColorB, fs._msuf2TextColorA = cr, cg, cb, ca
        fs:SetTextColor(cr, cg, cb, ca)
    end
    if not fs._msuf2ShadowCleared then
        fs._msuf2ShadowCleared = true
        if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, 0) end
        if fs.SetShadowOffset then fs:SetShadowOffset(0, 0) end
    end
    if fs.GetFont and fs.SetFont then
        fs._msuf2FontBump = tonumber(bump) or T.fontBump or 0
        ApplyStyledFont(fs)
    end
    return fs
end
local RefreshMenuFonts
local function RefreshMenuFontRegionChunk(force, n, r1, r2, r3, r4, r5, r6, r7, r8, ...)
    if n <= 0 then return end
    if r1 and r1._msuf2OrigFont then ApplyStyledFont(r1, force) end
    if n == 1 then return end
    if r2 and r2._msuf2OrigFont then ApplyStyledFont(r2, force) end
    if n == 2 then return end
    if r3 and r3._msuf2OrigFont then ApplyStyledFont(r3, force) end
    if n == 3 then return end
    if r4 and r4._msuf2OrigFont then ApplyStyledFont(r4, force) end
    if n == 4 then return end
    if r5 and r5._msuf2OrigFont then ApplyStyledFont(r5, force) end
    if n == 5 then return end
    if r6 and r6._msuf2OrigFont then ApplyStyledFont(r6, force) end
    if n == 6 then return end
    if r7 and r7._msuf2OrigFont then ApplyStyledFont(r7, force) end
    if n == 7 then return end
    if r8 and r8._msuf2OrigFont then ApplyStyledFont(r8, force) end
    if n <= 8 then return end
    return RefreshMenuFontRegionChunk(force, n - 8, ...)
end
local function RefreshMenuFontRegions(force, ...)
    local n = select("#", ...)
    if n > 0 then RefreshMenuFontRegionChunk(force, n, ...) end
end
local function RefreshMenuFontChildChunk(seen, force, n, c1, c2, c3, c4, c5, c6, c7, c8, ...)
    if n <= 0 then return end
    if c1 then RefreshMenuFonts(c1, seen, force) end
    if n == 1 then return end
    if c2 then RefreshMenuFonts(c2, seen, force) end
    if n == 2 then return end
    if c3 then RefreshMenuFonts(c3, seen, force) end
    if n == 3 then return end
    if c4 then RefreshMenuFonts(c4, seen, force) end
    if n == 4 then return end
    if c5 then RefreshMenuFonts(c5, seen, force) end
    if n == 5 then return end
    if c6 then RefreshMenuFonts(c6, seen, force) end
    if n == 6 then return end
    if c7 then RefreshMenuFonts(c7, seen, force) end
    if n == 7 then return end
    if c8 then RefreshMenuFonts(c8, seen, force) end
    if n <= 8 then return end
    return RefreshMenuFontChildChunk(seen, force, n - 8, ...)
end
local function RefreshMenuFontChildren(seen, force, ...)
    local n = select("#", ...)
    if n > 0 then RefreshMenuFontChildChunk(seen, force, n, ...) end
end
RefreshMenuFonts = function(root, seen, force)
    if not root or seen[root] then return end
    seen[root] = true
    -- A linked font can change on each look click. Catch hidden pages up just before activation.
    if root._msuf2PageWrapper then
        if seen.deferHidden and not root:IsShown() then
            root._msuf2PendingMenuFont = true
            return
        end
        root._msuf2PendingMenuFont = nil
    end
    if root._msuf2OrigFont then ApplyStyledFont(root, force) end
    if root.GetRegions then RefreshMenuFontRegions(force, root:GetRegions()) end
    if root.GetChildren then RefreshMenuFontChildren(seen, force, root:GetChildren()) end
end
-- Menu popups stand on UIParent, outside the window's own frames.
local menuPopups = {}
function T.TrackMenuPopup(popup) menuPopups[#menuPopups + 1] = popup end
local function RefreshPendingPopup(popup)
    if not popup._msuf2PendingMenuFont then return end
    popup._msuf2PendingMenuFont = nil
    T.RefreshMenuFonts(popup, false, true)
end
function T.RefreshMenuFonts(root, force, preserveCache)
    if preserveCache ~= true then T.ClearMenuFontCache() end
    local seen = {}
    if root then
        RefreshMenuFonts(root, seen, force == true)
        return
    end
    seen.deferHidden = not force and M.GetGeneralDB().menuFontKey == "GLOBAL"
    RefreshMenuFonts(M.frame, seen, force == true)
    RefreshMenuFonts(M.minimizedBar, seen, force == true)
    for _, popup in ipairs(menuPopups) do
        local pending = seen.deferHidden and not popup:IsShown()
        popup._msuf2PendingMenuFont = pending or nil
        if not pending then
            RefreshMenuFonts(popup, seen, force == true)
        elseif not popup._msuf2MenuFontHooked then
            popup._msuf2MenuFontHooked = true
            popup:HookScript("OnShow", RefreshPendingPopup)
        end
    end
    if T.RefreshTabLayouts then T.RefreshTabLayouts() end
end
function T.RefreshMenuFontStrings(fontStrings, force, preserveCache)
    if preserveCache ~= true then T.ClearMenuFontCache() end
    if type(fontStrings) ~= "table" then return false end
    for i = 1, #fontStrings do
        local fs = fontStrings[i]
        if fs and fs._msuf2OrigFont then ApplyStyledFont(fs, force == true) end
    end
    return true
end
-- Warm custom menu font glyph metrics once per active font key on the first
-- visible page settle; later pages only retry FontStrings whose cold readback
-- stayed uncached during hidden construction.
function T.SettlePageFonts(entry)
    if type(entry) ~= "table" then return false end
    local activeKey = EffectiveMenuFontKey() or false
    local forceAll = settledMenuFontKey ~= activeKey
    local fontStrings = entry.fontStrings
    if type(fontStrings) == "table" then
        for i = 1, #fontStrings do
            local fs = fontStrings[i]
            if fs and fs._msuf2OrigFont and (forceAll or fs._msuf2AppliedFontKey == nil) then
                ApplyStyledFont(fs, true)
            end
        end
    elseif entry.wrapper then
        T.RefreshMenuFonts(entry.wrapper, forceAll, true)
    end
    local layouts = entry._msuf2FontLayouts
    if layouts then
        for i = 1, #layouts do layouts[i]:_msuf2TabLayoutRefresh() end
    end
    settledMenuFontKey = activeKey
    return true
end
local function FontSetText(self, value) return self._msuf2RawSetText(self, Tr(value or "")) end
-- Text that is translated already (composed, formatted or a locale name) goes
-- through the raw setter: a second lookup would log it as a missing key.
function T.SetTranslatedText(fs, text)
    local raw = fs._msuf2RawSetText
    if raw then return raw(fs, text) end
    return fs:SetText(text)
end
function T.Font(parent, template, text, color, role)
    template = template or "GameFontHighlight"
    local fs = PixelLayoutLeaf(parent:CreateFontString(nil, "OVERLAY", template))
    local def = templateDefaults[template]
    if def then
        fs._msuf2OrigFont, fs._msuf2OrigSize, fs._msuf2OrigFlags = def[1], def[2], def[3]
    elseif fs.GetFont then
        local f, s, fl = fs:GetFont()
        if f and s then
            templateDefaults[template] = { f, s, fl }
            fs._msuf2OrigFont, fs._msuf2OrigSize, fs._msuf2OrigFlags = f, s, fl
        end
    end
    fs._msuf2FontRole = role
    fs._msuf2RawSetText = fs.SetText
    fs.SetText = FontSetText
    T.StyleFontString(fs, color or T.colors.text, 1, role, parent)
    if text and text ~= "" then fs:SetText(text) end
    return fs
end

