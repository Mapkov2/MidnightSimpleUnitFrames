# Menu2 editor API in MSUF 8.0

The Options addon publishes the editor on the existing Menu2 namespace after it loads. The existing host API version and its contracts still apply. Consumers can detect the editor by testing for `M.CreateEditorShell`.

## Native pages

Register once with `M.EditorShell.Register(id, spec, adapter)`. Supply an ordered `spec.scopes` array, `scopeLabels` for display, and the pinned part key in `global`. Registration allocates no frames. A page builds its visible editor with the following call.

```lua
local ui = M.EditorShell.Attach(ctx, {
    module = id, scope = scope, part = part, preview = buildPreview, title = title,
})
```

The adapter supplies `Parts(scope, ui)` and `BuildRow(parent, setting, ui, width)`. The first returns ordered parts with a stable key, display label and settings. The second returns the bound control and its containing frame. Unit frame rows use the existing native declaration and binding so that saved values, combat checks, ApplyService and history follow their original owners. Preview builders use the existing renderer for the relevant scope.

The returned UI supports `SetScope(scope)`, `SelectPart(part, showInPreview)` and `Reveal(scope, part, setting)`. Use a setting record or the unique setting key for the specific subview. Preview selection calls `SelectPart(part, false)` to avoid redirecting back to the same handle. The adapter can implement availability, presence, selection, actions and show/hide callbacks. A page must release preview ownership when it hides.

## Profiles

Scope and part selection in the pilot live in the menu session. Enabling the pilot needs no new profile key. Profiles use the existing 7.0 schema, codec, defaults and override flags. `tools/verify_editor_profile_compat.lua <8.0-root> <7.0-release-root> <client>` exercises the normal upgrade, both import directions and the serialized rollback against a separate release tree.

## Frame shapes and slanted icon shapes (2026-12-19); the version stays 1

The Suite's STYLE > Shapes page reads and writes MSUF's frame shapes through `MSUF_HostAPI.GetFrameShapes()`. It is optional: a caller tests for the function and reads it at the call. It returns the interface table documented in `Runtime/MSUF_FrameShapes.lua`, which has its own `version` (1). Parts are `"unitFrames"`, `"groupFrames"`, `"powerBars"`, `"castbars"` and `"classResources"`. Families are `"square"`, `"rounded"` and `"slanted"`. Size 1/2/3 stands for the corner strength 2/3/5. Lean 1/2 stands for the slant direction `RIGHT_DOWN`/`RIGHT_UP`.

- `Parts()` returns the part ids in display order. The array is shared: read it, never change it.
- `Label(part)` returns the part's English label, or nil for an unknown part.
- `Get(part)` returns `family, size, lean`. family is `"mixed"` when the part's frames differ. size is nil unless the corner strength is 2, 3 or 5. lean is nil unless the part is slanted and every frame of it cuts the same way. The resolvers the runtime draws with are read, so the answer is what the game shows.
- `Set(part, family, size, lean)` returns `changed`. part nil writes every part the way the menu's switches do. A single part writes its own switches and frames. When the write turns on a master switch that would restyle another part, that part's own switch keeps it as it was. A master switch whose family no part draws any more turns off, so going back to square ends as cold as before. Lean is written for unit and group frames only. Each Set is one undo step and queues one apply; nothing redraws synchronously. In combat, and for an unknown part, family, size or lean, Set writes nothing and returns false. The Suite never calls it in combat.
- `Revision()` returns a number that moves whenever any shape setting changes: through the menu, undo, a profile switch or Set.
- `Open()` returns `opened`. It opens All frames > Frame shape in MSUF's menu and loads the menu on demand. Inside the shared window it is ordinary page navigation, so Back returns to the caller's page. Open returns false in combat or when the menu cannot open.
- `SetFollowSource(source)` returns `accepted`. source is nil or `{ Line = function() -> text | nil, Open = function() }`. While `Line()` returns text, All frames > Frame shape shows it as one link row at the top of the part (`"<text> ›"`); a click calls `Open()`. The host decides the words, for example "Follows Shapes: Rounded", or nil for no row. `Line()` is read only when the part's rows are built and painted on the menu's own refresh: no OnUpdate, nothing per frame. nil removes the source. A table without both functions is refused (false) and leaves the old source in place.

Icon shapes: the `SHAPES` list of `MSUF_HostAPI.GetIconSkins()` gains `"SLANTED"` (lean 1: the top-left and bottom-right corners cut) and `"SLANTED_MIRROR"` (lean 2: the top-right and bottom-left corners cut). Each has a mask and a ring in `Shape.MEDIA`, like the other shapes. MSUF's own aura icon shape dropdown does not offer them yet. Adding the two choices changes the static search index, and its regeneration waits for the All frames session's last package.
