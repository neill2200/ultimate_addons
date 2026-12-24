-- Ultimate Battlegrounds - Core
-- Module loader, saved settings (per character), slash commands, the
-- battleground tracker and helpers the features use.
--
-- Built in the same way as Ultimate Combat: every feature is a module
-- (Features\*.lua) with defaults, Enable, Disable, SetLocked, SetMoving and
-- SetTest; Settings.lua is the settings window (cards on the left, tabs on
-- the right). It does not need Ultimate Combat to be installed.

local ADDON_NAME, UBG = ...
_G.UltimateBattlegrounds = UBG

UBG.version = "0.2.2-beta"
UBG.color = "e6cc80"
UBG.rgb = { 0.90, 0.80, 0.50 }
UBG.MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
-- The addon's emblem ("UB"), and the faction icons used everywhere else.
UBG.LOGO = UBG.MEDIA .. "Logo"
UBG.EMBLEM = UBG.MEDIA .. "Icon"

-- A font that also has Cyrillic, Korean and Chinese letters (names from
-- other realms showed as squares with SetFont: one font file has only the
-- Latin letters). Built like the game's own fonts: one file per alphabet.
local fontCache = {}
function UBG.SetMultiFont(fs, size, flags)
    size = math.floor(size + 0.5)
    flags = flags or ""
    local key = size .. flags
    local fam = fontCache[key]
    if fam == nil and CreateFontFamily then
        local base = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        local function m(alphabet, file) return { alphabet = alphabet, file = file, height = size, flags = flags } end
        local ok, f = pcall(CreateFontFamily, "UltimateBattlegroundsFont" .. size .. flags:gsub("%W", ""), {
            m("roman", base),
            m("korean", "Fonts\\2002.TTF"),
            m("simplifiedchinese", "Fonts\\ARKai_T.ttf"),
            m("traditionalchinese", "Fonts\\blei00d.TTF"),
            m("russian", "Fonts\\FRIZQT___CYR.TTF"),
        })
        fam = ok and f or false
        fontCache[key] = fam
    end
    if fam then fs:SetFontObject(fam) else fs:SetFont(STANDARD_TEXT_FONT, size, flags) end
end
UBG.FACTION_ICONS = {
    Alliance = "Interface\\Icons\\INV_BannerPVP_02",
    Horde = "Interface\\Icons\\INV_BannerPVP_01",
}
function UBG.FactionIcon(faction)
    return UBG.FACTION_ICONS[faction or UBG.PlayerFaction()] or UBG.FACTION_ICONS.Alliance
end
-- The icon of your own faction (set at login for the character you play).
UBG.ICON = UBG.FACTION_ICONS.Alliance
UBG.modules = {}
UBG.moduleOrder = {}

---------------------------------------------------------------------------
-- Compatibility
-- The Forever client can hand addons "secret" values in combat. They can't
-- be compared or used in maths, so anything from the game that might be
-- secret goes through UBG.Clean(), which turns it into nil.
---------------------------------------------------------------------------

function UBG.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) or false
end

-- Texts on one line that must fit in `avail` pixels (long words in other
-- languages): all get a smaller font, a step at a time (at most 3 steps);
-- what still doesn't fit is cut short by the game with "...".
function UBG.FitFonts(list, avail)
    if not avail or avail <= 0 then return end
    for _, fs in ipairs(list) do
        if not fs.ubgFont then fs.ubgFont, fs.ubgSize, fs.ubgFlags = fs:GetFont() end
        if not (fs.ubgFont and fs.ubgSize) then return end
    end
    for step = 0, 3 do
        local need = 0
        for _, fs in ipairs(list) do
            fs:SetFont(fs.ubgFont, fs.ubgSize - step, fs.ubgFlags)
            if fs:IsShown() then need = need + (fs:GetStringWidth() or 0) end
        end
        if need <= avail then return end
    end
end

function UBG.Clean(v)
    if UBG.IsSecret(v) then return nil end
    return v
end

-- pcall that also cleans the first few results.
function UBG.Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if not ok then return nil end
    local C = UBG.Clean
    return C(a), C(b), C(c), C(d), C(e), C(f), C(g), C(h)
end

function UBG.InCombat()
    return (InCombatLockdown() or UBG.Clean(UnitAffectingCombat("player"))) and true or false
end

function UBG:Print(msg)
    if self.logging and self.Log then return self:Log(msg) end -- inside UBG:RunLogged
    DEFAULT_CHAT_FRAME:AddMessage("|cff" .. self.color .. "Ultimate BGs|r: " .. tostring(msg))
end

function UBG.FormatTime(sec)
    sec = math.max(0, math.floor(sec or 0))
    if sec >= 3600 then
        return string.format("%d:%02d:%02d", sec / 3600, (sec % 3600) / 60, sec % 60)
    end
    return string.format("%d:%02d", sec / 60, sec % 60)
end

function UBG.PlayerFaction()
    local f = UBG.Call(UnitFactionGroup, "player")
    return f or "Alliance"
end

---------------------------------------------------------------------------
-- Saved settings
-- UltimateBattlegroundsDB.chars["Name-Realm"] = { locked, modules = { ... } }
---------------------------------------------------------------------------

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end
UBG.CopyDefaults = CopyDefaults

function UBG.CharacterKey()
    local name = UnitName("player") or "?"
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or GetRealmName() or "?"
    return name .. "-" .. realm
end

---------------------------------------------------------------------------
-- Modules
--   defaults            settings (copied into the saved db; enabled = true/false)
--   Enable / Disable    turned on at login if enabled, and by the settings
--   SetLocked(b)        frames locked / unlocked
--   SetMoving(b)        its own "Move it" button
--   SetTest(b)          the battleground panel test in the settings
---------------------------------------------------------------------------

function UBG:RegisterModule(name, module)
    module.name = name
    if not self.modules[name] then table.insert(self.moduleOrder, name) end
    self.modules[name] = module
end

function UBG:EnableModule(name)
    local m = self.modules[name]
    if not m or m.enabled then return end
    m.db.enabled = true
    m.enabled = true
    if m.Enable then m:Enable() end
    if m.SetLocked then m:SetLocked(self.db.locked) end
end

function UBG:DisableModule(name)
    local m = self.modules[name]
    if not m or not m.enabled or m.alwaysOn then return end
    m.db.enabled = false
    m.enabled = false
    if m.SetTest then pcall(m.SetTest, m, false) end
    if m.Disable then m:Disable() end
end

function UBG:SetLocked(locked, silent)
    self.db.locked = locked
    for _, name in ipairs(self.moduleOrder) do
        local m = self.modules[name]
        if m.enabled and m.SetLocked then m:SetLocked(locked) end
    end
    if not silent then self:Print(locked and self.L.LOCKED or self.L.UNLOCKED) end
    if self.RefreshSettings then self:RefreshSettings() end
end

-- Draggable while unlocked (or while canMove() says so); the position is
-- kept in db.point = { point, relativePoint, x, y }.
function UBG:MakeMovable(frame, db, canMove)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(false)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(f)
        if f.ubgDocked then return end -- inside the map window
        if not UBG.db.locked or (canMove and canMove()) then f:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        local cx, cy = f:GetCenter()
        local ux, uy = UIParent:GetCenter()
        local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if cx and ux then
            local x, y = (cx * s - ux) / s, (cy * s - uy) / s
            db.point = { "CENTER", "CENTER", x, y }
            f:ClearAllPoints()
            f:SetPoint("CENTER", UIParent, "CENTER", x, y)
        end
    end)
    local p = db.point
    frame:ClearAllPoints()
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

function UBG:AddMoverBackground(frame)
    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    bg:SetColorTexture(self.rgb[1], self.rgb[2], self.rgb[3], 0.25)
    bg:Hide()
    frame.moverBg = bg
end

function UBG:ApplyLock(frame, locked)
    if not frame then return end
    frame:EnableMouse(not locked)
    if frame.moverBg then frame.moverBg:SetShown(not locked) end
end

-- A dark backdrop strip, used by the small frames (timer, stats, carriers).
function UBG:AddBackdrop(frame, alpha)
    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, alpha or 0.45)
    frame.backdrop = bg
    return bg
end

-- Click a part's header (frame.title) to fold it up to just the header.
-- The state is kept per character under db.collapsed[key]; redraw() is
-- called after each click so the part lays itself out again.
function UBG:MakeCollapsible(frame, key, redraw)
    local title = frame.title
    local arrow = frame:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(12, 12)
    arrow:SetPoint("TOPLEFT", 6, -6)
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", 21, -5)
    local b = CreateFrame("Button", nil, frame)
    b:SetPoint("TOPLEFT", 0, 0)
    b:SetPoint("TOPRIGHT", 0, 0)
    b:SetHeight(20)
    b:RegisterForClicks("LeftButtonUp")
    local function Paint()
        arrow:SetTexture(frame.ubgCollapsed() and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    end
    frame.ubgCollapsed = function()
        return UBG.db and UBG.db.collapsed and UBG.db.collapsed[key] and true or false
    end
    -- Folding slides: the part's height eases from where it was to where
    -- the redraw wants it, and the rows are cut off at the part's edge.
    if frame.SetClipsChildren then frame:SetClipsChildren(true) end
    local rawSetHeight = frame.SetHeight
    frame.SetHeight = function(self, h)
        self.ubgTargetH = h
        if not self.ubgAnimating then rawSetHeight(self, h) end
    end
    local DURATION = 0.2
    local anim = CreateFrame("Frame", nil, frame)
    frame.ubgAnim = anim
    local function Step(_, e)
        anim.t = anim.t + e
        local p = math.min(1, anim.t / DURATION)
        local eased = 1 - (1 - p) * (1 - p) -- ease out
        local to = frame.ubgTargetH or anim.from
        rawSetHeight(frame, anim.from + (to - anim.from) * eased)
        if p >= 1 then
            frame.ubgAnimating = nil
            anim:SetScript("OnUpdate", nil)
            if redraw then redraw() end -- folded: now the rows can go
        end
        if UBG.RelayoutPanel then UBG.RelayoutPanel() end
    end
    b:SetScript("OnClick", function()
        if not UBG.db then return end
        UBG.db.collapsed = UBG.db.collapsed or {}
        UBG.db.collapsed[key] = not UBG.db.collapsed[key] or nil
        Paint()
        anim.from, anim.t = frame:GetHeight() or 22, 0
        frame.ubgAnimating = true
        if redraw then redraw() end -- sets the new target height
        anim:SetScript("OnUpdate", Step)
    end)
    b:SetScript("OnEnter", function() title:SetTextColor(1, 1, 1) end)
    b:SetScript("OnLeave", function() title:SetTextColor(1, 0.82, 0) end)
    -- Shift + drag still moves the whole panel
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function()
        local p = frame:GetParent() and frame:GetParent():GetParent()
        if p and p:GetScript("OnDragStart") then p:GetScript("OnDragStart")(p) end
    end)
    b:SetScript("OnDragStop", function()
        local p = frame:GetParent() and frame:GetParent():GetParent()
        if p and p:GetScript("OnDragStop") then p:GetScript("OnDragStop")(p) end
    end)
    frame.collapseButton = b
    frame.ubgPaintArrow = Paint
    Paint()
end

---------------------------------------------------------------------------
-- Battleground tracker
--   UBG.bg          nil outside, else { key = "WSG"|"AB"|"AV"|"OTHER", name, mapID, enteredAt }
--   UBG:On(msg, fn) internal messages:
--     "BG_ENTER" (bg)        you zoned into a battleground
--     "BG_LEAVE"             you left it
--     "BG_GATES" (seconds)   countdown to the gates opening started
--     "BG_START"             the gates opened
--     "BG_END" (won)         the match is over: true, false, or nil (unknown)
---------------------------------------------------------------------------

-- Instance ids: the old ones and the ids the modern client uses for the same maps.
UBG.BG_IDS = {
    [489] = "WSG", [2106] = "WSG",
    [529] = "AB", [2107] = "AB", [2177] = "AB", [1681] = "AB",
    [30] = "AV", [2197] = "AV",
}
-- Fallback by zone name (English client).
UBG.BG_NAMES = {
    ["Warsong Gulch"] = "WSG", ["Silverwing Hold"] = "WSG", ["Warsong Lumber Mill"] = "WSG",
    ["Arathi Basin"] = "AB",
    ["Alterac Valley"] = "AV",
    ["Darkspear Islands"] = "DI", ["Battle for the Darkspear Islands"] = "DI",
}

local listeners = {}
function UBG:On(msg, fn)
    listeners[msg] = listeners[msg] or {}
    table.insert(listeners[msg], fn)
end

function UBG:Fire(msg, ...)
    for _, fn in ipairs(listeners[msg] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok then
            local h = geterrorhandler()
            if h then h(err) end
        end
    end
end

local function DetectBG()
    local inInstance, instanceType = UBG.Call(IsInInstance)
    if not inInstance or instanceType ~= "pvp" then return nil end
    local name, _, _, _, _, _, _, mapID = UBG.Call(GetInstanceInfo)
    local key = (mapID and UBG.BG_IDS[mapID]) or (name and UBG.BG_NAMES[name])
    -- Darkspear Islands is new on Forever; its instance id isn't known yet
    if not key and name and name:find("Darkspear") then key = "DI" end
    key = key or "OTHER"
    return { key = key, name = name or "?", mapID = mapID }
end

function UBG.InBG(key)
    if not UBG.bg then return false end
    return key == nil or UBG.bg.key == key
end

-- Who won: true / false for you, nil when the game doesn't say (yet).
function UBG.Winner()
    local w = UBG.Call(GetBattlefieldWinner)
    if w == nil then return nil end
    -- 0 = Horde, 1 = Alliance (255 or nil = draw / not over)
    if w ~= 0 and w ~= 1 then return nil end
    local mine = UBG.PlayerFaction() == "Alliance" and 1 or 0
    return w == mine
end

-- Is the match over? A real winner, and the game's match state (where the
-- client has it) agrees.
function UBG.MatchOver()
    if C_PvP and C_PvP.GetActiveMatchState and Enum and Enum.PvPMatchState then
        local state = UBG.Call(C_PvP.GetActiveMatchState)
        if state ~= nil and Enum.PvPMatchState.Complete ~= nil and state ~= Enum.PvPMatchState.Complete then
            return false
        end
    end
    local w = UBG.Call(GetBattlefieldWinner)
    return w == 0 or w == 1
end

-- Are the gates still closed? The game's match state where the client has
-- it (StartUp = preparation), else the Preparation buff.
local PREPARATION = 44521
function UBG.GatesClosed()
    if C_PvP and C_PvP.GetActiveMatchState and Enum and Enum.PvPMatchState then
        local st = UBG.Call(C_PvP.GetActiveMatchState)
        local S = Enum.PvPMatchState
        if st ~= nil and S.StartUp ~= nil then
            return st == S.StartUp or (S.Waiting ~= nil and st == S.Waiting), true
        end
    end
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local a = UBG.Call(C_UnitAuras.GetPlayerAuraBySpellID, PREPARATION)
        if a then return true, true end
    end
    return false, false
end

-- Seconds until the gates open, from the game's own countdown bar
-- (when START_TIMER was missed, e.g. after /reload, or came hidden).
local function CountdownLeft()
    local tt = TimerTracker
    if not (tt and type(tt.timerList) == "table") then return nil end
    for _, t in pairs(tt.timerList) do
        if type(t) == "table" and t.IsShown and t:IsShown() then
            local e = UBG.Clean(t.endTime)
            if type(e) == "number" and e > GetTime() then return e - GetTime() end
            local v = UBG.Clean(t.time)
            if type(v) == "number" and v > 0 then return v end
        end
    end
end

local function StartMatch()
    local bg = UBG.bg
    if not bg or bg.startedAt then return end
    bg.startedAt = GetTime()
    bg.startSeen = bg.gatesAt ~= nil or bg.wasClosed -- we saw the gates open
    -- kept for a /reload: GetTime() runs on through it, so the match time
    -- goes on where it was (the game's run time isn't readable on Forever)
    if UBG.db then
        UBG.db.matchClock = { key = bg.key, startedAt = bg.startedAt, startSeen = bg.startSeen and true or false }
    end
    UBG:Fire("BG_START")
end

-- Watches the gates while you wait: picks up the countdown, starts the
-- match when it runs out or the game says the match is on.
local gateWatch = CreateFrame("Frame")
UBG.gateWatch = gateWatch
local gw = 0
gateWatch:SetScript("OnUpdate", function(_, e)
    gw = gw + e
    if gw < 0.25 then return end
    gw = 0
    local bg = UBG.bg
    if not bg or bg.startedAt then return end
    local closed, known = UBG.GatesClosed()
    if closed then bg.wasClosed = true end
    if not bg.gatesAt then
        local left = CountdownLeft()
        if left and left > 0 then
            bg.gatesAt = GetTime() + left
            UBG:Fire("BG_GATES", left)
        end
    end
    if bg.gatesAt and GetTime() >= bg.gatesAt then StartMatch(); return end
    if known and not closed then StartMatch(); return end
    -- nothing tells us anything: treat it as running (as before)
    if not known and not bg.gatesAt and GetTime() - (bg.enteredAt or 0) > 3 then StartMatch() end
end)

local tracker = CreateFrame("Frame")
local ended = false
tracker:RegisterEvent("PLAYER_ENTERING_WORLD")
tracker:RegisterEvent("ZONE_CHANGED_NEW_AREA")
tracker:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
tracker:RegisterEvent("START_TIMER")
pcall(tracker.RegisterEvent, tracker, "PVP_MATCH_COMPLETE")
tracker:SetScript("OnEvent", function(_, event, a1, a2, a3)
    if not UBG.db then return end
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        local now = DetectBG()
        if now and not UBG.bg then
            now.enteredAt = GetTime()
            -- after a /reload in the same match: take the saved start back
            local mc = UBG.db.matchClock
            if event == "PLAYER_ENTERING_WORLD" and a2 and type(mc) == "table" and mc.key == now.key
                and type(mc.startedAt) == "number" and mc.startedAt <= GetTime()
                and GetTime() - mc.startedAt < 3 * 3600 then
                now.startedAt = mc.startedAt
                now.startSeen = mc.startSeen
                now.restored = true -- the same match after a /reload
            else
                UBG.db.matchClock = nil
            end
            now.reload = (event == "PLAYER_ENTERING_WORLD" and a2) and true or nil -- a /reload, not a new entry
            UBG.bg = now
            ended = false
            UBG:Fire("BG_ENTER", now)
        elseif not now and UBG.bg then
            UBG.bg = nil
            UBG.db.matchClock = nil
            UBG:Fire("BG_LEAVE")
        end
    elseif event == "START_TIMER" then
        -- (timerType, timeRemaining, totalTime): the countdown before the gates.
        local left = UBG.Clean(a2)
        if UBG.bg and type(left) == "number" and left > 0 then
            UBG.bg.gatesAt = GetTime() + left
            UBG:Fire("BG_GATES", left)
        end
        -- (the gate watch above starts the match when it runs out)
    elseif event == "PVP_MATCH_COMPLETE" or event == "UPDATE_BATTLEFIELD_STATUS" then
        -- UPDATE_BATTLEFIELD_STATUS also comes mid-match (opening the
        -- scoreboard sends one). GetBattlefieldWinner() then answers 255
        -- ("no winner yet"), so only a real winner (0 or 1) ends the match.
        if UBG.bg and not ended then
            local over = event == "PVP_MATCH_COMPLETE" or UBG.MatchOver()
            if over then
                ended = true
                UBG.bg.endedAt = GetTime()
                UBG:Fire("BG_END", UBG.Winner())
            end
        end
    end
end)

-- Run time of the match in seconds (from the game if it knows, else our own clock).
-- (The game's run time counts the waiting behind the gates too, so our own
-- clock wins when we saw the gates open.)
function UBG.MatchTime()
    local bg = UBG.bg
    if not (bg and bg.startedAt) then return 0 end
    if bg.startSeen then return (bg.endedAt or GetTime()) - bg.startedAt end
    local ms = UBG.Call(GetBattlefieldInstanceRunTime)
    if type(ms) == "number" and ms > 0 then return ms / 1000 end
    return (bg.endedAt or GetTime()) - bg.startedAt
end

---------------------------------------------------------------------------
-- Login
---------------------------------------------------------------------------

local function StartModules()
    for _, name in ipairs(UBG.moduleOrder) do
        local m = UBG.modules[name]
        UBG.db.modules[name] = UBG.db.modules[name] or {}
        m.db = UBG.db.modules[name]
        CopyDefaults(m.defaults or { enabled = true }, m.db)
        if m.db.enabled == nil then m.db.enabled = true end
        if m.alwaysOn then m.db.enabled = true end -- can't be turned off
    end
    for _, name in ipairs(UBG.moduleOrder) do
        local m = UBG.modules[name]
        if m.db.enabled then
            m.enabled = true
            local ok, err = pcall(m.Enable or function() end, m)
            if not ok then
                m.enabled = false
                local h = geterrorhandler()
                if h then h(err) end
            elseif m.SetLocked then
                m:SetLocked(UBG.db.locked)
            end
        end
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" and addon == ADDON_NAME then
        UltimateBattlegroundsDB = UltimateBattlegroundsDB or {}
        UltimateBattlegroundsDB.chars = UltimateBattlegroundsDB.chars or {}
        UBG.ApplyLanguage() -- the game's language until the character's choice is known
    elseif event == "PLAYER_LOGIN" then
        local root = UltimateBattlegroundsDB
        local key = UBG.CharacterKey()
        root.chars[key] = root.chars[key] or {}
        UBG.db = root.chars[key]
        CopyDefaults({ locked = true, modules = {} }, UBG.db)
        -- the language picked in the settings (Catalan), else the game's
        local lang = UBG.db.language
        UBG.ApplyLanguage(lang and lang ~= "auto" and lang or nil)
        UBG.ICON = UBG.FactionIcon()
        StartModules()
        self:UnregisterEvent("PLAYER_LOGIN")
    end
end)

function UBG:ResetCharacter()
    for _, name in ipairs(self.moduleOrder) do
        local m = self.modules[name]
        if m.enabled then self:DisableModule(name) end
    end
    local db = self.db
    for k in pairs(db) do db[k] = nil end
    CopyDefaults({ locked = true, modules = {} }, db)
    StartModules()
    self:Print(self.L.RESET_DONE)
    if self.RefreshSettings then self:RefreshSettings() end
end

---------------------------------------------------------------------------
-- Slash commands: /ubg, /ultimatebg
---------------------------------------------------------------------------

SLASH_ULTIMATEBATTLEGROUNDS1 = "/ubg"
SLASH_ULTIMATEBATTLEGROUNDS2 = "/ultimatebg"
SlashCmdList.ULTIMATEBATTLEGROUNDS = function(input)
    local L = UBG.L
    if not UBG.db then return end
    local cmd, arg = (input or ""):lower():match("^(%S*)%s*(.-)$")
    if cmd == "" or cmd == "config" or cmd == "settings" then
        UBG:ToggleSettings()
    elseif cmd == "lock" then
        UBG:SetLocked(true)
    elseif cmd == "unlock" then
        UBG:SetLocked(false)
    elseif cmd == "list" then
        for _, name in ipairs(UBG.moduleOrder) do
            local m = UBG.modules[name]
            UBG:Print(name .. ": " .. (m.enabled and "|cff00ff00" .. L.ON .. "|r" or "|cffff0000" .. L.OFF .. "|r"))
        end
    elseif cmd == "toggle" and arg ~= "" then
        for _, name in ipairs(UBG.moduleOrder) do
            if name:lower() == arg then
                if UBG.modules[name].enabled then UBG:DisableModule(name) else UBG:EnableModule(name) end
                UBG:Print(string.format(UBG.modules[name].enabled and L.MODULE_ENABLED or L.MODULE_DISABLED, name))
                if UBG.RefreshSettings then UBG:RefreshSettings() end
                return
            end
        end
        UBG:Print(string.format(L.UNKNOWN_MODULE, arg))
    elseif cmd == "minimap" then
        if UBG.modules.Minimap.enabled then UBG:DisableModule("Minimap") else UBG:EnableModule("Minimap") end
        UBG:Print(UBG.modules.Minimap.enabled and L.MINIMAP_SHOWN or L.MINIMAP_HIDDEN)
        if UBG.RefreshSettings then UBG:RefreshSettings() end
    elseif cmd == "reset" then
        UBG:ResetCharacter()
    elseif cmd == "map" then
        local mw = UBG.modules.MapWindow
        if mw then mw:Toggle() end
    elseif cmd == "log" then
        UBG:ToggleLog()
    elseif cmd == "rankcheck" then
        -- debug: what the game tells about your target's PvP rank (written to /ubg log)
        local function S(v) v = UBG.Clean(v); return tostring(v) end
        local okE = UnitExists and UnitExists("target")
        if not okE then UBG:Log("Rank check: no target"); return end
        local _, n1, n2 = pcall(UnitName, "target")
        local raw = UnitPVPRank and select(2, pcall(UnitPVPRank, "target"))
        local pvp = UnitPVPName and select(2, pcall(UnitPVPName, "target"))
        local info = GetPVPRankInfo and raw and { pcall(GetPVPRankInfo, raw, "target") } or {}
        UBG:Log(string.format("Rank check: name=%s/%s UnitPVPRank=%s UnitPVPName=%s GetPVPRankInfo=%s,%s",
            S(n1), S(n2), UnitPVPRank and S(raw) or "(none)", UnitPVPName and S(pvp) or "(none)", S(info[2]), S(info[3])))
    elseif cmd == "rankapi" then
        -- debug: which game functions might give the PvP rank (written to /ubg log)
        local found = {}
        for k, v in pairs(_G) do
            if type(k) == "string" and (k:find("Rank") or k:find("PVP") or k:find("PvP")) then
                if type(v) == "function" then found[#found + 1] = k
                elseif type(v) == "table" and k:find("^C_") then
                    for k2, v2 in pairs(v) do
                        if type(v2) == "function" then found[#found + 1] = k .. "." .. tostring(k2) end
                    end
                end
            end
        end
        for _, t in ipairs({ "C_PvP", "C_Ranking", "C_PlayerInfo", "C_CurrencyInfo" }) do
            local tbl = _G[t]
            if type(tbl) == "table" then
                for k2, v2 in pairs(tbl) do
                    if type(v2) == "function" and type(k2) == "string" and k2:find("Rank") then found[#found + 1] = t .. "." .. k2 end
                end
            end
        end
        table.sort(found)
        -- what the likely ones answer (tables written out one level deep)
        local function Dump(v)
            if type(v) ~= "table" then return tostring(UBG.Clean(v)) end
            local t = {}
            for k2, v2 in pairs(v) do t[#t + 1] = tostring(k2) .. "=" .. tostring(UBG.Clean(v2)) end
            table.sort(t)
            return "{" .. table.concat(t, " ") .. "}"
        end
        local function Try(label, fn, ...)
            if type(fn) ~= "function" then UBG:Log("Rank probe " .. label .. ": (none)"); return end
            local r = { pcall(fn, ...) }
            local out = {}
            for i = 2, math.min(#r, 9) do out[#out + 1] = Dump(r[i]) end
            UBG:Log("Rank probe " .. label .. ": " .. (r[1] and table.concat(out, " | ") or ("error " .. tostring(r[2]))))
        end
        local P = C_PvP or {}
        Try("UnitPVPName", UnitPVPName, "player")
        Try("GetPvpTierID", P.GetPvpTierID)
        local okT, tier = pcall(P.GetPvpTierID or function() end)
        if okT and tier then Try("GetPvpTierInfo", P.GetPvpTierInfo, tier) end
        Try("PVPGetConquestLevelInfo", PVPGetConquestLevelInfo)
        Try("GetPVPSessionStats", GetPVPSessionStats)
        Try("GetPVPYesterdayStats", GetPVPYesterdayStats)
        Try("GetSeasonBestInfo", P.GetSeasonBestInfo)
        Try("GetUIDisplaySeason", P.GetUIDisplaySeason)
        Try("GetHonorRewardInfo", P.GetHonorRewardInfo, 1)
        Try("GetWeeklyChestInfo", P.GetWeeklyChestInfo)
        -- currencies with a number in them (the rank may be one of them)
        local C = C_CurrencyInfo
        if C and C.GetCurrencyInfo then
            local hits = {}
            for id = 3300, 3700 do
                local ok, info = pcall(C.GetCurrencyInfo, id)
                if ok and type(info) == "table" and info.name and info.name ~= "" then
                    local q, mx, te = UBG.Clean(info.quantity), UBG.Clean(info.maxQuantity), UBG.Clean(info.totalEarned)
                    local nm = tostring(UBG.Clean(info.name))
                    if (type(q) == "number" and q > 0) or nm:find("Rank") or nm:find("Rang") then
                        hits[#hits + 1] = string.format("%d %s q%s max%s total%s", id, nm, tostring(q), tostring(mx), tostring(te))
                    end
                end
            end
            UBG:Log("Rank currencies: " .. table.concat(hits, "; "))
        end
        UBG:Log("Rank API: " .. table.concat(found, ", "))
        UBG:Print("Written to /ubg log (" .. #found .. ")")
    elseif cmd == "bginfo" then
        -- what the game says about this instance (to add the id of a new battleground)
        UBG:RunLogged(function()
            local name, itype, _, _, maxPlayers, _, _, mapID = UBG.Call(GetInstanceInfo)
            UBG:Print(string.format("Instance: %s, type %s, id %s, players %s, detected as %s",
                tostring(name), tostring(itype), tostring(mapID), tostring(maxPlayers), UBG.bg and UBG.bg.key or "none"))
        end)
    elseif cmd == "sounds" then
        -- for 20 seconds: every sound the interface plays, who played it,
        -- and every time the battleground map opens or closes, in /ubg log
        UBG.soundDebugUntil = GetTime() + 20
        if not UBG.soundHooked and hooksecurefunc then
            UBG.soundHooked = true
            local function Note(kind, id)
                if GetTime() > (UBG.soundDebugUntil or 0) then return end
                pcall(function()
                    local where = debugstack and debugstack(3, 10, 0) or "?"
                    where = where:gsub("Interface[/\\]AddOns[/\\]", ""):gsub("\n", " | ")
                    UBG:Log(string.format("%s %s from %s", kind, tostring(id), where))
                end)
            end
            hooksecurefunc("PlaySound", function(id) Note("Sound", id) end)
            if PlaySoundFile then hooksecurefunc("PlaySoundFile", function(id) Note("Sound file", id) end) end
        end
        UBG:Log("Recording sounds for 20 seconds: walk around now.")
        UBG:Print("Recording sounds for 20 seconds (see /ubg log).")
    elseif cmd == "mouse" then
        -- which frames are under the cursor (to find what catches a click)
        UBG:RunLogged(function()
            local foci = GetMouseFoci and { GetMouseFoci() } or { GetMouseFocus and GetMouseFocus() }
            if type(foci[1]) == "table" and not foci[1].GetName then foci = foci[1] end
            UBG:Print("Under the mouse:")
            for _, f in ipairs(foci) do
                local name = f.GetDebugName and f:GetDebugName() or (f.GetName and f:GetName()) or "?"
                UBG:Print(string.format("  %s  (strata %s, level %s)", tostring(name),
                    tostring(f.GetFrameStrata and f:GetFrameStrata()), tostring(f.GetFrameLevel and f:GetFrameLevel())))
            end
        end)
    elseif cmd == "stats" then
        local ms = UBG.modules.MatchStats
        if ms and ms.Debug then UBG:RunLogged(ms.Debug) end
    elseif cmd == "bglog" then
        local o = UBG.modules.Objectives
        if o and o.db then
            o.db.log = not o.db.log
            UBG:Log(o.db.log and L.LOG_RECORD_ON or L.LOG_RECORD_OFF)
            UBG:ShowLog()
        end
    elseif cmd == "version" then
        UBG:Print("Ultimate BGs " .. UBG.version)
    else
        UBG:Print(L.HELP_HEADER)
        for _, k in ipairs({ "HELP_CONFIG", "HELP_LOCK", "HELP_LIST", "HELP_TOGGLE", "HELP_MINIMAP", "HELP_MAP", "HELP_RESET", "HELP_LOG", "HELP_BGINFO", "HELP_STATS", "HELP_BGLOG", "HELP_VERSION" }) do
            DEFAULT_CHAT_FRAME:AddMessage("  " .. L[k])
        end
    end
end
