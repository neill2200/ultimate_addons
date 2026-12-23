-- Ultimate Quest - zone tracking
-- Optional: the quest tracker follows the zone you are in. Quests of other
-- zones are taken off the tracker while you are away and put back when you
-- return. Quests of the zone you are in are tracked. The quest log is not
-- touched, only the tracked flag.

local _, ns = ...
local L = ns.L
local try, issecret = ns.try, ns.IsSecret

local running, timer, pending, loadRetries

-- Names of the player's current zone: the map and its parents up to the
-- zone, plus the zone texts the game shows.
local function ZoneNames()
    local names = {}
    local function add(n)
        if type(n) == "string" and not issecret(n) and n ~= "" then names[n:lower()] = true end
    end
    local mapID = try(C_Map.GetBestMapForUnit, "player")
    if mapID and not issecret(mapID) then
        local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
        local guard = 0
        while mapID and mapID > 0 and guard < 6 do
            guard = guard + 1
            local info = try(C_Map.GetMapInfo, mapID)
            if not info then break end
            add(info.name)
            if info.mapType and info.mapType <= zoneType then break end
            mapID = info.parentMapID
        end
    end
    add(try(GetRealZoneText))
    add(try(GetZoneText))
    return names
end

-- Quests that have a marker (objective or turn-in) on the player's map or the
-- zone above it. Unlike C_QuestLog.IsOnMap this does not depend on which map
-- the world map window happens to show.
local function QuestsOnPlayerMaps()
    local set = {}
    if not (C_QuestLog and C_QuestLog.GetQuestsOnMap) then return set end
    local mapID = try(C_Map.GetBestMapForUnit, "player")
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    local guard = 0
    while mapID and not issecret(mapID) and mapID > 0 and guard < 6 do
        guard = guard + 1
        local list = try(C_QuestLog.GetQuestsOnMap, mapID)
        if type(list) == "table" then
            for _, q in ipairs(list) do
                local id = type(q) == "table" and q.questID or q
                if type(id) == "number" and not issecret(id) then set[id] = true end
            end
        end
        local info = try(C_Map.GetMapInfo, mapID)
        if not info or (info.mapType and info.mapType <= zoneType) then break end
        mapID = info.parentMapID
    end
    return set
end

-- { [questID] = inCurrentZone } for every quest in the log.
local function QuestsInZone()
    local names = ZoneNames()
    local onMaps = QuestsOnPlayerMaps()
    local result = {}
    local header
    local num = try(C_QuestLog.GetNumQuestLogEntries) or 0
    for i = 1, num do
        local info = try(C_QuestLog.GetInfo, i)
        if type(info) == "table" then
            if info.isHeader then
                header = type(info.title) == "string" and not issecret(info.title) and info.title:lower() or nil
            elseif info.questID and not info.isHidden then
                -- The zone header of the quest log decides. Quests without a usable
                -- header fall back to the quest markers on the player's map.
                local inZone
                if header ~= nil then
                    inZone = names[header] == true
                else
                    inZone = onMaps[info.questID] == true
                end
                -- IsOnMap follows the map the world map window shows, so it is only a
                -- fallback for clients without GetQuestsOnMap
                if header == nil and not inZone and not C_QuestLog.GetQuestsOnMap and C_QuestLog.IsOnMap then
                    local onMap = try(C_QuestLog.IsOnMap, info.questID)
                    inZone = onMap == true
                end
                result[info.questID] = inZone
            end
        end
    end
    return result
end

local function Hidden()
    ns.db.zoneHidden = ns.db.zoneHidden or {}
    return ns.db.zoneHidden
end

local function Restore(hidden, inLog)
    for id, kind in pairs(hidden) do
        if inLog and inLog[id] == nil then
            hidden[id] = nil -- quest is gone
        else
            try(C_QuestLog.AddQuestWatch, id, type(kind) == "number" and kind or nil)
            hidden[id] = nil
        end
    end
end

local Schedule
local function Apply()
    timer = nil
    if not ns.db or running then return end
    if InCombatLockdown and InCombatLockdown() then pending = true return end
    pending = false
    running = true
    local hidden = Hidden()
    if not ns.db.zoneTracking then
        Restore(hidden, nil)
        running = false
        return
    end
    local zone = QuestsInZone()
    if next(zone) == nil and (try(C_QuestLog.GetNumQuestLogEntries) or 0) == 0 then
        -- the quest log is not loaded yet (login, reload): do nothing, and above
        -- all do not forget the quests hidden so far
        running = false
        loadRetries = (loadRetries or 0) + 1
        if loadRetries <= 10 then C_Timer.After(2, function() Schedule(0) end) end
        return
    end
    loadRetries = 0
    local super = try(C_SuperTrack.GetSuperTrackedQuestID)
    for id, inZone in pairs(zone) do
        local kind = try(C_QuestLog.GetQuestWatchType, id)
        if inZone then
            if hidden[id] ~= nil then
                try(C_QuestLog.AddQuestWatch, id, type(hidden[id]) == "number" and hidden[id] or nil)
                hidden[id] = nil
            elseif kind == nil then
                -- a quest of this zone that is not tracked yet: track it
                try(C_QuestLog.AddQuestWatch, id)
            end
        elseif kind ~= nil then
            hidden[id] = type(kind) == "number" and kind or true
            try(C_QuestLog.RemoveQuestWatch, id)
        end
    end
    for id in pairs(hidden) do
        if zone[id] == nil then hidden[id] = nil end -- no longer in the log
    end
    if super and super ~= 0 and try(C_SuperTrack.GetSuperTrackedQuestID) ~= super and zone[super] ~= false then
        try(C_SuperTrack.SetSuperTrackedQuestID, super)
    end
    running = false
end

-- /uq zone: shows how each quest is judged, then applies the setting now.
function ns.ZoneDebug()
    local names = ZoneNames()
    local list = {}
    for n in pairs(names) do list[#list + 1] = n end
    ns:Print(("zone tracking: setting=%s, zone names: %s"):format(tostring(ns.db.zoneTracking), table.concat(list, " | ")))
    local header
    for i = 1, try(C_QuestLog.GetNumQuestLogEntries) or 0 do
        local info = try(C_QuestLog.GetInfo, i)
        if type(info) == "table" then
            if info.isHeader then
                header = info.title
                print("  [header] " .. tostring(header))
            elseif info.questID then
                print(("  %d %s | header=%s | headerMatch=%s | IsOnMap=%s | watch=%s"):format(
                    info.questID, tostring(info.title), tostring(header),
                    tostring(header and names[tostring(header):lower()] == true),
                    C_QuestLog.IsOnMap and tostring(try(C_QuestLog.IsOnMap, info.questID)) or "n/a",
                    tostring(try(C_QuestLog.GetQuestWatchType, info.questID))))
            end
        end
    end
    local n = 0
    for _ in pairs(Hidden()) do n = n + 1 end
    print("  hidden by zone tracking: " .. n)
    timer = nil
    Apply()
    print("  applied; watched quests now: " .. tostring(try(C_QuestLog.GetNumQuestWatches)))
end

function Schedule(delay)
    if timer then return end
    timer = true
    C_Timer.After(delay or 1.5, function()
        if not pcall(Apply) then running = false end
    end)
end

ns:OnInitialize(function()
    for _, ev in ipairs({ "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
        pcall(ns.RegisterEvent, ns, ev, function()
            if ev ~= "PLAYER_REGEN_ENABLED" or pending then
                Schedule(ev == "PLAYER_ENTERING_WORLD" and 2 or 1.5)
                -- quest markers of a new zone can arrive late: check once more
                C_Timer.After(8, function() Schedule(0) end)
                -- after a login or reload the tracked list arrives later than the log
                if ev == "PLAYER_ENTERING_WORLD" then
                    for _, t in ipairs({ 5, 12, 25 }) do C_Timer.After(t, function() Schedule(0) end) end
                end
            end
        end)
    end
    -- the first quest log update after login or reload
    local first = true
    pcall(ns.RegisterEvent, ns, "QUEST_LOG_UPDATE", function()
        if first then first = false; Schedule(1) end
    end)
    ns:On("SETTING_CHANGED", function(key)
        if key == "zoneTracking" then Schedule(0.2) end
    end)
end)
