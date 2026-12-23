-- Ultimate Combat - Minimap button (shared by all class modules)
--   Left-click:  open the settings window
--   Right-click: unlock / lock the addon's frames (move mode)
--   Drag:        move the button around the minimap

local _, UC = ...

local M = {
    defaults = {
        enabled = true,
        -- angle: position around the minimap, in degrees. Starts where the
        -- class module puts it (info.minimapAngle).
    },
}

local button

local function UpdatePosition()
    local angle = math.rad(M.db.angle)
    local radius = (Minimap:GetWidth() / 2) + 10
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function OnDragUpdate()
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    cx, cy = cx / scale, cy / scale
    M.db.angle = math.deg(math.atan2(cy - my, cx - mx))
    UpdatePosition()
end

local function ShowTooltip(self)
    local L = UC.L
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    local info = UC.class or {}
    GameTooltip:AddLine("|cffe6cc80Ultimate Combat|r  " .. UC.version)
    if info.title and not info.generic then
        GameTooltip:AddLine("|cff" .. (info.color or "ffffff") .. info.title .. "|r  " .. (info.version or ""), 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cffffffff" .. L.TIP_LEFT .. "|r " .. L.TIP_SETTINGS, 0.8, 0.8, 0.8)
    GameTooltip:AddLine("|cffffffff" .. L.TIP_RIGHT .. "|r " .. (UC.db.locked and L.TIP_UNLOCK or L.TIP_LOCK), 0.8, 0.8, 0.8)
    GameTooltip:AddLine("|cffffffff" .. L.TIP_DRAG .. "|r " .. L.TIP_MOVE_BUTTON, 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

local function CreateButton()
    button = CreateFrame("Button", "UltimateCombatMinimapButton", Minimap)
    button:SetSize(33, 33)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    -- Ultimate Combat "UC" icon: a round gold badge that carries its own ring,
    -- so it fills the whole button (no game border or background behind it).
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture(UC.MEDIA .. "MinimapIcon")
    button.icon = icon

    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "LeftButton" then
            UC:ToggleSettings()
        else
            UC:SetLocked(not UC.db.locked)
        end
        if GameTooltip:IsOwned(button) then ShowTooltip(button) end
    end)

    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", OnDragUpdate)
        GameTooltip:Hide()
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    button:SetScript("OnEnter", ShowTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function M:Enable()
    if not self.db.angle then self.db.angle = (UC.class and UC.class.minimapAngle) or 210 end
    if not button then CreateButton() end
    UpdatePosition()
    button:Show()
end

function M:Disable()
    if button then button:Hide() end
end

UC:RegisterModule("Minimap", M)
