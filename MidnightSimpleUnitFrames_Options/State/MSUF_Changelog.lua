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
    historyFromVersion = "7.0.4",
    previousVersion = "7.0.51",
    rangeLabel = "7.0.51 -> 8.0.0-alpha10",
    entries = {
        {
            version = "8.0.0-alpha10",
            date = "2026-12-15",
            sections = {
                {
                    title = "Highlights",
                    bullets = {
                        {
                            text = "Move the frame you are editing. Enter Edit Mode from the toolbar or Move on screen to minimize the menu and work on the selected frame or group. The menu returns when you finish, unless you took control of the window or entered combat.",
                            linkless = true,
                        },
                        {
                            text = "Edit anchors directly. Choose what to attach to, the attachment points and the X and Y offsets. Numeric fields accept a decimal point or comma. Align supported frames with the first cooldown row and adjust the global cooldown layout origin.",
                            linkless = true,
                        },
                        {
                            text = "Preview the whole group. While editing one member, a small grid shows how the group grows as you change spacing, row and column limits or raid size.",
                            linkless = true,
                        },
                    },
                },
                {
                    title = "Edit Mode and previews",
                    bullets = {
                        "Improved selection and movement for hidden units, overlapping frames, group members and Priority Frames. A click without movement no longer starts a drag. Quick releases, interrupted drags and undo now follow the position you previewed.",
                        "Adjusted popup placement and scaling near screen edges. Fixed old focus requests reopening the wrong setting after a canceled menu action.",
                        "Previews follow the selected part after anchor edits and keep the whole castbar in view when selecting its icon, spell name or timer. Manual panning takes priority.",
                        "Improved the size fields, zoom, selection handles and layer shortcuts. Shift-click switches between moving text together or separately.",
                        "Group samples refresh after pending font and bar changes. Improved portrait, aura and background previews, including reuse of sample frames and returning from combat.",
                    },
                },
                {
                    title = "Unit and group editors",
                    bullets = {
                        "Updated Frame Defaults and per-frame overrides. The shared bar mode now warns that it resets individual modes. Empty text positions explain why font size is unavailable.",
                        "Improved detached power text contrast on bright fills and kept text slots aligned when changing bar layout. Detaching a castbar preserves its screen position.",
                        "Fixed name color swatches mixing local and inherited colors. Party, Raid and Mythic Raid editors use their own palettes, including health, power and dead or offline backgrounds where enabled.",
                        "The search index uses less memory when it first opens. It now builds the full search text for each setting on demand.",
                        "Updated status icon navigation and fixed spell indicator settings on first access. Refined aura controls, numeric labels, dropdown backgrounds, editor sections and search results.",
                        "On Retail, Brewmasters can show Stagger as a percentage of maximum health when the game makes the values available.",
                    },
                },
                {
                    title = "Setup and profiles",
                    bullets = {
                        "With a compatible MSUF Suite installer, preview the selected frame preset before applying it. Returning to setup keeps your selection.",
                        "Fixed stale profile variant selections after switching profiles. Updated all twelve locales and both search indexes.",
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
        {
            version = "7.0.4",
            date = "2026-11-20",
            sections = {
                {
                    title = "Highlights",
                    bullets = {
                        {
                            text = "Aura Lanes and Bars. Icons or bars per buff and debuff lane. Retail and WoW Forever.",
                            link = {
                                pageKey = "uf_player",
                                query = "show as bars",
                                label = "Player Buffs: Show as Bars",
                                sectionId = "auras",
                                controlId = "menu2.uf_player.auras.unit-workspace.lane.buff.layout.show-as-bars",
                                settingKey = "",
                                prepareKind = "unitAuraWorkspace",
                                prepareValue = "buff_bars",
                            },
                        },
                        {
                            text = "Player castbar Force Off. Hide Blizzard's castbar for Quartz or similar addons.",
                            link = {
                                pageKey = "uf_player",
                                query = "castbar provider",
                                label = "Castbar provider",
                                sectionId = "castbar",
                                controlId = "menu2.uf_player.unit.castbar.provider",
                                settingKey = "general.castbarPlayerBackend",
                                prepareKind = "unitCastbarTab",
                                prepareValue = "general",
                            },
                        },
                        {
                            text = "Party frames in raids. Keep your own subgroup visible.",
                            link = {
                                pageKey = "gf_layout",
                                query = "Show Party Frames in Raid",
                                label = "Show Party Frames in Raid",
                                sectionId = "layout_advanced",
                                controlId = "menu2.gf_layout.group.field.showpartyinraid",
                                settingKey = "gf_party.showPartyInRaid",
                                prepareKind = "groupScope",
                                prepareValue = "party",
                            },
                        },
                        {
                            text = "Outline Settings gear. Edit individual borders or use All outlines. Supports compatible Suite borders.",
                            link = {
                                pageKey = "opt_bars",
                                query = "bar outline thickness",
                                label = "Frame Outline gear",
                                sectionId = "bars_outline",
                                controlId = "menu2.opt.bars.global.outline.thickness",
                                settingKey = "",
                            },
                        },
                    },
                },
                {
                    title = "Aura Bar Layout options",
                    bullets = {
                        "Growth and fill. Four growth directions. Independent fill direction.",
                        "Combined bars. Buffs first, debuffs next. Shared Buff anchor and growth. Separate filters, sorting and limits.",
                        "Appearance. Textures, icon position and size, spacing, colors and outlines.",
                    },
                },
                {
                    title = "Fixes and improvements",
                    bullets = {
                        "See New Features. Unread notes are highlighted in the toolbar. Clicking the button takes you to the top of the latest notes, with links to highlighted settings.",
                        "Player channels. Penance and other casts that transition to channels keep their recipient names and spell ranks where ranks are supported.",
                        "WoW Forever range fading. Hostile targets recover when the initial range check has no result. Warlocks use the highest known Shadow Bolt rank, with Drain Life as a fallback.",
                        "Combined aura bars. Dragging joined buff and debuff bars in Edit Mode keeps the preview under the cursor until you release it.",
                        "Party and raid class colors. Health bars recover their class color after resurrection in instances, including when a frame reaches full health before combat ends.",
                        "Profiles. Inactive profiles stay compact, and restore points share identical settings to use less memory. Existing profiles retain supported aura-bar appearance options.",
                        "Options. Settings search uses less memory. Options and Edit Mode previews reflect the selected aura-bar layout and appearance. Choice popups and themed color fields render correctly.",
                        "Textures. The Blizzard-style unit frame texture is included in MSUF Core.",
                    },
                },
            },
        },
    },
}

ns.MSUF_Changelog = data
ExportPublic("MSUF_Changelog", data)
