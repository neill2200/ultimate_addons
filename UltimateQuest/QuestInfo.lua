-- Ultimate Quest - QuestInfo
-- Collects quest data from the Mainline C_QuestLog / C_QuestLine APIs and
-- builds the shared tooltip used by the minimap and the world map.

local _, ns = ...
local L = ns.L

local Q = {}
ns.Quest = Q

---------------------------------------------------------------------------
-- Safe API access
-- Every API call goes through try() so a missing or changed function on the
-- Forever client degrades gracefully instead of throwing Lua errors.
---------------------------------------------------------------------------
local function finish(ok, ...)
    if ok then return ... end
end

local function try(fn, ...)
    if type(fn) ~= "function" then return nil end
    return finish(pcall(fn, ...))
end
ns.try = try

-- Midnight-era API restrictions can hand addons "secret" values.
local issecret = issecretvalue or function() return false end
ns.IsSecret = issecret

local QuestLog  = C_QuestLog or {}
local QuestLine = C_QuestLine or {}

---------------------------------------------------------------------------
-- Title -> questID index (used to resolve minimap tooltip lines)
---------------------------------------------------------------------------
local titleIndex = {}
local logDirty = true

function Q.RegisterTitle(title, questID)
    if type(title) ~= "string" or title == "" or issecret(title) or not questID then return end
    local key = title:lower()
    titleIndex[key] = titleIndex[key] or {}
    titleIndex[key][questID] = true
end

local function RebuildFromLog()
    logDirty = false
    local n = try(QuestLog.GetNumQuestLogEntries) or 0
    for i = 1, n do
        local info = try(QuestLog.GetInfo, i)
        if info and not info.isHeader and info.questID and info.questID > 0 then
            Q.RegisterTitle(info.title, info.questID)
        end
    end
end

-- Returns an array of quest IDs whose title matches, quests in the log first.
function Q.FindByTitle(title)
    if logDirty then RebuildFromLog() end
    local set = type(title) == "string" and titleIndex[title:lower()]
    if not set then return nil end
    local inLog, others = {}, {}
    for questID in pairs(set) do
        if try(QuestLog.GetLogIndexForQuestID, questID) then
            inLog[#inLog + 1] = questID
        else
            others[#others + 1] = questID
        end
    end
    for _, id in ipairs(others) do inLog[#inLog + 1] = id end
    return inLog
end

---------------------------------------------------------------------------
-- Data loading
---------------------------------------------------------------------------
local pending = {}

function Q.RequestData(questID)
    if not questID or pending[questID] then return end
    pending[questID] = true
    try(QuestLog.RequestLoadQuestByID, questID)
end

ns:RegisterEvent("QUEST_LOG_UPDATE", function() logDirty = true end)

ns:RegisterEvent("QUEST_DATA_LOAD_RESULT", function(_, questID, success)
    if not pending[questID] then return end
    pending[questID] = nil
    if success then
        ns:Fire("QUEST_DATA_LOADED", questID)
    end
end)

---------------------------------------------------------------------------
-- Basic getters
---------------------------------------------------------------------------
function Q.GetLogInfo(questID)
    local index = try(QuestLog.GetLogIndexForQuestID, questID)
    if not index then return nil end
    return try(QuestLog.GetInfo, index), index
end

function Q.GetTitle(questID, lineInfo)
    local title = try(QuestLog.GetTitleForQuestID, questID)
    if (not title or title == "") and lineInfo then title = lineInfo.questName end
    if (not title or title == "") and QuestUtils_GetQuestName then
        title = try(QuestUtils_GetQuestName, questID)
    end
    if (not title or title == "") and ns.QuestDB and ns.QuestDB[questID] then
        title = ns.QuestDB[questID][1]
    end
    if title == "" or issecret(title) then return nil end
    return title
end

function Q.GetLevel(questID)
    local info = Q.GetLogInfo(questID)
    if info and (info.level or 0) > 0 then return info.level end
    local level = try(QuestLog.GetQuestDifficultyLevel, questID)
    if type(level) == "number" and level > 0 then return level end
    local dbq = ns.QuestDB and ns.QuestDB[questID]
    if dbq and dbq[3] and dbq[3] > 0 then return dbq[3] end
    return nil
end

local function PlayerLevel()
    return UnitLevel("player") or 0
end
Q.PlayerLevel = PlayerLevel

-- Required (minimum) level.
-- The Mainline API has no documented "required level" call, so this checks
-- the quest-line data for a level field and probes any C_QuestLog function
-- the Forever client exposes with RequiredLevel / MinLevel in its name.
-- Returns level, isExact. isExact = false means the quest level was used instead.
local REQ_FIELDS = { "requiredLevel", "minLevel", "minimumLevel", "reqLevel" }
local reqFunctions

local function FindRequiredLevelFunctions()
    reqFunctions = {}
    for name, fn in pairs(QuestLog) do
        if type(name) == "string" and type(fn) == "function"
            and (name:find("RequiredLevel") or name:find("MinLevel") or name:find("MinimumLevel")) then
            reqFunctions[#reqFunctions + 1] = fn
        end
    end
end

function Q.GetRequiredLevel(questID, lineInfo)
    local dbq = ns.QuestDB and ns.QuestDB[questID]
    if dbq and dbq[2] and dbq[2] > 0 then return dbq[2], true end
    if lineInfo then
        for _, key in ipairs(REQ_FIELDS) do
            local v = lineInfo[key]
            if type(v) == "number" and not issecret(v) and v > 0 then return v, true end
        end
    end
    if not reqFunctions then FindRequiredLevelFunctions() end
    for _, fn in ipairs(reqFunctions) do
        local v = try(fn, questID)
        if type(v) == "number" and not issecret(v) and v > 0 then return v, true end
    end
    local level = Q.GetLevel(questID)
    if level then return level, false end
    return nil
end

function Q.IsInRange(level)
    if not level then return true end
    local p = PlayerLevel()
    if p <= 0 then return true end
    return level >= p - (ns.db.levelBelow or 5) and level <= p + (ns.db.levelAbove or 4)
end

local DEFAULT_COLOR = { r = 1, g = 0.82, b = 0 }

function Q.GetColor(level)
    if level and GetQuestDifficultyColor then
        local c = try(GetQuestDifficultyColor, level)
        if type(c) == "table" and c.r then return c end
    end
    return NORMAL_FONT_COLOR or DEFAULT_COLOR
end

function Q.GetDifficultyLabel(level)
    local diff = level - PlayerLevel()
    local trivialRange = try(UnitQuestTrivialLevelRange, "player") or try(GetQuestGreenRange) or 8
    if diff >= 5 then
        return L.DIFF_VERY_HARD
    elseif diff >= 3 then
        return L.DIFF_HARD
    elseif diff >= -2 then
        return L.DIFF_STANDARD
    elseif diff >= -trivialRange then
        return L.DIFF_EASY
    end
    return L.DIFF_TRIVIAL
end

---------------------------------------------------------------------------
-- Distance in yards from the player to a point / quest
---------------------------------------------------------------------------
local function WorldPos(mapID, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local continent, pos = try(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
    if continent and pos and not issecret(continent) then return continent, pos end
end

function Q.GetDistance(questID, lineInfo, mapID)
    if Q.GetLogInfo(questID) then
        local distSq, onContinent = try(QuestLog.GetDistanceSqToQuest, questID)
        if type(distSq) == "number" and not issecret(distSq) and onContinent then
            return math.sqrt(distSq)
        end
        return nil
    end
    if not (lineInfo and mapID and lineInfo.x and lineInfo.y) then return nil end
    local playerMap = C_Map and try(C_Map.GetBestMapForUnit, "player")
    if not playerMap or issecret(playerMap) then return nil end
    local ppos = try(C_Map.GetPlayerMapPosition, playerMap, "player")
    if not ppos or issecret(ppos) then return nil end
    local px, py = ppos:GetXY()
    local c1, w1 = WorldPos(playerMap, px, py)
    local c2, w2 = WorldPos(mapID, lineInfo.x, lineInfo.y)
    if not (c1 and c2) or c1 ~= c2 then return nil end
    local dx, dy = w1.x - w2.x, w1.y - w2.y
    return math.sqrt(dx * dx + dy * dy)
end

---------------------------------------------------------------------------
-- Shared tooltip builder
--
-- opts:
--   asHeader       = true  -> quest title becomes the tooltip header (map pins)
--   noTitle        = true  -> don't add a title line (Blizzard already shows it)
--   skipObjectives = true  -> Blizzard already lists objectives
--   compact        = true  -> several quests in one tooltip, keep it short
--   lineInfo       = QuestLineInfo table from C_QuestLine (available quests)
--   mapID          = uiMapID the quest was found on
---------------------------------------------------------------------------
local GRAY  = { 0.6, 0.6, 0.6 }
local WHITE = { 1, 1, 1 }
local LABEL = { 1, 0.82, 0 }
local GREEN = { 0.25, 1, 0.25 }
local RED   = { 1, 0.25, 0.25 }

local function AddPair(tt, left, right, rc)
    rc = rc or WHITE
    tt:AddDoubleLine(left, right, LABEL[1], LABEL[2], LABEL[3], rc[1], rc[2], rc[3])
end

local function ItemLine(name, texture, count, quality)
    local text = name or "?"
    if count and count > 1 then text = text .. " x" .. count end
    if texture then text = "|T" .. texture .. ":0|t " .. text end
    local qc = ITEM_QUALITY_COLORS and quality and ITEM_QUALITY_COLORS[quality]
    if qc and qc.hex then text = qc.hex .. text .. "|r" end
    return text
end

function Q.AddToTooltip(tt, questID, opts)
    if not tt or not questID or issecret(questID) then return end
    opts = opts or {}
    local db = ns.db
    local lineInfo = opts.lineInfo
    local info = Q.GetLogInfo(questID)

    tt.uqQuestIDs = tt.uqQuestIDs or {}
    tt.uqQuestIDs[questID] = true

    local title = Q.GetTitle(questID, lineInfo)
    if not title then Q.RequestData(questID) end
    local level = Q.GetLevel(questID)
    if not level then Q.RequestData(questID) end
    local color = Q.GetColor(level)
    -- The level has its own line below; the title stays plain (coloured by difficulty).
    local heading = title or L.QUEST_NUM:format(questID)

    -- Title
    if opts.asHeader then
        tt:SetText(heading, color.r, color.g, color.b, 1, true)
    elseif not opts.noTitle then
        if tt:NumLines() > 0 then tt:AddLine(" ") end
        tt:AddLine(heading, color.r, color.g, color.b, true)
    elseif tt:NumLines() > 0 then
        tt:AddLine(" ")
    end

    -- Quest type / tags
    local tags, seen = {}, {}
    local function tag(text)
        if text and text ~= "" and not seen[text] then
            seen[text] = true
            tags[#tags + 1] = text
        end
    end
    local tagInfo = try(QuestLog.GetQuestTagInfo, questID)
    if type(tagInfo) == "table" then tag(tagInfo.tagName) end
    if info then
        if (info.suggestedGroup or 0) > 1 then
            tag(L.TAG_GROUP:format(info.suggestedGroup))
        end
        local freq = Enum and Enum.QuestFrequency
        if freq and info.frequency == freq.Daily then tag(L.TAG_DAILY) end
        if freq and info.frequency == freq.Weekly then tag(L.TAG_WEEKLY) end
    end
    if lineInfo then
        if lineInfo.isCampaign then tag(L.TAG_CAMPAIGN) end
        if lineInfo.isLegendary then tag(L.TAG_LEGENDARY) end
        if lineInfo.isImportant then tag(L.TAG_IMPORTANT) end
        if lineInfo.isDaily then tag(L.TAG_DAILY) end
        if lineInfo.isLocalStory then tag(L.TAG_LOCAL_STORY) end
    end
    if #tags > 0 then
        tt:AddLine(table.concat(tags, ", "), GRAY[1], GRAY[2], GRAY[3])
    end

    -- Level and difficulty
    if level then
        AddPair(tt, L.LBL_LEVEL, ("%d - %s"):format(level, Q.GetDifficultyLabel(level)), { color.r, color.g, color.b })
    end
    local reqLevel, exact = Q.GetRequiredLevel(questID, lineInfo)
    if reqLevel and exact then
        AddPair(tt, L.LBL_REQ_LEVEL, tostring(reqLevel), reqLevel > PlayerLevel() and RED or WHITE)
    end

    -- Status
    if info then
        if try(QuestLog.IsFailed, questID) then
            AddPair(tt, L.LBL_STATUS, L.ST_FAILED, RED)
        elseif try(QuestLog.ReadyForTurnIn, questID) or info.isComplete then
            AddPair(tt, L.LBL_STATUS, L.ST_READY, GREEN)
        end
        -- "In progress" is not shown: that's what a quest in the log is.
    elseif try(QuestLog.IsQuestFlaggedCompleted, questID) then
        AddPair(tt, L.LBL_STATUS, L.ST_COMPLETED, GRAY)
    else
        AddPair(tt, L.LBL_STATUS, L.ST_AVAILABLE, GREEN)
    end

    if not opts.compact then
        -- Storyline
        local mapID = opts.mapID or try(GetQuestUiMapID, questID)
        local questLineName = lineInfo and lineInfo.questLineName
        if not questLineName and mapID then
            local ql = try(QuestLine.GetQuestLineInfo, questID, mapID)
            questLineName = type(ql) == "table" and ql.questLineName or nil
        end
        if questLineName and questLineName ~= "" then
            AddPair(tt, L.LBL_STORYLINE, questLineName)
        end

        -- Zone
        local mapInfo = mapID and C_Map and try(C_Map.GetMapInfo, mapID)
        if type(mapInfo) == "table" and mapInfo.name then
            AddPair(tt, L.LBL_ZONE, mapInfo.name)
        end

        -- Distance
        if db.showDistance then
            local yards = Q.GetDistance(questID, lineInfo, mapID)
            if yards then AddPair(tt, L.LBL_DISTANCE, L.DIST_YARDS:format(yards)) end
        end
    end

    -- Objectives
    if not opts.skipObjectives then
        local objectives = try(QuestLog.GetQuestObjectives, questID)
        local added = false
        if type(objectives) == "table" then
            for _, o in ipairs(objectives) do
                if o.text and o.text ~= "" then
                    if not added then
                        tt:AddLine(L.LBL_OBJECTIVES, LABEL[1], LABEL[2], LABEL[3])
                        added = true
                    end
                    local c = o.finished and GREEN or WHITE
                    tt:AddLine("  - " .. o.text, c[1], c[2], c[3], true)
                end
            end
        end
        -- Quests with only a text objective ("Speak to ...")
        local _, index = Q.GetLogInfo(questID)
        if not added and index and GetQuestLogQuestText then
            local _, objectiveText = try(GetQuestLogQuestText, index)
            if objectiveText and objectiveText ~= "" and not issecret(objectiveText) then
                tt:AddLine(L.LBL_OBJECTIVE, LABEL[1], LABEL[2], LABEL[3])
                tt:AddLine(objectiveText, WHITE[1], WHITE[2], WHITE[3], true)
            end
        end
    end

    -- Rewards
    if db.showRewards and not opts.compact then
        local xp = try(GetQuestLogRewardXP, questID)
        local money = try(GetQuestLogRewardMoney, questID)
        local numItems = try(GetNumQuestLogRewards, questID) or 0
        local numChoices = try(GetNumQuestLogChoices, questID, true) or 0
        local hasAny = (xp and xp > 0) or (money and money > 0) or numItems > 0 or numChoices > 0
        if hasAny then
            tt:AddLine(L.LBL_REWARDS, LABEL[1], LABEL[2], LABEL[3])
            if xp and xp > 0 then
                local text = BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or tostring(xp)
                tt:AddLine("  " .. L.XP:format(text), WHITE[1], WHITE[2], WHITE[3])
            end
            if money and money > 0 and GetCoinTextureString then
                tt:AddLine("  " .. GetCoinTextureString(money), WHITE[1], WHITE[2], WHITE[3])
            end
            for i = 1, numItems do
                local name, texture, count, quality = try(GetQuestLogRewardInfo, i, questID)
                if name then
                    tt:AddLine("  " .. ItemLine(name, texture, count, quality), WHITE[1], WHITE[2], WHITE[3])
                end
            end
            if numChoices > 0 then
                tt:AddLine("  " .. (numChoices > 1 and L.CHOICE_MANY:format(numChoices) or L.CHOICE_ONE),
                    WHITE[1], WHITE[2], WHITE[3])
            end
        end
    end

    -- Misc
    if info and try(QuestLog.IsPushableQuest, questID) and not opts.compact then
        tt:AddLine(L.SHAREABLE, GRAY[1], GRAY[2], GRAY[3])
    end
    if db.showQuestID then
        AddPair(tt, L.LBL_QUEST_ID, tostring(questID), GRAY)
    end
end
