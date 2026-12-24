-- Ultimate Battlegrounds - Match stats
-- Your own line of the scoreboard (killing blows, honorable kills, deaths,
-- honor, damage, healing) in a small frame, kept fresh during the match.
-- Reads the scoreboard, not the combat log (the Forever client blocks it).

local _, UBG = ...

local STATS = {
    { key = "kb", label = "S_ST_KB", field = "killingBlows", old = 2 },
    { key = "hk", label = "S_ST_HK", field = "honorableKills", old = 3 },
    { key = "deaths", label = "S_ST_DEATHS", field = "deaths", old = 4 },
    { key = "honor", label = "S_ST_HONOR", field = "honorGained", old = 5 },
    { key = "damage", label = "S_ST_DAMAGE", field = "damageDone", old = 10 },
    { key = "healing", label = "S_ST_HEALING", field = "healingDone", old = 11 },
}

local M = {
    STATS = STATS,
    defaults = {
        enabled = true,
        point = { "RIGHT", "RIGHT", -40, 120 },
        show = { kb = true, hk = true, deaths = true, honor = true, damage = true, healing = false, rep = true },
        leaveSummary = true, -- the summary window when you leave the battleground
        scale = 1,
    },
}

local frame
local current = {}

local CreateRep -- the reputation bar, below
local match = {} -- what we know of the match you are in (kept until you leave)

local function Create()
    frame = CreateFrame("Frame", "UltimateBattlegroundsStats", UIParent)
    frame:SetSize(170, 20)
    UBG:AddBackdrop(frame, 0.45)
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOPLEFT", 6, -5)
    frame.title:SetText(UBG.L.S_STATS)
    UBG:MakeCollapsible(frame, "stats", function() if M.Redraw then M.Redraw() end end)
    frame.rows = {}
    for i, s in ipairs(STATS) do
        local r = {}
        r.label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.value = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.label:SetJustifyH("LEFT")
        r.value:SetJustifyH("RIGHT")
        frame.rows[i] = r
    end
    UBG:AddMoverBackground(frame)
    UBG:MakeMovable(frame, M.db, function() return M.moving end)
    frame:Hide()
    CreateRep()
end

local function Short(n)
    if not n then return "-" end
    if n >= 1000000 then return string.format("%.1fM", n / 1000000) end
    if n >= 10000 then return string.format("%.0fk", n / 1000) end
    return tostring(n)
end

-- Battleground reputation factions, by battleground and your side.
local REP_FACTIONS = {
    WSG = { Alliance = 890, Horde = 889 }, -- Silverwing Sentinels / Warsong Outriders
    AB = { Alliance = 509, Horde = 510 },  -- League of Arathor / The Defilers
    AV = { Alliance = 730, Horde = 729 },  -- Stormpike Guard / Frostwolf Clan
    DI = { Alliance = 2799, Horde = 2798 }, -- Theramore Expeditionary Force / Darkspear Raiders
}
M.REP_FACTIONS = REP_FACTIONS
-- Darkspear Islands is Forever's own: a side whose faction id isn't known
-- has it found by name in your reputation list and remembered.
local DI_FACTIONS = {}
function M.FindDIFaction()
    local side = UBG.Clean(UBG.Call(UnitFactionGroup, "player"))
    if not side then return end
    REP_FACTIONS.DI = REP_FACTIONS.DI or {}
    if REP_FACTIONS.DI[side] then return REP_FACTIONS.DI[side] end
    UBG.db.diFaction = UBG.db.diFaction or {}
    if UBG.db.diFaction[side] then REP_FACTIONS.DI[side] = UBG.db.diFaction[side]; return UBG.db.diFaction[side] end
    local names = DI_FACTIONS[side]
    if not names then return end
    local want = {}
    for _, n in ipairs(names) do want[n] = true end
    local C = C_Reputation
    local n = 0
    if C and C.GetNumFactions then n = UBG.Clean(UBG.Call(C.GetNumFactions)) or 0
    elseif GetNumFactions then n = UBG.Clean(UBG.Call(GetNumFactions)) or 0 end
    for i = 1, tonumber(n) or 0 do
        local name, id
        if C and C.GetFactionDataByIndex then
            local ok, d = pcall(C.GetFactionDataByIndex, i)
            if ok and type(d) == "table" then name, id = d.name, d.factionID end
        elseif GetFactionInfo then
            local r = { pcall(GetFactionInfo, i) }
            if r[1] then name, id = r[2], r[15] end
        end
        name, id = UBG.Clean(name), UBG.Clean(id)
        if type(name) == "string" and want[name] and tonumber(id) then
            REP_FACTIONS.DI[side] = id
            UBG.db.diFaction[side] = id
            UBG:Log(string.format("Darkspear reputation: %s (%d)", name, id))
            return id
        end
    end
end

-- { name, standing = "Friendly", cur = 3423, max = 6000, reaction = 5 } or nil.
-- Uses the battleground's faction; elsewhere (or a Darkspear Islands faction
-- that isn't found) the reputation you watch on the experience bar.
function M.ReadRep(key)
    if key == "DI" then M.FindDIFaction() end
    local side = UBG.Clean(UBG.Call(UnitFactionGroup, "player"))
    local id = key and REP_FACTIONS[key] and side and REP_FACTIONS[key][side]
    local name, reaction, low, high, value
    if C_Reputation and C_Reputation.GetFactionDataByID and id then
        local ok, d = pcall(C_Reputation.GetFactionDataByID, id)
        if ok and type(d) == "table" then
            name, reaction, low, high, value = d.name, d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding
        end
    end
    if not name and id and GetFactionInfoByID then
        local ok, n, _, st, bmin, bmax, bval = pcall(GetFactionInfoByID, id)
        if ok then name, reaction, low, high, value = n, st, bmin, bmax, bval end
    end
    if not name and C_Reputation and C_Reputation.GetWatchedFactionData then
        local ok, d = pcall(C_Reputation.GetWatchedFactionData)
        if ok and type(d) == "table" then
            name, reaction, low, high, value = d.name, d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding
        end
    end
    if not name and GetWatchedFactionInfo then
        local ok, n, st, bmin, bmax, bval = pcall(GetWatchedFactionInfo)
        if ok then name, reaction, low, high, value = n, st, bmin, bmax, bval end
    end
    name, reaction, low, high, value = UBG.Clean(name), UBG.Clean(reaction), UBG.Clean(low), UBG.Clean(high), UBG.Clean(value)
    if type(name) ~= "string" or name == "" or type(reaction) ~= "number" then return nil end
    local out = { name = name, reaction = reaction, standing = _G["FACTION_STANDING_LABEL" .. reaction] or "?",
                  value = type(value) == "number" and value or nil } -- the raw total, to count what you gained
    if type(low) == "number" and type(high) == "number" and type(value) == "number" and high > low then
        out.cur, out.max = value - low, high - low
    end
    return out
end

---------------------------------------------------------------------------
-- Reputation bar: its own bar in the panel (below the stats), filled in the
-- colour of your standing: name left, what you gained this match in the
-- middle ("+350"), progress right ("3423/6000").
---------------------------------------------------------------------------

local repFrame

function CreateRep()
    local f = CreateFrame("Frame", "UltimateBattlegroundsRep", UIParent)
    f:SetSize(170, 22)
    f:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -6) -- below the stats (outside the panel)
    UBG:AddBackdrop(f, 0.45)
    f.bar = CreateFrame("StatusBar", nil, f)
    f.bar:SetPoint("TOPLEFT", 4, -4)
    f.bar:SetPoint("BOTTOMRIGHT", -4, 4)
    f.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    f.bar:SetMinMaxValues(0, 1)
    f.bar.bg = f.bar:CreateTexture(nil, "BACKGROUND")
    f.bar.bg:SetAllPoints()
    f.bar.bg:SetColorTexture(0, 0, 0, 0.5)
    -- in the bar: the faction's name left (cut short if it doesn't fit),
    -- progress right; after the bar, on the panel: gained this match
    -- ("+9999" at most), so its colour never meets the bar's
    f.value = f.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.value:SetPoint("RIGHT", -4, 0)
    f.value:SetJustifyH("RIGHT")
    f.value:SetWordWrap(false)
    f.gain = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.gain:SetPoint("RIGHT", f, "RIGHT", -5, 0)
    f.gain:SetJustifyH("RIGHT")
    f.gain:SetWordWrap(false)
    f.text = f.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetPoint("LEFT", 4, 0)
    f.text:SetPoint("RIGHT", f.value, "LEFT", -6, 0)
    f.text:SetJustifyH("LEFT")
    f.text:SetWordWrap(false)
    -- fonts are fitted to the width: again once the panel sets the real one
    f:SetScript("OnSizeChanged", function() if f.fit then f.fit() end end)
    f:Hide()
    repFrame = f
end

-- Long faction names and standings (German, French, Russian ...) must fit.
local function FitRep()
    local f = repFrame
    if not f then return end
    f.fit = FitRep
    -- the bar ends where the "+gained" starts (room kept for its width)
    local gw = 0
    if f.gain:IsShown() then
        UBG.FitFonts({ f.gain }, 60)
        gw = math.ceil((f.gain:GetStringWidth() or 0)) + 8
    end
    f.bar:ClearAllPoints()
    f.bar:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    f.bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4 - gw, 4)
    -- the bar's width from the frame's (its own isn't laid out yet)
    local barW = (f:GetWidth() or 0) - 4 - 4 - gw
    UBG.FitFonts({ f.text, f.value }, barW - 8 - 6)
end

-- "Hide factions at Exalted" (a Wallet setting) hides them everywhere
local function HiddenExalted(rep)
    local w = UBG.modules.Wallet
    return rep and w and w.db and w.db.hideExalted and type(rep.reaction) == "number" and rep.reaction >= 8
end

-- rep: from M.ReadRep (nil hides the bar)
local function DrawRep(rep)
    if not repFrame then return end
    if HiddenExalted(rep) then rep = nil end
    if not rep or M.db.show.rep == false then
        if repFrame:IsShown() then repFrame:Hide(); if UBG.RelayoutPanel then UBG.RelayoutPanel() end end
        return
    end
    local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[rep.reaction] or { r = 0, g = 0.6, b = 0.1 }
    repFrame.bar:SetStatusBarColor(c.r, c.g, c.b)
    repFrame.bar:SetValue(rep.cur and rep.max > 0 and math.min(1, rep.cur / rep.max) or 1)
    repFrame.text:SetText(rep.name)
    -- the progress only (the bar's colour shows the standing); the name of
    -- the standing only when there is no progress (Exalted)
    repFrame.value:SetText(rep.cur and (rep.cur .. "/" .. rep.max) or rep.standing)
    -- gained since the match started (the same faction only)
    local g = rep.gained
    if g == nil and rep.value and match.repStart and rep.name == match.repName then g = rep.value - match.repStart end
    if type(g) == "number" then
        g = math.max(-9999, math.min(9999, g))
        repFrame.gain:SetText((g >= 0 and "+" or "") .. g)
        if g > 0 then repFrame.gain:SetTextColor(0.3, 1, 0.3) elseif g < 0 then repFrame.gain:SetTextColor(1, 0.35, 0.35)
        else repFrame.gain:SetTextColor(0.7, 0.7, 0.7) end
        repFrame.gain:Show()
    else
        repFrame.gain:SetText("")
        repFrame.gain:Hide()
    end
    FitRep()
    if not repFrame:IsShown() then repFrame:Show(); if UBG.RelayoutPanel then UBG.RelayoutPanel() end end
end
M.DrawRep = DrawRep

local function Layout(values)
    local L = UBG.L
    local y = -22
    local folded = frame.ubgCollapsed and frame.ubgCollapsed()
    local hideRows = folded and not frame.ubgAnimating -- rows go once it has slid shut
    for i, s in ipairs(STATS) do
        local r = frame.rows[i]
        if M.db.show[s.key] and not hideRows then
            r.label:ClearAllPoints(); r.label:SetPoint("TOPLEFT", 8, y)
            r.value:ClearAllPoints(); r.value:SetPoint("TOPRIGHT", -8, y)
            r.label:SetText(L[s.label])
            local v = values[s.key]
            if UBG.IsSecret(v) then
                -- Hidden from addons, but the game can still draw it: hand it
                -- straight to the text (no maths or comparing on it).
                if not pcall(r.value.SetText, r.value, v) then r.value:SetText("?") end
            else
                r.value:SetText(Short(v))
            end
            r.label:Show(); r.value:Show()
            y = y - 16
        else
            r.label:Hide(); r.value:Hide()
        end
    end
    frame:SetHeight(folded and 22 or (-y + 6))
    DrawRep(values.rep or (UBG.bg and M.ReadRep(UBG.bg.key)))
end

-- Your scoreboard line, as { kb = 3, hk = 12, ... } (nil if not found yet).
-- On the Forever client the numbers are "secret" inside a battleground:
-- addons can't read them, only pass them on to the screen. They are kept
-- as they are (secret) for showing; never compare them or do maths on them.
local function Keep(v)
    if UBG.IsSecret(v) or type(v) == "number" then return v end
end

function M.ReadOwnScore()
    local myGuid = UBG.Call(UnitGUID, "player")
    local myName = UBG.Call(UnitName, "player")
    -- Modern client: ask for your own line directly.
    if myGuid and C_PvP and C_PvP.GetScoreInfoByPlayerGuid then
        local ok, info = pcall(C_PvP.GetScoreInfoByPlayerGuid, myGuid)
        if ok and type(info) == "table" and not UBG.IsSecret(info) then
            local out, any = {}, false
            for _, s in ipairs(STATS) do
                out[s.key] = Keep(info[s.field])
                if out[s.key] ~= nil then any = true end
            end
            if any then return out end
        end
    end
    -- Otherwise look through the scoreboard (both APIs, whichever finds you).
    local count = UBG.Call(GetNumBattlefieldScores) or 0
    for i = 1, count do
        if C_PvP and C_PvP.GetScoreInfo then
            local ok, info = pcall(C_PvP.GetScoreInfo, i)
            if ok and type(info) == "table" and not UBG.IsSecret(info) then
                local guid, name = UBG.Clean(info.guid), UBG.Clean(info.name)
                if (guid and guid == myGuid) or (name and myName and (name == myName or name:match("^([^%-]+)") == myName)) then
                    local out = {}
                    for _, s in ipairs(STATS) do out[s.key] = Keep(info[s.field]) end
                    return out
                end
            end
        end
        if GetBattlefieldScore then
            -- old API: name, killingBlows, honorableKills, deaths, honorGained, ...
            -- (all[1] is pcall's ok, so a value at position n is all[n + 1])
            local all = { pcall(GetBattlefieldScore, i) }
            local name = all[1] and UBG.Clean(all[2])
            if name and myName and (name == myName or name:match("^([^%-]+)") == myName) then
                local out = {}
                for _, s in ipairs(STATS) do out[s.key] = Keep(all[s.old + 1]) end
                return out
            end
        end
    end
end

-- /ubg stats: what the scoreboard gives, to see why a number is wrong.
function M.Debug()
    local function Show(x)
        if UBG.IsSecret(x) then return "hidden" end
        return tostring(x)
    end
    local count = UBG.Call(GetNumBattlefieldScores)
    UBG:Print(string.format("Scoreboard: %s lines, in battleground: %s, C_PvP.GetScoreInfo: %s",
        Show(count), UBG.bg and UBG.bg.key or "no", (C_PvP and C_PvP.GetScoreInfo) and "yes" or "no"))
    local myGuid, myName = UBG.Call(UnitGUID, "player"), UBG.Call(UnitName, "player")
    if C_PvP and C_PvP.GetScoreInfoByPlayerGuid and myGuid then
        local ok, info = pcall(C_PvP.GetScoreInfoByPlayerGuid, myGuid)
        if ok and type(info) == "table" then
            local parts = {}
            for _, s in ipairs(STATS) do parts[#parts + 1] = s.field .. "=" .. Show(info[s.field]) end
            UBG:Print("By your GUID: " .. table.concat(parts, " "))
        else
            UBG:Print("By your GUID: " .. (ok and Show(info) or "error"))
        end
    end
    local v = M.ReadOwnScore()
    UBG:Print("Addon reads: " .. (v and "found" or "nothing"))
    local found = false
    for i = 1, (count or 0) do
        local ok, info = pcall(C_PvP and C_PvP.GetScoreInfo or function() end, i)
        if ok and type(info) == "table" then
            local name, guid = UBG.Clean(info.name), UBG.Clean(info.guid)
            local mine = (guid and guid == myGuid) or (name and myName and name:match("^([^%-]+)") == myName)
            if mine or i == 1 then
                local parts = {}
                for _, s in ipairs(STATS) do parts[#parts + 1] = s.field .. "=" .. Show(info[s.field]) end
                UBG:Print(string.format("%s line %d: name=%s guid-match=%s  %s", mine and "YOUR" or "first", i,
                    Show(info.name), tostring(guid ~= nil and guid == myGuid), table.concat(parts, " ")))
                if mine then found = true end
            end
        end
    end
    if not found and not v then
        UBG:Print("Your line was not found. If the scoreboard is filtered to one faction, set it to All.")
    elseif not found then
        UBG:Print("Your line is read by your GUID (the scoreboard list doesn't show it by name). That's fine.")
    end
end

local function Refresh()
    if not (M.enabled and frame) then return end
    if M.testing or M.moving or not UBG.db.locked then return end
    if not UBG.bg then frame:Hide(); DrawRep(nil); return end
    -- Merge: in combat some numbers can come back hidden (secret -> nil);
    -- keep the last known value for those instead of showing "-".
    local v = M.ReadOwnScore()
    if v then
        for k, n in pairs(v) do
            current[k] = n -- a number, or a secret the game hid (shown as it is)
        end
    end
    Layout(current)
    frame:Show()
end

---------------------------------------------------------------------------
-- Summary after the match: a window in the settings' look when you leave
-- the battleground, with your stats and the reputation you gained.
---------------------------------------------------------------------------


-- Rank points (WoW:Forever): a currency (id 3468) that fills the PvP rank
-- bar. If that id gives nothing, it is found by name in the currency list
-- (logged once).
-- The currency reads 0 for addons on Forever: the fixed amounts below are
-- used then.
local RANK_NAMES = { "rank point", "rangpunkt", "points de rang", "puntos de rango", "punti grado",
    "punti di grado", "pontos de patente", "pontos de classifica", "очки ранга", "очки звания",
    "계급 점수", "랭크 점수", "军衔点数", "等级点数", "軍階點數", "punts de rang" }
-- Forever (Michael): a battleground gives 100 for a win and 25 for a loss;
-- on its Call to Arms weekend 150 and 35. Alterac Valley gives no Rank
-- Points (wowforever.be).
local RANK_WIN, RANK_LOSS = 100, 25
local RANK_WIN_CTA, RANK_LOSS_CTA = 150, 35
local RANK_NONE = { AV = true }
local BG_EN = { WSG = "warsong", AB = "arathi", AV = "alterac", DI = "darkspear" }

-- Is this battleground's Call to Arms on today? From the game's calendar:
-- a holiday today whose title names the battleground.
local function CallToArms(key, name)
    local C = C_Calendar
    if not (C and C.GetNumDayEvents and C.GetDayEvent and C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime) then return false end
    local ok, now = pcall(C_DateAndTime.GetCurrentCalendarTime)
    if not ok or type(now) ~= "table" then return false end
    if C.SetAbsMonth then pcall(C.SetAbsMonth, now.month, now.year) end
    local okN, n = pcall(C.GetNumDayEvents, 0, now.monthDay)
    if not okN or type(n) ~= "number" then return false end
    local want1 = BG_EN[key]
    local want2 = type(name) == "string" and name ~= "" and name:lower() or nil
    for i = 1, n do
        local okE, ev = pcall(C.GetDayEvent, 0, now.monthDay, i)
        local title = okE and type(ev) == "table" and type(ev.title) == "string" and ev.title:lower()
        if title and (ev.calendarType == "HOLIDAY" or ev.calendarType == nil) then
            if (want1 and title:find(want1, 1, true)) or (want2 and title:find(want2, 1, true)) then
                UBG:Log("Call to Arms: " .. ev.title)
                return true
            end
        end
    end
    return false
end
local RANK_ID = 3468 -- rank points on Forever (Michael)
local rankID, rankLogged
local function RankPoints()
    local C = C_CurrencyInfo
    if not (C and C.GetCurrencyInfo) then return end
    if not rankID then
        local ok, info = pcall(C.GetCurrencyInfo, RANK_ID)
        if ok and type(info) == "table" and info.name and info.name ~= "" then rankID = RANK_ID; rankLogged = true end
    end
    if not rankID and C.GetCurrencyListSize and C.GetCurrencyListInfo and C.GetCurrencyListLink then
        local ok, n = pcall(C.GetCurrencyListSize)
        for i = 1, (ok and tonumber(n) or 0) do
            local ok2, info = pcall(C.GetCurrencyListInfo, i)
            local name = ok2 and info and not info.isHeader and type(info.name) == "string" and info.name:lower()
            if name then
                for _, want in ipairs(RANK_NAMES) do
                    if name:find(want, 1, true) then
                        local ok3, link = pcall(C.GetCurrencyListLink, i)
                        rankID = ok3 and link and tonumber(link:match("currency:(%d+)"))
                        break
                    end
                end
            end
            if rankID then break end
        end
        if rankID and not rankLogged then
            rankLogged = true
            UBG:Log(string.format("Rank points: currency %d", rankID))
        end
    end
    if not rankID then return end
    local ok, info = pcall(C.GetCurrencyInfo, rankID)
    local q = ok and type(info) == "table" and UBG.Clean(info.quantity)
    if type(q) == "number" then return q end
end
M.RankPoints = RankPoints
local sumWin

local function SetValue(fs, v)
    if UBG.IsSecret(v) then
        -- hidden from addons: the game can still draw it
        if not pcall(fs.SetText, fs, v) then fs:SetText("?") end
    elseif type(v) == "number" then
        fs:SetText(BreakUpLargeNumbers and BreakUpLargeNumbers(v) or tostring(v))
    else
        fs:SetText("-")
    end
end

local function CreateSummary()
    local Art, L = UBG.Art, UBG.L
    local win = Art.ArtFrame(UIParent, "Frame", 12)
    _G.UltimateBattlegroundsSummary = win
    win:SetSize(340, 300)
    win:SetPoint("CENTER", 0, 80)
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if UISpecialFrames then table.insert(UISpecialFrames, "UltimateBattlegroundsSummary") end

    -- title bar, logo and close button, as in the settings window
    local bar = Art.ArtBar(win, "Frame", "TitleBar", 30, Art.TITLE_CAP, 32, 512)
    bar:SetPoint("TOPLEFT", 44, -8)
    bar:SetPoint("TOPRIGHT", -44, -8)
    local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("CENTER", win, "TOP", 0, -23)
    title:SetText(L.SUM_TITLE)
    local close = Art.StepButton(win, "StepClose", 24)
    close:SetPoint("CENTER", win, "TOPRIGHT", -24, -23)
    close:SetFrameLevel(bar:GetFrameLevel() + 5)
    close:SetScript("OnClick", function() win:Hide() end)
    local logo = CreateFrame("Frame", nil, win)
    logo:SetSize(60, 60)
    logo:SetPoint("CENTER", win, "TOPLEFT", 16, -14)
    logo:SetFrameLevel(bar:GetFrameLevel() + 5)
    logo.tex = logo:CreateTexture(nil, "ARTWORK")
    logo.tex:SetAllPoints()
    logo.tex:SetTexture(UBG.LOGO)

    -- the numbers in a panel
    local panel = Art.ArtFrame(win, "Panel", 12)
    panel:SetPoint("TOPLEFT", 12, -48)
    panel:SetPoint("BOTTOMRIGHT", -12, 44)
    win.panel = panel
    win.head = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    win.head:SetPoint("TOP", 0, -12)
    win.sub = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.sub:SetPoint("TOP", win.head, "BOTTOM", 0, -4)
    win.rows = {}
    for i = 1, #STATS + 2 do
        local r = {}
        r.label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.label:SetJustifyH("LEFT")
        r.value = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.value:SetJustifyH("RIGHT")
        r.label:SetPoint("TOPLEFT", 16, -52 - (i - 1) * 20)
        r.value:SetPoint("TOPRIGHT", -16, -52 - (i - 1) * 20)
        r.label:SetPoint("RIGHT", r.value, "LEFT", -8, 0)
        r.label:SetWordWrap(false)
        win.rows[i] = r
    end
    win.repSub = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.repSub:SetJustifyH("RIGHT")

    local ok = Art.ArtButton(win, 110, 24)
    ok:SetText(OKAY or "OK")
    ok:SetPoint("BOTTOM", 0, 12)
    ok:SetScript("OnClick", function() win:Hide() end)
    win:Hide()
    sumWin = win
end

-- data: { name, won, duration, stats = { kb = .. }, rep = ReadRep result, repGained }
function M.ShowSummary(data)
    if not sumWin then CreateSummary() end
    local L, win = UBG.L, sumWin
    win.head:SetText(data.name or "?")
    local result = data.won == true and L.AN_WIN or (data.won == false and L.AN_LOSS or nil)
    local sub = {}
    if result then sub[#sub + 1] = (data.won and "|cff33ff33" or "|cffff4444") .. result .. "|r" end
    if data.duration and data.duration > 0 then sub[#sub + 1] = string.format(L.SUM_DURATION, UBG.FormatTime(data.duration)) end
    win.sub:SetText(table.concat(sub, "  ·  "))
    local i = 0
    for _, st in ipairs(STATS) do
        if M.db.show[st.key] then
            i = i + 1
            local r = win.rows[i]
            r.label:SetText(L[st.label])
            r.label:SetTextColor(0.8, 0.8, 0.8)
            SetValue(r.value, data.stats and data.stats[st.key])
            r.value:SetTextColor(1, 1, 1)
            r.label:Show(); r.value:Show()
        end
    end
    -- rank points: what the currency gained, or the guides' estimate
    local rg = data.rankGained
    if type(rg) == "number" then
        i = i + 1
        local r = win.rows[i]
        r.label:SetText(L.SUM_RANK)
        r.label:SetTextColor(1, 0.82, 0)
        r.value:SetText((rg >= 0 and "+" or "") .. (BreakUpLargeNumbers and BreakUpLargeNumbers(rg) or rg))
        if rg > 0 then r.value:SetTextColor(0.3, 1, 0.3) else r.value:SetTextColor(0.8, 0.8, 0.8) end
        r.label:Show(); r.value:Show()
    end
    local y = -52 - i * 20
    win.repSub:Hide()
    if data.rep and not HiddenExalted(data.rep) then
        i = i + 1
        local r = win.rows[i]
        r.label:SetText(data.rep.name)
        r.label:SetTextColor(1, 0.82, 0)
        local g = data.repGained
        if type(g) == "number" then
            r.value:SetText((g >= 0 and "+" or "") .. (BreakUpLargeNumbers and BreakUpLargeNumbers(g) or g))
            if g > 0 then r.value:SetTextColor(0.3, 1, 0.3) else r.value:SetTextColor(0.8, 0.8, 0.8) end
        else
            r.value:SetText("-"); r.value:SetTextColor(0.8, 0.8, 0.8)
        end
        r.label:Show(); r.value:Show()
        local rep = data.rep
        local now = rep.cur and (rep.cur .. "/" .. rep.max) or rep.standing
        win.repSub:ClearAllPoints()
        win.repSub:SetPoint("TOPRIGHT", r.value, "BOTTOMRIGHT", 0, -2)
        win.repSub:SetText(now)
        win.repSub:Show()
        y = y - 20 - 14
    end
    for k = i + 1, #win.rows do win.rows[k].label:Hide(); win.rows[k].value:Hide() end
    win:SetHeight(48 + (-y) + 12 + 44)
    win:Show()
end

local SUM_EXAMPLE = { name = "Alterac Valley", won = true, duration = 1534,
    stats = { kb = 7, hk = 23, deaths = 2, honor = 418, damage = 48211, healing = 6120 },
    rep = { name = "Frostwolf Clan", reaction = 5, standing = FACTION_STANDING_LABEL5 or "Friendly", cur = 3773, max = 6000 },
    repGained = 350, rankGained = 150 }
-- example faction names when the game doesn't give the real one
local REP_EXAMPLE = {
    WSG = { Alliance = "Silverwing Sentinels", Horde = "Warsong Outriders" },
    AB = { Alliance = "League of Arathor", Horde = "The Defilers" },
    AV = { Alliance = "Stormpike Guard", Horde = "Frostwolf Clan" },
}
-- key / name: the battleground to show it for (default Alterac Valley)
function M.ShowSummaryExample(key, name)
    key = key or "AV"
    local ex = {}
    for k, v in pairs(SUM_EXAMPLE) do ex[k] = v end
    ex.name = name or ex.name
    local rep = M.ReadRep(key)
    if rep then
        ex.rep = rep
    else
        local side = UBG.Clean(UBG.Call(UnitFactionGroup, "player")) or "Horde"
        local names = REP_EXAMPLE[key]
        ex.rep = { name = names and names[side] or "Darkspear Trolls", reaction = 5,
                   standing = FACTION_STANDING_LABEL5 or "Friendly", cur = 3773, max = 6000 }
    end
    M.ShowSummary(ex)
end

local function OnEnterBG(bg)
    match = { key = bg and bg.key, name = bg and bg.name }
    local rep = M.ReadRep(match.key)
    match.repStart = rep and rep.value
    match.repName = rep and rep.name
    -- after a /reload in the same match the reputation at its start is
    -- taken back, so the "+gained" keeps counting from there
    local saved = UBG.db.matchRep
    if bg and bg.restored and type(saved) == "table" and saved.key == match.key and saved.name == match.repName
        and type(saved.start) == "number" then
        match.repStart = saved.start
    end
    UBG.db.matchRep = match.repStart and { key = match.key, name = match.repName, start = match.repStart } or nil
    match.rankStart = RankPoints()
    -- the calendar loads its data on request: ready when the match ends
    if C_Calendar and C_Calendar.OpenCalendar then pcall(C_Calendar.OpenCalendar) end
end

local function OnLeaveBG()
    UBG.db.matchRep = nil
    if not (M.enabled and match.name) then match = {}; return end
    local show = M.db.leaveSummary ~= false
    local data = { name = match.name, won = match.won, duration = match.duration, stats = {} }
    for k, v in pairs(current) do data.stats[k] = v end
    for k, v in pairs(match.final or {}) do data.stats[k] = v end -- the end-of-match numbers win
    local key, start, repName = match.key, match.repStart, match.repName
    local rankStart, won = match.rankStart, match.won
    match = {}
    -- a moment after the loading screen, when the reputation has its new value
    C_Timer.After(1.5, function()
        local rep = M.ReadRep(key)
        if rep and rep.name == repName then
            data.rep = rep
            if rep.value and start then data.repGained = rep.value - start end
        end
        local rankNow = RankPoints()
        -- Forever's Rank Points currency reads 0 for addons (Michael, Dec 17):
        -- 0 before and after counts as unknown, then the estimate is shown
        if rankStart == 0 and rankNow == 0 then rankStart, rankNow = nil, nil end
        if rankStart and rankNow then -- (0 too: e.g. the weekly cap)
            data.rankGained = rankNow - rankStart
        elseif won ~= nil then
            local cta = not RANK_NONE[key] and CallToArms(key, data.name)
            data.rankGained = RANK_NONE[key] and 0 or (cta and (won and RANK_WIN_CTA or RANK_LOSS_CTA))
                or (won and RANK_WIN or RANK_LOSS)
        end
        -- kept (also over logouts) for the panel's "Last match" button
        M.db.lastSummary = data
        if show then M.ShowSummary(data) end
        if UBG.RelayoutPanel then UBG.RelayoutPanel() end
    end)
end

-- The summary of the last match you left, again (nil if there is none)
function M.HasLast() return type(M.db and M.db.lastSummary) == "table" and M.db.lastSummary.name ~= nil end
function M.ShowLast() if M.HasLast() then M.ShowSummary(M.db.lastSummary) end end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", Refresh)

local ticker
local hooked = false

function M:ApplySettings()
    if frame then frame:SetScale(self.db.scale); Layout(current) end
end

function M:Enable()
    -- damage done was off by default at first: turn it on once
    if not self.db.damageOn then self.db.damageOn = true; self.db.show.damage = true end
    if not frame then Create() end
    self:ApplySettings()
    events:RegisterEvent("UPDATE_BATTLEFIELD_SCORE")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("UPDATE_FACTION")
    if not ticker then
        ticker = C_Timer.NewTicker(5, function()
            if M.enabled and UBG.bg and not (UBG.bg.endedAt) then -- keeps the stats fresh
                pcall(RequestBattlefieldScoreData)
            end
        end)
    end
    if not hooked then
        hooked = true
        UBG:On("BG_ENTER", function(bg) current = {}; OnEnterBG(bg); pcall(RequestBattlefieldScoreData); Refresh() end)
        UBG:On("BG_LEAVE", function()
            pcall(OnLeaveBG)
            current = {}; if frame and not M.testing then frame:Hide(); DrawRep(nil) end
        end)
        UBG:On("BG_END", function(won)
            match.won = won
            match.duration = UBG.MatchTime()
            pcall(RequestBattlefieldScoreData)
            C_Timer.After(2, function() local v = M.ReadOwnScore(); if v then match.final = v end end)
        end)
    end
    Refresh()
end

function M:Disable()
    events:UnregisterAllEvents()
    if frame then frame:Hide(); DrawRep(nil) end
end

local EXAMPLE = { kb = 7, hk = 23, deaths = 2, honor = 418, damage = 48211, healing = 6120,
                  rep = { name = "Frostwolf Clan", reaction = 5, standing = FACTION_STANDING_LABEL5 or "Friendly", cur = 3423, max = 6000, gained = 350 } }

-- The example values; in the test of one battleground, its own reputation.
local function Example()
    if not UBG.testBG then return EXAMPLE end
    local ex = {}
    for k, v in pairs(EXAMPLE) do ex[k] = v end
    local r = M.ReadRep(UBG.testBG)
    if r then r.gained = 350 end -- an example of what a match brings
    ex.rep = r or EXAMPLE.rep
    return ex
end

function M:SetLocked(locked)
    UBG:ApplyLock(frame, locked and not self.moving)
    if not locked then Layout(EXAMPLE); frame:Show()
    elseif not self.testing then Refresh(); if not UBG.bg then frame:Hide() end end
end

function M.Redraw()
    if not frame then return end
    if M.testing or M.moving or not UBG.db.locked then Layout(Example()) else Layout(current) end
end

function M:SetMoving(on)
    self.moving = on
    self:SetLocked(UBG.db.locked and not on)
end

function M:SetTest(on)
    self.testing = on
    if on then Layout(Example()); frame:Show() else self:SetLocked(UBG.db.locked) end
end

UBG:RegisterModule("MatchStats", M)
