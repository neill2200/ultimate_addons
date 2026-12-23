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
            enUS = [=[**Spell Alerts:** glowing animated crescents to the left, right and above your character while an ability is ready. The new settings page "Spell Alerts" (off by default) lets you pick the ability for each place, four looks, the colour, size, opacity and position, and has a test. Your class addon provides the abilities, so it needs a version that supports Spell Alerts.]=],
            deDE = [=[**Zauberwarnungen:** leuchtende, animierte Sicheln links, rechts und über deinem Charakter, solange eine Fähigkeit bereit ist. Auf der neuen Einstellungsseite „Zauberwarnungen“ (standardmäßig aus) wählst du die Fähigkeit für jeden Platz, eines von vier Aussehen, Farbe, Größe, Deckkraft und Position, und du kannst alles testen. Die Fähigkeiten liefert dein Klassen-Addon, es muss also eine Version sein, die Zauberwarnungen unterstützt.]=],
            frFR = [=[**Alertes de sort :** des croissants lumineux animés à gauche, à droite et au-dessus de votre personnage tant qu’une technique est prête. La nouvelle page d’options « Alertes de sort » (désactivée par défaut) permet de choisir la technique de chaque emplacement, l’une des quatre apparences, la couleur, la taille, l’opacité et la position, avec un test. Les techniques viennent de votre addon de classe : il lui faut une version qui prend en charge les alertes de sort.]=],
            esES = [=[**Alertas de hechizo:** medias lunas brillantes y animadas a la izquierda, a la derecha y encima de tu personaje mientras una facultad está lista. En la nueva página de opciones «Alertas de hechizo» (desactivada por defecto) eliges la facultad de cada lugar, uno de cuatro aspectos, el color, el tamaño, la opacidad y la posición, y puedes probarlo todo. Las facultades las aporta tu addon de clase, así que necesita una versión compatible con las alertas de hechizo.]=],
            esMX = [=[**Alertas de hechizo:** medias lunas brillantes y animadas a la izquierda, a la derecha y encima de tu personaje mientras una habilidad está lista. En la nueva página de opciones "Alertas de hechizo" (desactivada de forma predeterminada) eliges la habilidad de cada lugar, uno de cuatro aspectos, el color, el tamaño, la opacidad y la posición, y puedes probarlo todo. Las habilidades las aporta tu addon de clase, así que necesita una versión compatible con las alertas de hechizo.]=],
            itIT = [=[**Avvisi incantesimi:** mezzelune luminose e animate a sinistra, a destra e sopra il tuo personaggio finché un'abilità è pronta. Nella nuova pagina "Avvisi incantesimi" (disattivata per impostazione predefinita) scegli l'abilità per ogni posizione, uno di quattro aspetti, colore, dimensione, opacità e posizione, e puoi provare il tutto. Le abilità sono fornite dal tuo addon di classe, che deve quindi essere in una versione che supporta gli avvisi incantesimi.]=],
            ptBR = [=[**Alertas de feitiço:** crescentes brilhantes e animados à esquerda, à direita e acima do seu personagem enquanto uma habilidade está pronta. Na nova página "Alertas de feitiço" (desativada por padrão) você escolhe a habilidade de cada lugar, uma de quatro aparências, a cor, o tamanho, a opacidade e a posição, e pode testar tudo. As habilidades vêm do seu addon de classe, que precisa ser de uma versão compatível com os alertas de feitiço.]=],
            ruRU = [=[**Оповещения о способностях:** светящиеся анимированные полумесяцы слева, справа и над вашим персонажем, пока способность готова. На новой странице «Оповещения о способностях» (по умолчанию выключено) можно выбрать способность для каждого места, один из четырёх видов, цвет, размер, непрозрачность и положение, а также всё проверить. Способности предоставляет аддон вашего класса, поэтому нужна его версия с поддержкой этих оповещений.]=],
            koKR = [=[**주문 경보:** 능력이 준비된 동안 캐릭터의 왼쪽, 오른쪽, 위에 빛나는 초승달 애니메이션이 나타납니다. 새 설정 페이지 "주문 경보"(기본값: 꺼짐)에서 위치별 능력, 네 가지 모양, 색상, 크기, 불투명도, 위치를 고르고 테스트할 수 있습니다. 능력은 직업 애드온이 제공하므로 주문 경보를 지원하는 버전이 필요합니다.]=],
            zhCN = [=[**法术警报：** 技能就绪时，你的角色左侧、右侧和上方会出现发光的动态月牙。在新的设置页面“法术警报”（默认关闭）中，可以为每个位置选择技能，并选择四种外观之一、颜色、大小、不透明度和位置，还可以测试。技能由你的职业插件提供，因此需要支持法术警报的版本。]=],
            zhTW = [=[**法術警報：** 技能就緒時，你的角色左側、右側和上方會出現發光的動態月牙。在新的設定頁面「法術警報」（預設關閉）中，可以為每個位置選擇技能，並選擇四種外觀之一、顏色、大小、不透明度和位置，還可以測試。技能由你的職業插件提供，因此需要支援法術警報的版本。]=],
            caES = [=[**Alertes d’encanteri:** mitges llunes brillants i animades a l’esquerra, a la dreta i a sobre del teu personatge mentre una habilitat està a punt. A la nova pàgina «Alertes d’encanteri» (desactivada per defecte) tries l’habilitat de cada lloc, un de quatre aspectes, el color, la mida, l’opacitat i la posició, i ho pots provar tot. Les habilitats les aporta el teu addon de classe, de manera que cal una versió compatible amb les alertes d’encanteri.]=],
        },
        {
            enUS = [=[**Weapon skill: ranged weapon bar.** A bar as big as the main hand's for your bow, gun, crossbow, thrown weapon or wand. It appears only when your ranged skill goes up, unless "Always show" is on. Turn it off with "Show ranged weapon".]=],
            deDE = [=[**Waffenfertigkeit: Leiste für die Distanzwaffe.** Eine Leiste so groß wie die der Waffenhand für Bogen, Schusswaffe, Armbrust, Wurfwaffe oder Zauberstab. Sie erscheint nur, wenn deine Distanzfertigkeit steigt, außer „Immer anzeigen“ ist an. Mit „Distanzwaffe anzeigen“ schaltest du sie aus.]=],
            frFR = [=[**Compétence d’arme : barre d’arme à distance.** Une barre aussi grande que celle de la main droite pour votre arc, arme à feu, arbalète, arme de jet ou baguette. Elle n’apparaît que lorsque votre compétence à distance augmente, sauf si « Toujours afficher » est activé. « Afficher l'arme à distance » permet de la désactiver.]=],
            esES = [=[**Habilidad con armas: barra del arma a distancia.** Una barra tan grande como la de la mano derecha para tu arco, arma de fuego, ballesta, arma arrojadiza o varita. Solo aparece cuando sube tu habilidad a distancia, salvo que «Mostrar siempre» esté activado. Se desactiva con «Mostrar arma a distancia».]=],
            esMX = [=[**Habilidad con armas: barra del arma a distancia.** Una barra tan grande como la de la mano principal para tu arco, arma de fuego, ballesta, arma arrojadiza o varita. Solo aparece cuando sube tu habilidad a distancia, salvo que "Mostrar siempre" esté activado. Se desactiva con "Mostrar arma a distancia".]=],
            itIT = [=[**Abilità con le armi: barra dell'arma a distanza.** Una barra grande come quella della mano primaria per arco, arma da fuoco, balestra, arma da lancio o bacchetta. Compare solo quando la tua abilità a distanza aumenta, a meno che "Mostra sempre" non sia attivo. Si disattiva con "Mostra l'arma a distanza".]=],
            ptBR = [=[**Perícia com armas: barra da arma de longo alcance.** Uma barra do tamanho da mão principal para seu arco, arma de fogo, besta, arma de arremesso ou varinha. Ela só aparece quando sua perícia de longo alcance sobe, a não ser que "Mostrar sempre" esteja ativado. Desative-a com "Mostrar arma de longo alcance".]=],
            ruRU = [=[**Владение оружием: полоса оружия дальнего боя.** Полоса размером с полосу правой руки для лука, огнестрельного оружия, арбалета, метательного оружия или жезла. Она появляется, только когда растёт навык дальнего боя, если не включено «Показывать всегда». Отключается настройкой «Показывать оружие дальнего боя».]=],
            koKR = [=[**무기 숙련: 원거리 무기 막대.** 활, 총, 석궁, 투척 무기, 마법봉을 위한 주 장비와 같은 크기의 막대입니다. "항상 표시"가 켜져 있지 않으면 원거리 숙련도가 오를 때만 나타납니다. "원거리 무기 표시"에서 끌 수 있습니다.]=],
            zhCN = [=[**武器技能：远程武器条。** 为弓、枪、弩、投掷武器或魔杖显示一条与主手同样大小的条。除非开启“始终显示”，否则只在远程技能提升时出现。可通过“显示远程武器”关闭。]=],
            zhTW = [=[**武器技能：遠程武器條。** 為弓、槍、弩、投擲武器或魔杖顯示一條與主手同樣大小的條。除非開啟「一律顯示」，否則只在遠程技能提升時出現。可透過「顯示遠程武器」關閉。]=],
            caES = [=[**Habilitat amb armes: barra de l’arma a distància.** Una barra tan gran com la de la mà principal per a l’arc, l’arma de foc, la ballesta, l’arma llancívola o la vareta. Només apareix quan puja la teva habilitat a distància, tret que «Mostra sempre» estigui activat. Es desactiva amb «Mostra l'arma a distància».]=],
        },
    },
    changed = {},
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
