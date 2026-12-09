-- menu_lazy_defer_open_smoke.lua <repoRoot> [flavor]
--
-- b:LazyCollapsibleSection with opts.deferOpen on the real Menu2 shell: the
-- click frame builds no open deferred body, later visible frames build them one
-- each in page order, a hidden page or the combat lock pauses the queue, an
-- explicit request (exact search) builds at once, a replaced page builds
-- nothing, a section focus waits for the queue, and the finished layout equals
-- an eager build. One frame = the queue frame's OnUpdate when its parent chain
-- is shown (the client's rule), then the due timers.
--
-- Plain Lua 5.1, repo root as arg 1.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()

local function Check(condition, message)
    if not condition then error("menu_lazy_defer_open_smoke: " .. message, 2) end
    return condition
end

local mw = MenuWorld.Open(root, flavor)
local M = mw.M
local W = M.Widgets
local KEY = "smoke_defer_open"
local NAMES = { "a", "b", "c", "d", "closed", "plain" }
local defer = true
local ctx, builder, sections, order

local function Content(name, rows)
    return function(body)
        order[#order + 1] = name
        body._msuf2CursorY = -40 * rows
        builder:FinishSection(body)
    end
end
M.RegisterPage(KEY, { title = "Defer open smoke", build = function(pageCtx)
    ctx, builder, sections, order = pageCtx, W.PageBuilder(pageCtx), {}, {}
    local opts = defer and { deferOpen = true } or nil
    for i = 1, 4 do
        local name = NAMES[i]
        sections[name] = builder:LazyCollapsibleSection("smoke_" .. name, name, 120, true, Content(name, i + 1), opts)
    end
    sections.closed = builder:LazyCollapsibleSection("smoke_closed", "closed", 120, false, Content("closed", 2), opts)
    -- A section without the option on the same page builds as it always did.
    sections.plain = builder:LazyCollapsibleSection("smoke_plain", "plain", 120, true, Content("plain", 2))
end })

local function Built() return table.concat(order, ",") end
local function ChainShown(frame)
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
end
local function Tick()
    mw.world.widgets:AdvanceTime(0.016)
    local frame = ctx._msuf2OpenSectionFrame
    if frame and ChainShown(frame) then frame:GetScript("OnUpdate")(frame, 0.016) end
    mw:RunTimers()
end
local function Rebuild()
    mw:Select("home")
    M.InvalidatePage(KEY)
    mw:Select(KEY)
end
local function Layout()
    local parts = { tostring(builder.y), tostring(M.cache[KEY].height) }
    for _, name in ipairs(NAMES) do
        local entry = sections[name]._msuf2CollapsibleEntry
        parts[#parts + 1] = string.format("%s:%s:%s:%s", name, tostring(entry._msuf2RelayoutY),
            tostring(entry._msuf2RelayoutH), tostring(entry._msuf2RelayoutOpen))
    end
    return table.concat(parts, " ")
end

-- The eager reference: the same page without the option.
defer = false
mw:Select(KEY)
Check(Built() == "a,b,c,d,plain" and not ctx._msuf2OpenSectionFrame, "a page without deferOpen changed: " .. Built())
local eagerLayout = Layout()

-- Click frame: only the section without the option builds; the shell is there.
defer = true
Rebuild()
Check(Built() == "plain", "the click frame built an open deferred body: " .. Built())
Check(sections.a._msuf2CollapsibleEntry.header, "a deferred section has no header in the click frame")
local frame = Check(ctx._msuf2OpenSectionFrame, "no open-section queue")
Check(frame:GetParent() == ctx.wrapper and frame:IsShown(), "the queue frame is not a shown child of the page wrapper")
-- The client fires OnShow when the page shows the queue; an OnUpdate in that same game frame builds nothing.
MenuWorld.FireVisibilityScripts(frame)
frame:Hide()
frame:Show()
frame:GetScript("OnUpdate")(frame, 0.016)
Check(Built() == "plain", "an OnUpdate in the game frame that showed the queue built a body: " .. Built())

-- Next frames: one body each, in page order.
Tick()
Check(Built() == "plain,a", "the first frame did not build exactly the first body: " .. Built())

-- A hidden page builds nothing and continues on its next show.
mw:Select("home")
for _ = 1, 3 do Tick() end
Check(Built() == "plain,a", "a hidden page built: " .. Built())
mw:Select(KEY)
Check(Built() == "plain,a", "showing the page again built inline: " .. Built())
Tick()
Check(Built() == "plain,a,b", "the queue did not continue on show: " .. Built())

-- Combat lock: no frame and no explicit request builds; a refresh resumes.
local locked = M.IsConfigCombatLocked
M.IsConfigCombatLocked = function() return true end
Check(not W.EnsureSectionContent(sections.d), "an explicit request built under the combat lock")
Tick()
Check(Built() == "plain,a,b" and not frame:IsShown(), "the combat lock built a body or kept the queue running")
M.IsConfigCombatLocked = locked
local cEntry = sections.c._msuf2CollapsibleEntry
cEntry._msuf2RefreshState(cEntry)
Check(frame:IsShown() and Built() == "plain,a,b", "a refresh after combat did not resume the queue")

-- Exact search into a deferred section: built at once, the bodies above it first.
Check(W.EnsureSectionContent(sections.d), "the exact search target was not built")
Check(Built() == "plain,a,b,c,d" and not frame:IsShown(), "the exact search left bodies queued: " .. Built())
Tick()
Check(Built() == "plain,a,b,c,d", "a closed section or a built body was built again: " .. Built())
Check(Layout() == eagerLayout, "the finished layout differs from an eager build:\n" .. Layout() .. "\n" .. eagerLayout)

-- A section focus waits for the queue before it scrolls and flashes.
Rebuild()
local dEntry = sections.d._msuf2CollapsibleEntry
Check(W.FocusCollapsibleSection(sections.d), "focus failed")
mw:RunTimers()
Check(not dEntry._msuf2FocusFlash and ctx._msuf2OpenSectionFrame.afterLayout, "the focus finished before the queue")
for _ = 1, 4 do Tick() end
Check(Built() == "plain,a,b,c,d" and dEntry._msuf2FocusFlash, "the focus did not finish after the queue: " .. Built())
Check(Layout() == eagerLayout, "the finished layout differs from an eager build after a focus")

-- A replaced page: the old queue builds nothing.
Rebuild()
local oldFrame, oldOrder = ctx._msuf2OpenSectionFrame, order
Rebuild()
for _ = 1, 4 do oldFrame:GetScript("OnUpdate")(oldFrame, 0.016) end
Check(table.concat(oldOrder, ",") == "plain", "a replaced page built a body: " .. table.concat(oldOrder, ","))

print("menu_lazy_defer_open_smoke " .. flavor .. ": click frame, frame order, hidden page, combat, exact search, focus, "
    .. "replaced page and eager layout parity passed")
