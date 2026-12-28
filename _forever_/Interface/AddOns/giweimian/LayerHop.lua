-- giweimian · 求助、邀请与换层确认（基于 GearInsight Forever 1.11.1）
local _, ns = ...
local LY = ns.Layer
if not LY then return end
local L = ns.L

local LH = {}
ns.LayerHop = LH
function LH.Queued()
    local G = C_LFGList
    if G and G.HasActiveEntryInfo and G.HasActiveEntryInfo() then return true end
    local a = G and G.GetApplications and G.GetApplications()
    for _, id in ipairs(type(a) == "table" and a or {}) do
        local _, st, ps = G.GetApplicationInfo(id)
        if st == "applied" or st == "invited" or ps then return true end
    end
    return GetLFGMode and LE_LFG_CATEGORY_LFD and GetLFGMode(LE_LFG_CATEGORY_LFD) and true or false
end
local function queued() local ok, q = pcall(LH.Queued); return ok and q end
LH.COOLDOWN = 0
LH.AFTER_INST = 0
LH.FRESH = 300
LH.RATIO = 1.5
LH.HELP_MAX, LH.HELP_WIN = 5, 600
LH.ACCEPT_WIN = 30
LH.POP_DELAY = 3
LH.CLAIMED_LINGER = 4
LH.POP_LIVE = 90
LH.BATCH_MAX, LH.BATCH_DELAY = 3, 5
LH.SAME_AFTER = 10
LH.SAME_FRESH = 5
LH.CONFIRM = 15
LH.JOIN_WIN = 300
LH.PROBE_AT = { 0.5, 1, 1.5, 2, 3, 4, 5, 6, 8, 10, 12, 14 }
LH.RECENT_WIN = 20
local SETTLE, REREAD, UNDO_CD = 2, 0, 15
LH.VERIFY_WIN = 180
LH.HOP_TRUST = 300
LH.recent = {}
LH.lastHop = nil
LH.lastReq = -1e9
LH.pending = nil
LH.helped = {}
LH.popups = {}
LH.askedAt = {}
LH.popped = {}
LH.askedBy = {}
LH.POP_MAX, LH.POP_WIN, LH.REASK = 3, 600, 7200
LH.seenReq = {}

local function now() return (GetTime and GetTime()) or 0 end
local function me() return UnitName and UnitName("player") or "?" end
local function sameName(a, b)
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    a, b = (a:gsub("%-.*$", "")), (b:gsub("%-.*$", ""))
    if a == "" or b == "" then return false end
    if a == b then return true end
    return a:sub(1, #b + 1) == b .. " " or b:sub(1, #a + 1) == a .. " "
end
LH.SameName = sameName
local function leaderName()
    if not UnitIsGroupLeader then return nil end
    for _, u in ipairs({ "party1", "party2", "party3", "party4" }) do
        local ok, isL = pcall(UnitIsGroupLeader, u)
        if ok and isL then
            local n
            if GetUnitName then local ok2, v = pcall(GetUnitName, u, false); if ok2 then n = v end end
            if type(n) ~= "string" or ns.Secret(n) then local ok3, v = pcall(UnitName, u); n = ok3 and v or nil end
            if type(n) == "string" and not ns.Secret(n) then return n end
        end
    end
    return nil
end
function LH.PeerByName(name)
    if type(name) ~= "string" or ns.Secret(name) then return nil end
    local s = name:gsub("%-.*$", "")
    if LY.peers[s] then return LY.peers[s] end
    for k, pe in pairs(LY.peers) do if sameName(k, s) then return pe end end
    return nil
end
function LH.RecentHelper(name)
    if type(name) ~= "string" or ns.Secret(name) then return nil end
    local t = now()
    for n, r in pairs(LH.recent) do
        if t - (r.t or 0) <= LH.RECENT_WIN and sameName(n, name) then return r, n end
    end
    return nil
end
function LH.Exclusions(m)
    local names, zs, zset = {}, {}, {}
    local t = now()
    for n, r in pairs(LH.recent) do
        if t - (r.t or 0) > LH.RECENT_WIN then LH.recent[n] = nil
        else
            names[#names + 1] = n
            if r.m == m and r.z and not zset[r.z] then zset[r.z] = true; zs[#zs + 1] = r.z end
        end
    end
    table.sort(names); table.sort(zs)
    return names, zs, zset
end
function LH.IsExcluded(peer, m)
    if type(peer) ~= "table" then return false end
    if LH.RecentHelper(peer.name) then return true end
    local _, _, zset = LH.Exclusions(m)
    return (peer.m == m and peer.z and zset[peer.z]) and true or false
end
LH.helpLog = {}
LH.HC_WIN = 1800
function LH.HelpCount()
    local t, n = now(), 0
    for i = #LH.helpLog, 1, -1 do if t - LH.helpLog[i] > LH.HC_WIN then table.remove(LH.helpLog, i) else n = n + 1 end end
    return n
end

-- ---------- 我的任务目标 ----------
function LH.ObjectiveName(text)
    if type(text) ~= "string" or ns.Secret(text) then return nil end
    local s = text:gsub("%s*:%s*%d+%s*/%s*%d+%s*$", ""):gsub("%s*：%s*%d+%s*/%s*%d+%s*$", "")
    local fmt = _G.QUEST_MONSTERS_KILLED
    if type(fmt) == "string" then
        local head = fmt:match("^(.-)%s*:") or fmt:match("^(.-)%s*：") or fmt
        local pre, post = head:match("^(.-)%%s(.*)$")
        if pre and pre ~= "" and s:sub(1, #pre) == pre then s = s:sub(#pre + 1) end
        if post and post ~= "" and s:sub(-#post) == post then s = s:sub(1, -#post - 1) end
    end
    s = s:gsub("%s+[Ss]lain$", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return s ~= "" and s or nil
end

function LH.MyQuests()
    local out = {}
    if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return out end
    local ids = {}
    if C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        local n = C_QuestLog.GetNumQuestLogEntries() or 0
        for i = 1, n do
            local ok, info = pcall(C_QuestLog.GetInfo, i)
            if ok and type(info) == "table" and not info.isHeader and info.questID then ids[#ids + 1] = info.questID end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        local n = GetNumQuestLogEntries() or 0
        for i = 1, n do
            local ok, _, _, _, isHeader, _, _, _, qid = pcall(GetQuestLogTitle, i)
            if ok and not isHeader and qid then ids[#ids + 1] = qid end
        end
    end
    for _, qid in ipairs(ids) do
        local ok, objs = pcall(C_QuestLog.GetQuestObjectives, qid)
        if ok and type(objs) == "table" then
            for _, o in ipairs(objs) do
                if o.type == "monster" and not o.finished then
                    local nm = LH.ObjectiveName(o.text)
                    if nm then
                        out[qid] = out[qid] or { names = {}, left = 0 }
                        out[qid].names[nm] = true
                        out[qid].left = out[qid].left + math.max(0, (o.numRequired or 0) - (o.numFulfilled or 0))
                    end
                end
            end
        end
    end
    return out
end

function LH.TargetNpcs(quests)
    local names = {}
    for _, q in pairs(quests or LH.MyQuests()) do for nm in pairs(q.names) do names[nm] = true end end
    local ids = {}
    for npc, nm in pairs(LY.names) do if names[nm] then ids[npc] = true end end
    return ids
end

-- GI 1.15.6 的 h7 按成功回执的时间滚动计算，不把发出的邀请算作成功。
function LH.HelpWeek(add)
    local d, t = LY.DB(), time()
    local times = type(d.helpTimes) == "table" and d.helpTimes or {}
    d.helpTimes = times
    for i = #times, 1, -1 do
        local at = times[i]
        if type(at) ~= "number" or at > t or t - at >= 7 * 86400 then table.remove(times, i) end
    end
    if add then
        times[#times + 1] = t
        if #times > 99 then table.remove(times, 1) end
    end
    return #times
end
function LH.Available()
    local d = LY.DB()
    return d.on and d.helper and not queued() and LH.InviteRoom() > 0
        and (LH.PopOn() and not ns.QuietToday() or d.autoHelp == true or LH.autoAll)
end
LY.AddFields(function(t, scope)
    if LH.Available() then t.hp = 1 end
    local h7 = LH.HelpWeek()
    if h7 > 0 then t.h7 = h7 end
    t.hc = LH.HelpCount()
    if scope ~= "pub" then return end
    local qs = LH.MyQuests()
    local qids = {}
    for qid in pairs(qs) do qids[#qids + 1] = qid end
    table.sort(qids)
    while #qids > 6 do table.remove(qids) end
    t.q = table.concat(qids, ",")
    local tg = LH.TargetNpcs(qs)
    local list = {}
    for npc in pairs(LY.seen) do
        local n = LY.SeenCount(npc)
        if n > 0 then list[#list + 1] = { npc = npc, n = n, tg = tg[npc] and 1 or 0 } end
    end
    table.sort(list, function(a, b) if a.tg ~= b.tg then return a.tg > b.tg end; if a.n ~= b.n then return a.n > b.n end; return a.npc < b.npc end)
    local parts = {}
    for i = 1, math.min(8, #list) do parts[i] = list[i].npc .. ":" .. math.min(99, list[i].n) end
    t.t = table.concat(parts, ",")
end)

-- ---------- 打分 ----------

function LH.Blocked()
    if not LY.DB().on then return "off" end
    if LY.InInstance() then return "instance" end
    if LH.pending and LH.pending.joinedAt and now() - LH.pending.joinedAt < LH.JOIN_WIN then return "confirming" end
    if IsInGroup and IsInGroup() then return "ingroup" end
    if now() - (LY.leftInstanceAt or -1e9) < LH.AFTER_INST then return "afterinst" end
    if not LY.Confirmed() then return "nolayer" end
    if now() - LH.lastReq < LH.COOLDOWN then return "cooldown" end
    if LH.pending and not LH.pending.joinedAt then return "pending" end
    return nil
end
function LH.CooldownLeft() return math.max(0, math.ceil(LH.COOLDOWN - (now() - LH.lastReq))) end
function LH.AskLeft(name)
    local r, t = LH.RecentHelper(name), now()
    return math.max(0, math.ceil(math.max(LH.REASK - (t - (LH.askedAt[name] or -1e9)),
        r and LH.RECENT_WIN - (t - r.t) or 0)))
end

-- ---------- 发起：求邀请 ----------
local function nonce() return string.format("%x%04x", math.floor(now() * 10) % 65536, math.random(0, 65535)) end
local function firstQuest()
    local q
    for qid in pairs(LH.MyQuests()) do q = q and math.min(q, qid) or qid end
    return q
end
function LH.PickHelper(list, skip)
    if type(list) ~= "table" or #list == 0 then return nil end
    local tiers = { {}, {}, {} }
    for _, peer in ipairs(list) do
        if (skip and skip[peer.name]) or LH.AskLeft(peer.name) > 0 then
        elseif peer.hp and not peer.ig then table.insert(tiers[1], peer)
        elseif peer.hp then table.insert(tiers[2], peer)
        else table.insert(tiers[3], peer) end
    end
    local cand = (#tiers[1] > 0 and tiers[1]) or (#tiers[2] > 0 and tiers[2]) or tiers[3]
    local function key(peer) return (peer.hc == nil) and 1 or 0, peer.hc or 0, LH.askedAt[peer.name] or -1e12 end
    local function less(a1, a2, a3, b1, b2, b3)
        if a1 ~= b1 then return a1 < b1 end
        if a2 ~= b2 then return a2 < b2 end
        return a3 < b3
    end
    local best, ties = nil, {}
    local k1, k2, k3
    for _, peer in ipairs(cand) do
        local c1, c2, c3 = key(peer)
        if not best or less(c1, c2, c3, k1, k2, k3) then best, ties, k1, k2, k3 = peer, { peer }, c1, c2, c3
        elseif c1 == k1 and c2 == k2 and c3 == k3 then ties[#ties + 1] = peer end
    end
    if #ties > 1 then best = ties[math.random(1, #ties)] end
    return best and best.name or nil, best
end

local function newCtx()
    local m, z = LY.Mine()
    LH.round = nil
    LH.ctx = { t = now(), m = m, from = z, a = {}, n = {} }
end
local function res(k, c)
    c = c or LH.ctx
    if not c or c.res and ("tbfuo"):find(c.res) >= ("tbfuo"):find(k) then return false end
    if c.res then LY.Stat(c.res, -1) end
    c.res = k; LY.Stat(k)
    return true
end
local function toName(n) return (tostring(n or ""):gsub("%-.*$", ""):match("^(%S+)")) or n end

LH.last = nil
function LH.SetResult(ok, text, m, z, tpl)
    LH.last = { ok = ok, text = text, t = now(), m = m, z = z, tpl = tpl }
    LY.Log("结果 " .. tostring(text))
    LY.Flash(text, ok and 0.2 or 1, ok and 1 or 0.45, ok and 0.6 or 0.35)
    LY.dirty = true
end
-- 同轮所有点名共享倒计时。认领、实际邀请或进队后停止补发。
local function canSend(p)
    if LH.pending ~= p or p.joinedAt or p.claimed or p.inviter or not LY.DB().on then return false end
    if now() - p.t >= LH.ACCEPT_WIN or LY.InInstance() or (IsInGroup and IsInGroup()) then return false end
    local m, z = LY.Mine()
    return m == p.m and z == p.from
end
local function sendRequest(p, dist, msg, target, attempt)
    if not canSend(p) then return end
    local done, err = LY._rawSend(dist, msg)
    local route = dist:match("^[^:]+")
    if done and not err then
        p.sent = true
        local c = LH.ctx
        if c and not c.sent then c.sent = true; LY.Stat("r") end
        if target then
            LH.askedAt[target.name] = now()
            LH.Track(target.n, target.full)
            p.names[#p.names + 1] = target.name
            LY.dirty = true
            route = route .. " " .. target.name
        end
        LY.Log("求助已提交 " .. route .. (route == "PUB" and (" " .. tostring(LY.pubJoined)) or ""))
        return
    end
    attempt = attempt or 1
    if (not done or err == "login") and attempt < 4 and C_Timer and C_Timer.After then
        C_Timer.After(attempt, function() sendRequest(p, dist, msg, target, attempt + 1) end)
    else
        LY.Log("求助未发出 " .. route .. " " .. tostring(err))
    end
end
local function watch(p)
    LH.last = nil
    if not (C_Timer and C_Timer.After) then return end
    local function check()
        if LH.pending ~= p or p.joinedAt then return end
        if StaticPopup_Visible and StaticPopup_Visible("PARTY_INVITE") and now() - p.t < LH.POP_LIVE then
            C_Timer.After(3, check)
            return
        end
        LH.pending = nil
        local c = LH.ctx
        local who = p.helper and tostring(p.helper):gsub("%-.*$", "")
        local map, z = LY.Mine()
        if map ~= p.m or z ~= p.from then
            return LH.SetResult(false, L("地图或层码已变，已停止本轮求助。", "Map or layer changed. Request stopped."))
        end
        local text = LH.MissText and LH.MissText(p, who) or L("没换成：没有人邀请你", "No move: nobody invited you")
        if c and c.sent and not c.miss then res("t") end
        LH.SetResult(false, text)
    end
    -- 首发时没有可点名的帮手，才需要等迟到的心跳。
    if p.broadcast then
        local function supplement()
            if not canSend(p) or p.names then return end
            if not LH.Supplement(p) and now() - p.t < LH.ACCEPT_WIN - 10 then
                C_Timer.After(3, supplement)
            end
        end
        C_Timer.After(LH.BATCH_DELAY, supplement)
    end
    C_Timer.After(7, function()
        if not p.sent and p.broadcast and p.names then
            C_Timer.After(LH.BATCH_DELAY, function() if not p.sent then check() end end)
        elseif not p.sent then check() end
    end)
    C_Timer.After(LH.ACCEPT_WIN, check)
end
LH.Watch = watch

-- 求助走公会与已选择的公共频道。首次开启公共频道时，只补发尚未过期的请求。
function LH.Request(z, initialBatch)
    local st, txt = LH.AlreadyMoved(z, z ~= nil)
    if st then return false, st, txt end
    local why = LH.Blocked()
    if why then return false, why end
    local m, myZ = LY.Mine()
    if z and z == myZ then return false, "same" end
    local guild, pub = IsInGuild and IsInGuild(), LY.DB().pub
    -- 无公会时，先确认有可用的公共频道，避免空等一轮或记入失败统计。
    if not guild and not pub then
        if pub == nil then
            local at = now()
            LY.AskOnce("pub", {
                text = L("你没有加入公会。是否加入同图公共频道，分享层码和任务信息并发起求助？", "No guild. Join the public channel to share layer and quest data and request a move?"),
                yes = L("加入并求助", "Join and ask"), no = L("暂不开启", "Keep off"),
                onYes = function()
                    LY.SetPub(true)
                    local map, current = LY.Mine()
                    if not LY.DB().on or map ~= m or current ~= myZ or now() - at > LY.ASK_FRESH then return end
                    local ok, reason, detail = LH.Request(z)
                    ns.LayerPub.Msg(ok, reason, ns.LayerOrb.SENT(), detail)
                    ns.LayerOrb.Update(true)
                end,
            })
            return false, "pub", L("开启同图公共频道后才能求助。", "Join the public channel to request a move.")
        end
        return false, "pub", L("你没有加入公会，请先用 /giwm pub on 开启同图公共频道。", "No guild. Use /giwm pub on first.")
    end
    if pub and LY.PubPaused() then
        if not guild then return false, "pub", L("公共频道已暂停，输入 /giwm pub on 重新加入。", "Channel paused. Use /giwm pub on to rejoin.") end
        pub = false
    end
    if not guild and not LY.SyncPub() and (LY.PubPaused() or not LY.ChanReady() or not LY.ChanRoom() or not LY.PubChannel()) then
        return false, "pub", L("公共频道尚未连接，请稍后再试。输入 /giwm pub 可查看状态。", "Channel unavailable. Try again shortly or use /giwm pub for details.")
    end
    -- 可用帮手一批就能请完时直接并行点名。
    if not z and pub ~= nil and LH.Candidates then
        local _, _, excluded = LH.Exclusions(m)
        local list = LH.Candidates(nil, excluded)
        if #list > 0 and #list <= LH.BATCH_MAX then
            local who, _, detail = LH.AskChain(list)
            if who then return true, nil, detail end
        end
    end
    local n = nonce()
    LH.lastReq = now()
    local xn, xz, xset = {}, nil, nil
    if not z then
        local names, zs, zset = LH.Exclusions(m)
        for i = 1, math.min(3, #names) do xn[i] = toName(names[i]) end
        if #zs > 0 then xz = table.concat(zs, ","); xset = zset end
    end
    LH.pending = { m = m, z = z, n = n, t = now(), from = myZ, hop = true, broadcast = true, free = LH.FreeHelpers and LH.FreeHelpers(z), xset = xset }
    newCtx()
    watch(LH.pending)
    LH.Track(n)
    local msg = LY.Encode("R", { m = m, z = z, f = myZ, q = firstQuest(), n = n, x = (#xn > 0) and table.concat(xn, ",") or nil, xz = xz })
    LY.Log("我求换层 m=" .. tostring(m) .. " z=" .. tostring(z or "任意") .. " from=" .. tostring(myZ) .. " 空闲=" .. tostring(LH.pending.free))
    local pending = LH.pending
    if guild then sendRequest(pending, "GUILD", msg) end
    if pub then sendRequest(pending, "PUB", msg) end
    if pub == nil then
        LY.AskOnce("pub", { text = L("已向公会求助。是否也加入同图公共频道，分享层码和任务信息，向其他玩家求助？", "Asked your guild. Also join the public channel to share layer and quest data and ask other players?"),
            yes = L("打开公共频道", "Join channel"), no = L("只找公会", "Guild only"),
            onYes = function()
                LY.SetPub(true)
                if LH.pending == pending and not pending.joinedAt and LY.Mine() == m and now() - pending.t < LH.ACCEPT_WIN then
                    sendRequest(pending, "PUB", msg)
                end
            end })
    end
    -- 广播和点名用同一个请求号，同一位帮手只处理一次。
    local _, detail = LH.Supplement(pending, true, initialBatch)
    if detail then return true, nil, detail end
    if not pending.sent then
        return true, nil, L("正在重试发送换层求助，请稍候。", "Retrying the request. Please wait.")
    end
    if guild and LY.PubPaused() and LY.DB().pub then
        return true, nil, L("公共频道已暂停，本次只向公会求助。输入 /giwm pub on 重新加入。", "Guild only. Use /giwm pub on to rejoin the public channel.")
    end
    return true
end
-- 同批密语共用请求号，每人仍有独立的 to。GI 据此去重并在有人认领后收起弹框。
local function pickBatch(list, far, z, rc)
    local batch, tried = {}, {}
    local m, myZ = LY.Mine()
    while #batch < LH.BATCH_MAX do
        local name, any = LH.PickHelper(list, tried), false
        if not name then name, any = LH.PickHelper(far, tried), true end
        if not name then break end
        tried[name] = true
        local pe = LY.peers[name]
        if pe and not pe.inst and now() - (pe.seen or 0) <= LY.EXPIRE and
            not LY.IsMe(pe.full or name) and (any or pe.m == m and pe.z and pe.z ~= myZ and (not z or pe.z == z)) then
            -- 保留单独请公会会员帮忙的入口，不向整批未开互助或在队的人点名。
            local manual = pe.ig or not (pe.hp or rc and pe.rb)
            if not manual or #batch == 0 then
                batch[#batch+1] = {name=name, full=pe.full or name, m=pe.m, z=pe.z, any=any, rb=rc and pe.rb and not pe.hp}
                if manual then break end
            end
        end
    end
    return batch
end

function LH.WaitingFor(p)
    if p.inviter or p.claimed then return p.inviter or p.claimed end
    local names = p.names
    if names and #names > 1 then return string.format(L("%d 位帮手", "%d helpers"), #names) end
    return names and names[1] or p.helper
end

local function sendBatch(p, batch)
    p.names = {}
    if #batch == 1 and not p.broadcast then
        p.helper = batch[1].name
        if not batch[1].any then p.z = batch[1].z end
    end
    local q = firstQuest()
    for _, target in ipairs(batch) do
        -- GI 先对广播去重，再检查回报资格。仅回报点名需要单独的请求号。
        if target.rb then p.rbNonce = p.rbNonce or nonce() end
        target.n = target.rb and p.rbNonce or p.n
        local msg = LY.Encode("R", { any = target.any and 1, m = target.m, z = target.z, f = p.from,
            q = not target.any and q or nil, n = target.n, to = toName(target.name), rc = target.rb and 1 or nil })
        sendRequest(p, "WHISPER:" .. target.full, msg, target)
    end
    if #p.names == 0 then return L("正在重试发送点名求助。", "Retrying direct request.") end
    return string.format(L("已请 %s 拉你，收到邀请后请手动点「接受」。", "Asked %s. Click Accept when invited."), LH.WaitingFor(p))
end

function LH.Supplement(p, immediate, batch)
    if not canSend(p) or p.names then return false end
    if not batch then
        local rc = not immediate and LH.HelpWeek() >= 5
        batch = pickBatch(LH.Candidates(p.z, p.xset, rc), p.far, p.z, rc)
    end
    if #batch == 0 then return false end
    local text = sendBatch(p, batch)
    if not immediate then LY.Flash(text) end
    return true, text
end

function LH.AskChain(list, far, z)
    local st, txt = LH.AlreadyMoved(z, true)
    if st then return nil, st, txt end
    local why = LH.Blocked()
    if why then return nil, why end
    local batch = pickBatch(list, far, z)
    if #batch == 0 then return nil, "nobody" end
    if z and #batch == LH.BATCH_MAX and #LH.Candidates(z) > LH.BATCH_MAX then
        local ok, reason, detail = LH.Request(z, batch)
        if not ok then return nil, reason, detail end
        LH.pending.far = far
        return LH.WaitingFor(LH.pending) or L("该层帮手", "helpers on that layer"), nil, detail
    end
    local m, myZ = LY.Mine()
    local p = { m=m, from=myZ, z=z, n=nonce(), t=now(), hop=true }
    newCtx()
    LH.pending, LH.lastReq = p, p.t
    watch(p)
    local detail = sendBatch(p, batch)
    return LH.WaitingFor(p) or batch[1].name, nil, detail
end

LY.ExpectZ = function(map)
    local p = LH.pending
    if p and p.m == map and p.z then return p.z end
    return nil
end

-- 正在求助时，无论帮手的公会会阶如何，都由玩家手动接受邀请。
table.insert(LY.acceptRules, 1, function()
    local p, c = LH.pending, LH.ctx
    if p or (c and c.res ~= "o" and now() - (c.t or 0) <= LH.POP_LIVE) then
        LY.noWhy = "切位面不自动接受"
        return true, "no"
    end
    return nil
end)
function LY.Recheck() LY.missInv = nil end

local function helperOf(p)
    local who = p.leader or p.helper
    return who and tostring(who):gsub("%-.*$", "") or L("公会会员", "A guildmate")
end
local function inHop(ld)
    if type(ld) ~= "table" then return LY.InMyGroup(ld) end
    if not (ld.leader or next(ld.mates or {})) then return true end
    if LY.InMyGroup(ld.leader) then return true end
    for n in pairs(ld.mates or {}) do if LY.InMyGroup(n) then return true end end
    return false
end
local function hopName(ld) return tostring(type(ld) == "table" and (ld.leader or ld.helper) or ld or "换层") end
local function doLeave(d, ld)
    if not LY.DB().on or not LY.DB().autoLeave or LY.InInstance() then LH.leaveQ = nil; return end
    local f = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
    if not f then return end
    if d and C_Timer and C_Timer.After then C_Timer.After(d, function() doLeave(nil, ld) end); return end
    if not (IsInGroup and IsInGroup()) or ld and not inHop(ld) then LH.leaveQ = nil; return LY.Log("不退队：已不在 " .. hopName(ld) .. " 的队里（队长 / 帮手 / 进队时的队友都不在）") end
    if LY.InCombat() then LH.leaveQ = ld or true; return LY.Log("战斗中：脱战后再自动退队") end
    LH.leaveQ = nil
    local ok, e = pcall(f)
    LY.Log(ok and ("自动退队 " .. (ld and hopName(ld) or "")) or ("自动退队失败：" .. tostring(e)))
    return ok
end
local function addMates(c)
    if not (c and c.joinedAt) or now() - c.joinedAt > 5 then return end
    c.mates = c.mates or {}
    local raid, me = IsInRaid and IsInRaid(), UnitName and UnitName("player")
    for i = 1, math.max((GetNumGroupMembers and GetNumGroupMembers()) or 0, 4) do
        local ok, n = pcall(UnitName, (raid and "raid" or "party") .. i)
        if ok and type(n) == "string" and not ns.Secret(n) and n ~= me then c.mates[n] = true end
    end
end
function LH.AskLeave(ld)
    local at = now()
    return LY.AskOnce("autoLeave", {
        text = L("已经换到新的一层。以后换过去后要自动退队吗？", "You're on the new layer. Leave the group automatically after future moves?"),
        yes = L("以后都自动退", "Always leave"), no = L("不自动退", "Don't leave"),
        onYes = function()
            if now() - at > LY.ASK_FRESH or not (IsInGroup and IsInGroup()) then return end
            if doLeave(nil, ld) then ns.Print(L("已退队", "Left the group") .. LY.OffHint()) end
        end,
    })
end
local function leaveIfAuto(arrived, ld)
    if not (IsInGroup and IsInGroup()) then return false end
    local a = LY.DB().autoLeave
    if a == true then doLeave(LH.LEAVE_DELAY, ld); return true end
    if a == nil and arrived then LH.AskLeave(ld) end
    return false
end
local function undo(c, bounce)
    local who = c.leader or c.helper
    if type(who) ~= "string" then return end
    local _, k = LH.RecentHelper(who)
    if k then LH.recent[k] = nil end
    LH.recent[(who:gsub("%-.*$", ""))] = { t = now() - LH.RECENT_WIN + UNDO_CD, m = c.m, from = c.from }
    for n in pairs(LH.askedAt) do if sameName(n, who) then LH.askedAt[n] = nil end end
    if bounce then local pe = LH.PeerByName(who); LY.Queue("WHISPER:" .. (pe and pe.full or who), LY.Encode("D", { n = "0", ok = 0, h = who }), true) end
    if LH.OnUndo then pcall(LH.OnUndo, who, bounce) end
end
local late
local chgAt = -1e9
local function giveUp(c)
    if LY.InCombat() then c.waitRegen = true; return LY.Log("确认窗到了但在战斗中：脱战后读层再判") end
    c.waitRegen = nil
    local m, z = LY.Mine()
    if late(nil, z, m, true) then return end
    if not res("u", c) then return end
    local t, ls, pd = now(), LY.lastSeen, LY.pend
    LY.Log(string.format("确认不了：进队 %d 秒 图 %s（求助时 %s）层 %s 原 %s 最近读到 %s 待定 %s 换层 %s",
        math.floor(t - (c.joinedAt or t)), tostring(m), tostring(c.m), tostring(z), tostring(c.from),
        ls and (tostring(ls.z) .. "@" .. math.floor(t - (ls.at or 0)) .. "秒前") or "无", tostring(pd and pd.z),
        chgAt > (c.joinedAt or t) and (math.floor(t - chgAt) .. "秒前") or "进队后没变"))
    c.uAt = t
    undo(c)
    LH.Finish(false, c.leader)
    LH.SetResult(false, string.format(L("进了 %s 的队，%d 秒内未确认新层。请指向附近的 NPC 或怪物重新识别。", "Joined %s's group but no layer read in %ds. Mouse over an NPC to check."), helperOf(c), LH.CONFIRM))
end
local function receipt(p, ok)
    local r = LH.round
    if not (r and not r.done and r.ids[p.n]) then LH.round = nil; LH.Track(p.n, p.helper and LY.peers[p.helper] and LY.peers[p.helper].full) end
    local w = p.leader or p.helper
    if p.helper and sameName(p.helper, w) then w = p.helper else local pe = LH.PeerByName(w); w = pe and pe.name or w end
    LH.Finish(ok, w)
end

LH.DONE_WIN, LH.LEAVE_DELAY = 120, 1
function LH.Track(n, to)
    local r = LH.round
    if not r or r.done or now() - r.t > LH.POP_LIVE + 10 then r = { ns = {}, ids = {}, to = {}, bc = {} }; LH.round = r end
    local m, z = LY.Mine()
    r.t, r.m, r.from = now(), r.m or m, r.from or z
    if not r.ids[n] then r.ids[n] = true; r.ns[#r.ns + 1] = n end
    if to then r.to[to] = n else r.bc[#r.bc + 1] = n end
    local c = LH.ctx
    if c then c.n[n] = now(); if to then c.a[to] = now() end end
end
function LH.Finish(ok, who)
    local r = LH.round
    if not r or r.done then return end
    r.done, r.ok, r.who = now(), ok, who
    local last, guild = r.ns[#r.ns], IsInGuild and IsInGuild()
    local function send(dist, n, rest) LY.Queue(dist, LY.Encode("D", { n = n, ok = ok and 1 or 0, h = who, ns = rest }), true) end
    local function both(n, rest) send("PUB", n, rest); if guild then send("GUILD", n, rest) end end
    for _, n in ipairs(r.bc) do if n ~= last then both(n) end end
    for to, n in pairs(r.to) do send("WHISPER:" .. to, n) end
    both(last, #r.ns > 1 and table.concat(r.ns, ",", 1, #r.ns - 1) or nil)
end
table.insert(LY.acceptRules, 1, function(s)
    local r = LH.round
    if LH.pending or not (r and r.ok and now() - r.done <= LH.DONE_WIN) or sameName(r.who, s) then return nil end
    local pe, hit = LH.PeerByName(s), nil
    hit = pe and pe.hp
    for to in pairs(r.to) do hit = hit or sameName(to, s) end
    if not hit then return nil end
    r.said = r.said or {}
    if not r.said[s] then
        r.said[s] = true
        ns.Print(string.format(L("%s 邀请你组队：你已经换好层了（%s 拉的），这个邀请可以拒绝", "%s invited you: you've already moved layer (via %s) - you can decline"), s, tostring(r.who or "?"):gsub("%-.*$", "")))
    end
    return true, "no"
end)

LY.OnChange(function()
    chgAt = now()
    local p = LH.pending or LH.ctx
    if p and p.joinedAt and C_Timer and C_Timer.After then C_Timer.After(SETTLE + 0.5, function()
        if LH.pending == p then LH.CheckJoined(p) elseif LH.ctx == p and not LH.pending then local m, z = LY.Mine(); late(nil, z, m) end
    end) end
end)
local function hit(c, map, new, force)
    local f0 = LY.XOnMap(c.m, c.from, map)
    if not (f0 and new) or new == f0 then return false end
    local ls, j, pd = LY.lastSeen, c.joinedAt, LY.pend
    local back = pd and pd.z == f0 and not force and now() - (pd.at or 0) < SETTLE
    if j and map == c.m and ls and ls.m == map and ls.z == new and (ls.at or 0) > j and not back
        and (force or chgAt > j - SETTLE and now() - math.max(chgAt, pd and pd.z == f0 and pd.at or 0) >= SETTLE) then return true end
    local pe = LH.PeerByName(c.leader or c.helper)
    local lz = pe and LY.XOnMap(pe.m, pe.z, map)
    if lz == new then return true end
    if lz and (pe.zAt or 0) > (c.joinedAt or 1e12) then return false end
    local cu, n = LY.cur, 0
    if cu.map == map and cu.z == new then for _ in pairs(cu.npcs or {}) do n = n + 1 end end
    return n >= 2
end
local function arrive(p, map, new)
    LH.pending = nil
    res("o")
    receipt(p, true)
    local who = helperOf(p)
    local where = LY.LayerName(map, new)
    local r = LH.RecentHelper(p.leader or p.helper)
    if not r then LH.MarkRecent(p); r = LH.RecentHelper(p.leader or p.helper) end
    if r then r.ok, r.z, r.m = true, new, map end
    LH.lastHop = { ok = true, who = who, leader = p.leader or p.helper, m = map, z = new, from = p.from, fm = p.m, t = now() }
    local left = leaveIfAuto(true, p)
    local tail = left and L("，已自动退队", ", left group") or ""
    ns.Print(string.format(L("%s 把你拉到了 %s", "%s pulled you to %s"), who, where) .. (left and (tail .. LY.OffHint()) or ""))
    local tpl = string.format(L("换层成功：%s 把你拉到了 ", "Moved: %s pulled you to "), tostring(who):gsub("%%", "%%%%")) .. "%s" .. tail
    LH.SetResult(true, string.format(L("换层成功：%s 把你拉到了 %s", "Moved: %s pulled you to %s"), who, where) .. tail, map, new, tpl)
    local pe = LH.PeerByName(p.leader or p.helper)
    LY.Log("核对：拉我的 " .. tostring(pe and pe.name or who) .. " 报 z=" .. tostring(pe and pe.z) .. " / 我读到 z=" .. tostring(new))
end

LY.OnChange(function(_, new, map)
    local p = LH.pending
    if not (p and new) then return end
    if p.joinedAt and hit(p, map, new) or not p.joinedAt and map == p.m and p.z and new == p.z then arrive(p, map, new) end
end)

late = function(_, new, map, force)
    local c, r = LH.ctx, LH.round
    if LH.pending or not new then return end
    if r and not r.done and now() - r.t < LH.POP_LIVE + 10 and IsInGroup and IsInGroup() and hit({ m = r.m, from = r.from, leader = leaderName() }, map, new) then LH.Finish(true, leaderName()) end
    if not (c and c.joinedAt and now() - c.joinedAt < LH.JOIN_WIN) or not hit(c, map, new, force) then return end
    local wasU = c.res == "u"
    if not res("o", c) then return end
    if wasU and r then r.done = nil end
    LH.Finish(true, c.leader)
    LH.lastHop = { ok = true, who = helperOf(c), leader = c.leader, m = map, z = new, from = c.from, fm = c.m, t = now() }
    LH.MarkRecent(c)
    local left = leaveIfAuto(true, c)
    LH.SetResult(true, string.format(L("换层成功：%s 把你拉到了 %s", "Moved: %s pulled you to %s"), helperOf(c), LY.LayerName(map, new))
        .. (left and L("，已自动退队", ", left group") or ""))
    return true
end
LY.OnChange(late)

LY.OnChange(function(_, new, map)
    local h = LH.lastHop
    if not (h and h.ok and new) or LH.pending or now() - h.t > LH.VERIFY_WIN or new ~= LY.XOnMap(h.fm, h.from, map) then return end
    h.ok = false
    LY.Stat("o", -1); LY.Stat("b")
    local c = LH.ctx
    if c and c.res == "o" then c.res = "b" end
    undo(h, true)
    LH.SetResult(false, string.format(L("没换成：读到附近的怪，你又回到了原来那层（%s）。不算请过 %s，可马上再请", "Bounced back to %s - not counted, ask %s again"), LY.LayerName(map, new), tostring(h.who)))
end)

function LH.CheckJoined(p, final)
    if LH.pending ~= p or not p.joinedAt then return end
    local m, z = LY.Mine()
    if hit(p, m, z, final or p.ask) then return arrive(p, m, z) end
    local ls = LY.lastSeen
    local f0 = LY.XOnMap(p.m, p.from, m)
    if f0 and z == f0 and ls and ls.m == m and ls.z == f0 and now() - (ls.at or 0) <= LH.SAME_FRESH and now() - p.joinedAt >= LH.SAME_AFTER then
        LH.pending = nil
        res("f")
        receipt(p, false)
        undo(p)
        LH.lastHop = nil
        LH.SetResult(false, string.format(L("没换成：在 %s 的队里等了 %d 秒，仍在原层（%s）。可退队再试。", "No move: in %s's group %ds, still on %s. Leave the group to retry."),
            helperOf(p), math.floor(now() - p.joinedAt), LY.LayerName(m, z)))
        return
    end
    if final then
        if LY.InCombat() then p.waitRegen = true; return LY.Log("确认窗到了但在战斗中：脱战后读层再判") end
        LH.pending = nil
        giveUp(LH.ctx or p)
    end
end
LY.OnEvent("PLAYER_REGEN_ENABLED", function()
    local q, p, c = LH.leaveQ, LH.pending, LH.ctx
    if q then doLeave(nil, q ~= true and q or nil) end
    local w = p and p.joinedAt and p or c and c.waitRegen and c
    if not (w and C_Timer and C_Timer.After) then return end
    C_Timer.After(2, function() pcall(LY.ReadAll); if p and LH.pending == p then pcall(LH.CheckJoined, p) end end)
    if w.waitRegen then C_Timer.After(8, function()
        if not w.waitRegen then return end
        if w == LH.pending then LH.CheckJoined(w, true) elseif w == LH.ctx and not LH.pending then giveUp(w) end
    end) end
end)

function LH.NudgeRead(p)
    if LH.pending ~= p or not p.joinedAt then return false end
    local ls = LY.lastSeen
    if ls and ls.m == p.m and (ls.at or 0) > p.joinedAt + 3 then return false end
    local text = string.format(L("已进 %s 的队：先别退队，鼠标指一下附近任意 NPC / 怪，插件亲眼读到新层才算换成", "Joined %s's group - stay, and mouse over any NPC so the addon can read your layer"), helperOf(p))
    LY.Flash(text, 1, 0.82, 0.2)
    ns.Print(text)
    if PlaySound then pcall(PlaySound, 8959) end
    p.nudged = (p.nudged or 0) + 1
    return true
end

function LH.Probe(p)
    if LH.pending ~= p or not p.joinedAt then return false end
    pcall(LY.ReadAll)
    if LH.pending == p then pcall(LH.CheckJoined, p) end
    return LH.pending ~= p
end
LY.OnTick(function()
    local p, c = LH.pending, LH.ctx
    if p and p.joinedAt then pcall(LY.ReadAll); return LH.CheckJoined(p) end
    if c and c.joinedAt and c.res ~= "o" and c.res ~= "b" then
        if now() - c.joinedAt < LH.CONFIRM + 5 then pcall(LY.ReadAll) end
        local m, z = LY.Mine(); late(nil, z, m)
    end
end)
function LH.AlreadyMoved(tz, pick)
    local p, c = LH.pending, LH.ctx
    if not p and c and c.uAt and now() - c.uAt < REREAD then
        pcall(LY.ReadAll)
        local m0, z0 = LY.Mine()
        if c.res == "o" or late(nil, z0, m0, true) then return "already" end
        return "confirming", L("刚退队，先重读层：指一下附近 NPC / 怪（几秒后可再求）", "Re-reading layer - mouse over an NPC")
    end
    if p and p.joinedAt and now() - p.joinedAt < LH.JOIN_WIN then
        p.ask = true
        LH.Probe(p)
        if LH.pending == p then
            return "confirming", string.format(L("已在 %s 的队里，正在确认换没换层（插件在读目标 / 姓名板 / 队友的目标），别重复求助；鼠标指一下附近任意 NPC / 怪能马上出结果",
                "Already in %s's group - confirming your layer; mouse over any NPC for an instant result"), helperOf(p))
        end
    end
    local m, z = LY.Mine()
    local where = z and L("你现在在 ", "you're on ") .. LY.LayerName(m, z)
    if pick then
        if tz and tz == z then return "here", L("你已经在这层：", "Already on this layer: ") .. where end
        return nil
    end
    if z and IsInGroup and IsInGroup() then
        for name, r in pairs(LH.recent) do
            if now() - (r.t or 0) <= LH.RECENT_WIN and LY.InMyGroup and LY.InMyGroup(name) then
                local pe = LH.PeerByName(name)
                local lz = pe and pe.m and pe.z and ((pe.m == m) and pe.z or LY.XOnMap(pe.m, pe.z, m))
                if (lz and lz == z and z ~= r.from) or (r.ok and r.m == m and r.z == z) then
                    return "already", string.format(L("已经换过来了：你在 %s 的队里，%s", "Already moved: in %s's group, %s"),
                        (tostring(name):gsub("%-.*$", "")), where)
                end
            end
        end
    end
    return nil
end

function LH.MarkRecent(p)
    local who = p.leader or p.helper
    if type(who) ~= "string" or ns.Secret(who) then return end
    local s = who:gsub("%-.*$", "")
    local r, key = LH.RecentHelper(s)
    local pe = LH.PeerByName(s)
    local z = pe and pe.m == p.m and pe.z or p.z
    if r then LH.recent[key] = nil end
    LH.recent[s] = { t = now(), m = p.m, z = z, from = p.from }
end

LY.OnEvent("GROUP_ROSTER_UPDATE", function()
    local p, c = LH.pending, LH.ctx
    local inG = IsInGroup and IsInGroup()
    if not inG then LH.leaveQ = nil end
    if inG and c and not c.joinedAt and now() - c.t < LH.JOIN_WIN then
        local ld, hit = leaderName(), p
        if not hit then for nm in pairs(c.a) do hit = hit or sameName(nm, ld) end end
        if hit then
            c.joinedAt, c.leader = now(), ld or p.helper
            addMates(c)
            LY.Stat("i")
            if not p and C_Timer and C_Timer.After then
                for _, d in ipairs(LH.PROBE_AT) do C_Timer.After(d, function()
                    if LH.ctx == c and not LH.pending and c.res ~= "o" then pcall(LY.ReadAll); local m, z = LY.Mine(); late(nil, z, m) end
                end) end
                C_Timer.After(LH.CONFIRM, function() if LH.ctx == c and not LH.pending then giveUp(c) end end)
            end
        end
    end
    if not p then return end
    if p.joinedAt then
        if inG and not p.leader then p.leader = leaderName(); if c and not c.leader then c.leader = p.leader end end
        if inG then addMates(p); addMates(c) end
        if not inG and not p.leftAt then p.leftAt = now(); LH.Probe(p, true); LY.dirty = true end
        return
    end
    if not inG then return end
    p.joinedAt = now()
    local ld = leaderName()
    p.leader = (p.helper and sameName(p.helper, ld)) and p.helper or ld or p.helper
    addMates(p)
    LH.MarkRecent(p)
    LY.dirty = true
    if C_Timer and C_Timer.After then
        for _, d in ipairs(LH.PROBE_AT) do C_Timer.After(d, function() LH.Probe(p) end) end
        for _, d in ipairs({ 4, 9 }) do C_Timer.After(d, function() LH.NudgeRead(p) end) end
        C_Timer.After(LH.CONFIRM, function() LH.CheckJoined(p, true) end)
    end
end)

-- ---------- 帮手侧 ----------
-- 未答复的邀请预留一个位置。刚进队的玩家只算一次，离队后立即释放。
-- 只有自己带队且队友全是本轮拉来的求助者，才允许组队后继续自动拉人。
function LH.InviteRoom()
    local grouped = IsInGroup and IsInGroup()
    local raid = grouped and IsInRaid and IsInRaid()
    local size = grouped and (GetNumGroupMembers and GetNumGroupMembers() or 0) or 1
    local reserved, joined, t = 0, 0, now()
    for name, inv in pairs(LY.invited) do
        if t - inv.t >= LH.ACCEPT_WIN then
            LY.invited[name] = nil
        elseif grouped and LY.InMyGroup(name) then
            inv.joined = true
            if inv.hop then joined = joined + 1 end
        elseif inv.joined then
            LY.invited[name] = nil
        else
            reserved = reserved + 1
        end
    end
    if raid or size < 1 then return 1, false end -- 保留已有的手动单人邀请
    local free = math.max(0, 5 - size - reserved)
    local own = not grouped or (size > 1 and joined == size - 1 and UnitIsGroupLeader and UnitIsGroupLeader("player"))
    return free, own and free > 0
end
LY.OnEvent("GROUP_ROSTER_UPDATE", LH.InviteRoom)

function LH.SetHelper(on)
    local d = LY.DB()
    d.helper = on and true or false
    if not on then
        LH.autoAll = nil
        if d.autoHelp then LY.SetAuto("autoHelp", false) end
        LH.popups = {}
        LH.HidePopup()
    end
    LY.Beat(true)
    LY.dirty = true
    ns.LayerOrb.Update(true)
end

function LH.CanHelp(any)
    if not LY.DB().on or not LY.DB().helper or LY.InInstance() or LY.InCombat() or queued() then return false end
    if not any and not LY.Confirmed() then return false end
    local t, n = now(), 0
    for i = #LH.helped, 1, -1 do
        if t - LH.helped[i] > LH.HELP_WIN then table.remove(LH.helped, i) else n = n + 1 end
    end
    return n < LH.HELP_MAX
end

function LH.AutoInvite(n)
    local p = LH.popups[n]
    if not p then return false end
    local _, auto = LH.InviteRoom()
    if not auto or not LH.CanHelp(p.any) then LH.popups[n] = nil; return false end
    if now() - (p.t or 0) > LY.ASK_FRESH then LH.popups[n] = nil; return false end
    if LY.DB().autoHelp ~= true and not LH.autoAll then return LH.AskHelp(n) end
    local ok = LH.HelpInvite(n)
    if ok then
        LY.Stat("a")
        ns.Print(string.format(L("%s 想换到你这层，已自动邀请（可在 /giwm 关闭）", "%s asked for a layer invite. Invited automatically."), p.from))
    end
    return ok
end
function LH.AskHelp(n)
    local p = LH.popups[n]
    if not p then return false end
    local function fallback()
        local q = LH.popups[n]
        if q and now() - (q.t or 0) <= LY.ASK_FRESH then LH.ShowPopup(n) end
    end
    if ns.QuietToday and ns.QuietToday() then return LH.ShowPopup(n) end
    local r = LY.AskOnce("autoHelp", {
        text = string.format(L("%s 想换到你这层。以后单人时，自动邀请同批求助的公会和同图玩家吗？最多 4 人。", "%s wants to join your layer. When solo, automatically invite up to 4 players who request help through your guild or map channel?"), tostring(p.from)),
        yes = L("以后都直接拉", "Always invite"), no = L("每次问我", "Ask me each time"),
        onYes = function() LH.AutoInvite(n) end,
        onNo = fallback, onClose = fallback,
    })
    if r ~= "shown" then fallback() end
    return false
end

LY.handlers.R = function(t, s, via, sender)
    if not LY.DB().helper then return end
    if via ~= "pub" and via ~= "guild" and via ~= "whisper" then return end
    if via == "whisper" and not LY.DB().pub and ns.LayerGuild.ranks[s] == nil then
        local peer = LH.PeerByName(s)
        if not peer or now() - (peer.via.guild or -1e9) > LY.EXPIRE then return end
    end
    if t.to and not (LY.IsMe and LY.IsMe(t.to)) and t.to ~= me() then return end
    local any = t.any == "1" and t.to ~= nil
    local m, z = LY.Mine()
    if any then
        if not t.n then return end
    elseif tonumber(t.m) ~= m or not t.n or not z then return
    elseif t.z then
        if tonumber(t.z) ~= z then return end
    elseif not t.f or tonumber(t.f) == z then
        return
    end
    if t.to == nil then
        local my = me()
        if type(t.x) == "string" then
            for nm in t.x:gmatch("[^,]+") do
                if (LY.IsMe and LY.IsMe(nm)) or (type(my) == "string" and not ns.Secret(my) and sameName(my, nm)) then
                    LY.Log("收到群发求助 from=" .. tostring(s) .. "：我刚拉过他，这次让给别人")
                    return
                end
            end
        end
        if type(t.xz) == "string" and z then
            for zz in t.xz:gmatch("%d+") do
                if tonumber(zz) == z then LY.Log("收到群发求助 from=" .. tostring(s) .. "：他刚从我这层的人那里换过，这次让给别的层"); return end
            end
        end
    end
    if LH.seenReq[t.n] then return end
    LH.seenReq[t.n] = now()
    for k, at in pairs(LH.seenReq) do if now() - at > 600 then LH.seenReq[k] = nil end end
    local free, auto = LH.InviteRoom()
    if free == 0 or LY.invited[s] or LY.InMyGroup(s) then return end
    if t.to ~= nil then
        if now() - (LH.askedBy[s] or -1e9) < LH.REASK then return end
        LH.askedBy[s] = now()
    end
    local ah = LY.DB().autoHelp
    local grouped = IsInGroup and IsInGroup()
    if t.to == nil and (grouped and not (auto and (LH.autoAll or ah)) or queued()) then
        LY.Log("收到群发求助 from=" .. tostring(s) .. "：普通队伍或排队中，不打扰")
        return
    end
    local c, p = LH.ctx, LH.pending
    if (p and (p.joinedAt or now() - p.t < 60)) or (IsInGroup and IsInGroup() and c and c.joinedAt and now() - c.joinedAt < LH.JOIN_WIN) then LY.Log("收到求助 from=" .. tostring(s) .. "：我自己在换层，不帮"); return end
    local can = LH.CanHelp(any)
    local LG = ns.LayerGuild
    local ng = via ~= "guild" and not (LG and LG.ranks and LG.ranks[s] ~= nil) or nil
    local asked = t.to ~= nil and LY.DB().on and not LY.InInstance() and not LY.InCombat() and not ng
    if not can and not asked then return end
    if not can then
        local tn, nPop = now(), 0
        for i = #LH.popped, 1, -1 do if tn - LH.popped[i] > LH.POP_WIN then table.remove(LH.popped, i) else nPop = nPop + 1 end end
        if nPop >= LH.POP_MAX then return end
        LH.popped[#LH.popped + 1] = tn
    end
    LY.Log("收到求助 from=" .. tostring(s) .. " via=" .. tostring(via) .. (t.to and " 点名我" or "") .. (any and " 别图" or "") .. " 能帮=" .. tostring(can))
    local delay = math.random() * 1.5
    local fn = (can and auto and (LH.autoAll or ah or not grouped and ah == nil and not ng)) and LH.AutoInvite or LH.ShowPopup
    if fn == LH.ShowPopup then delay = LH.POP_DELAY + delay end
    LH.popups[t.n] = { from = s, full = sender, q = tonumber(t.q), t = now() + delay, any = any, ng = ng, hn = tonumber(t.hn), hop = true }
    if C_Timer and C_Timer.After then C_Timer.After(delay, function() fn(t.n) end) else fn(t.n) end
end
LY.handlers.C = function(t, s, via)
    if (via ~= "pub" and via ~= "guild" and via ~= "whisper") or not t.n then return end
    if LH.popups[t.n] and t.h ~= me() then
        LH.popups[t.n] = nil
        if not LH.ClaimedPopup(t.n, s or t.h) then LH.HidePopup(t.n) end
    end
    local p = LH.pending
    if p and not p.joinedAt and not p.claimed and (p.n == t.n or p.rbNonce == t.n) then
        p.claimed = s or t.h
        p.helper = p.inviter or p.claimed or p.helper
    end
    local c = LH.ctx
    if c and c.n[t.n] and (s or t.h) then c.a[s or t.h] = c.n[t.n] end
end
LY.handlers.D = function(t, s)
    local who
    for k in ((t.n or "") .. "," .. (t.ns or "")):gmatch("[^,]+") do
        if LH.popups[k] then LH.popups[k] = nil; LH.HidePopup(k) end
        if LH.myInvites and LH.myInvites[k] then
            who = LH.myInvites[k]
            LH.myInvites[k] = nil
            local inv = LY.invited[who]
            if inv and inv.n == k and not LY.InMyGroup(who) then LY.invited[who] = nil end
        end
    end
    if s then
        for k, q in pairs(LH.popups) do
            if q.from and sameName(q.from, s) then LH.popups[k] = nil; LH.HidePopup(k) end
        end
    end
    if t.ok ~= "1" and s and t.h and (LY.IsMe(t.h) or sameName(t.h, me())) then LH.askedBy[s] = now() - LH.REASK + UNDO_CD end
    if not who then return end
    if t.h and not LY.IsMe(t.h) and not sameName(t.h, me()) then
        return ns.Print(string.format(L("%s 已经被 %s 拉过去了，你的邀请不用管（对方会拒绝）", "%s was already pulled by %s - ignore your invite"), who, (t.h:gsub("%-.*$", ""))))
    end
    local ok1 = t.ok == "1"
    if ok1 then
        LY.DB().helpCount = LY.DB().helpCount + 1
        LH.HelpWeek(true)
        LY.Stat("k")
        LY.Flash(string.format(L("%s 已换到你这层", "%s is now on your layer"), who))
    end
    local ok, changed = pcall(LY.ReadAll)
    if not (ok and changed) then LY.Beat(true) end
end

function LH.HelpInvite(n)
    local p = LH.popups[n]
    if not p then return false end
    local free, auto = LH.InviteRoom()
    if free == 0 then return false end
    LH.popups[n] = nil
    if LY.invited[p.from] or LY.InMyGroup(p.from) then LH.HidePopup(n); return false end
    if LH.pending and LH.pending.hop and now() - LH.pending.t < LH.JOIN_WIN and not LH.pending.joinedAt then
        LY.Log("跳过邀请 " .. tostring(p.from) .. "：我自己正在等别人拉")
        LH.HidePopup(n)
        return false
    end
    local ok = LY.Invite(p.full or p.from)
    if ok then
        LH.helped[#LH.helped + 1] = now()
        LH.helpLog[#LH.helpLog + 1] = now()
        local who = tostring(p.from or "?"):gsub("%-.*$", "")
        LY.invited[who] = { t = now(), n = n, hop = auto and p.hop }
        -- 同一个人可能换了请求号再求助，不能等预留位置到期后又显示旧请求。
        for k, q in pairs(LH.popups) do
            if q.from == p.from then LH.popups[k] = nil; LH.HidePopup(k) end
        end
        LH.myInvites = LH.myInvites or {}
        LH.myInvites[n] = who
        LY.Flash(string.format(L("正在把 %s 拉到你这层…", "Pulling %s to your layer..."), who))
        local c = LY.Encode("C", { n = n, h = me() })
        local to = "WHISPER:" .. (p.full or p.from)
        if not LY._rawSend(to, c) then LY.Queue(to, c, true) end
        if IsInGuild and IsInGuild() then LY.Queue("GUILD", c) end
        LY.Queue("PUB", c)
    end
    LH.HidePopup(n)
    return ok
end

-- 小球和弹窗共用同一批候选。优先保留当前弹窗的玩家，再按互助优先级和到达时间选人。
local pop
function LH.InviteList()
    local list, t = {}, now()
    if not next(LH.popups) then return list end
    local free = LH.InviteRoom()
    if free == 0 then return list end
    local selected = pop and pop:IsShown() and pop.n
    for n, p in pairs(LH.popups) do
        if t - p.t >= LH.POP_LIVE then
            LH.popups[n] = nil
        elseif p.t <= t and not LY.invited[p.from] and not LY.InMyGroup(p.from) then
            list[#list+1] = n
        end
    end
    table.sort(list, function(a, b)
        if a == selected or b == selected then return a == selected and a ~= b end
        local pa, pb = LH.popups[a], LH.popups[b]
        local left, right = pa.pr or pa.hn or 0, pb.pr or pb.hn or 0
        if left ~= right then return left > right end
        if pa.t ~= pb.t then return pa.t < pb.t end
        return a < b
    end)
    local batch, seen = {}, {}
    for _, n in ipairs(list) do
        local name = LH.popups[n].from
        if not seen[name] then
            seen[name] = true
            batch[#batch+1] = n
            if #batch >= free then break end
        end
    end
    return batch
end

function LH.InviteBatch(batch)
    local sent, free = 0, LH.InviteRoom()
    for _, n in ipairs(batch or LH.InviteList()) do
        if sent >= free then break end
        local p = LH.popups[n]
        if p and now() - p.t < LH.POP_LIVE and LH.HelpInvite(n) then
            LY.Stat("c")
            sent = sent + 1
        end
    end
    return sent > 0
end

function LH.PopOn() return not (ns.db and type(ns.db.layer) == "table" and ns.db.layer.hopPop == false) end
function LH.SetPop(v)
    if v then LY.DB().hopPop = nil else LY.DB().hopPop = false end
    if not v and pop then pop:Hide() end
end
function LH.Never()
    if pop and pop.n then LH.popups[pop.n] = nil end
    LH.SetPop(false)
    ns.Print(L("换层求助弹框已关闭，可在 /giwm 设置中恢复。", "Layer prompts hidden. Restore them in /giwm."))
end
function LH.ShowPopup(n)
    local p = LH.popups[n]
    if not p or not LY.DB().on or LY.InInstance() or LY.InCombat() then return end
    if not LH.PopOn() then LH.popups[n] = nil; return end
    if ns.QuietToday and ns.QuietToday() then LH.popups[n] = nil; return end
    local cur = pop and pop:IsShown() and pop.n and pop.n ~= n and LH.popups[pop.n]
    if cur and (cur.pr or cur.hn or 0) > (p.pr or p.hn or 0) then return end
    if not pop then
        pop = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        pop:SetSize(530, 34); pop:SetPoint("TOP", UIParent, "TOP", 0, -120); pop:SetFrameStrata("HIGH")
        if pop.SetBackdrop then
            pop:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            pop:SetBackdropColor(0.04, 0.06, 0.1, 0.92); pop:SetBackdropBorderColor(0.4, 0.7, 1, 0.9)
        end
        pop.text = pop:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        pop.text:SetPoint("LEFT", 8, 0); pop.text:SetJustifyH("LEFT")
        pop.mute = ns.Button(pop, L("今天不弹", "Not today"), 96, 22, function() if ns.QuietToday then ns.QuietToday(true) end; if pop.n then LH.popups[pop.n] = nil end; pop:Hide() end)
        pop.mute:SetPoint("RIGHT", -4, 0)
        pop.never = ns.Button(pop, L("不再弹", "Never"), 60, 22, function() LH.Never() end)
        pop.never:SetPoint("RIGHT", -4, 0)
        pop.mute:ClearAllPoints(); pop.mute:SetPoint("RIGHT", pop.never, "LEFT", -4, 0)
        pop.no = ns.Button(pop, L("忽略", "Ignore"), 50, 22, function() if pop.n then LH.popups[pop.n] = nil end; pop:Hide() end)
        pop.no:SetPoint("RIGHT", pop.mute, "LEFT", -4, 0)
        pop.yes = ns.Button(pop, L("邀请", "Invite"), 56, 22, function() if pop.n and LH.HelpInvite(pop.n) then LY.Stat("c") end end)
        pop.yes:SetPoint("RIGHT", pop.no, "LEFT", -4, 0)
        pop.all = ns.Button(pop, L("这次登录全自动", "Auto this session"), 104, 22, function() LH.autoAll = true; ns.Print(L("这次登录单人时自动邀请同批求助者（重登恢复）", "Auto-invite batches when solo this session")); if pop.n then LH.InviteBatch() end; pop:Hide() end)
        pop.all:SetPoint("RIGHT", pop.yes, "LEFT", -4, 0)
        pop.batch = ns.Button(pop, "", 100, 22, function() return LH.InviteBatch(pop.ids) end)
        pop.batch:SetPoint("RIGHT", pop.all, "LEFT", -4, 0)
        pop.batch:SetScript("OnEnter", function(self)
            local names = {}
            for _, id in ipairs(pop.ids) do
                local q = LH.popups[id]
                if q then names[#names+1] = q.from end
            end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(table.concat(names, L("、", ", ")))
            GameTooltip:Show()
        end)
        pop.batch:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    pop.n = n
    pop.yes:Show(); pop.no:Show(); pop.mute:Show(); pop.never:Show(); pop.all:Show()
    local qn = p.q and C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(p.q)
    local base = ns.EnSafe(string.format(L("%s 想换到你这层%s", "%s wants to switch to your layer%s"), p.from .. (p.ng and L("（非本公会）", " (not in your guild)") or ""),
        (type(qn) == "string" and not ns.Secret(qn)) and ("（在做【" .. qn .. "】）") or ""))
        .. (p.hn and ("|cff88ccff" .. string.format(L(" · 他帮过别人 %d 次", " - helped others %d"), math.min(999, p.hn)) .. "|r") or "")
    local untilT = now() + LH.POP_LIVE
    local function paint()
        local left = math.max(0, math.ceil(untilT - now()))
        pop.text:SetText(base .. "  |cff888888" .. string.format(L("（还剩 %d 秒）", "(%ds left)"), left) .. "|r")
        pop.ids = LH.InviteList()
        local count = #pop.ids
        pop.batch:SetShown(count > 1)
        if count > 1 then pop.batch:SetText(string.format(L("一起邀请 %d 人", "Invite %d"), count)) end
        pop:SetWidth(math.max(640, (tonumber(pop.text:GetStringWidth()) or 0) + (count > 1 and 514 or 410)))
    end
    paint()
    pop.untilT, pop.tick = untilT, 0
    pop:SetScript("OnUpdate", function(self, el)
        self.tick = (self.tick or 0) + (el or 0)
        if self.tick < 1 then return end
        self.tick = 0
        if pop.n ~= n then return end
        paint()
    end)
    pop:Show()
    LY.Stat("p")
    local my = n
    if C_Timer and C_Timer.After then C_Timer.After(LH.POP_LIVE, function() if pop.n == my then pop:Hide(); LH.popups[my] = nil end end) end
end
function LH.HidePopup(n)
    if pop and (not n or pop.n == n) then pop:Hide() end
end
function LH.ClaimedPopup(n, by)
    if not (pop and pop:IsShown() and pop.n == n) then return false end
    local who = tostring(by or "?"):gsub("%-.*$", "")
    pop:SetScript("OnUpdate", nil)
    pop.yes:Hide(); pop.no:Hide(); pop.mute:Hide(); pop.never:Hide(); pop.all:Hide(); pop.batch:Hide()
    pop.text:SetText("|cff88ff88" .. string.format(L("%s 已经在拉他了，不用你邀请", "%s is already pulling them - nothing to do"), ns.EnSafe(who)) .. "|r")
    pop.n = nil
    if C_Timer and C_Timer.After then C_Timer.After(LH.CLAIMED_LINGER, function() if pop.n == nil then pop:Hide() end end) end
    return true
end
LH._pop = function() return pop end
