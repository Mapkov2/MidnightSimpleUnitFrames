# Midnight Simple Unit Frames Changelog

## 8.0.0 - 2026-12-28

Changes since 7.10, the last stable release.

### Highlights

- **Edit your frames right in the preview.** Click a name, aura or castbar to open its settings. Use Sample to try long names, low health, full aura rows and long casts without changing your profile.
<!-- msuf-menu-link: none -->
- **Set a shared look and keep individual changes.** Use All frames to change shared settings. Hover over an override to compare both values. Click it to follow All frames again.
<!-- msuf-menu-link: none -->
- **Move frames and auras together.** Shift-click several elements in Edit Mode, drag them as a group and check the gaps to nearby frames. Search by name to find a covered element.
<!-- msuf-menu-link: none -->
- **Find a setting and change it right there.** Switch options on or off in search results, look up a spell by name or ID, or jump straight to the matching control.
<!-- msuf-menu-link: none -->
- **See your class resource on Target.** Add a second view of your own resource, give it a separate size and position, and keep it visible even with the Player frame hidden.
<!-- msuf-menu-link: none -->
- **Preview your layout before applying it.** Compare presets with your current profile. With MSUF Suite installed, you can also preview your modules before choosing Quick setup or Full setup.
<!-- msuf-menu-link: none -->

### Setup and appearance

- New and reset profiles use Modern Raid UI with class colors and contrasting names. Modern Dark remains available.
- Try Blizzard, Modern Dark, Wayfarer and Yulu in the unit and group frame editors, even without Suite.
- Switch frames, castbars, resources and icons between Square, Rounded and Slanted. Adjust the slant, round the icons or let health fade from green or class color to red.
- Choose Modern MSUF or keep Midnight Blue. Added five Gilroy weights, AvantGarde LT Book, Gotham Narrow Ultra and ITC Avant Garde Gothic Book.

### Menus and Edit Mode

- Hover over a dropdown choice to preview it. Copy individual settings in either direction and compare the old and new values before applying them.
- Undo and Redo survive closing the menu until you reload or switch profiles. Canceling a color change restores each frame's own color.
- Use Selected only to work on a covered frame. Edit both anchor points, enter precise offsets and preview raids of 10 to 40 players.
- Fixed scaled groups drifting while dragging, attached frames moving off screen after a reset and party or raid frames staying out of place when combat closes Edit Mode.
- Unit Frames and Group Frames can be turned off separately. MSUF tells you when a reload is needed.

### Party, raid and arena

- Attach each party member's target to any side of their frame or use a separate target block. Choose the gap, texture and color.
- Highlight your current group target with a solid border or a soft gradient. Group pet frames can now show incoming heals.
- Raid health percentages refresh after a revival. Spell indicators follow specialization changes and Priority Frames stay clear of separate raid groups.
- Arena preparation shows specializations until live names and health take over. New layouts keep opponents separated on widescreen displays.

### Auras and reminders

- My dots has its own section. Find tracked spells, Pandemic and spell order together.
- Choose how whole-second aura timers round. With decimals off, 1.1 seconds can display as 2 or 1.
- Custom Priority finds active spells farther down the list even with a low icon limit. Fixed debuffs respect your dispel borders and symbols.
- Buff Reminders use spells you can cast. Weapon oil reminders apply to the intended weapon and show the timer above the cooldown swipe.

### Castbars and resources

- Pick a color for the last channel tick and turn on a sound for each tick of supported player channels.
- Edit timer bars and the GCD under Player > Castbar, even with the Player frame off. Detached bars keep their positions when you change anchors or scale.
- Active casts continue while the UI is hidden. Late spell updates no longer leave the player castbar stuck after an empowered cast.
- Interrupt indicators follow stance and spell rank changes. Characters without an interrupt no longer see a red indicator.
- Resource predictions stay visible during casts. Missing mana marks return when maximum mana rises, and Druids regain their power bar after leaving a form that hides it.

### Profiles and transfers

- Include general macros, character macros or Suite action bar key bindings in a transfer. Review them before importing. Existing macro names are skipped.
- Large profile pastes show progress. Choose Keep positions to retain cooldown layouts, attachment sides and anchor points.
- Copying an inactive profile keeps its variants. A refused profile switch restores the previous selection, history and running modules.
- Anonymous usage reporting to Wago is off by default. You can opt in from the menu.

### Gameplay and client fixes

- Show unit tooltips normally outside combat and require Alt, Ctrl or Shift during a fight.
- On supported Retail 12.2 clients, you can hide the same debuffs Blizzard leaves off party and raid frames.
- On Classic, Dispellable by group skips debuffs your group cannot remove. On WoW Forever, range checks keep working after swing bar changes and reminders skip unavailable blessings.
- Updated all twelve language packs. Reduced repeat work during health, aura, castbar and resource updates.
