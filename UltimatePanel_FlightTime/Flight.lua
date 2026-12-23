----------------------------------------------------------------------
-- UP: Flight Time
-- Shows how long the current flight (flight master taxi) still takes.
-- Durations come from a built-in table per faction (FlightData.lua). For a route that is
-- not in the table the addon simply counts up ("+0:42").
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local F = {
    key = "flight",
    name = "UP: Flight Time",
    order = 4,
    icon = "Interface\\Icons\\Ability_Mount_Gryphon_01",
    tooltipBar = true,
    tooltipSide = true,
}
ns.Flight = F

local function Cfg() return ns.db and ns.db.flight end

---------------------------------------------------------------- State
local pending          -- { from=, to= } chosen at the flight master, before take-off
local flight           -- { start=, from=, to= } while on a taxi

local function ShortName(name)
    if not name then return nil end
    return (name:match("^([^,]+)")) or name
end

-- name of the flight point you are standing at (only valid while the taxi map is open)
local function CurrentNodeName()
    if not (NumTaxiNodes and TaxiNodeGetType and TaxiNodeName) then return end
    for i = 1, NumTaxiNodes() do
        if TaxiNodeGetType(i) == "CURRENT" then return ShortName(TaxiNodeName(i)) end
    end
end

if TakeTaxiNode then
    hooksecurefunc("TakeTaxiNode", function(index)
        local ok, from, to, pos = pcall(function()
            -- positions of all flight points on the taxi map (used to estimate unknown routes)
            local pos = {}
            if TaxiNodePosition then
                for i = 1, NumTaxiNodes() do
                    local x, y = TaxiNodePosition(i)
                    local n = ShortName(TaxiNodeName(i))
                    if n and type(x) == "number" and type(y) == "number" then pos[n] = { x, y } end
                end
            end
            return CurrentNodeName(), ShortName(TaxiNodeName(index)), pos
        end)
        if ok then pending = { from = from, to = to, pos = pos } end
    end)
end

local function RouteKey(from, to)
    if not from or not to then return nil end
    return from .. "->" .. to
end

-- Times of the character's own faction (FlightData.lua); the other faction's table is dropped
local static = {}
local estimate = {}
local function LoadStatic()
    local all, est = ns.FlightData, ns.FlightEstimate
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    static = (all and faction and all[faction]) or {}
    estimate = (est and faction and est[faction]) or {}
    ns.FlightData, ns.FlightEstimate = nil, nil
end

-- learned durations are saved account-wide (shared by all characters), per faction
local function LearnedTable()
    local c = Cfg()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if not (c and faction) then return nil end
    c.learned = c.learned or {}
    c.learned[faction] = c.learned[faction] or {}
    return c.learned[faction]
end

local function Lookup(a, b)
    local l = LearnedTable()
    local key = RouteKey(a, b)
    return key and ((l and l[key]) or static[key] or estimate[key]) or nil
end

-- distance-based estimate: seconds-per-distance is calibrated on the known routes between
-- the flight points currently on the taxi map
local function DistEstimate(fl)
    local pos = fl.pos
    if not (pos and fl.from and fl.to and pos[fl.from] and pos[fl.to]) then return nil end
    local function dist(a, b)
        local dx, dy = pos[a][1] - pos[b][1], (pos[a][2] - pos[b][2]) * 0.66
        return math.sqrt(dx * dx + dy * dy)
    end
    local ratios = {}
    for a in pairs(pos) do
        for b in pairs(pos) do
            if a ~= b then
                local s = Lookup(a, b)
                local d = s and dist(a, b)
                if d and d > 0.005 then ratios[#ratios + 1] = s / d end
            end
        end
    end
    if #ratios == 0 then return nil end
    table.sort(ratios)
    local k = ratios[math.ceil(#ratios / 2)]
    return math.max(30, math.floor(dist(fl.from, fl.to) * k / 5 + 0.5) * 5)
end

-- returns (seconds, isEstimate); learned > built-in table > reverse route > estimate
local function KnownBase()
    if not flight then return nil end
    local key = RouteKey(flight.from, flight.to)
    if not key then return nil end
    local l = LearnedTable()
    if l and l[key] then return l[key], false end
    if static[key] then return static[key], false end
    local rkey = RouteKey(flight.to, flight.from)
    if l and l[rkey] then return l[rkey], false end
    if static[rkey] then return static[rkey], true end
    if estimate[key] then return estimate[key], true end
    if flight.est == nil then
        local ok, e = pcall(DistEstimate, flight)
        flight.est = (ok and e) or false
    end
    if flight.est then return flight.est, true end
    return nil
end

-- Legacy perk "Frequent Flier": flights are 20% faster. Checked at take-off (it is per character).
local FF_TREE, FF_NODE, FF_SPELL, FF_SPEED = 1188, 110300, 1225490, 1.2
local function FrequentFlier()
    local ok, owned = pcall(function()
        if C_Traits and C_Traits.GetConfigIDByTreeID and C_Traits.GetNodeInfo then
            local cfg = C_Traits.GetConfigIDByTreeID(FF_TREE)
            local info = cfg and C_Traits.GetNodeInfo(cfg, FF_NODE)
            if info and (info.activeRank or 0) > 0 then return true end
        end
        return IsPlayerSpell and IsPlayerSpell(FF_SPELL) or false
    end)
    return (ok and owned) and FF_SPEED or 1
end

-- stored/built-in times are for normal speed; with the perk the flight is shorter
local function Known()
    local base, est = KnownBase()
    if not base then return nil end
    return base / ((flight and flight.ff) or 1), est
end

---------------------------------------------------------------- Formatting
local function Clock(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    if sec >= 3600 then
        return string.format("%d:%02d:%02d", math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60)
    end
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

local function Elapsed() return flight and (GetTime() - flight.start) or 0 end

-- returns (time string, isCountdown)
local function TimeString()
    local known, est = Known()
    if known then return (est and "~" or "") .. Clock(known - Elapsed()), true end
    return "--:--", false
end

---------------------------------------------------------------- Tracking
local function OnTaxi()
    return UnitOnTaxi and UnitOnTaxi("player") and true or false
end

local lastText
local acc = 0
local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.25 then return end
    acc = 0
    if not (ns.ready and Cfg()) then return end

    local on = OnTaxi()
    if on and not flight then
        flight = { start = GetTime(), from = pending and pending.from, to = pending and pending.to, pos = pending and pending.pos,
                   ff = FrequentFlier() }
        pending = nil
    elseif flight and not on then
        -- landed: remember the real duration of this route
        local key = RouteKey(flight.from, flight.to)
        local secs = math.floor(GetTime() - flight.start + 0.5)
        local l = LearnedTable()
        if key and l and secs >= 10 and secs < 3600 then l[key] = math.floor(secs * (flight.ff or 1) + 0.5) end
        flight, pending = nil, nil
    end

    local text = F.GetText()
    if text ~= lastText then
        lastText = text
        ns.Refresh()
    end
end)

---------------------------------------------------------------- Panel
function F.OnInit()
    ns.db.flight = ns.db.flight or {}
    LoadStatic()
end

function F.GetText()
    if not flight then return "|cff888888" .. L["Not flying"] .. "|r" end
    local t = TimeString()
    local dest = ShortName(flight.to)
    if dest then return dest .. "  " .. t end
    return t
end

-- narrow left/right panel: only the time
function F.GetSideText()
    if not flight then return "" end
    return (TimeString())
end

function F.GetIcon()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local tex = (faction == "Horde") and "Interface\\Icons\\Ability_Mount_Wyvern_01" or F.icon
    return tex, not flight
end

function F.Tooltip(_, tt)
    tt:AddLine("UP: Flight Time", 1, 0.82, 0)
    if not flight then
        tt:AddLine(L["Not flying"], 0.7, 0.7, 0.7)
        return
    end
    if flight.from then tt:AddDoubleLine(L["From"], flight.from, 1, 1, 1, 1, 1, 1) end
    if flight.to then tt:AddDoubleLine(L["Destination"], flight.to, 1, 1, 1, 1, 1, 1) end
    local known, est = Known()
    if known then
        tt:AddDoubleLine(L["Remaining"], (est and "~" or "") .. Clock(known - Elapsed()), 1, 1, 1, 0.3, 1, 0.3)
    else
        tt:AddDoubleLine(L["Elapsed"], Clock(Elapsed()), 1, 1, 1, 1, 1, 1)
    end
end

ns.RegisterFeature(F)
