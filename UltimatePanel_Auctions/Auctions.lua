----------------------------------------------------------------------
-- UP: Auctions
-- Remembers the active auctions of every character (with their time left).
-- The auction house only tells a time band (<30m, 30m-2h, 2h-8h, 8h-24h), so the
-- addon keeps an estimate of when each auction ends and refines it with every look.
-- If you post an auction with the addon loaded, the exact end time is known.
-- Tooltip: number of active auctions per character. Click: list window.
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local A = {
    key = "auctions",
    name = "UP: Auctions",
    order = 7,
    icon = "Interface\\Icons\\ability_paladin_hammeroftherighteous",
    tooltipBar = true,
    tooltipSide = true,
    charList = true,   -- lists characters: gets the server filter setting
}
ns.Auctions = A

local function Cfg() return ns.db and ns.db.auc end

-- seconds of the four time bands of the auction house: short (<30m), medium (<2h), long (<8h), very long (<24h)
local BANDS = { { 0, 1800 }, { 1800, 7200 }, { 7200, 28800 }, { 28800, 86400 } }

---------------------------------------------------------------- Helpers
local function FmtTime(sec)
    sec = math.max(0, sec)
    if sec < 60 then return "<1m" end
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    if h > 0 then return string.format("%dh %02dm", h, m) end
    return string.format("%dm", m)
end

local function FmtMoney(copper)
    copper = copper or 0
    if copper <= 0 then return "-" end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "|cffffd700g|r" end
    if s > 0 then out[#out + 1] = s .. "|cffc0c0c0s|r" end
    if c > 0 or #out == 0 then out[#out + 1] = c .. "|cffeda55fc|r" end
    return table.concat(out, " ")
end

local function ColorName(rec)
    return "|cff" .. ns.ClassColorHex(rec.class) .. (rec.name or "?") .. "|r"
end

local function SortedChars()
    local list = {}
    for key, rec in ns.FactionChars(Cfg().chars, "auctions") do list[#list + 1] = { key = key, rec = rec } end
    table.sort(list, function(a, b) return (a.rec.name or "") < (b.rec.name or "") end)
    return list
end

-- the character's own record
local function Current()
    local c = Cfg()
    if not c then return end
    local key, name, realm = ns.GetCharKey()
    local _, class = UnitClass("player")
    local rec = c.chars[key]
    if not rec then
        rec = { items = {} }
        c.chars[key] = rec
    end
    rec.name, rec.realm, rec.class = name, realm, class
    local _, raceFile = UnitRace("player")
    rec.raceFile, rec.sex = raceFile, UnitSex("player")
    rec.items = rec.items or {}
    return rec
end

-- remove auctions whose end time has passed; returns the number of active ones
local function Prune(rec)
    local now = time()
    local kept = {}
    for _, it in ipairs(rec.items) do
        if it.hi > now then kept[#kept + 1] = it end
    end
    rec.items = kept
    return #kept
end

local function ActiveCount(rec)
    local n, now = 0, time()
    for _, it in ipairs(rec.items or {}) do
        if it.hi > now then n = n + 1 end
    end
    return n
end

---------------------------------------------------------------- Posting (exact end time)
local pending = {}   -- auctions posted in this session that are not yet seen in the owner list

if PostAuction then
    hooksecurefunc("PostAuction", function(minBid, buyout, runTime, stackSize, numStacks)
        local hours = (runTime == 1 and 2) or (runTime == 2 and 8) or 24
        for _ = 1, (numStacks or 1) do
            pending[#pending + 1] = { at = time(), dur = hours * 3600, minBid = minBid, buyout = buyout or 0, count = stackSize or 1 }
        end
        if A.Resync then A.Resync() end
    end)
end

-- newer auction house API: C_AuctionHouse.PostItem(item, duration, quantity, bid, buyout)
--                           C_AuctionHouse.PostCommodity(item, duration, quantity, unitPrice)
local function DurationSeconds(d) return ((d == 1 and 2) or (d == 2 and 8) or 24) * 3600 end
if C_AuctionHouse and C_AuctionHouse.PostItem then
    hooksecurefunc(C_AuctionHouse, "PostItem", function(_, duration, quantity, bid, buyout)
        pending[#pending + 1] = { at = time(), dur = DurationSeconds(duration), minBid = bid or 0, buyout = buyout or 0, count = quantity or 1 }
        if A.Resync then A.Resync() end
    end)
end
if C_AuctionHouse and C_AuctionHouse.PostCommodity then
    hooksecurefunc(C_AuctionHouse, "PostCommodity", function(_, duration, quantity, unitPrice)
        pending[#pending + 1] = { at = time(), dur = DurationSeconds(duration), minBid = unitPrice or 0, buyout = unitPrice or 0, count = quantity or 1 }
        if A.Resync then A.Resync() end
    end)
end

local function TakePending(count, minBid, buyout)
    local now = time()
    for i = #pending, 1, -1 do
        if now - pending[i].at > 900 then table.remove(pending, i) end
    end
    for i, p in ipairs(pending) do
        if p.count == count and ((buyout and buyout > 0 and p.buyout == buyout) or ((not buyout or buyout == 0) and p.minBid == minBid)) then
            table.remove(pending, i)
            return p
        end
    end
end

---------------------------------------------------------------- Scanning the auction house
-- returns a list of { name, link, icon, count, minBid, buyout, band } of the character's own active auctions
local function ReadOwned()
    local list = {}
    if GetNumAuctionItems and GetAuctionItemInfo then
        local n = GetNumAuctionItems("owner") or 0
        for i = 1, n do
            local r = { GetAuctionItemInfo("owner", i) }
            local minBid, buyout, saleStatus
            if type(r[7]) == "string" then
                -- name, texture, count, quality, canUse, level, levelColHeader, minBid, minIncrement, buyout, ... saleStatus (16)
                minBid, buyout, saleStatus = r[8], r[10], r[16]
            else
                -- older layout without levelColHeader: ..., level, minBid, minIncrement, buyout, ..., saleStatus (13)
                minBid, buyout, saleStatus = r[7], r[9], r[13]
            end
            if r[1] and saleStatus ~= 1 then
                list[#list + 1] = {
                    name = r[1], icon = r[2], count = r[3] or 1, minBid = minBid or 0, buyout = buyout or 0,
                    link = GetAuctionItemLink and GetAuctionItemLink("owner", i),
                    band = GetAuctionItemTimeLeft and GetAuctionItemTimeLeft("owner", i) or 4,
                }
            end
        end
    elseif C_AuctionHouse and C_AuctionHouse.GetNumOwnedAuctions and C_AuctionHouse.GetOwnedAuctionInfo then
        for i = 1, C_AuctionHouse.GetNumOwnedAuctions() or 0 do
            local info = C_AuctionHouse.GetOwnedAuctionInfo(i)
            if info and info.status ~= 1 then
                local id = info.itemKey and info.itemKey.itemID
                local link = info.itemLink
                local name = link and link:match("%[(.-)%]")
                if not name and id then
                    name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and (GetItemInfo(id)))
                end
                if not name and id and C_Item and C_Item.RequestLoadItemDataByID then
                    C_Item.RequestLoadItemDataByID(id)       -- name is filled in by a later scan
                    C_Timer.After(2, function() if A.Resync then A.Resync() end end)
                end
                if not link and id then
                    link = (GetItemInfo and select(2, GetItemInfo(id))) or ("item:" .. id)
                end
                local icon = id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
                list[#list + 1] = {
                    name = name or "?", id = id, icon = icon, count = info.quantity or 1, minBid = info.bidAmount or 0,
                    buyout = info.buyoutAmount or 0, link = link, band = (info.timeLeft or 3) + 1,
                    secs = (type(info.timeLeftSeconds) == "number" and info.timeLeftSeconds > 0) and info.timeLeftSeconds or nil,
                }
            end
        end
    end
    return list
end

local function Sig(it) return tostring(it.id or it.name) .. "|" .. it.count .. "|" .. it.minBid .. "|" .. it.buyout end

local function ScanOwned()
    local rec = Current()
    if not rec then return end
    local ok, current = pcall(ReadOwned)
    if not ok then return end
    local now = time()
    local old = rec.items
    local items = {}
    for _, it in ipairs(current) do
        local band = BANDS[it.band] or BANDS[4]
        local sig = Sig(it)
        local entry
        -- the same auction as in the last scan?
        for i, o in ipairs(old) do
            if o.sig == sig then entry = o; table.remove(old, i); break end
        end
        if entry then
            if it.secs then
                -- the auction house reports the exact time left: use it
                entry.exact = true
                entry.lo, entry.hi = now + it.secs, now + it.secs
            elseif not entry.exact then
                entry.lo = math.max(entry.lo, now + band[1])
                entry.hi = math.min(entry.hi, now + band[2])
                if entry.lo > entry.hi then entry.lo, entry.hi = now + band[1], now + band[2] end
            end
            entry.link, entry.icon = it.link or entry.link, it.icon or entry.icon
            if it.name ~= "?" then entry.name = it.name end
        else
            entry = { name = it.name, id = it.id, link = it.link, icon = it.icon, count = it.count, minBid = it.minBid,
                      buyout = it.buyout, sig = sig }
            local p = TakePending(it.count, it.minBid, it.buyout)
            if it.secs then
                entry.exact = true
                entry.lo, entry.hi = now + it.secs, now + it.secs
                if p then entry.posted, entry.dur = p.at, p.dur end
            elseif p then
                entry.exact = true
                entry.posted, entry.dur = p.at, p.dur
                entry.lo, entry.hi = p.at + p.dur, p.at + p.dur
            else
                entry.lo, entry.hi = now + band[1], now + band[2]
            end
        end
        items[#items + 1] = entry
    end
    rec.items = items
    rec.scanned = now
    Prune(rec)
    if A.debug then print("|cff33ccffUP auc:|r scan found " .. #current .. " auctions, " .. #rec.items .. " stored") end
    if ns.ready then ns.Refresh() end
    if A.UpdateWindow then A.UpdateWindow() end
end

local function RequestOwned()
    if GetOwnerAuctionItems then pcall(GetOwnerAuctionItems) end
    if C_AuctionHouse and C_AuctionHouse.QueryOwnedAuctions then pcall(C_AuctionHouse.QueryOwnedAuctions, {}) end
end

-- ask the auction house for the own auctions again and record them (also right after posting one)
function A.Resync()
    C_Timer.After(0.5, function() RequestOwned(); ScanOwned() end)
    C_Timer.After(1.5, function() RequestOwned(); ScanOwned() end)
    C_Timer.After(3, ScanOwned)
end

ns.RegisterEvent("AUCTION_MULTISELL_UPDATE", function() A.Resync() end)
ns.RegisterEvent("AUCTION_HOUSE_AUCTION_CREATED", function() A.Resync() end)
ns.RegisterEvent("UI_INFO_MESSAGE", function(_, _, msg)
    if ERR_AUCTION_STARTED and msg == ERR_AUCTION_STARTED then A.Resync() end
end)
ns.RegisterEvent("AUCTION_HOUSE_SHOW", function() RequestOwned(); C_Timer.After(1, ScanOwned) end)
ns.RegisterEvent("AUCTION_OWNED_LIST_UPDATE", ScanOwned)
ns.RegisterEvent("OWNED_AUCTIONS_UPDATED", ScanOwned)

-- while the auction house is open, ask for the own auctions regularly so the times stay in step with
-- what its Auctions tab shows
C_Timer.NewTicker(10, function()
    local open = (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())
    if open and ns.ready then RequestOwned(); C_Timer.After(1, ScanOwned) end
end)

-- Auctions stay stored when a character logs in again: they disappear when their timer runs out, and
-- opening the auction house refreshes the list (sold auctions are dropped then).

---------------------------------------------------------------- Panel
function A.OnInit()
    ns.db.auc = ns.db.auc or {}
    ns.db.auc.chars = ns.db.auc.chars or {}
    Current()
    for _, item in ipairs(SortedChars()) do Prune(item.rec) end
    -- drop auctions that ended while nothing was running
    C_Timer.NewTicker(30, function()
        if not Cfg() then return end
        local changed = false
        for _, item in ipairs(SortedChars()) do
            local before = #item.rec.items
            if Prune(item.rec) ~= before then changed = true end
        end
        if changed and ns.ready then ns.Refresh() end
        if A.UpdateWindow then A.UpdateWindow() end
    end)
end

local function Counts()
    local mine, total = 0, 0
    local cfg = Cfg()
    if not cfg then return 0, 0 end
    local myKey = ns.GetCharKey()
    for key, rec in ns.FactionChars(cfg.chars, "auctions") do
        local n = ActiveCount(rec)
        total = total + n
        if key == myKey then mine = n end
    end
    return mine, total
end

function A.GetText()
    local _, total = Counts()
    return L["Auctions"] .. ": " .. total
end

function A.GetSideText()
    local _, total = Counts()
    return tostring(total)
end

function A.Tooltip(_, tt)
    tt:AddLine("UP: Auctions", 1, 0.82, 0)
    local total = 0
    local myRealm = GetRealmName()
    for _, item in ipairs(SortedChars()) do
        local rec = item.rec
        local n = ActiveCount(rec)
        total = total + n
        local label = ColorName(rec)
        if rec.realm ~= myRealm then label = label .. " |cff888888(" .. rec.realm .. ")|r" end
        tt:AddDoubleLine(label, tostring(n), 1, 1, 1, 1, 1, 1)
    end
    tt:AddLine(" ")
    tt:AddDoubleLine(L["Total"], tostring(total), 1, 0.82, 0, 1, 1, 1)
    tt:AddLine(" ")
    tt:AddLine("|cff9d9d9d" .. L["Click to open the auction list"] .. "|r")
end

---------------------------------------------------------------- Window
local GetAtlasInfo = (C_Texture and C_Texture.GetAtlasInfo) or _G.GetAtlasInfo

local function SetRaceIcon(tex, rec, key)
    -- characters stored before the race was recorded: take it from the bag data if available
    local raceFile, sex = rec.raceFile, rec.sex
    if not raceFile and ns.db.bags and ns.db.bags.chars and ns.db.bags.chars[key] then
        raceFile, sex = ns.db.bags.chars[key].raceFile, ns.db.bags.chars[key].sex
    end
    local race = raceFile and raceFile:lower()
    if race == "scourge" then race = "undead" end
    local gender = (sex == 3) and "female" or "male"
    if race and GetAtlasInfo then
        for _, atlas in ipairs({ "raceicon-" .. race .. "-" .. gender, "raceicon128-" .. race .. "-" .. gender }) do
            if GetAtlasInfo(atlas) then
                tex:SetTexCoord(0, 1, 0, 1)
                tex:SetAtlas(atlas)
                return
            end
        end
    end
    if rec.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[rec.class] then
        tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        tex:SetTexCoord(unpack(CLASS_ICON_TCOORDS[rec.class]))
    else
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
end

local heads = {}
local win, rowScroll, charButtons, rowButtons = nil, nil, {}, {}
local charContent, rowContent, header, subText, emptyText
local selectedKey

local function RemainingText(it)
    local left = it.hi - time()
    if it.exact then return FmtTime(left) end
    return L["up to %s"]:format(FmtTime(left))
end

function A.UpdateWindow()
    if not (win and win:IsShown()) then return end
    for _, h in ipairs(heads) do h[1]:SetText(L[h[2]]) end   -- the language may have changed since the window was built
    local list = SortedChars()
    local function InList(k) for _, it in ipairs(list) do if it.key == k then return true end end end
    if not selectedKey or not InList(selectedKey) then
        local cur = ns.GetCharKey()
        selectedKey = InList(cur) and cur or (list[1] and list[1].key)
    end

    -- character list
    for i, item in ipairs(list) do
        local b = charButtons[i]
        if not b then
            b = CreateFrame("Button", nil, charContent)
            b:SetSize(190, 26)
            b.sel = b:CreateTexture(nil, "BACKGROUND")
            b.sel:SetAllPoints()
            b.sel:SetColorTexture(1, 0.82, 0, 0.18)
            b.hl = b:CreateTexture(nil, "HIGHLIGHT")
            b.hl:SetAllPoints()
            b.hl:SetColorTexture(1, 1, 1, 0.1)
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetSize(20, 20)
            b.icon:SetPoint("LEFT", 3, 0)
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
            b.text:SetPoint("RIGHT", -2, 0)
            b.text:SetJustifyH("LEFT")
            b.text:SetWordWrap(false)
            b:SetScript("OnClick", function(self) selectedKey = self.key; A.UpdateWindow() end)
            charButtons[i] = b
        end
        b.key = item.key
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", charContent, "TOPLEFT", 0, -(i - 1) * 28)
        SetRaceIcon(b.icon, item.rec, item.key)
        b.text:SetText(ColorName(item.rec) .. " |cff888888(" .. ActiveCount(item.rec) .. ")|r")
        b.sel:SetShown(item.key == selectedKey)
        b:Show()
    end
    for i = #list + 1, #charButtons do charButtons[i]:Hide() end
    charContent:SetSize(190, math.max(1, #list * 28))

    -- selected character
    local rec = selectedKey and Cfg().chars[selectedKey]
    local items = {}
    if rec then
        for _, it in ipairs(rec.items) do if it.hi > time() then items[#items + 1] = it end end
        table.sort(items, function(a, b) return a.hi < b.hi end)
        header:SetText(ColorName(rec))
        subText:SetText(rec.scanned and (L["Last recorded:"] .. " " .. date("%Y-%m-%d %H:%M", rec.scanned)) or "")
    else
        header:SetText("")
        subText:SetText("")
    end
    emptyText:SetShown(rec ~= nil and #items == 0)
    if rec and #items == 0 then
        emptyText:SetText(rec.scanned and L["No active auctions"] or L["Open the auction house to record this character's auctions"])
    end

    local rowW = (rowScroll and rowScroll:GetWidth() or 0)
    if rowW < 300 then rowW = 590 end
    for i, it in ipairs(items) do
        local r = rowButtons[i]
        if not r then
            r = CreateFrame("Button", nil, rowContent)
            r:SetHeight(30)
            r.hl = r:CreateTexture(nil, "HIGHLIGHT")
            r.hl:SetAllPoints()
            r.hl:SetColorTexture(1, 1, 1, 0.08)
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(24, 24)
            r.icon:SetPoint("LEFT", 4, 0)
            r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            local function Col(template, off, w, justify)
                local fs = r:CreateFontString(nil, "OVERLAY", template)
                fs:SetPoint("RIGHT", r, "RIGHT", -off, 0)
                fs:SetWidth(w)
                fs:SetJustifyH(justify)
                fs:SetWordWrap(false)
                return fs
            end
            -- columns are anchored to the right edge so the item name takes the extra width
            r.time   = Col("GameFontNormalSmall", 6, 102, "RIGHT")
            r.dur    = Col("GameFontHighlightSmall", 112, 66, "LEFT")
            r.posted = Col("GameFontHighlightSmall", 182, 82, "LEFT")
            r.price  = Col("GameFontHighlightSmall", 268, 95, "RIGHT")
            r.name   = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            r.name:SetPoint("LEFT", r, "LEFT", 36, 0)
            r.name:SetPoint("RIGHT", r, "RIGHT", -367, 0)
            r.name:SetJustifyH("LEFT")
            r.name:SetWordWrap(false)
            r:SetScript("OnEnter", function(self)
                if self.link then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetHyperlink(self.link)
                    GameTooltip:Show()
                end
            end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
            r:SetScript("OnClick", function(self)
                if self.link and IsModifiedClick and IsModifiedClick("CHATLINK") then ChatEdit_InsertLink(self.link) end
            end)
            rowButtons[i] = r
        end
        r.link = it.link
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", rowContent, "TOPLEFT", 0, -(i - 1) * 32)
        r:SetWidth(rowW)
        r.icon:SetTexture(it.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        local label = (it.link and it.link:find("|H", 1, true)) and it.link or it.name
        if it.count and it.count > 1 then label = label .. " x" .. it.count end
        r.name:SetText(label)
        r.price:SetText(FmtMoney(it.buyout > 0 and it.buyout or it.minBid))
        r.posted:SetText(it.posted and date("%d.%m. %H:%M", it.posted) or "-")
        r.dur:SetText(it.dur and (math.floor(it.dur / 3600) .. "h") or "-")
        r.time:SetText(RemainingText(it))
        r:Show()
    end
    for i = #items + 1, #rowButtons do rowButtons[i]:Hide() end
    rowContent:SetSize(rowW, math.max(1, #items * 32))
end

local function CreateWindow()
    win = CreateFrame("Frame", "UPAuctionsWindow", UIParent)
    win:SetSize(900, 600)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetClampedToScreen(true)
    ns.StyleWindow(win, "UP: Auctions", 240)
    table.insert(UISpecialFrames, "UPAuctionsWindow")
    win:SetScript("OnShow", function() A.UpdateWindow() end)

    local acc = 0
    win:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc >= 1 then acc = 0; A.UpdateWindow() end
    end)

    local charScroll = CreateFrame("ScrollFrame", "UPAuctionsCharScroll", win, "UIPanelScrollFrameTemplate")
    charScroll:SetPoint("TOPLEFT", win, "TOPLEFT", 26, -62)
    charScroll:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 26, 30)
    charScroll:SetWidth(190)
    charContent = CreateFrame("Frame", nil, charScroll)
    charContent:SetSize(190, 1)
    charScroll:SetScrollChild(charContent)
    ns.SkinScroll(charScroll, win)

    header = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    header:SetPoint("TOPLEFT", win, "TOPLEFT", 256, -66)
    subText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subText:SetPoint("TOPLEFT", win, "TOPLEFT", 256, -92)
    emptyText = win:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("TOPLEFT", win, "TOPLEFT", 262, -130)
    emptyText:SetWidth(580)
    emptyText:SetJustifyH("LEFT")
    emptyText:Hide()

    -- headers use the same right-anchored offsets as the rows (the rows end 36 px left of the window edge)
    local function Head(key, off, w, justify)
        local fs = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPRIGHT", win, "TOPRIGHT", -(36 + off), -110)
        fs:SetWidth(w)
        fs:SetJustifyH(justify)
        fs:SetText(L[key])
        heads[#heads + 1] = { fs, key }
    end
    local itemHead = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    itemHead:SetPoint("TOPLEFT", win, "TOPLEFT", 292, -110)
    itemHead:SetPoint("TOPRIGHT", win, "TOPRIGHT", -(36 + 367), -110)
    itemHead:SetJustifyH("LEFT")
    itemHead:SetWordWrap(false)
    itemHead:SetText(L["Item"])
    heads[#heads + 1] = { itemHead, "Item" }
    Head("Price", 268, 95, "RIGHT")
    Head("Posted", 182, 82, "LEFT")
    Head("Duration", 112, 66, "LEFT")
    Head("Time left", 6, 102, "RIGHT")

    rowScroll = CreateFrame("ScrollFrame", "UPAuctionsRowScroll", win, "UIPanelScrollFrameTemplate")
    rowScroll:SetPoint("TOPLEFT", win, "TOPLEFT", 256, -128)
    rowScroll:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -36, 30)
    rowContent = CreateFrame("Frame", nil, rowScroll)
    rowContent:SetSize(590, 1)
    rowScroll:SetScrollChild(rowContent)
    ns.SkinScroll(rowScroll, win)

    ns.MakeResizable(win, "auctions", 760, 360, function() A.UpdateWindow() end)

    -- a new frame is shown by default: hide it so the first click shows it
    win:Hide()
end

function A.OnClick()
    if not win then CreateWindow() end
    ns.ToggleWindow("auctions", win)
end
ns.RegisterWindow("auctions", function() return win end)

---------------------------------------------------------------- Settings
function A.BuildSettings()
    local e = {}
    e[#e + 1] = { kind = "section", key = "auc:delete", text = L["Reset data:"] }
    if ns.IsExpanded("auc:delete") then
        local list = SortedChars()
        if #list == 0 then e[#e + 1] = { kind = "label", indent = 1, text = L["No characters stored."] } end
        for _, item in ipairs(list) do
            e[#e + 1] = {
                kind = "button", indent = 1,
                text = ColorName(item.rec) .. " |cffff5555 " .. L["[reset]"] .. "|r",
                func = function()
                    Cfg().chars[item.key] = nil
                    if item.key == (ns.GetCharKey()) then Current() end
                    ns.Refresh()
                    A.UpdateWindow()
                end,
            }
        end
    end
    e[#e + 1] = { kind = "button", text = "|cffff8800" .. L["Clear all auction data"] .. "|r", closeMenu = true,
        func = function()
            ns.Confirm(L["Clear the stored auctions of ALL characters?\nThey are recorded again when you open the auction house."],
                function() Cfg().chars = {}; Current(); ns.Refresh(); A.UpdateWindow() end)
        end }
    return e
end

-- /up auc : shows what the auction functions of the game return (for troubleshooting)
-- /up auc log : prints a message every time the list is scanned
function A.Debug(arg)
    local function say(s) print("|cff33ccffUP auc:|r " .. s) end
    if arg == "log" then
        A.debug = not A.debug
        say("log " .. (A.debug and "on" or "off"))
        return
    end
    say("GetNumAuctionItems=" .. tostring(GetNumAuctionItems ~= nil) .. " GetAuctionItemInfo=" .. tostring(GetAuctionItemInfo ~= nil)
        .. " C_AuctionHouse=" .. tostring(C_AuctionHouse ~= nil) .. " PostAuction=" .. tostring(PostAuction ~= nil))
    if GetNumAuctionItems then
        local ok, n = pcall(GetNumAuctionItems, "owner")
        say("GetNumAuctionItems(owner) = " .. tostring(ok and n or "error"))
    end
    if C_AuctionHouse and C_AuctionHouse.GetNumOwnedAuctions then
        local ok, n = pcall(C_AuctionHouse.GetNumOwnedAuctions)
        say("C_AuctionHouse.GetNumOwnedAuctions = " .. tostring(ok and n or "error"))
    end
    if C_AuctionHouse and C_AuctionHouse.GetOwnedAuctionInfo and (C_AuctionHouse.GetNumOwnedAuctions() or 0) > 0 then
        local info = C_AuctionHouse.GetOwnedAuctionInfo(1)
        if info then
            local parts = {}
            for k, v in pairs(info) do
                if type(v) ~= "table" and type(v) ~= "function" then parts[#parts + 1] = k .. "=" .. tostring(v) end
            end
            table.sort(parts)
            say("owned auction 1: " .. table.concat(parts, " "))
        end
    end
    local ok, list = pcall(ReadOwned)
    say("read " .. (ok and #list or "error") .. " auctions")
    if ok and list[1] then say("first: " .. list[1].name .. " x" .. list[1].count .. " buyout=" .. list[1].buyout .. " band=" .. tostring(list[1].band)) end
    ScanOwned()
    local rec = Current()
    for _, item in ipairs(SortedChars()) do
        say("  " .. tostring(item.rec.name) .. " [" .. item.key .. "]: " .. #item.rec.items .. " stored, " .. ActiveCount(item.rec) .. " active")
    end
    say("stored for this character: " .. (rec and #rec.items or 0) .. " (active " .. (rec and ActiveCount(rec) or 0) .. ")")
end

ns.RegisterFeature(A)
