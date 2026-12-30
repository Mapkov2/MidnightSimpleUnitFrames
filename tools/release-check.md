# Compact release check

Run from any working directory:

    powershell -NoProfile -File <checkout>/tools/release-check.ps1

PowerShell 7 uses `pwsh` instead of `powershell`. Lua 5.1, luac 5.1 and
Python 3.12+ resolve from explicit `-Lua`/`-Luac`/`-Python` arguments, the
`MSUF_LUA`/`MSUF_LUAC`/`MSUF_PYTHON` environment variables, tools/lua51, or PATH.
A missing or wrong tool fails clearly. Helpers resolve from the runner's own
checkout. Every log identifies HEAD and whether tracked working-tree edits exist.
No git writes, installation or publication are performed.

The default named mutex serializes compact checks. For an existing external
scheduler, pass `-Slot <scheduler.ps1>` or set `MSUF_LUA_SLOT`; child fast-check
uses the same scheduler. Logs default to ignored dist/checks (`-LogDirectory`
overrides this). The fast runner remains usable by parallel development lanes.

On Windows, release-check runs the static search index wall-time probes one at a
time before it starts its parallel queue. Each client and locale keeps its
original inventory ID, arguments and time budget.

`tools/release-test-inventory.json` is the single test inventory for fast-check
and release-check. Each executable row declares its phase, clients and arguments.
`python tools/release_test_inventory.py --check` fails for a tracked or pending
test without an executable row or an explicit, reasoned exclusion. Exclusions
identify shared harnesses and frozen reference contracts; they do not count as
executed checks. New lane regressions must be registered before release.

One inventory runs locally and in push/nightly/release CI:

| Contract | Coverage |
| --- | --- |
| Generated lists | Module manifest exact outputs and negative probes (`python tools/test_module_manifest.py`); exact global keep policy (`python tools/gen_global_keep.py --check`); complete test inventory. |
| Freshness | Verify or regenerate ignored tools/menu_schema_coverage.json after verifying both current search indexes; never rewrite shipped indexes. Run the complete scorecard. |
| Fast check | Compile every shipped client graph; real core/Options boot and sparse persistence/transfer on Mainline, Vanilla, TBC, Mists, Forever; backward migration and ratchet. |
| Profiles and storage formats | Frozen V2 and V3 generator --check; exact sparse size, malformed inputs, rollback, inherited defaults and explicit overrides. Newer-revision backup, quarantine, immutable recovery history, the 2 MiB account recovery budget and corpus contracts on all five clients. Profile-sync ownership runs once. |
| Apply/Edit Mode | All five clients, including CRUD, capability differences, dispatcher and painted state, move/nudge/undo/lock and late Options history. |
| Menu | All five clients, every registered page/lazy section, exact schema-projected initial declaration count, query and visible exact-target navigation. Reopen, scanner, crosshair and search-entrypoint regressions. Both search index families run decoder heap checks in all twelve locales. Combined Options/page/index/fuzzy heap checks cover enUS and deDE on Mainline and Vanilla (Mainline 288/272 MiB open/closed; Vanilla 200/188 MiB). |
| Runtime robustness | Subscriber mutation, player-health maximum caching, class-resource builders, empower object reuse, module enablement boundaries, prediction/late-anchor/text writer recovery. Scheduler pending-key semantics run once; the pinned reload startup budget runs on Mainline. Root-only harnesses run once; the builder harness covers all five clients internally. |
| Namespace | Actual exports per client at core/login and Options boundaries; source-backed delayed exports. Negative probes remove a provider, keep only policy, use inactive clients/nil exports, cross phases, comment out a delayed publisher and exceed bounded legacy allowances. |
| Group preview | Mainline/Vanilla/Forever lifecycle, engine ownership, supported scenes, combat suspend/restore and independent owners. |

After intentional menu changes, `python tools/menu_schema_coverage.py --write
--refresh-indexes --lua <lua51>` explicitly regenerates both shipped indexes and
captures schema during those same page builds. Classic completes before the
Mainline digest is computed. Ordinary `--ensure`/`--check` runs never write indexes.

A missing/stale coverage projection needs a complete workspace build. This
preparation has its own Lua slot and is timed explicitly. Capture writes changed
serializable records after each page, retains only the bounded declaration union,
and drops widget callbacks. The read-only index build runs all five clients
concurrently, then merges each family in matrix order and checks its shipped
rows. An explicit refresh builds each family concurrently while still finishing
Classic before Mainline. All five initial-page projections then run concurrently.
Every client uses an isolated child and disjoint capture files. Each phase joins
completely before Python folds the records with the same
first-public/last-schema/set-union rules.
The development-machine contract-slot budget requires strictly less than 600
seconds. The complete elapsed budget requires strictly less than 630 seconds and includes
tool setup, generated checks, queue wait, projection preparation, scorecard,
all behaviour contracts and final freshness checks. All child output is retained;
any failed contract fails the runner. Freshness failures remain failures while independent contracts continue.
Namespace and Require readers share one source parse and bytecode inventory
per content SHA256 within the run, across all five clients and both load
phases. Compiler listings are collected in bounded batches; provider
observations remain client/phase-specific. Negative probes also verify
cache invalidation for equal-size edits and batched/standalone parity.
Contracts use up to 75% of the available logical processors, rounded down and
bounded to 1–12 workers. The five
setter replays and the complete fast-check lead the queue; fast-check inherits
its worker's slot (`-InheritedSlot`) and runs its unchanged checks sequentially inside that slot (standalone `fast-check.ps1` without `-Slot` runs its independent steps in parallel across up to 6 runspace workers and writes results in deterministic order).
A zero exit without its exact successful completion receipt is rejected.
The scorecard, namespace and the longer independent search, profile and castbar jobs follow as
soon as a worker becomes free. Each setter keeps one menu world for scalar, reset
and compound checks. Local thread workers claim independent jobs from an atomic
in-memory queue. Process workers use the mutex-protected cursor file. No worker waits for another
client's setter before running unrelated work. Exact run-ID inventories,
exit codes and both setter completion receipts are required. Every worker
uses the selected checkout as its working directory and acquires its own
external scheduler slot when supplied. The parent releases that slot before
starting workers, including for a capacity-one scheduler; its default mutex
excludes another compact release run. `-ParallelContracts:$false` stays serial.
Only the five initial control counts are decoded once from the complete validated
projection; the full document is not repeatedly materialized as PowerShell objects.
The receipt reports contract-slot time, projection preparation and complete
elapsed time separately; no test or preparation time is omitted from the total.

`-Reproducible` additionally requires exact versions and immutable Blizzard refs
from tools/check-pins.json, then runs the source audit against those commits.
The reusable release-check workflow verifies both Lua and PowerShell archives against SHA256 values in that file before extracting or executing them. The independent source-audit
job still follows upstream branch tips and reports drift separately. The frozen
Classic full gate is retired from CI.

Frozen suite cleanup uses `python tools/prune_frozen_tests.py --report <report.json>`.
Deletion additionally needs `--delete --release-log <successful-current-release.log>`
and `--start-snapshot <initial-file-hashes.json>`. New or changed files after that
snapshot are protected roots, as are all untracked tests. Every candidate is
hashed again before unlinking. When the owner explicitly requests the frozen
prune despite concurrent product failures, `--owner-approved` permits a completed
failing receipt for the same HEAD. It requires every contract summary and records
the receipt hash and override in the closure report; it never turns failures into
passes. The ordinary path still requires a current successful source projection.
An owner-designated list of abandoned dirty tests can be passed with
`--frozen-dirty <list.txt>`; retained dependencies and every budget smoke stay
protected even if listed. The closure validates every deletion path inside the
selected root and does not write git metadata.

The module manifest's optional `locale_work_sources` adds literal translation
calls and command help from named runtime sources to the missing-key report.
These generated English stubs are translation work, never loaded as translations.

Offline results establish these modelled contracts. Live WoW visuals, combat
taint, controller behaviour and measured CPU performance require their own proof.

Global keep generation reads `tools/global_keep_consumers.json`: the Suite base
commit, an LF-normalized Lua snapshot hash, exact read names and dynamic prefixes.
The hash identifies the reviewed working-tree snapshot when it includes edits
beyond the base commit. Neither generation nor `--check` reads an installed or
local Suite checkout. Refresh the contract deliberately when reviewing changed
consumer APIs, then review the generated policy before changing Bootstrap.

The runnable prune tool is `tools/prune_frozen_tests.py`; the manifest negative
probes are `tools/test_module_manifest.py`. The runner's required helpers are
`tools/check-common.ps1`, `tools/check-pins.json`, `tools/check_ready.py`,
`tools/check_chunk_cache.py`, `tools/check_chunk_cache.lua` and the inventory
above. Keep these files in the release source checkout alongside the runner.
The Python helper hashes the selected Lua inputs. The Lua helper compiles their
bytecode archive and loads it during the parallel checks. The final cache
integrity check verifies the SHA-256 digest and membership of those Lua
inputs. Earlier receipts describe the HEAD and working tree they tested.
