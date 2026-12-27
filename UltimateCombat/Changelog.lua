-- Ultimate Combat - "What's new" window
-- Shows the changelog of the latest version of Ultimate Combat and of the class
-- addon (Ultimate Warrior, Ultimate Rogue) in the look of the settings window.
--
--  * It opens by itself the first time you log in with a character after starting
--    the game (not when you switch characters or reload the interface; see the
--    heartbeat at the end of this file).
--  * "Do not show again until the next update" keeps it away until the version of
--    Ultimate Combat or of the class addon changes. Closing it without that box
--    only brings it back the next time the game is started.
--  * The settings have a button to open it at any time.
--
-- A class addon brings its own notes with UC:RegisterClass(token, { changelog = {...} }).
-- The notes have the lists added / changed / fixed, one entry per change
-- (**bold** and `code` are understood). An entry is a table with one text per language
-- code (enUS, deDE, frFR, esES, esMX, itIT, ptBR, ruRU, koKR, zhCN, zhTW, caES).

local _, UC = ...

-- Every entry is a table with the text in each language (enUS is the fallback): a
-- release's notes are written in all 12 languages.
UC.CHANGELOG = {
    added = {},
    changed = {},
    fixed = {
        {
            enUS = [=[**Nameplates: less load in big pulls.** The icons on the enemy nameplates are no longer all lined up at the same moment. The work is spread over several frames, which should reduce FPS drops in dungeons. Nothing changes in how the nameplates look.]=],
            deDE = [=[**Namensplaketten: weniger Last bei großen Pulls.** Die Symbole an den gegnerischen Namensplaketten werden nicht mehr alle im selben Moment angeordnet. Die Arbeit verteilt sich auf mehrere Bilder, was FPS-Einbrüche in Dungeons verringern sollte. Am Aussehen der Namensplaketten ändert sich nichts.]=],
            frFR = [=[**Barres de nom : moins de charge lors des gros pulls.** Les icônes des barres de nom ennemies ne sont plus toutes alignées au même moment. Le travail est réparti sur plusieurs images, ce qui devrait réduire les chutes de FPS en donjon. L’apparence des barres de nom ne change pas.]=],
            esES = [=[**Placas de nombre: menos carga en los pulls grandes.** Los iconos de las placas de nombre enemigas ya no se alinean todos en el mismo momento. El trabajo se reparte entre varios fotogramas, lo que debería reducir las caídas de FPS en las mazmorras. El aspecto de las placas de nombre no cambia.]=],
            esMX = [=[**Placas de nombre: menos carga en los pulls grandes.** Los íconos de las placas de nombre enemigas ya no se alinean todos en el mismo momento. El trabajo se reparte entre varios cuadros, lo que debería reducir las caídas de FPS en los calabozos. El aspecto de las placas de nombre no cambia.]=],
            itIT = [=[**Barre dei nomi: meno carico nei pull numerosi.** Le icone sulle barre dei nomi nemiche non vengono più allineate tutte nello stesso momento. Il lavoro è distribuito su più fotogrammi, il che dovrebbe ridurre i cali di FPS nelle spedizioni. L'aspetto delle barre dei nomi non cambia.]=],
            ptBR = [=[**Placas de nome: menos carga em pulls grandes.** Os ícones das placas de nome inimigas não são mais alinhados todos no mesmo momento. O trabalho é dividido entre vários quadros, o que deve reduzir as quedas de FPS nas masmorras. A aparência das placas de nome não muda.]=],
            ruRU = [=[**Таблички с именами: меньше нагрузки в больших пулах.** Значки на табличках противников больше не выравниваются все одновременно. Работа распределяется на несколько кадров, что должно уменьшить падения FPS в подземельях. Внешний вид табличек не меняется.]=],
            koKR = [=[**이름표: 대규모 전투에서 부하 감소.** 적 이름표의 아이콘을 더 이상 한순간에 모두 정렬하지 않습니다. 작업을 여러 프레임에 나누어 처리하므로 던전에서 FPS 저하가 줄어들 것입니다. 이름표의 모양은 바뀌지 않습니다.]=],
            zhCN = [=[**姓名板：大规模拉怪时负担更小。** 敌方姓名板上的图标不再全部在同一时刻排列。这项工作会分摊到多个画面帧中，应能减少地下城中的掉帧。姓名板的外观没有变化。]=],
            zhTW = [=[**名條：大量拉怪時負擔更小。** 敵方名條上的圖示不再全部在同一時刻排列。這項工作會分攤到多個畫面幀中，應能減少地城中的掉幀。名條的外觀沒有變化。]=],
            caES = [=[**Plaques de nom: menys càrrega en els pulls grans.** Les icones de les plaques de nom enemigues ja no s’alineen totes en el mateix moment. La feina es reparteix entre diversos fotogrames, cosa que hauria de reduir les caigudes de FPS a les masmorres. L’aspecte de les plaques de nom no canvia.]=],
        },
        {
            enUS = [=[**Racials and class addons: less work in the background.** Your buffs are now read once and shared, instead of being searched again for every icon many times a second.]=],
            deDE = [=[**Völkerfähigkeiten und Klassen-Addons: weniger Arbeit im Hintergrund.** Deine Stärkungszauber werden jetzt einmal gelesen und gemeinsam genutzt, statt für jedes Symbol viele Male pro Sekunde neu durchsucht zu werden.]=],
            frFR = [=[**Raciaux et addons de classe : moins de travail en arrière-plan.** Vos améliorations sont maintenant lues une seule fois et partagées, au lieu d’être parcourues à nouveau pour chaque icône de nombreuses fois par seconde.]=],
            esES = [=[**Raciales y addons de clase: menos trabajo en segundo plano.** Tus beneficios ahora se leen una vez y se comparten, en lugar de buscarse de nuevo para cada icono muchas veces por segundo.]=],
            esMX = [=[**Raciales y addons de clase: menos trabajo en segundo plano.** Tus beneficios ahora se leen una vez y se comparten, en lugar de buscarse de nuevo para cada ícono muchas veces por segundo.]=],
            itIT = [=[**Razziali e addon di classe: meno lavoro in background.** I tuoi benefici ora vengono letti una volta e condivisi, invece di essere cercati di nuovo per ogni icona molte volte al secondo.]=],
            ptBR = [=[**Raciais e addons de classe: menos trabalho em segundo plano.** Seus bônus agora são lidos uma vez e compartilhados, em vez de serem procurados de novo para cada ícone muitas vezes por segundo.]=],
            ruRU = [=[**Расовые способности и аддоны классов: меньше работы в фоне.** Ваши положительные эффекты теперь считываются один раз и используются совместно, а не ищутся заново для каждого значка много раз в секунду.]=],
            koKR = [=[**종족 특성과 직업 애드온: 백그라운드 작업 감소.** 이제 강화 효과를 한 번 읽어 함께 사용하며, 아이콘마다 초당 여러 번 다시 찾지 않습니다.]=],
            zhCN = [=[**种族天赋和职业插件：后台工作更少。** 你的增益效果现在只读取一次并共享使用，不再为每个图标每秒重复查找多次。]=],
            zhTW = [=[**種族天賦和職業插件：背景工作更少。** 你的增益效果現在只讀取一次並共用，不再為每個圖示每秒重複查找多次。]=],
            caES = [=[**Racials i addons de classe: menys feina en segon pla.** Els teus beneficis ara es llegeixen una vegada i es comparteixen, en lloc de tornar-se a buscar per a cada icona moltes vegades per segon.]=],
        },
        {
            enUS = [=[**Combat text: bouncing crits are lighter on the game.** The text is now scaled, instead of being drawn in a new font size every frame.]=],
            deDE = [=[**Kampftext: hüpfende kritische Treffer belasten das Spiel weniger.** Der Text wird jetzt skaliert, statt in jedem Bild in einer neuen Schriftgröße gezeichnet zu werden.]=],
            frFR = [=[**Texte de combat : les coups critiques qui rebondissent sollicitent moins le jeu.** Le texte est maintenant mis à l’échelle, au lieu d’être dessiné dans une nouvelle taille de police à chaque image.]=],
            esES = [=[**Texto de combate: los golpes críticos que rebotan cargan menos el juego.** El texto ahora se escala, en lugar de dibujarse con un nuevo tamaño de fuente en cada fotograma.]=],
            esMX = [=[**Texto de combate: los golpes críticos que rebotan cargan menos el juego.** El texto ahora se escala, en lugar de dibujarse con un nuevo tamaño de fuente en cada cuadro.]=],
            itIT = [=[**Testo di combattimento: i colpi critici che rimbalzano pesano meno sul gioco.** Il testo ora viene ridimensionato, invece di essere disegnato con una nuova dimensione del carattere a ogni fotogramma.]=],
            ptBR = [=[**Texto de combate: os acertos críticos que saltam pesam menos no jogo.** O texto agora é redimensionado, em vez de ser desenhado com um novo tamanho de fonte a cada quadro.]=],
            ruRU = [=[**Текст боя: подпрыгивающие критические удары меньше нагружают игру.** Текст теперь масштабируется, а не рисуется новым размером шрифта в каждом кадре.]=],
            koKR = [=[**전투 문자: 튀어 오르는 치명타의 부하 감소.** 이제 프레임마다 새 글꼴 크기로 그리지 않고 텍스트의 배율을 조절합니다.]=],
            zhCN = [=[**战斗文字：弹跳的暴击对游戏的负担更小。** 文字现在采用缩放，不再每一帧都以新的字号重新绘制。]=],
            zhTW = [=[**戰鬥文字：彈跳的致命一擊對遊戲的負擔更小。** 文字現在採用縮放，不再每一幀都以新的字型大小重新繪製。]=],
            caES = [=[**Text de combat: els cops crítics que reboten carreguen menys el joc.** El text ara s’escala, en lloc de dibuixar-se amb una mida de lletra nova a cada fotograma.]=],
        },
    },
}

-- The text of an entry in the language in use (a plain string is shown as it is).
local function Text(item)
    if type(item) == "table" then return item[UC.language] or item.enUS or "" end
    return tostring(item)
end

local function Format(text)
    text = text:gsub("%*%*(.-)%*%*", "|cffffd100%1|r")
    text = text:gsub("`(.-)`", "|cff9fd3ff%1|r")
    return text
end

-- The addons whose notes are shown: Ultimate Combat, and the class addon in use.
local function Entries()
    local list = { { id = "UltimateCombat", title = "Ultimate Combat", version = UC.version,
                     color = "e6cc80", data = UC.CHANGELOG } }
    local c = UC.class
    if c and not c.generic and type(c.changelog) == "table" then
        list[#list + 1] = { id = c.addon or c.title, title = c.title or c.addon, version = c.version or "?",
                            color = c.color or "ffffff", data = c.changelog }
    end
    return list
end

local function Hidden()
    local g = UC.global
    if not g then return {} end
    g.changelogHidden = g.changelogHidden or {}
    return g.changelogHidden
end

local win

local function Create()
    local Art = UC.Art
    if not Art then UC:Print("Changelog: the settings artwork is not available."); return end
    local L = UC.L
    win = Art.ArtFrame(UIParent, "Frame", 12)
    _G.UltimateCombatChangelog = win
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
    logo.tex:SetTexture(UC.MEDIA .. "Logo")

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
    local off, on = Parts(UC.MEDIA .. "ToggleOff", 1), Parts(UC.MEDIA .. "ToggleOn", 3)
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

    win:SetScript("OnHide", function(self)
        -- the box decides: ticked = these versions stay hidden, not ticked = they come
        -- back at the next start of the game
        local hidden = Hidden()
        for _, e in ipairs(self.entries or {}) do
            hidden[e.id] = self.box:GetChecked() and e.version or nil
        end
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
    if not win or not win.entries then return end
    local L = UC.L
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
    local any = false
    for _, e in ipairs(win.entries) do
        local d = e.data
        if y > 4 then y = y + 10 end
        Put(String("GameFontNormalLarge"), 2, 6, string.format("|cff%s%s|r  |cffffffff%s|r", e.color, e.title, e.version))
        local shown = false
        for _, sec in ipairs({ { "added", L.CL_ADDED }, { "changed", L.CL_CHANGED }, { "fixed", L.CL_FIXED } }) do
            local items = d[sec[1]]
            if type(items) == "table" and #items > 0 then
                shown, any = true, true
                Put(String("GameFontNormal"), 2, 4, sec[2])
                for _, text in ipairs(items) do
                    Put(String("GameFontHighlight"), 8, 6, "- " .. Format(Text(text)))
                end
                y = y + 4
            end
        end
        if not shown then Put(String("GameFontDisable"), 2, 4, L.CL_NONE) end
    end
    for i = win.usedStrings + 1, #win.strings do win.strings[i]:Hide() end
    win.child:SetHeight(y + 8)
end

local function Show()
    if InCombatLockdown() or UC.Clean(UnitAffectingCombat("player")) then
        UC:Print(UC.L.SETTINGS_NOT_IN_COMBAT)
        return
    end
    if not win then Create() end
    if not win then return end
    local L = UC.L
    win.entries = Entries()
    win.title:SetText("Ultimate Combat - " .. L.CL_TITLE)
    win.box.label:SetText(L.CL_HIDE)
    win.closeBtn:SetText(L.CL_CLOSE)
    -- the box shows whether all of these versions are already hidden
    local hidden, all = Hidden(), true
    for _, e in ipairs(win.entries) do
        if hidden[e.id] ~= e.version then all = false end
    end
    win.box:SetChecked(all)
    win.scroll:SetVerticalScroll(0)
    win:Show()
    Layout()
    -- right after login the game can measure text as 0 wide for one frame
    C_Timer.After(0, function() if win:IsShown() then Layout() end end)
end

local decision = "login not seen yet"
-- /uc changelog info: what the automatic opening decided at this login
function UC.ChangelogInfo()
    local g = Global() or {}
    UC:Print("Changelog: " .. decision .. "; due: " .. tostring(g.changelogDue and true or false))
end

-- Errors are shown in the chat (instead of nothing happening).
function UC.ShowChangelog()
    local ok, err = pcall(Show)
    if not ok then UC:Print("Changelog: " .. tostring(err)) end
end

---------------------------------------------------------------------------
-- It opens by itself on the first login after the game was started
---------------------------------------------------------------------------
-- The game gives an addon no way to see that the game was started anew (GetTime is the
-- uptime of the computer, and everything resets on a reload or character change). So a
-- heartbeat is saved every few seconds: a login right after the last heartbeat is the
-- same game (another character, a reload), a login after a longer pause - or after the
-- computer was restarted - is a new start of the game.
local SAME_GAME = 45 -- seconds

local function Global() return UC.global or _G.UltimateCombatDB end

local function Heartbeat()
    local g = Global()
    if not g then return end
    g.changelogAlive = time()
    g.changelogUptime = GetTime()
end

local waiting = false
local function TryAuto()
    local g = Global()
    if not g or not g.changelogDue or not UC.class then return end
    -- nothing to show when every version has been hidden with the box
    local hidden, pending = Hidden(), false
    for _, e in ipairs(Entries()) do
        if hidden[e.id] ~= e.version then pending = true end
    end
    if not pending then g.changelogDue = nil; return end
    if InCombatLockdown() or UC.Clean(UnitAffectingCombat("player")) then
        waiting = true
        return
    end
    g.changelogDue = nil
    UC.ShowChangelog()
end

local function Run()
    local ok, err = pcall(TryAuto)
    if not ok then UC:Print("Changelog: " .. tostring(err)) end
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
            decision = string.format("%s (%s since the last heartbeat, limit %ds; uptime %s)",
                sameGame and "same game" or "new start of the game",
                alive and (math.floor(time() - alive) .. "s") or "no heartbeat", SAME_GAME,
                (uptime and GetTime() >= uptime) and "continues" or "went back/unknown")
            Heartbeat()
            C_Timer.NewTicker(10, Heartbeat)
        end
        -- after the loading screen, when everything else has been started
        C_Timer.After(6, Run)
    elseif event == "PLAYER_LOGOUT" then
        Heartbeat()
    elseif waiting then
        waiting = false
        C_Timer.After(2, Run)
    end
end)
