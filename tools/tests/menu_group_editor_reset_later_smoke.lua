-- The group editor's part reset reads the factory profile, which a session decodes once. The first paint of the button leaves
-- that decode to the next frame: the open frame decodes nothing and shows no button, the next frame shows the button of the part
-- inspected then, with the count the adapter gives when it is asked directly. Every later paint in the session counts at once.
-- Also: a page left or a window closed before that frame (nothing painted, the next show asks again), a part or scope changed
-- before it, a frame turned off, combat, and a session without a factory profile.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()

-- A fresh session whose party and raid differ from the factory profile: Whole group in 4 values (party) and 2 (raid), Member
-- targets in 1 (party).
local function Boot()
    local mw = World.Open(root, client, {
        clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
        beforeCore = function(world)
            World.InstallNativeUnitInputs(world)
            local env = world.env
            env.C_EncodingUtil = codec.New()
            env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
                { __index = env.Enum })
            env.GetCurrentKeyBoardFocus = function() return nil end
            env.IsControlKeyDown = function() return false end
            env.IsShiftKeyDown = function() return false end
            env.GetCursorPosition = function() return 360, 240 end
        end,
    })
    local core, db, session = mw.core, mw.env.MSUF_DB, { mw = mw, M = mw.M, decodes = 0 }
    core.GF.EnsureDB()
    local create = core.MSUF_CreateFactoryDefaultProfile
    local factory = assert(create(), "could not decode the client's factory profile")
    core.MSUF_CreateFactoryDefaultProfile = function()
        session.decodes = session.decodes + 1
        return create()
    end
    for _, group in ipairs({ "gf_party", "gf_raid" }) do
        for key, value in pairs(factory[group]) do db[group][key] = mw.M.DeepCopy(value) end
    end
    local party, raid, base = db.gf_party, db.gf_raid, factory.gf_party
    party.clickCastEnabled, party.maxColumns, party.spacing, party.centerSolo = not base.clickCastEnabled, base.maxColumns + 1, base.spacing + 3, true
    party.targetsEnabled, party.targetsColumns = true, party.targetsColumns + 1
    raid.maxColumns, raid.spacing = factory.gf_raid.maxColumns + 1, factory.gf_raid.spacing + 3
    mw.M.SyncExternalHistoryState()
    session.db = db
    return session
end
local function Open(session, scope)
    local ui = assert(session.M.GroupEditor.Open(scope), "the group editor did not open on " .. scope)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui.listScroll:SetSize(220, 470)
    ui:Layout()
    return ui
end
local function Button(ui) return ui.resetPart and ui.resetPart:IsShown() and ui.resetPart.count or nil end
local function Check(ok, message) assert(ok, client .. ": " .. message) end
-- The group page shown again: the select repaints the editor, and the client fires the editor body's OnShow.
local function Reshow(session, ui)
    Check(session.M.SelectPage("gf_editor"), "the group page did not show again")
    World.FireScript(ui.body, "OnShow")
end

-- The open frame decodes nothing; the next frame shows the count; a later open of the session counts at once.
local s = Boot()
local ui = Open(s, "party")
Check(ui.inspectedKey == "Whole group", "the group editor opened on " .. tostring(ui.inspectedKey))
Check(s.decodes == 0 and not Button(ui), "the open frame decoded the factory profile or showed the part reset")
local _, _, _, _, before = ui.inspectorPanel:GetPointByName("TOPLEFT")
s.mw:RunTimers()
Check(s.decodes == 1 and Button(ui) == 4, "the next frame shows " .. tostring(Button(ui)) .. ", not the part's 4 changes")
local _, _, _, _, top = ui.inspectorPanel:GetPointByName("TOPLEFT")
-- The picture aligns both columns under a 38-pixel title with 8 pixels on each side. The delayed reset must not shift either row.
Check(ui.homes and ui.listTop == 54 and top == -54 and top == before, "the rows moved or missed the home header at " .. tostring(top))
Check(ui.mod.adapter.ResetPart.Count(ui, ui.partByKey["Whole group"]) == 4, "the count asked directly is not the part's 4 changes")
s.M.SelectPage("home")
s.mw:RunTimers()
ui = Open(s, "raid")
Check(Button(ui) == 2 and s.decodes == 1, "a second open of the session did not count on its own frame")
Check(ui.mod.adapter.ResetPart.Pending(ui) == false, "a second open of the session waits for a frame")

-- A part or a scope picked before the next frame: the button counts what is inspected then.
s = Boot()
ui = Open(s, "party")
ui:SelectPart("Member targets")
Check(not Button(ui), "a part picked on the open frame shows a count before the profile is read")
s.mw:RunTimers()
Check(Button(ui) == 1, "the next frame shows " .. tostring(Button(ui)) .. ", not the inspected part's 1 change")
s = Boot()
ui = Open(s, "party")
ui:SetScope("raid")
s.mw:RunTimers()
Check(ui.scope == "raid" and Button(ui) == 2, "the next frame shows " .. tostring(Button(ui)) .. ", not the raid part's 2 changes")

-- The page left before the next frame paints nothing there and decodes nothing; showing it again asks again.
s = Boot()
ui = Open(s, "party")
s.M.SelectPage("home")
s.mw:RunTimers()
Check(s.decodes == 0 and not Button(ui), "the step painted the part reset of a page that was left")
Reshow(s, ui)
Check(not Button(ui), "the page shown again counted before the profile is read")
s.mw:RunTimers()
Check(Button(ui) == 4, "the page shown again does not offer the part reset")
-- The window closed before the next frame: the menu drops the step, and the window shown again asks again.
s = Boot()
ui = Open(s, "party")
s.M.HideSlashMenuAndMinibar(s.M.frame)
s.mw:RunTimers()
Check(s.decodes == 0 and not Button(ui), "the step ran in a closed window")
Check(s.M.Open("home") ~= false, "the window did not open again")
s.mw:RunTimers()
Reshow(s, ui)
s.mw:RunTimers()
Check(Button(ui) == 4, "the window shown again does not offer the part reset")

-- A frame turned off before the next frame shows no button; turned on again, the part counts.
s = Boot()
ui = Open(s, "party")
s.db.gf_party.enabled = false
ui:RefreshSelection()
s.mw:RunTimers()
Check(not Button(ui), "a turned-off frame offers the part reset")
s.db.gf_party.enabled = true
ui:RefreshSelection()
Check(Button(ui) == 4, "the frame turned on again does not count the part")

-- Combat drops the step; a paint in combat counts at once, as it always did.
s = Boot()
ui = Open(s, "party")
s.mw.world.widgets:SetCombat(true)
s.mw:RunTimers()
Check(s.decodes == 0 and not Button(ui), "the step ran in combat")
ui:RefreshSelection()
Check(Button(ui) == 4, "a paint in combat does not count the part")
s.mw.world.widgets:SetCombat(false)

-- A session without a factory profile offers no part reset, and the editor keeps painting.
s = Boot()
s.M.UnitSectionsShared.FactoryProfile = function() return nil end
ui = Open(s, "party")
s.mw:RunTimers()
Check(ui.mod.adapter.ResetPart == nil and not Button(ui), "the part reset stays offered without a factory profile")
ui:SelectPart("Member targets")
Check(not Button(ui), "a part reset shows without a factory profile")
print("PASS group part reset counts on the frame after the first open, of the part inspected then: " .. client)
