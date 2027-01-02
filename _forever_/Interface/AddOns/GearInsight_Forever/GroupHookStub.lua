-- 12-16 用户「设置里搜「驱散」搜不到「启用驱散面板」」：驱散面板 / 吃药转盘的总开关 + 登录触发从组队信标 _Group（DispelHook.lua / WheelHook.lua）挪到内核
--   根因：开关原来登记在 _Group 里，_Group 被设成「点了才加载」（设置 → 组队「登录就加载」关掉 / 功能中心关了「组队」）时，没点过组队页签 = 开关没登记，
--     「全部设置」「功能」页都搜不到；开着的人登录也拉不起面板 / 转盘（要等点组队才出来）
--   现在：内核登录就登记（ns.AddSettingItem 同 id 已有跳过 → 这里先登记，_Group 两个钩子开头认 ns._dispelStub / ns._wheelStub 直接返回，不会登记第二份）；
--     勾选 = 直接 LoadAddOn _Dispel / _Wheel（不经 _Group：两个子插件只依赖主插件）；登录时开关开着 = 这里 PLAYER_LOGIN 拉起，不再依赖 _Group 登录加载
--   ⛔ 读写和原钩子完全相同的存档键（ns.db.dispel.on / ns.db.wheel.on + v = 2 迁移），set / get / 文字 / 搜索关键词照抄；改这里要同步两个钩子（它们只在旧内核 + 新信标混装时才跑）
--   ⛔ 驱散职业专属：只有 牧师 / 骑士 / 萨满 / 德鲁伊 / 法师 且 _Dispel 不是 MISSING（网易DD 包不带）才登记、才加载；其它职业设置里没有这一项、零加载
--   ⛔ 排在主插件 toc 最后（Settings.lua 之后；设置 →「界面」组里排在内核自带项后面，同原来在信标里的位置）；功能中心的两条在 Features.lua（sw = dispel.on / wheel.on）
local _, ns = ...
ns._dispelStub, ns._wheelStub, ns._trinketWinStub, ns._pvpbgStub = true, true, true, true
local function L(cn, en) return ns.L and ns.L(cn, en) or cn end
local loadAddOn = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
local items = {}

-- ---------- 饰品小窗口（12-21 从 _Group/TrinketWinHook.lua 挪到内核：关掉组队登录加载 / PerfGuard 暂停组队时饰品小窗不再消失）----------
local function trinketLoad()
    if ns.TrinketWin == nil then ns.TrinketWin = false; if loadAddOn then pcall(loadAddOn, "GearInsight_Forever_TrinketWin") end end
    return ns.TrinketWin
end

-- ---------- 快速吃药转盘（不分职业）----------
-- 12-15 用户拍板「吃药转盘默认开」：一次性迁移（存档 wheel.v = 2），说明见 _Group/WheelHook.lua 原注释；_Wheel 的 W.On 也调它（幂等）
--   ⛔ 网易DD 包里这里比 ADDON_LOADED 先跑（ns.db 还没有）→ 做成函数，读开关时先调
function ns.WheelMigrate()
    local db = ns.db
    if not db then return end
    local w = db.wheel
    if type(w) ~= "table" then db.wheel = { on = true, v = 2 }; return end
    if w.v == 2 then return end
    if w.on ~= true and next(w) == nil then w.on = true end
    w.v = 2
end
local function wheelOn() ns.WheelMigrate(); local w = ns.db and ns.db.wheel; return w ~= nil and w.on == true end
local function wheelLoad()
    if ns.Wheel == nil then ns.Wheel = false; if loadAddOn then pcall(loadAddOn, "GearInsight_Forever_Wheel") end end
    return ns.Wheel
end
items[#items + 1] = { type = "head", id = "wheel.head", text = function() return L("快速吃药转盘（测试中）", "Consumable wheel (testing)") end }
items[#items + 1] = { type = "check", id = "wheel.on", keys = "吃药 转盘 喝药 药水 消耗品 治疗石 合剂 食物 快捷键 wheel potion consumable ring",
    text = function() return L("启用快速吃药转盘：屏幕上常驻一圈背包里的消耗品，点哪格用哪格（战斗中可点；也可改成按快捷键弹出）",
        "Consumable wheel: a ring of your bag consumables stays on screen, click one to use it (works in combat; can also pop up on a key)") end,
    get = wheelOn,
    set = function(v)
        if not ns.db then return end
        if v then
            ns.db.wheel = ns.db.wheel or {}
            ns.db.wheel.on = true
            ns.db.wheel.dockHide = nil   -- 12-15 勾选 = 要它出来：清掉以前「藏起来」的状态
            local W = wheelLoad()
            if W then W.Enable() else ns.Print(L("没找到吃药转盘子插件 GearInsight_Forever_Wheel（插件列表里要勾上）", "GearInsight_Forever_Wheel is missing or disabled")) end
        else
            ns.db.wheel = ns.db.wheel or {}
            ns.db.wheel.on = false   -- 12-15 默认开以后：手动关写成 false
            ns.db.wheel.v = 2
            if ns.Wheel then ns.Wheel.Disable() end
        end
    end }

-- ---------- 驱散面板（职业专属）----------
local DISPEL_CLASS = { PRIEST = true, PALADIN = true, SHAMAN = true, DRUID = true, MAGE = true }
local dispelOk
do
    local _, cls = UnitClass("player")
    dispelOk = DISPEL_CLASS[cls or ""] == true
    local GAI = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if dispelOk and GAI then local ok, _, _, _, _, why = pcall(GAI, "GearInsight_Forever_Dispel"); if ok and why == "MISSING" then dispelOk = false end end
end
local function dispelOn() local d = ns.db and ns.db.dispel; return d ~= nil and d.on == true end
local function dispelLoad()
    if ns.Dispel == nil then ns.Dispel = false; if loadAddOn then pcall(loadAddOn, "GearInsight_Forever_Dispel") end end
    return ns.Dispel
end
if dispelOk then
    items[#items + 1] = { type = "head", id = "dispel.head", text = function() return L("驱散面板", "Dispel panel") end }
    items[#items + 1] = { type = "check", id = "dispel.on", keys = "驱散 驱魔 解除诅咒 消毒 祛病 清洁术 纯净术 减益 队伍框 dispel decurse cleanse curse poison disease magic",
        text = function() return L("启用驱散面板：小队伍框，有人中了我能驱的减益那一格才亮（颜色分魔法 / 诅咒 / 毒 / 疾病），点格子直接驱散，战斗中可用",
            "Dispel panel: a small group frame where a cell lights up when that member has a debuff you can remove; click it to dispel (works in combat)") end,
        get = dispelOn,
        set = function(v)
            if not ns.db then return end
            if v then
                ns.db.dispel = ns.db.dispel or {}
                ns.db.dispel.on = true
                local D = dispelLoad()
                if D then D.Enable() else ns.Print(L("没找到驱散面板子插件 GearInsight_Forever_Dispel（插件列表里要勾上，新装的要完全重启游戏）", "GearInsight_Forever_Dispel is missing or disabled")) end
            else
                if ns.db.dispel then ns.db.dispel.on = nil end
                if ns.Dispel then ns.Dispel.Disable() end
            end
        end }
end

if ns.AddSettingItem then for _, it in ipairs(items) do ns.AddSettingItem("ui", it) end end

-- ---------- 战场助手（GI-539：内核兜底桩，组队未加载时开关 / 功能中心 / /gipvp / 进战场触发仍可用）----------
local pvpbgOk = true
do
    local GAI = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if GAI then local ok, _, _, _, _, why = pcall(GAI, "GearInsight_Forever_PvPBG"); if ok and why == "MISSING" then pvpbgOk = false end end
end
local function bgLoad()
    if ns.PvPBG == nil then ns.PvPBG = false; if loadAddOn then pcall(loadAddOn, "GearInsight_Forever_PvPBG") end end
    return ns.PvPBG
end
local function bgIn() local ok, a, t = pcall(IsInInstance); return ok and a and t == "pvp" or false end
local function bgCheck()
    local t = ns.db and ns.db.pvpbg
    if bgIn() and not (t and t.on == false) then local M = bgLoad(); if M then M.Enter() end
    elseif ns.PvPBG then ns.PvPBG.Leave() end
end
if pvpbgOk then
    ns.PvPBGInBG = ns.PvPBGInBG or bgIn
    ns.PvPBGLoad = ns.PvPBGLoad or bgLoad
    if ns.AddSettingItem then
        ns.AddSettingItem("ui", { type = "check", id = "pvpbg.on",
            avail = function() return not ns._pvpbgFull end,
            keys = "战场 PvP battleground 总开关 奥山 阿拉希 战歌 扛旗 烧塔 求职",
            text = function() return L("启用战场助手（/gipvp 预览；关掉后隐藏全部战场面板）", "Enable Battleground Assistant (/gipvp)") end,
            get = function() local t = ns.db and ns.db.pvpbg; return not (t and t.on == false) end,
            set = function(v) if not ns.db then return end; ns.db.pvpbg = ns.db.pvpbg or {}; ns.db.pvpbg.on = (v and true or false); if ns.PvPBG then ns.PvPBG.Changed() else bgCheck() end end })
    end
    if SlashCmdList and not SlashCmdList["GIFVPVPBG"] then
        SLASH_GIFVPVPBG1 = "/gipvp"
        SlashCmdList["GIFVPVPBG"] = function(msg)
            local s = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
            if s == "apply" or s == "求职" or s == "战场求职" then
                if loadAddOn then pcall(loadAddOn, "GearInsight_Forever_BGApply") end
                if ns.BGApply then ns.BGApply.Toggle() end; return
            end
            local M = bgLoad()
            if M then M.Slash(s) end
        end
    end
end

-- 登录：开关开着就拉起（不管 _Group 有没有登录加载）；饰品小窗口关着也加载以便设置/窗口与提醒常驻找回
local function login()
    trinketLoad()
    if loadAddOn and not (ns.db and type(ns.db.biome) == "table" and ns.db.biome.off == true) then pcall(loadAddOn, "GearInsight_Forever_Biome") end
    if wheelOn() then wheelLoad() end
    if dispelOk and dispelOn() then dispelLoad() end
end
local f = CreateFrame("Frame")
if ns.db and IsLoggedIn and IsLoggedIn() then login() else f:RegisterEvent("PLAYER_LOGIN") end
if pvpbgOk then
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    f:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
end
f:SetScript("OnEvent", function(self, ev)
    if ev == "PLAYER_LOGIN" then self:UnregisterEvent("PLAYER_LOGIN"); login(); return end
    if ns._pvpbgFull or not ns.db then return end
    if ev == "UPDATE_BATTLEFIELD_STATUS" then
        local t = ns.db.pvpbg
        if (not t or t.safeQueue ~= false) and GetBattlefieldStatus then
            for i = 1, 3 do
                local ok, st = pcall(GetBattlefieldStatus, i)
                if ok and st == "confirm" then local M = bgLoad(); if M and M.Util then pcall(M.Util.CheckQueue) end; return end
            end
        end
        if ns.PvPBG and ns.PvPBG.Util then pcall(ns.PvPBG.Util.CheckQueue) end; return
    end
    pcall(bgCheck)
end)
