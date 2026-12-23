----------------------------------------------------------------------
-- UP: settings window
-- The same look and layout as the Ultimate Quest settings: a framed window with the logo on the top
-- left, a title bar, tabs across the top (Panel options, then one tab per feature) and the settings of
-- the selected tab below them (scrolls when long), a footer bar at the bottom.
-- Dark stone with bronze frames and gold for what is selected; artwork from Media\ (Frame, Panel, Bar,
-- Header, Button, ButtonDown, Tab, TabSelected, Step*, Logo).
-- Resizable, the size and the tab are remembered. It can be opened in combat and stays open when combat starts
-- (only Escape does not close it during combat; use the close button then).
--
-- Every tab is a function that returns a list of entries:
--   { kind = "check",   text, tip, checked, func, disabled }
--   { kind = "radio",   text, tip, checked, func }   (side by side, wrapping when narrow)
--   { kind = "stepper", text, tip, display, change = function(direction) }
--   { kind = "section", text }   heading on the header plate
--   { kind = "label",   text }
--   { kind = "button",  text, tip, func }
----------------------------------------------------------------------
local ADDON, ns = ...
local L = ns.L

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local ART = MEDIA .. "S_"   -- window artwork (same as Ultimate Combat)

local win, pages, current = nil, {}, nil
local pools = { header = {}, label = {}, check = {}, radio = {}, stepper = {}, button = {} }
local used = {}
local HEADER_W, HEADER_H = 320, 30 -- size of a section heading plate
local HEADER_CAP = math.floor(12 * HEADER_H / 32 + 0.5) -- width of an end on screen
local TOGGLE_W, TOGGLE_H, TOGGLE_GAP = 36, 16, 10
local TOGGLE_V0, TOGGLE_V1 = 22 / 128, 106 / 128
local Render, UpdateTabs
local ArtButton, StepButton

local TAB_H = 26
local GOLD = { 0.95, 0.66, 0.23 }

-- in this window every group is always open
ns.IsExpanded = function() return true end

local function Safe(fn, ...)
    if not fn then return end
    local ok, a = pcall(fn, ...)
    if not ok then
        local h = geterrorhandler()
        if h then h(a) end
        return nil
    end
    return a
end

---------------------------------------------------------------- pages
local function PanelEntries()
    local e = {}
    e[#e + 1] = { kind = "section", text = L["Panel position"] }
    for _, p in ipairs({ { "TOP", L["Top of screen"] }, { "BOTTOM", L["Bottom of screen"] },
                         { "LEFT", L["Left of screen"] }, { "RIGHT", L["Right of screen"] } }) do
        e[#e + 1] = { kind = "radio", text = p[2], checked = (ns.db.position == p[1]),
                      func = function() ns.SetPosition(p[1]) end }
    end
    e[#e + 1] = { kind = "section", text = L["Panel opacity"] }
    for _, v in ipairs({ 0.2, 0.35, 0.5, 0.65, 0.8, 1.0 }) do
        e[#e + 1] = { kind = "radio", text = string.format("%d%%", math.floor(v * 100 + 0.5)),
                      checked = (math.abs((ns.db.opacity or 0.4) - v) < 0.01),
                      func = function() ns.db.opacity = v; ns.ApplyFaction() end }
    end
    e[#e + 1] = { kind = "section", text = L["Default language"] }
    e[#e + 1] = { kind = "radio", text = L["Game language"] .. " (" .. GetLocale() .. ")",
                  checked = (ns.db.language == nil),
                  func = function() ns.db.language = nil; ns.ApplyLanguage(); ns.Refresh() end }
    e[#e + 1] = { kind = "section", text = L["More languages"] }
    e[#e + 1] = { kind = "radio", text = "Català", checked = (ns.db.language == "caES"),
                  func = function() ns.db.language = "caES"; ns.ApplyLanguage("caES"); ns.Refresh() end }
    e[#e + 1] = { kind = "section", text = "" }
    e[#e + 1] = { kind = "check", text = L["Hide the minimap button"], checked = ns.db.minimapHide and true or false,
                  func = function()
                      ns.db.minimapHide = (not ns.db.minimapHide) or nil
                      if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
                  end }
    return e
end

local function FeatureEntries(f)
    local e = {}
    local vertical = ns.IsVertical()
    e[#e + 1] = { kind = "section", text = f.name }
    -- a feature that is not available for this character shows only that, without settings
    if f.IsAvailable then
        local ok, avail = pcall(f.IsAvailable, f)
        if ok and avail == false then
            e[#e + 1] = { kind = "label", text = f.unavailableText or L["Not available for this character."] }
            return e
        end
    end
    e[#e + 1] = { kind = "check", text = L["Visible"], checked = ns.IsFeatureShown(f),
                  func = function()
                      ns.db.hidden[f.key] = ns.IsFeatureShown(f) and true or nil
                      ns.Refresh()
                  end }
    e[#e + 1] = { kind = "label", text = L["Area in panel:"] }
    for _, a in ipairs({ { "LEFT", vertical and L["Top"] or L["Left"] },
                         { "MIDDLE", L["Middle"] },
                         { "RIGHT", vertical and L["Bottom"] or L["Right"] } }) do
        e[#e + 1] = { kind = "radio", text = a[2], checked = (ns.GetArea(f) == a[1]),
                      func = function() ns.db.area[f.key] = a[1]; ns.Refresh() end }
    end
    e[#e + 1] = { kind = "check", text = L["Show text on left/right panel"], checked = ns.ShowSideText(f),
                  func = function()
                      ns.db.sideText[f.key] = (not ns.ShowSideText(f)) or nil
                      ns.Refresh()
                  end }
    if f.charList then
        e[#e + 1] = { kind = "check", text = L["Only show characters of this server"], checked = ns.ServerFilterOn(f.key),
                      func = function()
                          ns.db.serverFilter = ns.db.serverFilter or {}
                          ns.db.serverFilter[f.key] = not ns.ServerFilterOn(f.key)
                          ns.Refresh()
                          if f.UpdateWindow then Safe(f.UpdateWindow, f) end
                      end }
    end
    if f.BuildSettings then
        local list = Safe(f.BuildSettings, f) or {}
        local first = true
        for _, entry in ipairs(list) do
            if first and entry.kind ~= "section" then
                e[#e + 1] = { kind = "section", text = "" }   -- space between the standard and the feature settings
            end
            first = false
            e[#e + 1] = entry
        end
    end
    return e
end

local function BuildPages()
    pages = { { key = "panel", title = function() return L["Panel options"] end, build = PanelEntries } }
    local sorted = {}
    for _, f in ipairs(ns.features) do sorted[#sorted + 1] = f end
    table.sort(sorted, function(x, y) return (x.name or ""):lower() < (y.name or ""):lower() end)
    for _, f in ipairs(sorted) do
        pages[#pages + 1] = { key = "feature:" .. f.key, title = function() return (f.name:gsub("^UP: ", "")) end,
                              build = function() return FeatureEntries(f) end }
    end
end

---------------------------------------------------------------------------
-- Window artwork
-- Frame, Panel and Popup are 32x32 in nine parts: the corners (12 px of the
-- picture, shown 1:1) keep their shape, the edges and the middle stretch.
---------------------------------------------------------------------------
local SRC_CORNER = 12 / 32

local function Slice9(f, file, corner)
    local c = SRC_CORNER
    local parts = {}
    local function T(l, r, t, b)
        local x = f:CreateTexture(nil, "BACKGROUND")
        x:SetTexture(file)
        x:SetTexCoord(l, r, t, b)
        parts[#parts + 1] = x
        return x
    end
    local tl = T(0, c, 0, c);         tl:SetPoint("TOPLEFT");     tl:SetSize(corner, corner)
    local tr = T(1 - c, 1, 0, c);     tr:SetPoint("TOPRIGHT");    tr:SetSize(corner, corner)
    local bl = T(0, c, 1 - c, 1);     bl:SetPoint("BOTTOMLEFT");  bl:SetSize(corner, corner)
    local br = T(1 - c, 1, 1 - c, 1); br:SetPoint("BOTTOMRIGHT"); br:SetSize(corner, corner)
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

-- Bar in three parts: the ends keep their shape, the middle stretches.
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

-- A button in the window's look: Media\Button in three parts, Media\ButtonDown
-- while pressed, brighter under the mouse.
ArtButton = function(parent, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b.art = Slice3(b, ART .. "Button", 16 / 256, math.floor(16 * height / 32 + 0.5))
    b:SetNormalFontObject("GameFontNormal")
    b:SetHighlightFontObject("GameFontHighlight")
    b:SetDisabledFontObject("GameFontDisable")
    local function Look(down, hover)
        local file = ART .. (down and "ButtonDown" or (hover and "ButtonHover" or "Button"))
        for _, part in ipairs(b.art) do part:SetTexture(file) end
    end
    b:HookScript("OnEnter", function() Look(false, true) end)
    b:HookScript("OnLeave", function() Look(false, false) end)
    b:HookScript("OnMouseDown", function() Look(true, false) end)
    b:HookScript("OnMouseUp", function(self) Look(false, self:IsMouseOver()) end)
    return b
end

-- The small - and + buttons (and the close button): a square plate with the
-- symbol drawn on it, so it is always centred.
StepButton = function(parent, glyph, size)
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

-- A framed area (window, settings body).
local function ArtFrame(parent, file, corner)
    local f = CreateFrame("Frame", nil, parent)
    f.art = Slice9(f, ART .. file, corner)
    return f
end

-- A bar (title, footer): fixed height.
local BAR_CAP = 12 / 512  -- Bar.tga and TitleBar.tga are 512x32, ends 12 px
local function ArtBar(parent, height, file)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(height)
    f.art = Slice3(f, ART .. (file or "Bar"), BAR_CAP, math.floor(BAR_CAP * 512 * height / 32 + 0.5))
    return f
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

---------------------------------------------------------------------------
-- Widgets (pooled, reused on every render)
---------------------------------------------------------------------------
local function ShowTip(self)
    local e = self.entry
    if not (e and e.tip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(e.tip, 1, 1, 1, true)
    GameTooltip:Show()
end

-- redraw after the click has finished: hiding and showing the clicked button inside its own
-- click handler can swallow the next click
local function RenderSoon()
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function() if Render then Render() end end)
    elseif Render then
        Render()
    end
end

local function Acquire(kind, parent)
    used[kind] = (used[kind] or 0) + 1
    local w = pools[kind][used[kind]]
    if w then return w end
    if kind == "header" then
        -- section heading on the title plate (Media\S_TitleBar), title centred.
        -- Three parts so it can grow with the text: both ends keep their shape.
        w = CreateFrame("Frame", nil, parent)
        w:SetSize(HEADER_W, HEADER_H)
        w.art = Slice3(w, ART .. "TitleBar", 12 / 512, HEADER_CAP)
        w.fs = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        w.fs:SetPoint("CENTER", 0, 1)
        w.fs:SetShadowOffset(1, -1)
        w.fs:SetShadowColor(0, 0, 0, 1)
    elseif kind == "label" then
        w = parent:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        w:SetJustifyH("LEFT")
    elseif kind == "check" or kind == "radio" then
        w = CreateFrame("CheckButton", nil, parent)
        if kind == "radio" then
            w:SetSize(18, 18)
            w:SetNormalTexture(ART .. "RadioOff")
            w:SetCheckedTexture(ART .. "RadioOn")
            w:SetHighlightTexture(ART .. "RadioOff", "ADD")
            w:GetHighlightTexture():SetAlpha(0.35)
        else
            -- slide toggle in three parts (ToggleOff, ToggleOn): both rounded
            -- ends keep their shape, the middle stretches.
            w:SetSize(TOGGLE_W, 24)
            local function Parts(file, level)
                local list = {}
                local function T(l, r)
                    local t = w:CreateTexture(nil, "ARTWORK", nil, level)
                    t:SetTexture(file)
                    t:SetTexCoord(l, r, TOGGLE_V0, TOGGLE_V1)
                    list[#list + 1] = t
                    return t
                end
                local capW = TOGGLE_H * (84 / 83)
                local left = T(0, 84 / 256)
                left:SetPoint("LEFT"); left:SetSize(capW, TOGGLE_H)
                local right = T(1 - 84 / 256, 1)
                right:SetPoint("RIGHT"); right:SetSize(capW, TOGGLE_H)
                local mid = T(84 / 256, 1 - 84 / 256)
                mid:SetPoint("LEFT", left, "RIGHT"); mid:SetPoint("RIGHT", right, "LEFT"); mid:SetHeight(TOGGLE_H)
                return list
            end
            w.offParts, w.onParts = Parts(ART .. "ToggleOff", 1), Parts(ART .. "ToggleOn", 3)
            local setChecked = w.SetChecked
            w.SetChecked = function(self, v)
                setChecked(self, v)
                for _, t in ipairs(self.onParts) do t:SetShown(v and true or false) end
            end
            w:SetChecked(false)
            local function Bright(v)
                for _, t in ipairs(w.offParts) do t:SetVertexColor(v, v, v) end
                for _, t in ipairs(w.onParts) do t:SetVertexColor(v, v, v) end
            end
            w:HookScript("OnEnter", function() Bright(1.2) end)
            w:HookScript("OnLeave", function() Bright(1) end)
        end
        w.label = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        w.label:SetPoint("LEFT", w, "RIGHT", kind == "check" and TOGGLE_GAP or 2, 0)
        w:SetScript("OnClick", function(self)
            local e = self.entry
            if e and e.func and not e.disabled then Safe(e.func) end
            RenderSoon()
        end)
        w:SetScript("OnEnter", ShowTip)
        w:SetScript("OnLeave", function() GameTooltip:Hide() end)
    elseif kind == "stepper" then
        -- label, then - [value] +
        w = CreateFrame("Frame", nil, parent)
        w:SetSize(400, 24)
        w.label = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        w.label:SetPoint("LEFT", 4, 0)
        w.minus = StepButton(w, "StepMinus")
        w.value = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        w.value:SetWidth(56)
        w.plus = StepButton(w, "StepPlus")
        local function Change(d)
            if w.entry and w.entry.change and not w.entry.disabled then Safe(w.entry.change, d) end
            RenderSoon()
        end
        w.minus:SetScript("OnClick", function() Change(-1) end)
        w.plus:SetScript("OnClick", function() Change(1) end)
        w:EnableMouse(true)
        w:SetScript("OnEnter", ShowTip)
        w:SetScript("OnLeave", function() GameTooltip:Hide() end)
    elseif kind == "button" then
        w = ArtButton(parent, 140, 22)
        w:SetScript("OnClick", function(self)
            local e = self.entry
            if e and e.func and not e.disabled then Safe(e.func) end
            RenderSoon()
        end)
        w:SetScript("OnEnter", ShowTip)
        w:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    pools[kind][used[kind]] = w
    return w
end

Render = function()
    if not (win and win:IsShown()) then return end
    win.lastW = math.floor(win:GetWidth() + 0.5)
    win.lastH = math.floor(win:GetHeight() + 0.5)
    UpdateTabs()
    local c = win.child
    c:SetWidth(math.max(100, win.scroll:GetWidth()))
    -- widgets are reused as they are (not hidden and shown again): hiding the button under the mouse
    -- would cancel a click that is in progress
    for kind in pairs(pools) do used[kind] = 0 end

    local def
    for _, p in ipairs(pages) do if p.key == current then def = p end end
    def = def or pages[1]
    current = def and def.key

    local y = -8
    local top = y
    local rowX -- radios of one group stand side by side

    for _, e in ipairs(Safe(def and def.build) or {}) do
        local x = 6
        local inRow = (e.kind == "radio")
        if rowX and not inRow then rowX = nil; y = y - 26 end -- close the row
        x = x + (e.indent or 0) * 18
        if e.kind == "section" then
            if y < top - 50 then y = y - 10 end
            if e.text and e.text ~= "" then
                local h = Acquire("header", c)
                h:ClearAllPoints()
                h:SetPoint("TOP", c, "TOP", 0, y) -- centred
                h.fs:SetText(e.text)
                -- as wide as the text needs (room for both gem ends), at least
                -- the normal size, at most the width of the page
                local need = math.ceil(h.fs:GetStringWidth()) + 2 * HEADER_CAP + 24
                h:SetWidth(math.min(math.max(HEADER_W, need), math.max(HEADER_W, c:GetWidth() - 20)))
                h:Show()
                y = y - HEADER_H - 6
            end
        elseif e.kind == "label" then
            local t = Acquire("label", c)
            t:ClearAllPoints()
            t:SetFontObject(GameFontDisable)
            t:SetTextColor(0.6, 0.6, 0.6)
            t:SetPoint("TOPLEFT", c, "TOPLEFT", x + 4, y - 4)
            t:SetWidth(math.max(120, c:GetWidth() - x - 24))
            t:SetWordWrap(true)
            t:SetText(e.text or "")
            t:Show()
            y = y - math.max(22, math.ceil(t:GetStringHeight()) + 10)
        elseif e.kind == "check" or e.kind == "radio" then
            local w = Acquire(e.kind, c)
            w.entry = e
            w:ClearAllPoints()
            w.label:SetText(e.text or "")
            if inRow then
                -- the options of one group stand side by side and wrap when the window is narrow
                local width = math.ceil(w.label:GetStringWidth()) + 32
                if rowX and rowX + width > c:GetWidth() - 24 then rowX = nil; y = y - 26 end
                if not rowX then rowX = x end
                w:SetPoint("TOPLEFT", c, "TOPLEFT", rowX, y)
                rowX = rowX + width
            else
                w:SetPoint("TOPLEFT", c, "TOPLEFT", x, y)
                y = y - 26
            end
            w:SetChecked(e.checked and true or false)
            -- the text belongs to the click area: clicking the label works like clicking the box
            local gap = (e.kind == "check") and TOGGLE_GAP or 2
            local vert = (e.kind == "radio") and -5 or -1
            w:SetHitRectInsets(-4, -(math.ceil(w.label:GetStringWidth()) + gap + 10), vert, vert)
            -- a greyed-out option (e.g. a conflicting addon is enabled)
            w:SetEnabled(not e.disabled)
            if e.disabled then w.label:SetTextColor(0.5, 0.5, 0.5) else w.label:SetTextColor(1, 1, 1) end
            w:SetAlpha(e.disabled and 0.6 or 1)
            w:Show()
        elseif e.kind == "stepper" then
            local w = Acquire("stepper", c)
            w.entry = e
            w:ClearAllPoints()
            w:SetPoint("TOPLEFT", c, "TOPLEFT", x, y)
            w.label:SetText(e.text or "")
            w.minus:ClearAllPoints()
            w.minus:SetPoint("LEFT", w.label, "RIGHT", 12, 0)
            w.value:ClearAllPoints()
            w.value:SetPoint("LEFT", w.minus, "RIGHT", 4, 0)
            w.value:SetText(e.display or "")
            w.plus:ClearAllPoints()
            w.plus:SetPoint("LEFT", w.value, "RIGHT", 4, 0)
            w:SetAlpha(e.disabled and 0.45 or 1)
            w:Show()
            y = y - 30
        elseif e.kind == "button" then
            -- "<colored name> [reset]": the name on the left, a button on the right
            local name = (e.text or ""):match("^(.-) |cffff5555 ")
            local w = Acquire("button", c)
            w.entry = e
            w:ClearAllPoints()
            if name then
                local n = Acquire("label", c)
                n:SetFontObject(GameFontHighlight)
                n:SetTextColor(1, 1, 1)
                n:ClearAllPoints()
                n:SetPoint("TOPLEFT", c, "TOPLEFT", x + 4, y - 5)
                n:SetText(name)
                n:Show()
                local word = L["[reset]"]:gsub("[%[%]]", "")
                word = word:gsub("^%l", string.upper)
                w:SetText(word)
                w:SetWidth(math.max(90, math.ceil(w:GetFontString():GetStringWidth()) + 24))
                w:SetPoint("TOPRIGHT", c, "TOPRIGHT", -16, y)
            else
                -- same button colour as the reset buttons: drop colour codes from the text
                w:SetText(((e.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
                w:SetWidth(math.max(140, math.ceil(w:GetFontString():GetStringWidth()) + 30))
                w:SetPoint("TOPLEFT", c, "TOPLEFT", x + 2, y)
            end
            w:SetAlpha(e.disabled and 0.45 or 1)
            w:Show()
            y = y - 30
        end
    end
    if rowX then y = y - 26 end
    c:SetHeight(-y + 10)
    -- hide the widgets this page does not use
    for kind, list in pairs(pools) do
        for i = (used[kind] or 0) + 1, #list do list[i]:Hide() end
    end
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
local tabs = {}
local TAB_CAP = 13 -- width of an end at TAB_H (16 of 256 px at 32 px high)

local function OpenTab(key)
    current = key
    if ns.db then ns.db.settingsPage = key end
    win.scroll:SetVerticalScroll(0)
    Render()
end

local function TabColors(t, selected, hover)
    local file = ART .. (selected and "TabSelected" or (hover and "TabHover" or "Tab"))
    for _, part in ipairs(t.parts) do
        part:SetTexture(file)
    end
    if selected then
        t.fs:SetTextColor(1, 1, 1)
    else
        t.fs:SetTextColor(GOLD[1], GOLD[2] * 0.95, 0.1)
    end
end

local function AcquireTab(i)
    local t = tabs[i]
    if t then return t end
    t = CreateFrame("Button", nil, win.tabBar)
    t:SetHeight(TAB_H)
    local left = t:CreateTexture(nil, "BACKGROUND")
    left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(TAB_CAP)
    left:SetTexCoord(0, 16 / 256, 0, 1)
    local right = t:CreateTexture(nil, "BACKGROUND")
    right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(TAB_CAP)
    right:SetTexCoord(240 / 256, 1, 0, 1)
    local middle = t:CreateTexture(nil, "BACKGROUND")
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT"); middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    middle:SetTexCoord(16 / 256, 240 / 256, 0, 1)
    t.parts = { left, middle, right }
    t.fs = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.fs:SetPoint("CENTER", 0, 1)
    t:SetScript("OnClick", function(self) OpenTab(self.key) end)
    t:SetScript("OnEnter", function(self) TabColors(self, self.key == current, true) end)
    t:SetScript("OnLeave", function(self) TabColors(self, self.key == current, false) end)
    tabs[i] = t
    return t
end

-- The tabs, side by side; a new row when they don't fit.
UpdateTabs = function()
    local count = #pages
    for i = count + 1, #tabs do tabs[i]:Hide() end
    local barW = math.max(100, win.tabBar:GetWidth())
    local x, row = 0, 0
    for i, p in ipairs(pages) do
        local t = AcquireTab(i)
        t.key = p.key
        t.fs:SetText(p.title())
        -- as wide as the name in this language, plus room for both ends
        local w = math.max(78, math.ceil(t.fs:GetStringWidth()) + 2 * TAB_CAP + 18)
        if x > 0 and x + w > barW then x = 0; row = row + 1 end
        t:SetWidth(w)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", win.tabBar, "TOPLEFT", x, -row * (TAB_H + 4))
        x = x + w + 4
        TabColors(t, p.key == current, t.IsMouseOver and t:IsMouseOver())
        if not t:IsShown() then t:Show() end
    end
    -- the settings start below the last row of tabs
    win.content:ClearAllPoints()
    win.content:SetPoint("TOPLEFT", win.tabBar, "TOPLEFT", 0, -(row + 1) * (TAB_H + 4) - 4)
    win.content:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 40)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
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

local function Create()
    BuildPages()
    win = ArtFrame(UIParent, "Frame", 12)
    _G.UltimatePanelSettings = win
    win:SetSize(780, 540)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")
    -- Comes to the front (with everything inside it) when opened or clicked.
    win:SetToplevel(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    -- While dragging, nothing is redrawn (the page only depends on the size).
    win:SetScript("OnDragStart", function(self) self.moving = true; self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); self.moving = false end)
    win:Hide()
    -- Escape closes it. Not through UISpecialFrames (that can make the game's
    -- own Escape handling fail in combat); the window listens for Escape
    -- itself, and only out of combat.
    win:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
            -- Right after, give keys back to the game.
            C_Timer.After(0, function()
                if not InCombatLockdown() then self:SetPropagateKeyboardInput(true) end
            end)
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)

    -- title bar
    local bar = ArtBar(win, 30, "TitleBar")
    -- between the logo (left) and the close button (right), same distance
    -- from both sides so the title stays in the middle of the window
    bar:SetPoint("TOPLEFT", 64, -8)
    bar:SetPoint("TOPRIGHT", -44, -8)
    local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("CENTER", win, "TOP", 0, -23) -- middle of the window, not of the bar
    title:SetText("Ultimate Panel")

    -- close button inside the title bar, at its right end
    local close = StepButton(win, "StepClose", 24)
    close:SetPoint("CENTER", win, "TOPRIGHT", -24, -23) -- level with the bar
    close:SetFrameLevel(bar:GetFrameLevel() + 5)
    close:SetScript("OnClick", function() win:Hide() end)

    -- round logo on the top-left corner (Media\Logo: placeholder until the final picture is made)
    local logo = CreateFrame("Frame", nil, win)
    logo:SetSize(78, 78)
    logo:SetPoint("CENTER", win, "TOPLEFT", 20, -16)
    logo:SetFrameLevel(bar:GetFrameLevel() + 5)
    logo.tex = logo:CreateTexture(nil, "ARTWORK")
    logo.tex:SetAllPoints()
    logo.tex:SetTexture(MEDIA .. "UPLogo")

    -- tabs and the settings of the selected tab
    local tabBar = CreateFrame("Frame", nil, win)
    tabBar:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -56)
    tabBar:SetPoint("TOPRIGHT", win, "TOPRIGHT", -12, -56)
    tabBar:SetHeight(TAB_H)
    win.tabBar = tabBar
    local content = ArtFrame(win, "Panel", 12)
    win.content = content
    -- Scroll bar in the window's look (S_ScrollTrack, S_ScrollThumb, arrows)
    local scroll = CreateFrame("ScrollFrame", nil, content)
    scroll:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -12)
    scroll:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -30, 12)
    CreateScrollBar(scroll, content)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(400, 400)
    scroll:SetScrollChild(child)
    win.scroll, win.child = scroll, child

    -- footer: addon name, version and author in one bar
    local foot = ArtBar(win, 26)
    foot:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 12, 9)
    foot:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 9)
    local versions = foot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    versions:SetPoint("CENTER", 0, 0)
    versions:SetText("Ultimate Panel v" .. tostring(ns.version) .. "   |   " .. string.format(L["Created by %s"], "Neill83"))

    -- Resizable, size remembered (grab handle bottom right)
    local minW, minH = 520, 460
    local maxW, maxH = UIParent:GetWidth(), UIParent:GetHeight()
    win:SetResizable(true)
    if win.SetResizeBounds then
        win:SetResizeBounds(minW, minH, maxW, maxH)
    elseif win.SetMinResize then
        win:SetMinResize(minW, minH)
        if win.SetMaxResize then win:SetMaxResize(maxW, maxH) end
    end
    local saved = ns.db and ns.db.settingsSize
    if saved and saved[1] and saved[2] then
        win:SetSize(math.max(minW, math.min(maxW, saved[1])), math.max(minH, math.min(maxH, saved[2])))
    else
        win:SetSize(math.max(minW, 780), math.max(minH, 540))
    end
    local grip = CreateFrame("Button", nil, win)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -6, 6)
    grip:SetFrameLevel(foot:GetFrameLevel() + 10)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    -- Resizing by hand (the game's own sizing makes this window jump): the
    -- top-left corner stays put and the size follows the mouse.
    local function Cursor()
        local cx, cy = GetCursorPosition()
        local s = win:GetEffectiveScale()
        return cx / s, cy / s
    end
    local function Clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
    grip:SetScript("OnMouseDown", function(self)
        local left, topEdge = win:GetLeft(), win:GetTop()
        if not (left and topEdge) then return end
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, topEdge)
        local cx, cy = Cursor()
        self.start = { cx = cx, cy = cy, w = win:GetWidth(), h = win:GetHeight() }
        self:SetScript("OnUpdate", function()
            local st = self.start
            if not st then return end
            local x, y = Cursor()
            local mw = math.max(minW, UIParent:GetWidth())
            local mh = math.max(minH, UIParent:GetHeight())
            win:SetSize(Clamp(st.w + (x - st.cx), minW, mw), Clamp(st.h - (y - st.cy), minH, mh))
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        self.start = nil
        if ns.db then ns.db.settingsSize = { math.floor(win:GetWidth() + 0.5), math.floor(win:GetHeight() + 0.5) } end
        Render()
    end)
    grip:SetScript("OnHide", function(self)
        if self.start then self:GetScript("OnMouseUp")(self) end
    end)
    -- Rebuild the page only when the size really changed, at most once per frame.
    local pending = false
    win:SetScript("OnSizeChanged", function(self, w, h)
        if not self:IsShown() or self.moving then return end
        w, h = math.floor((w or self:GetWidth()) + 0.5), math.floor((h or self:GetHeight()) + 0.5)
        if w == self.lastW and h == self.lastH then return end
        if pending then return end
        pending = true
        C_Timer.After(0, function()
            pending = false
            if win:IsShown() then Render() end
        end)
    end)

    win:SetScript("OnShow", function(self)
        -- Escape closing needs the keyboard, and passing the other keys on to the game can only be set
        -- outside combat: in combat the window stays away from the keyboard so your keybinds keep working
        if InCombatLockdown() then
            self:EnableKeyboard(false)
        else
            self:EnableKeyboard(true)
            self:SetPropagateKeyboardInput(true)
        end
        Render()
        -- Right after login the game can measure text as 0 wide for one
        -- frame: lay tabs and headings out again once it really knows.
        C_Timer.After(0, function() if win:IsShown() then Render() end end)
    end)
    -- After combat the keyboard (Escape) works again for a window that was opened during combat
    win:RegisterEvent("PLAYER_REGEN_ENABLED")
    win:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_ENABLED" and self:IsShown() then
            self:EnableKeyboard(true)
            self:SetPropagateKeyboardInput(true)
        end
    end)
end

local function Toggle()
    if not win then Create() end
    if not win:IsShown() then
        local key = ns.db and ns.db.settingsPage
        current = pages[1] and pages[1].key
        for _, p in ipairs(pages) do if p.key == key then current = key end end
    end
    if ns.ToggleWindow("settings", win) and win.scroll then win.scroll:SetVerticalScroll(0) end
end
ns.RegisterWindow("settings", function() return win end)

-- replace the old menu
function ns.ToggleMenu() Toggle() end
function ns.HideMenu() if win then win:Hide() end end
function ns.RenderMenu()
    -- the panel refreshes every second: not while a mouse button is held down in the window (a click in progress)
    if win and win:IsShown() and IsMouseButtonDown and IsMouseButtonDown("LeftButton") and win:IsMouseOver() then return end
    Render()
end
