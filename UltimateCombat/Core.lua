-- Ultimate Combat - Core
-- Shared base for the class modules (Ultimate Warrior, Ultimate Rogue, ...):
-- module loader, class registry, saved settings, slash commands, kill
-- tracker and the helpers every module uses.
--
-- How it fits together
--   * Ultimate Combat (this addon) holds everything that is the same for all
--     classes: combat text, weapon skill bars, level-up banner, minimap button,
--     the settings window and the translations they need.
--   * Each class module is its own addon (UltimateWarrior, UltimateRogue) that
--     depends on Ultimate Combat. It calls UC:RegisterClass() with what is
--     special about the class, and registers its own modules and settings
--     pages for that class.
--   * The class modules load on demand: on login the core loads only the
--     one for your character's class (UC.CLASS_ADDONS). Without one (other
--     classes, or the module isn't installed) the shared features still run.
--   * Settings are per character, kept in the class module's saved table
--     (e.g. UltimateWarriorDB.chars["Name-Realm"]); UC.db is the logged-in
--     character's. The settings live in named profiles that characters
--     share (see "Profiles" below).

local ADDON_NAME, UC = ...
_G.UltimateCombat = UC

UC.version = "0.6.7-beta"
-- Version of the interface class modules talk to. A class module says which
-- version it was written for (info.api); it works if that is between
-- API_MIN and API. Add new functions instead of changing existing ones, and
-- only raise API_MIN when old class modules really can't work any more.
UC.API = 1
UC.API_MIN = 1

UC.color = "e6cc80" -- until a class module is active: Ultimate Combat gold
UC.rgb = { 0.90, 0.80, 0.50 }
UC.perfFrames = {}    -- label -> frame whose handlers `/uc perf` measures
UC.perfStats = {}     -- functions that add a line to the `/uc perf` report
UC.modules = {}       -- active modules (shared features + your class's modules)
UC.moduleOrder = {}
UC.classes = {}       -- class token -> info, from UC:RegisterClass()
UC.classModules = {}  -- class token -> { order = {...}, byName = {...} }
UC.class = nil        -- info of the active class module after login; on characters
                      -- without one a stand-in with generic = true (see GenericInfo)

-- Your class, known while addons load on current clients; confirmed at login.
do
    local ok, _, token = pcall(UnitClass, "player")
    if ok then UC.playerClass = token end
end

---------------------------------------------------------------------------
-- Compatibility layer
-- WoW: Forever runs on a modern client where some old global functions were
-- moved into C_ namespaces. Modules use these wrappers instead of the raw
-- API, so only this block needs changing if Blizzard moves things again.
---------------------------------------------------------------------------

-- In combat the Forever client can hand addons "secret" values. Secrets
-- can't be compared or used in maths, so every value from the game that
-- might be secret goes through UC.Clean(), which turns it into nil.
function UC.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) or false
end

function UC.Clean(v)
    if UC.IsSecret(v) then return nil end
    return v
end

function UC.GetSpellName(spellID)
    if C_Spell and C_Spell.GetSpellName then
        local name = UC.Clean(C_Spell.GetSpellName(spellID))
        if name then return name end
    end
    if GetSpellInfo then return UC.Clean((GetSpellInfo(spellID))) end
end

function UC.GetSpellIcon(spell)
    if C_Spell and C_Spell.GetSpellTexture then
        local icon = UC.Clean(C_Spell.GetSpellTexture(spell))
        if icon then return icon end
    end
    if GetSpellTexture then return UC.Clean(GetSpellTexture(spell)) end
end

-- Raw "is this spell usable right now" from the game.
-- Returns usable, notEnoughPower - either may be a hidden (secret) value.
function UC.RawSpellUsable(spell)
    if C_Spell and C_Spell.IsSpellUsable then
        return C_Spell.IsSpellUsable(spell)
    elseif IsUsableSpell then
        return IsUsableSpell(spell)
    end
end

-- Seconds of cooldown left, 0 if ready, nil if the game hides it.
-- The global cooldown (1.5s or less) is ignored.
function UC.GetCooldownLeft(spell)
    local start, duration
    if C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(spell)
        if not info then return 0 end
        start, duration = UC.Clean(info.startTime), UC.Clean(info.duration)
    elseif GetSpellCooldown then
        local s, d = GetSpellCooldown(spell)
        start, duration = UC.Clean(s), UC.Clean(d)
    else
        return 0
    end
    if not start or not duration then return nil end
    if start == 0 or duration <= 1.5 then return 0 end
    return math.max(0, start + duration - GetTime())
end

-- Your spellbook as a flat list, in the book's order: { key = name in lower case,
-- id, name, icon }. Several abilities are looked up one after the other whenever
-- your spells change, so the book is read once for all of them (kept for the
-- current frame only, and read again after each change).
local book, bookFrame
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("SPELLS_CHANGED")
    f:SetScript("OnEvent", function() book = nil end)
    UC.perfFrames["spellbook changes"] = f
end
local function Spellbook()
    local now = GetTime() -- (the same for everything within one frame)
    if book and bookFrame == now then return book end
    local list = {}
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo then
        -- Modern spellbook API
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if info then
                for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                    local item = C_SpellBook.GetSpellBookItemInfo(i, bank)
                    local name = item and UC.Clean(item.name)
                    -- "future" spells are shown in the book but not trained yet
                    local future = item and Enum and Enum.SpellBookItemType
                        and item.itemType == Enum.SpellBookItemType.FutureSpell
                    if name and not future then
                        list[#list + 1] = { key = name:lower(), id = UC.Clean(item.spellID) or UC.Clean(item.actionID),
                                            name = name, icon = UC.Clean(item.iconID) }
                    end
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellBookItemName then
        -- Classic spellbook API
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tab)
            for i = offset + 1, offset + count do
                local name, _, spellID = GetSpellBookItemName(i, "spell")
                name = UC.Clean(name)
                if name then
                    list[#list + 1] = { key = name:lower(), id = UC.Clean(spellID), name = name,
                                        icon = GetSpellBookItemTexture and UC.Clean(GetSpellBookItemTexture(i, "spell")) or nil }
                end
            end
        end
    end
    book, bookFrame = list, now
    return list
end

-- Searches the player's spellbook for a spell with one of the given names.
-- Returns spellID, name, icon, allIDs (every rank found) - or nil.
function UC.FindInSpellbook(names)
    local wanted = {}
    for _, n in ipairs(names) do if n then wanted[n:lower()] = true end end
    local first
    local all = {}
    for _, spell in ipairs(Spellbook()) do
        if wanted[spell.key] then
            first = first or spell
            if spell.id then all[#all + 1] = spell.id end
        end
    end
    if first then return first.id, first.name, first.icon, all end
end

-- Your buff list, read once and shared by everything that asks (racials and
-- the class modules look for several buffs, many times a second). Read again
-- when your buffs change, when combat starts or ends (what the game hides
-- changes then), and after a second in any case.
-- buffs.ends: "absent" = the list was read to its end, "hidden" = the game
-- stopped us there.
local buffs
local BUFFS_KEEP = 1
do
    local f = CreateFrame("Frame")
    f:RegisterUnitEvent("UNIT_AURA", "player")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:SetScript("OnEvent", function() buffs = nil end)
    UC.perfFrames["buff changes"] = f
end
local function PlayerBuffs()
    local now = GetTime()
    if buffs and now - buffs.t < BUFFS_KEEP then return buffs end
    local list = { t = now, ends = "absent" }
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or UC.IsSecret(aura) then list.ends = "hidden"; break end
        if aura == nil then break end
        local okI, rawID = pcall(function() return aura.spellId end)
        local okN, rawName = pcall(function() return aura.name end)
        local id, n = okI and UC.Clean(rawID) or nil, okN and UC.Clean(rawName) or nil
        list[i] = {
            aura = aura, id = id, name = type(n) == "string" and n:lower() or nil,
            -- its name / spell ID is hidden, so "not found" can't be believed
            blind = not okI or not okN or UC.IsSecret(rawID) or UC.IsSecret(rawName),
        }
    end
    buffs = list
    return list
end

-- Looks for a buff on the player by spell ID (any rank) or name.
-- Returns "found", auraData  |  "absent"  |  "hidden" (game blocks buff
-- reading, e.g. in combat). Every call is protected, so a blocked read
-- never shows an error.
function UC.FindPlayerAura(name, spellIDs)
    local ids = {}
    for _, id in ipairs(spellIDs or {}) do ids[id] = true end
    local lname = name and name:lower()

    -- blind: a buff was there but its name / spell ID was hidden (battlegrounds and
    -- other instances hide them even out of combat), so "not found" can't be believed
    local blind = false
    local function Matches(aura)
        if aura == nil or UC.IsSecret(aura) then blind = true; return false end
        local okI, rawID = pcall(function() return aura.spellId end)
        local okN, rawName = pcall(function() return aura.name end)
        if not okI or not okN or UC.IsSecret(rawID) or UC.IsSecret(rawName) then blind = true end
        local id, n = okI and UC.Clean(rawID) or nil, okN and UC.Clean(rawName) or nil
        if type(n) ~= "string" then n = nil end
        return (id and ids[id]) or (lname and n and n:lower() == lname)
    end

    if C_UnitAuras then
        -- direct look-ups first: they can still answer where the buff list is hidden
        if C_UnitAuras.GetPlayerAuraBySpellID then
            for id in pairs(ids) do
                local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
                if ok and aura ~= nil and not UC.IsSecret(aura) then return "found", aura end
            end
        end
        if name and C_UnitAuras.GetAuraDataBySpellName then
            local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
            if ok and aura ~= nil and not UC.IsSecret(aura) then return "found", aura end
        end
    end

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local list = PlayerBuffs()
        for _, b in ipairs(list) do
            if (b.id and ids[b.id]) or (lname and b.name == lname) then return "found", b.aura end
            if b.blind then blind = true end
        end
        return blind and "hidden" or list.ends
    end

    if UnitBuff then
        for i = 1, 40 do
            local ok, n, _, _, _, duration, expirationTime, _, _, _, id = pcall(UnitBuff, "player", i)
            if not ok or UC.IsSecret(n) then return "hidden" end
            if n == nil then return "absent" end
            local aura = { name = n, spellId = id, duration = duration, expirationTime = expirationTime }
            if Matches(aura) then return "found", aura end
        end
        return blind and "hidden" or "absent"
    end
    return "hidden"
end

-- Is a shield equipped in the off hand?
function UC.HasShieldEquipped()
    local itemID = UC.Clean(GetInventoryItemID("player", 17))
    if not itemID then return false end
    local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInfo then return true end -- can't tell: let the game decide
    local _, _, _, equipLoc = getInfo(itemID)
    return UC.Clean(equipLoc) == "INVTYPE_SHIELD"
end

-- True if the client knows a spell by this name (works with localized names).
function UC.SpellExists(name)
    if C_Spell and C_Spell.GetSpellInfo then
        return UC.Clean(C_Spell.GetSpellInfo(name)) ~= nil
    end
    if GetSpellInfo then return UC.Clean((GetSpellInfo(name))) ~= nil end
    return false
end

-- false = target definitely out of range, true = in range, nil = unknown.
function UC.InMeleeRange(spell)
    local r
    if C_Spell and C_Spell.IsSpellInRange then
        r = C_Spell.IsSpellInRange(spell, "target")
    elseif IsSpellInRange then
        r = IsSpellInRange(spell, "target")
    end
    r = UC.Clean(r)
    if r == nil then return nil end
    return r == true or r == 1
end

function UC.IsCurrentSpell(spell)
    if not spell then return false end
    local result
    if C_Spell and C_Spell.IsCurrentSpell then
        result = C_Spell.IsCurrentSpell(spell)
    elseif IsCurrentSpell then
        result = IsCurrentSpell(spell)
    end
    result = UC.Clean(result)
    return result and true or false
end

-- True for frames addons may not touch ("forbidden" game frames, e.g. some
-- nameplates). Even asking such a frame whether it is visible causes an
-- error, so any code that walks through other frames checks this first.
function UC.IsForbidden(f)
    if type(f) ~= "table" then return true end
    if f.IsForbidden then
        local ok, forbidden = pcall(f.IsForbidden, f)
        return not ok or forbidden and true or false
    end
    return false
end

-- True if the game would block us from moving / resizing this frame right now:
-- forbidden frames, frames whose anchoring is restricted (nameplates in
-- dungeons), and protected frames while in combat. Touching them anyway makes
-- the game show "blocked an action", so callers skip them.
function UC.IsRestricted(f)
    if UC.IsForbidden(f) then return true end
    local restricted = false
    pcall(function()
        if f.IsAnchoringRestricted and f:IsAnchoringRestricted() then restricted = true; return end
        if InCombatLockdown() and f.IsProtected and f:IsProtected() then restricted = true end
    end)
    return restricted
end

-- What the game says when it blocks one of our actions (and which of our
-- actions was running), to find the cause. Only the first two are printed.
do
    local blocked = CreateFrame("Frame")
    blocked:RegisterEvent("ADDON_ACTION_BLOCKED")
    blocked:SetScript("OnEvent", function(_, _, addon, func)
        -- ours: this addon or one of the class modules (UC.CLASS_ADDONS is filled further down)
        local ours = addon == ADDON_NAME
        for _, a in pairs(UC.CLASS_ADDONS or {}) do if addon == a then ours = true end end
        if not ours then return end
        UC.blockedCount = (UC.blockedCount or 0) + 1
        UC.lastBlocked = tostring(func) .. " (while: " .. tostring(UC.touching) .. ")"
        if UC.blockedCount <= 2 then
            UC:Print(string.format(UC.L.BLOCKED, tostring(func)) .. " [" .. tostring(addon) .. "] (while: " .. tostring(UC.touching) .. ")")
        end
    end)
end

function UC.InCombat()
    return UC.Clean(UnitAffectingCombat("player")) and true or false
end

-- Spell names in the client's language from their IDs, English as fallback.
-- Returns a set: name -> true.
function UC.NameSet(ids, english)
    local set = {}
    for _, n in ipairs(english or {}) do set[n] = true end
    for _, id in ipairs(ids or {}) do
        local n = UC.GetSpellName(id)
        if n then set[n] = true end
    end
    return set
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

function UC:Print(msg)
    if UC.logBuffer then UC.logBuffer[#UC.logBuffer + 1] = tostring(msg); return end -- (debug output: see UC:RunLogged)
    DEFAULT_CHAT_FRAME:AddMessage("|cff" .. UC.color .. "Ultimate Combat|r: " .. tostring(msg))
end

-- Debug output goes to a window of its own (text you can select and copy, like the
-- game's Lua error window) instead of the chat.
local logFrame
function UC:ShowLog(title, text)
    text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    if not logFrame then
        local f = CreateFrame("Frame", "UltimateCombatLogWindow", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(600, 380)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if f.SetBackdrop then
            f:SetBackdrop({
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true, tileSize = 32, edgeSize = 32,
                insets = { left = 8, right = 8, top = 8, bottom = 8 },
            })
        end
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.title:SetPoint("TOPLEFT", 18, -16)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -4)
        local scroll = CreateFrame("ScrollFrame", "UltimateCombatLogScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 18, -42)
        scroll:SetPoint("BOTTOMRIGHT", -36, 40)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject(ChatFontNormal or GameFontHighlight)
        edit:SetWidth(540)
        edit:SetScript("OnEscapePressed", function() f:Hide() end)
        -- read only: typing changes nothing, but the text can be selected and copied
        edit:SetScript("OnTextChanged", function(self, user)
            if user and f.text and self:GetText() ~= f.text then self:SetText(f.text) end
        end)
        scroll:SetScrollChild(edit)
        local sel = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        sel:SetSize(120, 22)
        sel:SetPoint("BOTTOMLEFT", 18, 12)
        sel:SetText("Select all")
        sel:SetScript("OnClick", function() edit:SetFocus(); edit:HighlightText() end)
        f.edit = edit
        if UISpecialFrames then table.insert(UISpecialFrames, "UltimateCombatLogWindow") end
        logFrame = f
    end
    logFrame.text = text
    logFrame.title:SetText("Ultimate Combat - " .. tostring(title))
    logFrame.edit:SetText(text)
    logFrame.edit:SetCursorPosition(0)
    logFrame:Show()
end

-- Runs fn; everything it prints (UC:Print) goes to the log window, and so does an error.
function UC:RunLogged(title, fn, ...)
    local buf = {}
    UC.logBuffer = buf
    local ok, err = pcall(fn, ...)
    UC.logBuffer = nil
    if not ok then buf[#buf + 1] = "ERROR: " .. tostring(err) end
    if #buf == 0 then buf[1] = "(nothing to report)" end
    UC:ShowLog(title, table.concat(buf, "\n"))
end

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end
UC.CopyDefaults = CopyDefaults

-- Makes a frame draggable while unlocked and stores its position in db.point.
-- db.point = { point, relativePoint, x, y }
-- canMove (optional): returns true while this frame may be dragged even
-- though move mode is off (a module's own "Move it" setting).
UC.movables = {} -- frame -> its db (positions are put back when a profile is switched)
function UC:MakeMovable(frame, db, canMove)
    UC.movables[frame] = db
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(false)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(f)
        if not UC.db.locked or (canMove and canMove()) then f:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        -- Save the position by the frame's centre, so it stays centred
        -- there even if the frame later changes size.
        local cx, cy = f:GetCenter()
        local ux, uy = UIParent:GetCenter()
        local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if cx and ux then
            local x, y = cx * s - ux, cy * s - uy
            db.point = { "CENTER", "CENTER", x / s, y / s }
            f:ClearAllPoints()
            f:SetPoint("CENTER", UIParent, "CENTER", x / s, y / s)
        else
            local point, _, relPoint, x, y = f:GetPoint()
            db.point = { point, relPoint, x, y }
        end
    end)

    local p = db.point
    frame:ClearAllPoints()
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

-- Adds a "drag me" background in the class colour, shown while unlocked.
function UC:AddMoverBackground(frame)
    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    local c = UC.rgb
    bg:SetColorTexture(c[1], c[2], c[3], 0.25)
    bg:Hide()
    frame.moverBg = bg
end

-- Shared SetLocked for frames made with MakeMovable + AddMoverBackground.
function UC:ApplyLock(frame, locked)
    if not frame then return end
    frame:EnableMouse(not locked)
    if frame.moverBg then frame.moverBg:SetShown(not locked) end
end

-- The active class module's media folder ("Interface\AddOns\UltimateRogue\Media\").
function UC.ClassMedia()
    return "Interface\\AddOns\\" .. (UC.class and UC.class.addon or ADDON_NAME) .. "\\Media\\"
end
UC.MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

---------------------------------------------------------------------------
-- Class modules
---------------------------------------------------------------------------

-- Called by a class module when its files load. info fields:
--   addon            folder name of the class module ("UltimateWarrior")
--   title            "Ultimate Warrior"
--   version          the class module's version
--   api              UC.API it was written for
--   color, rgb       class colour as "rrggbb" and { r, g, b } (0-1)
--   savedVariable    name of its saved settings ("UltimateWarriorDB"), one
--                    table for the account with every character's settings
--   slash            extra slash commands, e.g. { "/uw", "/ultimatewarrior" }
--   commands         extra slash commands: { name = function(arg) ... end }
--   help             extra help lines: { { "check", "CMD_CHECK" }, ... }
--   finishers        kill tracker: { ids = {...}, names = {...} } spells that
--                    count as "killed by a finishing move" (info.byFinisher)
--   combatText       hooks for the combat text (see Features\CombatText.lua)
--   weaponSkill      hooks for the weapon skill bars
--   levelUp          class stats on the level-up banner
function UC:RegisterClass(token, info)
    info.token = token
    UC.classes[token] = info
    UC.classModules[token] = UC.classModules[token] or { order = {}, byName = {} }
    -- Its own slash commands go to the same handler as /uc.
    for i, cmd in ipairs(info.slash or {}) do
        local key = "ULTIMATECOMBAT_" .. token
        _G["SLASH_" .. key .. i] = cmd
        SlashCmdList[key] = function(input) UC.HandleSlash(input) end
    end
end

---------------------------------------------------------------------------
-- Module system
---------------------------------------------------------------------------

-- A module is a table with optional fields:
--   defaults            settings table (copied into the saved db)
--   Enable(self)        called on login if the module is enabled
--   Disable(self)       called when toggled off
--   SetLocked(self, b)  called when frames are locked/unlocked
--   SetMoving(self, b)  its own "Move it" button
--   SetTest(self, b)    "Test all" in the settings
-- class (optional): only used on characters of this class ("WARRIOR").
-- Shared features register without a class.
function UC:RegisterModule(name, module, class)
    module.name = name
    if class then
        module.class = class
        local list = UC.classModules[class] or { order = {}, byName = {} }
        UC.classModules[class] = list
        if not list.byName[name] then table.insert(list.order, name) end
        list.byName[name] = module
    else
        if not self.modules[name] then table.insert(self.moduleOrder, name) end
        self.modules[name] = module
    end
end

function UC:EnableModule(name)
    local m = self.modules[name]
    if not m or m.enabled then return end
    m.db.enabled = true
    m.enabled = true
    if m.Enable then m:Enable() end
    if m.SetLocked then m:SetLocked(self.db.locked) end
end

function UC:DisableModule(name)
    local m = self.modules[name]
    if not m or not m.enabled then return end
    m.db.enabled = false
    m.enabled = false
    if m.Disable then m:Disable() end
end

-- silent = true: no chat message (used by the settings window).
function UC:SetLocked(locked, silent)
    self.db.locked = locked
    for _, name in ipairs(self.moduleOrder) do
        local m = self.modules[name]
        if m.enabled and m.SetLocked then m:SetLocked(locked) end
    end
    if not silent then
        self:Print(locked and UC.L.LOCKED or UC.L.UNLOCKED)
    end
    if UC.RefreshSettings then UC:RefreshSettings() end
end

---------------------------------------------------------------------------
-- Kill tracker (used by the level-up banner, the announcer, momentum, ...)
--
-- WoW: Forever blocks the combat log, so kills are found by watching units:
-- an enemy you were fighting (your target, or any enemy with you on its threat
-- list, seen on its nameplate) that turns dead counts as a kill.
--   UC:OnKill(function(info) ... end)
--     info.guid, info.classification ("normal", "elite", "rareelite",
--     "worldboss", ...), info.isBoss, info.byFinisher (one of the class's
--     finishing moves - Execute, Eviscerate, ... - landed the killing blow;
--     also as info.byExecute), info.streak, info.time
---------------------------------------------------------------------------

UC.killCallbacks = {}
function UC:OnKill(fn) table.insert(self.killCallbacks, fn) end

-- Kill streak: kills since your last death; starts over after more than a
-- minute out of combat.
UC.killStreak = 0
do
    local STREAK_RESET = 60
    local leftCombat = -100
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("PLAYER_DEAD")
    f:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            if GetTime() - leftCombat > STREAK_RESET then UC.killStreak = 0 end
        elseif event == "PLAYER_REGEN_ENABLED" then
            leftCombat = GetTime()
        elseif event == "PLAYER_DEAD" then
            UC.killStreak = 0
        end
    end)
end

do
    local fighting = {}   -- guid -> { t = last seen alive, class = ..., boss = ... }
    local counted = {}    -- guid -> time it was counted (no double counting)
    -- In instances the game hides who an enemy is (no GUID) and often whether
    -- it is dead: those enemies are followed by their nameplate token instead.
    -- token -> { t = last seen, class = ..., boss = ..., hit = was hit, fought = in combat }
    local hidden = {}
    -- Your own combat state, from the game's events (never hidden, unlike
    -- UnitAffectingCombat, which can be hidden in instances).
    local inCombat = InCombatLockdown and InCombatLockdown() or false
    local leftCombatAt = -100
    local lastXpFire = -100
    local function Fighting()
        return inCombat or (InCombatLockdown and InCombatLockdown()) or false
    end
    local lastFinisher = { t = -100 }
    -- A finishing move only counts for the kill it lands right before.
    local FINISHER_WINDOW = 0.5
    local finisherNames
    local elapsed = 0

    local function IsKillingFinisher(name)
        if not name then return false end
        if not finisherNames then
            local f = UC.class and UC.class.finishers or {}
            finisherNames = UC.NameSet(f.ids, f.names)
        end
        return finisherNames[name] or false
    end

    local lastFire, lastClass, lastBoss = -100, nil, false
    local function Fire(guid, data)
        local now = GetTime()
        lastFire = now
        -- In dungeons the game hides who your target is (and kills are often
        -- found through the experience message, which has no GUID). Then the
        -- timing alone decides: a finishing move landed just before the kill.
        local byFinisher = false
        local at = data.at or now -- when the kill was seen (not when this code got to it)
        if lastFinisher.t and not lastFinisher.failed and at >= lastFinisher.t - 0.05
           and (at - lastFinisher.t) < FINISHER_WINDOW then
            if lastFinisher.guid and guid and not data.anon then
                byFinisher = lastFinisher.guid == guid
            else
                byFinisher = true
            end
        end
        local info = {
            guid = guid, time = now,
            classification = data.class or "normal",
            isBoss = data.boss or data.class == "worldboss",
            byFinisher = byFinisher,
            byExecute = byFinisher, -- name used by Ultimate Warrior's modules
        }
        UC.killStreak = UC.killStreak + 1
        info.streak = UC.killStreak
        if data.source == "xp" then lastXpFire = now end
        if UC.killDebug then
            UC:Print(string.format("kill dbg: KILL #%d via %s%s%s", info.streak, data.source or "unit",
                byFinisher and ", finisher" or "", info.isBoss and ", boss" or ""))
        end
        for _, fn in ipairs(UC.killCallbacks) do
            local ok, err = pcall(fn, info)
            if not ok then local h = geterrorhandler(); if h then h(err) end end
        end
        lastClass, lastBoss = nil, false
    end

    -- An enemy whose GUID is hidden (instances), followed by its nameplate.
    -- removed = its nameplate is going away right now.
    local function WatchHidden(unit, now, removed)
        local p = hidden[unit]
        local exists = UC.Clean(UnitExists(unit))
        local dead = exists and UnitIsDead(unit)
        -- (a token that no longer answers can't say whether it died)
        local deadKnown = exists and not UC.IsSecret(dead)
        if deadKnown and dead then
            if p and not p.counted and (p.fought or p.hit) then
                p.counted = true
                Fire("hidden:" .. unit .. ":" .. now, { class = p.class, boss = p.boss, at = now, anon = true, source = "nameplate (dead)" })
            end
            if removed then hidden[unit] = nil end
            return
        end
        if removed then
            hidden[unit] = nil
            -- Whether it died is hidden too: an enemy you were fighting whose
            -- nameplate goes away during the fight (or right as it ends) died.
            -- (Not when the game can tell it's alive: then it only went out of sight.)
            if p and not p.counted and not deadKnown and (p.fought or p.hit)
               and (Fighting() or now - leftCombatAt < 1.5)
               and now - lastXpFire > 1 then -- (that kill was already counted by its experience)
                Fire("hidden:" .. unit .. ":" .. now, { class = p.class, boss = p.boss, at = now, anon = true, source = "nameplate (gone)" })
            end
            return
        end
        if not Fighting() or not UC.Clean(UnitCanAttack("player", unit)) then return end
        p = p or {}
        p.t = now
        if UC.Clean(UnitAffectingCombat(unit)) then p.fought = true end
        local threat = UnitThreatSituation and UnitThreatSituation("player", unit)
        if not UC.IsSecret(threat) and threat ~= nil then p.fought = true end
        if UC.Clean(UnitIsUnit(unit, "target")) then p.fought = true end
        p.class = UC.Clean(UnitClassification(unit)) or p.class
        local level = UC.Clean(UnitLevel(unit))
        p.boss = p.boss or level == -1
        hidden[unit] = p
    end

    local function Watch(unit, now, removed)
        if not UC.Clean(UnitExists(unit)) then return end
        local guid = UC.Clean(UnitGUID(unit))
        if not guid then
            if unit ~= "target" then WatchHidden(unit, now, removed) end
            return
        end
        if UC.Clean(UnitIsDead(unit)) then
            local data = fighting[guid]
            if data and not counted[guid] then
                counted[guid] = now
                Fire(guid, data)
            end
            fighting[guid] = nil
        elseif UC.Clean(UnitCanAttack("player", unit)) then
            -- Yours only if you're on its threat list. Only when the game
            -- can't tell us (no API / hidden value): your target while both
            -- of you are in combat.
            local raw = UnitThreatSituation and UnitThreatSituation("player", unit)
            local known = UnitThreatSituation ~= nil and not UC.IsSecret(raw)
            -- In a group the threat list is often hidden or you are not on
            -- it (the tank is), and most enemies die while not targeted: any
            -- enemy in combat while you are in combat counts.
            local grouped = IsInGroup and IsInGroup()
            local both = Fighting() and UC.Clean(UnitAffectingCombat(unit))
            if (known and raw ~= nil)
               or (not known and unit == "target" and both)
               or (grouped and both) then
                local data = fighting[guid] or {}
                data.t = now
                data.class = UC.Clean(UnitClassification(unit)) or data.class
                local level = UC.Clean(UnitLevel(unit))
                data.boss = data.boss or level == -1
                fighting[guid] = data
                if unit == "target" then lastClass, lastBoss = data.class, data.boss end
            end
        end
    end

    local frame = CreateFrame("Frame")
    frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    frame:SetScript("OnEvent", function(_, _, _, _, spellID)
        if not UC.class then return end
        spellID = UC.Clean(spellID)
        if not spellID then return end
        if IsKillingFinisher(UC.GetSpellName(spellID)) then
            lastFinisher.t = GetTime()
            lastFinisher.guid = UC.Clean(UnitGUID("target"))
            lastFinisher.failed, lastFinisher.resolved = nil, nil
        end
    end)
    -- A finishing move that was missed, dodged, parried or blocked (or hit an
    -- immune / absorbing enemy) is no finishing blow: the first result the
    -- target reports after the cast decides.
    local FAILED = { MISS = true, DODGE = true, PARRY = true, BLOCK = true, EVADE = true, IMMUNE = true,
                     DEFLECT = true, REFLECT = true, RESIST = true, ABSORB = true }
    local result = CreateFrame("Frame")
    result:RegisterEvent("UNIT_COMBAT")
    result:SetScript("OnEvent", function(_, _, unit, action)
        -- An enemy followed by its nameplate (hidden GUID) that takes or deals
        -- a hit is in the fight.
        if type(unit) == "string" and not UC.IsSecret(unit) and hidden[unit] then
            hidden[unit].hit = true
        end
        local f = lastFinisher
        if not f.t or f.resolved or GetTime() - f.t > FINISHER_WINDOW then return end
        if type(unit) ~= "string" then return end
        local mine = unit == "target"
        if not mine then mine = UC.Clean(UnitIsUnit(unit, "target")) == true end
        if not mine then return end
        action = UC.Clean(action)
        if type(action) ~= "string" then return end
        if FAILED[action] then
            f.failed, f.resolved = true, true
        elseif action == "WOUND" then
            f.resolved = true
        end
    end)
    -- An enemy's nameplate goes away the moment it dies, often before it was
    -- seen dead: check it once more while the unit still answers.
    -- The nameplate units that exist right now, so the watcher below only asks
    -- about those (instead of all 40 possible "nameplateN" tokens ten times a second).
    local plateUnits = {}
    local plates = CreateFrame("Frame")
    plates:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    plates:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
    plates:RegisterEvent("PLAYER_ENTERING_WORLD")
    plates:SetScript("OnEvent", function(_, event, unit)
        if event == "PLAYER_ENTERING_WORLD" then
            wipe(plateUnits)
            if C_NamePlate and C_NamePlate.GetNamePlates then
                for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
                    local u = not UC.IsForbidden(plate) and plate.namePlateUnitToken
                    if type(u) == "string" then plateUnits[u] = true end
                end
            end
            return
        end
        if type(unit) ~= "string" or UC.IsSecret(unit) or not unit:find("^nameplate") then return end
        if event == "NAME_PLATE_UNIT_ADDED" then
            plateUnits[unit] = true
            hidden[unit] = nil -- (the token now belongs to another unit)
        else
            plateUnits[unit] = nil
            if UC.class then
                local now = GetTime()
                Watch(unit, now, true)
                -- (the token no longer answered: decide by what was seen of it)
                if hidden[unit] then WatchHidden(unit, now, true) end
            end
            hidden[unit] = nil
        end
    end)
    -- Backup for instances, where the game may hide whether an enemy is dead:
    -- "X dies, you gain N experience." only comes for kills you took part in.
    -- Counted only when the unit watching has not already counted that kill.
    local xp = CreateFrame("Frame")
    xp:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
    xp:RegisterEvent("PLAYER_REGEN_ENABLED")
    xp:RegisterEvent("PLAYER_REGEN_DISABLED")
    xp:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then inCombat = true; return end
        if event == "PLAYER_REGEN_ENABLED" then inCombat = false; leftCombatAt = GetTime(); return end
        if not UC.class then return end
        local t = GetTime()
        -- Quests and discoveries give experience too: only count it while
        -- fighting, or right after the last blow ended the fight.
        if not Fighting() and t - leftCombatAt > 4 then return end
        C_Timer.After(0.6, function()
            if lastFire < t - 1 then
                Fire("xp" .. t, { class = lastClass, boss = lastBoss, at = t, anon = true, source = "experience" })
            end
        end)
    end)
    UC.perfFrames["kills: finishers"], UC.perfFrames["kills: hits"] = frame, result
    UC.perfFrames["kills: nameplates"], UC.perfFrames["kills: experience"] = plates, xp
    local dbgAt = 0
    frame:SetScript("OnUpdate", function(_, e)
        elapsed = elapsed + e
        if elapsed < 0.1 or not UC.class then return end
        elapsed = 0
        local now = GetTime()
        if UC.killDebug and now - dbgAt > 1 and UnitExists("target") then
            dbgAt = now
            local function V(x) if UC.IsSecret(x) then return "SECRET" end return tostring(x) end
            local n = 0
            for _ in pairs(hidden) do n = n + 1 end
            UC:Print(string.format("kill dbg: guid=%s dead=%s attack=%s combat(me/it)=%s/%s threat=%s group=%s tracked=%s hiddenTracked=%d",
                UC.IsSecret(UnitGUID("target")) and "SECRET" or "ok",
                V(UnitIsDead("target")), V(UnitCanAttack("player", "target")),
                tostring(Fighting()), V(UnitAffectingCombat("target")),
                V(UnitThreatSituation and UnitThreatSituation("player", "target")),
                tostring(IsInGroup()), tostring(fighting[UC.Clean(UnitGUID("target")) or ""] ~= nil), n))
        end
        Watch("target", now)
        -- Nameplates only matter while fighting (or just after: the last
        -- kill often ends combat).
        if Fighting() or next(fighting) or next(hidden) then
            for unit in pairs(plateUnits) do Watch(unit, now) end
        end
        for g, d in pairs(fighting) do
            if now - d.t > 15 then fighting[g] = nil end
        end
        for g, t in pairs(counted) do
            if now - t > 60 then counted[g] = nil end
        end
    end)
end

---------------------------------------------------------------------------
-- Class modules on demand
--
-- The class modules are "load on demand" addons: WoW doesn't load them by
-- itself. At login Ultimate Combat loads only the one for your class.
-- A new class module must be added to this list.
---------------------------------------------------------------------------

UC.CLASS_ADDONS = {
    WARRIOR = "UltimateWarrior",
    ROGUE = "UltimateRogue",
}

local function LoadAddOnSafe(addon)
    local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if not load then return false, "NO_API" end
    local ok, loaded, reason = pcall(load, addon)
    if not ok then return false, tostring(loaded) end
    return loaded and true or false, reason
end

-- Loads the class module for a class. Returns true if it is loaded, or
-- false and the game's reason ("MISSING", "DISABLED", ...).
function UC:LoadClassModule(class)
    local addon = UC.CLASS_ADDONS[class]
    if not addon then return false, "MISSING" end
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if isLoaded and isLoaded(addon) then return true end
    return LoadAddOnSafe(addon)
end

---------------------------------------------------------------------------
-- Settings per character
--
-- Each class module keeps one saved table for the whole account
-- (e.g. UltimateWarriorDB), with the settings of every character in it:
--   UltimateWarriorDB = {
--       chars  = { ["Name-Realm"] = { locked = ..., modules = { ... } }, ... },
--       legacy = { ... },  -- the shared settings from before (see below)
--   }
-- (WoW's own per-character saved variables can only be read while you are
-- logged into that character, so they couldn't be shared between
-- characters.)
--
-- Before Ultimate Combat, the class modules kept one set of settings for all
-- characters. That set is kept as "legacy": each character starts with a
-- copy of it the first time it logs in, so nobody loses their setup.
---------------------------------------------------------------------------

local defaults = {
    locked = true,
    modules = {},
}

-- Account-wide settings of Ultimate Combat itself.
local globalDefaults = {
    savedCVars = {}, -- the game's combat text settings from before we switched them off
}

local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = DeepCopy(x) end
    return t
end
UC.DeepCopy = DeepCopy

-- "Name-Realm" of the logged-in character.
-- Full name plus ruleset ("Neill Bank--PVP" style: name, realm - empty in Forever -, ruleset):
-- UnitName gives only the first part, and the same name can exist once per ruleset.
function UC.CharacterKey()
    local name = GetUnitName and UC.Clean(GetUnitName("player", false)) or UC.Clean(UnitName("player")) or "?"
    local realm = (GetRealmName and GetRealmName()) or "?"
    local rs = UC.Ruleset and UC.Ruleset() or nil
    return name .. "-" .. realm .. (rs and ("-" .. rs) or "")
end

-- Keys older versions used: first name only, and full name without the ruleset.
local function OldCharacterKeys()
    local realm = (GetRealmName and GetRealmName()) or "?"
    local full = GetUnitName and UC.Clean(GetUnitName("player", false)) or nil
    local first = UC.Clean(UnitName("player")) or "?"
    local list = {}
    if full then list[#list + 1] = full .. "-" .. realm end
    list[#list + 1] = first .. "-" .. realm
    return list
end

-- "Neill Bank - PVP" -> "Neill Bank", "PVP"
local function LabelParts(label)
    if type(label) ~= "string" then return nil end
    local name, tag = label:match("^(.-) %- (%u+)$")
    if name then return name, tag end
    return label, nil
end

-- Settings saved under an old key move to the new key. If their label says they were
-- saved by another character (other name or ruleset) they are copied and stay where they
-- are for that character.
local function MigrateKey(root, newKey, oldKeys)
    if type(root.chars) ~= "table" or type(root.chars[newKey]) == "table" then return end
    local me, rs = LabelParts(UC.CharacterLabel())
    for _, oldKey in ipairs(oldKeys) do
        local old = root.chars[oldKey]
        if oldKey ~= newKey and type(old) == "table" and next(old) ~= nil then
            local who, tag = LabelParts(old.label)
            if who == nil or (who == me and (tag == nil or tag == rs)) then
                root.chars[newKey] = old
                root.chars[oldKey] = nil
            else
                root.chars[newKey] = DeepCopy(old)
            end
            return
        end
    end
end

-- The ruleset of this character (Normal, PvP, Roleplaying, RP-PvP, ...) as a
-- short tag: "PVE", "PVP", "RP", "RPPVP", ... Read from the game's current
-- game mode; nil if the game doesn't tell.
local RULESET_FIELDS = { "shortName", "abbreviation", "name", "displayName", "gameModeName", "title", "text", "label" }
local function RulesetTag(name)
    local low = name:lower()
    local pvp = low:find("pvp", 1, true) ~= nil
    local rp = low:find("roleplay", 1, true) or low:find("role play", 1, true) or low:find("rollenspiel", 1, true)
        or low:find("rol", 1, true) or low:find("ruolo", 1, true) or low:find("interpreta", 1, true)
        or low:find("ролев", 1, true) or low:find("롤플", 1, true) or low:find("角色扮演", 1, true)
        or low:find("角色扮", 1, true) or low:find("%f[%a]rp%f[%A]") or low:find("rp-", 1, true) or low:find("rpp", 1, true)
    if low:find("hardcore", 1, true) then return "HARDCORE" end
    if rp and pvp then return "RPPVP" end
    if rp then return "RP" end
    if pvp then return "PVP" end
    if low:find("normal", 1, true) or low:find("pve", 1, true) then return "PVE" end
    return (name:gsub("%s+", ""):upper())
end
function UC.Ruleset()
    local G = C_GameRules
    if not G then return nil end
    local function Call(name, ...)
        if type(G[name]) ~= "function" then return nil end
        local ok, v = pcall(G[name], ...)
        if ok and not UC.IsSecret(v) then return v end
    end
    local function Text(v)
        if type(v) == "string" and v ~= "" then return v end
    end
    -- the game's rules that are on for this character: asked by their exact names
    -- (Enum.GameRule.PvPRuleset / RPRuleset / HardcoreRuleset). Where the game has none of
    -- these names nothing is guessed - no tag.
    if type(G.IsGameRuleActive) == "function" and Enum and type(Enum.GameRule) == "table" then
        local R = Enum.GameRule
        if R.PvPRuleset ~= nil or R.RPRuleset ~= nil or R.HardcoreRuleset ~= nil then
            local function On(id)
                if id == nil then return false end
                local ok, v = pcall(G.IsGameRuleActive, id)
                return ok and not UC.IsSecret(v) and v and true or false
            end
            local hc, pvp, rp = On(R.HardcoreRuleset), On(R.PvPRuleset), On(R.RPRuleset)
            if hc then return "HARDCORE" end
            if rp and pvp then return "RPPVP" end
            if pvp then return "PVP" end
            if rp then return "RP" end
            return "PVE"
        end
    end
    -- the game mode of this character: its name from the glue screen / display info of its record
    local rid = Call("GetCurrentGameModeRecordID")
    local name = rid and Text(Call("GetGameModeGlueScreenName", rid))
    if not name and rid then
        local info = Call("GetGameModeDisplayInfoByRecordID", rid)
        if type(info) == "table" then
            for _, k in ipairs(RULESET_FIELDS) do
                if Text(info[k]) then name = info[k]; break end
            end
        end
    end
    if not name then
        local info = Call("GetCurrentGameModeDisplayInfo")
        if type(info) == "table" then
            for _, k in ipairs(RULESET_FIELDS) do
                if Text(info[k]) then name = info[k]; break end
            end
        end
    end
    return name and RulesetTag(name) or nil
end

-- "Misty Dee - RPPVP": first and last name, then the ruleset (instead of a server).
function UC.CharacterLabel()
    local name = GetUnitName and UC.Clean(GetUnitName("player", false)) or UC.Clean(UnitName("player")) or "?"
    UC.SHOW_RULESET = true -- (the tag comes only from the game's exact rule names, never from a guess)
    -- The ruleset tag, when the game tells it.
    local rs = UC.SHOW_RULESET and UC.Ruleset() or nil
    return rs and (name .. " - " .. rs) or name
end

-- Turns an old shared settings table into { chars = {}, legacy = {...} }.
local function ConvertRoot(root)
    if type(root.chars) == "table" then return root end
    local legacy
    for k, v in pairs(root) do
        legacy = legacy or {}
        legacy[k] = v
    end
    for k in pairs(legacy or {}) do root[k] = nil end
    root.chars = {}
    root.legacy = legacy
    return root
end

-- Data a module collects for one character (stats of the current level,
-- skill values, your crit record) is not a setting: it is never copied from
-- another character. Modules list these keys in module.charData.
local function CharData(name)
    local m = UC.modules[name] or (UC.class and UC.classModules[UC.class.token]
        and UC.classModules[UC.class.token].byName[name])
    return m and m.charData or {}
end

-- The settings of this character, created on its first login.
local function CharacterSettings(root, key)
    local db = root.chars[key]
    if type(db) ~= "table" then
        db = DeepCopy(root.legacy or {})
        -- The old stats of the current level belong to whichever character
        -- played last, so they start over. (Skill values were already kept
        -- per character, and the crit record carries over.)
        local lu = type(db.modules) == "table" and db.modules.LevelUp
        if type(lu) == "table" then lu.level = nil end
        root.chars[key] = db
    end
    return db
end

-- Removes every saved character whose key doesn't follow the current rule
-- ("Full Name-Realm-RULESET"): first-name keys and keys without a ruleset, e.g. from older
-- versions. The logged-in character has already taken over its own old settings (MigrateKey);
-- every other character with a wrong key is gone and gets its entry back by logging in.
function UC.CleanCharacters()
    -- Only when the logged-in character's own key follows the rule. When the game
    -- did not tell the ruleset (no tag in the key), every other character's key would
    -- look "wrong" too, and all their settings would be deleted on each login.
    if type(UC.charKey) ~= "string" or not UC.charKey:match("^.-%-.*%-%u+$") then return end
    local roots = { UC.root }
    for _, addon in pairs(UC.CLASS_ADDONS or {}) do roots[#roots + 1] = _G[addon .. "DB"] end
    for _, info in pairs(UC.classes) do
        if info.savedVariable then roots[#roots + 1] = _G[info.savedVariable] end
    end
    if UC.global then roots[#roots + 1] = UC.global.profiles end
    local seen = {}
    for _, root in ipairs(roots) do
        if type(root) == "table" and type(root.chars) == "table" and not seen[root] then
            seen[root] = true
            local bad = {}
            for key in pairs(root.chars) do
                if key ~= UC.charKey and not key:match("^.-%-.*%-%u+$") then bad[#bad + 1] = key end
            end
            for _, key in ipairs(bad) do root.chars[key] = nil end
        end
    end
end

---------------------------------------------------------------------------
-- Profiles
--
-- Named sets of settings for the whole account, kept in UltimateCombatDB:
--   UltimateCombatDB.settingProfiles = { ["Name"] = { locked = ..., language = ...,
--                                                       modules = { ... } }, ... }
--   UltimateCombatDB.activeProfile   = { ["Name-Realm-RULESET"] = "Name", ... }
-- Each character uses one profile. Its live settings stay in UC.db (as
-- before); they are written into the profile whenever the game saves
-- (logout, reload) and before switching, and the profile is loaded into
-- UC.db on every login. So every change goes into the selected profile, and
-- characters sharing a profile share their settings.
-- A profile holds the modules of Ultimate Combat and of every class module
-- that used it (Ultimate Warrior, Ultimate Rogue): a Rogue saving into a
-- profile adds its Rogue modules and leaves the Warrior's there.
-- Not in a profile: who the character is, where its settings window was
-- left, and the data modules collect per character (module.charData).
---------------------------------------------------------------------------

local NOT_IN_PROFILE = {
    profile = true, class = true, label = true, lastSeen = true,
    settingsGroup = true, settingsPage = true, settingsScroll = true, settingsWinSize = true,
}
UC.PROFILE_DEFAULT = "Default"
UC.PROFILE_NAME_MAX = 48 -- bytes

local function ProfileStore()
    local g = UC.global or UltimateCombatDB
    if type(g) ~= "table" then return {}, {} end
    if type(g.settingProfiles) ~= "table" then g.settingProfiles = {} end
    if type(g.activeProfile) ~= "table" then g.activeProfile = {} end
    return g.settingProfiles, g.activeProfile
end

-- The settings of a character's db that belong in a profile.
local function ProfileSnapshot(db)
    local snap = {}
    for k, v in pairs(db) do
        if not NOT_IN_PROFILE[k] and k ~= "modules" then snap[k] = DeepCopy(v) end
    end
    snap.modules = {}
    for name, mdb in pairs(type(db.modules) == "table" and db.modules or {}) do
        if type(mdb) == "table" then
            local c = DeepCopy(mdb)
            for _, k in ipairs(CharData(name)) do c[k] = nil end
            snap.modules[name] = c
        end
    end
    return snap
end

local function Equal(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not Equal(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- Could this character's settings join a profile without changing anything
-- in it? (Same settings, at least for every module both have.)
local function SameSettings(snap, profile)
    for k, v in pairs(snap) do
        if k ~= "modules" and not Equal(v, profile[k]) then return false end
    end
    for k in pairs(profile) do
        if k ~= "modules" and snap[k] == nil then return false end
    end
    local pm = type(profile.modules) == "table" and profile.modules or {}
    for name, mdb in pairs(snap.modules) do
        if pm[name] ~= nil and not Equal(mdb, pm[name]) then return false end
    end
    return true
end

-- A new db for this character from a profile: the profile's settings, with
-- this character's identity, window state and collected data kept. Missing
-- settings are filled with the defaults when the modules start.
local function DbFromProfile(old, profile)
    local db = {}
    for k, v in pairs(profile) do
        if not NOT_IN_PROFILE[k] and k ~= "modules" then db[k] = DeepCopy(v) end
    end
    for k in pairs(NOT_IN_PROFILE) do db[k] = old[k] end
    db.profile = nil
    db.modules = {}
    for name, mdb in pairs(type(profile.modules) == "table" and profile.modules or {}) do
        if type(mdb) == "table" then db.modules[name] = DeepCopy(mdb) end
    end
    for name, mdb in pairs(type(old.modules) == "table" and old.modules or {}) do
        if type(mdb) == "table" then
            for _, k in ipairs(CharData(name)) do
                if mdb[k] ~= nil then
                    db.modules[name] = db.modules[name] or {}
                    db.modules[name][k] = DeepCopy(mdb[k])
                end
            end
        end
    end
    return db
end

-- "  Name  " -> "Name"; nil if empty.
function UC.CleanProfileName(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    if #name > UC.PROFILE_NAME_MAX then
        -- (cut in bytes without splitting a letter of Korean, Chinese, Russian ...)
        name = name:sub(1, UC.PROFILE_NAME_MAX)
        local lead = name:find("[\192-\255][\128-\191]*$")
        if lead then
            local b = name:byte(lead)
            local need = b >= 240 and 4 or b >= 224 and 3 or 2
            if #name - lead + 1 < need then name = name:sub(1, lead - 1) end
        end
    end
    return name
end

-- Names of all profiles, sorted.
function UC.ProfileNames()
    local profiles = ProfileStore()
    local list = {}
    for name in pairs(profiles) do list[#list + 1] = name end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end

function UC.ProfileExists(name)
    local profiles = ProfileStore()
    return name ~= nil and type(profiles[name]) == "table"
end

-- The profile of the logged-in character.
function UC.ActiveProfile()
    local _, active = ProfileStore()
    return UC.charKey and active[UC.charKey] or nil
end

-- Writes the live settings into the active profile (merged: modules of other
-- classes stay in it).
function UC.SaveProfile()
    if UC.profileSaveBlocked or type(UC.db) ~= "table" then return end
    local profiles = ProfileStore()
    local name = UC.ActiveProfile()
    if not name then return end
    local p = profiles[name]
    if type(p) ~= "table" then return end
    local snap = ProfileSnapshot(UC.db)
    local mods = type(p.modules) == "table" and p.modules or {}
    for k in pairs(p) do p[k] = nil end
    for k, v in pairs(snap) do p[k] = v end
    for n, mdb in pairs(snap.modules) do mods[n] = mdb end
    p.modules = mods
end

-- A name not used yet: "Name", "Name (2)", ...
local function FreeName(name)
    local profiles = ProfileStore()
    if not profiles[name] then return name end
    local i = 2
    while profiles[name .. " (" .. i .. ")"] do i = i + 1 end
    return name .. " (" .. i .. ")"
end

-- On login, before the modules start: the character's profile is loaded
-- into its db. Returns the db to use. fresh = the character had no
-- settings yet (it starts on "Default" when that exists).
local function LoadProfile(root, key, db, fresh)
    local profiles, active = ProfileStore()
    if not active[key] then
        -- the same character saved under another key: an older key, or the
        -- key with / without the ruleset tag (the game doesn't always tell it
        -- at login). Only taken when exactly one key fits.
        local found, count = nil, 0
        local base = key:match("^(.-%-.*)%-%u+$") -- (the key without its tag)
        for k, v in pairs(active) do
            if k ~= key and (k == base or (k:match("^(.-%-.*)%-%u+$") == key)) then
                found, count = v, count + 1
            end
        end
        if count == 1 then active[key] = found end
    end
    local name = active[key]
    if name and type(profiles[name]) ~= "table" then
        active[key] = nil -- (its profile was deleted: keeps its settings, gets a profile below)
        name = nil
    end
    if not name and fresh and type(profiles[UC.PROFILE_DEFAULT]) == "table" then
        name = UC.PROFILE_DEFAULT
        active[key] = name
    end
    if not name then return db end
    local new = DbFromProfile(db, profiles[name])
    root.chars[key] = new
    return new
end

-- After the modules started (their defaults are filled in): a character
-- without a profile gets one holding exactly its current settings, so
-- nothing is lost. The first one is "Default"; a character whose settings
-- match "Default" joins it, any other gets a profile named after it.
local function AssignProfile(key, db)
    local profiles, active = ProfileStore()
    if active[key] then return end
    local snap = ProfileSnapshot(db)
    local name = UC.PROFILE_DEFAULT
    if type(profiles[name]) == "table" and not SameSettings(snap, profiles[name]) then
        name = FreeName(UC.CleanProfileName(db.label) or UC.CleanProfileName(key) or "Profile")
    end
    profiles[name] = profiles[name] or {}
    active[key] = name
    UC.SaveProfile()
end

-- Makes dst hold the same as src while keeping every table dst already has
-- (frames and closures that hold on to a nested settings table, such as the
-- position of a combat text area, keep working). A nested table src doesn't
-- have is emptied, not dropped, so the defaults fill the same table later.
local function Refill(dst, src)
    for k, v in pairs(dst) do
        if src[k] == nil or type(src[k]) ~= type(v) then
            if type(v) == "table" and src[k] == nil then Refill(v, {}) else dst[k] = nil end
        end
    end
    for k, v in pairs(src) do
        if type(v) == "table" and type(dst[k]) == "table" then
            Refill(dst[k], v)
        else
            dst[k] = DeepCopy(v)
        end
    end
end

-- Switches the live settings to a profile without a reload: every module is
-- turned off, its settings table is refilled in place from the profile (so
-- anything holding on to the table keeps working), then the modules start
-- again with their new settings and every movable frame goes to its saved
-- position. skipSave = the current settings are not saved first.
function UC:ApplyProfile(name, skipSave)
    local profiles, active = ProfileStore()
    if type(profiles[name]) ~= "table" or type(UC.db) ~= "table" then return false end
    if not skipSave then UC.SaveProfile() end
    active[UC.charKey] = name
    local db = UC.db
    local new = DbFromProfile(db, profiles[name])

    -- move mode and tests end; every running module stops
    if not db.locked then UC:SetLocked(true, true) end
    for _, n in ipairs(UC.moduleOrder) do
        local m = UC.modules[n]
        if m.moving and m.SetMoving then pcall(m.SetMoving, m, false) end
        if m.SetTest then pcall(m.SetTest, m, false) end
        if m.enabled then
            m.enabled = false
            if m.Disable then
                local ok, err = pcall(m.Disable, m)
                if not ok then local h = geterrorhandler(); if h then h(err) end end
            end
        end
    end
    UC.testMode = false

    -- the new settings, into the same tables
    Refill(db, new)
    CopyDefaults(defaults, db)
    local mods = db.modules
    if UC.root and type(UC.root.chars) == "table" then UC.root.chars[UC.charKey] = db end
    UC.profileSaveBlocked = nil

    UC.ApplyLanguage(db.language and db.language ~= "auto" and db.language or GetLocale())

    for _, n in ipairs(UC.moduleOrder) do
        local m = UC.modules[n]
        mods[n] = mods[n] or {}
        CopyDefaults(m.defaults or {}, mods[n])
        m.db = mods[n]
        local ok, err = pcall(function()
            if m.db.enabled ~= false then
                m.enabled = true
                if m.Enable then m:Enable() end
                if m.SetLocked then m:SetLocked(db.locked) end
            elseif m.OnLoadDisabled then
                m:OnLoadDisabled()
            end
        end)
        if not ok then local h = geterrorhandler(); if h then h(err) end end
    end

    -- frames to the positions of the new profile
    for frame, fdb in pairs(UC.movables) do
        local p = type(fdb) == "table" and fdb.point
        if type(p) == "table" and p[1] then
            pcall(function()
                frame:ClearAllPoints()
                frame:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
            end)
        end
    end
    for _, n in ipairs(UC.moduleOrder) do
        local m = UC.modules[n]
        if m.enabled and m.ApplySettings then pcall(m.ApplySettings, m) end
    end
    UC:Print(string.format(UC.L.PROFILE_SWITCHED, name))
    return true
end

-- New profile with default settings, made active. Returns true, or false
-- and "EMPTY" / "EXISTS".
function UC:CreateProfile(name)
    name = UC.CleanProfileName(name)
    if not name then return false, "EMPTY" end
    local profiles = ProfileStore()
    if profiles[name] then return false, "EXISTS" end
    UC.SaveProfile()
    profiles[name] = {}
    UC:ApplyProfile(name, true)
    return true
end

-- The active profile back to the default settings.
function UC:ResetProfile(name)
    local profiles = ProfileStore()
    if type(profiles[name]) ~= "table" then return false end
    profiles[name] = {}
    return UC:ApplyProfile(name, true)
end

-- Switches to another profile.
function UC:SwitchProfile(name)
    local _, active = ProfileStore()
    if name == active[UC.charKey] then return false end
    return UC:ApplyProfile(name)
end

-- Renames a profile (for every character using it). No reload needed.
function UC:RenameProfile(old, new)
    new = UC.CleanProfileName(new)
    if not new then return false, "EMPTY" end
    local profiles, active = ProfileStore()
    if type(profiles[old]) ~= "table" then return false end
    if new == old then return true end
    if profiles[new] then return false, "EXISTS" end
    profiles[new], profiles[old] = profiles[old], nil
    for k, v in pairs(active) do if v == old then active[k] = new end end
    return true
end

-- Deletes the active profile and switches to another one (the first left).
-- Returns the profile switched to.
-- Other characters that used it keep their settings and get a profile of
-- their own on their next login.
function UC:DeleteActiveProfile()
    local profiles, active = ProfileStore()
    local name = active[UC.charKey]
    if not name then return nil end
    local nextName
    for _, n in ipairs(UC.ProfileNames()) do
        if n ~= name then nextName = n; break end
    end
    if not nextName then return nil end -- (the last profile can't be deleted)
    profiles[name] = nil
    for k, v in pairs(active) do if v == name then active[k] = nil end end
    UC:ApplyProfile(nextName, true)
    return nextName
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------

-- Every table in a class module's saved settings that may hold an old
-- combat text backup.
local function SettingsTables(root)
    local list = {}
    if type(root) ~= "table" then return list end
    list[#list + 1] = root
    if type(root.legacy) == "table" then list[#list + 1] = root.legacy end
    if type(root.chars) == "table" then
        for _, db in pairs(root.chars) do
            if type(db) == "table" then list[#list + 1] = db end
        end
    end
    return list
end

-- The game's combat text settings are stored for the whole account, so
-- their backup lives in UltimateCombatDB. Before the split each class
-- module kept its own copy: take it over once.
local function MigrateCombatTextBackup()
    local backup = UC.global.savedCVars
    for _, info in pairs(UC.classes) do
        for _, db in ipairs(SettingsTables(_G[info.savedVariable])) do
            local ct = type(db.modules) == "table" and db.modules.CombatText
            if type(ct) == "table" and type(ct.savedCVars) == "table" then
                if next(ct.savedCVars) ~= nil and next(backup) == nil then
                    for k, v in pairs(ct.savedCVars) do backup[k] = v end
                end
                ct.savedCVars = nil
            end
        end
    end
end

-- First login after the update: load every installed class module once,
-- so the combat text backup an old version left in its settings is found
-- even on a character of another class. Later logins load only yours.
local function MigrateOnce()
    if UC.global.classModulesChecked then return end
    for class in pairs(UC.CLASS_ADDONS) do UC:LoadClassModule(class) end
    MigrateCombatTextBackup()
    UC.global.classModulesChecked = true
end

-- Is this class module's version one this core can work with?
local function Compatible(info)
    local api = tonumber(info.api) or 0
    if api > UC.API then
        UC:Print(string.format(UC.L.CLASS_NEEDS_NEWER_CORE, info.title or info.addon or "?"))
        return false
    elseif api < UC.API_MIN then
        UC:Print(string.format(UC.L.CLASS_TOO_OLD, info.title or info.addon or "?"))
        return false
    end
    return true
end

-- Stands in for a class module on characters that have none (no module for
-- the class, or it isn't installed / enabled): the shared features run with
-- the game's class colour and no class extras.
local function GenericInfo(class)
    local c = (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
    local r, g, b = 0.90, 0.80, 0.50
    if c and c.r then r, g, b = c.r, c.g, c.b end
    return {
        token = class or "NONE", generic = true,
        addon = ADDON_NAME, title = "Ultimate Combat", version = UC.version,
        color = string.format("%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)),
        rgb = { r, g, b },
    }
end

-- Where the settings of the characters live: the class module's saved
-- table, or Ultimate Combat's own for characters without a class module.
local function SettingsRoot(info)
    if info.generic then
        UC.global.profiles = UC.global.profiles or {}
        return UC.global.profiles
    end
    local root = _G[info.savedVariable]
    if type(root) ~= "table" then
        root = {}
        _G[info.savedVariable] = root
    end
    return root
end

local function StartClass(info)
    local root = SettingsRoot(info)
    ConvertRoot(root)
    UC.root = root
    UC.class = info
    UC.color = info.color or UC.color
    UC.rgb = info.rgb or UC.rgb

    -- Shared features first, then the class's own modules.
    local list = UC.classModules[info.token]
    for _, name in ipairs(list and list.order or {}) do
        if not UC.modules[name] then table.insert(UC.moduleOrder, name) end
        UC.modules[name] = list.byName[name]
    end

    UC.charKey = UC.CharacterKey()
    MigrateKey(root, UC.charKey, OldCharacterKeys())
    local fresh = type(root.chars[UC.charKey]) ~= "table"
    local db = CharacterSettings(root, UC.charKey)
    db = LoadProfile(root, UC.charKey, db, fresh) -- (the settings of the character's profile)
    CopyDefaults(defaults, db)
    db.class = UC.playerClass -- (the class of this character: a copy from another class keeps its own class modules)
    db.lastSeen = time()      -- (which of two keys of one character is the newer)
    db.label = UC.CharacterLabel() -- (a readable name, e.g. for the profile made from its settings)
    if C_Timer and C_Timer.After then C_Timer.After(3, function() db.label = UC.CharacterLabel() end) end
    UC.db = db
    UC.CleanCharacters()

    -- Language chosen in the settings ("Languages" tab).
    UC.ApplyLanguage(db.language and db.language ~= "auto" and db.language or GetLocale())

    for _, name in ipairs(UC.moduleOrder) do
        local m = UC.modules[name]
        db.modules[name] = db.modules[name] or {}
        CopyDefaults(m.defaults or {}, db.modules[name])
        m.db = db.modules[name]
        if m.db.enabled ~= false then
            m.enabled = true
            local ok, err = pcall(function()
                if m.Enable then m:Enable() end
                if m.SetLocked then m:SetLocked(db.locked) end
            end)
            if not ok then local h = geterrorhandler(); if h then h(err) end end
        elseif m.OnLoadDisabled then
            -- (a module that is off for this character may still have to undo what another character did)
            local ok, err = pcall(m.OnLoadDisabled, m)
            if not ok then local h = geterrorhandler(); if h then h(err) end end
        end
    end
    AssignProfile(UC.charKey, db) -- (a character without a profile yet: its settings become one)

    if info.generic then
        UC:Print(string.format(UC.L.LOADED, UC.version))
    else
        UC:Print(string.format(UC.L.LOADED_CLASS, info.title or info.addon, info.version or "?", UC.version))
    end
    UC:Print("|cffff8000" .. UC.L.ALPHA_NOTE .. "|r")
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("PLAYER_LOGOUT") -- (also on a reload: the settings go into the active profile)
-- Diagnostics: if the game ever forbids something, say exactly what in chat.
-- (ADDON_ACTION_BLOCKED is reported by the frame near the top of this file, at
-- most twice per session: handling it here too printed every block twice.)
loader:RegisterEvent("ADDON_ACTION_FORBIDDEN")

loader:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_ACTION_FORBIDDEN" then
        local ours = arg1 == ADDON_NAME
        for _, addon in pairs(UC.CLASS_ADDONS) do if arg1 == addon then ours = true end end
        if ours then UC:Print(string.format(UC.L.BLOCKED, tostring(arg2)) .. " [" .. tostring(arg1) .. "]") end
        return
    end

    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        UltimateCombatDB = UltimateCombatDB or {}
        CopyDefaults(globalDefaults, UltimateCombatDB)
        UC.global = UltimateCombatDB

    elseif event == "PLAYER_LOGIN" then
        local _, class = UnitClass("player")
        UC.playerClass = class
        UC.global = UC.global or UltimateCombatDB or {}
        MigrateOnce()

        -- The class module, if there is one for this class and it loads;
        -- otherwise Ultimate Combat runs on its own (shared features only).
        local info
        if UC.CLASS_ADDONS[class] then
            local loaded, reason = UC:LoadClassModule(class)
            if loaded and UC.classes[class] and Compatible(UC.classes[class]) then
                info = UC.classes[class]
            elseif not loaded and reason == "DISABLED" then
                UC:Print(string.format(UC.L.CLASS_MODULE_DISABLED, UC.CLASS_ADDONS[class]))
            elseif not loaded and reason ~= "MISSING" then
                UC:Print(string.format(UC.L.CLASS_MODULE_FAILED, UC.CLASS_ADDONS[class], tostring(reason)))
            end
        end
        StartClass(info or GenericInfo(class))

    elseif event == "PLAYER_LOGOUT" then
        UC.SaveProfile()
    end
end)

---------------------------------------------------------------------------
-- Slash commands: /uc (and each class module's own, e.g. /uw, /ur)
---------------------------------------------------------------------------

SLASH_ULTIMATECOMBAT1 = "/uc"
SLASH_ULTIMATECOMBAT2 = "/ultimatecombat"

-- Debug commands: their output opens in a window instead of the chat.
-- /uc charinfo: what the game says about this character's names and ruleset
-- (to label characters as "First Last - Ruleset" for the profile names).
function UC.PrintCharInfo()
    local function V(v)
        if UC.IsSecret(v) then return "(hidden)" end
        if v == nil then return "nil" end
        return tostring(v)
    end
    local function Try(label, fn, ...)
        local r = { pcall(fn, ...) }
        if not r[1] then UC:Print("  " .. label .. ": error"); return end
        local out = {}
        for i = 2, #r do out[#out + 1] = V(r[i]) end
        if #r == 1 then out[1] = "(nothing)" end
        UC:Print("  " .. label .. ": " .. table.concat(out, " | "))
    end
    UC:Print("character key: " .. tostring(UC.charKey))
    Try("UnitName", UnitName, "player")
    if UnitFullName then Try("UnitFullName", UnitFullName, "player") end
    if GetUnitName then
        Try("GetUnitName(true)", GetUnitName, "player", true)
        Try("GetUnitName(false)", GetUnitName, "player", false)
    end
    if UnitPVPName then Try("UnitPVPName", UnitPVPName, "player") end
    if UnitNameUnmodified then Try("UnitNameUnmodified", UnitNameUnmodified, "player") end
    if GetRealmName then Try("GetRealmName", GetRealmName) end
    if GetNormalizedRealmName then Try("GetNormalizedRealmName", GetNormalizedRealmName) end
    if GetCurrentRegionName then Try("GetCurrentRegionName", GetCurrentRegionName) end
    if C_GameRules and C_GameRules.GetCurrentGameModeDisplayInfo then
        local ok, info = pcall(C_GameRules.GetCurrentGameModeDisplayInfo)
        if ok and type(info) == "table" and not UC.IsSecret(info) then
            for k, v in pairs(info) do
                if type(v) == "string" or type(v) == "number" or type(v) == "boolean" then
                    UC:Print("  game mode." .. tostring(k) .. ": " .. V(v))
                end
            end
        end
    end
    UC:Print("  ruleset tag: " .. tostring(UC.Ruleset()) .. ", label: " .. tostring(UC.CharacterLabel()))
    -- the game modes by record ID (to find which one is which ruleset)
    local G = C_GameRules
    if G then
        local rid
        if G.GetCurrentGameModeRecordID then
            local ok, v = pcall(G.GetCurrentGameModeRecordID)
            if ok then rid = v end
        end
        local function Mode(id)
            Try("mode " .. V(id) .. " glue name", G.GetGameModeGlueScreenName or function() end, id)
            if G.GetGameModeDisplayInfoByRecordID then
                local ok, info = pcall(G.GetGameModeDisplayInfoByRecordID, id)
                if ok and type(info) == "table" and not UC.IsSecret(info) then
                    local parts = {}
                    for k, v in pairs(info) do
                        if type(v) == "string" then parts[#parts + 1] = tostring(k) .. "=" .. V(v) end
                    end
                    UC:Print("  mode " .. V(id) .. " info: " .. (#parts > 0 and table.concat(parts, ", ") or "(no text)"))
                end
            end
            if G.GetGameModePromoGlobalString then Try("mode " .. V(id) .. " promo", G.GetGameModePromoGlobalString, id) end
        end
        if rid then Mode(rid) end
        if G.GetNumDisplayedGameModes and G.GetDisplayedGameModeRecordIDAtIndex then
            local okN, n = pcall(G.GetNumDisplayedGameModes)
            for i = 1, (okN and type(n) == "number") and n or 0 do
                local ok, id = pcall(G.GetDisplayedGameModeRecordIDAtIndex, i)
                if ok and id ~= nil and id ~= rid then Mode(id) end
            end
        end
    end
    if Enum and type(Enum.GameRule) == "table" then
        local parts = {}
        for k, v in pairs(Enum.GameRule) do
            local on = "?"
            if C_GameRules and C_GameRules.IsGameRuleActive then
                local ok, r = pcall(C_GameRules.IsGameRuleActive, v)
                on = ok and V(r) or "error"
            end
            parts[#parts + 1] = tostring(k) .. "=" .. tostring(v) .. (on == "true" and " (ACTIVE)" or "")
        end
        table.sort(parts)
        UC:Print("  Enum.GameRule: " .. table.concat(parts, ", "))
    else
        UC:Print("  Enum.GameRule: not there")
    end
    if Enum and Enum.GameMode then
        local parts = {}
        for k, v in pairs(Enum.GameMode) do parts[#parts + 1] = tostring(k) .. "=" .. tostring(v) end
        table.sort(parts)
        UC:Print("  Enum.GameMode: " .. table.concat(parts, ", "))
    end
    -- game functions whose name hints at a ruleset / last name / realm type
    local words = { "ruleset", "lastname", "surname", "realmtype", "realmrule", "gamemode", "pvprealm", "rprealm" }
    local found, n = {}, 0
    local function Check(name, f, owner)
        local low = name:lower()
        for _, w in ipairs(words) do
            if low:find(w, 1, true) then
                n = n + 1
                if n <= 40 then
                    local full = (owner and (owner .. ".") or "") .. name
                    if name:find("^Get") or name:find("^Is") or name:find("^Has") then
                        Try(full .. "()", f)
                    else
                        UC:Print("  " .. full .. " (exists)")
                    end
                end
                return
            end
        end
    end
    for k, v in pairs(_G) do
        if type(k) == "string" then
            if type(v) == "function" then Check(k, v)
            elseif type(v) == "table" and k:find("^C_") then
                for k2, v2 in pairs(v) do
                    if type(k2) == "string" and type(v2) == "function" then Check(k2, v2, k) end
                end
            end
        end
    end
    if n == 0 then UC:Print("  no function with a ruleset / last name hint found") end
end

-- /uc perf: which part of the addon takes the time when the game stutters. The first
-- call starts measuring, the second one shows the result. The handlers of our frames
-- are wrapped only while it runs, so it costs nothing the rest of the time.
do
    local SPIKE = 5       -- ms in one frame that count as a spike (as in the game's own profiler)
    local KEEP = 12       -- the worst frames that are listed
    local perf
    local function Metric(name)
        local id = Enum and Enum.AddOnProfilerMetric and Enum.AddOnProfilerMetric[name]
        if not id or not C_AddOnProfiler or not C_AddOnProfiler.GetAddOnMetric then return nil end
        local ok, v = pcall(C_AddOnProfiler.GetAddOnMetric, "UltimateCombat", id)
        return ok and type(v) == "number" and not UC.IsSecret(v) and v or nil
    end
    local function Close(frame) -- a frame is over: is it one of the worst?
        if not frame or frame.total < 1 then return end
        local w = perf.worst
        w[#w + 1] = frame
        table.sort(w, function(a, b) return a.total > b.total end)
        w[KEEP + 1] = nil
    end
    local function Note(label, ms)
        local now = GetTime()
        if not perf.now or perf.now.t ~= now then
            Close(perf.now)
            if perf.now and perf.now.total >= SPIKE then perf.spikes = perf.spikes + 1 end
            perf.now = { t = now, total = 0, parts = {}, count = {} }
        end
        local f = perf.now
        f.total = f.total + ms
        f.parts[label] = (f.parts[label] or 0) + ms
        f.count[label] = (f.count[label] or 0) + 1
        local a = perf.areas[label]
        if not a then a = { n = 0, sum = 0, max = 0 }; perf.areas[label] = a end
        a.n, a.sum = a.n + 1, a.sum + ms
        if ms > a.max then a.max = ms end
    end
    local function Wrap(label, frame, script)
        local old = frame:GetScript(script)
        if not old then return end
        local new = function(self, ...)
            local t = debugprofilestop()
            old(self, ...)
            local ms = debugprofilestop() - t
            if not perf then return end
            local event = script == "OnEvent" and ... or nil
            Note(label .. (type(event) == "string" and (" " .. event) or ""), ms)
        end
        frame:SetScript(script, new)
        perf.wrapped[#perf.wrapped + 1] = { frame = frame, script = script, old = old, new = new }
    end
    local function Text(frame)
        local list = {}
        for label in pairs(frame.parts) do list[#list + 1] = label end
        table.sort(list, function(a, b) return frame.parts[a] > frame.parts[b] end)
        local out = {}
        for i = 1, math.min(4, #list) do
            out[i] = string.format("%s %.1f (%dx)", list[i], frame.parts[list[i]], frame.count[list[i]])
        end
        return table.concat(out, ", ")
    end

    function UC:PerfRunning() return perf ~= nil end
    function UC:PerfStart()
        if not debugprofilestop then UC:Print("No timer in this client."); return end
        perf = { start = GetTime(), areas = {}, worst = {}, wrapped = {}, spikes = 0,
                 over5 = Metric("CountTimeOver5Ms"), over10 = Metric("CountTimeOver10Ms") }
        for label, frame in pairs(UC.perfFrames) do
            Wrap(label, frame, "OnEvent"); Wrap(label, frame, "OnUpdate")
        end
        UC:Print("Measuring. Play until the game stutters, then type /uc perf again.")
    end
    function UC:PerfReport()
        local p = perf
        for _, w in ipairs(p.wrapped) do
            -- (a handler that was set anew in the meantime stays)
            if w.frame:GetScript(w.script) == w.new then w.frame:SetScript(w.script, w.old) end
        end
        Close(p.now)
        if p.now and p.now.total >= SPIKE then p.spikes = p.spikes + 1 end
        perf = nil
        UC:Print(string.format("Ultimate Combat %s, measured %.0f seconds", tostring(UC.version), GetTime() - p.start))
        UC:Print(string.format("frames over %d ms: %d seen here", SPIKE, p.spikes))
        local o5, o10, peak = Metric("CountTimeOver5Ms"), Metric("CountTimeOver10Ms"), Metric("PeakTime")
        if o5 and p.over5 then
            UC:Print(string.format("game's profiler: %d over 5 ms, %d over 10 ms in this time; peak since login %.1f ms",
                o5 - p.over5, (o10 or 0) - (p.over10 or 0), peak or 0))
        end
        for _, fn in ipairs(UC.perfStats) do
            local ok, line = pcall(fn)
            if ok and line then UC:Print(line) end
        end
        UC:Print(" ")
        UC:Print("Worst frames (ms):")
        for i, f in ipairs(p.worst) do
            UC:Print(string.format("%2d. %.1f at %.0f s: %s", i, f.total, f.t - p.start, Text(f)))
        end
        if #p.worst == 0 then UC:Print("none over 1 ms") end
        UC:Print(" ")
        UC:Print("Parts (total ms, calls, longest call):")
        local list = {}
        for label in pairs(p.areas) do list[#list + 1] = label end
        table.sort(list, function(a, b) return p.areas[a].sum > p.areas[b].sum end)
        for i = 1, math.min(25, #list) do
            local a = p.areas[list[i]]
            UC:Print(string.format("%s: %.1f, %d, %.2f", list[i], a.sum, a.n, a.max))
        end
    end
end

local LOGGED = { plateparts = "Nameplate parts", castinfo = "Cast bar", levelcolor = "Level colour",
                 cdm = "Cooldown manager", ccinfo = "Crowd control", ctcvars = "Combat text settings", skills = "Weapon skills",
                 racials = "Racials", charinfo = "Character info", fontinfo = "Combat font" }
local HandleSlashInner
function UC.HandleSlash(input)
    local cmd = (input or ""):lower():match("^(%S*)")
    if cmd == "perf" then
        if not UC:PerfRunning() then return UC:PerfStart() end
        return UC:RunLogged("Performance", UC.PerfReport, UC)
    end
    if LOGGED[cmd] and not UC.logBuffer then return UC:RunLogged(LOGGED[cmd], HandleSlashInner, input) end
    return HandleSlashInner(input)
end

HandleSlashInner = function(input)
    local L = UC.L
    if not UC.class then
        UC:Print(L.NO_CLASS_MODULE)
        return
    end
    local cmd, arg = (input or ""):lower():match("^(%S*)%s*(.-)$")
    local extra = UC.class.commands or {}

    if cmd == "lock" then
        UC:SetLocked(true)
    elseif cmd == "unlock" then
        UC:SetLocked(false)
    elseif cmd == "list" then
        for _, name in ipairs(UC.moduleOrder) do
            local m = UC.modules[name]
            UC:Print(name .. ": " .. (m.enabled and "|cff00ff00" .. L.ON .. "|r" or "|cffff0000" .. L.OFF .. "|r"))
        end
    elseif cmd == "toggle" and arg ~= "" then
        for _, name in ipairs(UC.moduleOrder) do
            if name:lower() == arg then
                if UC.modules[name].enabled then UC:DisableModule(name) else UC:EnableModule(name) end
                UC:Print(string.format(UC.modules[name].enabled and L.MODULE_ENABLED or L.MODULE_DISABLED, name))
                if UC.RefreshSettings then UC:RefreshSettings() end
                return
            end
        end
        UC:Print(string.format(L.UNKNOWN_MODULE, arg))
    elseif cmd == "plateparts" then
        local np = UC.modules.Nameplates
        if np and np.PrintParts then np:PrintParts(arg == "all") end
    elseif cmd == "debufffilter" then
        local np = UC.modules.Nameplates
        if np and np.SetDebuffFilter then np:SetDebuffFilter(input:match("^%S+%s*(.*)$")) end
    elseif cmd == "charinfo" then
        UC.PrintCharInfo()
    elseif cmd == "fontinfo" then
        if UC.CombatFont and UC.CombatFont.Report then UC.CombatFont.Report() end
    elseif cmd == "racials" then
        local ra = UC.modules.Racials
        if ra and ra.Report then ra:Report() end
    elseif cmd == "ccinfo" then
        local np = UC.modules.Nameplates
        if np and np.PrintCC then np:PrintCC() end
    elseif cmd == "castinfo" then
        local np = UC.modules.Nameplates
        if np and np.PrintCast then np:PrintCast() end
    elseif cmd == "levelcolor" then
        local np = UC.modules.Nameplates
        if np and np.PrintLevelInfo then np:PrintLevelInfo() end
    elseif cmd == "cdm" then
        -- Short look at the game's cooldown manager (to read aura cooldowns from it): a few lines.
        local function Show(v) if v == nil then return "-" end return UC.IsSecret(v) and "hidden" or tostring(v) end
        local names = {}
        if C_CooldownViewer then
            for k in pairs(C_CooldownViewer) do names[#names + 1] = tostring(k) end
            table.sort(names)
        end
        UC:Print("Cooldown manager API: " .. (#names > 0 and table.concat(names, ", ") or "none"))
        for _, name in ipairs({ "EssentialCooldownViewer", "UtilityCooldownViewer", "BuffIconCooldownViewer", "BuffBarCooldownViewer" }) do
            local ok, err = pcall(function()
                local f = _G[name]
                if not f then UC:Print(name .. ": missing"); return end
                local items = f.GetItemFrames and f:GetItemFrames() or { f:GetChildren() }
                local it = items[1]
                local info = ""
                if it then
                    info = string.format(", first: cooldownID %s, spellID %s, aura %s, cooldown frame %s",
                        Show(it.cooldownID), Show(it.spellID), Show(it.auraInstanceID), (it.Cooldown or it.cooldown) and "yes" or "no")
                end
                UC:Print(string.format("%s: %s, %d icons%s", name, f:IsShown() and "shown" or "hidden", #items, info))
            end)
            if not ok then UC:Print(name .. ": error " .. tostring(err):gsub("^.*:%d+: ", "")) end
        end
    elseif cmd == "ctcvars" then
        local ct = UC.modules.CombatText
        if ct and ct.PrintCVars then ct:PrintCVars() end
    elseif cmd == "killdebug" then
        UC.killDebug = not UC.killDebug
        UC:Print("Kill debug " .. (UC.killDebug and "ON - target an enemy and fight" or "OFF"))
    elseif cmd == "debug" then
        -- Prints every hit on your target and how the combat text judged it.
        local ct = UC.modules.CombatText
        if ct and ct.db then
            ct.db.debug = not ct.db.debug
            UC:Print("Combat text debug " .. (ct.db.debug and "ON" or "OFF"))
        end
    elseif cmd == "skills" then
        -- What the weapon skill bars know for this character.
        local ws = UC.modules.WeaponSkill
        if arg == "reset" then
            if ws and ws.known then
                for k in pairs(ws.known) do ws.known[k] = nil end
                UC:Print("Weapon skill values of this character cleared.")
            end
        elseif ws and ws.Report then
            ws:Report()
        end
    elseif cmd == "config" or cmd == "settings" then
        UC:ToggleSettings()
    elseif cmd == "minimap" then
        if UC.modules.Minimap.enabled then UC:DisableModule("Minimap") else UC:EnableModule("Minimap") end
        UC:Print(UC.modules.Minimap.enabled and L.MINIMAP_SHOWN or L.MINIMAP_HIDDEN)
        if UC.RefreshSettings then UC:RefreshSettings() end
    elseif cmd == "changelog" then
        if UC.ShowChangelog then UC.ShowChangelog() else UC:Print("Changelog: Changelog.lua is not loaded.") end
    elseif cmd == "changeloginfo" then
        if UC.ChangelogInfo then UC.ChangelogInfo() else UC:Print("Changelog: Changelog.lua is not loaded.") end
    elseif cmd == "version" then
        UC:Print(string.format("Ultimate Combat %s, %s %s", UC.version,
            UC.class.title or UC.class.addon, UC.class.version or "?"))
    elseif cmd == "reset" then
        -- Settings of this character only (Ultimate Combat itself only
        -- keeps the combat text backup, which must survive a reset). An empty
        -- table, not nil: nil would start over from the old shared settings.
        -- The selected profile starts over from the defaults, right away.
        -- (Data the modules collect, like the crit record, stays.)
        local name = UC.ActiveProfile()
        if name and UC:ResetProfile(name) then
            UC:Print(string.format(L.RESET_DONE, name))
            if UC.RefreshSettings then UC:RefreshSettings() end
        end
    elseif cmd ~= "" and extra[cmd] then
        extra[cmd](arg)
    else
        UC:Print(L.COMMANDS)
        UC:Print("  /uc config  - " .. L.CMD_CONFIG)
        UC:Print("  /uc unlock  - " .. L.CMD_UNLOCK)
        UC:Print("  /uc lock    - " .. L.CMD_LOCK)
        UC:Print("  /uc list    - " .. L.CMD_LIST)
        UC:Print("  /uc toggle <module> - " .. L.CMD_TOGGLE)
        UC:Print("  /uc minimap - " .. L.CMD_MINIMAP)
        for _, h in ipairs(UC.class.help or {}) do
            UC:Print("  /uc " .. h[1] .. " - " .. (L[h[2]] or h[2]))
        end
        UC:Print("  /uc reset   - " .. L.CMD_RESET)
    end
end

SlashCmdList.ULTIMATECOMBAT = function(input) UC.HandleSlash(input) end
