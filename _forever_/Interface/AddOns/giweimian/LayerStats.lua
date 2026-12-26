-- giweimian · 换层统计、记录与命令（基于 GearInsight Forever 1.11.1）
local _, ns = ...
local LY, LH = ns.Layer, ns.LayerHop
if not (LY and LH) then return end
local LC = {}
ns.LayerStats = LC
local L = ns.L
local function now() return (GetTime and GetTime()) or 0 end
local SK = "riofutbpack"
function LC.Sum(days)
    local st, s = LY.DB().st, {}
    local cut = days and date("%Y-%m-%d", time() - (days - 1) * 86400) or ""
    for c in SK:gmatch(".") do s[c] = 0 end
    for d, b in pairs(type(st) == "table" and st or {}) do
        if type(b) == "table" and d >= cut then for c in SK:gmatch(".") do s[c] = s[c] + (tonumber(b[c]) or 0) end end
    end
    return s
end
function LC.StatLine(s, head)
    return string.format(L("%s换层：求助 %d 次 · 有人拉 %d 次 · 换成 %d 次", "%s layer moves: asked %d - pulled %d - moved %d"), head or L("近 7 天", "Last 7 days"), s.r, s.i, s.o)
        .. (s.r > 0 and string.format(L("（成功率 %d%%）", " (%d%% success)"), math.floor(s.o * 100 / s.r + 0.5)) or "")
end
function LC.StatTip(s, head)
    return LC.StatLine(s, head) .. "\n"
        .. string.format(L("没换成的：没人邀请 %d · 进队了没换成 %d · 确认不了 %d · 回弹 %d", "Failed: no invite %d - same layer %d - unconfirmed %d - bounced %d"), s.t, s.f, s.u, s.b) .. "\n"
        .. string.format(L("我帮别人：弹框 %d 次 · 拉人 %d 次（自动 %d · 手动 %d）· 对方确认到了 %d 次", "Helping: prompts %d - invites %d (auto %d/manual %d) - arrived %d"), s.p, s.a + s.c, s.a, s.c, s.k)
end
function ns.LayerStatText()
    return LC.StatTip(LC.Sum(7)) .. "\n" .. LC.StatTip(LC.Sum(), L("近 14 天（存档只留 14 天）", "Last 14 days"))
end
local AUTO_TEXT = {
    autoHelp = function(on) return on and L("换层求助：自动拉（没组队时，不弹框）", "Layer requests: auto-invite when solo") or L("换层求助：每次弹框问我", "Layer requests: ask each time") end,
    autoAccept = function(on) return on and L("会长 / 官员的组队邀请：自动接受", "Leader/officer invites: auto-accept") or L("会长 / 官员的组队邀请：不再自动接受", "Leader/officer invites: manual") end,
    autoLeave = function(on) return on and L("换过去后：自动退队", "After the move: leave the group") or L("换过去后：不自动退队", "After the move: stay in the group") end,
}
function LC.AutoText(key, on) return AUTO_TEXT[key](on) .. L("（/giwm 位面面板 → 设置里也能改）", " (also in the Layers panel -> Settings)") end
function ns.LayerSlash(sub, rawArg, arg)
    rawArg = rawArg or ""
    arg = arg or rawArg
    local d = LY.DB()
    if sub == "lead" or sub == "join" then
        if not rawArg:match("^[%w]+$") or #rawArg > 12 then return ns.Print(L("集合口令限 1 到 12 位英文字母或数字。", "Use 1-12 letters or digits.")) end
        LY.SetGather(rawArg, sub == "lead")
        return ns.Print(sub == "lead" and L("集合频道已建，口令「" .. rawArg .. "」发到群里让会员 /giwm join " .. rawArg, "Gather channel up; members: /giwm join " .. rawArg)
            or L("已加入集合频道「" .. rawArg .. "」", "Joined gather channel " .. rawArg))
    elseif sub == "leave" then LY.SetGather(nil); return ns.Print(L("已退出集合频道", "Left gather channel"))
    elseif sub == "accept" and (arg == "on" or arg == "off") then return LY.SetAuto("autoAccept", arg == "on")
    elseif sub == "autohelp" and (arg == "on" or arg == "off") then return LY.SetAuto("autoHelp", arg == "on")
    elseif sub == "autoleave" and (arg == "on" or arg == "off") then return LY.SetAuto("autoLeave", arg == "on")
    elseif sub == "auto" and (arg == "on" or arg == "off") then
        for _, k in ipairs(LY.ASK_KEYS) do LY.SetAuto(k, arg == "on") end
        return
    elseif sub == "helper" and (arg == "on" or arg == "off") then
        LH.SetHelper(arg == "on")
        return ns.Print(d.helper and L("已开启换层互助", "Helping others hop: on") or L("已关闭换层互助", "Helping others hop: off"))
    elseif sub == "pub" and (arg == "on" or arg == "off") then
        LY.SetPub(arg == "on")
        return ns.Print(LY.PubMsg(d.pub))
    elseif sub == "log" then
        return ns.ShowBox(L("换层记录", "Layer log"), L("最近 40 条，可按 Ctrl+C 复制", "Last 40 entries, Ctrl+C to copy"), table.concat(d.log or {}, "\n"))
    elseif sub == "off" or sub == "on" then
        LY.SetEnabled(sub == "on")
        return ns.Print(d.on and L("位面识别已打开", "Layer detection on") or L("位面识别已关闭", "Layer detection off"))
    end
    if sub == "stat" then return ns.Print(ns.LayerStatText()) end
    if sub == "pub" then local a, b = LC.Pub(); return ns.Print(a .. "\n" .. b) end
    ns.Print(L("/giwm 打开面板  ·  /giwm orb show|hide|reset 显示、隐藏或复位小球  ·  /giwm on|off 开关识别",
        "/giwm panel  ·  /giwm orb show|hide|reset  ·  /giwm on|off"))
    ns.Print(L("/giwm pub on|off 公共频道  ·  /giwm lead 口令 发起集合  ·  /giwm join 口令 加入集合  ·  /giwm leave 退出集合",
        "/giwm pub on|off  ·  /giwm lead CODE  ·  /giwm join CODE  ·  /giwm leave"))
    ns.Print(L("/giwm helper on|off 帮助换层  ·  autohelp 自动邀请  ·  accept 自动接受会长和官员邀请  ·  autoleave 自动退队",
        "/giwm helper on|off  ·  autohelp on|off  ·  accept on|off  ·  autoleave on|off"))
    ns.Print(L("/giwm stat 统计  ·  /giwm log 记录  ·  /giwm pub 频道状态", "/giwm stat  ·  /giwm log  ·  /giwm pub"))
end
function LC.Pub()
    local w, a, m, t, n, o = LY.PubChannel(), LY.pubAlt, LY.Mine(), now(), 0, 0
    for _, pe in pairs(LY.peers) do if pe.via.pub and t - pe.via.pub <= LY.EXPIRE then if pe.m == m then n = n + 1 else o = o + 1 end end end
    local id, r, i = w and LY.ChanIndex(w), (not LY.DB().pub and 1) or (not LY.ChanReady() and 2) or (not LY.ChanRoom() and 3) or 4, 0
    for x in L("开关关着|刚上线 10 秒内|聊天频道满了|等服务器回话 / 换图后稍候", "off|just logged in|channels full|waiting"):gmatch("[^|]+") do i = i + 1; if i == r then r = x end end
    if LY.PubPaused() then r = L("已暂停，输入 /giwm pub on 重新加入", "paused, use /giwm pub on to rejoin") end
    local info = string.format(L("其他层可点名 %d 人 · 近 7 天帮成 %d 次 · 当前接收求助%s", "Eligible helpers %d - helped in last 7 days %d - accepting requests %s"),
        LH.FreeHelpers(), LH.HelpWeek(), LH.Available() and L("开启", "on") or L("关闭", "off"))
    return string.format(L("频道 %s：%s", "Channel %s: %s"), tostring(w), id and not LY.PubPaused() and string.format(L("已加入（%d 号）", "joined (#%d)"), id) or (L("未加入 · ", "not joined - ") .. r)),
        string.format(L("备用名 x%d · 本次登录收到公共频道心跳 %d 条 · 最近 2.5 分钟：本图 %d 人（含公会会员）、别的图 %d 人 · 发送结果 %s", "alt x%d - %d heartbeats - last 2.5 min: %d here (incl. guild), %d elsewhere - send %s"), m and a[m] or 0, a.rx or 0, n, o, tostring(a.res)) .. "\n" .. info
end

-- 两端都记住两小时内的点名，避免重载后再找会直接忽略请求的人。
function LC.AskRestore()
    local d = LY.DB(); local s = d.ask
    if type(s) ~= "table" then return end
    local tw, tn = time(), now()
    for k, list in pairs({a = LH.askedAt, b = LH.askedBy}) do
        for name, w in pairs(type(s[k]) == "table" and s[k] or {}) do
            local ago = tw - (tonumber(w) or 0)
            if ago >= 0 and ago < LH.REASK and (list[name] or -1e9) < tn - ago then list[name] = tn - ago end
        end
    end
end
function LC.AskSave()
    local d = LY.DB(); local tw, tn = time(), now()
    local s = { a = {}, b = {} }
    for k, list in pairs({a = LH.askedAt, b = LH.askedBy}) do
        for name, t in pairs(list) do if tn - t < LH.REASK then s[k][name] = math.floor(tw - (tn - t)) end end
    end
    d.ask = (next(s.a) or next(s.b)) and s or nil
end
