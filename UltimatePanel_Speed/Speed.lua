----------------------------------------------------------------------
-- UP: Speed
-- Shows how fast the character is moving right now (running, swimming,
-- mounted or flying) as a percentage of the normal run speed (7 yards/s).
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local S = {
    key = "speed",
    name = "UP: Speed",
    order = 10,
    defaultArea = "RIGHT",
    icon = "Interface\\Icons\\Ability_Rogue_Sprint",
    tooltipBar = true,
    tooltipSide = true,
}
ns.Speed = S

local BASE = 7            -- normal run speed in yards per second

local speed, lastX, lastY, lastInst, lastT    -- current speed (yards/s), last sampled position

local function Num(v)
    if type(v) == "number" and not (issecretvalue and issecretvalue(v)) then return v end
end

-- speed from the game; nil when the value is secret or missing
local function GameSpeed()
    if not GetUnitSpeed then return end
    local ok, cur = pcall(GetUnitSpeed, "player")
    if ok then return Num(cur) end
end

-- fallback: distance walked between two samples
local function MeasuredSpeed(now)
    if not UnitPosition then return end
    local ok, y, x, _, inst = pcall(UnitPosition, "player")
    if not ok then return end
    x, y = Num(x), Num(y)
    if not (x and y) then lastX = nil return end
    local result
    if lastX and lastT and inst == lastInst and now > lastT then
        local dx, dy = x - lastX, y - lastY
        result = math.sqrt(dx * dx + dy * dy) / (now - lastT)
    end
    lastX, lastY, lastInst, lastT = x, y, inst, now
    return result
end

local function Sample()
    local now = GetTime()
    local v = GameSpeed()
    if v == nil then v = MeasuredSpeed(now) end
    if v ~= nil and v < 0.5 then v = 0 end
    speed = v
end

-- what the character is doing: Flying, Swimming, Mounted or Running
local function Mode()
    local function check(fn) if fn then local ok, r = pcall(fn); return ok and r and not (issecretvalue and issecretvalue(r)) end end
    if check(IsFlying) then return L["Flying"] end
    if check(IsSwimming) then return L["Swimming"] end
    if check(IsMounted) then return L["Mounted"] end
    return L["Running"]
end

local function Percent() return speed and speed > 0 and math.floor(speed / BASE * 100 + 0.5) or nil end

function S.GetText()
    local p = Percent()
    if not p then return "|cff8888880%|r" end
    return p .. "%"
end

S.GetSideText = S.GetText

function S.Tooltip(_, tt)
    tt:AddLine("UP: Speed", 1, 0.82, 0)
    local p = Percent()
    if not p then
        tt:AddLine(L["Standing still"], 0.7, 0.7, 0.7)
        return
    end
    tt:AddDoubleLine(L["Mode"], Mode(), 1, 1, 1, 1, 1, 1)
    tt:AddDoubleLine(L["Speed"], p .. "%", 1, 1, 1, 1, 1, 1)
    tt:AddDoubleLine(L["Yards per second"], string.format("%.1f", speed), 1, 1, 1, 1, 1, 1)
end

-- refresh the panel when the speed changes
local lastText
local acc = 0
local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.25 then return end
    acc = 0
    if not ns.ready or not ns.IsFeatureShown(S) then lastX = nil return end
    Sample()
    local text = S.GetText()
    if text ~= lastText then
        lastText = text
        ns.Refresh()
    end
end)

ns.RegisterFeature(S)
