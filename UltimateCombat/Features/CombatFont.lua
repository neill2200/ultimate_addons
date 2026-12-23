-- Ultimate Combat - Combat text font
-- The font of the combat text: Ultimate Combat's own (Features\CombatText.lua
-- reads CF.PreviewFont()) and the game's own floating combat text, and the size
-- of the game's numbers. Switching the game's text on/off is CombatText.lua's job.
--
--   font  The game reads DAMAGE_TEXT_FONT (numbers above your targets) when
--         the world loads, so the choice is set as early as possible (our own
--         ADDON_LOADED) and again on login. A different font shows after
--         logging out to the character screen and back in. The text over your
--         own character (CombatTextFont) changes right away (see CF.ApplyFont).
--   size  The game's own text scale setting (a CVar, saved by the game).
--
-- The choice is stored for the whole account (UltimateCombatDB.combatFont),
-- because it has to be known before any character settings are loaded.
--
-- Bundled fonts (Media\Fonts) are all under the SIL Open Font License 1.1;
-- the licence texts are next to them.

local ADDON_NAME, UC = ...

local CF = {}
UC.CombatFont = CF

local FONT_DIR = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\Fonts\\"

-- cyrillic: the font has Russian letters. None of them has Korean or Chinese.
-- game: a font of the game itself (the same ones the Announcer offers); the
-- client has its own versions for its language. nameKey: its name in UC.L.
CF.FONTS = {
    { key = "skurri",   nameKey = "S_FONT_COMBAT",   file = "Fonts\\SKURRI.TTF", game = true },
    { key = "morpheus", nameKey = "S_FONT_WARCRAFT", file = "Fonts\\MORPHEUS.TTF", game = true },
    { key = "cinzel", name = "Cinzel Decorative", file = FONT_DIR .. "CinzelDecorative-Bold.ttf" },
    { key = "russo",  name = "Russo One",         file = FONT_DIR .. "RussoOne-Regular.ttf", cyrillic = true },
    { key = "bebas",  name = "Bebas Neue",        file = FONT_DIR .. "BebasNeue-Regular.ttf" },
}

CF.SIZE_MIN, CF.SIZE_MAX, CF.SIZE_STEP = 0.5, 2.5, 0.1

-- Names of the text scale setting; newer clients renamed some of them.
local SIZE_CVARS = {
    "WorldTextScale_v2", "WorldTextScale",
    "floatingCombatTextScale_v2", "floatingCombatTextScale",
}

-- The game's fonts before we changed anything ("Game default" puts them back).
local IsSecret = UC.IsSecret or function() return false end
local function Plain(v) if not IsSecret(v) and type(v) == "string" and v ~= "" then return v end end
local ORIGINAL_DAMAGE = Plain(_G.DAMAGE_TEXT_FONT)
local ORIGINAL_COMBAT = Plain(_G.COMBAT_TEXT_FONT)
local SELF_TEXT_OBJECTS = { "CombatTextFont", "CombatTextFontOutline" }
local SELF_TEXT_SIZE = 25
local selfOriginalPath = {} -- [name] = the game's font file, read before our first change
local selfOutline = {}      -- [name] = its outline flags ("" if none)
local selfOriginalSpacing = {} -- [name] = its letter spacing before our first change

-- Only the outline part of a flags string ("OUTLINE, THICKOUTLINE, FILTER" -> "OUTLINE,THICKOUTLINE").
local function OutlineFlags(flags)
    local kept = {}
    for token in tostring(flags or ""):gmatch("[^,]+") do
        token = token:match("^%s*(.-)%s*$"):upper()
        if token == "OUTLINE" or token == "THICKOUTLINE" or token == "MONOCHROME" then
            kept[#kept + 1] = token
        end
    end
    return table.concat(kept, ",")
end
local changedGlobals -- true while DAMAGE_TEXT_FONT/COMBAT_TEXT_FONT hold our font

local function DB()
    local g = UltimateCombatDB
    if type(g) ~= "table" then return { font = "default" } end
    if type(g.combatFont) ~= "table" then g.combatFont = { font = "default" } end
    return g.combatFont
end

-- Can this font show the letters of the game's language?
function CF.Usable(font)
    if font.game then return true end
    local loc = GetLocale()
    if loc == "koKR" or loc == "zhCN" or loc == "zhTW" then return false end
    if loc == "ruRU" then return font.cyrillic and true or false end
    return true
end

function CF.AllUsable()
    for _, f in ipairs(CF.FONTS) do if not CF.Usable(f) then return false end end
    return true
end

local function Selected()
    local key = DB().font
    for _, f in ipairs(CF.FONTS) do
        if f.key == key and CF.Usable(f) then return f end
    end
end

function CF.GetFontKey()
    local f = Selected()
    return f and f.key or "default"
end

-- Puts the chosen font (or the game's own) into the game's font settings.
function CF.ApplyFont()
    local f = Selected()
    -- "Game default" leaves the game's font settings untouched (an addon
    -- writing them, even with the same value, is not needed), unless we
    -- changed them earlier in this session and have to put them back.
    if f or changedGlobals then
        -- back to exactly what the game had, also "nothing" (COMBAT_TEXT_FONT
        -- does not exist on every client)
        _G.DAMAGE_TEXT_FONT = f and f.file or ORIGINAL_DAMAGE
        _G.COMBAT_TEXT_FONT = f and f.file or ORIGINAL_COMBAT
        changedGlobals = f and true or nil
    end

    -- Text over your own character (CombatTextFont, CombatTextFontOutline).
    -- Their GetFont() reports an inherited size (over 100) and the flags
    -- FILTER, FIXEDHEIGHT. Writing that back with another font spaces the
    -- letters far apart ("O v e r p o w e r"). Set as the game's combat text
    -- was meant to be: size 25, only the outline flags, spacing 0. "Game
    -- default" never touches them. Going back to it after a font was picked
    -- puts the game's own font file, outline and spacing back. Its original
    -- size/flag tuple is NOT written back: that is exactly what spaces the
    -- letters out. The untouched original returns after a relog.
    for _, name in ipairs(SELF_TEXT_OBJECTS) do
        local obj = _G[name]
        if (f or selfOutline[name] ~= nil)
           and type(obj) == "table" and type(obj.GetFont) == "function" and type(obj.SetFont) == "function" then
            if selfOutline[name] == nil then
                local ok, path, _, flags = pcall(obj.GetFont, obj)
                if ok and Plain(path) and not IsSecret(flags) then
                    selfOriginalPath[name] = path
                    selfOutline[name] = OutlineFlags(flags)
                    if type(obj.GetSpacing) == "function" then
                        local okS, spacing = pcall(obj.GetSpacing, obj)
                        if okS and not IsSecret(spacing) and type(spacing) == "number" then
                            selfOriginalSpacing[name] = spacing
                        end
                    end
                end
            end
            local file = f and f.file or selfOriginalPath[name]
            if file and selfOutline[name] ~= nil then
                pcall(obj.SetFont, obj, file, SELF_TEXT_SIZE, selfOutline[name])
                if type(obj.SetSpacing) == "function" then
                    pcall(obj.SetSpacing, obj, f and 0 or selfOriginalSpacing[name] or 0)
                end
            end
        end
    end
end

-- /uc fontinfo: what the game's combat text fonts are set to right now.
function CF.Report()
    local function S(v) if IsSecret(v) then return "<secret>" end return tostring(v) end
    UC:Print("Combat font choice: " .. CF.GetFontKey() .. " (saved: " .. S(DB().font) .. ")")
    UC:Print("  DAMAGE_TEXT_FONT = " .. S(_G.DAMAGE_TEXT_FONT) .. " (at load: " .. S(ORIGINAL_DAMAGE) .. ")")
    UC:Print("  COMBAT_TEXT_FONT = " .. S(_G.COMBAT_TEXT_FONT) .. " (at load: " .. S(ORIGINAL_COMBAT) .. ")")
    UC:Print("  globals changed by us: " .. S(changedGlobals and true or false))
    for _, name in ipairs(SELF_TEXT_OBJECTS) do
        local obj = _G[name]
        if type(obj) == "table" and type(obj.GetFont) == "function" then
            local ok, path, size, flags = pcall(obj.GetFont, obj)
            local okS, spacing = false, nil
            if type(obj.GetSpacing) == "function" then okS, spacing = pcall(obj.GetSpacing, obj) end
            UC:Print(string.format("  %s: %s, %s, '%s', spacing %s, changed by us: %s", name,
                ok and S(path) or "?", ok and S(size) or "?", ok and S(flags) or "?",
                okS and S(spacing) or "?", selfOutline[name] ~= nil and "yes" or "no"))
        else
            UC:Print("  " .. name .. ": not found")
        end
    end
    local ct = UC.modules and UC.modules.CombatText
    UC:Print("  Ultimate Combat combat text: " .. (ct and ct.enabled and "on" or "off")
        .. ", font " .. S(CF.PreviewFont()))
end

-- Font file for the preview line in the settings (the game's own for "Game default").
function CF.PreviewFont()
    local f = Selected()
    return f and f.file or ORIGINAL_DAMAGE or "Fonts\\FRIZQT__.TTF"
end

function CF.FontName(font)
    return font.nameKey and UC.L[font.nameKey] or font.name
end

-- Choice from the settings window.
function CF.SetFont(key)
    local db = DB()
    if db.font == key then return end
    db.font = key
    CF.ApplyFont()
    local f = Selected()
    UC:Print(string.format(UC.L.CF_CHANGED, f and CF.FontName(f) or UC.L.S_CF_DEFAULT))
end

---------------------------------------------------------------------------
-- Size
---------------------------------------------------------------------------

local function GetCVarSafe(name)
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not get then return end
    local ok, value = pcall(get, name)
    if ok and not IsSecret(value) then return value end
end

local function SetCVarSafe(name, value)
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    if not set then return false end
    local ok, result = pcall(set, name, value)
    return ok and result ~= false
end

local sizeCVar
local function SizeCVar()
    if sizeCVar then return sizeCVar end
    for _, n in ipairs(SIZE_CVARS) do
        if tonumber(GetCVarSafe(n)) then sizeCVar = n; return n end
    end
end

function CF.SizeSupported()
    return SizeCVar() ~= nil
end

local pendingSize -- a size chosen in combat, set when the fight is over
local events = CreateFrame("Frame")

function CF.GetSize()
    if pendingSize then return pendingSize end
    local n = SizeCVar()
    return n and tonumber(GetCVarSafe(n)) or 1
end

function CF.SetSize(value)
    local n = SizeCVar()
    if not n then return end
    value = math.max(CF.SIZE_MIN, math.min(CF.SIZE_MAX, value))
    value = math.floor(value * 10 + 0.5) / 10
    if InCombatLockdown() then
        pendingSize = value
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    pendingSize = nil
    SetCVarSafe(n, string.format("%.1f", value))
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then CF.ApplyFont() end
    elseif event == "PLAYER_LOGIN" then
        CF.ApplyFont()
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- another addon may have changed the fonts while we were loading
        if Selected() then CF.ApplyFont() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if pendingSize then CF.SetSize(pendingSize) end
    end
end)
