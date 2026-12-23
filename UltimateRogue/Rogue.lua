-- Ultimate Rogue - class module of Ultimate Combat
-- Tells Ultimate Combat what is special about rogues, and holds the rogue
-- helpers the modules share (combo points, energy). The shared features
-- (combat text, weapon skill, level-up banner, minimap button, settings
-- window) live in Ultimate Combat; this addon adds the rogue modules
-- (ability alerts, combo points, poison reminder) and their settings pages.

local ADDON_NAME, ns = ...
if ns.skip then return end
local UC = UltimateCombat

local VERSION = "0.2.3-beta"

---------------------------------------------------------------------------
-- Combo points
---------------------------------------------------------------------------

-- Raw combo points as the game reports them (0-5), or nil if hidden.
local function RawComboPoints()
    local cpType = Enum and Enum.PowerType and Enum.PowerType.ComboPoints
    if cpType and UnitPower then
        local cp = UC.Clean(UnitPower("player", cpType))
        if cp then return cp end
    end
    if GetComboPoints then return UC.Clean(GetComboPoints("player", "target")) end
end

-- Combo point owner tracking
--
-- In WoW: Forever combo points belong to the enemy they were built on: they
-- stay on it when you switch targets and are lost when you start building
-- on another enemy or when that enemy dies. Nothing carries them over to a
-- new target. The game only tells us the number, so we remember which enemy
-- they were built on and show them only while that enemy is your target.

local combo = {
    raw = 0,          -- last known raw value
    owner = nil,      -- GUID of the enemy holding the points
    castGUID = nil,   -- your target when you last cast a spell
    castTime = -100,
}

do
    local f = CreateFrame("Frame")
    f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    f:RegisterEvent("PLAYER_DEAD")
    f:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_DEAD" then
            combo.owner = nil
        else
            combo.castGUID = UC.Clean(UnitGUID("target"))
            combo.castTime = GetTime()
        end
    end)
end

-- Forget the points if their owner is seen dead (as target or nameplate).
local function CheckOwnerDead(unit)
    if not combo.owner then return end
    if UC.Clean(UnitGUID(unit)) == combo.owner and UC.Clean(UnitIsDead(unit)) then
        combo.owner = nil
    end
end

-- Combo points on your current target (0-5). Never nil.
function UC.GetComboPoints()
    local raw = RawComboPoints()
    local targetGUID = UC.Clean(UnitGUID("target"))

    if raw ~= nil then
        if raw == 0 then
            combo.owner = nil
        elseif raw ~= combo.raw then
            -- Points went up, or changed right after one of your casts:
            -- they now sit on the enemy you were attacking.
            local recentCast = GetTime() - combo.castTime < 1
            if raw > combo.raw or recentCast or not combo.owner then
                combo.owner = (recentCast and combo.castGUID) or targetGUID or combo.owner
            end
        end
        combo.raw = raw
    end

    -- In some places (dungeons, raids) the game hides the enemy's GUID from
    -- addons. Then we can't tell whose points they are: show them on the
    -- current living target (the game has no carry-over to a new target).
    if not targetGUID and UC.Clean(UnitExists("target")) then
        local dead = UC.Clean(UnitIsDead("target"))
        return (dead == false or dead == nil) and combo.raw or 0
    end

    CheckOwnerDead("target")
    if not combo.owner or not targetGUID or targetGUID ~= combo.owner then
        return 0
    end
    return combo.raw
end

-- Does the game hide the combo point count from addons right now (dungeons,
-- raids)? Returns hidden, rawValue. A hidden value can't be read or compared,
-- but a status bar can still show it (see the combo points module).
function UC.ComboPointsHidden()
    local cpType = Enum and Enum.PowerType and Enum.PowerType.ComboPoints
    if cpType and UnitPower then
        local v = UnitPower("player", cpType)
        if UC.IsSecret(v) then return true, v end
    end
    return false
end

-- Called by modules that see nameplates, to catch the owner dying while it
-- isn't your target.
function UC.CheckComboOwnerDead(unit) CheckOwnerDead(unit) end

function UC.GetMaxComboPoints()
    local cpType = Enum and Enum.PowerType and Enum.PowerType.ComboPoints
    if cpType and UnitPowerMax then
        local m = UC.Clean(UnitPowerMax("player", cpType))
        if m and m > 0 then return m end
    end
    return 5
end

---------------------------------------------------------------------------
-- Energy
---------------------------------------------------------------------------

-- Current and max energy, or nil if hidden.
function UC.GetEnergy()
    local eType = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3
    return UC.Clean(UnitPower("player", eType)), UC.Clean(UnitPowerMax("player", eType))
end

-- Puts your energy on a StatusBar. In combat the game may hide the energy
-- number from addons, but status bars can still display a hidden value, so
-- the raw value is handed straight to the bar. Only if the bar refuses it
-- is the last readable value used. Returns the readable energy (or nil).
--
-- Smoothing: the bar glides to each new value instead of jumping.
--   1. The client's own smooth mode (StatusBar interpolation) - works even
--      with hidden values.
--   2. Otherwise the addon animates the bar itself (needs a readable value).
local lastEnergy, lastMaxEnergy = 0, 100
local INTERPOLATION = Enum and Enum.StatusBarInterpolation
    and Enum.StatusBarInterpolation.ExponentialEaseOut
local SMOOTH_SPEED = 10 -- addon animation: higher = faster

local function SmoothOnUpdate(bar, elapsed)
    local target, cur = bar.smoothTarget, bar.smoothCur
    local diff = target - cur
    if math.abs(diff) < 0.05 then
        bar.smoothCur = target
        bar:SetValue(target)
        bar:SetScript("OnUpdate", nil)
        return
    end
    cur = cur + diff * math.min(1, elapsed * SMOOTH_SPEED)
    bar.smoothCur = cur
    bar:SetValue(cur)
end

-- Addon animation towards a readable value.
local function SmoothTo(bar, value)
    bar.smoothTarget = value
    if not bar.smoothCur then
        bar.smoothCur = value
        bar:SetValue(value)
        return
    end
    if bar.smoothCur ~= value then bar:SetScript("OnUpdate", SmoothOnUpdate) end
end

local function NativeSmooth(bar, maxV, value)
    bar:SetMinMaxValues(0, maxV)
    bar:SetValue(value, INTERPOLATION)
end

local function SetRaw(bar, maxV, value)
    bar:SetMinMaxValues(0, maxV)
    bar:SetValue(value)
end

function UC.SetEnergyBar(bar)
    local eType = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3
    local rawE, rawMax = UnitPower("player", eType), UnitPowerMax("player", eType)

    local e, m = UC.Clean(rawE), UC.Clean(rawMax)
    if e then lastEnergy = e end
    if m and m > 0 then lastMaxEnergy = m end

    -- 1. Client smooth mode
    if INTERPOLATION and not bar.noNativeSmooth then
        if pcall(NativeSmooth, bar, rawMax, rawE) then return e, m end
        bar.noNativeSmooth = true -- not supported: don't try again
    end
    -- 2. Addon animation
    if e and m and m > 0 then
        bar:SetMinMaxValues(0, m)
        SmoothTo(bar, e)
        return e, m
    end
    -- 3. Hidden value, no smoothing possible: show it directly.
    bar:SetScript("OnUpdate", nil)
    bar.smoothCur = nil
    if not pcall(SetRaw, bar, rawMax, rawE) then
        SetRaw(bar, lastMaxEnergy, lastEnergy)
    end
    return e, m
end

-- Prints what the game reports for your energy (for /ur energy).
function UC.ReportEnergy()
    local eType = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3
    local rawE, rawMax = UnitPower("player", eType), UnitPowerMax("player", eType)
    local function Describe(v)
        if UC.IsSecret(v) then return "|cffff8000hidden by the game|r" end
        return tostring(v)
    end
    local _, powerToken = UnitPowerType("player")
    UC:Print(string.format("Energy: %s / %s  (power type %s = %s, main power: %s)",
        Describe(rawE), Describe(rawMax), tostring(eType),
        tostring(Enum and Enum.PowerType and Enum.PowerType.Energy), tostring(powerToken)))
end

---------------------------------------------------------------------------
-- Rogue stats on the level-up banner: 5-point finishers, openers from
-- Stealth, Pick Pocket gold (finishing blows come from the kill tracker).
---------------------------------------------------------------------------

local FINISHERS, OPENERS, PICK_POCKET
local function SpellSets()
    if FINISHERS then return end
    -- Eviscerate, Rupture, Slice and Dice, Kidney Shot, Expose Armor (+ Venom, new in Forever)
    FINISHERS = UC.NameSet({ 2098, 1943, 5171, 408, 8647 },
        { "Eviscerate", "Rupture", "Slice and Dice", "Kidney Shot", "Expose Armor", "Venom" })
    -- Ambush, Cheap Shot, Garrote
    OPENERS = UC.NameSet({ 8676, 1833, 703 }, { "Ambush", "Cheap Shot", "Garrote" })
    PICK_POCKET = UC.NameSet({ 921 }, { "Pick Pocket" })
end

-- Recent state, sampled every frame: when you last had 5 combo points and
-- when you were last in Stealth (both are gone by the time a cast succeeds).
local lastFiveCP, lastStealthed = -100, -100
local pickAt, pickLoot, pickClosedAt = -100, false, -100
local lastMoney
local levelUp -- the level-up module while its rogue stats run

local rogueEvents = CreateFrame("Frame")
rogueEvents:Hide()
rogueEvents:SetScript("OnUpdate", function()
    if not (levelUp and levelUp.enabled) then return end
    local now = GetTime()
    local cpType = Enum and Enum.PowerType and Enum.PowerType.ComboPoints
    local cp = cpType and UC.Clean(UnitPower("player", cpType))
    if (not cp or cp == 0) and GetComboPoints then cp = UC.Clean(GetComboPoints("player", "target")) end
    if cp and cp >= 5 then lastFiveCP = now end
    if IsStealthed and UC.Clean(IsStealthed()) then lastStealthed = now end
end)
rogueEvents:SetScript("OnEvent", function(_, event, ...)
    if not (levelUp and levelUp.enabled) then return end
    local now = GetTime()
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        local name = UC.GetSpellName(UC.Clean(spellID) or 0)
        if not name then return end
        SpellSets()
        local s = levelUp:Stats()
        if FINISHERS[name] and now - lastFiveCP < 0.5 then
            s.fivePoint = (s.fivePoint or 0) + 1
        elseif OPENERS[name] and now - lastStealthed < 0.5 then
            s.openers = (s.openers or 0) + 1
        elseif PICK_POCKET[name] then
            pickAt = now
        end
    elseif event == "LOOT_OPENED" then
        -- The loot window right after Pick Pocket is the victim's pocket.
        if now - pickAt < 2 then pickLoot = true end
    elseif event == "LOOT_CLOSED" then
        if pickLoot then pickClosedAt = now end
        pickLoot = false
    elseif event == "PLAYER_MONEY" then
        local money = GetMoney()
        local gained = lastMoney and money - lastMoney or 0
        lastMoney = money
        if gained > 0 and (pickLoot or now - pickAt < 2 or now - pickClosedAt < 1) then
            local s = levelUp:Stats()
            s.picked = (s.picked or 0) + gained
        end
    end
end)

local function StartRogueStats(m)
    levelUp = m
    lastMoney = GetMoney()
    rogueEvents:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    rogueEvents:RegisterEvent("LOOT_OPENED")
    rogueEvents:RegisterEvent("LOOT_CLOSED")
    rogueEvents:RegisterEvent("PLAYER_MONEY")
    rogueEvents:Show()
end

local function StopRogueStats()
    rogueEvents:UnregisterAllEvents()
    rogueEvents:Hide()
end

---------------------------------------------------------------------------
-- Registration
---------------------------------------------------------------------------

UC:RegisterClass("ROGUE", {
    addon = ADDON_NAME,
    title = "Ultimate Rogue",
    version = VERSION,
    api = 1,
    color = "fff569",
    rgb = { 1, 0.96, 0.41 },
    savedVariable = "UltimateRogueDB",
    -- Icon on its card in the settings, if the game has no round class emblems.
    cardIcon = "Interface\\Icons\\ClassIcon_Rogue",
    minimapAngle = 225,
    slash = { "/ur", "/ultimaterogue" },

    -- Extra slash commands (/uc <name> or /ur <name>).
    commands = {
        -- What the game reports for your energy (for troubleshooting).
        energy = function() UC.ReportEnergy() end,
        -- Which abilities the alerts found, and whether you know them.
        check = function()
            local al = UC.modules.Alerts
            if al and al.Report then al:Report() end
        end,
        -- What the game hides from addons about combo points (for troubleshooting, e.g. in a dungeon).
        combodebug = function()
            local function Describe(label, v)
                UC:Print(label .. ": " .. (UC.IsSecret(v) and "|cffff8000hidden by the game|r" or tostring(v)))
            end
            local cpType = Enum and Enum.PowerType and Enum.PowerType.ComboPoints
            Describe("combo points (UnitPower)", cpType and UnitPower("player", cpType))
            if GetComboPoints then Describe("combo points (GetComboPoints)", GetComboPoints("player", "target")) end
            Describe("target exists", UnitExists("target"))
            Describe("target GUID", UnitGUID("target"))
            Describe("target dead", UnitIsDead("target"))
            Describe("target attackable", UnitCanAttack("player", "target"))
            Describe("player in combat", UnitAffectingCombat("player"))
            local inInstance, instanceType = IsInInstance()
            UC:Print("instance: " .. tostring(inInstance) .. " (" .. tostring(instanceType) .. ")")
            UC:Print("shown by the addon: " .. tostring(UC.GetComboPoints()) .. " combo points")
        end,
        -- What was found of the game's combo points on the target frame.
        gamecombo = function()
            local cp = UC.modules.ComboPoints
            if cp and cp.ReportGameCombo then cp:ReportGameCombo() end
        end,
    },
    help = { { "check  ", "CMD_CHECK" } },

    -- Kill tracker: kills by Eviscerate / Rupture count as finishing blows.
    finishers = { ids = { 2098, 1943 }, names = { "Eviscerate", "Rupture" } },

    combatText = {
        nonDamage = {
            "Stealth", "Vanish", "Sprint", "Evasion", "Slice and Dice", "Expose Armor",
            "Sap", "Blind", "Distract", "Kidney Shot", "Cheap Shot", "Feint",
            "Pick Pocket", "Pick Lock", "Detect Traps", "Disarm Trap", "Cold Blood",
            "Preparation", "Adrenaline Rush", "Blade Flurry", "Premeditation",
            "Rupture", "Garrote", "Venom",
        },
        -- The same spells by ID, so their names are known in the client's language.
        -- Stealth, Vanish, Sprint, Evasion, Slice and Dice, Expose Armor, Sap, Blind,
        -- Distract, Kidney Shot, Cheap Shot, Feint, Pick Pocket, Pick Lock, Detect
        -- Traps, Disarm Trap, Cold Blood, Preparation, Adrenaline Rush, Blade Flurry,
        -- Premeditation, Rupture, Garrote.
        nonDamageIDs = { 1784, 1856, 2983, 5277, 5171, 8647, 6770, 2094, 1725, 408,
            1833, 1966, 921, 1804, 2836, 1842, 14177, 14185, 13750, 13877, 14183, 1943, 703 },
        -- Applying a poison to your weapon is a cast too, but never hits anything.
        nonDamageWords = { "poison", "gift" },
        sample = { id = 1752, name = "Sinister Strike" },
    },

    levelUp = {
        stats = {
            { key = "finishers", label = "LVL_FINISHERS", example = 12, hideZero = true },
            { key = "fivePoint", label = "LVL_FIVE", example = 17, hideZero = true },
            { key = "openers", label = "LVL_OPENERS", example = 9, hideZero = true },
            { key = "picked", example = 12405, hideZero = true,
              format = function(v, L, M) return string.format(L.LVL_PICKED, M.FormatMoney(v)) end },
        },
        lines = {
            { "time", "kills", "streak" },
            { "finishers", "fivePoint" },
            { "openers", "picked" },
        },
        OnKill = function(info, s)
            if info.byFinisher then s.finishers = (s.finishers or 0) + 1 end
        end,
        Start = StartRogueStats,
        Stop = StopRogueStats,
    },
})
