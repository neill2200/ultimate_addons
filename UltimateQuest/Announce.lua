-- Ultimate Quest - group chat announcements
-- Optional: tells your party or raid when a quest objective is done (with
-- "Completed!" added when that finishes the quest) and when you pick up an
-- item that starts a quest. The objective one is on by default, the item one
-- is off. Only sent while you are in a group.

local _, ns = ...
local L = ns.L
local try, issecret = ns.try, ns.IsSecret

local ready = false      -- the first snapshot has been taken
local state = {}         -- [questID] = { complete = bool, objectives = { [i] = fulfilledBefore } }
local sent = {}          -- messages already sent, to not repeat one

local function Channel()
    local db = ns.db or {}
    if IsInRaid and IsInRaid() then
        if db.announceRaid == false then return nil end
        if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
        return "RAID"
    end
    if IsInGroup and IsInGroup() then
        if db.announceParty == false then return nil end
        if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
        return "PARTY"
    end
end

local function QuestText(questID, title)
    local link = type(GetQuestLink) == "function" and try(GetQuestLink, questID)
        or (C_QuestLog and C_QuestLog.GetQuestLink and try(C_QuestLog.GetQuestLink, questID))
    if type(link) == "string" and not issecret(link) and link ~= "" then return link end
    local q = ns.DB and ns.DB.Get(questID)
    title = title or (C_QuestLog and try(C_QuestLog.GetTitleForQuestID, questID)) or (q and q[1])
    if type(title) == "string" and not issecret(title) then
        -- a quest link built by hand, same format the game uses
        return ("|cffffff00|Hquest:%d:%d|h[%s]|h|r"):format(questID, (q and q[3] and q[3] > 0 and q[3]) or UnitLevel("player") or 1, title)
    end
    return "[" .. questID .. "]"
end

local function Send(message)
    local channel = Channel()
    if not channel or sent[message] then return end
    sent[message] = true
    C_Timer.After(30, function() sent[message] = nil end)
    pcall(SendChatMessage, "UltimateQuest - " .. message, channel)
end

-- "Kobold slain: 8/8" -> "8/8 Kobold slain"
local function Counted(text, done, total)
    local name, count = text:match("^(.-):%s*(%-?%d+%s*/%s*%d+)%s*$")
    if name then return count:gsub("%s", "") .. " " .. name end
    if text:find("%d+%s*/%s*%d+") then return text end
    return ("%d/%d %s"):format(done, total, text)
end

-- |4singular:plural; grammar escapes in localized text are refused by chat.
local function Plain(text, count)
    return (text:gsub("|4([^;]*);", function(forms)
        local first, second = forms:match("^([^:]*):?([^:]*)")
        return (count == 1 or second == "") and first or second
    end))
end

local function Snapshot(announce)
    local seen = {}
    for i = 1, try(C_QuestLog.GetNumQuestLogEntries) or 0 do
        local info = try(C_QuestLog.GetInfo, i)
        if type(info) == "table" and not info.isHeader and info.questID then
            local id = info.questID
            seen[id] = true
            local rec = state[id]
            local complete = (not issecret(info.isComplete) and info.isComplete)
                or try(C_QuestLog.ReadyForTurnIn, id) == true
            local objs = try(C_QuestLog.GetQuestObjectives, id)
            if not rec then
                rec = { complete = complete and true or false, objectives = {} }
                state[id] = rec
            end
            if type(objs) == "table" then
                for n, o in ipairs(objs) do
                    if type(o) == "table" and not issecret(o.numFulfilled) and not issecret(o.numRequired)
                        and type(o.numFulfilled) == "number" and type(o.numRequired) == "number" and o.numRequired > 0 then
                        local before = rec.objectives[n]
                        local done = o.numFulfilled >= o.numRequired
                        if announce and ns.db.announceObjectives and done and before == false
                            and type(o.text) == "string" and not issecret(o.text) and o.text ~= "" then
                            local msg = L.ANN_OBJECTIVE:format(Counted(Plain(o.text, o.numRequired), o.numFulfilled, o.numRequired), QuestText(id, info.title))
                            -- the quest is complete with this objective: say so on the same line
                            if complete then msg = msg .. " - " .. L.ANN_DONE end
                            Send(msg)
                        end
                        rec.objectives[n] = done
                    end
                end
            end
            rec.complete = complete and true or false
        end
    end
    -- quests that left the log (handed in or abandoned): nothing is announced
    for id in pairs(state) do
        if not seen[id] then state[id] = nil end
    end
end

-- Items in your bags that start a quest (click the item to accept it).
local startSeen, startReady = {}, false
local function ScanStarters(announce)
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemQuestInfo) then return end
    local present = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, try(C_Container.GetContainerNumSlots, bag) or 0 do
            local info = try(C_Container.GetContainerItemQuestInfo, bag, slot)
            local id = type(info) == "table" and not issecret(info.questID) and info.questID
            if type(id) == "number" and id > 0 and not info.isActive then
                present[id] = true
                if not startSeen[id] then
                    startSeen[id] = true
                    local done = try(C_QuestLog.IsQuestFlaggedCompleted, id) == true
                    local inLog = try(C_QuestLog.GetLogIndexForQuestID, id) ~= nil
                    if announce and ns.db.announcePickedUp and not done and not inLog then
                        Send(L.ANN_PICKEDUP:format(QuestText(id)))
                    end
                end
            end
        end
    end
    for id in pairs(startSeen) do
        if not present[id] then startSeen[id] = nil end
    end
end

local timer
local function Schedule()
    if timer or not ready or not ns.db then return end
    timer = true
    C_Timer.After(0.4, function()
        timer = nil
        local d = ns.db
        pcall(Snapshot, d.announceObjectives)
    end)
end

ns:OnInitialize(function()
    -- These two became on-by-default; a copy of the old default (off) that was
    -- saved earlier is switched on once. After that the choice stays yours.
    if not ns.db.announceDefaultsV1 then
        ns.db.announceDefaultsV1 = true
        ns.db.announceObjectives = true
    end
    for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "UNIT_QUEST_LOG_CHANGED" }) do
        pcall(ns.RegisterEvent, ns, ev, Schedule)
    end
    pcall(ns.RegisterEvent, ns, "BAG_UPDATE_DELAYED", function()
        if ready and ns.db then
            pcall(ScanStarters, true)
            -- the quest info of a freshly looted item can arrive a moment later
            C_Timer.After(1.5, function() if ready and ns.db then pcall(ScanStarters, true) end end)
        end
    end)
    pcall(ns.RegisterEvent, ns, "PLAYER_ENTERING_WORLD", function()
        -- take the first picture of the log once the game has loaded it
        C_Timer.After(5, function()
            if not ready then
                ready = true
                pcall(Snapshot, false)
                pcall(ScanStarters, false)
            end
        end)
    end)
end)
