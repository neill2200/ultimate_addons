-- Ultimate Battlegrounds - Match timer
-- A small bar: "Gates open in 0:42" before the start, then "Match: 12:34".
-- In Arathi Basin and Darkspear Islands the same row shows who wins when
-- (from the win prediction) with a button that posts it to the chat.

local _, UBG = ...

local M = {
    defaults = {
        enabled = true,
        point = { "TOP", "TOP", 0, -60 },
        gates = true,
        elapsed = true,
        scale = 1,
    },
}

local frame

local function Create()
    frame = CreateFrame("Frame", "UltimateBattlegroundsTimer", UIParent)
    frame:SetSize(170, 22)
    UBG:AddBackdrop(frame, 0.45)
    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.text:SetPoint("LEFT", 6, 0)
    frame.text:SetPoint("RIGHT", -6, 0)
    frame.text:SetJustifyH("CENTER")
    frame.text:SetWordWrap(false)
    -- who wins when, on the right, with the post button after it
    frame.report = frame:CreateTexture(nil, "ARTWORK")
    frame.report:SetSize(14, 14)
    frame.report:SetPoint("RIGHT", -5, 0)
    frame.report:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    frame.report:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    frame.report:Hide()
    frame.win = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.win:SetPoint("RIGHT", frame.report, "LEFT", -5, 0)
    frame.win:SetJustifyH("RIGHT")
    frame.win:SetWordWrap(false)
    frame.win:Hide()
    UBG:AddMoverBackground(frame)
    UBG:MakeMovable(frame, M.db, function() return M.moving end)
    frame:Hide()
end

-- The post button: a secure macro button laid over the watch icon (a
-- chat message from an addon click is blocked in battlegrounds). It can
-- only be moved and changed out of combat.
local postBtn
local function PostButton()
    if postBtn then return postBtn end
    postBtn = CreateFrame("Button", "UltimateBattlegroundsWinReport", UIParent, "SecureActionButtonTemplate")
    postBtn:SetFrameStrata("HIGH")
    postBtn:SetFrameLevel(80)
    postBtn:RegisterForClicks("AnyUp", "AnyDown")
    postBtn:SetAttribute("type", "macro")
    local hl = postBtn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.2)
    postBtn:SetScript("OnEnter", function(b)
        local L = UBG.L
        GameTooltip:SetOwner(b, "ANCHOR_TOP")
        GameTooltip:AddLine(L.WIN_POST, 1, 0.82, 0)
        if b.msg then GameTooltip:AddLine(string.format(L.OBJ_BTN_POSTS, "Ultimate BGs - " .. b.msg), 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    postBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    postBtn:Hide()
    return postBtn
end

local function PlacePost(msg)
    if InCombatLockdown() then return end
    -- the post itself is in English (the line on screen stays translated)
    local w = UBG.modules.WinTimer
    if msg and w and w.ChatText then msg = w.ChatText() or msg end
    local icon = frame.report
    -- placed as soon as the icon is there (also before there is anything
    -- to post), so it is ready when a fight starts
    local show = icon:IsVisible() and not M.testing
    if not show then
        if postBtn then postBtn:Hide() end
        return
    end
    local b = PostButton()
    local l, r, t, bt = icon:GetLeft(), icon:GetRight(), icon:GetTop(), icon:GetBottom()
    if not (l and r and t and bt) then b:Hide(); return end
    local sc = icon:GetEffectiveScale() / UIParent:GetEffectiveScale()
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (l - 1) * sc, (t + 1) * sc)
    b:SetSize((r - l + 2) * sc, (t - bt + 2) * sc)
    if b.msg ~= msg then
        b.msg = msg
        b:SetAttribute("macrotext", msg and ("/i Ultimate BGs - " .. msg) or "")
    end
    b:Show()
end

-- Match time on the left and who wins on the right (the time is on the left
-- from the gate countdown on in AB/DI), or the match time alone in the middle
-- Arathi Basin / Darkspear Islands with the prediction on: the post icon is
-- there from the start (dimmed while there is nothing to post)
local function WinBG()
    local w, bg = UBG.modules.WinTimer, UBG.bg
    return w and w.enabled and bg and (bg.key == "AB" or bg.key == "DI") and true or false
end

local function ShowWin(msg, started)
    local icon = msg ~= nil or WinBG()
    frame.win:SetShown(msg ~= nil)
    frame.report:SetShown(icon)
    if frame.report.SetDesaturated then frame.report:SetDesaturated(msg == nil) end
    frame.report:SetAlpha(msg and 1 or 0.35)
    frame.text:ClearAllPoints()
    frame.text:SetPoint("LEFT", 6, 0)
    if msg then
        frame.win:SetText(msg)
        local wt = M.winSide == "Horde" and { 1, 0.35, 0.3 } or { 0.4, 0.6, 1 }
        frame.win:SetTextColor(wt[1], wt[2], wt[3])
        frame.text:SetPoint("RIGHT", frame.win, "LEFT", -8, 0)
        frame.text:SetJustifyH("LEFT")
    elseif icon then
        frame.text:SetPoint("RIGHT", frame.report, "LEFT", -6, 0)
        -- AB/DI: gate countdown and match time sit on the left from the start
        frame.text:SetJustifyH("LEFT")
    else
        frame.text:SetPoint("RIGHT", -6, 0)
        frame.text:SetJustifyH("CENTER")
    end
end

local function WinMessage()
    local w = UBG.modules.WinTimer
    local cur = w and w.enabled and w.current
    M.winSide = cur and cur.side
    return cur and w.Text(cur) or nil
end

local function Tick(self, elapsed)
    self.t = (self.t or 0) + elapsed
    if self.t < 0.2 then return end
    self.t = 0
    if M.testing or M.moving or not UBG.db.locked then return end
    local bg, L = UBG.bg, UBG.L
    if not bg then self:Hide(); ShowWin(nil); PlacePost(nil); return end
    if not bg.startedAt then
        ShowWin(nil); PlacePost(nil)
        if not M.db.gates then self:Hide(); return end
        self:Show()
        if bg.gatesAt then
            self.text:SetText(string.format(L.T_GATES, UBG.FormatTime(math.max(0, bg.gatesAt - GetTime()))))
        else
            self.text:SetText(L.T_GATES_SOON)
        end
        self.text:SetTextColor(1, 0.82, 0)
    else
        if not M.db.elapsed then self:Hide(); return end
        self:Show()
        self.text:SetText(string.format(L.T_RUNNING, UBG.FormatTime(UBG.MatchTime())))
        local msg = not bg.endedAt and WinMessage() or nil
        ShowWin(msg, true)
        PlacePost(msg)
        if bg.endedAt then self.text:SetTextColor(0.6, 0.6, 0.6) else self.text:SetTextColor(1, 1, 1) end
    end
end

local driver = CreateFrame("Frame")
M.driver = driver -- for tests

function M:ApplySettings()
    if frame then frame:SetScale(self.db.scale) end
end

function M:Enable()
    if not frame then Create() end
    self:ApplySettings()
    driver:SetScript("OnUpdate", function(_, e) if frame then Tick(frame, e) end end)
end

function M:Disable()
    driver:SetScript("OnUpdate", nil)
    if frame then frame:Hide() end
    if postBtn and not InCombatLockdown() then postBtn:Hide() end
end

local function ShowExample()
    frame:Show()
    local msg = WinMessage()
    if msg then
        frame.text:SetText(string.format(UBG.L.T_RUNNING, UBG.FormatTime(114)))
        frame.text:SetTextColor(1, 1, 1)
    else
        frame.text:SetText(UBG.L.T_TEST)
        frame.text:SetTextColor(1, 0.82, 0)
    end
    ShowWin(msg)
    PlacePost(nil)
end

function M:SetLocked(locked)
    UBG:ApplyLock(frame, locked and not self.moving)
    if not locked then ShowExample() elseif not self.testing and not UBG.bg then frame:Hide() end
end

function M:SetMoving(on)
    self.moving = on
    self:SetLocked(UBG.db.locked and not on)
end

function M:SetTest(on)
    self.testing = on
    if on then ShowExample() else self:SetLocked(UBG.db.locked) end
end

UBG:RegisterModule("MatchTimer", M)
