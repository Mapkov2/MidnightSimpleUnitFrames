local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs
local VT, Tr = M.ValueTextList, M.TranslateText or M.Tr

-- The Party portrait (7.0 page gf_layout: Pages/MSUF_Menu2_Group_Portrait.lua) as editor specs. It is fixed to Party: each row reads and
-- writes gf_party whichever group the editor shows, and waits for the portrait and for the choice that makes it matter. Bindings are
-- fixed to gf_party rather than the editor's scope: the shell is hidden outside Party and Raid/Mythic never receive portrait settings
-- through the dynamic Group binding path. Its two offsets are fields of the preview: their tools select the portrait there.
local ID = "menu2.gf_layout.group."

-- The group page's readers, writers and meta, read when asked: the group model loads after the specs.
local function Page() return M.GroupPageParts end
local function Conf(...) return Page().Conf(...) end
local function Val(...) return Page().Val(...) end
local function Num(...) return Page().Num(...) end
local function Bool(...) return Page().Bool(...) end
local function Set(...) return Page().Set(...) end
local function QueueGF(...) return Page().QueueGF(...) end
local function RefreshContext(...) return Page().RefreshContext(...) end

local function PortraitMeta(ctx, path, key, extraKeys)
    local meta = Page().GroupControlMeta(ctx, "portrait." .. tostring(path))
    if key then
        meta.searchSettingKeys = { "gf_party." .. tostring(key) }
    end
    if extraKeys then
        meta.searchSettingKeys = extraKeys
    end
    return Page().DeclarePartySetting(meta, key or extraKeys[1]:sub(#"gf_party." + 1))
end
local function SetPortraitValue(ctx, key, value)
    Set("party", key, value, "config")
    RefreshContext(ctx)
end
-- The Schema row a portrait control binds, fixed to Party: its read, its write and its meta. afterSet of a row is the page's gate refresh.
local function PortraitRow(ctx, row, controlKind)
    local kind = "party"
    local key, default = row[2], row[3]
    local meta = row.meta or PortraitMeta(ctx, key, key)
    local get, set, write, reason = row.get, row.set, row.write, row.customSetReason
    if controlKind == "color" then
        local rKey, gKey, bKey = key .. "R", key .. "G", key .. "B"
        meta = PortraitMeta(ctx, key, nil, { "gf_party." .. rKey, "gf_party." .. gKey, "gf_party." .. bKey })
        get = function() return Num(kind, rKey, default[1]), Num(kind, gKey, default[2]), Num(kind, bKey, default[3]) end
        set = function(r, g, b)
            local conf = Conf(kind)
            if conf[rKey] == r and conf[gKey] == g and conf[bKey] == b then return end
            conf[rKey], conf[gKey], conf[bKey] = r, g, b
            QueueGF(kind, "config")
            RefreshContext(ctx)
        end
    elseif not get then
        get = function()
            local read = controlKind == "toggle" and Bool or controlKind == "slider" and Num or Val
            local value = read(kind, key, default)
            return row.normalize and row.normalize(value) or value
        end
        local function Call(field, value) SetPortraitValue(ctx, field, value) end
        if row.normalize then
            reason = "Normalizes the selected portrait mode before the fixed Party write."
            set = nil
            write = {
                call = Call, keyOnly = true,
                convert = function(value)
                    if controlKind == "toggle" then return value and true or false end
                    if controlKind == "slider" then return tonumber(value) or default end
                    return row.normalize and row.normalize(value or default) or (value or default)
                end, after = row.afterSet
            } --[[schema setter: H4.Group.4]]
        else
            write = { call = Call, keyOnly = true, boolean = controlKind == "toggle",
                numberDefault = controlKind == "slider" and default or nil,
                after = row.afterSet } --[[schema setter: Group.Portrait]]
            if controlKind ~= "toggle" and controlKind ~= "slider" then write.fallback = default end
        end
    end
    return { row[1], key, default, row[4], meta = meta,
        scope = "party", domain = "config", get = get, set = set, write = write,
        customSetReason = reason or "Normalizes portrait values and coordinates the fixed Party editor.",
        roundStep = controlKind == "slider" }
end
-- The Portrait switch row; afterWrite is the page's refresh of the controls it enables.
local function PortraitSwitchRow(ctx, afterWrite)
    local kind, page = "party", Page()
    M._msuf2LastGroupPortraitSide = M._msuf2LastGroupPortraitSide or "LEFT"
    return { "sectionSwitch", "portraitMode", nil, { "Portrait" },
        meta = page.DeclarePartySetting(page.GroupControlMeta(ctx, "portrait.enabled"), "portraitMode"), scope = kind, domain = "config",
        get = function() return Val(kind, "portraitMode", "OFF") ~= "OFF" end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.", set = function(value)
            local mode = Val(kind, "portraitMode", "OFF")
            if value then
                SetPortraitValue(ctx, "portraitMode", M._msuf2LastGroupPortraitSide)
            else
                if mode == "LEFT" or mode == "RIGHT" then M._msuf2LastGroupPortraitSide = mode end
                SetPortraitValue(ctx, "portraitMode", "OFF")
            end
            if afterWrite then afterWrite() end
        end }
end
-- The write of a portrait value and the value lists of the portrait rows; the class styles are the packs the client has, read when asked.
local P = { SetValue = SetPortraitValue, Lists = {
    render = VT("2D", "2D portrait", "3D", "3D portrait", "CLASS", "Class portrait"),
    sizeMode = VT("UNIFORM", "Uniform", "SEPARATE", "Width & height"),
    shape = VT("SQUARE", "Square", "CIRCLE", "Circle", "ROUNDED", "Rounded", "DIAMOND", "Diamond"),
    border = VT("NONE", "No border", "SOLID", "Solid", "CLASS_COLOR", "Class color", "REACTION", "Reaction color", "CUSTOM", "Custom color"),
    bgColorMode = VT("CUSTOM", "Custom color", "CLASS", "Class color", "REACTION", "Reaction color"),
    position = VT("LEFT", "Left", "RIGHT", "Right"),
} }
local function ClassStyleValues()
    local media = MSUF and MSUF.PortraitMedia
    local source = media and media.GetPackOptions and media.GetPackOptions()
        or { { value = "BLIZZARD", text = "Blizzard Class Icon" } }
    local values = {}
    for i = 1, #source do
        local item = source[i]
        values[#values + 1] = {
            value = item.value or item.key,
            text = item.text or item.label or item.value or item.key,
        }
    end
    return values
end
-- The portrait rules of the Party record: the rows' gates read them here.
local function PortraitOn(conf) return (conf.portraitMode or "OFF") ~= "OFF" end
local function Placed(conf, value) return PortraitOn(conf) and (conf.portraitPlacement or "ATTACHED") == value end
local function FillsBar(conf)
    return (conf.portraitPlacement or "ATTACHED") == "OVERLAY" and (conf.portraitOverlayAlign or "LEFT") == "FULL"
end
local function SeparateSize(conf)
    local mode = conf.portraitSizeMode
    if mode == "SEPARATE" then return true end
    if mode == "UNIFORM" then return false end
    return (tonumber(conf.portraitWidth) or 0) > 0 or (tonumber(conf.portraitHeight) or 0) > 0
end
local function PartyConf() return Conf("party") end
local function Render(conf) return conf.portraitRender or "2D" end
local function Bordered(conf) return PortraitOn(conf) and (conf.portraitBorderStyle or "NONE") ~= "NONE" end
local function BorderArt(conf) return conf.portraitBorderArt or "FLAT" end
local function Sized(conf) return PortraitOn(conf) and not FillsBar(conf) end
local function Background(conf) return PortraitOn(conf) and conf.portraitBgEnabled == true end
local reasonCache = {}
local function GateReason(gate)
    if not gate then return nil end
    local fn = reasonCache[gate]
    if fn then return fn end
    local W = M.Widgets
    local portrait = W.TurnOnReason("Portrait", function() return PortraitOn(PartyConf()) end)
    local c = PartyConf
    local notFull = W.SetValueReason("Overlay alignment", "Not Fill bar", function() return not PortraitOn(c()) or not FillsBar(c()) end)
    local bordered = W.SetValueReason("Border", "Not No border", function() return not PortraitOn(c()) or Bordered(c()) end)
    local map = {
        portrait = { portrait },
        attached = { portrait, W.SetValueReason("Placement", "Attached to bar", function() return Placed(c(), "ATTACHED") end) },
        detached = { portrait, W.SetValueReason("Placement", "Detached", function() return Placed(c(), "DETACHED") end) },
        overlay = { portrait, W.SetValueReason("Placement", "Overlay on bar", function() return Placed(c(), "OVERLAY") end) },
        sizeMode = { portrait, notFull },
        uniform = { portrait, notFull, W.SetValueReason("Size mode", "Uniform",
            function() return not Sized(c()) or not SeparateSize(c()) end) },
        separate = { portrait, notFull, W.SetValueReason("Size mode", "Width & height",
            function() return not Sized(c()) or SeparateSize(c()) end) },
        image = { portrait, W.SetValueReason("Render", "2D or 3D portrait", function() return not PortraitOn(c()) or Render(c()) ~= "CLASS" end) },
        threeD = { portrait, W.SetValueReason("Render", "3D portrait", function() return not PortraitOn(c()) or Render(c()) == "3D" end) },
        classRender = { portrait, W.SetValueReason("Render", "Class portrait", function() return not PortraitOn(c()) or Render(c()) == "CLASS" end) },
        softEdge = { portrait, W.SetValueReason("Border", "No border",
            function() return not PortraitOn(c()) or (c().portraitBorderStyle or "NONE") == "NONE" end) },
        border = { portrait, bordered },
        relief = { portrait, bordered, W.SetValueReason("Border art", "Relief",
            function() return not Bordered(c()) or BorderArt(c()) == "RELIEF" end) },
        fill = { portrait, W.SetValueReason("Shape", "Square", function() return not PortraitOn(c()) or (c().portraitShape or "SQUARE") == "SQUARE" end),
            bordered, W.SetValueReason("Border art", "Flat", function() return not Bordered(c()) or BorderArt(c()) ~= "RELIEF" end) },
        bg = { portrait, W.TurnOnReason("Portrait background", function() return Background(c()) end) },
        bgCustom = { portrait, W.TurnOnReason("Portrait background", function() return Background(c()) end),
            W.SetValueReason("Background color", "Custom color",
                function() return not Background(c()) or MSUF.UF.Shared.NormalizePortraitBgColorMode(c().portraitBgColorMode) == "CUSTOM" end) },
    }
    fn = W.ReasonChain(unpack(map[gate]))
    reasonCache[gate] = fn
    return fn
end
-- { key, kind, default, label, [min, max, step], list = value list of the page, on = rule of its record, gate = GateReason key };
-- placement and class styles are read when asked.
local PORTRAIT = {
    { "portraitRender", "dropdown", "2D", "Render", list = "render", on = PortraitOn, gate = "portrait" },
    { "portraitClickable", "toggle", false, "Clickable portrait", on = PortraitOn, gate = "portrait" },
    { "portraitModelInstanceCombat", "toggle", false, "Keep 3D in instanced combat", gate = "threeD",
        on = function(conf) return PortraitOn(conf) and Render(conf) == "3D" and MSUF.Client.IsRetail == true end },
    { "portraitSizeOverride", "slider", 0, "Size override", 0, 128, 1, gate = "uniform",
        on = function(conf) return Sized(conf) and not SeparateSize(conf) end },
    { "portraitWidth", "slider", 0, "Width override", 0, 256, 1, gate = "separate", on = function(conf) return Sized(conf) and SeparateSize(conf) end },
    { "portraitHeight", "slider", 0, "Height override", 0, 256, 1, gate = "separate", on = function(conf) return Sized(conf) and SeparateSize(conf) end },
    { "portraitZoom", "slider", 100, "Portrait zoom", 100, 300, 1, gate = "image",
        on = function(conf) return PortraitOn(conf) and Render(conf) ~= "CLASS" end },
    { "portraitPanX", "slider", 0, "Zoom center X", -100, 100, 1, gate = "image",
        on = function(conf) return PortraitOn(conf) and Render(conf) ~= "CLASS" end },
    { "portraitPanY", "slider", 0, "Zoom center Y", -100, 100, 1, gate = "image",
        on = function(conf) return PortraitOn(conf) and Render(conf) ~= "CLASS" end },
    { "portraitModelRotation", "slider", 0, "3D rotation", -180, 180, 1, gate = "threeD",
        on = function(conf) return PortraitOn(conf) and Render(conf) == "3D" end },
    { "portraitPlacement", "dropdown", "ATTACHED", "Placement", list = "placement", on = PortraitOn, gate = "portrait" },
    { "portraitDetachedPoint", "dropdown", "RIGHT", "Portrait anchor point", list = "points", gate = "detached",
        on = function(conf) return Placed(conf, "DETACHED") end },
    { "portraitDetachedTo", "dropdown", "LEFT", "Attach to frame point", list = "points", gate = "detached",
        on = function(conf) return Placed(conf, "DETACHED") end },
    { "portraitOverlayAlign", "dropdown", "LEFT", "Overlay alignment", list = "overlay", gate = "overlay",
        on = function(conf) return Placed(conf, "OVERLAY") end },
    { "portraitLevelOffset", "slider", 7, "Layer (0-30)", 0, 30, 1, on = PortraitOn, gate = "portrait" },
    { "portraitAlpha", "slider", 100, "Portrait opacity", 0, 100, 1, on = PortraitOn, gate = "portrait" },
    { "portraitShape", "dropdown", "SQUARE", "Shape", list = "shape", on = PortraitOn, gate = "portrait" },
    { "portraitBorderStyle", "dropdown", "NONE", "Border", list = "border", on = PortraitOn, gate = "portrait" },
    { "portraitEdgeSoftness", "slider", 0, "Portrait edge softness", 0, 30, 2, gate = "softEdge",
        on = function(conf) return PortraitOn(conf) and (conf.portraitShape or "SQUARE") ~= "BLIZZARD" and (conf.portraitBorderStyle or "NONE") == "NONE" end },
    { "portraitBorderArt", "dropdown", "FLAT", "Border art", list = "borderArt", on = Bordered, gate = "border" },
    { "portraitBorderDirection", "dropdown", "UP", "Border direction", list = "borderDirection", gate = "relief",
        on = function(conf) return Bordered(conf) and BorderArt(conf) == "RELIEF" end },
    { "portraitBorderThickness", "slider", 2, "Border thickness", 1, 12, 1, on = Bordered, gate = "border" },
    { "portraitFillBorder", "toggle", false, "Fill border into frame gap", gate = "fill",
        on = function(conf) return Bordered(conf) and (conf.portraitShape or "SQUARE") == "SQUARE" and BorderArt(conf) ~= "RELIEF" end },
    { "portraitClassStyle", "dropdown", "BLIZZARD", "Class portrait style", list = "classStyle", gate = "classRender",
        normalize = function(value) return M.NormalizePortraitClassStyle(value) end,
        on = function(conf) return PortraitOn(conf) and Render(conf) == "CLASS" end },
    { "portraitBgEnabled", "toggle", false, "Portrait background", on = PortraitOn, gate = "portrait" },
    { "portraitBgColorMode", "dropdown", "CUSTOM", "Background color", list = "bgColorMode", on = Background, gate = "bg",
        normalize = function(value) return MSUF.UF.Shared.NormalizePortraitBgColorMode(value) end },
    { "portraitBgColor", "color", { 0.05, 0.05, 0.05 }, "Portrait background color", gate = "bgCustom",
        on = function(conf) return Background(conf) and MSUF.UF.Shared.NormalizePortraitBgColorMode(conf.portraitBgColorMode) == "CUSTOM" end },
    { "portraitBgColorA", "slider", 0.85, "Background opacity", 0, 1, 0.05, on = Background, gate = "bg",
        beforeBind = function(control) M.UsePercentInput(control) end },
    { "portraitCastSpellIcon", "toggle", false, "Show cast spell icon in portrait", on = PortraitOn, gate = "portrait" },
}
-- The two rows that read and write by themselves: the side of an attached portrait and the size mode.
local function PortraitOwn(env, key)
    local ctx = env.ctx
    local function Call(field, value) P.SetValue(ctx, field, value) end
    if key == "position" then
        return { "segment", "position", nil, { "Position", P.Lists.position, env.width }, meta = PortraitMeta(ctx, "position", "portraitMode"),
            get = function() return Val("party", "portraitMode", "OFF") == "RIGHT" and "RIGHT" or "LEFT" end,
            write = { call = Call, keyOnly = true, convert = function(value) return value == "RIGHT" and "RIGHT" or "LEFT" end,
                before = function(value) M._msuf2LastGroupPortraitSide = value end } --[[schema setter: J5.GroupPortrait.Position]] }
    end
    return { "segment", "portraitSizeMode", nil, { "Size mode", P.Lists.sizeMode, env.width },
        get = function()
            local mode = PartyConf().portraitSizeMode
            if mode == "UNIFORM" or mode == "SEPARATE" then return mode end
            return SeparateSize(PartyConf()) and "SEPARATE" or "UNIFORM"
        end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
        write = { call = Call, keyOnly = true, convert = function(value) return value == "SEPARATE" and "SEPARATE" or "UNIFORM" end }
        --[[schema setter: H4.Group.7]] }
end
local function PortraitList(name)
    if name == "classStyle" then return ClassStyleValues end
    return P.Lists[name] or M.UnitSectionsShared.PortraitPlacementValues()[name == "placement" and "modes" or name]
end
local function Portrait(env, e)
    local key, kind = e[1], e[2]
    local args, values = { e[4] }, e.list and PortraitList(e.list)
    if kind == "slider" then args = { e[4], e[5], e[6], e[7], env.width }
    elseif values then args = { e[4], values, env.width } end
    return { kind = kind, values = values, beforeBind = e.beforeBind, reason = GateReason(e.gate),
        enabled = function() return e.on(PartyConf()) end,
        onOptionSelected = key == "portraitRender" and function(value)
            if value == "3D" then M.UnitSectionsShared.Show3DPortraitWarning(Val("party", "portraitModelInstanceCombat", false) ~= true) end
        end or nil,
        row = PortraitRow(env.ctx, { kind, key, e[3], args, normalize = e.normalize }, kind) }
end
Specs.AddRow(ID .. "portrait.enabled", function(env)
    local row = PortraitSwitchRow(env.ctx)
    row.tip = Specs.Tip("Portrait")
    return { kind = "toggle", row = row }
end)
for _, e in ipairs(PORTRAIT) do Specs.AddRow(ID .. "portrait." .. e[1]:lower(), function(env) return Portrait(env, e) end) end
for _, key in ipairs({ "position", "portraitSizeMode" }) do
    local on = key == "position" and function(conf) return Placed(conf, "ATTACHED") end or function(conf) return Sized(conf) end
    local gate = key == "position" and "attached" or "sizeMode"
    Specs.AddRow(ID .. "portrait." .. key:lower(), function(env)
        return { kind = "segment", row = PortraitRow(env.ctx, PortraitOwn(env, key), "segment"), enabled = function() return on(PartyConf()) end,
            reason = GateReason(gate) }
    end)
end
for _, axis in ipairs({ "x", "y" }) do
    Specs.AddRow(ID .. "preview.selection.portrait_offset_" .. axis, function()
        return { kind = "tool", open = function(ui)
            local box = ui.groupBox
            local handle = box and box._handles.portrait
            if not handle then return false end
            M.PreviewSelectionBar.SelectHandle(box, handle)
            local bar = box._msuf2SelectionBar
            return M.EditorPilot.Flash(axis == "x" and bar.editX or bar.editY)
        end }
    end)
end
