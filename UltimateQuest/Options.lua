-- Ultimate Quest - Settings window and slash commands
-- The addon's own settings window (not the game's Options > AddOns panel),
-- styled like Ultimate Combat (card on the left, tabs on the right).
-- Open with /uq, a left-click on the minimap button, or the addon compartment.

local _, ns = ...
local L = ns.L

local window
local controls = {} -- each has :Refresh() to show the current value

---------------------------------------------------------------------------
-- Small building blocks
---------------------------------------------------------------------------
local function Tooltip(widget, text)
    if not text then return end
    widget:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip.uqDone = true
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function CheckBox(parent, label, x, y, key, tip)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x, y)
    if cb.Text then cb.Text:SetText("") end
    local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    fs:SetText(label)
    cb:SetScript("OnClick", function(self)
        ns:Set(key, self:GetChecked() and true or false)
    end)
    Tooltip(cb, tip)
    function cb:Refresh() self:SetChecked(ns.db[key] and true or false) end
    controls[key] = cb
    return cb
end

---------------------------------------------------------------------------
-- Quest item glow
-- The loot sparkle only shows while outline mode is off, so the option turns
-- outline mode off and the "show loot effect" switch on (the same as
-- /console graphicsOutlineMode 0 and outlineModeShowLootEffectWhenDisabled 1).
-- Graphics presets switch outline mode back on, so the values are reapplied
-- at login and shortly after any change - never during combat. The previous
-- values are kept and restored when the option is turned off.
-- The client only applies the change after a restart.
-- No StaticPopup: the restart notice is a small window of our own.
---------------------------------------------------------------------------
local GLOW_CVARS = {
    { name = "graphicsOutlineMode", on = "0" },
    { name = "raidGraphicsOutlineMode", on = "0" },
    { name = "OutlineEngineMode", on = "0" },
    { name = "RAIDOutlineEngineMode", on = "0" },
    { name = "outlineModeShowLootEffectWhenDisabled", on = "1", off = "0" },
}
local GLOW_NAMES = {}
for _, cv in ipairs(GLOW_CVARS) do GLOW_NAMES[cv.name:lower()] = true end

local function GetCV(name)
    local fn = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not fn then return nil end
    local ok, value = pcall(fn, name)
    if ok and type(value) == "string" then return value end
end

local function GetDefaultCV(name)
    if not (C_CVar and C_CVar.GetCVarDefault) then return nil end
    local ok, value = pcall(C_CVar.GetCVarDefault, name)
    if ok and type(value) == "string" then return value end
end

local lastGlowWrite = 0
local function SetCV(name, value)
    local fn = (C_CVar and C_CVar.SetCVar) or SetCVar
    if not fn then return false end
    lastGlowWrite = GetTime()
    local ok, result = pcall(fn, name, value)
    return ok and result ~= false
end

-- The /console lines (shown only if the game refuses the change).
local function GlowCommands(on)
    local lines = {}
    for _, cv in ipairs(GLOW_CVARS) do
        if cv.name == "graphicsOutlineMode" or cv.name == "outlineModeShowLootEffectWhenDisabled" then
            local value = on and cv.on or (cv.off or GetDefaultCV(cv.name) or "2")
            lines[#lines + 1] = ("/console %s %s"):format(cv.name, value)
        end
    end
    return lines
end

-- Small window: restart notice, or the commands to paste if the game blocked us.
local glowDialog

local function CreateGlowDialog()
    local f = CreateFrame("Frame", "UltimateQuestGlowDialog", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(440, 230)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    table.insert(UISpecialFrames, "UltimateQuestGlowDialog")

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("|cffffd100" .. ns.TITLE .. "|r")

    f.Header = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.Header:SetPoint("TOPLEFT", 18, -34)
    f.Header:SetPoint("RIGHT", -18, 0)
    f.Header:SetJustifyH("LEFT")
    f.Header:SetText(L.OPT_ITEM_GLOW)

    f.Info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.Info:SetPoint("TOPLEFT", f.Header, "BOTTOMLEFT", 0, -8)
    f.Info:SetPoint("RIGHT", -18, 0)
    f.Info:SetJustifyH("LEFT")

    f.Lines = {}
    for i = 1, 2 do
        local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        eb:SetSize(380, 22)
        eb:SetAutoFocus(false)
        eb:SetFontObject("ChatFontNormal")
        if i == 1 then
            eb:SetPoint("TOPLEFT", f.Info, "BOTTOMLEFT", 6, -12)
        else
            eb:SetPoint("TOPLEFT", f.Lines[i - 1], "BOTTOMLEFT", 0, -6)
        end
        eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        eb:SetScript("OnMouseUp", function(self) self:SetFocus() self:HighlightText() end)
        eb:SetScript("OnTextChanged", function(self, userInput)
            if userInput and self.fixed then self:SetText(self.fixed) self:HighlightText() end
        end)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() f:Hide() end)
        f.Lines[i] = eb
    end

    f.Restart = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.Restart:SetPoint("RIGHT", -18, 0)
    f.Restart:SetJustifyH("LEFT")
    f.Restart:SetTextColor(1, 0.25, 0.25)
    f.Restart:SetText(L.GLOW_RESTART)

    local ok = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    ok:SetSize(100, 22)
    ok:SetPoint("BOTTOM", 0, 12)
    ok:SetText(OKAY or "OK")
    ok:SetScript("OnClick", function() f:Hide() end)

    f:Hide()
    return f
end

-- mode "restart": just the restart notice. mode "manual": the commands to paste.
local function ShowGlowDialog(mode, on)
    glowDialog = glowDialog or CreateGlowDialog()
    local d = glowDialog
    d.Restart:ClearAllPoints()
    if mode == "manual" then
        d.Info:SetText(on and L.GLOW_HOWTO or (L.GLOW_HOWTO_OFF .. "\n" .. L.GLOW_HOWTO))
        local lines = GlowCommands(on)
        for i, eb in ipairs(d.Lines) do
            eb.fixed = lines[i]
            eb:SetText(lines[i] or "")
            eb:SetCursorPosition(0)
            eb:SetShown(lines[i] ~= nil)
        end
        d.Restart:SetPoint("TOPLEFT", d.Lines[2], "BOTTOMLEFT", -6, -12)
        d:SetHeight(230)
    else
        d.Info:SetText("")
        for _, eb in ipairs(d.Lines) do eb:Hide() end
        d.Restart:SetPoint("TOPLEFT", d.Header, "BOTTOMLEFT", 0, -12)
        d:SetHeight(130)
    end
    d.Restart:SetPoint("RIGHT", -18, 0)
    d:Show()
    if mode == "manual" then d.Lines[1]:SetFocus() end
end
ns.ShowGlowDialog = ShowGlowDialog

local glowPending = false

-- Puts the glow values in place. Returns true if anything was changed.
local function ApplyGlow()
    if not (ns.db and ns.db.questItemGlow) then return false end
    if InCombatLockdown and InCombatLockdown() then
        glowPending = true
        return false
    end
    glowPending = false
    ns.db.glowPrevious = ns.db.glowPrevious or {}
    local changed = false
    for _, cv in ipairs(GLOW_CVARS) do
        local current = GetCV(cv.name)
        if current ~= nil and current ~= cv.on then
            if ns.db.glowPrevious[cv.name] == nil then
                ns.db.glowPrevious[cv.name] = current
            end
            if SetCV(cv.name, cv.on) then changed = true end
        end
    end
    return changed
end

-- Puts the previous (or default) values back.
local function RemoveGlow()
    if InCombatLockdown and InCombatLockdown() then
        glowPending = true
        return false
    end
    glowPending = false
    local prev = ns.db.glowPrevious or {}
    local changed = false
    for _, cv in ipairs(GLOW_CVARS) do
        local current = GetCV(cv.name)
        local target = prev[cv.name] or cv.off or GetDefaultCV(cv.name)
        if current ~= nil and target and current ~= target then
            if SetCV(cv.name, target) then changed = true end
        end
    end
    ns.db.glowPrevious = nil
    return changed
end

local function SetGlow(on)
    ns.db.questItemGlow = on and true or false
    if InCombatLockdown and InCombatLockdown() then
        glowPending = true
        ns:Print(L.MSG_GLOW_AFTER_COMBAT)
        return
    end
    local changed
    if on then changed = ApplyGlow() else changed = RemoveGlow() end
    if changed then ShowGlowDialog("restart", on) end
end
ns.SetQuestItemGlow = SetGlow

-- Login, graphics changes (presets reset outline mode), end of combat.
local reapplyQueued = false
local function QueueReapply()
    if reapplyQueued then return end
    reapplyQueued = true
    C_Timer.After(1, function()
        reapplyQueued = false
        if ns.db and ns.db.questItemGlow then ApplyGlow() end
    end)
end

ns:RegisterEvent("PLAYER_LOGIN", function()
    if ns.db and ns.db.questItemGlow then ApplyGlow() end
end)
ns:RegisterEvent("CVAR_UPDATE", function(_, name)
    if type(name) == "string" and GLOW_NAMES[name:lower()] then QueueReapply() end
end)
ns:RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if not glowPending or not ns.db then return end
    if ns.db.questItemGlow then
        if ApplyGlow() then ShowGlowDialog("restart", true) end
    elseif RemoveGlow() then
        ShowGlowDialog("restart", false)
    end
end)
-- If the game ever refuses the change, stop trying and show the commands.
ns:RegisterEvent("ADDON_ACTION_BLOCKED", function(_, addon, func)
    if addon ~= ns.ADDON_NAME then return end
    -- the same refusal can repeat many times a second: print it once in a while
    local now = GetTime()
    if not ns.lastBlockedPrint or now - ns.lastBlockedPrint > 10 then
        ns.lastBlockedPrint = now
        ns:Print("|cffff4040" .. L.MSG_BLOCKED .. "|r " .. tostring(func))
    end
    if GetTime() - lastGlowWrite < 2 then
        ShowGlowDialog("manual", ns.db and ns.db.questItemGlow)
    end
end)

local function GlowCheckBox(parent, x, y)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x, y)
    if cb.Text then cb.Text:SetText("") end
    local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    fs:SetText(L.OPT_ITEM_GLOW)
    cb:SetScript("OnClick", function(self)
        SetGlow(self:GetChecked() and true or false)
    end)
    Tooltip(cb, L.OPT_ITEM_GLOW_TIP)
    function cb:Refresh() self:SetChecked(ns.db.questItemGlow and true or false) end
    controls.questItemGlow = cb
    return cb
end

-- Number setting with - / + buttons.
local function Stepper(parent, label, x, y, key, min, max, step, fmt, tip)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(260, 24)
    f:SetPoint("TOPLEFT", x, y)

    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", 4, 0)
    fs:SetText(label)

    local minus = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    minus:SetSize(24, 20)
    minus:SetPoint("LEFT", 150, 0)
    minus:SetText("-")

    local value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value:SetWidth(36)
    value:SetPoint("LEFT", minus, "RIGHT", 4, 0)

    local plus = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    plus:SetSize(24, 20)
    plus:SetPoint("LEFT", value, "RIGHT", 4, 0)
    plus:SetText("+")

    local function Change(delta)
        local v = (ns.db[key] or min) + delta
        v = math.floor(v / step + 0.5) * step
        ns:Set(key, math.max(min, math.min(max, v)))
        f:Refresh()
    end
    minus:SetScript("OnClick", function() Change(-step) end)
    plus:SetScript("OnClick", function() Change(step) end)
    f:EnableMouse(tip ~= nil)
    Tooltip(f, tip)

    function f:Refresh() value:SetText(fmt:format(ns.db[key] or min)) end
    controls[key] = f
    return f
end

---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- The settings window
-- Tabs across the top and the settings of the selected tab below them (scrolls when long).
-- Dark stone with bronze frames and gold for what is selected; artwork from Media\ (Frame, Panel,
-- TitleBar, Bar, Button*, Tab*, Toggle*, Radio*, Scroll*, Step*, Logo).
-- Resizable, the size is remembered. Entering combat closes it.
--
-- Every tab is a function that returns a list of entries:
--   { kind = "check",   text, tip, checked, func }
--   { kind = "radio",   text, tip, checked, func, column = true }  (side by side unless column)
--   { kind = "stepper", text, tip, display, change = function(direction) }
--   { kind = "section", text }   heading on the header plate
--   { kind = "label",   text, warning = true }
--   { kind = "button",  text, tip, func }
---------------------------------------------------------------------------
local MEDIA = "Interface\\AddOns\\" .. ns.ADDON_NAME .. "\\Media\\"

local win, current
local pools = { header = {}, label = {}, check = {}, radio = {}, stepper = {}, button = {} }
local used = {}
local HEADER_W, HEADER_H = 320, 30 -- size of a section heading plate
local TITLE_CAP = 12 / 512 -- TitleBar.tga is 512 x 32, ends 12 px
local HEADER_CAP = math.floor(12 * HEADER_H / 32 + 0.5) -- width of an end on screen
local TOGGLE_W, TOGGLE_H = 36, 16 -- slide toggle on screen
local TOGGLE_GAP = 10 -- space between a toggle and its text
local TOGGLE_V0, TOGGLE_V1 = 22 / 128, 106 / 128 -- its rows in ToggleOff / ToggleOn
local Render, UpdateTabs
local ArtButton, StepButton

local BRONZE = { 0.36, 0.40, 0.47 } -- steel (rings, borders)
local GOLD = { 0.95, 0.66, 0.23 }   -- amber (what is selected)
local TAB_H = 26

local function Safe(fn, ...)
    if not fn then return end
    local ok, a = pcall(fn, ...)
    if not ok then
        local h = geterrorhandler()
        if h then h(a) end
        return nil
    end
    return a
end

---------------------------------------------------------------------------
-- Entries of the tabs
---------------------------------------------------------------------------
local function Check(key, text, tip)
    return { kind = "check", text = text, tip = tip, checked = ns.db[key],
             func = function() ns:Set(key, not ns.db[key]) end }
end

local function Step(key, text, min, max, step, fmt, tip)
    return { kind = "stepper", text = text, tip = tip, display = fmt:format(ns.db[key] or min),
             change = function(d)
                 local v = (ns.db[key] or min) + d * step
                 v = math.floor(v / step + 0.5) * step
                 ns:Set(key, math.max(min, math.min(max, v)))
             end }
end

local function ResetDefaults()
    for k, v in pairs(ns.defaults) do
        if k ~= "minimapButtonAngle" and k ~= "language" and k ~= "questItemGlow" then ns:Set(k, v) end
    end
    ns:Print(L.MSG_RESET)
end
ns.ResetDefaults = ResetDefaults

local function GeneralEntries()
    local e = {
        Step("levelBelow", L.OPT_LEVELS_BELOW, 0, 30, 1, "%d", L.OPT_LEVELS_BELOW_TIP),
        Step("levelAbove", L.OPT_LEVELS_ABOVE, 0, 10, 1, "%d", L.OPT_LEVELS_ABOVE_TIP),
        Check("zoneTracking", L.OPT_ZONE_TRACK, L.OPT_ZONE_TRACK_TIP),
        Check("collapseQuests", L.OPT_COLLAPSE_QUESTS, L.OPT_COLLAPSE_QUESTS_TIP),
        Check("hideTrackerHeader", L.OPT_HIDE_TRACKER_HEADER, L.OPT_HIDE_TRACKER_HEADER_TIP),
        { kind = "section", text = L.OPT_SORT_TRACKER },
    }
    local mode = ns.db.trackerSort or "level"
    for _, m in ipairs({ { "default", L.SORT_DEFAULT }, { "level", L.SORT_LEVEL },
                         { "levelDown", L.SORT_LEVEL_DOWN }, { "name", L.SORT_NAME } }) do
        e[#e + 1] = { kind = "radio", column = true, text = m[2], checked = mode == m[1],
                      func = function() ns:Set("trackerSort", m[1]) end }
    end
    e[#e + 1] = { kind = "section", text = L.OPT_ANN_SECTION }
    e[#e + 1] = Check("announceParty", L.OPT_ANN_PARTY, L.OPT_ANN_TIP)
    e[#e + 1] = Check("announceRaid", L.OPT_ANN_RAID, L.OPT_ANN_TIP)
    e[#e + 1] = Check("announceObjectives", L.OPT_ANN_OBJECTIVES, L.OPT_ANN_TIP)
    e[#e + 1] = Check("announcePickedUp", L.OPT_ANN_PICKEDUP, L.OPT_ANN_TIP)
    e[#e + 1] = { kind = "section", text = "" }
    e[#e + 1] = Check("minimapButtonHide", L.OPT_HIDE_MINIMAP, L.OPT_HIDE_MINIMAP_TIP)
    e[#e + 1] = { kind = "button", text = L.OPT_CHANGELOG, func = function() if ns.ShowChangelog then ns.ShowChangelog() end end }
    e[#e + 1] = { kind = "button", text = L.OPT_RESET, func = ResetDefaults }
    e[#e + 1] = { kind = "label", text = L.HINT }
    return e
end

local function MapEntries()
    return {
        Check("mapPins", L.OPT_MAP_PINS, L.OPT_MAP_PINS_TIP),
        Check("enhanceBlizzardPins", L.OPT_BLIZZ_PINS, L.OPT_BLIZZ_PINS_TIP),
        Check("mapZoneLevels", L.OPT_ZONE_LEVELS, L.OPT_ZONE_LEVELS_TIP),
        Step("pinScale", L.OPT_ICON_SIZE, 0.5, 2, 0.1, "%.1f"),
    }
end

local function TooltipEntries()
    return {
        Check("minimapTooltip", L.OPT_MINIMAP_TT, L.OPT_MINIMAP_TT_TIP),
        Check("npcTooltip", L.OPT_NPC_TT, L.OPT_NPC_TT_TIP),
        Check("questLinkTooltip", L.OPT_LINK_TT, L.OPT_LINK_TT_TIP),
        Check("itemQuestTooltip", L.OPT_ITEM_TT, L.OPT_ITEM_TT_TIP),
        Check("showRewards", L.OPT_REWARDS),
        Check("showDistance", L.OPT_DISTANCE),
        Check("showQuestDesc", L.OPT_QUEST_DESC),
        Check("showQuestReqLevel", L.OPT_QUEST_REQLEVEL),
        Check("showQuestID", L.OPT_QUEST_IDS),
    }
end

local function SparkleEntries()
    return {
        { kind = "check", text = L.OPT_ITEM_GLOW, tip = L.OPT_ITEM_GLOW_TIP, checked = ns.db.questItemGlow,
          func = function() SetGlow(not ns.db.questItemGlow) end },
        { kind = "section", text = L.OPT_APPROACH },
        Check("sparkleQuest", L.OPT_SPARKLE_QUEST, L.OPT_SPARKLE_QUEST_TIP),
        { kind = "label", text = L.SPARKLE_NOTE },
    }
end

local function LanguageEntries()
    local lang = ns.db.language
    return {
        { kind = "section", text = L.LANG_TITLE },
        { kind = "radio", column = true, text = L.LANG_AUTO, checked = (lang == nil or lang == "auto"),
          func = function() ns.db.language = "auto" end },
        { kind = "radio", column = true, text = "Català", checked = (lang == "caES"),
          func = function() ns.db.language = "caES" end },
        { kind = "label", text = L.LANG_NOTE },
        { kind = "button", text = L.LANG_RELOAD, func = function() ReloadUI() end },
    }
end

local PAGES = {
    { key = "general",   title = function() return L.TAB_GENERAL end,   build = GeneralEntries },
    { key = "map",       title = function() return L.TAB_MAP end,       build = MapEntries },
    { key = "tooltips",  title = function() return L.TAB_TOOLTIPS end,   build = TooltipEntries },
    { key = "sparkles",  title = function() return L.TAB_SPARKLES end,   build = SparkleEntries },
    { key = "languages", title = function() return L.TAB_LANGUAGES end,  build = LanguageEntries },
}

---------------------------------------------------------------------------
-- Window artwork
-- Frame and Panel are 256x256 in nine parts: the corners (64 px of the
-- picture) keep their shape, the edges and the middle stretch.
---------------------------------------------------------------------------
local SRC_CORNER = 12 / 32

local function Slice9(f, file, corner)
    local c = SRC_CORNER
    local parts = {}
    local function T(l, r, t, b)
        local x = f:CreateTexture(nil, "BACKGROUND")
        x:SetTexture(file)
        x:SetTexCoord(l, r, t, b)
        parts[#parts + 1] = x
        return x
    end
    local tl = T(0, c, 0, c);         tl:SetPoint("TOPLEFT");     tl:SetSize(corner, corner)
    local tr = T(1 - c, 1, 0, c);     tr:SetPoint("TOPRIGHT");    tr:SetSize(corner, corner)
    local bl = T(0, c, 1 - c, 1);     bl:SetPoint("BOTTOMLEFT");  bl:SetSize(corner, corner)
    local br = T(1 - c, 1, 1 - c, 1); br:SetPoint("BOTTOMRIGHT"); br:SetSize(corner, corner)
    local top = T(c, 1 - c, 0, c)
    top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    local bottom = T(c, 1 - c, 1 - c, 1)
    bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    local left = T(0, c, c, 1 - c)
    left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    local right = T(1 - c, 1, c, 1 - c)
    right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    local mid = T(c, 1 - c, c, 1 - c)
    mid:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT"); mid:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
    return parts
end

-- Card and Bar in three parts: the ends keep their shape, the middle stretches.
local function Slice3(f, file, srcCap, cap)
    local parts = {}
    local function T(l, r)
        local x = f:CreateTexture(nil, "BACKGROUND")
        x:SetTexture(file)
        x:SetTexCoord(l, r, 0, 1)
        parts[#parts + 1] = x
        return x
    end
    local left = T(0, srcCap)
    left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(cap)
    local right = T(1 - srcCap, 1)
    right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(cap)
    local mid = T(srcCap, 1 - srcCap)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT"); mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    return parts
end

-- Same, standing up: the top and bottom keep their shape, the middle stretches.
local function Slice3V(f, file, srcCap, cap)
    local parts = {}
    local function T(t, b)
        local x = f:CreateTexture(nil, "BACKGROUND")
        x:SetTexture(file)
        x:SetTexCoord(0, 1, t, b)
        parts[#parts + 1] = x
        return x
    end
    local top = T(0, srcCap)
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(cap)
    local bottom = T(1 - srcCap, 1)
    bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(cap)
    local mid = T(srcCap, 1 - srcCap)
    mid:SetPoint("TOPLEFT", top, "BOTTOMLEFT"); mid:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
    return parts
end

-- A button in the window's look: Media\Button in three parts, Media\ButtonDown
-- while pressed, brighter under the mouse.
ArtButton = function(parent, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b.art = Slice3(b, MEDIA .. "Button", 16 / 256, math.floor(16 * height / 32 + 0.5))
    b:SetNormalFontObject("GameFontNormal")
    b:SetHighlightFontObject("GameFontHighlight")
    b:SetDisabledFontObject("GameFontDisable")
    local function Look(down, hover)
        local file = MEDIA .. (down and "ButtonDown" or (hover and "ButtonHover" or "Button"))
        for _, part in ipairs(b.art) do
            part:SetTexture(file)
        end
    end
    b:HookScript("OnEnter", function() Look(false, true) end)
    b:HookScript("OnLeave", function() Look(false, false) end)
    b:HookScript("OnMouseDown", function() Look(true, false) end)
    b:HookScript("OnMouseUp", function(self) Look(false, self:IsMouseOver()) end)
    return b
end

-- The small - and + buttons (and the close button): a square plate with the
-- symbol drawn on it, so it is always centred.
StepButton = function(parent, glyph, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or 22, size or 22)
    b.plate = b:CreateTexture(nil, "BACKGROUND")
    b.plate:SetAllPoints()
    b.plate:SetTexture(MEDIA .. "Step")
    b.glyph = b:CreateTexture(nil, "ARTWORK")
    b.glyph:SetAllPoints()
    b.glyph:SetTexture(MEDIA .. glyph)
    local function Look(down, hover)
        b.plate:SetTexture(MEDIA .. (down and "StepDown" or "Step"))
        local v = hover and not down and 1.25 or 1
        b.plate:SetVertexColor(v, v, v)
        b.glyph:ClearAllPoints()
        b.glyph:SetPoint("TOPLEFT", down and 1 or 0, down and -1 or 0)
        b.glyph:SetPoint("BOTTOMRIGHT", down and 1 or 0, down and -1 or 0)
    end
    b:HookScript("OnEnter", function() Look(false, true) end)
    b:HookScript("OnLeave", function() Look(false, false) end)
    b:HookScript("OnMouseDown", function() Look(true, false) end)
    b:HookScript("OnMouseUp", function(self) Look(false, self:IsMouseOver()) end)
    return b
end

-- A framed area (window, card column, settings body).
local function ArtFrame(parent, file, corner)
    local f = CreateFrame("Frame", nil, parent)
    f.art = Slice9(f, MEDIA .. file, corner)
    return f
end

-- A bar (title, footer) or a card: fixed height.
local BAR_CAP = 12 / 512 -- Bar.tga 512x32, ends 12 px
local function ArtBar(parent, kind, file, height, srcCap, texH, texW)
    local f = CreateFrame(kind or "Frame", nil, parent)
    f:SetHeight(height)
    f.art = Slice3(f, MEDIA .. file, srcCap, math.floor(srcCap * (texW or 512) * height / texH + 0.5))
    return f
end

---------------------------------------------------------------------------
-- Widgets (pooled, reused on every render)
---------------------------------------------------------------------------
local function ShowTip(self)
    local e = self.entry
    if not (e and e.tip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(e.tip, 1, 1, 1, true)
    GameTooltip:Show()
end

local function Acquire(kind, parent)
    used[kind] = (used[kind] or 0) + 1
    local w = pools[kind][used[kind]]
    if w then return w end
    if kind == "header" then
        -- section heading on the title plate (Media\TitleBar), title centred.
        -- Three parts so it can grow with the text: both ends keep their
        -- shape, only the middle gets longer.
        w = CreateFrame("Frame", nil, parent)
        w:SetSize(HEADER_W, HEADER_H)
        w.art = Slice3(w, MEDIA .. "TitleBar", TITLE_CAP, HEADER_CAP)
        w.fs = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        w.fs:SetPoint("CENTER", 0, 1)
        w.fs:SetShadowOffset(1, -1)
        w.fs:SetShadowColor(0, 0, 0, 1)
    elseif kind == "label" then
        w = parent:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        w:SetJustifyH("LEFT")
    elseif kind == "check" or kind == "radio" then
        w = CreateFrame("CheckButton", nil, parent)
        if kind == "radio" then w:SetSize(18, 18) else w:SetSize(TOGGLE_W, 24) end
        if kind == "radio" then
            -- round ring, with an amber gem when it is chosen
            w:SetNormalTexture(MEDIA .. "RadioOff")
            w:SetCheckedTexture(MEDIA .. "RadioOn")
            w:SetHighlightTexture(MEDIA .. "RadioOff", "ADD")
            w:GetHighlightTexture():SetAlpha(0.35)
        else
            -- slide toggle: dark when off, clear amber when on. Three parts
            -- (Media\ToggleOff, ToggleOn): both rounded ends keep their shape.
            local function Parts(file, level)
                local list = {}
                local function T(l, r)
                    local t = w:CreateTexture(nil, "ARTWORK", nil, level)
                    t:SetTexture(file)
                    t:SetTexCoord(l, r, TOGGLE_V0, TOGGLE_V1)
                    list[#list + 1] = t
                    return t
                end
                local capW = TOGGLE_H * (84 / 83) -- an end is 84 of 256 px wide, the art 83 px high
                local left = T(0, 84 / 256)
                left:SetPoint("LEFT"); left:SetSize(capW, TOGGLE_H)
                local right = T(1 - 84 / 256, 1)
                right:SetPoint("RIGHT"); right:SetSize(capW, TOGGLE_H)
                local mid = T(84 / 256, 1 - 84 / 256)
                mid:SetPoint("LEFT", left, "RIGHT"); mid:SetPoint("RIGHT", right, "LEFT"); mid:SetHeight(TOGGLE_H)
                return list
            end
            w.offParts, w.onParts = Parts(MEDIA .. "ToggleOff", 1), Parts(MEDIA .. "ToggleOn", 3)
            local setChecked = w.SetChecked
            w.SetChecked = function(self, v)
                setChecked(self, v)
                for _, t in ipairs(self.onParts) do t:SetShown(v and true or false) end
            end
            w:SetChecked(false)
            local function Bright(v)
                for _, t in ipairs(w.offParts) do t:SetVertexColor(v, v, v) end
                for _, t in ipairs(w.onParts) do t:SetVertexColor(v, v, v) end
            end
            w:HookScript("OnEnter", function() Bright(1.2) end)
            w:HookScript("OnLeave", function() Bright(1) end)
        end
        w.label = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        w.label:SetPoint("LEFT", w, "RIGHT", 2, 0)
        w:SetScript("OnClick", function(self)
            local e = self.entry
            if e and e.func and not e.disabled then Safe(e.func) end
            Render()
        end)
        w:SetScript("OnEnter", ShowTip)
        w:SetScript("OnLeave", function() GameTooltip:Hide() end)
    elseif kind == "stepper" then
        -- label, then - [value] +
        w = CreateFrame("Frame", nil, parent)
        w:SetSize(400, 24)
        w.label = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        w.label:SetPoint("LEFT", 4, 0)
        w.minus = StepButton(w, "StepMinus")
        w.value = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        w.value:SetWidth(56)
        w.plus = StepButton(w, "StepPlus")
        local function Change(d)
            if w.entry and w.entry.change and not w.entry.disabled then Safe(w.entry.change, d) end
            Render()
        end
        w.minus:SetScript("OnClick", function() Change(-1) end)
        w.plus:SetScript("OnClick", function() Change(1) end)
        w:EnableMouse(true)
        w:SetScript("OnEnter", ShowTip)
        w:SetScript("OnLeave", function() GameTooltip:Hide() end)
    elseif kind == "button" then
        w = ArtButton(parent, 140, 22)
        w:SetScript("OnClick", function(self)
            local e = self.entry
            if e and e.func and not e.disabled then Safe(e.func) end
            Render()
        end)
        w:SetScript("OnEnter", ShowTip)
        w:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    pools[kind][used[kind]] = w
    return w
end

Render = function()
    if not (win and win:IsShown()) then return end
    win.lastW = math.floor(win:GetWidth() + 0.5)
    win.lastH = math.floor(win:GetHeight() + 0.5)
    UpdateTabs()
    local c = win.child
    c:SetWidth(math.max(100, win.scroll:GetWidth()))
    for _, list in pairs(pools) do
        for _, w in ipairs(list) do w:Hide() end
    end
    for kind in pairs(pools) do used[kind] = 0 end

    local def
    for _, p in ipairs(PAGES) do if p.key == current then def = p end end
    def = def or PAGES[1]
    current = def.key

    local y = -8
    local top = y
    local rowX, rowKind -- radios (or inline checks) of one group stand side by side

    for _, e in ipairs(Safe(def.build) or {}) do
        local x = 6
        local inRow = (e.kind == "radio" or e.inline) and not e.column
        if rowX and (not inRow or e.kind ~= rowKind) then rowX = nil; y = y - 26 end -- close the row
        x = x + (e.indent or 0)
        if e.kind == "section" then
            if y < top - 50 then y = y - 10 end
            if e.text and e.text ~= "" then
                local h = Acquire("header", c)
                h:ClearAllPoints()
                h:SetPoint("TOP", c, "TOP", 0, y) -- centred
                h.fs:SetText(e.text)
                -- as wide as the text needs (room for both gem ends), at least
                -- the normal size, at most the width of the page
                local need = math.ceil(h.fs:GetStringWidth()) + 2 * HEADER_CAP + 24
                h:SetWidth(math.min(math.max(HEADER_W, need), math.max(HEADER_W, c:GetWidth() - 20)))
                h:Show()
                y = y - HEADER_H - 6
            end
        elseif e.kind == "label" then
            local t = Acquire("label", c)
            t:ClearAllPoints()
            t:SetFontObject(e.warning and GameFontHighlight or GameFontDisable)
            -- Labels are reused between pages: always set the colour.
            if e.warning then t:SetTextColor(1, 0.5, 0) else t:SetTextColor(0.6, 0.6, 0.6) end
            t:SetPoint("TOPLEFT", c, "TOPLEFT", x + 4, y - 4)
            t:SetWidth(math.max(120, c:GetWidth() - x - 24))
            t:SetWordWrap(true)
            t:SetText(e.text or "")
            t:Show()
            y = y - math.max(22, math.ceil(t:GetStringHeight()) + 10)
        elseif e.kind == "check" or e.kind == "radio" then
            local w = Acquire(e.kind, c)
            w.entry = e
            w:ClearAllPoints()
            w.label:SetText(e.text or "")
            w.label:ClearAllPoints()
            local gap = e.kind == "check" and TOGGLE_GAP or 2
            w.label:SetPoint("LEFT", w, "RIGHT", gap, 0)
            -- the whole row (box, gap and text) reacts to the mouse, not just the box
            w:SetHitRectInsets(-4, -(gap + math.ceil(w.label:GetStringWidth()) + 6), -4, -4)
            if inRow then
                -- the options of one group stand side by side and wrap when narrow
                local width = math.ceil(w.label:GetStringWidth()) + 44 + (e.kind == "check" and TOGGLE_GAP - 2 or 0)
                if rowX and rowX + width > c:GetWidth() - 24 then rowX = nil; y = y - 26 end
                if not rowX then rowX = x; rowKind = e.kind end
                w:SetPoint("TOPLEFT", c, "TOPLEFT", rowX, y)
                rowX = rowX + width
            else
                w:SetPoint("TOPLEFT", c, "TOPLEFT", x, y)
                y = y - 26
            end
            w:SetChecked(e.checked and true or false)
            w:SetAlpha(e.disabled and 0.45 or 1)
            w:Show()
        elseif e.kind == "stepper" then
            local w = Acquire("stepper", c)
            w.entry = e
            w:ClearAllPoints()
            w:SetPoint("TOPLEFT", c, "TOPLEFT", x, y)
            w.label:SetText(e.text or "")
            w.minus:ClearAllPoints()
            w.minus:SetPoint("LEFT", w.label, "RIGHT", 12, 0)
            w.value:ClearAllPoints()
            w.value:SetPoint("LEFT", w.minus, "RIGHT", 4, 0)
            w.value:SetText(e.display or "")
            w.plus:ClearAllPoints()
            w.plus:SetPoint("LEFT", w.value, "RIGHT", 4, 0)
            w:SetAlpha(e.disabled and 0.45 or 1)
            w:Show()
            y = y - 30
        elseif e.kind == "button" then
            local w = Acquire("button", c)
            w.entry = e
            w:ClearAllPoints()
            w:SetText(e.text or "")
            w:SetWidth(math.max(140, math.ceil(w:GetFontString():GetStringWidth()) + 30))
            w:SetPoint("TOPLEFT", c, "TOPLEFT", x + 2, y)
            w:SetAlpha(e.disabled and 0.45 or 1)
            w:Show()
            y = y - 30
        end
    end
    if rowX then y = y - 26 end
    c:SetHeight(-y + 10)
end

---------------------------------------------------------------------------
-- Card (left) and tabs (right)
---------------------------------------------------------------------------
local tabs = {}

local function OpenTab(key)
    current = key
    win.scroll:SetVerticalScroll(0)
    Render()
end

-- A tab: the tab plate (Media\Tab, Media\TabSelected) in three parts -
-- the two ends keep their shape, only the middle stretches with the name.
local TAB_CAP = 13 -- width of an end at TAB_H (16 of 256 px at 32 px high)

local function TabColors(t, selected, hover)
    local file = MEDIA .. (selected and "TabSelected" or (hover and "TabHover" or "Tab"))
    for _, part in ipairs(t.parts) do
        part:SetTexture(file)
    end
    if selected then
        t.fs:SetTextColor(1, 1, 1)
    else
        t.fs:SetTextColor(GOLD[1], GOLD[2] * 0.95, 0.1)
    end
end

local function AcquireTab(i)
    local t = tabs[i]
    if t then return t end
    t = CreateFrame("Button", nil, win.tabBar)
    t:SetHeight(TAB_H)
    local left = t:CreateTexture(nil, "BACKGROUND")
    left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(TAB_CAP)
    left:SetTexCoord(0, 16 / 256, 0, 1)
    local right = t:CreateTexture(nil, "BACKGROUND")
    right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(TAB_CAP)
    right:SetTexCoord(240 / 256, 1, 0, 1)
    local middle = t:CreateTexture(nil, "BACKGROUND")
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT"); middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    middle:SetTexCoord(16 / 256, 240 / 256, 0, 1)
    t.parts = { left, middle, right }
    t.fs = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.fs:SetPoint("CENTER", 0, 1)
    t:SetScript("OnClick", function(self) OpenTab(self.key) end)
    t:SetScript("OnEnter", function(self) TabColors(self, self.key == current, true) end)
    t:SetScript("OnLeave", function(self) TabColors(self, self.key == current, false) end)
    tabs[i] = t
    return t
end

-- The tabs, side by side; a new row when they don't fit.
UpdateTabs = function()
    local count = #PAGES
    for i = count + 1, #tabs do tabs[i]:Hide() end
    local barW = math.max(100, win.tabBar:GetWidth())
    local x, row = 0, 0
    for i, p in ipairs(PAGES) do
        local t = AcquireTab(i)
        t.key = p.key
        t.fs:SetText(p.title())
        -- as wide as the name in this language, plus room for both ends
        local w = math.max(78, math.ceil(t.fs:GetStringWidth()) + 2 * TAB_CAP + 18)
        if x > 0 and x + w > barW then x = 0; row = row + 1 end
        t:SetWidth(w)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", win.tabBar, "TOPLEFT", x, -row * (TAB_H + 4))
        x = x + w + 4
        TabColors(t, p.key == current, t.IsMouseOver and t:IsMouseOver())
        if not t:IsShown() then t:Show() end
    end
    -- the settings start below the last row of tabs
    win.content:ClearAllPoints()
    win.content:SetPoint("TOPLEFT", win.tabBar, "TOPLEFT", 0, -(row + 1) * (TAB_H + 4) - 4)
    win.content:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 40)
end

-- Called when a setting changes outside the window (minimap button, /uq ...).
function ns.RefreshSettings()
    if Render then Render() end
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
-- In combat? The game's lockdown flag and the unit state can differ for a
-- moment, so both are asked, plus the combat events (tracked from login on).
local inCombatFlag = false
local combatWatcher = CreateFrame("Frame")
combatWatcher:RegisterEvent("PLAYER_REGEN_DISABLED")
combatWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
combatWatcher:SetScript("OnEvent", function(_, event)
    inCombatFlag = (event == "PLAYER_REGEN_DISABLED")
    if inCombatFlag and win and win:IsShown() then win:Hide() end
end)
local function InCombat()
    return inCombatFlag or InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
end

-- A scroll bar for a ScrollFrame: arrow buttons, a track and a thumb you can
-- drag; the mouse wheel scrolls the frame too.
local SB_W = 14
local function CreateScrollBar(scroll, parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 0)
    bar:SetWidth(SB_W)

    local function Arrow(file, dir)
        local b = CreateFrame("Button", nil, bar)
        b:SetSize(SB_W, SB_W)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.tex:SetTexture(MEDIA .. file)
        b.dir = dir
        b:SetScript("OnEnter", function(self) self.tex:SetVertexColor(1.25, 1.25, 1.25) end)
        b:SetScript("OnLeave", function(self) self.tex:SetVertexColor(1, 1, 1); self:SetScript("OnUpdate", nil) end)
        return b
    end
    local up = Arrow("ScrollUp", -1)
    up:SetPoint("TOP")
    local down = Arrow("ScrollDown", 1)
    down:SetPoint("BOTTOM")

    local track = CreateFrame("Frame", nil, bar)
    track:SetPoint("TOPLEFT", up, "BOTTOMLEFT", 0, -2)
    track:SetPoint("BOTTOMRIGHT", down, "TOPRIGHT", 0, 2)
    track:EnableMouse(true)
    track.art = Slice3V(track, MEDIA .. "ScrollTrack", 24 / 512, 10)

    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(SB_W)
    thumb.art = Slice3V(thumb, MEDIA .. "ScrollThumb", 16 / 128, 7)
    thumb:SetPoint("TOP", track, "TOP", 0, 0)

    local function Range()
        return math.max(0, scroll:GetVerticalScrollRange() or 0)
    end
    local function Set(v)
        scroll:SetVerticalScroll(math.max(0, math.min(Range(), v)))
    end
    local function Update()
        local range = Range()
        local trackH = track:GetHeight() or 0
        if range <= 0.5 or trackH < 20 then
            thumb:Hide()
            up:SetAlpha(0.4); down:SetAlpha(0.4)
            return
        end
        up:SetAlpha(1); down:SetAlpha(1)
        local viewH = scroll:GetHeight() or 1
        local h = math.max(24, math.min(trackH, trackH * viewH / (viewH + range)))
        local y = (scroll:GetVerticalScroll() / range) * (trackH - h)
        thumb:SetHeight(h)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -y)
        thumb:Show()
    end
    scroll:SetScript("OnScrollRangeChanged", Update)
    scroll:SetScript("OnVerticalScroll", Update)
    scroll:SetScript("OnSizeChanged", Update)
    track:SetScript("OnSizeChanged", Update)

    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) Set(scroll:GetVerticalScroll() - delta * 40) end)

    for _, b in ipairs({ up, down }) do
        b:SetScript("OnMouseDown", function(self)
            Set(scroll:GetVerticalScroll() + self.dir * 40)
            self.held = 0
            self:SetScript("OnUpdate", function(s2, elapsed)
                s2.held = s2.held + elapsed
                if s2.held > 0.35 then Set(scroll:GetVerticalScroll() + s2.dir * 600 * elapsed) end
            end)
        end)
        b:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    end

    local function CursorY()
        local _, y = GetCursorPosition()
        return y / track:GetEffectiveScale()
    end
    thumb:SetScript("OnMouseDown", function(self)
        self.grab = CursorY() - self:GetTop()
        self:SetScript("OnUpdate", function(s2)
            local trackH, h = track:GetHeight(), s2:GetHeight()
            local free = trackH - h
            if free <= 0 then return end
            local y = track:GetTop() - (CursorY() - s2.grab)
            Set((math.max(0, math.min(free, y)) / free) * Range())
        end)
    end)
    thumb:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil); self.grab = nil end)
    thumb:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    thumb:SetScript("OnEnter", function() for _, t in ipairs(thumb.art) do t:SetVertexColor(1.2, 1.2, 1.2) end end)
    thumb:SetScript("OnLeave", function() for _, t in ipairs(thumb.art) do t:SetVertexColor(1, 1, 1) end end)
    -- a click on the track scrolls a page towards it
    track:SetScript("OnMouseDown", function()
        local y = CursorY()
        if thumb:IsShown() and y > thumb:GetTop() then
            Set(scroll:GetVerticalScroll() - scroll:GetHeight() * 0.9)
        elseif thumb:IsShown() and y < thumb:GetBottom() then
            Set(scroll:GetVerticalScroll() + scroll:GetHeight() * 0.9)
        end
    end)
    bar.Update = Update
    return bar
end

-- The window's artwork, shared with the "What's new" window (Changelog.lua).
ns.Art = {
    MEDIA = MEDIA, ArtFrame = ArtFrame, ArtBar = ArtBar, ArtButton = ArtButton, StepButton = StepButton,
    CreateScrollBar = CreateScrollBar, TITLE_CAP = TITLE_CAP,
    TOGGLE_W = TOGGLE_W, TOGGLE_H = TOGGLE_H, TOGGLE_V0 = TOGGLE_V0, TOGGLE_V1 = TOGGLE_V1,
}

local function CreateWindow()
    win = ArtFrame(UIParent, "Frame", 12)
    _G.UltimateQuestSettings = win
    win:SetSize(900, 600)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")
    -- Comes to the front (with everything inside it) when opened or clicked.
    win:SetToplevel(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    -- While dragging, nothing is redrawn (the page only depends on the size).
    win:SetScript("OnDragStart", function(self) self.moving = true; self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); self.moving = false end)
    win:Hide()
    -- Escape closes it. Not through UISpecialFrames (that can make the game's
    -- own Escape handling fail in combat); the window listens for Escape
    -- itself, and only out of combat.
    win:EnableKeyboard(true)
    if not InCombat() then win:SetPropagateKeyboardInput(true) end
    win:SetScript("OnKeyDown", function(self, key)
        if InCombat() then return end
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
            -- Right after, give keys back to the game.
            C_Timer.After(0, function()
                if not InCombat() then self:SetPropagateKeyboardInput(true) end
            end)
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)

    -- title bar
    local bar = ArtBar(win, "Frame", "TitleBar", 30, TITLE_CAP, 32, 512)
    -- between the logo (left) and the close button (right), same distance
    -- from both sides so the title stays in the middle of the window
    bar:SetPoint("TOPLEFT", 64, -8)
    bar:SetPoint("TOPRIGHT", -44, -8)
    local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("CENTER", win, "TOP", 0, -23) -- middle of the window, not of the bar
    title:SetText(ns.TITLE)

    -- close button inside the title bar, at its right end
    local close = StepButton(win, "StepClose", 24)
    close:SetPoint("CENTER", win, "TOPRIGHT", -24, -23) -- level with the bar
    close:SetFrameLevel(bar:GetFrameLevel() + 5)
    close:SetScript("OnClick", function() win:Hide() end)

    -- round logo on the top-left corner
    -- (Media\Logo: the emblem in a clipped-corner gold plate, like the window frame)
    local logo = CreateFrame("Frame", nil, win)
    logo:SetSize(78, 78)
    logo:SetPoint("CENTER", win, "TOPLEFT", 20, -16)
    logo:SetFrameLevel(bar:GetFrameLevel() + 5)
    logo.tex = logo:CreateTexture(nil, "ARTWORK")
    logo.tex:SetAllPoints()
    logo.tex:SetTexture(MEDIA .. "Logo")

    -- right: tabs and the settings of the selected tab
    local tabBar = CreateFrame("Frame", nil, win)
    tabBar:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -56)
    tabBar:SetPoint("TOPRIGHT", win, "TOPRIGHT", -12, -56)
    tabBar:SetHeight(TAB_H)
    win.tabBar = tabBar
    local content = ArtFrame(win, "Panel", 12)
    win.content = content
    -- Scroll bar in the window's look: track, thumb and two arrow buttons
    -- (Media\ScrollTrack, ScrollThumb, ScrollUp, ScrollDown).
    local scroll = CreateFrame("ScrollFrame", nil, content)
    scroll:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -12)
    scroll:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -30, 12)
    CreateScrollBar(scroll, content)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(400, 400)
    scroll:SetScrollChild(child)
    win.scroll, win.child = scroll, child

    -- footer: addon name, version and author in one bar
    local footR = ArtBar(win, "Frame", "Bar", 26, BAR_CAP, 32, 512)
    footR:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 12, 9)
    footR:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 9)
    local versions = footR:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    versions:SetPoint("CENTER", 0, 0)
    versions:SetText(ns.TITLE .. " v" .. tostring(ns.VERSION) .. "   |   " .. string.format(L.CREATED_BY, "Neill83"))

    -- Resizable, size remembered (grab handle bottom right)
    local minW, minH = 520, 460
    local maxW, maxH = UIParent:GetWidth(), UIParent:GetHeight()
    win:SetResizable(true)
    if win.SetResizeBounds then
        win:SetResizeBounds(minW, minH, maxW, maxH)
    elseif win.SetMinResize then
        win:SetMinResize(minW, minH)
        if win.SetMaxResize then win:SetMaxResize(maxW, maxH) end
    end
    local saved = ns.db.settingsSize
    if saved and saved[1] and saved[2] then
        win:SetSize(math.max(minW, math.min(maxW, saved[1])), math.max(minH, math.min(maxH, saved[2])))
    else
        win:SetSize(math.max(minW, 900), math.max(minH, 600))
    end
    local grip = CreateFrame("Button", nil, win)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -6, 6)
    grip:SetFrameLevel(footR:GetFrameLevel() + 10)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    -- Resizing by hand (the game's own sizing makes this window jump): the
    -- top-left corner stays put and the size follows the mouse.
    local function Cursor()
        local x, y = GetCursorPosition()
        local s = win:GetEffectiveScale()
        return x / s, y / s
    end
    local function Clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
    grip:SetScript("OnMouseDown", function(self)
        local left, topEdge = win:GetLeft(), win:GetTop()
        if not (left and topEdge) then return end
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, topEdge)
        local cx, cy = Cursor()
        self.start = { cx = cx, cy = cy, w = win:GetWidth(), h = win:GetHeight() }
        self:SetScript("OnUpdate", function()
            local st = self.start
            if not st then return end
            local x, y = Cursor()
            local mw = math.max(minW, UIParent:GetWidth())
            local mh = math.max(minH, UIParent:GetHeight())
            win:SetSize(Clamp(st.w + (x - st.cx), minW, mw), Clamp(st.h - (y - st.cy), minH, mh))
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        self.start = nil
        ns.db.settingsSize = { math.floor(win:GetWidth() + 0.5), math.floor(win:GetHeight() + 0.5) }
        Render()
    end)
    grip:SetScript("OnHide", function(self)
        if self.start then self:GetScript("OnMouseUp")(self) end
    end)
    -- Rebuild the page only when the size really changed, at most once per frame.
    local pending = false
    win:SetScript("OnSizeChanged", function(self, w, h)
        if not self:IsShown() or self.moving then return end
        w, h = math.floor((w or self:GetWidth()) + 0.5), math.floor((h or self:GetHeight()) + 0.5)
        if w == self.lastW and h == self.lastH then return end
        if pending then return end
        pending = true
        C_Timer.After(0, function()
            pending = false
            if win:IsShown() then Render() end
        end)
    end)

    win:SetScript("OnShow", function(self)
        if InCombat() then self:Hide() return end
        if not InCombat() then self:SetPropagateKeyboardInput(true) end
        Render()
        -- Right after login the game can measure text as 0 wide for one
        -- frame: lay tabs and headings out again once it really knows.
        C_Timer.After(0, function() if win:IsShown() then Render() end end)
    end)
    win:SetScript("OnUpdate", function(self) if InCombat() then self:Hide() end end)
    -- Entering combat closes the settings (avoids blocked actions in combat).
    win:RegisterEvent("PLAYER_REGEN_DISABLED")
    win:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" and self:IsShown() then self:Hide() end
    end)
end

function ns.OpenOptions()
    if not win then CreateWindow() end
    if win:IsShown() then
        win:Hide()
    elseif InCombat() then
        -- The window closes in combat and can't be opened until it's over.
        ns:Print(L.SETTINGS_NOT_IN_COMBAT)
    else
        current = PAGES[1].key
        win.scroll:SetVerticalScroll(0)
        win:Show()
    end
end


---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function Toggle(key, label)
    ns:Set(key, not ns.db[key])
    ns:Print(label .. ": " .. (ns.db[key] and ("|cff40ff40" .. L.ON .. "|r") or ("|cffff4040" .. L.OFF .. "|r")))
end

local function PrintHelp()
    ns:Print(L.COMMANDS)
    print("  /uq - " .. L.CMD_OPEN)
    print("  /uq pins - " .. L.CMD_PINS)
    print("  /uq tooltip - " .. L.CMD_TOOLTIP)
    print("  /uq range <below> <above> - " .. L.CMD_RANGE)
    print("  /uq id - " .. L.CMD_ID)
    print("  /uq minimap - " .. L.CMD_MINIMAP)
    print("  /uq reset - " .. L.CMD_RESET)
    print("  /uq debug - " .. L.CMD_DEBUG)
    print("  /uq sparkle - " .. L.CMD_SPARKLE)
    print("  /uq api - " .. L.CMD_API)
end

SLASH_ULTIMATEQUEST1 = "/uq"
SLASH_ULTIMATEQUEST2 = "/ultimatequest"
SlashCmdList.ULTIMATEQUEST = function(msg)
    local cmd, a, b = strsplit(" ", strtrim(msg or ""):lower())
    if cmd == "" or cmd == "options" or cmd == "config" then
        ns.OpenOptions()
    elseif cmd == "pins" then
        Toggle("mapPins", L.TOGGLE_MAP)
    elseif cmd == "tooltip" then
        Toggle("minimapTooltip", L.TOGGLE_MINIMAP_TT)
    elseif cmd == "blizzard" then
        Toggle("enhanceBlizzardPins", L.TOGGLE_BLIZZ)
    elseif cmd == "id" then
        Toggle("showQuestID", L.TOGGLE_IDS)
    elseif cmd == "minimap" then
        Toggle("minimapButtonHide", L.TOGGLE_MB_HIDDEN)
    elseif cmd == "range" then
        local below, above = tonumber(a), tonumber(b)
        if below then ns:Set("levelBelow", math.max(0, math.floor(below))) end
        if above then ns:Set("levelAbove", math.max(0, math.floor(above))) end
        ns:Print(L.MSG_RANGE:format(ns.db.levelBelow, ns.db.levelAbove))
    elseif cmd == "debug" then
        ns.debug = not ns.debug
        ns:Print(ns.debug and L.MSG_DEBUG_ON or L.MSG_DEBUG_OFF)
    elseif cmd == "sort" then
        if ns.SortTrackerNow then ns.SortTrackerNow() end
    elseif cmd == "sparkle" then
        if ns.SparkleDebug then ns.RunInDebugWindow("/uq sparkle", ns.SparkleDebug) end
    elseif cmd == "api" then
        ns.RunInDebugWindow("/uq api", ns.DumpLevelAPI)
    elseif cmd == "prof" then
        ns.RunInDebugWindow("/uq prof", function()
        local k = ns.DB.KnownSkills()
        if not k then print("professions: the client doesn't list them, no quests are hidden for professions")
        else
            local t = {}
            for id in pairs(k) do t[#t + 1] = tostring(id) end
            print("professions known (skill lines): " .. (#t > 0 and table.concat(t, ", ") or "none"))
        end
        end)
    elseif cmd == "tracker" then
        if ns.TrackerDump then ns.RunInDebugWindow("/uq tracker", ns.TrackerDump) end
    elseif cmd == "zone" then
        if ns.ZoneDebug then ns.RunInDebugWindow("/uq zone", ns.ZoneDebug) end
    elseif cmd == "log" then
        ns.OpenDebugWindow("/uq log", true)
    elseif cmd == "quest" then
        local id = tonumber(a)
        if id and ns.DB and ns.DB.Explain then ns.RunInDebugWindow("/uq quest " .. id, function() ns.DB.Explain(id) end) else print("/uq quest <questID>") end
    elseif cmd == "changelog" or cmd == "new" then
        if ns.ShowChangelog then ns.ShowChangelog() end
    elseif cmd == "reset" then
        ResetDefaults()
    else
        PrintHelp()
    end
end

-- Keep the window in sync when settings change elsewhere (minimap button, /uq).
ns:OnInitialize(function()
    ns:On("SETTING_CHANGED", function() ns.RefreshSettings() end)
end)
