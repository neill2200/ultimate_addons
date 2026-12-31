-- Ultimate Combat - Settings window (shared by all class modules)
-- Laid out like a character browser: on the left a column of cards - first
-- "Ultimate Combat" (the shared features), then the class module of your
-- character (e.g. "Ultimate Warrior" with the class icon). On the right a
-- row of tabs, one per feature of the selected card, and below them the
-- settings of the selected tab (scrolls when long). Resizable; the size is
-- remembered, and it always opens on Ultimate Combat, General.
-- Opened by left-clicking the minimap button, or with /uc config.
--
-- Pages come from UC:RegisterSettingsPage(). Ultimate Combat adds General,
-- Combat text, Announcer, Weapon skill, Spell Alerts, Level up and Languages; class
-- modules add their own pages (class = "WARRIOR" etc.), which become the
-- tabs of their card. Helpers for building pages are in UC.SettingsUI.

local _, UC = ...

local win, pages, current = nil, {}, nil
local registered = {} -- every page from UC:RegisterSettingsPage()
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

-- Sets a text's font object and really puts its font back: a text that got
-- its own font with SetFont (the combat text font preview) keeps that font
-- when it is given the same font object again, and the pooled texts are
-- reused on every page.
local function ResetFont(fs, fontObject, file, size, flags)
    fs:SetFontObject(fontObject)
    local ok, path, osize, oflags = pcall(fontObject.GetFont, fontObject)
    if ok and path then pcall(fs.SetFont, fs, path, osize, oflags or "") end
    if file then pcall(fs.SetFont, fs, file, size or 14, flags or "") end
end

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
    if on then UC:EnableModule(name) else UC:DisableModule(name) end
end

local function Percent(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end

local function StepScale(v, d)
    return math.max(0.5, math.min(2, math.floor((v + d * 0.1) * 10 + 0.5) / 10))
end

---------------------------------------------------------------------------
-- Test mode
-- A Test button shows the module's frames with example values for a few
-- seconds. Clicking it again, closing the window or entering combat ends it.
---------------------------------------------------------------------------

local TEST_SECONDS = 10
local testing = {}     -- module name -> true while its test runs
local testToken = 0

local function IsTesting(name)
    if name then return testing[name] or false end
    return next(testing) ~= nil
end

local function EndTests()
    testToken = testToken + 1
    for name in pairs(testing) do
        local m = UC.modules[name]
        if m and m.SetTest then Safe(m.SetTest, m, false) end
    end
    wipe(testing)
    UC.testMode = false
    if Render then Render() end
end

-- names: list of module names (nil = every module that has a test).
local function StartTest(names)
    EndTests()
    names = names or UC.moduleOrder
    for _, name in ipairs(names) do
        local m = UC.modules[name]
        if m and m.enabled and m.SetTest then
            Safe(m.SetTest, m, true)
            testing[name] = true
        end
    end
    UC.testMode = next(testing) ~= nil
    local token = testToken
    C_Timer.After(TEST_SECONDS, function()
        if token == testToken then EndTests() end
    end)
end

-- Entry for a Test button: "Test" while idle, "Stop test" while running.
local function TestButton(names, label)
    local L = UC.L
    local key = names and names[1]
    local running = key and IsTesting(key) or (not key and IsTesting())
    return { kind = "button",
             text = running and L.S_TEST_STOP or string.format(label or L.S_TEST, TEST_SECONDS),
             func = function()
                 if running then EndTests() else StartTest(names) end
             end }
end

-- "Move it" button of a module: shows only its frames so they can be dragged.
local function MoveButton(m)
    local L = UC.L
    return { kind = "button", text = m.moving and L.S_MOVE_STOP or L.S_MOVE_THIS, tip = L.S_MOVE_THIS_TIP,
             func = function() m:SetMoving(not m.moving) end }
end

-- For the class modules' pages.
UC.SettingsUI = {
    ToggleModule = ToggleModule,
    Percent = Percent,
    StepScale = StepScale,
    TestButton = function(...) return TestButton(...) end,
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
        confirm = CreateFrame("Frame", "UltimateCombatConfirm", UIParent)
        confirm:SetSize(400, 170)
        confirm:SetPoint("CENTER", 0, 120)
        confirm:SetFrameStrata("DIALOG")
        confirm:EnableMouse(true)
        confirm:SetClampedToScreen(true)
        confirm.art = Slice9(confirm, UC.MEDIA .. "Popup", 12)
        confirm.title = confirm:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        confirm.title:SetPoint("TOP", 0, -14)
        confirm.title:SetText("Ultimate Combat")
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
        confirm.input:SetMaxBytes((UC.PROFILE_NAME_MAX or 48) + 1) -- (+1: the game counts the end marker)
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

-- "Profiles": the selected profile (every change is saved into it), and
-- buttons to make a new one, rename it or delete it. Switching applies the
-- settings at once, without a reload.
local function ProfileEntries(e)
    local L = UC.L
    local names = UC.ProfileNames and UC.ProfileNames() or {}
    local active = UC.ActiveProfile and UC.ActiveProfile()
    e[#e + 1] = { kind = "section", text = L.S_PROFILES }
    e[#e + 1] = { kind = "label", text = L.S_PROFILES_INFO }
    local options = {}
    for _, n in ipairs(names) do options[#options + 1] = { value = n, text = n } end
    e[#e + 1] = { kind = "select", value = active, tip = L.S_PROFILE_TIP, options = options,
                  func = function(name)
                      if name == active then return end
                      if IsTesting() then EndTests() end
                      UC:SwitchProfile(name)
                  end }
    local function Problem(why)
        return false, why == "EXISTS" and L.S_PROFILE_EXISTS or L.S_PROFILE_EMPTY
    end
    e[#e + 1] = { kind = "button", text = L.S_PROFILE_NEW, tip = L.S_PROFILE_NEW_TIP,
                  func = function()
                      ShowConfirm(L.S_PROFILE_NEW_PROMPT, L.S_PROFILE_NEW_WARNING, function(name)
                          if IsTesting() then EndTests() end
                          local ok, why = UC:CreateProfile(name)
                          if not ok then return Problem(why) end
                          if Render then Render() end
                      end, { button = L.S_PROFILE_NEW_BTN, input = "" })
                  end }
    e[#e + 1] = { kind = "button", text = L.S_PROFILE_RENAME, disabled = not active,
                  func = function()
                      ShowConfirm(string.format(L.S_PROFILE_RENAME_PROMPT, active), nil, function(name)
                          local ok, why = UC:RenameProfile(active, name)
                          if not ok then return Problem(why) end
                          if Render then Render() end
                      end, { button = L.S_PROFILE_RENAME_BTN, input = active })
                  end }
    local nextName
    for _, n in ipairs(names) do if n ~= active then nextName = n; break end end
    e[#e + 1] = { kind = "button", text = L.S_PROFILE_DELETE,
                  tip = nextName and L.S_PROFILE_DELETE_TIP or L.S_PROFILE_DELETE_LAST,
                  disabled = not (active and nextName),
                  func = function()
                      ShowConfirm(string.format(L.S_PROFILE_DELETE_CONFIRM, active),
                          string.format(L.S_PROFILE_DELETE_WARNING, nextName),
                          function()
                              if IsTesting() then EndTests() end
                              UC:DeleteActiveProfile()
                              if Render then Render() end
                          end, { button = L.S_PROFILE_DELETE_BTN })
                  end }
end

local function GeneralEntries()
    local L = UC.L
    local e = {
        { kind = "check", text = L.S_MINIMAP, tip = L.S_MINIMAP_TIP,
          checked = UC.modules.Minimap.enabled,
          func = function() ToggleModule("Minimap", not UC.modules.Minimap.enabled) end },
        { kind = "button", text = UC.db.locked and L.S_MOVE_THIS or L.S_MOVE_STOP, tip = L.S_MOVE_MODE_TIP,
          func = function() UC:SetLocked(not UC.db.locked, true) end },
        (function() local b = TestButton(nil, L.S_TEST_ALL); b.tip = L.S_TEST_ALL_TIP; return b end)(),
        { kind = "button", text = L.S_CHANGELOG, tip = L.S_CHANGELOG_TIP,
          func = function() if UC.ShowChangelog then UC.ShowChangelog() end end },
    }
    ProfileEntries(e)
    e[#e + 1] = { kind = "section", text = L.S_ABOUT }
    e[#e + 1] = { kind = "label", warning = true, text = L.S_ALPHA_NOTE }
    return e
end

local function CombatTextEntries()
    local L, ct = UC.L, UC.modules.CombatText
    local function SetDir(dir)
        ct.db.scrollDir = dir
        if ct.UpdateArrows then ct:UpdateArrows() end
    end
    local e = {
        { kind = "check", text = L.S_CT_ENABLED, tip = L.S_CT_ENABLED_TIP, checked = ct.enabled,
          func = function() ToggleModule("CombatText", not ct.enabled) end },
        { kind = "button", text = ct.moving and L.S_MOVE_STOP or L.S_MOVE_THIS, tip = L.S_MOVE_THIS_TIP,
          func = function() ct:SetMoving(not ct.moving) end },
        { kind = "button", text = L.S_CT_TEST, func = function() ct:ShowTestNumbers() end },
        { kind = "check", text = L.S_CT_GAME_HEAL, tip = L.S_CT_GAME_HEAL_TIP, checked = ct.db.gameHealing,
          func = function() ct.db.gameHealing = not ct.db.gameHealing; ct:SyncGroupMode() end },
        { kind = "stepper", text = L.S_TEXT_SIZE, display = tostring(ct.db.fontSize),
          change = function(d) ct.db.fontSize = math.max(12, math.min(40, ct.db.fontSize + d * 2)) end },

        { kind = "section", text = L.S_DIRECTION },
        { kind = "radio", text = L.S_UP, checked = ct.db.scrollDir ~= "down", func = function() SetDir("up") end },
        { kind = "radio", text = L.S_DOWN, checked = ct.db.scrollDir == "down", func = function() SetDir("down") end },
        { kind = "check", text = L.S_HALF_CIRCLE, tip = L.S_HALF_CIRCLE_TIP, checked = ct.db.scrollArc,
          func = function() ct.db.scrollArc = not ct.db.scrollArc end },
        -- Your crits: bounce + gold flash, and an optional tag above them.
        { kind = "section", text = L.S_CRITS },
        { kind = "check", text = L.S_CRIT_POP, tip = L.S_CRIT_POP_TIP, checked = ct.db.critPop,
          func = function() ct.db.critPop = not ct.db.critPop end },
        { kind = "radio", text = L.S_TAG_OFF, checked = ct.db.critTag == "off",
          func = function() ct.db.critTag = "off" end },
        { kind = "radio", text = L.S_TAG_ALL, checked = ct.db.critTag == "all",
          func = function() ct.db.critTag = "all" end },
        { kind = "label", text = L.S_TAG_TIP },
        -- What to show after the numbers of your abilities.
        { kind = "section", text = L.S_SPELL_INFO },
        { kind = "radio", text = L.S_INFO_NONE, checked = ct.db.spellInfo ~= "names" and ct.db.spellInfo ~= "icons",
          func = function() ct.db.spellInfo = "none" end },
        { kind = "radio", text = L.S_INFO_NAMES, checked = ct.db.spellInfo == "names",
          func = function() ct.db.spellInfo = "names" end },
        { kind = "radio", text = L.S_INFO_ICONS, checked = ct.db.spellInfo == "icons",
          func = function() ct.db.spellInfo = "icons" end },
        { kind = "label", text = L.S_SPELL_INFO_TIP },
    }
    -- Font: Ultimate Combat's combat text and the game's own (Features\CombatFont.lua).
    local cf = UC.CombatFont
    local options = { { value = "default", text = L.S_CF_DEFAULT } }
    for _, f in ipairs(cf.FONTS) do
        if cf.Usable(f) then options[#options + 1] = { value = f.key, text = cf.FontName(f), font = f.file } end
    end
    e[#e + 1] = { kind = "section", text = L.S_CF_FONT }
    e[#e + 1] = { kind = "select", value = cf.GetFontKey(), options = options, tip = L.S_CF_FONT_TIP,
                  func = function(v) cf.SetFont(v) end }
    e[#e + 1] = { kind = "label", text = L.S_CF_PREVIEW, font = cf.PreviewFont(), fontSize = 20, color = { 1, 0.82, 0 } }
    e[#e + 1] = { kind = "label", text = L.S_CF_RELOG }
    if not cf.AllUsable() then e[#e + 1] = { kind = "label", warning = true, text = L.S_CF_LETTERS } end
    -- the size of the game's own numbers (Ultimate Combat's text has its own size above)
    if not ct.enabled then
        e[#e + 1] = { kind = "stepper", text = L.S_CF_GAME_SIZE, tip = L.S_CF_SIZE_TIP,
                      disabled = not cf.SizeSupported(),
                      display = string.format("%d%%", math.floor(cf.GetSize() * 100 + 0.5)),
                      change = function(d) cf.SetSize(cf.GetSize() + d * cf.SIZE_STEP) end }
    end
    return e
end

-- The race name in the language of the game (English if the game can't tell).
local function RaceName(id, fallback)
    local ok, info = pcall(function() return C_CreatureInfo.GetRaceInfo(id) end)
    if ok and type(info) == "table" and type(info.raceName) == "string" and info.raceName ~= "" then
        return info.raceName
    end
    return fallback
end

local function AnnouncerEntries()
    local L, an = UC.L, UC.modules.Announcer
    local function Apply() if an.ApplySettings then an:ApplySettings() end end
    local e = {
        { kind = "check", text = L.S_ENABLED, checked = an.enabled,
          func = function() ToggleModule("Announcer", not an.enabled) end },
        MoveButton(an),
        { kind = "button", text = L.S_TEST, func = function() an:Test() end },
        { kind = "check", text = L.S_ANN_SOUNDS, checked = an.db.sounds,
          func = function() an.db.sounds = not an.db.sounds end },
        { kind = "check", text = L.S_ANN_SPLASH, checked = an.db.splash,
          func = function() an.db.splash = not an.db.splash end },
        { kind = "stepper", text = L.S_TEXT_SIZE, display = tostring(an.db.textSize),
          change = function(d) an.db.textSize = math.max(24, math.min(80, an.db.textSize + d * 4)); Apply() end },
        { kind = "section", text = L.S_ANN_VOICE_RACE },
        { kind = "radio", text = L.S_VOICE_AUTO, checked = (an.db.voiceRace or "auto") == "auto",
          func = function() an.db.voiceRace = "auto" end },
        { kind = "radio", text = RaceName(1, "Human"), checked = an.db.voiceRace == "human",
          func = function() an.db.voiceRace = "human" end },
        { kind = "radio", text = RaceName(3, "Dwarf"), checked = an.db.voiceRace == "dwarf",
          func = function() an.db.voiceRace = "dwarf" end },
        { kind = "radio", text = RaceName(2, "Orc"), checked = an.db.voiceRace == "orc",
          func = function() an.db.voiceRace = "orc" end },
        { kind = "radio", text = RaceName(8, "Troll"), checked = an.db.voiceRace == "troll",
          func = function() an.db.voiceRace = "troll" end },
        { kind = "label", color = { 1, 0.15, 0.15 }, text = L.S_VOICE_MORE },
        { kind = "section", text = L.S_ANN_VOICE_GENDER },
        { kind = "radio", text = L.S_VOICE_AUTO, checked = (an.db.voice or "auto") == "auto",
          func = function() an.db.voice = "auto" end },
        { kind = "radio", text = L.S_VOICE_MALE, checked = an.db.voice == "male",
          func = function() an.db.voice = "male" end },
        { kind = "radio", text = L.S_VOICE_FEMALE, checked = an.db.voice == "female",
          func = function() an.db.voice = "female" end },
        { kind = "section", text = L.S_ANN_FONT },
        { kind = "radio", text = L.S_FONT_COMBAT, checked = an.db.font == "combat",
          func = function() an.db.font = "combat"; Apply() end },
        { kind = "radio", text = L.S_FONT_WARCRAFT, checked = an.db.font == "warcraft",
          func = function() an.db.font = "warcraft"; Apply() end },
        { kind = "radio", text = L.S_FONT_STANDARD, checked = an.db.font == "standard",
          func = function() an.db.font = "standard"; Apply() end },
        { kind = "section", text = L.S_ANN_CHANNEL },
    }
    for _, ch in ipairs({ { "Master", L.S_CH_MASTER }, { "SFX", L.S_CH_SFX }, { "Dialog", L.S_CH_DIALOG } }) do
        e[#e + 1] = { kind = "radio", text = ch[2], checked = an.db.channel == ch[1],
                      func = function() an.db.channel = ch[1] end }
    end
    e[#e + 1] = { kind = "label", text = L.S_ANN_CHANNEL_TIP }
    e[#e + 1] = { kind = "section", text = L.S_ANN_EVENTS }
    for _, ev in ipairs({ "fight", "streak", "multi", "execute", "victory", "defeat", "wipe" }) do
        local key = "EV_" .. ev:upper()
        e[#e + 1] = { kind = "check", text = L[key], tip = rawget(L, key .. "_TIP"), checked = an.db.events[ev],
                      func = function() an.db.events[ev] = not an.db.events[ev] end }
    end
    return e
end

local function WeaponSkillEntries()
    local L, ws = UC.L, UC.modules.WeaponSkill
    return {
        { kind = "check", text = L.S_ENABLED, checked = ws.enabled,
          func = function() ToggleModule("WeaponSkill", not ws.enabled) end },
        { kind = "button", text = ws.moving and L.S_MOVE_STOP or L.S_MOVE_THIS, tip = L.S_MOVE_THIS_TIP,
          func = function() ws:SetMoving(not ws.moving) end },
        { kind = "button", text = L.S_WS_TEST, func = function() ws:Test() end },
        { kind = "check", text = L.S_WS_OFFHAND, checked = ws.db.offhand,
          func = function() ws.db.offhand = not ws.db.offhand; ws:ApplySettings() end },
        { kind = "check", text = L.S_WS_RANGED, tip = L.S_WS_RANGED_TIP, checked = ws.db.ranged,
          func = function() ws.db.ranged = not ws.db.ranged; ws:ApplySettings() end },
        { kind = "check", text = L.S_WS_DEFENSE, checked = ws.db.defense,
          func = function() ws.db.defense = not ws.db.defense; ws:ApplySettings() end },
        { kind = "check", text = L.S_WS_HIDEMAX, tip = L.S_WS_HIDEMAX_TIP, checked = ws.db.hideMaxed,
          func = function() ws.db.hideMaxed = not ws.db.hideMaxed; ws:ApplySettings() end },
        { kind = "stepper", text = L.S_WS_SIZE_MAIN, display = string.format("%d%%", math.floor(ws.db.scale * 100 + 0.5)),
          change = function(d)
              ws.db.scale = math.max(0.5, math.min(1.5, math.floor((ws.db.scale + d * 0.1) * 10 + 0.5) / 10))
              ws:ApplySettings()
          end },
        { kind = "stepper", text = L.S_WS_SIZE_OFF, display = string.format("%d%%", math.floor((ws.db.offScale or 0.75) * 100 + 0.5)),
          disabled = not ws.db.offhand,
          change = function(d)
              ws.db.offScale = math.max(0.4, math.min(1.5, math.floor(((ws.db.offScale or 0.75) + d * 0.05) * 20 + 0.5) / 20))
              ws:ApplySettings()
          end },
        { kind = "stepper", text = L.S_WS_SIZE_DEF, display = string.format("%d%%", math.floor((ws.db.defScale or 0.75) * 100 + 0.5)),
          disabled = not ws.db.defense,
          change = function(d)
              ws.db.defScale = math.max(0.4, math.min(1.5, math.floor(((ws.db.defScale or 0.75) + d * 0.05) * 20 + 0.5) / 20))
              ws:ApplySettings()
          end },
        { kind = "check", text = L.S_WS_ALWAYS, tip = L.S_WS_ALWAYS_TIP, checked = ws.db.always,
          func = function() ws.db.always = not ws.db.always end },
        { kind = "stepper", text = L.S_WS_HIDEAFTER, tip = L.S_WS_HIDEAFTER_TIP,
          display = string.format(L.S_SECONDS, ws.db.hideAfter or 20),
          disabled = ws.db.always,
          change = function(d) ws.db.hideAfter = math.max(5, math.min(120, (ws.db.hideAfter or 20) + d * 5)) end },
    }
end

local function NameplateEntries()
    local L, np = UC.L, UC.modules.Nameplates
    local faction = np.db.faction
    if faction ~= "Horde" and faction ~= "Alliance" then
        faction = UnitFactionGroup("player") == "Alliance" and "Alliance" or "Horde"
    end
    local function Apply() np:ApplySettings() end
    -- "Very minimalistic": slim lines, fixed layout; every other setting is ignored while it is on
    local styleRadios = {} -- the style choices stay usable while "very minimalistic" is on
    local function StyleRadio(text, style, tip)
        local r = { kind = "radio", text = text, tip = tip,
                    checked = style == "mini" and np.db.mini or (not np.db.mini and np.db.style == style),
                    func = function()
                        if style == "mini" then np.db.mini = true else np.db.mini = false; np.db.style = style end
                        Apply()
                    end }
        styleRadios[r] = true
        return r
    end
    -- the class icon on/off stays usable while "very minimalistic" is on (it works in every style)
    local function ClassCheck()
        local c = { kind = "check", text = L.S_NP_CLASS, checked = np.db.classIcon ~= false,
                    func = function() np.db.classIcon = (np.db.classIcon == false); Apply() end }
        styleRadios[c] = true
        return c
    end
    -- so does the extra size of the target (there it doesn't need the highlight)
    local function TargetSize()
        local t = { kind = "stepper", beside = true, text = L.S_NP_TARGETSIZE, tip = L.S_NP_TARGETSIZE_TIP,
                    display = string.format("+%d%%", np.db.targetBigger or 25),
                    disabled = not (np.db.highlight or np.db.mini),
                    change = function(d)
                        np.db.targetBigger = math.max(0, math.min(100, (np.db.targetBigger or 25) + d * 5)); Apply()
                    end }
        styleRadios[t] = true
        return t
    end
    local e = {
        { kind = "check", text = L.S_ENABLED, checked = np.enabled,
          func = function() ToggleModule("Nameplates", not np.enabled) end },
        { kind = "label", text = L.S_NP_INFO },
        { kind = "label", text = L.S_NP_RELOAD },
        { kind = "button", text = L.LANG_RELOAD, func = function() ReloadUI() end },
        { kind = "section", text = L.S_NP_STYLE },
        StyleRadio("Berserk", "berserk"),
        StyleRadio(L.S_NP_PLATE, "plate"),
        StyleRadio(L.S_NP_MINIMAL, "minimal"),
        StyleRadio(L.S_NP_MINI, "mini", L.S_NP_MINI_TIP),
        { kind = "section", text = L.S_NP_COLOR },
        { kind = "radio", text = L.S_NP_HORDE, checked = faction == "Horde",
          func = function() np.db.faction = "Horde"; Apply() end },
        { kind = "radio", text = L.S_NP_ALLIANCE, checked = faction == "Alliance",
          func = function() np.db.faction = "Alliance"; Apply() end },
        { kind = "section", text = L.S_NAMEPLATES },
        { kind = "check", text = L.S_NP_LEVEL, checked = np.db.showLevel,
          func = function() np.db.showLevel = not np.db.showLevel; Apply() end },
        { kind = "check", text = L.S_NP_HEALTH, checked = np.db.showHealth,
          func = function() np.db.showHealth = not np.db.showHealth; Apply() end },
        { kind = "check", text = L.S_NP_PERCENT, checked = np.db.showPercent,
          func = function() np.db.showPercent = not np.db.showPercent; Apply() end },
        { kind = "check", text = L.S_NP_TARGET, tip = L.S_NP_TARGET_TIP, checked = np.db.highlight,
          func = function() np.db.highlight = not np.db.highlight; Apply() end },
        TargetSize(), -- (beside the highlight, which it belongs to)
        ClassCheck(),
        { kind = "stepper", text = L.S_NP_WIDTH, display = tostring(np.db.width),
          change = function(d) np.db.width = math.max(80, math.min(240, np.db.width + d * 10)); Apply() end },
    }
    -- Layout: where the extras sit around the bar.
    local function Positions(withDefault, withHidden, only)
        local list = {}
        if withDefault then list[#list + 1] = { value = "default", text = L.POS_DEFAULT } end
        for _, v in ipairs({ "above-left", "above-right", "below-left", "below-right", "left", "right" }) do
            if not only or only[v] then list[#list + 1] = { value = v, text = L["POS_" .. v:upper():gsub("-", "_")] } end
        end
        if withHidden then list[#list + 1] = { value = "hidden", text = L.POS_HIDDEN } end
        return list
    end
    if np.FixCentred then np.FixCentred(np.db) end
    local function Pick(key, label, options)
        e[#e + 1] = { kind = "section", text = label }
        e[#e + 1] = { kind = "select", options = options, value = np.db[key],
                      func = function(v) np.db[key] = v; Apply() end }
    end
    Pick("namePos", L.S_NP_NAMEPOS, {
        { value = "top", text = L.NP_SIDE_TOP }, { value = "bottom", text = L.NP_SIDE_BOTTOM } })
    Pick("levelPos", L.S_NP_LEVELPOS, {
        { value = "top", text = L.NP_SIDE_TOP }, { value = "bottom", text = L.NP_SIDE_BOTTOM },
        { value = "left", text = L.POS_LEFT }, { value = "right", text = L.POS_RIGHT } })
    Pick("debuffs", L.S_NP_DEBUFFS, Positions(false, false))
    Pick("cc", L.S_NP_CC, Positions(false, false))
    Pick("marker", L.S_NP_MARKER, Positions(false, false))
    Pick("elite", L.S_NP_ELITE, Positions(false, true, { ["above-left"] = true, ["above-right"] = true, left = true, right = true }))
    Pick("classPos", L.S_NP_CLASSPOS, Positions(false, false, { ["above-left"] = true, ["above-right"] = true, left = true, right = true })) -- (not below: the cast bar sits there)
    e[#e + 1] = { kind = "button", text = L.S_NP_PREVIEW, tip = L.S_NP_PREVIEW_TIP, func = function() np:Preview() end }
    -- Minimalist plate on: every other setting is ignored, so grey them out.
    if np.db.mini then
        for i = 2, #e do
            local x = e[i]
            if not styleRadios[x] and (x.kind == "radio" or x.kind == "check" or x.kind == "stepper" or x.kind == "select") then x.disabled = true end
        end
    end
    return e
end

local function LevelUpEntries()
    local L, lu = UC.L, UC.modules.LevelUp
    local e = {
        { kind = "check", text = L.S_ENABLED, checked = lu.enabled,
          func = function() ToggleModule("LevelUp", not lu.enabled) end },
        { kind = "button", text = lu.moving and L.S_MOVE_STOP or L.S_MOVE_THIS, tip = L.S_MOVE_THIS_TIP,
          func = function() lu:SetMoving(not lu.moving) end },
        { kind = "button", text = L.S_LVL_TEST, func = function() lu:Test() end },
        { kind = "check", text = L.S_LVL_HIDEGAME, tip = L.S_LVL_HIDEGAME_TIP, checked = lu.db.hideGame,
          func = function() lu.db.hideGame = not lu.db.hideGame; lu:ApplySettings() end },
        { kind = "stepper", text = L.S_LVL_SIZE, display = string.format("%d%%", math.floor(lu.db.scale * 100 + 0.5)),
          change = function(d)
              lu.db.scale = math.max(0.5, math.min(1.5, math.floor((lu.db.scale + d * 0.1) * 10 + 0.5) / 10))
              lu:ApplySettings()
          end },
    }
    -- One checkbox per stat shown in the banner.
    e[#e + 1] = { kind = "section", text = L.S_LVL_SHOW }
    for _, key in ipairs(lu:StatKeys()) do
        e[#e + 1] = { kind = "check", text = L["S_LVL_SHOW_" .. key:upper()],
                      checked = lu.db.show[key] ~= false,
                      func = function() lu.db.show[key] = (lu.db.show[key] == false); lu:ApplySettings() end }
    end
    -- Explanation from the class module, if it has one.
    if rawget(L, "S_LVL_SHOW_TIP") then e[#e + 1] = { kind = "label", text = L.S_LVL_SHOW_TIP } end
    return e
end

local function RacialEntries()
    local L, ra = UC.L, UC.modules.Racials
    local e = {
        { kind = "check", text = L.S_ENABLED, checked = ra.enabled,
          func = function() ToggleModule("Racials", not ra.enabled) end },
        MoveButton(ra),
        { kind = "check", text = L.S_RAC_SEPARATE, tip = L.S_RAC_SEPARATE_TIP, checked = ra.db.individual,
          func = function() ra:SetIndividual(not ra.db.individual) end },
        { kind = "check", text = L.S_RAC_ALWAYS, tip = L.S_RAC_ALWAYS_TIP, checked = ra.db.showAlways,
          func = function() ra.db.showAlways = not ra.db.showAlways end },
        { kind = "check", text = L.S_RAC_NOBG, tip = L.S_RAC_NOBG_TIP, checked = ra.db.hideInBG,
          func = function() ra.db.hideInBG = not ra.db.hideInBG end },
        { kind = "check", text = L.S_RAC_LABELS, checked = ra.db.showLabels,
          func = function() ra.db.showLabels = not ra.db.showLabels; ra:ApplySettings() end },
        { kind = "stepper", text = L.S_RAC_SIZE, display = tostring(ra.db.iconSize),
          change = function(d)
              ra.db.iconSize = math.max(24, math.min(80, ra.db.iconSize + d * 4))
              ra:ApplySettings()
          end },
        { kind = "section", text = L.S_RAC_LAYOUT },
        { kind = "radio", text = L.S_RAC_HORIZ, checked = not ra.db.vertical,
          func = function() ra.db.vertical = false; ra:ApplySettings() end },
        { kind = "radio", text = L.S_RAC_VERT, checked = ra.db.vertical,
          func = function() ra.db.vertical = true; ra:ApplySettings() end },
        { kind = "section", text = L.S_RAC_LIST },
        { kind = "label", text = L.S_RAC_INFO },
    }
    -- one checkbox per racial of your race (the names come from the game)
    local list = ra:MyRacials()
    if #list == 0 then e[#e + 1] = { kind = "label", text = L.S_RAC_NONE } end
    for _, r in ipairs(list) do
        e[#e + 1] = { kind = "check", text = r.name or r.en, icon = r.icon or 134400,
                      spell = r.spellID, checked = ra.db.show[r.key],
                      func = function() ra.db.show[r.key] = not ra.db.show[r.key] end }
    end
    return e
end

local function SpellAlertEntries()
    local L, sa = UC.L, UC.modules.SpellAlerts
    local e = {
        { kind = "check", text = L.S_ENABLED, checked = sa.enabled,
          func = function() ToggleModule("SpellAlerts", not sa.enabled) end },
        { kind = "label", text = L.S_SA_INFO },
    }
    e[#e + 1] = MoveButton(sa)
    -- (not the timed Test of the other pages: this one runs until it is stopped or the window closes)
    e[#e + 1] = { kind = "button", text = sa.testing and L.S_TEST_STOP or L.S_TEST, tip = L.S_SA_TEST_TIP,
                  disabled = not sa.testing and not sa:CanTest(),
                  func = function() sa:SetTest(not sa.testing) end }
    e[#e + 1] = { kind = "check", text = L.S_SA_COMBAT, checked = sa.db.combatOnly,
                  func = function() sa.db.combatOnly = not sa.db.combatOnly; sa:ApplySettings() end }
    e[#e + 1] = { kind = "stepper", text = L.S_SA_SIZE, display = Percent(sa.db.size),
                  change = function(d) sa.db.size = StepScale(sa.db.size, d); sa:ApplySettings() end }
    e[#e + 1] = { kind = "stepper", text = L.S_SA_OPACITY, display = Percent(sa.db.opacity),
                  change = function(d)
                      sa.db.opacity = math.max(0.1, math.min(1, math.floor((sa.db.opacity + d * 0.1) * 10 + 0.5) / 10))
                      sa:ApplySettings()
                  end }
    e[#e + 1] = { kind = "stepper", text = L.S_SA_DISTANCE, display = tostring(sa.db.distance),
                  change = function(d)
                      sa.db.distance = math.max(0, math.min(sa.DISTANCE_MAX, sa.db.distance + d * 10))
                      sa:ApplySettings()
                  end }
    e[#e + 1] = { kind = "stepper", text = L.S_SA_OFFSET, display = tostring(sa:GetOffset()),
                  change = function(d) sa:SetOffset(sa:GetOffset() + d * 10) end }

    -- the look of all alerts
    local looks, look = {}, sa.LOOKS[1].key
    for _, lk in ipairs(sa.LOOKS) do
        looks[#looks + 1] = { value = lk.key, text = L[lk.label] }
        if lk.key == sa.db.look then look = lk.key end
    end
    e[#e + 1] = { kind = "section", text = L.S_SA_LOOK }
    e[#e + 1] = { kind = "select", options = looks, value = look,
                  func = function(v) sa.db.look = v; sa:ApplySettings() end }

    -- the colour of all alerts: your faction's, or always the same (a faction's or a class's)
    local styles, style = { { value = "auto", text = L.S_SA_STYLE_AUTO } }, "auto"
    for _, st in ipairs(sa:Styles()) do
        styles[#styles + 1] = { value = st.key, text = sa.StyleName(st) }
        if st.key == sa.db.style then style = st.key end
    end
    e[#e + 1] = { kind = "section", text = L.S_NP_COLOR }
    e[#e + 1] = { kind = "select", options = styles, value = style,
                  func = function(v) sa.db.style = v; sa:ApplySettings() end }

    -- one area for each place, with the ability it shows
    local list = sa:Abilities()
    e[#e + 1] = { kind = "section", text = L.S_SA_LIST }
    if #list == 0 then
        e[#e + 1] = { kind = "label", warning = true, text = L.S_SA_NONE }
        return e
    end
    e[#e + 1] = { kind = "label", text = L.S_SA_LIST_INFO }
    local options = { { value = sa.NONE, text = L.SA_EMPTY } }
    for _, a in ipairs(list) do
        local icon = a.spellID and UC.GetSpellIcon(a.spellID) or 134400
        local name = a.spellID and UC.GetSpellName(a.spellID) or a.name or a.key
        options[#options + 1] = { value = a.key, text = "|T" .. icon .. ":16:16:0:0:64:64:5:59:5:59|t " .. name }
    end
    for _, slot in ipairs(sa.SLOTS) do
        local a = sa:GetSlot(slot)
        e[#e + 1] = { kind = "section", text = L["SA_POS_" .. slot:upper()] }
        e[#e + 1] = { kind = "select", options = options, value = a and a.key or sa.NONE, spell = a and a.spellID,
                      func = function(v) sa:SetSlot(slot, v) end }
    end
    return e
end

local function LanguageEntries()
    local L = UC.L
    local lang = UC.db.language
    return {
        { kind = "section", text = L.LANG_DEFAULT },
        { kind = "radio", text = L.LANG_AUTO,
          checked = (lang == nil or lang == "auto"),
          func = function() UC.db.language = "auto" end },
        { kind = "section", text = L.LANG_MORE },
        { kind = "radio", text = "Català", checked = (lang == "caES"),
          func = function() UC.db.language = "caES" end },
        { kind = "label", text = L.LANG_NOTE },
        { kind = "button", text = L.LANG_RELOAD, func = function() ReloadUI() end },
    }
end

---------------------------------------------------------------------------
-- Page registry
--   UC:RegisterSettingsPage({
--       key    = "alerts",          unique name (remembered as the last page)
--       title  = "S_ALERTS",        translation key (or a function returning the title)
--       build  = function() return { entries } end,
--       order  = 10,                position of the tab (general 0, languages 100)
--       class  = "WARRIOR",         a tab on this class module's card (nil = on
--                                   the "Ultimate Combat" card)
--   })
-- Existing order: general 0, alerts 10, combo points 20, combat text 30,
-- momentum 34, announcer 35, weapon skill 40, nameplates 45, spell alerts 46,
-- racials 48, level up 50, poison 60, languages 100.
---------------------------------------------------------------------------

function UC:RegisterSettingsPage(def)
    for i, p in ipairs(registered) do
        if p.key == def.key and p.class == def.class then
            registered[i] = def
            return
        end
    end
    registered[#registered + 1] = def
end

-- What the game knows about an addon that is not loaded.
local AddOnInstalled, AddOnTitle, AddOnVersion
local function AddOnInfo(addon)
    local info = C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo
    if not info then return end
    local ok, name, title, _, _, reason = pcall(info, addon)
    if not ok or not name or reason == "MISSING" then return end
    return title or name
end

AddOnInstalled = function(addon)
    if C_AddOns and C_AddOns.DoesAddOnExist then return C_AddOns.DoesAddOnExist(addon) and true or false end
    return AddOnInfo(addon) ~= nil
end

-- "|cfffff569Ultimate Rogue|r |cffff8000(Beta)|r" -> "Ultimate Rogue"
AddOnTitle = function(addon)
    local t = AddOnInfo(addon)
    if not t then return end
    t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s*%(Beta%)%s*$", "")
    return t ~= "" and t or nil
end

AddOnVersion = function(addon)
    local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    return get and get(addon, "Version") or nil
end

local function BuildPages()
    local L = UC.L
    local class = UC.class and UC.class.token
    pages = {}
    for i, def in ipairs(registered) do
        if not def.class or def.class == class then
            local title = def.title
            if type(title) == "function" then title = title() else title = L[title] or title end
            pages[#pages + 1] = { key = def.key, title = title, build = def.build,
                                  group = def.class or "core", order = def.order or 50, index = i }
        end
    end
    table.sort(pages, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.index < b.index
    end)

    -- The cards: Ultimate Combat, then the class module.
    local info = UC.class or {}
    groups = {
        -- a gear: the settings that apply to every class
        { key = "core", title = "Ultimate Combat", color = "e6cc80", version = UC.version,
          icon = "Interface\\Icons\\INV_Misc_Gear_01", coords = { 0.07, 0.93, 0.07, 0.93 } },
    }
    if class and not info.generic then
        -- The class icon: the game's round class emblems if it has them.
        local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
        groups[2] = { key = class, title = info.title or class, color = info.color or "ffffff",
                      version = info.version,
                      icon = coords and "Interface\\TargetingFrame\\UI-Classes-Circles"
                          or info.cardIcon or (UC.ClassMedia() .. "Icon"),
                      coords = coords }
    end
    -- The other class modules that are installed: a card each, but their
    -- settings only exist for their own class (the page says so).
    local others = {}
    for token, addon in pairs(UC.CLASS_ADDONS or {}) do
        if token ~= class and AddOnInstalled(addon) then others[#others + 1] = { token = token, addon = addon } end
    end
    table.sort(others, function(a, b) return a.token < b.token end)
    for _, o in ipairs(others) do
        local title, version = AddOnTitle(o.addon), AddOnVersion(o.addon)
        local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[o.token]
        local rc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[o.token]
        groups[#groups + 1] = { key = o.token, unavailable = true, token = o.token,
                                title = title or ("Ultimate " .. o.token), version = version,
                                color = rc and string.format("%02x%02x%02x", rc.r * 255, rc.g * 255, rc.b * 255) or "ffffff",
                                icon = coords and "Interface\\TargetingFrame\\UI-Classes-Circles"
                                    or "Interface\\Icons\\INV_Misc_QuestionMark",
                                coords = coords }
    end
    for _, g in ipairs(groups) do
        g.pages = {}
        for _, p in ipairs(pages) do
            if p.group == g.key then g.pages[#g.pages + 1] = p end
        end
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

UC:RegisterSettingsPage({ key = "general", title = "S_GENERAL", build = GeneralEntries, order = 0 })
UC:RegisterSettingsPage({ key = "combat", title = "S_COMBAT_TEXT", build = CombatTextEntries, order = 30 })
UC:RegisterSettingsPage({ key = "announcer", title = "S_ANNOUNCER", build = AnnouncerEntries, order = 35 })
UC:RegisterSettingsPage({ key = "weaponskill", title = "S_WEAPONSKILL", build = WeaponSkillEntries, order = 40 })
UC:RegisterSettingsPage({ key = "nameplates", title = "S_NAMEPLATES", build = NameplateEntries, order = 45 })
UC:RegisterSettingsPage({ key = "spellalerts", title = "S_SPELLALERTS", build = SpellAlertEntries, order = 46 })
UC:RegisterSettingsPage({ key = "racials", title = "S_RACIALS", build = RacialEntries, order = 48 })
UC:RegisterSettingsPage({ key = "levelup", title = "S_LEVELUP", build = LevelUpEntries, order = 50 })
UC:RegisterSettingsPage({ key = "languages", title = "S_LANGUAGES", build = LanguageEntries, order = 100 })

---------------------------------------------------------------------------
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
        selectList:SetClampedToScreen(true) -- (a long list near the bottom of the screen)
        selectList.art = Slice9(selectList, UC.MEDIA .. "Popup", 12)
        selectList.rows = {}
    end
    selectList.box = box
    for _, r in ipairs(selectList.rows) do r:Hide() end
    for i, opt in ipairs(e.options or {}) do
        local r = selectList.rows[i]
        if not r then
            r = CreateFrame("Button", nil, selectList)
            r:SetHeight(20)
            r:SetHighlightTexture(UC.MEDIA .. "Glow", "BLEND")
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
        ResetFont(r.fs, GameFontHighlight, opt.font, 14)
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
        w.art = Slice3(w, UC.MEDIA .. "TitleBar", TITLE_CAP, HEADER_CAP)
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
            w:SetNormalTexture(UC.MEDIA .. "RadioOff")
            w:SetCheckedTexture(UC.MEDIA .. "RadioOn")
            w:SetHighlightTexture(UC.MEDIA .. "RadioOff", "ADD")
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
            w.offParts, w.onParts = Parts(UC.MEDIA .. "ToggleOff", 1), Parts(UC.MEDIA .. "ToggleOn", 3)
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
        w.arrow:SetTexture(UC.MEDIA .. "ChevronDown")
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
            local L = UC.L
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
    local checkEnd, checkY -- where the check just drawn ends (a stepper with "beside" stands in its row)

    for _, e in ipairs(Safe(def.build) or {}) do
        local x = 6
        local inRow = e.kind == "radio" or e.inline
        if rowX and (not inRow or e.kind ~= rowKind) then rowX = nil; y = y - 26 end -- close the row
        x = x + (e.indent or 0)
        local besideX, besideY = e.beside and checkEnd, checkY
        checkEnd = nil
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
            -- e.font: drawn in that font file (the combat text font preview)
            ResetFont(t, e.warning and GameFontHighlight or GameFontDisable, e.font, e.fontSize, "OUTLINE")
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
                checkEnd, checkY = x + w:GetWidth() + gap + math.ceil(w.label:GetStringWidth()) + (e.icon and 22 or 0), y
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
            w.label:SetText(e.text or "")
            -- in the row of the check before it, or (narrow window, long text) below it
            local need = 4 + math.ceil(w.label:GetStringWidth()) + 12 + w.minus:GetWidth() + 4 + 56 + 4 + w.plus:GetWidth()
            local inCheckRow = besideX and besideX + 24 + need <= c:GetWidth() - 10
            if inCheckRow then
                w:SetPoint("TOPLEFT", c, "TOPLEFT", besideX + 24, besideY)
            else
                w:SetPoint("TOPLEFT", c, "TOPLEFT", x, y)
            end
            w.minus:ClearAllPoints()
            w.minus:SetPoint("LEFT", w.label, "RIGHT", 12, 0)
            w.value:ClearAllPoints()
            w.value:SetPoint("LEFT", w.minus, "RIGHT", 4, 0)
            w.value:SetText(e.display or "")
            w.plus:ClearAllPoints()
            w.plus:SetPoint("LEFT", w.value, "RIGHT", 4, 0)
            w:SetAlpha(e.disabled and 0.45 or 1)
            w:Show()
            if not inCheckRow then y = y - 30 end
        elseif e.kind == "select" then
            local w = Acquire("select", c)
            w.entry = e
            w:ClearAllPoints()
            w:SetPoint("TOPLEFT", c, "TOPLEFT", x + 2, y)
            local shown, shownFont = e.placeholder or "", nil
            for _, opt in ipairs(e.options or {}) do
                if opt.value == e.value then shown, shownFont = opt.text, opt.font end
            end
            ResetFont(w.fs, GameFontHighlight, shownFont, 14)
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
-- Wide enough for the longest class module name on one line
-- ("Ultimate Death Knight").
local SIDE_W = 230   -- width of the card column (measured when the window is built)
local CARD_TEXT_LEFT, CARD_TEXT_RIGHT = 69, 10   -- space around a card name inside the card
-- every class module is called "Ultimate <class>" (not translated)
local ALL_CLASSES = { "Warrior", "Paladin", "Hunter", "Rogue", "Priest", "Shaman",
    "Mage", "Warlock", "Druid" }   -- longer names get "..." (the card text is not wrapped)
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
    b.art = Slice3(b, UC.MEDIA .. "Button", 16 / 256, math.floor(16 * height / 32 + 0.5))
    b:SetNormalFontObject("GameFontNormal")
    b:SetHighlightFontObject("GameFontHighlight")
    b:SetDisabledFontObject("GameFontDisable")
    local function Look(down, hover)
        local file = UC.MEDIA .. (down and "ButtonDown" or (hover and "ButtonHover" or "Button"))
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
    b.plate:SetTexture(UC.MEDIA .. "Step")
    b.glyph = b:CreateTexture(nil, "ARTWORK")
    b.glyph:SetAllPoints()
    b.glyph:SetTexture(UC.MEDIA .. glyph)
    local function Look(down, hover)
        b.plate:SetTexture(UC.MEDIA .. (down and "StepDown" or "Step"))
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
    f.art = Slice9(f, UC.MEDIA .. file, corner)
    return f
end

-- A bar (title, footer) or a card: fixed height.
local BAR_CAP = 12 / 512     -- Bar.tga 512x32, ends 12 px
local CARD_CAP = 16 / 256    -- Card.tga 256x64, ends 16 px
local function ArtBar(parent, kind, file, height, srcCap, texH, texW)
    local f = CreateFrame(kind or "Frame", nil, parent)
    f:SetHeight(height)
    f.art = Slice3(f, UC.MEDIA .. file, srcCap, math.floor(srcCap * (texW or 512) * height / texH + 0.5))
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
    card.name:SetPoint("LEFT", card.portrait, "RIGHT", 10, 8)
    card.name:SetPoint("RIGHT", card, "RIGHT", -CARD_TEXT_RIGHT, 8)
    card.name:SetJustifyH("LEFT")
    card.name:SetWordWrap(false)
    card.name:SetText(g.title)
    card.name:SetTextColor(RGB(g.color))

    card.version = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    card.version:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -4)
    local v = g.version or ""
    card.version:SetText(v:find("beta") and ("v" .. v:gsub("%-beta", "") .. "  |cffff8000Beta|r") or ("v" .. v))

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
        local file = UC.MEDIA .. (sel and "CardSelected" or (card.hover and "CardHover" or "Card"))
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
    local file = UC.MEDIA .. (selected and "TabSelected" or (hover and "TabHover" or "Tab"))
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
function UC:RefreshSettings()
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
        b.tex:SetTexture(UC.MEDIA .. file)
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
    track.art = Slice3V(track, UC.MEDIA .. "ScrollTrack", 24 / 512, 10)

    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(SB_W)
    thumb.art = Slice3V(thumb, UC.MEDIA .. "ScrollThumb", 16 / 128, 7)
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
    _G.UltimateCombatSettings = win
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
    win:EnableKeyboard(true)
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
    title:SetText("Ultimate Combat")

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
    logo.tex:SetTexture(UC.MEDIA .. "Logo") -- always the Ultimate Combat emblem, whatever the class module says

    -- left: the cards. As narrow as the longest possible name allows.
    do
        local probe = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        local widest = 0
        local function measure(t)
            probe:SetText(t)
            widest = math.max(widest, probe:GetStringWidth() or 0)
        end
        for _, c in ipairs(ALL_CLASSES) do measure("Ultimate " .. c) end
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
    author:SetText(string.format(UC.L.S_CREATED_BY, "Neill83"))
    local footR = ArtBar(win, "Frame", "Bar", 26, BAR_CAP, 32, 512)
    footR:SetPoint("BOTTOMLEFT", footL, "BOTTOMRIGHT", 10, 0)
    footR:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 9)
    local versions = footR:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    versions:SetPoint("CENTER", 0, 0)
    versions:SetText("Ultimate Combat v" .. UC.version)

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
    local saved = UC.db.settingsWinSize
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
        UC.db.settingsWinSize = { math.floor(win:GetWidth() + 0.5), math.floor(win:GetHeight() + 0.5) }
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
    -- Entering combat closes the settings (avoids blocked actions in combat).
    win:RegisterEvent("PLAYER_REGEN_DISABLED")
    win:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" and self:IsShown() then self:Hide() end
    end)
    -- Closing the window ends move mode and any running test.
    win:SetScript("OnHide", function()
        -- remember where it was closed
        UC.db.settingsGroup, UC.db.settingsPage = currentGroup, current
        UC.db.settingsScroll = win.scroll and win.scroll:GetVerticalScroll() or 0
        if not UC.db.locked then UC:SetLocked(true, true) end
        if IsTesting() then EndTests() end
        HideSelectList()
        -- Also end the "Move" setting of single modules, and any test that
        -- stays on screen while the settings are open.
        for _, name in ipairs(UC.moduleOrder) do
            local m = UC.modules[name]
            if m.moving and m.SetMoving then m:SetMoving(false) end
            if m.EndTest then m:EndTest() end
        end
    end)
end

function UC:ToggleSettings()
    if not UC.class then UC:Print(UC.L.NO_CLASS_MODULE); return end
    if not win then Create() end
    if win:IsShown() then
        win:Hide()
    elseif InCombatLockdown() or UC.Clean(UnitAffectingCombat("player")) then
        -- The window closes in combat and can't be opened until it's over.
        UC:Print(UC.L.SETTINGS_NOT_IN_COMBAT)
    else
        -- Opens where it was closed: the same card, tab and scroll position
        -- (General of the first card when there is nothing saved yet).
        local g = GroupOf(UC.db.settingsGroup)
        SelectGroup(g and g.key or nil)
        if g and UC.db.settingsPage then
            for _, p in ipairs(g.pages) do
                if p.key == UC.db.settingsPage then current = p.key end
            end
        end
        win.scroll:SetVerticalScroll(0)
        win:Show()
        local scroll = tonumber(UC.db.settingsScroll) or 0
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

-- The window artwork, for the other windows in the same style (Changelog.lua).
UC.Art = {
    Slice9 = Slice9, Slice3 = Slice3, ArtButton = ArtButton, StepButton = StepButton,
    ArtBar = ArtBar, ArtFrame = ArtFrame, CreateScrollBar = CreateScrollBar,
    TITLE_CAP = TITLE_CAP, TOGGLE_W = TOGGLE_W, TOGGLE_H = TOGGLE_H,
    TOGGLE_V0 = TOGGLE_V0, TOGGLE_V1 = TOGGLE_V1,
}
