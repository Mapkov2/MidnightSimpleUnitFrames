-- The first unit-page refresh must measure the enabled runtime castbar scene.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mainline = flavor == "Mainline" or flavor == "Forever"
local function InstallInputs(world)
    -- The permissive widget world synthesizes unknown globals. The real client
    -- has no global for this private helper, so a lost lexical binding is nil.
    local meta = getmetatable(world.env)
    local fallback = meta.__index
    world.env.CastbarShowTargetName = nil
    meta.__index = function(env, name)
        if name == "CastbarShowTargetName" then return nil end
        return fallback(env, name)
    end
    if mainline then MW.InstallNativeUnitInputs(world) end
    if flavor == "Forever" then
        world.env.C_Spell.DoesSpellExist = function(id) return id ~= 61304 end
    end
    world.env.GetPhysicalScreenSize = function() return 2560, 1440 end
    world.env.GetScreenHeight = function() return 768 / world.env.UIParent:GetEffectiveScale() end
    world.widgets.Methods.GetEffectiveScale = function(frame)
        local scale = 1
        while type(frame) == "table" and rawget(frame, "__env") ~= nil do
            scale = scale * (rawget(frame, "scale") or 1)
            frame = rawget(frame, "parent")
        end
        return scale
    end
end
local mw = MW.Open(root, flavor, { open = false, tocMetadata = mainline, beforeCore = InstallInputs })
local core, menu = mw.core, mw.M
local general = menu.EnsureDB().general
if flavor == "Mainline" or flavor == "Forever" then
    local env = mw.world.env
    local previousProvider, previousViewer, previousContainer = env.MSUF_GetSuiteCooldownAnchor,
        env.UtilityCooldownViewer, env.UtilityCooldownViewer_AnchorContainer
    local suite, native, legacy = env.CreateFrame("Frame"), env.CreateFrame("Frame"), env.CreateFrame("Frame")
    suite:SetSize(144, 28)
    native:SetSize(222, 28)
    legacy:SetSize(333, 28)
    env.UtilityCooldownViewer, env.UtilityCooldownViewer_AnchorContainer = native, legacy
    env.MSUF_GetSuiteCooldownAnchor = function(name)
        if name == "UtilityCooldownViewer" then return suite end
    end
    core.Castbars.Backend.Set("player", "MSUF", general)
    local oldMatch, oldWidth = general.castbarPlayerMatchWidth, general.castbarPlayerBarWidth
    local oldAnchor, oldDetached = general.castbarPlayerAnchorToUtility, general.castbarPlayerDetached
    local oldX, oldY = general.castbarPlayerOffsetX, general.castbarPlayerOffsetY
    general.castbarPlayerMatchWidth, general.castbarPlayerBarWidth = "utility", 144
    general.castbarPlayerAnchorToUtility, general.castbarPlayerDetached = true, true
    general.castbarPlayerOffsetX, general.castbarPlayerOffsetY = 0, 0
    local function CheckWidth(expected)
        local width = core.Castbars.Anchors.GetCastbarDesiredSize("player", general)
        local previewWidth = core.UFPreviewCastbar.ReadSize("player", general)
        assert(width == expected and previewWidth == expected,
            ("Utility width mismatch: live %s, preview %s, expected %s"):format(width, previewWidth, expected))
    end
    CheckWidth(144)
    local bar = env.CreateFrame("Frame")
    local function CheckAnchor(expectedPoint, expectedTarget, expectedTargetPoint)
        assert(core.Castbars.Anchors.ApplyPlayerCastbarPosition(bar, general))
        local point, anchor, relativePoint, x, y = bar:GetPoint(1)
        assert(point == expectedPoint and anchor == expectedTarget and relativePoint == expectedTargetPoint and x == 0 and y == 0,
            "Player Cast Bar lost its Utility anchor or fallback")
    end
    CheckAnchor("TOP", suite, "BOTTOM")
    suite:ClearAllPoints()
    suite:SetPoint("CENTER", env.UIParent, "CENTER", 45, -55)
    CheckAnchor("TOP", suite, "BOTTOM")
    suite:SetWidth(86)
    CheckWidth(86)
    suite:SetWidth(32)
    CheckWidth(32)
    suite:Hide()
    CheckWidth(333)
    CheckAnchor("TOP", legacy, "BOTTOM")
    legacy:Hide()
    CheckWidth(222)
    CheckAnchor("TOP", native, "BOTTOM")
    native:Hide()
    CheckWidth(144)
    CheckAnchor("CENTER", env.UIParent, "CENTER")
    suite:Show()
    CheckAnchor("TOP", suite, "BOTTOM")
    general.castbarPlayerMatchWidth, general.castbarPlayerBarWidth = oldMatch, oldWidth
    general.castbarPlayerAnchorToUtility, general.castbarPlayerDetached = oldAnchor, oldDetached
    general.castbarPlayerOffsetX, general.castbarPlayerOffsetY = oldX, oldY
    env.MSUF_GetSuiteCooldownAnchor, env.UtilityCooldownViewer, env.UtilityCooldownViewer_AnchorContainer =
        previousProvider, previousViewer, previousContainer
end
local cases = {
    { "player", "player", "castbarPlayer" },
    { "target", "target", "castbarTarget", "castbarTargetShowTargetName" },
    { "focus", "focus", "castbarFocus", "castbarFocusShowTargetName" },
    { "boss", "boss1", "bossCastbar", "showBossCastTargetName" },
    { "arena", "arena1", "arenaCastbar", "showArenaCastTargetName" },
}
local checked = 0
for _, entry in ipairs(cases) do
    local key, unit, prefix, targetKey = unpack(entry)
    if core.Client.SupportsUnit(unit) then
        core.Castbars.Backend.Set(key, "MSUF", general)
        general[prefix .. "Detached"] = true
        general[prefix .. "OffsetX"], general[prefix .. "OffsetY"] = 244.5, -86
        if targetKey then general[targetKey] = false end
        assert(menu.Open("uf_" .. key) ~= false, "unit page did not open: " .. key)
        mw:RunTimers()
        local preview, box = core.UFPreview, assert(core.UFPreview.active)
        local state = assert(box._msufPreviewScene)
        assert(state.complete and state.castPreviewVisible, "enabled castbar was not measured: " .. key)
        if flavor == "Forever" and key == "player" then
            local oldShow, oldDetached = general.showGCDBar, general.gcdBarDetached
            general.showGCDBar, general.gcdBarDetached = true, true
            preview.Refresh(box, "unsupported-forever-gcd")
            assert(state.gcdDetachedEnabled ~= true and state.gcdDetachedVisible ~= true,
                "Forever preview showed an imported GCD bar without spell support")
            general.showGCDBar, general.gcdBarDetached = oldShow, oldDetached
            preview.Refresh(box, "restore-unsupported-forever-gcd")
        end
        assert(box._castScene and box._castScene:Frame():IsShown(), "runtime castbar scene missing: " .. key)
        do
            local scene, saved = box._castScene, general.castbarShowGlow
            local opts = menu.DeepCopy(scene.opts)
            local bar = scene:Frame().statusBar
            local function Glow(enabled)
                general.castbarShowGlow = enabled
                core.Castbars.Config.Invalidate()
                scene:Refresh()
            end
            Glow(true)
            scene:Tick({ progress = 0.8 })
            local glow = bar._msufGlowOverlay
            assert(glow and glow:IsVisible() and glow:GetAlpha() > 0.5, key .. ": cast preview is missing the glow")
            scene:Tick({ kind = "CHANNEL", progress = 0.2 })
            assert(glow:GetAlpha() < 0.1, "channel glow followed the fill direction")
            scene:Tick({ interrupted = true })
            assert(not glow:IsShown(), "an interrupted sample kept its glow")
            scene:Tick({ interrupted = false, progress = 0.8 })
            assert(glow:IsVisible() and bar._msufGlowOverlay == glow)
            Glow(false)
            assert(not glow:IsShown(), "disabling the glow left it painted")
            general.castbarShowGlow = true
            core.Castbars.Config.Invalidate()
            scene:Tick({ progress = 0.9 })
            assert(glow:IsVisible(), "glow stayed disabled until a full repaint")
            Glow(saved)
            scene:SetOptions(opts)
        end
        if targetKey then
            local before = state.maxX - state.minX
            general[targetKey] = true
            local detailPrefix = key == "boss" and "bossCast" or key == "arena" and "arenaCast" or prefix
            general[detailPrefix .. "TargetNameOffsetX"] = 450
            general[detailPrefix .. "TargetNameOffsetY"] = 400
            preview.Refresh(box, "castbar-target-footprint")
            assert(state.complete and state.maxX - state.minX > before,
                "target-name setting did not expand the castbar footprint: " .. key)
        end
        box._animationEnabled, box._animationElapsed = true, .5
        preview.Refresh(box, "castbar-animation")
        assert(preview.RefreshAnimation(box), "castbar animation did not refresh: " .. key)
        checked = checked + 1
        menu.HideSlashMenuAndMinibar(mw.win)
    end
end
if core.Client.IsRetail then
    local db = menu.EnsureDB()
    local C = core.Castbars
    db.bars.roundedFramesEnabled, general.roundedFramesEnabled = false, false
    assert(core.UF.Factory.SpawnAll(), "unit-frame factory did not spawn")
    local function CheckSpan(bar, owner, outset, offsetX, offsetY, context)
        local lp, lo, lr, lx, ly = bar:GetPoint(1)
        local rp, ro, rr, rx, ry = bar:GetPoint(2)
        local anchor = outset > 0 and owner.MSUFBorderOverlay or owner
        assert(lp == "BOTTOMLEFT" and rp == "BOTTOMRIGHT" and lo == anchor and ro == anchor
            and lr == "TOPLEFT" and rr == "TOPRIGHT", context .. " does not follow both unit-frame corners")
        local scale = owner:GetEffectiveScale() / bar:GetEffectiveScale()
        local step = 768 / 1440 / owner:GetEffectiveScale()
        local zoom = owner._msufBorderPreviewZoom or 1
        if outset > 0 then
            local livePixels = math.max(1, math.floor(outset / (step * zoom) + .5))
            outset = math.max(1, math.floor(livePixels * zoom + .5)) * step
        end
        assert(math.abs(lx - offsetX + outset * scale) < 0.001
            and math.abs(rx - offsetX - outset * scale) < 0.001,
            context .. " does not match the painted outline")
        assert(math.abs(ly - offsetY) < 0.001 and ly == ry, context .. " moved off the saved offset")
    end
    for _, key in ipairs({ "player", "target", "focus" }) do
        local prefix = "castbar" .. key:gsub("^%l", string.upper)
        C.Backend.Set(key, "MSUF", general)
        db.bars.showBarBorder, db.bars.barOutlineThickness, db.bars.barOutlineTexture = true, 2, ""
        general[prefix .. "Detached"] = false
        general[prefix .. "MatchWidth"] = "unitframe"
        general[prefix .. "OffsetX"], general[prefix .. "OffsetY"] = 0.25, -27.25
        general[prefix .. "BarHeight"] = 17
        C.Config.Invalidate()
        core.UF.Config.Refresh()
        assert(core.UF.Apply(key), key .. " live layout did not apply")
        local liveOwner = assert(core.UF.GetFrame(key), key .. " live unit frame not built")
        -- The widget fixture synthesizes missing members. These are optional
        -- runtime fields and no legacy outline frame is present in this case.
        liveOwner._msufBarOutline = false
        local liveBar = key == "player" and C.Manager.InitSafePlayerCastbar() or C.Driver.CastbarDriver_ApplyBackendState(key)
        liveBar = assert(C.Frames[key] or liveBar, key .. " live castbar not built")
        local reanchor = C.Anchors["Reanchor" .. key:gsub("^%l", string.upper) .. "CastBarBase"]
        reanchor()
        CheckSpan(liveBar, liveOwner, 2, 0, -27, key .. " live")
        assert(menu.Open("uf_" .. key) ~= false, "unit width preview did not open: " .. key)
        mw:RunTimers()
        local preview, box = core.UFPreview, assert(core.UFPreview.active)
        local state = assert(box._msufPreviewScene)
        local slot = box.mock.cast
        local owner = box.mock._body
        local edge = assert(owner.MSUFBorderEdges.top, "normal border was not built")
        assert(edge:IsShown(), "normal border is hidden")
        for _, zoom in ipairs({ 0.85, 1.15 }) do
            box._manualZoom = zoom
            preview.Refresh(box, "test-castbar-unit-width")
            local left, leftOwner, _, leftX = edge:GetPoint(1)
            assert(left == "TOPLEFT" and leftOwner == owner.MSUFBorderOverlay and leftX == -owner.MSUFBorderOverlay._msufBorderBands[2], "unit outline geometry changed")
            CheckSpan(slot, owner, 2, 0, -27 * state.scale, key .. " preview at zoom " .. zoom)
            assert(box._castScene.opts.matchParent, key .. " visible castbar did not follow its slot")
        end
        if key == "target" then
            C.Previews.PositionTargetCastbarPreview()
            local editPreview = assert(C.Frames.targetPreview, "Edit Mode castbar preview not built")
            db.bars.barOutlineThickness = 5
            assert(core.UF.RefreshBorders(key), "live outline did not refresh")
            mw:RunTimers()
            preview.Refresh(box, "test-castbar-thicker-outline")
            CheckSpan(liveBar, liveOwner, 5, 0, -27, "thicker live outline")
            CheckSpan(editPreview, liveOwner, 5, 0, -27, "thicker Edit Mode outline")
            CheckSpan(slot, owner, 5, 0, -27 * state.scale, "thicker preview outline")
            local setDispel = core.PublicGlobals.MSUF_SetDispelBorderTestMode
            setDispel(true, "shared")
            mw:RunTimers()
            assert(liveOwner._msufBorderVisualSource == "dispel", "highlight border did not repaint")
            CheckSpan(liveBar, liveOwner, 5, 0, -27, "live dispel highlight")
            setDispel(false, "shared")
            mw:RunTimers()
            local previousCastOutline = general.castbarOutlineThickness
            general.castbarOutlineThickness = 4
            C.Config.Invalidate()
            C.Style.ApplyCastbarOutline(liveBar)
            preview.Refresh(box, "test-castbar-own-outline")
            assert(liveBar._msufOutlineT == 4 and box._castScene:Frame()._msufOutlineT == 4,
                "configured castbar outline did not apply in both views")
            CheckSpan(liveBar, liveOwner, 5, 0, -27, "live castbar outline")
            CheckSpan(slot, owner, 5, 0, -27 * state.scale, "preview castbar outline")
            general.castbarOutlineThickness = previousCastOutline
            C.Config.Invalidate()
            db.bars.barOutlineTexture = "BORDER:GLOW"
            assert(core.UF.RefreshBorders(key), "textured outline did not refresh")
            mw:RunTimers()
            preview.Refresh(box, "test-castbar-textured-outline")
            assert(liveOwner.MSUFBorderTexturePieces and owner.MSUFBorderTexturePieces, "textured outline was not painted")
            local _, _, _, textureX = owner.MSUFBorderTexturePieces[1]:GetPoint(1)
            assert(textureX == -owner.MSUFBorderOverlay._msufBorderBands[7.5], "unexpected textured outline outset")
            CheckSpan(liveBar, liveOwner, 7.5, 0, -27, "textured live outline")
            CheckSpan(slot, owner, 7.5, 0, -27 * state.scale, "textured preview outline")
            local previousShape = db.target.frameBarShape
            db.target.frameBarShape, db.bars.roundedFramesEnabled = "ROUNDED", true
            core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
            mw:RunTimers()
            assert(liveOwner._msufRUFModernBorderSuppressed == true and not liveBar:GetPoint(2),
                "rounded outline kept the square width anchors")
            db.target.frameBarShape, db.bars.roundedFramesEnabled = previousShape, false
            core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
            mw:RunTimers()
            CheckSpan(liveBar, liveOwner, 7.5, 0, -27, "restored textured outline")
            mw.world.widgets:SetCombat(true)
            local setPoint = liveBar.SetPoint
            liveBar.SetPoint = function() error("castbar layout write during combat") end
            assert(not C.Anchors.ApplyCastbarEffectiveSizeUnit(key, general), "combat width sync was not deferred")
            db.bars.barOutlineThickness = 0
            assert(core.UF.RefreshBorders(key) == false, "combat outline geometry did not defer")
            general[prefix .. "OffsetY"] = -31.25
            C.Config.Invalidate()
            reanchor()
            CheckSpan(liveBar, liveOwner, 7.5, 0, -27, "combat")
            liveBar.SetPoint = setPoint
            mw.world.widgets:SetCombat(false)
            mw.world:FireEvent("PLAYER_REGEN_ENABLED")
            mw:RunTimers()
            preview.Refresh(box, "test-castbar-borderless")
            CheckSpan(liveBar, liveOwner, 0, 0, -31, "deferred offset")
            CheckSpan(slot, owner, 0, 0, -31 * state.scale, "deferred preview offset")
            general[prefix .. "OffsetY"] = -27.25
            C.Config.Invalidate()
            reanchor()
            preview.Refresh(box, "test-castbar-restored-offset")
            CheckSpan(liveBar, liveOwner, 0, 0, -27, "borderless live")
            CheckSpan(slot, owner, 0, 0, -27 * state.scale, "borderless preview")

            mw.world.widgets:SetCombat(true)
            liveBar.SetPoint = function() error("castbar width mode wrote anchors during combat") end
            general[prefix .. "MatchWidth"], general[prefix .. "BarWidth"] = "manual", 140
            C.Config.Invalidate()
            reanchor()
            C.Anchors.UpdateCastbarWidthSourceSync(general)
            CheckSpan(liveBar, liveOwner, 0, 0, -27, "combat width mode")
            liveBar.SetPoint = setPoint
            mw.world.widgets:SetCombat(false)
            mw.world:FireEvent("PLAYER_REGEN_ENABLED")
            mw:RunTimers()
            assert(not liveBar:GetPoint(2) and math.abs(liveBar:GetWidth() - 140) <= 1,
                "deferred manual width left both anchors in place")
            general[prefix .. "MatchWidth"] = "unitframe"
            C.Config.Invalidate()
            reanchor()
        end
        assert(general[prefix .. "MatchWidth"] == "unitframe" and general[prefix .. "BarHeight"] == 17
            and general[prefix .. "OffsetX"] == 0.25 and general[prefix .. "OffsetY"] == -27.25,
            key .. " preview changed stored geometry")
        general[prefix .. "Detached"] = true
        C.Config.Invalidate()
        reanchor()
        preview.Refresh(box, "test-detached-castbar-width")
        assert(slot:GetPoint(1) == "CENTER" and not slot:GetPoint(2), key .. " detached preview has stale width anchors")
        assert(liveBar:GetPoint(1) == "CENTER" and not liveBar:GetPoint(2), key .. " detached bar has stale width anchors")
        general[prefix .. "Detached"], general[prefix .. "MatchWidth"] = false, "manual"
        general[prefix .. "BarWidth"] = 140
        C.Config.Invalidate()
        reanchor()
        preview.Refresh(box, "test-manual-castbar-width")
        assert(not slot:GetPoint(2) and not liveBar:GetPoint(2), key .. " manual bar still follows its unit frame")
        menu.HideSlashMenuAndMinibar(mw.win)
    end
end
if mainline then
    local cb, uf = core.Castbars, core.UF
    local db = menu.EnsureDB()
    for _, key in ipairs({ "boss", "arena" }) do
        local unit, prefix = key .. "1", key .. "Castbar"
        if core.Client.SupportsUnit(unit) then
            general[prefix .. "Detached"], general[prefix .. "MatchWidth"] = false, "unitframe"
            general[prefix .. "OffsetX"], general[prefix .. "OffsetY"] = 2, -6
            general[prefix .. "Width"] = 126
            cb.Backend.Set(key, "MSUF", general)
            cb.Config.Invalidate()
            local pool = assert(cb.Pools.kinds[key])
            local bars = assert(pool.Ensure())
            local bar, owner = assert(bars[1]), assert(uf.frames[unit])
            local bounds = assert(uf.GetNormalOutlineBounds(owner))
            -- Give the HP and embedded resource different bottoms and the owner a
            -- fractional left. These make a duplicated HP delta or HP-bottom
            -- attachment distinguishable from the painted outline.
            owner.GetRect = function() return 100.25, 50.25, 126, 30 end
            owner.GetScaledRect = function() return 100.25, 50.25, 126, 30 end
            owner.hpBar.GetRect = function() return 100.6, 56, 125.8, 24 end
            owner.hpBar.GetScaledRect = function() return 100.6, 56, 125.8, 24 end
            owner._msufBossPhysicalGeometryApplied = true
            owner.MSUFSpec.power.enabled, owner.MSUFSpec.power.embed, owner.MSUFSpec.power.detached = true, true, false
            owner._msufPowerResourceMissing = nil
            owner.targetPowerBar.GetRect = function() return 100.6, 50, 125.8, 6 end
            uf.elements.Borders.RefreshPixelGeometry(owner)
            local function Check(barFrame, reference, context, x, y, zoom)
                local p, a, rp, dx, dy = barFrame:GetPoint(1)
                local q, b, rq, ex, ey = barFrame:GetPoint(2)
                assert(a == reference and b == reference and p == "TOPLEFT" and q == "TOPRIGHT"
                    and rp == "BOTTOMLEFT" and rq == "BOTTOMRIGHT", key .. " " .. context .. " is not on both painted bottom corners")
                local step = bounds.pixelSize * bounds.effectiveScale / bar:GetEffectiveScale()
                local function nearest(value)
                    local rw = step
                    return math.floor(math.abs(value) / rw + .5) * rw * (value < 0 and -1 or 1)
                end
                local wantX, wantY = nearest(x) * zoom, (nearest(y) - cb.Pools.UNITFRAME_GAP * step) * zoom
                assert(math.abs(dx - wantX) < .001 and math.abs(ex - dx) < .001 and math.abs(dy - wantY) < .001
                    and math.abs(ey - dy) < .001, key .. " " .. context .. " lost its saved offset or three-pixel gap")
            end
            bar:UpdateAnchorBase()
            Check(bar, bounds, "runtime", 2, -6, 1)
            local hud = pool.preview:Create(1)
            pool.preview:Position(hud, 1)
            Check(hud, bounds, "edit preview", 2, -6, 1)
            assert(menu.Open("uf_" .. key) ~= false)
            mw:RunTimers()
            local box = core.UFPreview.active
            local oldScale = box:GetScale()
            box:SetScale(.8)
            box._manualZoom = 4
            core.UFPreview.Refresh(box, "pool-outline-zoom")
            local state = box._msufPreviewScene
            Check(state.mock.cast, uf.GetNormalOutlineBounds(state.mock._body), "menu preview", 2, -6, state.scale)
            box:SetScale(oldScale)
            local xp, yp = core.UFPreviewCastbar.PoolOutlineOrigin(key, general, 2, -6)
            local _, _, _, dx, dy = bar:GetPoint(1)
            local ratio = bar:GetEffectiveScale() / bounds.effectiveScale
            assert(math.abs(xp - bounds.leftOffset - dx * ratio) < .001
                and math.abs(yp - bounds.bottomOffset - dy * ratio) < .001, key .. " footprint used the HP bottom")
            menu.HideSlashMenuAndMinibar(mw.win)
            local setPoint = bar.SetPoint
            mw.world.widgets:SetCombat(true)
            bar.SetPoint = function() error(key .. " combat changed anchors") end
            general[prefix .. "OffsetY"] = -8
            cb.Config.Invalidate()
            bar:UpdateAnchorBase()
            assert(bar._msufPoolOutlineDeferred, key .. " did not defer geometry during combat")
            Check(bar, bounds, "combat", 2, -6, 1)
            bar.SetPoint = setPoint
            mw.world.widgets:SetCombat(false)
            mw.world:FireEvent("PLAYER_REGEN_ENABLED")
            mw:RunTimers()
            Check(bar, bounds, "regen", 2, -8, 1)
            general[prefix .. "OffsetY"] = -6
            -- The old positive manual width and the standalone screen centre are
            -- still single-point anchors after leaving automatic mode.
            -- Native layout can still report the previous dual-anchor width
            -- during a mode switch. Persist the manual width on the released bar.
            local getWidth = bar.GetWidth
            bar:SetWidth(77)
            local reported = cb.Pools.Snap(bar, 126)
            bar.GetWidth = function() return reported end
            general[prefix .. "MatchWidth"] = nil
            cb.Config.Invalidate()
            bar:UpdateAnchorBase()
            bar.GetWidth = getWidth
            assert(bar:GetPoint(1) ~= "CENTER" and not bar:GetPoint(2) and math.abs(bar:GetWidth() - 126) < 1)
            general[prefix .. "Detached"] = true
            cb.Config.Invalidate()
            bar:UpdateAnchorBase()
            assert(bar:GetPoint(1) == "CENTER" and not bar:GetPoint(2))
            assert(general[prefix .. "OffsetX"] == 2 and general[prefix .. "OffsetY"] == -6)
        end
    end
end
-- Cold reload and pool creation after the secure owner exists take different
-- routes. Drive actual lifecycle events and the next-frame queue on both.
local function CheckCombatPoolStartup(combatReload)
    local cold = MW.Open(root, flavor, { open = false, keepFlush = true, tocMetadata = true, beforeCore = function(world)
        MW.InstallNativeUnitInputs(world)
        world.widgets.Methods.IsProtected = function(frame) return frame.MSUFSpec ~= nil end
        world.widgets:SetCombat(combatReload)
    end })
    local w, ns = cold.world, cold.core
    local cfg, cb = cold.M.EnsureDB().general, ns.Castbars
    cfg.bossCastbarDetached, cfg.bossCastbarMatchWidth = false, "unitframe"
    cb.Backend.Set("boss", "MSUF", cfg)
    cb.Config.Invalidate()
    if combatReload then
        w:FireEvent("ADDON_LOADED", "MidnightSimpleUnitFrames")
        w:FireEvent("PLAYER_LOGIN")
        w:FireEvent("PLAYER_ENTERING_WORLD", true, false)
        cold:RunTimers()
        assert(not ns.UF.Factory.SpawnAll() and not ns.UF.frames.boss1, "combat spawned a protected owner")
    else
        assert(ns.UF.Factory.SpawnAll() and not cb.Pools.kinds.boss.Castbars(), "pool already existed")
        w.widgets:SetCombat(true)
    end
    local bar = assert(cb.Pools.kinds.boss.Ensure()[1])
    local p, relative = bar:GetPoint(1)
    if combatReload then
        assert(p == "TOPRIGHT" and relative == w.env.UIParent, "combat reload lost the missing-owner fallback")
    else
        local owner = ns.UF.frames.boss1
        assert(p == "TOPLEFT" and (relative == owner or relative == owner.MSUFNormalOutlineBounds)
            and bar:GetPoint(2) == "TOPRIGHT", "new combat castbar kept the driver placeholder")
        local original = bar.SetPoint
        bar.SetPoint = function() error("repeated combat anchor write on a recently created pool") end
        bar:UpdateAnchorBase()
        bar.SetPoint = original
    end
    w.widgets:SetCombat(false)
    w:FireEvent("PLAYER_REGEN_ENABLED")
    for _ = 1, 4 do
        cold:RunTimers()
        local scheduler = ns.Scheduler.frame
        local tick = scheduler and scheduler:GetScript("OnUpdate")
        if tick then tick(scheduler, .017) end
    end
    local owner = assert(ns.UF.frames.boss1)
    p, relative = bar:GetPoint(1)
    assert(p == "TOPLEFT" and relative == owner.MSUFNormalOutlineBounds and bar:GetPoint(2) == "TOPRIGHT",
        "regen left the boss castbar on its temporary anchor")
end
if mainline then
    CheckCombatPoolStartup(true)
    CheckCombatPoolStartup(false)
end
-- A castbar is independently scaled under UIParent. Measure its rendered
-- edges in canvas coordinates and send input to the actual editor and window.
local function CheckEditorFit()
    local world = MW.Open(root, flavor, { open = false, clientScriptBindings = true, nativeButtonLifecycle = true,
        tocMetadata = mainline, beforeCore = InstallInputs })
    local M, MSUF, env = world.M, world.core, world.env
    local C, db = MSUF.Castbars, M.EnsureDB()
    local g, units, x, y = db.general, {}, 0, 0
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function() return true end
    env.IsShiftKeyDown = function() return false end
    env.IsControlKeyDown, env.IsModifierKeyDown = env.IsShiftKeyDown, env.IsShiftKeyDown
    assert(MSUF.UF.Factory.SpawnAll())
    for _, key in ipairs({ "player", "target" }) do
        local prefix = "castbar" .. key:gsub("^%l", string.upper)
        C.Backend.Set(key, "MSUF", g)
        if key == "target" then g.castbarTargetShowTargetName = true end
        g[prefix .. "Detached"], g[prefix .. "MatchWidth"] = false, "manual"
        g[prefix .. "BarWidth"], g[prefix .. "BarHeight"] = 520, 18
        g[prefix .. "OffsetX"], g[prefix .. "OffsetY"] = 0, -78
        db[key].width, db[key].height = 240, 38
        C.Config.Invalidate()
        MSUF.UF.Config.Refresh()
        assert(MSUF.UF.Apply(key))
        local owner = assert(MSUF.UF.GetFrame(key))
        local bar = key == "player" and C.Manager.InitSafePlayerCastbar() or C.Driver.CastbarDriver_ApplyBackendState(key)
        bar = assert(C.Frames[key] or bar)
        owner:SetScale(0.6)
        bar:SetScale(1.2)
        local anchor = C.Anchors["Reanchor" .. key:gsub("^%l", string.upper) .. "CastBarBase"]
        anchor()
        units[key] = { owner = owner, bar = bar, prefix = prefix, anchor = anchor }
    end
    assert(M.Open("uf_player"))
    world:RunTimers()
    local ui, win = M.cache.uf_editor.editorUI, M.frame
    local box = ui.unitBox
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    world:RunTimers()
    local function Geometry(key, width, height)
        local p, parent, rel, ox, oy = units[key].bar:GetPoint(1)
        local body, slot = box.mock._body, box.mock.cast
        local point, frame, relative, dx, dy = slot:GetPoint(1)
        local _, _, _, bx, by = box.mock:GetPoint(1)
        assert(box.key == key and box._castScene:Frame().unit == key and frame == body and point == p and rel == relative,
            key .. " castbar followed the previous owner")
        local k = slot:GetScale()
        local w, h = slot:GetWidth() * k, slot:GetHeight() * k
        local left = bx + dx * k - (point == "BOTTOMLEFT" and body:GetWidth() * body:GetScale() or w) / 2
        local bottom = by + dy * k + (point == "CENTER" and -h or body:GetHeight() * body:GetScale()) / 2
        assert(left >= -width / 2 and left + w <= width / 2 and bottom >= -height / 2 and bottom + h <= height / 2,
            ("%s Fit clipped bar at %.1f..%.1f, %.1f..%.1f on %dx%d"):format(key, left, left + w, bottom, bottom + h, width, height))
        return table.concat({ box._mockScale, bx, by, dx, dy, w, h, p, tostring(parent), rel, ox, oy }, "/")
    end
    local function Fit(key, width, height)
        local live = units[key].bar
        local p, parent, rel, ox, oy = live:GetPoint(1)
        -- The fake screen does not resolve anchors when a parent changes size.
        win:SetSize(width + 700, height + 340)
        MW.FireScript(win, "OnSizeChanged", width + 700, height + 340)
        box.canvas:SetSize(width, height)
        box.zoomFitButton:Click("LeftButton")
        world:RunTimers()
        local ap, af, ar, ax, ay = live:GetPoint(1)
        assert(ap == p and af == parent and ar == rel and ax == ox and ay == oy, "Fit moved the live " .. key .. " bar")
        return Geometry(key, width, height)
    end
    local function Drag(key, handle, dx, dy)
        dx, dy = dx or 18, dy or 9
        assert(handle:IsVisible(), key .. " hidden " .. handle._key)
        local read = MSUF.UFPreviewSelection.ReadOffsets
        local sx, sy = read(handle)
        x, y = 1500, 710
        env.IsAltKeyDown = function() return true end -- suppress magnetic guides
        MW.FireScript(handle, "OnMouseDown", "LeftButton")
        MW.FireScript(handle, "OnDragStart", "LeftButton")
        assert(box.dragFrame._handle == handle, "wrong drag target")
        local scale = box._mockScale * units[key].bar:GetEffectiveScale()
        x, y = x + dx * scale, y + dy * scale
        MW.FireScript(box.dragFrame, "OnUpdate", 1 / 60)
        MW.FireScript(handle, "OnDragStop", "LeftButton")
        MW.FireScript(handle, "OnMouseUp", "LeftButton")
        world:RunTimers()
        local ax, ay = read(handle)
        local shownX, shownY = box._msuf2SelectionDeps.ReadOffsets(box, handle)
        assert(shownX == ax and shownY == ay, key .. " " .. handle._key .. " shows rendered position instead of the configured offsets")
        assert(ax - sx == dx and ay - sy == dy, ("%s %s drag wrote %d/%d instead of %d/%d"):format(key, handle._key, ax - sx, ay - sy, dx, dy))
    end
    env.UIParent:SetSize(2200, 1400)
    win.left, win.bottom = 100, 200
    -- A visible drop near the right edge can overflow the generous Fit
    -- padding for long labels. It must not move the bar away from the mouse.
    do
        local u = units.player
        u.owner:SetScale(1)
        u.bar:SetScale(1)
        g.castbarPlayerBarWidth, g.castbarPlayerOffsetX, g.castbarPlayerOffsetY = 271, -2, -34
        C.Config.Invalidate()
        u.anchor()
        Fit("player", 730, 870)
        local function RepaintAt(offset)
            g.castbarPlayerOffsetX = offset
            C.Config.Invalidate()
            u.anchor()
            MSUF.UFPreview.Refresh(box, "OPTIONS_APPLY_DB_IMMEDIATE")
        end
        local function CloseUp()
            box._msuf2KeepFit = nil
            -- The widget fixture does not propagate the slot's SetPoint to
            -- its hit target. Give Focus the centre the player actually sees.
            local handle, slot = box.handleCastbar, box.mock.cast
            local prior = handle.GetCenter
            function handle:GetCenter()
                local cx, cy = box.canvas:GetCenter()
                local _, _, _, bx, by = box.mock:GetPoint(1)
                local _, _, _, dx, dy = slot:GetPoint(1)
                local ratio = box.canvas:GetEffectiveScale() / self:GetEffectiveScale()
                return (cx + bx + dx * slot:GetScale()) * ratio,
                    (cy + by + (dy + slot:GetHeight() / 2) * slot:GetScale() + box.mock._body:GetHeight() * box._mockEffectiveScale / 2) * ratio
            end
            M.EditorPreview.Focus(box, handle)
            handle.GetCenter = prior
            assert(box._msuf2PartZoom and box._manualZoom, "missing automatic castbar zoom")
        end
        CloseUp()
        local zoom = box._manualZoom
        RepaintAt(-2)
        assert(box._manualZoom == zoom, "an unchanged bar lost its close-up")
        Geometry("player", 730, 870)
        RepaintAt(340)
        Geometry("player", 730, 870)
        assert(not box._manualZoom and not box._msuf2PartZoom, "castbar moved outside the close-up")
        RepaintAt(-2)
        CloseUp()
        M.EditorPreview.Materialize(box)
        RepaintAt(340)
        assert(box._manualZoom == zoom, "castbar changed the user's own zoom")
        RepaintAt(-2)
        Fit("player", 730, 870)
        local k, bx, by = box._mockScale, box._mockBaseOffsetX, box._mockBaseOffsetY
        local cast = box.mock.cast
        local right = bx + (select(4, cast:GetPoint(1)) + cast:GetWidth() / 2) * cast:GetScale()
        local dx = math.floor((365 - right - 9) / (k * box._mockRuntimeScale * box._mockCastFrameScale))
        assert(dx > 0)
        Drag("player", box.handleCastbar, dx, -210)
        Geometry("player", 730, 870)
        assert(box._mockScale == k and box._mockBaseOffsetX == bx and box._mockBaseOffsetY == by,
            "a visible castbar drop moved the whole scene")
        Fit("player", 730, 870)
        assert(not box._releasedView, "Fit kept a released castbar view")
        -- A real overflow must still refit the complete bar.
        Drag("player", box.handleCastbar, 280, 0)
        Geometry("player", 730, 870)
        assert(not box._releasedView, "clipped drop kept the old camera")
        u.owner:SetScale(.6)
        u.bar:SetScale(1.2)
        g.castbarPlayerBarWidth, g.castbarPlayerOffsetX, g.castbarPlayerOffsetY = 520, 0, -78
        C.Config.Invalidate()
        u.anchor()
    end
    for _, key in ipairs({ "player", "target" }) do
        if key == "target" then
            assert(ui:SetScope("target") and ui:SetScope("player") and ui:SetScope("target"))
            world:RunTimers()
        end
        local before = Fit(key, 350, 260)
        local scale = win:GetEffectiveScale()
        x, y = (win:GetLeft() + 200) * scale, (win:GetTop() - 8) * scale
        MW.FireScript(win, "OnDragStart", "LeftButton")
        assert(win._msuf2DraggingWindow, "title drag did not start")
        win.left, win.bottom = win.left + 71, win.bottom - 24
        x, y = x + 71 * scale, y - 24 * scale
        MW.FireScript(win, "OnUpdate", 1 / 60)
        assert(Geometry(key, 350, 260) == before, "title drag shifted the " .. key .. " bar")
        MW.FireScript(win, "OnDragStop", "LeftButton")
        world:RunTimers()
        assert(not win._msuf2DraggingWindow and Geometry(key, 350, 260) == before, "menu release shifted the " .. key .. " bar")
        Fit(key, 620, 390)
        local u = units[key]
        g[u.prefix .. "BarWidth"], g[u.prefix .. "OffsetY"] = 140, -170
        C.Config.Invalidate()
        u.anchor()
        Fit(key, 360, 185)
        for _, h in ipairs({ box.handleCastbar, box.handleCastbarIcon, box.handleCastbarText, box.handleCastbarTime }) do
            Drag(key, h)
        end
        if key == "target" then Drag(key, box.handleCastbarTarget) end
        u.owner:SetScale(1.2)
        u.bar:SetScale(0.6)
        u.anchor()
        Fit(key, 360, 185)
        Drag(key, box.handleCastbar)
        g[u.prefix .. "Detached"] = true
        C.Config.Invalidate()
        u.anchor()
        Fit(key, 420, 290)
        Drag(key, box.handleCastbar)
    end
end
CheckEditorFit()
assert(checked > 0, "no supported unit castbars exercised")
print("PASS enabled castbar footprint " .. flavor .. ": " .. checked .. " unit types, target text and animation")
