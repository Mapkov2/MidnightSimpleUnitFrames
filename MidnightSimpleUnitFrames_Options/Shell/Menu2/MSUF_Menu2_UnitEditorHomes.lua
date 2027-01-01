local _, MSUF = ...
local M = MSUF.MSUF2
local T, Tr = M.Theme, M.TranslateText
local Space, Heights = T.spacing, T.controlHeights
local Data = M.UnitEditorHomesData
local Panels = M.EditorShellPanels
-- The unit editor's list rows: several small parts merged into one home each (Data.homes), the settings column showing a whole
-- home, its tabs and sections. Parts stay what the shell inspects (ui.inspectedKey is the part in focus); a home only says where
-- each setting of a part is shown. One layer for every editor with homes: a homes list carries its adapter and its data
-- (list.adapter, list.data); the unit frames use the defaults below, Group Frames and All frames (its steps) pass their own
-- (Homes.For); other editors can use FromParts for one part per home.
local Homes = {}
M.UnitEditorHomes = Homes
local adapter = M.EditorShell.Module("unitframes").adapter
-- The homes the parts list keeps in its closed "More parts" fold (ListEntries).
local FOLDED = { ["Extra textures"] = true, ["More settings"] = true }

-- token -> "Home/Section" of one part, read once from the rules (see the data file for the token form).
-- Decode a part's rules once, sharing both its home weights and the lookup table across scopes.
local ruleMaps = setmetatable({}, { __mode = "k" })
local function Rules(data, key)
    local maps = ruleMaps[data]
    if not maps then maps = {} ruleMaps[data] = maps end
    local rules = maps[key]
    if not rules then
        rules = {}
        for path, text in pairs(data.rules[key] or {}) do
            local home = path:match("^([^/]+)/")
            rules[home] = (rules[home] or 0) + #text
        end
        maps[key] = rules
    end
    return rules
end
local function Tokens(data, key)
    local rules = Rules(data, key)
    if rules.tokens then return rules.tokens end
    local map = {}
    for path, text in pairs(data.rules[key] or {}) do
        local prefix, rest = text:match("^([^ @]-)@(.*)$")
        for token in (rest or text):gmatch("%S+") do
            local name = (prefix or "") .. token
            local base = name:match("^([^|]+)|")
            if base then
                local fields = map[base]
                if type(fields) ~= "table" then fields = { fallback = fields } map[base] = fields end
                fields[name:sub(#base + 2)] = path
            elseif type(map[name]) == "table" then map[name].fallback = path
            else map[name] = path end
        end
    end
    rules.tokens = map
    return map
end
local function PathOf(part, setting, list)
    if part.targetOutput then return "Class resource/Size and place" end
    local map = list.tokens[part]
    if not map then
        map = Tokens(list.data, part.key)
        list.tokens[part] = map
    end
    local control = setting.control or ""
    local start = control:find("menu2.", 1, true) == 1 and 7 or 1
    local prefix = list.unitPrefix
    if control:find(prefix, start, true) == start then start = start + #prefix end
    local suffix = control:sub(start)
    local path = map[suffix]
    if type(path) == "table" then return path[(setting.savedKey or ""):match("([^.]+)$")] or path.fallback end
    return path
end

-- Whether a part has a setting for this frame (path: one its rules place in that "Home/Section"; twins: a repeated row counts too).
local function Offered(part, list, path, twins)
    -- All frames' status catalog, not built yet (FrameDefaults DeferStatus), counts as offered: reading it would build it at the open.
    if rawget(part, "settings") == nil and part.hasDefaults then return true end
    for _, s in ipairs(part.settings) do
        if (twins or not s.editorTwin) and list.adapter.IsAvailable(s, list.scope) and (not path or PathOf(part, s, list) == path) then
            return true
        end
    end
end
local function NewOwner(home, tab)
    return { home = home, tab = tab, sections = {}, byName = {} }
end
-- One section of a home or of one of its tabs. An open one (+) shows its rows under a plain title, the others fold. A caption (~)
-- names the sections after it, up to the next caption or open section.
local function AddSections(owner, names, spec, extra)
    local caption
    for _, raw in ipairs(names) do
        if raw:sub(1, 1) == "~" then caption = raw:sub(2)
        else
            local open = raw:sub(1, 1) == "+"
            local name = open and raw:sub(2) or raw
            if open then caption = nil end
            local tab = owner.tab
            local label = extra and extra[name] or spec.labels and spec.labels[name] or name
            local section = { name = name, label = name == "Rows and place" and "Rows and growth" or label,
                home = owner.home, tab = tab, style = spec.styles and spec.styles[name],
                id = owner.home.key .. "/" .. (tab and tab.label or "") .. "/" .. name }
            -- An open section has no caption. Keep the optional fields out of the common table allocation.
            if open then section.open = true elseif caption then section.caption = caption end
            local switch = tab and tab.switches and tab.switches[name] or spec.switches and spec.switches[name]
            if switch ~= nil then section.switch = switch end
            local byName = owner.byName
            if spec.parents and spec.parents[name] then section.parent = byName[spec.parents[name]]
            elseif name == "Blacklist" then section.parent = byName["Never show"]
            elseif name == "Saved bar style" then section.parent = byName["Gradient and gloss"]
            elseif name == "Set up" and caption == "All auras" then section.parent = byName["Rows and place"]
            elseif name:find("^Bars: ") then section.parent, section.barOnly = byName["Icon look"], true
            elseif name == "Absorbs" or name == "Heal absorbs" or name == "Heal prediction" then section.parent = byName["Health change"] end
            owner.sections[#owner.sections + 1], byName[name] = section, section
        end
    end
end
-- The section of a setting no rule names: the end of its part's home (or tab), never hidden.
local function More(owner)
    if not owner.more then
        AddSections(owner, { "More settings" }, {})
        owner.more = owner.byName["More settings"]
    end
    return owner.more
end
-- A status part is a unit frame's "status:<id>", or a part with a section of its own name in this home (a group's "Role Icon").
local function StatusSections(home, spec, parts, list)
    local names, labels = {}, {}
    for _, part in ipairs(parts) do
        local rules = list.data.rules[part.key]
        local id = part.key:match("^status:(.+)$") or rules and rules[home.key .. "/" .. part.key] and part.key
        if id then
            names[#names + 1], labels[id] = id, list.adapter.PartLabel(part, list.scope)
            home.statusParts[#home.statusParts + 1] = part
        end
    end
    AddSections(home, names, { styles = {}, switches = {} }, labels)
    for _, section in ipairs(home.sections) do section.status = true end
    AddSections(home, spec.sections or {}, spec)
end
local customKeys = { "Custom container 1", "Custom container 2", "Custom container 3" }
local function BuildHome(list, spec, parts)
    local home = { key = spec.key, label = spec.key, sub = spec.sub, count = spec.count, style = spec.style, step = spec.step, switchPart = nil,
        parts = {}, partSet = {}, tabOf = {}, statusParts = {}, firstSection = {} }
    -- A home is the owner of its own sections (those outside a tab).
    home.sections, home.byName, home.home = {}, {}, home
    for _, part in ipairs(parts) do
        if list.weights[part][spec.key] and not (spec.customSections and part.key:match("^Custom container [123]$")) then
            home.parts[#home.parts + 1], home.partSet[part] = part, true
        end
    end
    if #home.parts == 0 then return end
    if list.scope == "target" and spec.key == "Class resource" then home.sub = "Size and place" end
    home.switchPart = spec.switch and list.partByKey[spec.switch] or nil
    -- focus: the part the home opens on when its first section's first part would be the wrong one (Whole group's target color);
    -- a list names the next one for a frame without the first (Priority has no Target Highlight).
    for _, key in ipairs(type(spec.focus) == "table" and spec.focus or { spec.focus }) do
        local focus = list.partByKey[key]
        if not home.focusPart and focus and home.partSet[focus] and Offered(focus, list) then home.focusPart = focus end
    end
    if spec.count == "status" then StatusSections(home, spec, parts, list)
    else AddSections(home, spec.sections or {}, spec) end
    for _, tabSpec in ipairs(spec.tabs or {}) do
        local tab = { label = tabSpec.label, parts = {}, switches = tabSpec.switches }
        for _, key in ipairs(tabSpec.parts) do
            local part = list.partByKey[key]
            if part and home.partSet[part] then tab.parts[#tab.parts + 1], home.tabOf[key] = part, tab end
        end
        if tab.parts[1] then
            local owner = NewOwner(home, tab)
            tab.owner = owner
            AddSections(owner, tabSpec.sections, spec)
            if tabSpec.filterTitle then
                local filter = owner.byName["Show only"]
                filter.style, filter.open, filter.label, filter.switch = "unitfilter", true, tabSpec.filterTitle, ".filters.enabled"
                for _, section in ipairs(owner.sections) do
                    if section.caption == tabSpec.filterTitle then section.caption = nil end
                end
            end
            home.tabs = home.tabs or {}
            home.tabs[#home.tabs + 1] = tab
        end
    end
    if spec.auraTabs then
        home.auraTabs, home.count, home.switchPart = true, "auras", nil
        home.focusPart = home.tabs and home.tabs[1].parts[1] or home.focusPart
        if spec.customSections then home.customSpec, home.customTabs = spec, {} end
    end
    return home
end
-- The first section (in list order) each part has a rule for, so a preview pick or a list pick opens where that part starts.
local function FirstSections(home, list)
    local seen, data = home.firstSection, list.data
    local function Walk(owner)
        for _, section in ipairs(owner.sections) do
            local path = home.key .. "/" .. section.name
            for _, part in ipairs(home.parts) do
                local rules = data.rules[part.key]
                if not seen[part] and rules and rules[path] and (home.tabOf[part.key] or home) == (owner.tab or home) then
                    seen[part] = section
                    -- A home without a switch or tabs opens on the part of its first section (Health bar on Health), one with a
                    -- setting there for this frame.
                    if owner == home and not home.focusPart and Offered(part, list, path) then home.focusPart = part end
                end
            end
        end
    end
    for _, tab in ipairs(home.tabs or {}) do Walk(tab.owner) end
    Walk(home)
end
-- Where a picked part starts: its first section, or the next one when that has no row for this frame. A repeated row counts: the row it
-- repeats stands in that section (a group's Blacklist card). Asked for the picked part only, since it reads the part's settings:
-- asking for every part at the open (FirstSections) would place them all.
local function StartSection(list, home, part)
    if not home.firstSection[part] then return end
    local rules, tab = list.data.rules[part.key], home.tabOf[part.key]
    for _, section in ipairs((tab and tab.owner or home).sections) do
        local path = home.key .. "/" .. section.name
        if rules[path] and Offered(part, list, path, true) then return section end
    end
end

-- A custom list keeps its part and its saved keys when the player changes its aura type.
-- Reuse each lane's tabs, sections and widget owners, even across repeated changes and Undo.
local function ClearCustomTabs(home)
    while home.tabs[#home.tabs].custom do
        local part = table.remove(home.parts)
        table.remove(home.tabs)
        home.partSet[part], home.tabOf[part.key] = nil, nil
    end
    home.assigned = nil
end
local function RouteCustomTabs(list)
    if list.data ~= Data then return end
    local buffs, debuffs = list.byKey.Buffs, list.byKey.Debuffs
    if not (buffs and debuffs and buffs.tabs and debuffs.tabs) then return end
    local mask = 0
    for i, key in ipairs(customKeys) do
        local item = list.partByKey[key] and M.UnitEditorAuraRows.StoredItem(list.scope, i)
        if item and item.auraType == "DEBUFF" then mask = mask + 2 ^ (i - 1) end
    end
    if mask == list.auraMask then return end
    list.auraMask = mask
    ClearCustomTabs(buffs)
    ClearCustomTabs(debuffs)
    for i, key in ipairs(customKeys) do
        local part = list.partByKey[key]
        if part then
            local home = mask % (2 ^ i) >= 2 ^ (i - 1) and debuffs or buffs
            local tab = home.customTabs[i]
            if not tab then
                tab = { label = "Custom " .. i, parts = { part }, custom = true }
                tab.owner = NewOwner(home, tab)
                AddSections(tab.owner, home.customSpec.customSections, home.customSpec)
                home.customTabs[i] = tab
            end
            home.parts[#home.parts + 1], home.tabs[#home.tabs + 1] = part, tab
            home.partSet[part], home.tabOf[key], list.primary[part] = true, tab, home
        end
    end
end
-- Whether a home has a setting for this frame: its parts can keep all of theirs in other homes here (the Dispel home's border rows
-- are Borders and highlights', which has none on Target of Target).
local function Holds(home, list)
    if home.focusPart or home.switchPart or home.tabs or home.statusParts[1] then return true end
    for _, part in ipairs(home.parts) do
        for path in pairs(list.data.rules[part.key]) do
            if path:match("^([^/]+)/") == home.key and Offered(part, list, path) then return true end
        end
    end
    return false
end

--[[ adapter.Homes(scope) for a unit frame (All frames: its steps, FrameDefaultsStepsData): the homes of that frame in list order, a frame's missing homes
left out (Target of target has no Castbar). Built once per parts list of the scope. Shape:
  homes[i] = { key = "Health bar", label = "Health bar", sub = "Absorbs, heal prediction, opacity" | nil,
      switchPart = part | nil (the part whose switch the list row shows), count = "status" | "textures" | nil (what the row shows
      in place of a switch), style = "icons" | nil, parts = { part, ... } (every part with a setting here, in the parts order),
      sections = { section, ... } (not in a tab), tabs = { { label = "Buffs", parts = { part, ... }, owner = { sections = {...} } } }
      | nil, tabOf = { [part key] = tab } }
  section = { id = "Buffs/Defensive/Cooldown" (home/tab/name), name, label, home, tab | nil, open = true | nil,
      caption = "On the icon" | nil, style = "color" | "pick" | "chips" | "icons" | nil, switch = control end or saved field | nil,
      status = true | nil (one status icon) }
  homes.byKey[key] = home; homes.primary[part] = the home that shows most of a part (nil for a part with nothing to set here:
  Aura lists, whose tool the list cards open); homes.switchOf[part] = the home whose row switch is that part's; homes.partByKey;
  homes.scope.
  Homes.SectionOf(homes, part, setting) -> the section a setting is shown in (nil: no rule, it is shown under "More settings");
  Homes.Settings(ui, home) -> { { setting, part, section, twin = true | nil }, ... } every setting of the home with its section. ]]
local built = setmetatable({}, { __mode = "k" })
-- Homes.For(scope[, owner, data]): another editor passes its own adapter and data (Group Frames); the unit frames use theirs.
function Homes.For(scope, owner, data)
    if scope == "all frames" and not data then return nil end
    owner, data = owner or adapter, data or Data
    local parts = owner.Parts(scope)
    local list = built[parts]
    if list then RouteCustomTabs(list) return list end
    list = { scope = scope, adapter = owner, data = data, byKey = {}, primary = {}, switchOf = {}, partByKey = {} }
    list.unitPrefix, list.tokens, list.weights = "uf_" .. scope .. ".", {}, {}
    for _, part in ipairs(parts) do
        list.partByKey[part.key], list.weights[part] = part, Rules(data, part.key)
    end
    for _, spec in ipairs(data.homes) do
        local home = BuildHome(list, spec, parts)
        if home then FirstSections(home, list) end
        if home and Holds(home, list) then
            list[#list + 1], list.byKey[home.key] = home, home
            if home.switchPart then list.switchOf[home.switchPart] = home end
        end
    end
    -- A part's primary home: the one with most of its rules. A part no rule names gets a home of its own at the end; a part
    -- with nothing to set here (Aura lists: its tool opens from the list cards) gets none.
    for _, part in ipairs(parts) do
        local best, most = nil, 0
        local weights = list.weights[part]
        for _, home in ipairs(list) do
            local count = weights[home.key] or 0
            if count > most then best, most = home, count end
        end
        if not best and Offered(part, list) then
            best = list.byKey["More settings"]
            if not best then
                best = { key = "More settings", label = "More settings", parts = {}, partSet = {}, tabOf = {}, statusParts = {},
                    firstSection = {}, sections = {}, byName = {} }
                best.home = best
                list[#list + 1], list.byKey[best.key] = best, best
            end
            best.parts[#best.parts + 1], best.partSet[part] = part, true
        end
        list.primary[part] = best
    end
    RouteCustomTabs(list)
    built[parts] = list
    return list
end
adapter.Homes = Homes.For

-- Editors with one part per home can name their sections directly, without a second set of catalog rules.
function Homes.FromParts(scope, parts)
    local list = { scope = scope, byKey = {}, primary = {}, switchOf = {}, partByKey = {}, direct = true }
    for i, part in ipairs(parts) do
        local key = part.key
        local home = { key = key, label = part.label, sub = part.sub, parts = { part }, partSet = { [part] = true },
            tabOf = {}, firstSection = {}, statusParts = {}, sections = {}, byName = {}, count = part.count }
        home.home = home
        if part.presence then home.switchPart, list.switchOf[part] = part, home end
        AddSections(home, part.sections, part)
        list[i], list.byKey[key], list.primary[part], list.partByKey[key] = home, home, home, part
    end
    return list
end

function Homes.SectionOf(list, part, setting)
    if list.direct then return list.primary[part].byName[setting.section] end
    local path = PathOf(part, setting, list)
    if not path then return end
    local key, name = path:match("^(.-)/(.*)$")
    -- Both custom aura types share the catalog's Buffs section rules.
    local home = key == "Buffs" and list.auraMask and list.primary[part] or list.byKey[key]
    if not home then return end
    local owner = home.tabOf[part.key]
    return (owner and owner.owner or home).byName[name] or home.byName[name]
end
-- Every setting of the home, in the parts' order, with the section it is shown in. A twin (a second row of one saved value) goes
-- with the row it repeats and shows only when a reveal asks for it. Read again when a part gained settings.
-- Only numeric ranks are needed during insertion, and each part starts a new sorted run.
local ranks = {}
local function Assign(list, home, part, out)
    local of = M.UnitEditorSections.BlockOf(part)
    local start, bySaved, sections = #out, nil, out.section
    for _, s in ipairs(part.settings) do
        local twin = s.editorTwin and true or nil
        local section = Homes.SectionOf(list, part, s)
        if not section and twin then
            -- Only an unnamed twin needs the first matching setting.
            if not bySaved then
                bySaved = {}
                for _, other in ipairs(part.settings) do
                    if other == s then break end
                    if not other.editorTwin and other.savedKey and not bySaved[other.savedKey] then
                        bySaved[other.savedKey] = Homes.SectionOf(list, part, other)
                    end
                end
            end
            section = bySaved[s.savedKey]
        end
        if bySaved and not twin and s.savedKey and section then bySaved[s.savedKey] = bySaved[s.savedKey] or section end
        if not section and list.primary[part] == home then
            local tab = home.tabOf[part.key]
            section = More(tab and tab.owner or home)
        end
        if section and section.home == home then
            -- Stable insertion within this part only. Most settings are already in order.
            local block = of and of[s]
            local rank = not of and (s.basicRank or 1000) or block and 1 + block.pos or s.basicRank ~= nil and 0 or 100000
            local n = #out
            while n > start and ranks[n] > rank do
                out[n + 1], ranks[n + 1], sections[n + 1] = out[n], ranks[n], sections[n]
                n = n - 1
            end
            out[n + 1], ranks[n + 1], sections[n + 1] = s, rank, section
            out.part[s] = part
        end
    end
end
local function Assigned(ui, home, tab)
    local list, size, owner = ui.homes, 0, tab or home
    local parts = home.parts
    if tab then
        if not tab.viewParts then
            tab.viewParts = {}
            for _, part in ipairs(parts) do
                local of = home.tabOf[part.key]
                if not of or of == tab then tab.viewParts[#tab.viewParts + 1] = part end
            end
        end
        parts = tab.viewParts
    end
    for _, part in ipairs(parts) do size = size + #part.settings end
    if owner.assigned and owner.assignedSize == size then return owner.assigned end
    local out = { part = {}, section = {} }
    for _, part in ipairs(parts) do Assign(list, home, part, out) end
    owner.assigned, owner.assignedSize = out, size
    return out
end
-- Only callers enumerating the full home need a record for each setting. The view uses the settings directly.
function Homes.Settings(ui, home)
    local rows = Assigned(ui, home)
    if rows.records then return rows.records end
    local records = {}
    for i, s in ipairs(rows) do
        records[i] = { setting = s, part = rows.part[s], section = rows.section[i], twin = s.editorTwin and true or nil }
    end
    rows.records = records
    return records
end

-- The saved settings' write stamp (ApplyService.NoteWrite, as the preview scene reads it), one number with the profile table it was
-- read from: the same stamp means no saved setting changed, so an editor refresh (a reopen) keeps what it read for them. Nil while
-- a write may still be unannounced (History.IsHistoryWriteOpen) or without the apply service.
local stampDB, stampGeneration = nil, 0
function Homes.WriteStamp()
    local apply, history = MSUF.ApplyService, MSUF.History
    if not (apply and history) or history.IsHistoryWriteOpen() then return nil end
    local db = M.EnsureDB()
    if db ~= stampDB then stampDB, stampGeneration = db, stampGeneration + 1 end
    return apply.writeSerial + stampGeneration * 2 ^ 40
end
local function SameWrite(ui, written)
    return ui.homeWrite ~= nil and written == ui.homeWrite
end
Homes.SameWrite = SameWrite
------------------------------------------------------------------ where a pick lands
-- The menu state's tables, read again only when the menu state itself was loaded anew (a character or profile change): the
-- state check walks every field, and a pick asks for these tables many times.
local stateOf, stateTables = nil, {}
local function StateTable(field)
    if stateOf == nil or stateOf ~= M._persistentMenuState then
        stateTables = {}
        M.EnsurePersistentMenuState()
        stateOf = M._persistentMenuState
    end
    local saved = stateTables[field]
    if not saved then
        saved = M.GetPersistentMenuStateTable(field)
        stateTables[field] = saved
    end
    return saved
end
Homes.StateTable = StateTable
local function OpenState(ui, home)
    local saved = StateTable("editorSections")
    local page = ui.ctx.key
    if page == "uf_editor" or page == "gf_editor" then
        local prior = saved[page .. "/home:" .. home.key]
        page = page .. "/" .. ui.scope
        local key = page .. "/home:" .. home.key
        if prior and not saved[key] then
            saved[key] = {}
            for id, value in pairs(prior) do saved[key][id] = value end
        end
    end
    local key = page .. "/home:" .. home.key
    if not saved[key] then
        saved[key] = {}
        if home.tabs then
            for _, section in ipairs(home.tabs[1].owner.sections) do
                if section.style == "chips" then saved[key][section.id] = true end
            end
        end
    end
    return saved[key]
end
Homes.OpenState = OpenState
-- The open home of each frame and the open tab of each home are the menu state's (editorHomes): both window layouts of the page
-- share them, and they last past a reload, as the open sections do.
local function Remembered(ui, home)
    return StateTable("editorHomes"), ui.ctx.key .. "/" .. ui.scope .. (home and "/" .. home.key or "")
end
function Homes.Tab(ui, home)
    if not home.tabs then return end
    local saved, key = Remembered(ui, home)
    local wanted = saved[key]
    for _, tab in ipairs(home.tabs) do
        if tab.label == wanted then return tab end
    end
    return home.tabs[1]
end
local function SetTab(ui, home, tab)
    local saved, key = Remembered(ui, home)
    saved[key] = tab.label
end
-- The part a frame's editor opens on when nothing asked for one: its remembered home's (the open tab's first part).
function Homes.RememberedPart(ui)
    local saved, key = Remembered(ui)
    local home = ui.homes.byKey[saved[key] or ""]
    if not home and saved[key] == "My dots" and ui.partByKey["Dots on target"] then return "Dots on target" end
    if not home and saved[key] == "Defensive Buffs" and ui.partByKey["Defensive Buffs"] then return "Defensive Buffs" end
    -- Older Player menus remembered the GCD timer as their only "More settings" part.
    if not home and ui.scope == "player" and saved[key] == "More settings" and ui.partByKey["GCD bar"] then
        return "GCD bar"
    end
    if not home then return end
    local tab = Homes.Tab(ui, home)
    return (tab and tab.parts[1] or home.switchPart or home.statusParts[1] or home.focusPart or home.parts[1]).key
end
-- The home a part or setting is shown in (Host's SelectPart): the setting's section, else a home asked for by name (a list row),
-- else the open home when it holds the part, the home whose switch is that part's, the part's primary home. Its tab follows the
-- part; a setting opens its section. A part picked from outside its open home, on the preview or by a route (`asked`: SelectPart's
-- show was given) opens the first section it has and shows it; the list row of the open home leaves the column where it is.
-- Returns true when the inspector should start at the top.
function Homes.Place(ui, part, setting, asked)
    local list = ui.homes
    local saved, key = Remembered(ui)
    local current, home = list.byKey[saved[key] or ""], nil
    local wanted = ui.homeWanted and list.byKey[ui.homeWanted]
    ui.homeWanted = nil
    local section = setting and Homes.SectionOf(list, part, setting)
    if setting and not section then
        for _, item in ipairs(list.primary[part] and Homes.Settings(ui, list.primary[part]) or {}) do
            if item.setting == setting then section = item.section break end
        end
    end
    if section then home = section.home
    elseif wanted and wanted.partSet[part] then home = wanted
    elseif current and current.partSet[part] then home = current
    else home = list.switchOf[part] or list.primary[part] or current or list[1] end
    local tab = home.tabOf[part.key]
    if tab then
        -- Another tab is another view: it lands like a pick from outside.
        asked = asked or Homes.Tab(ui, home) ~= tab
        SetTab(ui, home, tab)
    end
    local open = OpenState(ui, home)
    -- A section it opens lists the rows anew, also for the part and setting already in focus (a second pick after a close).
    if section and not section.open and not open[section.id] then open[section.id], ui.homeOpened = true, true end
    -- A lane opens at its own switch above the sections, even when the first section is hidden while off.
    local lane = home.auraTabs and tab and tab.parts[1] == part
    local first = not lane and not section and part ~= home.switchPart and (home ~= current or asked) and StartSection(list, home, part)
    if first then
        -- A focus change inside the open home lists no rows anew (EditorShellPanels' RefreshHome): a section it opens asks for that.
        if not first.open and not open[first.id] then open[first.id], ui.homeOpened = true, true end
        -- A list pick starts at the cross-link. Explicit preview picks still reveal their own section.
        local fromList = wanted == home and (home.key == "Dispel" or home.key == "Borders and highlights")
        if not fromList and not ui.revealSetting then ui.revealSetting, ui.revealSoft = first.id, first.id end
    end
    local parent = (section or first) and (section or first).parent
    if parent and not open[parent.id] then open[parent.id], ui.homeOpened = true, true end
    -- The step shown before the first pick is the inspector's (RefreshHome), not yet the saved one.
    local left = current or list.byKey[ui.homeKey or ""]
    if left and left ~= home and left.step then M.FrameDefaultsSteps.Leave(ui, left) end
    saved[key], ui.homeKey = home.key, home.key
    -- A folded home that is picked shows its row: the fold opens.
    Homes.RevealFolded(ui, home.key)
    -- Keep the warning above the player castbar provider in view. A short inspector can still scroll to the selector.
    if setting and setting.savedKey == "general.castbarPlayerBackend" and ui.revealSetting == setting.key then
        ui.revealSoft = setting.key
        return true
    end
    return home ~= current or (lane and asked and not setting) or false
end
function Homes.RefreshAuraTabs(ui, reopening)
    local list = ui.homes
    if not (list and list.auraMask) then return end
    local before = list.auraMask
    RouteCustomTabs(list)
    -- Homes.For can already have updated the shared list for another caller. Compare this editor's last scope as well.
    if before == list.auraMask and ui.auraMask == list.auraMask
        and not (reopening and ui.shownPart and not SameWrite(ui, Homes.WriteStamp())) then return end
    M.UnitEditorAuraRows.Invalidate()
    if reopening then
        ui.controlRevision = (ui.controlRevision or 0) + 1
        ui.refreshEditorControls = true
    end
    ui.auraMask, ui.matchesDirty = list.auraMask, true
    local part = list.partByKey[ui.inspectedKey]
    local home = list.primary[part]
    local tab = home and home.customTabs and home.tabOf[part.key]
    if tab and tab.custom and (home.key ~= ui.homeKey or Homes.Tab(ui, home) ~= tab) then
        Homes.Place(ui, part, ui.inspectedSetting)
    end
end
function Homes.RevealFolded(ui, key)
    if FOLDED[key or ui.homeKey] and not ui.morePartsOpen then
        Panels.List.CancelFold(ui)
        ui.morePartsOpen, ui.matchesDirty = true, true
    end
end
-- A list row asks for its home: the part in focus becomes the first part of its open tab, else the home's switch part, else the
-- part its first section belongs to. A search row asks for the part its words matched (matched), on that part's tab.
function Homes.Open(ui, key, matched)
    local home = ui.homes and ui.homes.byKey[key]
    if not home then return false end
    local tab = Homes.Tab(ui, home)
    local part = matched and home.partSet[matched] and matched
        or tab and tab.parts[1] or home.switchPart or home.statusParts[1] or home.focusPart or home.parts[1]
    ui.homeWanted = key
    return ui:SelectPart(part.key)
end
-- Where one frame keeps what a step of All frames sets for every frame; a step not named here has a home of its own name. Font is
-- one section of the whole frame's home, which units and groups name differently: its part opens that section in both.
local FRAME_HOME = { ["Bar color"] = "Health bar", Texture = "Health bar", ["Border and shape"] = "Borders and highlights",
    Texts = "Health text", ["Aura icons"] = "Buffs", ["Absorbs and effects"] = "Health bar" }
local FRAME_PART = { Font = "Text settings" }
local function OpenOnFrame(scope, step)
    local ui = (M.CopyPlan.IsGroup(scope) and M.GroupEditor or M.EditorPilot).Open(scope)
    if not ui then return false end
    if FRAME_PART[step] then return ui:SelectPart(FRAME_PART[step], true) end
    return Homes.Open(ui, FRAME_HOME[step] or step)
end
--- The frames that have the step's section, as dropdown entries; a frame without it (a group's castbar) is left out.
function Homes.FrameChoices(step)
    local key, part, choices = FRAME_HOME[step] or step, FRAME_PART[step], {}
    for _, scope in ipairs(M.CopyPlan.Frames()) do
        local kind = M.CopyPlan.IsGroup(scope) and "groups" or "units"
        if not M.LooksPage.Off(kind) then
            local homes = M.EditorShell.Module(M.LooksPage.KINDS[kind].editor).adapter.Homes(scope)
            local section = homes and (part and homes.partByKey[part] or not part and homes.byKey[key])
            if section then choices[#choices + 1] = { value = scope, text = M.CopyPlan.Label(scope), translate = false } end
        end
    end
    return choices
end
--- Under a home's title: which frames its settings reach. All frames also offers the same section of one frame; that
--- opens it and changes nothing.
function Homes.PaintScope(ui, part)
    if ui.homes.direct then return end
    local panel, line = ui.inspector, ui.scopeLine
    if not line then
        line = T.Font(panel, "GameFontHighlightSmall", "", T.colors.muted, "control")
        line:SetPoint("TOPLEFT", panel, "TOPLEFT", Space.sm, -(Space.sm + 26))
        line:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -Space.sm, -(Space.sm + 26))
        line:SetJustifyH("LEFT")
        line:SetWordWrap(false)
        ui.scopeLine = line
        if ui.scope == "all frames" then
            local button = Panels.Button(panel, "Change only one frame…", function(self)
                if M.BlockCombatAction() then return end
                local step = ui.homeKey
                M.Widgets.OpenDropdown(self, Homes.FrameChoices(step), nil, function(scope) M.NavigateMenu(OpenOnFrame, scope, step) end)
            end, 160)
            button:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -Space.xs)
            M.AddTooltip(button, "Change only one frame…", "Opens this section for the frame you pick. Nothing is changed.", { hook = true })
            ui.oneFrame = button
        end
    end
    local all = ui.scope == "all frames"
    local applies = all and (ui.mod.adapter.AppliesTo and ui.mod.adapter.AppliesTo(part, ui.scope, ui.inspectedSetting) or "All supported frames")
    T.SetTranslatedText(line, M.Format("Applies to: %s", all and Tr(applies) or M.CopyPlan.Label(ui.scope)))
end
-- A section, tab or action of another part takes the focus without a new list: the preview, the reset and the layer button follow.
function Homes.Focus(ui, part, opened)
    local section = opened and opened.homeSection
    if section and section.switch == "tempMaxHealthEnabled" then
        local box = ui.groupBox or ui.unitBox
        if box then box:RequestRefresh("MSUF2_TEMP_MAX_HEALTH_PREVIEW") end
    end
    if not part or not opened and ui.inspectedKey == part.key then return end
    -- A section can select another slot of the same text. Ordinary fields must not suppress the list pick's zoom.
    local row = opened and (opened.switch or opened.first)
    local setting = row and (row.textSlot or row.status) and row or nil
    if ui.inspectedKey ~= part.key or ui.inspectedSetting ~= setting then M.CancelEditorReset() end
    ui.inspectedKey, ui.inspectedSetting, ui.revealSetting = part.key, setting, nil
    ui.partForScope[ui.scope] = part.key
    -- Opacity owns the controls and reset, but the preview belongs to the bar whose opacity is being edited.
    if section and part.key == "Opacity" then
        local key = section.home.key
        local target = key == "Health bar" and "Health" or key == "Power bar" and "Power" or key
        part = ui.partByKey[target] or part
    end
    if ui.mod.adapter.Select then ui.mod.adapter.Select(ui, part, true) end
    if opened then
        if ui._msuf2OnPartSelected then ui._msuf2OnPartSelected(true) end
        M.EditorPreview.PreferPart(ui, part)
        -- The fold refreshes the inspector once. The selected list row is still this home.
    else ui:Paint() end
end
local function OpenTab(button)
    local ui, home, tab = button.ui, button.home, button.tab
    if M.IsConfigCombatLocked() then return end
    SetTab(ui, home, tab)
    T.ScrollToTop(ui.inspectorPanel)
    local part = tab.parts[1]
    if ui.inspectedKey ~= part.key then ui:SelectPart(part.key, true, nil, nil, true) else ui:Paint() end
    -- A tab is a deliberate choice, as a list row is: the next drag on the preview moves this part (OpenHit).
    if ui.inspectedKey == part.key then M.EditorPreview.PreferPart(ui, part) end
end

local function SelectTab(button)
    return M.NavigateMenu(OpenTab, button)
end

------------------------------------------------------------------ the parts list
-- A home row is a name and a switch (or a count); its words are its tooltip. The homes FOLDED names sit in one closed fold at
-- the end of the list, "More parts", whose row carries a grey line of what it holds.
local HOME_ROW, FOLD_LABEL = 43, "More parts"
local MORE_KEY = "~" .. FOLD_LABEL
local function FoldText(fold)
    local words = {}
    for _, home in ipairs(fold.members) do words[#words + 1] = Tr(home.label) end
    return table.concat(words, ", ")
end
function Homes.RowHeight(ui, hit)
    return hit.home.fold and HOME_ROW + 24 or HOME_ROW
end
-- Presentation order only. The order of the actual homes breaks ties for settings shared by several homes.
local listSections = {
    { "Group layout", "Whole group", "Sorting", "Member targets" },
    { "Frame", "Whole frame", "Borders and highlights", "Portrait" },
    { "Bars", "Health bar", "Power bar", "Class resource", "Castbar" },
    { "Text", "Name", "Health text", "Power text" },
    { "Auras and indicators", "Buffs", "Debuffs", "Dispel", "Status icons" },
}
local function OrderFrameRows(entries, byKey, homes)
    for _, section in ipairs(listSections) do
        local caption = section[1]
        for i = 2, #section do
            local entry = byKey[section[i]]
            if entry then
                entry.caption, entry.compact = caption, true
                entries[#entries + 1] = entry
                byKey[section[i]], caption = nil, nil
            end
        end
    end
    -- Keep any new, unclassified homes reachable in their original order.
    for _, home in ipairs(homes) do
        if byKey[home.key] then entries[#entries + 1] = byKey[home.key] end
    end
end
-- A caption belongs to its first visible row. It is never a selectable entry or a fold.
-- Search hits keep their own ordering (GroupHits), All frames keeps its steps.
function Homes.ListEntries(ui)
    -- Keep closing rows listed until the last frame, just like a parts group.
    local homes = ui.homes
    local open = ui.morePartsOpen == true or ui.listFold and ui.listFold.heading == MORE_KEY or false
    if ui.homeEntriesOf == homes and ui.homeEntriesOpen == open then return ui.homeEntries end
    -- Switching tabs reuses the same home objects. Keep the closed list for each visited frame in this editor.
    local saved = not open and ui.frameLists and ui.frameLists[ui.scope]
    if saved and saved.homes == homes then
        ui.homeEntriesOf, ui.homeEntriesOpen, ui.homeEntries = homes, false, saved
        return saved
    end
    local entries, folded = {}, {}
    local byKey = homes.data and (homes.data == Data or homes.data == M.GroupEditorHomesData) and {}
    for _, home in ipairs(homes) do
        -- A step stands for the part it opens on (Texture: Health bar first, not the Castbar part of its last section).
        local part = home.switchPart or home.statusParts[1] or (home.step or home.auraTabs) and home.focusPart or home.parts[1]
        local entry = { part = part, home = home, noSwitch = not home.switchPart }
        if FOLDED[home.key] then folded[#folded + 1] = entry
        elseif byKey then byKey[home.key] = entry
        else entries[#entries + 1] = entry end
    end
    if byKey then OrderFrameRows(entries, byKey, homes) end
    if folded[1] then
        local fold = { key = MORE_KEY, label = FOLD_LABEL, fold = true, members = {} }
        for i, entry in ipairs(folded) do fold.members[i] = entry.home end
        entries[#entries + 1] = { part = folded[1].part, home = fold, foldKey = MORE_KEY, noSwitch = true }
        if open then for _, entry in ipairs(folded) do entries[#entries + 1] = entry end end
    end
    ui.homeEntriesOf, ui.homeEntriesOpen, ui.homeEntries = homes, open, entries
    if byKey and not open then
        ui.frameLists = ui.frameLists or {}
        entries.homes, ui.frameLists[ui.scope] = homes, entries
    end
    return entries
end
local LITERAL, SYNONYM_CAP = 4500, 3
function Homes.GroupHits(ui, hits, query)
    local list, groups, byHome = ui.homes, {}, {}
    for _, hit in ipairs(hits) do
        local section = hit.setting and Homes.SectionOf(list, hit.part, hit.setting)
        local home = section and section.home or not hit.setting and list.switchOf[hit.part] or list.primary[hit.part]
        local group = home and byHome[home]
        if not home then
            -- A part no home shows (Aura lists): its hit opens the part as the parts list did.
            groups[#groups + 1] = { hits = {}, row = hit }
        else
            if not group then
                group = { home = home, synonyms = 0, hits = {} }
                byHome[home] = group
                -- Dispel also matches the general border part. Keep the dedicated home first.
                if home.key == "Dispel" and (query == "dispel" or query == "cleanse") then table.insert(groups, 1, group)
                else groups[#groups + 1] = group end
            end
            if not hit.setting then
                -- The home's row, as the list shows it: its label and its switch are the home's; it opens on the part the words matched.
                group.row = group.row or { part = home.switchPart or home.statusParts[1] or home.auraTabs and home.focusPart or home.parts[1], home = home,
                    noSwitch = not home.switchPart, score = hit.score, matched = hit.part }
            elseif hit.score >= LITERAL or group.synonyms < SYNONYM_CAP then
                if hit.score < LITERAL then group.synonyms = group.synonyms + 1 end
                group.hits[#group.hits + 1] = hit
            end
        end
    end
    local entries, count = {}, 0
    for _, group in ipairs(groups) do
        local found = group.hits
        if found[1] then entries[#entries + 1] = { heading = group.home.label, homeKey = group.home.key } end
        -- A question can identify the exact switch inside a home. Enter
        -- should reveal that setting before offering the general home.
        if group.row then table.insert(found, found[1] and found[1].score > 10000 and 2 or 1, group.row) end
        for _, hit in ipairs(found) do
            entries[#entries + 1] = hit
            count = count + 1
            hits[count], hit.row = hit, #entries
        end
    end
    for i = #hits, count + 1, -1 do hits[i] = nil end
    return hits, entries
end
local function RowTip(row) return row.hit and row.hit.home and Tr(row.hit.home.label) end
-- Read only the display switch. A filter, a cooldown or the shared group aura sensor is not another display.
function Homes.AuraState(ui, tab)
    local part = tab.parts[1]
    if part and part.presence then return ui.mod.adapter.Presence(part, ui.scope) end
end
local function AuraCount(ui, home)
    local on, total = 0, 0
    for _, tab in ipairs(home.tabs) do
        local enabled = Homes.AuraState(ui, tab)
        if enabled ~= nil then
            total = total + 1
            if enabled then on = on + 1 end
        end
    end
    if on == 0 then return Tr("Off"), false end
    if on == total then return Tr("On"), true end
    return M.Format("%d/%d", on, total), true
end
local function RowTipBody(row)
    local home = row.hit and row.hit.home
    local text = home and home.sub and Tr(home.sub)
    if text and row.statusCount then text = text .. " · " .. row.statusCount end
    local ui = row.ui
    if home and home.auraTabs then
        local lines = {}
        for _, tab in ipairs(home.tabs) do
            local enabled = Homes.AuraState(ui, tab)
            if enabled ~= nil then lines[#lines + 1] = Tr(tab.label) .. "  ·  " .. Tr(enabled and "On" or "Off") end
        end
        text = table.concat(lines, "\n")
    end
    local dots = home and row.ownDotOwn and ui.ownDots
    local setting = dots and dots == row.ownDotOf and dots.scope == ui.scope and dots.homes[home]
    if setting then
        local comparison = M.FrameDefaultsOwn.Comparison(setting, M.EditorSpecs.ScopeOf(ui, setting))
        if comparison then return text and text .. "\n\n" .. comparison or comparison end
    end
    return text
end
-- Resolve the real border and priority rows once per scope. The Dispel counter and both links use the same targets.
local function BorderTarget(ui, home)
    if not home then return end
    if home.borderTarget ~= nil then return home.borderTarget or nil end
    local priority = home.key == "Borders and highlights"
    local control = priority and "menu2.opt.bars.global.highlight.priority.enabled"
        or "menu2.opt.bars.global.highlight.border.mode.dispel.outline.mode"
    for _, part in ipairs(home.parts) do
        for _, setting in ipairs(part.pending or part.settings) do
            if setting.control == control and not setting.editorTwin and ui.mod.adapter.IsAvailable(setting, ui.scope) then
                local section = Homes.SectionOf(ui.homes, part, setting)
                if section and section.home == home then
                    home.borderTarget = { jumpKey = priority and "jump:priority" or "jump:dispel",
                        part = part, setting = setting, labelKey = section.label }
                    return home.borderTarget
                end
            end
        end
    end
    home.borderTarget = false
end
-- What a home without a switch has on (Status icons): "3 on", or "none".
local function CountText(ui, home)
    if home.auraTabs then return AuraCount(ui, home) end
    if type(home.count) == "function" then return home.count(ui.scope) end
    local on, adapter = 0, ui.mod.adapter
    if home.count == "status" then
        local seen = {}
        for _, part in ipairs(home.statusParts) do
            local key = part.presence and part.presence.savedKey or part.status or part
            if not seen[key] and adapter.Presence(part, ui.scope) then on = on + 1 end
            seen[key] = true
        end
    else
        for _, part in ipairs(home.parts) do
            for _, switch in ipairs(part.switches or {}) do
                if adapter.IsAvailable(switch, ui.scope) and adapter.Presence(part, ui.scope, switch) then on = on + 1 end
            end
            if part.presence and not part.switches and adapter.Presence(part, ui.scope) then on = on + 1 end
        end
    end
    -- The border is an Off/On dropdown, not one of the presence switches above.
    if home.count == "dispel" then
        local target = BorderTarget(ui, home)
        local setting = target and target.setting
        local row = setting and M.EditorSpecs.RowAccess(setting, M.EditorSpecs.ScopeOf(ui, setting))
        if row and tonumber(row.get()) == 1 then on = on + 1 end
    end
    return on > 0 and M.Format("%d on", on) or Tr("none"), on > 0
end
-- A home row: its name and switch, the count of what is on for a home without one (Status icons), the caret and grey line of the
-- fold row.
local function PaintHomeRow(ui, row, hit, home, label)
    row.homeShown, row.countHome, row.statusCount = home, nil, nil
    local switch = home and home.switchPart and home.switchPart.presence
    if switch and switch.switchTip and row.presence and not row.hasSwitchTip then
        row.hasSwitchTip = true
        M.AddTooltip(row.presence, switch.label, switch.switchTip, { hook = true, enabled = function()
            return row.hit and row.hit.part and row.hit.part.presence == switch
        end })
    end
    -- What the grey line under the row said is its tooltip now.
    if home and not row.hasHomeTip then
        row.hasHomeTip = true
        M.AddTooltip(row, RowTip, RowTipBody, { hook = true, enabled = function()
            local current = row.hit and row.hit.home
            return current and (current.auraTabs or current.sub ~= nil or row.ownDotOwn == true)
        end })
        row:HookScript("OnHide", M.HideOwnedTooltip)
    end
    local fold = home and home.fold
    if fold and not row.foldArrow then
        row.foldArrow = row:CreateTexture(nil, "OVERLAY")
        row.foldArrow:SetSize(10, 10)
        row.foldArrow:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -16)
        row.foldArrow:SetTexture(T.media.collapseArrow)
        row.foldNote = T.Font(row, "GameFontDisableSmall", "", T.colors.muted, "control")
        row.foldNote:SetPoint("TOPLEFT", row, "TOPLEFT", 22, -HOME_ROW + 6)
        row.foldNote:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.foldNote:SetJustifyH("LEFT")
        row.foldNote:SetWordWrap(false)
    end
    if row.foldArrow then
        row.foldArrow:SetShown(fold == true)
        row.foldNote:SetShown(fold == true)
        if fold then
            T.ApplyCollapseVisual(row.foldArrow, nil, ui.morePartsOpen == true, not (ui.listFold and ui.listFold.heading == MORE_KEY))
            T.SetTranslatedText(row.foldNote, FoldText(home))
        end
    end
    -- The name stands after the frame's symbol column (PartSymbols.Indent) and moves only when that place changes (row.nameX: none
    -- for the fold's and a step's place, which FrameDefaultsSteps moves on).
    local nameX = not (fold or home and home.step) and 8 + ui.nameIndent or nil
    if not nameX or row.nameX ~= nameX then
        label:ClearAllPoints()
        if fold then label:SetPoint("TOPLEFT", row, "TOPLEFT", 22, -12)
        else label:SetPoint("LEFT", row, "LEFT", nameX or 8, 0) end
        row.nameX = nameX
    end
    local counted = home and home.count and not fold
    if counted and not row.countText then
        row.countText = T.Font(row, "GameFontDisableSmall", "", T.colors.muted, "control")
        row.countText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    end
    if row.countText then row.countText:SetShown(counted and true or false) end
end
function Homes.PaintListRow(ui, row, hit)
    local home, label = hit.home, row._msuf2Label
    if row.homeShown ~= home then PaintHomeRow(ui, row, hit, home, label) end
    if row.stepHome or home and home.step then M.FrameDefaultsSteps.PaintRow(row, home, label, ui) end
    -- The orange dot, read again for another home or other dots (Homes.ListChrome checks them).
    if row.ownDotOf ~= ui.ownDots or row.ownDotHome ~= home then Homes.PaintOwnDot(ui, row, home) end
    if not (home and home.count and not home.fold) then return end
    if home.auraTabs then
        -- Moving a custom container between Buffs and Debuffs can change this on a cached row.
        local single = not home.tabs[2] and row.presence and row.presence:IsShown()
        row.countText:SetShown(not single)
        if single then return end
    end
    -- Counted like the rows read: once per editor refresh (ui.controlRevision), so an unchanged repaint counts nothing.
    ui.homeWrite = Homes.WriteStamp()
    if row.countStamp ~= ui.controlRevision and (home.auraTabs or not SameWrite(ui, row.countWrite))
        or row.countScope ~= ui.scope or row.countHome ~= home then
        row.countStamp, row.countScope, row.countHome, row.countWrite = ui.controlRevision, ui.scope, home, ui.homeWrite
        local text, any = CountText(ui, home)
        if home.count == "status" and ui.mod.id == "unitframes" then row.statusCount, text = text, "›" end
        T.SetTranslatedText(row.countText, text)
        row.countOn, row.countColor = any, nil
    end
    -- A zero count mutes the symbol. The label follows the same lock as other homes.
    row.off = not row.countOn or ui.frameOff and hit.part ~= ui.frameWhole or nil
    local color = home.auraTabs and not row.off and T.colors.accent or T.colors.muted
    if row.countColor ~= color then
        row.countText:SetTextColor(color[1], color[2], color[3], color[4] or 1)
        row.countColor = color
    end
end
-- The list's head names the frame. The All and On filters have nothing to filter here.
function Homes.ListChrome(ui)
    Homes.CheckOwnDots(ui)
    local frame = Tr(ui.mod.spec.scopeLabels[ui.scope] or ui.scope)
    if ui.homesChrome == frame then return end
    ui.homesChrome = frame
    T.SetTranslatedText(ui.partsTitle, frame)
    T.SetTranslatedText(ui.searchHint, Tr("Find in %s"):format(frame))
    ui.allFilter:Hide()
    ui.onFilter:Hide()
    -- All frames has its own hint. Priority has no clickable parts in the preview column.
    local showHint = ui.scope ~= "all frames" and ui.scope ~= "priority"
    if ui.homesHintChip then
        ui.homesHintChip:SetShown(showHint)
    elseif showHint and ui.previewColumn and not ui.homesHint then
        local parent = ui.preview and ui.preview.hintParent
        local hint
        if parent then
            hint = T.Font(parent, "GameFontNormal", Tr("Click a part to change it"), T.colors.text, "editorSection")
            hint:SetPoint("TOPLEFT", parent, "TOPLEFT", Space.md, -Space.md)
        else
            -- The unit preview is built later inside the column and would cover a hint on the column: a chip above it.
            parent = ui.previewColumn
            local chip = CreateFrame("Frame", nil, parent)
            chip:SetFrameLevel(parent:GetFrameLevel() + 40)
            chip:SetPoint("TOPLEFT", parent, "TOPLEFT", Space.md, -34)
            local back = chip:CreateTexture(nil, "BACKGROUND")
            back:SetAllPoints(chip)
            back:SetColorTexture(0, 0, 0, 0.65)
            hint = T.Font(chip, "GameFontNormal", Tr("Click a part to change it"), T.colors.text, "editorSection")
            hint:SetPoint("LEFT", chip, "LEFT", Space.sm, 0)
            chip:SetSize(math.ceil(hint:GetStringWidth() or 0) + 2 * Space.sm, 26)
            ui.homesHintChip = chip
        end
        hint:SetJustifyH("LEFT")
        ui.homesHint = hint
    end
end

------------------------------------------------------------------ the settings column
-- A closed section without a switch shows its first setting's value in grey ("Left to right", "Off", "100%").
local function ChoiceText(values, value)
    for _, item in ipairs(values) do
        local choice, text = item, item
        if type(item) == "table" then
            choice = item.value
            if choice == nil then choice = item.key end
            if choice == nil then choice = item[2] ~= nil and item[2] or item[1] end
            text = item.shown or item.text or item.label or item[2] ~= nil and item[1] or choice
            if type(text) == "function" then text = text() end
        end
        if choice == value then return Tr(tostring(text)) end
    end
end
function Homes.ValueText(ui, setting)
    if setting.valueText then return setting.valueText(ui.scope) end
    local specs = M.EditorSpecs
    if setting.kind == "button" or setting.kind == "tool" then return end
    local scope = specs.ScopeOf(ui, setting)
    local summaries = ui.homeSummaries
    if not summaries then summaries = {} ui.homeSummaries = summaries end
    local access = specs.rowAccess[setting] and specs.rowAccess[setting][scope]
    local decl = summaries[setting]
    if not access and (not decl or decl.summaryScope ~= scope) then
        local resolve = specs.Row(setting, scope)
        if not resolve then return end
        local unit = specs.UnitOf(setting, scope)
        local ctx = { key = setting.page, refreshers = {} }
        decl = specs.Resolve(resolve, { ctx = ctx, unit = unit, width = 280, setting = setting, scope = scope, summary = true })
        if not decl.reader and not decl.painter and not decl.group then
            local spec = decl.spec and decl.spec(ctx) or decl.row
            decl.reader = spec and spec.get
        end
        if decl.reader then
            decl.summaryScope, summaries[setting] = scope, decl
        else access = specs.RowAccess(setting, scope) end
    end
    local value, kind
    if access then value, kind, decl = access.get(), access.kind, access.decl
    elseif decl and decl.reader then value, kind = specs.Run(decl, decl.reader), decl.kind
    else return end
    local args = decl.row and decl.row[4]
    if kind == "toggle" then return Tr(value and "On" or "Off") end
    if kind == "slider" and type(value) == "number" then
        if args and args[3] and args[3] <= 1 and (args[2] or 0) >= 0 then return math.floor(value * 100 + 0.5) .. "%" end
        return tostring(math.floor(value * 100 + 0.5) / 100)
    end
    if kind == "dropdown" or kind == "segment" then
        local values = decl.values or args and args[2]
        if type(values) == "function" then values = specs.Run(decl, values) end
        if type(values) == "table" then return ChoiceText(values, value) end
    end
end
-- A section's switch: the one the data names (switches; an open section too, All frames' Absorbs), else the switch of a part
-- whose own section this is.
local function SwitchOf(section, items, home, parts)
    local token = section.switch
    if token then
        for index, s in ipairs(items) do
            local binary = s.kind == "toggle" or token == "aggroOutlineMode" and s.kind == "dropdown"
            if binary and ((s.control or ""):sub(-#token) == token or (s.savedKey or ""):match("([^.]+)$") == token) then
                return index
            end
        end
    end
    if section.open and section.style ~= "unitfilter" then return end
    for index, s in ipairs(items) do
        local part = parts[s]
        if part and s == part.presence and part ~= home.switchPart and s.kind == "toggle" then return index end
    end
end
local function BlacklistText(ui, section)
    if ui.mod.id == "groupframes" and section.name == "Never show" and section.tab
        and (section.tab.label == "Buffs" or section.tab.label == "Debuffs") then
        local lane = section.tab.label == "Buffs" and "buff" or "debuff"
        local model = M.AurasParts.Model
        local count = model.GroupBlacklistCount(ui.scope, lane)
        if count and count > 0 then return M.Format(count == 1 and "%d spell" or "%d spells", count) end
    end
end
local function SummaryText(ui, entry)
    local text = entry.first and Homes.ValueText(ui, entry.first)
    local section = entry.homeSection
    if text and section.name == "Rows and place" and (entry.first.control or ""):find("%.per%-?row$") then
        text = M.Format("%s per row", text)
    elseif section.name == "Icon look" and (text == "100%" or text == "100" or text == "0%") then
        text = Tr("Normal")
    end
    if text == "Left to Right" then text = "Left to right" end
    if text == "None" and section.name == "Glow effect" then text = Tr("Off") end
    return text
end
local function Aggregate(name)
    return name == "Hide when" or name == "Aggro and highlights" or name == "On and off"
end
-- Mirror the actual row only while folded. Its search target, reset and override links stay on the full row.
local borderModes = { aggroOutlineMode = true, dispelOutlineMode = true, purgeOutlineMode = true, bossTargetOutlineMode = true }
local function SummarySwitch(ui, entry)
    local s = entry.first
    if not s or s.valueText or Aggregate(entry.homeSection.name) then return end
    local numeric = s.kind == "dropdown" and borderModes[(s.savedKey or ""):match("([^.]+)$")]
    if s.kind ~= "toggle" and not numeric then return end
    local scope = M.EditorSpecs.ScopeOf(ui, s)
    local access = M.EditorSpecs.RowAccess(s, scope)
    -- Other widget-specific bindings need their own lifecycle. Status controls only relabel their widget.
    if access and access.kind == s.kind and (not access.decl.beforeBind or s.status or access.decl.foldedPreview) then
        entry.summaryAccess, entry.summaryScope = access, scope
        entry.summaryGate = M.UnitEditorRows.CanWrite(s, scope)
        if not entry.expanded then entry.switch, entry.switchTip = s, s.label end
    end
end
local function SummaryEnabled(ui, entry)
    local access = entry.summaryAccess
    return (not entry.summaryGate or entry.summaryGate()) and M.EditorSpecs.Gate(access.decl, access.unit, ui)
end
function Homes.ToggleSummary(ui, entry)
    if M.activeKey ~= ui.ctx.key or entry.summaryScope ~= M.EditorSpecs.ScopeOf(ui, entry.first)
        or ui.frameOff and entry.focusPart ~= ui.frameWhole and not entry.outside
        or M.UnitEditorRows.PartOff(ui, entry.focusPart) or not SummaryEnabled(ui, entry) then return end
    local access = entry.summaryAccess
    local value = access.get()
    if access.decl.foldedPreview then
        access.set(not value)
        access.decl.foldedPreview(ui, access.get())
    elseif access.kind == "dropdown" then access.write(value == 1 and 0 or 1)
    else access.write(not value) end
    local after = ui.mod.adapter.AfterWrite
    if after then after(ui, entry.first) else ui:RefreshSelection() end
    if entry.summaryScope == "all frames" and ui.sharedSample then ui.sharedSample:RequestRefresh() end
end
local function Decorate(frame, entry, ui, restoring)
    local switch, check = entry.switch, frame.presence
    local count
    if not switch or entry.summaryAccess then count = BlacklistText(ui, entry.homeSection) end
    if count then switch = nil end
    -- A pooled heading can now show another switch or a value. Retire only its own old search targets.
    local old, widgets = frame.switchShown, ui.unitEditorWidgets
    if old and old ~= switch and widgets then
        if widgets[old.key] == check then widgets[old.key] = nil end
        if widgets[old.control] == check then widgets[old.control] = nil end
    end
    frame.switchShown = switch
    if switch then
        frame._msuf2Label = frame.title
        frame.hit = frame.hit or {}
        -- The part's own switch toggles like its list switch (the preview shows the part again); another one is a sub-switch.
        frame.hit.part, frame.hit.switch = entry.focusPart, switch ~= entry.focusPart.presence and switch or nil
        check = check or Panels.ListSwitch(frame)
        if check.boundTo ~= switch or check.boundScope ~= ui.scope then
            check.boundTo, check.boundScope = switch, ui.scope
            -- Each cached entry always uses the same slot. Restore its binding without rebuilding the command on every pick.
            check._msuf2CommandAction, check._msuf2ControlSchema = entry.switchAction, entry.switchSchema
            if not entry.switchAction and not entry.summaryAccess then
                local scope = ui.scope
                M.EditorSpecs.BindPresence(switch, M.EditorSpecs.ScopeOf(ui, switch), check, function()
                    return M.activeKey == ui.ctx.key and ui.scope == scope and check:IsVisible() and frame.switchShown == switch
                end)
            end
        end
        entry.switchAction, entry.switchSchema = check._msuf2CommandAction, check._msuf2ControlSchema
        check._msuf2HeadingTip = entry.switchTip
        local map = widgets or {}
        ui.unitEditorWidgets = map
        if not entry.summaryAccess then map[switch.key], map[switch.control] = check, check end
        -- A turned-off frame locks this switch as it locks the list's; the cover leads to the frame's switch.
        local locked = ui.frameOff and entry.focusPart ~= ui.frameWhole and not entry.outside or false
        -- A sub-switch waits for its part's own switch, as that part's rows do.
        local waits = switch ~= entry.focusPart.presence and entry.focusPart.presence and M.UnitEditorRows.PartOff(ui, entry.focusPart) or false
        -- Read like the rows: once per editor refresh (ui.controlRevision), so an unchanged repaint reads nothing.
        if frame.switchStamp ~= ui.controlRevision or frame.switchOf ~= switch or frame.switchScope ~= ui.scope
            or locked ~= (frame.coverOn or false) then
            frame.switchStamp, frame.switchOf, frame.switchScope = ui.controlRevision, switch, ui.scope
            local on, enabled
            if entry.summaryAccess then
                local value = entry.summaryAccess.get()
                on = value == true or value == 1
                enabled = not locked and not waits and SummaryEnabled(ui, entry) and true or false
            else
                on = ui.mod.adapter.Presence(entry.focusPart, ui.scope, switch) == true
                enabled = not locked and not waits and ui.mod.adapter.CanToggle(entry.focusPart, ui.scope, switch) and true or false
            end
            if (check._msuf2AppliedEnabled ~= false) ~= enabled then M.Widgets.SetControlEnabled(check, enabled) end
            if locked ~= (frame.coverOn or false) then M.UnitEditorRows.FrameCover(frame, check, ui, locked) end
            check:SetChecked(on)
            Panels.PaintListSwitch(check, on, enabled)
        end
        check:Show()
    elseif check then
        frame.switchStamp = nil
        check:Hide()
        if frame.coverOn then M.UnitEditorRows.FrameCover(frame, check, ui, false) end
    end
    -- A single condition cannot summarize a set of independent visibility or highlight switches.
    local showValue = count ~= nil or not Aggregate(entry.homeSection.name) and not switch and not entry.summaryAccess
    if showValue and not frame.value then
        frame.value = T.Font(frame, "GameFontDisableSmall", "", T.colors.muted, "control")
        frame.value:SetPoint("RIGHT", frame, "RIGHT", -4, 1)
        frame.value:SetJustifyH("RIGHT")
    end
    if frame.value then
        if showValue and frame.valueRevision ~= ui.controlRevision then
            frame.valueRevision = ui.controlRevision
            local text = count or restoring and entry.value or SummaryText(ui, entry)
            frame.value:SetText(text or "")
        end
        frame.value:SetShown(showValue)
    end
    local room = switch and 42 or showValue and math.min(140, math.ceil(frame.value:GetStringWidth() or 0) + 12) or 4
    if frame.titleRoom ~= room then
        frame.titleRoom = room
        if not frame.sharedFold then frame.title:SetPoint("RIGHT", frame, "RIGHT", -room, 1) end
    end
end
Homes.Decorate = Decorate

-- The tab's selection highlights what is being edited. The filled or hollow square says whether that part is on.
local function AuraTabTip(button)
    if button.auraOn ~= nil then return button.auraOn and "On" or "Off" end
end
local function AddAuraMark(button, tab)
    -- Share the tab's existing padding so the five Player tabs still fit in a narrow inspector.
    local label = button._msuf2Label
    label:SetPoint("LEFT", button, "LEFT", 15, 0)
    label:SetPoint("RIGHT", button, "RIGHT", -5, 0)
    local mark = button:CreateTexture(nil, "OVERLAY")
    mark:SetSize(7, 7)
    mark:SetPoint("LEFT", button, "LEFT", 5, 0)
    local hole = button:CreateTexture(nil, "OVERLAY", nil, 1)
    hole:SetSize(5, 5)
    hole:SetPoint("CENTER", mark, "CENTER")
    local color = T.colors.coreShadow
    hole:SetColorTexture(color[1], color[2], color[3], 1)
    button.auraMark, button.auraHole = mark, hole
    M.AddTooltip(button, tab.label, AuraTabTip, { hook = true })
    button:HookScript("OnHide", M.HideOwnedTooltip)
end
-- Moving a custom list between Buffs and Debuffs changes both strips. Keep one button per tab in this inspector.
local function LayoutTabs(frame, ui, home)
    local x, y, width = 0, 0, frame:GetWidth()
    local previous = frame.buttons
    for _, button in ipairs(previous) do button:Hide() end
    for i, tab in ipairs(home.tabs) do
        local button = frame.byTab[tab.label]
        if not button then
            button = Panels.Button(frame, tab.label, SelectTab, 44)
            frame.byTab[tab.label] = button
            if home.auraTabs and tab.parts[1].presence then AddAuraMark(button, tab) end
        end
        button.ui, button.home, button.tab = ui, home, tab
        local w = button:GetWidth()
        if x > 0 and x + w > width then x, y = 0, y + Heights.tab + Space.xs end
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
        button:Show()
        x = x + w + Space.xs
        previous[i] = button
    end
    for i = #previous, #home.tabs + 1, -1 do previous[i] = nil end
    frame:SetHeight(y + Heights.tab + Space.xs)
    frame.auraMask, frame.auraRevision = ui.homes.auraMask, nil
end
-- A lone tab needs no strip. Its switch still heads the settings column.
local function TabStrip(ui, home)
    local key = "tabs:" .. home.key
    local function Build(child, _, width)
        local frame = CreateFrame("Frame", nil, child)
        frame:SetWidth(width)
        frame.buttons, frame.byTab = {}, {}
        LayoutTabs(frame, ui, home)
        return frame
    end
    local function Paint(frame)
        if home.auraTabs and frame.auraMask ~= ui.homes.auraMask then LayoutTabs(frame, ui, home) end
        local refresh = home.auraTabs and (frame.auraRevision == nil or frame.auraRevision ~= ui.controlRevision)
        if refresh then frame.auraRevision = ui.controlRevision end
        local current = Homes.Tab(ui, home)
        for _, button in ipairs(frame.buttons) do
            local active = button.tab == current
            T.SelectTab(button, active)
            if refresh and button.auraMark then
                local on = Homes.AuraState(ui, button.tab)
                local color = on and T.colors.accent or T.colors.muted
                button.auraOn = on
                button.auraMark:SetColorTexture(color[1], color[2], color[3], 1)
                button.auraMark:SetShown(on ~= nil)
                button.auraHole:SetShown(on == false)
            end
        end
    end
    return { custom = { key = key, height = Heights.tab + Space.xs, build = Build, onPaint = Paint } }
end
-- Strip actions operate on their own part. Section colors keep their focus in DotsClick.
local function ActionClick(button)
    -- Section links are native heading buttons. Keep the same input and combat checks as a themed button.
    if button.rule then
        if M.BlockCombatAction() then return end
        T.CommitFocusedInput()
    end
    local action = button.action
    if not action then return end
    Homes.Focus(button.ui, button.part)
    action.click(button)
end
local function ActionText(action) return action.localizedLabel and action.label or Tr(action.label) end
local function LayoutActions(frame, ui, items, width, links)
    local x, y = 0, 0
    frame.buttons = frame.buttons or {}
    for index, item in ipairs(items) do
        local button = frame.buttons[index]
        if not button then
            if links then button, frame.linkHeight = Panels.HomeLink(frame)
            else button = T.Button(frame, "", 68, 24, { history = false, noSearch = true, tab = true }) end
            button:SetScript("OnClick", ActionClick)
            frame.buttons[index] = button
        end
        local action = item.action
        button.ui, button.part, button.action = ui, item.part, action
        Panels.ActionTooltip(button)
        local text = item.text or ActionText(action)
        local font = button._msuf2Label._msuf2AppliedFontKey
        if button.labelOf ~= text or button.labelFont ~= font or button.available ~= width then
            button.labelOf, button.labelFont, button.available = text, font, width
            T.SetTranslatedText(button._msuf2Label, text)
            button.measured = links and width or T.MeasureButtonWidth(button, 44, width)
            button:SetWidth(button.measured)
        end
        local w = button.measured
        if links then x, y = 0, (index - 1) * frame.linkHeight
        elseif x > 0 and x + w > width then x, y = 0, y + Heights.tab + Space.xs end
        if button.atX ~= x or button.atY ~= y then
            button.atX, button.atY = x, y
            button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
        end
        -- The part's whole palette waits for the part's switch, as in the parts list's header; its other actions do not.
        local waits = action.header and item.part.presence and M.UnitEditorRows.PartOff(ui, item.part)
        -- Global actions remain available when this frame is off.
        local locked = ui.partOffNow and not action.outsideFrame or false
        local enabled = not (waits or locked) and action.enabled ~= false and (type(action.enabled) ~= "function" or action.enabled()) and true or false
        if button._msuf2Enabled ~= enabled then button:SetEnabled(enabled) end
        if locked ~= (button.coverOn or false) then M.UnitEditorRows.FrameCover(button, button, ui, locked) end
        local active = action.active and action.active() or false
        if not links then T.SelectTab(button, active) end
        button:Show()
        x = x + w + Space.xs
    end
    for index = #items + 1, #frame.buttons do frame.buttons[index]:Hide() end
    frame:SetHeight(y + (frame.linkHeight or Heights.tab + Space.xs))
end
local labelCount, empty = {}, {}
-- The strip's actions, the parts' notes and their tone, and the palettes the color dots carry (W.IsColorAction: never a text button).
-- Only a view build collects palettes. Strip refreshes can skip the other indicators entirely.
local function CollectActions(ui, parts, homeKey, palettes)
    local items, notes, tone, reserve = {}
    local active = ui.mod.adapter
    for _, part in ipairs(parts) do
        -- A status indicator's strip actions show while it is the one in focus, as its tile's rows do; its colors stay on its dots.
        local other = (part.status or part.presence and part.presence.status or part.key:find("^status:")) and part.key ~= ui.inspectedKey
        local actions = (palettes or not other) and active.Actions and active.Actions(part, ui.scope, ui, homeKey) or nil
        for _, action in ipairs(actions or empty) do
            -- A link to one bar's colors (Opacity's) is offered in that bar's home only, not in every home Opacity is part of.
            local color = M.Widgets.IsColorAction(action)
            local list = color and palettes or not color and not other and items
            if list and (not action.heading or action.heading == homeKey) then
                list[#list + 1] = { part = part, action = action }
            end
        end
        if part.presence and part ~= ui.frameWhole then reserve = true end
        if not other and actions and actions.note then
            notes, tone = (notes and notes .. "\n" or "") .. Tr(actions.note), tone or actions.tone
        -- The part in focus that is off says so once, as the parts list's note does (its rows wait for its switch).
        elseif part.key == ui.inspectedKey and part.presence and part ~= ui.frameWhole and M.UnitEditorRows.PartOff(ui, part) then
            local label = Tr(active.PartLabel(part, ui.scope))
            local note = (homeKey == "Buffs" or homeKey == "Debuffs") and M.Format("%s: %s", label, Tr("Off"))
                or M.Format("%s is off.", label)
            notes = (notes and notes .. "\n" or "") .. note
        end
    end
    -- Several parts can offer an action of one name (each status icon's text color): each of those buttons names its part.
    local count = labelCount
    for _, item in ipairs(items) do count[item.action.label] = (count[item.action.label] or 0) + 1 end
    for _, item in ipairs(items) do
        local action = item.action
        if count[action.label] > 1 then item.text = Tr(ui.mod.adapter.PartLabel(item.part, ui.scope)) .. ": " .. ActionText(action) end
    end
    for label in pairs(count) do count[label] = nil end
    return items, notes, tone, reserve
end
local function ActionStrip(ui, parts, homeKey, items, notes, tone, reserve)
    local stamp, rev, focus = ui.controlRevision, M._msuf2MenuDataRevision, ui.inspectedKey
    local written = ui.homeWrite
    local function Build(child, _, width)
        local frame = CreateFrame("Frame", nil, child)
        frame:SetWidth(width)
        frame.box = CreateFrame("Frame", nil, frame)
        frame.box:SetWidth(width)
        frame.box.buttons = {}
        return frame
    end
    local strip
    local function Paint(frame)
        -- The search routes find an action's button here (EditorPilot.ActionButton).
        ui.homeActionButtons = frame.box.buttons
        -- A write can offer or take away an action (a palette whose colors depend on a style): read them again once per refresh,
        -- as the parts list reads its part's actions.
        -- A focus change inside the home moves the off note with it.
        if rev ~= M._msuf2MenuDataRevision or focus ~= ui.inspectedKey or stamp ~= ui.controlRevision and not SameWrite(ui, written) then
            stamp, rev, written, focus = ui.controlRevision, M._msuf2MenuDataRevision, ui.homeWrite, ui.inspectedKey
            items, notes, tone = CollectActions(ui, parts, homeKey, nil)
        end
        -- The note is the inspector's note, as the parts list's is (a warning keeps its tone, e.g. Target highlight's); Homes.Entries
        -- names it again when the view comes back without a paint of this row.
        if notes and not frame.note then
            frame.note = T.Font(frame, "GameFontHighlightSmall", "", T.colors.muted, "control")
            frame.note:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
            frame.note:SetWidth(frame:GetWidth())
            frame.note:SetJustifyH("LEFT")
            frame.note:SetWordWrap(true)
        end
        strip.note = notes and frame.note or nil
        ui.actionsNote = strip.note
        if frame.note then frame.note:SetShown(notes ~= nil) end
        if frame.painted == items and frame.locked == ui.partOffNow then return end
        frame.painted, frame.locked = items, ui.partOffNow
        if notes then
            local c = tone and T.colors[tone] or T.colors.muted
            frame.note:SetTextColor(c[1], c[2], c[3], c[4] or 1)
            frame.note:SetText(notes)
        end
        local top = notes and math.ceil(frame.note:GetStringHeight() or 0) + Space.xs or 0
        if reserve then top = math.max(top, Heights.tab) end
        if frame.noteHeight ~= top then
            frame.noteHeight = top
            frame.box:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -top)
        end
        -- Both homes offer navigation links. The shared heading avoids building a tab skin for each destination.
        local links = ui.mod.id == "unitframes" and ui.scope ~= "all frames" and (homeKey == "Castbar" or homeKey == "Whole frame")
        LayoutActions(frame.box, ui, items, frame:GetWidth(), links)
        frame:SetHeight(top + (items[1] and frame.box:GetHeight() or 0))
    end
    strip = { key = "actions:" .. parts[1].key, height = Heights.tab + Space.xs, build = Build, onPaint = Paint, actions = true }
    return { custom = strip }
end
-- The color rule (Widgets_ContextColors): a home lists no color as a row, a tile or a text button. A section with colors, and the
-- section a part's palette belongs to, carries one three-dot button at the right of its heading (EditorShellPanels' heading
-- actions); one click opens all of them in one picker. A status indicator's text colors sit on its selected tile's caption.
local NOT_IN_USE = "None of these colors is in use with the current settings."
local function DotsState(d)
    local ui, part = d.ui, d.part
    if part.presence and M.UnitEditorRows.PartOff(ui, part) then
        return false, M.Format("%s is off.", Tr(ui.mod.adapter.PartLabel(part, ui.scope)))
    end
    for _, source in ipairs(d.sources) do
        local enabled = source.enabled
        if source ~= d.own and enabled ~= false and (type(enabled) ~= "function" or enabled()) then return true end
    end
    if d.offered and d.offered[1] then return true end
    if d.colors and #d.colors == 1 and ui.mod.id == "groupframes" then
        local s = d.colors[1]
        local access = M.EditorSpecs.RowAccess(s, M.EditorSpecs.ScopeOf(ui, s))
        if access and not M.EditorSpecs.FrameOn(access.unit) then return false, M.EditorSpecs.FrameReason(access.unit) end
        local decl = access and access.decl
        if decl and type(decl.reason) == "function" then return false, M.EditorSpecs.Run(decl, decl.reason) or NOT_IN_USE end
    end
    return false, NOT_IN_USE
end
-- The colors whose outline gear sits beside the dots: those usable now, else all of them (a waiting color kept its row's gear).
local function GearRows(d)
    if not d.colors or d.offered[1] then return d.offered end
    local rows = d.gearRows
    if rows then return rows end
    rows = {}
    for _, s in ipairs(d.colors) do
        local access = M.EditorSpecs.RowAccess(s, M.EditorSpecs.ScopeOf(d.ui, s))
        if access and access.declaration then rows[#rows + 1], rows[s] = s, access end
    end
    d.gearRows = rows
    return rows
end
-- Read when the heading is painted again (a write, a refresh): the colors usable now, the state and the outline gear beside it.
local function DotsTipBody(button) return button.reason and Tr(button.reason) end
local function SyncDots(button)
    if not button.synced then
        M.Widgets.StyleColorActionButton(button)
        M.AddTooltip(button, "Colors", DotsTipBody, { hook = true })
    end
    local d = button.dots
    local ui, rev = d.ui, M._msuf2MenuDataRevision
    -- A part switch paints the kept heads again: unchanged saved state keeps the state read last time (as the strip does).
    if button.synced == d and button.syncRev == rev and (button.syncStamp == ui.controlRevision or SameWrite(ui, button.syncWrite)) then return end
    button.synced, button.syncRev, button.syncStamp, button.syncWrite = d, rev, ui.controlRevision, ui.homeWrite
    d.offered = d.colors and M.EditorRows.InPalette(ui, d.colors) or nil
    local on, reason = DotsState(d)
    button.reason = reason
    if button._msuf2Enabled ~= on then
        button._msuf2Enabled = on
        button:SetEnabled(on)
        button:SetAlpha(on and 1 or 0.45)
    end
    if d.colors or button._msuf2OutlineGear then M.PaletteOutlineGear(button, GearRows(d)) end
end
-- One source opens its own picker, as its button did before; several open their colors together.
local function DotsClick(button)
    local d = button.dots
    if not d or M.BlockCombatAction() then return end
    local ui, sources = d.ui, d.sources
    local covers = sources[1].covers
    if not (covers and covers[ui.inspectedKey]) then Homes.Focus(ui, d.part) end
    if not sources[2] then return sources[1].click(button) end
    local targets, seen, note = {}, {}, nil
    for _, source in ipairs(sources) do
        local list, why
        if source.targets then list, why = source.targets() end
        for _, target in ipairs(list or {}) do
            -- A color two sources name (the class color of the frame and of All frames, the frame's own health color) is listed
            -- once, as the first source (the part's own palette) names it.
            local id = target._msuf2ContextColorId or target
            if not (seen[id] or seen[target.label]) then targets[#targets + 1], seen[id], seen[target.label] = target, true, true end
        end
        note = note or why
    end
    if not targets[1] then return end
    return M.Widgets.OpenContextColors(button, { title = d.title, maxTargets = #targets, note = note,
        historySource = "editor:colors:" .. ui.scope .. ":" .. d.part.key }, targets)
end
local function DotsButton(ui, owner, parent)
    local pool = ui.homeDots
    if not pool then pool = setmetatable({}, { __mode = "k" }) ui.homeDots = pool end
    local button = pool[owner]
    if button then return button end
    button = CreateFrame("Button", nil, parent or ui.inspectorChild)
    button:SetSize(36, 24)
    button:SetScript("OnMouseDown", T.CommitFocusedInput)
    button:SetScript("OnClick", DotsClick)
    button._msuf2Enabled = true
    button:Hide()
    pool[owner] = button
    return button
end
local function Covers(list, colors)
    for _, s in ipairs(colors) do
        local found = false
        for _, c in ipairs(list) do found = found or c == s end
        if not found then return false end
    end
    return true
end
-- The section a part's palette sits on: a bar's palette (Opacity's, action.heading) on the home's Color section, else its first open
-- one; a part's own on its Color section, else its first section with rows; else the view's first section.
local function PaletteSection(order, byId, dots, part, action, after, parts)
    if action.heading and after then return after end
    local first, any
    for _, section in ipairs(order) do
        local has = dots[section] ~= nil and dots[section].part == part
        for _, item in ipairs(byId[section] or empty) do has = has or parts[item] == part end
        any = any or (byId[section] or dots[section]) and not section.status and section
        if has and not section.status then
            if section.name == "Color" or section.name == "Colors" then return section end
            first = first or section
        end
    end
    return first or any
end
-- The dots of a view: each section's own colors (the first part's; another part's keep their rows), then the parts' palettes.
-- Returns the dots by section and the maps the shell and the reveal read (headings, colors, buttons).
-- Some frame catalogs have no separate color row for these shared settings.
local function FrameColorDots(ui, home, dots, byId)
    local portrait = home.key == "Portrait"
    local lane = home.key == "Health bar" and "health" or home.key == "Power bar" and "power"
    local resource = ui.scope == "target" and home.key == "Class resource"
    if not (portrait or lane or resource) then return end
    local tab = resource and home.tabOf[home.switchPart.key]
    local owner = tab and tab.owner or home
    local section = owner.byName[resource and "Size and place" or portrait and "Background and opacity" or "Gradient and gloss"]
    if not section or dots[section] or not byId[section] then return end
    local part, scope = ui.homeRowPart[byId[section][1]], ui.scope
    local function Targets()
        if resource then return M.ResolveContextColorReferences("class_power.current") end
        if portrait then return M.ResolveContextColorReferences({ "portrait.background", "portrait.border" }) end
        return { M.EditorRows.FrameGradient(scope, lane) }
    end
    local function Click(button)
        if ui.scope ~= scope or ui.homeKey ~= home.key or M.activeKey ~= ui.ctx.key then return end
        return M.Widgets.OpenContextColors(button, { title = home.label, historySource = "editor:colors:" .. scope .. ":" .. part.key }, Targets())
    end
    dots[section] = { ui = ui, part = part, title = home.label, sources = { { click = Click, targets = Targets } } }
end
-- No frame or group catalog has a color row for the absorb colors (All frames' steps do). The color is the same on every frame
-- (its label says so), the absorb pickers' opacity is the frame's own: the targets resolve and run in the section rows' bars scope.
local ABSORB_COLORS = { Absorbs = "bar.absorb", ["Heal absorbs"] = "bar.heal_absorb", ["Heal prediction"] = "bar.heal_prediction" }
local function AbsorbColorDots(ui, home, dots, byId)
    if home.key ~= "Health bar" then return end
    local Specs, scope = M.EditorSpecs, ui.scope
    for name, ref in pairs(ABSORB_COLORS) do
        local section = home.byName[name]
        local rows = section and not dots[section] and byId[section]
        if rows then
            local part, invoke = ui.homeRowPart[rows[1]], Specs.Bars.Invoker(Specs.UnitOf(rows[1], Specs.ScopeOf(ui, rows[1])))
            local function Targets()
                local targets = {}
                for i, target in ipairs(invoke(M.ResolveContextColorReferences, ref)) do
                    local dest = {}
                    for field, value in pairs(target) do
                        dest[field] = type(value) == "function" and function(...) return invoke(value, ...) end or value
                    end
                    dest.label, dest.sharedColor = target.label .. " (all frames)", nil
                    targets[i] = dest
                end
                return targets
            end
            local function Click(button)
                if ui.scope ~= scope or ui.homeKey ~= home.key or M.activeKey ~= ui.ctx.key then return end
                return M.Widgets.OpenContextColors(button, { title = name, historySource = "editor:colors:" .. scope .. ":" .. part.key },
                    Targets())
            end
            dots[section] = { ui = ui, part = part, title = name, sources = { { click = Click, targets = Targets } } }
        end
    end
end
-- Sections whose shared color has no catalog row: the dots open it straight.
local SECTION_COLORS = { ["Channel ticks"] = "cast.last_tick" }
local function SharedColorDots(ui, home, dots, byId)
    for name, ref in pairs(SECTION_COLORS) do
        local section = home.byName[name]
        local rows = section and not dots[section] and byId[section]
        if rows then
            local part, scope = ui.homeRowPart[rows[1]], ui.scope
            local function Targets() return M.ResolveContextColorReferences(ref) end
            local function Click(button)
                if ui.scope ~= scope or ui.homeKey ~= home.key or M.activeKey ~= ui.ctx.key then return end
                return M.Widgets.OpenContextColors(button, { title = name, historySource = "editor:colors:" .. scope .. ":" .. part.key },
                    Targets())
            end
            dots[section] = { ui = ui, part = part, title = name, sources = { { click = Click, targets = Targets } } }
        end
    end
end

local function SectionDots(ui, home, order, byId, colorsOf, palettes, after)
    local dots, out = {}, { headings = {}, colors = {}, buttons = {}, routes = {}, parts = ui.homeRowPart }
    for _, section in ipairs(order) do
        local items = colorsOf[section]
        local part, colors = items and ui.homeRowPart[items[1]], items and {}
        for _, item in ipairs(items or empty) do
            if ui.homeRowPart[item] == part then colors[#colors + 1] = item
            else byId[section] = byId[section] or {} table.insert(byId[section], item) end
        end
        local own = part and M.EditorRows.PartPalette(ui, part, colors)
        if own then dots[section] = { ui = ui, part = part, colors = colors, own = own, sources = { own }, title = part.label or part.key }
        elseif part then
            byId[section] = byId[section] or {}
            for _, item in ipairs(items) do table.insert(byId[section], item) end
        end
    end
    if ui.mod.id == "unitframes" then FrameColorDots(ui, home, dots, byId) end
    AbsorbColorDots(ui, home, dots, byId)
    SharedColorDots(ui, home, dots, byId)
    local status = {}
    for _, item in ipairs(palettes) do
        local part, action = item.part, item.action
        local indicator = part.status or part.presence and part.presence.status
        local section = not indicator and PaletteSection(order, byId, dots, part, action, after, ui.homeRowPart)
        local d = section and dots[section]
        local routed = section and action.route and action.route()
        if routed then out.routes[section] = item
        elseif indicator then status[part] = action
        elseif section and not d then dots[section] = { ui = ui, part = part, sources = { action }, title = action.label }
        elseif d and d.own and action.colors and Covers(action.colors, d.colors) then d.sources[1], d.own = action, nil
        elseif d then d.sources[#d.sources + 1], d.title = action, home.label end
    end
    -- In view order, so a color two buttons carry is found on the same one every time: the dots whose own colors list it,
    -- else the first that offers it.
    for _, section in ipairs(order) do
        local d = dots[section]
        if d then
            local button = DotsButton(ui, section)
            button.dots = d
            out.headings[section.id], out.buttons[#out.buttons + 1] = button, button
            for _, source in ipairs(d.sources) do
                for _, s in ipairs(source.colors or empty) do out.colors[s] = out.colors[s] or button end
            end
        end
    end
    for _, section in ipairs(order) do
        local d = dots[section]
        for _, s in ipairs(d and d.colors or empty) do out.colors[s] = out.headings[section.id] end
    end
    return dots, out, status
end
-- The selected status tile's caption carries its text colors (EditorTiles' icons style asks through holder.onHeading).
local function StatusDots(holder, status)
    local ui = holder.ui
    local part = holder.partOf[status]
    local action = part and holder.statusDots and holder.statusDots[part]
    local button = holder.dotsButton
    ui.homeStatusDots = action and button or nil
    if not action then
        if button then button:Hide() end
        return
    end
    if not button then
        button = DotsButton(ui, holder, holder)
        holder.dotsButton = button
    end
    ui.homeStatusDots = button
    button.dots = { ui = ui, part = part, sources = { action }, title = action.label }
    button:ClearAllPoints()
    local gap = Space.xs
    button:SetPoint("LEFT", holder.heading, "RIGHT", gap, 0)
    button:SetFrameLevel(holder:GetFrameLevel() + 3)
    holder.heading:SetWidth(holder.width - button:GetWidth() - gap)
    SyncDots(button)
    button:Show()
end
-- A styled section paints one entry through the tile builder; its controls are the editor's widgets for those settings.
local function TileGroup(ui, section, settings)
    local keys = {}
    for _, setting in ipairs(settings) do keys[setting.key] = true end
    local style = section.style
    local function Register(holder)
        local map = ui.unitEditorWidgets or {}
        ui.unitEditorWidgets = map
        for key, widget in pairs(holder.widgets or {}) do map[key] = widget end
        for _, s in ipairs(settings) do
            local widget = holder.widgets and holder.widgets[s.key]
            if widget and s.control then map[s.control] = widget end
            -- The hidden rows a tile row stands for (All frames' portrait tiles) lead to it: a list hit or a reason flashes it.
            for _, twin in ipairs(widget and s.twins or empty) do map[twin.key] = widget end
        end
        -- The color tiles shown now are the ones a gradient stop repaints (EditorTiles STYLES.color), not the last ones built.
        if holder.repaintGradient then
            ui._msuf2RepaintGradientTile, ui.repaintHealth = holder.repaintGradient, holder.repaintHealth
        end
    end
    local function Build(child, _, width)
        local holder = M.EditorTiles.BuildGroup(child, ui, settings, width, style)
        if holder and section.statusDots then
            holder.statusDots, holder.onHeading = section.statusDots, StatusDots
            if holder.selected then StatusDots(holder, holder.selected) end
        end
        return holder
    end
    -- A pick of another part (the preview, the list) can change what the group shows: the status tile picked.
    local function Paint(holder)
        Register(holder)
        holder.held = section.held
        if holder.Follow then holder:Follow(ui.inspectedKey) end
        if section.statusDots and holder.statusDots ~= section.statusDots then
            holder.statusDots, holder.onHeading = section.statusDots, StatusDots
            StatusDots(holder, holder.selected)
        elseif holder.dotsButton and holder.dotsButton:IsShown() then
            ui.homeStatusDots = holder.dotsButton
            SyncDots(holder.dotsButton)
        end
    end
    return { custom = { key = "tiles:" .. section.id .. ":" .. #settings, keys = keys, height = 120, build = Build, onPaint = Paint } }
end
function Homes.TileGroup(ui, section, items)
    local settings = {}
    for i, item in ipairs(items) do settings[i] = item.setting end
    return TileGroup(ui, section, settings)
end

-- While a home's entries are built: each geometry setting asked about with the preview's answer (part, setting, placed, ...), so a
-- view picked again can tell whether the preview still places the same ones (Homes.Entries).
local geoProbe
-- Whether a setting is a row of the home now: available, not on the preview, not the list row's switch, not a layer of an aura lane
-- (the layer button), a twin only when a reveal asks for it. Second: true for one the preview holds instead.
local function Shown(ui, home, part, s)
    local adapter = ui.mod.adapter
    local presence = part.presence
    if s == presence and part == home.switchPart and not part.sidebarParent then return false end
    local duplicate = s.editorTwin or presence and s.savedKey == presence.savedKey and (s.control or ""):match("%.enable_now$")
    if duplicate and ui.revealSetting ~= s.key and ui.inspectedSetting ~= s then return false end
    if (part.auraLane or part.lane) and s.layer then return false end
    if not adapter.IsAvailable(s, ui.scope) then return false end
    if s.previewPlacement or s.previewSize then return false, true end
    if s.geometry and ui.preview then
        local placed = adapter.PreviewField(ui, part, s) and true or false
        if geoProbe then
            local n = #geoProbe
            geoProbe[n + 1], geoProbe[n + 2], geoProbe[n + 3] = part, s, placed
        end
        if placed then return false, true end
    end
    return true
end
-- Whether the home's status tile group carries the own state of a status setting the preview holds (an indicator's size, no row:
-- StatusTiles, EditorTiles' OwnTiles).
-- shortcut: a value the preview holds elsewhere has no mark (none has an All frames counterpart now); give its section heading the
-- button when one gets one.
local function TilesCarry(home, section) return home.style and section.status and M.EditorTiles ~= nil end
-- The list's orange dot: a home holds a value its frame owns. Learned in timer slices while the page shows, the rows in view
-- first (as the list paints them), from what asks no inspection (FrameDefaultsOwn.Side known): bar and text overrides, the bar
-- mode, the castbar text sizes, and the pushed fields the engine has learned; the open home's rows report their own values as
-- they paint (Homes.NoteOwn). The rows of a frame that holds nothing of its own (FrameDefaultsOwn.Holds) are not read. Kept
-- until a saved value changes; nothing runs while the page is closed.
local DOT_ROWS = 150
local function OwnHome(ui, home, dots)
    local Own, ScopeOf, read = M.FrameDefaultsOwn, M.EditorSpecs.ScopeOf, 0
    for _, part in ipairs(home.parts) do
        -- A part's rows share one scope (the group editor gives a companion part its group as a whole). Read raw: a part not
        -- read yet keeps its rows unplaced (UnitEditorSections) unless its frame holds something, and Player's timer bars (shared
        -- keys only) build none.
        local rows = rawget(part, "pending") or rawget(part, "settings")
        local first = rows and rows[1]
        local scope = first and ScopeOf(ui, first)
        local holds = scope and dots.holds[scope]
        if holds == nil and scope then
            holds = Own.Holds(scope)
            dots.holds[scope] = holds
        end
        if holds then
            read = read + #part.settings
            for _, s in ipairs(part.settings) do
                if not s.editorTwin and Own.Side(s, scope, true) then
                    local section = Homes.SectionOf(ui.homes, part, s)
                    if section and section.home == home then
                        local shown, held = Shown(ui, home, part, s)
                        if shown or held and TilesCarry(home, section) then return s, read end
                    end
                end
            end
        end
    end
    return false, read
end
-- Kept per frame: a scope switch away and back learns nothing again.
local function OwnDots(ui)
    local byScope, stamp, rev = ui.ownDotsByScope or {}, Homes.WriteStamp(), M._msuf2MenuDataRevision
    local dots = byScope[ui.scope]
    if not dots or stamp and (dots.stamp ~= stamp or dots.rev ~= rev) then
        if dots and dots.task then dots.task:Cancel() end
        dots = { scope = ui.scope, stamp = stamp, rev = rev, homes = {}, holds = {}, noted = {}, queue = {}, head = 1 }
        byScope[ui.scope] = dots
    end
    ui.ownDotsByScope, ui.ownDots = byScope, dots
    return dots
end
-- Painted again only when the row shows another home or what is known of it changed. The dot shows while row.ownDotOwn is true,
-- and stays where it was placed for the same home at the same width (a scope switch shows another frame's entry of it).
local function PaintDot(row, dots, home, own)
    row.ownDotOf = dots
    local was = row.ownDotOwn
    if row.ownDotHome == home and was == own then return end
    row.ownDotHome, row.ownDotOwn = home, own
    if not own then
        if was then row.ownDot:Hide() end
        return
    end
    local dot = row.ownDot
    if not (dot and row.ownDotKey == home.key and row.ownDotRoom == row.labelRoom) then
        dot = dot or M.UnitEditorOverrides.OwnDot(row)
        row.ownDot, row.ownDotKey, row.ownDotRoom = dot, home.key, row.labelRoom
        -- After the name, as wide as the label shows it.
        local label = row._msuf2Label
        local width, room = label:GetStringWidth() or 0, label:GetWidth() or 0
        if room > 0 and width > room then width = room end
        dot:ClearAllPoints()
        dot:SetPoint("LEFT", label, "LEFT", math.ceil(width) + Space.sm, 0)
    end
    if not was then dot:Show() end
end
local function LearnDot(ui, dots)
    dots.task = nil
    if ui.ownDots ~= dots then return end
    -- Closed, hidden or on another frame (a plain list has no homes): it waits, and the next paint of its frame's list goes on.
    if M.activeKey ~= ui.ctx.key or not ui.body:IsVisible() or dots.scope ~= ui.scope or not ui.homes then return end
    local read = 0
    while read < DOT_ROWS and dots.queue[dots.head] do
        local home = dots.queue[dots.head]
        dots.head = dots.head + 1
        local setting, rows = OwnHome(ui, home, dots)
        read = read + rows
        -- nil = queued, false = inherited, otherwise the first setting the tooltip can describe.
        dots.homes[home] = setting or dots.homes[home] or false
        local own = dots.homes[home] ~= false
        local row = ui.visibleByKey and ui.visibleByKey[home.key]
        if row and row.homeShown == home then PaintDot(row, dots, home, own) end
    end
    if dots.queue[dots.head] then dots.task = M.MenuTimer.After(0, function() LearnDot(ui, dots) end) end
end
-- Goes on with the homes queued (a slice that waited while the page was closed or showed another frame).
local function Resume(ui, dots)
    if not dots.task and dots.queue[dots.head] then dots.task = M.MenuTimer.After(0, function() LearnDot(ui, dots) end) end
end
local function InHome(home, setting)
    for _, part in ipairs(home.parts) do
        for _, s in ipairs(rawget(part, "pending") or rawget(part, "settings") or {}) do if s == setting then return true end end
    end
    return false
end
-- A row of the open home that its frame owns, as it paints (UnitEditorOverrides; a status size, as its tile group paints): its
-- home's dot, though the slices learned it before the row's pushed field was (they learn what the rows painted before them).
function Homes.NoteOwn(ui, setting)
    local dots = ui.ownDots
    if not dots or dots.scope ~= ui.scope or dots.noted[setting] ~= nil then return end
    local home = ui.homes.byKey[ui.homeKey or ""]
    dots.noted[setting] = home and InHome(home, setting) or false
    if not dots.noted[setting] or dots.homes[home] then return end
    dots.homes[home] = setting
    local row = ui.visibleByKey and ui.visibleByKey[home.key]
    if row and row.homeShown == home then PaintDot(row, dots, home, true) end
end
-- The list's dots for the frame it lists, checked once per editor refresh as the counts are (a write refreshes the editor); All
-- frames has none.
function Homes.CheckOwnDots(ui)
    if ui.scope == "all frames" then
        ui.ownDots = nil
    elseif not (ui.ownDots and ui.ownDots.at == ui.controlRevision and ui.ownDots.scope == ui.scope) then
        local dots = OwnDots(ui)
        dots.at = ui.controlRevision
        Resume(ui, dots)
    end
end
function Homes.PaintOwnDot(ui, row, home)
    local dots, own = ui.ownDots, nil
    if dots and home and not home.fold then
        own = dots.homes[home]
        if own then own = true end
        if own == nil and not dots.queue[home] then
            dots.queue[home], dots.queue[#dots.queue + 1] = true, home
            Resume(ui, dots)
        end
    end
    -- No dot to show or to hide (a scope switch over homes neither frame owns): the row only notes what it shows.
    if not (own or row.ownDotOwn) then
        row.ownDotOf, row.ownDotHome, row.ownDotOwn = dots, home, own
        return
    end
    PaintDot(row, dots, home, own)
end
-- Whether the preview places the same geometry settings as when the view was built.
local function SamePreview(ui, built)
    if built.preview ~= ui.preview then return false end
    local geo, field = built.geo, ui.mod.adapter.PreviewField
    for i = 1, #geo, 3 do
        if (field(ui, geo[i], geo[i + 1]) and true or false) ~= geo[i + 2] then return false end
    end
    return true
end
-- The sections of the shown view (the open tab's, then the home's own) with the shown settings of each, and apart from them the
-- colors of each (the section's dots set them: SectionDots).
local function Buckets(ui, home, tab)
    local byId, colorsOf = {}, {}
    local IsColor, Side = M.Widgets.IsDetailColor, M.FrameDefaultsOwn.Side
    local rows = Assigned(ui, home, tab)
    ui.homeRowPart = rows.part
    local held, switchSection
    local tabSwitch = home.auraTabs and tab and tab.parts[1].presence
    for i, s in ipairs(rows) do
        local section, part = rows.section[i], rows.part[s]
        local shown, preview
        if section.tab == nil or section.tab == tab then shown, preview = Shown(ui, home, part, s) end
        if shown and s == tabSwitch then
            switchSection = section
        elseif shown then
            local color = IsColor(s) and not section.status
            local store = color and colorsOf or byId
            local bucket = store[section]
            if not bucket then bucket = {} store[section] = bucket end
            bucket[#bucket + 1] = s
            -- A color the frame owns keeps a thin row for its All frames button (OwnColorRow).
            if color and (s.barField or s.fontField) and Side(s, M.EditorSpecs.ScopeOf(ui, s)) then
                bucket = byId[section] or {}
                byId[section], bucket[#bucket + 1] = bucket, s
                bucket.ownLinks = bucket.ownLinks or {}
                bucket.ownLinks[#bucket] = true
            end
        elseif preview and TilesCarry(home, section) then
            held = held or {}
            held[#held + 1] = s
        end
    end
    local order, open, parents = {}, Homes.OpenState(ui, home), nil
    local moving = ui.sectionFold and ui.sectionFold.heading
    for _, owner in ipairs({ tab and tab.owner or false, home }) do
        if owner then
            local byName, icons = owner.byName
            local show = byId[byName["Show as"]]
            if show and byName["Icon look"] then
                local specs, setting = M.EditorSpecs, show[1]
                local access = specs.RowAccess(setting, specs.ScopeOf(ui, setting))
                icons = access and not access.get()
            end
            for _, section in ipairs(owner.sections) do
                local parent = (icons or not section.barOnly) and section.parent
                -- Record the active dependency for this view. A bar section, for example, can also stand alone.
                if not parent or not byId[parent] or parent.open then
                    order[#order + 1] = section
                elseif open[parent.id] or moving == parent.id then
                    parents = parents or {}
                    parents[section] = parent.id
                    order[#order + 1] = section
                end
            end
        end
    end
    return order, byId, colorsOf, parents, held, switchSection
end
-- The part a row waits for: its own, while that part is off. The part's own switch row never waits for itself.
local function OffPart(ui, item)
    local part = ui.homeRowPart[item]
    if not part.presence or item == part.presence then return nil end
    return M.UnitEditorRows.PartOff(ui, part) and part or nil
end
-- A part outside the frame (UnitEditorSections AddTimers) keeps its headings and rows live while the frame is off, and the cover over
-- a turned-off frame's column ends where the first of them starts (entries.outsideAt, OffLock.PaintBody). Asked as entry
-- #entries + 1 is made, once per section; Player's Castbar home, the one with such parts, puts its action strip first (Build), so
-- nothing is inserted above them later.
local function Outside(ui, entries, item)
    local part = item and ui.homeRowPart[item]
    if not (part and part.outsideFrame) then return nil end
    entries.outsideAt = entries.outsideAt or #entries + 1
    return true
end
-- A color the frame set for itself: its row without the swatch (the dots set the color), kept for the All frames link and the
-- right-click's Set in All frames and Copy to (UnitEditorOverrides.StyleActions, shown while the frame has its own value).
local function OwnColorRow(ui, setting)
    local function Build(child, _, width)
        local widget, holder = ui.mod.adapter.BuildRow(child, setting, ui, width)
        local frame = holder or widget
        -- Both color swatches and painter buttons leave just their label and override actions.
        widget:Hide()
        widget:HookScript("OnShow", widget.Hide)
        frame.ownWidget = widget
        return frame
    end
    local function Paint(frame)
        local map = ui.unitEditorWidgets or {}
        ui.unitEditorWidgets = map
        map[setting.key] = frame.ownWidget
        if setting.control then map[setting.control] = frame.ownWidget end
    end
    return { custom = { key = "own:" .. setting.key, ownColor = setting, height = 40, build = Build, onPaint = Paint } }
end
-- The shared health colors (a Dark frame's tone) are set in All frames: the Color section keeps that palette's route as a quiet link.
local function RouteRow(ui, part, action)
    local function Click(button)
        if M.BlockCombatAction() then return end
        T.CommitFocusedInput()
        local jump = button.jump
        if jump then
            -- Select the first section without scrolling its heading and the return link out of view.
            ui.revealSetting = nil
            return M.NavigateMenu(ui.SelectPart, ui, jump.part.key, false, jump.setting, "all")
        end
        Homes.Focus(ui, part)
        action.click(button)
    end
    local function Build(child, _, width)
        local link = CreateFrame("Button", nil, child)
        link:SetSize(width, 18)
        link._msuf2Label = T.Font(link, "GameFontHighlightSmall", "", T.colors.accent, "control")
        link._msuf2Label:SetPoint("LEFT", link, "LEFT", 0, 0)
        link:SetScript("OnClick", Click)
        return link
    end
    -- Dark or not is read on every paint: a mode pick changes the link's words.
    local function Paint(link)
        link.jump = action.jumpKey and action or nil
        local label = action.labelKey or action.routeLabel and action.routeLabel() or "Dark tone in All frames"
        link._msuf2Label:SetText(Tr(label) .. " ›")
    end
    return { custom = { key = action.jumpKey or "route:" .. part.key, route = action, height = 18, build = Build, onPaint = Paint } }
end

-- A heading with dots reads their state when it is painted again; a closed one shows its switch or value too.
local function DecorateHead(frame, entry, ui)
    if entry.disclosure or entry.switch then Decorate(frame, entry, ui) end
    if entry.dots then SyncDots(entry.dots) end
end
-- A bar setting promoted to a heading still owns its reset and copy actions when this frame overrides All frames.
local function SwitchActions(ui, setting)
    local scope = M.EditorSpecs.ScopeOf(ui, setting)
    local function Build(child, _, width)
        local holder = CreateFrame("Frame", nil, child)
        holder:SetSize(width, 2)
        M.UnitEditorOverrides.StyleActions(holder, ui.unitEditorWidgets[setting.key], ui, setting, scope, function()
            return ui.scope == scope and M.UnitEditorRows.PresenceEnabled(setting, scope)
        end)
        return holder
    end
    local function Paint(holder) holder.RefreshStyleActions() end
    return { custom = { key = "switchActions:" .. setting.key, height = 28, build = Build, onPaint = Paint } }
end
-- Whether a section shows its rows: open by design or by the player, or holding the row a reveal is under way to (only a reveal
-- under way opens it, Place opened it already: one the player closed after it stays closed).
local function Expanded(ui, section, items, open)
    if section.open or open[section.id] == true then return true end
    local reveal = ui.revealSetting
    for _, item in ipairs(reveal and items or empty) do
        if item.key == reveal then return true end
    end
    return false
end
local function SectionEntries(ui, home, section, items, entries, open, dots)
    local parts = ui.homeRowPart
    local index = SwitchOf(section, items, home, parts)
    local switch = index and items[index]
    local first = items[index == 1 and 2 or 1]
    local summary = section.name == "Rows and place" and "%.per%-?row$" or section.name == "Order" and "sort%-method$"
        or section.name == "Icon look" and "iconzoom$" or section.name == "Glow effect" and "%.type$"
    if summary then
        for _, item in ipairs(items) do
            if (item.control or ""):find(summary) then first = item break end
        end
    end
    if not first and not switch then
        -- A section of colors only is its heading with the dots: nothing to fold.
        if dots then entries[#entries + 1] = { heading = section.id, label = section.label, section = true, homeSection = section,
            expanded = true, focusPart = dots.dots.part, dots = dots, decorate = DecorateHead } end
        return
    end
    local expanded = Expanded(ui, section, items, open)
    if expanded and not section.open then open[section.id] = true end
    local moving = ui.sectionFold
    local head = { heading = section.id, label = section.label, section = true, disclosure = not section.open, expanded = expanded,
        homeSection = section,
        switch = switch, focusPart = parts[switch or first], first = first, dots = dots, outside = Outside(ui, entries, switch or first),
        decorate = (dots or switch or not section.open) and DecorateHead or nil }
    if head.disclosure and not switch then SummarySwitch(ui, head) end
    if switch and not first and switch.savedKey == "general.castbarOpositeDirectionTarget" then
        -- Target has just its fill switch here. Player has a provider to disclose.
        head.label, head.disclosure, head.expanded = "Use opposite fill direction", false, true
    end
    local borderSwitch = switch and home.key == "Borders and highlights" and ui.mod.id == "unitframes"
    if borderSwitch then
        local row = M.EditorSpecs.RowAccess(switch, ui.scope).decl.row
        head.label, head.switchTip = switch.label, row.tip and row.tip[2]
    end
    entries[#entries + 1] = head
    if not expanded and not (moving and moving.heading == section.id) then return end
    if borderSwitch and M.FrameDefaultsOwn.Side(switch, ui.scope) then
        entries[#entries + 1] = SwitchActions(ui, switch)
    end
    if section.style and M.EditorTiles then
        local rows, own, off = {}, {}, nil
        for i, item in ipairs(items) do
            if items.ownLinks and items.ownLinks[i] then own[#own + 1] = OwnColorRow(ui, item)
            elseif i ~= index then rows[#rows + 1], off = item, off or OffPart(ui, item) end
        end
        -- The tiles of an off lane (Show as, Which buffs) wait for its switch as its rows do.
        if rows[1] then
            local group = TileGroup(ui, section, rows)
            group.offPart = off
            entries[#entries + 1] = group
        end
        for _, entry in ipairs(own) do entries[#entries + 1] = entry end
        return
    end
    -- The rows a switch of their own part gates sit under it as in the parts list (UnitEditorSections' block marks).
    local owner, current, headed, governs
    local first = #entries + 1
    for i, item in ipairs(items) do
        if items.ownLinks and items.ownLinks[i] then entries[#entries + 1] = OwnColorRow(ui, item)
        elseif i ~= index then
            local entry = { setting = item, offPart = OffPart(ui, item) }
            -- A section's rows are its part's (UnitEditorHomesData rules), so they share its heading's answer.
            if head.outside then entry.outside = true end
            if parts[item] ~= owner then
                owner, current, headed = parts[item], nil, nil
                if M.UnitEditorSections.Governs(ui, owner) then governs = governs or {} governs[#governs + 1] = owner end
            end
            local of = M.UnitEditorSections.BlockOf(owner)
            local info = of and of[item]
            if info then
                if info.block ~= current then current, headed = info.block, info.under and headed or nil end
                if info.head then entry.block, headed = "head", true
                elseif headed then entry.block = "row" end
            end
            entries[#entries + 1] = entry
        end
    end
    -- A switch leads the rows it governs, as in the parts list (Preserve raid groups, then Collapse empty groups).
    if not governs then return end
    local slice = {}
    for i = first, #entries do slice[#slice + 1] = entries[i] end
    for _, part in ipairs(governs) do M.UnitEditorSections.Govern(ui, part, slice) end
    for i, entry in ipairs(slice) do entries[first + i - 1] = entry end
end
-- The status icons as one tile group, when the tile builder is there (style "icons"); the test switch keeps its section.
-- held: the status settings the preview holds (Buckets), whose own state the group carries.
local function StatusTiles(ui, home, order, byId, entries, status, held)
    local items = {}
    for _, section in ipairs(order) do
        if section.status then for _, item in ipairs(byId[section] or empty) do items[#items + 1] = item end end
    end
    if items[1] then
        entries[#entries + 1] = TileGroup(ui, { id = home.key .. "/icons", style = home.style, statusDots = status, held = held }, items)
    end
end
-- The section the actions close: an open Color section, else the first open one; none (no open section listed) puts them last.
local function ActionsAfter(order, byId)
    local first, fallback
    for _, section in ipairs(order) do
        if section.open and byId[section] and not section.status then
            if section.name == "Color" or section.name == "Colors" then return section end
            fallback = fallback or section
            if not (section.switch and #byId[section] == 1) then first = first or section end
        end
    end
    return first or fallback
end
-- The entries of the settings column for a home (EditorShellPanels' row painter reads them): the tabs, then the sections in order,
-- each under its caption. The actions of its parts (links, presets) are one quiet row at the end of its Color section, never a
-- button row on top; their colors are the dots on the headings (SectionDots).
local function Build(ui, home, cache, tab)
    local order, byId, colorsOf, parents, held, switchSection = Buckets(ui, home, tab)
    local entries, open, caption, tail = {}, cache.openDetails, nil, nil
    local other = home.key == "Dispel" and "Borders and highlights" or home.key == "Borders and highlights" and "Dispel"
    local jump = other and BorderTarget(ui, ui.homes.byKey[other])
    if jump then entries[1] = RouteRow(ui, jump.part, jump) end
    if ui.scope == "target" and home.key == "Class resource" then
        entries[1] = RouteRow(ui, home.switchPart, { labelKey = "Shared style and colors in Player",
            click = function() M.EditorPilot.Open("player", "Class resource") end })
    end
    local stripped = home.tabs and home.tabs[2] and true or false
    if stripped then entries[1] = TabStrip(ui, home) end
    if switchSection then
        local part = tab.parts[1]
        local label = part.key == "Buffs" and "Show Buffs" or part.key == "Debuffs" and "Show Debuffs"
            or part.key == "Defensive Buffs" and "Enable defensive buffs"
        entries[#entries + 1] = { heading = home.key .. "/" .. tab.label .. "/enabled",
            label = label or M.Format("Enable %s", Tr(tab.label)), localizedLabel = not label,
            section = true, homeSection = switchSection, expanded = true, switch = part.presence, focusPart = part, decorate = DecorateHead }
    end
    local top = #entries
    local parts = tab and tab.parts or home.parts
    local palettes = {}
    local tiles = home.style and M.EditorTiles
    local actions, notes, tone, reserve = CollectActions(ui, parts, home.key, palettes)
    -- A switch can add an off note on the next paint. Keep its slot and strip position even while the part is on.
    local group = ui.mod.id == "groupframes"
    local strip
    if actions[1] or notes or reserve or home.count == "status" then
        strip = ActionStrip(ui, parts, home.key, actions, notes, tone, reserve)
        -- Keep Whole frame navigation above the sections it opens, even when several are expanded.
        local wholeFrame = ui.mod.id == "unitframes" and home.key == "Whole frame"
        if group or wholeFrame or home.key == "Castbar" and ui.scope == "player" then
            entries[#entries + 1], strip = strip, nil
        end
    end
    -- Read once per home view: a section that came out empty since only moves the actions to the end (below).
    local cached = home.actionsAfter or {}
    home.actionsAfter = cached
    local after = cached[tab or home]
    if after == nil then
        after = ActionsAfter(order, byId) or false
        cached[tab or home] = after
    end
    local dots, shown, status = SectionDots(ui, home, order, byId, colorsOf, palettes, after or nil)
    if tiles then
        StatusTiles(ui, home, order, byId, entries, status, held)
        if strip then entries[#entries + 1], strip = strip, nil end
    end
    for _, section in ipairs(order) do
        local items = byId[section] or dots[section] and empty
        if items and not (tiles and section.status) then
            local foldParent = parents and parents[section]
            if section.caption ~= caption then
                caption = section.caption
                if caption then
                    entries[#entries + 1] = { heading = home.key .. "/" .. (section.tab and section.tab.label or "") .. "/~" .. caption,
                        label = caption, foldParent = foldParent, outside = Outside(ui, entries, items[1]) }
                end
            end
            -- Thickness belongs to every highlight, including the default order. Keep it outside the priority fold.
            if section.switch == "highlight.priority.enabled" then
                for i, setting in ipairs(items) do
                    if setting.barField == "highlightBorderThickness" then
                        entries[#entries + 1] = { setting = table.remove(items, i) }
                        break
                    end
                end
            end
            -- The host's Shapes line (Runtime/MSUF_FrameShapes.lua, SetFollowSource) tops All frames' Frame shape part.
            local follow = home.step and section.switch == "roundedFramesEnabled" and items[1] and MSUF.FrameShapes.FollowLink()
            if follow then entries[#entries + 1] = RouteRow(ui, ui.homeRowPart[items[1]], follow) end
            local size = #entries
            SectionEntries(ui, home, section, items, entries, open, dots[section] and shown.headings[section.id])
            local route = shown.routes[section]
            if route then entries[#entries + 1] = RouteRow(ui, route.part, route.action) end
            -- A caption over sections that all came out empty goes again.
            if #entries == size and entries[size] and entries[size].label == caption and not entries[size].section then
                entries[size], caption = nil, nil
            end
            local head = entries[size + 1]
            if head and head.homeSection == section then
                head.foldParent = foldParent
                if head.expanded then
                    if home.step then M.FrameDefaultsSteps.Own(ui, home, section, entries) end
                    tail = #entries
                end
            end
            if section == after then entries[#entries + 1], strip = strip, nil end
        end
    end
    -- No open Color section took them: they close the last open section, never sit under a folded heading.
    if strip then table.insert(entries, (tail or top) + 1, strip) end
    if home.step then entries[#entries + 1] = M.FrameDefaultsSteps.Foot(ui, home) end
    return entries, shown
end
-- The shell places a heading's dots (ui.headingActions); a reveal of a color ends on its dots (ui.colorDots, the shell host).
local function UseDots(ui, shown)
    ui.homeRowPart = shown.parts
    ui.headingActions, ui.colorDots, ui.homeDotButtons = shown.headings, shown.colors, shown.buttons
end
-- Whether the dots open an action of that control (a search route, EditorPilot.ActionButton).
function Homes.DotsHas(button, control)
    for _, source in ipairs(button.dots and button.dots.sources or {}) do
        if source.control == control then return true end
    end
    return false
end
-- The dots' heading scrolled into view, so it is painted with them.
function Homes.ShowDots(ui, button)
    local tops = ui.entryTops
    for index, entry in ipairs(ui.entries or {}) do
        if entry.dots == button then
            local scroll = ui.inspectorPanel
            local top = tops and tops[index + 1] or 0
            scroll:_msuf2RefreshScrollBar()
            scroll:SetVerticalScroll(math.min(top, math.max(0, ui.inspectorChild:GetHeight() - scroll:GetHeight())))
            Panels.Inspector.PaintRows(ui)
            return
        end
    end
end
-- The sections a view lists, with the open state each had when the view was listed.
local function SameOpen(built, open)
    for id, was in pairs(built.open) do
        if (open[id] == true) ~= was then return false end
    end
    return true
end
-- A view picked again lists the entries it listed last time, like a part of the parts list (EditorShellPanels' PartEntries): until
-- the saved state is read again (the entries epoch, a menu data change, an editor refresh), a section opens or closes, or a reveal
-- or an inspected setting asks for its row.
local function NoteOf(entries)
    for i = 1, #entries do
        local custom = entries[i].custom
        -- The shell hides the last inspector note when the view changes (HideActions); a view shown again shows its own.
        if custom and custom.actions then
            if custom.note then custom.note:Show() end
            return custom.note
        end
    end
end
-- The entries of a home's view, and the inspector's note: its action strip's, none without one.
function Homes.Entries(ui, home, cache, view, tab)
    local entries = Homes.ViewEntries(ui, home, cache, view, tab)
    ui.actionsNote = NoteOf(entries)
    return entries
end
function Homes.ViewEntries(ui, home, cache, view, tab)
    if not view then view, tab = Homes.View(ui, home) end
    local open = cache.openDetails
    -- Every editor refresh moves the entries epoch (a write, a reopen): no row can change while both stay.
    local epoch, rev = ui.entriesEpoch or 0, M._msuf2MenuDataRevision
    -- A soft reveal (a pick's section) names a section, which lists no other rows.
    local reveal = ui.revealSetting ~= ui.revealSoft and ui.revealSetting
    local plain = not (reveal or ui.inspectedSetting or ui.sectionFold and ui.sectionFold.heading)
    cache.homeBuilt = cache.homeBuilt or {}
    local built = cache.homeBuilt[view]
    -- Rows that follow the preview (geometry) are listed by what the preview places, which no refresh announces: asked again here.
    if plain and built and built.rev == rev and (not home.auraTabs or built.auraMask == ui.homes.auraMask)
        and (built.epoch == epoch or SameWrite(ui, built.write) and built.tiles == M.EditorTiles)
        and SameOpen(built, open) and SamePreview(ui, built) then
        UseDots(ui, built.dots)
        return built.entries
    end
    local geo = {}
    geoProbe = geo
    local entries, shown = Build(ui, home, cache, tab)
    geoProbe = nil
    UseDots(ui, shown)
    cache.homeBuilt[view] = nil
    if plain then
        local was = {}
        for _, owner in ipairs({ tab and tab.owner or false, home }) do
            if owner then for _, section in ipairs(owner.sections) do was[section.id] = open[section.id] == true end end
        end
        cache.homeBuilt[view] = { epoch = epoch, rev = rev, open = was, entries = entries, preview = ui.preview, geo = geo,
            write = ui.homeWrite, tiles = M.EditorTiles, dots = shown, auraMask = home.auraTabs and ui.homes.auraMask }
    end
    return entries
end
-- The open view lists its rows anew on the next paint, also with no saved setting written (FrameDefaultsSteps learned the own frames
-- its sections show).
function Homes.Relist(ui)
    if ui.currentRows then ui.currentRows.homeBuilt = nil end
end
-- The view a home shows: its key and the open tab. A new view lists the rows anew.
-- The rows on show: a frame switch with the same home open builds that frame's rows.
function Homes.View(ui, home)
    local tab = Homes.Tab(ui, home)
    local owner = tab or home
    if owner.viewScope ~= ui.scope then
        owner.viewScope, owner.viewKey = ui.scope, ui.scope .. "/" .. home.key .. "/" .. (tab and tab.label or "")
    end
    return owner.viewKey, tab
end
-- A click on a covered row of a part that is off leads to that part's own switch: in a section heading, a row of the column, else the
-- list row. A sub-switch of the part (Duration bar of Buffs) is not the one its rows wait for.
function Homes.FlashSwitch(ui, part)
    local presence, check = part.presence, nil
    for _, entry in ipairs(ui.entries or {}) do
        if presence and Panels.Inspector.Reveals(entry, entry.setting or entry.custom, presence.key) then
            -- A clipped heading can still be visible to Lua, or its pooled frame can belong to another view.
            -- Reveal the entry first, then resolve the switch the inspector just painted.
            local soft = ui.revealSoft
            ui.revealSetting, ui.revealSoft = presence.key, presence.key
            Panels.Inspector.PaintRows(ui)
            ui.revealSoft = soft
            if entry.switch then
                local frame = ui.currentRows.disclosures and ui.currentRows.disclosures[entry.heading]
                check = frame and frame.switchShown == presence and frame.presence
            else
                check = ui.unitEditorWidgets and ui.unitEditorWidgets[presence.key]
            end
            break
        end
    end
    if not check then
        local row = Panels.List.ShowPart(ui, part)
        check = row and row.presence and row.presence:IsVisible() and row.presence or row
    end
    if check and check:IsVisible() and T.PlayNeonFlash then T.PlayNeonFlash(check, "warning", { beacon = true }) end
end
