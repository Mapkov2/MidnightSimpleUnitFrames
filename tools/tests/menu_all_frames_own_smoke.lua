-- menu_all_frames_own_smoke.lua <root> <client> [case]
-- Own values of All frames (FrameDefaultsOwn): a frame whose value differs from the All frames value keeps it through every
-- All frames edit; only a release brings it back. The third argument runs one case:
--   page     a frame page opened first answers own / follows by the same rule, with no saved All frames value; its row's
--            All frames button writes the value most frames use in one step
--   framepage on a unit and a group page, a pushed field, a real global and the bar mode: own shows the mark, the All frames
--            button (a tile group's on its heading) and the list dot at the same row height; the button is one undo step that
--            writes exactly that frame's slots; a following control names the value; a reopen with no write does no own work
--   held     on a unit and a group page, an indicator size the preview holds (no row): the status tile group shows the dot and
--            the All frames button, the list row its dot; the button is one undo step that writes exactly that frame's slots
--   vote    a fresh profile shows what most frames use; exactly the odd frames are own
--   frames   each client votes over its own frames (fewer on Classic)
--   globals  the static key map matches each frame's decorated parts
--   factory  a slot never saved that differs ab Werk is own before any edit, stays unsaved through an edit, a release writes it
--   inherit  a slot that takes its frame's text size, an older key or its own default votes with what that frame's page shows; the
--            first edit keeps the frames apart, and an anchor All frames cannot offer never becomes its value
--   edit     an edit sets the following slots, keeps the own ones and writes no frameDefaultOverrides
--   flag     an old frameDefaultOverrides flag on a slot that equals All frames follows the next edit
--   release  a release of one frame or of all is one undo step; Undo brings the own values back
--   word     Custom Text and its word are one value: another word is own, both are kept, released and undone together, and a slot that
--            follows shows the All frames word, not one it kept from an earlier choice
--   drag     a slider drag through an own frame's value does not capture it and stays one step
--   picker   a color picker drag (an unannounced transaction) through an own frame's color does not capture it
--   dots     a mapped color painted through the section dots releases the frame that owns the old color, keeps the other
--   family   boss1-5 / arena1-3: one own member stays, its siblings follow, a release takes it back
--   raidpair a release of a raid aura text slot reaches Raid and Mythic raid, which show one value, and nothing else of the pair
--   global   an All frames write of a real global releases the frames that own its old value, keeps the others
--   barmode  a frame's own bar mode survives a pick, one that shows the old mode follows; release and undo
--   powertexture a frame's own power bar textures survive a shared pick, one that shows the old texture follows; release and undo
--   castfont a frame's own castbar text sizes survive a shared size write, the others follow; release and undo
--   cold     the page opens with no own work and no count or chip; the timers learn every step's count (its distinct own
--            frames) and the open step's chips; a reopen with no write does no own work
--   chips    a chip writes exactly its frame's own slots, "All the same" exactly every own frame's: one undo step each
--   marks    an open row that frames own carries the orange mark until a release
--   heirs    a write of the name size or of a Dead / Offline text value shows at once in the rows of the texts that take it
--   warm     own counts are learned in timer slices while All frames is open, never while the menu is closed
-- A raw profile write is announced as real writers do (ApplyService.NoteWrite, which SyncExternalHistoryState also calls): the own
-- values read it through the write stamp.
local root, client, only = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        -- The factory profile the own values compare with is decoded through the client's codec.
        env.C_EncodingUtil = codec.New()
        env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel }, { __index = env.Enum })
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, db = mw.M, mw.env.MSUF_DB
assert(M.Open("home"))
mw:RunTimers()
local Own = M.FrameDefaultsOwn
local factory = assert(M.UnitSectionsShared.FactoryProfile(), "no factory profile")
local Read = M.UnitEditorReset.Read
local EMPTY = {}
local function Announce() M.ApplyService.NoteWrite() end

-- The All frames catalog, built on first use: the page case runs before it, as a frame page opened first does.
local rows, globals, globalRows
local function Catalog()
    if rows then return end
    rows, globals, globalRows = {}, {}, {}
    for _, part in ipairs(M.EditorShell.Module("framedefaults").adapter.Parts("all frames")) do
        for _, s in ipairs(part.settings) do
            if s.frameDefault then rows[s.id] = rows[s.id] or s
            elseif s.savedKey then
                globals[s.savedKey] = globals[s.savedKey] or s
                globalRows[#globalRows + 1] = s
            end
        end
    end
end
local function Row(id)
    Catalog()
    return assert(rows[id], "no All frames row " .. id)
end
local function Access(row) return assert(M.EditorSpecs.RowAccess(row, "all frames"), "no access to " .. row.savedKey) end
-- What an unsaved slot shows: a group frame's own default (GF.EnsureDB fills it in), else the factory value.
local function Unsaved(path)
    local group, key = path:match("^gf_([^.]+)%.([^.]+)$")
    if group then return mw.core.GF.GetDefault(group, key) end
    return Read(factory, path)
end
-- A slot as a frame shows it: the saved value, else the unsaved one.
local function Value(path)
    local value = Read(db, path)
    if value == nil then value = Unsaved(path) end
    return value
end
local function Steps() return #M.historyUndo end
local function OwnScopes(row)
    local list = {}
    for _, frame in ipairs(Own.Frames(row)) do list[#list + 1] = frame.scope end
    table.sort(list)
    return table.concat(list, " ")
end
local groups, mythic = {}, false
for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do
    groups[#groups + 1] = entry.value
    mythic = mythic or entry.value == "mythicraid"
end
-- A saved slot of a frame's own table ("gf_party.nameFontSize").
local function Put(path, value)
    local scope, key = path:match("^([^.]+)%.([^.]+)$")
    db[scope][key] = value
end
local function Find(parts, key)
    for _, part in ipairs(parts) do
        for _, s in ipairs(part.settings or EMPTY) do
            if s.savedKey == key then return part, s end
        end
    end
end
local function Editor(scope)
    local ui = assert(db["gf_" .. scope] and M.GroupEditor.Open(scope) or M.EditorPilot.Open(scope))
    mw:RunTimers()
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 2400)
    ui:Layout()
    return ui
end

local cases, order = {}, {}
local function Case(name, fn) cases[name], order[#order + 1] = fn, name end

Case("page", function()
    local saved = db.general.frameDefaults
    assert(not (saved and saved.nameFontSize ~= nil), "the profile saved an All frames name size")
    -- Target of Target's name size is apart from what most frames use: its row is own, Player's follows.
    db.targettarget.enabled = true
    M.SyncExternalHistoryState()
    local ui = Editor("targettarget")
    local part, own = Find(ui.parts, "targettarget.nameFontSize")
    assert(own, "no Target of Target name size row")
    assert(Own.Side(own, "targettarget") == true, "Target of Target's own name size follows")
    local units = M.EditorShell.Module("unitframes").adapter
    local _, follows = Find(units.Parts("player"), "player.nameFontSize")
    assert(follows and Own.Side(follows, "player") == false, "Player follows an unsaved All frames value but is own")
    local _, party = Find(M.EditorShell.Module("groupframes").adapter.Parts("party"), "gf_party.nameFontSize")
    assert(party and Own.Side(party, "gf_party") == false, "Party follows the shared name size but is own")
    local savedParty = db.gf_party.nameFontSize
    db.gf_party.nameFontSize = 23
    Announce()
    assert(Own.Side(party, "gf_party") == true, "Party's own name size follows")
    db.gf_party.nameFontSize = savedParty
    Announce()
    -- A status row: its field comes from the status catalog, built for that row alone.
    local _, marker = Find(units.Parts("player"), "player.showRaidMarker")
    assert(marker and marker.section == "status_icons", "no Player raid marker status row")
    local keptMarker = Read(db, "player.showRaidMarker")
    assert(Own.Side(marker, "player") == false, "Player's raid marker follows but is own")
    Put("player.showRaidMarker", not Value("player.showRaidMarker"))
    Announce()
    assert(Own.Side(marker, "player") == true, "Player's own raid marker switch follows")
    Put("player.showRaidMarker", keptMarker)
    Announce()
    -- The own row's All frames button writes the value most frames use, in one step.
    local before = Value("targettarget.nameFontSize")
    assert(ui:Reveal("targettarget", part.key, own))
    mw:RunTimers()
    local holder = assert(ui.currentRows.widgets[own.key], "the name size row is not shown")
    assert(holder.styleDefault and holder.styleDefault:IsShown(), "Target of Target's own name size shows no All frames button")
    local steps = Steps()
    World.FireScript(holder.styleDefault, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(Value("targettarget.nameFontSize") == 11 and Steps() == steps + 1,
        "the All frames button did not write the value most frames use in one step: " .. tostring(Value("targettarget.nameFontSize")))
    -- It saves the value it wrote as the All frames value (Project): the row then follows and shows no button.
    assert(Own.Side(own, "targettarget") == false and db.general.frameDefaults.nameFontSize == 11 and not holder.styleDefault:IsShown(),
        "Target of Target follows All frames but is still own")
    assert(M.Undo())
    mw:RunTimers()
    assert(Value("targettarget.nameFontSize") == before, "Undo did not bring Target of Target's own name size back")
    -- The status catalog is built for a status row alone (FrameDefaults' Field): every frame row a status field reaches is one.
    Catalog()
    local status, checked = {}, 0
    for _, row in pairs(rows) do
        if row.indicator then M.FrameDefaults.Slots(row, function(_, path) status[path] = row.kind end) end
    end
    local function Check(parts)
        for _, p in ipairs(parts) do
            for _, s in ipairs(p.settings or EMPTY) do
                if s.savedKey and status[s.savedKey] == s.kind then
                    assert(s.section == "status_icons" or s.section == "sicons", s.savedKey .. " reaches a status field from section "
                        .. tostring(s.section))
                    checked = checked + 1
                end
            end
        end
    end
    for _, tab in ipairs(units.ScopeTabs()) do
        if tab.value ~= "all frames" then Check(units.Parts(tab.value)) end
    end
    for _, name in ipairs(groups) do Check(M.EditorShell.Module("groupframes").adapter.Parts(name)) end
    assert(checked > 50, "only " .. checked .. " frame rows reach a status field")
end)

Case("vote", function()
    local marker = Access(Row("raidMarkerSize"))
    assert(marker.get() == 14, "a fresh profile shows raid marker size " .. tostring(marker.get()) .. ", not what most frames use (14)")
    assert(OwnScopes(Row("raidMarkerSize")) == (mythic and "mythicraid" or ""), "own raid marker frames: " .. OwnScopes(Row("raidMarkerSize")))
    -- Modern Raid UI ships 11 for Player, Target and the groups. Pet and Target of Target are smaller.
    local name = Row("nameFontSize")
    local larger = (M.SupportsFrameScope("arena") and "arena " or "") .. (M.SupportsFrameScope("focus") and "focus focustarget " or "")
    assert(Access(name).get() == 11 and OwnScopes(name) == larger .. "pet pettarget targettarget",
        "own name size frames: " .. OwnScopes(name))
    -- The aura icon size: the own frames are exactly those with a slot (saved or not) apart from the shown value, per slot.
    local icon = Row("groupIconSize")
    local shown, apart = Access(icon).get(), {}
    M.FrameDefaults.Slots(icon, function(scope, _, value)
        if value ~= shown then apart[scope] = (apart[scope] or 0) + 1 end
    end)
    for _, frame in ipairs(Own.Frames(icon)) do
        assert(apart[frame.scope] == frame.own, frame.scope .. " owns " .. frame.own .. " icon sizes, " .. tostring(apart[frame.scope]) .. " differ")
        apart[frame.scope] = nil
    end
    assert(not next(apart), "a frame apart from All frames is not listed as own: " .. tostring(next(apart)))
    if client == "Forever" then
        -- Player and Target vote 24, Focus and Boss 34. Ties prefer the initial value.
        assert(shown == 24 and icon.initial == 24, "Forever icon tie did not keep 24")
        local layout = db.auras3.perUnit.target.layout
        local before, debuff = layout.buffGroupIconSize, layout.debuffGroupIconSize
        layout.buffGroupIconSize = 34
        layout.debuffGroupIconSize = 34
        M.UnitEditorAuraRows.Invalidate()
        Announce()
        shown = Access(icon).get()
        assert(shown == 34, "Target did not break the icon tie")
        layout.buffGroupIconSize, layout.debuffGroupIconSize = before, debuff
        M.UnitEditorAuraRows.Invalidate()
        Announce()
        assert(Access(icon).get() == 24, "the restored icon tie did not return to 24")
    end
    assert(shown ~= icon.initial, "the aura icon size shows its initial value " .. tostring(shown) .. ", not what most frames use")
end)

Case("frames", function()
    local expect = ({
        Mainline = "arena boss focus focustarget mythicraid party pet pettarget player raid target targettarget",
        Mists = "arena boss focus focustarget party pet pettarget player raid target targettarget",
        Forever = "boss focus focustarget party pet pettarget player raid target targettarget",
        TBC = "arena focus focustarget party pet pettarget player raid target targettarget",
        Vanilla = "party pet pettarget player raid target targettarget",
    })[client]
    Catalog()
    local seen, count = {}, 0
    for _, row in pairs(rows) do
        count = count + 1
        M.FrameDefaults.Slots(row, function(scope) seen[scope] = true end)
        Own.Value(row)
        for _, frame in ipairs(Own.Frames(row)) do
            assert(frame.own >= 1 and frame.own <= frame.total, row.id .. " " .. frame.scope .. " counts " .. frame.own .. "/" .. frame.total)
        end
    end
    local list = {}
    for scope in pairs(seen) do list[#list + 1] = scope end
    table.sort(list)
    assert(count > 100 and table.concat(list, " ") == expect, client .. " frames: " .. table.concat(list, " "))
end)

Case("globals", function()
    Catalog()
    -- Each frame's parts decorate the per-frame key of a real global (UnitEditorOverrides): by control, unit and group side.
    local decorated = {}
    local function Collect(parts, side)
        for _, part in ipairs(parts) do
            for _, s in ipairs(part.settings or EMPTY) do
                local field = s.barField or s.fontField
                if field then
                    local entry = decorated[s.control] or { kind = s.barField and "bar" or "font" }
                    decorated[s.control] = entry
                    assert(entry[side] == nil or entry[side] == field, s.control .. " decorates two " .. side .. " keys")
                    entry[side] = field
                end
            end
        end
    end
    local units = M.EditorShell.Module("unitframes").adapter
    for _, tab in ipairs(units.ScopeTabs()) do
        if tab.value ~= "all frames" then Collect(units.Parts(tab.value), "unit") end
    end
    for _, name in ipairs(groups) do Collect(M.EditorShell.Module("groupframes").adapter.Parts(name), "group") end
    -- The unit editor shows its health textures under its own Basics controls.
    local TEXTURES = { ["general.barTexture"] = "healthBarTexture", ["general.barBackgroundTexture"] = "healthBarBackgroundTexture" }
    local seen, mapped = {}, 0
    for _, row in ipairs(globalRows) do
        local key, entry = row.savedKey, decorated[row.control]
        local map = Own.Global(key)
        if entry then
            local unit = entry.unit or TEXTURES[key] or false
            assert(map and map[1] == entry.kind and map[2] == unit and map[3] == (entry.group or false),
                key .. " maps to " .. (map and tostring(map[1]) .. " " .. tostring(map[2]) .. " " .. tostring(map[3]) or "nothing")
                .. ", its parts to " .. entry.kind .. " " .. tostring(unit) .. " " .. tostring(entry.group))
            if not seen[key] then seen[key], mapped = true, mapped + 1 end
        end
    end
    for key in pairs(globals) do
        local map = Own.Global(key)
        assert(seen[key] or not map or map.value, key .. " is mapped but no frame decorates its rows")
    end
    assert(client ~= "Mainline" or mapped == 73, "Mainline maps " .. mapped .. " real globals, the pin is 73")
    -- The per-frame values outside UnitEditorOverrides read and release their own slots (cases barmode, castfont).
    for _, key in ipairs({ "general.barMode", "general.castbarSpellNameFontSize", "general.castbarTimeFontSize" }) do
        assert(globals[key] and Own.Global(key) and Own.Global(key).value, key .. " is no own-value row of All frames")
    end
end)

-- A profile with the old shared text sizes. Keep Party and Raid apart even when the shipped preset matches Player.
local function TextSizes()
    if db.general.frameDefaults then db.general.frameDefaults.nameFontSize = nil end
    db.general.nameFontSize, db.general.hpFontSize = 14, 14
    for _, scope in ipairs({ "player", "target", "pet", "pettarget", "focus", "focustarget", "boss", "arena", "targettarget" }) do
        local conf = db[scope]
        if conf then
            conf.nameFontSize = scope == "targettarget" and 10 or 14
            conf.hpFontSize, conf.hpTextRightFontSize = 14, nil
        end
    end
    db.gf_party.nameFontSize, db.gf_raid.nameFontSize = 12, 12
    M.SyncExternalHistoryState()
end

Case("factory", function()
    TextSizes()
    -- A missing group slot uses its group default (Raid 10, shipped 11), remains unsaved on edit and is written by a release.
    local function Check(id, odd)
        local row = Row(id)
        local access = Access(row)
        local kept = {}
        for _, path in ipairs(odd) do
            kept[path] = Read(db, path)
            Put(path, nil)
        end
        Announce()
        -- History takes the unsaved slots as its new start, so an Undo can leave them unsaved again.
        M.ClearHistory()
        local shown = access.get()
        for _, path in ipairs(odd) do
            local made = Unsaved(path)
            assert(made ~= nil and made ~= shown, path .. ": unsaved " .. tostring(made) .. " is not apart from " .. tostring(shown))
            assert(Own.Owns(row, path), path .. " (unsaved, shows " .. tostring(made) .. ") is not own before any edit")
        end
        local before, paths = {}, {}
        M.FrameDefaults.Slots(row, function(_, path, value) before[path], paths[#paths + 1] = value, path end)
        for _, path in ipairs(odd) do
            assert(before[path] == Unsaved(path), path .. " reads " .. tostring(before[path]) .. ", its frame draws " .. tostring(Unsaved(path)))
        end
        local own = {}
        for _, path in ipairs(paths) do own[path] = Own.Owns(row, path) end
        local steps, new = Steps(), shown + 2
        access.write(new)
        -- Display equals write: every slot the page reported as following took the value, every own one kept its own.
        M.FrameDefaults.Slots(row, function(_, path, value)
            if own[path] then assert(value == before[path], path .. " (own) changed to " .. tostring(value))
            else assert(value == new, path .. " (following) shows " .. tostring(value) .. ", not " .. new) end
        end)
        for _, path in ipairs(odd) do
            assert(Read(db, path) == nil and Value(path) == Unsaved(path), path .. " was written by the edit")
            assert(Own.Owns(row, path), path .. " is no longer own after the edit")
        end
        assert(Own.Release({ row }))
        for _, path in ipairs(odd) do assert(Read(db, path) == new, path .. " was not written by the release") end
        assert(Steps() == steps + 2, "the edit and the release are not one step each")
        assert(M.Undo())
        -- Checked before the timers: the group refresh they run saves its own defaults into empty group slots.
        for _, path in ipairs(odd) do assert(Read(db, path) == nil, "Undo of the release did not leave " .. path .. " unsaved") end
        mw:RunTimers()
        assert(M.Undo())
        mw:RunTimers()
        assert(access.get() == shown, "Undo of the edit left All frames at " .. tostring(access.get()))
        for _, path in ipairs(odd) do Put(path, kept[path]) end
        Announce()
        M.ClearHistory()
    end
    Check("nameFontSize", { "gf_party.nameFontSize", "gf_raid.nameFontSize" })
    if mythic then Check("raidMarkerSize", { "gf_mythicraid.raidMarkerSize" }) end
    -- The pin: where the factory profile and the group default differ, the own rule reads the group default.
    assert(Read(factory, "gf_raid.nameFontSize") ~= Unsaved("gf_raid.nameFontSize"), "Raid's factory and group default name size agree")
end)

Case("inherit", function()
    TextSizes()
    -- Every slot votes with the value its page shows and is own exactly when that is apart; an edit then moves the others only.
    local function Check(id, value, PageValue, need)
        local row = Row(id)
        local access, votes, own, checked = Access(row), {}, {}, 0
        local shown = access.get()
        M.FrameDefaults.Slots(row, function(scope, path, vote)
            local page = PageValue(path:match("^[^.]+"), path, row)
            if page ~= nil then
                assert(vote == page, path .. " votes " .. tostring(vote) .. ", its page shows " .. tostring(page))
                checked = checked + 1
            end
            votes[path], own[path] = vote, vote ~= shown
            assert(Own.Owns(row, path) == own[path], path .. " shows " .. tostring(vote) .. " beside All frames " .. tostring(shown)
                .. ", own " .. tostring(Own.Owns(row, path)))
        end)
        assert(checked >= (need or 2), id .. ": only " .. checked .. " votes checked")
        M.SyncExternalHistoryState()
        access.write(value)
        M.FrameDefaults.Slots(row, function(_, path, vote)
            local want = value
            if own[path] then want = votes[path] end
            assert(vote == want, path .. " shows " .. tostring(vote) .. " after the first edit, not " .. tostring(want))
        end)
        assert(M.Undo())
        mw:RunTimers()
        M.FrameDefaults.Slots(row, function(_, path, vote) assert(vote == votes[path], "Undo lost " .. path) end)
        return row, shown
    end
    local units, groupParts = M.EditorShell.Module("unitframes").adapter, M.EditorShell.Module("groupframes").adapter
    local function SizeRow(scope, path)
        local group = scope:match("^gf_(.+)")
        local _, setting = Find(group and groupParts.Parts(group) or units.Parts(scope), path)
        local access = setting and M.EditorSpecs.RowAccess(setting, scope)
        return access and access.get()
    end
    -- A zero follows as an absent key does.
    local size = db.player.hpTextRightFontSize
    db.player.hpTextRightFontSize = 0
    for _, kind in ipairs({ "hpText", "powerText" }) do
        for _, side in ipairs({ "Left", "Center", "Right" }) do Check(kind .. side .. "FontSize", 31, SizeRow) end
    end
    local health = Row("hpTextRightFontSize")
    assert(Access(health).get() == 14 and OwnScopes(health) == (mythic and "mythicraid " or "") .. "party raid",
        "right health text: All frames " .. tostring(Access(health).get()) .. ", own " .. OwnScopes(health))
    db.player.hpTextRightFontSize = size
    -- A name size or an indicator switch a unit frame never saved is the shared one, beside an All frames value that equals it and one
    -- apart.
    local general = db.general
    for _, item in ipairs({ { "nameFontSize", 18, 14, 31 }, { "showPvpIndicator", false, true } }) do
        local id = item[1]
        local shared, own, defaults = general[id], db.pettarget[id], general.frameDefaults
        general[id], db.pettarget[id] = item[2], nil
        for _, shown in ipairs({ item[2], item[3] }) do
            general.frameDefaults = { [id] = shown }
            Announce()
            Check(id, item[4] or not shown, SizeRow)
        end
        general[id], db.pettarget[id], general.frameDefaults = shared, own, defaults
        Announce()
    end
    -- An indicator's unit frames, read as their status rows read them (the group frames have their own default).
    local function Status(name)
        return function(scope, _, row)
            if scope:find("^gf_") then return nil end
            local spec = M.UnitPage.FindStatusSpec(scope, row.indicator)
            if name == "Size" then return M.UnitPage.ReadStatusSize(scope, spec) end
            local read = name == "Anchor" and M.UnitPage.ReadStatusString or M.UnitPage.ReadStatusNumber
            return read(scope, spec[name:lower()], spec["default" .. name], spec["legacy" .. name])
        end
    end
    for _, id in ipairs({ "leaderIconAnchor", "incomingResIndicatorAnchor", "levelIndicatorAnchor", "pvpIndicatorAnchor" }) do
        local row, shown = Check(id, "BOTTOM", Status("Anchor"))
        local offered = false
        for _, option in ipairs(row.args[2]) do offered = offered or option.value == shown end
        assert(offered, id .. " shows " .. tostring(shown) .. ", which All frames does not offer")
        assert(Own.Release({ row }))
        M.FrameDefaults.Slots(row, function(_, path, vote) assert(vote == shown, path .. " is " .. tostring(vote) .. " after the release") end)
        assert(M.Undo())
        mw:RunTimers()
    end
    -- Text-sized status indicators inherit the frame's nameFontSize when unsaved.
    Check("stanceIndicatorSize", 26, Status("Size"), 1)
    local nameSize = db.player.nameFontSize
    db.player.nameFontSize = 20
    Announce()
    Check("levelIndicatorSize", 26, Status("Size"))
    Check("stanceIndicatorSize", 26, Status("Size"), 1)
    db.player.nameFontSize = nameSize
    Announce()
    -- The keys older profiles hold for every status text.
    local g = db.general
    local anchor, text = g.statusTextAnchor, g.statusTextSize
    g.statusTextAnchor, g.statusTextSize = "TOP", 22
    Announce()
    Check("statusAFKTextAnchor", "BOTTOM", Status("Anchor"))
    Check("statusAFKTextSize", 31, Status("Size"))
    g.statusTextAnchor, g.statusTextSize = anchor, text
    -- Buff and Debuff icon sizes a profile never saved: the lane's own default, beside an All frames value that equals it and one apart.
    local lanes, defaults = M.DeepCopy(db.auras3.perUnit), g.frameDefaults
    for _, unit in ipairs({ "pet", "arena1" }) do
        local layout = lanes[unit] and db.auras3.perUnit[unit].layout
        if layout then layout.buffGroupIconSize, layout.debuffGroupIconSize = nil, nil end
    end
    M.UnitEditorAuraRows.Invalidate()
    for _, shown in ipairs({ 26, 24 }) do
        g.frameDefaults = { groupIconSize = shown }
        Announce()
        Check("groupIconSize", 30, function(_, path)
            local unit = path:match("^auras3%.perUnit%.(%a+)")
            return unit and SizeRow(unit, path)
        end)
    end
    db.auras3.perUnit, g.frameDefaults = lanes, defaults
    M.UnitEditorAuraRows.Invalidate()
    M.SyncExternalHistoryState()
end)

Case("edit", function()
    TextSizes()
    -- Party and Raid own their name size. Give Target a separate value too.
    local row = Row("nameFontSize")
    local access = Access(row)
    -- The unsaved Pet name size inherits the shared text size and follows.
    db.target.nameFontSize, db.pet.nameFontSize = 30, nil
    M.SyncExternalHistoryState()
    local party, raid = Value("gf_party.nameFontSize"), Value("gf_raid.nameFontSize")
    assert(access.get() == 14 and party ~= 14 and raid ~= 14)
    local overrides = db.general.frameDefaultOverrides
    access.write(20)
    assert(Value("player.nameFontSize") == 20 and Value("pet.nameFontSize") == 20, "the edit missed a following frame")
    assert(Value("target.nameFontSize") == 30, "the edit overwrote Target's own value")
    assert(Value("gf_party.nameFontSize") == party and Value("gf_raid.nameFontSize") == raid, "the edit overwrote a group's own value")
    assert(db.general.frameDefaultOverrides == overrides, "the edit wrote frameDefaultOverrides")
    access.write(22)
    assert(Value("player.nameFontSize") == 22 and Value("target.nameFontSize") == 30 and Value("gf_party.nameFontSize") == party)
    assert(OwnScopes(row):find("target", 1, true) and OwnScopes(row):find("party", 1, true))
    -- Once All frames reaches Target's value, Target owns nothing apart: the next edit takes it along.
    access.write(30)
    access.write(31)
    assert(Value("target.nameFontSize") == 31 and Value("gf_party.nameFontSize") == party, "Target kept a value equal to All frames")
end)

Case("flag", function()
    local row = Row("raidMarkerSize")
    local g = db.general
    g.frameDefaults = g.frameDefaults or {}
    g.frameDefaults.raidMarkerSize = 16
    db.player.raidMarkerSize, db.target.raidMarkerSize = 16, 30
    local flags = { ["player.raidMarkerSize"] = true, ["target.raidMarkerSize"] = true }
    g.frameDefaultOverrides = flags
    M.SyncExternalHistoryState()
    Access(row).write(18)
    assert(Value("player.raidMarkerSize") == 18, "a flagged Player that shows the All frames value did not follow")
    assert(Value("target.raidMarkerSize") == 30, "a flagged Target with its own value was overwritten")
    local count = 0
    for _ in pairs(flags) do count = count + 1 end
    assert(g.frameDefaultOverrides == flags and count == 2 and flags["player.raidMarkerSize"] and flags["target.raidMarkerSize"],
        "the edit changed frameDefaultOverrides")
    g.frameDefaultOverrides = nil
    Announce()
end)

Case("release", function()
    local row = Row("raidMarkerSize")
    local access = Access(row)
    db.target.raidMarkerSize, db.gf_raid.raidMarkerSize = 30, 9
    M.SyncExternalHistoryState()
    local before = OwnScopes(row)
    assert(before:find("raid", 1, true) and before:find("target", 1, true), "own raid marker frames: " .. before)
    local raid, shown = Value("gf_raid.raidMarkerSize"), access.get()
    local steps = Steps()
    assert(Own.Release({ row }, "raid"))
    assert(Steps() == steps + 1, "a release of one frame is not one step")
    assert(Value("gf_raid.raidMarkerSize") == shown and access.get() == shown, "Raid did not take the All frames value")
    assert(not (" " .. OwnScopes(row) .. " "):find(" raid ", 1, true), "Raid is still own after its release")
    assert(M.Undo())
    mw:RunTimers()
    assert(Value("gf_raid.raidMarkerSize") == raid and OwnScopes(row) == before, "Undo did not bring Raid's own value back")
    local kept = {}
    M.FrameDefaults.Slots(row, function(_, path, value) kept[path] = value end)
    assert(Own.Release({ row }))
    assert(Steps() == steps + 1 and OwnScopes(row) == "", "a release of every frame is not one step or left " .. OwnScopes(row))
    M.FrameDefaults.Slots(row, function(_, path, value) assert(value == shown, path .. " kept " .. tostring(value)) end)
    assert(M.Undo())
    mw:RunTimers()
    M.FrameDefaults.Slots(row, function(_, path, value) assert(value == kept[path], "Undo lost " .. path) end)
    local decimals = Row("cooldownDecimalSeconds")
    if client == "Forever" then
        assert(OwnScopes(decimals) == "party pet raid" and Own.Release({ decimals }, "raid"))
        assert(OwnScopes(decimals) == "party pet" and Steps() == steps + 1, "Raid did not release its own decimals alone")
        steps = steps + 1
    end
    assert(Own.Release({ decimals }, "raid") == false and Steps() == steps, "a release of nothing own made a step")
    if client == "Forever" then
        assert(M.Undo())
        mw:RunTimers()
        assert(OwnScopes(decimals) == "party pet raid", "Undo lost Raid's decimals")
    end
end)

Case("word", function()
    local row = Row("textLeft")
    local access = Access(row)
    local function Shows(scope, mode, word)
        assert(db[scope].textLeft == mode and (db[scope].textLeftCustom or "") == word, ("%s shows %s %s, not %s %s"):format(scope,
            tostring(db[scope].textLeft), tostring(db[scope].textLeftCustom), mode, word))
    end
    local function Owns(scope) return (" " .. OwnScopes(row) .. " "):find(" " .. scope .. " ", 1, true) ~= nil end
    -- Player and Party show their own word. Target follows, with a word left from an earlier choice.
    local shown = access.get()
    assert(shown ~= "CUSTOMTEXT" and not Owns("target"), "the fixture's All frames text")
    db.player.textLeft, db.player.textLeftCustom = "CUSTOMTEXT", "Me"
    db.gf_party.textLeft, db.gf_party.textLeftCustom = "CUSTOMTEXT", "Us"
    db.target.textLeftCustom = "Old"
    M.SyncExternalHistoryState()
    access.set("CUSTOMTEXT")
    mw:RunTimers()
    Shows("target", "CUSTOMTEXT", "")
    row.writeLabel("HP:")
    M.SyncExternalHistoryState()
    mw:RunTimers()
    Shows("target", "CUSTOMTEXT", "HP:")
    Shows("player", "CUSTOMTEXT", "Me")
    Shows("gf_party", "CUSTOMTEXT", "Us")
    assert(Owns("player") and Owns("party") and not Owns("target"), "own words: " .. OwnScopes(row))
    local slot = { savedKey = "player.textLeft", kind = "dropdown" }
    assert(Own.Side(slot, "player") == true, "the Player page does not mark its own word")
    -- One frame, one step, both ways; the frame page's button and the release of every frame do the same.
    local steps = Steps()
    assert(Own.Release({ row }, "party") and Steps() == steps + 1)
    Shows("gf_party", "CUSTOMTEXT", "HP:")
    Shows("player", "CUSTOMTEXT", "Me")
    assert(not Owns("party") and Owns("player"), "own after Party's release: " .. OwnScopes(row))
    assert(M.Undo())
    mw:RunTimers()
    Shows("gf_party", "CUSTOMTEXT", "Us")
    assert(Own.Back({ slot }, "player") and not Owns("player") and Owns("party"))
    Shows("player", "CUSTOMTEXT", "HP:")
    assert(M.Undo())
    mw:RunTimers()
    Shows("player", "CUSTOMTEXT", "Me")
    -- Another choice with a word of its own: the release brings the mode and the word.
    db.player.textLeft = "PERCENT"
    M.SyncExternalHistoryState()
    assert(Owns("player") and Own.Release({ row }) and OwnScopes(row) == "", "own after a release of every frame: " .. OwnScopes(row))
    Shows("player", "CUSTOMTEXT", "HP:")
    Shows("gf_party", "CUSTOMTEXT", "HP:")
    assert(M.Undo())
    mw:RunTimers()
    -- An own word outlives a new shared word and another shared choice; the frames that follow take both.
    db.player.textLeft = "CUSTOMTEXT"
    M.SyncExternalHistoryState()
    row.writeLabel("Life")
    Shows("target", "CUSTOMTEXT", "Life")
    access.set("PERCENT")
    assert(db.target.textLeft == "PERCENT")
    Shows("player", "CUSTOMTEXT", "Me")
    Shows("gf_party", "CUSTOMTEXT", "Us")
    db.player.textLeft, db.player.textLeftCustom = shown, nil
    db.gf_party.textLeft, db.gf_party.textLeftCustom = shown, nil
    access.set(shown)
    db.general.frameDefaults = nil
    -- Every frame got Custom Text on its own page, so All frames shows it unsaved. A word typed there saves the choice with it, and the
    -- All frames reset takes both back: no frame is left with an empty text.
    local frames = {}
    M.FrameDefaults.Slots(row, function(_, path) frames[#frames + 1] = path:match("^(.*)%.textLeft$") end)
    for _, frame in ipairs(frames) do db[frame].textLeft, db[frame].textLeftCustom = "CUSTOMTEXT", "Mine" end
    M.SyncExternalHistoryState()
    assert(access.get() == "CUSTOMTEXT" and row.readLabel() == "Mine")
    row.writeLabel("Life")
    local saved = db.general.frameDefaults
    assert(saved.textLeft == "CUSTOMTEXT" and saved.textLeftCustom == "Life", "a typed word saved no choice")
    M.FrameDefaults.Reset(db)
    for _, frame in ipairs(frames) do Shows(frame, "NONE", "") end
    for _, frame in ipairs(frames) do db[frame].textLeft, db[frame].textLeftCustom = shown, nil end
    db.general.frameDefaults = nil
    M.SyncExternalHistoryState()
    mw:RunTimers()
end)

Case("drag", function()
    TextSizes()
    local ui = Editor("all frames")
    local row
    for _, s in ipairs(ui.partByKey.Name.settings) do if s.id == "nameFontSize" then row = s end end
    assert(row and ui:Reveal("all frames", "Name", row))
    mw:RunTimers()
    local slider = assert(ui.unitEditorWidgets[row.key], "no All frames name size slider")
    local shown, party, raid = Access(row).get(), Value("gf_party.nameFontSize"), Value("gf_raid.nameFontSize")
    assert(party ~= shown and raid ~= shown, "Party and Raid do not own their name size")
    local steps, player = Steps(), Read(db, "player.nameFontSize")
    World.FireScript(slider, "OnMouseDown", "LeftButton")
    World.FireScript(slider, "OnValueChanged", party)
    assert(Value("player.nameFontSize") == party, "the drag did not pass Party's value")
    World.FireScript(slider, "OnValueChanged", party + 5)
    World.FireScript(slider, "OnMouseUp", "LeftButton")
    mw:RunTimers()
    assert(Value("player.nameFontSize") == party + 5, "the drag did not end on its last value")
    assert(Value("gf_party.nameFontSize") == party, "the drag captured Party's own value it passed")
    assert(Value("gf_raid.nameFontSize") == raid, "the drag overwrote Raid's own value")
    assert(Steps() == steps + 1, "the drag is not one step")
    assert(M.Undo())
    mw:RunTimers()
    assert(Read(db, "player.nameFontSize") == player and Value("gf_party.nameFontSize") == party and Access(row).get() == shown,
        "Undo did not bring the values before the drag back")
end)

-- The maximum health loss color, a real global with a per-frame override: Player owns the All frames color itself (it follows the
-- next write), Target owns another one (it keeps it). Returns the All frames editor with the color revealed on its section's
-- dots (a step's colors sit behind the dots of their section heading, UnitEditorHomes), the color and those dots.
local COLOR, KEYS = "general.tempMaxHealthColor", { "tempMaxHealthColorR", "tempMaxHealthColorG", "tempMaxHealthColorB" }
local function Near(a, b) return type(a) == "number" and math.abs(a - b) < 0.002 end
local function Is(t, r, g, b) return Near(t[KEYS[1]], r) and Near(t[KEYS[2]], g) and Near(t[KEYS[3]], b) end
local function ColorSetup()
    local g = db.general
    g.tempMaxHealthEnabled = true
    g[KEYS[1]], g[KEYS[2]], g[KEYS[3]] = 0.7, 0.1, 0.1
    for unit, rgb in pairs({ player = { 0.7, 0.1, 0.1 }, target = { 0.2, 0.2, 0.2 } }) do
        local conf = db[unit]
        conf.barStyle = conf.barStyle or {}
        for i, key in ipairs(KEYS) do conf.barStyle[key], conf[key] = true, rgb[i] end
    end
    M.SyncExternalHistoryState()
    local Overrides = M.UnitEditorOverrides
    assert(Overrides.FrameValue("player", "bar", "tempMaxHealthColor") == "same", "Player does not own the All frames color")
    assert(Overrides.FrameValue("target", "bar", "tempMaxHealthColor") == "own", "Target does not own another color")
    local ui = Editor("all frames")
    local part, s = Find(ui.parts, COLOR)
    assert(s and ui:Reveal("all frames", part.key, s), "no All frames row " .. COLOR)
    mw:RunTimers()
    local dots = ui.colorDots and ui.colorDots[s]
    assert(dots and dots:IsVisible() and dots:IsEnabled() and dots.dots.offered[s], COLOR .. " is not behind enabled dots")
    return ui, s, dots
end
local function ColorResult(steps, r, g, b, what)
    local Overrides = M.UnitEditorOverrides
    assert(Steps() == steps + 1, what .. " is not one step")
    assert(Is(db.general, r, g, b), what .. " did not reach All frames")
    assert(Overrides.FrameValue("player", "bar", "tempMaxHealthColor") == nil, what .. ": Player kept the old All frames color as its own")
    assert(Overrides.FrameValue("target", "bar", "tempMaxHealthColor") == "own" and Is(db.target, 0.2, 0.2, 0.2),
        what .. " took Target's own color")
    assert(M.Undo())
    mw:RunTimers()
    assert(Is(db.general, 0.7, 0.1, 0.1) and Overrides.FrameValue("player", "bar", "tempMaxHealthColor") == "same",
        "Undo of " .. what .. " lost Player's own color")
end

Case("picker", function()
    -- MenuWorld's ColorSelect gets the native texture slots the real picker uses (menu_group_homes_review_smoke).
    local create = mw.env.CreateFrame
    mw.env.CreateFrame = function(kind, ...)
        local frame = create(kind, ...)
        if kind == "ColorSelect" then
            local function Thumb(self, path)
                local region = self:CreateTexture()
                region:SetTexture(path)
                return region
            end
            function frame:SetColorWheelTexture(texture) self.wheelTexture = texture end
            function frame:SetColorValueTexture(texture) self.valueTexture = texture end
            function frame:SetColorWheelThumbTexture(path) self.wheelThumb = Thumb(self, path) end
            function frame:SetColorValueThumbTexture(path) self.valueThumb = Thumb(self, path) end
            function frame:GetColorWheelThumbTexture() return self.wheelThumb end
            function frame:GetColorValueThumbTexture() return self.valueThumb end
            function frame:SetColorRGB(r, g, b) self.r, self.g, self.b = r, g, b end
        end
        return frame
    end
    local _, s, dots = ColorSetup()
    local open, panel = M.Widgets.OpenColorContextPicker, nil
    M.Widgets.OpenColorContextPicker = function(...)
        panel = open(...)
        return panel
    end
    World.FireScript(dots, "OnClick", "LeftButton")
    M.Widgets.OpenColorContextPicker = open
    mw.env.CreateFrame = create
    assert(panel, "the color picker did not open")
    local label = dots.dots.offered[s].decl.colorLabel or s.label
    for _, owner in ipairs(panel.owners or EMPTY) do
        if owner._msuf2ColorLabel == label then panel:SetOwner(owner) end
    end
    assert(panel.owner and panel.owner._msuf2ColorLabel == label, "the picker has no " .. label)
    local steps = Steps()
    -- The drag passes Target's color: at the next tick All frames equals it, and a fresh own set would take Target along.
    panel:Apply(0.5, 0.5, 0.5)
    assert(mw.core.History.OpenHistoryTransaction(), "the picker drag runs outside a transaction")
    panel:Apply(0.2, 0.2, 0.2)
    panel:Apply(0.9, 0.8, 0.7)
    panel:Finish(false)
    mw:RunTimers()
    ColorResult(steps, 0.9, 0.8, 0.7, "the picker drag")
end)

Case("dots", function()
    -- The section dots' palette writes each color through its row's access (EditorRows' palette target), as the painter does.
    local _, s, dots = ColorSetup()
    local open, picked = M.Widgets.OpenColorContextPicker, nil
    M.Widgets.OpenColorContextPicker = function(_, owners) picked = owners end
    World.FireScript(dots, "OnClick", "LeftButton")
    M.Widgets.OpenColorContextPicker = open
    local label, owner = dots.dots.offered[s].decl.colorLabel or s.label, nil
    for _, item in ipairs(picked or EMPTY) do
        if item._msuf2ColorLabel == label then owner = item end
    end
    assert(owner, "the dots offer no " .. label)
    local steps = Steps()
    owner:_msuf2BeginColorInteraction()
    owner._msuf2OnColorChanged(0.3, 0.6, 0.9, 1)
    owner:_msuf2CommitColorInteraction()
    mw:RunTimers()
    ColorResult(steps, 0.3, 0.6, 0.9, "the dots write")
end)

Case("family", function()
    local boss, arena = M.SupportsFrameScope("boss"), M.SupportsFrameScope("arena")
    if not boss and not arena then return print("family: " .. client .. " has no boss or arena frames") end
    local row = Row("cooldownDecimalSeconds")
    local access = Access(row)
    if client == "Forever" then
        -- Start the family edit with no pre-existing Pet or group spell indicator overrides.
        assert(OwnScopes(row) == "party pet raid" and Own.Release({ row }))
        assert(OwnScopes(row) == "", "the initial release left own decimals")
    end
    local shown = access.get()
    local function Path(unit) return "auras3.perUnit." .. unit .. ".layoutShared.buffCooldownDecimalSeconds" end
    local function Set(unit, value)
        local perUnit = db.auras3.perUnit
        perUnit[unit] = perUnit[unit] or {}
        perUnit[unit].layoutShared = perUnit[unit].layoutShared or {}
        perUnit[unit].layoutShared.buffCooldownDecimalSeconds = value
    end
    if boss then Set("boss3", shown + 4) end
    if arena then Set("arena2", shown + 4) end
    M.SyncExternalHistoryState()
    -- Members per family as the client has them (boss1-5; arena1-3 on Mainline, arena1-5 on the classic clients).
    local members = mw.core.MSUF_Auras3.LaneKeySchema.UNIT_FAMILIES
    local family = {}
    for _, name in ipairs({ "boss", "arena" }) do
        for _, unit in ipairs(M.SupportsFrameScope(name) and members[name] or EMPTY) do
            if unit ~= "boss3" and unit ~= "arena2" then family[#family + 1] = unit end
        end
    end
    for _, frame in ipairs(Own.Frames(row)) do
        assert(frame.scope == "boss" or frame.scope == "arena", frame.scope .. " owns cooldown decimals")
        assert(frame.own == 1 and frame.total == 2 * #members[frame.scope], frame.scope .. " owns " .. frame.own .. "/" .. frame.total)
    end
    assert(OwnScopes(row) == (arena and boss and "arena boss" or boss and "boss" or "arena"), "own family frames: " .. OwnScopes(row))
    local overrides = db.general.frameDefaultOverrides
    access.write(shown + 1)
    for _, unit in ipairs(family) do assert(Value(Path(unit)) == shown + 1, unit .. " did not follow All frames") end
    if boss then assert(Value(Path("boss3")) == shown + 4, "the edit overwrote boss3's own value") end
    if arena then assert(Value(Path("arena2")) == shown + 4, "the edit overwrote arena2's own value") end
    assert(db.general.frameDefaultOverrides == overrides, "the edit wrote frameDefaultOverrides")
    local steps = Steps()
    assert(Own.Release({ row }, boss and "boss" or "arena"))
    assert(Steps() == steps + 1)
    assert(Value(Path(boss and "boss3" or "arena2")) == shown + 1, "the release missed the own family member")
    if boss and arena then assert(Value(Path("arena2")) == shown + 4 and OwnScopes(row) == "arena", "the boss release reached arena") end
end)

Case("global", function()
    Catalog()
    local key = "general.healthGlossStrength"
    local access = Access(assert(globals[key], "no All frames row " .. key))
    local g, Overrides = db.general, M.UnitEditorOverrides
    g.healthGlossEnabled, g.healthGlossStrength = true, 30
    db.player.barStyle, db.player.healthGlossStrength = { healthGlossStrength = true }, 30
    db.target.barStyle, db.target.healthGlossStrength = { healthGlossStrength = true }, 80
    M.SyncExternalHistoryState()
    assert(Overrides.FrameValue("player", "bar", "healthGlossStrength") == "same")
    assert(Overrides.FrameValue("target", "bar", "healthGlossStrength") == "own")
    local steps = Steps()
    access.write(60)
    assert(Steps() == steps + 1, "the global write is not one step")
    assert(g.healthGlossStrength ~= 30, "the global write did not reach All frames")
    assert(Overrides.FrameValue("player", "bar", "healthGlossStrength") == nil, "Player kept the old All frames value as its own")
    assert(Overrides.FrameValue("target", "bar", "healthGlossStrength") == "own" and db.target.healthGlossStrength == 80,
        "the global write took Target's own value")
    assert(OwnScopes(globals[key]) == "target", "own gloss frames: " .. OwnScopes(globals[key]))
    assert(M.Undo())
    mw:RunTimers()
    assert(g.healthGlossStrength == 30 and Overrides.FrameValue("player", "bar", "healthGlossStrength") == "same", "Undo lost Player's own value")
    assert(Own.Release({ globals[key] }, "target"))
    assert(Overrides.FrameValue("target", "bar", "healthGlossStrength") == nil and Steps() == steps + 1, "the release kept Target's value")
    assert(M.Undo())
end)

-- The bar mode (owner 2026-12-18, replaces the pick that cleared every frame's mode): a frame's mode apart from All frames is
-- own and survives a pick, one that shows the All frames mode follows it; a release brings the own one back.
Case("barmode", function()
    Catalog()
    local key = "general.barMode"
    local row, g, config = globals[key], db.general, mw.core.UF.Config
    local access = Access(row)
    assert(OwnScopes(row) == "", "a fresh profile owns bar modes: " .. OwnScopes(row))
    local kept = { g.barMode, g.darkMode, g.useClassColors }
    g.barMode, g.darkMode, g.useClassColors = "dark", true, false
    -- Player and Party show Dark Mode (they follow), Target and Raid have modes of their own.
    db.player.healthColorMode, db.target.healthColorMode = "DARK", "CLASS"
    db.gf_party.gfBarMode, db.gf_raid.gfBarMode = "dark", "CUSTOM"
    M.SyncExternalHistoryState()
    assert(OwnScopes(row) == "raid target", "own bar mode frames: " .. OwnScopes(row))
    local steps = Steps()
    access.write("unified")
    assert(Steps() == steps + 1, "the pick is not one step")
    assert(g.barMode == "unified" and db.player.healthColorMode == nil and db.gf_party.gfBarMode == nil,
        "the frames that showed the old mode did not follow the pick")
    assert(db.target.healthColorMode == "CLASS" and db.gf_raid.gfBarMode == "CUSTOM", "the pick cleared a frame's own mode")
    assert(OwnScopes(row) == "raid target", "own bar mode frames after the pick: " .. OwnScopes(row))
    config.Refresh()
    assert(config.GetSpec("player").health.mode:lower() == "unified" and config.GetSpec("target").health.mode:lower() == "class",
        "the frames do not draw the modes the pick left them")
    assert(M.Undo())
    mw:RunTimers()
    assert(g.barMode == "dark" and db.player.healthColorMode == "DARK" and db.gf_party.gfBarMode == "dark"
        and db.target.healthColorMode == "CLASS", "Undo did not bring the modes before the pick back")
    -- The release of one frame, then of every frame: one step each.
    assert(Own.Release({ row }, "target"))
    assert(Steps() == steps + 1 and db.target.healthColorMode == nil and db.gf_raid.gfBarMode == "CUSTOM"
        and OwnScopes(row) == "raid", "the release of Target: " .. OwnScopes(row))
    assert(M.Undo())
    mw:RunTimers()
    assert(db.target.healthColorMode == "CLASS", "Undo did not bring Target's own mode back")
    assert(Own.Release({ row }))
    assert(Steps() == steps + 1 and db.target.healthColorMode == nil and db.gf_raid.gfBarMode == nil and OwnScopes(row) == "",
        "the release of every frame left " .. OwnScopes(row))
    assert(M.Undo())
    mw:RunTimers()
    -- The Health gradient switch picks Gradient for a while: the following frames go along and come back on Off, own modes stay.
    local gradient = Access(assert(globals["general.enableHealthGradient"], "no All frames Health gradient switch"))
    gradient.write(true)
    assert(g.barMode == "gradient" and db.player.healthColorMode == nil and db.gf_party.gfBarMode == nil, "the gradient switch left a follower behind")
    assert(db.target.healthColorMode == "CLASS" and db.gf_raid.gfBarMode == "CUSTOM", "the gradient switch cleared a frame's own mode")
    gradient.write(false)
    assert(g.barMode == "dark" and db.player.healthColorMode == "DARK" and db.gf_party.gfBarMode == "dark"
        and db.target.healthColorMode == "CLASS", "the gradient switch's Off did not bring the modes back")
    db.player.healthColorMode, db.target.healthColorMode, db.gf_party.gfBarMode, db.gf_raid.gfBarMode = nil, nil, nil, nil
    g.barMode, g.darkMode, g.useClassColors = kept[1], kept[2], kept[3]
    M.SyncExternalHistoryState()
end)

Case("powertexture", function()
    Catalog()
    local units, groupParts = M.EditorShell.Module("unitframes").adapter, M.EditorShell.Module("groupframes").adapter
    for _, field in ipairs({ "powerBarTexture", "powerBarBgTexture" }) do
        local row = assert(globals["bars." .. field], "no All frames row " .. field)
        local bars, kept = db.bars, db.bars[field]
        assert(OwnScopes(row) == "", "a fresh profile owns " .. field .. ": " .. OwnScopes(row))
        -- Player and Party name the shared texture, Target has another one, Raid its own health bar texture.
        bars[field], db.player[field], db.target[field], db.gf_party[field], db.gf_raid[field] = "Flat", "Flat", "Blizzard", "Flat", ""
        M.SyncExternalHistoryState()
        assert(OwnScopes(row) == "raid target", "own " .. field .. " frames: " .. OwnScopes(row))
        for scope, own in pairs({ player = false, target = true, gf_party = false, gf_raid = true }) do
            local group = scope:match("^gf_(.+)")
            local _, setting = Find(group and groupParts.Parts(group) or units.Parts(scope), scope .. "." .. field)
            assert(Own.Side(setting, scope) == own, scope .. "'s " .. field .. " row: own " .. tostring(Own.Side(setting, scope)))
        end
        local _, target = Find(units.Parts("target"), "target." .. field)
        local steps = Steps()
        assert(Own.Holds("target") and Own.Comparison(target, "target"):find("Flat", 1, true), "no mark or values for Target's " .. field)
        assert(Own.Back({ target }, "target") and Steps() == steps + 1 and db.target[field] == "", "Use All frames kept Target's " .. field)
        assert(M.Undo())
        mw:RunTimers()
        steps = Steps()
        Access(row).write("Solid")
        assert(Steps() == steps + 1 and bars[field] == "Solid", "the " .. field .. " pick is not one step")
        assert(db.player[field] == "" and db.gf_party[field] == nil, "a frame that showed the old " .. field .. " did not follow the pick")
        assert(db.target[field] == "Blizzard" and db.gf_raid[field] == "", "the pick took a frame's own " .. field)
        assert(M.Undo())
        mw:RunTimers()
        assert(db.player[field] == "Flat" and db.gf_party[field] == "Flat", "Undo lost the " .. field .. " before the pick")
        assert(Own.Release({ row }) and Steps() == steps + 1 and OwnScopes(row) == "", "the release left " .. OwnScopes(row))
        assert(db.target[field] == "" and db.gf_raid[field] == nil, "the release kept an own " .. field)
        assert(M.Undo())
        mw:RunTimers()
        assert(OwnScopes(row) == "raid target", "Undo of the release lost an own " .. field)
        bars[field], db.player[field], db.target[field], db.gf_party[field], db.gf_raid[field] = kept, "", "", nil, nil
        M.SyncExternalHistoryState()
    end
end)

-- The castbar text sizes of a frame against the shared ones (0: the font size; a time 0: the frame's spell text size).
Case("castfont", function()
    Catalog()
    local spell, time = globals["general.castbarSpellNameFontSize"], globals["general.castbarTimeFontSize"]
    local fresh = (M.SupportsFrameScope("boss") and "boss " or "") .. (M.SupportsFrameScope("focus") and "focus " or "") .. "player target"
    assert(OwnScopes(spell) == fresh and OwnScopes(time) == "", "unexpected factory castbar sizes: " .. OwnScopes(spell))
    local g = db.general
    local keys = { "fontSize", "castbarSpellNameFontSize", "castbarTimeFontSize", "castbarPlayerSpellNameFontSize",
        "castbarTargetSpellNameFontSize", "castbarPlayerTimeFontSize", "castbarTargetTimeFontSize", "castbarFocusSpellNameFontSize",
        "castbarFocusTimeFontSize", "bossCastSpellNameFontSize", "bossCastTimeFontSize" }
    local kept = {}
    for i, k in ipairs(keys) do
        kept[i] = g[k]
        if i > 3 then g[k] = nil end
    end
    M.SyncExternalHistoryState()
    assert(OwnScopes(spell) == "" and OwnScopes(time) == "", "inherited castbar text sizes are own")
    -- Player's spell size is the one it shows anyway (the font size), Target's is its own; the times alike against a shared 12.
    g.fontSize, g.castbarSpellNameFontSize, g.castbarTimeFontSize = 14, 0, 12
    g.castbarPlayerSpellNameFontSize, g.castbarTargetSpellNameFontSize = 14, 18
    g.castbarPlayerTimeFontSize, g.castbarTargetTimeFontSize = 12, 9
    M.SyncExternalHistoryState()
    assert(OwnScopes(spell) == "target" and OwnScopes(time) == "target", "own castbar sizes: " .. OwnScopes(spell) .. " / " .. OwnScopes(time))
    local steps = Steps()
    Access(spell).write(16)
    assert(Steps() == steps + 1 and g.castbarSpellNameFontSize == 16, "the shared spell size write is not one step")
    assert(g.castbarPlayerSpellNameFontSize == nil and g.castbarTargetSpellNameFontSize == 18, "the write did not keep the own size alone")
    Access(time).write(13)
    assert(g.castbarPlayerTimeFontSize == nil and g.castbarTargetTimeFontSize == 9 and OwnScopes(time) == "target",
        "the shared time size write did not keep the own size alone")
    assert(M.Undo() and M.Undo())
    mw:RunTimers()
    assert(g.castbarSpellNameFontSize == 0 and g.castbarPlayerSpellNameFontSize == 14 and g.castbarPlayerTimeFontSize == 12,
        "Undo did not bring the sizes back")
    assert(Own.Release({ spell }, "target"))
    assert(Steps() == steps + 1 and g.castbarTargetSpellNameFontSize == nil and OwnScopes(spell) == "", "the release kept Target's size")
    assert(M.Undo())
    mw:RunTimers()
    assert(g.castbarTargetSpellNameFontSize == 18, "Undo did not bring Target's own size back")
    -- With shared time on Auto (0), changing shared spell size invalidates the cached time own list.
    g.fontSize, g.castbarSpellNameFontSize, g.castbarTimeFontSize = 14, 14, 0
    g.castbarPlayerSpellNameFontSize, g.castbarTargetSpellNameFontSize = nil, nil
    g.castbarPlayerTimeFontSize, g.castbarTargetTimeFontSize = 14, nil
    M.SyncExternalHistoryState()
    assert(OwnScopes(time) == "", "Player time matched Auto spell size before change: " .. OwnScopes(time))
    Access(spell).write(19)
    assert(OwnScopes(time) == "player", "changing shared spell size left cached time own list stale: " .. OwnScopes(time))
    assert(Own.Release({ time }, "player") and g.castbarPlayerTimeFontSize == nil and OwnScopes(time) == "",
        "releasing Player time after shared spell size change failed")
    assert(M.Undo())
    mw:RunTimers()
    assert(g.castbarPlayerTimeFontSize == 14 and OwnScopes(time) == "player", "Undo did not restore Player time override")
    Access(spell).write(14)
    assert(OwnScopes(time) == "", "returning shared spell size to 14 left Player time listed: " .. OwnScopes(time))
    -- A Player spell size of 0 is Auto: its time still follows the shared spell size.
    g.castbarSpellNameFontSize, g.castbarPlayerSpellNameFontSize, g.castbarPlayerTimeFontSize = 22, 0, 22
    M.SyncExternalHistoryState()
    assert(OwnScopes(time) == "", "Player time at the shared size counts as its own beside an Auto spell size")
    g.castbarPlayerTimeFontSize = 14
    M.SyncExternalHistoryState()
    assert(OwnScopes(time) == "player", "Player's own time size is missing beside an Auto spell size")
    for i, k in ipairs(keys) do g[k] = kept[i] end
    M.SyncExternalHistoryState()
end)

------------------------------------------------------------------ the page: counts, chips, marks
-- The step rows, a step row's orange count (nil: none shown), the own chip blocks the open step lists.
local function StepRow(ui, home)
    for _, row in ipairs(ui.listRows) do
        if row.stepHome == home and row:IsShown() then return row end
    end
end
local function CountOf(ui, home)
    local row = assert(StepRow(ui, home), "no list row for " .. home.key)
    return row.stepCount and row.stepCount:IsShown() and tonumber(row.stepCount:GetText()) or nil
end
local function Blocks(ui)
    local list = {}
    for _, entry in ipairs(ui.entries) do
        local key = entry.custom and entry.custom.key
        local id = key and key:match("^ownframes:(.+)$")
        if id then list[id] = assert(ui.currentRows.widgets[key], "no block frame for " .. id) end
    end
    return list
end
-- What the own values computed: the step's rows and a section's, each row once, as a fresh inspection.
local function StepRows(ui, home, sectionId)
    local list, seen = {}, {}
    for _, record in ipairs(M.UnitEditorHomes.Settings(ui, home)) do
        local s, key = record.setting, Own.Key(record.setting)
        if key and not seen[key] and (not sectionId or record.section.id == sectionId) and ui.mod.adapter.IsAvailable(s, "all frames") then
            seen[key], list[#list + 1] = true, s
        end
    end
    return list
end
local function DistinctOwn(list)
    local seen, n = {}, 0
    for _, s in ipairs(list) do
        for _, frame in ipairs(Own.Frames(s)) do
            if not seen[frame.scope] then seen[frame.scope], n = true, n + 1 end
        end
    end
    return n
end
local function Counted(fn)
    local n, slots, value = 0, M.FrameDefaults.Slots, M.UnitEditorOverrides.FrameValue
    M.FrameDefaults.Slots = function(...) n = n + 1 return slots(...) end
    M.UnitEditorOverrides.FrameValue = function(...) n = n + 1 return value(...) end
    fn()
    M.FrameDefaults.Slots, M.UnitEditorOverrides.FrameValue = slots, value
    return n
end
local function AllFrames()
    local ui = assert(M.EditorPilot.Open("all frames"))
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 2400)
    ui.listScroll:SetHeight(2000)
    ui:Layout()
    return ui
end
-- Another page: in the game the editor's body hides with its page (the fixture fires that hide).
local function Leave(ui)
    M.SelectPage("home")
    World.FireScript(ui.body, "OnHide")
    mw:RunTimers()
end

-- The page opens without own work: no count, no chip. The timers learn every step; each count is the step's distinct own frames.
-- Another page and back with no write in between does no own work and shows the counts and chips at once.
Case("cold", function()
    Catalog()
    db.target.nameFontSize = 30
    M.SyncExternalHistoryState()
    local ui = AllFrames()
    mw:RunTimers()
    Leave(ui)
    -- A menu open marks the menu data dirty: every own value is read again.
    M.MarkMenuDataDirty()
    local work = Counted(function() ui = AllFrames() end)
    assert(work == 0, "the page open inspected " .. work .. " own values")
    for _, home in ipairs(ui.homes) do assert(CountOf(ui, home) == nil, home.key .. " shows a count before it was learned") end
    assert(next(Blocks(ui)) == nil, "the open step shows own chips before they were learned")
    work = Counted(function() mw:RunTimers() end)
    assert(work > 0, "the timers learned nothing")
    local shown = 0
    for _, home in ipairs(ui.homes) do
        local want = DistinctOwn(StepRows(ui, home))
        assert(CountOf(ui, home) == (want > 0 and want or nil), home.key .. " counts " .. tostring(CountOf(ui, home)) .. ", " .. want .. " own")
        if want > 0 then shown = shown + 1 end
    end
    assert(shown >= 3, "only " .. shown .. " steps have own frames")
    -- Texts, where Target's name size is its own: the open section lists its own frames as chips.
    M.NavigateMenu(M.UnitEditorHomes.Open, ui, "Texts")
    mw:RunTimers()
    assert(ui.homeKey == "Texts", "Texts did not open")
    local blocks = Blocks(ui)
    assert(next(blocks), "Texts shows no own chips")
    for id, block in pairs(blocks) do
        local want = DistinctOwn(StepRows(ui, ui.homes.byKey.Texts, id))
        local chips = 0
        for _, chip in ipairs(block.chips) do if chip:IsShown() then chips = chips + 1 end end
        assert(chips == want and block.same:IsShown(), id .. " shows " .. chips .. " chips, " .. want .. " own")
    end
    Leave(ui)
    work = Counted(function()
        ui = AllFrames()
        mw:RunTimers()
    end)
    assert(work == 0, "a reopen without a write inspected " .. work .. " own values")
    assert(CountOf(ui, ui.homes.byKey.Texts) and next(Blocks(ui)), "the reopen does not show the learned counts and chips")
    db.target.nameFontSize = nil
    M.SyncExternalHistoryState()
end)

-- A chip writes exactly the own slots of its frame, "All the same" exactly those of every own frame: one undo step each.
Case("chips", function()
    Catalog()
    local ui = AllFrames()
    M.NavigateMenu(M.UnitEditorHomes.Open, ui, "Texts")
    mw:RunTimers()
    assert(ui.homeKey == "Texts", "Texts did not open")
    local id, block = next(Blocks(ui))
    assert(block, "Texts shows no own chips")
    local list = StepRows(ui, ui.homes.byKey.Texts, id)
    -- Every slot of every field before, the own ones of the section's rows, and the All frames value they take.
    local function Snapshot()
        local all = {}
        for _, row in pairs(rows) do M.FrameDefaults.Slots(row, function(_, path, value) all[path] = value end) end
        return all
    end
    local own, shows = {}, {}
    for _, s in ipairs(list) do
        assert(s.frameDefault, id .. " lists a row without slots: " .. tostring(s.savedKey))
        shows[s] = Access(s).get()
        M.FrameDefaults.Slots(s, function(scope, path) if Own.Owns(s, path) then own[path] = { scope = scope, row = s } end end)
    end
    local function Check(before, scope, what)
        local after = Snapshot()
        for path, value in pairs(before) do
            local slot = own[path]
            if slot and (scope == nil or slot.scope == scope) then
                assert(after[path] == shows[slot.row], what .. " left " .. path .. " at " .. tostring(after[path]))
            else
                assert(after[path] == value, what .. " wrote " .. path .. " (" .. tostring(value) .. " to " .. tostring(after[path]) .. ")")
            end
        end
    end
    local chip = block.chips[1]
    local scope, steps, before = chip.scope, Steps(), Snapshot()
    World.FireScript(chip, "OnClick", "LeftButton")
    assert(Steps() == steps + 1, "the chip is not one undo step")
    Check(before, scope, "the " .. scope .. " chip")
    mw:RunTimers()
    local after = Blocks(ui)[id]
    for _, shown in ipairs(after and after.chips or EMPTY) do
        assert(not (shown:IsShown() and shown.scope == scope), scope .. " still shows its chip")
    end
    assert(M.Undo())
    mw:RunTimers()
    Check(before, "", "Undo of the chip")
    block = assert(Blocks(ui)[id], "Undo did not bring the chips back")
    steps = Steps()
    World.FireScript(block.same, "OnClick", "LeftButton")
    assert(Steps() == steps + 1, "All the same is not one undo step")
    Check(before, nil, "All the same")
    mw:RunTimers()
    assert(not Blocks(ui)[id], id .. " keeps its chips after All the same")
    assert(M.Undo())
    mw:RunTimers()
    Check(before, "", "Undo of All the same")
end)

-- An open row frames own carries the orange mark; a release takes it away, Undo brings it back.
Case("marks", function()
    Catalog()
    db.target.nameFontSize = 30
    M.SyncExternalHistoryState()
    local ui = AllFrames()
    local row = Row("nameFontSize")
    assert(ui:Reveal("all frames", "Name", row))
    mw:RunTimers()
    local holder = assert(ui.currentRows.widgets[row.key], "the name size row is not shown")
    assert(holder.ownMark and holder.ownMark:IsShown(), "the name size row frames own carries no mark")
    assert(Own.Release({ row }))
    ui:RefreshSelection()
    mw:RunTimers()
    assert(not holder.ownMark:IsShown(), "the released name size row keeps its mark")
    assert(M.Undo())
    mw:RunTimers()
    assert(holder.ownMark:IsShown(), "Undo did not bring the mark back")
    db.target.nameFontSize = nil
    M.SyncExternalHistoryState()
end)

-- An indicator text without a size of its own has its frame's name size, a Ghost, AFK or DND text without a value of its own the
-- Dead / Offline text's: their rows show a write of that row as a fresh read does.
Case("heirs", function()
    TextSizes()
    Catalog()
    local function Shown()
        local list = {}
        for id, row in pairs(rows) do list[id] = tostring(Own.Value(row)) .. ", own " .. OwnScopes(row) end
        return list
    end
    local sources = { { "nameFontSize", 20, "levelIndicatorSize", "raceIndicatorSize", "classTextIndicatorSize", "raidGroupNameSize",
        "stanceIndicatorSize" } }
    for name, value in pairs({ Size = 20, Layer = 4, Anchor = "TOPLEFT", OffsetX = 9, OffsetY = 11 }) do
        sources[#sources + 1] = { "statusText" .. name, value, "statusGhostText" .. name, "statusAFKText" .. name, "statusDNDText" .. name }
    end
    for _, item in ipairs(sources) do
        local source, value = item[1], item[2]
        Announce()
        Shown()
        Access(Row(source)).write(value)
        local after = Shown()
        for i = 3, #item do
            local shown = Own.Value(Row(item[i]))
            assert(shown == value, item[i] .. " shows " .. tostring(shown) .. " after " .. source .. " was set to " .. value)
        end
        Announce()
        for id, fresh in pairs(Shown()) do
            assert(after[id] == fresh, id .. " shows " .. after[id] .. " after " .. source .. " was set to " .. value .. ", not " .. fresh)
        end
        assert(M.Undo())
        mw:RunTimers()
    end
    local priorSteps = Steps()
    Access(Row("nameFontSize")).write(20)
    for _, id in ipairs({ "levelIndicatorSize", "raceIndicatorSize", "classTextIndicatorSize", "raidGroupNameSize" }) do
        local access = Access(Row(id))
        access.write(14)
        assert(db.general.frameDefaults[id] == 14 and Own.Value(Row(id)) == 14,
            id .. " did not keep a direct first edit equal to its initial size")
        access.write(16)
        access.write(14)
        assert(db.general.frameDefaults[id] == 14 and Own.Value(Row(id)) == 14,
            id .. " released its explicit All frames value when returning to its initial size")
        local own = {}
        for _, frame in ipairs(Own.Frames(Row(id))) do own[frame.scope] = true end
        for _, scope in ipairs({ "player", "target", "focus", "pet", "targettarget", "focustarget", "pettarget", "boss1", "party", "raid", "mythicraid" }) do
            local pathValue = Value(scope .. "." .. id)
            if pathValue ~= nil and not own[scope] then
                assert(pathValue == 14, scope .. " did not follow All frames " .. id .. " = 14")
            end
        end
    end
    Access(Row("nameFontSize")).write(22)
    for _, id in ipairs({ "levelIndicatorSize", "raceIndicatorSize", "classTextIndicatorSize", "raidGroupNameSize" }) do
        assert(Own.Value(Row(id)) == 14, id .. " stopped following its explicit All frames size after a name size edit")
        Access(Row(id)).write(20)
        assert(db.general.frameDefaults[id] == nil and Own.Value(Row(id)) == 22,
            id .. " did not release back to the current inherited name size")
    end
    while Steps() > priorSteps do
        assert(M.Undo())
        mw:RunTimers()
    end
    -- The state texts share a section: the rows on screen are read again.
    local ui = AllFrames()
    local function Slider(id)
        local row = Row(id)
        assert(ui:Reveal("all frames", "Status text", row))
        mw:RunTimers()
        return assert(ui.unitEditorWidgets[row.key], "no slider for " .. id)
    end
    local ghost, dead = Slider("statusGhostTextSize"), Slider("statusTextSize")
    assert(ghost:IsVisible() and ghost:GetValue() ~= 20, "the Ghost size is not on screen or already 20")
    World.FireScript(dead, "OnValueChanged", 20)
    assert(ghost:GetValue() == 20, "the Ghost size on screen stays at " .. ghost:GetValue() .. " after the Dead / Offline size was set to 20")
    mw:RunTimers()
    assert(M.Undo())
    mw:RunTimers()
    Leave(ui)
end)

-- The saved paths whose values differ between two copies of the profile.
local function Copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = Copy(v) end
    return out
end
local function Diff(a, b, path, out)
    if type(a) == "table" and type(b) == "table" then
        for k, v in pairs(a) do Diff(v, b[k], (path and path .. "." or "") .. tostring(k), out) end
        for k, v in pairs(b) do if a[k] == nil then Diff(nil, v, (path and path .. "." or "") .. tostring(k), out) end end
    elseif a ~= b then
        out[#out + 1] = path
    end
    return out
end
-- A frame page's row and what carries its own state: the row (its mark and button) or its tile group (dot and button).
local function OwnFace(ui, setting)
    local row = ui.currentRows.widgets[setting.key]
    if row then return row, row.styleCustomMark, row.styleDefault, row end
    for _, holder in pairs(ui.currentRows.widgets) do
        for _, entry in ipairs(type(holder) == "table" and holder.entries or EMPTY) do
            if entry.setting == setting then return entry.frame, holder.ownDot, holder.ownBack, holder end
        end
    end
end
local function Shown(region) return region ~= nil and region:IsShown() end
local function ListDot(ui)
    local home = ui.homes.byKey[ui.homeKey]
    for _, row in ipairs(ui.listRows) do
        if row:IsShown() and row.homeShown == home then
            if not Shown(row.ownDot) then return false end
            local body = row._msuf2TTBody and row._msuf2TTBody(row)
            assert(body and body:find(" -> ", 1, true), ui.scope .. ": no All frames comparison for " .. home.key)
            return true
        end
    end
    return false
end

-- Frame pages (UnitEditorOverrides.StyleActions, EditorTiles OwnTiles, UnitEditorHomes' list dots): one pushed field, one real
-- global and the bar mode per page.
Case("framepage", function()
    local g = db.general
    local kept = Copy(db)
    -- Inherit the name format so its compound row does not take the first dot ahead of Name size.
    db.gf_party.fontOverride, db.gf_party.fontStyle = false, nil
    g.barMode, g.darkMode, g.useClassColors, g.healthGlossEnabled, g.healthGlossStrength = "dark", true, false, true, 30
    for _, page in ipairs({
        { scope = "target", conf = "target", rows = {
            { "target.nameFontSize", 30 }, { "target.healthGlossStrength", 80, flag = true }, { "target.healthColorMode", "CLASS" } } },
        { scope = "party", conf = "gf_party", rows = {
            { "gf_party.nameFontSize", 30 }, { "gf_party.healthGlossStrength", 80, flag = true }, { "gf_party.gfBarMode", "CLASS" } } },
    }) do
        local conf = db[page.conf]
        for _, item in ipairs(page.rows) do
            local key = item[1]:match("%.(.+)$")
            conf[key] = item[2]
            if item.flag then conf.barStyle = { [key] = true } end
        end
        M.SyncExternalHistoryState()
        local ui = Editor(page.scope)
        ui.listScroll:SetHeight(2000)
        ui:Layout()
        for _, item in ipairs(page.rows) do
            local part, setting = Find(ui.parts, item[1])
            assert(setting, page.scope .. ": no row " .. item[1])
            local where = page.scope .. " " .. item[1]
            assert(ui:Reveal(ui.scope, part.key, setting))
            mw:RunTimers()
            local row, mark, button, carrier = OwnFace(ui, setting)
            assert(row and row.styleOwn and Shown(mark) and Shown(button), where .. ": own shows no mark or All frames button")
            assert(ListDot(ui), where .. ": the list row shows no orange dot")
            local height = carrier:GetHeight()
            local before, steps = Copy(db), Steps()
            World.FireScript(button, "OnClick", "LeftButton")
            mw:RunTimers()
            assert(Steps() == steps + 1, where .. ": the All frames button is not one undo step")
            for _, path in ipairs(Diff(before, db, nil, {})) do
                assert(path:find("^" .. page.conf .. "%.") or (path .. "."):find("^general%.frameDefaults%."),
                    where .. ": the All frames button wrote " .. path)
            end
            assert(not row.styleOwn and not Shown(mark) and not Shown(button) and carrier:GetHeight() == height,
                where .. ": the row still shows own or changed its height")
            assert(M.Undo())
            mw:RunTimers()
            assert(row.styleOwn and Shown(mark) and carrier:GetHeight() == height, where .. ": Undo did not bring the own value back")
            World.FireScript(button, "OnClick", "LeftButton")
            mw:RunTimers()
        end
        -- Following, the bar mode's tiles light the All frames mode and a dropdown names the value it follows.
        local _, mode = Find(ui.parts, page.rows[3][1])
        local face = select(4, OwnFace(ui, mode)).widgets[mode.key]
        for _, tile in ipairs(face.buttons) do
            assert((tile._msuf2Active == true) == (tostring(tile._msuf2Value):lower() == "dark"), page.scope .. ": the lit tile is not Dark")
        end
        local slantedPart, slanted = Find(ui.parts, page.conf .. ".slantedBarDirection")
        assert(slanted and ui:Reveal(ui.scope, slantedPart.key, slanted))
        mw:RunTimers()
        local text = ui.unitEditorWidgets[slanted.key]._msuf2Label:GetText()
        assert(text == M.Tr("Right edge: lower corner"), page.scope .. ": the following slant direction reads " .. tostring(text))
        -- Another page and back with no write in between: no own work. The home is left plain (a pending reveal lists its view
        -- again on every refresh, own colors included).
        assert(ui:SelectPart(slantedPart.key))
        mw:RunTimers()
        M.SelectPage("home")
        World.FireScript(ui.body, "OnHide")
        mw:RunTimers()
        local work = Counted(function()
            Editor(page.scope)
            mw:RunTimers()
        end)
        assert(work == 0, page.scope .. ": a reopen without a write inspected " .. work .. " own values")
    end
    for key, value in pairs(kept) do db[key] = value end
    M.SyncExternalHistoryState()
end)

-- An indicator size is placed in the preview (no row): the status tile group carries its own state, the list row its dot.
Case("held", function()
    local kept = Copy(db)
    for _, page in ipairs({ { scope = "target", conf = "target" }, { scope = "party", conf = "gf_party" } }) do
        local key, conf = page.conf .. ".raidMarkerSize", db[page.conf]
        local ui = Editor(page.scope)
        ui.listScroll:SetHeight(2000)
        ui:Layout()
        local _, setting = Find(ui.parts, key)
        assert(setting and setting.previewSize, page.scope .. ": the raid marker size is not a preview size")
        M.UnitEditorHomes.Open(ui, "Status icons")
        mw:RunTimers()
        local function Group()
            for _, entry in ipairs(ui.entries) do
                local id = entry.custom and entry.custom.key
                if id and id:find("^tiles:Status icons/icons:") then return ui.currentRows.widgets[id] end
            end
        end
        local group = assert(Group(), page.scope .. ": Status icons shows no status tile group")
        local function Owned() return Shown(group.ownDot) and Shown(group.ownBack) end
        -- What the home owns from the start (a fresh group frame keeps its own text sizes) follows first.
        local all = {}
        for _, p in ipairs(ui.homes.byKey["Status icons"].parts) do
            for _, s in ipairs(p.settings) do all[#all + 1] = s end
        end
        Own.Back(all, page.conf)
        ui:RefreshSelection()
        mw:RunTimers()
        assert(not Shown(group.ownDot) and not Shown(group.ownBack) and not ListDot(ui), page.scope .. ": Status icons still shows own")
        conf.raidMarkerSize = Value(key) + 6
        M.SyncExternalHistoryState()
        ui:RefreshSelection()
        mw:RunTimers()
        assert(Owned(), page.scope .. ": an own raid marker size shows no dot or All frames button on the status tiles")
        assert(ListDot(ui), page.scope .. ": an own raid marker size shows no dot on the Status icons list row")
        local before, steps = Copy(db), Steps()
        World.FireScript(group.ownBack, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(Steps() == steps + 1, page.scope .. ": the All frames button is not one undo step")
        local wrote = Diff(before, db, nil, {})
        for _, path in ipairs(wrote) do
            assert(path == key or (path .. "."):find("^general%.frameDefaults%."), page.scope .. ": the All frames button wrote " .. path)
        end
        assert(Value(key) == Own.Value(Own.Of(setting, page.conf).pushed) and Own.Side(setting, page.conf) == false,
            page.scope .. ": the raid marker size does not follow All frames")
        assert(not Shown(group.ownDot) and not Shown(group.ownBack) and not ListDot(ui), page.scope .. ": the dot stays after the click")
        assert(M.Undo())
        mw:RunTimers()
        assert(Value(key) == before[page.conf].raidMarkerSize and Owned() and ListDot(ui), page.scope .. ": Undo did not bring the own size back")
    end
    for k, value in pairs(kept) do db[k] = value end
    M.SyncExternalHistoryState()
end)

-- Raid and Mythic raid share the lanes' text style: their rows write both and read Raid's, so a release of one slot reaches both.
-- Icon size, spell indicator style and every other key stay each one's own; without Mythic raid only Raid is written.
Case("raidpair", function()
    -- The cases before put copies of the group tables back.
    mw.core.GF.InvalidateConfCache()
    local row, kept = Row("cooldownTextSize"), Copy(db)
    local shown = Own.Value(row)
    local function Lane(scope, lane) return db["gf_" .. scope].auras[lane] end
    -- Runs one release as one undo step: exactly these group paths change, and Undo brings each back.
    local function Released(what, release, expect)
        M.SyncExternalHistoryState()
        local before, steps = Copy(db), Steps()
        assert(release(), what .. " released nothing")
        assert(Steps() == steps + 1, what .. " is not one undo step")
        local wrote = {}
        for _, path in ipairs(Diff(before, db, nil, {})) do
            if path:find("^gf_") then wrote[#wrote + 1] = path end
        end
        table.sort(wrote)
        table.sort(expect)
        assert(table.concat(wrote, " ") == table.concat(expect, " "), what .. " wrote " .. table.concat(wrote, " "))
        for _, path in ipairs(expect) do assert(Read(db, path) == shown, path .. " is " .. tostring(Read(db, path)) .. " after " .. what) end
        assert(M.Undo())
        for _, path in ipairs(expect) do assert(Read(db, path) == Read(before, path), "Undo of " .. what .. " lost " .. path) end
        mw:RunTimers()
    end
    local chip = { "gf_raid.spellIndicators.style.cooldownSize" }
    for _, lane in ipairs({ "buff", "debuff", "externals" }) do
        chip[#chip + 1] = "gf_raid.auras." .. lane .. ".cooldownSize"
        if mythic then
            local path = "gf_mythicraid.auras." .. lane .. ".cooldownSize"
            local _, setting = Find(M.EditorShell.Module("groupframes").adapter.Parts("mythicraid"), path)
            local access = assert(M.EditorSpecs.RowAccess(assert(setting, "no row " .. path), "gf_mythicraid"))
            access.set(shown + 7)
            mw:RunTimers()
            assert(Lane("raid", lane).cooldownSize == shown + 7 and Lane("mythicraid", lane).cooldownSize == shown + 7,
                lane .. ": the row did not write both raid scopes")
            -- Each scope keeps what the pair does not share, and what another row of the lane holds.
            Lane("raid", lane).size, Lane("mythicraid", lane).size = 21, 33
            Lane("raid", lane).stackSize, Lane("mythicraid", lane).stackSize = 15, 18
            Released("the " .. lane .. " row's All frames button", function() return Own.Back({ setting }, "gf_mythicraid") end,
                { path, "gf_raid.auras." .. lane .. ".cooldownSize" })
            assert(access.get() == shown + 7, lane .. ": Undo left the Mythic raid row at " .. tostring(access.get()))
            assert(Own.Back({ setting }, "gf_mythicraid") and access.get() == shown,
                lane .. ": the Mythic raid row shows " .. tostring(access.get()) .. ", All frames " .. shown)
            assert(M.Undo())
            chip[#chip + 1] = path
        else Lane("raid", lane).cooldownSize = shown + 7 end
    end
    local styles = {}
    for _, name in ipairs(mythic and { "raid", "mythicraid" } or { "raid" }) do
        local conf = db["gf_" .. name]
        conf.auras.renderer = "BLIZZARD"
        conf.spellIndicators = conf.spellIndicators or {}
        conf.spellIndicators.style = conf.spellIndicators.style or {}
        styles[name] = conf.spellIndicators.style
        styles[name].cooldownSize = shown + 9
    end
    Released("the Raid chip", function() return Own.Release({ row }, "raid") end, chip)
    for _, lane in ipairs({ "buff", "debuff", "externals" }) do
        for name in pairs(styles) do Lane(name, lane).cooldownSize = shown end
    end
    Released("a spell indicator release", function() return Own.Release({ row }, "raid") end,
        { "gf_raid.spellIndicators.style.cooldownSize" })
    for key, value in pairs(kept) do db[key] = value end
    mw.core.GF.InvalidateConfCache()
    M.SyncExternalHistoryState()
end)

-- Own values are learned in timer slices while All frames is open, never while the menu is closed.
Case("warm", function()
    Catalog()
    local ui = AllFrames()
    mw:RunTimers()
    assert(M.activeKey == "frame_defaults" and M.frame:IsShown())
    local list = {}
    for _, s in ipairs(ui.partByKey["Status text"].settings) do if s.frameDefault then list[#list + 1] = s end end
    list[#list + 1] = Row("nameFontSize")
    list[#list + 1] = globals["general.healthGlossStrength"]
    local want = DistinctOwn(list)
    -- A raw write: its refresh lists the page again.
    M.MarkMenuDataDirty()
    assert(Own.StepCount(list) == nil, "the counts were known before they were learned")
    ui:RefreshSelection()
    mw:RunTimers()
    assert(Own.StepCount(list) == want, "learned " .. tostring(Own.StepCount(list)) .. " own frames, " .. want .. " own")
    -- The menu closes while a slice waits: the close cancels it and nothing is learned until All frames opens again.
    M.MarkMenuDataDirty()
    ui:RefreshSelection()
    assert(Own.StepCount(list) == nil)
    M.frame:Hide()
    assert(not M.frame:IsShown())
    mw:RunTimers()
    assert(Own.StepCount(list) == nil, "own counts were learned while the menu was closed")
    mw:RunTimers()
    assert(Own.StepCount(list) == nil, "own counts were learned while the menu was closed")
    assert(M.Open("home"))
    assert(M.EditorPilot.Open("all frames"))
    World.FireScript(ui.body, "OnShow")
    mw:RunTimers()
    assert(M.activeKey == "frame_defaults" and M.frame:IsShown(), "All frames did not open again")
    assert(Own.StepCount(list) == want, "the reopened page did not learn its own values")
    M.MarkMenuDataDirty()
    ui:RefreshSelection()
    assert(Own.StepCount(list) == nil)
    mw:RunTimers()
    assert(Own.StepCount(list) == want, "the slices did not resume after the menu opened again")
end)

Case("party_cooldown_release", function()
    local cd, icon = Row("cooldownTextSize"), Row("groupIconSize")
    local followPath = "auras3.perUnit.player.layout.buffGroupIconSize"
    if Own.Owns(icon, followPath) then
        M.FrameDefaults.Slots(icon, function(_, path)
            if followPath == "auras3.perUnit.player.layout.buffGroupIconSize" and path:find("^auras3%.perUnit%.")
                and not Own.Owns(icon, path) then
                followPath = path
            end
        end)
    end
    assert(not Own.Owns(icon, followPath), "no following unit icon size slot on " .. client)
    local beforeAuras = Copy(db.auras3)
    local beforePartyCd = Value("gf_party.auras.buff.cooldownSize")
    local beforeFollow = Value(followPath)
    local beforeIcon = Access(icon).get()
    local partySteps = Steps()
    assert(Own.Release({ cd }, "party"), "Party cooldown release returned false")
    assert(Steps() == partySteps + 1, "Party cooldown release is not one step")
    local changed = Diff(beforeAuras, db.auras3, nil, {})
    assert(#changed == 0, "Party cooldown release mutated unit auras3: " .. table.concat(changed, ", "))
    Access(icon).write(33)
    assert(Value(followPath) == 33,
        followPath .. " stopped following All frames after Party cooldown release")
    assert(M.Undo())
    mw:RunTimers()
    assert(Value(followPath) == beforeFollow and Access(icon).get() == beforeIcon,
        "Undo of icon size edit did not restore original size: " .. tostring(Access(icon).get()))
    assert(M.Undo())
    mw:RunTimers()
    assert(Value("gf_party.auras.buff.cooldownSize") == beforePartyCd
        and Value(followPath) == beforeFollow
        and Access(icon).get() == beforeIcon,
        "Undo of Party cooldown release did not restore original state")
    assert(db.auras3.customContainers.perUnit.target == nil, "Undo left newly created target custom containers")
end)

-- A separate edit releases a frame that the first brought to the shared value.
-- Returning to the original majority restores projected slots and takes newly following frames along.
Case("indicator_baseline", function()
    local function Check(id, baseline, via)
        local row = Row(id)
        local access = Access(row)
        local key = row.alias or id
        local initial = row.initial
        assert(baseline ~= initial)
        local paths = {}
        M.FrameDefaults.Slots(row, function(_, path) paths[#paths + 1] = path end)
        db.general.frameDefaults = nil
        for _, path in ipairs(paths) do Put(path, baseline) end
        db.gf_raid[key] = initial
        Announce()
        M.ClearHistory()
        assert(access.get() == baseline and Own.Owns(row, "gf_raid." .. key))
        if via then
            access.write(via)
            assert(db.general.frameDefaults[id] == via and db.gf_raid[key] == initial)
        end
        access.write(initial)
        assert(db.general.frameDefaults and db.general.frameDefaults[id] == initial and access.get() == initial,
            "the initial value released a different majority")
        assert(not Own.Owns(row, "gf_raid." .. key))
        access.write(baseline)
        assert(not db.general.frameDefaults or db.general.frameDefaults[id] == nil, "shared value not released")
        local function Restored()
            M.FrameDefaults.Slots(row, function(_, path, value)
                assert(value == baseline, path .. " did not follow the restored majority")
            end)
        end
        Restored()
        assert(M.Undo() and db.general.frameDefaults[id] == initial)
        assert(M.Redo())
        Restored()
    end
    Check("leaderIconLayer", 4)
    Check("leaderIconLayer", 2, 6)
    Check("showLeaderIcon", false)
end)

-- Resource art is stored directly on the frame, outside the generic bar-style flags.
Case("powertextures", function()
    Catalog()
    local front, back = assert(globals["bars.powerBarTexture"]), assert(globals["bars.powerBarBgTexture"])
    db.bars.powerBarTexture, db.bars.powerBarBgTexture = "Blizzard", "Blizzard"
    db.player.powerBarTexture, db.player.powerBarBgTexture = "Solid", "Solid"
    db.target.powerBarTexture, db.target.powerBarBgTexture = "Blizzard", ""
    db.gf_party.powerBarTexture, db.gf_party.powerBarBgTexture = nil, ""
    M.SyncExternalHistoryState()
    local function Owned(s, scope)
        for _, frame in ipairs(Own.Frames(s)) do if frame.scope == scope then return true end end
        return false
    end
    assert(Owned(front, "player") and Owned(back, "player"), "Player's own power art is missing")
    assert(not Owned(front, "target") and not Owned(back, "target"), "Target follows the shared power art")
    assert(not Owned(front, "party") and Owned(back, "party"), "Party's empty background follows its health bar, not shared power")
    local _, playerRow = Find(M.EditorShell.Module("unitframes").adapter.Parts("player"), "player.powerBarTexture")
    local _, partyRow = Find(M.EditorShell.Module("groupframes").adapter.Parts("party"), "gf_party.powerBarBgTexture")
    assert(playerRow and Own.Side(playerRow, "player") and Own.Comparison(playerRow, "player"):find("Solid", 1, true))
    assert(partyRow and Own.Side(partyRow, "gf_party") and Own.Back({ partyRow }, "gf_party"))
    assert(db.gf_party.powerBarBgTexture == nil and M.Undo())
    mw:RunTimers()
    assert(db.gf_party.powerBarBgTexture == "")
    local steps = Steps()
    Access(front).write("Solid B")
    assert(db.bars.powerBarTexture == "Solid B" and db.player.powerBarTexture == "Solid" and db.target.powerBarTexture == "",
        "the global power edit captured Player or left Target behind")
    assert(Steps() == steps + 1 and M.Undo())
    mw:RunTimers()
    assert(db.bars.powerBarTexture == "Blizzard" and db.target.powerBarTexture == "Blizzard")
    local ui = AllFrames()
    M.NavigateMenu(M.UnitEditorHomes.Open, ui, "Texture")
    assert(ui:Reveal("all frames", "Health", front))
    mw:RunTimers()
    local block
    for _, candidate in pairs(Blocks(ui)) do
        for _, setting in ipairs(candidate.same.list) do
            if setting.savedKey == front.savedKey then block = candidate end
        end
    end
    assert(block, "no power exception chips")
    local function Chip(scope)
        for _, button in ipairs(block.chips) do
            if button:IsShown() and button.scope == scope then return button end
        end
        error("no power chip for " .. scope)
    end
    local player, party = Chip("player"), Chip("party")
    local function Tip(button)
        local _, icon = button._msuf2Label:GetPoint(1)
        assert(icon and icon:IsShown() and icon.GetTexture and icon:GetTexture() == M.Theme.media.historyUndo,
            "the chip looks like a frame selector")
        assert(button._msuf2TTTitle == "Use All frames" and not button._msuf2TTEnabled, "missing return tooltip")
        return button._msuf2TTBody(button)
    end
    for _, button in ipairs({ player, block.same }) do
        local text = Tip(button)
        assert(text:find(front.label, 1, true) and text:find(back.label, 1, true), "missing power fields in " .. text)
    end
    local tip = Tip(party)
    assert(tip:find(back.label, 1, true) and not tip:find(front.label, 1, true), "Party's tooltip lists unrelated fields")
    for _, entry in ipairs(ui.entries) do
        if entry.custom and ui.currentRows.widgets[entry.custom.key] == block then
            local width = ui.inspectWidth
            ui.inspectWidth = block.same:GetWidth() + 10
            entry.custom.onPaint(block)
            local _, _, _, _, y = block.chips[1]:GetPoint()
            assert(y < 0 and block:GetHeight() >= block.chips[1]:GetHeight() * 2, "first chip overlaps the return button")
            ui.inspectWidth = width
            entry.custom.onPaint(block)
        end
    end
    steps = Steps()
    mw.core.Util.InCombat("PLAYER_REGEN_DISABLED")
    World.FireScript(player, "OnClick", "LeftButton")
    mw.core.Util.InCombat("PLAYER_REGEN_ENABLED")
    assert(db.player.powerBarTexture == "Solid" and Steps() == steps, "combat click released the override")
    World.FireScript(player, "OnClick", "LeftButton")
    assert(db.player.powerBarTexture == "" and db.player.powerBarBgTexture == "" and db.gf_party.powerBarBgTexture == "")
    assert(Steps() == steps + 1 and M.Undo())
    mw:RunTimers()
    assert(db.player.powerBarTexture == "Solid" and db.player.powerBarBgTexture == "Solid")
    assert(Own.Release({ front, back }))
    assert(db.gf_party.powerBarBgTexture == nil and db.player.powerBarTexture == "" and db.player.powerBarBgTexture == "")
    assert(M.Undo())
end)

local ran = 0
for _, name in ipairs(order) do
    if not only or only == name then
        cases[name]()
        ran = ran + 1
    end
end
assert(ran > 0, "no case " .. tostring(only))
print("PASS all frames own values (" .. (only or "all cases") .. "): " .. client)
