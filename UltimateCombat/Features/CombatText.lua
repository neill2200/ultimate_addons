-- Ultimate Combat - Combat Text (shared by all class modules)
-- Replaces the game's floating combat text with scrolling numbers:
--   left of your character:  damage and healing you take, dodges, parries...
--   right of your character: damage done to your target while you fight it -
--                            yellow (with name) = a hit matched to one of your
--                            casts, white = other physical damage (auto attacks,
--                            bleeds...), school colour = other magic damage
--                            (poisons in green, weapon procs...)
-- While this module is on, the game's own floating combat text is switched
-- off; turning the module off (/uc toggle combattext) switches it back on
-- with your previous settings.
--
-- Data comes from the UNIT_COMBAT event (the combat log is blocked in
-- WoW: Forever). If the game hides the numbers, they are passed straight to
-- the text display, which is allowed to show hidden values.
--
-- What differs per class comes from the class module (info.combatText):
--   nonDamage      English (and other) names of spells that never hit the
--                  target directly: casting them must not claim the next hit
--   nonDamageIDs   the same spells by ID, for the client's language
--   nonDamageWords parts of names that mark a spell as non-damaging
--                  (e.g. "poison": applying a poison is a cast too)
--   queued         spell IDs that go off with the next swing instead of
--                  when cast (Heroic Strike, Cleave)
--   sample         { id, name } ability shown by the Test button

local _, UC = ...

local M = {
    -- Not settings but this character's own data (your crit record and the debug switch): never copied
    -- from another character.
    charData = { "debug" },
    defaults = {
        enabled = true,
        fontSize = 22,
        gameHealing = false, -- let the game show its own healing numbers
        spellInfo = "none", -- after ability numbers: "none", "names" or "icons"
        scrollDir = "up",   -- "up" or "down"
        scrollArc = false,  -- true: travel along a half circle
        critPop = true,     -- your crits bounce in with a gold flash
        critTag = "off",    -- tag above crits: "off" or "all"
        incoming = { point = { "CENTER", "CENTER", -180, 40 } },
        outgoing = { point = { "CENTER", "CENTER", 180, 40 } },
    },
}

-- The game's settings from before we switched them off. The game stores them
-- for the whole account, so the backup is in UltimateCombatDB too.
local function Backup()
    UC.global = UC.global or {}
    UC.global.savedCVars = UC.global.savedCVars or {}
    return UC.global.savedCVars
end

-- The game's floating combat text settings.
local CVARS = {
    "enableFloatingCombatText",       -- text over your character (incoming)
    "floatingCombatTextCombatDamage", -- damage numbers over your targets
    "floatingCombatTextCombatHealing",
    -- Newer clients use these names; whichever exist are switched.
    "floatingCombatTextCombatDamage_v2",
    "floatingCombatTextCombatHealing_v2",
}

local SCROLL_TIME = 1.6   -- seconds a number stays on screen
local SCROLL_HEIGHT = 90  -- pixels it travels upwards
local DEFAULT_FONT = DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
-- The font chosen on the Combat text page (Features\CombatFont.lua), the
-- game's damage font for "Game default".
local function Font()
    local cf = UC.CombatFont
    return cf and cf.PreviewFont and cf.PreviewFont() or DEFAULT_FONT
end

local MISS_TYPES = {
    DODGE = true, PARRY = true, MISS = true, BLOCK = true, RESIST = true,
    ABSORB = true, IMMUNE = true, EVADE = true, DEFLECT = true, REFLECT = true,
}

local COLORS = {
    inDamage  = { 1.00, 0.25, 0.25 },
    outWhite  = { 1.00, 1.00, 1.00 }, -- auto attack on your target
    outAbility = { 1.00, 0.85, 0.20 }, -- ability (Heroic Strike, Sinister Strike...) on your target
    heal      = { 0.30, 1.00, 0.30 },
    miss      = { 0.85, 0.85, 0.85 },
}

-- Naming hits (same approach as Nug's Combat Text): the game's per-hit feed
-- (UNIT_COMBAT) carries no source and no spell. The only reliable link is
-- your own cast timeline: a hit on your target within ABILITY_WINDOW seconds
-- of a damaging cast - or of a queued attack (Heroic Strike, Cleave) going
-- off - is that ability. Each cast explains exactly one hit. Everything else
-- (auto attacks, bleed ticks, poisons, weapon procs) has no cast behind it,
-- so it is shown without a name instead of guessing.
local ABILITY_WINDOW = 0.4
local lastAbilityTime = -10
local lastAbilityName -- name of the ability behind lastAbilityTime
-- Abilities that ride on the next swing: the game reports the cast as a hit of 0
-- and the real damage as the hit after it. That hit gets the ability's look.
local NEXT_SWING = UC.NameSet({ 78, 845, 2973, 6807 }, { "Heroic Strike", "Cleave", "Raptor Strike", "Maul" })
local nextSwing -- { name =, untilTime = } while the real damage is expected
local abilityClaimedFor -- lastAbilityTime of the cast that already got its hit
local pendingOut = {} -- target hits waiting one frame to be classified

-- Queued attacks of the class (names in the client's language, filled in on
-- Enable), and the one that was queued last frame.
local QUEUED = {}
local queuedLastFrame = nil

-- Your spells that don't hit the target directly: casting them must not
-- claim the next hit. Names from the class module, plus the client's own
-- language from spell IDs (filled in on Enable).
local NON_DAMAGE = {}
local NON_DAMAGE_WORDS = {}
local function ClassHooks()
    return UC.class and UC.class.combatText or {}
end
local function LoadClassSpells()
    local hooks = ClassHooks()
    wipe(NON_DAMAGE)
    for n in pairs(UC.NameSet(hooks.nonDamageIDs, hooks.nonDamage)) do NON_DAMAGE[n] = true end
    NON_DAMAGE_WORDS = hooks.nonDamageWords or {}
    wipe(QUEUED)
    for _, id in ipairs(hooks.queued or {}) do
        local n = UC.GetSpellName(id)
        if n then QUEUED[#QUEUED + 1] = n end
    end
end
local function IsNonDamage(name)
    if not name then return false end
    if NON_DAMAGE[name] then return true end
    local lower = name:lower()
    for _, w in ipairs(NON_DAMAGE_WORDS) do
        if lower:find(w, 1, true) then return true end
    end
    return false
end

-- Colours for magic damage on your target, by school (physical = white).
local SCHOOL_COLORS = {
    [2]  = { 1.00, 0.90, 0.50 }, -- holy
    [4]  = { 1.00, 0.50, 0.00 }, -- fire
    [8]  = { 0.55, 1.00, 0.30 }, -- nature (poisons)
    [16] = { 0.50, 1.00, 1.00 }, -- frost
    [32] = { 0.60, 0.40, 1.00 }, -- shadow
    [64] = { 1.00, 0.50, 1.00 }, -- arcane
}

-- Whose hit it is (damage meter gate, swing beat, pet / DoT / school rules): HitOwner.lua
local H = UC.HitOwner

-- Debug (/uc debug): print every hit on your target and what the addon made of it.
local function DebugHit(p, verdict)
    if not M.db.debug then return end
    local amount = UC.IsSecret(p.amount) and "hidden" or tostring(p.amount or p.miss)
    UC:Print(string.format("|cff88ccff[CT]|r %s school=%s -> %s",
        amount, tostring(p.school or "-"), verdict))
end

local incomingArea, outgoingArea
local active, pool = {}, {}
local pendingCVarState -- CVar change waiting for the end of combat
local events = CreateFrame("Frame")

---------------------------------------------------------------------------
-- The game's combat text on/off
---------------------------------------------------------------------------

local function GetCVarSafe(name)
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    local ok, value = pcall(get, name)
    if ok then return UC.Clean(value) end
end

local function SetCVarSafe(name, value)
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    pcall(set, name, value)
end

-- The known names plus any other on/off damage or healing text setting this
-- client has (names differ between clients). Looked up once.
local cvarList
local function CVarList()
    if cvarList then return cvarList end
    cvarList = {}
    local seen = {}
    for _, n in ipairs(CVARS) do seen[n] = true; cvarList[#cvarList + 1] = n end
    if ConsoleGetAllCommands then
        local ok, cmds = pcall(ConsoleGetAllCommands)
        if ok and type(cmds) == "table" then
            for _, c in ipairs(cmds) do
                local n = type(c) == "table" and c.command
                if type(n) == "string" and not seen[n] and n:find("^floatingCombatText")
                   and (n:find("Damage", 1, true) or n:find("Healing", 1, true))
                   and not n:find("Directional", 1, true) and not n:find("Scale", 1, true)
                   and not n:find("Mode", 1, true) then
                    local v = GetCVarSafe(n)
                    if v == "0" or v == "1" then seen[n] = true; cvarList[#cvarList + 1] = n end
                end
            end
        end
    end
    return cvarList
end

-- on = true: restore the game's combat text. on = false: switch it off.
local function SetGameCombatText(on)
    if InCombatLockdown() then
        pendingCVarState = on -- settings can't change mid-fight; do it after
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    pendingCVarState = nil
    local saved = Backup()
    for _, name in ipairs(CVarList()) do
        local current = GetCVarSafe(name)
        if current ~= nil then
            if on then
                -- Only put back what we switched off ourselves.
                if saved[name] ~= nil then
                    SetCVarSafe(name, saved[name])
                    saved[name] = nil
                end
            else
                if saved[name] == nil then saved[name] = current end
                -- the game's healing numbers stay on if the player wants them
                local keep = M.db.gameHealing and name:find("Healing", 1, true)
                SetCVarSafe(name, keep and "1" or "0")
            end
        end
    end
end

local function SyncGameText()
    if M.enabled then SetGameCombatText(false) end
end
function M:SyncGroupMode() SyncGameText() end

-- The game (or another addon, or the options window) can switch its combat
-- text back on after we switched it off: look again, and switch it off again.
local function GameTextWrong()
    local wantOn = false
    for _, name in ipairs(CVarList()) do
        local current = GetCVarSafe(name)
        if current ~= nil then
            local keep = wantOn or (M.db.gameHealing and name:find("Healing", 1, true))
            if not keep and current ~= "0" then return true end
        end
    end
    return false
end
local recheckQueued = false
local function QueueRecheck(delay)
    if recheckQueued or not M.enabled then return end
    recheckQueued = true
    C_Timer.After(delay or 1, function()
        recheckQueued = false
        if M.enabled and GameTextWrong() then SyncGameText() end
    end)
end

-- /uc ctcvars: what the game's combat text settings are right now.
function M:PrintCVars()
    UC:Print(string.format("Game combat text settings (module %s):", self.enabled and "on" or "off"))
    for _, name in ipairs(CVarList()) do
        local backup = Backup()[name]
        UC:Print(string.format("  %s = %s%s", name, tostring(GetCVarSafe(name)),
            backup ~= nil and (" (before: " .. tostring(backup) .. ")") or ""))
    end
end

---------------------------------------------------------------------------
-- Scrolling text
---------------------------------------------------------------------------

local function Acquire(area)
    local fs = table.remove(pool)
    if not fs then fs = area:CreateFontString(nil, "OVERLAY") end
    fs:SetParent(area)
    if fs.SetTextScale then fs:SetTextScale(1) end -- (it may have been let go in the middle of a pop)
    fs:Show()
    return fs
end

local function Release(fs)
    fs:Hide()
    fs:ClearAllPoints()
    table.insert(pool, fs)
end

local function Abbreviate(n)
    if n >= 1000000 then return string.format("%.1fm", n / 1000000) end
    if n >= 10000 then return string.format("%.1fk", n / 1000) end
    return tostring(math.floor(n + 0.5))
end

-- value: a number, a string, or a hidden (secret) value from the game.
-- Keeping numbers apart: each number has a "bump" (extra height). When a new
-- number appears at the bottom, any number above it that is too close gets
-- its bump raised so there is a full line of space between them. Since all
-- numbers scroll at the same speed, they stay apart afterwards. The bump
-- glides to its new value instead of jumping.
local GAP = 2
local BUMP_SPEED = 300 -- pixels per second

-- Scroll path. Every number travels along a path; "distance" is how far
-- along the path it is (plus its bump). Direction up/down, and optionally
-- along a half circle bulging outwards (left for incoming, right for your
-- target) instead of a straight line.
local ARC_RADIUS = 70 -- half circle size (was 45); larger = wider, taller arc

local function PathLength()
    if M.db.scrollArc then return math.pi * ARC_RADIUS end
    return SCROLL_HEIGHT
end

local function Position(t, distance)
    local x, y
    if M.db.scrollArc then
        local side = (t.area == incomingArea) and -1 or 1
        local angle = distance / ARC_RADIUS
        if angle <= math.pi then
            x, y = side * ARC_RADIUS * math.sin(angle), ARC_RADIUS * (1 - math.cos(angle))
        else
            -- Pushed past the end of the half circle: keep going straight.
            x, y = 0, 2 * ARC_RADIUS + (distance - math.pi * ARC_RADIUS)
        end
    else
        x, y = 0, distance
    end
    if M.db.scrollDir == "down" then y = -y end
    return x, y
end

local function BaseY(t, now)
    return (now - t.start) / SCROLL_TIME * PathLength()
end

local function MakeRoom(area)
    local now = GetTime()
    local list = {}
    for _, t in ipairs(active) do
        if t.area == area then
            t.y = BaseY(t, now) + t.targetBump
            table.insert(list, t)
        end
    end
    table.sort(list, function(a, b) return a.y < b.y end)
    for i = 2, #list do
        local below, t = list[i - 1], list[i]
        local minY = below.y + (below.height + t.height) / 2 + GAP
        if t.y < minY then
            t.targetBump = t.targetBump + (minY - t.y)
            t.y = minY
        end
    end
end

-- Crit pop: grows to POP_SCALE in POP_UP seconds, settles in POP_DOWN,
-- starting in gold and fading to its own colour.
local POP_UP, POP_DOWN, POP_SCALE = 0.07, 0.18, 1.7
local isTest = false -- test numbers: show the tag as an example, keep the record
local POP_COLOR = { 1, 0.78, 0.12 }
local TAG_COLOR = { 1, 0.85, 0.25 }

-- spell: optional spell name, shown in parentheses if the setting is on.
local function ShowText(area, value, color, big, prefix, spell, suffix)
    local fs = Acquire(area)
    local size = big and math.floor(M.db.fontSize * 1.5) or M.db.fontSize
    fs:SetFont(Font(), size, "OUTLINE")
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetAlpha(1)

    if UC.IsSecret(value) then
        -- Can't read it, but the text display is allowed to show it - through
        -- its own formatting (a plain SetText of a hidden number can come out as 0).
        local tail = (big and "!" or "") .. (suffix or "")
        if spell and M.db.spellInfo == "names" then tail = tail .. " (" .. spell .. ")" end
        -- a hit of 0 (the game reports "next swing" abilities like Heroic Strike
        -- this way, with the real damage as the following hit) shows nothing
        local shown = false
        if C_StringUtil and C_StringUtil.TruncateWhenZero then
            shown = pcall(function()
                fs:SetFormattedText("%s%s%s", prefix or "", C_StringUtil.TruncateWhenZero(value), tail)
            end)
        end
        if not shown then
            shown = pcall(function()
                fs:SetFormattedText("%s%s%s", prefix or "", AbbreviateNumbers(value), tail)
            end)
        end
        if not shown then
            shown = pcall(function() fs:SetFormattedText("%s%d%s", prefix or "", value, tail) end)
        end
        if not shown and not pcall(fs.SetText, fs, value) then fs:SetText("*") end
    elseif type(value) == "number" then
        local text = (prefix or "") .. Abbreviate(value) .. (big and "!" or "") .. (suffix or "")
        if spell and M.db.spellInfo == "names" then
            text = text .. " (" .. spell .. ")"
        elseif spell and M.db.spellInfo == "icons" then
            -- The spell's icon after the number, as big as the text.
            local icon = UC.GetSpellIcon(spell)
            if icon then text = text .. " |T" .. icon .. ":0:0:0:0:64:64:5:59:5:59|t" end
        end
        fs:SetText(text)
    else
        fs:SetText(tostring(value))
    end

    local entry = {
        fs = fs, area = area, start = GetTime(),
        height = size, bump = 0, targetBump = 0,
        size = size, color = color,
    }

    -- Your crits: pop and maybe a "CRIT!" tag above.
    if big and area == outgoingArea then
        entry.pop = M.db.critPop
        local tagText
        if M.db.critTag == "all" then
            tagText = UC.L.CT_TAG_CRIT
        end
        if tagText then
            local tag = Acquire(area)
            tag:SetFont(Font(), math.max(10, math.floor(size * 0.5)), "OUTLINE")
            tag:SetTextColor(TAG_COLOR[1], TAG_COLOR[2], TAG_COLOR[3])
            tag:SetAlpha(1)
            tag:SetText(tagText)
            entry.tag = tag
            entry.height = size + math.floor(size * 0.5)
        end
        if entry.pop then fs:SetTextColor(POP_COLOR[1], POP_COLOR[2], POP_COLOR[3]) end
    end

    table.insert(active, entry)
    MakeRoom(area)
end

-- Size and colour of a popping crit at a given age.
local function UpdatePop(t, age)
    if not t.pop then return end
    if age < POP_UP + POP_DOWN then
        local k
        if age < POP_UP then
            k = 1 + (POP_SCALE - 1) * (age / POP_UP)
        else
            local d = (age - POP_UP) / POP_DOWN
            k = POP_SCALE - (POP_SCALE - 1) * (1 - (1 - d) * (1 - d))
        end
        -- scaled, not a new font size every frame: the game has to draw all
        -- letters again for each new size
        if t.fs.SetTextScale then
            t.fs:SetTextScale(k)
        else
            t.fs:SetFont(Font(), math.floor(t.size * k + 0.5), "OUTLINE")
        end
        -- gold at first, its own colour once it has settled
        local c = math.min(1, age / (POP_UP + POP_DOWN))
        t.fs:SetTextColor(POP_COLOR[1] + (t.color[1] - POP_COLOR[1]) * c,
                          POP_COLOR[2] + (t.color[2] - POP_COLOR[2]) * c,
                          POP_COLOR[3] + (t.color[3] - POP_COLOR[3]) * c)
    elseif not t.popDone then
        t.popDone = true
        if t.fs.SetTextScale then t.fs:SetTextScale(1) else t.fs:SetFont(Font(), t.size, "OUTLINE") end
        t.fs:SetTextColor(t.color[1], t.color[2], t.color[3])
    end
end

local lastUpdate = GetTime()

-- One cast explains exactly one hit (or miss): the first one in its window.
local function ClaimCast(t)
    if math.abs(t - lastAbilityTime) <= ABILITY_WINDOW and abilityClaimedFor ~= lastAbilityTime then
        abilityClaimedFor = lastAbilityTime
        return true, lastAbilityName
    end
    return false
end

-- A cast event that came just after a hit it explains (instant skills can be
-- reported late).
local function LateCast(t)
    if lastAbilityTime >= t - 0.05 and lastAbilityTime <= t + 0.35 and abilityClaimedFor ~= lastAbilityTime then
        abilityClaimedFor = lastAbilityTime
        return true, lastAbilityName
    end
    return false
end

local function ResolveHit(p)
    local ok, why = H.CouldBeMine()
    if not ok then DebugHit(p, "ignored (" .. tostring(why) .. ")") return end

    if p.miss then
        local claimed = ClaimCast(p.time)
        if claimed or H.MissMine(p.time) then
            ShowText(outgoingArea, p.miss, COLORS.miss)
            DebugHit(p, claimed and "miss (ability)" or "miss")
        else
            DebugHit(p, "ignored (miss: not yours)")
        end
        return
    end

    local live = nextSwing and GetTime() <= nextSwing.untilTime
    local fromNext = false
    H.Hit(p.time, p.school, {
        claim = function()
            -- the real damage of Heroic Strike & co. belongs to that ability
            if live then
                local n = nextSwing.name
                nextSwing = nil
                fromNext = true
                return true, n
            end
            return ClaimCast(p.time)
        end,
        lateCast = LateCast,
        hide = function(reason) DebugHit(p, "ignored (" .. reason .. ")") end,
        show = function(kind, castName)
            if kind == "cast" then
                ShowText(outgoingArea, p.amount, COLORS.outAbility, p.crit, nil, castName)
                DebugHit(p, "ability (" .. tostring(castName) .. ") " .. tostring(H.Why() or ""))
                if castName and not fromNext and NEXT_SWING[castName] then
                    nextSwing = { name = castName, untilTime = GetTime() + 0.6 }
                end
            else
                local color = (p.school and SCHOOL_COLORS[p.school]) or COLORS.outWhite
                ShowText(outgoingArea, p.amount, color, p.crit)
                DebugHit(p, kind .. " " .. tostring(H.Why() or ""))
            end
        end,
    })
end

local function OnUpdate()
    local now = GetTime()
    local elapsed = now - lastUpdate
    lastUpdate = now

    -- A queued attack (Heroic Strike / Cleave) just went off?
    if QUEUED[1] then
        local queued
        for _, n in ipairs(QUEUED) do
            if UC.IsCurrentSpell(n) then queued = n break end
        end
        if queuedLastFrame and not queued then
            lastAbilityTime = now
            lastAbilityName = queuedLastFrame
        end
        queuedLastFrame = queued
    end

    -- Show target hits from the last frame, now that we know if they were abilities.
    for i = 1, #pendingOut do
        local p = pendingOut[i]
        pendingOut[i] = nil
        ResolveHit(p)
    end

    for i = #active, 1, -1 do
        local t = active[i]
        local age = now - t.start
        if age >= SCROLL_TIME then
            Release(t.fs)
            if t.tag then Release(t.tag) end
            table.remove(active, i)
        else
            local progress = age / SCROLL_TIME
            if t.bump < t.targetBump then
                t.bump = math.min(t.targetBump, t.bump + BUMP_SPEED * elapsed)
            end
            t.fs:ClearAllPoints()
            local x, y = Position(t, progress * PathLength() + t.bump)
            t.fs:SetPoint("CENTER", t.area, "CENTER", x, y)
            UpdatePop(t, age)
            -- Fade out during the last third.
            local a = progress > 0.66 and (1 - progress) * 3 or 1
            t.fs:SetAlpha(a)
            if t.tag then
                t.tag:ClearAllPoints()
                t.tag:SetPoint("BOTTOM", t.fs, "TOP", 0, 0)
                t.tag:SetAlpha(a)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Combat events
---------------------------------------------------------------------------

-- UNIT_COMBAT: unit, action ("WOUND", "HEAL", "DODGE"...), flag
-- ("CRITICAL", "CRUSHING", "GLANCING"...), amount, school.
-- Your own heals on other players. UNIT_COMBAT reports a heal on a unit with
-- no source, so (like abilities) it is matched to your cast timeline: a heal
-- on someone else right after one of your helpful casts is yours. One cast
-- explains one heal.
local HEAL_WINDOW = 0.6
local lastHelpCast = -10
local healClaimedFor

local function IsHelpful(spellID, name)
    local fn = C_Spell and C_Spell.IsSpellHelpful
    if fn then
        local ok, res = pcall(fn, spellID)
        if ok and res ~= nil then return UC.Clean(res) and true or false end
    end
    if IsHelpfulSpell and name then
        local ok, res = pcall(IsHelpfulSpell, name)
        if ok and res ~= nil then return UC.Clean(res) and true or false end
    end
    return true -- can't tell: the timing decides
end

local function OnOtherHeal(unit, flag, amount)
    if M.db.gameHealing then return end -- the game shows these itself
    if UC.Clean(UnitIsUnit(unit, "player")) then return end -- heals on yourself are the incoming text
    if GetTime() - lastHelpCast > HEAL_WINDOW or healClaimedFor == lastHelpCast then return end
    local c = UC.Clean(amount)
    if c == 0 then return end
    flag = UC.Clean(flag)
    healClaimedFor = lastHelpCast
    local who = UC.Clean(UnitName(unit))
    ShowText(outgoingArea, amount, COLORS.heal, flag == "CRITICAL", "+", nil, who and (" " .. who) or nil)
end

local function OnUnitCombat(unit, action, flag, amount, school)
    local incoming = (unit == "player")
    local area = incoming and incomingArea or outgoingArea

    action = UC.Clean(action)
    flag = UC.Clean(flag)
    local crit = (flag == "CRITICAL" or flag == "CRUSHING")
    local cleanAmount = UC.Clean(amount)

    if action and MISS_TYPES[action] then
        if incoming then
            ShowText(area, _G[action] or action, COLORS.miss)
        else
            -- Your target dodged/parried...: only if it was your attack.
            table.insert(pendingOut, { time = GetTime(), miss = _G[action] or action })
        end
    elseif action == "HEAL" then
        -- Heals on your target come from other players: skip them.
        if not incoming or cleanAmount == 0 then return end
        ShowText(area, amount, COLORS.heal, crit, "+")
    elseif action == "WOUND" or action == nil then
        if cleanAmount == 0 then return end
        if incoming then
            H.NoteIncoming(GetTime())
            ShowText(area, amount, COLORS.inDamage, crit)
        else
            -- Decide white vs ability on the next frame (see OnUpdate).
            local hidden = UC.IsSecret(school)
            school = UC.Clean(school)
            table.insert(pendingOut, { time = GetTime(), amount = amount, crit = crit,
                                       magic = (school ~= nil and school ~= 1), school = school,
                                       schoolHidden = hidden })
        end
    end
end

events:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_COMBAT" then
        local unit, action, flag, amount = ...
        if unit == "player" then
            OnUnitCombat(...)
        elseif type(unit) == "string" and not UC.IsSecret(unit) then
            if unit == "target" then OnUnitCombat(...) end
            -- friendly units: a heal of yours (target, party, raid, focus)
            if UC.Clean(action) == "HEAL"
               and (unit == "target" or unit == "focus" or unit:find("^party%d") or unit:find("^raid%d")) then
                OnOtherHeal(unit, flag, amount)
            end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        local id = UC.Clean(spellID) or 0
        local name = UC.GetSpellName(id)
        if IsHelpful(id, name) then lastHelpCast = GetTime() end
        if not IsNonDamage(name) then
            lastAbilityTime = GetTime()
            lastAbilityName = name
            H.NoteCast(lastAbilityTime, id)
        end
    elseif event == "CVAR_UPDATE" then
        QueueRecheck(1)
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- other addons / the game apply their settings after login: look again later
        QueueRecheck(3)
        C_Timer.After(10, function() QueueRecheck(0.1) end)
    elseif event == "PLAYER_REGEN_ENABLED" then
        events:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if pendingCVarState ~= nil then SetGameCombatText(pendingCVarState) end
    end
end)

---------------------------------------------------------------------------
-- Module interface
---------------------------------------------------------------------------

-- A scroll area. In move mode it shows a small framed panel (title, which
-- numbers appear here, a drag hint); otherwise it is invisible.
local function CreateArea(name, subtitle, db)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(180, 54)

    local deco = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    deco:SetAllPoints()
    if deco.SetBackdrop then
        deco:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        deco:SetBackdropColor(0.06, 0.05, 0.04, 0.85)
        deco:SetBackdropBorderColor(UC.rgb[1], UC.rgb[2], UC.rgb[3], 1) -- class colour
    else
        local bg = deco:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.06, 0.05, 0.04, 0.85)
    end

    local icon = deco:CreateTexture(nil, "ARTWORK")
    icon:SetSize(30, 30)
    icon:SetPoint("LEFT", 10, 0)
    icon:SetTexture(UC.ClassMedia() .. "Icon")

    local title = deco:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, 1)
    title:SetText("|cff" .. UC.color .. UC.L.CT_TITLE .. "|r")

    local sub = deco:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    sub:SetText(subtitle)

    local hint = deco:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -2)
    hint:SetText(UC.L.DRAG_TO_MOVE)

    -- Arrow showing that numbers rise from here.
    local arrow = deco:CreateTexture(nil, "ARTWORK")
    arrow:SetSize(26, 26)
    arrow:SetPoint("RIGHT", -6, 0)
    f.arrow = arrow -- texture set by M:UpdateArrows() (up or down)

    f.deco = deco
    deco:Hide()
    UC:MakeMovable(f, db, function() return M.moving end)
    return f
end

function M:Enable()
    -- The "new records" tag is gone (the game hides the size of hits): keep it off.
    if self.db.critTag == "record" then self.db.critTag = "off" end
    self.db.bestCrit = nil
    -- Older versions had a single "show spell names" checkbox.
    if self.db.showNames ~= nil then
        if self.db.showNames then self.db.spellInfo = "names" end
        self.db.showNames = nil
    end
    -- Older versions stored one combined "scrollStyle" setting.
    if self.db.scrollStyle then
        if self.db.scrollStyle == "arc" then self.db.scrollArc = true end
        if self.db.scrollStyle == "down" then self.db.scrollDir = "down" end
        self.db.scrollStyle = nil
    end
    if not incomingArea then
        incomingArea = CreateArea("UltimateCombatCombatTextIn", UC.L.CT_INCOMING, self.db.incoming)
        outgoingArea = CreateArea("UltimateCombatCombatTextOut", UC.L.CT_TARGET, self.db.outgoing)
        incomingArea:SetScript("OnUpdate", OnUpdate)
        UC.perfFrames["combat text"] = incomingArea
    end
    self.db.hideInGroup, self.db.groupFilter = nil, nil -- (settings that no longer exist)
    incomingArea:Show()
    outgoingArea:Show()
    events:RegisterEvent("UNIT_COMBAT") -- all units: heals on party members count too
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    events:RegisterEvent("CVAR_UPDATE")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    LoadClassSpells()
    -- Switch the game's combat text off a moment after login, once
    -- everything else has finished loading.
    C_Timer.After(0, function()
        SyncGameText()
    end)
    QueueRecheck(5)
end

function M:Disable()
    events:UnregisterEvent("UNIT_COMBAT")
    events:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    events:UnregisterEvent("CVAR_UPDATE")
    events:UnregisterEvent("PLAYER_ENTERING_WORLD")
    -- hits still waiting to be sorted would pop up long after, on the next Enable
    wipe(pendingOut)
    nextSwing, queuedLastFrame = nil, nil
    for i = #active, 1, -1 do
        Release(active[i].fs)
        if active[i].tag then Release(active[i].tag) end
        table.remove(active, i)
    end
    if incomingArea then
        incomingArea:Hide()
        outgoingArea:Hide()
    end
    SetGameCombatText(true)
end

-- Point the arrows in the move-mode panels the way the numbers scroll.
function M:UpdateArrows()
    if not incomingArea then return end
    local tex = (self.db.scrollDir == "down")
        and "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up"
        or "Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up"
    incomingArea.arrow:SetTexture(tex)
    outgoingArea.arrow:SetTexture(tex)
end

function M:SetLocked(locked)
    if not incomingArea then return end
    locked = locked and not self.moving
    self:UpdateArrows()
    for _, area in ipairs({ incomingArea, outgoingArea }) do
        area:EnableMouse(not locked)
        area.deco:SetShown(not locked)
    end
end

-- Login on a character where this module is switched off: the game stores its combat text
-- settings for the whole account, so another character (module on) or a switch-off during a fight
-- that ended with a reload/logout may have left them off. Give the game its numbers back.
function M:OnLoadDisabled()
    if next(Backup()) == nil then return end
    C_Timer.After(2, function()
        if not M.enabled then SetGameCombatText(true) end
    end)
end

-- On a character without a class module: give the game back its own combat
-- text if another character switched it off (the game stores this setting
-- for the whole account, not per character).
function M:RestoreForOtherClass()
    if next(Backup()) == nil then return end
    SetGameCombatText(true)
end

-- Plays a short burst of example numbers (Test button in the settings).
function M:ShowTestNumbers()
    if not self.enabled or not incomingArea then
        UC:Print(UC.L.CT_OFF_TEST)
        return
    end
    local sample = ClassHooks().sample or {}
    local sampleName = (sample.id and UC.GetSpellName(sample.id)) or sample.name
    local samples = {
        { 0.0, outgoingArea, 87,  COLORS.outWhite },
        { 0.2, incomingArea, 132, COLORS.inDamage },
        { 0.5, outgoingArea, 245, COLORS.outAbility, true, nil, sampleName },
        { 0.7, incomingArea, _G.DODGE or "Dodge", COLORS.miss },
        { 0.9, outgoingArea, 92,  COLORS.outWhite },
        { 1.1, incomingArea, 58,  COLORS.heal, false, "+" },
        { 1.3, outgoingArea, _G.PARRY or "Parry", COLORS.miss },
        { 1.4, outgoingArea, 21, SCHOOL_COLORS[8] },
        { 1.6, incomingArea, 301, COLORS.inDamage, true },
        { 1.9, outgoingArea, 412, COLORS.outWhite, true },
    }
    for _, s in ipairs(samples) do
        C_Timer.After(s[1], function()
            if M.enabled then
                isTest = true
                ShowText(s[2], s[3], s[4], s[5], s[6], s[7])
                isTest = false
            end
        end)
    end
end

-- The module's own "Move" checkbox: shows only this module's frames so they
-- can be dragged, without unlocking everything. Ends when the settings close.
function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

-- "Test all" in the settings plays the example numbers too.
function M:SetTest(on)
    if on then self:ShowTestNumbers() end
end

UC.perfFrames["combat text: events"] = events
UC:RegisterModule("CombatText", M)
