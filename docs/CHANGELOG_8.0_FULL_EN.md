# Midnight Simple Unit Frames Changelog

## 8.0.0 - Development preview

Changes since 7.10, the last stable release. This Core preview covers Beta 12 and subsequent changes through January 2, 2027 (d03c3997d).

### Highlights

- **Try a layout before you commit.** Compare recommended presets with your current profile. Full setup lets you choose frames, bars and colors before applying anything.
<!-- msuf-menu-link: none -->
- **Edit the preview.** Click a name, portrait, aura or cast time to open its settings. Use Sample to try long names, low health and crowded aura rows without changing your profile.
<!-- msuf-menu-link: none -->
- **Set a shared style and keep exceptions.** Use All frames to share fonts, bars and colors. Compare individual overrides and return just the ones you choose to the shared style.
<!-- msuf-menu-link: none -->
- **Move frames and auras together.** Shift-click several elements in Edit Mode, check gaps while dragging and find covered elements in the list.
<!-- msuf-menu-link: none -->
- **Change settings from search.** Look up a spell by name or ID, ask in your language and toggle options directly in the results.
<!-- msuf-menu-link: none -->
- **See crowd control on portraits.** Show it on unit and group portraits even when your usual aura filters would hide it.
<!-- msuf-menu-link: none -->
- **Track your resource on Target.** Size and position a second view of your own class resource. Keep it visible even with Player hidden.
<!-- msuf-menu-link: none -->
- **See more at a glance in groups.** Attach targets to party members, show missing power in group text and track incoming heals on group pets.
<!-- msuf-menu-link: none -->
- **Decide what appears on top.** Set layers for frames, castbars and resources. Fit artwork to health bars and choose separate damage and shield flashes.
<!-- msuf-menu-link: none -->
- **Follow channels and crafting queues.** Color the final tick, hear supported channel ticks and see progress and time remaining while crafting.
<!-- msuf-menu-link: none -->
- **Review what an import will change.** Keep your positions or fonts. Undo and Redo survive closing the menu until you switch profiles or reload.
<!-- msuf-menu-link: none -->
- **Use your own media and shortcuts.** Enter paths for local fonts and textures, and bind MSUF actions from the menu.
<!-- msuf-menu-link: none -->
- **Choose whether to share usage data.** Anonymous reporting to Wago is off until you opt in.
<!-- msuf-menu-link: none -->

### Setup and Dashboard

- First setup suggests four starting points. Jump right in, pick a familiar WoW layout, leave more room to explore or try a classic RPG look. All presets opens the complete list.
- Looks marks edited presets as Customized. Original look brings back the previous appearance without moving or resizing frames. Open setup from the same page to change the complete layout.
- The default layout sits closer to the action bars. Setup shows castbars in their final positions and coordinates initial placement with Suite when installed.
- The instance layout shows player names and healer mana.
- Compare layouts before applying them, both during first setup and from the Dashboard.
- Start with your current profile, try a preset or import a community profile.
- With MSUF Suite installed, preview your modules alongside your frames before choosing Quick setup or Full setup.
- In Full setup, choose which player, target, target of target, pet, focus and boss frames to show.
- Choose your power bar, class resource and player, target, focus and boss castbars during setup.
- Set up Party, Raid and Mythic Raid separately and decide whether to include yourself in Party.
- New and reset profiles use Modern Raid UI with class colors and contrasting names. Modern Dark remains available.
- Choose Darker class colors to switch the whole class palette at once.
- Updated the previews for all ten layouts, including Modern Raid UI, MSUF Blizzard, Modern Dark, Wayfarer, Nexus, Centered UI, Steam Deck, Portrait Focused Glow, Cinematic and Yulu Style.
- Choose separate colors for unit and group frames side by side on the last setup screen.
- The new setup replaces the guided tour and the old upgrade highlights window.
- Copy the link to https://msuf.dev/ from the Dashboard for shared profiles and login skins. The button shows the Suite logo when Suite is loaded. Wago profiles remain available in setup and Profiles.
- The Dashboard loads older release notes when you open them.
- Links in older release notes open the matching row, including settings without a saved value. Unavailable settings appear as plain text.
- Return to setup after opening profile import. Quick setup carries your frame choices into the Suite installer.
- The setup sound now plays only once.
- Cooldown anchor prompts wait until both setup windows have closed.
- Quick setup can anchor to a class resource bar it has just enabled.
- The setup preview adjusts when you resize the menu.
- Leaving custom UI scale shows the scale actually in use.
- Moving between setup previews no longer dismisses the installer unexpectedly.
- The Dashboard shows the zoom that fits the window without losing your chosen scale.

### Frame editors and All frames

- Choose Auto or set a layer yourself to decide what appears on top. Frames, castbars, resources and gameplay indicators share the same controls in the editor and layer list.
- Write custom health and power labels on unit and group frames. Override shared text on one frame and clear the override with its text slot.
- Header and portrait links open the relevant section. Selection and size controls stay with the chosen frame when you switch layouts.
- The layer list opens on the row you clicked, preserves custom container and nameplate labels and lists each whole-frame effect once. Power bars respect their minimum layer.
- Edit each unit next to its preview. Party, Raid and Mythic Raid each have their own editor.
- Edit buffs, debuffs, filters, spell lists and indicators on the frame that displays them.
- All frames has ten steps. Choose colors, textures, fonts, borders and shapes, then set up text, portraits, aura icons, castbars, status icons and absorb effects.
- See which frames follow shared settings and which use their own values.
- Hover over an override to compare it with All frames. Restore the shared value when you want that frame to follow future changes.
- Open text, status icons, spell indicators and texture layers from the Layers list. Suite nameplates appear there when available.
- Disabled settings stay visible. A hint explains what to change and links to the required setting where possible.
- Collapse sections or filter the settings list inside the editor. Open groups stay open when you return.
- Back and Forward restore your frame, section and scroll position. Each frame remembers the last part you edited.
- Find timer bars and the global cooldown under Player > Castbar. You can edit timer bars with the Player frame turned off.
- Class resource now sits below Power bar. Alt mana and Extra health have separate switches.
- My dots has its own section for tracked spells, Pandemic and spell order.
- Turn Unit Frames and Group Frames off independently. MSUF tells you when a reload is needed to unload or restart a module.
- Choose a direction with the arrow pad. Changing the shared bar mode warns you before replacing individual modes. Empty text slots explain why font size is unavailable.
- Short headings, indented options and higher-contrast switches make related settings easier to follow.
- Restored the pet class color, group target outline warning and shortcut to custom group spells.
- Preview handles open the selected status icon. Spell indicators show the right settings on first visit without unrelated aura shortcuts.
- Segment buttons, indents and scrollbars fit their rows. Long links explaining disabled settings wrap.
- Turning a part back on clears the disabled notice. Leaving a part ends previews for rows you scrolled past. Edit Mode hints mention the arrow keys.
- Individual name settings stay above their reset links. The All frames note no longer covers the top of the anchor grid.
- Maximum health loss samples refresh immediately. Portrait visibility overrides identify their frame. Move and resize actions remain available across pages.
- Disabled Unit Frames stay off through zone changes, menu edits and Motion until restarted.
- Group look controls are disabled when required unit frames are unavailable.
- Border controls show the selected thickness even on detached power bars. New widths override legacy outline switches. Highlight rows appear only on frames that support them.
- Cooldown Manager widths and resource prediction appear only on supported clients. Member target controls follow the active layout. Number shortening is available only for numeric text.

### Menus and navigation

- Hints explain which sections reset, how effects overlap and what right-click does for each indicator. Invisible background warnings survive collapsing the section. Thickness controls appear only for borders, glow and pulse.
- Updated tab animations, dropdown arrows, menu click sounds, setup buttons and the group layout grid caption.
- Status tile checkboxes respond directly to clicks. Outline buttons sit beside their color swatches without covering the label.
- Replaced rows disappear when the editor updates. The scrollbar follows the visible settings.
- More parts remembers whether it was open. Following a shortcut no longer leaves a collapsed section open.
- Disabled module panels reflect the active profile. Back and Forward skip editors for disabled modules.
- The Open MSUF button follows your active profile. Labels stay readable when a frame part is off.
- Enable Focus and Focus Target in one step. Undo also updates the Focus frame.
- Typing a layer number keeps the selected row under the pointer.
- Materials that cannot be tinted disable the tint control. Long status icon names can use two lines.
- Controls with tooltips keep their hover highlight. Color dots no longer cover the reset button.
- Module switches hide their labels when space is tight. Descriptions and row heights adjust to the window width.
- The editor identifies the text layer for Ebon Might, wraps the Elemental Shaman label and distinguishes helper switches from main controls.
- Search uses the window close symbol to clear a query. Hovered controls light up and hidden switches clear old highlights.
- Typed values survive navigation and stepping. Scrolling continues at list edges, and the preview follows the section you open.

### Search

- Search gives priority to the frame and action you ask for. Translated synonyms and different ways of asking for a unit’s buffs or debuffs lead to the same switches.
- Find numbered textures and containers, aura timers and stacks, or a Forever variant’s input mode. Font searches ignore capitalization. Results distinguish party, raid, pet and friendly boss settings.
- Find spells by name or ID in aura presets, custom auras and spell indicators.
- Filter results by Settings, Pages, Help or Suite. Use Show more results to see additional matches.
- Search understands more everyday English and German questions, joined words and typos. Results show the path to each setting.
- Repeated results for individual frames are grouped together. Settings rank above section switches, and duplicate section results are gone.
- Turn settings on or off directly in search results. Each switch shows its current state.
- Keep your query while changing pages. The editor highlights the selected row and returns to your previous scroll position when you clear the search.
- Local results appear under the part they edit. The active part scrolls into view.
- Searching for party target spacing opens Party even from Raid. Dispel and priority searches lead to the matching control.
- Searches for timer bars, Target and Focus castbars or anchor points open the matching settings.
- Search now finishes even when a switch word has no matches. Clearing the field before closing the menu clears the query. Typo matching continues through longer searches.
- Name and font results open the right frame. Search understands container numbers written as first through fifth.
- New spells appear in search and removed spells disappear. Reordering spells from a result saves the order in your profile.
- Guides and Animate work from search results. Page filters keep ping and sound separate.
- Search opens the matching aura list or disabled setting. Results update when setup makes more settings available.
- Layer, spell and profile filters recognize accented and Cyrillic names regardless of case.
- Search hides numbered resource colors your client cannot display. Back returns to the previous page in one step.
- Find spells in custom containers and the center slot of corner indicators. Spells removed from both old blacklists no longer appear.
- Shortened names keep complete characters. Page names no longer match part of an unrelated word.
- Status icon and frame switch results open and change the exact setting you selected.
- Both search views recognize numbered sections, mixed letters and numbers, and translated texture layer paths.
- Bar outline overrides open in the editor for the selected frame.
- Saved spell results open the correct list, group and specialization. Raid debuff sizes and separate raid aura bar textures lead to the right controls.
- Results open the GCD anchor, the right Colors tab, castbar text colors or the matching Dashboard card. Hidden setup steps stay out of results.
- Escape preserves recent actions. Reopened switches use current values. Hints identify the correct timer and what Undo all covers. Data bar names ending in “>” work again.

### Window size, themes and fonts

- Preview font, outline, shadow and baseline changes under Global Font. Override individual frames or return just the selected text to the global style.
- Enter a font or texture path under `Interface/AddOns`. The optional `local_media.py` tool checks and converts images and flags conflicting names. Missing texture warnings identify the file. Restart WoW after adding files.
- Choose Modern MSUF or keep the original Midnight Blue menu theme.
- Added AvantGarde LT Book, Gotham Narrow Ultra, five Gilroy weights and ITC Avant Garde Gothic Book.
- Below 1044 pixels wide, the navigation bar folds into an icon strip. Use the menu button to show the full list temporarily.
- Options starts loading during login. A localized message appears if the menu is still loading on first open. Larger sections load as you reach them.
- Swing Timers opens the selected hand first. The menu and Edit Mode stop unnecessary updates while closed.
- The menu scale slider follows the pointer and shows an animated preview as you drag.
- Opening MSUF from the game menu or a key binding now checks whether combat began while Options was loading.
- The menu stays on screen after display or scale changes. Zooming out restores your preferred window size.
- A maximized window stays maximized when reopened or rescaled. Restore brings back your custom size.
- Dropdowns stay with their rows while scrolling. Texture and cooldown choices stay open when you enter a submenu.
- Pending scale changes clear when you switch profiles. The Dashboard and footer show the same scale.
- An unreadable font file no longer causes repeated text updates throughout the session.
- Turning off MSUF scaling leaves later changes to Blizzard's UI scale in place.
- Changing the accent color keeps the menu theme on older profiles.
- Reopened windows use the current palette. Previously opened popups pick up a new menu font.
- The language prompt stays open if clicked in combat. Module and profile reload prompts no longer replace one another.
- Typed values are saved when you switch sections without pressing Enter. Boss update rate and opacity accept their displayed units. Typing a number and stepping it saves one change.
- Input borders appear only while typing. Duration fields accept localized units and display 90 seconds as 1:30.
- Profiles, release notes, Colors and the right side of Gameplay fit narrower windows.
- Back and Forward clear outdated dropdown rows and tooltips.
- Older profiles retain name formats and inherited shadows. Font styles reach class power, secondary mana and player health. Syncing nameplate fonts preserves individual name and color choices.
- Disabling MSUF scaling restores the game’s scale. Clicking the resize handle or closing during the opening animation preserves window size. Tooltips and flashes clear when the menu closes. Violet navigation labels stay readable.

### Preview controls

- Use Sample to try Long name, Boss HP, Low HP, Absorb, Heal absorb, Full auras or Long cast without changing your profile.
- Hover over a part to light it up in the preview. Select it for a closer look.
- Adjust size, width, height and X/Y offsets in the selection bar where available. Reset both group frame dimensions together.
- Shift-click several elements in a unit or group preview to move them together.
- Selecting the spell icon, name or time keeps the entire castbar in view. The preview follows anchor changes until you pan manually.
- Use Ctrl+mouse wheel to zoom, drag the background to pan, press Tab to cycle overlapping handles and right-click for quick actions.
- A small grid shows how the group grows as you adjust spacing, rows, columns and raid size.
- Hover over supported dropdown choices to see the result before saving.
- Compare preview panel layouts in Looks and Icon Skins.
- Select text in the preview to change its color.
- Preview different casts and timers. Test castbars are also available outside the menu.
- Aggro and priority tests update detached previews. Color dots on Health bar headings open absorb, heal absorb and incoming heal colors.
- Animate is available beside Snap in unit previews.

### Preview fixes

- The correct part stays selected after combat, Back, text slot changes and switching between previews.
- The parts list stays in place when counts change. Copying settings preserves the destination's status icon preview modes.
- Switching profiles ends active drags. A slider you are holding cannot write to the new profile.
- Spell tiles, names and value text land where you release them at any menu scale.
- Disabled status icons disappear immediately. Test icons clear when the menu closes, you switch profiles, reload or enter combat.
- Motion uses your combat and resurrection symbols, time format and separate Arena cast time setting.
- Group frames return to real health and power after Motion. Disabled status and cast icons stay hidden during tests.
- Click the portrait in All frames to choose its type. Font, absorb, text color and name format previews match the selected choice.
- Clicking without dragging keeps Fit enabled. Panning starts at the current position and follows the pointer at any scale.
- Resize inherited spell icons from their original size. Reset restores their default positions. The placeholder handle appears only when inserting a spell.
- Moving portrait auras leaves the separate row alone. Role filters hide unused handles. Combined aura bars show one handle.
- The stance sample shows your current form. Status samples can show all icons at once and use your custom role icons.
- Releasing a handle applies the last movement. Extra player bars stay visible after resizing the menu.
- The preview leaves close-up view when the next part has nothing to zoom in on. Long control tips wrap.
- Arena samples use class colors on portrait borders and outlines. Disabled boss and arena text and bars stay off the live frames.
- After Motion, live bars return to the game's actual range even when the maximum is restricted.
- Buff coverage appears on the correct preview layer. Hiding level text also hides its badge.
- Profile previews use the selected profile's fonts, text colors, backgrounds, inherited group textures and name limits.
- Samples use the selected class and NPC colors. Comparison cards leave live level colors unchanged.
- Changing filters clears leftover aura icons. Selection hints remain visible below color controls. Zoom and layout survive restricted size changes.
- Updated the hints and shortcuts for global fonts, opacity and Motion. Older group profiles show the heal and loss effect styles they actually use.
- Focus and preview updates resume after closing the menu. Old test states and keyboard controls from the Focus preview are cleared.
- The All frames sample fits the portrait and shows the active step’s custom text, borders, status icons and row values.
- Group samples show the selected status text or skull. Bars, backgrounds and labels use the sample class, health and resource colors, including after layout changes.
- Boss and arena samples show deficits, absorbs, mana and class colors. Rune previews show all six runes. Stagger uses the selected severity. Resource-only samples hide maximum health loss, and Extra Health stays opaque.
- Scaled status icons, spell tiles and reversed health labels follow the cursor. Narrow spell bars have matching handles. Dropping outside the grid leaves spell order intact.
- Only supported castbars appear in previews. Layout edits restore the selected sample. Boss and arena samples survive closing the menu page in Edit Mode. Inline target-of-target names follow their color rule and live power text returns after testing.

### Edit Mode

- Choose a frame anchor for gameplay timers in the editor.
- Choose Move on screen to minimize the menu and select the frame or group you are editing. The menu returns when you finish unless you move it yourself or enter combat.
- Shift-click frames and aura groups to drag or nudge them together.
- Search the element list by name to find covered frames and aura groups. Only show this isolates an element while its popup is open.
- Selected only on the toolbar stays active after you close a popup. Choose Show all to bring the other elements back.
- See gaps to nearby elements, including castbars, while dragging. The selection shows which frames will move together.
- Choose what to attach to, both anchor points and the X and Y offsets. Numeric fields accept a decimal point or comma.
- Align supported frames with the first cooldown row and adjust the origin of the cooldown layout.
- Drag to resize a popup or right-click to restore 100%. Scroll over the grid or background control to change spacing or opacity.
- Use Cast in a frame popup to edit that castbar or the shared All frames castbar.
- Preview 10 to 40 raid members. Adjust Boss and Arena spacing directly in the frame popup.
- See your screen dimensions while placing unit frames, groups and castbars.
- With a compatible version of MSUF Suite, position the Loss of Control alert using a sample at its Blizzard Edit Mode anchor.
- The blue Edit Mode logo fades in. Snap targets stay visible while you drag groups and auras.

### Moving, resizing and snapping

- Opening Edit Mode from a frame page leaves every frame movable. A click alone no longer starts a drag. Quick releases and interrupted drags keep the previewed position.
- Popups fit near screen edges, retain their position when scaled and adjust to the available space.
- The toolbar moves out of the way of the menu. Side-docked buttons stay separate and on screen at larger UI scales.
- Combat Timer stays in bounds. Nudging one axis preserves the other. Invalid coordinates can no longer send an element off screen.
- Choosing, clicking or dragging an element selects it for arrow keys and Reset, clearing the previous group selection.
- Party and raid frames follow the pointer when attached to a scaled frame. Priority Frames stay at their saved position.
- Undo and Discard leave other Blizzard layouts alone. You can undo moves in a newly created layout. MSUF warns you if Blizzard rejects a layout name.
- Escape closes the overlap list first. Move and Reset act on the selected aura group instead of the previous frame.
- Attached elements no longer snap to their own group or move twice. Status text anchored to a name moves with it.
- Blizzard's tooltip box stays visible if MSUF Edit Mode closes first. Hover tips stay out of the way while you pick an anchor.
- Buffs and debuffs snap where they are drawn and follow the full drag distance. Pet auras keep their height on the first drag.
- Toolbar Reset acts on the named element even with another popup open. Arrow keys move grouped party and raid frames together.
- Disabled aura rows stay hidden. Reset restores the default positions of Buffs, Debuffs and Defensive Buffs. Clicking pet auras opens their own popup.
- Mover boxes follow window and scale changes. An open popup no longer overwrites a newer change from the menu.
- Group position resets restore Attach to and the anchor point without moving other raid sizes.
- Frames set to fade out of combat appear in Edit Mode. Disabled frames stay hidden.
- Undo records scaled group moves, aura nudges and precise sizes. Linked popup dimensions stay within their allowed range.
- Arrow keys move groups at small UI scales. Closing the toolbar list without choosing an item lets the toolbar fade again.
- When combat closes Edit Mode, party and raid frames return to their saved positions. Reset position and /msuf reset keep attached frames beside their anchors.
- Resizing saves the position along with the size. Selected frames remain marked beside the menu. Status icons and text start moving from their visible positions.
- Lock ratio works across raid size settings, partially typed dimensions and size changes saved with another button.
- The tooltip sample appears where the tooltip opens, with its name unobstructed. Cursor tooltips have no drag handle. Moving a tooltip, timer bar or boss marker creates an undo step.
- Anchor instructions appear above the toolbar. Arrow keys move the last selection. Leaving Edit Mode or discarding changes closes the anchor picker.
- Unchanged or invalid castbar dimensions preserve automatic width. Tab moves between cards. The size popup moves only the selected frame.
- Custom aura containers show their own style even without an active row. Closing a popup keeps the selected aura row in focus.
- Vertical toolbars leave room for hints. Moving the pointer off a grid color restores the current color.
- Docking to the left no longer conflicts with chat links. Groups keep fractional coordinates. Shared aura handles use translated row names.
- Resource resizing starts from the saved width. Anchored frames and their selection boxes stay aligned when released.
- Restricted regions no longer block the anchor picker or overlap list.
- Popup nudges move the current selection by the exact step, even after dragging a different frame. Group selection and anchor fields stay in sync. A missing anchor no longer changes the untouched axis.
- Raid and Mythic Raid previews respect column limits and use the live group block when available. Raid pets anchor to the entire block. Ending a raid mid-drag releases its hit area.
- If combat closes Edit Mode mid-drag, the live castbar follows the move. Range fading and conditional textures continue working. Open GCD and add-on popups refresh settings and palette labels.
- Boss markers, totems, combat text and timers use the same limits for dragging, keys and sliders. Nudging a timer or resource keeps fractional offsets on the other axis.
- Frame settings remain usable with a missing anchor. Layers fall back to the frame when their target is disabled. Class bars settle before combat lockdown. Extra Health can load in combat and detaches from disabled class bars.

### Looks, shapes and textures

- Slant the segments of a health bar and fit artwork to its edges. Include embedded power if you want the artwork to surround both bars. Add a slanted banner behind the name.
- Fade artwork in or out as combat starts or ends. Turn on separate flashes for incoming damage and new shields.
- Compare unit and group styles in Looks. Blizzard, Modern Dark, Wayfarer and Yulu are available alongside the default without MSUF Suite.
- Trying a look creates one undo step. You can restore the previous global font.
- Choose Square, Rounded or Slanted for frames, supported resources, castbars and icons together. Adjust slant strength across five levels and fine-tune rounded icons.
- Choose horizontal or vertical segmented textures, set health and power fill directions separately, pick textures per frame and add divisions to group bars.
- Let health fade from green or the unit's class color to red as health falls. Preview the gradient on unit and group frames.
- Added Blizzard Absorb and Blizzard Heal Absorb textures with Blizzard's shield stripes.
- Click a swatch to tint a preview. Live frames also show the color you are editing while the picker is open.
- The picker tells you when a color is saved or all 27 slots are full. Right-click a saved color to remove it.
- Icon Skins shows where each skin applies. Reset shape and skin overrides together. Highlights follow shaped icon edges.
- Applying a look respects inherited health colors, healer mana dimensions, blessing priorities, hidden debuff filters, spell order and disabled absorbs.
- Texture layers fit the new outline immediately when you switch shapes or turn off split health bars.
- Yulu shows its own artwork without Suite. Modern Dark displays the full raid instead of only five members.
- Outline layer changes appear immediately. Raid and Mythic Raid keep separate outlines in Layers and in the outline popup.
- Corner rounding interrupted by combat finishes afterward. Texture layers keep their depth when attached to a different frame.
- Look presets also apply highlight borders, gradients and status icons. Reapplying a matching preset explains why nothing changed.
- Skin gallery tiles stay inside their section. Changing the opacity of an inherited power background no longer darkens it twice in Dark mode.
- Resetting Icon Skins also restores the PvP trinket and Focus Interrupt icon shapes.
- Shaped frames keep their highlights when the outline is hidden. Class-colored texture layers update with their class color.
- The boss target highlight stays visible in the preview when you resize the frame or change its border.
- Registered texture names work even when they resemble file paths. Custom target layers are ready before combat.
- Inherited textures update with their default. Light sweeps start even when the frame first appears in combat. Layers follow detached bar sizes, gradients stay inside shaped bars and banners contrast with inherited name colors.

### Colors and resets

- Compare each color with a fresh profile and reset it individually. The picker validates input, copies the current HEX value while you type and respects locked colors.
- A palette stays with the frame or corner you opened it for. Name swatches distinguish individual and inherited colors.
- The default skin reaches every available area. Canceling a group border change preserves each bar's icon shape.
- The color picker reopens where you left it at any menu scale. All outlines updates the affected frames even in an open popup.
- Resetting colors preserves the menu accent and separate NPC type colors.
- Cancel restores each frame's and group's colors and inherited opacity. Changing a shared color preserves the full individual group color.
- Group text swatches affect only the selected group. Texture layer colors also reach Arena frames.
- Resetting Colors preserves group textures and opacity while restoring texture layer and resource mark colors.
- Copied white names stay white. A shared health gradient leaves the power gradient alone. Cancel restores each aura type's border and shadow colors.
- Reset bars and fonts clears individual color modes and backgrounds. Resetting All frames restores square frames.
- Font overrides stay independent. Inherited colors are disabled. Unset border and background colors, shading, health gradients and frame colors match the live display.
- Cancel leaves inherited pet and power background colors unsaved. Gradient resets include individual frames, groups and Arena.
- Border colors affect only the selected group. Textures picked from the list work after custom paths, atlases and MSUF textures.
- Reset bars includes custom shield textures, highlight order and the boss target marker. Reset and Undo update live frames immediately.
- Reset bars and fonts includes individual power textures. The boss target priority row shows its saved color.
- Shared color names are translated. Color picker labels fit in every supported language.
- Heal absorb opacity is disabled where it has no effect. Cancel restores the preview background. A typed color can match the inherited value.
- The default color hint clears when you remove the last override.
- Custom width sliders start at the inherited width. The frame palette respects disabled power opacity and lets you edit the enemy color for a hostile target.
- Color swatches can repair damaged segment colors. Extra health previews use the profile you are editing.
- Resetting Colors includes individual status text colors. Shared name colors and initial threat text opacity now apply correctly.
- Resource previews and live bars use the same fallback colors. Disabled swatches ignore clicks. Timer and text samples refresh correctly.
- Canceling a color leaves no saved value or undo step. Aura opacity changes leave other color channels alone. The first custom accent matches the picker. Reset and Undo prompt for a reload when needed.

### Health, absorbs and range fading

- Show the absorb amount on its own or add a shield icon of your choice to health text on unit, party and raid frames.
- Group frame text can show how much mana, energy or other power is missing.
- Health effects, absorb text and incoming heal ranges handle restricted health and shield values.
- Health and power text fit shorter frames. Detached power text is easier to read on bright fills.
- Compact health and power values on Retail 12.2 support decimal commas without changing percentage formatting.
- Turning off range fading for health restores the intended opacity of the fill, background and shields.
- Damage and healing colors update party and raid frames immediately. Gradients, gloss and health loss effects follow shared changes and resets.
- The full-health shield stripe follows target changes immediately. Follow HP works on hostile targets and independently of incoming heals.
- Focus and boss frames fade when those units move out of range and stop, even if you stand still. Rapid target changes no longer delay those checks.
- Compact center health text respects Hide percent symbol. Absorb-only slots use health text color and opacity. Mirrored text keeps its color after font changes.
- Target and Pet Target update injury visibility. Revived NPCs regain their reaction colors. Mirrored player health catches up after delayed updates.
- Text slots fill again when re-enabled. Power backgrounds set to match health follow health color changes.
- Focus, Target of Target and Pet fade out of range in combat. Edit Mode clears outdated target distances.
- Health fade thresholds update when range or settings change. Ending a health fade restores range opacity. Shields and incoming heals keep that opacity during color changes.
- Bar colors, health fading, shield overflow and range highlights now handle restricted values where the client supplies enough information.
- Effect strength works alongside range fading. Dropdowns preview your effect colors. Faded fills recover when frames reappear.
- Player health text can be white again. Full bar opacity no longer overrides heal and loss effect strength. Color changes preserve fill opacity.
- Switching to a unit with identical values clears the previous unit's heal and loss effects and refreshes health and power text.
- Offline units no longer show stale heals or shields with class colors. Taking damage or changing colors preserves effect opacity and range fading.
- Shields stay aligned when incoming heals are hidden. Prediction bars and overflow follow changes in bar size, shape, maximum health and incoming heals. Recoloring preserves opacity. Predictions disappear on disconnect.
- Full health clears the deficit. Health text handles disconnects, and backgrounds follow the active unit and fill animation. Temporary maximum health loss takes the bar’s shape and fades with out-of-range group members.
- Smooth player power stays current. Changing units clears the previous loss trail. Returning frames read the correct power, maximum and text color. Bosses without a resource hide the bar even during preview.

### Names, portraits and status icons

- Turn on Show crowd control in portrait for unit or group frames. A control effect temporarily covers the portrait independently of your other aura filters. The previous portrait returns when it ends.
- Choose a shield-shaped portrait on individual frames. In parties and raids, replace the Dead label with a skull.
- Northern Sky nicknames distinguish players with the same name on different realms and recognize cached names on your own realm.
- Names first seen or changed in combat update afterward. Pets and NPCs no longer pick up a player's nickname.
- Inline Target of Target text follows nickname changes, its own color and the target's Show Name setting.
- Status icon size is independent of name font size. Round level badges stay centered. Leader and assistant icons pick up the Midnight style immediately.
- Name length and shortening dots survive copying, shared edits and the return of Target of Target. Class colors survive font and layout changes.
- Custom raid markers survive font recovery. Hiding the level number hides its badge. Rare and elite units use the right artwork for your client.
- Missed ready checks appear briefly and final answers expire. Newly detected AFK timers appear after combat and stop when their frames are hidden.
- Boss numbers appear on live boss frames. AFK timers recover their opacity after status changes.
- Indicators anchor to visible elements. Reset selected restores the chosen indicator. Leaving the menu ends all status previews.
- Shortening dots hide and return with the name. Groups use their selected name format and inline target names keep their own color.
- Class-colored pet textures update when you change pets.
- Portrait background opacity shows the shared value actually in use.
- Follow font color no longer turns on threat colors. Threat text regains its color after Undo, Redo and Reset.
- Shared name limits respect the unit frame minimum. Shared status text colors mention All frames only once.
- Ready checks and AFK status update on every frame showing the same unit.
- Corrected the thrown weapon combat icon label. The portrait dragon updates when a unit's reaction changes in an instance.
- Custom name colors preserve text opacity.
- Hidden classes retain their name colors.
- Group name formats preserve the visible length limit. Individual and shared name sizes inherit correctly.
- Reused frames refresh names, status, health and opacity for the new unit.
- Portraits and elite dragons refresh on unit changes. Portrait auras follow size, shape and visibility. Lighting leaves the shield rim in place. Turning a portrait off preserves its side.
- Large text offsets and legacy name shortening survive reloads. Ghost, AFK and DND labels keep their positions. AFK time follows the same player. Target of target refreshes its status and hidden names clear from aura overlays.

### Party, raid and pet frames

- New profiles start Mythic raids with the Raid layout. You can still choose a separate Mythic Raid layout.
- Attach party targets to any side of each member or keep a separate target block. Choose the gap, texture and color. Attached bars follow their members in previews.
- Rounded group styles also apply to member targets, group pets and allied boss bars.
- Show incoming heals on group pet frames.
- Choose Solid border or Soft gradient for your current target in group frames. The gradient fades inward from the edges.
- Choose which Party, Raid and Priority Frame settings to copy. Raid editors offer paired copy and reset actions.
- A member joining during an instance fight gets an attached target bar.
- Inherited name colors, outlines and power textures stay intact. Priority Frames follow copied raid textures when linked.
- Changing a corner indicator's layer moves the existing indicator. Spell indicators without their own layer show the group setting.
- Unrelated roster changes no longer reveal hidden offline players. A new hide delay also applies to members already offline.
- Older invalid class orders no longer block sorting. Copying Mythic Raid uses its own name color mode.
- Member targets regain their colors after a revival or a switch back to group colors. Names and identities follow roster changes.
- Turning Group Frames off also removes pets, healer mana, member targets, allied bosses, buff coverage and Edit Mode group samples.
- Target and focus highlights update on both copies of a member also shown in Priority Frames.
- Attached groups stay in place during combat and scale changes with Unit Frames off. Groups using the shared bar style follow shared heal prediction.
- Tooltips follow the member under the pointer when the roster changes. Excluded player target bars stay hidden out of combat.
- The separate target block updates on first show. Additional blocks follow changes in raid difficulty.
- Roster changes refresh gloss, name colors, class backgrounds and range fading. Hidden groups no longer take up space.
- Mythic Raid applies to Mythic and supported Mythic Flex raids. Battlegrounds and Raid Finder use the regular layout.
- Power text returns when a member switches back to a role with a power bar. The debuff stripe appears on Retail and WoW Forever.
- Group borders and corner indicators follow the threat roles set in All frames unless the group has its own selection.
- Companion frames hide in pet battles. Role-specific bars and status artwork update when the roster changes at the start of combat.
- Raid health percentages refresh after a member is revived or a restricted update ends.
- An open Blizzard Raid Manager stays visible. Hidden buttons no longer intercept clicks.
- Pet rows stay aligned after changing row length. Frames re-enabled by a variant accept clicks again. Members who returned while the UI was hidden reappear.
- Undo and copied looks reach pinned frames immediately. Automatic spell indicators follow specialization changes.
- Empty groups at the start of a raid no longer hide other players. Healer mana appears as soon as the role is known.
- Reset and Undo prompt for a reload when switching frame providers. Resetting one group preserves the shared Raid Manager choice.
- Spell indicators track specialization changes only while enabled. Setup and Edit Mode use the correct shared or individual power colors.
- Blizzard raid frames return when you stop replacing Party. Solo layouts skip unsupported Mythic Raid settings.
- Clicking a frame while a player is in a vehicle targets the unit shown on that frame.
- Changing difficulty, rejoining or leaving a raid restores the appropriate MSUF or Blizzard frames, sizes and borders. Protected roster changes wait for combat to end. Ready checks skip retired groups.
- Returning members regain auras and target or focus highlights during combat. Layout changes refresh names, opacity and inherited shield settings. Pet colors follow the pet’s own health and connection.

### Priority Frames and group previews

- Separate raid groups reserve their full space so Priority Frames cannot cover members. The hotkey works on Party frames in a raid and reports when every slot is full.
- Automatic icon sizing responds when the raid crosses 15 or 25 players in either direction. Preview scaling follows the simulated raid size.
- Live members replace samples when a group changes in Edit Mode. Party and Mythic Raid samples follow group size, including Party Frames in Raid.
- Sample fonts, borders and colors update immediately. Power bars, icons and auras match raid size. Your health and target changes leave sample health alone.
- The Priority Frames hotkey displays the minus key correctly.
- Attached target samples appear with their members and disappear with them. They respect the option to include yourself.
- Priority Frames dock to the active Party preview.
- Pending group changes survive preview updates. Power loss trails appear only on visible group samples.
- Trying a profile uses its own group settings. Edit the active raid size in preview. Pet names leave room for HoTs, and the group list reflects hidden Priority Frames in housing. Companion groups follow the active solo raid layout.

### Auras and filters

- Show or hide Blizzard’s buffs and debuffs from the Player editor independently of MSUF’s aura rows. When the relevant Suite feature is available, Customize Blizzard Auras opens its settings.
- Choose a circular shadow for aura icons.
- On supported Retail 12.2 clients, Hide debuffs Blizzard hides filters out the same debuffs as Blizzard's party and raid frames.
- Round Up Duration Text applies to unit and group frames. With decimals off, 1.1 seconds displays as 2 when enabled or 1 when disabled. Decimal timers keep their precision.
- Added the filters Important by me, Crowd control by me and Raid in combat by me where supported.
- MSUF Highlights uses the selected list and respects your blacklist. You can manage highlights separately from other filters.
- Open Dispel settings alongside related border controls. Timers and stacks are easier to read on small group aura previews.
- Toggling a filter twice restores its inherited value. Raid and Mythic Raid aura text can follow All frames again.
- Shared Boss and Arena aura changes reach every frame. Opening settings or switching rows preserves individual boss icon sizes.
- Custom Priority finds active spells farther down the list even when the icon limit is low.
- Style changes reach HoTs on group pets immediately. Copying auras affects only the destination and no longer creates unwanted containers.
- Dispel borders return after Edit Mode and bar resets even with regular buffs and debuffs turned off.
- Undo changes to defensive spells, spell order, custom buff removal, and the display of spell IDs and caster names in tooltips.
- The combat scan keeps running after a manual rescan. The picker lists auras found during combat.
- Name color overlays keep the current name when another container changes or the frame reappears.
- Custom defensive lists stay within their whitelist. Maximum duration also applies to reminders and full-frame effects.
- Track a defensive spell from another class by entering it in Defensive Buffs. Colored item links now resolve to the right spell.
- The Only show my casts setting for custom group spells survives sync, variant changes and import review.
- Block selected aura updates as soon as you choose an active aura. Lists reject spell IDs that cannot be saved accurately.
- The icon limit stays editable at zero. Custom buff and debuff rows offer their own sort choices. Blacklisting one spell no longer hides other frame effects.
- Fixed debuffs use the selected dispel borders and symbols. Scrolling rows and fixed reminders keep separate opacity settings.
- Custom offsets stay within the visible range. Invalid sort orders are caught before they affect the display.
- Shaped icons respect Pandemic border thickness. Duration bars stay inside icons. Dispel corners and symbols retain opacity. Purge colors, shadows and default borders update across mixed icon styles.
- Edit imported filter lists even when spell IDs contain spaces, are stored as text or appear twice. Scanning keeps your selection. Re-adding a spell uses its ID and avoids stale same-name ranks.
- Priority moves start from the displayed order. Tracked auras stay in the regular row when their container has Max 0. Normal buffs clear the defensive filter. Whole-frame effects and custom priority follow the Big Defensive list.

### Spell indicators and aura fixes

- Aura containers that stopped updating now refresh when the unit changes. Restored Pandemic colors and corrected buff limits.
- Number indicators match the size and color of their preview. Target DoT borders regain the current frame shape when they reappear.
- Copied aura rows keep their style when moved. Dispel and Purge borders respond immediately to thickness, layer and priority changes.
- Pandemic effects work with DoTs at the portrait. A roster change just before combat no longer puts auras on the wrong member.
- Purge previews appear only on Target and Focus. Older duration bars no longer switch Show as Bars back on. Resetting player defensives restores their portrait position.
- Pet settings show the pet's own dispel border. The blocked list includes spells hidden by older categories.
- Reminders disable size controls they manage. Pet borders and filters follow the active row. Portrait effects stay with the right frame.
- Migrated duration bars stay off when disabled. Undo and Redo restore Blizzard aura visibility. Group settings show available filters and preset spells.
- Resetting shared positions reaches every Boss and Arena container. Reordering linked lists preserves hidden spells.
- Rounded borders return when restrictions lift. Leaving Edit Mode no longer reapplies restricted opacity. Rectangular priority icons stay in one column.
- Imported aura settings take effect on live frames. Full-frame list effects work on enemies again.
- Fixed icons follow the tooltip anchor. Clickable reminders and group squares, bars and numbers respect the tooltip switch.
- Dispel symbols and corners use their selected layers. Clicks pass through buffs on your own party frame.
- Dispel indicators created in combat pick up their frame shape afterward. Target and Focus refresh when you change phase, even when solo.
- Number indicators stay visible when icon stack counts are hidden. Mythic Raid's own Show as Bars switch controls its duration settings.
- Target DoT lists recognize every rank of Deadly Poison. Single-symbol previews show the last dispel type you edited.
- The preview shows the selected aura's glow and updates as you drag a border or shadow color.
- Rejected blacklist entries stay in the box with an explanation. Adding a group buff that already has an icon selects it.
- Alternate spell names resolve before a custom indicator is added. Edited slots refresh while disabled controls stay dimmed.
- Resetting Boss frames also resets every aura row and custom container.
- Group aura rows return to the right frame when re-enabled. Swing timers show saved colors and color searches open the correct setting.
- Spell indicator widths match the bars you see. Moving a slider preserves the indicator layer you selected.
- Spell indicators retain IDs, slots, orientation and selection across specialization edits. Empty lists, hidden icons and indicators disabled in older profiles stay off.
- Previews show fixed reminders, individual spells, stack anchors, timer colors and dispel types correctly. Combined rows retain debuff bars. A lone aura bar uses its live anchor. Closing Party leaves Player samples intact.
- New raid buff timers leave names and health clear. Dispel symbols stay within position limits and use the login variant’s shape. Custom lists explain rejected entries. Hidden HUD auras stay hidden.

### Buff Reminders and weapon enchants

- Removing a spell or enchant clears its reminder icon. Tracking stops when you disable the last reminder.
- Reminders use spells your character can cast. Tooltips and stacks follow the container settings. Edit Mode shows the same spells.
- Rejected entries no longer leave an item behind. Party reminders work alongside raid frames.
- Reminder previews follow the live spell order and animation setting. Dragging preserves their size and layout.
- On WoW Forever, Party and Raid samples show their own missing buffs. Reminders skip unavailable blessings.
- Previewing another profile keeps your active profile's spell reminders running.
- Clicking a weapon oil reminder applies the oil to the intended weapon.
- Weapon enchant timers appear above the cooldown swipe. Reminder icons use the shared border, shadow and skin.
- Reminder click areas disappear with their icons when a unit changes reaction. Invalid item IDs preserve the binding. Tooltips explain linked items and fallback spells. Classic previews hide incompatible Retail weapon reminders.

### Castbars, channels and the global cooldown

- When crafting several items in a row, the player castbar shows your place in the queue and the time remaining.
- Pick a color for the highlighted last channel tick and check it in the castbar preview.
- Play a sound on each tick of supported player channels, including the first bolt of Penance. Decorative tick lines do not add sounds.
- Drag or nudge a detached global cooldown bar from its actual position in the player preview. Edit Mode follows the change.
- Switching between channels, regular casts and instant spells uses the right artwork and color for each cast.
- Detaching, reattaching or changing the player castbar anchor keeps it in place, even near a screen edge.
- Copy automatic dimensions, icon shape, glow and text colors. Copying to or from a player castbar anchored to Utility keeps both bars in place.
- A reattached boss castbar stays put on the next import. Cast time text follows shared spell font changes.
- Test casts resume after Edit Mode. Reset position puts a castbar below its frame. Changing height preserves automatic width.
- The player castbar returns after being switched off during an empowered cast. Late updates no longer leave it stuck.
- With Unit Frames off, MSUF stops its GCD and timer bars and leaves Breath and other timers to Blizzard. Boss and Arena castbars keep their visibility settings.
- Resetting colors restores the latency zone, inherited cast target color and player class color.
- The GCD bar clears old spell icons. Instant casts and instant procs of the previous spell remain visible while the preceding cast fades.
- Stopped or disabled Boss and Arena castbars stay hidden. Boss test casts keep their fill in Edit Mode and end with the preview.
- The target castbar respects range opacity. The GCD bar returns after an empowered spell clips a channel.
- Re-enabling castbars picks up active target and focus casts. Continuing an empowered cast preserves the stage already reached.
- Typed timer and detached GCD positions land where you enter them. A player castbar anchored to Utility resets to 0/0.
- Late spell IDs, stops and empower updates no longer leave a bar stuck or end the wrong cast.
- Channels keep their total duration in elapsed and maximum time formats. Glow continues alongside the timer. Long casts keep their display limit during the fast countdown.
- Active casts keep updating while the interface is hidden.
- Attached castbars follow frame width and outline thickness changes immediately.
- Resetting Player clears its custom GCD color. Resetting castbar colors leaves unrelated gameplay settings alone.
- Cast time text reserves space for the selected format. Unavailable GCD bars no longer affect preview size.
- Blizzard castbars and timers regain their intended opacity when switching providers, including bars that were transparent.
- The GCD bar no longer takes the previous cast's color. Arena text colors apply only to Arena castbars.
- Mining Khaz Algar and Midnight ore shows the item icon on the player castbar.
- Profession filters update during active casts. Blizzard's player castbar is restored only for its own unit.
- Disabled castbars no longer produce Edit Mode samples or Boss and Arena test casts.
- Player, Target and Focus text and artwork adjust when the width source changes. With spell size on Auto, time follows the shared text size.
- Every castbar previews the fill for an unavailable interrupt. Empower markers handle restricted bar heights.
- Castbars pick up late-loading textures and the current scale. Target and Focus bars start in place even with their frames off. Empower markers follow width changes. The longest time value fits beside the spell name.
- Channels keep their time format with restricted cast data. Names shorten by visible characters. Narrow GCD bars fit the spell name and countdown. Preview fill follows the chosen direction.

### Interrupts

- Interrupt indicators recognize Shield Bash ranks on WoW Forever, Classic Era and TBC.
- Demonology Warlocks with a Felhunter get their interrupt indicator back. Lower ranks of Spell Lock are recognized.
- Interrupting an empowered cast updates the indicators. The GCD and interrupt feedback recover after a canceled cast.
- The timer stays attached when Focus briefly hides. An inactive focus tracker no longer affects readiness.
- Player interrupt timing is available again on builds where the game provides the required information.
- Avenger's Shield no longer counts as a ready interrupt on TBC. Characters without an interrupt no longer see a red indicator.
- A new cast clears old markers. Readiness updates when you change stance, learn a rank or unlearn a spell. Interrupted channels clear their markers.
- Reused Boss and Arena slots show the new unit's interrupt state. Fixed the fill tint and the fallback for Focus Kick.
- On Retail 12.2, shaped Focus Interrupt icons keep the selected color for the hidden ready state.
- Undo and Redo now cover dragging and nudging the Focus Interrupt icon and its preview.
- A second interrupt with a shorter display time now clears on time.
- Ready box size and placement are available only with the box style selected.
- Resetting a castbar resets its interrupt indicator. A Boss reset also restores the full boss target marker.
- Undo, profile changes, shared resets and combat transitions update connected interrupt indicators, including those on supported nameplates.
- The focus interrupt icon stays where you drop it. Nudges change only one axis. Profile changes move it to the new anchor, and re-enabling it restores the correct layer.
- Interrupt feedback clears latency text and shading. Previews respect disabled cast time and shake. Nameplate interrupt indicators run only when in use.

### Class resources and detached bars

- Set detached power width separately for each unit, independently of health. Setup, editing and sync keep those widths separate.
- Pick the resource mark to edit. Adding one selects it immediately. Upcoming spell costs appear on the appropriate bar, and marks follow fill direction, width and maximum.
- Show a second view of your own class resource on Target. Set its size and position independently, even with the Player frame hidden.
- MSUF Suite can also display your resource on nameplates. The Target frame option works with Core alone.
- The player preview starts with your class and shows configured Extra health and Alt mana bars. Appearance, colors, text, placement, visibility and class options have their own sections.
- Detached power and class resource previews follow their live anchors when cooldown sources or sizes change.
- Free player bars stay in place during imports, layout changes, resource changes and UI scaling.
- Deleted marks stay hidden after a form change in combat. An independent mana pulse keeps running with Player hidden.
- Free power bars keep their position at login. Chunked power loss appears below the bar when enabled later.
- Reset position restores class resources below Player or above their cooldown anchor. Resetting detached power also clears its border and saved screen position.
- Astral Power and Soul Shard predictions stay visible during casts. Resources can first appear in combat. Hide when empty keeps partial Destruction shards visible.
- Warrior stacks get their texture after a spec switch. Bear Form mana follows the power bar. Ironfur hides again when Edit Mode closes.
- Health bars keep their class resource width when the maximum changes. Moving a resource preserves automatic width.
- Resize a detached player orb with its orb size.
- Class resources stay square with slanted bars when rounding is off. Combo points, Soul Shards and Warrior counts use the selected text colors and shadows.
- Arcane Surge updates its GCD calculation and warning after haste changes. Ironfur picks up talent changes in Bear Form.
- Balance predictions follow the fill direction. Astral Power effects stay off Mana. Mana updates resume after Edit Mode.

### Class and resource fixes

- Alt mana follows color edits, resets, texture changes and fill direction.
- Tip of the Spear keeps its stacks through layout changes. Ebon Might uses the player font color. The power bar returns when leaving a form that hides it.
- Size sliders match the available dimensions. Extra health moves with the resource group. Reset restores the active combo point color mode.
- Resource layers survive visibility changes. Indicators follow the active power type. Stagger marks update in combat and empty segments respect opacity.
- Target and Focus widths update after Undo, Quick setup and Reset. Resetting detached power also restores its Power text row.
- Class resources can show and hide in combat with a frame attached. Mana tick markers keep the selected glow strength while fading.
- Independent bars resize with frame scale. Target resources use the selected font size. Disabling the class bar hides cost markers.
- Detached power text follows its bar. Extra health uses the current player text slots and its own display requirements.
- Width changes stay in Undo history. Dragging stops when combat restricts movement. Fractional offsets survive scale changes.
- Ebon Might follows the fill direction and catches up on delayed layout changes. Mana marks set to hide out of combat stay hidden.
- Mark sliders and the size label reflect the last value you changed.
- Soul Shard predictions survive layout changes during a cast. The last mana mark returns when maximum mana increases.
- Whirlwind and Sweeping Strikes counts use the class resource text layer. Background colors update immediately. Text format changes apply while Essence recharges.
- Alt mana previews include effects and absolute mana marks. Visibility follows the active class resource.
- Resetting segment colors restores the default color mode. Whirlwind's single bar disables unused slot and full colors.
- Copying back uses the visible class bar height. Independently layered text returns to its own layer after you move the bar.
- The last resource mark returns when your maximum increases.
- Maelstrom Power colors the Elemental Shaman bar. Removed the unused Astral Power entry from class resource colors.
- Visibility changes blocked by combat take effect afterward, including hiding class resources.
- Ironfur stays visible while active with Hide when full. Counters and Ebon Might timers sit above fills. Moving bars preserves segment backgrounds. Stagger, Eclipse and Alternative Mana respect backgrounds. Extra Health follows matching player power width.

### Arena, bosses and PvP

- Shared color resets include Arena. Opponent updates preserve health bar opacity in Boss and Arena previews.
- Turning Unit Frames off stops arena and trinket tracking. Classic clients show their own PvP and rare icons.
- New Arena frames start free on the screen. Rows stay separated on widescreen layouts.
- Arena preparation shows each specialization in its own label. When the match starts, the opponent's name takes over if names are enabled.
- Preparation labels follow name placement and color settings even when a text slot is reused.
- Preparation appears on active slots after a variant re-enables Arena or a frame finishes loading. Detached slots stay hidden.
- Frames finish appearing after delayed or rejected profile changes and interrupted setup.
- Disabling Arena clears stealth overlays and pending preparation and castbar displays.
- Preparation health stays full until real opponent data arrives. The bar then uses the opponent's actual health range.
- Arena preparation clears the previous opponent and leaves health and power blank until the match. Class colors and preparation frames return after closing Arena settings.
- The PvP trinket scales with its arena frame and resets independently. Boss target arrows hide with the frame. PvP visibility updates after combat. On Retail, hiding Blizzard arena frames also hides their separate battleground flag carrier list.

### Copy, reset and undo

- Copy review includes linked aura settings. Group bars carry shields, heal prediction, colors, gloss and gradients. Single-setting copies skip hidden controls in either direction.
- Copy individual settings between compatible frames in either direction. Choose appearance, dimensions and positions separately.
- Compare current and proposed sizes, font sizes and overrides before copying. The destination list shows compatible resources and swing timers.
- Reset a part, a frame or a group. Include the frame's castbar if you wish. Switching sections cancels an outdated reset prompt.
- Undo and Redo show the old and new values. History survives closing and reopening the menu until you reload or switch profiles.
- Discarding an Edit Mode session also restores elements from participating addons.
- Reset now covers switches and choices an older profile never saved.
- Toggling a setting twice removes unintended overrides. Deliberate exceptions survive profile switches.
- Group edits appear under the group you were viewing. Undo a shared Raid Manager change for all groups in one step.
- Refused deletions and resets preserve Undo and Redo. MSUF lets you know when a reset is declined.
- All frames shows inherited text sizes and icon anchors. Undoing shared health divisions also restores group frames.
- Open size fields, anchor lists and pending /msuf reset confirmations cannot change a profile you switched to afterward.
- Copying preserves inherited Priority Frame textures and the source of a shared power bar width.
- Font resets and Undo also update class resources and connected nameplates.
- Undo leaves unrelated modules and the minimap button alone. Mouseover highlights follow history changes. Open pickers and held sliders no longer mix two edits.
- Undoing a Focus reset restores its icon and castbar together. Restored timers start again. The power bar border and outline move back together.
- Unchanged coordinates preserve Redo and create no history entry. Clicking a settings button records its own step.
- Reset position restores the default locations of the Target class resource and Pet Target text. Resetting fonts refreshes every affected frame.
- Changing profiles clears outdated edits. Undo restores inherited bar settings. Older raid profiles keep their original gradient and fill defaults.
- Reset selected restores a status icon's size and position. Copying leaves unselected dimensions and detached positions alone.
- Reset prompts and change lists show only actual changes. Discard leaves an untouched minimap rotation alone.
- Copying a detached player bar preserves border thickness even with the border off. Older power text colors can be copied and reset.
- Temporary group selections and opening a style for the first time no longer add undo steps.
- Switching views alone no longer adds undo steps.
- Applying a look preserves timers, weapon enchants, level visibility, hidden role icons, combined aura bars, castbar provider and interrupt feedback. Copying carries backgrounds and zero-strength gradients.
- Position resets use fresh-profile anchors for the current screen height. Partial resets include text offsets, each hand’s swing layer, pet colors, icon borders and shadows, class resource colors and segments, and docked power text.
- Partial resets return frames to All frames. Shared values survive changes to the defaults they inherit. Linking a group frame respects earlier resets.
- Undo a slider drag or a group move with its anchors in one step. Selecting a font scope adds no step. Undo preserves unrelated position resets and /msuf absorb changes, and keeps deleted profiles out of specialization assignments.

### Profiles and transfers

- Import review tells you whether a profile includes Suite settings. More exports with text strings are accepted. Refused reviews, imports and variant changes explain why.
- Choose general and character macros separately. Import asks for confirmation, skips existing names and reports how many macros were added or skipped.
- Macros only exports macros without a frame profile. If neither category is selected, it includes both tabs. Key bindings only is available for supported Suite action bars.
- Include key bindings in Suite profiles and action bar transfers when Suite action bars are available. Import asks before changing your bindings.
- Large profile pastes show progress and are processed in smaller batches.
- Profile switches clear obsolete variant selections. Saving conditions preserves newer edits. Change lists and sync members refresh when you return.
- Partial exports show the export type. You can still export a full profile if the saved Suite format is unavailable.
- Imports and repairs preserve manual widths. Position resets and custom positions for different raid sizes follow the screen height.
- Resetting, restoring or importing a linked profile no longer overwrites shared Suite settings in other profiles.
- Import review includes nameplate text and fonts. Restore points cover connected Suite settings. Nameplate typography stays separate from profile variants.
- Undoing Quick setup cannot overwrite another profile or apply changes in combat.
- Pasting a new string brings back the import review. MSUF refuses an import if it cannot keep a restore point.
- With Old profile is from Retail selected, MSUF now rejects damaged strings and accepts WoW Forever profiles with pet auras.
- Long mail templates and keyword lists sync correctly. Visiting a linked profile no longer replaces other profiles' Suite settings with defaults.
- Keep positions preserves cooldown alignment, layout origin, every cooldown bar, both anchor points, attachment sides and docks.
- Single-item imports use a visible result from the filtered list. The Target castbar choice appears only when it can change something.
- Restore point buttons fit below their labels. Closing import review no longer leaves an empty gap.
- Every change is reachable in import review. Related values appear under the setting that controls them. Drafts are preserved and an empty selection applies nothing.
- The receiving module checks selected values before saving. Import review preserves individual font styles, frame overrides and WoW Forever swing timer outlines.
- Import review opens without replacing active editors. Variant editors and profile tools return to their correct positions afterward.
- Oversized exports stop before producing an unusable string. Portable exports include Focus Target and swing timers. Selected frames carry their own castbar extras and associated Boss or Pet settings.
- Keep fonts preserves text sizes, outlines and aura labels. Keep positions respects castbar attachment and screen reference. Unit frame imports preserve startup and minimap preferences. Legacy group names retain their placement through review.
- Raid-only resource marks survive sync and removal of a shared mark. New marks sync with their base values. Undo restores imported sync settings, and reverted values reach linked profiles.

### Variants and recovery

- If recording a layout for your display fails, no empty variant is left behind. A refused reset keeps the active variant. Resource preview guides and animation stay local to each profile.
- Pending specialization changes resume after variant recording. Equipment priorities update after combat. Copied modules clear leftover overrides and list entries.
- Large older backups survive deletion and restoration. Damaged entries cannot be exported or restored. Shortened restore point names preserve accented characters.
- If a profile from a newer version cannot be loaded, MSUF keeps an untouched recovery copy.
- Switching profiles outside the menu preserves inactive status settings and variant positions and sizes.
- Display variants distinguish physical screen widths. Positions stay consistent across resolutions and profile changes. Empty color overrides are removed.
- Sync preserves module and variant edits. Selective imports leave unrelated textures and inherited name colors intact when changing name length.
- A refused switch restores the previous profile, bindings, history and running modules. A failed restore keeps the recovery point.
- Imports no longer apply temporary defaults before you accept. Imported colors and auras update the active profile.
- Migrated variants survive the first shared edit and copying an inactive profile.
- Active variants keep inherited aura tooltips. Saving preserves untouched Suite overrides and resets.
- Switching or replacing a profile requires fresh confirmation, even when the replacement has the same name.
- Copies on the same account retain variants. Variant snapshots preserve the original castbar switches.
- Startup loads the selected profile and recovers from failed loads. Import backups appear immediately under Restore points. Reusing a name no longer brings back deleted variants or cleared aura overrides.
- Resizing preserves import names and drafts. Refreshing another section keeps unsaved variant and sync group choices. Escape restores the previous draft.

### Tooltips and gameplay

- Move Details! windows again in Edit Mode. Docked Dominos bars stay put. Forever reads NSRT nicknames. Duplicate frame warnings also identify X-Perl, Z-Perl and LUI.
- Unit tooltips can now appear normally outside combat and require Alt, Ctrl or Shift during a fight.
- On Retail 12.2, MSUF uses its own unit tooltip. Classic and reminder tooltips close when you leave or hide the frame.
- Fixed conflicts with other addons hiding the same Blizzard frames. Frame moves wait until Blizzard Edit Mode closes.
- Cooldown anchors work even when initially hidden. Attached frames realign when the source or frame height changes.
- With Unit Frames off, MSUF skips the cooldown prompt. The login warning opens the anchor setting on the first click.
- The crosshair updates colors immediately and offers only sizes it can draw. It remembers an out-of-range target. Individual spell choices leave shared defaults intact.
- The totem preview closes when you disable the helper. Dragging follows the visible scale and icons support the full size range.
- The totem preview button shows the available action. Combat notices stay visible and let clicks through. The stutter monitor adapts to a lower steady frame rate.
- Loss of Control alerts keep their scale through profile and skin changes. Restricted icons no longer block the Raid Manager, Priority Frames hotkey or anchor picker.
- Melee choices stay separate by talent group. Frames above and below cooldowns follow player and target height changes.
- Setting or canceling a hover hotkey no longer triggers its normal game action or closes the menu.
- The WoW Forever bridge addon no longer triggers a prompt about ArcUI.
- The crosshair preview uses your chosen color. Totem samples match the live position and frame scale.
- /msuf absorb updates group frames immediately.
- Externally positioned tooltips stay with the frame that opened them.
- Attached Blizzard pet frames and castbars keep the player frame they need. Turning Unit Frames off leaves Blizzard totems in place. Blizzard’s Target frame handles target sounds when in use.
- Boss tooltips show level ?? and classification. Modifier changes apply to open tooltips. The crosshair follows zoom changes and previews without a range spell. Totems follow Player and leave preview when the menu closes.
- Empty and conditionally hidden frames respect module visibility. Older profiles retain disabled borders. Turning off the last group removes its remaining frame shapes.

### Retail, Classic and WoW Forever

- Retail 12.2 handles restricted raid markers, resource values and opacity. Frame and cast samples recover after target changes.
- On WoW Forever, target range updates when you start or stop moving. Refreshing swing bars no longer interrupts those checks.
- MSUF loads on WoW Forever 1.60.2 with version checking enabled. Controller hints use button icons and unit menu bindings work again.
- On Classic, Bar Only shows just the duration bar. Aura samples follow your decimal threshold. Purge appears with the default highlight order.
- On Classic, frame-only indicators stay free of icons. Old stack digits disappear when leaving Number mode. Disabling Dispel leaves Purge active.
- Classic aura tooltips stay on the icon under the pointer. Hover details and inherited timer colors update correctly.
- WoW Forever recognizes Riptide ranks on pets. Classic group samples use the correct spell indicator rows.
- On Classic, Dispellable by group no longer highlights debuffs your group cannot remove.
- WoW Forever player tooltips show the class only once. Classic countdowns and duration bars use the default font color and update while running.
- On Classic, auras placed at the portrait stay there when the portrait is off.
- On Classic, icons and effects follow their layers. Dispel corners light up again. Dispellable by me only marks units you can assist. DoTs follow portrait shape and icon height. Countdown fonts and sizes match your settings.
- Classic respects own-aura sorting by name or expiry and the selected rank priority. Bar Only clears icon decorations and counters. Buff spacing stays in its own row. Imports anchor auras to the new frames.

### Swing timers and gamepad controls

- Right-click the swing timer preview to show or hide its layer controls. Zoom buttons fit translated labels.
- Showing the main hand as a number skips updates for queued attacks. A damaged saved value no longer stops swing bars.
- Titles fit narrow and vertical swing bars. Two-line style names leave room for buttons. Font changes preserve queued attack colors.
- Open and close Priority Frames, Combat Timer and Combat Enter/Leave position popups with a controller. Disabling the Gamepad UI closes its anchor picker.
- /msufgp off restores previous prediction updates. Conflicting lean modes cannot be enabled together.
- Use a controller to open the selected mover directly, answer prompts and return to the menu.
- Restricted Blizzard frames no longer block gamepad anchor selection. Keyboard and gamepad layouts with matching names stay separate. The factory reset prompt stays open until reload.
- Forever previews include combined off-hand swings. Swing labels clear left-aligned timers and compact Focus names leave room for threat. Y moves the selection. Mouse lists close after disabling gamepad mode. The keyboard preserves accents and includes missing Cyrillic letters.

### Translations

- Updated setup, font, portrait, aura, status, size and reset labels, including search terms and missing language pack warnings. Pandemic help explains the refresh window and whole-frame effect.
- Updated all twelve language packs for the editor, search, anchoring, resources, bars, dispels, filters, gradients, commands and recovery.
- Added missing translations for menu opacity, My dots, weapons and targets. The opacity warning matches the color picker.
- When a saved language is unavailable, live text and bindings use the fallback language. Search results are translated before you first visit a page.
- Translated renamed Edit Mode controls, profile names, copy and rename messages, editor tiles, Layers and the preview bar.
- Localized class resource, castbar and aura labels, search headings, action results and help questions.
- The Italian Clear button now describes emptying a field. Corrected more menu, notification and recovery translations.
- Translated the full Boss reset description and the short label for incoming pet heals.
- The shared castbar preview uses translated sample spell names.

### Commands, messages and privacy

- Assign MSUF shortcuts directly in Key bindings. Click and press a key combination. Right-click, Backspace or Delete clears it. MSUF asks before replacing an existing binding.
- Anonymous usage reporting to Wago is off by default. If an older version enabled reporting automatically, MSUF turns it off at login. To opt in, use the menu or /msuf analytics on.
- The version notification and anonymous usage switches explain what they do and identify Wago as the recipient of usage data.
- The welcome message includes the version, website and a Move & resize tip when relevant. Update notices show your version, the newer version and where to update.
- /msuf help groups player commands and points to /msuite help when Suite is loaded. /msuf help all groups developer commands separately.
- Trying to save an existing profile name shows how to load it. The profile list explains how to load a profile or save a new one.
- /msuf recovery list reports how much backup space you use. Deleting one or all backups requires confirmation for that selection.
- Stutter reports compare the slow frame with your usual frame time and point to /msuf stutter report. They tell you if no measured MSUF or Suite code ran during that frame.
- The game menu and minimap open MSUF the same way. The minimap tooltip explains left-click, right-click and Shift-click. Key bindings use the translated MSUF category.
- An open editor reflects changes made with /msuf reset and /msuf absorb.
- /msuf reset, /msuf default, /msuf fullreset and backup restoration allow 30 seconds to confirm. Deleting a profile also requires confirmation.
- Group commands open the requested tab. /msuf reset restores the power text switch. Disabling version messages takes effect on the first attempt.
- Diagnostics recognize registered editors and report the correct hidden-frame defaults. GroupPulse separates measurement runs and excludes internal updates from event totals.

### Performance

- Hidden castbars, resources, portraits and unused aura rows skip updates while focus interrupts and running timers stay current. Classic skips weapon enchant checks when player buffs are off.
- Range fading, prediction, text and resource colors reuse results. Only changed anchors refresh after combat. Inactive Forever raid checks and disabled Mists arena trinkets stop listening for updates.
- Recovery snapshots share repeated data. Search stores fewer duplicate strings. Hidden previews, unchanged gamepad prompts and font edits trigger fewer updates.
- Undo history and backups now share unchanged data. Recovery limits stay the same.
- Search text and translated spell names load as needed. Canceling a search frees temporary data.
- Looks loads the selected preset on demand. Closed color sections and palette buttons wait until needed.
- Hovering over a preview updates only the affected handles. Hidden windows wait until reopened. Previews reuse measurements.
- Health bars, percentages and shield predictions reuse readings from the same update, including decimal raid percentages.
- Disabled reminders, hidden allied bosses and unused AFK timers do less work. An unrelated player going AFK no longer redraws the whole group.
- Channels skip duplicate updates. Unchanged linked profiles stay compressed. Loading screens no longer trigger a full rebuild of every raid frame.
- Turning off self-cast filters or Soul Shard prediction stops their extra event checks. Mana visibility ignores unrelated resource ticks. Unchanged Icicle counts skip repeat updates.
