-- Auto-generated from CHANGELOG.md by tools/update-addon-changelog.ps1.
-- Edit CHANGELOG.md, then regenerate this file before packaging.
local _, ns = ...
ns = ns or {}
local ExportPublic = ns.ExportPublic or function(name, value)
    _G[name] = value
    return value
end

local data = {
    sourceSha256 = "0C51FDC6F949A07B66FBDEBF2B63C4FA3389F85A256C14E63797C0A22529BCEA",
    currentVersion = "7.1-beta3",
    historyFromVersion = "7.0.51",
    previousVersion = "7.06.1",
    rangeLabel = "7.06.1 -> 7.1-beta3",
    entries = {
        {
            version = "7.1-beta3",
            date = "2026-12-16",
            sections = {
                {
                    title = "WoW Forever",
                    bullets = {
                        {
                            text = "Target range fading. Hunters now use the game's ranged and melee attack checks. Warriors keep Charge in addition to melee reach. Other classes keep their spell ranges. Raptor Strike and Heroic Strike no longer count as proof that an enemy is close.",
                            linkless = true,
                        },
                        {
                            text = "Login and reload. MSUF checks the current target again when you enter the world, even if your target has not changed. Range fading works independently of whether you show swing timers.",
                            linkless = true,
                        },
                        {
                            text = "Focus, target of target and bosses. Each frame checks its own unit. Warriors and Hunters also check for nearby enemies inside the minimum range of Charge or Auto Shot.",
                            linkless = true,
                        },
                    },
                },
            },
        },
        {
            version = "7.06.1",
            date = "2026-12-11",
            sections = {
                {
                    title = "Fixes",
                    bullets = {
                        "Fixed the player castbar not showing channeled spells for some players while cast time text was enabled.",
                    },
                },
            },
        },
        {
            version = "7.06",
            date = "2026-12-05",
            sections = {
                {
                    title = "Highlights",
                    bullets = {
                        {
                            text = "Health and power animations. Choose new damage, healing, and fill-edge effects for health bars and preview them in the dropdowns. Power bars support smooth and chunked fills.",
                            linkless = true,
                        },
                        {
                            text = "Alternative Mana power text. Show your current mana, maximum mana, or percentage on the Alternative Mana bar, with adjustable size and position.",
                            linkless = true,
                        },
                        {
                            text = "Frame Outline. Enable Keep outline on frame under Bars > Frame Outline to draw True Outline artwork inside the frame edge.",
                            linkless = true,
                        },
                        {
                            text = "Search. Reopen recent searches and jump directly to the setting highlighted in the results.",
                            linkless = true,
                        },
                        {
                            text = "Druid resources. Choose how Player Power, Class Resource, and Alternative Mana stack by form when Player Power is detached.",
                            linkless = true,
                        },
                        {
                            text = "Edit Mode. Choose between overlapping elements before opening a settings panel. Hover a choice to see which element it controls.",
                            linkless = true,
                        },
                        {
                            text = "Group target highlight. Set the selected unit's border thickness and layer separately for party, raid, and Mythic Raid frames under Group Frames > Frame Indicators. A warning appears when the frame outline can cover the highlight.",
                            linkless = true,
                        },
                    },
                },
                {
                    title = "Fixes",
                    bullets = {
                        "Refined castbar spell text, timer spacing, and preview placement. Profile transfers preserve castbar layout settings.",
                        "Improved aura spacing, previews, and visibility as unit frames appear or disappear.",
                        "Refined frame outline placement and health change previews. Party and raid samples follow the live frame layout more closely.",
                        "Updated the Options window controls and improved menu previews and navigation at different window sizes.",
                        "The target highlight now draws above the normal frame outline at the same layer. Aggro and dispel borders retain priority at the same layer.",
                        "Group frame setup skips redundant border alpha updates. Preview frames create a target border only where they display one.",
                        "Blizzard frames that MSUF hides stay queued until combat ends when a new fight starts right after the previous one.",
                        "Fewer redundant updates for hidden auras, overshield glows, and castbars.",
                    },
                },
            },
        },
        {
            version = "7.0.51",
            date = "2026-11-28",
            sections = {
                {
                    title = "Fixes",
                    bullets = {
                        "Fixed a thin gap between the health bar texture and the frame outline on rectangular unit frames and in party and raid previews on Retail and WoW Forever.",
                    },
                },
            },
        },
    },
}

ns.MSUF_Changelog = data
ExportPublic("MSUF_Changelog", data)
