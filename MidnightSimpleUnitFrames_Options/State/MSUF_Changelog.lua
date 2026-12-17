-- Auto-generated from CHANGELOG.md by tools/update-addon-changelog.ps1.
-- Edit CHANGELOG.md, then regenerate this file before packaging.
local _, ns = ...
ns = ns or {}
local ExportPublic = ns.ExportPublic or function(name, value)
    _G[name] = value
    return value
end

local data = {
    sourceSha256 = "5C9D847359AB3A2625AA1F2D1B2DE9319F7AB40108F7F0B03043045E6FDB140B",
    currentVersion = "7.1-beta4",
    historyFromVersion = "7.0.51",
    previousVersion = "7.06.1",
    rangeLabel = "7.06.1 -> 7.1-beta4",
    entries = {
        {
            version = "7.1-beta4",
            date = "2026-12-17",
            sections = {
                {
                    title = "Highlights",
                    bullets = {
                        {
                            text = "Choose how to divide a health bar. Mark each 10% with a line or split the bar into ten sections with small or wide gaps. Undo restores the previous shape.",
                            linkless = true,
                        },
                        {
                            text = "Pick a starting layout. Frame setup includes ten presets even without MSUF Suite. With Suite installed, you can carry your choice into the rest of setup.",
                            linkless = true,
                        },
                        {
                            text = "Explore the 7.1 changes. Existing profiles get a one-time introduction with links to health divisions, party target spacing and texture motion. Open All changes to revisit earlier notes.",
                            linkless = true,
                        },
                    },
                },
                {
                    title = "Fixes",
                    bullets = {
                        "On WoW Forever, threat text can fall back to pull progress when playing solo without a second threat entry.",
                        "Profiles linked through Castbars now share the custom global cooldown color and its enable switch.",
                        "Refreshed the minimap and Edit Mode icons.",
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
