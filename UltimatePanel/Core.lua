----------------------------------------------------------------------
-- Ultimate Panel  (v2.4.2) by Neill83
-- Core: saved variables, panel, layout, settings menu, shared helpers
----------------------------------------------------------------------
local ADDON, ns = ...
local L = ns.L

ns.version  = "2.4.2"
ns.features = {}
ns.ready    = false

----------------------------------------------------------------------
-- Event dispatcher (pcall'd so an unknown event in the beta client
-- can never break the addon)
----------------------------------------------------------------------
local handlers = {}
local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if list then
        for i = 1, #list do list[i](event, ...) end
    end
end)

function ns.RegisterEvent(event, fn)
    if not handlers[event] then
        local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
        if not ok then return false end
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
    return true
end

----------------------------------------------------------------------
-- Helpers shared with the features
----------------------------------------------------------------------
-- Forever characters have two names (first name + second name). Returns "First Second".
-- The addon API for the second name is not documented, so several candidates are tried.
local SECOND_NAME_FUNCS = { "UnitSecondName", "UnitSecondaryName", "UnitSecondary", "UnitLastName", "UnitSurname" }

function ns.FullName(unit)
    unit = unit or "player"
    local first = UnitName(unit)
    if not first then return nil end
    if first:find(" ", 1, true) then return first end          -- already two names
    for _, fn in ipairs(SECOND_NAME_FUNCS) do
        local f = _G[fn]
        if type(f) == "function" then
            local ok, s = pcall(f, unit)
            if ok and type(s) == "string" and s ~= "" then return first .. " " .. s end
        end
    end
    if GetUnitName then
        local ok, n = pcall(GetUnitName, unit, true)
        if ok and type(n) == "string" and n:find(" ", 1, true) then return n end
    end
    if UnitFullName then
        local ok, n, second = pcall(UnitFullName, unit)
        if ok and type(second) == "string" and second ~= "" and second ~= (GetRealmName() or "") then
            return first .. " " .. second
        end
    end
    return first
end

function ns.GetCharKey()
    local name  = ns.FullName("player") or "Unknown"
    local realm = GetRealmName() or ""
    return name .. "-" .. realm, name, realm
end

-- Characters saved before the second name was supported are stored under the first name only:
-- move them to the new key.
----------------------------------------------------------------------
-- Factions: a character only sees the stored characters of its own faction
----------------------------------------------------------------------
local ALLIANCE_RACES = { human = 1, dwarf = 1, nightelf = 1, gnome = 1, draenei = 1, worgen = 1, lightforgeddraenei = 1,
                         voidelf = 1, darkirondwarf = 1, kultiran = 1, mechagnome = 1 }
local HORDE_RACES = { orc = 1, scourge = 1, undead = 1, tauren = 1, troll = 1, bloodelf = 1, goblin = 1, nightborne = 1,
                      highmountaintauren = 1, magharorc = 1, zandalaritroll = 1, vulpera = 1 }

-- the faction ("Alliance" / "Horde") of a stored character, or nil when it is not known
function ns.CharFaction(key, rec)
    local f = ns.db and ns.db.charFaction and ns.db.charFaction[key]
    if f then return f end
    f = rec and rec.faction
    if f then return f end
    local race = rec and rec.raceFile
    if not race and ns.db and ns.db.bags and ns.db.bags.chars and ns.db.bags.chars[key] then
        race = ns.db.bags.chars[key].raceFile
    end
    if not race and ns.db and ns.db.auc and ns.db.auc.chars and ns.db.auc.chars[key] then
        race = ns.db.auc.chars[key].raceFile
    end
    race = race and race:lower()
    if race then
        if ALLIANCE_RACES[race] then return "Alliance" end
        if HORDE_RACES[race] then return "Horde" end
    end
end

function ns.IsSameFaction(key, rec)
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    if not mine or mine == "Neutral" then return true end
    local f = ns.CharFaction(key, rec)
    return f == nil or f == "Neutral" or f == mine
end

-- Server filter: a feature that lists characters can show only the characters of the current server
-- (default: on). Switched per feature in its settings page.
function ns.ServerFilterOn(featureKey)
    local t = ns.db and ns.db.serverFilter
    return not (t and t[featureKey] == false)
end

function ns.IsSameServer(key, rec)
    local realm = rec and rec.realm
    if not realm and type(key) == "string" then realm = key:match("%-([^%-]+)$") end
    return realm == nil or realm == (GetRealmName() or "")
end

-- like pairs(), but only the characters of the player's faction and, when the feature's server
-- filter is on, of the current server (pass the feature key)
function ns.FactionChars(chars, featureKey)
    local k
    return function()
        local rec
        repeat
            k, rec = next(chars, k)
        until k == nil or (ns.IsSameFaction(k, rec)
            and not (featureKey and ns.ServerFilterOn(featureKey) and not ns.IsSameServer(k, rec)))
        return k, rec
    end
end

function ns.RecordFaction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if not (ns.db and f) or f == "Neutral" then return end
    ns.db.charFaction = ns.db.charFaction or {}
    ns.db.charFaction[(ns.GetCharKey())] = f
end

function ns.MigrateNames()
    local first = UnitName("player")
    local full = ns.FullName("player")
    if not (ns.db and first and full and first ~= full) then return end
    local realm = GetRealmName() or ""
    local oldKey, newKey = first .. "-" .. realm, full .. "-" .. realm
    for _, t in ipairs({ ns.db.gold, ns.db.bags, ns.db.prof }) do
        if t and t.chars and t.chars[oldKey] and not t.chars[newKey] then
            t.chars[newKey] = t.chars[oldKey]
            t.chars[newKey].name = full
            t.chars[oldKey] = nil
        end
    end
end

-- /up name : shows what the game returns for the player's names (for troubleshooting)
function ns.DebugNames()
    local function say(s) print("|cff33ccffUP name:|r " .. s) end
    say("UnitName = " .. table.concat({ tostring(UnitName("player")), tostring(select(2, UnitName("player"))) }, " | "))
    if UnitFullName then say("UnitFullName = " .. table.concat({ tostring((UnitFullName("player"))), tostring(select(2, UnitFullName("player"))) }, " | ")) end
    if GetUnitName then say("GetUnitName(true) = " .. tostring(GetUnitName("player", true))) end
    say("UP full name = " .. tostring(ns.FullName("player")))
    local found = {}
    for k, v in pairs(_G) do
        if type(v) == "function" and type(k) == "string" and k:find("^Unit") and
           (k:find("Second") or k:find("Last") or k:find("Sur") or k:find("Full") or k:find("First")) then
            local ok, r = pcall(v, "player")
            found[#found + 1] = k .. " = " .. (ok and tostring(r) or "error")
        end
    end
    table.sort(found)
    say("related functions: " .. (#found > 0 and table.concat(found, "; ") or "none"))
end

function ns.ClassColorHex(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then
        return string.format("%02x%02x%02x",
            math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
    end
    return "ffffff"
end

function ns.Commas(n)
    local out = tostring(n)
    while true do
        local k
        out, k = out:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then break end
    end
    return out
end

----------------------------------------------------------------------
-- Blizzard-style frame skin
-- "tooltip": thin tooltip border   "dialog": dialog box border
-- Falls back to a flat skin when the client has no backdrop support.
----------------------------------------------------------------------
local BACKDROPS = {
    tooltip = {
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    },
    dialog = {
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    },
}
BACKDROPS.flat = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}
local DEFAULT_COLORS = {
    flat    = { bg = { 0.11, 0.10, 0.09, 1 }, border = { 0.30, 0.26, 0.18 } },
    tooltip = { bg = { 0.06, 0.06, 0.09, 0.95 }, border = { 0.8, 0.8, 0.8 } },
    dialog  = { bg = { 1, 1, 1, 1 },             border = { 1, 1, 1 } },
}

function ns.NewFrame(name, parent)
    return CreateFrame("Frame", name, parent or UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
end


-- Makes a window resizable with a grip in the bottom right corner. The size is remembered.
function ns.MakeResizable(win, name, minW, minH, onSize)
    win:SetResizable(true)
    local maxW, maxH = UIParent:GetWidth(), UIParent:GetHeight()
    if win.SetResizeBounds then
        win:SetResizeBounds(minW, minH, maxW, maxH)
    elseif win.SetMinResize then
        win:SetMinResize(minW, minH)
        if win.SetMaxResize then win:SetMaxResize(maxW, maxH) end
    end
    local saved = ns.db and ns.db.winsize and ns.db.winsize[name]
    if saved and saved[1] and saved[2] then
        win:SetSize(math.max(minW, math.min(maxW, saved[1])), math.max(minH, math.min(maxH, saved[2])))
    end
    local grip = CreateFrame("Button", nil, win)
    grip:SetSize(18, 18)
    grip:SetPoint("BOTTOMRIGHT", -5, 5)
    grip:SetFrameLevel(win:GetFrameLevel() + 10)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        win:StopMovingOrSizing()
        if ns.db then
            ns.db.winsize = ns.db.winsize or {}
            ns.db.winsize[name] = { math.floor(win:GetWidth() + 0.5), math.floor(win:GetHeight() + 0.5) }
        end
        if onSize then onSize() end
    end)
    win:SetScript("OnSizeChanged", function() if onSize and win:IsShown() then onSize() end end)
end

local function FlatEdge(f, p1, p2, w, h)
    local t = f:CreateTexture(nil, "BORDER")
    t:SetPoint(p1)
    t:SetPoint(p2)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    return t
end

function ns.SetSkinColor(f, bg, border)
    if f.upBackdrop then
        f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
        f:SetBackdropBorderColor(border[1], border[2], border[3], 1)
    else
        local r, g, b = bg[1], bg[2], bg[3]
        if r == 1 and g == 1 and b == 1 then r, g, b = 0.08, 0.08, 0.10 end
        f.upBG:SetColorTexture(r, g, b, bg[4] or 1)
        for _, e in ipairs(f.upEdges) do e:SetColorTexture(border[1], border[2], border[3], 1) end
    end
end

function ns.Skin(f, kind, bg, border)
    kind = kind or "tooltip"
    local d = DEFAULT_COLORS[kind] or DEFAULT_COLORS.tooltip
    if f.SetBackdrop then
        f:SetBackdrop(BACKDROPS[kind] or BACKDROPS.tooltip)
        f.upBackdrop = true
    else
        f.upBG = f:CreateTexture(nil, "BACKGROUND")
        f.upBG:SetAllPoints()
        f.upEdges = {
            FlatEdge(f, "TOPLEFT", "TOPRIGHT", nil, 1),
            FlatEdge(f, "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1),
            FlatEdge(f, "TOPLEFT", "BOTTOMLEFT", 1, nil),
            FlatEdge(f, "TOPRIGHT", "BOTTOMRIGHT", 1, nil),
        }
    end
    ns.SetSkinColor(f, bg or d.bg, border or d.border)
end

----------------------------------------------------------------------
-- Window artwork shared by the feature windows (same images as the settings window)
----------------------------------------------------------------------
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Media\\S_"
local SRC_CORNER = 12 / 32
local function Slice9(f, file, corner, rel, sub)
    rel = rel or f
    local c = SRC_CORNER
    local parts = {}
    local function T(l, r, t, b)
        local x = f:CreateTexture(nil, "BACKGROUND", nil, sub or 0)
        x:SetTexture(file)
        x:SetTexCoord(l, r, t, b)
        parts[#parts + 1] = x
        return x
    end
    local tl = T(0, c, 0, c);         tl:SetPoint("TOPLEFT", rel, "TOPLEFT");     tl:SetSize(corner, corner)
    local tr = T(1 - c, 1, 0, c);     tr:SetPoint("TOPRIGHT", rel, "TOPRIGHT");    tr:SetSize(corner, corner)
    local bl = T(0, c, 1 - c, 1);     bl:SetPoint("BOTTOMLEFT", rel, "BOTTOMLEFT");  bl:SetSize(corner, corner)
    local br = T(1 - c, 1, 1 - c, 1); br:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT"); br:SetSize(corner, corner)
    local top = T(c, 1 - c, 0, c)
    top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    local bottom = T(c, 1 - c, 1 - c, 1)
    bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    local left = T(0, c, c, 1 - c)
    left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    local right = T(1 - c, 1, c, 1 - c)
    right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    local mid = T(c, 1 - c, c, 1 - c)
    mid:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT"); mid:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
    return parts
end

local function Slice3(f, file, srcCap, cap)
    local parts = {}
    local function T(l, r)
        local x = f:CreateTexture(nil, "BACKGROUND")
        x:SetTexture(file)
        x:SetTexCoord(l, r, 0, 1)
        parts[#parts + 1] = x
        return x
    end
    local left = T(0, srcCap)
    left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(cap)
    local right = T(1 - srcCap, 1)
    right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(cap)
    local mid = T(srcCap, 1 - srcCap)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT"); mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    return parts
end

-- Same, standing up (scroll bar track and thumb).
local function Slice3V(f, file, srcCap, cap)
    local parts = {}
    local function T(t, b)
        local x = f:CreateTexture(nil, "BACKGROUND")
        x:SetTexture(file)
        x:SetTexCoord(0, 1, t, b)
        parts[#parts + 1] = x
        return x
    end
    local top = T(0, srcCap)
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(cap)
    local bottom = T(1 - srcCap, 1)
    bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(cap)
    local mid = T(srcCap, 1 - srcCap)
    mid:SetPoint("TOPLEFT", top, "BOTTOMLEFT"); mid:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
    return parts
end
local function StepButton(parent, glyph, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or 22, size or 22)
    b.plate = b:CreateTexture(nil, "BACKGROUND")
    b.plate:SetAllPoints()
    b.plate:SetTexture(ART .. "Step")
    b.glyph = b:CreateTexture(nil, "ARTWORK")
    b.glyph:SetAllPoints()
    b.glyph:SetTexture(ART .. glyph)
    local function Look(down, hover)
        b.plate:SetTexture(ART .. (down and "StepDown" or "Step"))
        local v = hover and not down and 1.25 or 1
        b.plate:SetVertexColor(v, v, v)
        b.glyph:ClearAllPoints()
        b.glyph:SetPoint("TOPLEFT", down and 1 or 0, down and -1 or 0)
        b.glyph:SetPoint("BOTTOMRIGHT", down and 1 or 0, down and -1 or 0)
    end
    b:HookScript("OnEnter", function() Look(false, true) end)
    b:HookScript("OnLeave", function() Look(false, false) end)
    b:HookScript("OnMouseDown", function() Look(true, false) end)
    b:HookScript("OnMouseUp", function(self) Look(false, self:IsMouseOver()) end)
    return b
end

local SB_W = 14
local function CreateScrollBar(scroll, parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 0)
    bar:SetWidth(SB_W)

    local function Arrow(file, dir)
        local b = CreateFrame("Button", nil, bar)
        b:SetSize(SB_W, SB_W)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.tex:SetTexture(ART .. file)
        b.dir = dir
        b:SetScript("OnEnter", function(self) self.tex:SetVertexColor(1.25, 1.25, 1.25) end)
        b:SetScript("OnLeave", function(self) self.tex:SetVertexColor(1, 1, 1); self:SetScript("OnUpdate", nil) end)
        return b
    end
    local up = Arrow("ScrollUp", -1)
    up:SetPoint("TOP")
    local down = Arrow("ScrollDown", 1)
    down:SetPoint("BOTTOM")

    local track = CreateFrame("Frame", nil, bar)
    track:SetPoint("TOPLEFT", up, "BOTTOMLEFT", 0, -2)
    track:SetPoint("BOTTOMRIGHT", down, "TOPRIGHT", 0, 2)
    track:EnableMouse(true)
    track.art = Slice3V(track, ART .. "ScrollTrack", 24 / 512, 10)

    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(SB_W)
    thumb.art = Slice3V(thumb, ART .. "ScrollThumb", 16 / 128, 7)
    thumb:SetPoint("TOP", track, "TOP", 0, 0)

    local function Range()
        return math.max(0, scroll:GetVerticalScrollRange() or 0)
    end
    local function Set(v)
        scroll:SetVerticalScroll(math.max(0, math.min(Range(), v)))
    end
    local function Update()
        local range = Range()
        local trackH = track:GetHeight() or 0
        if range <= 0.5 or trackH < 20 then
            thumb:Hide()
            up:SetAlpha(0.4); down:SetAlpha(0.4)
            return
        end
        up:SetAlpha(1); down:SetAlpha(1)
        local viewH = scroll:GetHeight() or 1
        local h = math.max(24, math.min(trackH, trackH * viewH / (viewH + range)))
        local y = (scroll:GetVerticalScroll() / range) * (trackH - h)
        thumb:SetHeight(h)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -y)
        thumb:Show()
    end
    scroll:SetScript("OnScrollRangeChanged", Update)
    scroll:SetScript("OnVerticalScroll", Update)
    scroll:SetScript("OnSizeChanged", Update)
    track:SetScript("OnSizeChanged", Update)

    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) Set(scroll:GetVerticalScroll() - delta * 40) end)

    for _, b in ipairs({ up, down }) do
        b:SetScript("OnMouseDown", function(self)
            Set(scroll:GetVerticalScroll() + self.dir * 40)
            self.held = 0
            self:SetScript("OnUpdate", function(s2, elapsed)
                s2.held = s2.held + elapsed
                if s2.held > 0.35 then Set(scroll:GetVerticalScroll() + s2.dir * 600 * elapsed) end
            end)
        end)
        b:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    end

    local function CursorY()
        local _, y = GetCursorPosition()
        return y / track:GetEffectiveScale()
    end
    thumb:SetScript("OnMouseDown", function(self)
        self.grab = CursorY() - self:GetTop()
        self:SetScript("OnUpdate", function(s2)
            local trackH, h = track:GetHeight(), s2:GetHeight()
            local free = trackH - h
            if free <= 0 then return end
            local y = track:GetTop() - (CursorY() - s2.grab)
            Set((math.max(0, math.min(free, y)) / free) * Range())
        end)
    end)
    thumb:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil); self.grab = nil end)
    thumb:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    thumb:SetScript("OnEnter", function() for _, t in ipairs(thumb.art) do t:SetVertexColor(1.2, 1.2, 1.2) end end)
    thumb:SetScript("OnLeave", function() for _, t in ipairs(thumb.art) do t:SetVertexColor(1, 1, 1) end end)
    -- a click on the track scrolls a page towards it
    track:SetScript("OnMouseDown", function()
        local y = CursorY()
        if thumb:IsShown() and y > thumb:GetTop() then
            Set(scroll:GetVerticalScroll() - scroll:GetHeight() * 0.9)
        elseif thumb:IsShown() and y < thumb:GetBottom() then
            Set(scroll:GetVerticalScroll() + scroll:GetHeight() * 0.9)
        end
    end)
    bar.Update = Update
    return bar
end


function ns.StyleWindow(win, title, sideW)
    -- hide the game's window template (frame, background, title, close button)
    for _, k in ipairs({ "NineSlice", "Bg", "TitleBg", "TopTileStreaks", "TitleContainer", "CloseButton" }) do
        local v = win[k]
        if type(v) == "table" and v.Hide then v:Hide() end
    end
    for k, v in pairs(win) do
        if type(k) == "string" and k:find("^Inset") and type(v) == "table" and v.Hide then v:Hide() end
    end
    Slice9(win, ART .. "Frame", 12)
    -- title bar and close button
    local bar = CreateFrame("Frame", nil, win)
    bar:SetPoint("TOPLEFT", 10, -8)
    bar:SetPoint("TOPRIGHT", -40, -8)
    bar:SetHeight(24)
    Slice3(bar, ART .. "TitleBar", 12 / 512, 9)
    local t = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    t:SetPoint("CENTER", win, "TOP", 0, -20)
    t:SetText(title)
    local close = StepButton(win, "StepClose", 22)
    close:SetPoint("CENTER", win, "TOPRIGHT", -22, -20)
    close:SetFrameLevel(bar:GetFrameLevel() + 5)
    close:SetScript("OnClick", function() win:Hide() end)
    -- panels: the list on the left, the content on the right (frames, like the settings window)
    local left = sideW or 0
    local body = CreateFrame("Frame", nil, win)
    body:SetPoint("TOPLEFT", win, "TOPLEFT", left > 0 and (left + 12) or 12, -40)
    body:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 12)
    Slice9(body, ART .. "Panel", 12)
    if left > 0 then
        local side = CreateFrame("Frame", nil, win)
        side:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -40)
        side:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 12, 12)
        side:SetWidth(left - 8)
        Slice9(side, ART .. "Panel", 12)
    end
    -- the window's texts are drawn on a layer above the panels (otherwise the panels cover them)
    local text = CreateFrame("Frame", nil, win)
    text:SetAllPoints(win)
    text:EnableMouse(false)
    win.CreateFontString = function(_, ...) return text:CreateFontString(...) end
    return close
end

-- Gives a scroll frame (made with UIPanelScrollFrameTemplate) the window's own scroll bar.
function ns.SkinScroll(scroll, parent)
    local old = scroll.ScrollBar or (scroll.GetName and scroll:GetName() and _G[scroll:GetName() .. "ScrollBar"])
    if old then
        old:Hide(); old:SetAlpha(0)
        if old.EnableMouse then old:EnableMouse(false) end
        old.Show = function() end
    end
    return CreateScrollBar(scroll, scroll)  -- child of the scroll frame: hides with it
end

-- One big window at a time: opening a window closes the others, and while the settings window is
-- open the other windows can't be opened. Every window registers a function that returns it.
local windowGetters = {}
function ns.RegisterWindow(key, getter) windowGetters[key] = getter end

local function WindowOf(key)
    local g = windowGetters[key]
    return g and g()
end

-- shows or hides the window; returns true when it ends up shown
function ns.ToggleWindow(key, win)
    if win:IsShown() then win:Hide() return false end
    if key ~= "settings" then
        local s = WindowOf("settings")
        if s and s:IsShown() then return false end
    end
    for k in pairs(windowGetters) do
        if k ~= key then
            local w = WindowOf(k)
            if w and w:IsShown() then w:Hide() end
        end
    end
    win:Show()
    return true
end

StaticPopupDialogs["ULTIMATEPANEL_CONFIRM"] = {
    text = "%s",
    button1 = YES,
    button2 = NO,
    OnAccept = function() if ns._confirmFn then ns._confirmFn() end end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}
function ns.Confirm(text, fn)
    ns._confirmFn = fn
    StaticPopup_Show("ULTIMATEPANEL_CONFIRM", text)
end


-- The old addon (The Forever Panel) must be deleted: both would run side by side
StaticPopupDialogs["ULTIMATEPANEL_OLDVERSION"] = {
    text = "%s",
    button1 = OKAY or "OK",
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}
local function CheckOldVersion()
    -- GetAddOnInfo also answers for folders that do not exist (reason "MISSING"), so check the reason
    local ok, found = pcall(function()
        local f = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
        if not f then return false end
        local name, _, _, _, reason = f("TheForeverPanel")
        if type(name) == "table" then reason = name.reason or name.Reason; name = name.name end
        return name ~= nil and reason ~= "MISSING"
    end)
    if not ok or not found then return end
    local msg = L["The old addon \"The Forever Panel\" is still installed. Delete the folder \"TheForeverPanel\" from Interface\\AddOns, otherwise both addons run at the same time. Ultimate Panel replaces it."]
    print("|cffff5555Ultimate Panel:|r " .. msg)
    C_Timer.After(3, function() StaticPopup_Show("ULTIMATEPANEL_OLDVERSION", "|cffffd100Ultimate Panel|r\n\n" .. msg) end)
end

local function SafeCall(fn, ...)
    local ok, a, b = pcall(fn, ...)
    if not ok then
        local h = geterrorhandler()
        if h then h(a) end
        return nil
    end
    return a, b
end

----------------------------------------------------------------------
-- Saved variables
----------------------------------------------------------------------
local function InitDB()
    ns.freshDB = (UltimatePanelDB == nil)
    UltimatePanelDB = UltimatePanelDB or {}
    ns.db = UltimatePanelDB
    if ns.db.position ~= "TOP" and ns.db.position ~= "BOTTOM"
        and ns.db.position ~= "LEFT" and ns.db.position ~= "RIGHT" then
        ns.db.position = "TOP"
    end
    ns.db.hidden = ns.db.hidden or {}
    ns.db.area = ns.db.area or {}
    ns.db.sideText = ns.db.sideText or {}
    if type(ns.db.opacity) ~= "number" or ns.db.opacity < 0.1 or ns.db.opacity > 1 then
        ns.db.opacity = 0.4
    end
    ns.db.dbVersion = 0
end

function ns.IsFeatureShown(f)
    -- a feature can say it is not available for this character (f.IsAvailable) and is then never shown
    if f.IsAvailable then
        local ok, avail = pcall(f.IsAvailable, f)
        if ok and avail == false then return false end
    end
    return not (ns.db and ns.db.hidden and ns.db.hidden[f.key])
end

----------------------------------------------------------------------
-- Feature registry
-- A feature is a table:
--   key, name, order, icon
--   OnInit()                  called once at login (db is ready)
--   GetText()                 text shown in the panel (top/bottom only)
--   OnClick(feature, button)  left click
--   Tooltip(feature, tt)      fill the tooltip
--   tooltipBar / tooltipSide  show tooltip when panel is horizontal / vertical
--   BuildSettings()           returns a list of settings-menu entries
----------------------------------------------------------------------
function ns.RegisterFeature(f)
    table.insert(ns.features, f)
    table.sort(ns.features, function(a, b) return (a.order or 99) < (b.order or 99) end)
end

function ns.IsVertical()
    return ns.db and (ns.db.position == "LEFT" or ns.db.position == "RIGHT")
end

----------------------------------------------------------------------
-- Panel
----------------------------------------------------------------------
local panel
local ICON_H, ICON_V = 16, 22

local FACTION_LOOK = {
    Horde    = { bg = { 0.55, 0.06, 0.06, 1.00 }, border = { 1.00, 0.35, 0.35 },
                 icon = "Interface\\Icons\\INV_BannerPVP_01" },
    Alliance = { bg = { 0.08, 0.20, 0.60, 1.00 }, border = { 0.45, 0.65, 1.00 },
                 icon = "Interface\\Icons\\INV_BannerPVP_02" },
}
local PANEL_BORDER = { 0.80, 0.65, 0.25, 0.95 }   -- thin gold frame
local DEFAULT_LOOK = { bg = { 0.06, 0.06, 0.09, 1.00 }, border = { 0.8, 0.8, 0.8 } }

-- The panel uses the same graphic as the "Quests" header of Blizzard's objective tracker:
-- a dark gradient that ends in a thin gold line.
local BANNER_ATLAS = "UI-QuestTracker-Secondary-Objective-Header"

local function BannerInfo()
    local get = (C_Texture and C_Texture.GetAtlasInfo) or _G.GetAtlasInfo
    if not get then return end
    local info = get(BANNER_ATLAS)
    if info and info.leftTexCoord and info.rightTexCoord and info.topTexCoord and info.bottomTexCoord then
        return info
    end
end

-- The gold line fades out towards both ends of the graphic. Those ends are cut off, so
-- the line runs at full strength from one screen edge to the other.
local CROP_X, CROP_TOP, CROP_BOTTOM = 0.17, 0.03, 0.0

function ns.PanelThickness()
    local info = BannerInfo()
    if info and info.height then
        local base = math.min(40, math.max(26, math.floor(info.height + 0.5)))
        return math.max(22, math.floor(base * (1 - CROP_TOP - CROP_BOTTOM) + 0.5))
    end
    return 30
end

-- Shows the banner graphic (rotated on a left/right panel). If the client does not
-- have the graphic, the flat panel with the thin gold frame is used instead.
function ns.ApplyBanner()
    if not panel or not panel.banner then return end
    local c = panel.look or DEFAULT_LOOK
    local opacity = ns.db.opacity or 0.4
    local info = BannerInfo()
    if info then
        panel.banner:SetAtlas(BANNER_ATLAS)
        local l, r = info.leftTexCoord, info.rightTexCoord
        local t, b = info.topTexCoord, info.bottomTexCoord
        local w, h = r - l, b - t
        l, r = l + w * CROP_X, r - w * CROP_X
        t, b = t + h * CROP_TOP, b - h * CROP_BOTTOM
        -- the gold line is at the bottom of the graphic: always put it on the edge facing the game
        local pos = ns.db.position
        if pos == "BOTTOM" then
            panel.banner:SetTexCoord(l, r, b, t)                 -- flipped: line on top
        elseif pos == "LEFT" then
            panel.banner:SetTexCoord(r, t, l, t, r, b, l, b)     -- turned: line on the right
        elseif pos == "RIGHT" then
            panel.banner:SetTexCoord(l, b, r, b, l, t, r, t)     -- turned: line on the left
        else
            panel.banner:SetTexCoord(l, r, t, b)                 -- line at the bottom
        end
        panel.banner:Show()
        -- the opacity setting controls the faction colour behind the banner
        panel.bg:SetColorTexture(c.bg[1], c.bg[2], c.bg[3], opacity * 0.5)
        for _, line in ipairs(panel.lines) do line:Hide() end
    else
        panel.banner:Hide()
        panel.bg:SetColorTexture(c.bg[1], c.bg[2], c.bg[3], opacity)
        for _, line in ipairs(panel.lines) do line:Show() end
    end
end

-- Red panel for Horde, blue panel for Alliance
function ns.ApplyFaction()
    if not panel then return end
    local look = FACTION_LOOK[UnitFactionGroup("player")]
    local c = look or DEFAULT_LOOK
    panel.look = c
    for _, line in ipairs(panel.lines) do
        line:SetColorTexture(PANEL_BORDER[1], PANEL_BORDER[2], PANEL_BORDER[3], PANEL_BORDER[4])
    end
    ns.ApplyBanner()
    if look then
        panel.factionIcon:SetTexture(look.icon)
        panel.factionIcon:Show()
    else
        panel.factionIcon:Hide()
    end
end

local function ShowFeatureTooltip(f, owner)
    if not f.Tooltip then return end
    local vertical = ns.IsVertical()
    if vertical and not f.tooltipSide then return end
    if (not vertical) and not f.tooltipBar then return end
    local anchors = { TOP = "ANCHOR_BOTTOM", BOTTOM = "ANCHOR_TOP", LEFT = "ANCHOR_RIGHT", RIGHT = "ANCHOR_LEFT" }
    GameTooltip:SetOwner(owner, anchors[ns.db.position] or "ANCHOR_BOTTOM")
    SafeCall(f.Tooltip, f, GameTooltip)
    GameTooltip:Show()
end

local function CreateFeatureButton(f)
    local b = CreateFrame("Button", nil, panel)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture(f.icon)
    b.text = b:CreateFontString(nil, "OVERLAY", _G.ObjectiveTrackerHeaderFont and "ObjectiveTrackerHeaderFont" or "GameFontNormal")
    b.side = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.side:SetJustifyH("CENTER")
    b.side:SetWordWrap(false)
    b.side:Hide()
    b:SetScript("OnClick", function(self, btn)
        if btn == "RightButton" then
            ns.ToggleMenu()
        elseif f.OnClick then
            SafeCall(f.OnClick, f, btn)
        end
    end)
    b:SetScript("OnEnter", function(self) ShowFeatureTooltip(f, self) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.button = b
end

-- Area of a feature inside the panel: LEFT, MIDDLE or RIGHT
-- (on a left/right panel these are the top, middle and bottom part)
function ns.GetArea(f)
    local a = ns.db and ns.db.area and ns.db.area[f.key]
    if a == "LEFT" or a == "MIDDLE" or a == "RIGHT" then return a end
    return f.defaultArea or "LEFT"
end

local GAP_H, GAP_V = 22, 6
local SIDE_W = 38   -- usable text width on a left/right panel (panel is 42 wide)

-- On a left/right panel a feature normally shows only its icon. With this option it also
-- shows its text next to the icon (the panel becomes wider).
function ns.ShowSideText(f)
    return (ns.db and ns.db.sideText and ns.db.sideText[f.key]) and true or false
end

function ns.Layout()
    if not panel then return end
    local vertical = ns.IsVertical()

    local fi = panel.factionIcon
    fi:ClearAllPoints()
    if vertical then
        fi:SetSize(24, 24)
        fi:SetPoint("TOP", panel, "TOP", 0, -10)
    else
        fi:SetSize(18, 18)
        fi:SetPoint("LEFT", panel, "LEFT", 10, 0)
    end
    local hasIcon = fi:IsShown()

    -- pass 1: size every visible button and sort it into its area
    local groups = { LEFT = {}, MIDDLE = {}, RIGHT = {} }
    for _, f in ipairs(ns.features) do
        local b = f.button
        if b then
            b:ClearAllPoints()
            if not ns.IsFeatureShown(f) then
                b:Hide()
            else
                b:Show()
                b.icon:ClearAllPoints()
                b.text:ClearAllPoints()
                if vertical then
                    -- icon on top, small text below it, the panel width stays 42
                    b.icon:SetSize(ICON_V, ICON_V)
                    b.icon:SetPoint("TOP", b, "TOP", 0, -3)
                    b.text:Hide()
                    local st = ns.ShowSideText(f) and b.sideStr or nil
                    if st and st ~= "" then
                        local path, _, flags = GameFontHighlightSmall:GetFont()
                        local size = 9
                        b.side:ClearAllPoints()
                        b.side:SetPoint("TOP", b.icon, "BOTTOM", 0, -1)
                        b.side:SetFont(path, size, flags)
                        b.side:SetText(st)
                        while size > 6 and b.side:GetStringWidth() > SIDE_W do
                            size = size - 1
                            b.side:SetFont(path, size, flags)
                        end
                        b.side:Show()
                        b:SetSize(SIDE_W + 2, 3 + ICON_V + 1 + 12)
                    else
                        b.side:Hide()
                        b:SetSize(28, 28)
                        b.icon:ClearAllPoints()
                        b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
                    end
                else
                    b.icon:SetSize(ICON_H, ICON_H)
                    b.icon:SetPoint("LEFT", b, "LEFT", 0, 0)
                    b.text:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
                    b.side:Hide()
                    b.text:Show()
                    b:SetSize(ICON_H + 4 + math.max(10, b.text:GetStringWidth()), 20)
                end
                table.insert(groups[ns.GetArea(f)], b)
            end
        end
    end

    -- pass 2: position the three areas
    local prev
    if vertical then
        panel:SetWidth(42)
        local tl, bl = "TOP", "BOTTOM"
        -- top area
        for _, b in ipairs(groups.LEFT) do
            if prev then b:SetPoint(tl, prev, bl, 0, -GAP_V)
            else b:SetPoint(tl, panel, tl, 0, hasIcon and -46 or -10) end
            prev = b
        end
        -- middle area (centred vertically)
        local n = #groups.MIDDLE
        if n > 0 then
            local total = (n - 1) * GAP_V
            for _, b in ipairs(groups.MIDDLE) do total = total + b:GetHeight() end
            prev = nil
            for _, b in ipairs(groups.MIDDLE) do
                if prev then b:SetPoint(tl, prev, bl, 0, -GAP_V)
                else b:SetPoint(tl, panel, "CENTER", 0, total / 2) end
                prev = b
            end
        end
        -- bottom area (stacked upwards from the bottom edge)
        prev = nil
        for _, b in ipairs(groups.RIGHT) do
            if prev then b:SetPoint(bl, prev, tl, 0, GAP_V)
            else b:SetPoint(bl, panel, bl, 0, 10) end
            prev = b
        end
    else
        -- left area
        for _, b in ipairs(groups.LEFT) do
            if prev then b:SetPoint("LEFT", prev, "RIGHT", GAP_H, 0)
            else b:SetPoint("LEFT", panel, "LEFT", hasIcon and 36 or 14, 0) end
            prev = b
        end
        -- middle area (centred horizontally)
        local n = #groups.MIDDLE
        if n > 0 then
            local total = (n - 1) * GAP_H
            for _, b in ipairs(groups.MIDDLE) do total = total + b:GetWidth() end
            prev = nil
            for _, b in ipairs(groups.MIDDLE) do
                if prev then b:SetPoint("LEFT", prev, "RIGHT", GAP_H, 0)
                else b:SetPoint("LEFT", panel, "CENTER", -total / 2, 0) end
                prev = b
            end
        end
        -- right area (aligned to the right edge)
        prev = nil
        for _, b in ipairs(groups.RIGHT) do
            if prev then b:SetPoint("RIGHT", prev, "LEFT", -GAP_H, 0)
            else b:SetPoint("RIGHT", panel, "RIGHT", -14, 0) end
            prev = b
        end
    end
end

function ns.ApplyPosition()
    if not panel then return end
    local pos = ns.db.position
    panel:ClearAllPoints()
    if pos == "TOP" then
        panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
        panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, 0)
        panel:SetHeight(ns.PanelThickness())
    elseif pos == "BOTTOM" then
        panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        panel:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, 0)
        panel:SetHeight(ns.PanelThickness())
    elseif pos == "LEFT" then
        panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
        panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        panel:SetWidth(42)
    else
        panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, 0)
        panel:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, 0)
        panel:SetWidth(42)
    end
    -- re-apply every image after the move (banner, faction icon, feature icons)
    ns.ApplyFaction()
    for _, f in ipairs(ns.features) do
        if f.button and f.icon then
            f.button.icon:SetTexture(f.icon)
            f.button.icon:SetAlpha(1)
            f.button.icon:Show()
        end
    end
    ns.Refresh()
end

function ns.SetPosition(pos)
    ns.db.position = pos
    ns.ApplyPosition()
end

function ns.Refresh()
    if not panel then return end
    for _, f in ipairs(ns.features) do
        if f.button then
            local text = f.GetText and SafeCall(f.GetText, f) or ""
            f.button.text:SetText(text or "")
            if f.GetSideText then
                f.button.sideStr = SafeCall(f.GetSideText, f) or ""
            else
                f.button.sideStr = text or ""
            end
            if f.GetIcon then
                local tex, desaturated = SafeCall(f.GetIcon, f)
                if tex then f.button.icon:SetTexture(tex) end
                f.button.icon:SetDesaturated(desaturated and true or false)
            end
        end
    end
    ns.Layout()
    if ns.RenderMenu then ns.RenderMenu() end
end

local function CreatePanel()
    panel = ns.NewFrame("UltimatePanelFrame")
    panel:SetFrameStrata("MEDIUM")
    panel:EnableMouse(true)
    panel.bg = panel:CreateTexture(nil, "BACKGROUND")
    panel.bg:SetAllPoints()
    panel.banner = panel:CreateTexture(nil, "BORDER")
    panel.banner:SetAllPoints()
    panel.lines = {}
    local function Line(p1, p2, w, h)
        local t = panel:CreateTexture(nil, "BORDER")
        t:SetPoint(p1)
        t:SetPoint(p2)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        panel.lines[#panel.lines + 1] = t
    end
    Line("TOPLEFT", "TOPRIGHT", nil, 1)
    Line("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    Line("TOPLEFT", "BOTTOMLEFT", 1, nil)
    Line("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
    panel.factionIcon = panel:CreateTexture(nil, "ARTWORK")
    panel.factionIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    panel:SetScript("OnMouseUp", function(_, btn)
        if btn == "RightButton" then ns.ToggleMenu() end
    end)
    ns.panel = panel
    for _, f in ipairs(ns.features) do CreateFeatureButton(f) end
    ns.ApplyFaction()
    ns.ApplyPosition()
end

----------------------------------------------------------------------
-- Settings menu (custom, so it does not depend on UIDropDownMenu /
-- MenuUtil which differ between clients)
-- Entry kinds: title, label, section, radio, check, button
----------------------------------------------------------------------
local ROW_H, MAX_ROWS, MENU_W = 20, 22, 300
local menu, catcher
local rows = {}
local expanded = {}
local offset = 0

function ns.IsExpanded(key) return expanded[key] end

local function BuildEntries()
    local e = {}
    e[#e + 1] = { kind = "title", text = "|cffffd100Ultimate Panel|r |cff888888v" .. ns.version .. "|r" }

    -- Panel options (position, opacity)
    e[#e + 1] = { kind = "section", key = "panel:options", text = L["Panel options"] }
    if expanded["panel:options"] then
        e[#e + 1] = { kind = "section", indent = 1, key = "panel:position", text = L["Panel position"] }
        if expanded["panel:position"] then
            for _, p in ipairs({ { "TOP", L["Top of screen"] }, { "BOTTOM", L["Bottom of screen"] },
                                 { "LEFT", L["Left of screen"] }, { "RIGHT", L["Right of screen"] } }) do
                e[#e + 1] = { kind = "radio", indent = 2, text = p[2], checked = (ns.db.position == p[1]),
                              func = function() ns.SetPosition(p[1]) end }
            end
        end

        e[#e + 1] = { kind = "section", indent = 1, key = "panel:opacity", text = L["Panel opacity"] }
        if expanded["panel:opacity"] then
            for _, v in ipairs({ 0.2, 0.35, 0.5, 0.65, 0.8, 1.0 }) do
                e[#e + 1] = { kind = "radio", indent = 2, text = string.format("%d%%", math.floor(v * 100 + 0.5)),
                              checked = (math.abs((ns.db.opacity or 0.4) - v) < 0.01),
                              func = function() ns.db.opacity = v; ns.ApplyFaction() end }
            end
        end
        -- languages: the game language by default, plus extra languages
        e[#e + 1] = { kind = "section", indent = 1, key = "panel:lang", text = L["Default language"] }
        if expanded["panel:lang"] then
            e[#e + 1] = { kind = "radio", indent = 2, text = L["Game language"] .. " (" .. GetLocale() .. ")",
                          checked = (ns.db.language == nil),
                          func = function() ns.db.language = nil; ns.ApplyLanguage(); ns.Refresh() end }
        end

        e[#e + 1] = { kind = "section", indent = 1, key = "panel:morelang", text = L["More languages"] }
        if expanded["panel:morelang"] then
            e[#e + 1] = { kind = "radio", indent = 2, text = "Català", checked = (ns.db.language == "caES"),
                          func = function() ns.db.language = "caES"; ns.ApplyLanguage("caES"); ns.Refresh() end }
        end
    end

    -- Features (each with its own show/hide, area and settings)
    e[#e + 1] = { kind = "section", key = "panel:features", text = L["Features"] }
    if expanded["panel:features"] then
        for _, f in ipairs(ns.features) do
            e[#e + 1] = { kind = "section", indent = 1, key = "feature:" .. f.key, text = f.name }
            if expanded["feature:" .. f.key] then
                local vertical = ns.IsVertical()
                e[#e + 1] = { kind = "check", indent = 2, text = L["Visible"], checked = ns.IsFeatureShown(f),
                              func = function()
                                  ns.db.hidden[f.key] = ns.IsFeatureShown(f) and true or nil
                                  ns.Refresh()
                              end }
                e[#e + 1] = { kind = "label", indent = 2, text = L["Area in panel:"] }
                for _, a in ipairs({ { "LEFT", vertical and L["Top"] or L["Left"] },
                                     { "MIDDLE", L["Middle"] },
                                     { "RIGHT", vertical and L["Bottom"] or L["Right"] } }) do
                    e[#e + 1] = { kind = "radio", indent = 2, text = a[2], checked = (ns.GetArea(f) == a[1]),
                                  func = function() ns.db.area[f.key] = a[1]; ns.Refresh() end }
                end
                e[#e + 1] = { kind = "check", indent = 2, text = L["Show text on left/right panel"],
                              checked = ns.ShowSideText(f),
                              func = function()
                                  ns.db.sideText[f.key] = (not ns.ShowSideText(f)) or nil
                                  ns.Refresh()
                              end }
                if f.BuildSettings then
                    local list = SafeCall(f.BuildSettings, f) or {}
                    for _, entry in ipairs(list) do
                        entry.indent = (entry.indent or 0) + 2
                        e[#e + 1] = entry
                    end
                end
            end
        end
    end
    return e
end

function ns.HideMenu()
    if menu then menu:Hide() end
    if catcher then catcher:Hide() end
end

local function OnRowClick(self)
    local e = self.entry
    if not e then return end
    if e.kind == "section" then
        expanded[e.key] = not expanded[e.key]
        ns.RenderMenu()
    elseif e.kind == "radio" or e.kind == "check" or e.kind == "button" then
        if e.closeMenu then ns.HideMenu() end
        if e.func then SafeCall(e.func) end
        if not e.closeMenu then ns.RenderMenu() end
    end
end

function ns.RenderMenu()
    if not menu or not menu:IsShown() then return end
    local entries = BuildEntries()
    local n = #entries
    local maxOffset = math.max(0, n - MAX_ROWS)
    if offset > maxOffset then offset = maxOffset end
    if offset < 0 then offset = 0 end
    local shown = math.min(n, MAX_ROWS)

    for i = 1, MAX_ROWS do
        local row = rows[i]
        local e = entries[offset + i]
        if e and i <= shown then
            row.entry = e
            local indentPx = (e.indent or 0) * 14
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", row, "LEFT", 28 + indentPx, 0)
            row.text:SetWidth(MENU_W - 44 - indentPx)
            row.check:ClearAllPoints()
            row.check:SetPoint("LEFT", row, "LEFT", 10 + indentPx, 0)
            row.check:Hide()

            local text = e.text or ""
            if e.kind == "section" then
                text = (expanded[e.key] and "|cffffd100[-]|r " or "|cffffd100[+]|r ") .. text
            elseif e.kind == "label" then
                text = "|cff9d9d9d" .. text .. "|r"
            elseif e.kind == "title" then
                row.text:ClearAllPoints()
                row.text:SetPoint("LEFT", row, "LEFT", 10, 0)
            elseif e.kind == "radio" then
                row.check:SetTexture("Interface\\Buttons\\UI-RadioButton")
                row.check:SetTexCoord(0.25, 0.5, 0, 1)
                row.check:SetShown(e.checked and true or false)
            elseif e.kind == "check" then
                row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
                row.check:SetTexCoord(0, 1, 0, 1)
                row.check:SetShown(e.checked and true or false)
            end
            row.text:SetText(text)
            row:EnableMouse(e.kind ~= "title" and e.kind ~= "label")
            row:Show()
        else
            row.entry = nil
            row:Hide()
        end
    end

    local hasMore = (offset + shown) < n or offset > 0
    menu.more:SetShown(hasMore)
    menu.more:SetText(hasMore and ("|cff888888" .. L["mouse wheel to scroll"] .. "|r") or "")
    menu:SetHeight(shown * ROW_H + 18 + (hasMore and 14 or 0))
end

local function CreateMenu()
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:SetFrameLevel(1)
    catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    catcher:SetScript("OnClick", function() ns.HideMenu() end)
    catcher:Hide()

    menu = ns.NewFrame("UltimatePanelMenu")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetFrameLevel(10)
    menu:SetWidth(MENU_W)
    menu:EnableMouse(true)
    menu:EnableMouseWheel(true)
    menu:SetClampedToScreen(true)
    menu:Hide()
    ns.Skin(menu, "tooltip", { 0.06, 0.06, 0.09, 0.98 })
    menu:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 2
        ns.RenderMenu()
    end)
    menu:SetScript("OnHide", function() catcher:Hide() end)
    table.insert(UISpecialFrames, "UltimatePanelMenu")

    menu.more = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    menu.more:SetPoint("BOTTOM", menu, "BOTTOM", 0, 6)

    for i = 1, MAX_ROWS do
        local row = CreateFrame("Button", nil, menu)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, -9 - (i - 1) * ROW_H)
        row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -6, -9 - (i - 1) * ROW_H)
        row:RegisterForClicks("LeftButtonUp")
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.12)
        row.check = row:CreateTexture(nil, "ARTWORK")
        row.check:SetSize(14, 14)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row:SetScript("OnClick", OnRowClick)
        rows[i] = row
    end
end

function ns.ToggleMenu()
    if not menu then CreateMenu() end
    if menu:IsShown() then ns.HideMenu() return end

    offset = 0
    catcher:Show()
    menu:Show()
    ns.RenderMenu()

    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    x, y = x / s, y / s
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local mh = menu:GetHeight()
    if x + MENU_W > sw then x = sw - MENU_W end
    local top = y
    if top - mh < 0 then top = mh end
    if top > sh then top = sh end
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, top)
end

----------------------------------------------------------------------
-- Startup
----------------------------------------------------------------------
ns.RegisterEvent("ADDON_LOADED", function(_, name)
    if name == ADDON then InitDB() end
end)

ns.RegisterEvent("PLAYER_LOGIN", function()
    if not ns.db then InitDB() end
    if ns.db.language and ns.LocaleTables and ns.LocaleTables[ns.db.language] then
        ns.ApplyLanguage(ns.db.language)
    end
    ns.MigrateNames()
    ns.RecordFaction()
    for _, f in ipairs(ns.features) do
        if f.OnInit then SafeCall(f.OnInit, f) end
    end
    ns.ready = true
    CreatePanel()
    pcall(CheckOldVersion)
    print(L["%s v%s loaded. Right-click the panel for settings."]:format("|cffffd100Ultimate Panel|r", ns.version))
    if ns.freshDB then
        -- The Forever beta does not load saved variables (Blizzard bug). Tell the user.
        C_Timer.After(5, function()
            print("|cffffd100Ultimate Panel|r: " .. L["No saved data was loaded. This is normal on the very first login. If it happens every login, the Forever beta is not loading saved variables (a Blizzard bug); a tool like Forever Data Protect works around it."])
        end)
    end
end)

-- Switching characters goes through a logout: make sure the final state is stored
ns.RegisterEvent("PLAYER_FACTION_CHANGED", function() ns.RecordFaction(); ns.ApplyFaction(); ns.Layout() end)

SLASH_ULTIMATEPANEL1 = "/up"
SLASH_ULTIMATEPANEL2 = "/ultimatepanel"
SlashCmdList["ULTIMATEPANEL"] = function(msg)
    msg = (msg or ""):lower()
    if msg == "bags" and ns.Bags and ns.Bags.Toggle then
        ns.Bags.Toggle()
    elseif msg == "tip" and ns.Professions and ns.Professions.ToggleTipDebug then
        ns.Professions.ToggleTipDebug()
    elseif msg:match("^ship") and ns.Transport and ns.Transport.Debug then
        ns.Transport.Debug(msg:match("^ship%s+(%S+)"))
    elseif msg:match("^auc") and ns.Auctions and ns.Auctions.Debug then
        ns.Auctions.Debug(msg:match("^auc%s+(%S+)"))
    elseif msg == "scan" and ns.Professions and ns.Professions.ScanNow then
        ns.Professions.ScanNow()
    elseif msg == "name" then
        ns.DebugNames()
    elseif msg:match("^addon") then
        if ns.Addons and ns.Addons.Debug then
            local ok, err = pcall(ns.Addons.Debug)
            if not ok then print("|cffff5555UP addons error:|r " .. tostring(err)) end
        else
            print("|cffff5555UP:|r The Addons module is not loaded (enable \"Ultimate Panel: Addons\" in the AddOns list and restart the game).")
        end
    elseif msg == "prof" and ns.Professions and ns.Professions.Debug then
        ns.Professions.Debug()
    else
        ns.ToggleMenu()
    end
end
