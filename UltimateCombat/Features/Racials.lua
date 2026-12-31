-- Ultimate Combat - Racials
-- Icons of the racial abilities of your race, each one switched on or off on its
-- own. A racial with a cooldown shows the time left in numbers; one without
-- (Find Treasure, ...) is just the icon. Only the racials of the race you are
-- playing are ever offered or shown.
--
-- The abilities are looked for in your spellbook (by spell ID, and by name for
-- the ones added by WoW: Forever), so only trained ones appear.

local _, UC = ...

-- race: the key from PlayerRace(); faction: only for that faction (Skyborne);
-- ids: spell IDs (every rank); names: English names (the game's own name for an
-- ID is added in the player's language); cd: cooldown in seconds, only used
-- while the game hides the real cooldown; on: shown by default; combat: true = a
-- racial for fights (shown only in combat), false = a utility racial (only out of combat);
-- dur: seconds its buff lasts on you (used while the game hides your buffs, in combat);
-- sure: the buff has the ability's own name, so "not on you" can be believed;
-- buffIDs / buffNames: the buff, when it isn't called like the ability.
-- While the buff is on you the icon stays, with the buff's time left in yellow;
-- when the buff ends it shows the cooldown.
local RACIALS = {
    -- Alliance
    { key = "willtosurvive", race = "human",    ids = { 59752 }, names = { "Will to Survive" }, cd = 120, on = true, combat = true,  en = "Will to Survive" },
    { key = "perception",    race = "human",    ids = { 20600 }, names = { "Perception" },      cd = 180, on = true, combat = true,dur = 20, sure = true,  en = "Perception" },
    { key = "stoneform",     race = "dwarf",    ids = { 20594 }, names = { "Stoneform" },       cd = 180, on = true, combat = true, dur = 8, sure = true,  en = "Stoneform" },
    { key = "findtreasure",  race = "dwarf",    ids = { 2481 },  names = { "Find Treasure" },             on = true, perm = true, combat = false,sure = true,  en = "Find Treasure" },
    { key = "eluneslight",   race = "nightelf", ids = {},        names = { "Elune's Light" },             on = true, combat = true, dur = 15, sure = true, en = "Elune's Light" },
    { key = "shadowmeld",    race = "nightelf", ids = { 20580 }, names = { "Shadowmeld" },      cd = 120, on = true, combat = false, sure = true,  en = "Shadowmeld" },
    { key = "escapeartist",  race = "gnome",    ids = { 20589 }, names = { "Escape Artist" },   cd = 60,  on = true, combat = true, dur = 3, sure = true, en = "Escape Artist" },
    { key = "eureka",        race = "gnome",    ids = {},        names = { "Eureka!" },                   on = true, combat = true, dur = 8, sure = true, en = "Eureka!" },
    { key = "walkonair_a",   race = "skyborne", faction = "Alliance", ids = { 1259416 }, names = { "Walk on Air" },
      cd = 90, on = true, combat = true, dur = 10, sure = true, en = "Walk on Air" },
    { key = "readleyline",   race = "skyborne", faction = "Alliance", ids = { 1259705 }, names = { "Read Ley Line", "Read Leyline" },
      cd = 120, on = true, combat = false,dur = 15, sure = true, buffIDs = { 1270842 }, buffNames = { "Energized" },  en = "Read Ley Line" },
    -- Horde
    { key = "bloodfury",     race = "orc",      ids = { 20572, 33697, 33702 }, names = { "Blood Fury" }, cd = 120, on = true, combat = true,dur = 15, sure = true,  en = "Blood Fury" },
    { key = "shattercurse",  race = "orc",      ids = {},        names = { "Shatter Curse" },             on = true, combat = true, dur = 8, sure = true, en = "Shatter Curse" },
    { key = "willforsaken",  race = "undead",   ids = { 7744 },  names = { "Will of the Forsaken" }, cd = 120, on = true, combat = true, en = "Will of the Forsaken" },
    { key = "cannibalize",   race = "undead",   ids = { 20577 }, names = { "Cannibalize" },     cd = 120, on = true, combat = false, dur = 10, sure = true,  en = "Cannibalize" },
    { key = "warstomp",      race = "tauren",   ids = { 20549 }, names = { "War Stomp" },       cd = 120, on = true, combat = true,  en = "War Stomp" },
    { key = "cultivation",   race = "tauren",   ids = { 20552 }, names = { "Cultivation" },               on = true, combat = false, en = "Cultivation" },
    { key = "berserking",    race = "troll",    ids = { 20554, 26296, 26297 }, names = { "Berserking" }, cd = 180, on = true, combat = true,dur = 10, sure = true,  en = "Berserking" },
    { key = "rapidregen",    race = "troll",    ids = {},        names = { "Rapid Regeneration" },        on = true, combat = true,  en = "Rapid Regeneration" },
    { key = "walkonair_h",   race = "skyborne", faction = "Horde", ids = { 1259416 }, names = { "Walk on Air" },
      cd = 90, on = true, combat = true, dur = 10, sure = true, en = "Walk on Air" },
    { key = "skysight",      race = "skyborne", faction = "Horde", ids = { 1259686 }, names = { "Skysight" },
      cd = 120, on = true, combat = true,dur = 15, sure = true, buffIDs = { 1259688 }, buffNames = { "Elemental Blessing" },  en = "Skysight" },
}

local RACE_FILES = {
    Human = "human", Dwarf = "dwarf", NightElf = "nightelf", Gnome = "gnome",
    Orc = "orc", Scourge = "undead", Undead = "undead", Tauren = "tauren", Troll = "troll",
}

local M = {
    racials = RACIALS,
    defaults = {
        enabled = true,
        iconSize = 40,
        spacing = 6,
        vertical = false,
        showLabels = false,
        showAlways = false, -- true: in and out of combat, not only where each racial is meant for
        hideInBG = false,   -- true: no icons while you are in a battleground
        individual = false, -- true: every racial has its own place (db.points)
        points = {},        -- racial key -> { x, y } from the screen centre
        point = { "CENTER", "CENTER", 0, 60 },
        show = {},
    },
}
for _, r in ipairs(RACIALS) do M.defaults.show[r.key] = r.on end

local container
local icons = {}
local preview = false
local elapsed = 0

-- The race you play ("human", "orc", ...). Any race the list doesn't know is
-- the Skyborne (the only new race), which is told apart by its faction.
local function PlayerRace()
    local _, file = UnitRace("player")
    file = UC.Clean(file)
    if type(file) ~= "string" then return nil end
    return RACE_FILES[file] or "skyborne"
end

local function PlayerFaction()
    local f = UnitFactionGroup and UC.Clean((UnitFactionGroup("player")))
    return f
end

-- Does this racial belong to the race you are playing?
local function IsMine(r)
    if r.race ~= PlayerRace() then return false end
    if r.faction and r.faction ~= PlayerFaction() then return false end
    return true
end

-- Looks the racial up in the spellbook; fills r.known, r.name, r.spellID, r.icon, r.allIDs.
local function Resolve(r)
    local names = {}
    for _, id in ipairs(r.ids) do
        local n = UC.GetSpellName(id)
        if n then names[#names + 1] = n end
    end
    for _, n in ipairs(r.names) do names[#names + 1] = n end
    local id, name, icon, all = UC.FindInSpellbook(names)
    local known = id ~= nil or name ~= nil
    if not known then
        for _, sid in ipairs(r.ids) do
            if (IsPlayerSpell and UC.Clean(IsPlayerSpell(sid))) or (IsSpellKnown and UC.Clean(IsSpellKnown(sid))) then
                known = true
                id = id or sid
                break
            end
        end
    end
    r.known = known and true or false
    r.spellID = id or r.ids[1]
    r.name = name or (r.spellID and UC.GetSpellName(r.spellID)) or r.en
    r.icon = icon or UC.GetSpellIcon(r.name) or (r.spellID and UC.GetSpellIcon(r.spellID)) or 134400
    r.allIDs = {}
    for _, x in ipairs(r.ids) do r.allIDs[#r.allIDs + 1] = x end
    for _, x in ipairs(all or {}) do r.allIDs[#r.allIDs + 1] = x end
    r.buffAll = {}
    for _, x in ipairs(r.allIDs) do r.buffAll[#r.buffAll + 1] = x end
    for _, x in ipairs(r.buffIDs or {}) do r.buffAll[#r.buffAll + 1] = x end
end

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------

local function CreateIcon(parent, r)
    local f = CreateFrame("Frame", nil, parent)
    f.art = CreateFrame("Frame", nil, f)
    f.art:SetAllPoints()
    f.border = f.art:CreateTexture(nil, "BACKGROUND")
    f.border:SetPoint("TOPLEFT", -2, 2)
    f.border:SetPoint("BOTTOMRIGHT", 2, -2)
    local c = UC.rgb or { 0.9, 0.8, 0.5 }
    f.border:SetColorTexture(c[1], c[2], c[3], 1)
    f.tex = f.art:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.cd = f.art:CreateFontString(nil, "OVERLAY")
    f.cd:SetFont(STANDARD_TEXT_FONT, 16, "OUTLINE")
    f.cd:SetPoint("CENTER")
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)
    -- single icons can be dragged while "move each racial separately" is on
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
        local sc = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if cx and ux then
            M.db.points[self.racial.key] = { (cx * sc - ux) / sc, (cy * sc - uy) / sc }
        end
        M:ApplySettings()
    end)
    f.racial = r
    f:Hide()
    return f
end

local LABEL_SPACE = 18

-- Where a racial sits when it has no place of its own yet: in a row (or column)
-- around the group's position, so switching modes looks the same.
local function DefaultPoint(index, count)
    local db = M.db
    local p = db.point or { "CENTER", "CENTER", 0, 60 }
    local step = db.iconSize + db.spacing
    local off = (index - (count + 1) / 2) * step
    if db.vertical then return { p[3] or 0, (p[4] or 0) - off } end
    return { (p[3] or 0) + off, p[4] or 0 }
end

-- the icons of your race's racials, in order
local function MineIcons()
    local list = {}
    for _, f in ipairs(icons) do
        if f.racial.mine then list[#list + 1] = f end
    end
    return list
end

local function Layout()
    local db = M.db
    if db.individual then
        -- every icon at its own spot (also while hidden, so it is ready)
        container:SetSize(1, 1)
        local mine = MineIcons()
        for i, f in ipairs(mine) do
            local pt = db.points[f.racial.key] or DefaultPoint(i, #mine)
            f:ClearAllPoints()
            f:SetPoint("CENTER", UIParent, "CENTER", pt[1], pt[2])
            f.label:SetShown(db.showLabels)
            f.label:ClearAllPoints()
            if db.vertical then f.label:SetPoint("LEFT", f, "RIGHT", 8, 0)
            else f.label:SetPoint("TOP", f, "BOTTOM", 0, -3) end
        end
        return
    end
    local shown = {}
    for _, f in ipairs(icons) do
        if f:IsShown() then shown[#shown + 1] = f end
    end
    local size, gap = db.iconSize, db.spacing
    local total = #shown * size + math.max(0, #shown - 1) * gap
    local labelSpace = db.showLabels and LABEL_SPACE or 0
    for _, f in ipairs(icons) do f.label:SetShown(db.showLabels) end
    if db.vertical then
        container:SetSize(size, math.max(total, size))
        local y = 0
        for _, f in ipairs(shown) do
            f:ClearAllPoints()
            f:SetPoint("TOP", container, "TOP", 0, -y)
            f.label:ClearAllPoints()
            f.label:SetPoint("LEFT", f, "RIGHT", 8, 0)
            y = y + size + gap
        end
    else
        container:SetSize(math.max(total, size), size + labelSpace)
        local x = -total / 2
        for _, f in ipairs(shown) do
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", container, "TOP", x, 0)
            f.label:ClearAllPoints()
            f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)
            x = x + size + gap
        end
    end
end

-- Is the racial's buff on you? Read from your buffs when the game lets us;
-- in combat (buffs hidden) the time counted from your cast is used.
local function BuffOn(r, now)
    local state, aura = "absent", nil
    local names = { r.name }
    for _, n in ipairs(r.buffNames or {}) do names[#names + 1] = n end
    local hidden = false
    for _, n in ipairs(names) do
        if n then
            local st, a = UC.FindPlayerAura(n, r.buffAll)
            if st == "found" then state, aura = "found", a; break end
            if st == "hidden" then hidden = true end
        end
    end
    -- "not on you" can't be believed right after a loading screen (the buff list is
    -- empty or half there for a moment), nor in a battleground or arena while the list
    -- reads empty although we know the buff is on (the game hides it there)
    if state ~= "found" and not hidden and r.buffUntil and now < r.buffUntil then
        if (M.zonedAt and now - M.zonedAt < 10) or (M.InPvP() and M.BuffListEmpty()) then hidden = true end
    end
    if state == "found" then
        local ok, raw = pcall(function() return aura and aura.expirationTime end)
        local expires = ok and UC.Clean(raw) or nil
        if type(expires) ~= "number" then expires = nil end
        if expires and expires > 0 then
            r.buffUntil = expires
        elseif r.dur and (UC.IsSecret(raw) or not r.sure) then
            -- on you, but the end time is hidden (battlegrounds): count from your cast
            if not r.buffUntil or r.buffUntil < now or r.buffUntil == math.huge then
                local fromCast = r.castAt and r.castAt + r.dur
                r.buffUntil = (fromCast and fromCast > now) and fromCast or now + r.dur
            end
        elseif r.sure or r.perm then
            r.buffUntil = math.huge -- no end time (Shadowmeld, a tracking)
        elseif not r.buffUntil or r.buffUntil < now then
            r.buffUntil = now + (r.dur or 10)
        end
    elseif hidden then
        -- the game hides your buffs (battlegrounds, combat): keep what we know from your
        -- cast, or work it out from the cooldown having just started
        if r.buffUntil == math.huge and not r.perm then r.buffUntil = nil end
        if r.dur and r.cd and not (r.buffUntil and now < r.buffUntil) then
            local start = M.CooldownStart(r.name or r.spellID)
            if start and now - start < r.dur then r.buffUntil = start + r.dur end
        end
    elseif r.sure and not (r.castAt and now - r.castAt < 0.6) then
        r.buffUntil = nil -- readable, and not there (the buff needs a moment after your cast)
    end
    return r.buffUntil ~= nil and now < r.buffUntil
end

-- In a battleground or arena?
function M.InPvP()
    if not IsInInstance then return false end
    local _, kind = IsInInstance()
    kind = UC.Clean(kind)
    return kind == "pvp" or kind == "arena"
end

-- In a battleground (not an arena)?
function M.InBattleground()
    if not IsInInstance then return false end
    local _, kind = IsInInstance()
    return UC.Clean(kind) == "pvp"
end

-- Does the game show no buff at all on you (or hide the first one)?
function M.BuffListEmpty()
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", 1, "HELPFUL")
        return not ok or aura == nil or UC.IsSecret(aura)
    end
    if UnitBuff then
        local ok, n = pcall(UnitBuff, "player", 1)
        return not ok or n == nil or UC.IsSecret(n)
    end
    return true
end

-- The buffs we know are on you are kept for this character, so a /reload (or a
-- loading screen) inside a battleground, where buffs can't be read, doesn't lose them.
-- GetTime() keeps running across a reload; the clock check drops entries from an
-- earlier session.
local function SavedBuffs()
    local root, key = UC.root, UC.charKey
    if type(root) ~= "table" or type(key) ~= "string" then return nil end
    root.racialBuffs = type(root.racialBuffs) == "table" and root.racialBuffs or {}
    root.racialBuffs[key] = type(root.racialBuffs[key]) == "table" and root.racialBuffs[key] or {}
    return root.racialBuffs[key]
end

function M.SaveBuffs()
    local saved = SavedBuffs()
    if not saved then return end
    local now, wall = GetTime(), time()
    for _, r in ipairs(RACIALS) do
        if r.mine and r.buffUntil and now < r.buffUntil then
            saved[r.key] = { u = (r.buffUntil == math.huge) and -1 or r.buffUntil, at = now, wall = wall }
        else
            saved[r.key] = nil
        end
    end
end

function M.LoadBuffs()
    local saved = SavedBuffs()
    if not saved then return end
    local now, wall = GetTime(), time()
    for _, r in ipairs(RACIALS) do
        local e = saved[r.key]
        if r.mine and type(e) == "table" and type(e.u) == "number" and type(e.at) == "number" and type(e.wall) == "number"
            and math.abs((now - e.at) - (wall - e.wall)) < 10 and not (r.buffUntil and now < r.buffUntil) then
            if e.u == -1 then r.buffUntil = math.huge elseif e.u > now then r.buffUntil = e.u end
        end
    end
end

-- When the racial's cooldown started (nil if ready, hidden or only the global cooldown).
function M.CooldownStart(spell)
    if not (spell and C_Spell and C_Spell.GetSpellCooldown) then return nil end
    local ok, info = pcall(C_Spell.GetSpellCooldown, spell)
    if not ok or not info or UC.IsSecret(info) then return nil end
    local start, duration = UC.Clean(info.startTime), UC.Clean(info.duration)
    if type(start) ~= "number" or type(duration) ~= "number" then return nil end
    if start <= 0 or duration <= 1.5 then return nil end
    return start
end

-- 90 -> "90", 125 -> "2:05"
local function TimeText(left)
    left = math.ceil(left)
    if left >= 60 then return string.format("%d:%02d", math.floor(left / 60), left % 60) end
    return tostring(left)
end

local function Refresh()
    local db = M.db
    local now = GetTime()
    local inCombat = UC.Clean(UnitAffectingCombat("player")) and true or false
    local hideHere = db.hideInBG and M.InBattleground()
    local changed = false
    for _, f in ipairs(icons) do
        local r = f.racial
        local show = false
        if r.mine and db.show[r.key] then
            if preview then show = true
            elseif r.known and not hideHere and (db.showAlways or r.combat == inCombat) then show = true end
        end
        -- the buff is on you: the icon stays, with the buff's time left in yellow
        -- (read for every racial you know, also while its icon is hidden, so a buff cast
        -- out of combat or before a loading screen is still known later)
        local buffOn = false
        if r.mine and r.known and not preview then buffOn = BuffOn(r, now) end
        buffOn = show and buffOn
        -- a permanent buff (Find Treasure, until you die): once it is on you there is nothing to
        -- show - the icon only appears while it is missing
        if buffOn and r.perm then show, buffOn = false, false end
        local text, onCd, buffText = "", false, false
        if show and buffOn then
            local left = r.buffUntil and (r.buffUntil - now)
            if left and left > 0 and left < 100000 then text, buffText = TimeText(left), true end
        elseif show and not preview and r.known then
            local left = UC.GetCooldownLeft(r.name or r.spellID)
            if left == nil then
                -- the game hides the cooldown: our own timer from your cast
                left = (r.cdUntil and now < r.cdUntil) and (r.cdUntil - now) or 0
            end
            if left > 0 then text, onCd = TimeText(left), true end
        end
        if show then
            if f.shownIcon ~= r.icon then f.tex:SetTexture(r.icon); f.shownIcon = r.icon end
            f.label:SetText(r.name or r.en)
            f.cd:SetText(text)
            if buffText then f.cd:SetTextColor(1, 0.82, 0) else f.cd:SetTextColor(1, 1, 1) end
            f.tex:SetDesaturated(onCd)
            f.tex:SetVertexColor(onCd and 0.65 or 1, onCd and 0.65 or 1, onCd and 0.65 or 1)
        end
        if show ~= f:IsShown() then f:SetShown(show); changed = true end
    end
    if changed then Layout() end
end

local function OnUpdate(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.1 then return end
    elapsed = 0
    Refresh()
end

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------

function M:ResolveAll()
    for _, r in ipairs(RACIALS) do
        r.mine = IsMine(r)
        if r.mine then Resolve(r) else r.known = false end
    end
    if container then Layout(); Refresh() end
end

function M:OnSpellCast(spellID)
    spellID = UC.Clean(spellID)
    if not spellID then return end
    for _, r in ipairs(RACIALS) do
        if r.mine and r.allIDs then
            for _, id in ipairs(r.allIDs) do
                if id == spellID then
                    r.castAt = GetTime()
                    if r.cd then r.cdUntil = GetTime() + r.cd end
                    if r.dur then r.buffUntil = GetTime() + r.dur
                    elseif r.perm then r.buffUntil = math.huge end
                end
            end
        end
    end
end

-- Only your race's racials (the ones the settings page offers).
function M:MyRacials()
    local list = {}
    for _, r in ipairs(RACIALS) do
        if r.mine == nil then r.mine = IsMine(r) end
        if r.mine and not r.name then Resolve(r) end
        if r.mine then list[#list + 1] = r end
    end
    return list
end

function M:Enable()
    if not container then
        container = CreateFrame("Frame", "UltimateCombatRacials", UIParent)
        for _, r in ipairs(RACIALS) do icons[#icons + 1] = CreateIcon(container, r) end
        UC:MakeMovable(container, self.db, function() return M.moving end)
    end
    -- (once) everything on: combat racials show in combat, utility ones out of combat
    if not self.db.splitShown then
        for _, r in ipairs(RACIALS) do self.db.show[r.key] = true end
        self.db.combatOnly = nil
        self.db.splitShown = true
    end
    M.zonedAt = GetTime()
    for _, r in ipairs(RACIALS) do r.mine = IsMine(r) end
    M.LoadBuffs()
    self:ResolveAll()
    self:ApplySettings()
    if not self.watcher then
        self.watcher = CreateFrame("Frame")
        self.watcher:SetScript("OnEvent", function(_, event, unit, _, spellID)
            if event == "UNIT_SPELLCAST_SUCCEEDED" then
                if unit == "player" then M:OnSpellCast(spellID) end
            elseif event == "PLAYER_DEAD" then
                -- buffs are gone when you die (Find Treasure too)
                for _, r in ipairs(RACIALS) do r.buffUntil = nil end
                M.SaveBuffs()
            elseif event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
                -- a last look at your buffs while they can still be read
                Refresh()
                M.SaveBuffs()
            else
                if event == "PLAYER_ENTERING_WORLD" then M.zonedAt = GetTime() end
                -- (your spells often change several times in a row: look once, a moment later)
                if not M.resolveLater then
                    M.resolveLater = true
                    C_Timer.After(0.2, function()
                        M.resolveLater = nil
                        if M.enabled then M:ResolveAll() end
                    end)
                end
            end
        end)
    end
    self.watcher:RegisterEvent("SPELLS_CHANGED")
    self.watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
    self.watcher:RegisterEvent("PLAYER_DEAD")
    self.watcher:RegisterEvent("PLAYER_LEAVING_WORLD")
    self.watcher:RegisterEvent("PLAYER_LOGOUT")
    self.watcher:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    container:Show()
    container:SetScript("OnUpdate", OnUpdate)
    UC.perfFrames["racials"], UC.perfFrames["racials: events"] = container, self.watcher
end

function M:Disable()
    if self.watcher then self.watcher:UnregisterAllEvents() end
    if container then
        container:SetScript("OnUpdate", nil)
        container:Hide()
    end
end

-- Re-apply size / layout settings (called by the settings window).
function M:ApplySettings()
    if not container then return end
    local size = self.db.iconSize
    for _, f in ipairs(icons) do
        f:SetSize(size, size)
        f.cd:SetFont(STANDARD_TEXT_FONT, math.max(10, math.floor(size * 0.38)), "OUTLINE")
    end
    Layout()
    Refresh()
end

-- "Move it": shows the icons of your racials so they can be dragged.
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
        container:EnableMouse(false)
        for _, f in ipairs(icons) do f:EnableMouse(not locked) end
    else
        container:EnableMouse(not locked)
        for _, f in ipairs(icons) do f:EnableMouse(false) end
    end
    Refresh()
end

-- "Move each racial separately": switches the mode and starts moving.
function M:SetIndividual(on)
    self.db.individual = on and true or false
    if self.db.individual then
        -- start where the icons are now: remember a spot for every racial without one
        local mine = MineIcons()
        for i, f in ipairs(mine) do
            if not self.db.points[f.racial.key] then
                self.db.points[f.racial.key] = DefaultPoint(i, #mine)
            end
        end
    end
    if container then
        Layout()
        for _, f in ipairs(icons) do f:EnableMouse(false) end
    end
    if not self.enabled then return end
    if self.db.individual then
        self:SetMoving(true)
    else
        self:SetLocked(UC.db.locked)
    end
end

-- /uc racials: what was found for your race (to fix a racial that isn't found).
function M:Report()
    UC:Print(string.format("race: %s, faction: %s, in combat: %s, show always: %s, hide in battlegrounds: %s (in one: %s)", tostring(PlayerRace()), tostring(PlayerFaction()),
        UC.Clean(UnitAffectingCombat("player")) and "yes" or "no", self.db.showAlways and "yes" or "no",
        self.db.hideInBG and "yes" or "no", M.InBattleground() and "yes" or "no"))
    local any = false
    local now = GetTime()
    for _, f in ipairs(icons) do
        local r = f.racial
        if r.mine then
            any = true
            local left = UC.GetCooldownLeft(r.name or r.spellID)
            -- what the buff reading says right now
            local reads = {}
            local names = { r.name }
            for _, n in ipairs(r.buffNames or {}) do names[#names + 1] = n end
            for _, n in ipairs(names) do
                if n then
                    local st, a = UC.FindPlayerAura(n, r.buffAll)
                    reads[#reads + 1] = string.format("%s=%s%s", n, st, (st == "found" and a) and (" (id " .. tostring(UC.Clean(a.spellId)) .. ")") or "")
                end
            end
            local buff = (r.buffUntil and now < r.buffUntil) and (r.buffUntil == math.huge and "on, no end" or string.format("on, %.0fs", r.buffUntil - now)) or "not on you"
            UC:Print(string.format("  %s: %s, spell ID %s, cooldown %s, setting %s, %s, buff: %s [%s], icon %s", tostring(r.name),
                r.known and "|cff40ff40found|r" or "|cffff4040not in the spellbook|r", tostring(r.spellID),
                left == nil and "hidden" or string.format("%.0fs", left), self.db.show[r.key] and "on" or "off",
                r.combat and "combat racial" or "utility racial", buff, table.concat(reads, ", "),
                f:IsShown() and "shown" or "hidden"))
        end
    end
    if not any then UC:Print("  no racial of this race in the list") end
end

UC:RegisterModule("Racials", M)
