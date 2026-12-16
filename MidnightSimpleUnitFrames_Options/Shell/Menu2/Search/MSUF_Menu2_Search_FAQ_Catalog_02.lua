local addonName, MSUF = ...
MSUF = MSUF or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local Data = M.SearchData or {}
M.SearchData = Data

-- Search FAQ catalog shard 02.
-- Declarative help rows only; routing and scoring live in the search index layer.
if type(Data.RegisterFAQProvider) == "function" then
    Data.RegisterFAQProvider(function(env)
        local SearchKeywordList, SEARCH_DISPEL_DEBUFF_KEYWORDS, SEARCH_HIGHLIGHT_BORDER_KEYWORDS, SEARCH_BLIZZARD_DISPEL_KEYWORDS,
            SEARCH_UNIT_AURA_DISPEL_KEYWORDS =
            Data.FAQEnv(env, [[
                SearchKeywordList SEARCH_DISPEL_DEBUFF_KEYWORDS SEARCH_HIGHLIGHT_BORDER_KEYWORDS
                SEARCH_BLIZZARD_DISPEL_KEYWORDS SEARCH_UNIT_AURA_DISPEL_KEYWORDS
            ]])

        return Data.FAQRows({
            {
                l = "Where do I change HP, name, or power text position?",
                a = "Open Frames > Unit Frames, select a unit, and use Name, Health text, or Power text for anchors," ..
                    " offsets, font sizes, and text slots.",
                p = "uf_player",
                t = "Opens: Frames > Unit Frames > Player",
                x = "Name Health text Power text anchor offset font size layer hp pattern",
                k = SearchKeywordList(
                    "hp text position|health text position|name position|power text position|move text|text anchor",
                    "text offset|name text|health pattern|power pattern|percent hp"
                ),
                y = 35,
            },
            {
                l = "How do I change health, power, or class colors?",
                a = "Open Style > Colors. Bar and prediction colors, Power Bar Colors, and Class Bar Colors control" ..
                    " HP, power, and class colors; Class Resource Colors covers secondary resources.",
                p = "opt_colors",
                t = "Opens: Style > Colors > Bar and prediction colors",
                x = "Bar and prediction colors Power Bar Colors Class Bar Colors health hp power class color",
                k = SearchKeywordList(
                    "health color|hp color|power color|mana color|class color|bar color|reaction color|npc color",
                    "color by class|farbe|farben"
                ),
                y = 200,
            },
            {
                l = "How do I change fonts and text?",
                a = "Style > Global Font controls shared font, outline, shadow, and name shortening. Frames > Unit" ..
                    " Frames controls per-unit text placement and slots.",
                p = "opt_fonts",
                t = "Opens: Style > Global Font",
                x = "Global Font Text Style Text Colors Name Shortening font size outline shadow",
                k = SearchKeywordList(
                    "font|fonts|text|schrift|name text|hp text|health text|power text|text size|font size|outline",
                    "shadow|name shortening|make text bigger|text too small"
                ),
                y = 25,
            },
            {
                l = "How do I reset positions or recover a broken layout?",
                a = "Open Dashboard > Display and recovery > Reset positions for frame movers. Use General > Profiles" ..
                    " when you want to reset, copy, import, or replace profile data.",
                p = "home",
                t = "Opens: Dashboard > Display and recovery",
                x = "Reset positions Factory Reset Profiles Print help recovery support",
                k = SearchKeywordList(
                    "reset positions|reset movers|frames off screen|frame offscreen|broken layout|recover layout",
                    "factory reset|fullreset|help reset|position reset"
                ),
                y = 45,
            },
            {
                l = "How do I import, export, or switch profiles?",
                a = "Open General > Profiles for active profile management, specialization auto-switching," ..
                    " import/export strings, Wago sharing, and profile resets.",
                p = "profiles",
                t = "Opens: General > Profiles",
                x = "Backup Transfer Export Import Profile Management Specialization Profiles Spec Profiles import export wago string",
                k = SearchKeywordList(
                    "profile|profiles|import|export|wago|copy profile|reset profile|profil|spec profile",
                    "profile string|import string|export string|share profile"
                ),
                y = 35,
            },
            {
                l = "How do I change bar textures, gradients, or outlines?",
                a = "Open Frames > Unit Frames > All frames. Bar look and textures, Gradients, and Outline and borders control" ..
                    " shared bar styling, or customize per frame in Unit Frames.",
                p = "opt_bars",
                t = "Opens: Frames > Unit Frames > All frames > Bar look and textures",
                x = "Bar look and textures Gradients Outline and borders texture gradient outline border",
                k = SearchKeywordList(
                    "bar texture|health texture|power texture|change texture|gradient|outline|border|bar border",
                    "frame outline|highlight border|shared texture"
                ),
                y = 560,
            },
        })
    end)
end
