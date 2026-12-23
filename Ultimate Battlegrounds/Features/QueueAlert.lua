-- Ultimate Battlegrounds - Queue alert
-- Lists the battlegrounds you are queued for (up to three) with the time in
-- queue. When one pops: big text, and its row counts down the time left to
-- enter. Warns again shortly before it runs out.

local _, UBG = ...

local M = {
    defaults = {
        enabled = true,
        point = { "TOP", "TOP", 0, -140 },
        splash = true,
        countdown = true,
        warnAt = 20,
        showWait = true,
    },
}

local bar, popped = nil, {} -- popped[index] = true while that queue waits for you
local ROW_H, MAX_ROWS = 22, 3 -- a player can queue for 3 battlegrounds at most

local function CreateRow(i)
    local r = CreateFrame("Frame", nil, bar)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * (ROW_H + 2))
    r:SetPoint("TOPRIGHT", 0, -(i - 1) * (ROW_H + 2))
    UBG:AddBackdrop(r, 0.45)
    -- like the match timer: your faction's icon inside on the left, then the bar
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", 3, 0)
    r.icon:SetTexture(UBG.ICON) -- your faction
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.status = CreateFrame("StatusBar", nil, r)
    r.status:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 4, 0)
    r.status:SetPoint("BOTTOMRIGHT", -3, 2)
    r.status:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    r.text = r.status:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.text:SetPoint("LEFT", 4, 0)
    r.text:SetPoint("RIGHT", -4, 0)
    r.text:SetWordWrap(false)
    -- the estimate "(~5:00)": the game's font draws "~" small and high, this
    -- one draws it like a normal tilde
    r.est = r.status:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local _, size = r.text:GetFont()
    pcall(r.est.SetFont, r.est, "Fonts\\ARIALN.TTF", (tonumber(size) or 12) + 1, "")
    r.est:SetWordWrap(false)
    r.est:Hide()
    r:Hide()
    return r
end

-- The row's text, centred; est (seconds) adds "(~5:00)" after it
local function SetRowText(r, text, est)
    r.text:SetText(text)
    r.text:ClearAllPoints()
    if est and est > 0 then
        r.est:SetText("(~" .. UBG.FormatTime(est) .. ")")
        r.est:Show()
        local ew = (r.est:GetStringWidth() or 30) + 6
        r.text:SetPoint("CENTER", r.status, "CENTER", -ew / 2, 0)
        r.est:ClearAllPoints()
        r.est:SetPoint("LEFT", r.text, "RIGHT", 6, 0)
    else
        r.est:Hide()
        r.text:SetPoint("LEFT", 4, 0)
        r.text:SetPoint("RIGHT", -4, 0)
    end
end

local function Create()
    bar = CreateFrame("Frame", "UltimateBattlegroundsQueueBar", UIParent)
    bar:SetFrameStrata("DIALOG") -- above maps and panels, like the splash
    bar:SetSize(260, ROW_H)
    bar.rows = {}
    for i = 1, MAX_ROWS do bar.rows[i] = CreateRow(i) end
    UBG:AddMoverBackground(bar)
    UBG:MakeMovable(bar, M.db, function() return M.moving end)
    bar:Hide()
end

-- Shows n rows; the panel lays itself out again when the count changes.
local function SetRowCount(n)
    for i = 1, MAX_ROWS do bar.rows[i]:SetShown(i <= n) end
    local h = n > 0 and (n * ROW_H + (n - 1) * 2) or ROW_H
    local changed = bar.shownRows ~= n
    bar.shownRows = n
    bar:SetHeight(h)
    if n > 0 then bar:Show() else bar:Hide() end
    if changed and UBG.RelayoutPanel then UBG.RelayoutPanel() end
end

-- The first queue that is waiting for you to enter.
local function PoppedQueue()
    local max = UBG.Call(GetMaxBattlefieldID) or 3
    for i = 1, max do
        local status, name = UBG.Call(GetBattlefieldStatus, i)
        if status == "confirm" then return i, name end
    end
end

local function Seconds(v)
    v = tonumber(v) or 0
    if v > 1000 then v = v / 1000 end -- some clients return ms
    return v
end

-- One row: a queue that is waiting ("In queue 3:12 (~5:00)"), or one that
-- popped: the time left to enter, running out.
local warned, totals = {}, {}
local function FillRow(r, i, status, name)
    local L = UBG.L
    if status == "confirm" then
        local left = Seconds(UBG.Call(GetBattlefieldPortExpiration, i))
        local total = totals[i] or 90
        r.status:SetMinMaxValues(0, total)
        r.status:SetValue(left)
        local f = math.min(1, left / total)
        r.status:SetStatusBarColor(1 - f, 0.2 + 0.6 * f, 0.2)
        r.text:SetJustifyH("CENTER")
        SetRowText(r, (name or "?") .. "  -  " .. string.format(L.Q_LEFT, UBG.FormatTime(math.ceil(left))))
        if M.db.warnAt > 0 and left > 0 and left <= M.db.warnAt and not warned[i] then
            warned[i] = true
            if M.db.splash then UBG:Announce(string.format(L.Q_HURRY, name or "?", math.ceil(left)), { 1, 0.4, 0.1 }) end
        end
    else
        local waited = (tonumber(UBG.Call(GetBattlefieldTimeWaited, i)) or 0) / 1000
        local est = (tonumber(UBG.Call(GetBattlefieldEstimatedWaitTime, i)) or 0) / 1000
        r.status:SetMinMaxValues(0, 1)
        r.status:SetValue(est > 0 and math.min(1, waited / est) or 1)
        r.status:SetStatusBarColor(0.25, 0.45, 0.75)
        r.text:SetJustifyH("CENTER")
        SetRowText(r, (name or "?") .. "  -  " .. string.format(L.Q_WAITING, UBG.FormatTime(waited)), est)
    end
end

-- Every queue you are in (waiting or popped), at most three rows.
local function Refresh()
    if not bar or M.testing or M.moving or not UBG.db.locked then return end
    local n = 0
    local max = math.min(UBG.Call(GetMaxBattlefieldID) or 3, MAX_ROWS)
    -- inside a battleground the panel is about the match: no queue rows
    if UBG.bg then max = 0 end
    -- the panel shows the PvP gear instead
    if UBG.gearMode then max = 0 end
    for i = 1, max do
        local status, name = UBG.Call(GetBattlefieldStatus, i)
        local show = status == "queued" or (status == "confirm" and M.db.countdown)
        if show and n < MAX_ROWS then
            n = n + 1
            FillRow(bar.rows[n], i, status, name)
        end
    end
    SetRowCount(n)
end

M.Refresh = Refresh -- the gear list closing brings the rows back at once

local function OnUpdate(self, elapsed)
    self.t = (self.t or 0) + elapsed
    if self.t < 0.1 then return end
    self.t = 0
    Refresh()
end

local function OnPop(i, name)
    local L = UBG.L
    warned[i] = nil
    if M.db.splash then UBG:Announce(string.format(L.Q_POP, name or "?"), { 0.3, 1, 0.3 }) end
    totals[i] = math.max(Seconds(UBG.Call(GetBattlefieldPortExpiration, i) or 90), 1)
    -- the map panel pops up too: the countdown sits where the match timer
    -- will be once you are in
    local mw = UBG.modules.MapWindow
    if mw and mw.enabled and mw.Open and not mw:IsOpen() then
        M.openedPanel = true
        pcall(mw.Open, mw)
    end
end

local events = CreateFrame("Frame")
local hadQueue -- nil until the first check after login / reload
events:SetScript("OnEvent", function(_, event)
    if not M.enabled then return end
    local max = UBG.Call(GetMaxBattlefieldID) or 3
    local anyQueue = false
    for i = 1, max do
        local status, name = UBG.Call(GetBattlefieldStatus, i)
        if status == "queued" or status == "confirm" then anyQueue = true end
        if status == "confirm" then
            if not popped[i] then popped[i] = true; OnPop(i, name) end
        else
            popped[i] = nil
            warned[i] = nil
            totals[i] = nil
        end
    end
    Refresh()
    -- signing up for the first battleground opens the panel with the queue
    -- list (not on login / reload with queues already running)
    if anyQueue and hadQueue == false and event ~= "PLAYER_ENTERING_WORLD"
        and not UBG.bg and not UBG.Call(IsInInstance) then
        local mw = UBG.modules.MapWindow
        if mw and mw.enabled and mw.Open and not mw:IsOpen() then
            M.openedPanel = true
            pcall(mw.Open, mw)
        end
    end
    hadQueue = anyQueue
    -- all queues gone without going in (left, declined, ran out): close the
    -- panel again if it only opened for them. Once inside, it stays as usual.
    if M.openedPanel and not anyQueue then
        M.openedPanel = nil
        local mw = UBG.modules.MapWindow
        if mw and not UBG.bg and not UBG.Call(IsInInstance) then pcall(mw.Close, mw) end
    end
end)

function M:Enable()
    if not bar then Create() end
    bar:SetScript("OnUpdate", OnUpdate) -- runs while a queue is listed
    events:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    if not M.bgHooked then
        M.bgHooked = true
        UBG:On("BG_ENTER", function() if M.enabled then Refresh() end end)
        UBG:On("BG_LEAVE", function() if M.enabled then Refresh() end end)
    end
    Refresh()
end

function M:Disable()
    events:UnregisterAllEvents()
    if bar then bar:Hide() end
end

local function ShowExample()
    local L = UBG.L
    local r1, r2 = bar.rows[1], bar.rows[2]
    r1.status:SetMinMaxValues(0, 90); r1.status:SetValue(57)
    r1.status:SetStatusBarColor(0.4, 0.7, 0.2)
    SetRowText(r1, L.BG_WSG .. "  -  " .. string.format(L.Q_LEFT, UBG.FormatTime(57)))
    r2.status:SetMinMaxValues(0, 1); r2.status:SetValue(0.6)
    r2.status:SetStatusBarColor(0.25, 0.45, 0.75)
    SetRowText(r2, L.BG_AB .. "  -  " .. string.format(L.Q_WAITING, UBG.FormatTime(192)), 300)
    SetRowCount(2)
end

function M:SetLocked(locked)
    UBG:ApplyLock(bar, locked and not self.moving)
    if not locked then ShowExample()
    elseif not self.testing then
        Refresh()
    end
end

function M:SetMoving(on)
    self.moving = on
    self:SetLocked(UBG.db.locked and not on)
end

function M:SetTest(on)
    self.testing = on
    if on then
        ShowExample()
    else
        self:SetLocked(UBG.db.locked)
    end
end

UBG:RegisterModule("QueueAlert", M)
