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

Closed menu and build time (2026-12-25). A closed menu keeps nothing of the search: no records, no rows, no word
index. Keeping any of it would leave memory for the client's collector to walk in combat, and "no cost at all"
could not be guaranteed. Every search after an opening therefore builds the index again, so the build itself is
what has to be fast:

- The word index is no list per word any more. The build collects each distinct text once, with its rows, and joins
  them into one string; a query finds its words in it with the client's `string.find`
  (`MSUF_Menu2_Search_Rank.lua`). A text and its translation are two entries, so each is filed once.
- The build starts when the search field gets the keyboard, not after typing. It takes 8 ms of a frame while the
  field has the keyboard, 16 ms once a query has waited a second on "Searching…" and 32 ms after two, otherwise 2 ms. The first letter and emptying
  the field leave it running.
- Combat stops it at once, wherever it is; it goes on when combat ends (`search_combat_quiet_smoke.lua`). Closing
  the menu drops it (`search_entrypoint_slices.lua`, `search_persist_smoke.lua`).

Process CPU time of one complete first search, Core and Suite together, 13,541 rows, offline Lua 5.1, best of four:

| Client/locale | Before | After |
| --- | ---: | ---: |
| Mainline/deDE | 1594 ms | 1000 ms |
| Mainline/enUS | 1172 ms | 875 ms |

The build produces the same rows field by field on Retail and WoW Forever in German and English. 1,162 player
queries gave the same rows, order and scores. One deliberate difference came afterwards: 30 static rows whose area
name ("Rahmen", "Stil") was not searchable now count it, which moved rows in 3 of 194 German queries and in no English one.

## Search words and new settings

Every setting has German and English everyday words in `tools/search_words/setting_words.<locale>.tsv`: Core's here, the
Suite's in the Suite's own folder of that name. The two `*_words_*` tests fail for a setting without words and for words
without a setting. After adding a setting:

1. Refresh the static index as described in `tools/menu_schema_coverage.py`.
2. `python tools/search_words/new_settings.py --lua <lua51> new.tsv` lists the settings without words in both repos, with
   the writing rules on top.
3. Fill in the words, then `python tools/search_words/new_settings.py --add new.tsv` files them and rebuilds both word files.
