local _, ns = ...
if ns.skip then return end
-- Ultimate Warrior - Reactive Alerts module
-- Big icons when Overpower, Revenge, Execute or Victory Rush become usable,
-- plus reminders and cooldown alerts (see Abilities.lua for the full list).
-- This file: the icons and their layout, deciding every 0.1s what to show,
-- and the module interface. Loaded last of the Reactive Alerts files.

local UC = UltimateCombat
local A = ns.Alerts
local M, ABILITIES, STANCES, icons = A.M, A.ABILITIES, A.STANCES, A.icons

-- From Targets.lua
local IdentityPending, TargetImmune, TargetHasDebuff, TargetFar =
    A.IdentityPending, A.TargetImmune, A.TargetHasDebuff, A.TargetFar
-- From Triggers.lua
local CurrentStance, WrongStance, WatchTargetDeath, UpdateBuffProc =
    A.CurrentStance, A.WrongStance, A.WatchTargetDeath, A.UpdateBuffProc
local VictoryRushState, NotEnoughRage, CooldownLeft, HidesOnCooldown =
    A.VictoryRushState, A.NotEnoughRage, A.CooldownLeft, A.HidesOnCooldown
local TargetHealthFraction, LowHealthAlpha, ProcActive, NoteKill =
    A.TargetHealthFraction, A.LowHealthAlpha, A.ProcActive, A.NoteKill
local SpellUsable, FindRank = A.SpellUsable, A.FindRank
local BuffProcActive, ProcTimeLeft, BuffPresent = A.BuffProcActive, A.ProcTimeLeft, A.BuffPresent
-- From Debug.lua
local DebugRendWhy, RendStatusLine, DebugExecuteLine, DebugOverpowerLine =
    A.DebugRendWhy, A.RendStatusLine, A.DebugExecuteLine, A.DebugOverpowerLine
local DebugRevengeLine, DebugUsableLine = A.DebugRevengeLine, A.DebugUsableLine

-- The Victory Rush entry (its window needs the kill watch, see Refresh).
local VICTORY_RUSH
for _, ab in ipairs(ABILITIES) do if ab.key == "victoryrush" then VICTORY_RUSH = ab end end

local container
local preview = false  -- frames unlocked: show everything for positioning
local TEST_TIME = 8
local testUntil        -- test button: show the alerts as if they were ready
local elapsedSinceUpdate = 0
local targetCount = 0 -- goes up with every new target (see LimitInWrongStance)
local lookAgain = false -- an event below came in: check again on the next frame

-- Something that can make an ability ready or end it. They only make the addon
-- look again; whether it is ready is always the game's answer. Rage and combo
-- points come with UNIT_POWER_UPDATE, a dodge with UNIT_COMBAT.
local LOOK_AGAIN = {
    SPELL_UPDATE_USABLE = true, SPELL_UPDATE_COOLDOWN = true, UNIT_POWER_UPDATE = true,
    PLAYER_TARGET_CHANGED = true, UPDATE_SHAPESHIFT_FORM = true,
    UNIT_SPELLCAST_SUCCEEDED = true, UNIT_COMBAT = true,
}
local warnedHidden = false

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------

local function CreateIcon(parent, ability)
    local f = CreateFrame("Frame", nil, parent)

    -- The picture part (icon, border, cooldown number) sits on its own
    -- child frame, so only it pulses - the name below/above stays still.
    local art = CreateFrame("Frame", nil, f)
    art:SetAllPoints()
    f.art = art

    f.tex = art:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93) -- trim the default icon border

    -- Thin warrior-brown frame around the icon.
    f.border = art:CreateTexture(nil, "BACKGROUND")
    f.border:SetPoint("TOPLEFT", -2, 2)
    f.border:SetPoint("BOTTOMRIGHT", 2, -2)
    f.border:SetColorTexture(0.78, 0.61, 0.43, 1)

    f.cd = art:CreateFontString(nil, "OVERLAY", "NumberFontNormalHuge")
    f.cd:SetPoint("CENTER")

    -- Stack count (Sunder Armor): how many the target has, e.g. "3".
    f.count = art:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.count:SetPoint("BOTTOMLEFT", 3, 3)
    f.count:Hide()

    -- Small stance icon in the corner: "switch to this stance to use it".
    f.stance = art:CreateTexture(nil, "OVERLAY")
    f.stance:SetPoint("BOTTOMRIGHT", 4, -4)
    f.stance:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.stance:Hide()
    f.stanceBorder = art:CreateTexture(nil, "BORDER")
    f.stanceBorder:SetPoint("TOPLEFT", f.stance, "TOPLEFT", -1, 1)
    f.stanceBorder:SetPoint("BOTTOMRIGHT", f.stance, "BOTTOMRIGHT", 1, -1)
    f.stanceBorder:SetColorTexture(0, 0, 0, 1)
    f.stanceBorder:Hide()

    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)

    -- Gentle pulse of the icon while the ability is ready.
    f.pulse = art:CreateAnimationGroup()
    f.pulse:SetLooping("BOUNCE")
    local a = f.pulse:CreateAnimation("Scale")
    a:SetScale(1.12, 1.12)
    a:SetDuration(0.45)
    a:SetSmoothing("IN_OUT")

    -- Single icons can be dragged while "move each ability separately" is on.
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if M.db.individual and preview then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if not M.db.individual then return end
        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if cx and ux then
            M.db.points[self.ability.key] = { (cx * s - ux) / s, (cy * s - uy) / s }
        end
        M:ApplySettings()
    end)

    f.ability = ability
    f:Hide()
    return f
end

-- Lay out the visible icons side by side, centred. Names alternate below
-- and above the icons (1st below, 2nd above, ...) so long names don't overlap.
local LABEL_SPACE = 18

-- Where an ability sits when it has no position of its own yet: in a row
-- (or column) around the group's position, so switching modes looks the same.
local function DefaultPoint(index)
    local db = M.db
    local p = db.point or { "CENTER", "CENTER", 0, 120 }
    local step = db.iconSize + db.spacing
    local off = (index - (#icons + 1) / 2) * step
    if db.vertical then return { p[3] or 0, (p[4] or 0) - off } end
    return { (p[3] or 0) + off, p[4] or 0 }
end

local function Layout()
    local db = M.db
    local shown = {}
    for _, f in ipairs(icons) do
        if f:IsShown() then table.insert(shown, f) end
    end
    local total = #shown * db.iconSize + math.max(0, #shown - 1) * db.spacing
    -- Names on or off (setting); without names no room is kept for them.
    for _, f in ipairs(icons) do f.label:SetShown(db.showLabels) end
    local labelSpace = db.showLabels and LABEL_SPACE or 0

    if db.individual then
        -- Every icon at its own spot (also while hidden, so it is ready).
        container:SetSize(1, 1)
        for i, f in ipairs(icons) do
            local pt = db.points[f.ability.key] or DefaultPoint(i)
            f:ClearAllPoints()
            f:SetPoint("CENTER", UIParent, "CENTER", pt[1], pt[2])
            f.label:ClearAllPoints()
            if db.vertical then
                f.label:SetPoint("LEFT", f, "RIGHT", 8, 0)
            else
                f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)
            end
        end
        return
    end

    if db.vertical then
        -- One column from the top; each name to the right of its icon.
        container:SetSize(db.iconSize, math.max(total, db.iconSize))
        local y = 0
        for _, f in ipairs(shown) do
            f:ClearAllPoints()
            f:SetPoint("TOP", container, "TOP", 0, -y)
            f.label:ClearAllPoints()
            f.label:SetPoint("LEFT", f, "RIGHT", 8, 0)
            y = y + db.iconSize + db.spacing
        end
        return
    end

    container:SetSize(math.max(total, db.iconSize), db.iconSize + labelSpace * 2)
    local x = -total / 2
    for i, f in ipairs(shown) do
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", container, "TOP", x, -labelSpace)
        f.label:ClearAllPoints()
        if i % 2 == 1 then
            f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)
        else
            f.label:SetPoint("BOTTOM", f, "TOP", 0, 3)
        end
        x = x + db.iconSize + db.spacing
    end
end

-- Can this ability be used right now? Asked by the icons and by Ultimate
-- Combat's spell alerts. Returns
--   show        it is ready (or only cooling down, see cdText)
--   needStance  only after switching to its stance
--   cdText      cooldown left in seconds, "" when there is none
--   hidden      true: the game hides the answer, which is then in "answer"
--   answer      the game's hidden yes/no - never compare or test it
--   curveAlpha  hidden number from the game: the icon's alpha
local function AbilityState(ab, now, stance, wrongStance, hasTarget, inCombat)
    if not (ab.name and (hasTarget or ab.noTarget)
            and (not ab.combatOnly or inCombat)
            and (not ab.needsShield or UC.HasShieldEquipped())
            and (not ab.meleeRange or not hasTarget or UC.InMeleeRange(ab.name) ~= false)
            and (not ab.closeRange or not hasTarget or not TargetFar())
            -- In a stance the ability isn't meant for, only when the player
            -- asked for it there - even if the game says "usable" (Overpower
            -- with Bloodthrill is usable in every stance).
            and not (wrongStance and not M:ShowInStance(ab, stance))) then
        return false, false, "", false
    end

    -- Ready, unless it is still cooling down: then hidden or with the seconds left.
    local function WithCooldown(needStance)
        local left = CooldownLeft(ab, now)
        if left <= 0 then return true, needStance, "", false end
        if HidesOnCooldown(ab) then return false, needStance, "", false end
        return true, needStance, string.format("%.0f", math.ceil(left)), false
    end

    -- The game's answer decides. For Overpower that includes Bloodthrill: no
    -- dodge, timer or buff has to be seen by the addon.
    local usable = SpellUsable(ab)
    if wrongStance and not UC.Clean(usable) then
        -- Needs another stance: the game can't tell us, so use the
        -- trigger the addon saw itself; rage is checked separately.
        if ab.proc == "lowHealth" and TargetHealthFraction() == nil then
            -- Health hidden (in combat): the game fades the icon by
            -- the curve's result.
            local a = not NotEnoughRage(ab) and not UC.Clean(UnitIsDead("target")) and LowHealthAlpha()
            if UC.IsSecret(a) or (a ~= nil and a ~= false) then return true, true, "", false, nil, a end
        elseif ProcActive(ab, now) and not NotEnoughRage(ab) then
            return WithCooldown(true)
        end
    elseif UC.IsSecret(usable) then
        -- Game hides the answer: let it drive the visibility.
        -- It doesn't tell the cooldown either (Revenge stays "usable"
        -- while you block nonstop), so our own timer covers that:
        -- hidden, or greyed out with the seconds left.
        local show, _, cdText = WithCooldown(false)
        if show then return true, false, cdText, true, usable end
    elseif UC.Clean(usable) then
        -- Only when you can actually use it, rage included.
        return WithCooldown(false)
    end
    return false, false, "", false
end

-- Overpower in a stance where it can't be used (shown there because the player
-- ticked that stance): it shows for the trigger's time (5s), then pauses for
-- the cooldown (5s), and shows again if it is still or again ready. So a
-- Bloodthrill buff that is refreshed all the time doesn't keep it on screen.
-- Before, it stayed away until the trigger was over - in a long fight with
-- several enemies that was only when combat ended.
-- It starts afresh with a new target, after Overpower was used (it is on
-- cooldown), and in a stance where it can be used.
-- "state" keeps the times: the icon and the spell alert each have their own.
-- Returns whether to show it, and the seconds left.
local function LimitInWrongStance(state, ab, now, show, wrongStance)
    if not wrongStance or state.stanceTarget ~= targetCount or CooldownLeft(ab, now) > 0 then
        state.stanceTarget = targetCount
        state.stanceLockUntil, state.stanceShowStart = nil, nil
        if not wrongStance or CooldownLeft(ab, now) > 0 then return show end
    end
    if not show then
        state.stanceShowStart = nil
        return false
    end
    if state.stanceLockUntil and now < state.stanceLockUntil then return false end
    state.stanceShowStart = state.stanceShowStart or now
    local time = ab.procWindow or 5
    if now - state.stanceShowStart >= time then
        state.stanceLockUntil = now + (ab.cooldown or 5)
        state.stanceShowStart = nil
        return false
    end
    return true, math.ceil(time - (now - state.stanceShowStart))
end

-- Tells Ultimate Combat's spell alerts whether an ability is ready (see
-- SpellAlerts.lua), also while its icon is switched off in the settings. In a
-- stance the ability isn't meant for, only when the player ticked that stance
-- (AbilityState checks it), the same as the icon.
local SPELL_ALERTS = { overpower = true, execute = true, revenge = true, victoryrush = true }

local function SendSpellAlert(f, ab, now, stance, wrongStance, hasTarget, inCombat)
    if not UC.SetSpellAlert then return end
    local show, cdText, hidden, answer, curveAlpha, _ = false, "", false
    if ab.learned and hasTarget
       and not UC.Clean(UnitIsDead("target")) and not UC.Clean(UnitIsDeadOrGhost("player")) then
        if ab.window and not UC.IsSecret((UC.RawSpellUsable(ab.name))) then
            -- Victory Rush: the time after a kill and its cooldown, like its icon.
            show, _, _, cdText = VictoryRushState(f, ab, hasTarget, now, wrongStance, stance)
            cdText = cdText or ""
        else
            show, _, cdText, hidden, answer, curveAlpha =
                AbilityState(ab, now, stance, wrongStance, hasTarget, inCombat)
        end
    end
    if ab.procBuff then
        ab.alertState = ab.alertState or {}
        show = LimitInWrongStance(ab.alertState, ab, now, show, wrongStance)
    end
    -- Execute in the wrong stance with the target's health hidden: the game
    -- gives a hidden number for the icon's alpha, not a yes/no to pass on.
    if UC.IsSecret(curveAlpha) or curveAlpha ~= nil then show = false end

    if not show or cdText ~= "" then
        ab.alertSent = "no" -- for the debug line
        UC:SetSpellAlert("WARRIOR", ab.key, false)
    elseif hidden then
        ab.alertSent = "hidden"
        UC:SetSpellAlert("WARRIOR", ab.key, answer) -- passed on untouched
    else
        ab.alertSent = "yes"
        UC:SetSpellAlert("WARRIOR", ab.key, true)
    end
end

local function Refresh()
    local db = M.db
    local changed = false
    local hasTarget = UC.Clean(UnitExists("target")) and UC.Clean(UnitCanAttack("player", "target"))
    local now = GetTime()
    local stance = CurrentStance()
    -- Kills only matter for Victory Rush: skip the target/nameplate scan while
    -- it is not learned, or its icon is off and there are no spell alerts.
    if VICTORY_RUSH and VICTORY_RUSH.learned
       and (db.show[VICTORY_RUSH.key] or UC.SetSpellAlert) then WatchTargetDeath() end
    -- Asked once per update instead of once per ability.
    local inCombat = UC.Clean(UnitAffectingCombat("player"))
    if testUntil and now >= testUntil then testUntil = nil end

    for _, f in ipairs(icons) do
        local ab = f.ability
        local wasShown = f:IsShown()
        local show, tintRed, cdText, hiddenMode = false, false, "", false
        local timerText = ""
        local wrongStance = WrongStance(ab, stance)
        if ab.procBuff and ab.learned then UpdateBuffProc(ab, now) end
        if SPELL_ALERTS[ab.key] then SendSpellAlert(f, ab, now, stance, wrongStance, hasTarget, inCombat) end
        local needStance = false -- shown thanks to "every stance": show the badge
        local curveAlpha         -- hidden number from the game: the icon's alpha

        if preview then
            show = db.show[ab.key]
        elseif testUntil then
            -- Test: every enabled, trained ability as a ready alert;
            -- Victory Rush with its yellow "time left" countdown.
            show = db.show[ab.key] and ab.learned and true or false
            if show and ab.window then
                timerText = string.format("%d", math.max(1, math.ceil(testUntil - now)))
            end
        elseif not ab.learned then
            -- not trained yet: never shown
        elseif ab.buff then
            -- Buff reminder: in combat, buff missing, ability learned.
            local hasBuff = M:BuffActive(ab, now)
            if db.show[ab.key] and ab.name and inCombat then
                if hasBuff == false and not (ab.coveredUntil and now < ab.coveredUntil) then
                    -- Not enough rage to cast it: don't show it yet.
                    local _, noRage = UC.RawSpellUsable(ab.name)
                    show = not UC.Clean(noRage)
                end
            end
        elseif ab.debuffTarget then
            -- Debuff reminder: attackable target in combat that doesn't have
            -- your debuff and isn't immune to it.
            if M.debugImmune and ab.key == "rend" and db.show[ab.key] then
                DebugRendWhy(ab, now, hasTarget, wrongStance)
            end
            if db.show[ab.key] and ab.name and hasTarget
               and inCombat
               and not UC.Clean(UnitIsDead("target"))
               and not IdentityPending(now)
               and not TargetImmune(ab)
               and not TargetHasDebuff(ab, now)
               and UC.InMeleeRange(ab.name) ~= false
               and not (ab.closeRange and TargetFar())
               and not (HidesOnCooldown(ab) and CooldownLeft(ab, now) > 0) then
                local usable = UC.RawSpellUsable(ab.name)
                if wrongStance then
                    -- (The game says "not usable" in the wrong stance, so
                    -- only the rage can be checked.)
                    if M:ShowInStance(ab, stance) and not NotEnoughRage(ab) then show, needStance = true, true end
                elseif UC.IsSecret(usable) then
                    hiddenMode = true
                    show = f.SetAlphaFromBoolean ~= nil
                elseif UC.Clean(usable) then
                    show = true
                end
            end
        elseif ab.window and db.show[ab.key] and ab.name
               and not UC.IsSecret((UC.RawSpellUsable(ab.name))) then
            local vrCd
            show, timerText, needStance, vrCd = VictoryRushState(f, ab, hasTarget, now, wrongStance, stance)
            timerText = timerText or ""
            cdText = vrCd or ""
            if show and cdText ~= "" and HidesOnCooldown(ab) then show, needStance, cdText = false, false, "" end
        elseif db.show[ab.key] then
            local _
            show, needStance, cdText, hiddenMode, _, curveAlpha =
                AbilityState(ab, now, stance, wrongStance, hasTarget, inCombat)
            -- Hidden answer: the game fades the icon itself, if it can.
            if hiddenMode then show = f.SetAlphaFromBoolean ~= nil end
        end

        -- /uw rend: one short line, printed when something changes.
        if ab.key == "rend" and ab.learned and hasTarget and db.show.rend then
            RendStatusLine(ab, now, show)
        end

        -- Overpower in a stance where it can't be used: only for a moment.
        if ab.procBuff then
            local left
            show, left = LimitInWrongStance(ab, ab, now, show, wrongStance)
            if wrongStance and not show then needStance = false end
            if left and left > 0 and timerText == "" then timerText = string.format("%d", left) end
        end

        -- Overpower with Bloodthrill active: never a greyed-out icon with a
        -- cooldown number. While the cooldown runs it is hidden; as soon as
        -- it can be used the icon shows, with the buff's time left.
        if show and ab.procBuff and cdText ~= "" and BuffPresent(ab, now) then
            show, cdText = false, ""
        end

        -- Overpower from Bloodthrill: the seconds left of the buff (yellow), the
        -- same as Victory Rush's window. While the cooldown runs, that shows instead.
        if show and ab.procBuff and timerText == "" and cdText == "" and BuffProcActive(ab, now) then
            local left = ProcTimeLeft(ab, now)
            if left and left > 0 then timerText = string.format("%d", math.ceil(left)) end
        end

        -- /uw execute: one short line, printed when something changes.
        if M.debugExecute and ab.key == "execute" and ab.learned and inCombat then
            DebugExecuteLine(ab, now, stance, hasTarget, wrongStance, show)
        end

        -- /uw overpower: one short line, printed when something changes.
        if M.debugOverpower and ab.key == "overpower" and ab.learned and inCombat then
            DebugOverpowerLine(ab, now, stance, wrongStance, show)
        end

        -- /uw opcheck: what the game says about Overpower, printed on change.
        if M.debugUsable and ab.key == "overpower" then
            DebugUsableLine(ab, now, stance, show)
        end

        -- /uw revenge: one short line, printed when something changes.
        if M.debugRevenge and ab.key == "revenge" and ab.learned and inCombat then
            DebugRevengeLine(ab, now, stance, wrongStance, show)
        end

        -- "Always show all abilities" (in combat only): every ability you switched
        -- on (and have learned) stays on screen. When it can't be used right now
        -- - cooldown, not enough rage, no target, wrong stance... - it is
        -- greyed out, with the cooldown time when that is known.
        local notReady = false
        if db.alwaysShow and not preview and not testUntil and db.show[ab.key] and ab.learned and ab.name
           and inCombat then
            -- ("Hide abilities while on cooldown" wins: those stay hidden.)
            if not show and not (db.hideOnCooldown and CooldownLeft(ab, now) > 0) then
                show, notReady = true, true
                tintRed, hiddenMode, needStance = false, false, false
                timerText = ""
                local left = CooldownLeft(ab, now)
                cdText = left > 0 and string.format("%.0f", math.ceil(left)) or ""
            end
        end

        if show and needStance and ab.stances then
            local size = math.floor(db.iconSize * 0.42)
            f.stance:SetSize(size, size)
            f.stance:SetTexture(UC.GetSpellIcon(ab.stances[1]) or 134400)
            f.stance:Show()
            f.stanceBorder:Show()
        else
            f.stance:Hide()
            f.stanceBorder:Hide()
        end

        if show and ab.maxStacks then
            f.count:SetText(tostring(ab.shownStacks or 0))
            f.count:Show()
        else
            f.count:Hide()
        end

        if show then
            f:Show()
            if UC.IsSecret(curveAlpha) or curveAlpha ~= nil then
                local okA = pcall(f.SetAlpha, f, curveAlpha)
                if not okA then f:SetAlpha(0) end
                f.tex:SetVertexColor(1, 1, 1)
                f.tex:SetDesaturated(false)
                f.cd:SetTextColor(1, 1, 1)
                f.cd:SetText("")
                f.pulse:Stop()
            elseif hiddenMode then
                f:SetAlphaFromBoolean((SpellUsable(ab)), 1, db.alwaysShow and 0.45 or 0)
                f.tex:SetVertexColor(1, 1, 1)
                f.tex:SetDesaturated(cdText ~= "")
                if timerText ~= "" then
                    -- Bloodthrill was seen: its seconds left, and the pulse.
                    f.cd:SetTextColor(1, 0.82, 0)
                    f.cd:SetText(timerText)
                    if not db.pulse then f.pulse:Stop()
                    elseif not f.pulse:IsPlaying() then f.pulse:Play() end
                else
                    f.cd:SetTextColor(1, 1, 1)
                    f.cd:SetText(cdText)
                    f.pulse:Stop()
                end
            else
                f:SetAlpha(notReady and 0.7 or 1)
                if tintRed then f.tex:SetVertexColor(1, 0.3, 0.3) else f.tex:SetVertexColor(1, 1, 1) end
                if cdText ~= "" or notReady then f.tex:SetDesaturated(true) else f.tex:SetDesaturated(false) end
                if timerText ~= "" then
                    f.cd:SetTextColor(1, 0.82, 0)      -- yellow: time left to use it
                    f.cd:SetText(timerText)
                else
                    f.cd:SetTextColor(1, 1, 1)         -- white: cooldown
                    f.cd:SetText(cdText)
                end
                -- Pulse while it's ready.
                local ready = not tintRed and cdText == "" and not notReady
                if ready and db.pulse and not f.pulse:IsPlaying() then
                    f.pulse:Play()
                elseif not db.pulse then
                    f.pulse:Stop()
                elseif not ready then
                    f.pulse:Stop()
                end
                f.wasReady = ready
            end
        else
            f:Hide()
            f.pulse:Stop()
            f.wasReady = false
        end

        if hiddenMode and not warnedHidden then
            warnedHidden = true
            UC:Print(UC.L.ALERTS_HIDDEN)
        end

        if wasShown ~= f:IsShown() then changed = true end
    end

    if changed then Layout() end
end

local function OnUpdate(_, elapsed)
    elapsedSinceUpdate = elapsedSinceUpdate + elapsed
    -- Every 0.1s, or right away when the game reported a change (at most 50
    -- times a second: these events often come in bursts).
    if elapsedSinceUpdate < (lookAgain and 0.02 or 0.1) then return end
    elapsedSinceUpdate = 0
    lookAgain = false
    Refresh()
end

---------------------------------------------------------------------------
-- Module interface
---------------------------------------------------------------------------

-- The enemy nameplates are how each mob is told apart (see TargetKey), so they
-- are switched on with this module. Switching the module off does NOT switch
-- them off again (the settings tooltip says so). Can't be changed in combat.
local function EnsureEnemyNameplates()
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    if not (get and set) then return end
    local ok, cur = pcall(get, "nameplateShowEnemies")
    if ok and tostring(cur) == "1" then M.pendingNameplates = false; return end
    if InCombatLockdown and InCombatLockdown() then
        M.pendingNameplates = true -- after the fight
        return
    end
    if pcall(set, "nameplateShowEnemies", "1") then
        M.pendingNameplates = false
        UC:Print(UC.L.S_NAMEPLATES_ON_MSG)
    end
end

function M:Enable()
    EnsureEnemyNameplates()
    if not container then
        container = CreateFrame("Frame", "UltimateWarriorReactiveAlerts", UIParent)
        for _, ab in ipairs(ABILITIES) do
            table.insert(icons, CreateIcon(container, ab))
        end
        UC:MakeMovable(container, self.db, function() return M.moving end)
    end

    -- The stance options start unchecked. Earlier test builds had them all
    -- checked, so clear them once.
    if not self.db.stanceShowReset then
        for _, list in pairs(self.db.stanceShow) do
            for k in pairs(list) do list[k] = false end
        end
        self.db.stanceShowReset = true
    end
    self.db.anyStance = nil
    self.db.points = self.db.points or {}
    self.db.immune = self.db.immune or {}
    self.db.immuneNames = self.db.immuneNames or {}
    for _, key in ipairs({ "rend", "demoshout", "thunderclap", "sunder",
                           "bloodthirst", "mortalstrike", "whirlwind", "deathwish", "sweepingstrikes", "shieldslam" }) do
        if self.db.show[key] == nil then self.db.show[key] = false end
    end
    -- Every other ability: off by default, and with the stance options of the
    -- stances it can't be used in.
    for _, ab in ipairs(ABILITIES) do
        if self.db.show[ab.key] == nil then self.db.show[ab.key] = false end
        if ab.stances and not self.db.stanceShow[ab.key] then
            local list = {}
            for _, st in ipairs(STANCES) do
                local allowed = false
                for _, id in ipairs(ab.stances) do if id == st.id then allowed = true end end
                if not allowed then list[st.key] = false end
            end
            self.db.stanceShow[ab.key] = list
        end
    end
    self.db.stanceShow.rend = self.db.stanceShow.rend or { berserker = false }
    self.db.stanceShow.whirlwind = self.db.stanceShow.whirlwind or { battle = false, defensive = false }
    self.db.stanceShow.thunderclap = self.db.stanceShow.thunderclap
        or { defensive = false, berserker = false }

    self:ResolveSpells()
    for _, f in ipairs(icons) do
        f:SetSize(self.db.iconSize, self.db.iconSize)
    end

    -- Abilities learned later (level up) need to be looked up again.
    if not self.spellWatcher then
        self.spellWatcher = CreateFrame("Frame")
        self.spellWatcher:SetScript("OnEvent", function(_, event, unit, arg2, arg3, arg4)
            if LOOK_AGAIN[event] then lookAgain = true end
            if event == "PLAYER_TARGET_CHANGED" then targetCount = targetCount + 1 end
            if event == "SPELLS_CHANGED" then
                M:ResolveSpells()
            elseif event == "UNIT_SPELLCAST_SUCCEEDED" and unit == "player" then
                M:OnSpellCast(arg3)
            elseif event == "UNIT_COMBAT" then
                M:OnUnitCombat(unit, arg2, arg3, arg4)
            elseif event == "PLAYER_TARGET_CHANGED" then
                M:OnTargetChanged()
            elseif event == "PLAYER_REGEN_ENABLED" then
                if M.pendingNameplates then EnsureEnemyNameplates() end
            elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
                M:OnPlateEvent(unit, event)
            elseif event == "UNIT_AURA" then
                M:OnUnitAura(unit, arg2)
            elseif event == "UNIT_SPELLCAST_SENT" then
                M:OnSpellSent(arg4)
            elseif type(event) == "string" and event:find("^CHAT_MSG_") then
                M:OnChatMessage(unit)
            elseif event == "UI_ERROR_MESSAGE" then
                M:OnErrorMessage(arg2)
            elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
                -- The game blocked something of ours: stop using the restricted
                -- distance check for the rest of the session.
                if unit == "UltimateWarrior" or unit == "UltimateCombat" then M.rangeBlocked = true end
            elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
                M:OnGlow(unit, true)
            elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
                M:OnGlow(unit, false)
            elseif event == "PLAYER_XP_UPDATE" then
                NoteKill() -- experience usually means you just killed something
            end
        end)
    end
    self.spellWatcher:RegisterEvent("SPELLS_CHANGED")
    self.spellWatcher:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    self.spellWatcher:RegisterEvent("PLAYER_XP_UPDATE")
    self.spellWatcher:RegisterEvent("PLAYER_TARGET_CHANGED")
    self.spellWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    for _, e in ipairs({ "SPELL_UPDATE_USABLE", "SPELL_UPDATE_COOLDOWN", "UPDATE_SHAPESHIFT_FORM" }) do
        pcall(self.spellWatcher.RegisterEvent, self.spellWatcher, e)
    end
    pcall(self.spellWatcher.RegisterUnitEvent, self.spellWatcher, "UNIT_POWER_UPDATE", "player")
    self.spellWatcher:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    self.spellWatcher:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
    self.spellWatcher:RegisterUnitEvent("UNIT_COMBAT", "player", "target")
    self.spellWatcher:RegisterUnitEvent("UNIT_AURA", "player")
    pcall(self.spellWatcher.RegisterUnitEvent, self.spellWatcher, "UNIT_SPELLCAST_SENT", "player")
    pcall(self.spellWatcher.RegisterEvent, self.spellWatcher, "UI_ERROR_MESSAGE")
    for _, ce in ipairs({ "CHAT_MSG_SPELL_SELF_DAMAGE", "CHAT_MSG_COMBAT_SELF_MISSES", "CHAT_MSG_SPELL_FAILED_LOCALPLAYER" }) do
        pcall(self.spellWatcher.RegisterEvent, self.spellWatcher, ce)
    end
    pcall(self.spellWatcher.RegisterEvent, self.spellWatcher, "ADDON_ACTION_BLOCKED")
    pcall(self.spellWatcher.RegisterEvent, self.spellWatcher, "ADDON_ACTION_FORBIDDEN")
    pcall(self.spellWatcher.RegisterEvent, self.spellWatcher, "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
    pcall(self.spellWatcher.RegisterEvent, self.spellWatcher, "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")

    Layout()
    container:Show()
    container:SetScript("OnUpdate", OnUpdate)
end

-- The spellbook entry with this icon (for a spell whose name isn't known in
-- the client's language). Returns spellID, name, icon, allIDs - or nil.
local function FindInSpellbookByIcon(iconID)
    local firstID, firstName
    local function check(id, name, icon)
        if id and name and icon == iconID and not firstName then firstID, firstName = id, name end
    end
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if info then
                for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                    local item = C_SpellBook.GetSpellBookItemInfo(i, bank)
                    local future = item and Enum and Enum.SpellBookItemType
                        and item.itemType == Enum.SpellBookItemType.FutureSpell
                    if item and not future then
                        check(UC.Clean(item.spellID) or UC.Clean(item.actionID), UC.Clean(item.name), UC.Clean(item.iconID))
                    end
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellBookItemName then
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tab)
            for i = offset + 1, offset + count do
                local name, _, spellID = GetSpellBookItemName(i, "spell")
                local icon = GetSpellBookItemTexture and UC.Clean(GetSpellBookItemTexture(i, "spell"))
                check(UC.Clean(spellID), UC.Clean(name), icon)
            end
        end
    end
    if firstName then return firstID, firstName, iconID, { firstID } end
end

-- Finds each ability's name, spell ID and icon. Abilities with a list of
-- names (Victory Rush) are searched in the spellbook first, so the real
-- WoW: Forever spell is used even if its ID differs from older versions.
function M:ResolveSpells()
    for _, f in ipairs(icons) do
        local ab = f.ability
        local id, name, icon
        do
            -- Look for the ability in your spellbook (only trained spells).
            local list = { UC.GetSpellName(ab.id) }
            for _, n in ipairs(ab.names or {}) do table.insert(list, n) end
            local allIDs
            id, name, icon, allIDs = UC.FindInSpellbook(list)
            if not name and ab.iconID then
                id, name, icon, allIDs = FindInSpellbookByIcon(ab.iconID)
            end
            ab.allIDs = { ab.id }
            for _, x in ipairs(allIDs or {}) do table.insert(ab.allIDs, x) end
            ab.bookIDs = allIDs
            if ab.buffIDs then
                ab.allBuffIDs = {}
                for _, x in ipairs(ab.buffIDs) do table.insert(ab.allBuffIDs, x) end
                for _, x in ipairs(allIDs or {}) do table.insert(ab.allBuffIDs, x) end
            end
        end
        if name then
            ab.name = name
            ab.foundIn = "spellbook"
            if id then ab.id = id end
        else
            ab.name = UC.GetSpellName(ab.id)
            ab.foundIn = ab.name and "spell ID" or nil
        end
        FindRank(ab)
        -- Trained? In the spellbook, or known to the game by spell ID.
        -- (No spellbook access at all: assume yes, as before.)
        local canCheck = (C_SpellBook and C_SpellBook.GetSpellBookItemInfo) or GetSpellBookItemName
        ab.learned = (name ~= nil)
            or (IsPlayerSpell and UC.Clean(IsPlayerSpell(ab.id)) and true)
            or (IsSpellKnown and UC.Clean(IsSpellKnown(ab.id)) and true)
            or not canCheck
            or false
        icon = icon or (ab.name and UC.GetSpellIcon(ab.name)) or UC.GetSpellIcon(ab.id)
            or 134400 -- question mark if nothing was found
        f.tex:SetTexture(icon)
        f.label:SetText(ab.name or ab.key)
    end
end

function M:Report()
    for _, f in ipairs(icons) do
        local ab = f.ability
        if ab.name then
            local via = (ab.foundIn == "spellbook") and UC.L.VIA_SPELLBOOK or UC.L.VIA_SPELLID
            UC:Print(string.format(UC.L.FOUND_VIA, ab.name, via, tostring(ab.id)))
        else
            UC:Print("|cffff4040" .. string.format(UC.L.NOT_FOUND, ab.key) .. "|r")
        end
        if ab.debuffTarget then
            local n1, n2 = 0, 0
            for _ in pairs(self.db.immune and self.db.immune[ab.key] or {}) do n1 = n1 + 1 end
            for _ in pairs(self.db.immuneNames and self.db.immuneNames[ab.key] or {}) do n2 = n2 + 1 end
            if n1 + n2 > 0 then
                UC:Print(string.format(UC.L.IMMUNE_REMEMBERED, n1, n2))
            end
        end
        if ab.procBuff then
            local now = GetTime()
            UC:Print(string.format("  %s: %s", ab.procBuff.names[1],
                (ab.buffProcUntil and ab.buffProcUntil > now)
                    and string.format("|cff40ff40%.1fs|r", ab.buffProcUntil - now) or "-"))
        end
        if ab.buff then
            local state = UC.FindPlayerAura(ab.name, ab.allBuffIDs or ab.buffIDs)
            local left = ab.buffExpires and math.max(0, ab.buffExpires - GetTime())
            local L = UC.L
            UC:Print("  " .. string.format(L.BUFF_ON_YOU,
                state == "found" and "|cff40ff40" .. L.YES .. "|r"
                    or state == "absent" and L.NO or "|cffffff00" .. L.HIDDEN_IN_COMBAT .. "|r",
                left and left > 0 and string.format(L.EXPECTS_LEFT, left) or ""))
        end
    end
end

-- Re-apply size settings (called by the settings window).
function M:ApplySettings()
    if not container then return end
    for _, f in ipairs(icons) do f:SetSize(self.db.iconSize, self.db.iconSize) end
    Layout()
end

function M:Disable()
    if self.spellWatcher then self.spellWatcher:UnregisterAllEvents() end
    if container then
        container:SetScript("OnUpdate", nil)
        container:Hide()
        -- Nobody watches the abilities any more: end their spell alerts.
        if UC.SetSpellAlert then
            for key in pairs(SPELL_ALERTS) do UC:SetSpellAlert("WARRIOR", key, false) end
        end
    end
end

-- Test button: shows every enabled alert for a few seconds.
function M:Test()
    if not container or not self.enabled then return end
    testUntil = GetTime() + TEST_TIME
    Refresh()
end

-- "Move each ability separately" checkbox.
-- Switches the mode and starts moving, so the icons can be dragged right away.
function M:SetIndividual(on)
    self.db.individual = on and true or false
    if self.db.individual then
        -- Start where the icons are now: remember a spot for every ability
        -- that has none yet.
        for i, f in ipairs(icons) do
            if not self.db.points[f.ability.key] then
                self.db.points[f.ability.key] = DefaultPoint(i)
            end
        end
    end
    if container then
        Layout()
        for _, f in ipairs(icons) do f:EnableMouse(false) end
    end
    if not self.enabled then return end
    if self.db.individual then
        self:SetMoving(true) -- start moving, so the icons can be dragged right away
    else
        self:SetLocked(UC.db.locked) -- refresh the mouse handling for the group
    end
end

-- "Move it" button: shows the alerts so they can be dragged.
function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

function M:SetLocked(locked)
    if not container then return end
    locked = locked and not self.moving
    preview = not locked
    if self.db.individual then
        -- each icon is dragged on its own
        container:EnableMouse(false)
        for _, f in ipairs(icons) do f:EnableMouse(not locked) end
    else
        container:EnableMouse(not locked)
        for _, f in ipairs(icons) do f:EnableMouse(false) end
    end
    Refresh()
end

UC:RegisterModule("Alerts", M, "WARRIOR")
