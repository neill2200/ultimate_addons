-- Ultimate Battlegrounds - PvP gear
-- A second button sits next to the UB button, in and out of battlegrounds (the
-- rank 14 helm of your faction). It switches the panel to the PvP gear for
-- your class that is bought with honor and marks: armor, weapons,
-- accessories and the seals that turn the blue armor epic. Each row shows
-- the price, red when you can't pay it yet. Hover a row for the game's
-- tooltip.
--
-- All items are built in (ids from the guides and the Wowhead vendor
-- pages). Anything new a quartermaster sells is still picked up when you
-- open it (kept for all your characters).

local _, UBG = ...

local M = {
    defaults = { enabled = true, closed = { seals = true } }, -- closed: folded groups
}

local frame
local ROW_H = 18
local HEAD_H = 18

local MARK = { WSG = 20558, AB = 20559, AV = 20560, DI = 274895 }
local MARK_SET = { [20558] = true, [20559] = true, [20560] = true, [274895] = true }

-- Known items (Forever). r = PvP rank needed, h = honor, m = { mark, count }
local SEALS = {
    { 275240, 8, 1200 }, { 275244, 8, 1500 }, { 275243, 9, 1500 }, { 275239, 10, 2250 },
    { 275229, 12, 2250 }, { 275242, 12, 2650 }, { 275241, 13, 2650 }, { 275238, 13, 2650 },
}
local FACTION_ITEMS = {
    Alliance = {
        trinket = 274445, neck = 274969,
        twoHand = { 272840, 272848, 272849, 272850, 272851, 272858 },
        oneHand = { 272693, 272839, 272841, 272842, 272843, 272844, 272845, 272846, 272847, 272856, 272857, 272859 },
        offHand = { 272838, 278157, 278158, 278468 },
    },
    Horde = {
        trinket = 274444, neck = 274968,
        twoHand = { 272593, 272601, 272602, 272603, 272604, 272682 },
        oneHand = { 272452, 272592, 272594, 272595, 272596, 272597, 272598, 272599, 272600, 272681, 272683, 272684 },
        offHand = { 272591, 272685, 272686, 278469 },
    },
}

-- Class armor from the armor quartermasters (Captain Dirgehammer /
-- Lady Palanseer, read from Wowhead). Pairs of item id and slot letter.
-- The price follows the slot.
local SLOT_COST = {
    H = { 9000, MARK.AV, 15 }, S = { 6350, MARK.AB, 10 }, C = { 9350, MARK.AB, 15 },
    W = { 4500, MARK.WSG, 10 }, G = { 7500, MARK.WSG, 10 }, B = { 6000, MARK.AB, 10 },
    L = { 9000, MARK.WSG, 15 }, F = { 7500, MARK.DI, 10 },
}
local ARMOR_SETS = {
    Alliance = {
        DRUID = {
            272656,"L", 272669,"H", 272670,"S", 272705,"F", 272707,"W", 272709,"G", 272711,"B", 272730,"C",
            272731,"L", 272732,"S", 272733,"H", 272834,"W", 272835,"W", 273368,"G", 273369,"B", 273370,"F",
            273371,"C", 273373,"L", 273374,"H", 273375,"S", 273377,"G", 273378,"B", 273379,"F", 273380,"C",
        },
        HUNTER = {
            272712,"B", 272713,"F", 272715,"G", 272734,"C", 272735,"L", 272736,"S", 272737,"H", 272830,"W",
        },
        MAGE = {
            272700,"B", 272701,"F", 272702,"W", 272703,"G", 272722,"C", 272723,"L", 272724,"S", 272725,"H",
        },
        PALADIN = {
            272718,"F", 272719,"G", 272720,"B", 272721,"W", 272742,"C", 272743,"H", 272744,"L", 272745,"S",
            272852,"C", 272853,"L", 272854,"H", 272855,"S", 273363,"G", 273364,"W", 273365,"F", 273366,"B",
        },
        PRIEST = {
            272677,"H", 272678,"S", 272810,"F", 272811,"W", 272812,"G", 272813,"B", 272814,"H", 272815,"L",
            272816,"C", 272817,"S", 273443,"F", 273444,"W", 273445,"G", 273447,"L", 273448,"C", 273449,"B",
        },
        ROGUE = {
            272704,"F", 272706,"W", 272708,"G", 272710,"B", 272726,"C", 272727,"H", 272728,"L", 272729,"S",
        },
        SHAMAN = {
            274176,"F", 274177,"G", 274178,"H", 274179,"C", 274180,"L", 274181,"S", 274182,"W", 274192,"F",
            274193,"G", 274194,"C", 274195,"L", 274196,"H", 274197,"S", 274214,"B", 274215,"W", 274217,"F",
            274218,"H", 274219,"C", 274220,"G", 274221,"L", 274222,"S", 274223,"W", 274224,"B", 274225,"B",
        },
        WARLOCK = {
            272657,"L", 272671,"H", 272794,"F", 272795,"W", 272796,"G", 272797,"B", 272800,"C", 272801,"S",
        },
        WARRIOR = {
            272716,"F", 272717,"G", 272738,"H", 272739,"C", 272740,"L", 272741,"S", 272828,"W", 273325,"B",
        },
    },
    Horde = {
        DRUID = {
            272461,"W", 272462,"F", 272463,"B", 272464,"G", 272469,"S", 272470,"L", 272471,"H", 272472,"C",
            272582,"W", 272606,"F", 272614,"G", 272626,"C", 272627,"L", 272641,"H", 272642,"S", 273367,"B",
            273381,"W", 273382,"G", 273383,"F", 273384,"C", 273385,"L", 273386,"H", 273387,"S", 273388,"B",
        },
        HUNTER = {
            272483,"W", 272490,"C", 272491,"H", 272492,"L", 272494,"B", 272495,"G", 272496,"F", 272640,"S",
        },
        MAGE = {
            272453,"F", 272454,"W", 272455,"G", 272456,"B", 272457,"H", 272458,"L", 272459,"C", 272680,"S",
        },
        PALADIN = {
            274226,"F", 274227,"G", 274228,"B", 274229,"W", 274230,"C", 274231,"H", 274232,"L", 274233,"S",
            274244,"C", 274245,"L", 274246,"H", 274247,"S", 274256,"G", 274257,"W", 274258,"F", 274259,"B",
        },
        PRIEST = {
            272562,"H", 272563,"L", 272564,"C", 272565,"S", 272566,"B", 272567,"W", 272568,"F", 272569,"G",
            272611,"F", 272619,"G", 272634,"C", 272649,"H", 272650,"S", 272663,"L", 273450,"W", 275437,"B",
        },
        ROGUE = {
            272465,"W", 272467,"G", 272468,"B", 272473,"C", 272474,"H", 272475,"S", 272476,"L", 272608,"F",
        },
        SHAMAN = {
            272484,"F", 272485,"G", 272486,"H", 272487,"C", 272488,"L", 272489,"S", 272497,"W", 272609,"F",
            272617,"G", 272625,"C", 272636,"L", 272647,"H", 272648,"S", 273352,"B", 273353,"W", 273355,"F",
            273356,"H", 273357,"C", 273358,"G", 273359,"L", 273360,"S", 273361,"W", 273362,"B", 273372,"B",
        },
        WARLOCK = {
            272548,"C", 272549,"S", 272550,"B", 272551,"W", 272552,"F", 272553,"G", 272630,"L", 272643,"H",
        },
        WARRIOR = {
            272477,"F", 272478,"G", 272479,"C", 272480,"H", 272481,"L", 272579,"W", 272637,"S", 273324,"B",
        },
    },
}

-- Weapon kinds each class can use (item subclass ids) and its armor kind
local WEAPONS = {
    WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 },
    PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
    HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 },
    ROGUE = { 2, 3, 4, 7, 13, 15, 16, 18 },
    PRIEST = { 4, 10, 15, 19 },
    SHAMAN = { 0, 1, 4, 5, 10, 13, 15 },
    MAGE = { 7, 10, 15, 19 },
    WARLOCK = { 7, 10, 15, 19 },
    DRUID = { 4, 5, 10, 13, 15 },
}
local SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local HOLDABLE = { PRIEST = true, MAGE = true, WARLOCK = true, DRUID = true, SHAMAN = true, PALADIN = true }
local ARMOR = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, PRIEST = 1, MAGE = 1, WARLOCK = 1 }

local SLOT_ORDER = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CLOAK = 4, INVTYPE_CHEST = 5,
    INVTYPE_ROBE = 5, INVTYPE_WRIST = 6, INVTYPE_HAND = 7, INVTYPE_WAIST = 8, INVTYPE_LEGS = 9,
    INVTYPE_FEET = 10, INVTYPE_TRINKET = 11, INVTYPE_2HWEAPON = 20, INVTYPE_WEAPON = 21,
    INVTYPE_WEAPONMAINHAND = 21, INVTYPE_WEAPONOFFHAND = 22, INVTYPE_SHIELD = 23, INVTYPE_HOLDABLE = 24,
    INVTYPE_RANGED = 25, INVTYPE_RANGEDRIGHT = 25, INVTYPE_THROWN = 25,
}

local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local function Faction() return UBG.PlayerFaction and UBG.PlayerFaction() or "Alliance" end
local function ClassFile() return select(2, UnitClass("player")) end

local function Instant(id)
    local f = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if not f then return end
    local ok, _, _, _, equipLoc, icon, classID, subclassID = pcall(f, id)
    if ok then return equipLoc, icon, classID, subclassID end
end

---------------------------------------------------------------------------
-- Learning the armor from the quartermaster
---------------------------------------------------------------------------

local function Store()
    UltimateBattlegroundsDB = UltimateBattlegroundsDB or {}
    UltimateBattlegroundsDB.gear = UltimateBattlegroundsDB.gear or {}
    return UltimateBattlegroundsDB.gear
end

local KNOWN = {}
do
    for _, s in ipairs(SEALS) do KNOWN[s[1]] = true end
    for _, f in pairs(FACTION_ITEMS) do
        KNOWN[f.trinket] = true; KNOWN[f.neck] = true
        for _, k in ipairs({ "twoHand", "oneHand", "offHand" }) do
            for _, id in ipairs(f[k]) do KNOWN[id] = true end
        end
    end
    for _, classes in pairs(ARMOR_SETS) do
        for _, list in pairs(classes) do
            for i = 1, #list, 2 do KNOWN[list[i]] = true end
        end
    end
end

-- "Classes: Mage" on the item's tooltip (nil: none, false: not readable yet)
local classPattern
local function ClassLine(id)
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
    if not classPattern then
        local s = _G.ITEM_CLASSES_ALLOWED or "Classes: %s"
        classPattern = "^" .. s:gsub("([%(%)%.%-%+%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
    end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
    if not (ok and data and data.lines) then return false end
    for _, line in ipairs(data.lines) do
        local t = UBG.Clean(line.leftText)
        if type(t) == "string" then
            local cls = t:match(classPattern)
            if cls then return cls end
        end
    end
    return nil
end

local function IsHonor(link, name)
    local cid = link and tonumber(link:match("currency:(%d+)"))
    local w = UBG.modules.Wallet
    local honor = w and w.Honor and w.Honor()
    if cid and honor and honor.currency == cid then return true end
    return name ~= nil and name == (_G.HONOR or "Honor")
end

local function ScanMerchant()
    if not (GetMerchantNumItems and GetMerchantItemLink) then return end
    local n = UBG.Call(GetMerchantNumItems) or 0
    local store, added = Store(), 0
    for i = 1, n do
        local link = UBG.Call(GetMerchantItemLink, i)
        local id = link and tonumber(link:match("item:(%d+)"))
        if id and not KNOWN[id] then
            local h, marks = 0, nil
            local costs = (GetMerchantItemCostInfo and UBG.Call(GetMerchantItemCostInfo, i)) or 0
            for j = 1, costs do
                local _, value, clink, cname = UBG.Call(GetMerchantItemCostItem, i, j)
                local mid = clink and tonumber(clink:match("item:(%d+)"))
                if mid and MARK_SET[mid] then
                    marks = { mid, value or 0 }
                elseif IsHonor(clink, cname) then
                    h = value or 0
                end
            end
            local equipLoc = Instant(id)
            if (h > 0 or marks) and equipLoc and equipLoc ~= "" then
                local cls = ClassLine(id)
                if not store[id] then added = added + 1 end
                store[id] = { h = h, m = marks, f = Faction(), c = cls or nil }
            end
        end
    end
    if added > 0 then
        UBG:Log(string.format("PvP gear: %d items read from the vendor", added))
        if M.Update then M.Update() end
    end
end

---------------------------------------------------------------------------
-- What this character can use
---------------------------------------------------------------------------

local function CanUse(id, cls)
    local class = ClassFile()
    local equipLoc, _, classID, sub = Instant(id)
    if not equipLoc then return false end
    if cls then
        local mine = UnitClass("player")
        for c in tostring(cls):gmatch("[^,]+") do
            if strtrim(c) == mine then return true end
        end
        return false
    end
    if equipLoc == "INVTYPE_HOLDABLE" then return HOLDABLE[class] or false end
    if equipLoc == "INVTYPE_SHIELD" then return SHIELD[class] or false end
    if classID == 2 then -- weapon
        for _, s in ipairs(WEAPONS[class] or {}) do if s == sub then return true end end
        return false
    end
    if classID == 4 and equipLoc ~= "INVTYPE_CLOAK" and equipLoc ~= "INVTYPE_NECK"
        and equipLoc ~= "INVTYPE_TRINKET" and equipLoc ~= "INVTYPE_FINGER" then
        return sub == ARMOR[class]
    end
    return true
end

local function Entry(id, r, h, mark, count)
    return { id = id, r = r, h = h, m = mark and { mark, count } or nil }
end

-- { { title, entries }, ... } and whether the armor is still unknown
local function Groups()
    local fi = FACTION_ITEMS[Faction()] or FACTION_ITEMS.Alliance
    local armor, weapons, acc, seals = {}, {}, {}, {}
    for id, e in pairs(Store()) do
        if not KNOWN[id] and (e.f == nil or e.f == Faction()) and CanUse(id, e.c) then
            local equipLoc = Instant(id)
            local x = { id = id, h = e.h, m = e.m, r = equipLoc == "INVTYPE_CLOAK" and 3 or nil }
            if equipLoc == "INVTYPE_CLOAK" or equipLoc == "INVTYPE_NECK" or equipLoc == "INVTYPE_TRINKET" then
                acc[#acc + 1] = x
            elseif SLOT_ORDER[equipLoc] and SLOT_ORDER[equipLoc] >= 20 then
                weapons[#weapons + 1] = x
            else
                armor[#armor + 1] = x
            end
        end
    end
    local sets = (ARMOR_SETS[Faction()] or ARMOR_SETS.Alliance)[ClassFile()] or {}
    for i = 1, #sets, 2 do
        local c = SLOT_COST[sets[i + 1]]
        if c then armor[#armor + 1] = Entry(sets[i], nil, c[1], c[2], c[3]) end
    end
    acc[#acc + 1] = Entry(fi.trinket, 2, 5250)
    acc[#acc + 1] = Entry(fi.neck, 4, 7500, MARK.DI, 10)
    for _, id in ipairs(fi.twoHand) do
        if CanUse(id) then weapons[#weapons + 1] = Entry(id, 14, 22500, MARK.AV, 20) end
    end
    for _, id in ipairs(fi.oneHand) do
        if CanUse(id) then weapons[#weapons + 1] = Entry(id, 14, 12000, MARK.DI, 10) end
    end
    for _, id in ipairs(fi.offHand) do
        if CanUse(id) then weapons[#weapons + 1] = Entry(id, 14, 10500, MARK.DI, 10) end
    end
    for _, s in ipairs(SEALS) do seals[#seals + 1] = Entry(s[1], s[2], s[3]) end
    local function Sort(list)
        table.sort(list, function(a, b)
            local sa, sb = SLOT_ORDER[Instant(a.id) or ""] or 50, SLOT_ORDER[Instant(b.id) or ""] or 50
            if sa ~= sb then return sa < sb end
            if (a.r or 0) ~= (b.r or 0) then return (a.r or 0) < (b.r or 0) end
            return a.id < b.id
        end)
    end
    Sort(armor); Sort(weapons); Sort(acc)
    local L = UBG.L
    return {
        { key = "armor", title = L.GEAR_ARMOR, list = armor, empty = L.GEAR_LEARN },
        { key = "seals", title = L.GEAR_SEALS, list = seals },
        { key = "acc", title = L.GEAR_ACCESSORIES, list = acc },
        { key = "weapons", title = L.GEAR_WEAPONS, list = weapons },
    }
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local function Money(n)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

local function CountOf(id)
    local ok, n = pcall(C_Item and C_Item.GetItemCount or GetItemCount, id, true)
    return ok and UBG.Clean(n) or 0
end

-- Bags, worn items and the bank (bank, reagent bank, warband bank). The
-- game only knows the bank's contents once it was opened this session.
local function Owned(id)
    local ok, n = pcall(C_Item and C_Item.GetItemCount or GetItemCount, id, true, false, true, true)
    n = ok and UBG.Clean(n) or 0
    return type(n) == "number" and n > 0
end

local function ItemIcon(id)
    local f = C_Item and C_Item.GetItemIconByID or GetItemIcon
    local ok, icon = pcall(f, id)
    return ok and icon or nil
end

-- Your PvP rank (0-14), or nil when unknown. On Forever it is the currency
-- 3473 "Renown - PvP Rank" (its quantity = your rank; found with /ubg
-- rankapi, Michael). Classic's UnitPVPRank only as a fallback.
local RANK_CURRENCY = 3473
local rankLogged
local function PlayerRank()
    local rank
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and UBG.Call(C_CurrencyInfo.GetCurrencyInfo, RANK_CURRENCY)
    local q = type(info) == "table" and UBG.Clean(info.quantity)
    if type(q) == "number" then rank = q end
    if rank == nil then
        local raw = UBG.Clean(UBG.Call(UnitPVPRank, "player"))
        if type(raw) == "number" then rank = raw >= 5 and raw - 4 or 0 end
    end
    if not rankLogged then
        rankLogged = true
        UBG:Log(string.format("PvP rank: %s", tostring(rank)))
    end
    return rank
end
M.PlayerRank = PlayerRank

-- The price in two parts (honor, marks) for their own texts and tooltips
local function CostParts(e, honor, grey)
    local function g(t) return grey and ("|cff808080" .. t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r") or t end
    local hText, mText, hShort, mShort = "", "", nil, nil
    if e.h and e.h > 0 then
        local have = honor and honor.count or 0
        local icon = honor and honor.icon and ("|T" .. honor.icon .. ":13:13:0:0|t") or ""
        hText = g("|c" .. (have >= e.h and "ffffffff" or "ffff5555") .. Money(e.h) .. "|r" .. icon)
        if have < e.h then hShort = e.h - have end
    end
    if e.m then
        local have = CountOf(e.m[1])
        local icon = ItemIcon(e.m[1])
        mText = g("|c" .. (have >= e.m[2] and "ffffffff" or "ffff5555") .. e.m[2] .. "|r" .. (icon and ("|T" .. icon .. ":13:13:0:0|t") or ""))
        if have < e.m[2] then mShort = e.m[2] - have end
    end
    return hText, mText, hShort, mShort
end

local function Row(i)
    if frame.rows[i] then return frame.rows[i] end
    local r = CreateFrame("Button", nil, frame)
    r:SetHeight(ROW_H)
    -- shown by hand: the hover zones on top would take the game's highlight
    r.hl = r:CreateTexture(nil, "BACKGROUND")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(1, 0.82, 0, 0.1)
    r.hl:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ROW_H - 2, ROW_H - 2)
    r.icon:SetPoint("LEFT", 4, 0)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    -- the price: marks at the right, honor left of them
    r.mark = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.mark:SetPoint("RIGHT", -4, 0)
    r.mark:SetJustifyH("RIGHT")
    r.honor = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.honor:SetPoint("RIGHT", r.mark, "LEFT", -4, 0)
    r.honor:SetJustifyH("RIGHT")
    r.rank = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.rank:SetPoint("RIGHT", r.honor, "LEFT", -6, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.name:SetPoint("RIGHT", r.rank, "LEFT", -4, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    -- Hover zones: the item's tooltip only over its icon and name; over a
    -- red rank, honor or mark price a note on what is missing. They only
    -- take the mouse's movement: clicks still go to the row.
    local function Zone(left, right, show)
        local z = CreateFrame("Frame", nil, r)
        z:SetPoint("TOP"); z:SetPoint("BOTTOM")
        z:SetPoint("LEFT", left, "LEFT", -2, 0)
        z:SetPoint("RIGHT", right, "RIGHT", 2, 0)
        if z.SetMouseMotionEnabled then
            z:SetMouseMotionEnabled(true)
            if z.SetMouseClickEnabled then z:SetMouseClickEnabled(false) end
        else
            z:EnableMouse(true)
        end
        z:SetScript("OnEnter", function(self)
            r.hl:Show()
            if not r.id then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if show(r) then GameTooltip:Show() else GameTooltip:Hide() end
        end)
        z:SetScript("OnLeave", function() GameTooltip:Hide(); if not r:IsMouseOver() then r.hl:Hide() end end)
        return z
    end
    local L = UBG.L
    r.itemZone = Zone(r.icon, r.name, function(row)
        if row.better and row.betterLoc then
            GameTooltip:SetText(string.format(L.GEAR_SEAL_DONE, _G[row.betterLoc] or "?", row.better), 0.7, 0.7, 0.7, 1, true)
        elseif row.better then
            GameTooltip:SetText(string.format(L.GEAR_BETTER, row.better), 0.7, 0.7, 0.7, 1, true)
        elseif row.owned then GameTooltip:SetText(L.GEAR_OWNED, 0.7, 0.7, 0.7)
        else pcall(GameTooltip.SetItemByID, GameTooltip, row.id) end
        return true
    end)
    r.rankZone = Zone(r.rank, r.rank, function(row)
        if not row.rankShort then return false end
        GameTooltip:SetText(string.format(L.GEAR_NEED_RANK, row.rankNeed, row.rankHave), 1, 0.33, 0.33, 1, true)
        return true
    end)
    r.honorZone = Zone(r.honor, r.honor, function(row)
        if not row.honorShort then return false end
        GameTooltip:SetText(string.format(L.GEAR_NEED_HONOR, Money(row.honorShort)), 1, 0.33, 0.33, 1, true)
        return true
    end)
    r.markZone = Zone(r.mark, r.mark, function(row)
        if not row.markShort then return false end
        local name = row.markId and GetInfo(row.markId) or "?"
        GameTooltip:SetText(string.format(L.GEAR_NEED_MARK, row.markShort, name), 1, 0.33, 0.33, 1, true)
        return true
    end)
    r:SetScript("OnEnter", function() r.hl:Show() end)
    r:SetScript("OnLeave", function() if not r:IsMouseOver() then r.hl:Hide() end end)
    r:SetScript("OnClick", function(self)
        -- Shift-click links it in chat, Ctrl-click tries it on (as in bags)
        if not self.id then return end
        local _, link = GetInfo(self.id)
        if link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
    end)
    frame.rows[i] = r
    return r
end

-- Group titles: a click folds / unfolds the group (kept)
local function Head(i)
    if frame.heads[i] then return frame.heads[i] end
    local h = CreateFrame("Button", nil, frame)
    h:SetHeight(HEAD_H)
    h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h.text:SetPoint("LEFT", 4, 0)
    h.text:SetPoint("RIGHT", -4, 0)
    h.text:SetJustifyH("LEFT")
    local hl = h:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.82, 0, 0.08)
    h:SetScript("OnClick", function(self)
        M.db.closed = M.db.closed or {}
        M.db.closed[self.key] = not M.db.closed[self.key] or nil
        if M.Update then M.Update() end
    end)
    frame.heads[i] = h
    return h
end

-- Better pieces you already have: the best epic (or better) armor you own
-- for each slot, worn or in the bags. A blue piece with a lower item level is
-- then no use any more, and neither is the seal that upgrades that slot.
local ARMOR_LOCS = {
    INVTYPE_HEAD = true, INVTYPE_SHOULDER = true, INVTYPE_CHEST = true, INVTYPE_WRIST = true,
    INVTYPE_HAND = true, INVTYPE_WAIST = true, INVTYPE_LEGS = true, INVTYPE_FEET = true,
}
local function NormLoc(loc) return loc == "INVTYPE_ROBE" and "INVTYPE_CHEST" or loc end

local function BestOwned()
    local best = {}
    local function Check(link)
        if type(link) ~= "string" then return end
        local name, _, q, ilvl, _, _, _, _, loc = GetInfo(link)
        loc = NormLoc(loc)
        if name and ARMOR_LOCS[loc] and type(q) == "number" and q >= 4 and type(ilvl) == "number" then
            if not best[loc] or ilvl > best[loc].ilvl then best[loc] = { name = name, ilvl = ilvl } end
        end
    end
    for slot = 1, 19 do Check(UBG.Clean(UBG.Call(GetInventoryItemLink, "player", slot))) end
    local C = C_Container
    local NumSlots = (C and C.GetContainerNumSlots) or GetContainerNumSlots
    local ItemLink = (C and C.GetContainerItemLink) or GetContainerItemLink
    if NumSlots and ItemLink then
        for bag = 0, (NUM_BAG_SLOTS or 4) + 1 do
            for i = 1, UBG.Call(NumSlots, bag) or 0 do Check(UBG.Clean(UBG.Call(ItemLink, bag, i))) end
        end
    end
    return best
end

-- Which slot a seal upgrades: the slot's name in the seal's name or tooltip
-- ("Premier Emboldened Wrist Seal", "...to upgrade Wrist armor")
local sealLoc = {}
local function SealLoc(id)
    if sealLoc[id] ~= nil then return sealLoc[id] or nil end
    local texts = {}
    local name = GetInfo(id)
    if not name then return nil end -- not loaded yet: try again next time
    texts[1] = name
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
        if ok and data and data.lines then
            for _, line in ipairs(data.lines) do
                local t = UBG.Clean(line.leftText)
                if type(t) == "string" then texts[#texts + 1] = t end
            end
        end
    end
    for _, t in ipairs(texts) do
        for loc in pairs(ARMOR_LOCS) do
            local word = _G[loc]
            -- "Hands" may be "Hand Seal", "Legs" "Leg Seal": the word without its last s too
            local short = type(word) == "string" and word:gsub("s$", "") or nil
            if type(word) == "string" and word ~= "" and (t:find(word, 1, true) or (#short >= 3 and t:find(short, 1, true))) then
                sealLoc[id] = loc
                return loc
            end
        end
    end
    sealLoc[id] = false
    return nil
end

local missing = false
local function Draw()
    local w = UBG.modules.Wallet
    local honor = w and w.Honor and w.Honor()
    local myRank = PlayerRank()
    local y, ri = 4, 0
    missing = false
    frame.noteUsed = false
    local best = BestOwned()
    for gi, g in ipairs(Groups()) do
        local gkey = g.key
        local h = Head(gi)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -y)
        h:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -y)
        h.key = g.key
        local closed = M.db.closed and M.db.closed[g.key]
        h.text:SetText((closed and "+ " or "- ") .. g.title .. (closed and ("  |cff888888(" .. #g.list .. ")|r") or ""))
        h:Show()
        y = y + HEAD_H
        if closed then g = { list = {} } end
        if #g.list == 0 and g.empty then
            if not frame.note then
                frame.note = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                frame.note:SetJustifyH("LEFT")
            end
            frame.note:ClearAllPoints()
            frame.note:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -y)
            frame.note:SetWidth(math.max(60, (frame:GetWidth() or 240) - 16))
            frame.note:SetText(g.empty)
            frame.note:Show()
            frame.noteUsed = true
            y = y + math.ceil(frame.note:GetStringHeight() or 12) + 6
        end
        for _, e in ipairs(g.list) do
            ri = ri + 1
            local r = Row(ri)
            r.id = e.id
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -y)
            r:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -y)
            r.icon:SetTexture(ItemIcon(e.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
            local name, _, quality = GetInfo(e.id)
            if not name then missing = true end
            r.name:SetText(name or "...")
            -- Already obtained (in the bags, worn or in the bank): greyed out
            local owned = Owned(e.id)
            -- or no use any more: a better piece (or the seal's epic) is already yours
            r.better, r.betterLoc = nil, nil
            if not owned then
                local loc = gkey == "seals" and SealLoc(e.id) or (gkey == "armor" and NormLoc(Instant(e.id)))
                local b = loc and best[loc]
                if b and gkey == "seals" then
                    r.better, r.betterLoc = b.name, loc
                elseif b and gkey == "armor" then
                    local _, _, _, ilvl = GetInfo(e.id)
                    if (quality or 0) < 4 and type(ilvl) == "number" and b.ilvl > ilvl then r.better = b.name end
                end
                owned = r.better ~= nil
            end
            r.owned = owned
            local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            if owned then r.name:SetTextColor(0.5, 0.5, 0.5)
            elseif qc then r.name:SetTextColor(qc.r, qc.g, qc.b) else r.name:SetTextColor(1, 1, 1) end
            r.icon:SetDesaturated(owned)
            r.icon:SetAlpha(owned and 0.6 or 1)
            r.rank:SetText(e.r and string.format(UBG.L.GEAR_RANK, e.r) or "")
            -- red: your rank is too low for it yet (grey when owned or unknown)
            r.rankShort = e.r and not owned and myRank and myRank < e.r or nil
            r.rankNeed, r.rankHave = e.r, myRank
            if r.rankShort then r.rank:SetTextColor(1, 0.33, 0.33)
            else r.rank:SetTextColor(0.5, 0.5, 0.5) end
            local hText, mText, hShort, mShort = CostParts(e, honor, owned)
            r.honor:SetText(hText); r.mark:SetText(mText)
            -- what is missing (nothing to say for what you own)
            r.honorShort = not owned and hShort or nil
            r.markShort = not owned and mShort or nil
            r.markId = e.m and e.m[1]
            r:Show()
            y = y + ROW_H
        end
        y = y + 4
    end
    if frame.note and not frame.noteUsed then frame.note:Hide() end
    for i = ri + 1, #frame.rows do frame.rows[i]:Hide() end
    frame:SetHeight(y + 2)
end

local function Create()
    frame = CreateFrame("Frame", "UltimateBattlegroundsGear", UIParent)
    frame:SetSize(240, 40)
    UBG:AddBackdrop(frame, 0.45)
    frame.rows, frame.heads = {}, {}
    frame:SetScript("OnSizeChanged", function()
        if frame:IsShown() then Draw() end
    end)
    frame:Hide()
end

local lastShown, lastH
local function Update()
    if not frame then return end
    local show = M.enabled and UBG.gearMode and not UBG.testMode and true or false
    if show then Draw() end
    frame:SetShown(show)
    if lastShown ~= show or (show and lastH ~= frame:GetHeight()) then
        lastShown, lastH = show, frame:GetHeight()
        if UBG.RelayoutPanel then UBG.RelayoutPanel() end
    end
end
M.Update = Update

-- The panel's second button switches between the queues and the gear
function M.Toggle(on)
    if on == nil then on = not UBG.gearMode end
    UBG.gearMode = on and true or false
    local w = UBG.modules.Wallet
    if w and w.Update then w.Update() end
    -- the queue rows (hidden behind the gear) come back with their timers
    local q = UBG.modules.QueueAlert
    if q and q.enabled and q.Refresh then q.Refresh() end
    Update()
    if UBG.RelayoutPanel then UBG.RelayoutPanel() end
    local mw = UBG.modules.MapWindow
    if mw and mw.UpdateTab then mw:UpdateTab() end
end

local events = CreateFrame("Frame")
local pending = false
events:SetScript("OnEvent", function(_, event)
    if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        C_Timer.After(0.3, ScanMerchant)
        return
    end
    if event == "GET_ITEM_INFO_RECEIVED" and not missing then return end
    if pending or not (frame and frame:IsShown()) then return end
    pending = true
    C_Timer.After(0.3, function() pending = false; Update() end)
end)

function M:Enable()
    if not frame then Create() end
    for _, e in ipairs({ "MERCHANT_SHOW", "MERCHANT_UPDATE", "GET_ITEM_INFO_RECEIVED", "BAG_UPDATE_DELAYED",
                         "CURRENCY_DISPLAY_UPDATE", "PLAYER_EQUIPMENT_CHANGED", "BANKFRAME_OPENED",
                         "PLAYERBANKSLOTS_CHANGED", "PLAYER_PVP_RANK_CHANGED" }) do
        pcall(events.RegisterEvent, events, e)
    end
    if not self.hooked then
        self.hooked = true
        -- entering a battleground switches back to the map and timers (the
        -- helm button stays, so the gear can be opened again there)
        UBG:On("BG_ENTER", function() M.Toggle(false) end)
        UBG:On("BG_LEAVE", Update)
    end
    Update()
    -- turned back on in the settings: the helm button comes back at once
    local mw = UBG.modules.MapWindow
    if mw and mw.UpdateTab then mw:UpdateTab() end
end

function M:Disable()
    events:UnregisterAllEvents()
    UBG.gearMode = false
    if frame then frame:Hide() end
    local w = UBG.modules.Wallet
    if w and w.Update then w.Update() end
    if UBG.RelayoutPanel then UBG.RelayoutPanel() end
    local mw = UBG.modules.MapWindow
    if mw and mw.UpdateTab then mw:UpdateTab() end
end

function M:ApplySettings() Update() end

UBG:RegisterModule("Gear", M)
