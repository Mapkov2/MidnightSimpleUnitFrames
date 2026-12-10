-- Auto-generated from CHANGELOG.md by tools/update-addon-changelog.ps1.
-- Edit CHANGELOG.md, then regenerate this file before packaging.
local _, ns = ...
ns = ns or {}
local ExportPublic = ns.ExportPublic or function(name, value)
    _G[name] = value
    return value
end

local data = {
    sourceSha256 = "401735D283D815578019331CCAA9DFA79D106492BFA374504489F5A0B81835C5",
    currentVersion = "8.0.0-alpha4",
    historyFromVersion = "7.0.4",
    previousVersion = "8.0.0-alpha1",
    rangeLabel = "8.0.0-alpha1 -> 8.0.0-alpha4",
    entries = {
        {
            version = "8.0.0-alpha4",
            date = "2026-12-09",
            sections = {
                {
                    title = "Highlights",
                    bullets = {
                        {
                            text = "Unit and group frame editors. Pick a part to edit next to the live-style preview. The inspector groups related settings, explains disabled controls and links to the option that enables them. It remembers open groups, shows search hits under the part they edit and scrolls the active part into view.",
                            linkless = true,
                        },
                        {
                            text = "Party member targets. Attach each target bar to any side of its party member, or use the separate target block. Set the gap, texture and color. The attached bars follow their members in both the editor and Edit Mode previews. Rounded group styling also reaches member targets, group pets and allied boss bars.",
                            linkless = true,
                        },
                        {
                            text = "Player resources. The player preview defaults to the character's own class resource and shows configured extra health and Alternative Mana bars. The Class resource inspector groups appearance, colors, text, placement, visibility and class-specific controls. Detached power and class resource previews follow their live anchors, including when anchored to the Cooldown Manager.",
                            linkless = true,
                        },
                        {
                            text = "Faster Options. Options preloads during the login loading screen. Heavy sections and part lists build as they come into view. Search can still open a setting directly, and Options and Edit Mode pause background work while closed.",
                            linkless = true,
                        },
                    },
                },
                {
                    title = "Editors and previews",
                    bullets = {
                        "Edit aura lists and individual spell indicators inline in Basics. Aura settings show the selected spell or slot, with dependent rows updating as the selection changes. Gradient directions are shown together, and the corner palette stays on the indicator that opened it.",
                        "Select a preview part, status icon, text slot or layer to open its inspector. The editor highlights the selected part. The selection bar provides frame sizing where supported, and unit previews keep Animate beside Snap. Reset can restore one group part or find rows that inherit their defaults from the profile.",
                        "Shared bar, power, castbar and color settings use the same controls across the dedicated editors. Refreshed the Fonts, Colors, Gameplay, Icon Skins, Profiles and Swing Timers pages and their previews. Frame Presets are available from the dashboard with a standalone Core install.",
                        "Fixed selection and preview state after leaving a part, using Back or returning from combat. Settings changed through /msuf reset or /msuf absorb refresh an already open editor. Group layout, status text, border tests and per-frame appearance controls are available again in the new editors.",
                    },
                },
                {
                    title = "Castbars, auras and Retail 12.2",
                    bullets = {
                        "The player castbar waits for a channel's stop event or verified duration to end it when a local countdown reaches zero. Castbar previews are available outside the Options menu.",
                        "On Retail 12.2, interrupt-ready time markers and shaded segments are unavailable. Normal castbars and interrupt-ready colors remain available.",
                        "On Retail 12.2, MSUF uses an owned unit tooltip. Status bars use readable values or quantities that Blizzard marks as safe for native bar widgets. Restricted resource counts remain available as text where supported, and restricted mana cost previews stay hidden.",
                        "On Retail 12.2, group aura filters can follow Blizzard's party-frame debuff exclusions. Restricted raid markers use the matching icon artwork. MSUF also handles the new Blizzard boss-frame container when its own boss frames replace it.",
                    },
                },
                {
                    title = "Startup, performance and profiles",
                    bullets = {
                        "Unit frames do less work when shown again. Preview updates skip redundant settings reads, and group indicators share spell state across each repaint. Group settings, profile preset loading and font lists avoid repeated work.",
                        "Modernized import validation and kept support for existing profile settings. Menu, history and integration errors report through the client's error handler so failures can be diagnosed.",
                        "The guided tour and upgrade highlights were retired. The first-time setup remains available.",
                    },
                },
                {
                    title = "Testing this alpha",
                    bullets = {
                        "The package contains Core, Options and Locales for Retail, WoW Forever, Classic Era, Burning Crusade Classic and Mists of Pandaria Classic. Alpha builds are intended for testing. Back up profiles before upgrading and include your client version when reporting a problem.",
                        "Some editor controls may be missing from global search. You can still open them from their editor.",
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
