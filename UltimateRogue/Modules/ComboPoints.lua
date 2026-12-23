-- Ultimate Rogue - Combo points
-- A row of five pips, coloured red -> yellow -> green as you build combo
-- points; at max combo points the row glows. A small energy bar sits
-- below the pips (setting "showEnergy").
--
-- Where it is shown:
--   * On your target's nameplate, when nameplates are enabled and the
--     target's nameplate is visible (setting "onNameplate").
--   * Otherwise in the movable frame under your character.

local _, ns = ...
if ns.skip then return end
local UC = UltimateCombat

local M = {
    defaults = {
        enabled = true,
        scale = 1,
        hideOOC = true,       -- screen frame: hide out of combat when empty
        onNameplate = true,   -- show on the target's nameplate if possible
        plateScale = 1,
        plateOffset = -2,     -- vertical offset below the nameplate's health bar
        showEnergy = true,    -- small energy bar below the combo points
        hideGameCombo = false, -- hide the game's combo points on the target frame
        point = { "CENTER", "CENTER", 0, -120 },
    },
}

-- The frame images (Media\\ComboFrame_<style>_<WithEnergy|NoEnergy>.tga) are
-- 512 x 128 pixels. Sockets: 72 px wide, centres at x = 64 + 96 * (i - 1),
-- y = 42. Energy bar trough: x 28, y 98, 456 x 14.
-- Scale (UI units per image pixel): small on the nameplate, bigger on screen.
local SCREEN_K, PLATE_K = 0.30, 0.17
local IMG_W, IMG_H = 512, 128
local SOCK_D, SOCK_CX, SOCK_STEP, SOCK_CY = 72, 64, 96, 42
local BAR_X, BAR_Y, BAR_W, BAR_H = 28, 98, 456, 14
-- Fire layers (berserk style): Media\\ComboFire_<Horde|Alliance>_<1-5>.tga, 512 x 256
-- with the row's centre at y = 128; stage = number of combo points.
local FIRE_H, FIRE_CY = 256, 128
local FIRE_FADE = 3     -- fade speed between stages (1 / seconds)
local PLATE_FIRE_DROP = 7 -- berserk: the nameplate row sits this much lower (room for the flames)
-- Per style: how far the colour fill sits inside the socket ring (pixels),
-- and how far the energy bar sits inside its trough.
local LOOK = {
    berserk = { inset = 5, bar = 4, barY = 98, barH = 14 },
    -- plate: one joined gold plate with five round sockets
    plate = { inset = 8, bar = 4, barY = 96, barH = 20 },
    -- minimal: five slim rectangles (80 x 24) instead of round sockets
    minimal = { inset = 3, bar = 3, barY = 66, barH = 12, seg = { 80, 24 } },
}

local frame      -- movable screen frame
local plateRow   -- row shown on the target's nameplate
local currentPlate
local elapsed, lastCP, testMode = 0, nil, false

-- Test (runs inside the 10-second test of the settings window):
-- build one combo point every 0.8 s from 0 to 5, hold 5 for 5 seconds,
-- then fade away over 1 second.
local TEST_STEP, TEST_HOLD, TEST_FADE = 0.8, 5, 1
local testStart = 0

local function TestState()
    local t = GetTime() - testStart
    local cp = math.min(5, math.floor(t / TEST_STEP))
    local fadeStart = 5 * TEST_STEP + TEST_HOLD
    local alpha = 1
    if t >= fadeStart then
        alpha = math.max(0, 1 - (t - fadeStart) / TEST_FADE)
    end
    return cp, alpha
end

-- Test energy: grows 0 -> 100 while the combo points build, stays full,
-- then decays a little (100 -> 70) just before the fade-out.
local TEST_DECAY_START, TEST_DECAY_END, TEST_DECAY_TO = 7, 9, 70

local function TestEnergy()
    local t = GetTime() - testStart
    local grow = 5 * TEST_STEP
    if t < grow then return 100 * t / grow end
    if t < TEST_DECAY_START then return 100 end
    local p = math.min(1, (t - TEST_DECAY_START) / (TEST_DECAY_END - TEST_DECAY_START))
    return 100 - (100 - TEST_DECAY_TO) * p
end
local PLATE_GRACE = 1.5          -- seconds to wait after the target's plate is gone
local lastPlateTime = -100       -- last time the target's nameplate was in use
local lastPlateGUID              -- target whose nameplate that was

local COLORS = {
    { 0.85, 0.20, 0.20 },
    { 0.95, 0.45, 0.15 },
    { 1.00, 0.80, 0.10 },
    { 0.70, 0.90, 0.15 },
    { 0.25, 0.95, 0.25 },
}

-- Every combo point is red, a little brighter with each one (all styles).
local COLORS_RED = {
    { 0.70, 0.10, 0.07 },
    { 0.78, 0.12, 0.07 },
    { 0.86, 0.14, 0.08 },
    { 0.93, 0.18, 0.09 },
    { 1.00, 0.24, 0.10 },
}

---------------------------------------------------------------------------
-- Pip rows (shared by the screen frame and the nameplate row)
---------------------------------------------------------------------------

-- Round mask from the game's own files (used for round portraits).
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- Cuts a texture into a circle.
local function MakeRound(owner, tex)
    if not owner.CreateMaskTexture then return end
    local mask = owner:CreateMaskTexture()
    mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(tex)
    tex:AddMaskTexture(mask)
    return mask
end

-- Round (sockets) or rectangular (minimal segments) fill.
local function SetPipShape(pip, round)
    if pip.round == round then return end
    pip.round = round
    for _, pair in ipairs({ { pip.fill, pip.fillMask }, { pip.glow, pip.glowMask }, { pip.shine, pip.shineMask }, { pip.sbTex, pip.sbMask } }) do
        local tex, mask = pair[1], pair[2]
        if tex and mask then
            if round then pcall(tex.AddMaskTexture, tex, mask)
            else pcall(tex.RemoveMaskTexture, tex, mask) end
        end
    end
end

local function BuildRow(row, k)
    row.k = k
    row:SetSize(IMG_W * k, IMG_H * k)
    -- The frame image (sockets and energy bar trough), chosen in ApplyLook.
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()

    -- Berserk fire, one layer per combo point count: they fade into each
    -- other like the stages of the Ultimate Warrior momentum meter.
    row.fire, row.fireA = {}, {}
    for stage = 1, 5 do
        local t = row:CreateTexture(nil, "BACKGROUND", nil, -3)
        t:SetPoint("TOPLEFT", row, "TOPLEFT", 0, (FIRE_CY - SOCK_CY) * k)
        t:SetSize(IMG_W * k, FIRE_H * k)
        t:SetAlpha(0)
        row.fire[stage] = t
        row.fireA[stage] = 0
    end
    row.fireStage = 0
    row:SetScript("OnUpdate", function(self, dt)
        local want = self.fireStage or 0
        local step = (dt or 0) * FIRE_FADE
        local now = GetTime()
        for stage = 1, 5 do
            local a, goal = self.fireA[stage], (stage == want) and 1 or 0
            if a ~= goal then
                a = goal > a and math.min(goal, a + step) or math.max(goal, a - step)
                self.fireA[stage] = a
            end
            local alpha = a
            -- full blaze: a gentle pulse
            if stage == 5 and a > 0 then alpha = a * (0.82 + 0.18 * math.sin(now * 6)) end
            self.fire[stage]:SetAlpha(alpha)
        end
    end)

    row.pips = {}
    for i = 1, 5 do
        local pip = CreateFrame("Frame", nil, row)

        -- Pulse at max combo points: a ring around the fill lights up
        -- (over the socket's rim, under the fill).
        local glow = pip:CreateTexture(nil, "BACKGROUND", nil, 1)
        glow:SetColorTexture(0.45, 1, 0.45, 0.9)
        pip.glowMask = MakeRound(pip, glow)
        glow:Hide()
        pip.glow = glow

        local ag = glow:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(0.15)
        a:SetToAlpha(1)
        a:SetDuration(0.5)
        pip.glowAnim = ag

        local fill = pip:CreateTexture(nil, "ARTWORK")
        fill:SetAllPoints()
        fill:SetColorTexture(1, 1, 1, 1)
        pip.fillMask = MakeRound(pip, fill)
        fill:Hide()
        pip.fill = fill

        -- Small shine in the upper left, so filled pips look like gems.
        local shine = pip:CreateTexture(nil, "OVERLAY")
        shine:SetColorTexture(1, 1, 1, 0.4)
        pip.shineMask = MakeRound(pip, shine)
        shine:Hide()
        pip.shine = shine

        -- Hidden combo points (dungeons): a status bar can show a value the
        -- addon can't read. It fills when the value reaches this pip.
        local sb = CreateFrame("StatusBar", nil, pip)
        sb:SetAllPoints()
        sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        sb:SetStatusBarColor(COLORS_RED[5][1], COLORS_RED[5][2], COLORS_RED[5][3], 1)
        sb:SetMinMaxValues(i - 1, i)
        sb:SetValue(0)
        sb:SetFrameLevel(pip:GetFrameLevel() + 1)
        pip.sbMask = MakeRound(pip, sb:GetStatusBarTexture())
        pip.sbTex = sb:GetStatusBarTexture()
        sb:Hide()
        pip.sb = sb

        row.pips[i] = pip
    end
end

-- Hidden combo points: the status bars show the game's value directly.
local function PaintRowHidden(row, value, max)
    row.secretMode = true
    row.paintedCP = nil
    row.fireStage = 0
    for i = 1, 5 do
        local pip = row.pips[i]
        pip:SetShown(i <= max)
        pip.fill:Hide()
        pip.shine:Hide()
        pip.glow:Hide()
        pip.glowAnim:Stop()
        pcall(pip.sb.SetValue, pip.sb, value)
        pip.sb:Show()
    end
end

local function PaintRow(row, cp, max, force)
    if row.secretMode then
        row.secretMode = false
        row.paintedCP = nil
        for i = 1, 5 do row.pips[i].sb:Hide() end
    end
    if not force and row.paintedCP == cp and row.paintedMax == max then return end
    row.paintedCP, row.paintedMax = cp, max
    row.fireStage = (row.look == "berserk") and math.min(cp, 5) or 0
    local full = cp >= max
    for i = 1, 5 do
        local pip = row.pips[i]
        pip:SetShown(i <= max)
        if i <= cp then
            local palette = COLORS_RED
            local c = palette[cp] or palette[5]
            pip.fill:SetColorTexture(c[1], c[2], c[3], 1)
            pip.fill:Show()
            -- no shine: the plain round fill looks cleaner
        else
            pip.fill:Hide()
            pip.shine:Hide()
        end
        pip.glow:SetShown(full)
        if full then
            if not pip.glowAnim:IsPlaying() then pip.glowAnim:Play() end
        else
            pip.glowAnim:Stop()
        end
    end
end

---------------------------------------------------------------------------
-- Energy bar below the pips
---------------------------------------------------------------------------

local function BuildEnergyBar(row)
    -- Sits inside the trough of the frame image (placed in ApplyLook).
    local holder = CreateFrame("Frame", nil, row)

    local bar = CreateFrame("StatusBar", nil, holder)
    bar:SetAllPoints()
    -- Plain solid fill: reads better than a gradient on such a thin bar.
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(1, 0.85, 0.1)
    bar:SetMinMaxValues(0, 100)
    bar:SetFrameLevel(holder:GetFrameLevel() + 1)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.2, 0.17, 0.02, 0.8)

    holder.bar = bar
    row.energy = holder
end

local function PaintEnergy(row)
    if not M.db.showEnergy then row.energy:Hide(); return end
    row.energy:Show()
    if testMode then
        row.energy.bar:SetScript("OnUpdate", nil) -- stop any smoothing
        row.energy.bar.smoothCur = nil
        row.energy.bar:SetMinMaxValues(0, 100)
        row.energy.bar:SetValue(TestEnergy())
    else
        UC.SetEnergyBar(row.energy.bar)
    end
end

---------------------------------------------------------------------------
-- Look: the frame image follows the enemy nameplate style of Ultimate
-- Combat (berserk / plate / minimal); "plate" when those nameplates are off.
---------------------------------------------------------------------------

local function CurrentStyle()
    local np = UC.modules and UC.modules.Nameplates
    local style = np and np.enabled and np.db and np.db.style
    if not LOOK[style] then style = "plate" end
    return style
end

local function CurrentFaction()
    local np = UC.modules and UC.modules.Nameplates
    local f = np and np.db and np.db.faction
    if f == "Horde" or f == "Alliance" then return f end
    return UnitFactionGroup("player") == "Alliance" and "Alliance" or "Horde"
end

local function ApplyLook(row)
    local style = CurrentStyle()
    local withBar = M.db.showEnergy and true or false
    local faction = CurrentFaction()
    local key = style .. (withBar and "/bar" or "/nobar") .. "/" .. faction
    if row.lookKey == key then return end
    row.lookKey = key
    row.look = style
    for _, pip in ipairs(row.pips) do
        pip.glow:SetColorTexture(1, 0.45, 0.12, 0.9)
    end

    for stage = 1, 5 do
        row.fire[stage]:SetTexture(style == "berserk"
            and ("Interface\\AddOns\\UltimateRogue\\Media\\ComboFire_" .. faction .. "_" .. stage) or nil)
    end
    -- the nameplate row sits lower with flames, so they stay off the cast bar
    local drop = 0
    if row.isPlate then
        if style == "berserk" then drop = PLATE_FIRE_DROP
        elseif style == "minimal" then drop = -4 end -- slim segments start lower in their image
    end
    if row.drop ~= drop then
        row.drop = drop
        if row.isPlate and currentPlate and M.AttachPlate then M.AttachPlate(currentPlate) end
    end

    local k, look = row.k, LOOK[style]
    row.bg:SetTexture("Interface\\AddOns\\UltimateRogue\\Media\\ComboFrame_" .. style
        .. (withBar and "_WithEnergy" or "_NoEnergy"))

    local pw, ph
    if look.seg then
        pw, ph = (look.seg[1] - 2 * look.inset) * k, (look.seg[2] - 2 * look.inset) * k
    else
        pw = (SOCK_D - 2 * look.inset) * k
        ph = pw
    end
    local d = math.min(pw, ph)
    local shine = math.max(2, d * 0.35)
    for i, pip in ipairs(row.pips) do
        local cx = (SOCK_CX + (i - 1) * SOCK_STEP) * k
        SetPipShape(pip, not look.seg)
        pip:SetSize(pw, ph)
        pip:ClearAllPoints()
        pip:SetPoint("CENTER", row, "TOPLEFT", cx, -SOCK_CY * k)
        -- glow ring: a little bigger than the fill, over the socket rim
        local g = look.inset * k * 0.7
        pip.glow:ClearAllPoints()
        pip.glow:SetPoint("TOPLEFT", -g, g)
        pip.glow:SetPoint("BOTTOMRIGHT", g, -g)
        pip.shine:SetSize(shine, shine)
        pip.shine:ClearAllPoints()
        pip.shine:SetPoint("TOPLEFT", d * 0.2, -d * 0.2)
    end

    local e = row.energy
    e:ClearAllPoints()
    e:SetPoint("TOPLEFT", row, "TOPLEFT", (BAR_X + look.bar) * k, -(look.barY + look.bar) * k)
    e:SetSize((BAR_W - 2 * look.bar) * k, (look.barH - 2 * look.bar) * k)
    row.paintedCP = nil -- repaint the pips
end

local function CreateScreenFrame()
    frame = CreateFrame("Frame", "UltimateRogueComboFrame", UIParent)
    frame:SetFrameStrata("MEDIUM")
    BuildRow(frame, SCREEN_K)
    BuildEnergyBar(frame)
    UC:AddMoverBackground(frame)
    UC:MakeMovable(frame, M.db, function() return M.moving end)
end

local function CreatePlateRow()
    plateRow = CreateFrame("Frame", "UltimateRogueComboPlate", UIParent)
    BuildRow(plateRow, PLATE_K)
    plateRow.isPlate = true
    BuildEnergyBar(plateRow)
    plateRow:Hide()
end

---------------------------------------------------------------------------
-- Nameplate
---------------------------------------------------------------------------

-- The target's visible, addon-accessible nameplate, or nil.
local function GetTargetPlate()
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    if not UC.Clean(UnitExists("target")) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target")
    if not ok or not plate or UC.IsSecret(plate) then return nil end
    if plate.IsForbidden and plate:IsForbidden() then return nil end
    if not plate:IsVisible() then return nil end
    return plate
end

local plateAnchorInfo = "?"

-- The game's cast bar on a nameplate (its name differs between clients).
local function FindCastBar(uf)
    if type(uf) ~= "table" then return nil end
    local function Ok(f)
        return type(f) == "table" and f.GetNumPoints and f.GetHeight and not UC.IsForbidden(f)
    end
    for _, key in ipairs({ "CastBarsContainer", "castBar", "CastBar", "CastingBarFrame", "Castbar" }) do
        if Ok(uf[key]) then return uf[key] end
    end
    local found
    pcall(function()
        for k, v in pairs(uf) do
            if not found and type(k) == "string" and k:lower():find("cast") and Ok(v)
               and v.GetObjectType and v:GetObjectType() == "StatusBar" then
                found = v
            end
        end
    end)
    return found
end

-- Anchors the row under the health bar of the default nameplate, or under
-- the nameplate itself when another addon replaces the health bar.
local function AttachToPlate(plate)
    currentPlate = plate
    local uf = plate.UnitFrame
    local anchor = uf and (uf.healthBar or uf) or plate
    -- The cast bar sits right under the health bar: anchor below it so the
    -- pips never cover it. A cast bar without a position of its own (it may
    -- only get one when a cast starts) can't be anchored to, so then leave
    -- a fixed amount of room instead.
    local extra = 0
    plateAnchorInfo = "health bar"
    local cast = FindCastBar(uf)
    if cast then
        local n = 0
        pcall(function() n = cast:GetNumPoints() end)
        if n and n > 0 then
            anchor = cast
            plateAnchorInfo = "cast bar"
        else
            local h = 0
            local ok, v = pcall(cast.GetHeight, cast)
            if ok then h = UC.Clean(v) or 0 end
            if type(h) ~= "number" or h < 4 or h > 30 then h = 12 end
            extra = h + 2
            plateAnchorInfo = "health bar + " .. extra
        end
    end
    plateRow:SetParent(plate)
    plateRow:SetFrameStrata(plate:GetFrameStrata())
    plateRow:SetFrameLevel(plate:GetFrameLevel() + 20)
    plateRow:SetScale(M.db.plateScale)
    plateRow:ClearAllPoints()
    plateRow:SetPoint("TOP", anchor, "BOTTOM", 0, M.db.plateOffset - extra - (plateRow.drop or 0))
end

M.AttachPlate = AttachToPlate

local function DetachFromPlate()
    currentPlate = nil
    plateRow:Hide()
    plateRow:SetParent(UIParent)
    plateRow:ClearAllPoints()
end

---------------------------------------------------------------------------
-- Update
---------------------------------------------------------------------------

local function Update(force)
    ApplyLook(frame)
    ApplyLook(plateRow)
    -- Points on the current target only; 0 for any other enemy.
    local cp, alpha = nil, 1
    local hiddenCP, hiddenValue = false, nil
    if testMode then
        cp, alpha = TestState()
    else
        cp = UC.GetComboPoints()
        hiddenCP, hiddenValue = UC.ComboPointsHidden()
    end
    frame:SetAlpha(alpha)
    plateRow:SetAlpha(alpha)
    local max = math.min(UC.GetMaxComboPoints(), 5)
    lastCP = cp

    local now = GetTime()
    local hasTarget = UC.Clean(UnitExists("target")) and true or false
    -- A dead target keeps its combo points for a moment but loses its
    -- nameplate: nothing should be shown for it anywhere.
    local targetDead = hasTarget and UC.Clean(UnitIsDead("target")) and true or false

    -- Nameplate row
    local plate = M.db.onNameplate and not targetDead and GetTargetPlate() or nil
    if plate then
        if plate ~= currentPlate then AttachToPlate(plate) end
        lastPlateTime = now
        lastPlateGUID = UC.Clean(UnitGUID("target"))
        local attackable = UC.Clean(UnitCanAttack("player", "target"))
        local showPlate = cp > 0 or testMode or ((attackable or hiddenCP) and UC.InCombat())
        plateRow:SetShown(showPlate and true or false)
        if hiddenCP then PaintRowHidden(plateRow, hiddenValue, max) else PaintRow(plateRow, cp, max, force) end
        if showPlate then PaintEnergy(plateRow) end
    elseif currentPlate or plateRow:IsShown() then
        DetachFromPlate()
    end

    -- Screen frame: used when the nameplate can't show the points, and
    -- always while unlocked / testing so it can be moved.
    local showScreen
    if testMode or not UC.db.locked or M.moving then
        showScreen = true
    elseif plate or targetDead then
        showScreen = false
    elseif M.db.onNameplate and now - lastPlateTime < (
            (hasTarget and lastPlateGUID and UC.Clean(UnitGUID("target")) == lastPlateGUID)
            and PLATE_GRACE * 2 or PLATE_GRACE) then
        -- The target's nameplate just went away (it died, despawned, the
        -- plate is fading out, or it briefly left the screen): don't jump
        -- to the screen frame.
        showScreen = false
    elseif M.db.hideOOC then
        -- Only useful with something to show: points built, or a live
        -- enemy targeted in combat.
        local liveEnemy = hasTarget and (UC.Clean(UnitCanAttack("player", "target")) or hiddenCP)
        showScreen = cp > 0 or (liveEnemy and UC.InCombat()) or false
    else
        showScreen = true
    end
    frame:SetShown(showScreen)
    if showScreen then
        if hiddenCP then PaintRowHidden(frame, hiddenValue, max) else PaintRow(frame, cp, max, force) end
        PaintEnergy(frame)
    end
end

local function OnUpdate(_, e)
    elapsed = elapsed + e
    if elapsed < 0.05 then return end
    elapsed = 0
    Update()
end

-- Polling runs on its own frame, because both display frames can be hidden.
local ticker = CreateFrame("Frame")

---------------------------------------------------------------------------
-- The game's own combo points on the target frame (the badge next to the
-- target's portrait). Optional: hidden by moving them into a hidden frame;
-- turning the setting off puts them back where they were.
-- The exact name of that badge isn't known for the Forever client, so the
-- target frame is searched for anything with "combo" in its name.
---------------------------------------------------------------------------

local hiddenParent = CreateFrame("Frame")
hiddenParent:Hide()
local gameCombo = {}        -- found object -> { parent = original parent, desc = text }
local gameComboHidden = false
local pendingAfterCombat = false

local function FindGameComboFrames()
    local found, order = {}, {}
    local function Add(obj, desc)
        if type(obj) ~= "table" or found[obj] or not obj.GetObjectType or not obj.SetParent then return end
        if UC.IsForbidden(obj) then return end
        found[obj] = desc
        order[#order + 1] = obj
    end
    -- Classic names
    for _, name in ipairs({ "ComboFrame", "TargetFrameComboFrame", "ComboPointTargetFrame" }) do
        Add(_G[name], name)
    end
    -- Keys on the target frame and its parts (e.g. TargetFrame.ComboPoints)
    local seen = {}
    local function Scan(t, path, depth)
        if depth > 4 or seen[t] or UC.IsForbidden(t) then return end
        seen[t] = true
        for k, v in pairs(t) do
            if type(k) == "string" and type(v) == "table" and v.GetObjectType then
                local p = path .. "." .. k
                if k:lower():find("combo") then
                    Add(v, p)
                else
                    Scan(v, p, depth + 1)
                end
            end
        end
        -- Named child frames (e.g. "TargetFrameComboPoints")
        if t.GetChildren then
            for _, child in ipairs({ t:GetChildren() }) do
                local n = not UC.IsForbidden(child) and child.GetName and child:GetName()
                if n and n:lower():find("combo") then Add(child, n) end
            end
        end
    end
    if TargetFrame then Scan(TargetFrame, "TargetFrame", 1) end

    -- Keep only the outermost ones: moving a parent moves its children too.
    local result = {}
    for _, obj in ipairs(order) do
        local inner = false
        local p = obj.GetParent and obj:GetParent()
        while p do
            if found[p] then inner = true; break end
            p = p.GetParent and p:GetParent()
        end
        if not inner then result[obj] = found[obj] end
    end
    return result
end

local function ApplyGameCombo()
    local want = M.enabled and M.db.hideGameCombo
    if want == gameComboHidden and (not want or next(gameCombo)) then return end
    -- Changing Blizzard frames in combat can be blocked: wait until after.
    if InCombatLockdown() then pendingAfterCombat = true; return end
    if want then
        for obj, desc in pairs(FindGameComboFrames()) do
            if not gameCombo[obj] then
                gameCombo[obj] = { parent = obj:GetParent(), desc = desc }
                obj:SetParent(hiddenParent)
            end
        end
        gameComboHidden = true
    else
        for obj, info in pairs(gameCombo) do
            if info.parent then obj:SetParent(info.parent) end
        end
        wipe(gameCombo)
        gameComboHidden = false
    end
end

-- /ur gamecombo: lists what was found on the target frame.
-- Lists the parts of the target's nameplate (to find the cast bar) in a
-- window whose text can be selected and copied.
local dumpWindow
local function ShowText(text)
    if not dumpWindow then
        local w = CreateFrame("Frame", "UltimateRogueDumpWindow", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        w:SetSize(620, 360)
        w:SetPoint("CENTER")
        w:SetFrameStrata("DIALOG")
        w:SetMovable(true); w:EnableMouse(true)
        w:RegisterForDrag("LeftButton")
        w:SetScript("OnDragStart", w.StartMoving)
        w:SetScript("OnDragStop", w.StopMovingOrSizing)
        if w.SetBackdrop then
            w:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
            w:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
            w:SetBackdropBorderColor(1, 0.96, 0.41, 1)
        end
        local title = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 10, -8)
        title:SetText("Ctrl+A, Ctrl+C to copy, then paste it in the chat with Claude")
        local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
        local sf = CreateFrame("ScrollFrame", "UltimateRogueDumpScroll", w, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 10, -30)
        sf:SetPoint("BOTTOMRIGHT", -30, 10)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetFontObject("ChatFontNormal")
        eb:SetWidth(570)
        eb:SetAutoFocus(false)
        eb:SetScript("OnEscapePressed", function() w:Hide() end)
        sf:SetScrollChild(eb)
        w.edit = eb
        dumpWindow = w
    end
    dumpWindow.edit:SetText(text)
    dumpWindow:Show()
    dumpWindow.edit:SetFocus()
    dumpWindow.edit:HighlightText()
end

local function DumpPlate()
    local lines = {}
    local function Add(t) lines[#lines + 1] = t end
    local plate = GetTargetPlate()
    if not plate then UC:Print("Plate dump: no visible nameplate on your target"); return end
    local function Info(f)
        local function G(fn)
            if not f[fn] then return "-" end
            local ok, v = pcall(f[fn], f)
            if not ok then return "err" end
            if UC.IsSecret(v) then return "secret" end
            if type(v) == "number" then return string.format("%.0f", v) end
            return tostring(v)
        end
        return string.format("%s shown=%s h=%s bottom=%s pts=%s", (f.GetObjectType and f:GetObjectType()) or "?",
            G("IsShown"), G("GetHeight"), G("GetBottom"), G("GetNumPoints"))
    end
    local uf = plate.UnitFrame
    Add("anchor: " .. tostring(plateAnchorInfo))
    Add("plate " .. Info(plate) .. "; UnitFrame " .. tostring(uf ~= nil))
    local function Walk(label, f, depth)
        if type(f) ~= "table" or not f.GetObjectType or UC.IsForbidden(f) or #lines > 150 then return end
        local name = f.GetName and f:GetName()
        Add(string.rep("  ", depth) .. label .. (name and (" [" .. name .. "]") or "") .. ": " .. Info(f))
        if depth < 3 and f.GetChildren then
            local ok, kids = pcall(function() return { f:GetChildren() } end)
            if ok then for i, c in ipairs(kids) do Walk("child " .. i, c, depth + 1) end end
        end
    end
    pcall(function()
        if uf then
            for k, v in pairs(uf) do
                if type(k) == "string" and type(v) == "table" and v.GetObjectType then
                    Add("uf." .. k .. ": " .. Info(v))
                end
            end
        end
        for i, c in ipairs({ plate:GetChildren() }) do Walk("plate child " .. i, c, 0) end
    end)
    ShowText(table.concat(lines, "\n"))
end

function M:ReportGameCombo()
    UC:Print("Nameplate anchor: " .. tostring(plateAnchorInfo))
    DumpPlate()
    local list = {}
    for _, desc in pairs(FindGameComboFrames()) do list[#list + 1] = desc end
    for _, info in pairs(gameCombo) do list[#list + 1] = info.desc .. " (hidden)" end
    if #list == 0 then
        UC:Print(UC.L.GAMECOMBO_NONE)
    else
        table.sort(list)
        UC:Print(UC.L.GAMECOMBO_FOUND .. " " .. table.concat(list, ", "))
    end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, unit)
    -- A nameplate going away may be the combo point owner dying elsewhere.
    if event == "NAME_PLATE_UNIT_REMOVED" and unit then UC.CheckComboOwnerDead(unit) end
    if event == "PLAYER_REGEN_ENABLED" then
        if pendingAfterCombat then pendingAfterCombat = false; ApplyGameCombo() end
        return
    end
    -- The target frame may build its parts the first time you target
    -- something: look again if nothing was found yet.
    if event == "PLAYER_TARGET_CHANGED" and M.db.hideGameCombo and not next(gameCombo) then
        gameComboHidden = false
        ApplyGameCombo()
    end
    if M.enabled then Update(true) end
end)

---------------------------------------------------------------------------
-- Module interface
---------------------------------------------------------------------------

function M:Enable()
    if not frame then CreateScreenFrame() end
    if not plateRow then CreatePlateRow() end
    frame:SetScale(M.db.scale)
    lastCP = nil
    -- Instant reaction to target / nameplate changes; polling covers the rest.
    events:RegisterEvent("PLAYER_TARGET_CHANGED")
    pcall(events.RegisterEvent, events, "NAME_PLATE_UNIT_ADDED")
    pcall(events.RegisterEvent, events, "NAME_PLATE_UNIT_REMOVED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    ticker:SetScript("OnUpdate", OnUpdate)
    Update(true)
    ApplyGameCombo()
end

function M:Disable()
    ticker:SetScript("OnUpdate", nil)
    events:UnregisterAllEvents()
    if frame then frame:Hide() end
    if plateRow then DetachFromPlate() end
    -- Give the game its combo points back while the module is off.
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    ApplyGameCombo()
end

function M:SetLocked(locked)
    locked = locked and not self.moving
    UC:ApplyLock(frame, locked)
    if self.enabled then Update(true) end
end

function M:SetTest(on)
    testMode = on
    testStart = GetTime() -- the build-up starts at 0
    if frame and self.enabled then Update(true) end
end

function M:Refresh()
    if frame then frame:SetScale(M.db.scale) end
    if plateRow and currentPlate then AttachToPlate(currentPlate) end
    if self.enabled then Update(true) end
    ApplyGameCombo()
end

-- The module's own "Move" checkbox: shows only this module's frames so they
-- can be dragged, without unlocking everything. Ends when the settings close.
function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

UC:RegisterModule("ComboPoints", M, "ROGUE")
