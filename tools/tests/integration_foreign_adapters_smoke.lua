-- The adapters for Details!, Dominos and Northern Sky Raid Tools against a model of each addon's current contract
-- and of the one before it. Only MSUF's own files run; the models hold the behaviour MSUF relies on.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local ADDON = root .. "/MidnightSimpleUnitFrames/"
local checks = 0
local function Check(ok, message) assert(ok, message); checks = checks + 1 end
local function Load(path, env, ns)
    setfenv(assert(loadfile(ADDON .. path)), env)("MidnightSimpleUnitFrames", ns)
end
local function World()
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.InCombatLockdown = function() return false end
    env.issecretvalue = function(value) return value == "secret" end
    return env
end

-- Loads an Edit Mode adapter, switches it on and returns its registered elements by id.
local function Adapter(file, env)
    local elements, activate = {}, nil
    local required = {
        MSUF_EditModeAPI = {
            RegisterElement = function(_, element) elements[element.id] = element return true end,
            RefreshOwner = function() end, UnregisterOwner = function() end,
        },
        MSUF_GetGeneralDB = function() return {} end,
        MSUF_EM2 = { ExternalProviders = {
            CreateEnabledSetter = function() return function() end end,
            ActivateAtLogin = function(_, callback) activate = callback end,
        } },
    }
    Load("Shell/EditMode/" .. file, env, {
        ExportPublic = function(_, value) return value end,
        Require = function(name) return assert(required[name], name) end,
    })
    Check(activate() == true, file .. ": adapter did not activate")
    return elements
end

------------------------------------------------------------------ Details!
-- Windows sit at an absolute place or hang on a snapped neighbour. root is the window Details! holds the group by.
local function DetailsWorld(current, groupRoot)
    local env, windows, group = World(), {}, {}
    env.UIParent = {}
    local function Place(window)
        local host = window.host
        if host then
            local x, y = Place(host)
            return x + 100 * (window.id - host.id), y
        end
        return window.x, window.y
    end
    local function Rechain(anchor)
        for _, window in ipairs(group) do window.host = window ~= anchor and anchor or nil end
    end
    local methods = {}
    function methods.GetId(self) return self.id end
    function methods.IsEnabled() return true end
    function methods.GetInstanceGroup(self) return self.grouped and group or { self } end
    function methods.CreatePositionTable(self) return { scale = self.scale } end
    function methods.SaveMainWindowPosition(self)
        self.posicao.normal.x, self.posicao.normal.y = Place(self)
    end
    function methods.RestoreMainWindowPositionNoResize(self)
        self.host, self.x, self.y = nil, self.posicao.normal.x, self.posicao.normal.y
    end
    local function SaveGroup() for _, window in ipairs(group) do window:SaveMainWindowPosition() end end
    function methods.BaseFrameSnap(self)
        if current then
            if not self.grouped then return end
            Rechain(windows[groupRoot])
            SaveGroup()
        else
            self:RestoreMainWindowPositionNoResize()
            if self.grouped then Rechain(self) end
        end
    end
    function methods.SetWindowScale(self, scale)
        self.scale = scale
        if current and self.grouped then SaveGroup() end
    end
    for id = 1, 4 do
        local parent = id < 4 and env.UIParent or {}
        windows[id] = setmetatable({ id = id, x = 100 * id, y = 50, scale = 1, mostrando = "normal",
            baseframe = { GetParent = function() return parent end }, grouped = id <= 2, posicao = { normal = { x = 0, y = 0, w = 90, h = 40 } } }, { __index = methods })
    end
    group[1], group[2] = windows[1], windows[2]
    Rechain(windows[groupRoot])
    env.Details = { GetInstance = function(_, id) return windows[id] end, GetNumInstances = function() return 4 end }
    local function At(id) return Place(windows[id]) end
    return Adapter("MSUF_EditMode_Details.lua", env), At, windows
end
local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, entry in pairs(value) do copy[key] = Copy(entry) end
    return copy
end
for _, current in ipairs({ true, false }) do
    for groupRoot = 1, 2 do
        local name = (current and "current" or "older") .. " Details!, group held by window " .. groupRoot
        local elements, At, windows = DetailsWorld(current, groupRoot)
        Check(elements.window_2.isEnabled() == false, name .. ": a snapped window got its own mover")
        Check(elements.window_4.isEnabled() == false and elements.window_4.captureState() == nil,
            name .. ": a window embedded in a chat tab got a mover")
        local function Expect(id, x, y, what)
            local liveX, liveY = At(id)
            local saved = windows[id].posicao.normal
            Check(liveX == x and liveY == y, ("%s: %s, window %d is at %s/%s"):format(name, what, id, liveX, liveY))
            if what ~= "preview" then
                Check(saved.x == x and saved.y == y, ("%s: %s, window %d was not saved"):format(name, what, id))
            end
        end
        local single, start = elements.window_3, elements.window_3.captureState()
        for step, phase in ipairs({ "preview", "preview", "commit" }) do
            Check(single.movePosition({ state = Copy(start), deltaX = 10 * step, deltaY = -step, phase = phase }), "move refused")
            Expect(3, 300 + 10 * step, 50 - step, phase)
        end
        Check(single.restoreState(Copy(start), "undo"), "undo refused")
        Expect(3, 300, 50, "undo")
        local pair, before = elements.window_1, elements.window_1.captureState()
        for step, phase in ipairs({ "preview", "commit" }) do
            Check(pair.movePosition({ state = Copy(before), deltaX = 10 * step, deltaY = -step, phase = phase }), "group move refused")
            Expect(1, 100 + 10 * step, 50 - step, phase)
            Expect(2, 200 + 10 * step, 50 - step, phase)
        end
        windows[1].scale, windows[2].scale = 1.5, 1.5
        Check(pair.restoreState(Copy(before), "undo"), "group undo refused")
        Expect(1, 100, 50, "undo with scale")
        Expect(2, 200, 50, "undo with scale")
        Check(windows[1].scale == 1 and windows[2].scale == 1, name .. ": undo kept the scale")
    end
end

------------------------------------------------------------------ Dominos
for _, method in ipairs({ "IsDocked", "IsAnchored" }) do
    local env, writes, bars = World(), 0, {}
    for id = 1, 2 do
        bars[id] = { sets = {}, GetSavedPosition = function() return "CENTER", "CENTER", 5, 6 end,
            SavePosition = function() writes = writes + 1 end, RestorePosition = function() return true end,
            [method] = function() return id == 2 end }
    end
    env.Dominos = { RegisterCallback = function() end, UnregisterCallback = function() end, Frame = {
        Get = function(_, id) return bars[id] end, GetAll = function() return pairs(bars) end } }
    local elements = Adapter("MSUF_EditMode_Dominos.lua", env)
    local state = elements.bar_1.captureState()
    Check(elements.bar_1.isEnabled() and state and elements.bar_1.restoreState(state), method .. ": a loose bar cannot move")
    Check(writes == 1, method .. ": a loose bar was not saved")
    Check(elements.bar_2.isEnabled() == false and elements.bar_2.captureState() == nil, method .. ": a docked bar got a mover")
    Check(elements.bar_2.restoreState(state) == false and writes == 1, method .. ": a docked bar was moved")
end

------------------------------------------------------------------ Northern Sky Raid Tools
-- resolve() through the same provider MSUF registers. Forever answers UnitFullName with first name and surname.
local function Resolver(surnames, nicknames, people)
    local env, provider, frame = World(), nil, nil
    env.UnitFullName = function(unit) return people[unit][1], people[unit][2] end
    env.GetNormalizedRealmName = function() return "Home" end
    env.NSRT = { Settings = { GlobalNickNames = true }, NickNames = nicknames }
    env.NSAPI = { RegisterCallback = function() end }
    env.MSUF_DB = { general = {} }
    Load("Integrations/MSUF_Integration_NSRTNicknames.lua", env, {
        Client = { HasCharacterSurnames = surnames },
        ExportPublic = function(_, value) return value end,
        UFText = { UnitName = function(unit) return people[unit][1] end, UnitIsPlayer = function() return true end,
            InCombatLockdown = env.InCombatLockdown,
            CreateFrame = function()
                frame = { RegisterEvent = function() end, UnregisterEvent = function() end,
                    SetScript = function(self, _, callback) self.callback = callback end }
                return frame
            end },
        API = { Nicknames = { GetVersion = function() return 1 end, NotifyChanged = function() end,
            UnregisterProvider = function() end,
            RegisterProvider = function(_, definition) provider = definition return true end } },
    })
    frame.callback(frame, "PLAYER_LOGIN")
    return function(unit)
        local name, second = people[unit][1], people[unit][2]
        local fullName = name .. "-" .. (second or "Home")
        return provider.resolve(unit, name, fullName, true, true)
    end
end
do
    local resolve = Resolver(true, { ["Bob Geldoff"] = "Bobby", Solo = "Han" },
        { bob = { "Bob", "Geldoff" }, solo = { "Solo" }, smith = { "Solo", "Smith" }, hidden = { "Bob", "secret" } })
    Check(resolve("bob") == "Bobby", "Forever: a character with a surname lost the nickname")
    Check(resolve("solo") == "Han", "Forever: a character without a surname lost the nickname")
    Check(resolve("smith") == "Solo", "Forever: a namesake got another player's nickname")
    Check(resolve("hidden") == "Bob", "Forever: a protected surname was not left alone")
end
do
    local resolve = Resolver(false, { ["Ann-Home"] = "Annie", ["Ann-Far"] = "Anna", Dee = "D" },
        { near = { "Ann" }, far = { "Ann", "Far" }, other = { "Ann", "Else" }, dee = { "Dee", "Far" } })
    Check(resolve("near") == "Annie" and resolve("far") == "Anna", "Retail: a nickname was lost")
    Check(resolve("other") == "Ann", "Retail: a namesake got another player's nickname")
    Check(resolve("dee") == "D", "Retail: an entry without a realm no longer counts")
end
print(("PASS integration_foreign_adapters_smoke (%d checks)"):format(checks))
