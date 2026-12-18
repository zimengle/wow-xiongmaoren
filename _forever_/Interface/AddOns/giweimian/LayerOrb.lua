-- giweimian · 位面小球、动画与鼠标操作（基于 GearInsight Forever 1.11.1）
local _, ns = ...
local LY, LH = ns.Layer, ns.LayerHop
if not (LY and LH) then return end
local O = {}
ns.LayerOrb = O
local L = ns.L
local function now() return (GetTime and GetTime()) or 0 end

O.SIZE, O.BODY = 46, 38
O.X, O.Y = 220, -80
O.RESULT = 6
O.RECENT = 120
O.ARC, O.PULL_ARC = 1.2, 2.4
O.BREATH_ASK, O.BREATH_ASKED = 1.5, 10
O.DRAG_GUARD = 0.3
local MASK = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
O.BRAND = "|cff4de6e6giweimian|r"
local TEX_OK, TEX_NO ="Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\RaidFrame\\ReadyCheck-NotReady"
local C = {
    busy = { 1.00, 0.80, 0.10 }, ok = { 0.20, 1.00, 0.40 }, fail = { 1.00, 0.40, 0.33 },
    ask = { 0.72, 0.45, 1.00 }, grey = { 0.55, 0.55, 0.58 }, body = { 0.06, 0.07, 0.10 }, group = { 0.14, 0.18, 0.26 },
}
O.C = C
local A = {}
O.A = A
local SOLID = { ask = C.busy, confirm = C.busy, ok = C.ok, fail = C.fail, asked = C.ask, pull = C.ask }
O.SOLID = SOLID

function O.DB()
    local d = LY.DB()
    if type(d.orb) ~= "table" then d.orb = {} end
    return d.orb
end
function O.Shown()
    return not O.DB().hide
end

-- ---------- 判状态（只读现成字段，球不新增任何换层状态）----------
local function live(p, t) local at = type(p) == "table" and p.t or nil; return at ~= nil and at <= t and t - at < LH.POP_LIVE end
function O.Asks()
    local t, n, k1, p1 = now(), 0, nil, nil
    local pops = LH.popups or {}
    for k, p in pairs(pops) do
        if live(p, t) then
            n = n + 1
            if not p1 or p.t < p1.t then k1, p1 = k, p end
        end
    end
    local pop = LH._pop and LH._pop()
    local k = pop and pop:IsShown() and pop.n
    if k and live(pops[k], t) then k1, p1 = k, pops[k] end
    return n, k1, p1
end
local invAt = {}
function O.Pulling()
    local t, who = now(), nil
    local mi = LH.myInvites or {}
    for k in pairs(invAt) do if mi[k] == nil then invAt[k] = nil end end
    for k, w in pairs(mi) do
        invAt[k] = invAt[k] or t
        if t - invAt[k] < LH.POP_LIVE then who = w end
    end
    return who
end
function O.State()
    local d, t = LY.DB(), now()
    if not d.on then return "off" end
    if LY.InInstance() then return "inst" end
    local p, c = LH.pending, LH.ctx
    local j = p and p.joinedAt or (c and not c.res and c.joinedAt)
    if j and t - j < LH.CONFIRM then return "confirm", LH.CONFIRM - (t - j) end
    if p and not p.joinedAt and t - (p.t or 0) < LH.ACCEPT_WIN then return "ask", LH.ACCEPT_WIN - (t - p.t) end
    local why = LH.Blocked()
    if why == "confirming" then return "confirm", 0 end
    if O.Asks() > 0 then return "asked" end
    if O.Pulling() then return "pull" end
    local l = LH.last
    if l and t - (l.t or -1e9) < O.RESULT then return l.ok and "ok" or "fail" end
    if why == "afterinst" or why == "ingroup" or why == "nolayer" or why == "cooldown" then return why end
    return "ready"
end
function O.MyLayer()
    local m, z = LY.Mine()
    if not (m and z and LY.Confirmed()) then return nil, m, nil end
    return LY.LayerNo(m, z), m, z
end
function O.AutoOn() local d = LY.DB(); return (d.autoHelp == true and d.helper) or LH.autoAll end
-- ---------- 框体（单个 Button，一次建好，只改颜色 / 显隐）----------
local function disc(parent, layer, sub, size)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(MASK)
    t:SetSize(size, size)
    t:SetPoint("CENTER")
    return t
end
local function newAG(region)
    if not (region and region.CreateAnimationGroup) then return nil end
    local ok, g = pcall(region.CreateAnimationGroup, region)
    return ok and g or nil
end
local function anim(g, kind, dur, order)
    local ok, a = pcall(g.CreateAnimation, g, kind)
    if not ok or not a then return nil end
    a:SetDuration(dur)
    if order then a:SetOrder(order) end
    return a
end
local function alphaFT(a, from, to)
    if a.SetFromAlpha then a:SetFromAlpha(from); a:SetToAlpha(to) elseif a.SetChange then a:SetChange(to - from) end
end
local function scaleTo(a, s)
    if a.SetScaleTo then a:SetScaleFrom(1, 1); a:SetScaleTo(s, s) elseif a.SetScale then a:SetScale(s, s) end
end
function O.BuildAnims(b)
    local ok = pcall(function()
        local g = newAG(b.arc)
        local a = g and anim(g, "Rotation", O.ARC)
        if not a then return end
        a:SetDegrees(-360)
        a:SetOrigin("BOTTOMRIGHT", 0, 0)
        g:SetLooping("REPEAT")
        A.arc, A.arcA = g, a
    end)
    if not ok then A.arc, A.arcA = nil, nil end
    pcall(function()
        local g = newAG(b.glow)
        local a = g and anim(g, "Alpha", 0.6)
        if not a then return end
        alphaFT(a, 0.15, 0.85)
        g:SetLooping("BOUNCE")
        A.breath = g
    end)
    pcall(function()
        local g = newAG(b)
        local a1, a2 = g and anim(g, "Scale", 0.15, 1), g and anim(g, "Scale", 0.2, 2)
        if not (a1 and a2) then return end
        scaleTo(a1, 1.25); scaleTo(a2, 0.8)
        A.pop = g
    end)
    pcall(function()
        local g = newAG(b.burst)
        local s, a = g and anim(g, "Scale", 0.5), g and anim(g, "Alpha", 0.5)
        if not (s and a) then return end
        scaleTo(s, 1.8); alphaFT(a, 0.9, 0)
        g:SetScript("OnFinished", function() b.burst:Hide() end)
        A.burst = g
    end)
    pcall(function()
        local g = newAG(b.dot)
        if not g then return end
        for i = 1, 4 do
            local a = anim(g, "Alpha", 0.35, i)
            if not a then return end
            if i % 2 == 1 then alphaFT(a, 1, 0.1) else alphaFT(a, 0.1, 1) end
        end
        A.dot = g
    end)
    pcall(function()
        local g = newAG(b)
        if not g then return end
        for i, x in ipairs({ 3, -6, 6, -3 }) do
            local a = anim(g, "Translation", (i == 1 or i == 4) and 0.05 or 0.1, i)
            if not a then return end
            a:SetOffset(x, 0)
        end
        A.shake = g
    end)
end
function O.Build()
    if O.btn then return O.btn end
    local S = O.SIZE
    local b = CreateFrame("Button", "giweimianOrb", UIParent)
    b:SetSize(S, S)
    b:SetFrameStrata("HIGH")
    if b.SetToplevel then b:SetToplevel(true) end
    if b.SetClampedToScreen then b:SetClampedToScreen(true) end
    b:SetMovable(true)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    O.Place(b)
    b.glow = disc(b, "BACKGROUND", -1, S + 12); b.glow:SetBlendMode("ADD"); b.glow:Hide()
    b.burst = disc(b, "BACKGROUND", 0, S + 4); b.burst:SetBlendMode("ADD"); b.burst:Hide()
    b.ring = disc(b, "BORDER", 0, S)
    b.arc = b:CreateTexture(nil, "ARTWORK", nil, 0)
    b.arc:SetTexture(MASK); b.arc:SetTexCoord(0, 0.5, 0, 0.5)
    b.arc:SetSize(S / 2, S / 2); b.arc:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0); b.arc:Hide()
    local okCd, cd = pcall(CreateFrame, "Cooldown", nil, b, "CooldownFrameTemplate")
    if okCd and cd then
        cd:SetAllPoints()
        if cd.SetHideCountdownNumbers then pcall(cd.SetHideCountdownNumbers, cd, true) end
        if cd.SetDrawBling then pcall(cd.SetDrawBling, cd, false) end
        if cd.SetDrawEdge then pcall(cd.SetDrawEdge, cd, true) end
        if cd.SetSwipeTexture then pcall(cd.SetSwipeTexture, cd, MASK) end
        cd.noCooldownCount = true
        b.cd = cd
    else
        b.cd = false
    end
    local top = CreateFrame("Frame", nil, b)
    top:SetAllPoints()
    b.top = top
    O.Levels(b, false)
    b.body = disc(top, "ARTWORK", 0, O.BODY)
    b.center = top:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); b.center:SetPoint("CENTER", 0, 0)
    b.icon = top:CreateTexture(nil, "OVERLAY"); b.icon:SetSize(18, 18); b.icon:SetPoint("CENTER"); b.icon:Hide()
    b.dot = disc(top, "OVERLAY", 1, 7); b.dot:ClearAllPoints(); b.dot:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.dot:SetVertexColor(C.ok[1], C.ok[2], C.ok[3]); b.dot:Hide()
    b.code = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.code:SetPoint("TOPRIGHT", b, "BOTTOMLEFT", 8, 8)
    b.notch = disc(top, "OVERLAY", 1, 7); b.notch:ClearAllPoints(); b.notch:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    b.notch:SetVertexColor(C.fail[1], C.fail[2], C.fail[3]); b.notch:Hide()
    b.tr = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.tr:SetPoint("BOTTOMLEFT", b, "TOPRIGHT", -8, -8)
    b.br = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.br:SetPoint("TOPLEFT", b, "BOTTOMRIGHT", -8, 8)
    O.BuildAnims(b)
    b:SetScript("OnDragStart", function(self) self:StartMoving() end)
    b:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        O.dragAt = now()
        local pt, _, rp, x, y = self:GetPoint()
        if pt then O.DB().pos = { pt, rp, x, y } end
    end)
    b:SetScript("OnClick", function(self, btn) O.Click(self, btn) end)
    b:SetScript("OnEnter", function(self) O.Tip(self) end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnHide", function() O.StopAll(); O.st, O.key = nil, nil end)
    O.btn = b
    return b
end
function O.Levels(b, cdOnTop)
    local lv = b:GetFrameLevel() or 1
    if b.cd then b.cd:SetFrameLevel(cdOnTop and lv + 3 or lv + 1) end
    b.top:SetFrameLevel(lv + 2)
end
function O.Place(b)
    b = b or O.btn
    if not b then return end
    b:ClearAllPoints()
    local p = O.DB().pos
    if type(p) == "table" and p[1] then b:SetPoint(p[1], UIParent, p[2] or p[1], tonumber(p[3]) or 0, tonumber(p[4]) or 0)
    else b:SetPoint("CENTER", UIParent, "CENTER", O.X, O.Y) end
end

-- ---------- 动画：只在需要时播，换状态先全停 ----------
O.tok = 0
function O.StopAll()
    local b = O.btn
    O.tok = O.tok + 1
    O.arcOn, O.breathOn = nil, nil
    if not b then return end
    for _, g in ipairs({ A.arc or false, A.breath or false, A.pop or false, A.shake or false, A.burst or false }) do
        if g then pcall(g.Stop, g) end
    end
    if b.cd then
        if b.cd.Clear then pcall(b.cd.Clear, b.cd) else pcall(b.cd.SetCooldown, b.cd, 0, 0) end
    end
    b.arc:Hide(); b.glow:Hide(); b.burst:Hide()
end
local function breath(b, col, sec, steady)
    b.glow:SetVertexColor(col[1], col[2], col[3]); b.glow:SetAlpha(0.6); b.glow:Show()
    if not A.breath then return end
    A.breath:Play(); O.breathOn = true
    if not sec then return end
    local my = O.tok
    if C_Timer and C_Timer.After then
        C_Timer.After(sec, function()
            if O.tok ~= my or not O.btn then return end
            pcall(A.breath.Stop, A.breath); O.breathOn = nil
            if steady then b.glow:SetAlpha(0.6) else b.glow:Hide() end
        end)
    end
end
local function spin(b, col, dur, glowCol)
    if not A.arc then breath(b, glowCol or col); return false end
    b.arc:SetVertexColor(col[1], col[2], col[3]); b.arc:Show()
    if A.arcA then A.arcA:SetDuration(dur) end
    A.arc:Play(); O.arcOn = true
    return true
end
local function ring(b, start, dur, col, a, onTop)
    if not (b.cd and start and dur and dur > 0) then return end
    O.Levels(b, onTop)
    if b.cd.SetSwipeColor then pcall(b.cd.SetSwipeColor, b.cd, col[1], col[2], col[3], a) end
    pcall(b.cd.SetCooldown, b.cd, start, dur)
end
function O.Enter(st, sec)
    local b = O.btn
    O.StopAll()
    O.Levels(b, false)
    local t = now()
    if st == "ask" then
        if spin(b, { 1, 1, 0.85 }, O.ARC, C.busy) then breath(b, C.busy, O.BREATH_ASK) end
    elseif st == "confirm" then
        local p, c = LH.pending, LH.ctx
        local j = (p and p.joinedAt) or (c and c.joinedAt)
        if (sec or 0) > 0 then ring(b, j, LH.CONFIRM, { 1, 1, 1 }, 0.9, false) end
    elseif st == "ok" then
        if A.pop then A.pop:Play() end
        if A.burst then b.burst:SetVertexColor(C.ok[1], C.ok[2], C.ok[3]); b.burst:SetAlpha(0.9); b.burst:Show(); A.burst:Play() end
    elseif st == "fail" then
        if A.shake then A.shake:Play() end
    elseif st == "asked" then
        breath(b, C.ask, O.BREATH_ASKED, true)
    elseif st == "pull" then
        spin(b, { 0.95, 0.85, 1 }, O.PULL_ARC, C.ask)
    elseif st == "cooldown" then
        ring(b, LH.lastReq, LH.COOLDOWN, { 0, 0, 0 }, 0.55, true)
    end
    O.st, O.enterAt, O.inC = st, t, nil
end
function O.Combat(inC)
    local b = O.btn
    if not b then return end
    local busy = O.st == "ask" or O.st == "confirm"
    b:SetAlpha((inC and not busy) and 0.35 or 1)
    local was = O.inC
    O.inC = inC
    if inC == was or (not inC and was == nil) then return end
    for _, k in ipairs({ "arc", "breath" }) do
        local g = A[k]
        local on = (k == "arc" and O.arcOn) or (k == "breath" and O.breathOn)
        if g and on then
            if inC and not busy then pcall(g.Pause, g) else pcall(g.Play, g) end
        end
    end
end

-- ---------- 每秒画一次（只在状态 / 层号 / 秒数 / 角标变了时才动控件）----------
local BR = { ingroup = { "队", "G" }, afterinst = { "等", "W" } }
-- 按完整层码的末两位选色，球心显示补零后的末四位。
function O.Paint(st, sec)
    local b = O.btn
    local _, _, z = O.MyLayer()
    local no = z and (z % 100 + 1)
    local solid = SOLID[st]
    local tr, br = "", ""
    if st == "ask" then
        local ch = LH.pending and LH.pending.chain
        if ch and ch.n and ch.n > 0 then tr = ch.n .. "/" .. LH.CHAIN_MAX end
    elseif st == "asked" then
        tr = tostring(O.Asks())
    elseif BR[st] then
        br = L(BR[st][1], BR[st][2])
    end
    local l = LH.last
    local notch = not solid and l and not l.ok and now() - (l.t or -1e9) < O.RECENT
    local ctext, icon = nil, nil
    if st == "ask" or st == "confirm" then ctext = (sec or 0) > 0 and tostring(math.ceil(sec)) or "…"
    elseif st == "ok" then icon = TEX_OK
    elseif st == "fail" then icon = TEX_NO
    elseif st == "asked" then ctext = "!"
    elseif st == "pull" then ctext = L("→", ">")
    elseif st == "nolayer" or not no then ctext = "?"
    else ctext = LY.Tail(z) end
    local code, codeC = "", C.grey
    if z then if ctext ~= LY.Tail(z) then code, codeC = LY.Tail(z), LY.Color(z) end
    else
        local m0, z0 = LY.Mine()
        if z0 then code = LY.Tail(z0) end
    end
    local auto = O.AutoOn() and true or false
    local key = table.concat({ st, tostring(no), ctext or icon or "", tr, br, code, notch and 1 or 0, auto and 1 or 0 }, "|")
    if key == O.key then return false end
    O.key = key
    local ringC, bodyC, bodyA, textC
    if solid then
        ringC, bodyC, bodyA, textC = { solid[1] * 0.45, solid[2] * 0.45, solid[3] * 0.45 }, solid, 1, (st == "ask" or st == "confirm") and { 0.12, 0.10, 0.02 } or { 1, 1, 1 }
    else
        local lc = (st == "nolayer" or st == "afterinst") and C.grey or LY.Color(z)
        ringC, bodyC, bodyA, textC = lc, (st == "ingroup") and C.group or C.body, 0.92, lc
    end
    b.ring:SetVertexColor(ringC[1], ringC[2], ringC[3]); b.ring:SetAlpha(st == "nolayer" and 0.55 or 1)
    b.body:SetVertexColor(bodyC[1], bodyC[2], bodyC[3]); b.body:SetAlpha(bodyA)
    if icon then
        b.icon:SetTexture(icon); b.icon:Show(); b.center:SetText("")
    else
        b.icon:Hide(); b.center:SetFontObject(#(ctext or "") >= 4 and "GameFontNormal" or "GameFontNormalLarge")
        b.center:SetText(ctext or ""); b.center:SetTextColor(textC[1], textC[2], textC[3])
    end
    b.tr:SetText(tr); b.tr:SetTextColor(1, 1, 1)
    b.code:SetText(code); b.code:SetTextColor(codeC[1], codeC[2], codeC[3])
    b.br:SetText(br)
    b.br:SetTextColor(0.85, 0.85, 0.85)
    b.notch:SetShown(notch and true or false)
    if auto then b.dot:SetVertexColor(C.ok[1], C.ok[2], C.ok[3]); b.dot:SetAlpha(1)
    else
        b.dot:SetVertexColor(C.grey[1], C.grey[2], C.grey[3]); b.dot:SetAlpha(0.7)
        if not O.dotFlashed and A.dot then O.dotFlashed = true; pcall(A.dot.Play, A.dot) end
    end
    b.dot:Show()
    return true
end

local BUSY = { ask = true, confirm = true }
local DROP_OK = { ask = true, confirm = true, ok = true, fail = true, off = true, inst = true }
function O.Update(force)
    if not LY.DB().on or not O.Shown() then
        if O.btn then O.btn:Hide() end
        return "hidden"
    end
    local st, sec = O.State()
    if st == "off" or st == "inst" then
        if O.btn then O.btn:Hide() end
        return st
    end
    if BUSY[O.st] and not DROP_OK[st] and not force then
        if not O.drop then O.drop = true; return O.st end
    end
    O.drop = nil
    local b = O.Build()
    if not b:IsShown() then b:Show() end
    if force or st ~= O.st then O.Enter(st, sec) end
    O.Paint(st, sec)
    O.Combat(LY.InCombat() and true or false)
    if GameTooltip and GameTooltip.IsOwned then
        local ok, own = pcall(GameTooltip.IsOwned, GameTooltip, b)
        if ok and own then O.Tip(b) end
    end
    return st
end

-- ---------- 悬停提示（设计稿 §6）----------
local function short(n) return (tostring(n or "?"):gsub("%-.*$", "")) end
local function left(sec) return ns.LayerPub and ns.LayerPub.LeftText(sec) or (math.ceil(sec) .. L(" 秒", "s")) end
local function why(k) return (ns.LayerPub and ns.LayerPub.WHY[k]) or k end
function O.StatusText(st, sec)
    local t, p = now(), LH.pending
    if st == "ask" then
        local who = p and p.helper and short(p.helper) or L("公会会员或同图插件用户", "a guildmate or nearby addon user")
        local ch = p and p.chain
        return string.format(L("等 %s 邀请你（还剩 %d 秒）", "Waiting for %s to invite you (%ds)"), who, math.ceil(sec or 0))
            .. ((ch and ch.n) and string.format(L(" · 正在请第 %d/%d 位", " - asking %d/%d"), ch.n, LH.CHAIN_MAX) or ""), C.busy
    elseif st == "confirm" then
        local c = LH.ctx
        local who = short((p and (p.leader or p.helper)) or (c and c.leader) or "?")
        return string.format(L("已进 %s 的队，先别退队：确认中（最多 %d 秒）· 指一下附近 NPC / 怪更快", "Joined %s - stay; confirming (up to %ds)"), who, math.ceil(sec or 0)), C.busy
    elseif st == "ok" or st == "fail" then
        return (LH.LastText and LH.LastText()) or (LH.last and LH.last.text) or "", st == "ok" and C.ok or C.fail
    elseif st == "asked" then
        local _, _, q = O.Asks()
        return string.format(L("%s 想换到你这层 · 左键 = 邀请", "%s wants your layer - left-click to invite"), short(q and q.from)), C.ask
    elseif st == "pull" then
        return string.format(L("正在把 %s 拉到你这层…", "Pulling %s to your layer..."), short(O.Pulling())), C.ask
    elseif st == "combat" then return why("combat"), C.grey
    elseif st == "afterinst" then
        return string.format(L("刚出副本，%s内先别换", "Just left an instance - wait %s"), left(LH.AFTER_INST - (t - (LY.leftInstanceAt or -1e9)))), C.grey
    elseif st == "ingroup" then return why("ingroup"), C.grey
    elseif st == "nolayer" then return why("nolayer"), C.grey
    elseif st == "cooldown" then return string.format(L("刚求助过，%s后可再求", "Just asked - again in %s"), left(LH.CooldownLeft())), C.grey
    end
    local _, _, z = O.MyLayer()
    return string.format(L("层码 %s · 可以求助", "Code %s - ready"), LY.Tail(z)), C.ok
end
function O.LeftText(st)
    if st == "asked" then local _, _, q = O.Asks(); return string.format(L("左键：邀请 %s", "Left: invite %s"), short(q and q.from)) end
    if st == "ask" or st == "confirm" or st == "pull" then return L("左键：看进度（不重复求助）", "Left: show progress (no re-ask)") end
    if st == "ready" or st == "fail" then
        if LY.DB().orbClick == false then return L("左键：打开位面页", "Left: open the Layers panel") end
        return L("左键：我想换一层", "Left: switch layer")
    end
    return L("左键：说明现在为什么不能换", "Left: why you can't switch now")
end
function O.Tip(self)
    local tt = GameTooltip
    if not tt then return end
    tt:SetOwner(self, "ANCHOR_RIGHT")
    local st, sec = O.State()
    local no, m, z = O.MyLayer()
    tt:AddLine(O.BRAND .. L(" · 位面", " - Layers"), 1, 1, 1)
    if no then
        local c = LY.Color(z)
        tt:AddLine(LY.MapName(m) .. " · " .. L("层码 ", "code ") .. LY.Tail(z), c[1], c[2], c[3], true)
    else
        tt:AddLine(LY.MapName(m) .. L(" · 还没认出在哪层", " - layer unknown"), 0.6, 0.6, 0.6)
    end
    local s, c = O.StatusText(st, sec)
    tt:AddLine(s, c[1], c[2], c[3], true)
    local auto = O.AutoOn()
    tt:AddLine(" ")
    local okG, _, _, groups = pcall(LH.GuildByLayer or function() return nil, nil, {} end)
    local n, parts, more = 0, {}, 0
    for _, g in ipairs(okG and groups or {}) do
        local k = #(g.members or {})
        if k > 0 then
            n = n + k
            if #parts < 4 then parts[#parts + 1] = (g.name or "?") .. " " .. k else more = more + 1 end
        end
    end
    tt:AddLine(string.format(L("同图公会会员：%d 人", "Guildmates on this map: %d"), n)
        .. (#parts > 0 and ("（" .. table.concat(parts, " · ") .. (more > 0 and string.format(L(" 等 %d 层", " +%d"), more) or "") .. "）") or ""), 1, 1, 1, true)
    if LY.DB().pub then
        local okP, _, total = pcall(ns.LayerPub and ns.LayerPub.Collect or function() return {}, 0 end, m)
        tt:AddLine(string.format(L("同图其他插件用户（不含公会会员）：%d 人", "Other addon users here (not guildmates): %d"), okP and tonumber(total) or 0), 1, 1, 1)
        local pj = LY.pubJoined
        local alt = type(pj) == "string" and pj:match("x(%d)$")
        if alt then
            tt:AddLine(string.format(L("本图主频道进不去（人多的图常见），现在在备用频道 %s：这里只看得到同样进不去的人，每 10 分钟回主频道试一次", "Main map channel unavailable; on backup channel %s (only others who couldn't join main). Retries main every 10 min"), alt), 0.6, 0.6, 0.6, true)
        elseif not pj then
            tt:AddLine(L("公共频道还没加上（刚上线 / 换图后要等几十秒）", "Public channel not joined yet (takes a few seconds after login / map change)"), 0.6, 0.6, 0.6, true)
        end
    else
        tt:AddLine(L("公共频道关着：只和公会会员互通", "Public channel off: guild only"), 0.6, 0.6, 0.6)
    end

    local expiry = ns.LayerLx.Self()
    if expiry then
        tt:AddLine(string.format(L("求助优先至 %s", "Priority until %s"), date("%Y-%m-%d", expiry)), 0.2, 1, 0.4)
    end
    if auto then
        tt:AddLine(L("自动帮别人：开（没组队时直接拉）", "Auto-help: ON (invite when solo)") .. (LH.autoAll and L(" · 这次登录全自动", " - all this session") or ""), 0.2, 1, 0.4)
    else
        tt:AddLine(L("自动帮别人：关", "Auto-help: OFF"), 0.6, 0.6, 0.6)
    end
    local l, h, t = LH.last, LH.lastHop, now()
    if l and t - (l.t or -1e9) < O.RECENT then
        tt:AddLine(L("最近：", "Recent: ") .. ((LH.LastText and LH.LastText()) or l.text or ""), l.ok and 0.2 or 1, l.ok and 1 or 0.45, l.ok and 0.4 or 0.35, true)
    elseif h and h.ok and h.t then
        tt:AddLine(string.format(L("最近：%d 分钟前 换层成功（%s 拉的）", "Recent: moved %dm ago (pulled by %s)"), math.max(1, math.floor((t - h.t) / 60)), short(h.who or h.leader)), 0.6, 0.6, 0.6, true)
    end
    tt:AddLine(" ")
    tt:AddLine(O.LeftText(st), 0.7, 0.7, 0.7)
    tt:AddLine(L("Shift+左键：开关位面页 · Ctrl+左键：开关自动帮别人", "Shift-click: Layers panel - Ctrl-click: auto-help on/off"), 0.7, 0.7, 0.7, true)
    tt:AddLine(L("右键：菜单 · 按住左键拖：挪位置", "Right-click: menu - Drag: move"), 0.7, 0.7, 0.7, true)
    tt:Show()
end

-- ---------- 交互 ----------
function O.OpenPage()
    if not ns.panel or not ns.panel:IsShown() then ns.ToggleMain() end
end
local function refreshPage()
    local LG = ns.LayerGuild
    local p = LG and LG.page
    if p and p.refreshNow and p:IsShown() then pcall(p.refreshNow) end
end
local function say(ok, w, sent, detail)
    local LP = ns.LayerPub
    if LP and LP.Msg then return LP.Msg(ok, w, sent, detail) end
    ns.Print(tostring(detail or sent or w))
end
function O.SENT()
    return L("已发出换层求助。收到组队邀请后，请手动点「接受」。", "Move requested. Click Accept when invited.")
end
function O.Request()
    local ok, w, detail = LH.Request(nil)
    say(ok, w, O.SENT(), detail)
    refreshPage()
    O.Update(true)
    return ok, w
end
function O.Invite()
    local _, k = O.Asks()
    if not k then return false end
    local ok = LH.HelpInvite(k)
    if ok then LY.Stat("c") end
    O.Update(true)
    return ok
end
function O.AskFirst()
    return LY.AskOnce("orbClick", {
        text = L("点位面小球 = 直接「我想换一层」（向公会会员和同图插件用户求助，收到邀请后手动点「接受」进队）。以后点球都直接求助吗？",
            "Clicking the layer orb = \"Switch layer\" (asks guildmates and nearby addon users). Always do that on click?"),
        yes = L("以后点球直接求助", "Always ask on click"), no = L("点球只打开位面页", "Just open the Layers panel"),
        onYes = function() O.Request() end,
        onNo = function() O.OpenPage() end,
    })
end
function O.Click(self, btn)
    if O.dragAt and now() - O.dragAt < O.DRAG_GUARD then return end
    if btn == "RightButton" then return O.Menu(self) end
    if IsShiftKeyDown and IsShiftKeyDown() then
        ns.ToggleMain()
        return "page"
    end
    if IsControlKeyDown and IsControlKeyDown() then return O.ToggleAuto() end
    local st, sec = O.State()
    if st == "asked" then return O.Invite() and "invite" or "invite-fail" end
    if st == "pull" then
        say(true, nil, string.format(L("正在把 %s 拉到你这层，等他进队", "Pulling %s to your layer - waiting for them to join"), short(O.Pulling())))
        return "progress"
    end
    if st == "ask" or st == "confirm" then
        local _, txt = LH.AlreadyMoved(nil, false)
        say(true, nil, txt or (O.StatusText(st, sec) .. L("，别重复点", " - no need to click again")))
        O.OpenPage()
        return "progress"
    end
    if st == "ready" or st == "fail" then
        local a = LY.DB().orbClick
        if a == false then O.OpenPage(); return "page" end
        if a == nil then O.AskFirst(); return "ask-first" end
    end
    O.Request()
    return "request"
end
function O.ToggleAuto()
    local on = not O.AutoOn()
    LY.SetAuto("autoHelp", on)
    if LY.Beat then pcall(LY.Beat, true) end
    refreshPage()
    O.Update(true)
    return on and "auto-on" or "auto-off"
end
function O.SetHide(hide)
    local o = O.DB()
    o.hide = hide and true or nil
    o.show = (not hide) or nil
    if hide then
        if O.btn then O.btn:Hide() end
        ns.Print(L("位面小球已隐藏。输入 /giwm orb show 可恢复。", "Orb hidden. Use /giwm orb show to restore it."))
    else
        O.Update(true)
    end
    refreshPage()
end
function O.Reset()
    local o, on = O.DB(), O.Shown()
    o.pos, o.hide = nil, nil
    if on then o.show = true end
    if O.btn then O.Place(O.btn) end
    O.Update(true)
end
local GREY = "|cff888888"
function O.MenuItems()
    local st = O.State()
    local no = O.MyLayer()
    local can = st == "ready" or st == "fail"
    local items = {
        { text = O.AutoOn() and ("|cff33ff66√|r " .. L("自动帮别人（没组队时）· 点了关掉", "Auto-help (when solo) - click to turn off"))
            or ("|cffffd100" .. L("打开自动帮别人（没组队时）", "Turn on auto-help when solo") .. "|r"), fn = function() O.ToggleAuto() end },
        { text = can and L("我想换一层", "Switch layer") or (GREY .. L("我想换一层（现在不能，点了看原因）", "Switch layer (not now - click for why)") .. "|r"),
            fn = function() O.Request() end },
        { text = L("打开位面页", "Open the Layers panel"), fn = function() O.OpenPage() end },
        { text = (LH.autoAll and "|cff33ff66√|r " or "    ") .. L("这次登录全自动帮人", "Auto-invite everyone this session"), fn = function()
            LH.autoAll = not LH.autoAll or nil
            if LH.autoAll then LY.DB().helper = true end
            ns.Print(LH.autoAll and L("这次登录没组队时自动拉人（重登恢复）", "Auto-invite while solo this session") or L("这次登录全自动帮人：关", "Session auto-invite: off"))
            if LY.Beat then pcall(LY.Beat, true) end
            O.Update(true)
        end },
        { text = L("复位位置", "Reset position"), fn = function() O.Reset() end },
        { text = L("隐藏小球（/giwm orb show 恢复）", "Hide the orb (/giwm orb show to restore)"), fn = function() O.SetHide(true) end },
    }
    return items, O.BRAND .. string.format(L(" · 位面 · %s", " - Layers - %s"), no and LY.LayerName(LY.Mine()) or L("层未知", "layer unknown"))
end
function O.Menu(anchor)
    if not ns.PopMenu then return end
    local items, title = O.MenuItems()
    ns.PopMenu(anchor or O.btn, title, items)
    if GameTooltip then GameTooltip:Hide() end
    return "menu"
end
function O.Slash(arg)
    local a = tostring(arg or ""):lower():gsub("%s", "")
    local d = LY.DB()
    if a == "reset" or a:find("复位", 1, true) then
        O.Reset()
        return ns.Print(L("位面小球：已回到默认位置（屏幕中间偏右），按住左键可以拖", "Layer orb reset - drag it with the left button"))
    elseif a == "off" or a == "关" then
        return ns.LayerSlash("off")
    elseif a == "on" or a == "开" then
        return ns.LayerSlash("on")
    end
    local hide
    if a == "hide" or a:find("隐藏", 1, true) then hide = true
    elseif a == "show" or a:find("显示", 1, true) then hide = false
    else hide = O.Shown() end
    O.SetHide(hide)
    if not hide then
        ns.Print(d.on and L("位面小球：已显示（右键菜单里能隐藏）", "Layer orb shown (hide it from its right-click menu)")
            or L("位面小球：已设为显示，位面识别关着所以看不到 —— /giwm orb on 打开", "Layer orb enabled, but layer detection is off - /giwm orb on"))
    end
end
function O.MountCheck(p)
    if not p or rawget(p, "orbCk") or type(rawget(p, "checks")) ~= "table" or not rawget(p, "body") then return end
    local c = CreateFrame("CheckButton", nil, p.body, "UICheckButtonTemplate")
    c:SetSize(22, 22)
    c.t = p.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.t:SetPoint("LEFT", c, "RIGHT", 2, 0)
    c.t:SetText(L("屏幕上显示位面小球（左键换层 · 右键菜单）", "Show the layer orb on screen"))
    c.get = O.Shown
    c:SetScript("OnClick", function(self) O.SetHide(not self:GetChecked()) end)
    c:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L("按住左键拖动小球。隐藏后可用 /giwm orb show 恢复。", "Drag the orb to move. Use /giwm orb show to restore it."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c:SetChecked(c.get())
    p.checks[#p.checks + 1] = c
    p.orbCk = c
end

function O.Start()
    local res0 = LH.SetResult
    LH.SetResult = function(...)
        res0(...)
        pcall(O.Update)
    end
    LY.OnTick(function() O.Update() end)
    LY.OnChange(function() O.Update() end)
    O.Update()
end
