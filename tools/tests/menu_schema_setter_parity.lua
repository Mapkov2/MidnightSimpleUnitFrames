-- Differential replay of every converted declaration against its frozen hand setter.
-- Usage: lua menu_schema_setter_parity.lua <root> <Mainline|Vanilla|TBC|Mists|Forever>
io.stdout:setvbuf("no")
local root, flavor = assert(arg[1]), assert(arg[2])
root = root:gsub("\\", "/"):gsub("/$", "")
local reportDirectory = os.getenv("MSUF_SCHEMA_SETTER_REPORT_DIR") or os.getenv("TEMP") or os.getenv("TMPDIR") or "/tmp"
local Capture, Restore, Matches, Snapshot, VisitWrites = assert(loadfile(root .. "/tools/tests/menu_schema_setter_parity_compare.lua"))()
local fixtures = assert(loadfile(root .. "/tools/tests/menu_schema_setter_legacy.lua"))()
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local function Read(path)
    local file = assert(io.open(path, "rb"))
    local source = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return source
end
local type, pairs, next = type, pairs, next
local function Copy(value, seen)
    if not seen then
        if type(value) ~= "table" then return value end
        seen = {}
    end
    if seen[value] then return seen[value] end
    local out = {}
    seen[value] = out
    for key, item in pairs(value) do
        if type(item) == "table" then out[key] = Copy(item, seen)
        else out[key] = item end
    end
    return out
end
local function Replace(dst, src)
    for key in next, dst do if src[key] == nil then dst[key] = nil end end
    for key, value in next, src do
        local current = dst[key]
        if current ~= value then
            if type(value) == "table" then
                if type(current) ~= "table" then dst[key] = {} end
                Replace(dst[key], value)
            else dst[key] = value end
        end
    end
end
local function Equal(a, b, path)
    local kind = type(a)
    if kind ~= type(b) then return false, (path or "") .. " types" end
    if kind ~= "table" then
        if a == b then return true end
        return false, (path or "") .. " values " .. tostring(a) .. " / " .. tostring(b)
    end
    for key, value in pairs(a) do
        local other = b[key]
        if type(value) == "table" then
            local ok, why = Equal(value, other)
            if not ok then return false, (path or "") .. "." .. tostring(key) .. why end
        elseif value ~= other then
            local why = " types"
            if type(value) == type(other) then why = " values " .. tostring(value) .. " / " .. tostring(other) end
            return false, (path or "") .. "." .. tostring(key) .. why
        end
    end
    for key in pairs(b) do
        if a[key] == nil then return false, (path or "") .. "." .. tostring(key) .. " extra" end
    end
    return true
end
-- Compare metadata unchanged, and compare the full profile through the frozen
-- baseline delta. The live branch needs no second allocated delta on success.
local function EqualOutcome(baseline, frozen, actual)
    local expectedProfile, actualProfile = frozen.profile, actual.profile
    frozen.profile, actual.profile = nil, nil
    local profileSame, profileWhy = Matches(baseline, expectedProfile, actualProfile)
    local same, why = Equal(frozen, actual)
    frozen.profile, actual.profile = expectedProfile, actualProfile
    if not profileSame then return false, ".profile" .. tostring(profileWhy) end
    return same, why
end
local policies, controls, seenFixtures, loaded = {}, {}, {}, {}
local customControls = {}
local customMissing = {}
local sectionPolicies, sectionResetChecks, sectionWatched = {}, 0, false
local legacy, watching, combat, setterCalls = false, false, false, 0
local combatGateRead
local function Rewrite(source, path)
    return (source:gsub("([%w_.]*write)%s*=%s*(%b{})(%s*,?%s*)%-%-%[%[schema setter: ([%w.]+)%]%]",
        function(lhs, policy, separator, id)
            local fixture = assert(fixtures[id], "unfrozen policy " .. id)
            assert(path:sub(-#fixture.path) == fixture.path, "fixture moved " .. id)
            loaded[id] = true
            local setter = assert(fixture.source:match("=%s*(function.*)"))
            return lhs .. " = __SchemaSetterPolicy(" .. policy .. ", " .. setter .. ", " .. string.format("%q", id) .. ")"
                .. separator
        end))
end
local mw = MenuWorld.Open(root, flavor, { clientScriptBindings = true, beforeCore = function(world)
    -- Text previews call native numeric formatters, whose generic world stub
    -- returns opaque tables. Supply finite-number strings before capture.
    local function NativeNumber(value)
        assert(type(value) == "number" and value == value and value - value == 0, "non-finite native format input")
        return string.format("%g", value)
    end
    world.env.AbbreviateNumbers, world.env.AbbreviateLargeNumbers = NativeNumber, NativeNumber
    world.env.BreakUpLargeNumbers = NativeNumber
    -- Exercise the conditional Classic PetXP provider; the base menu world
    -- omits its optional native API, causing that real module to return early.
    if world.client.isClassic then world.env.GetPetExperience = function() return 25, 100 end end
    if not world.client.isForever then return end
    -- Forever has no legacy global GetSpecialization. The shared world's
    -- unknown-global stub is callable and returns an opaque table instead.
    local meta = getmetatable(world.env)
    local lookup = meta.__index
    meta.__index = function(env, key)
        if key == "GetSpecialization" then return nil end
        return lookup(env, key)
    end
end, beforeOptions = function(world)
    if world.core.Client.IsForever then
        assert(world.core.Specialization.GetSpecialization == nil, "Forever captured a specialization stub")
    end
    world.core.FirstLoad6.deferredThisSession = true
    world.core.Public.IsConfigCombatLocked = function()
        if combat then combatGateRead = true end
        return combat
    end
    world.env.__SchemaSetterPolicy = function(policy, setter, id)
        policies[policy] = { setter = setter, id = id }
        return policy
    end
    local load = world.LoadFile
    function world:LoadFile(path, addon, namespace)
        local source = path:find("/Shell/Menu2/", 1, true) and Rewrite(Read(path), path)
        local ok, message
        if source then
            local chunk = assert(loadstring(source, "@" .. path))
            setfenv(chunk, self.env)
            ok, message = pcall(chunk, addon, namespace)
        else ok, message = load(self, path, addon, namespace) end
        if ok and not watching and self.core.MSUF2 and self.core.MSUF2.ControlSchema then
            watching = true
            local M = self.core.MSUF2
            local schema, bind = M.ControlSchema, M.ControlSchema.Bind
            local custom = schema.Custom
            schema.Custom = function(widget, spec)
                local result = custom(widget, spec)
                if spec.set and spec.get and not spec.write then customControls[widget] = spec end
                if spec._parityFrozen then
                    controls[#controls + 1] = { widget = widget, spec = spec, frozen = spec._parityFrozen,
                        page = M.activeKey, command = true }
                    seenFixtures[spec._parityFrozen.id] = true
                elseif spec.set and not spec.write and not spec.customSetReason then
                    local info = debug.getinfo(spec.set, "S")
                    customMissing[spec.id] = info.short_src .. ":" .. info.linedefined
                end
                return result
            end
            local setter = assert(schema.Setter, "schema-derived setter missing (red baseline)")
            schema.Setter = function(spec)
                local derived = setter(spec)
                local frozen = policies[spec.write]
                if not frozen then return derived end
                spec._parityFrozen = frozen
                return function(...)
                    setterCalls = setterCalls + 1
                    if legacy then return frozen.setter(...) end
                    return derived(...)
                end
            end
            schema.Bind = function(ctx, widget, spec)
                local frozen = policies[spec.write]
                local result = bind(ctx, widget, spec)
                if spec.set and spec.get and not spec.write then customControls[widget] = spec end
                frozen = frozen or spec._parityFrozen
                if frozen then
                    controls[#controls + 1] = { widget = widget, spec = spec, frozen = frozen, page = ctx.key }
                    seenFixtures[frozen.id] = true
                elseif spec.set and not spec.write and not spec.customSetReason then
                    local info = debug.getinfo(spec.set, "S")
                    customMissing[spec.id] = info.short_src .. ":" .. info.linedefined
                end
                return result
            end
            local registerVirtual = M.RegisterVirtualRuntimeControl
            M.RegisterVirtualRuntimeControl = function(meta, ...)
                local command = meta.command
                local policy = command and command.write and policies[command.write]
                if policy and policy.id == "H4.UnitStatusSection.2" then
                    -- The expanded native row normally owns this catalog ID.
                    -- Exercise the genuine virtual fallback binding as well.
                    schema.Custom({ _msuf2VirtualRuntimeControl = true }, {
                        id = meta.controlId .. ".virtual-fallback", kind = meta.kind,
                        scope = meta.pageKey or "virtual", applyDomain = "virtual", meta = meta, settingPath = meta.settingKey })
                end
                return registerVirtual(meta, ...)
            end
        end
        local shared = self.core.MSUF2 and self.core.MSUF2.UnitSectionsShared
        if ok and not sectionWatched and shared and shared.AttachSectionUX then
            sectionWatched = true
            local attach = shared.AttachSectionUX
            shared.AttachSectionUX = function(ctx, opts)
                local result = attach(ctx, opts)
                for id, policy in pairs(opts.sections) do
                    local section = ctx.entry.sections and ctx.entry.sections[id]
                    local entry = section and section._msuf2CollapsibleEntry
                    if entry then sectionPolicies[entry] = { opts = opts, policy = policy } end
                end
                return result
            end
        end
        return ok, message
    end
end })
local M, env = mw.M, mw.env
if mw.core.Client.IsForever then assert(env.GetSpecialization == nil, "Forever legacy specialization fixture drift") end
M.ShowHistoryFeedback, M.ShowStatusFeedback = function() end, function() end
-- Match the section-parity harness: the codec-free world uses its normalized
-- initial profile as a deterministic factory, shared by both reset branches.
local resetFixture = Copy(M.EnsureDB())
mw.core.MSUF_CreateFactoryDefaultProfile = function() return Copy(resetFixture) end
-- The shared headless scene does not supply the optional bar override record.
-- Isolate setter parity from that unrelated scene composition boundary.
local sceneStatic = M.ClassPowerPreview.SceneStatic
M.ClassPowerPreview.SceneStatic = function(sample, ...)
    sample.bars = sample.bars or {}
    return sceneStatic(sample, ...)
end
env.InCombatLockdown = function() return combat end
env.UnitAffectingCombat = function() return combat end
local pages = {}
for _, registry in ipairs({ M.pages, M.editorSources }) do
    for key in pairs(registry) do pages[#pages + 1] = key end
end
table.sort(pages)
for _, key in ipairs(pages) do
    if M.editorSources[key] then
        assert(M.BuildPageEntry(key, true), key .. ": source refused")
    else
        assert(mw:Select(key), key .. ": selection refused")
    end
    local entry = assert(M.cache[key])
    -- Use the real section policy before expanding lazy bodies. Test both the
    -- existing record and an absent key against the exact former raw-key loop.
    for _, section in pairs(entry.sections or {}) do
        local disclosure = section._msuf2CollapsibleEntry
        local owner = disclosure and sectionPolicies[disclosure]
        if owner then
            local shared, opts = M.UnitSectionsShared, owner.opts
            local scope = opts.scope()
            local conf, defaults = opts.conf(scope), opts.defaults(scope)
            if defaults then
                local keys = shared.SectionFieldKeys(owner.policy, conf, defaults)
                for sparse = 1, 2 do
                    local before = Copy(conf)
                    if sparse == 2 and keys[1] then conf[keys[1]] = nil end
                    local expected = Copy(conf)
                    for _, field in ipairs(keys) do expected[field] = Copy(defaults[field]) end
                    shared.RestoreSectionValues(disclosure, keys, conf, defaults, true)
                    local same, why = Equal(conf, expected)
                    assert(same, key .. ": lazy/sparse section reset " .. tostring(why))
                    Replace(conf, before)
                    sectionResetChecks = sectionResetChecks + 1
                end
            end
        end
    end
    for _ = 1, 3 do
        for _, section in pairs(entry.sections or {}) do
            local disclosure = section._msuf2CollapsibleEntry
            if disclosure then
                if disclosure._msuf2EnsureContent then disclosure._msuf2EnsureContent() end
                disclosure.SetOpenImmediate(true)
            end
        end
        mw:RunTimers()
    end
    assert(not entry._msuf2BuildIncomplete, key .. ": incomplete page")
end
-- The non-default Colors categories build lazily from their existing host.
assert(mw:Select("opt_colors"))
for _, section in ipairs({ "colors_auras", "colors_castbar", "colors_class_power" }) do
    M.ColorsEnsureCategoryBuilt(section)
end
for _, section in pairs(M.cache.opt_colors.sections or {}) do
    local disclosure = section._msuf2CollapsibleEntry
    if disclosure then
        if disclosure._msuf2EnsureContent then disclosure._msuf2EnsureContent() end
        disclosure.SetOpenImmediate(true)
    end
end
mw:RunTimers()
-- Build the finite Custom Aura tools as real page-owned declarations. Their
-- positional controls are otherwise absent from a default unit page's first view.
for _, unit in ipairs({ "player", "target" }) do
    local key = "uf_" .. unit
    local entry = M.cache[key]
    local ctx = M.CreateContext(key, entry.wrapper, entry)
    for index = 1, 4 do
        for _, tool in ipairs({ "filters", "layout", "appearance", "effect", "behavior", "setup", "whitelist" }) do
            local builder = M.Widgets.PageBuilder(ctx)
            M.BuildAuras3CompactCustomWorkspace(ctx, builder, unit, index, tool)
        end
    end
end
M.gfScope = "party"
M.gfAuraLaneSelection.party = "externals"
M.gfAuraToolSelection.party.externals = "layout"
assert(M.BuildPageEntry("gf_auras", true))
assert(not M.cache.gf_auras._msuf2BuildIncomplete, "external filter view incomplete")
-- These exported factories currently have no page consumer. Exercise their real
-- declaration/binding seam so their conversion cannot escape the differential.
do
    local ctx = { key = "gameplay", refreshers = {}, entry = M.cache.gameplay }
    M.AdvancedPage.BindTableDropdown(ctx, M.frame, "Choice fixture", { { value = "none", text = "None" },
        { value = "player", text = "Player" } }, 220, M.AdvancedPage.Gameplay, "combatTimerAnchor", "none", nil,
        { controlId = "setter.fixture.table.choice", settingKey = "gameplay.combatTimerAnchor" })
    local row = { "dropdown", "rangeFadeLayerMode", "frame", { "Scope fixture",
        { { value = "frame", text = "Frame" }, { value = "health", text = "Health" } }, 220 }, binding = "scopeValue" }
    M.ControlSchema.Build({ key = "gf_layout", refreshers = {}, entry = M.cache.gf_layout }, M.frame, { row },
        M.ControlSchema.GroupOptions())
end
-- Retired command metadata has no live execution route. Replay its real lexical
-- writer declaration directly; native drag rows keep their existing SaveOrder.
do
    local found
    for _, entry in pairs(M.cache) do
        for _, widget in ipairs(entry.searchWidgets or {}) do
            local meta = widget._msuf2SearchMeta
            local command = meta and meta.command
            local frozen = command and command.write and policies[command.write]
            if frozen and frozen.id == "H4.Group.RoleOrder" and not found then
                found = true
                local owner = { _msuf2VirtualRuntimeControl = true }
                local spec = { id = meta.controlId .. ".declaration-fixture", kind = "dragrow", scope = "group",
                    applyDomain = "rebuild", setting = M.ControlSchema.Family(meta.searchSettingKeys), meta = meta,
                    get = command.get, write = command.write, owner = owner }
                spec.set = M.ControlSchema.Setter(spec)
                M.ControlSchema.Custom(owner, spec)
                controls[#controls].declarationOnly = true
            end
        end
    end
    assert(found, "role order writer declaration not built")
end
local missingSource = {}
for id in pairs(fixtures) do
    if (id:match("^H4%.") or id:match("^J5%.")) and not loaded[id] then missingSource[#missingSource + 1] = id end
end
table.sort(missingSource)
assert(#missingSource == 0, "new derived policies missing from source: " .. table.concat(missingSource, ", "))
assert(#controls > 100, "too few converted controls: " .. #controls)
assert(sectionResetChecks > 20, "real lazy/sparse section policies were not exercised")
if arg[3] == "--inventory-only" then
    local ids = {}
    for id in pairs(loaded) do if not seenFixtures[id] then ids[#ids + 1] = id end end
    table.sort(ids)
    print("unbuilt " .. flavor .. ": " .. table.concat(ids, ", "))
    local file = assert(io.open(reportDirectory .. "/f3-custom-missing-" .. flavor .. ".txt", "wb"))
    for id, where in pairs(customMissing) do file:write(id, " ", where, "\n") end
    file:close()
    return
end
local function Candidates(control)
    local spec, widget = control.spec, control.widget
    if control.command and spec.scopeOwner and spec.write then
        local values = {}
        for _, item in ipairs(spec.values) do values[#values + 1] = item.value end
        return values
    end
    if control.command then
        local kind = spec.meta and spec.meta.command and spec.meta.command.kind
        if kind == "textinput" then return { "17", "not-a-number" } end
        if control.frozen.id == "H4.Group.RoleOrder" then
            return { "HEALER,TANK,DAMAGER", " ranged , tank , healer ", "TANK,TANK,DAMAGER", "bad" }
        end
        return { true }
    end
    local current = widget._msuf2CommandAction.get()
    if spec.kind == "toggle" then return { not current } end
    if spec.kind == "slider" then
        local range = assert(spec.range)
        return { range[1], range[2] }
    end
    if spec.kind == "textinput" then return { "", " / ", { nilCommit = true } } end
    if spec.kind == "segment" then
        local out = {}
        for index in ipairs(widget.buttons) do out[#out + 1] = { button = index } end
        return out
    end
    local choices = spec.values or widget.values or widget._msuf2Values
    if type(choices) == "function" then choices = choices() end
    local values = {}
    for _, button in ipairs(widget.buttons or {}) do values[#values + 1] = button._msuf2Value end
    for _, item in ipairs(type(choices) == "table" and choices or {}) do
        values[#values + 1] = type(item) == "table" and item.value or item
    end
    assert(#values > 0, "no candidates: " .. spec.id)
    local first = values[1]
    for _, value in ipairs(values) do if value ~= current then first = value; break end end
    if values[#values] ~= first then return { first, values[#values] } end
    return { first }
end
local function Drive(control, value)
    local widget, kind = control.widget, control.spec.kind
    if control.command and control.spec.scopeOwner and control.spec.write then return widget:SetValue(value) end
    if control.command and control.frozen.id:match("^H4%.") then return control.spec.set(value) end
    if control.command then MenuWorld.FireScript(widget, "OnClick", "LeftButton"); return end
    if kind == "toggle" then MenuWorld.FireScript(widget, "OnClick", "LeftButton")
    elseif kind == "slider" then MenuWorld.FireScript(widget, "OnValueChanged", value)
    elseif kind == "dropdown" then widget._msuf2OnValueChanged(value)
    elseif kind == "textinput" then
        if type(value) == "table" and value.nilCommit then value = nil end
        widget._msuf2OnCommit(value)
    elseif kind == "segment" then
        widget:SetValue(widget._msuf2CommandAction.get())
        if type(value) == "table" then
            MenuWorld.FireScript(widget.buttons[value.button], "OnClick", "LeftButton")
            return
        end
        for _, button in ipairs(widget.buttons) do
            if button._msuf2Value == value then MenuWorld.FireScript(button, "OnClick", "LeftButton"); return end
        end
        error("missing segment choice")
    else error("unsupported candidate kind " .. kind) end
end
local function HistoryPathLess(a, b)
    for index = 1, math.min(#a, #b) do
        local left, right = a[index], b[index]
        local kind, other = type(left), type(right)
        if kind ~= other then return kind < other end
        if left ~= right then
            if kind == "boolean" then return left == false end
            return left < right
        end
    end
    return #a < #b
end
local function OrderHistory(entries)
    for _, entry in ipairs(entries) do
        assert(type(entry.diff) == "table", "history diff missing")
        for _, change in ipairs(entry.diff) do
            assert(type(change.path) == "table" and #change.path > 0, "history path missing")
            for _, key in ipairs(change.path) do
                local kind = type(key)
                assert(kind == "string" or kind == "number" or kind == "boolean", "history path key invalid")
                assert(kind ~= "number" or key == key, "history path NaN")
            end
        end
        table.sort(entry.diff, function(a, b) return HistoryPathLess(a.path, b.path) end)
        for index = 2, #entry.diff do
            local left, right, overlaps = entry.diff[index - 1].path, entry.diff[index].path, true
            for key = 1, math.min(#left, #right) do
                if left[key] ~= right[key] then overlaps = false; break end
            end
            assert(not overlaps, "history diff paths overlap or repeat")
        end
    end
    return entries
end
local function History()
    local entries = Copy(M.historyUndo)
    for _, entry in ipairs(entries) do entry.seq = nil end
    return OrderHistory(entries)
end
-- Replay unchanged compound setters against their physical write declarations.
-- Their original command/history owner stays in place; the contract audits all
-- changed profile leaves, including dependent values written by an apply.
-- A record-creation companion permits the empty parent; populated sibling
-- maps must still survive the command byte-for-byte.
local function CheckColorCompanion(spec, set, value, b, c, before, checkWrite)
    local root, field, target = "general"
    if spec.id:match("%.class%.power%.editor%.background%.color$") then field = "classPowerColorOverrides"
    elseif spec.id:match("%.class%.power%.editor%.foreground%.color$")
        or spec.id:match("%.class%.power%.full%.resource%.color$")
        or spec.id:match("%.class%.power%.resource%.slots%.slot%.%d+$") then field = "classPowerBgColorOverrides"
    elseif spec.id:match("%.class%.power%.full%.resource%.enabled$") then
        root, field, target = "bars", "classPowerFullColorEnabled", M.colorsCPToken or "COMBO_POINTS"
    end
    if not field then return 0 end
    local profile = M.EnsureDB()
    profile[root][field] = { unchanged = { r = 0.13, g = 0.27, b = 0.41 } }
    local expected = Copy(profile[root][field])
    local seeded, seedDelta = Snapshot(before, profile)
    set(value, b, c)
    if target then expected[target] = profile[root][field][target] end
    assert(Equal(profile[root][field], expected), spec.id .. ": changed existing companion entries")
    local changes = Capture(seeded, profile)
    VisitWrites(seeded, changes, checkWrite)
    Restore(profile, seeded, changes, Replace)
    Restore(profile, before, seedDelta, Replace)
    return 1
end
local function SelectSlotOwner(spec, widget)
    local slot = tonumber(spec.id:match("%.class%.power%.resource%.slots%.slot%.(%d+)$"))
    if not slot then return true end
    local cp = M.ColorsPage
    local token = M.colorsCPToken or "COMBO_POINTS"
    if mw.core.Client.SupportsClassResource(token) and cp.ClassPowerSlotCount(token) >= slot then return true end
    for _, resource in ipairs(cp.CLASS_POWER_SLOT_RESOURCES) do
        if mw.core.Client.SupportsClassResource(resource[1]) and cp.ClassPowerSlotCount(resource[1]) >= slot then
            M.SetMenuStateValue("colorsCPToken", resource[1])
            return true
        end
    end
    assert(widget:IsShown() == false, spec.id .. ": unavailable resource slot is actionable")
    return false
end
local function ReplayCustomContracts()
    assert(M.RuntimeControlCatalog.Get("menu2.auras3_buffs.auras.style.appearance.icon-style.styleborderenabled"),
        "split aura page lost its concrete catalog identity")
    local cases, schemas, issues, ordered = 0, {}, {}, {}
    local branches, sinceCollect = {}, 0
    local previousOriginal, cleanHistoryBaseline
    local menuState = Copy(M._persistentMenuState or {})
    for _, widget in ipairs(mw.world.widgets.frames) do
        local spec = widget._msuf2ControlSchema
        local command = widget._msuf2CommandAction
        if spec and ((spec.get and spec.set) or (spec.write and command and command.get and command.set)) then
            customControls[widget] = spec
        end
    end
    for widget, spec in pairs(customControls) do ordered[#ordered + 1] = { widget = widget, spec = spec } end
    table.sort(ordered, function(a, b) return a.spec.id < b.spec.id end)
    for _, entry in ipairs(ordered) do
        local widget, spec = entry.widget, entry.spec
        local command = widget._msuf2CommandAction
        local get, set = spec.get or (command and command.get), spec.set or (command and command.set)
        if widget._msuf2ControlSchema == spec and spec.applyDomain ~= "profiles" and spec.scope ~= "profiles"
            and not spec.id:match("advancedprofiles") and not spec.id:match("%.opt_profiles%.")
            and (spec.kind == "toggle" or spec.kind == "slider" or spec.kind == "dropdown"
                or spec.kind == "segment" or spec.kind == "color") and SelectSlotOwner(spec, widget) then
            local profile = M.EnsureDB()
            local original = previousOriginal and Snapshot(previousOriginal, profile) or Copy(profile)
            previousOriginal = original
            -- The dedicated Pet XP width row is actionable only for that selected indicator.
            if spec.id:match("%.msuf2_pet_xp_width$") then M.unitStatusSelection.pet = "statusPetXP" end
            local path = spec.settingPath or (spec.meta and spec.meta.settingKey) or ""
            if path == "general.showMinimapIcon" then profile.general.minimapIconDB = nil end
            if path:match("IconBorderThickness$") then
                profile.general[path:match("^[^.]+%.(.+)$"):gsub("Thickness$", "Style")] = "NONE"
                branches.iconBorder = true
            end
            if spec.id:match("%.slanted%.") then
                profile.bars.roundedFramesEnabled = true
                profile.bars.slantedBarsEnabled, profile.bars.slantedUnitFrames, profile.bars.slantedGroupFrames = false, false, false
                branches.slanted = true
                for _, key in ipairs({ "player", "target", "focus", "targettarget", "focustarget", "pet", "pettarget",
                    "boss", "arena", "gf_party", "gf_raid", "gf_mythicraid" }) do
                    profile[key] = profile[key] or {}
                    profile[key].frameBarShape = "SQUARE"
                end
            end
            if spec.key == "combatStateEnterColor" then profile.gameplay.combatStateColorSync = true end
            local a, b, c = get()
            local values = {}
            if spec.kind == "toggle" then values = { true, false }
            elseif spec.kind == "slider" then values = { (tonumber(a) or 0) + 1 }
            elseif spec.kind == "color" then values = { a == 0.5 and 0.6 or 0.5 }
            else
                local choices = spec.values or widget.values or widget._msuf2Values
                if type(choices) == "function" then choices = choices() end
                if type(choices) == "table" then
                    for _, choice in ipairs(choices) do
                        local option = type(choice) == "table" and choice.value or choice
                        if option ~= a then values[1] = option; break end
                    end
                end
                if #values == 0 and a ~= nil then values[1] = a end
            end
            local before, setupDelta = Snapshot(original, M.EnsureDB())
            local function CheckWrite(path)
                assert(M.ControlSchema.MatchesWrite(spec, path), spec.id .. ": undeclared profile write " .. path)
            end
            for _, value in ipairs(values) do
                -- Retain a clean native session only for the same immutable
                -- fixture profile. Checkpoint also compares external providers.
                local state = M.GetHistoryState()
                local clean = cleanHistoryBaseline == before and state.activeSurfaces > 0
                    and not state.canUndo and not state.canRedo and not state.canResetAll and not M.IsHistoryCapturing()
                if not clean or M.CheckpointHistory("Current fixture baseline", "menu:fixture") then
                    assert(M.ClearHistory())
                    cleanHistoryBaseline = before
                end
                local ok, why = pcall(function()
                    assert(spec.writes and (spec.writes.menuState or #spec.writes.keys > 0 or #spec.writes.patterns > 0),
                        spec.id .. ": command has no concrete write contract (" .. spec.kind .. ", " .. tostring(spec.labelKey)
                        .. ", " .. tostring(spec.applyDomain) .. ", " .. tostring(spec.meta and spec.meta.classification) .. ")")
                    set(value, b, c)
                    profile = M.EnsureDB()
                    local changes = Capture(before, profile)
                    VisitWrites(before, changes, CheckWrite)
                    local catalog = M.RuntimeControlCatalog
                    if catalog.Get(spec.id) and catalog.Get(spec.id) == catalog.GetForWidget(widget) then
                        local contract = assert(catalog.GetWriteContract(spec.id), spec.id .. ": catalog lost its write contract")
                        assert(Equal(contract, spec.writes), spec.id .. ": catalog write contract differs from the live declaration")
                    end
                    Restore(profile, before, changes, Replace)
                    cases = cases + CheckColorCompanion(spec, set, value, b, c, before, CheckWrite)
                end)
                if not ok then
                    issues[#issues + 1] = spec.id .. ": " .. tostring(why)
                    Replace(M.EnsureDB(), before)
                end
                cases = cases + 1
            end
            Restore(M.EnsureDB(), original, setupDelta, Replace)
            if M._persistentMenuState then
                Replace(M._persistentMenuState, menuState)
                for field, value in pairs(menuState) do
                    M[field] = type(value) == "table" and M._persistentMenuState[field] or value
                end
            end
            schemas[spec.id] = true
            sinceCollect = sinceCollect + 1
            if sinceCollect == 16 then collectgarbage("step", 512); sinceCollect = 0 end
        end
    end
    assert(branches.iconBorder and branches.slanted, "conditional write branches were not seeded")
    if #issues > 0 then
        local file = assert(io.open(reportDirectory .. "/writes-" .. flavor .. ".log", "wb"))
        file:write(table.concat(issues, "\n")); file:close()
        error(#issues .. " write contract failures; first: " .. issues[1])
    end
    assert(cases > 80, "too few compound/temporary write contracts replayed: " .. cases)
    print(("PASS compound/temporary write contracts %s: %d real control replays"):format(flavor, cases))
end
if arg[3] == "--write-contracts-only" then ReplayCustomContracts(); return end
local checks, failures = 0, {}
local applyLog, applyDepth, tracing = {}, 0, false
for name, original in pairs(mw.core.ApplyService) do
    if type(original) == "function" and name:match("^Request") then
        mw.core.ApplyService[name] = function(...)
            if tracing and applyDepth == 0 then
                applyLog[#applyLog + 1] = { name = name, args = Copy({ n = select("#", ...), ... }) }
            end
            applyDepth = applyDepth + 1
            local result = original(...)
            applyDepth = applyDepth - 1
            return result
        end
    end
end
local function ReplayScalarEdges()
    local cases = 0
    for _, control in ipairs(controls) do
        local id, spec = control.frozen.id, control.spec
        if id == "H4.ResourceExtras.3" or id == "H4.UnitSections.5" then
            local original = Copy(M.EnsureDB())
            local setter = M.ControlSchema.Setter(spec)
            local key = M.ControlSchema.ResolvePath(spec):match("([^.]+)$")
            local values = { true, false }
            if id == "H4.ResourceExtras.3" then
                values = ({ target = { "CLASS", "PLAYER" }, resource = { "RAGE", "ALL" },
                    value = { -30, 25000000, "240" }, width = { 1, 20 },
                    direction = { "BELOW", "ABOVE" } })[key] or values
            end
            for scenario = 1, 4 do
                local baseline = Copy(original)
                if id == "H4.ResourceExtras.3" then
                    if scenario == 1 then baseline.bars.resourceMarks = nil
                    elseif scenario == 2 then baseline.bars.resourceMarks = {}
                    else baseline.bars.resourceMarks = { { target = "PLAYER", resource = "ALL",
                        mode = scenario == 3 and "PERCENT" or "ABSOLUTE", value = 240,
                        width = 2, mark = true, threshold = false, direction = "ABOVE" } } end
                else
                    local unit = M.ControlSchema.ResolvePath(spec):match("^([^.]+)")
                    baseline[unit].useBlizzardFrame = scenario % 2 == 0
                end
                for _, value in ipairs(values) do
                    local frozen
                    for _, old in ipairs({ true, false }) do
                        Replace(M.EnsureDB(), baseline)
                        legacy, applyLog, tracing = old, {}, true
                        local ok, result = pcall(setter, value)
                        tracing = false
                        assert(ok, spec.id .. ": scalar edge " .. tostring(result))
                        local outcome = { profile = Capture(baseline, M.EnsureDB()), result = result, apply = Copy(applyLog) }
                        if old then frozen = outcome
                        else
                            local equal, why = Equal(frozen, outcome)
                            assert(equal, spec.id .. ": scalar edge " .. tostring(why))
                        end
                    end
                    cases = cases + 1
                end
            end
            Replace(M.EnsureDB(), original)
        end
    end
    legacy = false
    assert(cases >= 56, "missing real mark/ownership edge declarations")
    print(("PASS scalar edge parity %s: %d absent/empty/clamped/ownership refusal cases"):format(flavor, cases))
end
ReplayScalarEdges()
if arg[3] == "--scalar-edges-only" then return end
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
end
if arg[3] == "--j5-only" then
    local focused = {}
    for _, control in ipairs(controls) do
        local id = control.frozen.id
        if id:match("^J5%.") or id == "Schema.Record" or id == "Schema.Scope" then
            focused[#focused + 1] = control
        end
    end
    controls = focused
    assert(#controls > 80, "missing real J5 control variants")
end
-- Replay every scalar selected-slot declaration after binding, in all three slots.
-- The frozen setter and schema writer share the real binder/history/apply route.
if arg[3] == "--k5-only" then
    local focused = {}
    for _, control in ipairs(controls) do
        if control.frozen.id:match("^K5%.") then focused[#focused + 1] = control end
    end
    controls = focused
    assert(#controls >= 8, "missing real K5 selected-slot declarations")
end
local expanded = {}
for _, control in ipairs(controls) do
    if control.frozen.id:match("^K5%.") then
        local kind = assert(control.spec.id:match("%.text%.([^.]+)%.slot%."), "selected slot kind missing")
        for _, slot in ipairs({ "left", "center", "right" }) do
            local copy = {}
            for key, value in pairs(control) do copy[key] = value end
            copy.selectedKind, copy.selectedSlot = kind, slot
            expanded[#expanded + 1] = copy
        end
    else expanded[#expanded + 1] = control end
end
controls = expanded
local previousBaseline
local resets, scopeChecks = 0, 0
for _, control in ipairs(controls) do
    local spec = control.spec
    local scopes = { "party" }
    -- This fixed Party control is only built for Party. Every other group
    -- control still replays in all client-supported scopes.
    if spec.scope == "group" and spec.id ~= "menu2.gf_layout.group.field.showpartyinraid" then
        for _, scope in ipairs({ "raid", "mythicraid" }) do
            if mw.core.Client.SupportsGroupKind(scope) then scopes[#scopes + 1] = scope end
        end
    end
    for _, scope in ipairs(scopes) do
    M.gfScope = scope
    if control.selectedSlot then
        M.unitTextSlotSelection[spec.scope] = M.unitTextSlotSelection[spec.scope] or {}
        M.unitTextSlotSelection[spec.scope][control.selectedKind] = control.selectedSlot
    end
    if control.frozen.id:match("^J5%.UnitStatus%.") and spec.write.targetAvailable then
        M.unitStatusSelection = M.unitStatusSelection or {}
        for _, entry in ipairs(M.UnitPage.StatusValues(spec.scope)) do
            M.unitStatusSelection[spec.scope] = entry.value
            if spec.write.targetAvailable() then break end
        end
    end
    scopeChecks = scopeChecks + 1
    local baseline = previousBaseline and Snapshot(previousBaseline, M.EnsureDB()) or Copy(M.EnsureDB())
    previousBaseline = baseline
    local restoreKnown, restoreDelta = false, nil
    local labels = {}
    for _, field in ipairs({ "_msuf2Title", "_msuf2Label" }) do
        local font = control.widget[field]
        if font and font.GetText then labels[font] = font:GetText() end
    end
    local candidates = Candidates(control)
    for candidateIndex, value in ipairs(candidates) do
        local frozenOutcome, frozenReset, derivedResetObserved
        for _, old in ipairs({ true, false }) do
            legacy = old
            local profile = M.EnsureDB()
            if restoreKnown then Restore(profile, baseline, restoreDelta, Replace)
            else Replace(profile, baseline) end
            restoreKnown, restoreDelta = false, nil
            M.ClearHistory()
            for font, text in pairs(labels) do font:SetText(text) end
            applyLog, tracing = {}, true
            local ok, why = pcall(Drive, control, value)
            tracing, applyDepth = false, 0
            Check(ok, spec.id .. ": " .. tostring(why))
            profile = M.EnsureDB()
            if old then
                frozenOutcome = { profile = Capture(baseline, profile), history = History(), apply = applyLog,
                    declarationResult = control.declarationOnly and why }
                restoreDelta, restoreKnown = frozenOutcome.profile, true
            else
                local same, difference = EqualOutcome(baseline, frozenOutcome, { profile = profile, history = History(), apply = applyLog,
                    declarationResult = control.declarationOnly and why })
                Check(same, control.frozen.id .. " / " .. spec.id .. ": " .. tostring(difference))
                if same then restoreDelta = frozenOutcome.profile
                else restoreDelta = Capture(baseline, profile) end
                restoreKnown = true
            end
            -- Drive the same section-reset operation the popup calls. The
            -- frozen branch is its former raw-key copy; the new branch uses
            -- the production declaration routing, inside identical history.
            local available = not spec.write.targetAvailable or spec.write.targetAvailable()
            local path = available and M.ControlSchema.ResolvePath(spec) or ""
            local targetRoot, field = path:match("^([^.]+)%.([^.]+)$")
            -- A virtual search command has no native section to reset.
            if candidateIndex == 1 and targetRoot and scope == "party" and not control.widget._msuf2VirtualRuntimeControl then
                local parent, entry = control.widget:GetParent()
                while parent do
                    entry = parent._msuf2CollapsibleEntry
                    if entry then break end
                    parent = parent:GetParent()
                end
                if entry then
                    local shared = M.UnitSectionsShared
                    local factory = shared.FactoryProfile()
                    local conf, defaults = M.EnsureDB()[targetRoot], factory[targetRoot] or {}
                    local resetKeys = { field }
                    if control.selectedSlot then
                        local owner = assert(sectionPolicies[entry], "selected slot has no real section reset owner")
                        resetKeys = shared.SectionFieldKeys(owner.policy, conf, defaults)
                        for _, path in ipairs(spec.setting.keys) do
                            local destination, key = path:match("^([^.]+)%.([^.]+)$")
                            if destination == targetRoot then
                                conf[key] = control.frozen.id == "K5.UnitText.Mode" and "FULLVALUE" or true
                            end
                        end
                    end
                    M.ClearHistory()
                    M.RunWithHistory("Reset section", "section:setter-parity", function()
                        if old then
                            for _, key in ipairs(resetKeys) do conf[key] = Copy(defaults[key]) end
                        else shared.RestoreSectionValues(entry, resetKeys, conf, defaults, true) end
                    end)
                    if not old then derivedResetObserved = true end
                    if old then
                        frozenReset = { profile = Capture(baseline, M.EnsureDB()), history = History() }
                        restoreDelta = frozenReset.profile
                    else
                        local outcome = { profile = M.EnsureDB(), history = History() }
                        local same, difference = EqualOutcome(baseline, frozenReset, outcome)
                        Check(same, control.frozen.id .. " / " .. spec.id .. ": reset " .. tostring(difference))
                        if same then restoreDelta = frozenReset.profile
                        else restoreDelta = Capture(baseline, outcome.profile) end
                    end
                    -- History() only copies undo records. Equality proves that
                    -- the frozen delta also completely describes this branch.
                    restoreKnown = true
                    resets = resets + 1
                end
            end
        end
        Check((frozenReset ~= nil) == (derivedResetObserved == true), spec.id .. ": reset presence changed")
        checks = checks + 1
    end
    local frozenCombat, reuseCombatHistory
    for _, old in ipairs({ true, false }) do
        legacy = old
        local profile = M.EnsureDB()
        if old then
            if restoreKnown then Restore(profile, baseline, restoreDelta, Replace)
            else Replace(profile, baseline) end
        end
        if not reuseCombatHistory then M.ClearHistory() end
        combat, setterCalls, combatGateRead = true, 0, false
        local ok, why = pcall(Drive, control, candidates[1])
        combat = false
        Check(ok, spec.id .. ": combat " .. tostring(why))
        -- Native command tiles keep their existing history owner's inner combat
        -- gate. Standard widgets refuse before reaching the schema accessor.
        Check((control.command or setterCalls == 0) and #M.historyUndo == 0, spec.id .. ": combat reached setter/history")
        if control.command and not control.declarationOnly then
            Check(Equal(M.EnsureDB(), baseline), spec.id .. ": combat command wrote profile")
        end
        local profile = M.EnsureDB()
        local outcome
        if old then
            outcome = Capture(baseline, profile)
            frozenCombat = outcome
            -- A normal widget refused by combat left the original history
            -- baseline intact. Direct commands and side effects get a new one.
            if ok and not control.command and combatGateRead and setterCalls == 0 and outcome == nil then
                local state = M.GetHistoryState()
                reuseCombatHistory = state.undoCount == 0 and state.redoCount == 0 and not state.canResetAll
                    and not M.IsHistoryCapturing()
            end
        else
            local same = Matches(baseline, frozenCombat, profile)
            Check(same, spec.id .. ": combat refresh changed profile behavior")
            if same then outcome = frozenCombat
            else outcome = Capture(baseline, profile) end
        end
        -- No profile-writing callback follows this complete capture. Reuse its
        -- delta for the next branch/scope's identical in-place baseline restore.
        Restore(profile, baseline, outcome, Replace)
    end
    M.EnsureDB()
    end
end
if #failures > 0 then
    local file = assert(io.open(reportDirectory .. "/f3-parity-" .. flavor .. ".log", "wb"))
    file:write(table.concat(failures, "\n")); file:close()
    error(#failures .. " failures; first: " .. failures[1])
end
local fixtureCount = 0
for _ in pairs(seenFixtures) do fixtureCount = fixtureCount + 1 end
local missing = {}
local unavailable = {
    ["J5.CustomStyle.PandemicEnabled"] = not mw.core.MSUF_Auras3.ApplyPandemicVisual,
    ["J5.CustomStyle.8"] = not mw.core.MSUF_Auras3.ApplyPandemicVisual,
    ["J5.CustomStyle.9"] = not mw.core.MSUF_Auras3.ApplyPandemicVisual,
    ["J5.CustomStyle.10"] = not mw.core.MSUF_Auras3.ApplyPandemicVisual,
    ["J5.CustomStyle.11"] = not mw.core.MSUF_Auras3.ApplyPandemicVisual,
    ["J5.CustomStyle.27"] = not mw.core.MSUF_Auras3.ApplyPandemicVisual,
    ["AdvancedColors.9"] = not mw.core.Client.SupportsTapDenied,
    ["SwingTimers.1"] = not mw.core.Client.IsForever,
    ["H4.SwingTimers.1"] = not mw.core.Client.IsForever,
    ["H4.ResourceExtras.1"] = not mw.core.Client.IsRetail or mw.core.Client.IsForever,
    ["H4.GlobalCastbars.4"] = not mw.core.Client.SupportsUnit("focus"),
    ["H4.GlobalCastbars.5"] = not mw.core.Client.SupportsUnit("focus"),
    ["H4.UnitRangeFade.2"] = not mw.core.Client.SupportsUnit("boss"),
    ["H4.UnitStatusSection.2"] = not (mw.core.Client.IsClassic or mw.core.Client.SupportsPetHappiness
        or mw.core.Client.SupportsThreatText),
    ["UnitArenaTrinket.1"] = not mw.core.Client.SupportsUnit("arena"),
    ["UnitSections.17"] = not mw.core.Client.SupportsUnit("boss"),
    ["UnitSections.19"] = not mw.core.Client.SupportsUnit("boss"),
    ["Schema.Unit"] = flavor == "Vanilla", -- only the default Boss/Arena layout rows use this factory
}
for id in pairs(loaded) do
    if not seenFixtures[id] and not unavailable[id] then missing[#missing + 1] = id end
end
table.sort(missing)
assert(#missing == 0, "loaded policies were not replayed: " .. table.concat(missing, ", "))
local reasonFile = assert(io.open(reportDirectory .. "/f3-custom-missing-" .. flavor .. ".txt", "wb"))
for id in pairs(customMissing) do reasonFile:write(id, "\n") end
reasonFile:close()
assert(next(customMissing) == nil, "custom setters without a reason; see " .. reportDirectory .. "/f3-custom-missing-" .. flavor .. ".txt")
local receipt = assert(io.open(reportDirectory .. "/F3-controls-" .. flavor .. ".tsv", "wb"))
receipt:write("Page\tControl\tPolicy\n")
for _, control in ipairs(controls) do receipt:write(control.page, "\t", control.spec.id, "\t", control.frozen.id, "\n") end
receipt:close()
print(("PASS schema setters %s: %d controls, %d scope contexts, %d cases, %d reset replays, %d lazy/sparse resets, %d policies")
    :format(flavor, #controls, scopeChecks, checks, resets, sectionResetChecks, fixtureCount))
if arg[3] ~= "--j5-only" and arg[3] ~= "--k5-only" then ReplayCustomContracts() end
