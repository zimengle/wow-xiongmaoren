local _, ns = ...
local Adapter = ns.ChatBarAdapter
if not Adapter then return end

local function ReadyModule(mrt)
    if type(mrt) ~= "table" or not mrt.AddonLoaded or type(mrt.A) ~= "table" then return end
    local module = mrt.A.AutoLogging
    if type(module) == "table" and type(module.Enable) == "function"
        and type(module.Disable) == "function" then
        return module
    end
end

-- MRT can load after RS. Never initialize its SavedVariables on a probe.
local function Resolve()
    local db = _G.VMRT
    if type(db) ~= "table" or (db.Logging ~= nil and type(db.Logging) ~= "table") then return end
    local module = ReadyModule(_G.GMRT) or ReadyModule(_G.GExRT)
    if module then return module, db end
end

function Adapter:GetAutoLoggingState()
    local module, db = Resolve()
    if not module then return nil end
    return not not (db.Logging and db.Logging.enabled)
end

function Adapter:ToggleAutoLogging()
    local module, db = Resolve()
    if not module then
        self:Notify("|cffffd700[MRT 自动战斗日志未启用，请检查 MRT 是否已加载。]|r")
        return false
    end
    db.Logging = db.Logging or {}
    local previous = db.Logging.enabled
    local enabled = not previous
    db.Logging.enabled = enabled or nil
    if not pcall(enabled and module.Enable or module.Disable, module) then
        db.Logging.enabled = previous
        self:Notify("|cffffd700[MRT 自动战斗日志切换失败，请检查 MRT 设置。]|r")
        return false
    end
    local check = module.options and module.options.enableChk
    if check and type(check.SetChecked) == "function" then
        pcall(check.SetChecked, check, enabled)
    end
    self:Notify(enabled and "|cff00d200[已开启 MRT 自动战斗日志]|r"
        or "|cffff6060[已关闭 MRT 自动战斗日志]|r")
    return true
end
