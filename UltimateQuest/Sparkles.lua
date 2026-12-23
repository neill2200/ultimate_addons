-- Ultimate Quest - Quest object sparkles
-- Objects your quests need sparkle when you are close to them.
-- Blizzard's soft targeting always picks one interaction target (the
-- "softinteract" unit) and can give it a nameplate; a small cluster of glints
-- is hung on that nameplate. Its state ("ready", "far", "locked") comes from
-- the interact range check and the cursor icon.
--
-- Soft-target handling and glint animation based on Forever Loot Sparkles
-- by Ashtar Senior (GPL-3.0-or-later).

local ADDON_NAME, ns = ...;
local L = ns.L;

local SOFT = "softinteract";
local TEXTURE = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\Glint";
local FALLBACK_TEXTURE = "Interface\\Cooldown\\star4";

-- Option key per object category.
local CATEGORY_OPTIONS = {
	quest = "sparkleQuest",
};

local RANGE = 60;          -- soft target range in yards, the game still drops the target past about 15 yards
local ARC = 2;             -- 0 = straight ahead, 1 = in front, 2 = all around
local OFFSET_Y = -45;      -- from the nameplate down to the object (pixels)
local SPREAD = 46;         -- radius the glints appear in (pixels)
local GLINT_SIZE = 34;
local GLINT_COUNT = 7;
local GOLD = { 1, 0.88, 0.52 };
local GREY = { 0.62, 0.62, 0.62 };

local POLL_INTERVAL = 0.12; -- re-check of target and state (seconds)
local FADE_IN = 0.35;
local BLEND_TIME = 0.30;    -- fade between states
local STATE_DELAY = 0.15;   -- a state must hold this long before it shows (no flicker at the range edge)
local LOCK_DELAY = 0.60;    -- same for "locked", confirmed more carefully

-- Cvars this module changes; their original values are saved and put back
-- once every category is switched off.
local MANAGED_CVARS = {
	"SoftTargetInteract", "SoftTargetNameplateInteract", "SoftTargetInteractRange",
	"SoftTargetInteractArc", "SoftTargetInteractOnlyInRange",
	"SoftTargetIconInteract", "SoftTargetIconGameObject", "SoftTargetLowPriorityIcons",
};

-- Cursor files (Interface\Cursor\*.blp) -> category
local CURSOR_CATEGORY = {
	Mine = "other",
	GatherHerbs = "other",
	Quest = "quest", QuestRepeatable = "quest", QuestTurnIn = "quest",
	Interact = "other", PickLock = "other", LootAll = "other", Pickup = "other",
};

-- The client returns a fileID, a path (Interface\Cursor\Mine) or an atlas name
-- (Cursor_Crosshair_UnableMine_64), so keywords are searched in the string.
local CURSOR_KEYWORDS = {
	{ "gather", "other" },
	{ "mine", "other" },
	{ "quest", "quest" },
	{ "lootall", "other" },
	{ "pickup", "other" },
	{ "picklock", "other" },
	{ "interact", "other" },
};

local seenNPC = false;      -- the current interaction target was seen to be no world object
local gateOpen;             -- is the game's own target nameplate on? nil = apply again
local pendingCVars = false; -- "apply" or "restore" once combat ends
local directWorks = false;  -- GetNamePlateForUnit("softinteract") has worked for an object
local activeUnits = {};     -- nameplateN token -> true
local cursorLookup = {};    -- fileID -> { category, greyed out }
local questTexts = {};      -- unfinished objectives, lower case without counters
local questsDirty = true;

local sparkle = {};         -- the one sparkle frame and its animation state

local sin, cos, sqrt, random, min, max, pi = math.sin, math.cos, math.sqrt, math.random, math.min, math.max, math.pi;

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value);
end

-- Calls that touch other units can error or return secret values; both count as "unknown"
local function SafeCall(func, ...)
	if not func then
		return nil;
	end
	local ok, result = pcall(func, ...);
	if not ok or IsSecret(result) then
		return nil;
	end
	return result;
end

local function Lerp(a, b, t)
	return a + (b - a) * t;
end

local function Approach(value, target, step)
	if value < target then
		return min(value + step, target);
	end
	return max(value - step, target);
end

local function IsActive()
	local db = ns.db
	if not db then
		return false;
	end
	for _, key in pairs(CATEGORY_OPTIONS) do
		if db[key] then
			return true;
		end
	end
	return false;
end

---------------------------------------------------------------------------
-- Cvars
---------------------------------------------------------------------------

local function GetCVarValue(name)
	local ok, value = pcall(C_CVar.GetCVar, name);
	if ok then
		return value;
	end
end

-- Only touches cvars this client knows
local function SetCVarValue(name, value)
	if GetCVarValue(name) == nil then
		return;
	end
	pcall(C_CVar.SetCVar, name, tostring(value));
end

-- The game's nameplate on the interaction target, which the sparkle hangs on.
-- It is only switched on for objects that get a sparkle, so NPCs, mailboxes
-- and the like still work with the interact key without a nameplate popping up.
local function SetGate(open)
	if open == gateOpen or InCombatLockdown() then
		return;
	end
	gateOpen = open;
	SetCVarValue("SoftTargetNameplateInteract", open and 1 or 0);
end

local Evaluate;

local function ApplyCVars()
	if InCombatLockdown() then
		pendingCVars = "apply";
		return;
	end
	local db = ns.db;
	db.sparkleSavedCVars = db.sparkleSavedCVars or {};
	for _, name in ipairs(MANAGED_CVARS) do
		if db.sparkleSavedCVars[name] == nil then
			db.sparkleSavedCVars[name] = GetCVarValue(name) or false;
		end
	end
	SetCVarValue("SoftTargetInteract", 3);          -- interaction soft target always on
	SetCVarValue("SoftTargetInteractRange", RANGE);
	SetCVarValue("SoftTargetInteractArc", ARC);
	SetCVarValue("SoftTargetInteractOnlyInRange", 0); -- also find objects outside interact range
	-- World objects only get a soft-target nameplate (which the sparkle hangs
	-- on) with SoftTargetIconGameObject on. The icon drawn on that nameplate
	-- (gear, pickaxe ...) is Blizzard's SoftTargetIconInteract, kept off: the
	-- sparkle marks the object.
	SetCVarValue("SoftTargetIconGameObject", 1);
	SetCVarValue("SoftTargetIconInteract", 0);
	SetCVarValue("SoftTargetLowPriorityIcons", 1);
	gateOpen = nil;
	Evaluate();
end

local function RestoreCVars()
	if InCombatLockdown() then
		pendingCVars = "restore";
		return;
	end
	local db = ns.db;
	if not db.sparkleSavedCVars then
		return;
	end
	for name, value in pairs(db.sparkleSavedCVars) do
		if value ~= false then
			SetCVarValue(name, value);
		end
	end
	db.sparkleSavedCVars = nil;
	gateOpen = nil;
end

---------------------------------------------------------------------------
-- Classification
---------------------------------------------------------------------------

local probe = UIParent:CreateTexture(nil, "BACKGROUND"); -- hidden, reads the cursor icon
probe:Hide();

if GetFileIDFromPath then
	for name, category in pairs(CURSOR_CATEGORY) do
		for _, prefix in ipairs({ "", "Unable" }) do
			local path = "Interface\\Cursor\\" .. prefix .. name;
			local id = SafeCall(GetFileIDFromPath, path) or SafeCall(GetFileIDFromPath, path .. ".blp");
			if id then
				cursorLookup[id] = { category, prefix ~= "" };
			end
		end
	end
end

local function NormalizeText(text)
	text = text:lower():gsub("\194\160", " "); -- non-breaking space
	text = text:gsub("\226\128\153", "'");     -- typographic apostrophe
	text = text:gsub("%d+%s*/%s*%d+", "");
	text = text:gsub("^[%s:%-]+", ""):gsub("[%s:%-]+$", "");
	return text;
end

local function RebuildQuestTexts()
	questsDirty = false;
	wipe(questTexts);
	if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then
		return;
	end
	local modern = C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetQuestIDForLogIndex;
	for index = 1, SafeCall(modern and C_QuestLog.GetNumQuestLogEntries or GetNumQuestLogEntries) or 0 do
		local questID;
		if modern then
			questID = SafeCall(C_QuestLog.GetQuestIDForLogIndex, index);
		elseif GetQuestLogTitle then
			local ok, _, _, _, isHeader, _, _, _, id = pcall(GetQuestLogTitle, index);
			if ok and not isHeader then
				questID = id;
			end
		end
		local objectives = type(questID) == "number" and SafeCall(C_QuestLog.GetQuestObjectives, questID);
		if type(objectives) == "table" then
			for _, objective in ipairs(objectives) do
				local text = objective.text;
				if not objective.finished and type(text) == "string" and not IsSecret(text) then
					text = NormalizeText(text);
					if #text >= 4 then
						questTexts[#questTexts + 1] = text;
					end
				end
			end
		end
	end
end

-- Is the object's name part of an unfinished objective ("Soaked Saw: 0/1"), or
-- the objective part of its name ("Supplies" in "Crate of Supplies")?
local function MatchesObjective(name)
	if type(name) ~= "string" or #name < 4 then
		return false;
	end
	if questsDirty then
		RebuildQuestTexts();
	end
	name = NormalizeText(name);
	for _, text in ipairs(questTexts) do
		if text:find(name, 1, true) or (#text >= 5 and name:find(text, 1, true)) then
			return true;
		end
	end
	return false;
end

local QUEST_LINE_TYPE = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.QuestObjective;

local function IsQuestRelated(unit, name)
	if C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest
		and SafeCall(C_QuestLog.UnitIsRelatedToActiveQuest, unit) == true then
		return true;
	end
	if QUEST_LINE_TYPE and C_TooltipInfo and C_TooltipInfo.GetUnit then
		local data = SafeCall(C_TooltipInfo.GetUnit, unit);
		if data and data.lines then
			for _, line in ipairs(data.lines) do
				if line.type == QUEST_LINE_TYPE then
					return true;
				end
			end
		end
	end
	return MatchesObjective(name);
end

-- Category and "greyed out" flag (Unable variant: can't interact right now) of a cursor name
local function ReadCursorName(name)
	if type(name) ~= "string" then
		return nil;
	end
	name = name:lower();
	local blocked = name:find("unable", 1, true) ~= nil;
	for _, entry in ipairs(CURSOR_KEYWORDS) do
		if name:find(entry[1], 1, true) then
			return entry[2], blocked;
		end
	end
	return nil, blocked;
end

-- Returns the object's category and whether its cursor is greyed out
local function Classify(unit, name)
	local category, blocked;
	if SafeCall(SetUnitCursorTexture, probe, unit, nil, true) then
		local texture = probe:GetTexture();
		local atlas = probe.GetAtlas and probe:GetAtlas();
		if IsSecret(texture) then
			texture = nil;
		end
		if IsSecret(atlas) then
			atlas = nil;
		end
		local known = type(texture) == "number" and cursorLookup[texture];
		if known then
			category, blocked = known[1], known[2];
		else
			category, blocked = ReadCursorName(texture);
			if not category then
				local fromAtlas, atlasBlocked = ReadCursorName(atlas);
				category, blocked = fromAtlas, blocked or atlasBlocked;
			end
		end
	end
	if IsQuestRelated(unit, name) then
		category = "quest";
	end
	return category, blocked or false;
end

-- "ready": can interact; "far": too far; "locked": in range but the game
-- refuses (skill too low, object locked …)
local function ReadState(unit, blocked)
	local inRange = UnitIsInInteractRange and SafeCall(UnitIsInInteractRange, unit);
	if inRange == false then
		return "far";
	end
	if blocked then
		return inRange == true and "locked" or "far";
	end
	return "ready";
end

---------------------------------------------------------------------------
-- Target
---------------------------------------------------------------------------

local function GetNamePlate(unit)
	return C_NamePlate and SafeCall(C_NamePlate.GetNamePlateForUnit, unit);
end

-- true, false, or nil when the client won't say (secret values). A world
-- object does not "exist" as far as UnitExists is concerned.
local function SoftTargetExists()
	local isUnit, isObject = SafeCall(UnitExists, SOFT), SafeCall(UnitIsGameObject, SOFT);
	if isUnit == true or isObject == true then
		return true;
	end
	if isUnit == false and isObject == false then
		return false;
	end
	return nil;
end

-- Returns the unit token to query, its nameplate (nil if the game doesn't show
-- it, or not yet) and, without a readable target, whether that is for lack of
-- knowing. Until "softinteract" has given the nameplate of a world object on
-- this client, the visible nameplates are searched as well.
local function ResolveTarget()
	local exists = SoftTargetExists();
	if exists == false then
		return nil;
	end
	local plate = GetNamePlate(SOFT);
	if plate then
		if not directWorks and SafeCall(UnitIsGameObject, SOFT) == true then
			directWorks = true;
		end
		return SOFT, plate;
	end
	if not directWorks then
		for unit in pairs(activeUnits) do
			if SafeCall(UnitIsGameObject, unit) == true or SafeCall(UnitIsUnit, unit, SOFT) == true then
				plate = GetNamePlate(unit);
				if plate then
					return unit, plate;
				end
			end
		end
	end
	if exists then
		return SOFT, nil;
	end
	return nil, nil, true;
end

---------------------------------------------------------------------------
-- Sparkle
---------------------------------------------------------------------------

-- Places a glint somewhere new in a flattened disc, after a short dark pause
local function Respawn(glint, now)
	local angle, reach = random() * 2 * pi, sqrt(random());
	glint.x, glint.y = cos(angle) * reach * SPREAD, sin(angle) * reach * SPREAD * 0.75;
	glint.life = 0.6 + 0.8 * random();
	glint.scale = 0.5 + 0.7 * random();
	glint.angle = random() * 2 * pi;
	glint.turn = (random() - 0.5) * 2;
	glint.age = now and 0 or -0.6 * random();
end

local function Animate(self, elapsed)
	if elapsed > 0.1 then
		elapsed = 0.1; -- no jump after a frame freeze
	end
	sparkle.appear = Approach(sparkle.appear, 1, elapsed / FADE_IN);
	sparkle.ready = Approach(sparkle.ready, sparkle.state == "ready" and 1 or 0, elapsed / BLEND_TIME);
	sparkle.locked = Approach(sparkle.locked, sparkle.state == "locked" and 1 or 0, elapsed / BLEND_TIME);

	local ready, locked = sparkle.ready, sparkle.locked;
	-- dimmer and calmer out of range, grey and slow on a locked object
	local alpha = sparkle.appear * Lerp(0.55, 1, ready) * (1 - 0.55 * locked);
	local speed = Lerp(0.8, 1.2, ready) * (1 - 0.5 * locked);
	local r = Lerp(GOLD[1], GREY[1], locked);
	local g = Lerp(GOLD[2], GREY[2], locked);
	local b = Lerp(GOLD[3], GREY[3], locked);

	for _, glint in ipairs(sparkle.glints) do
		glint.age = glint.age + elapsed * speed;
		if glint.age >= glint.life then
			Respawn(glint);
		end
		local shine = glint.age > 0 and sin(pi * glint.age / glint.life) or 0;
		local texture = glint.texture;
		texture:SetPoint("CENTER", self, "CENTER", glint.x, glint.y + 10 * max(glint.age, 0));
		local size = max(GLINT_SIZE * glint.scale * (0.35 + 0.65 * shine), 0.01);
		texture:SetSize(size, size);
		texture:SetRotation(glint.angle + glint.turn * max(glint.age, 0));
		texture:SetVertexColor(r, g, b, min(alpha * shine, 1));
	end
end

local function CreateSparkle()
	local frame = CreateFrame("Frame");
	frame:SetSize(1, 1);
	frame:Hide();
	sparkle.glints = {};
	for i = 1, GLINT_COUNT do
		local texture = frame:CreateTexture(nil, "OVERLAY");
		if texture:SetTexture(TEXTURE) == false then
			texture:SetTexture(FALLBACK_TEXTURE);
		end
		texture:SetBlendMode("ADD");
		texture:SetVertexColor(1, 1, 1, 0);
		if texture.SetSnapToPixelGrid then
			texture:SetSnapToPixelGrid(false);
			texture:SetTexelSnappingBias(0);
		end
		sparkle.glints[i] = { texture = texture };
	end
	frame:SetScript("OnUpdate", Animate);
	sparkle.frame = frame;
	return frame;
end

local function Release()
	if not sparkle.anchor then
		return;
	end
	sparkle.frame:Hide();
	sparkle.frame:ClearAllPoints();
	sparkle.frame:SetParent(nil);
	sparkle.anchor, sparkle.retarget = nil, nil;
end

local function Attach(plate, state)
	local frame = sparkle.frame or CreateSparkle();
	frame:SetParent(plate);
	-- below the nameplate content, so its text stays readable
	local ok, level = pcall(plate.GetFrameLevel, plate);
	if ok and level and not IsSecret(level) then
		frame:SetFrameLevel(max(level - 1, 0));
	end
	frame:ClearAllPoints();
	frame:SetPoint("CENTER", plate, "CENTER", 0, OFFSET_Y);
	frame:SetIgnoreParentAlpha(true);

	sparkle.anchor = plate;
	sparkle.state, sparkle.pending = state, nil;
	sparkle.ready = state == "ready" and 1 or 0;
	sparkle.locked = state == "locked" and 1 or 0;
	sparkle.appear = 0;
	for _, glint in ipairs(sparkle.glints) do
		Respawn(glint);
	end
	frame:Show();
end

-- A new state only shows once it is stable
local function ProposeState(state)
	if state == sparkle.state then
		sparkle.pending = nil;
		return;
	end
	local now = GetTime();
	if sparkle.pending ~= state then
		sparkle.pending, sparkle.pendingSince = state, now;
	elseif now - sparkle.pendingSince >= (state == "locked" and LOCK_DELAY or STATE_DELAY) then
		sparkle.pending = nil;
		sparkle.state = state;
		if state == "ready" then
			-- every glint starts over at once: the "in range" burst
			for _, glint in ipairs(sparkle.glints) do
				Respawn(glint, true);
			end
		end
	end
end

-- Finds the current interaction target, then brings the game's nameplate (on
-- only for objects that get a sparkle) and the sparkle itself in line with it
function Evaluate()
	if not IsActive() then
		Release();
		return;
	end
	local unit, plate, unknown = ResolveTarget();
	-- only world objects sparkle: no NPCs, no corpses
	if not unit or SafeCall(UnitIsGameObject, unit) ~= true then
		-- A target already seen to be an NPC (guard, emissary ...) never gets the
		-- nameplate again, otherwise its name would flicker on and off.
		if unit and SafeCall(UnitIsGameObject, unit) == false then
			seenNPC = true;
		end
		SetGate(unknown == true and not seenNPC); -- when in doubt, let the game show its target
		Release();
		return;
	end
	seenNPC = false;

	local category, blocked = Classify(unit, SafeCall(UnitName, unit));
	local option = CATEGORY_OPTIONS[category];
	local wanted = option ~= nil and ns.db[option] == true;
	SetGate(wanted);
	if not wanted or not plate then
		-- without a plate it has just been asked for; the sparkle follows when it arrives
		Release();
		return;
	end

	local state = ReadState(unit, blocked);
	if sparkle.anchor ~= plate or sparkle.retarget then
		Release();
		Attach(plate, state);
	else
		ProposeState(state);
	end
end

---------------------------------------------------------------------------
-- Events and settings
---------------------------------------------------------------------------

local poller = CreateFrame("Frame");
poller:Hide();
local sinceCheck = 0;
poller:SetScript("OnUpdate", function(_, elapsed)
	sinceCheck = sinceCheck + elapsed;
	if sinceCheck >= POLL_INTERVAL then
		sinceCheck = 0;
		Evaluate();
	end
end);

local function Refresh()
	if IsActive() then
		ApplyCVars();
	else
		Release();
		RestoreCVars();
	end
	poller:SetShown(IsActive());
end
ns.RefreshSparkles = Refresh;

-- /uq sparkle: what the soft target is right now (for troubleshooting)
function ns.SparkleDebug()
	local unit, plate = ResolveTarget();
	local name = unit and SafeCall(UnitName, unit);
	local category, blocked;
	if unit then category, blocked = Classify(unit, name); end
	ns:Print(L.SPK_DEBUG:format(
		tostring(unit), (unit and SafeCall(UnitIsGameObject, unit)) and L.YES or L.NO, tostring(name),
		tostring(category), blocked and L.SPK_LOCKED or "", plate and L.YES or L.NO, sparkle.anchor and L.YES or L.NO));
	local parts = {};
	for _, cv in ipairs(MANAGED_CVARS) do parts[#parts + 1] = cv:gsub("SoftTarget", "") .. "=" .. tostring(GetCVarValue(cv)); end
	print("  " .. table.concat(parts, " "));
end

local handlers = {};

function handlers.PLAYER_LOGIN()
	if IsActive() then
		ApplyCVars();
	end
	poller:SetShown(IsActive());
end
-- Account-synced settings can arrive after PLAYER_LOGIN and overwrite ours
function handlers.VARIABLES_LOADED()
	if IsActive() then ApplyCVars(); end
end
handlers.PLAYER_ENTERING_WORLD = handlers.VARIABLES_LOADED;

-- Cvars can't change in combat: close the nameplate just before. Left open,
-- every lootable corpse would keep a nameplate until the fight ends; the price
-- is that nodes don't sparkle during combat.
function handlers.PLAYER_REGEN_DISABLED()
	if IsActive() then
		SetGate(false);
	end
end

function handlers.PLAYER_REGEN_ENABLED()
	if pendingCVars == "apply" then
		ApplyCVars();
	elseif pendingCVars == "restore" then
		RestoreCVars();
	end
	pendingCVars = false;
	Evaluate();
end

function handlers.NAME_PLATE_UNIT_ADDED(unit)
	activeUnits[unit] = true;
	if IsActive() then Evaluate(); end
end

function handlers.NAME_PLATE_UNIT_REMOVED(unit)
	activeUnits[unit] = nil;
	local plate = GetNamePlate(unit);
	if plate and plate == sparkle.anchor then
		Release();
	end
end

function handlers.PLAYER_SOFT_INTERACT_CHANGED(oldTarget, newTarget)
	if not IsActive() then return; end
	seenNPC = false;
	-- a nameplate recycled from one target to the next doesn't show the change by itself
	if not IsSecret(oldTarget) and not IsSecret(newTarget) and oldTarget and newTarget and oldTarget ~= newTarget then
		sparkle.retarget = sparkle.anchor ~= nil;
	end
	Evaluate();
end

function handlers.QUEST_LOG_UPDATE()
	questsDirty = true;
end

ns:OnInitialize(function()
	-- options from earlier versions
	ns.db.sparkleOre, ns.db.sparkleHerbs, ns.db.flsCleanupDone = nil, nil, nil;
	for event, fn in pairs(handlers) do
		pcall(ns.RegisterEvent, ns, event, function(_, ...) fn(...); end);
	end
	ns:On("SETTING_CHANGED", function(key)
		if key == "sparkleQuest" then
			Refresh();
		end
	end);
end);
