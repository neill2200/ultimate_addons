-- Ultimate Quest - debug window
-- A window with copyable text for the debug commands (/uq tracker, /uq zone,
-- /uq prof, /uq api, /uq sparkle, /uq quest <id>) and /uq log, which collects
-- the live debug output of the tooltips. While the window is open the addon's
-- chat output goes into it instead of the chat; closing it brings the chat back.

local _, ns = ...
local L = ns.L

local frame, edit, lines = nil, nil, {}
local origPrint, prevDebug
local MAX_LINES = 600

local function Plain(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|H.-|h(.-)|h", "%1")
    return text
end

local function Refresh()
    if not edit then return end
    edit:SetText(table.concat(lines, "\n"))
    edit:SetCursorPosition(0)
    if frame and frame.scroll then
        C_Timer.After(0, function() frame.scroll:SetVerticalScroll(frame.scroll:GetVerticalScrollRange()) end)
    end
end

local function Append(text)
    for part in (Plain(text) .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = part
    end
    while #lines > MAX_LINES do table.remove(lines, 1) end
    Refresh()
end

local function StartCapture()
    if origPrint then return end
    origPrint = print
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        Append(table.concat(parts, " "))
    end
end

local function StopCapture()
    if origPrint then
        print = origPrint
        origPrint = nil
    end
end

local function Build()
    frame = CreateFrame("Frame", "UltimateQuestDebugWindow", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(640, 420)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
        })
        frame:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
        frame:SetBackdropBorderColor(0.4, 0.35, 0.2, 1)
    end

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOPLEFT", 12, -10)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 12, 14)
    hint:SetText(L.DBG_HINT)

    local clear = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    clear:SetSize(90, 22)
    clear:SetPoint("BOTTOMRIGHT", -12, 10)
    clear:SetText(L.DBG_CLEAR)
    clear:SetScript("OnClick", function() wipe(lines); Refresh() end)

    local select = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    select:SetSize(110, 22)
    select:SetPoint("RIGHT", clear, "LEFT", -6, 0)
    select:SetText(L.DBG_SELECT_ALL)
    select:SetScript("OnClick", function() edit:SetFocus(); edit:HighlightText() end)

    local scroll = CreateFrame("ScrollFrame", "UltimateQuestDebugScroll", frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -34)
    scroll:SetPoint("BOTTOMRIGHT", -32, 40)
    frame.scroll = scroll

    edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
    edit:SetWidth(580)
    edit:SetTextInsets(2, 2, 2, 2)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(edit)

    tinsert(UISpecialFrames, "UltimateQuestDebugWindow")
    frame:SetScript("OnHide", function()
        StopCapture()
        if prevDebug ~= nil then ns.debug = prevDebug; prevDebug = nil end
    end)
end

-- Opens the window (empty) and sends the addon's output to it.
-- withDebug: also switches the live tooltip debug output on while it is open.
function ns.OpenDebugWindow(title, withDebug)
    if not frame then Build() end
    wipe(lines)
    frame.title:SetText(title or L.DBG_TITLE)
    if withDebug and prevDebug == nil then
        prevDebug = ns.debug or false
        ns.debug = true
    end
    frame:Show()
    StartCapture()
    Refresh()
end

-- Runs a command that prints with print / ns:Print into the window.
function ns.RunInDebugWindow(title, fn)
    ns.OpenDebugWindow(title, false)
    local ok, err = pcall(fn)
    if not ok then Append("error: " .. tostring(err)) end
    if #lines == 0 then Append("(nothing was printed)") end
end
