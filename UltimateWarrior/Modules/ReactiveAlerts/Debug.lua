local _, ns = ...
if ns.skip then return end
-- Ultimate Warrior - Reactive Alerts: debug output.
-- The /uw immune, rend, overpower, execute and revenge switches, the saved Rend log,
-- and the lines they print while the alerts are worked out (see Core.lua).

local UC = UltimateCombat
local A = ns.Alerts
local M = A.M

-- /uw immune: prints what the immune detection sees, to find out why a mob
-- is (not) remembered.
local function Dbg(fmt, ...)
    if M.debugImmune then UC:Print("|cff88ccff[immune]|r " .. string.format(fmt, ...)) end
end
-- /uw overpower: a small window with the Overpower log in a text box you can
-- select and copy (Select all, then Ctrl+C). Same as the Gore Drinker log.
local opLines, opStart = {}, 0
local opWin, opBox, opScroll

local function RefreshOverpowerWindow()
    if not (opWin and opWin:IsShown()) then return end
    opWin.text = table.concat(opLines, "\n")
    opBox:SetText(opWin.text)
    if opWin.count then opWin.count:SetText(string.format("%d lines", #opLines)) end
    -- newest at the bottom: scroll there once the text is laid out
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if opWin:IsShown() and opScroll then
                opScroll:SetVerticalScroll(math.max(0, opScroll:GetVerticalScrollRange() or 0))
            end
        end)
    end
end

local function OverpowerLog(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    -- time of day like the other Ultimate logs, plus the seconds since the
    -- log started (to compare how far apart two lines are)
    local line = string.format("%s  [%7.2f]  %s", date and date("%H:%M:%S") or "", GetTime() - opStart, text)
    opLines[#opLines + 1] = line
    while #opLines > 500 do table.remove(opLines, 1) end
    if opWin and opWin:IsShown() then
        RefreshOverpowerWindow()
    else
        UC:Print("|cffffd100[Overpower]|r " .. line) -- no window: chat
    end
end

-- Looks and works like the Ultimate Battlegrounds log window: the artwork of
-- Ultimate Combat's settings window (UC.Art: frame, title bar, close button,
-- panel, scroll bar, buttons), read-only text you can select and copy, the
-- number of lines at the bottom, Escape closes it. Closing the window (X or
-- Escape) also switches the log off.
local function BuildArtWindow()
    local Art = UC.Art
    local win = Art.ArtFrame(UIParent, "Frame", 12)
    _G.UltimateWarriorOverpowerLog = win
    win:SetSize(640, 400)
    win:SetPoint("CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if UISpecialFrames then table.insert(UISpecialFrames, "UltimateWarriorOverpowerLog") end

    -- title bar and close button, as in the settings window
    local bar = Art.ArtBar(win, "Frame", "TitleBar", 30, Art.TITLE_CAP, 32, 512)
    bar:SetPoint("TOPLEFT", 44, -8)
    bar:SetPoint("TOPRIGHT", -44, -8)
    local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("CENTER", win, "TOP", 0, -23)
    title:SetText("Ultimate Warrior - Overpower log")
    local close = Art.StepButton(win, "StepClose", 24)
    close:SetPoint("CENTER", win, "TOPRIGHT", -24, -23)
    close:SetFrameLevel(bar:GetFrameLevel() + 5)
    close:SetScript("OnClick", function() win:Hide() end)

    -- the text: a read-only edit box (selectable, copyable) in a scroll frame
    local content = Art.ArtFrame(win, "Panel", 12)
    content:SetPoint("TOPLEFT", 12, -48)
    content:SetPoint("BOTTOMRIGHT", -12, 44)
    local scroll = CreateFrame("ScrollFrame", nil, content)
    scroll:SetPoint("TOPLEFT", 12, -10)
    scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    Art.CreateScrollBar(scroll, content)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal or GameFontHighlight)
    edit:SetWidth(560)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus(); win:Hide() end)
    edit:SetScript("OnTextChanged", function(self, user)
        if user and win.text and self:GetText() ~= win.text then self:SetText(win.text) end
    end)
    scroll:SetScrollChild(edit)
    scroll:SetScript("OnSizeChanged", function(self, w) edit:SetWidth(math.max(100, (w or self:GetWidth()) - 4)) end)

    -- buttons along the bottom
    local function Button(text, tip, onClick)
        local b = Art.ArtButton(win, 130, 24)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
        if tip then
            b:HookScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(tip, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            b:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return b
    end
    local sel = Button("Select all", "Then press Ctrl+C to copy the log.",
        function() edit:SetFocus(); edit:HighlightText() end)
    sel:SetPoint("BOTTOMLEFT", 14, 12)
    local clear = Button("Clear", nil, function()
        opLines, opStart = {}, GetTime()
        RefreshOverpowerWindow()
    end)
    clear:SetPoint("LEFT", sel, "RIGHT", 8, 0)
    win.count = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.count:SetPoint("BOTTOMRIGHT", -18, 18)

    win:SetScript("OnShow", RefreshOverpowerWindow)
    win:SetScript("OnHide", function()
        if M.debugOverpower then M:ToggleOverpowerDebug() end
    end)
    win:Hide()
    opWin, opBox, opScroll = win, edit, scroll
end

-- Without Ultimate Combat's artwork (an older Ultimate Combat): a window in
-- the style of the game's dialogs that works the same way.
local function BuildPlainWindow()
    local f = CreateFrame("Frame", "UltimateWarriorOverpowerLog", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(640, 380)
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
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 18, -16)
    title:SetText("Ultimate Warrior - Overpower log")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    local scroll = CreateFrame("ScrollFrame", "UltimateWarriorOverpowerLogScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 18, -42)
    scroll:SetPoint("BOTTOMRIGHT", -36, 40)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal or GameFontHighlight)
    box:SetWidth(580)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    -- read only: typing changes nothing, but the text can be selected and copied
    box:SetScript("OnTextChanged", function(self, user)
        if user and f.text and self:GetText() ~= f.text then self:SetText(f.text) end
        scroll:UpdateScrollChildRect()
    end)
    scroll:SetScrollChild(box)

    local sel = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    sel:SetSize(120, 22)
    sel:SetPoint("BOTTOMLEFT", 18, 12)
    sel:SetText("Select all")
    sel:SetScript("OnClick", function() box:SetFocus(); box:HighlightText() end)
    local clr = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    clr:SetSize(120, 22)
    clr:SetPoint("LEFT", sel, "RIGHT", 8, 0)
    clr:SetText("Clear")
    clr:SetScript("OnClick", function()
        opLines, opStart = {}, GetTime()
        f.text = ""
        box:SetText("")
    end)

    -- X, Escape or the slash command: the log stops with the window.
    f:SetScript("OnHide", function()
        if M.debugOverpower then M:ToggleOverpowerDebug() end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "UltimateWarriorOverpowerLog") end

    opWin, opBox, opScroll = f, box, scroll
end

local function BuildOverpowerWindow()
    local Art = UC.Art
    if Art and Art.ArtFrame and Art.ArtBar and Art.StepButton and Art.ArtButton and Art.CreateScrollBar then
        local ok = pcall(BuildArtWindow)
        if ok and opWin then return end
        if opWin then opWin:Hide() end
        opWin, opBox, opScroll = nil, nil, nil
    end
    BuildPlainWindow()
end

-- /uw overpower: opens (or closes) the Overpower log window.
function M:ToggleOverpowerDebug()
    self.debugOverpower = not self.debugOverpower
    if self.debugOverpower then
        opLines, opStart = {}, GetTime()
        if not opWin and not pcall(BuildOverpowerWindow) then opWin = nil end
        if opWin then opWin:Show(); RefreshOverpowerWindow() end
        local inst, kind = false, nil
        if IsInInstance then
            local ok, a, b = pcall(IsInInstance)
            if ok then inst, kind = UC.Clean(a), UC.Clean(b) end
        end
        OverpowerLog(string.format("Overpower log started. In a group: %s, instance: %s (%s)",
            tostring(IsInGroup and UC.Clean(IsInGroup()) or "?"), tostring(inst), tostring(kind or "-")))
        for _, f in ipairs(A.icons or {}) do
            if f.ability and f.ability.key == "overpower" then f.ability.dbgLine = nil end
        end
    else
        if opWin then opWin:Hide() end
        UC:Print("Overpower log: off")
    end
end
-- /uw execute: one short line about Execute, nothing else.
function M:ToggleExecuteDebug()
    self.debugExecute = not self.debugExecute
    UC:Print("Execute log: " .. (self.debugExecute and "ON - fight a mob below 20% health" or "off"))
end
-- /uw opcheck: what the game itself says about Overpower (see DebugUsableLine).
function M:ToggleUsableDebug()
    self.debugUsable = not self.debugUsable
    for _, f in ipairs(A.icons or {}) do
        if f.ability and f.ability.key == "overpower" then f.ability.dbgUsable = nil end
    end
    UC:Print("Overpower check: " .. (self.debugUsable and "ON - put Rend on the mob and hit it" or "off"))
end
-- /uw revenge: every hit on you (block, dodge, parry or not) and one short
-- line about Revenge, nothing else.
function M:ToggleRevengeDebug()
    self.debugRevenge = not self.debugRevenge
    UC:Print("Revenge log: " .. (self.debugRevenge and "ON - fight, and block, dodge or parry in any stance" or "off"))
end
-- Rend log: kept (last 250 lines, saved with your settings) whenever the Rend
-- alert is on, so a wrong icon can be looked at afterwards; shown in chat only
-- while /uw rend is switched on.
local function RendLog(text)
    if M.db and M.db.show and M.db.show.rend then
        local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local log = M.db.rendLog
        if not log then log = {}; M.db.rendLog = log end
        log[#log + 1] = string.format("%s [%.1f] %s", date and date("%H:%M:%S") or "", GetTime(), plain)
        if #log > 250 then table.remove(log, 1) end
    end
    if M.debugRend then UC:Print(text) end
end

-- /uw rend: one short line about Rend on your target, nothing else.
function M:ToggleRendDebug()
    self.debugRend = not self.debugRend
    UC:Print("Rend log: " .. (self.debugRend and "ON - cast Rend on the mob" or "off"))
end
function M:ToggleImmuneDebug()
    self.debugImmune = not self.debugImmune
    UC:Print("Immune debug: " .. (self.debugImmune and "ON - cast Rend on the mob" or "off"))
end

-- Alert log: what the spell alerts were told in combat and why, one line per
-- change. Kept with your settings (last 400 lines), so a missing alert can be
-- looked at afterwards; nothing is printed. Hidden values are noted as "hidden".
function A.AlertLog(ab, now, stance, wrongStance, hasTarget, ready, limited)
    local function what(v)
        if UC.IsSecret(v) then return "hidden" end
        if v == nil then return "none" end
        if v == true then return "yes" elseif v == false then return "no" end
        return tostring(v)
    end
    local usable, noRage = A.SpellUsable(ab)
    local cd = UC.GetCooldownLeft(ab.name)
    local key = hasTarget and A.TargetKey() or "-"
    local sig = string.format("%s target#%d %s%s stance:%s%s usable:%s norage:%s cd:%s own:%s trigger:%s glow:%s cdm:%s ready:%s%s sent:%s",
        ab.key, A.TargetNumber(), key:match("^np:") and "plate" or (key:match("^t%d") and "selection" or (key == "-" and "none" or "guid")),
        UC.Clean(UnitIsDead("target")) and " dead" or "",
        tostring(stance), wrongStance and (M:ShowInStance(ab, stance) and "(ticked)" or "(wrong)") or "",
        what(usable), what(noRage), cd == nil and "hidden" or (cd > 0 and "running" or "0"),
        ab.cdUntil and ab.cdUntil > now and "running" or "0",
        ab.procUntil and ab.procUntil > now and (A.StillTarget(ab.procGUID, ab.procGen) and "yes" or "other") or "no",
        ab.glowSignal and "yes" or "no", tostring(ab.cdmState or "-"),
        ready and "yes" or "no", limited and "(paused)" or "", tostring(ab.alertSent))
    if sig == ab.dbgAlertLog then return end
    ab.dbgAlertLog = sig
    local log = M.db.alertLog
    if not log then log = {}; M.db.alertLog = log end
    log[#log + 1] = string.format("%s [%.1f] %s", date and date("%H:%M:%S") or "", now, sig)
    if #log > 400 then table.remove(log, 1) end
end

A.Dbg = Dbg
A.RendLog = RendLog
A.OverpowerLog = OverpowerLog

-- The lines printed while Core.lua works out each icon. They use functions
-- from Targets.lua and Triggers.lua (loaded after this file), so those are
-- looked up in ns.Alerts when a line is printed.

-- /uw immune: why the Rend icon is shown or hidden (printed on change).
function A.DebugRendWhy(ab, now, hasTarget, wrongStance)
    -- /uw immune: say why the icon is shown or hidden (on change).
    local usableRaw = UC.RawSpellUsable(ab.name)
    local why = string.format(
        "target=%s combat=%s dead=%s immune=%s hasDebuff=%s melee=%s cd=%s usable=%s stance=%s",
        tostring(hasTarget and true or false),
        tostring(UC.Clean(UnitAffectingCombat("player"))),
        tostring(UC.Clean(UnitIsDead("target"))),
        tostring(A.TargetImmune(ab)), tostring(A.TargetHasDebuff(ab, now)),
        tostring(UC.InMeleeRange(ab.name)),
        tostring(A.HidesOnCooldown(ab) and A.CooldownLeft(ab, now) or 0),
        UC.IsSecret(usableRaw) and "hidden" or tostring(UC.Clean(usableRaw)),
        wrongStance and "wrong" or "ok")
    if why ~= ab.dbgWhy then
        ab.dbgWhy = why
        UC:Print("|cff88ccff[rend]|r " .. why)
    end
end

-- /uw rend: one short line about Rend on your target, printed when something
-- changes (and kept in the saved Rend log while the Rend alert is on).
function A.RendStatusLine(ab, now, show)
    local key = A.TargetKey()
    local kind = key:find("^np:") and "nameplate" or (key:find("^t%d") and "target only" or "GUID")
    local okC, class = pcall(UnitClassification, "target")
    class = okC and UC.Clean(class) or nil
    local u = ab.debuffUntil and ab.debuffUntil[key]
    local left = u and u - now or nil
    local timer = (left and left > 0) and string.format("%ds left", math.ceil(left)) or "none"
    local nm = A.TargetName()
    local ago = ab.lastCastAt and string.format("%ds ago", math.floor(now - ab.lastCastAt)) or "never"
    local line = string.format("|cffffd100Rend|r  %s [%s]  |  tracked by: %s  |  group/dungeon: %s  |  aura list: %s  |  own timer: %s  |  last Rend cast: %s  =>  %s",
        tostring(nm or "?"), tostring(class or "?"), kind,
        A.InGroupOrInstance() and "yes" or "no", tostring(ab.listState or "-"), timer, ago,
        show and "|cffff5555SHOWN|r" or "|cff00ff00hidden|r")
    local sig = string.format("%s|%s|%s|%s|%s", key, tostring(ab.listState), left and left > 0 and "t" or "-", show and "S" or "h", tostring(class))
    if sig ~= ab.dbgRend then ab.dbgRend = sig; RendLog(line) end
end

-- /uw execute: one short line, printed when something changes.
function A.DebugExecuteLine(ab, now, stance, hasTarget, wrongStance, show)
    local names = { [2457] = "Battle", [2458] = "Berserker", [71] = "Defensive" }
    local function what(v)
        if UC.IsSecret(v) then return "hidden" end
        if v == nil then return "none" end
        return tostring(v)
    end
    local raw, rawNoRage = UC.RawSpellUsable(ab.name or "")
    local hp, hpMax = UnitHealth("target"), UnitHealthMax("target")
    local pct = "no function"
    if UnitHealthPercent then
        local ok, v
        if CurveConstants and CurveConstants.ScaleTo100 then
            ok, v = pcall(UnitHealthPercent, "target", false, CurveConstants.ScaleTo100)
        else
            ok, v = pcall(UnitHealthPercent, "target", false)
        end
        pct = ok and what(v) or "error"
    end
    local frac = A.TargetHealthFraction()
    local cv = A.LowHealthAlpha()
    local curveTxt = cv == nil and "not possible" or (UC.IsSecret(cv) and "hidden number" or tostring(cv))
    local line = string.format("|cffffd100Execute|r  %s  |  target: %s  |  health: %s/%s  |  health percent: %s  |  => %s  |  curve: " .. curveTxt .. "  |  game usable: %s  |  game no rage: %s  |  rage check: %s  |  option: %s  =>  %s",
        names[stance] or "?",
        hasTarget and "yes" or "no",
        what(hp), what(hpMax), pct,
        frac and string.format("%d%%", math.floor(frac * 100 + 0.5)) or "unknown",
        what(raw), what(rawNoRage),
        A.NotEnoughRage(ab) and "NOT ENOUGH" or "ok",
        wrongStance and (M:ShowInStance(ab, stance) and "ON" or "OFF") or "-",
        show and "|cff00ff00SHOWN|r" or "|cffff5555hidden|r")
    if line ~= ab.dbgLine then ab.dbgLine = line; UC:Print(line) end
end

-- /uw overpower: one short line, printed when something changes.
function A.DebugOverpowerLine(ab, now, stance, wrongStance, show)
    local names = { [2457] = "Battle", [2458] = "Berserker", [71] = "Defensive" }
    local raw = A.SpellUsable(ab)
    local game = UC.IsSecret(raw) and "hidden" or (UC.Clean(raw) and "yes" or "no")
    local line = string.format("|cffffd100Overpower|r  %s  |  Bloodthrill seen: %s (glow: %s, Cooldown Manager: %s)  |  game says usable: %s  |  option: %s  =>  %s",
        names[stance] or "?",
        A.BuffProcActive(ab, now) and "|cff00ff00YES|r" or "|cffff5555no|r",
        ab.glowSignal and "yes" or "no", tostring(ab.cdmState or "-"),
        game,
        wrongStance and (M:ShowInStance(ab, stance) and "ON" or "OFF") or "-",
        show and "|cff00ff00SHOWN|r" or "|cffff5555hidden|r")
    if line ~= ab.dbgLine then ab.dbgLine = line; OverpowerLog(line) end
end

-- /uw opcheck: the game's answers about Overpower - usable, rage, cooldown and
-- combo points ("hidden" when the game hides one) - and what the alerts make
-- of them. Printed when something changes; the seconds alone don't count.
function A.DebugUsableLine(ab, now, stance, show)
    local names = { [2457] = "Battle", [2458] = "Berserker", [71] = "Defensive" }
    local function what(v)
        if UC.IsSecret(v) then return "hidden" end
        if v == nil then return "none" end
        if v == true then return "yes" elseif v == false then return "no" end
        return tostring(v)
    end
    local usable, noRage = A.SpellUsable(ab)

    local cd, cdSig = "none", nil
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, ab.rankID or ab.id)
        if ok and UC.IsSecret(info) then
            cd = "hidden"
        elseif ok and type(info) == "table" then
            local start, duration = info.startTime, info.duration
            if UC.IsSecret(start) or UC.IsSecret(duration) then
                cd = "hidden"
            elseif type(start) == "number" and type(duration) == "number" then
                local left = start > 0 and start + duration - now or 0
                cd = left > 0 and string.format("%.1fs", left) or "ready"
                if left > 0 then cdSig = "running" end
            end
        end
    end
    cdSig = cdSig or cd
    local own = ab.cdUntil and ab.cdUntil - now or 0

    local okP, points = pcall(UnitPower, "player", Enum and Enum.PowerType and Enum.PowerType.ComboPoints or 4)
    if not okP then points = nil end
    points = what(points)

    local shown = show and (UC.IsSecret(usable) and "up to the game" or "shown") or "hidden"
    local sig = table.concat({ tostring(stance), what(usable), what(noRage), cdSig, own > 0 and "own" or "-",
                               points, shown, tostring(ab.alertSent) }, "|")
    if sig == ab.dbgUsable then return end
    ab.dbgUsable = sig
    UC:Print(string.format("|cffffd100Overpower|r (spell %s)  %s  |  usable: %s  |  too little rage: %s  |  cooldown: %s (own timer: %s)  |  combo points: %s  =>  icon: %s, spell alert: %s",
        tostring(ab.rankID or ab.id), names[stance] or "?", what(usable), what(noRage), cd,
        own > 0 and string.format("%.1fs", own) or "-", points, shown, ab.alertSent or "-"))
end

-- /uw revenge: one short line, printed when something changes.
function A.DebugRevengeLine(ab, now, stance, wrongStance, show)
    local names = { [2457] = "Battle", [2458] = "Berserker", [71] = "Defensive" }
    local raw = UC.RawSpellUsable(ab.name or "")
    local game = UC.IsSecret(raw) and "hidden" or (UC.Clean(raw) and "yes" or "no")
    local left = ab.procUntil and ab.procUntil - now or 0
    local line = string.format("|cffffd100Revenge|r  %s  |  block/dodge/parry seen: %s  |  game says usable: %s  |  rage: %s  |  option: %s  =>  %s",
        names[stance] or "?",
        left > 0 and string.format("|cff00ff00YES (%ds left)|r", math.ceil(left)) or "|cffff5555no|r",
        game,
        A.NotEnoughRage(ab) and "NOT ENOUGH" or "ok",
        wrongStance and (M:ShowInStance(ab, stance) and "ON" or "OFF") or "-",
        show and "|cff00ff00SHOWN|r" or "|cffff5555hidden|r")
    if line ~= ab.dbgLine then ab.dbgLine = line; UC:Print(line) end
end
