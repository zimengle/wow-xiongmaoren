-- giweimian · 同图玩家、分层列表与换层推荐（基于 GearInsight Forever 1.11.1）
local _, ns = ...
local LY, LH = ns.Layer, ns.LayerHop
local LP = {}
ns.LayerPub = LP
local L = ns.L
local function now() return (GetTime and GetTime()) or 0 end

LP.FOLD_LAYERS = 3
LP.FOLD_NAMES = 6
LP.OPEN_NAMES = 30
LP.MAX_CARDS = 10
local CARD_W = 596
local function hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
local BD = { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }
local function btn(parent, text, w, h, onClick)
    return ns.Button(parent, text, w, h, onClick)
end
local function short(n) return (tostring(n or "?"):gsub("%-.*$", "")) end
function LP.LeftText(sec)
    sec = math.max(1, math.ceil(sec or 0))
    if sec < 60 then return string.format(L("%d 秒", "%ds"), sec) end
    local m = math.ceil(sec / 60)
    if m < 60 then return string.format(L("%d 分钟", "%dm"), m) end
    local h, r = math.floor(m / 60), m % 60
    return r == 0 and string.format(L("%d 小时", "%dh"), h) or string.format(L("%d 小时 %d 分", "%dh %dm"), h, r)
end
function LP.ListLeft(list)
    local best
    for _, pe in ipairs(list or {}) do
        local l = LH.AskLeft and LH.AskLeft(pe.name) or 0
        if l <= 0 then return 0 end
        best = best and math.min(best, l) or l
    end
    return best or 0
end
local function lockText(left) return string.format(L("%s后可再请", "again in %s"), LP.LeftText(left)) end
local function msg(ok, why, sent, detail)
    local text = type(detail) == "string" and detail or (ok and sent) or nil
    if not text then
        text = why == "cooldown" and (L("刚求助过", "Just asked") .. string.format(L("，%s后再试", " - again in %s"), LP.LeftText(LH.CooldownLeft())))
            or why == "nobody" and L("这层没有能请的人（都和你同层、刚换走了或没开帮忙）", "Nobody to ask right now")
            or why == "exhausted" and L("这层开了帮忙的人这一轮都请过了，等他们邀请，或换别的层", "Everyone helping on this layer was asked - wait, or try another layer")
            or LP.WHY[why] or tostring(why)
    end
    if LY.Dup and LY.Dup(text) then return end
    ns.Print(text)
    LY.Flash(text, 1, ok and 0.82 or 0.45, ok and 0.2 or 0.35, true)
end
LP.Msg = msg
LP.WHY = {
    off = L("位面识别关着", "Layer detection is off"),
    instance = L("副本里不能换层", "Not in instances"),
    afterinst = L("刚出副本，10 分钟内先别换层", "Just left an instance - wait 10 min"),
    combat = L("战斗中不能发起", "Not in combat"),
    ingroup = L("你在队伍里：先退队才能被别人拉过去", "You're in a group - leave it first"),
    nolayer = L("还没认出你自己在哪层：鼠标指一下附近任意一只 NPC / 怪（不知道你原来在哪层，就没法确认换没换过去）", "Your layer is unknown - mouse over any nearby NPC first"),
    pending = L("已经在等别人邀请你了", "Already waiting for an invite"),
    confirming = L("已进帮手的队，正在确认换没换层", "In the helper's group - confirming your layer"),
    same = L("他和你在同一层", "Same layer as you"),
    gone = L("这次求助已经结束", "That request is over"),
}

local function isGuild(pe, t)
    local g = pe.via and pe.via.guild
    return g ~= nil and t - g <= LY.EXPIRE
end
local function active(pe) return math.max(pe.seen or 0, pe.zAt or 0) end
function LP.Pick(list, skip)
    local best
    for _, pe in ipairs(list or {}) do
        if pe.hp and pe.name and not (skip and skip[pe.name]) and LH.AskLeft(pe.name) == 0 then
            if not best or (best.ig and not pe.ig) or ((best.ig and true or false) == (pe.ig and true or false) and active(pe) > active(best)) then best = pe end
        end
    end
    return best and best.name or nil, best
end
LH._pick0 = LH._pick0 or LH.PickHelper
LH.PickHelper = function(list, skip)
    if type(list) == "table" and rawget(list, "byRecent") then return LP.Pick(list, skip) end
    return LH._pick0(list, skip)
end
local function helpersOf(list, out)
    out = out or {}
    for _, pe in ipairs(list or {}) do if pe.hp then out[#out + 1] = pe end end
    return out
end

LP.chan, LP.chanAt = LY.pubJoined, 0
LY.OnTick(function()
    local c = LY.pubJoined
    if c ~= LP.chan then LP.chan, LP.chanAt = c, now() end
end)

function LP.Countdown(p, why)
    local tick = false
    if p.hop and p.hop.SetText then
        local cd = why == "cooldown" and LH.CooldownLeft() or 0
        p.hop:SetText(L("我想换一层", "Switch layer") .. (cd > 0 and ("（" .. LP.LeftText(cd) .. "）") or ""))
        tick = cd > 0
    end
    for _, c in ipairs(rawget(p, "cards") or {}) do
        if c:IsShown() and c.go:IsShown() and #(c.farList or {}) == 0 then
            local left = LP.ListLeft(c.list)
            if left > 0 then
                if c.go.SetText then c.go:SetText(lockText(left)) end
                c.go:SetEnabled(false)
                tick = true
            end
        end
    end
    for _, row in ipairs(rawget(p, "oRows") or {}) do
        if row:IsShown() and row.list and not why then
            local left = LP.ListLeft(row.list)
            if left > 0 and not (row.b.GetText and row.b:GetText() == L("和你同层", "Same layer")) then
                if row.b.SetText then row.b:SetText(lockText(left)) end
                row.b:SetEnabled(false)
                tick = true
            end
        end
    end
    return tick
end

function LP.Collect(m)
    local groups, byZ, total, unkG = {}, {}, 0, nil
    m = m or (LY.MyMap and LY.MyMap())
    if not (LY and LH and m) then return groups, 0, 0 end
    local _, myZ = LY.Mine()
    local conf = LY.Confirmed()
    local t = now()
    local h = LH.lastHop
    local hop = h and h.ok and h.m == m and h.z == myZ and t - h.t <= LH.HOP_TRUST
    for _, pe in ipairs(LY.Peers("pub")) do
        local here = pe.m == m or (pe.m == nil and pe.via and (pe.via.pub or 0) >= (LP.chanAt or 0))
        if here and not isGuild(pe, t) and not pe.inst and not (LY.IsMe and LY.IsMe(pe.full or pe.name)) then
            pe.hopPending, pe.hopConflict = nil, nil
            local party = myZ and conf and LY.InMyGroup and LY.InMyGroup(pe.full or pe.name) and t - (LY.groupAt or LY.rosterAt or 0) > 20
                and not (LH.pending and LH.pending.joinedAt)
            pe.party = party or nil
            if not party and hop and pe.z and pe.z ~= myZ and LH.SameName(pe.name, h.who) then
                if pe.zAt and pe.zAt > h.t + 1 then pe.hopConflict = true else pe.hopPending = true; party = true end
            end
            local z = party and myZ or ((pe.m == m and pe.z and (pe.c or 0) >= 2) and pe.z or nil)
            if z then
                local g = byZ[z]
                if not g then g = { z = z, list = { byRecent = true }, mine = (conf and z == myZ) or nil }; byZ[z] = g; groups[#groups + 1] = g end
                g.list[#g.list + 1] = pe
            else
                unkG = unkG or { unk = true, list = { byRecent = true } }
                unkG.list[#unkG.list + 1] = pe
            end
            total = total + 1
        end
    end
    for _, g in ipairs(groups) do g.no = LY.LayerNo(m, g.z) or 99 end
    table.sort(groups, function(a, b)
        if (a.mine or false) ~= (b.mine or false) then return a.mine and true or false end
        if a.no ~= b.no then return a.no < b.no end
        return a.z < b.z
    end)
    if unkG then groups[#groups + 1] = unkG end
    return groups, total, unkG and #unkG.list or 0
end

function LP.PersonText(pe)
    local s = "|cffe6e6e6" .. tostring(pe.name) .. "|r" .. (pe.lv and ("|cff999999 " .. pe.lv .. "|r") or "")
    s = s .. (pe.hp and ("|cff33ff66 " .. L("可帮忙", "helps") .. "|r") or ("|cff777777 " .. L("没开帮忙", "not helping") .. "|r"))
    if pe.party then s = s .. "|cff66ccff " .. L("同队", "party") .. "|r" end
    if pe.ig and not pe.party then s = s .. "|cff999999 " .. L("在队伍里", "grouped") .. "|r" end
    local at = pe.zAt or pe.seen
    local age = at and (now() - at) or 0
    if age < LY.STALE and not pe.hopPending then
        s = s .. "|cff888888 · " .. (age < 60 and L("刚刚", "just now") or string.format(L("%d 分钟前", "%dm ago"), math.floor(age / 60))) .. "|r"
    end
    return s .. (LY.PeerNote and LY.PeerNote(pe) or "")
end

function LP.MyChain(key)
    local p = LH.pending
    local ch = rawget(LP, "ch")
    if not (p and ch and p.chain == ch and LP.chKey == key) or p.joinedAt then return nil end
    if now() - (p.t or 0) >= LH.ACCEPT_WIN then return nil end
    return ch
end
function LP.Next(ch, list, far)
    local p0 = LH.pending
    if not (p0 and p0.chain == ch) or p0.joinedAt then return nil, "gone" end
    if list then ch.list = list end
    if far then ch.far = far end
    local last = p0.helper
    for _ = 1, 40 do
        local who, any = LP.Pick(ch.list, ch.tried), false
        if not who then who = LP.Pick(ch.far, ch.tried); any = true end
        if not who then return nil, "exhausted" end
        ch.tried[who] = true
        if LH.AskLeft(who) <= 0 then
            local saved = LH.lastReq
            LH.lastReq, LH.pending = -1e9, nil
            local ok, why
            if any then ok, why = LH.RequestAny(who) else ok, why = LH.RequestFrom(who) end
            if ok then
                ch.n = ch.n + 1
                ch.asked = ch.asked or {}; ch.asked[who] = true
                LH.pending.chain = ch
                LY.Log("换下一个：" .. tostring(last) .. " → 请 " .. tostring(who))
                return who, nil, last
            end
            LH.lastReq, LH.pending = saved, p0
            if why ~= "same" then return nil, why end
        end
    end
    return nil, "exhausted"
end

function LP.CardState(c, why)
    local all = helpersOf(c.far, helpersOf(c.list))
    local unk = c.key == "unk"
    local ch = LP.MyChain(c.key)
    local go = L("过去", "Go")
    if ch then
        local nx = LP.Pick(c.list, ch.tried) or LP.Pick(c.far, ch.tried)
        local whoWait = LH.pending.helper and short(LH.pending.helper) or L("该层帮手", "helpers on this layer")
        local wait = string.format(L("正在等 %s 邀请你（还剩 %d 秒）", "Waiting for %s (%ds)"), whoWait,
            math.max(0, math.ceil(LH.ACCEPT_WIN - (now() - LH.pending.t))))
        if nx then
            return true, L("换一个人", "Next"), wait .. "\n" .. string.format(L("再点一次 = 马上改请 %s（收到谁的邀请点「接受」都行）", "Click again to ask %s instead"), short(nx)), true
        end
        return false, L("等他邀请", "Waiting"), wait .. "\n" .. L("这层开了帮忙的人这一轮都请过了", "Everyone helping here was asked"), true
    end
    if #all == 0 then
        return false, go, string.format(L("这层的 %d 人都没开帮忙，没法请：要对方在位面页勾上「我愿意帮…换层」（看的是他自己在频道里报的标记）",
            "Nobody here is helping - they need to tick \"Help ... switch layers\" on their Layers page"), #(c.list or {}) + #(c.far or {})), false
    end
    if why then
        local w = LP.WHY[why] or tostring(why)
        if why == "cooldown" then w = L("刚求助过", "Just asked") .. string.format(L("，%s后再试", " - again in %s"), LP.LeftText(LH.CooldownLeft())) end
        return false, go, w, why == "cooldown"
    end
    local left = LP.ListLeft(all)
    if left > 0 then return false, lockText(left), L("这层帮手都刚请过或刚拉过你。GearInsight 会忽略两小时内的重复点名。", "Everyone helping here was just asked. GearInsight ignores repeat whispers for two hours."), true end
    local who, pe = LP.Pick(c.list)
    if not who then who, pe = LP.Pick(c.far) end
    local ago = pe and math.max(0, math.floor(now() - active(pe))) or 0
    local tip = string.format(L("会请 %s（%s前活跃；开了帮忙的 %d 人里没在队伍里、最近活跃的先）", "Asks %s (active %s ago; helpers not in a group and most recently active first)"),
        short(who), LP.LeftText(ago), #all)
        .. "\n" .. L("只发插件消息。对方可以手动邀请，也可以开启自动邀请。", "Addon message only. The helper can invite manually or automatically.")
        .. "\n" .. string.format(L("%d 秒没邀请自动换下一位；等的时候再点一次可以马上换人", "Auto-asks the next one after %d sec; click again to switch now"), LH.ACCEPT_WIN)
    if unk then tip = tip .. "\n" .. L("层未知：进他的队就到他那层，但事先不知道是第几层（他本来和你同层的话，进队后会提示）", "Layer unknown: joining moves you to his layer, whichever it is") end
    return true, go, tip, false
end

local function mkCard(p)
    local c = CreateFrame("Frame", nil, p.body, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetSize(CARD_W, 52)
    if c.SetBackdrop then pcall(c.SetBackdrop, c, BD) end
    c.bar = c:CreateTexture(nil, "ARTWORK"); c.bar:SetPoint("TOPLEFT", 1, -1); c.bar:SetPoint("BOTTOMLEFT", 1, 1); c.bar:SetWidth(4)
    c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormal"); c.title:SetPoint("TOPLEFT", 14, -8); c.title:SetJustifyH("LEFT")
    c.code = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); c.code:SetPoint("LEFT", c.title, "RIGHT", 8, 0)
    c.tag = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); c.tag:SetPoint("LEFT", c.code, "RIGHT", 10, 0)
    c.names = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.names:SetPoint("TOPLEFT", 14, -28)
    c.names:SetWidth(CARD_W - 130); c.names:SetJustifyH("LEFT")
    if c.names.SetWordWrap then c.names:SetWordWrap(true) end
    c.go = btn(c, L("过去", "Go"), 96, 24, function()
        local ch = LP.MyChain(c.key)
        if ch then
            local who, why, last = LP.Next(ch, c.list, c.far)
            msg(who ~= nil, why, string.format(L("已改请 %s 拉你（%s 那边的框还在，谁先邀请都接）", "Now asking %s (%s may still invite - either works)"), short(who), short(last)))
        else
            if not (LP.Pick(c.list) or LP.Pick(c.far)) then return end
            local who, why, detail = LH.AskChain(c.list, c.far, tonumber(c.key))
            if who and LH.pending and LH.pending.chain then LP.ch, LP.chKey = LH.pending.chain, c.key end
            msg(who ~= nil, why, string.format(L("已请 %s 拉你：收到邀请后请手动点「接受」进队；%d 秒没邀请自动换人，再点一次马上换人", "Asked %s - click Accept when invited; auto-asks someone else after %d sec, click again to switch now"), short(who), LH.ACCEPT_WIN), detail)
        end
        if p.refreshNow then p.refreshNow() end
    end)
    c.go:SetPoint("RIGHT", -10, 0)
    if c.go.SetMotionScriptsWhileDisabled then pcall(c.go.SetMotionScriptsWhileDisabled, c.go, true) end
    c.go:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local _, _, tip = LP.CardState(c, LH.Blocked())
        GameTooltip:SetText(tip or "", 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    c.go:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c:Hide()
    return c
end

local function build(p)
    local b = p.body
    p.pBuilt = true
    LY.OnTick(function()
        if rawget(p, "pTick") and p:IsShown() and p.refreshView and not (LH.pending or LH.CooldownLeft() > 0) then p.refreshView() end
    end)
    p.pHd = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.pSub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); p.pSub:SetWidth(CARD_W); p.pSub:SetJustifyH("LEFT")
    p.pSub:SetText(L("不是本公会、也装了插件的玩家；只显示他们自己在频道里公开报的名字 / 等级 / 层 / 是否帮忙。点「过去」请这层开了帮忙的人拉你，收到邀请后需手动接受。列表每 5 秒更新一次",
        "Other addon users here (not your guild) - only what they broadcast themselves. \"Go\" asks a helper on that layer; click Accept when invited. Updates every 5s"))
    p.pOff = CreateFrame("Button", nil, b); p.pOff:SetSize(CARD_W, 18)
    p.pOff.t = p.pOff:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); p.pOff.t:SetPoint("LEFT", 2, 0); p.pOff.t:SetJustifyH("LEFT")
    p.pOff.t:SetText("|cffffcc00" .. L("公共频道已关（点这里打开）", "Public channel is off (click to turn on)") .. "|r")
    p.pOff:SetScript("OnClick", function() LY.SetPub(true); if p.refreshNow then p.refreshNow() end end)
    p.pEmpty = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); p.pEmpty:SetWidth(CARD_W); p.pEmpty:SetJustifyH("LEFT")
    if p.pEmpty.SetWordWrap then p.pEmpty:SetWordWrap(true) end
    p.pMore = btn(b, L("展开", "More"), 160, 22, function()
        p.pubOpen = not rawget(p, "pubOpen")
        if p.refreshNow then p.refreshNow() end
    end)
    p.pCards = {}
end

local function place(p, w, y, x) w:ClearAllPoints(); w:SetPoint("TOPLEFT", p.body, "TOPLEFT", x or 12, y); w:Show() end

function LP.EmptyText()
    local s = L("同图暂时没有其他玩家。双方需要使用 giweimian 或 GearInsight，并开启公共频道（/giwm pub on）。",
        "No other players here. Both players need giweimian or GearInsight and the public channel (/giwm pub on).")
    local LC = ns.LayerStats
    if LC and LC.Pub then s = s .. "\n" .. (LY.pubJoined == (LY.PubChannel and LY.PubChannel()) and "|cff999999" or "|cffffcc00") .. LC.Pub() .. "|r" end
    return s
end

function LP.Refresh(p, y, m, why)
    if not (LY and LH and p and p.body) then return y end
    if not rawget(p, "pBuilt") then build(p) end
    if not rawget(p, "lpCalm") then pcall(LP.Calm, p) end
    p.pTick = LP.Countdown(p, why)
    for _, c in ipairs(p.pCards) do c:Hide() end
    p.pOff:Hide(); p.pEmpty:Hide(); p.pMore:Hide(); p.pSub:Hide()
    local d = LY.DB()
    if not d.on then p.pHd:Hide(); return y end
    y = y - 8
    if not d.pub then
        p.pHd:SetText(L("同图其他玩家（公共频道）", "Other players here (public channel)"))
        place(p, p.pHd, y); y = y - 20
        place(p, p.pOff, y, 12); y = y - 22
        return y
    end
    m = m or (LY.MyMap and LY.MyMap())
    local groups, total = LP.Collect(m)
    p.pHd:SetText(ns.EnSafe(L("同图其他玩家（公共频道）", "Other players here (public channel)") .. string.format("  |cffcccccc%d %s|r", total, L("人", ""))))
    place(p, p.pHd, y); y = y - 18
    place(p, p.pSub, y, 14); y = y - math.max(12, tonumber(p.pSub:GetStringHeight()) or 12) - 6
    if total == 0 then
        p.pEmpty:SetText(LP.EmptyText())
        place(p, p.pEmpty, y, 14); y = y - math.max(14, tonumber(p.pEmpty:GetStringHeight()) or 14) - 6
        return y
    end
    local open = rawget(p, "pubOpen")
    local unkG = groups[#groups] and groups[#groups].unk and groups[#groups] or nil
    local nKnown = #groups - (unkG and 1 or 0)
    local nShow = open and math.min(nKnown, LP.MAX_CARDS) or math.min(nKnown, LP.FOLD_LAYERS)
    local show = {}
    for i = 1, nShow do show[i] = groups[i] end
    if unkG then show[#show + 1] = unkG end
    local perCard = open and LP.OPEN_NAMES or LP.FOLD_NAMES
    local folded = nKnown > LP.FOLD_LAYERS
    for i, g in ipairs(show) do
        local c = p.pCards[i]
        if not c then c = mkCard(p); p.pCards[i] = c end
        local col = LY.Color(g.z)
        if g.unk then
            c.title:SetText(string.format("%s%s|r  |cffcccccc%d %s|r", hex(col), L("层未知", "Layer unknown"), #g.list, L("人", "")))
            c.code:SetText("")
            c.tag:SetText("|cff999999" .. L("他们还没读到层码；进他的队就到他那层", "they haven't read a layer code; joining moves you to theirs") .. "|r")
        else
            c.title:SetText(string.format("%s%s|r  |cffcccccc%d %s|r", hex(col), LY.LayerName(m, g.z), #g.list, L("人", "")))
            c.code:SetText("")
            c.tag:SetText(g.mine and ("|cff33ff66" .. L("你在这里", "You are here") .. "|r") or "")
        end
        c.bar:SetColorTexture(col[1], col[2], col[3], 1)
        if c.SetBackdropColor then
            if g.mine then c:SetBackdropColor(col[1] * 0.18, col[2] * 0.18, col[3] * 0.18, 0.92); c:SetBackdropBorderColor(col[1], col[2], col[3], 0.9)
            else c:SetBackdropColor(0.06, 0.06, 0.08, 0.88); c:SetBackdropBorderColor(0.28, 0.28, 0.30, 0.9) end
        end
        local parts = {}
        for k = 1, math.min(perCard, #g.list) do parts[k] = LP.PersonText(g.list[k]) end
        if #g.list > perCard then
            folded = true
            parts[#parts + 1] = string.format("|cff999999" .. L("等 %d 人", "+%d more") .. "|r", #g.list - perCard)
        end
        c.names:SetText(ns.EnSafe(table.concat(parts, "   ")))
        c.key = g.unk and "unk" or g.z
        c.list = (not g.mine and not g.unk) and g.list or { byRecent = true }
        c.far = g.unk and g.list or { byRecent = true }
        local en, label, _, tick = LP.CardState(c, why)
        if c.go.SetText then c.go:SetText(label) end
        if tick then p.pTick = true end
        c.go:SetShown(not g.mine)
        c.go:SetEnabled((not g.mine) and en)
        local h = math.max(52, 36 + (tonumber(c.names:GetStringHeight()) or 14))
        c:SetHeight(h)
        place(p, c, y, 12)
        y = y - h - 6
    end
    if open and nKnown > LP.MAX_CARDS then
        p.pEmpty:SetText(string.format(L("还有 %d 层没列出", "%d more layers not shown"), nKnown - LP.MAX_CARDS))
        place(p, p.pEmpty, y, 14); y = y - 18
    end
    if folded or open then
        if p.pMore.SetText then
            p.pMore:SetText(open and L("收起", "Less") or string.format(L("展开全部（%d 层 %d 人）", "Show all (%d layers, %d)"), nKnown, total))
        end
        place(p, p.pMore, y, 12); y = y - 28
    end
    return y
end

function LH.LastText()
    local l = LH.last
    if not l then return nil end
    if l.tpl and l.m and l.z and LY.LayerName then
        local okN, name = pcall(LY.LayerName, l.m, l.z)
        if okN and type(name) == "string" then return string.format(l.tpl, name) end
    end
    return l.text
end
function LH.GuildElsewhere()
    local m = LY.Mine()
    local out = {}
    for _, p in ipairs(LY.Peers("guild")) do
        if p.m and p.m ~= m and not p.inst and not (LY.IsMe and LY.IsMe(p.full or p.name)) then out[#out + 1] = p end
    end
    return out
end

function LH.GuildByLayer()
    local m, myZ = LY.Mine()
    local byZ, unknown = {}, {}
    if not m then return m, myZ, {}, unknown end
    local h = LH.lastHop
    local hop = h and h.ok and h.m == m and h.z == myZ and now() - h.t <= LH.HOP_TRUST
    for _, p in ipairs(LY.Peers("guild")) do
        p.hopPending, p.hopConflict = nil, nil
        if p.m == m and not p.inst and not (LY.IsMe and LY.IsMe(p.full or p.name)) then
            local party = myZ and LY.Confirmed() and LY.InMyGroup and LY.InMyGroup(p.full or p.name) and now() - (LY.groupAt or LY.rosterAt or 0) > 20
                and not (LH.pending and LH.pending.joinedAt)
            p.party = party or nil
            if not party and hop and p.z and p.z ~= myZ and LH.SameName(p.name, h.who) then
                if p.zAt and p.zAt > h.t + 1 then p.hopConflict = true else p.hopPending = true; party = true end
            end
            if party then
                byZ[myZ] = byZ[myZ] or { z = myZ, members = {} }
                table.insert(byZ[myZ].members, p)
            elseif p.z and (p.c or 0) >= 2 then
                byZ[p.z] = byZ[p.z] or { z = p.z, members = {} }
                table.insert(byZ[p.z].members, p)
            else
                unknown[#unknown + 1] = p
            end
        end
    end
    if myZ and LY.Confirmed() then byZ[myZ] = byZ[myZ] or { z = myZ, members = {} }; byZ[myZ].mine = true end
    local known = LY.DB().order and LY.DB().order[tostring(m)] or {}
    for _, z in ipairs(known) do
        if not byZ[z] and LY.Live(m, z) then byZ[z] = { z = z, members = {}, known = true } end
    end
    local groups = {}
    for z, g in pairs(byZ) do
        g.no = LY.LayerNo(m, z) or 99
        g.name = LY.LayerName(m, z)
        groups[#groups + 1] = g
    end
    table.sort(groups, function(a, b) if a.mine ~= b.mine then return a.mine and true or false end; return a.no < b.no end)
    return m, myZ, groups, unknown
end

function LH.Score(peers, myM, myZ, quests, localT)
    quests = quests or {}
    local tg = {}
    if localT then for npc in pairs(localT) do tg[npc] = true end end
    local layers = {}
    local function row(z)
        layers[z] = layers[z] or { z = z, T = 0, C = 0, P = 0, age = 1e9, helpers = {} }
        return layers[z]
    end
    if myZ then local r = row(myZ); r.mine = true; r.age = 0; r.T = localT and localT._mine or 0 end
    local t = now()
    for _, p in ipairs(peers) do
        if p.m == myM and p.z and (p.c or 0) >= 2 and not p.inst then
            local r = row(p.z)
            r.P = r.P + 1
            local age = t - (p.seen or 0)
            if age < r.age then r.age = age end
            local seenT = 0
            for npc, n in pairs(p.t or {}) do if tg[npc] then seenT = seenT + n end end
            if seenT > r.T then r.T = seenT end
            for qid in pairs(p.q or {}) do if quests[qid] then r.C = r.C + 1; break end end
            if p.hp and age <= LY.EXPIRE then r.helpers[#r.helpers + 1] = p.name end
        end
    end
    local rows, cur = {}, nil
    for _, r in pairs(layers) do
        r.F = (r.age <= LH.FRESH) and 1 or math.max(0, 1 - (r.age - LH.FRESH) / LH.FRESH)
        r.S = r.F * (r.T + 1) / (r.C + 0.3 * r.P + 1)
        r.label = LY.Label(myM, r.z)
        rows[#rows + 1] = r
        if r.mine then cur = r end
    end
    table.sort(rows, function(a, b) if a.S ~= b.S then return a.S > b.S end; return a.z < b.z end)
    local best
    for _, r in ipairs(rows) do
        if not r.mine and #r.helpers > 0 and r.F > 0 then best = r; break end
    end
    if best and cur and best.S < LH.RATIO * cur.S then best = nil end
    if best and not cur then best = nil end
    return rows, best, cur
end

function LH.Current()
    local m, z = LY.Mine()
    if not m or not z or not LY.Confirmed() then return {}, nil, nil end
    local qs = LH.MyQuests()
    local tg = LH.TargetNpcs(qs)
    local mineT = 0
    for npc in pairs(tg) do mineT = mineT + LY.SeenCount(npc) end
    tg._mine = mineT
    local rows, best, cur = LH.Score(LY.Peers("pub"), m, z, qs, tg)
    if LH.Blocked() == "instance" or LH.Blocked() == "afterinst" then best = nil end
    return rows, best, cur
end

LP.HOLD = 5
function LP.Calm(p)
    if not p or rawget(p, "lpCalm") or not rawget(p, "refreshView") then return end
    p.lpCalm = true
    local raw, rawNow = p.refreshView, p.refreshNow
    p.refreshView = function(...)
        local t = now()
        local m, z = LY.Mine()
        local key = tostring(m) .. "|" .. tostring(z)
        local busy = LH.pending or (LH.CooldownLeft and LH.CooldownLeft() > 0)
        local at = rawget(p, "lpAt")
        if rawget(p, "lpForce") or busy or key ~= rawget(p, "lpKey") or not at or t - at >= LP.HOLD then
            p.lpForce = nil; p.lpKey = key; p.lpAt = t
            return raw(...)
        end
        LY.dirty = true
        pcall(LP.Countdown, p, nil)
    end
    if rawNow then p.refreshNow = function(...) p.lpForce = true; return rawNow(...) end end
end
function LH.Candidates(z, xset, rc, skip)
    local m, myZ = LY.Mine()
    local list = {}
    for _, pe in ipairs(LY.Peers((not LY.DB().pub or LY.PubPaused()) and "guild" or nil)) do
        if pe.m == m and pe.z and pe.z ~= myZ and (pe.hp or rc and pe.rb) and not pe.ig and not pe.inst
            and not LY.IsMe(pe.full or pe.name) and not LH.SameName(pe.name, skip)
            and (not z or pe.z == z) and not (xset and xset[pe.z]) and LH.AskLeft(pe.name) == 0 then list[#list + 1] = pe end
    end
    return list
end
function LH.AutoChain(p)
    local rc = LH.HelpWeek() >= 5
    local list = LH.Candidates(p.z, p.xset, rc, p.helper)
    if #list == 0 then return false end
    local ch, saved = { list = list, far = {}, tried = {}, n = 0, rc = rc }, LH.lastReq
    LH.lastReq = -1e9
    local who = LH._chainAsk(ch)
    if not who then LH.lastReq = saved; return false end
    local reason = p.sent and L("群发未收到邀请", "No reply to broadcast") or L("群发未发出", "Broadcast failed")
    LH.SetResult(true, string.format(L("%s，自动点名请 %s（第 1 / %d 位）", "%s - asking %s (1/%d)"), reason, short(who), LH.CHAIN_MAX))
    return true
end

LY.onMiss = function(who)
    local c = LH.ctx
    if not c or c.res == "o" or now() - c.t > LH.POP_LIVE + 30 then return end
    c.miss = who
    if who then c.a[who] = now() end
    LY.Flash(string.format(L("%s 邀请了你：点击组队邀请框里的「接受」即可换层", "%s invited you - click Accept on the invite to switch"), who), 1, 0.82, 0)
end

function LH.MissText(p, who)
    local text
    local mi = LH.ctx and LH.ctx.miss
    if mi then
        text = string.format(L("没换成：%s 邀请过你，组队邀请框还在就点「接受」，或马上再试", "No move: %s invited you - click Accept or try again"), mi)
    elseif not p.sent then
        text = L("这次求助未能发出，请用 /giwm pub 查看频道状态，/giwm log 查看失败原因。", "Request not sent. Check /giwm pub and /giwm log.")
    elseif who and p.chain and p.chain.n > 1 then
        text = string.format(L("没换成：连请 %d 人都没邀请你，可马上再试", "No move: %d players didn't invite you - try again"), p.chain.n)
    elseif who then
        text = string.format(L("没换成：%s %d 秒内没邀请你，这层没别人可请，可马上再试", "No move: %s didn't invite you in %ds - try again"), who, LH.ACCEPT_WIN)
    elseif LH.FreeHelpers(p.z) == 0 then
        text = L("未收到邀请，当前没看到其他层的空闲帮手。输入 /giwm pub 查看同图人数和频道状态。", "No invite and no available helpers visible. Check /giwm pub.")
    else
        text = string.format(L("没换成：%d 秒内没有人邀请你（%s）。可马上再试，或点某层「过去」单独请人", "No move: nobody invited you within %d sec (%s) - try again, or use \"Go\""),
            LH.ACCEPT_WIN, (LY.DB().pub and not p.g) and L("公会 + 同图公共频道", "guild + public channel") or L("公会", "guild"))
    end
    return text
end

function LH.FreeHelpers(z)
    local _, _, excluded = LH.Exclusions((LY.Mine()))
    return #LH.Candidates(z, not z and excluded or nil)
end
function LH.ChainNext(ch, last)
    if ch.n >= LH.CHAIN_MAX then return false end
    local saved = LH.lastReq
    LH.lastReq = -1e9
    local who = LH._chainAsk(ch)
    if not who then LH.lastReq = saved; return false end
    LY.Log("自动换人：" .. tostring(last) .. " 没邀请 → 请 " .. tostring(who))
    LH.SetResult(true, string.format(L("%s %d 秒没邀请你，自动换 %s 试试（第 %d / %d 位）", "%s didn't invite in %ds - asking %s (%d/%d)"),
        tostring(last), LH.ACCEPT_WIN, tostring(who):gsub("%-.*$", ""), ch.n, LH.CHAIN_MAX))
    return true
end
