-- Ultimate Combat - whose hit is it? (used by the combat text)
-- UNIT_COMBAT reports every hit on your target and never says who dealt it, so
-- other players' hits are told apart from yours here. The rules (the same ones
-- FallenCombatText uses):
--   * the game's damage meter says "damage done" in the moment of each of YOUR
--     hits (and your group's); people outside your group never make it update.
--     Every hit except your pet's and your totems' must come with such an update.
--   * in a group the meter counts your party too, so physical hits must also
--     land on YOUR swing beat (your weapon speed, in step with your last swing).
--   * a hit of a school your class can't deal is never yours.
--   * a cast of yours explains the hit right after it; a proc follows your last
--     swing or cast closely; a DoT / bleed / channel ticks on its own beat;
--     your pet's hits follow its own casts or swing beat; Auto Shot / wand
--     hits fit the ranged weapon's timer.
--   * anything else is "maybe": it waits a moment for a late cast event, solo it
--     is confirmed by the meter, otherwise it is hidden.

local _, UC = ...

local H = {}
UC.HitOwner = H

local IsSecret = UC.IsSecret
local GetTime = GetTime

-- Tunables (seconds)
local PROC_WINDOW, GROUP_PROC_WINDOW = 0.35, 0.1
local SWING_FIT = 0.8
local NO_SWING_WAIT, LATE_CAST_MAX = 0.4, 0.35
local GATE_WAIT, WHITE_BACK = 0.25, 0.6
local BEAT_EARLY, BEAT_LATE, CHAIN_TOL, HASTE_ROOM = 0.15, 0.35, 0.12, 0.30
local DOT_BEAT_TOL = 0.6
local STICKY_GAP, STICKY_MAX = 2.6, 15
local DOT_GAP, DOT_MAX = 4.5, 32
local PET_WINDOW = 2.0
local REFLECT_WINDOW, REFLECT_AROUND = 0.35, 0.6
H.WHITE_BACK = WHITE_BACK
H.NO_SWING_WAIT = NO_SWING_WAIT

local function Safe(fn, ...)
    local ok, r = pcall(fn, ...)
    if not ok or IsSecret(r) then return false end
    return r and true or false
end

local function Grouped()
    return (IsInGroup and IsInGroup()) and true or false
end
H.Grouped = Grouped

local playerClass
local function Class()
    if not playerClass then
        local ok, _, cls = pcall(UnitClass, "player")
        if ok and cls and not IsSecret(cls) then playerClass = cls end
    end
    return playerClass
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
local S = {
    lastMH = 0, lastOH = 0, lastMine = 0, lastPetSwing = 0, lastRanged = 0,
    autoAttacking = false, autoRepeat = false, lastAutoRepeatCast = nil,
    lastCast = 0,       -- last damage cast of yours
    petCast = 0,        -- last cast of your pet
    channeling = false,
    lastIncoming = 0,
    why = nil,
}
local recentPhys = {}   -- times of recent physical hits on your target
local beat = {}         -- hand -> learned seconds between your swings
local speedCache = {}
local sources = {}      -- key -> { school, first, last, ticks, period, pend, dot }
local dotPeriod = {}    -- school -> learned tick period
local castTimes = {}    -- recent damage casts (for the DoT beat)
local lastAssign
local lastDotErr

function H.LastCast() return S.lastCast end
function H.Why() return S.why end

---------------------------------------------------------------------------
-- Damage meter gate
---------------------------------------------------------------------------
local meterTimes, meterSeen = {}, false
local gatePending, gateMisses, gateOffUntil = {}, 0, 0

local function MeterSawAround(t, back)
    back = back or 0.05
    for i = #meterTimes, 1, -1 do
        local m = meterTimes[i]
        if m >= t - back and m <= t + GATE_WAIT then return true end
        if m < t - back then break end
    end
    return false
end

local function GateActive()
    return meterSeen and GetTime() >= gateOffUntil
end

function H.GateStatus()
    if not meterSeen then return "off (no meter updates yet)" end
    if GetTime() < gateOffUntil then return "paused" end
    return "active"
end

-- run yes() if the meter confirms a hit made at time t, no() if it doesn't
local function MeterGate(t, back, yes, no)
    if not GateActive() or MeterSawAround(t, back) then yes() return end
    if GetTime() - t > GATE_WAIT then
        gateMisses = gateMisses + 1
        no()
        return
    end
    local p = { t = t, fn = yes }
    gatePending[#gatePending + 1] = p
    C_Timer.After(GATE_WAIT + 0.02, function()
        for i, q in ipairs(gatePending) do
            if q == p then
                table.remove(gatePending, i)
                gateMisses = gateMisses + 1
                -- many hidden in a row and the meter silent for a while: it may be
                -- off here, stop gating for a minute instead of hiding everything
                local last = meterTimes[#meterTimes] or 0
                if gateMisses >= 8 and GetTime() - last > 15 then
                    gateOffUntil, gateMisses = GetTime() + 60, 0
                end
                no()
                return
            end
        end
    end)
end

-- Did the meter report damage done right with a hit made at time t? Strangers
-- outside your group never cause an update, so alone this proves it was yours.
local function MeterConfirms(t, back)
    return GateActive() and MeterSawAround(t, back)
end
H.MeterConfirms = MeterConfirms

-- wait (at most GATE_WAIT) for the meter to confirm; false when it can't be used
local function MeterWait(t, back, yes, no)
    if not GateActive() then return false end
    if MeterSawAround(t, back) then yes() return true end
    local p = { t = t }
    p.fn = function() p.done = true; yes() end
    gatePending[#gatePending + 1] = p
    C_Timer.After(GATE_WAIT + 0.02, function()
        if p.done then return end
        for i, q in ipairs(gatePending) do
            if q == p then table.remove(gatePending, i) break end
        end
        no()
    end)
    return true
end

local function OnMeterUpdate(meterType)
    local dmgType = Enum and Enum.DamageMeterType and Enum.DamageMeterType.DamageDone or 0
    if IsSecret(meterType) or meterType ~= dmgType then return end
    local now = GetTime()
    meterSeen, gateMisses = true, 0
    if meterTimes[#meterTimes] ~= now then
        meterTimes[#meterTimes + 1] = now
        if #meterTimes > 40 then table.remove(meterTimes, 1) end
    end
    if #gatePending > 0 then
        local ready = gatePending
        gatePending = {}
        for _, p in ipairs(ready) do
            if now - p.t <= GATE_WAIT + 0.05 then pcall(p.fn) end
        end
    end
end

---------------------------------------------------------------------------
-- Swing beat
---------------------------------------------------------------------------
local function IsAutoAttacking()
    if S.autoAttacking then return true end
    local ok, cur = pcall(IsCurrentSpell, 6603) -- "Attack"
    return ok and not IsSecret(cur) and cur and true or false
end
H.IsAutoAttacking = IsAutoAttacking

local function IsAutoRepeating()
    if S.autoRepeat then return true end
    if GetTime() - (S.lastAutoRepeatCast or -100) < 4 then return true end
    local yes = false
    pcall(function()
        if not IsAutoRepeatSpell or not GetSpellInfo then return end
        for _, id in ipairs({ 75, 5019 }) do -- Auto Shot, Shoot (wand)
            local n = GetSpellInfo(id)
            n = (type(n) == "table") and n.name or n
            if n and IsAutoRepeatSpell(n) then yes = true end
        end
    end)
    return yes
end

-- Schools each class (with pets, totems and poisons) can deal. Bits: 1 physical,
-- 2 holy, 4 fire, 8 nature, 16 frost, 32 shadow, 64 arcane.
local CLASS_SCHOOLS = {
    WARRIOR = { 1 }, ROGUE = { 1, 8 }, HUNTER = { 1, 4, 8, 16, 64 },
    MAGE = { 4, 16, 64 }, WARLOCK = { 4, 32 }, PRIEST = { 2, 32 },
    PALADIN = { 1, 2 }, DRUID = { 1, 8, 64 }, SHAMAN = { 1, 4, 8, 16 },
}
local function HasBit(mask, b)
    if bit and bit.band then return bit.band(mask, b) ~= 0 end
    return math.floor(mask / b) % 2 == 1
end
local function SchoolImpossible(sch)
    if not sch or sch <= 1 then return false end
    local list = Class() and CLASS_SCHOOLS[Class()]
    if not list then return false end
    for _, b in ipairs(list) do
        if HasBit(sch, b) then return false end
    end
    return true
end

-- buffs that hit your attacker back, by class (school)
local CLASS_REFLECT = { SHAMAN = 8, DRUID = 8, PALADIN = 2, MAGE = 4 }

local function TooltipSpeed(slot)
    local speed
    pcall(function()
        if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return end
        local data = C_TooltipInfo.GetInventoryItem("player", slot)
        for _, line in ipairs(data and data.lines or {}) do
            local r = line.rightText
            if type(r) == "string" and not IsSecret(r) then
                local num = r:match("(%d+[%.,]%d%d)%s*$")
                if num then speed = tonumber((num:gsub(",", "."))) break end
            end
        end
    end)
    if speed and speed > 0.5 and speed < 6 then return speed end
    return nil
end

-- the game hides UnitAttackSpeed in combat: keep the last readable value, the
-- weapon tooltip's "Speed 2.60" is the fallback. exact = read just now.
local function SwingSpeeds()
    local ok, mh, oh = pcall(UnitAttackSpeed, "player")
    if ok and mh and not IsSecret(mh) then
        if oh and IsSecret(oh) then oh = nil end
        speedCache.mh, speedCache.oh, speedCache.from = mh, oh, "game"
        return mh, oh, true
    end
    if not speedCache.mh then
        speedCache.mh, speedCache.oh, speedCache.from = TooltipSpeed(16), TooltipSpeed(17), "tooltip"
    end
    return speedCache.mh, speedCache.oh, false
end

function H.SwingSpeedInfo()
    local mh, oh, exact = SwingSpeeds()
    if not mh then return "unknown" end
    return ("%.2f%s (%s)"):format(mh, oh and (" / %.2f"):format(oh) or "",
        exact and "read now" or ("kept from " .. tostring(speedCache.from)))
end

-- a hit at `now` continues a steady chain with period ~d (two earlier hits, each d apart)?
local function ChainAt(now, lo, hi)
    for i = #recentPhys, 1, -1 do
        local d = now - recentPhys[i]
        if d > hi then break end
        if d >= lo then
            for j = i - 1, 1, -1 do
                local d2 = recentPhys[i] - recentPhys[j]
                if d2 > d + CHAIN_TOL then break end
                if math.abs(d2 - d) <= CHAIN_TOL then return d end
            end
        end
    end
    return nil
end

-- is a hit at `now` your swing for this hand? remembers the learned beat
local function OnBeat(now, last, base, exact, hand)
    if last <= 0 then return true end                      -- auto attack just started: first swing
    local since = now - last
    local speed = exact and base or (beat[hand] or base)
    if since <= speed * 2.2 then                           -- beat known: expect last + speed
        if since >= speed - BEAT_EARLY and since <= speed + BEAT_LATE then
            if not exact and since >= base * (1 - HASTE_ROOM) and since <= base * 1.15 then
                beat[hand] = (beat[hand] or base) * 0.5 + since * 0.5
            end
            return true
        end
        if exact then return false end
        -- haste may have changed the beat: a steady chain at a new period
        local d = ChainAt(now, base * (1 - HASTE_ROOM), base + CHAIN_TOL)
        if d and math.abs(since - d) <= CHAIN_TOL then beat[hand] = d return true end
        return false
    end
    -- beat lost (fight start, stun...): a steady chain of hits at your speed
    local lo = exact and (base - BEAT_EARLY) or base * (1 - HASTE_ROOM)
    local d = ChainAt(now, lo, base + CHAIN_TOL)
    if d then
        if not exact then beat[hand] = d end
        return true
    end
    return false
end

local function SwingFits(now)
    if not IsAutoAttacking() then return false end
    local mh, oh, exact = SwingSpeeds()
    if not mh then return true end                         -- speed unknown: can't judge
    local strict = Grouped()
    recentPhys[#recentPhys + 1] = now
    if #recentPhys > 12 then table.remove(recentPhys, 1) end
    local fitsMH, fitsOH
    if strict then
        fitsMH = OnBeat(now, S.lastMH, mh, exact, "mh")
        fitsOH = oh and OnBeat(now, S.lastOH, oh, exact, "oh")
    else
        fitsMH = now - S.lastMH >= mh * SWING_FIT
        fitsOH = oh and now - S.lastOH >= oh * SWING_FIT
    end
    if fitsMH then
        lastAssign = { time = now, hand = "mh", prev = S.lastMH }
        S.lastMH = now
        return true
    end
    if fitsOH then
        lastAssign = { time = now, hand = "oh", prev = S.lastOH }
        S.lastOH = now
        return true
    end
    return false
end

-- same check without using up the swing slot
local function SwingWouldFit(now)
    if not IsAutoAttacking() then return false end
    local mh, oh, exact = SwingSpeeds()
    if not mh then return true end
    if Grouped() then
        local saved = { mh = beat.mh, oh = beat.oh }
        local r = OnBeat(now, S.lastMH, mh, exact, "mh") or (oh and OnBeat(now, S.lastOH, oh, exact, "oh")) or false
        beat.mh, beat.oh = saved.mh, saved.oh
        return r
    end
    return (now - S.lastMH >= mh * SWING_FIT) or (oh and now - S.lastOH >= oh * SWING_FIT) or false
end

-- an instant skill reported early was shown as a white swing: give the slot back
function H.UndoSwing(hitTime)
    if lastAssign and hitTime and math.abs(lastAssign.time - hitTime) < 0.06 then
        if lastAssign.hand == "mh" then S.lastMH = lastAssign.prev else S.lastOH = lastAssign.prev end
        lastAssign = nil
    end
end

local isHunter
local function IsHunter()
    if isHunter == nil then isHunter = (Class() == "HUNTER") end
    return isHunter
end

local function RangedSpeed()
    local ok, speed = pcall(UnitRangedDamage, "player")
    if not ok or not speed or IsSecret(speed) or speed <= 0 then speed = 2.0 end
    return speed
end
local function RangedWouldFit(now, physical)
    if not IsAutoRepeating() then return false end
    if IsHunter() and not physical then return false end
    return now - S.lastRanged >= RangedSpeed() * SWING_FIT
end
local function RangedFits(now, physical)
    if RangedWouldFit(now, physical) then S.lastRanged = now return true end
    return false
end

local function PetSwingFits(now)
    local ok, sp = pcall(UnitAttackSpeed, "pet")
    local exact = ok and sp and not IsSecret(sp)
    if not exact then sp = 2.0 end
    if OnBeat(now, S.lastPetSwing, sp, exact, "pet") then
        S.lastPetSwing = now
        return true
    end
    return false
end

local function PetEngaged()
    return Safe(UnitExists, "pet") and not Safe(UnitIsDead, "pet")
        and Safe(UnitExists, "pettarget") and Safe(UnitIsUnit, "pettarget", "target")
end

local function InFeralForm()
    if Class() ~= "DRUID" then return false end
    local f
    pcall(function()
        local id = GetShapeshiftFormID and GetShapeshiftFormID()
        if id and not IsSecret(id) then f = id end
    end)
    return f == 1 or f == 5 or f == 8
end

---------------------------------------------------------------------------
-- DoTs, bleeds, channels, totems
-- details of in combat still counts)
-- Debuffs that never tick (Judgements, Hammer of Justice, Stormstrike, Sunder
-- Armor, slows, curses, stuns...): never taken for a DoT, or a party member's hit
-- of that school would pass as your tick. First-rank spell IDs; the icon is the
-- same for every rank.
local NOT_DOT_SPELLS = {
    17364, 7386, 770, 16857, 12294, 1715, 8647, 1160, 6343, 8056, 2974, 5116, 3043, 1130,
    702, 1714, 1490, 704, 15258, 12579, 22959, 3409, 5760, 13218, 99, 21183, 20185, 20186,
    853, 1776, 1833, 408, 6770, 2094, 118, 5782, 8122, 122, 116, 120, 33876, 33878, 6136,
}
local notDotIcons
local function NotDotIcon(icon)
    if icon == nil or IsSecret(icon) then return false end
    if not notDotIcons then
        local set, any = {}, false
        for _, id in ipairs(NOT_DOT_SPELLS) do
            local ic = UC.GetSpellIcon(id)
            if ic and not IsSecret(ic) then set[tostring(ic)] = true; any = true end
        end
        if not any then return false end -- (icons not known yet: look again next time)
        notDotIcons = set
    end
    return notDotIcons[tostring(icon)] == true
end

-- Is one of YOUR damage-over-time debuffs on the target? An aura the client hides
-- the details of in combat still counts; one that is known not to tick doesn't.
local function HasMyDot()
    local found = false
    pcall(function()
        for i = 1, 40 do
            local d
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                d = C_UnitAuras.GetAuraDataByIndex("target", i, "HARMFUL|PLAYER")
            elseif UnitDebuff then
                d = UnitDebuff("target", i, "PLAYER")
            end
            if not d then break end
            if type(d) ~= "table" or not NotDotIcon(d.icon) then
                found = true
                break
            end
        end
    end)
    return found
end

local function DotPeriod(school)
    return dotPeriod[school or 1] or 3
end

-- how far off the beat of one of your recent casts is a tick at `now`? nil: no cast to judge by
local function DotPhaseError(now, school)
    local period = DotPeriod(school)
    local best
    for i = #castTimes, 1, -1 do
        local age = now - castTimes[i]
        if age > DOT_MAX + 28 then break end
        if age >= 0.5 then
            local r = age % period
            local err = math.min(r, period - r)
            if not best or err < best then best = err end
        end
    end
    return best
end

local function TrackDot(key, sch, now)
    if not sch then return end
    local src = sources[key]
    if src and src.dot and src.school == sch then
        local gap = now - src.last
        if not src.period and gap >= 1 and gap <= DOT_GAP then
            src.period = gap
            dotPeriod[sch] = math.floor(gap * 2 + 0.5) / 2   -- 2 / 2.5 / 3 s
        end
        src.last, src.ticks = now, math.max(src.ticks, 1) + 1
        return
    end
    sources[key] = { school = sch, first = now, last = now, ticks = 1, dot = true }
end

local function NewSource(sch, now)
    if not sch or sch == 1 then return end
    sources["s" .. sch] = { school = sch, first = now, last = now, ticks = 0 }
end

-- a physical bleed (Garrote, Rupture, Rend, Rake, Deep Wounds): plain physical
-- hits that fit no swing. A bleed already followed keeps its beat; otherwise one
-- of your debuffs on the target whose beat the hit lands on.
local function PhysDot(now, swingFits)
    if recentPhys[#recentPhys] ~= now then
        recentPhys[#recentPhys + 1] = now
        if #recentPhys > 12 then table.remove(recentPhys, 1) end
    end
    local src = sources.phys
    if src and src.dot then
        local gap = now - src.last
        if gap > DOT_GAP or now - src.first > DOT_MAX then
            sources.phys = nil
        else
            local period = src.period or DotPeriod(1)
            local k = math.max(1, math.floor(gap / period + 0.5))
            if gap >= 0.4 and math.abs(gap - k * period) <= 0.4 then return true end
        end
    end
    if swingFits then return nil end
    if not HasMyDot() then return nil end
    local err = DotPhaseError(now, 1)
    if err then return err <= DOT_BEAT_TOL or nil end
    -- beat unknown: alone the meter keeps strangers out; in a group the hit must
    -- follow another one a bleed period earlier
    if not Grouped() then return true end
    for i = #recentPhys, 1, -1 do
        local d = now - recentPhys[i]
        if math.abs(d - 2) <= 0.3 or math.abs(d - 2.5) <= 0.3 or math.abs(d - 3) <= 0.3 then return true end
        if d > 3.5 then break end
    end
    return nil
end

-- repeating non-physical hits of ONE skill (channels, ground effects, DoTs)
-- returns key (or nil), mine
local function TickSource(sch, now)
    if not sch or sch == 1 then return nil end
    local key = "s" .. sch
    local src = sources[key]
    if not src then return nil end
    local gap = now - (src.pend and src.pend.time or src.last)
    local gapMax = src.dot and DOT_GAP or STICKY_GAP
    local ageMax = src.dot and DOT_MAX or STICKY_MAX
    if gap > gapMax or now - src.first > ageMax then sources[key] = nil return nil end
    if gap < 0.4 then return nil end
    local period = src.period or (src.dot and DotPeriod(sch)) or nil
    if period then
        local k = math.max(1, math.floor(gap / period + 0.5))
        if math.abs(gap - k * period) > 0.4 then return nil end
    end
    local mine
    if src.ticks >= 1 then
        mine = true
        if src.dot and not src.period and gap >= 1 then src.period = gap end
        src.ticks = src.ticks + 1
        src.last = now
    elseif not Grouped() or S.channeling then
        mine = true
        src.ticks, src.period, src.last = 1, gap, now
    else
        -- in a group the first candidate could be anybody's: wait for a second
        -- hit at the same interval before trusting the skill
        if src.pend and math.abs(gap - src.pend.gap) <= 0.3 then
            mine = true
            src.ticks, src.period, src.last, src.pend = 1, gap, now, nil
        else
            src.pend = { time = now, gap = gap }
            mine = false
        end
    end
    return key, mine, src.dot
end

local function TotemDamage(sch)
    if sch and sch ~= 4 then return false end
    if Class() ~= "SHAMAN" or not GetTotemInfo then return false end
    local found = false
    pcall(function()
        for slot = 1, 4 do
            local have = GetTotemInfo(slot)
            if have and not IsSecret(have) then found = true return end
        end
    end)
    return found
end

local function RecentlyHitMe(now)
    return now >= S.lastIncoming and now - S.lastIncoming <= REFLECT_WINDOW
end
local function ReflectSchool(sch)
    local want = CLASS_REFLECT[Class() or ""]
    return want ~= nil and want == sch
end

---------------------------------------------------------------------------
-- Is it plausible that you deal damage at all right now?
---------------------------------------------------------------------------
function H.CouldBeMine()
    if Safe(IsMounted) or Safe(UnitOnTaxi, "player") or Safe(IsFlying) then return false, "mounted" end
    if Safe(UnitAffectingCombat, "player") then return true end
    if Safe(UnitExists, "pet") and Safe(UnitAffectingCombat, "pet") then return true end
    if GetTime() - S.lastCast <= 2 then return true end
    return false, "not in combat"
end

-- a dodged / parried / missed swing: yours?
function H.MissMine(now)
    if now - S.lastCast <= 0.5 then return true end
    if now - S.lastMine <= PROC_WINDOW then return true end
    return SwingFits(now)
end

---------------------------------------------------------------------------
-- Classify: "mine" or "maybe"
---------------------------------------------------------------------------
local function Classify(now, sch, hadCast, evidence, swingKnown)
    S.why = nil
    if hadCast then S.why = "cast" return "mine" end
    if evidence then S.why = "evidence" return "mine" end
    local grouped = Grouped()
    if grouped then
        -- a proc follows YOUR swing or skill; a hit let in as a proc must not let
        -- the next one in too
        local anchor = math.max(S.lastMH, S.lastOH, S.lastCast)
        if now - anchor <= GROUP_PROC_WINDOW then S.why = ("proc+%.2f"):format(now - anchor) return "mine" end
    elseif now - S.lastMine <= PROC_WINDOW then
        S.why = "proc" return "mine"
    end
    if sch == nil or sch == 1 then
        local prev = S.lastMH
        if swingKnown == nil then swingKnown = SwingFits(now) end
        if swingKnown then S.why = ("swing+%.2f"):format(prev > 0 and now - prev or 0) return "mine" end
    elseif HasMyDot() then
        local err = lastDotErr
        S.why = err and ("dot~%.2f"):format(err) or "dot"
        if not grouped then return "mine" end
        if err == nil or err <= DOT_BEAT_TOL then return "mine" end
    end
    return "maybe"
end

---------------------------------------------------------------------------
-- The pipeline for one hit on your target
--   now, sch  - when it landed and its school (nil = physical / unknown)
--   cb.claim()        -> hadCast, castName   (one of your casts explains this hit)
--   cb.lateCast(now)  -> ok, castName        (a cast event arrived just after the hit)
--   cb.show(kind, castName, late)            (show it; kind: cast auto dot pet totem tick reflect melee confirmed)
--   cb.hide(why)
---------------------------------------------------------------------------
function H.Hit(now, sch, cb)
    local physical = (sch == nil or sch == 1)
    if not physical and not IsAutoRepeating() and SchoolImpossible(sch) then
        cb.hide("your class can't deal this school")
        return
    end
    local hadCast, castName = cb.claim()
    local timerFit = RangedWouldFit(now, physical) or SwingWouldFit(now)
    local autoShot = (not hadCast) and RangedFits(now, physical)

    local physDot
    if physical and not hadCast and not autoShot then physDot = PhysDot(now, timerFit) end
    local dotThere, dotErr
    lastDotErr = nil
    if not hadCast and not autoShot and not physical then
        dotThere = HasMyDot()
        dotErr = dotThere and DotPhaseError(now, sch) or nil
        lastDotErr = dotErr
    end

    local swingKnown, petHit, tickKey, tickMine, tickDot, reflect, totem
    if not hadCast and not autoShot then
        if not physDot and Safe(UnitExists, "pet") then
            -- your own swing / proc comes first, then the pet
            if physical and now - S.lastMine > PROC_WINDOW then swingKnown = SwingFits(now) end
            local mineAlready = physical and (swingKnown or now - S.lastMine <= PROC_WINDOW)
            if not mineAlready then
                if now - S.petCast <= PET_WINDOW then
                    S.petCast = 0
                    petHit = true
                elseif physical and PetEngaged() and (not Grouped() or PetSwingFits(now)) then
                    petHit = true
                end
            end
        end
        if not petHit and not physical then
            tickKey, tickMine, tickDot = TickSource(sch, now)
            totem = TotemDamage(sch)
            if not tickMine and not totem and not dotThere and RecentlyHitMe(now) and ReflectSchool(sch) then
                reflect = true
            end
        end
    end

    local confirmedOnly, castTaken, castN
    local function PickKind()
        if hadCast or castTaken then return "cast" end
        if autoShot then return "auto" end
        if physDot then return "dot" end
        if petHit then return "pet" end
        if not physical then
            if tickKey and tickDot then return "dot" end
            if totem and not (dotThere and dotErr and dotErr <= 0.4) then return "totem" end
            if tickKey and tickMine then return "tick" end
            if reflect then return "reflect" end
            if dotThere then return "dot" end
        end
        if confirmedOnly then
            if physical then return "melee" end
            return "confirmed"
        end
        if not physical or (not IsAutoAttacking() and not InFeralForm()) then
            if HasMyDot() then return "dot" end
        end
        return "melee"
    end

    local show
    show = function(late, gated)
        local kind = PickKind()
        if not gated and kind ~= "pet" and kind ~= "totem" then
            MeterGate(now, physical and WHITE_BACK or nil,
                function() show(late, true) end,
                function() cb.hide("not in your damage meter - another player?") end)
            return
        end
        -- "melee" is only the last-resort guess: without auto attack it cannot be
        -- your white swing, unless an instant skill of yours reports its cast late
        if kind == "melee" and not IsAutoAttacking() and not confirmedOnly then
            if not late then
                C_Timer.After(NO_SWING_WAIT, function()
                    local ok, n = cb.lateCast(now)
                    if ok then castTaken, castN = true, n; show(true)
                    else cb.hide("no auto attack") end
                end)
            else
                cb.hide("no auto attack")
            end
            return
        end
        if kind ~= "pet" then S.lastMine = GetTime() end
        local t = GetTime()
        if kind == "cast" then
            NewSource(sch, t)
        elseif kind == "dot" and (sch or physical) then
            TrackDot(physical and "phys" or ("s" .. sch), sch or 1, t)
        end
        cb.show(kind, castN or castName, late)
    end

    local evidence = petHit or tickMine or reflect or totem or physDot
    if not autoShot and Classify(now, sch, hadCast, evidence, swingKnown) == "maybe" then
        -- alone, your meter says right away whether a white hit was yours
        if physical and not petHit and not Grouped() and MeterWait(now, WHITE_BACK,
            function() confirmedOnly = true; show(true) end,
            function() cb.hide("not in your damage meter - another player?") end) then
            return
        end
        -- give a late cast event a moment to arrive
        C_Timer.After(NO_SWING_WAIT, function()
            local ok, n = cb.lateCast(now)
            if ok then
                S.why = "late-cast"
                castTaken, castN = true, n
                show(true)
            elseif not physical and ReflectSchool(sch) and math.abs(S.lastIncoming - now) <= REFLECT_AROUND
                   and S.lastIncoming > 0 then
                S.why = "reflect"
                reflect = true
                show(true)
            elseif not Grouped() and MeterConfirms(now, physical and WHITE_BACK or nil) then
                S.why = "meter"
                confirmedOnly = true
                show(true)
            else
                cb.hide("not mine")
            end
        end)
        return
    end
    show(false)
end

---------------------------------------------------------------------------
-- Notes from the combat text
---------------------------------------------------------------------------
-- a cast of yours that can deal damage
function H.NoteCast(t, spellID)
    S.lastCast = t
    castTimes[#castTimes + 1] = t
    if #castTimes > 16 then table.remove(castTimes, 1) end
    if spellID == 75 or spellID == 5019 then S.lastAutoRepeatCast = t end
end

-- something hit YOU (a reflect buff answers it)
function H.NoteIncoming(t) S.lastIncoming = t end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_ENTER_COMBAT", "PLAYER_LEAVE_COMBAT", "PLAYER_REGEN_DISABLED",
    "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL", "PLAYER_EQUIPMENT_CHANGED",
    "DAMAGE_METER_COMBAT_SESSION_UPDATED" }) do
    pcall(f.RegisterEvent, f, ev)
end
pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_SUCCEEDED", "pet")
pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_CHANNEL_START", "player")
pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_CHANNEL_STOP", "player")
UC.perfFrames["combat text: whose hit"] = f
f:SetScript("OnEvent", function(_, event, a)
    if event == "DAMAGE_METER_COMBAT_SESSION_UPDATED" then
        OnMeterUpdate(a)
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- a new fight: your first swing starts the beat again
        S.lastMH, S.lastOH, S.lastPetSwing = 0, 0, 0
    elseif event == "PLAYER_ENTER_COMBAT" then
        local was = S.autoAttacking
        S.autoAttacking = true
        if not was then S.lastMH, S.lastOH = 0, 0; S.lastAutoRepeatCast = nil end
    elseif event == "PLAYER_LEAVE_COMBAT" then
        S.autoAttacking = false
    elseif event == "START_AUTOREPEAT_SPELL" then
        S.autoRepeat = true
        S.lastRanged = 0
    elseif event == "STOP_AUTOREPEAT_SPELL" then
        S.autoRepeat = false
        S.lastAutoRepeatCast = nil
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        speedCache.mh, speedCache.oh = nil, nil
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        S.petCast = GetTime()
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        S.channeling = true
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        S.channeling = false
    end
end)
