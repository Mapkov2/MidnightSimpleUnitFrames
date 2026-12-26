--- TBC Classic target DoT aura IDs.
--- Baseline: WeakAuras TBC templates and ElvUI TBC filters, 2026-08-02.
local _, MSUF = ...
local A3 = MSUF.MSUF_Auras3

-- Each rank is named apart ("Deadly Poison II"), so the name match cannot join them.
A3.AuraSpellIDAliases[2818] = { 2819, 11353, 11354, 25349, 26968, 27187 }
A3.TargetDotDataVersion = "TBC-2.5.6.68941"
A3.TargetDotData = {
    DRUID = {
        { 1079, "Rip" }, { 1822, "Rake" }, { 5570, "Insect Swarm" },
        { 8921, "Moonfire" }, { 9007, "Pounce Bleed" },
    },
    HUNTER = {
        { 1978, "Serpent Sting" }, { 3034, "Viper Sting" },
        { 3043, "Scorpid Sting" }, { 13797, "Immolation Trap" },
        { 19386, "Wyvern Sting" }, { 24131, "Wyvern Sting" },
    },
    MAGE = {
        { 133, "Fireball" }, { 11366, "Pyroblast" }, { 12654, "Ignite" },
    },
    PRIEST = {
        { 589, "Shadow Word: Pain" }, { 2944, "Devouring Plague" },
        { 14914, "Holy Fire" }, { 34914, "Vampiric Touch" },
    },
    ROGUE = {
        { 703, "Garrote" }, { 1943, "Rupture" }, { 2818, "Deadly Poison" },
    },
    SHAMAN = {
        { 8050, "Flame Shock" },
    },
    WARLOCK = {
        { 172, "Corruption" }, { 348, "Immolate" },
        { 603, "Curse of Doom" }, { 980, "Curse of Agony" },
        { 18265, "Siphon Life" }, { 27243, "Seed of Corruption" },
        { 30108, "Unstable Affliction" },
    },
    WARRIOR = {
        { 772, "Rend" }, { 12721, "Deep Wounds" },
    },
}
