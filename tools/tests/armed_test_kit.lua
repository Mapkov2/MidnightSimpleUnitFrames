-- armed_test_kit.lua: one copy of the helpers for tests of a call that raises for real.
-- Load it with dofile(root .. "/tools/tests/armed_test_kit.lua"). Not a test of its own:
-- tools/tests/boundary_guard_smoke.lua proves it.
--   Child(script, args, raise) M3: a child that raises for real exits non-zero with the raise at its own place
--   ExitProbe(play)           M4: plays the next frame in a child after the raise; the parent asserts its marker
--   LineOf(path, marker)      the line a raise marker sits on, for the raise Child expects
local Kit = {}

local windows = package.config:sub(1, 1) == "\\"
local function Quote(text)
    if windows then
        assert(not text:find('[\r\n"%%!&|<>^]'), "unsafe child argument: " .. text)
        return '"' .. text .. '"'
    end
    return "'" .. text:gsub("'", "'\\''") .. "'"
end

-- Child(script, args, raise) runs this interpreter on script with the list args, stderr folded into stdout, and
-- asserts that the child exited non-zero, printed raise ("file.lua:line: message") and a stack traceback, and
-- printed no "MSUF <label>: " report prefix (the raise did not go through ReportError). Returns the output.
-- A label that contains / \ or : is not seen; a test of such a site asserts its own prefix.
function Kit.Child(script, args, raise)
    local parts = { Quote(assert(arg[-1], "interpreter path required")), Quote(script) }
    for index = 1, #args do parts[index + 2] = Quote(args[index]) end
    local command = table.concat(parts, " ")
    -- cmd.exe strips the outer quotes of a command that starts with one.
    if windows then command = '"' .. command .. '"' end
    local pipe = assert(io.popen(command .. " 2>&1 || echo CHILD-EXIT-NONZERO", "r"))
    local output = pipe:read("*a"):gsub("\r\n", "\n")
    pipe:close()
    local name = table.concat(args, " ")
    assert(output:find("CHILD-EXIT-NONZERO", 1, true), name .. ": the child did not fail:\n" .. output)
    assert(output:find(raise, 1, true) and output:find("stack traceback:", 1, true),
        name .. ": the raise lost its own location or traceback:\n" .. output)
    assert(not output:find("MSUF [^/\\:\n]*: "), name .. ": the raise went through ReportError:\n" .. output)
    return output
end

-- ExitProbe(play): Lua 5.1 runs play when lua.c closes the child's state, after it printed the raise. play plays
-- the next frame (a frame's OnUpdate, timers) and prints a marker at its end. Lua drops a raise inside play, so
-- the parent must assert the marker. One probe per child.
function Kit.ExitProbe(play)
    assert(package.loaded.armed_test_kit_exit_probe == nil, "one exit probe per child")
    local probe = newproxy(true)
    getmetatable(probe).__gc = play
    package.loaded.armed_test_kit_exit_probe = probe
end

function Kit.LineOf(path, marker)
    local number = 0
    for line in io.lines(path) do
        number = number + 1
        if line:find(marker, 1, true) then return number end
    end
    error("marker missing: " .. marker)
end

return Kit
