-- Group Layout: the class-priority rules and the custom anchor options the editor spec rows share.
local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local Schema = M.ControlSchema
local GP = M.GroupPage or {}
local Conf, QueueGF = GP.Conf, GP.QueueGF
local CurrentScope = GP.CurrentScope

local CLASS_PRIORITY_TOKENS = "WARRIOR,PALADIN,HUNTER,ROGUE,PRIEST,DEATHKNIGHT,SHAMAN,MAGE,WARLOCK,MONK,DRUID,DEMONHUNTER,EVOKER"
-- The class rows of this client. Blizzard's CLASS_SORT_ORDER names exactly the classes this client has (9 on
-- Classic Era, TBC and WoW Forever, 11 on Mists); RAID_CLASS_COLORS also
-- carries Death Knight, Monk and Demon Hunter there. The rows keep MSUF's order.
local function ClassPriorityDefinitions()
    local sortOrder, present = CLASS_SORT_ORDER, nil
    if type(sortOrder) == "table" and #sortOrder > 0 then
        present = {}
        for i = 1, #sortOrder do present[sortOrder[i]] = true end
    end
    local definitions, byKey = {}, {}
    for token in CLASS_PRIORITY_TOKENS:gmatch("[^,]+") do
        if present and present[token] or not present and RAID_CLASS_COLORS[token] then
            definitions[#definitions + 1] = { key = token, label = LOCALIZED_CLASS_NAMES_MALE[token] or token }
            byKey[token] = #definitions
        end
    end
    return definitions, byKey
end
-- The slot of each class (by its index in the definitions) in the scope's saved order: the saved tokens first, each once, then the rest.
local function ClassPrioritySlots(scope, definitions, byKey)
    local slots, seen, slot = {}, {}, 0
    for token in (Conf(scope).classOrder or CLASS_PRIORITY_TOKENS):gmatch("[^,%s]+") do
        local index = byKey[token]
        if index and not seen[index] then
            slot = slot + 1
            slots[index] = slot
            seen[index] = true
        end
    end
    for i = 1, #definitions do
        if not seen[i] then
            slot = slot + 1
            slots[i] = slot
        end
    end
    return slots
end

-- The custom anchor frame of the group and the options its editor takes; the editor spec row builds its box from the same ones.
local function IsStandardAnchorTarget(value)
    return value == nil or value == "" or value == "FREE" or value == "player" or value == "target"
        or value == "targettarget" or value == "focustarget" or value == "focus"
end
local function CurrentCustomAnchor()
    local value = Conf(CurrentScope()).anchorToFrame or ""
    return IsStandardAnchorTarget(value) and "" or value
end
local function SetCustomAnchor(value)
    value = value or ""
    local kind = CurrentScope()
    Conf(kind).anchorToFrame = (value ~= "") and value or nil
    QueueGF(kind, "rebuild")
end
local function CustomAnchorOptions(ctx, x, y, width)
    return {
        x = x,
        y = y,
        width = width,
        getValue = CurrentCustomAnchor,
        valueSetting = Schema.GroupKeys("anchorToFrame"),
        setValue = SetCustomAnchor,
        isCandidateAllowed = function(frame)
            local gf = MSUF.GF
            local owner = gf and gf.anchors and gf.anchors[CurrentScope()]
            local factory = MSUF.UF and MSUF.UF.Factory
            return not owner or not factory or type(factory.AnchorWouldCreateCycle) ~= "function"
                or (frame ~= owner and not factory.AnchorWouldCreateCycle(owner, frame))
        end,
        clearValue = function() SetCustomAnchor("") end,
        commitTitle = "Set Group Anchor",
        commitKey = function() return "group:anchorCustom:" .. tostring(CurrentScope()) end,
        pickTitle = "Pick Group Anchor",
        pickKey = function() return "group:anchorPick:" .. tostring(CurrentScope()) end,
        controlDomain = "group",
        controlPageKey = ctx and ctx.key,
        controlPath = "anchor.custom",
    }
end
M.GroupLayoutParts = { CustomAnchorOptions = CustomAnchorOptions,
    ClassPriorityTokens = CLASS_PRIORITY_TOKENS, ClassPriorityDefinitions = ClassPriorityDefinitions, ClassPrioritySlots = ClassPrioritySlots }
M.RegisterEditorSource("gf_layout", { title = "MSUF Group Layout", version = 31,
    variantKey = CurrentScope, viewStateKeys = { gfScope = true } })
