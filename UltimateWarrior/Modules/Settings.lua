local _, ns = ...
if ns.skip then return end
-- Ultimate Warrior - settings pages
-- The warrior modules' pages in Ultimate Combat's settings window (/uc config).

local UC = UltimateCombat
local UI = UC.SettingsUI
local ToggleModule = UI.ToggleModule

-- Ability names come from the game, so they appear in the client's language.
local FALLBACK_NAMES = {
    overpower = "Overpower", revenge = "Revenge", execute = "Execute",
    victoryrush = "Victory Rush", battleshout = "Battle Shout", shieldblock = "Shield Block",
    rend = "Rend", demoshout = "Demoralizing Shout", thunderclap = "Thunder Clap", sunder = "Sunder Armor",
    bloodthirst = "Bloodthirst", mortalstrike = "Mortal Strike", whirlwind = "Whirlwind", deathwish = "Death Wish",
    sweepingstrikes = "Sweeping Strikes", shieldslam = "Shield Slam",
    bloodrage = "Bloodrage", berserkerrage = "Berserker Rage", recklessness = "Recklessness",
    retaliation = "Retaliation", shieldwall = "Shield Wall", laststand = "Last Stand",
    challengingshout = "Challenging Shout", intimidatingshout = "Intimidating Shout",
    concussionblow = "Concussion Blow", disarm = "Disarm", taunt = "Taunt", mockingblow = "Mocking Blow",
    pummel = "Pummel", shieldbash = "Shield Bash", intercept = "Intercept",
    recklessswings = "Reckless Swings", spearingstrike = "Spearing Strike",
    slam = "Slam",
}

local function AbilityLabel(ab)
    return ab.name or UC.GetSpellName(ab.id) or FALLBACK_NAMES[ab.key] or ab.key
end

local function AbilityIcon(ab)
    return (ab.name and UC.GetSpellIcon(ab.name)) or UC.GetSpellIcon(ab.id) or ab.iconID or 134400
end

local function AlertEntries()
    local L, alerts = UC.L, UC.modules.Alerts
    local e = {
        { kind = "check", text = L.S_ENABLED, tip = L.S_ALERTS_NP_TIP, checked = alerts.enabled,
          func = function() ToggleModule("Alerts", not alerts.enabled) end },
        UI.MoveButton(alerts),
        { kind = "check", text = L.S_MOVE_SEPARATE, tip = L.S_MOVE_SEPARATE_TIP,
          checked = alerts.db.individual,
          func = function() alerts:SetIndividual(not alerts.db.individual) end },
        { kind = "button", text = L.S_TEST, func = function() alerts:Test() end },
        { kind = "check", text = L.S_PULSE, tip = L.S_PULSE_TIP, checked = alerts.db.pulse,
          func = function() alerts.db.pulse = not alerts.db.pulse end },
        { kind = "check", text = L.S_ALWAYS_SHOW, tip = L.S_ALWAYS_SHOW_TIP, checked = alerts.db.alwaysShow,
          func = function() alerts.db.alwaysShow = not alerts.db.alwaysShow end },
        { kind = "check", text = L.S_HIDE_CD, tip = L.S_HIDE_CD_TIP, checked = alerts.db.hideOnCooldown,
          func = function() alerts.db.hideOnCooldown = not alerts.db.hideOnCooldown end },
        { kind = "check", text = L.S_SHOW_LABELS, checked = alerts.db.showLabels,
          func = function()
              alerts.db.showLabels = not alerts.db.showLabels
              if alerts.ApplySettings then alerts:ApplySettings() end
          end },
        { kind = "stepper", text = L.S_ICON_SIZE, display = tostring(alerts.db.iconSize),
          change = function(d)
              alerts.db.iconSize = math.max(32, math.min(96, alerts.db.iconSize + d * 4))
              if alerts.ApplySettings then alerts:ApplySettings() end
          end },
        { kind = "section", text = L.S_LAYOUT },
        { kind = "radio", text = L.S_HORIZONTAL, checked = not alerts.db.vertical,
          func = function() alerts.db.vertical = false; if alerts.ApplySettings then alerts:ApplySettings() end end },
        { kind = "radio", text = L.S_VERTICAL, checked = alerts.db.vertical,
          func = function() alerts.db.vertical = true; if alerts.ApplySettings then alerts:ApplySettings() end end },
        { kind = "section", text = L.S_ABILITIES },
    }
    for _, ab in ipairs(alerts.abilities) do
        e[#e + 1] = { kind = "check", text = AbilityLabel(ab), icon = AbilityIcon(ab),
                      spell = (ab.id and ab.id > 0) and ab.id or nil, -- hover: the game's tooltip (0 = ID not known yet)
                      checked = alerts.db.show[ab.key],
                      func = function() alerts.db.show[ab.key] = not alerts.db.show[ab.key] end }
        -- The stances this ability can't be used in: show it there too?
        local list = alerts.db.stanceShow[ab.key]
        for _, st in ipairs(alerts.OtherStances and alerts:OtherStances(ab) or {}) do
            if list then
                e[#e + 1] = { kind = "check", inline = true, indent = 28,
                              text = UC.GetSpellName(st.id) or st.key,
                              icon = UC.GetSpellIcon(st.id) or 134400,
                              tip = string.format(UC.L.S_STANCE_TIP, AbilityLabel(ab),
                                                  UC.GetSpellName(st.id) or st.key),
                              checked = list[st.key],
                              disabled = not alerts.db.show[ab.key],
                              func = function() list[st.key] = not list[st.key] end }
            end
        end
    end
    return e
end

local function MomentumEntries()
    local L, mo = UC.L, UC.modules.Momentum
    return {
        { kind = "check", text = L.S_ENABLED, checked = mo.enabled,
          func = function() ToggleModule("Momentum", not mo.enabled) end },
        UI.MoveButton(mo),
        { kind = "button", text = L.S_TEST, func = function() mo:Test() end },
        { kind = "check", text = L.S_MOM_TEXT, checked = mo.db.showText,
          func = function() mo.db.showText = not mo.db.showText end },
        { kind = "stepper", text = L.S_MOM_WIDTH, display = tostring(mo.db.width),
          change = function(d)
              mo.db.width = math.max(120, math.min(500, mo.db.width + d * 20))
              if mo.ApplySettings then mo:ApplySettings() end
          end },
        { kind = "stepper", text = L.S_MOM_THICK, display = tostring(mo.db.thickness),
          change = function(d)
              mo.db.thickness = math.max(6, math.min(40, mo.db.thickness + d * 2))
              if mo.ApplySettings then mo:ApplySettings() end
          end },
        { kind = "section", text = L.S_LAYOUT },
        { kind = "radio", text = L.S_HORIZONTAL, checked = not mo.db.vertical,
          func = function() mo.db.vertical = false; mo:ApplySettings() end },
        { kind = "radio", text = L.S_VERTICAL, checked = mo.db.vertical,
          func = function() mo.db.vertical = true; mo:ApplySettings() end },
        -- Where the stage name goes: above/below, or left/right when vertical.
        { kind = "section", text = L.S_MOM_TEXT_POS },
        { kind = "radio", text = mo.db.vertical and L.S_POS_LEFT or L.S_POS_TOP,
          checked = mo.db.textSide ~= "after",
          func = function() mo.db.textSide = "before"; mo:ApplySettings() end },
        { kind = "radio", text = mo.db.vertical and L.S_POS_RIGHT or L.S_POS_BOTTOM,
          checked = mo.db.textSide == "after",
          func = function() mo.db.textSide = "after"; mo:ApplySettings() end },
    }
end

local function GoreEntries()
    local L, gd = UC.L, UC.modules.GoreDrinker
    local function apply() if gd.ApplySettings then gd:ApplySettings() end end
    return {
        { kind = "check", text = L.S_ENABLED, checked = gd.enabled,
          func = function() ToggleModule("GoreDrinker", not gd.enabled) end },
        UI.MoveButton(gd),
        { kind = "button", text = L.S_TEST, func = function() gd:Test() end },
        { kind = "stepper", text = L.S_ICON_SIZE, display = tostring(gd.db.iconSize),
          change = function(d)
              gd.db.iconSize = math.max(24, math.min(128, gd.db.iconSize + d * 4))
              apply()
          end },
        { kind = "check", text = L.S_GORE_TIME, checked = gd.db.showTime,
          func = function() gd.db.showTime = not gd.db.showTime end },
        { kind = "check", text = L.S_GORE_PIPS, tip = L.S_GORE_PIPS_TIP, checked = gd.db.showPips,
          func = function() gd.db.showPips = not gd.db.showPips end },
        { kind = "check", text = L.S_GORE_ALWAYS, tip = L.S_GORE_ALWAYS_TIP, checked = gd.db.alwaysShow,
          func = function() gd.db.alwaysShow = not gd.db.alwaysShow end },
    }
end

UC:RegisterSettingsPage({ key = "alerts", title = "S_ALERTS", build = AlertEntries,
                          order = 10, module = true, class = "WARRIOR" })
UC:RegisterSettingsPage({ key = "momentum", title = "S_MOMENTUM", build = MomentumEntries,
                          order = 34, module = true, class = "WARRIOR" })
UC:RegisterSettingsPage({ key = "goredrinker",
                          title = function() return UC.GetSpellName(1323967) or "Gore Drinker" end,
                          build = GoreEntries, order = 12, module = true, class = "WARRIOR" })
