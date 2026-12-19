-- Every FAQ answer opens the page it names: a stale page key or route would leave the
-- player on the page they searched from.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { page = "home" })
local M, api = mw.M, mw.M.Search._CoreAPI
local function Ready()
    api.GetSearchRecords()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not settle")
end
Ready()
-- Exact targets of FAQ answers by control id prefix: the page and frame their route opens.
local EXACT_LANDING = { ["menu2.opt.castbar.global.timers."] = { "uf_editor", "player" } }
local faqs, opened = {}, 0
for _, row in ipairs(api.GetSearchRecords()) do
    if row.kind == "faq" then faqs[#faqs + 1] = row end
end
-- Clients without a page drop its FAQ rows from the index.
assert(#faqs > 0 and #faqs <= #api.GetFAQRecords(), "FAQ rows missing from the index")
for _, row in ipairs(faqs) do
    assert(type(row.key) == "string" and row.key ~= "", "FAQ without a page: " .. tostring(row.label))
    -- The page must exist; an answer whose part moved into an editor may open that editor instead.
    assert(M.SelectPage(row.key), "FAQ page does not exist: " .. row.label .. " -> " .. row.key)
    Ready()
    local home = M.activeKey
    local start = home == "opt_misc" and "home" or "opt_misc"
    assert(M.SelectPage(start))
    Ready()
    local selected = api.OpenSearchTarget(row.key, row.label, row.label, nil, row.route, row.exactTarget)
    Ready()
    -- An answer with an exact target lands where its control lives now (the editor route), named per control family.
    local wanted, scope = home, nil
    local id = row.exactTarget and row.exactTarget.controlId
    if id then
        for prefix, landing in pairs(EXACT_LANDING) do
            if id:sub(1, #prefix) == prefix then wanted, scope = landing[1], landing[2] end
        end
        assert(wanted ~= home or M.activeKey == home, "FAQ target without a known landing: " .. id .. " (add it)")
    end
    local ui = M.cache[wanted] and M.cache[wanted].editorUI
    assert(selected and M.activeKey == wanted and (not scope or (ui and ui.scope == scope)),
        "FAQ did not open its place: " .. row.label .. " -> " .. wanted .. " (on " .. tostring(M.activeKey) .. ")")
    opened = opened + 1
end
print("search_faq_routes_smoke " .. flavor .. ": " .. opened .. " FAQ answers opened their page")
