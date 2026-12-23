-- Ultimate Battlegrounds - Score
-- The game's own battleground score (flags captured, bases and resources,
-- reinforcements) shown at the top of the screen, moved into the map panel.
-- The game's frames keep running (hidden) and their icons and texts are
-- copied every half second, so it always shows exactly what the game shows,
-- also when the numbers are hidden from addons.

local _, UBG = ...

local M = {
    alwaysOn = true,
    defaults = {
        enabled = true,
        point = { "TOP", "TOP", 0, -90 },
    },
}

local frame
local ROW_H = 20
-- Two kinds of icons: the flags (Warsong Gulch) have a lot of empty space
-- around a small picture in the top of their texture, so they are drawn
-- bigger and a bit lower; the emblems (Arathi Basin, ...) fill theirs.
local FLAG = { size = 30, dy = -2, textX = 28 }
local EMBLEM = { size = 18, dy = 0, textX = 22 }
local function Kind(e)
    if e.crest then return EMBLEM end
    local name = string.lower(tostring(e.atlas or e.texture or ""))
    return name:find("flag") and FLAG or EMBLEM
end

local function Container()
    return _G.UIWidgetTopCenterContainerFrame
end

---------------------------------------------------------------------------
-- The game's display: invisible in a battleground (it keeps working)
---------------------------------------------------------------------------

local hiding = false
local function KeepHidden(f)
    if f.ubgScoreHook or not hooksecurefunc then return end
    f.ubgScoreHook = true
    hooksecurefunc(f, "SetAlpha", function(self, a)
        if hiding and a ~= 0 then self:SetAlpha(0) end
    end)
end

local function HideGame(hide)
    local c = Container()
    if not c then return end
    if hide then KeepHidden(c) end
    hiding = hide and true or false
    c:SetAlpha(hide and 0 or 1)
end

---------------------------------------------------------------------------
-- The panel part
---------------------------------------------------------------------------

local function Cell(i)
    local c = frame.cells[i]
    if c then return c end
    c = CreateFrame("Frame", nil, frame)
    c:SetHeight(ROW_H)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(FLAG.size, FLAG.size)
    -- the game's icons sit high in their texture: a bit lower lines them
    -- up with the numbers (the icon may stick out of the short row)
    c.icon:SetPoint("LEFT", 0, FLAG.dy)
    c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.text:SetPoint("LEFT", c, "LEFT", FLAG.textX, 0) -- centred on the row, not on the icon
    c.text:SetWordWrap(false)
    frame.cells[i] = c
    return c
end

local function Create()
    frame = CreateFrame("Frame", "UltimateBattlegroundsScore", UIParent)
    frame:SetSize(240, ROW_H + 2)
    UBG:AddBackdrop(frame, 0.45)
    frame.cells = {}
    UBG:AddMoverBackground(frame)
    UBG:MakeMovable(frame, M.db, function() return M.moving end)
    frame:Hide()
end

-- What the game shows, in its order: { icon = texture/atlas, text, r, g, b }
-- Widgets come in several kinds: one icon + one text (flags), or frames with
-- their own parts (two bars, left / right sides, as in Arathi Basin): those
-- give one entry per part that has a text.
local function IconOf(t, e)
    if not (t and t.GetObjectType and t:GetObjectType() == "Texture") then return end
    local ok, atlas = pcall(t.GetAtlas, t)
    if ok and atlas then e.atlas = atlas; return end
    local ok2, tex = pcall(t.GetTexture, t)
    if ok2 and tex then
        e.texture = tex
        local ok3, l, r, tt, b = pcall(t.GetTexCoord, t)
        if ok3 then e.coord = { l, r, tt, b } end
    end
end

local function TextOf(fs, e)
    if not (fs and fs.GetText) then return end
    local ok, txt = pcall(fs.GetText, fs)
    if not ok or txt == nil then return end
    if not UBG.IsSecret(txt) and (txt == "" or not txt:find("%S")) then return end
    e.text = txt
    local okc, r, g, b = pcall(fs.GetTextColor, fs)
    if okc then e.r, e.g, e.b = UBG.Clean(r), UBG.Clean(g), UBG.Clean(b) end
    return true
end

local function Shown(f) return f and f.IsShown and f:IsShown() end

-- the first FontString with text among a frame's own regions
local function FirstText(f, e)
    for _, region in ipairs({ f:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "FontString" and region:IsShown()
            and TextOf(region, e) then return true end
    end
end

local function Collect(w, list, order)
    local e = { order = order }
    if w.Icon then IconOf(w.Icon, e) end
    if (Shown(w.Text) and TextOf(w.Text, e)) or FirstText(w, e) then
        list[#list + 1] = e
        return
    end
    -- parts: each child frame with a text of its own (bars, sides)
    local n = 0
    for k, child in ipairs({ w:GetChildren() }) do
        if Shown(child) then
            local ce = { order = order + k / 100 }
            if child.Icon then IconOf(child.Icon, ce) end
            local found = (Shown(child.Text) and TextOf(child.Text, ce)) or (Shown(child.Label) and TextOf(child.Label, ce))
                or FirstText(child, ce)
            if not found then
                for _, sub in ipairs({ child:GetChildren() }) do
                    if Shown(sub) and FirstText(sub, ce) then found = true; break end
                end
            end
            if found then list[#list + 1] = ce; n = n + 1 end
        end
    end
end

-- once per match: what the game's widgets look like (for /ubg log)
local logged
local function LogWidgets(c)
    if logged == UBG.bg then return end
    logged = UBG.bg
    for id, w in pairs(c.widgetFrames) do
        if type(w) == "table" then
            local kids = {}
            for k, v in pairs(w) do
                if type(v) == "table" and v.GetObjectType then kids[#kids + 1] = tostring(k) .. ":" .. tostring(v:GetObjectType()) end
            end
            table.sort(kids)
            UBG:Log(string.format("Score widget %s type %s shown %s parts %s", tostring(id), tostring(w.widgetType),
                tostring(Shown(w)), table.concat(kids, " ")))
        end
    end
end

local function GameScore()
    local c = Container()
    local list = {}
    if not (c and c.widgetFrames) then return list end
    LogWidgets(c)
    for id, w in pairs(c.widgetFrames) do
        if type(w) == "table" and Shown(w) then
            Collect(w, list, tonumber(w.layoutIndex or w.orderIndex) or tonumber(id) or 0)
        end
    end
    table.sort(list, function(a, b) return a.order < b.order end)
    return list
end

-- One look for every battleground (Michael): the faction crests the game
-- shows in Arathi Basin, left Alliance, right Horde. They are taken from
-- the game there and kept; until then (or if the game changes them) the
-- PvP crests are used. Alterac Valley has no score here.
local CREST_DEFAULT = { "Interface\\PVPFrame\\PVP-Currency-Alliance", "Interface\\PVPFrame\\PVP-Currency-Horde" }
local function Crest(i)
    local c = M.db and M.db.crests and M.db.crests[i]
    if type(c) == "table" and (c.atlas or c.texture) then return c end
    return { texture = CREST_DEFAULT[i] }
end
local function UseCrests(list)
    if #list ~= 2 then return end
    local key = UBG.bg and UBG.bg.key or UBG.testBG
    if key == "AV" then return end -- (no score shown there)
    if key == "AB" and UBG.bg and not M.testing then
        -- remember the game's own crests
        M.db.crests = M.db.crests or {}
        for i, e in ipairs(list) do
            local tex = UBG.Clean(e.texture)
            if e.atlas or tex then
                M.db.crests[i] = { atlas = UBG.Clean(e.atlas), texture = tex, coord = e.coord }
            end
        end
    end
    for i, e in ipairs(list) do
        local c = Crest(i)
        e.atlas, e.texture, e.coord = c.atlas, c.texture, c.coord
        e.crest = true
    end
end

-- Lays the cells out side by side, centred; one per line when they don't fit.
local function Show(list)
    UseCrests(list)
    local width = frame:GetWidth() or 240
    local total, widths = 0, {}
    for i, e in ipairs(list) do
        local c = Cell(i)
        c.icon:SetTexCoord(0, 1, 0, 1)
        if e.atlas then
            pcall(c.icon.SetAtlas, c.icon, e.atlas)
        else
            pcall(c.icon.SetTexture, c.icon, e.texture)
            if e.coord then pcall(c.icon.SetTexCoord, c.icon, unpack(e.coord)) end
        end
        c.icon:SetShown(e.atlas ~= nil or e.texture ~= nil)
        local k = Kind(e)
        c.icon:SetSize(k.size, k.size)
        c.icon:ClearAllPoints()
        c.icon:SetPoint("LEFT", 0, k.dy)
        pcall(c.text.SetText, c.text, e.text)
        c.text:SetTextColor(e.r or 1, e.g or 1, e.b or 1)
        local ok, tw = pcall(c.text.GetStringWidth, c.text)
        tw = ok and UBG.Clean(tw) or 60
        c.text:ClearAllPoints()
        c.text:SetPoint("LEFT", c, "LEFT", c.icon:IsShown() and k.textX or 0, 0)
        local cw = (c.icon:IsShown() and k.textX or 0) + (tonumber(tw) or 60)
        c:SetWidth(cw)
        widths[i] = cw
        total = total + cw
        c:Show()
    end
    for i = #list + 1, #frame.cells do frame.cells[i]:Hide() end
    local n = #list
    local gap = 16
    local oneRow = total + gap * math.max(0, n - 1) <= width - 12
    if oneRow then
        local x = (width - (total + gap * math.max(0, n - 1))) / 2
        for i = 1, n do
            local c = frame.cells[i]
            c:ClearAllPoints()
            c:SetPoint("LEFT", frame, "LEFT", x, 0)
            x = x + widths[i] + gap
        end
        frame:SetHeight(ROW_H + 2)
    else
        -- one block, centred, with the rows' icons in one column (rows of
        -- different lengths would put each flag somewhere else)
        local maxW = 0
        for i = 1, n do maxW = math.max(maxW, widths[i]) end
        local x = math.max(6, (width - maxW) / 2)
        for i = 1, n do
            local c = frame.cells[i]
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -2 - (i - 1) * ROW_H)
        end
        frame:SetHeight(n * ROW_H + 4)
    end
end

local lastCount
local function Update()
    if not frame or M.testing or M.moving or not UBG.db.locked then return end
    local list = UBG.bg and GameScore() or {}
    if #list > 0 then
        frame:Show()
        Show(list)
    else
        frame:Hide()
    end
    if lastCount ~= #list or (frame:IsShown() and frame.lastH ~= frame:GetHeight()) then
        lastCount = #list
        frame.lastH = frame:GetHeight()
        if UBG.RelayoutPanel then UBG.RelayoutPanel() end
    end
end

local driver = CreateFrame("Frame")
M.driver = driver -- for tests
local function Tick(_, e)
    driver.t = (driver.t or 0) + e
    if driver.t < 0.5 then return end
    driver.t = 0
    Update()
    -- the game's own score stays if nothing could be copied from it
    HideGame(M.enabled and UBG.bg ~= nil and (lastCount or 0) > 0)
end

function M:Enable()
    if not frame then Create() end
    driver:SetScript("OnUpdate", Tick)
    UBG:On("BG_LEAVE", function()
        HideGame(false)
        if frame and not M.testing then frame:Hide() end
        if UBG.RelayoutPanel then UBG.RelayoutPanel() end
    end)
end

function M:Disable()
    driver:SetScript("OnUpdate", nil)
    HideGame(false)
    if frame then frame:Hide() end
end

-- Example: what the game shows in each battleground (in the game's words,
-- here in the addon's language)
local A_FLAG, H_FLAG = "Interface\\WorldStateFrame\\AllianceFlag", "Interface\\WorldStateFrame\\HordeFlag"
local function Example(key)
    local L = UBG.L
    if key == "AB" then
        return { { texture = A_FLAG, text = string.format(L.SC_EX_BASES, 3, 1200, 1600) },
                 { texture = H_FLAG, text = string.format(L.SC_EX_BASES, 2, 950, 1600) } }
    elseif key == "AV" then
        return {} -- Classic AV has no reinforcements score: nothing up there
    elseif key == "DI" then
        return { { texture = A_FLAG, text = "1250/2000" },
                 { texture = H_FLAG, text = "980/2000" } }
    end
    return { { texture = A_FLAG, text = "1/3" }, { texture = H_FLAG, text = "0/3" } }
end

local function ShowExample()
    if not frame then return end
    local list = Example(UBG.testBG)
    frame:SetShown(#list > 0)
    if #list > 0 then Show(list) end
    if UBG.RelayoutPanel then UBG.RelayoutPanel() end
end

function M:SetLocked(locked)
    UBG:ApplyLock(frame, locked and not self.moving)
    if not locked then ShowExample() elseif not self.testing then Update() end
end

function M:SetMoving(on)
    self.moving = on
    self:SetLocked(UBG.db.locked and not on)
end

function M:SetTest(on)
    self.testing = on
    if on then ShowExample() else
        if frame then frame:Hide() end
        lastCount = nil
        Update()
        if UBG.RelayoutPanel then UBG.RelayoutPanel() end
    end
end

UBG:RegisterModule("Score", M)
