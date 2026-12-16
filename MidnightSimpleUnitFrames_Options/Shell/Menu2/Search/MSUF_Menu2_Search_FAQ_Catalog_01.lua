local addonName, MSUF = ...
MSUF = MSUF or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local Data = M.SearchData or {}
M.SearchData = Data

-- Search FAQ catalog shard 01.
-- Declarative help rows only; routing and scoring live in the search index layer.
if type(Data.RegisterFAQProvider) == "function" then
    Data.RegisterFAQProvider(function(env)
        local SearchKeywordList, DASHBOARD_ROUTE_RECOVERY, DASHBOARD_ROUTE_SCALING, DASHBOARD_ROUTE_CHANGELOG, SEARCH_DISPEL_DEBUFF_KEYWORDS,
            SEARCH_HIGHLIGHT_BORDER_KEYWORDS, SEARCH_DISPEL_OVERLAY_KEYWORDS, SEARCH_DEBUFF_STRIPE_KEYWORDS, SEARCH_DASHBOARD_RECOVERY_KEYWORDS,
            SEARCH_DASHBOARD_DISCORD_KEYWORDS, SEARCH_DASHBOARD_SUPPORT_KEYWORDS, SEARCH_DASHBOARD_WAGO_KEYWORDS, SEARCH_DASHBOARD_SCALING_KEYWORDS,
            SEARCH_DASHBOARD_CHANGELOG_KEYWORDS =
            Data.FAQEnv(env, [[
                SearchKeywordList DASHBOARD_ROUTE_RECOVERY DASHBOARD_ROUTE_SCALING DASHBOARD_ROUTE_CHANGELOG
                SEARCH_DISPEL_DEBUFF_KEYWORDS SEARCH_HIGHLIGHT_BORDER_KEYWORDS SEARCH_DISPEL_OVERLAY_KEYWORDS
                SEARCH_DEBUFF_STRIPE_KEYWORDS SEARCH_DASHBOARD_RECOVERY_KEYWORDS SEARCH_DASHBOARD_DISCORD_KEYWORDS
                SEARCH_DASHBOARD_SUPPORT_KEYWORDS SEARCH_DASHBOARD_WAGO_KEYWORDS SEARCH_DASHBOARD_SCALING_KEYWORDS
                SEARCH_DASHBOARD_CHANGELOG_KEYWORDS
            ]])

        return Data.FAQRows({
            {
                l = "Why are boss frames not visible?",
                a = "Boss frames normally appear only during boss encounters. Enable Boss in Frames > Unit Frames and use" ..
                    " Move things on my screen (Edit Mode, top right) to test or position them outside combat.",
                p = "uf_boss",
                t = "Opens: Frames > Unit Frames > Boss",
                x = "Enable Boss Whole frame Visibility Edit Mode",
                k = SearchKeywordList(
                    "boss frames not visible|boss frames hidden|why boss not show|warum sehe ich boss frames nicht",
                    "bossframes weg|boss preview|boss frames anzeigen|boss frames sichtbar|boss frames show"
                ),
                y = 20,
            },
            {
                l = "How do I unlock or move frames?",
                a = "Click Move things on my screen (Edit Mode, top right), select a frame, and drag it. Use Frames > Unit Frames >" ..
                    " Anchor only for exact anchor and X/Y fine-tuning.",
                p = "home",
                t = "Opens: Dashboard (use Move things on my screen, top right, to move frames)",
                x = "Edit Mode move frames drag position x offset y offset Anchor",
                k = SearchKeywordList(
                    "where do i move my unitframe|how to move unitframe|how to move a unitframe",
                    "how do i move unitframe|move unitframe|move unit frame|move frames|drag frames|position",
                    "verschieben|frames bewegen|edit mode|x offset|y offset|unitframe position|move player unitframe",
                    "move target unitframe|move focus unitframe|move pet unitframe|move boss unitframe",
                    "how do i move the player frame|move player frame|move target frame|move focus frame",
                    "move pet frame|move boss frame|drag player frame|drag target frame|player frame position",
                    "unlock|unlock frames|lock frames|frames locked|entsperren"
                ),
                y = 320,
            },
            {
                l = "How do I resize a unit frame?",
                a = "Open Frames > Unit Frames, choose the unit, and use Whole frame for width, height, and scale." ..
                    " Text sizes live under Name, Health text, or Power text.",
                p = "uf_player",
                t = "Opens: Frames > Unit Frames > Player",
                x = "Whole frame width height scale size player target focus boss pet",
                k = SearchKeywordList(
                    "resize unitframe|resize unit frame|make frame bigger|make player frame bigger",
                    "make target frame smaller|width height scale|unitframe size|frame size|frames too big",
                    "frames too small"
                ),
                y = 40,
            },
            {
                l = "How do I change castbars?",
                a = "Use Frames > Unit Frames for per-unit castbars and Frames > Unit Frames > All frames > Castbar for shared" ..
                    " textures, fill direction, ticks, and interrupt options.",
                p = "opt_castbar",
                t = "Opens: Frames > Unit Frames > All frames > Castbar",
                x = "Castbar Interrupt and latency Channel ticks Empowered Casts",
                k = SearchKeywordList(
                    "castbar|cast bar|interrupt|focus kick|channel ticks|zauberleiste|castbar texture",
                    "castbar direction|spell name"
                ),
                y = 20,
            },
            {
                l = "How do I resize party or raid frames?",
                a = "Open Frames > Group Frames and pick Party, Raid, or Mythic raid. Member frame and Scaling" ..
                    " control dimensions and size overrides; Whole group controls columns and growth.",
                p = "gf_layout",
                t = "Opens: Frames > Group Frames > Party",
                x = "Member frame Scaling Whole group width height spacing columns growth scale",
                k = SearchKeywordList(
                    "resize raid frames|resize party frames|resize group frames|raid frame size|party frame size",
                    "group frame size|raid frames too big|party frames too small|group scale"
                ),
                y = 45,
            },
        })
    end)
end
