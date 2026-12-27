local _, ns = ...
if ns.skip then return end
-- Ultimate Warrior - Reactive Alerts: triggers.
-- Stances, the procs the addon follows itself (dodge, block, low health,
-- Bloodthrill), Victory Rush, cooldowns, rage and buff reminders.

local UC = UltimateCombat
local A = ns.Alerts
local M, STANCES, STANCE_KEY, icons = A.M, A.STANCES, A.STANCE_KEY, A.icons

-- Buff tracking for reminders (Battle Shout).
-- When the game lets us read buffs (out of combat), we read the real buff and
-- remember when it runs out. In combat buffs are hidden, so we rely on that
-- remembered time, and restart it whenever you cast the ability yourself.
-- Before, only your own casts restarted that time, so a shout from another
-- warrior during a fight (or a buff the game never let us read) left the
-- reminder up while the buff was on you. Now the buff is also asked for by
-- spell ID (often still allowed in combat) and followed through UNIT_AURA.
-- Returns true/false (nil only if nothing is known at all).
-- How long the buff lasts when the game won't tell us (in combat, or when
-- the aura's numbers are hidden). Before, this was a fixed 2 minutes, so a
-- Battle Shout made longer by the legacy talent Permanence (6 minutes) brought
-- the reminder back long before the buff ran out. Now: the duration of your
-- own buff as last read (kept per character between sessions), otherwise the
-- ability's base duration, made longer when you have Permanence.
local PERMANENCE_ID = 1225502 -- legacy talent: party buffs last 50% / 100% longer

local function CharKey()
    local guid = UnitGUID and UC.Clean(UnitGUID("player"))
    return type(guid) == "string" and guid or nil
end

local function SavedDurations(create)
    local key = CharKey()
    if not key or not M.db then return nil end
    if create then
        M.db.buffDurations = M.db.buffDurations or {}
        M.db.buffDurations[key] = M.db.buffDurations[key] or {}
    end
    return M.db.buffDurations and M.db.buffDurations[key]
end

-- Extra duration from Permanence in percent (0 without the talent).
local function PermanenceBonus()
    local known = false
    for _, f in ipairs({ IsPlayerSpell, IsSpellKnown }) do
        if type(f) == "function" then
            local ok, r = pcall(f, PERMANENCE_ID)
            if ok and UC.Clean(r) then known = true end
        end
    end
    if not known then return 0 end
    -- The talent's own value (50 at rank 1, 100 at rank 2), if the game shows it.
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, PERMANENCE_ID)
        if ok and type(aura) == "table" and not UC.IsSecret(aura) then
            local pts = aura.points
            local v = type(pts) == "table" and not UC.IsSecret(pts) and UC.Clean(pts[1])
            if type(v) == "number" and v > 0 then return v end
        end
    end
    return 100 -- rank unknown: full rank
end

function M:BuffDuration(ab)
    if ab.buffDuration then return ab.buffDuration end
    local saved = SavedDurations(false)
    local d = saved and saved[ab.key]
    if type(d) == "number" and d > 0 then
        ab.buffDuration = d
        return d
    end
    return (ab.baseDuration or 120) * (1 + PermanenceBonus() / 100)
end

local function NoteBuffFound(ab, aura, now)
    local duration = UC.Clean(aura.duration)
    local expires = UC.Clean(aura.expirationTime)
    if duration and duration > 0 then
        -- Learn the duration from your own buff only: another warrior's
        -- shout may be shorter (no Permanence) and would spoil the guess
        -- for your own casts.
        local src = UC.Clean(aura.sourceUnit)
        local own = src == "player"
        if own or (src == nil and not ab.buffDuration) then
            ab.buffDuration = duration
            if own then
                local saved = SavedDurations(true)
                if saved then saved[ab.key] = duration end
            end
        end
    end
    if expires and expires > 0 then
        ab.buffExpires = expires
    else
        ab.buffExpires = now + M:BuffDuration(ab)
    end
    local inst = UC.Clean(aura.auraInstanceID)
    if inst then ab.buffInstance = inst end
end

-- Is this aura (from the game's aura data) the ability's buff?
local function IsBuffAura(ab, aura)
    if type(aura) ~= "table" or UC.IsSecret(aura) then return false end
    local id, n = UC.Clean(aura.spellId), UC.Clean(aura.name)
    if id then
        for _, x in ipairs(ab.allBuffIDs or ab.buffIDs) do if x == id then return true end end
    end
    if type(n) == "string" and ab.name and n:lower() == ab.name:lower() then return true end
    return false
end

function M:BuffActive(ab, now)
    -- By spell ID first: the game may still answer this in combat.
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        for _, id in ipairs(ab.allBuffIDs or ab.buffIDs) do
            local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
            if ok and type(aura) == "table" and not UC.IsSecret(aura) then
                NoteBuffFound(ab, aura, now)
                return true
            end
        end
    end
    local state, aura = UC.FindPlayerAura(ab.name, ab.allBuffIDs or ab.buffIDs)
    if state == "found" then
        NoteBuffFound(ab, aura, now)
        return true
    elseif state == "absent" then
        ab.buffInstance = nil
        ab.buffExpires = nil
        return false
    end
    -- Hidden: use the remembered expiry time.
    return ab.buffExpires ~= nil and now < ab.buffExpires
end

-- "A more powerful spell is already active": your buff cast was refused
-- because someone else's stronger one (another warrior's Battle Shout) is on
-- you. The buff is covered, so its reminder goes away for a while. (The game
-- hides your auras in combat, so the message is the only way to know.)
local COVERED_HOLD = 60 -- seconds before the reminder may come back

function M:OnSpellSent(spellID)
    self.lastSent = { id = UC.Clean(spellID), t = GetTime() }
end

local function IsBouncedMessage(msg)
    if type(msg) ~= "string" or UC.IsSecret(msg) then return false end
    if SPELL_FAILED_AURA_BOUNCED and msg == SPELL_FAILED_AURA_BOUNCED then return true end
    return msg:lower():find("more powerful spell", 1, true) ~= nil
end

function M:OnErrorMessage(msg)
    if not IsBouncedMessage(msg) then return end
    local now = GetTime()
    local sent = self.lastSent and now - self.lastSent.t <= 2 and self.lastSent.id or nil
    for _, f in ipairs(icons) do
        local ab = f.ability
        if ab.buff then
            local mine = false
            if sent then
                for _, id in ipairs(ab.allBuffIDs or ab.buffIDs) do if id == sent then mine = true end end
                if not mine and ab.name then
                    local n = UC.GetSpellName(sent)
                    mine = n ~= nil and n:lower() == ab.name:lower()
                end
            else
                mine = f:IsShown() -- cast not seen: the reminder you just answered
            end
            if mine then
                ab.coveredUntil = now + COVERED_HOLD
                if M.debugImmune then UC:Print("|cff88ccff[immune]|r " .. ab.key .. ": a stronger buff is already on you - reminder off for " .. COVERED_HOLD .. "s") end
            end
        end
    end
end

-- Spell ID of the stance you're in (nil if unknown).
local function CurrentStance()
    local index = GetShapeshiftForm and UC.Clean(GetShapeshiftForm())
    if not index or index == 0 or not GetShapeshiftFormInfo then return nil end
    local _, _, _, spellID = GetShapeshiftFormInfo(index)
    return UC.Clean(spellID)
end

-- true if the ability needs another stance than the current one.
local function WrongStance(ab, stance)
    if not ab.stances or not stance then return false end
    for _, s in ipairs(ab.stances) do
        if s == stance then return false end
    end
    return true
end

-- Should this ability show while you're in this (wrong) stance?
function M:ShowInStance(ab, stance)
    local list = self.db.stanceShow[ab.key]
    local key = STANCE_KEY[stance]
    return list ~= nil and key ~= nil and list[key] == true
end

-- The stances an ability can't be used in (the ones offered in the settings).
function M:OtherStances(ab)
    local out = {}
    if not ab.stances then return out end
    for _, st in ipairs(STANCES) do
        local allowed = false
        for _, id in ipairs(ab.stances) do if id == st.id then allowed = true end end
        if not allowed then out[#out + 1] = st end
    end
    return out
end

local BuffProcActive -- defined below (needs the cooldown helper)

-- The target's health as 0-1, or nil if unknown. In combat UnitHealth is
-- hidden from addons, but the game still tells the health percent
-- (UnitHealthPercent, no secret value without a secret curve).
local function TargetHealthFraction()
    local hp, max = UnitHealth("target"), UnitHealthMax("target")
    if not UC.IsSecret(hp) and not UC.IsSecret(max) and type(hp) == "number" and type(max) == "number" and max > 0 then
        return hp / max
    end
    if UnitHealthPercent then
        local ok, v
        if CurveConstants and CurveConstants.ScaleTo100 then
            ok, v = pcall(UnitHealthPercent, "target", false, CurveConstants.ScaleTo100)
            if ok and type(v) == "number" and not UC.IsSecret(v) then return v / 100 end
        else
            ok, v = pcall(UnitHealthPercent, "target", false)
            if ok and type(v) == "number" and not UC.IsSecret(v) then return v end
        end
    end
    return nil
end

-- When the game hides the target's health from addons, it still evaluates a
-- curve for us: a step curve that gives 1 below 20% health and 0 above. The
-- result is a hidden number, only good for letting the game fade the icon in
-- and out (SetAlpha). Returns that hidden number, or nil if it isn't possible.
local lowHealthCurve
local function LowHealthAlpha()
    if lowHealthCurve == nil then
        lowHealthCurve = false
        if C_CurveUtil and C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step then
            local ok, c = pcall(function()
                local cv = C_CurveUtil.CreateCurve()
                cv:SetType(Enum.LuaCurveType.Step)
                cv:AddPoint(0, 1)
                cv:AddPoint(0.2, 0)
                cv:AddPoint(1, 0)
                return cv
            end)
            if ok and c then lowHealthCurve = c end
        end
    end
    if not lowHealthCurve or not UnitHealthPercent then return nil end
    local ok, v = pcall(UnitHealthPercent, "target", false, lowHealthCurve)
    if ok and (UC.IsSecret(v) or type(v) == "number") then return v end
    return nil
end

-- Is the ability's trigger active right now (own tracking)?
local function ProcActive(ab, now)
    if ab.proc == "lowHealth" then
        local frac = TargetHealthFraction()
        return frac ~= nil and frac > 0 and frac < 0.2
    elseif ab.proc == "targetDodge" then
        if BuffProcActive(ab, now) then return true end
        return ab.procUntil ~= nil and now < ab.procUntil
            and A.StillTarget(ab.procGUID, ab.procGen)
    elseif ab.proc == "avoided" then
        return ab.procUntil ~= nil and now < ab.procUntil
    end
    return true -- no trigger needed (Shield Block)
end

-- Victory Rush: after a kill you have 20 seconds to use it, and it has a
-- 30 second cooldown. It can be used while
--     time left in the window  -  cooldown left  >  0
-- While that is true but the cooldown still runs, the icon shows greyed out
-- with the cooldown; once the cooldown is over it shows the time left (yellow).
--
-- The game doesn't tell addons about kills or (in combat) about the
-- "Victorious" buff, so the addon follows it itself:
--   * the window starts at your last kill (target dying, an enemy you were
--     fighting dying - seen on its nameplate -, or gaining experience)
--   * the cooldown starts when you cast Victory Rush
--   * whenever the game lets us read the buff, its real end time is used.
local lastKillTime = -100
local watchedTargetGUID, watchedTargetAlive
local fighting = {} -- enemies you're fighting (by GUID) -> last time seen alive

local VICTORIOUS_IDS = { 32216 } -- "Victorious" buff

local function NoteKill()
    lastKillTime = GetTime()
end

-- Was a unit you fought just killed? Checks the target and every nameplate.
local function WatchUnit(unit, now)
    if not UC.Clean(UnitExists(unit)) then return end
    local guid = UC.Clean(UnitGUID(unit))
    if not guid then return end
    if UC.Clean(UnitIsDead(unit)) then
        if fighting[guid] then NoteKill() end
        fighting[guid] = nil
    elseif UC.Clean(UnitCanAttack("player", unit)) then
        -- On your threat list (or your target while you're in combat).
        local threat = UnitThreatSituation and UC.Clean(UnitThreatSituation("player", unit))
        if threat ~= nil or (unit == "target" and UC.Clean(UnitAffectingCombat("player"))
                             and UC.Clean(UnitAffectingCombat(unit))) then
            fighting[guid] = now
        end
    end
end

local lastPlateScan = -1
local function WatchTargetDeath()
    local now = GetTime()
    -- Target: alive -> dead while you watched it.
    local guid = UC.Clean(UnitGUID("target"))
    local dead = UC.Clean(UnitIsDead("target"))
    if guid and guid == watchedTargetGUID and watchedTargetAlive and dead then
        NoteKill()
    end
    watchedTargetGUID = guid
    watchedTargetAlive = guid ~= nil and dead == false

    WatchUnit("target", now)
    -- (the alerts can be checked 50 times a second in a fight: ten times is enough here)
    if now >= lastPlateScan and now - lastPlateScan < 0.1 then return end
    lastPlateScan = now
    for i = 1, 40 do WatchUnit("nameplate" .. i, now) end
    -- Forget enemies not seen for a while.
    for g, t in pairs(fighting) do
        if now - t > 15 then fighting[g] = nil end
    end
end

-- Returns show, timerText, needStance, cdText.
local function VictoryRushState(f, ab, hasTarget, now, wrongStance, stance)
    local usable = UC.Clean((UC.RawSpellUsable(ab.name))) and true or false

    -- Cooldown left: the game's if it tells us, else our own from your cast.
    local cdLeft = UC.GetCooldownLeft(ab.name)
    if cdLeft == nil then
        cdLeft = f.vrCooldownUntil and math.max(0, f.vrCooldownUntil - now) or 0
    end

    -- Window: a kill (re)starts it.
    if lastKillTime > (f.vrWindowStart or -100) then
        f.vrWindowStart, f.vrNoTimer = lastKillTime, false
    end
    -- The real buff, whenever the game lets us read it.
    local state, aura = UC.FindPlayerAura(UC.GetSpellName(VICTORIOUS_IDS[1]), VICTORIOUS_IDS)
    if state == "found" then
        local expires = UC.Clean(aura.expirationTime)
        if expires and expires > 0 then f.vrWindowStart, f.vrNoTimer = expires - ab.window, false end
    end
    if f.vrWindowStart and now - f.vrWindowStart >= ab.window then f.vrWindowStart = nil end

    if usable and not f.vrWindowStart then
        -- The game says usable but we missed the kill. If it was usable
        -- already, an unseen kill refreshed it: time unknown, no timer.
        f.vrWindowStart, f.vrNoTimer = now, f.vrWasUsable and true or false
    elseif not usable and not wrongStance and cdLeft <= 0 and f.vrWasUsable then
        -- Not usable, not cooling down, right stance: the window is gone.
        f.vrWindowStart = nil
    end
    f.vrWasUsable = usable

    if not f.vrWindowStart or not hasTarget then return false end
    if not UC.Clean(UnitAffectingCombat("player")) then return false end
    local needStance = false
    if wrongStance and not usable then
        if not M:ShowInStance(ab, stance) then return false end
        needStance = true
    end

    local windowLeft = ab.window - (now - f.vrWindowStart)
    if windowLeft - cdLeft <= 0 then return false end -- cooldown outlasts the window
    if UC.InMeleeRange(ab.name) == false then return false end

    if cdLeft > 0 then
        -- Will be usable once the cooldown is over: greyed, with the cooldown.
        return true, "", needStance, string.format("%d", math.ceil(cdLeft))
    end
    -- Cooldown over: in the right stance the game must agree it's usable.
    if not usable and not needStance then return false end
    if f.vrNoTimer then return true, "", needStance end
    return true, string.format("%d", math.ceil(windowLeft)), needStance
end

---------------------------------------------------------------------------
-- Full cooldown of an ability, shortened by your talents
---------------------------------------------------------------------------
-- In combat the game hides the cooldown left, so the addon counts it itself
-- from your cast. Talents like Improved Shield Wall make it shorter; their
-- ranks are read from the talent tree (WoW: Forever uses the trait system).

local talentRanks -- talent spell ID -> rank; nil until the tree could be read

function M:ReadTalents()
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits) then return end
    local ok, ranks = pcall(function()
        local configID = C_ClassTalents.GetActiveConfigID()
        local config = configID and C_Traits.GetConfigInfo(configID)
        if not config then return nil end
        local found, nodes = {}, 0
        for _, treeID in ipairs(config.treeIDs) do
            for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID)) do
                local node = C_Traits.GetNodeInfo(configID, nodeID)
                local entryID = node and (node.activeEntry and node.activeEntry.entryID
                                          or node.entryIDs and node.entryIDs[1])
                local entry = entryID and C_Traits.GetEntryInfo(configID, entryID)
                local def = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
                if def and def.spellID then
                    nodes = nodes + 1
                    found[def.spellID] = node.activeRank or 0
                end
            end
        end
        return nodes > 0 and found or nil
    end)
    -- Not readable right now: keep what was read before.
    if ok and ranks then talentRanks = ranks end
end

local talentEvents = CreateFrame("Frame")
talentEvents:SetScript("OnEvent", function() M:ReadTalents() end)
for _, event in ipairs({ "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE" }) do
    pcall(talentEvents.RegisterEvent, talentEvents, event)
end

-- What a talent { ids = spell IDs, ranks = value per rank } gives you at your
-- rank (0 without the talent).
local function TalentValue(t)
    if not t then return 0 end
    if not talentRanks then M:ReadTalents() end
    if talentRanks then
        for _, id in ipairs(t.ids) do
            local rank = talentRanks[id]
            if rank then return t.ranks[math.min(rank, #t.ranks)] or 0 end
        end
    end
    -- Not found in the tree: is the talent known at all? The highest known
    -- rank ID counts; with one ID for all ranks the rank can't be told, and
    -- full rank is assumed.
    for i = #t.ids, 1, -1 do
        for _, f in ipairs({ IsPlayerSpell, IsSpellKnown }) do
            local ok, known = pcall(f, t.ids[i])
            if ok and UC.Clean(known) then
                return t.ranks[i > 1 and i or #t.ranks]
            end
        end
    end
    return 0
end

function M:FullCooldown(ab)
    local base = ab.cooldown
    -- The game's value (milliseconds, without talents).
    if type(GetSpellBaseCooldown) == "function" and ab.id and ab.id > 0 then
        local ok, ms = pcall(GetSpellBaseCooldown, ab.id)
        ms = ok and UC.Clean(ms)
        if type(ms) == "number" and ms > 1500 then base = ms / 1000 end
    end
    return math.max(0, base - TalentValue(ab.cooldownTalent))
end

---------------------------------------------------------------------------
-- Rage costs, lowered by your talents
---------------------------------------------------------------------------
-- The usual costs without talents (matched by name, so every rank and
-- language works). "offensive": Focused Rage makes it cheaper. "shout":
-- Booming Voice does. Disarm, Death Wish and Sweeping Strikes deal no damage
-- themselves and are not counted as offensive.
local COSTS = {
    [78]    = { cost = 15, offensive = true, talent = { ids = { 12282, 12663, 12664 }, ranks = { 1, 2, 3 } } }, -- Heroic Strike
    [6343]  = { cost = 20, offensive = true, talent = { ids = { 12287, 12665, 12666 }, ranks = { 2, 4, 6 } } }, -- Thunder Clap
    [7386]  = { cost = 15, offensive = true, talent = { ids = { 12308, 12810, 12811 }, ranks = { 1, 2, 3 } } }, -- Sunder Armor
    [5308]  = { cost = 15, offensive = true, talent = { ids = { 20502, 20503 }, ranks = { 3, 5 } } }, -- Execute
    [845]   = { cost = 20, offensive = true }, -- Cleave
    [12294] = { cost = 30, offensive = true }, -- Mortal Strike
    [23881] = { cost = 30, offensive = true }, -- Bloodthirst
    [23922] = { cost = 20, offensive = true }, -- Shield Slam
    [6572]  = { cost = 5,  offensive = true }, -- Revenge
    [7384]  = { cost = 5,  offensive = true }, -- Overpower
    [772]   = { cost = 10, offensive = true }, -- Rend
    [1715]  = { cost = 10, offensive = true }, -- Hamstring
    [1240193] = { cost = 15, offensive = true }, -- Slam
    [1680]  = { cost = 25, offensive = true }, -- Whirlwind
    [6552]  = { cost = 10, offensive = true }, -- Pummel
    [72]    = { cost = 10, offensive = true }, -- Shield Bash
    [20252] = { cost = 10, offensive = true }, -- Intercept
    [694]   = { cost = 10, offensive = true }, -- Mocking Blow
    [12809] = { cost = 15, offensive = true }, -- Concussion Blow
    [676]   = { cost = 20 }, -- Disarm
    [2565]  = { cost = 10 }, -- Shield Block
    [12328] = { cost = 10 }, -- Death Wish
    [12292] = { cost = 30 }, -- Sweeping Strikes
    [6673]  = { cost = 10, shout = true }, -- Battle Shout
    [1160]  = { cost = 10, shout = true }, -- Demoralizing Shout
    [1161]  = { cost = 5,  shout = true }, -- Challenging Shout
    [5246]  = { cost = 25, shout = true }, -- Intimidating Shout
    [12323] = { cost = 10, shout = true }, -- Piercing Howl
}
local FOCUSED_RAGE = { ids = { 29787, 29790, 29792 }, ranks = { 1, 2, 3 } } -- rage off
local BOOMING_VOICE = { ids = { 12321, 12835, 12836, 12837, 12838 }, ranks = { 5, 10, 15, 20, 25 } } -- percent off

local function CostEntry(spell)
    if COSTS[spell] then return COSTS[spell] end
    local name = spell
    if type(spell) == "number" then name = UC.GetSpellName(spell) end
    if not name then return nil end
    for id, e in pairs(COSTS) do
        e.name = e.name or UC.GetSpellName(id)
        if e.name == name then return e end
    end
end

-- The cost with your talents, worked out from the list above.
local function TalentCost(e)
    local cost = e.cost - TalentValue(e.talent)
    if e.offensive then cost = cost - TalentValue(FOCUSED_RAGE) end
    if e.shout then cost = math.ceil(cost * (100 - TalentValue(BOOMING_VOICE)) / 100 - 0.001) end
    return math.max(0, cost)
end

-- Rage an ability (spell ID or name) costs you. The game's answer counts when
-- it is already lower than the usual cost (talents included); if it is the
-- full cost, or there is none, your talents are taken off here, never twice.
-- Returns 0 for abilities without a rage cost, nil if nothing is known.
local function RageCost(spell)
    local e = CostEntry(spell)
    local getCost = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
    if getCost then
        local ok, costs = pcall(getCost, spell)
        if ok and type(costs) == "table" and not UC.IsSecret(costs) then
            local other = false
            for _, c in ipairs(costs) do
                if type(c) == "table" and not UC.IsSecret(c) then
                    local ptype = UC.Clean(c.type)
                    -- minCost: without the extra rage Execute can use up.
                    local cost = UC.Clean(c.minCost) or UC.Clean(c.cost)
                    if ptype == 1 or UC.Clean(c.name) == "RAGE" then
                        if type(cost) == "number" then
                            -- some clients count rage x10
                            if cost > (e and e.cost * 2 or 100) then cost = cost / 10 end
                            if e and cost >= e.cost then
                                return cost - (e.cost - TalentCost(e))
                            end
                            return cost
                        end
                    elseif ptype ~= nil then
                        other = true
                    end
                end
            end
            if other then return 0 end
        end
    end
    return e and TalentCost(e) or nil
end

-- The game's own answer to "can I use this now?" (usable, not enough rage).
-- It knows dodges, Bloodthrill, stance, target and rage, but not the
-- cooldown. Both answers can be hidden: check with UC.IsSecret first.
-- Abilities with a rank list are asked about by the rank you know.
local function SpellUsable(ab)
    if ab.rankID and C_Spell and C_Spell.IsSpellUsable then
        local ok, usable, noRage = pcall(C_Spell.IsSpellUsable, ab.rankID)
        if ok and (UC.IsSecret(usable) or usable ~= nil) then return usable, noRage end
    end
    return UC.RawSpellUsable(ab.name)
end

-- The highest rank you know (called when the spellbook changes).
local function FindRank(ab)
    if not ab.ranks then return end
    ab.rankID = ab.id
    for _, id in ipairs(ab.ranks) do
        local known = false
        for _, x in ipairs(ab.bookIDs or {}) do if x == id then known = true end end
        for _, f in ipairs({ IsPlayerSpell, IsSpellKnown }) do
            local ok, r = pcall(f, id)
            if ok and UC.Clean(r) then known = true end
        end
        if known then ab.rankID = id end
    end
end

-- Not enough rage for the ability? The game's own answer when it gives one
-- (it knows your talents), else the cost against your rage. Unknown counts as
-- "enough".
local function NotEnoughRage(ab)
    local _, noRage = SpellUsable(ab)
    if UC.Clean(noRage) then return true end
    local rage = UnitPower and UC.Clean(UnitPower("player", 1))
    local cost = type(rage) == "number" and RageCost(ab.name)
    return cost and rage < cost or false
end

-- Seconds of cooldown left: the game's answer, or our own timer when the
-- game hides it (0 = ready).
local function CooldownLeft(ab, now)
    local left = UC.GetCooldownLeft(ab.name)
    if left and left > 0 then return left end
    if left == nil and ab.cdUntil and now < ab.cdUntil then return ab.cdUntil - now end
    return 0
end

-- Abilities that vanish while on cooldown: the ones made that way, or all of
-- them when the player turned on "Hide abilities while on cooldown".
local function HidesOnCooldown(ab)
    return ab.hideOnCooldown or (M.db and M.db.hideOnCooldown) or false
end

---------------------------------------------------------------------------
-- Buff trigger (Bloodthrill -> Overpower)
---------------------------------------------------------------------------

local function IsProcAura(pb, aura)
    if type(aura) ~= "table" or UC.IsSecret(aura) then return false end
    local id, n = UC.Clean(aura.spellId), UC.Clean(aura.name)
    for _, x in ipairs(pb.ids) do if id and x == id then return true end end
    if n then
        n = n:lower()
        for _, x in ipairs(pb.names) do if n == x:lower() then return true end end
    end
    return false
end

-- Blizzard's own signals for the buff (they work in combat, when addons may
-- not read the buff itself):
--   1. the Overpower button glows (SPELL_ACTIVATION_OVERLAY_GLOW_SHOW/HIDE)
--   2. Blizzard's Cooldown Manager shows its "Tracked Buffs" icon for the buff
--      (the buff must be in 'Tracked Buffs' with "hide when inactive" on).
local CD_VIEWERS = { "BuffIconCooldownViewer", "BuffBarCooldownViewer" }

local function CooldownManagerState(ab)
    local pb = ab.procBuff
    local wanted = pb.names and pb.names[1] and pb.names[1]:lower()
    local result = "missing"
    for _, viewerName in ipairs(CD_VIEWERS) do
        local viewer = _G[viewerName]
        if viewer and viewer.GetItemFrames then
            local ok, items = pcall(function() return viewer:GetItemFrames() end)
            if ok and type(items) == "table" then
                for _, item in ipairs(items) do
                    local ok2, found, always, shown = pcall(function()
                        local info = item.GetCooldownInfo and item:GetCooldownInfo()
                        local sid = info and info.spellID
                        if not sid or UC.IsSecret(sid) then return false end
                        local match = false
                        for _, id in ipairs(pb.ids or {}) do if id == sid then match = true end end
                        if not match and wanted and C_Spell and C_Spell.GetSpellName then
                            local n = C_Spell.GetSpellName(sid)
                            match = n ~= nil and not UC.IsSecret(n) and n:lower() == wanted
                        end
                        if not match then return false end
                        local alwaysOn = item.allowHideWhenInactive == false or item.hideWhenInactive == false
                        return true, alwaysOn, item:IsShown() and true or false
                    end)
                    if ok2 and found then
                        if always then
                            result = "always"
                        elseif shown then
                            return "shown"
                        elseif result ~= "always" then
                            result = "hidden"
                        end
                    end
                end
            end
        end
    end
    return result
end

local function UpdateBlizzardSignals(ab)
    local glow = ab.glowOn and true or false
    if ab.glowIds and C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed then
        local polled
        for _, id in ipairs(ab.glowIds) do
            local ok, v = pcall(C_SpellActivationOverlay.IsSpellOverlayed, id)
            if ok and not UC.IsSecret(v) then
                polled = polled or (v and true or false)
            end
        end
        if polled ~= nil then glow = polled; ab.glowOn = polled end
    end
    ab.glowSignal = glow
    local state = CooldownManagerState(ab)
    ab.cdmState = state
    -- Seen only through Blizzard's signals (no start time given): count the
    -- buff's time from the moment the signal came on.
    local on = glow or state == "shown"
    if on and not ab.signalOn then ab.signalUntil = GetTime() + (ab.procBuff.window or 5) end
    ab.signalOn = on
    if state == "always" and not ab.cdmWarned then
        ab.cdmWarned = true
        UC:Print(UC.L.BLOODTHRILL_CDM)
    end
end

function M:OnGlow(spellID, on)
    if UC.IsSecret(spellID) then return end
    for _, f in ipairs(icons) do
        local ab = f.ability
        if ab.glowIds then
            for _, id in ipairs(ab.glowIds) do
                if id == spellID then ab.glowOn = on end
            end
        end
    end
end

-- Follow the buff: read it when the game lets us, otherwise (in combat) the
-- UNIT_AURA event tells us when it appears or is refreshed.
local function UpdateBuffProc(ab, now)
    local pb = ab.procBuff
    UpdateBlizzardSignals(ab)
    -- By spell ID: may still work in combat when the aura list is hidden.
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        for _, id in ipairs(pb.ids) do
            local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
            if ok and type(aura) == "table" and not UC.IsSecret(aura) then
                local expires = UC.Clean(aura.expirationTime)
                if expires and expires > 0 then
                    ab.buffProcUntil = expires
                elseif not ab.buffProcUntil or ab.buffProcUntil < now then
                    ab.buffProcUntil = now + pb.window
                end
                return
            end
        end
    end
    for _, name in ipairs(pb.names) do
        local state, aura = UC.FindPlayerAura(name, pb.ids)
        if state == "found" then
            local expires = UC.Clean(aura.expirationTime)
            if expires and expires > 0 then
                ab.buffProcUntil = expires
            elseif not ab.buffProcUntil or ab.buffProcUntil < now then
                ab.buffProcUntil = now + pb.window
            end
            return
        elseif state == "absent" then
            -- readable and not there (a hidden-mode timer is kept otherwise)
            if not ab.buffProcFromEvent or now >= (ab.buffProcUntil or 0) then
                ab.buffProcUntil = nil
            end
        end
    end
end

function M:OnUnitAura(unit, info)
    if unit ~= "player" or type(info) ~= "table" or UC.IsSecret(info) then return end
    -- The game can hide the lists in combat: a hidden table can't be walked.
    local function List(t)
        if type(t) ~= "table" or UC.IsSecret(t) then return {} end
        return t
    end
    local now = GetTime()
    for _, f in ipairs(icons) do
        local ab = f.ability
        local pb = ab.procBuff
        -- Buff reminders (Battle Shout): someone's shout landed on you, or
        -- yours was refreshed or ran out, also in combat.
        if ab.buff then
            for _, aura in ipairs(List(info.addedAuras)) do
                if IsBuffAura(ab, aura) then NoteBuffFound(ab, aura, now) end
            end
            if ab.buffInstance then
                for _, id in ipairs(List(info.updatedAuraInstanceIDs)) do
                    if UC.Clean(id) == ab.buffInstance then
                        local aura = C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID
                            and select(2, pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", ab.buffInstance))
                        if type(aura) == "table" and not UC.IsSecret(aura) then
                            NoteBuffFound(ab, aura, now)
                        else
                            ab.buffExpires = now + M:BuffDuration(ab)
                        end
                    end
                end
                for _, id in ipairs(List(info.removedAuraInstanceIDs)) do
                    if UC.Clean(id) == ab.buffInstance then
                        ab.buffExpires, ab.buffInstance = nil, nil
                    end
                end
            end
        end
        if pb then
            for _, aura in ipairs(List(info.addedAuras)) do
                if IsProcAura(pb, aura) then
                    ab.buffProcUntil, ab.buffProcFromEvent = now + pb.window, true
                    ab.buffProcInstance = UC.Clean(aura.auraInstanceID)
                end
            end
            if ab.buffProcInstance then
                for _, id in ipairs(List(info.updatedAuraInstanceIDs)) do
                    if UC.Clean(id) == ab.buffProcInstance then
                        ab.buffProcUntil, ab.buffProcFromEvent = now + pb.window, true
                    end
                end
                for _, id in ipairs(List(info.removedAuraInstanceIDs)) do
                    if UC.Clean(id) == ab.buffProcInstance then
                        ab.buffProcUntil, ab.buffProcInstance = nil, nil
                    end
                end
            end
        end
    end
end

-- The buff is on you and Overpower can still be used before it runs out:
-- the time left in the buff must be longer than the cooldown left.
BuffProcActive = function(ab, now)
    if not ab.procBuff then return false end
    -- Blizzard shows it (glow / Cooldown Manager icon): it's usable right now.
    if ab.glowSignal or ab.cdmState == "shown" then return true end
    if not ab.buffProcUntil then return false end
    local windowLeft = ab.buffProcUntil - now
    if windowLeft <= 0 then return false end
    return windowLeft - CooldownLeft(ab, now) > 0
end

-- Seconds left of the buff (the game's own end time when it can be read,
-- otherwise counted from when the buff was seen), or nil.
local function ProcTimeLeft(ab, now)
    if not ab.procBuff then return nil end
    local t
    if ab.buffProcUntil and ab.buffProcUntil > now then t = ab.buffProcUntil end
    if ab.signalUntil and ab.signalUntil > now and (not t or ab.signalUntil > t) then t = ab.signalUntil end
    return t and (t - now) or nil
end

-- Is the buff on you right now (ignoring the cooldown)?
local function BuffPresent(ab, now)
    if not ab.procBuff then return false end
    if ab.glowSignal or ab.cdmState == "shown" then return true end
    return (ab.buffProcUntil ~= nil and ab.buffProcUntil > now) or (ab.signalUntil ~= nil and ab.signalUntil > now)
end

A.CurrentStance = CurrentStance
A.WrongStance = WrongStance
A.TargetHealthFraction = TargetHealthFraction
A.LowHealthAlpha = LowHealthAlpha
A.ProcActive = ProcActive
A.NoteKill = NoteKill
A.WatchTargetDeath = WatchTargetDeath
A.VictoryRushState = VictoryRushState
A.NotEnoughRage = NotEnoughRage
A.SpellUsable = SpellUsable
A.FindRank = FindRank
A.RageCost = RageCost
A.CooldownLeft = CooldownLeft
A.HidesOnCooldown = HidesOnCooldown
A.UpdateBuffProc = UpdateBuffProc
A.BuffProcActive = BuffProcActive
A.ProcTimeLeft = ProcTimeLeft
A.BuffPresent = BuffPresent
