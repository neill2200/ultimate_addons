----------------------------------------------------------------------
-- UP: Bags
-- Bag space in the panel + window to browse/search the bags and banks
-- of all characters. Guild banks are ignored.
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local B = {
    key = "bags",
    name = "UP: Bags",
    order = 2,
    icon = "Interface\\Buttons\\Button-Backpack-Up",
    tooltipBar = true,
    tooltipSide = true,
    charList = true,   -- lists characters: gets the server filter setting
}
ns.Bags = B

----------------------------------------------------------------------
-- Compatibility layer
----------------------------------------------------------------------
local CC = C_Container
local GetNumSlots = (CC and CC.GetContainerNumSlots) or GetContainerNumSlots
local GetNumFree  = (CC and CC.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
local ContainerToInv = (CC and CC.ContainerIDToInventoryID) or ContainerIDToInventoryID
local GetAtlasInfo = (C_Texture and C_Texture.GetAtlasInfo) or _G.GetAtlasInfo

local NUM_BAGS     = NUM_BAG_SLOTS or 4
local BANK_ID      = BANK_CONTAINER or -1
local BANK_FIRST   = NUM_BAGS + 1
local BANK_LAST    = NUM_BAGS + (NUM_BANKBAGSLOTS or 7)

local function GetSlotInfo(bag, slot)
    if CC and CC.GetContainerItemInfo then
        local info = CC.GetContainerItemInfo(bag, slot)
        if info then return info.hyperlink, info.stackCount, info.iconFileID end
    elseif GetContainerItemInfo then
        local icon, count, _, _, _, _, link = GetContainerItemInfo(bag, slot)
        if icon then return link, count, icon end
    end
end

local function ItemName(link) return link and link:match("%[(.-)%]") end

local function LinkColor(link)
    local hex = link and link:match("|c%x%x(%x%x%x%x%x%x)")
    if hex then
        return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
    end
    return 0.3, 0.3, 0.3
end

local function Cfg() return ns.db.bags end

----------------------------------------------------------------------
-- Scanning
----------------------------------------------------------------------
local bankOpen = false

local function ScanContainer(bagID)
    local size = GetNumSlots and GetNumSlots(bagID) or 0
    if not size or size <= 0 then return nil end
    local bag = { size = size, items = {} }

    if bagID == 0 then
        bag.name = BACKPACK_TOOLTIP or "Backpack"
        bag.icon = "Interface\\Buttons\\Button-Backpack-Up"
    elseif bagID == BANK_ID then
        bag.name = L["Bank"]
        bag.icon = "Interface\\Icons\\INV_Misc_Bag_10"
    elseif ContainerToInv then
        local inv = ContainerToInv(bagID)
        if inv then
            local link = GetInventoryItemLink("player", inv)
            bag.name = ItemName(link)
            bag.icon = GetInventoryItemTexture("player", inv)
        end
    end
    bag.name = bag.name or L["Bag %d"]:format(bagID)
    bag.icon = bag.icon or "Interface\\Icons\\INV_Misc_Bag_08"

    for slot = 1, size do
        local link, count, icon = GetSlotInfo(bagID, slot)
        if link then bag.items[slot] = { link = link, count = count or 1, icon = icon } end
    end
    return bag
end

local function CurrentRecord()
    local key, name, realm = ns.GetCharKey()
    local chars = Cfg().chars
    local rec = chars[key]
    if not rec then
        rec = { bags = {} }
        chars[key] = rec
    end
    rec.name, rec.realm = name, realm
    local _, class = UnitClass("player")
    local _, raceFile = UnitRace("player")
    rec.class, rec.raceFile = class, raceFile
    rec.sex = UnitSex("player")
    rec.faction = UnitFactionGroup("player")
    return rec
end

local function ScanBags()
    local rec = CurrentRecord()
    rec.bags = {}
    for id = 0, NUM_BAGS do
        rec.bags[id] = ScanContainer(id)
    end
    rec.bagsTime = time()
end

local function ScanBank()
    local rec = CurrentRecord()
    rec.bank = {}
    rec.bank[BANK_ID] = ScanContainer(BANK_ID)
    for id = BANK_FIRST, BANK_LAST do
        rec.bank[id] = ScanContainer(id)
    end
    rec.bankTime = time()
end

local pending = false
local function QueueScan()
    if pending then return end
    pending = true
    C_Timer.After(0.4, function()
        pending = false
        if not ns.ready then return end
        ScanBags()
        if bankOpen then ScanBank() end
        ns.Refresh()
        if B.UpdateWindow then B.UpdateWindow() end
    end)
end

local function LiveSpace()
    local free, total = 0, 0
    for id = 0, NUM_BAGS do
        local n = GetNumSlots and GetNumSlots(id) or 0
        if n and n > 0 then
            total = total + n
            free = free + ((GetNumFree and GetNumFree(id)) or 0)
        end
    end
    return free, total
end

----------------------------------------------------------------------
-- Panel text / tooltip
----------------------------------------------------------------------
-- Used slots of a stored character (counted from its last scan)
local function RecSpace(rec)
    local used, total = 0, 0
    for _, bag in pairs(rec.bags or {}) do
        total = total + (bag.size or 0)
        for _ in pairs(bag.items or {}) do used = used + 1 end
    end
    return used, total
end

-- "12/25" depending on the chosen setting (used or free), coloured by free space
local function SpaceText(used, total)
    local free = total - used
    local shown = (Cfg().show == "free") and free or used
    local color = "ffffff"
    if free == 0 then color = "ff3333" elseif free <= 3 then color = "ff9900" end
    return "|cff" .. color .. shown .. "/" .. total .. "|r", shown
end

function B.GetText()
    local free, total = LiveSpace()
    if total == 0 then return "-/-" end
    return (SpaceText(total - free, total))
end

function B.OnClick() B.Toggle() end

function B.Tooltip(_, tt)
    tt:AddLine("UP: Bags", 1, 0.82, 0)

    local curKey = ns.GetCharKey()
    local myRealm = GetRealmName()
    local list = {}
    local sumShown, sumTotal = 0, 0
    for key, rec in ns.FactionChars(Cfg().chars, "bags") do
        local used, total
        if key == curKey then
            local free
            free, total = LiveSpace()
            used = total - free
        else
            used, total = RecSpace(rec)
        end
        local shown = (Cfg().show == "free") and (total - used) or used
        list[#list + 1] = { rec = rec, used = used, total = total, shown = shown }
        sumShown, sumTotal = sumShown + shown, sumTotal + total
    end
    table.sort(list, function(a, b)
        if a.shown ~= b.shown then return a.shown > b.shown end
        return (a.rec.name or "") < (b.rec.name or "")
    end)

    for _, item in ipairs(list) do
        local rec = item.rec
        local label = "|cff" .. ns.ClassColorHex(rec.class) .. (rec.name or "?") .. "|r"
        if rec.realm and rec.realm ~= myRealm then label = label .. " |cff888888(" .. rec.realm .. ")|r" end
        local value = (item.total > 0) and (SpaceText(item.used, item.total)) or "|cff888888-|r"
        tt:AddDoubleLine(label, value, 1, 1, 1, 1, 1, 1)
    end

    tt:AddLine(" ")
    tt:AddDoubleLine(L["Total"], sumShown .. "/" .. sumTotal, 1, 0.82, 0, 1, 1, 1)
    tt:AddLine(" ")
    tt:AddLine("|cff9d9d9d" .. L["Click to open bag search"] .. "|r")
end

function B.OnInit()
    ns.db.bags = ns.db.bags or {}
    local c = ns.db.bags
    c.chars = c.chars or {}
    if c.show ~= "free" and c.show ~= "used" then c.show = "used" end
    ScanBags()
    QueueScan()
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
local win, search, charScroll, charContent, itemScroll, itemContent, resultScroll, resultContent
local header, subText, reminder, bagLabel, bankLabel, noResults
local charButtons, bagButtons, bankButtons, slotButtons, resultRows = {}, {}, {}, {}, {}
local selectedKey, selectedLoc, selectedBag = nil, "bags", 0

local SLOT, GAP = 38, 4
local function GridCols()
    local w = itemScroll and itemScroll:GetWidth() or 0
    if w < SLOT then return 14 end
    return math.max(1, math.floor((w + GAP) / (SLOT + GAP)))
end

local function SetRaceIcon(tex, rec)
    local race = rec.raceFile and rec.raceFile:lower()
    if race == "scourge" then race = "undead" end
    local gender = (rec.sex == 3) and "female" or "male"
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

local function ShowItemTooltip(self)
    if not self.link then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
    if ok then GameTooltip:Show() else GameTooltip:Hide() end
end

local function ItemClick(self)
    if self.link and IsShiftKeyDown() and ChatEdit_InsertLink then
        ChatEdit_InsertLink(self.link)
    end
end

local function SortedRecords()
    local list = {}
    for key, rec in ns.FactionChars(Cfg().chars, "bags") do list[#list + 1] = { key = key, rec = rec } end
    table.sort(list, function(a, b) return (a.rec.name or "") < (b.rec.name or "") end)
    return list
end

local function FormatDate(t) return t and date("%Y-%m-%d %H:%M", t) or L["never"] end

-- ---- char list ------------------------------------------------------
local function UpdateCharList()
    local list = SortedRecords()
    local function InList(k) for _, it in ipairs(list) do if it.key == k then return true end end end
    if not selectedKey or not InList(selectedKey) then
        local cur = ns.GetCharKey()
        selectedKey = InList(cur) and cur or (list[1] and list[1].key)
        selectedLoc, selectedBag = "bags", 0
    end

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
            b:SetScript("OnClick", function(self)
                selectedKey, selectedLoc, selectedBag = self.key, "bags", 0
                search:SetText("")
                search:ClearFocus()
                B.UpdateWindow()
            end)
            charButtons[i] = b
        end
        b.key = item.key
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", charContent, "TOPLEFT", 0, -(i - 1) * 28)
        SetRaceIcon(b.icon, item.rec)
        b.text:SetText("|cff" .. ns.ClassColorHex(item.rec.class) .. (item.rec.name or "?") .. "|r")
        b.sel:SetShown(item.key == selectedKey and search:GetText() == "")
        b:Show()
    end
    for i = #list + 1, #charButtons do charButtons[i]:Hide() end
    charContent:SetSize(190, math.max(1, #list * 28))
end

-- ---- selected char view ----------------------------------------------
local function MakeBagButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(32, 32)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.2)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.bagName or "Bag", 1, 1, 1)
        GameTooltip:AddLine(L["%d slots"]:format(self.bagSize or 0), 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        selectedLoc, selectedBag = self.loc, self.bagID
        B.UpdateWindow()
    end)
    return b
end

local function LayoutBagRow(pool, ids, containers, loc, y)
    local x = 256
    local n = 0
    for _, id in ipairs(ids) do
        local bag = containers and containers[id]
        if bag then
            n = n + 1
            local b = pool[n]
            if not b then b = MakeBagButton(win); pool[n] = b end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", win, "TOPLEFT", x, y)
            x = x + 36
            b.loc, b.bagID, b.bagName, b.bagSize = loc, id, bag.name, bag.size
            b.icon:SetTexture(bag.icon)
            if selectedLoc == loc and selectedBag == id then
                b.border:SetColorTexture(1, 0.82, 0, 1)
            else
                b.border:SetColorTexture(0.25, 0.25, 0.25, 1)
            end
            b:Show()
        end
    end
    for i = n + 1, #pool do pool[i]:Hide() end
    return n
end

local function GetSlotButton(i)
    local b = slotButtons[i]
    if not b then
        b = CreateFrame("Button", nil, itemContent)
        b:SetSize(SLOT, SLOT)
        b.border = b:CreateTexture(nil, "BACKGROUND")
        b.border:SetAllPoints()
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -3, 3)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(1, 1, 1, 0.2)
        b:SetScript("OnEnter", ShowItemTooltip)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", ItemClick)
        slotButtons[i] = b
    end
    return b
end

local function ShowCharView(rec)
    local ids = {}
    for id = 0, NUM_BAGS do ids[#ids + 1] = id end
    local bankIds = { BANK_ID }
    for id = BANK_FIRST, BANK_LAST do bankIds[#bankIds + 1] = id end

    header:SetText("|cff" .. ns.ClassColorHex(rec.class) .. (rec.name or "?") .. "|r")
    subText:SetText(L["Bags scanned:"] .. " " .. FormatDate(rec.bagsTime) ..
        "     " .. L["Bank scanned:"] .. " " .. FormatDate(rec.bankTime))
    if not rec.bankTime then
        reminder:SetText(L["Bank has not been scanned yet! Open your bank with this character to scan it."])
        reminder:Show()
    else
        reminder:Hide()
    end

    bagLabel:SetText(L["Bags"])
    LayoutBagRow(bagButtons, ids, rec.bags, "bags", -150)
    local nBank = LayoutBagRow(bankButtons, bankIds, rec.bank, "bank", -192)
    bankLabel:SetText(L["Bank"])
    bankLabel:SetShown(nBank > 0)

    local containers = (selectedLoc == "bank") and rec.bank or rec.bags
    local bag = containers and containers[selectedBag]
    if not bag then
        selectedLoc, selectedBag = "bags", 0
        bag = rec.bags and rec.bags[0]
    end

    local size = bag and bag.size or 0
    local COLS = GridCols()
    for i = 1, size do
        local b = GetSlotButton(i)
        local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", itemContent, "TOPLEFT", col * (SLOT + GAP), -row * (SLOT + GAP))
        local it = bag.items[i]
        if it then
            local r, g, bl = LinkColor(it.link)
            b.border:SetColorTexture(r, g, bl, 1)
            local icon = it.icon
            if not icon and GetItemInfoInstant then
                local _, _, _, _, tex = GetItemInfoInstant(it.link)
                icon = tex
            end
            b.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            b.icon:Show()
            b.count:SetText((it.count and it.count > 1) and it.count or "")
            b.link = it.link
        else
            b.border:SetColorTexture(0.15, 0.15, 0.15, 1)
            b.icon:Hide()
            b.count:SetText("")
            b.link = nil
        end
        b:Show()
    end
    for i = size + 1, #slotButtons do slotButtons[i]:Hide() end
    itemContent:SetSize(COLS * (SLOT + GAP), math.max(1, math.ceil(size / COLS) * (SLOT + GAP)))
end

-- ---- search ------------------------------------------------------------
local function GetResultRow(i)
    local r = resultRows[i]
    if not r then
        r = CreateFrame("Button", nil, resultContent)
        r:SetHeight(24)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0.1)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT", 2, 0)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.where = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.where:SetPoint("RIGHT", -4, 0)
        r.where:SetWidth(210)
        r.where:SetJustifyH("RIGHT")
        r.where:SetWordWrap(false)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.name:SetPoint("RIGHT", r.where, "LEFT", -6, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r:SetScript("OnEnter", ShowItemTooltip)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", ItemClick)
        resultRows[i] = r
    end
    return r
end

local function ShowResults(query)
    local q = query:lower()
    local agg, list = {}, {}
    for key, rec in ns.FactionChars(Cfg().chars, "bags") do
        for _, loc in ipairs({ "bags", "bank" }) do
            local containers = rec[loc]
            if containers then
                for _, bag in pairs(containers) do
                    for _, it in pairs(bag.items) do
                        local nm = ItemName(it.link)
                        if nm and nm:lower():find(q, 1, true) then
                            local k = key .. "|" .. loc .. "|" .. nm
                            local a = agg[k]
                            if not a then
                                a = { rec = rec, loc = loc, name = nm, link = it.link, icon = it.icon, count = 0 }
                                agg[k] = a
                                list[#list + 1] = a
                            end
                            a.count = a.count + (it.count or 1)
                        end
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return (a.rec.name or "") < (b.rec.name or "")
    end)

    local n = math.min(#list, 400)
    local resW = resultScroll:GetWidth()
    if resW < 300 then resW = 580 end
    for i = 1, n do
        local a = list[i]
        local r = GetResultRow(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", resultContent, "TOPLEFT", 0, -(i - 1) * 25)
        r:SetWidth(resW)
        local icon = a.icon
        if not icon and GetItemInfoInstant then
            local _, _, _, _, tex = GetItemInfoInstant(a.link)
            icon = tex
        end
        r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        r.name:SetText(a.link .. (a.count > 1 and ("  x" .. a.count) or ""))
        r.where:SetText("|cff" .. ns.ClassColorHex(a.rec.class) .. (a.rec.name or "?") .. "|r |cff9d9d9d(" ..
            (a.loc == "bank" and L["Bank"] or L["Bags"]) .. ")|r")
        r.link = a.link
        r:Show()
    end
    for i = n + 1, #resultRows do resultRows[i]:Hide() end
    resultContent:SetSize(resW, math.max(1, n * 25))
    noResults:SetShown(n == 0)
    if n == 0 then noResults:SetText(L["No items found for \"%s\"."]:format(query)) end
end

-- ---- main update -----------------------------------------------------------
function B.UpdateWindow()
    if not win or not win:IsShown() then return end
    UpdateCharList()
    search.placeholder:SetText(L["Search all bags and banks..."])

    local q = search:GetText() or ""
    local searching = (q ~= "")
    search.placeholder:SetShown(not searching and not search:HasFocus())

    if searching then
        for _, w in ipairs({ header, subText, reminder, bagLabel, bankLabel, itemScroll }) do w:Hide() end
        for _, b in ipairs(bagButtons) do b:Hide() end
        for _, b in ipairs(bankButtons) do b:Hide() end
        resultScroll:Show()
        ShowResults(q)
    else
        resultScroll:Hide()
        noResults:Hide()
        header:Show(); subText:Show(); bagLabel:Show(); itemScroll:Show()
        local rec = selectedKey and Cfg().chars[selectedKey]
        if rec then
            ShowCharView(rec)
        else
            header:SetText(L["No characters scanned yet"])
            subText:SetText("")
            reminder:Hide()
        end
    end
end

local function CreateWindow()
    win = CreateFrame("Frame", "UPBagsWindow", UIParent)
    win:SetSize(900, 600)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetClampedToScreen(true)
    ns.StyleWindow(win, "UP: Bags", 240)
    table.insert(UISpecialFrames, "UPBagsWindow")
    win:SetScript("OnShow", function() B.UpdateWindow() end)

    -- search box
    search = CreateFrame("EditBox", "UPBagsSearch", win, "InputBoxTemplate")
    search:SetSize(420, 22)
    search:SetPoint("TOPLEFT", win, "TOPLEFT", 262, -35)
    search:SetAutoFocus(false)
    search:SetMaxLetters(60)
    search.placeholder = search:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    search.placeholder:SetPoint("LEFT", 2, 0)
    search.placeholder:SetText(L["Search all bags and banks..."])
    search:SetScript("OnTextChanged", function() B.UpdateWindow() end)
    search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:SetScript("OnEditFocusGained", function(self) self.placeholder:Hide() end)
    search:SetScript("OnEditFocusLost", function() B.UpdateWindow() end)

    -- char list (left)
    charScroll = CreateFrame("ScrollFrame", "UPBagsCharScroll", win, "UIPanelScrollFrameTemplate")
    charScroll:SetPoint("TOPLEFT", win, "TOPLEFT", 26, -62)
    charScroll:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 26, 30)
    charScroll:SetWidth(190)
    charContent = CreateFrame("Frame", nil, charScroll)
    charContent:SetSize(190, 1)
    charScroll:SetScrollChild(charContent)
    ns.SkinScroll(charScroll, win)

    -- char view (right)
    header = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    header:SetPoint("TOPLEFT", win, "TOPLEFT", 256, -66)
    subText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subText:SetPoint("TOPLEFT", win, "TOPLEFT", 256, -92)
    subText:SetWidth(600)
    subText:SetJustifyH("LEFT")
    reminder = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    reminder:SetPoint("TOPLEFT", win, "TOPLEFT", 256, -112)
    reminder:SetWidth(600)
    reminder:SetJustifyH("LEFT")
    reminder:SetWordWrap(true)
    reminder:SetTextColor(1, 0.3, 0.3)
    bagLabel = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    bagLabel:SetPoint("TOPLEFT", win, "TOPLEFT", 256, -164)
    bankLabel = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    bankLabel:SetPoint("TOPLEFT", win, "TOPLEFT", 256, -206)

    itemScroll = CreateFrame("ScrollFrame", "UPBagsItemScroll", win, "UIPanelScrollFrameTemplate")
    itemScroll:SetPoint("TOPLEFT", win, "TOPLEFT", 256, -240)
    itemScroll:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -36, 30)
    itemContent = CreateFrame("Frame", nil, itemScroll)
    itemContent:SetSize(590, 1)
    itemScroll:SetScrollChild(itemContent)
    ns.SkinScroll(itemScroll, win)

    -- search results (right, replaces the char view while searching)
    resultScroll = CreateFrame("ScrollFrame", "UPBagsResultScroll", win, "UIPanelScrollFrameTemplate")
    resultScroll:SetPoint("TOPLEFT", win, "TOPLEFT", 256, -66)
    resultScroll:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -36, 30)
    resultContent = CreateFrame("Frame", nil, resultScroll)
    resultContent:SetSize(580, 1)
    resultScroll:SetScrollChild(resultContent)
    ns.SkinScroll(resultScroll, win)
    resultScroll:Hide()

    noResults = win:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    noResults:SetPoint("TOPLEFT", win, "TOPLEFT", 262, -76)
    noResults:Hide()

    ns.MakeResizable(win, "bags", 760, 400, function() B.UpdateWindow() end)

    -- A new frame is shown by default. Hide it, so the first Toggle() shows it
    -- (and fires OnShow) instead of hiding it again.
    win:Hide()
end

function B.Toggle()
    if not win then CreateWindow() end
    ns.ToggleWindow("bags", win)
end
ns.RegisterWindow("bags", function() return win end)

----------------------------------------------------------------------
-- Settings
----------------------------------------------------------------------
function B.BuildSettings()
    local e = {}
    local c = Cfg()

    e[#e + 1] = { kind = "label", text = L["Bag counter shows:"] }
    e[#e + 1] = { kind = "radio", text = L["Used slots / total (e.g. 12/25)"], checked = (c.show ~= "free"),
                  func = function() c.show = "used"; ns.Refresh() end }
    e[#e + 1] = { kind = "radio", text = L["Free slots / total (e.g. 13/25)"], checked = (c.show == "free"),
                  func = function() c.show = "free"; ns.Refresh() end }

    e[#e + 1] = { kind = "section", key = "bags:delete", text = L["Reset data:"] }
    if ns.IsExpanded("bags:delete") then
        local list = SortedRecords()
        if #list == 0 then
            e[#e + 1] = { kind = "label", indent = 1, text = L["No characters stored."] }
        end
        for _, item in ipairs(list) do
            e[#e + 1] = {
                kind = "button", indent = 1,
                text = "|cff" .. ns.ClassColorHex(item.rec.class) .. (item.rec.name or "?") .. "|r |cffff5555 " .. L["[reset]"] .. "|r",
                func = function()
                    Cfg().chars[item.key] = nil
                    if selectedKey == item.key then selectedKey = nil end
                    B.UpdateWindow()
                end,
            }
        end
    end

    e[#e + 1] = { kind = "button", text = "|cffff8800" .. L["Clear all bag & bank data"] .. "|r", closeMenu = true,
        func = function()
            ns.Confirm(L["Clear the stored bags and banks of ALL characters?\nEach character is scanned again when you log in with it (visit the bank to rescan it)."],
                function()
                    Cfg().chars = {}
                    selectedKey = nil
                    ScanBags()
                    if bankOpen then ScanBank() end
                    ns.Refresh()
                    B.UpdateWindow()
                end)
        end }
    return e
end

ns.RegisterFeature(B)

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
ns.RegisterEvent("BAG_UPDATE", QueueScan)
ns.RegisterEvent("BAG_UPDATE_DELAYED", QueueScan)
ns.RegisterEvent("PLAYERBANKSLOTS_CHANGED", QueueScan)
ns.RegisterEvent("PLAYERBANKBAGSLOTS_CHANGED", QueueScan)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", QueueScan)
ns.RegisterEvent("BANKFRAME_OPENED", function()
    bankOpen = true
    QueueScan()
end)
ns.RegisterEvent("BANKFRAME_CLOSED", function()
    bankOpen = false
end)
