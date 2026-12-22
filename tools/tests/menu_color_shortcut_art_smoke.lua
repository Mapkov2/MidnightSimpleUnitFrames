-- Native rasterization is not emulated; pin smooth-art policy and logical bounds.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
for _, skin in ipairs({ "midnight", "modernMSUF", "midnightBlue", "midnightDark", "classicGlass" }) do
    local world = World.New(root, flavor)
    world.widgets.Methods.SetRoundLayoutToNearestPixel = function(self, enabled)
        self.nativePixelRounding = enabled
    end
    world.env.MSUF_DB = { general = { menuAppearancePreset = skin } }
    world:Boot()
    local failure = world:FirstFailure()
    assert(not failure, failure and failure.path)
    local M = assert(world.core.MSUF2)
    local W, T, env = M.Widgets, M.Theme, world.env
    local parent = env.CreateFrame("Frame", nil, env.UIParent)
    parent:SetSize(420, 180)
    local shell = T.Panel(parent, nil, nil, nil, "shell")
    local rail = T.Button(parent, "Home", 140, 24, { nav = "item", noSearch = true })
    rail:SetActive(true)
    if skin == "midnight" or skin == "modernMSUF" then
        assert(T.menuAppearancePreset == "modernMSUF" and not T.classicAtlas)
        assert(T.colors.bg[4] == 0.82 and T.colors.panel[1] == 0.1 and T.colors.accent[2] == 0.52)
        assert(shell._msuf2BackdropInfoApplied.edgeSize == 1 and not shell._msuf2PanelAssetApplied)
        assert(not shell._msuf2MaterialGradient and not rail._msuf2NavPillArt)
        assert(rail._msuf2Fill and rail._msuf2NavStripe:IsShown())
        assert(rail._msuf2Fill._msuf2GradientTopColor[4] == 0.28 and rail._msuf2Edge.M.vertexColor[4] == 0,
            "solid selection art obscures the navigation label")
        rail:SetActive(false)
        assert(not rail._msuf2NavStripe:IsShown() and not rail._msuf2Fill.M:IsShown())
    elseif skin == "midnightBlue" then
        assert(T.menuAppearancePreset == skin and not T.modernMSUF and not T.classicAtlas)
        assert(T.colors.bg[4] == 0.94 and T.colors.panel[1] == 0.035 and T.colors.accent[2] == 0.51)
        assert(shell._msuf2PanelAssetApplied and rail._msuf2NavPillArt, "legacy Midnight Blue lost its artwork")
    else
        assert(T.menuAppearancePreset == skin and shell._msuf2PanelAssetApplied)
    end
    local color = W.AttachContextColorShortcut(parent, { targets = {} })
    local action = T.Button(parent, "...", 34, 20)
    W.StyleSectionActionButton(action)
    for _, button in ipairs({ color, action }) do
        local function Check()
            local dots = assert(button._msuf2ThreeDotTextures)
            assert(#dots == 3, "three-dot shortcut lost its artwork")
            assert(button._msuf2Label._msuf2AlwaysHidden and not button._msuf2Label:IsShown(),
                "fallback label overlaps the dot artwork")
            for i, dot in ipairs(dots) do
                assert(dot.nativePixelRounding ~= true and ((flavor ~= "Mainline" and flavor ~= "Forever")
                    or dot._msufPixelLayoutExcluded == true),
                    "rounded shortcut art uses native pixel rounding")
                assert(dot.snapToPixelGrid == false and dot.texelSnappingBias == 0,
                    "rounded shortcut art uses pixel-grid texture snapping")
                local l, r, t, b = dot:GetTexCoord()
                assert(l == 0 and r == 1 and t == 0 and b == 1, "shortcut texture UV is cropped")
                local point, relative, relativePoint, x, y = dot:GetPoint()
                assert(point == "CENTER" and relative == button and relativePoint == "CENTER",
                    "shortcut dot lost its own button anchor")
                assert(x == (i - 2) * 7 and y == 0 and dot:GetWidth() == 5 and dot:GetHeight() == 5,
                    "shortcut dot geometry changed")
                assert(math.abs(x) + dot:GetWidth() / 2 < button:GetWidth() / 2
                    and dot:GetHeight() < button:GetHeight(), "shortcut dot escapes its button")
            end
        end
        for _, scale in ipairs({ 0.533333, 0.711111, 0.83, 1, 1.25 }) do
            parent:SetScale(scale)
            W.SetControlShown(button, false)
            W.SetControlShown(button, true)
            if button.RefreshVisual then button:RefreshVisual() end
            Check()
        end
        assert((button.nativePixelRounding == true) == (flavor == "Mainline" or flavor == "Forever"),
            "shortcut button lost its client-gated pixel alignment")
    end
end
print("PASS shortcut artwork: " .. flavor .. ", four skins and old Blue profiles, five scales, color and action buttons")
