local addonName, MSUF = ...
MSUF = MSUF or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local Data = M.SearchData or {}
M.SearchData = Data

-- Search FAQ catalog shard 04.
-- Declarative help rows only; routing and scoring live in the search index layer.
if type(Data.RegisterFAQProvider) == "function" then
    Data.RegisterFAQProvider(function(env)
        local SearchKeywordList, SEARCH_DISPEL_DEBUFF_KEYWORDS, SEARCH_UNIT_AURA_DISPEL_KEYWORDS =
            Data.FAQEnv(env, [[
                SearchKeywordList SEARCH_DISPEL_DEBUFF_KEYWORDS SEARCH_UNIT_AURA_DISPEL_KEYWORDS
            ]])

        return Data.FAQRows({
            {
                l = "Why are party or raid frames not showing?",
                a = "Open Frames > Group Frames and select Party, Raid, or Mythic raid. Check Whole group: it must be" ..
                    " on, and it holds the solo and player display, the scale and the position.",
                p = "gf_layout",
                t = "Opens: Frames > Group Frames > Party",
                x = "Whole group Visibility show hide player solo party raid enable Scaling Anchor",
                k = SearchKeywordList(
                    "party frames not showing|raid frames not showing|group frames missing|party frames gone",
                    "raid frames gone|hide player solo|show party frames|show raid frames|group frames invisible",
                    "party hidden|raid hidden"
                ),
                y = 60,
            },
            {
                l = "How do I change dead, offline, AFK, or ready-check indicators?",
                a = "Open Frames > Group Frames and pick Party or Raid. Status icons (Dead, Offline, AFK, Ready Check," ..
                    " Role, Leader) are in the parts list; the focus highlight is under Borders and highlights.",
                p = "gf_indicators",
                t = "Opens: Frames > Group Frames > Party",
                x = "Status icons ready check dead ghost offline afk dnd leader assist role icon Focus Highlight",
                k = SearchKeywordList(
                    "dead icon|offline icon|afk icon|dnd icon|ghost icon|ready check icon|leader icon|assist icon",
                    "status icons|group status icon|raid status icon"
                ),
                y = 85,
            },
            {
                l = "How do I undo a change?",
                a = "Use Undo and Redo in the strip under every page. Shift-click Undo, or click Undo all, to take back" ..
                    " every change made since you last reloaded or switched profiles.",
                p = "home",
                t = "Undo and Redo sit under every page",
                x = "Undo Redo Undo all",
                k = SearchKeywordList(
                    "undo|redo|undo all|revert|revert changes|take back|go back a step|ctrl z|rueckgaengig|zuruecknehmen"
                ),
                y = 300,
            },
            {
                l = "How do I change the breath, fatigue, or other timer bars?",
                a = "Open Frames > Unit Frames > Player > Castbar > Timer bars. Breath, Fatigue, Feign death, Battle start," ..
                    " and Group countdown each have their own part with size, texture, label, and a switch to hide Blizzard's bar.",
                p = "opt_castbar",
                t = "Opens: Frames > Unit Frames > Player > Castbar > Timer bars > Breath",
                x = "Breath Fatigue Feign Death Battle Start Timer bar",
                -- The Changelog's Timer Bars link: the Breath part, not the general Castbar part.
                e = { pageKey = "opt_castbar", sectionId = "timer_bars", controlId = "menu2.opt.castbar.global.timers.breath.enabled",
                    settingKey = "general.castbarTimers.breath.enabled", prepareKind = "menuTab", prepareValue = "breath" },
                k = SearchKeywordList(
                    "breath|breath bar|underwater|mirror timer|fatigue|feign death|battle start|timer bar|timer bars",
                    "atem|atemleiste|erschoepfung"
                ),
                y = 300,
            },
        })
    end)
end
