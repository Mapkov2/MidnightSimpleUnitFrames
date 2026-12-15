-- Auto-generated from CHANGELOG.md by tools/update-addon-changelog.ps1.
-- Edit CHANGELOG.md, then regenerate this file before packaging.
local _, ns = ...
ns = ns or {}
local ExportPublic = ns.ExportPublic or function(name, value)
    _G[name] = value
    return value
end

local data = {
    sourceSha256 = "090DCC9576FC4AED7492D62F758D24FBDAB1BF9B88004B01ADBFC8DC4360ABC7",
    currentVersion = "8.0.0-alpha10",
    historyFromVersion = "6.02",
    previousVersion = "7.0.51",
    rangeLabel = "7.0.51 -> 8.0.0-alpha10",
    _hasEntries = true,
}

local payload = [==[
E	8.0.0-alpha10	2026-12-15	
S	Highlights
L	Move the frame you are editing. Enter Edit Mode from the toolbar or Move on screen to minimize the menu and work on the selected frame or group. The menu returns when you finish, unless you took control of the window or entered combat.
L	Edit anchors directly. Choose what to attach to, the attachment points and the X and Y offsets. Numeric fields accept a decimal point or comma. Align supported frames with the first cooldown row and adjust the global cooldown layout origin.
L	Preview the whole group. While editing one member, a small grid shows how the group grows as you change spacing, row and column limits or raid size.
S	Edit Mode and previews
B	Improved selection and movement for hidden units, overlapping frames, group members and Priority Frames. A click without movement no longer starts a drag. Quick releases, interrupted drags and undo now follow the position you previewed.
B	Adjusted popup placement and scaling near screen edges. Fixed old focus requests reopening the wrong setting after a canceled menu action.
B	Previews follow the selected part after anchor edits and keep the whole castbar in view when selecting its icon, spell name or timer. Manual panning takes priority.
B	Improved the size fields, zoom, selection handles and layer shortcuts. Shift-click switches between moving text together or separately.
B	Group samples refresh after pending font and bar changes. Improved portrait, aura and background previews, including reuse of sample frames and returning from combat.
S	Unit and group editors
B	Updated Frame Defaults and per-frame overrides. The shared bar mode now warns that it resets individual modes. Empty text positions explain why font size is unavailable.
B	Improved detached power text contrast on bright fills and kept text slots aligned when changing bar layout. Detaching a castbar preserves its screen position.
B	Fixed name color swatches mixing local and inherited colors. Party, Raid and Mythic Raid editors use their own palettes, including health, power and dead or offline backgrounds where enabled.
B	The search index uses less memory when it first opens. It now builds the full search text for each setting on demand.
B	Updated status icon navigation and fixed spell indicator settings on first access. Refined aura controls, numeric labels, dropdown backgrounds, editor sections and search results.
B	On Retail, Brewmasters can show Stagger as a percentage of maximum health when the game makes the values available.
S	Setup and profiles
B	With a compatible MSUF Suite installer, preview the selected frame preset before applying it. Returning to setup keeps your selection.
B	Fixed stale profile variant selections after switching profiles. Updated all twelve locales and both search indexes.
E	7.0.51	2026-11-28	
S	Fixes
B	Fixed a thin gap between the health bar texture and the frame outline on rectangular unit frames and in party and raid previews on Retail and WoW Forever.
E	7.0.5	2026-11-28	
S	Highlights
K	3D portraits. Open Unit Frames > Player > Portrait to try them. They're also available on other supported unit frames and party frames. On Retail and WoW Forever, affected portraits switch to 2D automatically during instanced combat. Player and pet portraits can stay in 3D.	uf_player	3D portrait	Player Portrait Render	portrait	menu2.uf_player.unit.portrait.portraitrender	player.portraitRender	menuTab	general	
L	Pixel-perfect alignment. Frame outlines, attached auras, castbars, castbar icons, and class resource pips line up on the physical pixel grid. Options and Edit Mode previews follow the same placement rules.
L	Cast timer. Long casts show >30 while more than 30 seconds remain on supported timer displays, then switch to the countdown.
L	Combat timer. Anchor it to the top-right corner of the chat window and choose plain text or square, round, curly, or angle brackets.
L	Edit Mode pop-ups. When editable elements overlap, click to choose which settings pop-up opens. Hover a choice to highlight its element.
S	Fixes and improvements
B	Fixed missing-health backgrounds at full opacity and cleaned up the first visible pixel along the frame outline. Class resource pips realign after UI scale changes.
B	Fixed rare party layout and portrait issues when joining in combat, and party sorting when names arrive late in a dungeon.
B	Fixed 3D portraits showing the previous target when Blizzard withholds the current target identity. That unit uses its own 2D portrait until the client can display a 3D model.
B	Player castbars attached to the Utility cooldown row match its width and position. Boss castbars retain their saved positions.
B	Aura previews follow in-game spacing and expiry. External defensive auras can use their own icon style and shape.
B	On WoW Forever, improved health and power updates for dependent unit frames and added Riptide ranks to group spell indicators.
B	The Bars page places its Party and Raid samples in the same position as the first live group frame and keeps visible groups in place.
B	Fixed unreadable separators in the Edit Mode movement hint.
B	Updated the Modern Dark preset.
E	7.0.4	2026-11-20	
S	Highlights
K	Aura Lanes and Bars. Icons or bars per buff and debuff lane. Retail and WoW Forever.	uf_player	show as bars	Player Buffs: Show as Bars	auras	menu2.uf_player.auras.unit-workspace.lane.buff.layout.show-as-bars		unitAuraWorkspace	buff_bars	
K	Player castbar Force Off. Hide Blizzard's castbar for Quartz or similar addons.	uf_player	castbar provider	Castbar provider	castbar	menu2.uf_player.unit.castbar.provider	general.castbarPlayerBackend	unitCastbarTab	general	
K	Party frames in raids. Keep your own subgroup visible.	gf_layout	Show Party Frames in Raid	Show Party Frames in Raid	layout_advanced	menu2.gf_layout.group.field.showpartyinraid	gf_party.showPartyInRaid	groupScope	party	
K	Outline Settings gear. Edit individual borders or use All outlines. Supports compatible Suite borders.	opt_bars	bar outline thickness	Frame Outline gear	bars_outline	menu2.opt.bars.global.outline.thickness				
S	Aura Bar Layout options
B	Growth and fill. Four growth directions. Independent fill direction.
B	Combined bars. Buffs first, debuffs next. Shared Buff anchor and growth. Separate filters, sorting and limits.
B	Appearance. Textures, icon position and size, spacing, colors and outlines.
S	Fixes and improvements
B	See New Features. Unread notes are highlighted in the toolbar. Clicking the button takes you to the top of the latest notes, with links to highlighted settings.
B	Player channels. Penance and other casts that transition to channels keep their recipient names and spell ranks where ranks are supported.
B	WoW Forever range fading. Hostile targets recover when the initial range check has no result. Warlocks use the highest known Shadow Bolt rank, with Drain Life as a fallback.
B	Combined aura bars. Dragging joined buff and debuff bars in Edit Mode keeps the preview under the cursor until you release it.
B	Party and raid class colors. Health bars recover their class color after resurrection in instances, including when a frame reaches full health before combat ends.
B	Profiles. Inactive profiles stay compact, and restore points share identical settings to use less memory. Existing profiles retain supported aura-bar appearance options.
B	Options. Settings search uses less memory. Options and Edit Mode previews reflect the selected aura-bar layout and appearance. Choice popups and themed color fields render correctly.
B	Textures. The Blizzard-style unit frame texture is included in MSUF Core.
E	7.0.3	2026-11-18	
S	Highlights
K	PvP countdown. See your remaining PvP flag time next to the Player PvP icon on WoW Forever.	uf_player	show pvp countdown	Show PvP countdown	status_icons	menu2.uf_player.unit.status.pvp.countdown	player.pvpIndicatorCountdownEnabled	unitStatus	statusPvp	
L	Weakened Soul. Track it on WoW Forever under Party/Raid Frames > Auras > Spell Indicators > Choose spell. Similar debuffs and duplicate icons can appear.
K	Player cast recipient. Show who receives your cast, including mouseover casts.	uf_player	target name	Enable	castbar	menu2.uf_player.unit.castbar.show_target_name	general.castbarPlayerShowTargetName	menuTab	spell	
K	Castbar fades. Make castbars fade in and out.	opt_castbar	fade castbars in and out	Fade castbars in and out	castbar_behavior	menu2.opt.castbar.global.behavior.castbar.fade.enabled	general.castbarFadeEnabled			
K	Frame fades. Fade in unit frames as they appear.	uf_target	fade in when shown	Fade in when shown	transparency	menu2.uf_target.unit.transparency.fade_in_on_show	target.fadeInOnShow	unitAlphaTab	combat	
K	Short numbers for Power Text. Choose full or abbreviated resource values.	uf_player	power text short numbers	Short numbers	text	menu2.uf_player.unit.text.power.full_value_short	player.powerFullValueShort	menuTab	power	
S	General
B	Start Setup with your current profile, a preset, or an import.
B	Settings search handles common questions and typos.
B	Show spell ranks on Forever, Classic Era and TBC Anniversary.
B	Set the Player castbar latency color and opacity.
B	Give Party and Raid frames their own appearance fade.
B	Hide the resource bar and text when its resource is unavailable.
B	Edit health text gradient stops from the Fonts shortcut.
B	Copy To Settings makes room for translated labels.
S	Fixes
B	Fixed blank preview portraits and stale Target and Focus portraits.
B	Party frames update when you accept an invite during outdoor combat.
B	Party, Raid and Priority frames keep their positions during instance combat.
B	Reused group frames refresh their text and clear the old absorb value.
B	Group health bars recover their class color after resurrection.
B	Fixed Blizzard player castbar handoff and late channel-stop events.
B	Fixed the AFK timer and corrected Penance tick markers on WoW Forever.
B	Includes the 7.021 fix for Castbars settings and Timer Bar tabs on Classic.
E	7.021	2026-11-15	Classic Menu Hotfix
S	Fixes
B	Fixed a Lua error that could prevent the Castbars settings from opening. Timer bar tabs now open and can be selected on all three Classic clients.
E	7.0.2	2026-11-15	One Year Anniversary Edition
S	Highlights
K	Pet HoTs. Enable Show HoTs on your own pet frame to see supported healing-over-time effects and their remaining duration. Only mine limits the display to your casts.	uf_pet	show hots	Show HoTs for your pet	pet_frames	menu2.uf_pet.unit.pet_frames.hots	pet.petHoTsEnabled			
K	Party pet HoTs. Enable Pet frames under Party/Raid Frames > Layout, then turn on Show HoTs. Icons stay inside the pet frame and leave room for the name.	gf_layout	show hots	Show HoTs for party pets	group_pets	menu2.gf_layout.group.field.petshotsenabled	gf_party.petsHoTsEnabled	groupScope	party	
K	Raid pet HoTs. The Raid layout has its own Show HoTs and Only mine settings.	gf_layout	show hots	Show HoTs for raid pets	group_pets	menu2.gf_layout.group.field.petshotsenabled	gf_raid.petsHoTsEnabled	groupScope	raid	
K	Icon Skins. Choose a shared skin with live previews, adjust opacity and gloss, and set overrides for individual aura and icon types.	icon_skins	skin	Default Icon Skin	icon_skins_default	menu2.icon_skins.icon_skins.default-skin.skin	auras3.shared.iconSkinDefault.styleSkin			
K	Health Gloss. Add an adjustable highlight to filled health bars. Bars > Textures & Gradient shows the effect in the live preview.	opt_bars	health gloss	Health gloss	bars_textures	menu2.opt.bars.global.gloss.health.enabled				
K	Power Gloss. Enable and tune the power-bar highlight independently, with a preview of your current resource.	opt_bars	power gloss	Power gloss	bars_textures	menu2.opt.bars.global.gloss.power.enabled				
K	Timer Bars. The Castbar menu adds separate Breath, Fatigue, Feign Death, Battle Start and Group Countdown tabs with their own placement, textures and text.	opt_castbar	breath timer bar	Open Timer Bars	timer_bars	menu2.opt.castbar.global.timers.breath.enabled	general.castbarTimers.breath.enabled	menuTab	breath	
K	Profile restore points. Save a named copy of your settings, inspect changed values and restore individual settings or an earlier profile state.	profiles	save restore point	Save restore point	workbench_versions	menu2.profile.tools.profiles.version.save				
K	Profile import review. Review changes before applying them. Full exports carry supported aura settings across clients, and older Retail profiles can identify their source so their aura rules survive a round trip.	profiles	review changes	Review changes	profiles_io	menu2.profiles.advanced.import.review				
K	Display layouts. Record frame positions and relative UI scale in a profile variant. Match layouts to screen width and aspect ratio.	profiles	record a layout for this display	Record a layout for this display	workbench_display	menu2.profile.tools.profiles.display.record				
K	Color vision palettes. Preview deuteranopia, protanopia and tritanopia presets before applying changes.	opt_colors	open live color preview	Open live color preview	workbench_accessibility	menu2.profile.tools.profiles.accessibility.preview		colorsPainterCategory	accessibility	
K	Menu sounds. Mute window and navigation sounds in the Misc settings.	opt_misc	mute msuf menu sounds	Mute MSUF menu sounds	misc_menu_behavior	menu2.opt.misc.global.setting.mute.menu.sounds	general.muteMenuSounds			
L	Edit Mode. Move frames individually and step through position and size changes with Undo and Redo. Typed coordinates and dragging have separate undo steps.
S	Changes
B	Raider.IO on unit tooltips. When the tooltip GUID is restricted, Raider.IO can resolve the unit through MSUF while respecting its own tooltip, modifier key, and combat settings.
B	Aura effect previews for groups. Configured icon glows, dispel highlights, icon styles, placement, and layers use the corresponding live rules or preview variants of the same renderer.
B	Auras switch in the basic toolbar. Re-enable aura previews and movers from the basic Edit Mode toolbar.
B	Blizzard Micro Menu and Bags Bar. Changes to orientation, order, or spacing are staged for the relevant layout and applied when confirmed out of combat. The reload dialog can offer pending changes again.
B	Upgrade from 6.5x. 7.0 migrates full profiles with character and specialization assignments and creates an account backup.
B	Blizzard layouts in profile transfer. Full imports and exports can include Blizzard Edit Mode layouts. The external profile API honors the same option.
B	Profile recovery history. Keep rejected profiles and profiles saved by newer builds in a separate recovery history.
B	Aura color previews. The color picker previews color changes as you drag and updates the native container when you commit.
B	Forever Buff Coverage icons. Buff reminders use fixed icons.
B	Separate Druid form settings. Choose resource bar and text visibility independently for Caster, Cat, Bear, and Moonkin Form where the form has a class resource.
B	Larger Forever Swing Timers. Each weapon slot supports widths from 4 to 1,200 and heights from 4 to 400.
B	Forever profile variants. Profiles can switch variants automatically when you change between Gamepad UI and mouse and keyboard mode.
B	Interrupt Ready in Suite. Compatible Suite nameplates use the same castbar texture and color settings as MSUF castbars. They can also use the shared aggro-border setting.
B	Responsive menu layout. Settings pages rearrange when the window is resized, docked, or scaled.
B	Search before opening a page. Find dropdown values, help, and keywords before visiting a settings page.
B	Translations. Expanded translations for menu copy, search breadcrumbs, prompts, and status indicator test mode.
B	Aura preset and layer previews. Updated aura preset names and previews, and made preview layer controls easier to see.
B	Shared rendering and controls. Unit and group frames share text rules. Auras, castbars, class resources, and Edit Mode share rendering or input rules with their previews. Menu controls share apply, copy, reset, history, and search behavior.
B	Addon integration APIs. Compatible addons can use documented interfaces for skins, castbar interrupts, UI settings, and Edit Mode elements.
B	Release validation. All five clients are checked for startup, saved profile formats, settings, search routes, and preview lifecycles.
S	Bug Fixes - Profiles, recovery, and upgrading from 6.5x
B	Forever profile assignments on upgrade. Characters with surnames retain their existing 6.5x character and specialization assignments and automatic switching on first login.
B	Positions and UI scale. When an upgraded layout loads for the first time, MSUF waits for the effective UI scale and active variant to apply. It then records a fresh screen-height reference while preserving saved anchors and offsets.
B	Explicit mana regeneration choices survive migration. Forever profiles keep existing Off settings even when older migration markers are missing.
B	Full imports preserve inherited unit frame settings. Settings without overrides continue to inherit from the shared scope. Explicit values such as false and 0 survive import and reload.
B	Blizzard layouts in partial imports. A selective import preserves your active Blizzard Edit Mode layout unless you select the imported layout changes.
B	Blizzard Edit Mode before reload. The automatic import step applies only layout settings included with that import. If the save fails, pending changes remain available to retry. The confirmation dialog verifies that the expected Blizzard layout is still active.
B	Reload after an import or profile switch. The confirmation button reloads the UI directly from the click. Temporary loading or dialog states no longer swallow the click.
B	First 7.0 login. Open Profiles loads Options when needed, opens the Profiles page, and keeps the active selection. If the page fails to open, the reminder remains available.
B	Import review follows the profile and selected options. Run the review again if the active profile was replaced or the import options changed. Same-name variants with different context or specialization conditions stop the import before saving.
B	Cancelled or invalid imports. MSUF decodes and validates the import string before saving. Existing profiles and assignments are preserved when it rejects an invalid or truncated string.
B	Restore points follow their profiles. Renaming a profile moves its restore points with it. Deleting a profile removes them, so a new profile with the same name starts with its own history.
B	Profile sync and recovery. Synchronization uses the active profile identity and keeps rejected storage data isolated to protect it during sync.
B	Storage validation. Saved masks and affected tables are validated before restoration. If the recovery budget cannot hold a copy, MSUF keeps the original profile and uses a separate working copy for that session.
B	Safe fallback when saving. An empty or damaged account backup prevents compaction. MSUF saves the profile in full if it cannot verify exact reconstruction. Valid V1 and V2 saves remain readable.
S	Bug Fixes - Party, Raid, and Unit Frames
B	Follower Dungeon entry on Retail. Party frame setup can finish when the visual module's threat-event table is unavailable, so names and bars can appear on entry.
B	Open-world roster updates in combat on Retail and Forever. Party and Raid frames update when the roster changes outside instances, including the first party invite while solo. Names and bars appear when members join, and frames refresh names and status when a slot changes owners. Party slots rebuild when you leave and rejoin a group during combat. Protected layout changes apply after combat.
B	Role overlays on reassigned raid slots. A group frame updates its role-based display when a new member takes the slot in combat. For example, an incoming healer gets the correct resource display. Restricted role and group information is handled safely.
B	Status refresh when a unit changes. Text, colors, and status indicators update for the current unit. Group text formatting caches clear on configuration and profile changes and at combat end.
B	Party and Raid aggro at combat end. Aggro borders and corner indicators clear even when threat data still reports the previous combat state.
B	Complete frame setup after a reload in combat. MSUF finishes pending setup once protected changes are available again. This includes hiding replaced Blizzard frames and setting up highlights, interrupt indicators, and external anchors.
B	Frame and anchor retries. Failed frame, position, size, and width updates stay queued. Late anchors apply when available. Text, prediction, and frame reassignment continue when another update fails.
B	Arena preparation. When preparation ends, MSUF clears cached name and health values, including the health percentage, so the frame displays live values.
B	Portraits on Forever. Automatic elite dragons follow the current target and clear for players or when player classification is restricted. NPCs with readable classifications can still show their configured decoration.
S	Bug Fixes - Auras and indicators
B	Frozen native aura containers. Retail and Forever can rebuild stuck containers after an interrupted Blizzard update. This addresses cases such as Target buffs going missing or stale while debuffs keep updating.
B	Unit buffs and dispel or purge detection use separate containers. A failure in dispel or purge detection is isolated from the buff lane for individual unit frames.
B	More reliable native aura button setup. Textures, fonts, and other regions are prepared before registration. Failed initialization is cleaned up, with fallbacks for dispel textures and fonts.
B	Aura color edit cancellation. Cancel, Escape, closing the menu, and entering combat restore the previous colors.
B	Aura settings refresh. Master switches refresh dependent controls right away. Pet aura settings and group aura duration and stack text apply immediately. Style copies and relevant partial imports activate the appropriate custom aura renderer.
B	Copy Aura Style. Style copying includes Custom Container padding.
B	Eating and Drinking on Forever. Restricted aura data no longer interrupts outdoor group frame setup. The status returns on the next readable aura update. Group header scans also skip inaccessible Blizzard widgets.
B	Buff Coverage refresh on Forever. Reminders update when a buff is refreshed or becomes visible again. If bulk aura access is restricted, supported single-spell lookups still pick up readable buffs.
S	Bug Fixes - Castbars, interrupts, and class resources
B	Empowered spells on Midnight. Interrupted or cancelled player casts show failure feedback and clear the stage display regardless of event order. Recognizable interrupts on enemy Empower casts display correctly even when completion data is restricted.
B	Cast transitions and cleanup. When a channel begins, the previous cast can no longer cover it while still being reported. Channel updates and changes to interruptibility follow the active channel. Interrupt Ready indicators clear correctly when a cast ends or a frame is disabled.
B	Boss and Arena castbars. Disabling castbars also hides those drawn from a pool. Scaling and range opacity apply to the active Boss castbars.
B	Independent Focus castbar. Target anchor and size changes affect only Target. Focus retains its own colors and preview sizing, and restores the correct range fade when a cast ends.
B	Global Cooldown. The GCD bar shows the icon and name of the spell that triggered it. Off-GCD spells and spells with unknown or restricted GCD metadata leave an already running bar alone.
B	Penance with Castigation. The channel bar shows the additional tick granted by the talent.
B	Druid resource visibility. Resource bars and outlines follow the current form, and detached marks inherit its visibility.
B	Class resource combat visibility. The display responds immediately to entering and leaving combat. Other players changing specialization no longer refresh your class resources.
B	Mana prediction during channels. A successful, unrelated instant spell leaves the active channel's mana prediction intact.
B	Swing Timer state on Forever. Improved cast and swing tracking. The embedded Off Hand lane follows its visibility setting. Undo and Redo refresh both the live bars and menu preview.
B	Castbar subscribers. Castbar consumers can subscribe or unsubscribe during an update.
S	Bug Fixes - Edit Mode, menus, and previews
B	Pixel-perfect Edit Mode X steps. The plus and minus buttons now move frames across the screen center and in single-pixel steps. Suite movers such as Action Bars and the Minimap show their screen X position at the edges. Existing profile anchors and sizing are preserved.
B	Edit Mode coordinate fields. X/Y inputs are checked for finite values and valid bounds. Escape restores the displayed coordinates, including in group popups. Resizing the displayed group layout preserves its offsets.
B	Cancelled drags and session changes. Cancel, close, and combat entry restore positions, anchors, and session history consistently. Releasing the mouse after a cancelled drag of the combat timer or combat status text leaves the restored layout in place.
B	External Edit Mode integrations. Built-in elements such as Player are protected against external registration conflicts. Edit Mode can open even if an external callback fails. The EllesmereUI opt-out survives reload, and a cancelled EllesmereUI drag that moved an element keeps its Undo entry. Party and Raid selections from Danders route correctly.
B	Menu layout fixes. Corrected Dashboard shortcuts, dropdown scrolling, sticky headers, scope selectors, preview sizing, and window buttons.
B	Search loading state. Closing or cancelling search clears the loading indicator across all search entry points.
B	Exact search results. Results open the correct Absorb tabs, resource marks, status views, and font size settings. Suite search can prepare the right tab even when the caller supplies no explicit target. Supported nameplate options open in their matching scope.
B	Localized font size. Fixed loading the translated Name font size label.
B	Unit frame preview initialization. The preview can open before its scene has drawn for the first time, including when opened in combat.
B	Raid and Mythic Raid previews. Bars, backgrounds, borders, and text stay inside the preview when raid groups are kept separate.
B	Preview placement and layers. Castbars draw on the correct frame layer. Selection, dragging, resizing, auras, and status samples use the displayed regions, including the correct Arena castbar slot.
B	Preview colors and borders. Health text colors, gradients, and backgrounds tied to health use the current sample values. Unit previews show a full health bar when live health is restricted. Portrait borders follow live styling, class, and reaction rules. Classic previews use the correct dispel border for stealable effects.
B	Class resource previews. Detached resources, alternative mana, and Player HP use the live sizing, anchoring, and rendering rules. Hunter samples show the resource for their client.
B	Preview lifecycle and live data. Opening a preview leaves live frame settings alone. Preview scenes are cleaned up when they close.
B	Guided Setup restore points. Guided Setup releases restore points when dismissed or abandoned. Stale points expire after 30 days.
B	Melee range crosshair. Missing or restricted range results are handled safely. The preview uses the same geometry as the live crosshair.
S	Bug Fixes - Colors, copying, and resets
B	Per-frame resource opacity. Opening the color picker for a resource bar or its background edits the selected frame's opacity under Opacity -> Resource Bar. The picker names the frame it affects.
B	Tinted Dark Mode bars. The brightness slider shows the actual brightness of tinted colors and preserves the tint while you drag. This includes the relevant Suite factory profiles.
B	Compact color picker. The brightness bar shows its handle again. The picker distinguishes a background explicitly set to 0% opacity from a color with no saved opacity. Changing only the color preserves the saved opacity.
B	Status and target colors. Status text colors apply to live frames immediately. The Target of Target color picker opens with the saved mode selected. The health gradient strength label matches the corresponding Bars setting.
B	Health text decimals. Older profiles with two legacy settings now use a single setting, so the toggle can turn decimals off again.
B	Interrupt shake and status icons. The interrupt shake toggle shows the default used in the game. Copying status icons carries over the correct settings.
B	Group Copy To. Copying also carries the dependent heal prediction, absorb, texture, outline, highlight, and gradient settings. Each group scope keeps its own enable and Blizzard fallback settings.
B	Copy to All and spell tiles. The confirmation names Arena and Pet Target as well. Spell tiles can be dragged into all intended slots.
B	Integration startup. MapkoSkin connects at login and refreshes on profile switches. External anchors are discovered after login. Other integrations continue to work if a MiniAuras or nickname provider fails. The MSUF button in the WoW Game Menu returns to the right position after Blizzard rearranges the menu.
B	Optional module failures. An error in one optional module no longer prevents subsequent modules from running.
S	Performance
B	More compact SavedVariables. The active profile is saved once in the shared profile store at logout. The V3 format can omit default values at 6,622 defined paths and fill them in on load. Explicit overrides, including false, 0, and empty strings, are preserved along with unknown keys. Values that matched the defaults when saved can follow future default changes. Profiles are fully loaded in game, and export schema 600 remains compatible.
B	Less data to load at startup. WoW loads the language files needed for the game client's locale. Other menu languages are available on demand through the bundled MidnightSimpleUnitFrames_Locales. Options and the in-game changelog load when opened. Classic and Mainline load their respective aura modules.
B	Less work for search and the menu. The compact search index builds FAQ and alias data on demand and releases caches when closed. RC4 further reduced search memory use. Pages, widgets, and previews are reused as you switch views.
B	Fewer repeated updates. Settled aura opacity, portrait models, text layers, and Interrupt Ready geometry require fewer calls to update UI elements. Group status previews reuse existing regions and fixed labels. Login and reload reuse the PvP context when it is unchanged. Zone transitions still refresh it.
B	Over-absorb glow on hostile unit frames. Target, Focus, Boss, and other single unit frames omit the glow while showing an attackable unit, saving one heal prediction read per health update. The absorb bar stays visible. Friendly units and group frames retain the glow.
B	Profile snapshots and previews. Profile snapshots copy less data, and group previews and menu refreshes reuse existing widgets and layout information.
B	Less idle work for resources and timers. The optional Player HP bar caches maximum health until it changes or the unit changes. Timer Bars register events for enabled timers and update their display while a timer is active. Arena trinket events are registered when both Arena Frames and the trinket display are enabled.
B	Forever Swing Timer range checks. The Main Hand and Off Hand share one fallback range check while it is needed.
B	Gamepad on Forever. Turning off the Gamepad UI stops regular polling after cleanup. Turning it back on resumes polling.
B	Native aura containers. Visually unchanged style settings reuse the existing native container.
B	Specialization changes. Group related class resource updates into one refresh when you change specialization.
B	Menu resizing. Repeated resizing reuses the existing page containers.
B	Incremental settings search. All search entry points build the index in small steps.
B	In-game changelog. Reopening the same release reuses its existing view.
B	SavedVariables size example. In the documented offline test, one Forever profile entry took 23,984 bytes, down from 195,663 bytes.
E	7.0.1	2026-11-14	One Year Anniversary Edition
S	Highlights
K	Pet HoTs. Enable Show HoTs on your own pet frame to see supported healing-over-time effects and their remaining duration. Only mine limits the display to your casts.	uf_pet	show hots	Show HoTs for your pet	pet_frames	menu2.uf_pet.unit.pet_frames.hots	pet.petHoTsEnabled			
K	Party pet HoTs. Enable Pet frames under Party/Raid Frames > Layout, then turn on Show HoTs. Icons stay inside the pet frame and leave room for the name.	gf_layout	show hots	Show HoTs for party pets	group_pets	menu2.gf_layout.group.field.petshotsenabled	gf_party.petsHoTsEnabled	groupScope	party	
K	Raid pet HoTs. The Raid layout has its own Show HoTs and Only mine settings.	gf_layout	show hots	Show HoTs for raid pets	group_pets	menu2.gf_layout.group.field.petshotsenabled	gf_raid.petsHoTsEnabled	groupScope	raid	
K	Icon Skins. Choose a shared skin with live previews, adjust opacity and gloss, and set overrides for individual aura and icon types.	icon_skins	skin	Default Icon Skin	icon_skins_default	menu2.icon_skins.icon_skins.default-skin.skin	auras3.shared.iconSkinDefault.styleSkin			
K	Health Gloss. Add an adjustable highlight to filled health bars. Bars > Textures & Gradient shows the effect in the live preview.	opt_bars	health gloss	Health gloss	bars_textures	menu2.opt.bars.global.gloss.health.enabled				
K	Power Gloss. Enable and tune the power-bar highlight independently, with a preview of your current resource.	opt_bars	power gloss	Power gloss	bars_textures	menu2.opt.bars.global.gloss.power.enabled				
K	Timer Bars. The Castbar menu adds separate Breath, Fatigue, Feign Death, Battle Start and Group Countdown tabs with their own placement, textures and text.	opt_castbar	breath timer bar	Open Timer Bars	timer_bars	menu2.opt.castbar.global.timers.breath.enabled	general.castbarTimers.breath.enabled	menuTab	breath	
K	Profile restore points. Save a named copy of your settings, inspect changed values and restore individual settings or an earlier profile state.	profiles	save restore point	Save restore point	workbench_versions	menu2.profile.tools.profiles.version.save				
K	Profile import review. Review changes before applying them. Full exports carry supported aura settings across clients, and older Retail profiles can identify their source so their aura rules survive a round trip.	profiles	review changes	Review changes	profiles_io	menu2.profiles.advanced.import.review				
K	Display layouts. Record frame positions and relative UI scale in a profile variant. Match layouts to screen width and aspect ratio.	profiles	record a layout for this display	Record a layout for this display	workbench_display	menu2.profile.tools.profiles.display.record				
K	Color vision palettes. Preview deuteranopia, protanopia and tritanopia presets before applying changes.	opt_colors	open live color preview	Open live color preview	workbench_accessibility	menu2.profile.tools.profiles.accessibility.preview		colorsPainterCategory	accessibility	
K	Menu sounds. Mute window and navigation sounds in the Misc settings.	opt_misc	mute msuf menu sounds	Mute MSUF menu sounds	misc_menu_behavior	menu2.opt.misc.global.setting.mute.menu.sounds	general.muteMenuSounds			
L	Edit Mode. Move frames individually and step through position and size changes with Undo and Redo. Typed coordinates and dragging have separate undo steps.
S	Changes
B	Raider.IO on unit tooltips. When the tooltip GUID is restricted, Raider.IO can resolve the unit through MSUF while respecting its own tooltip, modifier key, and combat settings.
B	Aura effect previews for groups. Configured icon glows, dispel highlights, icon styles, placement, and layers use the corresponding live rules or preview variants of the same renderer.
B	Auras switch in the basic toolbar. Re-enable aura previews and movers from the basic Edit Mode toolbar.
B	Blizzard Micro Menu and Bags Bar. Changes to orientation, order, or spacing are staged for the relevant layout and applied when confirmed out of combat. The reload dialog can offer pending changes again.
B	Upgrade from 6.5x. 7.0 migrates full profiles with character and specialization assignments and creates an account backup.
B	Blizzard layouts in profile transfer. Full imports and exports can include Blizzard Edit Mode layouts. The external profile API honors the same option.
B	Profile recovery history. Keep rejected profiles and profiles saved by newer builds in a separate recovery history.
B	Aura color previews. The color picker previews color changes as you drag and updates the native container when you commit.
B	Forever Buff Coverage icons. Buff reminders use fixed icons.
B	Separate Druid form settings. Choose resource bar and text visibility independently for Caster, Cat, Bear, and Moonkin Form where the form has a class resource.
B	Larger Forever Swing Timers. Each weapon slot supports widths from 4 to 1,200 and heights from 4 to 400.
B	Forever profile variants. Profiles can switch variants automatically when you change between Gamepad UI and mouse and keyboard mode.
B	Interrupt Ready in Suite. Compatible Suite nameplates use the same castbar texture and color settings as MSUF castbars. They can also use the shared aggro-border setting.
B	Responsive menu layout. Settings pages rearrange when the window is resized, docked, or scaled.
B	Search before opening a page. Find dropdown values, help, and keywords before visiting a settings page.
B	Translations. Expanded translations for menu copy, search breadcrumbs, prompts, and status indicator test mode.
B	Aura preset and layer previews. Updated aura preset names and previews, and made preview layer controls easier to see.
B	Shared rendering and controls. Unit and group frames share text rules. Auras, castbars, class resources, and Edit Mode share rendering or input rules with their previews. Menu controls share apply, copy, reset, history, and search behavior.
B	Addon integration APIs. Compatible addons can use documented interfaces for skins, castbar interrupts, UI settings, and Edit Mode elements.
B	Release validation. All five clients are checked for startup, saved profile formats, settings, search routes, and preview lifecycles.
S	Bug Fixes - Profiles, recovery, and upgrading from 6.5x
B	Forever profile assignments on upgrade. Characters with surnames retain their existing 6.5x character and specialization assignments and automatic switching on first login.
B	Positions and UI scale. When an upgraded layout loads for the first time, MSUF waits for the effective UI scale and active variant to apply. It then records a fresh screen-height reference while preserving saved anchors and offsets.
B	Explicit mana regeneration choices survive migration. Forever profiles keep existing Off settings even when older migration markers are missing.
B	Full imports preserve inherited unit frame settings. Settings without overrides continue to inherit from the shared scope. Explicit values such as false and 0 survive import and reload.
B	Blizzard layouts in partial imports. A selective import preserves your active Blizzard Edit Mode layout unless you select the imported layout changes.
B	Blizzard Edit Mode before reload. The automatic import step applies only layout settings included with that import. If the save fails, pending changes remain available to retry. The confirmation dialog verifies that the expected Blizzard layout is still active.
B	Reload after an import or profile switch. The confirmation button reloads the UI directly from the click. Temporary loading or dialog states no longer swallow the click.
B	First 7.0 login. Open Profiles loads Options when needed, opens the Profiles page, and keeps the active selection. If the page fails to open, the reminder remains available.
B	Import review follows the profile and selected options. Run the review again if the active profile was replaced or the import options changed. Same-name variants with different context or specialization conditions stop the import before saving.
B	Cancelled or invalid imports. MSUF decodes and validates the import string before saving. Existing profiles and assignments are preserved when it rejects an invalid or truncated string.
B	Restore points follow their profiles. Renaming a profile moves its restore points with it. Deleting a profile removes them, so a new profile with the same name starts with its own history.
B	Profile sync and recovery. Synchronization uses the active profile identity and keeps rejected storage data isolated to protect it during sync.
B	Storage validation. Saved masks and affected tables are validated before restoration. If the recovery budget cannot hold a copy, MSUF keeps the original profile and uses a separate working copy for that session.
B	Safe fallback when saving. An empty or damaged account backup prevents compaction. MSUF saves the profile in full if it cannot verify exact reconstruction. Valid V1 and V2 saves remain readable.
S	Bug Fixes - Party, Raid, and Unit Frames
B	Follower Dungeon entry on Retail. Party frame setup can finish when the visual module's threat-event table is unavailable, so names and bars can appear on entry.
B	Open-world roster updates in combat on Retail and Forever. Party and Raid frames update when the roster changes outside instances, including the first party invite while solo. Names and bars appear when members join, and frames refresh names and status when a slot changes owners. Party slots rebuild when you leave and rejoin a group during combat. Protected layout changes apply after combat.
B	Role overlays on reassigned raid slots. A group frame updates its role-based display when a new member takes the slot in combat. For example, an incoming healer gets the correct resource display. Restricted role and group information is handled safely.
B	Status refresh when a unit changes. Text, colors, and status indicators update for the current unit. Group text formatting caches clear on configuration and profile changes and at combat end.
B	Party and Raid aggro at combat end. Aggro borders and corner indicators clear even when threat data still reports the previous combat state.
B	Complete frame setup after a reload in combat. MSUF finishes pending setup once protected changes are available again. This includes hiding replaced Blizzard frames and setting up highlights, interrupt indicators, and external anchors.
B	Frame and anchor retries. Failed frame, position, size, and width updates stay queued. Late anchors apply when available. Text, prediction, and frame reassignment continue when another update fails.
B	Arena preparation. When preparation ends, MSUF clears cached name and health values, including the health percentage, so the frame displays live values.
B	Portraits on Forever. Automatic elite dragons follow the current target and clear for players or when player classification is restricted. NPCs with readable classifications can still show their configured decoration.
S	Bug Fixes - Auras and indicators
B	Frozen native aura containers. Retail and Forever can rebuild stuck containers after an interrupted Blizzard update. This addresses cases such as Target buffs going missing or stale while debuffs keep updating.
B	Unit buffs and dispel or purge detection use separate containers. A failure in dispel or purge detection is isolated from the buff lane for individual unit frames.
B	More reliable native aura button setup. Textures, fonts, and other regions are prepared before registration. Failed initialization is cleaned up, with fallbacks for dispel textures and fonts.
B	Aura color edit cancellation. Cancel, Escape, closing the menu, and entering combat restore the previous colors.
B	Aura settings refresh. Master switches refresh dependent controls right away. Pet aura settings and group aura duration and stack text apply immediately. Style copies and relevant partial imports activate the appropriate custom aura renderer.
B	Copy Aura Style. Style copying includes Custom Container padding.
B	Eating and Drinking on Forever. Restricted aura data no longer interrupts outdoor group frame setup. The status returns on the next readable aura update. Group header scans also skip inaccessible Blizzard widgets.
B	Buff Coverage refresh on Forever. Reminders update when a buff is refreshed or becomes visible again. If bulk aura access is restricted, supported single-spell lookups still pick up readable buffs.
S	Bug Fixes - Castbars, interrupts, and class resources
B	Empowered spells on Midnight. Interrupted or cancelled player casts show failure feedback and clear the stage display regardless of event order. Recognizable interrupts on enemy Empower casts display correctly even when completion data is restricted.
B	Cast transitions and cleanup. When a channel begins, the previous cast can no longer cover it while still being reported. Channel updates and changes to interruptibility follow the active channel. Interrupt Ready indicators clear correctly when a cast ends or a frame is disabled.
B	Boss and Arena castbars. Disabling castbars also hides those drawn from a pool. Scaling and range opacity apply to the active Boss castbars.
B	Independent Focus castbar. Target anchor and size changes affect only Target. Focus retains its own colors and preview sizing, and restores the correct range fade when a cast ends.
B	Global Cooldown. The GCD bar shows the icon and name of the spell that triggered it. Off-GCD spells and spells with unknown or restricted GCD metadata leave an already running bar alone.
B	Penance with Castigation. The channel bar shows the additional tick granted by the talent.
B	Druid resource visibility. Resource bars and outlines follow the current form, and detached marks inherit its visibility.
B	Class resource combat visibility. The display responds immediately to entering and leaving combat. Other players changing specialization no longer refresh your class resources.
B	Mana prediction during channels. A successful, unrelated instant spell leaves the active channel's mana prediction intact.
B	Swing Timer state on Forever. Improved cast and swing tracking. The embedded Off Hand lane follows its visibility setting. Undo and Redo refresh both the live bars and menu preview.
B	Castbar subscribers. Castbar consumers can subscribe or unsubscribe during an update.
S	Bug Fixes - Edit Mode, menus, and previews
B	Edit Mode coordinate fields. X/Y inputs are checked for finite values and valid bounds. Escape restores the displayed coordinates, including in group popups. Resizing the displayed group layout preserves its offsets.
B	Cancelled drags and session changes. Cancel, close, and combat entry restore positions, anchors, and session history consistently. Releasing the mouse after a cancelled drag of the combat timer or combat status text leaves the restored layout in place.
B	External Edit Mode integrations. Built-in elements such as Player are protected against external registration conflicts. Edit Mode can open even if an external callback fails. The EllesmereUI opt-out survives reload, and a cancelled EllesmereUI drag that moved an element keeps its Undo entry. Party and Raid selections from Danders route correctly.
B	Menu layout fixes. Corrected Dashboard shortcuts, dropdown scrolling, sticky headers, scope selectors, preview sizing, and window buttons.
B	Search loading state. Closing or cancelling search clears the loading indicator across all search entry points.
B	Exact search results. Results open the correct Absorb tabs, resource marks, status views, and font size settings. Suite search can prepare the right tab even when the caller supplies no explicit target. Supported nameplate options open in their matching scope.
B	Localized font size. Fixed loading the translated Name font size label.
B	Unit frame preview initialization. The preview can open before its scene has drawn for the first time, including when opened in combat.
B	Raid and Mythic Raid previews. Bars, backgrounds, borders, and text stay inside the preview when raid groups are kept separate.
B	Preview placement and layers. Castbars draw on the correct frame layer. Selection, dragging, resizing, auras, and status samples use the displayed regions, including the correct Arena castbar slot.
B	Preview colors and borders. Health text colors, gradients, and backgrounds tied to health use the current sample values. Unit previews show a full health bar when live health is restricted. Portrait borders follow live styling, class, and reaction rules. Classic previews use the correct dispel border for stealable effects.
B	Class resource previews. Detached resources, alternative mana, and Player HP use the live sizing, anchoring, and rendering rules. Hunter samples show the resource for their client.
B	Preview lifecycle and live data. Opening a preview leaves live frame settings alone. Preview scenes are cleaned up when they close.
B	Guided Setup restore points. Guided Setup releases restore points when dismissed or abandoned. Stale points expire after 30 days.
B	Melee range crosshair. Missing or restricted range results are handled safely. The preview uses the same geometry as the live crosshair.
S	Bug Fixes - Colors, copying, and resets
B	Per-frame resource opacity. Opening the color picker for a resource bar or its background edits the selected frame's opacity under Opacity -> Resource Bar. The picker names the frame it affects.
B	Tinted Dark Mode bars. The brightness slider shows the actual brightness of tinted colors and preserves the tint while you drag. This includes the relevant Suite factory profiles.
B	Compact color picker. The brightness bar shows its handle again. The picker distinguishes a background explicitly set to 0% opacity from a color with no saved opacity. Changing only the color preserves the saved opacity.
B	Status and target colors. Status text colors apply to live frames immediately. The Target of Target color picker opens with the saved mode selected. The health gradient strength label matches the corresponding Bars setting.
B	Health text decimals. Older profiles with two legacy settings now use a single setting, so the toggle can turn decimals off again.
B	Interrupt shake and status icons. The interrupt shake toggle shows the default used in the game. Copying status icons carries over the correct settings.
B	Group Copy To. Copying also carries the dependent heal prediction, absorb, texture, outline, highlight, and gradient settings. Each group scope keeps its own enable and Blizzard fallback settings.
B	Copy to All and spell tiles. The confirmation names Arena and Pet Target as well. Spell tiles can be dragged into all intended slots.
B	Integration startup. MapkoSkin connects at login and refreshes on profile switches. External anchors are discovered after login. Other integrations continue to work if a MiniAuras or nickname provider fails. The MSUF button in the WoW Game Menu returns to the right position after Blizzard rearranges the menu.
B	Optional module failures. An error in one optional module no longer prevents subsequent modules from running.
S	Performance
B	More compact SavedVariables. The active profile is saved once in the shared profile store at logout. The V3 format can omit default values at 6,622 defined paths and fill them in on load. Explicit overrides, including false, 0, and empty strings, are preserved along with unknown keys. Values that matched the defaults when saved can follow future default changes. Profiles are fully loaded in game, and export schema 600 remains compatible.
B	Less data to load at startup. WoW loads the language files needed for the game client's locale. Other menu languages are available on demand through the bundled MidnightSimpleUnitFrames_Locales. Options and the in-game changelog load when opened. Classic and Mainline load their respective aura modules.
B	Less work for search and the menu. The compact search index builds FAQ and alias data on demand and releases caches when closed. RC4 further reduced search memory use. Pages, widgets, and previews are reused as you switch views.
B	Fewer repeated updates. Settled aura opacity, portrait models, text layers, and Interrupt Ready geometry require fewer calls to update UI elements. Group status previews reuse existing regions and fixed labels. Login and reload reuse the PvP context when it is unchanged. Zone transitions still refresh it.
B	Over-absorb glow on hostile unit frames. Target, Focus, Boss, and other single unit frames omit the glow while showing an attackable unit, saving one heal prediction read per health update. The absorb bar stays visible. Friendly units and group frames retain the glow.
B	Profile snapshots and previews. Profile snapshots copy less data, and group previews and menu refreshes reuse existing widgets and layout information.
B	Less idle work for resources and timers. The optional Player HP bar caches maximum health until it changes or the unit changes. Timer Bars register events for enabled timers and update their display while a timer is active. Arena trinket events are registered when both Arena Frames and the trinket display are enabled.
B	Forever Swing Timer range checks. The Main Hand and Off Hand share one fallback range check while it is needed.
B	Gamepad on Forever. Turning off the Gamepad UI stops regular polling after cleanup. Turning it back on resumes polling.
B	Native aura containers. Visually unchanged style settings reuse the existing native container.
B	Specialization changes. Group related class resource updates into one refresh when you change specialization.
B	Menu resizing. Repeated resizing reuses the existing page containers.
B	Incremental settings search. All search entry points build the index in small steps.
B	In-game changelog. Reopening the same release reuses its existing view.
B	SavedVariables size example. In the documented offline test, one Forever profile entry took 23,984 bytes, down from 195,663 bytes.
E	6.510	2026-11-07	
S	Highlights
L	Party, Raid and Mythic Raid frames can each use their own health gradient and bar background. Configure the gradient stops, background color mode and whether the background fills the bar or only shows missing health.
L	WoW Forever swing timers now show draggable bars in Edit Mode. The options preview lets you inspect individual layers, jump to their settings, and see the out-of-range color and opacity for each weapon slot.
K	Menu appearance presets now apply to the MSUF menu when MapkoSkin is installed. Pick MapkoSkin from the same list to switch back to its look.	opt_misc	menu appearance preset	Menu appearance preset	misc_menu_behavior	menu2.opt.misc.global.setting.menu.appearance.preset	general.menuAppearancePreset			
S	Fixes and polish
L	Fixed health bars retaining the old texture after switching away from the Blizzard preset.
K	Choosing the global health bar color mode now clears preset overrides on individual unit frames, so the chosen mode takes effect immediately.	opt_colors	bar mode	Bar mode	colors_appearance	menu2.opt.colors.advanced.appearance.bar.mode	general.barMode	colorsPainterCategory	unit	
L	The compact color picker now shows opacity for colors that support it, so you can restore a tint saved at 0% opacity.
L	Improved the Class Resources preview for alternative mana and player health colors. Refined selected tabs, sidebar markers and window buttons, and made section actions appear when you hover over or focus the header.
E	6.50	2026-10-13	
S	Highlights
K	MSUF 6.50 completes the 6.5 line. It brings 104 new features and changes, 103 bug fixes and 20 performance improvements, including Arena Frames, Pet Target, Slanted Frames and Cosmetic Texture Layers. On WoW 12.1.5 the login greeting sums this up; turn it off under Global > Misc > Show welcome message.	opt_misc	show welcome message	Show welcome message	misc_startup	menu2.opt.misc.global.setting.show.welcome.message	general.showWelcomeMessage			
K	Arena Frames: dedicated opponent frames with their own castbars, auras, settings and Edit Mode movers, including preparation, stealth and trinket states. Midnight supports three opponents; TBC and Mists support five.	uf_arena	arena frames enable	Arena Frames	frame_basics	menu2.uf_arena.unit.basics.enabled	arena.enabled			
K	Pet Target: a separate frame for your pet's target, with independent styling, settings, preview and placement.	uf_pettarget	pet target enable	Pet Target	frame_basics	menu2.uf_pettarget.unit.basics.enabled	pettarget.enabled			
K	Pet Auras: configurable buff and debuff lanes directly on the Pet frame, plus client-supported Pet XP and Pet Happiness.	uf_pet	pet buff aura visible	Pet buff visibility	auras	menu2.uf_pet.auras.unit-workspace.lane.buff.layout.visible	auras3.pet.buff.visible			
K	Slanted Frames: angular shapes for supported Unit and Group Frames, Power bars, castbars and Class Resources. True Outline and Texture borders now follow both Slanted and Rounded edges, keep the selected outline color, and each frame scope can use its own cut direction.	opt_bars	enable slanted bars	Enable slanted bars	bars_slanted	menu2.opt.bars.global.slanted.enabled	bars.slantedBarsEnabled			
K	Cosmetic Texture Layering: decorate each Unit Frame with up to three independent texture layers. Choose textures or supported Blizzard artwork and adjust placement, size, opacity, colors, crop and mirroring, with matching previews.	uf_player	enable texture layer	Enable Texture Layer	texture_layer	menu2.uf_player.unit.texture_layer.enabled	player.texLayerEnabled	unitTextureLayer	1_setup	
L	Unified client support: one source for Midnight, Classic Era, TBC, Mists and WoW Forever, with client-appropriate settings and runtime behavior.
S	Group layouts and organisation
K	Name strips: give group names a separate strip above the health bar, with adjustable height, color and opacity.	gf_layout	name strip above health bar	Show names on a strip above the health bar	name_bar	menu2.gf_layout.group.field.namebarenabled	gf_party.nameBarEnabled	groupScope	party	
K	Member target frames: display group members' targets in a separate block, with independent position and dimensions and an option to include your own target.	gf_layout	member target frames	Member targets	party_targets	menu2.gf_layout.group.field.targetsenabled	gf_party.targetsEnabled	groupScope	party	
K	Group Pet frames: use a separate pet block with its own position, dimensions, columns, text size and pet-count limit.	gf_layout	group pet frames	Pet frames	group_pets	menu2.gf_layout.group.field.petsenabled	gf_raid.petsEnabled	groupScope	raid	
K	Healer mana rows: show a separate mana row for members with the assigned Healer role, with independent placement, size, amount text and text color.	gf_layout	healer mana bars	Healer mana bars	healer_mana	menu2.gf_layout.group.field.healermanaenabled	gf_raid.healerManaEnabled	groupScope	raid	
K	Allied boss frames: display dedicated friendly-boss frames on clients with boss units, optionally restricted to players with the assigned Healer role.	gf_layout	allied boss frames	Allied boss frames	friendly_bosses	menu2.gf_layout.group.field.friendlybossenabled	gf_party.friendlyBossEnabled	groupScope	party	
K	Raid-size layouts: choose manual or group-size scaling and separate width, height, growth, scale and optional position for 1-10, 11-20, 21-25 and 26+ players. Base dimensions remain the fallback.	gf_layout	raid size overrides	Use raid size overrides	scaling	menu2.gf_layout.group.field.layouttiersenabled	gf_raid.layoutTiersEnabled	groupScope	raid	
K	Scale related visuals: indicators, aura icons and tracked buffs can independently scale with frame dimensions. Hidden groups can be excluded from the size calculation.	gf_layout	scale indicators with frame dimensions	Scale indicators with frame dimensions	scaling	menu2.gf_layout.group.field.autoscaleindicatorsonresize	gf_raid.autoScaleIndicatorsOnResize	groupScope	raid	
K	Class priority sorting: drag classes into a preferred order within the configured group and role order. Eligible raid role layouts can sort names alphabetically within roles.	gf_layout	class priority sorting	Use class priority	sorting	menu2.gf_layout.group.field.sortclasspriority	gf_raid.sortClassPriority	groupScope	raid	
K	Raid-wide role sorting: the unified line includes sorting tanks, healers and damage dealers across the whole raid, including supported preserved-group layouts.	gf_layout	sort roles across entire raid	Sort roles across entire raid	sorting	menu2.gf_layout.group.field.sortrolesacrossraid	gf_raid.sortRolesAcrossRaid	groupScope	raid	
K	Small-raid organisation: use Party layout for raids of up to five players, center solo layouts, collapse empty preserved groups and hide groups 5-8 in supported Mythic raids.	gf_layout	party layout small raids	Use Party layout for raids up to 5 players	layout_advanced	menu2.gf_layout.group.field.smallraidasparty	gf_party.smallRaidAsParty	groupScope	party	
K	Header switches: Name strip, Member targets, Pet frames, Allied boss frames, Healer mana bars and Forever Buff coverage can be toggled while their accordion is closed.	gf_layout	healer mana bars	Healer mana bars	healer_mana	menu2.gf_layout.group.field.healermanaenabled	gf_raid.healerManaEnabled	groupScope	raid	
K	Healer mana colors: text color lives under Colors > Group > Healer mana bars and remains available through the section's three-dot shortcut. Existing values are retained, and edits follow the shared Party, Raid and Mythic Raid color behavior.	opt_colors	healer mana text color	Healer mana text color	colors_group_frames_healer_mana	menu2.opt.colors.advanced.group.frame.healer.mana.text.color	gf_party.healerManaTextR			
K	Threat percentage: Classic Era, TBC and Forever can show Threat % on supported Target, Focus, Boss, Party and Raid frames; 100% means you have aggro. Group values use your current target. Placement, size, background and low/medium/high colors are adjustable. Party starts enabled in the supplied defaults; Raid is opt-in.	uf_target	target threat percent	Threat %	status_icons	menu2.uf_target.unit.status.selected.enabled	target.showThreatIndicator	unitStatus	statusThreat	
K	Group level text: Party and Raid can show optional level text with difficulty coloring; it starts disabled.	gf_indicators	group level text	Level Text	sicons	menu2.gf_indicators.group.status.selected.enabled	gf_party.levelText	groupStatus	party_levelText	
S	Unit frames and status information
K	Pet Target: a complete independent Unit Frame with its own controls, defaults, preview and placement.	uf_pettarget	pet target enable	Pet Target	frame_basics	menu2.uf_pettarget.unit.basics.enabled	pettarget.enabled			
K	Pet information: configurable buffs and debuffs, client-gated XP and Pet Happiness. Forever uses Blizzard's three happiness atlases when available.	uf_pet	pet happiness	Pet Happiness	status_icons	menu2.uf_pet.unit.status.selected.enabled	pet.showPetHappinessIndicator	unitStatus	statusPetHappiness	
K	Difficulty-colored levels: configurable red, orange, white, green and gray bands identify relative difficulty, including unknown levels. Existing per-frame level colors are retained where already selected.	uf_target	level difficulty colors	Level Difficulty Colors	status_icons	menu2.uf_target.unit.status.level.difficulty_color	target.levelIndicatorDifficultyColor			
K	Round level badge: an optional gold-rimmed badge follows the level indicator's position, size and layer, using native artwork or a bundled fallback.	uf_player	round level badge	Round Level Badge	status_icons	menu2.uf_player.unit.status.level.forever_badge	player.levelIndicatorForeverBadge	unitStatus	level	
K	Tagged mobs: optionally gray names and applicable health-bar colors for mobs tagged by another player.	opt_colors	gray out mobs tagged by others	Gray out mobs tagged by others	colors_unit	menu2.opt.colors.advanced.npc.tap.denied.gray	general.tapDeniedGray			
K	Classic load conditions: expose No target and Out of combat and no target where supported.	uf_player	hide no target load condition	No target	load_conditions	menu2.uf_player.unit.load_condition.loadcondhidenotarget	player.loadCondHideNoTarget			
K	Forever names: choose full character name, first name or surname through the Fonts page where the name is readable.	opt_fonts	character names first name surname	Character names (all frames)	fonts_name_shortening	menu2.opt.fonts.global.name.shortening.character.name.parts	general.characterNameParts			
K	Incoming-heal prediction: supported Classic clients can opt into prediction from all healers; player-only prediction remains the default.	opt_bars	include healing from others	Include healing from others	bars_absorb	menu2.opt.bars.global.absorb.heal.prediction.all.healers	general.healPredAllHealers	barsScope	shared	
K	Health and prediction appearance: the unified line includes independent Full bar or Missing health only backgrounds, configurable color sources and Keep Absorbs + Prediction Visible.	opt_colors	background fill missing health only	Background Fill	colors_background	menu2.opt.colors.advanced.background.fill.mode	general.barBgFillMode			
K	Text visibility: the unified line retains independent Name, Health and Power mouseover visibility with fade timing, and injured-only Unit Frame visibility.	uf_player	name text mouseover	Only show on mouseover	text	menu2.uf_player.unit.text.name.mouseover	player.nameTextMouseover			
S	Shapes, borders, portraits and artwork
K	Slanted scopes: configure Unit Frames, Group Frames, Power bars, castbars, Class Resources and mouseover surfaces with matching previews.	opt_bars	slanted unit frames	Unit frames	bars_slanted	menu2.opt.bars.global.slanted.units	bars.slantedUnitFrames			
K	Rounded fallback: turning off Slanted restores the active Rounded fallback without discarding saved frame styles, including imported profiles.	opt_bars	rounded frame texture	Rounded frame texture	bars_rounded	menu2.opt.bars.global.rounded.rounded.frames.enabled	bars.roundedFramesEnabled			
K	Styled shaped borders: True Outline and Texture borders follow rounded corners and slanted edges on Unit and Group Frames, with matching style, color and thickness in previews. Configure them under Bars > Frame Outline.	opt_bars	frame outline style	Outline style	bars_outline	menu2.opt.bars.global.outline.texture	bars.barOutlineTexture	barsScope	shared	
K	Frame-shape controls: configure shapes through Bars. The duplicate shape picker in each unit's Frame Basics section has been removed.	opt_bars	rounded frame texture	Rounded frame texture	bars_rounded	menu2.opt.bars.global.rounded.rounded.frames.enabled	bars.roundedFramesEnabled			
K	Per-frame cut direction: Slanted Unit, Group and castbar scopes can follow the shared cut direction or use their own. Bars, castbar and group previews show the chosen cut.	opt_bars	cut direction	Cut direction	bars_slanted	menu2.opt.bars.global.slanted.direction	bars.slantedBarDirection			
K	Outline colors across shapes: Texture and True Outline borders use the selected outline color on square, rounded and slanted frames, while active highlights keep their own colors. Set the shared color under Colors > Bar & Prediction Colors > Bar Outline Color.	opt_colors	bar outline color	Bar Outline Color	colors_bar_colors	menu2.opt.colors.advanced.bar.outline.color	general.barOutlineColor			
K	Texture Layer strata: layers always draw at their Unit Frame's strata. The ineffective strata choice was replaced by an explanation in the layer settings.	uf_player	texture layer layer	Layer (0-30)	texture_layer	menu2.uf_player.unit.texture_layer.level	player.texLayerLevel	unitTextureLayer	1_advanced	
K	Cosmetic Texture Layers: up to three decoration slots per Unit Frame, with independent textures, geometry, opacity and layering. Crop, mirror, class-color and health-gradient options support decorative accents, with optional target/combat conditions and matching previews.	uf_player	enable texture layer	Enable Texture Layer	texture_layer	menu2.uf_player.unit.texture_layer.enabled	player.texLayerEnabled	unitTextureLayer	1_setup	
K	Portrait dragons: Blizzard-style portraits offer elite, rare and boss decorations, with additional placement, size and layering choices.	uf_target	elite rare dragon portrait	Elite and rare dragon	portrait	menu2.uf_target.unit.portrait.portraitblizzardelite	target.portraitBlizzardElite	unitPortraitTab	border	
K	Portrait connector and rim: add the bottom-right gold connector and suppress a duplicate standalone rim when complete Blizzard frame artwork already includes one.	uf_player	portrait gold corner connector	Gold corner connector	portrait	menu2.uf_player.unit.portrait.portraitblizzardcorner	player.portraitBlizzardCorner	unitPortraitTab	border	
K	Portrait adjustments: zoom, left-to-right flip, inset-shadow strength and corner direction, with matching per-unit previews.	uf_player	portrait zoom	Portrait zoom	portrait	menu2.uf_player.unit.portrait.portraitzoom	player.portraitZoom			
L	Temporary portrait preview: preview classification artwork on the live portrait; closing the section or entering combat restores the real unit classification.
L	Native atlas Texture Layers: use Blizzard atlases with matching runtime and preview crops and an ordinary texture fallback when the atlas is unavailable.
K	Native status artwork: leader, assistant and combat indicators use matching native art where available and texture fallbacks on older clients.	uf_player	leader indicator	Leader	status_icons	menu2.uf_player.unit.status.selected.enabled	player.showLeaderIcon	unitStatus	leader	
K	Menu appearances: Classic Glass, Midnight and Midnight Dark are available across supported clients.	opt_misc	menu appearance preset	Menu appearance preset	misc_menu_behavior	menu2.opt.misc.global.setting.menu.appearance.preset	general.menuAppearancePreset			
S	Class Resources and Additional Resources
K	Independent Edit Mode movers: move Class Resources and detached Player Power together or separately. Inactive resources, including Druid Combo Points outside Cat Form, retain an editable mover.	classpower	class resource x offset	Class Resource X offset	classpower_display	menu2.classpower.advanced.layout.x	bars.classPowerOffsetX	classPowerWorkspace	class	
K	Detached Power geometry: independent width, height and position controls; Energy bars anchored to Combo Points continue to follow them.	classpower	detached power width	Power width	classpower_detached_power	menu2.classpower.advanced.detached.power.layout.width	player.detachedPowerBarWidth	classPowerWorkspace	power	
K	Full Player-frame width: Class Resources using Player frame width span the full frame.	classpower	class resource width mode	Width mode	classpower_display	menu2.classpower.advanced.layout.width.mode	bars.classPowerWidthMode	classPowerWorkspace	class	
L	Resource workspace: direct resource selection, scoped controls, Copy To, Quick Setup and reset actions in one shared workspace.
L	Dedicated helper controls: Additional Resources have their own sections, color shortcuts and runtime-rendered previews.
K	Marks and thresholds: place absolute or percentage marks on Player Power, Class Resource or Alternative Mana; restrict by power type, choose width and color, and change color above or below a threshold.	classpower	add resource mark	Add resource mark	classpower_resource_marks	menu2.classpower.advanced.resource.extras.marks.add	bars.resourceMarks	classPowerWorkspace	extras	
K	Mana spend preview: show upcoming mana costs. Supported clients also provide regeneration-pause and mana-return helpers.	classpower	mana spend preview	Mana spend preview	classpower_resource_extras	menu2.classpower.advanced.resource.extras.mana.upcoming.cost	bars.manaUpcomingCost	classPowerWorkspace	extras	
K	Midnight resource helpers: Ignore Pain duration and Arcane window timing, with shared geometry and separate colors.	classpower	ignore pain duration	Ignore Pain duration	classpower_resource_pain	menu2.classpower.advanced.resource.extras.show.ignore.pain	bars.showIgnorePain	classPowerWorkspace	extras	
K	Arcane timing modes: seconds, global cooldowns or both, with adjustable countdown visibility, warning timing and phase colors.	classpower	arcane window text	Arcane window text	classpower_resource_arcane	menu2.classpower.advanced.resource.extras.arcane.window.text	bars.arcaneWindowText	classPowerWorkspace	extras	
K	Out-of-combat hiding: optionally hide Player Power together with Class Resource when Hide out of combat is enabled. Edit Mode keeps both visible for placement.	classpower	hide player power with class resource	Hide player power with Class Resource	classpower_visibility	menu2.classpower.advanced.visibility.sync.player.power.ooc	bars.classPowerSyncPlayerPowerOOC	classPowerWorkspace	class	
K	Explicit Mana and Alternative Mana: client-specific resource selection, placement and text settings remain available alongside the main class resource.	classpower	mana automatic displayed resource	Displayed resource	classpower_detached_power	menu2.classpower.advanced.detached.power.layout.resource.source	player.playerPowerSource	classPowerWorkspace	power	
K	Additional resource colors: helper colors are available under Colors > Additional resource colors.	opt_colors	additional resource colors	Mana spend preview	colors_resource_extras	menu2.colors.advanced.resource.extras.mana.cost.color	bars.manaCostColor			
S	Auras and castbars
K	Pet aura lanes: configure Pet buffs and debuffs independently on the Pet page.	uf_pet	pet buff aura visible	Pet buff visibility	auras	menu2.uf_pet.auras.unit-workspace.lane.buff.layout.visible	auras3.pet.buff.visible			
L	Rank-aware Classic matching: Era, TBC and Mists can match readable aura names when spell ranks or cast IDs differ from the visible aura ID. Their generated alias catalogs are no longer loaded or packaged.
L	Forever aura aliases: rebuilt the localized spell-name catalog from all eleven build-70009 locale exports and revalidated the curated aura IDs.
K	Aura workspaces: the unified line includes scope-specific ordering and filtering, the curated MSUF Highlights Group Buff filter, custom-priority containers and combat collection in the blacklist workspace.	gf_auras	msuf highlights buff filter	MSUF Highlights	auras	menu2.gf_auras.auras.group-workspace.lane.buff.tool-selector	gf_party.auras.buff.filterToken	groupAuraWorkspace	party_buff_filters	
K	Native Mainline tooltip options: aura caster names and spell IDs follow client availability.	opt_misc	aura tooltip caster names	Show caster names in aura tooltips	misc_tooltips	menu2.opt.misc.global.setting.tooltip.show.aura.caster.names	general.tooltipShowAuraCasterNames			
K	Independent GCD bar: supported clients can position it separately, with size, opacity, time and spell display, idle-background and combat-only options.	opt_castbar	place gcd bar separately	Place GCD bar separately	castbar_gcd	menu2.opt.castbar.global.gcd.gcd.bar.detached	general.gcdBarDetached			
K	Final channel tick: add a final-tick accent to supported spell-specific Player castbar markers.	opt_castbar	highlight last channel tick	Highlight last channel tick	castbar_behavior	menu2.opt.castbar.global.behavior.castbar.accent.last.tick	general.castbarAccentLastTick			
K	Classic channel data: Era and Forever use rank-specific channel information, with up to fifteen ticks where supported. TBC and Mists retain their existing tables.	opt_castbar	channel tick markers	Spell-specific channel tick markers	castbar_behavior	menu2.opt.castbar.global.behavior.castbar.show.channel.ticks	general.castbarShowChannelTicks			
K	Arena castbar configuration: icon, spell-name and cast-time options apply to supported opponent frames, including all five TBC and Mists slots.	uf_arena	arena castbar icon	Arena castbar icon	castbar	menu2.uf_arena.unit.castbar.feature.msuf2_castbar_icon	general.showArenaCastIcon			
K	Arena PvP trinket: the enemy PvP trinket has its own Arena page section with show, size, side, offset and layer settings. It appears in the Arena page preview and MSUF Edit Mode, and the arena frame's Edit Mode popup adjusts it directly.	uf_arena	show pvp trinket	Show PvP trinket	pvp_trinket	menu2.uf_arena.unit.trinket.show	arena.showTrinket			
K	Focus Kick: the unified line includes the option to retain the Focus castbar beside the compact interrupt icon.	opt_castbar	show castbar with focus kick icon	Show castbar with Focus Kick icon	castbar_focus_kick	menu2.opt.castbar.global.focus.kick.focus.kick.show.castbar	general.focusKickShowCastbar			
K	Interrupt readiness: tracks only interrupts the character has learned, including Demonology's Axe Toss through Command Demon. Spells of another specialization and missing pets no longer count as a ready interrupt.	opt_castbar	show on target castbar	Show on Target castbar	castbar_interrupt_ready	menu2.opt.castbar.global.interrupt.ready.kick.ready.show.target	general.kickReadyShowTarget			
K	Corner Show when missing: corner indicators set to Show when missing light up while the aura is missing on Classic clients. Retail and WoW Forever explain why the choice is unavailable there and keep the saved setting.	gf_indicators	corner indicator show when missing	When	ci	menu2.gf_indicators.group.corner.editor.mode	gf_party.ciCustomTL.mode	groupCornerSlot	party_TL	
S	WoW Forever Swing Timers and buff coverage
K	Main Hand, Off Hand and Ranged timers: separate appearance and text controls, fill direction, elapsed or remaining time, custom labels and saved placement.	swingtimers	swing timer module	Enable Swing Timer module	swing_module	menu2.swingtimers.swing.enabled	swingTimers.enabled			
K	Swing helpers: an off-hand lane inside the main-hand bar, queued-attack cues and reach warnings.	swingtimers	off-hand lane main-hand bar	Show the off-hand timer as a lane in the main-hand bar	swing_main	menu2.swingtimers.swing.main.offhand.lane	swingTimers.main.offhandLane			
K	Swing preview and transfer: embedded menu preview, drag placement and category-based Copy To. Disabling the module restores Blizzard's previous swing-bar visibility.	swingtimers	swing timer module	Enable Swing Timer module	swing_module	menu2.swingtimers.swing.enabled	swingTimers.enabled			
K	Group buff coverage: check selected Mark of the Wild, Thorns, Arcane Intellect, Paladin blessings, Fortitude and Divine Spirit buffs against available group providers.	gf_layout	buff coverage icons	Show buff coverage icons	buff_coverage	menu2.gf_layout.group.field.buffcoverageenabled	gf_party.buffCoverageEnabled	groupScope	party	
K	Buff reminder rules: optional glow, tank-only Thorns and mana-user rules for Intellect and Spirit.	gf_layout	buff coverage glow missing icons	Glow missing icons	buff_coverage	menu2.gf_layout.group.field.buffcoverageglow	gf_party.buffCoverageGlow	groupScope	party	
K	Restricted-state visibility: coverage icons hide in restricted states by default. The optional combat-display mode retains known coverage where fresh aura data is unavailable.	gf_layout	buff coverage keep showing during combat	Keep showing during combat	buff_coverage	menu2.gf_layout.group.field.buffcoveragecombat	gf_party.buffCoverageCombat	groupScope	party	
S	Profiles and transfer
L	Profile variants: override selected settings and layouts for specializations, locations or a hotkey while retaining the base profile. Variants have recording controls, conditions, priority, field selection and import/export.
L	Selected Unit Frame export and import: transfer supported Player, Target, Target of Target, Pet, Focus, Focus Target, Boss and Arena selections. Each selection carries its own settings, auras and castbar.
L	Scoped imports: apply selected frames to the current or a new profile while preserving other frames and shared settings. Inherited appearance follows the receiving profile.
L	Selection validation: empty selections, unsupported frames and settings outside the selected scope are rejected. Full-profile and category transfers retain their formats.
L	Client-aware defaults: fresh installs, new profiles and resets use the factory layout, with revised power bars, separate Alternative Mana placement, compact raid geometry and updated text/aura positions.
L	Factory visual settings: updated Slug font rendering, Focus/Target-of-Target placement and Pet transparency. Factory castbars fill left to right, the cleanse border uses Dispellable by group, and Target buffs/debuffs share one line. Existing profiles retain their chosen settings.
L	Forever factory layout: a dedicated client layout with revised Unit Frame defaults and 80% health-fill opacity.
L	Section Copy To: includes supported portrait connector, rim, level badge, atlas, text mouseover, clickable portrait, chunked fill and prediction-opacity settings. Unavailable destinations are marked or filtered.
L	Supported profile formats: the unified line retains MSUF 6.x profiles and their supported Wago envelope. Pre-6.0 conversion and its import controls were retired during the alpha series.
S	Menu, search and controller controls
L	Section headers provide their feature switch, summary and three-dot actions for reset and Copy To.
L	Disabled frame scopes dim their settings while keeping frame selection and previews usable.
L	Clearer navigation, section labels, help text and explanations for unavailable controls; menu clicks and hover use consistent accent styling.
L	Search follows client capabilities and preserves field edits.
L	Conversational search: natural task phrasing in English and German, such as "make my target health numbers bigger", routes to the matching page or setting.
L	Search greeting: the Dashboard search card greets you by name for the time of day: morning, midday, afternoon, evening or night.
K	Updated menu and Edit Mode labels, prompts, tooltips, status text, history, chat messages and placeholders across all twelve supported locales.	opt_misc	menu language	Menu language	misc_language	menu2.opt.misc.global.language.selection	general.menuLocale			
L	Typed HEX colors commit on Enter through the shared color-picker apply path.
K	Blizzard Micro Menu and Bags controls expose horizontal and vertical orientation where the client provides it.	opt_misc	blizzard frames msuf edit mode	Show Blizzard frames in MSUF Edit Mode	misc_external_edit_mode	menu2.opt.misc.global.setting.blizzard.edit.mode.integration	general.blizzardEditModeIntegration			
K	Blizzard Damage Meter appearance settings changed in MSUF Edit Mode are saved and apply after a UI reload; width and height still apply at once.	opt_misc	blizzard frames msuf edit mode	Show Blizzard frames in MSUF Edit Mode	misc_external_edit_mode	menu2.opt.misc.global.setting.blizzard.edit.mode.integration	general.blizzardEditModeIntegration			
L	Compatible MSUF Suite windows integrate with MSUF profiles, fonts, anchors, menu controls and controller navigation. External Edit Mode elements can open their settings popup centered.
L	Forever controller controls cover D-pad focus, confirm/cancel, dropdowns, anchors, search and switching MSUF windows.
L	The on-screen keyboard supports text and exact numeric entry. Controller actions include slider adjustment, preview and Edit Mode nudges, and supported Undo/Redo.
L	Localized button hints, focus highlights and haptic feedback accompany supported controller actions. Navigation releases input in combat and while Blizzard panels own it.
S	Client Support & Packaging
L	Supported client paths: Midnight 12.0.7/12.1.0/12.1.5, Classic Era 1.15.9, TBC 2.5.6, Mists 5.5.4 and WoW Forever 1.60.1 through the Mainline manifest and Interface 16001.
L	The package contains the core addon and load-on-demand Options addon.
L	The in-game Assistant is retired and no longer shipped. Its saved chat data is removed once and excluded from profile transfers. For a manual update, remove any old MidnightSimpleUnitFrames_Assistant folder from Interface/AddOns.
L	WoW Forever is detected through its client marker, including the dedicated project identifier present in build 70170. Unknown clients retain a guarded fallback.
L	Every client runs version 6.50: Midnight, WoW Forever, Classic Era, TBC and Mists. /msuf clientinfo reports the detected client and addon version for bug reports.
L	Menus and search hide unavailable controls, including unsupported Arena Frames, Empowered Casts, pet information and Cooldown Manager anchors. Forever group choices are limited to Party and Raid.
L	Retail 12.1.5 uses the supported native aura, scheduling and pixel-rounding paths; older Mainline versions retain their compatible fallbacks.
L	Validated against Blizzard's 12.1.5 interface source (build 70077) and WoW Forever build 70291, including the reworked Forever combo point frame.
L	Mainline core and Options appear in the MSUF category in the AddOn list; version labels follow the current game type.
L	Added Forever game-version targeting and Wago publishing support to the release pipeline, with expanded startup, menu-index, locale and package validation.
K	The Forever menu title follows the detected client. Classic Glass, initially Forever-specific, is available alongside Midnight and Midnight Dark across supported clients.	opt_misc	menu appearance preset	Menu appearance preset	misc_menu_behavior	menu2.opt.misc.global.setting.menu.appearance.preset	general.menuAppearancePreset			
S	Bug Fixes - Group frames and secure layouts
B	Fixed group layout changes at combat entry, preserved layout capacity and role ordering for members joining during combat, and returned previewed groups to their live headers.
B	Fixed small-raid Party layouts, class-priority identity reads, filters, extra-block names and housing visibility, including consistent dead/offline backgrounds.
B	Newly created group and Pet buttons retain click handling and pixel alignment in combat.
B	Member target frames refresh when compound unit tokens receive no native unit event.
B	Healer mana rows and allied boss frames repaint when a unit token is reassigned; healer mana text receives its font before its first update.
B	Raid Manager expanded state survives settings reapplication. Hidden mode leaves its toggles click-through; Forever's gamepad-opened manager stays visible with its panel and closes with it.
B	Classic and Forever members without an assigned role retain their power bar when enabled for any role, while explicit role filters still apply.
B	Fixed roster-slot aura rebinding, preserved subgroup geometry, configured columns, role sorting and world-entry refreshes in the unified client line.
B	Fixed disappearing Forever Party, Raid and Priority frames during secure group setup. Updated initialization follows Blizzard's repaired load order.
B	Saved negative-heal-absorb overrides remain consistent across group layouts and logins. Group sorting, previews and Edit Mode use the same layout settings.
B	Party and Raid bar and background textures chosen on the Bars page apply after Copy To. Turning Custom settings off or resetting the scope returns the frames to the shared texture.
S	Bug Fixes - Auras and indicators
B	Removed the baked-in Blizzard icon border (#159): runtime icons, reminders and menu/Edit Mode previews share a minimum crop while preserving stronger configured zoom.
B	Classic aura lanes honor all nine anchors, the menu layer range, Player-first sorting and the correct Pet overrides.
B	Combat-only filters refresh at the combat transition; AUTO dispel symbols follow the frame's strata.
B	Custom auras compile on supported Classic Arena Frames. Classic Edit Mode retains click forwarding and avoids rewiring sealed native aura buttons.
B	Fixed aura refreshes after profile switches, resets, imports, specialization changes and roster-slot changes.
B	Fixed Friendly, Enemy and Both conditions on Classic cleanse borders, permanent-aura rules, faction updates and sorting agreement between lanes and custom containers.
B	Era dispel scans retain the HARMFUL|RAID filter. Untouched sparse factory aura layouts from Alpha 18 through Beta 3 are repaired while customized aura owners are preserved.
B	Filtered-out auras can reappear. Failed or interrupted full refreshes recover instead of leaving later updates stuck or half-merged.
B	Shaped dispel borders use the actual debuff color. Missing Classic atlases use bundled symbol artwork, and disabled symbols clear immediately.
B	Classic menus hide unsupported Pandemic-only options and show correct client-specific search entries.
B	Aura icons allow clicks through to their unit frame.
B	Rounded highlight borders retain their thickness and state; group highlight detection remains available when aura icons are disabled.
B	Classic Custom Priority containers sort by the dragged priority order, and turning off a group lane's cooldown text no longer removes its cooldown swipe.
B	Classic blacklist presets hide every rank of their spells, and the Purge border lights from real aura data.
B	Custom containers set to Only mine no longer hide other casters' copies from the regular buff and debuff lanes.
B	Custom Priority containers apply their filters and Max icons, and binding an item to a tracked Buff Reminder spell applies immediately.
B	The aura Name Overlay follows target, focus and roster changes; while auras are restricted it updates once the restriction ends.
B	Entering combat with the Boss or Arena page open removes the preview aura icons and restores the real boss and arena auras.
S	Bug Fixes - Class Resources, power and status
B	Class Resource settings apply after saved profiles load and stay synchronized with variants and page resets.
B	Fixed explicit Mana selection and Alternative Mana overlap; classes without a mana pool no longer inherit an unusable Alternative Mana bar.
B	Class resources refresh after death and resurrection. Mists Monk Chi updates after settings changes.
B	Resource maxima trigger required layout changes; Stagger colors, Ironfur and aura-count visibility repaint correctly.
B	Mists Burning Embers use the unmodified maximum; Affliction shards use the supported spell gate. Midnight Affliction/Demonology prediction receives cast events.
B	Mists Death Knight runes use their rune-type colors unless an explicit override is selected. Combo Points and aura-based resources refresh correctly.
B	Eclipse respects its text mode and removes auras that end early. Player Power regains its color after Eclipse.
B	Alternative Mana returns after Edit Mode, and disabling the secondary Player HP module hides its bar.
B	Resource marks use the displayed resource's range, remain above pips and handle restricted power percentages through the supported native path.
B	Hidden Class Resources and detached Power keep their Edit Mode movers; attached bars retain their maintained anchor while the visible resource is inactive.
B	AFK timers resume after combat, and death state updates on direct health ticks.
B	Unit tooltips display available AFK/DND flags. Inline target-of-target text follows the visible edge of the name glyphs.
B	Native managed class-resource bars retain Blizzard lifecycle handling while their visuals are concealed. Totem takeover restores only the frame-position flag owned by MSUF.
B	Mists Balance Eclipse colors apply. Mists specialization profiles, per-spec crosshair spells, the Monk totem preview and specialization tooltips read the client's specialization.
B	Class Resources > Reset selected also resets Additional Resource settings whose sections were never opened.
B	The AFK Timer works without AFK Text. Power text with maximum values and frame transparency stay error-free when the client restricts those values.
S	Bug Fixes - Castbars and Arena Frames
B	Arena bars honor Show icon, Spell name and Cast time, with corrected time-text positioning in runtime and previews.
B	Castbar movers follow bars after they move, and font updates preserve cast-target class colors.
B	Interrupt feedback follows the displayed cast, including late interruption events and successive rapid interrupts.
B	The Interrupt Ready indicator considers all available interrupts with client-appropriate spell lists. Classic has a cooldown fallback, and the ready border retains its color after rebuilding.
B	Castbar fill direction and countdown mode work together.
B	TBC and Mists width matching and portrait previews include all five Arena opponents. Their castbars retain a native event frame when the shared event bus declines a subscription, and all three text regions clear their font cache after a font change.
B	Arena power text refreshes when a slot binds to a different opponent, including Solo Shuffle rounds.
B	Arena and Boss bars share consistent frame lifecycle handling, restore native text when needed and refresh outlines and cooldown state.
B	Native managed castbars retain Blizzard lifecycle handling while MSUF conceals their visuals.
B	Restricted cast, duration, swing, aura, health and power values follow supported native formatting and rendering paths.
B	Target and focus changes clear the previous cast's not-interruptible tint, and the castbar glow no longer repaints non-interruptible casts.
B	Interrupted player channels show their Interrupted feedback; the Focus interrupt tracker shows its kick confirmation and repaints with the Unavailable cast fill style.
B	Talented Disintegrate shows all channel ticks. Castbar glow stays inside rounded and slanted castbars, and castbars and the totem preview handle restricted frame strata.
B	Handing the player castbar back to Blizzard no longer leaves Blizzard's castbar tainted.
S	Bug Fixes - Shapes, portraits and prediction
B	Rounded borders and masks retain the selected shape; imported Slanted styles use the current Rounded fallback when Slanted is disabled.
B	Styled shaped borders and previews retain matching style, color and thickness.
B	Fixed portrait rim/mask alignment, direction, zoom, foreground opacity and layering after native refreshes. Atlas artwork retains its full image and flip direction.
B	Status badges and level numbers remain within native overlay limits for imported high layer values. Disabling Level also removes its fallback badge ring.
B	Missing-health backgrounds no longer show a fully reversed bar at full health; rounded health backgrounds retain their intended opacity in instanced combat.
B	Global font and texture changes preserve frame opacity and update affected text. Protected prediction values retain their over-absorb glow.
B	Unit frames recover after instance or housing visibility changes, resume event routes and refresh stance text. Portrait variants update without a reload.
B	Previews retain their layer choices, fit dropdown chips inside their panels and keep Class Resource geometry aligned with the live bar.
B	Fixed black Forever preview backgrounds, with scene fallbacks on other clients. Classic previews render power gradients and the Class Resource text layer; Mists Boss previews include the boss-target marker.
B	Font previews and the related default-setting inconsistencies are corrected.
B	Scoped outline colors enable their override even when the color matches the shared value. The Basics section reset also clears an older per-frame shape.
B	Unit previews place detached castbars correctly and translate their placeholder names.
S	Bug Fixes - Profiles, imports and resets
B	Malformed imports are staged and validated before profile creation or switching and cannot overwrite the active profile.
B	Oversized compressed imports are rejected before inflation. Forever factory profiles decode their compressed CBOR format correctly.
B	Missing imported fonts fall back safely, and imports validate fonts through the font registry. Incomplete startup font values no longer abort the menu or Edit Mode.
B	First login and profile resets apply the factory profile instead of code defaults, including Focus Target.
B	/msuf reset restores factory dimensions, positions, layout and text visibility. /msuf profile <name> saves the current settings.
B	Imports preserve dispel-migration stamps and supported numeric spell IDs; variants retain the resource-extra keys needed to represent removals.
B	A Blizzard Edit Mode snapshot is imported only when its import option is selected.
B	Selected-frame aura imports avoid full-profile resets and repair defaults on a private copy before applying the selected settings.
B	Profile deletion reassigns characters to Default or the alphabetically first remaining profile, rather than depending on table order.
B	Profile names remain as typed. Scale history, dropdown alignment and page refreshes remain consistent across profile changes. Copy To preserves supported font, texture, gradient and status settings.
B	Page resets retain Undo. Edit Mode Cancel and Undo cannot write an earlier profile's edits into a newly selected profile; history remains bounded for large profiles.
B	New/reset Forever profiles follow the intended disabled global-scale default while preserving explicitly enabled settings, including changes made immediately after reset.
B	Profile switches re-apply gameplay overlays, unit tooltip visibility and highlights, and keep aura tooltip options that MSUF did not set.
B	Upgrades keep per-frame dispel overlay and symbol options that were turned off. Archived pre-6.0 profiles with the same name are kept under numbered names.
B	Unit Frame imports no longer replace Gameplay and Color settings, and Selected Unit Frame transfers no longer carry the shared Cast Target Name Color.
B	/msuf default confirm resets the profile named in its warning, and a color picker left open across a profile switch no longer writes into the new profile.
S	Bug Fixes - Menu, search, Edit Mode and integrations
B	Fixed exact-search targets, Unicode normalization, field-edit preservation and refreshes of visible pages without rebuilding unaffected pages.
B	Fixed Class Resource card containment, left-aligned titles, spacing and preview fit on narrow windows, plus Group Anchor/class-priority wrapped text and Portrait/Healer mana spacing.
B	Section switch labels toggle their feature; disabled frame scopes keep navigation and previews usable.
B	Edit Mode Cancel discards unfinished text edits before restoration. Supported drag positions survive combat interruptions, and history commits defer safely through combat entry.
B	Configuration and focus-preview keyboard input stop at combat entry. ConsolePort Game Menu movement and resizing wait until combat ends.
B	Fixed preview lifecycle and animation behavior, including resource movement staying within Edit Mode and shared runtime/preview geometry.
B	Cooldown Manager anchors are offered and applied only when supported; imported unsupported anchors fall back to the normal global anchor.
B	Hiding Blizzard's TargetFrame also stops the hidden Forever ComboFrame from updating.
B	Fixed repeated Forever welcome/tour prompts and analytics initialization writing to the wrong global.
B	Corrected malformed Classic AddOn-list title colors that displayed a stray letter. Pet Happiness is labeled correctly on every supported client.
B	Unknown clients no longer offer unsupported Arena Frames; the guarded Mainline diagnostic requests /msuf clientinfo where needed.
B	Edit Mode Cancel All restores setter-driven options such as the minimap icon and frame scale. Selecting another element closes the aura popup so nudges move the selected element.
B	Search results for out-of-combat fading open the matching tab. Classic Era no longer offers a Focus anchor for the Combat Timer or group layouts, and controls without Blizzard counterparts explain why.
B	The Combat Timer starts on the first second of combat. The combat crosshair follows the personal nameplate and keeps its centered anchor when the nameplate height is restricted.
B	Unit tooltips show the faction in the client's language. WoW Forever's Gamepad UI no longer opens a hidden buff bar, and changing Damage Meter settings no longer leaves Blizzard's meter tainted.
B	Guided Setup hints, aura filter labels, Ready Check, Crowd Control and Russian terms are translated in every supported language; counts in the Priority and Layer overviews use whole translated sentences.
S	Performance
B	Hidden Unit Frames suspend their event routes until shown again.
B	Unrelated power events skip resource-text work; thresholds share a resource read, and Mists rune types refresh on their native event.
B	Aura sorting runs only when the selected sort mode and changed timing require it. Icon layout and shaped dispel geometry are reapplied only when their inputs change.
B	Aura containers are reused after retirement. Compatible group-aura previews share compiled configuration across rows.
B	Styled borders reuse textures and layout. Combat color updates avoid rebuilding border geometry.
B	Changing the Frame Outline style refreshes only the affected borders, and border event updates reuse prepared artwork.
B	Aura font changes reuse existing aura containers, and Classic Only mine lanes compact stale arrival entries.
B	Closed menu sections defer controls and decoration. Repeated header layout and owned-button skin work reuse existing state.
B	Cold search indexes build in short menu-task slices; exact searches retain synchronous results and prepare required lazy sections.
B	Options, aura workspaces and search reuse existing page state. Color previews avoid duplicate render requests and preserve staged construction.
B	Aura-resource and cast-expiry paths avoid per-event closures; shared aura countdown drivers stop when idle.
B	Arena castbar geometry is checked per style change, and the Mists trinket fallback stays off unrelated combat logs.
B	Completed pixel-layout setup is reused. Zoning avoids duplicate raid-header rebuilds.
B	Native Mainline scheduling coalesces keyed delayed work where supported; older clients keep compatible event-driven timer fallbacks.
B	Health gradients, backgrounds, protected text, prediction and aura-name fallback paths include the shared runtime's sample reuse, cached writers and bounded refresh work.
B	Version information is read once at load instead of on each display or analytics pass.
B	Shared client, defaults, aura, castbar and group owners reduce duplicated implementations while retaining client-specific behavior.
B	Opening Options from the Game Menu shares the keybind's deferred first-load boundary, reducing first-open script-time pressure.
B	Shared target-based Combo Point handling covers Classic and Forever; client defaults, Class Resources and previews use consolidated owners.
B	Preview animation, factory-profile decoding and search avoid repeated work.
E	6.21	2026-09-22	
S	Highlights
K	Level text is colored by difficulty, the same way Blizzard colors a target's level. Far above you and "??" are red, higher levels are orange, your level stays white, lower levels are green, and trivial levels are gray. Retail grades through the content-difficulty API, so scaled and Timewalking creatures stay correct. Color by level difficulty starts on for Unit Frames unless that frame already has its own level text color. The five colors are shared under Colors > Status Text Colors. Party and Raid frames gain a Level Text indicator, off until you turn it on, with the same coloring.	uf_target	level text	Level Text	status_icons	menu2.uf_target.unit.status.selected.enabled	target.showLevelIndicator	unitStatus	level	
K	Blizzard-style portraits can show elite, rare, and boss dragons. With the Blizzard portrait shape, Elite and rare dragon draws gold for elite, silver for rare and rare elite, and the winged gold dragon for a boss, using the unit's real classification. It stays off until you enable it. Runtime Preview shows a chosen dragon on that unit's live portrait until the card closes or combat starts, without saving the choice.	uf_player	elite and rare dragon	Elite and rare dragon	portrait	menu2.uf_player.unit.portrait.portraitblizzardelite	player.portraitBlizzardElite	unitPortraitTab	border	
L	First login and profile reset now receive the current factory profile. A fresh profile and a full reset use the shipped baseline. Profiles you already have stay as they are. The factory fills castbars from left to right, sets the cleanse border to what your group can dispel, and keeps target buffs and debuffs on one line.
S	Changes
B	The Blizzard portrait shape uses its own ring and mask, so the gold rim sits on the portrait. Zoom, pan, and portrait opacity apply to that shape again. While it is selected, the usual border style and color stay inactive because the stock ring replaces them.
B	Level difficulty colors update on level, faction, and your own level-up. Editing a band repaints the last resolved color without reading the unit again.
B	Startup loads the aura-name catalog for the client locale only.
S	Fixes & Performance
B	Hide out of combat on Class Resources shows the bar as soon as combat starts. The check used to run before the client reported combat lockdown, so a bar with no later power event, such as Warrior Whirlwind, stayed hidden for the whole fight.
B	Missing-health backgrounds on bars that fill in reverse no longer paint across the full bar at 100% health. A reversed bar reports its leading edge on the far side, so the clip mask covered everything. Those bars use the value-driven background instead.
B	Opening the menu no longer stops on a menu-font readback error. A hidden label reports no text width until the window is shown, and that was treated as a rejected font. The menu font is accepted from the file, size, and style that stuck. A font the client rejects falls back to the previous face, and building the window continues.
B	A font the client rejects, and a factory profile that cannot be decoded, no longer abort addon startup.
B	The Class Resources preview uses the same anchor as the live bar. It had been drawn one bar height, plus the 6 px gap, above the live bar.
B	The Ellesmere Edit Mode setting stays available when EllesmereUI is not installed. The bridge does nothing until that addon is present.
B	Login reads one locale of aura names instead of all twelve.
E	6.20	2026-09-11	
S	Highlights
L	Every settings section now carries its on/off switch, a one-line summary and a "..." menu on its header. Turn a feature on or off without expanding it, read its current values at a glance, and reset or copy a single section to another frame.
K	Name, health and power text can each appear only on mouseover, with independent fade-in and fade-out durations.	uf_player	only show on mouseover	Only show on mouseover	text	menu2.uf_player.unit.text.name.mouseover	player.nameTextMouseover			
K	Unit Frames can appear only while their unit is injured. Show only below 100% health keeps a frame transparent at full health while your other hide rules still apply.	uf_player	show only below 100 health	Show only below 100% health	load_conditions	menu2.uf_player.unit.load_condition.loadcondshowwheninjured	player.loadCondShowWhenInjured			
K	Boss target highlights support arrows, paired markers, diamonds, crosses and borders. Position markers directly in the preview and optionally require several boss frames.	uf_boss	boss target highlight	Highlight style	boss_target_highlight	menu2.uf_boss.unit.boss_target_highlight.style	general.bossTargetHighlightStyle			
K	Portraits can be clickable, enabled separately for each Unit Frame.	uf_player	clickable portrait	Clickable Portrait	portrait	menu2.uf_player.unit.portrait.portraitclickable	player.portraitClickable	unitPortraitTab	general	
K	Class Resources track Sweeping Strikes natively.	classpower	sweeping strikes	Sweeping Strikes Tracker	classpower_behavior	menu2.classpower.advanced.behavior.sweeping	bars.showSweepingStrikes	classPowerWorkspace	class	
L	Roughly 3-5% more FPS from lower addon CPU time. The combat update paths for health, prediction, text and auras were reworked to stop repeating work every tick.
L	Every menu string is now translated in all twelve locales. German, both Spanish variants, French, Italian, Korean, Brazilian Portuguese, Russian and both Chinese variants no longer fall back to English.
S	Changes
B	Options menus read brighter: taller section headers with an accent border when open or hovered, the same accent outline on every clickable surface you hover - unit tabs, pills, buttons, dropdowns and the section "..." menus - a higher floor for the smallest fonts, and a clearly visible active page in the navigation.
B	Switching a frame or a group scope off now dims only its setting sections. The frame picker, the unit selector and the preview stay usable, and Frame Basics is labelled as disabled.
B	Unit and Party/Raid pages open with a title naming the frame or scope they edit and an Enable switch for it.
B	Previews open on the neutral Studio background instead of the Silvermoon scene, and the Guides layer starts hidden.
B	Class-colored power bars were added to the contextual color controls.
B	The Auras3 backend was rebuilt into explicit native runtime, Menu, Edit Mode and Spell Indicator modules, with no change to how your auras behave or to Blizzard-owned aura tracking.
B	Custom Aura spell names now use prebuilt locale-specific alias catalogs instead of a live aura-name resolver, including current localized and hotfixed spell groups.
B	Assistant command coverage, scoped requests, follow-up handling and exact setting navigation were expanded, and the Assistant control catalog and menu search index were rebuilt for the new settings.
B	The interrupt-ready indicator counts every interrupt you have, not just your main kick. Paladins with Avenger's Shield and Warriors with Disrupting Shout read as ready as soon as either one is off cooldown.
B	Demon Hunter Devourer Soul Fragment bars are divided into their fragments again, and Separator and Pip gap shape that division across their whole range.
B	The Arcane Surge / Arcane Soul countdown row and its Class Resources toggle were removed. Whirlwind and Sweeping Strikes tracking are unchanged.
S	Fixes & Performance
B	Health gradients, backgrounds and prediction do less repeated work during combat: fresh health samples are reused, client-specific update paths are chosen once instead of on every health event, and current, maximum and percentage text use specialized writers that still honour live number-format changes.
B	Absorb-only prediction uses specialized update paths for static and follow-health anchors, including glow and full-health stripe options, while keeping identity, disable and recovery handling.
B	Group text updates reuse health values already sampled for the bars, and zoning into a new area rebuilds raid headers once instead of twice, so group frames stop stalling right after a loading screen.
B	With the Castbar border indicator style the ready colour no longer reverts to the normal border colour when the border is rebuilt or recoloured, and Balance Druid, Survival Hunter and Demonology Warlock track their own interrupt again instead of a spell they cannot cast.
B	Target Range Fade forwards protected in-range results through Blizzard's native boolean-alpha path and keeps its spell-range fallback, and missing-health background masking during Range Fade was corrected so the configured background stays visible.
B	A Guides layer that was switched off no longer comes back lit every time a preview is rebuilt, and the Class Resources and docked unit previews render the Devourer resource the way it appears in game.
B	Aura icon style controls re-apply their master-toggle gates on every Appearance page, so Debuffs, Player Defensives and Dots no longer keep a stale enabled state.
B	Pixel snapping no longer rounds a one-pixel divider below a pixel, which could remove the fragment division entirely at some interface scales.
B	Injured-only visibility uses a secret-safe native health curve and stable visual parents, so bars, predictions, borders, textures, portraits, cast indicators and Class Resources hide together without changing the clickable secure frame.
B	Aura identity checks and castbar colour ownership avoid redundant temporary allocations, and scheduler callback errors keep the original callback stack while still isolating failures.
B	Fixed clipping in Aura cooldown and Texture Layer options, and improved Unit Status previews in the menu.
E	6.151	2026-09-06	
S	Highlights
K	Highlight borders work reliably again on rounded frames and respect the configured border thickness.	opt_bars	rounded frame texture	Rounded frame texture	bars_rounded	menu2.opt.bars.global.rounded.rounded.frames.enabled	bars.roundedFramesEnabled			
S	Fixes
B	Restored rounded highlight startup and layering, including support for border thickness up to 30.
B	Dispel and Purge borders now apply their configured thickness on all frame shapes and refresh immediately after Menu changes.
B	Group Frame highlight detection keeps working when Aura icons are disabled, and Any dispel type also works on enemy units.
E	6.15	2026-09-05	
S	Highlights
K	Absorbs and heal prediction can stay visible when the health bar is faded into the background. Enable Keep Absorbs + Prediction Visible per Unit Frame or for Party and Raid Frames to keep these overlays at full opacity independently from the health fill.	uf_player	keep absorbs prediction visible	Keep Absorbs + Prediction Visible	transparency	menu2.uf_player.unit.transparency.alpha_exclude_prediction_bars	player.alphaExcludePredictionBars			
K	Raid and Mythic Raid role sorting can span the entire raid. Enable Sort roles across entire raid under Group Layout > Sorting to order tanks, healers, and damage dealers across the whole raid instead of within each raid group.	gf_layout	sort roles across entire raid	Sort roles across entire raid	sorting	menu2.gf_layout.group.field.sortrolesacrossraid	gf_raid.sortRolesAcrossRaid	groupScope	raid	
S	Changes
B	The Boss Preview displays incoming heals, absorbs, heal absorbs, and absorb text so prediction settings can be reviewed without a live boss.
B	The Assistant understands plain-language requests about a specific Unit Frame and resolves questions, hide commands, movement directions, and opacity controls against the named frame and control.
B	Retired pre-6.0 profile conversion and import controls. Existing MSUF 6.x profiles and 6.x Wago imports remain supported; older or unversioned stored profiles are archived instead of entering the active profile list.
S	Fixes & Performance
B	Health gradients, texture changes, prediction refreshes, Group Range Fade, and the Boss Preview preserve the configured health and prediction opacity.
B	Detached Player Power bars attached or width-synced to Class Resources retain their position and width when shapeshifting hides the Class Resource bar.
B	Text on detached bar controls Power-text placement independently from Show power text.
B	Class Resource previews keep responding to movement and position controls after Menu lifecycle cancellation.
B	Interrupted Aura refreshes recover instead of leaving Aura displays empty or later refreshes stuck as pending.
B	Cleanse and Purge borders use the same Frame Outline layer as their preview, and Unit Frame dispel borders follow Blizzard's assist rules.
B	Group Frame dead and offline backgrounds follow the unit's current state without delayed health-background updates.
B	Preserved raid groups use one roster snapshot for sorting and layout, preventing the filled and displayed grids from disagreeing when more subgroups are present than the configured column limit.
B	Assistant requests for Out of range opacity, Texture Layer opacity, and Portrait opacity update their own controls.
B	Reduced repeated work and temporary allocations in health gradients, dynamic backgrounds, protected text, Aura fallback scans, and Range Fade timers while preserving their update behavior.
E	6.14	2026-08-30	
S	Highlights
K	Health-bar backgrounds can now fill the full bar or only missing health. The background can be colored independently with Custom tint, Match health bar, Class color, or Health gradient, with matching Unit Frame, Group Frame, and preview rendering.	opt_colors	background fill missing health only	Background Fill	colors_background	menu2.opt.colors.advanced.background.fill.mode	general.barBgFillMode			
S	Changes
B	Added Full bar and Missing health only background-fill modes plus independent health-background color sources, while migrating existing profiles without changing their current appearance.
B	The Assistant now routes Aura content and filter requests to the Unit or Group Frame that owns them, exposes the See New Features destination directly, and presents ambiguous controls with readable menu breadcrumbs instead of internal identifiers.
B	Unit Frame tooltips react immediately when their configured modifier key is pressed or released while the frame remains hovered.
S	Fixes & Performance
B	Player Castbar interrupt feedback survives the client event order where the cast stops before the interrupted result arrives, without reviving stale casts.
B	State Tint controls appear and disappear immediately when their master toggles change instead of requiring the Colors page to be reopened.
B	Assistant queues, history, undo, pending choices, workflows, and deferred callbacks are now isolated to the profile that created them, preventing stale work from crossing a profile switch or surviving beyond its conversational context.
B	Immediate and deferred Assistant mutations now share the same failure-recovery path so partial work rolls back consistently.
B	General Aura guidance no longer competes with frame-local Aura owners, and question-shaped duration-filter requests retain their safe executable choices.
B	Aura-name fallback updates skip redundant unit-scan setup when no unresolved additions can benefit from it.
B	Opening Unit Frame Power settings no longer errors while building the detached-bar Text on detached bar control.
E	6.13	2026-08-28	
S	Highlights
K	Party and Raid Frames now have a curated MSUF Highlights Buff filter. It shows 122 important offensive, support, defensive, and healer cooldowns from every group member, including short player effects such as Shadow Dance and shared states such as Shroud, while leaving common rotational buffs out. New and Factory-reset profiles use it by default; existing profiles keep their current filter and can opt in.	gf_auras	msuf highlights buff filter	MSUF Highlights	auras	menu2.gf_auras.auras.group-workspace.lane.buff.tool-selector	gf_party.auras.buff.filterToken	groupAuraWorkspace	party_buff_filters	
K	Focus Kick can now stay visible beside the Focus castbar. The new option keeps the compact interrupt icon while restoring the matching Focus castbar and its normal cast ownership.	opt_castbar	show castbar with focus kick icon	Show castbar with Focus Kick icon	castbar_focus_kick	menu2.opt.castbar.global.focus.kick.focus.kick.show.castbar	general.focusKickShowCastbar			
S	Changes
B	MSUF Highlights uses one shared immutable catalog and Blizzard's native exact-ID candidate filtering, with no MiniAuras dependency, polling, or recurring roster scans.
B	The Assistant now understands German negative determiners, colloquial removal requests, and double negatives, can switch all supported MSUF or Blizzard Unit Frames globally, and retries zero-result setting searches with registered synonyms.
B	Assistant Aura actions accept enchant-related inputs and route Aura filter and blacklist requests more precisely.
B	Exact Assistant searches recognize registry aliases and complete portrait-control labels.
B	Typed HEX colors in the compact color picker now commit on Enter through the same apply path as the visual picker.
B	Removed the experimental built-in Rogue APEX developer helper and its retired settings, menu controls, Assistant registrations, and generated metadata.
B	The Group Frame preview roster now includes B3NZII.
S	Fixes & Performance
B	The Player Castbar now ignores interrupted or failed terminal events when no real cast is active, preventing false "Interrupted" flashes during rapid instant-cast spam while preserving normal cast, channel, vehicle, and Empower feedback.
B	Focus interrupt and cast trackers reinitialize after the active profile and frames become available during startup.
B	Focus Kick castbar state follows the icon lifecycle and clears stale Focus cast ownership when the combined display is disabled.
B	Party Frames now honor the configured Units per column and Max columns values instead of forcing a single secure column, including future combat-safe secure-header capacity.
B	Live Party, Raid, and Mythic Group Frame blocks clamp their actual rendered footprint across scale and anchor combinations without rewriting SavedVariables; Edit Mode and previews keep the configured point semantics, and unavailable protected geometry fails closed.
B	Party-style Arena Group Frames fail open to Blizzard's secure roster while the Arena or Shuffle roster is temporarily incomplete instead of publishing an unusable partial name list.
B	Group Range Fade re-queries the bound member on native range events in PvP instances and refreshes its event route when the instance context changes.
B	Unit Range Fade reuses unchanged poll sets across movement and identity edges instead of rebuilding or duplicating scheduler work.
B	Player Power current-value text retains its resolved resource identity through form, vehicle, and explicit Mana handoffs.
B	The Player Resting indicator refreshes when its frame becomes visible after a hidden zoning transition, without adding polling or permanent update work.
B	Aura-name fallback scans coalesce to one pending unit scan and skip update-only or removal-only events that cannot resolve a new alias.
B	Heal-prediction stripes use a specialized full-health path and avoid redundant secret checks and overflow work.
B	Assistant ambiguity handling fails closed for conflicting colors, cross-frame wording, contradictory movement, partial compound commands, and misleading numbers in control labels instead of applying unrelated settings.
B	Exact setting, location, and purpose questions outrank generic concept guidance so profile-copy, Aura, status-indicator, castbar, and frame-specific requests reach their precise owner.
B	Safe Assistant questions preserve their original polarity and capability intent across page-context routing instead of becoming setting changes.
B	Full portrait control wording resolves to the intended Unit or Group Frame portrait control.
B	Read-only Assistant definition, location, relationship, and diagnostic requests stay off broad mutation indexes, while explicit numeric movement remains on bounded routes.
B	Assistant clarification choices survive repeated classification instead of being lost through a cached provisional read-only result.
B	The Assistant's unloaded-Menu Group copy path now mirrors the native chunked health and power fill fields while excluding anchor and migration-only state.
B	Exact-ID group buffs remain available on follower-dungeon Party NPCs under Blizzard's Retail group-member identity contract instead of being hidden by the old assist gate.
B	Durationless curated states such as Shroud recipient membership bypass generic Hide Permanent and Maximum Duration restrictions, while every other Group Aura filter keeps the saved restrictions.
B	Exact-ID candidate filters are installed before any broad native filter transition, avoiding an intermediate unrestricted Helpful-aura refresh.
E	6.12	2026-08-23	
S	Highlights
K	Boss Range Fade can now update up to 20 times per second. The new Boss update-rate slider keeps the adaptive standard cadence at zero or continuously checks visible Boss Frames from 1 through 20 updates per second.	uf_boss	boss range update rate	Updates per second	range_fade	menu2.uf_boss.unit.range_fade.update_rate	boss.rangeFadeUpdateRate			
K	Class Resources can now keep Player Power Automatic or explicitly display Mana. The new Displayed resource dropdown preserves the existing class/spec behavior in Automatic mode, while Mana keeps the Player power surface on its Mana pool whenever the character has one.	classpower	mana automatic displayed resource	Displayed resource	classpower_detached_power	menu2.classpower.advanced.detached.power.layout.resource.source	player.playerPowerSource	classPowerWorkspace	power	
K	Class Resource text can now show Current, Maximum, or Current / Maximum. The new Resource text selector keeps Automatic as the untouched resource-specific default, while explicit modes change only the central resource value.	classpower	class resource text mode	Resource text	classpower_visuals	menu2.classpower.advanced.style.text.mode	bars.classPowerTextMode	classPowerWorkspace	class	
L	MiniAuras and MiniCC now work with MSUF Party and Raid Frames again. The event-driven frame provider refreshes only when the authoritative Group Frame registry changes, without polling the roster or frame list.
S	Changes
B	Added Automatic, Current, Maximum, and Current / Maximum formats for the central Class Resource value. Rune timers, Ebon Might duration, and the Ironfur stack counter retain their native formats; previews and the Assistant mirror the selected mode.
B	The Player Power resource selector is shared between Player Power and Class Resources, follows vehicle-resource handoffs, and is supported by previews, reset/undo history, search, and the Assistant.
B	Preserve Raid Groups now creates a separate secure header for each physical raid subgroup, retaining empty subgroup geometry and the selected Index, Name, or Role sorting inside each group. Scanning, Edit Mode bounds, visibility, and runtime layout cover every active subgroup header.
B	Retired unused legacy Class Resource text-format fields from existing profiles and generated fallback metadata.
S	Fixes & Performance
B	One-icon aura lanes now use Blizzard's one-frame AuraSlot primitive instead of allocating a ten-frame AuraGroup pool; weapon-enchant and custom-priority lanes keep their specialized group behavior.
B	Aura identity-event topology changes are batched across secure Group Frame header scans, resolved aura-name registrations survive unchanged layout refreshes, and redundant native full-aura refreshes were removed.
B	Target name and health text now resolve protected PvP class tokens through Blizzard's native class-color object without comparing or caching secret-backed RGB values.
B	Standard Boss Range Fade retains its adaptive 0.75/2-second checks, while a custom rate accelerates only visible Boss Frames through the existing scheduler. Custom rates are visually distinguished and show a once-per-menu-session performance warning.
B	Boss encounter lifecycle bursts now coalesce Unit Frame identity, AuraContainer identity, and Range Fade reconciliation into next-frame refreshes instead of repeating synchronous work for every Boss token.
B	Group threat-role changes refresh only the affected border and corner-indicator domains, and Group Adapter header scans retain their standalone single-header fallback.
B	Rounded native dispel-overlay masks are fully configured before Blizzard takes ownership and are recreated through the cold Auras3 refresh path after rounded-frame setting or media changes.
B	The global Castbar preview canvas is taller so below-bar text, thick outlines, and vertical icon offsets are no longer clipped.
B	The GCD indicator now rejects protected or otherwise non-plain spell IDs before lookup instead of allowing them into Lua table indexing.
B	Explicit Player Mana ownership no longer creates a duplicate Alternative Mana bar, survives vehicle and module lifecycle transitions, and keeps live bars, text, colors, Class Resource previews, and Unit Frame previews on the same displayed resource.
B	Class Resource, Player HP, Alternative Mana, detached-power width, and power-text controls now refresh their dependent enabled states immediately after changes, resets, undo, or Assistant application.
B	Gameplay configuration caching now follows the active profile table, and a failed gameplay apply can no longer leave later apply requests permanently blocked.
B	See New Features now reports the correct compact and full-history version ranges for 6.11.
E	6.11	2026-08-21	
S	Highlights
K	Expanded Buff Tracking is back for Custom 1-3 aura containers. Every whitelisted spell keeps a fixed slot, missing buffs show as dimmed placeholders, and the same slots can securely cast spells or use bound items when clicked.	uf_player	buff reminder fixed slots	Buff Reminder	auras	menu2.uf_player.auras.unit-workspace.container-selector	auras3.player.custom1.placed.reminderEnabled	unitAuraWorkspace	custom1_reminder	
S	Changes
B	Buff Reminder accepts Spell IDs, spell links, item links, and separate tracked-spell/item-action pairs. Player reminders can also track Main Hand and Off Hand temporary enchants, filter out spells the current character cannot apply, and pin shared consumables with Always show.
B	Main Hand and Off Hand enchant reminders now show their remaining time and a shaped cooldown swipe. A configurable 5-240 minute duration keeps the swipe proportional after login or reload, while the native duration binding updates without polling.
B	Reminder slots follow whitelist order, preserve their positions as auras appear or expire, and keep their secure click bindings fixed outside combat without polling or recurring aura reads.
B	Localized the complete Buff Reminder setup, whitelist actions, weapon-enchant controls, status text, and tooltips across all 12 supported locales.
B	The Assistant can now execute explicit multi-control requests clause by clause, including comma-separated and shared-scope commands, while continuing to fail closed for questions, planning requests, incomplete values, and ambiguous fragments.
B	Menu pages, accordion sections, and Back/Forward navigation now switch immediately without transition fades or a recurring discovery pulse.
S	Fixes & Performance
B	Fixed Friendly Target Range Fade becoming inaccurate in instanced combat when Blizzard temporarily stops returning a fresh range result. MSUF now keeps the last authoritative result until a native range event or a real target change supplies a replacement, without adding polling, timers, or an open-world fallback path.
B	Castbars reuse unchanged manager topology and boss-frame geometry validation, resolve cast activity once per update, and share the player's plain interrupt-cooldown status across same-frame Target, Focus, and Boss refreshes.
B	Player-first role-sorted Party Frames now wait for a complete Arena roster before publishing their secure name list and refresh on Arena match-state and unit-name transitions; the additional listeners remain disabled in PvE.
B	The Assistant no longer mistakes player-count ranges inside Group Frame scale labels (such as 1-10 Players) for a requested value when none was supplied.
B	Fixed Elemental Shamans seeing Maelstrom on both resource bars. While Maelstrom owns the Class Resource row, the Player power bar now consistently displays Mana across fill, current value, maximum, percentage, text color, and event filtering; disabling that row or entering a vehicle restores the primary resource.
B	Applied the same resource-ownership transition to Shadow Priest Mana/Insanity and cleared both overrides when the Class Resource module shuts down.
B	Made third-party cooldown-viewer and external-frame anchoring safe when 12.1 returns protected geometry. MSUF validates foreign frames once, shares one stable proxy between Unit Frames, and freezes that proxy at the combat edge instead of repeatedly touching every consumer.
B	Boss castbars now prewarm at most one hidden bar per rendered frame when an encounter starts, avoiding one large synchronous layout burst while retaining authoritative validation when a real cast begins.
B	Aura-name fallback scans are coalesced to one frame and permanently retire each resolved alias until the container configuration changes, removing repeated name lookups from unrelated full aura updates.
B	Aura menu search now opens the Filters tool correctly for Player Defensives and Target Dots instead of falling back to Setup.
B	Rounded Unit Frames no longer read the protected parent of Blizzard-owned dispel-overlay textures; the safe owner is captured before the region becomes forbidden and reused when masks are applied.
B	Group Frame previews keep their generated character names when ordinary player-unit events refresh the dummy frames outside Edit Mode.
E	6.1	2026-08-19	
S	Highlights
K	The Raid Group indicator now has its own Size slider in Status icons, on every frame that can show it. It used to render at the frame's name font size with no way to change it; an untouched profile keeps that size, so nothing moves until you drag the slider.	uf_player	raid group size	Size	status_icons	menu2.uf_player.unit.status.selected.size	player.raidGroupNameSize	unitStatus	raidgroupname	
S	Changes
B	Separated the Augmentation Evoker resources: Ebon Might now renders on the Player power bar, Essence is an ordinary Class Resource, and Mana moves to Alternative Mana. The Ebon Might bar takes its height, position, texture, background, border and text from the Player Power settings; only its fill colour still comes from the Ebon Might colour entry.
B	Class Resource width, offsets, pixel snapping and cooldown anchoring finally apply to an Augmentation Evoker's Essence bar; it used to silently copy the power bar's width and anchor and ignore those settings.
B	Turning the Player Power bar off now also turns off the Ebon Might display instead of leaving an empty bar behind.
B	Ebon Might's bar and duration text follow live setting changes instead of freezing at the values they had when the native aura slot was first created.
B	Added a Power width slider to the Class Resources > Player Power card, where Width mode "Manual" previously had no width to set. Dragging it releases *Sync width to Class Resource*, because that sync outranks an explicit width.
B	Switching the Active profile now offers a UI reload: frames re-apply at once, but settings that are only read at load time otherwise keep the old profile's values until the next reload.
B	The group preview LAYERS chips now apply to the preview frames drawn on screen as well as to the preview box in the menu, and Shift-click solo shows only that one element on them.
B	Cooldown and stack numbers on the preview's aura icons follow the CD/Stack chip, and the chip is greyed out when no enabled aura lane prints a timer or stack count.
S	Fixes & Performance
B	Power text on the Target, Focus, Pet and Boss frames follows the unit you are actually on again. With *Colour power text by type* enabled the colour was resolved once and then kept across every target change, so a Focus or Rage target could stay on the previous target's colour, or sit on Mana blue for the rest of the session (#125). Frames with the power bar switched off were affected the most, because they had no bar to take fresh resource data from.
B	Power text no longer falls back to the Mana colour when a unit reports no resource at all. It renders the configured text colour instead, which is what those slots show with colour by power type switched off.
B	Boss frames no longer freeze at the range fade they happened to have when the pull started. Boss units have no range event of their own, so the periodic check behind *Enable Range Fade* now keeps running in combat instead of stopping at the encounter start.
B	The range fade check now retires completely once nothing is left to sample. Only units MSUF has no range event for keep the timer running, so a state without such a unit costs nothing while idle instead of waking up every 0.75 to 2 seconds.
B	The Assistant can see and set the Power width slider again. Its generated control schema had not been rebuilt since the slider landed, so the one control added this cycle was missing from everything the Assistant can reach by name.
B	The Assistant can now drive the Active auras on this frame dropdown in the blacklist workspace. It was the only control in that section it could not see, so a live scan could be started and blocked by hand but not by request.
B	Aura name resolution compiles its alias list once per container instead of rebuilding an iterator on every event, which is the hot path whenever the client falls back to a full aura update in a raid.
B	The over-absorb glow decides once per render pass whether the absorb value is protected, instead of re-checking it at every branch that writes to the bar.
B	Fixed a spell indicator's health-bar highlight covering the player name and the aura icons on live Group Frames, while the menu preview drew the same effect correctly underneath (#123). The effect rode along whenever its native aura container was re-levelled, so opening the settings or changing zone could flip the order either way; it now keeps the Layer it was configured with.
B	Full-Frame effect previews in the Group preview and in Edit Mode now paint through the same renderer the frames use, so Glow shows its real halo instead of four flat edges and Pulse animates with its live opacity.
B	Changing a spell indicator's Display as shape now re-gates that section right away; controls belonging to the previous shape, such as Icon Effect, could stay visible until an unrelated click refreshed the page.
B	Colour changes on the Colors page now repaint the Resources strip in the preview immediately instead of leaving it on the previous colours until the tab was rebuilt.
B	Fixed a raid frame block not staying where it was placed in Edit Mode: the saved position was converted between two internal formats with mismatched roster counts and drifted by up to 162 pixels, and a click that never moved could permanently lock the conversion out.
B	Long castbar spell names are now shortened with a visible ellipsis that respects the bar width instead of being clipped by the renderer at an unpredictable spot (#121); a 23-character name could previously disappear completely under a 25-character limit, because the client cuts a bounded line at a glyph-dependent position.
B	Turning off a castbar's cast time hands those pixels back to the spell name instead of leaving the gap reserved, so names truncate far less often.
B	Fixed an Augmentation Evoker's player health bar shrinking by the extra composite height, and the power bar showing frozen Mana numbers under the Ebon Might duration text.
B	If the UI starts in combat and the native aura container cannot be created, an Augmentation Evoker's power bar falls back to a normal Mana bar and retries after combat instead of showing an empty bar.
B	The raid preview shows the correct group number on each preview frame instead of numbering members 1-5 within every group.
B	The power colour swatch on the Global Fonts page shows an Augmentation Evoker's real power token instead of a hard-coded Essence colour.
B	The castbar name shortening no longer builds a cache key string on every text write.
E	6.09	2026-08-17	
S	Highlights
K	Added dynamic Custom Priority ordering for Dots on target and Custom 1-3 aura containers, keeping the configured spell order compact and stable as tracked auras appear or expire.	uf_target	dots on target custom priority	Custom Priority	auras	menu2.uf_target.auras.unit-workspace.container-selector	auras3.target.custom4.placed.sortMethod	unitAuraWorkspace	custom4_behavior	
K	Added a combat aura scanner to the Unitframe blacklist workspace: one click closes the menu, keeps capturing every blockable aura with its icon until combat ends, then reopens the menu with the collected list, ready to block.	uf_target	target debuff blacklist	Combat scan	auras	menu2.uf_target.auras.unit-workspace.container-selector	auras3.target.debuff.blacklist.hidePermanent	unitAuraWorkspace	debuff_blacklist	
K	Manual blacklist entries are now verified by Spell ID against the live unit: when your cast's ID differs from the aura's actual ID, MSUF warns and offers to block the real aura ID instead.	uf_target	target debuff blacklist	Blacklist	auras	menu2.uf_target.auras.unit-workspace.container-selector	auras3.target.debuff.blacklist.hidePermanent	unitAuraWorkspace	debuff_blacklist	
K	Added an optional Show spell IDs in aura tooltips toggle that keeps the native 12.1 tooltip option enabled across logins.	opt_misc	spell ids	Aura tooltip spell IDs	misc_tooltips	menu2.opt.misc.global.setting.tooltip.show.aura.spell.ids	general.tooltipShowAuraSpellIDs			
K	Added an optional Boss Number status indicator so boss frames can show their encounter index directly on the frame.	uf_boss	boss number	Boss Number	status_icons	menu2.uf_boss.unit.status.selected.enabled	boss.showBossNumberIndicator	unitStatus	bossNumber	
S	Changes
B	Moved aura ordering out of Style into dedicated, scope-aware Ordering workspaces for Unit Frames, Group Frames, custom aura containers, and external defensives, with draggable priority rows that snap to their new slot.
B	Added a live Active auras on this frame dropdown to the blacklist with one-click blocking, a Rescan button, and a session capture list; scans run only on click.
B	Extended the Maximum duration filter to every aura lane on unit and group frames, including Buffs, Tracked Buffs, and External Defensives.
B	Reworked pandemic-window Full-Frame effects for tracked DoTs to bind to the visible aura buttons themselves, including portrait mode.
B	Replaced Aura list scrollbars with the consistent MSUF scrollbar style and exposed Ordering options directly without a redundant accordion.
B	Added Blizzard's NEW badge to the See New Features button, shown until the bundled release notes have been opened.
B	Added Deathstalker's Mark for Rogues and Atmospheric Exposure for Druids to the tracked target-effect presets, and corrected the Balance Druid presets for Moonfire (164812), Sunfire (164815), and Atmospheric Exposure (430589).
S	Fixes & Performance
B	Fixed the combat timer not being movable while its position was unlocked.
B	Added a tooltip to the combat timer's Lock position toggle explaining how positioning works.
B	Fixed the Combat Enter/Leave text vanishing after every combat transition while unlocked; it now stays visible as its movable handle.
B	Fixed gameplay mover offsets drifting when the moved element was anchored to a scaled frame, and dragging a mover now repaints its X/Y sliders live.
B	Scanning respects Blizzard's instanced-content restrictions: encounter, Mythic+, and PvP lockdowns show a clear notice pointing to the curated presets and resume automatically instead of erroring.
B	Scan results state how many auras Blizzard hides as secret; hidden auras cannot be identified or blocked by any addon, so everything blockable is always captured.
B	Fixed Edit Mode arrow-key nudging for Custom 1-4 aura containers, including shared boss-frame positioning.
B	Fixed Spell Indicator controls from an inactive display type remaining visible after selection or preview changes.
B	Kept Custom Priority ordering and blacklist scanning fully event- and click-driven: no polling, no recurring OnUpdate work, and nothing added to combat hotpaths.
E	6.08	2026-08-16	
S	Highlights
K	Added optional profile-wide custom colors for Magic, Curse, Disease, Poison, and Bleed across Unit and Group Frame dispel visuals while preserving Blizzard's native defaults whenever no override is enabled.	opt_colors	magic dispel color	Magic color	colors_auras	menu2.opt.colors.advanced.auras.dispel.magic.color	general.dispelTypeColorOverrides.Magic			
K	Added an optional, class-colored interrupter name beside the castbar's interrupted state.	uf_target	show interrupter name	Show interrupter name	castbar	menu2.uf_target.unit.castbar.show_interrupt_source	target.showInterruptSource	unitCastbarTab	general	
K	Added configurable AFK timers to Unit and Group Frame status text.	uf_player	afk timer	AFK Timer	status_icons	menu2.uf_player.unit.status.selected.enabled	player.statusAFKTimerEnabled	unitStatus	statusAFKTimer	
K	Added an optional Player Frame Stance text indicator for warrior stances, paladin auras, druid forms, and other native stance-bar forms.	uf_player	stance	Stance	status_icons	menu2.uf_player.unit.status.selected.enabled	player.showStanceIndicator	unitStatus	stance	
K	Added explicit Uniform and Width & height portrait sizing modes for Unit and Group Frames while preserving existing portrait geometry during migration.	uf_player	portrait size mode	Size mode	portrait	menu2.uf_player.unit.portrait.portraitsizemode	player.portraitSizeMode	unitPortraitTab	geometry	
K	Added configurable edge softness for circular, rounded, and diamond portraits, with matching Unit Frame, Group Frame, and preview rendering.	uf_player	portrait edge softness	Portrait edge softness	portrait	menu2.uf_player.unit.portrait.portraitedgesoftness	player.portraitEdgeSoftness	unitPortraitTab	border	
S	Changes
B	Added an optional Slug font rendering mode for clearer, more consistent text across Unit Frames, Group Frames, Castbars, Class Resources, and other MSUF text.
B	Applied custom Dispel colors consistently to Unit Dispel Overlays, Group Dispel Overlays, Dispel Highlight Borders, MSUF Dispel symbols, Edit Mode, and every matching Menu preview.
B	Added ::: color shortcuts to Unit Dispel Overlay, Group Dispel Overlay, and Highlight Borders for direct access to the matching global Dispel colors.
B	Kept original Blizzard and MSUF Dispel artwork for default colors; tint-neutral MSUF symbol assets are selected only for Dispel types with an active custom override.
B	Replaced the toolbar's New Task action with a dedicated See New Features changelog page. Highlighted feature sentences now link directly to their exact MSUF Menu controls and subcategories.
B	Localized the new Dispel colors, AFK timer, stance, portrait sizing, portrait edge-softness, and related controls across all 12 supported locales.
B	Updated Assistant registrations, profile behavior, copy/reset handling, search routing, generated coverage data, and static search data for the new controls.
B	Added daily GitHub synchronization from Retail main to the Classic repository, clearer sync-failure reporting, and required versioned Classic validation.
B	Added manual release-channel recovery support to the GitHub release workflow.
S	Fixes & Performance
B	Updated Spell Indicator filters in place through Blizzard's public AuraSlot setter, avoiding unnecessary restricted AuraButton and container rebuilds when only a friendly/hostile filter changes.
B	Fixed custom MSUF Dispel symbols becoming black or incorrectly multiplied after recoloring. Custom overrides now use tint-neutral, alpha-identical companions, while unchanged colors continue using the original assets.
B	Fixed Group Frame absorb overlays ignoring the configured opacity.
B	Fixed aura icon zoom scaling when a Debuff border is active, including runtime and preview rendering.
B	Fixed the Castbar General tab height after adding the interrupter-name option.
B	Changed Target and Focus castbar identity refreshes from deferred callbacks to direct synchronous updates.
B	Cleared the castbar driver's unused OnUpdate script once during construction instead of repeating the native transition on target swaps.
B	Fixed player Unit Frames showing the fallback blue or another incorrect health color for identity-restricted PvP targets by routing every player class through Blizzard's native secret-safe class-color pipeline.
B	Fixed restricted Race and Class status text showing a unit name or blank value by using Blizzard's stable identity return directly when localized identity text is protected.
B	Streamlined Unit Frame identity refreshes across bars, portraits, status text, regular text, and range fading so unchanged identity state avoids redundant work.
B	Skipped player-only nickname-provider APIs for NPC units while retaining supported NPC nickname sources.
B	Fixed Arena Group Frames using Raid instead of Party configuration across runtime, Blizzard-frame ownership, Edit Mode, and previews.
B	Fixed exact-ID aura indicators mixing friendly and hostile filters after switching targets.
B	Limited PvP indicator runtime to Arenas, Battlegrounds, and War Mode, removing unrelated faction and PvP-timer event traffic outside those modes.
E	6.07	2026-08-15	
S	Highlights
B	Expanded Texture Layers into three independently configurable, HP-reactive decoration slots with shared gradients, threshold colors, opacity rules, target/combat conditions, presets, and runtime-faithful previews.
B	Added League of Legends-style Health and Power loss feedback for Unit and Group Frames. Bars update immediately while a configurable trailing chunk shows recently lost Health or spent Power without polling.
B	Added profile-wide controls for Blizzard's Player Buff Frame and normal Debuff icons while keeping Private Auras and Deadly Debuff warnings available.
S	Changes
B	Added direct Edit Mode popup controls for Custom Aura 1-4, Dots on Target, and Player Defensive Buffs, including position, size, spacing, reset, undo, Boss synchronization, and Menu focus.
B	Restored Spell Indicator bars with Blizzard's native aura-duration StatusBar, configurable growth direction, smoothing, timer text, geometry, color, alpha, and layer.
B	Increased the Menu Back and Forward buttons for easier navigation.
S	Fixes & Performance
B	Fixed Group Aura lanes and Spell Indicators remaining visible for offline, phased, distant-map, or different-instance members. Presence updates remain coalesced and event-driven.
B	Fixed Unit Aura preview handles requiring a second click before their X/Y controls appeared after switching lanes. The first click now survives the settings-page rebuild.
B	Fixed Target of Target identity and color events being routed through the Target frame without unit filtering. Updates now listen only to targettarget, and foreign unit events can no longer recolor the Target health bar.
B	Fixed Texture Layer controls writing to the wrong slot and protected HP-driven alpha values being cached or compared from Lua.
B	Fixed Spell Indicator icon, bar, glow, and full-frame effect ownership, opacity, cleanup, preview parity, and layer ordering.
B	Fixed Level, Race, Class, and other name-relative status text drifting away from shortened or repositioned Unit Frame names.
B	Fixed stale Player portraits, Unit Aura settings writing to the wrong lane, and Objective Tracker state leaking through MSUF's Edit Mode bridge.
B	Fixed Class Resource preview text handles becoming trapped behind higher-layer bar visuals.
E	6.06	2026-08-13	
S	Changes
B	Added a Non-Player Auras Debuff filter for Unit and Group Frames, including Menu, profile import, diagnostics, and Assistant support. It keeps encounter and environment Debuffs while excluding effects caused by players or player pets.
S	Fixes & Performance
B	Fixed an edge case where Player, Target, Boss, and other Unit Frame health text remained hidden after importing profiles with a conflicting obsolete visibility value. Current profile settings now always win, while legacy-only profiles retain their previous behavior without profile rewrites or recurring runtime work.
B	Fixed the MSUF Game Menu button using mismatched dimensions and styling. It now follows the active Game Menu button template, size, font, and EllesmereUI skin without stretching.
E	6.05	2026-08-13	
S	Highlights
B	Reworked Augmentation Evoker resources into one coherent Player Power surface: segmented Essence remains visible while Ebon Might uses its own native duration row. Runtime, embedded and detached layouts, rounded styling, text layers, Menu previews, search, and the Assistant now share the same geometry and ownership.
S	Changes
B	Added Unit Frame load conditions for No target and Out of combat and no target, including Copy To, search, diagnostics, and Assistant control.
B	Added a dedicated Class Resource text layer so resource numbers, Rune times, and Ebon Might duration text can be ordered independently from the resource bar and normal Player Power text.
B	Added a delayed warning with a direct settings shortcut when Unit Frames are configured to follow Essential Cooldowns but no supported Blizzard or third-party cooldown anchor is active.
S	Fixes & Performance
B	Fixed Spell Icon Full-Frame Effects ignoring their configured element layer. Effects now use a frame-local surface so their 0-30 layer orders correctly against bars, text, and other Unit Frame elements.
B	Fixed helpful and hostile Group Aura owners retaining invalid exact-ID assignments after assistability, roster-presence, or instance transitions. Updates remain event-driven and fail closed without polling or restricted Aura reads.
B	Fixed Interrupt Ready colors and Focus Kick state becoming stale when a protected cooldown completed. MSUF now uses Blizzard's native duration completion callback with a one-shot fallback and ignores unrelated cooldown events.
B	Fixed Group Range Fade briefly treating members from another instance or phase as in range after portal and party-presence transitions.
B	Fixed Castbars jumping when switching between Unit Frame anchoring and independent Edit Mode placement.
B	Fixed later canonical Aura profile revisions being mistaken for legacy data eligible for the original Aura reset.
B	Refreshed cached Menu pages when reopening MSUF, made exported profile strings immediately selectable for copying, and exposed the HEX value in the compact color picker.
B	Improved Assistant handling for direct control wording, target-aware visibility requests, outline sizing, background textures, and maximum-health-loss textures.
E	6.04	2026-08-13	
S	Highlights
B	Reworked Unit Frame Auras around explicit lane ownership. Every Buff and Debuff lane now owns its exact layout, filtering, text, effect, and visibility settings, while icon appearance remains global by Aura type. Existing profiles retain their visible setup, and runtime, Menu, Edit Mode, search, and the Assistant now use the same ownership model.
B	Added a profile-specific option to disable Northern Sky Raid Tools nicknames on MSUF frames without changing NSRT or its settings. The integration remains enabled by default and can also be controlled through the Assistant.
S	Fixes & Performance
B	Reduced recurring work on frequent Health and Texture Layer events. Health prediction and text followers now skip already-pending updates, while dynamic Texture Layers refresh only affected slots, use color-only updates where possible, and reuse their runtime objects.
B	Fixed the Elite Indicator missing from Unit Frame previews. Elite, Rare Elite, Rare, and Boss classifications now use their matching Blizzard icons in runtime and previews while sharing one position, size, and layer.
B	Fixed identity-dependent Aura displays becoming stale after taxi transitions and helpful Group auras remaining visible when their caster identity could no longer be verified out of range. The existing range and lifecycle events now refresh them without polling.
B	Fixed sorted or filtered Raid headers temporarily omitting roster members when unit-name data lagged behind the authoritative Raid roster. MSUF now waits for a complete name list and otherwise falls back to Blizzard's native roster path.
B	Fixed Tracked Buffs silently inheriting the normal Buff container's sort method and direction instead of using their own ordering.
B	Fixed Group Frame preview borders not repainting immediately, and fixed rounded borders overwriting active Aggro or Dispel test colors after the preview refresh.
B	Kept reload-required popups above the MSUF options window and expanded Unit Frame Basics sections so their controls no longer clip.
B	Improved the disabled Options-module error so it tells the user to enable MSUF Options in Blizzard's AddOns menu.
E	6.03	2026-08-12	
S	Highlights
B	Track any group buff from any specialization. Group Frame Spell Icons now provide a shared All Specs workspace, so entries such as Feint can be configured once and remain active across every character specialization.
S	Changes
B	Multi-Spec now exposes all 40 Retail specializations. Custom Aura IDs can also be added to an individual specialization, allowing a Holy Priest configuration, for example, to track Feint (1966) on another group member while Only show my casts is disabled.
B	Added a curated, class-wide Big Defensive Spell-ID filter for friendly Unit and Group Frames, with Blizzard's native classification as the restricted-data fallback. Aura classification choices are now mutually exclusive while Only mine and Also include nameplate-only remain explicit modifiers, and Menu, search, and the Assistant share the same contract.
B	Added direct Assistant control and cold-path diagnostics for Unit Frame Buff and Debuff Full-Frame Effects. Menu and Assistant now share the same effect choices without polling or reading protected native Aura visibility.
S	Fixes & Performance
B	Fixed Target of Target and Focus Target health bars and names losing class colors when WoW protects dependent-unit class data in combat. Protected colors now flow directly through Blizzard-native color sinks without polling or persistent secret-value caches.
B	Fixed Health and Power gradients missing or differing in Unit and Group previews. Embedded, detached, and rounded Power previews now reuse the same gradient composition as runtime rendering.
B	Fixed Level, Race, and Class text in Unit Frame previews using the default preview font instead of the selected unit font.
B	Made Cleanse Border changes request the required UI reload.
B	Kept the Player Castbar provider selectable in the Bars menu.
B	Fixed native Aura containers triggering a forbidden EventRegistrations error during Unit Frame aura setup.
B	Improved the ownership handoff between MSUF and Blizzard Party/Raid frames. Provider and fallback changes now return frames reliably through Blizzard's own lifecycle and request the required UI reload.
B	Fixed Clique and other click-cast providers losing their Unit Frame bindings after profile or configuration updates. MSUF now preserves provider-owned secure click attributes after the initial fallback setup.
B	Isolated Group Spell Indicator preview positions from live saved positions.
B	Restored continuous Devourer class-resource updates and removed obsolete partial-update ownership from the resource pipeline.
B	Fixed Icicles showing an Aura icon over Class Resources or retaining incorrect stack counts. Icicles now refreshes the exact player Aura on each Aura change, while protected Icicle and Maelstrom Weapon counts fill their pips through Blizzard's native StatusBar clamping without Lua comparisons.
B	Fixed Tip of the Spear showing incorrect stacks after current Survival Hunter spenders and Takedown with Twin Fangs. Stack tracking now also expires correctly without protected Aura reads.
B	Fixed native Auras, Spell Indicators, and Aura-based Class Resources becoming stale or retaining incorrect durations after cinematics and entering the world. Lifecycle refreshes are now coalesced and event-driven without polling.
B	Refreshed Unit Frame names immediately after anchor changes.
B	Restored live Group frames correctly after preview roster handoffs.
B	Honored configured Aura layers for fixed Group slots.
B	Fixed the animated Resting symbol trying to use an unavailable Blizzard atlas; unsupported clients now fall back safely.
B	Fixed Unit Frame Edit Mode quick actions applying stale compiled settings after size, position, reset, copy, or detached Power changes.
E	6.02	2026-08-11	
S	WoW 12.1 Release Highlights
B	Split Unit Preview Buffs and Debuffs into independent layers with correct handle-to-menu routing, and expanded the frame-local Debuff blacklist presets.
B	Added Blizzard-native Ebon Might duration text plus safe, independently configurable Alternative Mana width geometry across runtime, previews, search, and the Assistant.
B	Made Blizzard's animated Resting symbol part of the fresh default profile while preserving existing profile choices and live Resting state.
B	Reworked the upgrade-highlight tour around real Back/Forward navigation and added Assistant commands that can restart a skipped or completed tour.
S	Fixes & Performance
B	Fixed nickname-provider fallback refreshes so updated names reach the correct Unit and Group Frames without broad polling.
B	Guarded secret Player Health values before Class Resource logic can inspect them in combat.
B	Fixed Texture Layer target refreshes, rounded clipping, true-outline geometry, rounded preview edges, and Castbar preview text positions after live setting changes.
]==]

local strfind, strsub = string.find, string.sub
local function NextField(line, pos)
    if not pos then return "", nil end
    local tab = strfind(line, "\t", pos, true)
    if not tab then return strsub(line, pos), nil end
    return strsub(line, pos, tab - 1), tab + 1
end
local function DecodeEntries()
    local entries, curEntry, curBullets = {}, nil, nil
    for line in payload:gmatch("([^\n]+)") do
        local tag, pos = NextField(line, 1)
        if tag == "B" then
            curBullets[#curBullets + 1] = strsub(line, pos)
        elseif tag == "L" then
            curBullets[#curBullets + 1] = { text = strsub(line, pos), linkless = true }
        elseif tag == "K" then
            local text, pageKey, query, label, sectionId, controlId, settingKey, prepareKind, prepareValue, semanticId
            text, pos = NextField(line, pos)
            pageKey, pos = NextField(line, pos)
            query, pos = NextField(line, pos)
            label, pos = NextField(line, pos)
            sectionId, pos = NextField(line, pos)
            controlId, pos = NextField(line, pos)
            settingKey, pos = NextField(line, pos)
            prepareKind, pos = NextField(line, pos)
            prepareValue, pos = NextField(line, pos)
            semanticId = NextField(line, pos)
            local link = {
                pageKey = pageKey, query = query, label = label,
                sectionId = sectionId, controlId = controlId, settingKey = settingKey,
            }
            if prepareKind ~= "" then link.prepareKind, link.prepareValue = prepareKind, prepareValue end
            if semanticId ~= "" then link.semanticId = semanticId end
            curBullets[#curBullets + 1] = { text = text, link = link }
        elseif tag == "S" then
            curBullets = {}
            local sections = curEntry.sections
            sections[#sections + 1] = { title = strsub(line, pos), bullets = curBullets }
        elseif tag == "E" then
            local ver, date, title
            ver, pos = NextField(line, pos)
            date, pos = NextField(line, pos)
            title = NextField(line, pos)
            curEntry = { version = ver, date = date, sections = {} }
            if title ~= "" then curEntry.title = title end
            entries[#entries + 1] = curEntry
        end
    end
    return entries
end
setmetatable(data, {
    __index = function(self, key)
        if key == "entries" then
            local entries = DecodeEntries()
            rawset(self, "entries", entries)
            return entries
        end
    end,
})

ns.MSUF_FullChangelog = data
ExportPublic("MSUF_FullChangelog", data)
