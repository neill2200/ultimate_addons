local _, ns = ...
if ns.skip then return end
-- Ultimate Rogue - Poison reminder
-- Out of combat, warns when a weapon has no poison or the poison is about to
-- run out. Only active from level 20 (when rogues learn poisons).
--
-- Main hand and off hand are separate: each has its own frame (showing that
-- weapon's icon, movable on its own) and its own on/off switch. The warning
-- time is the same for both.

local UC = UltimateCombat

local M = {
    defaults = {
        enabled = true,
        scale = 1,
        warnMinutes = 5,      -- same for both hands
        hands = {
            main = { enabled = true, point = { "CENTER", "CENTER", 0, 200 } },
            off  = { enabled = true, point = { "CENTER", "CENTER", 0, 152 } },
        },
    },
}

local POISON_LEVEL = 20
local POISON_ICON = "Interface\\Icons\\Ability_Poisons"

-- Each hand: inventory slot, position in GetWeaponEnchantInfo(), texts.
local HANDS = {
    { key = "main", slot = 16, missing = "POISON_MISSING_MH", low = "POISON_LOW_MH" },
    { key = "off",  slot = 17, missing = "POISON_MISSING_OH", low = "POISON_LOW_OH" },
}

local frames = {}   -- key -> frame
local elapsed, testMode = 0, false

local function CreateHandFrame(hand)
    local db = M.db.hands[hand.key]
    local f = CreateFrame("Frame", "UltimateRoguePoison_" .. hand.key, UIParent)
    f:SetSize(280, 44)
    f:SetFrameStrata("MEDIUM")
    UC:AddMoverBackground(f)

    -- The weapon's own icon, with a small poison badge in the corner.
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("LEFT", 4, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.icon = icon

    local badge = f:CreateTexture(nil, "OVERLAY")
    badge:SetSize(16, 16)
    badge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 3, -3)
    badge:SetTexture(POISON_ICON)
    badge:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.badge = badge

    local text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    text:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    text:SetPoint("RIGHT", -4, 0)
    text:SetJustifyH("LEFT")
    text:SetTextColor(0.4, 1, 0.4)
    f.text = text

    UC:MakeMovable(f, db, function() return M.moving end)
    f:SetScale(M.db.scale)
    f:Hide()
    return f
end

-- True if a weapon (not a shield / held-in-off-hand item) is in the slot.
local function HasWeapon(slot)
    local itemID = UC.Clean(GetInventoryItemID("player", slot))
    if not itemID then return false end
    local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInfo then return true end
    local _, _, _, equipLoc, _, classID = getInfo(itemID)
    equipLoc = UC.Clean(equipLoc)
    if equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_HOLDABLE" then return false end
    return UC.Clean(classID) == 2 or classID == nil -- 2 = weapon
end

-- Poison state of both hands: { main = { has, expMs }, off = { has, expMs } }
local function GetEnchants()
    local state = { main = {}, off = {} }
    if not GetWeaponEnchantInfo then return state end
    local hasMH, mhExp, _, _, hasOH, ohExp = GetWeaponEnchantInfo()
    state.main.has, state.main.exp = UC.Clean(hasMH), UC.Clean(mhExp)
    state.off.has, state.off.exp = UC.Clean(hasOH), UC.Clean(ohExp)
    return state
end

-- Warning text for one hand, or nil if it's fine.
local function HandWarning(hand, enchant)
    local L = UC.L
    if testMode then
        if hand.key == "main" then return L[hand.missing] end
        return string.format(L[hand.low], 3)
    end
    if not HasWeapon(hand.slot) then return nil end
    if not enchant.has then return L[hand.missing] end
    local warnMs = (M.db.warnMinutes or 0) * 60 * 1000
    if enchant.exp and warnMs > 0 and enchant.exp < warnMs then
        return string.format(L[hand.low], math.ceil(enchant.exp / 60000))
    end
end

local function Update()
    local active = testMode or not UC.db.locked or M.moving
        or ((UC.Clean(UnitLevel("player")) or 0) >= POISON_LEVEL
            and not UC.InCombat()
            and not UC.Clean(UnitIsDeadOrGhost("player"))
            and not UC.Clean(UnitOnTaxi("player")))
    local enchants = active and GetEnchants()

    for _, hand in ipairs(HANDS) do
        local f, db = frames[hand.key], M.db.hands[hand.key]
        local text
        if active and db.enabled then
            text = HandWarning(hand, enchants[hand.key])
            -- While moving frames, show a placeholder so it can be placed.
            if not text and (not UC.db.locked or M.moving) then text = UC.L["S_PO_" .. hand.key:upper()] end
        end
        if f and text then
            f.icon:SetTexture(UC.Clean(GetInventoryItemTexture("player", hand.slot)) or POISON_ICON)
            f.text:SetText(text)
            f:Show()
        elseif f then
            f:Hide()
        end
    end
end

local function OnUpdate(_, e)
    elapsed = elapsed + e
    if elapsed < 1 then return end
    elapsed = 0
    Update()
end

-- The frames hide themselves, so a separate ticker keeps checking.
local ticker = CreateFrame("Frame")

-- Settings from earlier alpha builds.
local function MigrateOldSettings()
    local db = M.db
    if db.checkOffHand ~= nil then -- one frame for both hands
        db.hands.off.enabled = db.checkOffHand
        db.checkOffHand = nil
    end
    -- A build with a warning time per hand: keep the main hand's.
    if db.hands.main.warnMinutes ~= nil then db.warnMinutes = db.hands.main.warnMinutes end
    db.hands.main.warnMinutes, db.hands.off.warnMinutes = nil, nil
    db.point = nil
end

function M:Enable()
    MigrateOldSettings()
    for _, hand in ipairs(HANDS) do
        if not frames[hand.key] then frames[hand.key] = CreateHandFrame(hand) end
    end
    elapsed = 1
    ticker:SetScript("OnUpdate", OnUpdate)
end

function M:Disable()
    ticker:SetScript("OnUpdate", nil)
    for _, f in pairs(frames) do f:Hide() end
end

function M:SetLocked(locked)
    locked = locked and not self.moving
    for _, f in pairs(frames) do UC:ApplyLock(f, locked) end
    if next(frames) then Update() end
end

function M:SetTest(on)
    testMode = on
    if next(frames) and self.enabled then Update() end
end

function M:Refresh()
    for _, f in pairs(frames) do f:SetScale(M.db.scale) end
    if next(frames) then Update() end
end

-- The module's own "Move" checkbox: shows only this module's frames so they
-- can be dragged, without unlocking everything. Ends when the settings close.
function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

UC:RegisterModule("PoisonReminder", M, "ROGUE")
