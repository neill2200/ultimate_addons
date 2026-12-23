local _, ns = ...
if ns.skip then return end
-- Ultimate Rogue - settings pages
-- The rogue modules' pages in Ultimate Combat's settings window (/uc config).

local UC = UltimateCombat
local UI = UC.SettingsUI
local ToggleModule, Percent, StepScale = UI.ToggleModule, UI.Percent, UI.StepScale

local function AlertEntries()
    local L, al = UC.L, UC.modules.Alerts
    local function Apply() if al.ApplySettings then al:ApplySettings() end end
    -- Ability names come from the game, in its language.
    local function AbilityName(key)
        for _, ab in ipairs(al.abilities) do
            if ab.key == key then return ab.name or UC.GetSpellName(ab.id) or ab.names[1] end
        end
        return key
    end
    local e = {
        { kind = "check", text = L.S_ENABLED, checked = al.enabled,
          func = function() ToggleModule("Alerts", not al.enabled) end },
        { kind = "button", text = al.moving and L.S_MOVE_STOP or L.S_MOVE_THIS, tip = L.S_MOVE_THIS_TIP,
          func = function() al:SetMoving(not al.moving) end },
        { kind = "button", text = L.S_AL_TEST, func = function() al:Test() end },
        { kind = "check", text = L.S_PULSE, tip = L.S_PULSE_TIP, checked = al.db.pulse,
          func = function() al.db.pulse = not al.db.pulse end },
        { kind = "check", text = L.S_SHOW_LABELS, checked = al.db.showLabels,
          func = function() al.db.showLabels = not al.db.showLabels; Apply() end },
        { kind = "stepper", text = L.S_ICON_SIZE, display = tostring(al.db.iconSize),
          change = function(d)
              al.db.iconSize = math.max(32, math.min(96, al.db.iconSize + d * 4))
              Apply()
          end },
        { kind = "section", text = L.S_LAYOUT },
        { kind = "radio", text = L.S_HORIZONTAL, checked = not al.db.vertical,
          func = function() al.db.vertical = false; Apply() end },
        { kind = "radio", text = L.S_VERTICAL, checked = al.db.vertical,
          func = function() al.db.vertical = true; Apply() end },
        { kind = "section", text = L.S_ABILITIES },
    }
    for _, ab in ipairs(al.abilities) do
        local name = ab.name or UC.GetSpellName(ab.id) or ab.key
        e[#e + 1] = { kind = "check",
                      text = name,
                      icon = (ab.name and UC.GetSpellIcon(ab.name)) or UC.GetSpellIcon(ab.id) or 134400,
                      tip = string.format(L["S_AL_TIP_" .. ab.key:upper()], name),
                      checked = al.db.show[ab.key],
                      func = function() al.db.show[ab.key] = not al.db.show[ab.key] end }
    end
    e[#e + 1] = { kind = "label", text = L.S_AL_LEARNED_TIP }
    return e
end

local function ComboEntries()
    local L, cp = UC.L, UC.modules.ComboPoints
    local function Apply() if cp.Refresh then cp:Refresh() end end
    return {
        { kind = "check", text = L.S_ENABLED, checked = cp.enabled,
          func = function() ToggleModule("ComboPoints", not cp.enabled) end },
        { kind = "button", text = cp.moving and L.S_MOVE_STOP or L.S_MOVE_THIS, tip = L.S_MOVE_THIS_TIP,
          func = function() cp:SetMoving(not cp.moving) end },
        UI.TestButton({ "ComboPoints" }),

        { kind = "section", text = L.S_CP_NAMEPLATE },
        { kind = "check", text = L.S_ON_NAMEPLATE, tip = L.S_ON_NAMEPLATE_TIP,
          checked = cp.db.onNameplate,
          func = function() cp.db.onNameplate = not cp.db.onNameplate; Apply() end },
        { kind = "stepper", text = L.S_PLATE_SIZE, display = Percent(cp.db.plateScale),
          disabled = not cp.db.onNameplate,
          change = function(d) cp.db.plateScale = StepScale(cp.db.plateScale, d); Apply() end },

        { kind = "section", text = L.S_CP_FRAME },
        { kind = "label", text = L.S_CP_FRAME_INFO_MOVE },
        { kind = "stepper", text = L.S_SIZE, display = Percent(cp.db.scale),
          change = function(d) cp.db.scale = StepScale(cp.db.scale, d); Apply() end },
        { kind = "check", text = L.S_HIDE_OOC, tip = L.S_HIDE_OOC_TIP, checked = cp.db.hideOOC,
          func = function() cp.db.hideOOC = not cp.db.hideOOC; Apply() end },

        { kind = "section", text = L.S_CP_ENERGY },
        { kind = "check", text = L.S_SHOW_ENERGY, checked = cp.db.showEnergy,
          func = function() cp.db.showEnergy = not cp.db.showEnergy; Apply() end },

        { kind = "section", text = L.S_CP_GAME },
        { kind = "check", text = L.S_HIDE_GAME_COMBO, tip = L.S_HIDE_GAME_COMBO_TIP,
          checked = cp.db.hideGameCombo,
          func = function() cp.db.hideGameCombo = not cp.db.hideGameCombo; Apply() end },
    }
end

local function PoisonEntries()
    local L, po = UC.L, UC.modules.PoisonReminder
    local function Apply() if po.Refresh then po:Refresh() end end
    local e = {
        { kind = "check", text = L.S_ENABLED, checked = po.enabled,
          func = function() ToggleModule("PoisonReminder", not po.enabled) end },
        { kind = "button", text = po.moving and L.S_MOVE_STOP or L.S_MOVE_THIS, tip = L.S_MOVE_THIS_TIP,
          func = function() po:SetMoving(not po.moving) end },
        UI.TestButton({ "PoisonReminder" }),
        { kind = "stepper", text = L.S_SIZE, display = Percent(po.db.scale),
          change = function(d) po.db.scale = StepScale(po.db.scale, d); Apply() end },
        { kind = "stepper", text = L.S_PO_WARN, tip = L.S_PO_WARN_TIP,
          display = po.db.warnMinutes > 0 and string.format(L.S_MINUTES, po.db.warnMinutes) or L.OFF,
          change = function(d)
              po.db.warnMinutes = math.max(0, math.min(30, po.db.warnMinutes + d))
              Apply()
          end },
    }
    -- Main hand and off hand each have their own switch.
    for _, key in ipairs({ "main", "off" }) do
        local h = po.db.hands[key]
        e[#e + 1] = { kind = "section", text = L["S_PO_" .. key:upper()] }
        e[#e + 1] = { kind = "check", text = L["S_PO_CHECK_" .. key:upper()], checked = h.enabled,
                      func = function() h.enabled = not h.enabled; Apply() end }
    end
    return e
end

UC:RegisterSettingsPage({ key = "alerts", title = "S_ALERTS", build = AlertEntries,
                          order = 10, module = true, class = "ROGUE" })
UC:RegisterSettingsPage({ key = "combo", title = "MOD_ComboPoints", build = ComboEntries,
                          order = 20, module = true, class = "ROGUE" })
UC:RegisterSettingsPage({ key = "poison", title = "MOD_PoisonReminder", build = PoisonEntries,
                          order = 60, module = true, class = "ROGUE" })
