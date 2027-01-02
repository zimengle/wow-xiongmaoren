local _, ns = ...
local Adapter = ns.ChatBarAdapter
if not Adapter then return end

-- Resolve CombatLog on demand: ChatBar loads before CombatLog.
function Adapter:GetAutoLoggingState()
    local module = ns.CombatLog
    if type(module) ~= "table" or type(module.IsAutoLogging) ~= "function" then return nil end
    local ok, value = pcall(module.IsAutoLogging, module)
    if ok and type(value) == "boolean" then return value end
    return nil
end

function Adapter:ToggleAutoLogging()
    local module = ns.CombatLog
    if type(module) ~= "table" or type(module.ToggleAutoLogging) ~= "function" then
        self:Notify("战斗日志模块未加载。")
        return false
    end
    local ok, toggled = pcall(module.ToggleAutoLogging, module)
    if not ok then
        self:Notify("自动战斗日志切换失败。")
        return false
    end
    return toggled == true
end

function Adapter:GetTRStatus()
    local module = ns.CombatLog
    if type(module) ~= "table" or type(module.GetTRStatus) ~= "function" then return "unavailable" end
    local ok, status = pcall(module.GetTRStatus, module)
    return ok and status or "unavailable"
end

function Adapter:GetExternalLoggingStatus()
    local module = ns.CombatLog
    if type(module) ~= "table" or type(module.GetExternalStatus) ~= "function" then return nil, nil end
    local ok, mrt, elles = pcall(module.GetExternalStatus, module)
    if not ok then return nil, nil end
    if type(mrt) ~= "boolean" then mrt = nil end
    if type(elles) ~= "boolean" then elles = nil end
    return mrt, elles
end
