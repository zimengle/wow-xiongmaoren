local addon, ns = ...
local LY, O = ns.Layer, ns.LayerOrb
local loader = CreateFrame("Frame")
local started = false

-- 两个插件使用相同的消息前缀。
local function originalActive()
    local gi = _G.GearInsightForever
    return gi and gi.Layer and gi.db and (not gi.db.layer or gi.db.layer.on ~= false)
end

-- GI 1.15.6 关闭位面后仍会在登录、换图和频道通知时清理 GIFM/GIFL。
-- 仅在独立版接管时让原版跳过当前频道，原版重新开启后立即恢复其判断。
local function protectChannels()
    local gi = _G.GearInsightForever
    local other = gi and gi.Layer
    if not other or other.PREFIX ~= LY.PREFIX or type(other.IsOurChannel) ~= "function" then return end
    local owns = other.IsOurChannel
    other.IsOurChannel = function(name)
        if not owns(name) then return false end
        if not started or not LY.DB().on or originalActive() then return true end
        local base = name:gsub("^%d+%.%s*", "")
        if base == LY.GatherChannel() then return false end
        return not (LY.DB().pub and (base == LY.pubJoined or base == LY.PubChannel()))
    end
end

local function start()
    if started then return true end
    if originalActive() then
        ns.Print(ns.L("GearInsight 的位面功能正在运行，独立版已暂停。输入 /gi layer off 关闭原版位面，再输入 /giwm 启用独立版。",
            "GearInsight layers are active. Disable them with /gi layer off, then use /giwm to start giweimian."))
        return false
    end
    ns.LayerStats.AskRestore()
    protectChannels()
    LY.Start()
    O.Start()
    started = true
    loader:RegisterEvent("PLAYER_LOGOUT")
    return true
end

SLASH_GIWEIMIAN1 = "/giweimian"
SLASH_GIWEIMIAN2 = "/giwm"
SlashCmdList.GIWEIMIAN = function(message)
    if not started then
        if not start() then return end
        -- 原版在登录后才被关闭时，补上已错过的进世界初始化。
        if LY.DB().on then LY.SetEnabled(true) end
    end
    local cmd, arg = (message or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" then return ns.ToggleMain() end
    if cmd == "orb" then return O.Slash(arg) end
    ns.LayerSlash(cmd, arg, arg:lower())
    O.Update(true)
    if ns.panel and ns.panel:IsShown() then ns.panel.refreshNow() end
end

loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name == addon then
        self:UnregisterEvent(event)
        if type(giweimianDB) ~= "table" then giweimianDB = {} end
        ns.db = giweimianDB
        if type(ns.db.layer) ~= "table" then ns.db.layer = {} end
        LY.InitDB()
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        start()
    elseif event == "PLAYER_LOGOUT" then
        ns.LayerStats.AskSave()
    end
end)
