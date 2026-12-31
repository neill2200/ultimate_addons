-- Ultimate Combat - Level-up banner (shared by all class modules)
-- When you level up, a banner in your faction's style (Alliance blue and gold,
-- Horde red and iron) shows your new level and how the last level went:
-- time it took (from the game's /played), kills and best kill streak, plus
-- the stats of your class module. Levelling up in combat: the banner waits
-- until the fight is over.
--
-- The class module adds its stats with info.levelUp:
--   stats   list of { key, label, example, hideZero, format(value, L, M) }
--           key: saved number per level; label: translation of "%d ...";
--           example: value for the Test button; hideZero: leave the stat out
--           while it is 0; format: own text (optional)
--   lines   which stats go on which line, e.g. { { "time", "kills", "streak" },
--           { "finishers" } }. "time", "kills" and "streak" are the shared ones.
--   OnKill(info, stats)  count a kill (info from UC:OnKill)
--   Start(M) / Stop(M)   start / stop the class's own trackers; M:Stats()
--                        returns the stats of the current level

local _, UC = ...

local SHOW_TIME, FADE_IN, FADE_OUT = 5, 0.25, 0.8
-- Warcraft fonts for Latin letters; the game's own font for Russian,
-- Korean and Chinese (Morpheus/Friz don't have those letters).
local LATIN = not ({ ruRU = true, koKR = true, zhCN = true, zhTW = true })[GetLocale()]
local TITLE_FONT = LATIN and "Fonts\\MORPHEUS.TTF" or STANDARD_TEXT_FONT
local SUB_FONT = LATIN and "Fonts\\FRIZQT__.TTF" or STANDARD_TEXT_FONT
local MEDIA = UC.MEDIA

local M = {
    -- Not settings but this character's own data (stats of the current level): never copied
    -- from another character.
    charData = { "level" },
    defaults = {
        enabled = true,
        scale = 1.0,
        hideGame = true, -- hide the game's own level-up display
        point = { "CENTER", "CENTER", 0, 160 },
        -- Which stats the banner shows (settings: "Shown in the banner").
        -- A stat is shown unless it is set to false here.
        show = {},
        -- Stats of the level you're on right now (kept between sessions).
        level = { time = 0, kills = 0, bestStreak = 0, at = 0 },
    },
}

local frame, bg, glow, title, sub, emblem
local shownAt
local preview = false

---------------------------------------------------------------------------
-- Stats of the current level
---------------------------------------------------------------------------

local function ClassHooks()
    return UC.class and UC.class.levelUp or {}
end

local function Stats() return M.db.level end
function M:Stats() return Stats() end

local function ResetStats(level)
    local s = { time = 0, kills = 0, bestStreak = 0, at = level or 0 }
    for _, st in ipairs(ClassHooks().stats or {}) do s[st.key] = 0 end
    M.db.level = s
end

local function FormatTime(sec)
    local L = UC.L
    sec = math.floor(sec or 0)
    local h, m = math.floor(sec / 3600), math.floor((sec % 3600) / 60)
    if h > 0 then return string.format(L.LVL_TIME_HM, h, m) end
    return string.format(L.LVL_TIME_M, math.max(1, m))
end

-- Copper as "1g 24s 5c" (with the game's coin icons when it has them).
-- Also used by class stats (M.FormatMoney).
local function FormatMoney(copper)
    copper = math.floor(copper or 0)
    if GetCoinTextureString then
        local ok, text = pcall(GetCoinTextureString, copper)
        if ok and text then return text end
    end
    local g, sv, c = math.floor(copper / 10000), math.floor((copper % 10000) / 100), copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if sv > 0 then parts[#parts + 1] = sv .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

M.FormatMoney = FormatMoney

-- The shared stats; the class module adds its own (info.levelUp.stats).
local CORE_STATS = {
    time   = { key = "time" },
    kills  = { key = "kills", label = "LVL_KILLS", example = 45 },
    streak = { key = "streak", field = "bestStreak", label = "LVL_STREAK", example = 8 },
}

local function StatDef(key)
    if CORE_STATS[key] then return CORE_STATS[key] end
    for _, st in ipairs(ClassHooks().stats or {}) do
        if st.key == key then return st end
    end
end

-- The stats in the order they appear on the banner (for the settings).
function M:StatKeys()
    local keys = {}
    for _, line in ipairs(ClassHooks().lines or { { "time", "kills", "streak" } }) do
        for _, key in ipairs(line) do keys[#keys + 1] = key end
    end
    return keys
end

-- Example values for the Test button: { field = value }.
local function Examples()
    local ex = {}
    for _, key in ipairs(M:StatKeys()) do
        local st = StatDef(key)
        if st and st.example then ex[st.field or st.key] = st.example end
    end
    return ex
end

-- One line per entry of info.levelUp.lines. Only the stats switched on in
-- the settings; class stats marked hideZero are left out while they are 0.
local function StatsLine(s)
    local L, show = UC.L, M.db.show
    local lines = {}
    for _, line in ipairs(ClassHooks().lines or { { "time", "kills", "streak" } }) do
        local parts = {}
        for _, key in ipairs(line) do
            local st = StatDef(key)
            if st and show[key] ~= false then
                local value = s[st.field or st.key] or 0
                local text
                if key == "time" then
                    text = FormatTime(s.time)
                elseif not (st.hideZero and value <= 0) then
                    if st.format then
                        text = st.format(value, L, M)
                    else
                        text = string.format(L[st.label] or (st.label .. " %d"), value)
                    end
                end
                if text then parts[#parts + 1] = text end
            end
        end
        if #parts > 0 then lines[#lines + 1] = table.concat(parts, "  ·  ") end
    end
    return table.concat(lines, "\n")
end

---------------------------------------------------------------------------
-- Banner
---------------------------------------------------------------------------

local function Faction()
    local f = UC.Clean(UnitFactionGroup("player"))
    return f == "Horde" and "Horde" or "Alliance"
end

local function Create()
    frame = CreateFrame("Frame", "UltimateCombatLevelUp", UIParent)
    frame:SetFrameStrata("HIGH")
    frame:SetSize(512, 256)
    bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    -- Pulse: a bright copy of the banner on top that glows in and out.
    glow = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    glow:SetAllPoints()
    glow:SetBlendMode("ADD")
    glow:SetAlpha(0)
    local pulser = CreateFrame("Frame", nil, frame) -- only runs while the banner is shown
    pulser:SetScript("OnUpdate", function()
        glow:SetAlpha(0.3 + 0.3 * math.sin(GetTime() * 4))
    end)
    -- Faction emblem: big and see-through, in the background behind the text.
    emblem = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    emblem:SetAlpha(0.28)
    title = frame:CreateFontString(nil, "OVERLAY")
    title:SetShadowOffset(3, -3)
    title:SetShadowColor(0, 0, 0, 0.9)
    sub = frame:CreateFontString(nil, "OVERLAY")
    sub:SetShadowOffset(1, -1)
    sub:SetShadowColor(0, 0, 0, 1)
    sub:SetJustifyH("CENTER")
    sub:SetSpacing(3)
    UC:MakeMovable(frame, M.db, function() return M.moving end)
    frame:Hide()
end

-- The game's faction emblems, best first. The first one this client has is
-- used: { file, left, right, top, bottom } (part of the image to show).
local EMBLEMS = {
    Horde = {
        { "Interface\\Timer\\Horde-Logo", 0, 1, 0, 1 },
        { "Interface\\PVPFrame\\PVP-Currency-Horde", 0, 1, 0, 1 },
        { "Interface\\TargetingFrame\\UI-PVP-Horde", 0.03, 0.62, 0, 0.62 },
    },
    Alliance = {
        { "Interface\\Timer\\Alliance-Logo", 0, 1, 0, 1 },
        { "Interface\\PVPFrame\\PVP-Currency-Alliance", 0, 1, 0, 1 },
        { "Interface\\TargetingFrame\\UI-PVP-Alliance", 0.03, 0.62, 0, 0.62 },
    },
}

local function SetEmblem()
    for _, e in ipairs(EMBLEMS[Faction()]) do
        emblem:SetTexture(nil)
        emblem:SetTexture(e[1])
        local id = emblem.GetTextureFileID and emblem:GetTextureFileID()
        if id and id ~= 0 then
            emblem:SetTexCoord(e[2], e[3], e[4], e[5])
            return true
        end
    end
    -- Couldn't tell which exist (older API): use the classic PvP icon.
    if not emblem.GetTextureFileID then
        local e = EMBLEMS[Faction()][3]
        emblem:SetTexture(e[1]); emblem:SetTexCoord(e[2], e[3], e[4], e[5])
        return true
    end
    emblem:SetTexture(nil)
    return false
end

-- One line of stats sits in the middle of the banner; more lines move the
-- title up to make room.
local function Layout()
    local s = M.db.scale
    local oneLine = (frame.lines or 1) <= 1
    frame:SetSize(512 * s, 256 * s)
    bg:SetTexture(MEDIA .. "LevelUp_" .. Faction())
    glow:SetTexture(MEDIA .. "LevelUp_" .. Faction())
    -- Fonts first (text can't be set before a font exists).
    if not title:SetFont(TITLE_FONT, math.floor(46 * s), "OUTLINE") then
        title:SetFont(STANDARD_TEXT_FONT, math.floor(46 * s), "OUTLINE")
    end
    local subSize = math.max(8, math.floor((oneLine and 15 or 14) * s))
    if not sub:SetFont(SUB_FONT, subSize, "OUTLINE") then
        sub:SetFont(STANDARD_TEXT_FONT, subSize, "OUTLINE")
    end
    -- Big emblem in the middle of the banner, title and stats on top of it.
    local size = 190 * s
    emblem:SetShown(SetEmblem())
    emblem:SetSize(size, size)
    emblem:ClearAllPoints()
    emblem:SetPoint("CENTER", frame, "CENTER", 0, 0)
    title:ClearAllPoints()
    title:SetPoint("CENTER", frame, "CENTER", 0, (oneLine and 16 or 26) * s)
    sub:ClearAllPoints()
    sub:SetPoint("TOP", frame, "CENTER", 0, (oneLine and -16 or -6) * s)
    title:SetTextColor(1, 0.82, 0.24)
    sub:SetTextColor(0.95, 0.95, 0.95)
end

local function Fade(_, elapsed)
    if not shownAt then return end
    local t = GetTime() - shownAt
    if t < FADE_IN then
        frame:SetAlpha(t / FADE_IN)
    elseif t < SHOW_TIME then
        frame:SetAlpha(1)
    elseif t < SHOW_TIME + FADE_OUT then
        frame:SetAlpha(1 - (t - SHOW_TIME) / FADE_OUT)
    else
        shownAt = nil
        frame:SetScript("OnUpdate", nil)
        if preview then M:SetLocked(UC.db.locked) else frame:Hide() end
    end
end

-- Sets the stats text and lays the banner out for its number of lines.
local function SetStatsText(text)
    text = text or ""
    local n = 1
    for _ in text:gmatch("\n") do n = n + 1 end
    frame.lines = n
    Layout()
    sub:SetText(text)
end

local function Show(level, statsText)
    if not frame then return end
    SetStatsText(statsText)
    title:SetText("")
    title:SetText(string.format(UC.L.LVL_TITLE, level))
    frame:SetAlpha(0)
    frame:Show()
    shownAt = GetTime()
    frame:SetScript("OnUpdate", Fade)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
local lastTick
local pending          -- banner waiting for the end of combat: { level, text }

-- Time played on this level, from the game (/played). The game answers a
-- request with TIME_PLAYED_MSG (total, this level); the addon asks once
-- after login, quietly (the usual chat lines are hidden for that one
-- answer), and counts on from there.
local played           -- { sec = time played on the level, at = GetTime(), level = n }
local muted = {}

local function Unmute()
    for _, cf in ipairs(muted) do cf:RegisterEvent("TIME_PLAYED_MSG") end
    muted = {}
end

local function RequestPlayed()
    if not RequestTimePlayed or InCombatLockdown() then return end
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local cf = _G["ChatFrame" .. i]
        if cf and cf:IsEventRegistered("TIME_PLAYED_MSG") then
            cf:UnregisterEvent("TIME_PLAYED_MSG")
            muted[#muted + 1] = cf
        end
    end
    RequestTimePlayed()
    C_Timer.After(5, Unmute) -- never keep the chat muted if no answer comes
end

local function PlayedThisLevel(level)
    if played and played.level == level then
        return played.sec + (GetTime() - played.at)
    end
end

-- The game's own level-up display. Depending on the client it is the
-- "LevelUpDisplay" banner or a toast (EventToastManagerFrame); whichever
-- exists is kept from showing while our banner is on. The chat line
-- ("Congratulations, you have reached level ...") stays.
local function HideGameLevelUp(on)
    if LevelUpDisplay then
        if on then
            LevelUpDisplay:UnregisterEvent("PLAYER_LEVEL_UP")
        else
            LevelUpDisplay:RegisterEvent("PLAYER_LEVEL_UP")
        end
    end
end

local function CloseGameToast()
    local t = EventToastManagerFrame
    if not t or not t:IsShown() then return end
    if t.CloseActiveToasts then
        pcall(t.CloseActiveToasts, t)
    else
        t:Hide()
    end
end

local function ShowWhenFree(level, text)
    if UC.Clean(UnitAffectingCombat("player")) or InCombatLockdown() then
        pending = { level = level, text = text }
    else
        Show(level, text)
    end
end

events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if not M.enabled then return end
    if event == "PLAYER_LEVEL_UP" then
        if M.db.hideGame then
            -- the game's toast appears a moment after the event
            C_Timer.After(0.05, CloseGameToast)
            C_Timer.After(0.5, CloseGameToast)
        end
        local level = UC.Clean(arg1) or (UC.Clean(UnitLevel("player")) or 0) + 1
        local s = Stats()
        s.bestStreak = math.max(s.bestStreak, UC.killStreak or 0)
        -- Time on the finished level: the game's /played if we have it.
        local t = PlayedThisLevel(level - 1)
        if t then s.time = t end
        -- Only show stats that belong to the level just finished.
        local text = (s.at == level - 1) and StatsLine(s) or nil
        ResetStats(level)
        played = { sec = 0, at = GetTime(), level = level }
        ShowWhenFree(level, text)
    elseif event == "TIME_PLAYED_MSG" then
        local thisLevel = UC.Clean(arg2)
        if thisLevel then
            played = { sec = thisLevel, at = GetTime(), level = UC.Clean(UnitLevel("player")) }
        end
        if #muted > 0 then C_Timer.After(0.5, Unmute) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then
            local p = pending
            pending = nil
            Show(p.level, p.text)
        end
    end
end)

-- Time played on this level: counted while you're logged in.
local function Tick()
    if not M.enabled then return end
    local now = GetTime()
    if lastTick then Stats().time = Stats().time + (now - lastTick) end
    lastTick = now
    local s = Stats()
    s.bestStreak = math.max(s.bestStreak, UC.killStreak or 0)
end

---------------------------------------------------------------------------
-- Module interface
---------------------------------------------------------------------------

function M:Test()
    if not frame then return end
    local level = UC.Clean(UnitLevel("player")) or 1
    local s = Stats()
    local t = PlayedThisLevel(level)
    if t then s.time = t end
    -- Your real stats; the ones still at 0 get an example value, so the
    -- test shows every line of the banner.
    local sample = {}
    for k, v in pairs(s) do sample[k] = v end
    for k, v in pairs(Examples()) do
        if (sample[k] or 0) == 0 then sample[k] = v end
    end
    Show(level + 1, StatsLine(sample))
end

function M:ApplySettings()
    HideGameLevelUp(self.enabled and self.db.hideGame)
    if not frame then return end
    Layout()
    if preview and not shownAt then self:SetLocked(UC.db.locked) end
end

function M:Enable()
    if not frame then Create() end
    -- Stats belong to the level you're on; a different level (other
    -- character data, level gained elsewhere) starts fresh.
    local level = UC.Clean(UnitLevel("player")) or 0
    if Stats().at ~= level then ResetStats(level) end
    for _, st in ipairs(ClassHooks().stats or {}) do
        Stats()[st.key] = Stats()[st.key] or 0
    end
    Layout()
    events:RegisterEvent("PLAYER_LEVEL_UP")
    HideGameLevelUp(self.db.hideGame)
    events:RegisterEvent("TIME_PLAYED_MSG")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    -- Ask the game for the time played once, a few seconds after login.
    if not played and not self.playedAsked then
        self.playedAsked = true
        C_Timer.After(8, function()
            if InCombatLockdown() then
                -- try again after the fight
                local f = CreateFrame("Frame")
                f:RegisterEvent("PLAYER_REGEN_ENABLED")
                f:SetScript("OnEvent", function(self2) self2:UnregisterAllEvents(); RequestPlayed() end)
            else
                RequestPlayed()
            end
        end)
    end
    if not self.killHooked then
        self.killHooked = true
        UC:OnKill(function(info)
            if not M.enabled then return end
            local s = Stats()
            s.kills = (s.kills or 0) + 1
            local hooks = ClassHooks()
            if hooks.OnKill then hooks.OnKill(info, s) end
        end)
    end
    lastTick = GetTime()
    if not self.ticker then self.ticker = C_Timer.NewTicker(1, Tick) end
    if ClassHooks().Start then ClassHooks().Start(self) end
end

function M:Disable()
    events:UnregisterAllEvents()
    if ClassHooks().Stop then ClassHooks().Stop(self) end
    HideGameLevelUp(false)
    if self.ticker then self.ticker:Cancel(); self.ticker = nil end
    lastTick = nil
    if frame then frame:Hide(); frame:SetScript("OnUpdate", nil) end
    shownAt = nil
end

function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

function M:SetLocked(locked)
    if not frame then return end
    locked = locked and not self.moving
    preview = not locked
    frame:EnableMouse(not locked)
    if preview then
        if shownAt then return end -- a test is playing; it returns here after
        Layout()
        title:SetText("")
        title:SetText(string.format(UC.L.LVL_TITLE, (UC.Clean(UnitLevel("player")) or 1) + 1))
        local st = Stats()
        local t = PlayedThisLevel(UC.Clean(UnitLevel("player")) or 0)
        if t then st.time = t end
        SetStatsText(StatsLine(st))
        frame:SetAlpha(1)
        frame:Show()
    elseif not shownAt then
        frame:Hide()
    end
end

-- "Test all" in the settings shows the banner too.
function M:SetTest(on)
    if on then self:Test() end
end

UC.perfFrames["level-up banner: events"] = events
UC:RegisterModule("LevelUp", M)
