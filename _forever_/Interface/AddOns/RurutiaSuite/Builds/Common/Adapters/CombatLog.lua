local _, ns = ...
if not ns.Build.HasModule("CombatLog") then return end

local Adapter = {}
ns.CombatLogAdapter = Adapter

Adapter.mythic = ns.Build.IsFamily("retail")

function Adapter.Instance()
    if not GetInstanceInfo then return end
    local _, kind, difficulty, _, _, _, _, id = GetInstanceInfo()
    if kind == "raid" then return "Raid", id end
    if kind ~= "party" then return end
    local active = C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive
    if Adapter.mythic and (difficulty == 8 or active and active()) then return "Mythic", id end
    return "Party", id
end

function Adapter.InEncounter()
    local check = C_InstanceEncounter and C_InstanceEncounter.IsEncounterInProgress or IsEncounterInProgress
    return check and check() == true or false
end

function Adapter.LogStatus()
    if not LoggingCombat then return "unavailable" end
    local ok, active = pcall(LoggingCombat)
    if not ok then return "unavailable" end
    return active and "recording" or "idle"
end

function Adapter.SetLog(on)
    return pcall(LoggingCombat, on)
end

local advanced = "advancedCombatLogging"
local getCVar = C_CVar and C_CVar.GetCVar or GetCVar
local setCVar = C_CVar and C_CVar.SetCVar or SetCVar

function Adapter.GetAdvanced()
    if not getCVar or not setCVar then return nil end
    local ok, value = pcall(getCVar, advanced)
    if ok and (value == "1" or value == "0") then return value == "1" end
end

function Adapter.SetAdvanced(on)
    local current = Adapter.GetAdvanced()
    if current == nil then return false end
    if current == on then return true end
    return pcall(setCVar, advanced, on and "1" or "0") and Adapter.GetAdvanced() == on
end

-- Never load the optional addon or touch its SavedVariables.
function Adapter.TRStatus()
    local tr = _G.Transcriptor
    if type(tr) ~= "table" then
        if ns.Compat.IsAddOnLoaded("Transcriptor") then return "unavailable" end
        local info = C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo
        if not info then return "missing" end
        local ok, name, _, _, _, reason = pcall(info, "Transcriptor")
        return ok and name == "Transcriptor" and reason ~= "MISSING" and "unloaded" or "missing"
    end
    if type(tr.IsLogging) ~= "function" or type(tr.GetCurrentLogName) ~= "function"
        or type(tr.StartLog) ~= "function" or type(tr.StopLog) ~= "function" then
        return "unavailable"
    end
    local ok, active = pcall(tr.IsLogging, tr)
    if not ok then return "unavailable" end
    if not active or active == 0 then return "idle", tr end
    local read, name = pcall(tr.GetCurrentLogName, tr)
    if not read or type(name) ~= "string" then return "unavailable" end
    return "recording", tr, name
end

function Adapter.SetTR(on, tr)
    return pcall(on and tr.StartLog or tr.StopLog, tr, true)
end
