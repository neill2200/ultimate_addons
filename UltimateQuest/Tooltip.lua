-- Ultimate Quest - Tooltip
-- Minimap tooltip:
--   * "Dangerous!" entries become "<quest giver>: Requires level X"
--   * quest givers under the cursor get their quest list (level, required
--     level, objective) - the same block the world map pins show
--   * quests from your log shown on the minimap get level, status,
--     objectives and rewards
-- Also adds details to Blizzard's own quest pins on the world map.

local _, ns = ...
local L = ns.L
local Q = ns.Quest
local D = ns.DB
local try = ns.try
local issecret = ns.IsSecret

local MAX_QUESTS_PER_TOOLTIP = 3
local busy = false

local function CleanLine(text)
    text = text:gsub("|T.-|t", "")
    text = text:gsub("|A.-|a", "")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
    text = text:gsub("|r", "")
    return strtrim(text)
end

-- The minimap tooltip refreshes every frame, so the same line would repeat
-- endlessly. A line is only printed again after a few seconds.
local debugSeen = {}
local function Debug(...)
    if not ns.debug then return end
    local msg = strjoin(" ", tostringall(...))
    local now = GetTime()
    if debugSeen[msg] and now - debugSeen[msg] < 5 then return end
    debugSeen[msg] = now
    ns:Print("|cff999999[debug]|r " .. msg)
end

local function SplitLines(text)
    local out = {}
    text = text:gsub("|n", "\n")
    for line in (text .. "\n"):gmatch("(.-)\n") do
        out[#out + 1] = line
    end
    return out
end

---------------------------------------------------------------------------
-- Cursor on the minimap -> world position (yards)
---------------------------------------------------------------------------
-- Classic minimap radius in yards per zoom level, used when the client has
-- no C_Minimap.GetViewRadius.
local OUTDOOR_RADIUS = { [0] = 233.33, 200, 166.67, 133.33, 100, 66.67 }
local INDOOR_RADIUS  = { [0] = 150, 120, 90, 60, 40, 25 }

local function MinimapRadiusYards()
    local r = C_Minimap and try(C_Minimap.GetViewRadius)
    if type(r) == "number" and not issecret(r) and r > 0 then return r end
    local zoom = Minimap:GetZoom() or 0
    local indoors = try(IsIndoors)
    return (indoors and INDOOR_RADIUS[zoom]) or OUTDOOR_RADIUS[zoom] or 233.33
end

local function PlayerWorldPosition()
    local mapID = try(C_Map.GetBestMapForUnit, "player")
    if not mapID or issecret(mapID) then return nil end
    local pos = try(C_Map.GetPlayerMapPosition, mapID, "player")
    if not pos or issecret(pos) then return nil end
    local continent, world = try(C_Map.GetWorldPosFromMapPos, mapID, pos)
    if not continent or not world or issecret(continent) then return nil end
    return mapID, continent, world.x, world.y
end

-- Returns playerMapID, continent, cursorWorldX, cursorWorldY, yardsPerPixel
local function CursorWorldPosition()
    local mapID, continent, px, py = PlayerWorldPosition()
    if not mapID then return nil end

    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local dx, dy = cx / scale - mx, cy / scale - my
    local ypp = MinimapRadiusYards() / (Minimap:GetWidth() / 2)

    -- Rotating minimap: turn the screen offset back to north-up.
    local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
    if getCVar and try(getCVar, "rotateMinimap") == "1" then
        local f = try(GetPlayerFacing)
        if f and not issecret(f) then
            local c, s = math.cos(f), math.sin(f)
            dx, dy = dx * c - dy * s, dx * s + dy * c
        end
    end

    -- World coordinates: x grows to the north, y grows to the west.
    return mapID, continent, px + dy * ypp, py - dx * ypp, ypp
end

-- Quest givers near the cursor, nearest first. Each entry is a giver table
-- from QuestDB with .dist (yards) added. The minimap tooltip is rebuilt every
-- frame, so the result is cached while cursor, player and data stay the same.
local nearKey, nearResult, allResult

local function GiversNearCursor()
    local mapID, continent, wx, wy, ypp = CursorWorldPosition()
    if not mapID then
        if nearKey ~= "nopos" then Debug("player/cursor position unavailable") end
        nearKey, nearResult, allResult = "nopos", {}, nil
        return nearResult, allResult
    end
    local key = ("%d:%d:%d:%.2f:%d"):format(mapID, math.floor(wx), math.floor(wy), ypp, D.Version())
    if key == nearKey then return nearResult, allResult end
    nearKey = key
    local maxYards = math.max(ypp * 10, 8)
    local all, found = {}, {}
    for _, m in ipairs(D.MapChain(mapID)) do
        for _, g in ipairs(D.GiversOnMap(m)) do
            local gc, gx, gy = D.GiverWorldPos(g)
            g.dist = (gc == continent) and math.sqrt((gx - wx) ^ 2 + (gy - wy) ^ 2) or math.huge
            all[#all + 1] = g
            if g.dist <= maxYards then found[#found + 1] = g end
        end
    end
    table.sort(all, function(a, b) return a.dist < b.dist end)
    table.sort(found, function(a, b) return a.dist < b.dist end)
    Debug(("map %d, cursor %.1f/%.1f, %.1f yd/px, %d quest givers in reach"):format(mapID, wx, wy, ypp, #found))
    for _, g in ipairs(found) do
        Debug(("  %.0f yd %s - %d quests, min req %d%s"):format(g.dist, g.name, #g.quests, g.minReq,
            g.hasHigh and " (has too-high quests)" or ""))
    end
    nearResult, allResult = found, all
    return found, all
end

---------------------------------------------------------------------------
-- Minimap tooltip
---------------------------------------------------------------------------
local function InLog(id)
    return try(C_QuestLog.GetLogIndexForQuestID, id) ~= nil
end

local function IndexOf(list, value)
    for i, v in ipairs(list) do
        if v == value then return i end
    end
    return math.huge
end

-- Puts the shortened lines back. A line with nothing left can't be removed
-- from a tooltip, so then the tooltip is rebuilt from the lines that remain.
local function RemoveGameLines(tt, keptText)
    local name = tt:GetName()
    local emptied = false
    for _, text in pairs(keptText) do
        if strtrim(text) == "" then emptied = true end
    end
    if not emptied then
        for i, text in pairs(keptText) do
            _G[name .. "TextLeft" .. i]:SetText(text)
        end
        return
    end
    local rows = {}
    for i = 1, tt:NumLines() do
        local left, right = _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i]
        local lt = keptText[i] or (left and left:GetText())
        if lt and not issecret(lt) and strtrim(lt) ~= "" then
            local row = { lt, left:GetTextColor() }
            local rt = right and right:IsShown() and right:GetText()
            if rt and not issecret(rt) and rt ~= "" then
                row.right = { rt, right:GetTextColor() }
            end
            rows[#rows + 1] = row
        end
    end
    tt:ClearLines()
    tt.uqMinimap = true
    for _, row in ipairs(rows) do
        if row.right then
            local rr = row.right
            tt:AddDoubleLine(row[1], rr[1], row[2], row[3], row[4], rr[2], rr[3], rr[4])
        else
            tt:AddLine(row[1], row[2], row[3], row[4])
        end
    end
end

-- Quests in your log that are ready to turn in and whose turn-in NPC or
-- object is under the cursor. The game hides the text of those minimap lines
-- from addons, so the quest is found by where its turn-in point is.
local function ReadyQuestsNearCursor()
    local mapID, continent, wx, wy, ypp = CursorWorldPosition()
    if not mapID then return nil end
    local ready = {}
    for i = 1, try(C_QuestLog.GetNumQuestLogEntries) or 0 do
        local info = try(C_QuestLog.GetInfo, i)
        if type(info) == "table" and not info.isHeader and info.questID
            and (info.isComplete or try(C_QuestLog.ReadyForTurnIn, info.questID) == true) then
            ready[info.questID] = true
        end
    end
    local maxYards = math.max(ypp * 10, 8)
    local found, seen = {}, {}
    if ns.debug then
        local ids = {}
        for id in pairs(ready) do ids[#ids + 1] = id end
        Debug("turn-in: ready quests in log: " .. (#ids > 0 and table.concat(ids, ",") or "none"))
    end
    for _, m in ipairs(D.MapChain(mapID)) do
        for _, e in ipairs(D.EndersOnMap(m)) do
            local gc, gx, gy = D.GiverWorldPos(e)
            if gc == continent then
                local d = math.sqrt((gx - wx) ^ 2 + (gy - wy) ^ 2)
                if d <= maxYards then
                    if ns.debug then Debug(("turn-in: %.0f yd %s finishes %s"):format(d, e.name, table.concat(e.quests, ","))) end
                    for _, id in ipairs(e.quests) do
                        if ready[id] and not seen[id] then
                            seen[id] = true
                            found[#found + 1] = { id = id, d = d }
                        end
                    end
                end
            end
        end
    end
    table.sort(found, function(a, b) return a.d < b.d end)
    Debug(("turn-in: %d ready quests at the cursor"):format(#found))
    local out = {}
    for i, f in ipairs(found) do out[i] = f.id end
    return #out > 0 and out or nil
end

-- Forever gives the minimap tooltip its quest rows as tooltip data lines of
-- type QuestTitle, and a line's id is the quest ID even when the text isn't
-- readable. Returns the readable quest IDs and how many were hidden.
local function QuestIDsFromTooltipData(tt)
    local lineTypes = Enum and Enum.TooltipDataLineType
    local data = tt.GetTooltipData and try(tt.GetTooltipData, tt)
    if type(data) ~= "table" or issecret(data) or not lineTypes or not lineTypes.QuestTitle then return {}, 0 end
    local lines = data.lines
    if type(lines) ~= "table" or issecret(lines) then return {}, 0 end
    local ids, hidden = {}, 0
    for _, line in ipairs(lines) do
        if type(line) == "table" and not issecret(line) then
            local lt = line.type
            if not issecret(lt) and lt == lineTypes.QuestTitle then
                local id = line.id
                if issecret(id) or type(id) ~= "number" then
                    hidden = hidden + 1
                else
                    ids[#ids + 1] = id
                end
            end
        end
    end
    if ns.debug then Debug(("turn-in: tooltip data has %d quest title rows, %d with readable id (%s)"):format(
        #ids + hidden, #ids, table.concat(ids, ","))) end
    return ids, hidden
end

local function EnhanceMinimap(tt)
    local name = tt:GetName()
    local matched, seen = {}, {}
    local changed = false
    local logQuestIDs, seenLog = {}, {}

    -- Quest giver with this name, nearest to the cursor. Entries can repeat
    -- (two "Dangerous!" blips), so a giver may match more than one line.
    local function byPosition(clean)
        local _, all = GiversNearCursor()
        if all then
            for _, g in ipairs(all) do
                if g.name == clean then return g end
            end
            return nil
        end
        -- No position available: any giver with that name in this zone.
        local mapID = try(C_Map.GetBestMapForUnit, "player")
        if not mapID or issecret(mapID) then return nil end
        for _, m in ipairs(D.MapChain(mapID)) do
            for _, g in ipairs(D.GiversOnMap(m)) do
                if g.name == clean then return g end
            end
        end
    end

    local function byName(clean)
        return byPosition(clean) or D.GiverByName(clean)
    end

    -- The game lists log quests on the minimap as "title" plus "- x/y objective"
    -- lines. Those quests get their own block below (with the same objectives),
    -- so the game's lines for them are taken out.
    local removedAny, skipObjectives = false, false
    local keptText = {} -- line -> remaining text ("" = nothing left)

    local sawSecret = false
    for i = 1, tt:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if text and issecret(text) then sawSecret = true end
        if text and not issecret(text) then
            local parts = SplitLines(text)
            local kept, removedHere = {}, false
            for p = 1, #parts do
                local clean = CleanLine(parts[p])
                local drop = false
                if skipObjectives and clean:find("^%-") then
                    drop = true
                elseif clean ~= "" then
                    skipObjectives = false
                    -- A quest giver with quests in your range: its quests are
                    -- listed below; the line itself stays as the game wrote it.
                    local g = byName(clean)
                    if g and #D.ShownQuests(g, false) > 0 then
                        if not seen[g] then
                            seen[g] = true
                            matched[#matched + 1] = g
                        end
                    else
                        -- A quest from the log?
                        local ids = Q.FindByTitle(clean)
                        if ids then
                            local shown = false
                            for _, id in ipairs(ids) do
                                if not seenLog[id] then
                                    seenLog[id] = true
                                    logQuestIDs[#logQuestIDs + 1] = id
                                end
                                if InLog(id) and IndexOf(logQuestIDs, id) <= MAX_QUESTS_PER_TOOLTIP then
                                    shown = true
                                end
                            end
                            if shown then
                                drop = true
                                skipObjectives = true
                            end
                        end
                    end
                end
                if drop then
                    removedHere = true
                else
                    kept[#kept + 1] = parts[p]
                end
            end
            if removedHere then
                removedAny = true
                keptText[i] = table.concat(kept, "\n")
            end
        end
    end

    if removedAny then RemoveGameLines(tt, keptText) end

    -- A quest to turn in (yellow question mark): the game's line stays, and
    -- the quest is listed under it like a quest you can pick up. The game
    -- hides the line's text, so the quest is found by its turn-in point.
    local turnIn
    if #logQuestIDs == 0 then
        -- Best: the quest IDs on the tooltip's own quest rows.
        local okI, rowIDs = pcall(QuestIDsFromTooltipData, tt)
        if okI and rowIDs and #rowIDs > 0 then
            local ready = {}
            for _, id in ipairs(rowIDs) do
                if try(C_QuestLog.ReadyForTurnIn, id) == true then ready[#ready + 1] = id end
            end
            if #ready > 0 then turnIn = ready end
        end
        -- Otherwise: ready quests whose turn-in point is under the cursor.
        if not turnIn then
            local okR, near = pcall(ReadyQuestsNearCursor)
            if okR then turnIn = near else Debug("turn-in error:", near) end
        end
    end

    -- Text the client won't let addons read: we can't see which entries are
    -- quest givers, so show the quest givers right under the cursor (unless
    -- the cursor is on a turn-in point).
    if sawSecret and #matched == 0 and not turnIn then
        local near = GiversNearCursor()
        for i = 1, math.min(2, #near) do matched[#matched + 1] = near[i] end
    end

    for _, g in ipairs(matched) do
        D.AddGiverToTooltip(tt, g, { title = true })
        changed = true
    end

    if turnIn then
        for i = 1, math.min(#turnIn, MAX_QUESTS_PER_TOOLTIP) do
            D.AddQuestEntry(tt, turnIn[i], nil, #turnIn > 2, true)
        end
        changed = true
    end

    if #logQuestIDs > 0 then
        local compactLog = #logQuestIDs > 1
        for i = 1, math.min(#logQuestIDs, MAX_QUESTS_PER_TOOLTIP) do
            Q.AddToTooltip(tt, logQuestIDs[i], { compact = compactLog })
        end
        if #logQuestIDs > MAX_QUESTS_PER_TOOLTIP then
            tt:AddLine(L.MORE_QUESTS:format(#logQuestIDs - MAX_QUESTS_PER_TOOLTIP), 0.6, 0.6, 0.6)
        end
        changed = true
    end
    return changed
end

---------------------------------------------------------------------------
-- Hooks
---------------------------------------------------------------------------
local function IsBlizzardMapQuestPin(owner)
    if type(owner) ~= "table" or owner.uqPin then return false end
    local questID = owner.questID
    if type(questID) ~= "number" or issecret(questID) then return false end
    return type(owner.GetMap) == "function"
end

-- Blizzard's map pin (user waypoint) on the world map.
local function IsWaypointPin(owner)
    return type(owner) == "table" and not owner.uqPin
        and type(owner.CopySlashCommandToClipboard) == "function"
        and type(owner.GetMap) == "function"
end

-- The quest giver standing where the map pin is (set by clicking one of our
-- quest giver icons, or placed there by hand).
local WAYPOINT_REACH = 0.006 -- map units
local function GiverAtWaypoint()
    local point = C_Map.GetUserWaypoint and try(C_Map.GetUserWaypoint)
    if type(point) ~= "table" or not point.uiMapID or not point.position then return nil end
    local mapID = point.uiMapID
    if issecret(mapID) then return nil end
    local px, py = point.position.x, point.position.y
    if type(px) ~= "number" or issecret(px) then return nil end
    local best, bestD
    for _, m in ipairs(D.MapChain(mapID)) do
        for _, g in ipairs(D.GiversOnMap(m)) do
            if g.mapID == mapID then
                local d = math.max(math.abs(g.x - px), math.abs(g.y - py))
                if d <= WAYPOINT_REACH and (not bestD or d < bestD) then best, bestD = g, d end
            end
        end
    end
    return best
end

-- Forever's Minimap_OnUpdate rebuilds the tooltip every frame with
-- SetOwner(UIParent, "ANCHOR_CURSOR") + SetMinimapMouseover(), so the owner
-- is UIParent, not the minimap.
local function IsMinimapTooltip(tt, owner)
    if tt.uqMinimap or owner == Minimap then return true end
    return owner == UIParent and Minimap:IsMouseOver() and Minimap:IsVisible()
end

-- Debug: describe every tooltip once (owner + lines), so we can see how the
-- client builds the minimap tooltip.
local lastDump
local function DumpTooltip(tt, owner, source)
    local name = tt:GetName()
    local lines = {}
    for i = 1, tt:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and fs:GetText()
        if t and issecret(t) then t = "<secret>" end
        lines[#lines + 1] = ("%d=%s"):format(i, tostring(t):gsub("\n", "\\n"))
    end
    local ownerName = owner and owner.GetName and owner:GetName() or tostring(owner)
    local dump = ownerName .. " | " .. table.concat(lines, " | ")
    if dump ~= lastDump then
        lastDump = dump
        Debug(("tooltip via %s, owner %s%s: %s"):format(source, ownerName,
            owner == Minimap and " (= Minimap)" or "", table.concat(lines, " | ")))
    end
end

local function Process(tt, fromShow, source)
    if busy or tt.uqDone or not ns.db then return end
    if tt.IsForbidden and tt:IsForbidden() then return end
    local owner = tt:GetOwner()
    if ns.debug then pcall(DumpTooltip, tt, owner, source or "?") end
    if not owner then return end

    busy = true
    local ok, changed = pcall(function()
        if IsMinimapTooltip(tt, owner) then
            return ns.db.minimapTooltip and EnhanceMinimap(tt)
        elseif fromShow and ns.db.enhanceBlizzardPins and IsWaypointPin(owner) then
            local g = GiverAtWaypoint()
            return g and D.AddGiverToTooltip(tt, g, { title = true }) or false
        elseif fromShow and ns.db.enhanceBlizzardPins and IsBlizzardMapQuestPin(owner) then
            Q.AddToTooltip(tt, owner.questID, { noTitle = true, skipObjectives = true })
            return true
        end
    end)
    if not ok then
        Debug("tooltip error:", changed)
        changed = false
    end
    if changed then
        tt.uqDone = true
        tt:Show() -- resize to fit the new text
    end
    busy = false
end

---------------------------------------------------------------------------
-- NPC tooltip (hovering a quest giver in the world)
---------------------------------------------------------------------------
local function NpcIDFromGUID(guid)
    if type(guid) ~= "string" or issecret(guid) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" then return nil end
    return tonumber(id)
end

-- "Quests:" section, same rule as the world map: only quests you have the
-- level for. Returns true if anything was added.
local function AddQuestSection(tt, g)
    local count = #D.ShownQuests(g, false)
    if count == 0 then return false end
    tt:AddLine(" ")
    tt:AddLine(count == 1 and L.QUEST_HEADER or L.QUESTS_HEADER, 1, 0.82, 0)
    D.AddGiverToTooltip(tt, g, {})
    return true
end

-- Quests in your log that this NPC finishes, listed like the quests they
-- offer: "[level] name" in difficulty colour, "Ready to turn in" when done.
local function AddTurnInSection(tt, npcID)
    local ends = ns.NpcEnds and ns.NpcEnds[npcID]
    if not ends then return false end
    local list = {}
    for _, id in ipairs(ends) do
        if try(C_QuestLog.GetLogIndexForQuestID, id) then list[#list + 1] = id end
    end
    if #list == 0 then return false end
    tt:AddLine(" ")
    tt:AddLine(#list == 1 and L.TURNIN_HEADER or L.TURNINS_HEADER, 1, 0.82, 0)
    for _, id in ipairs(list) do
        local level = Q.GetLevel(id)
        local title = Q.GetTitle(id) or L.QUEST_NUM:format(id)
        local c = Q.GetColor(level)
        local text = level and ("[%d] %s"):format(level, title) or title
        local ready = try(C_QuestLog.ReadyForTurnIn, id)
        if not ready then
            local info = Q.GetLogInfo(id)
            ready = info and info.isComplete
        end
        if ready then
            tt:AddDoubleLine(text, L.ST_READY, c.r, c.g, c.b, 0.25, 1, 0.25)
        else
            tt:AddLine(text, c.r, c.g, c.b)
        end
    end
    return true
end

local function EnhanceUnit(tt, data)
    local guid = data and data.guid
    if guid == nil or issecret(guid) then guid = try(UnitGUID, "mouseover") end
    local npcID = NpcIDFromGUID(guid)
    if not npcID then return end
    local g = D.GiverForNpc(npcID, "")
    if g then AddQuestSection(tt, g) end
    AddTurnInSection(tt, npcID)
end

---------------------------------------------------------------------------
-- Object tooltip (wanted posters, chests, books, ...)
-- The client gives addons no object ID, only the name on the tooltip, and
-- that only out of combat. The quest object with that name nearest to the
-- player is used.
---------------------------------------------------------------------------
local OBJECT_MAX_YARDS = 150

local function NearestGiverByName(name)
    local mapID, continent, px, py = PlayerWorldPosition()
    if not mapID then
        mapID = try(C_Map.GetBestMapForUnit, "player")
        if not mapID or issecret(mapID) then return nil end
    end
    local best, bestDist
    for _, m in ipairs(D.MapChain(mapID)) do
        for _, g in ipairs(D.GiversOnMap(m)) do
            if g.name == name then
                local dist = 0
                if continent then
                    local gc, gx, gy = D.GiverWorldPos(g)
                    dist = (gc == continent) and math.sqrt((gx - px) ^ 2 + (gy - py) ^ 2) or math.huge
                end
                if not bestDist or dist < bestDist then best, bestDist = g, dist end
            end
        end
    end
    if best and bestDist <= OBJECT_MAX_YARDS then return best end
    if best then Debug(("object '%s' found, but %.0f yd away"):format(name, bestDist)) end
end

local function EnhanceObject(tt)
    local fs = _G[tt:GetName() .. "TextLeft1"]
    local text = fs and fs:GetText()
    if not text or issecret(text) then
        Debug("object tooltip name not readable (in combat?)")
        return
    end
    local name = CleanLine(text)
    local g = NearestGiverByName(name) or D.GiverByName(name)
    if g then
        AddQuestSection(tt, g)
    else
        Debug("no quest object named", name)
    end
end

ns:OnInitialize(function()
    local tt = GameTooltip

    -- Quest list on the NPC's own tooltip.
    local unitType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and unitType then
        TooltipDataProcessor.AddTooltipPostCall(unitType, function(self, data)
            if self ~= GameTooltip or not ns.db or not ns.db.npcTooltip then return end
            if self.IsForbidden and self:IsForbidden() then return end
            local ok, err = pcall(EnhanceUnit, self, data)
            if not ok then Debug("NPC tooltip error:", err) end
        end)
    end
    local objectType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Object
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and objectType then
        TooltipDataProcessor.AddTooltipPostCall(objectType, function(self)
            if self ~= GameTooltip or not ns.db or not ns.db.npcTooltip then return end
            if self.IsForbidden and self:IsForbidden() then return end
            local ok, err = pcall(EnhanceObject, self)
            if not ok then Debug("object tooltip error:", err) end
        end)
    end

    -- Mainline tooltip data system: fires after the minimap mouseover tooltip
    -- (and every other data tooltip) is filled.
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
        local kind = Enum and Enum.TooltipDataType and Enum.TooltipDataType.MinimapMouseover
        if kind then
            TooltipDataProcessor.AddTooltipPostCall(kind, function(self)
                if self == GameTooltip then
                    self.uqMinimap = true
                    Process(self, true, "MinimapMouseover")
                end
            end)
        end
    end
    if tt.SetMinimapMouseover then
        hooksecurefunc(tt, "SetMinimapMouseover", function(self)
            self.uqMinimap = true
            Process(self, true, "SetMinimapMouseover")
        end)
    end
    -- Fallbacks for tooltips filled the old way.
    hooksecurefunc(tt, "SetText", function(self) Process(self, false, "SetText") end)
    hooksecurefunc(tt, "Show", function(self) Process(self, true, "Show") end)
    tt:HookScript("OnShow", function(self) Process(self, true, "OnShow") end)
    tt:HookScript("OnTooltipCleared", function(self)
        self.uqDone = nil
        self.uqQuestIDs = nil
        self.uqMinimap = nil
    end)

    -- Refresh an open map-pin tooltip when quest data finishes loading.
    ns:On("QUEST_DATA_LOADED", function(questID)
        if tt:IsShown() and tt.uqQuestIDs and tt.uqQuestIDs[questID] then
            local owner = tt:GetOwner()
            if owner and owner.uqPin and owner:IsMouseOver() then
                local onEnter = owner:GetScript("OnEnter")
                if onEnter then onEnter(owner) end
            end
        end
    end)
end)

---------------------------------------------------------------------------
-- /uq api : lists the level-related quest functions this client exposes
---------------------------------------------------------------------------
function ns.DumpLevelAPI()
    ns:Print(L.API_HEADER)
    local found = 0
    for _, tblName in ipairs({ "C_QuestLog", "C_QuestLine", "C_QuestInfoSystem", "C_PlayerInfo", "C_Minimap" }) do
        local t = _G[tblName]
        if type(t) == "table" then
            for k, v in pairs(t) do
                if type(v) == "function" and type(k) == "string" and (k:find("Level") or k:find("Radius")) then
                    print("  " .. tblName .. "." .. k)
                    found = found + 1
                end
            end
        end
    end
    if found == 0 then print("  " .. L.API_NONE) end
    local mapID = try(C_Map.GetBestMapForUnit, "player")
    print(("  " .. L.API_MAP):format(tostring(mapID),
        mapID and #D.GiversOnMap(mapID) or 0))
end

-- Quest items: name the quest an item belongs to. Matches the item objectives
-- of the quests in your quest log (so it also works for new Forever quests).
do
local cache -- [lowercased item name] = { {id=, current=, needed=, done=}, ... }
local unsure -- true while some logged quest has no objective data yet
local texts -- lowercased titles and objective texts of every logged quest
local function Build()
    local map = {}
    texts = {}
    unsure = false
    local num = try(C_QuestLog.GetNumQuestLogEntries) or 0
    for i = 1, num do
        local info = try(C_QuestLog.GetInfo, i)
        if type(info) == "table" and not info.isHeader and info.questID then
            if type(info.title) == "string" and not issecret(info.title) then
                texts[#texts + 1] = info.title:lower()
            end
            local objs = try(C_QuestLog.GetQuestObjectives, info.questID)
            if type(objs) ~= "table" or #objs == 0 then unsure = true end
            if type(objs) == "table" then
                for _, o in ipairs(objs) do
                    if type(o.text) == "string" and not issecret(o.text) then
                        texts[#texts + 1] = o.text:lower()
                    end
                    if type(o.text) == "string" and not issecret(o.text) and o.type ~= "monster" then
                        map[#map + 1] = { id = info.questID, text = o.text:lower(), current = o.numFulfilled,
                            needed = o.numRequired, done = o.finished }
                    end
                end
            end
        end
    end
    return map
end
local function Reset() cache = nil end

-- Objectives read "4/4 Item name" or "Item name: 4/4" depending on the client.
local function Find(name)
    cache = cache or Build()
    local lname, list = name:lower(), {}
    for _, e in ipairs(cache) do
        local n = e.text:match("^%d+%s*/%s*%d+%s+(.-)%s*$") or e.text:match("^(.-):%s*%-?%d+%s*/%s*%d+%s*$") or e.text
        if n == lname or e.text:find(lname, 1, true) then list[#list + 1] = e end
    end
    return list
end

-- Delivery quests don't name the item ("Deliver the letter to Grelin
-- Whitebeard" for "A Letter to Grelin Whitebeard"), so an item also counts as
-- needed when a longer word of its name appears in a logged quest's title or
-- objectives. Better to miss a leftover than to call a needed item deletable.
local function Mentioned(name)
    cache = cache or Build()
    for word in name:lower():gmatch("[%a\128-\255']+") do
        if #word >= 5 then
            for _, t in ipairs(texts) do
                if t:find(word, 1, true) then return true end
            end
        end
    end
    return false
end

local function ItemName(tt, data)
    local name
    if not data and tt.GetTooltipData then data = try(tt.GetTooltipData, tt) end
    if type(data) == "table" and data.id and not issecret(data.id) then
        name = try(C_Item.GetItemNameByID, data.id)
    end
    if not name and tt.GetItem then name = try(tt.GetItem, tt) end
    if not name and tt.GetName then
        local line1 = _G[(tt:GetName() or "") .. "TextLeft1"]
        local t = line1 and line1.GetText and try(line1.GetText, line1)
        if type(t) == "string" then name = t end
    end
    if type(name) ~= "string" or issecret(name) then return nil end
    return name
end

local function ItemID(tt, data)
    if not data and tt.GetTooltipData then data = try(tt.GetTooltipData, tt) end
    local id = type(data) == "table" and data.id
    if type(id) == "number" and not issecret(id) then return id end
end

local function InBag(tt)
    local owner = tt.GetOwner and try(tt.GetOwner, tt)
    if not owner then return false end
    if owner.GetBagID then return true end
    local n = owner.GetName and try(owner.GetName, owner)
    return type(n) == "string" and (n:find("Container") or n:find("Bag") or n:find("Backpack")) and true or false
end

-- A quest item you carry that no quest in your log needs (anymore).
local function IsLeftover(tt, data, name)
    if tt ~= GameTooltip or not InBag(tt) then return false end
    local id = ItemID(tt, data)
    if not id or (try(C_Item.GetItemCount, id) or 0) < 1 then return false end
    local info = { try(C_Item.GetItemInfoInstant, id) }
    local class = info[6]
    if not (Enum and Enum.ItemClass and class == Enum.ItemClass.Questitem) then return false end
    -- items that start a quest are not leftovers
    local starts = ITEM_STARTS_QUEST or "This Item Begins a Quest"
    for i = 1, tt:NumLines() do
        local line = _G["GameTooltipTextLeft" .. i]
        local text = line and line.GetText and try(line.GetText, line)
        if type(text) == "string" and not issecret(text) and text:find(starts, 1, true) then return false end
    end
    cache = cache or Build()
    if unsure or #Find(name) > 0 or Mentioned(name) then return false end
    return (try(C_QuestLog.GetNumQuestLogEntries) or 0) > 0
end

local function Enhance(tt, name, data)
    local list = Find(name)
    if #list == 0 then
        if IsLeftover(tt, data, name) then
            tt:AddLine(L.ITEM_DELETE, 1, 0.45, 0.2, true)
            tt:Show()
        end
        return
    end
    for _, e in ipairs(list) do
        local level = Q.GetLevel(e.id)
        local title = Q.GetTitle(e.id) or L.QUEST_NUM:format(e.id)
        local text = level and ("[%d] %s"):format(level, title) or title
        local c = Q.GetColor(level)
        local progress = (e.needed and e.needed > 0) and ("%d/%d"):format(e.current or 0, e.needed) or ""
        tt:AddDoubleLine(text, progress, c.r, c.g, c.b,
            e.done and 0.25 or 1, e.done and 1 or 0.82, e.done and 0.25 or 0)
    end
    tt:Show()
end

local function Run(tt, data)
    pcall(function()
        if not ns.db or not ns.db.itemQuestTooltip then return end
        if (tt.IsForbidden and tt:IsForbidden()) or tt.uqItemDone then return end
        local name = ItemName(tt, data)
        if not name then return end
        tt.uqItemDone = true
        Enhance(tt, name, data)
    end)
end

ns:OnInitialize(function()
    local itemType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and itemType then
        pcall(TooltipDataProcessor.AddTooltipPostCall, itemType, function(self, data)
            if self == GameTooltip or self == ItemRefTooltip then Run(self, data) end
        end)
    end
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt and tt.HookScript then
            tt:HookScript("OnShow", function(self) Run(self) end)
            tt:HookScript("OnTooltipCleared", function(self) self.uqItemDone = nil end)
        end
    end
    for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED" }) do
        pcall(ns.RegisterEvent, ns, ev, Reset)
    end
end)
end

-- Quest tracker: tracked quests ordered by quest level (lowest or highest first)
-- or by name. The tracker lists quests in the order they were tracked, so the
-- watches are re-added in the wanted order (same quests, same watch type).
-- Which end of the watch list the tracker draws on top is measured from the
-- screen after sorting, and the order is turned around if it came out reversed.
do
local sorting, pending, flipped
local reversed = false -- true when the tracker draws the last watched quest on top
local prepend = true   -- AddQuestWatch puts the new watch at the front of the list
local retried

local trace
local function LevelList(list)
    local out = {}
    for i, id in ipairs(list or {}) do out[i] = tostring(Q.GetLevel(id)) end
    return table.concat(out, ",")
end

local function WatchIDs()
    local n = try(C_QuestLog.GetNumQuestWatches) or 0
    local ids = {}
    for i = 1, n do
        local id = try(C_QuestLog.GetQuestIDForQuestWatchIndex, i)
        if type(id) ~= "number" or issecret(id) then return nil end
        ids[i] = id
    end
    return ids
end

-- true / false when the tracker shows the first watched quest below the last,
-- nil when that can't be measured.
local function MeasureReversed(ids)
    if not ids or #ids < 2 then return nil end
    local mod = QuestObjectiveTracker
    if not mod or not mod.GetExistingBlock then return nil end
    local b1 = try(mod.GetExistingBlock, mod, ids[1])
    local b2 = try(mod.GetExistingBlock, mod, ids[#ids])
    local t1 = b1 and try(b1.GetTop, b1)
    local t2 = b2 and try(b2.GetTop, b2)
    if type(t1) ~= "number" or type(t2) ~= "number" or issecret(t1) or issecret(t2) or t1 == t2 then return nil end
    return t1 < t2
end

local function SortWatch()
    pending = false
    local mode = ns.db and ns.db.trackerSort or "level"
    if sorting or not ns.db or mode == "default" then return end
    if InCombatLockdown and InCombatLockdown() then
        pending = true
        return
    end
    local ids = WatchIDs()
    if not ids or #ids < 2 then return end
    local n = #ids
    local shown = {} -- the order the tracker shows now, top first
    for i = 1, n do shown[i] = reversed and ids[n + 1 - i] or ids[i] end
    local pos = {}
    for i, id in ipairs(shown) do pos[id] = i end
    local kind = {}
    for _, id in ipairs(ids) do kind[id] = try(C_QuestLog.GetQuestWatchType, id) end
    local display = { unpack(shown) } -- the order you want to see
    table.sort(display, function(a, b)
        if mode == "name" then
            local na, nb = (Q.GetTitle(a) or ""):lower(), (Q.GetTitle(b) or ""):lower()
            if na ~= nb then return na < nb end
        else
            local la, lb = Q.GetLevel(a) or 0, Q.GetLevel(b) or 0
            if la ~= lb then
                if mode == "levelDown" then return la > lb end
                return la < lb
            end
        end
        return pos[a] < pos[b] -- ties: keep the order shown now
    end)
    local target = {} -- the watch list as it should be afterwards
    for i = 1, n do target[i] = reversed and display[n + 1 - i] or display[i] end
    local same = true
    for i = 1, n do if target[i] ~= ids[i] then same = false break end end
    local toAdd = target -- order in which the watches are added
    if prepend then
        toAdd = {}
        for i = 1, n do toAdd[i] = target[n + 1 - i] end
    end
    if trace then
        ns:Print(("sort: mode %s, reversed=%s, prepend=%s, same=%s"):format(mode, tostring(reversed), tostring(prepend), tostring(same)))
        print("  watch list now:    " .. LevelList(ids))
        print("  wanted list:       " .. LevelList(target))
        print("  will add in order: " .. LevelList(toAdd))
    end
    if not same then
        local super = try(C_SuperTrack.GetSuperTrackedQuestID)
        sorting = true
        for _, id in ipairs(ids) do try(C_QuestLog.RemoveQuestWatch, id) end
        for _, id in ipairs(toAdd) do try(C_QuestLog.AddQuestWatch, id, kind[id]) end
        if super and super ~= 0 and try(C_SuperTrack.GetSuperTrackedQuestID) ~= super then
            try(C_SuperTrack.SetSuperTrackedQuestID, super)
        end
        sorting = false
        local after = WatchIDs()
        if trace then print("  watch list after:  " .. LevelList(after)) end
        -- came out reversed: this client adds at the other end, turn it around once
        if after and #after == n and not retried then
            local rev = true
            for i = 1, n do if after[i] ~= target[n + 1 - i] then rev = false break end end
            if rev then
                prepend = not prepend
                retried = true
                SortWatch()
                return
            end
        end
    end
    -- check on screen which end is on top; if it is not what was assumed, turn
    -- the order around once
    C_Timer.After(1, function()
        pcall(function()
            local m = MeasureReversed(WatchIDs())
            if m ~= nil and m ~= reversed and not flipped then
                flipped = true
                reversed = m
                SortWatch()
            end
        end)
    end)
end

-- /uq sort: sort now and print the watch list in the order it was set
-- (first line = first quest in the watch list).
function ns.SortTrackerNow()
    retried = false
    trace = true
    pcall(SortWatch)
    trace = false
    C_Timer.After(1.5, function()
        local ids = WatchIDs() or {}
        ns:Print(("Tracker sort mode: %s, %d watched quests, tracker draws last watched on top: %s. Watch list, first to last:")
            :format(tostring(ns.db.trackerSort), #ids, tostring(reversed)))
        for i, id in ipairs(ids) do
            print(("  %d. [%s] %s"):format(i, tostring(Q.GetLevel(id)), tostring(Q.GetTitle(id))))
        end
    end)
end

local timer
local function Schedule()
    if sorting or timer then return end
    timer = true
    C_Timer.After(0.5, function()
        timer = nil
        flipped = false
        retried = false
        pcall(SortWatch)
    end)
end

ns:OnInitialize(function()
    for _, ev in ipairs({ "QUEST_WATCH_LIST_CHANGED", "QUEST_ACCEPTED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
        pcall(ns.RegisterEvent, ns, ev, function() if ev ~= "PLAYER_REGEN_ENABLED" or pending then Schedule() end end)
    end
    ns:On("SETTING_CHANGED", function(key) if key == "trackerSort" then Schedule() end end)
end)
end
