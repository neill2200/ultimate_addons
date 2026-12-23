----------------------------------------------------------------------
-- UP: Time
-- Shows the current time of the player's computer. The tooltip shows the full local date and
-- time and the server (realm) date and time.
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local T = {
    key = "time",
    name = "UP: Time",
    order = 6,
    icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    defaultArea = "RIGHT",
    tooltipBar = true,
    tooltipSide = true,
}
ns.Time = T

local function Is12() return ns.db and ns.db.time12 end

-- formats a time of day according to the chosen layout (24h or 12h); short = narrow side panel
local function Fmt(h, m, sec, short)
    local suffix = ""
    if Is12() then
        local pm = h >= 12
        h = h % 12
        if h == 0 then h = 12 end
        if not short then suffix = pm and " PM" or " AM" end   -- no AM/PM on the narrow side panel
        local t = string.format("%d:%02d", h, m)
        if sec then t = t .. string.format(":%02d", sec) end
        return t .. suffix
    end
    local t = string.format("%02d:%02d", h, m)
    if sec then t = t .. string.format(":%02d", sec) end
    return t
end

local function LocalTime(sec, short)
    local t = date("*t")
    return Fmt(t.hour, t.min, sec and t.sec or nil, short)
end

function T.GetText()
    return LocalTime(false, false)
end

function T.GetSideText()
    return LocalTime(false, true)
end

-- server date and time as text (realm time)
local function ServerTime()
    if C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
        local ok, t = pcall(C_DateAndTime.GetCurrentCalendarTime)
        if ok and t and t.year then
            local sec = tonumber(date("%S")) or 0
            return string.format("%04d-%02d-%02d ", t.year, t.month, t.monthDay) .. Fmt(t.hour, t.minute, sec)
        end
    end
    if GetGameTime then
        local h, m = GetGameTime()
        return date("%Y-%m-%d") .. " " .. Fmt(h, m)
    end
end

function T.Tooltip(_, tt)
    tt:AddLine("UP: Time", 1, 0.82, 0)
    tt:AddDoubleLine(L["Local time"], date("%Y-%m-%d ") .. LocalTime(true), 1, 1, 1, 1, 1, 1)
    local day = date("%A")
    if day and day ~= "" then tt:AddDoubleLine(" ", day, 1, 1, 1, 0.7, 0.7, 0.7) end
    local server = ServerTime()
    if server then tt:AddDoubleLine(L["Server time"], server, 1, 1, 1, 1, 1, 1) end
end

function T.BuildSettings()
    return {
        { kind = "label", text = L["Time format:"] },
        { kind = "radio", text = L["24-hour"], checked = not Is12(),
          func = function() ns.db.time12 = nil; ns.Refresh() end },
        { kind = "radio", text = L["12-hour (AM/PM)"], checked = Is12() and true or false,
          func = function() ns.db.time12 = true; ns.Refresh() end },
    }
end

-- refresh the panel when the minute changes
local lastText
local acc = 0
local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 1 then return end
    acc = 0
    if not ns.ready or not ns.IsFeatureShown(T) then return end
    local text = T.GetText()
    if text ~= lastText then
        lastText = text
        ns.Refresh()
    end
end)

ns.RegisterFeature(T)
