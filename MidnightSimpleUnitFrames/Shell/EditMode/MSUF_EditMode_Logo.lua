-- The sound is shared with both setup windows. The logo belongs to the first native Edit Mode session.
local addonName, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/EditMode/MSUF_EditMode_Logo.lua")
local EM2 = MSUF.EditModeController
local Intro = {}
EM2.LogoIntro = Intro

local MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local GREETING = "MSUF_MoonwellLight.mp3"
local CUES = { choose = "MSUF_SetupChoose.ogg", step = "MSUF_SetupStep.ogg", done = "MSUF_SetupDone.ogg" }
local soundPlayed, logoShown = false, false
local frame, reveal, light, shimmer

-- Without a cue: the greeting, once per session. "choose", "step" and "done" answer the player in a setup.
function MSUF.PlaySetupSound(cue)
    if not cue and soundPlayed or MSUF.Util.InCombat() then return false end
    local general = MSUF_DB and MSUF_DB.general
    if (general and general.muteMenuSounds) or not PlaySoundFile then return false end
    if not cue then soundPlayed = true end
    return PlaySoundFile(MEDIA .. (CUES[cue] or GREETING), "SFX")
end

local function Fade(group, order, from, to, duration, delay)
    local step = group:CreateAnimation("Alpha")
    step:SetOrder(order)
    step:SetFromAlpha(from)
    step:SetToAlpha(to)
    step:SetDuration(duration)
    step:SetStartDelay(delay)
    step:SetSmoothing("IN_OUT")
end

local function Badge(layer, file, size)
    local texture = PixelLayoutRegion(frame:CreateTexture(nil, layer))
    texture:SetTexture(MEDIA .. file)
    texture:SetSize(size, size)
    texture:SetPoint("CENTER", frame, "CENTER")
    if texture.SetSnapToPixelGrid then
        texture:SetSnapToPixelGrid(false)
        texture:SetTexelSnappingBias(0)
    end
    return texture
end

function Intro.Stop()
    if not frame then return end
    reveal:Stop()
    shimmer:Stop()
    frame:Hide()
    light:SetTexture(nil)
    frame, reveal, light, shimmer = nil, nil, nil, nil
end

function Intro.Play()
    if logoShown or EM2.Util.IsConfigCombatLocked() then return false end
    logoShown = true
    if not EM2.Util.EntryMotionEnabled() then
        MSUF.PlaySetupSound()
        return false
    end

    frame = PixelLayoutRegion(CreateFrame("Frame", "MSUF_EM2_LogoIntro", UIParent))
    frame:Hide()
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetFrameLevel(860)
    frame:SetSize(152, 152)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 18)
    frame:EnableMouse(false)

    Badge("ARTWORK", "MSUF_EditModeIcon.png", 152)
    light = Badge("OVERLAY", "MSUF_EditModeLichtlauf.png", 192)
    light:SetBlendMode("ADD")
    -- Moonwell at 60 fps. The reflections meet at frame 38 and the comet crests at frame 90.
    shimmer = light:CreateAnimationGroup()
    local flip = shimmer:CreateAnimation("FlipBook")
    flip:SetFlipBookRows(16)
    flip:SetFlipBookColumns(16)
    flip:SetFlipBookFrames(228)
    flip:SetDuration(3.8)
    flip:SetSmoothing("NONE")
    reveal = frame:CreateAnimationGroup()
    Fade(reveal, 1, 0, 1, 0.225, 0)
    Fade(reveal, 2, 1, 0, 1.595, 1.98)
    reveal:SetScript("OnFinished", Intro.Stop)
    frame:Show()
    MSUF.PlaySetupSound()
    reveal:Play()
    shimmer:Play()
    return true
end

MSUF.ExportPublic("MSUF_PlayEditModeLogoIntro", Intro.Play)
MSUF.ExportPublic("MSUF_StopEditModeLogoIntro", Intro.Stop)
