-- Ultimate Battlegrounds - Log window
-- Debug output (/ubg stats, /ubg bginfo, the battleground messages of
-- /ubg bglog) goes to a window of its own in the settings' look instead of
-- the chat. The text can be selected and copied (Select all, then Ctrl+C).
--   UBG:Log(text)          adds a line (with the time)
--   UBG:RunLogged(fn, ...) runs fn; everything it prints goes to the log
--   UBG:ShowLog()          opens the window (/ubg log)

local _, UBG = ...

local MAX_LINES = 500
local lines = {}
local win

local function Plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end

local function Refresh()
    if not (win and win:IsShown()) then return end
    local text = #lines > 0 and table.concat(lines, "\n") or UBG.L.LOG_EMPTY
    win.text = text
    win.edit:SetText(text)
    win.count:SetText(string.format(UBG.L.LOG_COUNT, #lines))
    -- newest at the bottom: scroll there once the text is laid out
    C_Timer.After(0, function()
        if win:IsShown() then
            win.scroll:SetVerticalScroll(math.max(0, win.scroll:GetVerticalScrollRange() or 0))
        end
    end)
end

function UBG:Log(text)
    for line in (Plain(text) .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = date("%H:%M:%S") .. "  " .. line
    end
    while #lines > MAX_LINES do table.remove(lines, 1) end
    Refresh()
end

function UBG:ClearLog()
    wipe(lines)
    Refresh()
end

local function Create()
    local Art = UBG.Art
    local L = UBG.L
    win = Art.ArtFrame(UIParent, "Frame", 12)
    _G.UltimateBattlegroundsLog = win
    win:SetSize(640, 400)
    win:SetPoint("CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if UISpecialFrames then table.insert(UISpecialFrames, "UltimateBattlegroundsLog") end

    -- title bar and close button, as in the settings window
    local bar = Art.ArtBar(win, "Frame", "TitleBar", 30, Art.TITLE_CAP, 32, 512)
    bar:SetPoint("TOPLEFT", 44, -8)
    bar:SetPoint("TOPRIGHT", -44, -8)
    local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("CENTER", win, "TOP", 0, -23)
    title:SetText(L.LOG_TITLE)
    local close = Art.StepButton(win, "StepClose", 24)
    close:SetPoint("CENTER", win, "TOPRIGHT", -24, -23)
    close:SetFrameLevel(bar:GetFrameLevel() + 5)
    close:SetScript("OnClick", function() win:Hide() end)

    -- the text: a read-only edit box (selectable, copyable) in a scroll frame
    local content = Art.ArtFrame(win, "Panel", 12)
    content:SetPoint("TOPLEFT", 12, -48)
    content:SetPoint("BOTTOMRIGHT", -12, 44)
    local scroll = CreateFrame("ScrollFrame", nil, content)
    scroll:SetPoint("TOPLEFT", 12, -10)
    scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    Art.CreateScrollBar(scroll, content)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal or GameFontHighlight)
    edit:SetWidth(560)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus(); win:Hide() end)
    edit:SetScript("OnTextChanged", function(self, user)
        if user and win.text and self:GetText() ~= win.text then self:SetText(win.text) end
    end)
    scroll:SetScrollChild(edit)
    scroll:SetScript("OnSizeChanged", function(self, w) edit:SetWidth(math.max(100, (w or self:GetWidth()) - 4)) end)
    win.scroll, win.edit = scroll, edit

    -- buttons along the bottom
    local function Button(text, tip, onClick)
        local b = Art.ArtButton(win, 130, 24)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
        if tip then
            b:HookScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(tip, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            b:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return b
    end
    local sel = Button(L.LOG_SELECT, L.LOG_SELECT_TIP, function() edit:SetFocus(); edit:HighlightText() end)
    sel:SetPoint("BOTTOMLEFT", 14, 12)
    local clear = Button(L.LOG_CLEAR, nil, function() UBG:ClearLog() end)
    clear:SetPoint("LEFT", sel, "RIGHT", 8, 0)
    local stats = Button(L.LOG_STATS, nil, function() UBG:RunLogged(UBG.modules.MatchStats.Debug) end)
    stats:SetPoint("LEFT", clear, "RIGHT", 8, 0)
    local rec = Button("", L.LOG_RECORD_TIP, nil)
    rec:SetPoint("LEFT", stats, "RIGHT", 8, 0)
    local function RecText()
        local o = UBG.modules.Objectives
        rec:SetText((o and o.db and o.db.log) and L.LOG_RECORD_STOP or L.LOG_RECORD)
    end
    rec:SetScript("OnClick", function()
        local o = UBG.modules.Objectives
        if o and o.db then
            o.db.log = not o.db.log
            UBG:Log(o.db.log and L.LOG_RECORD_ON or L.LOG_RECORD_OFF)
        end
        RecText()
    end)
    win.count = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.count:SetPoint("BOTTOMRIGHT", -18, 18)

    win:SetScript("OnShow", function() RecText(); Refresh() end)
    win:Hide()
end

function UBG:ShowLog()
    if not win then Create() end
    win:Show()
end

function UBG:ToggleLog()
    if win and win:IsShown() then win:Hide() else self:ShowLog() end
end

-- Runs fn with UBG:Print going to the log, then opens the window.
function UBG:RunLogged(fn, ...)
    self.logging = true
    local ok, err = pcall(fn, ...)
    self.logging = false
    if not ok then self:Log("ERROR: " .. tostring(err)) end
    self:ShowLog()
end
