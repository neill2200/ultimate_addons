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
    added = {
        {
            enUS = [=[**Nameplates: choose how much bigger your target is.** The new setting "Extra size of your target" goes from +0% to +100% in steps of 5% and starts at +25% (your target used to be 8% bigger). It works while "Highlight your target" is on, and always with "Very minimalistic", where your target used to be the same size as the others.]=],
            deDE = [=[**Namensplaketten: Wähle, wie viel größer dein Ziel ist.** Die neue Einstellung „Zusätzliche Größe deines Ziels“ reicht von +0 % bis +100 % in Schritten von 5 % und beginnt bei +25 % (bisher war dein Ziel 8 % größer). Sie wirkt, wenn „Ziel hervorheben“ eingeschaltet ist, und immer bei „Sehr minimalistisch“, wo dein Ziel bisher so groß wie die anderen war.]=],
            frFR = [=[**Barres de nom : choisissez de combien votre cible est plus grande.** Le nouveau réglage « Taille supplémentaire de la cible » va de +0 % à +100 % par pas de 5 % et commence à +25 % (votre cible était jusqu’ici 8 % plus grande). Il fonctionne quand « Mettre la cible en valeur » est activé, et toujours avec « Très minimaliste », où votre cible avait la même taille que les autres.]=],
            esES = [=[**Placas de nombre: elige cuánto más grande es tu objetivo.** El nuevo ajuste «Tamaño extra de tu objetivo» va de +0 % a +100 % en pasos del 5 % y empieza en +25 % (antes tu objetivo era un 8 % más grande). Funciona con «Resaltar tu objetivo» activado, y siempre con «Muy minimalista», donde tu objetivo tenía el mismo tamaño que los demás.]=],
            esMX = [=[**Placas de nombre: elige cuánto más grande es tu objetivo.** El nuevo ajuste «Tamaño extra de tu objetivo» va de +0 % a +100 % en pasos del 5 % y empieza en +25 % (antes tu objetivo era un 8 % más grande). Funciona con «Resaltar tu objetivo» activado, y siempre con «Muy minimalista», donde tu objetivo tenía el mismo tamaño que los demás.]=],
            itIT = [=[**Barre dei nomi: scegli di quanto è più grande il tuo bersaglio.** La nuova impostazione «Dimensione extra del bersaglio» va da +0% a +100% a passi del 5% e parte da +25% (prima il tuo bersaglio era più grande dell’8%). Funziona con «Evidenzia il bersaglio» attivo, e sempre con «Molto minimalista», dove il tuo bersaglio aveva la stessa dimensione degli altri.]=],
            ptBR = [=[**Placas de nome: escolha o quanto seu alvo é maior.** A nova configuração "Tamanho extra do seu alvo" vai de +0% a +100% em passos de 5% e começa em +25% (antes seu alvo era 8% maior). Funciona com "Destacar seu alvo" ativado, e sempre com "Muito minimalista", onde seu alvo tinha o mesmo tamanho dos outros.]=],
            ruRU = [=[**Таблички с именами: выберите, насколько крупнее ваша цель.** Новая настройка «Увеличение вашей цели» меняется от +0% до +100% с шагом 5%, начальное значение +25% (раньше цель была крупнее на 8%). Она работает, когда включено «Выделять вашу цель», и всегда в режиме «Очень минималистично», где цель раньше была того же размера, что и остальные.]=],
            koKR = [=[**이름표: 대상을 얼마나 더 크게 표시할지 선택하세요.** 새 설정 '대상 추가 크기'는 +0%에서 +100%까지 5% 단위로 조절되며 기본값은 +25%입니다(이전에는 대상이 8% 더 컸습니다). '대상 강조' 설정이 켜져 있을 때 작동하며, '매우 미니멀'에서는 항상 작동합니다. 이전에는 '매우 미니멀'에서 대상의 크기가 다른 적과 같았습니다.]=],
            zhCN = [=[**姓名板：选择你的目标要大多少。** 新设置“目标额外大小”可在 +0% 到 +100% 之间以 5% 为单位调整，默认为 +25%（以前目标只大 8%）。开启“突出显示目标”时有效，在“非常简约”中始终有效，以前在该样式中目标与其他敌人一样大。]=],
            zhTW = [=[**名條：選擇你的目標要大多少。** 新設定「目標額外大小」可在 +0% 到 +100% 之間以 5% 為單位調整，預設為 +25%（以前目標只大 8%）。開啟「突顯目標」時有效，在「非常簡約」中始終有效，以前在該樣式中目標與其他敵人一樣大。]=],
            caES = [=[**Plaques de nom: tria com de més gran és el teu objectiu.** La nova opció «Mida extra del teu objectiu» va de +0% a +100% en passos del 5% i comença a +25% (abans el teu objectiu era un 8% més gran). Funciona amb «Ressalta el teu objectiu» activat, i sempre amb «Molt minimalista», on el teu objectiu tenia la mateixa mida que els altres.]=],
        },
    },
    changed = {
        {
            enUS = [=[**Nameplates: brighter health bars on enemies you have not targeted.** They were so dark that they were hard to tell from the black background of the bar. Now you can compare the health of a whole pack at a glance. The red is also a little lighter.]=],
            deDE = [=[**Namensplaketten: hellere Lebensleisten bei Gegnern, die du nicht im Ziel hast.** Sie waren so dunkel, dass sie sich kaum vom schwarzen Hintergrund der Leiste abhoben. Jetzt kannst du die Gesundheit einer ganzen Gruppe auf einen Blick vergleichen. Auch das Rot ist etwas heller.]=],
            frFR = [=[**Barres de nom : barres de vie plus lumineuses pour les ennemis que vous ne ciblez pas.** Elles étaient si sombres qu’on les distinguait mal du fond noir de la barre. Vous pouvez maintenant comparer la vie de tout un groupe d’un coup d’œil. Le rouge est aussi un peu plus clair.]=],
            esES = [=[**Placas de nombre: barras de salud más brillantes en los enemigos que no son tu objetivo.** Eran tan oscuras que costaba distinguirlas del fondo negro de la barra. Ahora puedes comparar la salud de todo un grupo de un vistazo. El rojo también es un poco más claro.]=],
            esMX = [=[**Placas de nombre: barras de salud más brillantes en los enemigos que no son tu objetivo.** Eran tan oscuras que costaba distinguirlas del fondo negro de la barra. Ahora puedes comparar la salud de todo un grupo de un vistazo. El rojo también es un poco más claro.]=],
            itIT = [=[**Barre dei nomi: barre della salute più luminose sui nemici che non sono il tuo bersaglio.** Erano così scure che si distinguevano a fatica dallo sfondo nero della barra. Ora puoi confrontare la salute di un intero gruppo a colpo d’occhio. Anche il rosso è un po’ più chiaro.]=],
            ptBR = [=[**Placas de nome: barras de vida mais claras nos inimigos que não são seu alvo.** Elas eram tão escuras que mal se distinguiam do fundo preto da barra. Agora você pode comparar a vida de um grupo inteiro num relance. O vermelho também está um pouco mais claro.]=],
            ruRU = [=[**Таблички с именами: более яркие полосы здоровья у врагов, которые не являются вашей целью.** Они были такими тёмными, что почти сливались с чёрным фоном полосы. Теперь здоровье целой группы можно сравнить с одного взгляда. Красный цвет тоже стал немного светлее.]=],
            koKR = [=[**이름표: 대상이 아닌 적의 생명력 바가 더 밝아졌습니다.** 너무 어두워서 바의 검은 배경과 구분하기 어려웠습니다. 이제 무리 전체의 생명력을 한눈에 비교할 수 있습니다. 빨간색도 조금 더 밝아졌습니다.]=],
            zhCN = [=[**姓名板：非当前目标的敌人生命条更亮。** 以前它们太暗，很难与条的黑色背景区分开。现在你可以一眼比较整群敌人的生命值。红色也稍微变亮了。]=],
            zhTW = [=[**名條：非目前目標的敵人生命條更亮。** 以前它們太暗，很難與條的黑色背景區分開。現在你可以一眼比較整群敵人的生命值。紅色也稍微變亮了。]=],
            caES = [=[**Plaques de nom: barres de salut més brillants en els enemics que no són el teu objectiu.** Eren tan fosques que costava distingir-les del fons negre de la barra. Ara pots comparar la salut de tot un grup d’un cop d’ull. El vermell també és una mica més clar.]=],
        },
    },
    fixed = {},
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
