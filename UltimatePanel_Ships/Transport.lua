----------------------------------------------------------------------
-- UP: Ships & Zeppelins
-- The game has no API for transport schedules, so they are learned by riding: while the player
-- stands still on a boat or zeppelin, the movement of the player's position shows when the
-- transport leaves and arrives. One full round trip (staying aboard) gives the whole cycle.
-- The learned data is shared by all characters of the account.
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local T = {
    key = "transport",
    name = "UP: Ships & Zeppelins",
    order = 8,
    defaultArea = "RIGHT",
    icon = "Interface\\Icons\\INV_Misc_Spyglass_02",
    tooltipBar = true,
    tooltipSide = true,
}
ns.Transport = T

-- Routes known in advance (uiMapIDs of the two docks' zones, only IDs checked in game). Docks are stored by
-- zone name: while aboard a transport the game reports a continent as map, but the zone text is right.
local SEEDS = {
    { 1411, 1420, "Horde" },      -- Orgrimmar (Durotar) <-> Undercity (Tirisfal Glades)
}
-- Routes that exist in classic WoW but whose zone names on this client are not verified. They are shown with
-- English names (English clients only) and take the real names as soon as one of them is ridden.
local PENDING = {
    { "Durotar", "Stranglethorn Vale", "Horde" },
    { "Tirisfal Glades", "Stranglethorn Vale", "Horde" },
    { "The Barrens", "Stranglethorn Vale", "Neutral" },
    { "Wetlands", "Dustwallow Marsh", "Alliance" },
    { "Darkshore", "Teldrassil", "Alliance" },
    -- new in Forever
    { "Stormwind City", "Darkshore", "Alliance" },
    { "Tanaris", "Riverglades", "Neutral" },
    { "Mulgore", "Zephras Isle", "Horde" },
    { "Zephras Isle", "Alterac Mountains", "Alliance" },
    -- ONE ship sails a loop: Wetlands -> Hillsbrad Foothills -> Darkshore -> Wetlands -> ... (never back the
    -- other way). Every leg is a one-way route from its first zone (oneway = true) to its second.
    { "Wetlands", "Hillsbrad Foothills", "Alliance", oneway = true },
    { "Hillsbrad Foothills", "Darkshore", "Alliance", oneway = true },
    { "Darkshore", "Wetlands", "Alliance", oneway = true },
}
-- cities whose docks are in the neighbouring zone
local HUB = { [1454] = 1411, [1458] = 1420 }

local function Cfg() return ns.db and ns.db.ships end

---------------------------------------------------------------- clock (sub-second)
local clockBase
local function Now()
    return GetTime() + (clockBase or (time() - GetTime()))
end

---------------------------------------------------------------- routes
local function RouteKey(a, b)
    if a > b then a, b = b, a end
    return a .. "-" .. b, a, b
end

-- zones are stored by name already
local function ZoneName(z) return z end

local function MapName(id)
    local info = id and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
    if info and info.name then return info.name, info.mapType end
end

local hubNames
local function HubName(n)
    if not hubNames then
        hubNames = {}
        for city, zone in pairs(HUB) do
            local cn, zn = MapName(city), MapName(zone)
            if cn and zn then hubNames[cn] = zn end
        end
    end
    return hubNames[n] or n
end

local function MyFaction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if f == "Neutral" then return nil end
    return f
end

local function Visible(r)
    local mine = MyFaction()
    return (not mine) or r.faction == "Neutral" or r.faction == mine
end

-- Zones that have a ship or zeppelin dock (classic + Forever), per faction. Names are English; the
-- localized names are added from the map IDs. A zone that is not in this list never gets a route.
-- Zone names in the other client languages (English is the key). Zones missing here keep the English name.
local ZN = {
    ["Durotar"] = { deDE = "Durotar", esES = "Durotar", frFR = "Durotar", itIT = "Durotar", ptBR = "Durotar", ruRU = "Дуротар", koKR = "듀로타", zhCN = "杜隆塔尔", zhTW = "杜洛塔" },
    ["Tirisfal Glades"] = { deDE = "Tirisfal", esES = "Claros de Tirisfal", frFR = "Clairières de Tirisfal", itIT = "Radure di Tirisfal", ptBR = "Clareira de Tirisfal", ruRU = "Тирисфальские леса", koKR = "티리스팔 숲", zhCN = "提瑞斯法林地", zhTW = "提里斯法林地" },
    ["Stranglethorn Vale"] = { deDE = "Schlingendorntal", esES = "Vega de Tuercespina", frFR = "Vallée de Strangleronce", itIT = "Valle di Rovotorto", ptBR = "Selva do Espinhaço", ruRU = "Тернистая долина", koKR = "가시덤불 협곡", zhCN = "荆棘谷", zhTW = "荊棘谷" },
    ["The Barrens"] = { deDE = "Das Brachland", esES = "Los Baldíos", frFR = "Les Tarides", ruRU = "Степи", koKR = "불모의 땅", zhCN = "贫瘠之地", zhTW = "貧瘠之地" },
    ["Wetlands"] = { deDE = "Sumpfland", esES = "Los Humedales", frFR = "Les Paluns", itIT = "Paludi", ptBR = "Pantanal", ruRU = "Болотина", koKR = "습지대", zhCN = "湿地", zhTW = "濕地" },
    ["Darkshore"] = { deDE = "Dunkelküste", esES = "Costa Oscura", frFR = "Sombrivage", itIT = "Riviera Tenebrosa", ptBR = "Costa Sombria", ruRU = "Темные берега", koKR = "어둠의 해안", zhCN = "黑海岸", zhTW = "黑海岸" },
    ["Dustwallow Marsh"] = { deDE = "Marschen von Dustwallow", esES = "Marjal Revolcafango", frFR = "Marécage d'Âprefange", itIT = "Acquitrini di Polvere", ruRU = "Пылевые топи", koKR = "먼지진흙 습지대", zhCN = "尘泥沼泽", zhTW = "塵泥沼澤" },
    ["Teldrassil"] = { deDE = "Teldrassil", esES = "Teldrassil", frFR = "Teldrassil", itIT = "Teldrassil", ptBR = "Teldrassil", ruRU = "Тельдрассил", koKR = "텔드랏실", zhCN = "泰达希尔", zhTW = "泰達希爾" },
    ["Stormwind City"] = { deDE = "Sturmwind", esES = "Ventormenta", frFR = "Hurlevent", itIT = "Roccavento", ptBR = "Ventobravo", ruRU = "Штормград", koKR = "스톰윈드 시", zhCN = "暴风城", zhTW = "暴風城" },
    ["Mulgore"] = { deDE = "Mulgore", esES = "Mulgore", frFR = "Mulgore", itIT = "Mulgore", ptBR = "Mulgore", ruRU = "Мулгор", koKR = "멀고어", zhCN = "莫高雷", zhTW = "莫高雷" },
    ["Hillsbrad Foothills"] = { deDE = "Vorgebirge des Hügellands", esES = "Laderas de Trabalomas", frFR = "Contreforts de Hautebrande", itIT = "Colline di Hillsbrad", ruRU = "Предгорья Хилсбрада", koKR = "힐스브래드 구릉지", zhCN = "希尔斯布莱德丘陵", zhTW = "希爾斯布萊德丘陵" },
    ["Alterac Mountains"] = { deDE = "Alteracgebirge", esES = "Montañas de Alterac", frFR = "Montagnes d'Alterac", itIT = "Montagne di Alterac", ptBR = "Montanhas de Alterac", ruRU = "Альтеракские горы", koKR = "알터랙 산맥", zhCN = "奥特兰克山脉", zhTW = "奧特蘭克山脈" },
    ["Tanaris"] = { deDE = "Tanaris", esES = "Tanaris", frFR = "Tanaris", itIT = "Tanaris", ptBR = "Tanaris", ruRU = "Танарис", koKR = "타나리스", zhCN = "塔纳利斯", zhTW = "塔納利斯" },
    ["Dalaran"] = { deDE = "Dalaran", esES = "Dalaran", frFR = "Dalaran", itIT = "Dalaran", ptBR = "Dalaran", ruRU = "Даларан", koKR = "달라란", zhCN = "达拉然", zhTW = "達拉然" },
}
local function Loc(name)
    local loc = GetLocale and GetLocale() or "enUS"
    -- Spanish names are also used for Catalan and for any other language without a table
    local known = { deDE = 1, esES = 1, frFR = 1, itIT = 1, ptBR = 1, ruRU = 1, koKR = 1, zhCN = 1, zhTW = 1, enUS = 1, enGB = 1 }
    if loc == "esMX" or loc:sub(1, 2) == "ca" or not known[loc] then loc = "esES" end
    local z = ZN[name]
    return (z and z[loc]) or name
end

local DOCKS = {
    Alliance = { "Wetlands", "Darkshore", "Teldrassil", "Dustwallow Marsh", "Feralas", "Stormwind City",
        "Hillsbrad Foothills", "Dalaran", "Alterac Mountains" },
    Horde = { "Durotar", "Tirisfal Glades", "Mulgore" },
    Neutral = { "Stranglethorn Vale", "Northern Stranglethorn", "Cape of Stranglethorn", "The Barrens",
        "Northern Barrens", "Tanaris", "Riverglades", "The Riverglades", "Zephras Isle", "Skywall" },
}
local DOCK_IDS = {
    Alliance = { 1437, 1439, 1438, 1445, 1444, 1453, 1424, 1416 },
    Horde = { 1411, 1420, 1412 },
    Neutral = { 1434, 1413, 1446 },
}
local dockSet
local function DockOK(zone, faction)
    if not dockSet then
        dockSet = { Alliance = {}, Horde = {}, Neutral = {} }
        for f, list in pairs(DOCKS) do
            for _, n in ipairs(list) do dockSet[f][n] = true; dockSet[f][Loc(n)] = true end
        end
        for f, ids in pairs(DOCK_IDS) do
            for _, id in ipairs(ids) do
                local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
                if info and info.name then dockSet[f][info.name] = true end
            end
        end
    end
    if not zone then return false end
    if dockSet.Neutral[zone] then return true end
    if faction == "Alliance" or faction == "Horde" then return dockSet[faction][zone] or false end
    return (dockSet.Alliance[zone] or dockSet.Horde[zone]) and true or false
end

local function GetRoute(x, y, faction, create)
    local c = Cfg()
    if not c then return end
    local key, a, b = RouteKey(x, y)
    local r = c.routes[key]
    if not r and create then
        r = { a = a, b = b, faction = faction or MyFaction() or "Neutral", dep = {} }
        c.routes[key] = r
    end
    return r
end

local function Kind(r)
    return (r.faction == "Horde") and L["Zeppelin"] or L["Ship"]
end

-- "Durotar - Tirisfal Glades"; starts with `first` (the zone the player is in) when it is one of the docks
local function RouteName(r, first)
    if r.oneway then
        local o = r.oneway
        return ZoneName(o) .. " > " .. ZoneName(o == r.a and r.b or r.a)
    end
    if first and first == r.b then return ZoneName(r.b) .. " - " .. ZoneName(r.a) end
    return ZoneName(r.a) .. " - " .. ZoneName(r.b)
end

local function Trip(r, from) return from == r.a and r.tripAB or r.tripBA end
local function Stay(r, dock) return dock == r.a and r.stayA or r.stayB end

-- earliest time >= now that fits the cycle of t
local function Adv(t, P, now)
    return t + P * math.ceil((now - t) / P)
end

-- unadvanced time of a known departure from `dock`
local function BaseDep(r, dock)
    if r.dep[dock] then return r.dep[dock] end
    local other = (dock == r.a) and r.b or r.a
    if r.dep[other] then
        local tr, st = Trip(r, other), Stay(r, dock)
        if tr and st then return r.dep[other] + tr + st end
    end
end

-- seconds until the next arrival and departure at `dock` (nil when not known)
local function Times(r, dock, now)
    local P = r.P
    if not P then return end
    if r.oneway then
        -- one-way leg: the ship departs from the first zone and arrives in the second
        local o = r.oneway
        local bd, tr = r.dep[o], Trip(r, o)
        if not bd then return end
        if dock == o then return nil, Adv(bd, P, now) - now end
        if tr then return Adv(bd + tr, P, now) - now, nil end
        return
    end
    local arrIn, depIn
    local bd = BaseDep(r, dock)
    local st = Stay(r, dock)
    if bd then depIn = Adv(bd, P, now) - now end
    if bd and st then
        arrIn = Adv(bd - st, P, now) - now
    else
        local other = (dock == r.a) and r.b or r.a
        local bo, tr = r.dep[other], Trip(r, other)
        if bo and tr then arrIn = Adv(bo + tr, P, now) - now end
    end
    return arrIn, depIn
end

local function Fmt(s)
    s = math.max(0, math.floor(s + 0.5))
    if s >= 3600 then return string.format("%d:%02d:%02d", math.floor(s / 3600), math.floor(s % 3600 / 60), s % 60) end
    return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function Learned(r) return r.P and (r.dep[r.a] or r.dep[r.b]) and true or false end

-- "arrives in x, departs in y" for a dock
local function DockText(r, dock, now)
    local arrIn, depIn = Times(r, dock, now)
    if not (arrIn or depIn) then return end
    if arrIn and depIn and arrIn > depIn then
        return L["Docked - departs in %s"]:format(Fmt(depIn))
    end
    local parts = {}
    if arrIn then parts[#parts + 1] = L["Arrives in %s"]:format(Fmt(arrIn)) end
    if depIn then parts[#parts + 1] = L["Departs in %s"]:format(Fmt(depIn)) end
    return table.concat(parts, ", ")
end

---------------------------------------------------------------- current place
-- name of the zone the player is in (the dock zone for the cities Orgrimmar and Undercity)
local function Zone()
    local t = GetRealZoneText and GetRealZoneText()
    if t and t ~= "" then return HubName(t) end
    local id = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if id then
        local n, typ = MapName(HUB[id] or id)
        if n and typ ~= 0 and typ ~= 1 and typ ~= 2 then return HubName(n) end
    end
end

-- the dock zone the player is in (a dock of a route of the player's faction), or nil
local function Hub()
    local c, z = Cfg(), Zone()
    if not (c and z) then return end
    for _, r in pairs(c.routes) do
        if Visible(r) and (r.a == z or r.b == z) and DockOK(z, MyFaction()) then return z end
    end
end

local function SortedRoutes()
    local c = Cfg()
    local list = {}
    if not c then return list end
    local hub = Hub()
    if not hub then return list end   -- not in a dock zone: nothing to list
    for _, r in pairs(c.routes) do
        -- in a dock zone only the routes that leave from there are listed
        if Visible(r) and (not hub or r.a == hub or r.b == hub) then list[#list + 1] = r end
    end
    table.sort(list, function(x, y)
        local xh = hub and (x.a == hub or x.b == hub) and 0 or 1
        local yh = hub and (y.a == hub or y.b == hub) and 0 or 1
        if xh ~= yh then return xh < yh end
        return RouteName(x, hub) < RouteName(y, hub)
    end)
    return list
end

---------------------------------------------------------------- panel
function T.GetText()
    local hub = Hub()
    if hub then return ZoneName(hub) end
    -- no dock here: still show the zone the player is in
    local z = Zone()
    if z and z ~= "" then return z end
    return (MyFaction() == "Alliance") and L["Ships"] or L["Zeppelins"]
end

T.GetSideText = T.GetText

function T.Tooltip(_, tt)
    tt:AddLine("UP: Ships & Zeppelins", 1, 0.82, 0)
    local list = SortedRoutes()
    local now = Now()
    local hub = Hub()
    for _, r in ipairs(list) do
        tt:AddLine(" ")
        tt:AddLine(Kind(r) .. ": " .. RouteName(r, hub), 1, 1, 1)
        if Learned(r) then
            local docks = (hub == r.b) and { r.b, r.a } or { r.a, r.b }
            if r.oneway then docks = { r.oneway, (r.oneway == r.a) and r.b or r.a } end
            for _, dock in ipairs(docks) do
                local text = DockText(r, dock, now)
                local mark = (dock == hub) and "|cffffd100" or ""
                tt:AddDoubleLine("  " .. mark .. ZoneName(dock), text or "-", 1, 1, 1, 0.8, 0.8, 0.8)
            end
        elseif r.dep[r.a] or r.dep[r.b] then
            tt:AddLine("  " .. L["Learning: stay aboard for a full round trip"], 1, 0.6, 0.2)
        else
            tt:AddLine("  " .. L["Not learned yet: ride it to learn the schedule"], 0.6, 0.6, 0.6)
        end
    end
    if #list == 0 then
        tt:AddLine(" ")
        if hub then
            tt:AddLine(L["No routes learned yet: ride a ship or zeppelin"], 0.6, 0.6, 0.6)
        else
            tt:AddLine(L["No ship or zeppelin in this zone"], 0.6, 0.6, 0.6)
        end
    end
    if #list > 0 then
        tt:AddLine(" ")
        tt:AddLine("|cff9d9d9d" .. L["Click to report a time in chat"] .. "|r")
    end
end

---------------------------------------------------------------- learning by riding
local chain = {}
local Note   -- prints a short message (defined below)
local Adopt  -- recognises placeholder routes (defined below)

-- a new departure at a dock sharpens the cycle length: the time since the last one is a whole number of cycles
local function Refine(r, dock, t)
    local old = r.dep[dock]
    if r.P and old and t > old then
        local dt = t - old
        local k = math.floor(dt / r.P + 0.5)
        if k >= 1 and k <= 15 and math.abs(dt - k * r.P) < 0.15 * r.P then
            r.P = dt / k
            r.Papprox = nil
        end
    end
end

local function Learn(keep)
    local c = Cfg()
    if not c or #chain < 2 then if not keep then chain = {} end; return end
    local touched = {}
    local route
    for i, ev in ipairs(chain) do
        local nxt = chain[i + 1]
        if ev.type == "dep" and nxt and nxt.type == "arr" and ev.zone and nxt.zone and ev.zone ~= nxt.zone
           and DockOK(ev.zone) and DockOK(nxt.zone) then
            local trip = nxt.t - ev.t
            Adopt(ev.zone, nxt.zone)
            route = GetRoute(ev.zone, nxt.zone, nil, true)
            route.ph = nil
            route.net = nil
            if trip >= 30 and trip <= 1500 then
                if ev.zone == route.a then route.tripAB = trip else route.tripBA = trip end
                Refine(route, ev.zone, ev.t)
                route.dep[ev.zone] = ev.t
                touched[route] = true
                ZoneName(route.a); ZoneName(route.b)
            else
                route = nil
            end
        elseif ev.type == "arr" and nxt and nxt.type == "dep" and route and nxt.t - ev.t >= 3 and nxt.t - ev.t <= 900 then
            if ev.zone == route.a then route.stayA = nxt.t - ev.t else route.stayB = nxt.t - ev.t end
        end
        -- dep, arr, dep, arr, dep : one full cycle
        local f = chain[i + 4]
        if ev.type == "dep" and f and f.type == "dep" and f.zone == ev.zone then
            local P = f.t - ev.t
            local r = GetRoute(ev.zone, chain[i + 1].zone, nil, false)
            if r and P >= 60 and P <= 7200 then
                local isNew = (r.P ~= P)
                r.P = P
                r.Papprox = nil
                r.net = nil
                r.dep[ev.zone] = f.t
                if isNew then Note(L["Schedule learned"] .. ": " .. Kind(r) .. " " .. RouteName(r)) end
            end
        end
    end
    -- one ship sailing a loop of three docks (every leg is a one-way route): dep, arr, dep, arr, dep, arr
    -- (and the next departure from the first dock gives the exact cycle)
    for i, ev in ipairs(chain) do
        local e = { chain[i], chain[i + 1], chain[i + 2], chain[i + 3], chain[i + 4], chain[i + 5] }
        if ev.type == "dep" and e[6] and e[1].type == "dep" and e[2].type == "arr" and e[3].type == "dep"
           and e[4].type == "arr" and e[5].type == "dep" and e[6].type == "arr"
           and e[1].zone and e[2].zone and e[4].zone and e[1].zone ~= e[2].zone and e[2].zone ~= e[4].zone
           and e[1].zone ~= e[4].zone and e[3].zone == e[2].zone and e[5].zone == e[4].zone and e[6].zone == e[1].zone then
            local legs = { GetRoute(e[1].zone, e[2].zone), GetRoute(e[2].zone, e[4].zone), GetRoute(e[4].zone, e[1].zone) }
            local origin = { e[1].zone, e[2].zone, e[4].zone }
            local depT = { e[1].t, e[3].t, e[5].t }
            local ok = true
            for k = 1, 3 do
                if not (legs[k] and legs[k].oneway == origin[k] and Trip(legs[k], origin[k])) then ok = false end
            end
            if ok then
                local trips = Trip(legs[1], origin[1]) + Trip(legs[2], origin[2]) + Trip(legs[3], origin[3])
                local s2, s3 = e[3].t - e[2].t, e[5].t - e[4].t
                local P, approx
                local again = chain[i + 6]
                if again and again.type == "dep" and again.zone == e[1].zone and again.t - e[1].t >= 90 and again.t - e[1].t <= 7200 then
                    P = again.t - e[1].t
                else
                    -- the waiting time at the first dock is assumed to be the average of the other two
                    P = trips + s2 + s3 + (s2 + s3) / 2
                    approx = true
                end
                for k = 1, 3 do
                    local r = legs[k]
                    if not approx or not r.P then
                        local isNew = (r.P ~= P)
                        r.P, r.Papprox = P, approx
                        r.net = nil
                        r.dep[origin[k]] = depT[k]
                        if isNew and k == 1 then Note(L["Schedule learned"] .. ": " .. Kind(r) .. " " .. RouteName(r)) end
                    end
                end
            end
        end
    end
    -- one round trip without the following departure: the waiting time at the second dock is assumed to be
    -- the same as at the first one (sharpened by the next departure that is seen)
    for r in pairs(touched) do
        if not r.oneway and not r.P and r.tripAB and r.tripBA and (r.stayA or r.stayB) then
            r.P = r.tripAB + r.tripBA + (r.stayA or r.stayB) + (r.stayB or r.stayA)
            r.Papprox = true
            Note(L["Schedule learned"] .. ": " .. Kind(r) .. " " .. RouteName(r))
        end
    end
    if not keep then chain = {} end
    if ns.ready then ns.Refresh() end
end

-- state machine: IDLE -> RIDING -> DOCKED -> RIDING ... (ends when the player leaves the transport)
local state, moveCount, stillCount, selfAcc = "IDLE", 0, 0, 0
local runStart, lastMoveT, lastStillZone, dockZone, dockedSince
local prevX, prevY, prevInst

-- returns the world position (yards) and the map position (scaled to yards), whichever the game gives
local MOVE_BINDS = { "MOVEFORWARD", "MOVEBACKWARD", "STRAFELEFT", "STRAFERIGHT", "JUMP", "TOGGLEAUTORUN" }
local function SelfSpeed()
    local sp = GetUnitSpeed and GetUnitSpeed("player")
    if type(sp) == "number" and not (issecretvalue and issecretvalue(sp)) then return sp, false end
    -- speed is a secret value for tainted code: fall back to key state
    if IsKeyDown then
        for _, b in ipairs(MOVE_BINDS) do
            local k1, k2 = GetBindingKey(b)
            if (k1 and IsKeyDown(k1)) or (k2 and IsKeyDown(k2)) then return 7, true end
        end
    end
    return 0, true
end

local function Sample()
    local wx, wy, inst
    if UnitPosition then
        local y, x, _, i = UnitPosition("player")
        if x and not (issecretvalue and (issecretvalue(x) or issecretvalue(y))) then wx, wy, inst = x, y, i end
    end
    local mx, my, map
    local id = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if id and C_Map.GetPlayerMapPosition then
        local pos = C_Map.GetPlayerMapPosition(id, "player")
        if pos then
            local px, py = pos:GetXY()
            if px and py and not (issecretvalue and (issecretvalue(px) or issecretvalue(py))) then mx, my, map = px * 5000, py * 3300, id end
        end
    end
    return wx, wy, inst, mx, my, map
end

local function IgnoredRaw()
    if UnitOnTaxi and UnitOnTaxi("player") then return true end
    if IsFalling and IsFalling() then return true end
    if IsFlying and IsFlying() then return true end
    if IsMounted and IsMounted() then return true end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
    if IsInInstance and IsInInstance() then return true end
    return false
end

local function Ignored()
    local ok, r = pcall(IgnoredRaw)
    return ok and r or false
end

local function EndChain()
    if state ~= "IDLE" then Learn() end
    state, moveCount, stillCount, selfAcc = "IDLE", 0, 0, 0
end

local logOn = false
local function Log(msg) if logOn then print("|cff33ccffUP ship:|r " .. msg) end end
-- progress messages are only shown in log mode (/up ship log)
Note = function(msg) if logOn then print("|cffffd100UP|r " .. msg) end end

local prevMX, prevMY, prevMap, logAcc = nil, nil, nil, 0
local rateEMA, lastZoneSeen = 0, nil
local function Tick(dt)
    local x, y, inst, mx, my, map = Sample()
    if (not x and not mx) or Ignored() then prevX, prevMX = nil, nil; return end
    local now = Now()
    local speed, speedSecret = SelfSpeed()
    -- distance moved since the last tick (world position and map position, the larger one counts)
    local d, dm = 0, 0
    if x and prevX and prevInst == inst then d = math.sqrt((x - prevX) ^ 2 + (y - prevY) ^ 2) end
    if mx and prevMX and prevMap == map then dm = math.sqrt((mx - prevMX) ^ 2 + (my - prevMY) ^ 2) end
    local rate = math.max(d, dm) / dt
    -- smoothed, so that small jitters at the dock do not look like movement and steps do not look like stops
    if rate < 80 then rateEMA = rateEMA * 0.6 + rate * 0.4 end
    local boatMoving = (speed < 0.5) and (rateEMA > 1.5) and (rate < 80)
    local zoneNow = Zone()
    if zoneNow then lastZoneSeen = zoneNow end
    prevX, prevY, prevInst = x, y, inst
    prevMX, prevMY, prevMap = mx, my, map
    if logOn then
        logAcc = logAcc + dt
        if logAcc >= 1 then
            logAcc = 0
            Log(string.format("state=%s speed=%.1f world=%.1f/s map=%.1f/s moving=%s zone=%s sub=%s", state, speed, d / dt, dm / dt, tostring(boatMoving), tostring(zoneNow), tostring(GetSubZoneText and GetSubZoneText())))
        end
    end
    local still = (speed < 0.5) and not boatMoving

    if state == "IDLE" then
        if still and zoneNow then lastStillZone = zoneNow end
        if boatMoving then
            moveCount = moveCount + 1
            if moveCount == 1 then runStart = now - dt end
            if moveCount >= 5 and lastStillZone then
                chain = { { type = "dep", zone = lastStillZone, t = runStart } }
                Note(L["Departure"] .. ": " .. ZoneName(lastStillZone))
                state, stillCount, lastMoveT = "RIDING", 0, now
            end
        else
            moveCount = 0
        end
    elseif state == "RIDING" then
        if boatMoving then
            lastMoveT, stillCount = now, 0
        elseif still then
            stillCount = stillCount + 1
            if stillCount >= 8 then
                local z = zoneNow or lastZoneSeen
                if z then
                    chain[#chain + 1] = { type = "arr", zone = z, t = lastMoveT }
                    Note(L["Arrival"] .. ": " .. ZoneName(z))
                    Learn(true)
                    state, dockZone, dockedSince, selfAcc, moveCount = "DOCKED", z, now, 0, 0
                else
                    EndChain()
                end
            end
        end
        if state == "RIDING" and now - (chain[#chain].t or now) > 1800 then EndChain() end
    elseif state == "DOCKED" then
        if boatMoving then
            moveCount = moveCount + 1
            if moveCount == 1 then runStart = now - dt end
            if moveCount >= 5 then
                chain[#chain + 1] = { type = "dep", zone = dockZone, t = runStart }
                Note(L["Departure"] .. ": " .. ZoneName(dockZone))
                Learn(true)
                state, stillCount, lastMoveT = "RIDING", 0, now
            end
        else
            moveCount = 0
            if speed > 0 then
                selfAcc = selfAcc + dt
                if selfAcc > 6 then EndChain() end
            end
        end
        if state == "DOCKED" and now - dockedSince > 600 then EndChain() end
    end
end

ns.RegisterEvent("PLAYER_LOGOUT", function() EndChain() end)

---------------------------------------------------------------- reporting in chat
local pop, popCatcher
local selected

local function HidePop()
    if pop then pop:Hide() end
    if popCatcher then popCatcher:Hide() end
end

local function Report(channel)
    local list = SortedRoutes()
    local r = selected and Cfg().routes[selected]
    if not r or not Visible(r) then r = list[1] end
    if not r then return end
    if not Learned(r) then
        print("|cffffd100UP|r " .. L["Not learned yet: ride it to learn the schedule"])
        return
    end
    local hub = Hub()
    local dock = (hub == r.a or hub == r.b) and hub or r.a
    local text = DockText(r, dock, Now())
    if not text then return end
    local msg = Kind(r) .. " " .. RouteName(r, dock) .. ": " .. text
    if channel == "PARTY" and not (IsInGroup and IsInGroup()) then
        print("|cffffd100UP|r " .. L["You are not in a party."]); return
    end
    if channel == "RAID" and not (IsInRaid and IsInRaid()) then
        print("|cffffd100UP|r " .. L["You are not in a raid."]); return
    end
    if channel == "GUILD" and not (IsInGuild and IsInGuild()) then
        print("|cffffd100UP|r " .. L["You are not in a guild."]); return
    end
    if channel == "SAY" then
        -- addons may not send /say in the open world: put the text in the chat box instead
        if ChatFrame_OpenChat then ChatFrame_OpenChat("/s " .. msg) else print("|cffffd100UP|r " .. msg) end
        return
    end
    if channel == "GENERAL" then
        -- General is channel 1 (/1)
        -- addons may not send to channels in this game version: the player just presses Enter
        if ChatFrame_OpenChat then
            ChatFrame_OpenChat("/1 " .. msg)
        else
            print("|cffffd100UP|r " .. msg)
        end
        return
    end
    SendChatMessage(msg, channel)
end

local routeRows = {}
local function UpdatePop()
    local list = SortedRoutes()
    if not selected or not Cfg().routes[selected] or not Visible(Cfg().routes[selected]) then
        selected = list[1] and RouteKey(list[1].a, list[1].b)
    end
    for i, r in ipairs(list) do
        local row = routeRows[i]
        if not row then
            row = CreateFrame("Button", nil, pop)
            row:SetHeight(20)
            row:SetPoint("TOPLEFT", 8, -26 - (i - 1) * 20)
            row:SetPoint("TOPRIGHT", -8, -26 - (i - 1) * 20)
            row.sel = row:CreateTexture(nil, "BACKGROUND")
            row.sel:SetAllPoints()
            row.sel:SetColorTexture(1, 0.82, 0, 0.25)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", 4, 0)
            row.text:SetPoint("RIGHT", -4, 0)
            row.text:SetJustifyH("LEFT")
            row.text:SetWordWrap(false)
            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.12)
            row:SetScript("OnClick", function(self) selected = self.key; UpdatePop() end)
            routeRows[i] = row
        end
        local key = RouteKey(r.a, r.b)
        row.key = key
        local txt = Kind(r) .. ": " .. RouteName(r, Hub())
        row.text:SetText(Learned(r) and txt or ("|cff888888" .. txt .. "|r"))
        row.sel:SetShown(key == selected)
        row:Show()
    end
    for i = #list + 1, #routeRows do routeRows[i]:Hide() end
    local h = 26 + #list * 20 + 8 + 16 + 26 + 8
    pop:SetHeight(h)
    pop.sendLabel:ClearAllPoints()
    pop.sendLabel:SetPoint("TOPLEFT", 10, -(26 + #list * 20 + 8))
    pop.routeLabel:SetText(L["Report route:"])
    pop.sendLabel:SetText(L["Send to:"])
    -- the buttons grow with their text (other languages are longer) and the window grows with the buttons
    local x = 8
    for _, b in ipairs(pop.chan) do
        b.text:SetText(L[b.label])
        b:SetWidth(math.max(48, math.ceil(b.text:GetStringWidth()) + 16))
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, -(26 + #list * 20 + 8 + 16))
        x = x + b:GetWidth() + 2
    end
    pop:SetWidth(math.max(308, x + 6))
end

local function ShowPop(anchor)
    if not pop then
        popCatcher = CreateFrame("Button", nil, UIParent)
        popCatcher:SetAllPoints(UIParent)
        popCatcher:SetFrameStrata("FULLSCREEN")
        popCatcher:SetScript("OnClick", HidePop)
        popCatcher:Hide()

        pop = ns.NewFrame("UltimatePanelTransportMenu", UIParent)
        pop:SetFrameStrata("FULLSCREEN_DIALOG")
        pop:SetClampedToScreen(true)   -- never leave the screen
        pop:SetWidth(340)
        ns.Skin(pop, "flat")
        pop.routeLabel = pop:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        pop.routeLabel:SetPoint("TOPLEFT", 10, -8)
        pop.sendLabel = pop:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        pop.chan = {}
        for i, o in ipairs({ { "SAY", "Say" }, { "PARTY", "Party" }, { "RAID", "Raid" }, { "GUILD", "Guild" }, { "GENERAL", "General" } }) do
            local b = CreateFrame("Button", nil, pop)
            b:SetSize(64, 22)
            b.label = o[2]
            b.bg = b:CreateTexture(nil, "BACKGROUND")
            b.bg:SetAllPoints()
            b.bg:SetColorTexture(1, 1, 1, 0.1)
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.2)
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.text:SetPoint("CENTER")
            b:SetScript("OnClick", function() HidePop(); Report(o[1]) end)
            pop.chan[i] = b
        end
    end
    UpdatePop()
    pop:ClearAllPoints()
    local _, cy = anchor:GetCenter()
    if cy and cy < UIParent:GetHeight() / 2 then
        pop:SetPoint("BOTTOM", anchor, "TOP", 0, 4)
    else
        pop:SetPoint("TOP", anchor, "BOTTOM", 0, -4)
    end
    popCatcher:Show()
    pop:Show()
end

function T.OnClick()
    if pop and pop:IsShown() then HidePop() return end
    if #SortedRoutes() == 0 then return end   -- no ship or zeppelin in this zone: nothing to report
    if T.button then ShowPop(T.button) end
end

---------------------------------------------------------------- settings / init
function T.BuildSettings()
    local c = Cfg()
    return {
        { kind = "check", text = L["Share learned schedules with nearby players using this addon"],
          checked = not (c and c.share == false),
          func = function() if c then c.share = (c.share == false) and true or false end end },
        { kind = "button", text = "|cffff8800" .. L["Reset learned routes"] .. "|r", closeMenu = true,
          func = function()
              ns.Confirm(L["Forget all learned ship and zeppelin schedules?\nYou have to ride them again."], function()
                  local c = Cfg()
                  if c then c.routes = {} end
                  T.Seed()
                  ns.Refresh()
              end)
          end },
    }
end

local function IsLearned(r) return r.P or r.tripAB or r.tripBA or (r.dep and next(r.dep)) end

function T.Seed()
    local c = Cfg()
    if not c then return end
    c.alias = c.alias or {}
    for _, sd in ipairs(SEEDS) do
        local x, y = MapName(sd[1]), MapName(sd[2])
        if x and y then GetRoute(x, y, sd[3], true) end
    end
    for _, p in ipairs(PENDING) do
        local k1, k2 = Loc(p[1]), Loc(p[2])
        local a1, a2 = c.alias[k1], c.alias[k2]
        if a1 and not DockOK(a1) then c.alias[k1], a1 = nil, nil end
        if a2 and not DockOK(a2) then c.alias[k2], a2 = nil, nil end
        local x, y = a1 or k1, a2 or k2
        local r = GetRoute(x, y, p[3], true)
        if p.oneway then
            -- a leg of a one-way loop: data learned while this was thought to be a two-way route is dropped
            if r.oneway ~= x then
                r.P, r.Papprox, r.tripAB, r.tripBA, r.stayA, r.stayB, r.net = nil, nil, nil, nil, nil, nil, nil
                r.dep = {}
                r.oneway = x
            end
        end
        if not IsLearned(r) then r.ph = true; r.faction = p[3] end
    end
end

-- A ride between two zones that is not a known route: if it fits a placeholder (one end matches), the other
-- end of the placeholder is the real name of the zone the game uses, e.g. "Stranglethorn Vale" -> "Northern Stranglethorn".
Adopt = function(x, y)
    local c = Cfg()
    if not c or GetRoute(x, y, nil, false) then return end
    for key, r in pairs(c.routes) do
        if r.ph and not IsLearned(r) then
            local old, new
            if r.a == x then old, new = r.b, y
            elseif r.b == x then old, new = r.a, y
            elseif r.a == y then old, new = r.b, x
            elseif r.b == y then old, new = r.a, x end
            if old and old ~= new then
                c.alias[old] = new
                for k, q in pairs(c.routes) do
                    if q.ph and not IsLearned(q) then c.routes[k] = nil end
                end
                T.Seed()
                return
            end
        end
    end
end

function T.OnInit()
    ns.db.ships = ns.db.ships or {}
    ns.db.ships.routes = ns.db.ships.routes or {}
    ns.db.ships.names = ns.db.ships.names or {}
    if ns.db.ships.v ~= 2 then
        -- older versions stored map IDs (and continents): start again with zone names
        ns.db.ships.routes = {}
        ns.db.ships.v = 2
    end
    -- a placeholder renamed to a zone without a dock (a false ride) is forgotten
    local alias = ns.db.ships.alias
    if alias then
        for k, v in pairs(alias) do
            if not DockOK(v) then alias[k] = nil end
        end
    end
    -- remove routes from older versions that were only placeholders and never learned
    local keep = {}
    for _, sd in ipairs(SEEDS) do
        local x, y = MapName(sd[1]), MapName(sd[2])
        if x and y then keep[(RouteKey(x, y))] = true end
    end
    for key, r in pairs(ns.db.ships.routes) do
        local learned = r.P or r.tripAB or r.tripBA or (r.dep and next(r.dep))
        if not learned and not keep[key] and not r.ph then ns.db.ships.routes[key] = nil end
        -- a route that touches a zone without any dock was learned by mistake
        if not (DockOK(r.a, r.faction) and DockOK(r.b, r.faction)) then ns.db.ships.routes[key] = nil end
    end
    T.Seed()
end

-- /up ship : shows the state of the learning
function T.Debug(arg)
    if arg == "log" then logOn = not logOn; print("|cff33ccffUP ship:|r log " .. (logOn and "on" or "off")); return end
    local function say(s) print("|cff33ccffUP ship:|r " .. s) end
    say("state=" .. state .. " zone=" .. tostring(Zone()) .. " hub=" .. tostring(Hub()) .. " chain=" .. #chain)
    for _, r in ipairs(SortedRoutes()) do
        say(RouteName(r) .. " [" .. r.faction .. "] P=" .. tostring(r.P) .. " tripAB=" .. tostring(r.tripAB) ..
            " tripBA=" .. tostring(r.tripBA) .. " stayA=" .. tostring(r.stayA) .. " stayB=" .. tostring(r.stayB))
    end
end

-- tracker + panel refresh
local acc, accText, calibrated, lastSec = 0, 0, false, nil
local lastText
local frame = CreateFrame("Frame")
frame:SetScript("OnUpdate", function(_, elapsed)
    if not calibrated then
        -- the moment the second counter changes gives the exact offset between time() and GetTime()
        local s = time()
        if lastSec and s ~= lastSec then clockBase = s - GetTime(); calibrated = true end
        lastSec = s
    end
    if not ns.ready then return end
    acc = acc + elapsed
    if acc >= 0.2 then
        local dt = acc
        acc = 0
        if Cfg() then
            local ok, err = pcall(Tick, dt)
            if not ok and not T.errShown then
                T.errShown = true
                print("|cffffd100UP|r transport tracker: " .. tostring(err))
            end
        end
    end
    accText = accText + elapsed
    if accText >= 1 then
        accText = 0
        if ns.IsFeatureShown(T) then
            local text = T.GetText()
            if text ~= lastText then lastText = text; ns.Refresh() end
        end
    end
end)

---------------------------------------------------------------- sharing with other players
-- Learned schedules are exchanged through hidden addon messages (nobody sees them in chat): a player at a
-- dock or aboard a transport sends one learned route every few seconds to everybody nearby (yell range)
-- and to the group. Received routes are checked and only used for routes you have not ridden yourself.
local PREFIX = "UPShips"
local FACLETTER = { Horde = "H", Alliance = "A", Neutral = "N" }
local LETTERFAC = { H = "Horde", A = "Alliance", N = "Neutral" }
local SEND_EVERY = 8        -- seconds between two messages
local sendIndex = 0
local seen = {}             -- rate limit per sender

pcall(function() if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end end)

-- times are exchanged in server time, so that differently set computer clocks do not matter
-- Zone names are sent in English, so players with a client in another language understand each other.
-- A zone without a known translation is sent under its own name (it then only matches the same language).
local ID_NAMES = {
    [1437] = "Wetlands", [1439] = "Darkshore", [1438] = "Teldrassil", [1445] = "Dustwallow Marsh",
    [1444] = "Feralas", [1453] = "Stormwind City", [1424] = "Hillsbrad Foothills", [1416] = "Alterac Mountains",
    [1411] = "Durotar", [1420] = "Tirisfal Glades", [1412] = "Mulgore",
    [1434] = "Stranglethorn Vale", [1413] = "The Barrens", [1446] = "Tanaris",
}
local toEnglish, toLocal
local function BuildNames()
    toEnglish, toLocal = {}, {}
    for eng, tr in pairs(ZN) do
        toEnglish[eng] = eng
        for _, v in pairs(tr) do toEnglish[v] = eng end
    end
    for id, eng in pairs(ID_NAMES) do
        local n = MapName(id)
        if n then toEnglish[n] = eng; toLocal[eng] = n end
    end
end
local function CanonName(name)
    if not toEnglish then BuildNames() end
    return toEnglish[name] or name
end
local function LocalName(canon)
    if not toLocal then BuildNames() end
    return toLocal[canon] or Loc(canon)
end

local function ClockOffset() return (GetServerTime and GetServerTime() or time()) - time() end

local function Num(v, lo, hi)
    v = tonumber(v)
    if v and v >= lo and v <= hi and v == v then return v end
end
local function Opt(v, lo, hi)
    if v == nil or v == "" or v == "-" then return nil, true end
    local n = Num(v, lo, hi)
    return n, n ~= nil
end
local function Out(v, fmt) return v and string.format(fmt or "%.1f", v) or "-" end

local function Encode(r, off)
    if r.oneway then return end   -- one-way loops are not shared
    if not (Learned(r) and not r.ph) then return end
    local letter = FACLETTER[r.faction or "Neutral"]
    if not letter then return end
    local dA, dB = r.dep[r.a], r.dep[r.b]
    local msg = table.concat({
        "R", "1", letter, CanonName(r.a), CanonName(r.b), Out(r.P), Out(r.tripAB), Out(r.tripBA), Out(r.stayA), Out(r.stayB),
        Out(dA and dA + off, "%.1f"), Out(dB and dB + off, "%.1f"), r.Papprox and "1" or "0",
    }, ";")
    if #msg <= 250 then return msg end
end

local function RouteList()
    local c, list = Cfg(), {}
    local me = MyFaction()
    if not c then return list end
    for key, r in pairs(c.routes) do
        if not r.ph and not r.oneway and Learned(r) and (r.faction == "Neutral" or r.faction == me) then list[#list + 1] = key end
    end
    table.sort(list)
    return list
end

local function Broadcast()
    local c = Cfg()
    if not c or c.share == false then return end
    -- only where schedules matter: at a dock or aboard a transport
    local z = Zone()
    if not ((z and DockOK(z)) or state ~= "IDLE") then return end
    local list = RouteList()
    if #list == 0 then return end
    sendIndex = sendIndex % #list + 1
    local r = c.routes[list[sendIndex]]
    local msg = r and Encode(r, ClockOffset())
    if not msg then return end
    local function send(channel)
        pcall(function() C_ChatInfo.SendAddonMessage(PREFIX, msg, channel) end)
    end
    send("YELL")
    if IsInRaid and IsInRaid() then send("RAID") elseif IsInGroup and IsInGroup() then send("PARTY") end
end

local function Receive(text, sender)
    local c = Cfg()
    if not c or c.share == false or type(text) ~= "string" then return end
    local f = { strsplit(";", text) }
    if #f ~= 13 or f[1] ~= "R" or f[2] ~= "1" then return end
    local fac = LETTERFAC[f[3]]
    if not fac or not (fac == "Neutral" or fac == MyFaction()) then return end
    local ca, cb = f[4], f[5]
    if type(ca) ~= "string" or type(cb) ~= "string" or #ca < 2 or #ca > 40 or #cb < 2 or #cb > 40 or ca == cb then return end
    if ca:find("[%c|]") or cb:find("[%c|]") then return end
    local a, b = LocalName(ca), LocalName(cb)      -- the names in your own language
    if not a or not b or a == b then return end
    if not (DockOK(a, fac) and DockOK(b, fac)) then return end
    local P = Num(f[6], 60, 7200)
    local tAB, ok1 = Opt(f[7], 30, 1500)
    local tBA, ok2 = Opt(f[8], 30, 1500)
    local sA, ok3 = Opt(f[9], 3, 900)
    local sB, ok4 = Opt(f[10], 3, 900)
    local off = ClockOffset()
    local nowS = time()
    local dA, ok5 = Opt(f[11], nowS + off - 30 * 86400, nowS + off + 120)
    local dB, ok6 = Opt(f[12], nowS + off - 30 * 86400, nowS + off + 120)
    if not (P and ok1 and ok2 and ok3 and ok4 and ok5 and ok6 and (dA or dB)) then return end
    if dA then dA = dA - off end
    if dB then dB = dB - off end

    local r = GetRoute(a, b, fac, false)
    if r and r.oneway then return end                             -- a leg of a one-way loop: not shared
    local mine = r and Learned(r)
    if mine and not r.net then return end                         -- what you rode yourself wins
    local newest = math.max(dA or 0, dB or 0)
    local cur = r and math.max(r.dep[r.a] or 0, r.dep[r.b] or 0) or 0
    if mine and newest <= cur + 1 then return end                 -- nothing newer than what is known
    r = r or GetRoute(a, b, fac, true)
    local isNew = not mine
    r.ph, r.net, r.faction = nil, true, fac
    r.P, r.Papprox = P, (f[13] == "1") or nil
    -- the values belong to the docks in the order of the message (a, b); your route may order them the other way
    if r.a == a then
        r.tripAB, r.tripBA, r.stayA, r.stayB = tAB, tBA, sA, sB
    else
        r.tripAB, r.tripBA, r.stayA, r.stayB = tBA, tAB, sB, sA
    end
    r.dep = {}
    r.dep[a], r.dep[b] = dA, dB
    if isNew then
        print("|cffffd100UP|r " .. L["Schedule received"] .. ": " .. Kind(r) .. " " .. RouteName(r))
    end
    if ns.ready then ns.Refresh() end
end

ns.RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, text, _, sender)
    if prefix ~= PREFIX then return end
    pcall(function()
        local c = Cfg()
        if not c or c.share == false then return end            -- sharing switched off: ignore everything
        if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
        if type(text) ~= "string" or type(sender) ~= "string" then return end
        local me = UnitName and UnitName("player")
        local who = Ambiguate and Ambiguate(sender, "none") or sender
        if who == me then return end
        -- at most 20 messages a minute per sender
        local now = GetTime()
        local s = seen[who]
        if not s or now - s.t > 60 then s = { t = now, n = 0 }; seen[who] = s end
        s.n = s.n + 1
        if s.n > 20 then return end
        Receive(text, who)
    end)
end)

local shareAcc = 0
local shareFrame = CreateFrame("Frame")
shareFrame:SetScript("OnUpdate", function(_, elapsed)
    shareAcc = shareAcc + elapsed
    if shareAcc < SEND_EVERY then return end
    shareAcc = 0
    pcall(function()
        local c = Cfg()
        if not c or c.share == false then return end            -- sharing switched off: send nothing
        if ns.ready and ns.IsFeatureShown(T) then Broadcast() end
    end)
end)

ns.RegisterFeature(T)
