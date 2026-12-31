-- Ultimate Combat - Spell Alerts
-- Glowing animated crescents to the left, right and above your character while
-- an ability is ready, like the game's own spell activation overlays.
--
-- Who does what
--   * This file shows and animates the alerts. It has the art, the settings and
--     their defaults.
--   * The class modules only name their abilities and say when one is ready.
--     Nothing here works out by itself whether an ability is ready.
--
-- Interface for class modules (UC.spellAlertAPI is its version, nil on older cores)
--   UC:RegisterSpellAlerts("WARRIOR", {       -- once, while the class module loads
--       abilities = {                         -- in order of importance
--           { key = "overpower", spellID = 7384 },
--           { key = "execute",   spellID = 5308 },
--       },
--   })
--   UC:SetSpellAlert("WARRIOR", "overpower", active)
--     active: true / false, or a hidden (secret) boolean from the game
--   Optional, only for a class with art of its own, beside abilities:
--     styles = { key = { label, order, side = {...}, top = {...} } }
--       instead of STYLES below (same fields; looks is optional)
--
-- The player picks one ability (or none) for each of the three places.
--
-- Hidden values
-- In combat "active" can be hidden from addons: it can't be compared, tested or
-- printed, only handed back to the game. Such an alert keeps its frames shown and
-- animated, and the game makes them visible or not (SetAlphaFromBoolean). That
-- works per ability, so every ability has frames of its own.

local _, UC = ...

UC.spellAlertAPI = 1

local FADE_TIME = 0.2   -- seconds
local SIDE_W, SIDE_H = 128, 256 -- size of a side piece at 100%
local TOP_W, TOP_H = 256, 128   -- size of the top piece at 100%

-- The art. A sheet holds the frames of one piece, left to right, then top to
-- bottom; side is the left piece (mirrored for the right). label: translation key.
-- With "auto" the style whose key is your faction is used.
-- Every style exists in several looks: side and top are the first one, looks has
-- the others (look key -> side and top, in a folder of that name).
local ART = UC.MEDIA .. "SpellAlerts\\"
local function Side(file) return { texture = ART .. file, columns = 4, rows = 2, frames = 8, duration = 0.8 } end
local function Top(file) return { texture = ART .. file, columns = 2, rows = 4, frames = 8, duration = 0.8 } end
local LOOKS = {
    { key = "full", label = "SA_LOOK_FULL" },
    { key = "blade", label = "SA_LOOK_BLADE", folder = "Blade\\" },
    { key = "flare", label = "SA_LOOK_FLARE", folder = "Flare\\" },
    { key = "light", label = "SA_LOOK_LIGHT", folder = "Light\\" },
}
local function Style(name, order, label, class)
    local style = { label = label, class = class, order = order,
                    side = Side(name .. "_Side"), top = Top(name .. "_Top"), looks = {} }
    for _, look in ipairs(LOOKS) do
        if look.folder then
            style.looks[look.key] = { side = Side(look.folder .. name .. "_Side"),
                                      top = Top(look.folder .. name .. "_Top") }
        end
    end
    return style
end
local STYLES = {
    horde = Style("Horde", 1, "SA_COLOR_HORDE"),
    alliance = Style("Alliance", 2, "SA_COLOR_ALLIANCE"),
}
-- and one in the colour of each class, called like the class in the game
for _, name in ipairs({ "Druid", "Hunter", "Mage", "Paladin", "Priest", "Rogue", "Shaman", "Warlock", "Warrior" }) do
    STYLES[name:lower()] = Style(name, 10, "SA_COLOR_" .. name:upper(), name:upper())
end

local SLOTS = { "top", "left", "right" }
local NONE = "none" -- a place left empty

local M = {
    SLOTS = SLOTS,
    NONE = NONE,
    LOOKS = LOOKS,
    OFFSET_MAX = 400,
    DISTANCE_MAX = 400,
    defaults = {
        enabled = false,
        size = 1,
        opacity = 1,
        distance = 110,      -- from the centre to the inner edge of the pieces
        combatOnly = false,
        style = "auto",      -- key of a style; "auto" = your faction
        look = "full",       -- key of a look
        point = { "CENTER", "CENTER", 0, 0 },
        slots = {},          -- class -> { top, left, right = ability key or NONE }
    },
}

local registry = {}     -- class token -> { class, list, byKey, styles, styleByKey }
local pieces = {}       -- every piece made so far, of all abilities
local root              -- holds everything: the user's opacity, the place on screen
local clock = 0         -- runs while anything is shown, so all pieces move in step
local inCombat = false
local unlocked = false

---------------------------------------------------------------------------
-- What the class module registered, and the settings that go with it
---------------------------------------------------------------------------

local function MySet() return UC.playerClass and registry[UC.playerClass] end

-- What can be shown: your class's abilities, or without any the sample, so the
-- look can be tested before (or without) a class module that has alerts. The
-- sample is never ready, so it only shows while testing or moving.
local SAMPLE = "SAMPLE"
local function ShownSet()
    local set = MySet()
    if set and #set.list > 0 then return set end
    return registry[SAMPLE]
end

-- The key of the ability a place shows (one that isn't registered never matches).
local function SlotKey(set, slot)
    if set.class == SAMPLE then return "sample" end
    local slots = M.db.slots[set.class]
    return slots and slots[slot] or NONE
end

-- One sheet of a style, with what is missing filled in; nil if it can't be used.
local function ReadArt(art)
    if type(art) ~= "table" or not art.texture then return nil end
    local columns, rows = tonumber(art.columns) or 1, tonumber(art.rows) or 1
    if columns < 1 or rows < 1 then return nil end
    local frames = tonumber(art.frames) or columns * rows
    local duration = tonumber(art.duration) or 0.8
    return {
        texture = art.texture, columns = columns, rows = rows,
        frames = math.max(1, math.min(frames, columns * rows)),
        duration = duration > 0 and duration or 0.8,
    }
end

-- The style in use: the one picked, else the one of your faction, else the first.
local function CurrentStyle(set)
    local style = set.styleByKey[M.db.style]
    if style then return style end
    local faction = UnitFactionGroup and UC.Clean((UnitFactionGroup("player")))
    return type(faction) == "string" and set.styleByKey[faction:lower()] or set.styles[1]
end

local function ArtFor(set, slot)
    local style = CurrentStyle(set)
    if not style then return nil end
    local art = style.looks[M.db.look] or style
    if slot == "top" then return art.top end
    return art.side
end

-- For the settings page: the abilities of the class you play, and the styles.
function M:Abilities()
    local set = MySet()
    return set and set.list or {}
end

function M:Styles()
    return ShownSet().styles
end

-- A style's name in the player's language. A class style is named by its colour,
-- like "Yellow (Rogue)". (%s in the label is the class name, which the game has.)
function M.StyleName(style)
    local label, class = UC.L[style.label], style.class
    if not class then return label end
    local names = LOCALIZED_CLASS_NAMES_MALE
    local name = names and names[class] or class:sub(1, 1) .. class:sub(2):lower()
    return (label:gsub("%%s", function() return name end))
end

-- The ability picked for a place ("top", "left", "right"), or nil.
function M:GetSlot(slot)
    local set = MySet()
    return set and set.byKey[SlotKey(set, slot)]
end

function M:SetSlot(slot, key)
    local slots = self.db.slots[UC.playerClass]
    if not slots then return end
    slots[slot] = key
    self:ApplySettings()
end

---------------------------------------------------------------------------
-- Frames (made when first needed)
--   root (opacity) > gate, one per ability (hidden values) > piece (fade)
-- None of them takes the mouse, except the root while it is being moved.
---------------------------------------------------------------------------

local OnUpdate

local function EnsureRoot()
    if root then return end
    root = CreateFrame("Frame", "UltimateCombatSpellAlerts", UIParent)
    root:SetSize(160, 80) -- (the handle in move mode: the pieces are around it)
    root:SetFrameStrata("LOW")
    root:SetAlpha(M.db.opacity)
    root:Hide()
    UC:MakeMovable(root, M.db, function() return M.moving end)
    root:HookScript("OnDragStop", function() if UC.RefreshSettings then UC:RefreshSettings() end end)
    UC:AddMoverBackground(root)
    root:SetScript("OnUpdate", function(_, dt) OnUpdate(dt) end)
    UC.perfFrames["spell alerts"] = root
end

local function LayoutPiece(p)
    local db = M.db
    p:ClearAllPoints()
    if p.slot == "top" then
        p:SetSize(TOP_W * db.size, TOP_H * db.size)
        p:SetPoint("BOTTOM", root, "CENTER", 0, db.distance)
    else
        p:SetSize(SIDE_W * db.size, SIDE_H * db.size)
        if p.slot == "left" then
            p:SetPoint("RIGHT", root, "CENTER", -db.distance, 0)
        else
            p:SetPoint("LEFT", root, "CENTER", db.distance, 0)
        end
    end
end

local function EnsurePiece(a, slot)
    local p = a.pieces[slot]
    if p then return p end
    p = CreateFrame("Frame", nil, a.gate)
    p:Hide()
    p.slot = slot
    p.alpha, p.target, p.visible = 0, 0, false
    p.tex = p:CreateTexture(nil, "ARTWORK")
    p.tex:SetAllPoints()
    a.pieces[slot] = p
    pieces[#pieces + 1] = p
    LayoutPiece(p)
    return p
end

-- Shows the picture of the sheet that is due now. The texture coordinates are
-- set by hand instead of with a FlipBook animation: that one sets them itself,
-- and nothing says that it keeps the mirroring the right side needs.
local function DrawFrame(p)
    local art = p.art
    local index = math.floor((clock % art.duration) / art.duration * art.frames)
    if index >= art.frames then index = art.frames - 1 end
    if p.index == index then return end
    p.index = index
    local column, row = index % art.columns, math.floor(index / art.columns)
    local l, r = column / art.columns, (column + 1) / art.columns
    if p.slot == "right" then l, r = r, l end -- the art is the left piece
    p.tex:SetTexCoord(l, r, row / art.rows, (row + 1) / art.rows)
end

local function HidePiece(p)
    p.alpha, p.target, p.visible = 0, 0, false
    p:Hide()
end

-- Turns a piece on or off, fading unless instant.
local function SetPiece(a, slot, art, instant)
    local p = a.pieces[slot]
    if not art then
        if not (p and p.visible) then return end
        if instant then HidePiece(p) else p.target = 0 end
        return
    end
    p = p or EnsurePiece(a, slot)
    if p.art ~= art then
        p.art, p.index = art, nil
        p.tex:SetTexture(art.texture)
    end
    p.target = 1
    if instant then p.alpha = 1 end
    p:SetAlpha(p.alpha)
    DrawFrame(p)
    if not p.visible then
        p.visible = true
        p:Show()
    end
end

-- Hands a hidden value to the game, which shows or hides the ability's pieces.
local function ApplyHidden(a)
    if a.gate.SetAlphaFromBoolean then
        a.gate:SetAlphaFromBoolean(a.value, 1, 0)
    else
        a.gate:SetAlpha(0)
    end
end

---------------------------------------------------------------------------
-- What is shown
---------------------------------------------------------------------------

-- Testing or moving: every place shows its ability, whether it is ready or not.
-- Never in combat.
local function Previewing()
    return (M.testing or unlocked) and not inCombat
end

local function UpdateRoot()
    if not root then return end
    local show = M.enabled and unlocked and not inCombat
    for _, p in ipairs(pieces) do
        if p.visible then show = true break end
    end
    if show and not root:IsShown() then clock = 0 end
    root:SetShown(show and true or false)
end

local function Update()
    if not M.enabled then return end
    local set = ShownSet()
    local preview = Previewing()
    local paused = M.db.combatOnly and not inCombat
    for _, a in ipairs(set.list) do
        local used = false
        for _, slot in ipairs(SLOTS) do
            if SlotKey(set, slot) == a.key then used = true end
        end
        local hidden, on = false, false
        if not used then      -- (stays off)
        elseif preview then on = true
        elseif paused then    -- (stays off)
        elseif a.hidden then hidden = true
        else on = a.on end

        if (hidden or on) and not a.gate then
            EnsureRoot()
            a.gate = CreateFrame("Frame", nil, root)
            a.gate:SetAllPoints()
        end
        if hidden then ApplyHidden(a) elseif a.shownHidden then a.gate:SetAlpha(1) end

        -- Fading only between readable values: after a hidden one nobody knows
        -- whether the alert was visible, and a fade could make it flash up.
        local instant = hidden or a.shownHidden
        for _, slot in ipairs(SLOTS) do
            local art = (hidden or on) and SlotKey(set, slot) == a.key and ArtFor(set, slot) or nil
            SetPiece(a, slot, art, instant)
        end
        a.shownHidden = hidden
    end
    UpdateRoot()
end

OnUpdate = function(dt)
    clock = clock + dt
    local gone = false
    for _, p in ipairs(pieces) do
        if p.visible then
            if p.alpha ~= p.target then
                local step = dt / FADE_TIME
                if p.alpha < p.target then p.alpha = math.min(p.target, p.alpha + step)
                else p.alpha = math.max(p.target, p.alpha - step) end
                p:SetAlpha(p.alpha)
            end
            if p.alpha == 0 and p.target == 0 then
                HidePiece(p)
                gone = true
            else
                DrawFrame(p)
            end
        end
    end
    if gone then UpdateRoot() end
end

local function HideAll()
    for _, p in ipairs(pieces) do HidePiece(p) end
    for _, set in pairs(registry) do
        for _, a in ipairs(set.list) do
            if a.shownHidden then a.gate:SetAlpha(1) end
            a.shownHidden = false
        end
    end
    if root then root:Hide() end
end

-- After testing, moving or combat started or ended.
local function UpdateMode()
    if not M.enabled then return end
    if unlocked and not inCombat then EnsureRoot() end
    if root then UC:ApplyLock(root, not unlocked or inCombat) end
    Update()
end

---------------------------------------------------------------------------
-- Interface for the class modules
---------------------------------------------------------------------------

local function NewSet(class, styles)
    local set = { class = class, list = {}, byKey = {}, styles = {}, styleByKey = {} }
    for key, st in pairs(styles) do
        if type(st) == "table" then
            local style = { key = key, label = st.label or tostring(key), class = st.class, order = tonumber(st.order) or 50,
                            side = ReadArt(st.side), top = ReadArt(st.top), looks = {} }
            for look, art in pairs(type(st.looks) == "table" and st.looks or {}) do
                if type(art) == "table" then
                    style.looks[look] = { side = ReadArt(art.side), top = ReadArt(art.top) }
                end
            end
            set.styles[#set.styles + 1] = style
            set.styleByKey[key] = style
        end
    end
    table.sort(set.styles, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return tostring(a.key) < tostring(b.key)
    end)
    return set
end

registry[SAMPLE] = NewSet(SAMPLE, STYLES)
registry[SAMPLE].list[1] = {
    key = "sample", pieces = {}, on = false, hidden = false, shownHidden = false,
}

function UC:RegisterSpellAlerts(class, info)
    if type(class) ~= "string" or class == SAMPLE or type(info) ~= "table" then return end
    local old = registry[class]
    HideAll()
    local set = NewSet(class, type(info.styles) == "table" and info.styles or STYLES)
    for _, ab in ipairs(type(info.abilities) == "table" and info.abilities or {}) do
        if type(ab) == "table" and type(ab.key) == "string" and not set.byKey[ab.key] then
            local a = {
                key = ab.key,
                -- (anything else would make the game's spell functions fail on the settings page)
                spellID = type(ab.spellID) == "number" and ab.spellID or nil,
                name = type(ab.name) == "string" and ab.name or nil,
                pieces = {}, on = false, hidden = false, shownHidden = false,
            }
            local before = old and old.byKey[ab.key]
            if before then a.on, a.hidden, a.value = before.on, before.hidden, before.value end
            set.list[#set.list + 1] = a
            set.byKey[a.key] = a
        end
    end
    registry[class] = set

    -- The most important ability at both sides, the second above. These become
    -- part of the module's own defaults, so they are filled in at login, in new
    -- profiles and after a reset like every other setting.
    if #set.list > 0 then
        local first, second = set.list[1].key, set.list[2] and set.list[2].key or NONE
        M.defaults.slots[class] = { left = first, right = first, top = second }
    end
    if M.db then UC.CopyDefaults(M.defaults, M.db) end
    UpdateMode()
end

-- active may be a hidden value: IsSecret comes before anything else is done with it.
function UC:SetSpellAlert(class, key, active)
    local set = registry[class]
    local a = set and set.byKey[key]
    if not a then return end
    if UC.IsSecret(active) then
        local before = a.hidden
        a.hidden, a.on, a.value = true, false, active
        if before then
            -- still hidden: only the value may have changed, the animation runs on
            if a.shownHidden then ApplyHidden(a) end
            return
        end
    else
        local on = active and true or false
        if not a.hidden and a.on == on then return end
        a.hidden, a.on, a.value = false, on, nil
    end
    if class == UC.playerClass then Update() end
end

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------

function M:Enable()
    if not self.watcher then
        self.watcher = CreateFrame("Frame")
        self.watcher:SetScript("OnEvent", function(_, event)
            inCombat = event == "PLAYER_REGEN_DISABLED"
            UpdateMode()
        end)
    end
    self.watcher:RegisterEvent("PLAYER_REGEN_DISABLED")
    self.watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    inCombat = InCombatLockdown() and true or UC.InCombat()
    UpdateMode()
end

function M:Disable()
    if self.watcher then self.watcher:UnregisterAllEvents() end
    self.moving, self.testing = false, false
    unlocked = false
    if root then UC:ApplyLock(root, true) end
    HideAll()
end

-- Re-apply the settings (called by the settings window).
function M:ApplySettings()
    if not self.enabled then return end
    if root then
        local p = self.db.point
        root:ClearAllPoints()
        root:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        root:SetAlpha(self.db.opacity)
        for _, piece in ipairs(pieces) do LayoutPiece(piece) end
    end
    Update()
end

-- The vertical offset is the height of the place it was moved to.
function M:GetOffset()
    return math.floor((self.db.point[4] or 0) + 0.5)
end

function M:SetOffset(y)
    self.db.point[4] = math.max(-self.OFFSET_MAX, math.min(self.OFFSET_MAX, y))
    self:ApplySettings()
end

-- Can a test show anything?
function M:CanTest()
    if not self.enabled then return false end
    if ShownSet().class == SAMPLE then return true end
    for _, slot in ipairs(SLOTS) do
        if self:GetSlot(slot) then return true end
    end
    return false
end

function M:SetTest(on)
    self.testing = on and self.enabled and true or false
    UpdateMode()
end

-- The settings window was closed.
function M:EndTest()
    if self.testing then self:SetTest(false) end
end

function M:SetMoving(on)
    self.moving = on and self.enabled and true or false
    self:SetLocked(UC.db.locked)
end

function M:SetLocked(locked)
    unlocked = self.enabled and (not locked or self.moving) and true or false
    UpdateMode()
end

UC:RegisterModule("SpellAlerts", M)
