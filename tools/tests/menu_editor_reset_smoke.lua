local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.C_EncodingUtil = codec.New()
        env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel }, { __index = env.Enum })
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
        local meta, units = getmetatable(env), { target=true, player=true }
        local index = meta.__index
        meta.__index = function(t, key)
            if units[key:match("^MSUF_(.+)$")] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, db = mw.M, mw.env.MSUF_DB
local factory = assert(M.UnitSectionsShared.FactoryProfile(), "could not decode the client's actual factory profile")
assert(factory.target.oocFadeEnabled == false and factory.target.alphaExcludeTextPortrait == true)
for key, value in pairs(factory.target) do db.target[key] = M.DeepCopy(value) end
local ui = assert(M.EditorPilot.Open("target", "Opacity"))
mw:RunTimers()
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
local part = assert(ui.partByKey["Opacity"])
for _, scope in ipairs({ "all frames", "target" }) do
    for _, candidatePart in ipairs(ui.mod.adapter.Parts(scope)) do
        for _, record in ipairs(candidatePart.settings) do
            local key = record.savedKey
            local scopeMatches = scope == "all frames" and (key:match("^general%.") or key:match("^auras3%.shared%.") or key:match("^bars%."))
                or scope == "target" and key:match("^target%.")
            if record.scalarReset and scopeMatches and not record.geometry and not record.overrideSwitch and record ~= candidatePart.presence then
                local actual = factory
                for token in key:gmatch("[^.]+") do
                    if type(actual) ~= "table" then actual = nil break end
                    actual = actual[tonumber(token) or token]
                end
                if type(actual) == "table" then actual = nil end
                assert(actual == record.factoryValue, "changed factory projection for " .. client .. " " .. key)
            end
        end
    end
end
local readFactory = M.UnitSectionsShared.FactoryProfile
M.UnitSectionsShared.FactoryProfile = function() error("opening or rendering Reset decoded the native factory") end
M.UnitEditorReset.Count(ui, part)
M.UnitSectionsShared.FactoryProfile = readFactory
local otherFlag = db.target.hlOverride
local enabled, range = db.target.enabled, db.target.rangeFadeEnabled
db.target.oocFadeEnabled, db.target.alphaExcludeTextPortrait = true, false
db.player.oocFadeEnabled, db.general.unrelated = true, 23
M.SyncExternalHistoryState()
local message
M.ShowPrompt = function(_, notice) message = notice return true end
local function Prompt()
    ui:RefreshSelection()
    assert(ui.resetPart and ui.resetPart:IsShown() and ui.resetPart.count == 2, "wrong number of factory changes")
    World.FireScript(ui.resetPart, "OnClick", "LeftButton")
    assert(message and message.text:find("Fade frame out of combat", 1, true) and message.text:find("Keep text + portrait visible", 1, true))
    return message.onAccept
end
local accept = Prompt()
assert(db.target.oocFadeEnabled == true and db.target.alphaExcludeTextPortrait == false, "showing the confirmation wrote settings")
ui:SelectPart("Health")
assert(accept() == false and db.target.alphaExcludeTextPortrait == false, "stale confirmation changed another part")
ui:SelectPart("Opacity")
accept = Prompt()
assert(accept(), "native confirmed reset refused")
assert(db.target.oocFadeEnabled == false and db.target.alphaExcludeTextPortrait == true and not ui.resetPart:IsShown())
assert(db.target.enabled == enabled and db.target.hlOverride == otherFlag and db.player.oocFadeEnabled and db.general.unrelated == 23 and db.target.rangeFadeEnabled == range)
assert(M.Undo(), "part reset lacked a native history entry")
mw:RunTimers()
assert(db.target.oocFadeEnabled and db.target.alphaExcludeTextPortrait == false, "both edits need one Undo")
assert(M.Redo(), "part reset could not Redo")
mw:RunTimers()
assert(db.target.oocFadeEnabled == false and db.target.alphaExcludeTextPortrait == true)
db.target.oocFadeEnabled, db.target.alphaExcludeTextPortrait = true, false
accept = Prompt()
db.target.alphaExcludeTextPortrait = true
assert(not accept() and db.target.oocFadeEnabled, "a changed candidate applied a stale multi-field reset")
print("PASS confirmed part reset, exact native writers, unchanged siblings, stale guards and one-step Undo/Redo: " .. client)
