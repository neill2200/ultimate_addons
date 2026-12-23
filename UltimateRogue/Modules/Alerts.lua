local _, ns = ...
if ns.skip then return end
-- Ultimate Rogue - Ability alerts (based on Ultimate Warrior's reactive alerts)
-- Big icons when an ability is ready to use:
--   Riposte        - after you parried an attack (the game says when it's
--                    usable); shows the cooldown left if it's still cooling down.
--   Slice and Dice - reminder in combat when the buff is not on you and you
--                    have the combo points and energy to cast it.
-- An ability only shows once you have learned it (Test and "Move it" show
-- every enabled ability, learned or not).
--
-- If WoW: Forever hides the "usable" answer from addons, the icon lets the
-- game itself fade it in and out (SetAlphaFromBoolean), which works with
-- hidden values.

local UC = UltimateCombat

local ABILITIES = {
    -- Riposte (Combat talent): usable for a few seconds after you parry.
    { key = "riposte", id = 14251, names = { "Riposte" } },
    -- Slice and Dice: reminder in combat while the buff is not on you.
    { key = "sliceanddice", id = 5171, names = { "Slice and Dice", "Zerhäckseln" },
      buff = true, combatOnly = true,
      -- Classic Slice and Dice ranks 1-2; ranks found in the spellbook are added.
      buffIDs = { 5171, 6774 } },
}

local M = {
    abilities = ABILITIES,
    defaults = {
        enabled = true,
        iconSize = 52,
        spacing = 8,
        vertical = false,  -- true: icons in a column, names on the right
        pulse = true,      -- icons gently pulse while the ability is ready
        showLabels = true, -- ability name next to each icon
        point = { "CENTER", "CENTER", 0, 120 },
        show = { riposte = true, sliceanddice = true },
    },
}

local container
local icons = {}       -- one per ability, in ABILITIES order
local preview = false  -- frames unlocked: show everything for positioning
local TEST_TIME = 8
local testUntil        -- test button: show the alerts as if they were ready
local elapsedSinceUpdate = 0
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

    -- Thin rogue-yellow frame around the icon.
    f.border = art:CreateTexture(nil, "BACKGROUND")
    f.border:SetPoint("TOPLEFT", -2, 2)
    f.border:SetPoint("BOTTOMRIGHT", 2, -2)
    f.border:SetColorTexture(1, 0.96, 0.41, 1)

    f.cd = art:CreateFontString(nil, "OVERLAY", "NumberFontNormalHuge")
    f.cd:SetPoint("CENTER")

    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)

    -- Gentle pulse of the icon while the ability is ready.
    f.pulse = art:CreateAnimationGroup()
    f.pulse:SetLooping("BOUNCE")
    local a = f.pulse:CreateAnimation("Scale")
    a:SetScale(1.12, 1.12)
    a:SetDuration(0.45)
    a:SetSmoothing("IN_OUT")

    f.ability = ability
    f:Hide()
    return f
end

-- Lay out the visible icons side by side, centred. Names alternate below
-- and above the icons (1st below, 2nd above, ...) so long names don't overlap.
local LABEL_SPACE = 18

local function Layout()
    local db = M.db
    local shown = {}
    for _, f in ipairs(icons) do
        if f:IsShown() then table.insert(shown, f) end
    end
    local total = #shown * db.iconSize + math.max(0, #shown - 1) * db.spacing
    for _, f in ipairs(icons) do f.label:SetShown(db.showLabels) end
    local labelSpace = db.showLabels and LABEL_SPACE or 0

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

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

-- Buff tracking for reminders (Slice and Dice).
-- When the game lets us read buffs (out of combat), we read the real buff and
-- remember when it runs out. In combat buffs may be hidden, so we rely on that
-- remembered time, and restart it whenever you cast the ability yourself.
-- Slice and Dice lasts longer with more combo points, so a cast without a
-- readable buff assumes the longest duration seen so far.
function M:BuffActive(ab, now)
    local state, aura = UC.FindPlayerAura(ab.name, ab.allBuffIDs or ab.buffIDs)
    if state == "found" then
        local duration = UC.Clean(aura.duration)
        local expires = UC.Clean(aura.expirationTime)
        if duration and duration > 0 then ab.buffDuration = math.max(ab.buffDuration or 0, duration) end
        if expires and expires > 0 then
            ab.buffExpires = expires
        else
            ab.buffExpires = now + (ab.buffDuration or 9)
        end
        return true
    elseif state == "absent" then
        ab.buffExpires = nil
        return false
    end
    -- Hidden: use the remembered expiry time.
    return ab.buffExpires ~= nil and now < ab.buffExpires
end

-- You cast a spell: if it's a tracked buff, it's on you for its full duration.
function M:OnSpellCast(spellID)
    spellID = UC.Clean(spellID)
    if not spellID then return end
    for _, f in ipairs(icons) do
        local ab = f.ability
        if ab.buff then
            for _, id in ipairs(ab.allBuffIDs or ab.buffIDs) do
                if id == spellID then
                    ab.buffExpires = GetTime() + (ab.buffDuration or 9)
                    return
                end
            end
        end
    end
end

local function Refresh()
    local db = M.db
    local changed = false
    local hasTarget = UC.Clean(UnitExists("target")) and UC.Clean(UnitCanAttack("player", "target"))
    local inCombat = UC.InCombat()
    local now = GetTime()
    if testUntil and now >= testUntil then testUntil = nil end

    for _, f in ipairs(icons) do
        local ab = f.ability
        local wasShown = f:IsShown()
        local show, cdText, hiddenMode = false, "", false

        if preview then
            -- moving: every enabled ability, learned or not, to place them
            show = db.show[ab.key]
        elseif testUntil then
            -- test: every enabled ability, learned or not
            show = db.show[ab.key] and true or false
        elseif not ab.learned then
            -- not learned yet: never shown in play
        elseif ab.buff then
            -- Buff reminder: in combat, buff missing, and castable right now
            -- (combo points and energy - the game's "usable").
            if db.show[ab.key] and ab.name and inCombat and hasTarget
               and M:BuffActive(ab, now) == false then
                local usable = UC.RawSpellUsable(ab.name)
                if UC.IsSecret(usable) then
                    hiddenMode = true
                    show = f.SetAlphaFromBoolean ~= nil
                else
                    show = UC.Clean(usable) and true or false
                end
            end
        elseif db.show[ab.key] and ab.name and hasTarget
               and (not ab.combatOnly or inCombat) then
            local usable = UC.RawSpellUsable(ab.name)
            if UC.IsSecret(usable) then
                -- Game hides the answer: let it drive the icon's visibility.
                hiddenMode = true
                show = f.SetAlphaFromBoolean ~= nil
            elseif UC.Clean(usable) then
                -- Usable (energy included); still cooling down: show the time.
                show = true
                local left = UC.GetCooldownLeft(ab.name)
                if left and left > 0 then cdText = string.format("%.0f", math.ceil(left)) end
            end
        end

        if show then
            f:Show()
            if hiddenMode then
                f:SetAlphaFromBoolean((UC.RawSpellUsable(ab.name)), 1, 0)
                f.pulse:Stop()
            else
                f:SetAlpha(1)
                f.tex:SetDesaturated(cdText ~= "")
                f.cd:SetTextColor(1, 1, 1)
                f.cd:SetText(cdText)
                -- Pulse while it's ready.
                local ready = cdText == ""
                if ready and db.pulse then
                    if not f.pulse:IsPlaying() then f.pulse:Play() end
                else
                    f.pulse:Stop()
                end
            end
        else
            f:Hide()
            f.pulse:Stop()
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
    if elapsedSinceUpdate < 0.1 then return end
    elapsedSinceUpdate = 0
    Refresh()
end

---------------------------------------------------------------------------
-- Module interface
---------------------------------------------------------------------------

function M:Enable()
    if not container then
        container = CreateFrame("Frame", "UltimateRogueAlerts", UIParent)
        for _, ab in ipairs(ABILITIES) do
            table.insert(icons, CreateIcon(container, ab))
        end
        UC:MakeMovable(container, self.db, function() return M.moving end)
    end

    self:ResolveSpells()
    for _, f in ipairs(icons) do
        f:SetSize(self.db.iconSize, self.db.iconSize)
    end

    -- Abilities learned later (level up, talents) need to be looked up again.
    if not self.spellWatcher then
        self.spellWatcher = CreateFrame("Frame")
        self.spellWatcher:SetScript("OnEvent", function(_, event, unit, _, spellID)
            if event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE"
               or event == "CHARACTER_POINTS_CHANGED" then
                M:ResolveSpells()
                if UC.RefreshSettings then UC:RefreshSettings() end
            elseif event == "UNIT_SPELLCAST_SUCCEEDED" and unit == "player" then
                M:OnSpellCast(spellID)
            end
        end)
    end
    self.spellWatcher:RegisterEvent("SPELLS_CHANGED")
    pcall(self.spellWatcher.RegisterEvent, self.spellWatcher, "PLAYER_TALENT_UPDATE")
    pcall(self.spellWatcher.RegisterEvent, self.spellWatcher, "CHARACTER_POINTS_CHANGED")
    self.spellWatcher:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

    Layout()
    container:Show()
    container:SetScript("OnUpdate", OnUpdate)
end

-- Finds each ability's name, spell ID and icon, and whether you know it.
function M:ResolveSpells()
    for _, f in ipairs(icons) do
        local ab = f.ability
        -- Look for the ability in your spellbook (only learned spells).
        local list = { UC.GetSpellName(ab.id) }
        for _, n in ipairs(ab.names or {}) do table.insert(list, n) end
        local id, name, icon, allIDs = UC.FindInSpellbook(list)
        ab.allIDs = { ab.id }
        for _, x in ipairs(allIDs or {}) do table.insert(ab.allIDs, x) end
        if ab.buffIDs then
            ab.allBuffIDs = {}
            for _, x in ipairs(ab.buffIDs) do table.insert(ab.allBuffIDs, x) end
            for _, x in ipairs(allIDs or {}) do table.insert(ab.allBuffIDs, x) end
        end
        if name then
            ab.name = name
            ab.foundIn = "spellbook"
            if id then ab.id = id end
        else
            ab.name = UC.GetSpellName(ab.id)
            ab.foundIn = ab.name and "spell ID" or nil
        end
        -- Learned? In the spellbook, or known to the game by spell ID.
        -- (No spellbook access at all: assume yes.)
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

-- /uc check: which abilities were found, and whether you know them.
function M:Report()
    local L = UC.L
    for _, f in ipairs(icons) do
        local ab = f.ability
        if ab.name then
            local via = (ab.foundIn == "spellbook") and L.VIA_SPELLBOOK or L.VIA_SPELLID
            UC:Print(string.format(L.FOUND_VIA, ab.name, via, tostring(ab.id))
                .. (ab.learned and "" or "  |cff999999(" .. L.NOT_LEARNED .. ")|r"))
        else
            UC:Print("|cffff4040" .. string.format(L.NOT_FOUND, ab.key) .. "|r")
        end
        if ab.buff and ab.name then
            local state = UC.FindPlayerAura(ab.name, ab.allBuffIDs or ab.buffIDs)
            local left = ab.buffExpires and math.max(0, ab.buffExpires - GetTime())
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
    end
end

-- Test button: shows every enabled alert for a few seconds, learned or not.
function M:Test()
    if not container or not self.enabled then return end
    testUntil = GetTime() + TEST_TIME
    Refresh()
end

-- "Test all" in the settings tests the alerts too.
function M:SetTest(on)
    if on then self:Test() else testUntil = nil end
end

function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

function M:SetLocked(locked)
    if not container then return end
    locked = locked and not self.moving
    preview = not locked
    container:EnableMouse(not locked)
    Refresh()
end

UC:RegisterModule("Alerts", M, "ROGUE")
