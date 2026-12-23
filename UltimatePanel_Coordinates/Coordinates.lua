----------------------------------------------------------------------
-- UP: Coordinates
-- Shows the character's position on the current map (e.g. 45.2, 67.8).
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local C = {
    key = "coordinates",
    name = "UP: Coordinates",
    order = 9,
    defaultArea = "RIGHT",
    icon = "Interface\\Icons\\INV_Misc_Map_01",
    tooltipBar = true,
    tooltipSide = true,
}
ns.Coordinates = C

-- returns mapID, x, y (x and y in percent), or nil when the game gives no position (instances ...)
local function Position()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local ok, mapID, x, y = pcall(function()
        local id = C_Map.GetBestMapForUnit("player")
        if not id then return end
        local pos = C_Map.GetPlayerMapPosition(id, "player")
        if not pos then return end
        local px, py = pos:GetXY()
        if issecretvalue and (issecretvalue(px) or issecretvalue(py)) then return end
        return id, px, py
    end)
    if not ok or not mapID or not x or not y then return end
    if x == 0 and y == 0 then return end
    return mapID, x * 100, y * 100
end

function C.GetText()
    local _, x, y = Position()
    if not x then return "|cff888888--, --|r" end
    return string.format("%.1f, %.1f", x, y)
end

-- narrow left/right panel: whole numbers only
function C.GetSideText()
    local _, x, y = Position()
    if not x then return "|cff888888--|r" end
    return string.format("%d/%d", x + 0.5, y + 0.5)
end

function C.Tooltip(_, tt)
    tt:AddLine("UP: Coordinates", 1, 0.82, 0)
    local mapID, x, y = Position()
    local zone
    if mapID and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        zone = info and info.name
    end
    zone = zone or GetRealZoneText and GetRealZoneText()
    if zone and zone ~= "" then tt:AddDoubleLine(L["Zone"], zone, 1, 1, 1, 1, 1, 1) end
    local sub = GetSubZoneText and GetSubZoneText()
    if sub and sub ~= "" and sub ~= zone then tt:AddDoubleLine(L["Subzone"], sub, 1, 1, 1, 1, 1, 1) end
    if x then
        tt:AddDoubleLine(L["Position"], string.format("%.1f, %.1f", x, y), 1, 1, 1, 1, 1, 1)
    else
        tt:AddLine(L["No position available"], 0.7, 0.7, 0.7)
    end
    tt:AddLine(L["Click to send your position to chat"], 0.7, 0.7, 0.7)
end

-- refresh the panel when the position changes
local lastText
local acc = 0
local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.2 then return end
    acc = 0
    if not ns.ready or not ns.IsFeatureShown(C) then return end
    local text = C.GetText()
    if text ~= lastText then
        lastText = text
        ns.Refresh()
    end
end)

----------------------------------------------------------------------
-- Click: small menu to send the coordinates to Say / Party / Raid
----------------------------------------------------------------------
local pop, popCatcher

local function Zone()
    local zone
    local mapID = Position()
    if mapID and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        zone = info and info.name
    end
    zone = zone or (GetRealZoneText and GetRealZoneText())
    return zone
end

local function Send(channel)
    local _, x, y = Position()
    if not x then
        print("|cffffd100UP|r " .. L["No position available"])
        return
    end
    if channel == "PARTY" and not (IsInGroup and IsInGroup()) then
        print("|cffffd100UP|r " .. L["You are not in a party."])
        return
    end
    if channel == "RAID" and not (IsInRaid and IsInRaid()) then
        print("|cffffd100UP|r " .. L["You are not in a raid."])
        return
    end
    local zone = Zone()
    local msg = string.format("%.1f, %.1f", x, y)
    if zone and zone ~= "" then msg = zone .. " (" .. msg .. ")" end
    if channel == "SAY" then
        -- Blizzard blocks addons from sending /say in the open world,
        -- so put the text in the chat box; the player just presses Enter.
        if ChatFrame_OpenChat then
            ChatFrame_OpenChat("/s " .. msg)
        else
            print("|cffffd100UP|r " .. msg)
        end
        return
    end
    if channel == "GENERAL" then
        -- General is channel 1 (/1)
        -- addons may not send to channels in this game version: the player just presses Enter
        if ChatFrame_OpenChat then
            ChatFrame_OpenChat("/1 " .. msg)
        else
            print("|cffffd100UP|r " .. msg)
        end
        return
    end
    SendChatMessage(msg, channel)
end

local function HidePop()
    if pop then pop:Hide() end
    if popCatcher then popCatcher:Hide() end
end

local function ShowPop(anchor)
    if not pop then
        popCatcher = CreateFrame("Button", nil, UIParent)
        popCatcher:SetAllPoints(UIParent)
        popCatcher:SetFrameStrata("FULLSCREEN")
        popCatcher:SetScript("OnClick", HidePop)
        popCatcher:Hide()

        pop = ns.NewFrame("UltimatePanelCoordsMenu", UIParent)
        pop:SetFrameStrata("FULLSCREEN_DIALOG")
        pop:SetClampedToScreen(true)   -- never leave the screen
        pop:SetSize(130, 4 * 22 + 12)
        ns.Skin(pop, "flat")
        pop.rows = {}
        local opts = { { "SAY", "Say" }, { "PARTY", "Party" }, { "RAID", "Raid" }, { "GENERAL", "General" } }
        for i, o in ipairs(opts) do
            local r = CreateFrame("Button", nil, pop)
            r:SetHeight(22)
            r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 22)
            r:SetPoint("TOPRIGHT", -6, -6 - (i - 1) * 22)
            r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            r.text:SetPoint("LEFT", 6, 0)
            local hl = r:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.15)
            r:SetScript("OnClick", function()
                HidePop()
                Send(o[1])
            end)
            r.key = o[2]
            pop.rows[i] = r
        end
    end
    local w = 100
    for _, r in ipairs(pop.rows) do
        r.text:SetText(L[r.key])
        w = math.max(w, math.ceil(r.text:GetStringWidth()) + 24)   -- grows with the text
    end
    pop:SetWidth(w)
    pop:ClearAllPoints()
    local _, cy = anchor:GetCenter()
    if cy and cy < UIParent:GetHeight() / 2 then
        pop:SetPoint("BOTTOM", anchor, "TOP", 0, 4)
    else
        pop:SetPoint("TOP", anchor, "BOTTOM", 0, -4)
    end
    popCatcher:Show()
    pop:Show()
end

function C.OnClick(_, btn)
    if pop and pop:IsShown() then HidePop() return end
    if C.button then ShowPop(C.button) end
end

ns.RegisterFeature(C)
