-- Auto-generated from CHANGELOG.md by tools/update-addon-changelog.ps1.
-- Edit CHANGELOG.md, then regenerate this file before packaging.
local _, ns = ...
ns = ns or {}
local ExportPublic = ns.ExportPublic or function(name, value)
    _G[name] = value
    return value
end

local data = {
    sourceSha256 = "D86E724145BA35D90164B031794153411094E3CEFD454DB81824719ACA4BAA46",
    currentVersion = "7.07-beta1",
    historyFromVersion = "7.0.5",
    previousVersion = "7.06",
    rangeLabel = "7.06 -> 7.07-beta1",
    entries = {
        {
            version = "7.07-beta1",
            date = "2026-12-09",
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
        {
            version = "7.0.5",
            date = "2026-11-28",
            sections = {
                {
                    title = "Highlights",
                    bullets = {
                        {
                            text = "3D portraits. Open Unit Frames > Player > Portrait to try them. They're also available on other supported unit frames and party frames. On Retail and WoW Forever, affected portraits switch to 2D automatically during instanced combat. Player and pet portraits can stay in 3D.",
                            link = {
                                pageKey = "uf_player",
                                query = "3D portrait",
                                label = "Player Portrait Render",
                                sectionId = "portrait",
                                controlId = "menu2.uf_player.unit.portrait.portraitrender",
                                settingKey = "player.portraitRender",
                                prepareKind = "menuTab",
                                prepareValue = "general",
                            },
                        },
                        {
                            text = "Pixel-perfect alignment. Frame outlines, attached auras, castbars, castbar icons, and class resource pips line up on the physical pixel grid. Options and Edit Mode previews follow the same placement rules.",
                            linkless = true,
                        },
                        {
                            text = "Cast timer. Long casts show >30 while more than 30 seconds remain on supported timer displays, then switch to the countdown.",
                            linkless = true,
                        },
                        {
                            text = "Combat timer. Anchor it to the top-right corner of the chat window and choose plain text or square, round, curly, or angle brackets.",
                            linkless = true,
                        },
                        {
                            text = "Edit Mode pop-ups. When editable elements overlap, click to choose which settings pop-up opens. Hover a choice to highlight its element.",
                            linkless = true,
                        },
                    },
                },
                {
                    title = "Fixes and improvements",
                    bullets = {
                        "Fixed missing-health backgrounds at full opacity and cleaned up the first visible pixel along the frame outline. Class resource pips realign after UI scale changes.",
                        "Fixed rare party layout and portrait issues when joining in combat, and party sorting when names arrive late in a dungeon.",
                        "Fixed 3D portraits showing the previous target when Blizzard withholds the current target identity. That unit uses its own 2D portrait until the client can display a 3D model.",
                        "Player castbars attached to the Utility cooldown row match its width and position. Boss castbars retain their saved positions.",
                        "Aura previews follow in-game spacing and expiry. External defensive auras can use their own icon style and shape.",
                        "On WoW Forever, improved health and power updates for dependent unit frames and added Riptide ranks to group spell indicators.",
                        "The Bars page places its Party and Raid samples in the same position as the first live group frame and keeps visible groups in place.",
                        "Fixed unreadable separators in the Edit Mode movement hint.",
                        "Updated the Modern Dark preset.",
                    },
                },
            },
        },
    },
}

ns.MSUF_Changelog = data
ExportPublic("MSUF_Changelog", data)
