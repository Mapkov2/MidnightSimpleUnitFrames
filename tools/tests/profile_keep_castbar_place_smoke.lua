-- "Keep positions" in the import review keeps what a castbar's X and Y count from, not only the two numbers.
--   lua5.1 tools/tests/profile_keep_castbar_place_smoke.lua <repoRoot> <flavor>
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local Corpus = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local function New()
    local w = Corpus.NewWorld(root, flavor, "Tester-Realm")
    Corpus.Login(w, {})
    return w
end
local sender, receiver = New(), New()
local theirs, mine = sender.env.MSUF_DB.general, receiver.env.MSUF_DB.general
local cases = {}
for unit, def in pairs(sender.core.Castbars.UNIT_CASTBAR) do
    if def.detached and def.x then
        cases[#cases + 1] = { unit = unit, def = def }
        -- Both directions: a free castbar meets one at its frame, and the other way round.
        local free = #cases % 2 == 0
        theirs[def.detached], mine[def.detached] = not free and true or nil, free and true or nil
        mine[def.x], mine[def.y] = 11, 12
        cases[#cases].free = free
    end
end
assert(#cases >= 3, flavor .. ": no castbars to compare")
theirs.castbarPlayerBarWidth = 333
local text = assert(sender.core.PublicGlobals.MSUF_ExportSelectionToString("all"))
local W = receiver.core.ProfileWorkbench
local review = assert(W.ReviewImport(text))
W.Preserve(review, "positions", true)
assert(W.CommitReview(review))
mine = receiver.env.MSUF_DB.general
assert(mine.castbarPlayerBarWidth == 333, flavor .. ": the import itself did not arrive")
for _, case in ipairs(cases) do
    assert(mine[case.def.x] == 11 and mine[case.def.y] == 12, flavor .. ": " .. case.unit .. " lost its offsets")
    assert((mine[case.def.detached] == true) == case.free,
        ("%s: the %s castbar %s"):format(flavor, case.unit, case.free and "moved to its frame" or "left its frame"))
end
-- Without the button the sender's place arrives.
W = New()
review = assert(W.core.ProfileWorkbench.ReviewImport(text))
assert(W.core.ProfileWorkbench.CommitReview(review))
for _, case in ipairs(cases) do
    assert((W.env.MSUF_DB.general[case.def.detached] == true) == (theirs[case.def.detached] == true),
        flavor .. ": " .. case.unit .. " ignored the import")
end
print("PASS " .. flavor .. ": Keep positions keeps the castbars' place")
