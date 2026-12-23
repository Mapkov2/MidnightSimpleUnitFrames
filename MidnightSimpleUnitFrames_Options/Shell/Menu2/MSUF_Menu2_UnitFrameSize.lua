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

local function ReanchorSharedCooldownRows(unit, changes)
    if changes.height == nil or (unit ~= "player" and unit ~= "target") then return end
    local general = M.GetGeneralDB()
    if not general or general.anchorToCooldown ~= true
        or (general.cooldownAnchorPosition ~= "TOP" and general.cooldownAnchorPosition ~= "BOTTOM") then return end
    MSUF.UF.Factory.ForceReanchor()
end

function Size.Read(box)
    local conf = M.GetUnitDB(box.key)
    return tonumber(conf.width) or DEFAULT.w, tonumber(conf.height) or DEFAULT.h, M.UnitPage.FrameEnabled(box.key)
end

function Size.Limits(axis)
    if axis == "w" then return Bounds.minW, Bounds.maxW end
    return Bounds.minH, Bounds.maxH
end

-- changes: field -> value, written as one undo step named label.
local function Apply(unit, changes, label)
    local conf = M.GetUnitDB(unit)
    local util = MSUF.Require("MSUF_EM2", FILE).Util
    local frame = ScopeFrame(unit)
    -- Read before the frame changes: the new rect is measured against this edge.
    local resizeX = util.FrameResizeReferenceX(frame)
    local step = M.FrameSizeHistory(unit, label, changes, tonumber(conf.width) or DEFAULT.w, tonumber(conf.height) or DEFAULT.h)
    M.CaptureHistory(step, "uf_" .. unit .. ":frame_size:" .. label, function()
        for field, value in pairs(changes) do M.SetUnitValue(unit, field, value, REASON) end
        if not (frame and conf.width and conf.height) then
            ReanchorSharedCooldownRows(unit, changes)
            return
        end
        -- The queued unit apply runs later; Edit Mode resizes the live frame now so the new edge can be measured.
        frame:SetSize(conf.width, conf.height)
        local x, _, moved = util.TranslateFramePosition(frame, conf.offsetX or conf.x, conf.offsetY, nil, nil, resizeX)
        if moved then M.SetUnitValue(unit, "offsetX", x, REASON) end
        ReanchorSharedCooldownRows(unit, changes)
    end, unit)
end

function Size.Write(box, axis, value)
    Apply(box.key, { [FIELD[axis]] = value }, M.Tr(axis == "w" and "Width" or "Height"))
end

-- The bar's Reset size: the frame's default width and height.
function Size.Reset(box)
    local unit, Defaults = box.key, MSUF.Defaults
    Apply(unit, { width = tonumber(Defaults.Get(unit, "width")) or DEFAULT.w, height = tonumber(Defaults.Get(unit, "height")) or DEFAULT.h },
        M.Tr("Reset size"))
end
