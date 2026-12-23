----------------------------------------------------------------------
-- UP: Gold
-- Total gold of all characters, tooltip, per-char delete, "clear" button.
-- The money helpers, total calculation and tooltip are taken from AltGold 1.2.
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local G = {
    key = "gold",
    name = "UP: Gold",
    order = 1,
    icon = "Interface\\Icons\\INV_Misc_Coin_01",
    tooltipBar = true,
    tooltipSide = true,
    charList = true,   -- lists characters: gets the server filter setting
}
ns.Gold = G

local function Cfg() return ns.db.gold end

local loadedAt = 0

---------------------------------------------------------------- Helpers (from AltGold)
local function Commas(n)
    local out = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local function FormatMoney(copper)
    copper = copper or 0
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local GS, SS, CS = GOLD_AMOUNT_SYMBOL or "g", SILVER_AMOUNT_SYMBOL or "s", COPPER_AMOUNT_SYMBOL or "c"
    return string.format("%s|cffffd700%s|r %d|cffc0c0c0%s|r %d|cffeda55f%s|r", Commas(g), GS, s, SS, c, CS)
end

local function MoneyText(m)
    if m == nil then return "|cff888888-|r" end
    return FormatMoney(m)
end

local function ColorName(rec)
    local col = rec.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[rec.class]
    if col then
        return string.format("|cff%02x%02x%02x%s|r", math.floor(col.r * 255), math.floor(col.g * 255), math.floor(col.b * 255), rec.name)
    end
    return rec.name
end

local function Total()
    local sum = 0
    for _, rec in ns.FactionChars(Cfg().chars, "gold") do sum = sum + (rec.money or 0) end
    return sum
end

local function ReadMoney()
    local ok, m = pcall(GetMoney)
    if not ok or type(m) ~= "number" then return nil end
    if issecretvalue and issecretvalue(m) then return nil end
    return m
end

local function Current() return Cfg().chars[(ns.GetCharKey())] end

---------------------------------------------------------------- Data capture
-- Create/refresh the record of the logged-in character (AltGold's PLAYER_LOGIN block)
local function EnsureCurrent()
    local key, name, realm = ns.GetCharKey()
    local _, class = UnitClass("player")
    local rec = Cfg().chars[key] or {}
    rec.name, rec.realm, rec.class = name, realm, class
    rec.faction = UnitFactionGroup("player")
    local m = ReadMoney()
    if m and (m > 0 or rec.money == nil) then rec.money = m end
    Cfg().chars[key] = rec
    return rec
end

local function UpdateMoney(force)
    if not ns.db or not ns.db.gold then return end
    local rec = Current()
    if not rec then return end
    local m = ReadMoney()
    if m == nil then return end
    -- Right after login the client sometimes reports 0 for a moment: ignore such values
    if m > 0 or rec.money == nil or force or (GetTime() - loadedAt > 10) then
        rec.money = m
        rec.time = time()
    end
    if ns.ready then ns.Refresh() end
end

---------------------------------------------------------------- Tooltip (from AltGold)
local function FillTooltip(tt)
    tt:AddLine("UP: Gold", 1, 0.82, 0)
    local list = {}
    for _, rec in ns.FactionChars(Cfg().chars, "gold") do table.insert(list, rec) end
    table.sort(list, function(a, b) return (a.money or 0) > (b.money or 0) end)
    local myRealm = GetRealmName()
    for _, rec in ipairs(list) do
        local label = ColorName(rec)
        if rec.realm ~= myRealm then label = label .. " |cff888888(" .. rec.realm .. ")|r" end
        tt:AddDoubleLine(label, MoneyText(rec.money), 1, 1, 1, 1, 1, 1)
    end
    tt:AddLine(" ")
    tt:AddDoubleLine(L["Total"], FormatMoney(Total()), 1, 0.82, 0, 1, 1, 1)
end

function G.Tooltip(_, tt) FillTooltip(tt) end

---------------------------------------------------------------- Panel
function G.OnInit()
    ns.db.gold = ns.db.gold or {}
    local c = ns.db.gold
    c.chars = c.chars or {}
    if c.mode ~= "total" and c.mode ~= "current" then c.mode = "total" end
    loadedAt = GetTime()
    EnsureCurrent()
    C_Timer.NewTicker(5, function() UpdateMoney() end)
end

function G.GetText()
    local c = Cfg()
    if c.mode == "current" then
        local rec = Current()
        return L["Gold"] .. ": " .. FormatMoney(ReadMoney() or (rec and rec.money) or 0)
    end
    return L["Total"] .. ": " .. FormatMoney(Total())
end

-- Short text for the narrow left/right panel: only the gold amount (12.3k / 1.5m)
function G.GetSideText()
    local c = Cfg()
    local copper
    if c.mode == "current" then
        local rec = Current()
        copper = ReadMoney() or (rec and rec.money) or 0
    else
        copper = Total()
    end
    local gold = math.floor(copper / 10000)
    local txt
    if gold >= 1000000 then txt = string.format("%.1fm", gold / 1000000)
    elseif gold >= 100000 then txt = string.format("%dk", math.floor(gold / 1000))
    else txt = tostring(gold) end
    return txt .. "|cffffd700" .. (GOLD_AMOUNT_SYMBOL or "g") .. "|r"
end

---------------------------------------------------------------- Settings
local function SortedChars()
    local list = {}
    for key, c in ns.FactionChars(Cfg().chars, "gold") do
        list[#list + 1] = { key = key, data = c }
    end
    table.sort(list, function(a, b) return (a.data.name or "") < (b.data.name or "") end)
    return list
end

function G.BuildSettings()
    local e = {}
    local c = Cfg()

    e[#e + 1] = { kind = "label", text = L["Show in panel:"] }
    e[#e + 1] = { kind = "radio", text = L["Total gold of all characters"], checked = (c.mode == "total"),
                  func = function() c.mode = "total"; ns.Refresh() end }
    e[#e + 1] = { kind = "radio", text = L["Current character gold"], checked = (c.mode == "current"),
                  func = function() c.mode = "current"; ns.Refresh() end }

    e[#e + 1] = { kind = "section", key = "gold:delete", text = L["Reset data:"] }
    if ns.IsExpanded("gold:delete") then
        local list = SortedChars()
        if #list == 0 then
            e[#e + 1] = { kind = "label", indent = 1, text = L["No characters stored."] }
        end
        for _, item in ipairs(list) do
            local d = item.data
            e[#e + 1] = {
                kind = "button", indent = 1,
                text = "|cff" .. ns.ClassColorHex(d.class) .. (d.name or "?") .. "|r |cffff5555 " .. L["[reset]"] .. "|r",
                func = function()
                    Cfg().chars[item.key] = nil
                    ns.Refresh()
                end,
            }
        end
    end

    e[#e + 1] = { kind = "button", text = "|cffff8800" .. L["Clear all gold data"] .. "|r", closeMenu = true,
        func = function()
            ns.Confirm(L["Clear the stored gold of ALL characters?\nEach character is added again when you log in with it."],
                function()
                    Cfg().chars = {}
                    EnsureCurrent()
                    ns.Refresh()
                end)
        end }
    return e
end

ns.RegisterFeature(G)

ns.RegisterEvent("PLAYER_MONEY", function() UpdateMoney(true) end)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", function() UpdateMoney() end)
