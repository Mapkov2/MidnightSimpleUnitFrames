-- Real Focus, Quick and AuraPopup entries must reuse controls and re-read profiles.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor, route = arg[2] or "Mainline", arg[3] or "focus"
local Open = assert(loadfile(root .. "/tools/tests/menu_entry_view_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true })
local M, core, env = mw.M, mw.core, mw.env
local em = assert(core.PublicGlobals.MSUF_EM2)
local function Settle() mw:RunTimers() M.Theme.StopAllMenuAnimations() end
local function Visit()
    if route == "focus" then
        em.Focus.SetSelection("player", "frame", nil, { menu = false })
        assert(em.Focus.OpenFullSettings("uf_player"))
    elseif route == "quick" then
        core.PublicGlobals.MSUF_EM2_Menu2Style.QuickPopup.OpenPage("uf_player")
    else
        core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "custom1")
        assert(em.AuraPopup.Open("player"))
        assert(env.MSUF_EM2_AuraPopup).unitAurasBtn:Click()
        assert(M.cache.uf_editor.editorUI.inspectedKey == "Custom container 1", "popup lost selected custom lane")
    end
    Settle()
    assert(M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope == "player", "entry opened wrong page")
end
Visit()
-- Warm the native disabled-reason overlay as well as the page before measuring.
M.EnsureDB().player.enabled = false
M.MarkMenuDataDirty()
Visit()
M.EnsureDB().player.enabled = true
M.MarkMenuDataDirty()
Visit()
local entry, frames = M.cache.uf_editor, mw:Frames()
local ui = assert(entry.editorUI)
local part = assert(ui.partByKey["Whole frame"])
local control = assert(ui.pinned.presence)
assert(control:IsVisible() and ui.mod.adapter.BindPresence(ui, part, control), "real Enable switch missing")
for cycle = 1, 4 do
    -- Replace the profile root, as a profile switch does; do not call a menu refresher here.
    local db = M.DeepCopy(M.EnsureDB())
    db.player.enabled = cycle % 2 == 0
    env.MSUF_GlobalDB.profiles[env.MSUF_ActiveProfile] = db
    env.MSUF_DB = db
    Visit()
    assert(M.cache.uf_editor == entry, "Edit Mode entry discarded the warmed page")
    assert(control._msuf2CommandAction.get() == db.player.enabled, "entry getter retained old profile")
    assert(control:GetChecked() == db.player.enabled, "entry displayed old profile value")
end
assert(mw:Frames() == frames, route .. ": warmed shell entry grew " .. (mw:Frames() - frames) .. " frames")
if route == "focus" then
    local config = assert(em.Registry.Get("castbar_player"))
    local function Rect(left, right, bottom, top)
        return {
            GetLeft = function() return left end, GetRight = function() return right end,
            GetBottom = function() return bottom end, GetTop = function() return top end,
            GetEffectiveScale = function() return 1 end, IsVisible = function() return true end,
        }
    end
    local cast = Rect(10, 210, 10, 30)
    cast.timeText, cast.castText = Rect(160, 200, 15, 25), Rect(20, 100, 15, 25)
    config.getFrame, config.isEnabled = function() return cast end, function() return true end
    local scale = env.UIParent:GetEffectiveScale()
    env.GetCursorPosition = function() return 180 * scale, 20 * scale end
    em.State.IsActive = function() return true end
    em.Movers.Show()
    local mover = assert(em.Movers.Get("castbar_player"))
    mover:GetScript("OnClick")(mover, "RightButton")
    Settle()
    assert(M.cache.uf_editor.editorUI.inspectedKey == "Castbar time", "right-clicking the displayed timer did not open its component")
    assert(core.PublicGlobals.MSUF_EM2_MenuFocusRequest.consumed, "the Options route did not consume the exact component")
    em.Movers.Hide()
end
print(string.format("editmode_menu_entry_smoke %s %s: profile replacement x4; %d frames, 0 growth", flavor, route, frames))
