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
    changed = {
        {
            enUS = [=[**Same score icons in every battleground.** Warsong Gulch, Arathi Basin and Darkspear Islands now show the score with the same Alliance and Horde crests (Alterac Valley has no score in the panel).]=],
            deDE = [=[**Gleiche Punktestand-Symbole in jedem Schlachtfeld.** Kriegshymnenschlucht, Arathibecken und Dunkelspeerinseln zeigen den Punktestand jetzt mit denselben Wappen der Allianz und der Horde (das Alteractal hat keinen Punktestand im Fenster).]=],
            frFR = [=[**Mêmes icônes de score dans chaque champ de bataille.** Le goulet des Chanteguerres, le bassin d'Arathi et les îles Sombrelance affichent désormais le score avec les mêmes blasons de l'Alliance et de la Horde (la vallée d'Alterac n'a pas de score dans le panneau).]=],
            esES = [=[**Los mismos iconos de marcador en todos los campos de batalla.** La Garganta Grito de Guerra, la Cuenca de Arathi y las Islas Lanza Negra muestran ahora el marcador con los mismos emblemas de la Alianza y la Horda (el Valle de Alterac no tiene marcador en el panel).]=],
            esMX = [=[**Los mismos iconos de marcador en todos los campos de batalla.** La Garganta Grito de Guerra, la Cuenca de Arathi y las Islas Lanza Negra muestran ahora el marcador con los mismos emblemas de la Alianza y la Horda (el Valle de Alterac no tiene marcador en el panel).]=],
            itIT = [=[**Le stesse icone del punteggio in ogni campo di battaglia.** Forra dei Cantaguerra, Bacino d'Arathi e Isole Lanciascura ora mostrano il punteggio con gli stessi stemmi dell'Alleanza e dell'Orda (la Valle d'Alterac non ha punteggio nel pannello).]=],
            ptBR = [=[**Os mesmos ícones de placar em todos os campos de batalha.** Ravina Brado Guerreiro, Bacia Arathi e Ilhas Lançanegra agora mostram o placar com os mesmos brasões da Aliança e da Horda (o Vale Alterac não tem placar no painel).]=],
            ruRU = [=[**Одинаковые значки счёта на всех полях боя.** Ущелье Песни Войны, Низина Арати и Острова Черного Копья теперь показывают счёт с одинаковыми гербами Альянса и Орды (у Альтеракской долины нет счёта в панели).]=],
            koKR = [=[**모든 전장에서 같은 점수 아이콘.** 전쟁노래 협곡, 아라시 분지, 검은창 섬이 이제 같은 얼라이언스와 호드 문장으로 점수를 표시합니다(알터랙 계곡은 패널에 점수가 없습니다).]=],
            zhCN = [=[**所有战场使用相同的比分图标。** 战歌峡谷、阿拉希盆地和暗矛群岛现在都用同样的联盟和部落徽记显示比分（奥特兰克山谷在面板中没有比分）。]=],
            zhTW = [=[**所有戰場使用相同的比分圖示。** 戰歌峽谷、阿拉希盆地和暗矛群島現在都用同樣的聯盟和部落徽記顯示比分（奧特蘭克山谷在面板中沒有比分）。]=],
            caES = [=[**Les mateixes icones de marcador a tots els camps de batalla.** La Gorja Crit de Guerra, la Conca d'Arathi i les Illes Llança Negra ara mostren el marcador amb els mateixos emblemes de l'Aliança i l'Horda (la Vall d'Alterac no té marcador al tauler).]=],
        },
    },
    fixed = {
        {
            enUS = [=[**Exact rank points in the match summary.** The summary now shows the real amounts instead of an estimate: 100 for a win and 25 for a loss, 150 and 35 on the weekend battleground (Call to Arms), none in Alterac Valley.]=],
            deDE = [=[**Genaue Rangpunkte in der Spielzusammenfassung.** Die Zusammenfassung zeigt jetzt die echten Werte statt einer Schätzung: 100 für einen Sieg und 25 für eine Niederlage, 150 und 35 beim Wochenend-Schlachtfeld (Ruf zu den Waffen), keine im Alteractal.]=],
            frFR = [=[**Points de rang exacts dans le résumé du match.** Le résumé indique désormais les vraies valeurs au lieu d'une estimation : 100 pour une victoire et 25 pour une défaite, 150 et 35 pour le champ de bataille du week-end (Appel aux armes), aucun dans la vallée d'Alterac.]=],
            esES = [=[**Puntos de rango exactos en el resumen de la partida.** El resumen muestra ahora las cantidades reales en vez de una estimación: 100 por victoria y 25 por derrota, 150 y 35 en el campo de batalla del fin de semana (Llamada a las armas), ninguno en el Valle de Alterac.]=],
            esMX = [=[**Puntos de rango exactos en el resumen de la partida.** El resumen muestra ahora las cantidades reales en vez de una estimación: 100 por victoria y 25 por derrota, 150 y 35 en el campo de batalla del fin de semana (Llamada a las armas), ninguno en el Valle de Alterac.]=],
            itIT = [=[**Punti grado esatti nel riepilogo della partita.** Il riepilogo ora mostra i valori reali invece di una stima: 100 per una vittoria e 25 per una sconfitta, 150 e 35 nel campo di battaglia del fine settimana (Chiamata alle armi), nessuno nella Valle d'Alterac.]=],
            ptBR = [=[**Pontos de patente exatos no resumo da partida.** O resumo agora mostra os valores reais em vez de uma estimativa: 100 por vitória e 25 por derrota, 150 e 35 no campo de batalha do fim de semana (Chamado às Armas), nenhum no Vale Alterac.]=],
            ruRU = [=[**Точные очки звания в итогах матча.** Итоги теперь показывают настоящие значения, а не оценку: 100 за победу и 25 за поражение, 150 и 35 на поле боя выходных (Призыв к оружию), в Альтеракской долине — ничего.]=],
            koKR = [=[**경기 요약의 정확한 계급 점수.** 요약에 이제 추정치 대신 실제 값이 표시됩니다: 승리 100, 패배 25, 주말 전장(전투의 부름)에서는 150과 35, 알터랙 계곡은 없음.]=],
            zhCN = [=[**比赛总结中准确的军衔点数。** 总结现在显示实际数值而不是估计值：胜利 100，失败 25；周末战场（战斗的召唤）为 150 和 35；奥特兰克山谷没有。]=],
            zhTW = [=[**比賽總結中準確的軍階點數。** 總結現在顯示實際數值而不是估計值：勝利 100，失敗 25；週末戰場（戰鬥的召喚）為 150 和 35；奧特蘭克山谷沒有。]=],
            caES = [=[**Punts de rang exactes al resum de la partida.** El resum ara mostra els valors reals en lloc d'una estimació: 100 per victòria i 25 per derrota, 150 i 35 al camp de batalla del cap de setmana (Crida a les armes), cap a la Vall d'Alterac.]=],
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
