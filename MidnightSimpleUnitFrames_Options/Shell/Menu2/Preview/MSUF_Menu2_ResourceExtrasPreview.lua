local _, MSUF = ...
local M = MSUF.MSUF2
local W, T = M.Widgets, M.Theme
local Extras = {}
M.ResourceExtrasPreview = Extras

-- Only the preview choices live here. Runtime enablement stays in the profile. The first, the default, draws what the profile has
-- on (marks included), as every other Player part does; the others draw one effect as an example.
local EFFECTS = {
    { key = "own", label = "Your setup" },
    { key = "pain", label = "Ignore Pain", setting = "showIgnorePain" },
    { key = "arcane", label = "Arcane Window", setting = "showArcaneWindow" },
    { key = "cost", label = "Mana spend preview", setting = "manaUpcomingCost" },
    { key = "pause", label = "Regeneration pause after spending", setting = "manaRegenPause" },
    { key = "pulse", label = "Mana return pulse", setting = "manaGainPulse" },
    { key = "marks", label = "Resource marks and thresholds" },
}
local ARCANE_STATES = {
    { value = "active", text = "Active" },
    { value = "warning", text = "Warning phase" },
    { value = "soul", text = "Arcane Soul" },
}
local ACTIVE_STATE = { { value = "active", text = "Active" } }
local KEY_EFFECT = {
    showIgnorePain = "pain", ignorePainTimeMarker = "pain",
    showArcaneWindow = "arcane", arcaneWindowText = "arcane", arcaneWindowTextFrom = "arcane",
    arcaneWindowWarnSeconds = "arcane", arcaneWindowWarnLastGCD = "arcane",
    manaUpcomingCost = "cost", manaRegenPause = "pause", manaGainPulse = "pulse",
    manaRegenStyle = "pulse", manaRegenSparkWidth = "pulse", manaRegenSparkAlpha = "pulse",
}
local selected, scenario = nil, "active"
local available, values

local function Choices()
    if values then return values end
    local _, built = M.ResourceExtrasPage.ClientOnlySettings()
    values, available = {}, {}
    for _, effect in ipairs(EFFECTS) do
        if not effect.setting or effect.key == "cost" or built["bars." .. effect.setting] then
            values[#values + 1] = { value = effect.key, text = effect.label }
            available[effect.key] = effect
        end
    end
    return values
end
function Extras.Selection()
    Choices()
    if not available[selected] then selected = values[1].value end
    return selected, scenario, available[selected]
end
function Extras.Select(effect, state)
    Choices()
    if not available[effect] then return false end
    selected = effect
    if state then
        scenario = state == "warning" and "warning" or state == "soul" and "soul" or "active"
    end
    return true
end
function Extras.FocusKey(key)
    local effect = KEY_EFFECT[key]
    if not effect and key:find("^resourceExtra") then
        effect = selected == "arcane" and "arcane" or "pain"
    end
    if effect then
        Extras.Select(effect)
        if key == "arcaneWindowWarnSeconds" or key == "arcaneWindowWarnLastGCD" then scenario = "warning" end
    end
end
function Extras.FocusPath(path)
    local key = path:match("^resource_extras%.(.+)$")
    if key and key:find("^marks%.") then Extras.Select("marks")
    elseif key == "preview.state" and Extras.Selection() == "marks" then Extras.Select("cost")
    elseif key then Extras.FocusKey(key) end
end

local function Refresh(page)
    Extras.UpdateHeader(page.ctx, page.workspace.selected)
    M.RequestRefresh(page.ctx, "resource-extra-example")
end
local function Bind(page, widget, path, get, set)
    local meta = M.ControlMeta("classpower", "advanced", "resource_extras.preview." .. path, "ephemeral",
        M.ClassPowerWorkspace.Decorate({}, "resource_extras.preview." .. path))
    M.ClassPowerWorkspace.BindDropdownWidget(page.ctx, widget, get, set, meta)
end
function Extras.BuildHeader(page, head, selectorH, width, resource, quick)
    local inputWidth = math.min(330, math.max(120, width - 264))
    local effect = W.Dropdown(head, "Preview effect", Choices, inputWidth)
    W.MoveWidget(effect, head, 14, -selectorH - 16, inputWidth)
    Bind(page, effect, "effect", Extras.Selection, function(value)
        Extras.Select(value)
        Refresh(page)
    end)
    local state = W.Dropdown(head, "Example state", function()
        return selected == "arcane" and ARCANE_STATES or ACTIVE_STATE
    end, inputWidth)
    W.MoveWidget(state, head, 14, -selectorH - 70, inputWidth)
    Bind(page, state, "state", function() return selected == "arcane" and scenario or "active" end,
        function(value) Extras.Select(selected, value) Refresh(page) end)
    local status = T.Font(head, "GameFontDisableSmall", "", T.colors.muted)
    status:SetPoint("TOPRIGHT", head, "TOPRIGHT", -16, -selectorH - 88)
    status:SetWidth(math.max(100, width - inputWidth - 50))
    status:SetJustifyH("RIGHT")
    page.ctx._resourceExtraHeader = {
        head = head, selectorH = selectorH, resource = resource, quick = quick,
        effect = effect, state = state, status = status, inputWidth = inputWidth,
    }
    W.SetControlShown(effect, false)
    W.SetControlShown(state, false)
    status:Hide()
    M.TrackRefresh(page.ctx, function() Extras.UpdateHeader(page.ctx, page.workspace.selected) end)
end
function Extras.UpdateHeader(ctx, kind)
    local ui = ctx._resourceExtraHeader
    if not ui then return end
    local effect, state, spec = Extras.Selection()
    local extras = kind == "extras"
    local height = ui.selectorH + (extras and 136 or 82)
    if ui.head:GetHeight() ~= height then
        ui.head:SetHeight(height)
        local record = ui.head._msuf2StickyPageHeaderRecord
        if record and record.active then M.RelayoutPageHeaderHost() end
    end
    W.SetControlShown(ui.effect, extras)
    W.SetControlShown(ui.state, extras and effect ~= "marks")
    ui.status:SetShown(extras and effect ~= "marks")
    ui.quick:SetShown(not extras)
    W.SetControlShown(ui.resource, not extras or effect == "marks")
    W.MoveWidget(ui.resource, ui.head, 14, -ui.selectorH - (extras and 70 or 16), ui.inputWidth)
    if not extras then return end
    ui.effect:SetValue(effect)
    ui.state:SetValue(effect == "arcane" and state or "active")
    local bars = M.EnsureDB().bars
    T.SetTranslatedText(ui.status, M.Tr(spec.setting and bars[spec.setting] == true
        and "Example - enabled in profile" or "Example - disabled in profile"))
end

local function CopyInto(target, source)
    for key in pairs(target) do target[key] = nil end
    for key, value in pairs(source) do target[key] = value end
    return target
end
-- The profile with only the chosen effect on; the buffers live on holder and are rewritten at every paint.
local function ExampleConfig(holder, effect, bars, player)
    holder._resourceExtraBars = holder._resourceExtraBars or {}
    holder._resourceExtraPlayer = holder._resourceExtraPlayer or {}
    local sampleBars = CopyInto(holder._resourceExtraBars, bars)
    local samplePlayer = CopyInto(holder._resourceExtraPlayer, player)
    sampleBars.showClassPower, sampleBars.playerHPBarEnabled, sampleBars.showAltMana = false, false, false
    sampleBars.showIgnorePain, sampleBars.showArcaneWindow = effect == "pain", effect == "arcane"
    sampleBars.manaUpcomingCost = effect == "cost"
    sampleBars.manaRegenPause, sampleBars.manaGainPulse = effect == "pause", effect == "pulse"
    sampleBars.resourceMarks = nil
    -- One subdued Player Power bar makes duration-bar offsets observable in auto-fit.
    samplePlayer.powerBarDetached = true
    samplePlayer.detachedPowerBarAnchorToClassPower = true
    samplePlayer.playerPowerSource = "MANA"
    samplePlayer._msufResourceExtraMana = effect ~= "pain"
    samplePlayer._msufResourceExtraPower = effect == "pain" and "RAGE" or "MANA"
    return sampleBars, samplePlayer
end
function Extras.Eligibility(preview)
    return preview._resourceExtraExample == "pain", preview._resourceExtraExample == "arcane"
end
function Extras.ArcaneSample(preview, warn)
    if preview._resourceExtraExample ~= "arcane" then return math.max(.5, warn - .5), false end
    local state = preview._resourceExtraState
    local seconds = state == "warning" and math.max(.5, warn - .5) or state == "active" and math.max(8, warn + 1) or 8
    return seconds, state == "soul"
end

-- The editor's frame preview (Preview/MSUF_Menu2_UnitPreview_Presentation.lua): the shared auxiliary painter draws on that
-- preview's own frame, derived at every render from the part the editor inspects, so nothing is stored. Class resource shows
-- the picker's example, Resource marks the saved marks, and any other part the extras the profile has on. With nothing on
-- the cost is one test.
local HAS_EXTRA_AURAS = MSUF.Client.IsRetail == true and MSUF.Client.IsForever ~= true
local NONE, carrier = {}, {}
local aux
function Extras.ClearOnFrame()
    if not (aux and aux.painted) then return end
    aux.painted, aux.example, aux.owner._msufSceneResourceExtra = nil, nil, nil
    aux:Configure(aux.owner, aux.CP, NONE, aux.player, aux.class, 1, 0, 1, 0, "MANA", true)
    aux:PaintExtras(false, false, 0, false)
end
-- The editor's picker (rows in Specs/MSUF_Menu2_Specs_Power.lua): two menu-state dropdowns in Class resource. Their settings
-- carry a placeholder saved key that nothing reads or writes.
local PICKER = { { "effect", "Preview effect" }, { "state", "Example state" } }
function Extras.PickerId(name) return "menu2.classpower.advanced." .. M.NormalizeControlPath("resource_extras.preview." .. name) end
function Extras.AddPicker(part)
    for i, def in ipairs(PICKER) do
        local id = Extras.PickerId(def[1])
        table.insert(part.settings, i, { key = id, control = id, savedKey = "menu.resourceExtrasPreview." .. def[1], page = "classpower",
            section = "resource_extras", kind = "dropdown", label = def[2], group = "preview", detailGroup = "Preview" })
    end
end
function Extras.EffectValues() return Choices() end
function Extras.StateValues() return selected == "arcane" and ARCANE_STATES or ACTIVE_STATE end
function Extras.StateValue()
    local effect, state = Extras.Selection()
    return effect == "arcane" and state or "active"
end

-- The editor's part switch: the preview repaints when the part shows an example or the painter still has one up. A profile's own
-- extras look the same on every part, so a switch between two parts without an example repaints nothing.
function Extras.PartChanged(ui, part)
    local box = ui.unitBox
    if box and ui.scope == "player" and (part.key == "Class resource" or part.key == "Resource marks" or aux and aux.example) then
        box:RequestRefresh("MSUF2_UNIT_EDITOR_EXTRAS")
    end
end
-- The profile's Extra health bar and Alternative Mana bar, drawn by the live painters on a second sample surface so the Class
-- resource example never changes them, on every Player part. The marks of their parts find them on the frame
-- (EditorPreview REGION_PARTS).
-- shortcut: the preview's fit does not measure these two bars, which sit inside its margin next to the frame; measure them
-- (UnitPreview_Layout MeasureLayerFootprint) if a layout can put them far from it.
local barsAux, barsShown
local function PaintBars(frame, cp, bars, player, specIndex)
    -- With both off, one paint hides what an earlier one showed; after it nothing runs.
    local wanted = bars.playerHPBarEnabled == true or bars.showAltMana == true
    if not (wanted or barsShown) then return end
    barsShown = wanted
    barsAux = barsAux or MSUF.CPBuilders.NewAuxiliarySurface(frame)
    local _, class = UnitClass("player")
    local powerType, token = UnitPowerType("player")
    barsAux:Configure(frame, cp, bars, player, class, specIndex, 0, 1, powerType or 0, token or "MANA", true)
    local health, slots = barsAux:PaintHP(.74)
    frame._msufSceneExtraHealth, frame._msufSceneAltMana = health, barsAux:PaintMana(.68)
    -- The texts the editor's handles are placed around (UnitPreview_Presentation RESOURCE_HANDLES).
    slots = health and slots or NONE
    frame._msufSceneExtraHealthLeft, frame._msufSceneExtraHealthCenter, frame._msufSceneExtraHealthRight = slots.left, slots.center, slots.right
    -- An off text hides its frame only; the font string keeps its own shown flag. A text mode is set while it is drawn.
    frame._msufSceneAltManaText = frame._msufSceneAltMana and barsAux.AM._textMode and barsAux.AM.text
end
function Extras.PaintOnFrame(st)
    local box = st.box
    local entry = M.cache and M.cache.uf_editor
    local ui = entry and entry.editorUI
    if not (ui and ui.unitBox == box) then return end
    local part = ui.scope == "player" and ui.inspectedKey
    local bars, player = st.bars, st.conf or NONE
    if ui.scope == "player" then
        PaintBars(st.mock._body, box._cpScene and box._cpScene.CP, bars, player, st.cpSpec and st.cpSpec.specIndex or 1)
    end
    local effect, state = "marks", "active"
    if part == "Class resource" then effect, state = Extras.Selection() end
    local example = part == "Resource marks" or part == "Class resource" and effect ~= "own"
    if not (part and (example or MSUF.CPBuilders.ResourceExtrasWanted(bars))) then return Extras.ClearOnFrame() end
    local class, powerType, token, pain, arcane
    carrier._resourceExtraExample = nil
    if example and effect ~= "marks" then
        carrier._resourceExtraExample, carrier._resourceExtraState = effect, state
        bars, player = ExampleConfig(carrier, effect, bars, player)
        pain, arcane = Extras.Eligibility(carrier)
        class, powerType, token = effect == "pain" and "WARRIOR" or "MAGE", effect == "pain" and 1 or 0, effect == "pain" and "RAGE" or "MANA"
    else
        local _
        _, class = UnitClass("player")
        powerType, token = UnitPowerType("player")
        pain, arcane = bars.showIgnorePain == true and class == "WARRIOR", bars.showArcaneWindow == true and class == "MAGE"
    end
    if not HAS_EXTRA_AURAS then pain, arcane = false, false end
    local seconds, soul = Extras.ArcaneSample(carrier, tonumber(bars.arcaneWindowWarnSeconds) or 3)
    local frame = st.mock._body
    aux = aux or MSUF.CPBuilders.NewAuxiliarySurface(frame)
    local cp, count = box._cpScene and box._cpScene.CP, box._cpSample or NONE
    aux.sample.hp, aux.sample.mana, aux.sample.power = .74, .68, .72
    aux:Configure(frame, cp, bars, player, class, st.cpSpec and st.cpSpec.specIndex or 1, count.count or 0, count.maximum or 1,
        powerType or 0, token or "MANA", true)
    local painted = aux:PaintExtras(pain, arcane, seconds, soul)
    -- The Ignore Pain or Arcane bar the editor's handle is placed over (UnitPreview_Presentation RESOURCE_HANDLES).
    frame._msufSceneResourceExtra = painted.PAIN or painted.SOUL or painted.ARCANE
    aux.painted, aux.example = true, example or nil
end