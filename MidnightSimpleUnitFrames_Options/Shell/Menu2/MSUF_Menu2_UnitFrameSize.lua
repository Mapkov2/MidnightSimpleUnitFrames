--- Shell/Menu2/MSUF_Menu2_UnitFrameSize.lua
--- Frame width and height of the unit editor's Whole frame part, edited from the preview selection bar.
--- A commit writes what Edit Mode's size popup writes: width, height and the horizontal offset that keeps the
--- anchored edge in place, as one undo step. The bar takes this table as its frame-size provider.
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

function Size.Limits(axis)
    if axis == "w" then return Bounds.minW, Bounds.maxW end
    return Bounds.minH, Bounds.maxH
end

function Size.Write(box, axis, value)
    local unit, field = box.key, FIELD[axis]
    local conf = M.GetUnitDB(unit)
    local util = MSUF.Require("MSUF_EM2", FILE).Util
    local frame = ScopeFrame(unit)
    -- Read before the frame changes: the new rect is measured against this edge.
    local resizeX = util.FrameResizeReferenceX(frame)
    local label = M.Tr(axis == "w" and "Width" or "Height")
    M.CaptureHistory(label, "uf_" .. unit .. ":frame_size:" .. label, function()
        M.SetUnitValue(unit, field, value, REASON)
        if not (frame and conf.width and conf.height) then return end
        -- The queued unit apply runs later; Edit Mode resizes the live frame now so the new edge can be measured.
        frame:SetSize(conf.width, conf.height)
        local x, _, moved = util.TranslateFramePosition(frame, conf.offsetX or conf.x, conf.offsetY, nil, nil, resizeX)
        if moved then M.SetUnitValue(unit, "offsetX", x, REASON) end
    end, unit)
end
