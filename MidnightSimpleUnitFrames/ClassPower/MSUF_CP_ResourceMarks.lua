-- User resource marks and threshold colours.
-- Marks sit on an overlay above the bar (and above class resource pips), placed
-- along the bar's own fill axis. Threshold colours come from a native step
-- curve: a restricted percentage is evaluated inside UnitPowerPercent and the
-- resulting colour goes straight to the bar; only plain values reach Lua.
local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "ClassPower/MSUF_CP_ResourceMarks.lua")
MSUF.CPBuilders = MSUF.CPBuilders or {}


-- Costs are an out-of-combat snapshot, never a live usability predicate.
-- The native cost/known-spell providers are audited on Mainline and Forever.
function MSUF.CPBuilders.ResourceMarkCostSupported()
    return MSUF.Client.IsRetail == true
end
local function CostNumber(value)
    return MSUF.Secrets.NotSecret(value) and type(value) == "number" and value == value
        and value > -math.huge and value < math.huge
end
local function CostTable(value)
    return MSUF.Secrets.NotSecret(value) and type(value) == "table"
        and (not canaccesstable or canaccesstable(value))
end
function MSUF.CPBuilders.ResourceMarkSpellID(input)
    if not MSUF.CPBuilders.ResourceMarkCostSupported() or not MSUF.Secrets.NotSecret(input) then return end
    if not C_Spell or not C_Spell.GetSpellInfo or not C_Spell.GetSpellPowerCost
        or not C_SpellBook or not C_SpellBook.IsSpellInSpellBook then return end
    local id = input
    if type(input) == "string" then id = tonumber(input:match("spell:(%d+)")) or tonumber(input) or input end
    if type(id) ~= "number" and type(id) ~= "string" then return end
    if type(id) == "number" and (not CostNumber(id) or id <= 0 or id >= 2147483647 or id % 1 ~= 0) then return end
    if type(id) == "string" and (#id == 0 or #id > 255) then return end
    local info = C_Spell.GetSpellInfo(id)
    if not CostTable(info) or not CostNumber(info.spellID) then return end
    local known = C_SpellBook.IsSpellInSpellBook(info.spellID, Enum.SpellBookSpellBank.Player, true)
    if MSUF.Secrets.NotSecret(known) and known == true then return info.spellID end
end
-- A conditional cost is usable only in its active form. Multiple costs of the
-- same power, restricted fields and ongoing drains have no unambiguous mark.
local function ReadMarkCost(info, power)
    if not CostTable(info) or not CostNumber(info.type) then return nil, true end
    if info.type ~= power then return nil, false end
    local required, present = info.requiredAuraID, info.hasRequiredAura
    if not MSUF.Secrets.NotSecret(required) or not MSUF.Secrets.NotSecret(present) then return nil, true end
    if required ~= nil and (not CostNumber(required) or required < 0) then return nil, true end
    if required and required > 0 and present ~= true then return nil, false end
    local drain = info.costPerSec
    if not MSUF.Secrets.NotSecret(drain) then return nil, true end
    if drain ~= nil and (not CostNumber(drain) or drain ~= 0) then return nil, true end
    local value = info.minCost
    if not MSUF.Secrets.NotSecret(value) then return nil, true end
    if value == nil then value = info.cost end
    if not CostNumber(value) or value < 0 then return nil, true end
    return value, false
end
function MSUF.CPBuilders.ResourceMarkCost(spellID, power)
    if not MSUF.CPBuilders.ResourceMarkCostSupported() or MSUF.Util.InCombat()
        or not CostNumber(power) then return end
    local id = MSUF.CPBuilders.ResourceMarkSpellID(spellID)
    if not id then return end
    if C_Spell.GetOverrideSpell then id = C_Spell.GetOverrideSpell(id) end
    if not CostNumber(id) or id <= 0 or id >= 2147483647 or id % 1 ~= 0 then return end
    local costs = C_Spell.GetSpellPowerCost(id)
    if not CostTable(costs) then return end
    local amount
    for _, info in pairs(costs) do
        local value, unavailable = ReadMarkCost(info, power)
        if unavailable or value ~= nil and amount ~= nil then return end
        if value ~= nil then amount = value end
    end
    return amount
end

-- Class resource pips draw one level above their container and its outline
-- three levels above; marks go over both.
local OVERLAY_LEVEL = 4

-- The native bar outlives a discarded preview. Only the sample view owns its colour callback.
local function SampleColorHook(view, callback)
    view.colorHook = callback
    local ref = setmetatable({ callback }, { __mode = "v" })
    return function(...)
        local paint = ref[1]
        if paint then paint(...) end
    end
end

-- Bound by MSUF.CPBuilders.ResourceMarks: its options table and the state
-- of the one helper the resource-extras lifecycle builds per session.
function MSUF.CPBuilders.ResourceMarks(boundE)
local E
local UnitPower = boundE.UnitPower or UnitPower
local UnitPowerMax = boundE.UnitPowerMax or UnitPowerMax
local UnitPowerType = boundE.UnitPowerType or UnitPowerType
local UnitPowerPercent = boundE.UnitPowerPercent or UnitPowerPercent
local Visibility
if not boundE.sample then Visibility = MSUF.ResourceVisibility end
local views, active, overlays
local events
local SIGNED, STAGGER
local pending, nextManaMark, nextPlayerMark, waitingPower, waitingToken
local staggerView, staggerHost, staggerMax
local classUnit, nextClassMark, waitingClassSpells, classDenominator, sharedToken, resizeQueued
local function Number(v) return E.NotSecret(v) and type(v) == "number" and v == v end

-- The colour of the last threshold rule a plain fraction passes, or nil for
-- the base colour. Compile builds the step curve from the same rules, so both
-- agree for every fraction in [0, 1].
local function RuleColor(view, fraction)
    local rules = view.rules
    for i = #rules, 1, -1 do
        local rule = rules[i]
        if rule.threshold and ((rule.direction == "BELOW" and fraction < rule.fraction)
            or (rule.direction ~= "BELOW" and fraction >= rule.fraction)) then
            return rule.color
        end
    end
end
-- What a view's power reads: a plain fraction, or nil and whether the client
-- restricts it (then only its native curve evaluation may see the value).
local function NativeRead(view)
    local unit, power = view.unit, view.power
    if view.classResource and (power == STAGGER or E.ClassPowerReader) then
        local value, maximum
        if power == STAGGER then
            -- Stagger is no power: its bar runs from 0 to the maximum health.
            maximum = UnitHealthMax("player")
            if not Number(maximum) or maximum <= 0 then return nil, false end
            if view.hasThreshold then value = UnitStagger("player") end
            return Number(value) and value / maximum or nil, false, maximum
        else
            -- Client-owned resources (combo points on the target, vehicles)
            -- are never restricted where a provider exists; skip otherwise.
            value, maximum = E.ClassPowerReader(unit, power), UnitPowerMax(unit, power)
        end
        if Number(value) and Number(maximum) and maximum > 0 then return value / maximum end
        return nil, false
    end
    if view.curve and UnitPowerPercent then
        -- A plain percent evaluates without an allocation; only a restricted
        -- (secret) percent needs the client to evaluate the curve natively.
        local percent = UnitPowerPercent(unit, power, false)
        if Number(percent) then return percent end
        return nil, true, nil, percent
    end
    local value, maximum = UnitPower(unit, power), UnitPowerMax(unit, power)
    if Number(value) and Number(maximum) and maximum > 0 then return value / maximum end
    return nil, false
end
local Read = boundE.Read or NativeRead

local function Write(view, r, g, b)
    view.writing = true
    view.bar:SetStatusBarColor(r, g, b, view.a)
    view.writing = false
end
-- A restricted percentage: the client evaluates the curve, and its colour
-- goes to the bar unread.
local function PaintNative(view, percent)
    local color
    if MSUF.Client.SecretCaps then
        if E.NotSecret(percent) then return end
        color = view.curve:Evaluate(percent)
    else
        color = UnitPowerPercent(view.unit, view.power, false, view.curve)
    end
    if not (color and color.GetRGB) then return end
    view.pr = nil
    Write(view, color:GetRGB())
end
-- Only plain samples reach these rules. An owner write invalidates the last colour, including alpha changes.
local function PaintPlain(view, color)
    local r, g, b
    if color then r, g, b = color[1], color[2], color[3] else r, g, b = view.r, view.g, view.b end
    if view.pr == r and view.pg == g and view.pb == b then return end
    Write(view, r, g, b)
    view.pr, view.pg, view.pb = r, g, b
end
local function Paint(view)
    if not view.enabled or not view.hasThreshold or view.suspended or view.writing then return end
    local fraction, restricted, _, sample = Read(view)
    if fraction then
        if view.classResource or not view.curve then return PaintPlain(view, RuleColor(view, fraction)) end
        -- The curve's sorted points also delimit each plain colour. Reuse the current step until a boundary is crossed.
        local step = view.plainStep
        if view.pr and step and fraction >= step.fraction and fraction < step.limit then return end
        local points = view.points
        local low, high = 1, #points
        while low < high do
            local mid = math.floor((low + high + 1) / 2)
            if fraction < points[mid].fraction then high = mid - 1 else low = mid end
        end
        step = points[low]
        view.plainStep = step
        PaintPlain(view, step.rgb)
    elseif restricted then
        PaintNative(view, sample)
    end
end
-- Every pip of a class resource shares its unit, power and rules (Refresh adds
-- each CLASS rule to every pip), so one read and one rule pass per event serve
-- them all. Pips past the current maximum are hidden; they are painted when
-- they show, by the owner's write (View) or the next event.
local batchUnit, batchPower, batchFraction, batchRestricted, batchColor, batchSample
local function PaintBatched(view)
    if not view.classResource then return Paint(view) end
    local shown = E.CP.currentMax
    if view.index and type(shown) == "number" and view.index > shown then return end
    if not view.enabled or not view.hasThreshold or view.suspended or view.writing then return end
    if batchUnit ~= view.unit or batchPower ~= view.power then
        batchUnit, batchPower = view.unit, view.power
        local maximum
        batchFraction, batchRestricted, maximum, batchSample = Read(view)
        batchColor = batchFraction and RuleColor(view, batchFraction) or nil
    end
    if batchFraction then
        PaintPlain(view, batchColor)
    elseif batchRestricted then
        PaintNative(view, batchSample)
    end
end
local function UpdateCurve(view)
    if not view.curve then return end
    view.curve:ClearPoints()
    for _, point in ipairs(view.points) do
        local rgb = point.rgb
        if rgb then point.color:SetRGBA(rgb[1], rgb[2], rgb[3], view.a)
        else point.color:SetRGBA(view.r, view.g, view.b, view.a) end
        view.curve:AddPoint(point.fraction, point.color)
    end
end
local function Compile(view)
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve) then
        view.curve = nil
        return
    end
    local boundaries = { 0, 1 }
    for _, rule in ipairs(view.rules) do
        if rule.threshold then boundaries[#boundaries + 1] = rule.fraction end
    end
    table.sort(boundaries)
    local curve = view.curve or C_CurveUtil.CreateColorCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    view.points, view.plainStep = {}, nil
    local previous
    for _, fraction in ipairs(boundaries) do
        if not previous or fraction ~= previous.fraction then
            local rgb = RuleColor(view, fraction)
            local r, g, b = view.r, view.g, view.b
            if rgb then r, g, b = rgb[1], rgb[2], rgb[3] end
            if previous then previous.limit = fraction end
            previous = { fraction = fraction, limit = math.huge, rgb = rgb, color = CreateColor(r, g, b, view.a) }
            view.points[#view.points + 1] = previous
        end
    end
    view.curve = curve
    UpdateCurve(view)
end
local function View(bar)
    local view = views[bar]
    if view then return view end
    view = { bar = bar, rules = {} }
    views[bar] = view
    view.r, view.g, view.b, view.a = bar:GetStatusBarColor()
    if not Number(view.r) or not Number(view.g) or not Number(view.b) then view.r, view.g, view.b = 1, 1, 1 end
    if not Number(view.a) then view.a = 1 end
    local function OnColor(_, r, g, b, a)
        if view.writing then return end
        -- The owner painted over the threshold colour.
        view.pr = nil
        if not Number(r) or not Number(g) or not Number(b) then return end
        if not Number(a) then a = 1 end
        if view.r ~= r or view.g ~= g or view.b ~= b or view.a ~= a then
            view.r, view.g, view.b, view.a = r, g, b, a
            if view.enabled and view.hasThreshold then UpdateCurve(view) end
        end
        -- A live Stagger tier write is followed by PaintStagger with the same
        -- sample. Reading here would paint twice, first with the old maximum.
        if view.enabled and (view ~= staggerView or E.sample) then Paint(view) end
    end
    hooksecurefunc(bar, "SetStatusBarColor", E.sample and SampleColorHook(view, OnColor) or OnColor)
    return view
end
local function RestoreColor(view)
    view.pr = nil
    if view.r then Write(view, view.r, view.g, view.b) end
end
local function HideMarks(overlay, from)
    for index = from or 1, #overlay.marks do
        local texture = overlay.marks[index]
        texture:Hide()
        -- A form change in combat shows every mark that still has a rule.
        texture.rule, texture.placed = nil, nil
    end
end
local function Disable()
    events:UnregisterAllEvents()
    pending, nextManaMark = false, nil
    nextPlayerMark, waitingPower, waitingToken = nil, nil, nil
    E.CP.PaintStaggerMarks = nil
    E.CP.RefreshClassMarks, E.CP.RefreshClassMarkMaximum = nil, nil
    classUnit, nextClassMark, resizeQueued = nil, nil, nil
    classDenominator, sharedToken, waitingClassSpells = nil, nil, nil
    staggerView, staggerHost, staggerMax = nil, nil, nil
    for _, view in pairs(views) do
        local wasEnabled = view.enabled
        view.enabled, view.hasThreshold, view.suspended = false, false, nil
        view.pr = nil
        if wasEnabled then RestoreColor(view) end
    end
    for _, overlay in pairs(overlays) do
        overlay.used = nil
        HideMarks(overlay)
    end
    wipe(active)
end
-- One overlay per host, above its pips; a host resize moves the marks, so
-- the lifecycle owner refreshes them (out of combat).
local function Overlay(host)
    local overlay = overlays[host]
    if not overlay then
        overlay = PixelLayoutRegion(CreateFrame("Frame", nil, host))
        overlay:SetAllPoints(host)
        if overlay.EnableMouse then overlay:EnableMouse(false) end
        overlay.marks = {}
        if host == E.CP.druidVisual then
            -- BindExtra can move the overlay away from the bar. Keep its
            -- form alpha separate from the overlay's other visibility rules.
            local visual = PixelLayoutRegion(CreateFrame("Frame", nil, overlay))
            visual:SetAllPoints(overlay)
            local alpha = host:GetAlpha()
            if not MSUF.Client.CanUseColor or MSUF.Client.CanUseColor(alpha) then visual:SetAlpha(alpha) end
            overlay.formVisual, E.CP.druidMarkVisual = visual, visual
        end
        overlays[host] = overlay
        if E.RequestRefresh and host.HookScript then
            host:HookScript("OnSizeChanged", function()
                if E.CP.movingClassMarks and host == (E.CP.druidVisual or E.CP.container) then return end
                if overlay.used and E.RequestRefresh then
                    resizeQueued = true
                    E.RequestRefresh()
                end
            end)
        end
    end
    if Visibility then Visibility.BindExtra(overlay, host, E.db.bars) end
    local level = host:GetFrameLevel() + OVERLAY_LEVEL
    overlay:SetFrameLevel(level)
    if overlay.formVisual then overlay.formVisual:SetFrameLevel(level) end
    return overlay
end
-- Fill axis of a host: a vertical bar fills upward, reverse fill starts at
-- the far edge, and the signed Balance bar runs from -max to +max.
local function Axis(rule, host)
    if rule.target == "CLASS" then
        return false, E.db.bars.classPowerFillReverse == true, SIGNED ~= nil and E.CP.renderMode == SIGNED
    end
    local orientation = host.GetOrientation and host:GetOrientation() or "HORIZONTAL"
    local reverse = host.GetReverseFill and host:GetReverseFill() or false
    if not E.NotSecret(orientation) or not E.NotSecret(reverse) then return nil end
    return orientation == "VERTICAL", reverse == true, false
end
local function Place(texture, overlay, host, vertical, reverse, fraction, size)
    local offset
    local class = texture.rule.target == "CLASS"
    if class and size then texture.classFraction = fraction end
    if class and E.CP.pipSpan then
        offset = E.CP.pipInset + E.CP.pipSpan * fraction
    else
        local length
        if vertical then length = host:GetHeight() else length = host:GetWidth() end
        if not Number(length) or length <= 0 then return false end
        offset = length * fraction
    end
    texture:ClearAllPoints()
    if vertical then
        local edge, y = reverse and "TOP" or "BOTTOM", reverse and -offset or offset
        texture:SetPoint("LEFT", overlay, edge .. "LEFT", 0, y)
        texture:SetPoint("RIGHT", overlay, edge .. "RIGHT", 0, y)
        texture:SetHeight(size)
    else
        local edge, x = reverse and "RIGHT" or "LEFT", reverse and -offset or offset
        texture:SetPoint("TOP", overlay, "TOP" .. edge, x, 0)
        texture:SetPoint("BOTTOM", overlay, "BOTTOM" .. edge, x, 0)
        if size then texture:SetWidth(size) end
    end
    return true
end
-- Absolute Stagger marks share the controller's maximum-health event. Prepare
-- their textures in Refresh, then move only those marks when the maximum changes.
local function MoveStaggerMarks(maximum)
    staggerMax = maximum
    local host = staggerHost
    local locked = InCombatLockdown and InCombatLockdown() and host.IsProtected and host:IsProtected()
    if locked and not pending then
        pending = true
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    local reverse = E.db.bars.classPowerFillReverse == true
    for _, item in ipairs(staggerView.rules) do
        if item.value then
            local texture = item.texture
            local rule = texture.rule
            local valid = maximum and item.value <= maximum
            item.fraction = valid and item.value / maximum or 0
            item.threshold = valid and rule.threshold == true
            texture.placed = valid and not locked and rule.mark ~= false
                and Place(texture, staggerView.overlay, host, false, reverse, item.fraction, item.size) or false
            texture:SetShown(texture.placed)
        end
    end
end
local function PaintStagger(fraction, maximum)
    local view = staggerView
    if view.suspended then return end
    if staggerHost and maximum ~= staggerMax then MoveStaggerMarks(maximum) end
    if view.hasThreshold then
        if fraction and maximum then PaintPlain(view, RuleColor(view, fraction))
        elseif view.pr then RestoreColor(view) end
    end
end
-- What the Player power bar currently shows.
local function DisplayedPower(bar)
    local power, token = UnitPowerType("player")
    if bar._msufPowerDisplayMana then power, token = 0, "MANA" end
    return power, token
end
local function Target(rule)
    local player = E.GetPlayerFrame()
    if rule.target == "CLASS" then
        if E.CP.isAuraPower or not E.CP.visible or E.db.bars.showClassPower == false
            or type(E.CP.powerType) ~= "number" or not E.CP.bars[1] then return end
        return E.CP.druidVisual or E.CP.container, E.CP.powerType, E.CP.powerToken, E.CP.bars
    elseif rule.target == "ALTMANA" then
        if E.AM.visible then return E.AM.bar, 0, "MANA" end
    elseif player and player.targetPowerBar and not E.CP.augCompositeActive then
        local power, token = DisplayedPower(player.targetPowerBar)
        if Number(power) then return player.targetPowerBar, power, token end
    end
end
local function DeferInCombat()
    if not (InCombatLockdown and InCombatLockdown()) then return false end
    pending = true
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    return true
end
-- Geometry-only layouts keep the compiled fractions.
local function RepositionClassMarks()
    if DeferInCombat() then return end
    local host = E.CP.druidVisual or E.CP.container
    local overlay = overlays[host]
    local reverse = E.db.bars.classPowerFillReverse == true
    for _, texture in ipairs(overlay.marks) do
        if texture.placed and texture.rule.mark ~= false then
            Place(texture, overlay, host, false, reverse, texture.classFraction)
        end
    end
end
local Refresh, ActivateMarks
local function RefreshClassMaximum(rawMax, token, classOnly, laidOut)
    if resizeQueued or pending then return end
    if classOnly and not laidOut then
        -- Only absolute rules depend on the denominator at unchanged geometry.
        -- Converted or synthetic counts cannot substitute for the native maximum.
        if classDenominator == nil then return end
        if rawMax == nil then
            local maximum = UnitPowerMax(classUnit, E.CP.powerType)
            rawMax = Number(maximum) and maximum or false
        end
        if rawMax == classDenominator then return end
    end
    -- An alias or missing token can also invalidate a player or mana view.
    -- The vehicle maximum belongs exclusively to CLASS.
    if (nextClassMark or waitingClassSpells) and (classOnly or classUnit == "vehicle"
        or (token and token == E.CP.powerToken and not sharedToken)
        or (#active == 0 and not nextManaMark and not nextPlayerMark)) then
        if rawMax == nil then rawMax = UnitPowerMax(classUnit, E.CP.powerType) end
        -- A skipped rebuild must still advance the comparison for the next talent event.
        rawMax = Number(rawMax) and rawMax or false
        if classUnit == "player" then classDenominator = rawMax end
        if not rawMax or rawMax <= 0 then return end
        if not nextClassMark or rawMax < nextClassMark then
            if not waitingClassSpells then return end
            return Refresh(nil, nil, nil, rawMax, waitingClassSpells)
        end
    end
    Refresh(nil, nil, nil, rawMax)
end
local function SampleWaitingSpells(spellSamples, classMax)
    -- Waiting rules hold no prices between events. An affordable sample belongs
    -- to this rebuild only, which detaches the table in Disable below.
    local ready = false
    for rule in pairs(spellSamples) do
        local cost = MSUF.CPBuilders.ResourceMarkCost(rule.spellID, E.CP.powerType)
        if cost and cost <= classMax then
            spellSamples[rule] = cost
            ready = true
        end
    end
    return ready
end
Refresh = function(minMana, minPlayer, sampleManaMax, classMax, spellSamples)
    if DeferInCombat() then return end
    if spellSamples and not SampleWaitingSpells(spellSamples, classMax) then return end
    -- A waiting mark alone does not invalidate any drawn view below its threshold.
    -- Without a token either pool can recover. Reuse both reads even if only one is accessible.
    local manaMax, manaReady, playerMax, playerPower
    if minMana then
        manaMax = UnitPowerMax("player", 0)
        manaReady = Number(manaMax) and manaMax > 0 and manaMax >= minMana
        if not manaReady and not minPlayer then return end
    end
    if minPlayer then
        playerPower = waitingPower
        playerMax = UnitPowerMax("player", playerPower)
        if not manaReady and (not Number(playerMax) or playerMax <= 0 or playerMax < minPlayer) then return end
    end
    local maxUnit = classUnit
    Disable()
    local rules = E.db.bars.resourceMarks or {}
    local hostCounts = {}
    local powerUnits, maxUnits = {}, {}
    local targetChanges, spellCosts = false, false
    local classActive = false
    for _, rule in ipairs(rules) do
        if rule.enabled ~= false and rule.mode == "SPELL" then spellCosts = true end
        local host, power, token, bars = Target(rule)
        if host and rule.enabled ~= false and (not rule.resource or rule.resource == "ALL" or rule.resource == token) then
            local unit = rule.target == "CLASS" and E.ClassPowerUnit and E.ClassPowerUnit() or "player"
            local powerEvent = rule.target == "CLASS" and E.ClassPowerEvent and E.ClassPowerEvent() or "UNIT_POWER_FREQUENT"
            local value = tonumber(rule.value) or 0
            if rule.mode == "SPELL" then
                if spellSamples and spellSamples[rule] ~= nil then value = spellSamples[rule]
                else value = MSUF.CPBuilders.ResourceMarkCost(rule.spellID, power) end
            end
            local absolute = rule.mode == "ABSOLUTE" or rule.mode == "SPELL"
            local maximum
            if sampleManaMax and rule.target ~= "CLASS" then
                maximum = rule.target == "ALTMANA" and sampleManaMax or host._msufPowerMax
            elseif minMana and rule.target ~= "CLASS" and power == 0 then maximum = manaMax
            elseif minPlayer and rule.target == "PLAYER" and power == playerPower then maximum = playerMax
            elseif classMax ~= nil and rule.target == "CLASS" and unit == maxUnit then maximum = classMax
            elseif power ~= STAGGER then maximum = UnitPowerMax(unit, power) end
            -- Keep even an out-of-range absolute rule ready for a health increase.
            local dynamic = power == STAGGER and absolute and Number(value) and value >= 0
            local denominator = absolute and Number(maximum) and maximum or false
            local fraction = dynamic and 0 or Number(value) and (denominator and denominator > 0 and value / denominator
                or not absolute and value / 100)
            local vertical, reverse, signed = Axis(rule, host)
            -- Even an out-of-range cost can become valid when the maximum grows.
            if rule.target == "CLASS" and not E.sample and power ~= STAGGER
                and (rule.mode ~= "SPELL" or MSUF.CPBuilders.ResourceMarkCostSupported())
                and (rule.threshold == true or rule.mark ~= false) then
                classUnit = unit
                -- Player maxima can move vehicle pips, but only vehicle events recompile their rules.
                if unit == "player" then
                    E.CP.RefreshClassMarkMaximum = RefreshClassMaximum
                    -- nil means no absolute rule, false means no public denominator.
                    if absolute then classDenominator = denominator end
                end
                if not absolute or (fraction and fraction <= 1) then
                    classActive = true
                elseif not classActive then
                    if rule.mode == "SPELL" then
                        -- An unavailable price can recover at the same maximum.
                        waitingClassSpells = waitingClassSpells or {}
                        waitingClassSpells[rule] = false
                    elseif Number(value) and value >= 0 and (not nextClassMark or value < nextClassMark) then
                        nextClassMark = value
                    end
                    if nextClassMark or waitingClassSpells then maxUnits[unit] = true end
                end
            elseif rule.target ~= "CLASS" and (not token or token == E.CP.powerToken) then
                sharedToken = true
            end
            if fraction and fraction >= 0 and fraction <= 1 and vertical ~= nil then
                if rule.target == "CLASS" and rule.mark ~= false and not E.sample then
                    E.CP.RefreshClassMarks = RepositionClassMarks
                end
                local overlay = Overlay(host)
                local count = (hostCounts[host] or 0) + 1
                hostCounts[host] = count
                local texture = overlay.marks[count]
                if not texture then
                    texture = PixelLayoutRegion((overlay.formVisual or overlay):CreateTexture(nil, "OVERLAY", nil, 7))
                    overlay.marks[count] = texture
                end
                local color = rule.color or { 1, 1, 1 }
                texture:SetColorTexture(color[1], color[2], color[3], 1)
                local size = math.max(1, math.min(20, tonumber(rule.width) or 2))
                texture.rule = rule
                if dynamic then
                    staggerHost, staggerMax = host, false
                else
                    texture.placed = Place(texture, overlay, host, vertical, reverse, signed and (fraction + 1) / 2 or fraction, size)
                    texture:SetShown(texture.placed and rule.mark ~= false)
                end
                overlay.used = true
                for i = 1, power == STAGGER and 1 or bars and #bars or 1 do
                    local view = View(bars and bars[i] or host)
                    if not view.enabled then
                        view.enabled = true
                        view.power = power
                        view.token = token
                        view.classResource = rule.target == "CLASS"
                        view.index = bars and i or nil
                        view.target, view.overlay = rule.target, overlay
                        view.unit = unit
                        view.powerEvent = powerEvent
                        if power ~= STAGGER then maxUnits[unit] = true end
                        wipe(view.rules)
                        active[#active + 1] = view
                    end
                    if rule.threshold == true then
                        view.hasThreshold = true
                        if power ~= STAGGER then
                            powerUnits[powerEvent] = powerUnits[powerEvent] or {}
                            powerUnits[powerEvent][unit] = true
                        end
                        if view.classResource and E.ClassNeedsTargetChanged and E.ClassNeedsTargetChanged(power) then targetChanges = true end
                    end
                    local item = { fraction = fraction, threshold = rule.threshold == true, direction = rule.direction, color = color }
                    if dynamic then item.value, item.texture, item.size = value, texture, size end
                    view.rules[#view.rules + 1] = item
                    if power == STAGGER and (dynamic or view.hasThreshold) then
                        staggerView = view
                        E.CP.PaintStaggerMarks = PaintStagger
                    end
                end
            elseif (rule.target == "ALTMANA" or rule.target == "PLAYER") and rule.mode == "ABSOLUTE" and not E.sample and vertical ~= nil
                and (rule.mark ~= false or rule.threshold == true) and Number(value) and value >= 0 then
                -- Keep only the maximum event, without a texture, colour rule or value subscription.
                maxUnits.player = true
                if power == 0 then
                    if not nextManaMark or value < nextManaMark then nextManaMark = value end
                elseif not nextPlayerMark or value < nextPlayerMark then
                    nextPlayerMark, waitingPower, waitingToken = value, power, token
                end
            end
        end
    end
    if classActive then nextClassMark, waitingClassSpells = nil, nil end
    ActivateMarks(powerUnits, maxUnits, targetChanges, spellCosts)
end
local function BindMarkUnits(event, units)
    if units.player and units.vehicle then events:RegisterUnitEvent(event, "player", "vehicle")
    elseif units.vehicle then events:RegisterUnitEvent(event, "vehicle")
    elseif units.player then events:RegisterUnitEvent(event, "player") end
end
ActivateMarks = function(powerUnits, maxUnits, targetChanges, spellCosts)
    for _, view in ipairs(active) do
        if view == staggerView then
            view.curve = nil
            local fraction, _, maximum = Read(view)
            if E.sample then maximum = UnitPowerMax(view.unit, STAGGER) end
            PaintStagger(fraction, maximum)
        elseif view.hasThreshold then
            Compile(view)
            Paint(view)
        end
    end
    if spellCosts and not E.sample then
        events:RegisterEvent("SPELLS_CHANGED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
        if E.SupportsEvent and E.SupportsEvent("TRAIT_CONFIG_UPDATED") then events:RegisterEvent("TRAIT_CONFIG_UPDATED") end
    end
    if #active > 0 or maxUnits.player or maxUnits.vehicle then
        BindMarkUnits("UNIT_MAXPOWER", maxUnits)
        for event, units in pairs(powerUnits) do BindMarkUnits(event, units) end
        if targetChanges then
            events:RegisterEvent("PLAYER_TARGET_CHANGED")
            if E.SupportsEvent and E.SupportsEvent("COMBO_TARGET_CHANGED") then events:RegisterEvent("COMBO_TARGET_CHANGED") end
        end
    end
end
-- Combat: a shapeshift changes what a bar shows, but marks and curves may only
-- be rebuilt out of combat. Hide the marks and stop the threshold colours of a
-- bar that no longer shows their power type; show them again when it does. The
-- full rebuild follows at combat end.
local function Suspended(view)
    if view.target == "CLASS" then
        return not E.CP.visible or E.db.bars.showClassPower == false or E.CP.powerType ~= view.power
    end
    if view.target == "ALTMANA" then return not E.AM.visible end
    local power = DisplayedPower(view.bar)
    return not Number(power) or power ~= view.power
end
local function PowerChanged()
    for _, view in ipairs(active) do
        local suspended = Suspended(view)
        if suspended ~= (view.suspended == true) then
            view.suspended = suspended or nil
            for _, texture in ipairs(view.overlay.marks) do
                if texture.rule then
                    texture:SetShown(not suspended and texture.rule.mark ~= false and texture.placed == true)
                end
            end
            if suspended then RestoreColor(view) else Paint(view) end
        end
    end
    pending = true
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
end
local function OnEvent(_, event, unit, token)
        if event == "SPELLS_CHANGED" or event == "TRAIT_CONFIG_UPDATED" or event == "PLAYER_ENTERING_WORLD" then
            if E.RequestRefresh then E.RequestRefresh() else Refresh() end
            return
        end
        if event == "PLAYER_REGEN_ENABLED" then
            events:UnregisterEvent("PLAYER_REGEN_ENABLED")
            Refresh()
            return
        end
        if event == "UNIT_MAXPOWER" then
            if not E.NotSecret(unit) or not E.NotSecret(token) then return end
            -- The controller owns this event after layout, regardless of listener order.
            local cp = E.CP
            if unit == "player" and cp.RefreshClassMarkMaximum and cp.HandlesClassMaxPower(token) then return end
        else
            batchUnit, batchPower, batchSample = nil, nil, nil
            if event == "PLAYER_TARGET_CHANGED" or event == "COMBO_TARGET_CHANGED" then
                for i = 1, #active do if active[i].classResource then PaintBatched(active[i]) end end
                return
            end
            if not E.NotSecret(token) then return end
        end
        for i = 1, #active do
            local view = active[i]
            if unit == view.unit and (event == "UNIT_MAXPOWER" or event == view.powerEvent)
                and (not token or not view.token or token == view.token
                or (view.classResource and E.AcceptPowerToken and E.AcceptPowerToken(view.power, token, view.token))) then
                if event == "UNIT_MAXPOWER" then
                    if not resizeQueued then Refresh() end
                    return
                end
                PaintBatched(view)
            end
        end
        if event == "UNIT_MAXPOWER" and not pending then
            if classUnit and unit == classUnit then
                local cp = E.CP
                if not token or not cp.powerToken or token == cp.powerToken
                    or (E.AcceptPowerToken and E.AcceptPowerToken(cp.powerType, token, cp.powerToken)) then
                    RefreshClassMaximum(nil, token)
                    return
                end
            end
            if unit ~= "player" then return end
            if token == "MANA" and nextManaMark then
                Refresh(nextManaMark)
            elseif token == nil and (nextManaMark or nextPlayerMark) then
                Refresh(nextManaMark, nextPlayerMark)
            elseif nextPlayerMark and (not waitingToken or token == waitingToken) then
                Refresh(nil, nextPlayerMark)
            end
        end
end
local function IsPending() return pending end
    E = boundE
    views, active, overlays = {}, {}, {}
    events = E.events or CreateFrame("Frame")
    local constants = MSUF.Optional("MSUF_CP_CONST")
    local modes = constants and constants.CPK and constants.CPK.MODE
    SIGNED = modes and modes.SIGNED_CONTINUOUS
    STAGGER = constants and constants.PT_STAGGER
    pending = false
    events:SetScript("OnEvent", OnEvent)
    return { Refresh = Refresh, Disable = Disable, PowerChanged = PowerChanged, IsPending = IsPending,
        PaintSample = function()
            batchUnit, batchPower, batchSample = nil, nil, nil
            for _, view in ipairs(active) do PaintBatched(view) end
        end,
    }
end
