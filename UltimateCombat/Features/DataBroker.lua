-- Ultimate Combat - Data broker entry (Bazooka, ChocolateBar, Titan Panel, ...)
--
-- Those bar addons show "data broker" objects (LibDataBroker-1.1). This
-- registers one launcher for Ultimate Combat, with the same clicks as the
-- minimap button:
--   Left-click:  open the settings window
--   Right-click: unlock / lock the addon's frames (move mode)
-- The library belongs to the bar addon, so nothing is registered when no bar
-- addon is installed (the minimap button keeps working either way; it can be
-- hidden with /uc minimap).

local _, UC = ...

local registered

local function Register()
    if registered or not LibStub then return end
    local ldb = LibStub:GetLibrary("LibDataBroker-1.1", true)
    if not ldb then return end
    registered = true
    local L = UC.L
    ldb:NewDataObject("Ultimate Combat", {
        type = "launcher",
        label = "Ultimate Combat",
        text = "Ultimate Combat",
        icon = UC.MEDIA .. "MinimapIcon",
        OnClick = function(_, mouseButton)
            if mouseButton == "RightButton" then
                UC:SetLocked(not UC.db.locked)
            else
                UC:ToggleSettings()
            end
        end,
        OnTooltipShow = function(tooltip)
            if not tooltip or not tooltip.AddLine then return end
            local info = UC.class or {}
            tooltip:AddLine("|cffe6cc80Ultimate Combat|r  " .. UC.version)
            if info.title and not info.generic then
                tooltip:AddLine("|cff" .. (info.color or "ffffff") .. info.title .. "|r  " .. (info.version or ""), 1, 1, 1)
            end
            tooltip:AddLine(" ")
            tooltip:AddLine("|cffffffff" .. L.TIP_LEFT .. "|r " .. L.TIP_SETTINGS, 0.8, 0.8, 0.8)
            tooltip:AddLine("|cffffffff" .. L.TIP_RIGHT .. "|r " .. (UC.db.locked and L.TIP_UNLOCK or L.TIP_LOCK), 0.8, 0.8, 0.8)
        end,
    })
end

-- All addons are loaded at PLAYER_LOGIN, so the bar addon's library is there
-- by then; once more later in case it comes in late.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event)
    if not UC.db or not UC.L then return end
    Register()
    if registered or event == "PLAYER_ENTERING_WORLD" then self:UnregisterAllEvents() end
end)
