-- Ultimate Quest - Quest links
-- Clicking a quest link in chat opens the game's quest tooltip. This adds
-- what it means for you: completed, in your log, can be picked up (and
-- where), level too low, or which quests of the chain you still need first.

local _, ns = ...
local L = ns.L
local D = ns.DB
local try = ns.try

local NAME, REQ, LVL, RACES, CLASSES, PREGROUP, PRESINGLE, EXCL, MAXLVL, REPEAT, SHARE = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12
local MAX_CHAIN_LINES = 8

local GREEN = { 0.25, 1, 0.25 }
local RED = { 1, 0.3, 0.3 }
local YELLOW = { 1, 0.82, 0 }
local GREY = { 0.6, 0.6, 0.6 }
local WHITE = { 0.9, 0.9, 0.9 }

-- Race and class masks can have bits above 32 (races Forever added), which
-- bit.band would cut off. rb / cb are always a single power of two.
local function band(mask, single)
    return math.floor(mask / single) % 2 == 1 and single or 0
end

local function Completed(id) return try(C_QuestLog.IsQuestFlaggedCompleted, id) == true end
local function InLog(id) return try(C_QuestLog.GetLogIndexForQuestID, id) ~= nil end

local function PlayerBits()
    local _, _, raceID = UnitRace("player")
    local _, _, classID = UnitClass("player")
    -- Race masks only cover Classic's eight races; other races aren't filtered.
    return (raceID and raceID <= 8) and 2 ^ (raceID - 1) or 0, classID and 2 ^ (classID - 1) or 0
end

local function Done(id)
    local q = D.Get(id)
    if q and q[REPEAT] == 1 then return false end
    return Completed(id)
end

---------------------------------------------------------------------------
-- Where a quest starts: quest giver name and zone (first one for your faction)
---------------------------------------------------------------------------
local starts
local function StartOf(questID)
    if not starts then
        starts = {}
        local f = UnitFactionGroup("player")
        local fac = (f == "Alliance" and "A") or (f == "Horde" and "H") or nil
        for mapID, rows in pairs(ns.GiverDB or {}) do
            for _, row in ipairs(rows) do
                local friendly = row[4]
                if not fac or friendly == "" or friendly:find(fac, 1, true) then
                    for _, id in ipairs(row[5]) do
                        if not starts[id] then starts[id] = { name = row[1], mapID = mapID } end
                    end
                end
            end
        end
    end
    return starts[questID]
end

local function ZoneName(mapID)
    local info = try(C_Map.GetMapInfo, mapID)
    return info and info.name
end

---------------------------------------------------------------------------
-- Quest chain still to do, in the order to do it (earliest first)
---------------------------------------------------------------------------
local function MissingChain(questID)
    local list, seen = {}, {}
    local function visit(id, depth)
        if seen[id] or depth > 25 then return end
        seen[id] = true
        local q = D.Get(id)
        if not q then return end
        for _, pre in ipairs(q[PREGROUP]) do
            if not Done(pre) then visit(pre, depth + 1) end
        end
        if #q[PRESINGLE] > 0 then
            local any = false
            for _, pre in ipairs(q[PRESINGLE]) do
                if Done(pre) then any = true break end
            end
            if not any then
                -- one of them is enough: the one you have, else the lowest level one
                local pick
                for _, pre in ipairs(q[PRESINGLE]) do
                    if InLog(pre) then pick = pre break end
                end
                if not pick then
                    for _, pre in ipairs(q[PRESINGLE]) do
                        local p = D.Get(pre)
                        if p and (not pick or p[REQ] < D.Get(pick)[REQ]) then pick = pre end
                    end
                end
                if pick then visit(pick, depth + 1) end
            end
        end
        if id ~= questID then list[#list + 1] = id end
    end
    visit(questID, 0)
    return list
end

---------------------------------------------------------------------------
-- Tooltip lines
---------------------------------------------------------------------------
local function Line(tt, text, c, wrap)
    tt:AddLine(text, c[1], c[2], c[3], wrap)
end

local function AddStatus(tt, questID)
    tt:AddLine(" ")
    tt:AddLine(L.LNK_STATUS, YELLOW[1], YELLOW[2], YELLOW[3])

    local q = D.Get(questID)
    if not q then
        if Completed(questID) then Line(tt, L.LNK_COMPLETED, GREEN) return end
        if InLog(questID) then Line(tt, L.LNK_IN_LOG, YELLOW) return end
        Line(tt, L.LNK_UNKNOWN, GREY, true)
        return
    end

    if q[REPEAT] == 1 then Line(tt, L.LNK_REPEATABLE, { 0.4, 0.75, 1 }) end
    if q[REPEAT] ~= 1 and Completed(questID) then Line(tt, L.LNK_COMPLETED, GREEN) return end
    if InLog(questID) then Line(tt, L.LNK_IN_LOG, YELLOW) return end

    local rb, cb = PlayerBits()
    if (q[RACES] ~= 0 and rb ~= 0 and band(q[RACES], rb) == 0)
        or (q[CLASSES] ~= 0 and cb ~= 0 and band(q[CLASSES], cb) == 0) then
        Line(tt, L.LNK_WRONG_CHAR, RED, true)
        return
    end
    for _, id in ipairs(q[EXCL]) do
        if Completed(id) or InLog(id) then
            local other = D.Get(id)
            Line(tt, L.LNK_EXCLUSIVE:format(other and other[NAME] or ("#" .. id)), RED, true)
            return
        end
    end

    local level = UnitLevel("player") or 1
    if q[MAXLVL] > 0 and level > q[MAXLVL] then
        Line(tt, L.LNK_MAXLEVEL:format(q[MAXLVL]), RED)
        return
    end

    local blocked = false
    local chain = MissingChain(questID)
    if #chain > 0 then
        blocked = true
        Line(tt, L.LNK_CHAIN, RED)
        for i, id in ipairs(chain) do
            if i > MAX_CHAIN_LINES then
                Line(tt, "  " .. L.MORE_QUESTS:format(#chain - MAX_CHAIN_LINES), GREY)
                break
            end
            local p = D.Get(id)
            local lvl = p[LVL] > 0 and p[LVL] or p[REQ]
            local text = ("  %d. [%d] %s"):format(i, lvl, p[NAME])
            if InLog(id) then
                tt:AddDoubleLine(text, L.LNK_STEP_LOG, WHITE[1], WHITE[2], WHITE[3], YELLOW[1], YELLOW[2], YELLOW[3])
            elseif D.Status(id) == "available" or D.Status(id) == "low" then
                tt:AddDoubleLine(text, L.LNK_STEP_AVAILABLE, WHITE[1], WHITE[2], WHITE[3], GREEN[1], GREEN[2], GREEN[3])
            else
                Line(tt, text, WHITE)
            end
        end
    end

    if q[REQ] > level then
        blocked = true
        Line(tt, L.LNK_LEVEL:format(q[REQ], level), RED)
    end

    if not blocked then Line(tt, L.LNK_AVAILABLE, GREEN) end

    local start = StartOf(questID)
    if start then
        local zone = ZoneName(start.mapID)
        Line(tt, zone and L.LNK_GIVER:format(start.name, zone) or L.LNK_GIVER_NOZONE:format(start.name), WHITE, true)
    end
end

-- Can it be shared with the party? The game knows for quests in your log;
-- for the others the quest data says.
local function AddShareable(tt, questID)
    local share
    if InLog(questID) and C_QuestLog.IsPushableQuest then
        share = try(C_QuestLog.IsPushableQuest, questID)
    end
    if share == nil then
        local q = D.Get(questID)
        if q and q[SHARE] == 1 then share = true elseif q and q[SHARE] == 0 then share = false end
    end
    if share == true then
        Line(tt, L.SHAREABLE, GREEN)
    elseif share == false then
        Line(tt, L.NOT_SHAREABLE, GREY)
    end
end

local function Enhance(tt, questID)
    if not (ns.db and ns.db.questLinkTooltip) then return end
    if type(questID) ~= "number" or (ns.IsSecret and ns.IsSecret(questID)) then return end
    if tt.uqLinkQuest == questID then return end
    tt.uqLinkQuest = questID
    local ok, err = pcall(AddStatus, tt, questID)
    if not ok and ns.debug then ns:Print("quest link error: " .. tostring(err)) end
    pcall(AddShareable, tt, questID)
    tt:Show()
end

local function WatchTooltip(tt)
    if not tt or tt.uqLinkWatched then return end
    tt.uqLinkWatched = true
    tt:HookScript("OnTooltipCleared", function(self) self.uqLinkQuest = nil end)
    -- Fallback when the tooltip data system doesn't report the quest.
    if tt.SetHyperlink then
        hooksecurefunc(tt, "SetHyperlink", function(self, link)
            local id = type(link) == "string" and tonumber(link:match("quest:(%d+)"))
            if id then Enhance(self, id) end
        end)
    end
end

ns:OnInitialize(function()
    WatchTooltip(ItemRefTooltip) -- opened by clicking a link in chat
    WatchTooltip(GameTooltip)    -- shown by addons that preview links on hover
    local questType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Quest
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and questType then
        TooltipDataProcessor.AddTooltipPostCall(questType, function(self, data)
            if self ~= ItemRefTooltip then return end
            if self.IsForbidden and self:IsForbidden() then return end
            Enhance(self, data and data.id)
        end)
    end
end)
