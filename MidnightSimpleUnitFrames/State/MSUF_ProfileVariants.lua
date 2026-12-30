local _, MSUF = ...
local Fields, Variants = MSUF.ProfileFields, {}
MSUF.ProfileVariants = Variants
local activeDB, journal, manual = nil, {}, nil
local equipmentDB, equipmentVariant
local activeMatches, ApplyMatches
local DARK_PATH = { "general", "darkMode" }
local DARK_ID = Fields.ID(DARK_PATH)
local NO_CONDITIONS, NO_ENTRIES = {}, {}
Variants.CastbarFlags = {
    castbarPlayerBackend = "enablePlayerCastbar", castbarTargetBackend = "enableTargetCastbar",
    castbarFocusBackend = "enableFocusCastbar", bossCastbarBackend = "enableBossCastbar", arenaCastbarBackend = "enableArenaCastbar",
}
-- Precise reasons for a profile snapshot that cannot be taken.
local SNAPSHOT_PROBLEMS = {
    number = "profile contains an invalid number",
    value = "profile contains a value that cannot be saved",
    cycle = "profile contains a table that refers to itself",
    limits = "profile exceeds snapshot limits",
}
local CONTEXTS = { party=true, raid=true, arena=true, pvp=true, solo=true, world=true }
local function AddPath(tree,path,first)
    local node=tree
    for i=first,#path do
        if node.terminal then return false end
        node.children=node.children or {}
        node.children[path[i]]=node.children[path[i]] or {}
        node=node.children[path[i]]
    end
    if node.children and next(node.children) then return false end
    node.terminal=true
    return node
end
local function Entries(db)
    local schema = type(db) == "table" and db.profileVariants
    return type(schema) == "table" and type(schema.entries) == "table" and schema.entries or nil
end
local function Entry(db, name)
    for _, entry in ipairs(Entries(db) or {}) do if entry.name == name then return entry end end
end

function Variants.Validate(schema)
    if schema == nil then return nil end
    if type(schema) ~= "table" or getmetatable(schema) ~= nil or schema.version ~= 1 or type(schema.entries) ~= "table"
        or #schema.entries > 16 then return nil, "invalid profile variants" end
    local clean, names, allPaths, hotkeys = { version=1, entries={} }, {}, {}, {}
    for index, entry in ipairs(schema.entries) do
        if type(entry) ~= "table" or getmetatable(entry) ~= nil or type(entry.name) ~= "string" or #entry.name < 1
            or #entry.name > 64 or entry.name:find("[%c]") or names[entry.name] then return nil, "invalid variant name" end
        names[entry.name] = true
        local patch, err = Fields.ValidatePatch(entry.patch or {})
        if patch then patch, err = Fields.TranslatePatch(patch) end
        if not patch then return nil, err end
        for _, field in ipairs(patch) do
            if not AddPath(allPaths,field.path,1) then return nil,"overlapping variant table paths" end
        end
        local input, condition = entry.conditions or {}, {}
        if type(input) ~= "table" or getmetatable(input) ~= nil then return nil, "invalid variant conditions" end
        if input.context ~= nil then
            if not CONTEXTS[input.context] then return nil, "invalid variant context" end
            condition.context = input.context
        end
        if input.dark ~= nil then
            if type(input.dark) ~= "boolean" then return nil, "invalid dark condition" end
            condition.dark = input.dark
        end
        if input.display ~= nil then
            local display = input.display
            if type(display) ~= "table" then return nil, "invalid display condition" end
            condition.display = {}
            for key, value in pairs(display) do
                local bound = key == "minWidth" or key == "maxWidth"
                local ratio = key == "minAspect" or key == "maxAspect"
                if not (bound or ratio) or type(value) ~= "number" or value ~= value
                    or value < 0 or value > (ratio and 8 or 32000) then return nil, "invalid display condition" end
                condition.display[key] = value
            end
            -- Older recordings stored 768 x the aspect ratio as their width in pixels: only the shape says something there.
            local width = display.minWidth
            if width and width == display.maxWidth and display.minAspect and display.maxAspect
                and math.abs(width - 768 * (display.minAspect + display.maxAspect) / 2) < 1 then
                condition.display.minWidth, condition.display.maxWidth = nil, nil
            end
            if (display.minWidth or 0) > (display.maxWidth or 32000)
                or (display.minAspect or 0) > (display.maxAspect or 8) then return nil, "invalid display range" end
        end
        if input.inputMode ~= nil then
            if input.inputMode ~= "gamepad" and input.inputMode ~= "keyboard" then
                return nil, "invalid input mode condition"
            end
            condition.inputMode = input.inputMode
        end
        condition.manual = input.manual == true
        if input.specs ~= nil then
            if type(input.specs) ~= "table" then return nil, "invalid specialization group" end
            condition.specs = {}
            local count = 0
            for id, enabled in pairs(input.specs) do
                if type(id) ~= "string" or not id:match("^%d+$") or #id>6 or enabled ~= true then return nil, "invalid specialization" end
                count=count+1
                if count>32 then return nil, "too many specializations" end
                condition.specs[id]=true
            end
        end
        local hotkey=entry.hotkey
        if hotkey~=nil then
            if type(hotkey)~="number" or hotkey<1 or hotkey>8 or hotkey~=math.floor(hotkey) or hotkeys[hotkey] then
                return nil,"invalid or duplicate variant hotkey"
            end
            hotkeys[hotkey]=true
            condition.manual=true
        end
        clean.entries[index] = { name=entry.name, enabled=entry.enabled ~= false, conditions=condition, patch=patch, hotkey=hotkey }
    end
    for index in pairs(schema.entries) do
        if type(index) ~= "number" or index < 1 or index > #clean.entries or index ~= math.floor(index) then
            return nil, "invalid variant list"
        end
    end
    return clean
end

-- Context values travel as plain arguments so the per-event signature below
-- allocates nothing. The width is in pixels: in UI units every screen is 768 high
-- at scale 1, so those only repeat the aspect ratio.
function Variants.DisplayValues()
    local parent = UIParent
    if not parent then return 0, 0 end
    local width, height = parent:GetWidth(), parent:GetHeight()
    if MSUF.Util.IsSecret(width) or MSUF.Util.IsSecret(height) then return 0, 0 end
    if type(width) ~= "number" or type(height) ~= "number" or height <= 0 then return 0, 0 end
    return tonumber((GetPhysicalScreenSize())) or 0, width / height
end
function Variants.Source(path)
    for _, record in pairs(journal) do
        if record.owner and Fields.Overlaps(record.path, path) then return record.owner end
    end
end
local function MatchValues(entry, location, spec, dark, inputMode)
    if type(entry) ~= "table" or entry.enabled == false then return false end
    local c = type(entry.conditions) == "table" and entry.conditions or NO_CONDITIONS
    if c.display then
        local width, aspect = Variants.DisplayValues()
        local d = c.display
        if width < (d.minWidth or 0) or width > (d.maxWidth or 32000)
            or aspect < (d.minAspect or 0) or aspect > (d.maxAspect or 8) then return false end
    end
    if c.manual and entry.name ~= manual then return false end
    if c.context and c.context ~= location then return false end
    if c.inputMode and c.inputMode ~= inputMode then return false end
    if c.dark ~= nil and c.dark ~= dark then return false end
    if type(c.specs) == "table" and next(c.specs) and not c.specs[tostring(spec or "")] then return false end
    return true
end
local function Matches(entry, context)
    return MatchValues(entry, context.location, context.spec, context.dark, context.inputMode)
end

local function EquipmentVariant(db)
    if db ~= equipmentDB or not equipmentVariant then return end
    local entry = Entry(db, equipmentVariant)
    if entry and entry.enabled ~= false then return entry end
end

local function OrderedMatches(db, entries, context)
    local equipped = EquipmentVariant(db)
    local matches = {}
    for _, entry in ipairs(entries) do
        if entry ~= equipped and Matches(entry, context) then matches[#matches + 1] = entry end
    end
    if equipped then matches[#matches + 1] = equipped end
    return matches
end

-- Capture edits of an overlaid setting back into its owning variant. An ordinary
-- menu slider must never silently overwrite the remembered base value.
local function CaptureEdits(records)
    local schema = activeDB and activeDB.profileVariants
    if type(schema) ~= "table" or schema.version ~= 1 then return end -- an unreadable list stays as it is
    for _, record in pairs(records or journal) do
        local ownerName = record.owner
        if ownerName then
            local value = Fields.Read(activeDB, record.path)
            if not Fields.Equal(value, record.applied) then
                local owner = Entry(activeDB, ownerName)
                if owner then
                    for _, field in ipairs(owner.patch) do
                        if Fields.ID(field.path) == record.id then
                            local copied, valid = Fields.Copy(value)
                            -- The next capture compares with this value: a setting put back to where it began is an edit, too.
                            if valid then field.value, field.remove, record.applied = copied, value == nil, copied end
                            break
                        end
                    end
                end
            end
        end
    end
end

local function MarkPath(path)
    return path[1] == "bars" and path[2] == "resourceMarks"
end

local function MarkTable(path)
    return MarkPath(path) and #path <= 3
end

-- Sync and history track the base row tables, including ones detached by an overlay.
function Variants.BaseMarkRows(db, live)
    if db ~= activeDB then return live end
    local rows
    for _, record in pairs(journal) do
        if MarkTable(record.path) then
            local slot = record.path[3]
            if not slot then return record.markBase end
            if not rows then
                rows = {}
                for index, row in pairs(live or NO_ENTRIES) do rows[index] = row end
            end
            rows[slot] = record.markBase
        end
    end
    return rows or live
end

local function RestoreInto(db, records)
    local created={}
    for _, record in pairs(records or journal) do
        local base = db == activeDB and record.markBase or Fields.CopySnapshot(record.base)
        Fields.Write(db, record.path, base)
        for _,path in ipairs(record.created) do created[#created+1]=path end
    end
    table.sort(created,function(a,b) return #a>#b end)
    for _,path in ipairs(created) do
        local value=Fields.Read(db,path)
        if type(value)=="table" and next(value)==nil then Fields.Write(db,path,nil) end
    end
end

function Variants.Restore(capture)
    if not activeDB then return end
    if capture ~= false then CaptureEdits() end
    RestoreInto(activeDB)
    journal, activeDB, activeMatches = {}, nil, nil
end

-- Explicit module resets discard both saved overrides and remembered overlay
-- bases. The caller replaces every root owned by this module immediately after.
function Variants.ClearModuleOverrides(db, module)
    if db == activeDB then
        for id, record in pairs(journal) do
            if Fields.RootModules[record.path[1]] == module then journal[id] = nil end
        end
    end
    for _, entry in ipairs(Entries(db) or NO_ENTRIES) do
        local patch = entry.patch
        for i = #patch, 1, -1 do
            if Fields.RootModules[patch[i].path[1]] == module then table.remove(patch, i) end
        end
    end
end

local function MarkSlot(path)
    if path[1] == "bars" and path[2] == "resourceMarks" and type(path[3]) == "number" then return path[3] end
end

-- A variant can own the entire list, a whole row, or individual fields of a new row.
local function MarkOverlay(index)
    local affected, creator, writers = false
    for _, record in pairs(journal) do
        local path = record.path
        if path[1] == "bars" and path[2] == "resourceMarks" then
            if #path == 2 then return true, record.owner, true end
            if type(path[3]) == "number" and path[3] >= index then affected = true end
            if path[3] == index then
                if #path == 3 then return true, record.owner end
                creator = creator or record.markCreator
                if record.applied ~= nil then
                    writers = writers or {}
                    writers[record.owner] = true
                end
            end
        end
    end
    -- The first surviving writer in application order owns the added row.
    -- If every field was reset, only the creator's empty table remains.
    if creator and writers then
        for _, entry in ipairs(activeMatches) do
            if writers[entry.name] then return true, entry.name end
        end
    end
    return affected, creator
end

-- A whole row is a mark the variant adds itself. Edits of a base mark are single fields, a hidden one is a reset.
function Variants.IsOwnMark(field)
    return #field.path == 3 and MarkSlot(field.path) ~= nil and type(field.value) == "table"
end

-- Without an owner the base mark itself goes: a variant's own mark on its slot stays.
local function RemoveMarkPaths(entries, index, owner)
    for _, entry in ipairs(entries) do
        if not owner or entry.name == owner then
            local patch, count = entry.patch or NO_ENTRIES, 0
            for i, field in ipairs(patch) do
                local slot = MarkSlot(field.path)
                if slot ~= index or (not owner and Variants.IsOwnMark(field)) then
                    if not owner and slot and slot > index then field.path[3] = slot - 1 end
                    count = count + 1
                    if count ~= i then patch[count] = field end
                end
            end
            for i = #patch, count + 1, -1 do patch[i] = nil end
        end
    end
end

-- Check compatibility as in ValidateForProfile and whether a base value would be covered.
local function FitsMarkBase(field, row)
    for i = 4, #field.path do
        if row == nil then return true end
        if type(row) ~= "table" then return false end
        row = row[field.path[i]]
    end
    return row == nil or field.value == nil or type(row) == type(field.value), row ~= nil
end

-- A whole-row mask keeps its slot. A child reset reserves only its path.
local function HoldsMarkSlot(field)
    return #field.path == 3 or not field.remove
end

local function PatchFieldBefore(a, b)
    return Fields.ID(a.path) < Fields.ID(b.path)
end

-- A variant's own mark stands behind the base marks. Its later whole rows make room. A slot with single
-- fields of any variant is no place for it: a whole row there would get the variant list rejected.
local function MoveMarkBehind(rows, entries, entry, field)
    local slot = 0
    for index in pairs(rows) do
        if type(index) == "number" and index > slot then slot = index end
    end
    while field do
        slot = slot + 1
        local free, displaced = true
        for _, other in ipairs(entries) do
            for _, candidate in ipairs(other.patch or NO_ENTRIES) do
                if MarkSlot(candidate.path) == slot then
                    if #candidate.path > 3 then free = false
                    elseif other == entry and candidate ~= field then displaced = candidate end
                end
            end
        end
        if free then field.path[3], field = slot, displaced end
    end
    table.sort(entry.patch, PatchFieldBefore)
end

-- Marks of one variant come with the later slot first, so they keep their order.
function Variants.MoveMarksBehind(rows, entries, marks)
    -- In a sync the other rows have moved already. A mark still waiting must not hold one of their slots.
    for _, mark in ipairs(marks) do mark.field.path[3] = 0 end
    for _, mark in ipairs(marks) do MoveMarkBehind(rows, entries, mark.entry, mark.field) end
end

local function ShiftAddedMarkTail(entries, index, last, wholeRowOwner, active)
    if index == last then return end
    local base = activeDB.bars and activeDB.bars.resourceMarks
    if wholeRowOwner and #activeMatches > 1 then
        local owned, occupied = {}, {}
        for _, entry in ipairs(activeMatches) do
            for _, field in ipairs(entry.patch) do
                local slot = MarkSlot(field.path)
                if slot and slot >= index and slot <= last then
                    if entry.name ~= wholeRowOwner then
                        if HoldsMarkSlot(field) then occupied[slot] = true end
                    elseif #field.path == 3 and type(field.value) == "table" and not (base and base[slot]) then
                        owned[slot] = field.path
                    end
                end
            end
        end
        -- Only while another active row remains does the owner's sequence move alone.
        while occupied[index] and owned[index + 1] do
            owned[index + 1][3] = index
            index = index + 1
        end
        if index == last or occupied[index] then return end
    end
    -- Project patch suffixes onto their destination before moving the shared tail.
    -- Equal paths may alternate across variants. Prefixes and duplicates in one patch cannot.
    -- A remaining child reset can reserve a path even when every variant is active.
    local targets = (#activeMatches < #entries or not wholeRowOwner) and {}
    local resets, heldThrough
    for _, entry in ipairs(targets and entries or NO_ENTRIES) do
        local order, run = active[entry]
        for _, field in ipairs(entry.patch) do
            local slot = MarkSlot(field.path)
            if slot == index and order and HoldsMarkSlot(field) then return end
            if slot and slot >= index and slot <= last then
                -- An inactive variant keeps its own consecutive rows starting at the gap.
                if not order and (slot == index or (run and slot == run + 1
                    and #field.path == 3 and type(field.value) == "table")) then
                    run = slot
                end
                local moving = slot > index and slot ~= run and (order or (base and base[slot]))
                local dest = moving and slot - 1 or slot
                if dest >= index and dest < last then
                    targets[dest] = targets[dest] or {}
                    local node = AddPath(targets[dest], field.path, 4)
                    if not node or node[entry] then
                        last = dest
                    else
                        node[entry] = true
                        if not moving then
                            local fits, present = FitsMarkBase(field, base and base[dest + 1])
                            if not fits then last = dest end
                            if order then
                                resets = resets or {}
                                resets[node] = math.max(resets[node] or 0, order)
                                if present and not node.writer then node.writer = 0 end
                            end
                        elseif dest == index and order and order > (node.writer or 0) then
                            node.writer, node.remove = order, field.remove
                        end
                    end
                end
            end
        end
        if run and run > index then
            heldThrough = heldThrough or {}
            heldThrough[entry] = run
        end
    end
    if index == last then return end
    -- The base writes first. A destination reset may not erase the last visible source value.
    if resets then
        for node, order in pairs(resets) do
            if node.writer and not node.remove and order > node.writer then return end
        end
    end
    -- Only a merge with stationary fields can break the order from ValidatePatch.
    for _, entry in ipairs(entries) do
        local stationary, reorder
        local after = heldThrough and heldThrough[entry] or index
        for _, field in ipairs(entry.patch) do
            local slot = MarkSlot(field.path)
            if slot and slot > after and slot <= last and (active[entry] or (base and base[slot])) then
                field.path[3] = slot - 1
                if stationary and stationary.path[3] == slot - 1 and PatchFieldBefore(field, stationary) then
                    reorder = true
                end
                stationary = nil
            elseif slot then
                stationary = field
            end
        end
        if reorder then table.sort(entry.patch, PatchFieldBefore) end
    end
    if base then
        for slot = index + 1, last do base[slot - 1] = base[slot] end
        base[last] = nil
    end
end

-- Split a successor only where a reserved branch requires finer paths.
-- Existing alternatives may share a leaf. Never claim a new reserved leaf.
local function AddMarkFields(fields, path, row, reserved, owned, limit)
    for key, value in pairs(row) do
        path[#path + 1] = key
        local branch = reserved.children[key]
        if branch and branch.children then
            if type(value) ~= "table" or not next(value) then return end
            if not AddMarkFields(fields, path, value, branch, owned, limit) then return end
        else
            if branch and not owned[Fields.ID(path)] then return end
            if #fields >= limit then return end
            fields[#fields + 1] = { path = Fields.Copy(path), value = value }
        end
        path[#path] = nil
    end
    return true
end

local function ReuseMarkFields(entries, index, owner, active)
    local current = Entry(activeDB, owner)
    local owned, patch, row, at = {}, {}
    for _, field in ipairs(current.patch) do
        local slot = MarkSlot(field.path)
        if slot == index then
            if #field.path == 3 then return end
            at = at or #patch + 1
            owned[Fields.ID(field.path)] = true
        elseif slot == index + 1 and #field.path == 3 then
            row = field.value
        else
            patch[#patch + 1] = field
        end
    end
    if not at or type(row) ~= "table" or not next(row) then return end

    local reserved = {}
    for _, entry in ipairs(entries) do
        if entry ~= current then
            for _, field in ipairs(entry.patch) do
                local slot = MarkSlot(field.path)
                -- An inactive alternative contributes nothing to the successor being split.
                if slot == index + 1 and active[entry] then return end
                if slot == index then
                    local order = active[entry]
                    if order and HoldsMarkSlot(field) then return end
                    -- A later reset would erase even a field both variants already share.
                    if order and order > active[current] then owned[Fields.ID(field.path)] = nil end
                    if not AddPath(reserved, field.path, 4) then return end
                end
            end
        end
    end
    if not reserved.children then return end

    -- Build from the successor alone, so obsolete fields leave no resets or empty parents.
    local fields, path = {}, { "bars", "resourceMarks", index }
    if not AddMarkFields(fields, path, row, reserved, owned, 512 - #patch) then return end
    local clean = Fields.ValidatePatch(fields)
    if not clean then return end
    -- Keep all other fields and their journal references in the original order.
    for i = #patch, at, -1 do patch[i + #clean] = patch[i] end
    for i, field in ipairs(clean) do patch[at + i - 1] = field end
    current.patch = patch
    return true
end

-- A variant recorded before the profile had a list owns the whole one. Its rows are marks of its own, too.
local function SplitMarkLists(entries, rows)
    local split = {}
    for _, entry in ipairs(entries) do
        for index, list in ipairs(entry.patch) do
            if MarkPath(list.path) and #list.path == 2 then
                local patch = {}
                for i, field in ipairs(entry.patch) do
                    if i ~= index then patch[#patch + 1] = field end
                end
                local value = list.remove and (rows or NO_ENTRIES) or list.value
                if type(value) ~= "table" then return false end
                for slot, row in pairs(value) do
                    if type(row) ~= "table" then return false end
                    patch[#patch + 1] = { path = { "bars", "resourceMarks", slot }, remove = list.remove,
                        value = not list.remove and row or nil }
                end
                split[entry] = Fields.ValidatePatch(patch)
                if not split[entry] then return false end
            end
        end
    end
    for entry, patch in pairs(split) do entry.patch = patch end
    return true
end

-- Profile marks stand in front of the marks a variant adds, so neither covers the other. Earlier versions let them share
-- a slot. False leaves a list as it is that cannot be told apart.
function Variants.SeparateMarks(entries, rows)
    if not SplitMarkLists(entries, rows) then return false end
    local covering = {}
    for _, entry in ipairs(entries) do
        for i = #entry.patch, 1, -1 do
            local field = entry.patch[i]
            if Variants.IsOwnMark(field) and rows and rows[field.path[3]] then
                covering[#covering + 1] = { entry = entry, field = field }
            end
        end
    end
    if covering[1] then Variants.MoveMarksBehind(rows, entries, covering) end
    return true
end

-- What the variants hold on this slot: whole rows and hides, and whether one of them has single fields there.
local function MarksOnSlot(entries, slot)
    local whole, single = {}, false
    for _, entry in ipairs(entries) do
        for _, field in ipairs(entry.patch) do
            if MarkSlot(field.path) == slot then
                if #field.path == 3 then whole[#whole + 1] = { entry = entry, field = field } else single = true end
            end
        end
    end
    return whole, single
end

-- The new mark takes the first slot without a profile mark, or the one of a mark a variant hides: a list ends for the
-- reader at a hole. No field recorded for another mark may apply to the new one.
local function PlaceBaseMark(rows, entries, row)
    local slot = 1
    local whole, single = MarksOnSlot(entries, slot)
    while rows[slot] and not whole[1] do
        slot = slot + 1
        whole, single = MarksOnSlot(entries, slot)
    end
    if rows[slot] or single then
        -- Everything from here on moves together, so no two paths can meet.
        local tail = {}
        for index, other in pairs(rows) do
            if type(index) == "number" and index >= slot then tail[index + 1], rows[index] = other, nil end
        end
        for index, other in pairs(tail) do rows[index] = other end
        for _, entry in ipairs(entries) do
            for _, field in ipairs(entry.patch) do
                local other = MarkSlot(field.path)
                if other and other >= slot then field.path[3] = other + 1 end
            end
        end
        whole = NO_ENTRIES
    end
    rows[slot] = row
    Variants.MoveMarksBehind(rows, entries, whole)
    return slot
end

-- An inactive variant can leave a hole even with an empty journal.
local function RemoveBaseMark(rows, entries, index)
    local tail = {}
    for slot, row in pairs(rows) do
        if type(slot) == "number" and slot > index then tail[slot - 1], rows[slot] = row, nil end
    end
    rows[index] = nil
    for slot, row in pairs(tail) do rows[slot] = row end
    local covering = {}
    for _, entry in ipairs(entries) do
        for _, field in ipairs(entry.patch or NO_ENTRIES) do
            if MarkSlot(field.path) == index and Variants.IsOwnMark(field) then
                covering[#covering + 1] = { entry = entry, field = field }
            end
        end
    end
    RemoveMarkPaths(entries, index)
    Variants.MoveMarksBehind(rows, entries, covering)
end

-- One row may combine owners or conceal an earlier write to the same path.
local function RemoveOverlayMark(rows, entries, index, owner)
    local marks, hidden, wholeRowOwner, successor = {}
    for id, record in pairs(journal) do
        local slot = MarkSlot(record.path)
        if slot then
            marks[id], journal[id] = record, nil
            if #record.path == 3 then
                if slot == index then
                    wholeRowOwner = owner
                elseif slot == index + 1 and record.owner == owner and record.base == nil then
                    successor = true
                elseif slot > index and record.base ~= nil and not rows[slot] then
                    hidden = hidden or {}
                    hidden[slot] = true
                end
            end
        end
    end
    -- A hidden base row belongs to the same sequence. A real hole still ends it.
    local last = index
    while rows[last + 1] or (hidden and hidden[last + 1]) do last = last + 1 end
    CaptureEdits(marks)
    RestoreInto(activeDB, marks)
    local base = activeDB.bars and activeDB.bars.resourceMarks
    -- An edit outside the overlay may have added base fields since Resolve.
    local hasBase = base and base[index] ~= nil
    if hasBase and not wholeRowOwner then
        RemoveBaseMark(base, entries, index)
    elseif hasBase or index == last then
        -- No tail shift when an underlying row still occupies the slot.
        RemoveMarkPaths(entries, index, owner)
    else
        local active = {}
        for order, entry in ipairs(activeMatches) do active[entry] = order end
        if #entries > 1 and not wholeRowOwner and successor and ReuseMarkFields(entries, index, owner, active) then
            index, wholeRowOwner = index + 1, owner
        else
            RemoveMarkPaths(entries, index, owner)
        end
        ShiftAddedMarkTail(entries, index, last, wholeRowOwner, active)
    end
    ApplyMatches(activeDB, activeMatches, true)
end

-- Resolve shares paths with the patch. Detach moved records before its indices change.
local function ShiftMarkJournal(index)
    local moved = {}
    for id, record in pairs(journal) do
        local slot = MarkSlot(record.path)
        if slot and slot >= index then
            journal[id] = nil
            if slot > index then
                local path = Fields.Copy(record.path)
                path[3] = slot - 1
                record.path, record.id = path, Fields.ID(path)
                for _, prefix in ipairs(record.created) do
                    if #prefix >= 3 then prefix[3] = slot - 1 end
                end
                moved[record.id] = record
            end
        end
    end
    for id, record in pairs(moved) do journal[id] = record end
end

-- A rejected list stays as it is. Only the base rows change.
local function MarkEntries(db)
    local entries = Entries(db)
    if entries and entries[1] and db.profileVariants.version == 1 and not Variants.IsRecording()
        and (db == activeDB or Variants.Validate(db.profileVariants)) then return entries end
end

-- Lift the marks of the active variants, separate the saved ones from the base rows and add a new base row, if any.
local function ChangeBaseMarks(db, entries, row)
    if db == activeDB then
        local marks = {}
        for id, record in pairs(journal) do
            if MarkPath(record.path) then marks[id], journal[id] = record, nil end
        end
        CaptureEdits(marks)
        RestoreInto(db, marks)
    end
    local slot
    local separate = Variants.SeparateMarks(entries, db.bars and db.bars.resourceMarks)
    if separate and row then
        if not (db.bars and db.bars.resourceMarks) then Fields.Write(db, { "bars", "resourceMarks" }, {}) end
        slot = PlaceBaseMark(db.bars.resourceMarks, entries, row)
    end
    if db == activeDB then ApplyMatches(db, activeMatches, true) end
    return slot
end

function Variants.AddResourceMark(bars, row)
    local entries = MarkEntries(MSUF_DB)
    local slot = entries and ChangeBaseMarks(MSUF_DB, entries, row)
    if slot then return slot end
    local rows = bars.resourceMarks or {}
    bars.resourceMarks, slot = rows, 1
    while rows[slot] do slot = slot + 1 end
    rows[slot] = row
    return slot
end

-- A recording compares single fields of the base row and the row on its slot, so they have to be the same mark.
function Variants.SeparateSavedMarks(db)
    local entries = MarkEntries(db)
    if entries then ChangeBaseMarks(db, entries) end
end

function Variants.RemoveResourceMark(rows, index)
    local db = MSUF_DB
    local entries = MarkEntries(db)
    if not entries then
        table.remove(rows, index)
        return
    end
    local affected, owner, wholeList
    if db == activeDB then affected, owner, wholeList = MarkOverlay(index) end
    if wholeList then
        table.remove(rows, index)
        CaptureEdits()
    elseif owner then
        RemoveOverlayMark(rows, entries, index, owner)
    else
        if affected then ShiftMarkJournal(index) end
        RemoveBaseMark(rows, entries, index)
    end
end

-- Backend.Get also writes the legacy switch. Save its base without claiming it as a patch.
local function RememberCastbarFlag(db, key)
    local path = { "general", key }
    local id = Fields.ID(path)
    if journal[id] then return true end
    local base, valid = Fields.CopySnapshot(Fields.Read(db, path))
    if not valid then return false end
    journal[id] = { id = id, path = path, base = base, created = NO_ENTRIES }
    return true
end

function Variants.Resolve(db, context)
    Variants.Restore()
    if type(db) ~= "table" or db.profileVariants == nil then return false end
    local schema, err = Variants.Validate(db.profileVariants)
    if not schema then return false, err end
    db.profileVariants = schema
    local entries = schema.entries
    if not entries or #entries == 0 then return false end
    activeDB = db
    context = context or Variants.Context(db)
    activeMatches = OrderedMatches(db, entries, context)
    return ApplyMatches(db, activeMatches)
end

ApplyMatches = function(db, matches, marksOnly)
    local applied = false
    for _, entry in ipairs(matches) do
        for _, field in ipairs(entry.patch) do
            if (not marksOnly or MarkPath(field.path)) and (not Fields.ExternalAvailable or Fields.ExternalAvailable(db,field.path)) then
                local id = Fields.ID(field.path)
                local record = journal[id]
                if not record then
                    local original = Fields.Read(db, field.path)
                    local base,valid=Fields.CopySnapshot(original)
                    if not valid then Variants.Restore(false)
                        return false,"setting base exceeds copy limits" end
                    record = { id=id, path=field.path, base=base, created={} }
                    if MarkTable(field.path) and type(original) == "table" then record.markBase = original end
                    local prefix={}
                    for i=1,#field.path-1 do
                        prefix[i]=field.path[i]
                        local parent=Fields.Read(db,prefix)
                        if parent~=nil and type(parent)~="table" then
                            Variants.Restore(false)
                            return false,"setting parent is not a table"
                        end
                        if parent==nil then record.created[#record.created+1]=Fields.Copy(prefix) end
                    end
                    journal[id] = record
                    local path = field.path
                    local flag = path[1] == "general" and #path == 2 and Variants.CastbarFlags[path[2]]
                    if flag and not RememberCastbarFlag(db, flag) then
                        Variants.Restore(false)
                        return false, "setting base exceeds copy limits"
                    end
                end
                local value=Fields.Copy(field.value)
                if field.remove then value=nil end
                if Fields.CheckExternal then
                    local valid
                    value,valid=Fields.CheckExternal(field.path,value,field.remove)
                    if not valid then Variants.Restore(false)
                        return false,"invalid setting value" end
                end
                if record.base~=nil and value~=nil and type(record.base)~=type(value) then
                    Variants.Restore(false)
                    return false,"invalid setting value"
                end
                -- A missing prefix recorded on a reset is not proof of creation.
                -- A later writer may reuse this record after a sibling created the row.
                if value ~= nil and #record.created > 0 and #field.path > 3 and MarkSlot(field.path) then
                    local rows = db.bars and db.bars.resourceMarks
                    if not rows or rows[field.path[3]] == nil then record.markCreator = entry.name end
                end
                Fields.Write(db,field.path,value)
                record.applied, record.owner = Fields.Copy(value), entry.name
                applied = true
            end
        end
    end
    return applied
end

local GetPlayerSpecID
function Variants.ContextValues(db)
    local _, location = IsInInstance()
    if not CONTEXTS[location] then location=IsInGroup() and "world" or "solo" end
    GetPlayerSpecID = GetPlayerSpecID or MSUF.Require("MSUF_GetPlayerSpecID", "State/MSUF_ProfileVariants.lua")
    local spec=GetPlayerSpecID()
    local dark=type(db.general)=="table" and db.general.darkMode == true
    local record=db==activeDB and journal[DARK_ID]
    if record then dark=record.base==true end
    return location, spec, dark
end
local function InputMode()
    local client, input = MSUF.Client, InputUtil
    if not (client and client.IsForever and input and input.IsGamepadUIEnabled) then return nil end
    local active = input.IsGamepadUIEnabled()
    if MSUF.Util.IsSecret(active) or type(active) ~= "boolean" then return nil end
    return active and "gamepad" or "keyboard"
end

function Variants.Context(db)
    local location, spec, dark = Variants.ContextValues(db)
    local _, _, _, input = Variants.ConditionKinds(db)
    return { location=location, spec=spec, dark=dark, inputMode=input and InputMode() or nil }
end
-- OrderedMatches applies the equipped entry last. Store its index above the 16 membership bits.
function Variants.MatchSignature(db)
    local entries = Entries(db)
    if not entries then return 0 end
    local location, spec, dark = Variants.ContextValues(db)
    local equipped = EquipmentVariant(db)
    local signature, bit, inputMode = 0, 1, nil
    for i = 1, #entries do
        local entry = entries[i]
        local condition = inputMode == nil and type(entry) == "table" and entry.conditions
        if type(condition) == "table" and condition.inputMode then inputMode = InputMode() or false end
        if entry == equipped then signature = signature + bit + i * 65536
        elseif MatchValues(entry, location, spec, dark, inputMode) then signature = signature + bit end
        bit = bit * 2
    end
    return signature
end
-- Whether any entry depends on the location or the specialization: only
-- those conditions need game events.
function Variants.ConditionKinds(db)
    local location, spec, display, input = false, false, false, false
    for _, entry in ipairs(Entries(db) or NO_ENTRIES) do
        local c = type(entry) == "table" and entry.conditions
        if type(c) == "table" then
            if c.context ~= nil then location = true end
            if c.display ~= nil then display = true end
            if c.inputMode ~= nil then input = true end
            if type(c.specs) == "table" and next(c.specs) then spec = true end
        end
    end
    return location, spec, display, input
end

-- Project one external base into a caller-owned deep copy. The journal stays
-- private; Suite need not copy the whole Core or recapture its own store.
-- Only already validated journal values are copied, under snapshot bounds.
function Variants.ProjectBaseRoot(db, root, copy)
    if type(db) ~= "table" or type(root) ~= "string" or not Fields.IsExternal(root)
        or type(copy) ~= "table" or getmetatable(copy) ~= nil
        or copy == Fields.ProfileRoot(db, root, false) then return false end
    if db ~= activeDB then return true end
    CaptureEdits()
    local target, created = { [root] = copy }, {}
    local budget = { count = 0, limit = 131072, maxDepth = 32, bytes = 0, maxBytes = 8388608 }
    for _, record in pairs(journal) do
        if record.path[1] == root then
            local value, valid = Fields.CopySnapshot(record.base, budget)
            if not valid then return false end
            Fields.Write(target, record.path, value)
            for _, path in ipairs(record.created) do created[#created + 1] = path end
        end
    end
    table.sort(created, function(a, b) return #a > #b end)
    for _, path in ipairs(created) do
        local value = Fields.Read(target, path)
        if type(value) == "table" and next(value) == nil then Fields.Write(target, path, nil) end
    end
    return true
end

-- Snapshots export the base even while the live table carries active overrides.
-- Do not add a setting to partial exports that did not include it in the first place.
function Variants.BaseSnapshot(db, include, excluded)
    -- A complete trusted profile includes the schema/entry/path wrappers around
    -- already validated bounded values; their nesting is not value nesting.
    local budget={count=0,limit=131072,maxDepth=32,bytes=0,maxBytes=8388608}
    local capture, external = Fields.CaptureExternal
    if db == activeDB then
        CaptureEdits()
    elseif db ~= MSUF_DB and capture then
        -- Opening an inactive provider can migrate this profile's own variants.
        external = {}
        if not capture(db,external,budget,excluded) then return nil, "an add-on part of the profile could not be copied" end
    end
    local copy, valid, problem = Fields.CopySnapshot(db,budget)
    if not valid then return nil, SNAPSHOT_PROBLEMS[problem] or "profile exceeds snapshot limits" end
    if external then
        for root, value in pairs(external) do copy[root] = value end
    elseif capture and not capture(db,copy,budget,excluded) then
        return nil, "an add-on part of the profile could not be copied"
    end
    if db == activeDB then RestoreInto(copy) end
    if excluded then
        for root in pairs(excluded) do copy[root] = nil end
    end
    if include == false then copy.profileVariants=nil end
    return copy
end

-- The overlay journal of the active profile, read-only, for the menu's diff
-- history view of the base profile (MSUF_Menu2_Bindings_History.lua). Overlay
-- edits are captured first, as BaseSnapshot does.
function Variants.BaseJournal(db)
    if db ~= activeDB then return nil end
    CaptureEdits()
    return journal
end

-- Reject incompatible values before replacing metadata or staging an import.
-- The base snapshot avoids comparing a new patch with a temporary live overlay.
function Variants.ValidateForProfile(db,schema)
    if db==activeDB then CaptureEdits() end -- schema can be the saved list itself: its copy needs the live edits
    local clean,why=Variants.Validate(schema)
    if schema==nil or not clean then return clean,why end
    local base
    base,why=Variants.BaseSnapshot(db,true)
    if not base then return nil,why end
    for _,entry in ipairs(clean.entries) do
        for _,field in ipairs(entry.patch) do
            local parent=base
            for i=1,#field.path-1 do
                parent=type(parent)=="table" and parent[field.path[i]] or nil
                if parent~=nil and type(parent)~="table" then return nil,"setting parent is not a table" end
            end
            local value,valid=field.value,true
            if Fields.CheckExternal then value,valid=Fields.CheckExternal(field.path,value,field.remove) end
            if not valid then return nil,"invalid setting value" end
            local original=Fields.Read(base,field.path)
            if original~=nil and value~=nil and type(original)~=type(value) then return nil,"invalid setting value" end
            if not field.remove then field.value=Fields.Copy(value) end
        end
    end
    return clean
end

-- db limits the answer to that profile: only the active one carries an overlay.
function Variants.HasExternalOverlay(root, db)
    if db ~= nil and db ~= activeDB then return false end
    for _,record in pairs(journal) do if record.path[1]==root then return true end end
    return false
end

-- Unit frames a saved variant switches on or off (a patch on <unit>.enabled),
-- by profile root. The Factory asks before it detaches a frame that is off:
-- such a frame stays attached and hidden, so the variant brings it back live.
-- While a variant is being recorded any unit frame may become one. Cached per
-- schema table: every save, import or Resolve installs a new one.
local switchSchema, switchRoots = nil, {}
function Variants.SwitchesUnitFrame(root)
    if Variants.IsRecording and Variants.IsRecording() then return true end
    local db = MSUF_DB
    local schema = type(db) == "table" and db.profileVariants or nil
    if type(schema) ~= "table" then return false end
    if schema ~= switchSchema then
        switchSchema = schema
        for key in pairs(switchRoots) do switchRoots[key] = nil end
        for _, entry in ipairs(type(schema.entries) == "table" and schema.entries or NO_ENTRIES) do
            local fields = type(entry) == "table" and type(entry.patch) == "table" and entry.patch or NO_ENTRIES
            for _, field in ipairs(fields) do
                local unit = type(field) == "table" and Fields.UnitSwitchRoot(field.path)
                if unit then switchRoots[unit] = true end
            end
        end
    end
    return switchRoots[root] == true
end

-- A refused profile switch restores the selection without toggling it or applying twice.
function Variants.GetSelection()
    return manual, equipmentVariant
end

function Variants.ExchangeSelection(selected, equipped)
    local previous, previousEquipment = Variants.GetSelection()
    manual, equipmentVariant, equipmentDB = selected, equipped, equipped and MSUF_DB
    return previous, previousEquipment
end

function Variants.SetManual(name)
    if name ~= nil and not Entry(MSUF_DB,name) then return false end
    if manual == name then name = nil end
    Variants.ExchangeSelection(name)
    return true
end

-- An explicit equipment choice wins overlapping patches for this profile.
-- Clearing it resumes the normal conditions without changing the saved schema.
function Variants.ApplyEquipmentVariant(name)
    if MSUF.Util.InCombat() then return false, "combat" end
    if Variants.IsRecording() then return false, "finish editing the variant first" end
    local db = MSUF_DB
    local entry = name and Entry(db, name)
    if name and (not entry or entry.enabled == false) then return false, "unknown profile variant" end
    if equipmentVariant == name and (not name or equipmentDB == db) then return true end
    if name then manual = nil end
    equipmentDB, equipmentVariant = name and db, name
    Variants.RequestApply("PROFILE_VARIANT_EQUIPMENT", true)
    return true
end
function Variants.GetManual() return manual end
function Variants.Find(db,name) return Entry(db,name) end
function Variants.IsMaterialized(db) return activeDB == db and next(journal) ~= nil end
