-- Ultimate Quest - "What's new" window
-- Shows the notes of the latest version in the look of the settings window.
--
--  * It opens by itself the first time you log in after starting the game (not
--    when you reload the interface or switch characters).
--  * "Do not show again until the next update" keeps it away until the version
--    of the addon changes. Closing it without that box only brings it back the
--    next time the game is started.
--  * /uq changelog, or the button on the General page of the settings, opens it
--    at any time.
--
-- To write the notes of a new version: replace the entries below. One entry is a
-- table with one text per language (enUS is the fallback); **bold** and `code`
-- are understood.

local _, ns = ...

ns.CHANGELOG = {
    added = {
        {
            enUS = [=[**World event quests** (Winter Veil, Darkmoon Faire, Hallow's End and more) are only shown while their event is running. Darkmoon Faire follows the in-game calendar.]=],
            deDE = [=[**Weltereignis-Quests** (Winterhauch, Dunkelmondjahrmarkt, Schlotternächte u. a.) werden nur angezeigt, solange das Ereignis läuft. Der Dunkelmond-Jahrmarkt folgt dem Ingame-Kalender.]=],
            frFR = [=[**Les quêtes d'événements mondiaux** (Voile d'hiver, Foire de Sombrelune, Sanssaint, etc.) ne s'affichent que pendant l'événement. La Foire de Sombrelune suit le calendrier du jeu.]=],
            esES = [=[**Las misiones de eventos mundiales** (Festival de Invierno, Feria de la Luna Negra, Halloween, etc.) solo se muestran mientras el evento está activo. La Feria de la Luna Negra sigue el calendario del juego.]=],
            esMX = [=[**Las misiones de eventos mundiales** (Festival de Invierno, Feria de la Luna Negra, Halloween, etc.) solo se muestran mientras el evento está activo. La Feria de la Luna Negra sigue el calendario del juego.]=],
            itIT = [=[**Le missioni degli eventi mondiali** (Vigilia d'Inverno, Fiera di Lunacupa, Veglia dei Morti, ecc.) vengono mostrate solo mentre l'evento è attivo. La Fiera di Lunacupa segue il calendario di gioco.]=],
            ptBR = [=[**As missões de eventos mundiais** (Festa do Inverno, Feira de Negraluna, Noturnália, etc.) só aparecem enquanto o evento está ativo. A Feira de Negraluna segue o calendário do jogo.]=],
            ruRU = [=[**Задания мировых событий** (Зимний Покров, Ярмарка Новолуния, Тыквовин и др.) показываются только во время события. Ярмарка Новолуния определяется по игровому календарю.]=],
            koKR = [=[**월드 이벤트 퀘스트**(겨울맞이 축제, 다크문 축제, 할로윈 등)는 이벤트가 진행 중일 때만 표시됩니다. 다크문 축제는 게임 내 달력을 따릅니다.]=],
            zhCN = [=[**世界事件任务**（冬幕节、暗月马戏团、万圣节等）仅在活动期间显示。暗月马戏团以游戏内日历为准。]=],
            zhTW = [=[**世界事件任務**（冬幕節、暗月馬戲團、萬鬼節等）僅在活動期間顯示。暗月馬戲團以遊戲內行事曆為準。]=],
            caES = [=[**Les missions d'esdeveniments mundials** (Festival d'Hivern, Fira de la Lluna Negra, Halloween, etc.) només es mostren mentre l'esdeveniment és actiu. La Fira de la Lluna Negra segueix el calendari del joc.]=],
        },
    },
    changed = {
        {
            enUS = [=[**Quest data updated** to QuestieDB v1.1.10, including the corrected Tier 0.5 dungeon quests.]=],
            deDE = [=[**Questdaten aktualisiert** auf QuestieDB v1.1.10, inklusive der korrigierten Quests der Stufe 0.5 (Dungeons).]=],
            frFR = [=[**Données de quêtes mises à jour** vers QuestieDB v1.1.10, avec les quêtes de donjon du palier 0.5 corrigées.]=],
            esES = [=[**Datos de misiones actualizados** a QuestieDB v1.1.10, con las misiones de mazmorra del nivel 0.5 corregidas.]=],
            esMX = [=[**Datos de misiones actualizados** a QuestieDB v1.1.10, con las misiones de mazmorra del nivel 0.5 corregidas.]=],
            itIT = [=[**Dati delle missioni aggiornati** a QuestieDB v1.1.10, comprese le missioni dei dungeon del livello 0.5 corrette.]=],
            ptBR = [=[**Dados de missões atualizados** para o QuestieDB v1.1.10, incluindo as missões de masmorra do nível 0.5 corrigidas.]=],
            ruRU = [=[**Данные о заданиях обновлены** до QuestieDB v1.1.10, включая исправленные задания подземелий уровня 0.5.]=],
            koKR = [=[**퀘스트 데이터 업데이트**: QuestieDB v1.1.10 — 수정된 0.5 단계 던전 퀘스트 포함.]=],
            zhCN = [=[**任务数据已更新**至 QuestieDB v1.1.10，包括已修正的 0.5 阶段地下城任务。]=],
            zhTW = [=[**任務資料已更新**至 QuestieDB v1.1.10，包括已修正的 0.5 階段地城任務。]=],
            caES = [=[**Dades de missions actualitzades** a QuestieDB v1.1.10, incloses les missions de masmorra del nivell 0.5 corregides.]=],
        },
    },
    fixed = {
        {
            enUS = [=[**Content that isn't released yet is hidden.** The Ahn'Qiraj gate chain and war effort quests, and quests of raids that aren't announced for Forever (Molten Core, Blackwing Lair, Zul'Gurub, Naxxramas), are no longer shown. The Onyxia head hand-ins appear on 9 December, when the raids open.]=],
            deDE = [=[**Noch nicht veröffentlichte Inhalte sind ausgeblendet.** Die Quests der Ahn'Qiraj-Torkette und des Kriegsaufwands sowie Quests von Schlachtzügen, die für Forever nicht angekündigt sind (Geschmolzener Kern, Pechschwingenhort, Zul'Gurub, Naxxramas), werden nicht mehr angezeigt. Die Onyxia-Kopf-Abgaben erscheinen am 9. Dezember, wenn die Schlachtzüge öffnen.]=],
            frFR = [=[**Le contenu pas encore sorti est masqué.** La chaîne d'ouverture des portes d'Ahn'Qiraj, les quêtes de l'effort de guerre et celles des raids non annoncés pour Forever (Cœur du Magma, Repaire de l'Aile noire, Zul'Gurub, Naxxramas) ne sont plus affichées. Les remises de la tête d'Onyxia apparaissent le 9 décembre, à l'ouverture des raids.]=],
            esES = [=[**El contenido aún no lanzado está oculto.** Ya no se muestran la cadena de apertura de las puertas de Ahn'Qiraj, las misiones del esfuerzo de guerra ni las de bandas no anunciadas para Forever (Núcleo de Magma, Guarida Alanegra, Zul'Gurub, Naxxramas). Las entregas de la cabeza de Onyxia aparecen el 9 de diciembre, cuando se abren las bandas.]=],
            esMX = [=[**El contenido aún no lanzado está oculto.** Ya no se muestran la cadena de apertura de las puertas de Ahn'Qiraj, las misiones del esfuerzo de guerra ni las de bandas no anunciadas para Forever (Núcleo de Magma, Guarida Alanegra, Zul'Gurub, Naxxramas). Las entregas de la cabeza de Onyxia aparecen el 9 de diciembre, cuando se abren las bandas.]=],
            itIT = [=[**I contenuti non ancora usciti sono nascosti.** La catena di apertura delle porte di Ahn'Qiraj, le missioni dello sforzo bellico e quelle dei raid non annunciati per Forever (Nucleo di Magma, Tana delle Ali Nere, Zul'Gurub, Naxxramas) non vengono più mostrate. Le consegne della testa di Onyxia compaiono il 9 dicembre, all'apertura dei raid.]=],
            ptBR = [=[**Conteúdo ainda não lançado está oculto.** A cadeia de abertura dos portões de Ahn'Qiraj, as missões do esforço de guerra e as de raides não anunciados para o Forever (Núcleo Derretido, Covil Asa Negra, Zul'Gurub, Naxxramas) não aparecem mais. As entregas da cabeça de Onyxia aparecem em 9 de dezembro, quando os raides abrem.]=],
            ruRU = [=[**Ещё не вышедший контент скрыт.** Цепочка открытия врат Ан'Киража, задания военных усилий и задания рейдов, не анонсированных для Forever (Огненные Недра, Логово Крыла Тьмы, Зул'Гуруб, Наксрамас), больше не показываются. Сдача головы Ониксии появится 9 декабря, когда откроются рейды.]=],
            koKR = [=[**아직 출시되지 않은 콘텐츠를 숨깁니다.** 안퀴라즈 성문 퀘스트와 전쟁 물자 퀘스트, 그리고 Forever에 발표되지 않은 공격대(화산 심장부, 검은날개 둥지, 줄구룹, 낙스라마스)의 퀘스트가 더 이상 표시되지 않습니다. 오닉시아 머리 퀘스트는 공격대가 열리는 12월 9일에 나타납니다.]=],
            zhCN = [=[**隐藏尚未上线的内容。** 安其拉开门任务链、战争物资任务，以及 Forever 尚未公布的团队副本（熔火之心、黑翼之巢、祖尔格拉布、纳克萨玛斯）的任务不再显示。奥妮克希亚首级任务将在团队副本开放的 12 月 9 日出现。]=],
            zhTW = [=[**隱藏尚未推出的內容。** 安其拉開門任務鏈、戰爭物資任務，以及 Forever 尚未公布的團隊副本（熔火之心、黑翼之巢、祖爾格拉布、納克薩瑪斯）的任務不再顯示。奧妮克希亞首級任務將在團隊副本開放的 12 月 9 日出現。]=],
            caES = [=[**El contingut encara no llançat està amagat.** Ja no es mostren la cadena d'obertura de les portes d'Ahn'Qiraj, les missions de l'esforç de guerra ni les de bandes no anunciades per a Forever (Nucli de Magma, Cau Ala Negra, Zul'Gurub, Naxxramas). Els lliuraments del cap d'Onyxia apareixen el 9 de desembre, quan s'obren les bandes.]=],
        },
        {
            enUS = [=[**Quest tracker:** the collapse handle no longer overlaps the quest icons and also shows on titles that wrap to two lines.]=],
            deDE = [=[**Quest-Verfolgung:** Der Einklapp-Knopf überdeckt die Quest-Symbole nicht mehr und wird auch bei zweizeiligen Titeln angezeigt.]=],
            frFR = [=[**Suivi des quêtes :** la poignée de réduction ne recouvre plus les icônes de quête et s'affiche aussi sur les titres de deux lignes.]=],
            esES = [=[**Seguimiento de misiones:** el botón de plegado ya no tapa los iconos de misión y también se ve en títulos de dos líneas.]=],
            esMX = [=[**Seguimiento de misiones:** el botón de plegado ya no tapa los iconos de misión y también se ve en títulos de dos líneas.]=],
            itIT = [=[**Tracker delle missioni:** il pulsante di riduzione non copre più le icone delle missioni e compare anche nei titoli su due righe.]=],
            ptBR = [=[**Rastreador de missões:** o botão de recolher não cobre mais os ícones de missão e também aparece em títulos de duas linhas.]=],
            ruRU = [=[**Список заданий:** кнопка сворачивания больше не перекрывает значки заданий и видна также у заголовков в две строки.]=],
            koKR = [=[**퀘스트 추적기:** 접기 버튼이 더 이상 퀘스트 아이콘을 가리지 않으며 두 줄 제목에서도 표시됩니다.]=],
            zhCN = [=[**任务追踪：** 折叠按钮不再遮挡任务图标，两行标题上也会显示。]=],
            zhTW = [=[**任務追蹤：** 摺疊按鈕不再遮住任務圖示，兩行標題上也會顯示。]=],
            caES = [=[**Seguiment de missions:** el botó de plegar ja no tapa les icones de missió i també es veu en títols de dues línies.]=],
        },
        {
            enUS = [=[**Combat:** collapsing quests in the tracker no longer triggers "blocked" messages. It waits until combat ends.]=],
            deDE = [=[**Kampf:** Das Einklappen von Quests in der Verfolgung löst keine „blockiert“-Meldungen mehr aus. Es wartet bis zum Kampfende.]=],
            frFR = [=[**Combat :** la réduction des quêtes dans le suivi ne déclenche plus de messages « bloqué ». Elle attend la fin du combat.]=],
            esES = [=[**Combate:** plegar misiones en el seguimiento ya no provoca mensajes de «bloqueado». Espera a que termine el combate.]=],
            esMX = [=[**Combate:** plegar misiones en el seguimiento ya no provoca mensajes de «bloqueado». Espera a que termine el combate.]=],
            itIT = [=[**Combattimento:** ridurre le missioni nel tracker non provoca più messaggi di «bloccato». Attende la fine del combattimento.]=],
            ptBR = [=[**Combate:** recolher missões no rastreador não gera mais mensagens de «bloqueado». Ele espera o fim do combate.]=],
            ruRU = [=[**Бой:** сворачивание заданий в списке больше не вызывает сообщений о блокировке. Оно ждёт окончания боя.]=],
            koKR = [=[**전투:** 추적기에서 퀘스트를 접어도 더 이상 '차단됨' 메시지가 나오지 않습니다. 전투가 끝날 때까지 기다립니다.]=],
            zhCN = [=[**战斗：** 在追踪栏折叠任务不再触发“被阻止”消息，会等到战斗结束后再执行。]=],
            zhTW = [=[**戰鬥：** 在追蹤欄摺疊任務不再觸發「被阻擋」訊息，會等到戰鬥結束後再執行。]=],
            caES = [=[**Combat:** plegar missions al seguiment ja no provoca missatges de «bloquejat». Espera que acabi el combat.]=],
        },
    },
}

local function Lang()
    if ns.db and ns.db.language == "caES" then return "caES" end
    return GetLocale()
end

local function Text(item)
    if type(item) == "table" then return item[Lang()] or item.enUS or "" end
    return tostring(item)
end

local function Format(text)
    text = text:gsub("%*%*(.-)%*%*", "|cffffd100%1|r")
    text = text:gsub("`(.-)`", "|cff9fd3ff%1|r")
    return text
end

local function InCombat()
    return (InCombatLockdown and InCombatLockdown()) or false
end

local win

local function Create()
    local Art = ns.Art
    if not Art then ns:Print("Changelog: the settings artwork is not available."); return end
    win = Art.ArtFrame(UIParent, "Frame", 12)
    _G.UltimateQuestChangelog = win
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
    if not InCombat() then win:SetPropagateKeyboardInput(true) end
    win:SetScript("OnKeyDown", function(self, key)
        if InCombat() then return end
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
            C_Timer.After(0, function()
                if not InCombat() then self:SetPropagateKeyboardInput(true) end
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
    logo.tex:SetTexture(Art.MEDIA .. "Logo")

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
    local off, on = Parts(Art.MEDIA .. "ToggleOff", 1), Parts(Art.MEDIA .. "ToggleOn", 3)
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
        -- the box decides: ticked = this version stays hidden, not ticked = it comes
        -- back at the next start of the game
        if ns.db then ns.db.changelogHidden = self.box:GetChecked() and ns.VERSION or nil end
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
    local L = ns.L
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
    Put(String("GameFontNormalLarge"), 2, 6, string.format("|cffffd100%s|r  |cffffffff%s|r", ns.TITLE, ns.VERSION))
    local shown = false
    for _, sec in ipairs({ { "added", L.CL_ADDED }, { "changed", L.CL_CHANGED }, { "fixed", L.CL_FIXED } }) do
        local items = ns.CHANGELOG[sec[1]]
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

local function Show()
    if InCombat() then
        ns:Print(ns.L.SETTINGS_NOT_IN_COMBAT)
        return
    end
    if not win then Create() end
    if not win then return end
    local L = ns.L
    win.title:SetText(ns.TITLE .. " - " .. L.CL_TITLE)
    win.box.label:SetText(L.CL_HIDE)
    win.closeBtn:SetText(L.CL_CLOSE)
    win.box:SetChecked(ns.db and ns.db.changelogHidden == ns.VERSION)
    win.scroll:SetVerticalScroll(0)
    win:Show()
    Layout()
    -- right after login the game can measure text as 0 wide for one frame
    C_Timer.After(0, function() if win:IsShown() then Layout() end end)
end

function ns.ShowChangelog()
    local ok, err = pcall(Show)
    if not ok then ns:Print("Changelog: " .. tostring(err)) end
end

---------------------------------------------------------------------------
-- It opens by itself on the first login after the game was started
---------------------------------------------------------------------------
-- The game gives an addon no way to see that it was started anew (everything resets
-- on a reload or a character change). So a heartbeat is saved every few seconds: a
-- login right after the last heartbeat is the same game (reload, another character),
-- a login after a longer pause - or after the computer was restarted - is a new start.
local SAME_GAME = 45 -- seconds

local function Heartbeat()
    if not ns.db then return end
    ns.db.changelogAlive = time()
    ns.db.changelogUptime = GetTime()
end

local waiting = false
local function TryAuto()
    local db = ns.db
    if not db or not db.changelogDue then return end
    -- nothing to show when this version was hidden with the box
    if db.changelogHidden == ns.VERSION then db.changelogDue = nil; return end
    if InCombat() then waiting = true; return end
    db.changelogDue = nil
    ns.ShowChangelog()
end

local function Run()
    local ok, err = pcall(TryAuto)
    if not ok then ns:Print("Changelog: " .. tostring(err)) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        local db = ns.db
        if db then
            local alive, uptime = tonumber(db.changelogAlive), tonumber(db.changelogUptime)
            local sameGame = alive and uptime and GetTime() >= uptime and math.abs(time() - alive) <= SAME_GAME
            if not sameGame then db.changelogDue = true end -- stays until it has been shown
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
