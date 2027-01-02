local _, MSUF = ...
local M = MSUF.MSUF2
-- Where every unit frame setting lives in the editor: the list rows (homes), their tabs and sections, and the rules that put each
-- setting of a part in one section. Generated from the checked arrangement (homes.tsv); MSUF_Menu2_UnitEditorHomes.lua reads it.
-- A section name with + is open, one with ~ is a caption over the sections after it. Rules: rules[part key]["Home/Section"] lists
-- control suffixes (the control without "menu2." and "uf_<frame>."), "suffix|field" where one suffix of a part has two homes
-- (field: the last part of the saved key); "prefix@a b" stands for "prefixa prefixb". switches name the setting a closed
-- section shows as its switch (control end or saved field); a part's own switch in its section is that section's switch anyway.
local Data = {}
M.UnitEditorHomesData = Data
local sections1 = { "+Show as", "+Set up", "+Blizzard Auras", "~Which buffs", "Show only", "Spells", "Never show", "Blacklist", "Order", "~On the icon", "Cooldown",
    "Stack count", "Duration bar", "Pandemic", "~How they look", "Rows and place", "Icon look", "Glow effect", "Bars: color and outline",
    "Bars: shape and icon" }
local sections2 = { "+Show as", "+Set up", "+Blizzard Auras", "~Which debuffs", "Show only", "Spells", "Never show", "Blacklist", "Order", "~On the icon", "Cooldown",
    "Stack count", "Duration bar", "Pandemic", "~How they look", "Rows and place", "Icon look", "Glow effect", "Bars: color and outline",
    "Bars: shape and icon" }
local sections3 = { "+Picture", "+Place and size", "+Animation", "Color and opacity", "When shown" }
Data.homes = {
    {
        key = "Whole frame", switch = "Whole frame",
        sections = { "Position", "~When it shows", "On and off", "Hide when", "Fade" },
        switches = { ["Fade"] = "oocFadeEnabled" },
    },
    {
        key = "Borders and highlights", sub = "Aggro, Dispel, outline",
        sections = { "Priority", "Aggro and highlights", "Outline" },
        labels = { Priority = "Border thickness and priority" },
        switches = { Priority = "highlight.priority.enabled", ["Aggro and highlights"] = "aggroOutlineMode" },
    },
    {
        key = "Health bar", sub = "Absorbs, heal prediction, opacity",
        sections = { "+Color", "+Texture", "+Fill direction and segments", "Health change", "Absorbs", "Heal absorbs", "Heal prediction",
            "Gradient and gloss", "Maximum-health loss", "Opacity", "Saved bar style" },
        switches = { ["Absorbs"] = "positive.enabled", ["Heal absorbs"] = "negative.enabled", ["Heal prediction"] = "prediction.enabled",
            ["Maximum-health loss"] = "tempMaxHealthEnabled" },
        styles = { ["Color"] = "color", ["Texture"] = "texture" },
    },
    {
        key = "Power bar", sub = "Gloss, border, opacity", switch = "Power",
        sections = { "+How it fills", "+What it shows", "Texture", "Gradient and gloss", "Border", "Opacity", "~Detached bar",
            "Detached: shape and place", "Detached: text", "Detached: hide when" },
    },
    {
        key = "Class resource", sub = "Alt mana, extra health, marks", switch = "Class resource",
        tabs = {
            { label = "Resource", parts = { "Class resource" },
                sections = { "+Size and place", "~Look", "Shape and texture", "Colors", "Text", "Text style", "~When it shows", "Hide when", "Druid forms",
                    "~Class", "Class extras", "Combo points", "Ignore Pain (Warrior)", "Arcane Surge (Mage)", "Ignore Pain and Arcane bar", "Example" },
            },
            { label = "Alt mana", parts = { "Alt mana bar" },
                sections = { "+Alt mana bar", "+Size and place", "Text", "Text style", "Hide when" },
                switches = { ["Alt mana bar"] = "showAltMana", ["Text"] = "altManaTextEnabled" },
            },
            { label = "Extra health", parts = { "Extra health bar" },
                sections = { "+Extra health bar", "+Size and place", "Textures and look", "Text", "Text style", "Hide when" },
                switches = { ["Extra health bar"] = "playerHPBarEnabled", ["Text"] = "playerHPBarTextEnabled" },
            },
            { label = "Marks", parts = { "Resource marks" },
                sections = { "+Marks" },
            },
        },
        switches = { ["Text"] = "classPowerShowText", ["Ignore Pain (Warrior)"] = "showIgnorePain", ["Arcane Surge (Mage)"] = "showArcaneWindow" },
    },
    {
        key = "Portrait", switch = "Portrait",
        sections = { "+Picture", "Place and size", "Zoom and rotation", "Background and opacity", "Border", "Dragon artwork" },
        styles = { ["Picture"] = "pick", ["Place and size"] = "pick" },
    },
    {
        key = "Text style", sub = "Fonts and shadow",
        sections = { "+Font", "+Shadow", "Inline Text" },
    },
    {
        key = "Name", switch = "Name and texts",
        sections = { "+On and place", "+Color", "Length and format", "Mouseover and fade" },
        switches = { ["Mouseover and fade"] = "nameTextMouseover" },
    },
    {
        key = "Health text", switch = "HP Text",
        sections = { "+Format and color", "Mouseover and fade", "~Positions", "Left", "Center", "Right" },
        switches = { ["Mouseover and fade"] = "hpTextMouseover" },
    },
    {
        key = "Power text", switch = "Power Text",
        sections = { "+Format and color", "Mouseover and fade", "~Positions", "Left", "Center", "Right" },
        switches = { ["Mouseover and fade"] = "powerTextMouseover" },
    },
    {
        key = "Buffs", auraTabs = true, customSections = sections1,
        tabs = {
            { label = "Buffs", parts = { "Buffs" }, filterTitle = "Which buffs", sections = sections1 },
            { label = "Defensive", parts = { "Defensive Buffs" }, sections = sections1 },
        },
        switches = { ["Cooldown"] = "showcooldownswipe", ["Stack count"] = "showstackcount", ["Duration bar"] = "showdurationbar" },
        styles = { ["Show as"] = "pick", ["Show only"] = "chips" },
    },
    {
        key = "Debuffs", auraTabs = true, customSections = sections2,
        tabs = {
            { label = "Debuffs", parts = { "Debuffs" }, filterTitle = "Which debuffs", sections = sections2 },
            { label = "My dots", parts = { "Dots on target" }, sections = sections2 },
        },
        switches = { ["Cooldown"] = "showcooldownswipe", ["Stack count"] = "showstackcount", ["Duration bar"] = "showdurationbar" },
        styles = { ["Show as"] = "pick", ["Show only"] = "chips" },
    },
    {
        -- Keep preview and reset on Dispel even though the border section borrows its rows from Borders and highlights.
        key = "Dispel", sub = "Highlight, border, icon", count = "dispel", focus = "Dispel",
        sections = { "+Dispel border", "Dispel highlight", "Dispel icon" },
    },
    {
        key = "Castbar", sub = "Icon, spell name, time, target", switch = "Castbar",
        sections = { "Bar", "Castbar glow", "+Color", "Size and place", "Interrupt", "~On the bar", "Icon", "Spell name", "Time",
            "Target name", "~Timer bars",
            "GCD bar", "GCD look", "GCD text", "GCD spell", "GCD time", "GCD own size",
            "Breath", "Breath look", "Breath text", "Breath own size", "Fatigue", "Fatigue look", "Fatigue text", "Fatigue own size",
            "Feign death", "Feign death look", "Feign death text", "Feign death own size", "Battle start", "Battle start look",
            "Battle start text", "Battle start own size", "Group countdown", "Group countdown look", "Group countdown text",
            "Group countdown own size",
            "~Focus", "Focus interrupt icon" },
        -- The Focus interrupt icon's switch leads its rows, as its block did on All frames (AF-B1 moved it here).
        switches = { Bar = "castbarOpositeDirectionTarget", ["Focus interrupt icon"] = "enableFocusKickIcon" },
        -- Each timer bar (Player only) folds its look, its texts and its own size in its own section.
        labels = {
            ["GCD look"] = "Look", ["GCD text"] = "Text", ["GCD own size"] = "Own size",
            ["GCD spell"] = "Spell name", ["GCD time"] = "Castbar time",
            ["Breath look"] = "Look", ["Breath text"] = "Text", ["Breath own size"] = "Own size",
            ["Fatigue look"] = "Look", ["Fatigue text"] = "Text", ["Fatigue own size"] = "Own size",
            ["Feign death look"] = "Look", ["Feign death text"] = "Text", ["Feign death own size"] = "Own size",
            ["Battle start look"] = "Look", ["Battle start text"] = "Text", ["Battle start own size"] = "Own size",
            ["Group countdown look"] = "Look", ["Group countdown text"] = "Text", ["Group countdown own size"] = "Own size",
        },
        parents = {
            ["GCD look"] = "GCD bar", ["GCD text"] = "GCD bar", ["GCD own size"] = "GCD bar",
            ["GCD spell"] = "GCD bar", ["GCD time"] = "GCD bar",
            ["Breath look"] = "Breath", ["Breath text"] = "Breath", ["Breath own size"] = "Breath",
            ["Fatigue look"] = "Fatigue", ["Fatigue text"] = "Fatigue", ["Fatigue own size"] = "Fatigue",
            ["Feign death look"] = "Feign death", ["Feign death text"] = "Feign death", ["Feign death own size"] = "Feign death",
            ["Battle start look"] = "Battle start", ["Battle start text"] = "Battle start", ["Battle start own size"] = "Battle start",
            ["Group countdown look"] = "Group countdown", ["Group countdown text"] = "Group countdown", ["Group countdown own size"] = "Group countdown",
        },
    },
    {
        key = "Status icons", sub = "Leader, combat, level, AFK …", count = "status", style = "icons",
        sections = { "Test mode" },
    },
    {
        key = "Extra textures", sub = "Your own artwork", count = "textures",
        tabs = {
            { label = "Texture 1", parts = { "Texture layer" }, sections = sections3,
            },
            { label = "Texture 2", parts = { "Texture 2" }, sections = sections3,
            },
            { label = "Texture 3", parts = { "Texture 3" }, sections = sections3,
            },
        },
    },
}
local rules = {}
Data.rules = rules
rules["Whole frame"] = {
    ["Whole frame/On and off"] = "uf_focustarget.unit.basics.enable_now unit.arena_layout.mode unit.basics.enable_now unit.basics.enabled "
        .. "unit.basics.force_blizzard_frame unit.basics.right_click_focus_in_combat unit.boss_layout.mode",
}
rules["Opacity"] = {
    ["Whole frame/Fade"] = "unit.transparency.@alpha_exclude_prediction_bars alpha_exclude_text_portrait enabled fade_in_on_show ooc_fade_alpha "
        .. "ooc_fade_enabled",
    ["Health bar/Opacity"] = "unit.transparency.@hpbaralpha hpbgalpha",
    ["Power bar/Opacity"] = "unit.transparency.@powerbaralpha powerbarbgalpha",
}
rules["Health"] = {
    ["Health bar/Gradient and gloss"] = "opt.bars.global.gloss.health.enabled opt.bars.global.gloss.health.strength "
        .. "opt.bars.global.gradient.enable.gradient opt.bars.global.gradient.health.direction.up opt.bars.global.gradient.health.strength "
        .. "opt.colors.advanced.bar.gradient.health.color opt.colors.advanced.bar.gradient.reset",
    ["Health bar/Color"] = "unit.basics.health_color_mode unit.basics.health_color unit.basics.use_player_class_color",
    ["Health bar/Saved bar style"] = "opt.bars.global.scope.override.enabled",
    ["Health bar/Fill direction and segments"] = "opt.bars.global.slanted.direction unit.basics.fill_direction unit.basics.health_tenths",
    ["Health bar/Maximum-health loss"] = "opt.bars.global.temp.max.health.@background.opacity color enabled opacity texture",
    ["Health bar/Health change"] = "unit.basics.@health_edge_style health_gain_style health_loss_style",
    ["Health bar/Texture"] = "unit.basics.health_texture unit.basics.health_background_texture",
}
rules["Visibility"] = {
    ["Whole frame/Hide when"] = "unit.load_condition.loadcondhideincombat unit.load_condition.loadcondhideingroup "
        .. "unit.load_condition.loadcondhideinhousing unit.load_condition.loadcondhideininstance unit.load_condition.loadcondhideinvehicle "
        .. "unit.load_condition.loadcondhidemounted unit.load_condition.loadcondhidenotarget unit.load_condition.loadcondhideoutofcombat "
        .. "unit.load_condition.loadcondhideoutofcombatnotarget unit.load_condition.loadcondhideresting unit.load_condition.loadcondhidesolo "
        .. "unit.load_condition.loadcondhidestealthed unit.load_condition.loadcondshowwheninjured unit.range_fade.alpha unit.range_fade.enabled "
        .. "unit.range_fade.layer_mode unit.range_fade.update_rate",
}
rules["Anchor"] = {
    ["Whole frame/Position"] = "unit.anchoring.@anchor_point anchor_to cooldown_alignment cooldown_manager cooldown_origin custom.value offsetx "
        .. "offsety relative_point",
}
rules["Alt mana bar"] = {
    ["Class resource/Alt mana bar"] = "classpower.advanced.alternative.mana.enabled",
    ["Class resource/Hide when"] = "classpower.advanced.alternative.mana.visibility.@independent out.of.combat when.empty when.full",
    ["Class resource/Size and place"] = "classpower.advanced.@alternative.mana.layout.height alternative.mana.layout.width "
        .. "alternative.mana.layout.width.mode alternative.mana.layout.x alternative.mana.layout.y alternative.mana.smooth.fill behavior.shadow",
    ["Class resource/Text style"] = "classpower.advanced.alternative.mana.text.caption.@font outline rendering shadow shadowopacity shadowdistance color",
    ["Class resource/Text"] = "classpower.advanced.alternative.mana.text.@alt.mana.text.hide.percent.symbol anchor enabled mode sep size x y",
}
rules["Borders and highlights"] = {
    ["Borders and highlights/Priority"] = "opt.bars.global.highlight.@border.thickness priority.enabled priority.order.order",
    ["Borders and highlights/Aggro and highlights"] = "opt.bars.global.highlight.border.mode.aggro.outline.mode opt.bars.global.highlight.preview.aggro "
        .. "opt.colors.advanced.table.boss.target.highlight.color unit.boss_target_highlight.bosstargetindicatoranchor "
        .. "unit.boss_target_highlight.bosstargetindicatordirection unit.boss_target_highlight.bosstargetindicatorlayout "
        .. "unit.boss_target_highlight.bosstargetindicatoroffsetx unit.boss_target_highlight.bosstargetindicatoroffsety "
        .. "unit.boss_target_highlight.bosstargetindicatorsize unit.boss_target_highlight.multiple_only unit.boss_target_highlight.style",
    ["Dispel/Dispel border"] = "opt.bars.global.highlight.@border.mode.dispel.outline.mode border.mode.purge.outline.mode dispel.show.on "
        .. "dispel.trigger preview.dispel preview.purge",
    ["Borders and highlights/Outline"] = "opt.bars.global.outline.@class.color color inside layer texture thickness",
    ["Power bar/Border"] = "unit.power.@powerbarborderenabled powerbarborderthickness",
}
rules["Buffs"] = {
    ["Buffs/Blacklist"] = "aura_lists.card",
    ["Buffs/Cooldown"] = "auras.style.lane.buff.auras3-cooldown-anchor auras.style.lane.buff.auras3-cooldown-swipe-direction "
        .. "auras.style.lane.buff.cooldowndecimalseconds auras.style.lane.buff.cooldowntextoffsetx auras.style.lane.buff.cooldowntextoffsety "
        .. "auras.style.lane.buff.cooldowntextsize auras.style.lane.buff.showcooldownswipe auras.style.lane.buff.showcooldowntext "
        .. "auras3_styling.auras.style.appearance.round-up-duration-text",
    ["Buffs/Duration bar"] = "auras.style.lane.buff.@auras3-duration-bar-direction auras3-duration-bar-display auras3-duration-bar-position "
        .. "durationbarheight showdurationbar",
    ["Buffs/Order"] = "auras.style.lane.buff.@auras3-sort-direction auras3-sort-method",
    ["Buffs/Icon look"] = "auras.style.lane.buff.auras3-stealable-marker-style auras.style.lane.buff.iconzoom auras.style.lane.buff.showstealable "
        .. "auras.style.lane.buff.showtooltip auras.style.lane.buff.stylepadding auras.unit-workspace.lane.buff.layout.icon-height "
        .. "auras.unit-workspace.lane.buff.layout.icon-opacity auras.unit-workspace.open-aura-style",
    ["Buffs/Glow effect"] = "auras.style.lane.buff.full-frame.@alpha color layer priority thickness type",
    ["Buffs/Stack count"] = "auras.style.lane.buff.@showstackcount stack-anchor stacktextoffsetx stacktextoffsety stacktextsize",
    ["Buffs/Bars: shape and icon"] = "auras.unit-workspace.lane.buff.@bars.bar-growth bars.bar-texture bars.combine-debuff-bars bars.icon-position "
        .. "bars.icon-size bars.icon-spacing layout.aura-bar-fill",
    ["Buffs/Bars: color and outline"] = "auras.unit-workspace.lane.buff.bars.@fill-color fill-color-mode outline-color outline-color-mode "
        .. "outline-style outline-thickness",
    ["Buffs/Show only"] = "auras.unit-workspace.lane.buff.filters.@bigdefensive cancelable dispellableany enabled externaldefensive highlights "
        .. "includedispellable includenameplateonly notcancelable only-mine onlyimportant onlymine raid raidincombat",
    ["Buffs/Never show"] = "auras.unit-workspace.lane.buff.filters.@hide-permanent max-duration",
    ["Buffs/Rows and place"] = "auras.unit-workspace.lane.buff.layout.@anchor growth icon-size layer max-icons per-row spacing visible",
    ["Buffs/Show as"] = "auras.unit-workspace.lane.buff.layout.show-as-bars",
    ["Buffs/Set up"] = "auras3_styling.auras.style.appearance.native-flow.weapon-enchants unit.pet_frames.hots unit.pet_frames.hots_only_mine",
    ["Buffs/Blizzard Auras"] = "auras3_styling.auras.style.appearance.blizzard-aura-frames.hide-buffs auras.unit-workspace.open-blizzard-auras",
}
rules["Cast target text"] = {
    ["Castbar/Target name"] = "unit.castbar.@detail.msuf2_castbar_target_name_align detail.msuf2_castbar_target_name_position "
        .. "detail.msuf2_castbar_target_name_size show_target_name targetname.font targetname.outline targetname.rendering "
        .. "targetname.shadow targetname.shadowopacity targetname.shadowdistance",
}
rules["Castbar"] = {
    ["Castbar/Bar"] = "opt.castbar.global.behavior.castbar.oposite.direction.target unit.castbar.enabled unit.castbar.provider "
        .. "unit.castbar.use_msuf",
    ["Castbar/Castbar glow"] = "unit.castbar.detail.msuf2_castbar_glow_mode",
    ["Castbar/Interrupt"] = "opt.castbar.global.interrupt.ready.kick.ready.show.arena opt.castbar.global.interrupt.ready.kick.ready.show.boss "
        .. "opt.castbar.global.interrupt.ready.kick.ready.show.focus opt.castbar.global.interrupt.ready.kick.ready.show.target "
        .. "opt.colors.advanced.castbar.focus.override.custom.color unit.castbar.show_interrupt unit.castbar.show_interrupt_source",
    ["Castbar/Color"] = "opt.colors.advanced.@api.set.castbar.target.name.color castbar.focus.override.enabled castbar.player.override.custom.color "
        .. "castbar.player.override.enabled castbar.player.override.mode castbar.text.color.reset castbar.text.color.spell.name "
        .. "castbar.text.color.target.name castbar.text.color.time",
    ["Castbar/Size and place"] = "unit.castbar.@detached frame_layer height manual_width utility_anchor width_mode",
}
rules["Castbar icon"] = {
    ["Castbar/Icon"] = "unit.castbar.@detail.msuf2_castbar_icon_border_style detail.msuf2_castbar_icon_border_thickness "
        .. "detail.msuf2_castbar_icon_layer detail.msuf2_castbar_icon_position detail.msuf2_castbar_icon_size detail.msuf2_castbar_icon_spacing "
        .. "detail.msuf2_castbar_icon_zoom feature.msuf2_castbar_icon portrait_cast_icon",
}
rules["Castbar text"] = {
    ["Castbar/Spell name"] = "unit.castbar.@detail.msuf2_castbar_spell_position detail.msuf2_castbar_spell_size feature.msuf2_castbar_text "
        .. "show_spell_rank spell_text_manual_width spell_text_width_mode spellname.font spellname.outline spellname.rendering "
        .. "spellname.shadow spellname.shadowopacity spellname.shadowdistance",
}
rules["Castbar time"] = {
    ["Castbar/Time"] = "unit.castbar.@detail.msuf2_castbar_time_format detail.msuf2_castbar_time_position detail.msuf2_castbar_time_size "
        .. "feature.msuf2_castbar_time time.font time.outline time.rendering time.shadow time.shadowopacity time.shadowdistance",
}
rules["Class resource"] = {
    ["Class resource/Size and place"] = "classpower.advanced.@behavior.anchor druid.forms.arrangement.bear1 druid.forms.arrangement.bear2 "
        .. "druid.forms.arrangement.cat1 druid.forms.arrangement.cat2 druid.forms.arrangement.cat3 druid.forms.arrangement.enabled "
        .. "druid.forms.arrangement.gap layout.enabled layout.height layout.level layout.width layout.width.mode layout.x layout.y",
    ["Class resource/Combo points"] = "classpower.advanced.behavior.charged classpower.advanced.style.opacity.charged.bg.alpha "
        .. "classpower.advanced.style.resources.charged.bg classpower.advanced.style.resources.combo.color "
        .. "opt.colors.advanced.class.power.resource.slots.slot.1 opt.colors.advanced.class.power.resource.slots.slot.10 "
        .. "opt.colors.advanced.class.power.resource.slots.slot.2 opt.colors.advanced.class.power.resource.slots.slot.3 "
        .. "opt.colors.advanced.class.power.resource.slots.slot.4 opt.colors.advanced.class.power.resource.slots.slot.5 "
        .. "opt.colors.advanced.class.power.resource.slots.slot.6 opt.colors.advanced.class.power.resource.slots.slot.7 "
        .. "opt.colors.advanced.class.power.resource.slots.slot.8 opt.colors.advanced.class.power.resource.slots.slot.9",
    ["Class resource/Class extras"] = "classpower.advanced.@behavior.ebon behavior.ele behavior.ironfur behavior.ironfur.hashes behavior.prediction "
        .. "behavior.rune behavior.sweeping resource.extras.mana.gain.pulse resource.extras.mana.regen.pause "
        .. "resource.extras.mana.regen.spark.alpha resource.extras.mana.regen.spark.width resource.extras.mana.regen.style "
        .. "resource.extras.mana.upcoming.cost",
    ["Class resource/Shape and texture"] = "classpower.advanced.behavior.reverse classpower.advanced.behavior.smooth "
        .. "classpower.advanced.layout.shape classpower.advanced.layout.shape.alignment classpower.advanced.style.pips.gap "
        .. "classpower.advanced.style.pips.outline classpower.advanced.style.pips.separator classpower.advanced.style.resources.bg.tex "
        .. "classpower.advanced.style.resources.fg.tex unit.basics.resource_tenths",
    ["Class resource/Text style"] = "classpower.advanced.style.text.resource.@font outline rendering shadow shadowopacity shadowdistance color",
    ["Class resource/Text"] = "classpower.advanced.@behavior.text style.text.font style.text.layer style.text.mode style.text.text.anchor "
        .. "style.text.text.x style.text.text.y",
    ["Class resource/Druid forms"] = "classpower.advanced.druid.forms.@bear caster cat moonkin",
    ["Class resource/Ignore Pain (Warrior)"] = "classpower.advanced.resource.extras.@ignore.pain.time.marker show.ignore.pain "
        .. "pain.caption.font pain.caption.size pain.caption.outline pain.caption.rendering pain.caption.shadow "
        .. "pain.caption.shadowopacity pain.caption.shadowdistance pain.caption.color",
    ["Class resource/Arcane Surge (Mage)"] = "classpower.advanced.resource.extras.arcane.window.text "
        .. "classpower.advanced.resource.extras.arcane.window.text.from classpower.advanced.resource.extras.arcane.window.warn.last.gcd "
        .. "classpower.advanced.resource.extras.arcane.window.warn.seconds classpower.advanced.resource.extras.show.arcane.window "
        .. "colors.advanced.resource.extras.arcane.window.color colors.advanced.resource.extras.arcane.window.soul.color "
        .. "colors.advanced.resource.extras.arcane.window.warn.color "
        .. "classpower.advanced.resource.extras.arcane.caption.font classpower.advanced.resource.extras.arcane.caption.size "
        .. "classpower.advanced.resource.extras.arcane.caption.outline classpower.advanced.resource.extras.arcane.caption.rendering "
        .. "classpower.advanced.resource.extras.arcane.caption.shadow classpower.advanced.resource.extras.arcane.caption.shadowopacity "
        .. "classpower.advanced.resource.extras.arcane.caption.shadowdistance classpower.advanced.resource.extras.arcane.caption.color",
    ["Class resource/Example"] = "classpower.advanced.resource.extras.preview.@effect state",
    ["Class resource/Ignore Pain and Arcane bar"] = "classpower.advanced.resource.extras.resource.extra.@height offset.x offset.y width",
    ["Class resource/Hide when"] = "classpower.advanced.@resource.extras.visibility.independent resource.extras.visibility.out.of.combat "
        .. "visibility.independent visibility.out.of.combat visibility.sync.player.power.ooc visibility.when.empty visibility.when.full",
    ["Class resource/Colors"] = "classpower.advanced.style.opacity.bg classpower.advanced.style.opacity.empty "
        .. "classpower.advanced.style.opacity.filled classpower.advanced.style.resources.color "
        .. "opt.colors.advanced.class.power.editor.background.color opt.colors.advanced.class.power.editor.foreground.color "
        .. "opt.colors.advanced.class.power.full.resource.color opt.colors.advanced.class.power.full.resource.enabled "
        .. "opt.colors.advanced.class.power.resource.slots.mode",
}
rules["Custom container 1"] = {
    ["Buffs/Spells"] = "aura_lists.card auras.custom-container.custom1.whitelist.add auras.custom-container.reminder.enchant-duration "
        .. "auras.custom-container.reminder.enchant-main-hand auras.custom-container.reminder.enchant-off-hand",
    ["Buffs/Icon look"] = "auras.custom-container.appearance.animate-new-icons auras.custom-container.appearance.dispel-type-border "
        .. "auras.custom-container.appearance.icon-zoom "
        .. "auras.custom-container.appearance.opacity auras.custom-container.appearance.style-padding auras.custom-container.appearance.tooltip "
        .. "auras.custom-container.effect.color auras.custom-container.effect.opacity auras.custom-container.effect.priority "
        .. "auras.custom-container.effect.thickness auras.custom-container.layout.iconheightpercent auras.custom-container.reminder.color "
        .. "auras.unit-workspace.open-aura-style",
    ["Buffs/Cooldown"] = "auras.custom-container.appearance.cooldown-anchor auras.custom-container.appearance.cooldown-swipe "
        .. "auras.custom-container.appearance.cooldown-text auras.custom-container.appearance.cooldowndecimalseconds "
        .. "auras.custom-container.appearance.cooldownsize auras.custom-container.appearance.cooldownx auras.custom-container.appearance.cooldowny "
        .. "auras.custom-container.appearance.swipe-direction auras3_styling.auras.style.appearance.round-up-duration-text",
    ["Buffs/Duration bar"] = "auras.custom-container.appearance.@duration-bar duration-direction duration-display duration-position "
        .. "durationbarheight",
    ["Buffs/Stack count"] = "auras.custom-container.appearance.@stack-anchor stack-count stacksize stackx stacky",
    ["Buffs/Order"] = "auras.custom-container.custom1.ordering.@buff-sort-method debuff-sort-method sort-direction",
    ["Buffs/Set up"] = "auras.custom-container.@custom1.setup.reset reminder.click-cast reminder.desaturate reminder.enabled reminder.only-castable "
        .. "reminder.opacity setup.aura-type setup.enabled setup.name",
    ["Buffs/Rows and place"] = "auras.custom-container.@effect.layer layout.anchor layout.growth layout.layer layout.max layout.perrow layout.size "
        .. "layout.spacing",
    ["Buffs/Glow effect"] = "auras.custom-container.effect.type",
    ["Buffs/Show only"] = "auras.custom-container.filters.@bigdefensive cancelable crowdcontrol dispellableany enabled externaldefensive includedispellable "
        .. "includenameplateonly notcancelable onlyimportant onlymine raid raidincombat",
    ["Buffs/Never show"] = "auras.custom-container.filters.@hide-permanent max-duration",
}
rules["Custom container 2"] = {
    ["Buffs/Spells"] = "aura_lists.card auras.custom-container.custom2.whitelist.add auras.custom-container.reminder.enchant-duration "
        .. "auras.custom-container.reminder.enchant-main-hand auras.custom-container.reminder.enchant-off-hand",
    ["Buffs/Icon look"] = "auras.custom-container.appearance.animate-new-icons auras.custom-container.appearance.dispel-type-border "
        .. "auras.custom-container.appearance.icon-zoom "
        .. "auras.custom-container.appearance.opacity auras.custom-container.appearance.style-padding auras.custom-container.appearance.tooltip "
        .. "auras.custom-container.effect.color auras.custom-container.effect.opacity auras.custom-container.effect.priority "
        .. "auras.custom-container.effect.thickness auras.custom-container.layout.iconheightpercent auras.custom-container.reminder.color "
        .. "auras.unit-workspace.open-aura-style",
    ["Buffs/Cooldown"] = "auras.custom-container.appearance.cooldown-anchor auras.custom-container.appearance.cooldown-swipe "
        .. "auras.custom-container.appearance.cooldown-text auras.custom-container.appearance.cooldowndecimalseconds "
        .. "auras.custom-container.appearance.cooldownsize auras.custom-container.appearance.cooldownx auras.custom-container.appearance.cooldowny "
        .. "auras.custom-container.appearance.swipe-direction auras3_styling.auras.style.appearance.round-up-duration-text",
    ["Buffs/Duration bar"] = "auras.custom-container.appearance.@duration-bar duration-direction duration-display duration-position "
        .. "durationbarheight",
    ["Buffs/Stack count"] = "auras.custom-container.appearance.@stack-anchor stack-count stacksize stackx stacky",
    ["Buffs/Order"] = "auras.custom-container.custom2.ordering.@buff-sort-method debuff-sort-method sort-direction",
    ["Buffs/Set up"] = "auras.custom-container.@custom2.setup.reset reminder.click-cast reminder.desaturate reminder.enabled reminder.only-castable "
        .. "reminder.opacity setup.aura-type setup.enabled setup.name",
    ["Buffs/Rows and place"] = "auras.custom-container.@effect.layer layout.anchor layout.growth layout.layer layout.max layout.perrow layout.size "
        .. "layout.spacing",
    ["Buffs/Glow effect"] = "auras.custom-container.effect.type",
    ["Buffs/Show only"] = "auras.custom-container.filters.@bigdefensive cancelable crowdcontrol dispellableany enabled externaldefensive includedispellable "
        .. "includenameplateonly notcancelable onlyimportant onlymine raid raidincombat",
    ["Buffs/Never show"] = "auras.custom-container.filters.@hide-permanent max-duration",
}
rules["Custom container 3"] = {
    ["Buffs/Spells"] = "aura_lists.card auras.custom-container.custom3.whitelist.add auras.custom-container.reminder.enchant-duration "
        .. "auras.custom-container.reminder.enchant-main-hand auras.custom-container.reminder.enchant-off-hand",
    ["Buffs/Icon look"] = "auras.custom-container.appearance.animate-new-icons auras.custom-container.appearance.dispel-type-border "
        .. "auras.custom-container.appearance.icon-zoom "
        .. "auras.custom-container.appearance.opacity auras.custom-container.appearance.style-padding auras.custom-container.appearance.tooltip "
        .. "auras.custom-container.effect.color auras.custom-container.effect.opacity auras.custom-container.effect.priority "
        .. "auras.custom-container.effect.thickness auras.custom-container.layout.iconheightpercent auras.custom-container.reminder.color "
        .. "auras.unit-workspace.open-aura-style",
    ["Buffs/Cooldown"] = "auras.custom-container.appearance.cooldown-anchor auras.custom-container.appearance.cooldown-swipe "
        .. "auras.custom-container.appearance.cooldown-text auras.custom-container.appearance.cooldowndecimalseconds "
        .. "auras.custom-container.appearance.cooldownsize auras.custom-container.appearance.cooldownx auras.custom-container.appearance.cooldowny "
        .. "auras.custom-container.appearance.swipe-direction auras3_styling.auras.style.appearance.round-up-duration-text",
    ["Buffs/Duration bar"] = "auras.custom-container.appearance.@duration-bar duration-direction duration-display duration-position "
        .. "durationbarheight",
    ["Buffs/Stack count"] = "auras.custom-container.appearance.@stack-anchor stack-count stacksize stackx stacky",
    ["Buffs/Order"] = "auras.custom-container.custom3.ordering.@buff-sort-method debuff-sort-method sort-direction",
    ["Buffs/Set up"] = "auras.custom-container.@custom3.setup.reset reminder.click-cast reminder.desaturate reminder.enabled reminder.only-castable "
        .. "reminder.opacity setup.aura-type setup.enabled setup.name",
    ["Buffs/Rows and place"] = "auras.custom-container.@effect.layer layout.anchor layout.growth layout.layer layout.max layout.perrow layout.size "
        .. "layout.spacing",
    ["Buffs/Glow effect"] = "auras.custom-container.effect.type",
    ["Buffs/Show only"] = "auras.custom-container.filters.@bigdefensive cancelable crowdcontrol dispellableany enabled externaldefensive includedispellable "
        .. "includenameplateonly notcancelable onlyimportant onlymine raid raidincombat",
    ["Buffs/Never show"] = "auras.custom-container.filters.@hide-permanent max-duration",
}
rules["Debuffs"] = {
    ["Debuffs/Blacklist"] = "aura_lists.card",
    ["Debuffs/Cooldown"] = "auras.style.lane.debuff.auras3-cooldown-anchor auras.style.lane.debuff.auras3-cooldown-swipe-direction "
        .. "auras.style.lane.debuff.cooldowndecimalseconds auras.style.lane.debuff.cooldowntextoffsetx auras.style.lane.debuff.cooldowntextoffsety "
        .. "auras.style.lane.debuff.cooldowntextsize auras.style.lane.debuff.showcooldownswipe auras.style.lane.debuff.showcooldowntext "
        .. "auras3_styling.auras.style.appearance.round-up-duration-text",
    ["Debuffs/Icon look"] = "auras.style.lane.debuff.auras3-debuff-type-border-mode auras.style.lane.debuff.iconzoom "
        .. "auras.style.lane.debuff.showtooltip auras.style.lane.debuff.stylepadding auras.unit-workspace.lane.debuff.layout.icon-height "
        .. "auras.unit-workspace.lane.debuff.layout.icon-opacity auras.unit-workspace.open-aura-style",
    ["Debuffs/Duration bar"] = "auras.style.lane.debuff.@auras3-duration-bar-direction auras3-duration-bar-display auras3-duration-bar-position "
        .. "durationbarheight showdurationbar",
    ["Debuffs/Order"] = "auras.style.lane.debuff.@auras3-sort-direction auras3-sort-method",
    ["Debuffs/Glow effect"] = "auras.style.lane.debuff.full-frame.@alpha color layer priority thickness type",
    ["Debuffs/Stack count"] = "auras.style.lane.debuff.@showstackcount stack-anchor stacktextoffsetx stacktextoffsety stacktextsize",
    ["Debuffs/Bars: shape and icon"] = "auras.unit-workspace.lane.debuff.@bars.bar-growth bars.bar-texture bars.icon-position bars.icon-size "
        .. "bars.icon-spacing layout.aura-bar-fill",
    ["Debuffs/Bars: color and outline"] = "auras.unit-workspace.lane.debuff.bars.@fill-color fill-color-mode outline-color outline-color-mode "
        .. "outline-style outline-thickness",
    ["Debuffs/Show only"] = "auras.unit-workspace.lane.debuff.filters.@crowdcontrol dispellableany enabled includedispellable includenameplateonly "
        .. "non-player nonplayer only-mine onlyimportant onlymine raid raidincombat",
    ["Debuffs/Never show"] = "auras.unit-workspace.lane.debuff.filters.@hide-permanent max-duration",
    ["Debuffs/Rows and place"] = "auras.unit-workspace.lane.debuff.layout.@anchor growth icon-size layer max-icons per-row spacing visible",
    ["Debuffs/Show as"] = "auras.unit-workspace.lane.debuff.layout.show-as-bars",
    ["Debuffs/Blizzard Auras"] = "auras3_styling.auras.style.appearance.blizzard-aura-frames.hide-debuffs auras.unit-workspace.open-blizzard-auras",
}
rules["Defensive Buffs"] = {
    ["Buffs/Spells"] = "aura_lists.card",
    ["Buffs/Icon look"] = "auras.custom-container.appearance.animate-new-icons auras.custom-container.appearance.icon-zoom "
        .. "auras.custom-container.appearance.opacity auras.custom-container.appearance.style-padding auras.custom-container.appearance.tooltip "
        .. "auras.custom-container.custom4.defensives.custom-id.add auras.custom-container.effect.color auras.custom-container.effect.opacity "
        .. "auras.custom-container.effect.priority auras.custom-container.effect.thickness auras.custom-container.layout.iconheightpercent "
        .. "auras.unit-workspace.open-aura-style",
    ["Buffs/Cooldown"] = "auras.custom-container.appearance.cooldown-anchor auras.custom-container.appearance.cooldown-swipe "
        .. "auras.custom-container.appearance.cooldown-text auras.custom-container.appearance.cooldowndecimalseconds "
        .. "auras.custom-container.appearance.cooldownsize auras.custom-container.appearance.cooldownx auras.custom-container.appearance.cooldowny "
        .. "auras.custom-container.appearance.swipe-direction auras3_styling.auras.style.appearance.round-up-duration-text",
    ["Buffs/Duration bar"] = "auras.custom-container.appearance.@duration-bar duration-direction duration-display duration-position "
        .. "durationbarheight",
    ["Buffs/Stack count"] = "auras.custom-container.appearance.@stack-anchor stack-count stacksize stackx stacky",
    ["Buffs/Order"] = "auras.custom-container.custom4.ordering.@buff-sort-method sort-direction",
    ["Buffs/Set up"] = "auras.custom-container.@custom4.setup.reset player-defensives.auto-blacklist player-defensives.enabled "
        .. "player-defensives.portrait-cooldown-text player-defensives.portrait-icon player-defensives.portrait-max-icons "
        .. "player-defensives.portrait-position-when-disabled",
    ["Buffs/Rows and place"] = "auras.custom-container.@effect.layer layout.anchor layout.growth layout.layer layout.max layout.perrow layout.size "
        .. "layout.spacing",
    ["Buffs/Glow effect"] = "auras.custom-container.effect.type",
    ["Buffs/Never show"] = "auras.custom-container.filters.hide-permanent",
}
rules["Dispel"] = {
    ["Dispel/Dispel highlight"] = "unit.dispel.overlay.@enabled preview unitdispeloverlayalpha unitdispeloverlayonhealth unitdispeloverlaystyle "
        .. "unitdispeloverlaytrigger",
}
rules["Dispel Symbol"] = {
    ["Dispel/Dispel icon"] = "unit.dispel.symbol.enabled unit.dispel.symbol.preview unit.dispel.symbol.unitdispelsymbolalpha "
        .. "unit.dispel.symbol.unitdispelsymbolanchor unit.dispel.symbol.unitdispelsymbolgrowth unit.dispel.symbol.unitdispelsymbollayer "
        .. "unit.dispel.symbol.unitdispelsymbolmode unit.dispel.symbol.unitdispelsymbolsize unit.dispel.symbol.unitdispelsymbolspacing "
        .. "unit.dispel.symbol.unitdispelsymbolstrata unit.dispel.symbol.unitdispelsymbolstyle unit.dispel.symbol.unitdispelsymboltrigger "
        .. "unit.preview.selection.dispel_symbol_offset_x unit.preview.selection.dispel_symbol_offset_y",
}
rules["Extra health bar"] = {
    ["Class resource/Extra health bar"] = "classpower.advanced.player.hp.enabled",
    ["Class resource/Hide when"] = "classpower.advanced.player.hp.visibility.@independent out.of.combat when.empty when.full",
    ["Class resource/Size and place"] = "classpower.advanced.player.hp.layout.@anchor gap height layer manual.width orb.size width.mode x y",
    ["Class resource/Textures and look"] = "classpower.advanced.player.hp.@layout.shape layout.smooth textures.bg textures.bg.alpha textures.color "
        .. "textures.fg textures.outline",
    ["Class resource/Text style"] = "classpower.advanced.player.hp.text.caption.@font outline rendering shadow shadowopacity shadowdistance color",
    ["Class resource/Text"] = "classpower.advanced.player.hp.text.@center enabled left player.hpbar.text.center.hide.percent.symbol "
        .. "player.hpbar.text.left.hide.percent.symbol player.hpbar.text.right.hide.percent.symbol reverse right sep size use.player.text x y",
}
rules["Absorb and heal prediction"] = {
    ["Health bar/Heal prediction"] = "opt.bars.global.absorb.heal.prediction.@all.healers anchor enabled height offset.y opacity texture",
    ["Health bar/Heal absorbs"] = "opt.bars.global.absorb.negative.@anchor enabled height offset.y opacity texture",
    ["Health bar/Absorbs"] = "opt.bars.global.absorb.positive.@anchor enabled full.health.stripe height offset.y opacity over.absorb texture",
}
rules["HP Text"] = {
    ["Health text/Format and color"] = "opt.fonts.global.colors.color.health.text.by.health unit.text.advanced.hptextlayer unit.text.hp.decimals "
        .. "unit.text.hp.full_value_short unit.text.hp.reverse unit.text.hp.separator unit.text.hp.show",
    ["Health text/Mouseover and fade"] = "unit.text.hp.@mouseover mouseover.fadein mouseover.fadeout",
    ["Health text/Center"] = "unit.text.hp.slot.@absorb|hpTextCenterAbsorbIcon hide_percent|hpTextCenterHidePercentSymbol mode|textCenter "
        .. "size|hpTextCenterFontSize",
    ["Health text/Left"] = "unit.text.hp.slot.@absorb|hpTextLeftAbsorbIcon hide_percent|hpTextLeftHidePercentSymbol mode|textLeft "
        .. "size|hpTextLeftFontSize",
    ["Health text/Right"] = "unit.text.hp.slot.@absorb|hpTextRightAbsorbIcon hide_percent|hpTextRightHidePercentSymbol mode|textRight "
        .. "size|hpTextRightFontSize",
}
rules["Power"] = {
    ["Power bar/Detached: shape and place"] = "classpower.advanced.detached.power.layout.mode classpower.advanced.detached.power.layout.x "
        .. "classpower.advanced.detached.power.layout.y classpower.advanced.detached.power.textures.outline unit.power.detached "
        .. "unit.power.detached_shape unit.power.detachedpowerbaranchortoclasspower unit.power.detachedpowerbarframeleveloffset "
        .. "unit.power.detachedpowerbarheight unit.power.detachedpowerbarsyncclasspower unit.power.detachedpowerbarwidthmode "
        .. "unit.power.detachedpowerbarwidth unit.power.detachedpowerorbsize",
    ["Power bar/Detached: text"] = "classpower.advanced.detached.power.text.center classpower.advanced.detached.power.text.layer "
        .. "classpower.advanced.detached.power.text.left classpower.advanced.detached.power.text.power.text.center.hide.percent.symbol "
        .. "classpower.advanced.detached.power.text.power.text.left.hide.percent.symbol "
        .. "classpower.advanced.detached.power.text.power.text.right.hide.percent.symbol classpower.advanced.detached.power.text.preset "
        .. "classpower.advanced.detached.power.text.right classpower.advanced.detached.power.text.size "
        .. "classpower.advanced.detached.power.text.slot.offset.x classpower.advanced.detached.power.text.slot.offset.y "
        .. "classpower.advanced.detached.power.text.x classpower.advanced.detached.power.text.y unit.power.detachedpowerbartextonbar",
    ["Power bar/Detached: hide when"] = "classpower.advanced.detached.power.visibility.@independent out.of.combat when.empty when.full",
    ["Power bar/Gradient and gloss"] = "opt.bars.global.gloss.power.enabled opt.bars.global.gloss.power.strength "
        .. "opt.bars.global.gradient.enable.power.gradient opt.bars.global.gradient.power.direction.up opt.bars.global.gradient.power.strength "
        .. "opt.colors.advanced.bar.gradient.power.color",
    ["Power bar/Texture"] = "unit.basics.power_texture unit.basics.power_background_texture",
    ["Power bar/How it fills"] = "unit.basics.power_fill_direction unit.basics.power_tenths unit.power.powerchunkedfill unit.power.powersmoothfill",
    ["Power bar/What it shows"] = "unit.power.@embedpowerbarintohealth enable_now powerbarheight powerhidemissingresource resource_source show",
}
rules["Name and texts"] = {
    ["Name/Color"] = "opt.fonts.global.colors.@npc.name player.name",
    ["Name/Length and format"] = "opt.fonts.global.name.shortening.@format max.length no.ellipsis style",
    ["Name/On and place"] = "unit.text.@advanced.nametextlayer name.anchor name.show name.size",
    ["Name/Mouseover and fade"] = "unit.text.name.@mouseover mouseover.fadein mouseover.fadeout",
}
rules["Text settings"] = {
    ["Text style/Font"] = "classpower.advanced.detached.power.text.outline opt.fonts.global.font.family opt.fonts.global.scope.override.enabled "
        .. "opt.fonts.global.text.style.baseline opt.fonts.global.text.style.opacity opt.fonts.global.text.style.outline "
        .. "opt.fonts.global.text.style.rendering",
    ["Text style/Shadow"] = "opt.fonts.global.text.style.shadow.@enabled opacity distance",
    ["Text style/Inline Text"] = "uf_target.unit.inline_text.color uf_target.unit.inline_text.custom_separator "
        .. "uf_target.unit.inline_text.separator uf_target.unit.inline_text.show_target_of_target unit.inline_text.color "
        .. "unit.inline_text.custom_separator unit.inline_text.separator unit.inline_text.show_target_of_target",
}
rules["Portrait"] = {
    ["Portrait/Background and opacity"] = "opt.colors.advanced.portrait.background.color opt.colors.advanced.portrait.border.color "
        .. "unit.portrait.portraitalpha unit.portrait.portraitbgalpha unit.portrait.portraitbgcolormode unit.portrait.portraitbgenabled",
    ["Portrait/Picture"] = "unit.portrait.@enabled portraitcastspellicon portraitcrowdcontrol portraitclassstyle portraitclickable portraitflip portraitrender "
        .. "portraitshape position",
    ["Portrait/Dragon artwork"] = "unit.portrait.@portraitblizzardcorner portraitblizzarddirection portraitblizzardelite portraitdragonartwork "
        .. "portraitdragonflip portraitdragonininstances portraitdragonlayer portraitdragonlevel portraitdragonscale portraitdragonx "
        .. "portraitdragony",
    ["Portrait/Border"] = "unit.portrait.@portraitborderart portraitborderdirection portraitborderstyle portraitborderthickness "
        .. "portraitedgesoftness portraitfillborder portraitinnershadow",
    ["Portrait/Place and size"] = "unit.portrait.@portraitdetachedpoint portraitdetachedto portraitheight portraitleveloffset portraitplacement "
        .. "portraitoverlayalign portraitsizemode portraitsizeoverride portraitwidth",
    ["Portrait/Zoom and rotation"] = "unit.portrait.@portraitmodelrotation portraitpanx portraitpany portraitzoom",
}
rules["Power Text"] = {
    ["Power text/Format and color"] = "opt.fonts.global.colors.color.power.text.by.type unit.text.advanced.powertextlayer "
        .. "unit.text.power.full_value_short unit.text.power.separator unit.text.power.show",
    ["Power text/Mouseover and fade"] = "unit.text.power.@mouseover mouseover.fadein mouseover.fadeout",
    ["Power text/Center"] = "unit.text.power.slot.@hide_percent|powerTextCenterHidePercentSymbol mode|powerTextCenter size|powerTextCenterFontSize",
    ["Power text/Left"] = "unit.text.power.slot.@hide_percent|powerTextLeftHidePercentSymbol mode|powerTextLeft size|powerTextLeftFontSize",
    ["Power text/Right"] = "unit.text.power.slot.@hide_percent|powerTextRightHidePercentSymbol mode|powerTextRight size|powerTextRightFontSize",
}
rules["Resource marks"] = {
    ["Class resource/Marks"] = "classpower.advanced.resource.extras.marks.add classpower.advanced.resource.extras.marks.direction "
        .. "classpower.advanced.resource.extras.marks.mark classpower.advanced.resource.extras.marks.mode "
        .. "classpower.advanced.resource.extras.marks.remove classpower.advanced.resource.extras.marks.resource "
        .. "classpower.advanced.resource.extras.marks.select "
        .. "classpower.advanced.resource.extras.marks.spell.id classpower.advanced.resource.extras.marks.target "
        .. "classpower.advanced.resource.extras.marks.threshold classpower.advanced.resource.extras.marks.value "
        .. "classpower.advanced.resource.extras.marks.width colors.advanced.resource.extras.marks.color",
}
rules["status:leader"] = {
    ["Status icons/leader"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.customicon selected.enabled selected.reset "
        .. "selected.size",
}
rules["status:assist"] = {
    ["Status icons/assist"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.customicon selected.enabled selected.reset "
        .. "selected.size",
}
rules["status:raidmarker"] = {
    ["Status icons/raidmarker"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.customicon selected.enabled selected.reset "
        .. "selected.size",
}
rules["status:level"] = {
    ["Status icons/level"] = "unit.status.@level.difficulty_color level.forever_badge placement.msuf2_status_layer selected.anchor selected.enabled "
        .. "selected.reset selected.size",
}
rules["status:raceText"] = {
    ["Status icons/raceText"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset selected.size",
}
rules["status:classText"] = {
    ["Status icons/classText"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset selected.size",
}
rules["status:raidgroupname"] = {
    ["Status icons/raidgroupname"] = "unit.status.@placement.msuf2_status_layer raid_group.style selected.anchor selected.enabled selected.reset "
        .. "selected.size",
}
rules["status:statusText"] = {
    ["Status icons/statusText"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset selected.size",
}
rules["status:statusGhostText"] = {
    ["Status icons/statusGhostText"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset selected.size",
}
rules["status:statusAFKText"] = {
    ["Status icons/statusAFKText"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset selected.size",
}
rules["status:statusAFKTimer"] = {
    ["Status icons/statusAFKTimer"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset selected.size",
}
rules["status:statusDNDText"] = {
    ["Status icons/statusDNDText"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset selected.size",
}
rules["status:statusCombat"] = {
    ["Status icons/statusCombat"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.customicon selected.enabled selected.reset "
        .. "selected.size selected.symbol",
}
rules["status:statusResting"] = {
    ["Status icons/statusResting"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.customicon selected.enabled selected.reset "
        .. "selected.size selected.symbol",
}
rules["status:statusIncomingRes"] = {
    ["Status icons/statusIncomingRes"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.customicon selected.enabled "
        .. "selected.reset selected.size selected.symbol",
}
rules["status:stance"] = {
    ["Status icons/stance"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset selected.size",
}
rules["status:statusPvp"] = {
    ["Status icons/statusPvp"] = "unit.status.@placement.msuf2_status_layer pvp.countdown pvp.open_world_faction selected.anchor "
        .. "selected.customicon selected.enabled selected.reset selected.size",
}
rules["Status icons"] = {
    ["Status icons/Test mode"] = "unit.status.preview.msuf2_status_test unit.status.raid_group.style unit.trinket.anchor unit.trinket.layer "
        .. "unit.trinket.offset_x unit.trinket.offset_y unit.trinket.show unit.trinket.size",
}
rules["Texture layer"] = {
    ["Extra textures/Color and opacity"] = "unit.texture_layer.@alpha blendmode colormode colortreatment followframealpha gradient_direction.up "
        .. "gradientenabled",
    ["Extra textures/Place and size"] = "unit.texture_layer.@anchor anchortarget includepower namebanner height level width",
    ["Extra textures/When shown"] = "unit.texture_layer.@combat_state transition transitionspeed current_target_only "
        .. "combatrail combatportrait combatlevel returnflash shieldpulse impact "
        .. "healthabovemode healthcondition healthlowalpha "
        .. "healthlowalphaenabled healththreshold",
    ["Extra textures/Picture"] = "unit.texture_layer.@cropmode customtexturepath edgesoftness enabled mirrorh mirrorv roundedclip texture",
    ["Extra textures/Animation"] = "unit.texture_layer.@motion motionclip motionreverse motionspeed motionstrength",
}
rules["Texture 2"] = rules["Texture layer"]
rules["Texture 3"] = rules["Texture layer"]
rules["Dots on target"] = {
    ["Debuffs/Spells"] = "aura_lists.card",
    ["Debuffs/Icon look"] = "auras.custom-container.appearance.animate-new-icons auras.custom-container.appearance.dispel-type-border "
        .. "auras.custom-container.appearance.icon-zoom auras.custom-container.appearance.opacity auras.custom-container.appearance.pandemic.color "
        .. "auras.custom-container.appearance.style-padding auras.custom-container.appearance.tooltip auras.custom-container.custom4.dots.add "
        .. "auras.custom-container.custom4.dots.custom-id.add auras.custom-container.effect.color "
        .. "auras.custom-container.effect.only-during-pandemic-window auras.custom-container.effect.opacity auras.custom-container.effect.priority "
        .. "auras.custom-container.effect.thickness auras.custom-container.layout.iconheightpercent auras.unit-workspace.open-aura-style",
    ["Debuffs/Cooldown"] = "auras.custom-container.appearance.cooldown-anchor auras.custom-container.appearance.cooldown-swipe "
        .. "auras.custom-container.appearance.cooldown-text auras.custom-container.appearance.cooldowndecimalseconds "
        .. "auras.custom-container.appearance.cooldownsize auras.custom-container.appearance.cooldownx auras.custom-container.appearance.cooldowny "
        .. "auras.custom-container.appearance.swipe-direction auras3_styling.auras.style.appearance.round-up-duration-text",
    ["Debuffs/Duration bar"] = "auras.custom-container.appearance.@duration-bar duration-direction duration-display duration-position "
        .. "durationbarheight",
    ["Debuffs/Pandemic"] = "auras.custom-container.appearance.@pandemic.blend pandemic.border-opacity pandemic.enabled pandemic.style "
        .. "pandemic.tint-opacity pandemicpadding pandemicthickness",
    ["Debuffs/Stack count"] = "auras.custom-container.appearance.@stack-anchor stack-count stacksize stackx stacky",
    ["Debuffs/Order"] = "auras.custom-container.custom4.ordering.@debuff-sort-method sort-direction",
    ["Debuffs/Set up"] = "auras.custom-container.@custom4.setup.reset target-dots.auto-blacklist-debuffs target-dots.enabled "
        .. "target-dots.portrait-cooldown-text target-dots.portrait-icon target-dots.portrait-max-icons target-dots.portrait-position-when-disabled",
    ["Debuffs/Rows and place"] = "auras.custom-container.@effect.layer layout.anchor layout.growth layout.layer layout.max layout.perrow "
        .. "layout.size layout.spacing",
    ["Debuffs/Glow effect"] = "auras.custom-container.effect.type",
    ["Debuffs/Never show"] = "auras.custom-container.filters.@hide-permanent max-duration",
}
rules["status:eliteicon"] = {
    ["Status icons/eliteicon"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.customicon selected.enabled selected.reset "
        .. "selected.size",
}
rules["Focus kick"] = {
    ["Castbar/Focus interrupt icon"] = "opt.castbar.global.focus.kick.@enable.focus.kick.icon focus.kick.icon.height focus.kick.icon.anchor focus.kick.icon.offset.x "
        .. "focus.kick.icon.offset.y focus.kick.icon.width focus.kick.show.castbar reset.position text "
        .. "style.font style.outline style.rendering style.shadow style.shadowopacity style.shadowdistance style.color",
}
rules["Stack spacing"] = {
    ["Whole frame/Position"] = "unit.arena_layout.spacing unit.boss_layout.spacing",
}
rules["status:bossNumber"] = {
    ["Status icons/bossNumber"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset selected.size",
}
rules["status:statusConsumptionText"] = {
    ["Status icons/statusConsumptionText"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset "
        .. "selected.size",
}
rules["status:statusThreat"] = {
    ["Status icons/statusThreat"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset selected.size "
        .. "threat.background threat.color_curve",
}
rules["status:statusPetHappiness"] = {
    ["Status icons/statusPetHappiness"] = "unit.status.@placement.msuf2_status_layer selected.anchor selected.enabled selected.reset selected.size",
}
rules["status:statusPetXP"] = {
    ["Status icons/statusPetXP"] = "unit.status.@placement.msuf2_pet_xp_width placement.msuf2_status_layer selected.anchor selected.enabled "
        .. "selected.reset selected.size",
}
rules["GCD bar"] = {
    ["Castbar/GCD bar"] = "opt.castbar.global.gcd.@show.gcdbar gcd.bar.detached gcd.bar.idle gcd.bar.combat.only gcd.bar.anchor gcd.bar.x gcd.bar.y",
    ["Castbar/GCD look"] = "opt.castbar.global.gcd.gcd.bar.opacity opt.colors.advanced.castbar.gcd.override.enabled "
        .. "opt.colors.advanced.castbar.gcd.override.custom.color",
    ["Castbar/GCD text"] = "opt.castbar.global.gcd.show.gcdbar.@spell time",
    ["Castbar/GCD spell"] = "opt.castbar.global.gcd.spell.@font fontsize outline rendering shadow shadowopacity shadowdistance color",
    ["Castbar/GCD time"] = "opt.castbar.global.gcd.time.@font fontsize outline rendering shadow shadowopacity shadowdistance color",
    ["Castbar/GCD own size"] = "opt.castbar.global.gcd.gcd.bar.@width height",
}
local timerText = "time.size time.x time.y time.outline time.rendering time.shadow time.shadow.opacity time.shadow.distance time.color"
rules["timer:breath"] = {
    ["Castbar/Breath"] = "opt.castbar.global.timers.breath.@enabled hide.blizzard low.warning warning.percent anchor x y",
    ["Castbar/Breath look"] = "opt.castbar.global.timers.breath.@background.texture texture",
    ["Castbar/Breath text"] = "opt.castbar.global.timers.breath.@label.position label.size label.x label.y time.font time.format time.position "
        .. timerText,
    ["Castbar/Breath own size"] = "opt.castbar.global.timers.breath.@height own.size width",
}
rules["timer:fatigue"] = {
    ["Castbar/Fatigue"] = "opt.castbar.global.timers.fatigue.@enabled hide.blizzard low.warning warning.percent anchor x y",
    ["Castbar/Fatigue look"] = "opt.castbar.global.timers.fatigue.@background.texture texture",
    ["Castbar/Fatigue text"] = "opt.castbar.global.timers.fatigue.@label.position label.size label.x label.y time.font time.format time.position "
        .. timerText,
    ["Castbar/Fatigue own size"] = "opt.castbar.global.timers.fatigue.@height own.size width",
}
rules["timer:feign"] = {
    ["Castbar/Feign death"] = "opt.castbar.global.timers.feign.@enabled hide.blizzard low.warning warning.percent anchor x y",
    ["Castbar/Feign death look"] = "opt.castbar.global.timers.feign.@background.texture texture",
    ["Castbar/Feign death text"] = "opt.castbar.global.timers.feign.@label.position label.size label.x label.y time.font time.format time.position "
        .. timerText,
    ["Castbar/Feign death own size"] = "opt.castbar.global.timers.feign.@height own.size width",
}
rules["timer:battle"] = {
    ["Castbar/Battle start"] = "opt.castbar.global.timers.battle.@enabled hide.blizzard low.warning show.under.numbers warning.percent anchor x y",
    ["Castbar/Battle start look"] = "opt.castbar.global.timers.battle.@background.texture texture",
    ["Castbar/Battle start text"] = "opt.castbar.global.timers.battle.@label.position label.size label.x label.y time.font time.format time.position "
        .. timerText,
    ["Castbar/Battle start own size"] = "opt.castbar.global.timers.battle.@height own.size width",
}
rules["timer:countdown"] = {
    ["Castbar/Group countdown"] = "opt.castbar.global.timers.countdown.@enabled hide.blizzard low.warning show.under.numbers warning.percent anchor x y",
    ["Castbar/Group countdown look"] = "opt.castbar.global.timers.countdown.@background.texture texture",
    ["Castbar/Group countdown text"] = "opt.castbar.global.timers.countdown.@label.position label.size label.x label.y time.font time.format time.position "
        .. timerText,
    ["Castbar/Group countdown own size"] = "opt.castbar.global.timers.countdown.@height own.size width",
}
