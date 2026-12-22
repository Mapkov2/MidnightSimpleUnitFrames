-- Auto-generated from CHANGELOG.md by tools/update-addon-changelog.ps1.
-- Edit CHANGELOG.md, then regenerate this file before packaging.
local _, ns = ...
ns = ns or {}
local ExportPublic = ns.ExportPublic or function(name, value)
    _G[name] = value
    return value
end

local data = {
    sourceSha256 = "FD7227A7F56D28EF0B96B06F4CBD74B7A812DDEBA2D6FDF0636780750CB60A89",
    currentVersion = "8.0.0-beta6",
    historyFromVersion = "7.0.4",
    previousVersion = "7.0.51",
    rangeLabel = "7.0.51 -> 8.0.0-beta6",
    entries = {
        {
            version = "8.0.0-beta6",
            date = "2026-12-22",
            sections = {
                {
                    title = "Highlights",
                    bullets = {
                        {
                            text = "Keep your frame colors when you cancel. Canceling a color change restores each frame's own color, even when you edited several frames together.",
                            linkless = true,
                        },
                        {
                            text = "Track casts through UI changes. Active casts keep updating while the interface is hidden. Late spell updates no longer leave the player castbar stuck after an empowered cast.",
                            linkless = true,
                        },
                        {
                            text = "Keep important auras in view. Custom Priority can now show an active spell farther down your list even when the icon limit is low.",
                            linkless = true,
                        },
                    },
                },
                {
                    title = "Auras and group frames",
                    bullets = {
                        "Fixed debuffs show the dispel borders and symbols you selected. The reminder preview uses the same spell order as your frames.",
                        "Changes to Boss and Arena auras reach every frame in the group. Opening settings preserves individual boss icon sizes.",
                        "Shields and incoming heals keep their out-of-range opacity when colors refresh.",
                    },
                },
                {
                    title = "Editing and profiles",
                    bullets = {
                        "Typed positions now place timer bars and the detached global cooldown bar where you expect. Clicking the preview without dragging keeps Fit enabled.",
                        "Search opens the matching aura list. Gamepad users can open the selected mover directly and return to the menu after answering a prompt.",
                        "Switching profiles outside the menu preserves inactive status settings. Turning off MSUF scaling leaves subsequent changes to Blizzard's UI scale in place.",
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
