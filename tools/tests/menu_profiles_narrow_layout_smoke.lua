-- menu_profiles_narrow_layout_smoke.lua <repoRoot> <flavor>
--
-- The Profiles page picks its layout from the content width when it is built: the hero row or stack, one to three
-- management cards, the specialization and import columns. The window kept one built page for every width, so
-- narrowing the window left the wide layout in a smaller frame: the hero buttons drew over the status pills and the
-- Create card ran past the edge. Built on the client's real menu at the regular, the 1059 wide and the smallest
-- window; the page is built wide first and the window reuses or replaces it afterwards, as in the game.
-- Plain Lua 5.1, repo root and flavor as arguments.

local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "home" })
local M = mw.M

-- The window's content width is its width minus the 200 wide rail and the 32 gutter.
local contentWidth = 1700 - 232
M.GetContentMetrics = function() return contentWidth, 900 end

local function Fraction(point, low, high)
    if point:find(low) then return 0 end
    if point:find(high) then return 1 end
    return 0.5
end

-- The stub frames keep their anchors and sizes but have no layout engine: resolve them to page coordinates
-- (x to the right, y up, the page's top left corner is 0, 0). A text takes the room of its string, at most its width.
local function Resolver(wrapper)
    local cache = {}
    local function Rect(frame)
        if frame == wrapper then return { left = 0, right = wrapper:GetWidth(), top = 0, bottom = -wrapper:GetHeight() } end
        if cache[frame] then return cache[frame] end
        local width, height = frame:GetWidth(), frame:GetHeight()
        if frame:GetObjectType() == "FontString" then
            width, height = math.min(width or math.huge, frame:GetStringWidth()), frame:GetStringHeight()
        end
        width, height = width or 0, height or 0
        local rect = {}
        cache[frame] = rect
        for i = 1, frame:GetNumPoints() do
            local point, relative, relativePoint, x, y = frame:GetPoint(i)
            local base = Rect(relative or frame:GetParent())
            local px = base.left + Fraction(relativePoint, "LEFT", "RIGHT") * (base.right - base.left) + x
            local py = base.top - Fraction(relativePoint, "TOP", "BOTTOM") * (base.top - base.bottom) + y
            if point:find("LEFT") then rect.left = px elseif point:find("RIGHT") then rect.right = px else rect.centerX = px end
            if point:find("TOP") then rect.top = py elseif point:find("BOTTOM") then rect.bottom = py else rect.centerY = py end
        end
        if frame.allPoints then
            local base = Rect(type(frame.allPoints) == "table" and frame.allPoints or frame:GetParent())
            rect.left, rect.right, rect.top, rect.bottom = base.left, base.right, base.top, base.bottom
        end
        rect.left = rect.left or (rect.right and rect.right - width) or (rect.centerX and rect.centerX - width / 2) or 0
        rect.right = rect.right or rect.left + width
        rect.top = rect.top or (rect.bottom and rect.bottom + height) or (rect.centerY and rect.centerY + height / 2) or 0
        rect.bottom = rect.bottom or rect.top - height
        return rect
    end
    return Rect
end

-- The kind and the first text a frame shows; a frame without text reads ''.
local function Label(frame)
    local label = ""
    local function Take(text) if label == "" and type(text) == "string" then label = text end end
    if frame.GetText then Take(frame:GetText()) end
    if frame._msuf2Title then Take(frame._msuf2Title:GetText()) end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "FontString" then Take(region:GetText()) end
    end
    return ("%s '%s'"):format(frame:GetObjectType(), label)
end
local function Inside(frame, ancestor)
    while frame do
        if frame == ancestor then return true end
        frame = frame:GetParent()
    end
    return false
end
local function Overlap(a, b)
    return a.left < b.right - 0.5 and b.left < a.right - 0.5 and a.bottom < b.top - 0.5 and b.bottom < a.top - 0.5
end

-- Every visible frame of the page and every visible text, in page order.
local function Collect(wrapper)
    local frames, texts = {}, {}
    local function Walk(frame)
        for _, region in ipairs({ frame:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:IsShown() and (region:GetText() or "") ~= "" then
                texts[#texts + 1] = region
            end
        end
        for _, child in ipairs({ frame:GetChildren() }) do
            if child:IsShown() then
                frames[#frames + 1] = child
                Walk(child)
            end
        end
    end
    Walk(wrapper)
    return frames, texts
end

-- Nothing passes the right edge of the page or of the card it sits in (a section body is no card), and no
-- button or field covers text of its card. The label hit area of a switch spans the label it belongs to.
local function Problems(wrapper)
    local Rect, problems = Resolver(wrapper), {}
    local pageRight = Rect(wrapper).right
    local frames, texts = Collect(wrapper)
    local function IsCard(frame) return frame ~= wrapper and frame._msuf2CollapsibleEntry == nil end
    local function Add(format, ...) problems[#problems + 1] = format:format(...) end
    for _, frame in ipairs(frames) do
        local kind, rect, card = frame:GetObjectType(), Rect(frame), frame:GetParent()
        if (frame:GetWidth() or 0) > 0 and rect.right > pageRight + 0.5 then
            Add("%s passes the right edge of the page by %d", Label(frame), rect.right - pageRight)
        end
        if (kind == "Button" or kind == "EditBox") and IsCard(card) then
            if rect.right > Rect(card).right + 0.5 then
                Add("%s passes the right edge of its card by %d", Label(frame), rect.right - Rect(card).right)
            end
            if not (frame._msuf2SwitchOwner or frame._msuf2ToggleOwner) then
                for _, text in ipairs(texts) do
                    if Inside(text:GetParent(), card) and not Inside(text:GetParent(), frame) and Overlap(rect, Rect(text)) then
                        Add("%s covers the text '%s'", Label(frame), text:GetText())
                    end
                end
            end
        end
    end
    for _, text in ipairs(texts) do
        local card = text:GetParent()
        local right = IsCard(card) and Rect(card).right or pageRight
        if Rect(text).right > right + 0.5 then
            Add("the text '%s' is cut at the right edge by %d", text:GetText(), Rect(text).right - right)
        end
    end
    return problems, frames
end

local function CheckWidth(windowWidth, name)
    contentWidth = windowWidth - 232
    -- The window commits a resize by selecting the page again and then settling the scroll metrics.
    assert(M.SelectPage("profiles"), name .. ": the Profiles page did not open")
    mw:RunTimers()
    local entry = assert(M.cache.profiles, name .. ": no Profiles page")
    for _, body in pairs(entry.sections) do
        body._msuf2CollapsibleEntry.SetOpenImmediate(true)
        M.Widgets.EnsureSectionContent(body)
    end
    mw:RunTimers()
    M.ApplyScrollMetrics()
    local problems, frames = Problems(entry.wrapper)
    if #problems > 0 then
        error(("%s: %s (%d wide window): %s"):format(flavor, name, windowWidth, table.concat(problems, "; ")), 0)
    end
    -- The check would pass on an empty page: the controls the bug hit must have been looked at.
    local seen = {}
    for _, frame in ipairs(frames) do seen[Label(frame)] = true end
    for _, label in ipairs({ "Button 'Switch profile'", "Button 'Import & Export'", "Button 'Create profile'",
        "Button 'Copy current profile'", "EditBox 'New profile name'" }) do
        assert(seen[label], ("%s: %s: %s was not on the page"):format(flavor, name, label))
    end
end

-- The switch of the page tree in `entry` that carries this label.
local function Switch(entry, label)
    local found
    local function Walk(frame)
        for _, child in ipairs({ frame:GetChildren() }) do
            if not found and child.GetChecked and child._msuf2Label and child._msuf2Label:GetText() == label then found = child end
            Walk(child)
        end
    end
    Walk(entry.wrapper)
    return assert(found, flavor .. ": no switch " .. label)
end
local SHARED_SWITCHES = { "Include Blizzard Edit Mode layout", "Include general macros", "Include character macros", "Target" }

CheckWidth(1700, "regular window")
local regular = M.cache.profiles
for _, label in ipairs(SHARED_SWITCHES) do
    assert(not Switch(regular, label):GetChecked(), flavor .. ": " .. label .. " starts on")
end
-- Two widths of the same layout share one page: it fits the narrower one as well, also with the rail unfolded.
for _, step in ipairs({ { 1636, 1446 }, { 1240, 1030 }, { 903, 900 } }) do
    CheckWidth(step[1], "window before narrowing")
    local shared = M.cache.profiles
    CheckWidth(step[2], "window narrowed within one layout")
    assert(M.cache.profiles == shared, flavor .. ": two widths of one layout built two pages")
end
CheckWidth(1700, "regular window")
-- The texts of these pages keep one page for every width.
for _, key in ipairs({ "changelog", "misc" }) do
    local entry, originalHeight, firstText
    for _, windowWidth in ipairs({ 1700, 1100, 1700 }) do
        contentWidth = windowWidth - 232
        assert(M.SelectPage(key), key .. " did not open")
        mw:RunTimers()
        local wrapper = assert(M.cache[M.activeKey], key .. " has no page " .. tostring(M.activeKey)).wrapper
        local Rect, _, texts = Resolver(wrapper), Collect(wrapper)
        if key == "changelog" then
            if not entry then
                entry, firstText = M.cache.changelog, assert(texts[1])
                originalHeight = entry.contentHeight
                local height = firstText:GetStringHeight()
                function firstText:GetStringHeight() return self:GetWidth() < 1000 and height + 60 or height end
            else
                assert(M.cache.changelog == entry, "resizing rebuilt the changelog")
                if windowWidth == 1100 then assert(entry.contentHeight > originalHeight, "wrapped notes did not increase scroll height")
                else assert(entry.contentHeight == originalHeight, "widening left the notes too tall") end
            end
        end
        for _, text in ipairs(texts) do
            local over = Rect(text).right - Rect(wrapper).right
            assert(over <= 0.5, ("%s: %s in a %d wide window cuts '%s' by %d"):format(flavor, key, windowWidth, text:GetText(), over))
        end
    end
end
CheckWidth(1059, "narrow window")
assert(M.cache.profiles ~= regular, flavor .. ": the narrow window kept the page built for the regular one")
-- Switches the narrow page turns on are shared values: the regular page must show them when it comes back.
for _, label in ipairs(SHARED_SWITCHES) do
    local switch = Switch(M.cache.profiles, label)
    switch:SetChecked(true)
    switch:GetScript("OnClick")(switch)
end
assert(M.profileIncludeBlizzardEM == true and M.profileExportUnits.target == true, flavor .. ": the narrow switches did not turn on")
CheckWidth(900, "smallest window")
CheckWidth(1700, "regular window again")
assert(M.cache.profiles == regular, flavor .. ": the regular window did not get its retained page back")
for _, label in ipairs(SHARED_SWITCHES) do
    assert(Switch(regular, label):GetChecked(), flavor .. ": the retained page shows " .. label .. " off while it is on")
end
print(("menu_profiles_narrow_layout_smoke: ok (%s)"):format(flavor))
