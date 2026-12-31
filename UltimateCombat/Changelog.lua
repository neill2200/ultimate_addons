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
            enUS = [=[**Nameplates: fewer FPS drops in dungeons and big pulls.** Every time an enemy nameplate came into view, all its parts were built again and the old ones stayed in memory, so it got worse the longer you played. Each nameplate now keeps its parts and uses them again for the next enemy.]=],
            deDE = [=[**Namensplaketten: weniger FPS-Einbrüche in Dungeons und bei großen Pulls.** Jedes Mal, wenn eine gegnerische Namensplakette ins Bild kam, wurden alle ihre Teile neu erstellt, und die alten blieben im Speicher. Dadurch wurde es schlimmer, je länger du gespielt hast. Jede Namensplakette behält ihre Teile jetzt und verwendet sie für den nächsten Gegner wieder.]=],
            frFR = [=[**Barres de nom : moins de chutes de FPS en donjon et lors des gros pulls.** Chaque fois qu’une barre de nom ennemie apparaissait, tous ses éléments étaient recréés et les anciens restaient en mémoire : plus vous jouiez longtemps, plus cela empirait. Chaque barre de nom garde maintenant ses éléments et les réutilise pour l’ennemi suivant.]=],
            esES = [=[**Placas de nombre: menos caídas de FPS en las mazmorras y los pulls grandes.** Cada vez que aparecía una placa de nombre enemiga, todas sus partes se creaban de nuevo y las antiguas se quedaban en la memoria, así que empeoraba cuanto más tiempo jugabas. Ahora cada placa de nombre conserva sus partes y las reutiliza para el siguiente enemigo.]=],
            esMX = [=[**Placas de nombre: menos caídas de FPS en los calabozos y los pulls grandes.** Cada vez que aparecía una placa de nombre enemiga, todas sus partes se creaban de nuevo y las anteriores se quedaban en la memoria, así que empeoraba cuanto más tiempo jugabas. Ahora cada placa de nombre conserva sus partes y las reutiliza para el siguiente enemigo.]=],
            itIT = [=[**Barre dei nomi: meno cali di FPS nelle spedizioni e nei pull numerosi.** Ogni volta che compariva una barra del nome nemica, tutte le sue parti venivano create di nuovo e quelle vecchie restavano in memoria, quindi più a lungo giocavi, più peggiorava. Ora ogni barra del nome conserva le sue parti e le riutilizza per il nemico successivo.]=],
            ptBR = [=[**Placas de nome: menos quedas de FPS nas masmorras e em pulls grandes.** Sempre que uma placa de nome inimiga aparecia, todas as suas partes eram criadas de novo e as antigas ficavam na memória, então piorava quanto mais tempo você jogava. Agora cada placa de nome mantém suas partes e as reutiliza para o próximo inimigo.]=],
            ruRU = [=[**Таблички с именами: меньше падений FPS в подземельях и больших пулах.** Каждый раз, когда появлялась табличка противника, все её части создавались заново, а старые оставались в памяти, поэтому чем дольше вы играли, тем хуже становилось. Теперь каждая табличка сохраняет свои части и использует их снова для следующего противника.]=],
            koKR = [=[**이름표: 던전과 대규모 전투에서 FPS 저하 감소.** 적 이름표가 나타날 때마다 모든 구성 요소를 새로 만들고 이전 것은 메모리에 남아 있어, 오래 플레이할수록 더 심해졌습니다. 이제 각 이름표는 구성 요소를 유지하고 다음 적에게 다시 사용합니다.]=],
            zhCN = [=[**姓名板：地下城和大规模拉怪时掉帧更少。** 以前每当敌方姓名板出现时，它的所有部件都会重新创建，而旧部件仍留在内存中，因此游戏时间越长，情况越严重。现在每个姓名板都会保留自己的部件，并用于下一个敌人。]=],
            zhTW = [=[**名條：地城和大量拉怪時掉幀更少。** 以前每當敵方名條出現時，它的所有部件都會重新建立，而舊部件仍留在記憶體中，因此遊戲時間越長，情況越嚴重。現在每個名條都會保留自己的部件，並用於下一個敵人。]=],
            caES = [=[**Plaques de nom: menys caigudes de FPS a les masmorres i en els pulls grans.** Cada vegada que apareixia una placa de nom enemiga, totes les seves parts es creaven de nou i les antigues es quedaven a la memòria, de manera que empitjorava com més temps jugaves. Ara cada placa de nom conserva les seves parts i les reutilitza per al següent enemic.]=],
        },
        {
            enUS = [=[**Nameplates: many enemies at once.** When many nameplates appear at the same moment, they are set up over several frames, your target first. Some may show the game's own look for a moment.]=],
            deDE = [=[**Namensplaketten: viele Gegner auf einmal.** Wenn viele Namensplaketten im selben Moment erscheinen, werden sie über mehrere Bilder verteilt eingerichtet, dein Ziel zuerst. Manche können für einen Moment noch das Aussehen des Spiels zeigen.]=],
            frFR = [=[**Barres de nom : beaucoup d’ennemis à la fois.** Quand beaucoup de barres de nom apparaissent au même moment, elles sont mises en place sur plusieurs images, votre cible en premier. Certaines peuvent garder un instant l’apparence du jeu.]=],
            esES = [=[**Placas de nombre: muchos enemigos a la vez.** Cuando aparecen muchas placas de nombre en el mismo momento, se preparan a lo largo de varios fotogramas, empezando por tu objetivo. Algunas pueden mostrar por un momento el aspecto propio del juego.]=],
            esMX = [=[**Placas de nombre: muchos enemigos a la vez.** Cuando aparecen muchas placas de nombre en el mismo momento, se preparan a lo largo de varios cuadros, empezando por tu objetivo. Algunas pueden mostrar por un momento el aspecto propio del juego.]=],
            itIT = [=[**Barre dei nomi: molti nemici insieme.** Quando molte barre dei nomi compaiono nello stesso momento, vengono preparate su più fotogrammi, a partire dal tuo bersaglio. Alcune possono mostrare per un attimo l'aspetto del gioco.]=],
            ptBR = [=[**Placas de nome: muitos inimigos de uma vez.** Quando muitas placas de nome aparecem no mesmo momento, elas são preparadas ao longo de vários quadros, começando pelo seu alvo. Algumas podem mostrar por um instante a aparência do próprio jogo.]=],
            ruRU = [=[**Таблички с именами: много противников сразу.** Когда одновременно появляется много табличек, они настраиваются в течение нескольких кадров, начиная с вашей цели. Некоторые могут на мгновение показать стандартный вид игры.]=],
            koKR = [=[**이름표: 한꺼번에 나타나는 많은 적.** 많은 이름표가 동시에 나타나면 대상부터 시작해 여러 프레임에 나누어 준비합니다. 일부는 잠시 게임 기본 모양으로 보일 수 있습니다.]=],
            zhCN = [=[**姓名板：同时出现大量敌人。** 当许多姓名板同时出现时，会分摊到多个画面帧中设置，你的目标优先。部分姓名板可能会短暂显示游戏自带的外观。]=],
            zhTW = [=[**名條：同時出現大量敵人。** 當許多名條同時出現時，會分攤到多個畫面幀中設定，你的目標優先。部分名條可能會短暫顯示遊戲內建的外觀。]=],
            caES = [=[**Plaques de nom: molts enemics alhora.** Quan apareixen moltes plaques de nom en el mateix moment, es preparen al llarg de diversos fotogrames, començant pel teu objectiu. Algunes poden mostrar per un moment l’aspecte propi del joc.]=],
        },
        {
            enUS = [=[**Racials and class addons: your spellbook is read less often.** When your spells change, it is read once for all abilities instead of once for each of them.]=],
            deDE = [=[**Völkerfähigkeiten und Klassen-Addons: dein Zauberbuch wird seltener gelesen.** Wenn sich deine Zauber ändern, wird es einmal für alle Fähigkeiten gelesen statt einmal für jede einzelne.]=],
            frFR = [=[**Raciaux et addons de classe : votre grimoire est lu moins souvent.** Quand vos sorts changent, il est lu une seule fois pour toutes les techniques au lieu d’une fois pour chacune.]=],
            esES = [=[**Raciales y addons de clase: tu libro de hechizos se lee menos veces.** Cuando cambian tus hechizos, se lee una vez para todas las facultades en lugar de una vez para cada una.]=],
            esMX = [=[**Raciales y addons de clase: tu libro de hechizos se lee menos veces.** Cuando cambian tus hechizos, se lee una vez para todas las facultades en lugar de una vez para cada una.]=],
            itIT = [=[**Razziali e addon di classe: il tuo libro degli incantesimi viene letto meno spesso.** Quando i tuoi incantesimi cambiano, viene letto una volta per tutte le abilità invece di una volta per ciascuna.]=],
            ptBR = [=[**Raciais e addons de classe: seu grimório é lido menos vezes.** Quando seus feitiços mudam, ele é lido uma vez para todas as habilidades, em vez de uma vez para cada uma.]=],
            ruRU = [=[**Расовые способности и аддоны классов: книга заклинаний читается реже.** Когда ваши заклинания меняются, она считывается один раз для всех способностей, а не отдельно для каждой.]=],
            koKR = [=[**종족 특성과 직업 애드온: 주문책을 덜 자주 읽습니다.** 주문이 바뀌면 능력마다 한 번씩이 아니라 모든 능력을 위해 한 번만 읽습니다.]=],
            zhCN = [=[**种族天赋和职业插件：读取法术书的次数更少。** 当你的法术发生变化时，只为所有技能读取一次，而不是为每个技能各读取一次。]=],
            zhTW = [=[**種族天賦和職業插件：讀取法術書的次數更少。** 當你的法術發生變化時，只為所有技能讀取一次，而不是為每個技能各讀取一次。]=],
            caES = [=[**Racials i addons de classe: el teu llibre d’encanteris es llegeix menys sovint.** Quan canvien els teus encanteris, es llegeix una vegada per a totes les habilitats en lloc d’una vegada per a cadascuna.]=],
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
