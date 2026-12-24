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
            enUS = [=[**Enemy frames.** A new button at the top of the map panel opens a window next to it with the other team as boxes like the raid frames: class colours, health when the game shows it, greyed out when they are out of sight, and your current target framed in white.]=],
            deDE = [=[**Gegnerrahmen.** Ein neuer Knopf oben im Kartenfenster öffnet daneben ein Fenster mit dem anderen Team als Kästchen wie bei den Schlachtzugsrahmen: Klassenfarben, Gesundheit, wenn das Spiel sie zeigt, ausgegraut, wenn sie außer Sicht sind, und dein aktuelles Ziel weiß umrahmt.]=],
            frFR = [=[**Cadres ennemis.** Un nouveau bouton en haut du panneau de la carte ouvre à côté une fenêtre avec l'autre équipe en cases comme les cadres de raid : couleurs de classe, vie quand le jeu l'affiche, grisés quand ils sont hors de vue, et votre cible actuelle encadrée de blanc.]=],
            esES = [=[**Marcos enemigos.** Un nuevo botón arriba del panel del mapa abre a su lado una ventana con el otro equipo en casillas como los marcos de banda: colores de clase, salud cuando el juego la muestra, en gris cuando están fuera de vista, y tu objetivo actual con un marco blanco.]=],
            esMX = [=[**Marcos enemigos.** Un nuevo botón arriba del panel del mapa abre a su lado una ventana con el otro equipo en casillas como los marcos de banda: colores de clase, salud cuando el juego la muestra, en gris cuando están fuera de vista, y tu objetivo actual con un marco blanco.]=],
            itIT = [=[**Riquadri nemici.** Un nuovo pulsante in cima al pannello della mappa apre accanto una finestra con l'altra squadra in riquadri come quelli dell'incursione: colori di classe, salute quando il gioco la mostra, in grigio quando sono fuori vista, e il tuo bersaglio attuale con un bordo bianco.]=],
            ptBR = [=[**Quadros inimigos.** Um novo botão no topo do painel do mapa abre ao lado uma janela com a outra equipe em caixas como os quadros de raide: cores de classe, vida quando o jogo mostra, acinzentados quando estão fora de vista, e seu alvo atual com uma borda branca.]=],
            ruRU = [=[**Рамки врагов.** Новая кнопка вверху панели карты открывает рядом окно с другой командой в виде ячеек, как рамки рейда: цвета классов, здоровье, когда игра его показывает, серые, когда враги вне поля зрения, а ваша текущая цель обведена белым.]=],
            koKR = [=[**적 프레임.** 지도 패널 위쪽의 새 버튼이 옆에 창을 열어 상대 팀을 공격대 프레임 같은 칸으로 보여 줍니다: 직업 색상, 게임이 보여 줄 때의 생명력, 시야 밖이면 회색, 현재 대상은 흰 테두리.]=],
            zhCN = [=[**敌方框体。** 地图面板顶部的新按钮会在旁边打开一个窗口，以团队框体样式的方框显示对方队伍：职业颜色、游戏显示时的生命值、不在视野内时变灰，你当前的目标带白色边框。]=],
            zhTW = [=[**敵方框架。** 地圖面板頂部的新按鈕會在旁邊打開一個視窗，以團隊框架樣式的方框顯示對方隊伍：職業顏色、遊戲顯示時的生命值、不在視野內時變灰，你目前的目標帶白色邊框。]=],
            caES = [=[**Marcs enemics.** Un botó nou a dalt del tauler del mapa obre al costat una finestra amb l'altre equip en caselles com els marcs de banda: colors de classe, salut quan el joc la mostra, en gris quan són fora de vista, i el teu objectiu actual amb un marc blanc.]=],
        },
        {
            enUS = [=[**Click an enemy to target them.** Shift + click posts their name in the battleground chat, Alt + click marks them as a healer (shown in their box and added to the post).]=],
            deDE = [=[**Klicke auf einen Gegner, um ihn ins Ziel zu nehmen.** Umschalt + Klick schreibt seinen Namen in den Schlachtfeld-Chat, Alt + Klick markiert ihn als Heiler (im Kästchen zu sehen und in der Nachricht ergänzt).]=],
            frFR = [=[**Cliquez sur un ennemi pour le cibler.** Maj + clic poste son nom dans la discussion du champ de bataille, Alt + clic le marque comme soigneur (visible dans sa case et ajouté au message).]=],
            esES = [=[**Haz clic en un enemigo para seleccionarlo.** Mayús + clic escribe su nombre en el chat del campo de batalla, Alt + clic lo marca como sanador (se ve en su casilla y se añade al mensaje).]=],
            esMX = [=[**Haz clic en un enemigo para seleccionarlo.** Mayús + clic escribe su nombre en el chat del campo de batalla, Alt + clic lo marca como sanador (se ve en su casilla y se añade al mensaje).]=],
            itIT = [=[**Clicca su un nemico per selezionarlo.** Maiusc + clic scrive il suo nome nella chat del campo di battaglia, Alt + clic lo segna come guaritore (visibile nel suo riquadro e aggiunto al messaggio).]=],
            ptBR = [=[**Clique num inimigo para selecioná-lo.** Shift + clique escreve o nome dele no chat do campo de batalha, Alt + clique o marca como curador (aparece na caixa dele e é adicionado à mensagem).]=],
            ruRU = [=[**Щёлкните по врагу, чтобы выбрать его целью.** Shift + щелчок пишет его имя в чат поля боя, Alt + щелчок отмечает его как лекаря (видно в ячейке и добавляется к сообщению).]=],
            koKR = [=[**적을 클릭하면 대상으로 지정합니다.** Shift + 클릭은 이름을 전장 대화에 올리고, Alt + 클릭은 치유사로 표시합니다(칸에 표시되고 메시지에도 추가됨).]=],
            zhCN = [=[**点击敌人即可选为目标。** Shift + 点击会把名字发到战场聊天，Alt + 点击会将其标记为治疗（显示在方框中并加到消息里）。]=],
            zhTW = [=[**點擊敵人即可選為目標。** Shift + 點擊會把名字發到戰場聊天，Alt + 點擊會將其標記為治療（顯示在方框中並加到訊息裡）。]=],
            caES = [=[**Fes clic en un enemic per seleccionar-lo.** Maj + clic escriu el seu nom al xat del camp de batalla, Alt + clic el marca com a sanador (es veu a la seva casella i s'afegeix al missatge).]=],
        },
        {
            enUS = [=[**Enemy PvP ranks.** Each enemy box shows the player's PvP rank, with the rank name in the tooltip, once you have seen them. Players without a rank stay blank.]=],
            deDE = [=[**PvP-Ränge der Gegner.** Jedes Gegnerkästchen zeigt den PvP-Rang des Spielers, mit dem Rangnamen im Tooltip, sobald du ihn gesehen hast. Spieler ohne Rang bleiben leer.]=],
            frFR = [=[**Rangs JcJ des ennemis.** Chaque case ennemie affiche le rang JcJ du joueur, avec le nom du rang dans l'infobulle, dès que vous l'avez vu. Les joueurs sans rang restent vides.]=],
            esES = [=[**Rangos JcJ de los enemigos.** Cada casilla enemiga muestra el rango JcJ del jugador, con el nombre del rango en la descripción, en cuanto lo has visto. Los jugadores sin rango quedan en blanco.]=],
            esMX = [=[**Rangos JcJ de los enemigos.** Cada casilla enemiga muestra el rango JcJ del jugador, con el nombre del rango en la descripción, en cuanto lo has visto. Los jugadores sin rango quedan en blanco.]=],
            itIT = [=[**Gradi PvP dei nemici.** Ogni riquadro nemico mostra il grado PvP del giocatore, con il nome del grado nel suggerimento, appena lo hai visto. I giocatori senza grado restano vuoti.]=],
            ptBR = [=[**Patentes JxJ dos inimigos.** Cada caixa inimiga mostra a patente JxJ do jogador, com o nome da patente na dica, assim que você o vê. Jogadores sem patente ficam em branco.]=],
            ruRU = [=[**PvP-звания врагов.** Каждая ячейка врага показывает его PvP-звание, а название звания — в подсказке, как только вы его увидели. У игроков без звания ячейка остаётся пустой.]=],
            koKR = [=[**적의 PvP 계급.** 적을 한 번 보면 각 칸에 그 플레이어의 PvP 계급이 표시되고, 계급 이름은 툴팁에 나옵니다. 계급이 없는 플레이어는 비워 둡니다.]=],
            zhCN = [=[**敌人的PvP军衔。** 一旦你看到过某个敌人，其方框就会显示该玩家的PvP军衔，军衔名称显示在提示中。没有军衔的玩家留空。]=],
            zhTW = [=[**敵人的PvP軍階。** 一旦你看過某個敵人，其方框就會顯示該玩家的PvP軍階，軍階名稱顯示在提示中。沒有軍階的玩家留空。]=],
            caES = [=[**Rangs JcJ dels enemics.** Cada casella enemiga mostra el rang JcJ del jugador, amb el nom del rang a la descripció, un cop l'has vist. Els jugadors sense rang queden en blanc.]=],
        },
        {
            enUS = [=[**Move and resize the enemy window.** Drag its title to move it and the corner grip to make it smaller or bigger. Shift + right-click on the title puts it back next to the panel.]=],
            deDE = [=[**Gegnerfenster verschieben und skalieren.** Ziehe den Titel, um es zu verschieben, und den Griff in der Ecke, um es kleiner oder größer zu machen. Umschalt + Rechtsklick auf den Titel setzt es wieder neben das Fenster.]=],
            frFR = [=[**Déplacer et redimensionner la fenêtre des ennemis.** Faites glisser son titre pour la déplacer et la poignée du coin pour la réduire ou l'agrandir. Maj + clic droit sur le titre la remet à côté du panneau.]=],
            esES = [=[**Mover y redimensionar la ventana de enemigos.** Arrastra su título para moverla y la esquina para hacerla más pequeña o más grande. Mayús + clic derecho en el título la devuelve junto al panel.]=],
            esMX = [=[**Mover y redimensionar la ventana de enemigos.** Arrastra su título para moverla y la esquina para hacerla más pequeña o más grande. Mayús + clic derecho en el título la devuelve junto al panel.]=],
            itIT = [=[**Sposta e ridimensiona la finestra dei nemici.** Trascina il titolo per spostarla e l'angolo per rimpicciolirla o ingrandirla. Maiusc + clic destro sul titolo la rimette accanto al pannello.]=],
            ptBR = [=[**Mover e redimensionar a janela de inimigos.** Arraste o título para movê-la e o canto para deixá-la menor ou maior. Shift + clique direito no título a coloca de volta ao lado do painel.]=],
            ruRU = [=[**Перемещение и размер окна врагов.** Перетащите заголовок, чтобы переместить окно, и уголок, чтобы уменьшить или увеличить его. Shift + правый щелчок по заголовку возвращает его к панели.]=],
            koKR = [=[**적 창 이동 및 크기 조절.** 제목을 끌어 옮기고, 모서리를 끌어 크기를 바꿉니다. 제목에서 Shift + 오른쪽 클릭하면 패널 옆으로 돌아갑니다.]=],
            zhCN = [=[**移动和缩放敌方窗口。** 拖动标题可移动，拖动角落可缩小或放大。在标题上 Shift + 右键点击可将其放回面板旁边。]=],
            zhTW = [=[**移動和縮放敵方視窗。** 拖曳標題可移動，拖曳角落可縮小或放大。在標題上 Shift + 右鍵點擊可將其放回面板旁邊。]=],
            caES = [=[**Moure i redimensionar la finestra d'enemics.** Arrossega el títol per moure-la i la cantonada per fer-la més petita o més gran. Maj + clic dret al títol la torna al costat del tauler.]=],
        },
        {
            enUS = [=[**Enemy frames settings.** A new settings page with "Enable in Alterac Valley", off by default: with 40 players the window gets long, so it stays closed there unless you turn this on.]=],
            deDE = [=[**Einstellungen für Gegnerrahmen.** Eine neue Einstellungsseite mit „In Alteractal aktivieren“, standardmäßig aus: mit 40 Spielern wird das Fenster lang, deshalb bleibt es dort zu, außer du schaltest es ein.]=],
            frFR = [=[**Options des cadres ennemis.** Une nouvelle page d'options avec « Activer dans la vallée d'Alterac », désactivé par défaut : avec 40 joueurs la fenêtre devient longue, elle y reste donc fermée sauf si vous l'activez.]=],
            esES = [=[**Opciones de marcos enemigos.** Una nueva página de opciones con «Activar en el Valle de Alterac», desactivado por defecto: con 40 jugadores la ventana se alarga, así que allí sigue cerrada salvo que lo actives.]=],
            esMX = [=[**Opciones de marcos enemigos.** Una nueva página de opciones con «Activar en el Valle de Alterac», desactivado por defecto: con 40 jugadores la ventana se alarga, así que allí sigue cerrada salvo que lo actives.]=],
            itIT = [=[**Impostazioni dei riquadri nemici.** Una nuova pagina di impostazioni con «Attiva nella Valle di Alterac», disattivata di base: con 40 giocatori la finestra diventa lunga, quindi lì resta chiusa a meno che tu non la attivi.]=],
            ptBR = [=[**Configurações dos quadros inimigos.** Uma nova página de configurações com "Ativar no Vale Alterac", desativada por padrão: com 40 jogadores a janela fica longa, então ali ela fica fechada a menos que você ative.]=],
            ruRU = [=[**Настройки рамок врагов.** Новая страница настроек с пунктом «Включить в Альтеракской долине», по умолчанию выключено: с 40 игроками окно становится длинным, поэтому там оно закрыто, пока вы это не включите.]=],
            koKR = [=[**적 프레임 설정.** "알터랙 계곡에서 사용"이 있는 새 설정 페이지(기본값 꺼짐): 40명이면 창이 길어지므로, 켜지 않으면 그곳에서는 닫혀 있습니다.]=],
            zhCN = [=[**敌方框体设置。** 新的设置页面带有“在奥特兰克山谷启用”，默认关闭：40名玩家时窗口会很长，所以除非你开启，否则在那里保持关闭。]=],
            zhTW = [=[**敵方框架設定。** 新的設定頁面帶有「在奧特蘭克山谷啟用」，預設關閉：40名玩家時視窗會很長，所以除非你開啟，否則在那裡保持關閉。]=],
            caES = [=[**Configuració dels marcs enemics.** Una pàgina de configuració nova amb «Activa a la Vall d'Alterac», desactivada per defecte: amb 40 jugadors la finestra es fa llarga, així que allà queda tancada si no l'actives.]=],
        },
        {
            enUS = [=[**Hide factions at Exalted.** A new option on the Outside battlegrounds tab hides factions you are Exalted with from the reputation bars, the battleground reputation bar and the match summary.]=],
            deDE = [=[**Ehrfürchtige Fraktionen ausblenden.** Eine neue Option im Tab „Außerhalb“ blendet Fraktionen, bei denen du Ehrfürchtig bist, aus den Rufbalken, dem Rufbalken im Schlachtfeld und der Spielzusammenfassung aus.]=],
            frFR = [=[**Masquer les factions exaltées.** Une nouvelle option dans l'onglet « Hors combat » masque les factions où vous êtes Exalté des barres de réputation, de la barre de réputation du champ de bataille et du résumé du match.]=],
            esES = [=[**Ocultar facciones en Exaltado.** Una nueva opción en la pestaña «Fuera» oculta las facciones con las que eres Exaltado de las barras de reputación, la barra de reputación del campo de batalla y el resumen de la partida.]=],
            esMX = [=[**Ocultar facciones en Exaltado.** Una nueva opción en la pestaña «Fuera» oculta las facciones con las que eres Exaltado de las barras de reputación, la barra de reputación del campo de batalla y el resumen de la partida.]=],
            itIT = [=[**Nascondi fazioni a Osannato.** Una nuova opzione nella scheda «Fuori» nasconde le fazioni con cui sei Osannato dalle barre della reputazione, dalla barra della reputazione nel campo di battaglia e dal riepilogo della partita.]=],
            ptBR = [=[**Ocultar facções em Exaltado.** Uma nova opção na aba "Fora" oculta as facções com que você é Exaltado das barras de reputação, da barra de reputação do campo de batalha e do resumo da partida.]=],
            ruRU = [=[**Скрывать фракции на уровне «Превознесение».** Новая настройка на вкладке «Вне поля боя» убирает такие фракции из полос репутации, полосы репутации на поле боя и итогов матча.]=],
            koKR = [=[**확고한 동맹 진영 숨기기.** "전장 밖" 탭의 새 옵션으로 확고한 동맹인 진영을 평판 막대, 전장 평판 막대, 경기 요약에서 숨깁니다.]=],
            zhCN = [=[**隐藏已崇拜的阵营。** “战场外”标签中的新选项会把你已崇拜的阵营从声望条、战场声望条和比赛总结中隐藏。]=],
            zhTW = [=[**隱藏已崇拜的陣營。** 「戰場外」分頁中的新選項會把你已崇拜的陣營從聲望條、戰場聲望條和比賽總結中隱藏。]=],
            caES = [=[**Amaga les faccions en Exaltat.** Una opció nova a la pestanya «Fora» amaga les faccions amb què ets Exaltat de les barres de reputació, la barra de reputació del camp de batalla i el resum de la partida.]=],
        },
    },
    changed = {
        {
            enUS = [=[**Icon buttons in the map panel.** The buttons at the top now show icons with a tooltip instead of text, so they fit in every language. The raid button says "Hide raid" / "Show raid".]=],
            deDE = [=[**Symbolknöpfe im Kartenfenster.** Die Knöpfe oben zeigen jetzt Symbole mit Tooltip statt Text, damit sie in jeder Sprache passen. Der Schlachtzugsknopf heißt „Schlachtzug aus“ / „Schlachtzug an“.]=],
            frFR = [=[**Boutons à icônes dans le panneau de la carte.** Les boutons du haut affichent désormais des icônes avec une infobulle au lieu de texte, pour tenir dans toutes les langues. Le bouton du raid indique « Masquer le raid » / « Afficher le raid ».]=],
            esES = [=[**Botones con iconos en el panel del mapa.** Los botones de arriba muestran ahora iconos con descripción en lugar de texto, para que quepan en todos los idiomas. El botón de banda dice «Ocultar banda» / «Mostrar banda».]=],
            esMX = [=[**Botones con iconos en el panel del mapa.** Los botones de arriba muestran ahora iconos con descripción en lugar de texto, para que quepan en todos los idiomas. El botón de banda dice «Ocultar banda» / «Mostrar banda».]=],
            itIT = [=[**Pulsanti a icona nel pannello della mappa.** I pulsanti in alto ora mostrano icone con suggerimento invece del testo, così entrano in ogni lingua. Il pulsante dell'incursione dice «Nascondi incursione» / «Mostra incursione».]=],
            ptBR = [=[**Botões com ícones no painel do mapa.** Os botões no topo agora mostram ícones com dica em vez de texto, para caber em todos os idiomas. O botão de raide diz "Ocultar raide" / "Mostrar raide".]=],
            ruRU = [=[**Кнопки-значки в панели карты.** Кнопки вверху теперь показывают значки с подсказкой вместо текста, чтобы помещаться на любом языке. Кнопка рейда называется «Скрыть рейд» / «Показать рейд».]=],
            koKR = [=[**지도 패널의 아이콘 버튼.** 위쪽 버튼이 이제 글자 대신 툴팁이 있는 아이콘을 보여 주어 모든 언어에서 맞습니다. 공격대 버튼은 "공격대 숨기기" / "공격대 표시"입니다.]=],
            zhCN = [=[**地图面板中的图标按钮。** 顶部按钮现在显示带提示的图标而不是文字，在所有语言下都放得下。团队按钮显示“隐藏团队”/“显示团队”。]=],
            zhTW = [=[**地圖面板中的圖示按鈕。** 頂部按鈕現在顯示帶提示的圖示而不是文字，在所有語言下都放得下。團隊按鈕顯示「隱藏團隊」/「顯示團隊」。]=],
            caES = [=[**Botons amb icones al tauler del mapa.** Els botons de dalt ara mostren icones amb descripció en lloc de text, perquè hi càpiguen en tots els idiomes. El botó de banda diu «Amagar banda» / «Mostrar banda».]=],
        },
    },
    fixed = {
        {
            enUS = [=[**Darkspear Islands: defended points.** When a point is defended, its capture countdown now stops and the point stays with the defenders.]=],
            deDE = [=[**Dunkelspeerinseln: verteidigte Punkte.** Wird ein Punkt verteidigt, stoppt jetzt sein Eroberungs-Countdown und der Punkt bleibt bei den Verteidigern.]=],
            frFR = [=[**Îles des Sombrelances : points défendus.** Quand un point est défendu, son compte à rebours de capture s'arrête désormais et le point reste aux défenseurs.]=],
            esES = [=[**Islas Lanza Negra: puntos defendidos.** Cuando se defiende un punto, su cuenta atrás de captura se detiene y el punto sigue en manos de los defensores.]=],
            esMX = [=[**Islas Lanza Negra: puntos defendidos.** Cuando se defiende un punto, su cuenta regresiva de captura se detiene y el punto sigue en manos de los defensores.]=],
            itIT = [=[**Isole Lanciascura: punti difesi.** Quando un punto viene difeso, il conto alla rovescia della conquista ora si ferma e il punto resta ai difensori.]=],
            ptBR = [=[**Ilhas Lançanegra: pontos defendidos.** Quando um ponto é defendido, a contagem regressiva da captura agora para e o ponto fica com os defensores.]=],
            ruRU = [=[**Острова Черного Копья: защищённые точки.** Когда точку защитили, обратный отсчёт захвата теперь останавливается, и точка остаётся у защитников.]=],
            koKR = [=[**검은창 섬: 방어한 거점.** 거점을 방어하면 이제 점령 카운트다운이 멈추고 거점은 방어한 쪽에 남습니다.]=],
            zhCN = [=[**暗矛群岛：被防守的据点。** 据点被防守后，占领倒计时现在会停止，据点仍归防守方。]=],
            zhTW = [=[**暗矛群島：被防守的據點。** 據點被防守後，佔領倒數計時現在會停止，據點仍歸防守方。]=],
            caES = [=[**Illes Llança Negra: punts defensats.** Quan es defensa un punt, el compte enrere de la captura ara s'atura i el punt es queda amb els defensors.]=],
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
