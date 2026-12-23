-- Ultimate Quest - World map
-- Shows a quest icon for every quest giver on the open map that has a quest
-- for you inside your level range:
--   yellow !  quests you can take now
--   grey !    only low-level quests (little or no XP)
--   blue ?    only repeatable quests
-- Quests above your level are not shown.
--
-- Pins are plain frames on the map canvas, placed from our own OnUpdate.
-- Registering a map data provider makes the map call addon code while it
-- hides, which taints Blizzard's map code on the Forever client.

local _, ns = ...
local L = ns.L
local D = ns.DB
local try = ns.try

local ICON = "Interface\\GossipFrame\\AvailableQuestIcon"
-- Blue "?" for repeatable quests: the game's atlas if it has it, else the
-- classic gossip texture.
local REPEAT_ATLAS = "QuestRepeatableTurnin"
local REPEAT_TEXTURE = "Interface\\GossipFrame\\DailyActiveQuestIcon"

local function HasAtlas(name)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- True when every quest the giver shows you is repeatable.
local function OnlyRepeatable(giver)
    local shown = D.ShownQuests(giver, false)
    if #shown == 0 then return false end
    for _, e in ipairs(shown) do
        if not D.IsRepeatable(e.id) then return false end
    end
    return true
end
local PIN_SIZE = 18

local frames = {}
local placed = 0
local shownMap, shownVersion, shownScale
local dirty = true

---------------------------------------------------------------------------
-- Pin frames
---------------------------------------------------------------------------
local PinMixin = {}

function PinMixin:Setup(giver)
    self.giver = giver
    local icon = self.Icon
    -- A texture set after an atlas can stay hidden, so clear the atlas first.
    if icon.SetAtlas then pcall(icon.SetAtlas, icon, nil) end
    icon:SetTexCoord(0, 1, 0, 1)
    if OnlyRepeatable(giver) then
        if HasAtlas(REPEAT_ATLAS) then
            icon:SetAtlas(REPEAT_ATLAS)
        else
            icon:SetTexture(REPEAT_TEXTURE)
        end
        icon:SetDesaturated(false)
        icon:SetVertexColor(1, 1, 1)
    elseif giver.hasAvailable then
        icon:SetTexture(ICON)
        icon:SetDesaturated(false)
        icon:SetVertexColor(1, 1, 1)
    else
        icon:SetTexture(ICON)
        icon:SetDesaturated(true)
        icon:SetVertexColor(0.75, 0.75, 0.75)
    end

    self:SetPosition(giver.x, giver.y)
    self:Show()
end

local function OnEnter(self)
    if not self.giver then return end
    local tt = GameTooltip
    tt:SetOwner(self, "ANCHOR_RIGHT")
    tt.uqDone = true
    -- Same block as the minimap tooltip.
    D.AddGiverToTooltip(tt, self.giver, { header = true })
    tt:AddLine(" ")
    tt:AddLine(L.MAP_CLICK_WAYPOINT, 0.6, 0.6, 0.6)
    tt:Show()
end

local function OnLeave()
    GameTooltip:Hide()
end

local function OnMouseUp(self, button)
    local g = self.giver
    if button ~= "LeftButton" or not g then return end
    if C_Map.CanSetUserWaypointOnMap and not try(C_Map.CanSetUserWaypointOnMap, g.mapID) then
        ns:Print(L.NO_WAYPOINT)
        return
    end
    local point = UiMapPoint and UiMapPoint.CreateFromCoordinates(g.mapID, g.x, g.y)
    if point then
        try(C_Map.SetUserWaypoint, point)
        if C_SuperTrack then try(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
        ns:Print(L.WAYPOINT_SET:format(g.name))
    end
end

local function CreatePin()
    local canvas = WorldMapFrame:GetCanvas()
    -- A Frame, not a Button: buttons on the canvas become gamepad focus targets.
    local f = CreateFrame("Frame", nil, canvas)
    f:SetSize(PIN_SIZE, PIN_SIZE)
    f.uqPin = true

    f.Icon = f:CreateTexture(nil, "ARTWORK")
    f.Icon:SetAllPoints()

    Mixin(f, MapCanvasPinMixin, PinMixin)
    f.owningMap = WorldMapFrame
    if f.UseFrameLevelType then f:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI") end
    local s = ns.db.pinScale or 1
    f:SetScalingLimits(1, 0.9 * s, 1.3 * s)

    f:EnableMouse(true)
    f:SetScript("OnEnter", OnEnter)
    f:SetScript("OnLeave", OnLeave)
    f:SetScript("OnMouseUp", OnMouseUp)
    f:Hide()
    return f
end

local function HideFrom(n)
    for i = n + 1, placed do
        local f = frames[i]
        if f then
            f:Hide()
            f.giver = nil
        end
    end
end

---------------------------------------------------------------------------
-- Placement
---------------------------------------------------------------------------
-- Only quests you have the level for; givers with nothing else get no icon.
local function ShouldShow(g)
    for _, e in ipairs(g.quests) do
        if e.status ~= "high" and D.InRange(e.id) then return true end
    end
    return false
end

local function PlacePins(mapID)
    local n = 0
    if ns.db.mapPins then
        for _, g in ipairs(D.GiversOnMap(mapID)) do
            if ShouldShow(g) then
                n = n + 1
                local f = frames[n]
                if not f then
                    f = CreatePin()
                    frames[n] = f
                end
                local s = ns.db.pinScale or 1
                f:SetScalingLimits(1, 0.9 * s, 1.3 * s)
                f:Setup(g)
            end
        end
    end
    HideFrom(n)
    placed = n
end

local function CanvasScale()
    local sc = WorldMapFrame.ScrollContainer
    return sc and sc.GetCanvasScale and sc:GetCanvasScale() or 1
end

---------------------------------------------------------------------------
-- Zone levels (optional): the level range of each zone, written on the zone
-- on a continent or world map. Plain text frames, nothing is registered with
-- the map, so the game's map code stays untouched.
---------------------------------------------------------------------------
local zoneLabels, zonePlaced = {}, 0
local levelCache = {}

-- Level ranges of the zones, by uiMapID (WoW Forever, from the zone tables of
-- Wowhead and other Forever guides). The game's own numbers and the levels of
-- the quests are only used for a zone that is not in this list.
local ZONE_LEVELS = {
    -- Eastern Kingdoms
    [1426] = { 4, 12 },  [1429] = { 5, 10 },  [1420] = { 5, 12 },  [1436] = { 9, 18 },
    [1432] = { 10, 18 }, [1421] = { 10, 20 }, [1433] = { 15, 25 }, [1431] = { 19, 30 },
    [1437] = { 20, 30 }, [1424] = { 20, 31 }, [1416] = { 27, 39 }, [1417] = { 30, 40 },
    [1434] = { 30, 44 }, [1435] = { 36, 43 }, [2548] = { 36, 44 }, [1418] = { 36, 45 },
    [1425] = { 41, 49 }, [1427] = { 43, 48 }, [1419] = { 46, 55 }, [1422] = { 46, 57 },
    [1428] = { 50, 59 }, [1430] = { 50, 60 }, [1423] = { 54, 59 },
    -- Kalimdor
    [1411] = { 5, 10 },  [1412] = { 5, 10 },  [1438] = { 5, 11 },  [1413] = { 10, 25 },
    [1439] = { 11, 19 }, [1442] = { 15, 25 }, [1440] = { 19, 30 }, [1441] = { 24, 35 },
    [1443] = { 30, 39 }, [1445] = { 36, 43 }, [1446] = { 40, 50 }, [2652] = { 41, 45 },
    [1444] = { 41, 49 }, [1447] = { 42, 55 }, [1448] = { 47, 54 }, [1449] = { 48, 55 },
    [1451] = { 55, 59 }, [2482] = { 55, 60 }, [1452] = { 55, 60 },
    -- Zephras Isle
    [2521] = { 1, 12 },
}

-- Level range of a zone: the list above, else the game's own numbers, else the
-- levels of the quests given in that zone.
local function ZoneLevels(mapID)
    local c = levelCache[mapID]
    if c ~= nil then return c and c[1], c and c[2] end
    local lo, hi
    local fixed = ZONE_LEVELS[mapID]
    if fixed then lo, hi = fixed[1], fixed[2] end
    if not lo and C_Map and C_Map.GetMapLevels then
        local a, b = try(C_Map.GetMapLevels, mapID)
        if type(a) == "number" and type(b) == "number" and a > 0 and b >= a then lo, hi = a, b end
    end
    if not lo then
        local levels = {}
        for _, g in ipairs(D.GiversOnMap(mapID) or {}) do
            for _, e in ipairs(g.quests or {}) do
                local q = D.Get(e.id)
                if q and q[3] and q[3] > 0 then levels[#levels + 1] = q[3] end
            end
        end
        if #levels >= 5 then
            table.sort(levels)
            -- leave out the few extreme quests at either end
            local cut = math.floor(#levels * 0.1)
            lo, hi = levels[1 + cut], levels[#levels - cut]
        end
    end
    levelCache[mapID] = lo and { lo, hi } or false
    return lo, hi
end

local function ZoneLabel(i)
    local f = zoneLabels[i]
    if f then return f end
    f = CreateFrame("Frame", nil, WorldMapFrame:GetCanvas())
    f:SetSize(60, 16)
    f:SetFrameStrata("HIGH")
    f.Text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.Text:SetPoint("CENTER")
    local font, size = f.Text:GetFont()
    if font then f.Text:SetFont(font, (size or 12) + 2, "OUTLINE") end
    f:Hide()
    zoneLabels[i] = f
    return f
end

local function HideZoneLabels()
    for i = 1, zonePlaced do
        if zoneLabels[i] then zoneLabels[i]:Hide() end
    end
    zonePlaced = 0
end

-- The zones shown on a map (a continent), or an empty list.
local function ZoneKids(mapID)
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    local kids = try(C_Map.GetMapChildrenInfo, mapID, zoneType, false)
    local out = {}
    if type(kids) == "table" then
        for _, kid in ipairs(kids) do
            if ZoneLevels(kid.mapID) then out[#out + 1] = kid end
        end
    end
    return out
end

local function PlaceZoneLabels(mapID)
    HideZoneLabels()
    if not ns.db.mapZoneLevels then return end
    local kids = ZoneKids(mapID)
    if #kids == 0 then return end
    local canvas = WorldMapFrame:GetCanvas()
    local cw, ch = canvas:GetWidth(), canvas:GetHeight()
    local scale = CanvasScale()
    local n = 0
    for _, kid in ipairs(kids) do
        local lo, hi = ZoneLevels(kid.mapID)
        local l, r, t, b = try(C_Map.GetMapRectOnMap, kid.mapID, mapID)
        if lo and type(l) == "number" and type(r) == "number" and type(t) == "number" and type(b) == "number" then
            n = n + 1
            local f = ZoneLabel(n)
            local txt = (lo == hi) and tostring(lo) or (lo .. "-" .. hi)
            f.Text:SetText(txt)
            local c = GetQuestDifficultyColor and GetQuestDifficultyColor(math.floor((lo + hi) / 2))
            if c and c.r then f.Text:SetTextColor(c.r, c.g, c.b) else f.Text:SetTextColor(1, 0.82, 0) end
            f.cx, f.cy = (l + r) / 2, (t + b) / 2
            f.canvasW, f.canvasH = cw, ch
            f:SetScale(1 / scale)
            f:ClearAllPoints()
            f:SetPoint("CENTER", canvas, "TOPLEFT", f.cx * cw * scale, -f.cy * ch * scale)
            f:Show()
        end
    end
    zonePlaced = n
end

local function RescaleZoneLabels()
    local scale = CanvasScale()
    local canvas = WorldMapFrame:GetCanvas()
    for i = 1, zonePlaced do
        local f = zoneLabels[i]
        if f and f.cx then
            f:SetScale(1 / scale)
            f:ClearAllPoints()
            f:SetPoint("CENTER", canvas, "TOPLEFT", f.cx * f.canvasW * scale, -f.cy * f.canvasH * scale)
        end
    end
end

-- A button at the top right of the map that switches the zone levels on and
-- off. It only shows on a map whose zones are visible (a continent).
local zoneButton
local function UpdateZoneButton(mapID)
    if not zoneButton then return end
    local show = mapID and #ZoneKids(mapID) > 0
    zoneButton:SetShown(show and true or false)
    local on = ns.db and ns.db.mapZoneLevels
    if zoneButton.icon then
        zoneButton.icon:SetDesaturated(not on)
        zoneButton.icon:SetAlpha(on and 1 or 0.55)
    end
end

local function CreateZoneButton()
    if zoneButton then return end
    local parent = WorldMapFrame
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(34, 34)
    -- the round Ultimate Quest emblem (the same as the minimap button)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture(ns.MINIMAP_ICON)
    b:SetScript("OnMouseDown", function(self)
        self.icon:ClearAllPoints()
        self.icon:SetPoint("TOPLEFT", 1, -1)
        self.icon:SetPoint("BOTTOMRIGHT", 1, -1)
    end)
    b:SetScript("OnMouseUp", function(self)
        self.icon:ClearAllPoints()
        self.icon:SetAllPoints()
    end)
    b:SetPoint("TOPRIGHT", WorldMapFrame.ScrollContainer or parent, "TOPRIGHT", -12, -46)
    b:SetFrameStrata("HIGH")
    b:SetFrameLevel((parent:GetFrameLevel() or 1) + 40)
    b:SetScript("OnClick", function()
        ns:Set("mapZoneLevels", not ns.db.mapZoneLevels)
    end)
    b:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(1.25, 1.25, 1.25)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(L.OPT_ZONE_LEVELS, 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        self.icon:SetVertexColor(1, 1, 1)
        GameTooltip:Hide()
    end)
    b:Hide()
    zoneButton = b
end

local function OnUpdate()
    if not WorldMapFrame:IsShown() then return end
    local mapID = WorldMapFrame:GetMapID()
    if not mapID then return end

    if dirty or mapID ~= shownMap or D.Version() ~= shownVersion then
        dirty = false
        shownMap, shownVersion = mapID, D.Version()
        local ok, err = pcall(PlacePins, mapID)
        if not ok then
            if ns.debug then ns:Print("map pin error: " .. tostring(err)) end
            HideFrom(0)
            placed = 0
        end
        pcall(PlaceZoneLabels, mapID)
        pcall(UpdateZoneButton, mapID)
        shownScale = nil
    end

    -- Keep pin size steady while zooming.
    local scale = CanvasScale()
    if scale ~= shownScale then
        shownScale = scale
        for i = 1, placed do
            local f = frames[i]
            if f and f.ApplyCurrentScale then pcall(f.ApplyCurrentScale, f) end
        end
        pcall(RescaleZoneLabels)
    end
end

function ns.RefreshMapPins()
    dirty = true
end

local function Setup()
    if not (WorldMapFrame and WorldMapFrame.GetCanvas and MapCanvasPinMixin) then return false end
    pcall(CreateZoneButton)
    local driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", OnUpdate)
    ns:On("QUESTDB_CHANGED", ns.RefreshMapPins)
    ns:On("SETTING_CHANGED", function(key)
        if key == "mapPins" or key == "pinScale" or key == "levelBelow" or key == "levelAbove" or key == "mapZoneLevels" then
            dirty = true
        end
    end)
    return true
end

ns:OnInitialize(function()
    if Setup() then return end
    local done = false
    ns:RegisterEvent("ADDON_LOADED", function(_, name)
        if not done and name == "Blizzard_WorldMap" then done = Setup() end
    end)
    ns:RegisterEvent("PLAYER_LOGIN", function()
        if not done then done = Setup() end
    end)
end)
