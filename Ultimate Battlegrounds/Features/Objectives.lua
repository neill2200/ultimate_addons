-- Ultimate Battlegrounds - Objectives
-- Reads the battleground messages in chat (CHAT_MSG_BG_SYSTEM_*) and turns
-- them into alerts, a flag carrier frame (Warsong Gulch) and countdown bars
-- for bases being taken (Arathi Basin, Alterac Valley). How alerts are
-- shown (big text) is shared by every battleground (Alerts tab
-- of the main card); which events alert is set on each battleground's card.
--
-- The patterns match the English client's messages. Other languages need
-- their own patterns (PATTERNS below); until then the alerts stay quiet.

local _, UBG = ...

local M = {
    defaults = {
        enabled = true,
        carrierPoint = { "TOPLEFT", "TOPLEFT", 40, -220 },
        timerPoint = { "TOPLEFT", "TOPLEFT", 40, -300 },
        towerPoint = { "TOPRIGHT", "TOPRIGHT", -220, -220 },
        gyPoint = { "TOPRIGHT", "TOPRIGHT", -220, -420 },
        pointPoint = { "TOPRIGHT", "TOPRIGHT", -220, -220 },
        -- how alerts are shown: the same in every battleground
        alerts = { splash = true },
        WSG = {
            flagTaken = true, flagDropped = true, flagReturned = false, flagCaptured = true,
            onlyOurs = false, carriers = true, heldTime = true,
        },
        AB = { baseAssault = true, baseTaken = false, baseDefended = false, onlyOurs = true, timers = true, seconds = 60,
               points = true },
        AV = { baseAssault = true, baseTaken = false, baseDefended = false, onlyOurs = true, timers = true, seconds = 300,
               towers = true },
        -- Darkspear Islands (Forever only): four capture points and one
        -- flag in the middle that scores at a base your team holds.
        DI = {
            flagTaken = true, flagDropped = true, flagCaptured = true,
            baseTaken = true, onlyOurs = false, carrier = true, heldTime = true, points = true,
            seconds = 60, -- how long a capture point takes to be captured
        },
    },
    log = false, -- /ubg bglog: print every battleground message (to fix patterns)
}

local PATTERNS = {
    flagTaken = "^[Tt]he (%a+) [Ff]lag was picked up by (.-)!",
    flagDropped = "^[Tt]he (%a+) [Ff]lag was dropped by (.-)!",
    flagReturned = "^[Tt]he (%a+) [Ff]lag was returned",
    flagCaptured = "^(.-) captured the (%a+) [Ff]lag",
    flagsReset = "[Tt]he flags are now placed at their bases",
    assault = { "^(.-) has assaulted the (.-)!", "^(.-) claims the (.-)!" },
    underAttack = "^(.-) is under attack",
    taken = { "^[Tt]he (%a+) has taken the (.-)!", "^(.-) was taken by the (%a+)", "^(.-) was destroyed by the (%a+)" },
    defended = "^(.-) has defended the (.-)!",
    -- Darkspear Islands. The exact wording on Forever isn't known yet: these
    -- cover the usual phrasings of a centre-flag battleground. /ubg bglog
    -- prints the real messages so the patterns can be fixed.
    diFlagTaken = { "^(.-) has taken the [Ff]lag", "^[Tt]he [Ff]lag was picked up by (.-)!", "^(.-) picked up the [Ff]lag" },
    diFlagDropped = { "[Ff]lag has been dropped", "dropped the [Ff]lag", "[Ff]lag was dropped" },
    diFlagCaptured = { "^[Tt]he (%a+) ha[sv]e? captured the [Ff]lag", "^(.-) captured the [Ff]lag", "^(.-) has captured the [Ff]lag" },
    diFlagReset = { "[Ff]lag has been reset", "[Ff]lag was returned", "[Ff]lag has been returned" },
    diPointTaken = { "^[Tt]he (%a+) ha[sv]e? taken the (.-)!", "^[Tt]he (%a+) ha[sv]e? captured the (.-)!" },
    diPointLost = { "^[Tt]he (%a+) ha[sv]e? lost control of the (.-)!", "^[Tt]he (%a+) ha[sv]e? lost the (.-)!" },
}
M.PATTERNS = PATTERNS

local FACTION_RGB = { Alliance = { 0.3, 0.55, 1 }, Horde = { 1, 0.25, 0.2 } }

local function Opposite(f) return f == "Alliance" and "Horde" or "Alliance" end
local function Norm(base) return (base or "?"):gsub("^[Tt]he ", "") end

---------------------------------------------------------------------------
-- Alerts
---------------------------------------------------------------------------

local function Alert(text, faction)
    local cfg = M.db.alerts
    -- names from the chat can come in lower case ("farm assaulted!")
    text = text:gsub("^%l", string.upper)
    if cfg.splash then UBG:Announce(text, FACTION_RGB[faction] or { 1, 0.82, 0 }) end
end

---------------------------------------------------------------------------
-- The game's map: in battlegrounds the chat messages are hidden from addons
-- on Forever, but the map's points tell who holds what. Their description
-- reads "Alliance Controlled", "Horde Controlled", "In Conflict",
-- "Destroyed" or "Uncontrolled".
---------------------------------------------------------------------------

-- { id, name, desc (lower case), left (seconds, if the game tells) } for
-- each point on the map you are on; nil if the map can't be read.
local function MapPoints()
    if not (C_Map and C_Map.GetBestMapForUnit and C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap) then return nil end
    local mapID = UBG.Clean(UBG.Call(C_Map.GetBestMapForUnit, "player"))
    if not mapID then return nil end
    local ids = UBG.Call(C_AreaPoiInfo.GetAreaPOIForMap, mapID)
    if type(ids) ~= "table" then return nil end
    local list = {}
    for _, id in ipairs(ids) do
        local info = UBG.Call(C_AreaPoiInfo.GetAreaPOIInfo, mapID, id)
        local name = type(info) == "table" and UBG.Clean(info.name)
        if type(name) == "string" then
            local left = C_AreaPoiInfo.GetAreaPOISecondsLeft and UBG.Clean(UBG.Call(C_AreaPoiInfo.GetAreaPOISecondsLeft, id))
            list[#list + 1] = { id = id, name = name, desc = (UBG.Clean(info.description) or ""):lower(),
                                left = (type(left) == "number" and left > 0) and left or nil,
                                atlas = UBG.Clean(info.atlasName), texIndex = UBG.Clean(info.textureIndex),
                                rawDesc = UBG.Clean(info.description) }
        end
    end
    return list
end

-- What a point's description says: "attack", "destroyed", "Alliance",
-- "Horde" or "none"
local function MapState(desc)
    if desc:find("conflict", 1, true) or desc:find("contested", 1, true) or desc:find("assault", 1, true)
        or desc:find("attack", 1, true) then return "attack" end
    if desc:find("destroyed", 1, true) then return "destroyed" end
    if desc:find("alliance", 1, true) then return "Alliance" end
    if desc:find("horde", 1, true) then return "Horde" end
    return "none"
end

---------------------------------------------------------------------------
-- Flag carriers (Warsong Gulch)
---------------------------------------------------------------------------

local carrierFrame
local carriers = { Alliance = {}, Horde = {}, Center = {} } -- [flag] = { name, since, dropped, faction }

local function CreateCarriers()
    local f = CreateFrame("Frame", "UltimateBattlegroundsCarriers", UIParent)
    f:SetSize(220, 46)
    UBG:AddBackdrop(f, 0.45)
    f.lines = {}
    for i, fac in ipairs({ "Alliance", "Horde" }) do
        local icon = f:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        icon:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 20)
        icon:SetTexture(UBG.FactionIcon(fac)) -- whose flag it is
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        f.icons = f.icons or {}
        f.icons[fac] = icon
        -- "Alliance flag" on the left, who has it (or "at base") on the right
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        fs:SetJustifyH("LEFT")
        f.lines[fac] = fs
        local val = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        val:SetPoint("RIGHT", f, "RIGHT", -6, 0)
        val:SetPoint("LEFT", fs, "RIGHT", 6, 0)
        val:SetJustifyH("RIGHT")
        f.values = f.values or {}
        f.values[fac] = val
    end
    UBG:AddMoverBackground(f)
    UBG:MakeMovable(f, setmetatable({}, {
        __index = function(_, k) if k == "point" then return M.db.carrierPoint end end,
        __newindex = function(_, k, v) if k == "point" then M.db.carrierPoint = v end end,
    }), function() return M.moving end)
    f:Hide()
    carrierFrame = f
end

local function CarrierText(fac, data, example)
    local L = UBG.L
    local label = (fac == "Center" and L.FC_CENTER) or (fac == "Alliance" and L.FC_ALLIANCE) or L.FC_HORDE
    -- WSG: the carrier is of the other faction; the centre flag: whoever took it
    local c = FACTION_RGB[fac == "Center" and (data.faction or "") or Opposite(fac)] or { 1, 1, 1 }
    local heldTime = fac == "Center" and M.db.DI.heldTime or M.db.WSG.heldTime
    local who
    if data.name then
        who = string.format("|cff%02x%02x%02x%s|r", c[1] * 255, c[2] * 255, c[3] * 255, data.name)
        if heldTime and data.since then
            who = who .. "  |cffaaaaaa" .. UBG.FormatTime((example and 34) or (GetTime() - data.since)) .. "|r"
        end
    elseif data.dropped then
        who = "|cffff8000" .. L.FC_DROPPED .. "|r"
    else
        who = "|cff888888" .. L.FC_NOBODY .. "|r"
    end
    return label, who
end

-- Fills one line: line = "Alliance" (top) or "Horde" (bottom).
local function SetCarrier(line, label, who)
    carrierFrame.lines[line]:SetText(label)
    carrierFrame.values[line]:SetText(who)
end

local function ShowSecondLine(on)
    carrierFrame.lines.Horde:SetShown(on)
    carrierFrame.values.Horde:SetShown(on)
    carrierFrame.icons.Horde:SetShown(on)
end

local function UpdateCarriers()
    if not carrierFrame then return end
    if M.testing or M.moving or not UBG.db.locked then return end
    if UBG.InBG("WSG") and M.db.WSG.carriers then
        carrierFrame.icons.Alliance:SetTexture(UBG.FactionIcon("Alliance"))
        carrierFrame.icons.Horde:Show()
        SetCarrier("Alliance", CarrierText("Alliance", carriers.Alliance))
        SetCarrier("Horde", CarrierText("Horde", carriers.Horde))
        ShowSecondLine(true)
        carrierFrame:SetHeight(46)
        carrierFrame:Show()
    elseif UBG.InBG("DI") and M.db.DI.carrier then
        SetCarrier("Alliance", CarrierText("Center", carriers.Center))
        M.SetFlagIcon(carrierFrame.icons.Alliance, carriers.Center.name and carriers.Center.faction or nil)
        ShowSecondLine(false)
        carrierFrame:SetHeight(26)
        carrierFrame:Show()
    else
        carrierFrame:Hide()
    end
end

-- Finding carriers the chat didn't tell us about (you came in late, or
-- after /reload): the carrier wears the flag as a buff. Your own team can
-- be checked any time; enemies only when the game shows them to you
-- (target, focus, mouse-over, name plates).
local FLAG_AURAS = {
    Alliance = { [23335] = true, [156621] = true }, -- "Alliance Flag" (carried by the Horde)
    Horde    = { [23333] = true, [156618] = true }, -- "Horde Flag" (carried by the Alliance)
}

-- Darkspear Islands has one neutral flag. Its buff's spell id isn't known
-- yet, so it is found by name ("... Flag" / "Flagge" / "Fahne"). The first
-- time it is seen, its id is written to the log (/ubg log) and remembered.
local DI_FLAG_NAMES = { "[Ff]lag", "[Ff]lagge", "[Ff]ahne" }

local function IsDIFlag(id, name)
    if id and M.db.DI.flagAura == id then return true end
    if type(name) ~= "string" then return false end
    for _, p in ipairs(DI_FLAG_NAMES) do
        if name:find(p) then
            if id and M.db.DI.flagAura ~= id then
                M.db.DI.flagAura = id
                UBG:Log(string.format("Darkspear flag buff: %s (%d)", name, id))
            end
            return true
        end
    end
    return false
end

-- Which flag a unit carries: "Alliance" / "Horde" in Warsong Gulch,
-- "Center" in Darkspear Islands, nil if none.
local function CarriedFlag(unit, di)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
        for i = 1, 40 do
            local a = UBG.Call(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
            if type(a) ~= "table" then break end
            local id = UBG.Clean(a.spellId)
            if di then
                if IsDIFlag(id, UBG.Clean(a.name)) then return "Center" end
            elseif id then
                for flag, ids in pairs(FLAG_AURAS) do
                    if ids[id] then return flag end
                end
            end
        end
    end
end

local function ScanUnit(unit, di)
    if not UBG.Call(UnitExists, unit) then return end
    local flag = CarriedFlag(unit, di)
    if not flag or carriers[flag].name then return end
    local name = UBG.Call(UnitName, unit)
    if type(name) ~= "string" or name == "" then return end
    local faction
    if di then
        -- the neutral flag: the carrier's own faction holds it
        faction = UBG.Clean(UBG.Call(UnitFactionGroup, unit))
        if faction ~= "Alliance" and faction ~= "Horde" then faction = nil end
    else
        -- the Alliance flag is carried by the Horde and the other way round
        faction = Opposite(flag)
    end
    carriers[flag] = { name = name, faction = faction }
end

-- Check: does Forever give enemy flag carriers the unit tokens arena1 /
-- arena2 like the newer game does? If so a click button set to that token
-- before a fight would follow a new carrier in combat. Logged when they change.
local arenaSeen, arenaLines, arenaBG = {}, 0, nil
local function ProbeArenaUnits()
    if not UBG.bg then return end
    if arenaBG ~= UBG.bg then arenaBG, arenaLines = UBG.bg, 0; wipe(arenaSeen) end
    if arenaLines >= 8 then return end
    for i = 1, 3 do
        local u = "arena" .. i
        local name
        if UBG.Call(UnitExists, u) then
            local n1, n2 = UBG.Call(UnitName, u)
            name = tostring(n1) .. (n2 and n2 ~= "" and (" " .. tostring(n2)) or "")
        end
        if arenaSeen[u] ~= (name or false) then
            arenaSeen[u] = name or false
            if name or arenaLines > 0 then
                arenaLines = arenaLines + 1
                UBG:Log(string.format("Arena unit check: %s=%s; carriers: Alliance flag=%s, Horde flag=%s",
                    u, tostring(name), tostring(carriers.Alliance and carriers.Alliance.name),
                    tostring(carriers.Horde and carriers.Horde.name)))
            end
        end
    end
end

local function ScanCarriers()
    pcall(ProbeArenaUnits)
    local di = UBG.InBG("DI")
    if di then
        if not M.db.DI.carrier or carriers.Center.name then return end
    else
        if not (UBG.InBG("WSG") and M.db.WSG.carriers) then return end
        if carriers.Alliance.name and carriers.Horde.name then return end
    end
    ScanUnit("player", di)
    local raid = UBG.Call(IsInRaid)
    for i = 1, (UBG.Call(GetNumGroupMembers) or 0) do
        ScanUnit(raid and ("raid" .. i) or ("party" .. i), di)
    end
    for _, unit in ipairs({ "target", "focus", "mouseover" }) do ScanUnit(unit, di) end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local plates = UBG.Call(C_NamePlate.GetNamePlates)
        if type(plates) == "table" then
            for _, plate in ipairs(plates) do
                local unit = UBG.Clean(plate.namePlateUnitToken)
                if unit then ScanUnit(unit, di) end
            end
        end
    end
end

-- Click a carrier's row to target them. Targeting needs a secure button,
-- and the game freezes secure buttons in combat: the name and place of the
-- buttons are only updated out of combat (in combat a click targets the
-- name that was set last). The buttons sit on UIParent at the row's
-- place, so the panel itself never becomes locked in combat.
local targetButtons = {}
-- The game doesn't let addons change a secure button in combat at all (a
-- secure snippet can't read names the addon wrote: Michael's error, Dec 28).
-- So the buttons stay over the rows the whole match, and a carrier who took
-- the flag mid-fight can be clicked as soon as the fight is over.
local whoData = {}
local function TargetButton(line)
    local b = targetButtons[line]
    if b then return b end
    b = CreateFrame("Button", "UltimateBattlegroundsTarget" .. line, UIParent, "SecureActionButtonTemplate")
    b:SetFrameStrata("HIGH")
    b:SetFrameLevel(80)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "macro")
    b:SetAttribute("ubg-line", line)
    b:SetScript("OnEnter", function(self)
        local who = self.who
        if not who then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(string.format(UBG.L.FC_TARGET, who), 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.82, 0, 0.15)
    b:Hide()
    targetButtons[line] = b
    return b
end

local function UpdateTargetButtons()
    if not carrierFrame then return end
    local shown = carrierFrame:IsVisible() and not M.testing
    -- who carries each flag
    local whos = {}
    for _, line in ipairs({ "Alliance", "Horde" }) do
        local who
        if shown and carrierFrame.values[line]:IsVisible() then
            local data = UBG.InBG("DI") and carriers.Center or carriers[line]
            if line == "Horde" and UBG.InBG("DI") then data = nil end
            who = data and data.name
        end
        whos[line] = who
        whoData[line] = who
    end
    -- the buttons themselves only move out of combat
    if InCombatLockdown() then return end
    local us = UIParent:GetEffectiveScale()
    for _, line in ipairs({ "Alliance", "Horde" }) do
        local who = whos[line]
        local b = TargetButton(line)
        -- the whole row: from the icon on the left to the frame's right edge
        local fs = carrierFrame.values[line]
        local icon = carrierFrame.icons[line]
        local l, r = icon:GetLeft(), carrierFrame:GetRight()
        local t, bt = icon:GetTop(), icon:GetBottom()
        if t then t, bt = t + 1, bt - 1 end
        -- with the live name reading the button stays over a visible row even
        -- without a carrier, so a flag picked up mid-fight can be clicked
        local keep = shown and fs:IsVisible()
        if (who or keep) and l and r and t and bt then
            local s = fs:GetEffectiveScale() / us
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l * s, t * s)
            b:SetSize(math.max(20, (r - l) * s), math.max(14, (t - bt) * s))
            local text = who and ("/targetexact " .. who) or ""
            b.who = who
            if b.text ~= text then
                b.text = text
                b:SetAttribute("macrotext", text)
            end
            b:Show()
        else
            b:Hide()
        end
    end
end

local function CarrierExample()
    if not carrierFrame then return end
    if UBG.testBG == "DI" then
        SetCarrier("Alliance", CarrierText("Center", { name = "Grommash", since = 0, faction = "Horde" }, true))
        M.SetFlagIcon(carrierFrame.icons.Alliance, "Horde")
        ShowSecondLine(false)
        carrierFrame:SetHeight(26)
        carrierFrame:Show()
        return
    end
    carrierFrame.icons.Horde:Show()
    SetCarrier("Alliance", CarrierText("Alliance", { name = "Grommash", since = 0 }, true))
    SetCarrier("Horde", CarrierText("Horde", { dropped = true }, true))
    ShowSecondLine(true)
    carrierFrame.icons.Alliance:SetTexture(UBG.FactionIcon("Alliance"))
    carrierFrame:SetHeight(46)
    carrierFrame:Show()
end

---------------------------------------------------------------------------
-- Base timers (Arathi Basin, Alterac Valley)
---------------------------------------------------------------------------

local timerFrame
local bars, timers = {}, {} -- timers[base] = { faction, ends, total }

local function CreateTimers()
    local f = CreateFrame("Frame", "UltimateBattlegroundsBaseTimers", UIParent)
    f:SetSize(220, 20)
    UBG:AddBackdrop(f, 0.45)
    UBG:AddMoverBackground(f)
    UBG:MakeMovable(f, setmetatable({}, {
        __index = function(_, k) if k == "point" then return M.db.timerPoint end end,
        __newindex = function(_, k, v) if k == "point" then M.db.timerPoint = v end end,
    }), function() return M.moving end)
    f:Hide()
    timerFrame = f
end

local function AcquireBar(i)
    local b = bars[i]
    if b then return b end
    b = CreateFrame("StatusBar", nil, timerFrame)
    b:SetHeight(18)
    b:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.5)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("RIGHT", b, "LEFT", -2, 0)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) -- the attacker's faction, set when drawn
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.name:SetPoint("LEFT", 4, 0)
    b.time = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.time:SetPoint("RIGHT", -4, 0)
    bars[i] = b
    return b
end

local function DrawBars(list)
    local i = 0
    for _, t in ipairs(list) do
        i = i + 1
        local b = AcquireBar(i)
        b:ClearAllPoints()
        -- the icon sits inside the frame, the bar fills the rest of its width
        b:SetPoint("TOPLEFT", timerFrame, "TOPLEFT", 24, -4 - (i - 1) * 21)
        b:SetPoint("TOPRIGHT", timerFrame, "TOPRIGHT", -4, -4 - (i - 1) * 21)
        local c = FACTION_RGB[t.faction] or { 1, 1, 0 }
        b:SetStatusBarColor(c[1], c[2], c[3], 0.85)
        b:SetMinMaxValues(0, t.total)
        b:SetValue(math.max(0, t.left))
        b.name:SetText(t.base)
        b.icon:SetTexture(UBG.FactionIcon(FACTION_RGB[t.faction] and t.faction or nil))
        b.time:SetText(UBG.FormatTime(t.left))
        b:Show()
    end
    for j = i + 1, #bars do bars[j]:Hide() end
    timerFrame:SetHeight(math.max(20, i * 21 + 5))
    timerFrame:SetShown(i > 0 or not UBG.db.locked or M.moving)
end

local function UpdateTimers()
    if not timerFrame then return end
    -- the bars are replaced by the countdowns in the Bases / Towers lists
    do timerFrame:Hide(); return end
    if M.testing or M.moving or not UBG.db.locked then return end
    local key = UBG.bg and UBG.bg.key
    local cfg = key and M.db[key]
    if not (cfg and cfg.timers) then timerFrame:Hide(); return end
    local now, list = GetTime(), {}
    for base, t in pairs(timers) do
        local left = t.ends - now
        if left <= -1 then timers[base] = nil
        else list[#list + 1] = { base = base, faction = t.faction, left = left, total = t.total } end
    end
    table.sort(list, function(a, b) return a.left < b.left end)
    DrawBars(list)
end

local function TimerExample()
    if not timerFrame then return end
    do timerFrame:Hide(); return end -- replaced by the lists' countdowns
    DrawBars({
        { base = "Stables", faction = "Horde", left = 41, total = 60 },
        { base = "Lumber Mill", faction = "Alliance", left = 12, total = 60 },
    })
end

---------------------------------------------------------------------------
-- Alterac Valley: bunkers and towers
-- Each one is standing, under attack (with the time until it falls),
-- taken / destroyed by the enemy, or won back.
---------------------------------------------------------------------------

local AV_TOWERS = {
    { name = "Dun Baldar North Bunker", owner = "Alliance" },
    { name = "Dun Baldar South Bunker", owner = "Alliance" },
    { name = "Icewing Bunker", owner = "Alliance" },
    { name = "Stonehearth Bunker", owner = "Alliance" },
    { name = "Iceblood Tower", owner = "Horde" },
    { name = "Tower Point", owner = "Horde" },
    { name = "East Frostwolf Tower", owner = "Horde" },
    { name = "West Frostwolf Tower", owner = "Horde" },
    -- graveyards: change hands (a tower is destroyed instead)
    { name = "Stormpike Aid Station", owner = "Alliance", gy = true },
    { name = "Stormpike Graveyard", owner = "Alliance", gy = true },
    { name = "Stonehearth Graveyard", owner = "Alliance", gy = true },
    { name = "Snowfall Graveyard", owner = nil, gy = true }, -- nobody's at the start
    { name = "Iceblood Graveyard", owner = "Horde", gy = true },
    { name = "Frostwolf Graveyard", owner = "Horde", gy = true },
    { name = "Frostwolf Relief Hut", owner = "Horde", gy = true },
}
local NEUTRAL_ICON = "Interface\\Icons\\Ability_DualWield" -- crossed swords: nobody holds it
M.AV_TOWERS = AV_TOWERS

-- Each base row has two small buttons on its right that post to the
-- battleground chat: "call for help" ("Stables inc!") and "post the timer"
-- ("Stables: Captured in 01:45", only while it is being captured).
local function ChatTime(left)
    left = math.max(0, math.floor(left + 0.5))
    return string.format("%02d:%02d", math.floor(left / 60), left % 60)
end

local HELP_ICON = "Interface\\Icons\\INV_Misc_Horn_01"        -- call for help
local TIME_ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01" -- post the timer
local ICON_SIZE = 14

-- The game doesn't let addons send chat themselves, but a click on one of
-- its secure buttons may run a macro ("/i ..."). Like the flag carrier
-- buttons they sit on UIParent over the icons and are only moved and given
-- new text out of combat (in combat a click sends the text set last).
local chatRows = {}

local function MakeRowClickable(frame, r)
    r.owner = frame
    for _, k in ipairs({ "helpIcon", "timeIcon" }) do
        local t = frame:CreateTexture(nil, "ARTWORK")
        t:SetSize(ICON_SIZE, ICON_SIZE)
        t:SetTexture(k == "helpIcon" and HELP_ICON or TIME_ICON)
        t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r[k] = t
    end
    chatRows[#chatRows + 1] = r
end

-- Puts the two icons at the right end of the row (at height y) and the
-- state text to their left. shown = false hides them (folded / unused row).
local function PlaceRowIcons(r, y, shown)
    r.helpIcon:SetShown(shown); r.timeIcon:SetShown(shown)
    if not shown then return end
    r.timeIcon:ClearAllPoints(); r.timeIcon:SetPoint("TOPRIGHT", r.owner, "TOPRIGHT", -6, y)
    r.helpIcon:ClearAllPoints(); r.helpIcon:SetPoint("RIGHT", r.timeIcon, "LEFT", -4, 0)
    r.state:ClearAllPoints(); r.state:SetPoint("TOPRIGHT", r.owner, "TOPRIGHT", -6 - ICON_SIZE * 2 - 4 - 8, y)
end

local function Counting(r) return r.ends and r.ends > GetTime() end

-- Chat posts are always in English: a battleground mixes players of every
-- language (Michael)
local function HelpText(r) return string.format(UBG.enUS.OBJ_CHAT_INC, r.label) end
local function TimerText(r)
    if not Counting(r) then return nil end
    return string.format(UBG.enUS.OBJ_CHAT_TIMER, r.label, ChatTime(r.ends - GetTime()))
end

local function ShowTip(b)
    local r, L = b.row, UBG.L
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    if b.kind == "help" then
        GameTooltip:AddLine(L.OBJ_BTN_HELP, 1, 0.82, 0)
        GameTooltip:AddLine(string.format(L.OBJ_BTN_POSTS, "Ultimate BGs - " .. HelpText(r)), 1, 1, 1, true)
    else
        GameTooltip:AddLine(L.OBJ_BTN_TIMER, 1, 0.82, 0)
        local text = TimerText(r)
        if text then GameTooltip:AddLine(string.format(L.OBJ_BTN_POSTS, "Ultimate BGs - " .. text), 1, 1, 1, true)
        else GameTooltip:AddLine(L.OBJ_BTN_TIMER_OFF, 0.6, 0.6, 0.6, true) end
    end
    GameTooltip:Show()
end

local function ChatButton(r, i, kind)
    local key = kind == "help" and "helpButton" or "timeButton"
    if r[key] then return r[key] end
    local b = CreateFrame("Button", "UltimateBattlegroundsChatRow" .. i .. (kind == "help" and "Help" or "Timer"),
        UIParent, "SecureActionButtonTemplate")
    b:SetFrameStrata("HIGH")
    b:SetFrameLevel(80)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "macro")
    b.row, b.kind = r, kind
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.2)
    b:SetScript("OnEnter", ShowTip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    r[key] = b
    return b
end

local function PlaceButton(b, icon, us, text)
    local l, rt, t, bt = icon:GetLeft(), icon:GetRight(), icon:GetTop(), icon:GetBottom()
    if not (l and rt and t and bt) then b:Hide(); return end
    local sc = icon:GetEffectiveScale() / us
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (l - 1) * sc, (t + 1) * sc)
    b:SetSize((rt - l + 2) * sc, (t - bt + 2) * sc)
    text = text and ("/i Ultimate BGs - " .. text) or ""
    if b.text ~= text then
        b.text = text
        b:SetAttribute("macrotext", text)
    end
    b:Show()
end

local function UpdateChatButtons()
    -- the look of the timer icon may change in combat too (it's no button)
    for _, r in ipairs(chatRows) do
        local on = Counting(r) and true or false
        if r.timeOn ~= on then
            r.timeOn = on
            if r.timeIcon.SetDesaturated then r.timeIcon:SetDesaturated(not on) end
            r.timeIcon:SetAlpha(on and 1 or 0.35)
        end
    end
    if InCombatLockdown() then return end
    local us = UIParent:GetEffectiveScale()
    for i, r in ipairs(chatRows) do
        local show = UBG.bg ~= nil and not M.testing and r.label and r.name:IsVisible() and r.helpIcon:IsVisible()
        if show then
            PlaceButton(ChatButton(r, i, "help"), r.helpIcon, us, HelpText(r))
            PlaceButton(ChatButton(r, i, "timer"), r.timeIcon, us, TimerText(r))
        else
            if r.helpButton then r.helpButton:Hide() end
            if r.timeButton then r.timeButton:Hide() end
        end
    end
end
local towers = {} -- name -> { state = "attack"|"lost", ends, by } (graveyards: "lost" = held by `by`)
local towerFrame, gyFrame

local function FindTower(text)
    local t = (text or ""):lower()
    for _, tw in ipairs(AV_TOWERS) do
        if t:find(tw.name:lower(), 1, true) then return tw end
    end
end

local function AVFrame(name, title, pointKey, collapseKey)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(210, 20)
    UBG:AddBackdrop(f, 0.45)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 6, -5)
    f.title:SetText(title)
    UBG:AddMoverBackground(f)
    UBG:MakeMovable(f, setmetatable({}, {
        __index = function(_, k) if k == "point" then return M.db[pointKey] end end,
        __newindex = function(_, k, v) if k == "point" then M.db[pointKey] = v end end,
    }), function() return M.moving end)
    UBG:MakeCollapsible(f, collapseKey, function() if M.RedrawTowers then M.RedrawTowers() end end)
    f:Hide()
    return f
end

local function CreateTowers()
    towerFrame = AVFrame("UltimateBattlegroundsTowers", UBG.L.AV_TOWERS, "towerPoint", "towers")
    gyFrame = AVFrame("UltimateBattlegroundsGraveyards", UBG.L.AV_GRAVEYARDS, "gyPoint", "graveyards")
    towerFrame.rows = {} -- all rows, each on its own part (r.frame)
    for i, tw in ipairs(AV_TOWERS) do
        local f = tw.gy and gyFrame or towerFrame
        local r = {}
        r.icon = f:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(14, 14)
        r.icon:SetTexture(tw.owner and UBG.FactionIcon(tw.owner) or NEUTRAL_ICON) -- whose it is
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
        r.name:SetText(tw.name)
        r.state = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.state:SetJustifyH("RIGHT")
        r.state:SetJustifyV("MIDDLE")
        r.state:SetHeight(14) -- as tall as the icon: centred on the same line as the name
        r.frame = f
        r.label = tw.name
        MakeRowClickable(f, r)
        towerFrame.rows[i] = r
    end
end

local function DrawTowers(states)
    local L = UBG.L
    local now = GetTime()
    local ys = { [towerFrame] = -22, [gyFrame] = -22 }
    for i, tw in ipairs(AV_TOWERS) do
        local r, st = towerFrame.rows[i], states[tw.name]
        local f = r.frame
        r.ends = nil
        -- who holds it now (a destroyed tower: nobody)
        r.holder = tw.owner
        if st and st.state == "lost" then r.holder = tw.gy and st.by or nil
        elseif st and st.state == "attack" then r.holder = st.from or tw.owner end
        -- folded: the rows go once the part has finished sliding shut
        local folded = f.ubgCollapsed() and not f.ubgAnimating
        r.icon:SetShown(not folded); r.name:SetShown(not folded); r.state:SetShown(not folded)
        if folded then
            PlaceRowIcons(r, 0, false) -- only the header
        else
        local y = ys[f]
        if i == 5 then y = y - 6 end -- a gap between the Alliance bunkers and the Horde towers
        if tw.name == "Iceblood Graveyard" then y = y - 6 end -- and between the two sides' graveyards
        r.icon:ClearAllPoints(); r.icon:SetPoint("TOPLEFT", 6, y)
        PlaceRowIcons(r, y, true)
        if st and st.state == "attack" then
            r.icon:SetTexture(NEUTRAL_ICON) -- crossed swords while it is being captured
        elseif tw.gy then
            -- the icon shows who holds it now
            local holder = tw.owner
            if st and st.state == "lost" then holder = st.by end
            r.icon:SetTexture(holder and UBG.FactionIcon(holder) or NEUTRAL_ICON)
        else
            r.icon:SetTexture(UBG.FactionIcon(tw.owner))
        end
        if tw.gy and not st then
            r.name:SetTextColor(1, 1, 1)
            if tw.owner then
                r.state:SetText(L.AV_HELD); r.state:SetTextColor(0.6, 0.6, 0.6)
            else
                r.state:SetText(L.AV_UNCLAIMED); r.state:SetTextColor(0.6, 0.6, 0.6)
            end
        elseif tw.gy and st.state == "lost" then
            r.state:SetText(st.by == "Horde" and L.AV_HORDE or L.AV_ALLIANCE)
            local c = FACTION_RGB[st.by] or { 1, 1, 1 }
            r.state:SetTextColor(c[1], c[2], c[3])
            r.name:SetTextColor(1, 1, 1)
        elseif not st then
            r.state:SetText(L.AV_STANDING); r.state:SetTextColor(0.6, 0.6, 0.6)
            r.name:SetTextColor(1, 1, 1)
        elseif st.state == "attack" then
            if st.unknown or not st.ends or st.ends <= now then
                -- the attack started before we saw it, or takes longer than
                -- the set time: no countdown we could trust
                r.state:SetText(L.AV_UNDER_ATTACK)
            else
                r.state:SetText(L.AV_ATTACK .. " " .. UBG.FormatTime(st.ends - now))
                r.ends = st.ends
            end
            r.state:SetTextColor(1, 0.6, 0.1)
            r.name:SetTextColor(1, 1, 1)
        else
            r.state:SetText(L.AV_LOST)
            local c = FACTION_RGB[st.by] or { 1, 0.2, 0.2 }
            r.state:SetTextColor(c[1], c[2], c[3])
            r.name:SetTextColor(0.55, 0.55, 0.55)
        end
        ys[f] = y - 16
        end
    end
    for f, y in pairs(ys) do
        if f.ubgCollapsed() then f:SetHeight(22) else f:SetHeight(-y + 6) end
        f:Show()
    end
end

-- Reads the bunkers, towers and graveyards from the map (about once a
-- second). True when the map could be read.
local avMapOK, avMapAt, avMapFirst = false, 0, true
local function ReadAVFromMap()
    if GetTime() - avMapAt < 1 then return avMapOK end
    avMapAt = GetTime()
    local list = MapPoints()
    if not list then return avMapOK end
    local found = false
    for _, pt in ipairs(list) do
        local tw = FindTower(pt.name)
        if tw then
            found = true
            local state, cur = MapState(pt.desc), towers[tw.name]
            if state == "attack" then
                if not (cur and cur.state == "attack") then
                    -- who held it before: the attackers are the other side
                    local holder = (cur and cur.state == "lost" and cur.by) or tw.owner
                    towers[tw.name] = { state = "attack", from = holder, by = holder and Opposite(holder) or nil,
                                        ends = GetTime() + (M.db.AV.seconds or 300),
                                        unknown = avMapFirst } -- already under attack when we came in
                    cur = towers[tw.name]
                end
                if pt.left then cur.ends = GetTime() + pt.left; cur.unknown = nil end
            elseif state == "destroyed" then
                towers[tw.name] = { state = "lost", by = Opposite(tw.owner) }
            elseif state == "Alliance" or state == "Horde" then
                towers[tw.name] = (state ~= tw.owner) and { state = "lost", by = state } or nil
            elseif not tw.owner then
                towers[tw.name] = nil -- Snowfall: nobody's
            end
        end
    end
    avMapOK = found
    if found then avMapFirst = false end
    return found
end
M.ReadAVFromMap = ReadAVFromMap

local function UpdateTowers()
    if not towerFrame then return end
    if M.testing or M.moving or not UBG.db.locked then return end
    if not (UBG.InBG("AV") and M.db.AV.towers) then towerFrame:Hide(); gyFrame:Hide(); return end
    if not ReadAVFromMap() then
        -- no map: an attack that ran out without news has most likely fallen
        for name, st in pairs(towers) do
            if st.state == "attack" and st.ends and GetTime() > st.ends + 5 then
                towers[name] = { state = "lost", by = st.by }
            end
        end
    end
    DrawTowers(towers)
end

local function TowerExample()
    if not towerFrame then return end
    DrawTowers({
        ["Stonehearth Bunker"] = { state = "lost", by = "Horde" },
        ["Icewing Bunker"] = { state = "attack", ends = GetTime() + 143, by = "Horde" },
        ["Iceblood Tower"] = { state = "lost", by = "Alliance" },
        ["Snowfall Graveyard"] = { state = "lost", by = "Horde" },
        ["Stonehearth Graveyard"] = { state = "attack", ends = GetTime() + 87, by = "Horde", from = "Alliance" },
    })
end


---------------------------------------------------------------------------
-- Darkspear Islands: the four capture points
-- Who holds each one, from the chat messages, and from the game's map when
-- it tells (the map's own icons are used, so they look like on the map).
---------------------------------------------------------------------------

-- The capture points of each battleground, in the order they are listed
-- (a gap goes between the groups). keys: other words the chat uses for it.
local POINT_SETS = {
    DI = {
        { name = "Shipwreck Cove", group = 1 },
        { name = "Abandoned Tower", group = 1 },
        { name = "Ruins", group = 2 },
        { name = "Camp", group = 2 },
    },
    AB = {
        { name = "Stables", group = 1 },
        { name = "Lumber Mill", group = 1 },
        { name = "Blacksmith", group = 2 },
        { name = "Gold Mine", group = 3, keys = { "mine" } }, -- chat may say just "the mine"
        { name = "Farm", group = 3 },
    },
}
local DI_POINTS = POINT_SETS.DI
M.DI_POINTS = DI_POINTS
M.POINT_SETS = POINT_SETS
local MAX_POINTS = 5

-- The set for where you are (Darkspear Islands for tests outside)
local function PointSet()
    local key = UBG.bg and UBG.bg.key
    if M.testing and UBG.testBG then key = UBG.testBG end -- the test of one battleground
    return POINT_SETS[key] or DI_POINTS, POINT_SETS[key] and key or nil
end
local points = {} -- name -> "Alliance" | "Horde" (nil: nobody)
local pointAttack = {} -- name -> { by, ends } while it is being captured
-- how many capture points each side holds (for the win prediction)
function M.CountBases()
    local a, h = 0, 0
    for _, o in pairs(points) do
        if o == "Alliance" then a = a + 1 elseif o == "Horde" then h = h + 1 end
    end
    return a, h
end
local pointFrame
local poiCache = {} -- name -> { atlas, texIndex, owner } from the game's map
local poiLogged = false

local function FindPoint(text)
    local t = (text or ""):lower()
    local set = PointSet()
    for _, p in ipairs(set) do
        if t:find(p.name:lower(), 1, true) then return p end
    end
    for _, p in ipairs(set) do
        for _, k in ipairs(p.keys or {}) do
            if t:find(k, 1, true) then return p end
        end
    end
end

-- Reads the map's points of interest: their icons, and who holds them
-- when the icon's name says so ("...alliance..." / "...horde...").
local function ReadMapPOIs()
    if not (C_Map and C_Map.GetBestMapForUnit and C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap) then return end
    local mapID = UBG.Clean(UBG.Call(C_Map.GetBestMapForUnit, "player"))
    if not mapID then return end
    local ids = UBG.Call(C_AreaPoiInfo.GetAreaPOIForMap, mapID)
    if type(ids) ~= "table" then return end
    local log = not poiLogged
    poiLogged = true
    for _, id in ipairs(ids) do
        local info = UBG.Call(C_AreaPoiInfo.GetAreaPOIInfo, mapID, id)
        if type(info) == "table" then
            local name = UBG.Clean(info.name)
            local atlas = UBG.Clean(info.atlasName)
            local texIndex = UBG.Clean(info.textureIndex)
            if log then
                UBG:Log(string.format("Map point: %s | atlas %s | texture %s | %s", tostring(name),
                    tostring(atlas), tostring(texIndex), tostring(UBG.Clean(info.description))))
            end
            if type(name) == "string" then
                local key = (atlas or "") .. " " .. (UBG.Clean(info.description) or "")
                local lower = key:lower()
                local owner = (lower:find("alliance", 1, true) and "Alliance") or (lower:find("horde", 1, true) and "Horde") or nil
                local p = FindPoint(name)
                if p then
                    local entry = poiCache[p.name] or {}
                    entry.atlas, entry.texIndex, entry.owner = atlas, texIndex, owner
                    poiCache[p.name] = entry
                    if owner then points[p.name] = owner end
                elseif name:lower():find("flag", 1, true) then
                    local entry = poiCache.flag or {}
                    entry.atlas, entry.texIndex = atlas, texIndex
                    poiCache.flag = entry
                end
            end
        end
    end
end

-- Copies the icons from the pins the game draws on its maps (the small
-- battleground map and the world map): exactly what you see there.
local function ReadMapPins()
    for _, mapFrame in ipairs({ BattlefieldMapFrame, WorldMapFrame }) do
        if mapFrame and mapFrame.EnumerateAllPins then
            for pin in mapFrame:EnumerateAllPins() do
                local info = pin.poiInfo or pin.areaPoiInfo
                local name = info and UBG.Clean(info.name)
                local tex = pin.Texture or pin.texture or pin.Icon
                if type(name) == "string" and tex and tex.GetTexture then
                    local key = FindPoint(name)
                    key = key and key.name or (name:lower():find("flag", 1, true) and "flag")
                    if key then
                        local entry = poiCache[key] or {}
                        entry.pinAtlas = tex.GetAtlas and UBG.Clean(tex:GetAtlas()) or nil
                        entry.pinFile = UBG.Clean(tex:GetTexture())
                        entry.pinCoords = { tex:GetTexCoord() }
                        poiCache[key] = entry
                    end
                end
            end
        end
    end
end

-- Puts a map icon on a texture; false if there is none.
local function SetPOIIcon(tex, poi)
    if not poi then return false end
    if poi.pinAtlas and tex.SetAtlas and pcall(tex.SetAtlas, tex, poi.pinAtlas) then
        tex:SetTexCoord(0, 1, 0, 1)
        return true
    end
    if poi.pinFile then
        tex:SetTexture(poi.pinFile)
        local c = poi.pinCoords
        if c and #c == 8 then tex:SetTexCoord(unpack(c)) elseif c and #c == 4 then tex:SetTexCoord(c[1], c[2], c[3], c[4]) else tex:SetTexCoord(0, 1, 0, 1) end
        return true
    end
    if poi.atlas and tex.SetAtlas and pcall(tex.SetAtlas, tex, poi.atlas) then
        tex:SetTexCoord(0, 1, 0, 1)
        return true
    end
    if poi.texIndex and GetPOITextureCoords then
        local ok, l, r, t, b = pcall(GetPOITextureCoords, poi.texIndex)
        if ok and l then
            tex:SetTexture("Interface\\Minimap\\POIIcons")
            tex:SetTexCoord(l, r, t, b)
            return true
        end
    end
    return false
end

-- The flag's icon for the carrier line: the carrier's faction flag, else
-- the map's own flag icon, else a grey flag.
function M.SetFlagIcon(tex, faction)
    if tex.SetDesaturated then tex:SetDesaturated(false) end
    if faction == "Alliance" or faction == "Horde" then
        tex:SetTexture("Interface\\WorldStateFrame\\" .. faction .. "Flag")
        tex:SetTexCoord(0, 1, 0, 1)
    elseif not SetPOIIcon(tex, poiCache.flag) then
        tex:SetTexture("Interface\\WorldStateFrame\\AllianceFlag")
        tex:SetTexCoord(0, 1, 0, 1)
        if tex.SetDesaturated then tex:SetDesaturated(true) end
    end
end

local function CreatePoints()
    pointFrame = AVFrame("UltimateBattlegroundsPoints", UBG.L.DI_POINTS, "pointPoint", "dipoints")
    pointFrame.rows = {}
    for i = 1, MAX_POINTS do
        local r = {}
        r.icon = pointFrame:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(14, 14)
        r.name = pointFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
        r.state = pointFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.state:SetJustifyH("RIGHT")
        r.state:SetJustifyV("MIDDLE")
        r.state:SetHeight(14) -- as tall as the icon: centred on the same line as the name
        MakeRowClickable(pointFrame, r)
        pointFrame.rows[i] = r
    end
end

local function DrawPoints(states)
    local L = UBG.L
    local y = -22
    local folded = pointFrame.ubgCollapsed() and not pointFrame.ubgAnimating
    local set, key = PointSet()
    pointFrame.title:SetText(key == "AB" and L.S_AB_POINTS or L.DI_POINTS)
    for i = #set + 1, MAX_POINTS do
        local r = pointFrame.rows[i]
        r.icon:Hide(); r.name:Hide(); r.state:Hide(); PlaceRowIcons(r, 0, false)
    end
    for i, p in ipairs(set) do
        local r, holder = pointFrame.rows[i], states[p.name]
        r.icon:SetShown(not folded); r.name:SetShown(not folded); r.state:SetShown(not folded)
        r.name:SetText(p.name)
        r.label, r.ends, r.holder = p.name, nil, holder
        if i > 1 and set[i - 1].group ~= p.group then y = y - 6 end -- a gap between the groups
        r.icon:ClearAllPoints(); r.icon:SetPoint("TOPLEFT", 6, y)
        PlaceRowIcons(r, y, not folded)
        r.icon:SetTexture(holder and UBG.FactionIcon(holder) or NEUTRAL_ICON)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local atk = (states.attack or pointAttack)[p.name]
        if atk then r.icon:SetTexture(NEUTRAL_ICON) end -- crossed swords while it is being captured
        if atk then
            r.state:SetText(L.AV_ATTACK .. " " .. UBG.FormatTime(math.max(0, (atk.ends or 0) - GetTime())))
            r.ends = atk.ends
            local c = FACTION_RGB[atk.by] or { 1, 0.6, 0.1 }
            r.state:SetTextColor(c[1], c[2], c[3])
        elseif holder then
            r.state:SetText(holder == "Horde" and L.AV_HORDE or L.AV_ALLIANCE)
            local c = FACTION_RGB[holder]
            r.state:SetTextColor(c[1], c[2], c[3])
        else
            r.state:SetText(L.AV_UNCLAIMED); r.state:SetTextColor(0.6, 0.6, 0.6)
        end
        y = y - 16
    end
    pointFrame:SetHeight(pointFrame.ubgCollapsed() and 22 or (-y + 6))
    pointFrame:Show()
end

local function UpdatePoints()
    if not pointFrame then return end
    if M.testing or M.moving or not UBG.db.locked then return end
    -- Alterac Valley: write the map's points to the log once (to find out
    -- whether the map shows the towers' state)
    if UBG.InBG("AV") and not poiLogged then pcall(ReadMapPOIs) end
    local _, key = PointSet()
    if not (key and M.db[key] and M.db[key].points) then pointFrame:Hide(); return end
    pcall(ReadMapPOIs) -- who holds which point (and a log of the map's points)
    -- a capture that ran out without news: it has most likely been taken
    for name, atk in pairs(pointAttack) do
        if GetTime() > (atk.ends or 0) + 5 then
            pointAttack[name] = nil
            if atk.by then points[name] = atk.by end
        end
    end
    DrawPoints(points)
end

local function PointExample()
    if not pointFrame then return end
    if select(2, PointSet()) == "AB" then
        DrawPoints({ ["Stables"] = "Alliance", ["Blacksmith"] = "Horde", ["Farm"] = "Horde",
                     attack = { ["Lumber Mill"] = { by = "Horde", ends = GetTime() + 42 } } })
        return
    end
    DrawPoints({ ["Shipwreck Cove"] = "Alliance", ["Ruins"] = "Horde", ["Camp"] = "Alliance",
                 attack = { ["Abandoned Tower"] = { by = "Horde", ends = GetTime() + 37 } } })
end

-- Returns true when the message was about a bunker or tower.
local function HandleTower(msg, actor)
    local tw = FindTower(msg)
    if not tw then return false end
    local lower = msg:lower()
    if lower:find("under attack", 1, true) or lower:find("assaulted", 1, true) then
        local cur = towers[tw.name]
        local holder = (cur and cur.state == "lost" and cur.by) or (cur and cur.from) or tw.owner
        local by = actor or Opposite(holder)
        towers[tw.name] = { state = "attack", ends = GetTime() + (M.db.AV.seconds or 300), by = by, from = holder }
    elseif lower:find("defended", 1, true) then
        -- the attack failed: back to who held it before
        local cur = towers[tw.name]
        local holder = tw.gy and (cur and cur.from or actor) or nil
        towers[tw.name] = (holder and holder ~= tw.owner) and { state = "lost", by = holder } or nil
    elseif lower:find("destroyed", 1, true) then
        towers[tw.name] = { state = "lost", by = Opposite(tw.owner) }
    elseif lower:find("taken by", 1, true) or lower:find("has taken", 1, true) or lower:find("captured", 1, true) then
        local by = msg:match("[Bb]y the (%a+)") or msg:match("[Tt]he (%a+) has taken") or actor
        if by == tw.owner then towers[tw.name] = nil -- won back: standing again
        else towers[tw.name] = { state = "lost", by = by or Opposite(tw.owner) } end
    end
    return true
end

---------------------------------------------------------------------------
-- Message handling
---------------------------------------------------------------------------

local function First(msg, list)
    if type(list) == "string" then list = { list } end
    for _, p in ipairs(list) do
        local a, b = msg:match(p)
        if a then return a, b end
    end
end

local function HandleWSG(msg, cfg)
    local L, mine, A = UBG.L, UBG.PlayerFaction(), cfg
    local fac, who = msg:match(PATTERNS.flagTaken)
    if fac then
        carriers[fac] = { name = who, since = GetTime() }
        if A.flagTaken and (not A.onlyOurs or fac == mine) then
            Alert(string.format(L.OBJ_TAKEN, who, fac), Opposite(fac))
        end
        return
    end
    fac, who = msg:match(PATTERNS.flagDropped)
    if fac then
        carriers[fac] = { dropped = true }
        if A.flagDropped and (not A.onlyOurs or fac == mine) then
            Alert(string.format(L.OBJ_DROPPED, fac), fac)
        end
        return
    end
    fac = msg:match(PATTERNS.flagReturned)
    if fac then
        carriers[fac] = {}
        if A.flagReturned then Alert(string.format(L.OBJ_RETURNED, fac), fac) end
        return
    end
    local capturer, flag = msg:match(PATTERNS.flagCaptured)
    if capturer then
        carriers[flag] = {}
        if A.flagCaptured and (not A.onlyOurs or flag == mine) then
            Alert(string.format(L.OBJ_CAPTURED, capturer, flag), Opposite(flag))
        end
        return
    end
    if msg:find(PATTERNS.flagsReset) then carriers.Alliance, carriers.Horde = {}, {} end
end

-- actor: the faction the message is about (from the event: _ALLIANCE / _HORDE)
local function HandleBases(msg, cfg, actor)
    local L, mine, A = UBG.L, UBG.PlayerFaction(), cfg
    local function Ours(attacker) return attacker ~= nil and attacker ~= mine end

    local _, base = First(msg, PATTERNS.assault)
    if not base then base = msg:match(PATTERNS.underAttack) end
    if base then
        base = Norm(base)
        if actor then timers[base] = { faction = actor, ends = GetTime() + cfg.seconds, total = cfg.seconds } end
        local bp = FindPoint(base)
        if bp then pointAttack[bp.name] = { by = actor, ends = GetTime() + cfg.seconds, from = points[bp.name] } end
        if A.baseAssault and (not A.onlyOurs or Ours(actor)) then
            Alert(string.format(L.OBJ_ASSAULT, bp and bp.name or base), actor)
        end
        return
    end
    local a, b = First(msg, PATTERNS.taken)
    if a then
        -- "The Horde has taken the X" gives (faction, base); the others (base, faction)
        local fac, where = a, b
        if not FACTION_RGB[a] then fac, where = b, a end
        where = Norm(where)
        timers[where] = nil
        local bp = FindPoint(where)
        if bp then
            pointAttack[bp.name] = nil
            if FACTION_RGB[fac] then points[bp.name] = fac end
        end
        if A.baseTaken and (not A.onlyOurs or Ours(fac)) then
            Alert(string.format(L.OBJ_BASE_TAKEN, bp and bp.name or where), fac)
        end
        return
    end
    local _, d = msg:match(PATTERNS.defended)
    if d then
        d = Norm(d)
        timers[d] = nil
        local bp = FindPoint(d)
        if bp then
            local atk = pointAttack[bp.name]
            pointAttack[bp.name] = nil
            -- defended: it stays with (or goes back to) the defenders
            local holder = actor or (atk and atk.from)
            if holder then points[bp.name] = holder end
        end
        if A.baseDefended then Alert(string.format(L.OBJ_DEFENDED, bp and bp.name or d), actor) end
    end
end

local lastPoint = {} -- point -> when a "taken" message came

local function HandleDI(msg, cfg, actor)
    local L, mine, A = UBG.L, UBG.PlayerFaction(), cfg
    local who = First(msg, PATTERNS.diFlagTaken)
    if who then
        carriers.Center = { name = who, since = GetTime(), faction = actor }
        if A.flagTaken and (not A.onlyOurs or actor ~= mine) then
            Alert(string.format(L.OBJ_DI_TAKEN, who), actor)
        end
        return
    end
    for _, p in ipairs(PATTERNS.diFlagDropped) do
        if msg:find(p) then
            carriers.Center = { dropped = true }
            if A.flagDropped then Alert(L.OBJ_DI_DROPPED, actor) end
            return
        end
    end
    local capturer = First(msg, PATTERNS.diFlagCaptured)
    if capturer then
        carriers.Center = {}
        local fac = FACTION_RGB[capturer] and capturer or actor
        if A.flagCaptured and (not A.onlyOurs or fac ~= mine) then
            Alert(string.format(L.OBJ_DI_CAPTURED, capturer), fac)
        end
        return
    end
    for _, p in ipairs(PATTERNS.diFlagReset) do
        if msg:find(p) then carriers.Center = {}; return end
    end
    -- a capture stopped: "X has defended the Camp!" (the point stays with the defenders)
    do
        local _, where = msg:match(PATTERNS.defended)
        local dp = where and FindPoint(Norm(where))
        if dp then
            local atk = pointAttack[dp.name]
            pointAttack[dp.name] = nil
            local holder = actor or (atk and atk.from) or (atk and atk.by and Opposite(atk.by))
            if holder then points[dp.name] = holder end
            if A.baseDefended then Alert(string.format(L.OBJ_DEFENDED, dp.name), holder) end
            return
        end
    end
    -- a point being captured: "X has assaulted the Camp!", "The Camp is under attack"
    do
        local _, where = First(msg, PATTERNS.assault)
        if not where then where = msg:match(PATTERNS.underAttack) end
        local dp = where and FindPoint(where)
        if dp then
            local by = actor
            if not by and points[dp.name] then by = Opposite(points[dp.name]) end
            pointAttack[dp.name] = { by = by, ends = GetTime() + (cfg.seconds or 60), from = points[dp.name] }
            if A.baseTaken and (not A.onlyOurs or by ~= mine) then
                Alert(string.format(L.OBJ_ASSAULT, dp.name), by)
            end
            return
        end
    end
    local fac, point = First(msg, PATTERNS.diPointTaken)
    if fac then
        point = Norm(point)
        lastPoint[point] = GetTime()
        local dp = FindPoint(point)
        if dp and FACTION_RGB[fac] then points[dp.name] = fac; pointAttack[dp.name] = nil end
        if A.baseTaken and (not A.onlyOurs or fac ~= mine) then
            Alert(string.format(L.OBJ_DI_POINT, fac, point), fac)
        end
        return
    end
    fac, point = First(msg, PATTERNS.diPointLost)
    if fac then
        point = Norm(point)
        local dp = FindPoint(point)
        if dp and points[dp.name] == fac then points[dp.name] = nil end
        if dp and pointAttack[dp.name] and pointAttack[dp.name].by == fac then pointAttack[dp.name] = nil end
        -- the game may say both "X has taken" and "Y has lost": alert once
        local recent = lastPoint[point] and GetTime() - lastPoint[point] < 3
        if A.baseTaken and not recent and (not A.onlyOurs or fac == mine) then
            Alert(string.format(L.OBJ_DI_LOST, fac, point), Opposite(fac))
        end
    end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, msg)
    if not M.enabled or not UBG.bg then return end
    local raw = msg
    msg = UBG.Clean(msg)
    if type(msg) ~= "string" then
        -- the game hid the text from addons: say so in the log
        if M.db.log and raw ~= nil then UBG:Log("[" .. event:gsub("CHAT_MSG_BG_SYSTEM_", "") .. "] (text hidden by the game)") end
        return
    end
    if M.db.log then UBG:Log("[" .. event:gsub("CHAT_MSG_BG_SYSTEM_", "") .. "] " .. msg) end
    local key = UBG.bg.key
    -- some battlegrounds announce the flag as a boss emote or yell: those
    -- are only read in Darkspear Islands (and always shown by /ubg bglog)
    -- (Alterac Valley's herald yells the towers and graveyards)
    if not event:find("^CHAT_MSG_BG_SYSTEM") and key ~= "DI" and key ~= "AV" then return end
    local cfg = M.db[key]
    if not cfg then return end
    local actor = (event == "CHAT_MSG_BG_SYSTEM_ALLIANCE" and "Alliance") or (event == "CHAT_MSG_BG_SYSTEM_HORDE" and "Horde") or nil
    if not actor and (key == "AV" or key == "DI") then
        -- a yell doesn't say whose it is: "... the Horde will capture it!"
        local h, a = msg:find("Horde", 1, true), msg:find("Alliance", 1, true)
        if h and not a then actor = "Horde" elseif a and not h then actor = "Alliance" end
    end
    if key == "AV" then HandleTower(msg, actor) end
    if key == "WSG" then HandleWSG(msg, cfg)
    elseif key == "DI" then HandleDI(msg, cfg, actor)
    else HandleBases(msg, cfg, actor) end
    UpdateCarriers()
    UpdateTimers()
end)

local driver = CreateFrame("Frame")
M.driver = driver -- for tests
local hooked = false
local scanT

function M:Enable()
    -- AV captures take 5:00 on Forever now: move the old 4:00 default up once
    if not self.db.AV.fiveMin then
        self.db.AV.fiveMin = true
        if self.db.AV.seconds == 240 then self.db.AV.seconds = 300 end
    end
    if not carrierFrame then CreateCarriers() end
    if not timerFrame then CreateTimers() end
    if not towerFrame then CreateTowers() end
    if not pointFrame then CreatePoints() end
    for _, e in ipairs({ "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_HORDE", "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        "CHAT_MSG_RAID_BOSS_EMOTE", "RAID_BOSS_EMOTE", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE" }) do
        events:RegisterEvent(e)
    end
    local t = 0
    driver:SetScript("OnUpdate", function(_, e)
        t = t + e
        if t < 0.25 then return end
        t = 0
        UpdateCarriers()
        UpdateTimers()
        UpdateTowers()
        UpdatePoints()
        UpdateTargetButtons()
        UpdateChatButtons()
        scanT = (scanT or 0) + 1
        if scanT >= 4 then scanT = 0; pcall(ScanCarriers) end -- about once a second
    end)
    if not hooked then
        hooked = true
        local function Clear() carriers.Alliance, carriers.Horde, carriers.Center = {}, {}, {}; wipe(timers); wipe(towers); wipe(points); wipe(pointAttack); wipe(poiCache); poiLogged = false; avMapFirst = true; avMapAt = 0 end
        UBG:On("BG_ENTER", Clear)
        UBG:On("BG_LEAVE", Clear)
    end
end

function M:Disable()
    events:UnregisterAllEvents()
    driver:SetScript("OnUpdate")
    if carrierFrame then carrierFrame:Hide() end
    if timerFrame then timerFrame:Hide() end
    if towerFrame then towerFrame:Hide(); gyFrame:Hide() end
    if pointFrame then pointFrame:Hide() end
end

function M:SetLocked(locked)
    local unlocked = not locked or self.moving
    UBG:ApplyLock(carrierFrame, not unlocked)
    UBG:ApplyLock(timerFrame, not unlocked)
    UBG:ApplyLock(towerFrame, not unlocked)
    UBG:ApplyLock(gyFrame, not unlocked)
    UBG:ApplyLock(pointFrame, not unlocked)
    if unlocked then CarrierExample(); TimerExample(); TowerExample(); PointExample()
    elseif not self.testing then UpdateCarriers(); UpdateTimers(); UpdateTowers(); UpdatePoints() end
end

function M.RedrawTowers()
    if not towerFrame then return end
    if M.testing and UBG.testBG then
        if UBG.testBG == "AV" then TowerExample() end
        if UBG.testBG == "AB" or UBG.testBG == "DI" then PointExample() end
    elseif M.testing or M.moving or not UBG.db.locked then TowerExample(); PointExample() else UpdateTowers(); UpdatePoints() end
end

function M:SetMoving(on)
    self.moving = on
    self:SetLocked(UBG.db.locked and not on)
end

function M:SetTest(on)
    self.testing = on
    if on and UBG.testBG then
        -- the test of one battleground: only what its panel shows
        local bg = UBG.testBG
        TimerExample()
        if bg == "WSG" or bg == "DI" then CarrierExample() elseif carrierFrame then carrierFrame:Hide() end
        if bg == "AV" then TowerExample() elseif towerFrame then towerFrame:Hide(); gyFrame:Hide() end
        if bg == "AB" or bg == "DI" then PointExample() elseif pointFrame then pointFrame:Hide() end
        if UBG.RelayoutPanel then UBG.RelayoutPanel() end
    elseif on then
        CarrierExample(); TimerExample(); TowerExample(); PointExample()
    else
        if carrierFrame then carrierFrame:Hide() end
        if timerFrame then timerFrame:Hide() end
        if towerFrame then towerFrame:Hide(); gyFrame:Hide() end
        if pointFrame then pointFrame:Hide() end
        self:SetLocked(UBG.db.locked)
    end
end

UBG:RegisterModule("Objectives", M)
