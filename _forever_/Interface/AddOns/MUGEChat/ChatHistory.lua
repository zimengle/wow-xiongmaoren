local _, M = ...
local replies={"收到","马上到","等我一下","准备好了","正在路上","稍后回复"}

local function oldest(dynamicOnly)
    local result
    for id,t in pairs(M.db.threads) do
        local allowed=not dynamicOnly or ((t.kind=="WHISPER" or t.kind=="CHANNEL" or t.kind=="GROUP" and t.group.closed)
            and id~=M.active and t.name~=M.ChannelBar.world and not M.joined[id] and not t.pinned and not M.drafts[id]
            and not (t.kind=="WHISPER" and M.Live.latest(t))
            and not (M.Overlay.selected and M.Overlay.selected.entry.t==t))
        if allowed and (dynamicOnly or #t.messages>0) then
            local seq=dynamicOnly and (t.seq or 0) or t.messages[1].seq
            if not result or seq<result.seq then result={thread=t,seq=seq} end
        end
    end
    return result and result.thread
end

local function uncount(t,m)
    if m.ad then t.adCount=math.max(0,(t.adCount or 0)-1) end
    if m.isUnread then
        t.unread=math.max(0,t.unread-1)
        if m.notice then t.notices=math.max(0,(t.notices or 0)-1) end
    end
    M.total=M.total-1
end

local function removeFirst(t)
    local m=table.remove(t.messages,1)
    if t.kind=="SYSTEM" and t.seq==m.seq then t.seq,t.recent=nil,nil end
    uncount(t,m)
    if m.isUnread and M.db.hidden and M.db.alerts and (M.db.overlay.bar or M.db.overlay.chip) then M.invalidate() end
end

function M.trim()
    for _,t in pairs(M.db.threads) do
        while #t.messages>M.db.limit do removeFirst(t) end
    end
    while M.total>M.maxTotal do removeFirst(oldest(false)) end
end

function M.initHistory(data)
    local d=type(data)=="table" and data or {}
    for k,v in pairs(M.defaults) do if type(d[k])~=type(v) then d[k]=v end end
    -- Standby always wins over the previous session's visibility, including upgrades.
    d.hidden=true
    if M.Desktop then M.Desktop.upgrade(d) end
    d.overlay=M.Overlay:settings(d.overlay)
    d.noticeModes=type(d.noticeModes)=="table" and d.noticeModes or {}
    if d.combatTag~="受击" and d.combatTag~="治疗" and d.combatTag~="首领" and d.combatTag~="施法" then d.combatTag=nil end
    M.Combat.restore(d)
    d.filterAds=d.filterAds~=false
    d.adWords=type(d.adWords)=='table' and d.adWords or {}
    d.limit=M.clamp(math.floor(d.limit),30,500)
    d.scale=M.clamp(d.scale,0.7,1.4)
    d.fontSize=M.clamp(math.floor(d.fontSize+0.5),M.minFont,M.maxFont)
    d.alpha=M.clamp(d.alpha,0.5,1)
    d.threads=type(d.threads)=="table" and d.threads or {}
    d.seq=tonumber(d.seq) or 0
    d.loads=(tonumber(d.loads) or 0)+1
    if type(d.replies)~="table" then
        d.replies={}
        for i,v in ipairs(replies) do d.replies[i]=v end
    end
    M.db,M.total,M.threadCount=d,0,0
    M.active=d.active
    for id,t in pairs(d.threads) do
        -- Older empty conversations can have settings but no message list.
        -- Preserve the same table so pins, mutes and custom rules survive.
        t.id=id
        if t.messages==nil then t.messages={} end
        t.seq=tonumber(t.seq)
        d.seq=math.max(d.seq,t.seq or 0)
        M.total=M.total+#t.messages
        M.threadCount=M.threadCount+1
        t.unread,t.notices=0,0
        for _,m in ipairs(t.messages) do
            m.seq=tonumber(m.seq) or d.seq+1
            d.seq=math.max(d.seq,m.seq)
            if m.picture then m.message="[截图] 已过期" end
            if t.kind=="SYSTEM" and m.topic=="战网" and not m.bnBroadcast then
                local text=M.BN.alert(m.message,m.actor)
                if text then m.message,m.actor=text,nil end
            end
            if m.isUnread then
                t.unread=t.unread+1
                if m.notice then t.notices=t.notices+1 end
            end
        end
        M.Ads.rescan(t)
    end
    M.trim()
    M.Notices.sync(d.threads.SYSTEM)
    return d
end

function M.thread(id,name,kind)
    local d=M.db
    local t=d.threads[id]
    if t then return t end
    if M.threadCount>=M.maxThreads then
        local victim=oldest(true)
        if not victim then return end
        M.Overlay:clear(victim.id,true)
        M.Live.clear(victim)
        if victim.unread>0 and M.db.hidden and M.db.alerts then M.invalidate() end
        M.total=M.total-#victim.messages
        d.threads[victim.id]=nil
        M.threadCount=M.threadCount-1
    end
    t={id=id,name=name,kind=kind,messages={},unread=0,notices=0}
    d.threads[id]=t
    M.threadCount=M.threadCount+1
    return t
end

function M.append(t,m,quiet,reserved)
    if not reserved then M.db.seq=M.db.seq+1 end
    m.seq=reserved or M.db.seq
    if m.ad then t.adCount=(t.adCount or 0)+1
    elseif not quiet and (not reserved or not t.seq or m.seq>t.seq) then t.seq,t.recent=m.seq,m.timestamp end
    local at=#t.messages+1
    if reserved then
        while at>1 and t.messages[at-1].seq>reserved do at=at-1 end
        table.insert(t.messages,at,m)
    else t.messages[at]=m end
    if m.isUnread then t.unread=t.unread+1 end
    if m.isUnread and m.notice then t.notices=t.notices+1 end
    M.total=M.total+1
    if #t.messages>M.db.limit then removeFirst(t) end
    if M.total>M.maxTotal then
        local old=oldest(false)
        removeFirst(old)
        if old.id==M.active or old.id=="SYSTEM" then M.redraw=true end
    end
end

function M.mergeThread(old,live)
    M.Live.rebind(old,live)
    for _,m in ipairs(old.messages) do
        m.conversationId=live.id
        live.messages[#live.messages+1]=m
    end
    table.sort(live.messages,function(a,b) return a.seq<b.seq end)
    live.adCount=(live.adCount or 0)+(old.adCount or 0)
    live.unread=live.unread+old.unread
    live.notices=live.notices+old.notices
    live.pinned,live.muted=live.pinned or old.pinned,live.muted or old.muted
    if live.notifyRule==nil then live.notifyRule=old.notifyRule end
    if (old.seq or 0)>(live.seq or 0) then live.seq,live.recent=old.seq,old.recent end
    if M.active==old.id then M.active,M.db.active=live.id,live.id end
    M.db.threads[old.id]=nil
    M.threadCount=M.threadCount-1
end

function M.readThread(t,lootOnly)
    if not lootOnly then M.Live.read(t) end
    if t.unread>0 and lootOnly then
        for _,m in ipairs(t.messages) do
            if m.loot and m.isUnread then
                m.isUnread=false
                t.unread=t.unread-1
                if m.notice then t.notices=math.max(0,t.notices-1) end
            end
        end
    elseif t.unread>0 then
        for _,m in ipairs(t.messages) do m.isUnread=false end
        t.unread,t.notices=0,0
    end
end

function M.clear(t)
    M.Live.clear(t)
    M.Overlay:clear(t.id,true)
    t.notices,t.adCount=0,0
    M.total=M.total-#t.messages
    t.messages,t.unread,t.seq,t.recent={},0,nil,nil
    if t.id==M.active then M.offset,M.scrollPixels=0,0 end
    M.invalidate(true)
end

-- Freeze the boundary shown in the confirmation. Public channels can keep
-- receiving messages while the user is deciding. Transient rows have their
-- own serial numbers and never expose their text to the history code.
function M.planCleanup(scope,keepFavorites,current)
    local plan={targets={},seq=M.db.seq,count=0,keep=keepFavorites}
    local function include(t)
        local last=M.Live.latest(t)
        local count=M.Live.count(t)
        for _,m in ipairs(t.messages) do
            if not (keepFavorites and m.favorite) then count=count+1 end
        end
        if count>0 then
            plan.targets[t]=last and last.serial or 0
            plan.count=plan.count+count
        end
    end
    if scope=="current" then include(current)
    else
        for _,t in pairs(M.db.threads) do
            if scope=="all" or t.kind==scope then include(t) end
        end
        if scope=="all" or scope=="WHISPER" then include(M.Live.inbox) end
    end
    return plan
end

local function eligible(plan,m)
    return not m.live and (m.seq or 0)<=plan.seq and not (plan.keep and m.favorite)
end

function M.applyCleanup(plan)
    local removed=0
    for t,through in pairs(plan.targets) do
        if t==M.Live.inbox or M.db.threads[t.id]==t then
            if through>0 then
                local before=M.Live.count(t)
                M.Live.clear(t,through)
                removed=removed+before-M.Live.count(t)
            end
            local retained={}
            for _,m in ipairs(t.messages) do
                if eligible(plan,m) then
                    removed=removed+1
                    uncount(t,m)
                else retained[#retained+1]=m end
            end
            t.messages=retained
            if t.kind=="SYSTEM" then
                M.Notices.sync(t)
                M.NoticeHistory.cache=nil
            else
                local last=M.Ads.latest(t)
                t.seq,t.recent=last and last.seq,last and last.timestamp
            end
            if t.id==M.active then M.offset,M.scrollPixels=0,0 end
        end
    end
    local overlay=M.Overlay
    for _,card in ipairs(overlay.cards) do
        local e=card.entry
        if e and not e.preview and plan.targets[e.t] and eligible(plan,e.m) then
            overlay:remove(card,true)
        end
    end
    overlay:layout()
    M.invalidate(true,true)
    return removed
end

function M.deleteWhisper(t)
    if t==M.Live.inbox then
        M.Live.clear(t)
        M.invalidate(true)
        return true
    end
    -- The list can reorder or evict a conversation while a dialog is open.
    if not t or t.kind~="WHISPER" or M.db.threads[t.id]~=t then
        return false,"会话已变化，请重新选择"
    end
    local dock,session=M.Dock.live,M.nativeSession
    local box=dock and dock.t==t and dock.box or session and session.t==t and session.box
    if box and box:IsVisible() and (M.read(box.GetText,box)~="" or M.read(box.IsInIMECompositionMode,box)) then
        return false,"请先处理游戏输入框中的草稿"
    end
    if M.active==t.id then
        -- Never open a different recipient or mark their messages as read.
        local filter,compact=M.bnOnly,M.compact
        if (dock and dock.t~=t) or not M.select("SYSTEM",M.mode,true) then
            return false,"请先结束当前输入"
        end
        M.bnOnly=filter
        if compact then M.collapse() end
    elseif dock and dock.t==t then M.Dock:release(true) end
    if M.nativeSession and M.nativeSession.t==t then M.nativeSession=nil end
    M.clear(t)
    if t.bn then M.BN.forget(t) end
    if M.lastWhisper==t.id then M.lastWhisper,M.lastPeer=nil,nil end
    M.drafts[t.id]=nil
    M.db.threads[t.id]=nil
    M.threadCount=M.threadCount-1
    return true
end

function M.hasStar(t)
    for _,m in ipairs(M.Notices.messages(t)) do if m.favorite then return true end end
    return false
end

function M.unreadCounts()
    local total,counts,notices=0,{},0
    if M.db.alerts then
        for _,t in pairs(M.db.threads) do
            if not t.muted then
                local key=t.kind=="WHISPER" and "whispers" or t.kind=="OFFICER" and "GUILD"
                    or t.kind=="INSTANCE_CHAT" and "RAID" or t.kind
                local unread=M.Live.unread(t)
                total=total+unread
                notices=notices+(t.notices or 0)
                counts[key]=(counts[key] or 0)+unread
            end
        end
    end
    if M.db.alerts then
        local n=M.Live.unread(M.Live.inbox)
        if n>0 then total=total+n counts.whispers=(counts.whispers or 0)+n end
    end
    counts.chat=total
    return total,counts,notices
end

function M.editReply(index,value)
    local r=M.db.replies
    if not index or index<1 or index>#r+1 or index>24 then return false end
    if not value then
        if index>#r then return false end
        table.remove(r,index)
    else
        if not value:find("%S") or #value>255 then return false end
        r[index]=value
    end
    return true
end
