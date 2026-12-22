-- Raid-marker rendering under 12.2 texture restrictions and pre-12.2 rules.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local World = dofile(root .. "/tools/tests/client_world.lua")
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
for _, ptr in ipairs({true, false}) do
    local world = World.New(root, "Mainline")
    local env = world.env
    local index, unit = 8, "party1"
    local secretPath = Secrets.New("string")
    local marker = setmetatable(Secrets.New("number"), { __concat = function() return secretPath end })
    env.GetBuildInfo = function()
        if ptr then return "12.2.0", "71371", "", 120200 end
        return "12.1.7", "71263", "", 120107
    end
    env.issecretvalue = Secrets.IsSecret
    env.UnitExists = function(token) return token == unit end
    env.GetRaidTargetIndex = function(token) assert(token == unit); return index end
    env.SetRaidTargetIconTexture = function(tex, value)
        assert(not (ptr and env.issecretvalue(value)), "untagged secret passed to SetSpriteSheetCell")
        tex.cell = value
    end
    world:Boot()
    assert(not world:FirstFailure(), "Core boot failed")
    local frame = env.CreateFrame("Frame")
    frame.MSUFUnitKey = unit
    local tex = frame:CreateTexture()
    frame.raidTargetIcon = tex
    local uvs
    local setCoord = tex.SetTexCoord
    function tex:SetTexCoord(l, r, t, b) uvs = { l, r, t, b } if setCoord then setCoord(self, l, r, t, b) end end
    local setTexture = tex.SetTexture
    function tex:SetTexture(value)
        assert(not rawequal(value, secretPath), "Texture:SetTexture(): Cannot set texture to a secret string value.")
        setTexture(self, value)
    end
    local status = { raidMarker = { enabled = true } }
    local function Paint() world.core.UFStatusRuntime.UpdateRaidMarker(frame, status) end
    Paint()
    assert(tex:IsShown() and tex.cell == 8, "public marker missing")
    index = marker
    local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Status_Indicators.lua", { strict = true })
    Paint()
    assert(tex:IsShown() ~= ptr, "wrong restricted marker visibility")
    if not ptr then assert(rawequal(tex.cell, marker), "pre-12.2 marker did not reach its native cell") end
    status.raidMarker.customIcon = "custom-marker"
    Paint()
    assert(tex:IsShown() and tex:GetTexture() == "custom-marker", "fixed custom marker lost")
    assert(#stop() == 0, "restricted marker inspected")
    -- Font recovery and PvP refreshes apply StatusIndicators without RaidMarkerIndicator.
    index = 8
    Paint()
    assert(tex:GetTexture() == "custom-marker" and uvs[1] == 0 and uvs[2] == 1 and uvs[3] == 0 and uvs[4] == 1,
        "public custom marker failed before structural refresh")
    world.core.UF.elements.StatusIndicators.Apply(frame, { status = status })
    assert(tex:GetTexture() == "custom-marker" and uvs[1] == 0 and uvs[2] == 1 and uvs[3] == 0 and uvs[4] == 1,
        "StatusIndicators.Apply overwrote active custom raid marker with " .. tostring(tex:GetTexture()))
    index, status.raidMarker.customIcon = 8, nil
    Paint()
    assert(tex:IsShown() and tex.cell == 8 and tex:GetTexture() ~= "custom-marker", "public marker did not recover")
    world.core.UF.elements.StatusIndicators.Apply(frame, { status = status })
    assert(tex:IsShown() and tex.cell == 8 and tex:GetTexture() == "Interface\\TargetingFrame\\UI-RaidTargetingIcons",
        "StatusIndicators.Apply disturbed stock raid marker")
    index = nil
    Paint()
    assert(not tex:IsShown(), "absent marker still visible")
end
print("raid_marker_secret_texture_smoke: public, restricted, custom and recovery passed on both versions")
