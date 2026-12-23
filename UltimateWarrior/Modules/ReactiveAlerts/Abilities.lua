local _, ns = ...
if ns.skip then return end
-- Ultimate Warrior - Reactive Alerts: the abilities and their default settings.
-- To add an alert, add it to ABILITIES (and to defaults.show / stanceShow).
--
-- The Reactive Alerts module is split over several files, loaded in this
-- order by the .toc:
--   Abilities.lua  the abilities and default settings (this file)
--   Debug.lua      the /uw immune, rend, overpower and execute logs
--   Targets.lua    who the target is, immunity, debuffs on it, your casts
--   Triggers.lua   stances, procs, Victory Rush, cooldowns, rage, buffs
--   Core.lua       the icons, deciding what to show, and the module itself
-- They share their functions through ns.Alerts (created at the end here).
--
-- Big icons when Overpower, Revenge, Execute or Victory Rush become usable,
-- plus a Battle Shout reminder in combat when the buff is missing, and a
-- Shield Block reminder in combat whenever it's ready and a shield is equipped.
--
-- The game decides "usable": Overpower after your target dodged, Revenge after
-- you blocked/dodged/parried, Execute when the target is below 20% health.
-- Icons only show when you have the rage to use the ability, and show the
-- cooldown left if the ability is still cooling down.
--
-- If WoW: Forever hides the "usable" answer from addons, the module falls back
-- to letting the game itself fade the icon in and out (SetAlphaFromBoolean),
-- which works with hidden values.

local UC = UltimateCombat

-- Stance spell IDs. "stances" lists where an ability can be used; in any
-- other stance the game says "not usable", so with the "every stance" setting
-- the addon follows the trigger itself (proc) and shows which stance you need.
local BATTLE, DEFENSIVE, BERSERKER = 2457, 71, 2458
-- All stances, in order, with the key used in the saved settings.
local STANCES = {
    { id = BATTLE, key = "battle" },
    { id = DEFENSIVE, key = "defensive" },
    { id = BERSERKER, key = "berserker" },
}
local STANCE_KEY = { [BATTLE] = "battle", [DEFENSIVE] = "defensive", [BERSERKER] = "berserker" }

-- "cooldown" is the cooldown without talents, in seconds. The game's own value
-- is used when it gives one. "cooldownTalent" is a talent that makes it
-- shorter: its spell IDs and the seconds it takes off at each rank.
local ABILITIES = {
    -- Overpower: 5s after your target dodged.
    -- Also the talent Bloodthrill: a Rend tick gives you a buff that makes
    -- Overpower usable for 5s (the buff's real time is used when readable).
    { key = "overpower", id = 7384, stances = { BATTLE },
      proc = "targetDodge", procWindow = 5, cooldown = 5,
      procBuff = { names = { "Bloodthrill" }, ids = { 1289682 }, window = 5 },
      -- Blizzard makes the Overpower button glow when it is usable
      -- (dodge or Bloodthrill) - the game shows this even when the buff
      -- itself is hidden from addons in combat.
      glowIds = { 7384, 7887, 11584, 11585 },
      -- Its ranks, lowest first: the game is asked about the highest one you
      -- know. Bloodthrill's hidden trigger (1282733) is also called
      -- "Overpower", so a question by name could be misunderstood.
      ranks = { 7384, 7887, 11584, 11585 } },
    -- Revenge: 5s after you blocked, dodged or parried.
    { key = "revenge",   id = 6572, stances = { DEFENSIVE },
      proc = "avoided", procWindow = 5, cooldown = 5 },
    -- Execute: target below 20% health.
    { key = "execute",   id = 5308, stances = { BATTLE, BERSERKER }, proc = "lowHealth" },
    -- Victory Rush: usable for 20s after a kill, 30s cooldown. Shown only in
    -- combat, with an attackable target in range, when it can really be used.
    { key = "victoryrush", id = 402927, names = UC.VICTORY_RUSH_NAMES or { "Victory Rush", "Siegesrausch" },
      window = 20, cooldown = 30, combatOnly = true, stances = { BATTLE, DEFENSIVE, BERSERKER } }, -- all stances
    -- Battle Shout: reminder in combat while the buff is not on you.
    { key = "battleshout", id = 6673, names = { "Battle Shout", "Schlachtruf" },
      buff = true, combatOnly = true,
      baseDuration = 180, -- 3 min in WoW: Forever; longer with Permanence
      -- Classic Battle Shout ranks 1-7; ranks found in the spellbook are added.
      buffIDs = { 6673, 5242, 6192, 11549, 11550, 11551, 25289 } },
    -- Shield Block: in combat, shield equipped, off its 5s cooldown, usable.
    -- No target needed. Hidden (not greyed out) while on cooldown.
    { key = "shieldblock", id = 2565, names = { "Shield Block", "Schildblock" },
      combatOnly = true, needsShield = true, noTarget = true,
      cooldown = 5, hideOnCooldown = true, stances = { DEFENSIVE } },
    -- Rend: reminder in combat while your target doesn't have YOUR Rend on it.
    -- Off by default. Not shown on targets that are immune to it (learned
    -- when your Rend shows "Immune"; remembered per kind of mob, so it stays hidden next time).
    { key = "rend", id = 772, names = { "Rend", "Verwunden" },
      debuffTarget = true, combatOnly = true, stances = { BATTLE, DEFENSIVE },
      debuffDuration = 21, -- longest Rend; used only if the rank is unknown
      -- Seconds per rank (Rend lasts longer the higher the rank).
      durations = { [772] = 9, [6546] = 12, [6547] = 15, [6548] = 18,
                    [11572] = 21, [11573] = 21, [11574] = 21, [25208] = 21 },
      -- Elementals, Mechanicals and Totems can't bleed: never shown for them.
      immuneTypeIDs = { [4] = true, [9] = true, [11] = true },
      debuffIDs = { 772, 6546, 6547, 6548, 11572, 11573, 11574, 25208 } },
    -- Demoralizing Shout, Thunder Clap, Sunder Armor: reminders while your
    -- target is missing the effect - from anyone, not only you. Off by default.
    -- Sunder Armor keeps showing until the target has 5 stacks.
    { key = "demoshout", id = 1160, names = { "Demoralizing Shout", "Demoralisierender Ruf" },
      debuffTarget = true, anyCaster = true, closeRange = true, combatOnly = true, aoe = true,
      debuffDuration = 30,
      debuffIDs = { 1160, 6190, 11554, 11555, 11556, 25202, 25203 } },
    { key = "thunderclap", id = 6343, names = { "Thunder Clap", "Donnerknall" },
      debuffTarget = true, anyCaster = true, closeRange = true, combatOnly = true, aoe = true,
      cooldown = 6, hideOnCooldown = true, stances = { BATTLE, DEFENSIVE }, debuffDuration = 30,
      durations = { [6343] = 10, [8198] = 14, [8204] = 18, [8205] = 22,
                    [11580] = 26, [11581] = 30, [25264] = 30 },
      debuffIDs = { 6343, 8198, 8204, 8205, 11580, 11581, 25264 } },
    { key = "sunder", id = 7386, names = { "Sunder Armor", "Rüstung zerreißen" },
      debuffTarget = true, anyCaster = true, combatOnly = true, maxStacks = 5,
      debuffDuration = 30, refreshBefore = 10, -- show again 10s before it runs out
      debuffIDs = { 7386, 7405, 8380, 11596, 11597 } },
    -- Attacks and cooldowns: shown in combat once they can really be used
    -- (off cooldown, enough rage, right stance) - hidden while on cooldown.
    -- Talents: only shown when you have them. Off by default.
    -- Bloodthirst, Mortal Strike: melee range. Whirlwind: Berserker Stance,
    -- hits everything close by. Death Wish: no target needed.
    { key = "bloodthirst", id = 23881, names = { "Bloodthirst", "Blutdurst" },
      combatOnly = true, meleeRange = true, cooldown = 6, hideOnCooldown = true },
    { key = "mortalstrike", id = 12294, names = { "Mortal Strike", "Tödlicher Stoß" },
      combatOnly = true, meleeRange = true, cooldown = 6, hideOnCooldown = true },
    -- Slam: 15s cooldown in Forever (none in Classic), every stance.
    { key = "slam", id = 1240193, names = { "Slam", "Zerschmettern" },
      combatOnly = true, meleeRange = true, cooldown = 15, hideOnCooldown = true,
      cooldownTalent = { ids = { 12862, 12330 }, ranks = { 2.5, 5 } } }, -- Improved Slam
    { key = "whirlwind", id = 1680, names = { "Whirlwind", "Wirbelwind" },
      combatOnly = true, closeRange = true, cooldown = 10, hideOnCooldown = true,
      cooldownTalent = { ids = { 1310315 }, ranks = { 1, 2 } }, -- Improved Whirlwind
      stances = { BERSERKER } },
    { key = "deathwish", id = 12328, names = { "Death Wish", "Todeswunsch" },
      combatOnly = true, noTarget = true, cooldown = 180, hideOnCooldown = true },
    -- Sweeping Strikes (Arms talent): your next melee attacks hit a second enemy.
    { key = "sweepingstrikes", id = 12292, names = { "Sweeping Strikes", "Weitreichende Stöße" },
      combatOnly = true, cooldown = 30, hideOnCooldown = true },
    -- Shield Slam (Protection talent): needs a shield and an enemy in melee range.
    { key = "shieldslam", id = 23922, names = { "Shield Slam", "Schildschlag" },
      combatOnly = true, needsShield = true, meleeRange = true, cooldown = 6, hideOnCooldown = true },
    -- Cooldowns: shown in combat once they can really be used (off cooldown,
    -- enough rage, right stance), hidden while on cooldown. Off by default.
    -- No target needed: Bloodrage, Berserker Rage, Recklessness, Retaliation,
    -- Shield Wall, Last Stand, Challenging Shout. Talents you haven't learned
    -- are never shown. "meleeRange" means in range of that spell itself.
    { key = "bloodrage", id = 2687, names = { "Bloodrage", "Blutrausch" },
      combatOnly = true, noTarget = true, cooldown = 60, hideOnCooldown = true },
    { key = "berserkerrage", id = 18499, names = { "Berserker Rage", "Berserkerwut" },
      combatOnly = true, noTarget = true, cooldown = 30, hideOnCooldown = true, stances = { BERSERKER } },
    { key = "recklessness", id = 1719, names = { "Recklessness", "Tollkühnheit" },
      combatOnly = true, noTarget = true, cooldown = 1800, hideOnCooldown = true, stances = { BERSERKER } },
    { key = "retaliation", id = 20230, names = { "Retaliation", "Vergeltung" },
      combatOnly = true, noTarget = true, cooldown = 900, hideOnCooldown = true, stances = { BATTLE } },
    { key = "shieldwall", id = 871, names = { "Shield Wall", "Schildwall" },
      combatOnly = true, noTarget = true, needsShield = true, cooldown = 900, hideOnCooldown = true,
      cooldownTalent = { ids = { 12312, 12803 }, ranks = { 330, 660 } }, -- Improved Shield Wall
      stances = { DEFENSIVE } },
    { key = "laststand", id = 12975, names = { "Last Stand", "Letztes Gefecht" },
      combatOnly = true, noTarget = true, cooldown = 180, hideOnCooldown = true },
    { key = "challengingshout", id = 1161, names = { "Challenging Shout", "Herausforderungsruf" },
      combatOnly = true, noTarget = true, cooldown = 600, hideOnCooldown = true },
    { key = "intimidatingshout", id = 5246, names = { "Intimidating Shout", "Drohruf" },
      combatOnly = true, closeRange = true, cooldown = 180, hideOnCooldown = true },
    { key = "concussionblow", id = 12809, names = { "Concussion Blow", "Erschütternder Schlag" },
      combatOnly = true, meleeRange = true, cooldown = 45, hideOnCooldown = true },
    { key = "disarm", id = 676, names = { "Disarm", "Entwaffnen" },
      combatOnly = true, meleeRange = true, cooldown = 60, hideOnCooldown = true, stances = { DEFENSIVE },
      cooldownTalent = { ids = { 12313, 12804, 12807 }, ranks = { 7, 13, 20 } } },
    { key = "taunt", id = 355, names = { "Taunt", "Spott" },
      combatOnly = true, meleeRange = true, cooldown = 10, hideOnCooldown = true, stances = { DEFENSIVE } },
    { key = "mockingblow", id = 694, names = { "Mocking Blow", "Spöttischer Schlag" },
      combatOnly = true, meleeRange = true, cooldown = 120, hideOnCooldown = true, stances = { BATTLE } },
    { key = "pummel", id = 6552, names = { "Pummel", "Zuschlagen" },
      combatOnly = true, meleeRange = true, cooldown = 10, hideOnCooldown = true, stances = { BERSERKER } },
    { key = "shieldbash", id = 72, names = { "Shield Bash", "Schildhieb" },
      combatOnly = true, needsShield = true, meleeRange = true, cooldown = 12, hideOnCooldown = true,
      stances = { BATTLE, DEFENSIVE } },
    { key = "intercept", id = 20252, names = { "Intercept", "Abfangen" },
      combatOnly = true, meleeRange = true, cooldown = 30, hideOnCooldown = true, stances = { BERSERKER },
      cooldownTalent = { ids = { 20504, 20505 }, ranks = { 5, 10 } } }, -- Improved Intercept
    -- Reckless Swings (Fury talent, new in Forever): 25% of base health for
    -- your next 4 melee attacks giving 5 extra Rage, 15s cooldown, every
    -- stance. Found by its spell ID (so any client language works); the icon
    -- is a last resort if the spell ever gets another ID.
    { key = "recklessswings", id = 1329555, names = { "Reckless Swings" }, iconID = 132334,
      combatOnly = true, noTarget = true, cooldown = 15, hideOnCooldown = true },
    -- Spearing Strike (Arms talent, new in Forever; changed Dec 2026): melee
    -- attack that now GIVES 15 Rage (it used to cost 15), 20s cooldown,
    -- Battle Stance. Bonus damage vs Giants, Dragonkin, mounted targets and
    -- physical absorbs. Its spell ID isn't public yet, so it is found in the
    -- spellbook by name, or by its icon (INV_Spear_01) in other languages;
    -- once found, the real spell ID is used.
    { key = "spearingstrike", id = 0, names = { "Spearing Strike" }, iconID = 135124,
      combatOnly = true, meleeRange = true, cooldown = 20, hideOnCooldown = true,
      stances = { BATTLE } },
}

local M = {
    abilities = ABILITIES,
    stances = STANCES,
    defaults = {
        enabled = true,
        iconSize = 52,
        spacing = 8,
        vertical = false, -- true: icons in a column, names on the right
        pulse = true,     -- icons gently pulse while the ability is ready
        alwaysShow = false, -- every enabled ability stays on screen, greyed out when it can't be used now
        hideOnCooldown = false, -- true: no ability is shown (greyed out) while it is on cooldown
        showLabels = true, -- ability name next to each icon
        point = { "CENTER", "CENTER", 0, 120 },
        -- true: every ability has its own position (db.points); false: all
        -- icons sit together in one row/column that moves as a whole.
        individual = false,
        points = {},      -- ability key -> { x, y } from the screen centre
        show = { overpower = true, revenge = true, execute = true, victoryrush = true, battleshout = true, shieldblock = true, rend = false,
                  demoshout = false, thunderclap = false, sunder = false,
                  bloodthirst = false, mortalstrike = false, whirlwind = false, deathwish = false,
                  sweepingstrikes = false, shieldslam = false },
        -- Also show an ability in a stance where it can't be used (so you can
        -- switch and use it). Per ability, per stance; only the stances the
        -- ability doesn't work in matter.
        stanceShow = {
            overpower   = { defensive = false, berserker = false },
            revenge     = { battle = false, berserker = false },
            execute     = { defensive = false },
            victoryrush = { defensive = false },
            shieldblock = { battle = false, berserker = false },
            rend        = { berserker = false },
            thunderclap = { defensive = false, berserker = false },
            whirlwind   = { battle = false, defensive = false },
        },
        immune = {},      -- ability key -> { [npcID] = true } mobs it can't affect
        immuneNames = {}, -- the same by mob name (when the game hides the GUID)
    },
}

-- Shared by the Reactive Alerts files.
ns.Alerts = {
    M = M,
    ABILITIES = ABILITIES,
    STANCES = STANCES,
    STANCE_KEY = STANCE_KEY,
    icons = {}, -- one per ability, in ABILITIES order (filled by Core.lua)
}
