local _, ns = ...

local Definition = ns.ChatBarDefinition
if type(Definition) ~= "table" then return end
local Adapter = ns.ChatBarAdapter

local ACTION = "|cff00ff00"
local WHITE = "|cffffffff"
local RESET = "|r"

local function Action(text) return ACTION .. text .. RESET end
local function Prefix(text) return WHITE .. text .. RESET end
local function Text(text) return WHITE .. text .. RESET end

local function LootLines(left, middle)
    local lines = { Prefix("左：") .. Action(left or "掉落插件") }
    if middle then lines[#lines + 1] = Prefix("中：") .. Action(middle) end
    lines[#lines + 1] = Prefix("右：") .. Action("拾取面板")
    return lines
end

local classicLinesByKey = {
    guild = { Prefix("左：") .. Action("公会"), Prefix("右：") .. Action("官员") },
    party = { Text("队伍发言") },
    instance = { Text("副本发言") },
    battleground = { Text("战场发言") },
    raid = { Text("团队发言") },
    meeting = { Text("集结号") },
    roll = { Text("ROLL点") },
    macro = { Text("宏面板") },
    loot = LootLines(),
    goldLedger = { Text("金团表格") },
}

local function Colorize(color, text)
    local r = math.floor((color[1] or 1) * 255 + 0.5)
    local g = math.floor((color[2] or 1) * 255 + 0.5)
    local b = math.floor((color[3] or 1) * 255 + 0.5)
    return string.format("|cff%02x%02x%02x%s|r", r, g, b, text)
end

local retailLinesByKey = {
    world = {
        "左：" .. Colorize(ns.ChatBarData.colors.world, "世界频道发言"),
        "右：" .. Colorize(ns.ChatBarData.colors.world, "加入/退出频道"),
    },
    roll = { "ROLL点" },
    macro = { "打开宏面板" },
    loot = { "打开掉落拾取面板" },
    mdt = { "打开MDT" },
    keystone = {
        Prefix("左：") .. Action("BW钥匙面板"),
        Prefix("右：") .. Action("EUI钥匙面板"),
    },
}

local linesByKey = Adapter and Adapter:GetTooltipVariant() == "retail"
    and retailLinesByKey or classicLinesByKey

local function LoggingState(active, onText, offText)
    if active == nil then return "|cffffd700未启用|r" end
    if active then return "|cff00ff00" .. (onText or "已开启") .. RESET end
    return "|cffff4040" .. (offText or "已关闭") .. RESET
end

local function IsAdvancedCombatLogging()
    local cvar = _G.C_CVar
    if type(cvar) == "table" then
        if type(cvar.GetCVarBool) == "function" then
            local ok, value = pcall(cvar.GetCVarBool, "advancedCombatLogging")
            if ok and value ~= nil then return value and true or false end
        end
        if type(cvar.GetCVar) == "function" then
            local ok, value = pcall(cvar.GetCVar, "advancedCombatLogging")
            if ok and value ~= nil then return value == "1" or value == 1 or value == true end
        end
    end
    if type(_G.GetCVarBool) == "function" then
        local ok, value = pcall(_G.GetCVarBool, "advancedCombatLogging")
        if ok and value ~= nil then return value and true or false end
    end
    if type(_G.GetCVar) == "function" then
        local ok, value = pcall(_G.GetCVar, "advancedCombatLogging")
        if ok and value ~= nil then return value == "1" or value == 1 or value == true end
    end
    return nil
end

function Definition:GetCombatLogStatus(recording)
    if recording == nil then recording = self:IsCombatLogging() end
    return { recording = recording, tr = Adapter:GetTranscriptorState() }
end

function Definition:ReportCombatLogStatus()
    -- Share this read with the hovered tooltip, including an unavailable TR.
    local status = self:GetCombatLogStatus()
    Adapter:Notify("|cffffd700[日志状态]|r 战斗日志：" .. LoggingState(status.recording)
        .. " ｜ 高级战斗日志：" .. LoggingState(IsAdvancedCombatLogging())
        .. " ｜ TR：" .. LoggingState(status.tr))
    self.view:RefreshCombatButton(false, status)
    return true
end

local function CombatLines(recording, tr)
    local auto = Adapter:GetAutoLoggingState()
    local lines = {
        Prefix("左：") .. "|cffffffff战斗日志|r " .. LoggingState(recording, "开", "关"),
        Prefix("中：") .. "|cffffffff当前记录状态|r",
    }
    if auto ~= nil then
        lines[#lines + 1] = Prefix("右：") .. "|cffffffffMRT自动记录|r " .. LoggingState(auto, "开", "关")
    end
    if tr ~= nil then lines[#lines + 1] = Prefix("TR：") .. LoggingState(tr, "开启", "关闭") end
    return lines
end

function Definition:HasButtonTooltip(key)
    if key == "combat" then return true end
    return type(key) == "string" and type(linesByKey[key]) == "table"
end

function Definition:GetButtonTooltipText(key, status)
    local lines = linesByKey[key]
    if key == "combat" then
        if type(status) ~= "table" then status = self:GetCombatLogStatus(status) end
        lines = CombatLines(status.recording, status.tr)
    elseif key == "loot" and Adapter and Adapter.GetLootLabels then
        lines = LootLines(Adapter:GetLootLabels())
    end
    if type(lines) ~= "table" or #lines == 0 then return nil end
    return table.concat(lines, "\n")
end

function Definition:ShowButtonTooltip(owner, key, status)
    local text = self:GetButtonTooltipText(key, status)
    return text and self.adapter:ShowTooltip(owner, text) or false
end

function Definition:HideButtonTooltip()
    return self.adapter:HideTooltip()
end

ns.ChatBarTooltip = {
    linesByKey = linesByKey,
    classicLinesByKey = classicLinesByKey,
    retailLinesByKey = retailLinesByKey,
}
