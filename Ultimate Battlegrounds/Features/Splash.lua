-- Ultimate Battlegrounds - Announcer
-- Big text in the middle of the screen for the match start,
-- victory and defeat. The other features use UBG:Announce() for their
-- alerts (queue pop, flag events, bases), so they all look the same.

local _, UBG = ...

local M = {
    defaults = {
        enabled = true,
        point = { "CENTER", "CENTER", 0, 180 },
        textSize = 40,
        hold = 3,
        events = { start = true, win = true, loss = true },
    },
}

-- No sounds of its own: the game already plays them for these events.

local frame, text, sub

local function Create()
    frame = CreateFrame("Frame", "UltimateBattlegroundsSplash", UIParent)
    frame:SetSize(600, 90)
    frame:SetFrameStrata("DIALOG")
    text = frame:CreateFontString(nil, "OVERLAY")
    text:SetPoint("CENTER", 0, 10)
    sub = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    sub:SetPoint("TOP", text, "BOTTOM", 0, -4)
    UBG:AddMoverBackground(frame)
    UBG:MakeMovable(frame, M.db, function() return M.moving end)
    frame:SetAlpha(0)
    frame:Hide()
end

function M:ApplySettings()
    if not text then return end
    UBG.SetMultiFont(text, self.db.textSize, "THICKOUTLINE")
    UBG.SetMultiFont(sub, math.max(12, math.floor(self.db.textSize * 0.45)), "OUTLINE")
    frame:SetHeight(self.db.textSize * 2.2)
end

local token = 0

-- Hides it at once and cancels a pending fade-out (the fade would show the
-- frame again for a moment).
local function HideNow()
    token = token + 1
    if not frame then return end
    if UIFrameFadeRemoveFrame then pcall(UIFrameFadeRemoveFrame, frame) end
    frame:SetAlpha(0)
    frame:Hide()
end
-- Shows big text. color = { r, g, b }, detail = smaller second line.
function UBG:Announce(msg, color, detail)
    if not (M.enabled and frame) then return end
    color = color or { 1, 0.82, 0 }
    text:SetText(msg or "")
    text:SetTextColor(color[1], color[2], color[3])
    sub:SetText(detail or "")
    frame:Show()
    frame:SetAlpha(1)
    token = token + 1
    local mine = token
    C_Timer.After(M.db.hold, function()
        if mine ~= token or M.moving then return end
        if UIFrameFadeOut then
            UIFrameFadeOut(frame, 0.6, 1, 0)
            C_Timer.After(0.65, function() if mine == token and not M.moving then frame:Hide() end end)
        else
            frame:Hide()
        end
    end)
end

local function OnStart()
    if M.enabled and M.db.events.start then
        UBG:Announce(UBG.L.AN_START, { 1, 0.3, 0.1 }, UBG.bg and UBG.bg.name)
    end
end

local function OnEnd(won)
    if not M.enabled or won == nil then return end
    if won and M.db.events.win then
        UBG:Announce(UBG.L.AN_WIN, { 1, 0.82, 0 }, UBG.bg and UBG.bg.name)
    elseif not won and M.db.events.loss then
        UBG:Announce(UBG.L.AN_LOSS, { 0.8, 0.1, 0.1 }, UBG.bg and UBG.bg.name)
    end
end

local hooked = false
function M:Enable()
    if not frame then Create() end
    self:ApplySettings()
    if not hooked then
        hooked = true
        UBG:On("BG_START", OnStart)
        UBG:On("BG_END", OnEnd)
    end
end

function M:Disable()
    HideNow()
end

function M:SetLocked(locked)
    UBG:ApplyLock(frame, locked and not self.moving)
    if not locked then
        frame:Show(); frame:SetAlpha(1)
        text:SetText(UBG.L.AN_WIN); text:SetTextColor(1, 0.82, 0); sub:SetText(UBG.L.S_ANNOUNCER)
    elseif not self.testing then
        HideNow()
    end
end

function M:SetMoving(on)
    self.moving = on
    self:SetLocked(UBG.db.locked and not on)
end

function M:SetTest(on)
    self.testing = on
    if on then
        UBG:Announce(UBG.L.AN_WIN, { 1, 0.82, 0 }, UBG.L.BG_WSG)
    elseif UBG.db.locked and not self.moving then
        HideNow()
    end
end

UBG:RegisterModule("Announcer", M)
