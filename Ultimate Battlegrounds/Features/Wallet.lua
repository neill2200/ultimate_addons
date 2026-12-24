-- Ultimate Battlegrounds - Wallet
-- The panel shows your honor and how many marks (tokens) of each
-- battleground you carry in your bags (inside a battleground while the
-- PvP gear is shown), and
-- outside a battleground your reputation with each battleground's faction. Hover a mark or honor for the game's own tooltip.

local _, UBG = ...

local M = {
    defaults = {
        enabled = true,
        currency = true, -- honor and marks
        rep = true,      -- the reputation bars
        hideExalted = false, -- leave out factions already at Exalted
        markAlert = true, -- a message on screen when a mark reaches MARK_ALERT
    },
}

local frame
local ROW_H = 24
local ICON = 18

-- The marks of honor (item ids; Darkspear Islands' is Forever's own)
local TOKENS = {
    { key = "WSG", item = 20558 },
    { key = "AB", item = 20559 },
    { key = "AV", item = 20560 },
    { key = "DI", item = 274895 },
}
local HONOR_IDS = { 1901, 1792 } -- honor in the classic and the modern game

local function Outside() return UBG.bg == nil end

---------------------------------------------------------------------------
-- Reading the game
---------------------------------------------------------------------------

local function CurrencyInfo(id)
    if not (C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo) then return end
    local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
    if ok and type(info) == "table" and info.name and info.name ~= "" then return info end
end

-- { count, icon, currency = id } or nil
local honorID
local function Honor()
    if not honorID then
        -- the currency list first (named like the game's own "Honor")
        local want = _G.HONOR or "Honor"
        local C = C_CurrencyInfo
        if C and C.GetCurrencyListSize and C.GetCurrencyListInfo and C.GetCurrencyListLink then
            local ok, n = pcall(C.GetCurrencyListSize)
            for i = 1, (ok and tonumber(n) or 0) do
                local ok2, info = pcall(C.GetCurrencyListInfo, i)
                if ok2 and info and not info.isHeader and info.name == want then
                    local ok3, link = pcall(C.GetCurrencyListLink, i)
                    local id = ok3 and link and tonumber(link:match("currency:(%d+)"))
                    if id then honorID = id; break end
                end
            end
        end
        if not honorID then
            for _, id in ipairs(HONOR_IDS) do
                if CurrencyInfo(id) then honorID = id; break end
            end
        end
    end
    local info = honorID and CurrencyInfo(honorID)
    if info then return { count = UBG.Clean(info.quantity) or 0, icon = info.iconFileID, currency = honorID } end
    -- older clients
    if GetHonorCurrency then
        local ok, v = pcall(GetHonorCurrency)
        if ok and v then
            local faction = UBG.PlayerFaction and UBG.PlayerFaction() or "Alliance"
            return { count = UBG.Clean(v) or 0, icon = "Interface\\PVPFrame\\PVP-Currency-" .. faction }
        end
    end
end

local function ItemCount(id)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not fn then return 0 end
    local ok, n = pcall(fn, id)
    return ok and UBG.Clean(n) or 0
end

local function ItemIcon(id)
    local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if not fn then return end
    local ok, icon = pcall(fn, id)
    return ok and icon or nil
end

-- Reputation with a battleground's faction (your side), or nil
local function ReadRep(key)
    local ms = UBG.modules.MatchStats
    if key == "DI" and ms and ms.FindDIFaction then ms.FindDIFaction() end
    local ids = ms and ms.REP_FACTIONS and ms.REP_FACTIONS[key]
    local side = UBG.Clean(UBG.Call(UnitFactionGroup, "player"))
    local id = ids and side and ids[side]
    if not id then return end
    local name, reaction, low, high, value
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, d = pcall(C_Reputation.GetFactionDataByID, id)
        if ok and type(d) == "table" then
            name, reaction, low, high, value = d.name, d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding
        end
    end
    if not name and GetFactionInfoByID then
        local ok, n, _, st, bmin, bmax, bval = pcall(GetFactionInfoByID, id)
        if ok then name, reaction, low, high, value = n, st, bmin, bmax, bval end
    end
    name, reaction, low, high, value = UBG.Clean(name), UBG.Clean(reaction), UBG.Clean(low), UBG.Clean(high), UBG.Clean(value)
    if type(name) ~= "string" or name == "" or type(reaction) ~= "number" then return end
    local out = { name = name, reaction = reaction, standing = _G["FACTION_STANDING_LABEL" .. reaction] or "?", id = id }
    if type(low) == "number" and type(high) == "number" and type(value) == "number" and high > low then
        out.cur, out.max = value - low, high - low
    end
    return out
end

-- What to show: honor, then each battleground's token
local function Entries()
    local list = {}
    local h = M.db.currency and Honor()
    if h then list[#list + 1] = { icon = h.icon, count = h.count, currency = h.currency } end
    for _, t in ipairs(TOKENS) do
        local id = t.item
        do
            local icon = ItemIcon(id) or "Interface\\Icons\\INV_Misc_QuestionMark"
            if M.db.currency then list[#list + 1] = { icon = icon, count = ItemCount(id), item = id } end
            local rep = M.db.rep and not UBG.gearMode and Outside() and ReadRep(t.key)
            if rep and M.db.hideExalted and rep.reaction >= 8 then rep = nil end
            if rep then
                rep.icon = icon
                list.reps = list.reps or {}
                list.reps[#list.reps + 1] = rep
            end
        end
    end
    return list
end

---------------------------------------------------------------------------
-- The panel part
---------------------------------------------------------------------------

local function ShowTip(c)
    if not c.entry then return end
    GameTooltip:SetOwner(c, "ANCHOR_BOTTOM")
    if c.entry.currency and GameTooltip.SetCurrencyByID then
        pcall(GameTooltip.SetCurrencyByID, GameTooltip, c.entry.currency)
    elseif c.entry.item then
        pcall(GameTooltip.SetItemByID, GameTooltip, c.entry.item)
    end
    GameTooltip:Show()
end

local function Cell(i)
    local c = frame.cells[i]
    if c then return c end
    c = CreateFrame("Frame", nil, frame)
    c:SetHeight(ROW_H)
    c:EnableMouse(true)
    c:SetScript("OnEnter", ShowTip)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(ICON, ICON)
    c.icon:SetPoint("LEFT", 0, 0)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.text:SetPoint("LEFT", c.icon, "RIGHT", 4, 0)
    c.text:SetWordWrap(false)
    frame.cells[i] = c
    return c
end

local BAR_H = 18
-- names too long for the bar
local SHORT = { [2799] = "Theramore Exp. Force" } -- by faction id (Theramore Expeditionary Force)
local function Bar(i)
    local b = frame.bars[i]
    if b then return b end
    b = CreateFrame("Frame", nil, frame)
    b:SetHeight(BAR_H)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(BAR_H - 2, BAR_H - 2)
    b.icon:SetPoint("LEFT", 0, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.bar = CreateFrame("StatusBar", nil, b)
    b.bar:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 4, 0)
    b.bar:SetPoint("BOTTOMRIGHT", 0, 1)
    b.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    b.bar:SetMinMaxValues(0, 1)
    b.bar.bg = b.bar:CreateTexture(nil, "BACKGROUND")
    b.bar.bg:SetAllPoints()
    b.bar.bg:SetColorTexture(0, 0, 0, 0.5)
    -- the faction on the left, the progress on the right
    b.value = b.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.value:SetPoint("RIGHT", -4, 0)
    b.value:SetJustifyH("RIGHT")
    b.value:SetWordWrap(false)
    b.text = b.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 4, 0)
    b.text:SetPoint("RIGHT", b.value, "LEFT", -6, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    frame.bars[i] = b
    return b
end

-- Side by side, centred, in one row (narrower gaps when needed; a second
-- row only if even that doesn't fit)
local function Show(list)
    local width = frame:GetWidth() or 240
    local widths, total = {}, 0
    for i, e in ipairs(list) do
        local c = Cell(i)
        c.entry = e
        pcall(c.icon.SetTexture, c.icon, e.icon)
        c.text:SetText(BreakUpLargeNumbers and BreakUpLargeNumbers(e.count or 0) or tostring(e.count or 0))
        -- green: enough marks to exchange for honor
        if e.item and (e.count or 0) >= M.MARK_ALERT then c.text:SetTextColor(0.3, 1, 0.3)
        else c.text:SetTextColor(1, (e.count or 0) > 0 and 0.82 or 0.5, (e.count or 0) > 0 and 0 or 0.5) end
        local cw = ICON + 4 + math.ceil(c.text:GetStringWidth() or 20)
        c:SetWidth(cw)
        widths[i] = cw
        total = total + cw
        c:Show()
    end
    for i = #list + 1, #frame.cells do frame.cells[i]:Hide() end
    -- one row: the gaps shrink (14 down to 4) before anything wraps
    local n, gap = #list, 14
    if n > 1 then gap = math.max(4, math.min(14, math.floor((width - 12 - total) / (n - 1)))) end
    local perRow = n
    while perRow > 1 do
        local w = 0
        for i = 1, perRow do w = w + widths[i] end
        if w + gap * (perRow - 1) <= width - 12 then break end
        perRow = perRow - 1
    end
    local rows = math.max(1, math.ceil(n / perRow))
    for r = 1, rows do
        local first, last = (r - 1) * perRow + 1, math.min(n, r * perRow)
        local w = 0
        for i = first, last do w = w + widths[i] end
        local x = (width - w - gap * (last - first)) / 2
        for i = first, last do
            local c = frame.cells[i]
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -2 - (r - 1) * ROW_H)
            x = x + widths[i] + gap
        end
    end
    -- the reputation bars below, one per battleground
    -- honor and marks in one box, the reputation bars in a second box below
    -- (the panel shows between them, like between the honor and the gear)
    local topH = n > 0 and (rows * ROW_H + 4) or 0 -- (honor and marks can be turned off)
    local bg = frame.backdrop
    bg:ClearAllPoints()
    bg:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    bg:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    bg:SetHeight(math.max(1, topH))
    bg:SetShown(topH > 0)
    local reps = list.reps or {}
    -- a gold line between the two boxes (like the one below the wallet)
    local gapTop = topH > 0 and 12 or 0
    local ln = frame.repLine
    ln:ClearAllPoints()
    ln:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -(topH + 5))
    ln:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -(topH + 5))
    ln:SetShown(topH > 0 and #reps > 0)
    local y = topH + (#reps > 0 and (gapTop + 4) or 0)
    for i, rep in ipairs(reps) do
        local b = Bar(i)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -y)
        b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -y)
        b.icon:SetTexture(rep.icon)
        local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[rep.reaction] or { r = 0, g = 0.6, b = 0.1 }
        b.bar:SetStatusBarColor(c.r, c.g, c.b)
        b.bar:SetValue(rep.cur and rep.max > 0 and math.min(1, rep.cur / rep.max) or 1)
        -- the numbers only (the colour shows the standing); the standing's
        -- name only when there are none (Exalted)
        local value = rep.cur and (rep.cur .. "/" .. rep.max) or rep.standing
        b.value:SetText(value)
        b.text:SetText(SHORT[rep.id] or rep.name)
        -- long names and standings in other languages: a smaller font
        UBG.FitFonts({ b.text, b.value }, (b.bar:GetWidth() or 0) - 8 - 6)
        b.rep = rep
        b:Show()
        y = y + BAR_H + 3
    end
    for i = #reps + 1, #frame.bars do frame.bars[i]:Hide() end
    local rb = frame.repBg
    if #reps > 0 then
        rb:ClearAllPoints()
        rb:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -(topH + gapTop))
        rb:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        rb:Show()
        y = y - 3 + 4 -- the last bar's gap, the box's bottom edge
    else
        rb:Hide()
    end
    frame:SetHeight(y)
end

local function Create()
    frame = CreateFrame("Frame", "UltimateBattlegroundsWallet", UIParent)
    frame:SetSize(240, ROW_H + 4)
    UBG:AddBackdrop(frame, 0.45) -- (only behind honor and marks, see Show)
    frame.repBg = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    frame.repBg:SetColorTexture(0, 0, 0, 0.45)
    frame.repBg:Hide()
    frame.repLine = frame:CreateTexture(nil, "ARTWORK")
    frame.repLine:SetColorTexture(1, 0.82, 0, 0.35)
    frame.repLine:SetHeight(1)
    frame.repLine:Hide()
    frame.cells = {}
    frame.bars = {}
    frame:SetScript("OnSizeChanged", function()
        if frame:IsShown() and frame.list then Show(frame.list) end
    end)
    frame:Hide()
end

local lastShown, lastH
local function Update()
    if not frame then return end
    local show = M.enabled and not UBG.testMode and (Outside() or UBG.gearMode) and true or false
    if show then
        frame.list = Entries()
        show = #frame.list > 0 or (frame.list.reps ~= nil)
        if show then Show(frame.list) end
    end
    frame:SetShown(show)
    if lastShown ~= show or (show and lastH ~= frame:GetHeight()) then
        lastShown, lastH = show, frame:GetHeight()
        if UBG.RelayoutPanel then UBG.RelayoutPanel() end
    end
end
M.Update = Update -- for tests
M.Honor = Honor

-- A window (in the settings' look) when a mark goes up at 28 or more:
-- time to exchange them for honor. It stays until you click OK. Each time
-- the count goes up at 28 or more (28, 29, 30 ...), not at login. In combat
-- it waits until the fight is over.
M.MARK_ALERT = 28
local lastCount = {}
local alertWin, pendingLines, pendingAt = nil, {}, {}

local function AlertWindow()
    if alertWin then return alertWin end
    local Art = UBG.Art
    if not Art then return end
    local w = Art.ArtFrame(UIParent, "Frame", 12)
    _G.UltimateBattlegroundsMarkAlert = w
    w:SetSize(420, 190)
    w:SetPoint("CENTER", 0, 120)
    w:SetFrameStrata("DIALOG")
    w:SetToplevel(true)
    w:SetMovable(true)
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", function(self) self:StartMoving() end)
    w:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    w:Hide()
    local bar = Art.ArtBar(w, "Frame", "TitleBar", 30, Art.TITLE_CAP, 32, 512)
    bar:SetPoint("TOPLEFT", 64, -8)
    bar:SetPoint("TOPRIGHT", -44, -8)
    w.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    w.title:SetPoint("CENTER", w, "TOP", 0, -23)
    local close = Art.StepButton(w, "StepClose", 24)
    close:SetPoint("CENTER", w, "TOPRIGHT", -24, -23)
    close:SetFrameLevel(bar:GetFrameLevel() + 5)
    close:SetScript("OnClick", function() w:Hide() end)
    local logo = CreateFrame("Frame", nil, w)
    logo:SetSize(78, 78)
    logo:SetPoint("CENTER", w, "TOPLEFT", 20, -16)
    logo:SetFrameLevel(bar:GetFrameLevel() + 5)
    logo.tex = logo:CreateTexture(nil, "ARTWORK")
    logo.tex:SetAllPoints()
    logo.tex:SetTexture(UBG.LOGO)
    local content = Art.ArtFrame(w, "Panel", 12)
    content:SetPoint("TOPLEFT", w, "TOPLEFT", 12, -56)
    content:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -12, 52)
    w.text = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    w.text:SetPoint("TOPLEFT", 14, -12)
    w.text:SetPoint("BOTTOMRIGHT", -14, 12)
    w.text:SetJustifyH("CENTER")
    w.text:SetJustifyV("MIDDLE")
    local ok = Art.ArtButton(w, 140, 26)
    ok:SetPoint("BOTTOM", w, "BOTTOM", 0, 16)
    ok:SetText(OKAY or "OK")
    ok:SetScript("OnClick", function() w:Hide() end)
    w:SetScript("OnHide", function() wipe(pendingLines); wipe(pendingAt) end)
    alertWin = w
    return w
end

local function ShowAlert()
    if #pendingLines == 0 then return end
    if InCombatLockdown() then return end -- after the fight (PLAYER_REGEN_ENABLED)
    if UBG.bg then return end -- marks from a match: shown once you have left (BG_LEAVE)
    local w = AlertWindow()
    if not w then return end
    w.title:SetText(UBG.L.MARK_TITLE)
    w.text:SetText(table.concat(pendingLines, "\n"))
    local h = (w.text:GetStringHeight() or 14) + 24
    w:SetHeight(math.max(170, 56 + h + 52 + 8))
    w:Show()
end
M.ShowAlert = ShowAlert

local function CheckMarks()
    for _, t in ipairs(TOKENS) do
        local n = ItemCount(t.item) or 0
        local before = lastCount[t.item]
        lastCount[t.item] = n
        if M.db.markAlert ~= false and before and n > before and n >= M.MARK_ALERT then
            local name = UBG.Clean(UBG.Call(C_Item and C_Item.GetItemNameByID or GetItemInfo, t.item)) or ""
            local icon = ItemIcon(t.item)
            local line = string.format(UBG.L.MARK_ALERT, n, (icon and ("|T" .. icon .. ":16|t ") or "") .. name)
            -- one line per mark (a newer count of the same mark replaces it)
            local i = pendingAt[t.item]
            if not (i and pendingLines[i]) then i = #pendingLines + 1; pendingAt[t.item] = i end
            pendingLines[i] = line
            UBG:Log("Mark alert: " .. name .. " " .. n)
            ShowAlert()
        end
    end
end
M.CheckMarks = CheckMarks

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then ShowAlert(); return end -- waited for the fight
    -- the bags settle a moment after the event
    C_Timer.After(0.2, function() Update(); CheckMarks() end)
end)

function M:Enable()
    if not frame then Create() end
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "CURRENCY_DISPLAY_UPDATE",
                         "HONOR_CURRENCY_UPDATE", "GET_ITEM_INFO_RECEIVED",
                         "UPDATE_FACTION", "PLAYER_REGEN_ENABLED" }) do
        pcall(events.RegisterEvent, events, e)
    end
    UBG:On("BG_ENTER", Update)
    UBG:On("BG_LEAVE", function()
        Update()
        -- the marks won in the match: a moment after you are out
        C_Timer.After(2, ShowAlert)
    end)
    Update()
    CheckMarks() -- (only notes the counts)
end

function M:Disable()
    events:UnregisterAllEvents()
    if frame then frame:Hide() end
    if UBG.RelayoutPanel then UBG.RelayoutPanel() end
end

function M:SetTest() Update() end
function M:ApplySettings() Update() end

UBG:RegisterModule("Wallet", M)
