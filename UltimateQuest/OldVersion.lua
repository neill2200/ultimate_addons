-- Ultimate Quest - Reminder to delete the old versions
-- The addon was called Better Quest Enhancer before (and earlier names).
-- Those folders are separate addons: left installed, both run at the same
-- time and every map icon and tooltip shows twice. After login a small
-- window (no StaticPopup: it can taint) lists the old folders to delete.

local _, ns = ...
local L = ns.L

local OLD_FOLDERS = {
    { folder = "BetterQuestEnhancer",    name = "Better Quest Enhancer" },
    { folder = "BlizzardsQuestEnhancer", name = "Blizzard's Quest Enhancer" },
    { folder = "DefaultQuestEnhancer",   name = "Default Quest Enhancer" },
}

-- GetAddOnInfo also answers for folders that don't exist (reason "MISSING").
local function IsInstalled(folder)
    local ok, found = pcall(function()
        local f = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
        if not f then return false end
        local name, _, _, _, reason = f(folder)
        if type(name) == "table" then reason = name.reason or name.Reason; name = name.name end
        return name ~= nil and reason ~= "MISSING"
    end)
    return ok and found
end

local function CreateWindow(lines)
    local f = CreateFrame("Frame", "UltimateQuestOldVersionDialog", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(460, 150 + 18 * #lines)
    f:SetPoint("CENTER", 0, 140)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    table.insert(UISpecialFrames, "UltimateQuestOldVersionDialog")

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 8, -5)
    title:SetText("|cffffd100" .. ns.TITLE .. "|r")
    local logo = f:CreateTexture(nil, "OVERLAY")
    logo:SetSize(16, 16)
    logo:SetPoint("RIGHT", title, "LEFT", -4, 0)
    logo:SetTexture(ns.ICON)

    local header = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", 18, -34)
    header:SetPoint("RIGHT", -18, 0)
    header:SetJustifyH("LEFT")
    header:SetText(L.OLD_TITLE)

    local info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    info:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -8)
    info:SetPoint("RIGHT", -18, 0)
    info:SetJustifyH("LEFT")
    info:SetText(L.OLD_TEXT)

    local list = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    list:SetPoint("TOPLEFT", info, "BOTTOMLEFT", 10, -8)
    list:SetPoint("RIGHT", -18, 0)
    list:SetJustifyH("LEFT")
    list:SetText(table.concat(lines, "\n"))

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", list, "BOTTOMLEFT", -10, -10)
    hint:SetPoint("RIGHT", -18, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText(L.OLD_HINT)

    local ok = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    ok:SetSize(100, 22)
    ok:SetPoint("BOTTOM", 0, 12)
    ok:SetText(OKAY or "OK")
    ok:SetScript("OnClick", function() f:Hide() end)

    -- make the window tall enough for the wrapped text
    f:SetScript("OnShow", function(self)
        local h = 34 + header:GetStringHeight() + 8 + info:GetStringHeight() + 8
            + list:GetStringHeight() + 10 + hint:GetStringHeight() + 52
        self:SetHeight(math.max(150, math.ceil(h)))
    end)
    return f
end

local function Check()
    local found = {}
    for _, old in ipairs(OLD_FOLDERS) do
        if IsInstalled(old.folder) then
            found[#found + 1] = ("|cffffd100Interface\\AddOns\\%s|r  (%s)"):format(old.folder, old.name)
        end
    end
    if #found == 0 then return end
    ns:Print("|cffff5555" .. L.OLD_TITLE .. "|r " .. L.OLD_TEXT)
    for _, line in ipairs(found) do print("  " .. line) end
    C_Timer.After(3, function()
        local f = CreateWindow(found)
        f:Show()
    end)
end

ns:RegisterEvent("PLAYER_LOGIN", function() pcall(Check) end)
