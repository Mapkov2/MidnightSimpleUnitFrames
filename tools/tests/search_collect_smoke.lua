-- search_collect_smoke.lua <root> <client>
-- The result list as Collect cuts it: the frame the player is on leads a folded result, group frame copies fold
-- too; one setting reached by
-- two controls of one page in the same view is one row; a switch word that labels use ("off hand") still counts.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local mw = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().Open(root, flavor, { page = "uf_target", locale = "enUS" })
local M = mw.M
local api, field = M.Search._CoreAPI, M.Search.StaticIndex.TargetField
api.GetSearchRecords()
for _ = 1, 2000 do
    if #mw.world.widgets.timers == 0 then break end
    mw:RunTimers(1000)
end
assert(M.Search._RenderContext.SEARCH_STATE.recordsReady, "search did not finish")

-- On the Target editor, the folded "Level Text" opens Target and names Player among the other frames.
local fold, groups = nil, {}
for _, rec in ipairs(api.SearchPages("level text")) do
    if not fold and rawget(rec, "foldMembers") and rec.key:find("^uf_") then fold = rec end
    if rec.key == "gf_indicators" and field(rec, "settingKey"):find("%.levelText$") then groups[#groups + 1] = rec end
end
assert(fold and fold.key == "uf_target", "the open frame does not lead the fold: " .. tostring(fold and fold.key))
local player
for _, member in ipairs(fold.foldMembers) do player = player or member.key == "uf_player" end
assert(player, "the old leader left the fold")
-- Party, Raid and Mythic raid copies of one group setting are one result naming them (each client's own groups).
assert(#groups == 1 and #(rawget(groups[1], "foldNames") or {}) >= 2, "group frame copies are not one folded row")

-- No two rows of one page write the same setting in the same view.
for _, query in ipairs({ "main hand opacity", "weapon enchants", "health text", "castbar icon" }) do
    local seen = {}
    for _, rec in ipairs(api.SearchPages(query)) do
        local setting = field(rec, "settingKey")
        local target = rec.exactTarget or {}
        if setting then
            local key = table.concat({ rec.key, setting, tostring(rec.kind), tostring(target.prepareKind),
                tostring(target.prepareValue) }, " ")
            assert(not seen[key], query .. ": the same setting is listed twice: " .. key)
            seen[key] = true
        end
    end
end

-- "off" is a switch word and a label word: the off-hand rows count it (WoW Forever has the swing timers).
if flavor == "Forever" then
    local found
    for i, rec in ipairs(api.SearchPages("off hand opacity")) do
        if i <= 5 and field(rec, "settingKey") == "swingTimers.off.opacity" then found = i end
    end
    assert(found, "off hand opacity does not reach the off-hand opacity")
end
print("search_collect_smoke " .. flavor .. ": open frame leads its fold, group copies fold, one row per setting and view, off hand counts")
