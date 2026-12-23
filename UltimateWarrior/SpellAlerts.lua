local _, ns = ...
if ns.skip then return end
-- Ultimate Warrior - Spell Alerts
-- Names the abilities for Ultimate Combat's spell alerts (glowing crescents
-- around the character). Ultimate Combat does the display, the images and the
-- settings; Modules\ReactiveAlerts\Core.lua tells it when they are ready.

local UC = UltimateCombat
if not (UC and UC.spellAlertAPI and UC.spellAlertAPI >= 1) then return end

UC:RegisterSpellAlerts("WARRIOR", {
    abilities = { -- most important first
        { key = "overpower", spellID = 7384 },
        { key = "execute",   spellID = 5308 },
        { key = "revenge",   spellID = 6572 },
        { key = "victoryrush", spellID = 402927 },
    },
})
