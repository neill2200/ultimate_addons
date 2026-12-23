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
    changed = {
        {
            enUS = [=[With **"Game default"** picked, Ultimate Combat no longer changes the game's combat text font settings at all. Switching back to "Game default" after picking a font puts the game's own font, outline and letter spacing back.]=],
            deDE = [=[Mit **„Spielstandard“** verändert Ultimate Combat die Kampftext-Schriftart des Spiels überhaupt nicht mehr. Wechselst du nach einer gewählten Schriftart zurück zu „Spielstandard“, werden Schriftart, Umriss und Buchstabenabstand des Spiels wiederhergestellt.]=],
            frFR = [=[Avec **« Police du jeu »**, Ultimate Combat ne modifie plus du tout les réglages de police du texte de combat du jeu. Revenir à « Police du jeu » après avoir choisi une police rétablit la police, le contour et l’espacement d’origine du jeu.]=],
            esES = [=[Con **«Predeterminada del juego»**, Ultimate Combat ya no modifica en absoluto la fuente del texto de combate del juego. Volver a «Predeterminada del juego» tras elegir una fuente restaura la fuente, el contorno y el espaciado propios del juego.]=],
            esMX = [=[Con **"Predeterminada del juego"**, Ultimate Combat ya no modifica para nada la fuente del texto de combate del juego. Volver a "Predeterminada del juego" después de elegir una fuente restaura la fuente, el contorno y el espaciado propios del juego.]=],
            itIT = [=[Con **"Predefinito del gioco"**, Ultimate Combat non modifica più in alcun modo il carattere del testo di combattimento del gioco. Tornare a "Predefinito del gioco" dopo aver scelto un carattere ripristina il carattere, il contorno e la spaziatura originali del gioco.]=],
            ptBR = [=[Com **"Padrão do jogo"**, o Ultimate Combat não altera mais nada na fonte do texto de combate do jogo. Voltar para "Padrão do jogo" depois de escolher uma fonte restaura a fonte, o contorno e o espaçamento originais do jogo.]=],
            ruRU = [=[С **«Шрифт игры»** Ultimate Combat больше совсем не меняет настройки шрифта текста боя игры. Если после выбора шрифта вернуться к «Шрифт игры», шрифт, контур и расстояние между буквами игры восстанавливаются.]=],
            koKR = [=[**"게임 기본값"**을 고르면 Ultimate Combat은 게임의 전투 문자 글꼴 설정을 전혀 바꾸지 않습니다. 글꼴을 고른 뒤 "게임 기본값"으로 돌아가면 게임 원래의 글꼴, 외곽선, 글자 간격이 복원됩니다.]=],
            zhCN = [=[选择 **“游戏默认”** 时，Ultimate Combat 完全不再改动游戏的战斗文字字体设置。选过字体后再切回“游戏默认”，会恢复游戏原本的字体、描边和字距。]=],
            zhTW = [=[選擇 **「遊戲預設」** 時，Ultimate Combat 完全不再更動遊戲的戰鬥文字字型設定。選過字型後再切回「遊戲預設」，會恢復遊戲原本的字型、描邊和字距。]=],
            caES = [=[Amb **«Predeterminada del joc»**, Ultimate Combat ja no modifica gens la font del text de combat del joc. Tornar a «Predeterminada del joc» després de triar una font restaura la font, el contorn i l’espaiat propis del joc.]=],
        },
    },
    fixed = {
        {
            enUS = [=[**Combat text over your own character spread its letters wide apart** with a font picked (for example "Combat"). It now shows in the picked font at its normal size with normal letter spacing.]=],
            deDE = [=[**Der Kampftext über deinem Charakter hatte weit auseinandergezogene Buchstaben**, wenn eine Schriftart gewählt war (zum Beispiel „Kampf“). Er erscheint jetzt in der gewählten Schriftart in normaler Größe und mit normalem Buchstabenabstand.]=],
            frFR = [=[**Le texte de combat au-dessus de votre personnage avait des lettres très espacées** avec une police choisie (par exemple « Combat »). Il s’affiche maintenant dans la police choisie, à sa taille normale et avec un espacement normal.]=],
            esES = [=[**El texto de combate sobre tu personaje separaba mucho sus letras** con una fuente elegida (por ejemplo «Combate»). Ahora se muestra con la fuente elegida, a su tamaño normal y con el espaciado normal entre letras.]=],
            esMX = [=[**El texto de combate sobre tu personaje separaba mucho sus letras** con una fuente elegida (por ejemplo "Combate"). Ahora se muestra con la fuente elegida, en su tamaño normal y con el espaciado normal entre letras.]=],
            itIT = [=[**Il testo di combattimento sopra il tuo personaggio aveva le lettere molto distanziate** con un carattere scelto (per esempio "Combattimento"). Ora appare nel carattere scelto, alla dimensione normale e con la spaziatura normale.]=],
            ptBR = [=[**O texto de combate sobre o seu personagem espalhava muito as letras** com uma fonte escolhida (por exemplo "Combate"). Agora ele aparece na fonte escolhida, no tamanho normal e com o espaçamento normal entre as letras.]=],
            ruRU = [=[**В тексте боя над вашим персонажем буквы стояли далеко друг от друга**, если был выбран шрифт (например «Боевой»). Теперь он показывается выбранным шрифтом обычного размера и с обычным расстоянием между буквами.]=],
            koKR = [=[**글꼴을 고르면 내 캐릭터 위 전투 문자의 글자 사이가 넓게 벌어졌습니다** (예: "전투"). 이제 고른 글꼴로 원래 크기와 원래 글자 간격으로 표시됩니다.]=],
            zhCN = [=[**选择字体后（例如“战斗”），你角色上方的战斗文字字母间距很大。** 现在它会以所选字体、正常大小和正常字距显示。]=],
            zhTW = [=[**選擇字型後（例如「戰鬥」），你角色上方的戰鬥文字字母間距很大。** 現在它會以所選字型、正常大小和正常字距顯示。]=],
            caES = [=[**El text de combat sobre el teu personatge separava molt les lletres** amb una font triada (per exemple «Combat»). Ara es mostra amb la font triada, a la mida normal i amb l’espaiat normal entre lletres.]=],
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
