----------------------------------------------------------------------
-- UP: Gatherer
-- Cycles between Find Herbs and Find Minerals while you move.
-- If only one of the two is known, that one is simply kept active.
-- Based on TrackingCycler, but built into the panel (no data broker needed).
----------------------------------------------------------------------
local ADDON, ns = ...
local L = ns.L

local G = {
    key = "gatherer",
    name = "UP: Gatherer",
    order = 3,
    icon = "Interface\\Icons\\INV_Pick_02",
    tooltipBar = true,
    tooltipSide = true,
}
ns.Gatherer = G

local INTERVAL     = 1.6     -- minimum (and default) seconds between two tracking changes
local MAX_INTERVAL = 60      -- longest setting
local HERBS_ID     = 2383    -- Find Herbs
local MINERALS_ID  = 2580    -- Find Minerals

local function Cfg() return ns.db and ns.db.gatherer end

---------------------------------------------------------------- Spell helpers
-- (the client may offer the old or the new spell API)
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local n = C_Spell.GetSpellName(id)
        if n then return n end
    end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

local function SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    if GetSpellTexture then return GetSpellTexture(id) end
end

local function Usable(name)
    if not name then return false end
    if C_Spell and C_Spell.IsSpellUsable then return C_Spell.IsSpellUsable(name) and true or false end
    if IsUsableSpell then return IsUsableSpell(name) and true or false end
    return false
end

-- does the character know the tracking spell (Herbalism -> Find Herbs, Mining -> Find Minerals)?
-- true when the client cannot tell, so the feature is never hidden by mistake
local function Known(id)
    local ok, known = pcall(function()
        if IsPlayerSpell then return IsPlayerSpell(id) and true or false end
        if IsSpellKnown then return IsSpellKnown(id) and true or false end
        if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(id) and true or false end
    end)
    if ok and known ~= nil then return known end
    return true
end

G.Known = Known
G.HERBS_ID, G.MINERALS_ID = HERBS_ID, MINERALS_ID

function G.IsAvailable()
    return Known(HERBS_ID) or Known(MINERALS_ID)
end

-- The tracking spells play a sound every time they are switched. There is no way to mute only that
-- sound, so the effect sounds are switched off for a moment around the cast and restored right after.
local muteBusy = false
local function SfxBack()
    muteBusy = false
    local c = Cfg()
    if c then c.sfxMuted = nil end
    pcall(SetCVar, "Sound_EnableSFX", "1")
end
local function MuteBriefly()
    local c = Cfg()
    if muteBusy or not c or c.muteToggle == false then return end
    local ok, on = pcall(GetCVar, "Sound_EnableSFX")
    if not ok or on ~= "1" then return end              -- already off: nothing to mute or restore
    local lat = 0.1
    if GetNetStats then
        local _, _, home, world = GetNetStats()
        lat = math.max(home or 0, world or 0) / 1000
    end
    muteBusy = true
    c.sfxMuted = true                                   -- remembered, in case the game is closed in this moment
    if pcall(SetCVar, "Sound_EnableSFX", "0") then
        C_Timer.After(math.min(0.6, 0.2 + lat * 2), SfxBack)
    else
        muteBusy = false; c.sfxMuted = nil
    end
end

local function Cast(name)
    if not (name and CastSpellByName) then return end
    pcall(MuteBriefly)
    pcall(CastSpellByName, name)
end

-- never leave the effect sounds off: restore when leaving the game or after a crash during the short moment
ns.RegisterEvent("PLAYER_LOGOUT", function() if muteBusy then SfxBack() end end)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    local c = Cfg()
    if c and c.sfxMuted and not muteBusy then SfxBack() end
end)

-- seconds between two changes while cycling (setting; never below the minimum)
local function Interval()
    local c = Cfg()
    local v = c and tonumber(c.interval) or INTERVAL
    return math.max(INTERVAL, math.min(MAX_INTERVAL, v))
end

---------------------------------------------------------------- State
local current = "herbalism"       -- tracking that was cast last
local nexttick = GetTime() + INTERVAL
local x, y = nil, nil
local last_movement = 0

local function GetPosition()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local ok, nx, ny = pcall(function()
        local mapID = C_Map.GetBestMapForUnit("player")
        if not mapID then return end
        local pos = C_Map.GetPlayerMapPosition(mapID, "player")
        if pos and pos.GetXY then return pos:GetXY() end
    end)
    if ok then return nx, ny end
end

---------------------------------------------------------------- Cycling
-- Is this tracking currently active on the player? true / false, or nil if the client can't tell
local function HasAura(name)
    local ok, result = pcall(function()
        if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
            return C_UnitAuras.GetAuraDataBySpellName("player", name) ~= nil
        end
        if AuraUtil and AuraUtil.FindAuraByName then
            return AuraUtil.FindAuraByName(name, "player") ~= nil
        end
    end)
    if ok then return result end
end

local lastSingle   -- single-spell mode when the active state can't be read: spell cast already

local frame = CreateFrame("Frame")
local acc = 0
frame:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.1 then return end
    acc = 0

    local cfg = Cfg()
    if not ns.ready or not cfg or not cfg.enabled or IsResting() then return end
    if SpellIsTargeting and SpellIsTargeting() then
        nexttick = GetTime() + 2.7
        return
    end
    if GetCursorInfo() then return end

    local inCombat = InCombatLockdown() or UnitAffectingCombat("player")
    local now = GetTime()
    local herbs, minerals = SpellName(HERBS_ID), SpellName(MINERALS_ID)
    local canHerbs, canMinerals = Usable(herbs), Usable(minerals)

    if (not inCombat or IsMounted()) and (canHerbs and canMinerals) then
        -- both trackings known: cycle between them while moving
        local newx, newy = GetPosition()
        if not (newx == x and newy == y) then
            x, y = newx, newy
            last_movement = now
            if now >= nexttick then
                if current == "herbalism" then
                    Cast(minerals)
                    current = "mining"
                else
                    Cast(herbs)
                    current = "herbalism"
                end
                nexttick = now + Interval()
                ns.Refresh()
            end
        elseif last_movement + 0.4 < now then
            nexttick = now + 1.25
        end
    elseif (not inCombat or IsMounted()) and (canHerbs or canMinerals) then
        -- only one of the two is known: just keep that tracking switched on
        local name = canHerbs and herbs or minerals
        local kind = canHerbs and "herbalism" or "mining"
        if current ~= kind then
            current = kind
            ns.Refresh()
        end
        if now >= nexttick then
            local active = HasAura(name)
            if active == false or (active == nil and lastSingle ~= name) then
                Cast(name)
                lastSingle = name
                nexttick = now + INTERVAL
            else
                nexttick = now + 2
            end
        end
    elseif last_movement + 0.4 < now then
        nexttick = now + 1.25
    end
end)

-- Errors after which the next change is postponed
local CANCEL_NAMES = {
    "ERR_NO_ATTACK_TARGET", "ERR_SPELL_COOLDOWN", "ERR_ABILITY_COOLDOWN", "ERR_GENERIC_NO_TARGET",
    "ERR_OUT_OF_RAGE", "ERR_BADATTACKFACING", "SPELL_FAILED_LINE_OF_SIGHT", "ERR_USE_TOO_FAR",
    "SPELL_FAILED_NOPATH", "SPELL_FAILED_MOVING", "ERR_BADATTACKPOS", "ERR_OUT_OF_RANGE",
    "SPELL_FAILED_NOT_BEHIND",
}
local cancel = {}
for _, name in ipairs(CANCEL_NAMES) do
    local text = _G[name]
    if text then cancel[text] = true end
end

local function Active()
    local cfg = Cfg()
    return ns.ready and cfg and cfg.enabled and not IsResting()
end

ns.RegisterEvent("UI_ERROR_MESSAGE", function(_, ...)
    if not Active() then return end
    for i = 1, select("#", ...) do
        if cancel[select(i, ...)] then
            nexttick = GetTime() + 2.7
            return
        end
    end
end)

-- After resurrecting, switch a tracking back on
local function Restore()
    lastSingle = nil
    if not Active() then return end
    local minerals, herbs = SpellName(MINERALS_ID), SpellName(HERBS_ID)
    if Usable(minerals) then
        Cast(minerals)
    elseif Usable(herbs) then
        Cast(herbs)
    end
end
ns.RegisterEvent("SPELLS_CHANGED", function() if ns.ready then ns.Refresh() end end)
ns.RegisterEvent("PLAYER_UNGHOST", Restore)
ns.RegisterEvent("PLAYER_ALIVE", Restore)

---------------------------------------------------------------- Panel
function G.OnInit()
    ns.db.gatherer = ns.db.gatherer or {}
    local c = ns.db.gatherer
    if c.enabled == nil then c.enabled = true end
end

-- the tracking shown on the panel: the one cast last, unless the character does not know it
local function ShownID()
    local id = current == "herbalism" and HERBS_ID or MINERALS_ID
    if not Known(id) then
        local other = id == HERBS_ID and MINERALS_ID or HERBS_ID
        if Known(other) then return other end
    end
    return id
end

function G.GetText()
    local c = Cfg()
    if not c or not c.enabled then return "|cff888888" .. L["Off"] .. "|r" end
    return SpellName(ShownID()) or ""
end

-- no text on the narrow left/right panel (the icon already shows the tracking)
function G.GetSideText() return "" end

function G.GetIcon()
    local c = Cfg()
    local tex = SpellIcon(ShownID())
    return tex or G.icon, not (c and c.enabled)
end

function G.OnClick()
    local c = Cfg()
    if not c then return end
    c.enabled = not c.enabled
    lastSingle = nil
    ns.Refresh()
end

function G.Tooltip(_, tt)
    local c = Cfg()
    local herbs, minerals = SpellName(HERBS_ID), SpellName(MINERALS_ID)
    tt:AddLine("UP: Gatherer", 1, 0.82, 0)
    tt:AddDoubleLine(L["Status"], (c and c.enabled) and ("|cff33ff33" .. L["Enabled"] .. "|r") or ("|cffff5555" .. L["Disabled"] .. "|r"),
        1, 1, 1, 1, 1, 1)
    if c and c.enabled then
        tt:AddDoubleLine(L["Tracking"], SpellName(ShownID()) or "-", 1, 1, 1, 1, 1, 1)
    end
    if not (Usable(herbs) or Usable(minerals)) then
        tt:AddLine(L["Requires %s or %s"]:format(herbs or "?", minerals or "?"), 1, 0.5, 0.2)
    end
    tt:AddLine(" ")
    tt:AddLine("|cff9d9d9d" .. L["Click to toggle cycling"] .. "|r")
end

---------------------------------------------------------------- Node level in the minimap tooltip
-- Hovering a herb or ore on the minimap adds the skill needed to gather it, coloured by how
-- the node compares to your skill: red = too high, orange / yellow / green / grey = skill-up chances.
-- Names are matched in English (other languages are not covered yet).
local NODES = {}
local function AddNodes(prof, list)
    for name, req in pairs(list) do NODES[name:lower()] = { prof = prof, req = req } end
end
AddNodes("herb", {
    ["Peacebloom"] = 1, ["Silverleaf"] = 1, ["Swiftthistle"] = 1, ["Earthroot"] = 15, ["Mageroyal"] = 50,
    ["Briarthorn"] = 70, ["Stranglekelp"] = 85, ["Bruiseweed"] = 100, ["Wild Steelbloom"] = 115,
    ["Grave Moss"] = 120, ["Kingsblood"] = 125, ["Liferoot"] = 150, ["Fadeleaf"] = 160, ["Goldthorn"] = 170,
    ["Khadgar's Whisker"] = 185, ["Wintersbite"] = 195, ["Firebloom"] = 205, ["Purple Lotus"] = 210,
    ["Arthas' Tears"] = 220, ["Sungrass"] = 230, ["Blindweed"] = 235, ["Ghost Mushroom"] = 245,
    ["Gromsblood"] = 250, ["Golden Sansam"] = 260, ["Dreamfoil"] = 270, ["Mountain Silversage"] = 280,
    ["Plaguebloom"] = 285, ["Icecap"] = 290, ["Black Lotus"] = 300,
    ["Felweed"] = 300, ["Dreaming Glory"] = 315, ["Ragveil"] = 325, ["Terocone"] = 325, ["Flame Cap"] = 335,
    ["Ancient Lichen"] = 340, ["Netherbloom"] = 350, ["Nightmare Vine"] = 365, ["Mana Thistle"] = 375,
    ["Goldclover"] = 350, ["Tiger Lily"] = 375, ["Talandra's Rose"] = 385, ["Firethorn"] = 360,
    ["Adder's Tongue"] = 400, ["Lichbloom"] = 425, ["Icethorn"] = 435, ["Frost Lotus"] = 450,
})
AddNodes("ore", {
    ["Copper Vein"] = 1, ["Tin Vein"] = 65, ["Incendicite Mineral Vein"] = 65, ["Silver Vein"] = 75,
    ["Lesser Bloodstone Deposit"] = 75, ["Iron Deposit"] = 125, ["Indurium Mineral Vein"] = 150,
    ["Gold Vein"] = 155, ["Mithril Deposit"] = 175, ["Truesilver Deposit"] = 230, ["Dark Iron Deposit"] = 230,
    ["Small Thorium Vein"] = 245, ["Rich Thorium Vein"] = 275,
    ["Fel Iron Deposit"] = 300, ["Adamantite Deposit"] = 325, ["Rich Adamantite Deposit"] = 350,
    ["Khorium Vein"] = 375, ["Cobalt Deposit"] = 350, ["Rich Cobalt Deposit"] = 375,
    ["Saronite Deposit"] = 400, ["Rich Saronite Deposit"] = 425, ["Titanium Vein"] = 450,
})

-- your current Herbalism / Mining skill (nil when the client cannot tell)
local function GatherSkills()
    local names = { [(SpellName(2366) or "Herbalism"):lower()] = "herb", [(SpellName(2575) or "Mining"):lower()] = "ore",
                    herbalism = "herb", mining = "ore" }
    local out = {}
    -- classic skill list
    pcall(function()
        for i = 1, (GetNumSkillLines and GetNumSkillLines() or 0) do
            local name, header, _, rank = GetSkillLineInfo(i)
            if name and not header and not (issecretvalue and issecretvalue(name)) then
                local kind = names[name:lower()]
                if kind and type(rank) == "number" then out[kind] = rank end
            end
        end
    end)
    -- newer profession API (skill line 182 = Herbalism, 186 = Mining)
    if not (out.herb or out.ore) then
        pcall(function()
            if GetProfessions and GetProfessionInfo then
                for _, idx in pairs({ GetProfessions() }) do
                    local name, _, rank, _, _, _, skillLine = GetProfessionInfo(idx)
                    local kind = skillLine == 182 and "herb" or skillLine == 186 and "ore"
                        or (name and names[name:lower()])
                    if kind and type(rank) == "number" then out[kind] = rank end
                end
            end
        end)
    end
    return out
end

local function LevelColor(skill, req)
    if not skill then return "ffffff" end
    local d = skill - req
    if d < 0 then return "ff3333" end      -- cannot gather yet
    if d < 25 then return "ff8040" end     -- orange
    if d < 50 then return "ffff00" end     -- yellow
    if d < 100 then return "40c040" end    -- green
    return "9d9d9d"                        -- grey
end

local nodeBusy, nodeDebug, lastDump
function G.ToggleNodeDebug()
    nodeDebug = not nodeDebug
    lastDump = nil
    print("|cff33ccffUP node debug:|r " .. (nodeDebug and "on - hover a node on the minimap" or "off"))
end

local function DumpTooltip(tt, why)
    local tname = tt:GetName() or "?"
    local owner = tt:GetOwner()
    local lines = {}
    for i = 1, tt:NumLines() do
        local fs = _G[tname .. "TextLeft" .. i]
        local t = fs and fs:GetText()
        if t and issecretvalue and issecretvalue(t) then t = "<secret>" end
        lines[#lines + 1] = i .. "=" .. tostring(t)
    end
    local sk = GatherSkills()
    why = why .. " skills(herb=" .. tostring(sk.herb) .. ",ore=" .. tostring(sk.ore) .. ")"
    local line = string.format("%s | owner=%s | minimapFlag=%s | mouseOverMinimap=%s | %s", why,
        owner and (owner.GetName and owner:GetName() or "unnamed") or "nil", tostring(tt.upMinimap),
        tostring(Minimap and Minimap:IsMouseOver()), table.concat(lines, " | "))
    if line ~= lastDump then
        lastDump = line
        print("|cff33ccffUP node:|r " .. line)
    end
end

local function AddNodeLevels(tt)
    if nodeDebug and Minimap and Minimap:IsMouseOver() then pcall(DumpTooltip, tt, "seen") end
    local c = Cfg()
    if nodeBusy or not c or c.nodeLevel == false or tt.upNodes or not ns.IsFeatureShown(G) then return end
    if tt.IsForbidden and tt:IsForbidden() then return end
    local owner = tt:GetOwner()
    local isMap = tt.upMinimap or owner == Minimap
        or (owner == UIParent and Minimap and Minimap:IsMouseOver() and Minimap:IsVisible())
    local tname = tt:GetName()
    if not tname then return end
    do
        -- node in the world: "Silverleaf" / "Herbalism" -> add the needed skill to the profession line
        local first = _G[tname .. "TextLeft1"]
        local ftext = first and tt:NumLines() >= 2 and first:GetText()
        if ftext and not (issecretvalue and issecretvalue(ftext)) then
        local plainName = (ftext:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):match("^%s*(.-)%s*$")):lower()
        local node = NODES[plainName]
        if node then
        local profNames = node.prof == "herb" and { [(SpellName(2366) or ""):lower()] = true, herbalism = true, ["herb gathering"] = true }
            or { [(SpellName(2575) or ""):lower()] = true, mining = true }
        for i = 2, tt:NumLines() do
            local fs = _G[tname .. "TextLeft" .. i]
            local text = fs and fs:GetText()
            if text and not (issecretvalue and issecretvalue(text)) and not text:find("%(%d+%)|r$") then
                local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$")
                if profNames[plain:lower()] then
                    local skills = GatherSkills()
                    -- the game colours the profession line by difficulty: use exactly that colour,
                    -- and remember it so the minimap tooltip can show the same one
                    local col
                    local okc, r, g, b = pcall(fs.GetTextColor, fs)
                    if okc and type(r) == "number" and not (issecretvalue and issecretvalue(r)) then
                        col = string.format("%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
                        c.nodeColors = c.nodeColors or {}
                        c.nodeColors[plainName] = { skill = skills[node.prof], hex = col }
                    end
                    col = col or LevelColor(skills[node.prof], node.req)
                    fs:SetText(string.format("%s |cff%s(%d)|r", text, col, node.req))
                    tt.upNodes = true
                    nodeBusy = true
                    tt:Show()
                    nodeBusy = false
                    return
                end
            end
        end
        end
        end
    end
    if not isMap then return end
    local skills
    local changed
    for i = 1, tt:NumLines() do
        local fs = _G[tname .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if text and not (issecretvalue and issecretvalue(text)) then
            -- the line starts with a texture escape for the node icon: |Tpath:size|t Name
            local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
            plain = plain:match("^%s*(.-)%s*$")
            local node = NODES[plain:lower()]
            if node then
                skills = skills or GatherSkills()
                -- keep the node icon, colour the name and the level
                local icon = text:match("^%s*(|T.-|t)") or text:match("^%s*(|A.-|a)")
                local col = LevelColor(skills[node.prof], node.req)
                -- same colour the game showed on the world tooltip of this node at your current skill
                local seen = c.nodeColors and c.nodeColors[plain:lower()]
                if seen and seen.skill == skills[node.prof] and seen.hex then col = seen.hex end
                fs:SetText(string.format("%s|cff%s%s (%d)|r", icon and (icon .. " ") or "", col, plain, node.req))
                changed = true
            end
        end
    end
    if changed then
        tt.upNodes = true
        nodeBusy = true
        tt:Show()      -- resize to fit the longer text
        nodeBusy = false
    end
end

do
    local tt = GameTooltip
    local function Run(self)
        if self ~= GameTooltip then return end
        pcall(AddNodeLevels, self)
    end
    local kind = Enum and Enum.TooltipDataType and Enum.TooltipDataType.MinimapMouseover
    if kind and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
        TooltipDataProcessor.AddTooltipPostCall(kind, function(self)
            if self == GameTooltip then self.upMinimap = true end
            Run(self)
        end)
    end
    if tt.SetMinimapMouseover then
        hooksecurefunc(tt, "SetMinimapMouseover", function(self) self.upMinimap = true; Run(self) end)
    end
    hooksecurefunc(tt, "Show", Run)
    tt:HookScript("OnShow", Run)
    tt:HookScript("OnTooltipCleared", function(self) self.upNodes = nil; self.upMinimap = nil end)
end

function G.BuildSettings()
    local c = Cfg()
    if not G.IsAvailable() then return {} end
    local v = Interval()
    local e = {
        { kind = "check", text = L["Cycling enabled"], checked = (c and c.enabled) and true or false,
          func = function() c.enabled = not c.enabled; lastSingle = nil; ns.Refresh() end },
        -- seconds between two changes: from the minimum (default) up to 60, whole seconds above the minimum
        { kind = "stepper", text = L["Seconds between cycles"],
          display = (v == math.floor(v)) and string.format("%d", v) or string.format("%.1f", v),
          change = function(dir)
              local n
              if dir > 0 then n = math.floor(v) + 1 else n = math.ceil(v) - 1 end
              c.interval = math.max(INTERVAL, math.min(MAX_INTERVAL, n))
              nexttick = math.min(nexttick, GetTime() + c.interval)
          end },
    }
    e[#e + 1] = { kind = "check", text = L["Mute the sound when switching tracking"], checked = not (c and c.muteToggle == false),
                  func = function() c.muteToggle = (c.muteToggle == false) and true or false end }
    e[#e + 1] = { kind = "check", text = L["Show node level in the minimap tooltip"], checked = not (c and c.nodeLevel == false),
                  func = function() c.nodeLevel = (c.nodeLevel == false) and true or false end }
    -- sparkles on herbs and ore veins (needs the matching tracking spell)
    local bqe = G.BQELoaded and G.BQELoaded()
    local function opt(key) return c and c[key] == true end
    local function toggle(key) c[key] = not opt(key); if ns.RefreshSparkles then ns.RefreshSparkles() end end
    e[#e + 1] = { kind = "section", text = L["Sparkles"] }
    -- the global game setting, the same one Better Quest Enhancer uses: shows its real state, and
    -- cannot be changed here while that addon is enabled
    e[#e + 1] = { kind = "check", text = L["Make herbs and ores glow"], checked = G.GlowOn and G.GlowOn() or false,
                  disabled = bqe, func = function() if G.SetGlow then G.SetGlow(not G.GlowOn()) end end }
    if bqe then
        e[#e + 1] = { kind = "label", text = L["Managed by Better Quest Enhancer while it is enabled."] }
    end
    e[#e + 1] = { kind = "section", text = L["Nearby herbs and ores"] }
    if Known(HERBS_ID) then
        e[#e + 1] = { kind = "check", text = L["Sparkle on herbs"], checked = opt("sparkleHerbs"),
                      func = function() toggle("sparkleHerbs") end }
    end
    if Known(MINERALS_ID) then
        e[#e + 1] = { kind = "check", text = L["Sparkle on ores"], checked = opt("sparkleOre"),
                      func = function() toggle("sparkleOre") end }
    end
    e[#e + 1] = { kind = "label", text = L["Doesn't work during combat."] }
    if not bqe then
        e[#e + 1] = { kind = "label", text = L["Want the same effect on quest items, and much more? Download the addon Better Quest Enhancer."] }
    end
    return e
end

ns.RegisterFeature(G)
