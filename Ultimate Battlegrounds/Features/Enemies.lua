-- Ultimate Battlegrounds - Enemy players
-- In a battleground the panel's middle button ("Show enemies") opens a
-- second panel next to it, in the same look as the gear list: the other
-- team as raid-frame-style boxes in class colour, a class side by side.
--
-- The list comes from the scoreboard (names are readable in a battleground,
-- the numbers are not). The other team is found by the scoreboard's faction,
-- or, where that is hidden, as everybody who isn't in your raid.

local _, UBG = ...

local M = {
    defaults = { enabled = true, show = false, pos = nil, scale = 0.8, inAV = false }, -- inAV: also in Alterac Valley -- pos: moved by hand (UIParent units); scale: corner grip
}

local ROW_H = 18
local PAD = 8
local MAX_ROWS = 40

local win
local logged           -- the match the scoreboard fields were logged for
local lastList = {}
local healers = {}     -- name -> true: marked by hand (Alt + click), for this match
local ranks = {}       -- name -> { n = 1-14 or nil, title = "Knight" or nil }, for this match
local rankLogged       -- which sources gave a rank (once a match, /ubg log)

-- PvP ranks: Classic's rank titles (1-14) to find the number in a title
local RANK_TITLES = {
    { "Private", "Scout" }, { "Corporal", "Grunt" }, { "Sergeant" }, { "Master Sergeant", "Senior Sergeant" },
    { "Sergeant Major", "First Sergeant" }, { "Knight", "Stone Guard" }, { "Knight-Lieutenant", "Blood Guard" },
    { "Knight-Captain", "Legionnaire" }, { "Knight-Champion", "Centurion" }, { "Lieutenant Commander", "Champion" },
    { "Commander", "Lieutenant General" }, { "Marshal", "General" }, { "Field Marshal", "Warlord" },
    { "Grand Marshal", "High Warlord" },
}
local titleToRank
local function RankOfTitle(title)
    if not titleToRank then
        titleToRank = {}
        for n, names in ipairs(RANK_TITLES) do
            for _, t in ipairs(names) do titleToRank[t] = n end
        end
        -- the game's own (translated) rank names, where it still has them
        if GetPVPRankInfo then
            for raw = 5, 18 do
                for _, unit in ipairs({ "player", nil }) do
                    local t = UBG.Clean(UBG.Call(GetPVPRankInfo, raw, unit))
                    if type(t) == "string" and t ~= "" then titleToRank[t] = raw - 4 end
                end
            end
        end
    end
    return titleToRank[title]
end

-- A rank number from the game: Classic gives 0 (none) or 5-18 for ranks 1-14
local function RankOfRaw(raw)
    raw = UBG.Clean(raw)
    if type(raw) ~= "number" then return nil end
    if raw >= 5 and raw <= 18 then return raw - 4 end
    return nil
end

local function SetRank(name, n, title, source)
    if not name or not (n or title) then return end
    local old = ranks[name] or {}
    ranks[name] = { n = n or old.n, title = title or old.title }
    if rankLogged ~= UBG.bg and UBG.bg then
        rankLogged = UBG.bg
        UBG:Log(string.format("Enemy rank: %s rank %s title %s (from %s)", name, tostring(n), tostring(title), source))
    end
end

local function Short(name)
    return type(name) == "string" and (name:match("^([^%-]+)") or name) or name
end

---------------------------------------------------------------------------
-- The other team, from the scoreboard
---------------------------------------------------------------------------

local function MyFactionIndex() return UBG.PlayerFaction() == "Horde" and 0 or 1 end

-- names in your own raid (the other team is everybody else)
local function OwnNames()
    local own = {}
    local me = UBG.Clean(UBG.Call(UnitName, "player"))
    if me then own[me] = true end
    local n = UBG.Call(GetNumGroupMembers) or 0
    for i = 1, n do
        local name = UBG.Clean(UBG.Call(UnitName, "raid" .. i))
        if name then own[Short(name)] = true end
    end
    return own
end

local function LogFields(info, count)
    if logged == UBG.bg or not UBG.bg then return end
    logged = UBG.bg
    local function S(v) if UBG.IsSecret(v) then return "hidden" end return tostring(v) end
    if type(info) == "table" then
        -- every field of a scoreboard line, to find where Forever keeps the rank
        local f = {}
        for k, v in pairs(info) do
            if type(v) ~= "table" then f[#f + 1] = tostring(k) .. "=" .. S(v) end
        end
        table.sort(f)
        UBG:Log("Scoreboard fields: " .. table.concat(f, " "))
        UBG:Log(string.format("Enemies: %d lines; faction=%s classToken=%s className=%s talentSpec=%s roleAssigned=%s",
            count or 0, S(info.faction), S(info.classToken), S(info.className), S(info.talentSpec), S(info.roleAssigned)))
    else
        UBG:Log(string.format("Enemies: %d lines, old scoreboard API", count or 0))
    end
end

-- { name, full, class (token), className }
local function ReadEnemies()
    local list = {}
    local count = UBG.Call(GetNumBattlefieldScores) or 0
    if count == 0 then return list end
    local mine = MyFactionIndex()
    local own
    for i = 1, count do
        local name, faction, token, className
        if C_PvP and C_PvP.GetScoreInfo then
            local ok, info = pcall(C_PvP.GetScoreInfo, i)
            if ok and type(info) == "table" and not UBG.IsSecret(info) then
                if i == 1 then LogFields(info, count) end
                name, faction = UBG.Clean(info.name), UBG.Clean(info.faction)
                token, className = UBG.Clean(info.classToken), UBG.Clean(info.className)
                -- (each field cleaned on its own: "a or b" on a hidden value is an error)
                for _, key in ipairs({ "rank", "pvpRank", "honorRank", "pvpTitle" }) do
                    local rk = UBG.Clean(info[key])
                    if type(rk) == "number" and name then SetRank(Short(name), RankOfRaw(rk), nil, "scoreboard " .. key); break end
                end
                -- Forever may keep the rank in the newer honorLevel field (1-14)
                local hl = UBG.Clean(info.honorLevel)
                if type(hl) == "number" and hl >= 1 and hl <= 14 and name then SetRank(Short(name), hl, nil, "scoreboard honorLevel") end
            end
        end
        if not name and GetBattlefieldScore then
            -- old API: name, kb, hk, deaths, honor, faction, rank, race, class, classToken
            local all = { pcall(GetBattlefieldScore, i) }
            if all[1] then
                if i == 1 then LogFields(nil, count) end
                name, faction = UBG.Clean(all[2]), UBG.Clean(all[7])
                className, token = UBG.Clean(all[10]), UBG.Clean(all[11])
                if type(name) == "string" then SetRank(Short(name), RankOfRaw(all[8]), nil, "old scoreboard") end
            end
        end
        if type(name) == "string" and name ~= "" then
            local enemy
            if type(faction) == "number" then
                enemy = faction ~= mine
            else
                own = own or OwnNames()
                enemy = not own[Short(name)]
            end
            if enemy then
                list[#list + 1] = { name = Short(name), full = name, class = token, className = className }
            end
        end
    end
    return list
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local function ClassColor(token)
    local c = token and ((C_ClassColor and C_ClassColor.GetClassColor and UBG.Call(C_ClassColor.GetClassColor, token))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]))
    if c then return c.r, c.g, c.b end
    return 0.8, 0.8, 0.8
end

local function ClassName(e)
    if e.className then return e.className end
    local t = e.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.class]
    return t or UBG.L.EN_UNKNOWN
end

local CLASS_TEX = "Interface\\WorldStateFrame\\Icons-Classes"

-- A player looks like on the raid frames: a box with a health bar in class
-- colour and the name on it. The health is known while the player is on a
-- nameplate, your target, focus or mouseover; otherwise the box is dimmed
-- with the last health seen.
local CELL_H, CELL_GAP = 34, 2
local GROUP_SIZE, GROUP_GAP = 5, 8 -- like the raid frames: groups of 5, one column each

-- the width of one box (two groups side by side fit the panel's width) and
-- of the whole window for that many groups
local function CellWidth(parent)
    local inner = (parent and parent:GetWidth() or 240) - 2 * (PAD - 2)
    return (inner - GROUP_GAP) / 2
end
local function WindowWidth(parent, groups)
    groups = math.max(2, groups or 2)
    return 2 * (PAD - 2) + groups * CellWidth(parent) + (groups - 1) * GROUP_GAP
end
local BAR_TEX = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill"
local BAR_BG = "Interface\\RaidFrame\\Raid-Bar-Hp-Bg"

-- The names: the raid frames' small font, 50% bigger. A font set by hand
-- keeps only one font file (Cyrillic names turned into boxes), so a copy of
-- the game's whole font family is made, every alphabet included.
local nameFont
local function NameFont()
    if nameFont then return nameFont end
    nameFont = _G.GameFontHighlight or "GameFontHighlight"
    local base = _G.GameFontHighlightSmall
    if not (CreateFontFamily and base and base.GetFontObjectForAlphabet) then return nameFont end
    local members = {}
    for _, alphabet in ipairs({ "roman", "korean", "simplifiedchinese", "traditionalchinese", "russian" }) do
        local fo = base:GetFontObjectForAlphabet(alphabet)
        local file, size, flags = fo and fo:GetFont()
        if file then
            members[#members + 1] = { alphabet = alphabet, file = file, height = math.floor((size or 10) * 1.5 + 0.5), flags = flags or "" }
        end
    end
    if #members == 0 then return nameFont end
    local ok, fam = pcall(CreateFontFamily, "UltimateBattlegroundsEnemyName", members)
    if ok and fam then
        if fam.SetShadowOffset then fam:SetShadowOffset(1, -1); fam:SetShadowColor(0, 0, 0, 1) end
        nameFont = fam
    end
    return nameFont
end

local function Row(i)
    if win.rows[i] then return win.rows[i] end
    -- like a raid frame: black edge, health bar in class colour, the name
    -- top left, the health in the middle
    local r = CreateFrame("Frame", nil, win.list)
    r:SetHeight(CELL_H)
    r.edge = r:CreateTexture(nil, "BACKGROUND")
    r.edge:SetAllPoints()
    r.edge:SetColorTexture(0, 0, 0, 1)
    r.bar = CreateFrame("StatusBar", nil, r)
    r.bar:SetPoint("TOPLEFT", 1, -1)
    r.bar:SetPoint("BOTTOMRIGHT", -1, 1)
    r.bar:SetStatusBarTexture(BAR_TEX)
    r.bar:SetMinMaxValues(0, 1)
    r.bar:SetValue(1)
    r.bg = r.bar:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetTexture(BAR_BG)
    r.bg:SetTexCoord(0, 1, 0, 0.53125)
    -- your target: a bright border around the box (like the raid frames)
    r.sel = {}
    -- on its own layer above the health bar, white like the raid frames' selection
    local selFrame = CreateFrame("Frame", nil, r)
    selFrame:SetAllPoints(r)
    selFrame:SetFrameLevel(r.bar:GetFrameLevel() + 5)
    for k, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 2 },
                           { "TOPLEFT", "BOTTOMLEFT", 2, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 2, 0 } }) do
        local t = selFrame:CreateTexture(nil, "OVERLAY", nil, 7)
        t:SetColorTexture(1, 1, 1, 1)
        t:SetPoint(pts[1], r, pts[1], 0, 0)
        t:SetPoint(pts[2], r, pts[2], 0, 0)
        if pts[3] > 0 then t:SetWidth(pts[3]) else t:SetHeight(pts[4]) end
        t:Hide()
        r.sel[k] = t
    end
    r.hl = r.bar:CreateTexture(nil, "OVERLAY", nil, 7)
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(1, 1, 1, 0.15)
    r.hl:Hide()
    r.name = r.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetFontObject(NameFont())
    r.name:SetTextColor(1, 1, 1)
    -- the healer cross (marked with Alt + click), top right like a role icon
    r.heal = r.bar:CreateTexture(nil, "OVERLAY")
    r.heal:SetSize(14, 14)
    r.heal:SetPoint("TOPRIGHT", -2, -2)
    r.heal:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
    r.heal:SetTexCoord(0.3125, 0.609375, 0.015625, 0.3125)
    r.heal:Hide()
    -- and a green "HEALER" bottom left, the box edge green too
    -- the PvP rank badge, bottom right ("R7" when the game has no badge picture)
    r.rank = r.bar:CreateTexture(nil, "OVERLAY")
    r.rank:SetSize(13, 13)
    r.rank:SetPoint("BOTTOMRIGHT", -2, 2)
    r.rank:Hide()
    r.rankText = r.bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.rankText:SetPoint("BOTTOMRIGHT", -3, 4)
    r.healText = r.bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.healText:SetPoint("BOTTOMLEFT", 4, 4)
    r.healText:SetTextColor(0.3, 1, 0.3)
    r.healText:SetText("HEALER")
    r.healText:Hide()
    r.name:SetPoint("TOPLEFT", 4, -4)
    r.name:SetPoint("RIGHT", -3, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.status = r.bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.status:SetPoint("BOTTOM", 0, 5)
    win.rows[i] = r
    return r
end

-- the hand-set healer mark on a box
local function ShowMark(r, on)
    r.heal:SetShown(on)
    r.healText:SetShown(on)
    if on then r.edge:SetColorTexture(0.2, 1, 0.2, 1) else r.edge:SetColorTexture(0, 0, 0, 1) end
end

local function ShowTip(owner, e)
    if not e then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(e.full or e.name, ClassColor(e.class))
    local cls = ClassName(e)
    GameTooltip:AddLine(cls, 1, 1, 1)
    local rk = ranks[e.name]
    if rk and rk.n and rk.title then
        GameTooltip:AddLine(string.format(UBG.L.EN_RANK_NAMED, rk.n, rk.title), 1, 0.82, 0)
    elseif rk and rk.n then
        GameTooltip:AddLine(string.format(UBG.L.EN_RANK, rk.n), 1, 0.82, 0)
    elseif rk and rk.title then
        GameTooltip:AddLine(rk.title, 1, 0.82, 0)
    end
    if healers[e.name] then GameTooltip:AddLine(UBG.L.EN_HEALER, 0.3, 1, 0.3) end
    GameTooltip:AddLine(string.format(UBG.L.FC_TARGET, e.name), 0.7, 0.7, 0.7, true)
    GameTooltip:AddLine(UBG.L.EN_SHIFT_POST, 0.7, 0.7, 0.7, true)
    GameTooltip:AddLine(UBG.L.EN_ALT_HEALER, 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end

-- Click a box to target the player. Targeting needs a secure button, and
-- the game freezes those in combat: like the flag carriers' buttons they sit
-- on UIParent over the boxes and are only moved and renamed out of combat.
local clickers = {}
local PlaceClickers -- below
-- Alt + click in combat must change what Shift + click posts at once. The
-- addon's own code can't touch the button then, but the game's secure
-- snippets can: this one swaps the post text on the button itself.
local secureHeader = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
local MARK_SNIPPET = [[
    -- only on the half of the click the game acts on (key down or key up)
    local onDown = self:GetAttribute("ubg-keydown") and true or false
    if button == "LeftButton" and (down and true or false) == onDown and IsAltKeyDown() and not IsShiftKeyDown() then
        local h = not self:GetAttribute("ubg-healer")
        self:SetAttribute("ubg-healer", h)
        self:SetAttribute("shift-macrotext1", self:GetAttribute(h and "ubg-post-h" or "ubg-post"))
    end
]]
local function Clicker(i)
    local b = clickers[i]
    if b then return b end
    b = CreateFrame("Button", "UltimateBattlegroundsEnemyTarget" .. i, UIParent, "SecureActionButtonTemplate")
    b:SetFrameStrata("HIGH")
    b:SetFrameLevel(80)
    b:RegisterForClicks("AnyUp", "AnyDown")
    -- click: target; Shift + click: name to the battleground chat (a macro
    -- too: addons can't send chat in a battleground); Alt + click: nothing
    -- secure, the addon marks the player as a healer
    b:SetAttribute("type", "macro")
    b:SetAttribute("shift-type1", "macro")
    -- an action type the game doesn't know calls the button's own function
    -- of that name: the click itself is handled by the game, once
    b:SetAttribute("alt-type1", "ubgMarkHealer")
    if SecureHandlerWrapScript then
        b.ubgWrapped = pcall(SecureHandlerWrapScript, b, "OnClick", secureHeader, MARK_SNIPPET)
    end
    b.ubgMarkHealer = function(self)
        local r = win and win.rows[self.index]
        local e = r and r.e
        if not e then return end
        -- the secure snippet above has just flipped the button's mark: follow it
        local mark
        if self.ubgWrapped then mark = self:GetAttribute("ubg-healer") else mark = not healers[e.name] end
        healers[e.name] = mark and true or nil
        ShowMark(r, healers[e.name] and true or false)
        if GameTooltip:IsOwned(self) then ShowTip(self, e) end
        -- the Shift + click post says "is HEALER" from now on (in combat:
        -- once the fight is over, the game locks the button until then)
        PlaceClickers()
    end
    b:SetScript("OnEnter", function(self)
        local r = win and win.rows[self.index]
        if r and r:IsVisible() then r.hl:Show(); ShowTip(self, r.e) end
    end)
    b:SetScript("OnLeave", function(self)
        local r = win and win.rows[self.index]
        if r then r.hl:Hide() end
        GameTooltip:Hide()
    end)
    b.index = i
    b:Hide()
    clickers[i] = b
    return b
end

PlaceClickers = function()
    if InCombatLockdown() then return end
    local us = UIParent:GetEffectiveScale()
    local n = 0
    if win and win:IsVisible() then
        for i, r in ipairs(win.rows) do
            if r:IsShown() and r.e then
                local l, rt, t, bt = r:GetLeft(), r:GetRight(), r:GetTop(), r:GetBottom()
                if l and rt and t and bt then
                    n = i
                    local b = Clicker(i)
                    local sc = r:GetEffectiveScale() / us
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l * sc, t * sc)
                    b:SetSize((rt - l) * sc, (t - bt) * sc)
                    b:SetAttribute("ubg-keydown", GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false)
                    local who = r.e.full or r.e.name
                    local healer = healers[r.e.name] and true or false
                    local text = "/targetexact " .. who
                    -- with the PvP rank when known: "Pahuk Wakan (Rank 8 Knight-Captain)"
                    local rk = ranks[r.e.name]
                    local rankText = ""
                    if rk and rk.n then
                        local en = RANK_TITLES[rk.n]
                        local title = rk.title
                        -- chat is English: only an English title goes in
                        if title and not (en and (en[1] == title or en[2] == title)) then title = nil end
                        rankText = " (Rank " .. rk.n .. (title and (" " .. title) or "") .. ")"
                    end
                    if b.text ~= text or b.healer ~= healer or b.rankText ~= rankText then
                        b.text, b.healer, b.rankText = text, healer, rankText
                        b:SetAttribute("macrotext", text)
                        -- chat posts are always English (players of every language)
                        local post = "/i Ultimate BGs - " .. who .. rankText
                        b:SetAttribute("ubg-post", post)
                        b:SetAttribute("ubg-post-h", post .. " is HEALER")
                        b:SetAttribute("ubg-healer", healer)
                        b:SetAttribute("shift-macrotext1", healer and (post .. " is HEALER") or post)
                    end
                    b:Show()
                end
            end
        end
    end
    for i, b in pairs(clickers) do
        local r = win and win.rows[i]
        if not (r and r:IsShown() and r.e and win:IsVisible()) then b:Hide() end
    end
end

-- name -> { hp, max, dead, seen } from the units the game lets addons read
local health = {}
-- what the range check could read this match (logged when leaving)
local rangeStats = { units = 0, named = 0, matched = 0, samples = {} }
local targetName -- the enemy you have targeted (its name on the list)
local function ScanHealth()
    -- the enemies on the list; a unit with one of their names is one of them
    local wanted, byFirst = {}, {}
    for _, e in ipairs(lastList) do
        wanted[e.name] = true
        -- the first word alone, where only one enemy has it
        local f = e.name:match("^(%S+)")
        if f then byFirst[f] = (byFirst[f] == nil) and e.name or false end
    end
    local units, named, matched = 0, 0, 0
    targetName = nil
    local function Scan(unit)
        if not UBG.Call(UnitExists, unit) then return end
        units = units + 1
        -- Forever's names have two words ("The Moro"); UnitName can give
        -- them as two parts, the scoreboard as one: every form is tried
        local first, second = UBG.Call(UnitName, unit)
        first, second = UBG.Clean(first), UBG.Clean(second)
        if type(first) ~= "string" then return end
        named = named + 1
        local name = first:match("^([^%-]+)") or first
        if not wanted[name] and type(second) == "string" and second ~= "" then
            local both = first .. " " .. second
            if wanted[both] then name = both end
        end
        if not wanted[name] and GetUnitName then
            local full = UBG.Clean(UBG.Call(GetUnitName, unit, true))
            full = type(full) == "string" and (full:match("^([^%-]+)") or full)
            if full and wanted[full] then name = full end
        end
        if not wanted[name] and byFirst[name] then name = byFirst[name] end
        if not wanted[name] then
            local smp = rangeStats.samples
            local shown = type(second) == "string" and second ~= "" and (name .. "/" .. second) or name
            if #smp < 4 and unit:find("^nameplate") and not smp[shown] then smp[shown] = true; smp[#smp + 1] = shown end
            return
        end
        matched = matched + 1
        local h = health[name] or {}
        health[name] = h
        -- (these may be hidden numbers: they go straight to the bar)
        h.hp, h.max = UnitHealth(unit), UnitHealthMax(unit)
        h.dead = UBG.Call(UnitIsDeadOrGhost, unit) and true or false
        h.seen = GetTime()
        if unit == "target" then targetName = name end
        -- the PvP rank: the game's rank number, else the title in front of the name
        local r = ranks[name]
        if not (r and r.n) then
            local n = UnitPVPRank and RankOfRaw(UBG.Call(UnitPVPRank, unit))
            local title
            local pvp = UnitPVPName and UBG.Clean(UBG.Call(UnitPVPName, unit))
            -- e.g. "Knight-Captain Galarhan Sunwalker": the name taken out leaves the title
            if type(pvp) == "string" and pvp ~= "" and pvp:find(first, 1, true) then
                local t = pvp
                local parts = { first }
                if type(second) == "string" and second ~= "" then table.insert(parts, 1, second) end
                for _, part in ipairs(parts) do
                    local s1, s2 = t:find(part, 1, true)
                    if s1 then t = t:sub(1, s1 - 1) .. " " .. t:sub(s2 + 1) end
                end
                t = t:gsub("%s+", " "):gsub("^[%s,]+", ""):gsub("[%s,]+$", "")
                if t ~= "" then title = t end
            end
            if title and not n then n = RankOfTitle(title) end
            SetRank(name, n, title, n and title and "title" or (n and "UnitPVPRank" or "title"))
        end
    end
    for _, u in ipairs({ "target", "focus", "mouseover" }) do Scan(u) end
    for k = 1, 40 do Scan("nameplate" .. k) end
    -- a new most-seen goes to /ubg log right away (a few lines a match)
    local st = rangeStats
    if UBG.bg and (units > st.units or matched > st.matched) and (st.lines or 0) < 6 then
        st.lines = (st.lines or 0) + 1
        UBG:Log(string.format("Enemy range check: %d units, %d names readable, %d on the enemy list; other names: %s",
            units, named, matched, #st.samples > 0 and table.concat(st.samples, ", ") or "none"))
    end
    st.units = math.max(st.units, units)
    st.named = math.max(st.named, named)
    st.matched = math.max(st.matched, matched)
end

local function PaintHealth(r)
    local e = r.e
    local h = e and health[e.name]
    local cr, cg, cb = ClassColor(e and e.class)
    r.name:SetText(e and e.name or "")
    r.status:SetText("")
    local rk = e and ranks[e.name]
    local n = rk and rk.n
    if n ~= r.rankN then
        r.rankN = n
        local pic = n and r.rank:SetTexture(string.format("Interface\\PvPRankBadges\\PvPRank%02d", n))
        r.rank:SetShown(pic and true or false)
        r.rankText:SetText((n and not pic) and string.format(UBG.L.GEAR_RANK, n) or "")
    end
    local selected = e and targetName == e.name
    for _, t in ipairs(r.sel) do t:SetShown(selected and true or false) end
    -- out of range like on the raid frames: faded. For enemies "in range"
    -- means the game shows them right now (nameplate, target, focus or
    -- mouseover; nameplates reach about 40 yards)
    local near = M.testing or (h and h.seen and GetTime() - h.seen < 1.2)
    r:SetAlpha(near and 1 or 0.55)
    if h and h.dead then
        r.bar:SetStatusBarColor(0.35, 0.35, 0.35)
        r.bar:SetMinMaxValues(0, 1); r.bar:SetValue(1)
        r.status:SetText(UBG.L.EN_DEAD)
        return
    end
    r.bar:SetStatusBarColor(cr, cg, cb)
    if h and h.max ~= nil then
        if not pcall(r.bar.SetMinMaxValues, r.bar, 0, h.max) or not pcall(r.bar.SetValue, r.bar, h.hp) then
            r.bar:SetMinMaxValues(0, 1); r.bar:SetValue(1)
        end
        -- percent only where the numbers aren't hidden
        local hp, max = UBG.Clean(h.hp), UBG.Clean(h.max)
        if type(hp) == "number" and type(max) == "number" and max > 0 then
            r.status:SetText(math.floor(hp / max * 100 + 0.5) .. "%")
        end
    else
        r.bar:SetMinMaxValues(0, 1); r.bar:SetValue(1)
    end
end

local Place -- next to the panel or where it was moved (further down)
local function Create()
    local Art = UBG.Art
    local mw = UBG.modules.MapWindow
    local parent = _G.UltimateBattlegroundsMap
    if not (Art and parent) then return end
    win = Art.ArtFrame(parent, "Panel", 12)
    win:SetFrameStrata(parent:GetFrameStrata())
    win:EnableMouse(true)
    win.list = CreateFrame("Frame", nil, win)
    win.list:SetPoint("TOPLEFT", PAD - 2, -PAD + 2)
    win.list:SetPoint("TOPRIGHT", -PAD + 2, -PAD + 2)
    win.list:SetHeight(1)
    win.note = win.list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.note:SetJustifyH("LEFT")
    win.title = win.list:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.title:SetPoint("TOPLEFT", 4, -2)
    win.title:SetPoint("TOPRIGHT", -4, -2)
    win.title:SetJustifyH("CENTER")
    win.rows = {}
    -- drag the header (the title line) to move it anywhere; Shift + right-click
    -- there puts it back next to the panel. The rest of the window doesn't move.
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    local head = CreateFrame("Frame", nil, win)
    head:SetPoint("TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", 0, 0)
    head:SetHeight(PAD + 18)
    head:SetFrameLevel(win:GetFrameLevel() + 10)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() win.isMoving = true; win:StartMoving() end)
    head:SetScript("OnDragStop", function()
        win:StopMovingOrSizing()
        win.isMoving = nil
        local l, t = win:GetLeft(), win:GetTop()
        local k = win:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if l and t then M.db.pos = { x = l * k, y = t * k, ui = true } end
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l or 0, t or 0)
        PlaceClickers()
    end)
    head:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and IsShiftKeyDown() then
            M.db.pos = nil
            M.Update()
        end
    end)
    head:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(UBG.L.EN_MOVE_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.head = head
    -- the grip in the bottom right corner: drag it to make the window
    -- smaller or bigger (like the panel's)
    local grip = CreateFrame("Button", nil, win)
    grip:SetSize(12, 12)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(win:GetFrameLevel() + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function(self)
        self.startX, self.startScale = GetCursorPosition(), M.db.scale or 0.8
        self.startW = win:GetWidth() * win:GetEffectiveScale()
        self:SetScript("OnUpdate", function()
            local w = math.max(50, self.startW + (GetCursorPosition() - self.startX))
            local sc = self.startScale * w / self.startW
            M.db.scale = math.floor(math.max(0.5, math.min(1.5, sc)) * 100 + 0.5) / 100
            Place()
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        Place()
        PlaceClickers()
    end)
    win.grip = grip
    win:Hide()
    _G.UltimateBattlegroundsEnemies = win
    if mw then mw.enemyWin = win end
end

-- next to the panel: on its right, or its left when there is no room
Place = function()
    local parent = win:GetParent()
    if win.isMoving then return end
    local sc = math.max(0.5, math.min(1.5, tonumber(M.db.scale) or 0.8))
    if math.abs((win:GetScale() or 1) - sc) > 0.001 then win:SetScale(sc) end
    win:SetWidth(WindowWidth(parent, win.groups))
    local pos = M.db.pos
    if pos and not pos.ui then M.db.pos = nil; pos = nil end -- saved before the grip: back by the panel
    if pos then
        -- kept in UIParent units, so a new size keeps the top left corner
        local k = win:GetEffectiveScale() / UIParent:GetEffectiveScale()
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x / k, pos.y / k)
        return
    end
    win:ClearAllPoints()
    local r = parent:GetRight()
    local sw = UIParent:GetRight() / parent:GetEffectiveScale() * UIParent:GetEffectiveScale()
    if r and sw and r + win:GetWidth() * win:GetScale() + 4 > sw then
        win:SetPoint("TOPRIGHT", parent, "TOPLEFT", -4, 0)
    else
        win:SetPoint("TOPLEFT", parent, "TOPRIGHT", 4, 0)
    end
end

local EXAMPLE = {
    { name = "Grommash", class = "WARRIOR" }, { name = "Thrallson", class = "SHAMAN" },
    { name = "Zuljin", class = "HUNTER" }, { name = "Sylvana", class = "PRIEST" },
    { name = "Rokhan", class = "ROGUE" }, { name = "Garona", class = "ROGUE" },
    { name = "Voljin", class = "SHAMAN" }, { name = "Tauren", class = "DRUID" },
    { name = "Drekthar", class = "WARRIOR" }, { name = "Nekros", class = "WARLOCK" },
}

local readErr -- the battleground whose scoreboard read error was logged

local function Draw(list)
    local L = UBG.L
    -- group by class: the biggest group first
    local groups, order = {}, {}
    for _, e in ipairs(list) do
        local key = e.class or "UNKNOWN"
        if not groups[key] then groups[key] = { key = key, list = {}, title = ClassName(e), class = e.class }; order[#order + 1] = groups[key] end
        local g = groups[key].list
        g[#g + 1] = e
    end
    table.sort(order, function(a, b)
        if #a.list ~= #b.list then return #a.list > #b.list end
        return tostring(a.title) < tostring(b.title)
    end)
    win.title:SetText(string.format(L.EN_TITLE, #list))
    -- groups of 5 like the raid frames: one column per group, side by side
    -- (sorted by class, no class headings: the colour tells the class)
    local groups = math.max(1, math.ceil(math.min(#list, MAX_ROWS) / GROUP_SIZE))
    if win.groups ~= groups then win.groups = groups; Place() end
    local top, ri = 22, 0
    local cw = CellWidth(win:GetParent())
    for _, g in ipairs(order) do
        table.sort(g.list, function(a, b)
            return a.name < b.name
        end)
        for _, e in ipairs(g.list) do
            if ri >= MAX_ROWS then break end
            ri = ri + 1
            local r = Row(ri)
            r.e = e
            r:ClearAllPoints()
            r:SetWidth(cw)
            local col, slot = math.floor((ri - 1) / GROUP_SIZE), (ri - 1) % GROUP_SIZE
            r:SetPoint("TOPLEFT", win.list, "TOPLEFT", col * (cw + GROUP_GAP), -(top + slot * (CELL_H + CELL_GAP)))
            PaintHealth(r)
            ShowMark(r, healers[e.name] and true or false)
            r:Show()
        end
    end
    local y = top + math.min(ri, GROUP_SIZE) * (CELL_H + CELL_GAP)
    for i = ri + 1, #win.rows do win.rows[i]:Hide() end
    win.note:SetShown(#list == 0)
    if #list == 0 then
        -- the whole line, wrapped when it doesn't fit
        win.note:ClearAllPoints()
        win.note:SetPoint("TOPLEFT", win.list, "TOPLEFT", 4, -y)
        win.note:SetPoint("TOPRIGHT", win.list, "TOPRIGHT", -4, -y)
        win.note:SetWordWrap(true)
        win.note:SetJustifyH("CENTER")
        win.note:SetText(L.EN_NONE)
        y = y + math.ceil(win.note:GetStringHeight() or 12) + 6
    end
    win:SetHeight(y + 2 * PAD)
    PlaceClickers()
end

-- shown with the panel in its map mode in a battleground (or its test)
-- Alterac Valley (40 players) only when the setting says so
function M.BlockedHere()
    return M.db and not M.db.inAV and UBG.InBG("AV") and true or false
end

local function Wanted()
    local mw = UBG.modules.MapWindow
    if M.BlockedHere() and not M.testing then return false end
    -- (also while the PvP gear list is open in a battleground)
    local panel = _G.UltimateBattlegroundsMap
    if not (M.enabled and M.db.show and panel and panel:IsShown()) then return false end
    if not UBG.bg and not (mw and mw.ShowsBGParts and mw.ShowsBGParts()) then return false end
    return UBG.bg ~= nil or M.testing
end

function M.Update()
    if not win then Create() end
    if not win then return end
    local want = Wanted()
    if not want then
        win:Hide()
        -- in a battleground the scoreboard is still read once (for the log)
        if UBG.bg and logged ~= UBG.bg and M.enabled then ReadEnemies() end
        return
    end
    if M.testing then
        lastList = EXAMPLE
        -- example ranks (some players have none)
        for i, e in ipairs(EXAMPLE) do
            local n = ({ 12, 6, nil, 9, 3, nil, 14, 1, 8, nil })[i]
            ranks[e.name] = n and { n = n } or nil
        end
    else
        -- a reading error must not empty the window: keep the last list and log it
        local ok, list = pcall(ReadEnemies)
        if ok then lastList = list
        elseif readErr ~= UBG.bg then
            readErr = UBG.bg
            UBG:Log("Enemies: scoreboard read error: " .. tostring(list))
        end
    end
    Place()
    Draw(lastList)
    win:Show()
end

-- The list came back empty in a running match (it happens): ask the game
-- for the scoreboard again, with its filter on both teams (a scoreboard
-- left on "my faction" only lists your own team)
local refetchLogged
local function Refetch()
    if not UBG.bg or M.testing or #lastList > 0 then return end
    if SetBattlefieldScoreFaction then pcall(SetBattlefieldScoreFaction, nil) end
    if RequestBattlefieldScoreData then pcall(RequestBattlefieldScoreData) end
    if refetchLogged ~= UBG.bg then
        refetchLogged = UBG.bg
        UBG:Log(string.format("Enemies: list empty (%s scoreboard lines), scoreboard asked again",
            tostring(UBG.Call(GetNumBattlefieldScores))))
    end
end
M.Refetch = Refetch

function M.Toggle()
    M.db.show = not M.db.show
    M.Update()
    if M.db.show then Refetch() end
    local mw = UBG.modules.MapWindow
    if mw and mw.EnemyLabel then mw.EnemyLabel() end
end

function M.Shown() return M.db and M.db.show and true or false end

local events = CreateFrame("Frame")
local pending = false
local function Repaint()
    if not (win and win:IsShown()) or M.testing then return end
    ScanHealth()
    for _, r in ipairs(win.rows) do if r:IsShown() and r.e then PaintHealth(r) end end
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_TARGET_CHANGED" then Repaint(); return end
    if pending then return end
    pending = true
    C_Timer.After(1, function() pending = false; M.Update() end)
end)

local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(self, e)
    self.t = (self.t or 0) + e
    if self.t < 0.5 then return end
    self.t = 0
    -- follows the panel (opened, closed, map mode, gear)
    local want = Wanted()
    if win and win:IsShown() ~= want then M.Update() elseif want and win then Place() end
    if want and win and not M.testing then
        ScanHealth()
        for _, r in ipairs(win.rows) do if r:IsShown() and r.e then PaintHealth(r) end end
    end
    PlaceClickers()
    -- still empty while shown: ask again every 5 s
    if want and win and #lastList == 0 and UBG.bg and not M.testing then
        self.retry = (self.retry or 0) + 0.5
        if self.retry >= 5 then self.retry = 0; Refetch() end
    else
        self.retry = 0
    end
end)

function M:Enable()
    for _, e in ipairs({ "UPDATE_BATTLEFIELD_SCORE", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED" }) do
        pcall(events.RegisterEvent, events, e)
    end
    if not self.hooked then
        self.hooked = true
        UBG:On("BG_ENTER", function(bg)
            wipe(health)
            M.Update()
        end)
        UBG:On("BG_LEAVE", function()
            -- what the game let addons read about nearby enemies (for /ubg log)
            local st = rangeStats
            UBG:Log(string.format("Enemy range check: at most %d units at once, %d names readable, %d on the enemy list; other names: %s",
                st.units, st.named, st.matched, #st.samples > 0 and table.concat(st.samples, ", ") or "none"))
            rangeStats = { units = 0, named = 0, matched = 0, samples = {} }
            wipe(health); wipe(healers); wipe(ranks); M.Update()
        end)
    end
    M.Update()
end

function M:Disable()
    events:UnregisterAllEvents()
    if win then win:Hide() end
    PlaceClickers()
end

function M:SetTest(on)
    self.testing = on
    M.Update()
end

UBG:RegisterModule("Enemies", M)
