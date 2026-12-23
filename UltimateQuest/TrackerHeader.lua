-- Ultimate Quest - tracker header
-- Optional: hides the "All Objectives" bar at the top of the objective
-- tracker. The sections below it ("Quests" and so on) are not touched.

local _, ns = ...
local try = ns.try

local hooked = {}

local function Header()
    local frame = _G.ObjectiveTrackerFrame
    if type(frame) ~= "table" then return nil end
    return frame.Header or frame.HeaderMenu
end

local function Apply()
    local header = Header()
    if not header or not ns.db then return end
    if ns.db.hideTrackerHeader then
        if header.Hide then header:Hide() end
    elseif header.Show and not header:IsShown() then
        header:Show()
    end
end

local function Hook(header)
    if hooked[header] then return end
    hooked[header] = true
    -- the tracker shows its header again on every layout pass
    for _, method in ipairs({ "Show", "SetShown" }) do
        if type(header[method]) == "function" then
            hooksecurefunc(header, method, function(self)
                if ns.db and ns.db.hideTrackerHeader and self:IsShown() then self:Hide() end
            end)
        end
    end
end

local function Setup()
    local header = Header()
    if header then Hook(header) end
    Apply()
end

ns:OnInitialize(function()
    pcall(ns.RegisterEvent, ns, "PLAYER_ENTERING_WORLD", function()
        C_Timer.After(1, function() pcall(Setup) end)
    end)
    ns:On("SETTING_CHANGED", function(key)
        if key == "hideTrackerHeader" then pcall(Setup) end
    end)
    C_Timer.After(2, function() pcall(Setup) end)
end)

-- /uq tracker: lists what the quest tracker is made of (names only), so that
-- features built on it can be matched to this client.
local function Keys(t, filter)
    local out = {}
    if type(t) ~= "table" then return tostring(t) end
    for k, v in pairs(t) do
        if type(k) == "string" and (not filter or filter(k, v)) then out[#out + 1] = k .. (type(v) == "function" and "()" or "") end
    end
    table.sort(out)
    return table.concat(out, " ")
end

function ns.TrackerDump()
    local mod = _G.QuestObjectiveTracker
    ns:Print("tracker: QuestObjectiveTracker is " .. type(mod))
    if type(mod) ~= "table" then return end
    print("  module: " .. Keys(mod))
    local shown = 0
    for k, v in pairs(mod) do
        if type(v) == "table" and (tostring(k):lower():find("block") or tostring(k):lower():find("pool")) and shown < 4 then
            shown = shown + 1
            print("  module." .. tostring(k) .. ": " .. Keys(v))
        end
    end
    print(("  collapse: hooked=%s blocksSeen=%s error=%s"):format(tostring(ns.collapseHooked), tostring(ns.collapseSeen), tostring(ns.collapseErr)))
    local block
    if mod.EnumerateActiveBlocks then
        pcall(function() for b in mod:EnumerateActiveBlocks() do block = block or b end end)
    end
    if not block and mod.usedBlocks then
        for _, byTemplate in pairs(mod.usedBlocks) do
            if type(byTemplate) == "table" then
                for _, b in pairs(byTemplate) do block = block or b end
            end
        end
    end
    if block then
        print("  a quest block: " .. Keys(block))
        if type(block.lines) == "table" then
            local n, first = 0, nil
            for _, l in pairs(block.lines) do n = n + 1; first = first or l end
            print(("  block.lines: %d lines; a line: %s"):format(n, Keys(first)))
        end
        print(("  block.id=%s, block height=%s, header text height=%s"):format(tostring(block.id),
            tostring(block.GetHeight and block:GetHeight()), tostring(block.HeaderText and block.HeaderText.GetHeight and block.HeaderText:GetHeight())))
    else
        print("  no block found (track a quest first)")
    end
end

-- Per-quest collapse: every quest in the tracker gets a small +/- button on
-- its title. Collapsed quests show only the title. The state is saved.
local collapseHooked = false

local function Collapsed(id)
    return ns.db and ns.db.collapsedQuests and ns.db.collapsedQuests[id]
end

local function ButtonFor(block)
    if block.uqCollapse then return block.uqCollapse end
    local b = CreateFrame("Button", nil, block)
    b:SetSize(24, 20)
    b:SetPoint("TOPLEFT", block, "TOPLEFT", 0, 0)
    b:SetFrameLevel(block:GetFrameLevel() + 5)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    do local f, size, flags = b.text:GetFont(); if f then b.text:SetFont(f, (size or 14) + 3, flags) end end
    b.text:SetPoint("CENTER")
    b:SetScript("OnClick", function(self)
        local id = self.questID
        if not id or not ns.db then return end
        ns.db.collapsedQuests = ns.db.collapsedQuests or {}
        ns.db.collapsedQuests[id] = (not ns.db.collapsedQuests[id]) or nil
        local mod = _G.QuestObjectiveTracker
        if mod then
            pcall(function()
                if mod.MarkDirty then mod:MarkDirty() end
                if mod.Update then mod:Update() end
            end)
        end
    end)
    block.uqCollapse = b
    return b
end

-- Where the last line of the (possibly wrapped) title ends: x from the left
-- edge of the title, y downwards (<= 0) from its top. A second FontString with
-- the same font measures the words, because GetStringWidth gives only the
-- width of the whole title.
local measure
local function EndOfTitle(ht)
    local maxW = ht:GetWidth() or 0
    local text = ht:GetText()
    if type(text) ~= "string" or issecretvalue and issecretvalue(text) or maxW <= 0 then
        return math.min(ht:GetStringWidth() or 0, maxW - 20), 0
    end
    if not measure then
        measure = UIParent:CreateFontString(nil, "OVERLAY")
        measure:Hide()
    end
    local font, size, flags = ht:GetFont()
    if font then measure:SetFont(font, size or 12, flags) end
    measure:SetWordWrap(false)
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    measure:SetText("Ag")
    local lineH = math.max(measure:GetStringHeight() or 12, 1)
    local line, lines = "", 1
    for word in plain:gmatch("%S+") do
        local try = line == "" and word or (line .. " " .. word)
        measure:SetText(try)
        if line ~= "" and measure:GetStringWidth() > maxW then
            lines = lines + 1
            line = word
        else
            line = try
        end
    end
    measure:SetText(line)
    local w = measure:GetStringWidth() or 0
    -- never run into the item / quest icon at the right edge
    w = math.min(w, maxW - 22)
    return w, -(lines - 1) * lineH
end

local function ApplyBlock(block, enabled)
    local id = block.id
    local btn = block.uqCollapse
    if not enabled or type(id) ~= "number" then
        if btn then btn:Hide() end
        -- the feature is off: bring back anything that was collapsed
        if block.uqCollapsedApplied then
            block.uqCollapsedApplied = nil
            if block.ForEachUsedLine then
                pcall(block.ForEachUsedLine, block, function(line) line:Show() end)
            end
            if block.uqFullHeight then block:SetHeight(block.uqFullHeight) end
            block.uqFullHeight = nil
        end
        return
    end
    btn = ButtonFor(block)
    if btn.questID ~= id then block.uqCollapsedApplied = nil; block.uqFullHeight = nil end
    btn.questID = id
    -- sits right behind the title, so it never covers the quest icon or the item button
    local ht = block.HeaderText
    if ht and ht.GetStringWidth then
        local x, y = EndOfTitle(ht)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", ht, "TOPLEFT", x + 2, y + 4)
    end
    local collapsed = Collapsed(id)
    btn.text:SetText(collapsed and "+" or "-")
    btn:Show()
    if collapsed and block.ForEachUsedLine then
        if not block.uqCollapsedApplied then
            block.uqFullHeight = block.height or block:GetHeight()
            block.uqCollapsedApplied = true
        end
        pcall(block.ForEachUsedLine, block, function(line) line:Hide() end)
        local h = (block.HeaderText and block.HeaderText:GetHeight() or 12) + 6
        block:SetHeight(h)
    elseif block.uqCollapsedApplied then
        -- expanding again: bring the objective lines and the full height back
        block.uqCollapsedApplied = nil
        if block.ForEachUsedLine then
            pcall(block.ForEachUsedLine, block, function(line) line:Show() end)
        end
        if block.uqFullHeight then block:SetHeight(block.uqFullHeight) end
        block.uqFullHeight = nil
    end
end

local function ApplyAll()
    local mod = _G.QuestObjectiveTracker
    if type(mod) ~= "table" or not ns.db then return end
    -- The tracker holds protected item buttons: touching its blocks while in
    -- combat gets the game to block the tracker's own updates. Wait for the
    -- end of combat instead.
    if InCombatLockdown and InCombatLockdown() then ns.collapsePending = true return end
    local enabled = ns.db.collapseQuests ~= false
    local function Each(b)
        if type(b) == "table" and b.HeaderText then
            local ok, err = pcall(ApplyBlock, b, enabled)
            ns.collapseSeen = (ns.collapseSeen or 0) + 1
            if not ok then ns.collapseErr = tostring(err) end
        end
    end
    -- EnumerateActiveBlocks errors on this client; read the used blocks directly
    if type(mod.usedBlocks) == "table" then
        for _, byTemplate in pairs(mod.usedBlocks) do
            if type(byTemplate) == "table" then
                for _, blk in pairs(byTemplate) do Each(blk) end
            end
        end
    end
end

local function SetupCollapse()
    local mod = _G.QuestObjectiveTracker
    if collapseHooked or type(mod) ~= "table" then return end
    collapseHooked = true
    ns.collapseHooked = true
    for _, method in ipairs({ "EndLayout", "LayoutContents" }) do
        if type(mod[method]) == "function" then hooksecurefunc(mod, method, ApplyAll) end
    end
    ApplyAll()
    -- safety net: the tracker re-lays out on its own schedule
    C_Timer.NewTicker(0.5, function() pcall(ApplyAll) end)
    ns:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if ns.collapsePending then ns.collapsePending = nil; pcall(ApplyAll) end
    end)
end

ns:OnInitialize(function()
    pcall(ns.RegisterEvent, ns, "PLAYER_ENTERING_WORLD", function()
        C_Timer.After(1.5, function() pcall(SetupCollapse) end)
    end)
    C_Timer.After(2.5, function() pcall(SetupCollapse) end)
    ns:On("SETTING_CHANGED", function(key)
        if key == "collapseQuests" then
            pcall(ApplyAll)
            local mod = _G.QuestObjectiveTracker
            if mod and mod.MarkDirty then pcall(mod.MarkDirty, mod) end
        end
    end)
end)
