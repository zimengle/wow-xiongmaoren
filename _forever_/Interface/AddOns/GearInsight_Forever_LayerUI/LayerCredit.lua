-- 位面互助统计、频道诊断和重复求助记录。
local _, ns = ...; ns = _G.GearInsightForever or ns
local LY, LH = ns.Layer, ns.LayerHop
if not (LY and LH) then return end
local LC = {}
ns.LayerCredit = LC
local function L(cn, en) return ns.L(cn, en) end
local function now() return (GetTime and GetTime()) or 0 end

local function helpCount()
    local c = LY.DB().cr
    return type(c) == "table" and math.max(0, tonumber(c.n) or 0) or 0
end

local function syncChain()
    local n = helpCount()
    LH.CHAIN_MAX = n >= 20 and 5 or n >= 5 and 4 or 3
end

local request, askChain = LH.Request, LH.AskChain
LH.Request = function(...)
    syncChain()
    return request(...)
end
LH.AskChain = function(...)
    syncChain()
    return askChain(...)
end
end
-- 求助消息 R 带上自己累计帮过几次（hn，帮手弹框显示 / 优先；老版本帮手不认这个字段，忽略）
LY._crEnc0 = LY._crEnc0 or LY.Encode
LY.Encode = function(kind, t)
    if kind == "R" and type(t) == "table" and t.hn == nil then t.hn = math.min(999, helpCount()) end
    return LY._crEnc0(kind, t)
end

-- ---------- 11-22 换层成功率统计（计数在主插件 Layer.lua 的 LY.Stat，存档 layer.st[日期]，只留 14 天）----------
--   求助方 r 发出求助 / i 有人拉（进了帮手的队）/ o 换成 / f 没换成 / t 没人邀请 / u 进队后确认不了 / b 换成后读回原层（11-23 回弹）；帮手 p 弹框 / a 自动拉 / c 手动拉 / k 对方回执到了
local SK = "riofutbpack"
-- 近 days 天（含今天）各键合计；days = nil → 存档里留着的全部（最多 14 天）
function LC.Sum(days)
    local st, s = LY.DB().st, {}
    local cut = days and date("%Y-%m-%d", time() - (days - 1) * 86400) or ""
    for c in SK:gmatch(".") do s[c] = 0 end
    for d, b in pairs(type(st) == "table" and st or {}) do
        if type(b) == "table" and d >= cut then for c in SK:gmatch(".") do s[c] = s[c] + (tonumber(b[c]) or 0) end end
    end
    return s
end
-- 「近 7 天换层：求助 N 次 · 有人拉 M 次 · 换成 K 次（成功率 X%）」；成功率 = 换成 / 求助，没求助过不写百分比
function LC.StatLine(s, head)
    return string.format(L("%s换层：求助 %d 次 · 有人拉 %d 次 · 换成 %d 次", "%s layer moves: asked %d - pulled %d - moved %d"), head or L("近 7 天", "Last 7 days"), s.r, s.i, s.o)
        .. (s.r > 0 and string.format(L("（成功率 %d%%）", " (%d%% success)"), math.floor(s.o * 100 / s.r + 0.5)) or "")
end
function LC.StatTip(s, head)
    return LC.StatLine(s, head) .. "\n"
        .. string.format(L("没换成的：没人邀请 %d · 进队了没换成 %d · 确认不了 %d · 回弹 %d", "Failed: no invite %d - same layer %d - unconfirmed %d - bounced %d"), s.t, s.f, s.u, s.b) .. "\n"
        .. string.format(L("我帮别人：弹框 %d 次 · 拉人 %d 次（自动 %d · 手动 %d）· 对方确认到了 %d 次", "Helping: prompts %d - invites %d (auto %d/manual %d) - arrived %d"), s.p, s.a + s.c, s.a, s.c, s.k)
end
-- /gi layer stat：近 7 天 + 存档里全部（最多 14 天）
function ns.LayerStatText()
    return LC.StatTip(LC.Sum(7)) .. "\n" .. LC.StatTip(LC.Sum(), L("近 14 天（存档只留 14 天）", "Last 14 days"))
end
-- 11-13 三个自动行为改完说的那句（1.5.0 内核减肥 11-24：从主插件 Layer.lua 的 AUTO_TEXT 原样搬来，LY.SetAuto 调）
local AUTO_TEXT = {
    autoHelp = function(on) return on and L("换层求助：自动拉（没组队时，不弹框）", "Layer requests: auto-invite when solo") or L("换层求助：每次弹框问我", "Layer requests: ask each time") end,
    autoAccept = function(on) return on and L("会长 / 官员的组队邀请：自动接受", "Leader/officer invites: auto-accept") or L("会长 / 官员的组队邀请：不再自动接受", "Leader/officer invites: manual") end,
    autoLeave = function(on) return on and L("换过去后：自动退队", "After the move: leave the group") or L("换过去后：不自动退队", "After the move: stay in the group") end,
}
function LC.AutoText(key, on) return AUTO_TEXT[key](on) .. L("（右侧『位面』页签 → 设置里也能改）", " (also in the Layers tab -> Settings)") end
-- /gi layer 帮助（11-22 从主插件 Layer.lua 搬来省登录内存）+ /gi layer stat
-- 1.5.0 内核减肥（11-24）：/gi layer 的各个子命令也从主插件 Layer.lua 的 ns.ExtraSlash.layer 原样搬来（主插件只留「不带参数 = 打开位面页」）。
--   sub = 第一个词（小写），rawArg = 后面原样（口令保留大小写），arg = 后面小写
function ns.LayerSlash(sub, rawArg, arg)
    rawArg = rawArg or ""
    arg = arg or rawArg
    local d = LY.DB()
    if sub == "lead" or sub == "join" then
        if rawArg == "" then return ns.LayerSlash() end
        LY.SetGather(rawArg, sub == "lead")
        return ns.Print(sub == "lead" and L("集合频道已建，口令「" .. rawArg .. "」发到群里让会员 /gi layer join " .. rawArg, "Gather channel up; members: /gi layer join " .. rawArg)
            or L("已加入集合频道「" .. rawArg .. "」", "Joined gather channel " .. rawArg))
    elseif sub == "leave" then LY.SetGather(nil); return ns.Print(L("已退出集合频道", "Left gather channel"))
    elseif sub == "accept" and (arg == "on" or arg == "off") then return LY.SetAuto("autoAccept", arg == "on")
    elseif sub == "autohelp" and (arg == "on" or arg == "off") then return LY.SetAuto("autoHelp", arg == "on")
    elseif sub == "autoleave" and (arg == "on" or arg == "off") then return LY.SetAuto("autoLeave", arg == "on")
    elseif sub == "auto" and (arg == "on" or arg == "off") then
        for _, k in ipairs(LY.ASK_KEYS) do LY.SetAuto(k, arg == "on") end
        return
    elseif sub == "helper" and (arg == "on" or arg == "off") then
        d.helper = (arg == "on"); LY.Beat(true)
        return ns.Print(d.helper and L("已打开「帮别人换到我这层」：收到请求会弹提示，点了才邀请", "Helping others hop: on (you click to invite)") or L("已关闭「帮别人换层」", "Helping others hop: off"))
    elseif sub == "pub" and (arg == "on" or arg == "off") then
        LY.SetPub(arg == "on")
        return ns.Print(LY.PubMsg(d.pub))
    elseif sub == "probe" and ns.LayerProbe then return ns.LayerProbe.Toggle()
    elseif sub == "log" then
        return ns.ShowBox(L("换层记录", "Layer log"), L("复制全部发给开发者", "Copy all and send to the developer"), table.concat(d.log or {}, "\n"))
    elseif sub == "off" or sub == "on" then
        d.on = (sub == "on"); LY.SyncPub(); return ns.Print(d.on and L("位面识别已打开", "Layer detection on") or L("位面识别已关闭", "Layer detection off"))
    end
    if sub == "stat" then return ns.Print(ns.LayerStatText()) end
    if sub == "pub" then local a, b = LC.Pub(); return ns.Print(a .. "\n" .. b) end
    -- 文字里写死 /gi，打印时换成实际的命令前缀（少一串拼接；繁体表也能按整句查到）
    local C = (ns.SlashHint or "/gi"):gsub("%%", "%%%%")
    for _, t in ipairs({
        L("位面：/gi layer 打开面板 · /gi layer lead 口令（会长：开服当晚还没公会时建集合频道）· /gi layer join 口令（会员加入）· /gi layer leave · /gi layer helper on|off 帮别人换层 · /gi layer pub on|off 按地图的公共频道 · /gi layer stat 换层成功率 · /gi layerprobe 开服探针",
            "Layers: /gi layer panel · /gi layer lead CODE · /gi layer join CODE · /gi layer leave · /gi layer helper on|off · /gi layer pub on|off · /gi layer stat · /gi layerprobe"),
        -- 11-13 玩家「哪里关😳」：三个自动行为单独一行列清楚（右侧「位面」页签 → 设置 里也能勾）
        L("位面自动行为（第一次碰到时会问你一次）：/gi layer autohelp on|off 会员求助自动拉 · /gi layer accept on|off 会长 / 官员邀请自动接受 · /gi layer autoleave on|off 换过去后自动退队 · /gi layer auto on|off 三个一起；右侧『位面』页签 → 设置里也能改",
            "Layer automation (asked once the first time): /gi layer autohelp on|off · /gi layer accept on|off · /gi layer autoleave on|off · /gi layer auto on|off (all three); also in the Layers tab -> Settings"),
    }) do ns.Print((t:gsub("/gi", C))) end
end

-- 11-23 用户截图冬泉谷「同图其他玩家 0 人」：/gi layer pub（不带 on/off）打印公共频道诊断；位面页 0 人时那行也带第一句（LayerPub.lua LP.EmptyText）
--   备用名换的时间在 LY.pubAlt[-地图]、收到的公共频道心跳条数在 LY.pubAlt.rx（主插件 Layer.lua，不给 LY 加字段）
-- 返回 第一行（频道名 + 已加入几号 / 未加入的原因）, 第二行（备用名 · 收到几条心跳 · 本图几人）
function LC.Pub()
    local w, a, m, t, n, o = LY.PubChannel(), LY.pubAlt, LY.Mine(), now(), 0, 0
    for _, pe in pairs(LY.peers) do if pe.via.pub and t - pe.via.pub <= LY.EXPIRE then if pe.m == m then n = n + 1 else o = o + 1 end end end
    local id, r, i = w and LY.ChanIndex(w), (not LY.DB().pub and 1) or (not LY.ChanReady() and 2) or (not LY.ChanRoom() and 3) or 4, 0
    for x in L("开关关着|刚上线 30 秒内|聊天频道满了|等服务器回话 / 换图 5 秒后再加", "off|just logged in|channels full|waiting"):gmatch("[^|]+") do i = i + 1; if i == r then r = x end end
    return string.format(L("频道 %s：%s", "Channel %s: %s"), tostring(w), id and string.format(L("已加入（%d 号）", "joined (#%d)"), id) or (L("未加入 · ", "not joined - ") .. r)),
        string.format(L("备用名 x%d · 本次登录收到公共频道心跳 %d 条 · 最近 2.5 分钟：本图 %d 人（含公会会员）、别的图 %d 人 · 发送结果 %s", "alt x%d - %d heartbeats - last 2.5 min: %d here (incl. guild), %d elsewhere - send %s"), m and a[m] or 0, a.rx or 0, n, o, tostring(a.res))
end

function LC.AhOn() local d = LY.DB(); return d.on and d.helper and d.autoHelp == true end
function LC.AhTip(tt)
    tt:AddLine(LC.AhOn() and L("自动帮别人：开", "Auto-help: ON") or L("自动帮别人：关", "Auto-help: OFF"), 1, 0.82, 0)
    tt:AddLine(L("我没组队时，别人求换层直接邀请（不弹框）", "When solo, invite layer requests without a popup"), 1, 1, 1, true)
    tt:AddLine(L("队伍 / 战斗 / 副本里不拉", "Not while grouped, in combat or in instances"), 1, 1, 1, true)
end
-- 11-23 用户「原则上一个人，在2小时内，只请求一个人邀请一次」：LayerHop 的 askedAt（我请过谁）/ askedBy（谁点名过我）只在内存里，
--   /reload 就清零 → 存进存档 layer.ask = { a = {名字 = 墙钟秒}, b = {…} }，加载时还原、退出 / reload 时写回；过了 REASK 的丢掉
function LC.AskRestore()
    local d = LY.DB(); local s = d.ask
    if type(s) ~= "table" then return end
    local tw, tn = time(), now()
    for k, tb in pairs({ a = LH.askedAt, b = LH.askedBy }) do
        for name, w in pairs(type(s[k]) == "table" and s[k] or {}) do
            local ago = tw - w
            if ago >= 0 and ago < LH.REASK and (tb[name] or -1e9) < tn - ago then tb[name] = tn - ago end
        end
    end
end
function LC.AskSave()
    local d = LY.DB(); local tw, tn = time(), now()
    local s = { a = {}, b = {} }
    for k, tb in pairs({ a = LH.askedAt, b = LH.askedBy }) do
        for name, t in pairs(tb) do if tn - t < LH.REASK then s[k][name] = math.floor(tw - (tn - t)) end end
    end
    d.ask = (next(s.a) or next(s.b)) and s or nil
end
pcall(LC.AskRestore)
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGOUT")
    f:SetScript("OnEvent", function() pcall(LC.AskSave) end)
end
