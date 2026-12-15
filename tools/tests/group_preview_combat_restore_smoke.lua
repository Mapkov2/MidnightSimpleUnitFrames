-- group_preview_combat_restore_smoke.lua <repoRoot> <flavor>
--
-- While the options Group page shows a preview of a scope, the runtime retires
-- that scope's live secure header (Runtime PreviewSuppressesHeader). Combat is a
-- hard ownership boundary for previews: PLAYER_REGEN_DISABLED hides every one
-- (Preview.lua GF.HidePreviewsForCombat), but nothing handed the block back to
-- the live header. A group that formed while the preview was up therefore had
-- no frames for the whole fight, and after it until some later roster event.
-- REGEN_DISABLED fires before InCombatLockdown() is true, so the live header is
-- set up again right there.
-- Contract on the real load graph (SecureGroupHeader emulator): the live header
-- is shown and styled when lockdown begins, with no protected write in lockdown.
-- Plain Lua 5.1, repo root as arg 1, flavor as arg 2.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg and arg[2], "flavor required")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")

local function Check(condition, message)
    if not condition then error(flavor .. ": " .. message, 2) end
end

-- Blizzard constant the Additional-blocks preview reads (UnitFrame.lua); the
-- sandbox answers unknown globals with a stub table.
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
    local env, methods = harness.env, harness.widgets.Methods
    env.MAX_BOSS_FRAMES = 5
    env.UnitLevel = function() return 49 end
    env.CLASS_ICON_TCOORDS = {}
    for i, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST" }) do
        env.CLASS_ICON_TCOORDS[class] = { (i - 1) / 5, i / 5, 0, 1 }
    end
    env.SetPortraitTexture = function(texture, unit) texture:SetTexture("live-" .. unit) end
    function methods:SetUnit(unit) self.modelUnit = unit end
    function methods:SetTexture(texture) self.texture, self.atlas = texture, nil end
    function methods:SetAtlas(atlas) self.atlas, self.texture = atlas, atlas and ("atlas:" .. atlas) end
end })
local GF, env = h.GF, h.env
GF.EnsureDB()
local party = GF.GetConf("party")
party.enabled, party.showPlayer, party.showSolo = true, true, false
GF.RefreshHeaderLayout()
h:RunDeferred()

-- The Group page opens a preview while the player is solo (no live frames).
h.core.ExportPublic("MSUF2_GFPagePreviewActive", true)
Check(GF.ShowPreview("party", 5) ~= false and GF._previewActive.party == true, "the party preview did not open")

-- Switching the same pool between a full party and a player-free
-- preview must update its first name without leaving a fifth member.
local members = GF._previewFrames.party
local name = members[1]._msufPreviewNameText
party.showPlayer = false
GF.ShowPreview("party", 5)
Check(members[1]._msufPreviewNameText ~= name, "hidden player still heads the party")
Check(members[4]:IsShown() and not members[5], "a hidden player left five party members")
party.showPlayer = true
GF.RefreshPreviewLayout("party")
Check(members[1]._msufPreviewNameText == name and members[5]:IsShown(), "restoring player did not repaint the group")

-- Edit Mode keeps the default preview buttons bound to player. The native
-- OnShow and later portrait events must not paint that unit onto a peer.
local mode, render, level = party.portraitMode, party.portraitRender, party.levelText
party.portraitMode, party.levelText = "LEFT", true
for _, style in ipairs({ "3D", "2D", "CLASS" }) do
    party.portraitRender = style
    GF.InvalidateCompiledSpecs("party")
    for _, show in ipairs({ false, true, false, true }) do
        party.showPlayer = show
        GF.RefreshPreviewLayout("party")
        Check(#members == (show and 5 or 4), style .. " has the wrong party size")
        for _, member in ipairs(members) do
            -- The widget stub's Show does not dispatch the native script.
            if member._msufCoreVisible == false then member:GetScript("OnShow")(member) end
            h.core.UF.elements.Portrait.Update(member, "UNIT_PORTRAIT_UPDATE", "player")
        end
        h:RunDeferred()
        for i, member in ipairs(members) do
            local model = member.MSUFPortraitHolder.model3D
            local modelShown = model and model:IsShown()
            local texture = member.portrait
            local label = style .. " member " .. i
            if not show then
                Check(not modelShown and texture:IsShown()
                    and texture:GetTexture() == "atlas:classicon-" .. member._msufGFPreviewClass,
                    label .. " painted the hidden player")
            elseif style == "3D" then
                Check(modelShown and model.modelUnit == "player", label .. " lost the player model")
            else
                local expected = style == "2D" and "live-player" or "atlas:classicon-WARRIOR"
                Check(not modelShown and texture:IsShown() and texture:GetTexture() == expected,
                    label .. " failed to restore the player portrait")
            end
            Check(member.levelText:GetText() == (show and "49" or "80"), label .. " has the wrong level")
        end
    end
end
party.portraitMode, party.portraitRender, party.levelText = mode, render, level
GF.InvalidateCompiledSpecs("party")

-- A party forms while the preview is up: the runtime keeps the header retired.
h:SetRoster({ "player", "party1", "party2" })
h:Event("GROUP_ROSTER_UPDATE")
h:RunDeferred()
local header = GF.headers.party
Check(header == nil or not header.shown, "the preview no longer suppresses the live header (fixture premise)")

-- Combat starts with the menu still open.
h:EnterCombat()
h:RunDeferred()
Check(GF._previewActive.party ~= true, "combat did not hide the preview")
header = GF.headers.party
Check(header ~= nil and header.shown == true, "the live party header stayed retired into the fight")
for index, child in ipairs(h:Children(header)) do
    if child.attributes.unit then
        Check(child.MSUFSpec ~= nil and GF.frames[child] == true, "live child " .. index .. " is not styled in combat")
    end
end
Check(#h.violations == 0, "protected write in lockdown:\n" .. tostring(h.violations[1]))
h:LeaveCombat()
h.core.ExportPublic("MSUF2_GFPagePreviewActive", nil)

print(string.format("group_preview_combat_restore_smoke: ok (%s: live header back at REGEN_DISABLED)", flavor))
