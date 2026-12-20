-- Color buttons (W.Color), the color picker's saved/recent store and the hex
-- parser. A click opens the context color picker (MSUF_Menu2_ContextColorPicker.lua).
-- Loads right after MSUF_Menu2_Widgets.lua and reads the row cursor and search
-- helpers it publishes.
local _, MSUF = ...
local M = MSUF.MSUF2
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", "Shell/Menu2/MSUF_Menu2_ColorPicker.lua", MSUF.Util)
local W = M.Widgets
local T = M.Theme
local NextRow = W.NextRow
local RegisterSearchObject = W.RegisterSearchObject
local SetSearchText = W._Shared.SetSearchText
function W.BeginNativeColorInteraction()
    local auras = MSUF.MSUF_Auras3
    if auras and auras.BeginNativeColorInteraction then return auras.BeginNativeColorInteraction() end
end
function W.EndNativeColorInteraction(ticket)
    local auras = MSUF.MSUF_Auras3
    if auras and auras.EndNativeColorInteraction then return auras.EndNativeColorInteraction(ticket) end
end
local function ColorSetRGB(self, r, g, b)
    self._msuf2R = tonumber(r) or 1
    self._msuf2G = tonumber(g) or 1
    self._msuf2B = tonumber(b) or 1
    if self._msuf2Swatch.SetColorTexture then
        self._msuf2Swatch:SetColorTexture(self._msuf2R, self._msuf2G, self._msuf2B, 1)
    else
        self._msuf2Swatch:SetVertexColor(self._msuf2R, self._msuf2G, self._msuf2B, 1)
    end
    local mirrors = self._msuf2ColorMirrors
    for i = 1, #(mirrors or {}) do mirrors[i](self._msuf2R, self._msuf2G, self._msuf2B) end
end
local function ColorGetRGB(self) return self._msuf2R or 1, self._msuf2G or 1, self._msuf2B or 1 end
local function ColorSetOnColorChanged(self, fn) self._msuf2OnColorChanged = fn end
local function HexColor(value)
    local hex = tostring(value or ""):match("^%s*#?(%x%x%x%x%x%x)%s*$")
    if not hex then return nil end
    return (tonumber(hex:sub(1, 2), 16) or 255) / 255,
           (tonumber(hex:sub(3, 4), 16) or 255) / 255,
           (tonumber(hex:sub(5, 6), 16) or 255) / 255
end
function W.ColorPickerStore(create)
    local db = MSUF_DB or (create and M.EnsureDB())
    if type(db) ~= "table" then return end
    local store = db.menu2ColorPicker
    if type(store) ~= "table" then
        if not create then return end
        store = {}
        db.menu2ColorPicker = store
    end
    if create then
        if type(store.saved) ~= "table" then store.saved = {} end
        if type(store.recent) ~= "table" then store.recent = {} end
    end
    return store
end
local function ColorButtonOnClick(self)
    W.PlayMenuClickSound()
    W.OpenColorContextPicker(
        self._msuf2ColorContextTitle or self._msuf2ColorLabel,
        self._msuf2ColorContextOwners or { self },
        self._msuf2ColorContextNote,
        self
    )
end

-- A color button opens the context color picker.
function W.Color(section, label)
    local x, y = NextRow(section, 32)
    local title = T.Font(section, "GameFontHighlightSmall", label or "", T.colors.text, "control")
    SetSearchText(title, label)
    title:SetPoint("TOPLEFT", x, y)
    title:SetWidth(230)
    local btn = PixelLayoutLeaf(CreateFrame("Button", nil, section))
    btn._msuf2Title = title
    btn._msuf2ColorLabel = label
    btn._msuf2ControlKind = "color"
    RegisterSearchObject(btn, label, "color", { anchor = title })
    btn:SetPoint("TOPLEFT", x + 250, y + 1)
    btn:SetSize(44, T.controlHeights.swatch)
    btn._msuf2Swatch, btn._msuf2Edge = T.CreateSuperellipseLayers(btn, "_msuf2Color", 1, "ARTWORK", "ARTWORK")
    btn._msuf2Edge:SetVertexColor(T.colors.borderSoft[1], T.colors.borderSoft[2], T.colors.borderSoft[3], 0.75)
    btn.SetRGB = ColorSetRGB
    btn.GetRGB = ColorGetRGB
    btn.SetOnColorChanged = ColorSetOnColorChanged
    btn:SetRGB(1, 1, 1)
    btn:SetScript("OnClick", ColorButtonOnClick)
    return btn
end

W.ParseHexColor = HexColor
