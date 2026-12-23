-- Ultimate Quest - Minimap button and addon compartment entry
-- Library-free minimap button: drag to move around the minimap edge.

local _, ns = ...
local L = ns.L

local button

local function UpdatePosition()
    if not button then return end
    local angle = math.rad(ns.db.minimapButtonAngle or 225)
    local x, y = math.cos(angle), math.sin(angle)
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    if shape == "SQUARE" then
        x = math.max(-1, math.min(x * 1.4142, 1))
        y = math.max(-1, math.min(y * 1.4142, 1))
    end
    local w = Minimap:GetWidth() / 2 + 5
    local h = Minimap:GetHeight() / 2 + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x * w, y * h)
end

local function OnDragUpdate()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    ns.db.minimapButtonAngle = math.deg(math.atan2(cy - my, cx - mx)) % 360
    UpdatePosition()
end

local function ShowTooltip(owner, anchor)
    local tt = GameTooltip
    tt:SetOwner(owner, anchor or "ANCHOR_LEFT")
    tt.uqDone = true
    tt:SetText(ns.TITLE, 1, 0.82, 0)
    tt:AddLine(L.VERSION:format(ns.VERSION), 0.6, 0.6, 0.6)
    tt:AddLine(" ")
    local on, off = "|cff40ff40" .. L.ON .. "|r", "|cffff4040" .. L.OFF .. "|r"
    tt:AddDoubleLine(L.MB_MAP_QUESTS, ns.db.mapPins and on or off, 1, 1, 1)
    tt:AddDoubleLine(L.MB_MINIMAP_TT, ns.db.minimapTooltip and on or off, 1, 1, 1)
    tt:AddDoubleLine(L.MB_LEVEL_RANGE, ("-%d / +%d"):format(ns.db.levelBelow, ns.db.levelAbove), 1, 1, 1, 1, 1, 1)
    tt:AddLine(" ")
    tt:AddLine(L.MB_LEFT, 0.6, 0.6, 0.6)
    tt:AddLine(L.MB_SHIFT, 0.6, 0.6, 0.6)
    tt:AddLine(L.MB_RIGHT, 0.6, 0.6, 0.6)
    tt:AddLine(L.MB_DRAG, 0.6, 0.6, 0.6)
    tt:Show()
end

-- Left-click: settings. Shift-left-click: minimap tooltips on/off.
-- Right-click: world map quests on/off.
local function HandleClick(mouseButton)
    if mouseButton == "RightButton" then
        ns:Set("mapPins", not ns.db.mapPins)
        ns:Print(ns.db.mapPins and L.MSG_MAP_SHOWN or L.MSG_MAP_HIDDEN)
    elseif IsShiftKeyDown() then
        ns:Set("minimapTooltip", not ns.db.minimapTooltip)
        ns:Print(ns.db.minimapTooltip and L.MSG_TT_ENABLED or L.MSG_TT_DISABLED)
    else
        if ns.OpenOptions then ns.OpenOptions() end
    end
end

local function CreateButton()
    button = CreateFrame("Button", "UltimateQuestMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("TOPLEFT", 7, -5)

    -- Minimap version of the icon: cropped to the letters, brighter, and drawn
    -- as large as the ring allows, clipped to a circle.
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(21, 21)
    icon:SetPoint("TOPLEFT", 6, -4)
    icon:SetTexture(ns.MINIMAP_ICON)
    if icon.SetMask then
        pcall(icon.SetMask, icon, "Interface\\CharacterFrame\\TempPortraitAlphaMask")
    end
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function(_, mouseButton) HandleClick(mouseButton) end)
    button:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", OnDragUpdate)
        GameTooltip:Hide()
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
    end)
    button:SetScript("OnEnter", function(self) ShowTooltip(self, "ANCHOR_LEFT") end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    UpdatePosition()
end

local function UpdateVisibility()
    if not button then return end
    button:SetShown(not ns.db.minimapButtonHide)
end

-- Lets you swap in your own icon later: ns.SetMinimapIcon("Interface\\AddOns\\UltimateQuest\\Media\\Icon")
function ns.SetMinimapIcon(path)
    ns.MINIMAP_ICON = path
    if button then button.icon:SetTexture(path) end
end

ns:OnInitialize(function()
    CreateButton()
    UpdateVisibility()
    ns:On("SETTING_CHANGED", function(key)
        if key == "minimapButtonHide" then UpdateVisibility() end
    end)
end)

-- Addon compartment (the dropdown next to the minimap); declared in the .toc.
function UltimateQuest_OnAddonCompartmentClick(_, mouseButton)
    HandleClick(mouseButton)
end

function UltimateQuest_OnAddonCompartmentEnter(_, menuButtonFrame)
    ShowTooltip(menuButtonFrame or UIParent, "ANCHOR_LEFT")
end

function UltimateQuest_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
