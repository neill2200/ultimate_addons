----------------------------------------------------------------------
-- UP: minimap button and addon compartment entry
-- Library-free minimap button: drag it around the minimap edge, click it to open the settings.
-- The picture is Media\MinimapIcon (placeholder until the final icon is made).
----------------------------------------------------------------------
local ADDON, ns = ...
local L = ns.L

local MINIMAP_ICON = "Interface\\AddOns\\" .. ADDON .. "\\Media\\UPMinimap"
local button

local function UpdatePosition()
    if not (button and ns.db) then return end
    local angle = math.rad(ns.db.minimapAngle or 225)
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
    ns.db.minimapAngle = math.deg(math.atan2(cy - my, cx - mx)) % 360
    UpdatePosition()
end

local function ShowTooltip(owner, anchor)
    local tt = GameTooltip
    tt:SetOwner(owner, anchor or "ANCHOR_LEFT")
    tt:SetText("Ultimate Panel", 1, 0.82, 0)
    tt:AddLine("v" .. tostring(ns.version), 0.6, 0.6, 0.6)
    tt:AddLine(" ")
    tt:AddLine(L["Click: open the settings"], 0.6, 0.6, 0.6)
    tt:AddLine(L["Drag: move the button"], 0.6, 0.6, 0.6)
    tt:Show()
end

local function CreateButton()
    button = CreateFrame("Button", "UltimatePanelMinimapButton", Minimap)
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

    -- the picture, as large as the ring allows, clipped to a circle
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(21, 21)
    icon:SetPoint("TOPLEFT", 6, -4)
    icon:SetTexture(MINIMAP_ICON)
    if icon.SetMask then
        pcall(icon.SetMask, icon, "Interface\\CharacterFrame\\TempPortraitAlphaMask")
    end
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function() ns.ToggleMenu() end)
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

-- shows or hides the button according to the setting
function ns.UpdateMinimapButton()
    if not button then return end
    button:SetShown(not (ns.db and ns.db.minimapHide))
end

ns.RegisterEvent("PLAYER_LOGIN", function()
    if not ns.db then return end
    CreateButton()
    ns.UpdateMinimapButton()
end)

-- Addon compartment (the dropdown next to the minimap); declared in the .toc.
function UltimatePanel_OnAddonCompartmentClick()
    if ns.ToggleMenu then ns.ToggleMenu() end
end

function UltimatePanel_OnAddonCompartmentEnter(_, menuButtonFrame)
    ShowTooltip(menuButtonFrame or UIParent, "ANCHOR_LEFT")
end

function UltimatePanel_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
