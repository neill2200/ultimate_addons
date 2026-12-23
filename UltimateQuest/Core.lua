-- Ultimate Quest - Core
-- Namespace, saved variables, event dispatch and internal callbacks.
-- Target: World of Warcraft: Forever (Mainline 12.x UI engine / API).

local ADDON_NAME, ns = ...

ns.ADDON_NAME = ADDON_NAME
ns.TITLE = "Ultimate Quest"
ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")) or "dev"

-- Icon used by the minimap button and the addon compartment.
-- Replace this path (and the IconTexture line in the .toc) once you have your own icon.
ns.ICON = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\Icon"
ns.MINIMAP_ICON = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\MinimapIcon"

ns.defaults = {
    minimapTooltip      = true,  -- add quest details to the minimap tooltip
    npcTooltip          = true,  -- list an NPC's quests on its own tooltip
    questLinkTooltip    = true,  -- your status on quest links clicked in chat
    zoneTracking        = false, -- tracker follows the zone you are in
    announceParty       = true,  -- send the messages in party chat
    announceRaid        = true,  -- send the messages in raid chat
    announceObjectives  = true,  -- tell the party when a quest objective is done
    announcePickedUp    = false, -- tell the party when you pick up an item that starts a quest
    collapseQuests      = true,  -- +/- button on each tracked quest
    hideTrackerHeader   = false, -- hide the "All Objectives" bar of the objective tracker
    trackerSort         = "level", -- quest tracker order: "default", "level" (low to high), "levelDown" (high to low) or "name"
    itemQuestTooltip    = true,  -- name the quest an item in your bags belongs to
    questItemGlow       = false, -- loot sparkle on quest items (outline mode off)
    sparkleQuest        = false, -- sparkles on nearby objects your quests need
    mapZoneLevels       = false, -- write the level range on each zone of the world map
    mapPins             = true,  -- show available quests on the world map
    enhanceBlizzardPins = true,  -- add quest details to Blizzard's own world map quest pins
    showRewards         = true,
    showDistance        = true,
    showQuestID         = false,
    showQuestDesc       = true,  -- description line in quest giver tooltips
    showQuestReqLevel   = true,  -- "Requires level" in quest giver tooltips
    levelBelow          = 5,     -- show quests down to (player level - levelBelow)
    levelAbove          = 4,     -- show quests up to (player level + levelAbove)
    pinScale            = 1.0,
    minimapButtonHide   = false,
    minimapButtonAngle  = 225,
    language            = "auto", -- "auto" (game language) or "caES" (Catalan)
}

---------------------------------------------------------------------------
-- Event dispatch (several handlers per event)
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}

function ns:RegisterEvent(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        eventFrame:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        list[i](event, ...)
    end
end)

---------------------------------------------------------------------------
-- Internal callbacks
---------------------------------------------------------------------------
local callbacks = {}

function ns:On(name, fn)
    callbacks[name] = callbacks[name] or {}
    table.insert(callbacks[name], fn)
end

function ns:Fire(name, ...)
    local list = callbacks[name]
    if not list then return end
    for i = 1, #list do
        list[i](...)
    end
end

---------------------------------------------------------------------------
-- Settings helpers
---------------------------------------------------------------------------
ns.settingObjects = {} -- filled by Options.lua when the Settings panel exists

function ns:Set(key, value)
    local setting = self.settingObjects[key]
    if setting and setting.SetValue then
        -- Goes through the Settings system so the options panel stays in sync;
        -- its value-changed callback fires SETTING_CHANGED.
        setting:SetValue(value)
        if self.db[key] == value then return end
    end
    self.db[key] = value
    self:Fire("SETTING_CHANGED", key, value)
end

function ns:Print(msg)
    print("|cffffd100" .. self.TITLE .. ":|r " .. tostring(msg))
end

---------------------------------------------------------------------------
-- Initialization
---------------------------------------------------------------------------
ns.initializers = {}

function ns:OnInitialize(fn)
    table.insert(self.initializers, fn)
end

ns:RegisterEvent("ADDON_LOADED", function(_, name)
    if name ~= ADDON_NAME or ns.db then return end

    if type(UltimateQuestDB) ~= "table" then
        UltimateQuestDB = {}
    end
    for k, v in pairs(ns.defaults) do
        if UltimateQuestDB[k] == nil then
            UltimateQuestDB[k] = v
        end
    end
    ns.db = UltimateQuestDB

    -- Language of the addon: the game's, or Catalan if chosen in the settings.
    if ns.db.language == "caES" then ns.ApplyLanguage("caES") end

    for _, fn in ipairs(ns.initializers) do
        local ok, err = pcall(fn)
        if not ok then
            geterrorhandler()(err)
        end
    end
end)
