local _,M=...
local W,u=M.W,M.ui
local B={buttons={},rows={},world="大脚世界频道"}
M.ChannelBar=B
local public={
    ["综合"]={"综合","綜合","General"},["交易"]={"交易","Trade"},
    ["寻求组队"]={"寻求组队","尋求組隊","LookingForGroup"},[B.world]={B.world},
}
local entries={
    {"说","SAY",W.white},{"喊","YELL",{1,.46,.38}},{"会","GUILD",{.51,.92,.54}},
    {"队","PARTY",{.40,.83,1}},{"团","RAID",{1,.65,.27}},{"副","INSTANCE_CHAT",{1,.75,.44}},
    {"密","WHISPER",{1,.58,.90}},{"综","综合",W.gold},{"交","交易",W.gold},
    {"寻","寻求组队",{.46,.84,.72}},{"世",B.world,W.mint},
}
function B:isPublic(name) return public[name]~=nil end
local function resolve(key)
    if not public[key] then return M.db.threads[key] end
    local match
    for id in pairs(M.joined) do
        local t=M.db.threads[id]
        for _,base in ipairs(public[key]) do
            local name=t.name:lower()
            if name==base:lower() then return t end
            if key~=B.world and name:sub(1,#base)==base:lower() and name:sub(#base+1):match("^%s+%-%s+") then
                if match then return nil,"有多个同名频道，请从「…」选择" end
                match=t
            end
        end
    end
    return match
end

local function open(t)
    M.openCompact(t)
end

local function subscribe(frame,name)
    if not frame then return end
    if M.read(frame.ContainsChannel,frame,name) then return end
    if type(frame.channelList)=="table" then
        for _,entry in pairs(frame.channelList) do
            if M.clean(entry)==name then return end
        end
    end
    local add=frame.AddChannel or ChatFrame_AddChannel
    if add then pcall(add,frame,name) end
end

-- The in-game /chatlist command uses ListChannelByName. Keep its roster out
-- of history and only request it on an explicit right click, never at login.
function B:syncWorld()
    if resolve(self.world) then subscribe(DEFAULT_CHAT_FRAME or ChatFrame1,self.world) end
    local now=GetTime()
    if self.lastQuery and now-self.lastQuery<5 then return end
    self.lastQuery=now
    local ok,result
    if type(ListChannelByName)=="function" then ok,result=pcall(ListChannelByName,self.world) end
    if not ok or M.clean(result)==false then
        M.print("请在游戏输入 /chatlist "..self.world)
        return
    end
    C_Timer.After(0.6,function()
        M.scanChannels(true)
        M.invalidate()
    end)
end

local function joining(request,status)
    if request.name==B.world then
        B.joinStatus=status
        M.invalidate(true)
    end
end

local function failed(request,reason)
    if B.pending~=request then return end
    B.pending=nil
    joining(request,reason)
    if request.name==B.world then
        B.offerJoin=true
        if not M.db.hidden and M.current().name==B.world then return end
    end
    if M.groupName(request.name) then M.invalidate(true) end
    M.print(request.name.." · "..reason)
end

local failures={
    WRONG_PASSWORD="频道需要正确的密码",BANNED="当前角色被禁止加入",
    INVALID_NAME="游戏未接受该频道名称",NOT_MEMBER="未加入频道，请重试",
    THROTTLED="请求过于频繁，请稍后重试",CHANNEL_FULL="频道人数已满",
    TOO_MANY_CHANNELS="已达到频道数量上限",YOU_LEFT="已离开频道",
}
function B:notice(code,_,language,display,other,flags,zone,index,base)
    local req=self.pending
    code,base,display=M.clean(code),M.clean(base),M.clean(display)
    if type(base)~="string" or base=="" then
        base=type(display)=="string" and display:gsub("^%d+%.%s*","")
    end
    if M.worldName(base) then
        self.worldNotice=code
        if code=="NOT_MEMBER" and req and req.probing then return end
        if self.repair and code=="YOU_LEFT" then
            self.repair.left=true
            M.worldHint=nil
            return
        end
        if code=="NOT_MEMBER" or code=="YOU_LEFT" or code=="BANNED" then
            M.worldHint=nil
            self.worldRejected=true
            self.joinStatus="游戏提示未加入，点击重新加入"
        elseif code=="YOU_JOINED" then
            self.worldRejected,self.joinStatus=nil,nil
        end
    end
    if not req then return end
    if M.groupName(req.name) and type(base)=="string" and base:lower()==req.name:lower() then base=req.name end
    if base~=req.name and not (req.name==self.world and M.worldName(base)) then return end
    if failures[code] then failed(req,failures[code]) end
end

local function join(name,query)
    if B.repair then return end
    if B.pending then
        if B.pending.name~=name then M.print("正在等待游戏确认加入频道。") end
        return
    end
    local frame=DEFAULT_CHAT_FRAME or ChatFrame1
    local request={name=name,frame=frame,query=query}
    B.pending=request
    if name==B.world then B.offerJoin=nil end
    if name==B.world and query and M.worldInactive then
        request.probing=true
        B:syncWorld()
        request.query=nil
    end
    if frame and name==B.world and M.worldInactive then
        -- Forever may retain the zone slot as disabled between reloads.
        -- Try the native window subscription before submitting a new join.
        subscribe(frame,name)
        M.scanChannels()
        if B.pending~=request then return end
    end
    if not frame or not JoinPermanentChannel then
        failed(request,"请在游戏输入 /join "..name)
        return
    end
    joining(request,"正在加入，等待游戏确认…")
    local ok,result=pcall(JoinPermanentChannel,name,nil,M.read(frame.GetID,frame) or 1,1)
    if B.pending~=request then return end
    if not ok or M.clean(result)==false then
        failed(request,"游戏未接受申请，可用 /join "..name)
        return
    end
    if name~=B.world then M.print("正在加入「"..name.."」。") end
    -- One submission, bounded read-only checks even if no roster event arrives.
    M.scanChannels()
    C_Timer.After(0.6,function() if B.pending==request then M.scanChannels() end end)
    C_Timer.After(5,function()
        if B.pending~=request then return end
        M.scanChannels()
        failed(request,M.worldInactive and name==B.world and "发言未激活，可用 /join "..name or "未确认加入，可用 /join "..name)
    end)
end

-- A disabled slot may survive both /reload and /join. Only the explicit
-- confirmation in the repair dialog can leave a channel, always by full name.
function B:canReconnect()
    return self.offerJoin and M.worldInactive and M.worldLookup==M.worldInactive
        and not M.worldReverse and not M.worldIssue and not M.joined["ch:"..self.world]
        and not self.worldRejected and not self.pending and not self.repair
        and type(LeaveChannelByName)=="function" and type(JoinPermanentChannel)=="function"
end

-- Only offer the exact name seen in a recent inbound event. The slash
-- command treats the text after a space as a password, so a full label
-- cannot be requested by filling "/join ..." in the editor.
function B:layerCandidate()
    local hint=M.worldHint
    if not self:canReconnect() or type(JoinTemporaryChannel)~="function"
        or not hint or hint.slot~=M.worldInactive or GetTime()-hint.time>180
        or type(M.worldZone)~="number" or hint.number or not hint.base
        or not hint.base:match("^"..self.world.." %d+$") or self.layerProbe then return end
    return hint.base
end

function B:connectLayer(slot,label)
    local t=M.current()
    if not t or t.name~=self.world or t.kind~="CHANNEL" or not u.root:IsVisible() then return end
    M.scanChannels()
    local frame=DEFAULT_CHAT_FRAME or ChatFrame1
    if not frame or not label or label~=self:layerCandidate() or M.worldInactive~=slot
        or M.read(InCombatLockdown) or M.Dock.live or M.read(u.worldDraft.IsInIMECompositionMode,u.worldDraft) then
        u.status:SetText("频道状态已变或正在战斗，未操作")
        M.invalidate()
        return
    end
    local req={name=self.world,frame=frame,layer=label}
    self.pending,self.offerJoin=req,nil
    -- This option never leaves the original entry or posts the draft.
    self.layerProbe={name=label,zone=M.worldZone}
    local kind=M.read(JoinTemporaryChannel,label,nil,M.read(frame.GetID,frame) or 1,false)
    if self.pending~=req then return end
    if not kind then
        failed(req,"游戏未接受完整频道名，草稿保留")
        return
    end
    joining(req,"等待带编号的大脚世界来信")
    u.status:SetText("草稿保留，不自动发言")
    M.scanChannels(true)
    C_Timer.After(12,function()
        if B.pending~=req then return end
        M.scanChannels(true)
        failed(req,"未收到可核对的新编号，草稿保留")
    end)
end

function B:confirmReconnect(slot)
    local t=M.current()
    if not t or t.name~=self.world or t.kind~="CHANNEL" or not u.root:IsVisible() then return end
    M.scanChannels()
    if not self:canReconnect() or M.worldInactive~=slot or M.read(InCombatLockdown)
        or M.Dock.live or M.read(u.worldDraft.IsInIMECompositionMode,u.worldDraft) then
        u.status:SetText("状态已变化或正在战斗，未退出")
        M.invalidate()
        return
    end
    local req={}
    self.repair=req
    local ok,result=pcall(LeaveChannelByName,self.world)
    if not ok or M.clean(result)==false then
        self.repair=nil
        u.status:SetText("游戏未接受重连请求")
        return
    end
    M.worldHint=nil
    self.joinStatus="正在重连大脚世界频道…"
    M.invalidate()
    local function check(final)
        if B.repair~=req then return end
        M.scanChannels()
        if M.joined[t.id] then
            B.repair=nil
            B.joinStatus=nil
        elseif req.left or not M.worldInactive or final then
            B.repair=nil
            B.worldRejected=nil
            join(B.world)
        end
        M.invalidate()
    end
    C_Timer.After(.5,function() check(false) end)
    C_Timer.After(2,function() check(true) end)
end

function B:joinIfMissing(t)
    if t.kind=="CHANNEL" and M.groupName(t.name) then
        M.scanChannels()
        if M.joined[t.id] then return false end
        join(t.name)
        M.invalidate(true)
        return true
    end
    if not public[t.name] then return false end
    if self.repair and t.name==self.world then return true end
    M.scanChannels()
    local live,err=resolve(t.name)
    if err then M.print(err) return true end
    if live then return false end
    if t.name==self.world and M.worldIssue then M.print(M.worldIssue) return true end
    if t.name==self.world and self.offerJoin and M.db.native then
        M.nativeJoinWorld(t)
        return true
    end
    join(t.name)
    return true
end

function B:activate(key,mouse)
    self.menu:Hide()
    if key=="WHISPER" then
        if mouse=="RightButton" and M.Live.latestUnknown then
            return M.Live.open(M.Live.inbox,M.Live.latestUnknown.bn and "bn" or "character")
        end
        if mouse~="RightButton" and M.Live.unread(M.Live.inbox)>0 then return M.Live.open(M.Live.inbox) end
        local newest
        for _,t in pairs(M.db.threads) do
            if t.kind=="WHISPER" and M.Live.unread(t)>0 and not t.muted
                and (not newest or (t.seq or 0)>(newest.seq or 0)) then newest=t end
        end
        if mouse=="RightButton" and (M.lastWhisper or M.lastPeer) then
            local t=M.db.threads[M.lastWhisper] or (M.lastPeer and M.private(M.lastPeer))
            if t then open(t) end
        elseif newest then open(newest)
        else
            M.showWhispers()
        end
        return
    end
    if key=="GUILD" and mouse=="RightButton" then key="OFFICER" end
    if public[key] then M.scanChannels() end
    local t,err=resolve(key)
    if key==self.world and not t then
        local world=M.ensureWorld()
        if M.openCompact(world,true) then
            if not M.worldIssue and not M.Live.latest(world) then join(key,mouse=="RightButton") end
            if u.worldDraft:IsVisible() then u.worldDraft:SetFocus() end
        end
    elseif t then
        if key==self.world and mouse=="RightButton" then self:syncWorld() end
        open(t)
    elseif err then M.print(err)
    elseif public[key] then join(key) end
end

-- Notification priority and unread state are independent. One pass covers all
-- whispers, the alternate officer target and any additional numbered channels.
local chipKinds={WHISPER=true,PARTY=true,RAID=true,INSTANCE_CHAT=true,GUILD=true}
function B:counts()
    local counts={}
    local total=0
    if M.db.alerts then
        counts.WHISPER=M.Live.unread(M.Live.inbox)
        total=counts.WHISPER
        for id,t in pairs(M.db.threads) do
            local unread=M.Live.unread(t)
            if unread>0 and not t.muted then
                local k=t.kind
                -- Apply the shortcut's whitelist before rolling officers into
                -- the guild button or mapping numbered channels to their keys.
                if chipKinds[k] then total=total+unread end
                if k=="OFFICER" then k="GUILD"
                elseif k=="CHANNEL" then k=self.keys[id] or "other" end
                counts[k]=(counts[k] or 0)+unread
            end
        end
    end
    W.count(u.chip.badge,total)
    W.count(self.more.badge,counts.other or 0)
    for k,b in pairs(self.buttons) do
        W.count(b.badge,counts[k] or 0)
        local t=M.current()
        local active=M.compact and t and (t.kind==k or (k=="GUILD" and t.kind=="OFFICER")
            or self.keys[t.id]==k)
        W.color(b,W.active,active and 1 or 0)
        W.tint(b.text,active and W.mint or b.unavailable and W.subtle or W.white)
    end
    if self.menu:IsShown() then
        for _,b in ipairs(self.rows) do
            local t=b.thread
            W.count(b.badge,M.db.alerts and t and not t.muted and M.Live.unread(t) or 0)
        end
    end
end

function B:page(delta)
    local ids={}
    for n in pairs(M.byNumber) do ids[#ids+1]=n end
    table.sort(ids)
    self.pageNo=M.clamp((self.pageNo or 1)+delta,1,math.max(1,math.ceil(#ids/6)))
    for i,b in ipairs(self.rows) do
        local n=ids[(self.pageNo-1)*6+i]
        b.thread=n and M.db.threads[M.byNumber[n]]
        b:SetShown(not not b.thread)
        if b.thread then
            b.tip="#"..n.."  "..b.thread.name
            b.text:SetText("#"..n.."  "..M.chatTitle(b.thread))
            W.count(b.badge,M.db.alerts and not b.thread.muted and b.thread.unread or 0)
        end
    end
    self.label:SetText("已加入频道  "..self.pageNo.." / "..math.max(1,math.ceil(#ids/6)))
    self.prev:SetShown(self.pageNo>1)
    self.next:SetShown(#ids>self.pageNo*6)
    self.empty:SetShown(#ids==0)
end

function B:refresh()
    if not self.frame then return end
    if resolve(self.world) then self.joinStatus,self.offerJoin=nil,nil end
    local req=self.pending
    local joined=req and resolve(req.name)
    if req and M.groupName(req.name) then
        local id="ch:"..req.name:lower()
        joined=M.joined[id] and M.db.threads[id]
    end
    if joined then
        self.pending=nil
        if req.query then self:syncWorld()
        elseif not req.layer then subscribe(req.frame,req.name) end
        joining(req,nil)
        -- Only continue the original click while that conversation is still
        -- visible. Never take focus back from a different editor or draft.
        C_Timer.After(0,function()
            if M.current()~=joined or not u.root:IsVisible() or not M.joined[joined.id]
                or M.Overlay.selected or u.dialog:IsShown() or u.find:HasFocus()
                or u.search:HasFocus() or M.Dock.live then return end
            M.worldInput(joined)
            if u.worldDraft:IsVisible() then
                u.status:SetText("已确认，回车填入原生框")
                return
            end
            u.status:SetText("已加入，点击输入")
            if M.compact and not M.read(ChatEdit_GetActiveWindow or (ChatFrameUtil and ChatFrameUtil.GetActiveWindow))
                and not M.read(GetCurrentKeyBoardFocus) then M.focusInput() end
        end)
    end
    self.keys={}
    for _,v in ipairs(entries) do
        local key=v[2]
        local b=self.buttons[key]
        local t,err=resolve(key)
        if key=="WHISPER" then
            b.tip="私聊列表  ·  右键回复最近来信"
        elseif public[key] then
            if t then self.keys[t.id]=key end
            self.keys["ch:"..key:lower()]=key
            b.text:SetText((not t and not err and "+" or "")..v[1])
            b.tip=err or (t and ("#"..M.joined[t.id].."  "..t.name) or ("点击加入"..key))
            if key==self.world and t then b.tip=b.tip.."  ·  右键同步并查询成员" end
            b.unavailable=not t
            W.tint(b.text,b.unavailable and W.subtle or W.white)
        else
            b.tip=t.name..(key=="GUILD" and "  ·  右键官员频道" or "")
        end
    end
    if self.menu:IsShown() then self:page(0) end
end

-- Bar and UIParent share coordinates. Reserve the eight units above the
-- buttons occupied by unread badges, including when the count is still zero.
local edge,badgeHeight,brandWidth=6,8,101
B.badgeHeight=badgeHeight

-- Only the strip fades. Its parent is a transparent, mouse-free anchor for
-- the composer, loot and menus, so those windows never resize on hover.
local function cancelLeave()
    if B.leaveTimer then B.leaveTimer:Cancel() B.leaveTimer=nil end
    B.leaveToken=nil
end

local function settle(target)
    B.startTime=nil
    B.target=target
    B.strip:SetAlpha(target)
    B.strip:SetShown(target==1)
end

local function fadeTo(target)
    if B.target==target then return end
    if not B.fade then settle(target) return end
    local from=B.target
    local now=GetTime()
    if B.startTime then
        -- Reverse in flight from the current opacity, not from an endpoint.
        local progress=M.clamp((now-B.startTime)/B.duration,0,1)
        from=B.from+(B.target-B.from)*progress
        B.fade:Stop()
    end
    if from==target then settle(target) return end
    B.from,B.target,B.startTime=from,target,now
    B.duration=math.max(.03,math.abs(target-from)*(target==1 and .18 or .28))
    B.opacity:SetFromAlpha(from)
    B.opacity:SetToAlpha(target)
    B.opacity:SetDuration(B.duration)
    B.strip:SetAlpha(from)
    B.strip:Show()
    B.fade:Play()
end

local function reveal()
    if B.style~="hover" or not B.frame:IsVisible() then return end
    cancelLeave()
    fadeTo(1)
end

local function canFold()
    return B.style=="hover" and B.frame:IsVisible() and not B.hovered
        and not B.dragging and not B.menu:IsShown()
        and not (M.TeamTools and M.TeamTools.panel:IsShown())
end

local function delayFold()
    if not canFold() or B.target~=1 or B.leaveToken then return end
    local token={}
    B.leaveToken=token
    local function finish()
        if B.leaveToken~=token then return end
        B.leaveToken,B.leaveTimer=nil,nil
        if canFold() then fadeTo(0) end
    end
    if C_Timer.NewTimer then B.leaveTimer=C_Timer.NewTimer(1,finish)
    else C_Timer.After(1,finish) end
end

local function watch(button)
    button:HookScript("OnEnter",function(self)
        B.hovered=self
        reveal()
    end)
    button:HookScript("OnLeave",function(self)
        if B.hovered==self then B.hovered=nil end
        delayFold()
    end)
end

local function resetStrip(style)
    cancelLeave()
    if B.fade then B.fade:Stop() end
    B.hovered,B.dragging,B.style=nil,nil,style
    settle(style=="always" and 1 or 0)
end

function B:popupSpace(preferAbove)
    local bar=self.frame
    local y=bar:GetBottom() or M.db.overlay.barY or 0
    local up=UIParent:GetHeight()-y-bar:GetHeight()-badgeHeight-2*edge
    local down=y-2*edge
    if up>=down or (preferAbove and up>=preferAbove) then return true,up,badgeHeight+edge end
    return false,down,-edge
end

function B:positionMenu()
    local up,_,gap=self:popupSpace()
    local p=self.menu
    p:ClearAllPoints()
    p:SetPoint(up and "BOTTOMRIGHT" or "TOPRIGHT",self.frame,up and "TOPRIGHT" or "BOTTOMRIGHT",0,gap)
end

-- After a UI change the original frame can be forbidden, detached or not
-- positioned yet. Use the independent screen anchor until layout settles.
function B:originalAnchor()
    local a=ChatFrame1 or DEFAULT_CHAT_FRAME
    if not a or M.read(a.IsForbidden,a) then return end
    local x,y,h=M.read(a.GetLeft,a),M.read(a.GetBottom,a),M.read(a.GetHeight,a)
    if type(x)=="number" and type(y)=="number" and type(h)=="number" and h>0 then
        return a,x,y+h
    end
end

function B:place(deferFeed)
    if not self.frame then return end
    local d=M.db.overlay
    local bar=self.frame
    local left=d.chip and brandWidth or 0
    local span=27
    local tools=d.bar and M.TeamTools and M.TeamTools:width() or 0
    local narrow=UIParent:GetWidth()<600
    local slot=UIParent:GetWidth()<510 and 18 or narrow and 21 or 25
    local cityWidth=narrow and slot or 35
    local markerWidth=narrow and slot or 35
    local extras=slot*(narrow and 2 or 3)+cityWidth+markerWidth
    if d.bar then
        tools=tools+extras
        span=M.clamp(math.floor((UIParent:GetWidth()-left-tools-36)/#entries),14,27)
    end
    bar:SetSize(left+(d.bar and #entries*span+tools+30 or 0)+6,30)
    if bar.SetClampRectInsets then bar:SetClampRectInsets(0,0,badgeHeight,0) end
    local maxY=math.max(0,UIParent:GetHeight()-bar:GetHeight()-badgeHeight)
    bar:ClearAllPoints()
    if d.barX and d.barY then
        local x=M.clamp(d.barX,0,UIParent:GetWidth()-bar:GetWidth())
        local y=M.clamp(d.barY,0,maxY)
        bar:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x,y)
    else
        local other=M.read(C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded,"ChatBarForever")
        local a=self:originalAnchor()
        local offset=other and not M.db.onlyMuge and 95 or 31
        if not a or not pcall(bar.SetPoint,bar,"BOTTOMLEFT",a,"TOPLEFT",4,offset) then
            bar:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",4,offset)
        end
    end
    self.nativeToggle.text:SetText(M.Visibility:label())
    if not d.bar then self.menu:Hide() end
    W.at(self.strip,left,0,bar:GetWidth()-left,30)
    local style=not d.bar and "off" or (d.chip and d.hoverBar~=false and "hover" or "always")
    if self.style~=style then resetStrip(style) end
    for i,v in ipairs(entries) do W.at(self.buttons[v[2]],3+(i-1)*span,3,span-1,24):SetShown(d.bar) end
    local x=3+#entries*span
    if M.TeamTools then M.TeamTools:place(x,d.bar) end
    local at=x+tools-extras
    self.markers.text:SetText(narrow and "柱" or "光柱")
    W.at(self.markers,at,3,markerWidth,24):SetShown(d.bar)
    at=at+markerWidth
    W.at(self.combat,at,3,slot,24):SetShown(d.bar)
    self.city.text:SetText(narrow and "路" or "问路")
    W.at(self.city,at+slot,3,cityWidth,24):SetShown(d.bar)
    W.at(self.emoji,at+slot+cityWidth,3,slot,24):SetShown(d.bar)
    W.at(self.actions,at+2*slot+cityWidth,3,slot,24):SetShown(d.bar and not narrow)
    W.at(self.more,x+tools,3,27,24):SetShown(d.bar)
    W.at(u.chip,0,0,brandWidth-2,30):SetShown(d.chip)
    bar:SetShown(d.bar or d.chip)
    if not deferFeed and M.LootFeed then M.LootFeed:refresh(true) end
    if self.menu:IsShown() then self:positionMenu() end
end

local function badge(b,x,y)
    local f=W.at(W.badge(b),x,y or -10,20,14)
    f.n:SetFont(GameFontNormal:GetFont(),9,"")
    f:SetFrameLevel(b:GetFrameLevel()+3)
    f:Hide()
    return f
end

function B:startDrag()
    if not M.db.hidden then M.rememberChatPosition() end
    self.dragging=true
    cancelLeave()
    self.frame:StartMoving()
end

function B:stopDrag()
    local bar=self.frame
    bar:StopMovingOrSizing()
    self.dragging=nil
    local d=M.db.overlay
    d.barX,d.barY=bar:GetLeft(),bar:GetBottom()
    if M.db.hidden then self:place() else M.place() end
    delayFold()
end

function B:build()
    local bar=W.frame(UIParent)
    self.frame=bar
    bar:EnableMouse(false)
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:SetFrameStrata("MEDIUM")
    local strip=W.round(W.frame(bar),10,W.dark,.95)
    self.strip=strip
    strip:EnableMouse(true)
    strip:Hide()
    if strip.CreateAnimationGroup then
        self.fade=strip:CreateAnimationGroup()
        if self.fade.SetToFinalAlpha then self.fade:SetToFinalAlpha(true) end
        self.opacity=self.fade:CreateAnimation("Alpha")
        self.fade:SetScript("OnFinished",function() settle(B.target) end)
    end
    watch(strip)
    local function draggable(b)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart",function() B:startDrag() end)
        b:SetScript("OnDragStop",function() B:stopDrag() end)
        watch(b)
    end
    local function toggleMarkers(anchor)
        self.menu:Hide()
        if M.TeamTools then M.TeamTools.panel:Hide() end
        M.Ground:toggle(anchor)
    end
    u.chip=W.button(bar,"MUGEChat",function(self,key)
        if key=="MiddleButton" then toggleMarkers(self)
        elseif key=="RightButton" then M.Visibility:toggle() else M.toggle() end
    end)
    u.chip:RegisterForClicks("LeftButtonUp","RightButtonUp","MiddleButtonUp")
    W.round(u.chip,10,W.dark,.95)
    u.chip.text:ClearAllPoints()
    W.at(u.chip.text,22,3,brandWidth-29,24)
    local logo=W.icon(u.chip,"brand",17)
    W.at(logo,6,7,17,17)
    W.glyph(logo,"brand",W.mint)
    W.tint(u.chip.text,W.mint)
    u.chip.badge=badge(u.chip,brandWidth-22,-7)
    -- Keep the right side clear while channels appear under the cursor.
    u.chip:SetScript("OnEnter",function(b)
        if B.style~="hover" and b.tip then
            GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
            GameTooltip:SetText(b.tip,1,.89,.68,1,true)
            GameTooltip:Show()
        end
    end)
    draggable(u.chip)
    for _,v in ipairs(entries) do
        local key=v[2]
        local b=W.button(strip,v[1],function(_,mouse) B:activate(key,mouse) end)
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        W.round(b,6,W.active,0)
        W.tint(b.text,W.white)
        b.badge=badge(b,11)
        self.buttons[key]=b
        draggable(b)
    end
    local p=W.round(W.frame(bar),9,W.dark)
    self.menu=p
    p:SetSize(226,279)
    W.frontPanel(p)
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    p:Hide()
    p:HookScript("OnShow",reveal)
    p:HookScript("OnHide",delayFold)
    if M.TeamTools then
        local t=M.TeamTools
        t:build(strip)
        watch(t.roll)
        watch(t.ready)
        watch(t.pull)
        t.panel:HookScript("OnShow",reveal)
        t.panel:HookScript("OnHide",delayFold)
    end
    local function activity(kind)
        p:Hide()
        if M.TeamTools then M.TeamTools.panel:Hide() end
        if kind=="combat" then
            if M.NoticeHistory.kind=="combat" then M.NoticeHistory:close() M.invalidate(true)
            else M.NoticeHistory:open("combat",nil,true) end
        else M.Activity.openPalette(nil,kind=="actions" and "RightButton" or "LeftButton") end
    end
    M.Ground:prepare()
    self.markers=W.button(strip,"光柱",toggleMarkers)
    self.markers.tip="连续放置地面光柱\n中键点 MUGEChat 也能开关轮盘"
    W.tint(self.markers.text,W.gold)
    watch(self.markers)
    self.combat=W.button(strip,"战",function() activity("combat") end)
    self.combat.tip="战斗记录  ·  我的动作和我发生了什么？"
    W.tint(self.combat.text,W.gold)
    self.city=W.button(strip,"问路",function()
        p:Hide()
        if M.TeamTools then M.TeamTools.panel:Hide() end
        M.City.open()
    end)
    self.city.tip="主城问路  ·  服务地点、职业与专业训练师"
    W.tint(self.city.text,W.mint)
    self.emoji=W.button(strip,"表情  ·  右键打开动作表情",function(_,key)
        activity(key=="RightButton" and "actions" or "emoji")
    end,"emoji")
    self.emoji:RegisterForClicks("LeftButtonUp","RightButtonUp")
    W.glyph(self.emoji.icon,"emoji",W.mint)
    self.actions=W.button(strip,"动",function() activity("actions") end)
    self.actions.tip="动作表情"
    W.tint(self.actions.text,W.mint)
    watch(self.combat)
    watch(self.city)
    watch(self.emoji)
    watch(self.actions)
    self.more=W.button(strip,"已加入频道 · 频道栏设置",function()
        if M.TeamTools then M.TeamTools.panel:Hide() end
        if p:IsShown() then p:Hide() return end
        M.scanChannels()
        B.pageNo=1
        B:page(0)
        B:positionMenu()
        p:Show()
    end,"more")
    self.more.badge=badge(self.more,7)
    draggable(self.more)
    self.label=W.at(W.text(p,12,W.white),10,4,174,24)
    W.at(W.button(p,"关闭",function() p:Hide() end,"close"),196,3,25,25)
    self.empty=W.at(W.text(p,12,W.muted,"CENTER"),8,62,210,24)
    self.empty:SetText("尚未加入公共频道")
    for i=1,6 do
        local b=W.at(W.button(p,"",function(b)
            p:Hide()
            open(b.thread)
        end),8,31+(i-1)*30,210,28)
        W.round(b,5,W.list)
        b.badge=W.at(W.badge(b),182,6,24,16)
        b.text:ClearAllPoints()
        W.at(b.text,8,0,170,28)
        self.rows[i]=b
    end
    self.prev=W.at(W.button(p,"上页",function() B:page(-1) end),7,214,46,26)
    self.next=W.at(W.button(p,"下页",function() B:page(1) end),173,214,46,26)
    W.at(W.button(p,"频道栏设置",function()
        p:Hide()
        M.expand()
        M.popup("overlay","bar")
    end),55,214,116,26)
    self.nativeToggle=W.at(W.button(p,M.Visibility:label(),function()
        M.Visibility:toggle()
    end),8,245,210,26)
    W.round(self.nativeToggle,5,W.active)
    W.tint(self.nativeToggle.text,W.mint)
    W.wheel(p,function(delta) B:page(delta>0 and -1 or 1) end)
    bar:SetScript("OnHide",function()
        p:Hide()
        if M.TeamTools then M.TeamTools.panel:Hide() end
        resetStrip(B.style)
    end)
    self:refresh()
end
