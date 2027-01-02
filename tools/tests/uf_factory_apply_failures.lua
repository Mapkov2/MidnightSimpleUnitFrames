-- <root> <client> [source fixture directory] [case filter]: real factory, core and Boundary.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2])
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local reports = {}
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    MenuWorld.ApplyCoreTocMetadata(h.world)
    MenuWorld.InstallNativeUnitInputs(h.world)
    h.env.MAX_BOSS_FRAMES = 5
    h.env.geterrorhandler = function()
        return function(message) reports[#reports + 1] = tostring(message) end
    end
    if arg[3] and arg[3] ~= "-" then
        local load = h.world.LoadFile
        function h.world:LoadFile(path, addon, namespace)
            local file = io.open(arg[3] .. "/" .. path:match("[^/]+$"), "rb")
            if not file then return load(self, path, addon, namespace) end
            local source = file:read("*a")
            file:close()
            local chunk = assert(loadstring(source, "@" .. path))
            setfenv(chunk, self.env)
            -- A fixture file that raises fails the test.
            chunk(addon, namespace)
            return true
        end
    end
    local load = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return load(self, addon, ...) end
    end
end })
local UF, Factory = h.UF, h.UF.Factory
assert(Factory.SpawnAll(), "clean factory spawn failed")
-- This world does not emulate Blizzard_AuraContainer; its startup diagnostic
-- does not prevent the real unit Health element from applying on Mainline/Forever.
for _, message in ipairs(reports) do
    assert(message == "MSUF Auras3: Blizzard_AuraContainer is not loaded: MISSING", message)
end
reports = {}
local target = assert(UF.frames.target)
local health = assert(UF.elements.Health)
local applyHealth = assert(health.Apply)
local visits, onTargetApply = {}, nil
health.Apply = function(frame, ...)
    visits[frame.MSUFUnitKey] = (visits[frame.MSUFUnitKey] or 0) + 1
    if frame == target and onTargetApply then
        local callback = onTargetApply
        onTargetApply = nil
        callback()
    end
    return applyHealth(frame, ...)
end
local flushes, commits, observers = 0, 0, 0
local flush = assert(UF.FlushDeferredRefreshes)
UF.FlushDeferredRefreshes = function(...)
    flushes = flushes + 1
    return flush(...)
end
assert(UF.RegisterDecorator("FactoryFailureTest", { OnVisualChanged = function(_, reason)
    if reason == "commit" then
        assert(UF.Surface.batch == false, "observer ran before EndBatch")
        commits = commits + 1
    end
end }))
local function FindUpvalue(fn, wanted)
    for i = 1, 60 do
        local name, value = debug.getupvalue(fn, i)
        if name == wanted then return value, i end
        if not name then break end
    end
end
-- Lua 5.1's lua_setupvalue puts its GC write barrier on the closure, not on the
-- upvalue cell that receives the value, so an otherwise unreferenced injected
-- function can be collected while installed. Keep every injection anchored.
local injected = {}
local function SetUpvalue(fn, index, value)
    injected[#injected + 1] = value
    return debug.setupvalue(fn, index, value)
end
local function Upvalue(fn, wanted)
    local value, index = FindUpvalue(fn, wanted)
    assert(value ~= nil, "missing upvalue " .. wanted)
    return value, index
end
-- The batch runs in ApplyBatch, an upvalue of Factory.Apply.
local applyBatch = FindUpvalue(Factory.Apply, "ApplyBatch") or Factory.Apply
local finishBatch = FindUpvalue(applyBatch, "FinishApplyBatch")
local flushBatch = finishBatch and Upvalue(finishBatch, "FlushApplyBatch") or Factory.Apply
local observe, observerIndex = Upvalue(flushBatch, "EnsureCooldownWidthObservers")
SetUpvalue(flushBatch, observerIndex, function(...)
    observers = observers + 1
    return observe(...)
end)
local function Closed(before)
    assert(UF.Surface.batch == false, "factory leaked the surface batch")
    assert(UF._msufApplyingSpec ~= true and target._msufElementApplyBatch ~= true, "element batch leaked")
    assert(flushes == before[1] + 1 and commits == before[2] + 1 and observers == before[3] + 1,
        "apply bypassed deferred flush, width observers or EndBatch observers")
end
local function Before() return { flushes, commits, observers } end
local passed = 0
-- A raise fails the test; arg[4] filters cases by name, arg[5] "trace" prints each name first.
local function Case(name, callback)
    if arg[4] and arg[4] ~= "-" and not name:find(arg[4], 1, true) then return end
    if arg[5] == "trace" then print("CASE " .. name) io.stdout:flush() end
    callback()
    onTargetApply = nil
    passed = passed + 1
end
-- The injected-raise cases (a failing element Apply, geometry, deferred flush, width observer or frame creation,
-- and the raising reporters) need the client's secureexecuterange; they are on the full-release list
-- (child-process M3/M4 or a Kit.Turns cut). The cases below run clean and keep their success asserts.

for _, mode in ipairs({ "all", "scoped", "spawn" }) do
    Case("element-" .. mode, function()
        local function Apply()
            if mode == "spawn" then return Factory.SpawnAll() end
            return UF.Apply(mode == "scoped" and "target" or nil)
        end
        visits = {}
        local before = Before()
        assert(Apply() == true, "clean factory apply failed")
        Closed(before)
        if mode ~= "scoped" then
            assert(visits.player and visits.targettarget, "factory stopped applying independent units")
        end
        assert(UF.spawned and UF.initialized, "apply changed frame-existence flags")
        local attempts = assert(visits.target)
        before = Before()
        assert(Apply() == true, "unchanged factory apply failed")
        Closed(before)
        assert(visits.target == attempts + 1 and target._msufElementApplyFailed == nil,
            "unchanged apply skipped the real frame")
    end)
end

Case("dirty", function()
    UF.pendingApply.target, UF.pendingApply.player = true, true
    local attempts = visits.target
    assert(UF.ApplyDirty() == true and UF.pendingApply.target == nil and UF.pendingApply.player == nil,
        "dirty flush failed or retained successful work")
    assert(visits.target == attempts + 1, "dirty flush skipped the frame")
end)

Case("pending-spawn", function()
    Factory.spawnPending, UF.pendingApply.target = true, true
    assert(UF.ApplyDirty() == true, "pending spawn failed")
    assert(not Factory.spawnPending and next(UF.pendingApply) == nil, "successful spawn retained pending work")
end)

Case("pending-spawn-new-work", function()
    Factory.spawnPending, UF.pendingApply.target = true, true
    onTargetApply = function() UF.MarkDirty("target") end
    assert(UF.Apply() and not Factory.spawnPending, "full apply did not complete spawn")
    assert(UF.pendingApply.target and UF.ApplyDirty() and not next(UF.pendingApply), "new work lost during spawn")
end)

for _, scope in ipairs({ "unit", "general" }) do
    for _, notify in ipairs({ false, true }) do
        Case("queue-" .. scope .. "-" .. tostring(notify), function()
            local service = assert(h.core.ApplyService)
            local options = { notify = notify, applyUnit = true, preview = false }
            if scope == "unit" then service.RequestUnit("target", "factory apply", options)
            else service.RequestGeneral("factory apply", options) end
            local attempts = visits.target or 0
            service.Flush()
            assert(visits.target == attempts + 1 and not target._msufElementApplyFailed,
                "queued apply did not reach the real element")
            service.Flush()
            assert(visits.target == attempts + 1, "successful queue retained completed factory work")
        end)
    end
end

Case("not-applicable", function()
    local one = Upvalue(applyBatch, "ApplyOne")
    assert(one("unmanaged", { config = UF.Config }) == nil, "unmanaged unit must be not applicable")
    assert(UF.Apply("unmanaged") == true, "unmanaged unit failed the factory apply")
    if flavor == "Vanilla" then
        assert(not UF.frames.focus and not UF.IsManagedUnit("focus"), "Vanilla unexpectedly created focus")
        assert(one("focus", { config = UF.Config }) == nil, "unsupported focus must be not applicable")
        assert(Factory.SpawnAll() == true and UF.Apply() == true and UF.Apply("focus") == true,
            "absent Vanilla focus failed the factory batch")
        assert(not UF.frames.focus, "Vanilla apply created unsupported focus")
    end
end)

for _, dependency in ipairs({ "ApplySize", "ApplyPosition" }) do
    Case("geometry-false-" .. dependency, function()
        local one = Upvalue(applyBatch, "ApplyOne")
        local run = FindUpvalue(one, "RunApplyOne") or one
        local frameApply = Upvalue(run, "ApplyFrame")
        local original, index = Upvalue(frameApply, dependency)
        local before = Before()
        -- A refusal (false, no raise) at the real cold geometry dependency, keeping the
        -- actual factory loop, ApplyFrame and batch finalization in place.
        SetUpvalue(frameApply, index, function(frame, ...)
            if frame == target then return false end
            return original(frame, ...)
        end)
        local result = UF.Apply()
        SetUpvalue(frameApply, index, original)
        assert(result == false, dependency .. " refusal was hidden")
        Closed(before)
        assert(UF.Apply() == true, dependency .. " retry failed")
    end)
end

Case("targeted-refresh", function()
    visits = {}
    assert(UF.RefreshElements(nil, { "Health" }, "outer refresh") == true, "targeted refresh failed")
    assert(visits.player and visits.targettarget, "targeted refresh stopped independent frames")
    assert(UF.RefreshElements("unmanaged", { "Health" }) == nil, "unmanaged refresh is not no-work")
    assert(UF.RefreshElements("target", {}) == nil, "empty selection is not no-work")
    assert(UF.RefreshElements("target", { "Health" }) == true, "unchanged targeted refresh failed")
    assert(UF.FlushDeferredRefreshes() ~= false, "deferred refreshes did not finish")
end)

for _, global in ipairs({ false, true }) do
    Case("real-combat-drain-" .. tostring(global), function()
        h:EnterCombat()
        local unit
        if not global then unit = "target" end
        assert(UF.RefreshElements(unit, { "Health" }, "combat outer refresh") == false)
        local key = global and "*" or "target"
        local entry = assert(UF.pendingElementRefreshes[key])
        assert(entry.names.Health and entry.reason == "combat outer refresh")
        visits = {}
        h:LeaveCombat()
        assert(visits.target and not target._msufElementApplyFailed, "real regen drain skipped the frame")
        assert(next(UF.pendingElementRefreshes) == nil, "successful real drain retained job")
        assert(UF.FlushDeferredRefreshes() == nil, "empty drain is not no-work")
    end)
end

Case("factory-real-drain", function()
    h:EnterCombat()
    UF.RefreshElements("target", { "Health" }, "factory drain")
    h.widgets:SetCombat(false)
    local attempts = visits.target
    assert(UF.Apply("player") == true and visits.target == attempts + 1, "factory drain failed")
    assert(not UF.pendingElementRefreshes.target)
    h:LeaveCombat()
end)

Case("drain-reentrant-factory", function()
    h:EnterCombat()
    UF.RefreshElements("target", { "Health" }, "nested drain")
    local nested = false
    onTargetApply = function()
        nested = true
        assert(UF.Apply("player"))
    end
    h:LeaveCombat()
    assert(nested and not UF.pendingElementRefreshes.target and not target._msufElementApplyFailed,
        "nested factory apply broke the outer drain")
end)

Case("drain-reentrant-selection", function()
    h:EnterCombat()
    UF.RefreshElements("target", { "Health" }, "old selection")
    onTargetApply = function()
        h.widgets:SetCombat(true)
        UF.RefreshElements("target", { "Borders" }, "new selection")
        h.widgets:SetCombat(false)
    end
    h:LeaveCombat()
    local entry = assert(UF.pendingElementRefreshes.target, "older success consumed reentrant selection")
    assert(entry.names.Borders and entry.reason == "new selection", "reentrant selection lost names/reason")
    local attempts = visits.target
    h:Event("PLAYER_REGEN_ENABLED")
    assert(visits.target > attempts and not UF.pendingElementRefreshes.target, "reentrant selection retry failed")
end)

Case("variant-off", function()
    local one = Upvalue(applyBatch, "ApplyOne")
    local variants = assert(h.core.ProfileVariants)
    local switches = variants.SwitchesUnitFrame
    local spec = assert(UF.Config.GetSpec("target"))
    local enabled, attempts = spec.enabled, visits.target
    variants.SwitchesUnitFrame = function(key) return key == "target" end
    spec.enabled = false
    local result = one("target", { config = UF.Config })
    local aggregate = UF.Apply("target")
    local held = target._msufVariantOff
    spec.enabled, variants.SwitchesUnitFrame = enabled, switches
    assert(result == nil and aggregate == true and held == true, "variant-off frame counted as a failure")
    assert(visits.target == attempts, "variant-off frame applied live elements")
    assert(UF.Apply("target") == true and not target._msufVariantOff, "variant-on retry failed")
end)

Case("disabled", function()
    local one = Upvalue(applyBatch, "ApplyOne")
    local spec = assert(UF.Config.GetSpec("target"))
    local enabled, width, height = spec.enabled, spec.width, spec.height
    local frameWidth, frameHeight = target:GetWidth(), target:GetHeight()
    local point, relativePoint, x, y = spec.point, spec.relativePoint, spec.x, spec.y
    target:SetSize(0, 0)
    target._msufWidth, target._msufHeight, target._msufPoint = nil, nil, nil
    spec.enabled = false
    local result = one("target", { config = UF.Config })
    local aggregate = UF.Apply("target")
    assert(target:GetWidth() == (tonumber(width) or 220) and target:GetHeight() == (tonumber(height) or 34),
        "disabled frame did not keep its configured size for dependent anchors")
    assert(target._msufPoint == (point or "CENTER")
        and target._msufX == (tonumber(x) or 0) and target._msufY == (tonumber(y) or 0),
        "disabled frame did not keep its configured position for dependent anchors")
    spec.enabled, spec.width, spec.height = enabled, width, height
    spec.point, spec.relativePoint, spec.x, spec.y = point, relativePoint, x, y
    target:SetSize(frameWidth, frameHeight)
    assert(result == nil and aggregate == true and target._msufDisabledByConfig == true,
        "disabled frame counted as a failure")
    assert(one("target", { config = UF.Config }) == nil and UF.Apply("target") == true,
        "frame awaiting re-enable reload counted as a failure")
end)

Case("disabled-position-failure", function()
    local one = Upvalue(applyBatch, "ApplyOne")
    local applyFrame, frameIndex = Upvalue(one, "ApplyFrame")
    local applyPosition, positionIndex = Upvalue(applyFrame, "ApplyPosition")
    local spec = assert(UF.Config.GetSpec("target"))
    local enabled = spec.enabled
    SetUpvalue(applyFrame, positionIndex, function() return false end)
    spec.enabled = false
    local result = one("target", { config = UF.Config })
    SetUpvalue(applyFrame, positionIndex, applyPosition)
    spec.enabled = enabled
    assert(result == nil and target._msufDisabledByConfig == true and not target:IsShown(),
        "a layout-position failure prevented the disabled frame from being hidden")
    assert(frameIndex ~= nil, "missing ApplyFrame closure index")
end)

-- Last: the final step leaves the player frame waiting for a reload.
Case("player-totems", function()
    local env, service, variants = h.env, h.core.ApplyService, h.core.ProfileVariants
    local player, conf, gameplay = UF.frames.player, env.MSUF_DB.player, env.MSUF_DB.gameplay
    local switches = variants.SwitchesUnitFrame
    local blizzard = env.CreateFrame("Frame", nil, env.UIParent)
    local totems = env.CreateFrame("Frame", "TotemFrame", blizzard)
    totems:SetPoint("TOPRIGHT", blizzard, "BOTTOMRIGHT", 0, 20)
    totems:Hide()
    function totems:Layout() end
    function totems:Update() self:Show() end
    local reads, moves = 0, 0
    local getParent, setParent = totems.GetParent, totems.SetParent
    function totems:GetParent() reads = reads + 1 return getParent(self) end
    function totems:SetParent(parent) moves = moves + 1 return setParent(self, parent) end
    env.TotemFrame = totems
    local function Queue(enabled)
        conf.enabled = enabled
        service.RequestUnit("player", "MSUF2_FRAME_ENABLED", { notify = true, preview = false })
        service.Flush()
    end
    local function Holder(expected, label) assert(getParent(totems) == expected, label) end
    variants.SwitchesUnitFrame = function(key) return key == "player" end
    gameplay.enablePlayerTotems, gameplay.playerTotemsAnchor = true, "player"
    Queue(false)
    h.core.MSUF_ApplyGameplayVisuals()
    assert(player._msufVariantOff)
    Holder(blizzard, "the disabled player frame took the totems")
    Queue(true)
    assert(not player._msufVariantOff and not player._msufDisabledByConfig)
    h:EnterCombat()
    totems:Update()
    Holder(player, "the first fight's totems stayed on Blizzard's frame")
    h:LeaveCombat()
    reads, moves = 0, 0
    Queue(true)
    assert(reads == 0 and moves == 0, "an unrelated player change checked the totems again")
    Queue(false)
    Holder(blizzard, "the totems stayed on the player frame that was turned off")
    assert(moves == 1, "the release moved the totems " .. moves .. " times")
    -- A refused activation leaves the frame off and the totems where they are. The factory's own retry brings both, without a flush.
    local one = Upvalue(applyBatch, "ApplyOne")
    local frameApply = Upvalue(FindUpvalue(one, "RunApplyOne") or one, "ApplyFrame")
    local applyPosition, positionIndex = Upvalue(frameApply, "ApplyPosition")
    for _, retry in ipairs({ UF.ApplyDirty, service.Flush }) do
        reads, moves = 0, 0
        SetUpvalue(frameApply, positionIndex, function(frame, ...)
            if frame == player then return false end
            return applyPosition(frame, ...)
        end)
        Queue(true)
        assert(player._msufVariantOff and not player:IsShown())
        Holder(blizzard, "a refused activation took the totems")
        totems:Update()
        Holder(blizzard, "a totem change gave the totems to the refused frame")
        retry()
        Holder(blizzard, "a refused retry took the totems")
        assert(moves == 0)
        SetUpvalue(frameApply, positionIndex, applyPosition)
        retry()
        assert(not player._msufVariantOff)
        Holder(player, "the retried activation left the totems on Blizzard's frame")
        assert(moves == 1, "the retry moved the totems " .. moves .. " times")
        Queue(false)
        Holder(blizzard, "the totems stayed after the retried frame went off")
    end
    gameplay.playerTotemsAnchor = "none"
    h.core.MSUF_ApplyGameplayVisuals()
    reads, moves = 0, 0
    Queue(true)
    Queue(false)
    assert(reads == 0 and moves == 0, "totems with their own anchor followed the player frame")
    gameplay.playerTotemsAnchor = "player"
    h.core.MSUF_ApplyGameplayVisuals()
    Holder(blizzard, "the totems joined a player frame that is off")
    moves = 1
    h:EnterCombat()
    Queue(true)
    assert(moves == 1, "a queued change moved the totems in combat")
    h:LeaveCombat()
    h:RunDeferred(40)
    Holder(player, "the change queued in combat did not reach the totems")
    gameplay.enablePlayerTotems = false
    h.core.MSUF_ApplyGameplayVisuals()
    Holder(blizzard, "the totems kept their place with the setting off")
    reads, moves = 0, 0
    Queue(false)
    Queue(true)
    assert(reads == 0 and moves == 0, "the setting is off but the totems were checked")
    gameplay.enablePlayerTotems = true
    h.core.MSUF_ApplyGameplayVisuals()
    variants.SwitchesUnitFrame = switches
    Queue(false)
    assert(player._msufDisabledByConfig)
    Holder(blizzard, "the totems stayed on the detached player frame")
    Queue(true)
    assert(player._msufDisabledByConfig)
    Holder(blizzard, "a player frame that waits for a reload took the totems")
    assert(#h.violations == 0, "protected writes")
end)

health.Apply = applyHealth
assert(#reports == 0, "unexpected report: " .. tostring(reports[1]))
print("PASS uf_factory_apply_failures: " .. flavor .. ", " .. passed .. " real factory apply/retry cases")
