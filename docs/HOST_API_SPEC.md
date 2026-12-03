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

## Suite bridge

`M.CreateEditorShell(P)` returns a shell bound to the calling editor's existing registry, list, inspector, navigation, widgets and translation services in `P`. An integrating bridge can feature-detect the factory before loading its 7.x shell implementation. The 8.0 host also operates with the Suite absent. The separately maintained Suite checkout owns its choice of provider.

## Profiles

Scope and part selection in the pilot live in the menu session. Enabling the pilot needs no new profile key. Profiles use the existing 7.0 schema, codec, defaults and override flags. `tools/verify_editor_profile_compat.lua <8.0-root> <7.0-release-root> <client>` exercises the normal upgrade, both import directions and the serialized rollback against a separate release tree.
