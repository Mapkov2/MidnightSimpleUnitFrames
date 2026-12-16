-- The arena PvP trinket rows read the runtime's defaults for unset keys (size 20, layer 10, x 4, y 0), the values the trinket
-- draws with, so the first nudge starts from what is on screen.
local root, client = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local w = World.Open(root, client)
local M, env, core = w.M, w.env, w.core
if not core.ArenaTrinkets then
    print("menu_trinket_defaults_smoke " .. client .. ": no arena trinkets, skipped")
    return
end
assert(M.Open("home"))
w:RunTimers()
env.MSUF_DB.arena = env.MSUF_DB.arena or {}
local arena = env.MSUF_DB.arena
local want = { trinketSize = 20, trinketLayer = 10, trinketOffsetX = 4, trinketOffsetY = 0, trinketAnchor = "RIGHT" }
for key in pairs(want) do arena[key] = nil end

local seen, specs = {}, M.EditorSpecs
for _, part in ipairs(M.EditorShell.Module("unitframes").adapter.Parts("arena")) do
    for _, setting in ipairs(part.settings or {}) do
        local id = tostring(setting.savedKey or setting.control or "")
        if id:lower():find("trinket", 1, true) then
            local spec = specs.Row(setting, "arena")
            local decl = spec and specs.Resolve(spec, { ctx = { key = setting.page, refreshers = {} }, setting = setting,
                scope = "arena", unit = "arena", width = 300 })
            local key = decl and decl.row and decl.row[2]
            if want[key] ~= nil then
                seen[key] = true
                local got = specs.Run(decl, decl.row.get)
                assert(got == want[key] and decl.row[3] == want[key],
                    client .. ": " .. key .. " reads " .. tostring(got) .. " (default " .. tostring(decl.row[3]) .. "), the trinket draws "
                        .. tostring(want[key]))
            end
        end
    end
end
for key in pairs(want) do assert(seen[key], client .. ": no editor row for " .. key) end
print("menu_trinket_defaults_smoke " .. client .. ": ok")
