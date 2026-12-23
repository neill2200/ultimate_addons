local _, ns = ...
if ns.skip then return end
-- Ultimate Warrior - Momentum meter
-- A bar that fills while you fight well and drains when you stop:
--   + every ability you use in combat (by its rage cost)
--   + every hit on your target (a bit more for crits)
--   + every kill (more for an Execute kill)
-- After a short pause it starts draining. Five stages, from "Warming up"
-- to "BERSERK!" when it's full. Works everywhere: questing, dungeons, raids.

local UC = UltimateCombat

local GAIN_HIT, GAIN_CRIT = 2, 4
local RAGE_FACTOR = 0.5 -- momentum per point of rage an ability costs
local GAIN_KILL, GAIN_EXECUTE = 18, 28

-- Level scaling: a warrior learns new abilities every 2 levels, so at
-- higher levels you press more buttons per fight. Each ability use and hit
-- is worth a bit less every 2 levels: full value at level 1-2, half at 60.
-- (Kills are not scaled.)
local LEVEL_MIN_FACTOR = 0.5
local function LevelFactor()
    local level = UC.Clean(UnitLevel("player")) or 1
    local step = math.floor((math.max(1, math.min(60, level)) - 1) / 2) -- 0 .. 29
    return 1 - (1 - LEVEL_MIN_FACTOR) * step / 29
end

-- Abilities build momentum by their rage cost: Heroic Strike (15 rage)
-- +7.5, Mortal Strike (30) +15, Revenge (5) +2.5... Abilities without a
-- rage cost (Charge, Bloodrage, Taunt, stances) and anything that isn't a
-- warrior ability (eating, mounting) give nothing.
-- The cost is the one you really pay, with your talents (see RageCost in
-- ReactiveAlerts\Triggers.lua).
local function RageCost(spellID)
    return ns.Alerts.RageCost(spellID) or 0
end

local GRACE = 5         -- seconds without action before it drains
local DRAIN = 5         -- per second while in combat (full to empty: 20 s)
local DRAIN_OOC = 10    -- per second out of combat (full to empty: 10 s)
local OOC_DELAY = 5     -- seconds after leaving combat before it drains
local AUTO_ATTACK = 6603

-- Stage colours (bar) from cool to hot.
local STAGES = {
    { min = 0,   key = "MOM_T1", color = { 0.55, 0.45, 0.35 } },
    { min = 25,  key = "MOM_T2", color = { 0.95, 0.65, 0.15 } },
    { min = 50,  key = "MOM_T3", color = { 1.0, 0.45, 0.1 } },
    { min = 75,  key = "MOM_T4", color = { 0.95, 0.2, 0.1 } },
    { min = 100, key = "MOM_T5", color = { 0.85, 0.05, 0.05 } },
}

-- Alliance fill colours (cool blue up to white-hot blue at BERSERK!).
local ALLIANCE_COLORS = {
    { 0.43, 0.47, 0.55 }, { 0.35, 0.63, 0.92 }, { 0.24, 0.51, 1.0 }, { 0.16, 0.35, 1.0 }, { 0.47, 0.78, 1.0 },
}

-- Banner textures (512x128), one per stage. The bar track sits at
-- x 24..488, y 56..72 inside the texture; the glow fills the rest.
local MEDIA = "Interface\\AddOns\\UltimateWarrior\\Media\\"
local TEX_W, TEX_H = 512, 128
local TRACK_X, TRACK_Y, TRACK_W, TRACK_H = 24, 56, 464, 16

local M = {
    defaults = {
        enabled = true,
        showText = true,
        width = 220,      -- length of the bar ("Bar size")
        thickness = 10,   -- thickness of the bar
        vertical = false, -- true: fills from bottom to top
        textSide = "before", -- "before": above (left when vertical), "after": below (right)
        point = { "CENTER", "CENTER", 0, -190 },
    },
}

local frame, bar, label
local banners, berserkGlow = {}, nil
local faction
local value, lastGain = 0, -100
local preview = false
local stageIndex = 1
local wasInCombat, leftCombatAt = false, -100

local function Stage(v)
    local s = 1
    for i, st in ipairs(STAGES) do if v >= st.min then s = i end end
    return s
end

-- Debug (/uc momentum): prints every gain and why.
local debugOn = false
local function Add(amount, why)
    if not M.enabled then return end
    value = math.min(100, value + amount)
    lastGain = GetTime()
    if debugOn then
        UC:Print(string.format("|cffffaa33[Momentum]|r +%.1f  %s  -> %.0f  (combat=%s, autoattack=%s)",
            amount, why or "?", value, tostring(UC.Clean(UnitAffectingCombat("player")) and true or false),
            tostring(M.autoAttacking)))
    end
end

function M:ToggleDebug()
    debugOn = not debugOn
    UC:Print("Momentum debug " .. (debugOn and "ON" or "OFF"))
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------

local function Create()
    frame = CreateFrame("Frame", "UltimateWarriorMomentum", UIParent)

    -- One banner per stage; the current one fades in, the others fade out.
    faction = UnitFactionGroup("player") == "Alliance" and "Alliance" or "Horde"
    for i = 1, #STAGES do
        local t = frame:CreateTexture(nil, "BACKGROUND", nil, i - 8)
        t:SetTexture(MEDIA .. "Momentum_" .. faction .. "_" .. i)
        t:SetAlpha(i == 1 and 1 or 0)
        banners[i] = t
    end
    -- BERSERK!: a bright copy of the last banner that pulses on top.
    berserkGlow = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
    berserkGlow:SetTexture(MEDIA .. "Momentum_" .. faction .. "_" .. #STAGES)
    berserkGlow:SetBlendMode("ADD")
    berserkGlow:SetAlpha(0)

    bar = CreateFrame("StatusBar", nil, frame)
    bar:SetAllPoints()
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(0)

    label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")

    UC:MakeMovable(frame, M.db, function() return M.moving end)
    frame:SetAlpha(0)
end

-- Horizontal: a wide bar with the stage name above it.
-- Vertical: a tall bar filling upwards, the stage name above it.
-- Place a banner so its bar track lies exactly on the meter.
local function PlaceBanner(t, len, thick, vertical)
    local sx, sy = len / TRACK_W, thick / TRACK_H
    t:ClearAllPoints()
    if vertical then
        -- Turned 90 degrees: the texture's top edge is on the left.
        t:SetSize(TEX_H * sy, TEX_W * sx)
        t:SetPoint("TOPLEFT", frame, "TOPLEFT", -TRACK_Y * sy, TRACK_X * sx)
        t:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1)
    else
        t:SetSize(TEX_W * sx, TEX_H * sy)
        t:SetPoint("TOPLEFT", frame, "TOPLEFT", -TRACK_X * sx, TRACK_Y * sy)
        t:SetTexCoord(0, 1, 0, 1)
    end
end

local function Layout()
    local len, thick = M.db.width, M.db.thickness or 10
    for _, t in ipairs(banners) do PlaceBanner(t, len, thick, M.db.vertical) end
    PlaceBanner(berserkGlow, len, thick, M.db.vertical)
    label:ClearAllPoints()
    if M.db.vertical then
        frame:SetSize(thick, len)
        bar:SetOrientation("VERTICAL")
        -- Stage name next to the bar, one letter under the other.
        if M.db.textSide == "before" then
            label:SetPoint("RIGHT", frame, "LEFT", -6, 0)
        else
            label:SetPoint("LEFT", frame, "RIGHT", 6, 0)
        end
        label:SetJustifyH("CENTER")
        label:SetSpacing(0)
    else
        frame:SetSize(len, thick)
        bar:SetOrientation("HORIZONTAL")
        if M.db.textSide == "after" then
            label:SetPoint("TOP", frame, "BOTTOM", 0, -4)
        else
            label:SetPoint("BOTTOM", frame, "TOP", 0, 4)
        end
    end
    label.shown = nil -- set the text again in the new layout
end

-- "Heated" -> "H\ne\na\nt\ne\nd" (works for every alphabet, letter by letter).
local function Stacked(str)
    local letters = {}
    for ch in str:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if ch ~= " " then letters[#letters + 1] = ch else letters[#letters + 1] = " " end
    end
    return table.concat(letters, "\n")
end

local function SetLabel(str)
    if label.shown == str then return end
    label.shown = str
    if M.db.vertical then
        label:SetFontObject(GameFontNormal)
        label:SetText(Stacked(str))
        -- Long names in some languages: make the letters smaller to fit.
        local h = label:GetStringHeight()
        if h and h > M.db.width then
            local font, size, flags = label:GetFont()
            label:SetFont(font, math.max(7, math.floor(size * M.db.width / h)), flags)
        end
    else
        label:SetFontObject(GameFontNormal)
        label:SetText(str)
    end
end

-- Test: fills slowly from empty to BERSERK!, holds a moment, then drains.
local TEST_BUILD, TEST_HOLD = 8, 2.5
local testStart

local function Update(_, elapsed)
    local now = GetTime()
    local inCombat = UC.Clean(UnitAffectingCombat("player")) and true or false
    if wasInCombat and not inCombat then leftCombatAt = now end
    wasInCombat = inCombat
    if testStart then
        local t = now - testStart
        if t < TEST_BUILD then
            value = 100 * t / TEST_BUILD
            lastGain = now
        elseif t < TEST_BUILD + TEST_HOLD then
            value, lastGain = 100, now
        else
            testStart = nil -- from here it drains like after a real fight
        end
    elseif not preview then
        if not inCombat then
            -- Out of combat: keep it for a few seconds, then drain faster.
            if now - math.max(leftCombatAt, lastGain) > OOC_DELAY then
                value = math.max(0, value - DRAIN_OOC * elapsed)
            end
        elseif now - lastGain > GRACE then
            value = math.max(0, value - DRAIN * elapsed)
        end
    end

    local v = (preview and not testStart) and 80 or value
    bar:SetValue(v)
    local s = Stage(v)
    local st = STAGES[s]
    local c = faction == "Alliance" and ALLIANCE_COLORS[s] or st.color
    bar:SetStatusBarColor(c[1], c[2], c[3])
    if M.db.showText then
        SetLabel(UC.L[st.key])
        label:SetTextColor(c[1] * 0.4 + 0.6, c[2] * 0.4 + 0.6, c[3] * 0.4 + 0.6)
        label:Show()
    else
        label:Hide()
    end
    -- Crossfade the stage banners (about 0.3 s).
    local fade = elapsed * 3.5
    for i, t in ipairs(banners) do
        local a, want = t:GetAlpha(), (i == s) and 1 or 0
        if a ~= want then
            t:SetAlpha(want > a and math.min(1, a + fade) or math.max(0, a - fade))
        end
    end
    -- BERSERK!: the glow pulses (about one beat per second).
    if s == #STAGES then
        berserkGlow:SetAlpha(banners[s]:GetAlpha() * (0.35 + 0.35 * math.sin(now * 6)))
    elseif berserkGlow:GetAlpha() > 0 then
        berserkGlow:SetAlpha(math.max(0, berserkGlow:GetAlpha() - fade))
    end
    stageIndex = s

    -- Visible while fighting or while something is left in it.
    -- Visible during a fight (from 0) and afterwards while momentum is left.
    local target = (preview or inCombat or v > 0) and 1 or 0
    local cur = frame:GetAlpha()
    if cur ~= target then
        local step = elapsed * 4
        frame:SetAlpha(target > cur and math.min(1, cur + step) or math.max(0, cur - step))
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

-- Fighting: in combat, or attacking a hostile target (the game flags you
-- "in combat" a moment after your first hit or a Charge).
local function Fighting()
    if UC.Clean(UnitAffectingCombat("player")) then return true end
    return UnitExists("target") and UC.Clean(UnitCanAttack("player", "target"))
        and not UC.Clean(UnitIsDead("target")) and true or false
end

-- Which hits on your target are yours? The game's hit feed (UNIT_COMBAT)
-- doesn't say who hit, so other players' hits look the same. A hit counts
-- only if it can be yours:
--   * right after one of your abilities (each cast explains one hit), or
--   * while you auto attack, at most as often as your weapons swing
--     ("swing budget": refills with your attack speed, one hit uses one).
-- Hits beyond that come from someone else and are ignored.
local CAST_WINDOW = 0.4
local lastCast, castClaimed = -10, true
local autoAttacking = false
local pendingCast       -- opener used before the game flagged you in combat
local swingBudget, budgetTime = 0, 0

local function SwingRate()
    local main, off = UnitAttackSpeed("player")
    main, off = UC.Clean(main), UC.Clean(off)
    local rate = (main and main > 0) and 1 / main or 1 / 2.5
    if off and off > 0 then rate = rate + 1 / off end
    return rate
end

local function RefillBudget(now)
    local maxBudget = 1.3 -- a little slack for swing timing
    swingBudget = math.min(maxBudget, swingBudget + (now - budgetTime) * SwingRate() * 1.1)
    budgetTime = now
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, unit, a2, a3, a4, a5)
    if event == "PLAYER_REGEN_DISABLED" then
        -- A fight starts: the meter shows from here (empty "Warming up" if
        -- nothing is left; momentum left from the last fight is kept), with
        -- the full grace time before it drains.
        lastGain = GetTime()
        -- An opener (Charge...) used just before the fight started counts now.
        if pendingCast and GetTime() - pendingCast.t < 3 then Add(pendingCast.gain, debugOn and ("opener before combat, " .. tostring(pendingCast.name)) or nil) end
        pendingCast = nil
    elseif event == "PLAYER_ENTER_COMBAT" then
        -- Auto attack switched on: the first swing comes right away.
        autoAttacking = true
        M.autoAttacking = true
        swingBudget, budgetTime = 1, GetTime()
    elseif event == "PLAYER_LEAVE_COMBAT" then
        autoAttacking = false
        M.autoAttacking = false
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local spellID = UC.Clean(a3)
        if not spellID or spellID == AUTO_ATTACK then return end
        local rage = RageCost(spellID)
        local gain = rage * RAGE_FACTOR * LevelFactor()
        local label = debugOn and string.format("cast: %s (%d), %d rage", tostring(UC.GetSpellName(spellID) or spellID), spellID, rage) or nil
        if UC.Clean(UnitAffectingCombat("player")) or autoAttacking then
            if gain > 0 then Add(gain, label) end
            lastCast, castClaimed = GetTime(), false
        elseif Fighting() then
            -- Out of combat with an enemy targeted: maybe an opener (Charge),
            -- maybe just a shout or a stance. It only counts if a fight
            -- really starts within the next few seconds.
            if gain > 0 then pendingCast = { t = GetTime(), gain = gain, name = label } end
            lastCast, castClaimed = GetTime(), false
        end
    elseif event == "UNIT_COMBAT" and unit == "target" then
        local action, flag = UC.Clean(a2), UC.Clean(a3)
        if action ~= "WOUND" then return end
        -- Your attacks are physical (school 1). Fire, frost, shadow... on
        -- your target are other players' spells: never yours.
        local school = UC.Clean(a5)
        if school and school ~= 1 then return end
        local now = GetTime()
        local mine, how = false, nil
        local fighting = UC.Clean(UnitAffectingCombat("player")) or autoAttacking
        if not fighting then return end
        if not castClaimed and now - lastCast <= CAST_WINDOW then
            mine, castClaimed = true, true          -- your ability's hit
            how = "after your cast"
        elseif autoAttacking then
            RefillBudget(now)
            if swingBudget >= 1 then                 -- your swing
                swingBudget = swingBudget - 1
                mine = true
                how = "swing"
            end
        end
        if mine then
            Add((flag == "CRITICAL" and GAIN_CRIT or GAIN_HIT) * LevelFactor(), -- a crit counts double
                debugOn and string.format("hit on target (%s, school=%s, %s)", tostring(flag), tostring(UC.Clean(a5)), how) or nil)
        end
    end
end)

function M:Test()
    if not frame then return end
    value = 0
    testStart = GetTime()
end

function M:ApplySettings()
    if frame then Layout() end
end

function M:Enable()
    -- One time: the old default thickness (14) becomes the new default (10).
    if not self.db.thick10 then
        self.db.thick10 = true
        if self.db.thickness == 14 then self.db.thickness = 10 end
    end
    if not frame then Create() end
    Layout()
    frame:Show()
    frame:SetScript("OnUpdate", Update)
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    events:RegisterUnitEvent("UNIT_COMBAT", "target")
    events:RegisterEvent("PLAYER_ENTER_COMBAT")
    events:RegisterEvent("PLAYER_LEAVE_COMBAT")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    if not self.killHooked then
        self.killHooked = true
        UC:OnKill(function(info)
            -- Warrior.lua registers Execute as this class's finishing blow, so
            -- the core may report it as byFinisher (byExecute in older cores).
            local exec = info.byExecute or info.byFinisher
            Add(exec and GAIN_EXECUTE or GAIN_KILL,
                debugOn and ("kill" .. (exec and " (Execute)" or "") .. " guid=" .. tostring(info.guid)) or nil)
        end)
    end
end

function M:Disable()
    events:UnregisterAllEvents()
    value = 0
    if frame then
        frame:SetScript("OnUpdate", nil)
        frame:Hide()
    end
end

function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

function M:SetLocked(locked)
    if not frame then return end
    locked = locked and not self.moving
    preview = not locked
    frame:EnableMouse(not locked)
end

UC:RegisterModule("Momentum", M, "WARRIOR")
