-- Ultimate Quest - QuestDB
-- Works out which quests from the bundled database (Data/QuestData.lua) the
-- player can take, and groups them by quest giver. Shared by the minimap
-- tooltip and the world map pins.
--
-- The Forever client doesn't hand addons the list of available quests or
-- quest givers, so this bundled data is the source for both.

local _, ns = ...
local L = ns.L
local try, issecret = ns.try, ns.IsSecret

local D = {}
ns.DB = D

-- QuestDB field indexes
local NAME, REQ, LVL, RACES, CLASSES, PREGROUP, PRESINGLE, EXCL, MAXLVL, REPEAT, TEXT, SHARABLE, SKILL = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13
D.F = { NAME = NAME, REQ = REQ, LVL = LVL, TEXT = TEXT }

-- GiverDB field indexes
local G_NAME, G_X, G_Y, G_FAC, G_QUESTS = 1, 2, 3, 4, 5

-- Race and class masks can have bits above 32 (races Forever added), which
-- bit.band would cut off. rb / cb are always a single power of two.
local function band(mask, single)
    return math.floor(mask / single) % 2 == 1 and single or 0
end

function D.Get(questID)
    return ns.QuestDB and ns.QuestDB[questID]
end

function D.IsRepeatable(questID)
    local q = D.Get(questID)
    return q ~= nil and q[REPEAT] == 1
end

---------------------------------------------------------------------------
-- Player state
---------------------------------------------------------------------------
local raceBit, classBit, faction

local function PlayerInfo()
    if not raceBit then
        local _, _, raceID = UnitRace("player")
        local _, _, classID = UnitClass("player")
        -- The race masks only know Classic's eight races (Forever's own races
        -- have no rows), so other races skip the race check: 0 = no filter.
        raceBit = (raceID and raceID <= 8) and 2 ^ (raceID - 1) or 0
        classBit = classID and 2 ^ (classID - 1) or 0
        local f = UnitFactionGroup("player")
        faction = (f == "Alliance" and "A") or (f == "Horde" and "H") or nil
    end
    return raceBit, classBit, faction
end

-- Professions the character has learned, as skill line IDs. nil when the
-- client can't tell (then no quest is hidden for its profession).
local knownSkills
local SKILL_FIRST_AID = 129 -- not listed with the professions on every client
function D.KnownSkills()
    if knownSkills == nil then
        knownSkills = false
        if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
            local set = {}
            local list = { try(GetProfessions) }
            for i = 1, 6 do
                local idx = list[i]
                if type(idx) == "number" and not issecret(idx) then
                    local info = { try(GetProfessionInfo, idx) }
                    local line = info[7]
                    if type(line) == "number" and not issecret(line) then set[line] = true end
                end
            end
            knownSkills = set
        end
    end
    return knownSkills or nil
end

local function Completed(id)
    return try(C_QuestLog.IsQuestFlaggedCompleted, id) == true
end

local function InLog(id)
    return try(C_QuestLog.GetLogIndexForQuestID, id) ~= nil
end

local function GreenRange()
    return try(UnitQuestTrivialLevelRange, "player") or try(GetQuestGreenRange) or 8
end

---------------------------------------------------------------------------
-- Status of one quest for the player (cached until quest/level changes)
--   "available" - can be accepted now
--   "low"       - can be accepted, but grey (little or no XP)
--   "high"      - not yet: required level is above the player's
--   nil         - not for this character (done, in log, wrong race/class, prerequisites missing)
---------------------------------------------------------------------------
local statusCache = {}
local cacheVersion = 0

-- Quests of content that isn't open yet: the Ahn'Qiraj gate chain and war
-- effort, later raids, and world events (Winter Veil, Darkmoon Faire ...)
-- outside their dates.
local AQ_IDS = {}
for _, i in ipairs({ 8305, 8555, 8576, 8577, 8584, 8597, 8606, 8620, 8728, 8729, 8743,
    8789, 8790, 8792, 8793, 8794, 8795, 8796, 8797, 9251, 9257, 9269, 9270, 9271 }) do AQ_IDS[i] = true end
for i = 8742, 8766 do AQ_IDS[i] = true end   -- Anachronos: gate and class paths
-- Raid content that isn't announced for Forever yet (Molten Core and the
-- Hydraxis chain, Blackwing Lair, Zul'Gurub, Naxxramas).
for _, i in ipairs({ 6804, 6805, 6821, 6822, 6823, 6824, 7486, 7848, 7784, 7786, 8195, 8240, 8730,
    9121, 9122, 9123, 9208, 9209, 9210, 9229 }) do AQ_IDS[i] = true end
for i = 8053, 8079 do AQ_IDS[i] = true end   -- Zul'Gurub: Paragons of Power
-- Onyxia's head hand-ins: the raids open on 9 December 2026.
local RAID_IDS = { [7491] = true, [7496] = true, [7497] = true }
local function RaidsOpen()
    local t = date("*t", GetServerTime and GetServerTime() or time())
    return t.year > 2026 or (t.year == 2026 and (t.month > 12 or (t.month == 12 and t.day >= 9)))
end

local function Unavailable(id, name)
    if AQ_IDS[id] or name:find("^The %a+ Needs ") then return true end
    if ns.EventHidden and ns.EventHidden(id) then return true end
    if RAID_IDS[id] and not RaidsOpen() then return true end
    return false
end

local function ComputeStatus(questID)
    local q = D.Get(questID)
    if not q then return nil end
    -- Removed quests stay in the data (marked by their text); never offer them.
    if Unavailable(questID, q[NAME]) then return nil end
    -- Nightmare Incursion missions don't exist in Forever either.
    local text = q[TEXT] or ""
    if text:find("^This quest is no longer available") or text:find("Nightmare Incursion", 1, true)
        or q[NAME]:find("Nightmare Incursion", 1, true) or q[NAME]:find(" Mission [IVX]+:") then
        return nil
    end
    local rb, cb = PlayerInfo()
    if q[RACES] ~= 0 and rb ~= 0 and band(q[RACES], rb) == 0 then return nil end
    if q[CLASSES] ~= 0 and cb ~= 0 and band(q[CLASSES], cb) == 0 then return nil end
    -- profession quests only for characters that learned the profession
    local skill = q[SKILL]
    if skill and skill ~= 0 and skill ~= SKILL_FIRST_AID then
        local known = D.KnownSkills()
        if known and not known[skill] then return nil end
    end
    if InLog(questID) then return nil end
    if q[REPEAT] == 0 and Completed(questID) then return nil end
    for _, id in ipairs(q[EXCL]) do
        if Completed(id) or InLog(id) then return nil end
    end
    for _, id in ipairs(q[PREGROUP]) do
        if not Completed(id) then return nil end
    end
    if #q[PRESINGLE] > 0 then
        local ok = false
        for _, id in ipairs(q[PRESINGLE]) do
            if Completed(id) then ok = true break end
        end
        if not ok then return nil end
    end
    local level = UnitLevel("player") or 1
    if q[MAXLVL] > 0 and level > q[MAXLVL] then return nil end
    if q[REQ] > level then return "high" end
    if q[LVL] > 0 and q[LVL] < level - GreenRange() then return "low" end
    return "available"
end

function D.Status(questID)
    local s = statusCache[questID]
    if s == nil then
        s = ComputeStatus(questID) or false
        statusCache[questID] = s
    end
    return s or nil
end

-- Is the quest inside the level range set in the options?
function D.InRange(questID)
    local q = D.Get(questID)
    if not q then return false end
    local level = UnitLevel("player") or 1
    local lvl = q[LVL] > 0 and q[LVL] or q[REQ]
    -- Quest level between (you - levelBelow) and (you + levelAbove).
    return lvl >= level - (ns.db.levelBelow or 5) and lvl <= level + (ns.db.levelAbove or 4)
end

-- One rule for every list the addon shows: inside the level range, and
-- (unless allowHigh) not above the player's required level.
function D.IsShown(entry, allowHigh)
    if entry.status == "high" and not allowHigh then return false end
    return D.InRange(entry.id)
end

function D.ShownQuests(giver, allowHigh)
    local list = {}
    for _, entry in ipairs(giver.quests) do
        if D.IsShown(entry, allowHigh) then list[#list + 1] = entry end
    end
    return list
end

---------------------------------------------------------------------------
-- Quest givers on a map
-- Returns a list of { name, mapID, x, y, quests = { {id, status}, ... },
--                     minReq, hasAvailable, hasHigh, allLow }
---------------------------------------------------------------------------
local giverCache = {}

-- Giver table for a name + quest list, or nil if none of the quests is for you.
local function MakeGiver(name, questIDs)
    local quests, minReq = {}, nil
    local hasAvailable, hasHigh, allLow = false, false, true
    for _, id in ipairs(questIDs) do
        local status = D.Status(id)
        if status then
            quests[#quests + 1] = { id = id, status = status }
            local req = D.Get(id)[REQ]
            if not minReq or req < minReq then minReq = req end
            if status == "high" then hasHigh = true end
            if status == "available" then hasAvailable = true end
            if status ~= "low" then allLow = false end
        end
    end
    if #quests == 0 then return nil end
    table.sort(quests, function(a, b)
        local qa, qb = D.Get(a.id), D.Get(b.id)
        if qa[REQ] ~= qb[REQ] then return qa[REQ] < qb[REQ] end
        return qa[NAME] < qb[NAME]
    end)
    return {
        name = name, quests = quests, minReq = minReq,
        hasAvailable = hasAvailable, hasHigh = hasHigh, allLow = allLow,
    }
end

local function BuildGivers(mapID)
    local list = {}
    local rows = ns.GiverDB and ns.GiverDB[mapID]
    if not rows then return list end
    local _, _, fac = PlayerInfo()
    for _, row in ipairs(rows) do
        local friendly = row[G_FAC]
        if not fac or friendly == "" or friendly:find(fac, 1, true) then
            local g = MakeGiver(row[G_NAME], row[G_QUESTS])
            if g then
                g.mapID, g.x, g.y = mapID, row[G_X], row[G_Y]
                list[#list + 1] = g
            end
        end
    end
    return list
end

-- Quests an NPC starts, for the NPC's own tooltip (cached like the map lists).
local npcCache = {}
function D.GiverForNpc(npcID, name)
    local c = npcCache[npcID]
    if c == nil then
        local ids = ns.NpcQuests and ns.NpcQuests[npcID]
        c = ids and MakeGiver(name, ids) or false
        npcCache[npcID] = c
    end
    return c or nil
end

-- Starters whose position the data doesn't have (objects like the Lost
-- Shipping Crate): found by the name the game shows for them.
local nameCache = {}
function D.GiverByName(name)
    local c = nameCache[name]
    if c == nil then
        local ids = ns.NameQuests and ns.NameQuests[name]
        c = ids and MakeGiver(name, ids) or false
        nameCache[name] = c
    end
    return c or nil
end

-- NPCs and objects that finish quests on a map (turn-in), same position
-- fields as quest givers: { name, mapID, x, y, quests = { questIDs } }.
local enderCache = {}
function D.EndersOnMap(mapID)
    local c = enderCache[mapID]
    if not c then
        c = {}
        local rows = ns.EnderDB and ns.EnderDB[mapID]
        local _, _, fac = PlayerInfo()
        for _, row in ipairs(rows or {}) do
            local friendly = row[G_FAC]
            if not fac or friendly == "" or friendly:find(fac, 1, true) then
                c[#c + 1] = { name = row[G_NAME], mapID = mapID, x = row[G_X], y = row[G_Y], quests = row[G_QUESTS] }
            end
        end
        enderCache[mapID] = c
    end
    return c
end

function D.GiversOnMap(mapID)
    local c = giverCache[mapID]
    if not c then
        c = BuildGivers(mapID)
        giverCache[mapID] = c
    end
    return c
end

-- The map itself plus its parents, as long as they are zone-or-smaller maps
-- (a player standing in a city district still finds the zone's quest givers).
function D.MapChain(mapID)
    local chain = {}
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    local guard = 0
    while mapID and mapID > 0 and guard < 6 do
        guard = guard + 1
        chain[#chain + 1] = mapID
        local info = try(C_Map.GetMapInfo, mapID)
        -- Stop at the zone; continue only from dungeon/micro/orphan maps.
        if not info or not info.mapType or info.mapType <= zoneType then break end
        mapID = info.parentMapID
    end
    return chain
end

---------------------------------------------------------------------------
-- World coordinates of a giver (yards; cached)
---------------------------------------------------------------------------
function D.GiverWorldPos(g)
    if g.wx == nil then
        g.wx = false
        if C_Map.GetWorldPosFromMapPos and CreateVector2D then
            local continent, pos = try(C_Map.GetWorldPosFromMapPos, g.mapID, CreateVector2D(g.x, g.y))
            if continent and pos and not issecret(continent) then
                g.wc, g.wx, g.wy = continent, pos.x, pos.y
            end
        end
    end
    if g.wx then return g.wc, g.wx, g.wy end
end

---------------------------------------------------------------------------
-- Shared tooltip block for one quest giver (minimap and world map)
---------------------------------------------------------------------------
local MAX_LINES_COMPACT, MAX_LINES_FULL = 4, 10
local GRAY = { r = 0.55, g = 0.55, b = 0.55 }
local REDC = { r = 1, g = 0.25, b = 0.25 }

local function StatusColor(q, status)
    if status == "high" then return REDC end
    if status == "low" then return GRAY end
    return ns.Quest.GetColor(q[LVL] > 0 and q[LVL] or q[REQ])
end

-- One quest line block: "[level] name   Requires level N", the description
-- and (if wanted) the quest ID. Used for quests you can pick up and for
-- quests you can turn in.
function D.AddQuestEntry(tt, id, status, compact, ready)
    local q = D.Get(id)
    local player = UnitLevel("player") or 1
    local name, lvl, req, text
    if q then
        name, req, text = q[NAME], q[REQ], q[TEXT]
        lvl = q[LVL] > 0 and q[LVL] or q[REQ]
    else
        name = ns.Quest.GetTitle(id) or L.QUEST_NUM:format(id)
        lvl = ns.Quest.GetLevel(id) or 0
        req = ns.Quest.GetRequiredLevel(id) or lvl
        text = ""
    end
    local c = status and StatusColor(q or { [LVL] = lvl, [REQ] = req }, status) or ns.Quest.GetColor(lvl)
    local reqColor = req > player and REDC or { r = 0.8, g = 0.8, b = 0.8 }
    if ready then
        -- a quest to turn in: the status takes the place of the required level
        tt:AddDoubleLine(("[%d] %s"):format(lvl, name), L.ST_READY, c.r, c.g, c.b, 0.25, 1, 0.25)
    elseif ns.db.showQuestReqLevel ~= false then
        tt:AddDoubleLine(("[%d] %s"):format(lvl, name), L.REQUIRES_LEVEL:format(req),
            c.r, c.g, c.b, reqColor.r, reqColor.g, reqColor.b)
    else
        tt:AddLine(("[%d] %s"):format(lvl, name), c.r, c.g, c.b)
    end
    if not compact and ns.db.showQuestDesc ~= false and text and text ~= "" then
        tt:AddLine("    " .. text, 0.7, 0.7, 0.7, true)
    end
    if ns.db.showQuestID then
        tt:AddLine("    " .. L.LBL_QUEST_ID .. " " .. id, 0.5, 0.5, 0.5)
    end
end

function D.AddGiverToTooltip(tt, giver, opts)
    opts = opts or {}
    -- One rule for every tooltip (minimap, NPC, object, world map): quests
    -- above your level stay out, and more than two quests get the short form.
    local list = D.ShownQuests(giver, false)
    if #list == 0 and not opts.header then return false end
    if opts.header then
        tt:SetText(giver.name, 1, 1, 1)
    elseif opts.title then
        if tt:NumLines() > 0 then tt:AddLine(" ") end
        tt:AddLine(giver.name, 1, 1, 1)
    end

    local compact = #list > 2
    local max = compact and MAX_LINES_COMPACT or MAX_LINES_FULL
    for i, entry in ipairs(list) do
        if i > max then
            tt:AddLine("  " .. L.MORE_QUESTS:format(#list - max), 0.6, 0.6, 0.6)
            break
        end
        D.AddQuestEntry(tt, entry.id, entry.status, compact)
    end
    return true
end

---------------------------------------------------------------------------
-- Cache invalidation
---------------------------------------------------------------------------
local function Invalidate()
    knownSkills = nil
    wipe(statusCache)
    wipe(giverCache)
    wipe(npcCache)
    wipe(nameCache)
    wipe(enderCache)
    cacheVersion = cacheVersion + 1
    ns:Fire("QUESTDB_CHANGED")
end
D.Invalidate = Invalidate

function D.Version() return cacheVersion end

local pending = false
local function QueueInvalidate()
    if pending then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        Invalidate()
    end)
end

for _, ev in ipairs({ "SKILL_LINES_CHANGED", "TRADE_SKILL_LIST_UPDATE", "LEARNED_SPELL_IN_SKILL_LINE", "UNLEARNED_SPELL_IN_SKILL_LINE" }) do
    pcall(ns.RegisterEvent, ns, ev, QueueInvalidate) -- not every client has every event
end
ns:RegisterEvent("QUEST_ACCEPTED", QueueInvalidate)
ns:RegisterEvent("QUEST_TURNED_IN", QueueInvalidate)
ns:RegisterEvent("QUEST_REMOVED", QueueInvalidate)
ns.QuestDB_Refresh = QueueInvalidate   -- used by Events.lua when the calendar loads
ns:RegisterEvent("PLAYER_LEVEL_UP", function()
    C_Timer.After(1, Invalidate) -- UnitLevel updates a moment after the event
end)
ns:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    raceBit = nil
    QueueInvalidate()
    -- The client can report quests as not done until a moment after login.
    C_Timer.After(5, Invalidate)
    C_Timer.After(15, Invalidate)
end)

-- /uq quest <id>: why a quest is (not) shown.
function D.Explain(questID)
    local q = D.Get(questID)
    if not q then ns:Print(("quest %d is not in the database"):format(questID)) return end
    local rb, cb = PlayerInfo()
    ns:Print(("%d %s: completedFlag=%s inLog=%s status=%s repeat=%s race=%s/%s class=%s/%s req=%d level=%d"):format(
        questID, q[NAME], tostring(Completed(questID)), tostring(InLog(questID)), tostring(D.Status(questID)),
        tostring(q[REPEAT]), tostring(q[RACES]), tostring(rb), tostring(q[CLASSES]), tostring(cb), q[REQ], UnitLevel("player") or 0))
end
ns:On("SETTING_CHANGED", function(key)
    if key == "levelBelow" or key == "levelAbove" then ns:Fire("QUESTDB_CHANGED") end
end)
