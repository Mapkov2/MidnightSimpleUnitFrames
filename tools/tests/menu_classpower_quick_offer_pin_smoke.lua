-- Pin: the first visit to Player > Class resource offers the class bar quick setup once, and never again.
-- The offer comes from MaybeOfferQuickSetup (Tools/MSUF_Menu2_Tools_ClassPowerQuickSetup.lua), which the editor calls when the part opens
-- (EditorPilot.PartOpened). Pinned: no offer on other parts, one offer per session even while unanswered, the once-only flag set by
-- an answer (and no setting written by declining), no second offer after reselecting or reopening, no offer when the flag is
-- already saved, and one new offer after MSUF_QuickSetup_ResetFirstRun.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local OFFER = "MSUF2_CLASSPOWER_QUICK_OFFER"

local function Boot(flagged)
    local mw = World.Open(root, client, { beforeCore = World.InstallNativeUnitInputs,
        nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
    local prompts = {}
    function mw.M.ShowPrompt(key, options) prompts[#prompts + 1] = { key = key, options = options } end
    local general = mw.env.MSUF_DB.general
    if flagged then general.quickSetupClassBarOffered = true end
    return mw, prompts, general
end
local function Offers(prompts)
    local count = 0
    for _, prompt in ipairs(prompts) do if prompt.key == OFFER then count = count + 1 end end
    return count
end
local function OpenPlayerEditor(mw)
    local M = mw.M
    assert(M.Open("uf_player"))
    mw:RunTimers()
    local ui = assert(M.cache.uf_editor.editorUI)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    return ui
end
local function Show(mw, ui, part)
    assert(ui.partByKey[part], "missing part " .. part)
    ui:SelectPart(part, true)
    mw:RunTimers()
end
local function Plain(value, depth)
    if type(value) ~= "table" then return tostring(value) end
    if depth > 6 then return "<deep>" end
    local items = {}
    for key, item in pairs(value) do items[#items + 1] = tostring(key) .. "=" .. Plain(item, depth + 1) end
    table.sort(items)
    return "{" .. table.concat(items, ",") .. "}"
end

-- A fresh profile: no offer elsewhere, one offer on Class resource, none again.
do
    local mw, prompts, general = Boot(false)
    local M, db = mw.M, mw.env.MSUF_DB
    assert(general.quickSetupClassBarOffered == nil, "a fresh profile starts with the offer already marked")
    local ui = OpenPlayerEditor(mw)
    Show(mw, ui, "Power")
    assert(Offers(prompts) == 0, "the offer appeared on a part other than Class resource")

    Show(mw, ui, "Class resource")
    assert(Offers(prompts) == 1, "opening Class resource made " .. Offers(prompts) .. " offers, expected 1")
    local offer = prompts[#prompts]
    assert(type(offer.options.onAccept) == "function" and type(offer.options.onCancel) == "function", "the offer lacks its two answers")
    assert(general.quickSetupClassBarOffered == nil, "the offer set its flag before it was answered")

    Show(mw, ui, "Power")
    Show(mw, ui, "Class resource")
    assert(Offers(prompts) == 1, "an unanswered offer came back when the part was reselected")

    -- Declining marks the offer as made and writes nothing else.
    local before = Plain({ bars = db.bars, player = db.player }, 0)
    local undo = #M.historyUndo
    offer.options.onCancel()
    mw:RunTimers()
    assert(general.quickSetupClassBarOffered == true, "declining did not set the once-only flag")
    assert(Plain({ bars = db.bars, player = db.player }, 0) == before, "declining the offer changed a bars or player setting")
    assert(#M.historyUndo == undo, "declining the offer recorded an undo step")

    Show(mw, ui, "Power")
    Show(mw, ui, "Class resource")
    assert(M.Open("home") and M.Open("uf_player"))
    mw:RunTimers()
    Show(mw, M.cache.uf_editor.editorUI, "Class resource")
    assert(Offers(prompts) == 1, "the offer came back after it was answered")

    -- The reset hook (the first-run reset command) re-arms exactly one new offer.
    local reset = assert(mw.core.PublicGlobals.MSUF_QuickSetup_ResetFirstRun, "missing MSUF_QuickSetup_ResetFirstRun")
    reset()
    assert(general.quickSetupClassBarOffered == nil, "the reset hook kept the once-only flag")
    Show(mw, ui, "Power")
    Show(mw, ui, "Class resource")
    assert(Offers(prompts) == 2, "the reset hook did not bring the offer back once")
    Show(mw, ui, "Power")
    Show(mw, ui, "Class resource")
    assert(Offers(prompts) == 2, "the offer repeated after the reset")
end

-- A profile that already carries the flag is never offered.
do
    local mw, prompts = Boot(true)
    local ui = OpenPlayerEditor(mw)
    Show(mw, ui, "Class resource")
    Show(mw, ui, "Power")
    Show(mw, ui, "Class resource")
    assert(Offers(prompts) == 0, "a profile that already answered the offer was offered again")
end

print("PASS " .. client .. ": the class bar quick setup is offered once on Player > Class resource")
