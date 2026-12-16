-- The Player's health color tiles after a trip through the shared health colors (All frames) and back: a pick, its Undo
-- and the next pick change the Player's frame only and never ask for a reload (ReloadUI, C_UI.Reload or a reload prompt).
--   lua tools/tests/menu_shared_colors_undo_reload_smoke.lua <repo root> <Mainline|Forever|...>
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local client = arg[2] or "Mainline"
-- A logged-in client with its unit frames (a frame off in the profile is detached at login), then the menu.
local corpus = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local clientWorld = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local fixture = client == "Forever" and "sv_forever_beta_rev17" or "sv_retail_rev16_17"
local character = client == "Forever" and "Char01-Realm01" or "Char16-Realm03"
local world = corpus.NewWorld(root, client, character)
corpus.Login(world, corpus.LoadSavedVariablesFixture(root, "tools/fixtures/profiles/sv/" .. fixture .. ".lua"))
local paths = clientWorld.Graph(root, clientWorld.OptionsTOC(world.client.tocSuffix or client), "enUS",
    world.client.isForever and "camelot" or nil)
world:LoadGraph("MidnightSimpleUnitFrames_Options", paths, world.options)
local w = World.Open(root, client, { world = world, clientScriptBindings = true, nativeButtonLifecycle = true })
local M, env = w.M, w.env
local db = env.MSUF_DB
local function Check(ok, message) if not ok then error(client .. ": " .. message, 2) end return ok end
-- Every way to a reload: the client calls and a reload prompt (a click on its button reloads).
local asked = {}
local function Asked(what) return function() asked[#asked + 1] = what end end
env.ReloadUI = Asked("ReloadUI")
env.C_UI = env.C_UI or {}
env.C_UI.Reload = Asked("C_UI.Reload")
local UI = env.MSUF.UI
local showPrompt = UI.ShowPrompt
UI.ShowPrompt = function(key, spec, ...)
    if type(spec) == "table" and spec.reload then asked[#asked + 1] = "prompt " .. tostring(key) end
    return showPrompt(key, spec, ...)
end
-- The world's ColorSelect gets just the native texture slots, so the real picker the action opens can run
-- (as in menu_editor_scope_palette_cases.lua).
local create = env.CreateFrame
env.CreateFrame = function(kind, ...)
    local frame = create(kind, ...)
    if kind == "ColorSelect" then
        local function Thumb(self, path)
            local region = self:CreateTexture()
            region:SetTexture(path)
            return region
        end
        function frame:SetColorWheelTexture(texture) self.wheelTexture = texture end
        function frame:SetColorValueTexture(texture) self.valueTexture = texture end
        function frame:SetColorWheelThumbTexture(path) self.wheelThumb = Thumb(self, path) end
        function frame:SetColorValueThumbTexture(path) self.valueThumb = Thumb(self, path) end
        function frame:GetColorWheelThumbTexture() return self.wheelThumb end
        function frame:GetColorValueThumbTexture() return self.valueThumb end
        function frame:SetColorRGB(r, g, b) self.r, self.g, self.b = r, g, b end
    end
    return frame
end
local open, pickerOpened = M.Widgets.OpenColorContextPicker, false
M.Widgets.OpenColorContextPicker = function(...)
    pickerOpened = true
    return open(...)
end
local function Fit(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    w:RunTimers()
    return ui
end
local function HealthHome(ui)
    Check(ui:SelectPart("Health", true, nil, "basics"), "no Player health part")
    w:RunTimers()
    return ui
end
local function ActionButton(ui, label)
    local strips = { { box = { buttons = ui.actionButtons or {} } } }
    for key, strip in pairs(ui.homes and ui.currentRows.widgets or {}) do
        if type(key) == "string" and key:find("^actions:") then strips[#strips + 1] = strip end
    end
    for _, strip in ipairs(strips) do
        for _, button in ipairs(strip.box.buttons) do
            if button:IsVisible() and button.action.label == label then return button end
        end
    end
end
-- A home links to Shared health colors under the Health bar's Color section (its route row): they write All frames, so a frame's
-- dots never open them. Its click is the trip.
local function SharedColors(ui)
    local button = ActionButton(ui, "Shared health colors")
    if button then return button end
    for _, entry in ipairs(ui.entries or {}) do
        local route = entry.custom and entry.custom.route
        local link = route and ui.currentRows.widgets[entry.custom.key]
        if route and route.label == "Shared health colors" and link and link:IsVisible() then return { Click = function() World.FireScript(link, "OnClick", "LeftButton") end } end
    end
end
local function Tile(ui, value)
    local scheme = Check(ui.unitEditorWidgets["menu2.uf_player.unit.basics.health_color_mode"], "no Player scheme tiles")
    for _, tile in ipairs(scheme.buttons) do
        if tile._msuf2Value == value then return tile end
    end
    error(client .. ": no " .. value .. " tile")
end
-- The other frames' modes, which the Player's picks must leave alone.
local function Others()
    local out = {}
    for key, conf in pairs(db) do
        if type(conf) == "table" and key ~= "player" and conf.healthColorMode ~= nil then out[key] = conf.healthColorMode end
    end
    out["general.barMode"] = db.general.barMode
    return out
end

-- 1. The Player's health part, its Shared health colors (the All frames editor), 2. "‹ Looks" and back to the Player tab.
local ui = HealthHome(Fit(assert(M.EditorPilot.Open("player"))))
Check(SharedColors(ui), "no Shared health colors action"):Click("LeftButton")
w:RunTimers()
local shared = Check(M.cache.frame_defaults and M.cache.frame_defaults.editorUI, "Shared health colors opened no All frames editor")
Check(M.activeKey == "frame_defaults" and shared.scope == "all frames" and pickerOpened,
    "Shared health colors did not open the All frames colors")
Check(shared.looksButton, "the All frames editor has no ‹ Looks button"):Click("LeftButton")
w:RunTimers()
Check(M.activeKey == "looks_units", "‹ Looks did not open the unit looks: " .. tostring(M.activeKey))
-- 3. The Player tab (the looks header's own way to the frame) and its health bar home.
ui = HealthHome(Fit(assert(M.EditorPilot.Open("player"))))
Check(M.activeKey == "uf_editor" and ui.scope == "player", "the Player tab did not open the Player editor")
local others = Others()
-- 4. Class color, 5. Undo, 6. One color.
Tile(ui, "class"):Click("LeftButton")
w:RunTimers()
Check(db.player.healthColorMode == "class", "the Class color tile did not write the Player's mode")
Check(M.Undo(), "Undo of the class pick refused")
w:RunTimers()
Tile(ui, "unified"):Click("LeftButton")
w:RunTimers()
Check(#asked == 0, "the One color pick asked for a reload: " .. table.concat(asked, ", "))
Check(db.player.healthColorMode == "unified", "the One color tile did not write the Player's mode: " .. tostring(db.player.healthColorMode))
for key, value in pairs(Others()) do
    Check(others[key] == value, "the Player's pick changed " .. key .. ": " .. tostring(others[key]) .. " -> " .. tostring(value))
end
for key in pairs(others) do Check(Others()[key] ~= nil or others[key] == nil, "the Player's pick cleared " .. key) end
-- The one reload offer on this page: the Whole frame switch off and on again (the frame was detached). A click
-- through steps 1-6 that runs into this prompt's Reload button reloads by design.
local whole = Check(ui.partByKey["Whole frame"], "no Whole frame part")
ui.mod.adapter.SetPresence(whole, ui.scope, false)
w:RunTimers()
Check(#asked == 0, "turning the Player frame off asked for a reload: " .. table.concat(asked, ", "))
ui.mod.adapter.SetPresence(whole, ui.scope, true)
w:RunTimers()
Check(#asked == 1 and asked[1] == "prompt MSUF_RELOAD_RECOMMENDED",
    "turning the Player frame back on did not offer the one reload: " .. table.concat(asked, ", "))
print(("menu_shared_colors_undo_reload_smoke %s: ok"):format(client))
