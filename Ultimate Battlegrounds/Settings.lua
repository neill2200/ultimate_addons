-- Ultimate Battlegrounds - Settings window
-- The same layout as Ultimate Combat's settings: on the left a column of
-- cards - first "Ultimate Battlegrounds" (the features that work everywhere),
-- then one card per battleground (Warsong Gulch, Arathi Basin, Alterac
-- Valley, Darkspear Islands). On the right a row of tabs, one per feature of the selected card,
-- and below them the settings of the selected tab (scrolls when long).
-- Resizable and movable; size and last page are remembered.
-- Opened by left-clicking the minimap button, or with /ubg.
--
-- The window engine (widgets, artwork, scroll bar) comes from Ultimate
-- Combat's Settings.lua so both windows look and behave the same.
-- Pages come from UBG:RegisterSettingsPage(); icons are placeholders.

local _, UBG = ...

local win, pages, current = nil, {}, nil
local registered = {} -- every page from UBG:RegisterSettingsPage()
local groups = {}     -- the cards on the left: { key, title, icon, ..., pages = {...} }
local currentGroup    -- key of the selected card
local pools = { title = {}, header = {}, label = {}, check = {}, radio = {}, stepper = {}, button = {}, select = {} }
local used = {}
local TOGGLE_W, TOGGLE_H = 36, 16     -- slide toggle on screen
local TOGGLE_GAP = 10                 -- space between a toggle and its icon or text
local TOGGLE_V0, TOGGLE_V1 = 22 / 128, 106 / 128 -- its rows in ToggleOff / ToggleOn
local HEADER_W, HEADER_H = 320, 30 -- size of a section heading plate
local TITLE_CAP = 12 / 512 -- TitleBar.tga is 512 x 32, ends 12 px
local HEADER_CAP = math.floor(12 * HEADER_H / 32 + 0.5) -- width of an end on screen
local Render, UpdateCards, UpdateTabs
local ToggleSelectList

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

local function ToggleModule(name, on)
    if on then UBG:EnableModule(name) else UBG:DisableModule(name) end
end

local function Percent(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end

local function StepScale(v, d)
    return math.max(0.5, math.min(2, math.floor((v + d * 0.1) * 10 + 0.5) / 10))
end

---------------------------------------------------------------------------
-- Test mode
-- A Test button shows the module's frames with example values for a few
-- seconds. Clicking it again, or closing the window ends it.
---------------------------------------------------------------------------

local TEST_SECONDS = 10
local testing = {}     -- module name -> true while its test runs
local testToken = 0

local function IsTesting(name)
    if name then return testing[name] or false end
    return next(testing) ~= nil
end

local panelOpenedByTest = false

-- The honor/marks box and the gear list belong outside a battleground: they
-- hide while a battleground's panel is tested (like in a real match).
local function UpdateOutsideParts()
    for _, n in ipairs({ "Wallet", "Gear" }) do
        local m = UBG.modules[n]
        if m and m.Update then Safe(m.Update) end
    end
end

local function EndTests()
    testToken = testToken + 1
    UBG.testBG = nil
    if panelOpenedByTest then
        panelOpenedByTest = false
        local mw = UBG.modules.MapWindow
        if mw and mw.Close then Safe(mw.Close, mw) end
    end
    for name in pairs(testing) do
        local m = UBG.modules[name]
        if m and m.SetTest then Safe(m.SetTest, m, false) end
    end
    wipe(testing)
    UBG.testMode = false
    UpdateOutsideParts()
    if Render then Render() end
end

-- names: list of module names; bg: the battleground whose panel is shown.
-- keep: runs until stopped (no time limit).
local function StartTest(names, keep, bg)
    EndTests()
    UBG.testBG = bg -- the test of one battleground's panel
    names = names or UBG.moduleOrder
    for _, name in ipairs(names) do
        local m = UBG.modules[name]
        if m and m.enabled and m.SetTest then
            Safe(m.SetTest, m, true)
            testing[name] = true
        end
    end
    UBG.testMode = next(testing) ~= nil
    UpdateOutsideParts()
    -- the timer, flags, towers and stats only show in the map panel: open it
    local mw = UBG.modules.MapWindow
    if UBG.testMode and mw and mw.enabled and mw.Open then
        -- open already (on its own outside a battleground): it shows the map
        -- for the test and goes back to how it was afterwards
        if not mw:IsOpen() then panelOpenedByTest = true end
        Safe(mw.Open, mw)
    end
    if keep then return end
    local token = testToken
    C_Timer.After(TEST_SECONDS, function()
        if token == testToken then EndTests() end
    end)
end

-- What the panel shows in a battleground, with example values.
local PANEL_MODULES = { "WinTimer", "MatchTimer", "Score", "Objectives", "MatchStats", "MapWindow", "Enemies" }
local function BGTestButton(key)
    local L = UBG.L
    local running = UBG.testBG == key
    return { kind = "button", tip = L.S_TEST_BG_TIP,
             text = running and L.S_TEST_STOP or string.format(L.S_TEST_BG, TEST_SECONDS),
             func = function()
                 if running then EndTests() else StartTest(PANEL_MODULES, nil, key) end
             end }
end

-- "Move it" button of a module: shows only its frames so they can be dragged.
local function MoveButton(m)
    local L = UBG.L
    return { kind = "button", text = m.moving and L.S_MOVE_STOP or L.S_MOVE_THIS, tip = L.S_MOVE_THIS_TIP,
             func = function() m:SetMoving(not m.moving) end }
end

-- Helpers for building pages.
UBG.SettingsUI = {
    ToggleModule = ToggleModule,
    Percent = Percent,
    StepScale = StepScale,
    MoveButton = MoveButton,
}

---------------------------------------------------------------------------
-- Pages: each returns a list of entries
--   section  { text }                         gold heading
--   label    { text, warning, color }         grey wrapped text (orange if warning, or the given { r, g, b })
--   check    { text, checked, func, tip, disabled, icon, inline, indent }
--   radio    { text, checked, func }          options of a group stand side by side
--   stepper  { text, display, change(delta), disabled }
--   button   { text, func, tip, disabled }
--   select   { options = { { value, text }, ... }, value, placeholder, func(value), tip }
---------------------------------------------------------------------------

-- A small confirmation window in the style of the settings, with a warning
-- line (and optionally a name box). The apply button runs the action.
local Slice9, Slice3 -- defined with the other artwork helpers further down
local StepButton
local ArtButton -- defined with the other artwork helpers further down
local confirm
-- opts (optional): button = text of the apply button; input = start text of a
-- name box shown above the buttons. With a box, onApply gets its text and
-- may return false, message to keep the window open and show the message.
local function ShowConfirm(text, warning, onApply, opts)
    if not confirm then
        confirm = CreateFrame("Frame", "UltimateBattlegroundsConfirm", UIParent)
        confirm:SetSize(400, 170)
        confirm:SetPoint("CENTER", 0, 120)
        confirm:SetFrameStrata("DIALOG")
        confirm:EnableMouse(true)
        confirm:SetClampedToScreen(true)
        confirm.art = Slice9(confirm, UBG.MEDIA .. "Popup", 12)
        confirm.title = confirm:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        confirm.title:SetPoint("TOP", 0, -14)
        confirm.title:SetText("Ultimate BGs")
        confirm.text = confirm:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        confirm.text:SetPoint("TOPLEFT", 20, -40)
        confirm.text:SetPoint("TOPRIGHT", -20, -40)
        confirm.text:SetJustifyH("CENTER")
        confirm.text:SetWordWrap(true)
        confirm.warning = confirm:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        confirm.warning:SetPoint("TOPLEFT", confirm.text, "BOTTOMLEFT", 0, -10)
        confirm.warning:SetPoint("TOPRIGHT", confirm.text, "BOTTOMRIGHT", 0, -10)
        confirm.warning:SetJustifyH("CENTER")
        confirm.warning:SetWordWrap(true)
        confirm.warning:SetTextColor(1, 0.5, 0)
        confirm.apply = ArtButton(confirm, 160, 24)
        confirm.apply:SetPoint("BOTTOMRIGHT", confirm, "BOTTOM", -4, 16)
        confirm.apply:SetScript("OnClick", function()
            local fn = confirm.onApply
            if confirm.input:IsShown() then
                local ok, msg = true, nil
                if fn then ok, msg = fn(confirm.input:GetText()) end
                if ok == false then
                    confirm.warning:SetText(msg or "")
                    return
                end
                confirm:Hide()
                return
            end
            confirm:Hide()
            if fn then fn() end
        end)
        -- the name box (only for prompts that ask for a name)
        confirm.input = CreateFrame("EditBox", nil, confirm, "InputBoxTemplate")
        confirm.input:SetSize(260, 24)
        confirm.input:SetPoint("BOTTOM", confirm, "BOTTOM", 0, 52)
        confirm.input:SetAutoFocus(false)
        confirm.input:SetMaxBytes((UBG.PROFILE_NAME_MAX or 48) + 1) -- (+1: the game counts the end marker)
        confirm.input:SetFontObject(GameFontHighlight)
        confirm.input:SetScript("OnEscapePressed", function() confirm:Hide() end)
        confirm.input:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        confirm.input:Hide()
        confirm.cancel = ArtButton(confirm, 160, 24)
        confirm.cancel:SetPoint("BOTTOMLEFT", confirm, "BOTTOM", 4, 16)
        confirm.cancel:SetText(CANCEL or "Cancel")
        confirm.cancel:SetScript("OnClick", function() confirm:Hide() end)
        -- entering combat cancels it
        confirm:RegisterEvent("PLAYER_REGEN_DISABLED")
        confirm:SetScript("OnEvent", function(self) self:Hide() end)
    end
    opts = opts or {}
    confirm.apply:SetText(opts.button or OKAY or "OK")
    confirm.text:SetText(text)
    confirm.warning:SetText(warning or "")
    confirm.onApply = onApply
    if opts.input then
        confirm:SetHeight(210)
        confirm.input:SetText(opts.input)
        confirm.input:Show()
    else
        confirm:SetHeight(170)
        confirm.input:Hide()
    end
    confirm:Show()
    if opts.input then
        confirm.input:SetFocus()
        confirm.input:HighlightText()
    end
end

---------------------------------------------------------------------------
-- Pages of the "Ultimate Battlegrounds" card
---------------------------------------------------------------------------

local function GeneralEntries()
    local L = UBG.L
    return {
        { kind = "check", text = L.S_MINIMAP, tip = L.S_MINIMAP_TIP,
          checked = UBG.modules.Minimap.enabled,
          func = function() ToggleModule("Minimap", not UBG.modules.Minimap.enabled) end },
        { kind = "button", text = UBG.db.locked and L.S_MOVE_THIS or L.S_MOVE_STOP, tip = L.S_MOVE_MODE_TIP,
          func = function() UBG:SetLocked(not UBG.db.locked, true) end },
        { kind = "button", text = L.S_RESET, tip = L.S_RESET_TIP,
          func = function()
              ShowConfirm(L.S_RESET_CONFIRM, L.S_RESET_WARNING, function()
                  if IsTesting() then EndTests() end
                  UBG:ResetCharacter()
                  if Render then Render() end
              end)
          end },
        { kind = "section", text = L.S_ABOUT },
        { kind = "label", text = "Ultimate BGs v" .. UBG.version },
        { kind = "button", text = L.S_CHANGELOG, tip = L.S_CHANGELOG_TIP,
          func = function() if UBG.ShowChangelog then UBG.ShowChangelog() end end },
        { kind = "label", warning = true, text = L.S_ALPHA_NOTE },
    }
end

-- "Enabled" toggle, then Move it / Test of a module.
local function ModuleHead(name, canMove)
    local L, m = UBG.L, UBG.modules[name]
    local e = {}
    if not m.alwaysOn then
        e[1] = { kind = "check", text = L.S_ENABLED, checked = m.enabled,
                 func = function() ToggleModule(name, not m.enabled) end }
    end
    if canMove then e[#e + 1] = MoveButton(m) end
    return e, m
end

local function Add(list, more) for _, x in ipairs(more) do list[#list + 1] = x end return list end

local function QueueEntries()
    local L = UBG.L
    local e, m = ModuleHead("QueueAlert", false) -- the countdown lives in the map panel
    local db = m.db
    return Add(e, {
        { kind = "section", text = L.S_Q_POP },
        { kind = "check", text = L.S_SPLASH, checked = db.splash, func = function() db.splash = not db.splash end },
        { kind = "check", text = L.S_Q_COUNTDOWN, checked = db.countdown,
          func = function() db.countdown = not db.countdown end },
        { kind = "stepper", text = L.S_Q_WARN, display = db.warnAt > 0 and (db.warnAt .. " s") or L.OFF,
          change = function(d) db.warnAt = math.max(0, math.min(60, db.warnAt + d * 5)) end },
        { kind = "section", text = L.S_Q_WAIT },
        { kind = "check", text = L.S_Q_SHOW_WAIT, checked = db.showWait,
          func = function() db.showWait = not db.showWait end },
    })
end

local function TimerEntries()
    local L = UBG.L
    local e, m = ModuleHead("MatchTimer", false)
    local db = m.db
    return Add(e, {
        { kind = "label", text = L.S_T_INFO },
        { kind = "check", text = L.S_T_GATES, checked = db.gates, func = function() db.gates = not db.gates end },
        { kind = "check", text = L.S_T_ELAPSED, checked = db.elapsed, func = function() db.elapsed = not db.elapsed end },
    })
end

local function WalletEntries()
    local L = UBG.L
    local e, m = ModuleHead("Wallet", false) -- lives in the panel
    local db = m.db
    return Add(e, {
        { kind = "label", text = L.S_W_INFO },
        { kind = "check", text = L.S_W_CURRENCY, checked = db.currency,
          func = function() db.currency = not db.currency; m:ApplySettings() end },
        { kind = "check", text = L.S_W_REP, checked = db.rep,
          func = function() db.rep = not db.rep; m:ApplySettings() end },
        { kind = "check", text = L.S_W_HIDE_EXALTED, tip = L.S_W_HIDE_EXALTED_TIP, checked = db.hideExalted,
          func = function()
              db.hideExalted = not db.hideExalted
              m:ApplySettings()
              local ms = UBG.modules.MatchStats
              if ms and ms.Redraw then pcall(ms.Redraw) end
          end },
        { kind = "check", text = L.S_W_MARKALERT, tip = L.S_W_MARKALERT_TIP, checked = db.markAlert ~= false,
          func = function() db.markAlert = not (db.markAlert ~= false) end },
        { kind = "check", text = L.S_W_GEAR, tip = L.S_W_GEAR_TIP,
          checked = UBG.modules.Gear and UBG.modules.Gear.enabled,
          func = function()
              local g = UBG.modules.Gear
              if not g then return end
              if g.enabled then UBG:DisableModule("Gear") else UBG:EnableModule("Gear") end
          end },
    })
end

local function WinEntries()
    local L = UBG.L
    local e = ModuleHead("WinTimer", false)
    table.insert(e, 1, { kind = "label", text = L.S_WIN_INFO })
    return e
end

local function StatsEntries()
    local L = UBG.L
    local e, m = ModuleHead("MatchStats", false)
    local db = m.db
    Add(e, {
        { kind = "label", text = L.S_ST_INFO },
        { kind = "check", text = L.S_ST_LEAVE, tip = L.S_ST_LEAVE_TIP, checked = db.leaveSummary ~= false,
          func = function() db.leaveSummary = not (db.leaveSummary ~= false) end },
        { kind = "button", text = L.S_ST_LEAVE_SHOW, func = function() m.ShowSummaryExample() end },
        { kind = "section", text = L.S_ST_SHOW },
    })
    for _, s in ipairs(m.STATS) do
        e[#e + 1] = { kind = "check", text = L[s.label], icon = UBG.ICON, checked = db.show[s.key],
                      func = function() db.show[s.key] = not db.show[s.key]; m:ApplySettings() end }
    end
    do
        e[#e + 1] = { kind = "check", text = L.S_ST_REP, tip = L.S_ST_REP_TIP, icon = UBG.ICON, checked = db.show.rep ~= false,
                      func = function() db.show.rep = not (db.show.rep ~= false); m:ApplySettings() end }
    end
    return e
end

local function AnnouncerEntries()
    local L = UBG.L
    local e, m = ModuleHead("Announcer", true)
    local db = m.db
    return Add(e, {
        { kind = "label", text = L.S_AN_INFO },
        { kind = "stepper", text = L.S_AN_SIZE, display = tostring(db.textSize),
          change = function(d) db.textSize = math.max(20, math.min(80, db.textSize + d * 4)); m:ApplySettings() end },
        { kind = "stepper", text = L.S_AN_HOLD, display = db.hold .. " s",
          change = function(d) db.hold = math.max(1, math.min(10, db.hold + d)) end },
        { kind = "section", text = L.S_AN_EVENTS },
        { kind = "check", text = L.S_AN_START, icon = UBG.ICON, checked = db.events.start,
          func = function() db.events.start = not db.events.start end },
        { kind = "check", text = L.S_AN_WIN, icon = UBG.ICON, checked = db.events.win,
          func = function() db.events.win = not db.events.win end },
        { kind = "check", text = L.S_AN_LOSS, icon = UBG.ICON, checked = db.events.loss,
          func = function() db.events.loss = not db.events.loss end },
    })
end

local function TweakEntries()
    local L = UBG.L
    local e, m = ModuleHead("Tweaks", false)
    local db = m.db
    return Add(e, {
        { kind = "check", text = L.S_TW_RELEASE, tip = L.S_TW_RELEASE_TIP, checked = db.autoRelease,
          func = function() db.autoRelease = not db.autoRelease end },
        { kind = "check", text = L.S_TW_LEAVE, tip = L.S_TW_LEAVE_TIP, checked = db.autoLeave,
          func = function() db.autoLeave = not db.autoLeave end },
        { kind = "stepper", text = L.S_TW_LEAVE_DELAY, display = db.leaveDelay .. " s", disabled = not db.autoLeave, indent = 20,
          change = function(d) db.leaveDelay = math.max(0, math.min(60, db.leaveDelay + d * 5)) end },
    })
end

local function EnemyEntries()
    local L = UBG.L
    local e, m = ModuleHead("Enemies", false) -- lives next to the map panel
    local db = m.db
    return Add(e, {
        { kind = "label", text = L.S_EN_INFO },
        { kind = "check", text = L.S_EN_AV, tip = L.S_EN_AV_TIP, checked = db.inAV,
          func = function()
              db.inAV = not db.inAV
              if m.Update then m.Update() end
              local mw = UBG.modules.MapWindow
              if mw and mw.EnemyLabel then mw.EnemyLabel() end
          end },
    })
end

local function MapWindowEntries()
    local L, UI = UBG.L, UBG.SettingsUI
    local e, m = ModuleHead("MapWindow", false)
    local db = m.db
    Add(e, {
        { kind = "label", text = L.S_MW_INFO },
        { kind = "button", text = L.S_MW_OPEN, func = function() m:Toggle() end },
        { kind = "stepper", text = L.S_MW_SIZE, tip = L.S_MW_SIZE_TIP,
          display = math.floor((db.scale or 1) * 100 + 0.5) .. "%",
          change = function(d)
              db.scale = math.max(0.5, math.min(1.5, math.floor(((db.scale or 1) + d * 0.05) * 100 + 0.5) / 100))
              m:ApplyScale()
          end },
        { kind = "button", text = L.S_MW_SIZE_RESET, disabled = (db.scale or 1) == 1,
          func = function() db.scale = 1; m:ApplyScale() end },
        { kind = "section", text = L.S_MW_TAB_SECTION },
        { kind = "check", text = L.S_MW_TAB, checked = db.tab, func = function() db.tab = not db.tab; m:ApplySettings() end },
        { kind = "button", text = L.S_MW_TAB_RESET, tip = L.S_MW_TAB_RESET_TIP, disabled = not db.tab,
          func = function() db.tabPoint = nil; m:ApplySettings() end },
        { kind = "section", text = L.S_MW_GAME },
    })
    local o = m:GameOptions()
    if o then
        local opacity = math.floor((1 - (tonumber(o.opacity) or 0)) * 100 + 0.5)
        Add(e, {
            { kind = "check", text = L.S_MW_SHOWMAP, tip = L.S_MW_SHOWMAP_TIP, checked = db.showMap,
              func = function() m:SetShowMap(not db.showMap) end },
            { kind = "check", text = L.S_MW_TEAM, checked = o.showPlayers and true or false,
              func = function() m:SetGameOption("showPlayers", not o.showPlayers) end },
            { kind = "stepper", text = L.S_MW_OPACITY, display = opacity .. "%",
              change = function(d)
                  local v = math.max(0, math.min(100, opacity + d * 10))
                  m:SetGameOption("opacity", 1 - v / 100)
              end },
        })
    else
        e[#e + 1] = { kind = "label", warning = true, text = L.S_MW_NO_GAME }
    end
    return e
end

-- Battleground cards ------------------------------------------------------

local BG_TITLES = { WSG = "BG_WSG", AB = "BG_AB", AV = "BG_AV", DI = "BG_DI" }

-- The two tests of a battleground card: its panel, and the summary you get
-- when you leave it.
local function AddBGTests(e, key)
    local L = UBG.L
    e[#e + 1] = BGTestButton(key)
    e[#e + 1] = { kind = "button", text = L.S_TEST_SUMMARY, tip = L.S_TEST_SUMMARY_TIP,
                  func = function()
                      local m = UBG.modules.MatchStats
                      if m and m.ShowSummaryExample then m.ShowSummaryExample(key, L[BG_TITLES[key]]) end
                  end }
end

local function HowToAlert(e, cfg)
    local L = UBG.L
    e[#e + 1] = { kind = "check", text = L.S_SPLASH, checked = cfg.splash, func = function() cfg.splash = not cfg.splash end }
end

local function ObjectivesOff(e)
    local L, m = UBG.L, UBG.modules.Objectives
    if not m.enabled then
        e[#e + 1] = { kind = "check", text = L.S_ENABLED, checked = false,
                      func = function() ToggleModule("Objectives", true) end }
    end
end

-- How alerts are shown: the same in every battleground, so on the main card.
local function AlertEntries()
    local L, m = UBG.L, UBG.modules.Objectives
    local e = {
        { kind = "check", text = L.S_ENABLED, checked = m.enabled,
          func = function() ToggleModule("Objectives", not m.enabled) end },
        { kind = "label", text = L.S_AL_INFO },
        { kind = "section", text = L.S_ALERTS },
    }
    HowToAlert(e, m.db.alerts)
    -- the big text is drawn by the Announcer: say so when it is off
    local an = UBG.modules.Announcer
    if an and not an.enabled then
        e[#e + 1] = { kind = "label", warning = true, text = L.S_AL_NEED_ANNOUNCER }
    end
    return e
end

-- Which events alert: on each battleground's card.
local EVENTS = {
    WSG = { { "flagTaken", "S_BG_FLAG_TAKEN" }, { "flagDropped", "S_BG_FLAG_DROPPED" },
            { "flagReturned", "S_BG_FLAG_RETURNED" }, { "flagCaptured", "S_BG_FLAG_CAPTURED" } },
    AB = { { "baseAssault", "S_BG_ASSAULT" }, { "baseTaken", "S_BG_TAKEN" }, { "baseDefended", "S_BG_DEFENDED" } },
    AV = { { "baseAssault", "S_BG_ASSAULT" }, { "baseTaken", "S_BG_TAKEN" }, { "baseDefended", "S_BG_DEFENDED" } },
    DI = { { "flagTaken", "S_DI_FLAG_TAKEN" }, { "flagDropped", "S_DI_FLAG_DROPPED" },
           { "flagCaptured", "S_DI_FLAG_CAPTURED" }, { "baseTaken", "S_DI_POINT_TAKEN" } },
}
local ONLY_ENEMY = { WSG = "S_BG_ONLY_ENEMY", AB = "S_BG_ONLY_OURS", AV = "S_BG_ONLY_OURS", DI = "S_DI_ONLY_ENEMY" }

local function EventEntries(key)
    return function()
        local L, m = UBG.L, UBG.modules.Objectives
        local cfg = m.db[key]
        local e = { { kind = "label", text = string.format(L.S_BG_INFO, L[BG_TITLES[key]]) } }
        ObjectivesOff(e)
        AddBGTests(e, key)
        e[#e + 1] = { kind = "section", text = L.S_AN_EVENTS }
        for _, k in ipairs(EVENTS[key]) do
            e[#e + 1] = { kind = "check", text = L[k[2]], icon = UBG.ICON, checked = cfg[k[1]],
                          func = function() cfg[k[1]] = not cfg[k[1]] end }
        end
        e[#e + 1] = { kind = "check", text = L[ONLY_ENEMY[key]], checked = cfg.onlyOurs, indent = 20,
                      func = function() cfg.onlyOurs = not cfg.onlyOurs end }
        e[#e + 1] = { kind = "label", text = L.S_EV_HOW }
        if key == "DI" then e[#e + 1] = { kind = "label", warning = true, text = L.S_DI_NOTE } end
        return e
    end
end

local function WSGCarrierEntries()
    local L, m = UBG.L, UBG.modules.Objectives
    local cfg = m.db.WSG
    local e = { { kind = "label", text = L.S_FC_INFO } }
    ObjectivesOff(e)
    e[#e + 1] = { kind = "check", text = L.S_FC_SHOW, checked = cfg.carriers, func = function() cfg.carriers = not cfg.carriers end }
    e[#e + 1] = { kind = "check", text = L.S_FC_ARROW, checked = cfg.heldTime, disabled = not cfg.carriers,
                  func = function() cfg.heldTime = not cfg.heldTime end }
    return e
end

local function DICarrierEntries()
    local L, m = UBG.L, UBG.modules.Objectives
    local cfg = m.db.DI
    local e = { { kind = "label", text = L.S_DI_FC_INFO } }
    ObjectivesOff(e)
    e[#e + 1] = { kind = "check", text = L.S_FC_SHOW, checked = cfg.carrier, func = function() cfg.carrier = not cfg.carrier end }
    e[#e + 1] = { kind = "check", text = L.S_FC_ARROW, checked = cfg.heldTime, disabled = not cfg.carrier,
                  func = function() cfg.heldTime = not cfg.heldTime end }
    return e
end

local function PointEntries(key, info)
    return function()
        local L, m = UBG.L, UBG.modules.Objectives
        local cfg = m.db[key]
        local e = { { kind = "label", text = L[info] } }
        ObjectivesOff(e)
        e[#e + 1] = { kind = "check", text = L.S_DI_POINTS_SHOW, checked = cfg.points, func = function() cfg.points = not cfg.points end }
        e[#e + 1] = { kind = "stepper", text = L.S_DI_SECONDS, tip = L.S_DI_SECONDS_TIP, display = UBG.FormatTime(cfg.seconds or 60),
                      disabled = not cfg.points,
                      change = function(d) cfg.seconds = math.max(10, math.min(600, (cfg.seconds or 60) + d * 5)) end }
        return e
    end
end

local function TowerEntries()
    local L, m = UBG.L, UBG.modules.Objectives
    local cfg = m.db.AV
    local e = { { kind = "label", text = L.S_TW_INFO } }
    ObjectivesOff(e)
    e[#e + 1] = { kind = "check", text = L.S_TW_SHOW, checked = cfg.towers, func = function() cfg.towers = not cfg.towers end }
    e[#e + 1] = { kind = "stepper", text = L.S_DI_SECONDS, tip = L.S_DI_SECONDS_TIP, display = UBG.FormatTime(cfg.seconds or 300),
                  disabled = not cfg.towers,
                  change = function(d) cfg.seconds = math.max(10, math.min(600, (cfg.seconds or 300) + d * 10)) end }
    return e
end

---------------------------------------------------------------------------
-- Page registry
--   UBG:RegisterSettingsPage({
--       key    = "alerts",        unique name within its card
--       title  = "S_ALERTS",      translation key (or a function returning the title)
--       build  = function() return { entries } end,
--       order  = 10,              position of the tab
--       group  = "WSG",           the card it is on (nil = "Ultimate Battlegrounds")
--   })
---------------------------------------------------------------------------

function UBG:RegisterSettingsPage(def)
    for i, p in ipairs(registered) do
        if p.key == def.key and p.group == def.group then
            registered[i] = def
            return
        end
    end
    registered[#registered + 1] = def
end

-- The cards on the left: the addon itself, then one per battleground.
-- Icons: the UB emblem on the main card, each battleground's own icon on its card.
local CARDS = {
    { key = "core", title = "Ultimate BGs", color = "e6cc80" },
    -- each battleground with its own icon: its Mark of Honor (Darkspear
    -- Islands has none in the old game: a Darkspear troll)
    { key = "WSG", title = "BG_WSG", color = "8fd14f", icon = "Interface\\Icons\\INV_Misc_Rune_07" },
    { key = "AB", title = "BG_AB", color = "f2c14e", icon = "Interface\\Icons\\INV_Jewelry_Amulet_07" },
    { key = "AV", title = "BG_AV", color = "a0c8ff", icon = "Interface\\Icons\\INV_Jewelry_Necklace_21" },
    { key = "DI", title = "BG_DI", color = "4fd1c5", icon = "Interface\\Icons\\Achievement_Character_Troll_Male" },
}

local function BuildPages()
    local L = UBG.L
    pages = {}
    for i, def in ipairs(registered) do
        local title = def.title
        if type(title) == "function" then title = title() else title = L[title] or title end
        pages[#pages + 1] = { key = def.key, title = title, build = def.build,
                              group = def.group or "core", order = def.order or 50, index = i }
    end
    table.sort(pages, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.index < b.index
    end)
    groups = {}
    for _, c in ipairs(CARDS) do
        local g = { key = c.key, title = L[c.title] or c.title, color = c.color, version = UBG.version,
                    icon = c.icon or UBG.ICON, coords = { 0.07, 0.93, 0.07, 0.93 } }
        -- the addon's own card: a gear, like Ultimate Combat (the emblem is already in the title bar)
        if c.key == "core" then g.icon, g.coords = "Interface\\Icons\\INV_Misc_Gear_01", { 0.07, 0.93, 0.07, 0.93 } end
        if c.key ~= "core" then g.noSub = true end -- battleground cards: the name alone
        g.pages = {}
        for _, p in ipairs(pages) do
            if p.group == g.key then g.pages[#g.pages + 1] = p end
        end
        groups[#groups + 1] = g
    end
end

local function GroupOf(key)
    for _, g in ipairs(groups) do if g.key == key then return g end end
end

-- Selects a card and its first tab (the caller can pick another tab after).
local function SelectGroup(key)
    local g = GroupOf(key) or groups[1]
    currentGroup = g.key
    current = g.pages[1] and g.pages[1].key
end

UBG:RegisterSettingsPage({ key = "general", title = "S_GENERAL", build = GeneralEntries, order = 0 })
UBG:RegisterSettingsPage({ key = "queue", title = "S_QUEUE", build = QueueEntries, order = 10 })
UBG:RegisterSettingsPage({ key = "timer", title = "S_TIMER", build = TimerEntries, order = 20 })
UBG:RegisterSettingsPage({ key = "wallet", title = "S_WALLET", build = WalletEntries, order = 12 })
UBG:RegisterSettingsPage({ key = "stats", title = "S_STATS", build = StatsEntries, order = 30 })
UBG:RegisterSettingsPage({ key = "announcer", title = "S_ANNOUNCER", build = AnnouncerEntries, order = 40 })
UBG:RegisterSettingsPage({ key = "alerts", title = "S_ALERTS", build = AlertEntries, order = 45 })
UBG:RegisterSettingsPage({ key = "mapwindow", title = "S_MAPWIN", build = MapWindowEntries, order = 47 })
UBG:RegisterSettingsPage({ key = "enemies", title = "S_ENEMIES", build = EnemyEntries, order = 48 })
UBG:RegisterSettingsPage({ key = "tweaks", title = "S_TWEAKS", build = TweakEntries, order = 50 })
UBG:RegisterSettingsPage({ key = "languages", title = "S_LANGUAGES", order = 100, build = function()
    local L = UBG.L
    local lang = UBG.db.language
    return {
        { kind = "section", text = L.LANG_DEFAULT },
        { kind = "radio", text = L.LANG_AUTO, checked = (lang == nil or lang == "auto"),
          func = function() UBG.db.language = "auto" end },
        { kind = "section", text = L.LANG_MORE },
        { kind = "radio", text = "Català", checked = (lang == "caES"),
          func = function() UBG.db.language = "caES" end },
        { kind = "label", text = L.LANG_NOTE },
        { kind = "button", text = L.LANG_RELOAD, func = function() ReloadUI() end },
    }
end })
UBG:RegisterSettingsPage({ key = "carriers", title = "S_FLAGS", build = WSGCarrierEntries, order = 20, group = "WSG" })
UBG:RegisterSettingsPage({ key = "carriers", title = "S_FLAGS", build = DICarrierEntries, order = 20, group = "DI" })
for _, key in ipairs({ "WSG", "AB", "AV", "DI" }) do
    UBG:RegisterSettingsPage({ key = "events", title = "S_EVENTS", build = EventEntries(key), order = 10, group = key })
end
UBG:RegisterSettingsPage({ key = "towers", title = "S_TOWERS", build = TowerEntries, order = 30, group = "AV" })
UBG:RegisterSettingsPage({ key = "points", title = "S_DI_POINTS", build = PointEntries("DI", "S_DI_POINTS_INFO"), order = 30, group = "DI" })
UBG:RegisterSettingsPage({ key = "points", title = "S_AB_POINTS", build = PointEntries("AB", "S_AB_POINTS_INFO"), order = 30, group = "AB" })
UBG:RegisterSettingsPage({ key = "win", title = "S_WIN", build = WinEntries, order = 40, group = "AB" })
UBG:RegisterSettingsPage({ key = "win", title = "S_WIN", build = WinEntries, order = 40, group = "DI" })
-- (the base timer bars are gone: the Bases and Towers lists count down)

-- Widgets (pooled, reused on every render)
---------------------------------------------------------------------------

local function ShowTip(self)
    local e = self.entry
    if not (e and (e.tip or e.spell)) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    -- e.spell: the game's own tooltip of that spell (id), like on the action bar.
    local spellShown = false
    if e.spell then
        local id = e.spell
        if type(id) == "function" then local ok, v = pcall(id); id = ok and v or nil end
        if type(id) == "number" and GameTooltip.SetSpellByID then
            local ok = pcall(GameTooltip.SetSpellByID, GameTooltip, id)
            spellShown = ok and GameTooltip:NumLines() > 0
        end
    end
    if e.tip then
        if spellShown then GameTooltip:AddLine(" ") end
        GameTooltip:AddLine(e.tip, 1, 1, 1, true)
    end
    GameTooltip:Show()
end

-- The open list of a drop-down (one at a time, drawn above the window).
local selectList
local function HideSelectList()
    if selectList then selectList:Hide() end
end

ToggleSelectList = function(box)
    local e = box.entry
    if not e then return end
    if selectList and selectList:IsShown() and selectList.box == box then HideSelectList() return end
    if not selectList then
        selectList = CreateFrame("Frame", nil, win)
        selectList:SetFrameStrata("DIALOG")
        selectList.art = Slice9(selectList, UBG.MEDIA .. "Popup", 12)
        selectList.rows = {}
    end
    selectList.box = box
    for _, r in ipairs(selectList.rows) do r:Hide() end
    for i, opt in ipairs(e.options or {}) do
        local r = selectList.rows[i]
        if not r then
            r = CreateFrame("Button", nil, selectList)
            r:SetHeight(20)
            r:SetHighlightTexture(UBG.MEDIA .. "Glow", "BLEND")
            r.fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            r.fs:SetPoint("LEFT", 8, 0)
            r:SetScript("OnClick", function(self)
                HideSelectList()
                local entry = self.box and self.box.entry
                if entry and entry.func then Safe(entry.func, self.value) end
                if Render then Render() end
            end)
            selectList.rows[i] = r
        end
        r.box, r.value = box, opt.value
        r.fs:SetText(opt.text)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", selectList, "TOPLEFT", 4, -4 - (i - 1) * 20)
        r:SetPoint("TOPRIGHT", selectList, "TOPRIGHT", -4, -4 - (i - 1) * 20)
        r:Show()
    end
    selectList:SetSize(box:GetWidth(), 8 + #(e.options or {}) * 20)
    selectList:ClearAllPoints()
    selectList:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
    selectList:Show()
end

local function Acquire(kind, parent)
    used[kind] = (used[kind] or 0) + 1
    local w = pools[kind][used[kind]]
    if w then return w end
    if kind == "title" then
        w = CreateFrame("Frame", nil, parent)
        w:SetHeight(30)
        w.fs = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        w.fs:SetPoint("LEFT", 6, 0)
    elseif kind == "header" then
        -- section heading on the title plate (Media\TitleBar), title centred.
        -- Drawn in three parts so it can grow with the text: both ends keep
        -- their shape, only the middle gets longer.
        w = CreateFrame("Frame", nil, parent)
        w:SetSize(HEADER_W, HEADER_H)
        w.art = Slice3(w, UBG.MEDIA .. "TitleBar", TITLE_CAP, HEADER_CAP)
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
            -- round gold ring, with an amber gem when it is chosen
            w:SetNormalTexture(UBG.MEDIA .. "RadioOff")
            w:SetCheckedTexture(UBG.MEDIA .. "RadioOn")
            w:SetHighlightTexture(UBG.MEDIA .. "RadioOff", "ADD")
            w:GetHighlightTexture():SetAlpha(0.35)
        else
            -- slide toggle: dark when off, clear amber when on. Drawn in three
            -- parts (Media\ToggleOff, ToggleOn) so only the width changes:
            -- both rounded ends keep their shape, the middle stretches.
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
            w.offParts, w.onParts = Parts(UBG.MEDIA .. "ToggleOff", 1), Parts(UBG.MEDIA .. "ToggleOn", 3)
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
        -- optional icon between the box and the text (ability list)
        w.icon = w:CreateTexture(nil, "ARTWORK")
        w.icon:SetSize(18, 18)
        w.icon:SetPoint("LEFT", w, "RIGHT", 2, 0)
        w.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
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
        local function Step(d)
            if w.entry and w.entry.change and not w.entry.disabled then Safe(w.entry.change, d) end
            Render()
        end
        w.minus:SetScript("OnClick", function() Step(-1) end)
        w.plus:SetScript("OnClick", function() Step(1) end)
        w:EnableMouse(true)
        w:SetScript("OnEnter", ShowTip)
        w:SetScript("OnLeave", function() GameTooltip:Hide() end)
    elseif kind == "select" then
        -- a drop-down list: the box shows the choice, a click opens the list
        w = ArtButton(parent, 220, 24)
        w.fs = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        w.fs:SetPoint("LEFT", 10, 0)
        w.fs:SetPoint("RIGHT", -26, 0)
        w.fs:SetJustifyH("LEFT")
        w.arrow = w:CreateTexture(nil, "OVERLAY")
        w.arrow:SetSize(16, 16)
        w.arrow:SetPoint("RIGHT", -6, 0)
        w.arrow:SetTexture(UBG.MEDIA .. "ChevronDown")
        w:SetScript("OnClick", function(self)
            if self.entry and self.entry.disabled then return end
            ToggleSelectList(self)
        end)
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
    if not GroupOf(currentGroup) then SelectGroup(nil) end
    HideSelectList()
    UpdateCards()
    UpdateTabs()
    local c = win.child
    c:SetWidth(math.max(100, win.scroll:GetWidth()))
    for kind, list in pairs(pools) do
        for _, w in ipairs(list) do w:Hide() end
        used[kind] = 0
    end

    local g = GroupOf(currentGroup)
    -- a class module for another class: only a note in the middle
    if win.note then
        if g.unavailable then
            local L = UBG.L
            local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[g.token] or g.token
            local only = L["S_ONLY_FOR_" .. g.token] or string.format(L.S_ONLY_FOR, name)
            -- and where to get the module for that class
            win.note:SetText(only .. "\n\n|cffffb347" .. string.format(L.S_GET_MODULE, name, g.title or "") .. "|r")
            win.note:Show()
        else
            win.note:Hide()
        end
    end
    if g.unavailable then c:SetHeight(10) return end
    local def
    for _, p in ipairs(g.pages) do if p.key == current then def = p end end
    def = def or g.pages[1]
    if not def then c:SetHeight(10) return end
    current = def.key

    local y = -8
    local top = y
    local rowX, rowKind -- radios (or inline checks) of one group stand side by side

    for _, e in ipairs(Safe(def.build) or {}) do
        local x = 6
        local inRow = e.kind == "radio" or e.inline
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
            if e.color then t:SetTextColor(e.color[1], e.color[2], e.color[3])
            elseif e.warning then t:SetTextColor(1, 0.5, 0) else t:SetTextColor(0.6, 0.6, 0.6) end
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
            if e.icon then
                w.icon:ClearAllPoints()
                w.icon:SetPoint("LEFT", w, "RIGHT", gap, 0)
                w.icon:SetTexture(e.icon)
                w.icon:Show()
                w.label:SetPoint("LEFT", w.icon, "RIGHT", 4, 0)
            else
                w.icon:Hide()
                w.label:SetPoint("LEFT", w, "RIGHT", gap, 0)
            end
            if inRow then
                -- the options of one group stand side by side and wrap when narrow
                local width = math.ceil(w.label:GetStringWidth()) + 44 + (e.icon and 22 or 0) + (e.kind == "check" and TOGGLE_GAP - 2 or 0)
                if rowX and rowX + width > c:GetWidth() - 24 then rowX = nil; y = y - 26 end
                if not rowX then rowX = x; rowKind = e.kind end
                w:SetPoint("TOPLEFT", c, "TOPLEFT", rowX, y)
                rowX = rowX + width
            else
                w:SetPoint("TOPLEFT", c, "TOPLEFT", x, y)
                y = y - 26
            end
            w:SetChecked(e.checked and true or false)
            w:SetAlpha(e.disabled and 0.45 or 1) -- greyed out when it doesn't apply
            -- Clickable over the whole option: the button plus its text (and a
            -- little around it), not just the small button.
            local reach = gap + math.ceil(w.label:GetStringWidth()) + (e.icon and 22 or 0) + 4
            w:SetHitRectInsets(-3, -reach, -5, -5)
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
        elseif e.kind == "select" then
            local w = Acquire("select", c)
            w.entry = e
            w:ClearAllPoints()
            w:SetPoint("TOPLEFT", c, "TOPLEFT", x + 2, y)
            local shown = e.placeholder or ""
            for _, opt in ipairs(e.options or {}) do if opt.value == e.value then shown = opt.text end end
            w.fs:SetText(shown)
            if e.value then w.fs:SetTextColor(1, 1, 1) else w.fs:SetTextColor(0.6, 0.6, 0.6) end
            w:SetAlpha(e.disabled and 0.45 or 1)
            w:Show()
            y = y - 32
        elseif e.kind == "button" then
            local w = Acquire("button", c)
            w.entry = e
            w:ClearAllPoints()
            w:SetText(e.text or "")
            w:SetWidth(math.max(140, math.ceil(w:GetFontString():GetStringWidth()) + 30))
            w:SetPoint("TOPLEFT", c, "TOPLEFT", x + 2, y)
            w:SetAlpha(e.disabled and 0.45 or 1) -- greyed out when it can't be used yet
            w:Show()
            y = y - 30
        end
    end
    if rowX then y = y - 26 end
    c:SetHeight(-y + 10)
end

---------------------------------------------------------------------------
-- Look: dark stone with bronze frames, gold for what is selected
---------------------------------------------------------------------------

local BRONZE = { 0.36, 0.40, 0.47 } -- steel (rings, borders)
local GOLD = { 0.95, 0.66, 0.23 }   -- amber (what is selected)
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
-- Wide enough for the longest card name on one line ("Ultimate Battlegrounds").
local SIDE_W = 230   -- width of the card column (measured when the window is built)
local CARD_TEXT_LEFT, CARD_TEXT_RIGHT = 69, 10   -- space around a card name inside the card
local CARD_H = 62
local TAB_H = 26

local function RGB(hex)
    hex = hex or "ffffff"
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- Window artwork (Media\Frame, Panel, Popup, Card, Bar ...).
-- Frame, Panel and Popup are 32x32 in nine parts: the corners (12 px of the
-- picture, shown 1:1) keep their shape, the edges and the middle stretch.
local SRC_CORNER = 12 / 32

Slice9 = function(f, file, corner, src)
    local c = src or SRC_CORNER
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
Slice3 = function(f, file, srcCap, cap)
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

-- A button in the window's look: Media\Button in three parts (the ends keep
-- their shape), Media\ButtonDown while pressed, brighter under the mouse.
ArtButton = function(parent, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b.art = Slice3(b, UBG.MEDIA .. "Button", 16 / 256, math.floor(16 * height / 32 + 0.5))
    b:SetNormalFontObject("GameFontNormal")
    b:SetHighlightFontObject("GameFontHighlight")
    b:SetDisabledFontObject("GameFontDisable")
    local function Look(down, hover)
        local file = UBG.MEDIA .. (down and "ButtonDown" or (hover and "ButtonHover" or "Button"))
        for _, part in ipairs(b.art) do
            part:SetTexture(file)
        end
    end
    b:HookScript("OnEnter", function(self) Look(false, true) end)
    b:HookScript("OnLeave", function(self) Look(false, false) end)
    b:HookScript("OnMouseDown", function(self) Look(true, false) end)
    b:HookScript("OnMouseUp", function(self) Look(false, self:IsMouseOver()) end)
    return b
end

-- The small - and + buttons: a square plate (Media\Step, StepDown) with the
-- symbol drawn on it (Media\StepMinus, StepPlus), so it is always centred.
StepButton = function(parent, glyph, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or 18, size or 18)
    b.plate = b:CreateTexture(nil, "BACKGROUND")
    b.plate:SetAllPoints()
    b.plate:SetTexture(UBG.MEDIA .. "Step")
    b.glyph = b:CreateTexture(nil, "ARTWORK")
    b.glyph:SetAllPoints()
    b.glyph:SetTexture(UBG.MEDIA .. glyph)
    local function Look(down, hover)
        b.plate:SetTexture(UBG.MEDIA .. (down and "StepDown" or "Step"))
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
    f.art = Slice9(f, UBG.MEDIA .. file, corner)
    return f
end

-- A bar (title, footer) or a card: fixed height.
local BAR_CAP = 12 / 512     -- Bar.tga 512x32, ends 12 px
local CARD_CAP = 16 / 256    -- Card.tga 256x64, ends 16 px
local function ArtBar(parent, kind, file, height, srcCap, texH, texW)
    local f = CreateFrame(kind or "Frame", nil, parent)
    f:SetHeight(height)
    f.art = Slice3(f, UBG.MEDIA .. file, srcCap, math.floor(srcCap * (texW or 512) * height / texH + 0.5))
    return f
end

local function Round(owner, tex)
    if not owner.CreateMaskTexture then return end
    local mask = owner:CreateMaskTexture()
    mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(tex)
    tex:AddMaskTexture(mask)
end

-- A round picture in a ring (like a character portrait).
local function Portrait(parent, size, ring)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(size, size)
    p.ring = p:CreateTexture(nil, "ARTWORK", nil, 1)
    p.ring:SetAllPoints()
    p.ring:SetColorTexture(ring[1], ring[2], ring[3], 1)
    Round(p, p.ring)
    p.back = p:CreateTexture(nil, "ARTWORK", nil, 2)
    p.back:SetPoint("CENTER")
    p.back:SetSize(size - 4, size - 4)
    p.back:SetColorTexture(0.02, 0.02, 0.02, 1)
    Round(p, p.back)
    p.icon = p:CreateTexture(nil, "ARTWORK", nil, 3)
    p.icon:SetPoint("CENTER")
    p.icon:SetSize(size - 6, size - 6)
    Round(p, p.icon)
    return p
end

local function SetPortrait(p, g)
    p.icon:SetTexture(g.icon)
    if g.coords then
        p.icon:SetTexCoord(g.coords[1], g.coords[2], g.coords[3], g.coords[4])
    else
        p.icon:SetTexCoord(0, 1, 0, 1)
    end
end

---------------------------------------------------------------------------
-- Cards (left) and tabs (right)
---------------------------------------------------------------------------

local cards, tabs = {}, {}

local function OpenTab(key)
    current = key
    win.scroll:SetVerticalScroll(0)
    Render()
end

-- One card per group: portrait, name in its colour, version, and the
-- features it has (its tab names).
local function CreateCard(g, index)
    local card = ArtBar(win.cardColumn, "Button", "Card", CARD_H, CARD_CAP, 64, 256)
    card.key = g.key
    card:SetPoint("TOPLEFT", win.cardColumn, "TOPLEFT", 8, -8 - (index - 1) * (CARD_H + 6))
    card:SetPoint("TOPRIGHT", win.cardColumn, "TOPRIGHT", -8, -8 - (index - 1) * (CARD_H + 6))

    card.portrait = Portrait(card, 44, BRONZE)
    card.portrait:SetPoint("LEFT", 7, 0)
    SetPortrait(card.portrait, g)

    -- name on one line, version below it
    card.name = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    local nameY = g.noSub and 0 or 8 -- in the middle when nothing goes below it
    card.name:SetPoint("LEFT", card.portrait, "RIGHT", 10, nameY)
    card.name:SetPoint("RIGHT", card, "RIGHT", -CARD_TEXT_RIGHT, nameY)
    card.name:SetJustifyH("LEFT")
    card.name:SetWordWrap(false)
    card.name:SetText(g.title)
    card.name:SetTextColor(RGB(g.color))

    card.version = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    card.version:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -4)
    local v = g.version or ""
    if g.noSub then
        card.version:Hide()
    elseif g.subtitle then
        card.version:SetText(g.subtitle)
    else
        card.version:SetText(v:find("beta") and ("v" .. v:gsub("%-beta", "") .. "  |cffff8000Beta|r") or ("v" .. v))
    end

    card:SetScript("OnClick", function()
        SelectGroup(g.key)
        win.scroll:SetVerticalScroll(0)
        Render()
    end)
    card:SetScript("OnEnter", function(self) self.hover = true; UpdateCards() end)
    card:SetScript("OnLeave", function(self) self.hover = false; UpdateCards() end)
    cards[#cards + 1] = card
end

UpdateCards = function()
    for _, card in ipairs(cards) do
        local sel = card.key == currentGroup
        local file = UBG.MEDIA .. (sel and "CardSelected" or (card.hover and "CardHover" or "Card"))
        for _, part in ipairs(card.art) do
            part:SetTexture(file)
        end
        card.portrait.ring:SetColorTexture(sel and GOLD[1] or BRONZE[1], sel and GOLD[2] or BRONZE[2],
                                           sel and GOLD[3] or BRONZE[3], 1)
    end
end

-- A tab: the tab plate (Media\Tab, Media\TabSelected) in three parts -
-- the two ends keep their shape, only the middle stretches with the name.
local TAB_CAP = 13 -- width of an end at TAB_H (16 of 256 px at 32 px high)

local function TabColors(t, selected, hover)
    local file = UBG.MEDIA .. (selected and "TabSelected" or (hover and "TabHover" or "Tab"))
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

-- The tabs of the selected card, side by side; a new row when they don't fit.
UpdateTabs = function()
    local g = GroupOf(currentGroup)
    local count = g and #g.pages or 0
    for i = count + 1, #tabs do tabs[i]:Hide() end
    if not g then return end
    local barW = math.max(100, win.tabBar:GetWidth())
    local x, row = 0, 0
    for i, p in ipairs(g.pages) do
        local t = AcquireTab(i)
        t.key = p.key
        t.fs:SetText(p.title)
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
    win.content:SetPoint("TOPLEFT", win.tabBar, "TOPLEFT", 0, count > 0 and (-(row + 1) * (TAB_H + 4) - 4) or 0)
    win.content:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 40)
end

-- Called by the core when something changes outside the window
-- (lock / unlock from the minimap button, /uc toggle, ...).
function UBG:RefreshSettings()
    if Render then Render() end
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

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
        b.tex:SetTexture(UBG.MEDIA .. file)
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
    track.art = Slice3V(track, UBG.MEDIA .. "ScrollTrack", 24 / 512, 10)

    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(SB_W)
    thumb.art = Slice3V(thumb, UBG.MEDIA .. "ScrollThumb", 16 / 128, 7)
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

local function Create()
    BuildPages()
    win = ArtFrame(UIParent, "Frame", 12)
    _G.UltimateBattlegroundsSettings = win
    win:SetSize(900, 600)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")
    -- Comes to the front (with everything inside it) when opened or clicked,
    -- so other addons' windows in the same layer cannot cut through it.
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
    -- Made in combat: no keys until combat ends (the game doesn't let us pass
    -- keys on in combat, and the window must never swallow them).
    win:EnableKeyboard(not InCombatLockdown())
    if not InCombatLockdown() then win:SetPropagateKeyboardInput(true) end
    win:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
            -- Right after, give keys back to the game.
            C_Timer.After(0, function()
                if not InCombatLockdown() then self:SetPropagateKeyboardInput(true) end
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
    title:SetText("Ultimate BGs")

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
    logo.tex:SetTexture(UBG.LOGO) -- the "UB" emblem

    -- left: the cards. As narrow as the longest possible name allows.
    do
        local probe = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        local widest = 0
        local function measure(t)
            probe:SetText(t)
            widest = math.max(widest, probe:GetStringWidth() or 0)
        end
        for _, g in ipairs(groups) do measure(g.title or "") end
        probe:Hide()
        -- column padding 2 x 8, portrait and gaps, a little reserve
        SIDE_W = math.ceil(widest) + 16 + CARD_TEXT_LEFT + CARD_TEXT_RIGHT + 6
    end
    local column = ArtFrame(win, "Panel", 12)
    column:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -56)
    column:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 12, 40)
    column:SetWidth(SIDE_W)
    win.cardColumn = column
    for i, g in ipairs(groups) do CreateCard(g, i) end

    -- right: tabs and the settings of the selected tab
    local tabBar = CreateFrame("Frame", nil, win)
    tabBar:SetPoint("TOPLEFT", column, "TOPRIGHT", 10, 0)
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
    local note = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    note:SetPoint("LEFT", content, "LEFT", 30, 0)
    note:SetPoint("RIGHT", content, "RIGHT", -30, 0)
    note:SetJustifyH("CENTER")
    note:SetTextColor(0.75, 0.75, 0.75)
    note:Hide()
    win.note = note

    -- footer: author on the left, Ultimate Combat's version on the right
    local footL = ArtBar(win, "Frame", "Bar", 26, BAR_CAP, 32, 512)
    footL:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 12, 9)
    footL:SetWidth(SIDE_W)
    local author = footL:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    author:SetPoint("CENTER", 0, 0)
    author:SetText(string.format(UBG.L.S_CREATED_BY, "Neill83"))
    local footR = ArtBar(win, "Frame", "Bar", 26, BAR_CAP, 32, 512)
    footR:SetPoint("BOTTOMLEFT", footL, "BOTTOMRIGHT", 10, 0)
    footR:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 9)
    local versions = footR:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    versions:SetPoint("CENTER", 0, 0)
    versions:SetText("Ultimate BGs v" .. UBG.version)

    -- Resizable, size remembered (grab handle bottom right)
    local minW, minH = SIDE_W + 520, 460
    local maxW, maxH = UIParent:GetWidth(), UIParent:GetHeight()
    win:SetResizable(true)
    if win.SetResizeBounds then
        win:SetResizeBounds(minW, minH, maxW, maxH)
    elseif win.SetMinResize then
        win:SetMinResize(minW, minH)
        if win.SetMaxResize then win:SetMaxResize(maxW, maxH) end
    end
    local saved = UBG.db.settingsWinSize
    if saved and saved[1] and saved[2] then
        win:SetSize(math.max(minW, math.min(maxW, saved[1])), math.max(minH, math.min(maxH, saved[2])))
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
        local left, top = win:GetLeft(), win:GetTop()
        if not (left and top) then return end
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        local cx, cy = Cursor()
        self.start = { cx = cx, cy = cy, w = win:GetWidth(), h = win:GetHeight() }
        self:SetScript("OnUpdate", function()
            local st = self.start
            if not st then return end
            local x, y = Cursor()
            local maxW = math.max(minW, UIParent:GetWidth())
            local maxH = math.max(minH, UIParent:GetHeight())
            win:SetSize(Clamp(st.w + (x - st.cx), minW, maxW), Clamp(st.h - (y - st.cy), minH, maxH))
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        self.start = nil
        UBG.db.settingsWinSize = { math.floor(win:GetWidth() + 0.5), math.floor(win:GetHeight() + 0.5) }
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
        if not InCombatLockdown() then self:SetPropagateKeyboardInput(true) end
        Render()
        -- Right after login the game can measure text as 0 wide for one
        -- frame: lay tabs and headings out again once it really knows.
        C_Timer.After(0, function() if win:IsShown() then Render() end end)
    end)
    -- The settings stay open in combat. After combat, Escape works again.
    win:RegisterEvent("PLAYER_REGEN_ENABLED")
    win:SetScript("OnEvent", function(self)
        self:EnableKeyboard(true)
        self:SetPropagateKeyboardInput(true)
    end)
    -- Closing the window ends move mode and any running test.
    win:SetScript("OnHide", function()
        -- remember where it was closed
        UBG.db.settingsGroup, UBG.db.settingsPage = currentGroup, current
        UBG.db.settingsScroll = win.scroll and win.scroll:GetVerticalScroll() or 0
        if not UBG.db.locked then UBG:SetLocked(true, true) end
        if IsTesting() then EndTests() end
        HideSelectList()
        -- Also end the "Move" setting of single modules, and any test that
        -- stays on screen while the settings are open.
        for _, name in ipairs(UBG.moduleOrder) do
            local m = UBG.modules[name]
            if m.moving and m.SetMoving then m:SetMoving(false) end
            if m.EndTest then m:EndTest() end
        end
    end)
end

function UBG:ToggleSettings()
    if not win then Create() end
    if win:IsShown() then
        win:Hide()
    else
        -- Opens where it was closed: the same card, tab and scroll position
        -- (General of the first card when there is nothing saved yet).
        local g = GroupOf(UBG.db.settingsGroup)
        SelectGroup(g and g.key or nil)
        if g and UBG.db.settingsPage then
            for _, p in ipairs(g.pages) do
                if p.key == UBG.db.settingsPage then current = p.key end
            end
        end
        win.scroll:SetVerticalScroll(0)
        win:Show()
        local scroll = tonumber(UBG.db.settingsScroll) or 0
        if scroll > 0 then
            -- the page has to be laid out first, then its length is known
            C_Timer.After(0.05, function()
                if win:IsShown() then
                    win.scroll:SetVerticalScroll(math.min(scroll, math.max(0, win.scroll:GetVerticalScrollRange() or 0)))
                end
            end)
        end
    end
end

-- The window artwork, for the other frames in the same style (the Leave button).
UBG.Art = {
    Slice9 = Slice9, Slice3 = Slice3, ArtButton = ArtButton, StepButton = StepButton,
    ArtBar = ArtBar, ArtFrame = ArtFrame, CreateScrollBar = CreateScrollBar,
    TITLE_CAP = TITLE_CAP, BAR_CAP = BAR_CAP, TOGGLE_W = TOGGLE_W, TOGGLE_H = TOGGLE_H,
    TOGGLE_V0 = TOGGLE_V0, TOGGLE_V1 = TOGGLE_V1,
}
