-- Group portrait editor; shared scope and history remain in the foundation.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.GroupPageParts
local VT = Parts.VT
local DeclarePartySetting = Parts.DeclarePartySetting
local GroupControlMeta = Parts.GroupControlMeta
local Conf = Parts.Conf
local Val = Parts.Val
local QueueGF = Parts.QueueGF
local Set = Parts.Set
local Bool = Parts.Bool
local Num = Parts.Num
local RefreshContext = Parts.RefreshContext
local Tr = M.TranslateText or M.Tr

--- Party portrait workspace. Bindings are intentionally fixed to gf_party
--- rather than CurrentScope: the shell is hidden outside Party and Raid/Mythic
--- never receive portrait settings through the dynamic Group binding path.
-- The row builders below are the portrait rows the editor spec rows (Specs/MSUF_Menu2_Specs_GroupLayout.lua) bind as well.
local function PortraitMeta(ctx, path, key, extraKeys)
    local meta = GroupControlMeta(ctx, "portrait." .. tostring(path))
    if key then
        meta.searchSettingKeys = { "gf_party." .. tostring(key) }
    end
    if extraKeys then
        meta.searchSettingKeys = extraKeys
    end
    return DeclarePartySetting(meta, key or extraKeys[1]:sub(#"gf_party." + 1))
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
    local kind = "party"
    M._msuf2LastGroupPortraitSide = M._msuf2LastGroupPortraitSide or "LEFT"
    return { "sectionSwitch", "portraitMode", nil, { "Portrait" },
        meta = DeclarePartySetting(GroupControlMeta(ctx, "portrait.enabled"), "portraitMode"), scope = kind, domain = "config",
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
-- The value lists of the portrait rows; the class styles are the packs the client has, read when asked.
local PORTRAIT_LISTS = {
    render = VT("2D", "2D portrait", "3D", "3D portrait", "CLASS", "Class portrait"),
    sizeMode = VT("UNIFORM", "Uniform", "SEPARATE", "Width & height"),
    shape = VT("SQUARE", "Square", "CIRCLE", "Circle", "ROUNDED", "Rounded", "DIAMOND", "Diamond"),
    border = VT("NONE", "No border", "SOLID", "Solid", "CLASS_COLOR", "Class color", "REACTION", "Reaction color", "CUSTOM", "Custom color"),
    bgColorMode = VT("CUSTOM", "Custom color", "CLASS", "Class color", "REACTION", "Reaction color"),
    position = VT("LEFT", "Left", "RIGHT", "Right"),
}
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
-- The portrait rules of the Party record: the page's gates and the editor's spec rows read them here.
local function Active(conf) return (conf.portraitMode or "OFF") ~= "OFF" end
local function Placed(conf, value) return Active(conf) and (conf.portraitPlacement or "ATTACHED") == value end
local function FillsBar(conf)
    return (conf.portraitPlacement or "ATTACHED") == "OVERLAY" and (conf.portraitOverlayAlign or "LEFT") == "FULL"
end
local function UsesSeparateSize(conf)
    local mode = conf.portraitSizeMode
    if mode == "SEPARATE" then return true end
    if mode == "UNIFORM" then return false end
    return (tonumber(conf.portraitWidth) or 0) > 0 or (tonumber(conf.portraitHeight) or 0) > 0
end
local function ChooseThreeD() return Tr("Choose the 3D portrait render to change this.") end
-- Classic never restricts unit identity: 3D models stay in every fight there.
local function InstancedReason()
    if MSUF.Client.IsRetail ~= true then return Tr("WoW Classic shows 3D portraits in every fight.") end
    return ChooseThreeD()
end
M.GroupPortraitParts = { Row = PortraitRow, SwitchRow = PortraitSwitchRow, Meta = PortraitMeta, SetValue = SetPortraitValue,
    Lists = PORTRAIT_LISTS, ClassStyleValues = ClassStyleValues, Active = Active, Placed = Placed, FillsBar = FillsBar,
    UsesSeparateSize = UsesSeparateSize, ChooseThreeD = ChooseThreeD, InstancedReason = InstancedReason }

