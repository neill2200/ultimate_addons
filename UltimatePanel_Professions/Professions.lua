----------------------------------------------------------------------
-- UP: Professions
-- Remembers the crafting professions of every character and shows them in a tooltip.
-- The secondary professions (Cooking, First Aid, Fishing, Archaeology) and the gathering professions
-- (Herbalism, Mining, Skinning) are always recorded, and listed in the tooltip when the settings
-- "Show secondary professions" / "Show gathering professions" are on (off by default).
-- Also adds a line to recipe item tooltips: which of your characters have the
-- profession but have not learned this recipe yet.
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local P = {
    key = "professions",
    name = "UP: Professions",
    order = 5,
    icon = "Interface\\Icons\\Trade_BlackSmithing",
    tooltipBar = true,
    tooltipSide = true,
    charList = true,   -- lists characters: gets the server filter setting
}
ns.Professions = P

local function Cfg() return ns.db and ns.db.prof end

---------------------------------------------------------------- Crafting profession names
-- spell ids of the base profession spells; their (localized) spell names are the profession names
local CRAFT_SPELLS = {
    2259,   -- Alchemy
    2018,   -- Blacksmithing
    7411,   -- Enchanting
    4036,   -- Engineering
    2108,   -- Leatherworking
    3908,   -- Tailoring
    2550,   -- Cooking
    3273,   -- First Aid
    25229,  -- Jewelcrafting
    45357,  -- Inscription
}
local craftNames = {}
local function BuildCraftNames()
    for _, id in ipairs(CRAFT_SPELLS) do
        local n
        if C_Spell and C_Spell.GetSpellName then n = C_Spell.GetSpellName(id)
        elseif GetSpellInfo then n = (GetSpellInfo(id)) end
        if n then craftNames[n] = true end
    end
    -- English names as a fallback in case the spell names could not be read
    for _, n in ipairs({ "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Leatherworking",
                         "Tailoring", "Cooking", "First Aid", "Jewelcrafting", "Inscription" }) do
        craftNames[n] = true
    end
end

-- skill line ids of the gathering professions
local GATHER_IDS = { [182] = true, [186] = true, [393] = true }
-- gathering professions by name (localized names from the spells where possible, English as fallback)
local gatherNames = {}
for _, n in ipairs({ "Herbalism", "Mining", "Skinning" }) do gatherNames[n] = true end
local function BuildGatherNames()
    for _, id in ipairs({ 2366, 2575, 8613 }) do
        local n
        if C_Spell and C_Spell.GetSpellName then n = C_Spell.GetSpellName(id)
        elseif GetSpellInfo then n = (GetSpellInfo(id)) end
        if n then gatherNames[n] = true end
    end
end

-- secondary professions: spell ids of their base spells (names are localized), English as fallback
local SECONDARY_SPELLS = { 2550, 3273, 7620, 78670 }   -- Cooking, First Aid, Fishing, Archaeology
local secondaryNames = {}
local function BuildSecondaryNames()
    for _, id in ipairs(SECONDARY_SPELLS) do
        local n
        if C_Spell and C_Spell.GetSpellName then n = C_Spell.GetSpellName(id)
        elseif GetSpellInfo then n = (GetSpellInfo(id)) end
        if n then secondaryNames[n] = true end
    end
    for _, n in ipairs({ "Cooking", "First Aid", "Fishing", "Archaeology" }) do secondaryNames[n] = true end
end
local function IsTracked(name) return craftNames[name] or secondaryNames[name] or gatherNames[name] end

---------------------------------------------------------------- Data capture
local function Current()
    local c = Cfg()
    if not c then return end
    local key, name, realm = ns.GetCharKey()
    local _, class = UnitClass("player")
    local rec = c.chars[key] or {}
    rec.name, rec.realm, rec.class = name, realm, class
    rec.skills = rec.skills or {}
    rec.recipes = rec.recipes or {}
    c.chars[key] = rec
    return rec
end

-- skill levels of the learned crafting professions
local function ScanSkills()
    local rec = Current()
    if not rec then return end
    local found = {}
    local ran = false
    -- classic skill list
    if pcall(function()
        if GetNumSkillLines and GetSkillLineInfo then
            ran = true
            for i = 1, GetNumSkillLines() do
                local name, header, _, rank, _, _, maxRank = GetSkillLineInfo(i)
                if name and not header and IsTracked(name) then
                    found[name] = { rank = rank or 0, max = maxRank or 0 }
                end
            end
        end
    end) == false then return end
    -- newer profession API
    if not next(found) then
        pcall(function()
            if GetProfessions and GetProfessionInfo then
                ran = true
                for _, idx in pairs({ GetProfessions() }) do
                    local name, _, rank, maxRank, _, _, skillLine = GetProfessionInfo(idx)
                    if name then
                        found[name] = { rank = rank or 0, max = maxRank or 0, gather = GATHER_IDS[skillLine or 0] or nil }
                    end
                end
            end
        end)
    end
    if not ran then return end
    -- if the skill list could not be read, keep what is known (e.g. from opened profession windows)
    if next(found) then
        rec.skills = found
        -- forget recipes of professions that were unlearned
        for prof in pairs(rec.recipes) do
            if not found[prof] then rec.recipes[prof] = nil end
        end
    end
    if ns.ready then ns.Refresh() end
end

local scanQueued
local function QueueSkillScan()
    if scanQueued then return end
    scanQueued = true
    C_Timer.After(1, function() scanQueued = false; ScanSkills() end)
end

-- recipes of the open profession window (trade skill window or the older craft window)
local function ScanRecipes()
    local rec = Current()
    if not rec then return end
    local prof, list
    pcall(function()
        if GetTradeSkillLine and GetNumTradeSkills and GetNumTradeSkills() > 0 then
            prof = GetTradeSkillLine()
            list = {}
            for i = 1, GetNumTradeSkills() do
                local name, kind = GetTradeSkillInfo(i)
                if name and kind ~= "header" and kind ~= "subheader" then list[name] = true end
            end
        end
    end)
    if not (prof and craftNames[prof]) then
        prof, list = nil, nil
        pcall(function()
            if GetCraftDisplaySkillLine and GetNumCrafts and GetNumCrafts() > 0 then
                prof = GetCraftDisplaySkillLine()
                list = {}
                for i = 1, GetNumCrafts() do
                    local name, _, kind = GetCraftInfo(i)
                    if name and kind ~= "header" then list[name] = true end
                end
            end
        end)
    end
    if not (prof and list and next(list)) then
        prof, list = nil, nil
        pcall(function()
            if C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetAllRecipeIDs then
                local info = C_TradeSkillUI.GetBaseProfessionInfo()
                prof = info and info.professionName
                list = {}
                for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs()) do
                    local ri = C_TradeSkillUI.GetRecipeInfo(id)
                    if ri and ri.learned and ri.name then list[ri.name] = true end
                end
            end
        end)
    end
    if prof and list and (rec.skills[prof] or craftNames[prof]) and next(list) then
        rec.recipes[prof] = list
        -- a profession whose window can be opened is a learned profession
        if not rec.skills[prof] then rec.skills[prof] = { rank = 0, max = 0 } end
        return prof, list
    end
end

local function WindowOpen()
    for _, name in ipairs({ "TradeSkillFrame", "ProfessionsFrame", "CraftFrame" }) do
        local fr = _G[name]
        if fr and fr.IsShown and fr:IsShown() then return true end
    end
end
C_Timer.NewTicker(2, function()
    if ns.ready and Cfg() and WindowOpen() then pcall(ScanRecipes) end
end)

ns.RegisterEvent("PLAYER_ENTERING_WORLD", QueueSkillScan)
ns.RegisterEvent("SKILL_LINES_CHANGED", QueueSkillScan)
ns.RegisterEvent("TRADE_SKILL_SHOW", ScanRecipes)
ns.RegisterEvent("TRADE_SKILL_UPDATE", ScanRecipes)
ns.RegisterEvent("CRAFT_SHOW", ScanRecipes)
ns.RegisterEvent("CRAFT_UPDATE", ScanRecipes)
ns.RegisterEvent("TRADE_SKILL_LIST_UPDATE", ScanRecipes)
ns.RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED", ScanRecipes)
ns.RegisterEvent("LEARNED_SPELL_IN_TAB", QueueSkillScan)

---------------------------------------------------------------- Helpers
local function ColorName(rec)
    return "|cff" .. ns.ClassColorHex(rec.class) .. (rec.name or "?") .. "|r"
end

local function SortedChars()
    local list = {}
    for key, rec in ns.FactionChars(Cfg().chars, "professions") do list[#list + 1] = { key = key, data = rec } end
    table.sort(list, function(a, b) return (a.data.name or "") < (b.data.name or "") end)
    return list
end

local function SortedProfs(rec)
    local list = {}
    local c = Cfg()
    local showSecondary, showGather = c and c.showSecondary, c and c.showGathering
    for name, s in pairs(rec.skills or {}) do
        local gather = s.gather or gatherNames[name]
        if (showSecondary or not secondaryNames[name]) and (showGather or not gather) then
            list[#list + 1] = { name = name, rank = s.rank, max = s.max }
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

---------------------------------------------------------------- Panel
function P.OnInit()
    ns.db.prof = ns.db.prof or {}
    ns.db.prof.chars = ns.db.prof.chars or {}
    BuildCraftNames()
    BuildSecondaryNames()
    BuildGatherNames()
    Current()
    QueueSkillScan()
end

function P.GetText() return L["Professions"] end
function P.GetSideText() return "" end

function P.Tooltip(_, tt)
    tt:AddLine("UP: Professions", 1, 0.82, 0)
    local myRealm = GetRealmName()
    local any = false
    for _, item in ipairs(SortedChars()) do
        local rec = item.data
        local profs = SortedProfs(rec)
        if #profs > 0 then
            any = true
            local label = ColorName(rec)
            if rec.realm ~= myRealm then label = label .. " |cff888888(" .. rec.realm .. ")|r" end
            tt:AddLine(" ")
            tt:AddLine(label)
            for _, p in ipairs(profs) do
                tt:AddDoubleLine("  " .. p.name, p.rank .. "/" .. p.max, 1, 1, 1, 1, 1, 1)
            end
        end
    end
    if not any then tt:AddLine(L["No professions"], 0.7, 0.7, 0.7) end
end

---------------------------------------------------------------- Recipe tooltips
local RECIPE_CLASS = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9

local debugTip = false
local function Why(msg)
    if debugTip then print("|cff33ccffUP tip:|r " .. msg) end
end

local function Annotate(tt, data)
    if tt.upProfDone then return end
    if not Cfg() then return Why("no db") end
    local link
    if tt.GetItem then local _, l = tt:GetItem(); link = l end
    local id = (data and data.id) or (link and tonumber(link:match("item:(%d+)")))
    if not id and not link then return Why("no item on tooltip") end
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not info then return Why("GetItemInfoInstant missing") end
    local _, itemType, subType, _, _, classID = info(link or id)
    Why("item " .. tostring(id) .. " type=" .. tostring(itemType) .. " sub=" .. tostring(subType) .. " class=" .. tostring(classID))
    -- The title line of the tooltip is the best source: for a recipe item the game may report the
    -- crafted item ("Runed Copper Breastplate") while the title reads "Plans: Runed Copper Breastplate".
    local itemName
    if tt.GetName and tt:GetName() then
        local left = _G[tt:GetName() .. "TextLeft1"]
        itemName = left and left:GetText()
        if itemName then
            itemName = itemName:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        end
    end
    if not itemName then itemName = link and link:match("%[(.-)%]") end
    if not itemName and id then
        itemName = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and (GetItemInfo(id)))
    end
    if not itemName then return Why("no item name") end

    -- profession named in the tooltip text, e.g. "Requires Blacksmithing (55)"
    local function ProfFromText()
        local n = tt.GetName and tt:GetName()
        if not n then return end
        for i = 2, tt:NumLines() do
            local fs = _G[n .. "TextLeft" .. i]
            local txt = fs and fs:GetText()
            if txt and txt:find("%(%d+%)") then
                for prof in pairs(craftNames) do
                    if txt:find(prof, 1, true) then return prof end
                end
            end
        end
    end

    local recipe = itemName:match("^[^:：]+[:：]%s*(.+)$")
    local prof
    if classID == RECIPE_CLASS and subType then
        prof = subType                      -- a recipe item
    elseif recipe then
        prof = ProfFromText()               -- recipe item that is not classified as a recipe
    end
    -- only recipe items are extended (not the crafted item shown in the profession window)
    if not (prof and recipe) then return Why("'" .. itemName .. "' is not a recipe item") end
    subType = prof
    Why("recipe '" .. recipe .. "' profession '" .. tostring(subType) .. "'")

    local lines = {}
    for _, item in ipairs(SortedChars()) do
        local rec = item.data
        local skill = rec.skills and rec.skills[subType]
        if skill then
            local state
            if rec.recipes and rec.recipes[subType] then
                state = rec.recipes[subType][recipe] and ("|cff33ff33" .. L["Learned"] .. "|r")
                    or ("|cffff5555" .. L["Not learned"] .. "|r")
            else
                state = "|cff888888" .. L["Not scanned"] .. "|r"
            end
            lines[#lines + 1] = { ColorName(rec) .. " |cff888888(" .. subType .. " " .. skill.rank .. ")|r", state }
        end
    end
    if #lines == 0 then
        Why("no stored character has the profession '" .. subType .. "'")
        if classID == RECIPE_CLASS or itemName:find(":", 1, true) then
            tt.upProfDone = true
            tt:AddLine("|cff888888UP: " .. subType .. " - " .. L["No character recorded"] .. "|r")
            tt:Show()
        end
        return
    end
    tt.upProfDone = true
    tt:AddLine(" ")
    tt:AddLine("UP: " .. subType, 1, 0.82, 0)
    for _, l in ipairs(lines) do tt:AddDoubleLine(l[1], l[2], 1, 1, 1, 1, 1, 1) end
    tt:Show()
end

-- /up scan : scans the open profession window right now
function P.ScanNow()
    local prof, list = ScanRecipes()
    if prof then
        local n = 0
        for _ in pairs(list) do n = n + 1 end
        print("|cff33ccffUP scan:|r " .. prof .. ": " .. n .. " recipes recorded")
    else
        print("|cff33ccffUP scan:|r no open profession window found (open it first)")
    end
end

-- /up tip : toggles messages that explain why a recipe tooltip was (not) extended
function P.ToggleTipDebug()
    debugTip = not debugTip
    print("|cff33ccffUP tip:|r debug " .. (debugTip and "on - hover a recipe" or "off"))
end

local function HookTooltips()
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt then
            tt:HookScript("OnTooltipCleared", function(self) self.upProfDone = nil end)
        end
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
            if tt == GameTooltip or tt == ItemRefTooltip then
                local ok, err = pcall(Annotate, tt, data)
                if not ok and debugTip then print("|cff33ccffUP tip error:|r " .. tostring(err)) end
            end
        end)
    else
        for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tt then tt:HookScript("OnTooltipSetItem", function(self) local ok, err = pcall(Annotate, self); if not ok and debugTip then print("|cff33ccffUP tip error:|r " .. tostring(err)) end end) end
        end
    end
end
HookTooltips()

---------------------------------------------------------------- Settings
function P.BuildSettings()
    local e = {}
    local c = Cfg()
    e[#e + 1] = { kind = "check", text = L["Show secondary professions on each character"], checked = c and c.showSecondary and true or false,
                  func = function() c.showSecondary = not c.showSecondary; ns.Refresh() end }
    e[#e + 1] = { kind = "check", text = L["Show gathering professions on each character"], checked = c and c.showGathering and true or false,
                  func = function() c.showGathering = not c.showGathering; ns.Refresh() end }
    e[#e + 1] = { kind = "section", key = "prof:delete", text = L["Reset data:"] }
    if ns.IsExpanded("prof:delete") then
        local list = SortedChars()
        if #list == 0 then e[#e + 1] = { kind = "label", indent = 1, text = L["No characters stored."] } end
        for _, item in ipairs(list) do
            e[#e + 1] = {
                kind = "button", indent = 1,
                text = "|cff" .. ns.ClassColorHex(item.data.class) .. (item.data.name or "?") .. "|r |cffff5555 " .. L["[reset]"] .. "|r",
                func = function() Cfg().chars[item.key] = nil; ns.Refresh() end,
            }
        end
    end
    e[#e + 1] = { kind = "button", text = "|cffff8800" .. L["Clear all profession data"] .. "|r", closeMenu = true,
        func = function()
            ns.Confirm(L["Clear the stored professions of ALL characters?\nEach character is added again when you log in with it."],
                function() Cfg().chars = {}; Current(); QueueSkillScan(); ns.Refresh() end)
        end }
    return e
end

-- /up prof : prints what the addon sees (for troubleshooting)
function P.Debug()
    local function say(s) print("|cff33ccffUP prof:|r " .. s) end
    say("GetNumSkillLines=" .. tostring(GetNumSkillLines ~= nil) .. " GetProfessions=" .. tostring(GetProfessions ~= nil)
        .. " TooltipDataProcessor=" .. tostring(TooltipDataProcessor ~= nil))
    pcall(function()
        if GetNumSkillLines then
            local names = {}
            for i = 1, GetNumSkillLines() do
                local name, header = GetSkillLineInfo(i)
                if name and not header then names[#names + 1] = name end
            end
            say("skill lines: " .. table.concat(names, ", "))
        end
    end)
    ScanSkills()
    local rec = Current()
    local n = 0
    for name, s in pairs(rec and rec.skills or {}) do n = n + 1; say("stored: " .. name .. " " .. s.rank .. "/" .. s.max) end
    say("professions stored for this character: " .. n)
    for prof, list in pairs(rec and rec.recipes or {}) do
        local c = 0
        for _ in pairs(list) do c = c + 1 end
        say("recipes scanned: " .. prof .. " = " .. c)
    end
end

ns.RegisterFeature(P)
