# Midnight Simple Unit Frames Changelog

## 8.0.0-rc1

**Welcome to MSUF 8.0! Changes since 7.10**

### Highlights

- **New Modern MSUF menu style** - Upgrading to 8.0? Choose Modern MSUF or My Current Setup when you first open the menu. You can switch styles later in Miscellaneous.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_menu_behavior","controlId":"menu2.opt.misc.global.setting.menu.appearance.preset","settingKey":"general.menuAppearancePreset","prepareKind":"","prepareValue":"","query":"Menu appearance preset","label":"Menu appearance preset"} -->
- **Improved Interactive Frame Editor** - Try long names, low health, full aura rows and long casts without changing your profile.
<!-- msuf-menu-link: none -->
- **Redesigned Setup** - Compare recommended layouts with your own and choose which frames, bars and colors to keep.
<!-- msuf-menu-link: none -->
- **All Frames** - Set shared options such as health text, compare individual changes and reset just those overrides.
<!-- msuf-menu-link: {"pageKey":"frame_defaults","sectionId":"frame_defaults","controlId":"menu2.frame.defaults.shared.show.hp","settingKey":"general.frameDefaults.showHP","prepareKind":"","prepareValue":"","query":"Show health text","label":"All Frames - Show health text"} -->
- **Expanded Edit Mode** - Shift-click frames and auras to move them together. Find covered elements in the list and check gaps as you drag.
<!-- msuf-menu-link: none -->
- **Improved Search** - Find spells by name or ID, jump to a setting or change it right in the results.
<!-- msuf-menu-link: none -->
- **Global Font Editor** - Preview fonts, outlines and shadows. Keep individual styles for selected frames.
<!-- msuf-menu-link: none -->
- **Improved Profile Imports** - Review changes before applying them and keep your own positions or fonts.
<!-- msuf-menu-link: {"pageKey":"profiles","sectionId":"profiles_io","controlId":"menu2.profiles.advanced.import.review","settingKey":"","prepareKind":"","prepareValue":"","query":"Review changes","label":"Review changes"} -->
- **Crafting Queue** - The player castbar now shows queue progress and time remaining when crafting several items.
<!-- msuf-menu-link: none -->

### New Features

- Show your own class resource on Target, even with the Player frame hidden.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"resource","controlId":"menu2.uf_target.unit.resource.show","settingKey":"bars.showTargetClassPower","prepareKind":"","prepareValue":"","query":"Class resource","label":"Target - Class resource"} -->
- Show crowd control on the Target portrait independently of other aura filters.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"portrait","controlId":"menu2.uf_target.unit.portrait.portraitcrowdcontrol","settingKey":"target.portraitCrowdControl","prepareKind":"unitPortraitTab","prepareValue":"general","query":"Crowd control in portrait","label":"Target - Crowd control in portrait"} -->
- Give your Player portrait a shield shape.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"portrait","controlId":"menu2.uf_player.unit.portrait.portraitshape","settingKey":"player.portraitShape","prepareKind":"menuTab","prepareValue":"border","query":"Shape","label":"Player - Portrait shape"} -->
- Fit artwork to your health bar and optionally include embedded power.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"texture_layer","controlId":"menu2.uf_player.unit.texture_layer.anchortarget","settingKey":"player.texLayerAnchorTarget","prepareKind":"unitTextureLayer","prepareValue":"1_setup","query":"Anchor to","label":"Player - Texture anchor"} -->
- Make the Player frame flash on heavy damage.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"texture_layer","controlId":"menu2.uf_player.unit.texture_layer.impact","settingKey":"player.texLayerImpact","prepareKind":"unitTextureLayer","prepareValue":"1_rules","query":"Flash on heavy damage","label":"Player - Flash on heavy damage"} -->
- Animate the Player frame when you gain a shield.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"texture_layer","controlId":"menu2.uf_player.unit.texture_layer.shieldpulse","settingKey":"player.texLayerShieldPulse","prepareKind":"unitTextureLayer","prepareValue":"1_rules","query":"Animate shield gains","label":"Player - Animate shield gains"} -->
- Pick an absorb icon for your health text.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"text","controlId":"menu2.uf_player.unit.text.hp.slot.absorb","settingKey":"player.hpTextCenterAbsorbIcon","prepareKind":"menuTab","prepareValue":"hp","query":"Center - Absorb","label":"Player - Absorb icon"} -->
- Attach each party member's target to their frame.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"party_targets","controlId":"menu2.gf_layout.group.field.targetsattach","settingKey":"gf_party.targetsAttach","prepareKind":"groupScope","prepareValue":"party","query":"Attach to member frames","label":"Party - Attach targets to member frames"} -->
- Highlight your party target with a soft gradient instead of a solid border.
<!-- msuf-menu-link: {"pageKey":"gf_indicators","sectionId":"indicators","controlId":"menu2.gf_indicators.group.field.targetindicatorstyle","settingKey":"gf_party.targetIndicatorStyle","prepareKind":"groupScope","prepareValue":"party","query":"Style","label":"Party - Target highlight style"} -->
- Show how much power is missing in the center text of party frames.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"text","controlId":"menu2.gf_layout.group.text.power.slot.mode","settingKey":"gf_party.powerTextCenter","prepareKind":"menuTab","prepareValue":"power","query":"Center - Power value / % / None","label":"Party - Center power text"} -->
- Show incoming heals on party pets.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"group_pets","controlId":"menu2.gf_layout.group.field.petshealprediction","settingKey":"gf_party.petsHealPrediction","prepareKind":"groupScope","prepareValue":"party","query":"Incoming pet heals","label":"Party - Incoming pet heals"} -->
- Replace the Dead label with a skull on raid frames.
<!-- msuf-menu-link: {"pageKey":"gf_layout","sectionId":"group_text","controlId":"menu2.gf_layout.group.field.deadskull","settingKey":"gf_raid.deadSkull","prepareKind":"groupScope","prepareValue":"raid","query":"Skull instead of Dead","label":"Raid - Skull instead of Dead"} -->
- Choose which damage-over-time spells to track on Target.
<!-- msuf-menu-link: {"pageKey":"uf_target","sectionId":"auras","controlId":"menu2.uf_target.auras.custom-container.custom4.dots.add","settingKey":"auras3.customContainers.perUnit.target.items.4","prepareKind":"unitAuraWorkspace","prepareValue":"custom4_dots","query":"Track DoT","label":"Target - Track DoT"} -->
- Customize the shadow behind your buff icons.
<!-- msuf-menu-link: {"pageKey":"auras3_styling","sectionId":"aura_style_appearance_buff_icon_style","controlId":"menu2.auras3_styling.auras.style.appearance.icon-style.styleshadowenabled","settingKey":"auras3.shared.appearanceIconStyles.buff.styleShadowEnabled","prepareKind":"auraStyleContainer","prepareValue":"buff","query":"Icon Shadow","label":"Buffs - Icon shadow"} -->
- Pick a color for the final channel tick.
<!-- msuf-menu-link: {"pageKey":"opt_colors","sectionId":"colors_castbar","controlId":"menu2.opt.colors.advanced.table.castbar.last.tick.color","settingKey":"general.castbarLastTickColor","prepareKind":"colorsPainterCategory","prepareValue":"cast","query":"Last channel tick color","label":"Last channel tick color"} -->
- Play a sound on each tick of supported player channels.
<!-- msuf-menu-link: {"pageKey":"opt_castbar","sectionId":"castbar_behavior","controlId":"menu2.opt.castbar.global.behavior.castbar.channel.tick.sound","settingKey":"general.castbarChannelTickSound","prepareKind":"","prepareValue":"","query":"Play a sound on channel ticks","label":"Play a sound on channel ticks"} -->
- Set the layer of your class resource to control which bar appears on top.
<!-- msuf-menu-link: {"pageKey":"classpower","sectionId":"classpower_display","controlId":"menu2.classpower.advanced.layout.level","settingKey":"bars.classPowerFrameLevelOffset","prepareKind":"classPowerWorkspace","prepareValue":"class","query":"Class Resource layer","label":"Player - Class resource layer"} -->
- Set the width of your detached Player power bar independently of health.
<!-- msuf-menu-link: {"pageKey":"uf_player","sectionId":"power_bar","controlId":"menu2.uf_player.unit.power.detachedpowerbarwidth","settingKey":"player.detachedPowerBarWidth","prepareKind":"","prepareValue":"","query":"Detached width","label":"Player - Detached power width"} -->
- Require a modifier key for unit tooltips in combat.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_tooltips","controlId":"menu2.opt.misc.global.tooltips.modifier","settingKey":"general.unitTooltipModifier","prepareKind":"","prepareValue":"","query":"Modifier key","label":"Unit tooltips - Modifier key"} -->
- Assign a shortcut to toggle Edit Mode directly in MSUF.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_key_bindings","controlId":"menu2.opt.misc.global.key.binding.toggle.editmode","settingKey":"","prepareKind":"","prepareValue":"","query":"Toggle Edit Mode","label":"Key bindings - Toggle Edit Mode"} -->

### Performance Improvements

- Party and raid frames reuse range checks and skip repeated health, power and opacity updates.
- Hidden portraits, aura rows and class resources stop doing unnecessary work in combat.
- Hidden castbars skip visual updates while focus interrupts and active timers stay current.
- Search and profile recovery use less memory by sharing repeated data.
- Dragging a slider applies fewer updates and creates one undo step.

### Other Changes

- Use local fonts and textures by entering their file paths. Restart WoW after adding new files.
- Use slanted health bar segments and customize aura shapes, borders and Pandemic effects.
- Undo and Redo remain available after closing the menu until you reload or switch profiles.
- Updated all twelve language packs, including search terms and setting descriptions.
- Anonymous usage reporting to Wago is off by default. You can opt in from the menu.
<!-- msuf-menu-link: {"pageKey":"opt_misc","sectionId":"misc_startup","controlId":"menu2.opt.misc.global.telemetry.analytics","settingKey":"","prepareKind":"","prepareValue":"","query":"Send anonymous usage data to Wago","label":"Send anonymous usage data to Wago"} -->

### Bug Fixes & Stability

- Vehicle clicks now target the unit shown on the frame.
- Switching raid difficulty or leaving a group restores the correct MSUF or Blizzard frames.
- Shields stay aligned when incoming heals are hidden or maximum health changes.
- Aura filters handle imported spell IDs correctly. Specialization changes refresh spell indicators.
- Castbars recover after interrupted or empowered casts. Resource costs appear on the correct bar.
- Arena preparation clears the previous opponent's name, health and power.
- Frames keep their anchors and scale when combat closes Edit Mode. Protected changes wait until combat ends.
- Profile sync preserves raid-specific settings. Keeping fonts on import also preserves text sizes and outlines.

### Thank You

- Thank you to everyone who tested 8.0, reported bugs and shared layouts and feedback. Enjoy MSUF 8.0!
