local _, MSUF = ...
local M = MSUF.MSUF2
-- The All frames page as ten steps (MSUF_Menu2_UnitEditorHomes.lua reads it as a homes list, MSUF_Menu2_FrameDefaultsSteps.lua
-- paints the step rows). Generated from the checked step list (steps.tsv); the rule form is UnitEditorHomesData's. Status icons
-- has one section per indicator under the captions Icons and Texts.
local Data = {}
M.FrameDefaultsStepsData = Data
Data.homes = {
    {
        key = "Bar color", step = 1,
        sections = { "+Color", "Gradient", "Gloss", "Maximum-health loss", "Power bar" },
        switches = { ["Gradient"] = "enableGradient", ["Gloss"] = "healthGlossEnabled", ["Maximum-health loss"] = "tempMaxHealthEnabled" },
        styles = { ["Color"] = "color" },
    },
    {
        key = "Texture", step = 2,
        sections = { "+Health bar", "Power bar", "Castbar" },
        styles = { ["Health bar"] = "texture" },
    },
    {
        key = "Font", step = 3,
        sections = { "+Font", "Text style", "Shadow" },
    },
    {
        key = "Border and shape", step = 4,
        sections = { "+Outline", "Aggro border", "Dispel border", "Purge border", "Boss target border", "Highlights", "Rounded corners",
            "Slanted bars" },
        switches = { ["Rounded corners"] = "roundedFramesEnabled", ["Slanted bars"] = "slantedBarsEnabled" },
    },
    {
        key = "Texts", step = 5,
        sections = { "+Show", "Name", "Name length", "Health text", "Health text slots", "Power text", "Power text slots" },
        styles = { ["Show"] = "chips" },
    },
    {
        key = "Portrait", step = 6,
        sections = { "+Picture", "+Shape" },
        styles = { ["Picture"] = "pick", ["Shape"] = "pick" },
    },
    {
        key = "Aura icons", step = 7,
        sections = { "+Icon look", "Border and shadow", "Size and stacks", "Aura stacks", "Cooldown text", "Aura countdown", "Cooldown colors" },
    },
    {
        key = "Castbar", step = 8,
        sections = { "+Castbar", "Look", "Text", "Fill and motion", "Filters", "Channel ticks", "Empowered casts", "GCD bar", "Interrupt", "Latency",
            "Interrupt ready", "Interrupt ready on" },
        styles = { ["Interrupt ready on"] = "chips" },
    },
    {
        key = "Status icons", step = 9,
        sections = { "+Look", "~Icons", "Leader Icon", "Raid Marker", "Raid Group", "Combat", "Rested (player only)", "Incoming Rez",
            "PvP Flag (War Mode/PvP)", "Elite / Rare", "Role Icon", "Assist", "Ready Check", "Summon", "Phase", "Pet Happiness", "~Texts",
            "Level Text", "Race Text", "Class Text", "Dead / Offline Text", "Ghost Text", "AFK Text", "AFK Timer", "DND Text", "Stance",
            "Boss Number", "Eating / Drinking Text", "Threat %", "Layer Status Text" },
    },
    {
        key = "Absorbs and effects", step = 10,
        sections = { "+Absorbs", "Heal absorbs", "Heal prediction", "Bar effects" },
        switches = { ["Absorbs"] = "positive.enabled", ["Heal absorbs"] = "negative.enabled", ["Heal prediction"] = "prediction.enabled" },
    },
}
local rules = {}
Data.rules = rules
rules["Absorb and heal prediction"] = {
    ["Absorbs and effects/Absorbs"] = "opt.bars.global.absorb.positive.@anchor enabled full.health.stripe height offset.y opacity over.absorb texture",
    ["Absorbs and effects/Heal prediction"] = "opt.bars.global.absorb.heal.prediction.@all.healers anchor enabled height offset.y opacity texture",
    ["Absorbs and effects/Heal absorbs"] = "opt.bars.global.absorb.negative.@anchor enabled height offset.y opacity texture",
}
rules["Auras"] = {
    ["Aura icons/Cooldown colors"] = "opt.colors.advanced.auras.@color.auras.cooldown.text.safe.color color.auras.cooldown.text.urgent.color "
        .. "color.auras.cooldown.text.warning.color cooldown.color.by.time cooldown.safe.seconds cooldown.urgent.seconds cooldown.warning.seconds reset",
    ["Aura icons/Icon look"] = "auras3_styling.auras.style.@appearance.icon-skin.default appearance.icon-skin.open "
        .. "appearance.icon-style.styleborderenabled appearance.icon-style.styleshadowenabled lane.buff.auras3-icon-shape",
    ["Aura icons/Border and shadow"] = "auras3_styling.auras.style.appearance.icon-style.@border-style stylebordercolor-alpha styleborderthickness "
        .. "styleshadowcolor-alpha styleshadowsize",
    ["Aura icons/Size and stacks"] = "frame.defaults.shared.@group.icon.size show.stack.count stack.text.size",
    ["Aura icons/Aura stacks"] = "auras3_styling.auras.style.appearance.stack-text.@font outline rendering shadow shadowopacity shadowdistance color",
    ["Aura icons/Aura countdown"] = "auras3_styling.auras.style.appearance.countdown-text.@"
        .. "font outline rendering shadow shadowopacity shadowdistance color",
}
rules["Castbar"] = {
    ["Texture/Castbar"] = "opt.castbar.global.textures.castbar.@background.texture texture",
    ["Castbar/Filters"] = "opt.castbar.global.filters.castbar.@hide.long.casts hide.trade.skills show.pushback",
    ["Castbar/Text"] = "opt.castbar.global.@behavior.castbar.spell.name.font.size behavior.castbar.time.font.size "
        .. "name.shortening.castbar.spell.name.max.len name.shortening.castbar.spell.name.reserved.space name.shortening.shorten",
    ["Castbar/Fill and motion"] = "opt.castbar.global.behavior.castbar.@fade.enabled fill.direction oposite.direction.target shake.strength "
        .. "unified.direction",
    ["Castbar/Look"] = "opt.castbar.global.textures.castbar.artwork.enabled opt.castbar.global.textures.castbar.artwork.name.panel "
        .. "opt.castbar.global.textures.castbar.outline.thickness opt.castbar.global.textures.castbar.show.glow "
        .. "opt.castbar.global.textures.castbar.show.spark opt.castbar.global.textures.castbar.spark.overflow "
        .. "opt.colors.advanced.api.set.castbar.text.color opt.colors.advanced.api.set.interruptible.cast.color "
        .. "opt.colors.advanced.api.set.non.interruptible.cast.color opt.colors.advanced.castbar.reset opt.colors.advanced.general.castbar.bg "
        .. "opt.colors.advanced.general.castbar.border",
    ["Castbar/Latency"] = "opt.colors.advanced.general.castbar.latency",
    ["Castbar/Castbar"] = "frame.defaults.shared.cast.@height icon name time",
}
rules["Channel ticks"] = {
    ["Castbar/Channel ticks"] = "opt.castbar.global.behavior.castbar.@accent.last.tick show.channel.ticks channel.tick.sound",
}
rules["Frame shape"] = {
    ["Border and shape/Rounded corners"] = "opt.bars.global.rounded.rounded.@castbars class.resources corner.strength frames.enabled group.frames "
        .. "mouseover power.bars unit.frames",
    ["Border and shape/Slanted bars"] = "opt.bars.global.slanted.@apply.preset castbars class.resources direction enabled groups mouseover power units",
}
rules["Health"] = {
    ["Bar color/Color"] = "opt.colors.advanced.@appearance.bar.mode appearance.dark.mode.tone general.unified.bar",
    ["Bar color/Maximum-health loss"] = "opt.bars.global.temp.max.health.@background.opacity color enabled opacity texture",
    ["Texture/Health bar"] = "opt.bars.global.@scope.overrides.reset scope.selector textures.background textures.foreground",
    ["Bar color/Gloss"] = "opt.bars.global.gloss.@health.enabled health.strength power.enabled power.strength",
    ["Texture/Power bar"] = "opt.bars.global.textures.power.@background foreground",
    ["Absorbs and effects/Absorbs"] = "opt.colors.advanced.api.set.absorb.overlay.color",
    ["Texts/Health text"] = "opt.colors.advanced.font.text.mode.hp.text",
    ["Absorbs and effects/Heal absorbs"] = "opt.colors.advanced.api.set.heal.absorb.overlay.color",
    ["Absorbs and effects/Heal prediction"] = "opt.colors.advanced.prediction.heal.color",
}
rules["Interrupt and latency"] = {
    ["Castbar/Interrupt ready"] = "opt.castbar.global.interrupt.ready.kick.ready.auto.size opt.castbar.global.interrupt.ready.kick.ready.size "
        .. "opt.castbar.global.interrupt.ready.kick.ready.style opt.castbar.global.interrupt.ready.placement.kick.ready.anchor "
        .. "opt.castbar.global.interrupt.ready.placement.kick.ready.offset.x opt.castbar.global.interrupt.ready.placement.kick.ready.offset.y "
        .. "opt.castbar.global.interrupt.ready.placement.kick.ready.time.marker opt.castbar.global.interrupt.ready.placement.kick.ready.time.segment "
        .. "opt.colors.advanced.table.kick.not.ready.color opt.colors.advanced.table.kick.ready.color",
    ["Castbar/Interrupt ready on"] = "opt.castbar.global.interrupt.ready.kick.ready.show.@arena boss focus nameplates target",
    ["Castbar/Interrupt"] = "opt.castbar.global.behavior.castbar.interrupt.feedback.duration opt.castbar.global.behavior.castbar.interrupt.shake "
        .. "opt.colors.advanced.api.set.interrupt.feedback.cast.color opt.colors.advanced.api.set.interrupt.unavailable.cast.color",
    ["Castbar/Latency"] = "opt.castbar.global.textures.castbar.show.@latency latency.text",
}
rules["Name and texts"] = {
    ["Font/Font"] = "opt.colors.advanced.api.set.global.font.color opt.colors.advanced.font.use.palette opt.fonts.global.font.family "
        .. "opt.fonts.global.scope.overrides.reset opt.fonts.global.scope.selector",
    ["Texts/Health text"] = "opt.fonts.global.colors.color.health.text.by.health",
    ["Texts/Power text"] = "opt.fonts.global.colors.color.power.text.by.type",
    ["Font/Text style"] = "opt.fonts.global.text.style.@baseline opacity outline rendering",
    ["Font/Shadow"] = "opt.fonts.global.text.style.shadow.@distance enabled opacity",
    ["Texts/Name length"] = "opt.fonts.global.name.shortening.character.name.parts",
}
rules["Power"] = {
    ["Bar color/Power bar"] = "opt.colors.advanced.@api.set.power.bar.background.color bar.gradient.scope.selector bar.power.background.match.health "
        .. "bar.power.loss.color power.color.by.class",
    ["Texts/Power text"] = "opt.colors.advanced.font.text.mode.power.text",
}
rules["Status icons"] = {
    ["Status icons/Look"] = "uf_arena.unit.status.midnight_style uf_boss.unit.status.midnight_style uf_pet.unit.status.midnight_style",
    ["Status icons/Leader Icon"] = "frame.defaults.shared.@leader.icon.anchor leader.icon.layer leader.icon.offset.x leader.icon.offset.y "
        .. "leader.icon.size show.leader.icon",
    ["Status icons/Raid Marker"] = "frame.defaults.shared.@raid.marker.anchor raid.marker.layer raid.marker.offset.x raid.marker.offset.y "
        .. "raid.marker.size show.raid.marker",
    ["Status icons/Raid Group"] = "frame.defaults.shared.@raid.group.name.anchor raid.group.name.layer raid.group.name.offset.x "
        .. "raid.group.name.offset.y raid.group.name.size show.raid.group.in.name",
    ["Status icons/Combat"] = "frame.defaults.shared.@combat.state.indicator.anchor combat.state.indicator.layer combat.state.indicator.offset.x "
        .. "combat.state.indicator.offset.y combat.state.indicator.size show.combat.state.indicator",
    ["Status icons/Rested (player only)"] = "frame.defaults.shared.@rested.state.indicator.anchor rested.state.indicator.layer "
        .. "rested.state.indicator.offset.x rested.state.indicator.offset.y rested.state.indicator.size show.resting.indicator",
    ["Status icons/Incoming Rez"] = "frame.defaults.shared.@incoming.res.indicator.anchor incoming.res.indicator.layer incoming.res.indicator.offset.x "
        .. "incoming.res.indicator.offset.y incoming.res.indicator.size show.incoming.res.indicator",
    ["Status icons/PvP Flag (War Mode/PvP)"] = "frame.defaults.shared.@pvp.indicator.anchor pvp.indicator.layer pvp.indicator.offset.x "
        .. "pvp.indicator.offset.y pvp.indicator.size show.pvp.indicator",
    ["Status icons/Elite / Rare"] = "frame.defaults.shared.@elite.icon.anchor elite.icon.layer elite.icon.offset.x elite.icon.offset.y elite.icon.size "
        .. "show.elite.icon",
    ["Status icons/Role Icon"] = "frame.defaults.shared.role.@icon icon.anchor icon.layer icon.size icon.x icon.y",
    ["Status icons/Assist"] = "frame.defaults.shared.assist.@icon icon.anchor icon.layer icon.size icon.x icon.y",
    ["Status icons/Ready Check"] = "frame.defaults.shared.ready.check.@anchor icon layer size x y",
    ["Status icons/Summon"] = "frame.defaults.shared.summon.@anchor icon icon.size layer x y",
    ["Status icons/Phase"] = "frame.defaults.shared.phase.@anchor icon icon.size layer x y",
    ["Status icons/Pet Happiness"] = "frame.defaults.shared.@pet.happiness.indicator.anchor pet.happiness.indicator.layer "
        .. "pet.happiness.indicator.offset.x pet.happiness.indicator.offset.y pet.happiness.indicator.size show.pet.happiness.indicator",
}
rules["Empowered Casts"] = {
    ["Castbar/Empowered casts"] = "opt.castbar.global.empowered.empower.@color.stages stage.blink stage.blink.time",
}
rules["GCD bar"] = {
    ["Castbar/GCD bar"] = "opt.castbar.global.gcd.gcd.bar.combat.only opt.castbar.global.gcd.gcd.bar.detached opt.castbar.global.gcd.gcd.bar.height "
        .. "opt.castbar.global.gcd.gcd.bar.idle opt.castbar.global.gcd.gcd.bar.opacity opt.castbar.global.gcd.gcd.bar.width "
        .. "opt.castbar.global.gcd.gcd.bar.x opt.castbar.global.gcd.gcd.bar.y opt.castbar.global.gcd.show.gcdbar "
        .. "opt.castbar.global.gcd.show.gcdbar.spell opt.castbar.global.gcd.show.gcdbar.time opt.colors.advanced.castbar.gcd.override.custom.color "
        .. "opt.colors.advanced.castbar.gcd.override.enabled",
}
rules["Bar gradients"] = {
    ["Bar color/Gradient"] = "opt.bars.global.gradient.enable.gradient opt.bars.global.gradient.enable.power.gradient "
        .. "opt.bars.global.gradient.health.direction.up opt.bars.global.gradient.health.strength opt.bars.global.gradient.power.direction.up "
        .. "opt.bars.global.gradient.power.strength opt.colors.advanced.appearance.gradient.enabled opt.colors.advanced.appearance.gradient.reset "
        .. "opt.colors.advanced.appearance.gradient.strength opt.colors.advanced.general.health.gradient.high "
        .. "opt.colors.advanced.general.health.gradient.low opt.colors.advanced.general.health.gradient.mid "
        .. "schema:opt_bars:menu2.opt.bars.global.gradient.health.direction.down schema:opt_bars:menu2.opt.bars.global.gradient.health.direction.left "
        .. "schema:opt_bars:menu2.opt.bars.global.gradient.health.direction.right schema:opt_bars:menu2.opt.bars.global.gradient.power.direction.down "
        .. "schema:opt_bars:menu2.opt.bars.global.gradient.power.direction.left schema:opt_bars:menu2.opt.bars.global.gradient.power.direction.right",
}
rules["Outline and borders"] = {
    ["Border and shape/Outline"] = "opt.bars.global.outline.@class.color color inside layer texture thickness",
    ["Border and shape/Aggro border"] = "opt.bars.global.highlight.aggro.roles opt.bars.global.highlight.border.mode.aggro.outline.mode "
        .. "opt.bars.global.highlight.preview.aggro opt.colors.advanced.api.set.aggro.border.color opt.colors.advanced.bar.reset",
    ["Border and shape/Boss target border"] = "opt.bars.global.highlight.@boss.target.mode preview.boss_target",
    ["Border and shape/Highlights"] = "opt.bars.global.highlight.border.thickness opt.bars.global.highlight.priority.enabled "
        .. "opt.bars.global.highlight.priority.order.order opt.colors.advanced.highlight.mouseover.color",
    ["Border and shape/Dispel border"] = "opt.bars.global.highlight.@border.mode.dispel.outline.mode dispel.show.on dispel.trigger preview.dispel",
    ["Border and shape/Purge border"] = "opt.bars.global.highlight.border.mode.purge.outline.mode opt.bars.global.highlight.preview.purge "
        .. "opt.colors.advanced.bar.purge.border.color",
}
rules["Bar animation"] = {
    ["Texts/Power text"] = "opt.bars.global.power.realtime.text",
    ["Absorbs and effects/Bar effects"] = "opt.colors.advanced.@bar.health.loss.color health.fx.ember.color health.fx.flare.color health.fx.flash.color "
        .. "health.fx.ghost.color health.fx.glow.color health.fx.spark.color health.fx.splash.color health.fx.sweep.color",
    ["Aura icons/Icon look"] = "auras3_styling.auras.style.appearance.buff.animate-new-icons",
}
rules["Name"] = {
    ["Texts/Name length"] = "opt.fonts.global.name.shortening.@enabled format max.length no.ellipsis style",
    ["Texts/Name"] = "frame.defaults.shared.name.font.size opt.fonts.global.colors.npc.name opt.fonts.global.colors.player.name",
    ["Texts/Show"] = "frame.defaults.shared.show.name",
}
rules["HP Text"] = {
    ["Texts/Show"] = "frame.defaults.shared.show.hp",
    ["Texts/Health text"] = "frame.defaults.shared.health.text.decimals",
    ["Texts/Health text slots"] = "frame.defaults.shared.@hp.text.center.font.size hp.text.center.hide.percent.symbol hp.text.left.font.size "
        .. "hp.text.left.hide.percent.symbol hp.text.right.font.size hp.text.right.hide.percent.symbol text.center text.left text.right",
}
rules["Power Text"] = {
    ["Texts/Show"] = "frame.defaults.shared.show.power.text",
    ["Texts/Power text slots"] = "frame.defaults.shared.power.text.@center center.font.size center.hide.percent.symbol left left.font.size "
        .. "left.hide.percent.symbol right right.font.size right.hide.percent.symbol",
}
rules["Status text"] = {
    ["Status icons/Level Text"] = "frame.defaults.shared.@level.indicator.anchor level.indicator.layer level.indicator.offset.x "
        .. "level.indicator.offset.y level.indicator.size show.level.indicator",
    ["Status icons/Race Text"] = "frame.defaults.shared.@race.indicator.anchor race.indicator.layer race.indicator.offset.x race.indicator.offset.y "
        .. "race.indicator.size show.race.indicator",
    ["Status icons/Class Text"] = "frame.defaults.shared.@class.text.indicator.anchor class.text.indicator.layer class.text.indicator.offset.x "
        .. "class.text.indicator.offset.y class.text.indicator.size show.class.text.indicator",
    ["Status icons/Dead / Offline Text"] = "frame.defaults.shared.status.@dead.text.enabled text.anchor text.layer text.offset.x text.offset.y "
        .. "text.size",
    ["Status icons/Ghost Text"] = "frame.defaults.shared.status.ghost.text.@anchor enabled layer offset.x offset.y size",
    ["Status icons/AFK Text"] = "frame.defaults.shared.status.afktext.@anchor enabled layer offset.x offset.y size",
    ["Status icons/AFK Timer"] = "frame.defaults.shared.status.afktimer.@anchor enabled layer offset.x offset.y size",
    ["Status icons/DND Text"] = "frame.defaults.shared.status.dndtext.@anchor enabled layer offset.x offset.y size",
    ["Status icons/Stance"] = "frame.defaults.shared.@show.stance.indicator stance.indicator.anchor stance.indicator.layer stance.indicator.offset.x "
        .. "stance.indicator.offset.y stance.indicator.size",
    ["Status icons/Boss Number"] = "frame.defaults.shared.@boss.number.indicator.anchor boss.number.indicator.layer boss.number.indicator.offset.x "
        .. "boss.number.indicator.offset.y boss.number.indicator.size show.boss.number.indicator",
    ["Status icons/Eating / Drinking Text"] = "frame.defaults.shared.status.consumption.text.@anchor enabled layer offset.x offset.y size",
    ["Status icons/Threat %"] = "frame.defaults.shared.@show.threat.indicator threat.indicator.anchor threat.indicator.layer threat.indicator.offset.x "
        .. "threat.indicator.offset.y threat.indicator.size threat.text threat.text.anchor threat.text.layer threat.text.size threat.text.x "
        .. "threat.text.y",
    ["Status icons/Layer Status Text"] = "frame.defaults.shared.layer.status.@text text.anchor text.layer text.size text.x text.y",
}
rules["Cooldown text"] = {
    ["Aura icons/Cooldown text"] = "auras3_styling.auras.style.appearance.round-up-duration-text frame.defaults.shared.cooldown.decimal.seconds "
        .. "frame.defaults.shared.cooldown.text.anchor frame.defaults.shared.cooldown.text.size frame.defaults.shared.show.cooldown.text",
}
rules["Portrait"] = {
    ["Portrait/Picture"] = "frame.defaults.shared.portrait.@mode pick render size.override",
    ["Portrait/Shape"] = "frame.defaults.shared.portrait.shape",
}
