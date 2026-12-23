----------------------------------------------------------------------
-- UP: Gatherer sparkles
-- Herbs and ore veins sparkle when you are close to them.
-- Blizzard's soft targeting always picks one interaction target (the
-- "softinteract" unit) and can give it a nameplate; a small cluster of glints
-- is hung on that nameplate. Its state ("ready", "far", "locked") comes from
-- the interact range check and the cursor icon.
--
-- Soft-target handling and glint animation based on Forever Loot Sparkles
-- by Ashtar Senior (GPL-3.0-or-later), via Ultimate Quest.
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)

local G = ns.Gatherer

local SOFT = "softinteract"
local TEXTURE = "Interface\\AddOns\\UltimatePanel\\Glint"   -- the texture lives in the core addon
local FALLBACK_TEXTURE = "Interface\\Cooldown\\star4"
local BQE = "BetterQuestEnhancer"

-- category -> option key (the options are on unless switched off)
local CATEGORY_OPTIONS = { herbs = "sparkleHerbs", ore = "sparkleOre" }

local RANGE = 60           -- soft target range in yards, the game still drops the target past about 15 yards
local ARC = 2              -- 0 = straight ahead, 1 = in front, 2 = all around
local OFFSET_Y = -45       -- from the nameplate down to the object (pixels)
local SPREAD = 46          -- radius the glints appear in (pixels)
local GLINT_SIZE = 34
local GLINT_COUNT = 7
local GOLD = { 1, 0.88, 0.52 }
local GREY = { 0.62, 0.62, 0.62 }

local POLL_INTERVAL = 0.12 -- re-check of target and state (seconds)
local FADE_IN = 0.35
local BLEND_TIME = 0.30    -- fade between states
local STATE_DELAY = 0.15   -- a state must hold this long before it shows (no flicker at the range edge)
local LOCK_DELAY = 0.60    -- same for "locked", confirmed more carefully

-- Cvars this module changes; their original values are saved and put back
-- once every category is switched off.
local MANAGED_CVARS = {
    "SoftTargetInteract", "SoftTargetNameplateInteract", "SoftTargetInteractRange",
    "SoftTargetInteractArc", "SoftTargetInteractOnlyInRange",
    "SoftTargetIconInteract", "SoftTargetIconGameObject", "SoftTargetLowPriorityIcons",
}

-- Cursor files (Interface\Cursor\*.blp) -> category
local CURSOR_CATEGORY = {
    Mine = "ore", GatherHerbs = "herbs",
    Quest = "other", QuestRepeatable = "other", QuestTurnIn = "other",
    Interact = "other", PickLock = "other", LootAll = "other", Pickup = "other",
}

-- The client returns a fileID, a path (Interface\Cursor\Mine) or an atlas name
-- (Cursor_Crosshair_UnableMine_64), so keywords are searched in the string.
local CURSOR_KEYWORDS = {
    { "gather", "herbs" },
    { "mine", "ore" },
    { "quest", "other" },
    { "lootall", "other" },
    { "pickup", "other" },
    { "picklock", "other" },
    { "interact", "other" },
}

local gateOpen              -- is the game's own target nameplate on? nil = apply again
local pendingCVars = false  -- "apply" or "restore" once combat ends
local directWorks = false   -- GetNamePlateForUnit("softinteract") has worked for an object
local activeUnits = {}      -- nameplateN token -> true
local cursorLookup = {}     -- fileID -> { category, greyed out }

local sparkle = {}          -- the one sparkle frame and its animation state

local sin, cos, sqrt, random, min, max, pi = math.sin, math.cos, math.sqrt, math.random, math.min, math.max, math.pi

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- Calls that touch other units can error or return secret values; both count as "unknown"
local function SafeCall(func, ...)
    if not func then return nil end
    local ok, result = pcall(func, ...)
    if not ok or IsSecret(result) then return nil end
    return result
end

local function Lerp(a, b, t) return a + (b - a) * t end

local function Approach(value, target, step)
    if value < target then return min(value + step, target) end
    return max(value - step, target)
end

---------------------------------------------------------------- settings
local function Cfg() return ns.db and ns.db.gatherer end

-- Ultimate Quest shares the game settings below, so the two work side by side
function G.BQELoaded()
    if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(BQE) and true or false end
    if IsAddOnLoaded then return IsAddOnLoaded(BQE) and true or false end
    return false
end

-- is the option for this category on, and does the character know the matching tracking?
local function CategoryOn(category)
    local c = Cfg()
    if not (c and c[CATEGORY_OPTIONS[category]] == true) then return false end
    if category == "herbs" then return G.Known(G.HERBS_ID) end
    return G.Known(G.MINERALS_ID)
end

local function IsActive()
    if G.InPvP and G.InPvP() then return false end   -- not in battlegrounds and arenas
    return CategoryOn("herbs") or CategoryOn("ore")
end

---------------------------------------------------------------- loot glow (global game setting)
-- The game's own loot sparkle only shows while outline mode is off, so this switches outline
-- mode off and "show loot effect" on (like /console graphicsOutlineMode 0 and
-- outlineModeShowLootEffectWhenDisabled 1). It is the same setting Ultimate Quest uses
-- for "Make quest items glow", so the checkbox shows the real state of the game setting.
-- The game applies it after a restart.
local GLOW_CVARS = {
    { name = "graphicsOutlineMode", on = "0" },
    { name = "raidGraphicsOutlineMode", on = "0" },
    { name = "OutlineEngineMode", on = "0" },
    { name = "RAIDOutlineEngineMode", on = "0" },
    { name = "outlineModeShowLootEffectWhenDisabled", on = "1", off = "0" },
}
local glowPending = false

local function GetCV(name)
    local ok, value = pcall(C_CVar.GetCVar, name)
    if ok and type(value) == "string" then return value end
end

local function SetCV(name, value)
    return pcall(C_CVar.SetCVar, name, value)
end

-- true when the game settings for the loot glow are in place (whoever put them there)
function G.GlowOn()
    local known = false
    for _, cv in ipairs(GLOW_CVARS) do
        local v = GetCV(cv.name)
        if v ~= nil then
            known = true
            if v ~= cv.on then return false end
        end
    end
    return known
end

local function ApplyGlow()
    if InCombatLockdown() then glowPending = true return end
    glowPending = false
    local c = Cfg()
    c.glowPrevious = c.glowPrevious or {}
    for _, cv in ipairs(GLOW_CVARS) do
        local cur = GetCV(cv.name)
        if cur ~= nil and cur ~= cv.on then
            if c.glowPrevious[cv.name] == nil then c.glowPrevious[cv.name] = cur end
            SetCV(cv.name, cv.on)
        end
    end
end

local function RemoveGlow()
    if InCombatLockdown() then glowPending = true return end
    glowPending = false
    local c = Cfg()
    local prev = c.glowPrevious or {}
    for _, cv in ipairs(GLOW_CVARS) do
        local cur = GetCV(cv.name)
        local target = prev[cv.name] or cv.off
        if not target and C_CVar.GetCVarDefault then
            local ok, d = pcall(C_CVar.GetCVarDefault, cv.name)
            if ok and type(d) == "string" then target = d end
        end
        if cur ~= nil and target and cur ~= target then SetCV(cv.name, target) end
    end
    c.glowPrevious = nil
end

-- the master checkbox of the settings page
function G.SetGlow(on)
    local c = Cfg()
    if not c or G.BQELoaded() then return end
    c.lootGlow = on and true or false
    if on then ApplyGlow() else RemoveGlow() end
    if InCombatLockdown() then
        print("|cff33ccffUP:|r " .. ns.L["Doesn't work during combat."])
    else
        print("|cff33ccffUP:|r " .. ns.L["Restart the game to apply the glow change."])
    end
end

---------------------------------------------------------------- Cvars
local function GetCVarValue(name)
    local ok, value = pcall(C_CVar.GetCVar, name)
    if ok then return value end
end

-- Only touches cvars this client knows
local function SetCVarValue(name, value)
    if GetCVarValue(name) == nil then return end
    pcall(C_CVar.SetCVar, name, tostring(value))
end

-- The game's nameplate on the interaction target, which the sparkle hangs on.
-- It is only switched on for objects that get a sparkle, so NPCs, mailboxes
-- and the like still work with the interact key without a nameplate popping up.
-- With Ultimate Quest running, it closes the nameplate for everything that is not a
-- quest object; so the real value is checked every time, and this addon only closes
-- the nameplate it opened itself (never while a quest object is targeted: keep).
local iOpened = false
local function SetGate(open, keep)
    if InCombatLockdown() then return end
    if G.BQELoaded() then
        local real = GetCVarValue("SoftTargetNameplateInteract")
        if open then
            if real ~= "1" then SetCVarValue("SoftTargetNameplateInteract", 1) end
            iOpened = true
        elseif iOpened and not keep then
            if real == "1" then SetCVarValue("SoftTargetNameplateInteract", 0) end
            iOpened = false
        end
        return
    end
    if open == gateOpen then return end
    gateOpen = open
    SetCVarValue("SoftTargetNameplateInteract", open and 1 or 0)
end

local Evaluate

local function ApplyCVars()
    if InCombatLockdown() then pendingCVars = "apply" return end
    local db = ns.db
    -- with Ultimate Quest the original values are its business: nothing is saved here
    db.sparkleSavedCVars = db.sparkleSavedCVars or {}
    for _, name in ipairs(G.BQELoaded() and {} or MANAGED_CVARS) do
        if db.sparkleSavedCVars[name] == nil then
            db.sparkleSavedCVars[name] = GetCVarValue(name) or false
        end
    end
    SetCVarValue("SoftTargetInteract", 3)             -- interaction soft target always on
    SetCVarValue("SoftTargetInteractRange", RANGE)
    SetCVarValue("SoftTargetInteractArc", ARC)
    SetCVarValue("SoftTargetInteractOnlyInRange", 0)  -- also find objects outside interact range
    -- World objects only get a soft-target nameplate (which the sparkle hangs
    -- on) with SoftTargetIconGameObject on. The icon drawn on that nameplate
    -- (gear, pickaxe ...) is Blizzard's SoftTargetIconInteract, kept off: the
    -- sparkle marks the object.
    SetCVarValue("SoftTargetIconGameObject", 1)
    SetCVarValue("SoftTargetIconInteract", 0)
    SetCVarValue("SoftTargetLowPriorityIcons", 1)
    gateOpen = nil
    Evaluate()
end

local function RestoreCVars()
    if InCombatLockdown() then pendingCVars = "restore" return end
    local db = ns.db
    if not db.sparkleSavedCVars then return end
    if G.BQELoaded() then db.sparkleSavedCVars = nil return end   -- Ultimate Quest still needs them
    for name, value in pairs(db.sparkleSavedCVars) do
        if value ~= false then SetCVarValue(name, value) end
    end
    db.sparkleSavedCVars = nil
    gateOpen = nil
end

---------------------------------------------------------------- Classification
local probe = UIParent:CreateTexture(nil, "BACKGROUND") -- hidden, reads the cursor icon
probe:Hide()

if GetFileIDFromPath then
    for name, category in pairs(CURSOR_CATEGORY) do
        for _, prefix in ipairs({ "", "Unable" }) do
            local path = "Interface\\Cursor\\" .. prefix .. name
            local id = SafeCall(GetFileIDFromPath, path) or SafeCall(GetFileIDFromPath, path .. ".blp")
            if id then cursorLookup[id] = { category, prefix ~= "" } end
        end
    end
end

-- Category and "greyed out" flag (Unable variant: can't interact right now) of a cursor name
local function ReadCursorName(name)
    if type(name) ~= "string" then return nil end
    name = name:lower()
    local blocked = name:find("unable", 1, true) ~= nil
    for _, entry in ipairs(CURSOR_KEYWORDS) do
        if name:find(entry[1], 1, true) then return entry[2], blocked end
    end
    return nil, blocked
end

-- Returns the object's category and whether its cursor is greyed out
local function Classify(unit)
    local category, blocked
    if SafeCall(SetUnitCursorTexture, probe, unit, nil, true) then
        local texture = probe:GetTexture()
        local atlas = probe.GetAtlas and probe:GetAtlas()
        if IsSecret(texture) then texture = nil end
        if IsSecret(atlas) then atlas = nil end
        local known = type(texture) == "number" and cursorLookup[texture]
        if known then
            category, blocked = known[1], known[2]
        else
            category, blocked = ReadCursorName(texture)
            if not category then
                local fromAtlas, atlasBlocked = ReadCursorName(atlas)
                category, blocked = fromAtlas, blocked or atlasBlocked
            end
        end
    end
    return category, blocked or false
end

-- "ready": can interact; "far": too far; "locked": in range but the game
-- refuses (skill too low, node locked ...)
local function ReadState(unit, blocked)
    local inRange = UnitIsInInteractRange and SafeCall(UnitIsInInteractRange, unit)
    if inRange == false then return "far" end
    if blocked then return inRange == true and "locked" or "far" end
    return "ready"
end

---------------------------------------------------------------- Target
local function GetNamePlate(unit)
    return C_NamePlate and SafeCall(C_NamePlate.GetNamePlateForUnit, unit)
end

-- true, false, or nil when the client won't say (secret values). A world
-- object does not "exist" as far as UnitExists is concerned.
local function SoftTargetExists()
    local isUnit, isObject = SafeCall(UnitExists, SOFT), SafeCall(UnitIsGameObject, SOFT)
    if isUnit == true or isObject == true then return true end
    if isUnit == false and isObject == false then return false end
    return nil
end

-- Returns the unit token to query, its nameplate (nil if the game doesn't show
-- it, or not yet) and, without a readable target, whether that is for lack of knowing.
local function ResolveTarget()
    local exists = SoftTargetExists()
    if exists == false then return nil end
    local plate = GetNamePlate(SOFT)
    if plate then
        if not directWorks and SafeCall(UnitIsGameObject, SOFT) == true then directWorks = true end
        return SOFT, plate
    end
    if not directWorks then
        for unit in pairs(activeUnits) do
            if SafeCall(UnitIsGameObject, unit) == true or SafeCall(UnitIsUnit, unit, SOFT) == true then
                plate = GetNamePlate(unit)
                if plate then return unit, plate end
            end
        end
    end
    if exists then return SOFT, nil end
    return nil, nil, true
end

---------------------------------------------------------------- Sparkle
-- Places a glint somewhere new in a flattened disc, after a short dark pause
local function Respawn(glint, now)
    local angle, reach = random() * 2 * pi, sqrt(random())
    glint.x, glint.y = cos(angle) * reach * SPREAD, sin(angle) * reach * SPREAD * 0.75
    glint.life = 0.6 + 0.8 * random()
    glint.scale = 0.5 + 0.7 * random()
    glint.angle = random() * 2 * pi
    glint.turn = (random() - 0.5) * 2
    glint.age = now and 0 or -0.6 * random()
end

local function Animate(self, elapsed)
    if elapsed > 0.1 then elapsed = 0.1 end -- no jump after a frame freeze
    sparkle.appear = Approach(sparkle.appear, 1, elapsed / FADE_IN)
    sparkle.ready = Approach(sparkle.ready, sparkle.state == "ready" and 1 or 0, elapsed / BLEND_TIME)
    sparkle.locked = Approach(sparkle.locked, sparkle.state == "locked" and 1 or 0, elapsed / BLEND_TIME)

    local ready, locked = sparkle.ready, sparkle.locked
    -- dimmer and calmer out of range, grey and slow on a locked node
    local alpha = sparkle.appear * Lerp(0.55, 1, ready) * (1 - 0.55 * locked)
    local speed = Lerp(0.8, 1.2, ready) * (1 - 0.5 * locked)
    local r = Lerp(GOLD[1], GREY[1], locked)
    local g = Lerp(GOLD[2], GREY[2], locked)
    local b = Lerp(GOLD[3], GREY[3], locked)

    for _, glint in ipairs(sparkle.glints) do
        glint.age = glint.age + elapsed * speed
        if glint.age >= glint.life then Respawn(glint) end
        local shine = glint.age > 0 and sin(pi * glint.age / glint.life) or 0
        local texture = glint.texture
        texture:SetPoint("CENTER", self, "CENTER", glint.x, glint.y + 10 * max(glint.age, 0))
        local size = max(GLINT_SIZE * glint.scale * (0.35 + 0.65 * shine), 0.01)
        texture:SetSize(size, size)
        texture:SetRotation(glint.angle + glint.turn * max(glint.age, 0))
        texture:SetVertexColor(r, g, b, min(alpha * shine, 1))
    end
end

local function CreateSparkle()
    local frame = CreateFrame("Frame")
    frame:SetSize(1, 1)
    frame:Hide()
    sparkle.glints = {}
    for i = 1, GLINT_COUNT do
        local texture = frame:CreateTexture(nil, "OVERLAY")
        if texture:SetTexture(TEXTURE) == false then texture:SetTexture(FALLBACK_TEXTURE) end
        texture:SetBlendMode("ADD")
        texture:SetVertexColor(1, 1, 1, 0)
        if texture.SetSnapToPixelGrid then
            texture:SetSnapToPixelGrid(false)
            texture:SetTexelSnappingBias(0)
        end
        sparkle.glints[i] = { texture = texture }
    end
    frame:SetScript("OnUpdate", Animate)
    sparkle.frame = frame
    return frame
end

local function Release()
    if not sparkle.anchor then return end
    sparkle.frame:Hide()
    sparkle.frame:ClearAllPoints()
    sparkle.frame:SetParent(nil)
    sparkle.anchor, sparkle.retarget = nil, nil
end

local function Attach(plate, state)
    local frame = sparkle.frame or CreateSparkle()
    frame:SetParent(plate)
    -- below the nameplate content, so its text stays readable
    local ok, level = pcall(plate.GetFrameLevel, plate)
    if ok and level and not IsSecret(level) then frame:SetFrameLevel(max(level - 1, 0)) end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", plate, "CENTER", 0, OFFSET_Y)
    frame:SetIgnoreParentAlpha(true)

    sparkle.anchor = plate
    sparkle.state, sparkle.pending = state, nil
    sparkle.ready = state == "ready" and 1 or 0
    sparkle.locked = state == "locked" and 1 or 0
    sparkle.appear = 0
    for _, glint in ipairs(sparkle.glints) do Respawn(glint) end
    frame:Show()
end

-- A new state only shows once it is stable
local function ProposeState(state)
    if state == sparkle.state then sparkle.pending = nil return end
    local now = GetTime()
    if sparkle.pending ~= state then
        sparkle.pending, sparkle.pendingSince = state, now
    elseif now - sparkle.pendingSince >= (state == "locked" and LOCK_DELAY or STATE_DELAY) then
        sparkle.pending = nil
        sparkle.state = state
        if state == "ready" then
            -- every glint starts over at once: the "in range" burst
            for _, glint in ipairs(sparkle.glints) do Respawn(glint, true) end
        end
    end
end

-- Finds the current interaction target, then brings the game's nameplate (on
-- only for nodes that get a sparkle) and the sparkle itself in line with it
function Evaluate()
    if not IsActive() then Release() return end
    local unit, plate, unknown = ResolveTarget()
    -- only world objects sparkle: no NPCs, no corpses
    if not unit or SafeCall(UnitIsGameObject, unit) ~= true then
        SetGate(unknown == true) -- when in doubt, let the game show its target
        Release()
        return
    end

    local category, blocked = Classify(unit)
    local wanted = category ~= nil and CATEGORY_OPTIONS[category] ~= nil and CategoryOn(category)
    -- other objects (quest objects ...) are left alone when Ultimate Quest is running
    SetGate(wanted, not wanted and not CATEGORY_OPTIONS[category or ""])
    if not wanted or not plate then
        -- without a plate it has just been asked for; the sparkle follows when it arrives
        Release()
        return
    end

    local state = ReadState(unit, blocked)
    if sparkle.anchor ~= plate or sparkle.retarget then
        Release()
        Attach(plate, state)
    else
        ProposeState(state)
    end
end

---------------------------------------------------------------- Events and settings
local poller = CreateFrame("Frame")
poller:Hide()
local sinceCheck, recheck = 0, 0
poller:SetScript("OnUpdate", function(_, elapsed)
    sinceCheck = sinceCheck + elapsed
    if sinceCheck >= POLL_INTERVAL then
        sinceCheck = 0
        -- Ultimate Quest puts the old values back when its own sparkles are switched off
        recheck = recheck + 1
        if recheck >= 16 and G.BQELoaded() and not InCombatLockdown() then
            recheck = 0
            if GetCVarValue("SoftTargetInteract") ~= "3" then ApplyCVars() end
        end
        Evaluate()
    end
end)

function ns.RefreshSparkles()
    if not ns.db then return end
    if IsActive() then
        ApplyCVars()
    else
        Release()
        if G.BQELoaded() then SetGate(false) end   -- close the nameplate this addon had opened
        RestoreCVars()
    end
    poller:SetShown(IsActive())
end

-- Account-synced settings can arrive after PLAYER_LOGIN and overwrite ours
local function Reapply()
    if ns.db and IsActive() then ApplyCVars() end
end

ns.RegisterEvent("PLAYER_LOGIN", function()
    if not ns.db then return end
    local c = Cfg()
    -- the glow setting is put back at login (graphics presets switch outline mode on again)
    if c and c.lootGlow and not G.BQELoaded() then ApplyGlow() end
    ns.RefreshSparkles()
end)
ns.RegisterEvent("VARIABLES_LOADED", Reapply)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", function() if ns.db then ns.RefreshSparkles() end end)
ns.RegisterEvent("SPELLS_CHANGED", function() if ns.db then ns.RefreshSparkles() end end)

-- Cvars can't change in combat: close the nameplate just before. Left open,
-- every lootable corpse would keep a nameplate until the fight ends; the price
-- is that nodes don't sparkle during combat.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    if ns.db and IsActive() then SetGate(false) end
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if not ns.db then return end
    if glowPending then
        local c = Cfg()
        if c and c.lootGlow then ApplyGlow() else RemoveGlow() end
    end
    if pendingCVars == "apply" then
        ApplyCVars()
    elseif pendingCVars == "restore" then
        RestoreCVars()
    end
    pendingCVars = false
    Evaluate()
end)

ns.RegisterEvent("NAME_PLATE_UNIT_ADDED", function(_, unit)
    activeUnits[unit] = true
    if ns.db and IsActive() then Evaluate() end
end)

ns.RegisterEvent("NAME_PLATE_UNIT_REMOVED", function(_, unit)
    activeUnits[unit] = nil
    local plate = GetNamePlate(unit)
    if plate and plate == sparkle.anchor then Release() end
end)

ns.RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED", function(_, oldTarget, newTarget)
    if not (ns.db and IsActive()) then return end
    -- a nameplate recycled from one target to the next doesn't show the change by itself
    if not IsSecret(oldTarget) and not IsSecret(newTarget) and oldTarget and newTarget and oldTarget ~= newTarget then
        sparkle.retarget = sparkle.anchor ~= nil
    end
    Evaluate()
end)
