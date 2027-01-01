# Midnight Simple Unit Frames Changelog

## 8.0.0-beta12 - 2027-01-01

Changes since 8.0.0 Beta 11.

### Highlights

- First-time setup now guides you through recommended layouts and preset selection.
<!-- msuf-menu-link: none -->
- Preview fonts across your UI, adjust individual frames and reset only the settings you choose.
<!-- msuf-menu-link: none -->
- Set the drawing order for unit frames, cast bars and resources from the same layer controls.
<!-- msuf-menu-link: none -->

### Frames and auras

- Health and power bar widths stay independent when you edit or sync a layout. Absorb shields stay aligned when incoming heals are hidden.
- Group frames can show missing power. Aura duration bars stay inside their icons, and hidden spell icons stay hidden when you change presets.
- Imported aura filters can be edited even when spell IDs were saved as text. Keeping your fonts also preserves aura and spell icon text sizes.

### Editing and compatibility

- Group previews follow the selected layout and show changes to borders, status icons and text. Dragging a slider groups repeated writes and keeps undo consistent.
- The crafting cast bar shows queue progress and remaining time. The Forever keyboard preview preserves accented characters.

## 8.0.0-beta11 - 2026-12-30

Changes since 8.0.0 Beta 10.

### Highlights

- Clicking a frame while a player is in a vehicle now targets the unit shown on that frame.
<!-- msuf-menu-link: none -->
- Profile imports now show whether they include Suite settings and accept more profiles exported with text strings.
<!-- msuf-menu-link: none -->
- Menu search ranks settings by what you want to change and finds more results in your language.
<!-- msuf-menu-link: none -->

### Unit frames and auras

- New profiles use the Raid layout for Mythic raids. Switching raid types or leaving a raid restores the appropriate frames.
- Raid resource markers keep their placement when profiles sync. Upcoming spell costs appear on the correct power bar.
- Hidden portraits, auras, cast bars and class resources do less work. Focus interrupt tracking stays current.

### Media and editing

- Import local fonts and textures by path. Missing texture messages now identify the file.
- Group indicator previews follow specialization changes. Single-setting copies respect hidden controls.

## 8.0.0-beta10 - 2026-12-28

Changes since 8.0.0 Beta 9.

### Highlights

- Health bars now support slanted segments and fitted textures, with optional flashes when you take damage or gain a shield.
<!-- msuf-menu-link: none -->
- Choose an absorb icon for health text on individual, party and raid frames.
<!-- msuf-menu-link: none -->
- Player power now updates smoothly when the bar is visible and stops repainting when hidden.
<!-- msuf-menu-link: none -->

### Unit frames and auras

- Portraits can use a shield shape. Party and raid frames can show a skull in place of a dead player's name.
- Shield overflow now refreshes when incoming heals change. Switching targets at the same health clears the previous target's damage and healing effects.
- Shaped aura icons respect the selected Pandemic border thickness and can use a circular shadow.

### Editing and profiles

- Importing a profile with Keep positions preserves cooldown bar positions.
- Changing a frame layout during a cast preserves the soul shard prediction.
- The layer overview now shows custom nameplate labels as written.

## 8.0.0-beta9 - 2026-12-26

Changes since 8.0.0 Beta 8.

### Highlights

- Copying an inactive profile now keeps its migrated variants.
<!-- msuf-menu-link: none -->
- Party and raid frames return to their saved positions when combat closes Edit Mode.
<!-- msuf-menu-link: none -->
- Resetting frame positions keeps attached frames next to their anchors.
<!-- msuf-menu-link: none -->

### Frames and auras

- Group spell icons now follow specialization changes. Health percentages refresh when a group member is revived.
- On Classic, the dispel highlight no longer flags debuffs your group cannot remove. On WoW Forever, buff reminders skip unavailable blessings.

## 8.0.0-beta8 - 2026-12-24

Changes since 8.0.0 Beta 7.

### Highlights

- **Preview your setup before installing it.** Compare frame presets and preview Suite modules before choosing quick or full setup. You can also keep your current profile.
<!-- msuf-menu-link: none -->
- **Choose what travels with a profile.** Macros and Suite action bar key bindings are optional. Review them before importing. Existing macros with the same name are skipped.
<!-- msuf-menu-link: none -->
- **Try the new Modern Raid UI defaults.** New and reset profiles use class colors with contrasting names. The darker preset remains available.
<!-- msuf-menu-link: none -->

### Frames and menus

- Edit Mode shows screen dimensions when positioning unit frames, groups and castbars. Group pet frames can show incoming heals.
- Adjust the final tick of a channel and check the result in the castbar preview.
- The Dashboard button for https://msuf.dev/ shows the Suite logo when Suite is loaded and the MSUF logo otherwise.

### Beta testing

- Back up your profiles before testing. Some automated checks for backup history, profile defaults, frame positions and group previews are still failing. Please include your game version and preset when reporting a problem.

## 8.0.0-beta7 - 2026-12-23

Changes since 8.0.0 Beta 6.

### Highlights

- **Compare frame settings at a glance.** Hover over an individual frame override to compare it with All Frames. Related settings now sit under short section headings.
<!-- msuf-menu-link: none -->
- **Find your way back after a search.** The editor highlights the selected row and returns to your previous scroll position when you clear the search.
<!-- msuf-menu-link: none -->
- **Import large profiles with progress feedback.** MSUF processes long pastes in smaller batches. If a profile switch is refused, it restores the previous selection, history and running modules.
<!-- msuf-menu-link: none -->

### Menus and setup

- The Dashboard now links to the MSUF homepage at https://msuf.dev/ for shared profiles and login skins. Wago profiles remain available in setup and on the Profiles page.
- Try the Modern MSUF theme or keep the original Midnight Blue. The font list now includes five Gilroy weights and ITC Avant Garde Gothic Book.
- The menu stays on screen after display or scale changes. Opening it for the first time shows a localized loading message.
- Resetting castbar colors leaves unrelated options alone. Health gradients, shading and frame colors now keep their individual settings.

### Edit Mode and previews

- Moving a scaled group or nudging an aura now records the same position you see on screen. Undo also covers focus interrupt preview adjustments.
- Resizing a frame repositions its attached castbar. Changing anchor mode preserves the player castbar position.
- Edit Mode popups fit the available space and keep their position when you change their scale. Releasing a preview handle applies the last movement.

### Frames, auras and resources

- Group frames refresh layout, names and range backgrounds after roster changes. Decimal raid health percentages reuse the current health reading.
- Rounded aura borders retry when restrictions lift. Resetting shared aura positions now reaches every boss and arena frame.
- Interrupt indicators respond to stance and spell rank changes. Interrupted channels clear their markers, and cast times reserve space for the selected number format.
- Detached power text follows its bar. Disabling the class resource bar also hides cost markers, and independent bars update when frame scale changes.

## 8.0.0-beta6 - 2026-12-22

Changes since 8.0.0 Beta 5.

### Highlights

- **Keep your frame colors when you cancel.** Canceling a color change restores each frame's own color, even when you edited several frames together.
<!-- msuf-menu-link: none -->
- **Track casts through UI changes.** Active casts keep updating while the interface is hidden. Late spell updates no longer leave the player castbar stuck after an empowered cast.
<!-- msuf-menu-link: none -->
- **Keep important auras in view.** Custom Priority can now show an active spell farther down your list even when the icon limit is low.
<!-- msuf-menu-link: none -->

### Auras and group frames

- Fixed debuffs show the dispel borders and symbols you selected. The reminder preview uses the same spell order as your frames.
- Changes to Boss and Arena auras reach every frame in the group. Opening settings preserves individual boss icon sizes.
- Shields and incoming heals keep their out-of-range opacity when colors refresh.

### Editing and profiles

- Typed positions now place timer bars and the detached global cooldown bar where you expect. Clicking the preview without dragging keeps Fit enabled.
- Search opens the matching aura list. Gamepad users can open the selected mover directly and return to the menu after answering a prompt.
- Switching profiles outside the menu preserves inactive status settings. Turning off MSUF scaling leaves subsequent changes to Blizzard's UI scale in place.

## 8.0.0-beta5 - 2026-12-22

Changes since 8.0.0 Beta 4.

### Highlights

- **Find a covered frame in Edit Mode.** Search the element list by name, including aura groups. Choose Only show this to work on one element at a time.
<!-- msuf-menu-link: none -->
- **Check spacing while dragging.** See the gaps to nearby elements and keep track of the frames in a group selection.
<!-- msuf-menu-link: none -->
- **Try difficult layouts before a fight.** Use Sample in the unit frame preview to test long names, boss health, heal absorbs, full aura rows and long casts without changing your profile.
<!-- msuf-menu-link: none -->

### Setup and editing

- Return to first setup after opening profile import. With MSUF Suite installed, quick setup now carries your frame choices into the Suite installer.
- Keep undo and redo steps when reopening the menu. Discarding an Edit Mode session also restores participating add-on elements.
- See current and proposed values when copying frame dimensions, text sizes and overrides. Each frame remembers the section you last edited.
- Reset a frame together with its castbar. Switching sections cancels an outdated reset prompt.
- With Suite 0.94 Beta, position the Loss of Control alert using a sample at its Blizzard Edit Mode anchor.

### Search and fixes

- Search understands more questions in English and German and shows where each setting lives. Updated labels and translations across all twelve locales.
- Detached player power bars keep their position as class resources change. Applying a look now resolves inherited health colors more reliably.
- Reduced repeated work during castbar, aura, class resource, health and absorb updates.

## 8.0.0-beta4 - 2026-12-21

Changes since 8.0.0 Beta 3. Restart WoW after updating to load the new fonts.

### Highlights

- **Multi-select aura groups in Edit Mode.** Hold Shift to select Auras3 preview groups alongside unit frames, move or nudge them together and keep selection highlights in sync.
<!-- msuf-menu-link: none -->
- **My dots as its own unit editor part.** Promoted My dots out of Debuffs tabs into a top-level part and gave Alt mana and Extra health their own switches.
<!-- msuf-menu-link: none -->
- **Standalone Looks presets.** Unit Frames and Group Frames now expose Modern Dark, Wayfarer, Yulu and Blizzard look presets directly from Core even when MSUF Suite is not loaded.
<!-- msuf-menu-link: none -->

### Editing and previews

- Hover over dropdown choices to preview a change without saving it. Preview panel arrangements in Looks and Icon Skins.
- Copy individual settings between compatible frames in either direction. Undo and redo labels show the old and new values.
- Adjust a selected preview element's size alongside its position. In Edit Mode, preview 10 to 40 raid members and adjust Boss or Arena spacing from the frame popup.
- Find the global cooldown under Player timer bars. Added AvantGarde LT Book and Gotham Narrow Ultra to the font list.

### Menu, search and fixes

- Search understands more everyday English and German phrases and shows details for exact matches.
- Right-click the swing timer preview to show or hide its layer controls. Zoom buttons now fit translated labels.
- Improved window scaling feedback and fitted icon highlights to shaped borders.
- Reduced repeated work during aura updates, class resource changes and menu navigation. Added safeguards for restricted health, power and group values.
- Fold the navigation rail automatically only below 1044px wide (with a temporary peek toggle below that width) and fix reflow when changing menu scale.
- Polished editor tab selection motion, dropdown chevron layering, switch contrast, setup button alignment, Group Editor layout grid caption, Edit Mode logo timing and the default Retail preview background.
- Search now labels quick toggle switches On/Off, ranks internal accordion toggles below real settings and removes duplicate section rows.
- Updated menu background opacity and My dots translations across all twelve locales.

## 8.0.0-beta3 - 2026-12-19

Changes since 8.0.0 Beta 1. Restart WoW after updating to load the new artwork.

### Highlights

- **Choose one frame shape.** Switch MSUF frames, class resources, castbars and icons together between Square, Rounded and Slanted, with slant strength and rounded icon step controls.
<!-- msuf-menu-link: none -->
- **Find and toggle settings faster.** Search ranks results by everyday words, folds repeated per-frame entries, switches settings right from the result list and keeps your query while changing pages.
<!-- msuf-menu-link: none -->
- **Select multiple movers and previews.** Hold Shift to select and adjust multiple Edit Mode movers as well as unit and group editor previews together.
<!-- msuf-menu-link: none -->
- **Turn unit or group frames off.** Module off switches let you disable Unit Frames or Group Frames cleanly for the session.
<!-- msuf-menu-link: none -->

### All frames, menus and editing

- Rebuilt All frames as a ten-step checklist with tiles, symbols and each frame's own values. Moved timer bars to Player > Castbar, keeping them usable while the Player frame is off.
- Fold the navigation rail to an icon strip behind a menu button, and light up a part's preview element while hovering its row.
- Moved Class resource under Power bar in the unit editor parts list, added color dots on Health bar headings for absorb and prediction colors, and let the Edit Mode Cast button choose either the frame's castbar or the All frames castbar.
- Fixed menu scale slider dragging, direct clicks on status tile checkboxes, card color outline gear placement, inspector scroll range, swapped inspector rows and preview drags when changing profiles.

### Frames, castbars, colors and WoW Forever

- Added Blizzard Absorb and Blizzard Heal Absorb bar textures with Blizzard's shield stripes, plus a color picker for the highlighted last channel tick.
- Live frames preview the edited color while the color picker is open.
- Fixed Edit Mode leaving frames locked when started from a frame page, castbar shifts when detaching or reattaching near the screen edge, ClassPower preview anchoring, group-page Undo scoping and Warrior Shield Bash rank tracking on WoW Forever.

### Performance

- Reused compiled frame specs in Looks previews, asked MSUF Suite only for preset keys until a preset is staged, skipped redundant secret-value and unchanged scalar checks, shared Colors click-target scripts and skipped repainting hidden windows.

## 8.0.0-beta1 - 2026-12-17

Changes since 8.0.0 Alpha 12.

### Highlights

- **Show class resources on your target frame.** Position and size a second view of your own resource. The player frame can stay hidden while the target display is active.
<!-- msuf-menu-link: none -->
- **Choose a health gradient.** Fade from green or the unit's class color to red as health falls. Preview the result on unit and group frames.
<!-- msuf-menu-link: none -->
- **Choose a starting layout.** Frame setup offers ten presets even without MSUF Suite. With Suite installed, your choice carries over into setup.
<!-- msuf-menu-link: none -->

### Frames and auras

- Set health and power fill directions separately. Choose textures per frame and add divisions to group bars.
- Choose which buffs and debuffs to show, including more filters for spells you cast. MSUF Highlights uses the selected list and still respects your blacklist.
- Find Dispel settings alongside related border controls. Aggro tests now update the detached preview.
- Improved spacing for health and power text on short frames and made timers easier to read on small group aura previews.

### Editing and search

- Focus on a single mover in Edit Mode. Back and Forward remember more of your place in the editor.
- Search understands more questions about frames and auras. You can also filter the settings list inside the editor.
- Restore your previous global font after trying a new look. Improved dropdown placement and the fit of frame previews in narrow windows.
- Fixed changes to destination status icon previews when copying settings and restored the preferred menu size after zooming out.

### Unit frame text and translations

- Reduced repeated checks when health and power text updates in combat, including compact numbers and percentages.
- Added translations for profile recovery, slash commands, frame settings and menu controls.

## 8.0.0-alpha13 - 2026-12-17

Changes since 8.0.0 Alpha 12.

### Highlights

- **Show class resources on your target frame.** Position and size a second view of your own resource. The player frame can stay hidden while the target display is active.
<!-- msuf-menu-link: none -->
- **Choose a health gradient.** Fade from green or the unit's class color to red as health falls. Preview the result on unit and group frames.
<!-- msuf-menu-link: none -->
- **Choose a starting layout.** Frame setup offers ten presets even without MSUF Suite. With Suite installed, your choice carries over into setup.
<!-- msuf-menu-link: none -->

### Frames and auras

- Set health and power fill directions separately. Choose textures per frame and add divisions to group bars.
- Choose which buffs and debuffs to show, including more filters for spells you cast. MSUF Highlights uses the selected list and still respects your blacklist.
- Find Dispel settings alongside related border controls. Aggro tests now update the detached preview.
- Improved spacing for health and power text on short frames and made timers easier to read on small group aura previews.

### Editing and search

- Focus on a single mover in Edit Mode. Back and Forward remember more of your place in the editor.
- Search understands more questions about frames and auras. You can also filter the settings list inside the editor.
- Restore your previous global font after trying a new look. Improved dropdown placement and the fit of frame previews in narrow windows.
- Fixed changes to destination status icon previews when copying settings and restored the preferred menu size after zooming out.

## 8.0.0-alpha12 - 2026-12-16

Changes since 8.0.0 Alpha 11.

### Highlights

- **Copy sizes separately.** Choose whether to transfer frame dimensions and positions when copying settings. Priority frames now account for the size of the group they inherit from.
<!-- msuf-menu-link: none -->
- **Keep the editor on screen.** The options window now limits its scale to the space available and brings the title bar back into view after a screen size change.
<!-- msuf-menu-link: none -->
- **Check range in WoW Forever.** Range fading now updates when you start or stop moving. Focus and other units use their own range checks, even when they share your target.
<!-- msuf-menu-link: none -->

### Frame settings

- Adjust group frame width and height from the preview selection bar. Reset both dimensions in one step.
- Find related unit settings together, with clearer color swatches, section links and reset controls.
- Fixed cases where toggling a setting twice left a local override in place. Aura filters and shared colors now keep inherited values more reliably.

### Fixes

- Fixed compact health and power numbers on 12.2, including clients that use a decimal comma.
- Improved opening Options from the game menu or a keybind when combat begins during loading.
- Fixed target range checks dropping after swing timer bars refresh in WoW Forever.

## 8.0.0-alpha11 - 2026-12-16

Changes since 8.0.0 Alpha 10. Restart WoW after updating to load the new artwork.

### Highlights

- **Compare frame styles.** Open Looks to preview styles for units and groups, including MSUF Default, Blizzard, Modern Dark, Wayfarer and Yulu.
<!-- msuf-menu-link: none -->
- **Find settings by section.** The unit and group editors now open with tiles that take you to related controls. Color swatches show your current choices.
<!-- msuf-menu-link: none -->
- **Copy settings between frames.** Choose which settings to transfer in the copy window. The raid editors also support paired copy and reset actions.
<!-- msuf-menu-link: none -->

### Editing and appearance

- Added segmented bar textures with horizontal and vertical variants. Updated how textures fit rounded frames.
- Refined color and opacity controls. History now gives edits clearer names and groups changes made while trying a look.
- Updated header search, translated search results and navigation to editor settings.

### Frames and previews

- Adjusted Edit Mode popup placement and frame movement near screen edges.
- Updated player castbar previews, power text settings and spell indicator controls.
- Improved group member target handling in combat and updated the swing timer preview for WoW Forever.

## 8.0.0-alpha10 - 2026-12-15

Changes since 8.0.0 Alpha 9.

### Highlights

- **Move the frame you are editing.** Enter Edit Mode from the toolbar or Move on screen to minimize the menu and work on the selected frame or group. The menu returns when you finish, unless you took control of the window or entered combat.
<!-- msuf-menu-link: none -->
- **Edit anchors directly.** Choose what to attach to, the attachment points and the X and Y offsets. Numeric fields accept a decimal point or comma. Align supported frames with the first cooldown row and adjust the global cooldown layout origin.
<!-- msuf-menu-link: none -->
- **Preview the whole group.** While editing one member, a small grid shows how the group grows as you change spacing, row and column limits or raid size.
<!-- msuf-menu-link: none -->

### Edit Mode and previews

- Improved selection and movement for hidden units, overlapping frames, group members and Priority Frames. A click without movement no longer starts a drag. Quick releases, interrupted drags and undo now follow the position you previewed.
- Adjusted popup placement and scaling near screen edges. Fixed old focus requests reopening the wrong setting after a canceled menu action.
- Previews follow the selected part after anchor edits and keep the whole castbar in view when selecting its icon, spell name or timer. Manual panning takes priority.
- Improved the size fields, zoom, selection handles and layer shortcuts. Shift-click switches between moving text together or separately.
- Group samples refresh after pending font and bar changes. Improved portrait, aura and background previews, including reuse of sample frames and returning from combat.

### Unit and group editors

- Updated Frame Defaults and per-frame overrides. The shared bar mode now warns that it resets individual modes. Empty text positions explain why font size is unavailable.
- Improved detached power text contrast on bright fills and kept text slots aligned when changing bar layout. Detaching a castbar preserves its screen position.
- Fixed name color swatches mixing local and inherited colors. Party, Raid and Mythic Raid editors use their own palettes, including health, power and dead or offline backgrounds where enabled.
- The search index uses less memory when it first opens. It now builds the full search text for each setting on demand.
- Updated status icon navigation and fixed spell indicator settings on first access. Refined aura controls, numeric labels, dropdown backgrounds, editor sections and search results.
- On Retail, Brewmasters can show Stagger as a percentage of maximum health when the game makes the values available.

### Setup and profiles

- With a compatible MSUF Suite installer, preview the selected frame preset before applying it. Returning to setup keeps your selection.
- Fixed stale profile variant selections after switching profiles. Updated all twelve locales and both search indexes.

## 8.0.0-alpha9 - 2026-12-15

Changes since 8.0.0 Alpha 8.

### Highlights

- **Set shared Frame Defaults.** Apply common settings to unit and group frames while keeping custom values. Choose Use Frame Defaults on a part to make it follow shared changes again.
<!-- msuf-menu-link: none -->
- **Return to the same part of the editor.** Menu history restores the selected frame, section and scroll position when you go back.
<!-- msuf-menu-link: none -->
- **See your threat lead.** When a tank has a lead over the next contender, threat text can show values above 100% on unit and group frames where the game provides the data.
<!-- msuf-menu-link: none -->

### Editors and search

- Layer shortcuts follow the selected frame or spell indicator. The overview includes Suite nameplates when available.
- Refined selection and dragging in unit and group previews. Updated color previews, editor panels and the anchor picker.
- Searching for party target spacing opens the Gap setting under Party even if you were editing Raid.
- Refreshed search data and translations across twelve locales.

### Combat and profiles

- Improved close-range target fading for Warriors and Hunters on WoW Forever. Hunter swing timers account for Auto Shot restarting after a melee swing.
- Improved Druid mana tracking when changing forms during a cast. Updated channel transitions, castbar artwork and instant spell color handling.
- Profile imports combine repeated aura refreshes and preserve individual frame overrides.

## 8.0.0-alpha8 - 2026-12-13

Changes since 8.0.0 Alpha 7. Restart WoW after updating so the client can load the new textures.

### Highlights

- **Find settings by spell name or ID.** Search includes aura presets, custom auras and spell indicators. Filter results by Settings, Pages, Help or Suite and use Show more results to go beyond the first page.
<!-- msuf-menu-link: none -->
- **Animate health bars.** Choose Light sweep, Flow, Shimmer, Pulse, Wave, Molten or Embers. Adjust speed and strength, or keep the effect inside the filled portion of the bar.
<!-- msuf-menu-link: none -->
- **Choose how aura timers round.** The global Round Up Duration Text switch applies to unit and group frames. With decimals set to zero, 1.1 seconds displays as 2 when enabled or 1 when disabled. Decimal timers keep their precision.
<!-- msuf-menu-link: none -->

### Frame styling and previews

- Add markers every 10% to health, power and resource bars. Combo points and runes keep their own counts.
- Disabled editor controls explain which setting to change. Unit and group previews make it easier to select handles and adjust individual parts.
- Click a color swatch to paint a preview, then click it again to stop. The picker gives feedback when you save a color or reach the 27-color limit.
- Review where icon skins apply and reset shape and skin overrides together.

### Edit Mode and search

- Resize Edit Mode popups by dragging and right-click to restore 100%. Use the mouse wheel to change grid spacing or background opacity.
- Search recognizes more typos, joined words and phrases such as "turn off pet frame". Help results use the new 8.0 menu paths.
- Updated the dashboard, welcome message and translations across twelve locales.

### Fixes and performance

- Detached bars and frames anchored to Suite cooldown bars respond to size and source changes. Adjusted the background edges of group health bars.
- Reduced repeated work when validating large profiles and recording undo history. Localized aura aliases use a more compact format, and older changelog entries load on demand.

## 8.0.0-alpha7 - 2026-12-12

Performance and editor improvements since 8.0.0 Alpha 6.

### Highlights

- **Fewer repeated updates.** Health and power text reuse unchanged values. Castbar glows use native animation when available, and portraits and bar effects create visual layers as needed.
<!-- msuf-menu-link: none -->
- **More control in previews.** Adjust more X and Y offsets directly on unit and group previews. Frame size now has its own setting.
<!-- msuf-menu-link: none -->
- **Easier settings navigation.** Collapse sections in the full settings list, find dependent controls under their switches and reset a single frame or group.
<!-- msuf-menu-link: none -->

### Frame settings and compatibility

- Reduced repeated range, class resource and aura updates. Health text handles restricted absorb values separately from ordinary health numbers.
- Fixed competing attempts to hide the same Blizzard frames when another unit frame addon is active. Deferred frame moves while Blizzard Edit Mode is open.

## 8.0.0-alpha6 - 2026-12-10

Changes since 8.0.0 Alpha 4 (including internal Alpha 5 work).

### Highlights

- **Redesigned Frame Defaults.** Frame Defaults now organizes all shared Unitframe and Party/Raid defaults into four clear collapsible groups (**Bars**, **Power, Absorbs & FX**, **Text, Auras & Icons**, and **Castbar & Anchoring**) with direct preview clicking, a zoomed 3-bar Castbar preview, global Aura icon style & Icon Skins integration, and a live Party/Raid bar sample.
<!-- msuf-menu-link: none -->
- **Detached Player GCD bar & Castbar preview.** When placed separately, the Player GCD bar now renders at its exact runtime position relative to the Player frame in the Unitframe preview, can be clicked, dragged 1:1, and nudged directly in the preview, and stays synchronized with Edit Mode. Fixed detached Castbar scaling and canvas panning.
<!-- msuf-menu-link: none -->
- **Modern pill On/Off switches.** Replaced the boxy sidebar toggles across the 8.0 editors with rounded pill switches matching Gameplay and Quality of Life, with improved dark-skin contrast in the Off state.
<!-- msuf-menu-link: none -->

### Editors, Previews & UX

- **Gradients & Animation.** Bar shading gradients lead in Basics; Health color gradient (HP%) is directly clickable and switches Bar mode to Gradient automatically. Animation now combines Aura animations with Bar & Power FX.
- **Frame shapes in Frame Defaults.** Fixed Rounded frame texture and Slanted bars applying cleanly to the Frame Defaults preview.
- **Edit Mode & Blizzard frame toggle.** Moving a frame via "Move on screen" now parks the menu cleanly without jumping; renamed Whole frame / Whole group to clearer On/Off labels and restored **Force Blizzard frame on** prominently in Basics.
- **Colors & Suite integration.** Colors page supports inline, synchronized Suite color controls alongside MSUF's frame and castbar color settings.
- **Locales & Search.** Updated all 12 locale catalogs and regenerated the Menu2 static search indexes.

## 8.0.0-alpha4 - 2026-12-09

Changes since the public 8.0.0 Alpha 1. This alpha includes the work from the internal Alpha 2 and Alpha 3 builds.

### Highlights

- **Unit and group frame editors.** Pick a part to edit next to the live-style preview. The inspector groups related settings, explains disabled controls and links to the option that enables them. It remembers open groups, shows search hits under the part they edit and scrolls the active part into view.
<!-- msuf-menu-link: none -->
- **Party member targets.** Attach each target bar to any side of its party member, or use the separate target block. Set the gap, texture and color. The attached bars follow their members in both the editor and Edit Mode previews. Rounded group styling also reaches member targets, group pets and allied boss bars.
<!-- msuf-menu-link: none -->
- **Player resources.** The player preview defaults to the character's own class resource and shows configured extra health and Alternative Mana bars. The Class resource inspector groups appearance, colors, text, placement, visibility and class-specific controls. Detached power and class resource previews follow their live anchors, including when anchored to the Cooldown Manager.
<!-- msuf-menu-link: none -->
- **Faster Options.** Options preloads during the login loading screen. Heavy sections and part lists build as they come into view. Search can still open a setting directly, and Options and Edit Mode pause background work while closed.
<!-- msuf-menu-link: none -->

## 7.0.52-beta3 - 2026-12-02

### Highlights

- **Group target highlight.** Set the selected unit's border thickness and layer separately for party, raid, and Mythic Raid frames under Group Frames > Frame Indicators. A warning appears when the frame outline can cover the highlight.
<!-- msuf-menu-link: none -->

### Fixes

- The target highlight now draws above the normal frame outline at the same layer. Aggro and dispel borders retain priority at the same layer.
- Group frame setup skips redundant border alpha updates. Preview frames create a target border only where they display one.

## 7.0.52-beta2 - 2026-12-02

### Highlights

- **Search.** Reopen recent searches and jump directly to the setting highlighted in the results.
<!-- msuf-menu-link: none -->
- **Druid resources.** Choose how Player Power, Class Resource, and Alternative Mana stack by form when Player Power is detached.
<!-- msuf-menu-link: none -->
- **Edit Mode.** Choose between overlapping elements before opening a settings panel. Hover a choice to see which element it controls.
<!-- msuf-menu-link: none -->

### Fixes

- Refined castbar spell text, timer spacing, and preview placement. Profile transfers preserve castbar layout settings.
- Improved aura spacing, previews, and visibility as unit frames appear or disappear.
- Refined frame outline placement and health change previews. Party and raid samples follow the live frame layout more closely.
- Updated the Options window controls and improved menu previews and navigation at different window sizes.

## 7.0.52-beta1 - 2026-11-29

### Highlights

- **Health and power animations.** Choose new damage, healing, and fill-edge effects for health bars and preview them in the dropdowns. Power bars support smooth and chunked fills.
<!-- msuf-menu-link: none -->
- **Alternative Mana power text.** Show your current mana, maximum mana, or percentage on the Alternative Mana bar, with adjustable size and position.
<!-- msuf-menu-link: none -->
- **Frame Outline.** Enable **Keep outline on frame** under Bars > Frame Outline to draw True Outline artwork inside the frame edge.
<!-- msuf-menu-link: none -->

## 7.0.51 - 2026-11-28

### Fixes

- Fixed a thin gap between the health bar texture and the frame outline on rectangular unit frames and in party and raid previews on Retail and WoW Forever.

## 7.0.5 - 2026-11-28

### Highlights

- **3D portraits.** Open Unit Frames > Player > Portrait to try them. They're also available on other supported unit frames and party frames. On Retail and WoW Forever, affected portraits switch to 2D automatically during instanced combat. Player and pet portraits can stay in 3D.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"portrait","controlId":"menu2.uf_player.unit.portrait.portraitrender","settingKey":"player.portraitRender","prepareKind":"menuTab","prepareValue":"general","query":"3D portrait","label":"Player Portrait Render"} -->
- **Pixel-perfect alignment.** Frame outlines, attached auras, castbars, castbar icons, and class resource pips line up on the physical pixel grid. Options and Edit Mode previews follow the same placement rules.
<!-- msuf-menu-link: none -->
- **Cast timer.** Long casts show **>30** while more than 30 seconds remain on supported timer displays, then switch to the countdown.
<!-- msuf-menu-link: none -->
- **Combat timer.** Anchor it to the top-right corner of the chat window and choose plain text or square, round, curly, or angle brackets.
<!-- msuf-menu-link: none -->
- **Edit Mode pop-ups.** When editable elements overlap, click to choose which settings pop-up opens. Hover a choice to highlight its element.
<!-- msuf-menu-link: none -->

### Fixes and improvements

Most fixes address edge cases in specific layouts, combat transitions, or imported profiles.

- Fixed missing-health backgrounds at full opacity and cleaned up the first visible pixel along the frame outline. Class resource pips realign after UI scale changes.
- Fixed rare party layout and portrait issues when joining in combat, and party sorting when names arrive late in a dungeon.
- Fixed 3D portraits showing the previous target when Blizzard withholds the current target identity. That unit uses its own 2D portrait until the client can display a 3D model.
- Player castbars attached to the Utility cooldown row match its width and position. Boss castbars retain their saved positions.
- Aura previews follow in-game spacing and expiry. External defensive auras can use their own icon style and shape.
- On WoW Forever, improved health and power updates for dependent unit frames and added Riptide ranks to group spell indicators.
- The Bars page places its Party and Raid samples in the same position as the first live group frame and keeps visible groups in place.
- Fixed unreadable separators in the Edit Mode movement hint.
- Updated the Modern Dark preset.

## 7.0.5-beta5 - 2026-11-28

### Unit frames and auras

- Missing-health backgrounds now use the native bar fill on all supported clients. Flat party and raid backgrounds keep clean edges, and Retail health bars keep their first visible pixel beside the frame outline.
- Rectangular outlines and attached auras align to the physical pixel grid. Aura previews now follow the in-game spacing and keep the final countdown visible before fading expired icons.
- On Forever, dependent unit frames use direct health and power events when available and keep their fallback for other targets. Riptide ranks are recognized by the group spell indicator.

### Castbars and options

- Castbars and icons align with painted frame outlines. The Options and Edit Mode previews use the same placement rules, and Boss castbars retain their existing profile positioning.
- Spell names and timer text use the available space on the selected text line. Centered spell names retain their offset beside a side-aligned timer.
- Updated the Modern Dark preset and improved the layout of narrow Options windows.
- Added an on-demand stutter monitor. Use `/msuf stutter` to start or stop it and `/msuf stutter report` to view a copyable report.

## 7.0.5-beta4 - 2026-11-27

### Castbars

- Fixed a Beta 3 regression where centered spell names shifted when the cast timer was on either side. Centered spell names now keep their configured position. The timer still limits the available name width in Auto fit and Manual width modes.
- Player and Target castbars preserve these settings when you copy a profile or rebuild it from an export.

## 7.0.5-beta3 - 2026-11-27

### Unit frames and resources

- Fixed the missing-health background on Retail unit, party and raid frames. It now stays opaque at full opacity, including while health animates.
- Class resource pips now use physical pixel spacing and realign after UI scale changes. Combo points clear stale charged colors when resource data becomes restricted and restore the correct colors when it becomes readable.
- Fixed inline Target of Target positioning when using direct text layouts. The name anchor selector now updates those layouts too.
- Group frames use their configured NPC name colors, and long names leave room for visible health text.
- Fixed Blizzard Raid Manager visibility when opened from a shortcut or gamepad in automatic mode.
- The 3D portrait performance warning now appears whenever 3D is selected from the render dropdown.

### Castbars and combat timer

- Fixed player castbar placement and width when attached to the Utility cooldown row. Options and Edit Mode show the same anchor, and the castbar keeps the row's width when space is tight.
- Cast timers show **>30** while more than 30 seconds remain on supported timer displays.
- The combat timer can anchor to the top-right of the chat window. Its timer format can also display brackets.

### Auras and options

- Aura previews now fade expired icons and slide the remaining icons into place. Aura Style exposes the shared new-icon animation option, and custom auras can override it. Reduce menu motion affects the preview, while Aura Style controls animation in the game.
- Fixed custom aura icon dimensions in previews and kept the Resources color preview clear of aura icons.
- Fixed clipped tab labels at different menu zoom levels and fixed the Icon Skins preview so captions and icons stay within their section.
- The menu can inherit the global font and refreshes when that font changes.
- Reduce menu motion leaves in-game unit-frame and castbar fades under their own settings.


## 7.0.5-beta2 - 2026-11-25

### Highlights

- **Class-colored frame outlines.** In Bars > Frame Outline, turn on Class Color Outline to use each player character's class color. NPCs keep the outline color you picked. Set it once in Shared or override it for a unit, party or raid scope.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_outline","controlId":"menu2.opt.bars.global.outline.class.color","settingKey":"","prepareKind":"","prepareValue":"","query":"class color outline","label":"Class Color Outline"} -->

### Frames and portraits

- Joining a group while already in combat could block the health bar layout and leave a party portrait missing. The frame now retries protected layout when it becomes writable.
- Party members whose names arrive late when entering a dungeon appear in the roster and move into the configured sort order when their names are ready.
- The animated party preview now shows the spell icon while a sample cast is active and restores the 3D portrait afterwards.

### Colors and appearance

- Open the outline settings from the gear beside a border control or color shortcut. The overview also lets you adjust the shared group-border and focus-highlight colors and set thickness for the selected group scope.
- External Defensives have their own aura icon style and shape. Each setting inherits the Buffs appearance until you override it.
- The player castbar can show the collected item's icon for recognized pickups. Icon spacing is consistent on either side of the bar and in its preview.

### Options and compatibility

- The Nameplates font preview shows the selected color. Reset restores the inherited color, and searching for character name parts opens Shared.
- On WoW Forever, hand settings in Swing Timer reflect the module's enabled state. Characters whose realm is temporarily unavailable can recover an existing profile and its specialization assignments.
- The Misc tooltip shortcut opens the Suite's unit-frame tooltip settings when available. Core provides its own tooltip controls when used on its own.
- Added the Midnight 12.1.7 interface alongside 12.1.5.

## 7.0.5-beta1 - 2026-11-24

### Highlights

- **3D portraits for unit frames.** In Unit Frames > Player > Portrait, enable the portrait and set Render to 3D portrait. You can also choose 3D for other supported unit frames.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"portrait","controlId":"menu2.uf_player.unit.portrait.portraitrender","settingKey":"player.portraitRender","prepareKind":"menuTab","prepareValue":"general","query":"3D portrait","label":"Player Portrait Render"} -->
- **3D portraits for party frames.** In Party > Portrait, enable the portrait and set Render to 3D portrait.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"portrait","controlId":"menu2.gf_layout.group.portrait.portraitrender","settingKey":"gf_party.portraitRender","prepareKind":"menuTab","prepareValue":"general","query":"3D portrait","label":"Party Portrait Render"} -->

### Portrait options

- Adjust zoom, framing and 3D rotation in the preview. Portrait backgrounds support custom, class and reaction colors.
- On Retail and WoW Forever, portraits that need to fall back switch to 2D during instanced combat. The player and pet keep their 3D models, and Party has a Keep 3D in instanced combat option.

## 7.0.4 - 2026-11-20

### Highlights

- **Aura Lanes and Bars.** Icons or bars per buff and debuff lane. Retail and WoW Forever.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"auras","controlId":"menu2.uf_player.auras.unit-workspace.lane.buff.layout.show-as-bars","settingKey":"","prepareKind":"unitAuraWorkspace","prepareValue":"buff_bars","query":"show as bars","label":"Player Buffs: Show as Bars"} -->
- **Player castbar Force Off.** Hide Blizzard's castbar for Quartz or similar addons.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"castbar","controlId":"menu2.uf_player.unit.castbar.provider","settingKey":"general.castbarPlayerBackend","prepareKind":"unitCastbarTab","prepareValue":"general","query":"castbar provider","label":"Castbar provider"} -->
- **Party frames in raids.** Keep your own subgroup visible.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"layout_advanced","controlId":"menu2.gf_layout.group.field.showpartyinraid","settingKey":"gf_party.showPartyInRaid","prepareKind":"groupScope","prepareValue":"party","query":"Show Party Frames in Raid","label":"Show Party Frames in Raid"} -->
- **Outline Settings gear.** Edit individual borders or use All outlines. Supports compatible Suite borders.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_outline","controlId":"menu2.opt.bars.global.outline.thickness","settingKey":"","prepareKind":"","prepareValue":"","query":"bar outline thickness","label":"Frame Outline gear"} -->

### Aura Bar Layout options

- **Growth and fill.** Four growth directions. Independent fill direction.
- **Combined bars.** Buffs first, debuffs next. Shared Buff anchor and growth. Separate filters, sorting and limits.
- **Appearance.** Textures, icon position and size, spacing, colors and outlines.

### Fixes and improvements

- **See New Features.** Unread notes are highlighted in the toolbar. Clicking the button takes you to the top of the latest notes, with links to highlighted settings.
- **Player channels.** Penance and other casts that transition to channels keep their recipient names and spell ranks where ranks are supported.
- **WoW Forever range fading.** Hostile targets recover when the initial range check has no result. Warlocks use the highest known Shadow Bolt rank, with Drain Life as a fallback.
- **Combined aura bars.** Dragging joined buff and debuff bars in Edit Mode keeps the preview under the cursor until you release it.
- **Party and raid class colors.** Health bars recover their class color after resurrection in instances, including when a frame reaches full health before combat ends.
- **Profiles.** Inactive profiles stay compact, and restore points share identical settings to use less memory. Existing profiles retain supported aura-bar appearance options.
- **Options.** Settings search uses less memory. Options and Edit Mode previews reflect the selected aura-bar layout and appearance. Choice popups and themed color fields render correctly.
- **Textures.** The Blizzard-style unit frame texture is included in MSUF Core.

## 7.0.4-beta5 - 2026-11-20

**7.0.4 Beta 5**

### Highlights

- **Player castbar Force Off.** Open Unit Frames > Player > Castbar and select Force Off under Castbar Provider to hide the standard Blizzard player castbar, even when the MSUF Player frame is disabled. The section header turns red and shows FORCE OFF. Use this option if Quartz or another addon supplies your player castbar.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"castbar","controlId":"menu2.uf_player.unit.castbar.provider","settingKey":"general.castbarPlayerBackend","prepareKind":"unitCastbarTab","prepareValue":"general","query":"castbar provider","label":"Castbar provider"} -->

## 7.0.4-beta4 - 2026-11-20

**7.0.4 Beta 4**

### Fixes

- **Settings search.** The search index uses less memory across all languages, including Russian. Search results and setting links retain their existing behavior.
- **Player castbar.** Fixed missing recipient names for Penance and other casts that transition to channels. Channel spells keep the correct rank where ranks are supported.
- **Target range fade.** On WoW Forever, hostile targets recover when the first range check has no result. Warlocks use the highest known rank of Shadow Bolt, with Drain Life as a fallback.
- **Edit Mode.** Fixed labels and an error in some addon-provided choice popups.
- **Suite settings.** Reset page can confirm the specific HUD feature being reset with a compatible Suite version.

## 7.0.4-beta3 - 2026-11-20

**7.0.4 Beta 3**

### Fixes

- **Player castbar.** Fixed missing recipient names for Penance and other casts that transition to channels. On clients that show spell ranks, channel spells keep the correct rank.
- **Target range fade.** On WoW Forever, hostile targets recover when the first range check has no result. Warlocks use the highest known rank of Shadow Bolt for the target check, with Drain Life as a fallback.
- **Edit Mode.** Fixed the labels and an error when opening some addon-provided choice popups.
- **Suite settings.** The Reset page button can now show and confirm the specific HUD feature being reset when supported by the installed Suite version.

## 7.0.4-beta2 - 2026-11-20

**7.0.4 Beta 2**

### Highlights

- **Aura bar growth.** Choose whether new bars appear above, below, to the left, or to the right. The duration fill direction is independent.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"auras","controlId":"menu2.uf_player.auras.unit-workspace.lane.buff.bars.bar-growth","settingKey":"","prepareKind":"unitAuraWorkspace","prepareValue":"buff_bars","query":"growth direction","label":"Growth Direction"} -->
- **Combined buff and debuff bars.** Optionally show buffs first and debuffs next in one list. Enable bars for both aura types. The combined list uses the buff anchor and growth direction while each type keeps its own filters, sorting and limits.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"auras","controlId":"menu2.uf_player.auras.unit-workspace.lane.buff.bars.combine-debuff-bars","settingKey":"","prepareKind":"unitAuraWorkspace","prepareValue":"buff_bars","query":"combine buff and debuff bars","label":"Combine Buff and Debuff Bars"} -->
- **Aura bar fill colors.** Use the global timer color, pick a custom fill color, or choose normal or dark colors based on aura type.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"auras","controlId":"menu2.uf_player.auras.unit-workspace.lane.buff.bars.fill-color-mode","settingKey":"","prepareKind":"unitAuraWorkspace","prepareValue":"buff_bars","query":"fill color mode","label":"Fill Color Mode"} -->
- **Aura bar outlines.** Set the outline style and thickness and choose a default, custom or aura-type outline color.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"auras","controlId":"menu2.uf_player.auras.unit-workspace.lane.buff.bars.outline-color-mode","settingKey":"","prepareKind":"unitAuraWorkspace","prepareValue":"buff_bars","query":"outline color mode","label":"Outline Color Mode"} -->

### Aura bar details

- The new bar controls are available on Retail and WoW Forever. Open Auras, choose Buffs or Debuffs, and select Bars.
- Aura-type colors use your configured dispel colors when available. Other auras use green for buffs and red for debuffs.
- Combined bars are off by default. Group layouts keep their lanes separate when their visibility rules require it.
- The Bars workspace also exposes icon, spacing and opacity options for the bar presentation.

### Fixes and polish

- Options and Edit Mode previews show the configured aura-bar layout and appearance, including combined lanes.
- Aura-bar appearance settings are preserved when normalizing older unit-frame and group-frame profiles.
- Options labels retain their inherited font style when resized. The color picker draws its themed input fields again.

## 7.0.4-beta1 - 2026-11-19

### Highlights

- **Party frames in raids.** Keep your own subgroup visible alongside the raid frames, including small raids. The option is off by default.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"layout_advanced","controlId":"menu2.gf_layout.group.field.showpartyinraid","settingKey":"gf_party.showPartyInRaid","prepareKind":"groupScope","prepareValue":"party","query":"Show Party Frames in Raid","label":"Show Party Frames in Raid"} -->
- **Aura layouts on Retail.** Choose icons or bars for buff and debuff lanes. Icon layouts can show a duration timer over the icon.
<!-- msuf-menu-link: none -->
- **Blizzard frame texture.** The Blizzard-style unit-frame texture now ships with MSUF Core.
<!-- msuf-menu-link: none -->
- **Profiles and restore points.** Keep inactive profiles compact and share matching settings between restore points to reduce memory use.
<!-- msuf-menu-link: none -->

### Fixes

- Changelog links open their settings without waiting for section badges to update.
- Profile operations can read settings from compact profiles.

## 7.0.3 - 2026-11-18

### Highlights

- **PvP countdown.** See your remaining PvP flag time next to the Player PvP icon on WoW Forever.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"status_icons","controlId":"menu2.uf_player.unit.status.pvp.countdown","settingKey":"player.pvpIndicatorCountdownEnabled","prepareKind":"unitStatus","prepareValue":"statusPvp","query":"show pvp countdown","label":"Show PvP countdown"} -->
- **Weakened Soul.** Track it on WoW Forever under Party/Raid Frames > Auras > Spell Indicators > Choose spell. Similar debuffs and duplicate icons can appear.
<!-- msuf-menu-link: none -->
- **Player cast recipient.** Show who receives your cast, including mouseover casts.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"castbar","controlId":"menu2.uf_player.unit.castbar.show_target_name","settingKey":"general.castbarPlayerShowTargetName","prepareKind":"menuTab","prepareValue":"spell","query":"target name","label":"Enable"} -->
- **Castbar fades.** Make castbars fade in and out.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_behavior","controlId":"menu2.opt.castbar.global.behavior.castbar.fade.enabled","settingKey":"general.castbarFadeEnabled","prepareKind":"","prepareValue":"","query":"fade castbars in and out","label":"Fade castbars in and out"} -->
- **Frame fades.** Fade in unit frames as they appear.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"transparency","controlId":"menu2.uf_target.unit.transparency.fade_in_on_show","settingKey":"target.fadeInOnShow","prepareKind":"unitAlphaTab","prepareValue":"combat","query":"fade in when shown","label":"Fade in when shown"} -->
- **Short numbers for Power Text.** Choose full or abbreviated resource values.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"text","controlId":"menu2.uf_player.unit.text.power.full_value_short","settingKey":"player.powerFullValueShort","prepareKind":"menuTab","prepareValue":"power","query":"power text short numbers","label":"Short numbers"} -->

### General

- Start Setup with your current profile, a preset, or an import.
- Settings search handles common questions and typos.
- Show spell ranks on Forever, Classic Era and TBC Anniversary.
- Set the Player castbar latency color and opacity.
- Give Party and Raid frames their own appearance fade.
- Hide the resource bar and text when its resource is unavailable.
- Edit health text gradient stops from the Fonts shortcut.
- Copy To Settings makes room for translated labels.

### Fixes

- Fixed blank preview portraits and stale Target and Focus portraits.
- Party frames update when you accept an invite during outdoor combat.
- Party, Raid and Priority frames keep their positions during instance combat.
- Reused group frames refresh their text and clear the old absorb value.
- Group health bars recover their class color after resurrection.
- Fixed Blizzard player castbar handoff and late channel-stop events.
- Fixed the AFK timer and corrected Penance tick markers on WoW Forever.
- Includes the 7.021 fix for Castbars settings and Timer Bar tabs on Classic.

## 7.0.3-beta3 - 2026-11-18

**7.0.3 Beta 3**

### Features and fixes

- **Outdoor invitations.** Joining a party in open-world combat now shows the new party members immediately. An existing outdoor raid can also show new members. Invitations update normally outside combat, including when the group leader is already inside a dungeon.
<!-- msuf-menu-link: none -->
- **Dungeon and raid combat.** When combat starts inside an instance, Party, Raid and Priority frames keep their positions through joins, departures and role changes. The layout catches up when combat ends. Health and resource values continue to update.
<!-- msuf-menu-link: none -->
- **Party and raid texts.** Reused group frames show the new member's configured health and resource text without a reload. Role changes restore the appropriate resource display, and a previous member's absorb value is cleared.
<!-- msuf-menu-link: none -->
- **Group frame sizes.** A button reused for the first outdoor party invitation uses the current profile's size and click area, including after a preview.
<!-- msuf-menu-link: none -->
- **Resurrection colors.** In the open world outside combat, a health bar with a temporary friendly color retries its class color on the next health update. Ordinary health updates use the existing class data.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_group_frames","controlId":"menu2.opt.colors.advanced.group.frame.health.mode","settingKey":"gf_party.gfBarMode","prepareKind":"colorsPainterCategory","prepareValue":"group","query":"health color scheme","label":"Bar Color Mode"} -->
- **Menu search.** Searching across opened settings pages now uses less memory. The index releases its temporary lookups after the build and stores each word list at its actual size.
<!-- msuf-menu-link: none -->
- **Player castbar.** Turning off the MSUF Player frame restores Blizzard's player castbar. Turning the frame back on restores your saved castbar choice. Profile switches and changes queued during combat follow the same setting.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"castbar","controlId":"menu2.uf_player.unit.castbar.provider","settingKey":"general.castbarPlayerBackend","prepareKind":"menuTab","prepareValue":"general","query":"castbar provider","label":"Castbar provider"} -->

## 7.0.3-beta2 - 2026-11-17

**7.0.3 Beta 2**

### Features and fixes

- **Standalone Quick Setup.** Quick Setup without MSUF Suite lets you continue with your existing Player and Party positions. Moving frames and opening size popups remain optional in this quick flow.
<!-- msuf-menu-link: none -->
- **Quick frame scaling.** The standalone Size and position step offers frame scale buttons in 5-percent steps from 25 to 200 percent, plus a button to restore the scale from before your changes.
<!-- msuf-menu-link: none -->
- **Dashboard frame-scale shortcut.** Without Suite, the Dashboard keeps the Frames scale badge visible at narrow widths. Clicking it opens the frame-scale control.
<!-- msuf-menu-link: none -->
- **Class colors after resurrection.** Party and Raid class health colors can recover after delayed identity or class data, including after the short resurrection window and at full health after leaving combat.
<!-- msuf-menu-link: none -->
- **Roster replacement recovery.** Resurrection color recovery checks the current group member after roster changes and retries unresolved class paints on later health updates.
<!-- msuf-menu-link: none -->
- **Quick Setup translations.** New quick-placement and scale-reset labels are included in all twelve locale packs.
<!-- msuf-menu-link: none -->

## 7.0.3-beta1 - 2026-11-17

**7.0.3 Beta 1**

New features and fixes since 7.021. Includes the previous 7.0.2 anniversary features and Classic menu hotfix. Supported clients: WoW Midnight, WoW Forever, Classic Era, The Burning Crusade Anniversary and Mists of Pandaria Classic.

### Highlights

- **Player spell ranks.** Optionally append the spell rank to the Player castbar on WoW Forever, Classic Era and TBC Anniversary. Live bars and previews use the same setting.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"castbar","controlId":"menu2.uf_player.unit.castbar.show_spell_rank","settingKey":"general.castbarPlayerShowSpellRank","prepareKind":"menuTab","prepareValue":"spell","query":"show spell rank","label":"Show spell rank"} -->
- **Player cast recipient.** Show the recipient of your own cast with independent text placement, size, alignment and color. The name follows the matching spellcast-sent event, including mouseover casts, instead of guessing from your current target.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"castbar","controlId":"menu2.uf_player.unit.castbar.show_target_name","settingKey":"general.castbarPlayerShowTargetName","prepareKind":"menuTab","prepareValue":"spell","query":"target name","label":"Enable"} -->
- **Castbar fade in and out.** Add a smooth spring fade to castbars. A new cast can reverse an outgoing fade, and completed casts keep their final state while fading. The matching previews use the same animation.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_behavior","controlId":"menu2.opt.castbar.global.behavior.castbar.fade.enabled","settingKey":"general.castbarFadeEnabled","prepareKind":"","prepareValue":"","query":"fade castbars in and out","label":"Fade castbars in and out"} -->
- **Latency zone color.** Choose the Player castbar latency indicator's color and opacity from Colors or the castbar color shortcut. The live bar, global preview and unit preview show the same RGBA values.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_castbar","controlId":"menu2.opt.colors.advanced.general.castbar.latency","settingKey":"general.castbarLatencyColor","prepareKind":"colorsPainterCategory","prepareValue":"cast","query":"latency zone color","label":"Latency zone color"} -->
- **Unit frame appearance fade.** Enable Fade in when shown independently for supported unit frames. The animation preserves configured bar, text, portrait and prediction opacity and works with range and combat fades.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"transparency","controlId":"menu2.uf_target.unit.transparency.fade_in_on_show","settingKey":"target.fadeInOnShow","prepareKind":"unitAlphaTab","prepareValue":"combat","query":"fade in when shown","label":"Fade in when shown"} -->
- **Party and Raid appearance fade.** Group layouts get their own Fade in when shown setting. Supported additional group frames and their previews inherit the same appearance behavior.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"transparency","controlId":"menu2.gf_layout.group.field.fadeinonshow","settingKey":"","prepareKind":"groupTransparencyTab","prepareValue":"combat","query":"fade in when shown","label":"Fade in when shown"} -->
- **Hide missing resources.** Optionally hide a unit's resource bar, background, outline, loss effect and resource text when that resource is absent. A resource at zero remains visible when its maximum is valid, and the display returns when the resource becomes available.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"power_bar","controlId":"menu2.uf_target.unit.power.powerhidemissingresource","settingKey":"target.powerHideMissingResource","prepareKind":"","prepareValue":"","query":"hide when resource is missing","label":"Hide when resource is missing"} -->
- **Forever PvP countdown.** Show the native remaining PvP flag time beside the Player PvP icon, with an independent toggle. Free-for-all PvP hides the countdown. Edit Mode and status test mode include a countdown sample.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"status_icons","controlId":"menu2.uf_player.unit.status.pvp.countdown","settingKey":"player.pvpIndicatorCountdownEnabled","prepareKind":"unitStatus","prepareValue":"statusPvp","query":"show pvp countdown","label":"Show PvP countdown"} -->
- **Health text gradient shortcut.** Edit Low, Mid and High health color stops directly from Fonts and the HP text quick settings. The shortcut follows the current font scope and inherited health color mode.
<!-- msuf-menu-link: {"pageKey":"opt_fonts","sectionId":"fonts_name_power_colors","controlId":"menu2.opt.fonts.global.colors.health.gradient.stops","settingKey":"","prepareKind":"","prepareValue":"","query":"health gradient stops","label":"Health gradient stops"} -->
- **Forever Weakened Soul indicator.** Add an opt-in Weakened Soul entry to Party and Raid Spell Icons, including Only mine. It uses the native property-based filter available on Forever; other short, nondispellable player debuffs can also match.
<!-- msuf-menu-link: {"pageKey":"gf_auras","sectionId":"si","controlId":"menu2.gf_auras.group.spell.enabled","settingKey":"","prepareKind":"","prepareValue":"","query":"show spell indicators","label":"Show spell indicators"} -->
- **Copyable Taint Report.** Use /msuf taint outside combat to open an optional blocked-action recorder. Start and stop capture yourself, then copy a report with client and addon versions, the protected action, the addon reported by WoW, combat state and a stack. It retains up to 20 entries and groups consecutive repeats.
<!-- msuf-menu-link: none -->
### Bug Fixes - Profiles

- **Complete new defaults before export.** Full-profile exports complete the new appearance, spell rank, cast recipient and castbar fade defaults before capture. Current-revision profiles keep identical settings through export, import and reload, including explicit disabled settings and zero offsets.
<!-- msuf-menu-link: {"pageKey":"profiles","sectionId":"profiles_io","controlId":"menu2.profiles.advanced.export.generate","settingKey":"","prepareKind":"","prepareValue":"","query":"export","label":"Export"} -->
### Bug Fixes - Frames and status

- **Portrait refresh on show.** Target and Focus portraits refresh when a frame is shown, including unit changes with restricted GUIDs. The previous unit's portrait and classification are no longer reused.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"portrait","controlId":"menu2.uf_target.unit.portrait.enabled","settingKey":"","prepareKind":"","prepareValue":"","query":"portrait","label":"Portrait"} -->
- **AFK timer event order.** The AFK duration starts correctly even when the status painter receives the event before the timer's start-stamp listener.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"status_icons","controlId":"menu2.uf_player.unit.status.indicator.statusafktimer","settingKey":"","prepareKind":"unitStatusIndicator","prepareValue":"statusAFKTimer","query":"afk timer","label":"AFK Timer"} -->
- **Class colors after resurrection.** Party and Raid health bars recover their class color after an out-of-combat resurrection when unit identity information arrives late. Short retries follow the current roster identity and do not reuse another member's class.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_group_frames","controlId":"menu2.opt.colors.advanced.group.frame.health.mode","settingKey":"gf_party.gfBarMode","prepareKind":"colorsPainterCategory","prepareValue":"group","query":"health color scheme","label":"Bar Color Mode"} -->
- **Embedded resource layout.** When Hide when resource is missing is active, health bars and rounded borders reclaim the embedded resource area. The original layout returns when the resource is available again.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"power_bar","controlId":"menu2.uf_target.unit.power.powerhidemissingresource","settingKey":"target.powerHideMissingResource","prepareKind":"","prepareValue":"","query":"hide when resource is missing","label":"Hide when resource is missing"} -->
- **Restricted group range values.** Group range updates keep restricted boolean values in the native alpha path while appearance fades run. Restricted range values are excluded from Lua comparisons and comparison caches.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"transparency","controlId":"menu2.gf_layout.group.field.fadeinonshow","settingKey":"","prepareKind":"groupTransparencyTab","prepareValue":"combat","query":"fade in when shown","label":"Fade in when shown"} -->
### Bug Fixes - Castbars and previews

- **Forever Penance markers.** Penance ranks 1 through 4 use the correct halfway channel marker for the two later bolts after the initial hit.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_behavior","controlId":"menu2.opt.castbar.global.behavior.castbar.show.channel.ticks","settingKey":"general.castbarShowChannelTicks","prepareKind":"","prepareValue":"","query":"channel ticks","label":"Spell-specific channel tick markers"} -->
- **Cast and fade transitions.** Castbar fades handle casts, channels, Empower spells, interrupts and incoming replacement casts without leaving an outdated bar over the active cast. Live and preview bars retain the completed value during fade-out.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_behavior","controlId":"menu2.opt.castbar.global.behavior.castbar.fade.enabled","settingKey":"general.castbarFadeEnabled","prepareKind":"","prepareValue":"","query":"fade castbars in and out","label":"Fade castbars in and out"} -->
- **Class resource preview shortcuts.** Clicking an inactive Class Resources preview layer opens the exact setting needed to enable it, including class bars and text, detached resources, Player HP and alternative mana.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_display","controlId":"menu2.classpower.advanced.layout.enabled","settingKey":"bars.showClassPower","prepareKind":"classPowerWorkspace","prepareValue":"class","query":"show class power","label":"Class Resource"} -->
### Bug Fixes - Menus and integrations

- **Opening Options from macros.** Cold /msuf action-bar macros load Options and build the menu on subsequent frames to avoid script-ran-too-long errors inside the action-button click. Core diagnostic commands remain available without opening Options.
<!-- msuf-menu-link: none -->
- **External Edit Mode choices.** Compatible integrations can provide choice dropdowns in their Edit Mode popup. Long lists scroll, and stale selections are rejected when the owning integration no longer offers them.
<!-- msuf-menu-link: none -->
- **External choice history.** Undo, Redo and Discard restore the integration-owned state of external Edit Mode choice controls.
<!-- msuf-menu-link: none -->
### Performance

- **Less repeated boolean work.** Castbar state updates and group event routing reuse their existing boolean results. This reduces redundant Lua work while preserving event membership, native call counts and allocation budgets.
<!-- msuf-menu-link: none -->
### Settings, accessibility and compatibility

- **Reduced motion.** Reduce menu motion also suppresses the new castbar and unit appearance animations. Turning it off restores enabled effects without changing their saved options.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.reduce.motion","settingKey":"general.reduceMotion","prepareKind":"","prepareValue":"","query":"reduce menu motion","label":"Reduce menu motion"} -->
- **Copy, reset and profile transfer.** The new frame appearance and missing-resource settings participate in their owning copy and reset scopes. Latency RGBA fields belong to the castbar color profile category.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"power_bar","controlId":"menu2.uf_target.unit.power.powerhidemissingresource","settingKey":"target.powerHideMissingResource","prepareKind":"","prepareValue":"","query":"hide when resource is missing","label":"Hide when resource is missing"} -->
- **Search and translations.** The new settings are included in the Classic and Mainline search indexes. Added labels are present in all 12 locale packs, and supported settings retain their client-specific visibility.
<!-- msuf-menu-link: {"pageKey":"opt_fonts","sectionId":"fonts_name_power_colors","controlId":"menu2.opt.fonts.global.colors.health.gradient.stops","settingKey":"","prepareKind":"","prepareValue":"","query":"health gradient stops","label":"Health gradient stops"} -->
- **Version reminders after 7.021.** The update reminder places the historical 7.021 Classic hotfix before 7.0.3 prereleases. The new Beta no longer recommends updating back to that older hotfix, while validating the original version-message formats.
<!-- msuf-menu-link: none -->

## 7.021 - 2026-11-15

**Classic Menu Hotfix**

Available for Classic Era, The Burning Crusade Classic Anniversary, and Mists of Pandaria Classic.

### Fixes

- Fixed a Lua error that could prevent the Castbars settings from opening. Timer bar tabs now open and can be selected on all three Classic clients.

## 7.0.2 - 2026-11-15

**One Year Anniversary Edition**

The stable 7.0 release for WoW Midnight, WoW Forever, Classic Era, The Burning Crusade Anniversary, and Mists of Pandaria Classic. Upgrades from 6.5x carry over profiles and character assignments and create a recovery backup.

### Highlights

- **Pet HoTs.** Enable Show HoTs on your own pet frame to see supported healing-over-time effects and their remaining duration. Only mine limits the display to your casts.
<!-- msuf-menu-link: {"pageKey":"uf_pet","sectionId":"pet_frames","controlId":"menu2.uf_pet.unit.pet_frames.hots","settingKey":"pet.petHoTsEnabled","prepareKind":"","prepareValue":"","query":"show hots","label":"Show HoTs for your pet"} -->
- **Party pet HoTs.** Enable Pet frames under Party/Raid Frames > Layout, then turn on Show HoTs. Icons stay inside the pet frame and leave room for the name.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"group_pets","controlId":"menu2.gf_layout.group.field.petshotsenabled","settingKey":"gf_party.petsHoTsEnabled","prepareKind":"groupScope","prepareValue":"party","query":"show hots","label":"Show HoTs for party pets"} -->
- **Raid pet HoTs.** The Raid layout has its own Show HoTs and Only mine settings.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"group_pets","controlId":"menu2.gf_layout.group.field.petshotsenabled","settingKey":"gf_raid.petsHoTsEnabled","prepareKind":"groupScope","prepareValue":"raid","query":"show hots","label":"Show HoTs for raid pets"} -->
- **Icon Skins.** Choose a shared skin with live previews, adjust opacity and gloss, and set overrides for individual aura and icon types.
<!-- msuf-menu-link: {"pageKey":"icon_skins","sectionId":"icon_skins_default","controlId":"menu2.icon_skins.icon_skins.default-skin.skin","settingKey":"auras3.shared.iconSkinDefault.styleSkin","prepareKind":"","prepareValue":"","query":"skin","label":"Default Icon Skin"} -->
- **Health Gloss.** Add an adjustable highlight to filled health bars. Bars > Textures & Gradient shows the effect in the live preview.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_textures","controlId":"menu2.opt.bars.global.gloss.health.enabled","settingKey":"","prepareKind":"","prepareValue":"","query":"health gloss","label":"Health gloss"} -->
- **Power Gloss.** Enable and tune the power-bar highlight independently, with a preview of your current resource.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_textures","controlId":"menu2.opt.bars.global.gloss.power.enabled","settingKey":"","prepareKind":"","prepareValue":"","query":"power gloss","label":"Power gloss"} -->
- **Timer Bars.** The Castbar menu adds separate Breath, Fatigue, Feign Death, Battle Start and Group Countdown tabs with their own placement, textures and text.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"timer_bars","controlId":"menu2.opt.castbar.global.timers.breath.enabled","settingKey":"general.castbarTimers.breath.enabled","prepareKind":"menuTab","prepareValue":"breath","query":"breath timer bar","label":"Open Timer Bars"} -->
- **Profile restore points.** Save a named copy of your settings, inspect changed values and restore individual settings or an earlier profile state.
<!-- msuf-menu-link: {"pageKey":"profiles","sectionId":"workbench_versions","controlId":"menu2.profile.tools.profiles.version.save","settingKey":"","prepareKind":"","prepareValue":"","query":"save restore point","label":"Save restore point"} -->
- **Profile import review.** Review changes before applying them. Full exports carry supported aura settings across clients, and older Retail profiles can identify their source so their aura rules survive a round trip.
<!-- msuf-menu-link: {"pageKey":"profiles","sectionId":"profiles_io","controlId":"menu2.profiles.advanced.import.review","settingKey":"","prepareKind":"","prepareValue":"","query":"review changes","label":"Review changes"} -->
- **Display layouts.** Record frame positions and relative UI scale in a profile variant. Match layouts to screen width and aspect ratio.
<!-- msuf-menu-link: {"pageKey":"profiles","sectionId":"workbench_display","controlId":"menu2.profile.tools.profiles.display.record","settingKey":"","prepareKind":"","prepareValue":"","query":"record a layout for this display","label":"Record a layout for this display"} -->
- **Color vision palettes.** Preview deuteranopia, protanopia and tritanopia presets before applying changes.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"workbench_accessibility","controlId":"menu2.profile.tools.profiles.accessibility.preview","settingKey":"","prepareKind":"colorsPainterCategory","prepareValue":"accessibility","query":"open live color preview","label":"Open live color preview"} -->
- **Menu sounds.** Mute window and navigation sounds in the Misc settings.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.mute.menu.sounds","settingKey":"general.muteMenuSounds","prepareKind":"","prepareValue":"","query":"mute msuf menu sounds","label":"Mute MSUF menu sounds"} -->
- **Edit Mode.** Move frames individually and step through position and size changes with Undo and Redo. Typed coordinates and dragging have separate undo steps.
<!-- msuf-menu-link: none -->

### Changes

- **Raider.IO on unit tooltips.** When the tooltip GUID is restricted, Raider.IO can resolve the unit through MSUF while respecting its own tooltip, modifier key, and combat settings.
- **Aura effect previews for groups.** Configured icon glows, dispel highlights, icon styles, placement, and layers use the corresponding live rules or preview variants of the same renderer.
- **Auras switch in the basic toolbar.** Re-enable aura previews and movers from the basic Edit Mode toolbar.
- **Blizzard Micro Menu and Bags Bar.** Changes to orientation, order, or spacing are staged for the relevant layout and applied when confirmed out of combat. The reload dialog can offer pending changes again.
- **Upgrade from 6.5x.** 7.0 migrates full profiles with character and specialization assignments and creates an account backup.
- **Blizzard layouts in profile transfer.** Full imports and exports can include Blizzard Edit Mode layouts. The external profile API honors the same option.
- **Profile recovery history.** Keep rejected profiles and profiles saved by newer builds in a separate recovery history.
- **Aura color previews.** The color picker previews color changes as you drag and updates the native container when you commit.
- **Forever Buff Coverage icons.** Buff reminders use fixed icons.
- **Separate Druid form settings.** Choose resource bar and text visibility independently for Caster, Cat, Bear, and Moonkin Form where the form has a class resource.
- **Larger Forever Swing Timers.** Each weapon slot supports widths from 4 to 1,200 and heights from 4 to 400.
- **Forever profile variants.** Profiles can switch variants automatically when you change between Gamepad UI and mouse and keyboard mode.
- **Interrupt Ready in Suite.** Compatible Suite nameplates use the same castbar texture and color settings as MSUF castbars. They can also use the shared aggro-border setting.
- **Responsive menu layout.** Settings pages rearrange when the window is resized, docked, or scaled.
- **Search before opening a page.** Find dropdown values, help, and keywords before visiting a settings page.
- **Translations.** Expanded translations for menu copy, search breadcrumbs, prompts, and status indicator test mode.
- **Aura preset and layer previews.** Updated aura preset names and previews, and made preview layer controls easier to see.
- **Shared rendering and controls.** Unit and group frames share text rules. Auras, castbars, class resources, and Edit Mode share rendering or input rules with their previews. Menu controls share apply, copy, reset, history, and search behavior.
- **Addon integration APIs.** Compatible addons can use documented interfaces for skins, castbar interrupts, UI settings, and Edit Mode elements.
- **Release validation.** All five clients are checked for startup, saved profile formats, settings, search routes, and preview lifecycles.

### Bug Fixes - Profiles, recovery, and upgrading from 6.5x

- **Forever profile assignments on upgrade.** Characters with surnames retain their existing 6.5x character and specialization assignments and automatic switching on first login.
- **Positions and UI scale.** When an upgraded layout loads for the first time, MSUF waits for the effective UI scale and active variant to apply. It then records a fresh screen-height reference while preserving saved anchors and offsets.
- **Explicit mana regeneration choices survive migration.** Forever profiles keep existing Off settings even when older migration markers are missing.
- **Full imports preserve inherited unit frame settings.** Settings without overrides continue to inherit from the shared scope. Explicit values such as **false** and **0** survive import and reload.
- **Blizzard layouts in partial imports.** A selective import preserves your active Blizzard Edit Mode layout unless you select the imported layout changes.
- **Blizzard Edit Mode before reload.** The automatic import step applies only layout settings included with that import. If the save fails, pending changes remain available to retry. The confirmation dialog verifies that the expected Blizzard layout is still active.
- **Reload after an import or profile switch.** The confirmation button reloads the UI directly from the click. Temporary loading or dialog states no longer swallow the click.
- **First 7.0 login.** **Open Profiles** loads Options when needed, opens the Profiles page, and keeps the active selection. If the page fails to open, the reminder remains available.
- **Import review follows the profile and selected options.** Run the review again if the active profile was replaced or the import options changed. Same-name variants with different context or specialization conditions stop the import before saving.
- **Cancelled or invalid imports.** MSUF decodes and validates the import string before saving. Existing profiles and assignments are preserved when it rejects an invalid or truncated string.
- **Restore points follow their profiles.** Renaming a profile moves its restore points with it. Deleting a profile removes them, so a new profile with the same name starts with its own history.
- **Profile sync and recovery.** Synchronization uses the active profile identity and keeps rejected storage data isolated to protect it during sync.
- **Storage validation.** Saved masks and affected tables are validated before restoration. If the recovery budget cannot hold a copy, MSUF keeps the original profile and uses a separate working copy for that session.
- **Safe fallback when saving.** An empty or damaged account backup prevents compaction. MSUF saves the profile in full if it cannot verify exact reconstruction. Valid V1 and V2 saves remain readable.

### Bug Fixes - Party, Raid, and Unit Frames

- **Follower Dungeon entry on Retail.** Party frame setup can finish when the visual module's threat-event table is unavailable, so names and bars can appear on entry.
- **Open-world roster updates in combat on Retail and Forever.** Party and Raid frames update when the roster changes outside instances, including the first party invite while solo. Names and bars appear when members join, and frames refresh names and status when a slot changes owners. Party slots rebuild when you leave and rejoin a group during combat. Protected layout changes apply after combat.
- **Role overlays on reassigned raid slots.** A group frame updates its role-based display when a new member takes the slot in combat. For example, an incoming healer gets the correct resource display. Restricted role and group information is handled safely.
- **Status refresh when a unit changes.** Text, colors, and status indicators update for the current unit. Group text formatting caches clear on configuration and profile changes and at combat end.
- **Party and Raid aggro at combat end.** Aggro borders and corner indicators clear even when threat data still reports the previous combat state.
- **Complete frame setup after a reload in combat.** MSUF finishes pending setup once protected changes are available again. This includes hiding replaced Blizzard frames and setting up highlights, interrupt indicators, and external anchors.
- **Frame and anchor retries.** Failed frame, position, size, and width updates stay queued. Late anchors apply when available. Text, prediction, and frame reassignment continue when another update fails.
- **Arena preparation.** When preparation ends, MSUF clears cached name and health values, including the health percentage, so the frame displays live values.
- **Portraits on Forever.** Automatic elite dragons follow the current target and clear for players or when player classification is restricted. NPCs with readable classifications can still show their configured decoration.

### Bug Fixes - Auras and indicators

- **Frozen native aura containers.** Retail and Forever can rebuild stuck containers after an interrupted Blizzard update. This addresses cases such as Target buffs going missing or stale while debuffs keep updating.
- **Unit buffs and dispel or purge detection use separate containers.** A failure in dispel or purge detection is isolated from the buff lane for individual unit frames.
- **More reliable native aura button setup.** Textures, fonts, and other regions are prepared before registration. Failed initialization is cleaned up, with fallbacks for dispel textures and fonts.
- **Aura color edit cancellation.** Cancel, Escape, closing the menu, and entering combat restore the previous colors.
- **Aura settings refresh.** Master switches refresh dependent controls right away. Pet aura settings and group aura duration and stack text apply immediately. Style copies and relevant partial imports activate the appropriate custom aura renderer.
- **Copy Aura Style.** Style copying includes Custom Container padding.
- **Eating and Drinking on Forever.** Restricted aura data no longer interrupts outdoor group frame setup. The status returns on the next readable aura update. Group header scans also skip inaccessible Blizzard widgets.
- **Buff Coverage refresh on Forever.** Reminders update when a buff is refreshed or becomes visible again. If bulk aura access is restricted, supported single-spell lookups still pick up readable buffs.

### Bug Fixes - Castbars, interrupts, and class resources

- **Empowered spells on Midnight.** Interrupted or cancelled player casts show failure feedback and clear the stage display regardless of event order. Recognizable interrupts on enemy Empower casts display correctly even when completion data is restricted.
- **Cast transitions and cleanup.** When a channel begins, the previous cast can no longer cover it while still being reported. Channel updates and changes to interruptibility follow the active channel. Interrupt Ready indicators clear correctly when a cast ends or a frame is disabled.
- **Boss and Arena castbars.** Disabling castbars also hides those drawn from a pool. Scaling and range opacity apply to the active Boss castbars.
- **Independent Focus castbar.** Target anchor and size changes affect only Target. Focus retains its own colors and preview sizing, and restores the correct range fade when a cast ends.
- **Global Cooldown.** The GCD bar shows the icon and name of the spell that triggered it. Off-GCD spells and spells with unknown or restricted GCD metadata leave an already running bar alone.
- **Penance with Castigation.** The channel bar shows the additional tick granted by the talent.
- **Druid resource visibility.** Resource bars and outlines follow the current form, and detached marks inherit its visibility.
- **Class resource combat visibility.** The display responds immediately to entering and leaving combat. Other players changing specialization no longer refresh your class resources.
- **Mana prediction during channels.** A successful, unrelated instant spell leaves the active channel's mana prediction intact.
- **Swing Timer state on Forever.** Improved cast and swing tracking. The embedded Off Hand lane follows its visibility setting. Undo and Redo refresh both the live bars and menu preview.
- **Castbar subscribers.** Castbar consumers can subscribe or unsubscribe during an update.

### Bug Fixes - Edit Mode, menus, and previews

- **Pixel-perfect Edit Mode X steps.** The plus and minus buttons now move frames across the screen center and in single-pixel steps. Suite movers such as Action Bars and the Minimap show their screen X position at the edges. Existing profile anchors and sizing are preserved.
- **Edit Mode coordinate fields.** X/Y inputs are checked for finite values and valid bounds. Escape restores the displayed coordinates, including in group popups. Resizing the displayed group layout preserves its offsets.
- **Cancelled drags and session changes.** Cancel, close, and combat entry restore positions, anchors, and session history consistently. Releasing the mouse after a cancelled drag of the combat timer or combat status text leaves the restored layout in place.
- **External Edit Mode integrations.** Built-in elements such as Player are protected against external registration conflicts. Edit Mode can open even if an external callback fails. The EllesmereUI opt-out survives reload, and a cancelled EllesmereUI drag that moved an element keeps its Undo entry. Party and Raid selections from Danders route correctly.
- **Menu layout fixes.** Corrected Dashboard shortcuts, dropdown scrolling, sticky headers, scope selectors, preview sizing, and window buttons.
- **Search loading state.** Closing or cancelling search clears the loading indicator across all search entry points.
- **Exact search results.** Results open the correct Absorb tabs, resource marks, status views, and font size settings. Suite search can prepare the right tab even when the caller supplies no explicit target. Supported nameplate options open in their matching scope.
- **Localized font size.** Fixed loading the translated Name font size label.
- **Unit frame preview initialization.** The preview can open before its scene has drawn for the first time, including when opened in combat.
- **Raid and Mythic Raid previews.** Bars, backgrounds, borders, and text stay inside the preview when raid groups are kept separate.
- **Preview placement and layers.** Castbars draw on the correct frame layer. Selection, dragging, resizing, auras, and status samples use the displayed regions, including the correct Arena castbar slot.
- **Preview colors and borders.** Health text colors, gradients, and backgrounds tied to health use the current sample values. Unit previews show a full health bar when live health is restricted. Portrait borders follow live styling, class, and reaction rules. Classic previews use the correct dispel border for stealable effects.
- **Class resource previews.** Detached resources, alternative mana, and Player HP use the live sizing, anchoring, and rendering rules. Hunter samples show the resource for their client.
- **Preview lifecycle and live data.** Opening a preview leaves live frame settings alone. Preview scenes are cleaned up when they close.
- **Guided Setup restore points.** Guided Setup releases restore points when dismissed or abandoned. Stale points expire after 30 days.
- **Melee range crosshair.** Missing or restricted range results are handled safely. The preview uses the same geometry as the live crosshair.

### Bug Fixes - Colors, copying, and resets

- **Per-frame resource opacity.** Opening the color picker for a resource bar or its background edits the selected frame's opacity under **Opacity → Resource Bar**. The picker names the frame it affects.
- **Tinted Dark Mode bars.** The brightness slider shows the actual brightness of tinted colors and preserves the tint while you drag. This includes the relevant Suite factory profiles.
- **Compact color picker.** The brightness bar shows its handle again. The picker distinguishes a background explicitly set to 0% opacity from a color with no saved opacity. Changing only the color preserves the saved opacity.
- **Status and target colors.** Status text colors apply to live frames immediately. The Target of Target color picker opens with the saved mode selected. The health gradient strength label matches the corresponding Bars setting.
- **Health text decimals.** Older profiles with two legacy settings now use a single setting, so the toggle can turn decimals off again.
- **Interrupt shake and status icons.** The interrupt shake toggle shows the default used in the game. Copying status icons carries over the correct settings.
- **Group Copy To.** Copying also carries the dependent heal prediction, absorb, texture, outline, highlight, and gradient settings. Each group scope keeps its own enable and Blizzard fallback settings.
- **Copy to All and spell tiles.** The confirmation names Arena and Pet Target as well. Spell tiles can be dragged into all intended slots.
- **Integration startup.** MapkoSkin connects at login and refreshes on profile switches. External anchors are discovered after login. Other integrations continue to work if a MiniAuras or nickname provider fails. The MSUF button in the WoW Game Menu returns to the right position after Blizzard rearranges the menu.
- **Optional module failures.** An error in one optional module no longer prevents subsequent modules from running.

### Performance

- **More compact SavedVariables.** The active profile is saved once in the shared profile store at logout. The V3 format can omit default values at 6,622 defined paths and fill them in on load. Explicit overrides, including **false**, **0**, and empty strings, are preserved along with unknown keys. Values that matched the defaults when saved can follow future default changes. Profiles are fully loaded in game, and export schema 600 remains compatible.
- **Less data to load at startup.** WoW loads the language files needed for the game client's locale. Other menu languages are available on demand through the bundled **MidnightSimpleUnitFrames_Locales**. **Options** and the in-game changelog load when opened. Classic and Mainline load their respective aura modules.
- **Less work for search and the menu.** The compact search index builds FAQ and alias data on demand and releases caches when closed. RC4 further reduced search memory use. Pages, widgets, and previews are reused as you switch views.
- **Fewer repeated updates.** Settled aura opacity, portrait models, text layers, and Interrupt Ready geometry require fewer calls to update UI elements. Group status previews reuse existing regions and fixed labels. Login and reload reuse the PvP context when it is unchanged. Zone transitions still refresh it.
- **Over-absorb glow on hostile unit frames.** Target, Focus, Boss, and other single unit frames omit the glow while showing an attackable unit, saving one heal prediction read per health update. The absorb bar stays visible. Friendly units and group frames retain the glow.
- **Profile snapshots and previews.** Profile snapshots copy less data, and group previews and menu refreshes reuse existing widgets and layout information.
- **Less idle work for resources and timers.** The optional Player HP bar caches maximum health until it changes or the unit changes. Timer Bars register events for enabled timers and update their display while a timer is active. Arena trinket events are registered when both Arena Frames and the trinket display are enabled.
- **Forever Swing Timer range checks.** The Main Hand and Off Hand share one fallback range check while it is needed.
- **Gamepad on Forever.** Turning off the Gamepad UI stops regular polling after cleanup. Turning it back on resumes polling.
- **Native aura containers.** Visually unchanged style settings reuse the existing native container.
- **Specialization changes.** Group related class resource updates into one refresh when you change specialization.
- **Menu resizing.** Repeated resizing reuses the existing page containers.
- **Incremental settings search.** All search entry points build the index in small steps.
- **In-game changelog.** Reopening the same release reuses its existing view.
- **SavedVariables size example.** In the documented offline test, one Forever profile entry took **23,984 bytes**, down from **195,663 bytes**.

## 7.0.1 - 2026-11-14

**One Year Anniversary Edition**

The stable 7.0 release for WoW Midnight, WoW Forever, Classic Era, The Burning Crusade Anniversary, and Mists of Pandaria Classic. Upgrades from 6.5x carry over profiles and character assignments and create a recovery backup.

### Highlights

- **Pet HoTs.** Enable Show HoTs on your own pet frame to see supported healing-over-time effects and their remaining duration. Only mine limits the display to your casts.
<!-- msuf-menu-link: {"pageKey":"uf_pet","sectionId":"pet_frames","controlId":"menu2.uf_pet.unit.pet_frames.hots","settingKey":"pet.petHoTsEnabled","prepareKind":"","prepareValue":"","query":"show hots","label":"Show HoTs for your pet"} -->
- **Party pet HoTs.** Enable Pet frames under Party/Raid Frames > Layout, then turn on Show HoTs. Icons stay inside the pet frame and leave room for the name.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"group_pets","controlId":"menu2.gf_layout.group.field.petshotsenabled","settingKey":"gf_party.petsHoTsEnabled","prepareKind":"groupScope","prepareValue":"party","query":"show hots","label":"Show HoTs for party pets"} -->
- **Raid pet HoTs.** The Raid layout has its own Show HoTs and Only mine settings.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"group_pets","controlId":"menu2.gf_layout.group.field.petshotsenabled","settingKey":"gf_raid.petsHoTsEnabled","prepareKind":"groupScope","prepareValue":"raid","query":"show hots","label":"Show HoTs for raid pets"} -->
- **Icon Skins.** Choose a shared skin with live previews, adjust opacity and gloss, and set overrides for individual aura and icon types.
<!-- msuf-menu-link: {"pageKey":"icon_skins","sectionId":"icon_skins_default","controlId":"menu2.icon_skins.icon_skins.default-skin.skin","settingKey":"auras3.shared.iconSkinDefault.styleSkin","prepareKind":"","prepareValue":"","query":"skin","label":"Default Icon Skin"} -->
- **Health Gloss.** Add an adjustable highlight to filled health bars. Bars > Textures & Gradient shows the effect in the live preview.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_textures","controlId":"menu2.opt.bars.global.gloss.health.enabled","settingKey":"","prepareKind":"","prepareValue":"","query":"health gloss","label":"Health gloss"} -->
- **Power Gloss.** Enable and tune the power-bar highlight independently, with a preview of your current resource.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_textures","controlId":"menu2.opt.bars.global.gloss.power.enabled","settingKey":"","prepareKind":"","prepareValue":"","query":"power gloss","label":"Power gloss"} -->
- **Timer Bars.** The Castbar menu adds separate Breath, Fatigue, Feign Death, Battle Start and Group Countdown tabs with their own placement, textures and text.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"timer_bars","controlId":"menu2.opt.castbar.global.timers.breath.enabled","settingKey":"general.castbarTimers.breath.enabled","prepareKind":"menuTab","prepareValue":"breath","query":"breath timer bar","label":"Open Timer Bars"} -->
- **Profile restore points.** Save a named copy of your settings, inspect changed values and restore individual settings or an earlier profile state.
<!-- msuf-menu-link: {"pageKey":"profiles","sectionId":"workbench_versions","controlId":"menu2.profile.tools.profiles.version.save","settingKey":"","prepareKind":"","prepareValue":"","query":"save restore point","label":"Save restore point"} -->
- **Profile import review.** Review changes before applying them. Full exports carry supported aura settings across clients, and older Retail profiles can identify their source so their aura rules survive a round trip.
<!-- msuf-menu-link: {"pageKey":"profiles","sectionId":"profiles_io","controlId":"menu2.profiles.advanced.import.review","settingKey":"","prepareKind":"","prepareValue":"","query":"review changes","label":"Review changes"} -->
- **Display layouts.** Record frame positions and relative UI scale in a profile variant. Match layouts to screen width and aspect ratio.
<!-- msuf-menu-link: {"pageKey":"profiles","sectionId":"workbench_display","controlId":"menu2.profile.tools.profiles.display.record","settingKey":"","prepareKind":"","prepareValue":"","query":"record a layout for this display","label":"Record a layout for this display"} -->
- **Color vision palettes.** Preview deuteranopia, protanopia and tritanopia presets before applying changes.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"workbench_accessibility","controlId":"menu2.profile.tools.profiles.accessibility.preview","settingKey":"","prepareKind":"colorsPainterCategory","prepareValue":"accessibility","query":"open live color preview","label":"Open live color preview"} -->
- **Menu sounds.** Mute window and navigation sounds in the Misc settings.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.mute.menu.sounds","settingKey":"general.muteMenuSounds","prepareKind":"","prepareValue":"","query":"mute msuf menu sounds","label":"Mute MSUF menu sounds"} -->
- **Edit Mode.** Move frames individually and step through position and size changes with Undo and Redo. Typed coordinates and dragging have separate undo steps.
<!-- msuf-menu-link: none -->

### Changes

- **Raider.IO on unit tooltips.** When the tooltip GUID is restricted, Raider.IO can resolve the unit through MSUF while respecting its own tooltip, modifier key, and combat settings.
- **Aura effect previews for groups.** Configured icon glows, dispel highlights, icon styles, placement, and layers use the corresponding live rules or preview variants of the same renderer.
- **Auras switch in the basic toolbar.** Re-enable aura previews and movers from the basic Edit Mode toolbar.
- **Blizzard Micro Menu and Bags Bar.** Changes to orientation, order, or spacing are staged for the relevant layout and applied when confirmed out of combat. The reload dialog can offer pending changes again.
- **Upgrade from 6.5x.** 7.0 migrates full profiles with character and specialization assignments and creates an account backup.
- **Blizzard layouts in profile transfer.** Full imports and exports can include Blizzard Edit Mode layouts. The external profile API honors the same option.
- **Profile recovery history.** Keep rejected profiles and profiles saved by newer builds in a separate recovery history.
- **Aura color previews.** The color picker previews color changes as you drag and updates the native container when you commit.
- **Forever Buff Coverage icons.** Buff reminders use fixed icons.
- **Separate Druid form settings.** Choose resource bar and text visibility independently for Caster, Cat, Bear, and Moonkin Form where the form has a class resource.
- **Larger Forever Swing Timers.** Each weapon slot supports widths from 4 to 1,200 and heights from 4 to 400.
- **Forever profile variants.** Profiles can switch variants automatically when you change between Gamepad UI and mouse and keyboard mode.
- **Interrupt Ready in Suite.** Compatible Suite nameplates use the same castbar texture and color settings as MSUF castbars. They can also use the shared aggro-border setting.
- **Responsive menu layout.** Settings pages rearrange when the window is resized, docked, or scaled.
- **Search before opening a page.** Find dropdown values, help, and keywords before visiting a settings page.
- **Translations.** Expanded translations for menu copy, search breadcrumbs, prompts, and status indicator test mode.
- **Aura preset and layer previews.** Updated aura preset names and previews, and made preview layer controls easier to see.
- **Shared rendering and controls.** Unit and group frames share text rules. Auras, castbars, class resources, and Edit Mode share rendering or input rules with their previews. Menu controls share apply, copy, reset, history, and search behavior.
- **Addon integration APIs.** Compatible addons can use documented interfaces for skins, castbar interrupts, UI settings, and Edit Mode elements.
- **Release validation.** All five clients are checked for startup, saved profile formats, settings, search routes, and preview lifecycles.

### Bug Fixes - Profiles, recovery, and upgrading from 6.5x

- **Forever profile assignments on upgrade.** Characters with surnames retain their existing 6.5x character and specialization assignments and automatic switching on first login.
- **Positions and UI scale.** When an upgraded layout loads for the first time, MSUF waits for the effective UI scale and active variant to apply. It then records a fresh screen-height reference while preserving saved anchors and offsets.
- **Explicit mana regeneration choices survive migration.** Forever profiles keep existing Off settings even when older migration markers are missing.
- **Full imports preserve inherited unit frame settings.** Settings without overrides continue to inherit from the shared scope. Explicit values such as **false** and **0** survive import and reload.
- **Blizzard layouts in partial imports.** A selective import preserves your active Blizzard Edit Mode layout unless you select the imported layout changes.
- **Blizzard Edit Mode before reload.** The automatic import step applies only layout settings included with that import. If the save fails, pending changes remain available to retry. The confirmation dialog verifies that the expected Blizzard layout is still active.
- **Reload after an import or profile switch.** The confirmation button reloads the UI directly from the click. Temporary loading or dialog states no longer swallow the click.
- **First 7.0 login.** **Open Profiles** loads Options when needed, opens the Profiles page, and keeps the active selection. If the page fails to open, the reminder remains available.
- **Import review follows the profile and selected options.** Run the review again if the active profile was replaced or the import options changed. Same-name variants with different context or specialization conditions stop the import before saving.
- **Cancelled or invalid imports.** MSUF decodes and validates the import string before saving. Existing profiles and assignments are preserved when it rejects an invalid or truncated string.
- **Restore points follow their profiles.** Renaming a profile moves its restore points with it. Deleting a profile removes them, so a new profile with the same name starts with its own history.
- **Profile sync and recovery.** Synchronization uses the active profile identity and keeps rejected storage data isolated to protect it during sync.
- **Storage validation.** Saved masks and affected tables are validated before restoration. If the recovery budget cannot hold a copy, MSUF keeps the original profile and uses a separate working copy for that session.
- **Safe fallback when saving.** An empty or damaged account backup prevents compaction. MSUF saves the profile in full if it cannot verify exact reconstruction. Valid V1 and V2 saves remain readable.

### Bug Fixes - Party, Raid, and Unit Frames

- **Follower Dungeon entry on Retail.** Party frame setup can finish when the visual module's threat-event table is unavailable, so names and bars can appear on entry.
- **Open-world roster updates in combat on Retail and Forever.** Party and Raid frames update when the roster changes outside instances, including the first party invite while solo. Names and bars appear when members join, and frames refresh names and status when a slot changes owners. Party slots rebuild when you leave and rejoin a group during combat. Protected layout changes apply after combat.
- **Role overlays on reassigned raid slots.** A group frame updates its role-based display when a new member takes the slot in combat. For example, an incoming healer gets the correct resource display. Restricted role and group information is handled safely.
- **Status refresh when a unit changes.** Text, colors, and status indicators update for the current unit. Group text formatting caches clear on configuration and profile changes and at combat end.
- **Party and Raid aggro at combat end.** Aggro borders and corner indicators clear even when threat data still reports the previous combat state.
- **Complete frame setup after a reload in combat.** MSUF finishes pending setup once protected changes are available again. This includes hiding replaced Blizzard frames and setting up highlights, interrupt indicators, and external anchors.
- **Frame and anchor retries.** Failed frame, position, size, and width updates stay queued. Late anchors apply when available. Text, prediction, and frame reassignment continue when another update fails.
- **Arena preparation.** When preparation ends, MSUF clears cached name and health values, including the health percentage, so the frame displays live values.
- **Portraits on Forever.** Automatic elite dragons follow the current target and clear for players or when player classification is restricted. NPCs with readable classifications can still show their configured decoration.

### Bug Fixes - Auras and indicators

- **Frozen native aura containers.** Retail and Forever can rebuild stuck containers after an interrupted Blizzard update. This addresses cases such as Target buffs going missing or stale while debuffs keep updating.
- **Unit buffs and dispel or purge detection use separate containers.** A failure in dispel or purge detection is isolated from the buff lane for individual unit frames.
- **More reliable native aura button setup.** Textures, fonts, and other regions are prepared before registration. Failed initialization is cleaned up, with fallbacks for dispel textures and fonts.
- **Aura color edit cancellation.** Cancel, Escape, closing the menu, and entering combat restore the previous colors.
- **Aura settings refresh.** Master switches refresh dependent controls right away. Pet aura settings and group aura duration and stack text apply immediately. Style copies and relevant partial imports activate the appropriate custom aura renderer.
- **Copy Aura Style.** Style copying includes Custom Container padding.
- **Eating and Drinking on Forever.** Restricted aura data no longer interrupts outdoor group frame setup. The status returns on the next readable aura update. Group header scans also skip inaccessible Blizzard widgets.
- **Buff Coverage refresh on Forever.** Reminders update when a buff is refreshed or becomes visible again. If bulk aura access is restricted, supported single-spell lookups still pick up readable buffs.

### Bug Fixes - Castbars, interrupts, and class resources

- **Empowered spells on Midnight.** Interrupted or cancelled player casts show failure feedback and clear the stage display regardless of event order. Recognizable interrupts on enemy Empower casts display correctly even when completion data is restricted.
- **Cast transitions and cleanup.** When a channel begins, the previous cast can no longer cover it while still being reported. Channel updates and changes to interruptibility follow the active channel. Interrupt Ready indicators clear correctly when a cast ends or a frame is disabled.
- **Boss and Arena castbars.** Disabling castbars also hides those drawn from a pool. Scaling and range opacity apply to the active Boss castbars.
- **Independent Focus castbar.** Target anchor and size changes affect only Target. Focus retains its own colors and preview sizing, and restores the correct range fade when a cast ends.
- **Global Cooldown.** The GCD bar shows the icon and name of the spell that triggered it. Off-GCD spells and spells with unknown or restricted GCD metadata leave an already running bar alone.
- **Penance with Castigation.** The channel bar shows the additional tick granted by the talent.
- **Druid resource visibility.** Resource bars and outlines follow the current form, and detached marks inherit its visibility.
- **Class resource combat visibility.** The display responds immediately to entering and leaving combat. Other players changing specialization no longer refresh your class resources.
- **Mana prediction during channels.** A successful, unrelated instant spell leaves the active channel's mana prediction intact.
- **Swing Timer state on Forever.** Improved cast and swing tracking. The embedded Off Hand lane follows its visibility setting. Undo and Redo refresh both the live bars and menu preview.
- **Castbar subscribers.** Castbar consumers can subscribe or unsubscribe during an update.

### Bug Fixes - Edit Mode, menus, and previews

- **Edit Mode coordinate fields.** X/Y inputs are checked for finite values and valid bounds. Escape restores the displayed coordinates, including in group popups. Resizing the displayed group layout preserves its offsets.
- **Cancelled drags and session changes.** Cancel, close, and combat entry restore positions, anchors, and session history consistently. Releasing the mouse after a cancelled drag of the combat timer or combat status text leaves the restored layout in place.
- **External Edit Mode integrations.** Built-in elements such as Player are protected against external registration conflicts. Edit Mode can open even if an external callback fails. The EllesmereUI opt-out survives reload, and a cancelled EllesmereUI drag that moved an element keeps its Undo entry. Party and Raid selections from Danders route correctly.
- **Menu layout fixes.** Corrected Dashboard shortcuts, dropdown scrolling, sticky headers, scope selectors, preview sizing, and window buttons.
- **Search loading state.** Closing or cancelling search clears the loading indicator across all search entry points.
- **Exact search results.** Results open the correct Absorb tabs, resource marks, status views, and font size settings. Suite search can prepare the right tab even when the caller supplies no explicit target. Supported nameplate options open in their matching scope.
- **Localized font size.** Fixed loading the translated Name font size label.
- **Unit frame preview initialization.** The preview can open before its scene has drawn for the first time, including when opened in combat.
- **Raid and Mythic Raid previews.** Bars, backgrounds, borders, and text stay inside the preview when raid groups are kept separate.
- **Preview placement and layers.** Castbars draw on the correct frame layer. Selection, dragging, resizing, auras, and status samples use the displayed regions, including the correct Arena castbar slot.
- **Preview colors and borders.** Health text colors, gradients, and backgrounds tied to health use the current sample values. Unit previews show a full health bar when live health is restricted. Portrait borders follow live styling, class, and reaction rules. Classic previews use the correct dispel border for stealable effects.
- **Class resource previews.** Detached resources, alternative mana, and Player HP use the live sizing, anchoring, and rendering rules. Hunter samples show the resource for their client.
- **Preview lifecycle and live data.** Opening a preview leaves live frame settings alone. Preview scenes are cleaned up when they close.
- **Guided Setup restore points.** Guided Setup releases restore points when dismissed or abandoned. Stale points expire after 30 days.
- **Melee range crosshair.** Missing or restricted range results are handled safely. The preview uses the same geometry as the live crosshair.

### Bug Fixes - Colors, copying, and resets

- **Per-frame resource opacity.** Opening the color picker for a resource bar or its background edits the selected frame's opacity under **Opacity → Resource Bar**. The picker names the frame it affects.
- **Tinted Dark Mode bars.** The brightness slider shows the actual brightness of tinted colors and preserves the tint while you drag. This includes the relevant Suite factory profiles.
- **Compact color picker.** The brightness bar shows its handle again. The picker distinguishes a background explicitly set to 0% opacity from a color with no saved opacity. Changing only the color preserves the saved opacity.
- **Status and target colors.** Status text colors apply to live frames immediately. The Target of Target color picker opens with the saved mode selected. The health gradient strength label matches the corresponding Bars setting.
- **Health text decimals.** Older profiles with two legacy settings now use a single setting, so the toggle can turn decimals off again.
- **Interrupt shake and status icons.** The interrupt shake toggle shows the default used in the game. Copying status icons carries over the correct settings.
- **Group Copy To.** Copying also carries the dependent heal prediction, absorb, texture, outline, highlight, and gradient settings. Each group scope keeps its own enable and Blizzard fallback settings.
- **Copy to All and spell tiles.** The confirmation names Arena and Pet Target as well. Spell tiles can be dragged into all intended slots.
- **Integration startup.** MapkoSkin connects at login and refreshes on profile switches. External anchors are discovered after login. Other integrations continue to work if a MiniAuras or nickname provider fails. The MSUF button in the WoW Game Menu returns to the right position after Blizzard rearranges the menu.
- **Optional module failures.** An error in one optional module no longer prevents subsequent modules from running.

### Performance

- **More compact SavedVariables.** The active profile is saved once in the shared profile store at logout. The V3 format can omit default values at 6,622 defined paths and fill them in on load. Explicit overrides, including **false**, **0**, and empty strings, are preserved along with unknown keys. Values that matched the defaults when saved can follow future default changes. Profiles are fully loaded in game, and export schema 600 remains compatible.
- **Less data to load at startup.** WoW loads the language files needed for the game client's locale. Other menu languages are available on demand through the bundled **MidnightSimpleUnitFrames_Locales**. **Options** and the in-game changelog load when opened. Classic and Mainline load their respective aura modules.
- **Less work for search and the menu.** The compact search index builds FAQ and alias data on demand and releases caches when closed. RC4 further reduced search memory use. Pages, widgets, and previews are reused as you switch views.
- **Fewer repeated updates.** Settled aura opacity, portrait models, text layers, and Interrupt Ready geometry require fewer calls to update UI elements. Group status previews reuse existing regions and fixed labels. Login and reload reuse the PvP context when it is unchanged. Zone transitions still refresh it.
- **Over-absorb glow on hostile unit frames.** Target, Focus, Boss, and other single unit frames omit the glow while showing an attackable unit, saving one heal prediction read per health update. The absorb bar stays visible. Friendly units and group frames retain the glow.
- **Profile snapshots and previews.** Profile snapshots copy less data, and group previews and menu refreshes reuse existing widgets and layout information.
- **Less idle work for resources and timers.** The optional Player HP bar caches maximum health until it changes or the unit changes. Timer Bars register events for enabled timers and update their display while a timer is active. Arena trinket events are registered when both Arena Frames and the trinket display are enabled.
- **Forever Swing Timer range checks.** The Main Hand and Off Hand share one fallback range check while it is needed.
- **Gamepad on Forever.** Turning off the Gamepad UI stops regular polling after cleanup. Turning it back on resumes polling.
- **Native aura containers.** Visually unchanged style settings reuse the existing native container.
- **Specialization changes.** Group related class resource updates into one refresh when you change specialization.
- **Menu resizing.** Repeated resizing reuses the existing page containers.
- **Incremental settings search.** All search entry points build the index in small steps.
- **In-game changelog.** Reopening the same release reuses its existing view.
- **SavedVariables size example.** In the documented offline test, one Forever profile entry took **23,984 bytes**, down from **195,663 bytes**.

## 7.0-rc7 - 2026-11-14

Changes since 7.0 RC6 for Midnight, WoW Forever, Classic Era, Burning Crusade Anniversary and Mists of Pandaria Classic.

### Group frames

- **Joining a group during outdoor combat.** Party and raid frames paint their names and bars when a member joins. Reused party slots are rebuilt after leaving and rejoining a group during a fight.
<!-- msuf-menu-link: none -->
- **WoW Forever.** Aura access restrictions no longer interrupt the outdoor group frame setup through the optional eating and drinking status. Group header scans skip native widgets that the client marks inaccessible.
<!-- msuf-menu-link: none -->
- **Forever buff coverage.** Buff reminders use fixed icons and pick up refreshed buffs and auras that became visible again.
<!-- msuf-menu-link: none -->
- **Pet HoTs.** Show supported healing-over-time buffs on your pet frame and, if enabled, on party and raid pet frames.
<!-- msuf-menu-link: none -->

### Edit Mode

- **Edit Mode.** Move frames individually. Multi-selection and alignment tools have been removed from this candidate.
<!-- msuf-menu-link: none -->

### Options and appearance

- Updated aura icon preset names and previews. Made the preview layer controls easier to see.
<!-- msuf-menu-link: none -->
- The Suite integration can use the shared aggro-border setting for nameplates.
<!-- msuf-menu-link: none -->

## 7.0-rc6 - 2026-11-13

Changes since 7.0 RC5 for Midnight, WoW Forever, Classic Era, Burning Crusade Anniversary and Mists of Pandaria Classic.

### WoW Forever

- **Swing Timers.** Set each hand's width from 4 to 1200 and its height from 4 to 400. Undo and Redo now update the on-screen bars as well as the menu preview.
<!-- msuf-menu-link: none -->
- **Party and Raid highlights.** MSUF Highlights uses a Forever spell list. Buff coverage uses supported single-spell reads for readable buffs when aura access is restricted.
<!-- msuf-menu-link: none -->

### Fixes

- **Party and Raid aggro.** Aggro borders and corner indicators clear when combat ends, even if threat data lags behind.
<!-- msuf-menu-link: none -->
- **Class resources and mana.** Out-of-combat visibility follows the combat event, and mana prediction keeps the correct channel when an unrelated instant spell succeeds.
<!-- msuf-menu-link: none -->
- **Castbars.** Penance shows the extra channel tick when Castigation is selected.
<!-- msuf-menu-link: none -->
- **Options.** Updated the Bars extension selector and exact search routing. The melee-range crosshair handles unavailable range results.
<!-- msuf-menu-link: none -->

## 7.0-rc5 - 2026-11-13

Final 7.0 release candidate, published on the Beta channel for Midnight, WoW Forever, Classic Era, Burning Crusade Anniversary and Mists of Pandaria Classic.

### Profiles

- **Reload after import or switching profiles.** The confirmation button reloads the UI directly from the click. Included Blizzard Edit Mode settings are saved before the reload, and pending changes can be retried if the layout save fails.
<!-- msuf-menu-link: none -->
- **First update to 7.0.** **Open Profiles** opens the profile page even if the Options addon has not loaded yet. The reminder stays available if the page cannot open, and opening it keeps the current profile selected.
<!-- msuf-menu-link: none -->

## 7.0-rc4 - 2026-11-13

Changes since 7.0 RC3 for Midnight, WoW Forever, Classic Era, Burning Crusade Anniversary and Mists of Pandaria Classic.

### Profiles

- **Full profile imports.** Unit-frame settings that inherit from the shared configuration continue to inherit after import. Explicit `false` and `0` overrides survive import and reload.
<!-- msuf-menu-link: none -->
- **Aura settings across clients.** Full exports identify the source client so its aura rules can travel with the profile and return to their original client. Use **Old profile is from Retail** for older Retail exports without source metadata, including supported Wago aura rules carried through WoW Forever.
<!-- msuf-menu-link: none -->
- **Restore points and import review.** Restore points follow a renamed profile and are removed when it is deleted. An open import review must be renewed if the active profile was replaced or the import options changed.
<!-- msuf-menu-link: none -->
- **Blizzard Edit Mode layouts.** Profile transfer respects the layout import and export switches, including external profile operations. Partial imports keep the existing layout.
<!-- msuf-menu-link: none -->
- **Paste and import progress.** Long strings show status when pasted. Quick Mode is available, and imports show their progress while preparing data before applying it. The reload confirmation opens after a successful import.
<!-- msuf-menu-link: none -->
- **First 7.0 login.** Upgrading accounts see the profile assigned to their character and can open Profiles directly or confirm the assignment.
<!-- msuf-menu-link: none -->

### Preview and Edit Mode

- **Party and Raid previews.** Status handles reuse the regions and anchors already calculated for the preview and set their fixed labels once, reducing work on refresh and animation.
<!-- msuf-menu-link: none -->
- **External Edit Mode controls.** Integrations that provide their own size controls can hide the duplicate width and height readout.
<!-- msuf-menu-link: none -->

## 7.0-rc3 - 2026-11-12

Changes since 7.0 RC2 for Midnight, WoW Forever, Classic Era, Burning Crusade Anniversary and Mists of Pandaria Classic.

### Bars options

- **Live preview.** **Bars > Textures & Gradient** shows a health bar and a power bar at half value, drawn the same way as your frames. Bar texture, background, power texture, gradient and gloss changes show at once. Party and Raid show a group frame, and the power bar uses your current power type.
<!-- msuf-menu-link: none -->

### Menu

- **Swing Timers icon.** The Swing Timers page has its own sword icon in the menu navigation.
<!-- msuf-menu-link: none -->

### Colors

- **Resource opacity in the color picker.** Opening the power or power background color from a frame's card, the picker's opacity slider now edits that frame's own **Opacity > Resource Bar** value and names the frame.
<!-- msuf-menu-link: none -->
- **Dark mode bar color.** The slider now works with tinted dark colors, such as those in the Suite factory profiles: it shows the brightness you see and keeps the tint while you drag.
<!-- msuf-menu-link: none -->

### Fixes

- **WoW Forever profiles.** A character with a surname now starts its first 7.0 login on the profile it used in 6.5 instead of Default.
<!-- msuf-menu-link: none -->
- **Color picker.** The brightness bar shows its handle again, and a color without a stored opacity no longer shows a 0% opacity row.
<!-- msuf-menu-link: none -->

## 7.0-rc2 - 2026-11-12

Changes since 7.0 RC1 for Midnight, WoW Forever, Classic Era, Burning Crusade Anniversary and Mists of Pandaria Classic.

### Castbar timer options

- **Text per timer.** Each timer bar has its own label and time text settings: position, size, X and Y offsets, time font and time format. Leave a setting empty to follow the Player castbar.
<!-- msuf-menu-link: none -->

### Performance

- **Hostile unit frames.** Single unit frames such as Target, Focus and Boss no longer draw the over-absorb glow while they show a unit you can attack. This removes a heal prediction read on every health update of those frames (about 1.8 ms per second in a measured raid boss fight). The absorb bar is unchanged, and friendly units and group frames keep the glow.
<!-- msuf-menu-link: none -->
- **WoW Forever gamepad.** The gamepad navigation check no longer runs four times per second while the Gamepad UI is off. Switching the Gamepad UI on starts it again.
<!-- msuf-menu-link: none -->

### Fixes

- **Menu previews.** Fixed an error in unit frame previews when a preview opened before it was first drawn, for example in combat.
<!-- msuf-menu-link: none -->

## 7.0-rc1 - 2026-11-10

Changes since 7.0 Beta 8 for Midnight, WoW Forever, Classic Era, Burning Crusade Anniversary and Mists of Pandaria Classic.

### Castbar timer options

- **One tab per timer.** Open **Castbar > Other timer bars** for Breath, Fatigue, Feign Death, Battle Start and Group Countdown. The tabs and the Castbar preview stay in sync. Enabled bars can be dragged in the on-screen preview or Edit Mode, and disabled bars can still be previewed in the menu.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"timer_bars","controlId":"menu2.opt.castbar.global.timers.breath.enabled","settingKey":"general.castbarTimers.breath.enabled","prepareKind":"menuTab","prepareValue":"breath","query":"breath timer bar","label":"Enable"} -->
- **Independent textures.** Choose a separate SharedMedia fill and background texture for each timer. Either texture can follow the Player castbar. Color, size, position and the low-time warning are still configurable per timer.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"timer_bars","controlId":"menu2.opt.castbar.global.timers.breath.texture","settingKey":"general.castbarTimers.breath.texture","prepareKind":"menuTab","prepareValue":"breath","query":"timer bar texture","label":"Timer bar texture"} -->
- **Less idle work.** Timer bars listen only for the events needed by the enabled timers. With every timer disabled, the module stops listening for timer events.
<!-- msuf-menu-link: none -->

### Fixes

- **Localization.** Fixed an error when loading the localized Name font size label.
<!-- msuf-menu-link: none -->

## 7.0-beta8 - 2026-11-10

### Fixes

- **WoW Forever:** Fix an error in Eating / Drinking Text that could interrupt party and raid frame updates. The text stays hidden while aura access is restricted and returns on the next readable aura update.
<!-- msuf-menu-link: none -->

[Compare Beta 7 and Beta 8](https://github.com/Mapkov2/MidnightSimpleUnitFrames/compare/classic-v7.0-beta7...classic-v7.0-beta8)

## 7.0-beta7 - 2026-11-10

Changes since 7.0 Beta 6.

[Compare Beta 6 and Beta 7](https://github.com/Mapkov2/MidnightSimpleUnitFrames/compare/classic-v7.0-beta6...classic-v7.0-beta7) · [Full 7.0 changelog through Beta 6](https://github.com/Mapkov2/MidnightSimpleUnitFrames/blob/classic-v7.0-beta7/docs/CHANGELOG_7.0_PRELIMINARY.md)

### Features and improvements

- **Timer Bars.** Add optional Breath, Fatigue, Feign Death, Battle Start and Group Countdown bars with independent placement and appearance. [Timer Bars guide](https://github.com/Mapkov2/MidnightSimpleUnitFrames/blob/classic-v7.0-beta7/docs/TIMER_BARS.md)
<!-- msuf-menu-link: none -->
- **Profile imports.** Preserve supported aura settings from older Retail profiles when you select **Old profile is from Retail** for a full import. Profiles opens the Import & Export panel from a dedicated shortcut and explains which options apply to the pasted string.
<!-- msuf-menu-link: none -->
- **Nameplates.** Add shared settings for compatible Suite nameplate customization, profiles and fonts.
<!-- msuf-menu-link: none -->
- **Group frames and Edit Mode.** Show a separate Different layer or Different phase status on WoW Forever. Edit the shown group layout's offsets and size independently, with status and layout changes reflected in the previews.
<!-- msuf-menu-link: none -->
- **Class resources and castbars.** Respect Druid form visibility on resource bars and outlines. Update interrupt readiness visuals shared with Suite nameplates and refine the WoW Forever off-hand swing timer display.
<!-- msuf-menu-link: none -->
- Improve settings search, previews and profile management across supported clients.
<!-- msuf-menu-link: none -->

## 7.0-beta6 - 2026-11-09

Changes since 7.0 Beta 5.

### Highlights

- **Portraits on WoW Forever.** Clear the automatic elite dragon when the game restricts whether a unit is a player. Readable NPC classifications still show their configured decoration.
<!-- msuf-menu-link: none -->

## 7.0-beta5 - 2026-11-09

Changes since 7.0 Beta 4.

### Highlights

- **Melee Swing Timer range on WoW Forever.** The Main Hand and Off Hand range warnings now check the current target when the native swing API provides no range. Both hands share one short-distance check every 200 ms while needed. The fallback uses duel interaction distance, which approximates weapon reach.
<!-- msuf-menu-link: none -->

## 7.0-beta4 - 2026-11-09

Changes since 7.0 Beta 3.

### Highlights

- **Open-world group updates on Retail and WoW Forever.** Party and Raid frames update when the roster changes during combat outside instances. This includes the first Party invite and refreshes stale names and status text on visible frames. Layout changes that require protected updates apply after combat.
<!-- msuf-menu-link: none -->

## 7.0-beta3 - 2026-11-09

Changes since 7.0 Beta 2.

### Highlights

- **Eating / Drinking Text on WoW Forever.** Enable this status separately for Player, Target, Focus, Party and Raid. It is off by default and each scope has its own layout. The text clears when the aura ends or the client restricts its data. Combined food-and-drink auras show Drinking.
<!-- msuf-menu-link: none -->

## 7.0-beta2 - 2026-11-08

Changes since 7.0 Beta 1 for Midnight, WoW Forever, Classic Era, Burning Crusade Anniversary and Mists of Pandaria Classic.

### Highlights

- **Menu sound effects.** The MSUF window and menu navigation now have audio feedback. Use Mute MSUF menu sounds under Misc to silence these effects.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.mute.menu.sounds","settingKey":"general.muteMenuSounds","prepareKind":"","prepareValue":"","query":"mute msuf menu sounds","label":"Mute MSUF menu sounds"} -->
- **Open-world faction badges.** On Retail and WoW Forever, Target and Focus can optionally show the faction symbol for unflagged players in the open world, including on PvE realms. The option is off by default.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"status_icons","controlId":"menu2.uf_target.unit.status.pvp.open_world_faction","settingKey":"target.pvpIndicatorShowOpenWorldFaction","prepareKind":"unitStatus","prepareValue":"statusPvp","query":"faction symbol without pvp flag","label":"Faction Symbol Without PvP Flag"} -->

### Improvements and bug fixes

- PvP icons refresh on flag changes without a reload. Target and Focus follow their own PvP flag, and on Retail the Player icon clears when War Mode is turned off.
<!-- msuf-menu-link: none -->
- Added a round icon skin with inner and outer shading and refined how it paints and previews.
<!-- msuf-menu-link: {"pageKey":"icon_skins","sectionId":"icon_skins_default","controlId":"menu2.icon_skins.icon_skins.default-skin.skin","settingKey":"auras3.shared.iconSkinDefault.styleSkin","prepareKind":"","prepareValue":"","query":"default skin","label":"Default Skin"} -->
- Improved profile upgrades from 6.5x and earlier 7.0 builds. Unit and group frame positions are restored once display scaling is ready, and recovery copies are available when a profile needs protection.
<!-- msuf-menu-link: none -->
- Improved Dashboard setup shortcuts and resizing, dropdown scrolling, preview sizing and the window controls.
<!-- msuf-menu-link: none -->
- On WoW Forever, automatic portrait decoration follows the new target and leaves player portraits clear of NPC elite dragons.
<!-- msuf-menu-link: none -->
- Improved the WoW Forever swing timer's cast and swing tracking.
<!-- msuf-menu-link: none -->

## 7.0-beta1 - 2026-11-07

Full changes in MSUF 7.0 Beta 1 compared with the current stable 6.5x release, 6.510. The beta supports Midnight, WoW Forever, Classic Era, Burning Crusade Anniversary and Mists of Pandaria Classic.

[6.510 release](https://github.com/Mapkov2/MidnightSimpleUnitFrames/releases/tag/v6.510) | [Compare 6.510 with 7.0 Beta 1](https://github.com/Mapkov2/MidnightSimpleUnitFrames/compare/v6.510..classic-v7.0-beta1) | [Profile storage, recovery and downgrade guide](https://github.com/Mapkov2/MidnightSimpleUnitFrames/blob/classic-v7.0-beta1/docs/PROFILE_STORAGE.md) | [Report an issue](https://github.com/Mapkov2/MidnightSimpleUnitFrames/issues/new)

### Highlights

- **Icon Skins.** Choose a shared icon look in the Icon Skins gallery, with live previews and per-area overrides. Apply frames, shadows and gloss to auras and supported castbar or tracker icons. Compatible MSUF Suite modules can use the same skins on cooldowns and action bars.
<!-- msuf-menu-link: {"pageKey":"icon_skins","sectionId":"icon_skins_default","controlId":"menu2.icon_skins.icon_skins.default-skin.skin","settingKey":"auras3.shared.iconSkinDefault.styleSkin","prepareKind":"","prepareValue":"","query":"default skin","label":"Default Skin"} -->
- **Profile workbench.** Save named restore points, inspect changed settings and their sources, and restore a previous state from Profiles.
<!-- msuf-menu-link: {"pageKey":"profiles","sectionId":"workbench_versions","controlId":"menu2.profile.tools.profiles.version.save","settingKey":"","prepareKind":"","prepareValue":"","query":"save restore point","label":"Save restore point"} -->
- **Review before importing.** Compare incoming profile settings, then apply the changes you choose.
<!-- msuf-menu-link: {"pageKey":"profiles","sectionId":"profiles_io","controlId":"menu2.profiles.advanced.import.review","settingKey":"","prepareKind":"","prepareValue":"","query":"review changes","label":"Review changes"} -->
- **Layouts for different displays.** Record frame positions and relative scale into a layout variant and give it display conditions.
<!-- msuf-menu-link: {"pageKey":"profiles","sectionId":"workbench_display","controlId":"menu2.profile.tools.profiles.display.record","settingKey":"","prepareKind":"","prepareValue":"","query":"record a layout for this display","label":"Record a layout for this display"} -->
- **Accessibility and visibility.** Preview and review color-vision changes in Colors. The contextual Why is this hidden? card explains selected aura visibility.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"workbench_accessibility","controlId":"menu2.profile.tools.profiles.accessibility.review","settingKey":"","prepareKind":"colorsPainterCategory","prepareValue":"accessibility","query":"review accessibility changes","label":"Review accessibility changes"} -->
- **Name formatting.** Fonts has a live example and formats for full names, abbreviations, length limits, and abbreviations with limits. Individual unit frames can override the shared format.
<!-- msuf-menu-link: {"pageKey":"opt_fonts","sectionId":"fonts_name_shortening","controlId":"menu2.opt.fonts.global.name.shortening.format","settingKey":"","prepareKind":"","prepareValue":"","query":"name format","label":"Name format"} -->

### Profiles, recovery and switching versions

- Profiles save using the new sparse format. 7.0 reconstructs values inherited from defaults while keeping explicit overrides, including false, zero and empty strings.
<!-- msuf-menu-link: none -->
- 7.0 makes a safety copy before conversion and carries over full 6.510 profiles with their settings and character assignments. Rejected or newer-format profiles have separate recovery histories so you can inspect and recover them.
<!-- msuf-menu-link: none -->
- Before returning to 6.510, run `/msuf compatsave` and then log out or `/reload` while still on 7.0. Replace the addon only after that save completes. See the linked profile storage guide.
<!-- msuf-menu-link: none -->
- Menu undo and redo can step through a sequence of scoped and nested edits. Profile restores and history also include supported Suite settings while preserving profile variant overrides.
<!-- msuf-menu-link: none -->
- Profile sync accepts older groups with no exclusion list. Import and reset retain supported legacy group filters and handle rejected profile data without replacing the original.
<!-- msuf-menu-link: none -->

### Menu, search and previews

- The Dashboard adapts to narrow and wide windows, and puts Quick Setup, Suite Setup, search, recovery and display scaling within reach.
<!-- msuf-menu-link: none -->
- Settings search finds more scoped controls and opens the relevant tab or section. Suggestions and results show a loading indicator while the search runs, with reduced-motion support.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.reduce.motion","settingKey":"general.reduceMotion","prepareKind":"","prepareValue":"","query":"reduce menu motion","label":"Reduce menu motion"} -->
- Unit, group, castbar and Class Resources previews use the same rendering rules as the live displays. Health and power loss, auras, status text, portraits and cast feedback follow the selected sample and settings.
<!-- msuf-menu-link: none -->
- The Class Resources preview handles detached power, alternative mana and Player HP more consistently. Hunter samples use the resource that belongs to their client.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_alt_mana","controlId":"menu2.classpower.advanced.alternative.mana.enabled","settingKey":"bars.showAltMana","prepareKind":"classPowerWorkspace","prepareValue":"mana","query":"show mana bar dual resource","label":"Show mana bar (dual resource)"} -->
- Menu navigation, tabs, section folds and Edit Mode entry animate with reduced-motion support. Section actions appear when the header is hovered or focused.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.reduce.motion","settingKey":"general.reduceMotion","prepareKind":"","prepareValue":"","query":"reduce menu motion","label":"Reduce menu motion"} -->
- Core, Options and Locales ship together. The startup locale loads on demand, and the language selector remains in Misc.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_language","controlId":"menu2.opt.misc.global.language.selection","settingKey":"general.menuLocale","prepareKind":"","prepareValue":"","query":"menu language","label":"Menu language"} -->

### Unit frames, castbars and resources

- Raid status and name updates handle a unit token changing occupants, and frame refreshes and late-anchor updates keep failed work queued for retry.
<!-- msuf-menu-link: none -->
- The Priority Frames and Gameplay position popups have Edit Mode placement controls. Typed position edits and drags each retain their own history step.
<!-- msuf-menu-link: none -->
- Resource marks can follow the cost of a selected spell. Find marks and thresholds in Class Resources > Extras.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_resource_marks","controlId":"menu2.classpower.advanced.resource.extras.marks.add","settingKey":"bars.resourceMarks","prepareKind":"classPowerWorkspace","prepareValue":"extras","query":"add resource mark","label":"Add resource mark"} -->
- Castbar updates handle cast-to-channel transitions, empower endings, interrupted casts and global-cooldown spell attribution more consistently. Focus castbars restore their range-fade state when a cast is released.
<!-- msuf-menu-link: none -->
- Texture and portrait settings refresh more consistently, and the compact background tint editor warns when saved opacity is 0%.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_background","controlId":"menu2.opt.colors.advanced.background.color.mode","settingKey":"general.barBgColorMode","prepareKind":"colorsPainterCategory","prepareValue":"unit","query":"background color","label":"Background Color"} -->
- With a compatible MSUF Suite build, Nameplates is available as a scope on the standard Fonts page.
<!-- msuf-menu-link: none -->

### WoW Forever

- Character profile selection uses the full character identity. Two characters with the same first name and different surnames have separate profile keys.
<!-- msuf-menu-link: none -->
- Use Character names in Fonts to control which parts of a character's name appear on frames.
<!-- msuf-menu-link: none -->
- Swing timer placement and the layer-based preview from 6.510 are included. In Swing Timers, select a weapon slot to preview its out-of-range color and opacity.
<!-- msuf-menu-link: none -->

### Recent 6.5x improvements included in Beta 1

- 6.510's independent Party, Raid and Mythic Raid health gradients and background modes are included, along with its Blizzard preset texture and global color mode fixes.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_group_frames_background","controlId":"menu2.opt.colors.advanced.group.frame.background.color.mode","settingKey":"gf_party.barBgColorMode","prepareKind":"colorsPainterCategory","prepareValue":"group","query":"background color","label":"Background Color"} -->
- 6.510's MapkoSkin appearance selection and visible opacity in the compact picker are included.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.menu.appearance.preset","settingKey":"general.menuAppearancePreset","prepareKind":"","prepareValue":"","query":"menu appearance preset","label":"Menu appearance preset"} -->
- The recent unit-frame drag fixes are included. Dropping a frame preserves its visible position when anchors or UI scale change.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_external_edit_mode","controlId":"menu2.opt.misc.global.setting.blizzard.edit.mode.integration","settingKey":"general.blizzardEditModeIntegration","prepareKind":"","prepareValue":"","query":"show blizzard frames in msuf edit mode","label":"Show Blizzard frames in MSUF Edit Mode"} -->
- The recent mana regeneration tracker, castbar artwork, dependent-frame health fixes and safer compressed profile imports are included.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_textures","controlId":"menu2.opt.castbar.global.textures.castbar.artwork.enabled","settingKey":"general.castbarArtworkEnabled","prepareKind":"","prepareValue":"","query":"castbar artwork","label":"Castbar artwork"} -->

## 7.0-alpha6 - 2026-11-05

### Unit frame positioning

- Fixed unit frames jumping back or moving unexpectedly in Edit Mode, including Suite profiles, clamped frames, moving or unavailable anchors, and UI scale changes.
<!-- msuf-menu-link: none -->
- Fixed saved screen positions for UIParent anchors and preserved frame positions when exiting Edit Mode while dragging.
<!-- msuf-menu-link: none -->

## 7.0-alpha5 - 2026-11-05

### Mana regeneration and castbars

- Added mana regeneration markers with spark and bar display styles, width and opacity controls, and matching menu previews. Five-second-rule and mana-tick indicators are enabled by default on WoW Forever; later manual Off choices are preserved.
<!-- msuf-menu-link: none -->
- Added optional Blizzard-style castbar artwork, a name panel and a bundled fill texture, with matching previews and migration of the previous Suite artwork setting.
<!-- msuf-menu-link: none -->
- Fixed castbar and interrupt-ready cleanup when casts end or frames become inactive.
<!-- msuf-menu-link: none -->

### Search, settings and profiles

- Added an animated loading indicator while settings search is running, including suggestions and the full results page. It respects reduced-motion settings and clears when the search completes or is cancelled.
<!-- msuf-menu-link: none -->
- Expanded mana-regeneration search terms and corrected navigation selection, toggle spacing and power-text setting synchronization.
<!-- msuf-menu-link: none -->
- Fixed malformed compressed profile imports raising errors, while retaining size limits and retained the existing Pet Target, Target of Target and Focus Target health fixes.
<!-- msuf-menu-link: none -->

## 7.0-alpha4 - 2026-11-04

### Unit frames and previews

- Fixed the health bar for Pet Target, Target of Target and Focus Target. These frames now read their own unit's health, and their configured Smooth Fill and Chunked Health Loss apply to health changes.
<!-- msuf-menu-link: none -->
- Fixed the unit frame preview so a rise in sample health no longer hides the loss trail on the first damage step.
<!-- msuf-menu-link: none -->

## 7.0-alpha3 - 2026-11-03

### Resource bars and previews

- Added resource marks based on a selected spell's resource cost, with matching options and previews.
<!-- msuf-menu-link: none -->
- Expanded detached power-bar dimensions and corrected vertical and reversed preview fills.
<!-- msuf-menu-link: none -->
- Improved unit and group preview selection, resizing, layer order, status examples, aura placement and cleanup.
<!-- msuf-menu-link: none -->

### Castbars and interrupt readiness

- Fixed Warlock Spell Lock readiness with Grimoire of Sacrifice and switching back to the Felhunter.
<!-- msuf-menu-link: none -->
- Fixed stale player cast-stop events and channel transitions, and corrected independent focus castbar colors and preview sizing.
<!-- msuf-menu-link: none -->

### Menu, search and compatibility

- Improved search results for scoped settings and dropdown choices, including links that open the correct menu context.
<!-- msuf-menu-link: none -->
- Improved Edit Mode and preview update scheduling, color shortcuts and frame-background updates.
<!-- msuf-menu-link: none -->

## 7.0-alpha2 - 2026-10-31

Test build for Midnight, WoW Forever, Classic Era, TBC and Mists. Please report issues found while trying the new tools and previews.

### Profiles and Edit Mode

- **Profile workbench:** create and restore named restore points, inspect changed settings and their sources, and review imported settings before applying selected changes.
<!-- msuf-menu-link: none -->
- **Display and accessibility tools:** save layouts for your display, try color-vision presets, and inspect why an element is hidden.
<!-- msuf-menu-link: none -->
- **Shared history:** profile restores and undo/redo now include supported Suite settings while preserving profile variant overrides.
<!-- msuf-menu-link: none -->

### Frames, previews and search

- **Animated previews:** group and unit samples follow the live health and power loss effects, with corrected scene ownership, aura samples, level displays and preview cleanup.
<!-- msuf-menu-link: none -->
- **More reliable frames:** settled raid rosters refresh status information correctly; instance scale changes reanchor affected layouts, and failed frame updates remain pending for retry.
<!-- msuf-menu-link: none -->
- **Cast and aura feedback:** improved interrupt-ready updates and cleanup, dispel highlights, and aura effect attachment across supported clients.
<!-- msuf-menu-link: none -->
- **Tooltips and texture layers:** improved Raider.IO information on unit tooltips and added class-color or NPC-type tinting for cosmetic texture layers.
<!-- msuf-menu-link: none -->
- **Find settings more easily:** expanded search coverage for status indicators, dropdown choices, preview controls and Suite-owned settings, with corrected result routing and page context.
<!-- msuf-menu-link: none -->
- **Menu layout:** corrected section bounds, sticky headers, scope selectors, group target editing and profile page selection layouts.
<!-- msuf-menu-link: none -->

### Performance and compatibility

- Reduced repeated aura alpha, portrait, text-layer and interrupt-ready writes when the displayed state is unchanged.
<!-- msuf-menu-link: none -->
- Improved profile snapshot copying, group preview reuse and menu refreshes; updated translations and client-specific load declarations.
<!-- msuf-menu-link: none -->

## 7.0-alpha1 - 2026-10-14

The first alpha of MSUF 7.0 for Midnight, WoW Forever, Classic Era, TBC and Mists.

### Features & changes

- **Many-step undo and redo:** move back and forward through a history of menu edits, including nested settings and scoped changes, instead of keeping only the last change.
<!-- msuf-menu-link: none -->
- **Forever blessing priorities:** choose which Paladin blessings matter most for each class and role in group Buff coverage, with matching configuration and previews.
<!-- msuf-menu-link: none -->

### Bug fixes

- **Group roles:** role overlays repaint after roster changes during combat, and role information is handled safely on clients that restrict it.
<!-- msuf-menu-link: none -->
- **Group names and boss power:** delayed member names now appear when they become available, and boss power bars update correctly when an encounter changes the unit behind a frame.
<!-- msuf-menu-link: none -->
- **Auras:** buff and debuff displays refresh reliably as their contents change, with previews following the same display rules as live frames.
<!-- msuf-menu-link: none -->
- **Castbars:** interrupted or cancelled empower casts now show feedback on the player castbar. Disabled boss and arena castbars hide correctly, and focus castbar settings remain independent of target settings.
<!-- msuf-menu-link: none -->
- **Edit Mode:** typed positions are checked before applying, and dragging, cancelling and reopening Edit Mode keep the frame layout and session state consistent.
<!-- msuf-menu-link: none -->
- **Menu and Suite:** controls and previews refresh the settings they display, and Suite navigation retains the correct tab preparation when opening an MSUF page.
<!-- msuf-menu-link: none -->

### Performance improvements

- **Less to load at startup:** only the client's language pack loads at login, greatly reducing startup bytes. Other menu languages remain available through the optional MidnightSimpleUnitFrames_Locales folder.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_language","controlId":"menu2.opt.misc.global.language.selection","settingKey":"general.menuLocale","prepareKind":"","prepareValue":"","query":"menu language","label":"Menu language"} -->
- **More compact profiles:** profiles are stored with less duplicated data while retaining old profiles and import strings. Downgrading to the 6.50 line preserves your settings losslessly.
<!-- msuf-menu-link: none -->

## 6.510 - 2026-11-07

### Highlights

- Party, Raid and Mythic Raid frames can each use their own health gradient and bar background. Configure the gradient stops, background color mode and whether the background fills the bar or only shows missing health.
<!-- msuf-menu-link: none -->
- WoW Forever swing timers now show draggable bars in Edit Mode. The options preview lets you inspect individual layers, jump to their settings, and see the out-of-range color and opacity for each weapon slot.
<!-- msuf-menu-link: none -->
- Menu appearance presets now apply to the MSUF menu when MapkoSkin is installed. Pick MapkoSkin from the same list to switch back to its look.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.menu.appearance.preset","settingKey":"general.menuAppearancePreset","prepareKind":"","prepareValue":"","query":"menu appearance preset","label":"Menu appearance preset"} -->

### Fixes and polish

- Fixed health bars retaining the old texture after switching away from the Blizzard preset.
<!-- msuf-menu-link: none -->
- Choosing the global health bar color mode now clears preset overrides on individual unit frames, so the chosen mode takes effect immediately.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_appearance","controlId":"menu2.opt.colors.advanced.appearance.bar.mode","settingKey":"general.barMode","prepareKind":"colorsPainterCategory","prepareValue":"unit","query":"bar mode","label":"Bar mode"} -->
- The compact color picker now shows opacity for colors that support it, so you can restore a tint saved at 0% opacity.
<!-- msuf-menu-link: none -->
- Improved the Class Resources preview for alternative mana and player health colors. Refined selected tabs, sidebar markers and window buttons, and made section actions appear when you hover over or focus the header.
<!-- msuf-menu-link: none -->

## 6.50 - 2026-10-13

Stable release of MSUF 6.50 for all supported clients, including Retail WoW 12.1.5.

### Highlights

- **MSUF 6.50 completes the 6.5 line.** It brings 104 new features and changes, 103 bug fixes and 20 performance improvements, including Arena Frames, Pet Target, Slanted Frames and Cosmetic Texture Layers. On WoW 12.1.5 the login greeting sums this up; turn it off under Global > Misc > Show welcome message.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_startup","controlId":"menu2.opt.misc.global.setting.show.welcome.message","settingKey":"general.showWelcomeMessage","prepareKind":"","prepareValue":"","query":"show welcome message","label":"Show welcome message"} -->
- **Arena Frames:** dedicated opponent frames with their own castbars, auras, settings and Edit Mode movers, including preparation, stealth and trinket states. Midnight supports three opponents; TBC and Mists support five.
<!-- msuf-menu-link: {"pageKey":"uf_arena","sectionId":"frame_basics","controlId":"menu2.uf_arena.unit.basics.enabled","settingKey":"arena.enabled","prepareKind":"","prepareValue":"","query":"arena frames enable","label":"Arena Frames"} -->
- **Pet Target:** a separate frame for your pet's target, with independent styling, settings, preview and placement.
<!-- msuf-menu-link: {"pageKey":"uf_pettarget","sectionId":"frame_basics","controlId":"menu2.uf_pettarget.unit.basics.enabled","settingKey":"pettarget.enabled","prepareKind":"","prepareValue":"","query":"pet target enable","label":"Pet Target"} -->
- **Pet Auras:** configurable buff and debuff lanes directly on the Pet frame, plus client-supported Pet XP and Pet Happiness.
<!-- msuf-menu-link: {"pageKey":"uf_pet","sectionId":"auras","controlId":"menu2.uf_pet.auras.unit-workspace.lane.buff.layout.visible","settingKey":"auras3.perUnit.pet.layoutShared.showBuffs","prepareKind":"unitAuraWorkspace","prepareValue":"buff_layout","query":"pet buff aura visible","label":"Pet buff visibility"} -->
- **Slanted Frames:** angular shapes for supported Unit and Group Frames, Power bars, castbars and Class Resources. True Outline and Texture borders now follow both Slanted and Rounded edges, keep the selected outline color, and each frame scope can use its own cut direction.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_slanted","controlId":"menu2.opt.bars.global.slanted.enabled","settingKey":"bars.slantedBarsEnabled","prepareKind":"","prepareValue":"","query":"enable slanted bars","label":"Enable slanted bars"} -->
- **Cosmetic Texture Layering:** decorate each Unit Frame with up to three independent texture layers. Choose textures or supported Blizzard artwork and adjust placement, size, opacity, colors, crop and mirroring, with matching previews.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"texture_layer","controlId":"menu2.uf_player.unit.texture_layer.enabled","settingKey":"player.texLayerEnabled","prepareKind":"unitTextureLayer","prepareValue":"1_setup","query":"enable texture layer","label":"Enable Texture Layer"} -->
- **Unified client support:** one source for Midnight, Classic Era, TBC, Mists and WoW Forever, with client-appropriate settings and runtime behavior.
<!-- msuf-menu-link: none -->

### Group layouts and organisation

- **Name strips:** give group names a separate strip above the health bar, with adjustable height, color and opacity.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"name_bar","controlId":"menu2.gf_layout.group.field.namebarenabled","settingKey":"gf_party.nameBarEnabled","prepareKind":"groupScope","prepareValue":"party","query":"name strip above health bar","label":"Show names on a strip above the health bar"} -->
- **Member target frames:** display group members' targets in a separate block, with independent position and dimensions and an option to include your own target.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"party_targets","controlId":"menu2.gf_layout.group.field.targetsenabled","settingKey":"gf_party.targetsEnabled","prepareKind":"groupScope","prepareValue":"party","query":"member target frames","label":"Member targets"} -->
- **Group Pet frames:** use a separate pet block with its own position, dimensions, columns, text size and pet-count limit.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"group_pets","controlId":"menu2.gf_layout.group.field.petsenabled","settingKey":"gf_raid.petsEnabled","prepareKind":"groupScope","prepareValue":"raid","query":"group pet frames","label":"Pet frames"} -->
- **Healer mana rows:** show a separate mana row for members with the assigned Healer role, with independent placement, size, amount text and text color.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"healer_mana","controlId":"menu2.gf_layout.group.field.healermanaenabled","settingKey":"gf_raid.healerManaEnabled","prepareKind":"groupScope","prepareValue":"raid","query":"healer mana bars","label":"Healer mana bars"} -->
- **Allied boss frames:** display dedicated friendly-boss frames on clients with boss units, optionally restricted to players with the assigned Healer role.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"friendly_bosses","controlId":"menu2.gf_layout.group.field.friendlybossenabled","settingKey":"gf_party.friendlyBossEnabled","prepareKind":"groupScope","prepareValue":"party","query":"allied boss frames","label":"Allied boss frames"} -->
- **Raid-size layouts:** choose manual or group-size scaling and separate width, height, growth, scale and optional position for 1–10, 11–20, 21–25 and 26+ players. Base dimensions remain the fallback.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"scaling","controlId":"menu2.gf_layout.group.field.layouttiersenabled","settingKey":"gf_raid.layoutTiersEnabled","prepareKind":"groupScope","prepareValue":"raid","query":"raid size overrides","label":"Use raid size overrides"} -->
- **Scale related visuals:** indicators, aura icons and tracked buffs can independently scale with frame dimensions. Hidden groups can be excluded from the size calculation.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"scaling","controlId":"menu2.gf_layout.group.field.autoscaleindicatorsonresize","settingKey":"gf_raid.autoScaleIndicatorsOnResize","prepareKind":"groupScope","prepareValue":"raid","query":"scale indicators with frame dimensions","label":"Scale indicators with frame dimensions"} -->
- **Class priority sorting:** drag classes into a preferred order within the configured group and role order. Eligible raid role layouts can sort names alphabetically within roles.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"sorting","controlId":"menu2.gf_layout.group.field.sortclasspriority","settingKey":"gf_raid.sortClassPriority","prepareKind":"groupScope","prepareValue":"raid","query":"class priority sorting","label":"Use class priority"} -->
- **Raid-wide role sorting:** the unified line includes sorting tanks, healers and damage dealers across the whole raid, including supported preserved-group layouts.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"sorting","controlId":"menu2.gf_layout.group.field.sortrolesacrossraid","settingKey":"gf_raid.sortRolesAcrossRaid","prepareKind":"groupScope","prepareValue":"raid","query":"sort roles across entire raid","label":"Sort roles across entire raid"} -->
- **Small-raid organisation:** use Party layout for raids of up to five players, center solo layouts, collapse empty preserved groups and hide groups 5–8 in supported Mythic raids.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"layout_advanced","controlId":"menu2.gf_layout.group.field.smallraidasparty","settingKey":"gf_party.smallRaidAsParty","prepareKind":"groupScope","prepareValue":"party","query":"party layout small raids","label":"Use Party layout for raids up to 5 players"} -->
- **Header switches:** Name strip, Member targets, Pet frames, Allied boss frames, Healer mana bars and Forever Buff coverage can be toggled while their accordion is closed.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"healer_mana","controlId":"menu2.gf_layout.group.field.healermanaenabled","settingKey":"gf_raid.healerManaEnabled","prepareKind":"groupScope","prepareValue":"raid","query":"healer mana bars","label":"Healer mana bars"} -->
- **Healer mana colors:** text color lives under Colors > Group > Healer mana bars and remains available through the section's three-dot shortcut. Existing values are retained, and edits follow the shared Party, Raid and Mythic Raid color behavior.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_group_frames_healer_mana","controlId":"menu2.opt.colors.advanced.group.frame.healer.mana.text.color","settingKey":"gf_party.healerManaTextR","prepareKind":"","prepareValue":"","query":"healer mana text color","label":"Healer mana text color"} -->
- **Threat percentage:** Classic Era, TBC and Forever can show Threat % on supported Target, Focus, Boss, Party and Raid frames; 100% means you have aggro. Group values use your current target. Placement, size, background and low/medium/high colors are adjustable. Party starts enabled in the supplied defaults; Raid is opt-in.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"status_icons","controlId":"menu2.uf_target.unit.status.selected.enabled","settingKey":"target.showThreatIndicator","prepareKind":"unitStatus","prepareValue":"statusThreat","query":"target threat percent","label":"Threat %"} -->
- **Group level text:** Party and Raid can show optional level text with difficulty coloring; it starts disabled.
<!-- msuf-menu-link: {"pageKey":"gf_indicators","sectionId":"sicons","controlId":"menu2.gf_indicators.group.status.selected.enabled","settingKey":"gf_party.levelText","prepareKind":"groupStatus","prepareValue":"party_levelText","query":"group level text","label":"Level Text"} -->

### Unit frames and status information

- **Pet Target:** a complete independent Unit Frame with its own controls, defaults, preview and placement.
<!-- msuf-menu-link: {"pageKey":"uf_pettarget","sectionId":"frame_basics","controlId":"menu2.uf_pettarget.unit.basics.enabled","settingKey":"pettarget.enabled","prepareKind":"","prepareValue":"","query":"pet target enable","label":"Pet Target"} -->
- **Pet information:** configurable buffs and debuffs, client-gated XP and Pet Happiness. Forever uses Blizzard's three happiness atlases when available.
<!-- msuf-menu-link: {"pageKey":"uf_pet","sectionId":"status_icons","controlId":"menu2.uf_pet.unit.status.selected.enabled","settingKey":"pet.showPetHappinessIndicator","prepareKind":"unitStatus","prepareValue":"statusPetHappiness","query":"pet happiness","label":"Pet Happiness"} -->
- **Difficulty-colored levels:** configurable red, orange, white, green and gray bands identify relative difficulty, including unknown levels. Existing per-frame level colors are retained where already selected.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"status_icons","controlId":"menu2.uf_target.unit.status.level.difficulty_color","settingKey":"target.levelIndicatorDifficultyColor","prepareKind":"","prepareValue":"","query":"level difficulty colors","label":"Level Difficulty Colors"} -->
- **Round level badge:** an optional gold-rimmed badge follows the level indicator's position, size and layer, using native artwork or a bundled fallback.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"status_icons","controlId":"menu2.uf_player.unit.status.level.forever_badge","settingKey":"player.levelIndicatorForeverBadge","prepareKind":"unitStatus","prepareValue":"level","query":"round level badge","label":"Round Level Badge"} -->
- **Tagged mobs:** optionally gray names and applicable health-bar colors for mobs tagged by another player.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_unit","controlId":"menu2.opt.colors.advanced.npc.tap.denied.gray","settingKey":"general.tapDeniedGray","prepareKind":"","prepareValue":"","query":"gray out mobs tagged by others","label":"Gray out mobs tagged by others"} -->
- **Classic load conditions:** expose No target and Out of combat and no target where supported.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"load_conditions","controlId":"menu2.uf_player.unit.load_condition.loadcondhidenotarget","settingKey":"player.loadCondHideNoTarget","prepareKind":"","prepareValue":"","query":"hide no target load condition","label":"No target"} -->
- **Forever names:** choose full character name, first name or surname through the Fonts page where the name is readable.
<!-- msuf-menu-link: {"pageKey":"opt_fonts","sectionId":"fonts_name_shortening","controlId":"menu2.opt.fonts.global.name.shortening.character.name.parts","settingKey":"general.characterNameParts","prepareKind":"","prepareValue":"","query":"character names first name surname","label":"Character names (all frames)"} -->
- **Incoming-heal prediction:** supported Classic clients can opt into prediction from all healers; player-only prediction remains the default.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_absorb","controlId":"menu2.opt.bars.global.absorb.heal.prediction.all.healers","settingKey":"general.healPredAllHealers","prepareKind":"barsScope","prepareValue":"shared","query":"include healing from others","label":"Include healing from others"} -->
- **Health and prediction appearance:** the unified line includes independent Full bar or Missing health only backgrounds, configurable color sources and Keep Absorbs + Prediction Visible.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_background","controlId":"menu2.opt.colors.advanced.background.fill.mode","settingKey":"general.barBgFillMode","prepareKind":"","prepareValue":"","query":"background fill missing health only","label":"Background Fill"} -->
- **Text visibility:** the unified line retains independent Name, Health and Power mouseover visibility with fade timing, and injured-only Unit Frame visibility.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"text","controlId":"menu2.uf_player.unit.text.name.mouseover","settingKey":"player.nameTextMouseover","prepareKind":"","prepareValue":"","query":"name text mouseover","label":"Only show on mouseover"} -->

### Shapes, borders, portraits and artwork

- **Slanted scopes:** configure Unit Frames, Group Frames, Power bars, castbars, Class Resources and mouseover surfaces with matching previews.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_slanted","controlId":"menu2.opt.bars.global.slanted.units","settingKey":"bars.slantedUnitFrames","prepareKind":"","prepareValue":"","query":"slanted unit frames","label":"Unit frames"} -->
- **Rounded fallback:** turning off Slanted restores the active Rounded fallback without discarding saved frame styles, including imported profiles.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_rounded","controlId":"menu2.opt.bars.global.rounded.rounded.frames.enabled","settingKey":"bars.roundedFramesEnabled","prepareKind":"","prepareValue":"","query":"rounded frame texture","label":"Rounded frame texture"} -->
- **Styled shaped borders:** True Outline and Texture borders follow rounded corners and slanted edges on Unit and Group Frames, with matching style, color and thickness in previews. Configure them under Bars > Frame Outline.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_outline","controlId":"menu2.opt.bars.global.outline.texture","settingKey":"bars.barOutlineTexture","prepareKind":"barsScope","prepareValue":"shared","query":"frame outline style","label":"Outline style"} -->
- **Frame-shape controls:** configure shapes through Bars. The duplicate shape picker in each unit's Frame Basics section has been removed.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_rounded","controlId":"menu2.opt.bars.global.rounded.rounded.frames.enabled","settingKey":"bars.roundedFramesEnabled","prepareKind":"","prepareValue":"","query":"rounded frame texture","label":"Rounded frame texture"} -->
- **Per-frame cut direction:** Slanted Unit, Group and castbar scopes can follow the shared cut direction or use their own. Bars, castbar and group previews show the chosen cut.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_slanted","controlId":"menu2.opt.bars.global.slanted.direction","settingKey":"bars.slantedBarDirection","prepareKind":"","prepareValue":"","query":"cut direction","label":"Cut direction"} -->
- **Outline colors across shapes:** Texture and True Outline borders use the selected outline color on square, rounded and slanted frames, while active highlights keep their own colors. Set the shared color under Colors > Bar & Prediction Colors > Bar Outline Color.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_bar_colors","controlId":"menu2.opt.colors.advanced.bar.outline.color","settingKey":"general.barOutlineColor","prepareKind":"","prepareValue":"","query":"bar outline color","label":"Bar Outline Color"} -->
- **Texture Layer strata:** layers always draw at their Unit Frame's strata. The ineffective strata choice was replaced by an explanation in the layer settings.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"texture_layer","controlId":"menu2.uf_player.unit.texture_layer.level","settingKey":"player.texLayerLevel","prepareKind":"unitTextureLayer","prepareValue":"1_advanced","query":"texture layer layer","label":"Layer (0-30)"} -->
- **Cosmetic Texture Layers:** up to three decoration slots per Unit Frame, with independent textures, geometry, opacity and layering. Crop, mirror, class-color and health-gradient options support decorative accents, with optional target/combat conditions and matching previews.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"texture_layer","controlId":"menu2.uf_player.unit.texture_layer.enabled","settingKey":"player.texLayerEnabled","prepareKind":"unitTextureLayer","prepareValue":"1_setup","query":"enable texture layer","label":"Enable Texture Layer"} -->
- **Portrait dragons:** Blizzard-style portraits offer elite, rare and boss decorations, with additional placement, size and layering choices.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"portrait","controlId":"menu2.uf_target.unit.portrait.portraitblizzardelite","settingKey":"target.portraitBlizzardElite","prepareKind":"unitPortraitTab","prepareValue":"border","query":"elite rare dragon portrait","label":"Elite and rare dragon"} -->
- **Portrait connector and rim:** add the bottom-right gold connector and suppress a duplicate standalone rim when complete Blizzard frame artwork already includes one.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"portrait","controlId":"menu2.uf_player.unit.portrait.portraitblizzardcorner","settingKey":"player.portraitBlizzardCorner","prepareKind":"unitPortraitTab","prepareValue":"border","query":"portrait gold corner connector","label":"Gold corner connector"} -->
- **Portrait adjustments:** zoom, left-to-right flip, inset-shadow strength and corner direction, with matching per-unit previews.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"portrait","controlId":"menu2.uf_player.unit.portrait.portraitzoom","settingKey":"player.portraitZoom","prepareKind":"","prepareValue":"","query":"portrait zoom","label":"Portrait zoom"} -->
- **Temporary portrait preview:** preview classification artwork on the live portrait; closing the section or entering combat restores the real unit classification.
<!-- msuf-menu-link: none -->
- **Native atlas Texture Layers:** use Blizzard atlases with matching runtime and preview crops and an ordinary texture fallback when the atlas is unavailable.
<!-- msuf-menu-link: none -->
- **Native status artwork:** leader, assistant and combat indicators use matching native art where available and texture fallbacks on older clients.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"status_icons","controlId":"menu2.uf_player.unit.status.selected.enabled","settingKey":"player.showLeaderIcon","prepareKind":"unitStatus","prepareValue":"leader","query":"leader indicator","label":"Leader"} -->
- **Menu appearances:** Classic Glass, Midnight and Midnight Dark are available across supported clients.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.menu.appearance.preset","settingKey":"general.menuAppearancePreset","prepareKind":"","prepareValue":"","query":"menu appearance preset","label":"Menu appearance preset"} -->

### Class Resources and Additional Resources

- **Independent Edit Mode movers:** move Class Resources and detached Player Power together or separately. Inactive resources, including Druid Combo Points outside Cat Form, retain an editable mover.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_display","controlId":"menu2.classpower.advanced.layout.x","settingKey":"bars.classPowerOffsetX","prepareKind":"classPowerWorkspace","prepareValue":"class","query":"class resource x offset","label":"Class Resource X offset"} -->
- **Detached Power geometry:** independent width, height and position controls; Energy bars anchored to Combo Points continue to follow them.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_detached_power","controlId":"menu2.classpower.advanced.detached.power.layout.width","settingKey":"player.detachedPowerBarWidth","prepareKind":"classPowerWorkspace","prepareValue":"power","query":"detached power width","label":"Power width"} -->
- **Full Player-frame width:** Class Resources using Player frame width span the full frame.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_display","controlId":"menu2.classpower.advanced.layout.width.mode","settingKey":"bars.classPowerWidthMode","prepareKind":"classPowerWorkspace","prepareValue":"class","query":"class resource width mode","label":"Width mode"} -->
- **Resource workspace:** direct resource selection, scoped controls, Copy To, Quick Setup and reset actions in one shared workspace.
<!-- msuf-menu-link: none -->
- **Dedicated helper controls:** Additional Resources have their own sections, color shortcuts and runtime-rendered previews.
<!-- msuf-menu-link: none -->
- **Marks and thresholds:** place absolute or percentage marks on Player Power, Class Resource or Alternative Mana; restrict by power type, choose width and color, and change color above or below a threshold.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_resource_marks","controlId":"menu2.classpower.advanced.resource.extras.marks.add","settingKey":"bars.resourceMarks","prepareKind":"classPowerWorkspace","prepareValue":"extras","query":"add resource mark","label":"Add resource mark"} -->
- **Mana spend preview:** show upcoming mana costs. Supported clients also provide regeneration-pause and mana-return helpers.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_resource_extras","controlId":"menu2.classpower.advanced.resource.extras.mana.upcoming.cost","settingKey":"bars.manaUpcomingCost","prepareKind":"classPowerWorkspace","prepareValue":"extras","query":"mana spend preview","label":"Mana spend preview"} -->
- **Midnight resource helpers:** Ignore Pain duration and Arcane window timing, with shared geometry and separate colors.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_resource_pain","controlId":"menu2.classpower.advanced.resource.extras.show.ignore.pain","settingKey":"bars.showIgnorePain","prepareKind":"classPowerWorkspace","prepareValue":"extras","query":"ignore pain duration","label":"Ignore Pain duration"} -->
- **Arcane timing modes:** seconds, global cooldowns or both, with adjustable countdown visibility, warning timing and phase colors.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_resource_arcane","controlId":"menu2.classpower.advanced.resource.extras.arcane.window.text","settingKey":"bars.arcaneWindowText","prepareKind":"classPowerWorkspace","prepareValue":"extras","query":"arcane window text","label":"Arcane window text"} -->
- **Out-of-combat hiding:** optionally hide Player Power together with Class Resource when Hide out of combat is enabled. Edit Mode keeps both visible for placement.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_visibility","controlId":"menu2.classpower.advanced.visibility.sync.player.power.ooc","settingKey":"bars.classPowerSyncPlayerPowerOOC","prepareKind":"classPowerWorkspace","prepareValue":"class","query":"hide player power with class resource","label":"Hide player power with Class Resource"} -->
- **Explicit Mana and Alternative Mana:** client-specific resource selection, placement and text settings remain available alongside the main class resource.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"power_bar","controlId":"menu2.uf_player.unit.power.resource_source","settingKey":"player.playerPowerSource","prepareKind":"","prepareValue":"","query":"mana automatic displayed resource","label":"Displayed resource"} -->
- **Additional resource colors:** helper colors are available under Colors > Additional resource colors.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_resource_extras","controlId":"menu2.colors.advanced.resource.extras.mana.cost.color","settingKey":"bars.manaCostColor","prepareKind":"","prepareValue":"","query":"additional resource colors","label":"Mana spend preview"} -->

### Auras and castbars

- **Pet aura lanes:** configure Pet buffs and debuffs independently on the Pet page.
<!-- msuf-menu-link: {"pageKey":"uf_pet","sectionId":"auras","controlId":"menu2.uf_pet.auras.unit-workspace.lane.buff.layout.visible","settingKey":"auras3.perUnit.pet.layoutShared.showBuffs","prepareKind":"unitAuraWorkspace","prepareValue":"buff_layout","query":"pet buff aura visible","label":"Pet buff visibility"} -->
- **Rank-aware Classic matching:** Era, TBC and Mists can match readable aura names when spell ranks or cast IDs differ from the visible aura ID. Their generated alias catalogs are no longer loaded or packaged.
<!-- msuf-menu-link: none -->
- **Forever aura aliases:** rebuilt the localized spell-name catalog from all eleven build-70009 locale exports and revalidated the curated aura IDs.
<!-- msuf-menu-link: none -->
- **Aura workspaces:** the unified line includes scope-specific ordering and filtering, the curated MSUF Highlights Group Buff filter, custom-priority containers and combat collection in the blacklist workspace.
<!-- msuf-menu-link: {"pageKey":"gf_auras","sectionId":"auras","controlId":"menu2.gf_auras.auras.group-workspace.lane.buff.filters.native.msuf-group-highlights-v1","settingKey":"","prepareKind":"groupAuraWorkspace","prepareValue":"party_buff_filters","query":"msuf highlights buff filter","label":"MSUF Highlights"} -->
- **Native Mainline tooltip options:** aura caster names and spell IDs follow client availability.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_tooltips","controlId":"menu2.opt.misc.global.setting.tooltip.show.aura.caster.names","settingKey":"general.tooltipShowAuraCasterNames","prepareKind":"","prepareValue":"","query":"aura tooltip caster names","label":"Show caster names in aura tooltips"} -->
- **Independent GCD bar:** supported clients can position it separately, with size, opacity, time and spell display, idle-background and combat-only options.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_gcd","controlId":"menu2.opt.castbar.global.gcd.gcd.bar.detached","settingKey":"general.gcdBarDetached","prepareKind":"","prepareValue":"","query":"place gcd bar separately","label":"Place GCD bar separately"} -->
- **Final channel tick:** add a final-tick accent to supported spell-specific Player castbar markers.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_behavior","controlId":"menu2.opt.castbar.global.behavior.castbar.accent.last.tick","settingKey":"general.castbarAccentLastTick","prepareKind":"","prepareValue":"","query":"highlight last channel tick","label":"Highlight last channel tick"} -->
- **Classic channel data:** Era and Forever use rank-specific channel information, with up to fifteen ticks where supported. TBC and Mists retain their existing tables.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_behavior","controlId":"menu2.opt.castbar.global.behavior.castbar.show.channel.ticks","settingKey":"general.castbarShowChannelTicks","prepareKind":"","prepareValue":"","query":"channel tick markers","label":"Spell-specific channel tick markers"} -->
- **Arena castbar configuration:** icon, spell-name and cast-time options apply to supported opponent frames, including all five TBC and Mists slots.
<!-- msuf-menu-link: {"pageKey":"uf_arena","sectionId":"castbar","controlId":"menu2.uf_arena.unit.castbar.feature.msuf2_castbar_icon","settingKey":"general.showArenaCastIcon","prepareKind":"","prepareValue":"","query":"arena castbar icon","label":"Arena castbar icon"} -->
- **Arena PvP trinket:** the enemy PvP trinket has its own Arena page section with show, size, side, offset and layer settings. It appears in the Arena page preview and MSUF Edit Mode, and the arena frame's Edit Mode popup adjusts it directly.
<!-- msuf-menu-link: {"pageKey":"uf_arena","sectionId":"pvp_trinket","controlId":"menu2.uf_arena.unit.trinket.show","settingKey":"arena.showTrinket","prepareKind":"","prepareValue":"","query":"show pvp trinket","label":"Show PvP trinket"} -->
- **Focus Kick:** the unified line includes the option to retain the Focus castbar beside the compact interrupt icon.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_focus_kick","controlId":"menu2.opt.castbar.global.focus.kick.focus.kick.show.castbar","settingKey":"general.focusKickShowCastbar","prepareKind":"","prepareValue":"","query":"show castbar with focus kick icon","label":"Show castbar with Focus Kick icon"} -->
- **Interrupt readiness:** tracks only interrupts the character has learned, including Demonology's Axe Toss through Command Demon. Spells of another specialization and missing pets no longer count as a ready interrupt.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_interrupt_ready","controlId":"menu2.opt.castbar.global.interrupt.ready.kick.ready.show.target","settingKey":"general.kickReadyShowTarget","prepareKind":"","prepareValue":"","query":"show on target castbar","label":"Show on Target castbar"} -->
- **Corner Show when missing:** corner indicators set to Show when missing light up while the aura is missing on Classic clients. Retail and WoW Forever explain why the choice is unavailable there and keep the saved setting.
<!-- msuf-menu-link: {"pageKey":"gf_indicators","sectionId":"ci","controlId":"menu2.gf_indicators.group.corner.editor.mode","settingKey":"","prepareKind":"groupScope","prepareValue":"party","query":"corner indicator show when missing","label":"When"} -->

### WoW Forever Swing Timers and buff coverage

- **Main Hand, Off Hand and Ranged timers:** separate appearance and text controls, fill direction, elapsed or remaining time, custom labels and saved placement.
<!-- msuf-menu-link: {"pageKey":"swingtimers","sectionId":"swing_module","controlId":"menu2.swingtimers.swing.enabled","settingKey":"swingTimers.enabled","prepareKind":"","prepareValue":"","query":"swing timer module","label":"Enable Swing Timer module"} -->
- **Swing helpers:** an off-hand lane inside the main-hand bar, queued-attack cues and reach warnings.
<!-- msuf-menu-link: {"pageKey":"swingtimers","sectionId":"swing_main","controlId":"menu2.swingtimers.swing.main.offhand.lane","settingKey":"swingTimers.main.offhandLane","prepareKind":"","prepareValue":"","query":"off-hand lane main-hand bar","label":"Show the off-hand timer as a lane in the main-hand bar"} -->
- **Swing preview and transfer:** embedded menu preview, drag placement and category-based Copy To. Disabling the module restores Blizzard's previous swing-bar visibility.
<!-- msuf-menu-link: {"pageKey":"swingtimers","sectionId":"swing_module","controlId":"menu2.swingtimers.swing.enabled","settingKey":"swingTimers.enabled","prepareKind":"","prepareValue":"","query":"swing timer module","label":"Enable Swing Timer module"} -->
- **Group buff coverage:** check selected Mark of the Wild, Thorns, Arcane Intellect, Paladin blessings, Fortitude and Divine Spirit buffs against available group providers.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"buff_coverage","controlId":"menu2.gf_layout.group.field.buffcoverageenabled","settingKey":"gf_party.buffCoverageEnabled","prepareKind":"groupScope","prepareValue":"party","query":"buff coverage icons","label":"Show buff coverage icons"} -->
- **Buff reminder rules:** optional glow, tank-only Thorns and mana-user rules for Intellect and Spirit.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"buff_coverage","controlId":"menu2.gf_layout.group.field.buffcoverageglow","settingKey":"gf_party.buffCoverageGlow","prepareKind":"groupScope","prepareValue":"party","query":"buff coverage glow missing icons","label":"Glow missing icons"} -->
- **Restricted-state visibility:** coverage icons hide in restricted states by default. The optional combat-display mode retains known coverage where fresh aura data is unavailable.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"buff_coverage","controlId":"menu2.gf_layout.group.field.buffcoveragecombat","settingKey":"gf_party.buffCoverageCombat","prepareKind":"groupScope","prepareValue":"party","query":"buff coverage keep showing during combat","label":"Keep showing during combat"} -->

### Profiles and transfer

- **Profile variants:** override selected settings and layouts for specializations, locations or a hotkey while retaining the base profile. Variants have recording controls, conditions, priority, field selection and import/export.
<!-- msuf-menu-link: none -->
- **Selected Unit Frame export and import:** transfer supported Player, Target, Target of Target, Pet, Focus, Focus Target, Boss and Arena selections. Each selection carries its own settings, auras and castbar.
<!-- msuf-menu-link: none -->
- **Scoped imports:** apply selected frames to the current or a new profile while preserving other frames and shared settings. Inherited appearance follows the receiving profile.
<!-- msuf-menu-link: none -->
- **Selection validation:** empty selections, unsupported frames and settings outside the selected scope are rejected. Full-profile and category transfers retain their formats.
<!-- msuf-menu-link: none -->
- **Client-aware defaults:** fresh installs, new profiles and resets use the factory layout, with revised power bars, separate Alternative Mana placement, compact raid geometry and updated text/aura positions.
<!-- msuf-menu-link: none -->
- **Factory visual settings:** updated Slug font rendering, Focus/Target-of-Target placement and Pet transparency. Factory castbars fill left to right, the cleanse border uses Dispellable by group, and Target buffs/debuffs share one line. Existing profiles retain their chosen settings.
<!-- msuf-menu-link: none -->
- **Forever factory layout:** a dedicated client layout with revised Unit Frame defaults and 80% health-fill opacity.
<!-- msuf-menu-link: none -->
- **Section Copy To:** includes supported portrait connector, rim, level badge, atlas, text mouseover, clickable portrait, chunked fill and prediction-opacity settings. Unavailable destinations are marked or filtered.
<!-- msuf-menu-link: none -->
- **Supported profile formats:** the unified line retains MSUF 6.x profiles and their supported Wago envelope. Pre-6.0 conversion and its import controls were retired during the alpha series.
<!-- msuf-menu-link: none -->

### Menu, search and controller controls

- Section headers provide their feature switch, summary and three-dot actions for reset and Copy To.
<!-- msuf-menu-link: none -->
- Disabled frame scopes dim their settings while keeping frame selection and previews usable.
<!-- msuf-menu-link: none -->
- Clearer navigation, section labels, help text and explanations for unavailable controls; menu clicks and hover use consistent accent styling.
<!-- msuf-menu-link: none -->
- Search follows client capabilities and preserves field edits.
<!-- msuf-menu-link: none -->
- **Conversational search:** natural task phrasing in English and German, such as "make my target health numbers bigger", routes to the matching page or setting.
<!-- msuf-menu-link: none -->
- **Search greeting:** the Dashboard search card greets you by name for the time of day: morning, midday, afternoon, evening or night.
<!-- msuf-menu-link: none -->
- Updated menu and Edit Mode labels, prompts, tooltips, status text, history, chat messages and placeholders across all twelve supported locales.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_language","controlId":"menu2.opt.misc.global.language.selection","settingKey":"general.menuLocale","prepareKind":"","prepareValue":"","query":"menu language","label":"Menu language"} -->
- Typed HEX colors commit on Enter through the shared color-picker apply path.
<!-- msuf-menu-link: none -->
- Blizzard Micro Menu and Bags controls expose horizontal and vertical orientation where the client provides it.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_external_edit_mode","controlId":"menu2.opt.misc.global.setting.blizzard.edit.mode.integration","settingKey":"general.blizzardEditModeIntegration","prepareKind":"","prepareValue":"","query":"blizzard frames msuf edit mode","label":"Show Blizzard frames in MSUF Edit Mode"} -->
- Blizzard Damage Meter appearance settings changed in MSUF Edit Mode are saved and apply after a UI reload; width and height still apply at once.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_external_edit_mode","controlId":"menu2.opt.misc.global.setting.blizzard.edit.mode.integration","settingKey":"general.blizzardEditModeIntegration","prepareKind":"","prepareValue":"","query":"blizzard frames msuf edit mode","label":"Show Blizzard frames in MSUF Edit Mode"} -->
- Compatible MSUF Suite windows integrate with MSUF profiles, fonts, anchors, menu controls and controller navigation. External Edit Mode elements can open their settings popup centered.
<!-- msuf-menu-link: none -->
- Forever controller controls cover D-pad focus, confirm/cancel, dropdowns, anchors, search and switching MSUF windows.
<!-- msuf-menu-link: none -->
- The on-screen keyboard supports text and exact numeric entry. Controller actions include slider adjustment, preview and Edit Mode nudges, and supported Undo/Redo.
<!-- msuf-menu-link: none -->
- Localized button hints, focus highlights and haptic feedback accompany supported controller actions. Navigation releases input in combat and while Blizzard panels own it.
<!-- msuf-menu-link: none -->

### Client Support & Packaging

- **Supported client paths:** Midnight 12.0.7/12.1.0/12.1.5, Classic Era 1.15.9, TBC 2.5.6, Mists 5.5.4 and WoW Forever 1.60.1 through the Mainline manifest and Interface 16001.
<!-- msuf-menu-link: none -->
- The package contains the **core addon and load-on-demand Options addon**.
<!-- msuf-menu-link: none -->
- The in-game Assistant is retired and no longer shipped. Its saved chat data is removed once and excluded from profile transfers. For a manual update, remove any old `MidnightSimpleUnitFrames_Assistant` folder from `Interface/AddOns`.
<!-- msuf-menu-link: none -->
- WoW Forever is detected through its client marker, including the dedicated project identifier present in build 70170. Unknown clients retain a guarded fallback.
<!-- msuf-menu-link: none -->
- Every client runs version 6.50: Midnight, WoW Forever, Classic Era, TBC and Mists. `/msuf clientinfo` reports the detected client and addon version for bug reports.
<!-- msuf-menu-link: none -->
- Menus and search hide unavailable controls, including unsupported Arena Frames, Empowered Casts, pet information and Cooldown Manager anchors. Forever group choices are limited to Party and Raid.
<!-- msuf-menu-link: none -->
- Retail 12.1.5 uses the supported native aura, scheduling and pixel-rounding paths; older Mainline versions retain their compatible fallbacks.
<!-- msuf-menu-link: none -->
- Validated against Blizzard's 12.1.5 interface source (build 70077) and WoW Forever build 70291, including the reworked Forever combo point frame.
<!-- msuf-menu-link: none -->
- Mainline core and Options appear in the MSUF category in the AddOn list; version labels follow the current game type.
<!-- msuf-menu-link: none -->
- Added Forever game-version targeting and Wago publishing support to the release pipeline, with expanded startup, menu-index, locale and package validation.
<!-- msuf-menu-link: none -->
- The Forever menu title follows the detected client. Classic Glass, initially Forever-specific, is available alongside Midnight and Midnight Dark across supported clients.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.menu.appearance.preset","settingKey":"general.menuAppearancePreset","prepareKind":"","prepareValue":"","query":"menu appearance preset","label":"Menu appearance preset"} -->

### Bug Fixes - Group frames and secure layouts

- Fixed group layout changes at combat entry, preserved layout capacity and role ordering for members joining during combat, and returned previewed groups to their live headers.
- Fixed small-raid Party layouts, class-priority identity reads, filters, extra-block names and housing visibility, including consistent dead/offline backgrounds.
- Newly created group and Pet buttons retain click handling and pixel alignment in combat.
- Member target frames refresh when compound unit tokens receive no native unit event.
- Healer mana rows and allied boss frames repaint when a unit token is reassigned; healer mana text receives its font before its first update.
- Raid Manager expanded state survives settings reapplication. Hidden mode leaves its toggles click-through; Forever's gamepad-opened manager stays visible with its panel and closes with it.
- Classic and Forever members without an assigned role retain their power bar when enabled for any role, while explicit role filters still apply.
- Fixed roster-slot aura rebinding, preserved subgroup geometry, configured columns, role sorting and world-entry refreshes in the unified client line.
- Fixed disappearing Forever Party, Raid and Priority frames during secure group setup. Updated initialization follows Blizzard's repaired load order.
- Saved negative-heal-absorb overrides remain consistent across group layouts and logins. Group sorting, previews and Edit Mode use the same layout settings.
- Party and Raid bar and background textures chosen on the Bars page apply after Copy To. Turning Custom settings off or resetting the scope returns the frames to the shared texture.

### Bug Fixes - Auras and indicators

- **Removed the baked-in Blizzard icon border (#159):** runtime icons, reminders and menu/Edit Mode previews share a minimum crop while preserving stronger configured zoom.
- Classic aura lanes honor all nine anchors, the menu layer range, Player-first sorting and the correct Pet overrides.
- Combat-only filters refresh at the combat transition; AUTO dispel symbols follow the frame's strata.
- Custom auras compile on supported Classic Arena Frames. Classic Edit Mode retains click forwarding and avoids rewiring sealed native aura buttons.
- Fixed aura refreshes after profile switches, resets, imports, specialization changes and roster-slot changes.
- Fixed Friendly, Enemy and Both conditions on Classic cleanse borders, permanent-aura rules, faction updates and sorting agreement between lanes and custom containers.
- Era dispel scans retain the HARMFUL|RAID filter. Untouched sparse factory aura layouts from Alpha 18 through Beta 3 are repaired while customized aura owners are preserved.
- Filtered-out auras can reappear. Failed or interrupted full refreshes recover instead of leaving later updates stuck or half-merged.
- Shaped dispel borders use the actual debuff color. Missing Classic atlases use bundled symbol artwork, and disabled symbols clear immediately.
- Classic menus hide unsupported Pandemic-only options and show correct client-specific search entries.
- Aura icons allow clicks through to their unit frame.
- Rounded highlight borders retain their thickness and state; group highlight detection remains available when aura icons are disabled.
- Classic Custom Priority containers sort by the dragged priority order, and turning off a group lane's cooldown text no longer removes its cooldown swipe.
- Classic blacklist presets hide every rank of their spells, and the Purge border lights from real aura data.
- Custom containers set to Only mine no longer hide other casters' copies from the regular buff and debuff lanes.
- Custom Priority containers apply their filters and Max icons, and binding an item to a tracked Buff Reminder spell applies immediately.
- The aura Name Overlay follows target, focus and roster changes; while auras are restricted it updates once the restriction ends.
- Entering combat with the Boss or Arena page open removes the preview aura icons and restores the real boss and arena auras.

### Bug Fixes - Class Resources, power and status

- Class Resource settings apply after saved profiles load and stay synchronized with variants and page resets.
- Fixed explicit Mana selection and Alternative Mana overlap; classes without a mana pool no longer inherit an unusable Alternative Mana bar.
- Class resources refresh after death and resurrection. Mists Monk Chi updates after settings changes.
- Resource maxima trigger required layout changes; Stagger colors, Ironfur and aura-count visibility repaint correctly.
- Mists Burning Embers use the unmodified maximum; Affliction shards use the supported spell gate. Midnight Affliction/Demonology prediction receives cast events.
- Mists Death Knight runes use their rune-type colors unless an explicit override is selected. Combo Points and aura-based resources refresh correctly.
- Eclipse respects its text mode and removes auras that end early. Player Power regains its color after Eclipse.
- Alternative Mana returns after Edit Mode, and disabling the secondary Player HP module hides its bar.
- Resource marks use the displayed resource's range, remain above pips and handle restricted power percentages through the supported native path.
- Hidden Class Resources and detached Power keep their Edit Mode movers; attached bars retain their maintained anchor while the visible resource is inactive.
- AFK timers resume after combat, and death state updates on direct health ticks.
- Unit tooltips display available AFK/DND flags. Inline target-of-target text follows the visible edge of the name glyphs.
- Native managed class-resource bars retain Blizzard lifecycle handling while their visuals are concealed. Totem takeover restores only the frame-position flag owned by MSUF.
- Mists Balance Eclipse colors apply. Mists specialization profiles, per-spec crosshair spells, the Monk totem preview and specialization tooltips read the client's specialization.
- Class Resources > Reset selected also resets Additional Resource settings whose sections were never opened.
- The AFK Timer works without AFK Text. Power text with maximum values and frame transparency stay error-free when the client restricts those values.

### Bug Fixes - Castbars and Arena Frames

- Arena bars honor Show icon, Spell name and Cast time, with corrected time-text positioning in runtime and previews.
- Castbar movers follow bars after they move, and font updates preserve cast-target class colors.
- Interrupt feedback follows the displayed cast, including late interruption events and successive rapid interrupts.
- The Interrupt Ready indicator considers all available interrupts with client-appropriate spell lists. Classic has a cooldown fallback, and the ready border retains its color after rebuilding.
- Castbar fill direction and countdown mode work together.
- TBC and Mists width matching and portrait previews include all five Arena opponents. Their castbars retain a native event frame when the shared event bus declines a subscription, and all three text regions clear their font cache after a font change.
- Arena power text refreshes when a slot binds to a different opponent, including Solo Shuffle rounds.
- Arena and Boss bars share consistent frame lifecycle handling, restore native text when needed and refresh outlines and cooldown state.
- Native managed castbars retain Blizzard lifecycle handling while MSUF conceals their visuals.
- Restricted cast, duration, swing, aura, health and power values follow supported native formatting and rendering paths.
- Target and focus changes clear the previous cast's not-interruptible tint, and the castbar glow no longer repaints non-interruptible casts.
- Interrupted player channels show their Interrupted feedback; the Focus interrupt tracker shows its kick confirmation and repaints with the Unavailable cast fill style.
- Talented Disintegrate shows all channel ticks. Castbar glow stays inside rounded and slanted castbars, and castbars and the totem preview handle restricted frame strata.
- Handing the player castbar back to Blizzard no longer leaves Blizzard's castbar tainted.

### Bug Fixes - Shapes, portraits and prediction

- Rounded borders and masks retain the selected shape; imported Slanted styles use the current Rounded fallback when Slanted is disabled.
- Styled shaped borders and previews retain matching style, color and thickness.
- Fixed portrait rim/mask alignment, direction, zoom, foreground opacity and layering after native refreshes. Atlas artwork retains its full image and flip direction.
- Status badges and level numbers remain within native overlay limits for imported high layer values. Disabling Level also removes its fallback badge ring.
- Missing-health backgrounds no longer show a fully reversed bar at full health; rounded health backgrounds retain their intended opacity in instanced combat.
- Global font and texture changes preserve frame opacity and update affected text. Protected prediction values retain their over-absorb glow.
- Unit frames recover after instance or housing visibility changes, resume event routes and refresh stance text. Portrait variants update without a reload.
- Previews retain their layer choices, fit dropdown chips inside their panels and keep Class Resource geometry aligned with the live bar.
- Fixed black Forever preview backgrounds, with scene fallbacks on other clients. Classic previews render power gradients and the Class Resource text layer; Mists Boss previews include the boss-target marker.
- Font previews and the related default-setting inconsistencies are corrected.
- Scoped outline colors enable their override even when the color matches the shared value. The Basics section reset also clears an older per-frame shape.
- Unit previews place detached castbars correctly and translate their placeholder names.

### Bug Fixes - Profiles, imports and resets

- Malformed imports are staged and validated before profile creation or switching and cannot overwrite the active profile.
- Oversized compressed imports are rejected before inflation. Forever factory profiles decode their compressed CBOR format correctly.
- Missing imported fonts fall back safely, and imports validate fonts through the font registry. Incomplete startup font values no longer abort the menu or Edit Mode.
- First login and profile resets apply the factory profile instead of code defaults, including Focus Target.
- `/msuf reset` restores factory dimensions, positions, layout and text visibility. `/msuf profile <name>` saves the current settings.
- Imports preserve dispel-migration stamps and supported numeric spell IDs; variants retain the resource-extra keys needed to represent removals.
- A Blizzard Edit Mode snapshot is imported only when its import option is selected.
- Selected-frame aura imports avoid full-profile resets and repair defaults on a private copy before applying the selected settings.
- Profile deletion reassigns characters to Default or the alphabetically first remaining profile, rather than depending on table order.
- Profile names remain as typed. Scale history, dropdown alignment and page refreshes remain consistent across profile changes. Copy To preserves supported font, texture, gradient and status settings.
- Page resets retain Undo. Edit Mode Cancel and Undo cannot write an earlier profile's edits into a newly selected profile; history remains bounded for large profiles.
- New/reset Forever profiles follow the intended disabled global-scale default while preserving explicitly enabled settings, including changes made immediately after reset.
- Profile switches re-apply gameplay overlays, unit tooltip visibility and highlights, and keep aura tooltip options that MSUF did not set.
- Upgrades keep per-frame dispel overlay and symbol options that were turned off. Archived pre-6.0 profiles with the same name are kept under numbered names.
- Unit Frame imports no longer replace Gameplay and Color settings, and Selected Unit Frame transfers no longer carry the shared Cast Target Name Color.
- `/msuf default confirm` resets the profile named in its warning, and a color picker left open across a profile switch no longer writes into the new profile.

### Bug Fixes - Menu, search, Edit Mode and integrations

- Fixed exact-search targets, Unicode normalization, field-edit preservation and refreshes of visible pages without rebuilding unaffected pages.
- Fixed Class Resource card containment, left-aligned titles, spacing and preview fit on narrow windows, plus Group Anchor/class-priority wrapped text and Portrait/Healer mana spacing.
- Section switch labels toggle their feature; disabled frame scopes keep navigation and previews usable.
- Edit Mode Cancel discards unfinished text edits before restoration. Supported drag positions survive combat interruptions, and history commits defer safely through combat entry.
- Configuration and focus-preview keyboard input stop at combat entry. ConsolePort Game Menu movement and resizing wait until combat ends.
- Fixed preview lifecycle and animation behavior, including resource movement staying within Edit Mode and shared runtime/preview geometry.
- Cooldown Manager anchors are offered and applied only when supported; imported unsupported anchors fall back to the normal global anchor.
- Hiding Blizzard's TargetFrame also stops the hidden Forever ComboFrame from updating.
- Fixed repeated Forever welcome/tour prompts and analytics initialization writing to the wrong global.
- Corrected malformed Classic AddOn-list title colors that displayed a stray letter. Pet Happiness is labeled correctly on every supported client.
- Unknown clients no longer offer unsupported Arena Frames; the guarded Mainline diagnostic requests `/msuf clientinfo` where needed.
- Edit Mode Cancel All restores setter-driven options such as the minimap icon and frame scale. Selecting another element closes the aura popup so nudges move the selected element.
- Search results for out-of-combat fading open the matching tab. Classic Era no longer offers a Focus anchor for the Combat Timer or group layouts, and controls without Blizzard counterparts explain why.
- The Combat Timer starts on the first second of combat. The combat crosshair follows the personal nameplate and keeps its centered anchor when the nameplate height is restricted.
- Unit tooltips show the faction in the client's language. WoW Forever's Gamepad UI no longer opens a hidden buff bar, and changing Damage Meter settings no longer leaves Blizzard's meter tainted.
- Guided Setup hints, aura filter labels, Ready Check, Crowd Control and Russian terms are translated in every supported language; counts in the Priority and Layer overviews use whole translated sentences.

### Performance

- Hidden Unit Frames suspend their event routes until shown again.
- Unrelated power events skip resource-text work; thresholds share a resource read, and Mists rune types refresh on their native event.
- Aura sorting runs only when the selected sort mode and changed timing require it. Icon layout and shaped dispel geometry are reapplied only when their inputs change.
- Aura containers are reused after retirement. Compatible group-aura previews share compiled configuration across rows.
- Styled borders reuse textures and layout. Combat color updates avoid rebuilding border geometry.
- Changing the Frame Outline style refreshes only the affected borders, and border event updates reuse prepared artwork.
- Aura font changes reuse existing aura containers, and Classic Only mine lanes compact stale arrival entries.
- Closed menu sections defer controls and decoration. Repeated header layout and owned-button skin work reuse existing state.
- Cold search indexes build in short menu-task slices; exact searches retain synchronous results and prepare required lazy sections.
- Options, aura workspaces and search reuse existing page state. Color previews avoid duplicate render requests and preserve staged construction.
- Aura-resource and cast-expiry paths avoid per-event closures; shared aura countdown drivers stop when idle.
- Arena castbar geometry is checked per style change, and the Mists trinket fallback stays off unrelated combat logs.
- Completed pixel-layout setup is reused. Zoning avoids duplicate raid-header rebuilds.
- Native Mainline scheduling coalesces keyed delayed work where supported; older clients keep compatible event-driven timer fallbacks.
- Health gradients, backgrounds, protected text, prediction and aura-name fallback paths include the shared runtime's sample reuse, cached writers and bounded refresh work.
- Version information is read once at load instead of on each display or analytics pass.
- Shared client, defaults, aura, castbar and group owners reduce duplicated implementations while retaining client-specific behavior.
- Opening Options from the Game Menu shares the keybind's deferred first-load boundary, reducing first-open script-time pressure.
- Shared target-based Combo Point handling covers Classic and Forever; client defaults, Class Resources and previews use consolidated owners.
- Preview animation, factory-profile decoding and search avoid repeated work.

## 6.5-beta20 - 2026-10-10

Release candidate for MSUF 6.50, including the latest menu, preview, portrait and group-control fixes.

### Highlights

- **MSUF 6.50 completes the 6.5 line.** It brings 104 new features and changes, 103 bug fixes and 20 performance improvements, including Arena Frames, Pet Target, Slanted Frames and Cosmetic Texture Layers. On WoW 12.1.5 the login greeting sums this up; turn it off under Global > Misc > Show welcome message.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_startup","controlId":"menu2.opt.misc.global.setting.show.welcome.message","settingKey":"general.showWelcomeMessage","prepareKind":"","prepareValue":"","query":"show welcome message","label":"Show welcome message"} -->
- **Arena Frames:** dedicated opponent frames with their own castbars, auras, settings and Edit Mode movers, including preparation, stealth and trinket states. Midnight supports three opponents; TBC and Mists support five.
<!-- msuf-menu-link: {"pageKey":"uf_arena","sectionId":"frame_basics","controlId":"menu2.uf_arena.unit.basics.enabled","settingKey":"arena.enabled","prepareKind":"","prepareValue":"","query":"arena frames enable","label":"Arena Frames"} -->
- **Pet Target:** a separate frame for your pet's target, with independent styling, settings, preview and placement.
<!-- msuf-menu-link: {"pageKey":"uf_pettarget","sectionId":"frame_basics","controlId":"menu2.uf_pettarget.unit.basics.enabled","settingKey":"pettarget.enabled","prepareKind":"","prepareValue":"","query":"pet target enable","label":"Pet Target"} -->
- **Pet Auras:** configurable buff and debuff lanes directly on the Pet frame, plus client-supported Pet XP and Pet Happiness.
<!-- msuf-menu-link: {"pageKey":"uf_pet","sectionId":"auras","controlId":"menu2.uf_pet.auras.unit-workspace.lane.buff.layout.visible","settingKey":"auras3.perUnit.pet.layoutShared.showBuffs","prepareKind":"unitAuraWorkspace","prepareValue":"buff_layout","query":"pet buff aura visible","label":"Pet buff visibility"} -->
- **Slanted Frames:** angular shapes for supported Unit and Group Frames, Power bars, castbars and Class Resources. True Outline and Texture borders now follow both Slanted and Rounded edges, keep the selected outline color, and each frame scope can use its own cut direction.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_slanted","controlId":"menu2.opt.bars.global.slanted.enabled","settingKey":"bars.slantedBarsEnabled","prepareKind":"","prepareValue":"","query":"enable slanted bars","label":"Enable slanted bars"} -->
- **Cosmetic Texture Layering:** decorate each Unit Frame with up to three independent texture layers. Choose textures or supported Blizzard artwork and adjust placement, size, opacity, colors, crop and mirroring, with matching previews.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"texture_layer","controlId":"menu2.uf_player.unit.texture_layer.enabled","settingKey":"player.texLayerEnabled","prepareKind":"unitTextureLayer","prepareValue":"1_setup","query":"enable texture layer","label":"Enable Texture Layer"} -->
- **Unified client support:** one source for Midnight, Classic Era, TBC, Mists and WoW Forever, with client-appropriate settings and runtime behavior.
<!-- msuf-menu-link: none -->

### Group layouts and organisation

- **Name strips:** give group names a separate strip above the health bar, with adjustable height, color and opacity.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"name_bar","controlId":"menu2.gf_layout.group.field.namebarenabled","settingKey":"gf_party.nameBarEnabled","prepareKind":"groupScope","prepareValue":"party","query":"name strip above health bar","label":"Show names on a strip above the health bar"} -->
- **Member target frames:** display group members' targets in a separate block, with independent position and dimensions and an option to include your own target.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"party_targets","controlId":"menu2.gf_layout.group.field.targetsenabled","settingKey":"gf_party.targetsEnabled","prepareKind":"groupScope","prepareValue":"party","query":"member target frames","label":"Member targets"} -->
- **Group Pet frames:** use a separate pet block with its own position, dimensions, columns, text size and pet-count limit.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"group_pets","controlId":"menu2.gf_layout.group.field.petsenabled","settingKey":"gf_raid.petsEnabled","prepareKind":"groupScope","prepareValue":"raid","query":"group pet frames","label":"Pet frames"} -->
- **Healer mana rows:** show a separate mana row for members with the assigned Healer role, with independent placement, size, amount text and text color.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"healer_mana","controlId":"menu2.gf_layout.group.field.healermanaenabled","settingKey":"gf_raid.healerManaEnabled","prepareKind":"groupScope","prepareValue":"raid","query":"healer mana bars","label":"Healer mana bars"} -->
- **Allied boss frames:** display dedicated friendly-boss frames on clients with boss units, optionally restricted to players with the assigned Healer role.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"friendly_bosses","controlId":"menu2.gf_layout.group.field.friendlybossenabled","settingKey":"gf_party.friendlyBossEnabled","prepareKind":"groupScope","prepareValue":"party","query":"allied boss frames","label":"Allied boss frames"} -->
- **Raid-size layouts:** choose manual or group-size scaling and separate width, height, growth, scale and optional position for 1–10, 11–20, 21–25 and 26+ players. Base dimensions remain the fallback.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"scaling","controlId":"menu2.gf_layout.group.field.layouttiersenabled","settingKey":"gf_raid.layoutTiersEnabled","prepareKind":"groupScope","prepareValue":"raid","query":"raid size overrides","label":"Use raid size overrides"} -->
- **Scale related visuals:** indicators, aura icons and tracked buffs can independently scale with frame dimensions. Hidden groups can be excluded from the size calculation.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"scaling","controlId":"menu2.gf_layout.group.field.autoscaleindicatorsonresize","settingKey":"gf_raid.autoScaleIndicatorsOnResize","prepareKind":"groupScope","prepareValue":"raid","query":"scale indicators with frame dimensions","label":"Scale indicators with frame dimensions"} -->
- **Class priority sorting:** drag classes into a preferred order within the configured group and role order. Eligible raid role layouts can sort names alphabetically within roles.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"sorting","controlId":"menu2.gf_layout.group.field.sortclasspriority","settingKey":"gf_raid.sortClassPriority","prepareKind":"groupScope","prepareValue":"raid","query":"class priority sorting","label":"Use class priority"} -->
- **Raid-wide role sorting:** the unified line includes sorting tanks, healers and damage dealers across the whole raid, including supported preserved-group layouts.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"sorting","controlId":"menu2.gf_layout.group.field.sortrolesacrossraid","settingKey":"gf_raid.sortRolesAcrossRaid","prepareKind":"groupScope","prepareValue":"raid","query":"sort roles across entire raid","label":"Sort roles across entire raid"} -->
- **Small-raid organisation:** use Party layout for raids of up to five players, center solo layouts, collapse empty preserved groups and hide groups 5–8 in supported Mythic raids.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"layout_advanced","controlId":"menu2.gf_layout.group.field.smallraidasparty","settingKey":"gf_party.smallRaidAsParty","prepareKind":"groupScope","prepareValue":"party","query":"party layout small raids","label":"Use Party layout for raids up to 5 players"} -->
- **Header switches:** Name strip, Member targets, Pet frames, Allied boss frames, Healer mana bars and Forever Buff coverage can be toggled while their accordion is closed.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"healer_mana","controlId":"menu2.gf_layout.group.field.healermanaenabled","settingKey":"gf_raid.healerManaEnabled","prepareKind":"groupScope","prepareValue":"raid","query":"healer mana bars","label":"Healer mana bars"} -->
- **Healer mana colors:** text color lives under Colors > Group > Healer mana bars and remains available through the section's three-dot shortcut. Existing values are retained, and edits follow the shared Party, Raid and Mythic Raid color behavior.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_group_frames_healer_mana","controlId":"menu2.opt.colors.advanced.group.frame.healer.mana.text.color","settingKey":"gf_party.healerManaTextR","prepareKind":"","prepareValue":"","query":"healer mana text color","label":"Healer mana text color"} -->
- **Threat percentage:** Classic Era, TBC and Forever can show Threat % on supported Target, Focus, Boss, Party and Raid frames; 100% means you have aggro. Group values use your current target. Placement, size, background and low/medium/high colors are adjustable. Party starts enabled in the supplied defaults; Raid is opt-in.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"status_icons","controlId":"menu2.uf_target.unit.status.selected.enabled","settingKey":"target.showThreatIndicator","prepareKind":"unitStatus","prepareValue":"statusThreat","query":"target threat percent","label":"Threat %"} -->
- **Group level text:** Party and Raid can show optional level text with difficulty coloring; it starts disabled.
<!-- msuf-menu-link: {"pageKey":"gf_indicators","sectionId":"sicons","controlId":"menu2.gf_indicators.group.status.selected.enabled","settingKey":"gf_party.levelText","prepareKind":"groupStatus","prepareValue":"party_levelText","query":"group level text","label":"Level Text"} -->

### Unit frames and status information

- **Pet Target:** a complete independent Unit Frame with its own controls, defaults, preview and placement.
<!-- msuf-menu-link: {"pageKey":"uf_pettarget","sectionId":"frame_basics","controlId":"menu2.uf_pettarget.unit.basics.enabled","settingKey":"pettarget.enabled","prepareKind":"","prepareValue":"","query":"pet target enable","label":"Pet Target"} -->
- **Pet information:** configurable buffs and debuffs, client-gated XP and Pet Happiness. Forever uses Blizzard's three happiness atlases when available.
<!-- msuf-menu-link: {"pageKey":"uf_pet","sectionId":"status_icons","controlId":"menu2.uf_pet.unit.status.selected.enabled","settingKey":"pet.showPetHappinessIndicator","prepareKind":"unitStatus","prepareValue":"statusPetHappiness","query":"pet happiness","label":"Pet Happiness"} -->
- **Difficulty-colored levels:** configurable red, orange, white, green and gray bands identify relative difficulty, including unknown levels. Existing per-frame level colors are retained where already selected.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"status_icons","controlId":"menu2.uf_target.unit.status.level.difficulty_color","settingKey":"target.levelIndicatorDifficultyColor","prepareKind":"","prepareValue":"","query":"level difficulty colors","label":"Level Difficulty Colors"} -->
- **Round level badge:** an optional gold-rimmed badge follows the level indicator's position, size and layer, using native artwork or a bundled fallback.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"status_icons","controlId":"menu2.uf_player.unit.status.level.forever_badge","settingKey":"player.levelIndicatorForeverBadge","prepareKind":"unitStatus","prepareValue":"level","query":"round level badge","label":"Round Level Badge"} -->
- **Tagged mobs:** optionally gray names and applicable health-bar colors for mobs tagged by another player.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_unit","controlId":"menu2.opt.colors.advanced.npc.tap.denied.gray","settingKey":"general.tapDeniedGray","prepareKind":"","prepareValue":"","query":"gray out mobs tagged by others","label":"Gray out mobs tagged by others"} -->
- **Classic load conditions:** expose No target and Out of combat and no target where supported.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"load_conditions","controlId":"menu2.uf_player.unit.load_condition.loadcondhidenotarget","settingKey":"player.loadCondHideNoTarget","prepareKind":"","prepareValue":"","query":"hide no target load condition","label":"No target"} -->
- **Forever names:** choose full character name, first name or surname through the Fonts page where the name is readable.
<!-- msuf-menu-link: {"pageKey":"opt_fonts","sectionId":"fonts_name_shortening","controlId":"menu2.opt.fonts.global.name.shortening.character.name.parts","settingKey":"general.characterNameParts","prepareKind":"","prepareValue":"","query":"character names first name surname","label":"Character names (all frames)"} -->
- **Incoming-heal prediction:** supported Classic clients can opt into prediction from all healers; player-only prediction remains the default.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_absorb","controlId":"menu2.opt.bars.global.absorb.heal.prediction.all.healers","settingKey":"general.healPredAllHealers","prepareKind":"barsScope","prepareValue":"shared","query":"include healing from others","label":"Include healing from others"} -->
- **Health and prediction appearance:** the unified line includes independent Full bar or Missing health only backgrounds, configurable color sources and Keep Absorbs + Prediction Visible.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_background","controlId":"menu2.opt.colors.advanced.background.fill.mode","settingKey":"general.barBgFillMode","prepareKind":"","prepareValue":"","query":"background fill missing health only","label":"Background Fill"} -->
- **Text visibility:** the unified line retains independent Name, Health and Power mouseover visibility with fade timing, and injured-only Unit Frame visibility.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"text","controlId":"menu2.uf_player.unit.text.name.mouseover","settingKey":"player.nameTextMouseover","prepareKind":"","prepareValue":"","query":"name text mouseover","label":"Only show on mouseover"} -->

### Shapes, borders, portraits and artwork

- **Slanted scopes:** configure Unit Frames, Group Frames, Power bars, castbars, Class Resources and mouseover surfaces with matching previews.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_slanted","controlId":"menu2.opt.bars.global.slanted.units","settingKey":"bars.slantedUnitFrames","prepareKind":"","prepareValue":"","query":"slanted unit frames","label":"Unit frames"} -->
- **Rounded fallback:** turning off Slanted restores the active Rounded fallback without discarding saved frame styles, including imported profiles.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_rounded","controlId":"menu2.opt.bars.global.rounded.rounded.frames.enabled","settingKey":"bars.roundedFramesEnabled","prepareKind":"","prepareValue":"","query":"rounded frame texture","label":"Rounded frame texture"} -->
- **Styled shaped borders:** True Outline and Texture borders follow rounded corners and slanted edges on Unit and Group Frames, with matching style, color and thickness in previews. Configure them under Bars > Frame Outline.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_outline","controlId":"menu2.opt.bars.global.outline.texture","settingKey":"bars.barOutlineTexture","prepareKind":"barsScope","prepareValue":"shared","query":"frame outline style","label":"Outline style"} -->
- **Frame-shape controls:** configure shapes through Bars. The duplicate shape picker in each unit's Frame Basics section has been removed.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_rounded","controlId":"menu2.opt.bars.global.rounded.rounded.frames.enabled","settingKey":"bars.roundedFramesEnabled","prepareKind":"","prepareValue":"","query":"rounded frame texture","label":"Rounded frame texture"} -->
- **Per-frame cut direction:** Slanted Unit, Group and castbar scopes can follow the shared cut direction or use their own. Bars, castbar and group previews show the chosen cut.
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_slanted","controlId":"menu2.opt.bars.global.slanted.direction","settingKey":"bars.slantedBarDirection","prepareKind":"","prepareValue":"","query":"cut direction","label":"Cut direction"} -->
- **Outline colors across shapes:** Texture and True Outline borders use the selected outline color on square, rounded and slanted frames, while active highlights keep their own colors. Set the shared color under Colors > Bar & Prediction Colors > Bar Outline Color.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_bar_colors","controlId":"menu2.opt.colors.advanced.bar.outline.color","settingKey":"general.barOutlineColor","prepareKind":"","prepareValue":"","query":"bar outline color","label":"Bar Outline Color"} -->
- **Texture Layer strata:** layers always draw at their Unit Frame's strata. The ineffective strata choice was replaced by an explanation in the layer settings.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"texture_layer","controlId":"menu2.uf_player.unit.texture_layer.level","settingKey":"player.texLayerLevel","prepareKind":"unitTextureLayer","prepareValue":"1_advanced","query":"texture layer layer","label":"Layer (0-30)"} -->
- **Cosmetic Texture Layers:** up to three decoration slots per Unit Frame, with independent textures, geometry, opacity and layering. Crop, mirror, class-color and health-gradient options support decorative accents, with optional target/combat conditions and matching previews.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"texture_layer","controlId":"menu2.uf_player.unit.texture_layer.enabled","settingKey":"player.texLayerEnabled","prepareKind":"unitTextureLayer","prepareValue":"1_setup","query":"enable texture layer","label":"Enable Texture Layer"} -->
- **Portrait dragons:** Blizzard-style portraits offer elite, rare and boss decorations, with additional placement, size and layering choices.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"portrait","controlId":"menu2.uf_target.unit.portrait.portraitblizzardelite","settingKey":"target.portraitBlizzardElite","prepareKind":"unitPortraitTab","prepareValue":"border","query":"elite rare dragon portrait","label":"Elite and rare dragon"} -->
- **Portrait connector and rim:** add the bottom-right gold connector and suppress a duplicate standalone rim when complete Blizzard frame artwork already includes one.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"portrait","controlId":"menu2.uf_player.unit.portrait.portraitblizzardcorner","settingKey":"player.portraitBlizzardCorner","prepareKind":"unitPortraitTab","prepareValue":"border","query":"portrait gold corner connector","label":"Gold corner connector"} -->
- **Portrait adjustments:** zoom, left-to-right flip, inset-shadow strength and corner direction, with matching per-unit previews.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"portrait","controlId":"menu2.uf_player.unit.portrait.portraitzoom","settingKey":"player.portraitZoom","prepareKind":"","prepareValue":"","query":"portrait zoom","label":"Portrait zoom"} -->
- **Temporary portrait preview:** preview classification artwork on the live portrait; closing the section or entering combat restores the real unit classification.
<!-- msuf-menu-link: none -->
- **Native atlas Texture Layers:** use Blizzard atlases with matching runtime and preview crops and an ordinary texture fallback when the atlas is unavailable.
<!-- msuf-menu-link: none -->
- **Native status artwork:** leader, assistant and combat indicators use matching native art where available and texture fallbacks on older clients.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"status_icons","controlId":"menu2.uf_player.unit.status.selected.enabled","settingKey":"player.showLeaderIcon","prepareKind":"unitStatus","prepareValue":"leader","query":"leader indicator","label":"Leader"} -->
- **Menu appearances:** Classic Glass, Midnight and Midnight Dark are available across supported clients.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.menu.appearance.preset","settingKey":"general.menuAppearancePreset","prepareKind":"","prepareValue":"","query":"menu appearance preset","label":"Menu appearance preset"} -->

### Class Resources and Additional Resources

- **Independent Edit Mode movers:** move Class Resources and detached Player Power together or separately. Inactive resources, including Druid Combo Points outside Cat Form, retain an editable mover.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_display","controlId":"menu2.classpower.advanced.layout.x","settingKey":"bars.classPowerOffsetX","prepareKind":"classPowerWorkspace","prepareValue":"class","query":"class resource x offset","label":"Class Resource X offset"} -->
- **Detached Power geometry:** independent width, height and position controls; Energy bars anchored to Combo Points continue to follow them.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_detached_power","controlId":"menu2.classpower.advanced.detached.power.layout.width","settingKey":"player.detachedPowerBarWidth","prepareKind":"classPowerWorkspace","prepareValue":"power","query":"detached power width","label":"Power width"} -->
- **Full Player-frame width:** Class Resources using Player frame width span the full frame.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_display","controlId":"menu2.classpower.advanced.layout.width.mode","settingKey":"bars.classPowerWidthMode","prepareKind":"classPowerWorkspace","prepareValue":"class","query":"class resource width mode","label":"Width mode"} -->
- **Resource workspace:** direct resource selection, scoped controls, Copy To, Quick Setup and reset actions in one shared workspace.
<!-- msuf-menu-link: none -->
- **Dedicated helper controls:** Additional Resources have their own sections, color shortcuts and runtime-rendered previews.
<!-- msuf-menu-link: none -->
- **Marks and thresholds:** place absolute or percentage marks on Player Power, Class Resource or Alternative Mana; restrict by power type, choose width and color, and change color above or below a threshold.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_resource_marks","controlId":"menu2.classpower.advanced.resource.extras.marks.add","settingKey":"bars.resourceMarks","prepareKind":"classPowerWorkspace","prepareValue":"extras","query":"add resource mark","label":"Add resource mark"} -->
- **Mana spend preview:** show upcoming mana costs. Supported clients also provide regeneration-pause and mana-return helpers.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_resource_extras","controlId":"menu2.classpower.advanced.resource.extras.mana.upcoming.cost","settingKey":"bars.manaUpcomingCost","prepareKind":"classPowerWorkspace","prepareValue":"extras","query":"mana spend preview","label":"Mana spend preview"} -->
- **Midnight resource helpers:** Ignore Pain duration and Arcane window timing, with shared geometry and separate colors.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_resource_pain","controlId":"menu2.classpower.advanced.resource.extras.show.ignore.pain","settingKey":"bars.showIgnorePain","prepareKind":"classPowerWorkspace","prepareValue":"extras","query":"ignore pain duration","label":"Ignore Pain duration"} -->
- **Arcane timing modes:** seconds, global cooldowns or both, with adjustable countdown visibility, warning timing and phase colors.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_resource_arcane","controlId":"menu2.classpower.advanced.resource.extras.arcane.window.text","settingKey":"bars.arcaneWindowText","prepareKind":"classPowerWorkspace","prepareValue":"extras","query":"arcane window text","label":"Arcane window text"} -->
- **Out-of-combat hiding:** optionally hide Player Power together with Class Resource when Hide out of combat is enabled. Edit Mode keeps both visible for placement.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_visibility","controlId":"menu2.classpower.advanced.visibility.sync.player.power.ooc","settingKey":"bars.classPowerSyncPlayerPowerOOC","prepareKind":"classPowerWorkspace","prepareValue":"class","query":"hide player power with class resource","label":"Hide player power with Class Resource"} -->
- **Explicit Mana and Alternative Mana:** client-specific resource selection, placement and text settings remain available alongside the main class resource.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"power_bar","controlId":"menu2.uf_player.unit.power.resource_source","settingKey":"player.playerPowerSource","prepareKind":"","prepareValue":"","query":"mana automatic displayed resource","label":"Displayed resource"} -->
- **Additional resource colors:** helper colors are available under Colors > Additional resource colors.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_resource_extras","controlId":"menu2.colors.advanced.resource.extras.mana.cost.color","settingKey":"bars.manaCostColor","prepareKind":"","prepareValue":"","query":"additional resource colors","label":"Mana spend preview"} -->

### Auras and castbars

- **Pet aura lanes:** configure Pet buffs and debuffs independently on the Pet page.
<!-- msuf-menu-link: {"pageKey":"uf_pet","sectionId":"auras","controlId":"menu2.uf_pet.auras.unit-workspace.lane.buff.layout.visible","settingKey":"auras3.perUnit.pet.layoutShared.showBuffs","prepareKind":"unitAuraWorkspace","prepareValue":"buff_layout","query":"pet buff aura visible","label":"Pet buff visibility"} -->
- **Rank-aware Classic matching:** Era, TBC and Mists can match readable aura names when spell ranks or cast IDs differ from the visible aura ID. Their generated alias catalogs are no longer loaded or packaged.
<!-- msuf-menu-link: none -->
- **Forever aura aliases:** rebuilt the localized spell-name catalog from all eleven build-70009 locale exports and revalidated the curated aura IDs.
<!-- msuf-menu-link: none -->
- **Aura workspaces:** the unified line includes scope-specific ordering and filtering, the curated MSUF Highlights Group Buff filter, custom-priority containers and combat collection in the blacklist workspace.
<!-- msuf-menu-link: {"pageKey":"gf_auras","sectionId":"auras","controlId":"menu2.gf_auras.auras.group-workspace.lane.buff.filters.native.msuf-group-highlights-v1","settingKey":"","prepareKind":"groupAuraWorkspace","prepareValue":"party_buff_filters","query":"msuf highlights buff filter","label":"MSUF Highlights"} -->
- **Native Mainline tooltip options:** aura caster names and spell IDs follow client availability.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_tooltips","controlId":"menu2.opt.misc.global.setting.tooltip.show.aura.caster.names","settingKey":"general.tooltipShowAuraCasterNames","prepareKind":"","prepareValue":"","query":"aura tooltip caster names","label":"Show caster names in aura tooltips"} -->
- **Independent GCD bar:** supported clients can position it separately, with size, opacity, time and spell display, idle-background and combat-only options.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_gcd","controlId":"menu2.opt.castbar.global.gcd.gcd.bar.detached","settingKey":"general.gcdBarDetached","prepareKind":"","prepareValue":"","query":"place gcd bar separately","label":"Place GCD bar separately"} -->
- **Final channel tick:** add a final-tick accent to supported spell-specific Player castbar markers.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_behavior","controlId":"menu2.opt.castbar.global.behavior.castbar.accent.last.tick","settingKey":"general.castbarAccentLastTick","prepareKind":"","prepareValue":"","query":"highlight last channel tick","label":"Highlight last channel tick"} -->
- **Classic channel data:** Era and Forever use rank-specific channel information, with up to fifteen ticks where supported. TBC and Mists retain their existing tables.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_behavior","controlId":"menu2.opt.castbar.global.behavior.castbar.show.channel.ticks","settingKey":"general.castbarShowChannelTicks","prepareKind":"","prepareValue":"","query":"channel tick markers","label":"Spell-specific channel tick markers"} -->
- **Arena castbar configuration:** icon, spell-name and cast-time options apply to supported opponent frames, including all five TBC and Mists slots.
<!-- msuf-menu-link: {"pageKey":"uf_arena","sectionId":"castbar","controlId":"menu2.uf_arena.unit.castbar.feature.msuf2_castbar_icon","settingKey":"general.showArenaCastIcon","prepareKind":"","prepareValue":"","query":"arena castbar icon","label":"Arena castbar icon"} -->
- **Arena PvP trinket:** the enemy PvP trinket has its own Arena page section with show, size, side, offset and layer settings. It appears in the Arena page preview and MSUF Edit Mode, and the arena frame's Edit Mode popup adjusts it directly.
<!-- msuf-menu-link: {"pageKey":"uf_arena","sectionId":"pvp_trinket","controlId":"menu2.uf_arena.unit.trinket.show","settingKey":"arena.showTrinket","prepareKind":"","prepareValue":"","query":"show pvp trinket","label":"Show PvP trinket"} -->
- **Focus Kick:** the unified line includes the option to retain the Focus castbar beside the compact interrupt icon.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_focus_kick","controlId":"menu2.opt.castbar.global.focus.kick.focus.kick.show.castbar","settingKey":"general.focusKickShowCastbar","prepareKind":"","prepareValue":"","query":"show castbar with focus kick icon","label":"Show castbar with Focus Kick icon"} -->
- **Interrupt readiness:** tracks only interrupts the character has learned, including Demonology's Axe Toss through Command Demon. Spells of another specialization and missing pets no longer count as a ready interrupt.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_interrupt_ready","controlId":"menu2.opt.castbar.global.interrupt.ready.kick.ready.show.target","settingKey":"general.kickReadyShowTarget","prepareKind":"","prepareValue":"","query":"show on target castbar","label":"Show on Target castbar"} -->
- **Corner Show when missing:** corner indicators set to Show when missing light up while the aura is missing on Classic clients. Retail and WoW Forever explain why the choice is unavailable there and keep the saved setting.
<!-- msuf-menu-link: {"pageKey":"gf_indicators","sectionId":"ci","controlId":"menu2.gf_indicators.group.corner.editor.mode","settingKey":"","prepareKind":"groupScope","prepareValue":"party","query":"corner indicator show when missing","label":"When"} -->

### WoW Forever Swing Timers and buff coverage

- **Main Hand, Off Hand and Ranged timers:** separate appearance and text controls, fill direction, elapsed or remaining time, custom labels and saved placement.
<!-- msuf-menu-link: {"pageKey":"swingtimers","sectionId":"swing_module","controlId":"menu2.swingtimers.swing.enabled","settingKey":"swingTimers.enabled","prepareKind":"","prepareValue":"","query":"swing timer module","label":"Enable Swing Timer module"} -->
- **Swing helpers:** an off-hand lane inside the main-hand bar, queued-attack cues and reach warnings.
<!-- msuf-menu-link: {"pageKey":"swingtimers","sectionId":"swing_main","controlId":"menu2.swingtimers.swing.main.offhand.lane","settingKey":"swingTimers.main.offhandLane","prepareKind":"","prepareValue":"","query":"off-hand lane main-hand bar","label":"Show the off-hand timer as a lane in the main-hand bar"} -->
- **Swing preview and transfer:** embedded menu preview, drag placement and category-based Copy To. Disabling the module restores Blizzard's previous swing-bar visibility.
<!-- msuf-menu-link: {"pageKey":"swingtimers","sectionId":"swing_module","controlId":"menu2.swingtimers.swing.enabled","settingKey":"swingTimers.enabled","prepareKind":"","prepareValue":"","query":"swing timer module","label":"Enable Swing Timer module"} -->
- **Group buff coverage:** check selected Mark of the Wild, Thorns, Arcane Intellect, Paladin blessings, Fortitude and Divine Spirit buffs against available group providers.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"buff_coverage","controlId":"menu2.gf_layout.group.field.buffcoverageenabled","settingKey":"gf_party.buffCoverageEnabled","prepareKind":"groupScope","prepareValue":"party","query":"buff coverage icons","label":"Show buff coverage icons"} -->
- **Buff reminder rules:** optional glow, tank-only Thorns and mana-user rules for Intellect and Spirit.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"buff_coverage","controlId":"menu2.gf_layout.group.field.buffcoverageglow","settingKey":"gf_party.buffCoverageGlow","prepareKind":"groupScope","prepareValue":"party","query":"buff coverage glow missing icons","label":"Glow missing icons"} -->
- **Restricted-state visibility:** coverage icons hide in restricted states by default. The optional combat-display mode retains known coverage where fresh aura data is unavailable.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"buff_coverage","controlId":"menu2.gf_layout.group.field.buffcoveragecombat","settingKey":"gf_party.buffCoverageCombat","prepareKind":"groupScope","prepareValue":"party","query":"buff coverage keep showing during combat","label":"Keep showing during combat"} -->

### Profiles and transfer

- **Profile variants:** override selected settings and layouts for specializations, locations or a hotkey while retaining the base profile. Variants have recording controls, conditions, priority, field selection and import/export.
<!-- msuf-menu-link: none -->
- **Selected Unit Frame export and import:** transfer supported Player, Target, Target of Target, Pet, Focus, Focus Target, Boss and Arena selections. Each selection carries its own settings, auras and castbar.
<!-- msuf-menu-link: none -->
- **Scoped imports:** apply selected frames to the current or a new profile while preserving other frames and shared settings. Inherited appearance follows the receiving profile.
<!-- msuf-menu-link: none -->
- **Selection validation:** empty selections, unsupported frames and settings outside the selected scope are rejected. Full-profile and category transfers retain their formats.
<!-- msuf-menu-link: none -->
- **Client-aware defaults:** fresh installs, new profiles and resets use the factory layout, with revised power bars, separate Alternative Mana placement, compact raid geometry and updated text/aura positions.
<!-- msuf-menu-link: none -->
- **Factory visual settings:** updated Slug font rendering, Focus/Target-of-Target placement and Pet transparency. Factory castbars fill left to right, the cleanse border uses Dispellable by group, and Target buffs/debuffs share one line. Existing profiles retain their chosen settings.
<!-- msuf-menu-link: none -->
- **Forever factory layout:** a dedicated client layout with revised Unit Frame defaults and 80% health-fill opacity.
<!-- msuf-menu-link: none -->
- **Section Copy To:** includes supported portrait connector, rim, level badge, atlas, text mouseover, clickable portrait, chunked fill and prediction-opacity settings. Unavailable destinations are marked or filtered.
<!-- msuf-menu-link: none -->
- **Supported profile formats:** the unified line retains MSUF 6.x profiles and their supported Wago envelope. Pre-6.0 conversion and its import controls were retired during the alpha series.
<!-- msuf-menu-link: none -->

### Menu, search and controller controls

- Section headers provide their feature switch, summary and three-dot actions for reset and Copy To.
<!-- msuf-menu-link: none -->
- Disabled frame scopes dim their settings while keeping frame selection and previews usable.
<!-- msuf-menu-link: none -->
- Clearer navigation, section labels, help text and explanations for unavailable controls; menu clicks and hover use consistent accent styling.
<!-- msuf-menu-link: none -->
- Search follows client capabilities and preserves field edits.
<!-- msuf-menu-link: none -->
- **Conversational search:** natural task phrasing in English and German, such as "make my target health numbers bigger", routes to the matching page or setting.
<!-- msuf-menu-link: none -->
- **Search greeting:** the Dashboard search card greets you by name for the time of day: morning, midday, afternoon, evening or night.
<!-- msuf-menu-link: none -->
- Updated menu and Edit Mode labels, prompts, tooltips, status text, history, chat messages and placeholders across all twelve supported locales.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_language","controlId":"menu2.opt.misc.global.language.selection","settingKey":"general.menuLocale","prepareKind":"","prepareValue":"","query":"menu language","label":"Menu language"} -->
- Typed HEX colors commit on Enter through the shared color-picker apply path.
<!-- msuf-menu-link: none -->
- Blizzard Micro Menu and Bags controls expose horizontal and vertical orientation where the client provides it.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_external_edit_mode","controlId":"menu2.opt.misc.global.setting.blizzard.edit.mode.integration","settingKey":"general.blizzardEditModeIntegration","prepareKind":"","prepareValue":"","query":"blizzard frames msuf edit mode","label":"Show Blizzard frames in MSUF Edit Mode"} -->
- Blizzard Damage Meter appearance settings changed in MSUF Edit Mode are saved and apply after a UI reload; width and height still apply at once.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_external_edit_mode","controlId":"menu2.opt.misc.global.setting.blizzard.edit.mode.integration","settingKey":"general.blizzardEditModeIntegration","prepareKind":"","prepareValue":"","query":"blizzard frames msuf edit mode","label":"Show Blizzard frames in MSUF Edit Mode"} -->
- Compatible MSUF Suite windows integrate with MSUF profiles, fonts, anchors, menu controls and controller navigation. External Edit Mode elements can open their settings popup centered.
<!-- msuf-menu-link: none -->
- Forever controller controls cover D-pad focus, confirm/cancel, dropdowns, anchors, search and switching MSUF windows.
<!-- msuf-menu-link: none -->
- The on-screen keyboard supports text and exact numeric entry. Controller actions include slider adjustment, preview and Edit Mode nudges, and supported Undo/Redo.
<!-- msuf-menu-link: none -->
- Localized button hints, focus highlights and haptic feedback accompany supported controller actions. Navigation releases input in combat and while Blizzard panels own it.
<!-- msuf-menu-link: none -->

### Client Support & Packaging

- **Supported client paths:** Midnight 12.0.7/12.1.0/12.1.5, Classic Era 1.15.9, TBC 2.5.6, Mists 5.5.4 and WoW Forever 1.60.1 through the Mainline manifest and Interface 16001.
<!-- msuf-menu-link: none -->
- The package contains the **core addon and load-on-demand Options addon**.
<!-- msuf-menu-link: none -->
- The in-game Assistant is retired and no longer shipped. Its saved chat data is removed once and excluded from profile transfers. For a manual update, remove any old `MidnightSimpleUnitFrames_Assistant` folder from `Interface/AddOns`.
<!-- msuf-menu-link: none -->
- WoW Forever is detected through its client marker, including the dedicated project identifier present in build 70170. Unknown clients retain a guarded fallback.
<!-- msuf-menu-link: none -->
- Every client runs version 6.50: Midnight, WoW Forever, Classic Era, TBC and Mists. `/msuf clientinfo` reports the detected client and addon version for bug reports.
<!-- msuf-menu-link: none -->
- Menus and search hide unavailable controls, including unsupported Arena Frames, Empowered Casts, pet information and Cooldown Manager anchors. Forever group choices are limited to Party and Raid.
<!-- msuf-menu-link: none -->
- Retail 12.1.5 uses the supported native aura, scheduling and pixel-rounding paths; older Mainline versions retain their compatible fallbacks.
<!-- msuf-menu-link: none -->
- Validated against Blizzard's 12.1.5 interface source (build 70077) and WoW Forever build 70291, including the reworked Forever combo point frame.
<!-- msuf-menu-link: none -->
- Mainline core and Options appear in the MSUF category in the AddOn list; version labels follow the current game type.
<!-- msuf-menu-link: none -->
- Added Forever game-version targeting and Wago publishing support to the release pipeline, with expanded startup, menu-index, locale and package validation.
<!-- msuf-menu-link: none -->
- The Forever menu title follows the detected client. Classic Glass, initially Forever-specific, is available alongside Midnight and Midnight Dark across supported clients.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.menu.appearance.preset","settingKey":"general.menuAppearancePreset","prepareKind":"","prepareValue":"","query":"menu appearance preset","label":"Menu appearance preset"} -->

### Bug Fixes - Group frames and secure layouts

- Fixed group layout changes at combat entry, preserved layout capacity and role ordering for members joining during combat, and returned previewed groups to their live headers.
- Fixed small-raid Party layouts, class-priority identity reads, filters, extra-block names and housing visibility, including consistent dead/offline backgrounds.
- Newly created group and Pet buttons retain click handling and pixel alignment in combat.
- Member target frames refresh when compound unit tokens receive no native unit event.
- Healer mana rows and allied boss frames repaint when a unit token is reassigned; healer mana text receives its font before its first update.
- Raid Manager expanded state survives settings reapplication. Hidden mode leaves its toggles click-through; Forever's gamepad-opened manager stays visible with its panel and closes with it.
- Classic and Forever members without an assigned role retain their power bar when enabled for any role, while explicit role filters still apply.
- Fixed roster-slot aura rebinding, preserved subgroup geometry, configured columns, role sorting and world-entry refreshes in the unified client line.
- Fixed disappearing Forever Party, Raid and Priority frames during secure group setup. Updated initialization follows Blizzard's repaired load order.
- Saved negative-heal-absorb overrides remain consistent across group layouts and logins. Group sorting, previews and Edit Mode use the same layout settings.
- Party and Raid bar and background textures chosen on the Bars page apply after Copy To. Turning Custom settings off or resetting the scope returns the frames to the shared texture.

### Bug Fixes - Auras and indicators

- **Removed the baked-in Blizzard icon border (#159):** runtime icons, reminders and menu/Edit Mode previews share a minimum crop while preserving stronger configured zoom.
- Classic aura lanes honor all nine anchors, the menu layer range, Player-first sorting and the correct Pet overrides.
- Combat-only filters refresh at the combat transition; AUTO dispel symbols follow the frame's strata.
- Custom auras compile on supported Classic Arena Frames. Classic Edit Mode retains click forwarding and avoids rewiring sealed native aura buttons.
- Fixed aura refreshes after profile switches, resets, imports, specialization changes and roster-slot changes.
- Fixed Friendly, Enemy and Both conditions on Classic cleanse borders, permanent-aura rules, faction updates and sorting agreement between lanes and custom containers.
- Era dispel scans retain the HARMFUL|RAID filter. Untouched sparse factory aura layouts from Alpha 18 through Beta 3 are repaired while customized aura owners are preserved.
- Filtered-out auras can reappear. Failed or interrupted full refreshes recover instead of leaving later updates stuck or half-merged.
- Shaped dispel borders use the actual debuff color. Missing Classic atlases use bundled symbol artwork, and disabled symbols clear immediately.
- Classic menus hide unsupported Pandemic-only options and show correct client-specific search entries.
- Aura icons allow clicks through to their unit frame.
- Rounded highlight borders retain their thickness and state; group highlight detection remains available when aura icons are disabled.
- Classic Custom Priority containers sort by the dragged priority order, and turning off a group lane's cooldown text no longer removes its cooldown swipe.
- Classic blacklist presets hide every rank of their spells, and the Purge border lights from real aura data.
- Custom containers set to Only mine no longer hide other casters' copies from the regular buff and debuff lanes.
- Custom Priority containers apply their filters and Max icons, and binding an item to a tracked Buff Reminder spell applies immediately.
- The aura Name Overlay follows target, focus and roster changes; while auras are restricted it updates once the restriction ends.
- Entering combat with the Boss or Arena page open removes the preview aura icons and restores the real boss and arena auras.

### Bug Fixes - Class Resources, power and status

- Class Resource settings apply after saved profiles load and stay synchronized with variants and page resets.
- Fixed explicit Mana selection and Alternative Mana overlap; classes without a mana pool no longer inherit an unusable Alternative Mana bar.
- Class resources refresh after death and resurrection. Mists Monk Chi updates after settings changes.
- Resource maxima trigger required layout changes; Stagger colors, Ironfur and aura-count visibility repaint correctly.
- Mists Burning Embers use the unmodified maximum; Affliction shards use the supported spell gate. Midnight Affliction/Demonology prediction receives cast events.
- Mists Death Knight runes use their rune-type colors unless an explicit override is selected. Combo Points and aura-based resources refresh correctly.
- Eclipse respects its text mode and removes auras that end early. Player Power regains its color after Eclipse.
- Alternative Mana returns after Edit Mode, and disabling the secondary Player HP module hides its bar.
- Resource marks use the displayed resource's range, remain above pips and handle restricted power percentages through the supported native path.
- Hidden Class Resources and detached Power keep their Edit Mode movers; attached bars retain their maintained anchor while the visible resource is inactive.
- AFK timers resume after combat, and death state updates on direct health ticks.
- Unit tooltips display available AFK/DND flags. Inline target-of-target text follows the visible edge of the name glyphs.
- Native managed class-resource bars retain Blizzard lifecycle handling while their visuals are concealed. Totem takeover restores only the frame-position flag owned by MSUF.
- Mists Balance Eclipse colors apply. Mists specialization profiles, per-spec crosshair spells, the Monk totem preview and specialization tooltips read the client's specialization.
- Class Resources > Reset selected also resets Additional Resource settings whose sections were never opened.
- The AFK Timer works without AFK Text. Power text with maximum values and frame transparency stay error-free when the client restricts those values.

### Bug Fixes - Castbars and Arena Frames

- Arena bars honor Show icon, Spell name and Cast time, with corrected time-text positioning in runtime and previews.
- Castbar movers follow bars after they move, and font updates preserve cast-target class colors.
- Interrupt feedback follows the displayed cast, including late interruption events and successive rapid interrupts.
- The Interrupt Ready indicator considers all available interrupts with client-appropriate spell lists. Classic has a cooldown fallback, and the ready border retains its color after rebuilding.
- Castbar fill direction and countdown mode work together.
- TBC and Mists width matching and portrait previews include all five Arena opponents. Their castbars retain a native event frame when the shared event bus declines a subscription, and all three text regions clear their font cache after a font change.
- Arena power text refreshes when a slot binds to a different opponent, including Solo Shuffle rounds.
- Arena and Boss bars share consistent frame lifecycle handling, restore native text when needed and refresh outlines and cooldown state.
- Native managed castbars retain Blizzard lifecycle handling while MSUF conceals their visuals.
- Restricted cast, duration, swing, aura, health and power values follow supported native formatting and rendering paths.
- Target and focus changes clear the previous cast's not-interruptible tint, and the castbar glow no longer repaints non-interruptible casts.
- Interrupted player channels show their Interrupted feedback; the Focus interrupt tracker shows its kick confirmation and repaints with the Unavailable cast fill style.
- Talented Disintegrate shows all channel ticks. Castbar glow stays inside rounded and slanted castbars, and castbars and the totem preview handle restricted frame strata.
- Handing the player castbar back to Blizzard no longer leaves Blizzard's castbar tainted.

### Bug Fixes - Shapes, portraits and prediction

- Rounded borders and masks retain the selected shape; imported Slanted styles use the current Rounded fallback when Slanted is disabled.
- Styled shaped borders and previews retain matching style, color and thickness.
- Fixed portrait rim/mask alignment, direction, zoom, foreground opacity and layering after native refreshes. Atlas artwork retains its full image and flip direction.
- Status badges and level numbers remain within native overlay limits for imported high layer values. Disabling Level also removes its fallback badge ring.
- Missing-health backgrounds no longer show a fully reversed bar at full health; rounded health backgrounds retain their intended opacity in instanced combat.
- Global font and texture changes preserve frame opacity and update affected text. Protected prediction values retain their over-absorb glow.
- Unit frames recover after instance or housing visibility changes, resume event routes and refresh stance text. Portrait variants update without a reload.
- Previews retain their layer choices, fit dropdown chips inside their panels and keep Class Resource geometry aligned with the live bar.
- Fixed black Forever preview backgrounds, with scene fallbacks on other clients. Classic previews render power gradients and the Class Resource text layer; Mists Boss previews include the boss-target marker.
- Font previews and the related default-setting inconsistencies are corrected.
- Scoped outline colors enable their override even when the color matches the shared value. The Basics section reset also clears an older per-frame shape.
- Unit previews place detached castbars correctly and translate their placeholder names.

### Bug Fixes - Profiles, imports and resets

- Malformed imports are staged and validated before profile creation or switching and cannot overwrite the active profile.
- Oversized compressed imports are rejected before inflation. Forever factory profiles decode their compressed CBOR format correctly.
- Missing imported fonts fall back safely, and imports validate fonts through the font registry. Incomplete startup font values no longer abort the menu or Edit Mode.
- First login and profile resets apply the factory profile instead of code defaults, including Focus Target.
- `/msuf reset` restores factory dimensions, positions, layout and text visibility. `/msuf profile <name>` saves the current settings.
- Imports preserve dispel-migration stamps and supported numeric spell IDs; variants retain the resource-extra keys needed to represent removals.
- A Blizzard Edit Mode snapshot is imported only when its import option is selected.
- Selected-frame aura imports avoid full-profile resets and repair defaults on a private copy before applying the selected settings.
- Profile deletion reassigns characters to Default or the alphabetically first remaining profile, rather than depending on table order.
- Profile names remain as typed. Scale history, dropdown alignment and page refreshes remain consistent across profile changes. Copy To preserves supported font, texture, gradient and status settings.
- Page resets retain Undo. Edit Mode Cancel and Undo cannot write an earlier profile's edits into a newly selected profile; history remains bounded for large profiles.
- New/reset Forever profiles follow the intended disabled global-scale default while preserving explicitly enabled settings, including changes made immediately after reset.
- Profile switches re-apply gameplay overlays, unit tooltip visibility and highlights, and keep aura tooltip options that MSUF did not set.
- Upgrades keep per-frame dispel overlay and symbol options that were turned off. Archived pre-6.0 profiles with the same name are kept under numbered names.
- Unit Frame imports no longer replace Gameplay and Color settings, and Selected Unit Frame transfers no longer carry the shared Cast Target Name Color.
- `/msuf default confirm` resets the profile named in its warning, and a color picker left open across a profile switch no longer writes into the new profile.

### Bug Fixes - Menu, search, Edit Mode and integrations

- Fixed exact-search targets, Unicode normalization, field-edit preservation and refreshes of visible pages without rebuilding unaffected pages.
- Fixed Class Resource card containment, left-aligned titles, spacing and preview fit on narrow windows, plus Group Anchor/class-priority wrapped text and Portrait/Healer mana spacing.
- Section switch labels toggle their feature; disabled frame scopes keep navigation and previews usable.
- Edit Mode Cancel discards unfinished text edits before restoration. Supported drag positions survive combat interruptions, and history commits defer safely through combat entry.
- Configuration and focus-preview keyboard input stop at combat entry. ConsolePort Game Menu movement and resizing wait until combat ends.
- Fixed preview lifecycle and animation behavior, including resource movement staying within Edit Mode and shared runtime/preview geometry.
- Cooldown Manager anchors are offered and applied only when supported; imported unsupported anchors fall back to the normal global anchor.
- Hiding Blizzard's TargetFrame also stops the hidden Forever ComboFrame from updating.
- Fixed repeated Forever welcome/tour prompts and analytics initialization writing to the wrong global.
- Corrected malformed Classic AddOn-list title colors that displayed a stray letter. Pet Happiness is labeled correctly on every supported client.
- Unknown clients no longer offer unsupported Arena Frames; the guarded Mainline diagnostic requests `/msuf clientinfo` where needed.
- Edit Mode Cancel All restores setter-driven options such as the minimap icon and frame scale. Selecting another element closes the aura popup so nudges move the selected element.
- Search results for out-of-combat fading open the matching tab. Classic Era no longer offers a Focus anchor for the Combat Timer or group layouts, and controls without Blizzard counterparts explain why.
- The Combat Timer starts on the first second of combat. The combat crosshair follows the personal nameplate and keeps its centered anchor when the nameplate height is restricted.
- Unit tooltips show the faction in the client's language. WoW Forever's Gamepad UI no longer opens a hidden buff bar, and changing Damage Meter settings no longer leaves Blizzard's meter tainted.
- Guided Setup hints, aura filter labels, Ready Check, Crowd Control and Russian terms are translated in every supported language; counts in the Priority and Layer overviews use whole translated sentences.

### Performance

- Hidden Unit Frames suspend their event routes until shown again.
- Unrelated power events skip resource-text work; thresholds share a resource read, and Mists rune types refresh on their native event.
- Aura sorting runs only when the selected sort mode and changed timing require it. Icon layout and shaped dispel geometry are reapplied only when their inputs change.
- Aura containers are reused after retirement. Compatible group-aura previews share compiled configuration across rows.
- Styled borders reuse textures and layout. Combat color updates avoid rebuilding border geometry.
- Changing the Frame Outline style refreshes only the affected borders, and border event updates reuse prepared artwork.
- Aura font changes reuse existing aura containers, and Classic Only mine lanes compact stale arrival entries.
- Closed menu sections defer controls and decoration. Repeated header layout and owned-button skin work reuse existing state.
- Cold search indexes build in short menu-task slices; exact searches retain synchronous results and prepare required lazy sections.
- Options, aura workspaces and search reuse existing page state. Color previews avoid duplicate render requests and preserve staged construction.
- Aura-resource and cast-expiry paths avoid per-event closures; shared aura countdown drivers stop when idle.
- Arena castbar geometry is checked per style change, and the Mists trinket fallback stays off unrelated combat logs.
- Completed pixel-layout setup is reused. Zoning avoids duplicate raid-header rebuilds.
- Native Mainline scheduling coalesces keyed delayed work where supported; older clients keep compatible event-driven timer fallbacks.
- Health gradients, backgrounds, protected text, prediction and aura-name fallback paths include the shared runtime's sample reuse, cached writers and bounded refresh work.
- Version information is read once at load instead of on each display or analytics pass.
- Shared client, defaults, aura, castbar and group owners reduce duplicated implementations while retaining client-specific behavior.
- Opening Options from the Game Menu shares the keybind's deferred first-load boundary, reducing first-open script-time pressure.
- Shared target-based Combo Point handling covers Classic and Forever; client defaults, Class Resources and previews use consolidated owners.
- Preview animation, factory-profile decoding and search avoid repeated work.

## 6.21 - 2026-09-22

### Highlights

- **Level text is colored by difficulty, the same way Blizzard colors a target's level.** Far above you and "??" are red, higher levels are orange, your level stays white, lower levels are green, and trivial levels are gray. Retail grades through the content-difficulty API, so scaled and Timewalking creatures stay correct. Color by level difficulty starts on for Unit Frames unless that frame already has its own level text color. The five colors are shared under Colors > Status Text Colors. Party and Raid frames gain a Level Text indicator, off until you turn it on, with the same coloring.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"status_icons","controlId":"menu2.uf_target.unit.status.selected.enabled","settingKey":"target.showLevelIndicator","prepareKind":"unitStatus","prepareValue":"level","query":"level text","label":"Level Text"} -->
- **Blizzard-style portraits can show elite, rare, and boss dragons.** With the Blizzard portrait shape, Elite and rare dragon draws gold for elite, silver for rare and rare elite, and the winged gold dragon for a boss, using the unit's real classification. It stays off until you enable it. Runtime Preview shows a chosen dragon on that unit's live portrait until the card closes or combat starts, without saving the choice.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"portrait","controlId":"menu2.uf_player.unit.portrait.portraitblizzardelite","settingKey":"player.portraitBlizzardElite","prepareKind":"unitPortraitTab","prepareValue":"border","query":"elite and rare dragon","label":"Elite and rare dragon"} -->
- **First login and profile reset now receive the current factory profile.** A fresh profile and a full reset use the shipped baseline. Profiles you already have stay as they are. The factory fills castbars from left to right, sets the cleanse border to what your group can dispel, and keeps target buffs and debuffs on one line.
<!-- msuf-menu-link: none -->

### Changes

- The Blizzard portrait shape uses its own ring and mask, so the gold rim sits on the portrait. Zoom, pan, and portrait opacity apply to that shape again. While it is selected, the usual border style and color stay inactive because the stock ring replaces them.
- Level difficulty colors update on level, faction, and your own level-up. Editing a band repaints the last resolved color without reading the unit again.
- Startup loads the aura-name catalog for the client locale only.

### Fixes & Performance

- **Hide out of combat** on Class Resources shows the bar as soon as combat starts. The check used to run before the client reported combat lockdown, so a bar with no later power event, such as Warrior Whirlwind, stayed hidden for the whole fight.
- Missing-health backgrounds on bars that fill in reverse no longer paint across the full bar at 100% health. A reversed bar reports its leading edge on the far side, so the clip mask covered everything. Those bars use the value-driven background instead.
- Opening the menu no longer stops on a menu-font readback error. A hidden label reports no text width until the window is shown, and that was treated as a rejected font. The menu font is accepted from the file, size, and style that stuck. A font the client rejects falls back to the previous face, and building the window continues.
- A font the client rejects, and a factory profile that cannot be decoded, no longer abort addon startup.
- The Class Resources preview uses the same anchor as the live bar. It had been drawn one bar height, plus the 6 px gap, above the live bar.
- The Ellesmere Edit Mode setting stays available when EllesmereUI is not installed. The bridge does nothing until that addon is present.
- Login reads one locale of aura names instead of all twelve.

## 6.20 - 2026-09-11

### Highlights

- **Every settings section now carries its on/off switch, a one-line summary and a "..." menu on its header.** Turn a feature on or off without expanding it, read its current values at a glance, and reset or copy a single section to another frame.
<!-- msuf-menu-link: none -->
- **Name, health and power text can each appear only on mouseover**, with independent fade-in and fade-out durations.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"text","controlId":"menu2.uf_player.unit.text.name.mouseover","settingKey":"player.nameTextMouseover","prepareKind":"","prepareValue":"","query":"only show on mouseover","label":"Only show on mouseover"} -->
- **Unit Frames can appear only while their unit is injured.** Show only below 100% health keeps a frame transparent at full health while your other hide rules still apply.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"load_conditions","controlId":"menu2.uf_player.unit.load_condition.loadcondshowwheninjured","settingKey":"player.loadCondShowWhenInjured","prepareKind":"","prepareValue":"","query":"show only below 100 health","label":"Show only below 100% health"} -->
- **Boss target highlights support arrows, paired markers, diamonds, crosses and borders.** Position markers directly in the preview and optionally require several boss frames.
<!-- msuf-menu-link: {"pageKey":"uf_boss","sectionId":"boss_target_highlight","controlId":"menu2.uf_boss.unit.boss_target_highlight.style","settingKey":"general.bossTargetHighlightStyle","prepareKind":"","prepareValue":"","query":"boss target highlight","label":"Highlight style"} -->
- **Portraits can be clickable**, enabled separately for each Unit Frame.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"portrait","controlId":"menu2.uf_player.unit.portrait.portraitclickable","settingKey":"player.portraitClickable","prepareKind":"unitPortraitTab","prepareValue":"general","query":"clickable portrait","label":"Clickable Portrait"} -->
- **Class Resources track Sweeping Strikes natively.**
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_behavior","controlId":"menu2.classpower.advanced.behavior.sweeping","settingKey":"bars.showSweepingStrikes","prepareKind":"classPowerWorkspace","prepareValue":"class","query":"sweeping strikes","label":"Sweeping Strikes Tracker"} -->
- **Roughly 3-5% more FPS from lower addon CPU time.** The combat update paths for health, prediction, text and auras were reworked to stop repeating work every tick.
<!-- msuf-menu-link: none -->
- **Every menu string is now translated in all twelve locales.** German, both Spanish variants, French, Italian, Korean, Brazilian Portuguese, Russian and both Chinese variants no longer fall back to English.
<!-- msuf-menu-link: none -->

### Changes

- Options menus read brighter: taller section headers with an accent border when open or hovered, the same accent outline on every clickable surface you hover — unit tabs, pills, buttons, dropdowns and the section "..." menus — a higher floor for the smallest fonts, and a clearly visible active page in the navigation.
- Switching a frame or a group scope off now dims only its setting sections. The frame picker, the unit selector and the preview stay usable, and Frame Basics is labelled as disabled.
- Unit and Party/Raid pages open with a title naming the frame or scope they edit and an Enable switch for it.
- Previews open on the neutral Studio background instead of the Silvermoon scene, and the Guides layer starts hidden.
- Class-colored power bars were added to the contextual color controls.
- The Auras3 backend was rebuilt into explicit native runtime, Menu, Edit Mode and Spell Indicator modules, with no change to how your auras behave or to Blizzard-owned aura tracking.
- Custom Aura spell names now use prebuilt locale-specific alias catalogs instead of a live aura-name resolver, including current localized and hotfixed spell groups.
- Assistant command coverage, scoped requests, follow-up handling and exact setting navigation were expanded, and the Assistant control catalog and menu search index were rebuilt for the new settings.
- The interrupt-ready indicator counts every interrupt you have, not just your main kick. Paladins with Avenger's Shield and Warriors with Disrupting Shout read as ready as soon as either one is off cooldown.
- Demon Hunter Devourer Soul Fragment bars are divided into their fragments again, and Separator and Pip gap shape that division across their whole range.
- The Arcane Surge / Arcane Soul countdown row and its Class Resources toggle were removed. Whirlwind and Sweeping Strikes tracking are unchanged.

### Fixes & Performance

- Health gradients, backgrounds and prediction do less repeated work during combat: fresh health samples are reused, client-specific update paths are chosen once instead of on every health event, and current, maximum and percentage text use specialized writers that still honour live number-format changes.
- Absorb-only prediction uses specialized update paths for static and follow-health anchors, including glow and full-health stripe options, while keeping identity, disable and recovery handling.
- Group text updates reuse health values already sampled for the bars, and zoning into a new area rebuilds raid headers once instead of twice, so group frames stop stalling right after a loading screen.
- With the Castbar border indicator style the ready colour no longer reverts to the normal border colour when the border is rebuilt or recoloured, and Balance Druid, Survival Hunter and Demonology Warlock track their own interrupt again instead of a spell they cannot cast.
- Target Range Fade forwards protected in-range results through Blizzard's native boolean-alpha path and keeps its spell-range fallback, and missing-health background masking during Range Fade was corrected so the configured background stays visible.
- A Guides layer that was switched off no longer comes back lit every time a preview is rebuilt, and the Class Resources and docked unit previews render the Devourer resource the way it appears in game.
- Aura icon style controls re-apply their master-toggle gates on every Appearance page, so Debuffs, Player Defensives and Dots no longer keep a stale enabled state.
- Pixel snapping no longer rounds a one-pixel divider below a pixel, which could remove the fragment division entirely at some interface scales.
- Injured-only visibility uses a secret-safe native health curve and stable visual parents, so bars, predictions, borders, textures, portraits, cast indicators and Class Resources hide together without changing the clickable secure frame.
- Aura identity checks and castbar colour ownership avoid redundant temporary allocations, and scheduler callback errors keep the original callback stack while still isolating failures.
- Fixed clipping in Aura cooldown and Texture Layer options, and improved Unit Status previews in the menu.

## 6.16-beta1 - 2026-09-06

### Highlights

- **Unit Frames can now appear only while their unit is injured.** Enable **Show only below 100% health** under Unit > Load Conditions to keep a frame transparent at full health while preserving the other configured hide rules.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"load_conditions","controlId":"menu2.uf_player.unit.load_condition.loadcondshowwheninjured","settingKey":"player.loadCondShowWhenInjured","prepareKind":"","prepareValue":"","query":"show only below 100 health","label":"Show only below 100% health"} -->

### Changes

- Rebuilt the Auras3 backend into explicit native runtime, Menu, Edit Mode, and Spell Indicator modules while preserving its public behavior and Blizzard-owned Aura tracking.
- Custom Aura spell names now use prebuilt locale-specific alias catalogs instead of a live Aura-name resolver, including current localized and hotfixed spell groups.

### Fixes & Performance

- Target Range Fade now forwards protected in-range results through Blizzard's native boolean-alpha path and retains its spell-range fallback when the native check is unavailable.
- Health gradients, dynamic backgrounds, and protected health and power text reuse already-read values and specialized writers to reduce duplicate work on frequent unit events.
- Injured-only visibility uses a secret-safe native health curve and stable visual parents so health bars, predictions, borders, textures, portraits, cast indicators, and Class Resources hide together without changing the clickable secure frame.
- Scheduler callback errors now retain the original callback stack while continuing to isolate failures and drain queued work.

## 6.151 - 2026-09-06

### Highlights

- **Highlight borders work reliably again on rounded frames and respect the configured border thickness.**
<!-- msuf-menu-link: {"pageKey":"opt_bars","sectionId":"bars_rounded","controlId":"menu2.opt.bars.global.rounded.rounded.frames.enabled","settingKey":"bars.roundedFramesEnabled","prepareKind":"","prepareValue":"","query":"rounded frame texture","label":"Rounded frame texture"} -->

### Fixes

- Restored rounded highlight startup and layering, including support for border thickness up to 30.
- Dispel and Purge borders now apply their configured thickness on all frame shapes and refresh immediately after Menu changes.
- Group Frame highlight detection keeps working when Aura icons are disabled, and Any dispel type also works on enemy units.

## 6.15 - 2026-09-05

### Highlights

- **Absorbs and heal prediction can stay visible when the health bar is faded into the background.** Enable **Keep Absorbs + Prediction Visible** per Unit Frame or for Party and Raid Frames to keep these overlays at full opacity independently from the health fill.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"transparency","controlId":"menu2.uf_player.unit.transparency.alpha_exclude_prediction_bars","settingKey":"player.alphaExcludePredictionBars","prepareKind":"","prepareValue":"","query":"keep absorbs prediction visible","label":"Keep Absorbs + Prediction Visible"} -->
- **Raid and Mythic Raid role sorting can span the entire raid.** Enable **Sort roles across entire raid** under Group Layout > Sorting to order tanks, healers, and damage dealers across the whole raid instead of within each raid group.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"sorting","controlId":"menu2.gf_layout.group.field.sortrolesacrossraid","settingKey":"gf_raid.sortRolesAcrossRaid","prepareKind":"groupScope","prepareValue":"raid","query":"sort roles across entire raid","label":"Sort roles across entire raid"} -->

### Changes

- The Boss Preview displays incoming heals, absorbs, heal absorbs, and absorb text so prediction settings can be reviewed without a live boss.
- The Assistant understands plain-language requests about a specific Unit Frame and resolves questions, hide commands, movement directions, and opacity controls against the named frame and control.
- Retired pre-6.0 profile conversion and import controls. Existing MSUF 6.x profiles and 6.x Wago imports remain supported; older or unversioned stored profiles are archived instead of entering the active profile list.

### Fixes & Performance

- Health gradients, texture changes, prediction refreshes, Group Range Fade, and the Boss Preview preserve the configured health and prediction opacity.
- Detached Player Power bars attached or width-synced to Class Resources retain their position and width when shapeshifting hides the Class Resource bar.
- **Text on detached bar** controls Power-text placement independently from **Show power text**.
- Class Resource previews keep responding to movement and position controls after Menu lifecycle cancellation.
- Interrupted Aura refreshes recover instead of leaving Aura displays empty or later refreshes stuck as pending.
- Cleanse and Purge borders use the same Frame Outline layer as their preview, and Unit Frame dispel borders follow Blizzard's assist rules.
- Group Frame dead and offline backgrounds follow the unit's current state without delayed health-background updates.
- Preserved raid groups use one roster snapshot for sorting and layout, preventing the filled and displayed grids from disagreeing when more subgroups are present than the configured column limit.
- Assistant requests for Out of range opacity, Texture Layer opacity, and Portrait opacity update their own controls.
- Reduced repeated work and temporary allocations in health gradients, dynamic backgrounds, protected text, Aura fallback scans, and Range Fade timers while preserving their update behavior.

## 6.15-beta7 - 2026-09-05

### Highlights

- **Busy group combat now spends less time updating health gradients, dynamic backgrounds, protected text, Aura fallback state, and Range Fade timers.** Existing colors, status transitions, unresolved-Aura discovery, and range sampling behavior are preserved.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_appearance","controlId":"menu2.opt.colors.advanced.appearance.gradient.enabled","settingKey":"general.enableHealthGradient","prepareKind":"","prepareValue":"","query":"health gradient","label":"Health Gradient"} -->

### Fixes & Performance

- Health gradients now reuse bounded native scalar curves for their RGB channels, avoid per-update ColorMixin allocation, and keep constant channels out of the native evaluation path.
- Group health updates no longer repeat an already completed dynamic-background refresh or enter an empty color handoff after the background has been painted.
- Dynamic health backgrounds cache stable alpha inputs and known cache keys, use the native secret-value predicate when available, and forward protected colors directly to their supported rendering sink.
- Protected current, maximum, and percentage text modes now use compiled single-value writers instead of the general multi-value formatter.
- Unresolved Aura fallback scans no longer resynchronize an unchanged active-work state, while later Aura discovery, owner reactivation, and unregister cleanup remain intact.
- Group death-background updates skip cache probes that cannot be reused outside an active frame dispatch while retaining fresh native death and resurrection checks.
- Range Fade keeps an earlier timer when its logical deadline moves later, reducing timer replacement churn without moving range checks or alpha changes forward.

## 6.15-beta6 - 2026-09-04

### Highlights

- **Absorbs and heal prediction can now stay visible when the health bar is faded into the background.** Enable **Keep Absorbs + Prediction Visible** per Unit Frame or for Party and Raid Frames to keep these overlays at full opacity independently from the health fill.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"transparency","controlId":"menu2.uf_player.unit.transparency.alpha_exclude_prediction_bars","settingKey":"player.alphaExcludePredictionBars","prepareKind":"","prepareValue":"","query":"keep absorbs prediction visible","label":"Keep Absorbs + Prediction Visible"} -->
- **Raid and Mythic Raid role sorting can now span the entire raid.** Enable **Sort roles across entire raid** under Group Layout > Sorting to order tanks, healers, and damage dealers across the whole raid instead of within each raid group.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"sorting","controlId":"menu2.gf_layout.group.field.sortrolesacrossraid","settingKey":"gf_raid.sortRolesAcrossRaid","prepareKind":"groupScope","prepareValue":"raid","query":"sort roles across entire raid","label":"Sort roles across entire raid"} -->

### Changes

- Added **Keep Absorbs + Prediction Visible** to Unit Frames and Party/Raid Frames, including profile copy, defaults, previews, search, and Assistant support.
- Added **Sort roles across entire raid** for Raid and Mythic Raid Frames, including defaults, profile copy, locales, search, and Assistant support. Role sorting can now span the full raid with Preserve raid groups or Group + Role, while Party remains unchanged.
- The Boss Preview now displays incoming heals, absorbs, heal absorbs, and absorb text so prediction settings can be reviewed without a live boss.
- The Assistant now understands plain-language requests about a specific Unit Frame and resolves questions, hide commands, movement directions, and opacity controls against the named frame and control.
- Retired pre-6.0 profile conversion and import controls. Existing MSUF 6.x profiles and 6.x Wago imports remain supported; older or unversioned stored profiles are archived instead of entering the active profile list.
- See New Features can now open the exact Player Aura workspace used by the current Aura highlight.

### Fixes & Performance

- Health gradients, texture changes, prediction refreshes, Group Range Fade, and the Boss Preview now preserve the configured health and prediction opacity instead of resetting prediction fills to full or faded health opacity.
- Assistant requests for Out of range opacity, Texture Layer opacity, and Portrait opacity now update their own controls instead of changing health-bar opacity.
- Detached Player Power bars attached or width-synced to Class Resources retain their controller-managed anchor while the Class Resource bar is hidden, preventing position and width jumps after shapeshifting.
- **Text on detached bar** now controls only Power-text placement. It no longer appears disabled merely because Power text is hidden and no longer enables **Show power text** by itself.
- Aura owners that cannot be visible for the current unit stop parsing `UNIT_AURA`; their native registration and unresolved-name work resume only when the owner becomes eligible again.
- Cleanse and Purge borders now use the same Frame Outline layer as their preview, Unit Frame dispel borders follow Blizzard's assist rules, and Purge, cast-by-me, and Retail exact-ID Group Aura ownership retain their intended behavior.
- Group Frame dead and offline backgrounds now follow secret health updates without lagging behind the unit's real state.
- Preserved raid groups build and sort one authoritative roster snapshot per secure-header setup. Their rendered block count now follows the same roster, preventing the filled and displayed grids from disagreeing when more subgroups are present than the configured column limit.
- The Group Layout Sorting card now aligns its Sort Mode dropdown and dependent toggles consistently.
- Interrupted full Aura refreshes arm their recovery before synchronous work and can no longer leave later refreshes stuck as pending after a Lua execution-budget abort.
- Aura recovery remains inside the native factory runtime and preserves the Retail 12.1 hook contracts across refreshes, preventing Aura displays from remaining empty after an interrupted update.
- Class Resource previews can schedule refreshes again after Menu lifecycle cancellation, so movement and position controls continue updating after settings changes.

## 6.15-beta5 - 2026-09-04

### Highlights

- **Auras are visible and recover reliably again in the Retail 12.1 Beta.** Open Player Auras at Buffs > Layout to review the visible Aura lane.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"auras","controlId":"menu2.uf_player.auras.unit-workspace.container-selector","settingKey":"auras3.player.buff.visible","prepareKind":"unitAuraWorkspace","prepareValue":"buff_layout","query":"player buff aura layout visible","label":"Player Auras"} -->

### Changes

- The CurseForge Beta is explicitly published for Retail 12.1.0.

### Fixes & Performance

- Aura recovery remains inside its factory-owned runtime and retains the native 12.1 hook contracts across refreshes, preventing Aura displays from staying empty after an interrupted update.
- Class Resource previews can schedule refreshes again after Menu lifecycle cancellation, so their movement and position controls continue to update after settings changes.
- Extended the Aura and Menu interaction smokes for both fixes.

## 6.15-beta4 - 2026-09-04

### Highlights

- **Retail Aura displays recover instead of remaining disabled when a full refresh exceeds the Lua execution budget.**
<!-- msuf-menu-link: none -->

### Changes

- Retired the complete pre-6.0 profile conversion path and its legacy import controls. Every MSUF 6.x schema-600 profile and the 6.x Wago envelope remain supported; older or unversioned stored profiles are archived instead of being normalized into the active profile list.

### Fixes & Performance

- Full Aura refreshes batch identity-event topology once and arm their next-frame recovery before synchronous work, so a `script ran too long` abort cannot leave every later Aura refresh permanently latched as pending.

## 6.15-beta3 - 2026-09-03

### Highlights

- **The Assistant now understands requests that name one unit frame and then describe the result.** "Show the PvP flag on my target frame", "put the portrait on the left of my player frame" or "the name on my player frame is too small" resolve against that frame's own controls instead of the frame's master toggle or a single matching word.
<!-- msuf-menu-link: none -->

### Changes

- Questions about one control of one unit frame are answered with that control - its page, what it does and its current value - instead of a page-level overview. "Don't show raid markers on my player frame" is read as a hide command, and "upwards"/"downwards" now reach the movement lanes.
- Out of range opacity, Texture Layer opacity and Portrait opacity are no longer written to the health bar's opacity.

### Fixes & Performance

- Aura owners that cannot be visible for the current unit stop parsing every UNIT_AURA update: the native registration is dropped while the owner is ineligible and Blizzard's own reparse restores it, and the spell-name resolver only listens per unit while an active owner still has names to resolve.
- Cleanse and Purge borders draw in the Frame Outline layer band at the Borders highlight detail, so the live border lands exactly where the Cleanse test border draws.
- Unit Frame dispel borders follow Blizzard's own assist check and only appear on units you can dispel; the Purge marker and "cast by me" sensors keep their previous behaviour, and exact-ID group aura lanes drop a native owner per unit on 12.1.
- The dead and offline health background now follows secret health values on Group Frames instead of lagging behind the real state.
- Preserved raid groups take one authoritative roster snapshot per header setup instead of one per block, and the number of laid-out blocks follows the roster so a raid using more subgroups than the configured column limit no longer fills a different grid than it draws.

## 6.15-beta2 - 2026-09-02

### Highlights

- **Raid and Mythic Raid role sorting can now span the entire raid.** Enable **Sort roles across entire raid** under Frames > Party/Raid Frames > Layout > Sorting to order tanks, healers, and damage dealers across the whole raid instead of within each raid group, including with Preserve raid groups.
<!-- msuf-menu-link: none -->

### Changes

- Added **Sort roles across entire raid** to Raid and Mythic Raid sorting with defaults, profile copy, locales, search, and Assistant support. By Role with Preserve raid groups and Group + Role follow the raid-wide order; Party is unaffected.
- The Boss Preview now renders incoming heal, absorb, and heal-absorb bars plus the absorb text so prediction settings can be judged without a live boss.

### Fixes & Performance

- Raid role sorting stays fully out of combat: the raid-wide order is rebuilt only when roles or the roster change outside combat, and Blizzard's secure header applies it natively.
- Tidied the Group Layout Sorting card so the Sort Mode dropdown and its toggles sit evenly inside the card.

## 6.15-beta1 - 2026-09-01

### Highlights

- **Absorbs and heal prediction can now stay visible when Unit Frame health opacity is reduced.** Enable **Keep Absorbs + Prediction Visible** per frame to preserve these overlays independently from the health fill.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"transparency","controlId":"menu2.uf_player.unit.transparency.alpha_exclude_prediction_bars","settingKey":"player.alphaExcludePredictionBars","prepareKind":"","prepareValue":"","query":"keep absorbs prediction visible","label":"Keep Absorbs + Prediction Visible"} -->

### Changes

- Added the matching **Keep Absorbs + Prediction Visible** option for Party and Raid Frames, including profile copy, defaults, previews, search, and Assistant support.

### Fixes & Performance

- Health gradients, texture changes, prediction refreshes, Group Range Fade, and the Boss Preview now preserve the configured health and prediction opacity instead of resetting fills to full opacity.
- Detached Player Power bars attached or width-synced to Class Resources keep using the controller-maintained hidden anchor, preventing width or position jumps when shapeshifting hides the visible Class Resource bar.

## 6.14 - 2026-08-30

### Highlights

- **Health-bar backgrounds can now fill the full bar or only missing health.** The background can be colored independently with Custom tint, Match health bar, Class color, or Health gradient, with matching Unit Frame, Group Frame, and preview rendering.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_background","controlId":"menu2.opt.colors.advanced.background.fill.mode","settingKey":"general.barBgFillMode","prepareKind":"","prepareValue":"","query":"background fill missing health only","label":"Background Fill"} -->

### Changes

- Added Full bar and Missing health only background-fill modes plus independent health-background color sources, while migrating existing profiles without changing their current appearance.
- The Assistant now routes Aura content and filter requests to the Unit or Group Frame that owns them, exposes the See New Features destination directly, and presents ambiguous controls with readable menu breadcrumbs instead of internal identifiers.
- Unit Frame tooltips react immediately when their configured modifier key is pressed or released while the frame remains hovered.

### Fixes & Performance

- Player Castbar interrupt feedback survives the client event order where the cast stops before the interrupted result arrives, without reviving stale casts.
- State Tint controls appear and disappear immediately when their master toggles change instead of requiring the Colors page to be reopened.
- Assistant queues, history, undo, pending choices, workflows, and deferred callbacks are now isolated to the profile that created them, preventing stale work from crossing a profile switch or surviving beyond its conversational context.
- Immediate and deferred Assistant mutations now share the same failure-recovery path so partial work rolls back consistently.
- General Aura guidance no longer competes with frame-local Aura owners, and question-shaped duration-filter requests retain their safe executable choices.
- Aura-name fallback updates skip redundant unit-scan setup when no unresolved additions can benefit from it.
- Opening Unit Frame Power settings no longer errors while building the detached-bar **Text on detached bar** control.

## 6.13 - 2026-08-28

### Highlights

- **Party and Raid Frames now have a curated MSUF Highlights Buff filter.** It shows 122 important offensive, support, defensive, and healer cooldowns from every group member, including short player effects such as Shadow Dance and shared states such as Shroud, while leaving common rotational buffs out. New and Factory-reset profiles use it by default; existing profiles keep their current filter and can opt in.
<!-- msuf-menu-link: {"pageKey":"gf_auras","sectionId":"auras","controlId":"menu2.gf_auras.auras.group-workspace.lane.buff.filters.native.msuf-group-highlights-v1","settingKey":"","prepareKind":"groupAuraWorkspace","prepareValue":"party_buff_filters","query":"msuf highlights buff filter","label":"MSUF Highlights"} -->
- **Focus Kick can now stay visible beside the Focus castbar.** The new option keeps the compact interrupt icon while restoring the matching Focus castbar and its normal cast ownership.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_focus_kick","controlId":"menu2.opt.castbar.global.focus.kick.focus.kick.show.castbar","settingKey":"general.focusKickShowCastbar","prepareKind":"","prepareValue":"","query":"show castbar with focus kick icon","label":"Show castbar with Focus Kick icon"} -->

### Changes

- MSUF Highlights uses one shared immutable catalog and Blizzard's native exact-ID candidate filtering, with no MiniAuras dependency, polling, or recurring roster scans.
- The Assistant now understands German negative determiners, colloquial removal requests, and double negatives, can switch all supported MSUF or Blizzard Unit Frames globally, and retries zero-result setting searches with registered synonyms.
- Assistant Aura actions accept enchant-related inputs and route Aura filter and blacklist requests more precisely.
- Exact Assistant searches recognize registry aliases and complete portrait-control labels.
- Typed HEX colors in the compact color picker now commit on Enter through the same apply path as the visual picker.
- Removed the experimental built-in Rogue APEX developer helper and its retired settings, menu controls, Assistant registrations, and generated metadata.
- The Group Frame preview roster now includes B3NZII.

### Fixes & Performance

- The Player Castbar now ignores interrupted or failed terminal events when no real cast is active, preventing false "Interrupted" flashes during rapid instant-cast spam while preserving normal cast, channel, vehicle, and Empower feedback.
- Focus interrupt and cast trackers reinitialize after the active profile and frames become available during startup.
- Focus Kick castbar state follows the icon lifecycle and clears stale Focus cast ownership when the combined display is disabled.
- Party Frames now honor the configured Units per column and Max columns values instead of forcing a single secure column, including future combat-safe secure-header capacity.
- Live Party, Raid, and Mythic Group Frame blocks clamp their actual rendered footprint across scale and anchor combinations without rewriting SavedVariables; Edit Mode and previews keep the configured point semantics, and unavailable protected geometry fails closed.
- Party-style Arena Group Frames fail open to Blizzard's secure roster while the Arena or Shuffle roster is temporarily incomplete instead of publishing an unusable partial name list.
- Group Range Fade re-queries the bound member on native range events in PvP instances and refreshes its event route when the instance context changes.
- Unit Range Fade reuses unchanged poll sets across movement and identity edges instead of rebuilding or duplicating scheduler work.
- Player Power current-value text retains its resolved resource identity through form, vehicle, and explicit Mana handoffs.
- The Player Resting indicator refreshes when its frame becomes visible after a hidden zoning transition, without adding polling or permanent update work.
- Aura-name fallback scans coalesce to one pending unit scan and skip update-only or removal-only events that cannot resolve a new alias.
- Heal-prediction stripes use a specialized full-health path and avoid redundant secret checks and overflow work.
- Assistant ambiguity handling fails closed for conflicting colors, cross-frame wording, contradictory movement, partial compound commands, and misleading numbers in control labels instead of applying unrelated settings.
- Exact setting, location, and purpose questions outrank generic concept guidance so profile-copy, Aura, status-indicator, castbar, and frame-specific requests reach their precise owner.
- Safe Assistant questions preserve their original polarity and capability intent across page-context routing instead of becoming setting changes.
- Full portrait control wording resolves to the intended Unit or Group Frame portrait control.
- Read-only Assistant definition, location, relationship, and diagnostic requests stay off broad mutation indexes, while explicit numeric movement remains on bounded routes.
- Assistant clarification choices survive repeated classification instead of being lost through a cached provisional read-only result.
- The Assistant's unloaded-Menu Group copy path now mirrors the native chunked health and power fill fields while excluding anchor and migration-only state.
- Exact-ID group buffs remain available on follower-dungeon Party NPCs under Blizzard's Retail group-member identity contract instead of being hidden by the old assist gate.
- Durationless curated states such as Shroud recipient membership bypass generic Hide Permanent and Maximum Duration restrictions, while every other Group Aura filter keeps the saved restrictions.
- Exact-ID candidate filters are installed before any broad native filter transition, avoiding an intermediate unrestricted Helpful-aura refresh.

## 6.12 - 2026-08-23

### Highlights

- **Boss Range Fade can now update up to 20 times per second.** The new Boss update-rate slider keeps the adaptive standard cadence at zero or continuously checks visible Boss Frames from 1 through 20 updates per second.
<!-- msuf-menu-link: {"pageKey":"uf_boss","sectionId":"range_fade","controlId":"menu2.uf_boss.unit.range_fade.update_rate","settingKey":"boss.rangeFadeUpdateRate","prepareKind":"","prepareValue":"","query":"boss range update rate","label":"Updates per second"} -->
- **Class Resources can now keep Player Power Automatic or explicitly display Mana.** The new Displayed resource dropdown preserves the existing class/spec behavior in Automatic mode, while Mana keeps the Player power surface on its Mana pool whenever the character has one.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"power_bar","controlId":"menu2.uf_player.unit.power.resource_source","settingKey":"player.playerPowerSource","prepareKind":"","prepareValue":"","query":"mana automatic displayed resource","label":"Displayed resource"} -->
- **Class Resource text can now show Current, Maximum, or Current / Maximum.** The new Resource text selector keeps Automatic as the untouched resource-specific default, while explicit modes change only the central resource value.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_visuals","controlId":"menu2.classpower.advanced.style.text.mode","settingKey":"bars.classPowerTextMode","prepareKind":"classPowerStyleTab","prepareValue":"text","query":"class resource text mode","label":"Resource text"} -->
- **MiniAuras and MiniCC now work with MSUF Party and Raid Frames again.** The event-driven frame provider refreshes only when the authoritative Group Frame registry changes, without polling the roster or frame list.
<!-- msuf-menu-link: none -->

### Changes

- Added Automatic, Current, Maximum, and Current / Maximum formats for the central Class Resource value. Rune timers, Ebon Might duration, and the Ironfur stack counter retain their native formats; previews and the Assistant mirror the selected mode.
- The Player Power resource selector is shared between Player Power and Class Resources, follows vehicle-resource handoffs, and is supported by previews, reset/undo history, search, and the Assistant.
- Preserve Raid Groups now creates a separate secure header for each physical raid subgroup, retaining empty subgroup geometry and the selected Index, Name, or Role sorting inside each group. Scanning, Edit Mode bounds, visibility, and runtime layout cover every active subgroup header.
- Retired unused legacy Class Resource text-format fields from existing profiles and generated fallback metadata.

### Fixes & Performance

- One-icon aura lanes now use Blizzard's one-frame AuraSlot primitive instead of allocating a ten-frame AuraGroup pool; weapon-enchant and custom-priority lanes keep their specialized group behavior.
- Aura identity-event topology changes are batched across secure Group Frame header scans, resolved aura-name registrations survive unchanged layout refreshes, and redundant native full-aura refreshes were removed.
- Target name and health text now resolve protected PvP class tokens through Blizzard's native class-color object without comparing or caching secret-backed RGB values.
- Standard Boss Range Fade retains its adaptive 0.75/2-second checks, while a custom rate accelerates only visible Boss Frames through the existing scheduler. Custom rates are visually distinguished and show a once-per-menu-session performance warning.
- Boss encounter lifecycle bursts now coalesce Unit Frame identity, AuraContainer identity, and Range Fade reconciliation into next-frame refreshes instead of repeating synchronous work for every Boss token.
- Group threat-role changes refresh only the affected border and corner-indicator domains, and Group Adapter header scans retain their standalone single-header fallback.
- Rounded native dispel-overlay masks are fully configured before Blizzard takes ownership and are recreated through the cold Auras3 refresh path after rounded-frame setting or media changes.
- The global Castbar preview canvas is taller so below-bar text, thick outlines, and vertical icon offsets are no longer clipped.
- The GCD indicator now rejects protected or otherwise non-plain spell IDs before lookup instead of allowing them into Lua table indexing.
- Explicit Player Mana ownership no longer creates a duplicate Alternative Mana bar, survives vehicle and module lifecycle transitions, and keeps live bars, text, colors, Class Resource previews, and Unit Frame previews on the same displayed resource.
- Class Resource, Player HP, Alternative Mana, detached-power width, and power-text controls now refresh their dependent enabled states immediately after changes, resets, undo, or Assistant application.
- Gameplay configuration caching now follows the active profile table, and a failed gameplay apply can no longer leave later apply requests permanently blocked.
- See New Features now reports the correct compact and full-history version ranges for 6.11.

## 6.11 - 2026-08-21

### Highlights

- **Expanded Buff Tracking is back for Custom 1-3 aura containers.** Every whitelisted spell keeps a fixed slot, missing buffs show as dimmed placeholders, and the same slots can securely cast spells or use bound items when clicked.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"auras","controlId":"menu2.uf_player.auras.custom-container.reminder.enabled","settingKey":"auras3.customContainers.perUnit.player.items.1.placed.reminderEnabled","prepareKind":"unitAuraWorkspace","prepareValue":"custom1_setup","query":"buff reminder fixed slots","label":"Buff Reminder"} -->

### Changes

- Buff Reminder accepts Spell IDs, spell links, item links, and separate tracked-spell/item-action pairs. Player reminders can also track Main Hand and Off Hand temporary enchants, filter out spells the current character cannot apply, and pin shared consumables with **Always show**.
- Main Hand and Off Hand enchant reminders now show their remaining time and a shaped cooldown swipe. A configurable 5-240 minute duration keeps the swipe proportional after login or reload, while the native duration binding updates without polling.
- Reminder slots follow whitelist order, preserve their positions as auras appear or expire, and keep their secure click bindings fixed outside combat without polling or recurring aura reads.
- Localized the complete Buff Reminder setup, whitelist actions, weapon-enchant controls, status text, and tooltips across all 12 supported locales.
- The Assistant can now execute explicit multi-control requests clause by clause, including comma-separated and shared-scope commands, while continuing to fail closed for questions, planning requests, incomplete values, and ambiguous fragments.
- Menu pages, accordion sections, and Back/Forward navigation now switch immediately without transition fades or a recurring discovery pulse.

### Fixes & Performance

- Fixed Friendly Target Range Fade becoming inaccurate in instanced combat when Blizzard temporarily stops returning a fresh range result. MSUF now keeps the last authoritative result until a native range event or a real target change supplies a replacement, without adding polling, timers, or an open-world fallback path.
- Castbars reuse unchanged manager topology and boss-frame geometry validation, resolve cast activity once per update, and share the player's plain interrupt-cooldown status across same-frame Target, Focus, and Boss refreshes.
- Player-first role-sorted Party Frames now wait for a complete Arena roster before publishing their secure name list and refresh on Arena match-state and unit-name transitions; the additional listeners remain disabled in PvE.
- The Assistant no longer mistakes player-count ranges inside Group Frame scale labels (such as 1-10 Players) for a requested value when none was supplied.
- Fixed Elemental Shamans seeing Maelstrom on both resource bars. While Maelstrom owns the Class Resource row, the Player power bar now consistently displays Mana across fill, current value, maximum, percentage, text color, and event filtering; disabling that row or entering a vehicle restores the primary resource.
- Applied the same resource-ownership transition to Shadow Priest Mana/Insanity and cleared both overrides when the Class Resource module shuts down.
- Made third-party cooldown-viewer and external-frame anchoring safe when 12.1 returns protected geometry. MSUF validates foreign frames once, shares one stable proxy between Unit Frames, and freezes that proxy at the combat edge instead of repeatedly touching every consumer.
- Boss castbars now prewarm at most one hidden bar per rendered frame when an encounter starts, avoiding one large synchronous layout burst while retaining authoritative validation when a real cast begins.
- Aura-name fallback scans are coalesced to one frame and permanently retire each resolved alias until the container configuration changes, removing repeated name lookups from unrelated full aura updates.
- Aura menu search now opens the Filters tool correctly for Player Defensives and Target Dots instead of falling back to Setup.
- Rounded Unit Frames no longer read the protected parent of Blizzard-owned dispel-overlay textures; the safe owner is captured before the region becomes forbidden and reused when masks are applied.
- Group Frame previews keep their generated character names when ordinary player-unit events refresh the dummy frames outside Edit Mode.

## 6.1 - 2026-08-19

### Highlights

- The **Raid Group** indicator now has its own Size slider in Status icons, on every frame that can show it. It used to render at the frame's name font size with no way to change it; an untouched profile keeps that size, so nothing moves until you drag the slider.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"status_icons","controlId":"menu2.uf_player.unit.status.selected.size","settingKey":"player.raidGroupNameSize","prepareKind":"unitStatus","prepareValue":"raidgroupname","query":"raid group size","label":"Size"} -->

### Changes

- Separated the **Augmentation Evoker** resources: Ebon Might now renders on the Player power bar, Essence is an ordinary Class Resource, and Mana moves to Alternative Mana. The Ebon Might bar takes its height, position, texture, background, border and text from the Player Power settings; only its fill colour still comes from the Ebon Might colour entry.
- Class Resource width, offsets, pixel snapping and cooldown anchoring finally apply to an Augmentation Evoker's Essence bar; it used to silently copy the power bar's width and anchor and ignore those settings.
- Turning the Player Power bar off now also turns off the Ebon Might display instead of leaving an empty bar behind.
- Ebon Might's bar and duration text follow live setting changes instead of freezing at the values they had when the native aura slot was first created.
- Added a **Power width** slider to the Class Resources > Player Power card, where Width mode "Manual" previously had no width to set. Dragging it releases *Sync width to Class Resource*, because that sync outranks an explicit width.
- Switching the **Active profile** now offers a UI reload: frames re-apply at once, but settings that are only read at load time otherwise keep the old profile's values until the next reload.
- The group preview **LAYERS** chips now apply to the preview frames drawn on screen as well as to the preview box in the menu, and Shift-click solo shows only that one element on them.
- Cooldown and stack numbers on the preview's aura icons follow the CD/Stack chip, and the chip is greyed out when no enabled aura lane prints a timer or stack count.

### Fixes & Performance

- **Power text** on the Target, Focus, Pet and Boss frames follows the unit you are actually on again. With *Colour power text by type* enabled the colour was resolved once and then kept across every target change, so a Focus or Rage target could stay on the previous target's colour, or sit on Mana blue for the rest of the session (#125). Frames with the power bar switched off were affected the most, because they had no bar to take fresh resource data from.
- Power text no longer falls back to the Mana colour when a unit reports no resource at all. It renders the configured text colour instead, which is what those slots show with colour by power type switched off.
- **Boss frames** no longer freeze at the range fade they happened to have when the pull started. Boss units have no range event of their own, so the periodic check behind *Enable Range Fade* now keeps running in combat instead of stopping at the encounter start.
- The range fade check now retires completely once nothing is left to sample. Only units MSUF has no range event for keep the timer running, so a state without such a unit costs nothing while idle instead of waking up every 0.75 to 2 seconds.
- The Assistant can see and set the **Power width** slider again. Its generated control schema had not been rebuilt since the slider landed, so the one control added this cycle was missing from everything the Assistant can reach by name.
- The Assistant can now drive the **Active auras on this frame** dropdown in the blacklist workspace. It was the only control in that section it could not see, so a live scan could be started and blocked by hand but not by request.
- Aura name resolution compiles its alias list once per container instead of rebuilding an iterator on every event, which is the hot path whenever the client falls back to a full aura update in a raid.
- The over-absorb glow decides once per render pass whether the absorb value is protected, instead of re-checking it at every branch that writes to the bar.
- Fixed a spell indicator's health-bar highlight covering the player name and the aura icons on live Group Frames, while the menu preview drew the same effect correctly underneath (#123). The effect rode along whenever its native aura container was re-levelled, so opening the settings or changing zone could flip the order either way; it now keeps the Layer it was configured with.
- Full-Frame effect previews in the Group preview and in Edit Mode now paint through the same renderer the frames use, so Glow shows its real halo instead of four flat edges and Pulse animates with its live opacity.
- Changing a spell indicator's **Display as** shape now re-gates that section right away; controls belonging to the previous shape, such as Icon Effect, could stay visible until an unrelated click refreshed the page.
- Colour changes on the Colors page now repaint the Resources strip in the preview immediately instead of leaving it on the previous colours until the tab was rebuilt.
- Fixed a raid frame block not staying where it was placed in Edit Mode: the saved position was converted between two internal formats with mismatched roster counts and drifted by up to 162 pixels, and a click that never moved could permanently lock the conversion out.
- Long castbar spell names are now shortened with a visible ellipsis that respects the bar width instead of being clipped by the renderer at an unpredictable spot (#121); a 23-character name could previously disappear completely under a 25-character limit, because the client cuts a bounded line at a glyph-dependent position.
- Turning off a castbar's cast time hands those pixels back to the spell name instead of leaving the gap reserved, so names truncate far less often.
- Fixed an Augmentation Evoker's player health bar shrinking by the extra composite height, and the power bar showing frozen Mana numbers under the Ebon Might duration text.
- If the UI starts in combat and the native aura container cannot be created, an Augmentation Evoker's power bar falls back to a normal Mana bar and retries after combat instead of showing an empty bar.
- The raid preview shows the correct group number on each preview frame instead of numbering members 1-5 within every group.
- The power colour swatch on the Global Fonts page shows an Augmentation Evoker's real power token instead of a hard-coded Essence colour.
- The castbar name shortening no longer builds a cache key string on every text write.

## 6.09 - 2026-08-17

### Highlights

- Added dynamic **Custom Priority** ordering for **Dots on target** and Custom 1-3 aura containers, keeping the configured spell order compact and stable as tracked auras appear or expire.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"auras","controlId":"menu2.uf_target.auras.custom-container.custom4.ordering.debuff-sort-method","settingKey":"auras3.customContainers.perUnit.target.items.4.placed.sortMethod","prepareKind":"unitAuraWorkspace","prepareValue":"custom4_behavior","query":"dots on target custom priority","label":"Custom Priority"} -->
- Added a **combat aura scanner** to the Unitframe blacklist workspace: one click closes the menu, keeps capturing every blockable aura with its icon until combat ends, then reopens the menu with the collected list, ready to block.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"uf_target_aura_lists","controlId":"menu2.aura_lists.card","settingKey":"","prepareKind":"coreAuraList","prepareValue":"debuff","query":"target debuff blacklist","label":"Combat scan"} -->
- Manual blacklist entries are now verified by **Spell ID** against the live unit: when your cast's ID differs from the aura's actual ID, MSUF warns and offers to block the real aura ID instead.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"uf_target_aura_lists","controlId":"menu2.aura_lists.card","settingKey":"","prepareKind":"coreAuraList","prepareValue":"debuff","query":"target debuff blacklist","label":"Blacklist"} -->
- Added an optional **Show spell IDs in aura tooltips** toggle that keeps the native 12.1 tooltip option enabled across logins.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_tooltips","controlId":"menu2.opt.misc.global.setting.tooltip.show.aura.spell.ids","settingKey":"general.tooltipShowAuraSpellIDs","query":"spell ids","label":"Aura tooltip spell IDs"} -->
- Added an optional **Boss Number** status indicator so boss frames can show their encounter index directly on the frame.
<!-- msuf-menu-link: {"pageKey":"uf_boss","sectionId":"status_icons","controlId":"menu2.uf_boss.unit.status.selected.enabled","settingKey":"boss.showBossNumberIndicator","prepareKind":"unitStatus","prepareValue":"bossNumber","query":"boss number","label":"Boss Number"} -->

### Changes

- Moved aura ordering out of Style into dedicated, scope-aware **Ordering** workspaces for Unit Frames, Group Frames, custom aura containers, and external defensives, with draggable priority rows that snap to their new slot.
- Added a live **Active auras on this frame** dropdown to the blacklist with one-click blocking, a Rescan button, and a session capture list; scans run only on click.
- Extended the **Maximum duration** filter to every aura lane on unit and group frames, including Buffs, Tracked Buffs, and External Defensives.
- Reworked pandemic-window Full-Frame effects for tracked DoTs to bind to the visible aura buttons themselves, including portrait mode.
- Replaced Aura list scrollbars with the consistent MSUF scrollbar style and exposed Ordering options directly without a redundant accordion.
- Added Blizzard's **NEW** badge to the **See New Features** button, shown until the bundled release notes have been opened.
- Added Deathstalker's Mark for Rogues and Atmospheric Exposure for Druids to the tracked target-effect presets, and corrected the Balance Druid presets for Moonfire (`164812`), Sunfire (`164815`), and Atmospheric Exposure (`430589`).

### Fixes & Performance

- Fixed the combat timer not being movable while its position was unlocked.
- Added a tooltip to the combat timer's **Lock position** toggle explaining how positioning works.
- Fixed the Combat Enter/Leave text vanishing after every combat transition while unlocked; it now stays visible as its movable handle.
- Fixed gameplay mover offsets drifting when the moved element was anchored to a scaled frame, and dragging a mover now repaints its X/Y sliders live.
- Scanning respects Blizzard's instanced-content restrictions: encounter, Mythic+, and PvP lockdowns show a clear notice pointing to the curated presets and resume automatically instead of erroring.
- Scan results state how many auras Blizzard hides as secret; hidden auras cannot be identified or blocked by any addon, so everything blockable is always captured.
- Fixed Edit Mode arrow-key nudging for Custom 1-4 aura containers, including shared boss-frame positioning.
- Fixed Spell Indicator controls from an inactive display type remaining visible after selection or preview changes.
- Kept Custom Priority ordering and blacklist scanning fully event- and click-driven: no polling, no recurring `OnUpdate` work, and nothing added to combat hotpaths.

## 6.08 - 2026-08-16

### Highlights

- Added optional profile-wide custom colors for **Magic, Curse, Disease, Poison, and Bleed** across Unit and Group Frame dispel visuals while preserving Blizzard's native defaults whenever no override is enabled.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_auras","controlId":"menu2.opt.colors.advanced.auras.dispel.magic.color","settingKey":"general.dispelTypeColorOverrides.Magic","prepareKind":"","prepareValue":"","query":"magic dispel color","label":"Magic color"} -->
- Added an optional, class-colored interrupter name beside the castbar's interrupted state.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"castbar","controlId":"menu2.uf_target.unit.castbar.show_interrupt_source","settingKey":"target.showInterruptSource","prepareKind":"unitCastbarTab","prepareValue":"general","query":"show interrupter name","label":"Show interrupter name"} -->
- Added configurable AFK timers to Unit and Group Frame status text.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"status_icons","controlId":"menu2.uf_player.unit.status.selected.enabled","settingKey":"player.statusAFKTimerEnabled","prepareKind":"unitStatus","prepareValue":"statusAFKTimer","query":"afk timer","label":"AFK Timer"} -->
- Added an optional Player Frame **Stance** text indicator for warrior stances, paladin auras, druid forms, and other native stance-bar forms.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"status_icons","controlId":"menu2.uf_player.unit.status.selected.enabled","settingKey":"player.showStanceIndicator","prepareKind":"unitStatus","prepareValue":"stance","query":"stance","label":"Stance"} -->
- Added explicit **Uniform** and **Width & height** portrait sizing modes for Unit and Group Frames while preserving existing portrait geometry during migration.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"portrait","controlId":"menu2.uf_player.unit.portrait.portraitsizemode","settingKey":"player.portraitSizeMode","prepareKind":"unitPortraitTab","prepareValue":"geometry","query":"portrait size mode","label":"Size mode"} -->
- Added configurable edge softness for circular, rounded, and diamond portraits, with matching Unit Frame, Group Frame, and preview rendering.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"portrait","controlId":"menu2.uf_player.unit.portrait.portraitedgesoftness","settingKey":"player.portraitEdgeSoftness","prepareKind":"unitPortraitTab","prepareValue":"border","query":"portrait edge softness","label":"Portrait edge softness"} -->

### Changes

- Added an optional **Slug** font rendering mode for clearer, more consistent text across Unit Frames, Group Frames, Castbars, Class Resources, and other MSUF text.
- Applied custom Dispel colors consistently to Unit Dispel Overlays, Group Dispel Overlays, Dispel Highlight Borders, MSUF Dispel symbols, Edit Mode, and every matching Menu preview.
- Added `:::` color shortcuts to Unit Dispel Overlay, Group Dispel Overlay, and Highlight Borders for direct access to the matching global Dispel colors.
- Kept original Blizzard and MSUF Dispel artwork for default colors; tint-neutral MSUF symbol assets are selected only for Dispel types with an active custom override.
- Replaced the toolbar's **New Task** action with a dedicated **See New Features** changelog page. Highlighted feature sentences now link directly to their exact MSUF Menu controls and subcategories.
- Localized the new Dispel colors, AFK timer, stance, portrait sizing, portrait edge-softness, and related controls across all 12 supported locales.
- Updated Assistant registrations, profile behavior, copy/reset handling, search routing, generated coverage data, and static search data for the new controls.
- Added daily GitHub synchronization from Retail `main` to the Classic repository, clearer sync-failure reporting, and required versioned Classic validation.
- Added manual release-channel recovery support to the GitHub release workflow.

### Fixes & Performance

- Updated Spell Indicator filters in place through Blizzard's public AuraSlot setter, avoiding unnecessary restricted AuraButton and container rebuilds when only a friendly/hostile filter changes.
- Fixed custom MSUF Dispel symbols becoming black or incorrectly multiplied after recoloring. Custom overrides now use tint-neutral, alpha-identical companions, while unchanged colors continue using the original assets.
- Fixed Group Frame absorb overlays ignoring the configured opacity.
- Fixed aura icon zoom scaling when a Debuff border is active, including runtime and preview rendering.
- Fixed the Castbar General tab height after adding the interrupter-name option.
- Changed Target and Focus castbar identity refreshes from deferred callbacks to direct synchronous updates.
- Cleared the castbar driver's unused `OnUpdate` script once during construction instead of repeating the native transition on target swaps.
- Fixed player Unit Frames showing the fallback blue or another incorrect health color for identity-restricted PvP targets by routing every player class through Blizzard's native secret-safe class-color pipeline.
- Fixed restricted Race and Class status text showing a unit name or blank value by using Blizzard's stable identity return directly when localized identity text is protected.
- Streamlined Unit Frame identity refreshes across bars, portraits, status text, regular text, and range fading so unchanged identity state avoids redundant work.
- Skipped player-only nickname-provider APIs for NPC units while retaining supported NPC nickname sources.
- Fixed Arena Group Frames using Raid instead of Party configuration across runtime, Blizzard-frame ownership, Edit Mode, and previews.
- Fixed exact-ID aura indicators mixing friendly and hostile filters after switching targets.
- Limited PvP indicator runtime to Arenas, Battlegrounds, and War Mode, removing unrelated faction and PvP-timer event traffic outside those modes.

## 6.07 - 2026-08-15

### Highlights

- Expanded **Texture Layers** into three independently configurable, HP-reactive decoration slots with shared gradients, threshold colors, opacity rules, target/combat conditions, presets, and runtime-faithful previews.
- Added **League of Legends-style Health and Power loss feedback** for Unit and Group Frames. Bars update immediately while a configurable trailing chunk shows recently lost Health or spent Power without polling.
- Added profile-wide controls for Blizzard's Player Buff Frame and normal Debuff icons while keeping Private Auras and Deadly Debuff warnings available.

### Changes

- Added direct Edit Mode popup controls for Custom Aura 1-4, Dots on Target, and Player Defensive Buffs, including position, size, spacing, reset, undo, Boss synchronization, and Menu focus.
- Restored Spell Indicator bars with Blizzard's native aura-duration StatusBar, configurable growth direction, smoothing, timer text, geometry, color, alpha, and layer.
- Increased the Menu Back and Forward buttons for easier navigation.

### Fixes & Performance

- Fixed Group Aura lanes and Spell Indicators remaining visible for offline, phased, distant-map, or different-instance members. Presence updates remain coalesced and event-driven.
- Fixed Unit Aura preview handles requiring a second click before their X/Y controls appeared after switching lanes. The first click now survives the settings-page rebuild.
- Fixed Target of Target identity and color events being routed through the Target frame without unit filtering. Updates now listen only to `targettarget`, and foreign unit events can no longer recolor the Target health bar.
- Fixed Texture Layer controls writing to the wrong slot and protected HP-driven alpha values being cached or compared from Lua.
- Fixed Spell Indicator icon, bar, glow, and full-frame effect ownership, opacity, cleanup, preview parity, and layer ordering.
- Fixed Level, Race, Class, and other name-relative status text drifting away from shortened or repositioned Unit Frame names.
- Fixed stale Player portraits, Unit Aura settings writing to the wrong lane, and Objective Tracker state leaking through MSUF's Edit Mode bridge.
- Fixed Class Resource preview text handles becoming trapped behind higher-layer bar visuals.

## 6.06 - 2026-08-13

### Changes

- Added a **Non-Player Auras** Debuff filter for Unit and Group Frames, including Menu, profile import, diagnostics, and Assistant support. It keeps encounter and environment Debuffs while excluding effects caused by players or player pets.

### Fixes & Performance

- Fixed an edge case where Player, Target, Boss, and other Unit Frame health text remained hidden after importing profiles with a conflicting obsolete visibility value. Current profile settings now always win, while legacy-only profiles retain their previous behavior without profile rewrites or recurring runtime work.
- Fixed the MSUF Game Menu button using mismatched dimensions and styling. It now follows the active Game Menu button template, size, font, and EllesmereUI skin without stretching.

## 6.05 - 2026-08-13

### Highlights

- Reworked Augmentation Evoker resources into one coherent Player Power surface: segmented Essence remains visible while Ebon Might uses its own native duration row. Runtime, embedded and detached layouts, rounded styling, text layers, Menu previews, search, and the Assistant now share the same geometry and ownership.

### Changes

- Added Unit Frame load conditions for **No target** and **Out of combat and no target**, including Copy To, search, diagnostics, and Assistant control.
- Added a dedicated Class Resource text layer so resource numbers, Rune times, and Ebon Might duration text can be ordered independently from the resource bar and normal Player Power text.
- Added a delayed warning with a direct settings shortcut when Unit Frames are configured to follow Essential Cooldowns but no supported Blizzard or third-party cooldown anchor is active.

### Fixes & Performance

- Fixed Spell Icon Full-Frame Effects ignoring their configured element layer. Effects now use a frame-local surface so their 0–30 layer orders correctly against bars, text, and other Unit Frame elements.
- Fixed helpful and hostile Group Aura owners retaining invalid exact-ID assignments after assistability, roster-presence, or instance transitions. Updates remain event-driven and fail closed without polling or restricted Aura reads.
- Fixed Interrupt Ready colors and Focus Kick state becoming stale when a protected cooldown completed. MSUF now uses Blizzard's native duration completion callback with a one-shot fallback and ignores unrelated cooldown events.
- Fixed Group Range Fade briefly treating members from another instance or phase as in range after portal and party-presence transitions.
- Fixed Castbars jumping when switching between Unit Frame anchoring and independent Edit Mode placement.
- Fixed later canonical Aura profile revisions being mistaken for legacy data eligible for the original Aura reset.
- Refreshed cached Menu pages when reopening MSUF, made exported profile strings immediately selectable for copying, and exposed the HEX value in the compact color picker.
- Improved Assistant handling for direct control wording, target-aware visibility requests, outline sizing, background textures, and maximum-health-loss textures.

## 6.04 - 2026-08-13

### Highlights

- Reworked Unit Frame Auras around explicit lane ownership. Every Buff and Debuff lane now owns its exact layout, filtering, text, effect, and visibility settings, while icon appearance remains global by Aura type. Existing profiles retain their visible setup, and runtime, Menu, Edit Mode, search, and the Assistant now use the same ownership model.
- Added a profile-specific option to disable Northern Sky Raid Tools nicknames on MSUF frames without changing NSRT or its settings. The integration remains enabled by default and can also be controlled through the Assistant.

### Fixes & Performance

- Reduced recurring work on frequent Health and Texture Layer events. Health prediction and text followers now skip already-pending updates, while dynamic Texture Layers refresh only affected slots, use color-only updates where possible, and reuse their runtime objects.
- Fixed the Elite Indicator missing from Unit Frame previews. Elite, Rare Elite, Rare, and Boss classifications now use their matching Blizzard icons in runtime and previews while sharing one position, size, and layer.
- Fixed identity-dependent Aura displays becoming stale after taxi transitions and helpful Group auras remaining visible when their caster identity could no longer be verified out of range. The existing range and lifecycle events now refresh them without polling.
- Fixed sorted or filtered Raid headers temporarily omitting roster members when unit-name data lagged behind the authoritative Raid roster. MSUF now waits for a complete name list and otherwise falls back to Blizzard's native roster path.
- Fixed Tracked Buffs silently inheriting the normal Buff container's sort method and direction instead of using their own ordering.
- Fixed Group Frame preview borders not repainting immediately, and fixed rounded borders overwriting active Aggro or Dispel test colors after the preview refresh.
- Kept reload-required popups above the MSUF options window and expanded Unit Frame Basics sections so their controls no longer clip.
- Improved the disabled Options-module error so it tells the user to enable MSUF Options in Blizzard's AddOns menu.

## 6.03 - 2026-08-12

### Highlights

- Track any group buff from any specialization. Group Frame Spell Icons now provide a shared All Specs workspace, so entries such as Feint can be configured once and remain active across every character specialization.

### Changes

- Multi-Spec now exposes all 40 Retail specializations. Custom Aura IDs can also be added to an individual specialization, allowing a Holy Priest configuration, for example, to track Feint (`1966`) on another group member while **Only show my casts** is disabled.
- Added a curated, class-wide Big Defensive Spell-ID filter for friendly Unit and Group Frames, with Blizzard's native classification as the restricted-data fallback. Aura classification choices are now mutually exclusive while **Only mine** and **Also include nameplate-only** remain explicit modifiers, and Menu, search, and the Assistant share the same contract.
- Added direct Assistant control and cold-path diagnostics for Unit Frame Buff and Debuff Full-Frame Effects. Menu and Assistant now share the same effect choices without polling or reading protected native Aura visibility.

### Fixes & Performance

- Fixed Target of Target and Focus Target health bars and names losing class colors when WoW protects dependent-unit class data in combat. Protected colors now flow directly through Blizzard-native color sinks without polling or persistent secret-value caches.
- Fixed Health and Power gradients missing or differing in Unit and Group previews. Embedded, detached, and rounded Power previews now reuse the same gradient composition as runtime rendering.
- Fixed Level, Race, and Class text in Unit Frame previews using the default preview font instead of the selected unit font.
- Made Cleanse Border changes request the required UI reload.
- Kept the Player Castbar provider selectable in the Bars menu.
- Fixed native Aura containers triggering a forbidden `EventRegistrations` error during Unit Frame aura setup.
- Improved the ownership handoff between MSUF and Blizzard Party/Raid frames. Provider and fallback changes now return frames reliably through Blizzard's own lifecycle and request the required UI reload.
- Fixed Clique and other click-cast providers losing their Unit Frame bindings after profile or configuration updates. MSUF now preserves provider-owned secure click attributes after the initial fallback setup.
- Isolated Group Spell Indicator preview positions from live saved positions.
- Restored continuous Devourer class-resource updates and removed obsolete partial-update ownership from the resource pipeline.
- Fixed Icicles showing an Aura icon over Class Resources or retaining incorrect stack counts. Icicles now refreshes the exact player Aura on each Aura change, while protected Icicle and Maelstrom Weapon counts fill their pips through Blizzard's native StatusBar clamping without Lua comparisons.
- Fixed Tip of the Spear showing incorrect stacks after current Survival Hunter spenders and Takedown with Twin Fangs. Stack tracking now also expires correctly without protected Aura reads.
- Fixed native Auras, Spell Indicators, and Aura-based Class Resources becoming stale or retaining incorrect durations after cinematics and entering the world. Lifecycle refreshes are now coalesced and event-driven without polling.
- Refreshed Unit Frame names immediately after anchor changes.
- Restored live Group frames correctly after preview roster handoffs.
- Honored configured Aura layers for fixed Group slots.
- Fixed the animated Resting symbol trying to use an unavailable Blizzard atlas; unsupported clients now fall back safely.
- Fixed Unit Frame Edit Mode quick actions applying stale compiled settings after size, position, reset, copy, or detached Power changes.

## 6.02 - 2026-08-11

### WoW 12.1 Release Highlights

- Split Unit Preview Buffs and Debuffs into independent layers with correct handle-to-menu routing, and expanded the frame-local Debuff blacklist presets.
- Added Blizzard-native Ebon Might duration text plus safe, independently configurable Alternative Mana width geometry across runtime, previews, search, and the Assistant.
- Made Blizzard's animated Resting symbol part of the fresh default profile while preserving existing profile choices and live Resting state.
- Reworked the upgrade-highlight tour around real Back/Forward navigation and added Assistant commands that can restart a skipped or completed tour.

### Fixes & Performance

- Fixed nickname-provider fallback refreshes so updated names reach the correct Unit and Group Frames without broad polling.
- Guarded secret Player Health values before Class Resource logic can inspect them in combat.
- Fixed Texture Layer target refreshes, rounded clipping, true-outline geometry, rounded preview edges, and Castbar preview text positions after live setting changes.

## 6.0-RC18 - 2026-08-09

### Changes

- Added a versioned nickname-provider API for Unit and Group Frames. Providers are priority ordered, cached, event-driven and deferred safely across combat; the bundled Northern Sky Raid Tools adapter now uses the same public contract.
- Documented the supported Nickname and Edit Mode provider APIs for addon authors in the README.

### Fixes & Performance

- Fixed Boss Frame health, power, background and border geometry moving or leaving the screen after a combat reload (#77). Pixel-snapped regions now remain attached to their secure frame owner.
- Fixed Boss castbar spell-name shortening being ignored at runtime and in Edit Mode previews (#78), including the renderer-only path required for secret combat values.
- Fixed Edit Mode always showing the Boss castbar leading-edge spark even when the setting was disabled (#79). The animation no longer overrides the cold style owner every tick.
- Fixed detached Boss castbars appearing outside the Unit Preview (#80). The preview projects the applied runtime relationship without changing the saved absolute position.
- Fixed Player Defensives being re-enabled by Menu normalization after the user disabled them. Runtime, Menu preview and Edit Mode now honor the same master switch, while tracked Target DoTs keep their disabled configuration preview.
- Fixed Player search routes treating the `layer` substring inside `player` as a Text section request. Portrait and other exact results no longer open an unrelated accordion or rebuild the page unnecessarily.
- Fixed explicit guided-setup phrases containing topics such as profiles being consumed by text creation guidance instead of opening the native guided setup.

## 6.0-RC17 - 2026-08-09

### Changes

- Fresh and reset profiles now start from the native 6.0 Aura model. Focus Auras are enabled by default with 3 Buff and 4 Debuff slots, matching the useful Target/Boss baseline while keeping the Focus-specific placement.
- Edit Mode X/Y fields now use one visual screen-center contract for Unit Frames, Castbars, Auras, Group Frames and external elements. Resizing an element keeps the displayed position stable.
- Retired Assistant controls for old Auras2 reminders and incompatible quick presets now report that they are unavailable instead of accepting writes that cannot affect Auras3.
- Classic accepts only 6.0 profile schema 600. Older or unversioned profiles are removed from the active profile list and kept in a recoverable SavedVariables archive instead of being migrated through the Retail 5.x compatibility path; legacy imports are rejected.

### Fixes & Performance

- Fixed legacy Unit and Group Aura fields being restored into current profiles. The one-time native-model repair removes retired state while preserving the visible first icon position and size for upgraded and imported profiles.
- Fixed Aura layout and style ownership drifting between live frames, the menu, Edit Mode and the Assistant. Lane gaps, sorting, text, swipes, duration bars, tooltips and shared/per-frame overrides now read and write the same owner without reviving dormant values.
- Fixed Dispel Border, Overlay and Symbol depending on another UnitFrame's Auras or a shared Bars owner. Each supported UnitFrame now owns its Dispel settings and automatically enables its Aura sensor; both icon caps may remain at 0.
- Fixed Aura icons intercepting clicks. Only normal Player Buffs keep Right-click cancellation; every other Unit and Group Aura remains click-through while configured tooltips still work.
- Fixed cooldown swipes being hidden or out of sync in menu and Edit Mode previews. Edit Mode now follows the existing menu animation clock, adds no second driver and remains paused in combat.
- Fixed Copy To reporting success when nothing was copied or when Copy to All was cancelled. Unsupported Aura destinations are reported accurately, Player Defensive and Target DoT-only style fields stay with their product, and Group Spell Indicator caches are refreshed after a copy.
- Fixed PvP indicator paths staying compiled after War Mode was disabled during its deactivation timer. Context recompiles remain event-driven and are skipped in combat.
- Fixed Group Frame screen clamping adding a grid-size-dependent offset, so the same Anchor Point and X/Y identify the same position for Party and Raid.
- Fixed stale Edit Mode SavedVariables making Player or Boss castbar previews reappear after logout or reload.

## 6.0-RC16 - 2026-08-08

### Changes

- The castbar icon border style is now a dropdown on the Castbar Icon tab: None, Dark or the castbar border color. The thickness slider still decides whether a border shows at all, and new castbars default to Dark.
- The Dispel Symbol card's runtime preview toggle is labeled "Runtime Preview: live UnitFrame (drag)" so it is no longer identical to the Dispel Overlay preview on the same page.

### Fixes & Performance

- Fixed Party and Raid frames landing in different places from the same X/Y with the same Anchor To and Anchor Point (#67). A leftover `relativePoint` from older profiles silently anchored one scope to the middle of the anchor frame; the Anchor Point now owns both sides, and the leftover is folded into the saved X/Y so nothing moves.
- Fixed the castbar Spell Text and Time Text Alignment setting doing nothing until an unrelated width or font change re-laid the text out (#69). Both the live castbar and the menu preview now apply the alignment immediately.
- Fixed an imported Blizzard Edit Mode arrangement not being picked up by the game's own Edit Mode manager. Applying a profile ends with a one-shot resync, out of combat only.
- Fixed a mover drag editing the previously active Blizzard layout after Blizzard's own Edit Mode panel switched layouts. The cached layout is dropped when MSUF hands control over.
- Fixed castbar size changes made in the Edit Mode quick popup leaving the open Castbar menu page on the old values. The width and height sliders and the Width mode dropdown now repaint with the write.
- Fixed the aura blacklist not repainting after an entry was added or removed, and the preset spell dropdown still offering spells that are already on the list.
- Fixed "Preview all spells" showing only the spec the editor happened to display and skipping spells whose indicator is a frame effect. It now mirrors the compiled runtime set across every tracked spec; corner custom slots stay with Corner Indicators.

## 6.0-RC15 - 2026-08-08

### Changes

- The Details!, Grid2 and DandersFrames popups gained a Scale stepper that writes through each addon's own setting — Details! windows 65-150 %, Grid2 layouts and DandersFrames party/raid 50-200 % — and it takes part in undo like every other quick control.
- The Blizzard Damage Meter joined the Blizzard Edit Mode integration: a mover plus Width, Height, Bar Height, Padding, Opacity, Background, Text Size and the spec icon / class color toggles.
- Stepper buttons on a control with a fixed native step now accelerate with Shift and Ctrl (×5 / ×10) instead of ignoring the modifiers.
- Undo and redo name the change in plain words. Raw setting keys and internal apply reasons — `hpBarAlpha`, `MSUF2_DASH_GLOBAL_SCALE` — are turned into readable labels on the button, in its tooltip and in the status feedback.
- External Edit Mode elements report their position relative to the screen center, the same convention MSUF's own frames use, instead of absolute screen coordinates.
- Edit Mode snap is now remembered per profile rather than reset every session, and a fresh install starts with the grid on at 36 px, snap enabled and the backdrop dimmed to 55 %.
- Player Defensive icons follow the frame portrait shape by default. They replace the portrait, so the rectangular fallback never fit; an explicit shape you already chose stays untouched.

### Fixes & Performance

- Fixed every Blizzard Edit Mode element failing to move or accept settings on a layout saved before that element existed in the game — the 12.x Damage Meter most visibly. The missing layout row is now seeded from the frame's live position.
- Fixed two tooltip movers being offered at once. While MSUF controls the tooltip anchor its own preview owns Edit Mode, and the Blizzard HUD Tooltip element stays hidden; when Blizzard controls it, only that element appears.
- Fixed long localized labels in external Edit Mode popups clipping past the popup edge. Two number controls only share a row when both labels fit; otherwise each gets its own.

## 6.0-RC14 - 2026-08-08

### Highlights

- Added optional Blizzard Edit Mode integration. The Minimap, Chat, Micro Menu, Bags, Objective Tracker and Tooltip get MSUF movers, and their Blizzard Edit Mode settings — sizes, Minimap rotation, Chat width and height, Micro Menu and Bags layout, tracker opacity and text size — appear as popup controls that apply instantly. Everything is written through the game's own Edit Mode layout, so positions stay taint-free and survive a reload. Selecting an element while a Blizzard preset is active asks for a layout name and saves an editable copy first.
- The Blizzard Edit Mode arrangement can ride MSUF profile export and import through an opt-in switch on the profiles page. It is off by default in both directions, so a foreign profile string can never rearrange your HUD.

### Changes

- External Edit Mode elements can declare a fixed step for their number controls. Stepper buttons then move by exactly that step instead of the modifier-scaled nudge.
- The Assistant answers newcomer phrasings of "what can you do" — including `what is this addon`, `where do i start` and `how does this work` — with the capability overview instead of the catch-all reply.
- The Assistant now reads a first-person possessive as the Player frame when no frame is named: `make my name bigger` works like `make the player name bigger`. Bulk wording (`all my frames`) and aura ownership (`my buffs`) keep their old meaning.

### Fixes & Performance

- Fixed the Buff and Debuff `Gap` sliders being one shared setting (#66). Each lane now stores its own gap on unit frames, in the Edit Mode aura popup, in the preview and for the Assistant. Profiles that never split the two keep the value they had.
- Fixed the Group preview losing its selected element whenever an element's settings opened on another page. The selection, its coordinates and the axis pulse now survive the page switch.
- Fixed the Group preview's Dispel Symbol chip pointing at the Dispel Overlay section instead of the accordion that owns the symbol.
- Fixed the first click on an external Edit Mode element being swallowed. A steady click no longer counts as a drag, so selecting the element opens its popup right away.
- Fixed external Edit Mode movers going invisible in preview test mode. Dominos, DandersFrames and Blizzard elements keep their tinted band and label, which is the only marker that MSUF controls them.
- Removed the duplicate Cast Target Text color swatch from the Castbar page. The color is reached through the card's `:::` shortcut and the Colors page, which is the single entry point for every text color.
- Fixed `change the separator` after a change landing on an unrelated control. A property noun with no pronoun now continues the subject of the previous turn, and both the Separator and Delimiter spellings resolve.
- Fixed a follow-up that names a control but no value being answered with "no such control". The Assistant now offers that control's choices instead.
- Fixed `make it bigger` after enabling a status indicator finding nothing. Status icon geometry is stored under a shorter stem than the toggle, and the follow-up now searches those too.
- Fixed pronoun follow-ups being answered by a catalog token search, which produced confidently wrong readings from unrelated sliders.

## 6.0-RC13 - 2026-08-07

### Highlights

- Added optional Dominos integration to MSUF Edit Mode. Undocked bars get movers and a native MSUF popup covering the bar's layout settings — Buttons, Columns, Spacing, Padding, Scale, Opacity, Faded Opacity, visibility and click-through — while Dominos keeps ownership of all bar settings.
- Added optional DandersFrames integration to MSUF Edit Mode. Party, raid and free pinned sets get movers, selecting an element starts DandersFrames' own unlock preview for that scope, and DandersFrames keeps ownership of all saved positions.

### Changes

- External Edit Mode elements can now declare their own quick controls. MSUF renders them as native stepper and toggle rows in the external popup and routes every change through the normal undo history.
- The Edit Mode toolbar now slides in from its docked edge when Edit Mode opens. Reduce Menu Motion skips the animation.
- Trimmed the Dashboard's Display & recovery card to Reset Positions, Print Help and Factory Reset All. The duplicate Wago and Discord buttons were removed; both links stay in the Wago and support rows.
- Restarting an already completed Guided Setup from the Dashboard now asks for confirmation. Resuming an active tour and the first run stay one click.

### Fixes & Performance

- Fixed the `Follow HP bar (overflow)` prediction anchor drawing into neighbouring group frames. The overlay is now clipped natively to Blizzard's 5% overflow allowance.
- Fixed overflow prediction bars dropping behind neighbouring frames after re-parenting, and rounded frames clipping away the segment that anchor mode exists to show.
- Fixed group frames built after the startup pass — login roster races and late joins — never receiving their rounded mask.
- Fixed Edit Mode tooltips drawing underneath the toolbar, and the Cancel All / Exit buttons ignoring the toolbar font.
- Fixed the Aura style preview staying hidden when returning to an already built Aura page.
- Fixed `set Custom Menu Accent Color to red` storing black. The setting now uses the same single-color contract as every other color.
- Fixed Assistant enum values with an underscore being unselectable by name, such as the Blizzard Ring portrait shape and the Dispel Symbol styles that share a stem.
- Fixed control names longer than eight words never entering the Assistant's exact-label index; 36 controls could not be reached by the name the menu prints.
- Fixed a command that spells exactly one control's name being answered with a candidate list instead of changing it — colors above all.
- Fixed `enable target combat state indicator` toggling the global Combat Enter/Leave Text or the Blizzard Totem Frame instead of the unit's Combat Indicator.
- Fixed the Assistant rejecting an Inline Custom Separator longer than five characters instead of storing the trimmed value.
- Fixed the Big Defensive sort method being unselectable by name, and `Only Mine` on the preset custom container reporting a failed write instead of explaining that MSUF pins it.
- Follow-ups to a readability answer (`make it wider`, `actually make it 320`) now apply to the control that answer named, and a shortened indicator name continues the subject already under discussion.

## 6.0-RC12 - 2026-08-07

### Highlights

- Added Back and Forward page navigation to the menu status strip. Both buttons name their target page in the tooltip, skip the transient Search page, and are available to the Assistant.
- MSUF frames now follow a supported Cooldown Manager provider live while out of combat. Unit frames, Group headers and Class Resources keep a real anchor link to Arc UI, Skiron, Coolinator and Blizzard's viewer, and that link is severed at the combat edge so provider movement can never drag a protected frame mid-fight.

### Changes

- The Detached Power width mode now outranks a Detached width typed on the frame; the shared Class Resources width mode remains its fallback while width sync is on. `Manual` resolves to no source, so untouched profiles keep their current width.
- Status text colors now have one entry point per surface: the `:::` shortcut on the Status > Selected card and the canonical Colors page. The duplicate swatch on Status > Placement was removed.
- Split the runtime chat/tooltip file into dedicated slash command, unit tooltip and Blizzard Edit Mode bridge modules. Load order, exports and behavior are unchanged.

### Fixes & Performance

- Fixed MSUF frames not following a Cooldown Manager provider that moved or resized without changing identity. Provider movement is now free out of combat, and combat-time changes are replayed once after regen instead of being lost.
- Fixed frames anchored to a provider whose geometry is not readable yet rendering nowhere. They now keep the cached screen position or fall back to `UIParent` and retry on the bounded late-anchor pass.
- Fixed Group Cooldown Font and Stack Font not applying until an unrelated setting was changed. Aura text sizes now invalidate the aura domain instead of the text-only fast path.
- Fixed the Custom Aura Pandemic color losing its menu entry. The color is reached through the section's `:::` shortcut, and menu search and the Assistant resolve to that shortcut.
- Fixed the detached Power width preview disagreeing with live frames when a Cooldown Viewer source was selected.
- Edit Mode frame positioning is now blocked at the combat boundary and rolls back atomically when an external anchor target cannot resolve.
- Class Resources no longer runs its layout twice when the same Cooldown Viewer provides both its anchor and its width.
- Font runtime resolves its apply-cache helpers once at load instead of per FontString, and the combat regen drivers arm their event only once per fight.

## 6.0-RC11 - 2026-08-07

### Highlights

- Added optional Grid2 and Details! integration to MSUF Edit Mode. Both addons keep ownership of their frames and saved positions.
- Added native WoW 12.1 Player resource pings for health and supported mana states. Portrait pings keep the normal radial wheel.

### Changes

- Added a public API for registering external frames with MSUF Edit Mode.
- Expanded translations for recent Aura, Preview, Class Resource and Layer settings.
- Unified the detached Player Power outline across settings, Copy To, live frames and previews.

### Fixes & Performance

- Fixed Group Preview layer order and Name positioning for all anchors.
- Fixed detached Player Power outline thickness at different preview zoom levels.
- Fixed exact Assistant commands being intercepted by greetings, guides or movement shortcuts.
- Added Assistant help for shortened and clipped Unit and Group names.

## 6.0-RC10 - 2026-08-06

### Highlights

- Reworked Menu2 preview interaction around the rendered result. The preview background can now pan directly, selected position controls stand out more clearly, disabled elements route to their owning settings, and all selection handles stay centered on the pixels they actually represent.
- Made Group target and focus indicators safe for WoW 12.1 restricted combat data. Readable identities continue to use the existing O(1) GUID buckets, while secret comparison results are forwarded directly to Blizzard's restricted-safe region alpha API without scanning the group or branching on protected values.

### Changes

- Removed the Navigation Hover Size option and its row magnification behavior. Navigation entries now keep a stable width and layout while hovered, and the retired setting has been removed from defaults, profile repair, locales, search and Assistant metadata.
- Renamed the Unit and Group transparency base state from `In Combat` to `General` so the editor matches its actual always-on ownership; the separate Out of Combat state remains unchanged.
- Selecting a visible castbar icon border style now restores a minimal border thickness when the independent thickness value was still disabled.

### Fixes & Performance

- Fixed Group Border leaking between Party and Raid layouts. Persistent border anchors now follow the active live scope immediately, including roster transitions during combat, so Party borders cannot remain visible in a raid and Raid/Mythic Raid borders cannot remain visible in a party or while solo.
- Fixed clipping and overlapping controls in the Group Spell Icon Style editor. The Stack Count controls now stay inside their card, the shared appearance hint clears both columns, and enabling Duration Bar immediately activates Height, Display, Position and Fill Mode without reopening the menu.
- Fixed Group target/focus borders under restricted combat data, reconnects and target changes. Rounded and square indicators now share the same secret-safe visibility contract, retain readable frame identity through restrictions and update only the affected GUID bucket or hinted frame.
- Fixed Unit and Group preview text, text handles and composite element handles drifting at non-default frame scale, Fit zoom or after panning. Text now uses the same font-size-then-frame-scale order as live frames, scaled rectangles are converted into canvas space once, and pan-following handles move without a full repaint.
- Fixed additional preview interaction issues: minimum-size and remaining handles are centered, Dispel Symbol bounds use the rendered art, castbar child handles win over their container, direct Aura navigation stays expanded, and non-Player previews no longer expose Class Resource controls.
- Fixed full Unit previews inheriting an unintended first-use Fit scale instead of opening at 1:1, while later user-selected zoom and pan remain authoritative.
- Fixed the Color Painter hiding disabled castbars or empty Aura lanes and reusing an unrelated camera state. Castbar and Aura color views now start fitted, remain inspectable and remember their own zoom and pan.
- Removed temporary table allocations from live castbar interrupt feedback while preserving the public options-table compatibility path.
- Fixed Assistant routing added around RC9 controls: Group scope words and conversational lead-ins no longer block exact settings, Pandemic details no longer mutate unrelated borders, contracted questions remain read-only, and explicit activate/deactivate commands keep the requested polarity.
- Fixed more Assistant exact-setting commands phrased with polite lead-ins or everyday verbs such as Configure, Update, Modify, Customize and Tweak. Numeric requests containing text-mode words such as `max` now continue to their actual numeric control instead of being intercepted as an incomplete HP-text command. These routes reuse already-warm label and alias indexes, keeping the cold synchronous preflight fast and leaving conjunctions to compound-command parsing.
- Fixed Assistant Copy To handling for independent Aura Options, Aura Style and Texture Layer categories so style-only requests no longer fall back to broader content or default copies.
- Fixed Assistant catalog-only controls, percentage-bearing labels and ambiguous commands with supplied values. Exact catalog controls now get their turn before generic guidance, `%` survives rendered labels, and a numeric follow-up can complete the selected mutation without retyping the request.

## 6.0-RC9 - 2026-08-05

### Highlights

- Added native EllesmereUI Unlock Mode integration.
- Added EllesmereUI Cooldown Manager to the consent-based cooldown anchoring providers.
- Rebuilt Aura styling around clear ownership. Appearance > Aura Style now contains four genuinely global icon themes — Buffs, Debuffs, Player Defensives and Dots on Target — while each UnitFrame and GroupFrame owns its layout, filters, timers, text, ordering, Pandemic presentation and Full-Frame effects.
- Restored Purge Border for Target and Focus through WoW 12.1's native stealable-aura filtering. It uses a dedicated one-slot Aura sensor, works even when normal aura lanes are hidden, respects the configured highlight priority/color and adds no MSUF scan, ticker or `OnUpdate`.
- Added optional native Stealable Buff markers to Buff containers with Border, Border + Icon and Icon styles. The marker uses Blizzard's AuraButton filter and does not add an MSUF aura scan, ticker or per-frame update.
- Added an optional Pandemic warning for Dots on Target with Border, Tint and a combined Border + Tint style plus color, thickness, padding, opacity and blend controls. It is disabled by default and the menu explicitly warns that Blizzard's native Pandemic region may run an `OnUpdate` on each affected visible aura button.

### Changes

- Added a dedicated, Group-scope-aware Spell Icon Style editor for icon zoom/scale, opacity, native tooltip behavior, cooldown text and swipe, decimal threshold, stack count and duration bars. Spell Icons use the shared Buff theme only for shape, border and shadow, and they no longer intercept click-casting while tooltips are enabled.
- Gave Custom 1-3, Player Defensives and Dots on Target the same frame-local deep Style workflow. Existing shared special-container presentation is migrated once into the owning UnitFrames without moving visibility, filters, placement or tracked spells.
- Split Unit and Group Copy To into independent Aura Options and Aura Style categories. Content, filters, lists and tracked spells can now be copied without overwriting presentation, or presentation can be copied without replacing content; the global Appearance theme is never copied implicitly.
- Moved UnitFrame Dispel Overlay and Dispel Symbol controls from the global Bars page to the owning Player, Target, Focus and Boss pages beside Auras. The editors follow Shared Bars versus per-frame override ownership and include in-page runtime previews; symbols can be dragged directly into position.
- Added zoom out/in, Fit, 1:1 and Ctrl-wheel support to the shared Aura Style preview so global icon themes can be inspected without changing live Aura sizing.
- Expanded preview parity for Unit and Group dispel overlays/symbols, Stealable markers, Pandemic timing, Custom Aura Full-Frame effects and Group Spell Icon styling. Rounded masks, layer visibility, configured alpha/shape and preview footprints now follow the same owners as live frames.
- Simplified preview interaction: a single click on a handle opens its exact settings, dragging still moves it and right-click keeps related actions. Position readouts now use full-size `-` / `+` nudges, and redundant double-click instructions and duplicate X/Y controls were removed.
- Added top-left, top-center and top-right Group name anchors, plus clearer portrait zoom/pan, detached Power Bar, castbar, status-icon, text and dispel layouts across narrow and wide Menu2 pages.
- Added optional preview drag guidance for movable Unit, Group and Class Power handles. A compact mouse-and-arrow-key cue plus reduced handle tooltips teach dragging and keyboard nudging; new profiles see the guidance per opened preview until their first real move, while experienced profiles see it only once per session. The Global > Misc toggle controls the short menu-only AnimationGroup, with no ticker or persistent `OnUpdate`.
- Removed the obsolete MSUF Masque dependency, saved toggle and Assistant route. MSUF 6.0 does not register its Aura buttons with Masque; Masque and its settings for other addons remain untouched.
- Unified the RC compatibility notice with the login welcome message so opening Menu2 no longer prints a duplicate warning. On clients older than WoW 12.1, the required compatibility notice remains visible even when the optional welcome message is disabled.
- Updated the bundled dashboard credits to list Aur0r4 as Lead QA across all shipped locales.

### Fixes & Performance

- Fixed the RC1-RC8 Group-page option-domain shift that could feed one dropdown's values into the next setting. Existing Party, Raid and Mythic Raid profiles are repaired once at the cold database boundary, covering name anchors, sorting, Power text, delimiters, dispel presentation, status positions, Aura anchors and Spell Indicator effects.
- Fixed Edit Mode drag geometry at non-default UI/frame scales. Unit movement now uses consistent UI-space deltas, Group movement commits the visible and logical anchors atomically with rollback on failure, and detaching a castbar preserves its current on-screen center instead of reinterpreting old offsets off-screen.
- Fixed disabling MSUF Global UI Scale and then returning to Blizzard scaling. MSUF now restores the untouched Blizzard `useUiScale` / `uiScale` state instead of writing its temporary overlay scale back into those CVars, with protected API fallbacks handled safely.
- Fixed a fully disabled UnitFrame being rebuilt unsafely in the same session when re-enabled. MSUF keeps the detached zero-overhead state intact and requests one clean `/reload` before instantiating the frame again.
- Fixed native Player weapon-enchantment Aura buttons not being recreated when the shared option changed.
- Fixed dismissing a cooldown-provider consent popup with Escape being stored as an explicit rejection; only clicking Cancel now records a decline.
- Fixed Menu2 previews painting outside or visibly chasing the shell during minimize, maximize and restore animations. Preview work is suspended during the transition and committed once at the final geometry.
- Fixed Group and Unit preview interaction/parity issues including stale or missing dispel layers, Custom Aura frame effects, Spell Icon opacity/shape, castbar text hit regions, hidden cast-target handles and Target-DoT Pandemic animation restarting instead of expiring once.
- Fixed highlight stacking so higher-priority Dispel and Purge borders remain authoritative over lower-priority frame highlights.
- Fixed Group Copy To omitting newer fields such as maximum frames, auto tanks, scaling, detached Power Bar details, individual HP/Power text slots, status indicators, role visibility, color ownership and Aggro settings.
- Fixed the Dashboard's pending global-enable state losing an explicit `false` value.
- Expanded Assistant coverage for the new shared-versus-frame-local Aura ownership, Stealable marker controls, Spell Icon Style and independent Aura Copy To categories. Search and command routing now better distinguishes singular/plural control names, Target from Target of Target/Focus Target, control labels from their current dropdown value, polite/question-shaped mutations and vague style requests that should open guidance instead of changing an unrelated setting.

## 6.0-RC8 - 2026-08-04

### Highlights

- Added Edge Softness to each of the three existing Unit Frame texture layers. The 0-30% slider uses fifteen compact standalone feather masks and renders through the same cold apply path in live frames and the Menu2 preview; Copy To carries the value for every layer.
- Cooldown-manager anchoring now asks for consent instead of silently taking ownership. Detected Arc UI, Skiron, Coolinator, Cooldown Manager Centered and Essential Cooldown Viewer providers can be followed or released from Edit Mode, Guided Setup and the unit-page anchoring controls.

### Fixes

- Fixed expanded fixed previews collapsing or restoring an older zoom when a profile/settings rebuild invalidated the active page. Expansion state and the expanded zoom now survive the rebuild as one controlled transition.
- Fixed Assistant explain requests failing when players used a published control alias instead of the visible label. Ambiguous aliases still fail closed, and advice questions such as whether a setting is worth changing remain strictly read-only.
- Fixed the remaining Power Bar color fallback path when a unit exposes a numeric power type whose token must be normalized before resolving configured colors.
- Fixed disabled themed Menu2 segments retaining their active blue paint even though native mouse interaction had already been disabled.
- Fixed Unit Frame and Class Resources Guide layers becoming stale after profile switches or resets. Factory profiles start with both Guide layers visible, the RC8 repair enables Class Resources Guides once for existing profiles, and a later explicit user choice to hide either layer remains authoritative.
- Fixed the preview zoom controls using an unintuitive button order. Zoom out, the live zoom readout and Zoom in now stay together before Fit, 1:1 and Help.
- Recalibrated Menu Scale so the former physical 80% size is now the clear 100% reference, with a 25-200% range across the window slider, Dashboard and Assistant while existing saved sizes remain visually unchanged.
- Extended MSUF Frame Scale to 200% across persistence, live frames, castbar and Unit Frame previews, Dashboard controls and Assistant commands.
- Fixed previews now open expanded by default in a fresh UI session and after page or factory resets; choosing Compact remains authoritative for the rest of that session.
- Styled Copy To consistently as a green success action on Unit and Group pages so the primary replication workflow is easier to find.
- Kept the toolbar Edit Mode action visually neutral instead of painting it like the menu's primary confirmation action.

## 6.0-RC7 - 2026-08-04

### Highlights

- MSUF now detects Arc UI, Skiron, Coolinator and Cooldown Manager Centered automatically and anchors the global Unit Frame layout to Essential Cooldown Manager while one of those providers is loaded. Edit Mode, Guided Setup, diagnostics and unit-page anchoring all show the active `AUTO` provider and suppress the conflicting manual choice.
- Menu previews now keep their visible position sliders synchronized while Unit, Group, Aura, text, portrait, Power, Class Resource and Dispel Symbol handles are dragged, nudged or positioned exactly.

### Changes

- Range Fade opacity can now be previewed live while dragging the slider for Unit and Group frames. The preview respects whether fading applies to the whole frame or only the Health layer and returns to its normal state when the gesture ends.
- Expanding a fixed preview now carries over the zoom level from Compact mode instead of jumping to an older Full/Fit scale; pan remains mode-specific for the differently sized canvases.
- The Assistant's reviewed numeric domains now cover Group Dispel Symbol size, offsets, spacing, opacity and layer plus the extended AFK, DND and Ghost status-text offsets, allowing it to use the full ranges exposed by the menu.
- Added dedicated Assistant help for Copy To, including unit/group category selection, excluded identity/anchor data and examples that remain distinct from executable copy commands.

### Fixes

- Fixed a saved profile language being ignored during initial addon file loading. Locale packs now register cold loaders and apply the selected profile language only after SavedVariables are available at `ADDON_LOADED`.
- Fixed Menu2 edge snapping after interrupted or immediately repeated drags and resizes. Pending layout animation now settles first, mouse-release fallback finishes the real drag, and rejected content gestures cannot trigger an invisible snap.
- Fixed configured Power Bar colors falling back to Blizzard defaults for NPC/unit tokens that expose only a numeric PowerType. MSUF now resolves the matching Mana, Rage, Focus, Energy, Runic Power, Lunar Power, Maelstrom, Insanity, Fury, Pain or Essence token first.
- Fixed Assistant exact boolean commands, inverted Hide/Show controls, Blizzard-frame troubleshooting, profile and Aura page guidance, utility-page navigation, recovery help and problem-report precedence. Generated Blizzard-frame settings now use their actual player-facing menu labels.

## 6.0-RC6 - 2026-08-03

### Fixes

- Fixed non-Midnight menu accents falling back to Midnight blue while hovering navigation entries. Hover and active states now follow the selected class, preset or custom accent with a restrained contrast between them, while the authored Midnight theme remains unchanged.
- Fixed custom surface tints being applied inconsistently across the Dashboard, collapsible unit and group sections, and Aura preview tabs. These controls now resolve the live accent tokens after SavedVariables load instead of retaining stale blue values.
- Fixed newly created profiles cloning the currently active profile. A new profile now starts from MSUF's factory defaults and fails safely with a clear message if those defaults are unavailable.
- Fixed the compact Elite / Rare icon preview showing two identical skulls. It now matches the live frame and main unit preview with distinct silver and gold classification art, while a selected custom icon remains authoritative.
- Fixed Assistant menu routing for dynamic status colors, castbar text colors, Custom Aura containers, External Defensive layout, Ironfur options and compound color controls. Assistant results now open the correct owning editor without exposing the retired External Defensive Auto List setting.
- Fixed Assistant treating numbers or polarity words embedded in an exact control name as the requested value. Bare requests such as changing `Party Scale 1-10 Players` or `Focus Target Hide in Group` now ask for a value instead of silently clamping or toggling the setting.
- Fixed Assistant command precedence for Blizzard frame visibility, slot-aware HP / Power text modes and scoped Blizzard Raid Manager controls, preventing broader visibility or frame settings from consuming those requests.
- Added a Player text outline selector to the detached Player Power section, with the expanded layout and Assistant metadata needed to keep the shared Player font outline route accessible.
- Fixed detached Player Power outline ownership: Class Resources now controls the outline consistently for Bar, Round, Crystal and Orb shapes in live frames and both previews.
- Fixed legacy Target of Target and Focus Target profile aliases surviving beside their canonical settings. Imports, resets, menu edits and Assistant writes now migrate the old keys once and retain a single canonical owner.

## 6.0-RC5 - 2026-08-03

### Highlights

- Menu previews can now expand in place while remaining fixed above the settings. Unit, Group, Aura Style, Colors and Class Resources previews open into a larger canvas without covering or clipping the page below, and return to the compact layout with the same preview state intact.

### Changes

- Preview zoom, pan, wheel forwarding and search navigation now follow the fixed preview owner across compact and expanded layouts. Search results can open a hidden expanded target before highlighting it, while the settings viewport still receives ordinary wheel scrolling outside active preview gestures.
- Boss unit frames and boss castbars now use a separate Edit Mode hit region for every visible frame instead of one large union box. Gaps stay click-through, every boss remains directly draggable, and all five still move as one shared group.
- Edit Mode controls, the frame picker and position dialogs now stay above stationary preview movers; Undo and Redo use the shared history service directly when available.

### Fixes

- Fixed Empower casts changing their fill anchor when unified direction was disabled. Casts and Empower bars now always use the configured edge, channels reverse only their value direction, and Empower stage separators remain aligned with the fill.

## 6.0-RC4 - 2026-08-03

### Highlights

- Added a Blizzard Raid Manager visibility mode for MSUF group frames. Party, Raid and Mythic Raid now share Auto, Always Show, Mouseover and Hidden choices, restoring access to ready checks, raid markers and role filters without giving Blizzard's compact raid frames back ownership.
- Blizzard's Totem Frame is now available to every class. Death Knight Raise Dead, Paladin Consecration and any other ability that fills a Blizzard totem slot can be seen and dismissed even while MSUF hides the PlayerFrame; the existing preview, offsets and Assistant guidance are no longer Shaman/Monk-only.
- Added the bundled Fritz Soundscape font to MSUF and LibSharedMedia.

### Changes

- Reworked the Unit Frame preview to use the same native StatusBar ownership as live frames. Health and Power textures, backgrounds, opacity, rounded styling and square outlines now render from the real owning regions instead of a second synthetic frame surface.
- Refined Menu2's visual theme: navigation pills keep clean authored end caps at every width, hover feedback stays clearly visible, alternate accents tint only the surfaces they own, and minimize/maximize follow the accent while Close keeps its danger color.
- Refreshed the compact navigation and switch media while reducing their file size.
- The Dashboard Changelog is now the first utility card and uses readable shared typography, brighter bullets, real line spacing and separators between releases.
- Added Silvermoon as the default menu preview background for checking frames against a colored in-game surface.
- The Aura Style container selector now stays docked with the scope selector, so its pinned preview does not lose the lane it belongs to while scrolling.
- Updated the Purge Border notice: the feature returns with WoW 12.1.5 when Blizzard exposes the required API support.

### Fixes & Performance

- Fixed the Unit Frame preview sometimes turning into a black plate or hiding the selected health-bar texture. Background and fill opacity now remain independent, including a real zero-alpha state, per-unit background values update immediately while editing, and Group Preview shows the configured alpha without the live Edit Mode visibility floor.
- Fixed preview rounded edges, square outlines and selection handles competing for the same draw level. Only the configured border owner is visible, drag handles remain above every configurable visual layer, and the castbar preview surface no longer intercepts their mouse input.
- Fixed Unit and Group previews omitting configured Power Bar outlines. Square bars now show all four edges, rounded embedded bars use their separator, and separately rounded bars keep their own outline.
- Fixed Power Text disappearing from the Unit Frame preview when the Power Bar itself was hidden. Preview availability and footprint now follow the compiled Power Text setting, while Power Bar visibility follows the same per-unit, shared and default fallback chain as live frames.
- Fixed the Texture Layer preview chip staying interactive when none of its three texture slots was enabled.
- Fixed boss-frame outlines appearing thinner than the same setting on player, target, focus and group frames. Boss borders now convert the configured unit-frame thickness through the frame scale before snapping to physical pixels; attached castbar width follows the corrected visible outline.
- Fixed name shortening cutting centered names on both ends. With a Top Center or Center name anchor, an overflowing name keeps its configured clip side so only one end is cut; restricted names retain the safe centered fallback.
- Expanded Unit Frame preview diagnostics with live-versus-preview size, alpha, vertex alpha, texture and StatusBar-fill reporting for faster visual-parity checks.
- Fixed the Assistant treating an unsupported request to copy a unit frame's position or anchor as a broad partial Copy To operation. Positioning requests now make no changes and direct the user to MSUF Edit Mode; mixed requests no longer copy only the other categories silently.

### Release Workflow

- Alpha, Beta, RC, Pre and Preview tags can no longer publish to Wago, even when a tag is accidentally annotated with `publish-target: all` or `publish-target: wago`. Prereleases remain available through their explicitly selected GitHub or CurseForge channel.
- Stale prerelease tags are rejected unless they point at the current `origin/main` commit, preventing a bulk `git push --tags` from publishing forgotten older beta builds.
- Stable Wago uploads now receive only the current release section instead of the complete historical changelog, so old beta notes are not presented again as part of a new release.

## 6.0-RC3 - 2026-08-02

### Changes

- Menu previews never scroll away any more. The Unit, Group, Aura Style, Colors and Class Resources preview card stays at the top of the viewport while the settings slide underneath it. Use the existing Expand/Compact and "Hide Preview" controls to reclaim height.
- The "Pin Preview" toggle is gone; previews are always pinned. A preview too tall for the current window scrolls with the page instead, so the settings below it stay reachable.
- The Class Resources spec selector strip is now docked above the scroll area like the unit pages' Editing strip, so the preview pins directly beneath it instead of the strip scrolling away.
- Removed the duplicate "Spell text color" and "Cast time color" swatches from the unit castbar Spell and Time tabs. Both colors live on the Colors page and in the per-control color shortcuts; the inline copies wrote the same key a second time.
- Double-clicking the castbar in a unit preview now opens its settings, like every other preview element.

### Fixes & Performance

- Fixed 2D portraits randomly turning empty or stale since Beta 43 when re-targeting a unit seen earlier: re-visits now always re-run Blizzard's native portrait resolver instead of replaying a cached texture value that cannot represent a live portrait render.
- Fixed portraits on hostile units breaking mid-update on 12.1: the portrait cast-icon and reaction-border readers compared secret cast names and reaction values, which throws on 12.1 and left the portrait dressing without an image. Secret casts now still show their spell icon.
- Fixed shaped portraits smearing their mask edge outward. Portrait masks now clamp to black outside their own quad, the way Blizzard declares every portrait mask.
- Fixed long-lived buffs rendering a 0.1 second duration after login or a reload. Lanes that carry helpful auras get fresh duration objects once the world has loaded, on player, target, focus, boss and group units; the pass stays off UNIT_AURA and the identity hot paths.
- Fixed the unit preview labelling custom container 4 "Dots on target" on the player frame, where that lane is Defensive Buffs. Tooltip, selection bar and quick actions now follow the bound unit.
- Fixed the Assistant switching a setting on when a follow-up only spelled out its name, for example "show me Mythic Raid Masque Enabled". A follow-up that names the control is answered, not applied.

## 6.0-RC2 - 2026-08-02

### Fixes

- Restored unit-frame anchoring to CooldownManager, Skiron, Arc UI, and Coolinator.

## 6.0-RC1 - 2026-08-02

### Highlights

- Dots on target now support portrait tracking. The lane can move onto the frame portrait with up to eight portrait-sized icons that follow its exact width, height and shape, including cooldown text, on Target, Focus and Boss frames.
- Aura icons can now take a shape: Rectangular, Circle, Rounded, Diamond, Hexagon, Star, Blizzard portrait, or Follow frame portrait. The choice exists per lane for unit buffs and debuffs, group lanes and custom containers, and each lane can optionally follow the Shared shape while keeping the rest of its style local.
- MSUF castbars can use the rounded frame style. A new "Castbars" toggle in Rounded rounds the castbar surface, its fill and its outline with the shared corner strength; Blizzard castbars, spell icons and the GCD bar stay untouched.
- New opt-in Ironfur tracker for Guardian Druids. In Bear Form the empty class-resource slot shows an estimated Ironfur lifetime bar with one moving marker per cast, including Ursoc's Endurance (7s to 9s base) and Guardian of Elune (+3s).
- Unit name text gained a full anchor set: Top Left, Top Center, Top Right plus a new vertically centered Left, Center and Right row. Existing profiles migrate their old values to the matching top anchors.

### Changes

- Unit-frame Aura filters no longer expose the legacy "Own filters" prerequisite. Migrated 5.77 profiles keep their saved Shared/Own behavior, while the first filter change on a frame automatically creates an isolated copy so `Enable filters` and every detailed filter work immediately without changing other frames.
- Custom aura containers now resolve spells by name the way WeakAuras does. A talent or spellbook ID whose visible buff carries a different spell ID (Shadow Dance, Fade to Nothing) is matched once the aura appears.
- Fade to Nothing was added to the Rogue defensive list.
- The rounded "Aura borders" toggle is gone; aura icon edges now follow the new Icon Shape instead.
- Profiles: "Backup & Transfer" is now called "Import & Export" everywhere, including the hero card and the guided tooltips.
- The Assistant answers feature-existence questions ("does MSUF have a GCD bar?") in a dedicated read-only lane instead of falling through to a generic list of pages.
- A question that names one exact control is now answered about that control instead of the topic its words belong to, and the label lookup runs off an index instead of scanning every registered setting.
- The Assistant reports a corrected value instead of silently clamping it, so "set player width to 4000" says that MSUF applied 900.
- A plan that switches many frames off at once is flagged as a destructive sweep and names what disappears before it runs.
- The Assistant learned the new name anchors: "top left" and "upper right" pick the top row, while a plain "left", "center" or "right" now aligns the name on the frame's vertical middle.
- "Set player alpha to 50" is read as frame opacity again instead of matching the alpha channel of some colour swatch, and an NPC-qualified bar colour request reaches the NPC control instead of the nearest generic colour mode.
- "Reset everything" and "hide everything" name a scope, not a control, so the Assistant explains the actual options instead of picking one wholesale action.
- "No, I meant target" re-aims the change that just ran instead of starting a new request, and "what is Castbar Texture" defines that control instead of the topic its words belong to.
- Opening a setting from a preview now lands on the exact tab: the matching text slot, portrait placement, the castbar's icon, time or spell tab, the selected texture-layer slot, an aura lane's Layout tool, and the Class Power text, detached power and player health tabs.
- Refreshed the factory default profile and raised the profile normalization revision.

### Fixes & Performance

- Clarified and corrected tooltip ownership: `Always`, `Out of Combat`, `Modifier` and `Never` now control unit and group frame tooltips only, while every aura lane keeps its own `Show Tooltip` switch. Aura tooltips still follow the selected Blizzard/MSUF appearance and cursor position, and stale per-unit aura values can no longer override the Shared tooltip setting.
- Hardened the 5.x-to-6.0 profile conversion and import/export round trip so every element keeps its placement, including unit frames, texts, portraits, bars, castbars, status and private-aura icons, Class Power, Party/Raid/Mythic frames, spell indicators, group auras, and Aura2 lanes migrated to Aura3.
- Failed profile exports and imports now say what actually went wrong instead of reporting a bare "materialization failed".
- The Assistant no longer offers to set the group frame Blizzard fallback mode, which Beta44 removed.
- Spell indicator filters now deduplicate their compiled spell IDs including the new aliases.
- Optional callbacks across the options UI, search index and Assistant catalog share one error boundary, so a failing page provider reports itself and lets the rest of the menu finish instead of being handled four different ways.
- Fixed saved bar background transparency not being restored after login or a reload. A secure show transition could reset the live texture while the cached value still matched, so the cold apply skipped it; the three owning elements are now reasserted once after the world finishes loading.
- Fixed portraits occasionally showing another unit's art. The bounded session texture cache added in Beta44 could answer with a stale asset because native portrait resolution can finish asynchronously; the cache is gone.
- Fixed the portrait "Size override" slider doing nothing whenever a width or height override was still stored. Size now wins, the per-axis overrides only apply while Size is Auto, and both are disabled for a portrait that fills the bar.
- Fixed unit-frame portrait previews disagreeing with the live frame and Edit Mode. Auto-sized portraits now use the geometry applied by runtime, while Attached and Overlay portraits account for the health-bar space reserved by an embedded power bar; manual sizes and Detached placement keep their existing behavior.
- Fixed Range Fade controls staying disabled after "Enable Range Fade" was switched on. The opacity slider and Affects selector now activate immediately without leaving and reopening the MSUF menu.
- Unified every layer-controlled MSUF visual under one real 0-30 draw order. Castbars, text, status icons, portraits, auras, spell and dispel indicators, outlines, texture layers, detached bars and class resources now compare directly across unit and group frames; an element's text, border, cooldown or glow can no longer jump above the next user layer, and the live frames, Edit Mode and menu previews follow the same order.
- Fixed the Unit Frame Castbar Advanced panel clipping its Whole Castbar Layer card into the following Status Icons section.
- Fixed castbar text ignoring a per-unit font scope's shadow settings while the scope refresh itself did run.
- Fixed the "Interrupted" flash always painting the bar red instead of using the configured Interrupt Feedback color. Player, target, focus and boss castbars now read the same setting.
- Fixed the rounded castbar surface not picking up empower stage segments created after the first refresh.
- Fixed boss frames coloring friendly boss-slot units as hostile. Boss NPC coloring now resolves the unit's actual disposition first.
- Fixed boss placeholder data drawing a fixed red health bar, or a black one when the range fade had already dimmed the fill. The placeholder now follows the configured health color mode.
- Fixed profile imports losing everything stored under a numeric key. The fallback serializer quoted table keys, so a spec or spell ID like [71] came back as ["71"] and the geometry saved below it was orphaned.
- Fixed 5.x and Wago profile imports aborting before settings were committed when a profile referenced an unavailable SharedMedia font. Missing fonts now produce a warning and fall back safely instead of stopping the import.
- Fixed the profile export box painting its text across the menu once the string outgrew it. The box now scrolls inside its own clipped host frame.
- Fixed the profile string box emptying itself after an import, and when the "Import and create new profile" toggle was flipped. The pasted string stays put, so sending it into a new profile no longer needs a second paste.
- Fixed the Aura Duration Bar dropdowns stretching across the entire settings panel and covering the controls below. Display, Position, and Fill Mode now share one compact responsive row on wide layouts and stack cleanly when the menu is narrow.
- Fixed the Color Painter preview swallowing clicks on the background selector and the zoom bar, and fixed selection chrome reappearing there after a renderer refresh.
- Fixed pinned previews hiding the settings they belong to. A full inline preview is no longer compressed to the pinned minimum height, it is capped so the target control still fits underneath, and jumping to a section now scrolls clear of the overlay at any menu scale.
- Fixed previews rendering at the wrong size when the menu and the game use different scales. Unit and castbar previews now measure against the live frame's effective scale, and a castbar following its unit frame's width no longer falls back to the preview width.
- Fixed the group preview's jump-to-settings landing on the wrong section for buff, debuff and external lanes, and fixed the detached power bar handle opening the Power section instead of its own Class Power section.
- Fixed Edit Mode aura dragging leaving the Buff and Debuff X/Y values stale in Settings. The coordinate controls now stay synchronized with the moved lane.
- Fixed a rejected anchor during an Edit Mode drag leaving frames scattered. The move is rolled back to its last valid position, boss frames included.
- Fixed the Assistant answering "frame outline texture" with an outline-versus-border clarification instead of the control that Beta44 added.
- Fixed Assistant questions about a font shadow failing when the shared shadow resolver was not reachable.

## 6.0-Beta44 - 2026-08-01

### Highlights

- New Texture Layer for unit frames: three decorative texture slots per frame, each with its own SharedMedia or custom texture, size, anchor target (frame, health, power, portrait), strata and level, custom or class color with a multi-direction gradient, blend mode, mirroring, combat-only visibility and rounded clipping.
- Unit frames and group frames can now fade out of combat. The whole-frame opacity is set per scope on a new "Out of Combat" tab in Transparency, and composes with Range Fade so the strongest fade wins.
- New "Blizzard ring" portrait shape: the client's own circular portrait mask, the gold ring cut from Blizzard's player-frame art and its corner embellishment, drawn untinted at any portrait size.
- Text colors are now controllable per element. Each castbar can color its spell name, cast time and target name separately, and Level, Race, Class, Raid Group, Dead, Ghost, AFK and DND text each take their own color. Anything left unset keeps following the font color it inherits today.

### Changes

- The square frame outline can use a texture instead of a solid color, globally or per unit and group scope. Rounded frames ignore it and keep the tinted rounded edge.
- Blizzard frame ownership is now decided per unit only. The global "Disable Blizzard unitframes" and "Fully Hide Blizzard PlayerFrame" toggles are gone; use "Force Blizzard frame on" in a unit's Frame Basics to keep a native frame.
- Copy To no longer offers to copy placement. "Size & Anchoring" is now "Frame Size" and copies width and height only, on both unit and group pages, because two frames sharing a position land on top of each other.
- Copy To gained a Texture Layer category and now copies settings it previously skipped: direct text layout and legacy text keys on units, and frame scaling, detached power, out-of-combat fade, per-slot text sizes and offsets, all status icons, aggro and dispel-symbol keys on groups.
- Rounded frames now also cover group target and focus indicators, group block borders, spell indicator edges, group aura visuals, the debuff stripe and the over-absorb glow.
- Menu2 sliders and the menu scale slider now follow the cursor for as long as the mouse button is held instead of jumping once per click.
- The options window only starts a drag from its chrome, so a click that misses a control no longer moves the whole window.
- The release tour can host live settings: the rounded frames card lets you switch the style and corner strength directly from the card.
- Unit frames gained the custom name color that group frames already had, as a third choice next to Default and Class color in the Fonts scope.
- The Colors page groups the new swatches into Castbar Text Colors, Status Text Colors and Texture Layer Colors, and each one is also reachable from the unit page card that owns it. Right-clicking a castbar text swatch drops the override and follows the shared castbar color again.
- Copy To now carries castbar text colors and status indicator colors along with their placement, instead of copying half the setting.
- Aura icons placed in the portrait stay square. Shaping them to the portrait was tried and reverted because 12.1 native aura buttons ignore icon masks; the Auras page now says so instead of leaving you looking for the option.
- Translation pass across all twelve locales: every new setting is translated, several German terms that were machine-translated nonsense are corrected, and text-slot strings that were still English in Russian, Korean and Chinese are now localized.

### Fixes & Performance

- Fixed the guided tour and the release tour offering themselves again on every menu visit. Both wrote their completed state into an orphaned table when the SavedVariables root was replaced by profile repair or a reset.
- Fixed a configured Dead, Ghost, AFK or DND text color being dropped again by the next font change.
- Fixed boss frames drawing their outline, mouseover highlight and rounded mask against the wrong rectangle when the power bar is embedded, and fixed their square border reappearing after a rebuild.
- Fixed the absorb value in health text ignoring "Short numbers" and the thousands separator. The 12.x client hands out absorbs as secret values, which the zero-hiding path could not format.
- Fixed the portrait cast spell icon staying visible after the option was switched off.
- Fixed the unit preview disagreeing with the live frame while Direct Text Layout is active: it placed name, health and power text with the legacy offsets instead of the direct anchors. Slot colors, reversed health sides and the drag handles now line up with the runtime too.
- Fixed several menu sections clipping into the next accordion header: Frame Outline, UnitFrame Dispel Symbol, and the unit Text section, whose height now follows the selected tab instead of one fixed value.
- Fixed Copy To popups stacking the last category over an earlier one once a page had more than ten categories.
- Fixed Copy To panels and other menu popups being drawn underneath a pinned preview.
- Fixed the colored bullet of a color shortcut being painted back on top of its dots after the surrounding controls were re-shown.
- Boss castbars now share one lifecycle handler, collapse same-frame encounter events into a single pool pass, and skip anchor and layout work when no cast is active.
- Aura and range-fade lifecycle work is coalesced when several boss frames appear at once, and the on-show identity refresh no longer runs twice for the same unit.
- Health gradient curves are cached instead of rebuilt per frame, and portrait textures reuse a bounded session cache.

## 6.0-Beta43 - 2026-07-31

### Highlights

- Rounded unit and group frames now use a clean adjustable corner style with five strength levels. Health, embedded or detached Power, frame outlines, aggro/dispel/highlight borders and mouseover effects share the same geometry.
- Profiles gained a redesigned management workspace with a persistent active-profile overview, responsive management cards, safer import/export guidance and clearer specialization assignments.

### Changes

- The MSUF Assistant gained broader exact setting coverage for unit and group auras, text, bars, fonts and profiles, plus more useful local guidance for comparisons, troubleshooting and incomplete requests.
- Unit and Group preview layer buttons now identify the currently selected draggable element, while responsive preview and profile layouts rebuild correctly after menu-scale changes.
- Rounded-corner strength updates the lightweight preview during dragging and applies the live runtime once on release or after a short bounded delay.

### Fixes & Performance

- Fixed rounded Group frames, embedded Power bars, native Dispel overlays and modern frame borders losing or mismatching their outer mask, separator or border treatment.
- Fixed the Rounded Texture preview overlapping the following Menu2 sections after the corner-strength control was added.
- Fixed secret health colours reaching unsafe Lua comparisons in background matching, and made Group Power textures resolve once into the compiled cold-path configuration.
- Fixed hidden Party-only Portrait sections reserving space in Raid/Mythic layouts and made Aura preview scaling tolerate accessible numeric values.
- Fixed Assistant routing regressions for guided tours, natural health-text commands, contextual follow-ups and explicit negated or list-clearing commands.

## 6.0-Beta42 - 2026-07-30

### Highlights

- Group External Defensives now use Blizzard's native 12.1 classification and can automatically stay out of the normal Buff lane while their dedicated lane is visible.
- Unit and Group preview canvases can now use bright stone, a city scene, dark stone, Studio, or a custom color to check readability before applying settings.

### Changes

- Preview canvases start expanded after reload, keep configured frame outlines visible, and handle overlapping Aura controls more reliably.
- Menu2 dropdowns stay inside their owning window; non-Midnight accents use a calmer shared highlight ramp across navigation and window controls.

### Fixes & Performance

- Fixed Edit Mode dock dragging so it follows the cursor reliably, remains within the screen, and only snaps to an edge when released near one.
- The explicit realtime Player Power Text option now follows the direct power-event update path; normal Power Text keeps its existing coalesced update behavior.

## 6.0-Beta41 - 2026-07-30

### Highlights

- Aura and Spell Indicator icons can now scale independently from their unit or group frame. Buffs, Debuffs, External Defensives and Spell Icons each support 20% to 300% scaling without changing the surrounding frame.
- Aura and Spell Indicator previews now consume the same finalized layout configuration as the live runtime across unit frames, Party, Raid, Mythic Raid and Edit Mode dummies.

### Changes

- Preview geometry now mirrors live anchor, growth, rows, spacing, offsets, alpha, layer, icon zoom, cooldown text, stacks, duration bars, borders and shadows.
- Player Defensive Buffs placed inside the portrait now respect the configured growth direction, per-row layout, offsets and shared Aura appearance.
- Removed the legacy automatic changelog popup; release notes remain available through the normal addon and distribution pages.

### Fixes & Performance

- Aura and Spell preview refreshes stay on the out-of-combat cold path, use targeted pooled updates and add no recurring combat work.
- Fixed deferred unit- and group-frame refresh requests overwriting earlier queued work during combat; all accumulated reasons and element sets now flush together.
- Added a PlayerFrame compatibility mode that keeps Blizzard-owned resource bars functional while the visible Blizzard PlayerFrame remains hidden.
- Migrated legacy Combat and Incoming Resurrection indicator positions to the runtime anchor schema without overwriting explicit profile choices.
- Fixed Raid Group Indicator font-size changes not reaching the compiled live group-frame configuration immediately.
- Fixed spacing and clipping in the Group Frames Range Fade section.

## 6.0-Beta40 - 2026-07-30

### Highlights

- Player frames gained a dedicated Defensive Buffs lane. MSUF tracks the curated defensive buffs for your class, lets you add or exclude individual spells, and can show the currently active defensive directly in the Player Portrait instead of beside the frame.
- Dispel Symbols now show one symbol for each active dispel type by default on both unit and group frames. The previous single highest-priority symbol remains available as an option.

### Changes

- The player Defensive Buffs lane has its own setup, layout and defensive-spell controls in the Auras page, including a matching preview.
- Defensive Buffs are now enabled by default for new and existing profiles. They stay a normal saved choice afterwards, and the portrait mode can show one to eight defensive icons while retaining the proven single-icon layout by default.
- Unit and group previews gained an element picker, exact X/Y offset inputs, reset and jump-to-settings actions, plus Tab/Shift+Tab selection for handles hidden behind other preview elements. Their layer controls now flow below the canvas, and zoom/pan can be locked while layers change.
- Group-frame previews now render multiple active Dispel Symbol types just like the live frames.
- Aura management is easier to navigate: unit and group blacklists, Custom Aura whitelists, tracked DoTs and player Defensive Buffs gained search, clearer icon-and-Spell-ID entries and explicit Remove buttons. Blacklists can add an entire curated set or a single spell from it; Buff blacklists still accept an exact custom spell, while Debuff blacklists stay curated for 12.x.
- Removed duplicate permanent-aura toggles from the Auras page.

### Fixes & Performance

- Fixed Group Portrait size overrides being forced to at least 16 pixels. Every positive slider value is now kept exactly; 0 still means automatic sizing.

## 6.0-Beta38 - 2026-07-29

### Highlights

- New Dispel Symbol for unit frames and group frames: a placed icon that names which debuff type is on a unit (Magic, Curse, Disease, Poison, Bleed). Choose from three Blizzard sets or four new MSUF sets, each using its own shape per type so it stays readable at small sizes.

### Changes

- The Dispel Symbol can be placed by dragging: switch on its preview in Global Style > Bars or Group Frames > Dispel Symbol and drag the symbols where you want them.
- The Dispel Symbol shows only the highest-priority debuff type by default, or one symbol per active type if you prefer.

## 6.0-Beta37 - 2026-07-29

### Highlights

- Party group frames gained a Portrait, matching the unit frame version: left/right position, 2D or class art, attached/detached/overlay placement, square/circle/rounded/diamond shapes with flat or relief borders, background tint, and an optional cast-spell-icon overlay. Draggable in the group preview and Assistant-settable ("party portrait", "portrait shape"); Raid and Mythic Raid don't get it.

### Changes

- Role, leader and assist group icons now pick their style per-indicator in Group Frames > Indicators, replacing the old scope-wide "Default role icon style" + "Use Midnight Style" toggle. Midnight art is now its own dropdown entry ("UX Pro (Midnight)") instead of a separate checkbox. Old profiles keep resolving through the previous scope-wide setting until an indicator is given its own style.
- On clients older than 12.1, MSUF now says once per login that auras, dispel highlighting and a few other 12.1-only features stay disabled until that patch goes live. Everything else keeps working, so there is nothing to act on.
- The party portrait's border color and opacity moved to the Shape & Border card's Colors shortcut, where the unit frames already keep theirs, instead of two rows on the card itself.
- The group preview gained a Tank/Healer/DPS switch, so per-role resource bar visibility and the role icon can be judged without swapping specs. Clicking a role toggle in the Resource Bar section jumps the preview to that role.
- Edit Mode toolbar controls now tint their label on hover instead of just the surrounding pill, matching the page navigation rail.

### Fixes & Performance

- Fixed the options keybind loading the addon and building the whole options window in the same frame on the first open each session, which could hitch the game. Loading and window construction are now split across two frames; pressing the key again while that's pending is ignored.
- Fixed Edit Mode drags/resizes occasionally snapping a frame back to its old position or size - the single-frame refresh after a drag could still read a stale compiled spec. The spec is refreshed before applying now.
- Fixed the Player frame offering a "Dots on target" aura container: it tracks DoTs on your current target, which never made sense on your own frame. Removed from Player's Aura Style page, workspace tabs, Edit Mode, preview, and Layer Overview; Target, Focus and Boss keep it.
- Fixed toolbar buttons that carry both a tooltip and hover styling (Groups, Exit, Discard All, the frame inspector selector) losing their hover highlight - the tooltip handler was overwriting the button's own hover handlers instead of layering on top.
- Fixed group frame resource bar text being unable to set its own color mode - the Global Fonts Power Text Color control and the quick text-settings Color Mode row were both hard-disabled for group scopes.
- Fixed the party portrait being hard to grab in the group preview: its artwork was drawn on a frame sitting above the drag handle, so clicks landed on the wrong thing. The handle owns the artwork now, and portrait opacity no longer fades the selection outline with it.

## 6.0-Beta36 - 2026-07-29

### Highlights

- Group frame resource bars caught up with the unit frames. The Resource Bar section on the Group Layout page now carries the same cards a unit frame has: "Border & fill" with its own outline toggle and thickness, "Embed into health" and "Detach from frame", and a "Detached placement" card with X, Y, width, height, layer and "Text on detached bar". The bar also reads the same colors the unit frames do, so a resource color set in the Color Painter reaches party and raid members instead of only the frame you picked it on, and the power gradient, the static, dark and unified bar modes and the health fill direction all carry over. Bar art and the color mode stay global, as on the unit page. The card lists every resource color it can reach rather than guessing one from the preview scope, which named the wrong resource whichever way it guessed. The group preview follows all three placements - embedded, attached below, and detached - and the detached bar can be dragged there like any other element.

### Changes

- Both dispel overlays gained a "Preview overlay" toggle - Global Style > Bars for unit frames, Group Frames > Dispel Overlay for group frames. The live tint is drawn by the client and only shows while a real dispellable debuff is up, so style, opacity and layer were impossible to judge. The preview paints an MSUF-owned stand-in through the same layout the real overlay uses, and on the group side it reaches the preview rows in the options window too. It is never written to your profile, drops itself when the page closes or the overlay is switched off, and will not turn on in combat.
- Group frames gained "Fade offline members" in the Range Fade section. It dims a disconnected member to the Offline opacity that section already had, which until now did nothing unless "Hide offline members" was on. Hiding still takes precedence, and the Assistant can set it ("offline fade", "dim disconnected members").
- The group "Group Number" indicator gained a Style dropdown - (2), [2], or a plain 2 - matching the unit frames' Raid Group indicator, and both print through one shared formatter now. Its Anchor dropdown offers all nine anchor points instead of the aura set, and the card says what the number is: the raid subgroup, which a five-player party does not have until you are in a real raid.
- The Group Number can be dragged in the group preview, on a handle that sits on the text itself rather than a fixed box, so where you drop it is where the frame draws it.
- Group frame Spacing goes up to 60 instead of 20.
- The Dashboard's guided setup card carries a "Wago Profiles" button. The link existed only on the recovery card further down the page.
- Class-colored group health no longer offers a health color to edit. Class coloring is one color per class rather than a single foreground, so the picker had been handing out an arbitrary class and writing it into the shared class color table; the card points at Colors > Class Colors instead.

### Fixes & Performance

- Fixed the group Frame Outline's Layer slider never lifting the outline above a name. Group text and icons sit in a foreground band measured from the health bar, while the outline was still on the older band measured from the frame, which topped out exactly where group text begins. Outlines now run on the same scale as the rest of the foreground, keeping text over outline at Layer 0 and the spacing that stops an activating dispel or aggro border from dropping below the outline it replaces.
- Fixed the Group Border having no preview at all. It is drawn on the header anchor, which both the in-game group preview and the options window preview replace, so thickness, padding and color could only be judged with a real group. Both surfaces draw it now through the same geometry the live header uses, and the anchor takes it back when the preview closes.
- Fixed the group preview putting the member name in the wrong place. Group frames anchor the name across the health bar; the preview laid it out as a fixed-width box on the frame, so position and alignment drifted for every offset you set. The preview follows the live span now, and the grab handle fits the drawn text instead of the whole bar.
- Fixed the cast spell icon in the portrait overwriting the portrait itself. Both shared one texture, so every cast and channel that ended rebuilt an otherwise unchanged portrait through an expensive native call. The cast icon has its own overlay now, created only where the feature is on and kept under the same mask, so a cast start and stop is a visibility change.
- Fixed the group number vanishing from frames whose identity the client had not resolved yet: the lookup bailed on anything it could not confirm was a player, instead of only on a confirmed non-player. A raid frame needs no roster call at all now, since a secure header's unit token carries the roster index, and the number is no longer repainted in combat - the roster event driving it also fires for deaths and disconnects, so one deferral is recorded and flushed when combat ends.
- Fixed the group preview keeping a stale group number on screen after the setting was switched off, and printing a bare digit where the frame prints the configured style.
- Fixed the Resource Bar section on the Group Layout page under-sizing its own body, which let its cards bleed over the sections below it.
- Fixed the close button on the text quick settings popup drawing nothing. It was built from the standard button, whose label is inset twelve pixels from each edge - on a twenty pixel wide button that leaves the glyph a negative width. It uses the shared window control now.
- Fixed a bar-anchored name collapsing to its string width while being dragged in the preview: it is anchored left and right, and only the first anchor was captured and put back.
- Selecting the group number's preview handle no longer blanks the Status Icons dropdown, and with it every other status handle. The group number is a placed status text with its own card, not an entry in that dropdown, so it stays out of a selection it can never be part of.
- Fixed the options window rebuilding page header chrome twice on every page switch, and leaving the previous page's header in place when a page failed to build.
- Less work on a target swap. A frame becoming visible skips the full runtime sequence when the identity pass that just ran already covered every element it has, the health gradient curve is prepared once when the bar is configured rather than on the first unit it sees, and a unit token with nothing behind it keeps its compiled prediction routes instead of rebuilding them.
- Menu refreshes no longer restyle navigation buttons, castbar segments, scope selectors and the preview pin button that were already in the state being set.

## 6.0-Beta35 - 2026-07-28

### Highlights

- MSUF can now format every health, power, and resource number the same way on every client language. Blizzard's own abbreviator takes its breakpoints and letters from the game's locale, which inserts a space on some languages ("123 K"), uses different letters on others, and moves the decimal around, so the same value could read differently from one client language to the next. A new "Number abbreviation" control on the Misc page's Language section - Compact or Game default - switches every text surface (unit frames, group frames, class power) to a fixed, locale-independent breakpoint table (12.3K / 123M / 1.23B), with a live example line so the difference is visible before you commit to it. Game default remains exactly what you had, and CJK languages are left alone on purpose, since their abbreviations are intentionally different and were never the problem. The Assistant can set it too, in English and German ("use compact numbers", "zahlen kuerzen").

### Changes

- Cast Bars gained a "Filtering & Feedback" section with two new options, both off by default. "Hide profession casts" drops crafting and gathering casts before they reach a frame - the profession flag is never a protected value, so this also holds for units whose spell data is restricted in PvP. "Show cast pushback" appends the delay a cast has accumulated to its name, for example "Fireball +0.4".
- The per-unit "Power texture" and "Power background" dropdowns are gone from each frame's Visuals page. Power bar art is set once on the Bars page now, and any per-unit override you already had keeps resolving the same way.

### Fixes & Performance

- Fixed channels no longer draining when a cast reports no duration object, which the client hits often. Every manual bar write had started reading fill direction from the unified-direction setting instead of the cast type, so those channels filled like a cast instead of counting down. Channels now always count down unless "Always use fill direction for all casts" is on; casts and empowered casts are unaffected either way, and the native timer and the manual fallback render the same bar.
- Fixed MSUF fighting another unitframe addon over the same frame's parent. The client's frame-hiding accepts a parent that another addon already hid, so MSUF re-asserting its own hidden parent bounced the frame between both addons' hooks until the stack overflowed.
- The "/rl" reload shortcut is only claimed while it is still free, instead of unconditionally. It is a shared convenience command, and claiming it outright let load order alone decide which addon's handler answered it.
- "Sync width to Class Resource" now follows the class power bar's own show/hide transition. Nothing else was watching for that specific change, so a detached power bar could keep a stale synced width after the bar it was following disappeared.
- A detached power bar's fallback width no longer sticks to its last value after its source is hidden. Resolving the width and refreshing it are now separate steps, so a hidden source clears its cached width instead of keeping the stale number.
- The Group Indicators status-icon preview now highlights whichever of "Current" or "All" is the active preview mode, matching the unit frame visuals page and its preview helpers.
- Fixed the Dashboard's changelog and support disclosures jumping the whole page back to the top every time you opened or closed one. Auras and Group Auras already restored the reader's scroll position after this kind of rebuild; Dashboard used a plain page reselect that never carried the offset over. All three now share one implementation, so opening a card near the bottom of a long page no longer sends you back to the first line.

## 6.0-Beta34 - 2026-07-28

### Highlights

- When the Assistant cannot work out which control you meant, it now hands you the relevant part of the menu instead of a generic list. Asking it to "change reseted icon" used to offer "Show options for the current Group Layout page" or "Show general Assistant examples", neither of which has anything to do with the rested icon. Three separate things caused that: the uncertain branch never consulted the Assistant's own knowledge index, the leading command verb dragged the ranking onto an unrelated page, and the misspelling was never corrected. Typos are now repaired against the words that actually appear in MSUF's control labels, command verbs are stripped before searching, and the match has to clear a relevance floor - below it the Assistant still says it does not know rather than confidently opening the wrong page.

### Fixes & Performance

- Fixed "Always use fill direction for all casts" not applying to channelled casts. Channels kept draining from full to empty, so the one option whose entire purpose is to make every cast move the same way left channels running opposite to everything else. A channel now fills from empty to full in the direction you configured, timed by the client itself, and the classic drain remains the default while the option is off. The spark also stays on the bar's moving edge in both modes instead of sitting on the anchor side, and the Cast Bars page preview shows the same thing the frame does.
- Fixed the aura icon border and drop shadow never showing up in any preview. The Icon Border & Shadow settings reached real frames, but none of the preview surfaces drew them - not the Sample and Live preview on the Auras page, not the unit frame preview in the options window, and not the Edit Mode aura lanes - so there was no way to judge a border style without closing the menu and looking at the frames. All three now draw through the same renderer the live buttons use, including the per-scope opt-out and the lane padding, which the previews had been ignoring as well.
- Fixed the Auras page preview not reacting to an icon border or shadow change. The preview repainted before the queued aura update had run and re-read the previous configuration, so it kept showing the old style until some unrelated interaction happened to refresh it - the reason the frames updated but the preview did not.
- Fixed the "Preview as" row and the Sample/Live switch on the Auras page showing no selection at all. Both were built from the plain action button, which draws its selected state exactly like its unselected one, and the selection was never re-stamped on click because switching tabs repaints the preview without rebuilding the page.

## 6.0-Beta33 - 2026-07-27

### Highlights

- The MSUF Assistant can now change close to two hundred settings it used to refuse. A setting stayed read-only whenever nothing proved which values it accepts, so ordinary requests like "set target absorb bar height to 6" were declined even though the slider for exactly that sits in the options window. Those ranges are now taken from the control that owns them: 112 settings gained the range of their menu slider, another 76 gained the closed list of choices their dropdown offers, and texture and portrait-pack fields are checked against the media you actually have installed instead of a fixed list. Anything without that evidence stays read-only, and a build check re-reads the options source, so the range the Assistant writes can never drift away from the slider you see.

### Changes

- "Show cast spell icon in portrait" now also sits on the Cast Bars section's Icon tab, in its own "Portrait Cast Icon" card. It is the same setting as the one under Portrait > More Options and either one updates the other; it is there because that is where it gets looked for. It still needs the portrait enabled, and it works with both castbar providers.
- The Cooldown Manager and global anchor buttons are no longer limited to the advanced Edit Mode layout. They were built only for that layout, so the standard toolbar had no way to reach either one; the toolbar is a little wider now to hold them.
- The Assistant no longer offers a dozen fields that were never controls: legacy mirrors of the health and power text slot modes, of the group aggro border and the highlight priority toggle, the tooltip style derived from the anchor dropdown, and interface state the options window keeps for itself, such as its own size and the dashboard's tip counter. Each of them was answered as if it were a setting, so "set the window width" could land on the options panel instead of a frame.

### Fixes & Performance

- Fixed AFK and DND text never appearing on anything but the player frame. The client does not report another unit's away toggle through the event MSUF was listening to, so a target or party member going AFK changed nothing until something unrelated happened to refresh the frame. Frames that show AFK or DND now listen for the event that actually carries it, filtered to their own unit.
- Fixed AFK, DND, dead and ghost text falling back to the base position and size after a refresh that did not come from a flag change - a font change, a PvP context change, or a group reseed. The placement that belongs to the shown state is now applied at the same moment the rest of the text is.
- Fixed the aura "Decimals below sec" sliders reading back the global value in the options window. The per-unit value is stored in the shared layout, and the menu stopped looking before it got there, so the slider could show something other than what the frame was using.
- Fixed the Assistant losing the subject of a help answer on /reload. "Where is it" or "explain that simpler" then resolved against the last setting you changed instead, so you could ask about range fade, reload, ask where it is, and be handed the menu location of an unrelated control. The subject now survives a reload and a logout, and starting a new topic retires it.
- Fixed the Assistant asking a question it could not accept an answer to. When a request matched several controls it listed them numbered, but replying "2" fell through to "I'm not sure which MSUF request you mean yet". A numbered reply now works in that list, entries sharing a name carry the page that tells them apart, and where no list can be offered the answer says so and suggests a phrasing that names one control.
- Fixed color requests being refused for colors whose setting name does not contain the word "color". Castbar text, the unified bar, the class resource ramp, the group frame font and the targeted-spells text were each published as three unrelated numbers, so asking for one of them got a "no reviewed range" refusal instead of a pointer to the color picker. A color is now recognised from its red, green and blue parts existing together, which no naming convention can defeat.

## 6.0-Beta32 - 2026-07-27

### Highlights

- The GCD bar is back, rebuilt for 12.1. When an instant spell triggers the global cooldown, the Player castbar runs a short bar for it, carrying that spell's name and icon and the remaining time. The old version approximated the cooldown from a fixed base value; this one asks the client for the real, haste-scaled window, so the bar ends when you can actually cast again. Fill and time text are driven natively by the client, so nothing ticks per frame while the bar runs, and while the feature is switched off MSUF does not even listen for the event. A real cast, channel, or empowered cast always owns the castbar and is never pushed aside by the GCD. The feature is off by default and lives in a new "GCD Bar" section on the Cast Bars page, with separate toggles for the time text and for the spell name and icon.

### Changes

- The debuff blacklist is now fully preset-driven. Three curated preset groups joined the list - Challenge/Instance Debuffs (Challenger's Burden and other instance-wide timers), Class/Utility Auras (Stagger and similar class debuffs), and Skyriding/Ride Along Auras - and Sated/Exhaustion now also covers the Evoker's Fury of the Aspects lockout. The spell sets are shared with EnhanceQoL's daily-verified never-secret list, with thanks to R41z0r.
- The free-form "Spell ID, link, or name" entry was removed from the Debuff blacklists on unit and group frames. Debuff data is secret at runtime on 12.x clients, so a hand-typed spell ID could never match anything outside the curated never-secret sets; the presets above are now the way to build the debuff list, and existing entries keep working. Buff blacklists are unchanged and keep their free-form entry.
- The "Reset All" button in the options toolbar is now called "Reset page", and it carries a tooltip naming the page it will reset. It never touched anything but the page you were looking at; only the label suggested otherwise.

### Fixes & Performance

- Fixed custom raid target marker icons and status icon packs never reaching the marker. On 12.x, drawing a default marker slices whichever texture the region is holding at that moment, so once a custom icon or an icon pack had been placed there, the marker could show a cut-out piece of that artwork instead, and switching back to the custom icon afterwards could be skipped altogether. The marker now restores the stock marker sheet before slicing and clears its cached coordinates, and a custom icon is used even on frames whose marker index the client keeps hidden.
- Fixed MSUF blocking Blizzard's protected slash commands. The options loader and the Assistant's coverage command each wrote to the shared slash command table while loading, which marks that table as addon-owned; because the client re-reads it for every slash command, protected ones such as /pvp then failed with an "action blocked" error. Neither module writes that global in the game any more.
- Fixed the Cast Bars page leaving its demo cast running on the real castbar when the options window was closed straight from that page.

## 6.0-Beta31 - 2026-07-26

### Highlights

- The global castbar page now previews on the real castbar. While the page is open, the unit picked by its unit segment runs a demo cast on the actual frame out in the world, so size, texture, position, and text are judged where they will really be seen instead of against a mock. Picking Boss brings up the boss frames underneath so boss castbars anchor exactly like they do live. The preview is purely temporary: it never writes the persistent preview or test-mode settings, it follows the selection, it disappears when the page closes, and it tears itself down the moment combat starts, so it costs nothing while playing.
- Custom aura containers now preview the spells they actually track. A lane used to draw a row of identical placeholder icons that told you nothing; it now shows one icon per configured spell with that spell's own artwork, capped by the lane's icon limit. The Target DoTs container applies the same include filter the runtime uses, so the preview shows exactly the icons that will appear on the frame - and a container with nothing configured previews nothing.
- Boss aura lanes are visible from the boss page without entering Edit Mode. While the page owns the boss preview, the aura lanes render on those preview frames with no header, backdrop, or drag handling, so they read as a plain preview of the auras rather than an editing surface, and they stay put when you leave Edit Mode.

### Changes

- The shipped default profile has been re-captured against the full 6.0 settings surface, so a fresh install now starts with a considered opinion on the portrait, aura, castbar, and group-frame controls added during this cycle instead of falling back to per-key defaults for them. Existing profiles are untouched; this only applies the first time MSUF sets itself up.
- "Bar mode" on the Global Colors page is now a single segmented row. The four mode cards and the dropdown that repeated the same choice have become one control, which is also the control search and the Assistant address, so the visible widget and the automated one can no longer drift apart. The per-mode tooltips moved onto the segments and the section is more compact.
- The MSUF Assistant dashboard card no longer carries the red "Early Alpha" tag.

### Fixes & Performance

- Fixed the % sign disappearing from health text on some frames. Each slot's "Hide % sign" setting could leak from the Right slot onto the Left and Center ones, so a frame showing its percentage in the center - the shipped default for the target frame - hid the symbol even with its own toggle off. The player frame shows its percentage in the Right slot and was never affected, which is why it looked like a target-only problem. The per-slot absorb icon leaked the same way, and a per-slot "show the % sign" is no longer overruled by the global setting.
- Fixed castbars freezing on their previous timing. Whenever a cast reused the frame's duration container - pushback, channel updates, and every new cast on the same frame - the fill kept drawing the old cast's progress, because the client snapshots the duration when the bar is bound. Empowered casts were affected the same way.
- Fixed the per-slot health text settings ignoring "Reverse order". Reversing mirrors the whole line, but only the slot contents moved: font size, X/Y offset, and the direct-layout anchor and color stayed on the physical side, so the "Selected slot" sliders edited the hidden text and appeared dead. Every per-slot setting now follows its content, in the live frames and in both menu previews, where the drag handles and the focus ring now also point at the text you actually see.
- Fixed reverse order barely working on group frames at all: the reversal was applied twice, so the text modes snapped back to normal order while the hide-% and absorb-icon settings stayed mirrored.
- Fixed "Copy to" carrying only part of a portrait. Width, height, placement, detached anchors, overlay alignment, layer, opacity, pan, and border art were left behind, so the copy's geometry disagreed with the portrait it was copied from. Border and background colors are still shared by all units and deliberately stay out of the copy.
- Fixed health bar opacity in the group preview not matching the frames. The preview faded the bar in a way the client discards on the next value change; it now fades the fill texture like the live frames, scales the heal, absorb, and heal-absorb overlays with it, and fades the texts along unless "Keep text + portrait visible" is on.
- Fixed four Assistant phrasings landing on a neighbouring setting: bar outline draw order was swallowed by outline thickness, Custom aura container geometry was answered by the Buff/Debuff shortcut, aura live-filtering claimed the group externals layer, and power bar textures were written to the global bar texture.

## 6.0-Beta30 - 2026-07-26

### Highlights

- The complete options interface now lives in its own Load-on-Demand companion and is loaded only when configuration is requested. Normal gameplay no longer eagerly loads the large Menu2 implementation, while the minimap button, slash commands, Edit Mode, search, guided setup, and Assistant routes keep their existing entry points.
- Portraits can now be Attached, freely Detached, or placed as an Overlay inside the health bar. Independent width and height, nine-point anchoring, layer, opacity, and pannable zoom controls make rectangular and watermark-style portraits possible without adding per-frame work.
- Added Relief portrait rings and shape-following flat borders for Square, Circle, Rounded, and Diamond portraits. Border direction rotates the relief lighting, and static colors remain zero-cost after settings are applied.
- Menu search now ships with a complete prebuilt index, so the first search sees controls on every page without building those pages or causing the previous first-use pause.

### Changes

- Portrait placement and border controls now route through the correct unit workspaces, guided-tour targets, search routes, and Assistant settings.
- The unit-frame core was extracted into an isolated embeddable `MSUFUnitFrames` framework while preserving the existing MSUF API and legacy compatibility bridges.
- The 6.0 upgrade tour grew to sixteen curated highlights: Spell Indicators, Fill Direction, the portrait overhaul, and status icon packs joined the lineup, existing cards were refreshed for the newest features, and the layer card now shows an inline preview of the layer sub-menu instead of routing away.
- Updated all supported locales for portrait placement, geometry, border art, long-duration aura suffixes, and the expanded upgrade tour.
- The Assistant companion now declares the MSUF addon icon, so the load-on-demand module carries MSUF branding in the addon list.
- The support card now credits Aur0r4 for the shipped default profile alongside Mapko and R41z0r, in every supported locale.
- Assistant control schemas, reviewed inventory evidence, and reproducible release gates were refreshed for the Beta 30 control surface and three-addon package.

### Fixes & Performance

- Fixed permanent auras retaining a recycled countdown, and promoted long aura durations to localized hour and day displays.
- Batched aura style applies, removed redundant native calls, and trimmed icon artwork work when the resulting aura state did not change.
- Fixed color controls that did not apply their new color live while the picker was open.
- Fixed unit-to-unit copy operations losing source semantics for settings whose meaning differs by unit.
- Reused portrait identity keys and aligned live and preview overlay sizing to avoid unnecessary portrait work and geometry drift.
- Removed the Anchor Picker's full-UI hover scans; hover validation now stays within a bounded candidate set.
- Search is fully quiescent in combat, understands raw keys such as `gf_party.hpTextMode`, and deduplicates controls by stable route identity.
- Group frames now apply their one-time startup visuals only after Blizzard's secure header bounds have settled, preventing saved opacity and visual state from being applied against transient login geometry.
- The Options loader is zero-idle until configuration demand, preserves saved UI-scale behavior in the always-loaded core, and keeps configuration loading blocked safely during combat.
- Fixed the options unit preview clamping tall or narrow frames to landscape proportions. Edit Mode writes and the preview mock now share one legal size range (40-800 wide, 8-200 high), so frame-relative elements such as the raid marker preview exactly where they land on the live frame.

## 6.0-Beta29 - 2026-07-25

### Highlights

- Added a "Border Style" choice for aura icons. Solid is the crisp pixel ring you already had, Soft Glow adds a halo around the icon, and Shadow shades the icon's own edges the way a drop shadow falls across artwork. Blizzard's tooltip, dialog and achievement frames plus every LibSharedMedia border can also be picked as icon border art, and Thickness scales the edge.
- Replaced the aura icon shadow with a real soft drop shadow. It used to be two stacked hard rectangles, which read as chunky black steps around every icon; it is now a single smooth falloff with rounded corners. It is drawn once when a button is created, so it still costs nothing while playing.
- Aura icon border and shadow can now be switched off per frame: Player, Target, Focus, Boss, Party, and Raid each have their own "Use icon border & shadow on ... frames" toggle, while the style itself stays one shared block. An excluded frame compiles the style away completely instead of drawing hidden regions.
- Fixed Boss frame borders going soft or uneven at some heights. Boss frames now place their border, health bar, power bar, and attached castbar on one shared absolute physical-pixel rectangle instead of inheriting the half-pixel phase a centered container picks up at odd heights, so every edge stays a crisp 1 px at any Boss height and UI scale. Attached Boss castbars move to an edge-to-edge anchor; an existing offset is converted once and keeps its position on screen.
- `/msuf edit` now starts MSUF Edit Mode instead of opening an empty "native page missing" page, and it accepts a frame name: `/msuf edit target` drops you straight onto the Target frame, and typing it again while Edit Mode runs switches frames rather than closing it. `/msuf lock` leaves Edit Mode.
- Added profile slash commands. `/msuf profile` lists your profiles and marks the active one, `/msuf profile <name>` saves the current settings as a new profile and switches to it, `/msuf load <name>` loads one by full name or by a unique prefix, and `/msuf delete <name>` removes one once you repeat the command. `/msuf default` resets every setting in the active profile, which is what `/msuf reset` never did: that one only moves frames back.

### Changes

- Added six bundled bar textures contributed by Aur0r4 - "MSUF Dreamy", "MSUF Dreamy Soft", "MSUF Dreamy Ultra Soft", "MSUF Foggy", "MSUF Glass", and "MSUF Mirrored Glass" - which show up in every texture dropdown: health and power bars, bar backgrounds, castbars, class resources, and group frames.
- Added a per-unit "Layer (0-30)" slider for the castbar icon under Castbar > Advanced > Icon Style, on Player, Target, Focus, and Boss. 0 keeps the icon just above the bar and moves it together with the whole-castbar layer, exactly as before; 1-30 pins the icon to that frame level on the shared layer scale, so a large icon can be ordered in front of or behind the bar, texts, and other frame elements. Copy-between-units, reset, and the Assistant all know the new setting.
- Every `/msuf` sub-command now registers itself in one shared list that both the dispatcher and the help text read, so `/msuf help` shows exactly what is loaded. The everyday commands are grouped by topic, and `/msuf help all` adds the diagnostics. The Dashboard's "Print Help" button prints that complete list.
- Added `/msuf search <text>`, which runs a menu search and opens the results, plus `/msuf version` for the version, active profile, and Edit Mode state, and `/msuf reload` as a spelled-out `/rl`.
- Anything `/msuf` does not recognise as a command or a page name is now treated as a menu search instead of opening a blank page, so a typo or a half-remembered setting name still lands somewhere useful.
- The Gameplay page's "Preview" and "Reset TotemFrame layout" buttons now measure their translated label instead of assuming the English width, and wrap onto a second row when the pair no longer fits side by side. The Preview button lights up while the preview is running, and the From/To anchor dropdowns no longer overlap each other at narrow menu widths.
- MSUF Edit Mode gained a frame picker. Overlapping frames used to be a dead end — the frame on top swallows the click and the one underneath cannot be selected at all — so the HUD now lists the placeable elements and selects the one you pick, no dragging things out of the way first. The list follows your current selection, closes with the HUD, and is unavailable in combat.
- The 6.0 upgrade tour now targets 5.76 and older, and covers the features an upgrader would otherwise never stumble onto: Priority Frames, the Colors painter, and MSUF Edit Mode, whose card starts Edit Mode directly since it has no settings page to open. The group frames and Auras3 cards now name what actually changed — adaptive layouts and scaling, per-lane aura filters and blacklists, the Dispel Overlay page, role icons and range fade — instead of describing the area in general terms.
- "Copy to..." on a unit page now carries what the page actually owns. Frame Basics takes the whole per-unit Bars override — bar and background texture, outline, highlight priority and triggers, dispel overlay, absorb, heal prediction, and gradient — along with the override switch itself, so a frame that was following the global Bars page keeps following it. Text takes the per-slot offsets and the unit's font settings (font, outline, shadow, color, name shortening). Portrait, Power Bar, Castbar, and Layout pick up the fields that were quietly skipped, including portrait decoration, power bar textures, castbar frame level, and the Boss layout mode and spacing. Group frame copying gains the absorb text icons and the DND status text. Castbar X/Y still only travel while the castbar is anchored to its frame: detached, those are absolute screen coordinates and copying them would stack both castbars in one spot.
- The Assistant now resolves text-movement follow-ups against the object you were just talking about. "move the power text up" names the text but not the frame that owns it, so it used to fall through to a fuzzy search that could land on any control sharing a word - which is how "power text" reached Class Resource Text. Asking a retained text object for a control it does not have, such as an anchor on Health Text, now reports the controls that object really has instead of asking you to name it again.
- Widened what the Assistant can change directly: profiles, unit frame power, base and bar settings, aura colors, castbar details, and the texture and gradient context all gained registry coverage. Action-backed menu controls now also carry their argument contract, so they are published as real actions rather than being downgraded to guided steps - the new "New character profile" dropdown among them.
- Updated all supported locales for the new aura border styles and per-frame icon styling, the castbar icon layer, and the slash-command help and profile messages.

### Fixes & Performance

- Fixed the Blizzard TotemFrame preview ignoring the mouse: `SetOnUpdateMode` takes an enum value rather than a name, so passing it a string left the drag driver switched off and the preview only moved by arrow keys. Every call site is corrected in the same pass - the TotemFrame preview, aura group dragging in MSUF Edit Mode, the class resource preview animation, and the position debug overlay - and each one now tolerates a client that does not offer the method at all.
- Fixed the TotemFrame keeping MSUF's position after the feature was turned off during combat, which held until the next enable or UI reload; the restore now completes when you leave combat.
- Stopped refreshing the TotemFrame on every successful player cast. Blizzard's own rebuild is hooked instead, which covers totem drops, shapeshifts, talents, and spec changes in one place, so the two timers that ran per cast are gone. Each refresh also verifies parent, anchor, scale, and strata before writing, so a Blizzard-driven rebuild costs a handful of getters instead of a full re-layout.
- Fixed `/msuf gfhoverdebug` doing nothing at all: only a handful of sub-commands were forwarded from `/msuf` to the older handler, and everything else fell through to the page opener and drew an empty page.
- Dropped `!msuf help` and `/msufdbgpos` from the help output. The chat trigger was removed a while ago and the position debugger is not shipped, so the help listed two commands that did not exist. Diagnostic commands now add themselves to the help from the file that owns them, which makes that class of drift impossible.
- The compiled aura icon style is memoized per runtime configuration, so all lanes in a refresh share one style table instead of each re-reading the database and re-resolving its border media.
- Fixed Class Resources ignoring auto-hide in three situations, each leaving the bar at whatever opacity the previous repaint happened to set until some unrelated event moved it: a secret power value, which only rules out the full and empty checks but not the combat one; an idle Ebon Might timer whose remaining time never changes; and the refresh that first switches the bar on at login, spec change, or feature toggle.
- Fixed Smooth fill doing nothing in combat since Beta 26. The hot-path rework started writing restricted (secret) health and power values without the configured native interpolation, and in combat live values are restricted - so health bars, the Player power bar, Class Resources, Alternative Mana, and the Class Resources Player HP bar all snapped exactly when smoothing is meant to show. The StatusBar API accepts a restricted value together with an interpolation mode and animates it client-side, so those writes now keep the configured smoothing; only the write deduplication still skips restricted values, which never enter Lua comparisons. Class Resources also stopped paying for repaints that change nothing: pip values and the resource text are deduplicated Lua-side now, so an aura or power event that leaves a pip as it was no longer issues a native call for it.
- Fixed the Devourer Demon Hunter class resource ignoring Separator and Pip gap. It was drawn as a single continuous bar, so Outline was the only style slider that changed anything. It now draws one segment per soul fragment - counted the way Blizzard's own bar counts them, from Dark Heart outside Void Metamorphosis and from the collapsing star cost inside it - so separators, pip gap, and hide-when-full or hide-when-empty behave like they do on every other class resource. A client that does not report a usable count keeps the previous single-bar fill.
- Fixed the Assistant dashboard card showing its "Early Alpha" notice only after the companion had loaded, so the placeholder shell carries it too.
- MSUF Edit Mode's quick popup "Copy to..." copied the source frame's position as well, which dropped the destination exactly on top of it — and a stacked frame cannot be grabbed to drag it back off. It now copies size only and says "Copy size to...", on both unit and group popups. Use the unit page's copy dialog when position really should travel.
- Fixed aura preview stack and timer text ignoring their configured anchor, so a corner placement no longer renders centered, and resolved the preview font once per font, size, and outline instead of re-resolving it on every stack and timer update.
- Expanded the Core Lua 5.1 suite to 164 passing tests, including new aura border style, slash-command registry, Devourer class resource, and unit copy coverage regressions.

## 6.0-Beta28 - 2026-07-25

### Highlights

- Fixed unit frame and group frame tooltips not appearing on hover at all; hovering Player, Target, Focus, Pet, Party, and Raid frames shows the unit tooltip again, and the related tooltip settings do something once more.
- Rebuilt aura icon layering on one shared 0-30 scale per frame kind, so an aura lane at layer 7 now renders above a text at layer 5 and below one at layer 9 instead of sinking below every text and status element.
- Added "Show Weapon Enchants (Player)", which renders temporary weapon enchants as native icons inside the Player buff lane.
- Menu previews now mirror the live frame: real name, class, portrait, level, reaction, and exact Health/Power/absorb values, with the stylized sample kept as the fallback.
- Fixed the Anchor Picker freezing the game while open by moving the expensive anchor-cycle walk out of the hover loop; rejected targets are now reported when you confirm one.
- Retired the separate Class Resources detached power textures so the Bars page and the Player unit page own the power bar's art whether it is detached or not; a customized detached texture migrates onto the Player page once.
- Fixed the MSUF Color Picker's color wheel, brightness bar, and opacity slider ignoring the mouse, which left the compact picker looking frozen; dragging them changes the color live again.
- Fixed the Castbar texture not stretching across the bar: the fill repeated the 256 px art instead of scaling it, which showed a seam near the right edge of the default Player and Target castbars and cut the gradient short on narrower ones.
- Rebuilt the Custom Aura full-frame Glow effect: instead of stretching Blizzard's square action-button alert art over the wide health bar, the glow is now a crisp radial halo with round corners that fits any bar shape. It renders from eight static slices of one small texture with no animation, so an active glow costs nothing per frame; the marching-ants glow stays on square aura icons where it belongs.

### Changes

- Moved the Aura "Icon Border Color" and "Icon Shadow Color" swatches to the Colors page under a new "Icon Border & Shadow" card, reachable from the Aura style section through the three-dot color shortcut. Thickness, size, and alpha stay inline.
- Added a "Lane Padding" slider that insets aura icons from the lane box using the native flow padding.
- Replaced the Class Resources "Power Textures" card with a "Shape Outline" card that only keeps the Round/Crystal/Orb edge it still owns.
- Made "Reset to defaults" drop the matching runtime caches, so a reset frame no longer keeps pre-reset aura offsets, spell-indicator anchors, textures, castbar styling, or positions.
- Hidden group frames now unregister their unit events by default instead of only when opted in; single frames are excluded because their unit is already gone when hidden. `/msufgp suspendhidden default` restores the automatic behavior.
- Added the `/msufauralayers` diagnostic, which dumps the aura level/strata chain and probes host and container layering live. It is inert until invoked.
- Added "New character profile" to Profiles > Profile Management, which picks the profile a brand-new character starts on instead of always landing on Default. The active profile itself stays a per-character choice, and the setting clears itself if the profile it points at is deleted.
- Made the menu accent color own only the interactive layer by default: navigation, tabs, pills, focus rings, and highlights follow the accent while panels stay midnight. The new "Tint menu surfaces" toggle under Global > Misc > Menu behavior restores the full re-tint of panels, borders, and the navigation rail, and applies after a UI reload just like the accent itself.
- Split the Custom Aura "Icon Style" card into the same accordion sub-sections the Buff and Debuff style pages already use - Basics, Stack Count, Cooldown Text, and Duration Bar - for every custom container including Dots on target. Detail controls now gray out while their master toggle is off, so it is visible at a glance which sliders belong to which feature.
- Brought Custom 1-3 and Dots on target to full feature parity with the Buff and Debuff lanes: Basics gained Icon Zoom, a container Opacity slider, and a Dispel-type Border choice for harmful containers, and a new Ordering section carries the same Sort By and Order options the lanes have. The shared "Lane Padding" inset now applies to custom containers as well, and all custom style sections show the same collapsed-header summary badges as their lane counterparts.
- Updated all supported locales for the new aura color, shape outline, icon border/shadow, new character profile, and menu surface tinting controls.

### Fixes & Performance

- Folded aura lanes that legacy builds and imports had pinned to the MEDIUM strata back to AUTO exactly once, so aura layering can be ordered against bars and texts again; a deliberately re-picked strata is kept.
- Made the aura container the single layering authority and stopped writing AuraButton levels and strata entirely, which is the surface PTR 7 restricts hardest.
- Fixed spell indicator icons on unit frames rendering a full band below every text at the same layer.
- Fixed an aura lane dying when a filter token Blizzard rejects reached the native validator; the lane now falls back to its plain base filter and reports the reason.
- Fixed the group and unit preview raid group number, target-of-target name, and portrait so they follow the live roster and unit instead of a fixed sample.
- Fixed preview edits not reaching the live frame when no host panel was attached, and when the text-layout entry point was unavailable.
- Made in-combat hovers cost a single flag read while tooltips are set to Never or Out of combat, recomputed only on combat transitions and setting changes.
- Debounced group frame tooltips by a short hover delay, so sweeping the cursor across raid frames only builds a tooltip for the frame it settles on.
- Collapsed the aura combat check to a single upvalue read after the aura container has loaded once, so combat identity refreshes pay no C calls there.
- Moved aura strata and level writes behind the geometry signature guard, so content-only refreshes such as aura swaps and identity updates perform no widget calls.
- Coalesced live preview refreshes on a wider window, capping value streams at five renders per second, and dropped every listener for the duration of a fight.
- Removed the `pcall` wrappers from aura font application and validated `SetFont` through its return value instead.
- Fixed the detached power bar preview and the global texture refresh still resolving the retired detached texture keys.
- Made the repair that runs when a character's active profile has gone missing always clone the same source — Default when it exists, otherwise the first profile by name — instead of whichever profile the table happened to hand back first.
- Fixed menu labels becoming unreadable under a bright accent. Rotating the palette onto a new hue does not preserve luminance, so accents like the gold class colors or Jade could leave near-white text on a light pill. The text ramp is now re-validated against WCAG contrast after an accent is applied, and an accent-colored pill darkens to a deeper shade of itself rather than flipping its label to black. Success, warning, and danger colors are never touched.
- Brightened disabled control labels from a 2.4:1 to a 3.7:1 contrast ratio against the panel, so a gated control still reads well enough to tell what enabling its parent would unlock.
- Dropped three menu textures per glassed frame — the grain, the outer glow, and the top-line bloom — plus the panel depth grain. All of them carried 0.008-0.014 alpha in a color within ~0.01 of the surface beneath, which resolves to less than one 8-bit level: they cost draw calls to render nothing visible.
- Expanded the Core Lua 5.1 suite to 159 passing tests, including new anchor picker scan budget, preview live parity, page reset cache purge, and new-character profile selection regressions.

## 6.0-Beta27 - 2026-07-24

### Highlights

- Aura Border Styling
- All features ready for PTR 7
- MSUF 6.0 reached feature complete status

## 6.0-Beta26 - 2026-07-24

### Highlights

- Expanded the Assistant with more natural explanations, follow-up context, safer scope selection, and stronger move, anchor, color, number, enum, and boolean request handling.
- Reworked Unit Frame and Group Frame runtime paths to share event-owned identity and value state, coalesce text and prediction refreshes, and remove unnecessary idle, range, threat, and lifecycle work.
- Unified 12.1 Group Aura slot ownership for Spell Indicators, dispel visuals, and fixed external icons, including secret-safe party range gating and safer native container reuse.
- Added clearer Group Frame provider controls for MSUF, normal Blizzard ownership, forced Blizzard frames, and fully disabled frames.
- Added an optional "Show cast spell icon in portrait" mode that temporarily replaces 2D or class portraits during casts, channels, and empowered spells.
- Added compact top-right three-dot color shortcuts across supported Menu2 cards so their exact scoped colors open directly in the shared color picker.
- Improved Aura styling workflows and live previews across Menu2, Edit Mode, Unit Frames, Group Frames, and custom Aura containers.
- Added a Fill Direction setting per Unit Frame so Health and Power can fill left to right, right to left, bottom to top, or top to bottom.
- Added dedicated Power bar textures with a shared Bars default and a per-unit override, so a power bar no longer has to inherit the frame's bar texture.

### Changes

- Split status text presentation from status icons and migrated existing Unit Frame and Group Frame profile values automatically.
- Made Health, Power, Class Resource, and Alternative Mana smoothing explicit opt-in settings while preserving Quick Setup as an intentional smoothing preset.
- Simplified contextual text editing, added direct Bars/Aura/Text color targets, refined accordion and dashboard visuals, and suppressed redundant shortcuts on the dedicated Colors page.
- Completed Menu2/Edit Mode source coverage for all shipped locales, including the new portrait, provider, status, Aura, and color-picker controls.
- Replaced the per-frame "Reverse fill direction" toggle with a single Fill Direction dropdown that combines the fill axis and direction; existing reversed frames keep their setting.
- Added a "Power textures" card to every Unit Frame page and matching Power bar texture defaults on the Bars page, with the Class Resource detached texture still taking precedence for a detached Player bar.
- Added the /msufgp group event pulse profiler, which reports how much in-combat group-frame time flows through compiled event routes versus work outside them. It is inert until switched on.

### Fixes & Performance

- Reduced Castbar first-cast work, duplicate native cleanup, and Auto Width fan-out with per-source dirty routing and reusable geometry state.
- Kept Blizzard's native Target and Focus Castbars untouched unless the frame is explicitly owned by MSUF.
- Reduced duplicate health, power, class-color, NPC-kind, status, prediction, and text reads across hot event paths.
- Coalesced text and prediction rendering, narrowed Group Frame event routing, retired stale unit subscriptions, and cancelled inactive range timers immediately.
- Consolidated compatible Group Aura slots and flowing icons into shared native owners, including secure-header container birth and separate secret-safe Party range gating.
- Compiled lean Health, Power, Prediction, and Threat routes for Group Frames, reusing resolved values directly and skipping consumers that have no visible work.
- Kept suspended secure Group Frame children in a stable inventory so roster rebinds reactivate them without duplicate entries or stale active routing.
- Improved offline Group Frame visibility, status targeting, level/name anchoring, secret-safe absorb handling, and profile migration behavior.
- Fixed the "Power bar border" toggle and "Border thickness" slider being ignored while the power bar was detached; a detached bar now uses its own unit frame's border in both the flat and rounded skins. The Class Resource "Power bar outline" slider keeps its Round/Crystal/Orb edge and is disabled for the Bar shape, and a customized value migrates into the affected unit's border once.
- Fixed detaching the power bar silently repainting it: an unset detached background texture now follows the global bar background instead of borrowing the foreground, and the detached texture overrides no longer leak from Player onto Target, Focus, or Pet.
- Wrote percent-only Group Frame health and power text inline in the same compiled route pass as the bar, skipping the deferred dirty-text ticker for the most common raid text shape.
- Started the timed-aura driver only while an Aura slot actually owns an aura, so empty slots add no shared OnUpdate work.
- Dropped the alternate-power event registrations from Group Frame power bars and gave flat absorb setups a lean writer that only updates values.
- Removed the native health-bar measurement from the per-event prediction layout check by caching it and invalidating on real bar resizes, authoritative refreshes, and applies.
- Expanded the Core Lua 5.1 suite to 155 passing runtime, Menu2, Assistant, Aura, Castbar, Group Frame, smoothing, status, and hotpath regression tests.

## 6.0-Beta25 - 2026-07-21

### Highlights

- Added a customizable Maximum Health Loss overlay for Unit Frames and Group Frames, with texture, loss color, overlay opacity, background opacity, and a live effect preview.
- Replaced the old shadow-strength presets with a scoped Shadow Opacity slider and 1 px / 2 px Shadow Distance controls; existing profile values migrate automatically.
- Added independent Font Size controls for each selected left, center, and right Health/Power text slot, with matching live previews.
- Added real opacity controls for Health and Power backgrounds, including exact live-preview parity and consistent class-colored backgrounds.
- Refined Menu2 with compact reference previews, clearer shared settings layouts, and highlighted open accordion sections.

### Changes

- Added compact and expanded preview modes across Unit Frame, Group Frame, Class Resource, and Color Painter workflows.
- Unified repeated settings and color-card layouts for clearer navigation and more consistent controls.
- Improved Group Preview ownership so heavy native previews can be reused safely between Group Frame pages.
- Updated all supported locales for the new font, background, preview, and maximum-health-loss controls.

### Fixes & Performance

- Reduced Menu2 opening, resizing, search, font-refresh, Color Painter, and preview work through lazy section builds, reusable layouts, cached control metadata, and pooled preview targets.
- Cached normalized search queries, font probes, profile reads, and Aura default seeding without adding idle or combat polling.
- Fixed slider drags so the complete gesture, including the final released value, creates exactly one Undo/Redo step.
- Fixed rounded frame masks on login and kept class-colored backgrounds correct for players, NPCs, pets, bosses, and temporarily missing units.
- Prevented background opacity from being multiplied twice and kept color changes attached to the active imported profile.
- Expanded Lua 5.1 regression coverage for Menu2 cold paths, preview lifecycles, text-slot sizing, opacity, history, Auras, and rounded-frame startup.

## 6.0-Beta24 - 2026-07-21

### Highlights

- Rebuilt Colors and Color Painter with focused categories, clickable live previews, reusable brush colors, quick reset actions, and lazy loading for faster navigation.
- Added global mouseover highlight styles: a portrait-safe soft gradient or solid border with configurable color and size across Unit Frames and Group Frames.
- Expanded Unit Frame and Group Frame text controls with clearer slot editing, combined HP + Absorb formats, per-slot shield icons, color modes, placement, and layers.
- Redesigned the Edit Mode quick popups and added customizable menu accent themes.
- Added ArcUI cooldown anchors for supported third-party cooldown layouts.

### Changes

- Added Player & Target, Party & Raid, Castbar, Aura, Power, and Class Resource color workspaces with matching preview targets and deep-link navigation.
- Added Dark, Class Color, Unified, and Gradient health-color modes plus shared text-color controls inside the Colors workflow.
- Moved mouseover highlight behavior to Miscellaneous while keeping its colors in Colors, and updated Menu search and Assistant routing accordingly.
- Improved Edit Mode popup layouts, responsive controls, and direct access to the relevant Unit Frame, Group Frame, Aura, and Castbar settings.
- Added menu accent presets, class-color accents, and custom accent colors.
- Added a reload recommendation when switching the Player Castbar back to Blizzard's provider.
- Removed the obsolete UUF profile importer and its no-longer-needed compression libraries.
- Updated all supported locales for the new text, Colors, Color Painter, Edit Mode, and highlight controls.

### Fixes & Performance

- Coalesced Group Frame header rebind, OnShow, and range-settle work so roster layout changes refresh once without adding polling or combat hot-path work.
- Preserved configured health-bar backgrounds when health colors refresh.
- Kept rounded and square mouseover highlights on cached, direct hover paths and live-applied style changes without a full color refresh.
- Reused event-owned Unit Frame health, power, prediction, identity, and status state to avoid duplicate reads and unnecessary event routes.
- Restored compact text-slot controls and changed status toggles to refresh in place.
- Improved combined absorb text, class-colored HP text, Aura growth anchors, Castbar provider handling, Power visibility, screen clamping, and late-anchor retry behavior.
- Expanded Lua 5.1 regression coverage for text, status, Edit Mode, ArcUI anchors, colors, highlights, Group Frame coalescing, and runtime routing.

## 6.0-Beta23 - 2026-07-19

### Highlights

- Updated Edit Mode with a compact dockable toolbar, responsive layouts, auto-hide, and zero idle polling.
- Rebuilt the Color Picker with progressive controls, palettes, precise RGB/HEX input, and faster color pages.
- Added configurable Castbar icon-border thickness and pixel-perfect outlines across live frames and previews.

### Fixes

- Reduced Unit Frame and Group Frame runtime work by reusing event-owned health, power, prediction, and threat state.
- Moved Group Frame database repair out of combat and steady runtime paths.
- Fixed Castbar auto-width, native duration handling, secret-safe target colors, and outline colors after border changes.
- Fixed legacy `UI_Parent` anchors and prevented repeated retries for unavailable custom anchors.
- Fixed first-open custom Menu fonts, direct menu navigation, and Aura workspace sizing.
- Completed Edit Mode and Color Picker translations and expanded regression coverage.

## 6.0-Beta22 - 2026-07-19

### Highlights

- Added target DoT lanes with curated class spells and full-frame effects.
- Unified Undo and Redo across Menu2 and Edit Mode.
- Added beginner Quick Setup, Coolinator anchors, and scoped icon zoom.
- Refined color tools, Menu search, and window controls.

### Fixes

- Fixed clipped Level and status-indicator controls.
- Improved castbar interrupt feedback and inactive resync handling.
- Reduced Unit Frame and Menu runtime work, especially during combat.
- Preserved legacy group text geometry, class-resource stacks, and character keybindings.
- Completed Beta 22 Menu translations and regression coverage.

## 6.0-Beta21 - 2026-07-18

### Highlights

- Added separate Blizzard-frame controls for each unit.
- Completed all Menu2 and Priority Frames translations.
- Added ten new bar textures.
- Expanded text, absorb, and prediction settings.
- Improved cooldown-frame width syncing.
- Reduced Menu and Guided Tour workload.

### Fixes

- Frames and previews now stay on screen.
- Fixed incorrect pet-frame colors.
- Fixed Color Painter previews.
- Preview zoom is now preserved.
- Improved old profile migration.
- Improved Assistant controls and recovery.
- Added more regression tests.

## 6.0-Beta20 - 2026-07-16

### Highlights

- Added Pinned Frames (Priority Frames): keep up to five manually pinned group members or automatic tanks in a stable extra strip with hover-hotkey pinning, inherited Party/Raid visuals and click-casting, plus attached or free Edit Mode placement.
- Kept Auras, status indicators, targeted spells, identity updates, and group lifecycles synchronized across normal and duplicated Priority Frames.
- Improved Range Fade for PTR-restricted unit payloads and movement-driven target/focus fallbacks without restoring continuous polling.
- Fixed resurrection status recovery, removed duplicate dependent-unit prediction reads, and tightened mouseover-highlight hot paths.
- Expanded profile compatibility, Priority Frames import/export, Menu and Edit Mode integration, Assistant guidance, and regression coverage.

### Changes

- Added character-specific manual pins, automatic tank selection, one-to-five visible slots, stable ordering, and duplicate prevention for Priority Frames.
- Added a managed hover hotkey with conflict handling, manual pin controls, attached placement, configurable growth and spacing, and a dedicated free-position mover.
- Inherited the active Party, Raid, or Mythic Raid appearance and click-cast behavior while keeping Priority layout settings profile-wide.
- Deferred secure Priority roster and layout changes safely during combat and kept selection event-driven with no ticker or OnUpdate loop.
- Updated Auras, ready checks, targeted-spell icons, names, group status, lifecycle fanout, and visual refreshes for every exact frame copy of a unit.
- Hardened Range Fade for secret UNIT_IN_RANGE_UPDATE payloads, split filtered unit registrations safely, and limited fallback checks to movement while needed.
- Rechecked dead, ghost, and offline labels after resurrection even when PTR group health values remain protected.
- Coalesced dependent-unit prediction with the authoritative identity refresh to avoid duplicate calculator reads.
- Corrected legacy Aura2 offsets, legacy range-fade portrait migration, partial 5.57 snapshot detection, and Priority Frames profile payload handling.
- Removed per-hover DB/global reads from rounded and standard mouseover highlights and kept disabled paths lean.
- Improved power-color preview parity, binding and specialization status refreshes, Priority Edit Mode cancel/reset behavior, and Menu search routing.
- Added Assistant navigation, safe setting control, pinning guidance, troubleshooting, and performance help for Priority Frames.
- Expanded Lua 5.1 runtime, secure-header, lifecycle, migration, binding, Menu, Assistant, Range Fade, prediction, and duplicate-frame regression coverage.
- Removed obsolete development mockups and audit artifacts from the addon source tree.

## 6.0-Beta19 - 2026-07-16

### Highlights

- Added separate Health and Power gradient colors, strengths, and directions, plus configurable cast-target name colors.
- Rebuilt Spell Indicators with a clearer editor, expiring icon/frame effects, health-bar highlights, and precise effect layering.
- Added an addon-wide 0-30 layer system and Layer Overview for unit frames, group frames, auras, borders, text, status icons, and class resources.
- Added maximum-duration Aura filters, a full-health absorb stripe, and richer live previews for Auras, absorbs, detached power, Color Painter, and automatic group scaling.
- Tightened Group Frame, boss-castbar, prediction, aggro, role, and load-condition lifecycles to prevent stale or duplicate runtime work.
- Expanded the Assistant with direct Color Painter handoff, safer exact-setting changes, better failure recovery, and offline addon-compatibility guidance.
- Added spell-specific channel tick markers and the new MSUF Lucent bar texture.
- Kept Group Frame foreground indicators above full-frame Aura effects and made expiring effects PTR-safe.
- Fixed Blizzard castbar ownership, first-load Dashboard state transitions, group-frame login anchors, and scaled-menu screen-edge snapping.

### Changes

- Added scoped gradient controls with independent Health and Power settings and live preview updates.
- Added configurable cast-target name colors across live castbars and previews.
- Replaced fixed channel lines with spell-specific tick markers and a safe fallback for unsupported channels.
- Added the bundled MSUF Lucent status-bar texture across the addon and Assistant media resolver.
- Added native maximum-duration filtering for unit and group-frame Debuffs.
- Reorganized Spell Indicators into outcome-focused spell, placement, health-bar highlight, and appearance cards.
- Added configurable expiring thresholds for Spell Indicator icon glows and frame effects while keeping protected Aura duration decisions C-side.
- Anchored Spell Indicator frame effects to the live health fill and added independent effect layers, priorities, and safer automatic ordering with dispel effects.
- Kept expiring Spell Indicator effects on the protected-duration-safe PTR path without runtime duration reads.
- Raised Group Frame text, status icons, targeted spells, Aura icons, and corner indicators above full-frame effects in live frames and previews.
- Added an on-demand Layer Overview with editable 0-30 layers across frame text, status icons, auras, borders, bar outlines, group indicators, and class resources.
- Normalized imported and existing numeric layer settings without adding idle events or timers.
- Added a full-health absorb stripe with protected-value-safe rendering and matching absorb-anchor previews.
- Improved Aura preview sizing, pinning, lane navigation, spell selection, and effect parity.
- Added interactive previews for automatic Group Frame scaling breakpoints, absorb directions, detached power width, and layered indicators.
- Consolidated Group Frame lifecycle routes and refreshed role-filtered aggro visuals only on the required cold paths.
- Rebuilt load-condition visibility after world and zone transitions.
- Repaired group-frame anchors after login/world entry and aligned role-icon defaults and preview behavior.
- Hardened boss castbars around death, disconnect, targetability, and encounter transitions while keeping high-frequency health routing active-only.
- Refined heal/absorb prediction plans, secret-value handling, and full-health/overflow edge rendering.
- Limited Blizzard castbar suppression to the native player frame so the pet castbar keeps its own lifecycle.
- Kept first-load state synchronized after SavedVariables repair and highlighted unfinished Guided Setup without reopening onboarding.
- Corrected screen-edge snapping when the Menu is scaled below 100 percent.
- Let Assistant color changes open the real Color Painter for the exact resolved setting and preserve normal history/cancel behavior.
- Added safer scoped bar-outline color commands, read-only handling for subjective Aura requests, and clearer apply/flush failure recovery.
- Added bundled guidance for addon compatibility, overlap, and dependency questions without changing MSUF settings.
- Expanded generated Assistant catalogs, settings-inventory checks, release gates, Lua 5.1 runtime mocks, and regression coverage across Auras, castbars, layers, menus, predictions, profiles, and group frames.

## 6.0-Beta18 - 2026-07-15

### Highlights

- Rebuilt castbar state, timing, and Blizzard-frame ownership for smoother updates, lower runtime work, and safer player/pet transitions.
- Moved class-resource timing to native duration smoothing and tightened active-only runtime paths.
- Improved legacy profile compatibility, including power anchors, status symbols, aura geometry, and import migration.
- Refined typography, Color Painter scrolling, gameplay camera tracking, and prerelease version detection.

### Changes

- Consolidated player, target, focus, channel, and empower casts around one canonical cast identity and stable duration state.
- Fixed Blizzard pet castbar suppression during world entry while preserving its native pet lifecycle.
- Removed duplicate focus-cast event ownership and detached focus interrupt tracking completely while disabled.
- Reduced redundant castbar timer binding, completion scheduling, visual refreshes, and cold-layout work.
- Added native duration smoothing for class resources without adding idle polling.
- Hardened legacy profile imports and preserved established power-bar anchors and status-symbol styles.
- Aligned aura filtering, lane geometry, preview behavior, and live positioning.
- Added semantic typography roles for more consistent text across frames, menus, Edit Mode, and popup tools.
- Fixed mouse-wheel scrolling through Color Painter overlays and kept combat crosshair zoom synchronized with camera changes.
- Corrected prerelease version comparisons across beta and stable version formats.
- Expanded Lua 5.1 regression coverage for castbars, class resources, profiles, menus, unit frames, and runtime hot paths.

## 6.0-Beta17 - 2026-07-15

### Highlights

- Reworked the Color menu into an interactive Color Painter with contextual targets, live Unit/Group previews, a color wheel, and recent/saved palettes.
- Streamlined guided setup so its recommendations, navigation, and Edit Mode steps stay focused on the active configuration path.
- Modernized Aura configuration for PTR 5 with safer native handling and more precise filtering choices.
- Made Assistant follow-ups more reliable: actions now remain bound to the exact frame component you just changed.

### Changes

- Rebuilt the Color menu workflow with interactive previews for unit and group frames, direct color-context switching, and streamlined color editing.
- Added live color previews for the refreshed Color Painter controls.
- Refined the guided tour lifecycle, suggested next steps, navigation, and Edit Mode interaction flow.
- Limited NPC class colors to friendly NPCs for clearer hostile-target presentation.
- Updated native Aura handling for PTR 5, keeping configured anchors stable without accessing protected AuraButtons.
- Removed legacy shared AuraButton layout work that conflicts with PTR 5 native ownership restrictions.
- Added Important filters for Buffs and Debuffs.
- Added separate group-dispellable and any-dispel-type filters for unit and group auras.
- Added the matching Assistant commands, help text, control-catalog entries, and regression coverage for Aura filters.
- Added group-aware dispel detection for borders and overlays, including Assistant routing and menu labels.
- Added a direct in-window menu-scale slider with mouse-wheel support and immediate application.
- Refreshed the modern factory profile: cleaner player stacking, compact power text, adjusted elite markers, and updated name presentation.
- Fixed shortened-name limits beside level anchors, including safe handling while name widths are unavailable.
- Improved Assistant routing for streamlined Group Frame pages and canonical guided-page references.
- Hardened Assistant follow-ups for portraits, icons, text, colors, borders, sizing, and movement so they keep the intended component instead of falling back to the whole frame.
- Expanded Assistant regression coverage for Group Frame contracts, retained-object follow-ups, exact text-color choices, and Aura filtering.

## 6.0-Beta16 - 2026-07-14

### Highlights

- Streamlined Unit, Group, Cast Bar, and Class Resource menus with cleaner layouts, less redundant text, and fewer clipping issues.
- Reworked Group Frame navigation: Text, Resource Bar, and Range Fade now live in Layout; Dispel Overlay and Debuff Stripe share a focused Dispel Overlay page.
- Unified Unit, Group, and Class Resource previews and added live font previews in dropdowns.
- Expanded the Assistant with safer exact menu actions, broader control coverage, faster search, and lower cold-start cost.
- Improved guided setup and Edit Mode placement, and stabilized aura positioning after zone transitions.

### Changes

- Added shared group Buff Aura Style support for spell indicators plus configurable bar gradients, textures, transparency, and minimap-icon positioning.
- Fixed bar gradients, castbar channel-tick visibility, and aura repositioning after entering a new zone.
- Fixed guided setup selecting disabled controls and improved skip, highlight, and placement behavior.
- Hardened Assistant value safety, direct Search navigation, ambiguous commands, undo/action routing, and generated schema coverage.
- Added reproducible serialized release gates, self-contained Assistant settings-catalog checks, and broader Menu2/preview regression coverage.

## 6.0-Beta15 - 2026-07-14

### Highlights

- Added a guided Beta 15 upgrade highlights flow and refined first-load onboarding.
- Added configurable castbar name/target text.
- Added group-frame role icons and mouse-drag positioning for spell icons directly in the preview.

### Changes

- Refined first-load routing and guided setup behavior.
- Added configurable castbar target text.
- Added NPC class colors and name-relative status anchors for unit frames.
- Stabilized spell-indicator geometry and aura filtering.
- Hardened Menu2 scrolling for secret values and refreshed layout behavior.
- Expanded regression smoke coverage for the updated runtime paths.
- Gated castbar lifecycle and hotpath events to active features.
- Reseeded visible prediction bars after world entry and cold-start recovery.
- Added group-frame role icons and live spell-indicator preview placement.
- Detached event routes for disabled features to reduce idle work.
- Unified Menu2 and Edit Mode layout tokens.
- Updated prediction and locale-aware default baselines.
- Added the Beta 15 upgrade highlights flow and onboarding integration.
- Added lifecycle and group-frame regression coverage for the Beta 15 changes.

## 6.0-Beta14 - 2026-07-13

### Changes

- Coalesced and interned core runtime update paths to reduce duplicate work.
- Added compact/abbreviated HP values and full-value HP formatting support where relevant.
- Stabilized group layout behavior with adaptive roster scaling and improved group runtime refresh ordering.
- Added configurable aura lane sorting, filtering, and improved aura growth/local budget handling.
- Improved class text and group text settings to keep health formatting and preview states in sync.
- Expanded assistant setting routes, guided actions, and conversational workflow behavior.
- Improved assistant diagnostics and control routing to match current menu pages and workflows.
- Refreshed release/tooling inventories and updated runtime release metadata handling.
- Wired HP abbreviation into group text runtime specs and kept runtime specs aligned with feature changes.
- Interned group lifecycle work plans and tightened status updates for gone-state and lifecycle transitions.
- Scaled castbar lifecycle and hotpath handling to active casts only for lower per-frame overhead.
- Compiled ClassPower mode runtime state and improved aurawork layout stability in active runtime paths.
- Optimized frequent color pathups with font/color fast paths.
- Reduced redundant visibility, metadata, and power-cached update work in hot paths.
- Streamlined prediction geometry caching and dependent-unit routing.
- Fixed player profile refresh to correctly apply alpha state.
- Refreshed menu theme/history feedback and exact setting-control resolution flow.
- Restored event-driven profile lifecycle behavior for target-sound handling.
- Updated Menu2 runtime and onboarding UX: first-load plus guided-tour states and pages.
- Expanded and cleaned Menu2 page/preview/runtime navigation for onboarding and grouped workflows.
- Updated smoke tests (including hotpath/coldpath coverage) and hardened release helper scripts.
- Extended Menu2/runtime coverage for new UI/locale paths and connected frame, aura, castbar, chat, EventBus, edit-mode, and range-fade behavior.
- Fixed Auras3 positioning after zone transitions so Auras3 layout remains correct after entering a new zone.

## 6.0-Beta13 - 2026-07-12

### Changes

- Stabilized Class Power textures, detached power shapes, and targeted unit-frame refreshes.
- Improved class portrait fallbacks for transient and new Blizzard class tokens.
- Smoothed Menu2 visuals, scrolling, menu fonts, and Assistant startup behavior.
- Expanded Assistant parsing, setting navigation, and exact control routing.

## 6.0-Beta12 - 2026-07-11

### Changes

- Moved the Assistant back into an optional load-on-demand companion addon to reduce normal MSUF startup and idle overhead.
- Expanded Menu2 and Assistant control coverage, exact setting navigation, search routing, and undo handling.
- Stabilized Edit Mode plus unit, group, aura, spell-effect, and Class Power preview refreshes and layering.
- Added per-resource slot colors and full-resource colors for segmented Class Power displays.
- Reduced duplicate aura work and allocations in large group-frame previews.
- Hardened the two-addon release package and its static validation.

## 6.0-Beta11 - 2026-07-11

### Highlights
- **One self-contained addon:** The Assistant runtime and every locale are again shipped from the main MSUF addon. Installation and release packages no longer depend on separate companion folders.
- **Auras, indicators, and previews:** Aura styling now reaches Custom 1-3 containers, previews follow configured growth directions, and spell indicators can use animated icon glow as well as full-frame visual effects.
- **More reliable group frames:** Group health, prediction, status, connection, roster, and combat state refreshes now share a consistent lifecycle, including AI-controlled party members.

### Packaging And Locales
- Folded the former Load-on-Demand Assistant and non-English locale companion addons back into the primary MSUF TOC. Inactive locale files still return immediately, so only the active language dictionary remains resident.
- Simplified release, CurseForge, and Perfy package staging to ship and validate one addon folder and TOC.
- Updated static validation for the unified package layout and removed obsolete companion-addon package metadata.

### Aura Designer, Spell Indicators, And Menu2
- Added a container selector to Aura Styling for Buffs, Debuffs, and Custom 1-3 containers. Custom-container styling is stored per unit-frame scope and now has a dedicated preview configuration.
- Improved Aura and Group Aura previews: configured growth direction, spacing, rows/columns, duration bars, borders, timers, and custom-container spell icons are represented more faithfully.
- Added animated glow for icon spell indicators, strengthened full-frame effect cleanup, and avoid duplicate geometry/visual passes while aura slots refresh.
- Refined group aura controls, compact group-style navigation, control catalog metadata, menus, navigation, widgets, themes, and preview lifecycle behavior.

### Assistant
- Made result follow-ups fail closed: a pronoun or ordinal from a search result cannot mutate a setting until the result is explicitly selected or explained.
- Improved guided setup, pending-result selection, no-change action handling, undo/history behavior, diagnostics, parser coverage, aura blacklist/filter actions, and setting-graph routing.
- Expanded Assistant knowledge and control registrations for the updated aura, group-frame, text, and visual settings.

### Unit, Group, Castbar, And Resource Runtime
- Added detailed-health handling for AI-controlled group members and shared that authoritative health state with prediction, status, and gone/offline visual updates.
- Tightened prediction calculator reuse to a single core dispatch, added group lifecycle refresh events, and split health/connection fast paths from full prediction refreshes.
- Improved group runtime combat-state publication, post-roster frame-state refreshes, range fading, frame visuals, previews, text formatting/runtime, portrait/power/status elements, and core refresh coordination.
- Refined focus interrupt/kick presentation and Class Power controller/mode behavior; updated fonts and Edit Mode movers to keep live frames and previews aligned.

### What To Test First
- Start MSUF with a non-English client and open Menu2 and the Assistant; confirm both work directly from the single installed addon folder.
- Configure Custom 1-3 aura styling, directional aura growth, spell-indicator icon glow, and full-frame effects in unit and group previews.
- Test AI party members, roster changes, reconnects, combat transitions, range fading, health/prediction bars, and group status overlays.
- In the Assistant, search for a setting, then try a pronoun/ordinal follow-up before and after selecting a result; only an explicit selection may change a setting.

### Earlier Beta 11 Changes

### Optional Assistant Runtime
- Moved the local MSUF Assistant into its own load-on-demand companion addon. The parser, setting graph, knowledge data, and indexes stay unloaded until the Assistant dashboard is opened from Menu2.
- Added a lightweight Menu2 bridge, so normal menu search remains available while the Assistant has zero idle CPU and memory cost outside an active Assistant session. Opening the dashboard now loads and shows the Assistant directly, without a separate start button.
- Improved Assistant request routing, undo/redo, queued work, context handling, diagnostics, and the settings registry; added German/English presentation handling for Assistant dialogs.

### Menu, Search, And Previews
- Reworked Menu2 control registration around a shared control catalog and streamlined page/runtime loading.
- Improved pinned and embedded preview ownership so refreshes survive transient visibility changes while navigating or rebuilding menu pages.
- Refined group and unit preview rendering, draggable text/handle behavior, control enablement, search descriptions, and dashboard navigation.

### Unit, Group, And Class Resources
- Expanded group-frame configuration and runtime refresh handling for layout, visual layers, borders, text placement, status state, and range fading.
- Improved Class Power controller and mode handling, including Balance Druid resource behavior and more faithful menu previews.
- Updated unit-frame formatting, layers, rounded-frame effects, fonts, textures, and color application paths to keep live frames and previews in sync.

### Aura Filtering
- Added an optional **Hide permanent auras** filter for unit-frame, custom-container, group-frame, and spell-indicator aura candidates.
- Kept blacklist state and its menu/Assistant controls synchronized across the relevant unit and group aura scopes.

### Packaging And Validation
- Added the Assistant companion addon to release and Perfy staging, with matching interface/version contract checks.
- Hardened package cleanup and verification to exclude local workflow, graph, cache, and compiled-artifact directories.

### What To Test First
- Open Menu2 normally, use regular search, then start the Assistant and verify its dashboard, request handling, undo/redo, and combat-disabled state.
- Navigate quickly between pages and pinned previews; confirm unit and group preview refreshes and drag handles remain responsive.
- Test group layouts, status/text/border settings, range fading, and Class Power previews across relevant specs.
- Toggle **Hide permanent auras** for unit, custom, and group aura lanes and confirm permanent effects are excluded while timed effects remain.

## 6.0-Beta10 - 2026-07-10

### Unit Frame Auras - Blacklists And Whitelists
- Buff and Debuff blacklists are frame-specific: add exact SpellIDs manually or from a preset, review the prepared entries, and click an entry to remove it.
- Custom Aura containers use their own exact SpellID whitelist, so only the spells you add enter that custom container.
- Blacklists and Custom-Aura whitelists stay local to the selected Unit Frame even when its normal Blizzard filter tokens inherit the Shared configuration.
- Aura setting changes now recompile the affected Unit Frame and refresh its preview immediately; configured aura-lane offsets are also preserved in the preview.

### Group Frame Auras - Blacklists And Whitelists
- Party, Raid, and Mythic Raid aura lanes now use focused Layout, Filters, and Blacklist workspaces.
- Group Buff and Debuff lanes support category blacklists plus exact SpellID blacklists; add individual spells or complete preset groups, see the active list with icons, and click an entry to remove it.
- Native Blizzard filter tokens remain available per group lane. Tracked helpful auras use exact SpellID include filters where Blizzard supports them.
- Private-aura controls were removed from the group-aura UI and Assistant because they are no longer part of the supported group-frame configuration.

### Power Bars And Class Resources
- Player Power, Class Resources, and Alternative Mana gain independently configurable native smooth fill using Blizzard StatusBar interpolation.
- Player Power uses frequent power events for responsive updates, while restricted values remain in Blizzard's native StatusBar path.
- Detached Player Power can use Bar, Round, Crystal, or Orb shapes with configurable borders; texture, background, gradient, and tint updates preserve the selected shape.
- Class Resource previews now match live cooldown-based width modes.

### Runtime, Castbars, And Previews
- Target and Focus castbars clear stale casts before the replacement update is queued, preventing the old unit's cast from remaining visible during a swap.
- Target-of-target and focus-target identity work is coalesced after target-change event bursts.
- Player portraits now force a native refresh when entering or leaving a vehicle, even though the player GUID itself does not change.
- Pinned menu previews use a simpler canvas host, and group/unit aura controls retain their scroll position during workspace rebuilds.

### What To Test First
- Unit-frame Buff and Debuff blacklists: manual SpellIDs, preset additions, removals, Shared-filter inheritance, and preview updates.
- Custom Unit Aura whitelist containers with exact SpellIDs and native filter toggles.
- Party, Raid, and Mythic Raid Buff/Debuff blacklists: category switches, exact SpellIDs, presets, and the active entry list.
- Detached Player Power shapes, borders, colors, smooth fill, and texture changes; Class Resource and Alternative Mana smooth fill.
- Rapid target/focus changes, target-of-target/focus-target updates, and pinned menu previews.

## 6.0-Beta9 - 2026-07-09

### Runtime Fixes
- Fixed target portrait refreshes so portrait textures and model state recover more reliably after target, configuration, and preview changes.
- Fixed self-heal prediction calculation paths so player-driven incoming-heal prediction no longer double-counts or drops the local contribution in test scenarios.
- Fixed absorb prediction refresh behavior for menu test mode and forced prediction updates, including absorb, heal-absorb, over-absorb, and prediction visibility state.

### Auras3 And Load Order
- Embedded the Auras3 runtime directly into UFCore element loading so aura hooks initialize with the unit-frame backend instead of relying on a separate TOC runtime include.
- Tightened Auras3 edit-mode and performance-trace guards around UFCore frame resolution.

### Menu2 And Previews
- Fixed unit preview refresh paths for portrait, absorb, and heal-prediction states after option changes.
- Moved group-frame color controls into the advanced colors page and cleaned up the group bars page so group color settings are easier to find.
- Improved Assistant and menu routing for preview, group layout, group indicators, and color-related requests.

### Release Workflow
- Fixed annotated tag parsing for `publish-target: curseforge` so CurseForge-only beta releases do not accidentally publish to other destinations.

### What To Test First
- Target portrait changes after target swaps, `/reload`, preview toggles, and portrait option changes.
- Absorb, heal-absorb, over-absorb, and incoming-heal previews from the menu test controls.
- Group-frame color settings under Advanced Colors and the removed duplicate controls from Group Bars.
- Auras3 buff and debuff lanes after login and after switching edit/preview modes.

## 6.0-Beta8 - 2026-07-09

### Group Auras And Spell Indicators
- Expanded group-frame tracked aura support so spell-indicator selections can drive tracked buff lanes more reliably.
- Added multi-ID and alias-aware custom aura tracking for spell indicators, including linked aura IDs and custom spell lists.
- Added custom corner indicator aura tracking backed by exact SpellID lists and native AuraContainer filters.
- Added frame-strata support for group aura lanes and spell indicators so tracked buffs, custom indicators, and previews layer more predictably.
- Improved spell-indicator cooldown text sizing and preview rendering for icon, square, bar, and number placements.

### Class Power And Aura Tracking
- Reworked ClassPower aura tracking for WoW 12.1 so aura-driven resources update from incremental `UNIT_AURA` data and full aura scans when needed.
- Fixed Balance Druid Eclipse, Celestial Alignment, and Incarnation tracking for color and Astral Power prediction.
- Improved aura-driven ClassPower modes such as Maelstrom Weapon, Tip of the Spear, Icicles, Demon Hunter soul-fragment states, and Ebon Might.
- Added a short cast-led correction window for Tip of the Spear stacks while Blizzard aura state catches up.

### Health, Absorbs, And Frame State
- Fixed absorb and over-absorb layering by syncing prediction bars to safe frame strata and ignoring secret-backed strata values.
- Hardened health, gradient, NPC-type, class-color, and power-color paths against invalid or secret unit tokens.
- Improved dead, offline, and missing-unit health state handling so colors and bars recover cleanly after identity changes.
- Improved CooldownViewer anchoring checks so unavailable or legacy cooldown frames do not force bad late-anchor behavior.

### Group Frames, Range Fade, And Previews
- Fixed group range fade and offline alpha updates with an event-driven range driver for active visible party and raid units.
- Updated range/offline registration after group-frame identity changes, hide/show transitions, and combat-deferred settle passes.
- Fixed group preview text dragging so name, health text, and power text handles update cleanly while moving.
- Improved group page previews so live group frames are preserved when they already cover the selected party or raid scope.
- Removed targeted-spell cooldown text from live, preview, and test paths.

### Menu2 And Assistant
- Updated Group Indicators and Group Auras controls for custom aura tracking, strata/layer handling, and tracked-buff previews.
- Improved Assistant routing for group aura lanes, spell indicators, text dragging, frame ordering, and health/status settings.
- Tightened group status registry coverage and menu search wiring for the updated indicator and aura paths.

### What To Test First
- Party and raid tracked buffs from spell-indicator selections, especially custom multi-ID entries and linked aura IDs.
- Custom corner indicators with exact SpellID lists and helpful/harmful filter choices.
- Range fade and offline alpha after roster changes, party-to-raid conversion, hide/show, combat, and `/reload`.
- Absorb, heal-absorb, and over-absorb bars with normal, reverse, clamp, and follow modes.
- Balance Druid Eclipse colors and aura-driven ClassPower resources on specs that use aura stacks or timers.
- Group preview dragging for name, health text, power text, aura, and spell-indicator handles.

## 6.0-Beta7 - 2026-07-09

### UFCore Rewrite
- Moved the unit-frame backend behind the embedded `MSUF_UFCore` loader and removed the old broad dispatch module from the main runtime path.
- Reworked unit-frame, group-frame, health, power, text, border, status, load-condition, and factory runtime code around direct Core-owned frame APIs.
- Updated the TOC and XML load order so UFCore owns unit-frame elements, factory setup, and group-frame runtime loading.
- Preserved compatibility bridges for existing feature modules while routing live frame lookup through `MSUF.UF` and `MSUF.GF`.

### Performance And Runtime
- Routed hot unit events through direct frame handlers instead of the old broad dispatch path.
- Reduced normal menu and Assistant apply work by targeting UFCore scopes and dirty masks instead of forcing broad full-frame updates.
- Added opt-in Auras3 performance tracing with `/msufa3trace` tooling for focused aura profiling.
- Added diagnostics and rewrite notes for UFCore connection audits, click-spike tracing, and coldpath/hotpath migration checks.
- Kept click and secure-frame diagnostics out of the default hotpath unless explicitly invoked.

### Auras
- Core feature restored: the Aura Designer is usable again, including healer-focused aura and spell-indicator setup.
- Reconnected Auras3 to UFCore frame resolution and scoped apply paths for unit, target, focus, boss, pet, and group lanes.
- Added separate tooltip controls for buff and debuff lanes.
- Improved target/focus aura refresh behavior and native aura-container rebuild handling.
- Added tracked group-buff lane support backed by spell-indicator data.
- Added Auras3 spell-indicator runtime support for 12.1 CustomAuraContainer aura slots.
- Improved aura include/exclude spell-ID filtering, candidate signatures, and native filter handling.

### Group Frames And Spell Indicators
- Restored spell-indicator data load order for group frames inside the UFCore group embed.
- Added tracked-buff compilation from selected spell-indicator specs and enabled spell-indicator-driven tracked aura lanes.
- Improved group aura defaults, lane configuration, tooltip behavior, and external defensive filtering.
- Updated group indicator Assistant actions, page wiring, and search routing for the new tracked aura/spell-indicator paths.
- Improved group preview rendering for aura lanes, spell-indicator placements, and handle interactions.

### Menu2, Assistant, And Search
- Updated Menu2 apply service, bindings, pages, and Assistant registries to use scoped UFCore apply routes.
- Improved Assistant aura parsing, aura group-lane routing, and dashboard/status selector coverage.
- Added menu controls for frame-border strata and exposed the matching Global Bars control.
- Updated Menu2 aura, group aura, group indicator, and global bar pages for the new Aura3 and group tracked-buff options.
- Improved Menu2 search keywords, FAQ routing, and support text for the new aura and spell-indicator workflows.
- Added and localized new user-facing labels for the spell-indicator and tooltip reset flows.

### Castbars, Class Power, And Integrations
- Connected castbars, boss castbars, player castbar runtime, class power, and gameplay hooks to UFCore-first frame lookup.
- Updated previews and edit-mode interactions for castbars, class power, auras, group frames, and unit frames.
- Kept castbar and class-power live event paths external and direct while refreshing visuals through UFCore callbacks.
- Updated third-party anchor integration and runtime color/font/texture helpers for the UFCore rewrite.

### Visuals And Previews
- Updated Edit Mode movers, popups, HUD, and layout handling for UFCore-backed frames.
- Updated unit and group previews to resolve live frames through UFCore and render updated aura, castbar, class-power, text, and group layers.
- Replaced frame-border level-offset behavior with frame-border strata selection for more predictable overlay layering.
- Improved rounded-frame, border, highlight, alpha, portrait, and status element integration with scoped UFCore refreshes.

### What To Test First
- Rapid target and focus swaps with buffs, debuffs, tracked buffs, tooltips, and cooldown text enabled.
- Party, raid, and mythic raid group auras, especially spell-indicator tracked buffs and external defensive filters.
- Group indicator setup, Assistant commands for spell indicators, and Menu2 search routing for aura/group-aura settings.
- Frame-border strata on unit and group frames across normal UI, previews, and Edit Mode.
- Castbar, class power, rounded-frame, and third-party-anchor behavior after profile swaps and `/reload`.
- `/msufa3trace`, `/msufclickcore`, and UFCore diagnostics only when explicitly testing performance.

## 6.0-Beta6 - 2026-07-06

### Bug Fixes
- Fixed auras not refreshing on target and focus swaps, which could leave the previous unit's buffs and debuffs showing on the new unit.
- Restored the proven forced aura refresh on every target/focus identity change so the native aura container always reparses for the new unit instead of skipping the rebuild when the applied config looked unchanged.

### Performance Highlights
- Added a direct frame event path for RegisterUnitEvent-owned frames so hot unit events run their prebuilt handler immediately instead of going through the broad event router, removing the redundant re-derivation of which frame an event belonged to.
- Added an Ellesmere-style value hot path that bakes the exact health and power work into one closure per frame and event, so value ticks skip the generic runner layer.
- Added a percent-only health path for single frames (target, focus, boss, pet) that uses one UnitHealthPercent call and skips UnitHealth, UnitHealthMax, and store bookkeeping, so a boss target taking sustained damage costs far less per health tick.
- Added direct group-frame health and power dispatch for frequent value updates.

### Runtime Optimizations
- Single-frame health color is now re-resolved only on identity, flag, and faction changes and deduplicated on plain health ticks, so target swaps stay correct without per-tick color work.
- Removed a legacy value-handler baker that a profiling session proved never produced a real health or power handler in practice; value events still run correctly through the unified path.
- Added distinct profiling labels for the direct event path so `/msufprof` shows whether the lean dispatch actually ran.

### What To Test First
- Rapid target and focus swapping, including quick swaps with multiple visible buff and debuff lanes, to confirm auras always update for the new unit.
- Target-of-target and focus-target aura and health behavior.
- Boss, target, focus, and pet health under sustained damage, and health bar color on target swaps between players, NPCs, and different reactions.
- Frequent group health and power changes in party and raid layouts.
- `/msufprof` fast-path, lean-event, and identity diagnostic output.

## 6.0-Beta5 - 2026-07-05

### Performance Highlights
- Added lean Target, Focus, and target-of-target identity refreshes that use prebaked element update lists instead of the full runtime wrapper path.
- Added lean per-unit event dispatch for hot unit events so filtered unit trackers can call compiled frame handlers directly.
- Added direct group-frame health dispatch to reduce overhead on frequent health updates.
- Retired inactive group-frame runtime work when party, raid, or mythic raid frames are disabled or not active for the current roster state.

### Runtime Optimizations
- Reduced target/focus swap cost by skipping redundant visibility rebuilds and avoiding unnecessary player-only or NPC-only status API checks.
- Reduced group-frame background event work by unregistering name, roster, and Blizzard fallback listeners when group runtime is inactive.
- Tightened targeted-spell refreshes so party-only state is not recalculated for unrelated group-frame updates.
- Added profiling diagnostics for identity refreshes and fast-path dispatch verification.

### What To Test First
- Rapid target and focus swapping, including target-of-target and focus-target frames.
- Frequent group health changes in party and raid layouts.
- Enabling, disabling, and switching Party/Raid/Mythic Raid frames, including solo and inactive roster states.
- `/msufprof` fast-path, detail, and identity diagnostic output.

## 6.0-Beta4 - 2026-07-05

### Highlights
- Refreshed the Menu2 visual shell with stronger contrast, updated panel textures, clearer navigation states, and improved window controls.
- Added MSUF menu font selection.
- Added per-slot percent-symbol controls for unit-frame, group-frame, and Class Resource text.
- Improved unit and group previews so visible layers, pinned previews, zoom, and snap behavior are more reliable.
- Improved fresh-install and profile-reset handling so the bundled factory profile is applied more consistently.

### Menu And Preview
- Updated Menu2 panel, rail, popup, status, and navigation textures.
- Improved Menu2 window snapping, minimize/restore handling, close cleanup, and combat-entry cleanup.
- Improved pinned preview stability when switching pages or closing the menu.
- Improved unit preview fitting for text, status icons, portrait, power, castbar, auras, and class-resource layers.
- Improved group preview layer controls, hover hints, disabled-layer visuals, and restore placement.
- Reset preview zoom and pan when non-guide layers are toggled so changed layers stay visible.
- Reduced menu and Assistant warmup work during normal menu use.

### Unit Frames And Text
- Added per-slot percent-symbol visibility for health and power text.
- Added menu and Assistant support for the new percent-symbol text controls.
- Improved NPC type coloring for health bars, name text, and inline target-of-target names.
- Updated NPC type colors when unit classification changes.
- Improved safe handling for protected/secret unit values in color and text logic.
- Reduced redundant unit-frame identity, power text, and aura identity refresh work.

### Group Frames And Edit Mode
- Improved Party Targeted Spell Indicator performance.
- Improved group-frame preview and Edit Mode placement for large party, raid, and mythic raid layouts.
- Kept group-frame preview anchors clamped to screen bounds without forcing large layouts into bad positions.
- Fixed mover and popup geometry issues in Edit Mode.
- Stopped motion previews and menu preview interactions more cleanly when combat starts.

### Assistant And Recovery
- Added a frame recovery workflow for restoring hidden or misplaced frames.
- Improved Assistant handling for percent-symbol visibility requests.
- Improved Assistant setting search, exact aliases, follow-up parsing, and dashboard/changelog answers.
- Improved Assistant-facing labels and setting registry coverage for text and group-frame options.

### Profiles And Defaults
- Improved fresh-install detection when early startup modules already created small bootstrap database buckets.
- Preserved exported factory-profile values while filling only missing structural defaults.
- Initialized the active profile before Menu2, gameplay settings, and previews read `MSUF_DB`.
- Refreshed preview runtime specs after profile swaps or resets so previews do not use stale profile data.

### What To Test First
- Menu2 window controls, snapping, minimize/restore, and close behavior.
- Menu font selection and the refreshed Menu2 styling.
- Unit-frame, group-frame, and Class Resource percent-symbol toggles.
- NPC type colors on target, focus, boss, and target-of-target text.
- Group-frame preview placement with large party, raid, and mythic raid layouts.
- Frame recovery workflow from the Assistant.
- Fresh install, profile reset, and profile swap behavior.

## 6.0-Beta3 - 2026-07-03

### Highlights
- Added selectable status icon packs for unit and group frames.
- Added per-indicator custom icon overrides and live icon previews.
- Added the first Assistant context-engine pass for smarter follow-up commands.
- Restored Wago-compatible profile exports with embedded full MSUF6 data.
- Added an MSUF button to the Blizzard Escape/Game Menu.

### Status Icons And Indicators
- Added bundled icon styles: Classic, Midnight, UX Pro, Glossy Orbs, Dark Emboss, Glass Panels, Neon Outline, Ring Symbols, Dots, Shapes, Diamonds, and Squares.
- Added external icon-pack support through public registration, addon metadata, and SharedMedia.
- Added style/custom-icon support for role, leader, assist, raid marker, ready check, summon, resurrection, PvP, phase, combat/resting, and elite indicators.
- Added Midnight-style switching and icon-pack filtering by supported indicator type.
- Added icon preview strips and custom icon asset dropdowns.
- Updated live unit-frame and group-frame status rendering to use the new icon resolver.

### Menu And Preview Improvements
- Added a Game Menu MSUF entry with addon icon.
- Added the `showGameMenuButton` default.
- Added smoother Menu2 scrolling for pages and dropdowns.
- Replaced the preview gear glyph with a drawn settings icon.
- Added Menu2 auto-height helpers.
- Added `/msufmenucheck` for read-only menu consistency checks.
- Unified live and preview layer constants for unit-frame and group-frame text, status, portrait, power, targeted-spell, and preview-overlay stacking.
- Added on-demand live-vs-preview layer diagnostics for unit and group previews without combat-time event, timer, or update overhead.
- Aligned unit and group preview mock text layering with runtime text-layer specs for closer 1:1 visual previews.

### Assistant And Search
- Split large parser phrase tables into `_Data.lua` modules.
- Added generated fallback coverage for scalar DB settings.
- Added `/msufcoverage` reports, stubs, manifest export, smoke tracking, and gate checks.
- Added no-op escalation for relative nudges like "more to the right".
- Added continuation follow-ups for partially repeated subjects like "now move target leader up".
- Added context scoring for recent unit/category/text-area matches.
- De-prioritized generated fallbacks during ambiguous matches.
- Prioritized long exact aliases before broad fast paths.
- Improved generated labels and aliases.
- Improved coverage/audit detection for three-segment scoped keys.
- Improved AutoCoverage labels for acronym boundaries.
- Added small synonym expansion for generated Assistant aliases.
- Added minimum-token exact-alias parsing.
- Added an early priority pass for long exact aliases.

### Profiles And Imports
- Added MSUF3-prefixed compact export support for Wago.
- Added normalized Wago compatibility payloads.
- Embedded full `msuf6` snapshots in exported strings.
- Prefer embedded full MSUF6 data on import when available.
- Normalized aura and group-frame payloads for Wago compatibility.

### Release And Publishing
- Fixed compact prerelease tags like `MSUF_6.0B3` so Wago and CurseForge publish them as beta instead of stable/release.
- Added `MSUF_*` tag support to the release workflow and normalized compact A/B tags to addon versions like `6.0-alpha3` and `6.0-beta3`.
- Updated the release version marker to `6.0-beta3`.

### Class Resources And Power Text
- Added left/center/right slot controls for detached Player Power text.
- Added per-slot value modes, delimiter, size, global offsets, per-slot offsets, and text layer.
- Cleared stale `hpPowerTextOverride` state when detached power text changes.
- Bumped the Class Resources page version.

### Auras, Castbars, And Runtime Fixes
- Added localized minute suffixes for aura duration text.
- Fixed sub-second decimal aura timer display.
- Reduced redundant boss castbar and castbar visual updates.
- Reduced redundant Interrupt Ready visual updates.
- Improved explicit non-interruptible Interrupt Ready colors.
- Added Player health lifecycle events for dead/alive/ghost updates.
- Improved target/focus portrait refresh handling.

### What To Test First
- Status icon packs and Midnight variants.
- Custom icon overrides and live previews.
- External icon packs via SharedMedia and addon metadata.
- Unit-frame and group-frame preview layering compared with the matching live frames.
- Assistant follow-ups, exact option names, `/msufcoverage`, and `/msufcoverage gate`.
- Wago export/import and full MSUF import from the same string.
- Detached Player Power text slots and offsets.
- Aura duration text around sub-second and minute-long timers.
- Castbar updates, Interrupt Ready visuals, portraits, and Player dead/ghost health refresh.

## 6.0-Beta2 - 2026-07-03

### Highlights
- Better previews: quick settings access, context controls, gear buttons, and improved preview handle behavior.
- Better visuals: 2D portrait zoom, resource-bar opacity, live power alpha, and optional over-absorb glow.
- Better stability: castbar border fixes, class-power reload fixes, faster Assistant routing, and less redundant runtime work.

### Menu And Preview Improvements
- Quick settings access from unit, group, and class-resource preview handles.
- New preview-handle context controls and gear buttons.
- Improved moving, nudging, zooming, panning, and fit behavior in previews.
- Fixed preview checkbox/text sync issues.
- Refined group preview controls and native group preview behavior.

### Unit Frames, Bars, And Visuals
- Added 2D portrait zoom.
- Added separate resource-bar foreground/background opacity.
- Added live power-bar alpha support.
- Added optional over-absorb overlay/glow.
- Fixed live HP percent formatting.
- Reduced redundant unit-frame and portrait refresh work.

### Castbars And Class Resources
- Fixed long-standing castbar border/layout inset issues.
- Fixed boss castbar border/layout inset handling.
- Reduced redundant castbar text/time updates.
- Stabilized detached class-power and Player Power anchors.
- Fixed class power placement after `/reload` in combat.

### Assistant And Search
- More Assistant coverage for frame settings, geometry/text, auras, castbars, global bars, colors, transparency, portrait zoom, over-absorb, and group-frame actions.
- Faster Assistant routing and cancellable work.
- Better followups, exact aliases, media resolution, and changelog/dashboard answers.
- Added Assistant coverage documentation.

### Edit Mode, Popups, And Diagnostics
- Fixed Edit Mode popups letting clicks pass through.
- Added debug position diagnostics.
- Added runtime localization fallbacks for new menu/search strings.

### What To Test First
- Preview gear/context shortcuts.
- 2D portrait zoom on all unit frames.
- Health/resource opacity on live frames.
- Absorb and over-absorb display.
- Castbar borders, including boss castbars.
- Class resources and detached Player Power after `/reload`.

## 6.0-Beta1 - 2026-07-01

### Short Version
- 6.0-Beta1 is the real upgrade path from 5.60 to 6.0, not a small follow-up patch.
- It is built for WoW 12.1. If you are still using 5.60, export your profiles before trying this beta.
- All Alpha 1-8 changes are included here, plus the final Beta1 fixes and polish.
- The addon should still feel like MSUF, but a lot underneath it has been replaced so it can work properly on the 12.1 client.

### Major Highlight: Addon Integrations
- MSUF 6.0 can bring supported third-party frames into MSUF Edit Mode without taking ownership of those addons, their frames, or their saved positions.
- Grid2 and Details! can be moved alongside MSUF frames through optional Edit Mode integration.
- EllesmereUI can open and control MSUF frames through its Unlock Mode integration.
- Arc UI, Skiron, Coolinator, Cooldown Manager Centered, Essential Cooldown Viewer, and EllesmereUI Cooldown Manager can provide the global cooldown anchor. MSUF detects the active provider and asks before following it.
- A public registration API lets other addons expose compatible frames to MSUF Edit Mode while retaining their own layout logic.

### What You Will Notice First
- Auras are the biggest change. Buffs and debuffs now use the WoW 12.1 native aura system instead of the old 5.60 aura renderer.
- Group frames should feel more complete and more consistent, especially in parties and raids.
- Class resources and Player power bars have more visual styles, better previews, and more layout control.
- The settings menu is more useful. The new Assistant can find settings, apply many changes, handle followups, run checks, and undo changes it made.
- MSUF Edit Mode now works as a shared layout workspace for supported external addon frames, including Grid2 and Details!, while EllesmereUI can include MSUF in its own Unlock Mode.
- Castbars are now part of the main 6.0 setup instead of feeling like a separate older layer.
- Profile import/export is more forgiving, especially when older strings, missing fonts, missing textures, or alpha profiles are involved.

### New Compared To 5.60
- Auras3 replaces Auras2 for live aura display on WoW 12.1.
- Aura duration bars can now be shown under buff and debuff icons.
- Aura cooldown swipe direction can be normal or reversed.
- Aura lanes can be moved more directly in Edit Mode.
- Buff and debuff lanes have clearer Shared/Custom style controls, cooldown text placement, stack text placement, native filters, and preview support.
- Native dispel detection is wired into the new aura path.
- Party Targeted Spell Indicators can show enemy nameplate casts on the party member being targeted.
- MSUF4 profile strings are now supported, while older MSUF2/MSUF3 strings are still handled as fallback imports.
- Northern Sky Raid Tools nicknames can be used for unit-frame names.
- External anchor support was added, including Skiron cooldown anchors.
- Added optional Grid2 and Details! Edit Mode integration, native EllesmereUI Unlock Mode support, automatic cooldown-provider discovery, and a public API for external frame registration.
- Added native WoW 12.1 Player resource pings for health and supported mana states while preserving the normal portrait radial ping wheel.
- New class-resource and power-bar shapes were added: circle, diamond, hex, round, crystal, and orb-style options.
- Class Resources now has shape presets such as Classic Bar, Clean Dots, Gems, Hex Pips, and Compact.
- The detached Player Power bar can now follow class-resource styling or use its own bar, round, crystal, or orb style.
- An optional extra Player HP bar can be shown near class resources or Player Power, with its own text, size, color, texture, and shape options.
- The in-game changelog can be opened from MSUF after updating.

### Reworked From 5.60
- Unit frames were rebuilt for 6.0: health, power, text, alpha, range fade, status icons, prediction bars, borders, and load conditions now use the new engine.
- Group frames were rebuilt instead of patched on top of the old 5.60 group system. Party, Raid, and Mythic Raid now share the same newer frame logic.
- Castbars existed in 5.60, but 6.0 integrates Player, Target, Focus, Boss, Focus Kick, and Interrupt Ready into the main addon flow with better previews and cleaner ownership.
- Class Resources were expanded with better class/spec previews, shape media, smoother resource presentation, detached power-bar controls, and the optional Player HP bridge.
- Menu2 was already present in 5.60, but 6.0 turns it into a fuller settings shell with navigation, previews, search, Assistant support, and better window handling.
- Edit Mode moved from the old EditMode2 path to the new 6.0 Edit Mode, including aura handles, cast/aura popups, popup scaling, and the new logo intro.
- Gameplay helpers were reorganized and hardened around combat, reloads, target sound, totem preview, and related helper settings.

### Auras In Plain English
- 5.60 displayed auras with MSUF's own older scanner and renderer. 6.0 lets Blizzard's 12.1 aura system do the live tracking and lets MSUF control how those auras look.
- This should make target swaps, focus swaps, group updates, and combat aura updates more reliable on the new client.
- You get more visible controls for each aura lane: size, spacing, growth direction, cooldown text, stack text, duration bars, filters, and tooltip behavior.
- Existing blacklist data is kept, but old Auras2 filtering may not match perfectly because the new system uses Blizzard's native 12.1 filter strings.

### Group Frames
- Party, Raid, and Mythic Raid are now handled by the same 6.0 group-frame system.
- Party Targeted Spell Indicators are the main new gameplay feature here: in dungeon content, a party frame can show when an enemy cast is aimed at that player.
- Group auras now use the new Auras3 path, including native dispel support and better preview behavior.
- Status indicators, spell indicators, range fade, health fade, offline/dead visuals, role filters, threat/aggro visuals, and text handling were cleaned up into one more predictable setup.
- Beta1 also adds more visibility/load conditions, including housing cases, and more control over which roles show aggro borders.

### Class Resources And Power Bars
- Class resources are no longer just the old rectangular class bar style. You can use bar, dot, gem, hex, compact, round, crystal, and orb-like looks depending on the resource or attached power bar.
- The Class Resources page now has better previews for real class/spec cases such as runes, combo points, soul shards, essence, holy power, chi, insanity, maelstrom, stagger, and similar resource styles.
- Shape presets make it faster to switch between classic bars, clean dots, gem-style pips, hex pips, and compact resource displays.
- Detached Player Power can sync with class resources or use its own style, size, texture, outline, text, and placement.
- The optional Player HP bar can sit above or below class resources or Player Power, and can follow the Player Power style if you want a matched resource cluster.
- Power-bar and class-resource previews were improved so changes are easier to judge before leaving the settings menu.

### Profiles And Migration
- 6.0 tries to migrate 5.60 profiles automatically, but this is a major version jump. Export first.
- Old profile strings, missing media, older alpha data, and some external imports should recover better instead of failing the whole import.
- MSUF4 is the new profile string format for 6.0.
- Older MSUF2/MSUF3 profile strings are still attempted through fallback import paths.
- Imported profiles can be applied to the current profile or brought in as a new profile, depending on the workflow.

### From Alpha 1 To Beta1
- Alpha 1 opened the 6.0 branch with the new foundation, previews, castbar work, class-resource work, profile import/export, group-frame work, and the first Auras3 version.
- Alpha 2 moved live aura display to Blizzard's native 12.1 AuraContainer system.
- Alpha 3 improved aura timer colors, Assistant context, geometry followups, castbar controls, class-resource previews, and preview routing.
- Alpha 4 improved Shared aura styling, per-unit aura text overrides, cooldown text anchors, aura previews, and boss preview refresh.
- Alpha 5 added reverse cooldown swipe and fixed important castbar preview/runtime issues.
- Alpha 6 added Party Targeted Spell Indicators, NSRT nicknames, MSUF4 profile strings, class-resource shapes, stronger import handling, and the in-game changelog.
- Alpha 7 added the Edit Mode logo intro and prepared the CurseForge-only alpha release path.
- Alpha 8 added aura dragging, menu performance work, combat performance work, and more Assistant coverage for group and bar settings.
- Beta1 stabilizes all of that for wider 5.60 -> 6.0 testing.

### Beta1 Polish
- Aura duration bars and native dispel sensors are now connected through live frames, previews, defaults, menus, and the Assistant.
- The Assistant understands more aura, group-frame, bar, overlay, load-condition, and followup requests.
- Castbar width mode, castbar text, Interrupt Ready refresh, and class-bar quick setup issues were fixed.
- Group-frame layout, group status refresh, menu keyboard handling, unit-frame prediction updates, and font checks were tightened up.
- Local development files, stale bytecode output, and release packaging were cleaned up for the beta build.

### What To Test First
- Import or copy a 5.60 profile, then check Player, Target, Focus, Boss, Target of Target, Focus Target, Party, Raid, and Mythic Raid.
- Test auras on WoW 12.1: target swaps, focus swaps, party/raid conversion, dispellable debuffs, duration bars, cooldown text, stack text, aura dragging, and filters.
- Test Party Targeted Spell Indicators in 5-player content with enemy nameplates enabled.
- Test Class Resources on several classes/specs, especially shape presets, detached Player Power, the optional Player HP bar, and preview switching.
- Test castbars for normal casts, channels, empower casts, Boss casts, Focus Kick, Interrupt Ready, and Blizzard/MSUF player castbar ownership.
- Test profile strings, missing font/texture fallback, NSRT nicknames, external anchors, Edit Mode, and /reload after combat.


## 6.0-alpha8 - 2026-06-30

### Highlights
- Added draggable Auras3 edit handles so aura lanes can be moved more directly in Edit Mode.
- Improved Menu2 and combat hot-path performance before the Beta cut.
- Expanded Assistant coverage for group-frame and bar controls.
- Prepared the MSUF_6.0A8 package as the last alpha before Beta1.

### Auras, Menu, And Performance
- Improved aura movement, aura edit-mode state, target/focus aura refresh, and range fade related refresh behavior.
- Reduced menu preview rebuild work and tightened several Menu2 window/page refresh paths.
- Improved combat performance across runtime update paths that were too noisy during alpha testing.
- Updated group bar/page controls and related Assistant routing so more group-frame settings can be found and changed naturally.

## 6.0-alpha7 - 2026-06-30

### Highlights
- Added the MSUF Edit Mode Logo Wake intro using the high-resolution MSUF logo asset.
- Added a CurseForge-only release path so Alpha 7 can be published without also uploading to Wago.

### Edit Mode
- Updated the logo intro so the logo fades in smoothly, gets a brief cyan wake glow, then lets the ring trace run once and close.
- Kept the intro animation scoped to the Edit Mode opening sequence; its `OnUpdate` is removed again when the intro stops.

### Release And Notes
- Release name: MSUF_6.0A7.
- Bumped VERSION and addon metadata to 6.0-alpha7.
- This tag is intentionally an alpha build; use `6.0-alpha7` as the publish tag.
- Alpha 7 is intended for CurseForge-only publishing.

### Alpha Testing Notes
- This is an alpha build for the 6.0 branch. Export important profiles before testing.
- Please test opening and leaving Edit Mode repeatedly and verify the logo intro does not continue running after Edit Mode closes.
- Please test opening Edit Mode shortly before/after combat to confirm no combat overhead or lingering animation state.

## 6.0-alpha6 - 2026-06-29

### Highlights
- Added party targeted spell indicators that can show enemy nameplate casts on the targeted party frame, with icon stack, placement, timer text, and time-based text color controls.
- Added optional Northern Sky Raid Tools nickname integration for unit-frame display names.
- Improved profile import/export and migration handling, including the new MSUF4 compact profile format and better fallback decoding for older MSUF2/MSUF3 profile strings.
- Added the bundled in-game changelog prompt so users can open release notes from the dashboard after updating.

### Group Frames And Indicators
- Added party-only targeted spell tracking for enemy casts, including cast/channel pickup, retarget verification, cooldown text, and per-party-frame icon placement.
- Added Targeted Spells controls to Group Indicators with enable mode, icon size/count/layer, anchor/growth, offsets, cooldown text, and timer color thresholds.
- Updated group-frame defaults and configuration so targeted spell settings are carried by the party profile scope.
- Improved group preview rendering for targeted spell/status indicator placement and native preview refreshes.

### Profiles, Imports, And Defaults
- Added MSUF4 profile export strings while keeping import compatibility for MSUF3 and legacy MSUF2 variants.
- Improved compact profile decoding by trying Blizzard decompression, direct CBOR, and LibDeflate-backed fallbacks where available.
- Added profile translation and normalization for older 6.0 alpha profile layouts, including aura geometry, text/name shortening aliases, status indicator fields, and group-frame scope fields.
- Hardened profile runtime apply calls so one apply error is captured instead of breaking the whole profile operation.

### Menu, Assistant, And Integrations
- Added NSRT nickname resolver support with combat-safe refresh behavior and cache updates when NSRT nickname data changes.
- Expanded Assistant parsing and registry coverage for aura style/filter commands, group aura lane geometry, targeted spell controls, global bar settings, and base global options.
- Improved dashboard and nav-rail behavior, including hover scale defaults and typewriter/changelog handling.
- Clarified Global Bars texture inheritance: unit scopes keep Shared textures while group-frame scopes can override textures and gradients.
- Temporarily disabled dispel/purge border controls for 12.1 PTR until native AuraContainer exposes the needed detection path again.

### Fonts, Text, And Visuals
- Improved font path probing and safe font fallback resolution for missing or unavailable fonts.
- Updated text layout/status paths to handle layer frames, status fonts, name shortening, and profile-translated text fields more consistently.
- Refined castbar, class power, aura popup, group preview, and Edit Mode HUD rendering details.
- Updated superellipse media assets used by the rounded frame visuals.

### Release And Notes
- Release name: MSUF_6.0A6.
- Bumped VERSION and addon metadata to 6.0-alpha6.
- Regenerated the in-game dashboard changelog data for Alpha 6.
- Hardened the release workflow and Wago upload step so alpha metadata, alpha tags, and A-style alpha release names cannot be uploaded to Wago as stable/release.
- This tag is intentionally an alpha build; use `6.0-alpha6` as the publish tag so Wago receives `stability = alpha`, CurseForge receives an alpha release type, and GitHub marks the release as prerelease.

### Alpha Testing Notes
- This is an alpha build for the 6.0 branch. Export important profiles before testing.
- Please test Targeted Spells in 5-player party content with enemy nameplates enabled, especially casts that retarget or channel.
- Please test importing older Alpha 2 through Alpha 5 profile strings, especially profiles with custom aura positions, fonts, textures, and group-frame text settings.
- Please test NSRT nickname display with NSRT global nicknames enabled and disabled.

## 6.0-alpha5 - 2026-06-28

### Highlights
- Added reverse cooldown swipe options for aura icons, including defaults, profile export normalization, previews, and Assistant/menu registry coverage.
- Improved Aura Style and Aura Filters menu scope handling with clearer shared-vs-custom override controls for unit frames and group frames.
- Fixed castbar channel and empowered preview/runtime behavior after the Alpha 4 castbar pass.
- Fixed castbar previews so player/target/focus/boss preview refreshes and Blizzard player castbar suppression behave more reliably.

### Aura Menu And Assistant
- Added cooldown swipe direction controls for unit and group aura lanes.
- Updated shared aura previews to distinguish normal and reverse swipe samples instead of grouping them only by icon size.
- Added shared/custom override bars for aura style and filter pages so inherited settings are easier to see and reset.
- Expanded Assistant coverage for aura style/filter settings and group aura lane controls.

### Castbars
- Hardened castbar preview refreshes and removed fragile preview driver state.
- Fixed channel and empowered castbar preview updates, including stage blink handling and safer color/option lookups.
- Stopped writing addon-owned suppression fields onto Blizzard castbar frames; MSUF now suppresses Blizzard player castbar events directly when MSUF owns the player castbar.
- Removed unsafe SetOnUpdateMode calls from castbar runtime paths.

### Release And Notes
- Release name: MSUF_6.0A5.
- Bumped VERSION and addon metadata to 6.0-alpha5.
- Regenerated the in-game dashboard changelog data for Alpha 5.
- This tag is intentionally an alpha build; the release workflow maps alpha tags to Wago alpha stability, CurseForge alpha release type, and GitHub prerelease.

### Alpha Testing Notes
- This is an alpha build for the 6.0 branch. Export important profiles before testing.
- Please test aura cooldown swipe direction on player, target, focus, boss, party, and raid frames.
- Please test normal casts, channels, empowered casts, castbar previews, and switching between Blizzard and MSUF player castbar ownership.

## 6.0-alpha4 - 2026-06-27

### Highlights
- Release name: MSUF_6.0A4.
- Aura style editing now separates shared layout inheritance from per-unit text style overrides, so individual frames can adjust aura text without cloning all aura layout data.
- Unit, group, and shared aura previews now show cooldown and stack text placement more accurately, including per-lane cooldown anchors.
- Assistant followups and aura registries now cover more natural language commands for aura lanes, unit aura settings, and text-area adjustments.
- Boss frame previews refresh more reliably outside encounters, including when reopening the unit-frame page.

### Aura Style And Preview
- Added cooldown text anchor support for shared, buff, and debuff aura lanes in the Auras3 model, edit-mode preview path, live unit-frame compiler, and Auras menu controls.
- Added sparse visual override normalization so inherited aura layout keys are not treated as per-unit style overrides unless the scope actually customizes text or style behavior.
- Rebuilt unit and group aura style controls into focused preview, text feature, stack-count, cooldown text, and behavior sections.
- Shared aura previews now group frame samples by actual configured icon size and label the affected frame group instead of showing one generic preview.
- Added scope-aware cooldown timer formatting so Shared, unit, and group aura styles can choose below how many remaining seconds decimal text is shown; live aura text still uses Blizzard's C-side DurationTextBinding/NumericRuleFormatter path.
- Group aura style controls now expose cooldown and stack text anchors, offsets, dynamic scaling, tooltip, sorting, and player-aura preference in collapsible sections.

### Assistant And Menu
- Improved followup parsing for bare exact-number edits such as "set to 12" and for applying the previous HP/name/power text adjustment to another text area.
- Expanded aura assistant registry coverage for cooldown text anchors, lane style values, use-shared-style behavior, and unit aura lane commands.
- Added larger change/reload guidance for assistant-driven changes that may need a UI reload.
- Refined assistant context handling from the previous local commit, including no-match resolution, geometry followups, edit-mode previews, and registry exact aliases.
- Updated the Boss frame preview copy and refresh logic so previewed boss frames are not left hidden after menu navigation.

### Release And Notes
- Bumped addon metadata from 6.0-alpha3 to 6.0-alpha4 and VERSION from 6.0-alpha2 to 6.0-alpha4.
- Regenerated the in-game changelog data from this changelog for the A4 package.
- Kept the existing release automation path compatible with alpha publishing by using the 6.0-alpha4 publish tag and MSUF_6.0A4 as the release name.

## 6.0 Alpha 3 - 2026-06-27

### Highlights
- Added timer-based aura color work after Alpha 2.
- Improved assistant context, geometry followups, exact alias handling, edit-mode controls, and preview routing.
- Updated castbar, aura, and assistant release notes after the Alpha 3 packaging pass.

### Notes
- Alpha 3 was an interim alpha build on the 6.0 branch before the A4 aura style and assistant followup pass.

## 6.0 Alpha 2 - 2026-06-27

### Highlights
- New Aura Container System: MSUF now uses WoW 12.1's native AuraContainer and AuraButton system for live aura display instead of the older custom aura scanner/render path from Alpha 1.
- Buffs, debuffs, and important defensive/external auras are handled as separate native aura lanes, so aura updates should feel smoother and more reliable during target swaps, group changes, and combat.
- Unit frames, party frames, raid frames, and mythic raid frames now share the same Auras3 foundation, with Blizzard doing the heavy aura tracking and MSUF focusing on layout and styling.
- Aura containers allocate only the configured number of icons, which keeps the system predictable and avoids unnecessary preloading spikes.

### Aura Settings And Filtering
- Added clearer aura controls for unit frames and group frames, including separate styling for buffs and debuffs.
- Added native group aura filter choices such as raid buffs, raid debuffs, dispellable debuffs, crowd control, external defensives, and big defensives.
- Added optional debuff type visuals: off, colored border, or colored border with a type symbol.
- Cooldown swipe, cooldown text, stack count, tooltip behavior, size, spacing, growth direction, and text placement can now be adjusted per aura lane.
- Existing legacy blacklist data is kept, but exact SpellID-style filtering is limited in this alpha because the new native AuraContainer path exposes Blizzard filter strings rather than MSUF's old custom predicate system.

### Menu And Assistant Improvements
- The Auras page was rebuilt around scope and lane workflows, making it easier to edit Shared, Player, Target, Focus, Boss, Party, and Raid aura behavior.
- The Assistant gained much broader coverage for auras, group auras, castbars, class resources, unit frames, profiles, dashboard actions, and troubleshooting.
- Search and dashboard routing now expose more setup tasks directly, so common configuration areas are easier to find.
- Many large Assistant registry files were split into smaller pieces to reduce load risk and make future changes easier to maintain.

### Unit Frames, Castbars, And Class Resources
- Unit frame refresh paths received more targeted updates for visuals, text, alpha, range fade, status indicators, and aura-related state.
- Castbar runtime code received cleanup across player, target, focus, boss, channel ticks, empower casts, focus kick, and Interrupt Ready paths.
- Class resource handling received follow-up fixes around Player HP integration, preview behavior, alternate mana, and balance druid state.
- Group frame visuals, status handling, spell indicators, and preview paths received additional Alpha 2 cleanup.

### Performance And Stability
- Removed much of the Alpha 1 custom aura scan/diff/render work from the live display path.
- Aura refreshes now lean on Blizzard's native incremental aura updates, while MSUF coalesces expensive layout/configuration changes.
- Target and focus aura swaps are refreshed more deliberately so stale aura displays are less likely after changing targets.
- Several runtime paths were simplified so errors surface during alpha testing instead of being hidden by broad fallback wrappers.
- Added local smoke and quality checks for Assistant parsing, group status runtime behavior, namespace safety, spell indicator data, and general addon quality gates.

### Alpha Testing Notes
- This is still an alpha build. Export important profiles before testing.
- Please test auras on player, target, focus, boss, party, raid, and mythic raid frames.
- Please test target switching, focus switching, entering/leaving groups, raid conversion, combat lockdown, dispel visuals, stack counts, cooldown text, and tooltip behavior.
- If an old aura blacklist or exact spell filter no longer behaves like Alpha 1, report it with the spell name, SpellID, unit frame, and aura lane.

## 6.0 Alpha 1 - 2026-06-24

### Alpha 1 Baseline
- First public 6.0 alpha package for the rewritten MSUF 6.x core.
- Introduced the rebuilt Menu2 configuration UI, expanded previews, integrated castbars, class resource updates, group-frame runtime work, profile import/export work, and the first Auras3 alpha path.
- This build is the comparison baseline used for the Alpha 2 notes above.
