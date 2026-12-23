local _, ns = ...
if ns.skip then return end
-- Ultimate Warrior - Gore Drinker tracker
-- Gore Drinker (Fury talent, passive): your Enrage, Berserker Rage, Bloodrage,
-- Death Wish, Reckless Swings and Bloodthirst make your next 3 melee attacks
-- heal you for a bit of your health. The buff lasts 8 seconds.
--
-- This shows an icon with the seconds left inside it, and one marker under it
-- for each use that is left (3, 2, 1). In combat the game hides your buffs from addons, so the addon follows
-- it itself, and uses the real buff whenever the game lets it be read:
--   * the buff starts when you use one of the abilities above (or Enrage
--     starts, when the game shows that)
--   * every heal of the size Gore Drinker gives (0.5% or 1% of your maximum
--     health), or a "Gore Drinker heals you" message of the game, is one use
--   * the buff's "fades" message, or its real data, correct the count

local UC = UltimateCombat

local TALENT_ID = 1323967
local DURATION, USES = 8, 3

-- Abilities that start it (matched by spell ID and by the game's own name for
-- them, so every rank and every client language works).
local TRIGGER_IDS = { 18499, 2687, 12328, 12292, 1329555, 23881, 23892, 23893, 23894 }
local ENRAGE_IDS = { 12880, 14201, 14202, 14203, 14204 }

local M = {
    defaults = {
        enabled = true,
        iconSize = 48,
        showTime = true,     -- seconds left of the buff, inside the icon
        showPips = true,     -- one marker per use under the icon
        alwaysShow = false,  -- stay on screen, greyed out, while it isn't active
        point = { "CENTER", "CENTER", 0, -120 },
    },
}

local frame, icon, timeText, pips
local charges, expiresAt, startedAt = 0, 0, 0
local auraSeen = false       -- the real buff was read at least once
local seenInGame = false     -- a trigger or heal message was seen: the talent is known
local preview, testUntil = false, nil
local debugOn = false
local HIT_WINDOW = 0.5 -- the heal comes up to ~0.4s before or after the hit event
local lastAuraSig
local lastHit, hitClaimed, pendingHeal = -10, true, nil
local events = CreateFrame("Frame")

local CHAT_EVENTS = {
    "CHAT_MSG_SPELL_SELF_BUFF", "CHAT_MSG_SPELL_PERIODIC_SELF_BUFFS", "CHAT_MSG_SPELL_AURA_GONE_SELF",
    "CHAT_MSG_SPELL_SELF_DAMAGE", "CHAT_MSG_SPELL_PERIODIC_SELF_DAMAGE",
}
local registered, missing = {}, {}

---------------------------------------------------------------------------
-- Log window (/uw gore): a small window with the log in a text box you can
-- select and copy (Select all, then Ctrl+C).
---------------------------------------------------------------------------

local Learned
local logLines, logStart = {}, 0
local logWin, logBox, logScroll

local function Log(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local line = string.format("[%6.2f] %s", GetTime() - logStart, text)
    logLines[#logLines + 1] = line
    if #logLines > 400 then table.remove(logLines, 1) end
    if logBox and logWin and logWin:IsShown() then
        logBox:SetText(table.concat(logLines, "\n"))
        if C_Timer and C_Timer.After then
            C_Timer.After(0, function()
                if logScroll and logScroll.GetVerticalScrollRange then
                    logScroll:SetVerticalScroll(logScroll:GetVerticalScrollRange())
                end
            end)
        end
    elseif not (logWin and logWin:IsShown()) then
        UC:Print("|cffc41f3b[Gore Drinker]|r " .. line) -- no window: chat
    end
end

local function Say(fmt, ...)
    if debugOn then Log(string.format(fmt, ...)) end
end

local function BuildLogWindow()
    local f = CreateFrame("Frame", "UltimateWarriorGoreLog", UIParent)
    f:SetSize(560, 320)
    f:SetPoint("CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.9)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("Gore Drinker log")
    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 12, -28)
    hint:SetText("Use Bloodthirst / Berserker Rage and attack. Then: Select all, Ctrl+C, paste it to me.")

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() M:StopLog() end)

    local scroll = CreateFrame("ScrollFrame", "UltimateWarriorGoreLogScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -48)
    scroll:SetPoint("BOTTOMRIGHT", -32, 44)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject("ChatFontNormal")
    box:SetWidth(500)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnTextChanged", function() scroll:UpdateScrollChildRect() end)
    scroll:SetScrollChild(box)

    local sel = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    sel:SetSize(110, 24)
    sel:SetPoint("BOTTOMLEFT", 12, 12)
    sel:SetText("Select all")
    sel:SetScript("OnClick", function() box:SetFocus(); box:HighlightText() end)
    local clr = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    clr:SetSize(110, 24)
    clr:SetPoint("LEFT", sel, "RIGHT", 8, 0)
    clr:SetText("Clear")
    clr:SetScript("OnClick", function()
        logLines, logStart = {}, GetTime()
        box:SetText("")
    end)

    logWin, logBox, logScroll = f, box, scroll
end

function M:StartLog()
    debugOn = true
    logLines, logStart = {}, GetTime()
    if not logWin then
        if not pcall(BuildLogWindow) then logWin = nil end
    end
    if logWin then logWin:Show(); logBox:SetText("") end
    Log("Gore Drinker log started. Talent known: " .. tostring(Learned and Learned() or "?"))
    Log("game messages listened to: " .. (#registered > 0 and table.concat(registered, ", ") or "none"))
    if #missing > 0 then Log("not in this game: " .. table.concat(missing, ", ")) end
end

function M:StopLog()
    debugOn = false
    if logWin then logWin:Hide() end
    UC:Print("Gore Drinker log closed.")
end

function M:ToggleDebug()
    if debugOn then self:StopLog() else self:StartLog() end
end

---------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------

local function GoreName()
    return UC.GetSpellName(TALENT_ID) or "Gore Drinker"
end

local triggerByID, enrageByID = {}, {}
for _, x in ipairs(TRIGGER_IDS) do triggerByID[x] = true end
for _, x in ipairs(ENRAGE_IDS) do enrageByID[x] = true end
local TRIGGER_NAMES = { ["bloodthirst"] = true, ["berserker rage"] = true, ["bloodrage"] = true,
                        ["death wish"] = true, ["reckless swings"] = true }

-- One of the abilities that start it (not Enrage, not the buff itself).
local function IsTriggerID(id)
    if triggerByID[id] then return true end
    local n = UC.GetSpellName(id)
    if not n then return false end
    n = n:lower()
    if TRIGGER_NAMES[n] then return true end
    -- the game's own name for each of them (any client language, any rank)
    for _, x in ipairs(TRIGGER_IDS) do
        local tn = UC.GetSpellName(x)
        if tn and tn:lower() == n then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Is the talent learned?
---------------------------------------------------------------------------

local learned, learnedCheckedAt = false, -100
function Learned()
    if seenInGame then return true end
    local now = GetTime()
    if now - learnedCheckedAt < 2 then return learned end
    learnedCheckedAt = now
    local canCheck = IsPlayerSpell or IsSpellKnown
    learned = (IsPlayerSpell and UC.Clean(IsPlayerSpell(TALENT_ID)) and true)
        or (IsSpellKnown and UC.Clean(IsSpellKnown(TALENT_ID)) and true)
        or (UC.FindInSpellbook({ GoreName() }) ~= nil)
        or not canCheck
        or false
    return learned
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

local function Start(why)
    local now = GetTime()
    charges, expiresAt, startedAt = USES, now + DURATION, now
    pendingHeal = nil
    Say("started: %s -> %d uses, %ds", why, charges, DURATION)
end

local function Use(why)
    local now = GetTime()
    if charges <= 0 or now >= expiresAt then
        -- A use without a start we saw (Enrage that the game didn't show):
        -- the buff is running, so show what is left of it.
        charges, expiresAt, startedAt = USES, now + DURATION - 1, now - 1
        seenInGame = true
    end
    charges = charges - 1
    if charges <= 0 then charges, expiresAt = 0, 0 end
    Say("use: %s -> %d left", why, charges)
end

local function Clear(why)
    if charges ~= 0 then Say("over: %s", why) end
    charges, expiresAt = 0, 0
end

-- The game's own phrases for gaining the buff ("You gain %s.", with the name
-- filled in) as patterns, so "you gained the buff" is told apart from the
-- heal messages ("You gain 25 health from Gore Drinker.").
local function GainPatterns(name)
    local out = {}
    local esc = name:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    for _, g in ipairs({ "AURAADDEDSELFHELPFUL", "AURAAPPLICATIONADDEDSELFHELPFUL" }) do
        local fmt = _G[g]
        if type(fmt) == "string" then
            local p = fmt:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
            p = p:gsub("%%%%s", (esc:gsub("%%", "%%%%")), 1):gsub("%%%%d", "%%d+")
            out[#out + 1] = "^" .. p .. "$"
        end
    end
    return out
end

local function IsGainMessage(msg)
    for _, p in ipairs(GainPatterns(GoreName())) do
        if msg:find(p) then return true end
    end
    return false
end

local function AuraPoll()
    if not UC.FindPlayerAura then return end
    local state, aura = UC.FindPlayerAura(GoreName(), { TALENT_ID })
    if state == "found" and type(aura) == "table" then
        auraSeen, seenInGame = true, true
        local now = GetTime()
        local stacks = UC.Clean(aura.applications)
        local exp = UC.Clean(aura.expirationTime)
        if debugOn then
            local sig = tostring(stacks) .. "/" .. tostring(exp and math.floor(exp - now))
            if sig ~= lastAuraSig then
                lastAuraSig = sig
                Say("real buff: %s uses, %s s left (duration %s) | mine: %s uses, %.1f s left",
                    tostring(stacks), exp and string.format("%.1f", exp - now) or "?",
                    tostring(UC.Clean(aura.duration)), tostring(charges), math.max(0, expiresAt - now))
            end
        end
        if exp and exp > now then expiresAt = exp end
        if type(stacks) == "number" and stacks > 0 then
            charges = math.min(USES, stacks)
        elseif charges <= 0 then
            charges = USES
        end
        if startedAt == 0 or now - startedAt > DURATION then startedAt = now end
    elseif state == "absent" and auraSeen and charges > 0 and GetTime() - startedAt > 1.5 then
        Clear("the game shows the buff is gone")
    end
end

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------

local PIP = 8
local function Create()
    frame = CreateFrame("Frame", "UltimateWarriorGoreDrinker", UIParent)
    icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = frame:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(0.78, 0.61, 0.43, 1)

    -- The seconds left, inside the icon (yellow: time left to use it).
    timeText = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    timeText:SetPoint("CENTER", 0, 0)
    timeText:SetTextColor(1, 0.82, 0)

    pips = {}
    for i = 1, USES do
        local t = frame:CreateTexture(nil, "OVERLAY")
        t:SetSize(PIP, PIP)
        t:SetColorTexture(1, 1, 1, 1)
        pips[i] = t
    end

    UC:MakeMovable(frame, M.db, function() return M.moving end)
    frame:SetAlpha(0)
end

local function Layout()
    if not frame then return end
    local size = M.db.iconSize
    frame:SetSize(size, size)
    local gap = 4
    local total = USES * PIP + (USES - 1) * gap
    for i, t in ipairs(pips) do
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", (size - total) / 2 + (i - 1) * (PIP + gap), -4)
    end
    icon:SetTexture(UC.GetSpellIcon(TALENT_ID) or UC.GetSpellIcon(GoreName()) or 134400)
end

-- What to draw now: uses, seconds left (or nil), active.
local function View(now)
    if testUntil then
        if now >= testUntil then testUntil = nil
        else
            local t = DURATION - (testUntil - now)
            local left = math.max(0, USES - math.floor(t / 1.5))
            return left, math.max(0, testUntil - now), left > 0
        end
    end
    if preview then return USES, DURATION, true end
    if charges > 0 and now >= expiresAt then Clear("time ran out") end
    if charges > 0 then return charges, expiresAt - now, true end
    return 0, nil, false
end

local accum = 0
local function Update(_, dt)
    accum = accum + dt
    if accum < 0.1 then return end
    accum = 0
    local now = GetTime()
    if not Learned() and not preview and not testUntil then
        frame:SetAlpha(0)
        return
    end
    if not (preview or testUntil) then AuraPoll() end
    local n, left, active = View(now)
    local show = active or ((preview or testUntil) and true) or M.db.alwaysShow
    if not show then frame:SetAlpha(0); return end

    frame:SetAlpha(active and 1 or 0.45)
    icon:SetDesaturated(not active)
    timeText:SetText((M.db.showTime and active and left) and string.format("%d", math.ceil(left)) or "")
    for i, t in ipairs(pips) do
        t:SetShown(M.db.showPips)
        if i <= n then t:SetVertexColor(0.78, 0.61, 0.43) else t:SetVertexColor(0.25, 0.25, 0.25) end
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function ListOf(t) return type(t) == "table" and not UC.IsSecret(t) and t or {} end

events:SetScript("OnEvent", function(_, event, unit, a2, a3, a4, a5)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local spellID = UC.Clean(a3)
        if spellID and Learned() and IsTriggerID(spellID) then
            Start("cast " .. tostring(UC.GetSpellName(spellID) or spellID))
        elseif debugOn then
            Say("cast: %s (%s)", tostring(spellID and UC.GetSpellName(spellID) or "hidden"), tostring(spellID))
        end
    elseif event == "UNIT_AURA" then
        -- Enrage starting (when the game shows it).
        local info = a2
        if type(info) ~= "table" or UC.IsSecret(info) then
            if debugOn then Say("buff change: hidden by the game") end
            return
        end
        if not Learned() then return end
        for _, aura in ipairs(ListOf(info.addedAuras)) do
            if type(aura) == "table" and not UC.IsSecret(aura) then
                local id, n = UC.Clean(aura.spellId), UC.Clean(aura.name)
                if debugOn then Say("buff added: %s (%s)", tostring(n or "hidden"), tostring(id)) end
                local isEnrage = id and enrageByID[id]
                if not isEnrage and n then
                    local en = UC.GetSpellName(12880)
                    isEnrage = (n:lower() == "enrage") or (en and n:lower() == en:lower())
                end
                if isEnrage then Start("Enrage") end
            end
        end
    elseif event == "UNIT_COMBAT" then
        local action, amount = UC.Clean(a2), UC.Clean(a4)
        local now = GetTime()
        if unit == "target" and action == "WOUND" then
            -- A physical hit on your target: maybe yours. A heal that arrives
            -- right before or after it is Gore Drinker's.
            local school = UC.Clean(a5)
            if debugOn then Say("hit on target (school %s%s)", tostring(school), (school and school ~= 1) and ", not yours" or "") end
            if school and school ~= 1 then return end
            lastHit, hitClaimed = now, false
            if pendingHeal and now - pendingHeal <= HIT_WINDOW and charges > 0 then
                pendingHeal, hitClaimed = nil, true
                Use("heal, then your hit")
            end
            return
        end
        if unit ~= "player" or action ~= "HEAL" then return end
        local max = UC.Clean(UnitHealthMax("player"))
        if debugOn then
            Say("heal on you: %s (max health %s, buff running: %s, your hit just before: %s)",
                tostring(amount), tostring(max), tostring(charges > 0),
                tostring(not hitClaimed and now - lastHit <= HIT_WINDOW))
        end
        if charges <= 0 then return end
        if type(amount) == "number" then
            -- The game tells the size: only 0.5% / 1% of your health are ours.
            if type(max) == "number" and max > 0
               and (math.abs(amount - max * 0.005) <= 1.5 or math.abs(amount - max * 0.01) <= 1.5) then
                Use("heal of " .. tostring(amount))
            end
        else
            -- The game hides the size (in combat): it only counts when one of
            -- your melee hits came with it (a healer's heal doesn't).
            if not hitClaimed and now - lastHit <= HIT_WINDOW then
                hitClaimed = true
                Use("heal, right after your hit")
            else
                pendingHeal = now
            end
        end
    elseif event == "CHAT_MSG_SPELL_AURA_GONE_SELF" then
        local msg = UC.Clean(unit)
        if type(msg) == "string" and msg:lower():find(GoreName():lower(), 1, true) then
            Clear("the game says it faded")
        end
    elseif event:find("^CHAT_MSG_") then
        local msg = UC.Clean(unit)
        if type(msg) ~= "string" or not msg:lower():find(GoreName():lower(), 1, true) then return end
        if debugOn then Say("message (%s): %s", event, msg) end
        seenInGame = true
        if IsGainMessage(msg) then
            if charges <= 0 then Start("the game says you gained it") end
        else
            Use("heal message")
        end
    elseif event == "PLAYER_DEAD" then
        Clear("you died")
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE" then
        learnedCheckedAt = -100
    end
end)

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------

function M:Test()
    if not frame then return end
    testUntil = GetTime() + DURATION
end

function M:ApplySettings()
    if frame then Layout() end
end

function M:Enable()
    if not frame then Create() end
    Layout()
    frame:Show()
    frame:SetScript("OnUpdate", Update)
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    events:RegisterUnitEvent("UNIT_AURA", "player")
    pcall(events.RegisterUnitEvent, events, "UNIT_COMBAT", "player", "target")
    pcall(events.RegisterEvent, events, "PLAYER_DEAD")
    pcall(events.RegisterEvent, events, "SPELLS_CHANGED")
    pcall(events.RegisterEvent, events, "PLAYER_TALENT_UPDATE")
    -- The game's chat-style combat messages. Which of them this game still
    -- has differs, so each one is tried on its own and the missing ones skipped.
    registered, missing = {}, {}
    for _, ce in ipairs(CHAT_EVENTS) do
        if pcall(events.RegisterEvent, events, ce) then registered[#registered + 1] = ce else missing[#missing + 1] = ce end
    end
end

function M:Disable()
    events:UnregisterAllEvents()
    charges, expiresAt = 0, 0
    auraSeen, seenInGame, learnedCheckedAt = false, false, -100
    if frame then
        frame:SetScript("OnUpdate", nil)
        frame:Hide()
    end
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
end

UC:RegisterModule("GoreDrinker", M, "WARRIOR")
