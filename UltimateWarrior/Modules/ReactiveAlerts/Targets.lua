local _, ns = ...
if ns.skip then return end
-- Ultimate Warrior - Reactive Alerts: the target.
-- Who the target is (also when the game hides it), which mobs are immune,
-- whether your debuffs are on it, and what became of your casts (missed,
-- dodged, immune).

local UC = UltimateCombat
local A = ns.Alerts
local M, ABILITIES, icons = A.M, A.ABILITIES, A.icons
local Dbg, RendLog = A.Dbg, A.RendLog

-- The id of the creature behind a GUID ("Creature-0-..-..-..-<id>-..").
local function NpcID(guid)
    if type(guid) ~= "string" then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
    return nil -- a player or something else: no creature id (must still return a value)
end

-- Who is the target? In combat the game may hide the target's GUID and name.
-- They are found in this order:
--   1. the target itself (works out of combat),
--   2. the target's nameplate: the nameplate of the mob you target is that
--      same mob, and its GUID/name may stay readable in combat,
--   3. the name on the target frame.
-- What is found is kept until the target changes. targetGen counts target
-- changes: when nothing is known about a mob, it still tells "same target".
local targetGen, cacheGUID, cacheName, cacheUnit, cacheVia = 0, nil, nil, nil, nil
local lastTry = -100
local targetChangedAt = -100

-- The nameplate unit ("nameplate3") that belongs to the current target.
local function NameplateOfTarget()
    -- The game knows which plate is the target's, even when it hides who it is.
    if C_NamePlate and C_NamePlate.GetNamePlateForUnit then
        local ok, tok = pcall(function()
            local plate = C_NamePlate.GetNamePlateForUnit("target")
            if not plate then return nil end
            return plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        end)
        if ok and type(tok) == "string" and not UC.IsSecret(tok) and tok:find("^nameplate") then
            cacheUnit = tok
            return tok
        end
    end
    if cacheUnit then
        local okS, same = pcall(UnitIsUnit, "target", cacheUnit)
        if okS and UC.Clean(same) == true then return cacheUnit end
        cacheUnit = nil
    end
    for i = 1, 40 do
        local u = "nameplate" .. i
        local okE, ex = pcall(UnitExists, u)
        if okE and UC.Clean(ex) then
            local okI, same = pcall(UnitIsUnit, "target", u)
            if okI and UC.Clean(same) == true then cacheUnit = u; return u end
        end
    end
end

local function CleanName(unit)
    local ok, n = pcall(UnitName, unit)
    n = ok and UC.Clean(n)
    if type(n) == "string" and n ~= "" then return n end
end

local function CleanGUID(unit)
    local ok, g = pcall(UnitGUID, unit)
    g = ok and UC.Clean(g)
    if type(g) == "string" and g ~= "" then return g end
end

local function TargetFrameName()
    local fs = _G.TargetFrameTextureFrameName or (_G.TargetFrame and _G.TargetFrame.name)
    if fs and fs.GetText then
        local ok, t = pcall(fs.GetText, fs)
        t = ok and UC.Clean(t)
        if type(t) == "string" and t ~= "" then return t end
    end
end

-- Something about the target became known that wasn't before: carry over what
-- was noted under the placeholder key (t<n>) and save immunity noted for this
-- selection.
local RememberImmune -- defined below
local function IdentityLearned(oldKey)
    for _, ab in ipairs(ABILITIES) do
        if ab.debuffTarget then
            local newKey = cacheGUID
            if newKey and newKey ~= oldKey then
                for _, tbl in ipairs({ "debuffUntil", "debuffStacks", "debuffSeen" }) do
                    local t = ab[tbl]
                    if t and t[oldKey] ~= nil and t[newKey] == nil then t[newKey] = t[oldKey] end
                    if t then t[oldKey] = nil end
                end
                if ab.lastCastKey == oldKey then ab.lastCastKey = newKey end
            end
            if ab.immuneGens and ab.immuneGens[targetGen] and M.db then
                RememberImmune(ab, cacheGUID, cacheName, true)
            end
        end
    end
end

local function RefreshTargetCache()
    if cacheGUID and cacheName then return end
    local now = GetTime()
    if now - lastTry < 0.2 then return end
    lastTry = now
    local oldKey = cacheGUID or ("t" .. targetGen)
    local hadGUID, hadName = cacheGUID, cacheName
    local g, n = CleanGUID("target"), CleanName("target")
    if g or n then cacheVia = cacheVia or "target" end
    if not (g and n) then
        local u = NameplateOfTarget()
        if u then
            local g2, n2 = CleanGUID(u), CleanName(u)
            if not g and g2 then g = g2; cacheVia = u end
            if not n and n2 then n = n2; cacheVia = cacheVia or u end
        end
    end
    if not n then
        local n3 = TargetFrameName()
        if n3 then n = n3; cacheVia = cacheVia or "target frame" end
    end
    if g and not cacheGUID then cacheGUID = g end
    if n and not cacheName then cacheName = n end
    if (cacheGUID and not hadGUID) or (cacheName and not hadName) then
        Dbg("identity of target #%d via %s: %s %s", targetGen, tostring(cacheVia),
              tostring(cacheName), tostring(cacheGUID))
        IdentityLearned(oldKey)
    end
end

function M:OnTargetChanged()
    targetGen = targetGen + 1
    cacheGUID, cacheName, cacheUnit, cacheVia = nil, nil, nil, nil
    lastTry = -100
    targetChangedAt = GetTime()
    RefreshTargetCache()
    if not (cacheGUID or cacheName) then
        Dbg("target changed (#%d): identity hidden (no target, nameplate or frame name readable)", targetGen)
    end
end

local function TargetGUID() RefreshTargetCache(); return cacheGUID end
local function TargetName() RefreshTargetCache(); return cacheName end
-- What "this target" is called in the per-target tables: its GUID, or - when
-- the game hides that - the number of this target selection.
-- A nameplate belongs to one mob for as long as it exists. The counter goes up
-- whenever a nameplate gets (or loses) its unit, so a new mob on the same
-- plate is a new key.
local plateSerial = {}
-- Which mob is on which plate, whenever the game let us read both at once (a
-- plate whose GUID is readable, or the target when both are known). Later,
-- when the GUID is hidden, the plate still tells who the mob is - so what was
-- noted under its GUID is found again.
local plateOwner = {}
function M:OnPlateEvent(unit, event)
    if type(unit) == "string" and unit:find("^nameplate") then
        plateSerial[unit] = (plateSerial[unit] or 0) + 1
        if event == "NAME_PLATE_UNIT_ADDED" then
            local g = CleanGUID(unit)
            if g then plateOwner["np:" .. unit .. ":" .. plateSerial[unit]] = g end
        end
    end
end
local function PlateKey()
    local u = NameplateOfTarget()
    if u then return "np:" .. u .. ":" .. (plateSerial[u] or 0) end
end
-- The mob's GUID: read from the target, else known from its nameplate.
local function EffectiveGUID()
    local g = TargetGUID()
    if g then return g end
    local pk = PlateKey()
    return pk and plateOwner[pk] or nil
end

-- What was noted under another key of the same mob moves to the better key.
local function Rekey(from, to)
    if not from or from == to then return end
    for _, ab in ipairs(ABILITIES) do
        if ab.debuffTarget then
            for _, tbl in ipairs({ "debuffUntil", "debuffStacks", "debuffSeen" }) do
                local t = ab[tbl]
                if t and t[from] ~= nil then
                    if t[to] == nil then t[to] = t[from] end
                    t[from] = nil
                end
            end
            if ab.lastCastKey == from then ab.lastCastKey = to end
        end
    end
end

local lastLoggedKey
local keyGen, keyNow
local function TargetKey()
    local guid = TargetGUID()
    local pk = PlateKey()
    if guid and pk and plateOwner[pk] ~= guid then
        plateOwner[pk] = guid -- remember who is on this plate
        Rekey(pk, guid)
    end
    local owner = (not guid) and pk and plateOwner[pk] or nil
    local key = guid or owner or pk or ("t" .. targetGen)
    if keyGen == targetGen and keyNow ~= key then Rekey(keyNow, key) end
    if not key:find("^t%d") then Rekey("t" .. targetGen, key) end
    keyGen, keyNow = targetGen, key
    -- /uw immune: say which key the debuffs of this target are filed under,
    -- and what is already known about it (once per change of key).
    if M.debugImmune and key ~= lastLoggedKey then
        lastLoggedKey = key
        local now = GetTime()
        local known = {}
        for _, ab in ipairs(ABILITIES) do
            local u = ab.debuffUntil and ab.debuffUntil[key]
            if u and u > now then
                local st = ab.debuffStacks and ab.debuffStacks[key]
                known[#known + 1] = string.format("%s %ds%s", ab.key, math.ceil(u - now),
                    (st and st > 1) and (" x" .. st) or "")
            end
        end
        Dbg("KEY #%d = %s  [%s - %s]  known on it: %s", targetGen, key,
            guid and "unique GUID: this mob is told apart"
                or owner and "GUID hidden now, but known from its nameplate: this mob is told apart"
                or pk and "no GUID, but its own nameplate: this mob is told apart while its nameplate stays"
                or "NO GUID, NO NAMEPLATE: only this target selection, forgotten when you switch",
            (cacheVia or "nothing readable") .. (cacheUnit and (", plate " .. cacheUnit) or ""), #known > 0 and table.concat(known, ", ") or "nothing")
    end
    return key
end

-- Right after switching target, who the mob is (and so what is on it) may not
-- be known yet: hold the debuff reminders back for a moment instead of
-- flashing them.
local IDENTITY_WAIT = 0.5
local function IdentityPending(now)
    return now - targetChangedAt < IDENTITY_WAIT and not cacheGUID
end

-- Creature types that can't bleed, by name for clients that don't give the id.
local IMMUNE_TYPE_NAMES = { elemental = true, mechanical = true, totem = true,
                            elementar = true, mechanisch = true }

local function TargetCreatureType()
    local ok, name, id = pcall(UnitCreatureType, "target")
    if not ok then return nil end
    return UC.Clean(name), UC.Clean(id)
end

local function TargetImmuneByType(ab)
    if not ab.immuneTypeIDs then return false end
    local name, id = TargetCreatureType()
    if id and ab.immuneTypeIDs[id] then return true end
    return type(name) == "string" and IMMUNE_TYPE_NAMES[name:lower()] or false
end

-- Is this target one the ability can't affect (it said "Immune" before)?
-- Known by the creature id, by the exact mob (GUID) and by its name - the
-- game may hide the GUID in combat, the name is the fallback.
local function TargetImmune(ab)
    if TargetImmuneByType(ab) then return true end
    if ab.immuneGens and ab.immuneGens[targetGen] then return true end -- this very target
    local guid = EffectiveGUID()
    local pk = PlateKey()
    if pk and ab.immuneGUID and ab.immuneGUID[pk] then return true end -- this mob, by its nameplate
    if guid then
        if ab.immuneGUID and ab.immuneGUID[guid] then return true end
        local id = NpcID(guid)
        local list = M.db.immune and M.db.immune[ab.key]
        if id and list and list[id] == true then return true end
    end
    local name = TargetName()
    local names = M.db.immuneNames and M.db.immuneNames[ab.key]
    return name ~= nil and names ~= nil and names[name] == true
end

function RememberImmune(ab, guid, name, quiet)
    M.db.immune = M.db.immune or {}
    M.db.immuneNames = M.db.immuneNames or {}
    local id
    -- This target selection, even if nothing else is known about the mob.
    ab.immuneGens = ab.immuneGens or {}
    ab.immuneGens[targetGen] = true
    do
        local pk = PlateKey()
        if pk then ab.immuneGUID = ab.immuneGUID or {}; ab.immuneGUID[pk] = true end
    end
    if guid then
        ab.immuneGUID = ab.immuneGUID or {}
        ab.immuneGUID[guid] = true
        id = NpcID(guid)
        if id then
            M.db.immune[ab.key] = M.db.immune[ab.key] or {}
            M.db.immune[ab.key][id] = true
        end
    end
    if name then
        M.db.immuneNames[ab.key] = M.db.immuneNames[ab.key] or {}
        M.db.immuneNames[ab.key][name] = true
    end
    if not quiet then
        Dbg("REMEMBERED %s: %s npc=%s guid=%s%s", ab.key, tostring(name), tostring(id), tostring(guid),
            (guid or name) and "" or "  (mob identity hidden: only until you change target)")
    end
end

-- Is this the target the ability was last cast on?
local function SameTarget(guid, name, lastGUID, lastName, gen, lastGen)
    if guid and lastGUID then return guid == lastGUID end
    if name and lastName then return name == lastName end
    return gen ~= nil and gen == lastGen
end

-- Does the target have your debuff? true / false, or nil when the game hides
-- it (then your own cast times are used).
local DEBUFF_GRACE = 1 -- seconds after your cast the aura may not show yet
-- Area abilities (Thunder Clap, Demoralizing Shout) only matter close by.
-- True when the game says the target is out of that range.
local function InGroupOrInstance()
    local g = IsInGroup and UC.Clean(IsInGroup())
    if g then return true end
    if IsInInstance then
        local ok, inst = pcall(IsInInstance)
        if ok and UC.Clean(inst) then return true end
    end
    return false
end

-- CheckInteractDistance is restricted by the game in combat, in groups and in
-- instances: calling it there makes the game print "blocked an action" (pcall
-- doesn't stop that message). So it is only used when the addon can tell it is
-- safe: out of combat, solo, outside instances, and the game hasn't blocked
-- anything yet. Otherwise the distance is "unknown" (never "too far").
local function CanCheckDistance()
    if M.rangeBlocked or not CheckInteractDistance then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    if UC.Clean(UnitAffectingCombat("player")) ~= false then return false end -- in combat or hidden
    if InGroupOrInstance() then return false end
    return true
end

-- True when the game says the target is out of that range (false = in range
-- or unknown).
local function TargetFar()
    if not CanCheckDistance() then return false end
    local ok, near = pcall(CheckInteractDistance, "target", 3)
    near = ok and UC.Clean(near)
    return near == false
end

-- A melee ability the player knows: the range of a mob is read from it (spell
-- range checks aren't restricted), as "close to me" for the area scan.
local function MeleeProbeSpell()
    for _, key in ipairs({ "rend", "sunder", "overpower", "bloodthirst", "mortalstrike" }) do
        for _, f in ipairs(icons) do
            local ab = f.ability
            if ab.key == key and ab.learned and ab.name then return ab.name end
        end
    end
end

local function UnitInMeleeRange(unit, spell)
    if not spell then return nil end
    local r
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, v = pcall(C_Spell.IsSpellInRange, spell, unit)
        if ok then r = v end
    elseif IsSpellInRange then
        local ok, v = pcall(IsSpellInRange, spell, unit)
        if ok then r = v end
    end
    r = UC.Clean(r)
    if r == nil then return nil end
    return r == true or r == 1
end

local function TargetHasDebuff(ab, now)
    local guid = TargetKey()
    ab.debuffUntil = ab.debuffUntil or {}
    ab.debuffStacks = ab.debuffStacks or {}
    ab.debuffSeen = ab.debuffSeen or {}
    local max = ab.maxStacks
    -- Spell IDs that count as this debuff. Built once and again only when
    -- the spellbook was read anew (ResolveSpells makes a new allIDs list).
    if not ab.debuffIDSet or ab.debuffIDSetFor ~= ab.allIDs then
        local set = {}
        for _, id in ipairs(ab.debuffIDs or {}) do set[id] = true end
        for _, id in ipairs(ab.allIDs or {}) do set[id] = true end
        ab.debuffIDSet, ab.debuffIDSetFor = set, ab.allIDs
    end
    local ids = ab.debuffIDSet
    local lname = ab.name and ab.name:lower()

    local function Matches(aura)
        if type(aura) ~= "table" or UC.IsSecret(aura) then return false end
        local id, n = UC.Clean(aura.spellId), UC.Clean(aura.name)
        return (id and ids[id]) or (lname and n and n:lower() == lname) or false
    end

    -- Read the debuffs of one unit: "found" / "absent" / "hidden".
    local function Scan(unit)
        if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return "hidden" end
        for i = 1, 40 do
            -- "PLAYER": only debuffs you applied yourself (Rend). The others
            -- count from every caster.
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i,
                                ab.anyCaster and "HARMFUL" or "HARMFUL|PLAYER")
            if not ok or UC.IsSecret(a) then return "hidden" end
            if a == nil then return "absent" end
            if Matches(a) then return "found", a end
        end
        return "absent"
    end

    local state, aura = Scan("target")
    if state == "hidden" then
        -- The target's own list is hidden: the nameplate of the same mob may not be.
        local u = NameplateOfTarget()
        if u then
            local st2, a2 = Scan(u)
            if st2 ~= "hidden" then state, aura = st2, a2 end
        end
    end
    ab.listState = state

    if state == "found" then
        local duration, expires = UC.Clean(aura.duration), UC.Clean(aura.expirationTime)
        if duration and duration > 0 then ab.debuffDuration = duration end
        if guid then ab.debuffUntil[guid] = (expires and expires > 0) and expires or (now + (ab.debuffDuration or 15)) end
        local stacks = UC.Clean(aura.applications)
        if not stacks or stacks < 1 then stacks = 1 end
        if guid then ab.debuffStacks[guid] = stacks; ab.debuffSeen[guid] = true end
        ab.shownStacks = stacks
        -- Renew it a few seconds before it runs out.
        local left = guid and ab.debuffUntil[guid] and (ab.debuffUntil[guid] - now)
        if ab.refreshBefore and left and left <= ab.refreshBefore then return false end
        return (not max) or stacks >= max
    elseif state == "absent" then
        -- Just cast: the aura can take a moment to appear.
        if guid and ab.lastCastKey == guid and ab.lastCastAt and now - ab.lastCastAt < DEBUFF_GRACE
           and ab.debuffUntil[guid] and now < ab.debuffUntil[guid] then -- (not if the cast missed)
            ab.shownStacks = guid and ab.debuffStacks[guid] or 0
            return (not max) or (ab.shownStacks or 0) >= max
        end
        -- An empty list may only mean the game hides the debuffs in combat:
        -- if your own cast says it is still on, believe that.
        -- But once the list has shown your debuff on this target, it is
        -- readable, and its disappearing means the debuff really ended.
        -- In a group or an instance the game can hand back an empty list for a
        -- mob that does have the debuff, so there an empty list never ends it.
        local tracked = guid ~= nil and ab.debuffUntil[guid] ~= nil and now < ab.debuffUntil[guid]
                        and (InGroupOrInstance() or not ab.debuffSeen[guid])
        if not tracked then
            if guid then ab.debuffUntil[guid], ab.debuffStacks[guid], ab.debuffSeen[guid] = nil, nil, nil end
            ab.shownStacks = 0
            if ab.key == "rend" and ab.dbgState ~= "absent-no" then
                ab.dbgState = "absent-no"; Dbg("rend: not on target (list readable=%s)", tostring(state))
            end
            return false
        end
    end
    -- Hidden (or empty list): trust your own cast times (and count Sunder
    -- Armors you cast).
    local on = guid ~= nil and ab.debuffUntil[guid] ~= nil and now < ab.debuffUntil[guid]
    if ab.key == "rend" then
        local st = state .. (on and "-on" or "-off")
        if ab.dbgState ~= st then
            ab.dbgState = st
            Dbg("rend: aura list %s, own tracking says %s (key %s)", state, on and "ON" or "off", tostring(guid))
        end
    end
    local stacks = on and ab.debuffStacks[guid] or 0
    ab.shownStacks = stacks
    if on and ab.refreshBefore and ab.debuffUntil[guid] - now <= ab.refreshBefore then return false end
    return on and ((not max) or stacks >= max)
end

-- How long the debuff of the rank you just cast lasts: the rank table, else
-- the "... over 12 sec" in the spell's own text, else the ability's default.
local function DebuffDuration(ab, spellID)
    if ab.durations and ab.durations[spellID] then return ab.durations[spellID] end
    local text
    if C_Spell and C_Spell.GetSpellDescription then
        local ok, t = pcall(C_Spell.GetSpellDescription, spellID)
        text = ok and t
    elseif GetSpellDescription then
        local ok, t = pcall(GetSpellDescription, spellID)
        text = ok and t
    end
    text = UC.Clean(text)
    if type(text) == "string" then
        local n = tonumber(text:match("(%d+)%s*[sS]"))
        if n and n >= 3 and n <= 60 then return n end
    end
    return ab.debuffDuration or 15
end

-- Misses and "Immune" are reported by UNIT_COMBAT, and it is not certain
-- whether that arrives before or after the game tells us about the cast. So
-- the last few of them are kept, and a cast looks back at them while an event
-- looks at the last cast: whichever comes second pairs them up.
local MISS_ACTIONS = { DODGE = true, PARRY = true, MISS = true }
local recentEvents = {}
local AFTER_MISS, AFTER_IMMUNE, BEFORE_CAST = 0.4, 1.5, 0.3

local function PushEvent(action, now)
    for i = #recentEvents, 1, -1 do
        if now - recentEvents[i].t > 3 then table.remove(recentEvents, i) end
    end
    local ev = { t = now, a = action, gen = targetGen }
    recentEvents[#recentEvents + 1] = ev
    return ev
end

-- The cast really missed: the timer goes back to what it was before the cast.
local function ApplyMiss(ab, action, key)
    local b = ab.castBackup
    if b and b.key == key then
        ab.debuffUntil[key], ab.debuffStacks[key] = b.until_, b.stacks
        Dbg("%s: %s -> not applied, icon comes back", ab.key, action)
        if ab.key == "rend" then
            RendLog("|cffffd100Rend|r  |cffff5555" .. tostring(action) .. "|r on the target right after your cast -> timer removed")
        end
    end
end

-- "Immune": the target is remembered as immune to this ability.
local function ApplyImmune(ab, guid, name, key)
    RememberImmune(ab, guid, name)
    if ab.debuffUntil then ab.debuffUntil[key] = nil end
    if ab.debuffStacks then ab.debuffStacks[key] = nil end
    Dbg("%s: Immune -> icon hidden for this mob", ab.key)
end

-- Apply a result once it is known to belong to YOUR cast.
local function ApplyResult(ab, r)
    if r.action == "IMMUNE" then
        ApplyImmune(ab, r.guid, r.name, r.key)
    else
        ApplyMiss(ab, r.action, r.key)
    end
end

-- The cast `ab` did on this target selection was immune / missed.
local function CastResult(ab, action)
    local r = { action = action, key = TargetKey() }
    if action == "IMMUNE" then
        r.guid, r.name = EffectiveGUID(), TargetName()
    elseif ab.debuffSeen and ab.debuffSeen[r.key] then
        -- Once the debuff list has really shown this debuff on this mob, the
        -- list tells the truth by itself; only when it never has (hidden, or
        -- empty because hidden) do the miss events matter.
        return
    end
    if InGroupOrInstance() then
        -- In a group the game's "target dodged / missed / immune" can be
        -- somebody else's attack. Only believe it when the game's own message
        -- "Your <spell> missed / was dodged / failed. X is immune." confirms
        -- it (see OnChatMessage). An "Immune" is remembered for that kind of
        -- mob from then on, so another player's immune hit must never count.
        local now = GetTime()
        if ab.selfMissAt and now - ab.selfMissAt <= 0.7 then
            ApplyResult(ab, r)
        else
            r.t = now
            ab.pendingMiss = r
            if ab.key == "rend" then
                RendLog("|cffffd100Rend|r  the game reported " .. tostring(action) .. " on the target after your cast, in a group: waiting for your own message before believing it")
            end
        end
        return
    end
    ApplyResult(ab, r)
end

-- Overpower's trigger is a dodge of YOUR attack. UNIT_COMBAT on "target" reports
-- every dodge of the target, also of other players' attacks, and WoW Forever
-- (Midnight engine) gives addons no combat log, so the game never says whose
-- attack it was. In a group a dodge therefore counts when it comes right
-- together with one of YOUR attacks (an attack ability you used, e.g. Heroic
-- Strike, Slam, Bloodthirst, Cleave), or when the game's own message about
-- your attack confirms it ("You attack. X dodges." / "Your <spell> was dodged
-- by X." - only where the game still sends those messages).
-- Dodges of your plain auto-attack swings can't be told apart from other
-- players' dodges there; Blizzard's glow on the Overpower button still counts.
local SELF_DODGE_WINDOW = 0.7
-- The game reports your attack and its result (dodge) at the same moment, so
-- the window is kept very short: with a wider one, in busy fights (raids,
-- battlegrounds) other players' dodges kept landing next to your casts.
local OWN_ATTACK_BEFORE, OWN_ATTACK_AFTER = 0.1, 0.1
local selfDodgeAt -- last time the game said one of YOUR attacks was dodged
-- "On whom" is the target's key (TargetKey): its GUID, or - where the game
-- hides GUIDs, as in dungeons - its nameplate or this target selection.
local lastOwnAttackAt, lastOwnAttackGUID -- your last attack ability, and on whom
local lastOwnAttackGen -- and during which target selection

-- Is what was noted about key/gen about your current target? The key can change
-- while you keep the same target: right after a switch only the selection is
-- known, then its nameplate, then maybe its GUID, and a nameplate that comes
-- and goes counts as a new one. As long as you didn't switch, it is the same.
local function StillTarget(key, gen)
    return (gen ~= nil and gen == targetGen) or (key ~= nil and key == TargetKey())
end
local selfDodgePatterns

local function SelfDodgePatterns()
    if selfDodgePatterns then return selfDodgePatterns end
    selfDodgePatterns = {}
    local formats = { _G.VSDODGESELFOTHER, _G.SPELLDODGEDSELFOTHER,
                      "You attack. %s dodges.", "Your %s was dodged by %s." }
    for _, fmt in ipairs(formats) do
        if type(fmt) == "string" and fmt ~= "" then
            -- "%s" and "%1$s" are the names; everything else is literal text.
            local p = (fmt:gsub("%%%d?%$?s", "\001"))
            p = (p:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
            p = (p:gsub("\001", ".+"))
            selfDodgePatterns[#selfDodgePatterns + 1] = "^" .. p .. "$"
        end
    end
    return selfDodgePatterns
end

local function IsSelfDodgeMessage(msg)
    local text = msg:gsub("%s+$", "")
    for _, p in ipairs(SelfDodgePatterns()) do
        if text:find(p) then return true end
    end
    return false
end

-- The dodge was yours: Overpower's trigger starts (target remembered by GUID).
local function StartDodgeProc(ab, now, guid)
    ab.procUntil = now + ab.procWindow
    ab.procGUID, ab.procGen = guid, targetGen
end

-- A dodge in a group waited for proof that it was yours: here it is.
local function ConfirmPendingDodges(now, window, why)
    for _, f in ipairs(icons) do
        local ab = f.ability
        local pnd = ab.pendingDodge
        if pnd then
            ab.pendingDodge = nil
            if now - pnd.t <= window and StillTarget(pnd.guid, pnd.gen) then
                StartDodgeProc(ab, now, pnd.guid)
                if M.debugOverpower then
                    A.OverpowerLog(string.format("%s (%d ms after the dodge) -> trigger",
                        why, math.floor((now - pnd.t) * 1000 + 0.5)))
                end
            end
        end
    end
end

-- Was the spell you just cast an attack on an enemy (not a shout, a stance,
-- a buff)? Unknown counts as an attack.
local function IsAttackSpell(spellID)
    if C_Spell and C_Spell.IsSpellHarmful then
        local ok, harmful = pcall(C_Spell.IsSpellHarmful, spellID)
        if ok and UC.Clean(harmful) == false then return false end
    end
    return true
end

-- "Your Rend missed X." / "... was dodged by X." / "X resists your Rend.": the
-- game's own message about YOUR spell. (No numbers in it: damage lines have them.)
function M:OnChatMessage(msg)
    if type(msg) ~= "string" or UC.IsSecret(msg) then return end
    local now = GetTime()
    if IsSelfDodgeMessage(msg) then
        selfDodgeAt = now
        ConfirmPendingDodges(now, SELF_DODGE_WINDOW, "the game's message: your attack was dodged")
    end
    if msg:find("%d") then return end
    local low = msg:lower()
    for _, f in ipairs(icons) do
        local ab = f.ability
        if ab.debuffTarget then
            local hit = false
            local names = {}
            for _, n in ipairs(ab.names or {}) do names[#names + 1] = n end
            local gn = ab.id and UC.GetSpellName(ab.id)
            if gn then names[#names + 1] = gn end
            for _, n in ipairs(names) do
                if low:find(n:lower(), 1, true) then hit = true end
            end
            if hit then
                ab.selfMissAt = now
                if ab.key == "rend" then RendLog("|cffffd100Rend|r  your own message: " .. msg) end
                local pnd = ab.pendingMiss
                if pnd and now - pnd.t <= 0.7 then
                    ab.pendingMiss = nil
                    if pnd.key == TargetKey() then ApplyResult(ab, pnd) end
                end
            end
        end
    end
end

-- Area abilities hit every mob around you, not only the target: note them
-- through their nameplates.
local function MarkNearbyMobs(ab, untilTime)
    -- Only when the player wants this alert at all.
    if not (M.db and M.db.show and M.db.show[ab.key]) then return end
    local useInteract = CanCheckDistance()
    local probe = not useInteract and MeleeProbeSpell() or nil
    if not useInteract and not probe then return end
    local tp = NameplateOfTarget()
    local n = 0
    for i = 1, 40 do
        local u = "nameplate" .. i
        local okE, ex = pcall(UnitExists, u)
        if okE and UC.Clean(ex) and u ~= tp then
            local g = CleanGUID(u)
            local okA, atk = pcall(UnitCanAttack, "player", u)
            local okD, dead = pcall(UnitIsDead, u)
            local okN, near = true, nil
            if useInteract then
                okN, near = pcall(CheckInteractDistance, u, 3)
                near = okN and UC.Clean(near) or nil
            else
                near = UnitInMeleeRange(u, probe)
            end
            if g and g ~= cacheGUID and okA and UC.Clean(atk) == true and not (okD and UC.Clean(dead) == true)
               and okN and near == true then
                ab.debuffUntil[g], ab.debuffStacks[g], ab.debuffSeen[g] = untilTime, 1, nil
                n = n + 1
            end
        end
    end
    if n > 0 then Dbg("%s also hit %d other mob(s) around you", ab.key, n) end
end

-- You cast a spell: if it's a tracked buff, it's on you for its full duration.
function M:OnSpellCast(spellID)
    local rawID = spellID
    spellID = UC.Clean(spellID)
    local hasTarget = UC.Clean(UnitExists("target"))
    local attack = spellID and IsAttackSpell(spellID)
    if M.debugOverpower and A.OverpowerLog then
        -- Every cast of yours: shows whether the game lets the addon see it.
        local name = spellID and UC.GetSpellName(spellID)
        A.OverpowerLog(string.format("your cast: %s (id %s)  |  target: %s  |  counts as attack: %s",
            tostring(name or "?"), spellID and tostring(spellID) or (UC.IsSecret(rawID) and "hidden" or "none"),
            hasTarget and "yes" or (hasTarget == nil and "hidden" or "no"),
            attack and "yes" or "no"))
    end
    if not spellID then return end
    -- One of your attacks (Overpower in a group: see above).
    if hasTarget and attack then
        local now = GetTime()
        lastOwnAttackAt, lastOwnAttackGUID, lastOwnAttackGen = now, TargetKey(), targetGen
        ConfirmPendingDodges(now, OWN_ATTACK_AFTER, "the dodge came with your own attack")
    end
    for _, f in ipairs(icons) do
        local ab = f.ability
        if ab.debuffTarget then
            local mine = false
            for _, id in ipairs(ab.allIDs or { ab.id }) do if id == spellID then mine = true end end
            for _, id in ipairs(ab.debuffIDs or {}) do if id == spellID then mine = true end end
            if not mine and ab.name then
                -- Also by name: the game's spell IDs may differ from the list.
                local n = UC.GetSpellName(spellID)
                mine = n ~= nil and n:lower() == ab.name:lower()
            end
            if mine then
                local now = GetTime()
                local guid, name = EffectiveGUID(), TargetName()
                ab.lastCastAt, ab.lastCastGUID, ab.lastCastName = now, guid, name
                ab.lastCastGen = targetGen
                local key = TargetKey()
                ab.lastCastKey = key
                if ab.key == "rend" then
                    RendLog("|cffffd100Rend|r  you cast Rend on " .. tostring(name or "?") .. " (tracked by " .. (key:find("^np:") and "nameplate" or (key:find("^t%d") and "target only" or "GUID")) .. ")")
                end
                if ab.key == "rend" then
                    local ctype, cid = TargetCreatureType()
                    Dbg("cast %s (id %s) on %s guid=%s npc=%s type=%s/%s", ab.key, tostring(spellID),
                        tostring(name), tostring(guid), tostring(NpcID(guid)),
                        tostring(ctype), tostring(cid))
                end
                ab.debuffUntil = ab.debuffUntil or {}
                ab.debuffStacks = ab.debuffStacks or {}
                ab.debuffSeen = ab.debuffSeen or {}
                do
                    local live = ab.debuffUntil[key] and now < ab.debuffUntil[key]
                    -- What it was before, in case this cast turns out to have missed.
                    ab.castBackup = { key = key, until_ = ab.debuffUntil[key], stacks = ab.debuffStacks[key] }
                    local n = (live and ab.debuffStacks[key] or 0) + 1
                    if ab.maxStacks and n > ab.maxStacks then n = ab.maxStacks end
                    ab.debuffStacks[key] = n
                    ab.debuffUntil[key] = now + DebuffDuration(ab, spellID)
                    if ab.key == "rend" then Dbg("rend lasts %ds (rank id %s)", DebuffDuration(ab, spellID), tostring(spellID)) end
                    if ab.aoe then MarkNearbyMobs(ab, ab.debuffUntil[key]) end
                end
                -- A miss / "Immune" reported a moment BEFORE the cast.
                ab.castResolved = false
                for _, ev in ipairs(recentEvents) do
                    if not ev.taken and ev.gen == targetGen and now - ev.t <= BEFORE_CAST
                       and not ab.castResolved then
                        ev.taken = true -- one event belongs to one cast
                        ab.castResolved = true
                        CastResult(ab, ev.a)
                    end
                end
            end
        end
        if ab.proc and ab.procUntil then
            for _, id in ipairs(ab.allIDs or { ab.id }) do
                if id == spellID then ab.procUntil = nil end
            end
        end
        if ab.window and ab.cooldown then
            for _, id in ipairs(ab.allIDs or { ab.id }) do
                if id == spellID then f.vrCooldownUntil = GetTime() + M:FullCooldown(ab) end
            end
        end
        -- Our own cooldown timer, for when the game doesn't tell us the cooldown.
        if ab.cooldown and not ab.window then
            for _, id in ipairs(ab.allIDs or { ab.id }) do
                if id == spellID then ab.cdUntil = GetTime() + M:FullCooldown(ab) end
            end
        end
        if ab.buff then
            for _, id in ipairs(ab.allBuffIDs or ab.buffIDs) do
                if id == spellID then
                    ab.buffExpires = GetTime() + M:BuffDuration(ab)
                    return
                end
            end
        end
    end
end

-- Did you block, dodge or parry (Revenge's trigger)? A full block comes as
-- BLOCK, but with a shield most blocks are partial: then the game reports a
-- hit (WOUND) and marks the block only in the flag (BLOCK, BLOCK_REDUCED...).
-- Before, only full blocks counted, so Revenge outside Defensive Stance
-- showed after dodges and parries but missed most blocks.
local function IsAvoid(action, flag)
    if action == "DODGE" or action == "PARRY" then return true end
    if type(action) == "string" and action:find("BLOCK", 1, true) then return true end
    if type(flag) == "string" and flag:find("BLOCK", 1, true) then return true end
    return false
end

-- Triggers seen by the addon itself (used while in the wrong stance).
function M:OnUnitCombat(unit, action, flag, amount)
    action, flag = UC.Clean(action), UC.Clean(flag)
    if M.debugRevenge and unit == "player" then
        UC:Print(string.format("|cffffd100Revenge|r  hit on you: %s  flag: %s  amount: %s  =>  %s",
            tostring(action or "hidden"), tostring(flag or "-"), tostring(UC.Clean(amount) or "?"),
            IsAvoid(action, flag) and "|cff00ff00trigger|r" or "no trigger"))
    end
    if M.debugOverpower and unit == "target" and not action and A.OverpowerLog then
        -- The game hid what happened to your target (dodge or not).
        local now = GetTime()
        if not M.opHiddenAt or now - M.opHiddenAt > 2 then
            M.opHiddenAt = now
            A.OverpowerLog("target event: the game hides what it was")
        end
    end
    if not action then return end
    local now = GetTime()
    -- Your cast was dodged / parried / missed / immune. The ability cast most
    -- recently is the one it belongs to.
    if unit == "target" and (MISS_ACTIONS[action] or action == "IMMUNE") then
        local ev = PushEvent(action, now)
        Dbg("target event: %s", action)
        local best
        local window = (action == "IMMUNE") and AFTER_IMMUNE or AFTER_MISS
        for _, f in ipairs(icons) do
            local ab = f.ability
            if ab.debuffTarget and ab.lastCastAt and not ab.castResolved
               and ab.lastCastGen == targetGen and now - ab.lastCastAt <= window
               and (not best or ab.lastCastAt > best.lastCastAt) then
                best = ab
            end
        end
        if best then
            ev.taken = true
            best.castResolved = true
            CastResult(best, action)
        end
    end
    for _, f in ipairs(icons) do
        local ab = f.ability
        if ab.proc == "targetDodge" and unit == "target" and action == "DODGE"
           and UC.Clean(UnitAffectingCombat("player")) then
            -- The target's key, not its GUID: in dungeons the game hides
            -- GUIDs, and the check "same target" failed every time.
            local guid = TargetKey()
            local ownAttack = lastOwnAttackAt and now - lastOwnAttackAt <= OWN_ATTACK_BEFORE
                              and StillTarget(lastOwnAttackGUID, lastOwnAttackGen)
            if not InGroupOrInstance() or ownAttack
               or (selfDodgeAt and now - selfDodgeAt <= SELF_DODGE_WINDOW) then
                -- Alone it can only be your attack; in a group it came right
                -- with one of your attacks (or the game's message said so).
                StartDodgeProc(ab, now, guid)
                if M.debugOverpower and InGroupOrInstance() then
                    A.OverpowerLog(string.format("target dodged %s -> trigger",
                        ownAttack and string.format("%d ms after your attack", math.floor((now - lastOwnAttackAt) * 1000 + 0.5))
                        or "(the game's message said it was yours)"))
                end
            else
                -- In a group: maybe somebody else's attack. It counts if one
                -- of your attacks follows within a moment (event order varies).
                ab.pendingDodge = { t = now, guid = guid, gen = targetGen }
                if M.debugOverpower then
                    local gap = lastOwnAttackAt and math.floor((now - lastOwnAttackAt) * 1000 + 0.5)
                    A.OverpowerLog(string.format("target dodged in a group, your last attack %s ago: not counted (yet)",
                        gap and (gap .. " ms") or "long"))
                end
            end
        elseif ab.proc == "avoided" and unit == "player" and IsAvoid(action, flag) then
            ab.procUntil = now + ab.procWindow
        end
    end
end

A.TargetKey = TargetKey
A.StillTarget = StillTarget
A.TargetNumber = function() return targetGen end
A.TargetName = TargetName
A.InGroupOrInstance = InGroupOrInstance
A.IdentityPending = IdentityPending
A.TargetImmune = TargetImmune
A.TargetHasDebuff = TargetHasDebuff
A.TargetFar = TargetFar
