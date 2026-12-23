-- Ultimate Battlegrounds - Win prediction
-- Arathi Basin and Darkspear Islands: "Horde wins in 4:12".
-- Each side earns points every few seconds for the capture points it holds;
-- the time a side needs = (points still missing) / (points per second for
-- its bases). The side that gets there first is shown. The score comes from
-- the game's score bar, the bases from the capture-point list.

local _, UBG = ...

local M = {
    defaults = { enabled = true, point = { "TOP", "TOP", 0, -120 } },
}

local SCORE_WIDGET = 7467 -- the score bar (Alliance left) on Forever
-- points per second by bases held (index 1 = none)
local RATES = {
    AB = { 0, 10 / 12, 10 / 9, 10 / 6, 10 / 3, 30 },
    DI = { 0, 1, 1.5, 2, 25 },
}

local function Num(v)
    v = UBG.Clean(v)
    return type(v) == "number" and v or nil
end

-- alliance, horde, max (nil when the game doesn't tell)
local function Score()
    local W = C_UIWidgetManager
    if not (W and W.GetDoubleStatusBarWidgetVisualizationInfo) then return end
    local ok, info = pcall(W.GetDoubleStatusBarWidgetVisualizationInfo, SCORE_WIDGET)
    if not ok or type(info) ~= "table" then return end
    local a, h, max = Num(info.leftBarValue), Num(info.rightBarValue), Num(info.leftBarMax)
    if a and h and max and max > 0 then return a, h, max end
end

-- "Alliance"/"Horde", seconds; or nil
function M.Predict(key, a, h, max, aBases, hBases)
    local rates = RATES[key]
    if not rates then return end
    local function Time(score, bases)
        local r = rates[math.min(#rates, (bases or 0) + 1)] or 0
        if score >= max then return 0 end
        if r <= 0 then return math.huge end
        return (max - score) / r
    end
    local ta, th = Time(a, aBases), Time(h, hBases)
    if ta == th or ta == 0 or th == 0 then return end
    if ta < th then return "Alliance", ta else return "Horde", th end
end

-- The result lives in M.current = { side, secs } (nil: nothing to show);
-- the match timer's row shows it with a button to post it.
-- The score only moves every few seconds: the time is kept as an end time
-- and counts down every second, and is only worked out again when the score
-- or the bases change.
local lastKey
local function Set(side, secs, key)
    if not side then M.current, lastKey = nil, nil; return end
    if key and key == lastKey and M.current then return end
    lastKey = key
    M.current = { side = side, ends = GetTime() + secs }
end

local function Update()
    if M.testing then return end
    local bg = UBG.bg
    local key = bg and bg.key
    if not (M.enabled and RATES[key] and bg.startedAt and not bg.endedAt) then Set(nil); return end
    local a, h, max = Score()
    local obj = UBG.modules.Objectives
    if not (a and obj and obj.CountBases) then Set(nil); return end
    local ab, hb = obj.CountBases()
    local side, secs = M.Predict(key, a, h, max, ab, hb)
    if not side or secs == math.huge then Set(nil); return end
    Set(side, secs, table.concat({ a, h, max, ab, hb }, ":"))
end

-- "Alliance wins in 19:36" (the faction in the game's language)
function M.Text(cur)
    cur = cur or M.current
    if not cur then return end
    local name = cur.side == "Alliance" and (FACTION_ALLIANCE or "Alliance") or (FACTION_HORDE or "Horde")
    local secs = cur.ends and math.max(0, cur.ends - GetTime()) or cur.secs or 0
    return string.format(UBG.L.WIN_IN, name, UBG.FormatTime(math.ceil(secs)))
end

-- The same in English, for the chat (players of every language read it)
function M.ChatText(cur)
    cur = cur or M.current
    if not cur then return end
    local secs = cur.ends and math.max(0, cur.ends - GetTime()) or cur.secs or 0
    return string.format(UBG.enUS.WIN_IN, cur.side == "Alliance" and "Alliance" or "Horde", UBG.FormatTime(math.ceil(secs)))
end

local driver = CreateFrame("Frame")
M.driver = driver -- for tests
driver:SetScript("OnUpdate", function(self, e)
    self.t = (self.t or 0) + e
    if self.t < 1 then return end
    self.t = 0
    Update()
end)

function M:Enable() Update() end
function M:Disable() Set(nil) end

function M:SetTest(on)
    self.testing = on
    if on and (UBG.testBG == "AB" or UBG.testBG == "DI") then
        Set(UBG.Call(UnitFactionGroup, "player") == "Horde" and "Horde" or "Alliance", 1176)
    else
        Set(nil)
        if not on then Update() end
    end
end

UBG:RegisterModule("WinTimer", M)
