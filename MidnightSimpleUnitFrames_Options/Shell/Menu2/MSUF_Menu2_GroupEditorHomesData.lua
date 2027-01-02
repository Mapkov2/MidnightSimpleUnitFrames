local _, MSUF = ...
local M = MSUF.MSUF2
-- Where every Group Frames setting lives in the editor (Party, Raid, Mythic raid, Priority frames): the list rows (homes), their
-- tabs and sections, and the rules that put each setting of a part in one section. Generated from the checked arrangement
-- (homes.tsv); the homes layer (MSUF_Menu2_UnitEditorHomes.lua) reads it, in the format the unit frames' data describes.
local Data = {}
M.GroupEditorHomesData = Data
Data.homes = {
    {
        key = "Whole group", sub = "Layout, size, position, fading", switch = "Whole group",
        sections = { "+Rows and growth", "On and off", "Size", "Position", "~When it shows", "Show and hide", "Fade", "Out of range", "~Look",
            "Background", "~Scale by raid size", "Scale and overrides", "1–10 players", "11–20 players", "21–25 players", "26+ players" },
    },
    {
        key = "Sorting", sub = "Roles, classes",
        sections = { "+Roles", "Classes", "Order" },
    },
    {
        key = "Borders and highlights", sub = "Target, focus, aggro, outline", focus = { "Target Highlight", "Frame Outline" },
        sections = { "Priority", "Target highlight", "Focus highlight", "Aggro", "~Frame", "Outline", "Border around the group" },
        labels = { Priority = "Border thickness and priority" },
    },
    {
        key = "Health bar", sub = "Absorbs, heal prediction, opacity",
        sections = { "+Color", "+Texture", "+Fill direction and segments", "Health change", "Absorbs", "Heal absorbs", "Heal prediction",
            "Gradient and gloss", "Maximum-health loss", "Opacity", "Saved bar style" },
        switches = { ["Maximum-health loss"] = "tempMaxHealthEnabled" },
        styles = { ["Color"] = "color", ["Texture"] = "texture" },
    },
    {
        key = "Power bar", sub = "Healer mana, border, gloss", switch = "Power",
        sections = { "+Show for roles", "+How it fills", "+What it shows", "Texture", "Gradient and gloss", "Border", "~Other bars", "Detached",
            "Healer mana bars" },
        switches = { ["Detached"] = "powerBarDetached" },
    },
    {
        key = "Portrait", switch = "Portrait",
        sections = { "+Picture", "Place and size", "Zoom and rotation", "Background and opacity", "Border" },
    },
    {
        key = "Text style", sub = "Fonts and shadow",
        sections = { "+Font", "+Shadow" },
    },
    {
        key = "Name", switch = "Name",
        sections = { "+On and place", "+Color", "Length and format", "Strip behind the name" },
    },
    {
        key = "Health text", switch = "Health text",
        sections = { "+Format and color", "~Positions", "Left", "Center", "Right" },
    },
    {
        key = "Power text", switch = "Power text",
        sections = { "+Format and color", "~Positions", "Left", "Center", "Right" },
    },
    {
        key = "Buffs", auraTabs = true, focus = "Buffs",
        tabs = {
            { label = "Buffs", parts = { "Buffs", "Auras" },
                sections = { "+Show as", "+Show only", "Never show", "Blacklist", "Order", "~On the icon", "Cooldown", "Stack count", "Duration bar",
                    "~How they look", "Rows and place", "Icon look", "Bars: shape and icon", "~All auras", "Set up" },
            },
            { label = "Externals", parts = { "Externals" },
                sections = { "+Rows and place", "Order", "~On the icon", "Cooldown", "Stack count", "Duration bar", "~How they look", "Icon look" },
            },
            { label = "My spells", parts = { "Spell indicators" },
                sections = { "+Spells", "Where it shows", "Highlight the health bar", "~On the icon", "Cooldown", "Stack count", "Duration bar",
                    "~How they look", "Icon look" },
            },
            { label = "Corners", parts = { "Corner indicators" },
                sections = { "+Corner icons" },
            },
            { label = "Missing buffs", parts = { "Buff coverage" },
                sections = { "+Which buffs", "Place and size" },
            },
        },
        switches = { ["Cooldown"] = "showcooldownswipe", ["Stack count"] = "showstacks", ["Duration bar"] = "showdurationbar" },
        styles = { ["Show as"] = "pick", ["Show only"] = "groupfilter" },
        labels = { ["Show only"] = "Which buffs" },
    },
    {
        key = "Debuffs", auraTabs = true, focus = "Debuffs",
        tabs = {
            { label = "Debuffs", parts = { "Debuffs", "Auras" },
                sections = { "+Show as", "+Show only", "Never show", "Blacklist", "Order", "~On the icon", "Cooldown", "Stack count", "Duration bar",
                    "~How they look", "Rows and place", "Icon look", "Bars: shape and icon" },
            },
        },
        switches = { ["Cooldown"] = "showcooldownswipe", ["Stack count"] = "showstacks", ["Duration bar"] = "showdurationbar" },
        styles = { ["Show as"] = "pick", ["Show only"] = "groupfilter" },
        labels = { ["Show only"] = "Which debuffs" },
    },
    {
        -- Several independent switches (border, bar color, icon, stripe) and no key for all of them: the row counts what is on.
        key = "Dispel", sub = "Border, color, icon, stripe", count = "dispel",
        sections = { "+Dispel border", "Dispel color on the bar", "Dispel icon", "Debuff stripe" },
        labels = { ["Dispel color on the bar"] = "Dispel highlight" },
    },
    {
        key = "Status icons", sub = "Role, leader, ready check, AFK …", count = "status", style = "icons",
    },
    {
        key = "Member targets", sub = "What each member targets", switch = "Member targets",
        -- Spacing and offsets wait in their own closed section: the open one builds fewer controls on the first visit.
        sections = { "+Place and size", "Spacing and offset", "Color" },
    },
}
local rules = {}
Data.rules = rules
rules["Whole group"] = {
    ["Whole group/On and off"] = "gf_layout.group.basics.frame_provider gf_layout.group.field.clickcastenabled gf_layout.group.field.enabled "
        .. "gf_layout.group.field.smallraidasparty gf_layout.group.scope.use_msuf_now gf_priority.group.overview.enabled "
        .. "gf_priority.group.selection.auto_tanks",
    ["Whole group/Rows and growth"] = "gf_layout.group.field.centersolo gf_layout.group.field.collapseemptygroups "
        .. "gf_layout.group.field.growth gf_layout.group.field.maxcolumns gf_layout.group.field.preserveraidgroups "
        .. "gf_layout.group.field.spacing gf_layout.group.field.unitspercolumn "
        .. "gf_layout.group.sorting.class_priority.row.evoker gf_priority.group.placement.attach_gap gf_priority.group.placement.attach_offset "
        .. "gf_priority.group.placement.growth gf_priority.group.placement.mode gf_priority.group.placement.spacing "
        .. "gf_priority.group.placement.unitspercolumn gf_priority.group.selection.max_frames",
    ["Borders and highlights/Target highlight"] = "opt.colors.advanced.group.frame.color.target",
}
rules["Member targets"] = {
    ["Member targets/Color"] = "gf_layout.group.@color.targetscolor field.targetsbartexture field.targetscolormode",
    ["Member targets/Place and size"] = "gf_layout.group.field.@targetsattach targetsattachpoint targetsenabled targetsheight "
        .. "targetsincludeplayer targetstextsize targetswidth",
    ["Member targets/Spacing and offset"] = "gf_layout.group.field.@targetscolumns targetsspacing targetsx targetsy",
}
rules["Opacity"] = {
    ["Whole group/Fade"] = "gf_layout.group.field.@alphaexcludepredictionbars alphaexcludetextportrait fadeinonshow offlinealpha offlinefadeenabled "
        .. "oocfadealpha oocfadeenabled opacityenabled",
    ["Health bar/Opacity"] = "gf_layout.group.field.@hpbaralpha hpbgalpha",
}
rules["Visibility"] = {
    ["Whole group/Show and hide"] = "gf_layout.group.field.@hideinclientscene hideinhousing hidemythicgroupsfivetoeight hideofflinedelay "
        .. "hideofflineenabled hideofflineincombat showpartyinraid showplayer showsolo",
}
rules["Scaling"] = {
    ["Whole group/Scale and overrides"] = "gf_layout.group.field.@autoscaleaurasonresize autoscaleindicatorsonresize autoscaletrackedonresize "
        .. "excludehiddengroups framescalemanual framescalemode layouttiersenabled",
    ["Whole group/1–10 players"] = "gf_layout.group.field.@scaleat10 tier10growth tier10height tier10position tier10width tier10x tier10y",
    ["Whole group/11–20 players"] = "gf_layout.group.field.@scaleat20 tier20growth tier20height tier20position tier20width tier20x tier20y",
    ["Whole group/21–25 players"] = "gf_layout.group.field.@scaleat25 tier25growth tier25height tier25position tier25width tier25x tier25y",
    ["Whole group/26+ players"] = "gf_layout.group.field.@scaleover25 tier40growth tier40height tier40position tier40width tier40x tier40y",
}
rules["Health"] = {
    ["Health bar/Health change"] = "gf_layout.group.field.@healthedgestyle healthgainstyle healthlossstyle",
    ["Health bar/Gradient and gloss"] = "opt.bars.global.gloss.health.enabled opt.bars.global.gloss.health.strength "
        .. "opt.bars.global.gradient.enable.gradient opt.bars.global.gradient.health.direction.up opt.bars.global.gradient.health.strength "
        .. "opt.colors.advanced.group.frame.color.health.gradient.high opt.colors.advanced.group.frame.color.health.gradient.low "
        .. "opt.colors.advanced.group.frame.color.health.gradient.mid",
    ["Health bar/Saved bar style"] = "opt.bars.global.scope.override.enabled",
    ["Health bar/Fill direction and segments"] = "gf_layout.group.field.reversefill opt.bars.global.slanted.direction gf_layout.group.field.healthtenths",
    ["Health bar/Maximum-health loss"] = "opt.bars.global.temp.max.health.@background.opacity color enabled opacity texture",
    ["Health bar/Color"] = "opt.colors.advanced.group.frame.health.@color fallback.mode mode",
    ["Health text/Format and color"] = "opt.fonts.global.colors.color.health.text.by.health",
}
rules["Sorting"] = {
    ["Sorting/Roles"] = "gf_layout.group.@field.playerfirstinrole field.sortalphabeticalwithinrole field.sortbyrole field.sortrolesacrossraid "
        .. "sorting.role_priority.row.damager sorting.role_priority.row.healer sorting.role_priority.row.tank",
    ["Sorting/Classes"] = "gf_layout.group.@field.sortclasspriority sorting.class_priority.row.deathknight sorting.class_priority.row.demonhunter "
        .. "sorting.class_priority.row.druid sorting.class_priority.row.evoker sorting.class_priority.row.hunter sorting.class_priority.row.mage "
        .. "sorting.class_priority.row.monk sorting.class_priority.row.paladin sorting.class_priority.row.priest sorting.class_priority.row.rogue "
        .. "sorting.class_priority.row.shaman sorting.class_priority.row.warlock sorting.class_priority.row.warrior",
    ["Sorting/Order"] = "gf_layout.group.field.sortmode",
}
rules["Anchor"] = {
    ["Whole group/Position"] = "gf_layout.group.@anchor.custom.value field.anchorpoint field.anchortoframe field.offsetx field.offsety",
}
rules["Buffs"] = {
    ["Buffs/Blacklist"] = "aura_lists.card gf_auras.auras.group-workspace.scope.mythicraid.lane.buff.blacklist.add "
        .. "gf_auras.auras.group-workspace.scope.mythicraid.lane.buff.blacklist.add-preset-set "
        .. "gf_auras.auras.group-workspace.scope.mythicraid.lane.buff.blacklist.add-preset-spell "
        .. "gf_auras.auras.group-workspace.scope.party.lane.buff.blacklist.add "
        .. "gf_auras.auras.group-workspace.scope.party.lane.buff.blacklist.add-preset-set "
        .. "gf_auras.auras.group-workspace.scope.party.lane.buff.blacklist.add-preset-spell "
        .. "gf_auras.auras.group-workspace.scope.raid.lane.buff.blacklist.add "
        .. "gf_auras.auras.group-workspace.scope.raid.lane.buff.blacklist.add-preset-set "
        .. "gf_auras.auras.group-workspace.scope.raid.lane.buff.blacklist.add-preset-spell",
    ["Buffs/Cooldown"] = "auras3_styling.auras.style.appearance.round-up-duration-text "
        .. "gf_auras.auras.group-style.lane.buff.cooldown-swipe-direction gf_auras.auras.group-style.lane.buff.cooldownanchor "
        .. "gf_auras.auras.group-style.lane.buff.cooldowndecimalseconds gf_auras.auras.group-style.lane.buff.cooldownsize "
        .. "gf_auras.auras.group-style.lane.buff.cooldownx gf_auras.auras.group-style.lane.buff.cooldowny "
        .. "gf_auras.auras.group-style.lane.buff.showcooldown gf_auras.auras.group-style.lane.buff.showcooldownswipe",
    ["Buffs/Icon look"] = "gf_auras.auras.@group-style.lane.buff.animate-new-icons group-style.lane.buff.iconzoom group-style.lane.buff.showtooltip "
        .. "group-workspace.open-aura-style",
    ["Buffs/Duration bar"] = "gf_auras.auras.group-style.lane.buff.@durationbardirection durationbardisplay durationbarheight durationbarposition "
        .. "showdurationbar",
    ["Buffs/Stack count"] = "gf_auras.auras.group-style.lane.buff.@showstacks stackanchor stacksize stackx stacky",
    ["Buffs/Order"] = "gf_auras.auras.group-style.lane.buff.@sort-direction sortmethod",
    ["Buffs/Bars: shape and icon"] = "gf_auras.auras.group-workspace.lane.buff.@bars.bar-growth bars.bar-texture bars.combine-debuff-bars "
        .. "bars.fill-color bars.fill-color-mode bars.icon-position bars.icon-size bars.icon-spacing bars.outline-color bars.outline-color-mode "
        .. "bars.outline-style bars.outline-thickness layout.aura-bar-fill",
    ["Buffs/Rows and place"] = "gf_auras.auras.group-workspace.lane.buff.@enabled layout.anchor layout.growth layout.icon-scale layout.layer "
        .. "layout.max layout.perrow layout.size layout.spacing",
    ["Buffs/Never show"] = "gf_auras.auras.group-workspace.lane.buff.filters.@hide-permanent max-duration",
    ["Buffs/Show only"] = "gf_auras.auras.group-workspace.lane.buff.filters.@native.all native.bigdefensive native.bigdefensiveplayer "
        .. "native.externaldefensive native.externaldefensiveplayer native.msuf-group-highlights-v1 native.player native.raid native.raidincombat "
        .. "native.raidplayer native.important native.importantplayer native.raidincombatplayer only-mine",
    ["Buffs/Show as"] = "gf_auras.auras.group-workspace.lane.buff.layout.show-as-bars",
}
rules["Debuffs"] = {
    ["Debuffs/Blacklist"] = "aura_lists.card gf_auras.auras.group-workspace.scope.mythicraid.lane.debuff.blacklist.add-preset-set "
        .. "gf_auras.auras.group-workspace.scope.mythicraid.lane.debuff.blacklist.add-preset-spell "
        .. "gf_auras.auras.group-workspace.scope.party.lane.debuff.blacklist.add-preset-set "
        .. "gf_auras.auras.group-workspace.scope.party.lane.debuff.blacklist.add-preset-spell "
        .. "gf_auras.auras.group-workspace.scope.raid.lane.debuff.blacklist.add-preset-set "
        .. "gf_auras.auras.group-workspace.scope.raid.lane.debuff.blacklist.add-preset-spell",
    ["Debuffs/Cooldown"] = "auras3_styling.auras.style.appearance.round-up-duration-text "
        .. "gf_auras.auras.group-style.lane.debuff.cooldown-swipe-direction gf_auras.auras.group-style.lane.debuff.cooldownanchor "
        .. "gf_auras.auras.group-style.lane.debuff.cooldowndecimalseconds gf_auras.auras.group-style.lane.debuff.cooldownsize "
        .. "gf_auras.auras.group-style.lane.debuff.cooldownx gf_auras.auras.group-style.lane.debuff.cooldowny "
        .. "gf_auras.auras.group-style.lane.debuff.showcooldown gf_auras.auras.group-style.lane.debuff.showcooldownswipe",
    ["Debuffs/Icon look"] = "gf_auras.auras.@group-style.lane.debuff.animate-new-icons group-style.lane.debuff.iconzoom "
        .. "group-style.lane.debuff.showtooltip group-workspace.open-aura-style",
    ["Debuffs/Duration bar"] = "gf_auras.auras.group-style.lane.debuff.@durationbardirection durationbardisplay durationbarheight "
        .. "durationbarposition showdurationbar",
    ["Debuffs/Stack count"] = "gf_auras.auras.group-style.lane.debuff.@showstacks stackanchor stacksize stackx stacky",
    ["Debuffs/Order"] = "gf_auras.auras.group-style.lane.debuff.@sort-direction sortmethod",
    ["Debuffs/Bars: shape and icon"] = "gf_auras.auras.group-workspace.lane.debuff.@bars.bar-growth bars.bar-texture bars.fill-color "
        .. "bars.fill-color-mode bars.icon-position bars.icon-size bars.icon-spacing bars.outline-color bars.outline-color-mode bars.outline-style "
        .. "bars.outline-thickness layout.aura-bar-fill",
    ["Debuffs/Rows and place"] = "gf_auras.auras.group-workspace.lane.debuff.@enabled layout.anchor layout.growth layout.icon-scale layout.layer "
        .. "layout.max layout.perrow layout.size layout.spacing",
    ["Debuffs/Show only"] = "gf_auras.auras.group-workspace.lane.debuff.filters.@hide-blizzard-hidden native.all native.crowd-control "
        .. "native.dispellable native.nonplayer native.player native.raid native.raid-player-dispellable native.raidincombat "
        .. "native.important native.importantplayer native.raidincombatplayer native.crowdcontrolplayer non-player only-mine",
    ["Debuffs/Never show"] = "gf_auras.auras.group-workspace.lane.debuff.filters.@hide-permanent max-duration",
    ["Debuffs/Show as"] = "gf_auras.auras.group-workspace.lane.debuff.layout.show-as-bars",
}
rules["Externals"] = {
    ["Buffs/Cooldown"] = "auras3_styling.auras.style.appearance.round-up-duration-text "
        .. "gf_auras.auras.group-style.lane.externals.cooldown-swipe-direction gf_auras.auras.group-style.lane.externals.cooldownanchor "
        .. "gf_auras.auras.group-style.lane.externals.cooldowndecimalseconds gf_auras.auras.group-style.lane.externals.cooldownsize "
        .. "gf_auras.auras.group-style.lane.externals.cooldownx gf_auras.auras.group-style.lane.externals.cooldowny "
        .. "gf_auras.auras.group-style.lane.externals.showcooldown gf_auras.auras.group-style.lane.externals.showcooldownswipe",
    ["Buffs/Icon look"] = "gf_auras.auras.@group-style.lane.externals.animate-new-icons group-style.lane.externals.iconzoom "
        .. "group-style.lane.externals.showtooltip group-workspace.open-aura-style",
    ["Buffs/Duration bar"] = "gf_auras.auras.group-style.lane.externals.@durationbardirection durationbardisplay durationbarheight "
        .. "durationbarposition showdurationbar",
    ["Buffs/Stack count"] = "gf_auras.auras.group-style.lane.externals.@showstacks stackanchor stacksize stackx stacky",
    ["Buffs/Order"] = "gf_auras.auras.group-style.lane.externals.@sort-direction sortmethod",
    ["Buffs/Rows and place"] = "gf_auras.auras.group-workspace.lane.externals.@auto-blacklist-buffs enabled layout.anchor layout.growth "
        .. "layout.icon-scale layout.layer layout.max layout.perrow layout.size layout.spacing",
}
rules["Auras"] = {
    ["Buffs/Blacklist"] = "aura_lists.card",
    ["Buffs/Set up"] = "gf_auras.auras.@group-style.root.dynamicscale group-workspace.root.enabled",
}
rules["Spell indicators"] = {
    ["Buffs/Cooldown"] = "auras3_styling.auras.style.appearance.round-up-duration-text gf_auras.group.spell.style.cooldownanchor "
        .. "gf_auras.group.spell.style.cooldowndecimalseconds gf_auras.group.spell.style.cooldownsize "
        .. "gf_auras.group.spell.style.cooldownswipereverse gf_auras.group.spell.style.cooldownx gf_auras.group.spell.style.cooldowny "
        .. "gf_auras.group.spell.style.showcooldownswipe gf_auras.group.spell.style.showcooldowntext",
    ["Buffs/Icon look"] = "gf_auras.@auras.spell.style.animate-new-icons group.spell.icon_scale group.spell.icon_zoom group.spell.note.icon_skin "
        .. "group.spell.style.alpha group.spell.style.showtooltip",
    ["Buffs/Spells"] = "gf_auras.group.spell.@enabled multi_spec.selector multi_spec.tracked note.shared preview_all selected.auto_blacklist "
        .. "selected.enabled selected.layer selected.only_mine selected.spell_ids selected_aura spec tile.slot.1",
    ["Buffs/Highlight the health bar"] = "gf_auras.group.spell.@frame.alpha frame.color frame.layer frame.priority frame.thickness "
        .. "selected.frame.type",
    ["Buffs/Where it shows"] = "gf_auras.group.spell.@placed.anchor placed.barshowtimer placed.barsmoothfill placed.bartimeranchor placed.bartimerx "
        .. "placed.bartimery placed.barwidth placed.growth placed.iconeffect placed.size selected.color selected.placed.type",
    ["Buffs/Duration bar"] = "gf_auras.group.spell.style.@durationbardirection durationbardisplay durationbarheight durationbarposition "
        .. "showdurationbar",
    ["Buffs/Stack count"] = "gf_auras.group.spell.style.@showstacks stackanchor stacksize stackx stacky",
}
rules["Corner indicators"] = {
    ["Buffs/Corner icons"] = "gf_indicators.group.corner.alpha gf_indicators.group.corner.assignment.bl gf_indicators.group.corner.assignment.br "
        .. "gf_indicators.group.corner.assignment.c gf_indicators.group.corner.assignment.tl gf_indicators.group.corner.assignment.tr "
        .. "gf_indicators.group.corner.editor.category gf_indicators.group.corner.editor.color gf_indicators.group.corner.editor.filter "
        .. "gf_indicators.group.corner.editor.mode gf_indicators.group.corner.editor.spell_ids gf_indicators.group.field.cienabled "
        .. "gf_indicators.group.field.cilayer gf_indicators.group.field.cisize opt.colors.advanced.group.frame.color.ci.aggro.color",
}
rules["Debuff Stripe"] = {
    ["Dispel/Debuff stripe"] = "gf_bars.group.field.debuffstripeedge gf_bars.group.field.debuffstripeenabled "
        .. "gf_bars.group.field.debuffstripeheight opt.colors.advanced.group.frame.alpha.debuff.stripe.alpha "
        .. "opt.colors.advanced.group.frame.color.debuff.stripe.color",
}
rules["Dispel Overlay"] = {
    ["Dispel/Dispel color on the bar"] = "gf_bars.group.field.@dispeloverlayalpha dispeloverlayenabled dispeloverlaylayer dispeloverlayonhealth "
        .. "dispeloverlaypreview dispeloverlaystyle dispeloverlaytrigger",
}
rules["Dispel Symbol"] = {
    ["Dispel/Dispel icon"] = "gf_bars.group.field.@dispelsymbolalpha dispelsymbolanchor dispelsymbolenabled dispelsymbolgrowth dispelsymbollayer "
        .. "dispelsymbolmode dispelsymbolsize dispelsymbolspacing dispelsymbolstyle dispelsymboltrigger",
}
rules["Dispel"] = {
    ["Dispel/Dispel border"] = "gf_auras.auras.group-style.lane.debuff.dispel-border-mode "
        .. "opt.bars.global.highlight.border.mode.dispel.outline.mode opt.bars.global.highlight.dispel.show.on "
        .. "opt.bars.global.highlight.dispel.trigger opt.bars.global.highlight.preview.dispel",
}
rules["Heal Prediction"] = {
    ["Health bar/Heal prediction"] = "opt.bars.global.absorb.heal.prediction.@all.healers anchor enabled height offset.y opacity texture",
}
rules["Absorb (negative)"] = {
    ["Health bar/Heal absorbs"] = "opt.bars.global.absorb.negative.@anchor enabled height offset.y opacity texture",
}
rules["Absorb (positive)"] = {
    ["Health bar/Absorbs"] = "opt.bars.global.absorb.positive.@anchor enabled full.health.stripe height offset.y opacity over.absorb texture",
}
rules["Health text"] = {
    ["Health text/Format and color"] = "gf_layout.group.field.@healthtextdecimals hpfullvalueshort hptextreverse showhptext textdelimiter textlayer",
    ["Health text/Center"] = "gf_layout.group.text.hp.slot.@absorb|hpTextCenterAbsorbIcon hide_percent|hpTextCenterHidePercentSymbol "
        .. "mode|textCenter size|hpTextCenterFontSize",
    ["Health text/Left"] = "gf_layout.group.text.hp.slot.@absorb|hpTextLeftAbsorbIcon hide_percent|hpTextLeftHidePercentSymbol mode|textLeft "
        .. "size|hpTextLeftFontSize",
    ["Health text/Right"] = "gf_layout.group.text.hp.slot.@absorb|hpTextRightAbsorbIcon hide_percent|hpTextRightHidePercentSymbol mode|textRight "
        .. "size|hpTextRightFontSize",
}
rules["Textures"] = {
    ["Power bar/Texture"] = "gf_layout.group.appearance.mythicraid.powerbarbgtexture gf_layout.group.appearance.mythicraid.powerbartexture "
        .. "gf_layout.group.appearance.party.powerbarbgtexture gf_layout.group.appearance.party.powerbartexture "
        .. "gf_layout.group.appearance.raid.powerbarbgtexture gf_layout.group.appearance.raid.powerbartexture "
        .. "gf_priority.group.appearance.powerbarbgtexture gf_priority.group.appearance.powerbartexture",
    ["Health bar/Texture"] = "gf_priority.group.appearance.barbackgroundtexture gf_priority.group.appearance.bartexture "
        .. "opt.bars.global.textures.background opt.bars.global.textures.foreground",
}
rules["Highlights"] = {
    ["Borders and highlights/Aggro"] = "opt.bars.global.highlight.@aggro.roles border.mode.aggro.outline.mode preview.aggro",
    ["Borders and highlights/Priority"] = "opt.bars.global.highlight.@border.thickness priority.enabled priority.order.order",
}
rules["Focus Highlight"] = {
    ["Borders and highlights/Focus highlight"] = "gf_indicators.group.field.hlfocusenabled gf_indicators.group.field.hlfocussize "
        .. "opt.colors.advanced.group.frame.color.hl.focus.color",
}
rules["Group Border"] = {
    ["Borders and highlights/Border around the group"] = "gf_indicators.group.field.groupborderenabled gf_indicators.group.field.groupborderpadding "
        .. "gf_indicators.group.field.groupbordersize opt.colors.advanced.group.frame.alpha.group.border.a "
        .. "opt.colors.advanced.group.frame.color.group.border",
}
rules["Show power bar border"] = {
    ["Power bar/Border"] = "gf_layout.group.field.@powerbarborderenabled powerbarborderthickness",
}
rules["Target Highlight"] = {
    ["Borders and highlights/Target highlight"] = "gf_indicators.group.field.@targetindicator targetindicatorlayer targetindicatorsize targetindicatorstyle",
}
rules["Frame Outline"] = {
    ["Borders and highlights/Outline"] = "gf_priority.group.appearance.baroutlineclasscolor gf_priority.group.appearance.baroutlinecolor "
        .. "gf_priority.group.appearance.baroutlinecolora gf_priority.group.appearance.baroutlineinside "
        .. "gf_priority.group.appearance.baroutlinelayer gf_priority.group.appearance.baroutlinestrata "
        .. "gf_priority.group.appearance.baroutlinetexture gf_priority.group.appearance.baroutlinethickness opt.bars.global.outline.class.color "
        .. "opt.bars.global.outline.color opt.bars.global.outline.inside opt.bars.global.outline.layer opt.bars.global.outline.texture "
        .. "opt.bars.global.outline.thickness",
}
rules["Portrait"] = {
    ["Portrait/Picture"] = "gf_layout.group.portrait.@enabled portraitcastspellicon portraitcrowdcontrol portraitclassstyle portraitclickable portraitrender "
        .. "portraitshape",
    ["Portrait/Background and opacity"] = "gf_layout.group.portrait.@portraitalpha portraitbgcolor portraitbgcolora portraitbgcolormode "
        .. "portraitbgenabled",
    ["Portrait/Border"] = "gf_layout.group.portrait.@portraitborderart portraitborderdirection portraitborderstyle portraitborderthickness "
        .. "portraitedgesoftness portraitfillborder",
    ["Portrait/Place and size"] = "gf_layout.group.@portrait.portraitdetachedpoint portrait.portraitdetachedto portrait.portraitheight "
        .. "portrait.portraitleveloffset portrait.portraitplacement portrait.portraitoverlayalign portrait.portraitsizemode "
        .. "portrait.portraitsizeoverride portrait.portraitwidth "
        .. "portrait.position preview.selection.portrait_offset_x preview.selection.portrait_offset_y",
    ["Portrait/Zoom and rotation"] = "gf_layout.group.portrait.@portraitmodelinstancecombat portraitmodelrotation portraitpanx portraitpany portraitzoom",
}
rules["Text settings"] = {
    ["Text style/Font"] = "opt.fonts.global.@font.family text.style.baseline text.style.opacity text.style.outline text.style.rendering",
    ["Text style/Shadow"] = "opt.fonts.global.text.style.shadow.@enabled opacity distance",
}
rules["Member frame"] = {
    ["Whole group/Size"] = "gf_layout.group.field.height gf_layout.group.field.width gf_priority.group.placement.height "
        .. "gf_priority.group.placement.width",
    ["Whole group/Background"] = "opt.colors.advanced.group.frame.@alpha.dead.bg.a background.color.mode background.fill.mode color.bg color.dead.bg "
        .. "state.dead.offline.enabled state.dead.offline.include.offline",
}
rules["Name"] = {
    ["Name/On and place"] = "gf_layout.group.field.@deadskull hidenameondeadoffline nameanchor namefontsize nametextlayer showname",
    ["Name/Color"] = "opt.fonts.global.@colors.npc.name colors.player.name scope.override.enabled",
    ["Name/Length and format"] = "opt.fonts.global.name.shortening.@format max.length no.ellipsis style",
}
rules["Name bar"] = {
    ["Name/Strip behind the name"] = "gf_layout.group.@color.namebar field.namebaralpha field.namebarenabled field.namebarheight",
}
rules["Power"] = {
    ["Whole group/On and off"] = "gf_layout.group.basics.raid_manager",
    ["Power bar/What it shows"] = "gf_layout.group.field.@embedpowerbarintohealth powerbarenabled powerheight",
    ["Power bar/How it fills"] = "gf_layout.group.field.@powerfilldirection powersmoothfill powerchunkedfill powertenths",
    ["Power bar/Detached"] = "gf_layout.group.field.@detachedpowerbarframeleveloffset detachedpowerbarheight detachedpowerbartextonbar "
        .. "detachedpowerbarwidth powerbardetached",
    ["Power bar/Show for roles"] = "gf_layout.group.field.@powershowdamager powershowhealer powershowtank",
    ["Power bar/Gradient and gloss"] = "opt.bars.global.@gloss.power.enabled gloss.power.strength gradient.enable.power.gradient "
        .. "gradient.power.direction.up gradient.power.strength",
    ["Power text/Format and color"] = "opt.fonts.global.colors.color.power.text.by.type",
}
rules["Healer mana bars"] = {
    ["Power bar/Healer mana bars"] = "gf_layout.group.field.healermanaenabled gf_layout.group.field.healermanaheight "
        .. "gf_layout.group.field.healermanashowvalue gf_layout.group.field.healermanatextsize gf_layout.group.field.healermanawidth "
        .. "gf_layout.group.field.healermanax gf_layout.group.field.healermanay opt.colors.advanced.group.frame.healer.mana.text.color",
}
rules["Power text"] = {
    ["Power text/Format and color"] = "gf_layout.group.@field.powertextdelimiter field.powertextlayer text.power.full_value_short text.power.show "
        .. "text.power.slot.hide_percent",
    ["Power text/Center"] = "gf_layout.group.text.power.slot.@mode|powerTextCenter size|powerTextCenterFontSize",
    ["Power text/Left"] = "gf_layout.group.text.power.slot.@mode|powerTextLeft size|powerTextLeftFontSize",
    ["Power text/Right"] = "gf_layout.group.text.power.slot.@mode|powerTextRight size|powerTextRightFontSize",
}
rules["Range fade"] = {
    ["Whole group/Out of range"] = "gf_layout.group.field.@rangefadealpha rangefadeenabled rangefadelayermode",
}
rules["Role Icon"] = {
    ["Status icons/Role Icon"] = "gf_indicators.group.@field.roleiconshowdps field.roleiconshowhealer field.roleiconshowtank status.selected.anchor "
        .. "status.selected.customicon status.selected.enabled status.selected.iconstyle status.selected.layer.extended status.selected.reset "
        .. "status.selected.size",
}
rules["Group Number"] = {
    ["Status icons/Group Number"] = "gf_indicators.group.field.@groupnumberanchor groupnumberlayer groupnumbersize groupnumberstyle showgroupnumber",
}
rules["Assist"] = {
    ["Status icons/Assist"] = "gf_indicators.group.status.selected.@anchor customicon enabled iconstyle layer.extended reset size",
}
rules["Level Text"] = {
    ["Status icons/Level Text"] = "gf_indicators.group.@field.leveltextdifficultycolor status.selected.anchor status.selected.enabled "
        .. "status.selected.layer.extended status.selected.reset status.selected.size",
}
rules["Leader"] = {
    ["Status icons/Leader"] = "gf_indicators.group.status.selected.@anchor customicon enabled iconstyle layer.extended reset size",
}
rules["Raid Marker"] = {
    ["Status icons/Raid Marker"] = "gf_indicators.group.status.selected.@anchor customicon enabled layer.extended reset size",
}
rules["Ready Check"] = {
    ["Status icons/Ready Check"] = "gf_indicators.group.status.selected.@anchor customicon enabled layer.extended reset size",
}
rules["Summon"] = {
    ["Status icons/Summon"] = "gf_indicators.group.status.selected.@anchor customicon enabled layer.extended reset size",
}
rules["Resurrect"] = {
    ["Status icons/Resurrect"] = "gf_indicators.group.status.selected.@anchor customicon enabled layer.extended reset size",
}
rules["PvP Flag (War Mode/PvP)"] = {
    ["Status icons/PvP Flag (War Mode/PvP)"] = "gf_indicators.group.status.selected.@anchor customicon enabled layer.extended reset size",
}
rules["Phase"] = {
    ["Status icons/Phase"] = "gf_indicators.group.status.selected.@anchor customicon enabled layer.extended reset size",
}
rules["Dead Text"] = {
    ["Status icons/Dead Text"] = "gf_indicators.group.status.selected.@anchor enabled layer.extended reset size",
}
rules["Ghost Text"] = {
    ["Status icons/Ghost Text"] = "gf_indicators.group.status.selected.@anchor enabled layer.extended reset size",
}
rules["AFK Text"] = {
    ["Status icons/AFK Text"] = "gf_indicators.group.status.selected.@anchor enabled layer.extended reset size",
}
rules["AFK Timer"] = {
    ["Status icons/AFK Timer"] = "gf_indicators.group.status.selected.@anchor enabled layer.extended reset size",
}
rules["DND Text"] = {
    ["Status icons/DND Text"] = "gf_indicators.group.status.selected.@anchor enabled layer.extended reset size",
}
rules["Buff coverage"] = {
    ["Buffs/Place and size"] = "gf_layout.group.field.@buffcoverageanchor buffcoveragelayer buffcoveragesize buffcoveragex buffcoveragey",
    ["Buffs/Which buffs"] = "gf_layout.group.field.@buffcoverageblessingdps1 buffcoverageblessingdps2 buffcoverageblessingdps3 "
        .. "buffcoverageblessingdruid buffcoverageblessinghealer1 buffcoverageblessinghealer2 buffcoverageblessinghealer3 "
        .. "buffcoverageblessinghunter buffcoverageblessingmage buffcoverageblessingpaladin buffcoverageblessingpriest "
        .. "buffcoverageblessingpriorities buffcoverageblessingrogue buffcoverageblessings buffcoverageblessingshaman buffcoverageblessingtank1 "
        .. "buffcoverageblessingtank2 buffcoverageblessingtank3 buffcoverageblessingwarlock buffcoverageblessingwarrior buffcoveragecombat "
        .. "buffcoverageenabled buffcoverageglow buffcoverageintellect buffcoveragespirit buffcoveragestamina buffcoveragethorns "
        .. "buffcoveragethornstankonly buffcoveragewild",
}
rules["Threat %"] = {
    ["Status icons/Threat %"] = "gf_indicators.group.@field.threattextbackground field.threattextcolorcurve status.selected.anchor "
        .. "status.selected.enabled status.selected.layer.extended status.selected.reset status.selected.size",
}
rules["Layer Status Text"] = {
    ["Status icons/Layer Status Text"] = "gf_indicators.group.status.selected.@anchor enabled layer.extended reset size",
}
rules["Eating / Drinking Text"] = {
    ["Status icons/Eating / Drinking Text"] = "gf_indicators.group.status.selected.@anchor enabled layer.extended reset size",
}
rules["Status icons"] = {
    ["Status icons/Assist"] = "gf_indicators.group.status.selected.enabled|assistIcon",
    ["Status icons/Layer Status Text"] = "gf_indicators.group.status.selected.enabled|layerStatusText",
    ["Status icons/Leader"] = "gf_indicators.group.status.selected.enabled|leaderIcon",
    ["Status icons/Level Text"] = "gf_indicators.group.status.selected.enabled|levelText",
    ["Status icons/Phase"] = "gf_indicators.group.status.selected.enabled|phaseIcon",
    ["Status icons/PvP Flag (War Mode/PvP)"] = "gf_indicators.group.status.selected.enabled|pvpIcon",
    ["Status icons/Raid Marker"] = "gf_indicators.group.status.selected.enabled|raidMarker",
    ["Status icons/Ready Check"] = "gf_indicators.group.status.selected.enabled|readyCheckIcon",
    ["Status icons/Resurrect"] = "gf_indicators.group.status.selected.enabled|resurrectIcon",
    ["Status icons/Role Icon"] = "gf_indicators.group.status.selected.enabled|roleIcon",
    ["Status icons/AFK Text"] = "gf_indicators.group.status.selected.enabled|statusAFKText",
    ["Status icons/AFK Timer"] = "gf_indicators.group.status.selected.enabled|statusAFKTimerText",
    ["Status icons/Eating / Drinking Text"] = "gf_indicators.group.status.selected.enabled|statusConsumptionText",
    ["Status icons/DND Text"] = "gf_indicators.group.status.selected.enabled|statusDNDText",
    ["Status icons/Ghost Text"] = "gf_indicators.group.status.selected.enabled|statusGhostText",
    ["Status icons/Dead Text"] = "gf_indicators.group.status.selected.enabled|statusText",
    ["Status icons/Summon"] = "gf_indicators.group.status.selected.enabled|summonIcon",
    ["Status icons/Threat %"] = "gf_indicators.group.status.selected.enabled|threatText",
}
