-- Ultimate Battlegrounds - Map window
-- Wraps the game's own small battleground map (Shift+M, BattlefieldMapFrame)
-- in one plain panel in the settings' colours: the map's own border and
-- close button are hidden, and below the map sit the match timer, flag
-- carriers, base timers, bunkers & towers and match stats. Those small
-- frames move in while the map is open and go back to their own places when
-- it closes. In a battleground a small button on the left edge of the screen
-- opens and closes the map.

local _, UBG = ...

local M = {
    alwaysOn = true, -- the timer, flags, towers and stats only exist in the panel
    defaults = {
        enabled = true,
        tab = true,        -- the button on the left edge
        tabPoint = nil,    -- { x, y } from the screen's middle once dragged; nil: left edge
        showMap = true,    -- off: only the frames, the map itself is hidden
        hideRaid = false,  -- hide the game's raid frames: for this battleground only, never kept
        scale = 1,         -- the panel's size (the corner grip), map included
    },
}

local PAD = 8
local BTN_H = 22
local ICON_BTN_W, SetIconState -- the icon buttons on top (set further down)
local STRATA = "HIGH"       -- the panel's layer: above bags and bars
local DOCKED = {            -- top to bottom
    "UltimateBattlegroundsWallet", -- honor and marks
    "UltimateBattlegroundsGear",   -- the PvP gear (the helm button)
    "UltimateBattlegroundsQueueBar", -- "Enter within" while a queue waits
    "UltimateBattlegroundsTimer",
    "UltimateBattlegroundsScore",  -- the game's score, moved here
    "UltimateBattlegroundsCarriers",
    "UltimateBattlegroundsTowers",
    "UltimateBattlegroundsGraveyards",
    "UltimateBattlegroundsPoints",
    "UltimateBattlegroundsStats",
    "UltimateBattlegroundsRep",
}

local win, tab, map
local Align -- below
local saved = {}            -- [frame] = where it was before docking

---------------------------------------------------------------------------
-- The game's map
---------------------------------------------------------------------------

local function LoadGameMap()
    if not BattlefieldMapFrame then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if UIParentLoadAddOn then pcall(UIParentLoadAddOn, "Blizzard_BattlefieldMap")
        elseif load then pcall(load, "Blizzard_BattlefieldMap") end
    end
    return BattlefieldMapFrame
end

-- The part of the map frame that is the map itself (without its border).
local function MapArea()
    return map and (map.ScrollContainer or map) or nil
end

local wantAlpha = {} -- [frame] = the alpha we set (the game resets it now and then)
local settingAlpha = false

-- Sets an alpha and keeps it: the game sets the map's alpha again by
-- itself (new sub-zone, map refresh), which showed a hidden map for a
-- moment. A hook puts ours back in the same instant.
local function KeepAlpha(f, a)
    if not f then return end
    wantAlpha[f] = a
    if not f.ubgAlphaHook and hooksecurefunc then
        f.ubgAlphaHook = true
        hooksecurefunc(f, "SetAlpha", function(self, v)
            if settingAlpha or not M.enabled then return end
            -- only a hidden part is kept hidden; a shown one takes the
            -- game's value (its map opacity option)
            local want = wantAlpha[self]
            if want == 0 and v ~= 0 then
                settingAlpha = true
                self:SetAlpha(want)
                settingAlpha = false
            end
        end)
    end
    settingAlpha = true
    f:SetAlpha(a)
    settingAlpha = false
end

-- Hides / shows the map's own border and close button.
local function SetBorder(visible)
    local b = map and map.BorderFrame
    if not b then return end
    if b.ubgMouse == nil then b.ubgMouse = b:IsMouseEnabled() and true or false end
    KeepAlpha(b, visible and 1 or 0)
    b:EnableMouse(visible and b.ubgMouse or false)
    local close = b.CloseButton
    if close then close:EnableMouse(visible) end
    -- the "Zone Map" tab above the map: hidden too (the map stays anchored to
    -- it, so it is only made invisible). The panel is dragged instead.
    local tab = BattlefieldMapTab
    if tab then
        KeepAlpha(tab, visible and 1 or 0)
        tab:EnableMouse(visible)
    end
end

-- Shows / hides the map itself (the frame stays, so it can still be moved
-- by its tab and opened and closed as usual).
-- How much of the map shows: 0 hidden .. 1 shown. It slides between the
-- two when the map is shown or hidden (the panel grows and shrinks with it).
local mapK

-- Outside a battleground the panel only lists your queues: no map and no
-- buttons (a test from the settings shows the battleground look).
local function Outside()
    return UBG.bg == nil and not M.testing
end
-- In a battleground the helm button switches the panel to honor, marks and
-- the PvP gear: the map and the battleground parts hide meanwhile.
local function GearInBG()
    return UBG.gearMode and UBG.bg ~= nil and not M.testing and true or false
end
local GEAR_PARTS = { UltimateBattlegroundsWallet = true, UltimateBattlegroundsGear = true }
-- No map: outside a battleground, or the gear shown in one
local function NoMap() return Outside() or GearInBG() end
-- Outside a battleground the panel opens on its own: the game's map stays
-- closed (opening it played the game's map sound every time).
local solo = false
local switching = false -- the addon itself hides the map to change modes

-- The gap between the panel's top edge and where the map starts.
local function TopGap() -- no map buttons outside or with the gear open
    return (Outside() or GearInBG()) and PAD or (PAD + BTN_H + 6)
end

-- Turns the mouse off / back on for everything on the map (pins and their
-- parts), remembering what had it, so it can be given back.
local function SetPinsMouse(sc, on)
    local child = sc.Child
    if type(child) ~= "table" or not child.GetChildren then return end
    local function Walk(f, depth)
        for _, c in ipairs({ f:GetChildren() }) do
            if on then
                if c.ubgMouse then pcall(c.EnableMouse, c, true); c.ubgMouse = nil end
            elseif c.IsMouseEnabled and c:IsMouseEnabled() then
                if pcall(c.EnableMouse, c, false) then c.ubgMouse = true end
            end
            if depth < 3 then Walk(c, depth + 1) end
        end
    end
    Walk(child, 1)
end

local function SetMapVisible(visible)
    local sc = map and map.ScrollContainer
    if not sc then return end
    local k = visible
    if type(k) ~= "number" then k = k and 1 or 0 end
    local alpha = 1
    if type(BattlefieldMapOptions) == "table" then alpha = 1 - (tonumber(BattlefieldMapOptions.opacity) or 0) end
    KeepAlpha(sc, alpha * k * k) -- fades a bit quicker than it slides
    sc:EnableMouse(k >= 1)
    -- The map's pins (teammates, bases, POIs) catch the mouse even while the
    -- map is invisible, and the parts below slide up under them: with the map
    -- hidden their headers and buttons could not be clicked. So while it is
    -- fully hidden, the pins stop taking the mouse (nothing is hidden or
    -- moved: hiding the map's contents made the map open and close again).
    SetPinsMouse(sc, k > 0)
    -- Some of the map's parts (the group members' dots) can't have their
    -- mouse turned off. So while the map is fully hidden the whole map goes
    -- one layer below the panel: nothing of it can sit over the parts then.
    if map.ubgStrata then
        local want = k > 0 and STRATA or "MEDIUM"
        if map:GetFrameStrata() ~= want then map:SetFrameStrata(want) end
    end
end

local function ApplyMapLook()
    if not M.enabled then return end
    SetBorder(false)
    if mapK == nil then mapK = M.db.showMap and 1 or 0 end
    SetMapVisible(NoMap() and 0 or mapK)
end

---------------------------------------------------------------------------
-- Docking the small frames
---------------------------------------------------------------------------

local function Scaled(v, area)
    local s1, s2 = area:GetEffectiveScale(), win:GetEffectiveScale()
    if v and s1 and s2 and s2 > 0 then return v * s1 / s2 end
    return v
end

local function Dock()
    if not win then return end
    for _, name in ipairs(DOCKED) do
        local f = _G[name]
        if f and not saved[f] then
            local s = { parent = f:GetParent(), scale = f:GetScale(), width = f:GetWidth(),
                        strata = f:GetFrameStrata(), level = f:GetFrameLevel(), points = {} }
            for i = 1, f:GetNumPoints() do s.points[i] = { f:GetPoint(i) } end
            saved[f] = s
            f.ubgDocked = true
            -- the panel keeps itself on screen; the frames inside must not
            -- push themselves around on their own (they piled up at the edge)
            s.clamped = f:IsClampedToScreen()
            f:SetClampedToScreen(false)
            f:SetParent(win.side)
            f:SetScale(1)
            f:SetFrameStrata(STRATA)
            f:SetFrameLevel(win:GetFrameLevel() + 5)
        end
    end
end

local function Undock()
    for f, s in pairs(saved) do
        f.ubgDocked = nil
        f:SetClampedToScreen(s.clamped and true or false)
        f:SetParent(s.parent or UIParent)
        f:SetScale(s.scale or 1)
        f:SetWidth(s.width or f:GetWidth())
        f:SetFrameStrata(s.strata or "MEDIUM")
        f:SetFrameLevel(s.level or 1)
        f:ClearAllPoints()
        for _, p in ipairs(s.points) do f:SetPoint(unpack(p)) end
    end
    wipe(saved)
end

-- Fits the panel around the map and stacks the docked frames below it.
local function Layout()
    local area = MapArea()
    if not win or not (area or solo) then return end
    local w = area and Scaled(area:GetWidth() or 300, area) or M.lastW or 300
    if not solo then M.lastW = w end
    local out = Outside()
    -- outside: honor and marks on top, a line, then the queues (or "not
    -- queued" when there are none)
    local qb = _G.UltimateBattlegroundsQueueBar
    local noteTop = out and not UBG.gearMode and not (qb and saved[qb] and qb:IsShown())
    local noteH = 0
    if noteTop then
        win.sideNote:SetWidth(math.max(50, w - 8))
        win.sideNote:SetText(UBG.L.TIP_NOT_QUEUED)
        noteH = math.max(36, math.ceil(win.sideNote:GetStringHeight() or 14) + 20)
    end
    local y, any = 0, false
    -- outside: a button for the summary of the last match, above the
    -- queues (or the "not queued" note)
    local ms = UBG.modules.MatchStats
    -- always there outside (greyed until a match was played)
    local showLast = out and not UBG.gearMode and ms and ms.enabled and true or false
    local hasLast = showLast and ms.HasLast and ms.HasLast() and true or false
    local lastPlaced = false
    local function PlaceLast()
        if not showLast or lastPlaced then return end
        lastPlaced = true
        win.lastBtn:ClearAllPoints()
        win.lastBtn:SetPoint("TOP", win.side, "TOP", 0, -y)
        win.lastBtn:SetWidth(math.min(w - 12, 200))
        win.lastBtn:SetText(UBG.L.MW_LAST_SUMMARY)
        win.lastBtn.hasLast = hasLast
        win.lastBtn:SetAlpha(hasLast and 1 or 0.5)
        y = y + BTN_H + 6
        any = true
    end
    local line = win.sideLine
    if not line then
        line = win.side:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 0.82, 0, 0.35)
        line:SetHeight(1)
        win.sideLine = line
    end
    line:Hide()
    local noteY
    local gearBG = GearInBG()
    for _, name in ipairs(DOCKED) do
        local f = _G[name]
        -- gear shown in a battleground: the other parts wait in a hidden
        -- holder (they keep working, they just aren't seen)
        local parked = false
        if f and saved[f] then
            local want = (gearBG and not GEAR_PARTS[name]) and win.stash or win.side
            if f:GetParent() ~= want then f:SetParent(want) end
            parked = want == win.stash
        end
        if name == "UltimateBattlegroundsQueueBar" then PlaceLast() end
        if name == "UltimateBattlegroundsQueueBar" and noteTop then
            noteY = y -- the note takes the queues' place
            y = y + noteH + 6
        end
        if f and saved[f] then
            f:SetWidth(w)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", win.side, "TOPLEFT", 0, -y)
            if f:IsShown() and not parked then -- parked parts take no room
                y = y + (f:GetHeight() or 0) + 6
                any = true
                if name == "UltimateBattlegroundsWallet" then
                    line:ClearAllPoints()
                    line:SetPoint("TOPLEFT", win.side, "TOPLEFT", 6, -(y - 1))
                    line:SetPoint("TOPRIGHT", win.side, "TOPLEFT", w - 6, -(y - 1))
                    line:Show()
                    y = y + 6
                end
            end
        end
    end
    PlaceLast() -- (when the queues aren't docked)
    win.lastBtn:SetShown(showLast)
    if noteTop and not noteY then noteY = y; y = y + noteH + 6 end
    local note = noteTop or (not any and UBG.bg ~= nil)
    win.sideNote:SetShown(note)
    win.sideNote:ClearAllPoints()
    if noteTop then
        win.sideNote:SetPoint("CENTER", win.side, "TOP", 0, -noteY - noteH / 2)
        any = true -- y already holds the note
    elseif note then
        win.sideNote:SetPoint("CENTER", win.side, "CENTER", 0, 0)
        win.sideNote:SetWidth(math.max(50, w - 8))
        win.sideNote:SetText(UBG.L.MW_EMPTY)
        y = math.max(36, math.ceil(win.sideNote:GetStringHeight() or 14) + 20)
    end
    if any then y = y - 6 elseif not note then y = 0 end
    -- the buttons above the map: map, enemies, raid frames
    local en = UBG.modules.Enemies
    local withEnemies = en and en.enabled and true or false
    -- the panel's width shared out; icons only, the tooltip says what they do
    local n = withEnemies and 3 or 2
    local bw = (w - 6 * (n - 1)) / n
    win.mapBtn:SetWidth(bw)
    SetIconState(win.mapBtn, M.db.showMap and UBG.L.MW_HIDE_MAP or UBG.L.MW_SHOW_MAP, M.db.showMap)
    win.enemyBtn:SetWidth(withEnemies and bw or 1)
    win.raidBtn:ClearAllPoints()
    win.raidBtn:SetPoint("TOPLEFT", withEnemies and win.enemyBtn or win.mapBtn, "TOPRIGHT", 6, 0)
    win.raidBtn:SetWidth(bw)
    if M.RaidLabel then M.RaidLabel() end
    M.EnemyLabel()
    win.mapBtn:SetShown(not NoMap())
    win.enemyBtn:SetShown(withEnemies and not NoMap())
    win.raidBtn:SetShown(not NoMap())
    local top = TopGap() -- panel edge, buttons, gap
    win.side:ClearAllPoints()
    win:ClearAllPoints()
    -- mapK 1: the frames sit below the map; 0: where the map would be
    local k = NoMap() and 0 or (mapK or (M.db.showMap and 1 or 0))
    local mapH = 0
    if solo or not area or GearInBG() then
        -- on its own (or the gear in a battleground): right below the UB
        -- button, as wide as with the map; the hidden map is left where it is
        k = 0
        win:SetPoint("TOPLEFT", tab, "BOTTOMLEFT", 0, 2)
        win:SetWidth(w + 2 * PAD)
        win.side:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -top)
    else
        win:SetPoint("TOPLEFT", area, "TOPLEFT", -PAD, top)
        win:SetPoint("TOPRIGHT", area, "TOPRIGHT", PAD, top)
        mapH = Scaled(area:GetHeight() or 200, area)
        win.side:SetPoint("TOPLEFT", area, "TOPLEFT", 0, -(mapH + PAD) * k)
    end
    if y > 0 then
        win:SetHeight(top + (mapH + PAD) * k + y + PAD)
    else
        win:SetHeight(PAD + BTN_H + PAD + (mapH + PAD + 6) * k)
    end
    win.side:SetSize(w, math.max(1, y))
    -- pins the map adds while it is hidden must not take the mouse either
    if k == 0 and map and map.ScrollContainer then SetPinsMouse(map.ScrollContainer, false) end
end

---------------------------------------------------------------------------
-- Hiding the game's raid frames (in battlegrounds only)
---------------------------------------------------------------------------
-- The raid frames are protected: in combat they can't be hidden, only made
-- invisible (they would still catch clicks). So out of combat they are
-- hidden, in combat made see-through, and it is redone when combat ends.

local RAID_FRAMES = { "CompactRaidFrameContainer", "CompactRaidFrameManager", "CompactPartyFrame" }
local raidHidden = false

local function RaidWanted() return M.db.hideRaid and UBG.bg ~= nil end

-- They are hidden by moving them into a hidden holder frame, never with
-- Hide / Show: the game keeps their place and layout untouched, and giving
-- them back their own parent brings them back exactly as they were.
-- The holder sits on UIParent with its size and scale, so the frames keep
-- the same coordinates while they are inside it (a holder with another
-- scale made the game put them back in the wrong place).
local raidHolder = CreateFrame("Frame", nil, UIParent)
raidHolder:SetAllPoints(UIParent)
raidHolder:Hide()

local function ApplyRaid()
    local hide = RaidWanted()
    -- never touch the game's raid frames unless they are (or were) hidden
    if not hide and not raidHidden then return end
    local combat = InCombatLockdown()
    for _, name in ipairs(RAID_FRAMES) do
        local f = _G[name]
        if f then
            if not f.ubgRaidHook then
                f.ubgRaidHook = true
                -- shown again by the game in combat: at least keep it invisible
                f:HookScript("OnShow", function(self)
                    if RaidWanted() and not self.ubgParent then self:SetAlpha(0) end
                end)
            end
            if hide then
                if combat then
                    f:SetAlpha(0) -- moved into the holder when combat ends
                elseif not f.ubgParent then
                    f.ubgParent = f:GetParent()
                    f:SetParent(raidHolder)
                end
            else
                if f.ubgParent and not combat then
                    f:SetParent(f.ubgParent)
                    f.ubgParent = nil
                    -- and where your Edit Mode layout puts them (remembering
                    -- their place went wrong after a /reload: it was taken
                    -- before the game had placed them)
                    if f.ApplySystemAnchor then pcall(f.ApplySystemAnchor, f) end
                end
                if raidHidden or f:GetAlpha() == 0 then f:SetAlpha(1) end
            end
        end
    end
    raidHidden = hide
end
M.ApplyRaid = ApplyRaid

-- The game's own eye button ("Hide Groups") on its raid frame manager.
-- Pressing it from a secure macro button ("/click ...") lets the game hide
-- its raid frames itself, also in combat, and then they take no clicks.
-- Our "Hide raid frames" button gets a secure button laid over it (moved
-- out of combat only). The game remembers this choice (CVar
-- raidOptionIsShown) like with its own eye button.
local TOGGLE = "CompactRaidFrameManagerDisplayFrameHiddenModeToggle"
local function GameToggle() return _G[TOGGLE] end
local function GameHidesRaid() return GetCVar("raidOptionIsShown") == "0" end
M.GameHidesRaid = GameHidesRaid

-- The top buttons show an icon, bright while its part is shown and grey
-- while it is hidden; the tooltip tells what a click does.
ICON_BTN_W = 30
local function ButtonTip(owner, btn)
    if not btn.ubgText then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(btn.ubgText, 1, 1, 1)
    GameTooltip:Show()
end
local function IconButton(btn, texture)
    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetSize(16, 16)
    btn.icon:SetPoint("CENTER", 0, 0)
    btn.icon:SetTexture(texture)
    btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn:HookScript("OnEnter", function(self) ButtonTip(self, self) end)
    btn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    btn:HookScript("OnMouseDown", function(self) self.icon:SetPoint("CENTER", 1, -1) end)
    btn:HookScript("OnMouseUp", function(self) self.icon:SetPoint("CENTER", 0, 0) end)
end
SetIconState = function(btn, text, active)
    btn.ubgText = text
    if btn.icon then
        btn.icon:SetDesaturated(not active)
        btn.icon:SetAlpha(active and 1 or 0.6)
    end
    if GameTooltip:IsOwned(btn) or (btn.ubgTipOwner and GameTooltip:IsOwned(btn.ubgTipOwner)) then
        ButtonTip(GameTooltip:GetOwner(), btn)
    end
end

local raidSecure
local function RaidSecure()
    if raidSecure then return raidSecure end
    raidSecure = CreateFrame("Button", "UltimateBattlegroundsRaidToggle", UIParent, "SecureActionButtonTemplate")
    raidSecure:SetFrameStrata("HIGH")
    raidSecure:SetFrameLevel(80)
    raidSecure:RegisterForClicks("AnyUp", "AnyDown")
    raidSecure:SetAttribute("type", "macro")
    raidSecure:SetAttribute("macrotext", "/click " .. TOGGLE)
    local hl = raidSecure:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.12)
    -- it covers the raid button, so it shows that button's tooltip
    raidSecure:SetScript("OnEnter", function(self) if win and win.raidBtn then ButtonTip(self, win.raidBtn) end end)
    raidSecure:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if win and win.raidBtn then win.raidBtn.ubgTipOwner = raidSecure end
    raidSecure:Hide()
    return raidSecure
end

local function RaidLabel()
    if not win or not win.raidBtn then return end
    local hidden
    if GameToggle() then hidden = GameHidesRaid() else hidden = M.db.hideRaid end
    local text = hidden and UBG.L.MW_SHOW_RAID or UBG.L.MW_HIDE_RAID
    if win.raidBtn.ubgText ~= text then -- only when it changes
        SetIconState(win.raidBtn, text, not hidden)
    end
end
M.RaidLabel = RaidLabel

-- "Show enemies" / "Hide enemies"
function M.EnemyLabel()
    if not (win and win.enemyBtn) then return end
    local en = UBG.modules.Enemies
    -- off in Alterac Valley unless the Enemy frames setting allows it
    local blocked = en and en.BlockedHere and en.BlockedHere()
    local shown = en and en.Shown and en.Shown()
    local text = blocked and UBG.L.MW_ENEMIES_OFF_AV or (shown and UBG.L.MW_HIDE_ENEMIES or UBG.L.MW_SHOW_ENEMIES)
    if win.enemyBtn.ubgText ~= text then
        SetIconState(win.enemyBtn, text, (shown and not blocked) and true or false)
        if blocked and win.enemyBtn.icon then win.enemyBtn.icon:SetAlpha(0.3) end
    end
    win.enemyBtn.ubgBlocked = blocked and true or false
end

-- the panel is open with its battleground parts (map mode, not the gear)
function M.ShowsBGParts()
    return win and win:IsShown() and not NoMap() and true or false
end

local function PlaceRaidSecure()
    if InCombatLockdown() then return end
    local btn = win and win.raidBtn
    local show = btn and btn:IsVisible() and GameToggle() ~= nil
    if not show then
        if raidSecure and raidSecure:IsShown() then raidSecure:Hide() end
        return
    end
    local b = RaidSecure()
    local l, r, t, bt = btn:GetLeft(), btn:GetRight(), btn:GetTop(), btn:GetBottom()
    if not (l and r and t and bt) then b:Hide(); return end
    local sc = btn:GetEffectiveScale() / UIParent:GetEffectiveScale()
    -- moved only when the panel button moved (no work every tick)
    local key = string.format("%.1f:%.1f:%.1f:%.1f", l * sc, t * sc, (r - l) * sc, (t - bt) * sc)
    if b.ubgKey ~= key then
        b.ubgKey = key
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l * sc, t * sc)
        b:SetSize((r - l) * sc, (t - bt) * sc)
    end
    if not b:IsShown() then b:Show() end
end

local raidTick = CreateFrame("Frame")
raidTick:RegisterEvent("CVAR_UPDATE")
raidTick:SetScript("OnEvent", function(_, _, name)
    if name == "raidOptionIsShown" then RaidLabel() end
end)
raidTick:SetScript("OnUpdate", function(self, elapsed)
    self.t = (self.t or 0) + elapsed
    if self.t < 0.5 then return end
    self.t = 0
    if not (win and win:IsShown()) then
        if raidSecure and raidSecure:IsShown() and not InCombatLockdown() then raidSecure:Hide() end
        return
    end
    RaidLabel()
    PlaceRaidSecure()
end)

local raidEvents = CreateFrame("Frame")
raidEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
raidEvents:SetScript("OnEvent", function()
    -- also when they were shown again in combat: they still wait in the
    -- holder and get their own parent back now
    local waiting = false
    for _, name in ipairs(RAID_FRAMES) do
        local f = _G[name]
        if f and f.ubgParent then waiting = true end
    end
    if raidHidden or RaidWanted() or waiting then
        raidHidden = raidHidden or waiting
        ApplyRaid()
    end
end)

-- While hidden, out of combat: if the game took a frame out of the holder
-- (it can give them a new parent when the group changes), put it back.
-- Logged once per frame to /ubg log.
local raidWatch = CreateFrame("Frame")
raidWatch:SetScript("OnUpdate", function(self, elapsed)
    self.t = (self.t or 0) + elapsed
    if self.t < 1 then return end
    self.t = 0
    if not RaidWanted() or InCombatLockdown() then return end
    for _, name in ipairs(RAID_FRAMES) do
        local f = _G[name]
        if f and f:GetParent() ~= raidHolder then
            if not f.ubgLogged then
                f.ubgLogged = true
                local p = f:GetParent()
                UBG:Log(string.format("Raid frames: %s was out of the hidden holder (parent %s), hidden again",
                    name, tostring(p and p.GetName and p:GetName() or p)))
            end
            if f.ubgParent == nil then f.ubgParent = f:GetParent() end
            f:SetParent(raidHolder)
        end
    end
end)

-- Showing / hiding the map slides like folding a part
local mapAnim = CreateFrame("Frame")
function M:SetShowMap(on)
    self.db.showMap = on and true or false
    local to = self.db.showMap and 1 or 0
    if mapK == nil or not (win and win:IsShown()) then
        mapK = to
        mapAnim:SetScript("OnUpdate", nil)
    else
        local from, t = mapK, 0
        mapAnim:SetScript("OnUpdate", function(_, e)
            t = t + e
            local p = math.min(1, t / 0.25)
            local eased = 1 - (1 - p) * (1 - p)
            mapK = from + (to - from) * eased
            SetMapVisible(NoMap() and 0 or mapK) -- never a map outside a battleground
            Layout()
            if p >= 1 then mapAnim:SetScript("OnUpdate", nil) end
        end)
    end
    self:ApplySettings()
    if UBG.RefreshSettings then UBG:RefreshSettings() end
end
M.mapAnim = mapAnim -- for tests

-- The panel's size: the map and the panel are scaled together
function M:ApplyScale()
    local sc = self.db.scale or 1
    if map and map:GetScale() ~= sc then map:SetScale(sc) end
    if win and win:GetScale() ~= sc then win:SetScale(sc) end
    if win and win:IsShown() then Layout(); if Align then Align() end end
end

-- A part sliding open or shut: follow it every frame, not every 0.2 s
local lastNoMap
function UBG.RelayoutPanel()
    if not (win and win:IsShown()) then return end
    -- the gear opened or closed in a battleground: the map hides / comes back
    local nm = NoMap()
    if nm ~= lastNoMap then
        lastNoMap = nm
        if map and mapK ~= nil and not solo then
            SetMapVisible(nm and 0 or mapK)
            if map.ubgStrata then map:SetFrameStrata((mapK or 1) > 0 and not nm and STRATA or "MEDIUM") end
        end
        Layout()
        if Align then Align() end -- the buttons on top come and go: the panel stays under the UB button
        PlaceRaidSecure()         -- its click area goes with the raid button
        return
    end
    Layout()
end

---------------------------------------------------------------------------
-- The panel (settings' colours, one border)
---------------------------------------------------------------------------

local function Create()
    local Art, L = UBG.Art, UBG.L
    win = Art.ArtFrame(UIParent, "Panel", 12)
    _G.UltimateBattlegroundsMap = win
    -- Shift + drag the panel (its edge or the space between the buttons) to
    -- move the map, the same way as the UB button.
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function() M:StartDrag() end)
    win:SetScript("OnDragStop", function() M:StopDrag() end)
    win:Hide()
    local side = CreateFrame("Frame", nil, win)
    win.side = side
    win.stash = CreateFrame("Frame", nil, win)
    win.stash:Hide()
    -- in the middle of the panel when there is nothing else to show
    local note = side:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    note:SetPoint("CENTER", side, "CENTER", 0, 0)
    note:SetJustifyH("CENTER")
    note:SetJustifyV("MIDDLE")
    note:SetTextColor(0.75, 0.75, 0.75)
    note:SetText(L.MW_EMPTY)
    win.sideNote = note
    -- buttons: show / hide the map, close the panel
    win.mapBtn = Art.ArtButton(win, ICON_BTN_W, BTN_H)
    IconButton(win.mapBtn, "Interface\\Icons\\INV_Misc_Map_01")
    win.mapBtn:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -PAD)
    win.mapBtn:SetScript("OnClick", function()
        M:SetShowMap(not M.db.showMap)
    end)
    -- the middle one: the enemy players' panel next to this one
    win.enemyBtn = Art.ArtButton(win, ICON_BTN_W, BTN_H)
    IconButton(win.enemyBtn, "Interface\\Icons\\Ability_DualWield")
    win.enemyBtn:SetPoint("TOPLEFT", win.mapBtn, "TOPRIGHT", 6, 0)
    win.enemyBtn:SetScript("OnClick", function()
        local en = UBG.modules.Enemies
        if win.enemyBtn.ubgBlocked then return end
        if en and en.enabled and en.Toggle then en.Toggle() end
    end)
    win.raidBtn = Art.ArtButton(win, ICON_BTN_W, BTN_H)
    IconButton(win.raidBtn, "Interface\\Icons\\INV_Misc_GroupLooking")
    win.raidBtn:SetPoint("TOPLEFT", win.enemyBtn, "TOPRIGHT", 6, 0)
    -- the summary of the last match (outside battlegrounds)
    win.lastBtn = Art.ArtButton(win.side, 200, BTN_H)
    win.lastBtn:Hide()
    win.lastBtn:SetScript("OnClick", function()
        local ms = UBG.modules.MatchStats
        if ms and ms.ShowLast then ms.ShowLast() end
    end)
    -- no match left yet: a note instead of the summary
    win.lastBtn:HookScript("OnEnter", function(self)
        if self.hasLast then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(UBG.L.MW_NO_LAST, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    win.lastBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    win.raidBtn:SetScript("OnClick", function()
        -- normally the secure button on top takes the click (the game's
        -- eye button); this is only used when the game has none
        if GameToggle() then return end
        M.db.hideRaid = not M.db.hideRaid
        ApplyRaid()
        M:ApplySettings()
        if UBG.RefreshSettings then UBG:RefreshSettings() end
    end)
    -- The game's map keeps invisible parts (its hidden border, the hidden
    -- map with its pins) that catch the mouse over and around the panel:
    -- the buttons sit in a layer above them so they always get the click.
    for _, btn in ipairs({ win.mapBtn, win.enemyBtn, win.raidBtn }) do
        btn:SetFrameStrata("HIGH")
        btn:SetFrameLevel(50)
        btn:EnableMouse(true)
    end
    -- the grip in the bottom right corner: drag it to make the whole panel
    -- (map included) smaller or bigger
    local grip = CreateFrame("Button", nil, win)
    grip:SetSize(12, 12)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameStrata("HIGH")
    grip:SetFrameLevel(55)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function(self)
        local x = GetCursorPosition()
        self.startX, self.startScale = x, M.db.scale or 1
        self.startW = win:GetWidth() * win:GetEffectiveScale()
        self:SetScript("OnUpdate", function()
            local cx = GetCursorPosition()
            local w = math.max(50, self.startW + (cx - self.startX))
            local sc = self.startScale * w / self.startW
            M.db.scale = math.floor(math.max(0.5, math.min(1.5, sc)) * 100 + 0.5) / 100
            M:ApplyScale()
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        M:ApplyScale()
        if UBG.RefreshSettings then UBG:RefreshSettings() end
    end)
    win.grip = grip
    local t = 0
    win:SetScript("OnUpdate", function(_, e)
        t = t + e
        if t < 0.2 then return end
        t = 0
        Dock() -- frames made after the map opened
        Layout()
        Align()
    end)
end

-- Moves the game's map so the panel hangs below the UB button (the button
-- sits on the panel's top edge, at its left): the button is the handle that
-- everything hangs on.
-- Keeps the panel (it hangs below the UB button) inside the game window
-- sideways, and the button itself on screen. A taller panel (the gear list
-- opening) never pushes the button up: the panel grows to the bottom.
local function ClampTab()
    if not (tab and win and win:IsShown()) or tab.dragging then return end
    local l, b = tab:GetLeft(), tab:GetBottom()
    if not l then return end
    local us = UIParent:GetEffectiveScale()
    local ts, ws = tab:GetEffectiveScale() / us, win:GetEffectiveScale() / us
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local ww = win:GetWidth() * ws
    local th = tab:GetHeight() * ts
    local L, B = l * ts, b * ts
    -- panel: left edge = button's left edge, top = button's bottom + 2
    local nl = math.max(0, math.min(L, W - ww))
    local nb = math.max(0, math.min(B, H - th))
    if math.abs(nl - L) < 0.5 and math.abs(nb - B) < 0.5 then return end
    tab:ClearAllPoints()
    tab:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", nl / ts, nb / ts)
    local cx, cy = tab:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if cx and ux then M.db.tabPoint = { cx * ts - ux, cy * ts - uy } end
end

Align = function()
    ClampTab()
    if solo or GearInBG() then return end -- no map to line up
    local area = MapArea()
    local mtab = BattlefieldMapTab
    if not (tab and area and mtab and win and win:IsShown()) then return end
    local bx, by = tab:GetLeft(), tab:GetBottom()
    local al, at = area:GetLeft(), area:GetTop()
    local ml, mt = mtab:GetLeft(), mtab:GetTop()
    if not (bx and al and ml) then return end
    local ts, ws, as, ms = tab:GetEffectiveScale(), win:GetEffectiveScale(), area:GetEffectiveScale(), mtab:GetEffectiveScale()
    -- in screen pixels: where the map should start, where it is
    local wantL = bx * ts + PAD * ws -- button and panel share the left edge
    local wantT = by * ts + (2 - TopGap()) * ws
    local dx, dy = wantL - al * as, wantT - at * as
    if math.abs(dx) < 0.5 and math.abs(dy) < 0.5 then return end
    mtab:ClearAllPoints()
    mtab:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", ml + dx / ms, mt + dy / ms)
end

local function Attach()
    if not (M.enabled and map and map:IsShown() and UBG.Art) then return end
    if not win then Create() end
    solo = false
    ApplyMapLook()
    -- The panel, the map and everything in it sit in a high layer, above
    -- bags, action bars and other windows; the panel just behind the map.
    if not map.ubgStrata then map.ubgStrata = map:GetFrameStrata() end
    map:SetFrameStrata((mapK or 1) > 0 and not NoMap() and STRATA or "MEDIUM") -- hidden map: below the panel
    win:SetFrameStrata(STRATA)
    win:SetFrameLevel(math.max(0, (map:GetFrameLevel() or 1) - 1))
    for f in pairs(saved) do
        f:SetFrameStrata(STRATA)
        f:SetFrameLevel(win:GetFrameLevel() + 5)
    end
    win:Show()
    Dock()
    Layout()
    M:UpdateTab()
    Align()
end

local function Detach()
    if win then win:Hide() end
    M:UpdateTab()
end

-- The game opens and closes its small map by itself when you change zones.
-- The panel should only open and close when you say so: the last state
-- you chose is kept and put back for a moment after each zone change.
local wantOpen      -- nil until known
local HookMap       -- below
local zoneUntil = 0 -- changes before this time came from the zone change

-- The game reopens its small map on every zone and sub-zone change (walking
-- through a city) while its own "map is open" setting is on, and plays the
-- open and close sounds each time it gets closed again. So a close by the
-- panel turns that setting off too, and an open turns it back on.
local function SetGameWantsMap(on)
    local v = on and "1" or "0"
    if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, "showBattlefieldMinimap", v)
    elseif SetCVar then pcall(SetCVar, "showBattlefieldMinimap", v) end
end

-- The panel only opens when you open it (the UB button, Shift+M, the
-- settings, a queue that pops, a test). Anything else that shows the
-- game's map while you have it closed is undone at once. Closing it (also
-- with Escape) counts as your choice, except right after a zone change.
local function NoteState()
    if switching or solo then return end
    if map and not map:IsShown() and GetTime() > zoneUntil then wantOpen = false; SetGameWantsMap(false) end
end

-- The panel on its own (outside a battleground)
local function ShowSolo()
    if not (M.enabled and UBG.Art) then return end
    if not win then Create() end
    solo = true
    win:SetFrameStrata(STRATA)
    for f in pairs(saved) do
        f:SetFrameStrata(STRATA)
        f:SetFrameLevel(win:GetFrameLevel() + 5)
    end
    win:SetAlpha(1)
    win:Show()
    Dock()
    Layout()
    M:UpdateTab()
end

local function HideSolo()
    if not solo then return end
    solo = false
    if win and not (map and map:IsShown()) then win:Hide() end
    M:UpdateTab()
end

-- Hides the game's map without that counting as closing the panel.
local function HideMapQuietly()
    if not (map and map:IsShown()) then return end
    SetGameWantsMap(false)
    switching = true
    map:Hide()
    switching = false
end

local function GuardShow()
    if map and map:IsShown() and (wantOpen == false or (wantOpen and Outside())) then
        HideMapQuietly()
        if wantOpen then ShowSolo() end
        return true
    end
end

-- Puts the panel in the state you chose: with the map inside a
-- battleground, on its own outside.
local function KeepState()
    if wantOpen == nil then return end
    local wantMap = wantOpen and not Outside()
    if wantMap then
        if not map and LoadGameMap() then HookMap() end
        if map and not map:IsShown() then
            SetGameWantsMap(true)
            map:Show()
        end
    else
        HideMapQuietly()
    end
    if wantOpen and Outside() then ShowSolo() else HideSolo() end
    ApplyMapLook()
end

local zoneEvents = CreateFrame("Frame")
-- only real zone changes: the sub-zone events fire all the time inside a
-- battleground and made the panel come back after you closed it
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
    zoneEvents:RegisterEvent(e)
end
zoneEvents:SetScript("OnEvent", function()
    if not M.enabled then return end
    zoneUntil = GetTime() + 2
    KeepState()
    for _, t in ipairs({ 0.1, 0.5, 1, 1.9 }) do C_Timer.After(t, KeepState) end
end)

-- Shift+M (the game's own toggle) is always your choice
if hooksecurefunc and ToggleBattlefieldMap then
    hooksecurefunc("ToggleBattlefieldMap", function()
        if BattlefieldMapFrame then wantOpen = BattlefieldMapFrame:IsShown() end
    end)
end

local hookedMap = false
function HookMap()
    if hookedMap or not BattlefieldMapFrame then return end
    hookedMap = true
    map = BattlefieldMapFrame
    map:HookScript("OnShow", function()
        Attach()
        -- Closed by you: keep it invisible right away, so a show by the
        -- game doesn't flash on screen for a frame before it closes again
        local hidden = wantOpen == false or Outside()
        local oldAlpha
        if hidden then
            oldAlpha = map:GetAlpha()
            map:SetAlpha(0)
            if win then win:SetAlpha(0) end
        end
        -- a frame later (Shift+M marks it as yours only after it opened):
        -- opened by the game, not by you, closes again
        C_Timer.After(0, function()
            GuardShow()
            if hidden then
                map:SetAlpha(oldAlpha or 1)
                if win then win:SetAlpha(1) end
            end
        end)
    end)
    map:HookScript("OnHide", function()
        NoteState()
        if not solo then Detach() end
    end)
    -- /ubg sounds: note each open and close of the map too
    local function NoteMap(what)
        if GetTime() <= (UBG.soundDebugUntil or 0) then
            pcall(function()
                local where = debugstack and debugstack(3, 10, 0) or "?"
                where = where:gsub("Interface[/\\]AddOns[/\\]", ""):gsub("\n", " | ")
                UBG:Log(string.format("Map %s (wanted open %s, map part %s, alpha %.2f) from %s", what,
                    tostring(wantOpen), tostring(M.db.showMap), map:GetAlpha() or -1, where))
            end)
        end
    end
    map:HookScript("OnShow", function() NoteMap("shown") end)
    map:HookScript("OnHide", function() NoteMap("hidden") end)
    if wantOpen == nil then wantOpen = map:IsShown() end
    map:HookScript("OnSizeChanged", function() if win and win:IsShown() then Layout() end end)
    if map.BorderFrame then
        -- the game shows the border again on its own now and then
        map.BorderFrame:HookScript("OnShow", function() if M.enabled then SetBorder(false) end end)
    end
    -- the game's opacity option sets the border's and the map's alpha again
    if map.RefreshAlpha and hooksecurefunc then hooksecurefunc(map, "RefreshAlpha", ApplyMapLook) end
    M:ApplyScale()
    if map:IsShown() then Attach() end
end

-- The game's own map options (the ones in the right-click menu of its tab),
-- kept in the game's BattlefieldMapOptions.
function M:GameOptions()
    LoadGameMap()
    HookMap()
    return type(BattlefieldMapOptions) == "table" and BattlefieldMapOptions or nil
end

function M:SetGameOption(key, value)
    local o = self:GameOptions()
    if not o then return end
    o[key] = value
    if not map then return end
    if key == "showPlayers" and map.UpdateUnitsVisibility then pcall(map.UpdateUnitsVisibility, map)
    elseif key == "opacity" and map.RefreshAlpha then pcall(map.RefreshAlpha, map) end
    ApplyMapLook()
end

function M:Open()
    wantOpen = true
    if Outside() then
        HideMapQuietly()
        ShowSolo()
        return
    end
    if not LoadGameMap() then return end
    HookMap()
    wantOpen = true
    SetGameWantsMap(true)
    map:Show()
end

function M:IsOpen()
    if solo and win and win:IsShown() then return true end
    return map and map:IsShown() and true or false
end

function M:Close()
    wantOpen = false
    SetGameWantsMap(false)
    HideSolo()
    if map then map:Hide() end
end

function M:Toggle()
    if self:IsOpen() then
        self:Close()
        return
    end
    wantOpen = true -- you asked for it
    if Outside() then self:Open(); return end
    if ToggleBattlefieldMap and pcall(ToggleBattlefieldMap) and BattlefieldMapFrame and BattlefieldMapFrame:IsShown() then
        HookMap()
    else
        self:Open()
    end
end

---------------------------------------------------------------------------
-- The button on the left edge
---------------------------------------------------------------------------

local function CreateTab()
    local Art, L = UBG.Art, UBG.L
    tab = CreateFrame("Button", "UltimateBattlegroundsMapTab", UIParent)
    tab:SetSize(34, 34)
    tab:SetFrameStrata(STRATA) -- on top of the panel's corner
    tab:SetFrameLevel(60)
    tab:SetClampedToScreen(true)
    if Art then
        local art = Art.ArtFrame(tab, "Panel", 10)
        art:SetAllPoints()
        art:SetFrameLevel(tab:GetFrameLevel())
    else
        UBG:AddBackdrop(tab, 0.6)
    end
    local icon = tab:CreateTexture(nil, "OVERLAY")
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER")
    icon:SetTexture(UBG.EMBLEM)
    local hl = tab:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 3, -3)
    hl:SetPoint("BOTTOMRIGHT", -3, 3)
    hl:SetColorTexture(1, 0.82, 0, 0.15)
    -- Shift + drag moves it anywhere on the screen, and the panel with it
    tab:SetMovable(true)
    tab:RegisterForDrag("LeftButton")
    tab:SetScript("OnDragStart", function() M:StartDrag() end)
    tab:SetScript("OnDragStop", function() M:StopDrag() end)
    tab:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    tab:SetScript("OnClick", function(_, button)
        if tab.dragging then return end
        if button == "RightButton" and IsShiftKeyDown() then
            -- back to the default size (the corner grip changes it)
            M.db.scale = 1
            M:ApplyScale()
            if UBG.RefreshSettings then UBG:RefreshSettings() end
        elseif button == "RightButton" then
            -- shows / hides the map, which is only there in a battleground
            if not Outside() then M:SetShowMap(not M.db.showMap) end
        else
            M:Toggle()
        end
    end)
    tab:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        L = UBG.L
        GameTooltip:AddLine("Ultimate BGs", 1, 0.82, 0)
        -- outside a battleground there is no map to show or hide
        GameTooltip:AddLine(Outside() and L.MW_TAB_TIP_OUT or L.MW_TAB_TIP, 1, 1, 1, true)
        GameTooltip:AddLine(L.MW_TAB_TIP_RESET, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
    tab:Hide()

    -- The PvP gear button next to it (outside a battleground, panel open):
    -- the rank 14 helm of your faction. Switches the panel between the
    -- queues and the gear you can buy with honor and marks.
    local gb = CreateFrame("Button", "UltimateBattlegroundsGearTab", UIParent)
    gb:SetSize(34, 34)
    gb:SetFrameStrata(STRATA)
    gb:SetFrameLevel(60)
    gb:SetPoint("LEFT", tab, "RIGHT", 2, 0)
    if Art then
        local art = Art.ArtFrame(gb, "Panel", 10)
        art:SetAllPoints()
        art:SetFrameLevel(gb:GetFrameLevel())
    else
        UBG:AddBackdrop(gb, 0.6)
    end
    gb.icon = gb:CreateTexture(nil, "OVERLAY")
    gb.icon:SetSize(24, 24)
    gb.icon:SetPoint("CENTER")
    gb.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    gb.on = gb:CreateTexture(nil, "OVERLAY", nil, 2)
    gb.on:SetPoint("TOPLEFT", 3, -3)
    gb.on:SetPoint("BOTTOMRIGHT", -3, 3)
    gb.on:SetColorTexture(1, 0.82, 0, 0.22)
    gb.on:SetBlendMode("ADD")
    local ghl = gb:CreateTexture(nil, "HIGHLIGHT")
    ghl:SetPoint("TOPLEFT", 3, -3)
    ghl:SetPoint("BOTTOMRIGHT", -3, 3)
    ghl:SetColorTexture(1, 0.82, 0, 0.15)
    -- In a battleground the gear opens out of combat only: the clickable
    -- chat / target buttons over the battleground parts can't be moved
    -- away in combat and would sit over the gear list.
    local function Blocked() return UBG.bg ~= nil and not UBG.gearMode and InCombatLockdown() end
    gb:SetScript("OnClick", function()
        if Blocked() then return end
        local g = UBG.modules.Gear
        if g and g.Toggle then g.Toggle() end
    end)
    gb:SetScript("OnEnter", function(self)
        local L = UBG.L
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.GEAR_TITLE, 1, 0.82, 0)
        local back = UBG.bg ~= nil and L.GEAR_TIP_BACK_BG or L.GEAR_TIP_BACK
        GameTooltip:AddLine(UBG.gearMode and back or L.GEAR_TIP, 1, 1, 1, true)
        if Blocked() then GameTooltip:AddLine(L.GEAR_COMBAT, 1, 0.3, 0.3, true) end
        GameTooltip:Show()
    end)
    gb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    gb:Hide()
    M.gearTab = gb
end

function M:StartDrag()
    if not (tab and IsShiftKeyDown()) then return end
    tab.dragging = true
    tab:StartMoving()
    tab:SetScript("OnUpdate", Align) -- the panel follows while dragging
    GameTooltip:Hide()
end

function M:StopDrag()
    if not (tab and tab.dragging) then return end
    tab:StopMovingOrSizing()
    tab:SetScript("OnUpdate", nil)
    local cx, cy = tab:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if cx and ux then self.db.tabPoint = { cx - ux, cy - uy } end
    self:UpdateTab()
    Align()
    C_Timer.After(0, function() tab.dragging = false end)
end

function M:UpdateTab()
    if not tab then return end
    tab:ClearAllPoints()
    local p = self.db.tabPoint
    if p then
        tab:SetPoint("CENTER", UIParent, "CENTER", p[1], p[2])
    else
        tab:SetPoint("LEFT", UIParent, "LEFT", 0, 0)
    end
    local open = win and win:IsShown()
    -- always there (it toggles the panel, it doesn't go away with it)
    tab:SetShown(self.enabled and (open or self.db.tab) or false)
    local gb = self.gearTab
    if gb then
        local g = UBG.modules.Gear
        local show = self.enabled and open and g and g.enabled and true or false
        if show then
            local helm = UBG.PlayerFaction() == "Horde" and "Interface\\Icons\\Achievement_PVP_H_14"
                or "Interface\\Icons\\Achievement_PVP_A_14"
            gb.icon:SetTexture(helm)
            gb.on:SetShown(UBG.gearMode and true or false)
        end
        gb:SetShown(show)
    end
end

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, _, name)
    if name == "Blizzard_BattlefieldMap" then HookMap() end
end)

function M:ApplySettings()
    self:UpdateTab()
    ApplyMapLook()
    if win and win:IsShown() then
        Dock()
        Layout()
    end
end

function M:Enable()
    self.db.hideRaid = false -- never kept over a login or /reload
    if not tab then CreateTab() end
    events:RegisterEvent("ADDON_LOADED")
    HookMap()
    if not self.bgHooked then
        self.bgHooked = true
        -- every battleground (and every login / reload) starts with the raid
        -- frames shown: hide them again with the button when you want
        -- inside: map and buttons; outside: only the queues (see Outside)
        local function Refresh()
            KeepState()
            ApplyMapLook()
            if win and win:IsShown() then Layout(); Align() end
        end
        M.RefreshLook = Refresh
        UBG:On("BG_ENTER", function(bg)
            M.db.hideRaid = false; M:UpdateTab(); ApplyRaid(); Refresh()
            -- zoning into a battleground opens the panel with the map (not
            -- after a /reload: then it stays as you left it)
            if not (bg and bg.reload) then
                wantOpen = true
                if not M.db.showMap then M:SetShowMap(true) end
                KeepState()
            end
        end)
        UBG:On("BG_LEAVE", function() M.db.hideRaid = false; M:UpdateTab(); ApplyRaid(); Refresh() end)
    end
    self:UpdateTab()
    -- The timer, flags, bases, towers and stats live in the panel only:
    -- they show when the panel is open, never loose on the screen.
    if UBG.Art and not win then Create() end
    self:ApplyScale()
    Dock()
    Attach()
end

function M:Disable()
    events:UnregisterAllEvents()
    solo = false
    Detach()
    Undock() -- without the panel the frames stand on their own again
    if map and map.ubgStrata then map:SetFrameStrata(map.ubgStrata); map.ubgStrata = nil end
    if map then map:SetScale(1) end
    SetBorder(true)
    SetMapVisible(true)
    if tab then tab:Hide() end
    local keep = M.db.hideRaid; M.db.hideRaid = false; ApplyRaid(); M.db.hideRaid = keep
end

function M:SetTest(on)
    self.testing = on
    self:UpdateTab() -- the settings open the panel for every test
    if self.RefreshLook then self.RefreshLook() end
end

UBG:RegisterModule("MapWindow", M)
