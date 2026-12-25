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
            enUS = [=[**Enemy frames: the window could stay empty or stop updating** in a battleground when the game hid a player's rank information. The enemy list now loads anyway, and if a reading fails, the last list stays on screen.]=],
            deDE = [=[**Gegnerrahmen: Das Fenster konnte leer bleiben oder nicht mehr aktualisiert werden**, wenn das Spiel in einem Schlachtfeld die Ranginformationen eines Spielers verbarg. Die Gegnerliste wird jetzt trotzdem geladen, und wenn ein Lesevorgang fehlschlägt, bleibt die letzte Liste sichtbar.]=],
            frFR = [=[**Cadres ennemis : la fenêtre pouvait rester vide ou ne plus se mettre à jour** dans un champ de bataille quand le jeu masquait les informations de rang d'un joueur. La liste des ennemis se charge maintenant quand même, et si une lecture échoue, la dernière liste reste affichée.]=],
            esES = [=[**Marcos enemigos: la ventana podía quedarse vacía o dejar de actualizarse** en un campo de batalla cuando el juego ocultaba los datos de rango de un jugador. Ahora la lista de enemigos se carga de todos modos, y si falla una lectura, la última lista sigue visible.]=],
            esMX = [=[**Marcos enemigos: la ventana podía quedarse vacía o dejar de actualizarse** en un campo de batalla cuando el juego ocultaba los datos de rango de un jugador. Ahora la lista de enemigos se carga de todos modos, y si falla una lectura, la última lista sigue visible.]=],
            itIT = [=[**Riquadri nemici: la finestra poteva restare vuota o smettere di aggiornarsi** in un campo di battaglia quando il gioco nascondeva le informazioni sul grado di un giocatore. Ora l'elenco dei nemici viene caricato comunque e, se una lettura fallisce, l'ultimo elenco resta visibile.]=],
            ptBR = [=[**Quadros inimigos: a janela podia ficar vazia ou parar de atualizar** num campo de batalha quando o jogo ocultava as informações de patente de um jogador. Agora a lista de inimigos é carregada mesmo assim e, se uma leitura falhar, a última lista continua visível.]=],
            ruRU = [=[**Рамки врагов: окно могло оставаться пустым или переставать обновляться** на поле боя, когда игра скрывала сведения о звании игрока. Теперь список врагов загружается в любом случае, а если прочитать данные не удалось, на экране остаётся последний список.]=],
            koKR = [=[**적 프레임: 전장에서 게임이 플레이어의 계급 정보를 숨기면 창이 비어 있거나 갱신이 멈출 수 있었습니다.** 이제 그래도 적 목록을 불러오며, 읽기에 실패하면 마지막 목록이 화면에 남습니다.]=],
            zhCN = [=[**敌方框体：在战场中，当游戏隐藏某个玩家的军衔信息时，窗口可能一直为空或停止更新。** 现在敌人列表仍会正常加载；如果读取失败，会保留上一次的列表。]=],
            zhTW = [=[**敵方框架：在戰場中，當遊戲隱藏某個玩家的軍階資訊時，視窗可能一直為空或停止更新。** 現在敵人列表仍會正常載入；如果讀取失敗，會保留上一次的列表。]=],
            caES = [=[**Marcs enemics: la finestra podia quedar buida o deixar d'actualitzar-se** en un camp de batalla quan el joc amagava la informació de rang d'un jugador. Ara la llista d'enemics es carrega igualment i, si falla una lectura, l'última llista continua visible.]=],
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
