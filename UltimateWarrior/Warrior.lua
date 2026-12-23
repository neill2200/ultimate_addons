-- Ultimate Warrior - class module of Ultimate Combat
-- Tells Ultimate Combat what is special about warriors. The shared features
-- (combat text, announcer, weapon skill, level-up banner, minimap button,
-- settings window) live in Ultimate Combat; this addon adds the warrior
-- modules (ability alerts, momentum) and their settings pages.

local ADDON_NAME, ns = ...
if ns.skip then return end
local UC = UltimateCombat

local VERSION = "2.3.14"

UC:RegisterClass("WARRIOR", {
    addon = ADDON_NAME,
    title = "Ultimate Warrior",
    version = VERSION,
    api = 1,
    color = "c79c6e",
    rgb = { 0.78, 0.61, 0.43 },
    savedVariable = "UltimateWarriorDB",
    -- Icon on its card in the settings, if the game has no round class emblems.
    cardIcon = "Interface\\Icons\\ClassIcon_Warrior",
    -- Emblem in the settings window's top-left corner.
    logo = "Interface\\AddOns\\UltimateWarrior\\Media\\Logo",
    minimapAngle = 210,
    slash = { "/uw", "/ultimatewarrior" },

    -- Shown in Ultimate Combat's "What's new" window (see Changelog.lua).
    changelog = ns.changelog,

    -- Extra slash commands (/uc <name> or /uw <name>).
    commands = {
        -- Prints every momentum gain and its reason.
        momentum = function()
            local mo = UC.modules.Momentum
            if mo and mo.ToggleDebug then mo:ToggleDebug() end
        end,
        -- Prints what the immune detection of Rend & co. sees.
        immune = function()
            local alerts = UC.modules.Alerts
            if alerts and alerts.ToggleImmuneDebug then alerts:ToggleImmuneDebug() end
        end,
        -- One short line about Rend on your target (mob, timer, shown or hidden).
        rend = function()
            local alerts = UC.modules.Alerts
            if alerts and alerts.ToggleRendDebug then alerts:ToggleRendDebug() end
        end,
        -- One short line about Overpower (stance, Bloodthrill, shown or hidden).
        overpower = function()
            local alerts = UC.modules.Alerts
            if alerts and alerts.ToggleOverpowerDebug then alerts:ToggleOverpowerDebug() end
        end,
        -- What the game says about Overpower: usable, cooldown, combo points.
        opcheck = function()
            local alerts = UC.modules.Alerts
            if alerts and alerts.ToggleUsableDebug then alerts:ToggleUsableDebug() end
        end,
        -- One short line about Execute (stance, target health, game answers, shown or hidden).
        execute = function()
            local alerts = UC.modules.Alerts
            if alerts and alerts.ToggleExecuteDebug then alerts:ToggleExecuteDebug() end
        end,
        -- Revenge: every block, dodge or parry seen, and one short line (stance, trigger, shown or hidden).
        revenge = function()
            local alerts = UC.modules.Alerts
            if alerts and alerts.ToggleRevengeDebug then alerts:ToggleRevengeDebug() end
        end,
        -- Gore Drinker: what starts it, each use, and what the game shows.
        gore = function()
            local gd = UC.modules.GoreDrinker
            if gd and gd.ToggleDebug then gd:ToggleDebug() end
        end,
        -- Shows which abilities the alerts found and with which spell ID.
        check = function()
            local alerts = UC.modules.Alerts
            if alerts and alerts.Report then alerts:Report() else UC:Print(UC.L.ALERTS_NOT_LOADED) end
        end,
    },
    help = {
        { "check    ", "CMD_CHECK" },
        { "immune   ", "CMD_IMMUNE" },
        { "rend     ", "CMD_REND" },
        { "overpower", "CMD_OVERPOWER" },
        { "opcheck  ", "CMD_OPCHECK" },
        { "execute  ", "CMD_EXECUTE" },
        { "revenge  ", "CMD_REVENGE" },
        { "gore     ", "CMD_GORE" },
        { "momentum ", "CMD_MOMENTUM" },
    },

    -- Kill tracker: kills by Execute count as finishing blows (info.byFinisher);
    -- the announcer plays "Executed" for them.
    finishers = { ids = { 5308 }, names = { "Execute" } },

    combatText = {
        -- Spells that don't hit the target directly (English and German, plus
        -- the client's language from the IDs below).
        nonDamage = {
            "Battle Shout", "Schlachtruf", "Shield Block", "Schildblock",
            "Bloodrage", "Blutrausch", "Berserker Rage", "Berserkerwut",
            "Demoralizing Shout", "Demoralisierender Ruf", "Sunder Armor", "Rüstung zerreißen",
            "Taunt", "Spott", "Charge", "Sturmangriff", "Rend", "Verwunden",
            "Battle Stance", "Kampfhaltung", "Defensive Stance", "Verteidigungshaltung",
            "Berserker Stance", "Berserkerhaltung",
        },
        -- Battle Shout, Shield Block, Bloodrage, Berserker Rage, Demoralizing Shout,
        -- Sunder Armor, Taunt, Charge, Rend and the three stances.
        nonDamageIDs = { 6673, 2565, 2687, 18499, 1160, 7386, 355, 100, 772, 2457, 71, 2458 },
        -- Heroic Strike and Cleave go off with the next swing.
        queued = { 78, 845 },
        sample = { id = 12294, name = "Mortal Strike" },
    },

    -- Defense bar of the weapon skill: Defensive Stance's icon.
    weaponSkill = { defenseIconSpell = 71 },

    levelUp = {
        stats = {
            { key = "executes", label = "LVL_EXECUTES", example = 6 },
        },
        lines = { { "time", "kills", "executes", "streak" } },
        OnKill = function(info, s)
            if info.byFinisher then s.executes = (s.executes or 0) + 1 end
        end,
    },
})
