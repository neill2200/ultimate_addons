-- Ultimate Battlegrounds - "What's new" window
-- Shows the changelog of the latest version in the look of the settings
-- window (the same window as in Ultimate Combat).
--
--  * It opens by itself the first time you log in with a character after
--    starting the game (not when you switch characters or reload; see the
--    heartbeat at the end of this file).
--  * "Do not show again until the next update" keeps it away until the
--    version changes. Closing it without that box only brings it back the
--    next time the game is started.
--  * The settings (General) have a button to open it at any time.
--
-- The notes have the lists added / changed / fixed, one entry per change
-- (**bold** and `code` are understood). An entry is a table with one text
-- per language code; enUS is the fallback.

local _, UBG = ...

UBG.CHANGELOG = {
    added = {},
    changed = {},
    fixed = {
        {
            enUS = [=[**Flag carriers: the click on a carrier works more often.** The click area now stays over the carrier rows for the whole match. Before, a flag picked up during a fight could stay unclickable even after the fight. (The game still doesn't let addons change a click during combat, so a new carrier can be clicked once you are out of combat.)]=],
            deDE = [=[**Flaggenträger: der Klick auf einen Träger klappt öfter.** Die Klickfläche bleibt jetzt das ganze Spiel über den Trägerzeilen. Vorher konnte eine im Kampf aufgenommene Flagge auch nach dem Kampf nicht anklickbar sein. (Das Spiel lässt Addons einen Klick im Kampf weiterhin nicht ändern, ein neuer Träger ist also anklickbar, sobald du aus dem Kampf bist.)]=],
            frFR = [=[**Porteurs de drapeau : le clic sur un porteur fonctionne plus souvent.** La zone de clic reste désormais sur les lignes des porteurs pendant tout le match. Avant, un drapeau ramassé pendant un combat pouvait rester impossible à cliquer même après le combat. (Le jeu n'autorise toujours pas les addons à modifier un clic en combat : un nouveau porteur peut être cliqué une fois hors combat.)]=],
            esES = [=[**Portadores de la bandera: el clic sobre un portador funciona más a menudo.** La zona de clic se queda ahora sobre las filas de los portadores toda la partida. Antes, una bandera recogida durante un combate podía seguir sin poder pulsarse incluso después. (El juego sigue sin dejar que los addons cambien un clic en combate, así que un portador nuevo se puede pulsar en cuanto sales de combate.)]=],
            esMX = [=[**Portadores de la bandera: el clic sobre un portador funciona más seguido.** La zona de clic se queda ahora sobre las filas de los portadores toda la partida. Antes, una bandera recogida durante un combate podía seguir sin poder pulsarse incluso después. (El juego sigue sin dejar que los addons cambien un clic en combate, así que un portador nuevo se puede pulsar en cuanto sales de combate.)]=],
            itIT = [=[**Portatori della bandiera: il clic su un portatore funziona più spesso.** L'area di clic ora resta sulle righe dei portatori per tutta la partita. Prima, una bandiera presa durante un combattimento poteva restare non cliccabile anche dopo. (Il gioco continua a non permettere agli addon di cambiare un clic in combattimento: un nuovo portatore si può cliccare appena esci dal combattimento.)]=],
            ptBR = [=[**Portadores da bandeira: o clique num portador funciona com mais frequência.** A área de clique agora fica sobre as linhas dos portadores durante toda a partida. Antes, uma bandeira pega durante uma luta podia continuar sem clique mesmo depois. (O jogo continua não deixando addons mudarem um clique em combate, então um novo portador pode ser clicado assim que você sai de combate.)]=],
            ruRU = [=[**Носители флага: щелчок по носителю срабатывает чаще.** Область щелчка теперь остаётся над строками носителей весь матч. Раньше флаг, поднятый во время боя, мог оставаться некликабельным и после боя. (Игра по-прежнему не даёт аддонам менять щелчок в бою, поэтому нового носителя можно выбрать, как только вы выйдете из боя.)]=],
            koKR = [=[**깃발 운반자: 운반자 클릭이 더 자주 됩니다.** 이제 클릭 영역이 경기 내내 운반자 줄 위에 남아 있습니다. 전에는 전투 중에 집은 깃발이 전투 후에도 클릭되지 않을 수 있었습니다. (게임은 여전히 전투 중에 애드온이 클릭을 바꾸지 못하게 하므로, 새 운반자는 전투가 끝나면 클릭할 수 있습니다.)]=],
            zhCN = [=[**旗帜携带者：点击携带者更常生效。** 点击区域现在整场比赛都停留在携带者行上。以前在战斗中被拾起的旗帜，战斗结束后也可能点不了。（游戏仍不允许插件在战斗中更改点击，所以新的携带者要在脱离战斗后才能点击。）]=],
            zhTW = [=[**旗幟攜帶者：點擊攜帶者更常生效。** 點擊區域現在整場比賽都停留在攜帶者列上。以前在戰鬥中被撿起的旗幟，戰鬥結束後也可能點不了。（遊戲仍不允許插件在戰鬥中更改點擊，所以新的攜帶者要在脫離戰鬥後才能點擊。）]=],
            caES = [=[**Portadors de la bandera: el clic sobre un portador funciona més sovint.** La zona de clic ara es queda sobre les files dels portadors tota la partida. Abans, una bandera agafada durant un combat podia quedar sense clic fins i tot després. (El joc encara no deixa que els addons canviïn un clic en combat, així que un portador nou es pot clicar quan surts de combat.)]=],
        },
    },
}

local ALIAS = { esMX = "esES", enGB = "enUS" }

-- The text of an entry in the language in use.
local function Text(item)
    if type(item) ~= "table" then return tostring(item) end
    local lang = UBG.language or "enUS"
    return item[lang] or item[ALIAS[lang] or ""] or item.enUS or ""
end

local function Format(text)
    text = text:gsub("%*%*(.-)%*%*", "|cffffd100%1|r")
    text = text:gsub("`(.-)`", "|cff9fd3ff%1|r")
    return text
end

local ID = "UltimateBattlegrounds"

local function Global() return _G.UltimateBattlegroundsDB end

local function Hidden()
    local g = Global()
    if not g then return {} end
    g.changelogHidden = g.changelogHidden or {}
    return g.changelogHidden
end

local win

local function Create()
    local Art = UBG.Art
    if not Art then return end
    win = Art.ArtFrame(UIParent, "Frame", 12)
    _G.UltimateBattlegroundsChangelog = win
    win:SetSize(560, 560)
    win:SetPoint("CENTER", 0, 20)
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    win:Hide()

    -- Escape closes it (not through UISpecialFrames, like the settings window)
    win:EnableKeyboard(true)
    if not InCombatLockdown() then win:SetPropagateKeyboardInput(true) end
    win:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
            C_Timer.After(0, function()
                if not InCombatLockdown() then self:SetPropagateKeyboardInput(true) end
            end)
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)

    -- title bar, logo and close button as in the settings
    local bar = Art.ArtBar(win, "Frame", "TitleBar", 30, Art.TITLE_CAP, 32, 512)
    bar:SetPoint("TOPLEFT", 64, -8)
    bar:SetPoint("TOPRIGHT", -44, -8)
    win.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.title:SetPoint("CENTER", win, "TOP", 0, -23)
    local close = Art.StepButton(win, "StepClose", 24)
    close:SetPoint("CENTER", win, "TOPRIGHT", -24, -23)
    close:SetFrameLevel(bar:GetFrameLevel() + 5)
    close:SetScript("OnClick", function() win:Hide() end)
    local logo = CreateFrame("Frame", nil, win)
    logo:SetSize(78, 78)
    logo:SetPoint("CENTER", win, "TOPLEFT", 20, -16)
    logo:SetFrameLevel(bar:GetFrameLevel() + 5)
    logo.tex = logo:CreateTexture(nil, "ARTWORK")
    logo.tex:SetAllPoints()
    logo.tex:SetTexture(UBG.LOGO)

    -- the notes, in a scrolling panel
    local content = Art.ArtFrame(win, "Panel", 12)
    content:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -56)
    content:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 84)
    local scroll = CreateFrame("ScrollFrame", nil, content)
    scroll:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -12)
    scroll:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -30, 12)
    Art.CreateScrollBar(scroll, content)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(400, 400)
    scroll:SetScrollChild(child)
    win.scroll, win.child = scroll, child
    win.strings, win.usedStrings = {}, 0

    -- "do not show again until the next update": a slide toggle like the settings'
    local box = CreateFrame("CheckButton", nil, win)
    box:SetSize(Art.TOGGLE_W, 24)
    box:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 24, 48)
    local function Parts(file, level)
        local list = {}
        local function T(l, r)
            local t = box:CreateTexture(nil, "ARTWORK", nil, level)
            t:SetTexture(file)
            t:SetTexCoord(l, r, Art.TOGGLE_V0, Art.TOGGLE_V1)
            list[#list + 1] = t
            return t
        end
        local capW = Art.TOGGLE_H * (84 / 83)
        local left = T(0, 84 / 256)
        left:SetPoint("LEFT"); left:SetSize(capW, Art.TOGGLE_H)
        local right = T(1 - 84 / 256, 1)
        right:SetPoint("RIGHT"); right:SetSize(capW, Art.TOGGLE_H)
        local mid = T(84 / 256, 1 - 84 / 256)
        mid:SetPoint("LEFT", left, "RIGHT"); mid:SetPoint("RIGHT", right, "LEFT"); mid:SetHeight(Art.TOGGLE_H)
        return list
    end
    local off, on = Parts(UBG.MEDIA .. "ToggleOff", 1), Parts(UBG.MEDIA .. "ToggleOn", 3)
    local setChecked = box.SetChecked
    box.SetChecked = function(self, v)
        setChecked(self, v)
        for _, t in ipairs(on) do t:SetShown(v and true or false) end
    end
    box:SetChecked(false)
    box:SetScript("OnClick", function(self) self:SetChecked(self:GetChecked()) end)
    local function Bright(v)
        for _, t in ipairs(off) do t:SetVertexColor(v, v, v) end
        for _, t in ipairs(on) do t:SetVertexColor(v, v, v) end
    end
    box:SetScript("OnEnter", function() Bright(1.2) end)
    box:SetScript("OnLeave", function() Bright(1) end)
    box.label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    box.label:SetPoint("LEFT", box, "RIGHT", 10, 0)
    box.label:SetPoint("RIGHT", win, "RIGHT", -24, 0)
    box.label:SetJustifyH("LEFT")
    win.box = box

    local closeBtn = Art.ArtButton(win, 160, 26)
    closeBtn:SetPoint("BOTTOM", win, "BOTTOM", 0, 16)
    closeBtn:SetScript("OnClick", function() win:Hide() end)
    win.closeBtn = closeBtn

    -- entering combat closes it
    win:RegisterEvent("PLAYER_REGEN_DISABLED")
    win:SetScript("OnEvent", function(self) if self:IsShown() then self:Hide() end end)

    -- the box decides: ticked = this version stays hidden, not ticked = it
    -- comes back at the next start of the game
    win:SetScript("OnHide", function(self)
        Hidden()[ID] = self.box:GetChecked() and UBG.version or nil
    end)
end

-- One text line in the scrolling panel; strings are reused.
local function String(font)
    win.usedStrings = win.usedStrings + 1
    local fs = win.strings[win.usedStrings]
    if not fs then
        fs = win.child:CreateFontString(nil, "OVERLAY")
        fs:SetJustifyH("LEFT")
        fs:SetJustifyV("TOP")
        fs:SetWordWrap(true)
        win.strings[win.usedStrings] = fs
    end
    fs:SetFontObject(_G[font] or font)
    fs:Show()
    return fs
end

local function Layout()
    if not win then return end
    local L = UBG.L
    local d = UBG.CHANGELOG
    local width = math.max(200, (win.scroll:GetWidth() or 400) - 4)
    win.child:SetWidth(width)
    win.usedStrings = 0
    local y = 4
    local function Put(fs, indent, gap, text)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", win.child, "TOPLEFT", indent, -y)
        fs:SetWidth(width - indent - 2)
        fs:SetText(text)
        y = y + math.ceil(fs:GetStringHeight() or 14) + gap
    end
    Put(String("GameFontNormalLarge"), 2, 6, string.format("|cffe6cc80Ultimate BGs|r  |cffffffff%s|r", UBG.version))
    local shown = false
    for _, sec in ipairs({ { "added", L.CL_ADDED }, { "changed", L.CL_CHANGED }, { "fixed", L.CL_FIXED } }) do
        local items = d[sec[1]]
        if type(items) == "table" and #items > 0 then
            shown = true
            Put(String("GameFontNormal"), 2, 4, sec[2])
            for _, text in ipairs(items) do
                Put(String("GameFontHighlight"), 8, 6, "- " .. Format(Text(text)))
            end
            y = y + 4
        end
    end
    if not shown then Put(String("GameFontDisable"), 2, 4, L.CL_NONE) end
    for i = win.usedStrings + 1, #win.strings do win.strings[i]:Hide() end
    win.child:SetHeight(y + 8)
end

local wantAfterCombat = false

local function Show()
    -- not in combat: the window takes the keyboard (Escape), which can't be
    -- set up then. It opens as soon as the fight is over.
    if InCombatLockdown() or UBG.Clean(UnitAffectingCombat("player")) then
        wantAfterCombat = true
        return
    end
    if not win then Create() end
    if not win then return end
    local L = UBG.L
    win.title:SetText("Ultimate BGs - " .. L.CL_TITLE)
    win.box.label:SetText(L.CL_HIDE)
    win.closeBtn:SetText(L.CL_CLOSE)
    win.box:SetChecked(Hidden()[ID] == UBG.version)
    win.scroll:SetVerticalScroll(0)
    win:Show()
    Layout()
    -- right after login the game can measure text as 0 wide for one frame
    C_Timer.After(0, function() if win:IsShown() then Layout() end end)
end

function UBG.ShowChangelog()
    local ok, err = pcall(Show)
    if not ok and UBG.Log then UBG:Log("Changelog: " .. tostring(err)) end
end

---------------------------------------------------------------------------
-- It opens by itself on the first login after the game was started
---------------------------------------------------------------------------
-- The game gives an addon no way to see that the game was started anew. So a
-- heartbeat is saved every few seconds: a login right after the last
-- heartbeat is the same game (another character, a reload), a login after a
-- longer pause is a new start of the game.
local SAME_GAME = 45 -- seconds

local function Heartbeat()
    local g = Global()
    if not g then return end
    g.changelogAlive = time()
    g.changelogUptime = GetTime()
end

local function TryAuto()
    local g = Global()
    if not g or not g.changelogDue then return end
    -- nothing to show when this version has been hidden with the box
    if Hidden()[ID] == UBG.version then g.changelogDue = nil; return end
    if InCombatLockdown() or UBG.Clean(UnitAffectingCombat("player")) then
        wantAfterCombat = true
        return
    end
    g.changelogDue = nil
    UBG.ShowChangelog()
end

local function Run()
    local ok, err = pcall(TryAuto)
    if not ok and UBG.Log then UBG:Log("Changelog: " .. tostring(err)) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        local g = Global()
        if g then
            local alive, uptime = tonumber(g.changelogAlive), tonumber(g.changelogUptime)
            local sameGame = alive and uptime and GetTime() >= uptime and math.abs(time() - alive) <= SAME_GAME
            if not sameGame then g.changelogDue = true end -- stays until it has been shown
            Heartbeat()
            C_Timer.NewTicker(10, Heartbeat)
        end
        -- after the loading screen, when everything else has been started
        C_Timer.After(6, Run)
    elseif event == "PLAYER_LOGOUT" then
        Heartbeat()
    elseif wantAfterCombat then
        wantAfterCombat = false
        C_Timer.After(2, function()
            local g = Global()
            if g and g.changelogDue then Run() else UBG.ShowChangelog() end
        end)
    end
end)
