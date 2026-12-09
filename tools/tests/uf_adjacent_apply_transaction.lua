-- Execute the real cold scene/detach bodies with the real Kernel boundary.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local path = root .. "/MidnightSimpleUnitFrames/Libs/MSUFUnitFrames/MSUF_UF_Core.lua"
local file = assert(io.open(arg[2] or path, "rb"))
local source = file:read("*a"):gsub("\r\n", "\n")
file:close()
local function Load(first, last, env)
    local chunk = assert(loadstring(source:sub(first, last - 1), "@" .. path))
    setfenv(chunk, env)
    chunk()
end
local detach = source:find("local function RunDetachFrame(", 1, true)
    or assert(source:find("function UF.DetachFrame(", 1, true))
local detachEnd = assert(source:find("\nfunction UF.GetFrame(", detach, true))
local scene = assert(source:find("--- IsEnabled for a scene frame:", 1, true))
local sceneEnd = assert(source:find("\nfunction UF.BeginEventRegistrationBatch(", scene, true))
-- The injected-raise cases (a failing step, then a retry) need the client's secureexecuterange; they are on the
-- full-release list (child-process M3/M4 or a Kit.Turns cut). This file keeps the clean applies.
local cases = 0
for _, mode in ipairs(arg[3] and { arg[3] } or { "scene", "detach" }) do
    for _, held in ipairs({ "nil", "false", "true" }) do
        local old = held == "true" and true or nil
        if held == "false" then old = false end
        local syncs = 0
        local originalUnit = mode == "detach" and "targettarget" or "original"
        local frame = { _msufPixelLayoutTemplateVisited = true, MSUFUnitKey = originalUnit,
            _msufElementApplyBatch = old, _msufActiveElements = { First = true } }
        local UF = { elements = {}, attachedFrames = { [frame] = true }, attachedFrameList = { frame },
            _msufApplyingSpec = old }
        local function Restored()
            assert(UF._msufApplyingSpec == old, mode .. ": global apply flag leaked")
            assert(frame._msufElementApplyBatch == old, "previous element batch flag changed")
            assert(frame.MSUFUnitKey == originalUnit, "scene enable check leaked its temporary unit key")
        end
        UF.elements.First = { Create = function() end, Apply = function() end, Enable = function() end }
        UF.ElementEnabled = function()
            assert(frame.MSUFUnitKey == "target", "scene did not use its stand-in unit")
            return true
        end
        UF.SyncRuntimeDriver = function() syncs = syncs + 1 end
        local ns = { ExportPublic = function() end }
        -- The two slices share the file's turn count, defined above the first slice.
        local env = setmetatable({ UF = UF, MSUF = ns, DEFAULT_APPLY_MASK = true, ONE_TURN = { true }, turnDepth = 0,
            elementOrder = { "First" }, scopedElementOrders = {}, table_remove = table.remove,
            PixelLayoutRegion = function() end, ApplyElementAllowed = function() return true end,
            FrameDisableElement = function(f, name) f._msufActiveElements[name] = nil end,
            ClearFrameEvents = function() end,
            dependentUnitParents = { targettarget = "target" },
            SyncGroupLifecycleDriver = function() end,
            Compiler = { AfterApply = function() end },
            SelectElementUpdate = function() return function() error("scene update ran") end end,
            GetUpdateKey = function(name) return "Update" .. name end,
            geterrorhandler = function() return function(message) error("unexpected report: " .. tostring(message)) end end,
        }, { __index = _G })
        env._G = env
        local boundary = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_Boundary.lua"))
        setfenv(boundary, env)
        boundary("test", ns)
        Load(detach, detachEnd, env)
        Load(scene, sceneEnd, env)
        if mode == "scene" then
            assert(UF.ApplySceneSpec(frame, {}, true, "single", "target"), "cold scene apply failed")
        else
            assert(UF.DetachFrame(frame), "cold detach failed")
        end
        Restored()
        assert(env.turnDepth == 0, "a finished turn left the turn count raised")
        if mode == "scene" then
            assert(frame._msufActiveElements.First == true and UF.attachedFrames[frame], "scene apply changed attachment")
        else
            assert(not UF.attachedFrames[frame] and #UF.attachedFrameList == 0, "detach retained attachment")
            assert(syncs == (old == true and 0 or 1), "detach driver sync count changed")
        end
        cases = cases + 1
    end
end
print("PASS uf_adjacent_apply_transaction: " .. cases .. " clean scene/detach cases")
