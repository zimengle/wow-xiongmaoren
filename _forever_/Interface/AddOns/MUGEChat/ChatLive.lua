local _,M=...
local u,W=M.ui,M.W
-- During chat lockdown the game can allow SetText while prohibiting all
-- inspection of the sender/body. Keep *only* public metadata and UI handles.
-- Never read back these FontStrings, including their dimensions.
local L={stats={}}
M.Live=L
local inbox={id="live:private",kind="WHISPER",name="战场私聊",desc="战网与角色 · 本次登录",messages={},unread=0}
L.inbox=inbox
local lists,pools={},{}
local limits={private=150,direct=150,social=24,world=48,group=24,other=32}
local serial=0
local pending={}

-- Only a public chat line number may be used for a later, ordinary lookup.
-- A newly received event can reuse a number after the loading screen.
function L.forgetLine(line)
    local e=pending[line]
    if e then pending[line]=nil e.line=nil end
end

function L.latest(t)
    local list=lists[t]
    return list and list[#list]
end
function L.count(t)
    local list=lists[t]
    return list and #list or 0
end
function L.unread(t)
    return (t.unread or 0)+(lists[t] and lists[t].unread or 0)
end
function L.read(t)
    local list=lists[t]
    if not list then return end
    for _,e in ipairs(list) do e.seen=true end
    list.unread=0
end
function L.recent(t)
    local e=L.latest(t)
    return math.max(t.recent or 0,e and e.timestamp or 0)
end

-- These fields are separate from normal labels used by links, copying,
-- layout measurement and player menus. A failed SetText cannot leave stale text.
function L.paint(frame,peer,body)
    if not frame.liveName then
        frame.liveName=W.text(frame,12,W.mint)
        frame.liveText=W.text(frame,13,W.white)
        frame.liveText:SetWordWrap(true)
        if frame.liveText.SetNonSpaceWrap then frame.liveText:SetNonSpaceWrap(true) end
        frame.liveText:SetJustifyV("TOP")
    end
    if not pcall(frame.liveName.SetText,frame.liveName,peer) then frame.liveName:SetText("玩家") end
    if not pcall(frame.liveText.SetText,frame.liveText,body) then
        frame.liveText:SetText("显示受限，可用 /muge original 查看原生聊天")
        L.failures=(L.failures or 0)+1
    end
    frame.liveName:Show()
    frame.liveText:Show()
end
function L.erase(frame)
    if not frame.liveText then return end
    frame.liveName:SetText("")
    frame.liveText:SetText("")
    frame.liveName:Hide()
    frame.liveText:Hide()
end

local function recycle(e)
    if L.latestUnknown==e then
        L.latestUnknown=nil
        M.lastPeer,M.lastWhisper=nil,nil
    end
    if e.line then L.forgetLine(e.line) end
    e.crossed,e.suffix,e.guid,e.notified=nil,nil,nil,nil
    if e.t then
        local list=lists[e.t]
        for i,row in ipairs(list) do
            if row==e then table.remove(list,i) break end
        end
        if not e.seen then list.unread=math.max(0,list.unread-1) end
        if #list==0 then lists[e.t]=nil end
    end
    e:Hide()
    e.t,e.expanded=nil,nil
    return e
end

-- If the roster catches up with a public channel alias, keep its transient
-- rows in the same order too. They still belong to their original UI pool.
function L.rebind(old,t)
    local list=lists[old]
    if not list then return end
    local into=lists[t] or {unread=0}
    for _,e in ipairs(list) do
        e.t=t
        into[#into+1]=e
    end
    table.sort(into,function(a,b) return a.serial<b.serial end)
    into.unread=into.unread+list.unread
    lists[old],lists[t]=nil,into
end

local makePane
local function take(t)
    local key=t==inbox and "private" or t.kind=="WHISPER" and "direct"
        or (t.kind=="GUILD" or t.kind=="OFFICER") and "social"
        or t.name==M.ChannelBar.world and "world"
        or (t.kind=="INSTANCE_CHAT" or t.kind=="PARTY" or t.kind=="RAID") and "group" or "other"
    local pool=pools[key]
    if not pool then pool={free={}} pools[key]=pool end
    local e=table.remove(pool.free)
    if not e and #pool>=limits[key] then e=recycle(table.remove(pool,1)) end
    local canvas=t==inbox and (L.pane or makePane()).canvas or u.canvas
    if not e then
        e=W.round(W.frame(canvas),6,W.incoming)
        e.liveRow=true
        e:Hide()
        e.stamp=W.text(e,10,W.muted,"RIGHT")
        e.more=W.button(e,"展开",function()
            e.expanded=not e.expanded
            if e.t==inbox then L.renderInbox() else M.renderTimeline() end
        end)
        W.tint(e.more.text,W.mint)
    elseif e:GetParent()~=canvas then
        e:ClearAllPoints()
        e:SetParent(canvas)
    end
    pool[#pool+1]=e
    serial=serial+1
    e.serial=serial
    e.t,e.after,e.timestamp=t,M.db.seq,time()
    local list=lists[t] or {unread=0}
    lists[t]=list
    list[#list+1]=e
    return e,list
end

-- Merge transient rows at their arrival point without touching SavedVariables.
function L.merge(t,ordinary)
    local list=lists[t]
    if not list then return ordinary end
    local i,result=1,{}
    for _,e in ipairs(list) do
        while ordinary[i] and (ordinary[i].seq or 0)<=e.after do
            result[#result+1]=ordinary[i]
            i=i+1
        end
        result[#result+1]=e
    end
    for n=i,#ordinary do result[#result+1]=ordinary[n] end
    return result
end

function L.size(e,w)
    local font=M.db.fontSize
    local h=(font+5)*(e.expanded and 10 or 2)
    local extra=e.more and 40 or 0
    if e.more then
        W.at(e.more,w-43,3,37,19)
        e.more.text:SetText(e.expanded and "收起" or "展开")
    end
    W.font(e.liveText,font)
    W.at(e.liveName,9,4,w-110-extra,17)
    W.at(e.stamp,w-98-extra,4,89,17)
    W.at(e.liveText,9,23,w-18,h)
    return h+29
end

-- Only the game's reply action knows the latest sender when identity is
-- protected. Keep the previous thread's editor completely out of this view.
local function accepts(e,filter)
    return filter=="all" or filter==(e.bn and "bn" or "character")
end
function L.latestPrivate(filter)
    local rows=lists[inbox] or {}
    for i=#rows,1,-1 do if accepts(rows[i],filter) then return rows[i] end end
end
function L.hideInbox()
    if not L.view then return end
    L.view:Hide()
    L.view=nil
    M.invalidate(true)
end
local function filterBy(filter)
    local p=L.view
    if not p then return end
    p.filter,p.offset=filter,0
    L.renderInbox()
end

function makePane()
    local p=W.frame(u.chat,W.base)
    p:SetFrameLevel(u.chat:GetFrameLevel()+13)
    p:EnableMouse(true)
    p:Hide()
    p.tabs={}
    for i,v in ipairs({{"all","全部"},{"bn","战网"},{"character","角色"}}) do
        local filter=v[1]
        local b=W.round(W.button(p,v[2],function() filterBy(filter) end),5,W.line)
        b.filter=filter
        p.tabs[i]=b
    end
    p.close=W.button(p,"返回会话",L.hideInbox,"close")
    p.scroll=W.frame(p,nil,"ScrollFrame")
    p.canvas=W.frame(p.scroll)
    p.canvas:SetSize(1,1)
    p.scroll:SetScrollChild(p.canvas)
    W.wheel(p.scroll,function(delta)
        p.offset=p.offset+delta*56
        L.renderInbox()
    end)
    p.latest=W.round(W.button(p,"最新",function() filterBy(p.filter) end),5,W.active)
    p.hint=W.text(p,11,W.muted,"CENTER")
    p.empty=W.text(p,12,W.muted,"CENTER")
    p.friends=W.round(W.button(p,"选战网好友",M.showBattleFriends),5,W.line)
    p.reply=W.round(W.button(p,"回复最近来信",function()
        p.hint:SetText(M.nativeRecentTell())
    end),5,W.active)
    p.reply.tip="打开游戏最近一位来信人的输入框，可能与当前筛选不同。请核对抬头。"
    W.tint(p.reply.text,W.mint)
    L.pane=p
    return p
end

function L.renderInbox()
    local p=L.view
    if not p or not u.root:IsVisible() then return end
    local w,h=u.chat:GetWidth(),u.chat:GetHeight()
    W.at(p,0,0,w,h)
    local width=math.floor((w-96)/3)
    local height=h-110
    W.at(p.close,w-33,8,25,25)
    W.at(p.latest,w-83,7,47,27)
    W.at(p.scroll,0,40,w,height)
    W.at(p.hint,6,h-66,w-12,20)
    W.at(p.friends,9,h-40,math.floor(w*.44)-11,30)
    W.at(p.reply,math.floor(w*.44)+3,h-40,w-math.floor(w*.44)-12,30)
    W.at(p.empty,5,h/2-22,w-10,25)
    local y,counts=0,{all=0,bn=0,character=0}
    local list=lists[inbox] or {}
    local shown={}
    for _,e in ipairs(list) do
        if accepts(e,p.filter) then
            local rowHeight=L.size(e,w-18)
            W.at(e,9,y,w-18,rowHeight):Show()
            shown[e]=y
            y=y+rowHeight+5
        else e:Hide() end
    end
    p.canvas:SetSize(w,math.max(height,y))
    p.offset=M.clamp(p.offset,0,math.max(0,y-height))
    local top=math.max(0,y-height-p.offset)
    p.scroll:SetVerticalScroll(top)
    p.latest:SetShown(p.offset>0)
    p.empty:SetText(#list==0 and "来信已归入左侧私聊" or "暂无这类私聊")
    p.empty:SetShown(y==0)
    local read={}
    for _,e in ipairs(list) do
        -- Mark only the visible rows. Scrolling back or switching filters
        -- must not acknowledge someone else's incoming whisper.
        if not e.seen and shown[e] and shown[e]+24>=top and shown[e]+32<top+height then
            e.seen=true
            list.unread=math.max(0,list.unread-1)
            read[e.serial]=true
        end
        if not e.seen then
            local key=e.bn and "bn" or "character"
            counts[key]=counts[key]+1
            counts.all=counts.all+1
        end
    end
    for i,b in ipairs(p.tabs) do
        local selected=p.filter==b.filter
        W.at(b,8+(i-1)*width,7,width-4,27)
        W.color(b,selected and W.active or W.line)
        W.tint(b.text,selected and W.mint or W.white)
        local n=counts[b.filter]
        b.text:SetText(b.caption..(n>0 and " "..n or ""))
    end
    if next(read) then
        for _,c in ipairs(M.Overlay.cards) do
            if c.entry and read[c.entry.m.liveSerial] then M.Overlay:remove(c) end
        end
        M.invalidate()
    end
end

function L.open(t,filter)
    if t==inbox then
        if not L.latest(inbox) then return end
        if not M.Dock:canSwitch(inbox) or M.Overlay.selected or M.read(u.input.IsInIMECompositionMode,u.input) then
            M.print("请先处理当前输入或快捷回复。")
            return
        end
        M.Dock:release(true)
        M.Copy:close()
        if M.NoticeHistory.kind then M.NoticeHistory:close() end
        u.input:ClearFocus()
        u.find:ClearFocus()
        if M.db.hidden or M.compact then M.expand(true) end
        M.showWhispers()
        u.search:ClearFocus()
        local p=L.pane or makePane()
        L.view=p
        p.hint:SetText("解除限制后尝试归档 · 未归档内容重载后清除")
        p:Show()
        filterBy(filter or "all")
        M.requestWhispers()
        M.invalidate()
    elseif M.db.threads[t.id]==t and M.select(t.id) and M.db.hidden then
        M.expand()
    end
end

function L.push(t,suffix,peer,body,active,watching,outgoing,line,guid)
    local e,list=take(t)
    e.suffix=suffix
    if t.kind=="WHISPER" and type(line)=="number" and line>0 then
        -- Reserve its chronological position without saving a name, message
        -- or temporary placeholder to the character's chat history.
        M.db.seq=M.db.seq+1
        e.after,e.line,e.suffix,e.guid=M.db.seq,line,suffix,guid
        pending[line]=e
    end
    local bn=suffix:sub(1,3)=="BN_"
    e.bn=bn
    if t==inbox and not outgoing then L.latestUnknown=e end
    local label=bn and "战网" or t.kind=="WHISPER" and "角色" or "临时"
    if t==inbox then label=(outgoing and "发给" or "来自")..label end
    e.stamp:SetText(label.."  "..date("%H:%M",e.timestamp))
    -- A protected peer is a display value only. Do not replace it with
    -- “战网好友” or “我发出” when the account ID cannot be inspected.
    if bn and t.bn and not outgoing and t.name~="战网好友" then peer=t.name end
    L.paint(e,peer,body)
    local p=t==inbox and L.view
    if p and accepts(e,p.filter) and p:IsVisible() then
        watching=p.offset==0
        if not watching then p.offset=p.offset+L.size(e,u.chat:GetWidth()-18)+5 end
    elseif active and M.mode~="stars" and u.find:GetText()=="" and (M.offset>0 or M.scrollPixels and M.scrollPixels>0) then
        M.offset=M.offset+1
    end
    e.seen=watching or outgoing
    if not e.seen then list.unread=list.unread+1 end
    if p then L.renderInbox() end
    local m={channel=suffix,live=true,liveSerial=e.serial,sender="玩家",message="",timestamp=e.timestamp,
        isSelf=outgoing,leader=suffix:find("_LEADER",1,true)~=nil or suffix=="RAID_WARNING"}
    local priority=M.Overlay:priority(t,m,watching)
    e.notified=priority and true or nil
    if priority then
        local c=M.Overlay:push(t,m,priority)
        if c then
            L.paint(c,peer,body)
            c.liveName:ClearAllPoints()
            c.liveName:SetAllPoints(c.name)
            c.liveText:ClearAllPoints()
            c.liveText:SetAllPoints(c.text)
            W.font(c.liveText,M.db.fontSize-1)
            M.Sound:notify(t,m)
        end
    end
    M.invalidate(active)
    return priority~=nil
end

local function clear(t,through,zoneChange)
    if not zoneChange and (not t or t==inbox) then L.hideInbox() end
    for _,pool in pairs(pools) do
        local i=1
        while i<=#pool do
            local e=pool[i]
            if zoneChange and e.t.kind=="WHISPER" then
                -- Keep the original display widgets and their read state.
                -- Never trust the same line ID across a second transition.
                if e.line and e.crossed then L.forgetLine(e.line) end
                e.crossed=true
                i=i+1
            elseif (not t or e.t==t) and (not through or e.serial<=through) then
                L.erase(e)
                pool.free[#pool.free+1]=recycle(table.remove(pool,i))
            else i=i+1 end
        end
    end
    for _,c in ipairs(M.Overlay.cards) do
        local entry=c.entry
        if entry and entry.m.live and not (zoneChange and entry.t.kind=="WHISPER") and (not t or entry.t==t) and
            (not through or entry.m.liveSerial and entry.m.liveSerial<=through) then M.Overlay:remove(c) end
    end
    if not t then L.stats,L.failures={},0 end
end

function L.zoneChanged()
    clear(nil,nil,true)
end

function L.clear(t,through)
    clear(t,through,false)
end

-- If only the identity becomes available, carry the actual display widgets
-- into the verified conversation. There is no need to read the protected
-- text or to put a dummy message in SavedVariables.
local function attachPeer(e,t,outgoing)
    local old=lists[inbox]
    local target=lists[t] or {unread=0}
    for i,row in ipairs(old) do
        if e==row then table.remove(old,i) break end
    end
    if not e.seen then
        old.unread=math.max(0,old.unread-1)
        target.unread=target.unread+1
    end
    if #old==0 then lists[inbox]=nil end
    local i=#target+1
    while i>1 and target[i-1].serial>e.serial do i=i-1 end
    table.insert(target,i,e)
    lists[t]=target
    e.t=t
    e:Hide()
    e:ClearAllPoints()
    e:SetParent(u.canvas)
    e.liveName:SetText(outgoing and "我发出" or t.name)
    e.stamp:SetText((t.bn and "战网" or "私聊").."  "..date("%H:%M",e.timestamp))
    for _,c in ipairs(M.Overlay.cards) do
        local entry=c.entry
        if entry and entry.m.liveSerial==e.serial then
            if t.muted then M.Overlay:remove(c) else entry.t=t end
        end
    end
end

-- Re-query only an uncensored, still-valid game line *after* chat lockdown.
-- Missing or protected results leave the original UI row intact. Never
-- inspect its FontStrings or guess from the current/last conversation.
local function restore(api,e)
    local id=e.line
    if M.read(api.IsValidChatLine,id)~=true then return end
    if api.IsChatLineCensored and M.read(api.IsChatLineCensored,id)~=false then return end
    local peer=M.read(api.GetChatLineSenderName,id)
    if type(peer)~="string" or peer=="" then return end
    local guid=M.read(api.GetChatLineSenderGUID,id)
    if e.guid and e.guid~="" and e.guid~=guid then return end
    local outgoing=e.suffix:find("_INFORM",1,true)~=nil
    local known=e.t~=inbox and e.t or nil
    local t
    if e.suffix:sub(1,3)=="BN_" then
        -- A sent line may identify the local account, not the recipient.
        if outgoing and not known then
            local selfID=M.read(BNGetInfo)
            local otherID=M.BN.resolve(peer)
            if type(selfID)~="number" or selfID<=0 or not otherID or otherID==selfID then return end
        end
        t=M.BN.historyPeer(peer,known)
    else
        peer=M.fullCharacter(peer)
        if not M.Groups.validPlayer(peer) then return end
        if known then
            if M.key(peer)~=M.key(known.name) and not (outgoing and M.key(peer)==M.key(M.player)) then return end
            t=known
        else
            if outgoing and M.key(peer)==M.key(M.player) then return end
            t=M.private(peer)
        end
    end
    if not t or M.db.threads[t.id]~=t then return end
    local body=M.read(api.GetChatLineText,id)
    if type(body)~="string" or body=="" or #body>4096 then
        if not known then attachPeer(e,t,outgoing) return t end
        return
    end
    local selfTell=not t.bn and M.key(t.name)==M.key(M.player)
    local own=outgoing or selfTell
    local m={channel=e.suffix,conversationId=t.id,message=body,timestamp=e.timestamp,
        sender=own and M.player or t.name,isSelf=own,selfTell=selfTell or nil,isUnread=not e.seen,
        notice=e.notified,mention=not own and M.Overlay:mentions(body)}
    if M.Ads.test(t,m) then m.ad,m.isUnread=true,false end
    -- This is an existing message. Do not replay sounds, send handlers
    -- or native editor acknowledgments.
    M.append(t,m,false,e.after)
    return t,m
end

function L.hasPending()
    return next(pending)~=nil
end
function L.whisperCount()
    return (pools.private and #pools.private or 0)+(pools.direct and #pools.direct or 0)
end

function L.restoreWhispers(leaving)
    if not next(pending) then return end
    local api=C_ChatInfo
    if not api or not api.GetChatLineSenderName or not api.IsValidChatLine
        or M.read(api.InChatMessagingLockdown or InChatMessagingLockdown)~=false then return end
    if u.dialog:IsVisible() and not leaving then L.retryOnClose=true return end
    local changed=false
    local visiblePeer
    for _,key in ipairs({"private","direct"}) do
        local pool=pools[key]
        for i=pool and #pool or 0,1,-1 do
            local e=pool[i]
            if e.line then
                local visible=L.view and e.t==inbox and accepts(e,L.view.filter)
                local t,m=restore(api,e)
                if t then
                    if L.latestUnknown==e then
                        L.latestUnknown=nil
                        M.lastPeer,M.lastWhisper=not t.bn and t.name or nil,t.id
                    end
                    if visible and not visiblePeer then visiblePeer=t end
                    if m then
                        M.Overlay:restoreWhisper(e.serial,t,m)
                        L.erase(e)
                        pool.free[#pool.free+1]=recycle(table.remove(pool,i))
                        L.restored=(L.restored or 0)+1
                    end
                    changed=true
                end
            end
        end
    end
    if visiblePeer and L.view and not L.latestPrivate(L.view.filter) and not leaving then
        -- Follow the visible row, without focusing a different editor,
        -- clearing unread counts or updating the recent reply target.
        M.select(visiblePeer.id,"whispers",true)
    end
    if changed then M.invalidate(true,true) end
end
