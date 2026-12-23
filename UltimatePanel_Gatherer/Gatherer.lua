----------------------------------------------------------------------
-- UP: Gatherer
-- Cycles between Find Herbs and Find Minerals while you move.
-- If only one of the two is known, that one is simply kept active.
-- Based on TrackingCycler, but built into the panel (no data broker needed).
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local G = {
    key = "gatherer",
    name = "UP: Gatherer",
    order = 3,
    icon = "Interface\\Icons\\INV_Pick_02",
    tooltipBar = true,
    tooltipSide = true,
}
ns.Gatherer = G

local INTERVAL     = 1.6     -- minimum (and default) seconds between two tracking changes
local MAX_INTERVAL = 60      -- longest setting
local HERBS_ID     = 2383    -- Find Herbs
local MINERALS_ID  = 2580    -- Find Minerals

local function Cfg() return ns.db and ns.db.gatherer end

---------------------------------------------------------------- Spell helpers
-- (the client may offer the old or the new spell API)
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local n = C_Spell.GetSpellName(id)
        if n then return n end
    end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

local function SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    if GetSpellTexture then return GetSpellTexture(id) end
end

local function Usable(name)
    if not name then return false end
    if C_Spell and C_Spell.IsSpellUsable then return C_Spell.IsSpellUsable(name) and true or false end
    if IsUsableSpell then return IsUsableSpell(name) and true or false end
    return false
end

-- does the character know the tracking spell (Herbalism -> Find Herbs, Mining -> Find Minerals)?
-- true when the client cannot tell, so the feature is never hidden by mistake
local function Known(id)
    local ok, known = pcall(function()
        if IsPlayerSpell then return IsPlayerSpell(id) and true or false end
        if IsSpellKnown then return IsSpellKnown(id) and true or false end
        if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(id) and true or false end
    end)
    if ok and known ~= nil then return known end
    return true
end

G.Known = Known
G.HERBS_ID, G.MINERALS_ID = HERBS_ID, MINERALS_ID

function G.IsAvailable()
    return Known(HERBS_ID) or Known(MINERALS_ID)
end

-- The tracking spells play a sound every time they are switched. There is no way to mute only that
-- sound, so the effect sounds are switched off for a moment around the cast and restored right after.
local muteBusy = false
local function SfxBack()
    muteBusy = false
    local c = Cfg()
    if c then c.sfxMuted = nil end
    pcall(SetCVar, "Sound_EnableSFX", "1")
end
local function MuteBriefly()
    local c = Cfg()
    if muteBusy or not c or c.muteToggle == false then return end
    local ok, on = pcall(GetCVar, "Sound_EnableSFX")
    if not ok or on ~= "1" then return end              -- already off: nothing to mute or restore
    local lat = 0.1
    if GetNetStats then
        local _, _, home, world = GetNetStats()
        lat = math.max(home or 0, world or 0) / 1000
    end
    muteBusy = true
    c.sfxMuted = true                                   -- remembered, in case the game is closed in this moment
    if pcall(SetCVar, "Sound_EnableSFX", "0") then
        C_Timer.After(math.min(0.6, 0.2 + lat * 2), SfxBack)
    else
        muteBusy = false; c.sfxMuted = nil
    end
end

local function InCombat()
    return (InCombatLockdown() or UnitAffectingCombat("player")) and true or false
end

local function Cast(name)
    if not (name and CastSpellByName) then return end
    if InCombat() then return end          -- never switch tracking in combat
    pcall(MuteBriefly)
    pcall(CastSpellByName, name)
end

-- never leave the effect sounds off: restore when leaving the game or after a crash during the short moment
ns.RegisterEvent("PLAYER_LOGOUT", function() if muteBusy then SfxBack() end end)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    local c = Cfg()
    if c and c.sfxMuted and not muteBusy then SfxBack() end
end)

-- seconds between two changes while cycling (setting; never below the minimum)
local function Interval()
    local c = Cfg()
    local v = c and tonumber(c.interval) or INTERVAL
    return math.max(INTERVAL, math.min(MAX_INTERVAL, v))
end

---------------------------------------------------------------- Battlegrounds
-- No gathering there: the tracking is not cycled and the sparkles stay off in battlegrounds and arenas
function G.InPvP()
    local ok, inInstance, kind = pcall(IsInInstance)
    return ok and inInstance and (kind == "pvp" or kind == "arena") or false
end

---------------------------------------------------------------- State
local current = "herbalism"       -- tracking that was cast last
local nexttick = GetTime() + INTERVAL
local x, y = nil, nil
local last_movement = 0

local function GetPosition()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local ok, nx, ny = pcall(function()
        local mapID = C_Map.GetBestMapForUnit("player")
        if not mapID then return end
        local pos = C_Map.GetPlayerMapPosition(mapID, "player")
        if pos and pos.GetXY then return pos:GetXY() end
    end)
    if ok then return nx, ny end
end

---------------------------------------------------------------- Cycling
-- Is this tracking currently active on the player? true / false, or nil if the client can't tell
local function HasAura(name)
    local ok, result = pcall(function()
        if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
            return C_UnitAuras.GetAuraDataBySpellName("player", name) ~= nil
        end
        if AuraUtil and AuraUtil.FindAuraByName then
            return AuraUtil.FindAuraByName(name, "player") ~= nil
        end
    end)
    if ok then return result end
end

local lastSingle   -- single-spell mode when the active state can't be read: spell cast already

local frame = CreateFrame("Frame")
local acc = 0
frame:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.1 then return end
    acc = 0

    local cfg = Cfg()
    if not ns.ready or not cfg or not cfg.enabled or IsResting() or G.InPvP() then return end
    if SpellIsTargeting and SpellIsTargeting() then
        nexttick = GetTime() + 2.7
        return
    end
    if GetCursorInfo() then return end

    local inCombat = InCombat()
    if inCombat then
        nexttick = GetTime() + 1.25        -- off in combat: nothing is cast, the cycle waits
        return
    end
    local now = GetTime()
    local herbs, minerals = SpellName(HERBS_ID), SpellName(MINERALS_ID)
    local canHerbs, canMinerals = Usable(herbs), Usable(minerals)

    if not inCombat and (canHerbs and canMinerals) then
        -- both trackings known: cycle between them while moving
        local newx, newy = GetPosition()
        if not (newx == x and newy == y) then
            x, y = newx, newy
            last_movement = now
            if now >= nexttick then
                if current == "herbalism" then
                    Cast(minerals)
                    current = "mining"
                else
                    Cast(herbs)
                    current = "herbalism"
                end
                nexttick = now + Interval()
                ns.Refresh()
            end
        elseif last_movement + 0.4 < now then
            nexttick = now + 1.25
        end
    elseif not inCombat and (canHerbs or canMinerals) then
        -- only one of the two is known: just keep that tracking switched on
        local name = canHerbs and herbs or minerals
        local kind = canHerbs and "herbalism" or "mining"
        if current ~= kind then
            current = kind
            ns.Refresh()
        end
        if now >= nexttick then
            local active = HasAura(name)
            if active == false or (active == nil and lastSingle ~= name) then
                Cast(name)
                lastSingle = name
                nexttick = now + INTERVAL
            else
                nexttick = now + 2
            end
        end
    elseif last_movement + 0.4 < now then
        nexttick = now + 1.25
    end
end)

-- Errors after which the next change is postponed
local CANCEL_NAMES = {
    "ERR_NO_ATTACK_TARGET", "ERR_SPELL_COOLDOWN", "ERR_ABILITY_COOLDOWN", "ERR_GENERIC_NO_TARGET",
    "ERR_OUT_OF_RAGE", "ERR_BADATTACKFACING", "SPELL_FAILED_LINE_OF_SIGHT", "ERR_USE_TOO_FAR",
    "SPELL_FAILED_NOPATH", "SPELL_FAILED_MOVING", "ERR_BADATTACKPOS", "ERR_OUT_OF_RANGE",
    "SPELL_FAILED_NOT_BEHIND",
}
local cancel = {}
for _, name in ipairs(CANCEL_NAMES) do
    local text = _G[name]
    if text then cancel[text] = true end
end

local function Active()
    local cfg = Cfg()
    return ns.ready and cfg and cfg.enabled and not IsResting() and not G.InPvP() and not InCombat()
end

ns.RegisterEvent("UI_ERROR_MESSAGE", function(_, ...)
    if not Active() then return end
    for i = 1, select("#", ...) do
        if cancel[select(i, ...)] then
            nexttick = GetTime() + 2.7
            return
        end
    end
end)

-- After resurrecting, switch a tracking back on
local function Restore()
    lastSingle = nil
    if not Active() then return end
    local minerals, herbs = SpellName(MINERALS_ID), SpellName(HERBS_ID)
    if Usable(minerals) then
        Cast(minerals)
    elseif Usable(herbs) then
        Cast(herbs)
    end
end
ns.RegisterEvent("SPELLS_CHANGED", function() if ns.ready then ns.Refresh() end end)
ns.RegisterEvent("PLAYER_UNGHOST", Restore)
ns.RegisterEvent("PLAYER_ALIVE", Restore)

---------------------------------------------------------------- Panel
function G.OnInit()
    ns.db.gatherer = ns.db.gatherer or {}
    local c = ns.db.gatherer
    if c.enabled == nil then c.enabled = true end
end

-- the tracking shown on the panel: the one cast last, unless the character does not know it
local function ShownID()
    local id = current == "herbalism" and HERBS_ID or MINERALS_ID
    if not Known(id) then
        local other = id == HERBS_ID and MINERALS_ID or HERBS_ID
        if Known(other) then return other end
    end
    return id
end

function G.GetText()
    local c = Cfg()
    if not c or not c.enabled then return "|cff888888" .. L["Off"] .. "|r" end
    return SpellName(ShownID()) or ""
end

-- no text on the narrow left/right panel (the icon already shows the tracking)
function G.GetSideText() return "" end

function G.GetIcon()
    local c = Cfg()
    local tex = SpellIcon(ShownID())
    return tex or G.icon, not (c and c.enabled)
end

function G.OnClick()
    local c = Cfg()
    if not c then return end
    c.enabled = not c.enabled
    lastSingle = nil
    ns.Refresh()
end

function G.Tooltip(_, tt)
    local c = Cfg()
    local herbs, minerals = SpellName(HERBS_ID), SpellName(MINERALS_ID)
    tt:AddLine("UP: Gatherer", 1, 0.82, 0)
    tt:AddDoubleLine(L["Status"], (c and c.enabled) and ("|cff33ff33" .. L["Enabled"] .. "|r") or ("|cffff5555" .. L["Disabled"] .. "|r"),
        1, 1, 1, 1, 1, 1)
    if c and c.enabled then
        tt:AddDoubleLine(L["Tracking"], SpellName(ShownID()) or "-", 1, 1, 1, 1, 1, 1)
    end
    if not (Usable(herbs) or Usable(minerals)) then
        tt:AddLine(L["Requires %s or %s"]:format(herbs or "?", minerals or "?"), 1, 0.5, 0.2)
    end
    tt:AddLine(" ")
    tt:AddLine("|cff9d9d9d" .. L["Click to toggle cycling"] .. "|r")
end

function G.BuildSettings()
    local c = Cfg()
    if not G.IsAvailable() then return {} end
    local v = Interval()
    local e = {
        { kind = "check", text = L["Cycling enabled"], checked = (c and c.enabled) and true or false,
          func = function() c.enabled = not c.enabled; lastSingle = nil; ns.Refresh() end },
        -- seconds between two changes: from the minimum (default) up to 60, whole seconds above the minimum
        { kind = "stepper", text = L["Seconds between cycles"],
          display = (v == math.floor(v)) and string.format("%d", v) or string.format("%.1f", v),
          change = function(dir)
              local n
              if dir > 0 then n = math.floor(v) + 1 else n = math.ceil(v) - 1 end
              c.interval = math.max(INTERVAL, math.min(MAX_INTERVAL, n))
              nexttick = math.min(nexttick, GetTime() + c.interval)
          end },
    }
    e[#e + 1] = { kind = "check", text = L["Mute the sound when switching tracking"], checked = not (c and c.muteToggle == false),
                  func = function() c.muteToggle = (c.muteToggle == false) and true or false end }
    -- sparkles on herbs and ore veins (needs the matching tracking spell)
    local bqe = G.BQELoaded and G.BQELoaded()
    local function opt(key) return c and c[key] == true end
    local function toggle(key) c[key] = not opt(key); if ns.RefreshSparkles then ns.RefreshSparkles() end end
    e[#e + 1] = { kind = "section", text = L["Sparkles"] }
    -- the global game setting, the same one Ultimate Quest uses: shows its real state, and
    -- cannot be changed here while that addon is enabled
    e[#e + 1] = { kind = "check", text = L["Make herbs and ores glow"], checked = G.GlowOn and G.GlowOn() or false,
                  disabled = bqe, func = function() if G.SetGlow then G.SetGlow(not G.GlowOn()) end end }
    if bqe then
        e[#e + 1] = { kind = "label", text = L["Managed by Ultimate Quest while it is enabled."] }
    end
    e[#e + 1] = { kind = "section", text = L["Nearby herbs and ores"] }
    if Known(HERBS_ID) then
        e[#e + 1] = { kind = "check", text = L["Sparkle on herbs"], checked = opt("sparkleHerbs"),
                      func = function() toggle("sparkleHerbs") end }
    end
    if Known(MINERALS_ID) then
        e[#e + 1] = { kind = "check", text = L["Sparkle on ores"], checked = opt("sparkleOre"),
                      func = function() toggle("sparkleOre") end }
    end
    e[#e + 1] = { kind = "label", text = L["Doesn't work during combat."] }
    if not bqe then
        e[#e + 1] = { kind = "label", text = L["Want the same effect on quest items, and much more? Download the addon Ultimate Quest."] }
    end
    return e
end

ns.RegisterFeature(G)
