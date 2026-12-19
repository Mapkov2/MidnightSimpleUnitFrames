# Combined search and page memory

`tools/tests/search_combined_heap_smoke.lua` boots the actual core and Options
graph, measures immediately before Options loads, builds every registered page
and expands its lazy sections. The same world then decodes the index and runs
exact, multiword and typo queries with the pages still retained. A test-only
observer samples each query immediately before its active fuzzy-distance cache
is released; these caches grow during the query. The reported peak includes
those caches, persistent tokens/character counts, locale caches and page widgets.
The observer is removed before checking the closed menu's retained heap.

Initial offline measurements (2026-10-24, base HEAD `03146e6c7`, concurrent H
source changes; KiB after full GC):

| Client/locale | Pages | Search records | Pages built | Combined peak | Closed |
| --- | ---: | ---: | ---: | ---: | ---: |
| Mainline/enUS | 33 | 6460 | 249022 | 269743 | 250989 |
| Mainline/deDE | 33 | 6460 | 249058 | 269972 | 251216 |
| Vanilla/enUS | 29 | 4265 | 174780 | 189496 | 176175 |
| Vanilla/deDE | 29 | 4265 | 174817 | 189727 | 176403 |

Fixed Mainline ceilings are 288 MiB open and 272 MiB closed; Vanilla uses
200 MiB open and 188 MiB closed, about 8-11% above these baseline peaks.
The release inventory runs all four combinations. This deliberately measures
the larger all-pages-built state rather than adding isolated index numbers.
The harness models native frames with retained Lua widget tables; it neither
estimates native frame/GPU bytes nor establishes in-game CPU or memory usage.

Search rebuild measurements (2026-12-18, live tree of that day plus the search
rebuild: plain decoded static rows, word ranking index packed three bytes per
posting; KiB after full GC). What the closed menu keeps is one switch,
`Search.KEEP_ON_CLOSE` in `MSUF_Menu2_Search_IndexBuild.lua`; the owner picks.
Measured side by side on Mainline/enUS (closed heap relative to the heap before
the first search; Lua calls with a call-driven clock, 2 ms slices):

| KEEP_ON_CLOSE | Closed menu | First search after a reopen | Worst slice |
| --- | ---: | ---: | ---: |
| "all": records, rows and word index kept | +17,169 KiB | 379 calls (no build) | - |
| "words" (default): only the packed word index kept | +3,713 KiB | 1,669,837 calls in 1,167 slices | 3,616 calls |
| "none": everything freed | +1,019 KiB | 2,292,679 calls | 3,616 calls |

Before the rebuild the closed menu kept +1,017 KiB. The first open builds in
1,511 slices (2,439,902 calls, worst slice 4,405; before 1,882,195 and 3,991).
"words" is the default: 2.6 MiB over the old closed value (764 KiB of it are the
rows' identity and label strings kept for the exact reattach compare), inside the 6 MiB
allowance, and the cheapest reopen inside it. The kept index is reused only when
the rebuilt rows are the same: same locale, same row count, each row's identity
and label equal to the kept ones in the same order (exact string compares), and
a fingerprint of the hint and text lengths equal; otherwise it is rebuilt.

`search_combined_heap_smoke.lua` with "words" (closed / kept word index, KiB):

| Client/locale | Combined peak | Closed (before: 66379 / 58068) | Kept word index |
| --- | ---: | ---: | ---: |
| Mainline/enUS | 97430 | 70246 | 2888 |
| Vanilla/enUS | 81158 | 61135 | 2247 |

The kept index budget in the test is 4,096 KiB. Nothing of the search runs while
the menu is closed or in combat: no search task or timer is left after close
(`search_entrypoint_slices.lua`), and an open menu's build pauses at the combat
edge and resumes on the menu's combat-end signal with 0 search calls between
(`search_combat_quiet_smoke.lua`). The decoded static rows stay under
`HEAP_BUDGET_KIB` (11776) in `MSUF_Menu2_Search_StaticIndex.lua` while open.
