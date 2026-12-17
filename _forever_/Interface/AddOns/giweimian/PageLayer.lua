-- giweimian · 位面面板（基于 GearInsight Forever 1.11.1）
local _, ns = ...
local LY, LG, LH = ns.Layer, ns.LayerGuild, ns.LayerHop
if not (LY and LG and LH) then return end
local L = ns.L
local GREEN, YEL, RED, GREY = "|cff33ff66", "|cffffcc00", "|cffff6655", "|cff999999"

local WHY = {
    off = L("位面识别关着：下面设置里打开", "Layer detection is off (turn it on below)"),
    instance = L("副本里不能换层", "Not in instances"),
    afterinst = L("刚出副本，10 分钟内先别换层", "Just left an instance - wait 10 min"),
    combat = L("战斗中不能发起", "Not in combat"),
    ingroup = L("你在队伍里：先退队才能被别人拉过去", "You're in a group - leave it first"),
    nolayer = L("还没认出你在哪层：鼠标指一下附近任意一只 NPC / 怪", "Layer unknown - mouse over any nearby NPC"),
    cooldown = L("刚求助过，等一下再试", "Just asked - try again shortly"),
    pending = L("已发出求助，等别人邀请你（收到邀请后请手动点「接受」）", "Asked - waiting for an invite (click Accept manually)"),
    same = L("他和你在同一层", "Same layer as you"),
    nohelp = L("这层的公会会员都没开「帮公会会员换层」", "Nobody on that layer is helping"),
    nobody = L("没有能请的公会会员（都和你同层或刚换走了）", "Nobody to ask right now"),
    confirming = L("已进帮手的队，正在确认换没换层，别重复求助", "In the helper's group - confirming your layer"),
    already = L("已经换过来了，不用再换", "Already moved"),
    dup = L("这里只有刚拉过你的公会会员，换别的层再试", "Only the guildmate who just pulled you is here"),
}
local function askWho()
    local g = IsInGuild and IsInGuild() and true or false
    local pub = LY.pubJoined ~= nil and not (LH.pending and LH.pending.g)
    if g and pub then return L("公会会员或同图插件用户", "a guildmate or nearby addon user") end
    if pub then return L("同图插件用户", "a nearby addon user") end
    return L("公会会员", "a guildmate")
end
local function okMsg(ok, why, sent, detail)
    local text = type(detail) == "string" and detail or (ok and sent) or WHY[why] or tostring(why)
    if LY.Dup(text) then return end
    ns.Print(text)
    LY.Flash(text, 1, ok and 0.82 or 0.45, ok and 0.2 or 0.35, true)
end

local function peerNote(pe)
    if pe.hopPending then return "|cffffcc00 " .. string.format(L("刚拉你过来 · 待确认（他上次报 层码 %s）", "confirming (%s)"), LY.Tail(pe.z)) .. "|r" end
    local at = pe.zAt or pe.seen
    local age = at and ((GetTime and GetTime() or 0) - at) or 0
    return (pe.hopConflict and ("|cffff9966 " .. L("刚拉过你 · 他读到的层码和你不同", "code differs") .. "|r") or "")
        .. ((age >= LY.STALE and ("|cff888888 · " .. string.format(L("%d 分钟前 · 可能已变", "%dm ago"), math.max(1, math.floor(age / 60))) .. "|r"))
            or (pe.zi and ("|cff888888 · " .. L("按队长推断", "inferred") .. "|r")) or "")
end
LY.PeerNote = peerNote

local function hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
local function classHex(cf)
    local cc = cf and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[cf]
    if type(cc) == "table" and cc.r then return string.format("|cff%02x%02x%02x", cc.r * 255, cc.g * 255, cc.b * 255) end
    return "|cffe6e6e6"
end
local BD = { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }
local function btn(parent, text, w, h, kind, onClick)
    return ns.Button(parent, text, w, h, onClick, kind)
end
local function check(parent, x, y, text, get, set)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate"); c:SetSize(22, 22); c:SetPoint("TOPLEFT", x, y)
    c:SetScript("OnClick", function(b) set(b:GetChecked() and true or false) end)
    c.t = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.t:SetPoint("LEFT", c, "RIGHT", 2, 0); c.t:SetText(text)
    c.get = get
    return c
end

local CARD_W, MAX_CARDS = 596, 8
local function askTip(self, a, b, none)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local who, pe = LH.PickHelper(a)
    if not who and b then who, pe = LH.PickHelper(b) end
    GameTooltip:SetText(who and string.format(L("会请最近帮得最少的一位：%s（帮过 %s 次）", "Asks whoever helped least recently: %s (%s)"),
        who, pe and pe.hc and tostring(pe.hc) or "?") or none, 1, 1, 1, 1, true)
    GameTooltip:Show()
end
local function hideTip() GameTooltip:Hide() end
local function mkCard(parent, p)
    local c = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetSize(CARD_W, 52)
    if c.SetBackdrop then pcall(c.SetBackdrop, c, BD) end
    c.bar = c:CreateTexture(nil, "ARTWORK"); c.bar:SetPoint("TOPLEFT", 1, -1); c.bar:SetPoint("BOTTOMLEFT", 1, 1); c.bar:SetWidth(4)
    c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormal"); c.title:SetPoint("TOPLEFT", 14, -8); c.title:SetJustifyH("LEFT")
    c.code = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); c.code:SetPoint("LEFT", c.title, "RIGHT", 8, 0)
    c.tag = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); c.tag:SetPoint("LEFT", c.code, "RIGHT", 10, 0)
    c.names = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.names:SetPoint("TOPLEFT", 14, -28)
    c.names:SetWidth(CARD_W - 130); c.names:SetJustifyH("LEFT")
    if c.names.SetWordWrap then c.names:SetWordWrap(true) end
    c.go = btn(c, L("过去", "Go"), 84, 24, "normal", function()
        if not (LH.PickHelper(c.list) or LH.PickHelper(c.farList)) then return end
        local who, why, detail = LH.AskChain(c.list, c.farList, c.z)
        okMsg(who ~= nil, why, string.format(L("已请 %s 拉你过去：收到邀请后请手动点「接受」进队；%d 秒没邀请会自动换人", "Asked %s - click Accept when invited; auto-asks someone else after %d sec"), tostring(who), LH.ACCEPT_WIN), detail)
        p.refreshNow()
    end)
    c.go:SetPoint("RIGHT", -10, 0)
    c.go:SetScript("OnEnter", function(self) askTip(self, c.list, c.farList, L("这层没有公会会员", "Nobody on this layer")) end)
    c.go:SetScript("OnLeave", hideTip)
    return c
end

function ns.BuildPanel(p)
    local scroll, body = ns.Scroll(p, 12, -52, 622, 420)
    p.scroll = scroll
    p.body = body
    local y = -4
    p.me = body:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    p.me:SetPoint("TOPLEFT", 12, y); p.me:SetJustifyH("LEFT")
    p.meCode = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); p.meCode:SetPoint("LEFT", p.me, "RIGHT", 8, -1)
    y = y - 24
    p.meHint = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.meHint:SetPoint("TOPLEFT", 12, y); p.meHint:SetWidth(CARD_W); p.meHint:SetJustifyH("LEFT")
    y = y - 24
    p.hop = btn(body, L("我想换一层", "Switch layer"), 150, 30, "primary", function()
        local ok, why, detail = LH.Request(nil)
        okMsg(ok, why, ns.LayerOrb.SENT(), detail)
        p.refreshNow()
    end)
    p.hop:SetPoint("TOPLEFT", 12, y)
    p.hopSt = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p.hopSt:SetPoint("LEFT", p.hop, "RIGHT", 12, 0); p.hopSt:SetWidth(CARD_W - 316); p.hopSt:SetJustifyH("LEFT")
    p.ahBtn = btn(body, "", 140, 24, nil, function()
        ns.LayerOrb.ToggleAuto()
    end)
    p.ahBtn:SetPoint("TOPRIGHT", body, "TOPLEFT", 12 + CARD_W, y - 3)
    p.ahBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L("单人时自动邀请向你求助的公会会员和同图玩家。", "Automatically invite guild and public requests when solo."), 1, 1, 1, true)
        GameTooltip:AddLine(L("组队、排队、战斗和副本中暂停自动邀请。", "Paused while grouped, queued, in combat or in instances."), 0.7, 0.85, 1, true)
        GameTooltip:Show()
    end)
    p.ahBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.hopSt:SetWordWrap(true)
    p.hopSt:SetHeight(34)
    y = y - 36
    p.gHd = body:CreateFontString(nil, "OVERLAY", "GameFontNormal"); p.gHd:SetPoint("TOPLEFT", 12, y)
    y = y - 20
    p.cardsY = y
    p.cards = {}
    for i = 1, MAX_CARDS do p.cards[i] = mkCard(body, p); p.cards[i]:Hide() end
    p.unknown = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); p.unknown:SetWidth(CARD_W); p.unknown:SetJustifyH("LEFT")
    p.oHd = body:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.oHd:SetText(L("别的图的公会会员", "Guildmates on other maps"))
    p.oSub = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); p.oSub:SetWidth(CARD_W); p.oSub:SetJustifyH("LEFT")
    p.oSub:SetText(L("层码按地图各算各的，看不出他们在你这里的第几层；但进他的队就到他那层，所以一样能拉你换层", "Layer codes differ per map, so their layer here is unknown - but joining their group still moves you to their layer"))
    p.oRows = {}
    for i = 1, 4 do
        local r = CreateFrame("Frame", nil, body, BackdropTemplateMixin and "BackdropTemplate" or nil); r:SetSize(CARD_W, 30)
        if r.SetBackdrop then
            pcall(r.SetBackdrop, r, BD)
            r:SetBackdropColor(0.06, 0.06, 0.08, 0.88); r:SetBackdropBorderColor(0.28, 0.28, 0.30, 0.9)
        end
        r.bar = r:CreateTexture(nil, "ARTWORK"); r.bar:SetPoint("TOPLEFT", 1, -1); r.bar:SetPoint("BOTTOMLEFT", 1, 1); r.bar:SetWidth(4)
        r.bar:SetColorTexture(0.55, 0.55, 0.60, 1)
        r.t = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.t:SetPoint("LEFT", 14, 0); r.t:SetWidth(CARD_W - 120); r.t:SetJustifyH("LEFT")
        r.b = btn(r, L("请他们拉我", "Ask to pull"), 96, 22, "normal", function()
            if not LH.PickHelper(r.list) then return end
            local who, why, detail = LH.AskChain(nil, r.list)
            okMsg(who ~= nil, why, string.format(L("已请 %s 拉你：收到邀请后请手动点「接受」进队；%d 秒没邀请会自动换人", "Asked %s to invite you - click Accept manually; auto-asks someone else after %d sec"), tostring(who), LH.ACCEPT_WIN), detail)
            p.refreshNow()
        end)
        r.b:SetPoint("RIGHT", -10, 0)
        r.b:SetScript("OnEnter", function(self) askTip(self, r.list, nil, "") end)
        r.b:SetScript("OnLeave", hideTip)
        r:Hide()
        p.oRows[i] = r
    end
    p.empty = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); p.empty:SetWidth(CARD_W); p.empty:SetJustifyH("LEFT")

    p.bHd = body:CreateFontString(nil, "OVERLAY", "GameFontNormal"); p.bHd:SetText(L("做任务推荐", "Quest tip"))
    p.bNote = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); p.bNote:SetWidth(CARD_W - 110); p.bNote:SetJustifyH("LEFT")
    p.bGo = btn(body, L("换过去", "Go"), 84, 22, "normal", function()
        if not p.bestZ then return end
        local ok, why, detail = LH.Request(p.bestZ)
        okMsg(ok, why, L("已求助那一层的公会会员 / 插件用户，收到邀请后请手动点「接受」", "Asked helpers on that layer - click Accept when invited"), detail)
        p.refreshNow()
    end)
    p.sHd = body:CreateFontString(nil, "OVERLAY", "GameFontNormal"); p.sHd:SetText(L("设置（都能关）", "Settings"))
    p.checks = {}
    local D = LY.DB
    local function own(k)
        return function(v)
            LY.SetAuto(k, v)
            LY.Beat(true)
            p.refreshNow()
        end
    end
    local function offGet(k) return function() return D()[k] ~= false end end
    local function offSet(k) return function(v) if v then D()[k] = nil else D()[k] = false end end end
    p.checks[1] = check(body, 10, 0, L("愿意帮助其他玩家换层", "Help others switch layers"),
        function() return D().helper end, function(v) LH.SetHelper(v); p.refreshNow() end)
    p.checks[2] = check(body, 310, 0, L("换层求助自动拉（没组队时）", "Auto-invite requests when solo"),
        function() return D().autoHelp end, own("autoHelp"))
    p.checks[3] = check(body, 10, 0, L("换层成功后自动退队", "Leave the group after a move"),
        function() return D().autoLeave end, own("autoLeave"))
    p.checks[4] = check(body, 310, 0, L("会长 / 官员的组队邀请自动接受", "Auto-accept leader / officer invites"),
        function() return D().autoAccept end, own("autoAccept"))
    p.checks[#p.checks + 1] = check(body, 10, 0, L("加入公共频道（关了只和公会会员互通）", "Join public channel (off = guild only)"),
        function() return D().pub end, function(v) LY.SetPub(v); p.refreshNow() end)
    p.checks[#p.checks + 1] = check(body, 10, 0, L("别人求我拉他换层时弹框问", "Prompt when someone asks to join my layer"),
        offGet("hopPop"), LH.SetPop)
    p.checks[#p.checks + 1] = check(body, 10, 0, L("在屏幕上方显示换层和求助结果", "Show layer changes and request results"),
        offGet("flash"), offSet("flash"))
    p.checks[#p.checks + 1] = check(body, 10, 0, L("集合时提示「你和会长不在同一层」", "Bar when I'm not on the leader's layer (gathering)"),
        offGet("leadBar"), LG.SetBarOn)
    table.insert(p.checks, 1, check(body, 10, 0, L("开启位面识别和公会共享", "Layer detection and guild sharing"),
        function() return D().on end, function(v) LY.SetEnabled(v); p.refreshNow() end))
    ns.LayerOrb.MountCheck(p)
    p.checks[#p.checks + 1] = check(body, 10, 0, L("左键点击小球直接求助换层", "Left-click the orb to request a move"),
        function() return D().orbClick end, function(v) D().orbClick = v end)
    p.refreshNow = function() LY.dirty = true; if p.refreshView then p.refreshView() end end
    p.refreshView = function()
        local m, z = LY.Mine()
        if not D().on or LY.InInstance() then
            p.me:SetText(D().on and L("副本内暂停识别", "Detection paused in instances") or L("位面识别已关闭", "Layer detection off"))
            p.meHint:SetText(D().on and L("离开副本后会自动恢复。", "Resumes when you leave.") or L("点击右上角的设置可重新开启。", "Click Settings to turn detection on."))
        elseif m and z then
            p.me:SetText(ns.EnSafe(string.format(L("我现在：%s · %s层码 %s|r", "Me: %s - %scode %s|r"), LY.MapName(m), hex(LY.Color(z)), LY.Tail(z))))
            p.meCode:SetText("")
            p.meHint:SetText("|cff999999" .. L("请在同一张地图上比较层码。", "Compare codes on the same map.") .. "|r")
        else
            p.me:SetText(ns.EnSafe(string.format(L("我现在：%s · 还没认出在哪层", "Me: %s - layer unknown"), LY.MapName(m))))
            p.meCode:SetText("")
            p.meHint:SetText("|cffffcc00" .. L("鼠标指一下附近任意一只 NPC / 怪就能认出你在哪层", "Mouse over any nearby NPC to read your layer") .. "|r")
        end
        local why = LH.Blocked()
        local pend, last = LH.pending, LH.last
        local tn = GetTime and GetTime() or 0
        if pend and pend.joinedAt then
            local who = (pend.leader or pend.helper) and tostring(pend.leader or pend.helper):gsub("%-.*$", "") or askWho()
            local left = math.max(0, math.ceil(LH.CONFIRM - (tn - pend.joinedAt)))
            p.hopSt:SetText("|cffffcc00" .. string.format(L("已进 %s 的队，确认中（%d 秒）。请指向 NPC。", "Joined %s. Checking (%ds). Mouse over an NPC."), who, left) .. "|r")
        elseif pend and StaticPopup_Visible and StaticPopup_Visible("PARTY_INVITE") and LH.ctx and LH.ctx.miss then
            p.hopSt:SetText("|cffffcc00" .. string.format(L("收到 %s 的组队邀请：请手动点击邀请框的「接受」换层", "Invited by %s - click Accept on the invite popup"), tostring(LH.ctx.miss)) .. "|r")
        elseif pend and tn - pend.t < LH.ACCEPT_WIN then
            local who = pend.helper and tostring(pend.helper):gsub("%-.*$", "") or askWho()
            p.hopSt:SetText("|cffffcc00" .. string.format(L("等 %s 邀请你（还剩 %d 秒）", "Waiting for %s to invite you (%ds)"), who, math.max(0, math.ceil(LH.ACCEPT_WIN - (tn - pend.t)))) .. "|r")
        elseif last and tn - last.t < 120 then
            p.hopSt:SetText((last.ok and "|cff33ff66" or "|cffff7766") .. ((LH.LastText and LH.LastText()) or last.text) .. "|r")
        else
        p.hopSt:SetText(why and ((why == "pending" and "|cffffcc00" or "|cff999999") .. (WHY[why] or why) .. (why == "cooldown" and ("（" .. LH.CooldownLeft() .. " 秒）") or "") .. "|r")
            or ("|cff33ff66" .. L("可以求助：别的层的公会会员会拉你过去", "Ready") .. "|r"))
        end
        p.hop:SetEnabled(not why or why == "confirming" or why == "ingroup")
        local ah = ns.LayerOrb.AutoOn()
        p.ahBtn:SetText(ah and L("|cff33ff66自动帮别人：开|r", "|cff33ff66Auto-help: ON|r") or L("|cff999999自动帮别人：关|r", "|cff999999Auto-help: OFF|r"))
        for _, cb in ipairs(p.checks) do cb:SetChecked(cb.get() and true or false) end

        local _, _, groups, unknown = (LH.GuildByLayer or function() return nil, nil, {}, {} end)()
        local farPeers = LH.GuildElsewhere and LH.GuildElsewhere() or {}
        local farByZ = {}
        for _, peer in ipairs(farPeers) do
            peer._zz = (m and peer.z) and LY.XOnMap(peer.m, peer.z, m) or nil
            if peer._zz then farByZ[peer._zz] = farByZ[peer._zz] or {}; table.insert(farByZ[peer._zz], peer) end
        end
        p.gHd:SetText(ns.EnSafe(string.format(L("%s 的位面（装了插件的公会会员）", "Layers in %s (guildmates with the addon)"), LY.MapName(m))))
        local y = p.cardsY
        local shownG = {}
        for _, g0 in ipairs(groups) do
            if g0.mine or #g0.members > 0 or #(farByZ[g0.z] or {}) > 0 then shownG[#shownG + 1] = g0 end
        end
        for i, c in ipairs(p.cards) do
            local g = shownG[i]
            if g then
                local col = LY.Color(g.z)
                local n = #g.members + (g.mine and 1 or 0)
                c.title:SetText(string.format("%s%s|r  |cffcccccc%d %s|r", hex(col), g.name, n, L("人", "")))
                c.code:SetText("")
                c.tag:SetText(g.mine and ("|cff33ff66" .. L("你在这里", "You are here") .. "|r")
                    or ((g.known and #g.members == 0) and ("|cff888888" .. L("你来过 · 现在没有公会会员", "visited - no guildmates now") .. "|r") or ""))
                c.bar:SetColorTexture(col[1], col[2], col[3], 1)
                if c.SetBackdropColor then
                    if g.mine then c:SetBackdropColor(col[1] * 0.18, col[2] * 0.18, col[3] * 0.18, 0.92); c:SetBackdropBorderColor(col[1], col[2], col[3], 0.9)
                    else c:SetBackdropColor(0.06, 0.06, 0.08, 0.88); c:SetBackdropBorderColor(0.28, 0.28, 0.30, 0.9) end
                end
                local parts, helper = {}, nil
                if g.mine then parts[1] = "|cff33ff66" .. L("我", "me") .. "|r" end
                local shown = 0
                for _, peer in ipairs(g.members) do
                    if shown < 6 then
                        parts[#parts + 1] = classHex(peer.cl) .. peer.name .. "|r" .. (peer.lv and ("|cff999999 " .. peer.lv .. "|r") or "")
                            .. (peer.party and ("|cff66ccff " .. L("同队", "party") .. "|r") or "") .. peerNote(peer)
                            .. ((peer.hc or 0) > 0 and ("|cff888888 · " .. string.format(L("帮过 %d 次", "helped %d"), peer.hc) .. "|r") or "")
                        shown = shown + 1
                    end
                    if not helper and peer.hp then helper = peer.name end
                end
                if #g.members > shown then parts[#parts + 1] = string.format("|cff999999" .. L("等 %d 人", "+%d more") .. "|r", #g.members - shown) end
                local fl = farByZ[g.z] or {}
                if #fl > 0 then
                    local cnt, order = {}, {}
                    for _, peer in ipairs(fl) do
                        if not cnt[peer.m] then cnt[peer.m] = 0; order[#order + 1] = peer.m end
                        cnt[peer.m] = cnt[peer.m] + 1
                    end
                    local seg = {}
                    for k = 1, math.min(3, #order) do seg[k] = LY.MapName(order[k]) .. " " .. cnt[order[k]] end
                    parts[#parts + 1] = "|cff888888" .. L("别的图也在这层：", "Also on this layer: ") .. table.concat(seg, "、") .. "|r"
                end
                c.list, c.z = (not g.mine) and g.members or {}, g.z
                c.farList = (not g.mine) and fl or {}
                local anyHp = false
                for _, peer in ipairs(c.list) do if peer.hp then anyHp = true end end
                for _, peer in ipairs(c.farList) do if peer.hp then anyHp = true end end
                if c.go.SetText then c.go:SetText(anyHp and L("过去", "Go") or L("请他帮忙", "Ask")) end
                if g.mine and #parts == 1 then parts[2] = "|cff888888" .. L("这层暂时没有别的公会会员", "no other guildmates on this layer yet") .. "|r" end
                c.names:SetText(ns.EnSafe(table.concat(parts, "   ")))
                c.helper = (not g.mine) and (helper or (g.members[1] and g.members[1].name) or (fl[1] and fl[1].name)) or nil
                local canGo = not g.mine and (#c.list + #c.farList) > 0
                c.go:SetShown(canGo)
                c.go:SetEnabled(canGo and not why)
                local h = math.max(52, 36 + (tonumber(c.names:GetStringHeight()) or 14))
                c:SetHeight(h)
                c:ClearAllPoints(); c:SetPoint("TOPLEFT", p.body, "TOPLEFT", 12, y)
                c:Show()
                y = y - h - 6
            else
                c.helper = nil
                c:Hide()
            end
        end
        if #unknown > 0 then
            local names = {}
            for k = 1, math.min(8, #unknown) do names[k] = unknown[k].name end
            p.unknown:SetText(string.format(L("还没认出层（%d 人）：%s", "Layer unknown (%d): %s"), #unknown, table.concat(names, "、")))
            p.unknown:ClearAllPoints(); p.unknown:SetPoint("TOPLEFT", p.body, "TOPLEFT", 14, y); p.unknown:Show()
            y = y - 20
        else p.unknown:Hide() end
        local others = 0
        for _, g in ipairs(groups) do others = others + #g.members end
        local onlyMe = others == 0
        local diag = #LY.Peers("guild") == 0 and L("最近 2 分钟没收到任何公会会员的位面信号：对方要是 0.7.0、并且在线。", "No guildmate layer signals in the last 2 min (they need 0.7.0 and be online).") or ""
        p.empty:SetText(L("同图还没有其他公会会员（公会会员也装了插件、指过一只怪才看得到）。", "No other guildmates on this map yet. ") .. diag)
        p.empty:SetShown(onlyMe and #unknown == 0)
        if p.empty:IsShown() then
            p.empty:ClearAllPoints(); p.empty:SetPoint("TOPLEFT", p.body, "TOPLEFT", 14, y)
            y = y - math.max(14, tonumber(p.empty:GetStringHeight()) or 14) - 10
        end

        local byMap, far = {}, {}
        local myZ = LY.Confirmed() and select(2, LY.Mine()) or nil
        for _, peer in ipairs(farPeers) do
            local st = (peer._zz and myZ and peer._zz == myZ) and "same" or (peer._zz and ("z" .. peer._zz)) or "?"
            local key = tostring(peer.m) .. "|" .. st
            if st ~= "?" then key = nil end
            local e = key and byMap[key]
            if key and not e then e = { m = peer.m, st = st, zz = peer._zz, list = {} }; byMap[key] = e; far[#far + 1] = e end
            if e then e.list[#e.list + 1] = peer end
        end
        local rank = function(e) return e.st == "same" and 2 or (e.st == "?" and 1 or 0) end
        table.sort(far, function(a, b)
            if rank(a) ~= rank(b) then return rank(a) < rank(b) end
            return a.m < b.m
        end)
        p.oHd:SetShown(#far > 0); p.oSub:SetShown(#far > 0)
        if #far > 0 then
            y = y - 8
            p.oHd:ClearAllPoints(); p.oHd:SetPoint("TOPLEFT", p.body, "TOPLEFT", 12, y); y = y - 18
            p.oSub:ClearAllPoints(); p.oSub:SetPoint("TOPLEFT", p.body, "TOPLEFT", 14, y)
            y = y - math.max(12, tonumber(p.oSub:GetStringHeight()) or 12) - 6
        end
        for i, r in ipairs(p.oRows) do
            local e = far[i]
            if e then
                r.list = e.list
                r.who = e.list[1].name
                local names = {}
                for k = 1, math.min(4, #e.list) do
                    local pe = e.list[k]
                    names[k] = classHex(pe.cl) .. pe.name .. "|r" .. ((pe.hc or 0) > 0 and ("|cff888888 · " .. string.format(L("帮过 %d 次", "helped %d"), pe.hc) .. "|r") or "")
                end
                local tag = ""
                if e.st == "same" then tag = "|cff888888" .. L("和你同层", "same layer as you") .. "|r  "
                elseif e.zz then tag = hex(LY.Color(e.zz)) .. LY.LayerName(m, e.zz) .. "|r  " end
                r.t:SetText(ns.EnSafe(string.format("|cffffd100%s|r  %s|cffcccccc%d %s|r  %s%s", LY.MapName(e.m), tag, #e.list, L("人", ""),
                    table.concat(names, "、"), #e.list > 4 and ("|cff999999 " .. string.format(L("等 %d 人", "+%d"), #e.list - 4) .. "|r") or "")))
                if r.b.SetText then r.b:SetText(e.st == "same" and L("和你同层", "Same layer") or L("请他们拉我", "Ask to pull")) end
                r.b:SetEnabled(e.st ~= "same" and not why and true or false)
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", p.body, "TOPLEFT", 12, y); r:Show()
                y = y - 34
            else
                r.who = nil; r:Hide()
            end
        end

        if ns.LayerPub then y = ns.LayerPub.Refresh(p, y, m, why) end

        y = y - 8
        p.bHd:ClearAllPoints(); p.bHd:SetPoint("TOPLEFT", p.body, "TOPLEFT", 12, y)
        local _, best = (LH.Current or function() end)()
        p.bestZ = best and best.z or nil
        if best then
            p.bNote:SetText(ns.EnSafe(string.format(L("建议换到 %s：那层你的任务怪多（%d 只）、抢的人少（同任务 %d 人）", "Try %s: more of your quest mobs (%d), fewer competitors (%d)"),
                LY.LayerName(m, best.z), best.T, best.C)))
        else
            p.bNote:SetText("|cff999999" .. L("现在这层就行（没有明显更好的层）。只看任务怪，不管采集 / 稀有 / 首领。", "Your layer is fine for your quests right now.") .. "|r")
        end
        p.bNote:ClearAllPoints(); p.bNote:SetPoint("TOPLEFT", p.body, "TOPLEFT", 14, y - 20)
        p.bGo:ClearAllPoints(); p.bGo:SetPoint("TOPLEFT", p.body, "TOPLEFT", 12 + CARD_W - 84, y - 16)
        p.bGo:SetShown(best ~= nil and not why)
        y = y - 48
        p.sHd:ClearAllPoints(); p.sHd:SetPoint("TOPLEFT", p.body, "TOPLEFT", 12, y)
        y = y - 20
        for k, cb in ipairs(p.checks) do
            local row = math.floor((k - 1) / 2)
            cb:ClearAllPoints(); cb:SetPoint("TOPLEFT", p.body, "TOPLEFT", (k % 2 == 1) and 10 or 310, y - row * 24)
        end
        y = y - math.ceil(#p.checks / 2) * 24 - 4
        if p.body.SetHeight then p.body:SetHeight(-y + 8) end
        p.contentBottom = y
    end
    LY.OnTick(function()
        if not p:IsShown() then return end
        if LY.dirty or LH.pending or (LH.CooldownLeft and LH.CooldownLeft() > 0) then LY.dirty = false; p.refreshView() end
    end)
    LG.page = p
    ns.LayerPub.Calm(p)
end
