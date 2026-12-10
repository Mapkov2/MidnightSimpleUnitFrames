-- profile_corpus_golden_smoke.lua <repo root> <flavor>
--
-- The old-profile regression corpus on one client (tools/fixtures/profiles):
-- every corpus entry that lists the client loads through the real State
-- pipeline (SavedVariables, ADDON_LOADED, PLAYER_LOGIN, profile binds, a
-- fresh install, profile strings of every historical codec) and must give the
-- effective settings its golden file records, with every export -> import
-- round trip reproducing the profile. The check itself is
-- tools/profile_corpus_golden.lua; on a failure it prints the first differing
-- paths of each entry.
--
-- Regenerate the golden files only for a deliberate, reviewed behaviour
-- change: lua tools/profile_corpus_golden.lua <repo root> all --write
--
-- Plain Lua 5.1.

local root = assert(arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2], "flavor required (a matrix client or Forever)")

local Corpus = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local entries = Corpus.EntriesFor(root, flavor)
assert(#entries > 0, "the corpus has no entry for " .. flavor)

-- The legacy Windows CRT and Ubuntu's libc printed these values differently.
-- Keep both the canonical text and its exact binary64 round trip pinned.
local numericCases = {
    { 1020.25628662109375, "1020.2562866210938" },
    { -674.70001220703125, "-674.7000122070312" },
    { 0.95686280727386474609375, "0.9568628072738647" },
    { 832.00006103515625, "832.0000610351562" },
    { math.ldexp(1, -1074), "4.9406564584125e-324" },
    { math.ldexp(1 - 2 ^ -53, 1024), "1.7976931348623157e+308" },
}
for _, case in ipairs(numericCases) do
    local value, text = case[1], case[2]
    local values = Corpus.Flatten({ [value] = value })
    assert(values["[" .. text .. "]"] == text and tonumber(text) == value,
        "profile corpus failed canonical round trip for " .. text)
end

-- Exercise the real registry and the client's per-module error handler, then the corpus driver.
-- A successfully caught/reported module exception must still fail the entry.
-- Any saved-variables entry reaches the same path; skip the costly factory build.
local probe = entries[1]
for _, entry in ipairs(entries) do
    if entry.kind ~= "factory" then probe = entry break end
end
local injected = Corpus.RunEntry(root, probe, flavor)
assert(#Corpus.Check(root, probe, injected) == 0 and #injected.roundTripFailures == 0
    and #Corpus.UnexpectedErrors(injected, {}) == 0, "module fault probe did not start clean")
local attempts = 0
injected.world.core.MSUF_RegisterModule("corpus-injected-fault", {
    order = -1000, Enable = function() attempts = attempts + 1; error("injected-real-module-error") end,
})
injected.world.core.MSUF_ApplyModules()
assert(attempts > 0, "injected module transition did not run")
local runEntry = Corpus.RunEntry
Corpus.RunEntry = function() return injected end
print("Expected corpus rejection of injected module on " .. flavor .. ":")
local rejected = Corpus.CheckClient(root, flavor, { entry = probe.id })
Corpus.RunEntry = runEntry
assert(rejected == 1, "corpus accepted an error reported by the client's module dispatch")
local found = false
for _, message in ipairs(Corpus.UnexpectedErrors(injected, {})) do
    if message == "errorhandler | profile_corpus_golden_smoke.lua | injected-real-module-error" then found = true end
end
assert(found, "corpus lost the original file or message of the reported error")

local failures = Corpus.CheckClient(root, flavor)
if failures > 0 then
    error(string.format("%d of %d corpus entries differ from their golden files on %s", failures, #entries, flavor), 0)
end
print(string.format("profile_corpus_golden_smoke: ok (%s, %d entries)", flavor, #entries))
