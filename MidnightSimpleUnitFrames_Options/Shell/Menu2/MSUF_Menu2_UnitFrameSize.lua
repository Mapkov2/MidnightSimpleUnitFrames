--- Shell/Menu2/MSUF_Menu2_UnitFrameSize.lua
--- Frame width and height of the unit editor's Whole frame part, edited from the preview selection bar.
--- A commit writes what Edit Mode's size popup writes: width, height and the horizontal offset that keeps the
--- anchored edge in place, as one undo step. X and Y write the frame's anchor offsets. The bar takes this table as its frame-size provider.
local _, MSUF = ...
local FILE = "Shell/Menu2/MSUF_Menu2_UnitFrameSize.lua"
local M = MSUF.MSUF2
local Bounds = MSUF.Require("MSUF_UnitFrameSizeBounds", FILE)

local Size = { label = "Whole frame" }
M.UnitFrameSize = Size

local REASON = "MSUF2_FRAME_SIZE"
local FIELD = { w = "width", h = "height" }
local DEFAULT = { w = 250, h = 40 }

-- Boss and arena share one size; like Edit Mode, the first frame of the group stands for it.
local function ScopeFrame(unit)
    local UF = MSUF.UF
    local units = UF.UnitsForConfigKey(unit)
    return units and UF.GetFrame(units[1])
end

function Size.Read(box)
    local conf = M.GetUnitDB(box.key)
    return tonumber(conf.width) or DEFAULT.w, tonumber(conf.height) or DEFAULT.h, M.UnitPage.FrameEnabled(box.key)
end

function Size.Scope(box) return box.key end

function Size.Limits(axis)
    if axis == "w" then return Bounds.minW, Bounds.maxW end
    return Bounds.minH, Bounds.maxH
end

local PLACE = { x = { "offsetX", "Anchor X" }, y = { "offsetY", "Anchor Y" } }
-- The preview bar writes outside the inspector's bindings. Notify just the
-- matching row, including when a resize moves the anchored edge.
local function SetPlace(box, axis, value, reason, opts)
    local unit = box.key
    if not M.SetUnitValue(unit, PLACE[axis][1], value, reason, opts) then return end
    local ui = box._msuf2TextEditor
    local rows = ui and ui.scope == unit and ui.currentRows
    local row = rows and rows.widgets["menu2.uf_" .. unit .. ".unit.anchoring.offset" .. axis]
    if row then row:RefreshEditorRow() end
end

-- changes: field -> value, written as one undo step named label.
local function Apply(box, changes, label)
    local unit = box.key
    local conf = M.GetUnitDB(unit)
    local util = MSUF.Require("MSUF_EM2", FILE).Util
    local frame = ScopeFrame(unit)
    -- Read before the frame changes: the new rect is measured against this edge.
    local resizeX = util.FrameResizeReferenceX(frame)
    local step = M.FrameSizeHistory(unit, label, changes, tonumber(conf.width) or DEFAULT.w, tonumber(conf.height) or DEFAULT.h)
    M.CaptureHistory(step, "uf_" .. unit .. ":frame_size:" .. label, function()
        for field, value in pairs(changes) do M.SetUnitValue(unit, field, value, REASON) end
        if not (frame and conf.width and conf.height) then return end
        -- The queued unit apply runs later; Edit Mode resizes the live frame now so the new edge can be measured.
        frame:SetSize(conf.width, conf.height)
        local x, _, moved = util.TranslateFramePosition(frame, conf.offsetX or conf.x, conf.offsetY, nil, nil, resizeX)
        if moved then SetPlace(box, "x", x, REASON) end
        if changes.height then MSUF.UF.Factory.SyncSharedRow() end
    end, unit)
end

function Size.Write(box, axis, value)
    Apply(box, { [FIELD[axis]] = value }, M.Tr(axis == "w" and "Width" or "Height"))
end

-- The frame's own offsets, the values of the inspector's Anchor X and Anchor Y (Specs_Anchor AnchorOffset).
function Size.ReadPlace(box)
    local conf = M.GetUnitDB(box.key)
    return tonumber(conf.offsetX or conf.x) or 0, tonumber(conf.offsetY or conf.y) or 0
end
function Size.WritePlace(box, axis, value)
    local unit = box.key
    local x, y = Size.ReadPlace(box)
    local old = axis == "x" and x or y
    if value == old then return end
    local step = M.HistoryStepLabel(function() return M.CopyPlan.Label(unit) end, M.Tr(PLACE[axis][2]), tostring(value), nil, tostring(old))
    M.CaptureHistory(step, "uf_" .. unit .. ":frame_place:" .. axis, function()
        SetPlace(box, axis, value, "MSUF2_ANCHORING", { preview = true })
    end, unit)
end

-- The bar's Reset size: the frame's default width and height.
function Size.Reset(box)
    local unit, Defaults = box.key, MSUF.Defaults
    Apply(box, { width = tonumber(Defaults.Get(unit, "width")) or DEFAULT.w, height = tonumber(Defaults.Get(unit, "height")) or DEFAULT.h },
        M.Tr("Reset size"))
end
