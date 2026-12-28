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

local function LootLines(left, middle, shiftLeft)
    local lines = { Prefix("左：") .. Action(left or "掉落插件") }
    if middle then lines[#lines + 1] = Prefix("中：") .. Action(middle) end
    lines[#lines + 1] = Prefix("右：") .. Action("拾取面板")
    if shiftLeft then lines[#lines + 1] = Prefix("Shift+左：") .. Action(shiftLeft) end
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

local function LoggingState(active)
    if active then return "|cff00ff00" .. "开" .. RESET end
    return "|cffff4040" .. "关" .. RESET
end

local trStatusText = {
    missing = "|cffff4040未安装|r", unloaded = "|cffff4040未加载|r",
    unavailable = "|cffff4040不可用|r",
    idle = LoggingState(false), recording = LoggingState(true),
}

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
    local auto, mrt, elles
    if Adapter and type(Adapter.GetAutoLoggingState) == "function" then
        auto = Adapter:GetAutoLoggingState()
    end
    local trKey = Adapter and type(Adapter.GetTRStatus) == "function" and Adapter:GetTRStatus() or nil
    if Adapter and type(Adapter.GetExternalLoggingStatus) == "function" then
        mrt, elles = Adapter:GetExternalLoggingStatus()
    end
    return {
        recording = recording,
        auto = auto,
        mrt = mrt,
        elles = elles,
        trText = trStatusText[trKey] or trStatusText.unavailable,
    }
end

function Definition:ReportCombatLogStatus()
    -- Share this read with the hovered tooltip, including unavailable states.
    local status = self:GetCombatLogStatus()
    local message = Text("[日志状态]") .. " 战斗日志：" .. LoggingState(status.recording)
        .. " ｜ 高级：" .. LoggingState(IsAdvancedCombatLogging())
        .. " ｜ TR：" .. status.trText
        .. " ｜ RS：" .. LoggingState(status.auto)
    if status.mrt ~= nil then
        message = message .. " ｜ MRT：" .. LoggingState(status.mrt)
    end
    if status.elles == true then
        message = message .. " ｜ Elles：" .. LoggingState(true)
    end
    Adapter:Notify(message)
    self.view:RefreshCombatButton(false, status)
    return true
end

local function CombatLines(status)
    local right = Text("右：RS") .. " " .. LoggingState(status.auto)
    if status.mrt ~= nil then
        right = right .. "  " .. Text("MRT") .. " " .. LoggingState(status.mrt)
    end
    if status.elles == true then
        right = right .. "  " .. Text("Elles") .. " " .. LoggingState(true)
    end
    return {
        Text("左：战斗日志") .. " " .. LoggingState(status.recording),
        Text("中：当前记录状态"),
        right,
        Prefix("TR：") .. status.trText,
        Text("Shift+左：设置"),
    }
end

function Definition:HasButtonTooltip(key)
    if key == "combat" then return true end
    return type(key) == "string" and type(linesByKey[key]) == "table"
end

function Definition:GetButtonTooltipText(key, status)
    local lines = linesByKey[key]
    if key == "combat" then
        if type(status) ~= "table" then status = self:GetCombatLogStatus(status) end
        lines = CombatLines(status)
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
