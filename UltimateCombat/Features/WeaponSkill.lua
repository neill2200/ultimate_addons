-- Ultimate Combat - Weapon skill bar (shared by all class modules)
-- A slim bar in your faction's style that follows the weapon in your main
-- hand: its icon, the skill name, "187 / 200" and a fill. When you dual
-- wield, an optional smaller bar shows the off-hand skill, and a bar as big as
-- the main hand's shows the ranged weapon (bow, gun, crossbow, thrown, wand)
-- on its own: it only comes up when the ranged skill gains. Each skill-up pops
-- a "+1". A skill at its maximum (5 x your level) fades out until you level.

local _, UC = ...

local MEDIA = UC.MEDIA
local FONT = STANDARD_TEXT_FONT

-- Weapon type (item subclass) -> the spell named like the weapon skill.
-- The spell's name comes from the game in the player's language, and it is
-- exactly the name of the skill line ("Swords", "Two-Handed Axes", ...).
local SKILL_SPELL = {
    [0] = 196,   -- One-Handed Axes   -> Axes
    [1] = 197,   -- Two-Handed Axes
    [2] = 264,   -- Bows
    [3] = 266,   -- Guns
    [4] = 198,   -- One-Handed Maces  -> Maces
    [5] = 199,   -- Two-Handed Maces
    [6] = 200,   -- Polearms
    [7] = 201,   -- One-Handed Swords -> Swords
    [8] = 202,   -- Two-Handed Swords
    [10] = 227,  -- Staves
    [13] = 15590, -- Fist Weapons
    [15] = 1180, -- Daggers
    [16] = 2567, -- Thrown
    [18] = 5011, -- Crossbows
    [19] = 5009, -- Wands
}
local UNARMED = 203
local WEAPON_CLASS = 2

-- Fallback names (English) if the game doesn't know the spell.
local FALLBACK = {
    [196] = "Axes", [197] = "Two-Handed Axes", [264] = "Bows", [266] = "Guns",
    [198] = "Maces", [199] = "Two-Handed Maces", [200] = "Polearms", [201] = "Swords",
    [202] = "Two-Handed Swords", [227] = "Staves", [15590] = "Fist Weapons",
    [1180] = "Daggers", [2567] = "Thrown", [5011] = "Crossbows", [203] = "Unarmed",
    [5009] = "Wands",
}

local M = {
    -- Not settings but this character's own data (skill values read for this character): never copied
    -- from another character.
    charData = { "knownBy", "known" },
    defaults = {
        enabled = true,
        scale = 1.0,
        offhand = true,     -- second bar for the off-hand weapon
        hideMaxed = true,   -- fade out when the skill can't go higher yet
        knownBy = {},       -- per character: skill name -> last rank seen in the chat
        hideAfter = 20,     -- seconds without a skill-up or weapon change before it fades
        always = false,     -- true: never fade out
        defense = true,     -- third bar for Defense
        ranged = true,      -- bar for the ranged weapon (same size as the main hand)
        offScale = 0.75,    -- size of the off-hand bar
        defScale = 0.75,    -- size of the Defense bar
        point = { "CENTER", "CENTER", 0, -250 },
    },
}

local holder
local bars = {}         -- [1] main hand, [2] off hand, [3] Defense, [4] ranged
local ORDER = { 1, 2, 4, 3 } -- top to bottom: main, off hand, ranged, Defense
local preview = false
local lastRank = {}     -- skill name -> rank (to notice skill-ups)
local pendingUp = {}    -- skill name (lower case) -> { rank, gained, time, popped }: a skill-up message just seen
-- The rank last seen in the chat for a skill, whatever the letter case.
local function KnownRank(name)
    if not name or not M.known then return nil end
    if M.known[name] then return M.known[name] end
    local l = name:lower()
    for k, v in pairs(M.known) do
        if type(k) == "string" and k:lower() == l then return v end
    end
end

---------------------------------------------------------------------------
-- Reading the skills
---------------------------------------------------------------------------

local function Faction()
    return UC.Clean(UnitFactionGroup("player")) == "Horde" and "Horde" or "Alliance"
end

local function ItemInfo(slot)
    local id = UC.Clean(GetInventoryItemID("player", slot))
    if not id then return nil end
    local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInfo then return nil end
    local _, _, _, _, icon, classID, subclassID = getInfo(id)
    if not classID and GetItemInfo then
        -- not known yet: the full item info has the same fields (12, 13)
        local info = { GetItemInfo(id) }
        classID, subclassID, icon = info[12], info[13], info[10]
    end
    return classID, subclassID, icon
end

-- Skill (spell ID) and icon for a hand. Off hand: only real weapons.
local function HandSkill(slot)
    local classID, sub, icon = ItemInfo(slot)
    if classID == WEAPON_CLASS and SKILL_SPELL[sub] then
        return SKILL_SPELL[sub], icon, sub
    end
    if slot == 16 and not classID then
        return UNARMED, UC.GetSpellIcon(UNARMED), nil
    end
end

local function SkillName(spellID)
    return UC.GetSpellName(spellID) or FALLBACK[spellID]
end

-- All lines of the character's skill list: { name, rank, max }.
local function SkillLines()
    local list = {}
    if not GetNumSkillLines or not GetSkillLineInfo then return list end
    for i = 1, (GetNumSkillLines() or 0) do
        local ok, sName, isHeader, _, rank, _, _, maxRank = pcall(GetSkillLineInfo, i)
        sName, rank, maxRank = UC.Clean(sName), UC.Clean(rank), UC.Clean(maxRank)
        if ok and sName and not isHeader then
            list[#list + 1] = { name = sName, rank = rank, max = maxRank }
        end
    end
    return list
end

-- Names this weapon's skill may have: the game's name for the weapon
-- skill spell, the weapon type's name ("One-Handed Swords") and English.
local function Candidates(spellID, sub)
    local c = {}
    local n = UC.GetSpellName(spellID)
    if n then c[#c + 1] = n end
    if sub and GetItemSubClassInfo then
        local sn = GetItemSubClassInfo(WEAPON_CLASS, sub)
        if sn then c[#c + 1] = sn end
    end
    if FALLBACK[spellID] then c[#c + 1] = FALLBACK[spellID] end
    -- Fist weapons: the game counts their skill-ups as "Unarmed" (seen on WoW:
    -- Forever). Last choice, so a real "Fist Weapons" skill still wins.
    if sub == 13 then
        local u = UC.GetSpellName(UNARMED) or FALLBACK[UNARMED]
        if u then c[#c + 1] = u end
    end
    return c
end

-- One-handed axes/maces/swords: their skill is just "Axes"/"Maces"/"Swords".
local ONE_HANDED = { [0] = true, [4] = true, [7] = true }

local function Match(list, cands, sub)
    -- 1) exact name
    for _, line in ipairs(list) do
        local ln = line.name:lower()
        for _, cn in ipairs(cands) do
            if ln == cn:lower() then return line end
        end
    end
    -- 2) only for one-handed axes/maces/swords: the skill's name inside the
    --    weapon type's name, e.g. "Swords" in "One-Handed Swords",
    --    "Schwerter" in "Einhandschwerter". (Never for two-handed weapons:
    --    "Two-Handed Swords" must not fall back to "Swords".)
    if not ONE_HANDED[sub] then return nil end
    local best
    for _, line in ipairs(list) do
        local ln = line.name:lower()
        for _, cn in ipairs(cands) do
            if #ln >= 4 and cn:lower():find(ln, 1, true) then
                if not best or #line.name > #best.name then best = line end
            end
        end
    end
    return best
end

-- The skill's maximum in Classic: 5 x your level.
local function MaxForLevel()
    return 5 * (UC.Clean(UnitLevel("player")) or 1)
end

-- "Your skill in Two-Handed Axes has increased to 7." -> name, 7
local SKILLUP_PATTERN
local function ParseSkillUp(msg)
    if not SKILLUP_PATTERN then
        local fmt = SKILL_RANK_UP or "Your skill in %s has increased to %d."
        -- placeholders first (also "%1$s"), then escape everything else
        fmt = fmt:gsub("%%%d?%$?s", "\001"):gsub("%%%d?%$?d", "\002")
        fmt = fmt:gsub("[%(%)%.%[%]%*%+%-%?%^%$%%]", "%%%0")
        SKILLUP_PATTERN = "^" .. fmt:gsub("\001", "(.+)"):gsub("\002", "(%%d+)") .. "$"
    end
    local a, b = msg:match(SKILLUP_PATTERN)
    if not a then return end
    if tonumber(a) and not tonumber(b) then a, b = b, a end -- other word order
    return a, tonumber(b)
end

-- Looks the weapon's skill up. Returns { name, rank, max } or nil.
-- The Skills window is never read or opened (scanning the UI made the game stutter).
-- 1) the character's skill list, where the game offers it;
-- 2) WoW: Forever has no skill list for addons: the weapon skill of the
--    equipped weapons (UnitAttackBothHands), maximum 5 x level;
-- 3) the last value seen in "Your skill in ... has increased" messages.
local swappedAt = -100   -- last weapon change
local SWAP_SETTLE = 1.2  -- seconds until the game reports the new weapon's skill
local function FindSkill(spellID, sub, slot)
    local cands = Candidates(spellID, sub)
    if GetSkillLineInfo and GetNumSkillLines then
        local line = Match(SkillLines(), cands, sub)
        if line then return line end
    end

    -- Name as the chat shows it, if we've seen it; else the game's name.
    local name
    for _, c in ipairs(cands) do
        if KnownRank(c) then name = c break end
    end
    name = name or cands[1]
    if not name then return nil end

    local max = MaxForLevel()
    local attack
    -- Right after a weapon swap the game may still report the old weapon's
    -- skill: wait a moment before trusting it.
    if slot == 18 then
        -- ranged weapon: its own skill value (UnitRangedAttack)
        if UnitRangedAttack and GetTime() - swappedAt > SWAP_SETTLE then
            local ok, base = pcall(UnitRangedAttack, "player")
            local v = ok and UC.Clean(base)
            if v and v > 0 then attack = v end
        end
    elseif slot and UnitAttackBothHands and GetTime() - swappedAt > SWAP_SETTLE then
        local mainBase, _, offBase = UnitAttackBothHands("player")
        local v = UC.Clean(slot == 17 and offBase or mainBase)
        if v and v > 0 then attack = v end
    end
    local known = KnownRank(name)
    -- Some clients report the maximum here instead of the real skill: below
    -- the maximum the value is trusted, at the maximum the chat value wins.
    local rank
    if attack and attack < max then
        rank = math.max(attack, known or 0)
    else
        rank = known or attack
    end
    if not rank then return nil end
    -- (only chat messages are saved as "known": they always name the skill)
    return { name = name, rank = math.min(rank, max), max = max }
end

---------------------------------------------------------------------------
-- Bars
---------------------------------------------------------------------------

local function CreateBar(parent, small)
    local f = CreateFrame("Frame", nil, parent)
    f.small = small
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.bar = CreateFrame("StatusBar", nil, f)
    f.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    f.bar:SetMinMaxValues(0, 1)
    f.flash = f.bar:CreateTexture(nil, "OVERLAY")
    f.flash:SetAllPoints()
    f.flash:SetColorTexture(1, 1, 1, 0.6)
    f.flash:SetAlpha(0)
    f.name = f:CreateFontString(nil, "OVERLAY")
    f.value = f:CreateFontString(nil, "OVERLAY")
    f.plus = f:CreateFontString(nil, "OVERLAY")
    for _, fs in ipairs({ f.name, f.value, f.plus }) do
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 1)
    end
    f.plus:SetTextColor(0.45, 1, 0.45)
    -- Right-click: hide the bars until the next skill-up / weapon change.
    f:EnableMouse(true)
    if f.SetPassThroughButtons then pcall(f.SetPassThroughButtons, f, "LeftButton") end
    f:SetScript("OnMouseDown", function(_, button)
        if button ~= "RightButton" or preview then return end
        if M.db.always then return end -- "Always show": the bars stay
        -- also ends a test that is still on screen
        if M.testing then M.testing, M.testSample = false, false end
        dismissed = true
        defenseUntil, rangedUntil = 0, 0
        for _, b in ipairs(bars) do b.wanted = false end
    end)
    f:Hide()
    return f
end

-- Positions everything from the 256x64 texture layout, scaled.
local function LayoutBar(f, s)
    f.scale = s
    f:SetSize(256 * s, 64 * s)
    f.bg:SetTexture(MEDIA .. "SkillBar_" .. Faction())
    f.icon:ClearAllPoints()
    f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", 14 * s, -14 * s)
    f.icon:SetSize(36 * s, 36 * s)
    f.bar:ClearAllPoints()
    f.bar:SetPoint("TOPLEFT", f, "TOPLEFT", 59 * s, -35 * s)
    f.bar:SetSize(182 * s, 10 * s)
    if Faction() == "Horde" then
        f.bar:SetStatusBarColor(0.82, 0.27, 0.12)
    else
        f.bar:SetStatusBarColor(0.30, 0.55, 1.00) -- blue, like the Alliance banner's glow
    end
    local size = math.max(7, math.floor(11 * s))
    f.name:SetFont(FONT, size, "OUTLINE")
    f.value:SetFont(FONT, size, "OUTLINE")
    f.plus:SetFont(FONT, math.max(8, math.floor(14 * s)), "OUTLINE")
    f.value:ClearAllPoints()
    f.value:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -15 * s, -31 * s)
    -- The name ends before the value; long names are cut with "..."
    f.name:ClearAllPoints()
    f.name:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 60 * s, -31 * s)
    f.name:SetPoint("RIGHT", f.value, "LEFT", -8 * s, 0)
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)
    f.plus:ClearAllPoints()
    f.plus:SetPoint("BOTTOMRIGHT", f.value, "TOPRIGHT", 0, 2 * s)
end

-- Stacks the visible bars from the top, without gaps.
local function Stack()
    local s = M.db.scale
    local prev
    for _, i in ipairs(ORDER) do
        local f = bars[i]
        f:ClearAllPoints()
        if prev then
            f:SetPoint("TOP", prev, "BOTTOM", 0, 6 * s)
        else
            f:SetPoint("TOP", holder, "TOP", 0, 0)
        end
        if f:IsShown() then prev = f end
    end
end

local function Layout()
    local s = M.db.scale
    -- room for all bars (the move box covers what can be shown)
    local so, sd = M.db.offScale or 0.75, M.db.defScale or 0.75
    local h = 64 * s + (M.db.offhand and (64 * so - 6 * s) or 0) + (M.db.defense and (64 * sd - 6 * s) or 0)
        + (M.db.ranged and (64 * s - 6 * s) or 0)
    holder:SetSize(256 * math.max(s, so, sd), h)
    LayoutBar(bars[1], s)
    LayoutBar(bars[2], so)
    LayoutBar(bars[3], sd)
    LayoutBar(bars[4], s) -- ranged: as big as the main hand
    Stack()
end

-- "+1" floating up and a short flash on the fill.
-- Last time something happened (skill-up, other weapon, level up): the bars
-- fade out "hideAfter" seconds later and come back with the next event.
-- Weapon bars wake up with a weapon change, a level up or a weapon
-- skill-up; the Defense bar only wakes up when Defense gains a point.
local lastActivity = -1e9  -- nothing happened yet: hidden after login / reload
local defenseUntil = 0
local rangedUntil = 0    -- the ranged bar wakes up only with a ranged skill-up
local dismissed = false  -- right-clicked away: hidden until something new happens
local lastWeapons = nil  -- first look after login doesn't count as a change
local function Activity() lastActivity = GetTime(); dismissed = false end

local function Pop(f, gained)
    f.plus:SetText("+" .. (gained or 1))
    f.popAt = GetTime()
    if f.isDefense then
        defenseUntil = GetTime() + math.max(5, M.db.hideAfter or 20)
        dismissed = false
    elseif f.isRanged then
        rangedUntil = GetTime() + math.max(5, M.db.hideAfter or 20)
        dismissed = false
    else
        Activity()
    end
end

-- Should this bar be on screen right now?
local function Awake(f)
    if preview then return true end
    if M.testing then
        -- a test follows the same "Hide after" timer as real skill-ups
        return M.db.always or GetTime() < (M.testUntil or 0)
    end
    if dismissed then return false end
    if f.isDefense then return GetTime() < defenseUntil end
    if f.isRanged then return M.db.always or GetTime() < rangedUntil end
    if M.db.always then return true end
    return GetTime() - lastActivity <= (M.db.hideAfter or 20)
end

-- Fades each bar in/out on its own; a bar that is gone leaves no gap.
local function UpdateBars(elapsed)
    local restack = false
    for _, f in ipairs(bars) do
        local visible = f.wanted and Awake(f)
        if visible and not f:IsShown() then
            f:SetAlpha(0); f:Show(); restack = true
        end
        if f:IsShown() then
            local a = f:GetAlpha()
            if visible and a < 1 then
                f:SetAlpha(math.min(1, a + elapsed * 6))
            elseif not visible then
                a = a - elapsed * 2
                if a <= 0 then f:SetAlpha(0); f:Hide(); restack = true else f:SetAlpha(a) end
            end
        end
    end
    if restack then Stack() end
end

local function Animate(f)
    if not f.popAt then return end
    local t = GetTime() - f.popAt
    local s = f.scale or M.db.scale
    if t < 1.2 then
        f.plus:SetAlpha(t < 0.8 and 1 or (1 - (t - 0.8) / 0.4))
        f.plus:ClearAllPoints()
        f.plus:SetPoint("BOTTOMRIGHT", f.value, "TOPRIGHT", 0, (2 + t * 14) * s)
        f.flash:SetAlpha(t < 0.3 and (0.6 * (1 - t / 0.3)) or 0)
    else
        f.popAt = nil
        f.plus:SetText("")
        f.flash:SetAlpha(0)
    end
end

-- Fill one bar for a hand. Returns true if it should be visible.
local Refresh           -- defined further down
local justMaxed = {}    -- skill name -> time until the "just maxed" bar stays
local MAXED_SHOW = 5    -- seconds a skill that just reached its max stays visible

-- Defense: like a weapon skill, read from your defense value
-- (UnitDefense), else from the chat messages. Maximum 5 x level.
-- The class module can pick a spell whose icon stands for Defense
-- (info.weaponSkill.defenseIconSpell, e.g. Defensive Stance for warriors).
local function DefenseIcon()
    local ws = UC.class and UC.class.weaponSkill
    local id = ws and ws.defenseIconSpell
    return (id and UC.GetSpellIcon(id)) or "Interface\\Icons\\Ability_Defend"
end
local function DefenseLine()
    local name = DEFENSE or "Defense"
    local max = MaxForLevel()
    local base = UnitDefense and UC.Clean((UnitDefense("player")))
    if base and base <= 0 then base = nil end
    local known = M.known[name]
    local rank
    if base and base < max then
        rank = math.max(base, known or 0)
    else
        rank = known or base
    end
    if not rank then return nil end
    if rank > (known or 0) then M.known[name] = rank end
    return { name = name, rank = math.min(rank, max), max = max }
end

local ShowLine
local function FillBar(f, spellID, icon, sub)
    local line = FindSkill(spellID, sub, f.slot)
    if not line then return false end
    return ShowLine(f, line, icon or UC.GetSpellIcon(spellID))
end

-- Shows a skill line on a bar (name, value, fill, "+1" on skill-ups).
-- Returns false if the bar should stay hidden (maxed).
function ShowLine(f, line, icon)
    local name, rank, max = line.name, line.rank, line.max
    if not rank or not max or max <= 0 then return false end
    f.name:SetText(name)
    if rank >= max then
        f.value:SetText(string.format("|cffffd200%d / %d|r", rank, max)) -- gold when maxed
    else
        f.value:SetText(string.format("%d / %d", rank, max))
    end
    f.icon:SetTexture(icon or 134400)
    f.bar:SetValue(math.min(1, rank / max))
    -- Skill-up?
    local before = lastRank[name]
    local up = pendingUp[name:lower()]
    if up and GetTime() - up.time > 3 then pendingUp[name:lower()], up = nil, nil end
    local popped = false
    if before and rank > before and GetTime() - swappedAt > 3 then
        popped = true
        if up then up.popped = true end
        Pop(f, rank - before)
        if rank >= max then
            -- Just reached the maximum: stay on screen for a moment so you
            -- see the last "+1", then hide (if "Hide when maxed" is on).
            justMaxed[name] = GetTime() + MAXED_SHOW
            C_Timer.After(MAXED_SHOW + 0.1, function() if Refresh then Refresh() end end)
        end
    end
    -- The game's own "Your skill in X has increased" message is the sure sign
    -- of a skill-up: when the values read from the game didn't change (some
    -- skills, like Unarmed or Fist Weapons, are reported late or not at all),
    -- the message still pops the "+1".
    if up and not up.popped and not popped then
        up.popped = true
        Pop(f, up.gained or 1)
        if rank >= max then
            justMaxed[name] = GetTime() + MAXED_SHOW
            C_Timer.After(MAXED_SHOW + 0.1, function() if Refresh then Refresh() end end)
        end
    end
    lastRank[name] = rank
    if M.db.hideMaxed and rank >= max and not M.testing
       and not (justMaxed[name] and GetTime() < justMaxed[name]) then
        return false
    end
    return true
end

function Refresh()
    if not holder or not M.enabled then return end
    if preview or M.testSample then return end
    -- Other weapons equipped: show the bars again.
    local weapons = tostring(UC.Clean(GetInventoryItemID("player", 16))) .. ":"
        .. tostring(UC.Clean(GetInventoryItemID("player", 17))) .. ":"
        .. tostring(UC.Clean(GetInventoryItemID("player", 18)))
    if weapons ~= lastWeapons then
        -- Weapon change: don't show the bars (only a skill point does), and
        -- for a moment don't treat changed numbers as a skill-up - while
        -- swapping, the game can still report the old weapon's skill.
        if lastWeapons ~= nil then swappedAt = GetTime() end
        lastWeapons = weapons
    end
    -- Just swapped: keep what's shown until the game reports the new
    -- weapon's skill (refreshed again after SWAP_SETTLE).
    if GetTime() - swappedAt <= SWAP_SETTLE then return end
    local main, mainIcon, mainSub = HandSkill(16)
    bars[1].wanted = main and FillBar(bars[1], main, mainIcon, mainSub) and true or false
    local off, offIcon, offSub = HandSkill(17)
    bars[2].wanted = M.db.offhand and off and FillBar(bars[2], off, offIcon, offSub) and true or false
    local def = M.db.defense and DefenseLine()
    bars[3].wanted = def and ShowLine(bars[3], def, DefenseIcon()) and true or false
    local ranged, rangedIcon, rangedSub
    if M.db.ranged then ranged, rangedIcon, rangedSub = HandSkill(18) end
    bars[4].wanted = ranged and FillBar(bars[4], ranged, rangedIcon, rangedSub) and true or false
    UpdateBars(0)
end

-- One bar from the weapon you have equipped in that hand: real name, icon
-- and value. If the value can't be read, the bar still shows the weapon
-- with sample numbers. sample = { spellID, rank } when the hand is empty.
-- The test and the move preview always show fixed sample numbers (never read
-- from the game), with the real name and icon of the equipped weapon.
local SAMPLE_MAX = 180
local SAMPLE_RANK = { [16] = 137, [17] = 121, [18] = 143, defense = 154 }

local function FillFromHand(f, slot, sample)
    local spellID, icon = HandSkill(slot)
    if not spellID and not sample then return false end
    spellID = spellID or sample[1]
    local line = HandSkill(slot) and FindSkill(spellID, select(3, HandSkill(slot)), slot)
    f.name:SetText(line and line.name or SkillName(spellID))
    f.icon:SetTexture(icon or UC.GetSpellIcon(spellID) or 134400)
    f.value:SetText(string.format("%d / %d", SAMPLE_RANK[slot], SAMPLE_MAX))
    f.bar:SetValue(SAMPLE_RANK[slot] / SAMPLE_MAX)
    return true
end

-- Preview (moving) and test: the weapons you have equipped, maxed or not.
-- forMove: also show the off-hand bar (with a sample) when the off hand is
-- empty, so you can see where it will go.
local function ShowPreview(forMove)
    bars[1].wanted = FillFromHand(bars[1], 16, { 201 }) and true or false
    bars[2].wanted = M.db.offhand and FillFromHand(bars[2], 17, forMove and { 1180 } or nil) and true or false
    -- Defense: sample numbers too.
    local f3 = bars[3]
    if M.db.defense then
        f3.name:SetText(DEFENSE or "Defense")
        f3.icon:SetTexture(DefenseIcon())
        f3.value:SetText(string.format("%d / %d", SAMPLE_RANK.defense, SAMPLE_MAX))
        f3.bar:SetValue(SAMPLE_RANK.defense / SAMPLE_MAX)
        f3.wanted = true
    else
        f3.wanted = false
    end
    -- Ranged: shown in the move preview even without a ranged weapon (as Bows).
    bars[4].wanted = M.db.ranged and FillFromHand(bars[4], 18, forMove and { 264 } or nil) and true or false
    -- show (or remove) right away, no fading in the preview
    for _, f in ipairs(bars) do
        f:SetShown(f.wanted)
        f:SetAlpha(1)
    end
    Stack()
end

---------------------------------------------------------------------------
-- Module interface
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_LEVEL_UP" then
        -- New maximum: update the numbers, but only a skill point shows the bars.
        C_Timer.After(1, Refresh) -- the new maximum arrives a moment later
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "UNIT_INVENTORY_CHANGED" then
        -- Right after a weapon change the game may still report the old
        -- item or no item for a moment: look now and again shortly after.
        Refresh()
        C_Timer.After(0.3, Refresh)
        C_Timer.After(SWAP_SETTLE + 0.3, Refresh)
        C_Timer.After(3, Refresh)
    elseif event == "CHAT_MSG_SKILL" then
        -- "Your skill in X has increased to N.": remember it, then update.
        local name, rank = ParseSkillUp(UC.Clean(unit) or "")
        M.lastMsg = tostring(UC.Clean(unit)) .. "  ->  " .. tostring(name) .. ", " .. tostring(rank)
        if name and rank then
            local prev = KnownRank(name)
            M.known[name] = rank
            local gained = (prev and rank > prev and rank - prev <= 5) and (rank - prev) or 1
            pendingUp[name:lower()] = { rank = rank, gained = gained, time = GetTime() }
        end
        Refresh()
        C_Timer.After(0.3, Refresh)
    else
        Refresh()
    end
end)

-- Test: the bars of the weapons you have equipped right now (even if
-- maxed), with a "+1" pop. They fade out after "Hide after" like real ones
-- (stay with "Always show"); closing the settings ends the test too.
function M:Test()
    if not holder then return end
    self.testing = true
    self.testUntil = GetTime() + (self.db.hideAfter or 20)
    self.testSample = true -- keep the test bars, no automatic updates
    ShowPreview(preview)
    for _, f in ipairs(bars) do if f:IsShown() then Pop(f, 1) end end
end

function M:EndTest()
    if not self.testing then return end
    self.testing, self.testSample = false, false
    if holder and not preview then Refresh() end
end

-- /uc skills: short overview of what the addon knows for this character.
function M:Report()
    local p = function(...) UC:Print(string.format(...)) end
    local max = MaxForLevel()
    local function Show(label, line, fallbackName)
        if line then
            p("%s: %s %d / %d", label, line.name, line.rank, line.max)
        else
            p("%s: %s ? / %d  |cff999999(no value yet)|r", label, fallbackName or "-", max)
        end
    end
    for _, slot in ipairs({ 16, 17, 18 }) do
        local label = slot == 16 and "Main hand" or slot == 17 and "Off hand" or "Ranged"
        local spellID, _, sub = HandSkill(slot)
        if spellID then
            Show(label, FindSkill(spellID, sub, slot), SkillName(spellID))
            -- what the addon looks for (to find out why a weapon shows no skill-ups)
            local cls, subc = ItemInfo(slot)
            local base
            if slot == 18 then
                base = UnitRangedAttack and (UnitRangedAttack("player")) or "not available"
            else
                base = UnitAttackBothHands and select(slot == 17 and 3 or 1, UnitAttackBothHands("player")) or "not available"
            end
            p("   item %s/%s  looks for: %s  game value: %s", tostring(cls), tostring(subc),
                table.concat(Candidates(spellID, sub), " | "), UC.IsSecret(base) and "hidden" or tostring(base))
        else
            p("%s: -", label)
        end
    end
    Show("Defense", DefenseLine(), DEFENSE or "Defense")
    local names = {}
    for k, v in pairs(M.known or {}) do names[#names + 1] = k .. "=" .. v end
    p("messages seen: %s", #names > 0 and table.concat(names, ", ") or "none")
    p("last skill message: %s", M.lastMsg or "none yet")
end

function M:ApplySettings()
    if not holder then return end
    Layout()
    if preview then ShowPreview(true) elseif M.testSample then ShowPreview(false) else Refresh() end
end

function M:Enable()
    -- Skill values are per character (the saved settings are shared by all
    -- your characters). The old shared list can't be sorted out: drop it.
    self.db.known = nil
    self.db.knownBy = self.db.knownBy or {}
    local key = (UC.Clean(UnitName("player")) or "?") .. "-" .. (GetRealmName() or "?")
    self.db.knownBy[key] = self.db.knownBy[key] or {}
    self.known = self.db.knownBy[key]
    for k, v in pairs(self.known) do
        if type(v) ~= "number" or v <= 0 then self.known[k] = nil end -- bad reads (0)
    end
    if not holder then
        holder = CreateFrame("Frame", "UltimateCombatWeaponSkill", UIParent)
        bars[1] = CreateBar(holder, false)
        bars[2] = CreateBar(holder, true)
        bars[3] = CreateBar(holder, true) -- Defense
        bars[4] = CreateBar(holder, false) -- ranged weapon
        bars[1].slot, bars[2].slot, bars[4].slot = 16, 17, 18
        bars[3].isDefense = true
        bars[4].isRanged = true
        holder.bg = holder:CreateTexture(nil, "BACKGROUND", nil, -8)
        holder.bg:SetAllPoints()
        holder.bg:SetColorTexture(UC.rgb[1], UC.rgb[2], UC.rgb[3], 0.2)
        holder.bg:Hide()
        UC:MakeMovable(holder, self.db, function() return M.moving end)
        UC.perfFrames["weapon skill"] = holder
        holder:SetScript("OnUpdate", function(_, elapsed)
            Animate(bars[1]); Animate(bars[2]); Animate(bars[3]); Animate(bars[4])
            UpdateBars(elapsed or 0.02)
            -- test over and faded out: back to the real bars
            if M.testing and not M.db.always and GetTime() >= (M.testUntil or 0)
               and not bars[1]:IsShown() and not bars[2]:IsShown() and not bars[3]:IsShown()
               and not bars[4]:IsShown() then
                M:EndTest()
            end
        end)
    end
    holder:Show()
    Layout()
    events:RegisterEvent("SKILL_LINES_CHANGED")
    events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
    events:RegisterEvent("PLAYER_LEVEL_UP")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("CHAT_MSG_SKILL")
    self.enabledAt = GetTime()
    C_Timer.After(2, Refresh) -- item info can take a moment after login
    Refresh()
end

function M:Disable()
    events:UnregisterAllEvents()
    if holder then holder:Hide() end
end

function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

function M:SetLocked(locked)
    if not holder then return end
    locked = locked and not self.moving
    preview = not locked
    holder:EnableMouse(not locked)
    for _, f in ipairs(bars) do f:EnableMouse(locked) end
    holder.bg:SetShown(preview)
    if preview then ShowPreview(true) elseif M.testSample then ShowPreview(false) else Refresh() end
end

-- "Test all" in the settings tests the weapon skill bars too.
function M:SetTest(on)
    if on then self:Test() else self:EndTest() end
end

UC.perfFrames["weapon skill: events"] = events
UC:RegisterModule("WeaponSkill", M)
