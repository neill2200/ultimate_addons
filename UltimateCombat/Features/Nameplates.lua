-- Ultimate Combat - Enemy nameplates (shared by all class modules)
-- Replaces the health bar and name of ENEMY nameplates with one of three
-- styles, in Horde (red) or Alliance (blue) colours:
--   berserk  the flames of the Ultimate Warrior momentum meter around the bar;
--            your target burns bright and pulses, other enemies burn low
--   plate    gold plate like the settings window; your target is brighter
--   minimal  a slim bar with a thin outline; your target gets a gold outline
-- Every style shows the enemy's level (coloured by difficulty), its name,
-- the health on the right of the bar and the percentage on the left.
-- Friendly nameplates and the game's cast bars, auras and raid markers are
-- left alone.

local _, UC = ...

local MEDIA = UC.MEDIA
local FONT = STANDARD_TEXT_FONT

-- The game's normal font has no Cyrillic or Asian letters (they show as boxes).
-- A text in such a script gets a font that has them (the client's own font files).
local function FontForText(text)
    if type(text) ~= "string" or UC.IsSecret(text) then return FONT end
    if text:find("[\208-\211]") then return "Fonts\\ARIALN.TTF" end                 -- Cyrillic
    if text:find("[\234-\237]") or text:find("\225[\132-\135]") then return "Fonts\\2002.TTF" end -- Korean
    if text:find("[\227-\233]") then                                                 -- Chinese / Japanese
        return GetLocale() == "zhTW" and "Fonts\\bLEI00D.ttf" or "Fonts\\ARKai_T.ttf"
    end
    return FONT
end
local function UseFont(fs, text, size)
    local path = FontForText(text)
    if fs.ucFont == path then return end
    if not fs:SetFont(path, size, "OUTLINE") then
        path = FONT
        fs:SetFont(path, size, "OUTLINE")
    end
    fs.ucFont = path
end

local M = {
    defaults = {
        enabled = false,
        style = "berserk",   -- "berserk", "plate", "minimal"
        faction = nil,       -- "Horde" / "Alliance"; nil: your own faction
        width = 120,         -- length of the bar
        showLevel = true,
        showHealth = true,   -- health number, right side of the bar
        showPercent = true,  -- percentage, left side of the bar
        highlight = true,    -- make your target stand out
        targetBigger = 25,   -- your target's plate is this many percent bigger than the others (0 to 100; with highlight, or on the minimalist plate)
        classIcon = true,    -- class icon on enemy players (not on NPCs)
        classPos = "right",  -- where the class icon sits (see POSITIONS)
        -- where the extras sit around the bar (see POSITIONS)
        debuffs = "above-left", -- the game's buff / debuff icons (the stun of Charge is one of them)
        marker = "above-right", -- raid marker (skull, X, ...)
        cc = "right",        -- crowd control icon (stun, ...), if the game draws it as its own frame
        elite = "left",      -- elite / rare dragon
        namePos = "top",     -- "top" / "bottom"
        levelPos = "top",    -- "top" / "bottom" / "left" / "right" (left / right: first in the row of icons)
        mini = false,        -- minimalist plate: slim lines, fixed layout (all the settings above are ignored)
    },
}

-- Minimalist plate: a fixed look (a very thin health bar and cast bar without
-- any text in them, level and name above, the extras at fixed places). While
-- it is on, every other layout setting is ignored (except the class icon and the
-- target's extra size): they are read through O().
local FORCED = {
    style = "minimal", width = 110, showLevel = true, showHealth = false, showPercent = true,
    highlight = false, elite = "hidden", namePos = "top", levelPos = "top",
    debuffs = "above-left", cc = "right", marker = "right", classPos = "right",
}
-- The centred places and "game's place" were taken out of the settings:
-- whoever had a centred one chosen gets "right", "game's place" becomes the
-- place the game itself uses.
local CENTRE_KEYS = { "debuffs", "marker", "cc", "classPos" }
local GAME_PLACE = { debuffs = "above-left", marker = "above-right", cc = "right", classPos = "right" }
local function FixCentred(db)
    if type(db) ~= "table" then return end
    for _, k in ipairs(CENTRE_KEYS) do
        if db[k] == "above-center" or db[k] == "below-center" then db[k] = "right"
        elseif db[k] == "default" or db[k] == nil then db[k] = GAME_PLACE[k] end
    end
end
M.FixCentred = FixCentred
local function O(key)
    if M.db.mini then
        local v = FORCED[key]
        if v ~= nil then return v end
    end
    local v = M.db[key]
    if v == "above-center" or v == "below-center" or v == "default" then
        FixCentred(M.db)
        v = M.db[key]
    end
    return v
end
local MINI_BAR, MINI_CAST = 4, 3 -- thickness of the health bar / cast bar of the minimalist plate

-- bar thickness per style
local THICK = { berserk = 11, plate = 15, minimal = 10 }
-- the flame textures (512 x 64: short flames, the bar track at 24,24, 464 x 16)
local TEX_W, TEX_H = 512, 64
local TRACK_X, TRACK_Y, TRACK_W, TRACK_H = 24, 24, 464, 16
local PLATE_PAD = 2.5         -- plate rim around the bar (the bar reaches under the rim: no gap)

local FILL = {
    Horde = { 1.00, 0.28, 0.16 },
    Alliance = { 0.30, 0.55, 1.00 },
    Neutral = { 1.00, 0.85, 0.10 },   -- yellow health bar: does not attack until you do
}

local events = CreateFrame("Frame")
local active = {}   -- plate frame -> our widgets
local RefreshPreview -- (layout preview, defined further down)
local PlaceCastBar    -- (the game's cast bar, defined further down)
-- Work that follows a show / hide of one of the game's frames runs a moment
-- later, never inside the game's own frame update (nameplates coming and
-- going are full of those; nesting our work in them risks endless chains).
-- (only plain Lua here: the hooks that call this can be nested deep inside the
-- game's own Show / Hide chains, where any call into the game's functions - even
-- C_Timer.After - can run out of C stack. A frame update picks the work up.)
--
-- Lining up the icons of a plate ("laterStack") is the expensive job. In a big
-- pull every plate asks for it at once, so only a few run per frame (at least
-- one, at most STACKS_PER_FRAME, and no new one after STACK_BUDGET ms); the
-- others keep their place in the queue for the next frames.
local STACKS_PER_FRAME, STACK_BUDGET = 4, 1.5
local laterQueue = {}
local laterFrame = CreateFrame("Frame")
local AddWaiting, ScanMixins  -- (more work for the frame update, defined further down)
laterFrame:SetScript("OnUpdate", function()
    if ScanMixins then ScanMixins() end
    local started = debugprofilestop and debugprofilestop()
    AddWaiting(started)
    if #laterQueue == 0 then return end
    local list = laterQueue
    laterQueue = {}
    local stacks = 0
    for i = 1, #list do
        local job = list[i]
        local np = job.np
        local heavy = job.key == "laterStack" and np.unit
        if heavy and stacks > 0 and (stacks >= STACKS_PER_FRAME
           or (started and debugprofilestop() - started >= STACK_BUDGET)) then
            laterQueue[#laterQueue + 1] = job -- (np[job.key] stays set: it is still queued)
        else
            if heavy then stacks = stacks + 1 end
            np[job.key] = nil
            if np.unit and np.root then pcall(job.fn, np) end
        end
    end
end)
local function Later(np, key, fn)
    if np[key] then return end
    np[key] = true
    laterQueue[#laterQueue + 1] = { np = np, key = key, fn = fn }
end
local Restack        -- (lines the elite icon, raid marker and crowd control up, defined further down)
local hooked = {}
local ELITE_SIZE = 20 -- the elite dragon next to the bar
local PREVIEW_FALLBACK = { debuffs = "above-left", marker = "above-center", cc = "right", elite = "left" }

local function Faction()
    if M.db.mini then return "Horde" end -- red, as in the mockup
    local f = M.db.faction
    if f == "Horde" or f == "Alliance" then return f end
    return UnitFactionGroup("player") == "Alliance" and "Alliance" or "Horde"
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

-- "62 400" -> "62.4k", "1 250 000" -> "1.25m"
local function Short(n)
    if n >= 1000000 then
        return string.format("%.2fm", n / 1000000)
    elseif n >= 10000 then
        return string.format("%.1fk", n / 1000)
    end
    return tostring(math.floor(n + 0.5))
end

-- Writes a number that might be a hidden (secret) value into a text.
local function SetNumber(fs, v, fmt)
    if v == nil then fs:SetText(""); return end
    if not UC.IsSecret(v) then
        fs:SetText(fmt and string.format(fmt, v) or Short(v))
        return
    end
    -- hidden: only the game's own formatting may touch it
    local ok
    if not fmt and AbbreviateLargeNumbers then
        ok = pcall(function() fs:SetText(AbbreviateLargeNumbers(v)) end)
        if ok then return end
    end
    ok = pcall(function() fs:SetFormattedText(fmt or "%d", v) end)
    if not ok then fs:SetText("") end
end

-- The colour of a level against yours, like the game's own target frame.
-- (The game's helper functions disagree with its target frame in this
-- client, so the classic rule is used: red / orange / yellow by difference,
-- green until the "grey level", then grey.)
local function GrayLevel(mine)
    if mine <= 5 then return -1 end
    if mine <= 39 then return mine - math.floor(mine / 10) - 5 end
    return mine - 1 - math.floor(mine / 5)
end

local function LevelColor(level)
    if not level or level < 1 then return 1, 0.1, 0.1 end -- skull
    local mine = UC.Clean(UnitLevel("player")) or level
    local diff = level - mine
    if diff >= 5 then return 1, 0.1, 0.1 end
    if diff >= 3 then return 1, 0.5, 0.25 end
    if diff >= -2 then return 1, 1, 0 end
    if level > GrayLevel(mine) then return 0.25, 0.75, 0.25 end
    return 0.5, 0.5, 0.5
end

-- The colour the game itself gave the level text of this plate (we hide that
-- text but can still read its colour): exactly what the game shows.
local function GameLevelColor(np)
    local plate = np and np.plate
    local uf = plate and plate.UnitFrame
    if not uf then return end
    local found
    local function FromText(fs)
        if found or type(fs) ~= "table" or not fs.GetTextColor then return end
        local ok, r, g, b = pcall(fs.GetTextColor, fs)
        if ok and type(r) == "number" and not UC.IsSecret(r) and type(g) == "number" and type(b) == "number" then
            found = { r, g, b }
        end
    end
    local function Scan(owner)
        if found or type(owner) ~= "table" then return end
        pcall(function()
            for k, v in pairs(owner) do
                if not found and type(k) == "string" and type(v) == "table" and k:lower():find("level") then
                    FromText(v)
                    if not found and v.GetRegions then
                        for _, r in ipairs({ v:GetRegions() }) do FromText(r) end
                    end
                    if not found and v.GetChildren then
                        for _, c in ipairs({ v:GetChildren() }) do
                            FromText(c)
                            if not found and c.GetRegions then
                                for _, r in ipairs({ c:GetRegions() }) do FromText(r) end
                            end
                        end
                    end
                end
            end
        end)
    end
    Scan(uf); Scan(plate)
    if found then return found[1], found[2], found[3] end
end

local function IsEnemy(unit)
    if not unit then return false end
    return UC.Clean(UnitCanAttack("player", unit)) and true or false
end

---------------------------------------------------------------------------
-- The game's own health bar and name
---------------------------------------------------------------------------

-- What was found on the game's unit frames. A plate comes and goes all the time
-- (an enemy walks into view, turns away, dies) while its frames stay the same, so
-- they are searched once, not at every appearance.
local knownParts, knownElite, knownFrames, knownCastBar = {}, {}, {}, {} -- unit frame -> what was found
local styled = {} -- unit frame -> true: something of the game on it is hidden or moved by us
local function Forget(uf)
    if uf then knownParts[uf], knownElite[uf], knownFrames[uf], knownCastBar[uf] = nil, nil, nil, nil end
end

local function DefaultParts(plate, uf)
    if not uf then return {} end
    if knownParts[uf] then return knownParts[uf] end
    local parts, seen = {}, {}
    local function Add(v)
        if type(v) == "table" and v.SetAlpha and not seen[v] then
            seen[v] = true
            parts[#parts + 1] = v
        end
    end
    -- Only the pictures of the game's health bar are hidden, never the bar's
    -- or its container's frame: buffs, debuffs, the cast bar and its icon may
    -- be children of those frames, and hiding a frame hides its children.
    local function Pictures(bar)
        if type(bar) ~= "table" then return end
        pcall(function()
            if bar.GetStatusBarTexture then Add(bar:GetStatusBarTexture()) end
            if bar.GetRegions then
                for _, region in ipairs({ bar:GetRegions() }) do Add(region) end
            end
        end)
    end
    local container = uf.HealthBarsContainer
    if container then
        Pictures(container)
        Pictures(container.healthBar)
        Add(container.border)
    end
    Pictures(uf.healthBar)
    Add(uf.name)
    -- the game's own level badge (we show the level ourselves): whatever on
    -- the plate is called "...level..."
    local function Scan(owner)
        if type(owner) ~= "table" then return end
        pcall(function()
            for k, v in pairs(owner) do
                if type(k) == "string" and type(v) == "table" and v.SetAlpha and not seen[v]
                   and k:lower():find("level") then
                    seen[v] = true
                    parts[#parts + 1] = v
                end
            end
            if owner.GetChildren then
                for _, child in ipairs({ owner:GetChildren() }) do
                    local n = child.GetName and child:GetName()
                    if n and n:lower():find("level") and not seen[child] then
                        seen[child] = true
                        parts[#parts + 1] = child
                    end
                end
            end
        end)
    end
    Scan(plate); Scan(uf); Scan(container); Scan(uf.healthBar)
    if #parts > 0 then knownParts[uf] = parts end
    return parts
end

local function HideDefaults(plate, uf, hide)
    for _, part in ipairs(DefaultParts(plate, uf)) do
        part.ucHidden = hide
        if hide then
            if not hooked[part] and part.SetAlpha then
                hooked[part] = true
                hooksecurefunc(part, "SetAlpha", function(self, a)
                    if self.ucHidden and not self.ucBusy and a ~= 0 then
                        self.ucBusy = true
                        self:SetAlpha(0)
                        self.ucBusy = false
                    end
                end)
            end
            part.ucBusy = true
            part:SetAlpha(0)
            part.ucBusy = false
        else
            part:SetAlpha(1)
        end
    end
end

---------------------------------------------------------------------------
-- Widgets of one nameplate
---------------------------------------------------------------------------

local function Texture(parent, layer, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub or 0)
    t:Hide()
    return t
end

local function CreateWidgets(plate)
    local np = {}
    local root = CreateFrame("Frame", nil, plate)
    root:SetFrameLevel(plate:GetFrameLevel()) -- under the game's cast bar and auras
    np.root = root

    -- dark back of the bar
    np.back = root:CreateTexture(nil, "BACKGROUND", nil, -3)
    np.back:SetAllPoints()
    np.back:SetColorTexture(0.04, 0.03, 0.03, 0.9)

    -- berserk: flames (low = other enemies, high = your target) + pulsing glow
    np.flameLow = Texture(root, "BACKGROUND", -2)
    np.flameHigh = Texture(root, "BACKGROUND", -1)
    np.flameGlow = Texture(root, "BACKGROUND", 0)
    np.flameGlow:SetBlendMode("ADD")

    -- minimal: outline
    np.edge = {}
    for i = 1, 4 do np.edge[i] = Texture(root, "BACKGROUND", -4) end

    np.bar = CreateFrame("StatusBar", nil, root)
    np.bar:SetAllPoints()
    np.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    np.bar:SetMinMaxValues(0, 1)
    np.bar:SetValue(1)

    -- plate: rim over the bar, three pieces (left end, middle, right end)
    np.top = CreateFrame("Frame", nil, root)
    np.top:SetAllPoints()
    np.top:SetFrameLevel(np.bar:GetFrameLevel() + 3)
    np.plateL = Texture(np.top, "ARTWORK", 1)
    np.plateM = Texture(np.top, "ARTWORK", 1)
    np.plateR = Texture(np.top, "ARTWORK", 1)
    for _, t in ipairs({ np.plateL, np.plateM, np.plateR }) do t:SetTexture(MEDIA .. "NameplatePlate") end
    np.plateL:SetTexCoord(0, 1 / 16, 0, 1)
    np.plateM:SetTexCoord(1 / 16, 15 / 16, 0, 1)
    np.plateR:SetTexCoord(15 / 16, 1, 0, 1)
    np.pct = np.top:CreateFontString(nil, "OVERLAY")
    np.pct:SetFont(FONT, 8, "OUTLINE")
    np.pct:SetPoint("LEFT", root, "LEFT", 4, 0)
    np.hp = np.top:CreateFontString(nil, "OVERLAY")
    np.hp:SetFont(FONT, 8, "OUTLINE")
    np.hp:SetPoint("RIGHT", root, "RIGHT", -4, 0)

    np.level = np.top:CreateFontString(nil, "OVERLAY")
    np.level:SetFont(FONT, 10, "OUTLINE")
    np.level:SetPoint("BOTTOMLEFT", root, "TOPLEFT", 1, 2)
    -- elite dragon (gold) / rare elite (silver) at the left end of the bar
    np.elite = np.top:CreateTexture(nil, "OVERLAY")
    np.elite:SetPoint("RIGHT", root, "LEFT", 6, 2)
    np.elite:Hide()
    -- class icon of an enemy player (never on NPCs); its place is the classPos setting
    -- (in a frame of its own, above the crowd control / debuff icons, so nothing covers it)
    np.classHolder = CreateFrame("Frame", nil, np.top)
    np.classHolder:SetFrameLevel(np.top:GetFrameLevel() + 14)
    np.classHolder:SetSize(1, 1)
    np.classIcon = np.classHolder:CreateTexture(nil, "OVERLAY")
    np.classIcon:Hide()
    np.name = np.top:CreateFontString(nil, "OVERLAY")
    np.name:SetFont(FONT, 10, "OUTLINE")
    np.name:SetJustifyH("LEFT")
    np.name:SetWordWrap(false)
    np.name:SetTextColor(1, 1, 1)

    return np
end

-- The game's cast bar normally sits right under the bar. With the name (or the
-- level) below the bar, the cast bar goes below that line instead.
local CASTBAR_POS = { "TOPLEFT", "BOTTOMLEFT", 0, -12 }
-- very minimalistic: the cast bar starts after its icon, so the icon sits under the start of the health bar
local CAST_ICON_SHIFT = 11
local function CastWidth() return O("width") - (M.db.mini and CAST_ICON_SHIFT or 0) end
local function FindCastBar(np)
    if np.castBar == nil then
        local uf = np.plate and np.plate.UnitFrame
        np.castBar = uf and knownCastBar[uf] or false
        if uf and not np.castBar then
            pcall(function()
                for k, v in pairs(uf) do
                    if type(k) == "string" and type(v) == "table" and v.SetPoint and v.GetObjectType
                       and v:GetObjectType() ~= "Texture" and v:GetObjectType() ~= "FontString"
                       and k:lower():find("castbar", 1, true) then np.castBar = v; break end
                end
            end)
            if np.castBar then knownCastBar[uf] = np.castBar end
        end
    end
    return np.castBar
end

local PlaceText
PlaceText = function(np)
    -- name and level: above or below the bar; a level at the left / right is
    -- placed by Restack (first in the row of icons)
    local root, len = np.root, O("width")
    local nameBottom = O("namePos") == "bottom"
    local lp = O("levelPos")
    local lvlSide = O("showLevel") and (lp == "top" or lp == "bottom")
    np.level:ClearAllPoints()
    if M.db.mini then
        -- very minimalistic: the level stands above the health percentage (left of the bar),
        -- the name starts at the bar
        np.level:SetPoint("BOTTOMRIGHT", np.pct, "TOPRIGHT", 0, 1)
        np.name:ClearAllPoints()
        np.name:SetPoint("BOTTOMLEFT", root, "TOPLEFT", 1, 3)
        np.name:SetWidth(math.max(40, len - 2))
        np.ucCastLow = true
        if PlaceCastBar then PlaceCastBar(np) end
        return
    end
    if lvlSide then
        if lp == "bottom" then
            np.level:SetPoint("TOPLEFT", root, "BOTTOMLEFT", 1, -3)
        else
            np.level:SetPoint("BOTTOMLEFT", root, "TOPLEFT", 1, 2)
        end
    end
    np.name:ClearAllPoints()
    local same = lvlSide and ((lp == "bottom") == nameBottom)
    if same then
        if nameBottom then
            np.name:SetPoint("TOPLEFT", np.level, "TOPRIGHT", 4, 0)
        else
            np.name:SetPoint("BOTTOMLEFT", np.level, "BOTTOMRIGHT", 4, 0)
        end
    elseif nameBottom then
        np.name:SetPoint("TOPLEFT", root, "BOTTOMLEFT", 1, -3)
    else
        np.name:SetPoint("BOTTOMLEFT", root, "TOPLEFT", 1, 3)
    end
    np.name:SetWidth(math.max(40, len - (same and 30 or 2)))
    np.ucCastLow = nameBottom or (O("showLevel") and lp == "bottom") or M.db.mini or false
    if PlaceCastBar then PlaceCastBar(np) end
end

local function Layout(np)
    local style = O("style")
    local mini = M.db.mini
    local len, thick = O("width"), mini and MINI_BAR or (THICK[style] or 14)
    local root = np.root
    root:ClearAllPoints()
    -- exactly where the game's own bar is, so its cast bar (just below) stays clear of ours
    root:SetPoint("CENTER", np.plate, "CENTER", 0, 0)
    root:SetSize(len, thick)

    -- hide everything style-specific, then show what the style uses
    for _, t in ipairs({ np.flameLow, np.flameHigh, np.flameGlow, np.plateL, np.plateM, np.plateR,
                         np.edge[1], np.edge[2], np.edge[3], np.edge[4] }) do t:Hide() end

    if style == "berserk" then
        local sx, sy = len / TRACK_W, thick / TRACK_H
        local faction = Faction()
        for _, t in ipairs({ np.flameLow, np.flameHigh, np.flameGlow }) do
            t:ClearAllPoints()
            t:SetSize(TEX_W * sx, TEX_H * sy)
            t:SetPoint("TOPLEFT", root, "TOPLEFT", -TRACK_X * sx, TRACK_Y * sy)
        end
        np.flameLow:SetTexture(MEDIA .. "Nameplate_" .. faction .. "_Low")
        np.flameHigh:SetTexture(MEDIA .. "Nameplate_" .. faction .. "_High")
        np.flameGlow:SetTexture(MEDIA .. "Nameplate_" .. faction .. "_High")
    elseif style == "plate" then
        local h = thick + 2 * PLATE_PAD
        local cap = h / 2
        np.plateL:ClearAllPoints()
        np.plateL:SetSize(cap, h)
        np.plateL:SetPoint("TOPLEFT", root, "TOPLEFT", -PLATE_PAD, PLATE_PAD)
        np.plateR:ClearAllPoints()
        np.plateR:SetSize(cap, h)
        np.plateR:SetPoint("TOPRIGHT", root, "TOPRIGHT", PLATE_PAD, PLATE_PAD)
        np.plateM:ClearAllPoints()
        np.plateM:SetPoint("TOPLEFT", np.plateL, "TOPRIGHT", 0, 0)
        np.plateM:SetPoint("BOTTOMRIGHT", np.plateR, "BOTTOMLEFT", 0, 0)
        for _, t in ipairs({ np.plateL, np.plateM, np.plateR }) do t:Show() end
    end
    if (style == "berserk" or style == "minimal") and not mini then
        -- thin 1 pixel border around the bar
        local e = np.edge
        e[1]:ClearAllPoints(); e[1]:SetPoint("TOPLEFT", root, "TOPLEFT", -1, 1); e[1]:SetPoint("TOPRIGHT", root, "TOPRIGHT", 1, 1); e[1]:SetHeight(1)
        e[2]:ClearAllPoints(); e[2]:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", -1, -1); e[2]:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 1, -1); e[2]:SetHeight(1)
        e[3]:ClearAllPoints(); e[3]:SetPoint("TOPLEFT", root, "TOPLEFT", -1, 1); e[3]:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", -1, -1); e[3]:SetWidth(1)
        e[4]:ClearAllPoints(); e[4]:SetPoint("TOPRIGHT", root, "TOPRIGHT", 1, 1); e[4]:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 1, -1); e[4]:SetWidth(1)
        for _, t in ipairs(e) do t:Show() end
    end

    -- the percentage: inside the bar, or (minimalist) beside it - no text on the thin bars
    np.pct:ClearAllPoints()
    if mini then
        np.pct:SetPoint("RIGHT", root, "LEFT", -3, 0)
    else
        np.pct:SetPoint("LEFT", root, "LEFT", 4, 0)
    end
    PlaceText(np)
    np.level:SetShown(O("showLevel"))
    np.pct:SetShown(O("showPercent"))
    np.hp:SetShown(O("showHealth"))
end

-- Tagged by another player? The game's own health bar (hidden, but still
-- coloured by the game) turns grey then, which also works when the unit
-- is not your target.
local function IsGrey(r, g, b)
    r, g, b = UC.Clean(r), UC.Clean(g), UC.Clean(b)
    return r and g and b and math.abs(r - 0.5) < 0.07 and math.abs(g - 0.5) < 0.07 and math.abs(b - 0.5) < 0.07
end

local function IsTapped(np)
    local unit = np.unit
    if UnitIsTapDenied and UC.Clean(UnitIsTapDenied(unit)) then return true end
    local uf = np.plate and np.plate.UnitFrame
    local hb = uf and (uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar))
    if hb then
        -- the colour the game gave its (hidden) bar: stored on the bar, on its
        -- fill texture, or as the bar's colour
        if IsGrey(hb.r, hb.g, hb.b) then return true end
        if hb.GetStatusBarColor then
            local ok, r, g, b = pcall(hb.GetStatusBarColor, hb)
            if ok and IsGrey(r, g, b) then return true end
        end
        if hb.GetStatusBarTexture then
            local ok, r, g, b = pcall(function()
                local tex = hb:GetStatusBarTexture()
                return tex:GetVertexColor()
            end)
            if ok and IsGrey(r, g, b) then return true end
        end
    end
    return false
end

-- Neutral (yellow in the game) until you attack it. The game's own selection
-- colour says it best: yellow = neutral, red = hostile (also once attacked).
local function IsNeutral(unit)
    if not unit then return false end
    -- a neutral enemy that fights (you, or anybody) is hostile now, whatever colour the game reports
    if UC.Clean(UnitAffectingCombat(unit)) then return false end
    if UC.Clean(UnitIsUnit(unit .. "target", "player")) then return false end
    if UnitThreatSituation then
        local threat = UC.Clean(UnitThreatSituation("player", unit))
        if threat and threat >= 1 then return false end
    end
    if UnitSelectionColor then
        local r, g, b = UnitSelectionColor(unit)
        r, g, b = UC.Clean(r), UC.Clean(g), UC.Clean(b)
        if r and g and b then
            return r > 0.8 and g > 0.7 and b < 0.35
        end
    end
    local reaction = UnitReaction and UC.Clean(UnitReaction("player", unit))
    if reaction ~= 4 then return false end
    if UC.Clean(UnitIsEnemy and UnitIsEnemy("player", unit)) then return false end
    return not UC.Clean(UnitAffectingCombat(unit))
end

-- Your target: bright flames and a pulse (berserk), a brighter rim (plate),
-- a gold outline (minimal), and bigger (a setting). An enemy that is attacking
-- you makes its plate blink. Every other enemy has a dimmer frame, but its
-- health bar stays bright: the health of a whole pack must be easy to compare
-- against the black back of the bars.
local BORDER = {
    Horde = { 1, 0.55, 0.30 },
    Alliance = { 0.55, 0.78, 1 },
}

local function ApplyTarget(np)
    local style = O("style")
    local isTarget = np.unit and UC.Clean(UnitIsUnit(np.unit, "target")) and true or false
    np.isTarget = isTarget
    local show = O("highlight") and isTarget       -- the highlighted one
    local dim = O("highlight") and not isTarget    -- the others
    local big = isTarget and (O("highlight") or M.db.mini) and true or false -- (the minimalist target grows too)
    -- tagged by another player (you get no credit): grey, like the game's own plate
    local tapped = np.unit and IsTapped(np) or false

    -- fill colour: full for your target (or without highlight), only a touch softer for the rest
    -- neutral (yellow in the game) until you attack it; then it is hostile and gets the faction colour
    local neutral = (not tapped) and IsNeutral(np.unit)
    np.neutral = neutral
    local key = Faction()   -- flames and border always keep the faction colour
    local fill = FILL[neutral and "Neutral" or key]
    local r, g, b = fill[1], fill[2], fill[3]
    if dim then
        local grey = (r + g + b) / 3
        r, g, b = (r * 0.9 + grey * 0.1) * 0.9, (g * 0.9 + grey * 0.1) * 0.9, (b * 0.9 + grey * 0.1) * 0.9
    end
    if tapped then r, g, b = 0.5, 0.5, 0.5 end

    -- is this enemy attacking you? Then the plate blinks.
    local attacksMe = false
    if np.unit and O("highlight") then
        attacksMe = UC.Clean(UnitIsUnit(np.unit .. "target", "player")) and true or false
        if not attacksMe and UnitThreatSituation then
            local threat = UC.Clean(UnitThreatSituation("player", np.unit))
            attacksMe = threat == 3
        end
    end
    np.tapped = tapped
    if tapped then attacksMe = false end
    np.attacksMe = attacksMe

    -- Threat and flag events come many times a second in a big fight, mostly
    -- without changing anything here: then the plate already looks right.
    local sig = style .. ":" .. key .. (show and "S" or "") .. (dim and "D" or "") .. (tapped and "T" or "")
        .. (neutral and "N" or "") .. (attacksMe and "A" or "") .. (big and "B" or "")
    if np.targetSig == sig then return end
    np.targetSig = sig

    local scale = big and 1 + (O("targetBigger") or 25) / 100 or 1
    np.root:SetScale(scale)
    if np.rootScale ~= scale then
        np.rootScale = scale
        -- the game's own icons don't grow with our plate: move them to where its icons end now
        for f in pairs(np.placed or {}) do
            if f.ucPos and f.ucNp == np and f.ucPut then f:ucPut() end
        end
    end
    np.bar:SetStatusBarColor(r, g, b)
    np.root:SetScript("OnUpdate", nil)
    local function Beat() return 0.5 + 0.5 * math.sin(GetTime() * 6) end
    if style == "berserk" then
        np.flameLow:SetTexture(MEDIA .. "Nameplate_" .. key .. "_Low")
        np.flameHigh:SetTexture(MEDIA .. "Nameplate_" .. key .. "_High")
        np.flameGlow:SetTexture(MEDIA .. "Nameplate_" .. key .. "_High")
        np.flameLow:SetShown(not show)
        np.flameHigh:SetShown(show)
        np.flameGlow:SetShown(attacksMe)
        local v = tapped and 0.4 or (dim and 0.55 or 1)
        np.flameLow:SetVertexColor(v, v, v)
        np.flameHigh:SetVertexColor(v, v, v)
        local c = BORDER[key]
        local k = show and 1 or (dim and 0.45 or 0.8)
        for _, t in ipairs(np.edge) do
            if tapped then t:SetColorTexture(0.5, 0.5, 0.5, 1)
            else t:SetColorTexture(c[1] * k, c[2] * k, c[3] * k, 1) end
        end
        if attacksMe then
            np.root:SetScript("OnUpdate", function()
                np.flameGlow:SetAlpha(0.15 + 0.6 * Beat())
            end)
        end
    elseif style == "plate" then
        -- the rim blinks between gold and red when the enemy attacks you
        local k = tapped and 0.6 or (dim and 0.7 or 1)
        local function Tint(r, g, b)
            for _, t in ipairs({ np.plateL, np.plateM, np.plateR }) do t:SetVertexColor(r, g, b) end
        end
        if tapped then
            Tint(k, k, k)
        else
            Tint(k, k * 0.95, k * 0.8)
            if attacksMe then
                np.root:SetScript("OnUpdate", function()
                    local x = Beat()   -- 0 = gold, 1 = red
                    Tint(1, 0.95 - 0.8 * x, 0.8 - 0.72 * x)
                end)
            end
        end
    else
        for _, t in ipairs(np.edge) do
            if tapped then t:SetColorTexture(0.45, 0.45, 0.45, 1)
            elseif show then t:SetColorTexture(1, 0.85, 0.4, 1)
            elseif dim then t:SetColorTexture(0.1, 0.1, 0.1, 1)
            else t:SetColorTexture(0, 0, 0, 1) end
        end
        if attacksMe then
            np.root:SetScript("OnUpdate", function()
                local b = Beat()
                for _, t in ipairs(np.edge) do t:SetColorTexture(1, 0.25 + 0.5 * b, 0.1, 1) end
            end)
        end
    end
end

local function UpdateHealth(np)
    local unit = np.unit
    if not unit then return end
    local hp, mx = UnitHealth(unit), UnitHealthMax(unit)
    -- the bar takes hidden values as they are
    pcall(function()
        np.bar:SetMinMaxValues(0, mx)
        np.bar:SetValue(hp)
    end)
    if O("showHealth") then SetNumber(np.hp, hp) end
    if O("showPercent") then
        local done = false
        if UnitHealthPercent then
            done = pcall(function()
                -- "%.0f" rounds; "%d" cut the fraction off, so 99.6% showed as 99%
                np.pct:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, CurveConstants and CurveConstants.ScaleTo100))
            end)
        end
        if not done then
            if not UC.IsSecret(hp) and not UC.IsSecret(mx) and mx and mx > 0 then
                np.pct:SetText(string.format("%d%%", math.floor(hp / mx * 100 + 0.5)))
            else
                np.pct:SetText("")
            end
        end
    end
end

-- The dragon's picture: the one the game itself uses for it (copied from its
-- own frame; remembered once seen, so a preview can use it on any mob), else
-- the well-known atlas / texture names.
local eliteArt = {} -- [rare] = { atlas = ... } or { tex = ..., coords = {...} }
local function SetEliteArt(texture, np, rare)
    local key = rare and "rare" or "gold"
    local src = np and np.gameElite
    local tex = src
    pcall(function()
        if src and src.GetObjectType and src:GetObjectType() ~= "Texture" and src.GetRegions then
            tex = nil
            for _, r in ipairs({ src:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "Texture" and (r:GetAtlas() or r:GetTexture()) then tex = r; break end
            end
        end
        if tex and tex.GetAtlas and tex:GetAtlas() then
            eliteArt[key] = { atlas = tex:GetAtlas() }
        elseif tex and tex.GetTexture and tex:GetTexture() then
            eliteArt[key] = { tex = tex:GetTexture(), coords = { tex:GetTexCoord() } }
        end
    end)
    local art = eliteArt[key]
    if art and art.atlas then
        texture:SetAtlas(art.atlas)
    elseif art and art.tex then
        texture:SetTexture(art.tex)
        texture:SetTexCoord(unpack(art.coords))
    else
        local atlas = rare and "nameplates-icon-elite-silver" or "nameplates-icon-elite-gold"
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
            texture:SetAtlas(atlas)
        else
            texture:SetTexture(rare and "Interface\\Tooltips\\RareEliteNameplateIcon" or "Interface\\Tooltips\\EliteNameplateIcon")
            texture:SetTexCoord(0, 1, 0, 1)
        end
    end
    return true
end

-- Class icons: the game's own picture of all classes (4 x 4 grid) and where each sits.
local CLASS_TEXTURE = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local CLASS_COORDS = {
    WARRIOR = { 0, 0.25, 0, 0.25 },      MAGE = { 0.25, 0.5, 0, 0.25 },
    ROGUE = { 0.5, 0.75, 0, 0.25 },      DRUID = { 0.75, 1, 0, 0.25 },
    HUNTER = { 0, 0.25, 0.25, 0.5 },     SHAMAN = { 0.25, 0.5, 0.25, 0.5 },
    PRIEST = { 0.5, 0.75, 0.25, 0.5 },   WARLOCK = { 0.75, 1, 0.25, 0.5 },
    PALADIN = { 0, 0.25, 0.5, 0.75 },
}
local function ClassIconSize()
    if M.db.mini then return 14 end
    return O("style") == "plate" and 20 or 18
end
-- An enemy PLAYER (not an NPC) gets the icon of its class, in every style,
-- in and outside of battlegrounds. Where the game hides the class, no icon.
local function UpdateClassIcon(np)
    local icon = np.classIcon
    if not icon then return end
    local coords
    local previewing = np.pvUntil and GetTime() < np.pvUntil
    if M.db.classIcon ~= false and (previewing or (np.unit and UC.Clean(UnitIsPlayer(np.unit)))) then
        -- (the layout preview shows your own class as a sample, on any target)
        local _, classFile = UnitClass(previewing and "player" or np.unit)
        classFile = UC.Clean(classFile)
        if type(classFile) == "string" then
            coords = (CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile]) or CLASS_COORDS[classFile]
        end
    end
    if coords then
        local inset = 0.015 -- (keeps the picture's rough edge out)
        icon:SetTexture(CLASS_TEXTURE)
        icon:SetTexCoord(coords[1] + inset, coords[2] - inset, coords[3] + inset, coords[4] - inset)
        local size = ClassIconSize()
        icon:SetSize(size, size)
        icon:Show()
    else
        icon:Hide()
    end
end

local function UpdateInfo(np)
    local unit = np.unit
    if not unit then return end
    -- In dungeons the name can be a hidden value: our code can't read it, but
    -- a text on screen may still show it.
    local rawName = UnitName(unit)
    local name = UC.Clean(rawName)
    if name then
        UseFont(np.name, name, 10)
        np.name:SetText(name)
    else
        np.name:SetText("")
        local shown = false
        if rawName ~= nil then
            shown = pcall(np.name.SetFormattedText, np.name, "%s", rawName)
            if not shown then shown = pcall(np.name.SetText, np.name, rawName) end
        end
        if not shown then
            -- the game's own name text on the plate
            pcall(function()
                local uf = np.plate and np.plate.UnitFrame
                local fs = uf and (uf.name or uf.Name or uf.nameText)
                if fs and fs.GetText then np.name:SetText(fs:GetText()) end
            end)
        end
    end
    local level = UC.Clean(UnitLevel(unit))
    local classification = UC.Clean(UnitClassification(unit))
    local text
    if not level or level < 1 then
        text = "??"
    else
        text = tostring(level)
    end
    if classification == "elite" or classification == "rareelite" or classification == "worldboss" then
        text = text .. "+"
    end
    np.level:SetText(text)
    -- the game's own colour for this level when we can read it, else ours;
    -- the game colours its text a moment after the plate appears: look again
    np.levelNow = level
    local function Paint()
        np.level:SetTextColor(LevelColor(np.levelNow))
    end
    Paint()
    if np.root and not np.levelLater then
        np.levelLater = true
        C_Timer.After(0.3, function()
            np.levelLater = nil
            if np.unit and np.level then Paint() end
        end)
    end
    local isElite = classification == "elite" or classification == "worldboss" or classification == "rareelite"
    local done = isElite and SetEliteArt(np.elite, np, classification == "rareelite")
    np.elite:SetSize(ELITE_SIZE, ELITE_SIZE)
    np.elite:SetShown(isElite and done and O("elite") ~= "hidden")
    UpdateClassIcon(np)
    if Restack then Restack(np) end
end

-- The game's own dragon / elite badge on the plate is hidden; we draw our
-- own next to the bar (see np.elite), so its size and place are exact.
local function HideGameElite(np)
    local plate = np.plate
    if not plate then return end
    local uf = plate.UnitFrame
    pcall(function()
        local seen, list = {}, {}
        local function Hide(v)
            if seen[v] then return end
            seen[v] = true
            list[#list + 1] = v
            v.ucHidden = true
            np.gameElite = np.gameElite or v
            if not hooked[v] and v.SetAlpha then
                hooked[v] = true
                hooksecurefunc(v, "SetAlpha", function(self, a)
                    if self.ucHidden and not self.ucBusy and a ~= 0 then
                        self.ucBusy = true; self:SetAlpha(0); self.ucBusy = false
                    end
                end)
            end
            v.ucBusy = true; v:SetAlpha(0); v.ucBusy = false
        end
        local function Look(owner)
            if type(owner) ~= "table" then return end
            for k, v in pairs(owner) do
                if type(k) == "string" and type(v) == "table" and v.SetAlpha then
                    local key = k:lower()
                    if key:find("classif") or key:find("elite") or key:find("dragon") then Hide(v) end
                end
            end
            if owner.GetChildren then
                for _, c in ipairs({ owner:GetChildren() }) do
                    local n = c.GetName and c:GetName()
                    if n and (n:lower():find("classif") or n:lower():find("elite")) then Hide(c) end
                end
            end
        end
        if uf and knownElite[uf] then
            for _, v in ipairs(knownElite[uf]) do Hide(v) end
        else
            Look(plate); Look(uf)
            -- (given back when the plate goes away or turns friendly)
            if uf and #list > 0 then knownElite[uf] = list end
        end
    end)
end

---------------------------------------------------------------------------
-- Layout: where the debuffs, the raid marker and the elite icon sit
---------------------------------------------------------------------------

-- name -> { own point, point on the bar, x, y }. "Above" clears the name line.
local ABOVE = 16
-- crowd control at the left / right is a column, except in the very minimalistic style (a row)
local function CcVertical(kind, pos)
    return kind == "cc" and not M.db.mini and (pos == "left" or pos == "right")
end

local POSITIONS = {
    ["above-left"]   = { "BOTTOMLEFT",  "TOPLEFT",     0, ABOVE },
    ["above-center"] = { "BOTTOM",      "TOP",         0, ABOVE },
    ["above-right"]  = { "BOTTOMRIGHT", "TOPRIGHT",    0, ABOVE },
    ["below-left"]   = { "TOPLEFT",     "BOTTOMLEFT",  0, -3 },
    ["below-center"] = { "TOP",         "BOTTOM",      0, -3 },
    ["below-right"]  = { "TOPRIGHT",    "BOTTOMRIGHT", 0, -3 },
    ["left"]         = { "RIGHT",       "LEFT",       -3, 0 },
    ["right"]        = { "LEFT",        "RIGHT",       3, 0 },
}

POSITIONS["castbar"] = CASTBAR_POS -- (not offered in the settings)

-- "Above" / "below" clear the line the name (or the level) sits on.
local function SyncPositions()
    CASTBAR_POS[4] = M.db.mini and -3 or -12 -- under the thin bar, or under the name
    CASTBAR_POS[3] = M.db.mini and CAST_ICON_SHIFT or 0
    local lvl = O("showLevel") and O("levelPos")
    local topLine = O("namePos") ~= "bottom" or lvl == "top"
    local botLine = O("namePos") == "bottom" or lvl == "bottom"
    local up, down = topLine and ABOVE or 3, botLine and -ABOVE or -3
    if M.db.mini then up = up - 1 end -- very minimalistic: the icons sit just above the name, the countdown number above them
    for k, p in pairs(POSITIONS) do
        if k:find("above", 1, true) then p[4] = up elseif k:find("below", 1, true) then p[4] = down end
    end
    -- very minimalistic: the icons at the right sit level with the two bars
    POSITIONS["right"][4] = M.db.mini and -4 or 0
end

-- Puts one of the game's frames at a place on our bar, and keeps it there
-- when the game re-anchors it. "default": the game's own place again.
local function PlaceGameFrame(f, pos, np, dx, dy)
    if type(f) ~= "table" or not f.SetPoint or UC.IsRestricted(f) then return end
    local p = POSITIONS[pos]
    if not p then
        if f.ucPts then
            f.ucPos = nil
            f.ucWidth = nil
            f.ucPlacing = true
            UC.touching = "putting a game frame back"
            pcall(function()
                f:ClearAllPoints()
                for _, pt in ipairs(f.ucPts) do f:SetPoint(unpack(pt)) end
            end)
            UC.touching = nil
            f.ucPlacing = false
            f.ucPts = nil
        end
        return
    end
    if not f.ucPts then
        f.ucPts = {}
        pcall(function()
            for i = 1, f:GetNumPoints() do f.ucPts[i] = { f:GetPoint(i) } end
        end)
    end
    f.ucPos, f.ucNp, f.ucDX, f.ucDY = pos, np, dx or 0, dy or 0
    if np then np.placed = np.placed or {}; np.placed[f] = true end
    f.ucPut = function(self)
        local q = POSITIONS[self.ucPos]
        if not q or self.ucPlacing or UC.IsRestricted(self) then return end
        -- (the icons before it in the row are ours and grow with the target's plate)
        local offX = (self.ucDX or 0) * (self.ucNp.rootScale or 1)
        local pt, rel, rp, x, y
        pcall(function() pt, rel, rp, x, y = self:GetPoint(1) end)
        if pt == q[1] and rel == self.ucNp.root and rp == q[2] and type(x) == "number" and type(y) == "number"
            and math.abs(x - (q[3] + offX)) < 0.1 and math.abs(y - (q[4] + (self.ucDY or 0))) < 0.1
            and self:GetNumPoints() == 1
            and (not self.ucWidth or math.abs((self:GetWidth() or 0) - self.ucWidth) < 0.5) then return end
        self.ucPlacing = true
        UC.touching = "moving a game frame"
        pcall(function()
            self:ClearAllPoints()
            self:SetPoint(q[1], self.ucNp.root, q[2], q[3] + offX, q[4] + (self.ucDY or 0))
            if self.ucWidth then self:SetWidth(self.ucWidth) end
        end)
        UC.touching = nil
        self.ucPlacing = false
    end
    if not hooked[f] then
        hooked[f] = true
        hooksecurefunc(f, "SetPoint", function(self)
            if self.ucPos and self.ucNp and not self.ucPlacing and self.ucNp.root:IsShown() then self:ucPut() end
        end)
    end
    f:ucPut()
end

-- Looks through a plate's frames (and the aura containers inside them) for
-- frames whose key name passes `test`. Returns { { f = frame, key = name }, ... }.
local function FindFrames(uf, test)
    local out, seen = {}, {}
    local function Scan(owner, depth)
        if type(owner) ~= "table" or depth > 2 then return end
        pcall(function()
            for k, v in pairs(owner) do
                if type(k) == "string" and type(v) == "table" and v.SetPoint and v.GetObjectType and not seen[v] and v ~= owner then
                    local ot = v:GetObjectType()
                    if ot ~= "Texture" and ot ~= "FontString" then
                        local lk = k:lower()
                        if test(lk) then
                            seen[v] = true
                            out[#out + 1] = { f = v, key = k }
                        elseif lk:find("aura", 1, true) or lk:find("buff", 1, true) or lk:find("crowd", 1, true) or lk:find("loss", 1, true)
                            or lk:find("pet", 1, true) or lk:find("control", 1, true) or lk:find("cc", 1, true) then
                            Scan(v, depth + 1)
                        end
                    end
                end
            end
        end)
    end
    Scan(uf, 1)
    return out
end

local function IsCC(lk)
    -- crowd control of the player and of the player's pets / guardians alike
    return lk:find("crowd", 1, true) or lk:find("^cc") or lk:find("cc$") or lk:find("_cc", 1, true) or lk:find("cc_", 1, true)
        or lk:find("petcc", 1, true) or lk:find("loss", 1, true) or lk:find("stun", 1, true)
        or (lk:find("pet", 1, true) and lk:find("control", 1, true))
end

local function CCEntries(uf) return FindFrames(uf, IsCC) end

-- The buff / debuff lists: the debuff list(s) if the game has them as their own frame, else every aura frame.
local function AuraEntries(uf)
    local list = FindFrames(uf, function(lk) return lk:find("debuff", 1, true) and not IsCC(lk) end)
    if #list == 0 then
        list = FindFrames(uf, function(lk) return (lk:find("buff", 1, true) or lk:find("aura", 1, true)) and not IsCC(lk) end)
    end
    return list
end

local function MarkerEntries(uf)
    return FindFrames(uf, function(lk) return lk:find("raidtarget", 1, true) or lk:find("raidmarker", 1, true) end)
end

local function Frames(entries)
    local list = {}
    for _, e in ipairs(entries) do list[#list + 1] = e.f end
    return list
end

local function CrowdControlFrames(uf) return Frames(CCEntries(uf)) end

-- Elite icon, raid marker and crowd control icon never sit on top of each
-- other: where they share a place they line up, in that order.
local STACK = { "elite", "marker", "cc", "debuffs" } -- the buffs / debuffs come last: the others push them along
local STACK_GAP = 2

-- (Finding them means going through everything on the game's plate, so what was
-- found is kept for a while. "Nothing found" is not kept: the game may add
-- the frame any moment.)
local FRAMES_KEEP = 10
local function FramesOf(uf, kind)
    if not uf then return {} end
    local known = knownFrames[uf]
    local kept = known and known[kind]
    local now = GetTime()
    if kept and now - kept.t < FRAMES_KEEP then return kept.list end
    local list
    if kind == "marker" then list = Frames(MarkerEntries(uf))
    elseif kind == "cc" then list = CrowdControlFrames(uf)
    elseif kind == "debuffs" then list = Frames(AuraEntries(uf))
    else return {} end
    if not known then known = {}; knownFrames[uf] = known end
    if #list > 0 then known[kind] = { t = now, list = list } end
    return list
end
local function RealFrames(np, kind) return FramesOf(np.plate and np.plate.UnitFrame, kind) end

local function FrameWidth(list, fallback)
    for _, f in ipairs(list) do
        local w
        pcall(function() w = f:GetWidth() end)
        if type(w) == "number" and w >= 12 and w <= 40 then return w end
    end
    return fallback
end

-- Where along the row an item starts: "off" = space taken by the items before it.
local function StackX(pos, off, w, total)
    if pos == "left" then return -off end
    if pos == "right" then return off end
    if pos:find("-center", 1, true) then return -total / 2 + off + w / 2 end
    if pos:find("-right", 1, true) then return -off end
    return off
end

-- Our own raid marker picture: the game's marker frame may be one we are not
-- allowed to move (dungeons), so at a chosen place our own copy is shown and
-- the game's is made invisible.
local function HideAlpha(f, hide)
    if type(f) ~= "table" or not f.SetAlpha or UC.IsForbidden(f) then return end
    if hide then
        f.ucMarkHide = true
        if not f.ucMarkHooked then
            f.ucMarkHooked = true
            hooksecurefunc(f, "SetAlpha", function(self, a)
                if self.ucMarkHide and not self.ucMarkBusy and a ~= 0 then
                    self.ucMarkBusy = true; self:SetAlpha(0); self.ucMarkBusy = false
                end
            end)
        end
        f.ucMarkBusy = true; pcall(f.SetAlpha, f, 0); f.ucMarkBusy = false
    elseif f.ucMarkHide then
        f.ucMarkHide = false
        f.ucMarkBusy = true; pcall(f.SetAlpha, f, 1); f.ucMarkBusy = false
    end
end

-- The picture inside the game's marker frame (its texture says which marker).
local function GameMarkerTexture(gf)
    if type(gf) ~= "table" then return nil end
    local found
    pcall(function()
        for _, key in ipairs({ "RaidTargetIcon", "raidTargetIcon", "Icon", "icon" }) do
            local t = gf[key]
            if type(t) == "table" and t.GetObjectType and t:GetObjectType() == "Texture" then found = t; return end
        end
        if gf.GetRegions then
            for _, r in ipairs({ gf:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "Texture" then found = r; return end
            end
        end
    end)
    return found
end

local function OwnMarker(np, idx, gtex)
    local mf = np.markerFrame
    if not mf then
        mf = CreateFrame("Frame", nil, np.top)
        mf:SetFrameLevel(np.top:GetFrameLevel() + 8)
        mf:SetSize(20, 20)
        mf.tex = mf:CreateTexture(nil, "ARTWORK")
        mf.tex:SetAllPoints()
        mf.tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
        np.markerFrame = mf
    end
    if idx then
        local col, row = (idx - 1) % 4, math.floor((idx - 1) / 4)
        mf.tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
        mf.tex:SetTexCoord(col * 0.25, col * 0.25 + 0.25, row * 0.25, row * 0.25 + 0.25)
    elseif gtex then
        -- which marker it is stays hidden: copy the game's own picture (a texture may show hidden values)
        pcall(function()
            mf.tex:SetTexture(gtex:GetTexture())
            mf.tex:SetTexCoord(gtex:GetTexCoord())
        end)
    end
    return mf
end

-- Debuff and crowd control icons while the game won't let us move its frames
-- (combat): the game's own icons are made invisible and our own copies of them
-- (picture and stack count) are drawn at the chosen place.
local function IsShownSafe(f)
    local shown = false
    pcall(function() shown = f:IsShown() and true or false end)
    return shown
end

-- The icons inside one of the game's aura lists: children that have an Icon picture.
-- The game's aura icons are made from a template whose SetAura is copied onto each
-- icon when it is created. Hooking the template (found by comparing the function)
-- lets us see the aura of every icon created afterwards, from the very first time.
local auraMixinHooked = false
local function CaptureAura(self, aura)
    self.ucAura = aura
    self.ucAuraStamp = (self.ucAuraStamp or 0) + 1
end
local function HookAuraMixin(sample)
    if auraMixinHooked or type(sample.SetAura) ~= "function" then return end
    auraMixinHooked = true
    -- The client has far more than ten thousand globals: going through them at once
    -- stopped the game for a moment, so a slice of them is looked at per frame.
    local wanted, key = sample.SetAura, nil
    ScanMixins = function()
        local ok, more = pcall(function()
            for _ = 1, 1500 do
                local v
                key, v = next(_G, key)
                if key == nil then return false end
                if type(key) == "string" and type(v) == "table" and rawget(v, "SetAura") == wanted and not UC.IsForbidden(v) then
                    hooksecurefunc(v, "SetAura", CaptureAura)
                    return false
                end
            end
            return true
        end)
        if not ok or not more then ScanMixins = nil end
    end
end

-- crowd = true: the icons of the crowd control lists; false: the debuff icons
-- (a crowd control list inside the same frame, or an icon already taken as crowd
-- control, does not count as a debuff).
local function HarvestItems(frames, crowd, exclude)
    local items = {}
    local function Walk(f, depth, inCC)
        if depth > 3 or UC.IsForbidden(f) then return end
        local ok, kids = pcall(function() return { f:GetChildren() } end)
        if not ok then return end
        -- the names the game gave its child frames (a crowd control list is named like one)
        local names = {}
        pcall(function()
            for k, v in pairs(f) do
                if type(k) == "string" and type(v) == "table" then names[v] = k end
            end
        end)
        for _, c in ipairs(kids) do
            if not UC.IsForbidden(c) then
                local key = names[c]
                local ccKey = inCC or (key and IsCC(key:lower()) and true or false)
                local ic = c.Icon or c.icon
                if type(ic) == "table" and ic.GetObjectType and ic:GetObjectType() == "Texture" then
                    if IsShownSafe(c) and (ccKey == (crowd and true or false)) and not (exclude and exclude[c]) then
                        items[#items + 1] = c
                        -- remember the aura the game gives each icon (its timer), whenever it does
                        if not c.ucAuraHooked and c.SetAura then
                            c.ucAuraHooked = true
                            HookAuraMixin(c)
                            pcall(hooksecurefunc, c, "SetAura", CaptureAura)
                        end
                    end
                else
                    Walk(c, depth + 1, ccKey)
                end
            end
        end
    end
    for _, f in ipairs(frames) do Walk(f, 0, crowd and true or false) end
    -- left to right, as the game shows them (when the places can be read)
    local lefts, all = {}, true
    for i, c in ipairs(items) do
        local l
        pcall(function() l = c:GetLeft() end)
        if type(l) == "number" and not UC.IsSecret(l) then lefts[c] = l else all = false end
    end
    if all and #items > 1 then pcall(table.sort, items, function(a, b) return lefts[a] < lefts[b] end) end
    return items
end

-- size of our own icon copies (a bit smaller in the very minimalistic style)
local function MirrorSize(kind)
    if M.db.mini then return kind == "debuffs" and 15 or 18 end
    return kind == "debuffs" and 18 or 22
end

-- Small countdown numbers on our aura icons (the client makes the number text when a
-- countdown starts, so it is styled again after each start).
local CD_FONT_OBJECTS = {}
local function StyleCountdownText(swipe, fsize, below)
    if not swipe then return end
    pcall(function()
        if swipe.SetCountdownFont then
            local name = "UltimateCombatCountdown" .. fsize
            if not CD_FONT_OBJECTS[name] and CreateFont then
                local fo = CreateFont(name)
                fo:SetFont(FONT, fsize, "OUTLINE")
                CD_FONT_OBJECTS[name] = true
            end
            if CD_FONT_OBJECTS[name] then swipe:SetCountdownFont(name) end
        end
        local text = swipe.GetCountdownFontString and swipe:GetCountdownFontString()
        if text and text.SetFont then
            text:SetFont(FONT, fsize, "OUTLINE")
            text:ClearAllPoints()
            if below then text:SetPoint("BOTTOM", swipe, "TOP", 0, 1) else text:SetPoint("BOTTOM", swipe, "BOTTOM", 0, 0) end
        end
    end)
end
local function FollowCountdownStyle(swipe, fsize, below)
    swipe.ucCdSize, swipe.ucCdBelow = fsize, below
    StyleCountdownText(swipe, fsize, below)
    if swipe.ucCdFollowed then return end
    swipe.ucCdFollowed = true
    for _, m in ipairs({ "SetCooldown", "SetCooldownFromDurationObject", "SetCooldownDuration", "SetCooldownUNIX", "SetCooldownFromExpirationTime" }) do
        if type(swipe[m]) == "function" then
            pcall(hooksecurefunc, swipe, m, function(self) StyleCountdownText(self, self.ucCdSize, self.ucCdBelow) end)
        end
    end
end

local function MirrorIcon(np, kind, i)
    np.mi = np.mi or {}
    local list = np.mi[kind]
    if not list then list = {}; np.mi[kind] = list end
    local f = list[i]
    if not f then
        f = CreateFrame("Frame", nil, np.top)
        f.kind = kind
        f:SetFrameLevel(np.top:GetFrameLevel() + 10)
        f.bd = f:CreateTexture(nil, "BACKGROUND")
        f.bd:SetAllPoints()
        f.bd:SetColorTexture(0, 0, 0, 1)
        f.tex = f:CreateTexture(nil, "ARTWORK")
        f.tex:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        f.tex:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
        -- the cooldown swipe (and its countdown number), then the stack count above it
        f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
        f.cd:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        f.cd:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
        pcall(function()
            f.cd:SetDrawEdge(false)
            f.cd:SetHideCountdownNumbers(false)
        end)
        FollowCountdownStyle(f.cd, math.floor(MirrorSize(kind) * 0.55), kind == "debuffs")
        f.top = CreateFrame("Frame", nil, f)
        f.top:SetAllPoints()
        f.top:SetFrameLevel(f.cd:GetFrameLevel() + 2)
        f.count = f.top:CreateFontString(nil, "OVERLAY")
        f.count:SetFont(FONT, 9, "OUTLINE")
        f.count:SetPoint("TOPRIGHT", f, "TOPRIGHT", 1, 0)
        list[i] = f
    end
    return f
end

-- The cooldown of one aura icon. Asked once when our icon starts showing this
-- aura (from the aura's own timer, else the game's cooldown on that icon); after
-- that every cooldown the game sets on its icon is repeated on ours (hidden
-- times are fine: they are only passed on).
local CD_CALLS = { "SetCooldown", "SetCooldownFromDurationObject", "SetCooldownFromExpirationTime", "SetCooldownUNIX", "Clear" }
local AURA_FILTERS = { "HARMFUL|PLAYER", "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", "HARMFUL|INCLUDE_NAME_PLATE_ONLY", "HARMFUL" }
-- the cooldown widget of one game aura icon: its usual keys, else any Cooldown on it
local function FindCooldown(src)
    local c = src.Cooldown or src.cooldown
    if type(c) == "table" and c.SetCooldown then return c end
    local found
    pcall(function()
        for _, v in pairs(src) do
            if type(v) == "table" and v.GetObjectType and v.SetCooldown and v:GetObjectType() == "Cooldown" then found = v; return end
        end
        for _, child in ipairs({ src:GetChildren() }) do
            if child.GetObjectType and child:GetObjectType() == "Cooldown" then found = child; return end
        end
    end)
    return found
end

local function CopyCooldown(own, src, unit, j, n)
    local scd = FindCooldown(src)
    if type(scd) == "table" and scd.SetCooldown and not scd.ucMirrorHooked then
        scd.ucMirrorHooked = true
        for _, fn in ipairs(CD_CALLS) do
            if scd[fn] then
                pcall(hooksecurefunc, scd, fn, function(_, ...)
                    local o = scd.ucMirrorOwn
                    if o and o.cd and o.cd[fn] then pcall(o.cd[fn], o.cd, ...) end
                end)
            end
        end
    end
    if type(scd) == "table" then scd.ucMirrorOwn = own end
    -- same aura as before: it keeps running by itself
    if own.cdStamp ~= nil and own.cdSrc == src and own.cdStamp == src.ucAuraStamp then return end
    own.cdSrc, own.cdStamp = src, src.ucAuraStamp
    local done = false
    local info = {}
    local function Try(label, fn)
        local ok, err = pcall(fn)
        info[#info + 1] = label .. (ok and "=ok" or ("=" .. tostring(err):gsub("^.*:%d+: ", "")))
        return ok
    end
    -- crowd control: the game shows it from the unit's loss of control data; its times go
    -- straight into our swipe (hidden values are fine for a widget)
    if own.kind == "cc" and unit and C_LossOfControl then
        done = Try("loc", function()
            local getter = C_LossOfControl.GetActiveLossOfControlDataByUnit
            if not getter then error("no unit function") end
            local d = getter(unit, j)
            if d == nil then error("none") end
            if UC.IsSecret(d) then error("data hidden") end
            if d.startTime == nil or d.duration == nil then error("no times") end
            own.cd:SetCooldown(d.startTime, d.duration)
        end)
    end
    -- 1) the aura the game gave this icon (seen when the game set it)
    local aura = src.ucAura
    if type(aura) == "table" and UC.IsSecret(aura) then
        info[#info + 1] = "aura table hidden"  -- (we may not read into it: the list below is used)
    elseif type(aura) == "table" then
        done = Try("aura", function()
            local id = aura.auraInstanceID
            if id ~= nil and unit and C_UnitAuras and C_UnitAuras.GetAuraDuration and own.cd.SetCooldownFromDurationObject then
                local d = C_UnitAuras.GetAuraDuration(unit, id)
                if d ~= nil then own.cd:SetCooldownFromDurationObject(d); return end
            end
            if own.cd.SetCooldownFromExpirationTime and aura.expirationTime ~= nil and aura.duration ~= nil then
                own.cd:SetCooldownFromExpirationTime(aura.expirationTime, aura.duration)
                return
            end
            error("no timer")
        end)
    end
    -- 2) the aura with this icon's spell (when the spell can be read)
    local sid = src.spellID
    if not done and unit and type(sid) == "number" and not UC.IsSecret(sid) and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        done = Try("spell", function()
            for i = 1, 40 do
                local a = C_UnitAuras.GetAuraDataByIndex(unit, i, "HARMFUL")
                if not a then break end
                if not UC.IsSecret(a.spellId) and a.spellId == sid then
                    local d = C_UnitAuras.GetAuraDuration and C_UnitAuras.GetAuraDuration(unit, a.auraInstanceID)
                    if d ~= nil and own.cd.SetCooldownFromDurationObject then
                        own.cd:SetCooldownFromDurationObject(d)
                    else
                        own.cd:SetCooldownFromExpirationTime(a.expirationTime, a.duration)
                    end
                    return
                end
            end
            error("not found")
        end)
    end
    -- 2b) the game lists the auras in the order of the unit's aura list: the icon's place in the list
    if not done and unit and n and n > 0 and C_UnitAuras and C_UnitAuras.GetUnitAuraInstanceIDs and C_UnitAuras.GetAuraDuration
       and own.cd.SetCooldownFromDurationObject then
        done = Try("list", function()
            local idx = src.layoutIndex
            if UC.IsSecret(idx) or type(idx) ~= "number" or idx < 1 then idx = j end
            for _, filter in ipairs(AURA_FILTERS) do
                local ids = C_UnitAuras.GetUnitAuraInstanceIDs(unit, filter)
                if type(ids) == "table" and #ids == n and ids[idx] ~= nil then
                    local d = C_UnitAuras.GetAuraDuration(unit, ids[idx])
                    if d ~= nil then own.cd:SetCooldownFromDurationObject(d); return end
                end
            end
            error("no matching list")
        end)
    end
    -- 3) the game's cooldown on that icon, when its times can be read
    if not done and scd and scd.GetCooldownTimes then
        done = Try("times", function()
            local start, dur = scd:GetCooldownTimes()
            if UC.IsSecret(start) or UC.IsSecret(dur) then error("hidden") end
            if type(start) == "number" and type(dur) == "number" and dur > 0 then
                own.cd:SetCooldown(start / 1000, dur / 1000)
            else
                error("none")
            end
        end)
    end
    if type(aura) ~= "table" then table.insert(info, 1, "no aura seen") end
    own.cdInfo = table.concat(info, ", ")
    if not done then pcall(own.cd.Clear, own.cd) end
end

local function CopyIcon(own, src, unit, j, n)
    local ic = src.Icon or src.icon
    CopyCooldown(own, src, unit, j, n)
    pcall(function()
        local atlas = ic.GetAtlas and ic:GetAtlas()
        if atlas then
            own.tex:SetAtlas(atlas)
        else
            own.tex:SetTexture(ic:GetTexture())
            own.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        end
    end)
    own.count:SetText("")
    pcall(function()
        local cf = src.CountFrame
        local cnt = (cf and cf.Count) or src.Count or src.count or src.CountText
        if cnt and cnt.GetText then own.count:SetText(cnt:GetText()) end
    end)
end

-- The game's own aura container (the way the client itself draws auras): it shows the
-- icon, the cooldown swipe with its countdown and the stack count of the unit's auras
-- by itself, which works in combat where the aura values are hidden from addons.
local HideNative -- (defined below)
local NATIVE_FILTERS = { debuffs = "HARMFUL|PLAYER", cc = "HARMFUL|CROWD_CONTROL" }
local NATIVE_MAX = { debuffs = 8, cc = 4 }

local function NativeFilter(kind)
    if kind == "debuffs" and type(M.db.debuffFilter) == "string" and M.db.debuffFilter ~= "" then return M.db.debuffFilter end
    return NATIVE_FILTERS[kind]
end

-- Is the crowd control filter known to this client? Asked out of combat (in combat the
-- aura lists are hidden from us); until then the old icons are used.
local function NativeFilterOk(kind)
    if kind ~= "cc" then return true end
    if UC.ccFilterOk ~= nil then return UC.ccFilterOk end
    if InCombatLockdown() then return false, "not checked yet (combat)" end
    local ok, ids = pcall(function()
        return C_UnitAuras.GetUnitAuraInstanceIDs("player", NATIVE_FILTERS.cc)
    end)
    if ok and type(ids) == "table" then
        UC.ccFilterOk = true
    elseif not ok and tostring(ids):find("secret", 1, true) then
        return false, "not checked yet (hidden)"
    else
        UC.ccFilterOk = false
        UC.ccFilterError = ok and "no list" or tostring(ids):gsub("^.*:%d+: ", "")
    end
    return UC.ccFilterOk
end

local function NativeState(np, kind, text)
    np.nativeStates = np.nativeStates or {}
    np.nativeStates[kind] = (tostring(text):gsub("^.*:%d+: ", ""))
end

local function NativeContainer(np, kind, size, left, vertical, cap)
    local fok, why = NativeFilterOk(kind)
    if not fok then NativeState(np, kind, why or ("filter not known to this client: " .. tostring(UC.ccFilterError))); return nil end
    local filter = NativeFilter(kind)
    np.nc = np.nc or {}
    np.ncRetry = np.ncRetry or {}
    -- (the containers are children of the plate's own frame: they follow its visibility, alpha and scale)
    if not np.ncHooked then
        np.ncHooked = true
        pcall(function()
            np.root:HookScript("OnHide", function() HideNative(np) end)
            np.root:HookScript("OnShow", function() Later(np, "laterStack", Restack) end)
        end)
    end
    local sig = kind .. ":" .. size .. ":" .. (left and "L" or "R") .. (vertical and "V" or "H") .. ":" .. filter .. ":" .. tostring(cap)
    local c = np.nc[sig]
    if c ~= nil and c ~= false then return c end
    if c == false and GetTime() < (np.ncRetry[sig] or 0) then return nil end
    np.ncRetry[sig] = GetTime() + 10
    local maxn = cap or NATIVE_MAX[kind]
    local made, cont = pcall(CreateFrame, "AuraContainer", nil, np.top, "CustomAuraContainerTemplate")
    if not made or type(cont) ~= "table" or type(cont.AddAuraGroup) ~= "function" then
        np.nc[sig] = false
        NativeState(np, kind, "no container: " .. tostring(made and "AddAuraGroup missing" or cont))
        return nil
    end
    local ok, err = pcall(function()
        cont.ucKind = kind
        cont:SetEnabled(false)
        cont:SetSize(size, size)
        if cont.SetIgnoreParentScale then cont:SetIgnoreParentScale(false) end
        local corner
        if vertical then corner = left and "TOPRIGHT" or "TOPLEFT" else corner = left and "BOTTOMRIGHT" or "BOTTOMLEFT" end
        if cont.SetFlowLayoutAnchorPoint then cont:SetFlowLayoutAnchorPoint(corner) end
        if cont.SetFlowLayoutGrowthDirection then
            cont:SetFlowLayoutGrowthDirection(left and -1 or 1, vertical and -1 or 1)
        end
        if cont.SetFlowLayoutMaximumLineSize then
            cont:SetFlowLayoutMaximumLineSize(vertical and size or maxn * (size + STACK_GAP))
        end
        cont:AddAuraGroup("uc", filter, {
            maxFrameCount = maxn,
            layout = { elementSpacing = STACK_GAP, elementWidth = size, elementHeight = size },
            initializeFrame = function(button)
                button:SetSize(size, size)
                local bd = button:CreateTexture(nil, "BACKGROUND")
                bd:SetAllPoints(button)
                bd:SetColorTexture(0, 0, 0, 1)
                local icon = button:CreateTexture(nil, "ARTWORK")
                icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
                icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
                icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                button:SetIcon(icon)
                local swipe = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
                swipe:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
                swipe:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
                if swipe.EnableMouse then swipe:EnableMouse(false) end
                if swipe.SetDrawEdge then swipe:SetDrawEdge(false) end
                if swipe.SetReverse then swipe:SetReverse(true) end
                if swipe.SetHideCountdownNumbers then swipe:SetHideCountdownNumbers(false) end
                if swipe.SetCountdownAbbrevThreshold then pcall(swipe.SetCountdownAbbrevThreshold, swipe, 60) end
                if swipe.SetUseAuraDisplayTime then pcall(swipe.SetUseAuraDisplayTime, swipe, true) end
                FollowCountdownStyle(swipe, math.floor(size * 0.55), kind == "debuffs")
                if button.SetDurationCooldown then button:SetDurationCooldown(swipe) end
                if button.SetApplicationCount then
                    local layer = CreateFrame("Frame", nil, button)
                    layer:SetAllPoints(button)
                    layer:SetFrameLevel(swipe:GetFrameLevel() + 2)
                    local count = layer:CreateFontString(nil, "OVERLAY")
                    count:SetFont(FONT, 9, "OUTLINE")
                    count:SetPoint("TOPRIGHT", button, "TOPRIGHT", 1, 0)
                    pcall(button.SetApplicationCount, button, count)
                end
            end,
        })
        cont:Hide()
    end)
    if not ok then
        pcall(cont.SetEnabled, cont, false)
        pcall(cont.Hide, cont)
        np.nc[sig] = false
        NativeState(np, kind, "set-up failed: " .. tostring(err))
        return nil
    end
    np.nc[sig] = cont
    NativeState(np, kind, "container made")
    return cont
end

HideNative = function(np, kind)
    if not np.nc then return end
    for _, c in pairs(np.nc) do
        if c and (not kind or c.ucKind == kind) then
            c.ucUnit = nil
            pcall(c.SetEnabled, c, false)
            pcall(c.Hide, c)
        end
    end
end

local function HideMirror(np, kind)
    local list = np.mi and np.mi[kind]
    if list then for _, f in ipairs(list) do f:Hide() end end
    HideNative(np, kind)
end

-- a row drawn by the game's container: true when it took over
-- The container finds the unit's auras by itself, so it is shown even when no game icon
-- could be counted: in instances the game may hide whether its icons are shown (a
-- secret value), and counting them as none made the crowd control icons disappear.
-- The counted icons only size the row; it always holds up to NATIVE_MAX icons.
local function ShowNative(np, kind, pos, p, it, dx, total)
    if not np.unit then return false end
    local n = math.max(1, math.min(#it.mitems, NATIVE_MAX[kind]))
    local iw = it.iw
    local vertical = CcVertical(kind, pos)
    local left = pos == "left" or pos:find("-right", 1, true) ~= nil
    local len = n * iw + (n - 1) * STACK_GAP
    local cont = NativeContainer(np, kind, iw, left, vertical, NATIVE_MAX[kind])
    if not cont then return false end
    -- (a container made for another size of this row is put away)
    for _, c in pairs(np.nc) do
        if c and c ~= cont and c.ucKind == kind then
            pcall(c.SetEnabled, c, false); pcall(c.Hide, c); c.ucUnit = nil
        end
    end
    local ok, err = pcall(function()
        cont:SetFrameStrata(np.top:GetFrameStrata())
        cont:SetFrameLevel(np.top:GetFrameLevel() + 10)
        cont:ClearAllPoints()
        if vertical then
            cont:SetPoint(p[1], np.root, p[2], p[3] + dx, p[4])
            cont:SetSize(iw, len)
        else
            cont:SetPoint(p[1], np.root, p[2], p[3] + StackX(pos, it.off, len, total), p[4])
            cont:SetSize(len, iw)
        end
        if cont.ucUnit ~= np.unit then
            cont:SetUnit(np.unit)
            cont.ucUnit = np.unit
        end
        cont:SetEnabled(true)
        cont:Show()
    end)
    if not ok then
        NativeState(np, kind, "update failed: " .. tostring(err))
        cont.ucUnit = nil
        pcall(cont.Hide, cont)
        return false
    end
    NativeState(np, kind, "in use")
    return true
end

-- Has the game locked the debuff / crowd control frames of a plate we are not copying
-- yet (combat started in an instance)? Then the layout must switch to our own copies:
-- without it a crowd control effect landing in combat stayed where the game put it.
local function MirrorDue(np)
    if np.mirrored or not np.auraFrames then return false end
    for _, frames in pairs(np.auraFrames) do
        if #frames > 0 then
            local all = true
            for _, f in ipairs(frames) do
                if not UC.IsRestricted(f) then all = false; break end
            end
            if all then return true end
        end
    end
    return false
end

local function ShowMirror(np, kind, pos, p, it, dx, total)
    local items, iw = it.mitems, it.iw
    if ShowNative(np, kind, pos, p, it, dx, total) then
        local list = np.mi and np.mi[kind]
        if list then for _, f in ipairs(list) do f:Hide() end end
        return
    end
    HideNative(np, kind)
    local step = iw + STACK_GAP
    local n = #items
    local vertical = CcVertical(kind, pos)
    for j = 1, n do
        local f = MirrorIcon(np, kind, j)
        CopyIcon(f, items[j], np.unit, j, n)
        f:SetSize(iw, iw)
        f:ClearAllPoints()
        if vertical then
            f:SetPoint(p[1], np.root, p[2], p[3] + dx, p[4] + ((n - 1) / 2 - (j - 1)) * step)
        else
            f:SetPoint(p[1], np.root, p[2], p[3] + StackX(pos, it.off + (j - 1) * step, iw, total), p[4])
        end
        f:Show()
    end
    local list = np.mi and np.mi[kind]
    if list then for j = n + 1, #list do list[j]:Hide() end end
end

Restack = function(np)
    if not np or not np.root then return end
    np.mirrored = false
    local ccSet = {} -- icons taken as crowd control (they are not shown again as debuffs)
    SyncPositions()
    local groups, order = {}, {}
    local function Put(pos, it)
        local g = groups[pos]
        if not g then g = { items = {}, total = 0 }; groups[pos] = g; order[#order + 1] = pos end
        g.items[#g.items + 1] = it
    end
    -- the class icon of an enemy player: first in its place, the others make room
    local cpos = O("classPos")
    if not POSITIONS[cpos] then cpos = "right" end
    Put(cpos, { kind = "class", w = ClassIconSize(), occupied = np.classIcon and np.classIcon:IsShown() or false, frames = {} })
    -- the level at the left / right comes first, before any icon
    local lp = O("levelPos")
    if O("showLevel") and (lp == "left" or lp == "right") and POSITIONS[lp] then
        local w = 12
        pcall(function() w = math.max(10, np.level:GetStringWidth()) end)
        Put(lp, { kind = "level", w = w, occupied = np.level:IsShown(), frames = {} })
    end
    for _, kind in ipairs(STACK) do
        local pos = O(kind)
        -- "game's place" where the class icon sits: those icons share the place and move over
        if pos == "default" and PREVIEW_FALLBACK[kind] == cpos and np.classIcon and np.classIcon:IsShown() then
            pos = cpos
        end
        local frames = RealFrames(np, kind)
        if kind == "debuffs" or kind == "cc" then
            np.auraFrames = np.auraFrames or {}
            np.auraFrames[kind] = POSITIONS[pos] and frames or nil
        end
        local sample = np.pv and np.pv[kind]
        if sample and not sample:IsShown() then sample = nil end
        -- the game won't let us move its debuff / crowd control frames (combat): draw our own copies
        local mirror = false
        if (kind == "debuffs" or kind == "cc") and #frames > 0 and POSITIONS[pos] then
            mirror = true
            for _, f in ipairs(frames) do
                if not UC.IsRestricted(f) then mirror = false; break end
            end
        end
        if POSITIONS[pos] then
            local it = { kind = kind, frames = frames, sample = sample, n = 1 }
            if kind == "elite" then
                it.occupied = np.elite:IsShown(); it.w = ELITE_SIZE
            elseif kind == "marker" then
                local idx
                if np.unit then idx = UC.Clean(GetRaidTargetIndex(np.unit)) end
                it.occupied = idx ~= nil; it.w = FrameWidth(frames, 20)
                if type(idx) == "number" and idx >= 1 and idx <= 8 then
                    -- our own copy of the marker; the game's own is made invisible
                    it.own, it.idx, it.gframes = true, idx, frames
                    it.frames = {}
                    it.w = 20
                else
                    -- which marker it is is hidden (dungeons): the game's own marker frame still
                    -- knows; copy its picture
                    local gtex = GameMarkerTexture(frames[1])
                    local shown = false
                    if gtex then pcall(function() shown = frames[1]:IsShown() and gtex:IsShown() and true or false end) end
                    if shown then
                        it.own, it.gtex, it.gframes = true, gtex, frames
                        it.frames = {}
                        it.w, it.occupied = 20, true
                    end
                end
            elseif kind == "debuffs" then
                -- last in the row: it only needs to start behind the others (centred: it takes room too)
                local centre = pos:find("-center", 1, true)
                it.w = centre and math.max(40, sample and sample:GetWidth() or 0) or 0
                it.occupied = centre and true or false
                if mirror then
                    local sz = MirrorSize("debuffs")
                    it.mirror, it.mitems, it.iw = true, HarvestItems(frames, false, ccSet), sz
                    local n = #it.mitems
                    it.w = centre and (n * sz + math.max(0, n - 1) * STACK_GAP) or 0
                    it.occupied = centre and n > 0 or false
                end
            else
                -- crowd control: every icon of its own; a column at the left / right, a row above / below
                local sf = {}
                -- (whether a game frame is shown may be hidden from us: such a frame is placed too,
                -- a plain IsShown() test would stop the whole layout with an error)
                for _, f in ipairs(frames) do
                    local ok, shown = pcall(function() return f:IsShown() and true or false end)
                    if not ok or shown then sf[#sf + 1] = f end
                end
                local n, iw = #sf, FrameWidth(frames, 22)
                if mirror then
                    it.mirror, it.mitems = true, HarvestItems(frames, true)
                    for _, c in ipairs(it.mitems) do ccSet[c] = true end
                    n, iw, sf = #it.mitems, MirrorSize("cc"), {}
                end
                if sample then n = math.max(n, sample.nIcons or 1); iw = math.max(iw, sample.iconSize or 0) end
                it.sf, it.n, it.iw = sf, n, iw
                it.vertical = CcVertical("cc", pos)
                it.w = it.vertical and iw or (n * iw + math.max(0, n - 1) * STACK_GAP)
                it.occupied = n > 0
            end
            if sample and kind ~= "cc" and kind ~= "debuffs" then it.occupied = true; it.w = math.max(it.w, sample:GetWidth()) end
            Put(pos, it)
        else
            -- no shared place: the game's own spot, or (for the sample) the preview spot
            for _, f in ipairs(frames) do PlaceGameFrame(f, pos, np) end
            if kind == "debuffs" or kind == "cc" then
                HideMirror(np, kind)
                for _, f in ipairs(frames) do HideAlpha(f, false) end
            end
            if kind == "marker" then
                for _, f in ipairs(frames) do HideAlpha(f, false) end
                if np.markerFrame then np.markerFrame:Hide() end
            end
            if kind == "elite" then
                np.elite:ClearAllPoints()
                np.elite:SetPoint("RIGHT", np.root, "LEFT", 6, 2)
            end
            if sample then
                local p = POSITIONS[PREVIEW_FALLBACK[kind]]
                sample:ClearAllPoints()
                sample:SetPoint(p[1], np.root, p[2], p[3], p[4])
            end
        end
        for _, f in ipairs(kind == "debuffs" and {} or frames) do
            if not f.ucStackHook then
                f.ucStackHook = true
                pcall(function()
                    f:HookScript("OnShow", function(self) if self.ucStackNp then Later(self.ucStackNp, "laterStack", Restack) end end)
                    f:HookScript("OnHide", function(self) if self.ucStackNp then Later(self.ucStackNp, "laterStack", Restack) end end)
                end)
            end
            f.ucStackNp = np
        end
    end
    for _, pos in ipairs(order) do
        local g, p = groups[pos], POSITIONS[pos]
        local cur = 0
        for _, it in ipairs(g.items) do
            it.off = cur
            if it.occupied then cur = cur + it.w + STACK_GAP end
        end
        g.total = math.max(0, cur - STACK_GAP)
        for _, it in ipairs(g.items) do
            local dx = StackX(pos, it.off, it.w, g.total)
            if it.kind == "level" then
                np.level:ClearAllPoints()
                np.level:SetPoint(p[1], np.root, p[2], p[3] + dx, p[4])
            elseif it.kind == "elite" then
                np.elite:ClearAllPoints()
                np.elite:SetPoint(p[1], np.root, p[2], p[3] + dx, p[4])
            elseif it.kind == "class" then
                np.classIcon:ClearAllPoints()
                np.classIcon:SetPoint(p[1], np.root, p[2], p[3] + dx, (pos == "left" or pos == "right") and 0 or p[4])
            end
            if it.sample then
                it.sample:ClearAllPoints()
                it.sample:SetPoint(p[1], np.root, p[2], p[3] + dx, p[4])
            end
            if it.kind == "marker" then
                if it.own then
                    local mf = OwnMarker(np, it.idx, it.gtex)
                    mf:ClearAllPoints()
                    mf:SetPoint(p[1], np.root, p[2], p[3] + dx, p[4])
                    mf:Show()
                    for _, f in ipairs(it.gframes) do HideAlpha(f, true) end
                else
                    if np.markerFrame then np.markerFrame:Hide() end
                    for _, f in ipairs(it.frames) do HideAlpha(f, false) end
                end
            end
            if it.kind == "debuffs" or it.kind == "cc" then
                if it.mirror then
                    np.mirrored = true
                    for _, f in ipairs(it.frames) do HideAlpha(f, true) end
                    ShowMirror(np, it.kind, pos, p, it, dx, g.total)
                else
                    HideMirror(np, it.kind)
                    for _, f in ipairs(it.frames) do HideAlpha(f, false) end
                end
            end
            if it.mirror then
                -- (our own copies are drawn: the game's frames stay where they are)
            elseif it.kind == "cc" then
                local step = it.iw + STACK_GAP
                local shown = {}
                for j, f in ipairs(it.sf) do
                    shown[f] = true
                    if it.vertical then
                        PlaceGameFrame(f, pos, np, dx, ((it.n - 1) / 2 - (j - 1)) * step)
                    else
                        PlaceGameFrame(f, pos, np, StackX(pos, it.off + (j - 1) * step, it.iw, g.total), 0)
                    end
                end
                for _, f in ipairs(it.frames) do
                    if not shown[f] then PlaceGameFrame(f, pos, np, dx, 0) end
                end
            else
                for _, f in ipairs(it.frames) do PlaceGameFrame(f, pos, np, dx, 0) end
            end
        end
    end
end

-- Our own cast bar (the look of the preview sample): drawn from the cast
-- information of the unit, while the game's own bar is made invisible. Where
-- the game hides that information (dungeons) or locks its bar, the game's
-- own bar stays, moved as set.
local function HideGameCast(cb, hide)
    if not cb then return end
    if hide then
        if UC.IsForbidden(cb) then return false end
        cb.ucCastHide = true
        cb.ucRestoreOnHide = false
        if not cb.ucCastOnHide and cb.HookScript then
            -- after a cast the game's bar fades out for a moment: it stays
            -- invisible until it has hidden itself, and only then gets its alpha back
            cb.ucCastOnHide = true
            pcall(cb.HookScript, cb, "OnHide", function(self)
                if self.ucRestoreOnHide then
                    self.ucRestoreOnHide, self.ucCastHide = false, false
                    self.ucCastBusy = true; pcall(self.SetAlpha, self, 1); self.ucCastBusy = false
                end
            end)
        end
        if not cb.ucCastHook and cb.SetAlpha then
            cb.ucCastHook = true
            hooksecurefunc(cb, "SetAlpha", function(self, a)
                if self.ucCastHide and not self.ucCastBusy and a ~= 0 then
                    self.ucCastBusy = true; self:SetAlpha(0); self.ucCastBusy = false
                end
            end)
        end
        cb.ucCastBusy = true; pcall(cb.SetAlpha, cb, 0); cb.ucCastBusy = false
        return true
    elseif cb.ucCastHide then
        cb.ucCastHide = false
        if not UC.IsForbidden(cb) then cb.ucCastBusy = true; pcall(cb.SetAlpha, cb, 1); cb.ucCastBusy = false end
    end
    return true
end

-- Size and look of a cast bar frame: the normal one, or the minimalist one (a thin
-- line, the icon in front of it, no text).
local function SizeCastFrame(cf)
    local mini = M.db.mini
    local inset = mini and 0 or 1
    cf.inset = inset
    cf:SetSize(CastWidth(), mini and MINI_CAST or 11)
    if cf.fill then
        cf.fill:ClearAllPoints()
        cf.fill:SetPoint("TOPLEFT", cf, "TOPLEFT", inset, -inset)
        cf.fill:SetPoint("BOTTOMLEFT", cf, "BOTTOMLEFT", inset, inset)
    end
    if cf.sb then
        cf.sb:ClearAllPoints()
        cf.sb:SetPoint("TOPLEFT", cf, "TOPLEFT", inset, -inset)
        cf.sb:SetPoint("BOTTOMRIGHT", cf, "BOTTOMRIGHT", -inset, inset)
    end
    if cf.icon then
        local sz = mini and 9 or 11
        cf.icon:SetSize(sz, sz)
        cf.icon:ClearAllPoints()
        cf.icon:SetPoint("RIGHT", cf, "LEFT", -2, 0)
    end
    if cf.txt then cf.txt:SetShown(not mini) end
end

local function EnsureCastFrame(np)
    local cf = np.castFrame
    if cf then return cf end
    cf = CreateFrame("Frame", nil, np.top)
    cf:SetFrameLevel(np.top:GetFrameLevel() + 12)
    cf.bg = cf:CreateTexture(nil, "BACKGROUND"); cf.bg:SetAllPoints(); cf.bg:SetColorTexture(0, 0, 0, 0.8)
    cf.fill = cf:CreateTexture(nil, "ARTWORK")
    cf.fill:SetPoint("TOPLEFT", cf, "TOPLEFT", 1, -1); cf.fill:SetPoint("BOTTOMLEFT", cf, "BOTTOMLEFT", 1, 1)
    -- a status bar for the mirror mode: it can be fed with values the game hides
    cf.sb = CreateFrame("StatusBar", nil, cf)
    cf.sb:SetPoint("TOPLEFT", cf, "TOPLEFT", 1, -1); cf.sb:SetPoint("BOTTOMRIGHT", cf, "BOTTOMRIGHT", -1, 1)
    cf.sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    cf.sb:SetStatusBarColor(1, 0.7, 0.1, 1)
    cf.sb:SetMinMaxValues(0, 1); cf.sb:SetValue(0)
    cf.sb:Hide()
    cf.icon = cf:CreateTexture(nil, "ARTWORK")
    cf.icon:SetSize(11, 11); cf.icon:SetPoint("RIGHT", cf, "LEFT", -2, 0)
    -- the text lives on a frame above the status bar, else the bar's fill covers it
    cf.top = CreateFrame("Frame", nil, cf)
    cf.top:SetAllPoints(cf)
    cf.top:SetFrameLevel(cf.sb:GetFrameLevel() + 3)
    cf.txt = cf.top:CreateFontString(nil, "OVERLAY"); cf.txt:SetFont(FONT, 8, "OUTLINE")
    cf.txt:SetTextColor(1, 1, 1)
    cf.txt:SetPoint("CENTER", cf, "CENTER", 0, 0)
    cf:SetScript("OnUpdate", function(self)
        if self.timer then return end -- driven by the game's cast timer
        if self.mirror then
            -- the game's bar stopped being fed: the cast is over
            local np2 = self.np
            if np2 and (not np2.castFedAt or GetTime() - np2.castFedAt > 0.6) then
                np2.castMirror = false
                self:Hide()
            end
            return
        end
        if not self.t0 then return end
        local p = (GetTime() - self.t0) / math.max(0.001, self.t1 - self.t0)
        if p > 1.3 then self:Hide(); return end
        if self.channel then p = 1 - p end
        p = math.max(0, math.min(1, p))
        self.fill:SetWidth(math.max(1, (self:GetWidth() - 2 * (self.inset or 1)) * p))
    end)
    cf:Hide()
    np.castFrame = cf
    return cf
end

local UpdateCast

-- Mirror mode (the game hides the cast information, e.g. in combat in a
-- dungeon): the game's own bar still runs, even when we may not move it. Our
-- bar copies what that bar is told (values, text and icon may be hidden
-- numbers: a bar and a text may show those) and the game's bar is made
-- invisible.
-- (Hooks can never be taken off again: each of the game's bars gets them once, and
-- they work for whichever of our plates uses the bar at that moment.)
local castOwner, castHooked = {}, {} -- the game's cast bar -> our plate / true
local function MirrorHooks(np, cb)
    castOwner[cb] = np
    EnsureCastFrame(np)
    if castHooked[cb] then return end
    castHooked[cb] = true
    local function Owner()
        local o = castOwner[cb]
        return o and o.unit and o.castBar == cb and o or nil
    end
    local function Hook(obj, fn, handler)
        if obj and obj[fn] then
            pcall(hooksecurefunc, obj, fn, function(_, ...)
                local o = Owner()
                if not o then return end
                local cf = o.castFrame
                -- the game's bar is being fed: something is cast right now
                o.castFedAt = GetTime()
                if o.castMirror then
                    pcall(handler, cf, ...)
                elseif not o.castBusy and not cf:IsShown() and cb:IsShown() then
                    o.castBusy = true
                    pcall(UpdateCast, o)
                    o.castBusy = false
                end
            end)
        end
    end
    Hook(cb, "SetValue", function(cf, v) cf.sb:SetValue(v) end)
    Hook(cb, "SetMinMaxValues", function(cf, lo, hi) cf.sb:SetMinMaxValues(lo, hi) end)
    Hook(cb.Text or cb.text, "SetText", function(cf, t) cf.txt:SetText(t) end)
    Hook(cb.Icon or cb.icon, "SetTexture", function(cf, t) cf.icon:SetTexture(t) end)
    local function Changed()
        local o = Owner()
        if o then Later(o, "laterCast", UpdateCast) end
    end
    pcall(function()
        cb:HookScript("OnShow", Changed)
        cb:HookScript("OnHide", Changed)
    end)
end

UpdateCast = function(np)
    local cf = np.castFrame
    local unit = np.unit
    local casting = false -- is something being cast / channelled? (a hidden answer counts)
    local wasActive = np.castActive
    local function GameBar()
        np.castActive, np.castMirror = false, false
        if cf then cf:Hide() end
        local gb = np.castBar
        local fading = false
        if wasActive and gb then pcall(function() fading = gb:IsShown() and true or false end) end
        if fading then
            gb.ucRestoreOnHide = true -- our cast just ended: the game's bar is still fading out
        else
            HideGameCast(gb, false)
        end
        if np.castBg then
            if casting and np.ucCastLow and np.castBar and np.castBgFor == np.castBar and np.castBar:IsShown() then np.castBg:Show() else np.castBg:Hide() end
        end
    end
    if not unit or not np.root or not np.root:IsShown() then return GameBar() end
    local cb = FindCastBar(np)
    local name, tex, s0, e0, notInt, channel
    local readable = false
    local infoOk = false
    if UnitCastingInfo then
        infoOk = pcall(function()
            name, _, tex, s0, e0, _, _, notInt = UnitCastingInfo(unit)
            if not name then
                channel = true
                name, _, tex, s0, e0, _, notInt = UnitChannelInfo(unit)
            end
        end)
        casting = name ~= nil
        readable = name ~= nil and not UC.IsSecret(name) and not UC.IsSecret(s0) and not UC.IsSecret(e0)
                   and type(s0) == "number" and type(e0) == "number"
    end
    -- cast information hidden, but the event told us the spell: its name, icon
    -- and cast time are known
    if not readable and np.evSpell then
        local ev = np.evSpell
        local sname, sicon, stime
        if C_Spell and C_Spell.GetSpellInfo then
            local info = C_Spell.GetSpellInfo(ev.id)
            if type(info) == "table" then sname, sicon, stime = info.name, info.iconID, info.castTime end
        end
        if not sname and GetSpellInfo then
            local n1, _, ic, ct = GetSpellInfo(ev.id)
            sname, sicon, stime = n1, ic, ct
        end
        local dur = (type(stime) == "number" and stime > 0) and stime / 1000 or 3
        if sname and GetTime() < ev.t + dur + 0.3 then
            name, tex, s0, e0, channel, notInt = sname, sicon, ev.t * 1000, (ev.t + dur) * 1000, ev.channel, nil
            readable, casting = true, true
        else
            np.evSpell = nil
        end
    end
    -- Newer clients: a timer object of the cast (hidden times are fine), which
    -- a status bar can follow by itself. Name and icon may be hidden values too.
    if not readable and cb and (UnitCastingDuration or UnitChannelDuration) then
        local dur, isChan
        pcall(function()
            if UnitCastingDuration then dur = UnitCastingDuration(unit) end
            if dur == nil and UnitChannelDuration then dur = UnitChannelDuration(unit); isChan = dur ~= nil end
        end)
        local has = false
        pcall(function() has = dur ~= nil end)
        if has and HideGameCast(cb, true) then
            cf = EnsureCastFrame(np)
            casting = true
            np.castActive, np.castMirror = true, false
            if np.castBg then np.castBg:Hide() end
            SizeCastFrame(cf)
            cf:ClearAllPoints()
            cf:SetPoint("TOPLEFT", np.root, "BOTTOMLEFT", np.ucCastLow and CASTBAR_POS[3] or 0, np.ucCastLow and CASTBAR_POS[4] or -3)
            cf.mirror, cf.timer, cf.np = false, true, np
            cf.fill:Hide(); cf.sb:Show()
            local dir
            if Enum and Enum.StatusBarTimerDirection then
                dir = isChan and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime
            end
            if not pcall(cf.sb.SetTimerDuration, cf.sb, dur, nil, dir) then
                pcall(cf.sb.SetTimerDuration, cf.sb, dur)
            end
            if name ~= nil then pcall(cf.txt.SetText, cf.txt, name) else cf.txt:SetText("") end
            if tex ~= nil then pcall(cf.icon.SetTexture, cf.icon, tex) end
            cf:Show()
            return
        end
    end
    local mirror = false
    if not readable then
        local shown = false
        if cb then pcall(function() shown = cb:IsShown() and true or false end) end
        -- the cast information says nothing is cast: the game's bar may be
        -- "shown" while empty. Only without that information the bar decides.
        if infoOk and not casting then
            -- no cast information at all: the bar counts only while the game keeps feeding it
            shown = shown and np.castFedAt ~= nil and GetTime() - np.castFedAt < 0.5
        end
        if not shown or UC.IsForbidden(cb) then return GameBar() end
        casting = true
        mirror = true
    end
    if not cb or not HideGameCast(cb, true) then return GameBar() end
    cf = EnsureCastFrame(np)
    np.castActive, np.castMirror = true, mirror
    if np.castBg then np.castBg:Hide() end
    SizeCastFrame(cf)
    cf:ClearAllPoints()
    cf:SetPoint("TOPLEFT", np.root, "BOTTOMLEFT", np.ucCastLow and CASTBAR_POS[3] or 0, np.ucCastLow and CASTBAR_POS[4] or -3)
    cf.mirror, cf.np, cf.timer = mirror, np, false
    if mirror then
        MirrorHooks(np, cb)
        cf.fill:Hide(); cf.sb:Show()
        pcall(function()
            cf.sb:SetMinMaxValues(cb:GetMinMaxValues())
            cf.sb:SetValue(cb:GetValue())
        end)
        pcall(function() local t = cb.Text or cb.text; if t then cf.txt:SetText(t:GetText()) end end)
        pcall(function() local i = cb.Icon or cb.icon; if i then cf.icon:SetTexture(i:GetTexture()) end end)
    else
        cf.sb:Hide(); cf.fill:Show()
        cf.t0, cf.t1, cf.channel = s0 / 1000, e0 / 1000, channel
        if UC.IsSecret(notInt) or not notInt then
            cf.fill:SetColorTexture(1, 0.7, 0.1, 1)
        else
            cf.fill:SetColorTexture(0.6, 0.6, 0.6, 1)
        end
        if tex and not UC.IsSecret(tex) then cf.icon:SetTexture(tex) end
        UseFont(cf.txt, name, 8)
        cf.txt:SetText(name)
    end
    cf:Show()
end

PlaceCastBar = function(np)
    local cb = FindCastBar(np)
    if not cb then return end
    if not UC.IsForbidden(cb) then MirrorHooks(np, cb) end
    if UC.IsRestricted(cb) then
        -- the game won't let us move its bar right now (combat): our own copy
        -- of it, below the name, takes over while it runs
        UpdateCast(np)
        return
    end
    if np.ucCastLow then
        cb.ucWidth = CastWidth()
        PlaceGameFrame(cb, "castbar", np, 0, 0)
        -- below the name the bar sits on whatever is behind the plate and can
        -- be barely visible: a dark backing behind it, and the bar itself on top
        pcall(function()
            cb:SetFrameLevel(np.top:GetFrameLevel() + 12)
            local bg = np.castBg
            if not bg then
                bg = CreateFrame("Frame", nil, np.top)
                bg.tex = bg:CreateTexture(nil, "BACKGROUND")
                bg.tex:SetAllPoints()
                bg.tex:SetColorTexture(0, 0, 0, 0.8)
                np.castBg = bg
            end
            np.castBgFor = cb
            bg:SetFrameLevel(np.top:GetFrameLevel() + 11)
            bg:ClearAllPoints()
            bg:SetPoint("TOPLEFT", cb, "TOPLEFT", -1, 1)
            bg:SetPoint("BOTTOMRIGHT", cb, "BOTTOMRIGHT", 1, -1)
            bg:SetShown(cb:IsShown())
        end)
    else
        PlaceGameFrame(cb, "default")
        if np.castBg then np.castBg:Hide() end
    end
    UpdateCast(np)
end

-- The plate goes away or turns friendly: give the game's frames back.
local function ResetLayout(plate, uf)
    if not uf then return end
    HideDefaults(plate, uf, false)
    local left = false
    local function Back(f)
        PlaceGameFrame(f, "default")
        if f.ucPts then
            -- the game doesn't let us move it right now (combat): it no longer follows
            -- our plate, and gets its place back the next time this frame is released
            left, f.ucNp = true, nil
        end
    end
    for _, kind in ipairs({ "debuffs", "marker", "cc" }) do
        -- (only what was found before can have been moved: no new search)
        local known = knownFrames[uf] and knownFrames[uf][kind]
        for _, f in ipairs(known and known.list or {}) do Back(f); HideAlpha(f, false) end
    end
    local cb = knownCastBar[uf]
    if cb then
        Back(cb)
        if cb.ucCastHide then
            cb.ucCastHide = false
            if not UC.IsRestricted(cb) then pcall(cb.SetAlpha, cb, 1) end
        end
    end
    -- the game's own elite badge, hidden while the plate was an enemy's
    for _, v in ipairs(knownElite[uf] or {}) do
        v.ucHidden = false
        v.ucBusy = true; pcall(v.SetAlpha, v, 1); v.ucBusy = false
    end
    styled[uf] = left or nil
end

-- Our own parts of a plate, out of sight and with nothing left of the last enemy.
-- They are kept: the game never frees a frame, so the plate uses them again for
-- the next enemy instead of building new ones each time.
local function PutAway(np)
    np.unit = nil
    np.root:Hide()
    np.root:SetScript("OnUpdate", nil)
    HideMirror(np, "debuffs"); HideMirror(np, "cc")
    if np.markerFrame then np.markerFrame:Hide() end
    if np.castFrame then np.castFrame:Hide() end
    if np.castBg then np.castBg:Hide() end
    for _, f in pairs(np.pv or {}) do f:Hide() end
    np.pvUntil, np.targetSig, np.mirrored, np.placed, np.auraFrames, np.gameElite = nil, nil, nil, nil, nil, nil
    np.castBar, np.castActive, np.castMirror, np.castFedAt, np.castBusy = nil, nil, nil, nil, nil
    np.evSpell, np.evCount, np.evLast = nil, nil, nil
end

local function Refresh(np)
    np.targetSig = nil -- (draw everything anew)
    HideGameElite(np)
    SyncPositions()
    if np.pvUntil then RefreshPreview(np) end
    Layout(np)
    ApplyTarget(np)
    UpdateInfo(np) -- (also lines the icons up)
    UpdateHealth(np)
end

---------------------------------------------------------------------------
-- Nameplates coming and going
---------------------------------------------------------------------------

-- The game's buff / debuff icons must draw on top of our bar and texts, not
-- behind them (our name sits where the icons are).
local function RaiseAuras(plate, np)
    local uf = plate.UnitFrame
    if not uf then return end
    local level = np.top:GetFrameLevel() + 10
    for _, key in ipairs({ "BuffFrame", "AurasFrame", "DebuffFrame", "AuraFrame" }) do
        local f = uf[key]
        if type(f) == "table" and f.SetFrameLevel and not UC.IsRestricted(f) then
            UC.touching = "raising an aura frame"
            pcall(f.SetFrameLevel, f, level)
            UC.touching = nil
        end
    end
end

local function Release(plate, np)
    PutAway(np)
    active[plate] = nil
    ResetLayout(plate, np.uf)
    np.uf = nil
end

local function Add(unit)
    if type(unit) ~= "string" or not unit:find("^nameplate") or not C_NamePlate then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate or UC.IsForbidden(plate) then return end
    local uf, np = plate.UnitFrame, active[plate]
    if not IsEnemy(unit) and not plate.ucForce then
        -- a friendly plate (or one that turned friendly): leave it to the game
        -- (also a unit frame that was an enemy's before and still has something hidden
        -- or moved: the game reuses these, and nothing of ours may stay on a friendly one)
        if np then Release(plate, np) end
        if uf and styled[uf] then ResetLayout(plate, uf) end
        return
    end
    if np and np.uf ~= uf then Release(plate, np) end -- (another unit frame of the game on this plate)
    np = active[plate] or plate.ucNameplate
    if not np then
        np = CreateWidgets(plate)
        np.plate = plate
        plate.ucNameplate = np
        M.built = (M.built or 0) + 1
    end
    active[plate] = np
    np.unit, np.uf = unit, uf
    if uf then styled[uf] = true end
    np.root:Show()
    HideDefaults(plate, uf, true)
    Refresh(np)
    RaiseAuras(plate, np)
end

-- In a big pull (or when you turn around) many plates appear in the same frame.
-- Dressing one costs far more than anything else here, so only as many as fit in
-- ADD_BUDGET ms are done at once; the others follow in the next frames, at least
-- one each. Your target never waits.
local ADD_BUDGET = 2
local waiting, waitingOrder = {}, {} -- unit -> true, units in order
local addFrame, addSpent = 0, 0      -- (what this frame has used so far)
local function TimedAdd(unit)
    local t = debugprofilestop and debugprofilestop() or 0
    Add(unit)
    addSpent = addSpent + ((debugprofilestop and debugprofilestop() or 0) - t)
end
local function Appear(unit)
    if type(unit) ~= "string" then return end
    local now = GetTime() -- (the same for everything within one frame)
    if now ~= addFrame then addFrame, addSpent = now, 0 end
    if (addSpent < ADD_BUDGET and #waitingOrder == 0) or not IsEnemy(unit) or UC.Clean(UnitIsUnit(unit, "target")) then
        waiting[unit] = nil
        TimedAdd(unit)
    elseif not waiting[unit] then
        waiting[unit] = true
        waitingOrder[#waitingOrder + 1] = unit
    end
end
AddWaiting = function(started)
    if #waitingOrder == 0 then return end
    local list, done = waitingOrder, 0
    waitingOrder = {}
    for i = 1, #list do
        local unit = list[i]
        if waiting[unit] then
            if done > 0 and (not started or debugprofilestop() - started >= ADD_BUDGET) then
                waitingOrder[#waitingOrder + 1] = unit
            else
                waiting[unit] = nil
                done = done + 1
                local ok, err = pcall(Add, unit)
                if not ok then geterrorhandler()(err) end
            end
        end
    end
end

local function Remove(unit)
    if type(unit) ~= "string" or not unit:find("^nameplate") or not C_NamePlate then return end
    waiting[unit] = nil
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    local np = plate and active[plate]
    if not np then
        -- the unit may no longer name its plate: find ours by the unit
        for p, n in pairs(active) do
            if n.unit == unit then plate, np = p, n break end
        end
    end
    if plate then plate.ucForce = nil end
    if np then Release(plate, np) end
end

local function ForEach(fn)
    for _, np in pairs(active) do fn(np) end
end

events:SetScript("OnEvent", function(_, event, unit, castGUID, spellID)
    -- The unit events come for every unit (party, raid, target, focus, ...) but our
    -- plates are only ever "nameplateN": skip the rest before looping over the plates.
    -- (UNIT_HEALTH and UNIT_AURA alone fire many times a second in a group.)
    if type(unit) == "string" and event ~= "NAME_PLATE_UNIT_ADDED" and event ~= "NAME_PLATE_UNIT_REMOVED"
       and not UC.IsSecret(unit) and unit:sub(1, 9) ~= "nameplate" then
        return
    end
    if event == "NAME_PLATE_UNIT_ADDED" then
        Appear(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        Remove(unit)
    elseif event == "PLAYER_TARGET_CHANGED" then
        ForEach(ApplyTarget)
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        for _, np in pairs(active) do
            if np.unit and np.unit == unit then UpdateHealth(np) end
        end
    elseif event == "UNIT_LEVEL" or event == "UNIT_NAME_UPDATE" or event == "UNIT_CLASSIFICATION_CHANGED" then
        for _, np in pairs(active) do
            if np.unit and np.unit == unit then UpdateInfo(np) end
        end
    elseif event == "UNIT_FACTION" then
        Appear(unit)
    elseif event:find("^UNIT_SPELLCAST") then
        for _, np in pairs(active) do
            if np.unit and np.unit == unit then
                -- the spell of the cast from the event itself (when the cast
                -- information of the unit is hidden but the spell is not)
                np.evCount = (np.evCount or 0) + 1
                np.evLast = event:gsub("^UNIT_SPELLCAST_", "") .. (UC.IsSecret(spellID) and " (spell hidden)" or " (spell " .. tostring(spellID) .. ")")
                if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
                    local id = UC.Clean(spellID)
                    np.evSpell = type(id) == "number" and { id = id, t = GetTime(), channel = event ~= "UNIT_SPELLCAST_START" } or nil
                elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED"
                       or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
                    np.evSpell = nil
                end
                UpdateCast(np)
            end
        end
    elseif event == "UNIT_AURA" then
        -- the game's aura icons change: our copies (combat) follow a moment later
        if type(unit) == "string" and not UC.IsSecret(unit) then
            for _, np in pairs(active) do
                if np.mirrored and np.unit == unit then
                    -- at once, then at most every 0.2 seconds while more changes come
                    if not np.auraWait then
                        np.auraWait = true
                        Later(np, "laterStack", Restack)
                        C_Timer.After(0.2, function()
                            np.auraWait = nil
                            if np.unit then Later(np, "laterStack", Restack) end
                        end)
                    end
                end
            end
        end
    elseif event == "RAID_TARGET_UPDATE" then
        -- (in the next frames: the game updates its own marker a moment later)
        ForEach(function(np) Later(np, "laterStack", Restack) end)
    elseif event == "UNIT_TARGET" or event == "UNIT_FLAGS" or event == "UNIT_THREAT_SITUATION_UPDATE" or event == "UNIT_THREAT_LIST_UPDATE" then
        for _, np in pairs(active) do
            if np.unit and (np.unit == unit or not unit) then Later(np, "laterTarget", ApplyTarget) end
        end
    end
end)

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Preview of the layout on your target, and a list of the game's plate parts
---------------------------------------------------------------------------

local PREVIEW_TIME = 12

-- sample numbers on the preview icons, as the combat ones show them
local PREVIEW_NUMS = { debuffs = { "9", "14", "6" }, cc = { "5", "8", "3" } }
local PREVIEW_COUNTS = { debuffs = { nil, "2", nil } }

local function PreviewFrame(np, key, size, icons, vertical)
    np.pv = np.pv or {}
    local f = np.pv[key]
    local dressed = key == "debuffs" or key == "cc" -- (the combat look: a border, a countdown, a stack count)
    if not f then
        f = CreateFrame("Frame", nil, np.top)
        f:SetFrameLevel(np.top:GetFrameLevel() + 12)
        f.tex, f.bd, f.num, f.cnt = {}, {}, {}, {}
        for i = 1, #icons do
            if dressed then
                f.bd[i] = f:CreateTexture(nil, "BACKGROUND")
                f.bd[i]:SetColorTexture(0, 0, 0, 1)
            end
            f.tex[i] = f:CreateTexture(nil, "ARTWORK")
            if dressed then
                f.num[i] = f:CreateFontString(nil, "OVERLAY")
                f.cnt[i] = f:CreateFontString(nil, "OVERLAY")
            end
        end
        f.label = f:CreateFontString(nil, "OVERLAY")
        f.label:SetFont(FONT, 8, "OUTLINE")
        np.pv[key] = f
    end
    local n = #icons
    f.nIcons, f.iconSize = n, size
    if vertical then
        f:SetSize(size, size * n + 2 * (n - 1))
    else
        f:SetSize(size * n + 2 * (n - 1), size)
    end
    for i, path in ipairs(icons) do
        f.tex[i]:SetTexture(path)
        f.tex[i]:ClearAllPoints()
        local bd = f.bd[i]
        if bd then
            bd:SetSize(size, size)
            bd:ClearAllPoints()
            if vertical then bd:SetPoint("TOP", f, "TOP", 0, -(i - 1) * (size + 2))
            else bd:SetPoint("LEFT", f, "LEFT", (i - 1) * (size + 2), 0) end
            f.tex[i]:SetPoint("TOPLEFT", bd, "TOPLEFT", 1, -1)
            f.tex[i]:SetPoint("BOTTOMRIGHT", bd, "BOTTOMRIGHT", -1, 1)
            f.tex[i]:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            local fs = math.floor(size * 0.55)
            local num = f.num[i]
            num:SetFont(FONT, fs, "OUTLINE")
            num:ClearAllPoints()
            if key == "debuffs" then num:SetPoint("BOTTOM", bd, "TOP", 0, 1) else num:SetPoint("BOTTOM", bd, "BOTTOM", 0, 0) end
            num:SetText(PREVIEW_NUMS[key][i] or "")
            local cnt = f.cnt[i]
            cnt:SetFont(FONT, 9, "OUTLINE")
            cnt:ClearAllPoints()
            cnt:SetPoint("TOPRIGHT", bd, "TOPRIGHT", 1, 0)
            cnt:SetText(PREVIEW_COUNTS[key] and PREVIEW_COUNTS[key][i] or "")
        else
            f.tex[i]:SetSize(size, size)
            if vertical then
                f.tex[i]:SetPoint("TOP", f, "TOP", 0, -(i - 1) * (size + 2))
            else
                f.tex[i]:SetPoint("LEFT", f, "LEFT", (i - 1) * (size + 2), 0)
            end
        end
    end
    return f
end

RefreshPreview = function(np)
    SyncPositions()
    local items = {
        { "debuffs", MirrorSize("debuffs"), { "Interface\\Icons\\Ability_Gouge", "Interface\\Icons\\Ability_Rogue_Rupture", "Interface\\Icons\\Spell_Shadow_CurseOfSargeras" } },
        { "marker", 20, { "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" } },
        { "cc", MirrorSize("cc"), { "Interface\\Icons\\Ability_Warrior_Charge", "Interface\\Icons\\Spell_Frost_FrostNova", "Interface\\Icons\\Spell_Nature_Polymorph" } },
        { "elite", O("elite") == "hidden" and 0 or ELITE_SIZE, { "Interface\\Tooltips\\EliteNameplateIcon" }, true },
    }
    for _, it in ipairs(items) do
        local key, size, icons = it[1], it[2], it[3]
        local vertical = CcVertical(key, O("cc"))
        local f = PreviewFrame(np, key, math.max(1, size), icons, vertical)
        if it[4] then SetEliteArt(f.tex[1], np, false) end -- the dragon: the game's own picture
        local pos = O(key)
        local shown = pos ~= "hidden" and size > 0
        f:SetShown(shown)
    end
    -- a sample cast bar, where the game's own sits (under the name when the name is below the bar)
    local cf = np.pv.cast
    if not cf then
        cf = CreateFrame("Frame", nil, np.top)
        cf:SetFrameLevel(np.top:GetFrameLevel() + 12)
        cf.bg = cf:CreateTexture(nil, "BACKGROUND"); cf.bg:SetAllPoints(); cf.bg:SetColorTexture(0, 0, 0, 0.7)
        cf.fill = cf:CreateTexture(nil, "ARTWORK"); cf.fill:SetColorTexture(1, 0.7, 0.1, 1)
        cf.fill:SetPoint("TOPLEFT", cf, "TOPLEFT", 1, -1); cf.fill:SetPoint("BOTTOMLEFT", cf, "BOTTOMLEFT", 1, 1)
        cf.icon = cf:CreateTexture(nil, "ARTWORK"); cf.icon:SetTexture("Interface\\Icons\\Spell_Shadow_ShadowBolt")
        cf.icon:SetSize(11, 11); cf.icon:SetPoint("RIGHT", cf, "LEFT", -2, 0)
        cf.txt = cf:CreateFontString(nil, "OVERLAY"); cf.txt:SetFont(FONT, 8, "OUTLINE")
        cf.txt:SetPoint("CENTER", cf, "CENTER", 0, 0); cf.txt:SetText("Shadow Bolt")
        np.pv.cast = cf
    end
    UpdateClassIcon(np)
    SizeCastFrame(cf)
    cf.fill:SetWidth(math.max(1, (CastWidth() - 2 * cf.inset) * 0.6))
    cf:ClearAllPoints()
    cf:SetPoint("TOPLEFT", np.root, "BOTTOMLEFT", np.ucCastLow and CASTBAR_POS[3] or 0, np.ucCastLow and CASTBAR_POS[4] or -3)
    cf:Show()
    Restack(np)
end

-- Shows a sample of every element at its chosen place on your target's plate.
function M:Preview()
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit("target")
    local forced = false
    if plate and not active[plate] and UnitExists("target") then
        -- a friendly target: style its plate like an enemy one while the preview runs
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if type(unit) ~= "string" then
            for i = 1, 40 do
                if UnitIsUnit("nameplate" .. i, "target") then unit = "nameplate" .. i; break end
            end
        end
        if type(unit) == "string" then
            plate.ucForce = true
            Add(unit)
            forced = active[plate] ~= nil
        end
    end
    local np = plate and active[plate]
    if not np then
        if plate then plate.ucForce = nil end
        UC:Print(UC.L.NP_PREVIEW_NONE .. (plate and "" or " (no plate for the target)")
            .. ((plate and not active[plate]) and " (plate not styled: Nameplates off?)" or ""))
        return
    end
    np.pvUntil = GetTime() + PREVIEW_TIME
    local ok, err = pcall(RefreshPreview, np)
    if not ok then np.pvUntil = nil; UC:Print("Preview error: " .. tostring(err)); return end
    local n = 0
    for _, f in pairs(np.pv or {}) do if f:IsShown() then n = n + 1 end end
    UC:Print(string.format("Preview: %d samples on the plate of %s", n, tostring(UnitName("target"))))
    np.pvUntil = GetTime() + PREVIEW_TIME
    self.previewNp = np
    C_Timer.After(PREVIEW_TIME + 0.1, function()
        if np.pvUntil and GetTime() >= np.pvUntil then
            np.pvUntil = nil
            for _, f in pairs(np.pv or {}) do f:Hide() end
            UpdateClassIcon(np)
            Restack(np)
            if plate.ucForce then
                -- the friendly plate goes back to the game
                plate.ucForce = nil
                if np.unit then Add(np.unit) end
            end
        end
    end)
end

-- /uc castinfo: what the cast bar code sees on your target's plate.
function M:PrintCast()
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit("target")
    local np = plate and active[plate]
    if not np then UC:Print("Target an enemy with a nameplate first."); return end
    local function V(x) if UC.IsSecret(x) then return "SECRET" end return tostring(x) end
    local cb = np.castBar
    local shown, alpha, prot = "?", "?", "?"
    if cb then
        pcall(function() shown = tostring(cb:IsShown()); alpha = V(cb:GetAlpha()); prot = tostring(cb:IsProtected()) end)
    end
    UC:Print(string.format("cast bar frame: %s shown=%s alpha=%s protected=%s combatLock=%s",
        cb and "found" or "NOT found", shown, alpha, prot, tostring(InCombatLockdown() and true or false)))
    for _, unit in ipairs({ np.unit or "?", "target" }) do
        local n, ok = nil, pcall(function() n = UnitCastingInfo(unit) end)
        local c = nil
        pcall(function() c = UnitChannelInfo(unit) end)
        UC:Print(string.format("%s: cast=%s channel=%s%s", unit, ok and V(n) or "error", V(c), ""))
    end
    -- what the game's own bar holds, and which newer cast APIs exist
    local parts = {}
    if cb then
        pcall(function()
            local lo, hi = cb:GetMinMaxValues()
            parts[#parts + 1] = "value=" .. V(cb:GetValue()) .. " min/max=" .. V(lo) .. "/" .. V(hi)
        end)
        pcall(function()
            local t = cb.Text or cb.text
            parts[#parts + 1] = "text=" .. (t and V(t:GetText()) or "none")
        end)
        pcall(function() parts[#parts + 1] = "size=" .. string.format("%dx%d", cb:GetWidth() or 0, cb:GetHeight() or 0) end)
    end
    UC:Print("game bar: " .. table.concat(parts, "  "))
    UC:Print(string.format("APIs: UnitCastingDuration=%s UnitChannelDuration=%s  events seen on this plate=%s last=%s",
        tostring(UnitCastingDuration ~= nil), tostring(UnitChannelDuration ~= nil),
        tostring(np.evCount or 0), tostring(np.evLast or "none")))
    UC:Print(string.format("event spell=%s fedAgo=%s mode: active=%s mirror=%s ourBarShown=%s",
        np.evSpell and tostring(np.evSpell.id) or "none",
        np.castFedAt and string.format("%.1fs", GetTime() - np.castFedAt) or "never",
        tostring(np.castActive), tostring(np.castMirror),
        tostring(np.castFrame and np.castFrame:IsShown() or false)))
end

-- /uc plateparts: the frames of your target's plate (to find the game's own icons).
-- /uc ccinfo: what the client offers for crowd control, and what the target's crowd control row does
function M:PrintCC()
    local function Q(fn) local ok, v = pcall(fn); if not ok then return "error " .. tostring(v):gsub("^.*:%d+: ", "") end
        if UC.IsSecret(v) then return "hidden" end return tostring(v) end
    local names = {}
    if C_LossOfControl then
        for k, v in pairs(C_LossOfControl) do if type(v) == "function" then names[#names + 1] = k end end
        table.sort(names)
    end
    UC:Print("C_LossOfControl: " .. (#names > 0 and table.concat(names, ", ") or "missing"))
    UC:Print("crowd control filter known: " .. tostring(UC.ccFilterOk) .. (UC.ccFilterError and (" (" .. UC.ccFilterError .. ")") or ""))
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit("target")
    local np = plate and plate.ucNameplate
    if not np then UC:Print("Target an enemy with a nameplate and a crowd control effect first."); return end
    -- how many auras each filter finds on the target (to see which one isolates crowd control)
    local counts = {}
    for _, f in ipairs({ "HARMFUL", "HARMFUL|PLAYER", "HARMFUL|INCLUDE_NAME_PLATE_ONLY", "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY",
                         "HARMFUL|CROWD_CONTROL", "HARMFUL|PLAYER|CROWD_CONTROL", "CROWD_CONTROL" }) do
        counts[#counts + 1] = f .. "=" .. Q(function()
            local ids = C_UnitAuras.GetUnitAuraInstanceIDs("target", f)
            if type(ids) ~= "table" then return type(ids) end
            return #ids end)
    end
    UC:Print("auras per filter: " .. table.concat(counts, "; "))
    -- the aura functions the game's own aura frames have
    for _, key in ipairs({ "AurasFrame", "DebuffListFrame", "CrowdControlListFrame" }) do
        pcall(function()
            local uf = plate.UnitFrame
            local f = key == "AurasFrame" and uf.AurasFrame or (uf.AurasFrame and uf.AurasFrame[key])
            if type(f) ~= "table" then UC:Print(key .. ": not found"); return end
            local names, seen = {}, {}
            local function Add(t)
                if type(t) ~= "table" then return end
                for k, v in pairs(t) do
                    if type(k) == "string" and type(v) == "function" and not seen[k]
                       and (k:find("Aura") or k:find("Group") or k:find("Filter") or k:find("Sort")) then
                        seen[k] = true; names[#names + 1] = k
                    end
                end
            end
            Add(f)
            local mt = getmetatable(f)
            if mt then Add(mt.__index) end
            table.sort(names)
            UC:Print(key .. " (" .. tostring(f.GetObjectType and f:GetObjectType()) .. "): " .. (#names > 0 and table.concat(names, ", ") or "no aura functions"))
        end)
    end
    -- anything the game keeps about its own filter
    pcall(function()
        local found = {}
        local function Look(t, label, depth)
            if type(t) ~= "table" or depth > 2 or UC.IsForbidden(t) then return end
            for k, v in pairs(t) do
                if type(k) == "string" and type(v) == "string" and not UC.IsSecret(v) and (k:lower():find("filter") or v:find("HARMFUL") or v:find("HELPFUL")) then
                    found[#found + 1] = label .. "." .. k .. "=" .. v
                elseif type(k) == "string" and type(v) == "table" and v.GetObjectType and depth < 2 and not k:find("Parent") then
                    Look(v, label .. "." .. k, depth + 1)
                end
            end
        end
        Look(plate.UnitFrame and plate.UnitFrame.AurasFrame, "AurasFrame", 0)
        UC:Print("game filter fields: " .. (#found > 0 and table.concat(found, "; ") or "none found"))
    end)
    UC:Print("game container (cc): " .. tostring(np.nativeStates and np.nativeStates.cc or "not used"))
    local it = np.mi and np.mi.cc
    UC:Print("our crowd control icons: " .. tostring(it and #it or 0) .. ", shown: " .. Q(function()
        local c = 0; for _, f in ipairs(it or {}) do if f:IsShown() then c = c + 1 end end; return c end))
    local first = it and it[1]
    UC:Print("copy: " .. tostring(first and first.cdInfo or "nothing tried"))
    UC:Print("loss of control, count: " .. Q(function() return C_LossOfControl.GetActiveLossOfControlDataCountByUnit("target") end))
    UC:Print("loss of control, item 1: " .. Q(function()
        local d = C_LossOfControl.GetActiveLossOfControlDataByUnit("target", 1)
        if type(d) ~= "table" then return type(d) end
        if UC.IsSecret(d) then return "table hidden" end
        local f = {}; for k, v in pairs(d) do f[#f + 1] = k .. "=" .. (UC.IsSecret(v) and "hidden" or tostring(v)) end
        table.sort(f); return table.concat(f, ", ") end))
end

function M:PrintParts(full) -- short by default; "all" adds the long lists
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit("target")
    local uf = plate and plate.UnitFrame
    if not uf then UC:Print("Target an enemy with a nameplate first."); return end
    local out = {}
    pcall(function()
        for k, v in pairs(uf) do
            if type(k) == "string" and type(v) == "table" and v.GetObjectType then
                local w, h = v.GetSize and v:GetSize()
                local ok, line = pcall(string.format, "%s[%s %dx%d%s]", k, v:GetObjectType(), w or 0, h or 0,
                    (v.IsShown and v:IsShown()) and "" or " hidden")
                -- in combat some values are hidden: such a line can't be printed or sorted
                if ok and type(line) == "string" and not UC.IsSecret(line) then out[#out + 1] = line end
            end
        end
    end)
    pcall(table.sort, out)
    -- which frames the layout found, and whether the game lets us move them (combat lock)
    local function Report(label, entries)
        local names = {}
        for _, e in ipairs(entries) do
            local prot, anch, forb, kids, w, h
            pcall(function() prot = e.f:IsProtected() end)
            pcall(function() anch = e.f.IsAnchoringRestricted and e.f:IsAnchoringRestricted() end)
            forb = UC.IsForbidden(e.f)
            pcall(function() kids = select("#", e.f:GetChildren()); w, h = e.f:GetSize() end)
            names[#names + 1] = e.key .. (prot and "(protected)" or "") .. (anch and "(anchor-locked)" or "")
                .. (forb and "(forbidden)" or "") .. (e.f:IsShown() and "" or "(hidden)")
                .. (select(2, pcall(string.format, "[%s children, %dx%d]", tostring(kids), w or 0, h or 0)) or "")
        end
        UC:Print(label .. ": " .. (#names > 0 and table.concat(names, ", ") or "none found"))
    end
    -- what is inside the aura / crowd control containers (to find e.g. the pet's crowd control)
    if full then pcall(function()
        for k, v in pairs(uf) do
            local lk = type(k) == "string" and k:lower()
            if lk and type(v) == "table" and v.GetObjectType and v:GetObjectType() ~= "Texture" and v:GetObjectType() ~= "FontString"
               and (lk:find("aura", 1, true) or lk:find("buff", 1, true) or lk:find("crowd", 1, true) or lk:find("loss", 1, true)
                    or lk:find("pet", 1, true) or lk:find("cc", 1, true)) then
                local inner = {}
                for k2, v2 in pairs(v) do
                    if type(k2) == "string" and type(v2) == "table" and v2.GetObjectType and v2.IsShown then
                        inner[#inner + 1] = k2 .. (v2:IsShown() and "" or "(hidden)")
                    end
                end
                table.sort(inner)
                if #inner > 0 then UC:Print(k .. " contains: " .. table.concat(inner, ", ")) end
            end
        end
    end) end
    UC:Print("In combat lock: " .. tostring(InCombatLockdown() and true or false))
    pcall(function()
        local np = plate.ucNameplate
        local d = #HarvestItems(Frames(AuraEntries(uf)), false)
        local c = #HarvestItems(Frames(CCEntries(uf)), true)
        UC:Print(string.format("Icons found inside the game's frames: %d debuffs, %d crowd control; own copies drawn: %s",
            d, c, tostring(np and np.mirrored and true or false)))
    end)
    -- what the first debuff icon is made of (to find its cooldown)
    local okd, errd = pcall(function()
        local first = HarvestItems(Frames(AuraEntries(uf)), false)[1]
        if not first then UC:Print("No debuff icon found to look at."); return end
        local function Describe(label, obj)
            local keys = {}
            for k, v in pairs(obj) do
                if type(k) == "string" then
                    local t = type(v)
                    if t == "table" and v.GetObjectType then t = v:GetObjectType() end
                    keys[#keys + 1] = k .. ":" .. t
                end
            end
            table.sort(keys)
            UC:Print(label .. ": " .. table.concat(keys, ", "))
        end
        if full then pcall(Describe, "Debuff icon", first) end
        pcall(function()
            local np2 = plate.ucNameplate
            local own = np2 and np2.mi and np2.mi.debuffs and np2.mi.debuffs[1]
            UC:Print("  game container: debuffs " .. tostring(np2 and np2.nativeStates and np2.nativeStates.debuffs or "not used") .. ", cc " .. tostring(np2 and np2.nativeStates and np2.nativeStates.cc or "not used") .. "; copy: " .. tostring(own and own.cdInfo or "nothing tried yet"))
        end)
        UC:Print(string.format("  spellID %s, layoutIndex %s, aura seen from the game: %s",
            UC.IsSecret(first.spellID) and "hidden" or tostring(first.spellID),
            UC.IsSecret(first.layoutIndex) and "hidden" or tostring(first.layoutIndex),
            tostring(type(first.ucAura) == "table")))
        if type(first.ucAura) == "table" and not UC.IsSecret(first.ucAura) then
            pcall(function()
                local f = {}
                for k, v in pairs(first.ucAura) do
                    if type(k) == "string" then f[#f + 1] = k .. (UC.IsSecret(v) and "(hidden)" or "") end
                end
                table.sort(f)
                UC:Print("  aura fields: " .. table.concat(f, ", "))
            end)
        end
        local scd = first.Cooldown or first.cooldown
        if scd then
            local ok, a, b = pcall(scd.GetCooldownTimes, scd)
            UC:Print(string.format("  cooldown frame times: %s / %s (%s)", UC.IsSecret(a) and "hidden" or tostring(a),
                UC.IsSecret(b) and "hidden" or tostring(b), ok and "ok" or "error"))
        else
            UC:Print("  no cooldown frame found on it")
        end
        UC:Print("  auraInstanceID: " .. (first.auraInstanceID ~= nil and "yes" or "no")
            .. ", GetAuraDuration: " .. ((C_UnitAuras and C_UnitAuras.GetAuraDuration) and "yes" or "no"))
        if full then pcall(function()
            local af = Frames(AuraEntries(uf))[1]
            if af then
                local names = {}
                for k, v in pairs(af) do
                    if type(k) == "string" and type(v) == "table" and v.GetObjectType and v:GetObjectType() ~= "Texture"
                       and v:GetObjectType() ~= "FontString" then
                        names[#names + 1] = string.format("%s[%s children]", k, tostring(select("#", v:GetChildren())))
                    end
                end
                table.sort(names)
                UC:Print("Inside the aura frame: " .. table.concat(names, ", "))
            end
        end) end
    end)
    if not okd then UC:Print("(diagnostics error: " .. tostring(errd) .. ")") end
    Report("Debuff frames", AuraEntries(uf))
    Report("Marker frames", MarkerEntries(uf))
    Report("Crowd control frames", CCEntries(uf))
    if not full then return end
    local line = ""
    for _, part in ipairs(out) do
        if #line + #part > 200 then UC:Print(line); line = "" end
        line = line .. part .. ", "
    end
    if line ~= "" then UC:Print(line) end
end

-- /uc levelcolor: what the level colour is made of for your target's plate.
function M:PrintLevelInfo()
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit("target")
    local np = plate and active[plate]
    local function C(r, g, b) return r and string.format("%.2f/%.2f/%.2f", r, g, b) or "none" end
    local level = UC.Clean(UnitLevel("target"))
    UC:Print(string.format("player level %s, target level %s, plate: %s", tostring(UC.Clean(UnitLevel("player"))),
        tostring(level), np and "found" or "none (target an enemy with a nameplate)"))
    if np then UC:Print("game's own level text colour: " .. C(GameLevelColor(np))) end
    for _, name in ipairs({ "GetCreatureDifficultyColor", "GetQuestDifficultyColor" }) do
        local fn = _G[name]
        local ok, c = false, nil
        if fn and level then ok, c = pcall(fn, level) end
        UC:Print(string.format("%s: %s", name, (ok and type(c) == "table") and C(c.r, c.g, c.b) or tostring(c or "missing")))
    end
    UC:Print("our own formula: " .. C(LevelColor(level)))
end

function M:Enable()
    -- the tag state of an enemy can change without any event: look again twice a second
    local sinceCheck = 0
    events:SetScript("OnUpdate", function(_, elapsed)
        sinceCheck = sinceCheck + elapsed
        if sinceCheck < 0.5 then return end
        sinceCheck = 0
        -- is the crowd control filter known to this client? (can only be asked out of combat)
        if UC.ccFilterOk == nil and not InCombatLockdown() then
            NativeFilterOk("cc")
            if UC.ccFilterOk ~= nil then for _, np in pairs(active) do Later(np, "laterStack", Restack) end end
        end
        for _, np in pairs(active) do
            -- a container left behind by a plate that is not shown
            if np.nc and not np.root:IsVisible() then HideNative(np) end
            if np.unit then
                local t = IsTapped(np)
                local n = (not t) and IsNeutral(np.unit)
                if t ~= np.tapped or n ~= np.neutral then ApplyTarget(np) end
                -- our own copies of the debuff / crowd control icons (combat): keep them up to date
                if np.mirrored or MirrorDue(np) then Later(np, "laterStack", Restack) end
                -- the game re-anchors its icons by itself now and then (mostly in combat): put them back
                if np.placed then
                    for f in pairs(np.placed) do
                        if f.ucPos and f.ucNp == np and f.ucPut then f:ucPut() end
                    end
                end
            end
        end
    end)
    if self.db.width == 140 then self.db.width = 120 end -- old default, now smaller
    FixCentred(self.db)
    events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
    events:RegisterEvent("PLAYER_TARGET_CHANGED")
    events:RegisterEvent("UNIT_HEALTH")
    events:RegisterEvent("UNIT_MAXHEALTH")
    events:RegisterEvent("UNIT_LEVEL")
    events:RegisterEvent("UNIT_NAME_UPDATE")
    events:RegisterEvent("UNIT_CLASSIFICATION_CHANGED")
    events:RegisterEvent("UNIT_FACTION")
    events:RegisterEvent("RAID_TARGET_UPDATE")
    events:RegisterEvent("UNIT_AURA")
    for _, ev in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
                          "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
                          "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" }) do
        events:RegisterEvent(ev)
    end
    events:RegisterEvent("UNIT_TARGET")
    events:RegisterEvent("UNIT_FLAGS")
    events:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
    events:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
    -- plates that already exist
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
            Appear(plate.namePlateUnitToken)
        end
    end
end

function M:Disable()
    events:UnregisterAllEvents()
    events:SetScript("OnUpdate", nil)
    wipe(waiting); wipe(waitingOrder)
    for plate, np in pairs(active) do Release(plate, np) end
end

-- After a setting changed (style, colour, size, texts, ...).
function M:ApplySettings()
    ForEach(function(np) Forget(np.uf) end) -- (look everything up anew)
    ForEach(Refresh)
end

-- /uc debufffilter <filter | reset>: which auras the debuff row shows in combat (tried live)
function M:SetDebuffFilter(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then
        UC:Print("Debuff row filter: " .. NativeFilter("debuffs") .. "  (/uc debufffilter reset to go back to " .. NATIVE_FILTERS.debuffs .. ")")
        return
    end
    M.db.debuffFilter = (text ~= "reset") and text or nil
    ForEach(function(np) HideNative(np); np.nc = nil end)
    ForEach(Refresh)
    UC:Print("Debuff row filter now: " .. NativeFilter("debuffs"))
end

UC.perfFrames["nameplates"] = events
UC.perfFrames["nameplate queue"] = laterFrame
UC.perfStats[#UC.perfStats + 1] = function()
    local n = 0
    for _ in pairs(active) do n = n + 1 end
    return string.format("nameplates: %d styled now, %d built since login, %d waiting", n, M.built or 0, #waitingOrder)
end

UC:RegisterModule("Nameplates", M)
