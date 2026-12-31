-- Ultimate Combat - Announcer (shared by all class modules)
-- Your own voice recordings plus a big splash text for the big moments:
--   Fight          entering combat
--   One / Three    your 1st and 3rd kill (the count resets when you die or
--                  after a minute out of combat)
--   Killing Spree  5 kills,  Rampage 7 kills,  Dominating 10 kills
--   Double Kill    2 kills within a few seconds,  Rampage for 3 or more
--   Executed       a finishing move of your class landed the killing blow
--                  (Execute, Eviscerate, ... - info.finishers of the class module)
--   Victory        a boss killed
--   Defeat         you die
--   Game Over      your whole group is dead
-- Sounds and texts play one after the other, never on top of each other.

local _, UC = ...

local SOUND_PATH = UC.MEDIA .. "Sounds\\"

-- Voices: Media\\Sounds\\<race>\\<gender>\\<announcement>.mp3
-- Race: Human, Dwarf, Orc or Troll. Automatic = your character's race; a race without voice
-- of its own uses Human (Alliance) or Orc (Horde).
-- Gender: Male or Female. Automatic = your character's gender (UnitSex: 2 = male, 3 = female).
-- Fonts that come with the game.
local FONTS = {
    warcraft = "Fonts\\MORPHEUS.TTF",  -- quest titles
    combat   = "Fonts\\SKURRI.TTF",    -- damage numbers: bold, punchy
    standard = "Fonts\\FRIZQT__.TTF",  -- the normal interface font
}
local MULTI_WINDOW = 4       -- seconds between kills that still count as "quick"
local FIGHT_GAP = 5          -- no "Fight" if you left combat only moments ago
local STREAK_RESET = 60      -- out of combat this long: the kill count starts over

-- Length (s) of every recording, so the next announcement waits for the end of this one.
local VOICE_LEN = {
    Human = {
        Male = { Defeat = 1.23, Dominating = 1.57, DoubleKill = 1.49, Executed = 1.31, Fight = 1.07, GameOver = 1.65, KillingSpree = 1.49, One = 1.15, Rampage = 1.49, Three = 1.07, Victory = 1.41 },
        Female = { Defeat = 1.38, Dominating = 1.72, DoubleKill = 1.65, Executed = 1.46, Fight = 1.23, GameOver = 1.80, KillingSpree = 1.65, One = 1.31, Rampage = 1.65, Three = 1.23, Victory = 1.57 },
    },
    Dwarf = {
        Male = { Defeat = 1.38, Dominating = 1.72, DoubleKill = 1.65, Executed = 1.46, Fight = 1.23, GameOver = 1.80, KillingSpree = 1.65, One = 1.31, Rampage = 1.65, Three = 1.23, Victory = 1.57 },
        Female = { Defeat = 1.38, Dominating = 1.72, DoubleKill = 1.65, Executed = 1.46, Fight = 1.23, GameOver = 1.80, KillingSpree = 1.65, One = 1.31, Rampage = 1.65, Three = 1.23, Victory = 1.57 },
    },
    Orc = {
        Male = { Defeat = 1.20, Dominating = 1.54, DoubleKill = 1.61, Executed = 1.75, Fight = 1.10, GameOver = 1.63, KillingSpree = 1.66, One = 1.39, Rampage = 1.75, Three = 1.73, Victory = 1.78 },
        Female = { Defeat = 1.20, Dominating = 1.54, DoubleKill = 1.61, Executed = 1.75, Fight = 1.10, GameOver = 1.63, KillingSpree = 1.66, One = 1.39, Rampage = 1.75, Three = 1.73, Victory = 1.78 },
    },
    Troll = {
        Male = { Defeat = 1.38, Dominating = 1.72, DoubleKill = 1.65, Executed = 1.46, Fight = 1.23, GameOver = 1.80, KillingSpree = 1.65, One = 1.31, Rampage = 1.65, Three = 1.23, Victory = 1.57 },
        Female = { Defeat = 1.38, Dominating = 1.72, DoubleKill = 1.65, Executed = 1.46, Fight = 1.23, GameOver = 1.80, KillingSpree = 1.65, One = 1.31, Rampage = 1.65, Three = 1.23, Victory = 1.57 },
    },
}

-- Each announcement: sound file, length (s), splash text, colour, setting.
local ANN = {
    fight        = { file = "Fight",        len = 1.10, text = "FIGHT!",         color = { 1, 0.55, 0.1 },  event = "fight" },
    one          = { file = "One",          len = 1.39, text = "1 KILL",         color = { 1, 0.85, 0.3 },  event = "streak" },
    three        = { file = "Three",        len = 1.73, text = "3 KILLS",        color = { 1, 0.85, 0.3 },  event = "streak" },
    killingspree = { file = "KillingSpree", len = 1.66, text = "KILLING SPREE!", color = { 1, 0.6, 0.1 },   event = "streak" },
    rampage      = { file = "Rampage",      len = 1.75, text = "RAMPAGE!",       color = { 1, 0.35, 0.1 },  event = "streak" },
    dominating   = { file = "Dominating",   len = 1.54, text = "DOMINATING!",    color = { 1, 0.15, 0.15 }, event = "streak" },
    doublekill   = { file = "DoubleKill",   len = 1.61, text = "DOUBLE KILL!",   color = { 1, 0.7, 0.2 },   event = "multi" },
    multirampage = { file = "Rampage",      len = 1.75, text = "RAMPAGE!",       color = { 1, 0.35, 0.1 },  event = "multi" },
    executed     = { file = "Executed",     len = 1.75, text = "EXECUTED!",      color = { 0.9, 0.1, 0.1 }, event = "execute" },
    victory      = { file = "Victory",      len = 1.78, text = "VICTORY!",       color = { 1, 0.82, 0 },    event = "victory" },
    defeat       = { file = "Defeat",       len = 1.20, text = "DEFEAT",         color = { 0.6, 0.6, 0.6 }, event = "defeat" },
    -- Kill count for every kill that has no announcement of its own:
    -- text only, no sound ("2 KILLS", "4 KILLS", ...).
    count        = { len = 1.0, text = "%d KILLS", color = { 1, 0.85, 0.3 }, event = "streak" },
    gameover     = { file = "GameOver",     len = 1.63, text = "GAME OVER",      color = { 0.7, 0.1, 0.1 }, event = "wipe" },
}

local M = {
    defaults = {
        enabled = true,
        sounds = true,
        voice = "auto",      -- gender: "auto" (character's gender), "male" or "female"
        voiceRace = "auto",  -- "auto" (character's race), "human", "dwarf", "orc" or "troll"
        channel = "Master",  -- "Master", "SFX" or "Dialog"
        splash = true,
        textSize = 46,
        font = "combat",
        point = { "CENTER", "CENTER", 0, 220 },
        events = { fight = true, streak = true, multi = true, execute = true,
                   victory = true, defeat = true, wipe = true },
    },
}

local frame, text, bang, sub
local bounceStart  -- time the current announcement started, nil when idle
local BOUNCE_UP, BOUNCE_DOWN, HOLD, FADE = 0.08, 0.18, 1.0, 0.45
local BOUNCE_SCALE = 1.35
local queue = {}
local busyUntil = 0
local preview = false

local multi, lastKill = 0, -100
local leftCombat = -100
local wipeAnnounced = false

---------------------------------------------------------------------------
-- Splash text
---------------------------------------------------------------------------

local function CreateSplash()
    frame = CreateFrame("Frame", "UltimateCombatAnnouncer", UIParent)
    frame:SetSize(400, 80)
    frame:SetFrameStrata("HIGH")
    -- The text sits on its own centred holder, so the bounce grows it from
    -- its middle and the backdrop always fits the text.
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetAllPoints()
    -- One anchor in the middle: the text is always centred by its own
    -- width, whatever the font measures.
    text = holder:CreateFontString(nil, "OVERLAY")
    text:SetPoint("CENTER", holder, "CENTER", 0, 0)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    text:SetShadowOffset(3, -3)
    text:SetShadowColor(0, 0, 0, 0.8)
    -- The Warcraft font's "!" carries a wide empty space after it, which
    -- pushes the whole text to the left. So a trailing "!" is drawn on its
    -- own (same font), right after the word, and its empty space is ignored.
    bang = holder:CreateFontString(nil, "OVERLAY")
    bang:SetPoint("LEFT", text, "RIGHT", 1, 0)
    bang:SetShadowOffset(3, -3)
    bang:SetShadowColor(0, 0, 0, 0.8)
    sub = holder:CreateFontString(nil, "OVERLAY")
    sub:SetPoint("TOP", text, "BOTTOM", 0, -4)
    sub:SetShadowOffset(1, -1)

    -- Bounce in, stay, fade out. Done by hand (see PlayBounce): the game's
    -- scale animations drew the text smaller and off-centre afterwards.
    frame.holder = holder

    -- The backdrop only shows while moving it around. It's tied to the
    -- text's own edges, so it always hugs the text exactly.
    frame.bg = holder:CreateTexture(nil, "BACKGROUND")
    frame.bg:SetPoint("TOPLEFT", text, "TOPLEFT", -20, 8)
    frame.bg:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", 20, -8) -- moved to the "!" when shown
    frame.bg:SetColorTexture(UC.rgb[1], UC.rgb[2], UC.rgb[3], 0.25) -- class colour
    frame.bg:Hide()

    UC:MakeMovable(frame, M.db, function() return M.moving end)
    -- Save the position by the frame's centre, so the frame can grow and
    -- shrink with the text size without moving away.
    frame:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        local cx, cy = f:GetCenter()
        local ux, uy = UIParent:GetCenter()
        local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
        M.db.point = { "CENTER", "CENTER", cx * s - ux, cy * s - uy }
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "CENTER", M.db.point[3], M.db.point[4])
    end)
    frame:Hide()
end

local function ApplyFont()
    if not text then return end
    -- Empty the texts first, so the new size/font is really used when the
    -- words are set again. (Only once a font is set: setting text on a
    -- text without a font is an error in WoW.)
    if text:GetFont() then text:SetText("") end
    if bang:GetFont() then bang:SetText("") end
    if sub:GetFont() then sub:SetText("") end
    local size = M.db.textSize
    local font = FONTS[M.db.font] or FONTS.combat
    if not text:SetFont(font, size, "OUTLINE") then
        text:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    end
    if not bang:SetFont(FONTS[M.db.font] or FONTS.combat, size, "OUTLINE") then
        bang:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    end
    if not sub:SetFont(FONTS.standard, math.max(10, math.floor(size * 0.36)), "OUTLINE") then
        sub:SetFont(STANDARD_TEXT_FONT, math.max(10, math.floor(size * 0.36)), "OUTLINE")
    end
end

-- The frame keeps a fixed size (so its saved position never shifts); only
-- the backdrop shown while moving is fitted around the text.
local function FitToText()
    -- The frame (what you drag) is exactly the size of the text plus a
    -- margin, so the box you move matches the text size you chose.
    local size = M.db.textSize
    local extra = (bang:GetText() or "") ~= "" and math.floor(size * 0.25 + 1) or 0
    local w = math.ceil(text:GetStringWidth()) + extra + 40
    local h = math.ceil(math.max(text:GetStringHeight(), size)) + 16
    frame:SetSize(math.max(80, w), h)
    -- Keep it where it was put: the position is the frame's centre.
    local p = M.db.point
    if p and p[1] ~= "CENTER" then
        -- Older saved position (by a corner): turn it into a centre position.
        local cx, cy = frame:GetCenter()
        if cx then
            local ux, uy = UIParent:GetCenter()
            local sc = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
            M.db.point = { "CENTER", "CENTER", cx * sc - ux, cy * sc - uy }
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", UIParent, "CENTER", M.db.point[3], M.db.point[4])
        end
    end
end

-- Sets the big text; with the Warcraft font a trailing "!" goes on its own.
local function SetBigText(str, r, g, b)
    local word, mark = str, ""
    if M.db.font == "warcraft" and str:sub(-1) == "!" then
        word, mark = str:sub(1, -2), "!"
    end
    -- Clear first: setting the same words again after a font change would
    -- otherwise keep showing them in the old font.
    text:SetText("")
    bang:SetText("")
    text:SetText(word)
    bang:SetText(mark)
    text:SetTextColor(r, g, b)
    bang:SetTextColor(r, g, b)
    -- Centre word and "!" together, counting only the visible part of the
    -- "!" (about a quarter of the text size), not the gap after it.
    local extra = mark ~= "" and math.floor(M.db.textSize * 0.25 + 1) or 0
    text:ClearAllPoints()
    text:SetPoint("CENTER", text:GetParent(), "CENTER", -extra / 2, 0)
    frame.bg:ClearAllPoints()
    frame.bg:SetAllPoints(frame)
end

-- Big text at a given size (the bounce changes the font size itself, so
-- the text is always drawn sharp, centred and exactly like the preview).
local function SetBigSize(size)
    local font = FONTS[M.db.font] or FONTS.combat
    local w, b = text:GetText(), bang:GetText()
    text:SetFont(font, size, "OUTLINE")
    bang:SetFont(font, size, "OUTLINE")
    text:SetText(""); text:SetText(w or "")
    bang:SetText(""); bang:SetText(b or "")
    local extra = (b or "") ~= "" and math.floor(size * 0.25 + 1) or 0
    text:ClearAllPoints()
    text:SetPoint("CENTER", frame.holder, "CENTER", -extra / 2, 0)
end

local function BounceUpdate()
    if not bounceStart then return end
    local t = GetTime() - bounceStart
    local size = M.db.textSize
    if t < BOUNCE_UP then
        SetBigSize(math.floor(size * (1 + (BOUNCE_SCALE - 1) * t / BOUNCE_UP) + 0.5))
    elseif t < BOUNCE_UP + BOUNCE_DOWN then
        local k = (t - BOUNCE_UP) / BOUNCE_DOWN
        k = 1 - (1 - k) * (1 - k) -- ease out
        SetBigSize(math.floor(size * (BOUNCE_SCALE - (BOUNCE_SCALE - 1) * k) + 0.5))
    elseif t < BOUNCE_UP + BOUNCE_DOWN + HOLD then
        if not frame.atRest then SetBigSize(size); frame.atRest = true end
    elseif t < BOUNCE_UP + BOUNCE_DOWN + HOLD + FADE then
        frame.holder:SetAlpha(1 - (t - BOUNCE_UP - BOUNCE_DOWN - HOLD) / FADE)
    else
        bounceStart = nil
        frame.holder:SetAlpha(1)
        frame:SetScript("OnUpdate", nil)
        if preview then
            M:SetLocked(UC.db.locked) -- back to the preview text
        else
            frame:Hide()
        end
    end
end

local function ShowSplash(a, subText)
    if not M.db.splash or not frame then return end
    ApplyFont()
    SetBigText(a.text, a.color[1], a.color[2], a.color[3])
    sub:SetText(subText or "")
    sub:SetTextColor(1, 1, 1)
    FitToText()                       -- box fitted at the normal size
    frame.holder:SetAlpha(1)
    frame:SetAlpha(1)
    frame:Show()
    frame.atRest = false
    bounceStart = GetTime()
    frame:SetScript("OnUpdate", BounceUpdate)
end

---------------------------------------------------------------------------
-- Playing, one after the other
---------------------------------------------------------------------------

local function PlayNow(item)
    local a = item.a
    local len = a.len
    if M.db.sounds and a.file then
        local race, gender = M:VoiceFolder()
        PlaySoundFile(SOUND_PATH .. race .. "\\" .. gender .. "\\" .. a.file .. ".mp3", M.db.channel or "Master")
        len = VOICE_LEN[race][gender][a.file] or len
    end
    ShowSplash(item.text and { text = item.text, color = a.color } or a, item.sub)
    busyUntil = GetTime() + len + 0.1
end

local function Announce(key, subText, text)
    local a = ANN[key]
    if not a or not M.enabled or not M.db.events[a.event] then return false end
    -- A text-only announcement is pointless without the big text.
    if not a.file and not M.db.splash then return false end
    local item = { a = a, sub = subText, text = text }
    if GetTime() >= busyUntil and #queue == 0 then
        PlayNow(item)
    else
        table.insert(queue, item)
        -- Never fall far behind the action: keep only the newest two.
        while #queue > 2 do table.remove(queue, 1) end
    end
    return true
end

local function OnUpdate()
    if #queue > 0 and GetTime() >= busyUntil then
        PlayNow(table.remove(queue, 1))
    end
end

---------------------------------------------------------------------------
-- What happens
---------------------------------------------------------------------------

local STREAK_SOUNDS = { [1] = "one", [3] = "three", [5] = "killingspree", [7] = "rampage", [10] = "dominating" }
local BIG_STREAK = { [5] = true, [7] = true, [10] = true }

local function OnKill(info)
    if not M.enabled then return end
    local now = info.time
    local streak = info.streak or UC.killStreak -- counted in Core
    if now - lastKill <= MULTI_WINDOW then multi = multi + 1 else multi = 1 end
    lastKill = now

    -- The finishing move first, then the count.
    local announced = false
    if info.byFinisher then announced = Announce("executed") or announced end

    -- Big milestones beat quick kills, quick kills beat "One"/"Three".
    local key
    if BIG_STREAK[streak] and M.db.events.streak then
        key = STREAK_SOUNDS[streak]
    elseif multi == 2 and M.db.events.multi then
        key = "doublekill"
    elseif multi == 3 and M.db.events.multi then
        key = "multirampage"
    elseif STREAK_SOUNDS[streak] and M.db.events.streak then
        key = STREAK_SOUNDS[streak]
    end
    if key then
        announced = Announce(key) or announced
    end

    -- Victory is for bosses only (skull-level or world bosses), not elites.
    if info.isBoss or info.classification == "worldboss" then
        announced = Announce("victory") or announced
    end

    -- Nothing announced for this kill: just show the count (no sound).
    if not announced and streak > 0 then
        Announce("count", nil, string.format(ANN.count.text, streak))
    end
end

-- Everyone in your group dead (you included)?
local function GroupWiped()
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    if n <= 1 then return false end
    local prefix, count = "party", n - 1
    if IsInRaid and IsInRaid() then prefix, count = "raid", n end
    if not UC.Clean(UnitIsDeadOrGhost("player")) then return false end
    for i = 1, count do
        local u = prefix .. i
        if UC.Clean(UnitExists(u)) and UC.Clean(UnitIsConnected(u)) then
            local dead = UC.Clean(UnitIsDeadOrGhost(u))
            local feign = UnitIsFeignDeath and UC.Clean(UnitIsFeignDeath(u))
            if not dead and not feign then return false end
        end
    end
    return true
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if not M.enabled then return end
    if event == "PLAYER_REGEN_DISABLED" then
        local out = GetTime() - leftCombat
        if out > STREAK_RESET then multi = 0 end
        if out > FIGHT_GAP then Announce("fight") end
    elseif event == "PLAYER_REGEN_ENABLED" then
        leftCombat = GetTime()
    elseif event == "PLAYER_DEAD" then
        multi = 0
        if wipeAnnounced then return end -- (this wipe already had its "Game Over")
        if GroupWiped() then
            wipeAnnounced = true
            Announce("gameover")
        else
            Announce("defeat")
        end
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        -- A new wipe can only come once you are really alive again. (PLAYER_ALIVE
        -- also fires when you release your spirit: as a ghost the group is still
        -- wiped, and "Game Over" played again for every change in the group.)
        if not UC.Clean(UnitIsDeadOrGhost("player")) then wipeAnnounced = false end
    elseif event == "UNIT_HEALTH" or event == "UNIT_FLAGS" then
        -- Others dying after you: is it a wipe now?
        if not wipeAnnounced and GroupWiped() then
            wipeAnnounced = true
            Announce("gameover")
        end
    end
end)

---------------------------------------------------------------------------
-- Test and module interface
---------------------------------------------------------------------------

local RACE_NAMES = { human = "Human", dwarf = "Dwarf", orc = "Orc", troll = "Troll" }

-- Returns the race folder and the gender folder of the voice to use.
function M:VoiceFolder()
    local race = RACE_NAMES[self.db.voiceRace or "auto"]
    if not race then
        local file = select(2, UnitRace("player"))
        file = UC.Clean(file)
        race = type(file) == "string" and VOICE_LEN[file]
        race = race and file or nil
        if not race then
            -- no voice for this race yet: Human for the Alliance, Orc for the Horde
            race = UC.Clean(UnitFactionGroup("player")) == "Alliance" and "Human" or "Orc"
        end
    end
    local v = self.db.voice
    local gender
    if v == "female" then gender = "Female"
    elseif v == "male" then gender = "Male"
    else gender = UC.Clean(UnitSex("player")) == 3 and "Female" or "Male" end
    return race, gender
end

-- Test: one announcement per click (the next click plays the next one).
-- Clicks while it's still playing are ignored.
local TEST_ORDER = { "fight", "one", "doublekill", "three", "killingspree", "rampage",
                     "dominating", "executed", "victory", "defeat", "gameover" }
local testIndex = 0

function M:Test()
    if GetTime() < busyUntil then return end
    queue = {}
    testIndex = testIndex % #TEST_ORDER + 1
    Announce(TEST_ORDER[testIndex])
end

function M:ApplySettings()
    ApplyFont()
    if frame then FitToText() end
    -- Redraw the preview text in the new font (the "!" may change).
    if preview then self:SetLocked(UC.db.locked) end
end

function M:Enable()
    if not frame then CreateSplash() end
    ApplyFont()
    if not self.killHooked then
        self.killHooked = true
        UC:OnKill(OnKill)
    end
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("PLAYER_DEAD")
    events:RegisterEvent("PLAYER_ALIVE")
    events:RegisterEvent("PLAYER_UNGHOST")
    events:RegisterEvent("UNIT_FLAGS")
    -- The queue is driven by a ticker (the frame's own OnUpdate is the bounce).
    if not self.ticker then
        self.ticker = C_Timer.NewTicker(0.1, OnUpdate)
    end
end

function M:Disable()
    events:UnregisterAllEvents()
    queue = {}
    if self.ticker then self.ticker:Cancel(); self.ticker = nil end
    if frame then frame:Hide() end
end

-- "Move" setting: show the text and let it be dragged, without the
-- addon's general move mode.
function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

function M:SetLocked(locked)
    if not frame then return end
    locked = locked and not self.moving
    preview = not locked
    frame:EnableMouse(not locked)
    if preview then
        bounceStart = nil
        frame:SetScript("OnUpdate", nil)
        frame.holder:SetAlpha(1)
        frame.bg:Show()
        frame:SetAlpha(1)
        frame:Show()
        -- Same font as chosen in the settings (set after showing, and once
        -- more a moment later in case the game was still loading the font).
        local function Draw()
            if not preview then return end
            ApplyFont()
            SetBigText("DOUBLE KILL!", 1, 0.7, 0.2)
            sub:SetText("")
            FitToText()
        end
        Draw()
        C_Timer.After(0.05, Draw)
    else
        frame.bg:Hide()
        frame:Hide()
    end
end

UC.perfFrames["announcer: events"] = events
UC:RegisterModule("Announcer", M)
