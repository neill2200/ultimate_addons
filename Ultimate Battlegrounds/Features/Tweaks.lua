-- Ultimate Battlegrounds - Tweaks
-- Small things: release your spirit by itself when you die in a
-- battleground, and leave the battleground by itself when the match is over
-- (after a few seconds, so the final scoreboard and honor can be seen).

local _, UBG = ...

local M = {
    alwaysOn = true, -- each tweak has its own switch
    defaults = {
        enabled = true,
        autoRelease = true,
        autoLeave = false,
        leaveDelay = 10, -- seconds after the match ends
    },
}

local function HasWayBack()
    -- Soulstone, Reincarnation and the like: the game offers a self-resurrect.
    if C_DeathInfo and C_DeathInfo.GetSelfResurrectOptions then
        local opts = UBG.Call(C_DeathInfo.GetSelfResurrectOptions)
        if type(opts) == "table" and #opts > 0 then return true end
    end
    if HasSoulstone then
        local s = UBG.Call(HasSoulstone)
        if s then return true end
    end
    return false
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if not M.enabled then return end
    if event == "PLAYER_DEAD" then
        if M.db.autoRelease and UBG.bg and not HasWayBack() then
            -- a short wait: the game needs a moment before a release works
            C_Timer.After(0.5, function()
                if UBG.Call(UnitIsDead, "player") and not UBG.Call(UnitIsGhost, "player") then
                    pcall(RepopMe)
                end
            end)
        end
    end
end)

-- Leaves when the match is over. Holding Shift when the time is up keeps you
-- in (to look at the scoreboard longer, or to talk).
local leaveToken = 0
local function AutoLeave()
    if not (M.enabled and M.db.autoLeave) then return end
    leaveToken = leaveToken + 1
    local mine = leaveToken
    local delay = M.db.leaveDelay or 10
    C_Timer.After(delay, function()
        if mine ~= leaveToken or not UBG.bg then return end
        if not (M.enabled and M.db.autoLeave) then return end
        if IsShiftKeyDown and IsShiftKeyDown() then return end
        pcall(LeaveBattlefield)
    end)
end

local hooked = false
function M:Enable()
    events:RegisterEvent("PLAYER_DEAD")
    if not hooked then
        hooked = true
        UBG:On("BG_END", AutoLeave)
        UBG:On("BG_LEAVE", function() leaveToken = leaveToken + 1 end)
    end
end

function M:Disable()
    events:UnregisterAllEvents()
    leaveToken = leaveToken + 1
end

UBG:RegisterModule("Tweaks", M)
