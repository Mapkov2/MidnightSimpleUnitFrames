-- Auto-generated from CHANGELOG.md by tools/update-addon-changelog.ps1.
-- Edit CHANGELOG.md, then regenerate this file before packaging.
local _, ns = ...
ns = ns or {}
local ExportPublic = ns.ExportPublic or function(name, value)
    _G[name] = value
    return value
end

local data = {
    sourceSha256 = "35B63342CEBF8B8091141D56AFACCD695ECB1BD1D179E3FBBC97A48FDC5C5DE8",
    currentVersion = "7.10",
    historyFromVersion = "7.0.51",
    previousVersion = "7.0.51",
    rangeLabel = "7.0.51 -> 7.10",
    entries = {
        {
            version = "7.10",
            date = "2026-12-17",
            sections = {
                {
                    title = "Highlights",
                    bullets = {
                        {
                            text = "Follow a highlight to its setting and use See New Features to return. Only Got it dismisses the highlights permanently.",
                            linkless = true,
                        },
                        {
                            text = "Choose from ten frame presets without MSUF Suite. With Suite installed, you can continue setup with the same layout.",
                            linkless = true,
                        },
                        {
                            text = "Divide health bars into ten sections with small or wide gaps, or mark every 10% with a line.",
                            linkless = true,
                        },
                        {
                            text = "Animate individual health textures. Open Motion on a texture layer to choose Light sweep, Flow, Shimmer, Pulse, Wave, Molten or Embers. Adjust speed, strength and direction on each layer. Limit the effect to filled health or let it cover the whole bar. Off restores the static texture.",
                            linkless = true,
                        },
                        {
                            text = "See your threat lead above 100%. On Classic Era, TBC and Forever, unit and group frames can show how far the tank is ahead of the next player when the game supplies a lead. Players who do not have aggro still see their progress toward pulling it.",
                            linkless = true,
                        },
                    },
                },
                {
                    title = "Frame and aura customization",
                    bullets = {
                        "Set buff and debuff icon opacity separately for each unit. The preview reflects values from fully transparent to fully opaque. Each row keeps its own setting when you transfer a profile.",
                        "Place the Elite / Rare icon to the left or right of the unit name as well as at the existing frame positions.",
                        "Adjust the gap between party member targets from 0 to 40 with Target spacing. The preview and menu search include the new control.",
                        "Align class resource text left, center or right while keeping your X and Y offsets. Existing layouts default to centered text.",
                        "On Retail, Brewmasters can show Stagger as a percentage of maximum health. If the game restricts the numbers, the bar remains visible and the percentage stays hidden.",
                    },
                },
                {
                    title = "Castbars and global cooldown",
                    bullets = {
                        "Choose Global, On or Off for castbar glow separately on player, target, focus, boss and arena bars where available. Rounded bars, previews, copying and resets follow the selection.",
                        "Set a custom GCD color for the attached or detached global cooldown bar. Changing the color during a GCD updates the bar immediately. Resetting castbar colors clears the override.",
                        "Castbar profile links now include the custom global cooldown color and its switch.",
                        "Fixed successful casts being reported as interrupted when movement and the server response arrived close together. A previous cast finishing no longer interferes with a new channel.",
                        "Fixed a player cast completion error with incomplete profile settings.",
                    },
                },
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
                        "On WoW Forever, solo players can see their threat percentage when there is no second threat entry.",
                    },
                },
                {
                    title = "Class and client fixes",
                    bullets = {
                        "On Forever, a Hunter's Auto Shot timer restarts after a main-hand swing and drops its old duration when the ranged weapon changes.",
                        "Fixed Druid combo points, resource outlines and alternate mana falling out of sync when form and power updates arrive out of order. On Forever, a briefly missing form ID no longer disrupts the Cat Form layout.",
                        "Mana cost prediction resumes after form changes and channel stops. Repeated cast updates without an ID no longer discard a pending cost during a shift.",
                        "On Forever, elite units can use the readable level when the preferred level value is unavailable.",
                        "Added Retail 12.2 to the supported versions. Prevented errors from restricted stack counts, mana costs and interrupt timing on status bars. The unsupported interrupt timing projection is disabled on 12.2.",
                    },
                },
                {
                    title = "Auras, frames and profiles",
                    bullets = {
                        "Buff timers reconnect after world transitions on clients that support refreshing native durations.",
                        "Importing a profile or rolling back an import now refreshes aura layouts once after the profile is applied.",
                        "Fixed pandemic highlights and spell indicator tints spilling outside shaped frames.",
                        "Fixed health and power masks dropping off when group headers are reused.",
                        "Hiding Blizzard boss frames now also hides the compact boss container.",
                        "Unit tooltips respect the game's access restrictions and release ownership when a tooltip cannot be shown.",
                        "Fixed profile checkpoint comparisons when a stored number changed between positive and negative zero.",
                    },
                },
                {
                    title = "Options and appearance",
                    bullets = {
                        "Reduced memory use when searching a fully loaded menu. Search results still open the same settings in every language.",
                        "Menu sections reopen incrementally. Search waits for the page to finish laying out before scrolling to the selected setting.",
                        "The color picker can use palettes from installed MSUF Suite modules. More colors fit in the compact view and can be previewed.",
                        "Modern Dark now follows your global font for the menu and unit frames.",
                        "Refreshed the minimap and Edit Mode icons. Reset buttons use the undo icon, and menu captions and messages use simpler separators for better font compatibility.",
                        "The login greeting shows the client patch string. Updated all twelve locales and rebuilt both search indexes for the new settings.",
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
