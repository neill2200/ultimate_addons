----------------------------------------------------------------------
-- UP: Addons
-- Bundles the minimap buttons of other addons into one clickable popup.
-- Finds LibDBIcon buttons and other buttons parented to the Minimap,
-- lets you click them from the popup and optionally hides the originals.
----------------------------------------------------------------------
local ADDON = ...
local ns = UltimatePanel   -- shared with the core addon (Ultimate Panel)
local L = ns.L

local A = {
    key = "addons",
    name = "UP: Addons",
    order = 11,
    defaultArea = "RIGHT",
    icon = "Interface\\Icons\\INV_Misc_Gear_01",
    tooltipBar = true,
    tooltipSide = true,
}
ns.Addons = A

local function Cfg()
    if not ns.db then return end
    ns.db.addons = ns.db.addons or {}
    ns.db.addons.hidden = ns.db.addons.hidden or {}
    return ns.db.addons
end

---------------------------------------------------------------- Finding the buttons
-- Blizzard's own minimap children are never collected
local BLIZZ = {
    MinimapBackdrop = true, MinimapZoomIn = true, MinimapZoomOut = true, MiniMapTracking = true,
    MiniMapTrackingButton = true, MiniMapMailFrame = true, MiniMapMailIcon = true, GameTimeFrame = true,
    MiniMapWorldMapButton = true, MinimapToggleButton = true, MiniMapBattlefieldFrame = true,
    MiniMapLFGFrame = true, MinimapZoneTextButton = true, MiniMapInstanceDifficulty = true,
    MiniMapChallengeMode = true, MinimapCluster = true, MiniMapRecordingButton = true,
    MiniMapVoiceChatFrame = true, MiniMapPing = true, MinimapNorthTag = true, MiniMapMailBorder = true,
    QueueStatusButton = true, QueueStatusMinimapButton = true, ExpansionLandingPageMinimapButton = true,
    GarrisonLandingPageMinimapButton = true, MinimapPing = true, TimeManagerClockButton = true,
}

local function Safe(fn, ...)
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end

local function IsSecret(v) return issecretvalue and issecretvalue(v) end

local entries, byKey = {}, {}     -- list of { key, name, button, tex, coords }
local ours = {}                   -- buttons that we hid ourselves

local SKIP_TEX = { "border", "highlight", "background", "ring", "overlay", "shadow", "mask" }
-- Blizzard's minimap button border / background / highlight textures (file ids)
local SKIP_ID = { [136430] = true, [136467] = true, [136477] = true, [136431] = true }
-- buttons whose icon texture can't be read from the frame (masked textures report the mask instead)
local KNOWN_ICON = {
    BetterQuestEnhancerMinimapButton = "Interface\\AddOns\\BetterQuestEnhancer\\Media\\MinimapIcon",
    UltimatePanelMinimapButton = "Interface\\AddOns\\UltimatePanel\\Media\\UPMinimap",
    UltimateQuestMinimapButton = "Interface\\AddOns\\UltimateQuest\\Media\\MinimapIcon",
}

local function GoodTex(tex)
    if tex == nil or IsSecret(tex) then return false end
    if type(tex) == "number" then return not SKIP_ID[tex] end
    if type(tex) == "string" then
        local low = tex:lower()
        for _, w in ipairs(SKIP_TEX) do if low:find(w, 1, true) then return false end end
        return true
    end
    return false
end

local function IconOf(btn)
    local name = btn.GetName and btn:GetName()
    if name and KNOWN_ICON[name] then return KNOWN_ICON[name], {} end
    -- LibDBIcon: the data object knows its icon
    local obj = btn.dataObject
    if obj and GoodTex(obj.icon) then return obj.icon, {} end
    local t
    for _, k in ipairs({ "icon", "Icon", "texture", "Texture" }) do
        local r = btn[k]
        if type(r) == "table" and r.GetTexture and GoodTex(Safe(r.GetTexture, r)) then t = r break end
    end
    if not t and name then
        for _, suffix in ipairs({ "Icon", "_Icon", "Texture" }) do
            local r = _G[name .. suffix]
            if type(r) == "table" and r.GetTexture and GoodTex(Safe(r.GetTexture, r)) then t = r break end
        end
    end
    if not t then
        for _, r in ipairs({ btn:GetRegions() }) do
            if r.GetObjectType and r:GetObjectType() == "Texture" and GoodTex(Safe(r.GetTexture, r)) then t = r break end
        end
    end
    if not t then return end
    return Safe(t.GetTexture, t), { Safe(t.GetTexCoord, t) }
end

-- "UltimateQuestMinimapButton" -> "Ultimate Quest"
local function CleanName(name)
    local n = name:gsub("^LibDBIcon10_", "")
    for _, w in ipairs({ "[Mm]ini[Mm]ap", "[Bb]utton", "[Ii]con", "[Ff]rame", "[Ll]auncher" }) do n = n:gsub(w, "") end
    n = n:gsub("[_%-]+", " "):gsub("(%l)(%u)", "%1 %2"):gsub("%s+", " ")
    n = n:match("^%s*(.-)%s*$")
    if n == "" then n = name end
    return n
end

local function AddEntry(key, name, btn)
    if byKey[key] then return end
    local tex, coords = IconOf(btn)
    local e = { key = key, name = name, button = btn, tex = tex, coords = coords }
    byKey[key] = e
    entries[#entries + 1] = e
end

local function Scan()
    wipe(entries); wipe(byKey)
    -- LibDBIcon buttons (most addons)
    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    if lib then
        local list = Safe(function() return lib:GetButtonList() end) or {}
        for _, name in ipairs(list) do
            local btn = Safe(function() return lib:GetMinimapButton(name) end)
            if btn then
                local obj = btn.dataObject
                AddEntry("lib:" .. name, CleanName((obj and (obj.label or obj.text)) or name), btn)
            end
        end
    end
    -- plain buttons attached to the Minimap
    local parents = { Minimap, MinimapBackdrop, MinimapCluster }
    for _, parent in ipairs(parents) do
        if parent and parent.GetChildren then
            for _, child in ipairs({ parent:GetChildren() }) do
                local name = child.GetName and child:GetName()
                if name and not BLIZZ[name] and not name:find("^UltimatePanel")
                   and child.IsObjectType and child:IsObjectType("Button")
                   and (child:IsShown() or ours[child] or name:find("^LibDBIcon10_"))
                   and (name:lower():find("minimap") or name:lower():find("mmb") or name:lower():find("icon")) then
                    local w = child:GetWidth()
                    local lname = name:match("^LibDBIcon10_(.+)$")
                    if w and w > 8 and w < 64 then
                        if lname then
                            local obj = child.dataObject
                            AddEntry("lib:" .. lname, CleanName((obj and (obj.label or obj.text)) or lname), child)
                        else
                            AddEntry("frame:" .. name, CleanName(name), child)
                        end
                    end
                end
            end
        end
    end
    -- the button of Ultimate Panel itself: it moves from the minimap into the popup (the first time),
    -- clicking it there opens the settings
    local own = _G.UltimatePanelMinimapButton
    if own then
        AddEntry("frame:UltimatePanelMinimapButton", "Ultimate Panel", own)
        local c = Cfg()
        if c and not c.ownMoved then
            c.ownMoved = true
            c.hidden["frame:UltimatePanelMinimapButton"] = true
        end
    end
    table.sort(entries, function(a, b) return a.name:lower() < b.name:lower() end)
end

---------------------------------------------------------------- Hiding the originals
local hooked = {}
local function Apply()
    local c = Cfg()
    if not c then return end
    local active = ns.IsFeatureShown(A)
    for _, e in ipairs(entries) do
        local btn = e.button
        if not hooked[btn] then
            hooked[btn] = true
            btn:HookScript("OnShow", function(self)
                local cc = Cfg()
                if cc and ours[self] and ns.IsFeatureShown(A) and cc.hidden[ours[self]] then self:Hide() end
            end)
        end
        if active and c.hidden[e.key] then
            ours[btn] = e.key
            if btn:IsShown() then btn:Hide() end
        elseif ours[btn] then
            ours[btn] = nil
            btn:Show()
        end
    end
end

local function Rescan()
    Scan()
    Apply()
end

---------------------------------------------------------------- Panel entry
function A.GetText()
    Scan()
    local n = #entries
    if n == 0 then return "|cff8888880|r" end
    return tostring(n)
end
A.GetSideText = A.GetText

function A.Tooltip(_, tt)
    tt:AddLine("UP: Addons", 1, 0.82, 0)
    Scan()
    if #entries == 0 then
        tt:AddLine(L["No addon minimap buttons found."], 0.7, 0.7, 0.7)
        return
    end
    for _, e in ipairs(entries) do
        local line = e.tex and ("|T" .. tostring(e.tex) .. ":14|t " .. e.name) or e.name
        tt:AddLine(line, 1, 1, 1)
    end
    tt:AddLine(L["Click to show the addon buttons"], 0.7, 0.7, 0.7)
end

---------------------------------------------------------------- Popup
local pop, popCatcher
local COLS, SIZE, PAD = 6, 34, 6

local function HidePop()
    if pop then pop:Hide() end
    if popCatcher then popCatcher:Hide() end
end

local function Trigger(e, mouse)
    local btn = e.button
    local fn = btn:GetScript("OnClick")
    local ok
    if fn then
        ok = pcall(fn, btn, mouse, false)
    else
        local up = btn:GetScript("OnMouseUp")
        if up then ok = pcall(up, btn, mouse) else ok = pcall(btn.Click, btn, mouse) end
    end
end

local function Hover(slot)
    local e = slot.entry
    GameTooltip:SetOwner(slot, "ANCHOR_RIGHT")
    local obj = e.button.dataObject
    local shown
    if obj and obj.OnTooltipShow then
        shown = pcall(obj.OnTooltipShow, GameTooltip)
    end
    if not shown then GameTooltip:AddLine(e.name, 1, 0.82, 0) end
    GameTooltip:AddLine(L["Left-click and right-click work like the minimap button."], 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function BuildPop()
    -- invisible full-screen layer behind the window: a click anywhere else closes it
    popCatcher = CreateFrame("Button", nil, UIParent)
    popCatcher:SetAllPoints(UIParent)
    popCatcher:SetFrameStrata("FULLSCREEN")
    popCatcher:RegisterForClicks("AnyUp", "AnyDown")
    popCatcher:SetScript("OnClick", HidePop)
    popCatcher:Hide()
    pop = ns.NewFrame("UltimatePanelAddonsMenu", UIParent)
    pop:SetFrameStrata("FULLSCREEN_DIALOG")
    ns.Skin(pop, "flat")
    -- closes when you click one of the addon buttons, on Esc, or on another click on the panel entry
    tinsert(UISpecialFrames, "UltimatePanelAddonsMenu")
    pop.slots = {}
    pop.empty = pop:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    pop.empty:SetPoint("CENTER")
end

local function Slot(i)
    local s = pop.slots[i]
    if s then return s end
    s = CreateFrame("Button", nil, pop)
    s:SetSize(SIZE, SIZE)
    s:RegisterForClicks("AnyUp")
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetPoint("TOPLEFT", 3, -3)
    s.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    local hl = s:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.2)
    s:SetScript("OnEnter", Hover)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    s:SetScript("OnClick", function(self, mouse)
        local e = self.entry
        if e then Trigger(e, mouse) end
        GameTooltip:Hide()
        HidePop()
    end)
    pop.slots[i] = s
    return s
end

local function ShowPop(anchor)
    if not pop then BuildPop() end
    Scan()
    local n = #entries
    for _, s in ipairs(pop.slots) do s:Hide() end
    if n == 0 then
        pop.empty:SetText(L["No addon minimap buttons found."])
        pop.empty:Show()
        pop:SetSize(pop.empty:GetStringWidth() + 24, 36)
    else
        pop.empty:Hide()
        local cols = math.min(n, COLS)   -- grows with the icons, up to 6 per row
        local rows = math.ceil(n / COLS)
        pop:SetSize(PAD * 2 + cols * SIZE, PAD * 2 + rows * SIZE)
        for i, e in ipairs(entries) do
            local s = Slot(i)
            s.entry = e
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", PAD + ((i - 1) % COLS) * SIZE, -PAD - math.floor((i - 1) / COLS) * SIZE)
            if e.tex then
                s.icon:SetTexture(e.tex)
                if e.coords and #e.coords == 8 then s.icon:SetTexCoord(unpack(e.coords)) else s.icon:SetTexCoord(0, 1, 0, 1) end
            else
                s.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                s.icon:SetTexCoord(0, 1, 0, 1)
            end
            s:Show()
        end
    end
    pop:ClearAllPoints()
    local _, cy = anchor:GetCenter()
    if cy and cy < UIParent:GetHeight() / 2 then
        pop:SetPoint("BOTTOM", anchor, "TOP", 0, 4)
    else
        pop:SetPoint("TOP", anchor, "BOTTOM", 0, -4)
    end
    popCatcher:Show()
    pop:Show()
end

function A.OnClick(_, btn)
    if pop and pop:IsShown() then HidePop() return end
    if A.button then ShowPop(A.button) end
end

---------------------------------------------------------------- Settings
function A.BuildSettings()
    local e = {}
    local c = Cfg()
    Scan()
    e[#e + 1] = { kind = "label", text = L["Hide from the minimap:"] }
    if #entries == 0 then
        e[#e + 1] = { kind = "label", indent = 1, text = L["No addon minimap buttons found."] }
        return e
    end
    for _, en in ipairs(entries) do
        local key = en.key
        e[#e + 1] = {
            kind = "check", indent = 1, text = en.name,
            checked = c and c.hidden[key] and true or false,
            func = function()
                c.hidden[key] = not c.hidden[key] or nil
                Apply()
                ns.Refresh()
            end,
        }
    end
    return e
end

-- /up addons : prints what the addon found (for troubleshooting)
function A.Debug()
    Scan()
    print("|cff33ccffUP addons:|r " .. #entries .. " button(s)")
    for _, e in ipairs(entries) do
        local b = e.button
        local regions = {}
        for _, r in ipairs({ b:GetRegions() }) do
            if r.GetObjectType and r:GetObjectType() == "Texture" then
                regions[#regions + 1] = tostring(Safe(r.GetTexture, r))
            end
        end
        print(string.format("  %s | name=%s | frame=%s | shown=%s | tex=%s (%s) | coords=%d",
            e.key, e.name, tostring(b:GetName()), tostring(b:IsShown()), tostring(e.tex), type(e.tex), e.coords and #e.coords or 0))
        print("    regions: " .. table.concat(regions, ", "))
    end
end

---------------------------------------------------------------- Events
-- addons create their minimap buttons late, so scan a few times after login
local function Later()
    for _, t in ipairs({ 1, 4, 10 }) do C_Timer.After(t, Rescan) end
end
ns.RegisterEvent("PLAYER_ENTERING_WORLD", Later)
ns.RegisterEvent("ADDON_LOADED", function() C_Timer.After(1, Rescan) end)

local lastText
local acc = 0
local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 2 then return end
    acc = 0
    if not ns.ready or not ns.IsFeatureShown(A) then return end
    local text = A.GetText()
    if text ~= lastText then
        lastText = text
        ns.Refresh()
    end
end)

ns.RegisterFeature(A)
