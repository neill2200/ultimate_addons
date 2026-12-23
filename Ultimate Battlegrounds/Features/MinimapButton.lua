-- Ultimate Battlegrounds - Minimap button
--   Left-click:  open the settings window
--   Drag:        move the button around the minimap
-- The tooltip also shows your battleground queues and time waited.

local _, UBG = ...

local M = { defaults = { enabled = true, angle = 190 } }
local button

local function UpdatePosition()
    local angle = math.rad(M.db.angle or 190)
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

local function AddQueueLines()
    local L = UBG.L
    local q = UBG.modules.QueueAlert
    if q and q.db and q.db.showWait == false then return end
    local any = false
    local max = UBG.Call(GetMaxBattlefieldID) or 3
    for i = 1, max do
        local status, name = UBG.Call(GetBattlefieldStatus, i)
        if status == "queued" then
            if not any then GameTooltip:AddLine(" "); GameTooltip:AddLine(L.TIP_IN_QUEUE, 1, 0.82, 0) end
            any = true
            local waited = UBG.Call(GetBattlefieldTimeWaited, i)
            local est = UBG.Call(GetBattlefieldEstimatedWaitTime, i)
            local right = UBG.FormatTime((waited or 0) / 1000)
            if est and est > 0 then right = right .. " / ~" .. UBG.FormatTime(est / 1000) end
            GameTooltip:AddDoubleLine(name or "?", right, 1, 1, 1, 0.8, 0.8, 0.8)
        elseif status == "confirm" then
            if not any then GameTooltip:AddLine(" "); GameTooltip:AddLine(L.TIP_IN_QUEUE, 1, 0.82, 0) end
            any = true
            GameTooltip:AddLine(string.format(L.Q_POP, name or "?"), 0.2, 1, 0.2)
        end
    end
    if not any then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.TIP_NOT_QUEUED, 0.6, 0.6, 0.6)
    end
end

local function ShowTooltip(self)
    local L = UBG.L
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("|cffe6cc80Ultimate BGs|r  " .. UBG.version)
    AddQueueLines()
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cffffffff" .. L.TIP_LEFT .. "|r " .. L.TIP_SETTINGS, 0.8, 0.8, 0.8)
    GameTooltip:AddLine("|cffffffff" .. L.TIP_DRAG .. "|r " .. L.TIP_MOVE_BUTTON, 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

local function CreateButton()
    button = CreateFrame("Button", "UltimateBattlegroundsMinimapButton", Minimap)
    button:SetSize(31, 31) -- the usual size of minimap buttons
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button:GetHighlightTexture():ClearAllPoints()
    button:GetHighlightTexture():SetPoint("CENTER")
    button:GetHighlightTexture():SetSize(28, 28)

    -- the "UB" badge carries its own gold ring (no game border behind it).
    -- Drawn a little smaller than the button, the size of the game's own
    -- minimap icons.
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER")
    icon:SetTexture(UBG.MEDIA .. "MinimapIcon")
    button.icon = icon

    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "LeftButton" then UBG:ToggleSettings() end
        if GameTooltip:IsOwned(button) then ShowTooltip(button) end
    end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", OnDragUpdate)
        GameTooltip:Hide()
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnEnter", ShowTooltip)
    -- for addons that collect minimap buttons (Ultimate Panel): our name and
    -- tooltip, not one made from the frame name
    button.dataObject = {
        label = "Ultimate BGs",
        OnTooltipShow = function(tt)
            local L = UBG.L
            tt:AddLine("|cffe6cc80Ultimate BGs|r  " .. UBG.version)
            AddQueueLines()
            tt:AddLine(" ")
            tt:AddLine("|cffffffff" .. L.TIP_LEFT .. "|r " .. L.TIP_SETTINGS, 0.8, 0.8, 0.8)
        end,
    }
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function M:Enable()
    if not button then CreateButton() end
    UpdatePosition()
    button:Show()
end

function M:Disable()
    if button then button:Hide() end
end

UBG:RegisterModule("Minimap", M)
