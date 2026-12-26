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
    added = {
        {
            enUS = [=[**PvP gear: pieces you have outgrown are greyed out.** A blue armor piece turns grey when you already wear or carry a better epic one for that slot, and a seal turns grey once you have that slot's epic piece. The tooltip names the item you have.]=],
            deDE = [=[**PvP-Ausrüstung: überholte Teile sind ausgegraut.** Ein blaues Rüstungsteil wird grau, wenn du für diesen Platz schon ein besseres episches trägst oder dabeihast, und ein Siegel wird grau, sobald du das epische Teil dieses Platzes hast. Der Tooltip nennt den Gegenstand, den du hast.]=],
            frFR = [=[**Équipement JcJ : les pièces dépassées sont grisées.** Une pièce d'armure bleue devient grise quand vous portez ou avez déjà une meilleure pièce épique pour cet emplacement, et un sceau devient gris dès que vous avez la pièce épique de cet emplacement. L'infobulle indique l'objet que vous avez.]=],
            esES = [=[**Equipo JcJ: las piezas superadas aparecen en gris.** Una pieza de armadura azul se vuelve gris cuando ya llevas o tienes una épica mejor para esa ranura, y un sello se vuelve gris en cuanto tienes la pieza épica de esa ranura. La descripción indica el objeto que tienes.]=],
            esMX = [=[**Equipo JcJ: las piezas superadas aparecen en gris.** Una pieza de armadura azul se vuelve gris cuando ya llevas o tienes una épica mejor para esa ranura, y un sello se vuelve gris en cuanto tienes la pieza épica de esa ranura. La descripción indica el objeto que tienes.]=],
            itIT = [=[**Equipaggiamento PvP: i pezzi superati sono in grigio.** Un pezzo d'armatura blu diventa grigio quando indossi o hai già un pezzo epico migliore per quello slot, e un sigillo diventa grigio appena hai il pezzo epico di quello slot. Il suggerimento indica l'oggetto che hai.]=],
            ptBR = [=[**Equipamento JxJ: peças superadas ficam cinza.** Uma peça de armadura azul fica cinza quando você já usa ou carrega uma épica melhor para aquele espaço, e um selo fica cinza assim que você tem a peça épica daquele espaço. A dica mostra o item que você tem.]=],
            ruRU = [=[**PvP-снаряжение: устаревшие вещи серые.** Синяя вещь становится серой, если у вас уже надета или есть с собой лучшая эпическая вещь для этого слота, а печать — когда у вас уже есть эпическая вещь этого слота. В подсказке указан ваш предмет.]=],
            koKR = [=[**PvP 장비: 이미 넘어선 장비는 회색으로 표시됩니다.** 해당 부위에 더 좋은 영웅 장비를 이미 착용하거나 가지고 있으면 파란 방어구가 회색이 되고, 그 부위의 영웅 장비가 있으면 인장이 회색이 됩니다. 툴팁에 가진 아이템이 나옵니다.]=],
            zhCN = [=[**PvP装备：已被超越的装备显示为灰色。** 若该部位你已穿着或携带更好的史诗装备，蓝色护甲会变灰；拥有该部位的史诗装备后，相应的印记也会变灰。提示中会显示你拥有的物品。]=],
            zhTW = [=[**PvP裝備：已被超越的裝備顯示為灰色。** 若該部位你已穿著或攜帶更好的史詩裝備，藍色護甲會變灰；擁有該部位的史詩裝備後，相應的印記也會變灰。提示中會顯示你擁有的物品。]=],
            caES = [=[**Equipament JcJ: les peces superades surten en gris.** Una peça d'armadura blava es torna grisa quan ja portes o tens una èpica millor per a aquella posició, i un segell es torna gris quan ja tens la peça èpica d'aquella posició. La descripció indica l'objecte que tens.]=],
        },
        {
            enUS = [=[**Enemy rank in the chat post.** Shift + click on an enemy now also posts their PvP rank once it is known, for example "(Rank 8 Knight-Captain)".]=],
            deDE = [=[**Gegnerrang in der Chatnachricht.** Umschalt + Klick auf einen Gegner schreibt jetzt auch seinen PvP-Rang, sobald er bekannt ist, zum Beispiel „(Rank 8 Knight-Captain)“.]=],
            frFR = [=[**Rang de l'ennemi dans le message.** Maj + clic sur un ennemi poste désormais aussi son rang JcJ dès qu'il est connu, par exemple « (Rank 8 Knight-Captain) ».]=],
            esES = [=[**Rango del enemigo en el mensaje.** Mayús + clic en un enemigo ahora también escribe su rango JcJ en cuanto se conoce, por ejemplo «(Rank 8 Knight-Captain)».]=],
            esMX = [=[**Rango del enemigo en el mensaje.** Mayús + clic en un enemigo ahora también escribe su rango JcJ en cuanto se conoce, por ejemplo «(Rank 8 Knight-Captain)».]=],
            itIT = [=[**Grado del nemico nel messaggio.** Maiusc + clic su un nemico ora scrive anche il suo grado PvP appena è noto, per esempio «(Rank 8 Knight-Captain)».]=],
            ptBR = [=[**Patente do inimigo na mensagem.** Shift + clique num inimigo agora também escreve a patente JxJ dele assim que é conhecida, por exemplo "(Rank 8 Knight-Captain)".]=],
            ruRU = [=[**Звание врага в сообщении.** Shift + щелчок по врагу теперь пишет и его PvP-звание, как только оно известно, например «(Rank 8 Knight-Captain)».]=],
            koKR = [=[**채팅 메시지에 적 계급 표시.** 적을 Shift + 클릭하면 계급을 알게 된 뒤부터 PvP 계급도 함께 올립니다. 예: "(Rank 8 Knight-Captain)".]=],
            zhCN = [=[**聊天消息中显示敌人军衔。** Shift + 点击敌人时，一旦知道其PvP军衔也会一并发送，例如“(Rank 8 Knight-Captain)”。]=],
            zhTW = [=[**聊天訊息中顯示敵人軍階。** Shift + 點擊敵人時，一旦知道其PvP軍階也會一併發送，例如「(Rank 8 Knight-Captain)」。]=],
            caES = [=[**Rang de l'enemic al missatge.** Maj + clic en un enemic ara també escriu el seu rang JcJ quan se sap, per exemple «(Rank 8 Knight-Captain)».]=],
        },
    },
    changed = {
        {
            enUS = [=[**Enemy frames in groups of 5.** Like the raid frames, the enemies are shown in groups of 5, one column per group. The window gets wider for each group, and the corner grip still scales it.]=],
            deDE = [=[**Gegnerrahmen in Fünfergruppen.** Wie bei den Schlachtzugsrahmen werden die Gegner in Gruppen zu 5 gezeigt, eine Spalte pro Gruppe. Das Fenster wird pro Gruppe breiter, und der Eckgriff skaliert es weiterhin.]=],
            frFR = [=[**Cadres ennemis par groupes de 5.** Comme les cadres de raid, les ennemis sont affichés par groupes de 5, une colonne par groupe. La fenêtre s'élargit pour chaque groupe et la poignée du coin la redimensionne toujours.]=],
            esES = [=[**Marcos enemigos en grupos de 5.** Como los marcos de banda, los enemigos se muestran en grupos de 5, una columna por grupo. La ventana se ensancha con cada grupo y la esquina sigue cambiando su tamaño.]=],
            esMX = [=[**Marcos enemigos en grupos de 5.** Como los marcos de banda, los enemigos se muestran en grupos de 5, una columna por grupo. La ventana se ensancha con cada grupo y la esquina sigue cambiando su tamaño.]=],
            itIT = [=[**Riquadri nemici in gruppi da 5.** Come i riquadri dell'incursione, i nemici sono mostrati in gruppi da 5, una colonna per gruppo. La finestra si allarga per ogni gruppo e l'angolo continua a ridimensionarla.]=],
            ptBR = [=[**Quadros inimigos em grupos de 5.** Como os quadros de raide, os inimigos aparecem em grupos de 5, uma coluna por grupo. A janela fica mais larga a cada grupo e o canto continua redimensionando-a.]=],
            ruRU = [=[**Рамки врагов группами по 5.** Как рамки рейда, враги показаны группами по 5, по столбцу на группу. Окно расширяется с каждой группой, а уголок по-прежнему меняет его размер.]=],
            koKR = [=[**적 프레임을 5명씩 그룹으로.** 공격대 프레임처럼 적을 5명씩 그룹으로, 그룹마다 한 열로 보여 줍니다. 그룹이 늘 때마다 창이 넓어지며, 모서리로 크기를 계속 조절할 수 있습니다.]=],
            zhCN = [=[**敌方框体按5人分组。** 和团队框体一样，敌人按5人一组显示，每组一列。每多一组窗口就更宽，仍可用角落调整大小。]=],
            zhTW = [=[**敵方框架按5人分組。** 和團隊框架一樣，敵人按5人一組顯示，每組一列。每多一組視窗就更寬，仍可用角落調整大小。]=],
            caES = [=[**Marcs enemics en grups de 5.** Com els marcs de banda, els enemics es mostren en grups de 5, una columna per grup. La finestra s'eixampla amb cada grup i la cantonada encara en canvia la mida.]=],
        },
    },
    fixed = {
        {
            enUS = [=[**Enemy frames stay empty after the match started.** Showing the window with an empty list now asks the game for the scoreboard again (with both teams), and keeps asking every few seconds until the enemies appear.]=],
            deDE = [=[**Gegnerrahmen bleiben nach Spielbeginn leer.** Wird das Fenster mit leerer Liste gezeigt, fragt das Addon den Punktestand jetzt erneut beim Spiel ab (mit beiden Teams) und wiederholt das alle paar Sekunden, bis die Gegner erscheinen.]=],
            frFR = [=[**Les cadres ennemis restent vides après le début du match.** Afficher la fenêtre avec une liste vide redemande désormais le tableau des scores au jeu (avec les deux équipes), puis toutes les quelques secondes jusqu'à ce que les ennemis apparaissent.]=],
            esES = [=[**Los marcos enemigos quedan vacíos tras empezar la partida.** Mostrar la ventana con la lista vacía vuelve a pedir el marcador al juego (con ambos equipos) y lo repite cada pocos segundos hasta que aparecen los enemigos.]=],
            esMX = [=[**Los marcos enemigos quedan vacíos tras empezar la partida.** Mostrar la ventana con la lista vacía vuelve a pedir el marcador al juego (con ambos equipos) y lo repite cada pocos segundos hasta que aparecen los enemigos.]=],
            itIT = [=[**I riquadri nemici restano vuoti dopo l'inizio della partita.** Mostrare la finestra con l'elenco vuoto ora richiede di nuovo il punteggio al gioco (con entrambe le squadre) e lo ripete ogni pochi secondi finché i nemici non compaiono.]=],
            ptBR = [=[**Os quadros inimigos ficam vazios depois do início da partida.** Mostrar a janela com a lista vazia agora pede o placar ao jogo de novo (com as duas equipes) e repete a cada poucos segundos até os inimigos aparecerem.]=],
            ruRU = [=[**Рамки врагов остаются пустыми после начала матча.** Если окно открыто с пустым списком, аддон снова запрашивает у игры таблицу счёта (для обеих команд) и повторяет это каждые несколько секунд, пока враги не появятся.]=],
            koKR = [=[**경기 시작 후 적 프레임이 비어 있음.** 목록이 빈 채로 창을 열면 이제 게임에 점수판을 다시 요청하고(양 팀 모두), 적이 나타날 때까지 몇 초마다 다시 요청합니다.]=],
            zhCN = [=[**比赛开始后敌方框体为空。** 列表为空时打开窗口，现在会重新向游戏请求计分板（双方队伍），并每隔几秒再请求一次，直到敌人出现。]=],
            zhTW = [=[**比賽開始後敵方框架為空。** 列表為空時打開視窗，現在會重新向遊戲請求計分板（雙方隊伍），並每隔幾秒再請求一次，直到敵人出現。]=],
            caES = [=[**Els marcs enemics queden buits després de començar la partida.** Mostrar la finestra amb la llista buida ara torna a demanar el marcador al joc (amb tots dos equips) i ho repeteix cada pocs segons fins que apareixen els enemics.]=],
        },
        {
            enUS = [=[**Healer mark in combat.** Marking an enemy as a healer with Alt + click during a fight now changes the Shift + click post right away (it used to say "is HEALER" only after the fight).]=],
            deDE = [=[**Heilermarkierung im Kampf.** Markierst du einen Gegner mitten im Kampf per Alt + Klick als Heiler, ändert sich die Umschalt + Klick-Nachricht jetzt sofort (bisher stand „is HEALER“ erst nach dem Kampf darin).]=],
            frFR = [=[**Marque de soigneur en combat.** Marquer un ennemi comme soigneur avec Alt + clic pendant un combat change désormais tout de suite le message de Maj + clic (avant, « is HEALER » n'apparaissait qu'après le combat).]=],
            esES = [=[**Marca de sanador en combate.** Marcar a un enemigo como sanador con Alt + clic durante un combate ahora cambia al instante el mensaje de Mayús + clic (antes «is HEALER» solo aparecía tras el combate).]=],
            esMX = [=[**Marca de sanador en combate.** Marcar a un enemigo como sanador con Alt + clic durante un combate ahora cambia al instante el mensaje de Mayús + clic (antes «is HEALER» solo aparecía tras el combate).]=],
            itIT = [=[**Segno di guaritore in combattimento.** Segnare un nemico come guaritore con Alt + clic durante un combattimento ora cambia subito il messaggio di Maiusc + clic (prima «is HEALER» compariva solo dopo il combattimento).]=],
            ptBR = [=[**Marca de curador em combate.** Marcar um inimigo como curador com Alt + clique durante uma luta agora muda na hora a mensagem do Shift + clique (antes "is HEALER" só aparecia depois da luta).]=],
            ruRU = [=[**Метка лекаря в бою.** Если отметить врага как лекаря через Alt + щелчок во время боя, сообщение по Shift + щелчку теперь меняется сразу (раньше «is HEALER» появлялось только после боя).]=],
            koKR = [=[**전투 중 치유사 표시.** 전투 중 Alt + 클릭으로 적을 치유사로 표시하면 이제 Shift + 클릭 메시지가 바로 바뀝니다(전에는 전투가 끝난 뒤에야 "is HEALER"가 붙었습니다).]=],
            zhCN = [=[**战斗中的治疗标记。** 战斗中用 Alt + 点击把敌人标记为治疗后，Shift + 点击的消息现在会立即改变（以前要到战斗结束后才会带上“is HEALER”）。]=],
            zhTW = [=[**戰鬥中的治療標記。** 戰鬥中用 Alt + 點擊把敵人標記為治療後，Shift + 點擊的訊息現在會立即改變（以前要到戰鬥結束後才會帶上「is HEALER」）。]=],
            caES = [=[**Marca de sanador en combat.** Marcar un enemic com a sanador amb Alt + clic durant un combat ara canvia de seguida el missatge de Maj + clic (abans «is HEALER» només sortia després del combat).]=],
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
