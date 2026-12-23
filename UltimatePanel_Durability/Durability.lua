----------------------------------------------------------------------
-- UP: Durability
-- Panel: the durability of all equipped items as one percentage.
-- Tooltip: every equipped item with durability, in its quality colour,
-- with its own durability in percent.
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local D = {
    key = "durability",
    name = "UP: Durability",
    order = 12,
    defaultArea = "RIGHT",
    icon = "Interface\\Icons\\Trade_BlackSmithing",
    tooltipBar = true,
    tooltipSide = true,
}
ns.Durability = D

-- equipment slots (1..19); the game tells us which ones have durability
local SLOT_NAMES = {
    "HeadSlot", "NeckSlot", "ShoulderSlot", "ShirtSlot", "ChestSlot", "WaistSlot", "LegsSlot",
    "FeetSlot", "WristSlot", "HandsSlot", "Finger0Slot", "Finger1Slot", "Trinket0Slot",
    "Trinket1Slot", "BackSlot", "MainHandSlot", "SecondaryHandSlot", "RangedSlot", "TabardSlot",
}

local function Num(v)
    if type(v) == "number" and not (issecretvalue and issecretvalue(v)) then return v end
end

-- red (0%) -> yellow (50%) -> green (100%)
local function PercentColor(p)
    local r, g
    if p >= 50 then r, g = (100 - p) / 50, 1 else r, g = 1, p / 50 end
    return string.format("|cff%02x%02x00", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5))
end

-- list of { slot, name, color, cur, max, pct } for everything that has durability
local function Items()
    local list = {}
    for slot = 1, #SLOT_NAMES do
        local ok, cur, max = pcall(GetInventoryItemDurability, slot)
        cur, max = ok and Num(cur), ok and Num(max)
        if cur and max and max > 0 then
            local link = GetInventoryItemLink("player", slot)
            local name, color
            if link then
                name = link:match("%[(.-)%]")
                color = link:match("|c(%x%x%x%x%x%x%x%x)")
            end
            if not name then
                local label = _G[string.upper(SLOT_NAMES[slot])]
                name = label or SLOT_NAMES[slot]
            end
            -- the name takes the colour of the item's rarity (from the quality, else from the link)
            local okq, q = pcall(GetInventoryItemQuality, "player", slot)
            q = okq and Num(q)
            local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
            if qc and qc.hex then
                color = qc.hex:gsub("^|c", "")
            elseif qc and qc.r then
                color = string.format("ff%02x%02x%02x", math.floor(qc.r * 255 + 0.5), math.floor(qc.g * 255 + 0.5), math.floor(qc.b * 255 + 0.5))
            end
            list[#list + 1] = {
                slot = slot, name = name, color = color or "ffffffff",
                cur = cur, max = max, pct = cur / max * 100,
            }
        end
    end
    return list
end

-- one percentage for everything: points left of all items / points of all items
local function Total(list)
    local cur, max = 0, 0
    for _, it in ipairs(list) do cur, max = cur + it.cur, max + it.max end
    if max <= 0 then return nil end
    return cur / max * 100
end

function D.GetText()
    local p = Total(Items())
    if not p then return "|cff888888-|r" end
    return L["Durability"] .. ": " .. PercentColor(p) .. math.floor(p + 0.5) .. "%|r"
end

function D.GetSideText()
    local p = Total(Items())
    if not p then return "|cff888888-|r" end
    return PercentColor(p) .. math.floor(p + 0.5) .. "%|r"
end

function D.Tooltip(_, tt)
    tt:AddLine("UP: Durability", 1, 0.82, 0)
    local list = Items()
    if #list == 0 then
        tt:AddLine(L["No equipped items with durability."], 0.7, 0.7, 0.7)
        return
    end
    for _, it in ipairs(list) do
        local pct = math.floor(it.pct + 0.5)
        tt:AddDoubleLine("|c" .. it.color .. it.name .. "|r", PercentColor(it.pct) .. pct .. "%|r", 1, 1, 1, 1, 1, 1)
    end
    tt:AddLine(" ")
    local p = Total(list)
    tt:AddDoubleLine(L["Total"], PercentColor(p) .. math.floor(p + 0.5) .. "%|r", 1, 0.82, 0, 1, 1, 1)
end

ns.RegisterFeature(D)

local function Update() if ns.ready then ns.Refresh() end end
ns.RegisterEvent("UPDATE_INVENTORY_DURABILITY", Update)
ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", Update)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", Update)
